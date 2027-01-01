@moduledoc """
miyaku: what a lowered Blood program calls. Blood's numbers, failures, control flow and standard words, each answered by blue. Control flow is `tsugiki/nagare` and the width of numbers is `tsugiki/haba`.

    as_text([104, 105]) #=> "hi"
"""

use("junjo", [:sort_with])
use("kazu", %i[abs max min])
use("moji", %i[after_first before_first strip_suffix trim])
use("retsu", %i[first last rest])

use(
  "tsugiki/haba",
  %i[
    INFINITE
    INTS
    MASK
    SMALL
    add_in
    add_u64
    below
    below_zero?
    bit_count
    bits_of
    chosen_float
    converted
    div_in
    div_u64
    exact
    fit
    flip_bits
    float_rem
    leading
    less_num
    limits
    mul_in
    mul_u64
    narrowed
    neg_in
    number_bits
    of_bits
    of_small_bits
    rem_in
    rem_u64
    saturating
    shl
    show_u64
    shr
    small_bits
    sub_in
    sub_u64
    trailing
    turned
    whole_float
    wrap_add
    wrap_mul
    wrap_sub
    wrapping
  ]
)

use(
  "tsugiki/nagare",
  %i[
    after
    again
    count_loop
    defer_step
    deferred
    each_of
    edited
    fail_with
    for_loop
    gathered
    guarded
    leave
    looped
    missing
    returning
    stop
    stop_of
    trap
    while_loop
  ]
)

use(
  "tsugiki/namamoji",
  %i[code_text mended raw_bytes raw_joined raw_text stray_at]
)

def assert_true(ok, what)
  if not ok
    raise(:guest_assert, what)
  end
end

@doc """
assert_said: stops with the message that the assertion was written to say, worked out only when it fails.
"""
def assert_said(ok, says)
  if not ok
    raise(:guest_assert, says())
  end
end

def assert_told(holds, what, sides)
  if not holds
    both = sides()
    raise(:guest_assert, "#{what}: #{show(both[0])} against #{show(both[1])}")
  end
end

@doc """
or_else: the value of `body`, or `other` when it fails or answers None or Err.
"""
def or_else(body, other, unwraps)
  held_or(body(), other, unwraps)
rescue :guest_fail
  other()
end

@doc """
held_or: the value inside `v`, or `other` when `v` is None or Err. A failure in the arguments of the call that made `v` is not its concern, and goes on.
"""
def held_or(v, other, unwraps)
  if unwraps and value?(v) and member?(v.v, %w[None Err])
    other()
  elsif unwraps and value?(v) and member?(v.v, %w[Some Ok])
    first(v.p)
  else
    v
  end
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
      inside(x, i)
    end
  end
end

@doc """
IN_PLACE: the order number of a struct whose one value Blood writes in place, so blue holds it in a cell.
"""
IN_PLACE = -1

@doc """
inside: the value in a seat of a struct, read out of its cell when the struct is written in place.

    inside(made("Slot", nil, IN_PLACE, ["value"], [cell(7)]), 0) #=> 7
"""
def inside(x, i)
  if x.o == IN_PLACE
    cell_get(x.p[i])
  else
    x.p[i]
  end
end

def field_at(x, i)
  inside(x, i)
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
    raw_bytes(xs)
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
    raw_text(part)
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

MOST_ITEMS = 134_217_728

ROOM = cell(MOST_ITEMS)

@doc """
filled: a list of `n` times one value. blue holds each item as a value of 16 bytes, so a list longer than the run allows is refused by name and only its test ends.

    filled(0, 3) #=> [0, 0, 0]
"""
def filled(x, n)
  if n > cell_get(ROOM)
    missing("a list of #{n} items, over the #{cell_get(ROOM)} of `run.items`")
  end
  map((_) -> x, range(n))
end

test "a split at nothing is the text whole, and a line ends before its `\\r`"
  assert text_word("split", "ab", [""]) == ["ab"]
  assert text_word("split", "", [""]) == [""]
  assert text_word("lines", join_lines(["a\r", "b\r"]), []) == %w[a b]
  assert text_word("lines", "", []) == []
  assert text_word("lines", join_lines(["a\rx", "b\r\r", "c\r"]), []) ==
    ["a\rx", "b\r", "c"]
end

test "a replace of nothing changes nothing"
  assert text_word("replace", "aaa", ["", "x"]) == "aaa"
end

test "a list is walked one item at a time, and what is no scalar is written as the mark for it"
  assert list_edit("next", [1, 2], []) == [[2], some_of(1)]
  assert list_edit("next", [], []) == [[], NONE]
  mark = code_text(65533)
  assert map(
    (c) -> intrinsic("str_from_char", [], [c]),
    [65, 55296, 1_114_112]
  ) == ["A", mark, mark]
end

test "a list over the room of the run is refused by name"
  held = cell_get(ROOM)
  cell_put(ROOM, 2)
  assert filled(7, 2) == [7, 7]
  assert (filled(7, 3) rescue :refused) == :refused
  cell_put(ROOM, held)
end

def checked(t, op, a, b)
  if (op == "div" or op == "rem") and b == 0
    fail_with(failure("DivByZero"))
  end
  begin
    exact(t, op, a, b)
  rescue :guest_trap
    fail_with(failure("Overflow"))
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

@doc """
order_of: below, at or above 0 as `a` comes before, with or after `b`: numbers, text by its bytes, lists by element, values by variant and then by field.

    order_of([1, 2], [1, 3]) #=> -1
"""
def order_of(a, b)
  if string?(a)
    order_lists(raw_bytes(a), raw_bytes(b), 0)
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
  elsif a.nil?
    0
  elsif a != a or b != b
    compare(nan_place(a), nan_place(b))
  else
    compare(a, b)
  end
end

def nan_place(x)
  if x != x
    1
  else
    0
  end
end

@doc """
order_u64: the order of two unsigned numbers of 64 bits, which blue holds as signed ones.

    order_u64(-1, 5) #=> 1
"""
def order_u64(a, b)
  if below(a, b)
    -1
  elsif a == b
    0
  else
    1
  end
end

@doc """
order_in: the order of two values by one rule for each part, `fs`, a list of rules for each variant.

    order_in([[order_u64]], made("Id", nil, 0, ["n"], [-1]), made("Id", nil, 0, ["n"], [5])) #=> 1
"""
def order_in(fs, a, b)
  if list?(a)
    order_parts(fs[0], a, b, 0)
  elsif a.o == b.o
    order_parts(fs[max(a.o, 0)], a.p, b.p, 0)
  else
    compare(a.o, b.o)
  end
end

def order_parts(fs, a, b, i)
  if i >= length(fs)
    0
  else
    f = fs[i]
    o = f(a[i], b[i])
    if o == 0
      order_parts(fs, a, b, i + 1)
    else
      o
    end
  end
end

@doc """
same_in?: whether two values are equal by one rule for each part, `fs`, a list of rules for each variant.

    same_in?([[same_members?]], [[1, 2]], [[2, 1]]) #=> true
"""
def same_in?(fs, a, b)
  if list?(a)
    not any?((i) -> not call_rule(fs[0][i], a[i], b[i]), range(length(a)))
  else
    a.o == b.o and
      not any?(
        (i) -> not call_rule(fs[max(a.o, 0)][i], a.p[i], b.p[i]),
        range(length(a.p))
      )
  end
end

def call_rule(f, a, b)
  f(a, b)
end

@doc """
order_each: the order of two lists by the rule of their items.

    order_each(order_u64, [1, -1], [1, 5]) #=> 1
"""
def order_each(f, a, b)
  n = min(length(a), length(b))
  i = find(range(n), (j) -> f(a[j], b[j]) != 0)
  if i.nil?
    compare(length(a), length(b))
  else
    f(a[i], b[i])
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
    show(made("a.Yard", nil, 0, [], [])) #=> "Yard {}"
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
    if length(x.p) == 0 and x.v.nil?
      "#{head} {}"
    elsif length(x.p) == 0
      head
    elsif first(x.n) == "0"
      "#{head}(#{join(map(show, x.p), ", ")})"
    else
      "#{head} { #{join(map((i) -> "#{x.n[i]}: #{show(inside(x, i))}", range(length(x.p))), ", ")} }"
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
wiped: a value of the same kind whose every byte is zero.

    wiped([true, 3, 2.5]) #=> [false, 0, 0.0]
"""
def wiped(x)
  if list?(x)
    map(wiped, x)
  elsif value?(x)
    assoc(x, :p, map(wiped, x.p))
  elsif boolean?(x)
    false
  elsif float?(x)
    0.0
  else
    0
  end
end

@doc """
shown_in: a list, an option, a result or a tuple written out by the rule its parts are written by.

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
    f = if x.v == "Err"
      fs[1]
    else
      first(fs)
    end
    "#{last(split(kind, "."))}.#{x.v} { #{first(x.n)}: #{f(first(x.p))} }"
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
    raw_bytes(x)
  else
    x
  end
end

def as_text(xs)
  if string?(xs)
    return xs
  end
  if bytes_text(xs).nil?
    fail_with(made("std.Malformed", nil, 0, ["at"], [stray_at(xs, 0)]))
  end
  raw_text(xs)
end

@doc """
loose_text: bytes a program says are text, unasked: ones that are not UTF-8 need a run whose text may hold any byte.

    loose_text([104, 105]) #=> "hi"
"""
def loose_text(xs)
  t = if string?(xs)
    xs
  else
    raw_text(xs)
  end
  if t.nil?
    missing("a text that is not UTF-8, without `at.text: bytes`")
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
  codes = raw_bytes(digits)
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
ended_lines: the lines of a text, each without its line break and without one `\r` before it, and no empty line after the last break.
"""
def ended_lines(s)
  if s == ""
    []
  else
    map(
      (l) -> strip_suffix(l, "\r"),
      split(strip_suffix(s, line_break), line_break)
    )
  end
end

@doc """
text_word: a method of a text that leaves it as it is.

    text_word("trim", " a ", []) #=> "a"
"""
def text_word(name, s, args)
  a = first(args)
  if name == "len"
    length(raw_bytes(s))
  elsif name == "is_empty"
    s == ""
  elsif name == "byte"
    item_at(raw_bytes(s), a)
  elsif name == "concat"
    raw_joined(s, a)
  elsif name == "trim"
    trim(s)
  elsif name == "lines"
    ended_lines(s)
  elsif name == "split"
    if a == ""
      [s]
    else
      split(s, a)
    end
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
    map((ch) -> code_of_bytes(text_bytes(ch)), chars(mended(s)))
  elsif name == "bytes" or name == "as_bytes" or name == "to_vec"
    raw_bytes(s)
  elsif name == "replace"
    if a == ""
      s
    else
      replace(s, a, args[1])
    end
  elsif name == "to_upper"
    upcase(mended(s))
  elsif name == "to_lower"
    downcase(mended(s))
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
    room_for(length(raw_bytes(s)), a)
    [s, nil]
  elsif name == "push_byte"
    [raw_joined(s, raw_text([a])), nil]
  elsif integer?(a) and member?(name, %w[push push_char])
    [raw_joined(s, raw_text(text_bytes(code_text(a)))), nil]
  elsif member?(name, %w[push push_str push_char])
    [raw_joined(s, a), nil]
  elsif name == "push_u64"
    ["#{s}#{show_u64(a)}", nil]
  elsif name == "push_i64"
    [raw_joined(s, a), nil]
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

@doc """
at_most: an unsigned count, no more than `n`.

    at_most(-1, 5) #=> 5
"""
def at_most(count, n)
  if count < 0 or count > n
    n
  else
    count
  end
end

@doc """
retained: the items `keep` says yes to, and the failure that stopped it, or nil. What it was not asked about stays, the item it failed on first.
"""
def retained(keep, xs)
  asked = cell(0)
  kept = cell([])
  each_of(
    xs,
    fn(x)
      yes = keep(x)
      cell_put(asked, cell_get(asked) + 1)
      if yes
        cell_put(kept, cons(x, cell_get(kept)))
      end
    end
  )
  [reverse(cell_get(kept)), nil]
rescue :guest_fail as e
  [append(reverse(cell_get(kept)), drop(cell_get(asked), xs)), {fault: e}]
end

@doc """
let_go: goes on, or fails now with the failure a word kept until its list was put back.
"""
def let_go(kept)
  if kept != nil
    raise(kept.fault)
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
    [take(at_most(a, n), xs), nil]
  elsif name == "reverse"
    [reverse(xs), nil]
  elsif name == "retain"
    retained(a, xs)
  elsif name == "sort"
    f = if a.nil?
      order_of
    else
      a
    end
    [sort_with(f, xs), nil]
  elsif name == "sort_by"
    [sort_with((x, y) -> a(x, y).o - 1, xs), nil]
  elsif name == "reserve"
    room_for(n, a)
    [xs, nil]
  elsif name == "buf_set"
    [with_index(xs, a, args[1]), nil]
  elsif name == "buf_pop"
    v = item_at(xs, n - 1)
    [take(n - 1, xs), v]
  elsif name == "set"
    got(xs, a)
    [with_index(xs, a, args[1]), nil]
  elsif name == "consume"
    [cut(xs, a, nil), nil]
  elsif name == "drop_front"
    [drop(at_most(a, n), xs), nil]
  elsif name == "resize"
    [append(take(min(a, n), xs), filled(args[1], max(0, a - n))), nil]
  elsif name == "next"
    if n == 0
      [xs, NONE]
    else
      [drop(1, xs), some_of(xs[0])]
    end
  elsif name == "try_pop"
    if n == 0
      [xs, NONE]
    else
      [take(n - 1, xs), some_of(xs[n - 1])]
    end
  elsif name == "sort_by_key"
    [sort_with((x, y) -> order_of(a(x), a(y)), xs), nil]
  elsif name == "push_i64"
    [append(xs, raw_bytes(to_s(a))), nil]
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
    if at_most(a, n) != a or
        at_most(args[1], n) != args[1] or
        at_most(args[2], n - max(a, args[1])) != args[2]
      trap("requires_violation in std.Vec.copy_within")
    end
    [copied(xs, a, xs, args[1], args[2]), nil]
  elsif name == "buf_within"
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

@doc """
over_start: a list whose first items are the ones given.

    over_start([1, 2, 3], [7, 8]) #=> [7, 8, 3]
"""
def over_start(xs, ys)
  append(ys, drop(length(ys), xs))
end

@doc """
with_values: a map whose values are the ones given, in the order of its keys.

    with_values([["a", 1], ["b", 2]], [3, 4]) #=> [["a", 3], ["b", 4]]
"""
def with_values(m, vs)
  map((i) -> [m[i][0], vs[i]], range(length(m)))
end

def map_word(name, m, args)
  if ends_with?(name, "_bytes")
    map_known(strip_suffix(name, "_bytes"), m, [as_text(args[0]) rescue nil])
  else
    map_known(name, m, args)
  end
end

def map_known(name, m, args)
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
    next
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
    lookup_bytes
    contains_bytes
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
    item_at(raw_bytes(a), b)
  elsif name == "str_len"
    length(raw_bytes(a))
  elsif name == "slice_len" or name == "buf_len"
    length(a)
  elsif name == "str_concat"
    raw_joined(a, b)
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
  elsif name == "cpu_has"
    false
  elsif name == "site_here"
    0
  elsif member?(name, %w[volatile_zero_bytes volatile_zero volatile_zero_slice])
    cell_put(a, map(wiped, cell_get(a)))
    nil
  elsif name == "try_crypto_sha1_blocks" or name == "try_crypto_sha256_blocks"
    false
  elsif name == "now_ns"
    now_here
  elsif name == "buf_new"
    []
  elsif name == "str_from_utf8_unchecked"
    loose_text(a)
  elsif name == "buf_into_str_unchecked"
    loose_text(take(b, a))
  elsif name == "slice_swap" or name == "buf_swap"
    cell_put(a, list_edit("swap", cell_get(a), [b, xs[2]])[0])
    nil
  elsif name == "buf_push"
    cell_put(a, append(cell_get(a), [b]))
    nil
  elsif name == "buf_get"
    item_at(a, b)
  elsif name == "str_push"
    cell_put(a, raw_joined(cell_get(a), b))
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
    out = item_at(held_items, length(held_items) - 1)
    cell_put(a, take(length(held_items) - 1, held_items))
    out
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
    if a < 0 or a > 1_114_111 or a >= 55296 and a <= 57343
      code_text(65533)
    else
      code_text(a)
    end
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

@doc """
CAP_LIMIT: no list and no text of Blood has room for this many items: a capacity word this big says that there is no value.
"""
CAP_LIMIT = 281_474_976_710_656

@doc """
room_for: traps where Blood has no room for `more` items after `used`. A number past the signed half is held below 0.

    room_for(3, 5) #=> nil
"""
def room_for(used, more)
  if more < 0 and used + more >= 0
    trap("integer_overflow")
  elsif more < 0 or used + more >= CAP_LIMIT
    trap("arena_out_of_memory")
  end
end

def length_of(x)
  if string?(x)
    length(raw_bytes(x))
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
  now_ns + cell_get(AHEAD) - cell_get(RESTED)
end

@doc """
RESTED: of the time the program's clock is ahead, what really went by while a task waited for the outside.
"""
RESTED = cell(0)

APART = cell(false)

@doc """
clock_apart: whether tasks tell the time by a clock of their own, which stands still unless one of them waits.
"""
def clock_apart(on)
  cell_put(APART, on)
end

@doc """
turn_clock: the clock that tasks tell the time by.
"""
def turn_clock()
  if cell_get(APART)
    cell_get(AHEAD)
  else
    now_here
  end
end

@doc """
rested_for: a wait for the outside, whose real time moves the tasks' own clock too.
"""
def rested_for(pause, ms)
  from = now_ns
  out = pause(ms)
  if cell_get(APART)
    gone = now_ns - from
    cell_put(AHEAD, cell_get(AHEAD) + gone)
    cell_put(RESTED, cell_get(RESTED) + gone)
  end
  out
end

@doc """
pass_time: a sleep, which only moves the program's clock.
"""
def pass_time(ns)
  cell_put(AHEAD, cell_get(AHEAD) + ns)
  nil
end

@doc """
clock_set: the program's clock back on the real one, as when a program starts.
"""
def clock_set()
  cell_put(AHEAD, 0)
  cell_put(RESTED, 0)
end

test "the tasks' own clock stands still unless one of them waits"
  clock_apart(true)
  clock_set
  assert turn_clock == 0
  pass_time(7)
  assert turn_clock == 7
  rested_for((_ms) -> sleep_ms(2), 2)
  assert turn_clock >= 2_000_007
  assert now_here - now_ns <= 7
  clock_apart(false)
  clock_set
  assert turn_clock >= now_here - 1_000_000_000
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
    held = length_of(
      if cell?(a)
        cell_get(a)
      else
        a
      end
    )
    if held > 23
      held
    else
      0
    end
  elsif name == "rt.mem_replace" or name == "mem.replace"
    old = cell_get(a)
    cell_put(a, xs[1])
    old
  elsif name == "rt.monotonic_ns"
    now_here
  elsif name == "perf.steps"
    1
  elsif starts_with?(name, "perf.")
    counted_as(name)
  end
end

@doc """
COUNTS: what a run does with Blood's counts of a machine, such as its allocations: nil refuses them by name, and a list answers nothing allocated and keeps the names that were read, so a test whose budget was not measured is told apart.
"""
COUNTS = cell(nil)

def counted_as(name)
  held = cell_get(COUNTS)
  if held.nil?
    missing("the count `#{name}` of a machine blue does not have")
  end
  if not member?(name, held)
    cell_put(COUNTS, append(held, [name]))
  end
  0
end

test "a count of a machine is refused by name, or answers nothing and is remembered"
  assert (counted_as("perf.heap_allocs") rescue :refused) == :refused
  cell_put(COUNTS, [])
  assert counted_as("perf.heap_allocs") + counted_as("perf.heap_allocs") == 0
  assert cell_get(COUNTS) == ["perf.heap_allocs"]
  cell_put(COUNTS, nil)
end

def as_result(body)
  made("std.Result", "Ok", 0, ["value"], [body()])
rescue :guest_fail as e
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
merged: two numbers joined bit by bit, or two truths: `&` keeps what both have, `|` what either has.

    merged("&", 6, 3) #=> 2
    merged("|", false, true) #=> true
"""
def merged(op, a, b)
  if boolean?(a)
    both(op, a, b)
  elsif op == "&"
    bit_and(a, b)
  else
    bit_or(a, b)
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

def ensured(r, checks, what)
  map((f) -> assert_true(f(r), what), checks)
  r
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

def each_line(xs, out, f)
  each_of(byte_rows(as_bytes(xs), 0, []), (l) -> f(l, out))
end

def cell_of(v)
  cell(v)
end

@doc """
property: a body run on a tape of its own for each trial, from a seed that moves with the trial.
"""
def property(seed, trials, tape_of, f)
  bad = find(
    range(trials),
    (i) -> f(cell(tape_of(wrapping_add(seed, i)))) == false
  )
  assert_true(bad.nil?, "property failed on trial #{to_s(bad)}")
end

LAYERS = cell([])

@doc """
provided: run `body` with this provider answering before the ones outside.
"""
def provided(p, body)
  held = cell_get(LAYERS)
  cell_put(LAYERS, cons(p, held))
  after(
    body,
    fn()
      cell_put(LAYERS, held)
      if p[:undo] != nil
        undone(p.undo)
      end
    end
  )
end

@doc """
undone: what a layer put off until it is left, the last one first; each one runs though the one before it failed.
"""
def undone(steps)
  if length(steps) > 0
    after(last(steps), () -> undone(butlast(steps)))
  end
end

def quiet(name)
  {name:, services: [], ops: []}
end

def provider(services, ops, rest, undo)
  {name: "", services:, ops:, rest:, undo:}
end

def serves?(p, service)
  member?(service, p.services)
end

@doc """
perform: an operation of a service, answered by the nearest provider, with only the ones outside it in force while it runs; a provider that ends in `..` passes on what it does not name; else by the service's own default, else by the host.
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
  outside = if at.nil?
    held
  else
    drop(at + 1, held)
  end
  if row != nil
    cell_put(LAYERS, outside)
    f = row[1]
    after(() -> f(*args), () -> cell_put(LAYERS, held))
  elsif at != nil and p.rest
    cell_put(LAYERS, outside)
    after(
      () -> perform(service, op, args, spare, base),
      () -> cell_put(LAYERS, held)
    )
  elsif base != nil
    base(*args)
  else
    missing("the machine word `#{service}.#{op}`")
  end
end

test "a layer that ends in `..` passes on what it does not name, and one that does not is asked no further"
  say = (n, rest) -> provider(["S"], [["who", () -> n]], rest, [])
  part = (rest) -> provider(["S"], [["what", () -> "part"]], rest, [])
  asked = fn(inner, op)
    provided(
      say("whole", false),
      () -> provided(inner, () -> perform("S", op, [], nil, nil))
    )
  end
  assert asked(part(true), "who") == "whole"
  assert asked(part(true), "what") == "part"
  assert (asked(part(false), "who") rescue :missing) == :missing
  assert cell_get(LAYERS) == []
end

def type_mark(name, t)
  number_bits("0x#{join(take(15, chars(blake3_hex("#{name} #{t}"))), "")}")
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
    "gathered" => gathered,
    "edited" => edited,
    "after" => after,
    "place" => (read, write) -> {read:, write:},
    "deferred" => deferred,
    "defer-step" => defer_step,
    "assert-true" => assert_true,
    "assert-said" => assert_said,
    "assert-told" => assert_told,
    "or-else" => or_else,
    "held-or" => held_or,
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
    "room-for" => room_for,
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
    "property" => property,
    "same-lists" => same_lists?,
    "same-in" => same_in?,
    "with-values" => with_values,
    "over-start" => over_start,
    "same-sets" => same_sets,
    "map-edit" => map_edit,
    "word" => word,
    "edit" => edit,
    "option-word" => option_word,
    "ordered" => ordered,
    "order-of" => order_of,
    "order-u64" => order_u64,
    "order-in" => order_in,
    "order-each" => order_each,
    "let-go" => let_go,
    "ordering" => ordering,
    "text-of" => text_of,
    "shown-by" => shown_by,
    "shown-in" => shown_in,
    "text-join" => text_join,
    "as-text" => as_text,
    "parsed-int" => parsed_int,
    "find-byte" => find_byte,
    "each-line" => each_line,
    "cell-of" => cell_of,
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
    "rank" => rank,
    "set-edit" => set_edit,
    "intrinsic" => intrinsic,
    "some-of" => some_of
  }
end

test "an order follows the type: unsigned numbers, a program's own rule, and not-a-number last"
  nan = INFINITE - INFINITE
  assert order_of(nan, 1.0) == 1
  assert order_of(1.0, nan) == -1
  assert order_of(nan, nan) == 0
  assert order_of(nil, nil) == 0
  assert order_each(order_u64, [-1], []) == 1
  assert order_each(order_u64, [], []) == 0
  assert list_edit("sort", [-1, 5], [order_u64]) == [[5, -1], nil]
  assert list_edit("sort", [5, -1], []) == [[-1, 5], nil]
end

test "a filter that fails keeps what it has, and what it did not ask about"
  picky = fn(x)
    if x == 3
      fail_with(failure("Boom"))
    end
    x > 1
  end
  [kept, fault] = list_edit("retain", [1, 2, 3, 0], [picky])
  assert kept == [2, 3, 0]
  assert (let_go(fault) rescue :guest_fail) == :guest_fail
  assert let_go(nil).nil?
  assert list_edit("retain", [], [picky]) == [[], nil]
end

test "a count over the signed half is a large one"
  assert list_edit("drop_front", [1, 2], [-1]) == [[], nil]
  assert list_edit("truncate", [1, 2], [-1]) == [[1, 2], nil]
  assert (list_edit("copy_within", [1, 2], [1, 0, 2]) rescue :guest_trap) ==
    :guest_trap
end

test "code_of_bytes"
  assert code_of_bytes([195, 169]) == 233
end

test "mul_high"
  assert mul_high(64, -1, -1) == -2
end

test "float_div"
  assert float_div(1.0, 2.0) == 0.5
end

test "merged"
  assert merged("&", 6, 3) == 2
end

test "intrinsic"
  assert intrinsic("rotate_left", %w[u8 u8 u64], [129, 1]) == 3
end

test "word"
  assert word("len", [1, 2], []) == 2
end

test "same_lists?"
  assert same_lists?((x, y) -> x == y, [1, 2], [1, 2]) == true
end

test "place_of"
  assert place_of([["a", 1]], "a") == 0
end

test "at_most"
  assert at_most(-1, 5) == 5
end

test "as_text"
  assert as_text([104, 105]) == "hi"
end

test "shown_by"
  assert shown_by((x, s) -> cell_put(s, "<#{x}>"), 1) == "<1>"
end

test "shown_in"
  assert shown_in("Vec", [(x) -> "<#{x}>"], [1, 2]) == "[<1>, <2>]"
  sides = [(x) -> "<#{x}>", (x) -> "!#{x}"]
  result = fn(v, n, x)
    shown_in("std.Result", sides, made("std.Result", v, 0, [n], [x]))
  end
  assert result("Ok", "value", 1) == "Result.Ok { value: <1> }"
  assert result("Err", "error", 2) == "Result.Err { error: !2 }"
end

test "show"
  assert show(made("a.Door", "Open", 0, [], [])) == "Door.Open"
  assert show(made("a.Yard", nil, 0, [], [])) == "Yard {}"
end

test "wiped"
  assert wiped([true, 3, 2.5]) == [false, 0, 0.0]
  assert wiped(made("Pair", nil, 0, ["a"], [7])) ==
    made("Pair", nil, 0, ["a"], [0])
end

test "filled_hole"
  assert filled_hole([1, 2, 3], 0) == [3, 2]
end

test "rank"
  assert rank(ordering(5)) == 1
end

test "order_in"
  assert order_in(
    [[order_u64]],
    made("Id", nil, 0, ["n"], [-1]),
    made("Id", nil, 0, ["n"], [5])
  ) == 1
end

test "number_word"
  assert number_word("i64", "abs", -4, []) == 4
end

test "inside"
  assert inside(made("Slot", nil, IN_PLACE, ["value"], [cell(7)]), 0) == 7
end

test "the room of a text is read through the variable that holds it"
  assert machine("rt.str_cap", [cell("abc")]) == 0
  assert machine("rt.str_cap", ["abcdefghijklmnopqrstuvwxyz"]) == 26
  assert machine("rt.str_cap", [cell("")]) == 0
end

def why_no_room(used, more)
  room_for(used, more)
rescue e
  e.message
end

test "no list has room for what Blood cannot count"
  assert why_no_room(0, 1000).nil?
  assert why_no_room(0, CAP_LIMIT) == "arena_out_of_memory"
  assert why_no_room(0, -1) == "arena_out_of_memory"
  assert why_no_room(3, -1) == "integer_overflow"
end
