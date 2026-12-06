vm = ENV.fetch('PICORB_VM', 'mruby')

MRuby::CrossBuild.new(ENV.fetch('BOARD_TARGET', "multicore-esp32-#{vm}")) do |conf|
  conf.toolchain :gcc
  conf.cc.command = 'xtensa-esp32s3-elf-gcc'
  conf.linker.command = 'xtensa-esp32s3-elf-ld'
  conf.archiver.command = 'xtensa-esp32s3-elf-ar'
  conf.cc.host_command = 'gcc'
  conf.cc.flags << '-mlongcalls'
  conf.cc.defines << 'PICORB_PLATFORM_ESP32'
  conf.cc.defines << 'NDEBUG'
  if vm == 'mruby'
    conf.cc.defines << 'MRB_TICK_UNIT=10'
    conf.cc.defines << 'MRB_TIMESLICE_TICK_COUNT=1'
    conf.cc.defines << 'MRB_UTF8_STRING'
    conf.cc.defines << 'MRB_INT32'
    conf.cc.defines << 'MRB_WORD_BOXING'
    conf.cc.defines << 'MRB_32BIT'
    conf.picoruby
  else
    conf.cc.defines << 'MRBC_TICK_UNIT=10'
    conf.cc.defines << 'MRBC_TIMESLICE_TICK_COUNT=1'
    conf.cc.defines << 'MRBC_USE_FLOAT=2'
    conf.cc.defines << 'PICORB_INT64'
    conf.femtoruby(alloc_libc: false)
  end
  conf.gembox 'minimum'
  conf.gem core: 'picoruby-machine'
  if (kernel = ENV['SPINEL_KERNEL'])
    conf.gem gemdir: File.expand_path('../..', __dir__) do |spec|
      spec.kernel kernel, ENV.fetch('SPINEL_ENTRIES').split(',')
    end
    conf.gem gemdir: ENV.fetch('SPINEL_VM_GEM')
  else
    conf.gem gemdir: File.expand_path('../..', __dir__)
    conf.gem gemdir: File.expand_path('../kernels', __dir__)
  end
end
