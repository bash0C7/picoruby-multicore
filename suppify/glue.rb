lambda do |spec, lib, instances, dir|
  spec.add_dependency "picoruby-multicore"
  worker = instances.find { _1.worker == 1 }
  raise Suppify::Error, "picoruby-multicore's glue calls worker 1: give suppify --workers 1 or --no-vm" unless worker
  names = lib.entries.map(&:name)
  twice = names.select { names.count(_1) > 1 }.uniq
  raise Suppify::Error, "picoruby-multicore looks kernels up by method name, and more than one module has #{twice.join(', ')}" unless twice.empty?

  calls = lib.entries.map do |e|
    args, ret = Suppify::Glue.types(e)
    f = "#{worker.api}_#{e.func}"
    locals = args.each_with_index.map { |t, i| t.kind == :str ? "const char *s#{i}; size_t n#{i};" : "#{t.c} a#{i};" }
    locals << (ret.kind == :str ? "const char *ret; size_t ret_len;" : "#{ret.c} ret;") unless ret.kind == :void
    reads = args.each_with_index.map { |t, i| t.kind == :str ? "multicore_get_str(&r, &s#{i}, &n#{i})" : "multicore_get_#{t.kind}(&r, &a#{i})" }
    pass = args.each_with_index.flat_map { |t, i| t.kind == :str ? ["s#{i}", "n#{i}"] : ["a#{i}"] }
    pass += ret.kind == :str ? ["&ret", "&ret_len"] : ["&ret"] unless ret.kind == :void
    put = case ret.kind
          when :void then "multicore_put_nil(&w)"
          when :str then "multicore_put_str(&w, ret, ret_len)"
          else "multicore_put_#{ret.kind}(&w, ret)"
          end
    <<~C
      static int32_t #{f}_call(const uint8_t *in, int32_t in_len, uint8_t *out, int32_t out_cap) {
        int s = 0;
        #{locals.join(' ')}
        (void)s;
        if (in_len < 0 || out_cap < 0) return MULTICORE_K_MALFORMED;
        multicore_in r = multicore_in_new(in, in_len);
        multicore_out w = multicore_out_new(out, out_cap);
        if (multicore_get_array(&r) != #{args.length}) return MULTICORE_K_MALFORMED;
      #{reads.map { "  if ((s = #{_1})) return s;\n" }.join}  if (!multicore_in_done(&r)) return MULTICORE_K_MALFORMED;
        if (#{f}(#{pass.join(', ')})) return MULTICORE_K_RAISED;
        #{put};
        return multicore_out_len(&w);
      }
      static const char *#{f}_signature(void) { return "#{Suppify::Glue.signature(e)}"; }
    C
  end
  rows = lib.entries.map do |e|
    f = "#{worker.api}_#{e.func}"
    "  { \"#{e.name}\", #{f}_call, #{f}_signature, #{worker.api}_init, #{worker.api}_error_message },\n"
  end

  File.write(File.join(dir, "multicore_kernels.c"), <<~C)
    #include "multicore.h"
    #include "multicore_wire.h"
    #include "suppify/#{lib.name}.h"

    #{calls.join("\n")}
    const multicore_kernel_t multicore_kernels[] = {
    #{rows.join}  { NULL, NULL, NULL, NULL, NULL }
    };
  C
end
