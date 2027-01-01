@moduledoc """
hasei: Blood's derives run while a program is lowered. A deriver is a Blood function from a `std.meta.Schema` to a plan; blue builds the schema from the type it parsed, calls the deriver, and turns the plan's tree into ordinary functions. A quote is Blood source already, so it stays the tree it was read as.

    filled({k: :hole, i: 0}, [["x", "str"]]) #=> {k: :str, parts: ["x"]}
"""

use("moji", [:after_first])
use("retsu", %i[first flat_map last])
use("seikika", [:bits_float])
use("tsugiki/haba", %i[bits_of number_bits show_u64])
use("yuketsu/miyaku", %i[code_of_bytes field_of made])
use("yuketsu/sunpou")

use(
  "yuketsu/utsusu",
  %i[
    derived?
    holds_trait?
    kept_at
    raw_bytes
    resolve_type
    routine
    spelled
    tables
    ty
  ]
)

@doc """
filled: a quote's tree with each hole replaced by the value it names. A tree the deriver already built stays a number until the plan is read.
"""
def filled(x, vs)
  if list?(x)
    flat_map(x, (e) -> spliced(e, vs))
  elsif map?(x) and x[:k] == :hole
    node_of(vs[x.i])
  elsif map?(x) and x[:n] == "$" and x[:hole] != nil
    {n: "$type", a: [], id: vs[x.hole][0].p[0]}
  elsif map?(x)
    reduce((m, kv) -> assoc(m, kv[0], filled_part(kv, vs)), {}, map_entries(x))
  else
    x
  end
end

def filled_part(kv, vs)
  v = kv[1]
  if (kv[0] == :n or kv[0] == :name) and map?(v) and v[:k] == :hole
    vs[v.i][0]
  else
    filled(v, vs)
  end
end

def spliced(e, vs)
  if map?(e) and e[:k] == :spread and map?(e.e) and e.e[:k] == :hole
    v = vs[e.e.i]
    map((one) -> node_of([one, ""]), v[0])
  else
    [filled(e, vs)]
  end
end

@doc """
node_of: a value a hole names, as a node of the tree.
"""
def node_of(pair)
  v = pair[0]
  if string?(v)
    {k: :str, parts: [v]}
  elsif v == true or v == false
    {k: :bool, v:}
  elsif integer?(v)
    {
      k: :num,
      s: "#{numeral(v)}#{if pair[1] == "u64" or pair[1] == ""
  "u64"
else
  pair[1]
end}"
    }
  elsif v.nil?
    {k: :unit}
  else
    member(v)
  end
end

def numeral(n)
  if n < 0
    show_u64(n)
  else
    to_s(n)
  end
end

def member(v)
  if v.s == "std.meta.Expr"
    {k: :tree, id: v.p[0]}
  elsif v.s == "std.meta.Pat"
    {k: :tree_pat, id: v.p[0]}
  elsif v.s == "std.meta.Def"
    {k: :tree_def, id: v.p[0]}
  elsif v.s == "std.meta.CallArg"
    e = {k: :tree, id: field_of(v, "value").p[0]}
    if field_of(v, "convention").v == "Inout"
      {k: :mut, e:}
    else
      e
    end
  elsif v.s == "std.meta.FieldInit"
    {
      k: :label,
      name: field_of(v, "name"),
      e: {k: :tree, id: field_of(v, "value").p[0]}
    }
  elsif v.s == "std.meta.MatchArm"
    {
      pattern: {k: :tree_pat, id: field_of(v, "pat").p[0]},
      guard: if field_of(v, "has_guard")
        {k: :tree, id: field_of(v, "guard").p[0]}
      end,
      body: {k: :tree, id: field_of(v, "body").p[0]}
    }
  elsif v.s == "std.meta.Step" and v.v == "Let"
    {
      k: :let,
      pattern: {k: :id, n: field_of(v, "name")},
      type: {n: "$type", a: [], id: field_of(v, "ty").p[0]},
      value: {k: :tree, id: field_of(v, "value").p[0]},
      other: nil
    }
  elsif v.s == "std.meta.Step"
    {k: :tree, id: field_of(v, "expr").p[0]}
  else
    raise(:unabsorbed, "a quote with a value of `#{v.s}` in it")
  end
end

@doc """
grown: a tree with every number a deriver left in it replaced by the node it stands for.
"""
def grown(w, x)
  if list?(x)
    map((e) -> grown(w, e), x)
  elsif map?(x) and x[:k] == :tree
    expr_node(w, w.exprs[x.id])
  elsif map?(x) and x[:k] == :tree_pat
    pat_node(w, w.pats[x.id])
  elsif map?(x) and x[:k] == :tree_def
    def_node(w, x.id)
  elsif map?(x) and x[:n] == "$type"
    type_node(w, x.id)
  elsif map?(x)
    reduce((m, kv) -> assoc(m, kv[0], grown(w, kv[1])), {}, map_entries(x))
  else
    x
  end
end

def def_node(w, id)
  {k: :id, n: def_name(w, id)}
end

TOP = 9_223_372_036_854_775_807

@doc """
emitted_at: the place in a derive's own list of the item a number stands for, or nil when it is a definition the schema holds. Blood marks one by the top bit, which reads as a sign here.

    emitted_at(3) #=> nil
"""
def emitted_at(id)
  if id < 0
    id + TOP + 1
  end
end

def emitted_name(w, at)
  if at.nil? or at >= length(value_or(w[:items], []))
    raise(:unabsorbed, "a derive that names a type it makes")
  end
  placed(w.target, field_of(w.items[at], "name"))
end

@doc """
placed: the full name of what a derive writes beside `target`, from the short name its plan gives.

    placed("app.Point", "Point.Rows.new") #=> "app.Point.Rows.new"
"""
def placed(target, name)
  short = "#{last(split(target, "."))}."
  if starts_with?(name, short)
    "#{target}.#{after_first(name, ".")}"
  else
    "#{target}.#{last(split(name, "."))}"
  end
end

def def_name(w, id)
  if id < 0 or id >= length(w.defs)
    emitted_name(w, emitted_at(id))
  else
    field_of(w.defs[id], "path")
  end
end

BINARY = {
  "Add" => "+",
  "Sub" => "-",
  "Mul" => "*",
  "Div" => "/",
  "Rem" => "%",
  "BitAnd" => "&",
  "BitOr" => "|",
  "BitXor" => "^",
  "Shl" => "<<",
  "Shr" => ">>",
  "And" => "&&",
  "Or" => "||",
  "Eq" => "==",
  "Ne" => "!=",
  "Lt" => "<",
  "Le" => "<=",
  "Gt" => ">",
  "Ge" => ">="
}

UNARY = {"Neg" => "-", "Not" => "!", "BitNot" => "~"}

def expr_at(w, e)
  expr_node(w, w.exprs[e.p[0]])
end

def exprs_at(w, es)
  map((e) -> expr_at(w, e), es)
end

def type_at(w, t)
  type_node(w, t.p[0])
end

def types_at(w, ts)
  map((t) -> type_at(w, t), ts)
end

def pat_at(w, p)
  pat_node(w, w.pats[p.p[0]])
end

def members(w, vs)
  map((v) -> grown(w, member(v)), vs)
end

def braced(e)
  if e.k == :block
    e
  else
    {k: :block, body: [e]}
  end
end

def some_or_nil(o)
  if o.v == "Some"
    o.p[0]
  end
end

@doc """
expr_node: one of Blood's `ExprNode`s as the tree the parser would have read.
"""
def expr_node(w, node)
  g = (name) -> field_of(node, name)
  v = node.v
  if v == "Ast"
    grown(w, node.p[0])
  elsif v == "Lit"
    literal(g("lit"))
  elsif v == "Local"
    {k: :id, n: g("name")}
  elsif v == "Param"
    {k: :id, n: w.params[g("index")]}
  elsif v == "Def"
    def_node(w, g("target").p[0])
  elsif v == "Unary"
    {k: :un, op: get(UNARY, g("op").v), e: expr_at(w, g("operand"))}
  elsif v == "Binary"
    {
      k: :bin,
      op: get(BINARY, g("op").v),
      l: expr_at(w, g("lhs")),
      r: expr_at(w, g("rhs"))
    }
  elsif v == "Let"
    {
      k: :block,
      body: [
        {
          k: :let,
          pattern: {k: :id, n: g("name")},
          type: type_at(w, g("ty")),
          value: expr_at(w, g("value")),
          other: nil
        },
        expr_at(w, g("body"))
      ]
    }
  elsif v == "Assign"
    {k: :set, op: "=", l: expr_at(w, g("place")), r: expr_at(w, g("value"))}
  elsif v == "Block"
    {
      k: :block,
      body: append(
        exprs_at(w, g("stmts")),
        [
          if g("has_tail")
            expr_at(w, g("tail"))
          else
            {k: :unit}
          end
        ]
      )
    }
  elsif v == "If"
    {
      k: :if,
      c: expr_at(w, g("cond")),
      yes: braced(expr_at(w, g("then_branch"))),
      no: braced(expr_at(w, g("else_branch")))
    }
  elsif v == "Match"
    {k: :match, e: expr_at(w, g("scrutinee")), arms: members(w, g("arms"))}
  elsif v == "TailLoop"
    {
      k: :loop,
      states: map(
        fn(i)
          {
            name: field_of(i, "name"),
            type: type_at(w, field_of(i, "ty")),
            e: expr_at(w, field_of(i, "value"))
          }
        end,
        g("inits")
      ),
      body: braced(expr_at(w, g("body")))
    }
  elsif v == "Recur"
    {k: :continue, args: exprs_at(w, g("args"))}
  elsif v == "Break"
    {k: :break, e: expr_at(w, g("value"))}
  elsif v == "Return"
    {k: :return, e: expr_at(w, g("value"))}
  elsif v == "Region"
    expr_at(w, g("body"))
  elsif v == "Move"
    expr_at(w, g("value"))
  elsif v == "Call"
    base = def_node(w, g("callee").p[0])
    {
      k: :call,
      f: if g("has_member")
        {k: :field, o: base, n: g("member")}
      else
        base
      end,
      targs: types_at(w, g("type_args")),
      args: members(w, g("args"))
    }
  elsif v == "StructInit"
    {
      k: :make,
      of: def_node(w, g("ty").p[0]),
      targs: types_at(w, g("type_args")),
      fields: members(w, g("fields"))
    }
  elsif v == "StructUpdate"
    {
      k: :make,
      of: def_node(w, g("ty").p[0]),
      targs: types_at(w, g("type_args")),
      fields: append(
        members(w, g("fields")),
        [{k: :spread, e: expr_at(w, g("base"))}]
      )
    }
  elsif v == "EnumInit"
    of = {k: :field, o: def_node(w, g("ty").p[0]), n: g("variant")}
    if length(g("fields")) == 0
      of
    else
      {
        k: :make,
        of:,
        targs: types_at(w, g("type_args")),
        fields: members(w, g("fields"))
      }
    end
  elsif v == "Field"
    {k: :field, o: expr_at(w, g("base")), n: g("field")}
  elsif v == "Index"
    {k: :index, o: expr_at(w, g("base")), i: expr_at(w, g("index"))}
  elsif v == "ByteSlice"
    {
      k: :index,
      o: expr_at(w, g("base")),
      i: {
        k: :range,
        l: expr_at(w, g("start")),
        r: expr_at(w, g("end")),
        closed: false
      }
    }
  elsif v == "Tuple"
    {k: :tuple, xs: exprs_at(w, g("items"))}
  elsif v == "List"
    if g("clause").v == "Some"
      raise(:unabsorbed, "a derive with a comprehension")
    end
    {k: :list, xs: map((i) -> expr_at(w, field_of(i, "expr")), g("items"))}
  elsif v == "Fail"
    {k: :fail, e: expr_at(w, g("value"))}
  elsif v == "Propagate"
    {k: :ask, e: expr_at(w, g("value"))}
  elsif v == "Try"
    {k: :try, body: braced(expr_at(w, g("body"))), arms: members(w, g("arms"))}
  elsif v == "Is"
    {k: :is, l: expr_at(w, g("base")), r: pat_at(w, g("pattern"))}
  elsif v == "Assert"
    {k: :assert, e: expr_at(w, g("cond"))}
  elsif v == "Defer" or v == "Errdefer"
    {
      k: :block,
      body: [
        {k: :defer, always: v == "Defer", e: expr_at(w, g("action"))},
        expr_at(w, g("body"))
      ]
    }
  elsif v == "Quoted"
    if length(node.p) == 3
      grown(w, node.p[2])
    else
      expr_at(w, g("expr"))
    end
  elsif v == "QuoteRead"
    expr_at(w, g("slot"))
  elsif v == "Unit"
    {k: :unit}
  elsif v == "Bool"
    {k: :bool, v: g("value")}
  elsif v == "Str"
    {k: :str, parts: [g("value")]}
  elsif v == "Int" or v == "Uint"
    {k: :num, s: numeral(g("value"))}
  elsif v == "LitU64"
    {k: :num, s: "#{numeral(g("value"))}u64"}
  elsif v == "LitI64"
    signed(g("value"), "i64")
  elsif v == "For"
    for_node(w, g("each"))
  elsif v == "ProvideItems"
    {
      k: :provide,
      layers: map((i) -> provided_item(w, i), g("items")),
      body: braced(expr_at(w, g("body")))
    }
  else
    raise(:unabsorbed, "a derive with `ExprNode.#{v}`")
  end
end

def signed(n, t)
  if n < 0
    {k: :un, op: "-", e: {k: :num, s: "#{show_u64(-n)}#{t}"}}
  else
    {k: :num, s: "#{n}#{t}"}
  end
end

def provided_item(w, i)
  if i.v == "Wiring"
    grown(w, member(field_of(i, "item")))
  else
    {
      k: :set,
      op: "=",
      l: def_node(w, field_of(i, "service").p[0]),
      r: expr_at(w, field_of(i, "layer"))
    }
  end
end

def for_node(w, e)
  s = field_of(e, "source")
  other = some_or_nil(field_of(e, "else_body"))
  {
    k: :for,
    pattern: pat_at(w, field_of(e, "binder")),
    type: type_at(w, field_of(e, "ty")),
    edits: s.v == "Seq" and field_of(s, "access").v == "Inout",
    source: if s.v == "Seq"
      expr_at(w, field_of(s, "seq"))
    else
      {
        k: :range,
        l: expr_at(w, field_of(s, "start")),
        r: expr_at(w, field_of(s, "end")),
        closed: false
      }
    end,
    body: braced(expr_at(w, field_of(e, "body"))),
    other: if other != nil
      braced(expr_at(w, other))
    end
  }
end

def literal(l)
  v = l.v
  if v == "Unit"
    {k: :unit}
  elsif v == "Bool"
    {k: :bool, v: l.p[0]}
  elsif v == "Str"
    {k: :str, parts: [l.p[0]]}
  elsif member?(v, %w[U8 U16 U32 U64])
    {k: :num, s: "#{numeral(l.p[0])}#{downcase(v)}"}
  elsif member?(v, %w[I8 I16 I32 I64])
    signed(l.p[0], downcase(v))
  elsif v == "Int"
    {k: :num, s: numeral(field_of(l, "low"))}
  elsif member?(v, %w[Float F64])
    {k: :low, r: [bits_float(l.p[0]), nil]}
  else
    raise(:unabsorbed, "a derive with the literal `#{v}`")
  end
end

def pat_node(w, node)
  g = (name) -> field_of(node, name)
  v = node.v
  labels = fn()
    map(
      fn(f)
        {k: :label, name: field_of(f, "name"), e: pat_at(w, field_of(f, "pat"))}
      end,
      g("fields")
    )
  end
  if v == "Ast"
    grown(w, node.p[0])
  elsif v == "Wildcard"
    {k: :id, n: "_"}
  elsif v == "Bind"
    {k: :id, n: g("name")}
  elsif v == "Lit"
    literal(g("lit"))
  elsif v == "Bool"
    {k: :bool, v: g("value")}
  elsif v == "Str"
    {k: :str, parts: [g("value")]}
  elsif v == "U64"
    {k: :num, s: "#{numeral(g("value"))}u64"}
  elsif v == "I64"
    signed(g("value"), "i64")
  elsif v == "Bare"
    {k: :variant, n: g("name")}
  elsif v == "Const"
    {k: :field, o: def_node(w, g("ty").p[0]), n: g("name")}
  elsif v == "Variant"
    {
      k: :make,
      of: {k: :field, o: def_node(w, g("ty").p[0]), n: g("variant")},
      targs: [],
      fields: labels()
    }
  elsif v == "Struct"
    {k: :make, of: def_node(w, g("ty").p[0]), targs: [], fields: labels()}
  elsif v == "Tuple"
    {k: :tuple, xs: map((p) -> pat_at(w, p), g("items"))}
  elsif v == "Or"
    alts = map((p) -> pat_at(w, p), g("alts"))
    reduce((l, r) -> {k: :bin, op: "|", l:, r:}, first(alts), drop(1, alts))
  else
    raise(:unabsorbed, "a derive with `PatNode.#{v}`")
  end
end

def type_node(w, id)
  node = w.types[id]
  v = node.v
  if v == "Unit"
    {n: "()", a: []}
  elsif v == "Bool"
    {n: "bool", a: []}
  elsif v == "Scalar"
    {n: downcase(node.p[0].v), a: []}
  elsif v == "Str" or v == "Text"
    {n: "str", a: []}
  elsif v == "Named"
    {
      n: def_name(w, field_of(node, "def").p[0]),
      a: types_at(w, field_of(node, "args"))
    }
  elsif v == "Array"
    {
      n: "Vec",
      a: [type_at(w, field_of(node, "elem"))],
      size: {k: :num, s: to_s(field_of(node, "len"))}
    }
  elsif v == "Slice" or v == "Buf"
    {n: "Vec", a: [type_at(w, field_of(node, "elem"))]}
  elsif v == "Tuple"
    {n: "()", a: types_at(w, node.p[0])}
  elsif v == "View" or v == "Mut"
    type_at(w, node.p[0])
  elsif v == "Param"
    {n: w.tparams[node.p[0]], a: []}
  elsif v == "Emitted"
    {n: emitted_name(w, field_of(node, "item")), a: []}
  elsif v == "SelfType"
    {n: "Self", a: []}
  end
end

def struct_of(s, pairs)
  made(s, nil, 0, map(first, pairs), map(last, pairs))
end

def case_of(s, v, pairs)
  made(s, v, 0, map(first, pairs), map(last, pairs))
end

NONE = made("std.Option", "None", 0, [], [])

@doc """
some: true when f accepts an element, else nil (not false).
"""
def some(x)
  made("std.Option", "Some", 1, ["value"], [x])
end

def handle(kind, id)
  made("std.meta.#{kind}", nil, 0, ["id"], [id])
end

def slot(table, key)
  t = cell_get(table)
  at = get(t.at, key)
  if at != nil
    [at, false]
  else
    n = length(t.rows)
    cell_put(table, {at: assoc(t.at, key, n), rows: append(t.rows, [nil])})
    [n, true]
  end
end

def fill_slot(table, i, row)
  t = cell_get(table)
  cell_put(
    table,
    assoc(t, :rows, append(take(i, t.rows), cons(row, drop(i + 1, t.rows))))
  )
end

SCALARS = %w[u8 u16 u32 u64 i8 i16 i32 i64 f16 f32 f64]
CONTAINERS = %w[Vec Map Set Box Option Result]

@doc """
type_id: a written type's number in the schema, with everything it names reached.
"""
def type_id(w, ns, open, t)
  key = "#{ns}|#{type_key(t)}"
  s = slot(
    w.types,
    if names_any?(open, t)
      "#{key}|#{join(open, ",")}"
    else
      key
    end
  )
  if s[1]
    fill_slot(w.types, s[0], type_row(w, ns, open, t))
  end
  s[0]
end

@doc """
names_any?: whether a written type names one of a declaration's own type parameters.

    [names_any?(["T"], {n: "Vec", a: [{n: "T", a: []}]}), names_any?([], {n: "T", a: []})] #=> [true, false]
"""
def names_any?(open, t)
  member?(t.n, open) or
    any?((x) -> names_any?(open, x), value_or(t[:a], [])) or
    t[:r] != nil and names_any?(open, t.r)
end

def type_key(t)
  inner = if t.a != nil and length(t.a) > 0
    "<#{join(map(type_key, t.a), ",")}>"
  else
    ""
  end
  back = if t.n == "fn"
    "->#{type_key(t.r)}"
  else
    ""
  end
  sized = if t[:size] != nil
    ";#{to_s(t.size)}"
  elsif map_has?(t, :size)
    "[]"
  else
    ""
  end
  "#{t.n}#{inner}#{back}#{sized}"
end

def map_has?(m, key)
  any?((kv) -> kv[0] == key, map_entries(m))
end

def type_row(w, ns, open, t)
  c = (v, pairs) -> case_of("std.meta.TyNode", v, pairs)
  each = (ts) -> map((x) -> handle("Ty", type_id(w, ns, open, x)), ts)
  at = find(range(length(open)), (i) -> open[i] == t.n)
  if at != nil
    c("Param", [["index", at]])
  elsif t.n == "()" and length(t.a) == 0
    c("Unit", [])
  elsif t.n == "()"
    c("Tuple", [["items", each(t.a)]])
  elsif t.n == "bool"
    c("Bool", [])
  elsif member?(t.n, SCALARS)
    c("Scalar", [["kind", case_of("std.meta.Scalar", upcase(t.n), [])]])
  elsif t.n == "str"
    c("Str", [])
  elsif t.n == "Self"
    c("SelfType", [])
  elsif t.n == "buf"
    c("Buf", [["elem", first(each(t.a))]])
  elsif map_has?(t, :size) and t.size.nil?
    c("Slice", [["elem", first(each(t.a))]])
  elsif map_has?(t, :size)
    c("Array", [["len", array_length(t.size)], ["elem", first(each(t.a))]])
  elsif t.n == "fn"
    c("Other", [])
  else
    full = if member?(t.n, CONTAINERS)
      "std.#{t.n}"
    else
      value_or(resolve_type(w.c, ns, t.n), t.n)
    end
    c("Named", [["def", handle("Def", def_id(w, full))], ["args", each(t.a)]])
  end
end

def value_or(x, other)
  if x.nil?
    other
  else
    x
  end
end

def array_length(e)
  if e.k == :num
    to_int(e.s)
  else
    0
  end
end

@doc """
def_id: a name's number in the schema: a type, a trait, or a function a deriver may write.
"""
def def_id(w, full)
  s = slot(w.defs, full)
  if s[1]
    d = subject(w.c, full)
    trait = get(tables(w.c, :traits), full)
    fill_slot(w.attrs, slot(w.attrs, full)[0], [])
    fill_slot(w.defs, s[0], def_row(w, full, d, trait))
    if d != nil
      fill_slot(w.attrs, s[0], attrs_of(w, d.ns, value_or(d[:attrs], [])))
    end
  end
  s[0]
end

@doc """
subject: what a derive may be written on: a type, or a service.
"""
def subject(c, full)
  value_or(get(tables(c, :types), full), get(tables(c, :services), full))
end

@doc """
service_shape: a service as a deriver reads it: its operations, each with its signature and its own attributes, and what is written on the service.
"""
def service_shape(w, d)
  ops = filter((m) -> m.k == :fn, d.members)
  case_of(
    "std.meta.DefShape",
    "Service",
    [
      ["ops", map((m) -> operation_row(w, d, m), ops)],
      ["mounts", []],
      ["attrs", marks(w, d.ns, value_or(d[:attrs], []))],
      ["doc", value_or(d[:doc], "")]
    ]
  )
end

def operation_row(w, d, m)
  struct_of(
    "std.meta.OpSig",
    [
      ["sig", signature(w, d, m)],
      ["suspends", false],
      ["attrs", marks(w, d.ns, value_or(m[:attrs], []))],
      ["doc", value_or(m[:doc], "")],
      ["symbol", NONE],
      ["variadic_from", NONE],
      ["ptr_params", []]
    ]
  )
end

@doc """
marks: the attributes written on a service or an operation, each by the definition that declares it. One that names no definition is the language's own, and no deriver reads it.
"""
def marks(w, ns, attrs)
  flat_map(
    attrs,
    fn(a)
      by = any_name(w.c, ns, a.name)
      if by.nil?
        []
      else
        [
          struct_of(
            "std.meta.Attr",
            [
              ["by", handle("Def", def_id(w, by))],
              ["args", given_args(w, ns, a)]
            ]
          )
        ]
      end
    end
  )
end

def def_row(w, full, d, trait)
  shape = if trait != nil
    case_of(
      "std.meta.DefShape",
      "Trait",
      [["fns", map((m) -> signature(w, trait, m), trait.members)]]
    )
  elsif d.nil? or full != w.target and member?(full, %w[std.Option std.Result])
    case_of("std.meta.DefShape", "Other", [])
  elsif d.k == :service
    service_shape(w, d)
  elsif d.k == :struct
    case_of(
      "std.meta.DefShape",
      "Struct",
      [
        ["linear", yuketsu::sunpou::written(d, "linear") != nil],
        ["fields", map((f) -> field_row(w, d, f), d.fields)]
      ]
    )
  elsif d.k == :enum
    case_of(
      "std.meta.DefShape",
      "Enum",
      [
        ["linear", yuketsu::sunpou::written(d, "linear") != nil],
        [
          "variants",
          map(
            fn(v)
              struct_of(
                "std.meta.Variant",
                [
                  ["name", v.name],
                  ["fields", map((f) -> field_row(w, d, f), v.fields)],
                  ["attrs", attrs_of(w, d.ns, value_or(v[:attrs], []))],
                  ["doc", value_or(v[:doc], "")],
                  ["positional", v[:positional] == true],
                  ["private", false]
                ]
              )
            end,
            d.variants
          )
        ]
      ]
    )
  elsif d.k == :type and d.holds != nil
    case_of(
      "std.meta.DefShape",
      "Refined",
      [["refined", refined_row(w, full, d)]]
    )
  else
    case_of("std.meta.DefShape", "Other", [])
  end
  params = if d != nil and d[:params] != nil
    d.params
  else
    []
  end
  struct_of(
    "std.meta.DefInfo",
    [
      ["name", last(split(full, "."))],
      ["has_origin", d != nil or trait != nil],
      ["shape", shape],
      ["path", full],
      ["generic_path", ""],
      [
        "type_args",
        if full == w.target
          map(
            (p) -> handle("Ty", type_id(w, d.ns, params, {n: p, a: []})),
            params
          )
        else
          []
        end
      ],
      [
        "doc",
        if d != nil
          value_or(d[:doc], "")
        else
          ""
        end
      ]
    ]
  )
end

def refined_row(w, full, d)
  struct_of(
    "std.meta.Refined",
    [
      ["base", handle("Ty", type_id(w, d.ns, [], d.type))],
      ["name", last(split(full, "."))],
      ["rule", spelled(d.holds)],
      ["holds", handle("Def", def_id(w, "#{full}.holds"))]
    ]
  )
end

def field_row(w, d, f)
  refined = if f.type.n != "fn" and length(f.type.a) == 0
    full = resolve_type(w.c, d.ns, f.type.n)
    r = if full != nil
      get(tables(w.c, :types), full)
    end
    if r != nil and r.k == :type and r.holds != nil
      some(refined_row(w, full, r))
    end
  end
  struct_of(
    "std.meta.Field",
    [
      ["name", f.name],
      ["ty", handle("Ty", type_id(w, d.ns, value_or(d[:params], []), f.type))],
      ["born", ""],
      ["attrs", attrs_of(w, d.ns, value_or(f[:attrs], []))],
      ["refined", value_or(refined, NONE)],
      ["default", default_row(f.default, f.type.n)],
      ["doc", value_or(f[:doc], "")],
      ["private", f[:private] == true],
      ["may_borrow", false]
    ]
  )
end

def digits_only(s)
  if starts_with?(s, "0x")
    replace(s, "_", "")
  else
    first(split(first(split(replace(s, "_", ""), "u")), "i"))
  end
end

def whole_text(e)
  if e.k == :num and not contains?(e.s, ".") and not contains?(e.s, "e")
    e.s
  end
end

def whole_literal(t, n)
  if member?(t, %w[u8 u16 u32 u64 i8 i16 i32 i64])
    case_of("std.meta.Literal", upcase(t), [["value", n]])
  else
    case_of(
      "std.meta.Literal",
      "Int",
      [
        [
          "high",
          if n < 0
            -1
          else
            0
          end
        ],
        ["low", n]
      ]
    )
  end
end

def fraction_of(e)
  if e.k == :num and whole_text(e).nil?
    to_float(first(split(replace(e.s, "_", ""), "f")))
  elsif e.k == :un and e.op == "-" and fraction_of(e.e) != nil
    -fraction_of(e.e)
  end
end

def default_row(e, t)
  if e.nil?
    case_of("std.meta.Default", "Required", [])
  elsif e.k == :char
    case_of(
      "std.meta.Default",
      "Literal",
      [["value", whole_literal(t, code_of_bytes(flat_map(e.bytes, raw_bytes)))]]
    )
  elsif whole_text(e) != nil
    case_of(
      "std.meta.Default",
      "Literal",
      [["value", whole_literal(t, number_bits(digits_only(e.s)))]]
    )
  elsif e.k == :un and e.op == "-" and whole_text(e.e) != nil
    case_of(
      "std.meta.Default",
      "Literal",
      [
        [
          "value",
          whole_literal(t, wrapping_sub(0, number_bits(digits_only(e.e.s))))
        ]
      ]
    )
  elsif fraction_of(e) != nil
    case_of(
      "std.meta.Default",
      "Literal",
      [
        [
          "value",
          case_of(
            "std.meta.Literal",
            "Float",
            [["bits", bits_of(fraction_of(e))]]
          )
        ]
      ]
    )
  elsif e.k == :bool
    case_of(
      "std.meta.Default",
      "Literal",
      [["value", case_of("std.meta.Literal", "Bool", [["value", e.v]])]]
    )
  elsif e.k == :str and length(filter(string?, e.parts)) == length(e.parts)
    case_of(
      "std.meta.Default",
      "Literal",
      [
        [
          "value",
          case_of("std.meta.Literal", "Str", [["value", join(e.parts, "")]])
        ]
      ]
    )
  else
    case_of("std.meta.Default", "Computed", [])
  end
end

def fault_ids(w, ns, checks)
  flat_map(
    filter((k) -> k.kind == "fails", checks),
    fn(k)
      map(
        fn(t)
          handle("Def", def_id(w, value_or(resolve_type(w.c, ns, t.n), t.n)))
        end,
        value_or(k[:types], [])
      )
    end
  )
end

def signature(w, trait, m)
  params = map(
    fn(p)
      struct_of(
        "std.meta.ParamSig",
        [
          ["name", p.name],
          ["ty", handle("Ty", type_id(w, trait.ns, [], p.type))],
          [
            "convention",
            case_of(
              "std.meta.Convention",
              if p.mode == "mut"
                "Inout"
              elsif p.mode == "move"
                "Move"
              else
                "Read"
              end,
              []
            )
          ],
          ["attrs", attrs_of(w, trait.ns, value_or(p[:attrs], []))],
          ["refined", NONE]
        ]
      )
    end,
    m.params
  )
  struct_of(
    "std.meta.FnSig",
    [
      ["name", m.name],
      ["params", params],
      ["return_type", handle("Ty", type_id(w, trait.ns, [], m.ret))],
      ["fails", fault_ids(w, trait.ns, value_or(m[:checks], []))],
      ["needs", []],
      ["export_name", NONE]
    ]
  )
end

@doc """
attr_owner: the trait whose settings a derive reads: its own, or the one its deriver names.
"""
def attr_owner(t, trait)
  at = if t != nil
    find(value_or(t[:attrs], []), (a) -> a.name == "deriver")
  end
  said = if at != nil
    find(at.args, (a) -> a.k == :label and a.name == "attr_owner")
  end
  if said.nil?
    trait
  else
    path_text(said.e)
  end
end

@doc """
attrs_of: the arguments a type, a field or a variant gives the trait being derived.
"""
def attrs_of(w, ns, attrs)
  flat_map(
    attrs,
    fn(a)
      if a.name == w.attrs_of or ends_with?(w.attrs_of, ".#{a.name}")
        given_args(w, ns, a)
      else
        []
      end
    end
  )
end

@doc """
settings: the names of the settings an attribute takes, in the order its deriver's own record lists them, so that a value given by its place is known by its name.
"""
def settings(c, ns, name)
  trait = kept_at(c, :traits, ns, name)
  t = if trait != nil
    get(tables(c, :traits), trait)
  end
  at = if t != nil
    find(value_or(t[:attrs], []), (a) -> a.name == "deriver")
  end
  said = if at != nil
    find(at.args, (a) -> a.k == :label and a.name == "attrs")
  end
  full = if said != nil
    resolve_type(c, t.ns, path_text(said.e))
  end
  if full.nil?
    []
  else
    map((f) -> f.name, get(tables(c, :types), full).fields)
  end
end

@doc """
named_args: an attribute's arguments with each value given by its place under the name of that place; a bare name stays a switch.

    named_args(%w[prefix], [{k: :str, parts: ["/v1"]}, {k: :id, n: "quiet"}]) #=> [{k: :label, name: "prefix", e: {k: :str, parts: ["/v1"]}}, {k: :id, n: "quiet"}]
"""
def named_args(names, args)
  map(
    fn(i)
      x = args[i]
      if x.k == :label or x.k == :id or i >= length(names)
        x
      else
        {k: :label, name: names[i], e: x}
      end
    end,
    range(length(args))
  )
end

def given_args(w, ns, a)
  map(
    fn(x)
      if x.k == :label
        struct_of(
          "std.meta.AttrArg",
          [["key", x.name], ["value", attr_value(w, ns, x.e)]]
        )
      else
        struct_of(
          "std.meta.AttrArg",
          [
            ["key", x.n],
            ["value", case_of("std.meta.AttrValue", "Bool", [["value", true]])]
          ]
        )
      end
    end,
    filter(
      (x) -> x.k == :label or x.k == :id,
      named_args(settings(w.c, ns, a.name), a.args)
    )
  )
end

def attr_value(w, ns, e)
  c = (v, name, x) -> case_of("std.meta.AttrValue", v, [[name, x]])
  if e.k == :bool
    c("Bool", "value", e.v)
  elsif e.k == :num
    c("Int", "value", to_int(replace(e.s, "_", "")))
  elsif e.k == :str and length(filter(string?, e.parts)) == length(e.parts)
    c("Str", "value", join(e.parts, ""))
  elsif e.k == :variant
    c("Variant", "name", e.n)
  else
    path = path_text(e)
    const = kept_at(w.c, :consts, ns, path)
    f = kept_at(w.c, :fns, ns, path)
    if const != nil
      c("Str", "value", (w.constant)(const))
    elsif f != nil
      c("Fn", "def", handle("Def", def_id(w, f)))
    else
      c("Variant", "name", last(split(path, ".")))
    end
  end
end

def path_text(e)
  if e.k == :id
    e.n
  elsif e.k == :field
    "#{path_text(e.o)}.#{e.n}"
  else
    raise(:unabsorbed, "an attribute whose value is worked out")
  end
end

@doc """
schema: what a deriver reads of one type: the type, the trait, every definition they reach, and which types already have the trait.
"""
def schema(c, target, trait, uses, constant)
  empty = () -> cell({at: {}, rows: []})
  w = {
    c:,
    target:,
    trait:,
    attrs_of: attr_owner(get(tables(c, :traits), trait), trait),
    constant:,
    types: empty(),
    defs: empty(),
    attrs: empty()
  }
  target_id = def_id(w, target)
  trait_id = def_id(w, trait)
  use_ids = map(
    fn(u)
      handle(
        "Def",
        def_id(
          w,
          value_or(any_name(c, get(tables(c, :traits), trait).ns, u), u)
        )
      )
    end,
    uses
  )
  ns = subject(c, target).ns
  have = filter(
    (i) -> has_it?(w, ns, trait, cell_get(w.types).rows[i]),
    range(length(cell_get(w.types).rows))
  )
  struct_of(
    "std.meta.Schema",
    [
      ["target", handle("Def", target_id)],
      ["trait_def", handle("Def", trait_id)],
      ["defs", cell_get(w.defs).rows],
      ["types", cell_get(w.types).rows],
      ["implemented", map((i) -> handle("Ty", i), have)],
      ["uses", use_ids],
      ["layouts", []],
      ["def_attrs", map((x) -> value_or(x, []), cell_get(w.attrs).rows)]
    ]
  )
end

def any_name(c, ns, name)
  find(
    map(
      (k) -> kept_at(c, k, ns, name),
      %i[types traits fns services layers consts]
    ),
    (x) -> x != nil
  )
end

HELD = {"std.Vec" => "Vec", "std.Map" => "Map", "std.Set" => "Set"}

@doc """
by_length?: whether a trait is written for arrays of a given length, so that an array of another length does not have it.
"""
def by_length?(c, trait)
  names = map(
    (m) -> ".#{m.name}",
    filter((m) -> m.k == :fn, get(tables(c, :traits), trait).members)
  )
  any?(
    fn(kv)
      starts_with?(kv[0], "array") and any?((n) -> ends_with?(kv[0], n), names)
    end,
    map_entries(tables(c, :fns))
  )
end

def has_it?(w, _ns, trait, row)
  if row.v == "Named"
    name = field_of(cell_get(w.defs).rows[field_of(row, "def").p[0]], "path")
    derived?(w.c, name, trait) or
      holds_trait?(w.c, ty(value_or(get(HELD, name), name), []), trait)
  elsif row.v == "Scalar"
    holds_trait?(w.c, ty(downcase(row.p[0].v), []), trait)
  elsif row.v == "Bool" or row.v == "Str"
    holds_trait?(w.c, ty(downcase(row.v), []), trait)
  elsif row.v == "Array"
    size = {k: :num, s: to_s(field_of(row, "len"))}
    holds_trait?(w.c, assoc(ty("Vec", []), :size, size), trait) or
      holds_trait?(w.c, ty("Vec", []), trait) and not by_length?(w.c, trait)
  elsif member?(row.v, %w[Slice Buf])
    holds_trait?(w.c, ty("Vec", []), trait)
  elsif row.v == "Tuple"
    holds_trait?(w.c, ty("()", row.p[0]), trait)
  elsif row.v == "Unit"
    holds_trait?(w.c, ty("()", []), trait)
  elsif row.v == "SelfType" or row.v == "Param"
    true
  else
    false
  end
end

@doc """
derive: the functions a derive writes for one type, each as the parser would have read it, by name.
"""
def derive(c, target, trait, run, constant)
  t = get(tables(c, :traits), trait)
  d = subject(c, target)
  at = find(t.attrs, (a) -> a.name == "deriver")
  f = kept_at(c, :fns, t.ns, path_text(first(at.args)))
  uses = find(at.args, (a) -> a.k == :label and a.name == "uses")
  sc = schema(
    c,
    target,
    trait,
    if uses.nil?
      []
    else
      map(path_text, uses.e.xs)
    end,
    constant
  )
  plan = run(f, [sc])
  if plan.s == "std.meta.DerivePlan"
    made_now = planned(c, d, target, t, sc, plan)
    append(made_now, left_as_is(made_now, d, target, t))
  else
    raise(:unabsorbed, "a derive refused: #{join(map(to_s, plan.p), ": ")}")
  end
end

@doc """
left_as_is: the functions the trait writes for every type and the derive did not write, as functions of this type.
"""
def left_as_is(made_now, d, target, t)
  names = map(first, made_now)
  map(
    fn(m)
      [
        "#{target}.#{m.name}",
        routine(m, t.ns, target, value_or(d[:params], []), m.body)
      ]
    end,
    filter(
      fn(m)
        m.k == :fn and
          m.body != nil and
          not member?("#{target}.#{m.name}", names)
      end,
      t.members
    )
  )
end

def planned(c, d, target, t, sc, plan)
  if plan.v == "Refuse"
    raise(
      :unabsorbed,
      "a derive refused: #{field_of(plan, "field")}: #{field_of(plan, "reason")}"
    )
  end
  w = {
    c:,
    exprs: field_of(plan, "exprs"),
    pats: field_of(plan, "pats"),
    types: field_of(plan, "types"),
    defs: field_of(sc, "defs"),
    tparams: value_or(d[:params], []),
    params: [],
    target:,
    items: if plan.v == "Items"
      field_of(plan, "items")
    end
  }
  if plan.v == "Emit"
    map((f) -> written(w, d, target, t, f), field_of(plan, "fns"))
  elsif plan.v == "Items"
    flat_map(
      field_of(plan, "items"),
      fn(i)
        if i.v == "Impl"
          of = trait_named(c, w, field_of(i, "trait_def"), t)
          map((f) -> written_impl(w, d, target, of, i, f), field_of(i, "fns"))
        elsif i.v == "Struct"
          [written_struct(w, d, target, t, i)]
        elsif i.v == "Fn"
          [written_fn(w, d, target, i)]
        elsif i.v == "Type"
          [written_enum(w, d, target, i)]
        elsif i.v == "Layer"
          [written_layer(w, d, target, i)]
        elsif i.v == "Const"
          [written_const(w, d, target, i)]
        else
          raise(:unabsorbed, "a derive that writes a #{i.v}")
        end
      end
    )
  else
    raise(:unabsorbed, "a derive on a function")
  end
end

WRAPS = [{name: "overflow", args: [{k: :id, n: "wrap"}]}]

def written(w, d, target, t, f)
  name = field_of(f, "name")
  m = find(t.members, (x) -> x.name == name)
  if m.nil?
    raise(:unabsorbed, "a derive of `#{name}`, which its trait does not have")
  end
  known = assoc(w, :params, map((p) -> p.name, m.params))
  body = expr_node(known, w.exprs[field_of(f, "body").p[0]])
  [
    "#{target}.#{name}",
    routine(
      if field_of(f, "overflow").v == "Wrap"
        assoc(m, :attrs, WRAPS)
      else
        m
      end,
      t.ns,
      target,
      value_or(d[:params], []),
      braced(body)
    )
  ]
end

@doc """
trait_named: the trait an implementation a derive writes is for; `own`, the trait the derive is of, when it names no other.
"""
def trait_named(c, w, def_of, own)
  value_or(get(tables(c, :traits), def_name(w, def_of.p[0])), own)
end

def written_impl(w, d, target, t, i, f)
  own = type_at(w, field_of(i, "self_type"))
  if own.n == target or own.n == "Self"
    written(w, d, target, t, f)
  else
    written(w, {params: []}, own.n, t, f)
  end
end

@doc """
written_struct: a struct a derive writes beside its type, with the derives the deriver forwards to it.
"""
def written_struct(w, d, target, t, i)
  name = field_of(i, "name")
  at = find(t.attrs, (a) -> a.name == "deriver")
  to = find(at.args, (a) -> a.k == :label and a.name == "forward_derives")
  heirs = if to.nil?
    []
  else
    map((x) -> join(x.parts, ""), to.e.xs)
  end
  leaf = "{T}.#{after_first(name, ".")}"
  [
    placed(target, name),
    {
      k: :struct,
      ns: d.ns,
      name: beside(target, name),
      params: [],
      fields: map((f) -> written_field(w, f), field_of(i, "fields")),
      attrs: if member?(leaf, heirs)
        forwarded(d.attrs, t)
      else
        []
      end
    }
  ]
end

def written_field(w, f)
  default = some_or_nil(field_of(f, "default"))
  {
    name: field_of(f, "name"),
    type: type_at(w, field_of(f, "ty")),
    default: if default != nil
      expr_at(w, default)
    end,
    attrs: [],
    private: field_of(f, "private")
  }
end

def forwarded(attrs, t)
  leaf = last(split(t.name, "."))
  map(
    fn(a)
      assoc(
        a,
        :args,
        filter(
          (x) -> not member?(last(split(path_text(x), ".")), [leaf, "Copy"]),
          a.args
        )
      )
    end,
    filter((a) -> a.name == "derive", attrs)
  )
end

@doc """
beside: the name an item a derive writes is declared by, where the type it stands beside is declared.

    beside("app.Point", "Point.Rows.Key") #=> "Point.Rows.Key"
"""
def beside(target, name)
  "#{last(split(target, "."))}.#{after_first(name, ".")}"
end

def written_enum(w, d, target, i)
  name = field_of(i, "name")
  [
    placed(target, name),
    {
      k: :enum,
      ns: d.ns,
      name: beside(target, name),
      params: [],
      variants: map(
        fn(v)
          {
            name: field_of(v, "name"),
            fields: map(
              fn(f)
                {
                  name: field_of(f, "name"),
                  type: type_at(w, field_of(f, "ty")),
                  default: nil,
                  attrs: []
                }
              end,
              field_of(v, "fields")
            ),
            attrs: [],
            positional: field_of(v, "positional")
          }
        end,
        field_of(i, "variants")
      ),
      attrs: []
    }
  ]
end

@doc """
written_layer: a layer a derive writes, for the service it names or the one the derive is of; each operation takes the parameters the service gives it.
"""
def written_layer(w, d, target, i)
  name = field_of(i, "name")
  of = some_or_nil(field_of(i, "target"))
  service = if of.nil?
    target
  else
    def_name(w, of.p[0])
  end
  ops = get(tables(w.c, :services), service).members
  [
    placed(target, name),
    {
      k: :layer,
      ns: d.ns,
      name: beside(target, name),
      params: written_params(w, field_of(i, "params")),
      services: [{n: service, a: []}],
      needs: types_at(w, field_of(i, "needs")),
      members: map(
        fn(f)
          m = find(ops, (x) -> x.name == field_of(f, "name"))
          if m.nil?
            raise(
              :unabsorbed,
              "a derive of `#{field_of(f, "name")}`, which its service does not have"
            )
          end
          known = assoc(w, :params, map((p) -> p.name, m.params))
          body = expr_node(known, w.exprs[field_of(f, "body").p[0]])
          assoc(assoc(m, :attrs, []), :body, braced(body))
        end,
        field_of(i, "ops")
      ),
      attrs: []
    }
  ]
end

def written_const(w, d, target, i)
  name = field_of(i, "name")
  [
    placed(target, name),
    {
      k: :const,
      ns: d.ns,
      name: beside(target, name),
      type: type_at(w, field_of(i, "ty")),
      value: expr_at(w, field_of(i, "value")),
      attrs: []
    }
  ]
end

MODES = {"Inout" => "mut", "Move" => "move"}

def written_params(w, sigs)
  map(
    fn(p)
      {
        name: field_of(p, "name"),
        type: type_at(w, field_of(p, "ty")),
        mode: get(MODES, field_of(p, "convention").v),
        default: nil
      }
    end,
    sigs
  )
end

def written_fn(w, d, target, i)
  params = written_params(w, field_of(i, "params"))
  known = assoc(w, :params, map((p) -> p.name, params))
  m = {
    k: :fn,
    name: field_of(i, "name"),
    tparams: [],
    params:,
    ret: type_at(w, field_of(i, "return_type")),
    checks: [{kind: "fails"}],
    body: nil
  }
  [
    placed(target, field_of(i, "name")),
    routine(
      m,
      d.ns,
      nil,
      [],
      braced(expr_node(known, w.exprs[field_of(i, "body").p[0]]))
    )
  ]
end

test "a hole takes the value it names"
  tree = {k: :field, o: {k: :hole, i: 0}, n: {k: :hole, i: 1}}
  out = filled(
    tree,
    [[made("std.meta.Expr", nil, 0, ["id"], [3]), ""], %w[at str]]
  )
  assert out == {k: :field, o: {k: :tree, id: 3}, n: "at"}
end

test "a run of values is spread into the list"
  tree = [{k: :spread, e: {k: :hole, i: 0}}]
  assert filled(tree, [[%w[a b], ""]]) ==
    [{k: :str, parts: ["a"]}, {k: :str, parts: ["b"]}]
  assert filled(tree, [[[], ""]]) == []
end

test "what a derive writes is filed under its type, a type inside it too"
  assert placed("app.Point", "Point.Rows.new") == "app.Point.Rows.new"
  assert placed("app.Point", "Point.decode") == "app.Point.decode"
  assert placed("app.Point", "decode") == "app.Point.decode"
end

test "a derive leaves a type what its trait writes for all, and not what it wrote itself"
  fun = fn(name, body)
    {k: :fn, name:, tparams: [], params: [], ret: nil, checks: [], body:}
  end
  t = {
    ns: "n",
    members: [
      fun("put", nil),
      fun("some", {k: :bool, v: false}),
      fun("own", {k: :bool, v: true})
    ]
  }
  left = left_as_is([["T.put", {}], ["T.own", {}]], {}, "T", t)
  assert map(first, left) == ["T.some"]
  assert left[0][1].body == {k: :bool, v: false}
  assert left_as_is([], {}, "T", {ns: "n", members: []}) == []
end

test "a type with a condition tells a deriver the condition as it was written"
  rule = {
    k: :bin,
    op: "<=",
    l: {k: :id, n: "self"},
    r: {k: :paren, e: {k: :num, s: "3"}}
  }
  type = {n: "u8", a: []}
  w = {
    types: cell({at: {"n|#{type_key(type)}" => 0}, rows: [0]}),
    defs: cell({at: {"n.Level.holds" => 4}, rows: []})
  }
  row = refined_row(w, "n.Level", {ns: "n", type:, holds: rule})
  assert map((f) -> field_of(row, f), %w[name rule]) == ["Level", "self <= (3)"]
  assert field_of(row, "holds").p == [4]
end

test "the top bit marks an item of the plan"
  assert emitted_at(3).nil?
  assert emitted_at(-TOP - 1) == 0
  w = {
    target: "app.Point",
    items: [struct_of("std.meta.Item", [%w[name Point.Rows]])]
  }
  assert emitted_name(w, 0) == "app.Point.Rows"
  out = emitted_name(w, 1) rescue :none
  assert out == :none
end

test "one letter in two declarations is the parameter of each, and a plain type is one type"
  w = {types: cell({at: {}, rows: []})}
  t = {n: "T", a: []}
  one = type_id(w, "app", ["T"], t)
  two = type_id(w, "app", %w[U T], t)
  assert map((i) -> cell_get(w.types).rows[i].p, [one, two]) == [[0], [1]]
  assert type_id(w, "app", ["T"], {n: "u8", a: []}) ==
    type_id(w, "app", [], {n: "u8", a: []})
end

test "an array a derive names keeps its length"
  w = {
    types: [
      case_of("std.meta.TyNode", "Str", []),
      case_of(
        "std.meta.TyNode",
        "Array",
        [["len", 4], ["elem", handle("Ty", 0)]]
      )
    ]
  }
  assert type_node(w, 1) ==
    {n: "Vec", a: [{n: "str", a: []}], size: {k: :num, s: "4"}}
end
