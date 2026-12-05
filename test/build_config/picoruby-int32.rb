MRuby::Build.new('multicore-test-picoruby-int32') do |conf|
  conf.toolchain :gcc

  conf.cc.defines << 'PICORB_PLATFORM_POSIX'
  conf.cc.defines << 'MRB_TICK_UNIT=4'
  conf.cc.defines << 'MRB_TIMESLICE_TICK_COUNT=3'
  conf.cc.defines << 'PICORB_DEBUG'
  conf.cc.defines << 'MRB_INT32'
  conf.cc.defines << 'MRB_WORD_BOXING'
  conf.cc.defines << 'MRB_UTF8_STRING'

  conf.gem gemdir: File.expand_path('../..', __dir__)
  conf.gem gemdir: File.expand_path('../support', __dir__)
  conf.picoruby

  conf.linker.libraries << 'ssl'
  conf.linker.libraries << 'crypto'

  conf.gembox 'mruby-posix'
  conf.gembox 'minimum'
  conf.gembox 'core'
  conf.gembox 'stdlib'
  conf.gem core: 'picoruby-bin-picoruby'
  conf.gem core: 'picoruby-picotest'
end
