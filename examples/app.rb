require 'multicore'

puts "scale_sum([1, 2, 3], 10) = #{Multicore.run(:scale_sum, [1, 2, 3], 10)}"

short = Multicore.spawn(:fib, 30)
long = Multicore.spawn(:fib, 40)
puts "fib(40) = #{long.value}"
puts "fib(30) = #{short.value}"

doubled = Multicore.open { |mc| mc.run(:dbl, [1.5, -0.25]) }
puts "dbl([1.5, -0.25]) = #{doubled.inspect}"
puts "running after open = #{Multicore.running?}"

puts "parity(7) = #{Multicore.run(:parity, 7).inspect}"
puts "div(7, 2) = #{Multicore.run(:div, 7, 2)}"

begin
  Multicore.run(:div, 7, 0)
rescue Multicore::KernelError => e
  puts "div(7, 0) raised Multicore::KernelError: #{e.message}"
end

begin
  Multicore.run(:sqrt, 2)
rescue Multicore::UnknownKernel => e
  puts "sqrt(2) raised Multicore::UnknownKernel: #{e.message}"
end

Multicore.close
puts "running after close = #{Multicore.running?}"
