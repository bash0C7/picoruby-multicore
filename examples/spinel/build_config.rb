vm = ENV.fetch('PICORB_VM', 'mruby')

MRuby::Build.new("multicore-spinel-#{vm}") do |conf|
  conf.toolchain :gcc

  conf.cc.defines << 'PICORB_PLATFORM_POSIX'
  conf.gem gemdir: File.expand_path('../..', __dir__) do |spec|
    spec.kernel File.join(__dir__, 'kernel.rb'), %w[Calc.fib Calc.half Calc.greet Calc.div]
  end
  conf.gem gemdir: ENV.fetch('SPINEL_VM_GEM')

  if vm == 'mruby'
    conf.cc.defines << 'MRB_TICK_UNIT=4'
    conf.cc.defines << 'MRB_TIMESLICE_TICK_COUNT=3'
    conf.cc.defines << 'MRB_INT64'
    conf.cc.defines << 'MRB_NO_BOXING'
    conf.cc.defines << 'MRB_UTF8_STRING'
    conf.picoruby
  else
    conf.cc.defines << 'MRBC_TICK_UNIT=4'
    conf.cc.defines << 'MRBC_TIMESLICE_TICK_COUNT=3'
    conf.cc.defines << 'PICORB_INT64'
    conf.cc.defines << 'MRBC_USE_STRING_UTF8'
    conf.femtoruby
  end

  conf.gembox 'minimum'
  conf.gembox 'core'
end
