@moduledoc """
shousuu (小数, a decimal fraction): a Float as decimal digits, for any guest language that prints one. Every digit is exact: the Float is taken as the whole number and the power of two it is, and rounded once, to the even neighbour on a tie, as C, Python and Rust do.

    fixed(2.5, 0) #=> "2"
"""

use("moji", [:repeated])
use("retsu", [:last])
use("tsugiki/haba", %i[bits_of exponent])
use("tsugiki/keta", %i[compared plus raised_to shared text_of times up])

@doc """
parts: a Float that is a number, as `[below_zero, whole, power]`: its size is the whole number times two to that power.

    parts(-0.75) #=> [true, 6755399441055744, -53]
"""
def parts(x)
  bits = bits_of(x)
  held = bit_and(bits, 4_503_599_627_370_495)
  e = exponent(x)
  if e == 0
    [bits < 0, held, -1074]
  else
    [bits < 0, held + 4_503_599_627_370_496, e - 1075]
  end
end

@doc """
rounded: `a` over `b`, both whole and not below zero, to the nearest whole number, ties to the even one.

    map((n) -> rounded(n, 2), [1, 3, 4]) #=> [0, 2, 2]
"""
def rounded(a, b)
  s = shared(a, b)
  side = compared(times(s[1], 2), b)
  if side > 0 or side == 0 and odd_end?(s[0])
    plus(s[0], 1)
  else
    s[0]
  end
end

def odd_end?(n)
  shared(n, 2)[1] == 1
end

@doc """
tenfold: the size of a Float times ten to the `n`, rounded to a whole number.

    tenfold(1.25, 1) #=> 12
"""
def tenfold(x, n)
  p = parts(x)
  over = times(times(p[1], ten_to(n)), up(1, larger(p[2], 0)))
  rounded(over, times(ten_to(-n), up(1, larger(-p[2], 0))))
end

def larger(a, b)
  if a > b
    a
  else
    b
  end
end

def ten_to(n)
  raised_to(10, larger(n, 0))
end

@doc """
fixed: a Float with `places` digits behind its point.

    fixed(-0.05, 1) #=> "-0.1"
"""
def fixed(x, places)
  digits = text_of(tenfold(x, places), 10)
  wide = "#{repeated("0", larger(places + 1 - length(digits), 0))}#{digits}"
  cut = length(wide) - places
  cs = chars(wide)
  whole = join(take(cut, cs), "")
  shown = if places == 0
    whole
  else
    "#{whole}.#{join(drop(cut, cs), "")}"
  end
  "#{sign_of(x)}#{shown}"
end

@doc """
sign_of: the minus a Float is written with; the zero below zero has one.
"""
def sign_of(x)
  if bits_of(x) < 0
    "-"
  else
    ""
  end
end

@doc """
leading: the first `n` digits of a Float's size and the power of ten the first of them stands at.

    leading(1234.5, 3) #=> ["123", 3]
"""
def leading(x, n)
  if x == 0.0
    [repeated("0", n), 0]
  else
    settled(x, n, first_guess(x))
  end
end

def first_guess(x)
  p = parts(x)
  floor((p[2] + bits_long(p[1], 0) - 1) * 0.301029995663981)
end

def bits_long(n, i)
  if n == 0
    i
  else
    bits_long(shift_right(n, 1), i + 1)
  end
end

def settled(x, n, at)
  digits = text_of(tenfold(x, n - 1 - at), 10)
  if length(digits) > n
    settled(x, n, at + 1)
  elsif length(digits) < n
    settled(x, n, at - 1)
  else
    [digits, at]
  end
end

@doc """
shortest: the fewest digits that read back as the same Float, and the power of ten the first of them stands at.

    map(shortest, [0.1, 1500.0, 5.0e-324]) #=> [["1", -1], ["15", 3], ["5", -324]]
"""
def shortest(x)
  if x == 0.0
    ["0", 0]
  else
    halves = split(replace(to_s(x), "-", "~"), "e")
    at = if length(halves) == 2
      to_int(replace(halves[1], "~", "-"))
    else
      0
    end
    sides = split(replace(halves[0], "~", ""), ".")
    behind = if length(sides) == 2
      sides[1]
    else
      ""
    end
    told(chars("#{sides[0]}#{behind}"), at + length(sides[0]) - 1)
  end
end

def told(digits, at)
  if digits[0] == "0"
    told(retsu::rest(digits), at - 1)
  elsif last(digits) == "0"
    told(butlast(digits), at)
  else
    [join(digits, ""), at]
  end
end

test "a tie goes to the even digit, and what only looks like a tie does not"
  assert map((x) -> fixed(x, 0), [0.5, 1.5, 2.5, 3.5]) == %w[0 2 2 4]
  assert fixed(2.675, 2) == "2.67"
  assert fixed(1.005, 2) == "1.00"
end

test "the largest and the smallest Float are written in full"
  assert length(fixed(1.7976931348623157e308, 0)) == 309
  assert leading(5.0e-324, 3) == ["494", -324]
  assert leading(9.999, 2) == ["10", 1]
end

test "zero has digits too, and keeps its sign"
  assert fixed(0.0, 2) == "0.00"
  assert fixed(0.0 * -1.0, 1) == "-0.0"
  assert leading(0.0, 2) == ["00", 0]
  assert shortest(0.0) == ["0", 0]
end

test "tenfold"
  assert tenfold(1.25, 1) == 12
end

test "parts"
  assert parts(-0.75) == [true, 6_755_399_441_055_744, -53]
end
