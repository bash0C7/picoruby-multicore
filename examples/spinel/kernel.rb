module Calc
  #: (Integer) -> Integer
  def self.fib(n)
    a = 0
    b = 1
    n.times do
      t = (a + b) % 1_000_000_007
      a = b
      b = t
    end
    a
  end

  #: (Float) -> Float
  def self.half(x) = x / 2.0

  #: (String) -> String
  def self.greet(name) = "hi, " + name

  #: (Integer, Integer) -> Integer
  def self.div(a, b)
    raise ArgumentError, "divided by 0" if b == 0
    a / b
  end
end
