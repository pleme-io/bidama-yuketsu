@moduledoc """
How many bytes a type takes in Blood's machine: sizes, alignments, and the spare values an enum is stored in.

    fitted(5, 4) #=> 8
"""

use("junjo", [:sort_stable_by])
use("kazu", %i[max min])
use("retsu", %i[first last])
use("tsugiki/nagare", [:missing])

HANDLES = {
  "str" => [24, 16],
  "buf" => [24, 16],
  "Vec" => [24, 16],
  "std.Vec" => [24, 16],
  "Box" => [8, 0],
  "std.Box" => [8, 0],
  "fn" => [16, nil]
}

NAMED = {"Map" => "std.Map", "Set" => "std.Set", "Bytes" => "std.bytes.Bytes"}

SCALARS = {
  "bool" => 1,
  "u8" => 1,
  "i8" => 1,
  "u16" => 2,
  "i16" => 2,
  "f16" => 2,
  "u32" => 4,
  "i32" => 4,
  "f32" => 4,
  "u64" => 8,
  "i64" => 8,
  "f64" => 8,
  "u128" => 16,
  "i128" => 16
}

@doc """
fitted: a size rounded up to an alignment.

    fitted(5, 4) #=> 8
"""
def fitted(n, align)
  up = n + align - 1
  up - up % align
end

def flat(size, align)
  {size:, align:, spare: 0, at: 0, loop: false}
end

def spared(r, spare, at)
  assoc(assoc(r, :spare, spare), :at, at)
end

@doc """
room: the size and alignment of a type, with how many values it never holds and where they sit. `look(ns, name)` answers `[full name, declaration]`, and `count(ns, e)` the number an array length is.
"""
def room(look, count, ns, t, vars, path)
  bound = get(vars, t.n)
  if bound != nil and bound[:vars] != nil
    room(look, count, bound.ns, bound.t, bound.vars, path)
  elsif bound != nil
    room(look, count, "", bound, {}, path)
  elsif t.n == "()"
    joined(map((x) -> room(look, count, ns, x, vars, path), t.a), 1)
  elsif t[:size] != nil
    each = room(look, count, ns, first(t.a), vars, path)
    flat(each.size * count(ns, t.size), each.align)
  elsif t[:slice] == true
    spared(flat(16, 8), shift_left(1, 63), 8)
  elsif t.n == "simd"
    lane = room(look, count, ns, first(t.a), vars, path)
    size = lane.size * to_int(t.a[1].n)
    flat(size, min(16, size))
  elsif get(SCALARS, t.n) != nil
    n = get(SCALARS, t.n)
    if t.n == "bool"
      assoc(flat(1, 1), :spare, 254)
    else
      flat(n, n)
    end
  elsif get(HANDLES, t.n) != nil
    h = get(HANDLES, t.n)
    spare = if h[1] == 0
      16
    else
      shift_left(1, 47)
    end
    if h[1].nil?
      flat(h[0], 8)
    else
      spared(flat(h[0], 8), spare, h[1])
    end
  else
    named(look, count, ns, t, vars, path)
  end
end

def named(look, count, ns, t, vars, path)
  found = look(ns, get(NAMED, t.n) or t.n)
  if found.nil?
    missing("the size of `#{t.n}`")
  end
  full = found[0]
  d = found[1]
  if get(HANDLES, full) != nil
    room(look, count, ns, {n: full, a: []}, {}, path)
  elsif member?(full, path)
    assoc(flat(0, 1), :loop, true)
  else
    inner = reduce(
      (m, i) -> assoc(m, d.params[i], {ns:, t: t.a[i], vars:}),
      {},
      range(min(length(d.params), length(t.a)))
    )
    declared((x) -> room(look, count, d.ns, x, inner, cons(full, path)), d)
  end
end

def declared(measure, d)
  if d.k == :type
    r = measure(d.type)
    if d[:holds] != nil and r.spare == 0
      assoc(r, :spare, 1)
    else
      r
    end
  elsif d.k == :struct
    record(measure, d)
  elsif d.k == :enum
    choice(measure, d)
  else
    missing("the size of `#{d.name}`")
  end
end

def value_or(x, other)
  if x.nil?
    other
  else
    x
  end
end

def written(d, name)
  find(value_or(d[:attrs], []), (a) -> a.name == name)
end

def raised(d)
  a = written(d, "align")
  if a.nil?
    1
  else
    to_int(first(a.args).s)
  end
end

@doc """
record: a struct's size. Blood lays the fields with the widest alignment first, unless `@repr` keeps them as C has them.
"""
def record(measure, d)
  parts = parts_of(measure, d.fields)
  r = joined(
    if written(d, "repr").nil?
      sort_stable_by((p) -> -p.align, parts)
    else
      parts
    end,
    raised(d)
  )
  plain = written(d, "repr").nil? and
    written(d, "align").nil? and
    written(d, "interior_mut").nil?
  if plain and length(parts) == 1
    spared(r, first(parts).spare, first(parts).at)
  else
    r
  end
end

def parts_of(measure, fields)
  map(
    fn(f)
      r = measure(f.type)
      assoc(r, :align, max(r.align, raised(f)))
    end,
    fields
  )
end

@doc """
joined: parts laid one after the other, each at its own alignment.

    joined([{size: 1, align: 1, loop: false}, {size: 8, align: 8, loop: false}], 1).size #=> 16
"""
def joined(parts, least)
  align = reduce((m, r) -> max(m, r.align), least, parts)
  size = reduce((n, r) -> fitted(n, r.align) + r.size, 0, parts)
  assoc(flat(fitted(size, align), align), :loop, any?((r) -> r.loop, parts))
end

def tag_bytes(n)
  if n <= 256
    1
  elsif n <= 65536
    2
  else
    4
  end
end

def choice(measure, d)
  rows = map(
    fn(v)
      parts = parts_of(measure, v.fields)
      whole = joined(parts, 1)
      if whole.loop
        {n: length(parts), whole: flat(8, 8), one: assoc(flat(8, 8), :spare, 1)}
      else
        {
          n: length(parts),
          whole:,
          one: if length(parts) == 1
            first(parts)
          end
        }
      end
    end,
    d.variants
  )
  repr = written(d, "repr")
  tag = if repr != nil
    value_or(get(SCALARS, value_or(last(repr.args)[:n], "u32")), 4)
  else
    tag_bytes(length(rows))
  end
  inside = joined(
    [
      flat(tag, tag),
      flat(
        reduce((m, r) -> max(m, r.whole.size), 0, rows),
        reduce((m, r) -> max(m, r.whole.align), 1, rows)
      )
    ],
    raised(d)
  )
  if empty?(rows)
    flat(0, 1)
  elsif repr != nil or written(d, "align") != nil
    inside
  elsif not any?((r) -> r.n > 0, rows)
    assoc(inside, :spare, max(0, shift_left(1, 8 * tag) - length(rows)))
  else
    tucked = tucked_in(rows)
    if tucked != nil and tucked.size <= inside.size
      tucked
    else
      inside
    end
  end
end

@doc """
tucked_in: an enum held in the spare values of one of its variants, nil when it needs a tag of its own.
"""
def tucked_in(rows)
  need = length(rows) - 1
  full = filter((r) -> r.n > 0, rows)
  host = find(
    full,
    fn(r)
      r.one != nil and
        r.one.spare >= need and
        (length(full) == 1 or r.one.at > 0 and fits_before?(r, full))
    end
  )
  if host != nil
    spared(
      flat(host.whole.size, host.whole.align),
      host.one.spare - need,
      host.one.at
    )
  end
end

def fits_before?(host, full)
  over = filter(
    (r) -> r.one.nil? or r.whole.size > host.one.at or r.whole.align > 8,
    full
  )
  length(over) <= 1 and (empty?(over) or first(over) == host)
end

def sized(t)
  room((_, _) -> nil, (_, e) -> to_int(e.s), "", t, {}, [])
end

test "a type takes the bytes its parts take, each at its own alignment"
  assert sized({n: "()", a: [{n: "u8", a: []}, {n: "u32", a: []}]}).size == 8
  assert sized({n: "()", a: []}).size == 0
  assert sized({n: "str", a: []}).size == 24
  assert sized(
    {n: "Vec", a: [{n: "u16", a: []}], size: {k: :num, s: "3"}}
  ).size == 6
  assert sized({n: "Vec", a: [{n: "u8", a: []}], slice: true}).size == 16
end

test "a plain struct lays its widest fields first, and one with a layout of C's keeps its order"
  field = (n) -> {name: n, type: {n:, a: []}, attrs: []}
  d = {
    k: :struct,
    name: "S",
    params: [],
    attrs: [],
    fields: map(field, %w[i32 u64 u8 u8])
  }
  measure = (t) -> room((_ns, _n) -> nil, (_ns, _e) -> 0, "", t, {}, [])
  assert record(measure, d).size == 16
  assert record(measure, assoc(d, :attrs, [{name: "repr", args: []}])).size ==
    24
end

test "an enum hides in the values its payload never holds"
  u64 = {
    k: :enum,
    name: "O",
    params: [],
    variants: [
      {name: "None", fields: []},
      {name: "Some", fields: [{name: "0", type: {n: "u64", a: []}}]}
    ]
  }
  text = assoc(
    u64,
    :variants,
    [
      {name: "None", fields: []},
      {name: "Some", fields: [{name: "0", type: {n: "str", a: []}}]}
    ]
  )
  assert choice(sized, u64).size == 16
  assert choice(sized, text).size == 24
end

test "a type nobody declared has no size"
  assert (sized({n: "Gone", a: []}) rescue :refused) == :refused
end
