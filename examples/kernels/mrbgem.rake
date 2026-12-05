MRuby::Gem::Specification.new('multicore-example_kernels') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'The kernel table the picoruby-multicore examples call'

  spec.add_dependency 'picoruby-multicore'

  spec.cc.include_paths << "#{dir}/../../include"
end
