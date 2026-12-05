require "fileutils"
require "open3"

suppify, spinel, out = ARGV
$LOAD_PATH.unshift(File.join(suppify, "lib"))
require "suppify"

here = __dir__
entries = %w[Calc.add Calc.half Calc.greet Calc.even? Calc.check Calc.nully Calc.blen Calc.ignore Calc.slot Calc.count]
lib = Suppify::Spinel.new(bin: spinel).compile(File.join(here, "calc.rb"), entries, name: "calc")
glue = Object.new.instance_eval(File.read(File.join(here, "../../suppify/glue.rb")), "suppify/glue.rb")
spec = Object.new
def spec.add_dependency(*) = nil
gen = File.join(out, "gen")
FileUtils.rm_rf(out)
Suppify::Mrbgem.generate(lib, gen, vm: false, workers: 1, glue: ->(l, insts, d) { glue.(spec, l, insts, d) })

sources = Dir[File.join(gen, "src", "*.c")].reject { File.basename(_1) == "binding.c" } + Dir[File.join(gen, "src", "glue", "*.c")]
flags = lib.defines.map { "-D#{_1}" } + lib.cflags + ["-I#{gen}/src", "-I#{gen}/include", "-I#{File.join(here, '../../include')}"]
libs = lib.libs | (RbConfig::CONFIG["host_os"].include?("linux") ? ["crypt"] : [])
host = File.join(out, "host")
log, status = Open3.capture2e("cc", "-O1", "-w", *flags, File.join(here, "host.c"), *sources, *lib.ldflags,
                              *libs.map { "-l#{_1}" }, "-o", host)
abort "test/suppify: the host does not compile\n#{log}" unless status.success?
got, = Open3.capture2e(host)
want = File.read(File.join(here, "expected.txt"))
abort "test/suppify: the output differs from test/suppify/expected.txt\n--- got\n#{got}--- expected\n#{want}" unless got == want
puts "test/suppify: ok"
