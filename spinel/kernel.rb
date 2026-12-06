require 'fileutils'

module MulticoreSpinel
  REPO = 'https://github.com/bash0C7/spinel-mrbgem.git'
  COMMIT = 'eaa6e8792edc679910374e70c2ecac911bd4e81b'
  NAME = 'kernel'

  module_function

  def checkout(dir)
    return ENV['SPINEL_MRBGEM_DIR'] if ENV['SPINEL_MRBGEM_DIR']
    head = File.directory?(File.join(dir, '.git')) && IO.popen(['git', '-C', dir, 'rev-parse', 'HEAD'], &:read).strip
    return dir if head == COMMIT
    FileUtils.rm_rf(dir)
    Rake::FileUtilsExt.sh 'git', 'init', '-q', dir
    Rake::FileUtilsExt.sh 'git', '-C', dir, 'fetch', '-q', '--depth', '1', REPO, COMMIT
    Rake::FileUtilsExt.sh 'git', '-C', dir, 'checkout', '-q', 'FETCH_HEAD'
    dir
  end

  def load_spinel_mrbgem(dir)
    lib = File.join(dir, 'lib')
    $LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
    require 'spinel_mrbgem'
    loaded = File.dirname($LOADED_FEATURES.find { _1.end_with?('/spinel_mrbgem.rb') })
    sources = ->(root) { Dir.glob('**/*.rb', base: root).sort.to_h { [_1, File.read(File.join(root, _1))] } }
    return if sources.(loaded) == sources.(lib)
    raise "#{loaded} is another spinel-mrbgem than #{lib}; write this build's spinel-mrbgem gem with spinel-mrbgem #{COMMIT}"
  end

  def setup(spec, kernel, entries)
    load_spinel_mrbgem(checkout(File.join(spec.build.build_dir, 'spinel-mrbgem')))
    mrbgem = SpinelMrbgem::Mrbgem
    lib = SpinelMrbgem::Spinel.new.compile(kernel, entries, name: NAME, cc: mrbgem.target_cc(spec.build))
    dir = File.join(spec.build_dir, 'kernel')
    gen = File.join(dir, 'gen')
    tables = File.join(dir, 'table')
    objdir = File.join(dir, 'obj')
    mrbgem.generate(lib, gen)
    FileUtils.mkdir_p(tables)
    table = File.join(tables, 'multicore_kernels.c')
    text = table(lib)
    File.write(table, text) unless File.file?(table) && File.read(table) == text
    [File.join(gen, 'src'), tables].each do |sources|
      spec.cc.define_rules(objdir, sources) { mrbgem.add_flags(spec.cc.clone, lib, gen).tap { _1.flags << '-fno-common' } }
    end
    mrbgem.link(spec, lib, spec.objfile(File.join(objdir, 'newlib', 'sp_newlib')))
    sources = Dir[File.join(gen, 'src', '*.c')].sort - [File.join(gen, 'src', 'binding.c')] + [table]
    objs = sources.map { spec.objfile(File.join(objdir, File.basename(_1, '.c'))) }
    out = spec.objfile(File.join(dir, 'kernels'))
    Rake::FileTask.define_task(out => [*objs, __FILE__]) { seal(spec.build, out, objs) }
    spec.objs << out
  end

  def seal(build, out, objs)
    *wrapper, cc = build.cc.command.split
    machine = SpinelMrbgem::Mrbgem.machine_flags(build)
    if IO.popen([cc, '-dumpmachine'], &:read).include?('apple')
      File.write("#{out}.exports", "_multicore_kernels\n")
      Rake::FileUtilsExt.sh(*wrapper, cc, *machine, '-r', '-nostdlib', "-Wl,-exported_symbols_list,#{out}.exports", '-o', out, *objs)
    else
      Rake::FileUtilsExt.sh(*wrapper, cc, *machine, '-r', '-nostdlib', '-o', "#{out}.r", *objs)
      Rake::FileUtilsExt.sh(cc.sub(/(gcc|clang|cc)(-[\d.]+)?\z/, 'objcopy'), '--keep-global-symbol=multicore_kernels', "#{out}.r", out)
    end
  end

  def table(lib)
    names = lib.entries.map(&:name)
    twice = names.select { names.count(_1) > 1 }.uniq
    raise "picoruby-multicore looks kernels up by method name, and more than one module has #{twice.join(', ')}" unless twice.empty?
    calls = lib.entries.map do |e|
      args, ret = SpinelMrbgem::Glue.types(e)
      f = "#{lib.name}_#{e.func}"
      locals = args.each_with_index.map { |t, i| t.kind == :str ? "const char *s#{i}; size_t n#{i};" : "#{t.c} a#{i};" }
      locals << (ret.kind == :str ? 'const char *ret; size_t ret_len;' : "#{ret.c} ret;") unless ret.kind == :void
      reads = args.each_with_index.map { |t, i| t.kind == :str ? "multicore_get_str(&r, &s#{i}, &n#{i})" : "multicore_get_#{t.kind}(&r, &a#{i})" }
      pass = args.each_with_index.flat_map { |t, i| t.kind == :str ? ["s#{i}", "n#{i}"] : ["a#{i}"] }
      pass += ret.kind == :str ? ['&ret', '&ret_len'] : ['&ret'] unless ret.kind == :void
      put = case ret.kind
            when :void then 'multicore_put_nil(&w)'
            when :str then 'multicore_put_str(&w, ret, ret_len)'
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
        static const char *#{f}_signature(void) { return "#{SpinelMrbgem::Glue.signature(e)}"; }
      C
    end
    rows = lib.entries.map do |e|
      f = "#{lib.name}_#{e.func}"
      "  { \"#{e.name}\", #{f}_call, #{f}_signature, #{lib.name}_init, #{lib.name}_error_message },\n"
    end
    <<~C
      #include "multicore.h"
      #include "multicore_wire.h"
      #include "spinel_mrbgem/#{lib.name}.h"

      #{calls.join("\n")}
      const multicore_kernel_t multicore_kernels[] = {
      #{rows.join}  { NULL, NULL, NULL, NULL, NULL }
      };
    C
  end
end
