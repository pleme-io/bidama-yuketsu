@moduledoc """
miyaku: what a lowered Blood program calls. Blood's numbers, failures, control flow and standard words, each answered by blue. An unsigned 64-bit number is held as the Int with the same bits, so the words that read its size say so in their name.

    show_u64(-1) #=> "18446744073709551615"
"""

use("junjo", [:sort_with])
use("kazu", %i[abs max min])
use("moji", %i[after_first before_first lines trim])
use("retsu", %i[first last rest])
use("seikika", %i[bits_float float_bits])
use("yuketsu/yomu", [:code_text])

MASK = 4_294_967_295

SMALLEST = shift_left(1, 63)

LARGEST = bit_not(SMALLEST)

@doc """
trap: stop the program as Blood does on a fault; no Blood handler sees it.
"""
def trap(why)
  raise(:blood_trap, why)
end

def missing(what)
  raise(:blood_missing, what)
end

def fail_with(v)
  raise(:blood_fail, "a failure nothing caught", {data: v})
end

def leave(v)
  raise(:blood_return, "return", {data: v})
end

def stop(v)
  raise(:blood_break, "break", {data: v})
end

def again()
  raise(:blood_continue, "continue")
end

def returning(body)
  body()
rescue :blood_return as e
  e.data
end

def guarded(body, handler)
  body()
rescue :blood_fail as e
  handler(e.data)
end

@doc """
turn: one turn of a loop: `[true, value]` when it left by `break` or by its end, `[false, nil]` when it goes on.
"""
def turn(body, ends)
  v = body()
  [ends, v]
rescue :blood_break as e
  [true, e.data]
rescue :blood_continue
  [false, nil]
end

def looped(body, stateful)
  t = turn(body, stateful)
  if t[0]
    t[1]
  else
    looped(body, stateful)
  end
end

def while_loop(holds, body)
  if holds()
    t = turn(body, false)
    if t[0]
      t[1]
    else
      while_loop(holds, body)
    end
  end
end

def for_loop(xs, body, other)
  walked(xs, 0, length(xs), body, other)
end

@doc """
count_loop: a loop over whole numbers that holds no list of them; `to` may be the largest a `u64` holds.
"""
def count_loop(from, to, closed, body, other)
  counted(from, stop_of(from, to, closed), body, other)
end

@doc """
stop_of: the first number past a range.

    [stop_of(0, 3, false), stop_of(0, 3, true)] #=> [3, 4]
"""
def stop_of(from, to, closed)
  if to < 0 and from >= 0
    9_223_372_036_854_775_807
  elsif closed
    to + 1
  else
    to
  end
end

def counted(i, n, body, other)
  if i >= n
    other()
  else
    t = turn(() -> body(i), false)
    if t[0]
      t[1]
    else
      counted(i + 1, n, body, other)
    end
  end
end

def walked(xs, i, n, body, other)
  if i >= n
    other()
  else
    x = xs[i]
    t = turn(() -> body(x), false)
    if t[0]
      t[1]
    else
      walked(xs, i + 1, n, body, other)
    end
  end
end

def each_of(xs, body)
  map(body, xs)
  nil
end

@doc """
edited: the list after `body` edited each element through a cell.
"""
def edited(xs, body, put)
  done = cell([])
  now = cell(nil)
  over = cell(false)
  after(
    fn()
      map(
        fn(x)
          if not cell_get(over)
            cell_put(now, cell(x))
            cell_put(over, turn(() -> body(cell_get(now)), false)[0])
            cell_put(done, cons(cell_get(cell_get(now)), cell_get(done)))
            cell_put(now, nil)
          end
        end,
        xs
      )
    end,
    fn()
      held = if cell_get(now).nil?
        cell_get(done)
      else
        cons(cell_get(cell_get(now)), cell_get(done))
      end
      put(append(reverse(held), drop(length(held), xs)))
    end
  )
  nil
end

@doc """
after: Deliver a copy of msg to pid (this process when omitted) ms from now on the node clock; returns the timer's number. Timers fire in the order of their times, and timers with one time in the order they were set.
"""
def after(body, last_step)
  r = tried(body)
  last_step()
  if r[0]
    raise(r[1])
  else
    r[1]
  end
end

def tried(body)
  [false, body()]
rescue e
  [true, e]
end

@doc """
deferred: run `body` with a cell that collects cleanups, then the cleanups, newest first: all of them when it ends or fails, and none on a trap.
"""
def deferred(body)
  steps = cell([])
  begin
    v = body(steps)
    unwind(steps, false)
    v
  rescue :blood_fail as e
    unwind(steps, true)
    raise(e)
  rescue :blood_return, :blood_break, :blood_continue as e
    unwind(steps, false)
    raise(e)
  end
end

def unwind(steps, failed)
  map(
    fn(s)
      if s[0] or failed
        f = s[1]
        f()
      end
    end,
    cell_get(steps)
  )
end

def defer_step(steps, always, f)
  cell_put(steps, cons([always, f], cell_get(steps)))
end

def assert_true(ok, what)
  if not ok
    raise(:blood_assert, what)
  end
end

def assert_told(holds, what, sides)
  if not holds
    both = sides()
    raise(:blood_assert, "#{what}: #{show(both[0])} against #{show(both[1])}")
  end
end

@doc """
or_else: the value of `body`, or `other` when it fails or answers None or Err.
"""
def or_else(body, other, unwraps)
  v = body()
  if unwraps and value?(v) and member?(v.v, %w[None Err])
    other()
  elsif unwraps and value?(v) and member?(v.v, %w[Some Ok])
    first(v.p)
  else
    v
  end
rescue :blood_fail
  other()
end

@doc """
seat: where `x` stands in a list, or nil when it is not there.

    [seat(2, [1, 2]), seat(9, [1, 2])] #=> [1, nil]
"""
def seat(x, xs)
  f = cell_get(SAME)
  if f.nil?
    i = position(x, xs)
    if i >= 0
      i
    end
  else
    cell_put(SAME, nil)
    found = find(range(length(xs)), (i) -> f(xs[i], x))
    cell_put(SAME, f)
    found
  end
end

@doc """
kept_by: one word of a list, a set or a map whose items a program compares by its own rule, `f`, instead of field by field.
"""
def kept_by(f, word, name, xs, args)
  cell_put(SAME, f)
  after(() -> word(name, xs, args), () -> cell_put(SAME, nil))
end

@doc """
race_ok: the first thunk to answer; when each fails, the failure of the first.
"""
def race_ok(fs)
  f = first(fs)
  f()
rescue :blood_fail as e
  if length(fs) == 1
    raise(e)
  end
  race_rest(rest(fs), e)
end

def race_rest(fs, e)
  if length(fs) == 0
    raise(e)
  end
  begin
    f = first(fs)
    f()
  rescue :blood_fail
    race_rest(rest(fs), e)
  end
end

@doc """
made: a struct or enum value: its type `s`, its variant `v` or nil, the variant's place `o`, its field names `n` and their values `p`.
"""
def made(s, v, o, n, p)
  {s:, v:, o:, n:, p:}
end

def value?(x)
  map?(x) and has_shape?(x)
end

def has_shape?(x)
  x[:n] != nil and x[:p] != nil
end

NONE = made("std.Option", "None", 0, [], [])

def some_of(x)
  made("std.Option", "Some", 1, ["value"], [x])
end

def failure(name)
  made("std.#{name}", nil, 0, [], [])
end

ORDER = %w[Less Equal Greater]

def ordering(n)
  i = if n < 0
    0
  elsif n > 0
    2
  else
    1
  end
  made("std.Ordering", ORDER[i], i, [], [])
end

def tag_of(v)
  if value?(v)
    show(v)
  else
    to_s(v)
  end
end

def is_a(x, s, v)
  value?(x) and x.s == s and x.v == v
end

def field_of(x, name)
  if list?(x) and member?(first(chars(name)), chars("0123456789"))
    x[to_int(name)]
  elsif list?(x) and name == "items"
    x
  elsif not value?(x)
    missing("the field `#{name}` of a value blue holds its own way")
  else
    i = seat(name, x.n)
    if i.nil?
      missing("the field `#{name}` of `#{x.s}`")
    else
      x.p[i]
    end
  end
end

def field_at(x, i)
  x.p[i]
end

def with_field(x, name, v)
  if list?(x) and name == "items"
    v
  elsif list?(x)
    with_index(x, to_int(name), v)
  else
    i = seat(name, x.n)
    {s: x.s, v: x.v, o: x.o, n: x.n, p: with_index(x.p, i, v)}
  end
end

@doc """
splice: a list with the part from `from` replaced by `part`, which has the length it was cut with.

    splice([1, 2, 3], 1, 2, [9])  # => [1, 9, 3]
"""
def splice(xs, from, to, part)
  stop = if to.nil?
    length(xs)
  else
    to
  end
  append(take(from, xs), append(part, drop(stop, xs)))
end

@doc """
copied: a list with `count` items of another written over it from `at`, which may run past its end into room the list has.
"""
def copied(xs, at, from_list, from, count)
  part = cut(as_bytes(from_list), from, from + count)
  splice(xs, at, min(length(xs), at + count), part)
end

def copied_inside(xs, at, from_list, from, count)
  if at < 0 or count < 0 or at + count > length(xs)
    trap("a copy to #{show_u64(at)} is outside a list of #{length(xs)}")
  end
  copied(xs, at, from_list, from, count)
end

def with_index(xs, i, v)
  if i < 0 or i >= length(xs)
    trap("index #{show_u64(i)} is outside a list of #{length(xs)}")
  end
  append(take(i, xs), cons(v, drop(i + 1, xs)))
end

def item_at(xs, i)
  if i < 0 or i >= length(xs)
    trap("index #{show_u64(i)} is outside a list of #{length(xs)}")
  end
  xs[i]
end

def cut(xs, from, to)
  ys = if string?(xs)
    text_bytes(xs)
  else
    xs
  end
  stop = if to.nil?
    length(ys)
  else
    to
  end
  if from < 0 or stop < from or stop > length(ys)
    trap("the range #{from}..#{stop} is outside a list of #{length(ys)}")
  end
  part = drop(from, take(stop, ys))
  if string?(xs)
    bytes_text(part)
  else
    part
  end
end

def span(from, to, closed)
  if closed
    range(from, to + 1)
  elsif to < 0 and from >= 0
    trap("a range to #{show_u64(to)} is too long to walk")
  else
    range(from, max(from, to))
  end
end

def filled(x, n)
  map((_) -> x, range(n))
end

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
  if a == low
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

def checked(t, op, a, b)
  if (op == "div" or op == "rem") and b == 0
    fail_with(failure("DivByZero"))
  end
  begin
    exact(t, op, a, b)
  rescue :blood_trap
    fail_with(failure("Overflow"))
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
rescue :blood_trap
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

@doc """
number_word: a method of an integer of type `t`.

    number_word("i64", "abs", -4, []) #=> 4
"""
def number_word(t, name, a, args)
  b = first(args)
  spec = get(INTS, t)
  op = after_first(name, "_")
  if starts_with?(name, "checked_")
    checked(t, op, a, b)
  elsif starts_with?(name, "wrapping_")
    wrapping(t, op, a, b)
  elsif starts_with?(name, "saturating_")
    saturating(t, op, a, b)
  elsif starts_with?(name, "to_") and
      (get(INTS, op) != nil or member?(op, %w[f16 f32 f64]))
    converted(t, op, a)
  elsif name == "abs"
    if a < 0
      neg_in(limits(t)[0], limits(t)[1], a)
    else
      a
    end
  elsif name == "min" or name == "max"
    less = less_num(t, a, b)
    if less == (name == "min")
      a
    else
      b
    end
  elsif name == "cmp"
    if a == b
      ordering(0)
    elsif less_num(t, a, b)
      ordering(-1)
    else
      ordering(1)
    end
  elsif name == "eq"
    a == b
  elsif name == "clone"
    a
  elsif name == "count_ones"
    bit_count(fit(spec[0], false, a), 0, 0)
  elsif name == "trailing_zeros"
    trailing(a, spec[0], 0)
  elsif name == "leading_zeros"
    leading(a, spec[0], 0)
  else
    missing("the method `#{name}` of #{t}")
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

def float_word(name, a, args)
  b = first(args)
  if name == "abs"
    abs(a)
  elsif name == "sqrt"
    sqrt(a)
  elsif name == "floor"
    whole_float(floor, a)
  elsif name == "ceil"
    whole_float(ceiling, a)
  elsif name == "min" or name == "max"
    chosen_float(name, a, b)
  elsif name == "clone"
    a
  elsif name == "cmp"
    ordering(compare(a, b))
  elsif starts_with?(name, "to_")
    converted("f64", after_first(name, "_"), a)
  else
    missing("the method `#{name}` of a float")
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

@doc """
order_of: below, at or above 0 as `a` comes before, with or after `b`: numbers, text by its bytes, lists by element, values by variant and then by field.

    order_of([1, 2], [1, 3]) #=> -1
"""
def order_of(a, b)
  if string?(a)
    order_lists(text_bytes(a), text_bytes(b), 0)
  elsif list?(a)
    order_lists(a, b, 0)
  elsif value?(a)
    if a.o == b.o
      order_lists(a.p, b.p, 0)
    else
      compare(a.o, b.o)
    end
  elsif boolean?(a)
    compare(converted("bool", "u8", a), converted("bool", "u8", b))
  else
    compare(a, b)
  end
end

@doc """
rank: an ordering as a number below, at or above 0.

    rank(ordering(5)) #=> 1
"""
def rank(o)
  o.o - 1
end

@doc """
filled_hole: a list without the item at `i`, whose place the last one takes, as Blood's maps and sets remove.

    filled_hole([1, 2, 3], 0) #=> [3, 2]
"""
def filled_hole(xs, i)
  n = length(xs) - 1
  if i == n
    take(n, xs)
  else
    with_index(take(n, xs), i, xs[n])
  end
end

def set_edit(name, xs, args)
  a = first(args)
  if name == "insert"
    [
      if seat(a, xs).nil?
        append(xs, [a])
      else
        xs
      end,
      seat(a, xs).nil?
    ]
  elsif name == "remove"
    i = seat(a, xs)
    if i.nil?
      [xs, false]
    else
      [filled_hole(xs, i), true]
    end
  else
    [[], nil]
  end
end

def order_lists(a, b, i)
  if i >= length(a) or i >= length(b)
    compare(length(a), length(b))
  else
    o = order_of(a[i], b[i])
    if o == 0
      order_lists(a, b, i + 1)
    else
      o
    end
  end
end

def ordered(a, b)
  ordering(order_of(a, b))
end

@doc """
show: a value as Blood's `Show` writes it.

    show(made("a.Door", "Open", 0, [], [])) #=> "Door.Open"
"""
def show(x)
  if x.nil?
    "()"
  elsif value?(x)
    head = if x.v.nil?
      last(split(x.s, "."))
    else
      "#{last(split(x.s, "."))}.#{x.v}"
    end
    if length(x.p) == 0
      head
    elsif first(x.n) == "0"
      "#{head}(#{join(map(show, x.p), ", ")})"
    else
      "#{head} { #{join(map((i) -> "#{x.n[i]}: #{show(x.p[i])}", range(length(x.p))), ", ")} }"
    end
  elsif list?(x)
    "[#{join(map(show, x), ", ")}]"
  else
    to_s(x)
  end
end

def text_of(t, x)
  if t == "char"
    code_text(x)
  else
    number_text(t, x)
  end
end

@doc """
shown_in: a list, an option or a tuple written out by the rule its parts are written by.

    shown_in("Vec", [(x) -> "<#{x}>"], [1, 2]) #=> "[<1>, <2>]"
"""
def shown_in(kind, fs, x)
  if kind == "Vec"
    "[#{join(map(first(fs), x), ", ")}]"
  elsif kind == "()"
    "(#{join(map((i) -> fs[i](x[i]), range(length(fs))), ", ")})"
  elsif kind == "Map"
    "[#{join(map((p) -> "#{fs[0](p[0])}: #{fs[1](p[1])}", x), ", ")}]"
  elsif length(x.p) == 0
    show(x)
  else
    "Option.Some { value: #{first(fs)(first(x.p))} }"
  end
end

@doc """
shown_by: a value written out by a method that adds to a text it is given.

    shown_by((x, s) -> cell_put(s, "<#{x}>"), 1) #=> "<1>"
"""
def shown_by(f, x)
  s = cell("")
  f(x, s)
  cell_get(s)
end

def number_text(t, x)
  if t == "u64" and integer?(x)
    show_u64(x)
  else
    show(x)
  end
end

def text_join(xs)
  join(xs, "")
end

def as_bytes(x)
  if string?(x)
    text_bytes(x)
  else
    x
  end
end

def as_text(xs)
  t = if string?(xs)
    xs
  else
    bytes_text(xs)
  end
  if t.nil?
    fail_with(made("std.Malformed", nil, 0, ["at"], [0]))
  end
  t
end

def parsed_int(t, text)
  neg = starts_with?(text, "-")
  digits = if neg
    after_first(text, "-")
  else
    text
  end
  codes = text_bytes(digits)
  if length(codes) == 0 or
      any?((c) -> c < 48 or c > 57, codes) or
      neg and t == "u64"
    fail_with(made("std.Malformed", nil, 0, ["at"], [0]))
  end
  reduce(
    fn(acc, c)
      d = if neg
        48 - c
      else
        c - 48
      end
      checked(t, "add", checked(t, "mul", acc, 10), d)
    end,
    0,
    codes
  )
end

@doc """
text_word: a method of a text that leaves it as it is.

    text_word("trim", " a ", []) #=> "a"
"""
def text_word(name, s, args)
  a = first(args)
  if name == "len"
    length(text_bytes(s))
  elsif name == "is_empty"
    s == ""
  elsif name == "byte"
    item_at(text_bytes(s), a)
  elsif name == "concat"
    "#{s}#{a}"
  elsif name == "trim"
    trim(s)
  elsif name == "lines"
    lines(s)
  elsif name == "split"
    split(s, a)
  elsif name == "split_once"
    if contains?(s, a)
      made(
        "std.text.Pair",
        nil,
        0,
        %w[before after],
        [before_first(s, a), after_first(s, a)]
      )
    else
      fail_with(failure("NotFound"))
    end
  elsif name == "contains"
    contains?(s, a)
  elsif name == "starts_with"
    starts_with?(s, a)
  elsif name == "ends_with"
    ends_with?(s, a)
  elsif name == "eq"
    s == a
  elsif name == "cmp"
    ordered(s, a)
  elsif name == "chars"
    map((ch) -> code_of_bytes(text_bytes(ch)), chars(s))
  elsif name == "bytes" or name == "as_bytes" or name == "to_vec"
    text_bytes(s)
  elsif name == "replace"
    replace(s, a, args[1])
  elsif name == "to_upper"
    upcase(s)
  elsif name == "to_lower"
    downcase(s)
  elsif member?(name, %w[clone to_owned to_str as_str view_of])
    s
  else
    missing("the method `#{name}` of a text")
  end
end

def text_edit(name, s, args)
  a = first(args)
  if name == "clear"
    ["", nil]
  elsif name == "reserve"
    [s, nil]
  elsif name == "push_byte"
    ["#{s}#{bytes_text([a])}", nil]
  elsif integer?(a) and member?(name, %w[push push_char])
    ["#{s}#{code_text(a)}", nil]
  elsif member?(name, %w[push push_str push_char])
    ["#{s}#{a}", nil]
  elsif name == "push_u64"
    ["#{s}#{show_u64(a)}", nil]
  elsif name == "push_i64"
    ["#{s}#{a}", nil]
  else
    missing("the method `#{name}` of a text")
  end
end

def got(xs, i)
  if i < 0 or i >= length(xs)
    fail_with(failure("NotFound"))
  end
  xs[i]
end

def list_word(name, xs, args)
  a = first(args)
  if name == "len" or name == "count"
    length(xs)
  elsif name == "is_empty"
    length(xs) == 0
  elsif name == "get"
    got(xs, a)
  elsif name == "first"
    got(xs, 0)
  elsif name == "last"
    got(xs, length(xs) - 1)
  elsif name == "get_cloned" or name == "get_opt"
    if a < 0 or a >= length(xs)
      NONE
    else
      some_of(xs[a])
    end
  elsif member?(
    name,
    %w[clone to_vec view_of as_slice iter items items_view keys_view]
  )
    xs
  elsif name == "contains"
    not seat(a, xs).nil?
  elsif name == "map"
    map(a, xs)
  elsif name == "filter"
    filter(a, xs)
  elsif name == "any"
    any?(a, xs)
  elsif name == "all"
    every?(a, xs)
  elsif name == "for_each"
    each_of(xs, a)
  elsif name == "fold"
    reduce(args[1], a, xs)
  elsif name == "cmp"
    ordered(xs, a)
  elsif name == "eq"
    xs == a
  elsif name == "to_str"
    as_text(xs)
  elsif name == "slice_u8" or name == "slice" or name == "view_range"
    cut(xs, a, args[1])
  elsif name == "to_str_range"
    as_text(cut(xs, a, args[1]))
  elsif name == "byte" or name == "buf_get"
    item_at(xs, a)
  elsif name == "index_of"
    i = seat(a, xs)
    if i.nil?
      fail_with(failure("NotFound"))
    end
    i
  else
    missing("the method `#{name}` of a list")
  end
end

def removed(xs, i)
  append(take(i, xs), drop(i + 1, xs))
end

def list_edit(name, xs, args)
  a = first(args)
  n = length(xs)
  if name == "push" or name == "push_byte"
    [append(xs, [a]), nil]
  elsif name == "push_bytes" or
      name == "push_str" or
      name == "extend" or
      name == "append" or
      name == "append_copy"
    [append(xs, as_bytes(a)), nil]
  elsif name == "push_u64"
    [append(xs, text_bytes(show_u64(a))), nil]
  elsif name == "pop"
    v = got(xs, n - 1)
    [take(n - 1, xs), v]
  elsif name == "remove" or name == "remove_copy"
    v = got(xs, a)
    [removed(xs, a), v]
  elsif name == "swap_remove"
    v = got(xs, a)
    if a == n - 1
      [take(n - 1, xs), v]
    else
      [take(n - 1, with_index(xs, a, xs[n - 1])), v]
    end
  elsif name == "insert" or name == "insert_copy"
    if a < 0 or a > n
      fail_with(failure("NotFound"))
    end
    [append(take(a, xs), cons(args[1], drop(a, xs))), nil]
  elsif name == "clear"
    [[], nil]
  elsif name == "truncate"
    [take(min(a, n), xs), nil]
  elsif name == "reverse"
    [reverse(xs), nil]
  elsif name == "retain"
    [filter(a, xs), nil]
  elsif name == "sort"
    [sort_with(order_of, xs), nil]
  elsif name == "sort_by"
    [sort_with((x, y) -> a(x, y).o - 1, xs), nil]
  elsif name == "reserve"
    [xs, nil]
  elsif name == "buf_set"
    [with_index(xs, a, args[1]), nil]
  elsif name == "buf_pop"
    v = item_at(xs, n - 1)
    [take(n - 1, xs), v]
  elsif name == "set"
    got(xs, a)
    [with_index(xs, a, args[1]), nil]
  elsif name == "consume" or name == "drop_front"
    [cut(xs, a, nil), nil]
  elsif name == "resize"
    [append(take(min(a, n), xs), filled(args[1], max(0, a - n))), nil]
  elsif name == "try_pop"
    if n == 0
      [xs, NONE]
    else
      [take(n - 1, xs), some_of(xs[n - 1])]
    end
  elsif name == "sort_by_key"
    [sort_with((x, y) -> order_of(a(x), a(y)), xs), nil]
  elsif name == "push_i64"
    [append(xs, text_bytes(to_s(a))), nil]
  elsif name == "replace"
    old = got(xs, a)
    [with_index(xs, a, args[1]), old]
  elsif name == "try_remove"
    if a < 0 or a >= n
      [xs, NONE]
    else
      [removed(xs, a), some_of(xs[a])]
    end
  elsif name == "copy_within"
    [copied(xs, a, xs, args[1], args[2]), nil]
  elsif name == "buf_copy"
    [copied(xs, a, args[1], args[2], args[3]), nil]
  elsif name == "copy_from_slice" or name == "copy_from_str"
    [copied_inside(xs, a, args[1], args[2], args[3]), nil]
  elsif name == "swap"
    b = args[1]
    x = item_at(xs, a)
    y = item_at(xs, b)
    [with_index(with_index(xs, a, y), b, x), nil]
  else
    missing("the method `#{name}` of a list")
  end
end

@doc """
place_of: where a key stands in a map, which is a list of key and value pairs in the order they came; nil when it is not there.

    place_of([["a", 1]], "a") #=> 0
"""
def place_of(m, k)
  seat(k, map(car, m))
end

@doc """
same_lists?: whether two lists hold the same things in the same order, by a rule of the program's own.

    same_lists?((x, y) -> x == y, [1, 2], [1, 2]) #=> true
"""
def same_lists?(f, a, b)
  length(a) == length(b) and
    not any?((i) -> not f(a[i], b[i]), range(length(a)))
end

@doc """
same_sets: two sets as one word that `kept_by` can run.
"""
def same_sets(_name, a, args)
  same_members?(a, args[0])
end

@doc """
same_members?: whether two sets or two maps hold the same things, whatever order they came in.

    [same_members?([1, 2], [2, 1]), same_members?([1], [2])] #=> [true, false]
"""
def same_members?(a, b)
  a == b or length(a) == length(b) and not any?((x) -> seat(x, b).nil?, a)
end

def map_word(name, m, args)
  a = first(args)
  i = if length(args) > 0
    place_of(m, a)
  end
  if name == "len"
    length(m)
  elsif name == "is_empty"
    length(m) == 0
  elsif name == "lookup" or name == "get_cloned"
    if i.nil?
      NONE
    else
      some_of(m[i][1])
    end
  elsif name == "get"
    if i.nil?
      fail_with(failure("NotFound"))
    end
    m[i][1]
  elsif member?(name, %w[contains contains_key has])
    i != nil
  elsif name == "index_of_slice_opt"
    if i.nil?
      NONE
    else
      some_of(i)
    end
  elsif name == "keys" or name == "keys_view"
    map(first, m)
  elsif name == "values" or name == "values_view"
    map(last, m)
  elsif name == "entries" or name == "clone"
    m
  elsif name == "for_each"
    each_of(m, (e) -> a(e[0], e[1]))
  else
    missing("the method `#{name}` of a map")
  end
end

def map_edit(name, m, args)
  a = first(args)
  if name == "insert"
    i = place_of(m, a)
    if i.nil?
      [append(m, [[a, args[1]]]), nil]
    else
      [with_index(m, i, [a, args[1]]), nil]
    end
  elsif name == "remove"
    i = place_of(m, a)
    if i.nil?
      [m, NONE]
    else
      [filled_hole(m, i), some_of(m[i][1])]
    end
  elsif name == "clear"
    [[], nil]
  elsif name == "with_value_mut"
    c = cell(m[a][1])
    f = args[1]
    v = f(c)
    [with_index(m, a, [m[a][0], cell_get(c)]), v]
  else
    missing("the method `#{name}` of a map")
  end
end

def option_word(name, x, args)
  full = x.v == "Some" or x.v == "Ok"
  if name == "is_some" or name == "is_ok"
    full
  elsif name == "is_none" or name == "is_err"
    not full
  elsif name == "unwrap"
    if not full
      trap("a value that is not there")
    end
    first(x.p)
  elsif name == "map"
    if full
      f = first(args)
      made(x.s, x.v, x.o, x.n, [f(first(x.p))])
    else
      x
    end
  elsif name == "clone"
    x
  elsif name == "eq"
    x == first(args)
  elsif name == "cmp"
    ordered(x, first(args))
  else
    missing("the method `#{name}` of #{x.s}")
  end
end

@doc """
word: a method chosen by what the value is, for a receiver whose type the lowering could not say.

    word("len", [1, 2], []) #=> 2
"""
def word(name, x, args)
  if string?(x)
    text_word(name, x, args)
  elsif list?(x)
    list_word(name, x, args)
  elsif integer?(x)
    number_word("i64", name, x, args)
  elsif float?(x)
    float_word(name, x, args)
  elsif value?(x)
    option_word(name, x, args)
  elsif boolean?(x) and name == "clone"
    x
  else
    missing("the method `#{name}`")
  end
end

def edit(name, x, args)
  if string?(x)
    text_edit(name, x, args)
  elsif list?(x)
    list_edit(name, x, args)
  else
    missing("the method `#{name}`")
  end
end

KNOWN = {
  "int" => %w[
    checked_add
    checked_sub
    checked_mul
    checked_div
    checked_rem
    checked_neg
    wrapping_add
    wrapping_sub
    wrapping_mul
    wrapping_neg
    wrapping_shl
    saturating_add
    saturating_sub
    saturating_mul
    to_u8
    to_u16
    to_u32
    to_u64
    to_i8
    to_i16
    to_i32
    to_i64
    to_f16
    to_f32
    to_f64
    abs
    min
    max
    cmp
    to_owned
    eq
    clone
    count_ones
    trailing_zeros
    leading_zeros
  ],
  "float" => %w[
    abs
    sqrt
    floor
    ceil
    min
    max
    clone
    cmp
    to_owned
    to_u8
    to_u16
    to_u32
    to_u64
    to_i8
    to_i16
    to_i32
    to_i64
    to_f32
    to_f64
  ],
  "str" => %w[
    len
    is_empty
    trim
    lines
    split
    split_once
    contains
    starts_with
    ends_with
    eq
    cmp
    to_owned
    chars
    bytes
    as_bytes
    to_vec
    replace
    to_upper
    to_lower
    clone
    to_str
    as_str
    view_of
    clear
    push
    push_str
    push_char
    push_byte
    push_u64
    push_i64
    byte
    concat
    reserve
  ],
  "Vec" => %w[
    len
    count
    is_empty
    get
    first
    last
    get_cloned
    get_opt
    clone
    to_vec
    view_of
    as_slice
    iter
    items
    items_view
    keys_view
    contains
    map
    filter
    any
    all
    for_each
    fold
    cmp
    to_owned
    eq
    to_str
    push
    push_byte
    push_bytes
    push_str
    push_u64
    extend
    append
    pop
    remove
    swap_remove
    insert
    clear
    truncate
    reverse
    retain
    sort
    sort_by
    reserve
    swap
    set
    consume
    drop_front
    copy_within
    copy_from_slice
    copy_from_str
    append_copy
    remove_copy
    insert_copy
    replace
    try_remove
    resize
    try_pop
    sort_by_key
    push_i64
    slice_u8
    slice
    view_range
    to_str_range
    byte
    index_of
  ],
  "Map" => %w[
    len
    is_empty
    lookup
    get_cloned
    get
    contains
    contains_key
    has
    index_of_slice_opt
    keys
    keys_view
    values
    values_view
    entries
    clone
    for_each
    insert
    remove
    clear
    with_value_mut
  ],
  "option" => %w[is_some is_ok is_none is_err unwrap map clone eq cmp]
}

@doc """
knows?: whether blue answers a method of a family of types itself.

    [knows?("str", "trim"), knows?("str", "pad")] #=> [true, false]
"""
def knows?(family, name)
  names = get(KNOWN, family)
  names != nil and member?(name, names)
end

def size_bits(t)
  spec = get(INTS, t)
  if spec.nil?
    missing("the size of `#{t}`")
  end
  spec[0]
end

@doc """
intrinsic: what Blood's own library leaves to the machine, answered by blue; `ts` holds the type of the answer and then of each argument.

    intrinsic("rotate_left", ["u8", "u8", "u64"], [129, 1]) #=> 3
"""
def intrinsic(name, ts, xs)
  t = ts[1]
  a = first(xs)
  b = if length(xs) > 1
    xs[1]
  end
  if name == "bitcast" and ts[0] == "u64" and ts[1] == "f64"
    bits_of(a)
  elsif name == "bitcast" and ts[0] == "f64" and ts[1] == "u64"
    of_bits(a)
  elsif name == "bitcast" and get(SMALL, ts[1]) != nil
    small_bits(ts[1], a)
  elsif name == "bitcast" and get(SMALL, ts[0]) != nil
    of_small_bits(ts[0], a)
  elsif name == "cast" or name == "bitcast"
    converted(t, ts[0], a)
  elsif name == "str_byte"
    item_at(text_bytes(a), b)
  elsif name == "str_len"
    length(text_bytes(a))
  elsif name == "slice_len" or name == "buf_len"
    length(a)
  elsif name == "str_concat"
    "#{a}#{b}"
  elsif name == "black_box"
    a
  elsif name == "popcount"
    number_word(t, "count_ones", a, [])
  elsif name == "trailing_zeros" or name == "leading_zeros"
    number_word(t, name, a, [])
  elsif starts_with?(name, "wrapping_")
    number_word(t, name, a, [b])
  elsif name == "rotate_left"
    rotated(t, a, bit_and(b, size_bits(t) - 1))
  elsif name == "rotate_right"
    n = size_bits(t)
    rotated(t, a, bit_and(n - bit_and(b, n - 1), n - 1))
  elsif name == "swap_bytes"
    n = size_bits(t)
    reduce(
      fn(acc, i)
        bit_or(shift_left(acc, 8), bit_and(shift_right_logical(a, 8 * i), 255))
      end,
      0,
      range(n / 8)
    )
  elsif name == "mul_hi"
    mul_high(size_bits(t), a, b)
  elsif starts_with?(name, "f64_") or starts_with?(name, "f32_")
    float_step(after_first(name, "_"), a)
  elsif name == "size_of" or name == "align_of"
    size_bits(last(ts)) / 8
  elsif name == "type_id_lo" or name == "type_id_hi"
    type_mark(name, last(ts))
  elsif name == "current_tid"
    1
  elsif member?(name, %w[volatile_zero_bytes volatile_zero volatile_zero_slice])
    cell_put(a, map((_) -> 0, cell_get(a)))
    nil
  elsif name == "try_crypto_sha1_blocks" or name == "try_crypto_sha256_blocks"
    false
  elsif name == "now_ns"
    now_here
  elsif name == "buf_new"
    []
  elsif name == "str_from_utf8_unchecked"
    as_text(a)
  elsif name == "buf_into_str_unchecked"
    as_text(take(b, a))
  elsif name == "slice_swap" or name == "buf_swap"
    cell_put(a, list_edit("swap", cell_get(a), [b, xs[2]])[0])
    nil
  elsif name == "buf_push"
    cell_put(a, append(cell_get(a), [b]))
    nil
  elsif name == "buf_get"
    item_at(a, b)
  elsif name == "str_push"
    cell_put(a, "#{cell_get(a)}#{b}")
    nil
  elsif name == "carrying_add"
    sum = wrapping(
      t,
      "add",
      wrapping(t, "add", a, b),
      if xs[2]
        1
      else
        0
      end
    )
    [sum, less_num(t, sum, a) or xs[2] and sum == a]
  elsif name == "borrowing_sub"
    gone = wrapping(
      t,
      "sub",
      wrapping(t, "sub", a, b),
      if xs[2]
        1
      else
        0
      end
    )
    [gone, less_num(t, a, b) or xs[2] and a == b]
  elsif name == "clmul_u64"
    reduce(
      fn(acc, i)
        if bit_and(shift_right_logical(b, i), 1) == 1
          bit_xor(acc, shift_left(a, i))
        else
          acc
        end
      end,
      0,
      range(64)
    )
  elsif name == "reverse_bits"
    missing("reverse_bits")
  elsif name == "buf_filled"
    filled(b, a)
  elsif name == "buf_slice"
    cut(a, b, xs[2])
  elsif name == "buf_set"
    cell_put(a, with_index(cell_get(a), b, xs[2]))
    nil
  elsif name == "buf_copy_bytes"
    cell_put(
      a,
      if length(xs) == 4
        copied(cell_get(a), b, cell_get(a), xs[2], xs[3])
      else
        copied(cell_get(a), b, xs[2], xs[3], xs[4])
      end
    )
    nil
  elsif name == "buf_drop_from"
    nil
  elsif name == "buf_truncate"
    cell_put(a, take(min(b, length(cell_get(a))), cell_get(a)))
    nil
  elsif name == "buf_pop"
    held_items = cell_get(a)
    cell_put(a, take(length(held_items) - 1, held_items))
    last(held_items)
  elsif name == "buf_grow_u8"
    held_bytes = take(b, cell_get(a))
    cell_put(
      a,
      append(held_bytes, filled(0, max(0, xs[2] - length(held_bytes))))
    )
    nil
  elsif name == "buf_push_within_cap"
    cell_put(a, append(cell_get(a), [b]))
    true
  elsif name == "str_from_char"
    code_text(a)
  elsif name == "target_linux"
    false
  elsif name == "target_os_enum"
    made("std.os.Os", "MacOs", 1, [], [])
  elsif name == "target_os"
    1
  elsif starts_with?(name, "load_u") and ends_with?(name, "_le")
    n = to_int(before_first(after_first(name, "load_u"), "_")) / 8
    reduce(
      (acc, i) -> bit_or(acc, shift_left(item_at(a, b + i), 8 * i)),
      0,
      range(n)
    )
  elsif starts_with?(name, "store_u") and ends_with?(name, "_le")
    n = to_int(before_first(after_first(name, "store_u"), "_")) / 8
    cell_put(
      a,
      reduce(
        fn(acc, i)
          with_index(
            acc,
            b + i,
            bit_and(shift_right_logical(xs[2], 8 * i), 255)
          )
        end,
        cell_get(a),
        range(n)
      )
    )
    nil
  elsif name == "test_check"
    assert_true(a, "check")
  elsif name == "rt_trap"
    trap("trap #{a}")
  else
    missing("the intrinsic `#{name}`")
  end
end

def length_of(x)
  if string?(x)
    length(text_bytes(x))
  elsif list?(x)
    length(x)
  else
    field_of(x, "len")
  end
end

AHEAD = cell(0)

SAME = cell(nil)

@doc """
now_here: the clock a Blood program reads: the machine's, plus the time its sleeps passed at once.
"""
def now_here()
  now_ns + cell_get(AHEAD)
end

@doc """
pass_time: a sleep, which only moves the program's clock.
"""
def pass_time(ns)
  cell_put(AHEAD, cell_get(AHEAD) + ns)
  nil
end

@doc """
machine: a word of Blood's native runtime that means something to a caller; a text or a list grows by itself in blue, so room is never asked for.
"""
def machine(name, xs)
  a = first(xs)
  if name == "rt.str_with_capacity" or name == "text.with_capacity"
    ""
  elsif name == "rt.str_clear" or name == "rt.str_zeroize"
    cell_put(a, "")
    nil
  elsif name == "rt.str_cap"
    length_of(a)
  elsif name == "rt.mem_replace" or name == "mem.replace"
    old = cell_get(a)
    cell_put(a, xs[1])
    old
  elsif name == "rt.monotonic_ns"
    now_here
  elsif name == "rt.fibers_active"
    false
  elsif name == "perf.steps"
    1
  elsif starts_with?(name, "perf.")
    missing("the count `#{name}` of a machine blue does not have")
  end
end

def as_result(body)
  made("std.Result", "Ok", 0, ["value"], [body()])
rescue :blood_fail as e
  made("std.Result", "Err", 1, ["error"], [e.data])
end

def both(op, a, b)
  if op == "&"
    a and b
  elsif op == "|"
    a or b
  else
    a != b
  end
end

@doc """
float_div: a quotient as IEEE 754 has it: a division by zero is an infinity, or not a number.

    float_div(1.0, 2.0) #=> 0.5
"""
def float_div(a, b)
  if b != 0.0
    a / b
  elsif a == 0.0 or a != a
    INFINITE - INFINITE
  elsif below_zero?(a) != below_zero?(b)
    -INFINITE
  else
    INFINITE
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
small_bits: the bits an `f32` or `f16` is stored as.

    small_bits("f32", 1.0) #=> 1065353216
"""
def small_bits(t, x)
  spec = get(SMALL, t)
  sign = if below_zero?(x)
    shift_left(1, spec[0] + spec[1])
  else
    0
  end
  top = shift_left(shift_left(1, spec[1]) - 1, spec[0])
  if x != x
    bit_or(top, shift_left(1, spec[0] - 1))
  elsif x == INFINITE or x == -INFINITE
    bit_or(sign, top)
  elsif abs(x) < two_to(1 - spec[2])
    bit_or(sign, to_int(abs(x) * two_to(spec[2] - 1 + spec[0])))
  else
    n = bits_of(abs(x))
    e = shift_right_logical(n, 52) - 1023 + spec[2]
    m = shift_right_logical(bit_and(n, 4_503_599_627_370_495), 52 - spec[0])
    bit_or(sign, bit_or(shift_left(e, spec[0]), m))
  end
end

@doc """
of_small_bits: the number an `f32` or `f16` with these bits holds.

    of_small_bits("f32", 1065353216) #=> 1.0
"""
def of_small_bits(t, n)
  spec = get(SMALL, t)
  negative = bit_and(shift_right_logical(n, spec[0] + spec[1]), 1) == 1
  e = bit_and(shift_right_logical(n, spec[0]), shift_left(1, spec[1]) - 1)
  m = bit_and(n, shift_left(1, spec[0]) - 1)
  x = if e == shift_left(1, spec[1]) - 1
    if m == 0
      INFINITE
    else
      INFINITE - INFINITE
    end
  elsif e == 0
    to_float(m) / two_to(spec[2] - 1 + spec[0])
  else
    of_bits(
      bit_or(shift_left(e - spec[2] + 1023, 52), shift_left(m, 52 - spec[0]))
    )
  end
  if negative
    x * -1.0
  else
    x
  end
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

def ensured(r, checks)
  map((f) -> assert_true(f(r), "ensures"), checks)
  r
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

def rotated(t, a, k)
  n = size_bits(t)
  low_bits = fit(n, false, a)
  if k == 0
    a
  else
    fit(
      n,
      starts_with?(t, "i"),
      bit_or(shift_left(low_bits, k), shift_right_logical(low_bits, n - k))
    )
  end
end

@doc """
mul_high: the upper half of a product of two unsigned numbers of `n` bits.

    mul_high(64, -1, -1) #=> -2
"""
def mul_high(n, a, b)
  if n < 64
    shift_right_logical(wrap_mul(a, b), n)
  else
    al = bit_and(a, MASK)
    ah = shift_right_logical(a, 32)
    bl = bit_and(b, MASK)
    bh = shift_right_logical(b, 32)
    m1 = wrap_add(wrap_mul(ah, bl), shift_right_logical(wrap_mul(al, bl), 32))
    m2 = wrap_add(wrap_mul(al, bh), bit_and(m1, MASK))
    wrap_add(
      wrap_mul(ah, bh),
      wrap_add(shift_right_logical(m1, 32), shift_right_logical(m2, 32))
    )
  end
end

def float_step(name, a)
  if name == "trunc"
    whole_float(
      if a < 0.0
        ceiling
      else
        floor
      end,
      a
    )
  else
    float_word(name, a, [])
  end
end

def find_byte(xs, from, to, b)
  if from >= to or xs[from] == b
    min(from, to)
  else
    find_byte(xs, from + 1, to, b)
  end
end

def byte_lines(xs)
  text_lines = (acc, at) -> [acc, at]
  first(text_lines(byte_rows(xs, 0, []), 0))
end

def byte_rows(xs, at, acc)
  n = length(xs)
  if at >= n
    reverse(acc)
  else
    e = find_byte(xs, at, n, 10)
    stop = if e > at and xs[e - 1] == 13
      e - 1
    else
      e
    end
    byte_rows(xs, e + 1, cons(drop(at, take(stop, xs)), acc))
  end
end

def filter_text(text, f)
  out = cell([])
  f(text_bytes(text), out)
  as_text(cell_get(out))
end

def each_line(xs, out, f)
  each_of(byte_rows(as_bytes(xs), 0, []), (l) -> f(l, out))
end

def cell_of(v)
  cell(v)
end

def drawn(state, t)
  s = wrap_add(
    wrap_mul(cell_get(state), 6_364_136_223_846_793_005),
    1_442_695_040_888_963_407
  )
  cell_put(state, s)
  x = bit_xor(s, shift_right_logical(s, 29))
  if t == "bool"
    bit_and(x, 1) == 1
  else
    spec = get(INTS, t)
    fit(spec[0], spec[1], x)
  end
end

def property(seed, trials, f)
  state = cell(seed)
  bad = find(range(trials), (_) -> f(state) == false)
  assert_true(bad.nil?, "property failed on trial #{bad}")
end

LAYERS = cell([])

@doc """
provided: run `body` with this provider answering before the ones outside.
"""
def provided(p, body)
  held = cell_get(LAYERS)
  cell_put(LAYERS, cons(p, held))
  after(body, () -> cell_put(LAYERS, held))
end

def quiet(name)
  {name:, services: [], ops: []}
end

def provider(services, ops)
  {name: "", services:, ops:}
end

def serves?(p, service)
  member?(service, p.services)
end

@doc """
perform: an operation of a service, answered by the nearest provider, with only the ones outside it in force while it runs; else by the service's own default, else by the host.
"""
def perform(service, op, args, spare, base)
  held = cell_get(LAYERS)
  at = find(range(length(held)), (i) -> serves?(held[i], service))
  p = if at != nil
    held[at]
  elsif spare != nil
    spare()
  end
  row = if p != nil
    find(p.ops, (o) -> o[0] == op)
  end
  if row != nil
    outside = if at.nil?
      held
    else
      drop(at + 1, held)
    end
    cell_put(LAYERS, outside)
    f = row[1]
    after(() -> f(*args), () -> cell_put(LAYERS, held))
  elsif base != nil
    base(*args)
  else
    missing("the machine word `#{service}.#{op}`")
  end
end

def type_mark(name, t)
  number_bits("0x#{join(take(15, chars(blake3_hex("#{name} #{t}"))), "")}")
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

@doc """
code_of_bytes: the code point a UTF-8 character holds.

    code_of_bytes([195, 169]) #=> 233
"""
def code_of_bytes(bs)
  head = first(bs)
  start = if head < 128
    head
  elsif head < 224
    head - 192
  elsif head < 240
    head - 224
  else
    head - 240
  end
  reduce((acc, b) -> acc * 64 + b - 128, start, rest(bs))
end

@doc """
words: every runtime word by the name lowered code calls it.
"""
def words()
  {
    "trap" => trap,
    "missing" => missing,
    "fail" => fail_with,
    "leave" => leave,
    "stop" => stop,
    "again" => () -> again,
    "returning" => returning,
    "guarded" => guarded,
    "looped" => looped,
    "while-loop" => while_loop,
    "for-loop" => for_loop,
    "count-loop" => count_loop,
    "stop-of" => stop_of,
    "turned" => turned,
    "same-members" => same_members?,
    "each-of" => each_of,
    "edited" => edited,
    "after" => after,
    "deferred" => deferred,
    "defer-step" => defer_step,
    "assert-true" => assert_true,
    "assert-told" => assert_told,
    "or-else" => or_else,
    "made" => made,
    "is-a" => is_a,
    "field-of" => field_of,
    "field-at" => field_at,
    "with-field" => with_field,
    "with-index" => with_index,
    "item-at" => item_at,
    "cut" => cut,
    "span" => span,
    "filled" => filled,
    "below" => below,
    "add-u64" => add_u64,
    "sub-u64" => sub_u64,
    "mul-u64" => mul_u64,
    "div-u64" => div_u64,
    "rem-u64" => rem_u64,
    "add-in" => add_in,
    "sub-in" => sub_in,
    "mul-in" => mul_in,
    "div-in" => div_in,
    "rem-in" => rem_in,
    "neg-in" => neg_in,
    "shl" => shl,
    "shr" => shr,
    "flip-bits" => flip_bits,
    "float-rem" => float_rem,
    "number-word" => number_word,
    "float-word" => float_word,
    "text-word" => text_word,
    "text-edit" => text_edit,
    "list-word" => list_word,
    "list-edit" => list_edit,
    "map-word" => map_word,
    "kept-by" => kept_by,
    "same-lists" => same_lists?,
    "same-sets" => same_sets,
    "map-edit" => map_edit,
    "word" => word,
    "edit" => edit,
    "option-word" => option_word,
    "ordered" => ordered,
    "order-of" => order_of,
    "text-of" => text_of,
    "shown-by" => shown_by,
    "shown-in" => shown_in,
    "text-join" => text_join,
    "as-text" => as_text,
    "parsed-int" => parsed_int,
    "find-byte" => find_byte,
    "filter-text" => filter_text,
    "each-line" => each_line,
    "cell-of" => cell_of,
    "drawn" => drawn,
    "property" => property,
    "provided" => provided,
    "machine" => machine,
    "as-result" => as_result,
    "wrapping" => wrapping,
    "fit" => fit,
    "wrap-add" => wrap_add,
    "wrap-sub" => wrap_sub,
    "wrap-mul" => wrap_mul,
    "length-of" => length_of,
    "narrowed" => narrowed,
    "both" => both,
    "float-div" => float_div,
    "ensured" => ensured,
    "as-bytes" => as_bytes,
    "splice" => splice,
    "quiet" => quiet,
    "provider" => provider,
    "perform" => perform,
    "race-ok" => race_ok,
    "rank" => rank,
    "set-edit" => set_edit,
    "intrinsic" => intrinsic,
    "some-of" => some_of
  }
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
