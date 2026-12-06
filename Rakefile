require 'etc'
require 'json'
require_relative 'spinel/kernel'

PICORUBY_COMMIT = 'd7953f109e3856b588ce7883b7ac702f63a2aec7'
PICORUBY_SUBMODULES = {
  '.' => %w[
    mrbgems/mruby-bin-mrbc
    mrbgems/mruby-compiler
    mrbgems/picoruby-mruby/lib/mruby
    mrbgems/picoruby-mrubyc/lib/mrubyc
    mrbgems/picoruby-machine/lib/estalloc
    mrbgems/picoruby-littlefs/lib/littlefs
  ],
  'mrbgems/mruby-compiler' => %w[lib/prism]
}
PICOTEST_PARALLEL_COMMIT = '4f5b9da2580d0db589ac41de9c24d3db81d532f6'
SPINEL_ENTRIES = %w[Calc.fib Calc.half Calc.greet Calc.div]

BUILD = File.join(__dir__, 'build')
EXAMPLES = File.join(__dir__, 'examples')
PICORUBY = ENV.fetch('PICORUBY_DIR', File.join(BUILD, 'picoruby'))
PICOTEST_PARALLEL = ENV.fetch('PICOTEST_PARALLEL_DIR', File.join(BUILD, 'picoruby-picotest-parallel'))
PICO_SDK = File.join(PICORUBY, 'mrbgems/picoruby-r2p2/lib/pico-sdk')
SPINEL_MRBGEM = ENV.fetch('SPINEL_MRBGEM_DIR', File.join(BUILD, "spinel-mrbgem-#{MulticoreSpinel::COMMIT}"))
SPINEL = File.join(ENV.fetch('SPINEL_DIR', File.join(BUILD, "spinel-for-spinel-mrbgem-#{MulticoreSpinel::COMMIT}")), 'spinel')
VMS = { 'mruby' => 'picoruby', 'mrubyc' => 'femtoruby' }
TEST_BUILDS = { 'picoruby' => 'picoruby', 'picoruby-int32' => 'picoruby', 'femtoruby' => 'femtoruby', 'picoruby32' => 'picoruby' }
QEMU_TIMEOUT = 120

def fetch(repo, commit, dir, submodules = {})
  sh 'git', 'init', '-q', dir
  sh 'git', '-C', dir, 'fetch', '-q', '--depth', '1', repo, commit
  sh 'git', '-C', dir, 'checkout', '-q', 'FETCH_HEAD'
  submodules.each do |parent, paths|
    paths.each { |path| sh 'git', '-C', File.join(dir, parent), 'submodule', 'update', '--init', '--depth', '1', path }
  end
end

file(PICORUBY) { fetch('https://github.com/picoruby/picoruby.git', PICORUBY_COMMIT, PICORUBY, PICORUBY_SUBMODULES) }
file(PICOTEST_PARALLEL) { fetch('https://github.com/bash0C7/picoruby-picotest-parallel.git', PICOTEST_PARALLEL_COMMIT, PICOTEST_PARALLEL) }
file(SPINEL_MRBGEM) { fetch(MulticoreSpinel::REPO, MulticoreSpinel::COMMIT, SPINEL_MRBGEM) }
file(SPINEL) do
  Rake::Task[SPINEL_MRBGEM].invoke
  dir = File.dirname(SPINEL)
  fetch('https://github.com/matz/spinel.git', File.read(File.join(SPINEL_MRBGEM, 'spinel.pin')).strip, dir)
  sh 'make', '-C', dir, 'deps'
  sh 'make', '-C', dir, "-j#{Etc.nprocessors}"
end
file(File.join(PICO_SDK, 'lib/tinyusb/src') => PICORUBY) do
  sh 'git', '-C', PICORUBY, 'submodule', 'update', '--init', '--depth', '1', 'mrbgems/picoruby-r2p2/lib/pico-sdk'
  sh 'git', '-C', PICO_SDK, 'submodule', 'update', '--init', '--depth', '1', 'lib/tinyusb'
end

def check(label, output, expected = File.join(EXAMPLES, 'expected.txt'))
  want = File.read(expected)
  if output == want
    puts "#{label}: ok"
  else
    abort "#{label}: the output differs from #{expected.delete_prefix("#{__dir__}/")}\n--- got\n#{output}--- expected\n#{want}"
  end
end

def build_board(platform, vm, name: platform, env: {})
  out = File.join(BUILD, "#{name}-#{vm}")
  env = { 'MRUBY_CONFIG' => File.join(EXAMPLES, platform, 'build_config.rb'), 'PICORB_VM' => vm,
          'BOARD_TARGET' => "multicore-#{name}-#{vm}", 'BOARD_PLATFORM' => platform, 'BOARD_OUT' => out }.merge(env)
  sh env, 'rake', '-C', PICORUBY, '--rakelibdir', File.join(EXAMPLES, 'board'), 'all', 'board'
  out
end

def spinel_env
  gems = File.join(BUILD, 'spinel-gems')
  sh({ 'SPINEL' => SPINEL }, FileUtils::RUBY, File.join(SPINEL_MRBGEM, 'spinel-mrbgem.rb'), File.join(EXAMPLES, 'spinel/kernel.rb'),
     *SPINEL_ENTRIES, '-o', 'calc', '-d', gems)
  { 'SPINEL' => SPINEL, 'SPINEL_MRBGEM_DIR' => SPINEL_MRBGEM, 'SPINEL_VM_GEM' => File.join(gems, 'picoruby-calc') }
end

def run_esp32(label, out, expected)
  want = File.read(expected)
  idf = File.join(out, 'idf')
  sh 'idf.py', '-C', File.join(EXAMPLES, 'esp32'), '-B', idf, '-D', 'IDF_TARGET=esp32s3',
     '-D', "SDKCONFIG=#{idf}/sdkconfig", '-D', "BOARD_OUT=#{out}", 'build'
  flash_mb = File.read(File.join(idf, 'sdkconfig'))[/^CONFIG_ESPTOOLPY_FLASHSIZE="(\d+)MB"/, 1]
  flash = "\xff".b * (Integer(flash_mb) << 20)
  JSON.parse(File.read(File.join(idf, 'flasher_args.json')))['flash_files'].each do |addr, path|
    image = File.binread(File.join(idf, path))
    flash[Integer(addr, 16), image.bytesize] = image
  end
  File.binwrite(File.join(idf, 'flash.bin'), flash)
  uart = run_qemu(File.join(idf, 'flash.bin'), want.lines.last)
  File.write(File.join(out, 'uart.log'), uart)
  lines = uart.lines.grep_v(/\A(\e\[[\d;]*m)?[IWE] \(\d+\) /)
  first = lines.index(want.lines.first)
  last = lines.rindex(want.lines.last)
  check label, first && last ? lines[first..last].join : uart, expected
end

def run_qemu(flash, last_line)
  uart = +''
  IO.popen(['qemu-system-xtensa', '-M', 'esp32s3', '-nographic', '-serial', 'mon:stdio',
            '-drive', "file=#{flash},if=mtd,format=raw",
            '-global', 'driver=timer.esp32s3.timg,property=wdt_disable,value=true'], err: [:child, :out]) do |io|
    deadline = Time.now + QEMU_TIMEOUT
    until uart.gsub("\r\n", "\n").include?(last_line)
      left = deadline - Time.now
      break if left <= 0 || IO.select([io], nil, nil, left).nil?
      begin
        uart << io.readpartial(4096)
      rescue EOFError
        break
      end
    end
    Process.kill(:TERM, io.pid)
  end
  uart.gsub("\r\n", "\n")
end

namespace :test do
  TEST_BUILDS.each do |config, bin|
    desc "Run the tests on PicoRuby built with test/build_config/#{config}.rb"
    task config => [PICORUBY, PICOTEST_PARALLEL] do
      name = "multicore-test-#{config}"
      sh({ 'MRUBY_CONFIG' => File.join(__dir__, "test/build_config/#{config}.rb") }, 'rake', '-C', PICORUBY, 'all')
      mkdir_p File.join(BUILD, 'tmp', config)
      sh({ 'RUBY' => File.join(PICORUBY, 'build', name, 'bin', bin) }, FileUtils::RUBY,
         '-I', File.join(PICORUBY, 'mrbgems/picoruby-picotest/mrblib'), '-I', File.join(PICOTEST_PARALLEL, 'mrblib'),
         File.join(__dir__, 'test/run.rb'), File.join(__dir__, 'test'), File.join(BUILD, 'tmp', config), '3')
    end
  end

  desc 'Run test/c/engine_test.c under ThreadSanitizer and AddressSanitizer'
  task :c do
    sh File.join(__dir__, 'test/c/run.sh')
  end

  desc 'Call the kernel table spinel/kernel.rb writes over a spinel kernel from test/spinel/host.c'
  task spinel: [SPINEL_MRBGEM, SPINEL] do
    sh FileUtils::RUBY, File.join(__dir__, 'test/spinel/run.rb'), SPINEL_MRBGEM, SPINEL, File.join(BUILD, 'tmp', 'spinel')
  end
end

namespace :examples do
  namespace :posix do
    VMS.each do |vm, bin|
      desc "Run app.rb on PicoRuby for this machine on the #{vm} VM and compare its output with expected.txt"
      task vm => PICORUBY do
        sh({ 'MRUBY_CONFIG' => File.join(EXAMPLES, 'posix/build_config.rb'), 'PICORB_VM' => vm }, 'rake', '-C', PICORUBY, 'all')
        output = IO.popen([File.join(PICORUBY, "build/multicore-example-#{vm}/bin", bin), File.join(EXAMPLES, 'app.rb')],
                          err: [:child, :out], &:read)
        check "posix #{vm}", output
      end
    end
  end

  namespace :spinel do
    namespace :posix do
      VMS.each do |vm, bin|
        desc "Run examples/spinel/app.rb, with the kernels spec.kernel builds from examples/spinel/kernel.rb, on PicoRuby for this machine on the #{vm} VM"
        task vm => [PICORUBY, SPINEL_MRBGEM, SPINEL] do
          env = spinel_env.merge('MRUBY_CONFIG' => File.join(EXAMPLES, 'spinel/build_config.rb'), 'PICORB_VM' => vm)
          sh(env, 'rake', '-C', PICORUBY, 'all')
          output = IO.popen([File.join(PICORUBY, "build/multicore-spinel-#{vm}/bin", bin), File.join(EXAMPLES, 'spinel/app.rb')],
                            err: [:child, :out], &:read)
          check "spinel posix #{vm}", output, File.join(EXAMPLES, 'spinel/expected.txt')
        end
      end
    end

    namespace :esp32 do
      VMS.each_key do |vm|
        desc "Build the ESP32-S3 firmware that runs examples/spinel/app.rb on the #{vm} VM, run it on QEMU and compare its output with examples/spinel/expected.txt (needs the ESP-IDF environment)"
        task vm => [PICORUBY, SPINEL_MRBGEM, SPINEL] do
          env = spinel_env.merge('SPINEL_KERNEL' => File.join(EXAMPLES, 'spinel/kernel.rb'), 'SPINEL_ENTRIES' => SPINEL_ENTRIES.join(','),
                                 'BOARD_APP' => File.join(EXAMPLES, 'spinel/app.rb'))
          out = build_board('esp32', vm, name: 'esp32-spinel', env:)
          run_esp32("spinel esp32 #{vm}", out, File.join(EXAMPLES, 'spinel/expected.txt'))
        end
      end
    end

    %w[posix esp32].each do |platform|
      desc "Run the spinel example on #{platform}, on both VMs"
      task platform => VMS.keys.map { |vm| "examples:spinel:#{platform}:#{vm}" }
    end
  end

  namespace :esp32 do
    VMS.each_key do |vm|
      desc "Build the ESP32-S3 firmware that runs app.rb on the #{vm} VM, run it on QEMU and compare its output with expected.txt (needs the ESP-IDF environment)"
      task vm => PICORUBY do
        run_esp32("esp32 #{vm}", build_board('esp32', vm), File.join(EXAMPLES, 'expected.txt'))
      end
    end
  end

  namespace :rp2040 do
    VMS.each_key do |vm|
      desc "Build the Raspberry Pi Pico 2 W firmware that runs app.rb on the #{vm} VM"
      task vm => [PICORUBY, File.join(PICO_SDK, 'lib/tinyusb/src')] do
        out = build_board('rp2040', vm)
        cmake = File.join(out, 'cmake')
        sh 'cmake', '-S', File.join(EXAMPLES, 'rp2040'), '-B', cmake, '-D', 'PICO_BOARD=pico2_w',
           '-D', "PICO_SDK_PATH=#{PICO_SDK}", '-D', "BOARD_OUT=#{out}"
        sh 'cmake', '--build', cmake
        elf = File.join(cmake, 'multicore_example.elf')
        symbols = IO.popen(['arm-none-eabi-nm', elf], &:read)
        abort "rp2040 #{vm}: the worker loop is not in RAM in #{elf}" unless symbols.match?(/^2\h{7} t worker_main$/)
        puts "rp2040 #{vm}: #{File.join(cmake, 'multicore_example.uf2')}"
      end
    end
  end

  %w[posix esp32 rp2040].each do |platform|
    desc "Run every #{platform} example task, on both VMs"
    task platform => VMS.keys.map { |vm| "examples:#{platform}:#{vm}" }
  end
end
