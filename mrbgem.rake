require_relative 'spinel/kernel'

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

  def spec.kernel(path, entries)
    raise 'picoruby-multicore takes one spinel kernel file; require_relative the others from it' if @spinel_kernel
    @spinel_kernel = [File.expand_path(path), entries]
  end

  spec.post_user_config { MulticoreSpinel.setup(self, *@spinel_kernel) if @spinel_kernel }
end
