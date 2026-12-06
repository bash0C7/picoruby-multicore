require "fileutils"
require "open3"
require "rake"
require_relative "../../spinel/kernel"

spinel_mrbgem, spinel, out = ARGV
MulticoreSpinel.load_spinel_mrbgem(spinel_mrbgem)

here = __dir__
entries = %w[Calc.add Calc.half Calc.greet Calc.even? Calc.check Calc.nully Calc.blen Calc.ignore Calc.slot Calc.count]
lib = SpinelMrbgem::Spinel.new(bin: spinel).compile(File.join(here, "calc.rb"), entries, name: MulticoreSpinel::NAME)
gen = File.join(out, "gen")
FileUtils.rm_rf(out)
SpinelMrbgem::Mrbgem.generate(lib, gen)
table = File.join(out, "multicore_kernels.c")
File.write(table, MulticoreSpinel.table(lib))

sources = Dir[File.join(gen, "src", "*.c")].reject { File.basename(_1) == "binding.c" } + [table]
defines, includes, cflags = SpinelMrbgem::Mrbgem.compile_flags(lib, gen)
flags = defines.map { "-D#{_1}" } + includes.map { "-I#{_1}" } + cflags + ["-I#{File.join(here, '../../include')}"]
libs = lib.libs | (RbConfig::CONFIG["host_os"].include?("linux") ? ["crypt"] : [])
host = File.join(out, "host")
log, status = Open3.capture2e("cc", "-O1", "-w", *flags, File.join(here, "host.c"), *sources, *lib.ldflags,
                              *libs.map { "-l#{_1}" }, "-o", host)
abort "test/spinel: the host does not compile\n#{log}" unless status.success?
got, = Open3.capture2e(host)
want = File.read(File.join(here, "expected.txt"))
abort "test/spinel: the output differs from test/spinel/expected.txt\n--- got\n#{got}--- expected\n#{want}" unless got == want
puts "test/spinel: ok"
