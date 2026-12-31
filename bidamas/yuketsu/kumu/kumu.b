@moduledoc """
kumu: Blood tokens as a tree. Every node is a map whose `k` names its kind. Patterns are read as expressions, since Blood gives them one grammar.

    first(items("fn f() -> u64 { 1 }")).name #=> "f"
"""

use("kazu", [:min])
use("retsu", %i[first last])
use("tsugiki/kura", %i[alive kept_in_part])
use("yuketsu/yomu", [:tokens])

POWER = {
  "=" => 2,
  "+=" => 2,
  "-=" => 2,
  "*=" => 2,
  "/=" => 2,
  "%=" => 2,
  "&=" => 2,
  "|=" => 2,
  "^=" => 2,
  "<<=" => 2,
  ">>=" => 2,
  ".." => 6,
  "..=" => 6,
  "??" => 8,
  "||" => 10,
  "&&" => 12,
  "is" => 14,
  "==" => 16,
  "!=" => 16,
  "<" => 18,
  "<=" => 18,
  ">" => 18,
  ">=" => 18,
  "|" => 20,
  "^" => 22,
  "&" => 24,
  "<<" => 26,
  ">>" => 26,
  "+" => 28,
  "-" => 28,
  "*" => 30,
  "/" => 30,
  "%" => 30
}

ASSIGNS = %w[= += -= *= /= %= &= |= ^= <<= >>=]

BINDERS = %w[mut move view]

@doc """
items: the items of a Blood file, each with the namespace it stands in.

    items("") #=> []
"""
def items(text)
  p = reader(tokens(text))
  read_items(p, "", [])
end

@doc """
expression: one Blood expression, on its own.

    expression("1 + 2 * 3").r.k #=> :bin
"""
def expression(text)
  p = reader(tokens(text))
  e = expr(p, 0)
  if peek(p).t != :eof
    refuse(p, "the end")
  end
  e
end

def reader(toks)
  {toks:, n: length(toks), at: cell(0), head: cell(false)}
end

def ahead(p, k)
  p.toks[min(cell_get(p.at) + k, p.n - 1)]
end

def peek(p)
  p.toks[cell_get(p.at)]
end

def advance(p)
  t = peek(p)
  if t.t != :eof
    cell_put(p.at, cell_get(p.at) + 1)
  end
  t
end

def sees?(p, s)
  t = peek(p)
  t.s == s and (t.t == :op or t.t == :id)
end

def op?(t, s)
  t.t == :op and t.s == s
end

def eat(p, s)
  if sees?(p, s)
    advance(p)
    true
  else
    false
  end
end

def refuse(p, wanted)
  t = peek(p)
  near = join(map((k) -> ahead(p, k).s, range(5)), " ")
  raise(
    :blood_syntax,
    "token #{cell_get(p.at)}: wanted #{wanted}, found #{t.t} `#{near}`"
  )
end

def want(p, s)
  if not eat(p, s)
    refuse(p, "`#{s}`")
  end
end

def ident(p)
  if peek(p).t == :id
    advance(p).s
  else
    refuse(p, "a name")
  end
end

def dotted(p)
  more(p, ident(p))
end

def more(p, so_far)
  if op?(peek(p), ".") and ahead(p, 1).t == :id
    advance(p)
    more(p, "#{so_far}.#{ident(p)}")
  else
    so_far
  end
end

@doc """
until_close: what `one` reads, again and again, up to `close`, with a comma or nothing between.
"""
def until_close(p, close, one)
  held = cell_get(p.head)
  cell_put(p.head, false)
  out = gather(p, close, one, [])
  cell_put(p.head, held)
  reverse(out)
end

def gather(p, close, one, acc)
  if eat(p, close)
    acc
  elsif peek(p).t == :eof
    refuse(p, "`#{close}`")
  else
    x = one(p)
    if not eat(p, ",")
      eat(p, ";")
    end
    gather(p, close, one, cons(x, acc))
  end
end

def with_head(p, on, f)
  held = cell_get(p.head)
  cell_put(p.head, on)
  out = f()
  cell_put(p.head, held)
  out
end

def tried(p, f)
  back = cell_get(p.at)
  held = cell_get(p.head)
  begin
    f()
  rescue :blood_syntax
    cell_put(p.at, back)
    cell_put(p.head, held)
    nil
  end
end

def read_items(p, ns, acc)
  if peek(p).t == :eof
    reverse(acc)
  elsif sees?(p, "namespace") and ahead(p, 1).t == :id
    advance(p)
    name = dotted(p)
    eat(p, ";")
    read_items(p, name, acc)
  else
    it = item(p)
    read_items(p, ns, cons(assoc(it, :ns, ns), acc))
  end
end

def attributes(p, acc)
  if op?(peek(p), "@")
    advance(p)
    if eat(p, "#")
      advance(p)
      if peek(p).t == :id and not peek(p).gap
        advance(p)
      end
      attributes(p, acc)
    else
      name = dotted(p)
      args = if op?(peek(p), "(") and not peek(p).gap
        advance(p)
        until_close(p, ")", argument)
      else
        []
      end
      attributes(p, cons({name:, args:}, acc))
    end
  else
    reverse(acc)
  end
end

@doc """
modifiers: the words before a definition, passed over. `linear` says something of the type itself, so it is kept as an attribute.
"""
def modifiers(p, attrs)
  word = peek(p).s
  if member?(word, %w[pub priv linear shareable extern]) and
      peek(p).t == :id and
      ahead(p, 1).t == :id
    advance(p)
    modifiers(
      p,
      if word == "linear"
        append(attrs, [{name: word, args: []}])
      else
        attrs
      end
    )
  else
    attrs
  end
end

def item(p)
  doc = peek(p)[:doc]
  attrs = modifiers(p, attributes(p, []))
  word = peek(p).s
  it = if word == "fn"
    fn_item(p)
  elsif word == "struct"
    advance(p)
    name = dotted(p)
    params = type_params(p)
    want(p, "{")
    {k: :struct, name:, params:, fields: until_close(p, "}", field)}
  elsif word == "enum"
    advance(p)
    name = dotted(p)
    params = type_params(p)
    want(p, "{")
    {k: :enum, name:, params:, variants: until_close(p, "}", variant)}
  elsif word == "const"
    const_item(p)
  elsif word == "type"
    type_item(p)
  elsif word == "test" or word == "prop"
    test_item(p)
  elsif word == "trait"
    advance(p)
    name = dotted(p)
    params = type_params(p)
    want(p, "{")
    {k: :trait, name:, params:, members: until_close(p, "}", item)}
  elsif word == "impl"
    impl_item(p)
  elsif word == "service"
    service_item(p)
  elsif word == "layer"
    layer_item(p)
  elsif word == "bundle"
    advance(p)
    name = dotted(p)
    want(p, "=")
    {k: :bundle, name:, items: braces(p)}
  elsif word == "let"
    advance(p)
    name = ident(p)
    type = typed(p)
    want(p, "=")
    value = expr(p, 0)
    eat(p, ";")
    {k: :state, name:, type:, value:}
  elsif word == "defer"
    advance(p)
    {k: :defer, name: "defer", value: expr(p, 0)}
  elsif word == ".."
    advance(p)
    {k: :rest, name: ".."}
  elsif word == "Package" or word == "Workspace"
    advance(p)
    want(p, "{")
    {k: :manifest, name: word, fields: until_close(p, "}", initializer)}
  else
    refuse(p, "an item")
  end
  assoc(assoc(it, :attrs, attrs), :doc, doc)
end

def braces(p)
  want(p, "{")
  until_close(p, "}", read_type)
end

def fn_item(p)
  want(p, "fn")
  name = dotted(p)
  tparams = type_params(p)
  want(p, "(")
  params = until_close(p, ")", param)
  arrow = eat(p, "->")
  lent = arrow and sees?(p, "view")
  ret = if arrow
    read_type(p)
  else
    {n: "()", a: []}
  end
  checks = filter((k) -> k.kind != "needs", clauses(p, []))
  body = if eat(p, "=")
    e = if op?(peek(p), "@")
      derived_body(first(attributes(p, [])))
    else
      expr(p, 0)
    end
    eat(p, ";")
    e
  elsif eat(p, ";")
    nil
  elsif op?(peek(p), "{")
    block(p)
  end
  {k: :fn, name:, tparams:, params:, ret:, lent:, checks:, body:}
end

def derived_body(a)
  if a.name == "intrinsic"
    {k: :intrinsic, name: join(first(a.args).parts, "")}
  else
    {k: :unabsorbed, what: "a body derived by `@#{a.name}`"}
  end
end

def clauses(p, acc)
  if peek(p).t != :id
    reverse(acc)
  elsif sees?(p, "needs") or sees?(p, "fails") or sees?(p, "from")
    from = peek(p).s == "from"
    kind = peek(p).s
    advance(p)
    named = if op?(peek(p), "{")
      braces(p)
    else
      t = read_type(p)
      if from
        names_after(p)
      end
      [t]
    end
    clauses(
      p,
      if from
        acc
      else
        cons({kind:, types: named}, acc)
      end
    )
  elsif eat(p, "where")
    bounds(p)
    clauses(p, acc)
  elsif sees?(p, "requires") or sees?(p, "ensures")
    kind = advance(p).s
    e = if op?(peek(p), "{") and closure_ahead?(p)
      advance(p)
      closure_body(p)
    else
      with_head(p, true, () -> expr(p, 0))
    end
    clauses(p, cons({kind:, e:}, acc))
  else
    reverse(acc)
  end
end

def names_after(p)
  if op?(peek(p), ",") and ahead(p, 1).t == :id
    advance(p)
    dotted(p)
    names_after(p)
  end
end

def bounds(p)
  if peek(p).t == :id and op?(ahead(p, 1), ":")
    type_param(p)
    eat(p, ",")
    bounds(p)
  end
end

def type_params(p)
  if eat(p, "<")
    until_close(p, ">", type_param)
  else
    []
  end
end

def type_param(p)
  name = ident(p)
  if eat(p, ":")
    bound_list(p)
  end
  name
end

def bound_list(p)
  eat(p, "?")
  read_type(p)
  if eat(p, "+") or op?(peek(p), "?")
    bound_list(p)
  end
end

def param(p)
  eat(p, "...")
  if eat(p, "..")
    eat(p, ".")
  end
  attrs = attributes(p, [])
  mode = binder(p)
  name = ident(p)
  want(p, ":")
  type = read_type(p)
  default = defaulted(p)
  {name:, type:, mode:, default:, attrs:}
end

def binder(p)
  if member?(peek(p).s, BINDERS) and ahead(p, 1).t == :id and peek(p).t == :id
    advance(p).s
  end
end

def defaulted(p)
  if eat(p, "=")
    with_head(p, false, () -> expr(p, 0))
  end
end

def typed(p)
  if eat(p, ":")
    read_type(p)
  end
end

def field(p)
  doc = peek(p)[:doc]
  attrs = attributes(p, [])
  private = sees?(p, "priv") and ahead(p, 1).t == :id
  modifiers(p, [])
  if eat(p, "..")
    {name: "..", type: read_type(p), default: nil}
  else
    name = ident(p)
    want(p, ":")
    type = read_type(p)
    {name:, type:, default: defaulted(p), attrs:, doc:, private:}
  end
end

def variant(p)
  doc = peek(p)[:doc]
  attrs = attributes(p, [])
  modifiers(p, [])
  name = ident(p)
  positional = op?(peek(p), "(")
  fields = if eat(p, "{")
    until_close(p, "}", field)
  elsif eat(p, "(")
    ts = until_close(p, ")", read_type)
    map((i) -> {name: to_s(i), type: ts[i], default: nil}, range(length(ts)))
  else
    []
  end
  {name:, fields:, attrs:, doc:, positional:}
end

def const_item(p)
  want(p, "const")
  name = dotted(p)
  type = typed(p)
  want(p, "=")
  value = if op?(peek(p), "@")
    derived_body(first(attributes(p, [])))
  else
    expr(p, 0)
  end
  eat(p, ";")
  {k: :const, name:, type:, value:}
end

def type_item(p)
  want(p, "type")
  name = dotted(p)
  params = type_params(p)
  want(p, "=")
  type = read_type(p)
  holds = if eat(p, "where")
    expr(p, 0)
  end
  eat(p, ";")
  {k: :type, name:, params:, type:, holds:}
end

def test_item(p)
  kind = advance(p).s
  name = peek(p)
  if name.t != :str
    refuse(p, "the name of a test")
  end
  advance(p)
  params = if eat(p, "(")
    until_close(p, ")", param)
  else
    []
  end
  guard = if eat(p, "where")
    with_head(p, true, () -> expr(p, 0))
  end
  layers = if eat(p, "provide")
    provided(p)
  else
    []
  end
  title = join(map(plain_part, name.parts), "")
  {k: :test, name: title, kind:, params:, guard:, layers:, body: block(p)}
end

def plain_part(x)
  if string?(x)
    x
  else
    "$#{join(map((t) -> t.s, x), "")}"
  end
end

def impl_item(p)
  want(p, "impl")
  params = type_params(p)
  trait = read_type(p)
  want(p, "for")
  target = read_type(p)
  members = if eat(p, "{")
    until_close(p, "}", item)
  else
    eat(p, ";")
    []
  end
  {k: :impl, name: "impl", params:, trait:, target:, members:}
end

def service_item(p)
  want(p, "service")
  name = dotted(p)
  type_params(p)
  default = if eat(p, "default")
    read_type(p)
  end
  want(p, "{")
  {k: :service, name:, default:, members: until_close(p, "}", item)}
end

def layer_item(p)
  want(p, "layer")
  name = dotted(p)
  if eat(p, "=")
    {k: :bundle, name:, items: braces(p)}
  else
    params = if eat(p, "(")
      until_close(p, ")", param)
    else
      []
    end
    want(p, ":")
    services = comma_types(p, [read_type(p)])
    needs = retsu::flat_map(
      filter((k) -> k.kind == "needs", clauses(p, [])),
      (k) -> k.types
    )
    want(p, "{")
    {
      k: :layer,
      name:,
      params:,
      services:,
      needs:,
      members: until_close(p, "}", item)
    }
  end
end

def comma_types(p, acc)
  if eat(p, ",")
    comma_types(p, cons(read_type(p), acc))
  else
    reverse(acc)
  end
end

@doc """
read_type: one type, as its name `n` and its arguments `a`. A view of T is T, and slices, arrays and vectors are all `Vec`.
"""
def read_type(p)
  t = type_atom(p)
  if op?(peek(p), "->")
    advance(p)
    r = read_type(p)
    fails = arrow_clauses(p, false)
    {
      n: "fn",
      a: if t.n == "()"
        t.a
      else
        [t]
      end,
      r:,
      fails:
    }
  else
    t
  end
end

def arrow_clauses(p, seen)
  if (sees?(p, "from") or sees?(p, "fails") or sees?(p, "needs")) and
      op?(ahead(p, 1), "{")
    fails = seen or sees?(p, "fails")
    advance(p)
    braces(p)
    arrow_clauses(p, fails)
  elsif sees?(p, "fails") and ahead(p, 1).t == :id
    advance(p)
    read_type(p)
    arrow_clauses(p, true)
  else
    seen
  end
end

def type_atom(p)
  if eat(p, "[")
    held = cell_get(p.head)
    cell_put(p.head, false)
    t = read_type(p)
    size = if eat(p, ";")
      expr(p, 0)
    end
    want(p, "]")
    cell_put(p.head, held)
    {n: "Vec", a: [t], size:, slice: size.nil?}
  elsif eat(p, "(")
    {n: "()", a: until_close(p, ")", read_type)}
  elsif sees?(p, "|") or sees?(p, "||")
    ts = if advance(p).s == "|"
      until_close(p, "|", read_type)
    else
      []
    end
    r = if eat(p, "->")
      read_type(p)
    else
      {n: "()", a: []}
    end
    {n: "fn", a: ts, r:, fails: arrow_clauses(p, false)}
  elsif eat(p, "$")
    {n: "$", a: [], hole: hole(p)}
  elsif peek(p).t == :num
    {n: advance(p).s, a: []}
  elsif member?(peek(p).s, %w[view mut move dyn]) and
      peek(p).t == :id and
      (ahead(p, 1).t == :id or member?(ahead(p, 1).s, ["[", "(", "|"]))
    advance(p)
    type_atom(p)
  elsif sees?(p, "fn") and op?(ahead(p, 1), "(")
    advance(p)
    advance(p)
    ts = until_close(p, ")", read_type)
    r = if eat(p, "->")
      read_type(p)
    else
      {n: "()", a: []}
    end
    {n: "fn", a: ts, r:, fails: arrow_clauses(p, false)}
  else
    n = dotted(p)
    a = if op?(peek(p), "<")
      advance(p)
      until_close(p, ">", read_type)
    else
      []
    end
    tail = if op?(peek(p), ".") and ahead(p, 1).t == :id and length(a) > 0
      advance(p)
      ".#{dotted(p)}"
    else
      ""
    end
    {n: "#{n}#{tail}", a:}
  end
end

def block(p)
  want(p, "{")
  {k: :block, body: until_close(p, "}", statement)}
end

def statement(p)
  t = peek(p)
  n = ahead(p, 1)
  if t.t == :id and t.s == "let"
    let_statement(p)
  elsif t.t == :id and
      (t.s == "defer" or t.s == "errdefer") and
      not op?(n, "=") and
      not op?(n, ".")
    advance(p)
    {k: :defer, always: t.s == "defer", e: expr(p, 0)}
  elsif op?(t, "..") and op?(n, "$")
    advance(p)
    {k: :spread, e: expr(p, 0)}
  elsif op?(t, "..")
    advance(p)
    {k: :unit}
  else
    expr(p, 0)
  end
end

def let_statement(p)
  want(p, "let")
  asserted = sees?(p, "assert") and not member?(ahead(p, 1).s, %w[= :])
  if asserted
    advance(p)
  end
  binder(p)
  pattern = expr(p, 3)
  type = typed(p)
  want(p, "=")
  value = expr(p, 0)
  other = if sees?(p, "else")
    advance(p)
    block(p)
  elsif asserted
    {k: :trap, why: "let assert did not match"}
  end
  {k: :let, pattern:, type:, value:, other:}
end

def expr(p, floor)
  climb(p, unary(p), floor)
end

@doc """
operator_here: the binary operator at the reader, two `>` that touch read as one shift, with how many tokens it takes; nil when there is none.
"""
def operator_here(p)
  t = peek(p)
  if t.t == :op and t.s == ">" and not ahead(p, 1).gap and op?(ahead(p, 1), ">")
    [">>", 2]
  elsif t.t == :op and
      t.s == ">" and
      not ahead(p, 1).gap and
      op?(ahead(p, 1), ">=")
    [">>=", 2]
  elsif t.t == :op or t.t == :id and t.s == "is"
    if get(POWER, t.s).nil?
      nil
    else
      [t.s, 1]
    end
  end
end

def climb(p, left, floor)
  o = operator_here(p)
  if o.nil?
    left
  else
    pow = get(POWER, o[0])
    starts = peek(p).nl and (o[0] == "-" or o[0] == "..")
    if pow < floor or starts
      left
    else
      map((_) -> advance(p), range(o[1]))
      if member?(o[0], ASSIGNS)
        climb(p, {k: :set, op: o[0], l: left, r: expr(p, 2)}, floor)
      elsif (o[0] == ".." or o[0] == "..=") and range_ends?(p)
        climb(p, {k: :range, l: left, r: nil, closed: false}, floor)
      elsif o[0] == ".." or o[0] == "..="
        climb(
          p,
          {k: :range, l: left, r: expr(p, pow + 1), closed: o[0] == "..="},
          floor
        )
      elsif o[0] == "is"
        climb(p, {k: :is, l: left, r: expr(p, 20)}, floor)
      else
        climb(p, {k: :bin, op: o[0], l: left, r: expr(p, pow + 1)}, floor)
      end
    end
  end
end

def range_ends?(p)
  t = peek(p)
  t.t == :op and member?(t.s, ["]", ")", ",", "}", "{"])
end

def moves?(p)
  n = ahead(p, 1)
  n.t == :id or
    n.t == :str or
    op?(n, "(") or
    op?(n, "$") or
    n.gap and (op?(n, "[") or op?(n, ".") or op?(n, "{"))
end

def unary(p)
  t = peek(p)
  if t.t == :op and member?(t.s, %w[! - ~])
    advance(p)
    {k: :un, op: t.s, e: unary(p)}
  elsif t.t == :id and t.s == "move" and moves?(p)
    advance(p)
    unary(p)
  elsif t.t == :id and
      t.s == "mut" and
      (
        ahead(p, 1).t == :id or
        op?(ahead(p, 1), "$") or
        op?(ahead(p, 1), "[") and ahead(p, 1).gap
      )
    advance(p)
    {k: :mut, e: unary(p)}
  elsif t.t == :id and
      t.s == "view" and
      ahead(p, 1).t == :id and
      not ahead(p, 1).nl and
      not member?(ahead(p, 1).s, %w[is as in])
    advance(p)
    unary(p)
  else
    postfix(p, primary(p))
  end
end

@doc """
closure_ahead?: whether the brace at the reader opens a closure: names, then `=>`.
"""
def closure_ahead?(p)
  op?(ahead(p, 1), "=>") or
    closure_names?(p, 1) or
    op?(ahead(p, 1), "(") and closure_paren?(p, 2, 1)
end

def closure_names?(p, k)
  t = ahead(p, k)
  if op?(t, "=>")
    k > 1
  elsif op?(t, ":")
    closure_type?(p, k + 1, 0)
  elsif t.t == :id or op?(t, ",")
    if t.t == :id and t.nl and k > 1 and not op?(ahead(p, k - 1), ",")
      false
    else
      closure_names?(p, k + 1)
    end
  else
    false
  end
end

def closure_type?(p, k, depth)
  t = ahead(p, k)
  if t.t == :eof or
      k > 60 or
      op?(t, "{") or
      op?(t, "}") or
      op?(t, ";") and depth == 0 or
      op?(t, "=")
    false
  elsif op?(t, "=>")
    depth == 0
  elsif member?(t.s, ["(", "[", "<"]) and t.t == :op
    closure_type?(p, k + 1, depth + 1)
  elsif member?(t.s, [")", "]", ">"]) and t.t == :op
    closure_type?(p, k + 1, depth - 1)
  else
    closure_type?(p, k + 1, depth)
  end
end

def closure_paren?(p, k, depth)
  t = ahead(p, k)
  if t.t == :eof or k > 80
    false
  elsif depth == 0
    op?(t, "->") and closure_type?(p, k + 1, 0)
  elsif op?(t, "(")
    closure_paren?(p, k + 1, depth + 1)
  elsif op?(t, ")")
    closure_paren?(p, k + 1, depth - 1)
  else
    closure_paren?(p, k + 1, depth)
  end
end

def closure_param(p)
  mode = binder(p)
  name = ident(p)
  {name:, mode:, type: typed(p), default: nil}
end

@doc """
closure_body: a closure from just after its brace.
"""
def closure_body(p)
  params = if op?(peek(p), "(") and not peek(p).nl
    advance(p)
    ps = until_close(p, ")", closure_param)
    want(p, "->")
    read_type(p)
    want(p, "=>")
    ps
  else
    until_close(p, "=>", closure_param)
  end
  {
    k: :closure,
    params:,
    body: {k: :block, body: until_close(p, "}", statement)}
  }
end

def any_closure(p)
  if closure_ahead?(p)
    advance(p)
    closure_body(p)
  else
    {k: :closure, params: [], body: block(p)}
  end
end

def argument(p)
  if eat(p, "..")
    if op?(peek(p), ")") or op?(peek(p), ",")
      {k: :rest}
    else
      {k: :spread, e: expr(p, 0)}
    end
  elsif peek(p).t == :id and op?(ahead(p, 1), ":")
    name = ident(p)
    advance(p)
    {k: :label, name:, e: expr(p, 0)}
  else
    expr(p, 0)
  end
end

def initializer(p)
  if eat(p, "..")
    if op?(peek(p), "}") or op?(peek(p), ",")
      {k: :rest}
    else
      {k: :spread, e: expr(p, 0)}
    end
  elsif eat(p, "$")
    name = {k: :hole, e: hole(p)}
    want(p, ":")
    {k: :label, name:, e: expr(p, 0)}
  else
    name = ident(p)
    e = if eat(p, ":")
      expr(p, 0)
    else
      {k: :id, n: name}
    end
    {k: :label, name:, e:}
  end
end

def path_like?(e)
  e.k == :id or
    e.k == :variant or
    e.k == :hole or
    e.k == :field and path_like?(e.o)
end

def last_name(e)
  if e.k == :field and map?(e.n)
    "X"
  elsif e.k == :field or e.k == :variant or e.k == :id
    e.n
  else
    ""
  end
end

def capital?(s)
  s != "" and first(chars(s)) != downcase(first(chars(s)))
end

@doc """
field_ahead?: whether the brace at the reader opens with names and then `name: value`, which only a value does; a closure's typed names end in `=>`, and a loop may carry a label there.
"""
def field_ahead?(p)
  field_from?(p, 1) and not closure_ahead?(p)
end

def field_from?(p, k)
  ahead(p, k).t == :id and
    (
      op?(ahead(p, k + 1), ":") and
        not member?(
          ahead(p, k + 2).s,
          %w[loop for while]
        ) or op?(ahead(p, k + 1), ",") and field_from?(p, k + 2)
    )
end

def construct_ahead?(p, e)
  a = ahead(p, 1)
  b = ahead(p, 2)
  named = e.k == :variant or e.k == :hole or capital?(last_name(e))
  field_ahead?(p) or
    named and
      (
        op?(a, "}") or
        op?(a, "..") or
        op?(a, "$") and op?(ahead(p, 3), ":") or
        a.t == :id and (op?(b, ":") or op?(b, ",") or op?(b, "}") or b.nl)
      )
end

def postfix(p, e)
  t = peek(p)
  if t.t == :op and
      t.s == "." and
      (ahead(p, 1).t == :id or ahead(p, 1).t == :num) and
      not (t.nl and capital?(ahead(p, 1).s))
    advance(p)
    n = advance(p)
    postfix(p, reduce((o, s) -> {k: :field, o:, n: s}, e, split(n.s, ".")))
  elsif op?(t, ".") and op?(ahead(p, 1), "$")
    advance(p)
    advance(p)
    postfix(p, {k: :field, o: e, n: {k: :hole, e: hole(p)}})
  elsif op?(t, "?") and not op?(ahead(p, 1), "?")
    advance(p)
    postfix(p, {k: :ask, e:})
  elsif op?(t, "(") and not t.nl
    advance(p)
    postfix(
      p,
      trailing(
        p,
        {k: :call, f: e, targs: [], args: until_close(p, ")", argument)}
      )
    )
  elsif op?(t, "[") and not t.nl
    advance(p)
    i = with_head(p, false, () -> index(p))
    want(p, "]")
    postfix(p, {k: :index, o: e, i:})
  elsif (op?(t, "<") or op?(t, "::")) and (path_like?(e) or e.k == :field)
    generic(p, e)
  elsif op?(t, "{") and not t.nl and path_like?(e)
    if construct_ahead?(p, e) and
        not (cell_get(p.head) and not head_construct?(p))
      advance(p)
      postfix(
        p,
        {k: :make, of: e, targs: [], fields: until_close(p, "}", initializer)}
      )
    elsif not cell_get(p.head) and closure_ahead?(p)
      postfix(p, {k: :call, f: e, targs: [], args: [any_closure(p)]})
    else
      e
    end
  elsif t.t == :id and t.s == "catch" and op?(ahead(p, 1), "{")
    advance(p)
    postfix(p, {k: :try, body: e, arms: arms(p)})
  elsif t.t == :id and t.s == "as" and ahead(p, 1).t == :id
    advance(p)
    postfix(p, {k: :cast, e:, type: read_type(p)})
  elsif t.t == :str and not t.gap and path_like?(e)
    advance(p)
    postfix(p, tagged(e, map(part, t.parts)))
  else
    e
  end
end

@doc """
head_construct?: whether a brace in the head of an `if` or a `for` builds a value: it closes, and another brace opens after it.
"""
def head_construct?(p)
  after = ahead(p, closing(p, 1, 1))
  joins = op?(after, "&&") or op?(after, "||") or field_ahead?(p)
  joins or
    after.t == :op and
      member?(
        after.s,
        ["{", "==", "!=", ")", "]", ",", ".", "|", "=>", "??", "?"]
      ) and
      not after.nl
end

def closing(p, k, depth)
  t = ahead(p, k)
  if depth == 0 or t.t == :eof
    k
  elsif op?(t, "{")
    closing(p, k + 1, depth + 1)
  elsif op?(t, "}")
    closing(p, k + 1, depth - 1)
  else
    closing(p, k + 1, depth)
  end
end

def index(p)
  if eat(p, "..")
    r = if not op?(peek(p), "]")
      expr(p, 7)
    end
    {k: :range, l: nil, r:, closed: false}
  else
    expr(p, 0)
  end
end

def trailing(p, call)
  if op?(peek(p), "{") and not peek(p).nl and not cell_get(p.head)
    trailing(p, assoc(call, :args, append(call.args, [any_closure(p)])))
  elsif op?(peek(p), "|") and ahead(p, 1).t == :id and op?(ahead(p, 2), ":")
    assoc(call, :args, append(call.args, [primary(p)]))
  else
    call
  end
end

def generic(p, e)
  back = cell_get(p.at)
  targs = tried(
    p,
    fn()
      eat(p, "::")
      want(p, "<")
      ts = until_close(p, ">", read_type)
      after = peek(p)
      if not (
        after.nl or
        after.t == :eof or
        after.t == :op and
          member?(
            after.s,
            if path_like?(e)
              ["(", "{", ".", ")", ",", "]", "}", ";", "?"]
            else
              ["("]
            end
          )
      )
        refuse(p, "the end of type arguments")
      end
      joined = any?(
        (k) -> op?(ahead(p, -k), "||") or op?(ahead(p, -k), "&&"),
        range(1, cell_get(p.at) - back)
      )
      if joined
        refuse(p, "type arguments")
      end
      ts
    end
  )
  if targs.nil?
    cell_put(p.at, back)
    e
  elsif op?(peek(p), "(") and not peek(p).nl
    advance(p)
    postfix(
      p,
      trailing(p, {k: :call, f: e, targs:, args: until_close(p, ")", argument)})
    )
  elsif op?(peek(p), "{") and
      not peek(p).nl and
      construct_ahead?(p, e) and
      not cell_get(p.head)
    advance(p)
    postfix(
      p,
      {k: :make, of: e, targs:, fields: until_close(p, "}", initializer)}
    )
  elsif op?(peek(p), "{") and not peek(p).nl and not cell_get(p.head)
    postfix(p, {k: :call, f: e, targs:, args: [any_closure(p)]})
  else
    postfix(p, assoc(e, :targs, targs))
  end
end

def arms(p)
  want(p, "{")
  until_close(p, "}", arm)
end

def arm(p)
  if op?(peek(p), "..") and op?(ahead(p, 1), "$")
    advance(p)
    {k: :spread, e: expr(p, 0)}
  else
    plain_arm(p)
  end
end

def plain_arm(p)
  pattern = if eat(p, "..")
    {k: :id, n: "_"}
  else
    expr(p, 3)
  end
  guard = if eat(p, "if")
    expr(p, 3)
  end
  want(p, "=>")
  body = if op?(peek(p), "?")
    advance(p)
    {k: :again}
  else
    expr(p, 0)
  end
  {pattern:, guard:, body:}
end

def headed(p)
  with_head(p, true, () -> expr(p, 0))
end

def starts_value?(p)
  t = peek(p)
  not t.nl and
    t.t != :eof and
    not (t.t == :op and member?(t.s, ["}", ")", "]", ",", ";", "=>"])) and
    not (t.t == :id and t.s == "else")
end

def primary(p)
  t = advance(p)
  if t.t == :id
    word(p, t)
  elsif t.t == :num
    {k: :num, s: t.s}
  elsif t.t == :str
    {k: :str, parts: map(part, t.parts)}
  elsif t.t == :bytes
    {k: :bytes, bytes: t.bytes}
  elsif t.t == :char
    {k: :char, bytes: t.bytes}
  elsif t.t == :eof
    refuse(p, "a value")
  else
    symbol(p, t)
  end
end

def part(x)
  if string?(x)
    x
  elsif integer?(x)
    {k: :byte, b: x}
  else
    q = reader(x)
    e = expr(q, 0)
    if peek(q).t != :eof
      refuse(q, "the end of a hole")
    end
    e
  end
end

@doc """
tagged: a string with a tag, `sql"id = $id"`, as Blood's builder steps: `begin` with the count of holes and of plain bytes, a `lit` for each plain part and a `val` for each hole, one after the other, then `finish`.
"""
def tagged(tag, parts)
  steps = alternating(parts)
  plain = filter(string?, steps)
  b = {k: :id, n: "#tagged"}
  num = (n) -> {k: :num, s: to_s(n)}
  call = fn(o, name, args)
    {k: :call, f: {k: :field, o:, n: name}, args:, targs: []}
  end
  first_step = {
    k: :let,
    pattern: b,
    type: nil,
    value: call(
      tag,
      "begin",
      [
        num(length(steps) - length(plain)),
        num(reduce((n, s) -> n + length(text_bytes(s)), 0, plain))
      ]
    ),
    other: nil
  }
  {
    k: :block,
    body: append(
      cons(
        first_step,
        map(
          fn(s)
            if string?(s)
              call(b, "lit", [{k: :str, parts: [s]}])
            else
              call(b, "val", [s])
            end
          end,
          steps
        )
      ),
      [call(b, "finish", [])]
    )
  }
end

@doc """
alternating: the parts of a string with plain text before, between and after its holes, empty where there is none.

    alternating([]) #=> [""]
"""
def alternating(parts)
  steps = reduce(
    fn(acc, x)
      both = string?(last(acc)) == string?(x)
      if string?(x) and both
        append(take(length(acc) - 1, acc), ["#{last(acc)}#{x}"])
      elsif both
        append(acc, ["", x])
      else
        append(acc, [x])
      end
    end,
    [""],
    parts
  )
  if string?(last(steps))
    steps
  else
    append(steps, [""])
  end
end

@doc """
hole: what a `$` in a quote names, after the `$`: a name, or an expression in brackets.
"""
def hole(p)
  if eat(p, "(")
    e = with_head(p, false, () -> expr(p, 0))
    want(p, ")")
    e
  else
    {k: :id, n: ident(p)}
  end
end

def symbol(p, t)
  if t.s == "("
    xs = until_close(p, ")", (q) -> expr(q, 0))
    if length(xs) == 1 and not op?(ahead(p, -2), ",")
      {k: :paren, e: first(xs)}
    else
      {k: :tuple, xs:}
    end
  elsif t.s == "["
    with_head(p, false, () -> list_literal(p))
  elsif t.s == "{"
    cell_put(p.at, cell_get(p.at) - 1)
    if closure_ahead?(p)
      any_closure(p)
    else
      block(p)
    end
  elsif t.s == "." and op?(peek(p), "{")
    advance(p)
    {k: :make, of: nil, targs: [], fields: until_close(p, "}", initializer)}
  elsif t.s == "." and peek(p).t == :id
    {k: :variant, n: advance(p).s}
  elsif t.s == "|" or t.s == "||"
    params = if t.s == "||"
      []
    else
      until_close(p, "|", closure_param)
    end
    if eat(p, "->")
      gives = read_type(p)
      {k: :closure, params:, gives:, body: expr(p, 0)}
    else
      {k: :closure, params:, body: expr(p, 0)}
    end
  elsif t.s == "$"
    {k: :hole, e: hole(p)}
  elsif t.s == ".."
    {k: :rest}
  else
    cell_put(p.at, cell_get(p.at) - 1)
    refuse(p, "a value")
  end
end

def list_literal(p)
  if eat(p, "]")
    {k: :list, xs: []}
  else
    x = element(p)
    if eat(p, ";")
      n = expr(p, 0)
      want(p, "]")
      {k: :fill, x:, count: n}
    elsif sees?(p, "for")
      advance(p)
      pattern = expr(p, 3)
      typed(p)
      want(p, "in")
      eat(p, "move")
      eat(p, "mut")
      source = expr(p, 0)
      guard = if eat(p, "if")
        expr(p, 0)
      end
      want(p, "]")
      {k: :comprehension, x:, pattern:, source:, guard:}
    else
      eat(p, ",")
      {k: :list, xs: cons(x, until_close(p, "]", element))}
    end
  end
end

def element(p)
  if eat(p, "..")
    {k: :spread, e: expr(p, 0)}
  else
    expr(p, 0)
  end
end

def word(p, t)
  w = t.s
  n = peek(p)
  brace = op?(n, "{")
  loose = brace and not cell_get(p.head)
  if w == "true" or w == "false"
    {k: :bool, v: w == "true"}
  elsif w == "if"
    if_expr(p)
  elsif w == "match"
    e = headed(p)
    {k: :match, e:, arms: arms(p)}
  elsif w == "while"
    c = headed(p)
    {k: :while, c:, body: block(p)}
  elsif w == "for"
    for_expr(p)
  elsif w == "loop" and (brace or op?(n, "("))
    states = if eat(p, "(")
      until_close(p, ")", loop_state)
    else
      []
    end
    {k: :loop, states:, body: block(p)}
  elsif w == "return" or w == "break"
    e = if starts_value?(p)
      expr(p, 0)
    end
    {
      k: if w == "return"
        :return
      else
        :break
      end,
      e:
    }
  elsif w == "continue"
    args = if op?(n, "(") and not n.nl
      advance(p)
      until_close(p, ")", argument)
    else
      []
    end
    {k: :continue, args:}
  elsif w == "try" and brace
    body = block(p)
    if sees?(p, "catch")
      advance(p)
      {k: :try, body:, arms: arms(p)}
    else
      {k: :result, e: body}
    end
  elsif w == "try" and starts_value?(p) and not member?(n.s, %w[. = ( :])
    {k: :result, e: expr(p, 0)}
  elsif w == "assert" and starts_value?(p) and not member?(n.s, %w[. = :])
    {k: :assert, e: expr(p, 0)}
  elsif w == "fail" and
      starts_value?(p) and
      not member?(n.s, %w[( = :]) and
      not (op?(n, ".") and n.gap == false)
    {k: :fail, e: expr(p, 0)}
  elsif w == "provide" and
      brace and
      (loose or op?(ahead(p, closing(p, 1, 1)), "{"))
    layers = provided(p)
    {k: :provide, layers:, body: block(p)}
  elsif w == "scope" and (loose or op?(n, "("))
    max = if eat(p, "(")
      until_close(p, ")", (q) -> expr(q, 0))
    else
      []
    end
    {k: :scope, max:, body: block(p)}
  elsif w == "fork" and loose
    {k: :fork, body: any_closure(p)}
  elsif w == "all" and loose and not closure_ahead?(p)
    {k: :all, arms: block(p).body}
  elsif (w == "race" or w == "race_ok") and loose and not closure_ahead?(p)
    {k: :race, ok: w == "race_ok", arms: block(p).body}
  elsif w == "with_timeout" and op?(n, "(") and timeout_block?(p)
    advance(p)
    d = with_head(p, false, () -> expr(p, 0))
    want(p, ")")
    {k: :timeout, d:, body: block(p)}
  elsif w == "quote" and loose
    {k: :quote, body: block(p)}
  else
    {k: :id, n: w}
  end
end

def timeout_block?(p)
  op?(ahead(p, paren_end(p, 1, 1)), "{")
end

def paren_end(p, k, depth)
  t = ahead(p, k)
  if depth == 0 or t.t == :eof
    k
  elsif op?(t, "(")
    paren_end(p, k + 1, depth + 1)
  elsif op?(t, ")")
    paren_end(p, k + 1, depth - 1)
  else
    paren_end(p, k + 1, depth)
  end
end

def skip_block(p)
  k = closing(p, 1, 1)
  cell_put(p.at, cell_get(p.at) + k)
end

def provided(p)
  want(p, "{")
  until_close(p, "}", (q) -> expr(q, 0))
end

def loop_state(p)
  name = ident(p)
  type = typed(p)
  want(p, "=")
  {name:, type:, e: expr(p, 0)}
end

def if_expr(p)
  c = headed(p)
  yes = block(p)
  no = if eat(p, "else")
    if eat(p, "if")
      if_expr(p)
    else
      block(p)
    end
  end
  {k: :if, c:, yes:, no:}
end

def for_expr(p)
  pattern = with_head(p, true, () -> expr(p, 3))
  type = typed(p)
  want(p, "in")
  edits = if sees?(p, "mut") and ahead(p, 1).t == :id
    advance(p)
    true
  else
    false
  end
  if sees?(p, "move") and ahead(p, 1).t == :id
    advance(p)
  end
  source = headed(p)
  body = block(p)
  other = if eat(p, "else")
    block(p)
  end
  {k: :for, pattern:, type:, edits:, source:, body:, other:}
end

def shape(e)
  if e.k == :bin
    "(#{shape(e.l)} #{e.op} #{shape(e.r)})"
  elsif e.k == :num
    e.s
  elsif e.k == :id
    e.n
  elsif e.k == :call
    "#{shape(e.f)}(#{join(map(shape, e.args), ", ")})"
  elsif e.k == :field
    "#{shape(e.o)}.#{e.n}"
  else
    to_s(e.k)
  end
end

NAMES = reduce(
  (m, n) -> assoc(m, to_s(n), n),
  {},
  %i[
    a
    again
    all
    always
    args
    arms
    ask
    assert
    at
    attrs
    b
    bin
    block
    body
    bool
    break
    bundle
    byte
    bytes
    c
    call
    cast
    char
    checks
    closed
    closure
    comprehension
    const
    continue
    count
    d
    default
    defer
    doc
    e
    edits
    enum
    f
    fail
    fails
    field
    fields
    fill
    fn
    for
    fork
    gives
    guard
    holds
    hole
    i
    id
    if
    impl
    index
    intrinsic
    is
    items
    k
    kind
    l
    label
    layer
    layers
    lent
    let
    list
    loop
    make
    manifest
    match
    max
    members
    mode
    mut
    n
    name
    needs
    no
    ns
    num
    o
    of
    ok
    op
    other
    params
    paren
    parts
    pattern
    positional
    private
    provide
    quote
    r
    race
    range
    rest
    result
    ret
    return
    s
    scope
    service
    services
    set
    size
    slice
    source
    spread
    state
    states
    str
    struct
    target
    targs
    test
    timeout
    tparams
    trait
    trap
    try
    tuple
    type
    types
    un
    unabsorbed
    unit
    v
    value
    variant
    variants
    what
    while
    why
    x
    xs
    yes
  ]
)

@doc """
stored: the items of a Blood file, parsed once for each text by the reader as it is now.
"""
def stored(dir, path)
  text = read_file(path)
  kept_in_part(
    dir,
    items,
    text,
    () -> items(text),
    (x) -> alive(NAMES, x),
    (x) -> map(in_part, x)
  )
end

@doc """
in_part: an item read back with the bodies of its functions left as they were stored. A run calls few of the functions a library has, and `whole` reads a body when one is.
"""
def in_part(x)
  body = x["body"]
  if x["members"] != nil
    assoc(
      alive(NAMES, dissoc(x, "members")),
      :members,
      map(in_part, x["members"])
    )
  elsif member?(x["k"], %w[fn test]) and body != nil and body["k"] == "block"
    assoc(alive(NAMES, dissoc(x, "body")), :body, {k: :stored, tree: body})
  else
    alive(NAMES, x)
  end
end

@doc """
whole: the body of a function, read from its stored form when it was left in it.
"""
def whole(body)
  if body.k == :stored
    alive(NAMES, body.tree)
  else
    body
  end
end

test "a tree comes back as it was"
  text = unlines(
    [
      "/// Says hello.",
      "@derive(Show) pub struct P { x: i64 = -1, y: [u8; 4] }",
      "impl Show for P { fn show(self: P) -> str { \"p\" } }",
      "service Clock { fn now() -> u64 = \"now\"; }",
      "test \"t\" { assert true }",
      "fn f<T>(mut a: T, b: |u64| -> str) -> u64 fails E { let c = \"n ${a}\" ; b(1)?; match a { 1 | 2 => { return 3 }, _ if c => 'x' } }"
    ]
  )
  its = items(text)
  raw = json_read(json_write(its))
  assert alive(NAMES, raw) == its
  part = map(in_part, raw)
  assert last(part).body.k == :stored
  assert map((i) -> filled(i), part) == its
end

def filled(i)
  if i[:members] != nil
    assoc(i, :members, map(filled, i.members))
  elsif member?(i.k, %i[fn test]) and i[:body] != nil
    assoc(i, :body, whole(i.body))
  else
    i
  end
end

test "operators bind as Blood's grammar says"
  shown = (t) -> shape(expression(t))
  assert shown("1 + 2 << 3") == "((1 + 2) << 3)"
  assert shown("1 | 6 ^ 3 & 5") == "(1 | (6 ^ (3 & 5)))"
  assert shown("a || b && c == d") == "(a || (b && (c == d)))"
  assert shown("a >> 1 - b") == "(a >> (1 - b))"
end

test "a less-than is a comparison unless type arguments close"
  assert shape(expression("a < b")) == "(a < b)"
  assert expression("f<u64>(1)").targs == [{n: "u64", a: []}]
  assert expression("f(1).g<u64>(1)").targs == [{n: "u64", a: []}]
  assert expression("f(1).n < u").k == :bin
end

test "a brace after a name is a value, a closure or a block"
  assert expression("Point { x: 1 }").k == :make
  assert expression("v.each { x => x }").k == :call
  assert expression("if p { a }").yes.k == :block
end

test "a tagged string is its builder's steps, plain text and holes by turns"
  assert alternating([]) == [""]
  assert alternating(["a", {k: :id}, {k: :id}]) ==
    ["a", {k: :id}, "", {k: :id}, ""]
  e = expression("sql.Q\"id = $id\"")
  assert map((x) -> x[:value] or x.f.n, e.body)[1] == "lit"
end

test "two comparisons joined by a word are not type arguments"
  e = expression("a < 24u64 || b > (1 << 60)")
  assert e.k == :bin
  assert e.op == "||"
end

test "a file is parsed once for its text", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("kumu")
  path = "#{dir}/a.blood"
  write_file(path, unlines(["fn f() {}"]))
  assert map(filled, stored(dir, path)) == items(unlines(["fn f() {}"]))
  assert map(filled, stored(dir, path)) == items(unlines(["fn f() {}"]))
  rm_rf(dir)
end

test "a brace that opens with a field is a value, wherever it stands"
  its = items(
    unlines(
      [
        "fn f(a: A) -> u64 {",
        "    if a is .Conv { b: gb }",
        "    { return gb }",
        "    g(ink_Drop { x: 1 })",
        "    each { k: u64 => k }",
        "    g(mut [k, k], k)",
        "    fill([0u8; 32], { mut dst: [u8; 32] => k })",
        "    if d is .T { a, b: c, .. }",
        "    { return c }",
        "}"
      ]
    )
  )
  assert length(its) == 1
end
