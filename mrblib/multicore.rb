# Multicore: run a kernel on another core by name.
#
#   Multicore.run(:scale_sum, [1, 2, 3], 10)      # => 60
#   job = Multicore.spawn(:scale_sum, [1, 2, 3], 10)
#   job.done?                                     # never blocks
#   job.value                                     # => 60
#   Multicore.open { |mc| mc.run(:dbl, [1.5]) }   # releases the core on the way out
#
# The kernels are native functions a build registers in a table (see
# include/multicore.h). This layer turns the arguments into MessagePack bytes
# with picoruby-msgpack, hands them to the worker, and turns the reply back
# into a Ruby value. The C glue never raises; every failure becomes a
# Multicore::Error here.
#
# Written for both VMs, so it stays inside the mruby/c subset: while loops and
# explicit requires, with no defined?, Hash#fetch, inline rescue, proc, lambda,
# String#unpack, Class.new, Array#concat or **opts.
require 'msgpack'

class Multicore
  class Error < StandardError
  end
  class CoreBusy < Error
  end
  class NoMemory < Error
  end
  class UnknownKernel < Error
  end
  class QueueFull < Error
  end
  class InputTooLarge < Error
  end
  class OutputTooLarge < Error
  end
  class TypeError < Error
  end
  class RangeError < Error
  end
  class KernelError < Error
  end
  class Timeout < Error
  end

  DEFAULT_TIMEOUT_MS = 10_000

  # Reads the RETURN type of an RBS method type ("(Array[Symbol]) -> Hash[Symbol, Float]")
  # and keeps only where a Symbol sits in it, as a tree:
  #   [:sym]  [:array, t]  [:hash, key_t, value_t]  [:tuple, [t, ...]]
  # A slot without a Symbol is nil; a return type with no Symbol at all is nil.
  # Optionals are their inner type (nil stays nil). Anything it cannot read gives nil,
  # so the value is left as the wire delivered it.
  class TypeParser
    def initialize(sig)
      @s = sig
      @i = 0
      @bad = false
    end

    def bad?
      @bad
    end

    def skip_space
      while @i < @s.length && @s[@i] == " "
        @i += 1
      end
    end

    # The index just after the first "->" outside every bracket, or nil.
    def after_arrow
      depth = 0
      i = 0
      while i < @s.length
        c = @s[i]
        if c == "(" || c == "[" || c == "{"
          depth += 1
        elsif c == ")" || c == "]" || c == "}"
          depth -= 1
        elsif c == "-" && depth == 0 && @s[i + 1] == ">"
          return i + 2
        end
        i += 1
      end
      nil
    end

    def parse_return
      start = after_arrow
      return nil if start.nil?
      @i = start
      t = type
      skip_space
      @bad = true if @i < @s.length
      t
    end

    def ident
      start = @i
      while @i < @s.length
        b = @s.getbyte(@i)
        if (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b == 95 || b == 58
          @i += 1
        else
          break
        end
      end
      @s.byteslice(start, @i - start)
    end

    # Types up to the closing bracket; the opening one is already consumed.
    def list(close)
      items = []
      while true
        items << type
        skip_space
        c = @s[@i]
        if c == ","
          @i += 1
        elsif c == close
          @i += 1
          break
        else
          @bad = true
          break
        end
        break if @bad
      end
      items
    end

    def any?(items)
      i = 0
      while i < items.length
        return true unless items[i].nil?
        i += 1
      end
      false
    end

    def type
      skip_space
      if @s[@i] == "["
        @i += 1
        items = list("]")
        return any?(items) ? [:tuple, items] : nil
      end
      name = ident
      if name.empty?
        @bad = true
        return nil
      end
      name = name.byteslice(2, name.bytesize - 2) if name.byteslice(0, 2) == "::"
      args = nil
      skip_space
      if @s[@i] == "["
        @i += 1
        args = list("]")
      end
      skip_space
      @i += 1 if @s[@i] == "?"
      if name == "Symbol"
        [:sym]
      elsif name == "Array" && args && args.length == 1
        args[0].nil? ? nil : [:array, args[0]]
      elsif name == "Hash" && args && args.length == 2
        any?(args) ? [:hash, args[0], args[1]] : nil
      else
        nil
      end
    end
  end

  # Strings to Symbols, in the positions a TypeParser tree marks.
  class Types
    def self.for_signature(sig)
      return nil if sig.nil?
      p = Multicore::TypeParser.new(sig)
      t = p.parse_return
      p.bad? ? nil : t
    end

    def self.convert(v, node)
      return v if node.nil?
      kind = node[0]
      if kind == :sym
        return v.is_a?(String) ? v.to_sym : v
      elsif kind == :array
        return v unless v.is_a?(Array)
        out = []
        i = 0
        while i < v.length
          out << convert(v[i], node[1])
          i += 1
        end
        return out
      elsif kind == :tuple
        return v unless v.is_a?(Array)
        out = []
        i = 0
        while i < v.length
          out << convert(v[i], node[1][i])
          i += 1
        end
        return out
      elsif kind == :hash
        return v unless v.is_a?(Hash)
        out = {}
        ks = v.keys
        i = 0
        while i < ks.length
          out[convert(ks[i], node[1])] = convert(v[ks[i]], node[2])
          i += 1
        end
        return out
      end
      v
    end
  end

  # One call of a kernel. Its slot on the worker is held until the result is
  # collected, so call done? or value on every job you spawn.
  class Job
    def initialize(mc, id, name)
      @mc = mc
      @id = id
      @name = name
      @finished = false
      @value = nil
      @error = nil
    end

    # Never blocks. True once the kernel has finished (or the job is gone).
    def done?
      return true if @finished
      st = @mc._poll(@id)
      return false if st == 0
      if st == 1
        collect
      else
        @finished = true
        @error = Multicore::Error.new("the job of #{@name} is gone: the worker was closed")
      end
      true
    end

    # Blocks until the kernel has finished. Raises Multicore::Timeout when it
    # has not within timeout_ms (nil waits without a limit); the job goes on
    # and can be waited for again.
    def wait(timeout_ms: Multicore::DEFAULT_TIMEOUT_MS)
      return self if done?
      started = @mc._now_ms
      spins = 0
      while !done?
        if timeout_ms && ((@mc._now_ms - started) & 0x3fffffff) >= timeout_ms
          raise Multicore::Timeout, "#{@name} did not finish within #{timeout_ms} ms"
        end
        spins += 1 if spins <= 50
        sleep_ms(1) if spins > 50
      end
      self
    end

    # The kernel's result as a Ruby value, or the exception it maps to.
    def value(timeout_ms: Multicore::DEFAULT_TIMEOUT_MS)
      wait(timeout_ms: timeout_ms)
      raise @error if @error
      @value
    end

    # Give up on a job whose result is no longer wanted. Its slot is freed as
    # soon as the worker is through with it.
    def discard
      unless @finished
        @mc._forget(@id)
        @finished = true
        @error = Multicore::Error.new("the job of #{@name} was discarded")
      end
      nil
    end

    def collect
      r = @mc._result(@id)
      @finished = true
      status = r[0]
      data = r[1]
      if status >= 0
        begin
          @value = Multicore::Types.convert(MessagePack.unpack(data), Multicore::Types.for_signature(@mc._signature(@name)))
        rescue MessagePack::UnpackError => e
          @error = Multicore::Error.new("the reply of #{@name} is not valid MessagePack: #{e.message}")
        rescue ::RangeError
          @error = Multicore::RangeError.new("#{@name} returned an Integer outside the Integer range")
        rescue => e
          @error = e
        end
      else
        @error = @mc._error_for(status, @name, data)
      end
    end
  end

  # The one worker of the process is shared, so the class methods forward to a
  # single instance.
  def self.core
    @core ||= Multicore.new
  end

  def self.run(name, *args)
    core.run(name, *args)
  end

  def self.spawn(name, *args)
    core.spawn(name, *args)
  end

  def self.running?
    core._running
  end

  def self.close
    core.close
  end

  def self.in_cap
    core._limits[0]
  end

  def self.out_cap
    core._limits[1]
  end

  def self.queue_depth
    core._limits[2]
  end

  # Takes the core, yields the worker, and releases the core however the block ends.
  def self.open
    mc = core
    mc._ensure_started
    begin
      yield mc
    ensure
      mc.close
    end
  end

  # run(name, *args, timeout_ms: 10_000): call the kernel and wait for its result.
  # timeout_ms is read from a trailing {timeout_ms: n} Hash, because mruby/c
  # cannot tell a Hash argument from keywords when a method also takes *args.
  def run(name, *args)
    timeout_ms = DEFAULT_TIMEOUT_MS
    if args.length > 0
      last = args[args.length - 1]
      if last.is_a?(Hash) && last.length == 1 && last.keys[0] == :timeout_ms
        timeout_ms = last[:timeout_ms]
        args.pop
      end
    end
    job = spawn(name, *args)
    begin
      job.value(timeout_ms: timeout_ms)
    rescue Multicore::Timeout => e
      job.discard
      raise e
    end
  end

  # Queue the call and return a Job at once.
  def spawn(name, *args)
    n = name.to_s
    if _signature(n).nil?
      names = _names
      listed = names.empty? ? "no kernel is registered" : "registered: #{names}"
      raise Multicore::UnknownKernel, "unknown kernel #{n} (#{listed})"
    end
    begin
      bytes = MessagePack.pack(args)
    rescue ::TypeError => e
      raise Multicore::TypeError, "the arguments of #{n} cannot be sent: #{e.message}"
    rescue ::RangeError => e
      raise Multicore::RangeError, "the arguments of #{n} cannot be sent: #{e.message}"
    end
    if bytes.bytesize > _limits[0]
      raise Multicore::InputTooLarge, "the arguments of #{n} take #{bytes.bytesize} bytes; the input buffer holds #{_limits[0]}"
    end
    _ensure_started
    id = _submit(n, bytes)
    if id < 0
      if id == -4
        raise Multicore::QueueFull, "#{_limits[2]} jobs are already queued or waiting to be collected"
      elsif id == -3
        raise Multicore::InputTooLarge, "the arguments of #{n} do not fit the input buffer"
      elsif id == -2
        raise Multicore::UnknownKernel, "unknown kernel #{n}"
      else
        raise Multicore::Error, "the worker is not running"
      end
    end
    Multicore::Job.new(self, id, n)
  end

  # Stop the worker and release the core. Jobs still queued are dropped.
  def close
    unless _stop
      raise Multicore::Timeout, "the worker is still inside a kernel; call close again later"
    end
    nil
  end

  def _ensure_started
    return nil if _running
    st = _start
    if st == 2
      raise Multicore::CoreBusy, "the second core is in use by something else (picoruby-psg?)"
    elsif st == 4
      raise Multicore::NoMemory, "not enough memory for the job slots of the worker"
    elsif st != 0
      raise Multicore::Error, "the worker could not be started"
    end
    nil
  end

  def _error_for(status, name, data)
    if status == -1
      Multicore::TypeError.new("the arguments of #{name} do not match its signature #{_signature(name)}")
    elsif status == -2
      Multicore::OutputTooLarge.new("the result of #{name} does not fit the #{_limits[1]} byte output buffer")
    elsif status == -3
      Multicore::KernelError.new("#{name}: #{data}")
    elsif status == -4
      Multicore::RangeError.new("an Integer argument of #{name} does not fit the kernel's Integer width")
    else
      Multicore::Error.new("#{name} returned an unknown status")
    end
  end
end
