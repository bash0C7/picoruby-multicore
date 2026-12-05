MRuby::Build.new('multicore-test-femtoruby') do |conf|
  conf.toolchain :gcc

  conf.cc.defines << 'PICORB_PLATFORM_POSIX'
  conf.cc.defines << 'PICORB_INT64'
  conf.cc.defines << 'MRBC_TICK_UNIT=4'
  conf.cc.defines << 'MRBC_TIMESLICE_TICK_COUNT=3'
  conf.cc.defines << 'MRBC_USE_STRING_UTF8'
  conf.cc.defines << 'MAX_SYMBOLS_COUNT=2000'

  conf.gem gemdir: File.expand_path('../..', __dir__)
  conf.gem gemdir: File.expand_path('../support', __dir__)
  conf.femtoruby

  conf.gembox 'minimum'
  conf.gembox 'core'
  conf.gem core: 'picoruby-picotest'
  conf.gem core: 'picoruby-metaprog'
  conf.gem core: 'picoruby-pack'
end
