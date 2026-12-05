vm = ENV.fetch('PICORB_VM', 'mruby')

MRuby::CrossBuild.new("multicore-rp2040-#{vm}") do |conf|
  conf.toolchain :gcc
  conf.cc.command = 'arm-none-eabi-gcc'
  conf.linker.command = 'arm-none-eabi-ld'
  conf.linker.flags << '-static'
  conf.archiver.command = 'arm-none-eabi-ar'
  conf.cc.host_command = 'gcc'
  conf.cc.flags << '-mcpu=cortex-m33'
  conf.cc.flags << '-mthumb'
  conf.cc.flags << '-ffunction-sections'
  conf.cc.flags << '-fdata-sections'
  conf.cc.defines << 'PICORB_PLATFORM_RP2'
  conf.cc.defines << 'NO_CLOCK_GETTIME=1'
  if vm == 'mruby'
    conf.cc.defines << 'MRB_TICK_UNIT=1'
    conf.cc.defines << 'MRB_TIMESLICE_TICK_COUNT=10'
    conf.cc.defines << 'MRB_UTF8_STRING'
    conf.cc.defines << 'MRB_INT32'
    conf.cc.defines << 'MRB_WORD_BOXING'
    conf.cc.defines << 'MRB_32BIT'
    conf.cc.defines << 'MRB_USE_CUSTOM_RO_DATA_P'
    conf.cc.defines << 'MRB_LINK_TIME_RO_DATA_P'
    conf.picoruby
  else
    conf.cc.defines << 'MRBC_TICK_UNIT=1'
    conf.cc.defines << 'MRBC_TIMESLICE_TICK_COUNT=10'
    conf.cc.defines << 'MRBC_REQUIRE_32BIT_ALIGNMENT=1'
    conf.cc.defines << 'PICORB_INT64'
    conf.femtoruby
  end
  conf.gembox 'minimum'
  conf.gem core: 'picoruby-machine'
  conf.gem gemdir: File.expand_path('../..', __dir__)
  conf.gem gemdir: File.expand_path('../kernels', __dir__)
end
