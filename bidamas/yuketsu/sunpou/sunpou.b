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
  [at, own, open, under] = meant(ns, t, vars, path)
  room_of(look, count, at, own, open, under)
end

@doc """
meant: a written type with the variable it may be replaced by what the variable stands for, as the namespace it is read in, the type, the variables open there, and the types it lies in there: what a type is given is not inside that type.
"""
def meant(ns, t, vars, path)
  bound = get(vars, t.n)
  if bound.nil?
    [ns, t, vars, path]
  elsif bound[:vars] != nil
    meant(bound.ns, bound.t, bound.vars, hidden(path, bound.path))
  else
    ["", bound, {}, hidden(path, [])]
  end
end

@doc """
hidden: `path` with each type opened since `outer` left without its name.

    hidden(%w[Option Tree], ["Tree"]) #=> [nil, "Tree"]
"""
def hidden(path, outer)
  append(map((_) -> nil, range(length(path) - length(outer))), outer)
end

@doc """
opened: what each type variable of a declaration stands for where `t` names it.
"""
def opened(d, ns, t, vars, path)
  args = value_or(t[:a], [])
  reduce(
    (m, i) -> assoc(m, d.params[i], {ns:, t: args[i], vars:, path:}),
    {},
    range(min(length(d.params), length(args)))
  )
end

def room_of(look, count, ns, t, vars, path)
  if t.n == "()"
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
    inner = opened(d, ns, t, vars, path)
    declared((x) -> room(look, count, d.ns, x, inner, cons(full, path)), d)
  end
end

@doc """
shape: what a type is made of, as a text two types share when a value of one may be read as the other: the names and types of the fields in order, whether it is linear and whether it is copied. The type's own name and what is private are no part of it.

    shape(none_named, none_counted, "", {n: "()", a: [{n: "u8", a: []}]}, {}, []) #=> "()(u8())"
"""
def shape(look, count, ns, t, vars, path)
  [at, own, open, under] = meant(ns, t, vars, path)
  shape_of(look, count, at, own, open, under)
end

def declaration(look, ns, t)
  if get(SCALARS, t.n).nil? and get(HANDLES, t.n).nil?
    look(ns, get(NAMED, t.n) or t.n)
  end
end

def shape_of(look, count, ns, t, vars, path)
  found = declaration(look, ns, t)
  if found.nil? or get(HANDLES, found[0]) != nil
    size = if t[:size] != nil
      "[#{count(ns, t.size)}]"
    end
    kind = filter((k) -> get(t, k) == true, %i[bytes char raw slice])
    args = map(
      (x) -> shape(look, count, ns, x, vars, path),
      value_or(t[:a], [])
    )
    "#{t.n}#{size}#{join(map(to_s, kind), " ")}(#{join(args, ",")})"
  elsif member?(found[0], path)
    "up #{position(found[0], path)}"
  else
    d = found[1]
    inner = opened(d, ns, t, vars, path)
    of = (x) -> shape(look, count, d.ns, x, inner, cons(found[0], path))
    made_of(of, d)
  end
end

@doc """
WHOLE: the plan of a type whose value is not all plain numbers, so that it is kept whole beside its address.
"""
WHOLE = ["whole"]

ATOMIC = "std.sync.Atomic"

NOT_PLAIN = %w[u128 i128 f32 f16]

@doc """
plan: where each number and each text of a value lies from its first byte on, or `WHOLE`.

    plan(none_named, none_counted, "", {n: "()", a: [{n: "u8", a: []}, {n: "u32", a: []}]}, {}, []) #=> ["tuple", [[4, ["number", "u8"]], [0, ["number", "u32"]]]]
"""
def plan(look, count, ns, t, vars, path)
  [at, own, open, under] = meant(ns, t, vars, path)
  plan_of(look, count, at, own, open, under)
end

def plan_of(look, count, ns, t, vars, path)
  of = (x) -> plan(look, count, ns, x, vars, path)
  sized_as = (x) -> room(look, count, ns, x, vars, path)
  if t.n == "()"
    set_out(["tuple"], map(of, t.a), map(sized_as, t.a), true)
  elsif t[:size] != nil
    one = of(first(t.a))
    if one == WHOLE
      WHOLE
    else
      ["list", count(ns, t.size), sized_as(first(t.a)).size, one]
    end
  elsif get(SCALARS, t.n) != nil and not member?(t.n, NOT_PLAIN)
    ["number", t.n]
  elsif t.n == "str"
    ["text"]
  else
    found = if t[:slice] != true
      declaration(look, ns, t)
    end
    if found.nil? or get(HANDLES, found[0]) != nil or member?(found[0], path)
      WHOLE
    else
      d = found[1]
      inner = opened(d, ns, t, vars, path)
      fields = value_or(d[:fields], [])
      under = cons(found[0], path)
      each = (x) -> plan(look, count, d.ns, x, inner, under)
      if found[0] == ATOMIC or written(d, "interior_mut") != nil
        one = if length(fields) == 1
          each(first(fields).type)
        else
          WHOLE
        end
        if one[0] == "number"
          ["cell", one[1], found[0], first(fields).name]
        else
          WHOLE
        end
      elsif d.k == :type
        each(d.type)
      elsif d.k == :struct
        set_out(
          ["struct", found[0], map((f) -> f.name, fields)],
          map((f) -> each(f.type), fields),
          parts_of((x) -> room(look, count, d.ns, x, inner, under), fields),
          written(d, "repr").nil?
        )
      else
        WHOLE
      end
    end
  end
end

@doc """
seen: the plan of a value looked at where it lies and not taken out: a word on an atomic in it is done there.

    seen(["tuple", [[0, ["cell", "u64", "Seat", "at"]]]]) #=> ["tuple", [[0, ["place", "u64", "Seat", "at"]]]]
"""
def seen(p)
  if not list?(p) or p == []
    p
  elsif p[0] == "cell"
    cons("place", drop(1, p))
  elsif p[0] == "struct"
    [p[0], p[1], p[2], map(seen, p[3])]
  else
    map(seen, p)
  end
end

@doc """
set_out: the plan of parts laid one after the other, each with the byte it starts at; the widest first when Blood may choose.
"""
def set_out(kind, plans, rooms, free)
  if member?(WHOLE, plans)
    WHOLE
  else
    order = if free
      sort_stable_by((i) -> -rooms[i].align, range(length(rooms)))
    else
      range(length(rooms))
    end
    starts = nth(
      1,
      reduce(
        fn(acc, i)
          at = fitted(acc[0], rooms[i].align)
          [at + rooms[i].size, assoc(acc[1], i, at)]
        end,
        [0, {}],
        order
      )
    )
    append(kind, [map((i) -> [get(starts, i), plans[i]], range(length(plans)))])
  end
end

def none_named(_ns, _name)
  nil
end

def none_counted(_ns, _e)
  0
end

def made_of(of, d)
  fields = (fs) -> join(map((f) -> "#{f.name}:#{of(f.type)}", fs), ",")
  marks = join(
    append(
      map(
        (a) -> a.name,
        filter((a) -> a.name == "linear", value_or(d[:attrs], []))
      ),
      if copied?(d)
        ["Copy"]
      else
        []
      end
    ),
    " "
  )
  if d.k == :type
    of(d.type)
  elsif d.k == :struct
    "#{marks} {#{fields(d.fields)}}"
  elsif d.k == :enum
    "#{marks} |#{join(map((v) -> "#{v.name}{#{fields(v.fields)}}", d.variants), "|")}"
  else
    missing("the shape of `#{d.name}`")
  end
end

def copied?(d)
  a = written(d, "derive")
  a != nil and any?((x) -> last(split(to_s(x[:n]), ".")) == "Copy", a.args)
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

test "a type given to itself is not inside itself, and one that holds itself is"
  option = {
    k: :enum,
    name: "Option",
    params: ["T"],
    attrs: [],
    ns: "",
    variants: [
      {name: "None", fields: []},
      {name: "Some", fields: [{name: "0", type: {n: "T", a: []}}]}
    ]
  }
  tree = {
    k: :struct,
    name: "Tree",
    params: [],
    attrs: [],
    ns: "",
    fields: [{name: "up", type: {n: "Option", a: [{n: "Tree", a: []}]}}]
  }
  named = {"Option" => option, "Tree" => tree}
  look = fn(_, n)
    if get(named, n) != nil
      [n, get(named, n)]
    end
  end
  maybe = (t) -> {n: "Option", a: [t]}
  size = (t) -> room(look, none_counted, "", t, {}, []).size
  assert size(maybe({n: "u64", a: []})) == 16
  assert size(maybe(maybe({n: "u64", a: []}))) >= 16
  assert size({n: "Tree", a: []}) == 8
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

test "two types with the same fields have one shape, and a name, a type or a mark changes it"
  field = (n, t) -> {name: n, type: {n: t, a: []}}
  type_of = (fields, attrs) -> {k: :struct, params: [], ns: "", attrs:, fields:}
  linear = {name: "linear", args: []}
  copy = {name: "derive", args: [{k: :id, n: "Copy"}]}
  types = {
    "A" => type_of([field("x", "u64"), field("y", "u8")], []),
    "B" => type_of([field("x", "u64"), field("y", "u8")], []),
    "C" => type_of([field("x", "u64"), field("z", "u8")], []),
    "D" => type_of([field("x", "u64"), field("y", "u16")], []),
    "E" => type_of([field("x", "u64"), field("y", "u8")], [linear]),
    "F" => type_of([field("x", "u64"), field("y", "u8")], [copy]),
    "G" => type_of([field("next", "G")], [])
  }
  look = fn(_ns, n)
    if get(types, n) != nil
      [n, get(types, n)]
    end
  end
  of = (n) -> shape(look, none_counted, "", {n:, a: []}, {}, [])
  assert of("A") == of("B")
  assert not any?((n) -> of(n) == of("A"), %w[C D E F G str u64])
  assert of("E") != of("F")
  assert contains?(of("G"), "up 0")
end

test "a value of plain numbers is laid at its bytes, and any other is kept whole"
  field = (n, t) -> {name: n, type: {n: t, a: []}, attrs: []}
  types = {
    "Head" => {
      k: :struct,
      params: [],
      ns: "",
      attrs: [],
      fields: [field("a", "u8"), field("b", "u64"), field("c", "bool")]
    },
    "Name" => {
      k: :struct,
      params: [],
      ns: "",
      attrs: [],
      fields: [field("a", "str")]
    }
  }
  look = fn(_ns, n)
    if get(types, n) != nil
      [n, get(types, n)]
    end
  end
  of = (t) -> plan(look, (_ns, e) -> to_int(e.s), "", t, {}, [])
  assert of({n: "Head", a: []}) ==
    [
      "struct",
      "Head",
      %w[a b c],
      [[8, %w[number u8]], [0, %w[number u64]], [9, %w[number bool]]]
    ]
  assert of({n: "Name", a: []}) == ["struct", "Name", ["a"], [[0, ["text"]]]]
  assert of({n: "Vec", a: [{n: "u8", a: []}]}) == WHOLE
  assert of({n: "Vec", a: [{n: "u16", a: []}], size: {k: :num, s: "3"}}) ==
    ["list", 3, 2, %w[number u16]]
  assert of({n: "()", a: []}) == ["tuple", []]
end

test "a type nobody declared has no size"
  assert (sized({n: "Gone", a: []}) rescue :refused) == :refused
end

test "a struct whose field has the name of a mark of a plan keeps the field's name"
  held = %w[cell i64 Atomic at]
  assert seen(["struct", "G", %w[cell n], [[0, held]]]) ==
    ["struct", "G", %w[cell n], [[0, %w[place i64 Atomic at]]]]
end
