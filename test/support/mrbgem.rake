MRuby::Gem::Specification.new('multicore-fake_kernels') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'The kernel table the picoruby-multicore tests run against'

  spec.add_dependency 'picoruby-multicore'

  spec.objs << "#{dir}/fake_kernels.c".relative_path_from(dir).pathmap("#{build_dir}/%X.o")
end
