@moduledoc """
keta (桁, a column of digits): whole numbers of any size, for a guest language that puts no limit on them. A number that fits blue's own Int is that Int and costs what it costs; past 64 bits it is a sign and a list of 30-bit columns, lowest first. Every answer comes back as an Int when it fits, so equal numbers are equal values.

    text_of(times(9_223_372_036_854_775_807, 2), 10) #=> "18446744073709551614"
"""

use("kazu", %i[abs max min])
use("kyohi", [:raised])
use("retsu", [:last])

WIDTH = 30

BASE = 1_073_741_824

MASK = 1_073_741_823

TOP = 8

DIGITS = chars("0123456789abcdefghijklmnopqrstuvwxyz")

@doc """
number?: whether `x` is a whole number here, short or long.
"""
def number?(x)
  integer?(x) or long?(x)
end

def long?(x)
  map?(x) and not x[:columns].nil?
end

@doc """
columns: the columns of a number without its sign.

    columns(-1) #=> [1]
"""
def columns(x)
  if not integer?(x)
    x.columns
  elsif x == SMALLEST
    [0, 0, TOP]
  else
    in_columns(abs(x), [])
  end
end

SMALLEST = shift_left(1, 63)

@doc """
split: The fields between separators, empty ones kept (okite D0012): in_columns("a,b,,", ",") is ["a", "b", "", ""]. An empty sep splits into characters.
"""
def in_columns(n, acc)
  if n == 0
    reverse(acc)
  else
    in_columns(shift_right(n, WIDTH), cons(bit_and(n, MASK), acc))
  end
end

@doc """
negative?: Whether n < 0.
"""
def negative?(x)
  if integer?(x)
    x < 0
  else
    x.minus
  end
end

@doc """
made: the number with this sign and these columns, as an Int when one holds it.

    made(true, [5, 0, 0]) #=> -5
"""
def made(minus, cols)
  held = length_of(cols, length(cols))
  if held < 3 or held == 3 and cols[2] < TOP
    n = reduce(
      (acc, i) -> bit_or(shift_left(acc, WIDTH), cols[held - 1 - i]),
      0,
      range(held)
    )
    if minus
      -n
    else
      n
    end
  elsif minus and held == 3 and cols[0] == 0 and cols[1] == 0 and cols[2] == TOP
    SMALLEST
  else
    {
      minus:,
      columns: if held == length(cols)
        cols
      else
        take(held, cols)
      end
    }
  end
end

def length_of(cols, n)
  if n > 0 and cols[n - 1] == 0
    length_of(cols, n - 1)
  else
    n
  end
end

def column(cols, n, i)
  if i < n
    cols[i]
  else
    0
  end
end

@doc """
plus: the sum.

    plus(plus(9_223_372_036_854_775_807, 1), -1) #=> 9_223_372_036_854_775_807
"""
def plus(a, b)
  if integer?(a) and integer?(b)
    begin
      a + b
    rescue :integer_overflow
      far_plus(a, b)
    end
  else
    far_plus(a, b)
  end
end

def far_plus(a, b)
  x = columns(a)
  y = columns(b)
  if negative?(a) == negative?(b)
    made(negative?(a), summed(x, y))
  elsif order_of(x, y) < 0
    made(negative?(b), taken(y, x))
  else
    made(negative?(a), taken(x, y))
  end
end

def opposite(a)
  if integer?(a) and a != SMALLEST
    -a
  else
    made(not negative?(a), columns(a))
  end
end

def minus(a, b)
  if integer?(a) and integer?(b)
    begin
      a - b
    rescue :integer_overflow
      far_plus(a, opposite(b))
    end
  else
    far_plus(a, opposite(b))
  end
end

def size(a)
  if negative?(a)
    opposite(a)
  else
    a
  end
end

def summed(x, y)
  carried(x, length(x), y, length(y), 0, 0, [])
end

def carried(x, n, y, m, i, over, acc)
  if i >= n and i >= m
    reverse(cons(over, acc))
  else
    s = column(x, n, i) + column(y, m, i) + over
    carried(
      x,
      n,
      y,
      m,
      i + 1,
      shift_right(s, WIDTH),
      cons(bit_and(s, MASK), acc)
    )
  end
end

@doc """
taken: the columns of `x` less those of `y`, which are not more.
"""
def taken(x, y)
  borrowed(x, length(x), y, length(y), 0, 0, [])
end

def borrowed(x, n, y, m, i, owed, acc)
  if i >= n
    reverse(acc)
  else
    s = x[i] - column(y, m, i) + owed
    borrowed(
      x,
      n,
      y,
      m,
      i + 1,
      shift_right(s, WIDTH),
      cons(bit_and(s, MASK), acc)
    )
  end
end

@doc """
order_of: -1, 0 or 1 as the columns `x` are below, at or above `y`.
"""
def order_of(x, y)
  n = length_of(x, length(x))
  m = length_of(y, length(y))
  if n < m
    -1
  elsif n > m
    1
  else
    from_top(x, y, n - 1)
  end
end

def from_top(x, y, i)
  if i < 0
    0
  elsif x[i] < y[i]
    -1
  elsif x[i] > y[i]
    1
  else
    from_top(x, y, i - 1)
  end
end

@doc """
compared: -1, 0 or 1 as `a` is below, at or above `b`.

    compared(-3, 2) #=> -1
"""
def compared(a, b)
  if integer?(a) and integer?(b)
    if a < b
      -1
    elsif a > b
      1
    else
      0
    end
  elsif negative?(a) != negative?(b)
    if negative?(a)
      -1
    else
      1
    end
  elsif negative?(a)
    order_of(columns(b), columns(a))
  else
    order_of(columns(a), columns(b))
  end
end

def times(a, b)
  if integer?(a) and integer?(b)
    begin
      a * b
    rescue :integer_overflow
      far_times(a, b)
    end
  else
    far_times(a, b)
  end
end

def far_times(a, b)
  made(negative?(a) != negative?(b), product(columns(a), columns(b)))
end

@doc """
product: the columns of a product, one column of the answer at a time. The low and high halves of each partial product are added apart, so no sum leaves 64 bits.
"""
def product(x, y)
  if x == [] or y == []
    []
  else
    column_sums(x, length(x), y, length(y), 0, 0, [])
  end
end

def column_sums(x, n, y, m, k, over, acc)
  if k >= n + m - 1
    reverse(append(reverse(in_columns(over, [])), acc))
  else
    halves = halves_of(x, y, k, max(0, k - m + 1), min(k, n - 1), 0, 0)
    s = halves[0] + over
    column_sums(
      x,
      n,
      y,
      m,
      k + 1,
      halves[1] + shift_right(s, WIDTH),
      cons(bit_and(s, MASK), acc)
    )
  end
end

def halves_of(x, y, k, i, stop, low, high)
  if i > stop
    [low, high]
  else
    p = x[i] * y[k - i]
    halves_of(
      x,
      y,
      k,
      i + 1,
      stop,
      low + bit_and(p, MASK),
      high + shift_right(p, WIDTH)
    )
  end
end

@doc """
shared: the quotient and the rest of a division that rounds down, so the rest has the sign of `b`. Dividing by nothing is refused as `:guest_zero`.

    shared(-7, 2) #=> [-4, 1]
"""
def shared(a, b)
  if b == 0
    raise(:guest_zero, "division by zero")
  elsif integer?(a) and integer?(b) and b != SMALLEST
    begin
      near_shared(a, b)
    rescue :integer_overflow
      far_shared(a, b)
    end
  else
    far_shared(a, b)
  end
end

def near_shared(a, b)
  r = a % b
  q = (a - r) / b
  if b < 0 and r != 0
    [q - 1, r + b]
  else
    [q, r]
  end
end

def far_shared(a, b)
  cut = halved(columns(a), columns(b))
  r = made(false, cut[1])
  if negative?(a) == negative?(b)
    [made(false, cut[0]), signed(r, negative?(b))]
  elsif r == 0
    [made(true, cut[0]), 0]
  else
    [minus(made(true, cut[0]), 1), signed(minus(size(b), r), negative?(b))]
  end
end

def signed(n, below)
  if below
    opposite(n)
  else
    n
  end
end

@doc """
halved: the columns of the quotient and of the rest, both numbers taken without a sign.
"""
def halved(x, y)
  m = length_of(y, length(y))
  if order_of(x, y) < 0
    [[], x]
  elsif m == 1
    short_cut(x, y[0])
  else
    s = WIDTH - bits_in(y[m - 1])
    u = moved_up(take(length_of(x, length(x)), x), s)
    v = take(m, moved_up(y, s))
    cut = long_cut(u, v, m, length(u) - m - 1, [])
    [cut[0], moved_down(cut[1], s)]
  end
end

def short_cut(x, d)
  done = reduce(
    fn(acc, i)
      n = bit_or(shift_left(acc[1], WIDTH), x[length(x) - 1 - i])
      r = n % d
      [cons((n - r) / d, acc[0]), r]
    end,
    [[], 0],
    range(length(x))
  )
  [done[0], [done[1]]]
end

@doc """
moved_up: columns moved up by fewer bits than one column holds, with one more column on top.
"""
def moved_up(x, s)
  done = reduce(
    fn(acc, c)
      n = bit_or(shift_left(c, s), acc[1])
      [cons(bit_and(n, MASK), acc[0]), shift_right(n, WIDTH)]
    end,
    [[], 0],
    x
  )
  reverse(cons(done[1], done[0]))
end

def moved_down(x, s)
  n = length(x)
  map(
    fn(i)
      bit_and(
        shift_right(bit_or(shift_left(column(x, n, i + 1), WIDTH), x[i]), s),
        MASK
      )
    end,
    range(n)
  )
end

@doc """
long_cut: Knuth's algorithm D. `u` is what is left, `v` has its top bit set, and each turn takes one column of the quotient, highest first.
"""
def long_cut(u, v, m, j, acc)
  if j < 0
    [acc, u]
  else
    n = length(u)
    top = bit_or(
      shift_left(column(u, n, j + m), WIDTH),
      column(u, n, j + m - 1)
    )
    r = top % v[m - 1]
    guess = settled(
      (top - r) / v[m - 1],
      r,
      v[m - 1],
      v[m - 2],
      column(u, n, j + m - 2)
    )
    part = append(repeat_zero(j), scaled(v, guess))
    if order_of(u, part) < 0
      long_cut(
        taken(u, append(repeat_zero(j), scaled(v, guess - 1))),
        v,
        m,
        j - 1,
        cons(guess - 1, acc)
      )
    else
      long_cut(taken(u, part), v, m, j - 1, cons(guess, acc))
    end
  end
end

def settled(q, r, v1, v2, u3)
  if q >= BASE or q * v2 > bit_or(shift_left(r, WIDTH), u3)
    if r + v1 < BASE
      settled(q - 1, r + v1, v1, v2, u3)
    else
      q - 1
    end
  else
    q
  end
end

def repeat_zero(n)
  map((_i) -> 0, range(n))
end

def scaled(v, q)
  product(v, [q])
end

def bits_in(n)
  if n == 0
    0
  else
    1 + bits_in(shift_right(n, 1))
  end
end

@doc """
bits: how many bits the number takes without its sign.

    bits(-255) #=> 8
"""
def bits(a)
  cols = columns(a)
  n = length_of(cols, length(cols))
  if n == 0
    0
  else
    (n - 1) * WIDTH + bits_in(cols[n - 1])
  end
end

@doc """
raised_to: a power with an exponent that is not below zero.

    raised_to(-2, 3) #=> -8
"""
def raised_to(a, n)
  power_from(a, n, 1)
end

def power_from(a, n, acc)
  if n == 0
    acc
  elsif n == 1
    times(acc, a)
  else
    power_from(
      times(a, a),
      shift_right(n, 1),
      if n % 2 == 1
        times(acc, a)
      else
        acc
      end
    )
  end
end

@doc """
up: the number moved up by `n` bits.

    up(-3, 2) #=> -12
"""
def up(a, n)
  if a == 0
    0
  else
    over = n % WIDTH
    made(
      negative?(a),
      append(repeat_zero((n - over) / WIDTH), moved_up(columns(a), over))
    )
  end
end

@doc """
down: the number moved down by `n` bits, rounding down.

    down(-5, 1) #=> -3
"""
def down(a, n)
  if integer?(a)
    shift_right(a, min(n, 63))
  elsif negative?(a)
    minus(-1, down(minus(-1, a), n))
  else
    over = n % WIDTH
    made(false, moved_down(drop((n - over) / WIDTH, a.columns), over))
  end
end

@doc """
joined: `f` (`bit_and`, `bit_or` or `bit_xor`) over two numbers, each read as if its sign went on for ever.

    joined(bit_xor, FAR, FAR) #=> 0
"""
def joined(f, a, b)
  if integer?(a) and integer?(b)
    f(a, b)
  else
    x = endless(a)
    y = endless(b)
    n = length(x)
    m = length(y)
    from_endless(
      map(
        (i) -> bit_and(f(shown(x, n, i), shown(y, m, i)), MASK),
        range(max(n, m) + 1)
      )
    )
  end
end

@doc """
endless: the columns in two's complement, with one column of the sign on top.
"""
def endless(a)
  cols = append(columns(a), [0])
  if negative?(a)
    n = length(cols)
    done = reduce(
      fn(acc, c)
        s = bit_and(bit_not(c), MASK) + acc[1]
        [cons(bit_and(s, MASK), acc[0]), shift_right(s, WIDTH)]
      end,
      [[], 1],
      cols
    )
    take(n, reverse(done[0]))
  else
    cols
  end
end

def shown(x, n, i)
  if i < n
    x[i]
  else
    x[n - 1]
  end
end

def from_endless(cols)
  if last(cols) == MASK
    flipped = map((c) -> bit_and(bit_not(c), MASK), cols)
    minus(-1, made(false, flipped))
  else
    made(false, cols)
  end
end

@doc """
text_of: the number in a base from 2 to 36, in small letters.

    text_of(-255, 16) #=> "-ff"
"""
def text_of(a, base)
  if integer?(a) and base == 10
    to_s(a)
  elsif a == 0
    "0"
  else
    chunk = chunk_of(base, base, 1)
    told = join(pieces(columns(a), base, chunk, []), "")
    if negative?(a)
      "-#{told}"
    else
      told
    end
  end
end

@doc """
chunk_of: the largest power of `base` one column holds, and its exponent.

    chunk_of(10, 10, 1) #=> [1_000_000_000, 9]
"""
def chunk_of(base, p, n)
  if p * base > BASE
    [p, n]
  else
    chunk_of(base, p * base, n + 1)
  end
end

def pieces(cols, base, chunk, acc)
  cut = short_cut(cols, chunk[0])
  held = length_of(cut[0], length(cut[0]))
  if held == 0
    cons(digits(cut[1][0], base, 1, []), acc)
  else
    pieces(
      take(held, cut[0]),
      base,
      chunk,
      cons(digits(cut[1][0], base, chunk[1], []), acc)
    )
  end
end

def digits(n, base, least, acc)
  if n == 0 and least <= 0
    join(acc, "")
  else
    d = n % base
    digits((n - d) / base, base, least - 1, cons(DIGITS[d], acc))
  end
end

@doc """
of_text: the number that digits of a base write, or nil when a character is not one of them.

    of_text("-FF", 16) #=> -255
"""
def of_text(text, base)
  cs = chars(downcase(text))
  below = cs != [] and cs[0] == "-"
  own = if below
    drop(1, cs)
  else
    cs
  end
  values = map((c) -> digit(c, base), own)
  if own == [] or any?((v) -> v.nil?, values)
    nil
  else
    signed(read(values, length(values), base, 0, 0), below)
  end
end

def digit(c, base)
  i = retsu::find_first((k) -> DIGITS[k] == c, range(base))
  i
end

@doc """
read: The whole content of a source, by the source's space: in_space("gitto", repo) reads a file at a ref. Raises :usage when no space owns the subject or the space has no handler.
"""
def read(values, n, base, i, acc)
  if i >= n
    acc
  else
    stop = min(n, i + chunk_of(base, base, 1)[1])
    piece = reduce((p, k) -> p * base + values[k], 0, range(i, stop))
    read(
      values,
      n,
      base,
      stop,
      plus(times(acc, raised_to(base, stop - i)), piece)
    )
  end
end

@doc """
near: the Float nearest to the number, ties to the even one; nil when none is that large.

    near(up(1, 70)) #=> 1180591620717411303424.0
"""
def near(a)
  if integer?(a)
    to_float(a)
  else
    n = bits(a)
    if n > 1024
      nil
    else
      whole = size(a)
      cut = n - 55
      kept = down(whole, cut)
      sticky = if up(kept, cut) == whole
        0
      else
        1
      end
      f = to_float(bit_or(kept, sticky)) * two_to(cut)
      if f > LARGEST_FLOAT
        nil
      elsif a.minus
        -f
      else
        f
      end
    end
  end
end

LARGEST_FLOAT = 1.7976931348623157e308

def two_to(n)
  reduce((acc, _i) -> acc * 2.0, 1.0, range(n))
end

FAR = plus(raised_to(10, 30), 7)

test "a number that fits is an Int, and equal numbers are equal values"
  assert minus(plus(9_223_372_036_854_775_807, 1), 1) ==
    9_223_372_036_854_775_807
  assert minus(-9_223_372_036_854_775_807, 1) == SMALLEST
  assert integer?(minus(FAR, plus(FAR, -3)))
  assert opposite(opposite(SMALLEST)) == SMALLEST
  assert plus(FAR, 0) == FAR
end

test "a division gives back what it took apart, on every pair of signs"
  map(
    fn(p)
      cut = shared(p[0], p[1])
      assert plus(times(cut[0], p[1]), cut[1]) == p[0]
      assert cut[1] == 0 or negative?(cut[1]) == negative?(p[1])
      assert compared(size(cut[1]), size(p[1])) < 0
    end,
    retsu::flat_map(
      [0, 7, -7, SMALLEST, times(FAR, FAR), opposite(times(FAR, FAR))],
      fn(a)
        map(
          (b) -> [a, b],
          [3, -3, SMALLEST, FAR, opposite(FAR), times(FAR, 9), up(1, 90)]
        )
      end
    )
  )
  assert raised(() -> shared(FAR, 0)) == :guest_zero
end

test "a division next to the smallest Int does not leave 64 bits on its way"
  assert shared(SMALLEST + 1, 1_000_000_007) == [-9_223_371_973, 708_828_004]
  assert shared(SMALLEST, -1) == [up(1, 63), 0]
end

test "text and number are one, in every base"
  map(
    fn(base)
      assert of_text(text_of(FAR, base), base) == FAR
      assert of_text(text_of(opposite(FAR), base), base) == opposite(FAR)
    end,
    [2, 8, 10, 16, 36]
  )
  assert text_of(FAR, 10) == "1000000000000000000000000000007"
  assert of_text("12x", 10).nil?
  assert of_text("", 10).nil?
end

test "bits read a sign that goes on for ever"
  assert joined(bit_and, opposite(up(1, 70)), -1) == opposite(up(1, 70))
  assert joined(bit_and, -1, up(1, 70)) == up(1, 70)
  assert joined(bit_or, up(1, 70), -1) == -1
  assert joined(bit_xor, FAR, FAR) == 0
  assert down(opposite(up(1, 70)), 100) == -1
  assert down(up(FAR, 77), 77) == FAR
end

test "the largest number a Float holds is near, and the next is not"
  assert near(raised_to(2, 1024)).nil?
  assert near(raised_to(2, 1023)) == 8.98846567431158e307
  assert near(opposite(up(1, 64))) == -18446744073709552000.0
end

test "chunk_of"
  assert chunk_of(10, 10, 1) == [1_000_000_000, 9]
end

test "bits"
  assert bits(-255) == 8
end

test "made"
  assert made(true, [5, 0, 0]) == -5
end

test "columns"
  assert columns(-1) == [1]
end
