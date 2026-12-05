require 'picotest'
require 'picotest-parallel'

test_dir, tmpdir, jobs = ARGV
exit Picotest::Runner.new(test_dir, tmpdir: tmpdir, require_name: 'multicore', load_path: File.dirname(test_dir)).run_parallel(jobs: Integer(jobs))
