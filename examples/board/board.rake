desc 'Compile app.rb (or BOARD_APP) with the mrbc of BOARD_TARGET and write what the firmware build needs to BOARD_OUT'
task :board do
  build = MRuby.targets.fetch(ENV.fetch('BOARD_TARGET'))
  platform = ENV.fetch('BOARD_PLATFORM')
  out = ENV.fetch('BOARD_OUT')
  mkdir_p out
  sh build.mrbcfile, '-Bapp', "-o#{out}/app.c", ENV.fetch('BOARD_APP', File.expand_path('../app.rb', __dir__))
  ports = build.gems.flat_map { |gem| Dir.glob("#{gem.dir}/ports/{#{platform},common}/*.c").sort }
  includes = [*build.cc.include_paths, "#{build.build_dir}/mrbgems", *build.gems.flat_map { |gem| gem.cc.include_paths }].uniq
  defines = build.cc.defines.uniq.reject { |define| define.include?('"') }
  File.write("#{out}/libmruby.txt", "#{build.libmruby_static}\n")
  File.write("#{out}/libs.txt", build.products.grep(/libspinel_newlib/).map { |path| "#{path}\n" }.join)
  File.write("#{out}/ports.txt", ports.map { |path| "#{path}\n" }.join)
  File.write("#{out}/includes.txt", includes.map { |path| "#{path}\n" }.join)
  File.write("#{out}/defines.txt", defines.map { |define| "#{define}\n" }.join)
end
