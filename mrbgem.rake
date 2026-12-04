MRuby::Gem::Specification.new('picoruby-multicore') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'Run kernels on another core by name: Multicore.run(:name, args...)'

  spec.require_name = 'multicore'

  spec.add_dependency 'picoruby-msgpack', github: 'bash0C7/picoruby-msgpack', branch: 'main'

  spec.cc.include_paths << "#{dir}/include"

  if build.posix?
    spec.linker.libraries << 'pthread'
    spec.objs << "#{dir}/ports/posix/multicore.c".relative_path_from(dir).pathmap("#{build_dir}/%X.o")
  end
end
