@moduledoc """
hira: a Blood quote opened flat: the calls on a builder that write each part of a template as a node of its own, so a program that reads the tree a deriver wrote finds the nodes Blood writes.

    shape(flat(over([]), {k: :bool, v: true})) #=> ["Bool", true]

`w` says the builder's name, how a hole is read, and how a part with no flat form is kept whole.
"""

use("retsu", %i[first last])

BINARY = {
  "+" => "Add",
  "-" => "Sub",
  "*" => "Mul",
  "/" => "Div",
  "%" => "Rem",
  "&" => "BitAnd",
  "|" => "BitOr",
  "^" => "BitXor",
  "<<" => "Shl",
  ">>" => "Shr",
  "&&" => "And",
  "||" => "Or",
  "==" => "Eq",
  "!=" => "Ne",
  "<" => "Lt",
  "<=" => "Le",
  ">" => "Gt",
  ">=" => "Ge"
}

UNARY = {"-" => "Neg", "!" => "Not", "~" => "BitNot"}

ONE_VALUE = {break: "Break", return: "Return", move: "Move"}

COPIES = %w[clone copy]

COUNTED = %w[u64 u32 u16 u8]

@doc """
named: a dotted name as the tree the parser reads it to.

    named("a.b.c") #=> {k: :field, o: {k: :field, o: {k: :id, n: "a"}, n: "b"}, n: "c"}
"""
def named(path)
  parts = split(path, ".")
  reduce(
    (o, n) -> {k: :field, o:, n:},
    {k: :id, n: first(parts)},
    drop(1, parts)
  )
end

def value_of(path, pairs)
  if pairs == []
    named(path)
  else
    {
      k: :make,
      of: named(path),
      targs: [],
      fields: map((p) -> {k: :label, name: p[0], e: p[1]}, pairs)
    }
  end
end

def asked(w, name, args)
  {
    k: :call,
    f: {k: :id, n: "std.meta.#{name}"},
    targs: [],
    args: cons({k: :mut, e: {k: :id, n: w.b}}, args)
  }
end

def node(w, v, pairs)
  asked(w, "push_expr", [value_of("std.meta.ExprNode.#{v}", pairs)])
end

def text(s)
  {k: :str, parts: [s]}
end

def truth(v)
  {k: :bool, v:}
end

def listed(xs)
  {k: :list, xs:}
end

def hole?(e)
  map?(e) and e[:k] == :hole
end

def hole_type(w, e)
  f = w.type
  f(e.i)
end

def read_hole(w, e)
  f = w.read
  f(e.i)
end

@doc """
flat: the Blood expression that writes a template's parts into the builder and answers the last one's number.
"""
def flat(w, e)
  n = opened(w, e)
  if n.nil?
    f = w.kept
    f(e)
  else
    n
  end
end

@doc """
all_or_nil: a list, or nil when any of it is nil.

    [all_or_nil([1, 2]), all_or_nil([1, nil])] #=> [[1, 2], nil]
"""
def all_or_nil(xs)
  if not any?((x) -> x.nil?, xs)
    xs
  end
end

def opened(w, e)
  k = e.k
  if k == :hole
    spliced(w, e)
  elsif k == :paren
    flat(w, e.e)
  elsif k == :num
    number(w, e.s)
  elsif k == :str
    if every?(string?, e.parts)
      node(w, "Str", [["value", e]])
    end
  elsif k == :bool
    node(w, "Bool", [["value", e]])
  elsif k == :unit
    asked(w, "unit", [])
  elsif k == :id
    slot = get(w.slots, e.n)
    if slot != nil
      asked(w, "quote_read", [{k: :id, n: slot}])
    elsif member?(e.n, w.names)
      node(w, "Local", [["name", text(e.n)]])
    end
  elsif k == :bin and get(BINARY, e.op) != nil
    node(
      w,
      "Binary",
      [
        ["op", named("std.meta.BinOp.#{get(BINARY, e.op)}")],
        ["lhs", flat(w, e.l)],
        ["rhs", flat(w, e.r)]
      ]
    )
  elsif k == :un and get(UNARY, e.op) != nil
    node(
      w,
      "Unary",
      [
        ["op", named("std.meta.UnOp.#{get(UNARY, e.op)}")],
        ["operand", flat(w, e.e)]
      ]
    )
  elsif k == :field
    member_read(w, e)
  elsif k == :index and e.i.k != :range
    node(w, "Index", [["base", flat(w, e.o)], ["index", flat(w, e.i)]])
  elsif k == :ask
    node(w, "Propagate", [["value", flat(w, e.e)]])
  elsif k == :fail
    node(w, "Fail", [["value", flat(w, e.e)]])
  elsif get(ONE_VALUE, k) != nil
    node(w, get(ONE_VALUE, k), [["value", flat_or_unit(w, e.e)]])
  elsif k == :if
    asked(w, "if_expr", [flat(w, e.c), flat(w, e.yes), flat_or_unit(w, e.no)])
  elsif k == :set
    stored(w, e)
  elsif k == :try
    tried(w, e)
  elsif k == :tuple
    node(w, "Tuple", [["items", statements(w, e.xs)]])
  elsif k == :continue
    node(w, "Recur", [["args", statements(w, e.args)]])
  elsif k == :is
    p = pattern(w, e.r)
    if p != nil
      node(w, "Is", [["base", flat(w, e.l)], ["pattern", p]])
    end
  elsif k == :call
    called(w, e)
  elsif k == :make
    written(w, e)
  elsif k == :match
    arms = arms_of(w, e.arms)
    if arms != nil
      asked(w, "match_expr", [flat(w, e.e), listed(arms)])
    end
  elsif k == :block
    block(w, e.body)
  end
end

def flat_or_unit(w, e)
  if e.nil?
    asked(w, "unit", [])
  else
    flat(w, e)
  end
end

def stored(w, e)
  op = without_equals(e.op)
  value = if e.op == "="
    flat(w, e.r)
  elsif get(BINARY, op) != nil
    opened(w, {k: :bin, op:, l: e.l, r: e.r})
  end
  if value != nil
    node(w, "Assign", [["place", flat(w, e.l)], ["value", value]])
  end
end

@doc """
without_equals: an operator of a store without the `=` that ends it.

    without_equals("<<=") #=> "<<"
"""
def without_equals(op)
  join(butlast(chars(op)), "")
end

def tried(w, e)
  own = filter((a) -> not again?(a), e.arms)
  arms = arms_of(w, own)
  if arms != nil
    node(
      w,
      "Try",
      [
        ["body", flat(w, e.body)],
        ["arms", listed(arms)],
        ["pass_on", truth(length(own) < length(e.arms))]
      ]
    )
  end
end

@doc """
again?: whether an arm passes on what the others leave.

    [again?({body: {k: :again}}), again?({k: :spread, e: {k: :hole, i: 0}})] #=> [true, false]
"""
def again?(a)
  a[:body] != nil and a.body.k == :again
end

def spliced(w, e)
  t = hole_type(w, e)
  v = read_hole(w, e)
  if t == "std.meta.Expr"
    v
  elsif t == "std.meta.Def"
    node(w, "Def", [["target", v]])
  elsif t == "str"
    node(w, "Str", [["value", v]])
  elsif t == "bool"
    node(w, "Bool", [["value", v]])
  elsif member?(t, COUNTED)
    node(w, "Uint", [["value", v]])
  end
end

def number(w, s)
  if ends_with?(s, "u64")
    node(w, "LitU64", [["value", {k: :num, s:}]])
  elsif every?((c) -> member?(c, chars("0123456789_")), chars(s))
    node(w, "Uint", [["value", {k: :num, s: "#{s}u64"}]])
  end
end

def name_text(w, n)
  if string?(n)
    text(n)
  elsif hole?(n) and hole_type(w, n) == "str"
    read_hole(w, n)
  end
end

@doc """
path: the dotted name a chain of plain fields spells, or nil when a hole or a call stands in it.

    [path({k: :field, o: {k: :id, n: "a"}, n: "b"}), path({k: :hole, i: 0})] #=> ["a.b", nil]
"""
def path(e)
  if e.k == :id
    e.n
  elsif e.k == :field and string?(e.n)
    o = path(e.o)
    if o != nil
      "#{o}.#{e.n}"
    end
  end
end

def local?(w, e)
  n = path(e)
  n != nil and
    member?(
      first(split(n, ".")),
      append(w.names, map(first, map_entries(w.slots)))
    )
end

@doc """
owner: the value that names the definition a template's head stands for, or nil.
"""
def owner(w, e)
  if hole?(e)
    if hole_type(w, e) == "std.meta.Def"
      read_hole(w, e)
    end
  elsif path(e) != nil and not local?(w, e)
    f = w.known
    f(path(e))
  end
end

def member_read(w, e)
  name = name_text(w, e.n)
  of = owner(w, e.o)
  if name != nil and of != nil
    asked(w, "enum_unit", [of, name])
  elsif name != nil and owner(w, e).nil?
    asked(w, "field_expr", [flat(w, e.o), name])
  end
end

def types_of(targs)
  all_or_nil(
    map(
      fn(t)
        if t.n == "$"
          {k: :hole, i: t.hole}
        end
      end,
      targs
    )
  )
end

def called(w, e)
  f = e.f
  ts = types_of(e.targs)
  if f.k == :field and
      member?(f.n, COPIES) and
      e.args == [] and
      owner(w, f.o).nil?
    asked(w, "copy_expr", [flat(w, f.o)])
  elsif ts != nil
    whole = owner(w, f)
    of = if whole.nil? and f.k == :field
      owner(w, f.o)
    end
    name = if of != nil
      name_text(w, f.n)
    end
    if whole != nil or name != nil
      node(
        w,
        "Call",
        [
          [
            "callee",
            if whole != nil
              whole
            else
              of
            end
          ],
          ["type_args", listed(map((t) -> read_hole(w, t), ts))],
          ["has_member", truth(whole.nil?)],
          [
            "member",
            if whole != nil
              text("")
            else
              name
            end
          ],
          ["args", listed(map((a) -> argument(w, a), e.args))]
        ]
      )
    end
  end
end

def argument(w, a)
  if a.k == :spread
    {k: :spread, e: read_hole(w, a.e)}
  else
    how = if a.k == :mut
      "Inout"
    elsif a.k == :move
      "Move"
    else
      "Read"
    end
    value_of(
      "std.meta.CallArg",
      [
        ["convention", named("std.meta.Convention.#{how}")],
        [
          "value",
          flat(
            w,
            if how == "Read"
              a
            else
              a.e
            end
          )
        ]
      ]
    )
  end
end

def written(w, e)
  if e.of != nil and e.targs == [] and every?(filled?, e.fields)
    whole = owner(w, e.of)
    of = if whole.nil? and e.of.k == :field
      owner(w, e.of.o)
    end
    name = if of != nil
      name_text(w, e.of.n)
    end
    given = [
      ["type_args", listed([])],
      ["fields", listed(map((f) -> first_value(w, f), e.fields))]
    ]
    if whole != nil
      node(w, "StructInit", cons(["ty", whole], given))
    elsif name != nil
      node(w, "EnumInit", append([["ty", of], ["variant", name]], given))
    end
  end
end

def filled?(f)
  f.k == :label or f.k == :spread and hole?(f.e)
end

def first_value(w, f)
  if f.k == :spread
    {k: :spread, e: read_hole(w, f.e)}
  else
    value_of(
      "std.meta.FieldInit",
      [["name", text(f.name)], ["value", flat(w, f.e)]]
    )
  end
end

def arms_of(w, arms)
  all_or_nil(map((a) -> arm(w, a), arms))
end

def arm(w, a)
  if a[:k] == :spread
    {k: :spread, e: read_hole(w, a.e)}
  elsif a.guard.nil?
    p = pattern(w, a.pattern)
    if p != nil
      inner = assoc(w, :names, append(w.names, bound(a.pattern)))
      asked(w, "arm", [p, flat(inner, a.body)])
    end
  end
end

@doc """
bound: the names a pattern binds.

    bound({k: :tuple, xs: [{k: :id, n: "a"}, {k: :id, n: "_"}]}) #=> ["a"]
"""
def bound(p)
  if list?(p)
    reduce((all, x) -> append(all, bound(x)), [], p)
  elsif map?(p) and p[:k] == :id
    if p.n == "_"
      []
    else
      [p.n]
    end
  elsif map?(p) and p[:k] != :field
    reduce((all, kv) -> append(all, bound(kv[1])), [], map_entries(p))
  else
    []
  end
end

def pattern(w, p)
  k = p.k
  push = fn(v, pairs)
    asked(w, "push_pat", [value_of("std.meta.PatNode.#{v}", pairs)])
  end
  if k == :hole
    if hole_type(w, p) == "std.meta.Pat"
      read_hole(w, p)
    end
  elsif k == :id and p.n == "_"
    push("Wildcard", [])
  elsif k == :id
    push("Bind", [["name", text(p.n)]])
  elsif k == :bool
    push("Bool", [["value", p]])
  elsif k == :str and every?(string?, p.parts)
    push("Str", [["value", p]])
  elsif k == :field
    shaped(w, push, p, [])
  elsif k == :make and every?((f) -> f.k == :rest or f.k == :label, p.fields)
    parts = map(
      fn(f)
        q = pattern(w, f.e)
        if q != nil
          value_of("std.meta.PatField", [["name", text(f.name)], ["pat", q]])
        end
      end,
      filter((f) -> f.k == :label, p.fields)
    )
    if all_or_nil(parts) != nil
      shaped(w, push, p.of, parts)
    end
  end
end

def shaped(w, push, of, parts)
  whole = owner(w, of)
  if whole != nil
    push("Struct", [["ty", whole], ["fields", listed(parts)]])
  elsif of.k == :field
    ty = owner(w, of.o)
    name = name_text(w, of.n)
    if ty != nil and name != nil
      push(
        "Variant",
        [["ty", ty], ["variant", name], ["fields", listed(parts)]]
      )
    end
  end
end

def block(w, body)
  if body == []
    asked(w, "unit", [])
  elsif first(body).k == :let and length(body) > 1
    opening(w, first(body), drop(1, body))
  elsif last(body).k == :spread or last(body).k == :unit
    given = if last(body).k == :unit
      take(length(body) - 1, body)
    else
      body
    end
    asked(w, "block_stmts", [statements(w, given)])
  elsif length(body) == 1
    flat(w, first(body))
  else
    asked(
      w,
      "block_tail",
      [statements(w, take(length(body) - 1, body)), flat(w, last(body))]
    )
  end
end

def statements(w, xs)
  listed(
    map(
      fn(x)
        if x.k == :spread
          {k: :spread, e: read_hole(w, x.e)}
        else
          flat(w, x)
        end
      end,
      xs
    )
  )
end

def opening(w, l, rest)
  if l.pattern.k == :id and l.type != nil and l.type.n == "$" and l.other.nil?
    slot = "q_#{length(map_entries(w.slots))}_#{l.pattern.n}"
    inner = assoc(w, :slots, assoc(w.slots, l.pattern.n, slot))
    {
      k: :block,
      body: [
        {
          k: :let,
          pattern: {k: :id, n: slot},
          type: nil,
          value: asked(w, "unit", []),
          other: nil
        },
        asked(
          w,
          "quote_let",
          [
            {k: :id, n: slot},
            read_hole(w, {k: :hole, i: l.type.hole}),
            flat(w, l.value),
            block(inner, rest)
          ]
        )
      ]
    }
  end
end

def over(types)
  {
    b: "b",
    names: [],
    slots: {},
    type: (i) -> types[i],
    read: (i) -> {k: :id, n: "h#{i}"},
    known: fn(p)
      if starts_with?(p, "lib.") and length(split(p, ".")) == 2
        {k: :id, n: "def:#{p}"}
      end
    end,
    kept: (_) -> {k: :id, n: "kept"}
  }
end

@doc """
shape: the nodes a flat form writes, without the builder they share: a call by its name, a node by its variant, a hole by its number.

    shape({k: :call, f: {k: :id, n: "std.meta.unit"}, args: [{k: :mut, e: {k: :id, n: "b"}}]}) #=> ["unit"]
"""
def shape(e)
  if list?(e)
    map(shape, e)
  elsif e.k == :call and e.f.n == "std.meta.push_expr"
    shape(e.args[1])
  elsif e.k == :call
    cons(last(split(e.f.n, ".")), shape(drop(1, e.args)))
  elsif e.k == :make
    cons(e.of.n, map((f) -> shape(f.e), e.fields))
  elsif e.k == :field
    e.n
  elsif e.k == :id
    e.n
  elsif e.k == :list
    shape(e.xs)
  elsif e.k == :spread
    [:all, shape(e.e)]
  elsif e.k == :str
    join(e.parts, "")
  elsif e.k == :num
    e.s
  elsif e.k == :bool
    e.v
  elsif e.k == :block
    map(shape, e.body)
  elsif e.k == :let
    [:let, e.pattern.n, shape(e.value)]
  end
end

def hole(i)
  {k: :hole, i:}
end

def call_of(f, args)
  {k: :call, f:, targs: [], args:}
end

test "a call is one node: of a definition, of a member of one, or a copy of a value"
  w = over(%w[std.meta.Def std.meta.Expr str std.meta.Ty])
  say = (e) -> shape(flat(w, e))
  assert say(
    call_of({k: :field, o: {k: :id, n: "lib"}, n: "put"}, [hole(1)])
  ) == ["Call", "def:lib.put", [], false, "", [%w[CallArg Read h1]]]
  member = {
    k: :call,
    f: {k: :field, o: hole(0), n: hole(2)},
    targs: [{n: "$", a: [], hole: 3}],
    args: [{k: :mut, e: hole(1)}, {k: :spread, e: hole(1)}]
  }
  assert say(member) ==
    ["Call", "h0", ["h3"], true, "h2", [%w[CallArg Inout h1], [:all, "h1"]]]
  assert say(call_of({k: :field, o: hole(1), n: "clone"}, [])) ==
    %w[copy_expr h1]
end

test "a value is built by its definition, or by a variant of one"
  w = over(%w[std.meta.Def std.meta.Expr str])
  say = (e) -> shape(flat(w, e))
  every = [{k: :spread, e: hole(1)}]
  assert say({k: :make, of: hole(0), targs: [], fields: every}) ==
    ["StructInit", "h0", [], [[:all, "h1"]]]
  some = {
    k: :make,
    of: {
      k: :field,
      o: {k: :field, o: {k: :id, n: "lib"}, n: "Option"},
      n: "Some"
    },
    targs: [],
    fields: [{k: :label, name: "value", e: hole(1)}]
  }
  assert say(some) ==
    ["EnumInit", "def:lib.Option", "Some", [], [%w[FieldInit value h1]]]
  assert say(assoc(some, :of, {k: :field, o: hole(0), n: "Some"})) ==
    ["EnumInit", "h0", "Some", [], [%w[FieldInit value h1]]]
  assert say({k: :field, o: hole(0), n: "None"}) == %w[enum_unit h0 None]
  assert say({k: :field, o: hole(1), n: hole(2)}) == %w[field_expr h1 h2]
end

test "arms, catches and stores keep their parts, and an arm that binds reads its name"
  w = over(%w[std.meta.Def std.meta.Expr std.meta.Pat])
  say = (e) -> shape(flat(w, e))
  arm = (pattern, body) -> {pattern:, guard: nil, body:}
  named_one = {
    k: :make,
    of: {k: :field, o: {k: :id, n: "lib"}, n: "Bad"},
    targs: [],
    fields: [{k: :label, name: "why", e: {k: :id, n: "x"}}, {k: :rest}]
  }
  arms = [
    arm({k: :field, o: hole(0), n: "A"}, hole(1)),
    arm(hole(2), {k: :num, s: "3"}),
    arm({k: :id, n: "x"}, {k: :id, n: "x"}),
    {k: :spread, e: hole(1)}
  ]
  assert say({k: :match, e: hole(1), arms:}) ==
    [
      "match_expr",
      "h1",
      [
        ["arm", ["push_pat", ["Variant", "h0", "A", []]], "h1"],
        ["arm", "h2", %w[Uint 3u64]],
        ["arm", ["push_pat", %w[Bind x]], %w[Local x]],
        [:all, "h1"]
      ]
    ]
  caught = {
    k: :try,
    body: {k: :block, body: [{k: :ask, e: hole(1)}]},
    arms: [
      arm(named_one, {k: :bool, v: true}),
      arm({k: :id, n: "_"}, {k: :again})
    ]
  }
  bad = [
    "Struct",
    "def:lib.Bad",
    [["PatField", "why", ["push_pat", %w[Bind x]]]]
  ]
  assert say(caught) ==
    [
      "Try",
      %w[Propagate h1],
      [["arm", ["push_pat", bad], ["Bool", true]]],
      true
    ]
  assert say({k: :set, op: "+=", l: hole(1), r: {k: :num, s: "1u64"}}) ==
    ["Assign", "h1", ["Binary", "Add", "h1", %w[LitU64 1u64]]]
  assert say({k: :if, c: hole(1), yes: {k: :block, body: []}, no: nil}) ==
    ["if_expr", "h1", ["unit"], ["unit"]]
end

test "a block keeps its statements, its tail and its names, and a part with no flat form stays whole"
  w = over(%w[std.meta.Expr std.meta.Ty f64])
  say = (e) -> shape(flat(w, e))
  assert say({k: :block, body: [{k: :spread, e: hole(0)}, hole(0)]}) ==
    ["block_tail", [[:all, "h0"]], "h0"]
  assert say({k: :block, body: [hole(0), {k: :unit}]}) ==
    ["block_stmts", ["h0"]]
  let_x = {
    k: :let,
    pattern: {k: :id, n: "x"},
    type: {n: "$", a: [], hole: 1},
    value: hole(0),
    other: nil
  }
  assert say({k: :block, body: [let_x, {k: :id, n: "x"}]}) ==
    [
      [:let, "q_0_x", ["unit"]],
      ["quote_let", "q_0_x", "h1", "h0", %w[quote_read q_0_x]]
    ]
  assert say({k: :un, op: "!", e: hole(2)}) == %w[Unary Not kept]
  assert say({k: :tuple, xs: [{k: :str, parts: ["a"]}, {k: :fill}]}) ==
    ["Tuple", [%w[Str a], "kept"]]
end
