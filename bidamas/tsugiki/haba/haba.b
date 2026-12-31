@moduledoc """
haba: numbers of a fixed width. An unsigned 64-bit number is held as the Int with the same bits, so the words that read its size say so in their name. Integers wrap, trap or saturate at their width, and a float rounds to its own.

    show_u64(-1) #=> "18446744073709551615"
"""

use("kazu", [:abs])

use("seikika", %i[bits_float float_bits])
use("tsugiki/nagare", %i[missing trap])

MASK = 4_294_967_295

SMALLEST = shift_left(1, 63)

LARGEST = bit_not(SMALLEST)

def negative_bits?(n)
  n < 0
end

@doc """
wrap_add: the low 64 bits of a sum.

    wrap_add(9_223_372_036_854_775_807, 1) == shift_left(1, 63) #=> true
"""
def wrap_add(a, b)
  wrapping_add(a, b)
end

def add_halves(a, b)
  low = bit_and(a, MASK) + bit_and(b, MASK)
  high = shift_right_logical(a, 32) +
    shift_right_logical(b, 32) +
    shift_right_logical(low, 32)
  bit_or(shift_left(high, 32), bit_and(low, MASK))
end

def wrap_neg(a)
  wrap_add(bit_not(a), 1)
end

def wrap_sub(a, b)
  wrapping_sub(a, b)
end

def wrap_mul(a, b)
  wrapping_mul(a, b)
end

def mul_halves(a, b)
  al = bit_and(a, MASK)
  ah = shift_right_logical(a, 32)
  bl = bit_and(b, MASK)
  bh = shift_right_logical(b, 32)
  cross = wrap_add(half_mul(al, bh), half_mul(ah, bl))
  wrap_add(half_mul(al, bl), shift_left(bit_and(cross, MASK), 32))
end

@doc """
half_mul: the low 64 bits of a product of two numbers below 2^32.

    half_mul(3, 4) #=> 12
"""
def half_mul(a, b)
  low = a * bit_and(b, 65535)
  high = a * shift_right_logical(b, 16)
  wrap_add(low, shift_left(high, 16))
end

@doc """
below: whether `a` is less than `b`, both unsigned.

    below(1, -1) #=> true
"""
def below(a, b)
  if a < 0 == (b < 0)
    a < b
  else
    b < 0
  end
end

def add_u64(a, b)
  r = wrapping_add(a, b)
  if (a < 0 or b < 0) and below(r, a)
    trap("add overflow")
  end
  r
end

def sub_u64(a, b)
  if below(a, b)
    trap("sub overflow")
  end
  wrap_sub(a, b)
end

def mul_u64(a, b)
  if a >= 0 and b >= 0 and a < 2_147_483_648 and b < 2_147_483_648
    a * b
  else
    mul_u64_wide(a, b)
  end
end

def mul_u64_wide(a, b)
  if mul_overflows?(a, b)
    trap("mul overflow")
  end
  wrap_mul(a, b)
end

def mul_overflows?(a, b)
  if a == 0 or b == 0
    false
  elsif a > 0 and b > 0 and a < MASK and b < MASK
    false
  else
    below(div_u64(-1, b), a)
  end
end

@doc """
div_u64: the quotient of two unsigned numbers.

    show_u64(div_u64(-1, 10)) #=> "1844674407370955161"
"""
def div_u64(a, b)
  if b == 0
    trap("division by zero")
  elsif b < 0
    if below(a, b)
      0
    else
      1
    end
  elsif a >= 0
    (a - a % b) / b
  else
    half = shift_right_logical(a, 1)
    q = shift_left((half - half % b) / b, 1)
    if below(wrap_sub(a, wrap_mul(q, b)), b)
      q
    else
      q + 1
    end
  end
end

def rem_u64(a, b)
  wrap_sub(a, wrap_mul(div_u64(a, b), b))
end

def held(low, high, n, what)
  if n < low or n > high
    trap("#{what} overflow")
  end
  n
end

def add_in(low, high, a, b)
  held(low, high, a + b, "add")
rescue _e
  trap("add overflow")
end

def sub_in(low, high, a, b)
  held(low, high, a - b, "sub")
rescue _e
  trap("sub overflow")
end

def mul_in(low, high, a, b)
  held(low, high, a * b, "mul")
rescue _e
  trap("mul overflow")
end

@doc """
rem_in: the remainder of a division that truncates, with the sign of `a`.

    rem_in(-7, 2) #=> -1
"""
def rem_in(a, b)
  if b == 0
    trap("division by zero")
  end
  r = if b == -1
    0
  else
    a % b
  end
  if a < 0 and r != 0
    r - abs(b)
  else
    r
  end
end

@doc """
div_in: the quotient of a division that truncates.

    div_in(-128, 127, -7, 2) #=> -3
"""
def div_in(low, high, a, b)
  r = rem_in(a, b)
  if a == low and b == -1
    trap("div overflow")
  end
  held(low, high, (a - r) / b, "div")
end

def neg_in(low, high, a)
  if a == low and low != 0
    trap("neg overflow")
  end
  held(low, high, -a, "neg")
end

def shifted(bits, n)
  if n < 0 or n >= bits
    trap("shift by #{n} in #{bits} bits")
  end
  n
end

def shl(bits, signed, a, n)
  fit(bits, signed, shift_left(a, shifted(bits, n)))
end

def shr(bits, signed, a, n)
  k = shifted(bits, n)
  if signed
    shift_right(a, k)
  else
    shift_right_logical(a, k)
  end
end

def flip_bits(bits, signed, a)
  fit(bits, signed, bit_not(a))
end

@doc """
fit: the low `bits` bits of a number, read as signed or not.

    [fit(8, true, 255), fit(8, false, -1)] #=> [-1, 255]
"""
def fit(bits, signed, a)
  if bits == 64
    a
  else
    low = bit_and(a, shift_left(1, bits) - 1)
    if signed and low >= shift_left(1, bits - 1)
      low - shift_left(1, bits)
    else
      low
    end
  end
end

@doc """
show_u64: an unsigned number in decimal.

    show_u64(shift_left(1, 63)) #=> "9223372036854775808"
"""
def show_u64(n)
  if n >= 0
    to_s(n)
  else
    "#{div_u64(n, 10)}#{rem_u64(n, 10)}"
  end
end

INTS = {
  "u8" => [8, false],
  "u16" => [16, false],
  "u32" => [32, false],
  "u64" => [64, false],
  "i8" => [8, true],
  "i16" => [16, true],
  "i32" => [32, true],
  "i64" => [64, true]
}

@doc """
limits: the smallest and the largest number of an integer type, a u64 by its bits.

    limits("i8") #=> [-128, 127]
"""
def limits(t)
  spec = get(INTS, t)
  bits = spec[0]
  if t == "u64"
    [0, -1]
  elsif t == "i64"
    [SMALLEST, LARGEST]
  elsif spec[1]
    [-shift_left(1, bits - 1), shift_left(1, bits - 1) - 1]
  else
    [0, shift_left(1, bits) - 1]
  end
end

def exact(t, op, a, b)
  l = limits(t)
  if t == "u64"
    if op == "add"
      add_u64(a, b)
    elsif op == "sub"
      sub_u64(a, b)
    elsif op == "mul"
      mul_u64(a, b)
    elsif op == "div"
      div_u64(a, b)
    elsif op == "rem"
      rem_u64(a, b)
    elsif a == 0
      0
    else
      trap("neg overflow")
    end
  elsif op == "add"
    add_in(l[0], l[1], a, b)
  elsif op == "sub"
    sub_in(l[0], l[1], a, b)
  elsif op == "mul"
    mul_in(l[0], l[1], a, b)
  elsif op == "div"
    div_in(l[0], l[1], a, b)
  elsif op == "rem"
    if a == l[0] and b == -1
      trap("rem overflow")
    end
    rem_in(a, b)
  else
    neg_in(l[0], l[1], a)
  end
end

def wrapping(t, op, a, b)
  spec = get(INTS, t)
  r = if op == "add"
    wrap_add(a, b)
  elsif op == "sub"
    wrap_sub(a, b)
  elsif op == "mul"
    wrap_mul(a, b)
  elsif op == "neg"
    wrap_neg(a)
  elsif op == "shl"
    shift_left(a, bit_and(b, spec[0] - 1))
  else
    missing("wrapping_#{op}")
  end
  fit(spec[0], spec[1], r)
end

def saturating(t, op, a, b)
  exact(t, op, a, b)
rescue :guest_trap
  nearest(t, op, a, b)
end

def nearest(t, op, a, b)
  l = limits(t)
  low = if t == "u64"
    op == "sub"
  elsif op == "add"
    b < 0
  elsif op == "sub"
    b > 0
  else
    a < 0 != (b < 0)
  end
  if low
    l[0]
  else
    l[1]
  end
end

@doc """
converted: a number of type `from` as one of type `to`.

    converted("i64", "u8", 300) #=> 44
"""
def converted(from, to, x)
  if member?(to, %w[f16 f32 f64])
    wide = if from == "u64" and x < 0
      to_float(bit_or(shift_right_logical(x, 1), bit_and(x, 1))) * 2.0
    else
      to_float(x)
    end
    narrowed(to, wide)
  else
    n = if x == true
      1
    elsif x == false
      0
    elsif float?(x) and x != x
      0
    elsif float?(x) and
        (x >= 9200000000000000000.0 or x <= -9200000000000000000.0)
      clamped(to, x)
    elsif float?(x)
      to_int(
        if x < 0
          ceiling(x)
        else
          floor(x)
        end
      )
    else
      x
    end
    spec = get(INTS, to)
    fit(spec[0], spec[1], n)
  end
end

def bit_count(n, i, acc)
  if i == 64
    acc
  else
    bit_count(n, i + 1, acc + bit_and(shift_right_logical(n, i), 1))
  end
end

def trailing(n, bits, i)
  if i == bits or bit_and(shift_right_logical(n, i), 1) == 1
    i
  else
    trailing(n, bits, i + 1)
  end
end

def leading(n, bits, i)
  if i == bits or bit_and(shift_right_logical(n, bits - 1 - i), 1) == 1
    i
  else
    leading(n, bits, i + 1)
  end
end

def less_num(t, a, b)
  if t == "u64"
    below(a, b)
  else
    a < b
  end
end

@doc """
whole_float: a double rounded to a whole one, its sign kept at zero; one too large to have a fraction is whole already.

    whole_float((x) -> floor(x), 2.5) #=> 2.0
"""
def whole_float(round_it, a)
  if a != a or abs(a) >= 4503599627370496.0
    a
  else
    r = to_float(round_it(a))
    if r == 0.0 and below_zero?(a)
      0.0 * -1.0
    else
      r
    end
  end
end

@doc """
chosen_float: the smaller or the larger of two doubles as IEEE-754 names them: a number before not-a-number, and -0.0 below 0.0.

    chosen_float("min", 1.0, 2.0) #=> 1.0
"""
def chosen_float(name, a, b)
  if a != a
    b
  elsif b != b
    a
  elsif a == b
    if below_zero?(a) == (name == "min")
      a
    else
      b
    end
  elsif a < b == (name == "min")
    a
  else
    b
  end
end

@doc """
fused: `a * b + c` with one rounding, from the exact error of the product and of each sum, the last of them rounded to odd.

    fused("f64", 2.0, 3.0, 1.0) #=> 7.0
"""
def fused(t, a, b, c)
  if t == "f64" and
      finite_all?([a, b, c]) and
      (abs(a * b) == INFINITE or abs(a * b + c) == INFINITE)
    fused_once(t, a * 0.5, b, c * 0.5) * 2.0
  elsif t == "f64" and abs(a) > 1.0e290 and finite_all?([a, b])
    fused_once(t, a / two_to(60), b * two_to(60), c)
  elsif t == "f64" and abs(b) > 1.0e290 and finite_all?([a, b])
    fused_once(t, a * two_to(60), b / two_to(60), c)
  else
    fused_once(t, a, b, c)
  end
end

def finite_all?(xs)
  not any?((x) -> x != x or abs(x) == INFINITE, xs)
end

def fused_once(t, a, b, c)
  near = narrowed(t, a * b + c)
  if near != near or
      abs(near) == INFINITE or
      a * b == 0.0 or
      c == 0.0 and abs(a * b) > 1.0e-200
    near
  elsif t != "f64"
    narrowed(t, odd_sum(a * b, c))
  else
    p = a * b
    e = product_error(a, b, p)
    low = two_sum(c, e)
    high = two_sum(p, low[0])
    high[0] + odd_sum(high[1], low[1])
  end
end

def product_error(a, b, p)
  x = halves(a)
  y = halves(b)
  x[1] * y[1] - (p - x[0] * y[0] - x[1] * y[0] - x[0] * y[1])
end

def halves(a)
  t = a * 134217729.0
  high = t - (t - a)
  [high, a - high]
end

def two_sum(a, b)
  s = a + b
  part = s - a
  [s, a - (s - part) + (b - part)]
end

def odd_sum(a, b)
  s = two_sum(a, b)
  n = bits_of(s[0])
  if s[1] == 0.0 or bit_and(n, 1) == 1
    s[0]
  elsif s[1] > 0.0 == (s[0] > 0.0)
    of_bits(n + 1)
  else
    of_bits(n - 1)
  end
end

def left_over(r, b)
  if r < b
    r
  else
    left_over(r - largest_below(r, b), b)
  end
end

@doc """
largest_below: `b` doubled as often as it still fits in `r`.

    largest_below(9.0, 2.0) #=> 8.0
"""
def largest_below(r, b)
  up = exponent(r) - exponent(b)
  t = scaled(b, up)
  if t > r
    scaled(b, up - 1)
  else
    t
  end
end

def exponent(x)
  bit_and(shift_right_logical(bits_of(x), 52), 2047)
end

def scaled(x, up)
  if up <= 0
    x
  elsif up > 1000
    scaled(x * two_to(1000), up - 1000)
  else
    x * two_to(up)
  end
end

def float_rem(a, b)
  if a != a or b != b or abs(a) == INFINITE or b == 0.0
    INFINITE - INFINITE
  elsif abs(a) < abs(b)
    a
  else
    r = left_over(abs(a), abs(b))
    if below_zero?(a)
      r * -1.0
    else
      r
    end
  end
end

INFINITE = 1.0e308 * 10.0

def below_zero?(x)
  x < 0.0 or x == 0.0 and atan2(x, -1.0) < 0.0
end

@doc """
bits_of: the 64 bits of a double, infinities and not-a-number included.

    bits_of(1.0) #=> 4607182418800017408
"""
def bits_of(x)
  if x != x
    9_221_120_237_041_090_560
  elsif x == INFINITE
    9_218_868_437_227_405_312
  elsif x == -INFINITE
    -4_503_599_627_370_496
  else
    float_bits(x)
  end
end

@doc """
of_bits: the double 64 bits spell.

    of_bits(4607182418800017408) #=> 1.0
"""
def of_bits(n)
  if bit_and(n, 9_218_868_437_227_405_312) != 9_218_868_437_227_405_312
    bits_float(n)
  elsif bit_and(n, 4_503_599_627_370_495) != 0
    INFINITE - INFINITE
  elsif n < 0
    -INFINITE
  else
    INFINITE
  end
end

SMALL = {"f32" => [23, 8, 127], "f16" => [10, 5, 15]}

@doc """
narrowed: a double rounded to the nearest `f32` or `f16`, ties to even, as storing it there does.

    narrowed("f32", 0.1) == 0.1 #=> false
"""
def narrowed(t, x)
  spec = get(SMALL, t)
  if spec.nil? or x != x or x == 0.0 or x == INFINITE or x == -INFINITE
    x
  elsif abs(x) < two_to(1 - spec[2])
    unit = two_to(spec[2] - 1 + spec[0])
    even_floor(abs(x) * unit) /
      unit *
      if x < 0.0
        -1.0
      else
        1.0
      end
  else
    drop_bits = 52 - spec[0]
    n = bits_of(abs(x))
    low = bit_and(n, shift_left(1, drop_bits) - 1)
    half = shift_left(1, drop_bits - 1)
    whole = shift_right_logical(n, drop_bits)
    up = low > half or low == half and bit_and(whole, 1) == 1
    y = of_bits(
      shift_left(
        if up
          whole + 1
        else
          whole
        end,
        drop_bits
      )
    )
    r = if y >= two_to(spec[2] + 1)
      INFINITE
    else
      y
    end
    if x < 0.0
      -r
    else
      r
    end
  end
end

def two_to(n)
  of_bits(shift_left(n + 1023, 52))
end

def even_floor(q)
  r = floor(q)
  d = q - r
  to_float(
    if d > 0.5 or d == 0.5 and r % 2 == 1
      r + 1
    else
      r
    end
  )
end

@doc """
clamped: a float past the 64-bit range as the nearest integer of type `t`.
"""
def clamped(t, x)
  if t == "u64" and x > 0.0 and x < 18446744073709552000.0
    shift_left(to_int(x / 2048.0), 11)
  elsif x > 0.0
    limits(t)[1]
  else
    limits(t)[0]
  end
end

def turned(bits, left, a, by)
  back = bit_and(by, bits - 1)
  k = if left
    back
  else
    bits - back
  end
  bit_and(
    bit_or(shift_left(a, k), shift_right_logical(a, bits - k)),
    shift_left(1, bits) - 1
  )
end

@doc """
number_bits: the 64 bits a written number stands for, in base ten, sixteen, eight or two.

    [number_bits("0xff"), number_bits("18446744073709551615")] #=> [255, -1]
"""
def number_bits(text)
  base = find(
    [["0x", 16], ["0o", 8], ["0b", 2]],
    (b) -> starts_with?(downcase(text), b[0])
  )
  if base.nil?
    digits_in(10, chars(text))
  else
    digits_in(base[1], drop(2, chars(downcase(text))))
  end
end

DIGITS = chars("0123456789abcdef")

def digits_in(base, cs)
  reduce(
    (acc, ch) -> wrap_add(wrap_mul(acc, base), position(ch, DIGITS)),
    0,
    cs
  )
end

test "unsigned words hold past the signed range"
  top = shift_left(1, 63)
  assert show_u64(top) == "9223372036854775808"
  assert show_u64(wrap_mul(-1, -1)) == "1"
  assert add_u64(top, 5) == wrap_add(top, 5)
  assert below(5, top)
  assert div_u64(-1, -1) == 1
  assert rem_u64(-1, 10) == 5
end

test "an overflow is a trap"
  trapped = (f) -> f() rescue :trapped
  assert trapped(() -> add_u64(-1, 1)) == :trapped
  assert trapped(() -> sub_u64(1, 2)) == :trapped
  assert trapped(() -> mul_u64(shift_left(1, 33), shift_left(1, 33))) ==
    :trapped
  assert trapped(() -> mul_in(SMALLEST, LARGEST, LARGEST, 2)) == :trapped
  assert trapped(() -> div_in(SMALLEST, LARGEST, SMALLEST, -1)) == :trapped
end

test "a division truncates and its remainder keeps the sign"
  assert div_in(SMALLEST, LARGEST, -7, 2) == -3
  assert div_in(SMALLEST, LARGEST, 7, -2) == -3
  assert rem_in(-7, 2) == -1
  assert rem_in(7, -2) == 1
  assert div_in(SMALLEST, LARGEST, SMALLEST, 1) == SMALLEST
end

test "a number of 32 bits turns within its bits"
  assert turned(32, true, 2_147_483_649, 1) == 3
  assert turned(32, false, 1, 1) == 2_147_483_648
  assert turned(32, false, 7, 0) == 7
  assert turned(32, true, 7, 32) == 7
end

test "nothing negated is nothing, unsigned too"
  assert neg_in(0, 255, 0) == 0
  assert neg_in(-128, 127, 5) == -5
  assert (neg_in(0, 255, 1) rescue :guest_trap) == :guest_trap
  assert (neg_in(-128, 127, -128) rescue :guest_trap) == :guest_trap
end
