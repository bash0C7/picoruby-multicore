MRuby::CrossBuild.new('multicore-test-picoruby32') do |conf|
  conf.toolchain :gcc
  conf.ports :posix

  conf.cc.defines << 'PICORB_PLATFORM_POSIX'
  conf.cc.defines << 'MRB_TICK_UNIT=4'
  conf.cc.defines << 'MRB_TIMESLICE_TICK_COUNT=3'
  conf.cc.defines << 'PICORB_DEBUG'
  conf.cc.defines << 'MRB_INT32'
  conf.cc.defines << 'MRB_WORD_BOXING'
  conf.cc.defines << 'MRB_32BIT'
  conf.cc.defines << 'MRB_UTF8_STRING'
  conf.cc.defines << '_TIME_BITS=64'
  conf.cc.defines << '_FILE_OFFSET_BITS=64'

  conf.cc.flags << '-m32'
  conf.linker.flags << '-m32'

  conf.gem gemdir: File.expand_path('../..', __dir__)
  conf.gem gemdir: File.expand_path('../support', __dir__)
  conf.picoruby(alloc_align: 4)

  conf.gem gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-bigint"
  conf.gembox 'mruby-posix'
  conf.gembox 'minimum'
  conf.gembox 'core'
  conf.gembox 'stdlib'
  conf.gem core: 'picoruby-bin-picoruby'
  conf.gem core: 'picoruby-picotest'
end
