@moduledoc """
utsusu: a Blood tree lowered to tatara-lisp forms, the tree blue itself runs. A form that Blood has and this does not yet lower is refused by name for the one definition that holds it, and its siblings still run.

    int?(ty("u64", [])) #=> true
"""

use("moji", [:after_first])
use("retsu", %i[first last rest])
use("tsugiki/haba", %i[INTS limits narrowed number_bits wrap_neg])

use(
  "tsugiki/kumiki",
  %i[begin_of call_rt fun_of if_of let_in list_of sym thunk]
)

use("tsugiki/nagare", [:missing])
use("yuketsu/hira", [:flat])
use("yuketsu/hon", [:full])
use("yuketsu/kumu", %i[capital? expression items whole])
use("yuketsu/miyaku", %i[IN_PLACE code_of_bytes knows? seat])
use("yuketsu/sunpou", %i[WHOLE plan room seen shape written])

PRELUDE = unlines(
  [
    "namespace std",
    "@derive(Ord, Hash)",
    "pub enum Option<T> { None, Some { value: T } }",
    "@derive(Ord, Hash)",
    "pub enum Result<T, E> { Ok { value: T }, Err { error: E } }",
    "pub enum Ordering { Less, Equal, Greater }",
    "pub struct Overflow { }",
    "pub struct DivByZero { }",
    "pub struct NotFound { }",
    "pub struct Malformed { at: u64 = 0 }",
    "namespace std.text",
    "pub struct Pair { before: str, after: str }"
  ]
)

def fresh(c, base)
  n = cell_get(c.count) + 1
  cell_put(c.count, n)
  sym("#{base}-#{n}")
end

def refuse(what)
  raise(:unabsorbed, what)
end

def ty(n, a)
  {n:, a:}
end

UNIT = {n: "()", a: []}

NEVER = {n: "!", a: []}

BOOL = {n: "bool", a: []}

U64 = {n: "u64", a: []}

STR = {n: "str", a: []}

LIT = {n: "lit", a: []}

CHAR = {n: "u32", a: [], char: true}

BYTES = {n: "Vec", a: [{n: "u8", a: []}], bytes: true}

FLOATS = %w[f16 f32 f64 flit]

def int?(t)
  t != nil and get(INTS, t.n) != nil
end

def fraction?(t)
  t != nil and member?(t.n, FLOATS)
end

def known?(t)
  t != nil and t.n != "lit" and t.n != "!" and t.n != "flit"
end

def optional?(t)
  t != nil and (t.n == "std.Option" or t.n == "std.Result")
end

def arg(t, i)
  if t != nil and t.a != nil and i < length(t.a)
    t.a[i]
  end
end

def option_type(t)
  ty("std.Option", [t])
end

def vec(t)
  ty("Vec", [t])
end

@doc """
either: the first of two types that says something.
"""
def either(a, b)
  if known?(a)
    a
  elsif known?(b)
    b
  elsif a.nil?
    b
  else
    a
  end
end

BUILT = {
  "Vec" => "Vec",
  "buf" => "Vec",
  "std.Vec" => "Vec",
  "std.bytes.Bytes" => "Bytes",
  "Bytes" => "Bytes",
  "Map" => "Map",
  "std.Map" => "Map",
  "std.Set" => "Set",
  "Set" => "Set",
  "str" => "str",
  "bool" => "bool",
  "()" => "()"
}

def parents(ns)
  if ns == ""
    []
  else
    up = join(butlast(split(ns, ".")), ".")
    cons(ns, parents(up))
  end
end

KEYS = {
  types: "t",
  fns: "f",
  consts: "c",
  traits: "r",
  services: "s",
  layers: "l"
}

def tables(c, kind)
  cell_get(get(c, kind))
end

@doc """
load: bring in what the finder has under a key, once.
"""
def load(c, key)
  found = (c.finder)(key)
  if length(found) > 0
    add_items(c, found)
    true
  else
    false
  end
end

def holds?(c, kind, full)
  if get(tables(c, kind), full) != nil
    true
  else
    load(c, "#{get(KEYS, kind)}:#{full}")
    get(tables(c, kind), full) != nil or
      member?(kind, %i[types fns layers]) and emitted?(c, kind, full)
  end
end

@doc """
emitted?: whether a derive writes `full` beside its owner, as `Point.Rows` beside `Point` or the layer `Api.Http.App` beside the service `Api`; the derive runs to find out.
"""
def emitted?(c, kind, full)
  words = split(full, ".")
  any?(
    fn(n)
      owner = join(take(n, words), ".")
      short = words[n - 1]
      if short == downcase(short) or
          kind == :fns and n == length(words) - 1 and holds_type?(c, owner)
        false
      else
        leaf = drop(n, words)
        trait = find(
          derives_of(c, owner),
          (t) -> any?((o) -> writes?(o, leaf), outputs_of(c, t))
        )
        if trait != nil and get(tables(c, kind), full).nil?
          derive_once(c, owner, trait)
        end
        get(tables(c, kind), full) != nil
      end
    end,
    range(1, length(words))
  )
end

def holds_type?(c, name)
  get(tables(c, :types), name) != nil
end

@doc """
writes?: whether one of the outputs a deriver lists is the item named by `leaf` under its type; a hole in the last word stands for any.

    [writes?("struct {T}.Http.Url", %w[Http Url]), writes?("fn {T}.Url.{op}", %w[Url get]), writes?("struct {T}.Rows", ["Row"])] #=> [true, true, false]
"""
def writes?(output, leaf)
  said = drop(1, split(last(split(output, " ")), "."))
  length(said) == length(leaf) and
    every?(
      (i) -> said[i] == leaf[i] or starts_with?(said[i], "{"),
      range(length(leaf))
    )
end

def outputs_of(c, trait)
  at = find(get(tables(c, :traits), trait).attrs, (a) -> a.name == "deriver")
  listed = find(at.args, (a) -> a.k == :label and a.name == "outputs")
  if listed.nil?
    []
  else
    map(spelled_text, listed.e.xs)
  end
end

def spelled_text(e)
  if e.k == :str
    join(e.parts, "")
  else
    ""
  end
end

HOMES = {
  "Shared" => "std.sync",
  "Atomic" => "std.sync",
  "Mutex" => "std.sync",
  "Arena" => "std.mem"
}

@doc """
resolve: the full name `name` has among `kind` as seen from `ns`: its own namespace, then each one above, then the whole program, then Blood's prelude; nil when nothing holds it.
"""
def resolve(c, kind, ns, name)
  home = get(HOMES, first(split(name, ".")))
  tries = append(
    map((p) -> "#{p}.#{name}", parents(ns)),
    if home.nil?
      [name, "std.#{name}"]
    else
      [name, "std.#{name}", "#{home}.#{name}"]
    end
  )
  find(tries, (n) -> holds?(c, kind, n))
end

@doc """
settle: a written type with each name in full, aliases followed and type variables replaced by what `vars` holds.
"""
def settle(c, ns, t, vars)
  if t.nil?
    nil
  elsif get(vars, t.n) != nil
    get(vars, t.n)
  elsif vars["#open"] != nil and member?(t.n, vars["#open"])
    nil
  else
    settle_name(c, ns, t, vars)
  end
end

def settle_name(c, ns, t, vars)
  a = map((x) -> settle(c, ns, x, vars), t.a)
  built = get(BUILT, t.n)
  if t.n == "fn"
    {n: "fn", a:, r: settle(c, ns, t.r, vars), fails: t[:fails], lent: t[:lent]}
  elsif t.n == "simd"
    ty("simd", [first(a), ty(t.a[1].n, [])])
  elsif built == "Bytes"
    BYTES
  elsif built == "Vec" and t[:size] != nil
    assoc(
      ty(built, a),
      :size,
      {k: :num, s: to_s(value_or(number_of(c, ns, t.size), 0))}
    )
  elsif built != nil and last(split(t.n, ".")) == "buf"
    assoc(ty(built, a), :raw, true)
  elsif built != nil
    ty(built, a)
  elsif get(INTS, t.n) != nil or member?(t.n, FLOATS)
    ty(t.n, [])
  else
    full = resolve(c, :types, ns, t.n)
    if full.nil?
      nil
    else
      d = get(tables(c, :types), full)
      if full == "std.text.Char"
        CHAR
      elsif d.k == :type
        named_as(settle(c, d.ns, d.type, {}), full, d)
      else
        ty(full, a)
      end
    end
  end
end

@doc """
named_as: a type under the name a program gives it with a condition, so that a trait written for that name is found; the condition does not change how blue holds it.
"""
def named_as(t, full, d)
  if t.nil? or d[:holds].nil?
    t
  else
    assoc(t, :named, full)
  end
end

@doc """
unify: what each type variable must be for a written type to match a known one; a function tells by what it takes and by what it answers.
"""
def unify(open, written, t, vars)
  if written.nil? or t.nil?
    vars
  elsif member?(written.n, open)
    if known?(t) and get(vars, written.n).nil?
      assoc(vars, written.n, t)
    else
      vars
    end
  elsif t.a.nil? or length(written.a) != length(t.a)
    vars
  else
    told = reduce(
      (v, i) -> unify(open, written.a[i], t.a[i], v),
      vars,
      range(length(t.a))
    )
    unify(open, written[:r], t[:r], told)
  end
end

@doc """
only_whole: the type variables whose type is told in every part; one told in part, such as an option of something, waits for what the arguments tell.

    only_whole({"T" => {n: "std.Option", a: [nil]}, "E" => {n: "str", a: []}}) #=> {"E" => {n: "str", a: []}}
"""
def only_whole(vars)
  reduce(
    fn(m, kv)
      if told_whole?(kv[1])
        assoc(m, kv[0], kv[1])
      else
        m
      end
    end,
    {},
    map_entries(vars)
  )
end

@doc """
told_or: what is told of each type variable, and for one nothing told, what was hoped.

    told_or({"T" => 1}, {"T" => 2, "E" => 3}) #=> {"T" => 1, "E" => 3}
"""
def told_or(vars, hoped)
  reduce(
    fn(m, kv)
      if get(m, kv[0]).nil?
        assoc(m, kv[0], kv[1])
      else
        m
      end
    end,
    vars,
    map_entries(value_or_empty(hoped))
  )
end

@doc """
told_in_words: the type variables told by what a closure among the arguments is written to give back.
"""
def told_in_words(c, env, d, args)
  reduce(
    fn(v, i)
      a = bare(args[i])
      written = d.params[i].type
      if a[:gives] != nil and written != nil and written.n == "fn"
        unify(d.tparams, written.r, typed(c, env, a.gives), v)
      else
        v
      end
    end,
    {},
    range(length(args))
  )
end

def told_whole?(t)
  known?(t) and every?(told_whole?, value_or(t[:a], []))
end

def table(xs)
  reduce((m, kv) -> assoc(m, kv[0], kv[1]), {}, xs)
end

@doc """
program: the tables of a Blood program, growing as `finder` brings in the files a name leads to.
"""
def program(its, finder, traced)
  c = {
    traced:,
    types: cell({}),
    consts: cell({}),
    traits: cell({}),
    services: cell({}),
    layers: cell({}),
    fns: cell({}),
    count: cell(0),
    guesses: cell(0),
    wraps: cell(false),
    faults: cell([]),
    fallible: cell(false),
    forks: cell(false),
    asked: cell({}),
    seen: cell({}),
    quotes: cell([]),
    opened: cell(false),
    named: cell([]),
    derived: cell({}),
    deriver: cell(nil),
    finder:
  }
  add_items(c, items(PRELUDE))
  add_items(c, its)
  c
end

GROUPS = {
  struct: :types,
  enum: :types,
  type: :types,
  fn: :fns,
  const: :consts,
  trait: :traits,
  service: :services,
  layer: :layers,
  bundle: :layers
}

def add_items(c, its)
  map(
    fn(i)
      group = get(GROUPS, i.k)
      if group != nil
        keep(c, group, full(i.ns, i.name), i)
      end
    end,
    its
  )
  map(
    fn(i)
      if i.k == :impl
        map((kv) -> keep_trait(c, kv[0], kv[1]), impl_fns(c, i))
      end
    end,
    its
  )
  nil
end

@doc """
keep_trait: file what a trait gives a type. Under a name the type has of its own, both are kept.
"""
def keep_trait(c, name, it)
  held = get(cell_get(c[:fns]), name)
  if held.nil?
    keep(c, :fns, name, it)
  else
    if it[:gives] != nil and held[:gives] != it[:gives]
      keep(c, :fns, by_trait(name, it.gives), it)
    end
    keep(c, :fns, "#{name}#{TRAIT_MARK}", it)
  end
end

def by_trait(name, trait)
  "#{name}#{TRAIT_MARK}:#{trait}"
end

@doc """
given_by: the function one trait gives a type, where `f` is what the type answers to under that name: two traits may each give it one.
"""
def given_by(c, f, trait)
  held = if f != nil
    get(tables(c, :fns), f)
  end
  if trait.nil? or held.nil? or held[:gives] == trait
    f
  else
    key = by_trait(f, trait)
    own = butlast_name(f)
    if get(tables(c, :fns), key) != nil or
        sought(c, "m:#{filed(own)}.#{last(split(f, "."))}", key) or
        member?(trait, derives_of(c, own)) and
          derive_once(c, own, trait) and
          get(tables(c, :fns), key) != nil
      key
    else
      f
    end
  end
end

def keep(c, kind, name, it)
  t = get(c, kind)
  if get(cell_get(t), name).nil?
    cell_put(t, assoc(cell_get(t), name, it))
  end
end

@doc """
self_type: a written type, with `Self` read as the type its implementation is for.
"""
def self_type(d, t)
  if t != nil and t.n == "Self" and d[:self] != nil and length(t.a) == 0
    d.self
  else
    t
  end
end

def impl_fns(c, i)
  t = settle(c, i.ns, i.target, {})
  if t.nil?
    []
  else
    trait = resolve(c, :traits, i.ns, i.trait.n)
    own = filter((m) -> m.k == :fn and m.body != nil, i.members)
    names = map((m) -> m.name, own)
    given = if trait.nil?
      []
    else
      filter(
        (m) -> m.k == :fn and m.body != nil and not member?(m.name, names),
        get(tables(c, :traits), trait).members
      )
    end
    map(
      fn(m)
        [
          "#{own_name(t)}.#{m.name}",
          assoc(
            assoc(
              assoc(assoc(m, :ns, i.ns), :self, i.target),
              :tparams,
              append(m.tparams, i.params)
            ),
            :gives,
            trait
          )
        ]
      end,
      append(own, given)
    )
  end
end

@doc """
wanted: the symbol of a function or constant the program uses, which puts it on the list to lower.
"""
def wanted(c, full)
  wanted_at(c, full, {})
end

@doc """
wanted_at: the symbol of a definition for one choice of its type variables; each choice is lowered once, so its numbers have a known size.
"""
def wanted_at(c, full, vars)
  d = get(tables(c, :fns), full)
  ts = if d.nil?
    []
  else
    map((p) -> type_text(get(vars, p)), d.tparams)
  end
  whole_key = "#{full}<#{join(ts, ",")}>"
  wide = length(ts) > 0 and length(chars(whole_key)) > 400
  key = if wide
    full
  else
    whole_key
  end
  known = get(cell_get(c.seen), key)
  if known.nil?
    s = fresh(c, "g_#{replace(replace(full, "()", "unit"), ".", "-")}")
    cell_put(c.seen, assoc(cell_get(c.seen), key, s))
    cell_put(
      c.asked,
      assoc(
        cell_get(c.asked),
        to_s(s),
        {
          full:,
          s:,
          vars: if wide
            {}
          else
            vars
          end
        }
      )
    )
    s
  else
    known
  end
end

def type_text(t)
  if t.nil?
    "_"
  elsif t[:named] != nil
    t.named
  elsif t[:bytes] == true
    "bytes"
  elsif t.a.nil? or length(t.a) == 0
    if t[:char] == true
      "char"
    else
      t.n
    end
  elsif t[:size] != nil
    "#{t.n}#{t.size.s}<#{join(map(type_text, t.a), ",")}>"
  else
    "#{t.n}<#{join(map(type_text, t.a), ",")}>"
  end
end

def bind(env, name, s, t, box)
  assoc(env, name, {s:, t:, box:})
end

def ns_of(env)
  env["#ns"]
end

def vars_of(env)
  env["#vars"]
end

def typed(c, env, t)
  settle(c, ns_of(env), t, vars_of(env))
end

@doc """
path_of: the dotted name an expression spells, or nil when it is not one or starts at a local.
"""
def path_of(env, e)
  if e.k == :id
    if get(env, e.n).nil?
      e.n
    end
  elsif e.k == :field
    p = path_of(env, e.o)
    if p != nil
      "#{p}.#{e.n}"
    end
  end
end

def targs_of(e)
  e[:targs]
end

@doc """
low: an expression as `[form, type]`; `want` is the type its place asks for, or nil.
"""
def low(c, env, e, want)
  r = low_plain(c, env, e, want)
  if want != nil and want.n == "Vec" and r[1] != nil and r[1].n == "str"
    [call_rt("as-bytes", [r[0]]), want]
  else
    r
  end
end

def low_plain(c, env, e, want)
  k = e.k
  if k == :low
    e.r
  elsif k == :within
    low(c, assoc(env, "#ns", e.ns), e.e, want)
  elsif k == :values
    o = low(c, env, e.o, nil)
    [call_rt("map-word", ["values", o[0], list_of([])]), vec(o[1].a[1])]
  elsif k == :window
    o = low(c, e.env, e.o, nil)
    [call_rt("cut", [o[0], e.from, e.to]), o[1]]
  elsif k == :either
    a = low(c, env, e.a, nil)
    [if_of(e.picks, a[0], low(c, env, e.b, nil)[0]), a[1]]
  elsif k == :paren
    low(c, env, e.e, want)
  elsif k == :num
    number(e.s, want, false)
  elsif k == :str
    text(c, env, e)
  elsif k == :bool
    [e.v, BOOL]
  elsif k == :char
    char(e, want)
  elsif k == :bytes
    [list_of(retsu::flat_map(e.bytes, raw_bytes)), vec(ty("u8", []))]
  elsif k == :id or k == :field
    read_path(c, env, e, want)
  elsif k == :call
    w = window_of(c, env, e)
    if w.nil?
      call(c, env, e, want)
    else
      low(c, env, w, want)
    end
  elsif k == :bin
    binary(c, env, e, want)
  elsif k == :un
    unary(c, env, e, want)
  elsif k == :mut
    low(c, env, e.e, want)
  elsif k == :variant
    built = construct(c, env, e.n, want, [], nil)
    if built.nil?
      refuse("the variant `.#{e.n}`")
    end
    built
  elsif k == :make
    make(c, env, e, want)
  elsif k == :block
    block(c, env, e.body, want)
  elsif k == :if
    if_expr(c, env, e, want)
  elsif k == :is
    [holding(c, env, e, (_) -> true, false), BOOL]
  elsif k == :match
    v = fresh(c, "m")
    s = low(c, env, e.e, nil)
    r = arms(c, env, v, s[1], e.arms, call_rt("trap", ["no arm matched"]), want)
    [let_in(v, s[0], r[0]), r[1]]
  elsif k == :ask
    ask(c, env, e, want)
  elsif k == :try
    try_expr(c, env, e, want)
  elsif k == :result
    ran = faulted(c, () -> low(c, env, e.e, arg(want, 0)))
    v = ran[0]
    [
      call_rt("as-result", [thunk(v[0])]),
      ty("std.Result", [v[1], either(arg(want, 1), ran[1])])
    ]
  elsif k == :set
    [assign(c, env, e), UNIT]
  elsif k == :index
    index(c, env, e)
  elsif k == :list
    list_literal(c, env, e, want)
  elsif k == :fill
    x = low(c, env, e.x, arg(want, 0))
    [call_rt("filled", [x[0], low(c, env, e.count, U64)[0]]), vec(x[1])]
  elsif k == :comprehension
    comprehension(c, env, e, want)
  elsif k == :tuple
    tuple(c, env, e, want)
  elsif k == :closure
    closure(c, env, e, want)
  elsif k == :while
    while_expr(c, env, e)
  elsif k == :for
    for_expr(c, env, e, want)
  elsif k == :loop
    loop_expr(c, env, e, want)
  elsif k == :break
    cell_put(env["#hops"], true)
    v = value_or_unit(c, env, e.e, env["#breaks"])
    if known?(v[1])
      cell_put(env["#broke"], v[1])
    end
    [call_rt("stop", [v[0]]), NEVER]
  elsif k == :continue
    continue_expr(c, env, e)
  elsif k == :return
    cell_put(env["#leaves"], true)
    [call_rt("leave", [value_or_unit(c, env, e.e, env["#ret"])[0]]), NEVER]
  elsif k == :fail
    v = low(c, env, e.e, fault_meant(c, env, e.e))
    noted_fault(c, v[1])
    [call_rt("fail", [v[0]]), NEVER]
  elsif k == :assert
    [asserted(c, env, e.e), UNIT]
  elsif k == :provide
    supply(c, env, e, want)
  elsif member?(k, %i[all fork race scope timeout]) and own_tasks?(c)
    concurrent(c, env, e, want)
  elsif k == :all
    xs = map((x) -> low(c, env, x, nil), e.arms)
    [
      call_rt("all-of", [list_of(map((x) -> thunk(x[0]), xs))]),
      ty("()", map(last, xs))
    ]
  elsif k == :race
    xs = map((x) -> low(c, env, x, want), e.arms)
    [
      call_rt(
        if e.ok
          "raced-ok"
        else
          "raced"
        end,
        [list_of(map((x) -> thunk(x[0]), xs))]
      ),
      reduce((t, x) -> either(t, x[1]), want, xs)
    ]
  elsif k == :scope
    b = low(c, env, e.body, want)
    [call_rt("scoped", [thunk(b[0])]), b[1]]
  elsif k == :fork
    f = closure(c, env, e.body, fn_type([], arg(want, 0)))
    [call_rt("fork", [f[0]]), ty("std.tasks.Task", [f[1].r, arg(want, 1)])]
  elsif k == :timeout
    b = low(c, env, e.body, want)
    d = low(c, env, e.d, ty("std.time.Duration", []))
    empty = {k: :make, of: nil, targs: [], fields: []}
    late = make(c, env, empty, ty("std.tasks.Timeout", []))[0]
    [
      call_rt("timed", [call_rt("field-of", [d[0], "ns"]), thunk(b[0]), late]),
      b[1]
    ]
  elsif k == :trap
    [call_rt("trap", [e.why]), NEVER]
  elsif k == :unit or k == :rest
    [nil, UNIT]
  elsif k == :quote
    quoted_tree(c, env, e)
  elsif k == :unabsorbed
    refuse(e.what)
  else
    refuse("`#{k}`")
  end
end

def own_tasks?(c)
  holds?(c, :fns, "std.tasks.co_scope")
end

def ready_made(form, t)
  {k: :low, r: [form, t]}
end

FRAME = ty("std.tasks.ScopeFrame", [])

def no_option()
  call_rt("made", ["std.Option", "None", 0, list_of([]), list_of([])])
end

def framed(c, env, body, limit, want)
  b = low(c, assoc(env, "#frame", true), body, want)
  user_call(
    c,
    env,
    "std.tasks.co_scope",
    [
      ready_made(limit, ty("std.Option", [U64])),
      ready_made(fun_of([sym("scope-frame")], b[0]), fn_type([FRAME], b[1]))
    ],
    [b[1]],
    want
  )
end

@doc """
concurrent: a form for tasks where Blood's own task library runs them: it becomes calls of the words the layer `at/tasks/coroutines` adds to that library.
"""
def concurrent(c, env, e, want)
  k = e.k
  arms_word = [sym("arms")]
  run = fun_of(
    arms_word,
    nth(
      0,
      user_call(
        c,
        env,
        "std.tasks.co_arms",
        [ready_made(sym("arms"), nil)],
        [],
        nil
      )
    )
  )
  if k == :scope
    framed(
      c,
      env,
      e.body,
      if e.max == []
        no_option
      else
        call_rt("some-of", [low(c, env, labelled_value(last(e.max)), U64)[0]])
      end,
      want
    )
  elsif k == :fork
    if env["#frame"].nil?
      refuse("`fork` outside of a `scope`")
    end
    f = closure(c, env, e.body, fn_type([], arg(want, 0)))
    ts = [f[1].r, arg(want, 1)]
    form = nth(
      0,
      user_call(
        c,
        env,
        "std.tasks.co_fork",
        [
          ready_made(sym("scope-frame"), FRAME),
          ready_made(
            thunk(call_rt("as-result", [f[0]])),
            fn_type([], ty("std.Result", ts))
          )
        ],
        ts,
        nil
      )
    )
    [form, ty("std.tasks.Task", ts)]
  elsif k == :timeout
    b = framed(c, env, e.body, no_option, want)
    d = low(c, env, e.d, ty("std.time.Duration", []))
    empty = {k: :make, of: nil, targs: [], fields: []}
    late = make(c, env, empty, ty("std.tasks.Timeout", []))[0]
    elapsed = nth(
      0,
      user_call(
        c,
        env,
        "std.tasks.co_elapsed",
        [ready_made(sym("ns"), U64)],
        [],
        BOOL
      )
    )
    [
      call_rt(
        "timed-on",
        [
          call_rt("field-of", [d[0], "ns"]),
          thunk(b[0]),
          late,
          run,
          fun_of([sym("ns")], elapsed)
        ]
      ),
      b[1]
    ]
  elsif k == :all
    xs = map((x) -> low(c, env, x, nil), e.arms)
    over = user_call(c, env, "std.tasks.co_cancelled", [], [], BOOL)[0]
    arms = list_of(map((x) -> thunk(x[0]), xs))
    [call_rt("all-on", [arms, run, thunk(over)]), ty("()", map(last, xs))]
  else
    xs = map((x) -> low(c, env, x, want), e.arms)
    [
      call_rt("raced-on", [e.ok, list_of(map((x) -> thunk(x[0]), xs)), run]),
      reduce((t, x) -> either(t, x[1]), want, xs)
    ]
  end
end

def labelled_value(e)
  if e.k == :label
    e.e
  elsif e.k == :set
    e.r
  else
    e
  end
end

@doc """
quoted_tree: a quote, as one more node of the builder in reach. The tree itself is kept beside the program; its holes are worked out here. A program that reads such nodes gets each part of the tree as a node of its own before it.
"""
def quoted_tree(c, env, e)
  holes = cell([])
  tree = numbered(sole(e.body), holes)
  vs = map((h) -> low(c, env, h, nil), cell_get(holes))
  b = find(
    map_entries(env),
    fn(kv)
      map?(kv[1]) and kv[1][:t] != nil and kv[1].t[:n] == "std.meta.Builder"
    end
  )
  if b.nil?
    refuse("a quote with no builder in reach")
  end
  if cell_get(c.opened)
    held = map((v) -> [fresh(c, "q"), v], vs)
    names = map((h) -> [h[0], h[1][1]], held)
    parts = low(
      c,
      env,
      flat(opening(c, env, b[0], names), tree),
      ty("std.meta.Expr", [])
    )
    at = fresh(c, "q")
    r = pushed_quote(c, env, b[0], tree, names, at)
    first_ones = append(map((h) -> [h[0], h[1][0]], held), [[at, parts[0]]])
    [let_all(first_ones, r[0]), r[1]]
  else
    pushed_quote(c, env, b[0], tree, vs, nil)
  end
end

@doc """
pushed_quote: the call that puts a whole quote in the builder as one node, with the number of its flat form when it has one.
"""
def pushed_quote(c, env, b, tree, vs, parts)
  id = length(cell_get(c.quotes))
  cell_put(c.quotes, append(cell_get(c.quotes), [tree]))
  pairs = list_of(map((v) -> list_of([v[0], type_text(v[1])]), vs))
  node = {
    k: :low,
    r: [call_rt("quoted", [id, pairs, parts]), ty("std.meta.ExprNode", [])],
    of: {k: :id, n: "quote"}
  }
  low(
    c,
    env,
    {
      k: :call,
      f: {k: :id, n: "std.meta.push_expr"},
      targs: [],
      args: [{k: :mut, e: {k: :id, n: b}}, node]
    },
    nil
  )
end

@doc """
opening: what the flat form of a quote asks of the program it stands in.
"""
def opening(c, env, b, holes)
  {
    b:,
    names: [],
    slots: {},
    type: fn(i)
      t = holes[i][1]
      if t != nil
        t.n
      end
    end,
    read: (i) -> {k: :low, r: holes[i]},
    known: (path) -> known_def(c, env, path),
    kept: (e) -> {k: :low, r: pushed_quote(c, env, b, e, holes, nil)}
  }
end

KINDS = %i[types fns traits services layers consts]

@doc """
known_def: a value that names a definition of the program by a number no schema gives, or nil when the path names none.
"""
def known_def(c, env, path)
  kind = find(KINDS, (k) -> resolve(c, k, ns_of(env), path) != nil)
  if kind != nil
    full = resolve(c, kind, ns_of(env), path)
    given = cell_get(c.named)
    if not member?(full, given)
      cell_put(c.named, append(given, [full]))
    end
    at = length(take_until(cell_get(c.named), full))
    {
      k: :make,
      of: {k: :id, n: "std.meta.Def"},
      targs: [],
      fields: [
        {k: :label, name: "id", e: {k: :num, s: "#{4_294_967_296 + at}u64"}}
      ]
    }
  end
end

def take_until(xs, x)
  take(length(xs) - length(drop_to(xs, x)), xs)
end

def drop_to(xs, x)
  if xs == [] or first(xs) == x
    xs
  else
    drop_to(rest(xs), x)
  end
end

def sole(b)
  if map?(b) and
      b[:k] == :block and
      length(b.body) == 1 and
      not member?(first(b.body)[:k], %i[let defer spread])
    first(b.body)
  else
    b
  end
end

def numbered(x, holes)
  if list?(x)
    map((e) -> numbered(e, holes), x)
  elsif map?(x) and x[:k] == :hole
    {k: :hole, i: seat_hole(holes, x.e)}
  elsif map?(x) and x[:n] == "$" and x[:hole] != nil
    {n: "$", a: [], hole: seat_hole(holes, x.hole)}
  elsif map?(x)
    reduce(
      (m, kv) -> assoc(m, kv[0], numbered(kv[1], holes)),
      {},
      map_entries(x)
    )
  else
    x
  end
end

def seat_hole(holes, e)
  n = length(cell_get(holes))
  cell_put(holes, append(cell_get(holes), [e]))
  n
end

def value_or_unit(c, env, e, want)
  if e.nil?
    [nil, UNIT]
  else
    low(c, env, e, want)
  end
end

SUFFIXES = %w[u8 u16 u32 u64 i8 i16 i32 i64 f16 f32 f64]

def number(s, want, negative)
  suffix = find(
    SUFFIXES,
    fn(x)
      ends_with?(s, x) and not (starts_with?(s, "0x") and starts_with?(x, "f"))
    end
  )
  digits = replace(
    if suffix.nil?
      s
    else
      replace_end(s, suffix)
    end,
    "_",
    ""
  )
  t = if suffix != nil
    ty(suffix, [])
  elsif (contains?(digits, ".") or contains?(digits, "e")) and
      not starts_with?(digits, "0x")
    if fraction?(want)
      want
    else
      ty("flit", [])
    end
  elsif int?(want) or fraction?(want)
    want
  else
    LIT
  end
  if fraction?(t)
    x = narrowed(t.n, to_float(digits))
    [
      if negative
        x * -1.0
      else
        x
      end,
      t
    ]
  else
    n = number_bits(digits)
    v = if negative
      wrap_neg(n)
    else
      n
    end
    if known?(t) and t.n != "u64" and not (negative and v == limits("i64")[0])
      l = limits(t.n)
      if v < l[0] or v > l[1]
        refuse("the number #{s} in #{t.n}")
      end
    end
    [v, t]
  end
end

def replace_end(s, suffix)
  join(take(length(chars(s)) - length(chars(suffix)), chars(s)), "")
end

def raw_bytes(x)
  if string?(x)
    text_bytes(x)
  else
    [x]
  end
end

def char(e, want)
  t = if int?(want)
    want
  else
    LIT
  end
  [code_of_bytes(retsu::flat_map(e.bytes, raw_bytes)), t]
end

def text(c, env, e)
  parts = map(
    fn(p)
      if string?(p)
        p
      elsif p.k == :byte
        refuse("a byte in a text")
      else
        v = low(c, env, p, nil)
        if v[1] != nil and v[1].n == "str"
          v[0]
        else
          written_out(c, v)
        end
      end
    end,
    e.parts
  )
  if length(parts) == 0
    ["", STR]
  elsif length(parts) == 1
    [first(parts), STR]
  else
    [call_rt("text-join", [list_of(parts)]), STR]
  end
end

def type_name(t)
  if t.nil?
    "?"
  elsif t[:char] == true
    "char"
  elsif t.n == "lit"
    "i64"
  else
    t.n
  end
end

def read_path(c, env, e, want)
  p = path_of(env, e)
  if p != nil
    static(c, env, e, p, want)
  elsif e.k == :id
    v = get(env, e.n)
    if v[:window] != nil
      low(c, env, v.window, want)
    elsif v.box
      [[sym("cell_get"), v.s], v.t]
    else
      [v.s, v.t]
    end
  else
    field_read(c, low(c, env, e.o, nil), e.n)
  end
end

def field_read(c, o, name)
  if name == "len" and (o[1].nil? or member?(o[1].n, %w[Vec str Map Set]))
    [call_rt("length-of", [o[0]]), U64]
  elsif member?(name, STORES) and o[1] != nil and o[1].n == "Vec"
    [o[0], assoc(o[1], :raw, true)]
  elsif name == "map" and o[1] != nil and o[1].n == "Set"
    x = fresh(c, "k")
    [
      [sym("map"), fun_of([x], [sym("list"), x, nil]), o[0]],
      ty("Map", [arg(o[1], 0), UNIT])
    ]
  elsif member?(name, %w[keys values]) and o[1] != nil and o[1].n == "Map"
    [
      call_rt("map-word", [name, o[0], list_of([])]),
      ty(
        "Vec",
        [
          arg(
            o[1],
            if name == "keys"
              0
            else
              1
            end
          )
        ]
      )
    ]
  else
    [call_rt("field-of", [o[0], name]), field_type(c, o[1], name)]
  end
end

def field_type(c, t, name)
  if t.nil?
    nil
  elsif t.n == "()"
    arg(t, to_int(name))
  else
    d = get(tables(c, :types), t.n)
    if d != nil and d.k == :struct
      f = find(d.fields, (x) -> x.name == name)
      if f.nil?
        refuse("the field `#{name}` of `#{t.n}`")
      end
      settle(c, d.ns, f.type, zip_vars(d.params, t.a))
    end
  end
end

def zip_vars(names, ts)
  base = {"#open" => names}
  reduce(
    fn(m, i)
      if i < length(ts) and ts[i] != nil
        assoc(m, names[i], ts[i])
      else
        m
      end
    end,
    base,
    range(length(names))
  )
end

def static(c, env, e, p, _want)
  ns = ns_of(env)
  const = resolve(c, :consts, ns, p)
  f = resolve(c, :fns, ns, p)
  parts = split(replace(p, "std.", ""), ".")
  if const != nil
    [
      [wanted(c, const)],
      settle(
        c,
        get(tables(c, :consts), const).ns,
        get(tables(c, :consts), const).type,
        {}
      )
    ]
  elsif f != nil
    d = get(tables(c, :fns), f)
    [
      wanted(c, f),
      {
        n: "fn",
        a: map(
          (x) -> settle(c, d.ns, x.type, {"#open" => d.tparams}),
          d.params
        ),
        r: settle(c, d.ns, d.ret, {"#open" => d.tparams})
      }
    ]
  elsif length(parts) == 2 and
      get(INTS, parts[0]) != nil and
      member?(parts[1], %w[MIN MAX])
    l = limits(parts[0])
    [
      if parts[1] == "MIN"
        l[0]
      else
        l[1]
      end,
      ty(parts[0], [])
    ]
  elsif e.k == :field and value_path?(c, env, e.o)
    field_read(c, low(c, env, e.o, nil), e.n)
  elsif e.k == :field
    owner = resolve(c, :types, ns, butlast_name(p))
    built = if owner != nil
      construct(
        c,
        env,
        last(split(p, ".")),
        ty(owner, given_types(c, env, e.o)),
        [],
        nil
      )
    end
    if built.nil?
      refuse("the word `#{p}`")
    end
    built
  else
    refuse("the name `#{p}`")
  end
end

@doc """
number_of: the number an array length says: written, or a constant's; nil when it has to be worked out.
"""
def number_of(c, ns, e)
  full = if e.k == :num
    nil
  elsif e[:n] != nil
    resolve(c, :consts, ns, e.n)
  end
  d = if full != nil
    get(tables(c, :consts), full)
  end
  if e.k == :num
    to_int(replace(e.s, "_", ""))
  elsif d != nil and d[:value] != nil
    number_of(c, d.ns, d.value)
  end
end

def measured(c, env, t)
  looked_into(c, ns_of(env), vars_of(env), t, room)
end

@doc """
of_settled: what `ask` finds of a type whose names are already in full, as `settle` leaves them. It is asked from no namespace: from inside another one, a program's own type could be taken for one the library has under the same name.
"""
def of_settled(c, t, ask)
  looked_into(c, "", {}, t, ask)
end

@doc """
looked_into: what `ask` finds of a type as written in a namespace, `room`, `shape` or `plan`, with the program's declarations at hand.
"""
def looked_into(c, from, vars, t, ask)
  ask(
    fn(ns, name)
      full = resolve(c, :types, ns, name)
      if full != nil
        [full, get(tables(c, :types), full)]
      end
    end,
    fn(ns, e)
      n = number_of(c, ns, e)
      if n.nil?
        missing("the size of an array whose length is worked out")
      end
      n
    end,
    from,
    t,
    vars,
    []
  )
end

def given_types(c, env, e)
  ts = targs_of(e)
  if ts.nil?
    []
  else
    map((t) -> typed(c, env, t), ts)
  end
end

def butlast_name(p)
  join(butlast(split(p, ".")), ".")
end

@doc """
fault_meant: the type a `fail` with a bare variant builds: of the types its function says it fails with, the one that has the variant.
"""
def fault_meant(c, env, e)
  name = if e.k == :variant
    e.n
  elsif e.k == :call and e.f.k == :variant
    e.f.n
  elsif e.k == :make and e.of != nil and e.of.k == :variant
    e.of.n
  end
  if name != nil
    first(
      filter(
        fn(t)
          d = get(tables(c, :types), t.n)
          d != nil and d.k == :enum and variant_of(d, name) != nil
        end,
        map((t) -> typed(c, env, t), value_or(env["#fails"], []))
      )
    )
  end
end

@doc """
construct: a value of the enum `want` names, by its variant: `args` by place, or `fields` by name; nil when the enum has no such variant. With no type to go by, the variant's name must stand in one enum only.
"""
def construct(c, env, name, want, args, fields)
  known = if want != nil
    get(tables(c, :types), want.n)
  end
  owner = if known != nil and known.k == :enum
    want.n
  else
    holders = filter(
      (k) -> variant_of(get(tables(c, :types), k), name) != nil,
      map(first, map_entries(tables(c, :types)))
    )
    near = filter((k) -> starts_with?(k, "#{ns_of(env)}."), holders)
    if length(holders) == 1
      first(holders)
    elsif length(near) == 1
      first(near)
    end
  end
  if owner.nil?
    nil
  else
    d = get(tables(c, :types), owner)
    i = variant_of(d, name)
    if i != nil
      v = d.variants[i]
      vars = zip_vars(
        d.params,
        if want != nil and want.n == owner
          want.a
        else
          []
        end
      )
      built = filled_fields(
        c,
        env,
        d,
        v.fields,
        vars,
        args,
        fields,
        "#{owner}.#{name}",
        nil
      )
      [
        call_rt(
          "made",
          [
            owner,
            name,
            i,
            list_of(map((f) -> f.name, v.fields)),
            list_of(built[0])
          ]
        ),
        ty(owner, map((p) -> get(built[1], p), d.params))
      ]
    end
  end
end

def variant_of(d, name)
  if d.k == :enum
    seat(name, map((v) -> v.name, d.variants))
  end
end

@doc """
filled_fields: the forms for a value's fields in the order they are declared, with the type variables they settle.
"""
def filled_fields(c, env, d, declared, vars, args, fields, what, base)
  if fields.nil? and length(args) > length(declared)
    refuse("#{length(args)} values for `#{what}`")
  end
  reduce(
    fn(acc, i)
      f = declared[i]
      want = settle(c, d.ns, f.type, acc[1])
      given = if fields.nil?
        if i < length(args)
          args[i]
        end
      else
        x = find(fields, (y) -> y.k == :label and y.name == f.name)
        if x != nil
          x.e
        end
      end
      r = if given != nil
        low(c, env, given, want)
      elsif base != nil
        [call_rt("field-of", [base, f.name]), want]
      elsif f.default != nil
        low(c, assoc(env, "#ns", d.ns), f.default, want)
      else
        refuse("`#{what}` without its field `#{f.name}`")
      end
      [append(acc[0], [r[0]]), unify(d.params, f.type, r[1], acc[1])]
    end,
    [[], vars],
    range(length(declared))
  )
end

HELD = %w[std.Vec std.bytes.Bytes]
STORES = %w[items data]

def make(c, env, e, want)
  if e.of.nil?
    if want.nil?
      refuse("a value whose type is not said")
    end
    make_struct(c, env, e, want.n, want)
  elsif e.of.k == :variant
    built = construct(c, env, e.of.n, want, [], e.fields)
    if built.nil?
      refuse("the variant `.#{e.of.n}`")
    end
    built
  else
    p = path_of(env, e.of)
    if p.nil?
      refuse("a value built from an expression")
    end
    full = resolve(c, :types, ns_of(env), p)
    inside = find(e.fields, (f) -> f.k == :label and member?(f.name, STORES))
    if inside != nil and member?(full, HELD)
      ts = given_types(c, env, e)
      r = low(
        c,
        env,
        inside.e,
        either(
          if length(ts) > 0
            vec(first(ts))
          end,
          want
        )
      )
      [
        r[0],
        if r[1].nil?
          want
        else
          dissoc(r[1], :raw)
        end
      ]
    elsif full.nil?
      owner = resolve(c, :types, ns_of(env), butlast_name(p))
      built = if owner != nil
        construct(
          c,
          env,
          last(split(p, ".")),
          if want != nil and want.n == owner
            want
          else
            ty(owner, given_types(c, env, e))
          end,
          [],
          e.fields
        )
      end
      if built.nil?
        refuse("the type `#{p}`")
      end
      built
    else
      ts = given_types(c, env, e)
      make_struct(
        c,
        env,
        e,
        full,
        if length(ts) > 0
          ty(full, ts)
        else
          want
        end
      )
    end
  end
end

@doc """
keeps_a_cell?: whether a struct is one value that Blood writes in place through a shared reference (`@interior_mut`), so its value is held in a cell.
"""
def keeps_a_cell?(d)
  written(d, "interior_mut") != nil and length(d.fields) == 1
end

def make_struct(c, env, e, full, want)
  d = get(tables(c, :types), full)
  if d.nil? or d.k != :struct
    refuse("a value of `#{full}`")
  end
  vars = zip_vars(
    d.params,
    if want != nil and want.n == full
      want.a
    else
      []
    end
  )
  spread = find(e.fields, (f) -> f.k == :spread)
  names = map((f) -> f.name, d.fields)
  stray = find(e.fields, (f) -> f.k == :label and not member?(f.name, names))
  if stray != nil
    refuse("the field `#{stray.name}` of `#{full}`")
  end
  base = if spread != nil
    fresh(c, "base")
  end
  r = filled_fields(c, env, d, d.fields, vars, [], e.fields, full, base)
  held = if keeps_a_cell?(d)
    [call_rt("atomic-word", ["atomic_new", list_of([]), list_of(r[0])])]
  else
    r[0]
  end
  form = call_rt(
    "made",
    [
      full,
      nil,
      if keeps_a_cell?(d)
        IN_PLACE
      else
        0
      end,
      list_of(names),
      list_of(held)
    ]
  )
  t = ty(full, map((p) -> get(r[1], p), d.params))
  if spread.nil?
    [form, t]
  else
    [let_in(base, low(c, env, spread.e, t)[0], form), t]
  end
end

def list_literal(c, env, e, want)
  elem = arg(want, 0)
  r = reduce(
    fn(acc, x)
      if x.k == :spread
        v = low(c, env, x.e, want)
        [append(acc[0], [v[0]]), either(acc[1], arg(v[1], 0))]
      else
        v = low(c, env, x, either(elem, acc[1]))
        [append(acc[0], [list_of([v[0]])]), either(acc[1], v[1])]
      end
    end,
    [[], nil],
    e.xs
  )
  t = either(elem, r[1])
  form = if any?((x) -> x.k == :spread, e.xs)
    cons(sym("append"), r[0])
  else
    list_of(map((x) -> x[1], r[0]))
  end
  [
    form,
    if want != nil and member?(want.n, %w[Vec Set])
      ty(want.n, [t])
    else
      vec(t)
    end
  ]
end

def tuple(c, env, e, want)
  if length(e.xs) == 0
    [nil, UNIT]
  else
    xs = map((i) -> low(c, env, e.xs[i], arg(want, i)), range(length(e.xs)))
    [list_of(map(first, xs)), ty("()", map(last, xs))]
  end
end

def bounds(c, env, r)
  from = if r.l.nil?
    0
  else
    low(c, env, r.l, U64)[0]
  end
  to = if r.r != nil
    low(c, env, r.r, U64)[0]
  end
  [
    from,
    if r.closed
      [sym("+"), to, 1]
    else
      to
    end
  ]
end

def index(c, env, e)
  if place?(env, e.o) and calls?(e.i)
    early = settled(c, env, e)
    r = index_now(c, env, early[1])
    [let_all(early[0], r[0]), r[1]]
  else
    index_now(c, env, e)
  end
end

@doc """
calls?: whether an expression makes a call or a store, so its place in the order of a statement can be seen.

    [calls?({k: :set, l: {k: :id, n: "a"}}), calls?({k: :id, n: "a"})] #=> [true, false]
"""
def calls?(e)
  if map?(e)
    e[:k] == :call or e[:k] == :set or any?((p) -> calls?(p[1]), map_entries(e))
  elsif list?(e)
    any?(calls?, e)
  else
    false
  end
end

def let_all(pairs, form)
  reduce((f, p) -> let_in(p[0], p[1], f), form, reverse(pairs))
end

@doc """
settled: a place whose positions that make calls are worked out first, each once: the pairs to bind, outermost first, and the place that reads them.
"""
def settled(c, env, e)
  if e.k == :index
    o = settled(c, env, e.o)
    i = if not calls?(e.i)
      [[], e.i]
    elsif e.i.k == :range
      l = early(c, env, e.i.l)
      r = early(c, env, e.i.r)
      [append(l[0], r[0]), assoc(assoc(e.i, :l, l[1]), :r, r[1])]
    else
      early(c, env, e.i)
    end
    [append(o[0], i[0]), assoc(assoc(e, :o, o[1]), :i, i[1])]
  elsif e.k == :field
    o = settled(c, env, e.o)
    [o[0], assoc(e, :o, o[1])]
  else
    [[], e]
  end
end

def early(c, env, e)
  if e.nil?
    [[], nil]
  else
    s = fresh(c, "at")
    r = low(c, env, e, U64)
    [[[s, r[0]]], {k: :low, r: [s, r[1]]}]
  end
end

@doc """
arena?: whether a type is Blood's arena, whose items its own id counts.

    [arena?({n: "std.arena.Arena", a: []}), arena?({n: "Vec", a: []}), arena?(nil)] #=> [true, false, false]
"""
def arena?(t)
  t != nil and t.n == "std.arena.Arena"
end

@doc """
arena_slot: an arena's place by id, as the place in its items the id's own number names.
"""
def arena_slot(e)
  {
    k: :index,
    o: {k: :field, o: e.o, n: "items"},
    i: {k: :field, o: e.i, n: "raw"}
  }
end

def index_now(c, env, e)
  o = low(c, env, e.o, nil)
  if arena?(o[1])
    index_now(c, env, arena_slot(assoc(e, :o, {k: :low, r: o})))
  elsif e.i.k == :range
    [call_rt("cut", cons(o[0], bounds(c, env, e.i))), o[1]]
  else
    [item_step(c, o[0], low(c, env, e.i, U64)[0]), arg(o[1], 0)]
  end
end

def comprehension(c, env, e, want)
  s = iterated(c, env, e.source)
  x = fresh(c, "x")
  p = pattern(c, env, e.pattern, x, s[1])
  env2 = bound(env, p.binds)
  body = low(c, env2, e.x, arg(want, 0))
  each = fun_of([x], wrapped(p.binds, body[0]))
  keep = if e.guard != nil
    fun_of([x], wrapped(p.binds, holding(c, env2, e.guard, (_) -> true, false)))
  end
  full = if own_tasks?(c)
    call_rt("gathered", [s[0], keep, each])
  elsif keep.nil?
    [sym("map"), each, s[0]]
  else
    [sym("map"), each, [sym("filter"), keep, s[0]]]
  end
  [full, vec(body[1])]
end

NAMES = {"+" => "add", "-" => "sub", "*" => "mul", "/" => "div", "%" => "rem"}

def binary(c, env, e, want)
  op = e.op
  if op == "&&" or op == "||"
    form = if op == "&&"
      holding(c, env, e, (_) -> true, false)
    else
      if_of(low(c, env, e.l, BOOL)[0], true, low(c, env, e.r, BOOL)[0])
    end
    [form, BOOL]
  elsif op == "??"
    cell_put(c.fallible, false)
    l = low(
      c,
      env,
      e.l,
      if want != nil and not may_fail?(e.l)
        option_type(want)
      end
    )
    fallible = cell_get(c.fallible)
    inner = if optional?(l[1]) and not fallible
      arg(l[1], 0)
    else
      l[1]
    end
    r = low(c, env, e.r, either(want, inner))
    [
      if optional?(l[1]) and not fallible
        call_rt("held-or", [l[0], thunk(r[0]), true])
      else
        call_rt("or-else", [thunk(l[0]), thunk(r[0]), l[1].nil?])
      end,
      either(inner, r[1])
    ]
  else
    compares = member?(op, %w[== != < <= > >=])
    shifts = op == "<<" or op == ">>"
    asked = if not compares and (int?(want) or fraction?(want))
      want
    end
    l1 = low(c, env, e.l, asked)
    r1 = low(
      c,
      env,
      e.r,
      if shifts
        U64
      else
        either(l1[1], asked)
      end
    )
    l = if not shifts and not known?(l1[1]) and known?(r1[1])
      low(c, env, e.l, r1[1])
    else
      l1
    end
    t = if shifts
      l[1]
    else
      either(l[1], r1[1])
    end
    operate(c, op, l[0], r1[0], t)
  end
end

def may_fail?(e)
  e.k == :call or e.k == :ask
end

def machine_type(c, t)
  if t.nil?
    cell_put(c.guesses, cell_get(c.guesses) + 1)
    "i64"
  elsif t.n == "lit"
    "i64"
  else
    t.n
  end
end

@doc """
another_rule?: whether the function under a name comes from a trait other than the one that was asked.
"""
def another_rule?(c, f, trait)
  from = get(tables(c, :fns), f)[:gives]
  from != nil and from != trait
end

RULED = {"eq" => "std.Eq", "cmp" => "std.Ord", "show" => "std.Show"}

@doc """
own_rule: the name of the function a program gives a type for being equal, in order or written out; another trait's function of that name is not it.
"""
def own_rule(c, t, name)
  if own_word(c, t, name) != nil
    f = given_by(c, "#{t.n}.#{name}", get(RULED, name))
    if not another_rule?(c, f, get(RULED, name))
      f
    end
  end
end

def own_word(c, t, name)
  if t != nil and
      user_type?(t) and
      get(tables(c, :types), t.n) != nil and
      holds?(c, :fns, "#{t.n}.#{name}")
    get(tables(c, :fns), "#{t.n}.#{name}")
  end
end

@doc """
wrapped_step: a wrapping add, sub or mul of a machine type, as the machine's own step and the mask of the type's size.
"""
def wrapped_step(n, op, a, b)
  spec = get(INTS, n)
  step = [sym("wrapping_#{op}"), a, b]
  if spec[0] == 64
    step
  elsif spec[1]
    call_rt("fit", [spec[0], true, step])
  else
    [sym("bit_and"), step, shift_left(1, spec[0]) - 1]
  end
end

@doc """
number_step: a word of a number type, `wrapping_add`, `wrapping_sub` and `wrapping_mul` as one step.
"""
def number_step(n, name, x, more)
  op = after_first(name, "_")
  if starts_with?(name, "wrapping_") and
      member?(op, %w[add sub mul]) and
      get(INTS, n) != nil
    wrapped_step(n, op, x, first(more))
  else
    call_rt("number-word", [n, name, x, list_of(more)])
  end
end

@doc """
sameness: the rule a program gives for when two values of a type are equal, as a form that is a function, or nil when they are equal field by field.
"""
def sameness(c, t)
  same_as(c, t, [])
end

def same_as(c, t, seen)
  if t.nil? or member?(type_text(t), seen)
    nil
  elsif own_rule(c, t, "eq") != nil
    wanted(c, own_rule(c, t, "eq"))
  elsif t.n == "Map" or t.n == "Set"
    if length(seen) > 0
      sym("rt-same-members")
    end
  elsif t.n == "Vec" and length(value_or(t.a, [])) > 0
    inner = same_as(c, first(t.a), cons(type_text(t), seen))
    if inner != nil
      ruled_by(c, "same-lists", inner)
    end
  else
    inside = cons(type_text(t), seen)
    ruled_parts(
      c,
      parts_of(c, t),
      (x) -> same_as(c, x, inside),
      "same-in",
      sym("equal?")
    )
  end
end

@doc """
parts_of: the types of the parts of a type, one list for each of its variants, when it is compared part by part: a tuple, an option, or a type a program declares.
"""
def parts_of(c, t)
  if t.n == "()"
    [value_or(t.a, [])]
  elsif t.n == "std.Option"
    [t.a, t.a]
  elsif user_type?(t) and get(tables(c, :types), t.n) != nil
    d = get(tables(c, :types), t.n)
    vars = zip_vars(d.params, t.a)
    map(
      (fields) -> map((f) -> settle(c, d.ns, f.type, vars), fields),
      if d.k == :enum
        map((v) -> v.fields, d.variants)
      else
        [d.fields]
      end
    )
  else
    []
  end
end

@doc """
ranking: how two values of a type are ordered when it is not number by number and part by part as blue holds them, as a form that is a function; nil when it is. An unsigned number of 64 bits is one, and a type whose `cmp` a program wrote.
"""
def ranking(c, t)
  ranked(c, t, [])
end

@doc """
in_order: the `std.Ordering` of two lowered values of a type.
"""
def in_order(c, t, xs)
  f = ranking(c, t)
  if f.nil?
    call_rt("ordered", xs)
  else
    call_rt("ordering", [cons(f, xs)])
  end
end

def ranked(c, t, seen)
  if t.nil? or member?(type_text(t), seen)
    nil
  elsif t.n == "u64"
    sym("rt-order-u64")
  elsif own_rule(c, t, "cmp") != nil
    a = fresh(c, "a")
    b = fresh(c, "b")
    fun_of([a, b], call_rt("rank", [[wanted(c, own_rule(c, t, "cmp")), a, b]]))
  elsif t.n == "Vec" and length(value_or(t.a, [])) > 0
    inner = ranked(c, first(t.a), seen)
    if inner != nil
      ruled_by(c, "order-each", inner)
    end
  else
    inside = if user_type?(t)
      cons(type_text(t), seen)
    else
      seen
    end
    ruled_parts(
      c,
      if not user_type?(t) or derived?(c, t.n, "std.Ord")
        parts_of(c, t)
      else
        []
      end,
      (x) -> ranked(c, x, inside),
      "order-in",
      sym("rt-order-of")
    )
  end
end

@doc """
ruled_parts: the rule of a type compared part by part, as `word` over one rule for each part, or nil when `plain` serves for all of them.
"""
def ruled_parts(c, variants, rule_of, word, plain)
  fs = map((ts) -> map(rule_of, ts), variants)
  if any?((row) -> any?((f) -> f != nil, row), fs)
    ruled_by(
      c,
      word,
      list_of(map((row) -> list_of(map((f) -> value_or(f, plain), row)), fs))
    )
  end
end

def ruled_by(c, word, rule)
  a = fresh(c, "a")
  b = fresh(c, "b")
  fun_of([a, b], call_rt(word, [rule, a, b]))
end

@doc """
says_itself?: whether a type, or a type inside it, has a `Show` a program wrote.
"""
def says_itself?(c, t, seen)
  if t.nil? or member?(type_text(t), seen)
    false
  elsif t.n == "Map" or
      own_rule(c, t, "show") != nil or
      t.n == "()" and length(value_or(t.a, [])) > 0
    true
  elsif member?(t.n, %w[Vec () std.Option std.Result])
    any?((x) -> says_itself?(c, x, seen), value_or(t.a, []))
  elsif user_type?(t) and derived?(c, t.n, "std.Show")
    d = get(tables(c, :types), t.n)
    vars = zip_vars(d.params, t.a)
    inside = cons(type_text(t), seen)
    fields = if d.k == :enum
      retsu::flat_map(d.variants, (v) -> v.fields)
    else
      d.fields
    end
    any?((f) -> says_itself?(c, settle(c, d.ns, f.type, vars), inside), fields)
  else
    false
  end
end

@doc """
display: how a type whose `Show` a program wrote, or that holds one, is written out, as a form that is a function; nil when every value of it is written field by field.
"""
def display(c, t)
  if not says_itself?(c, t, [])
    nil
  elsif member?(t.n, %w[Vec Map std.Option std.Result ()])
    x = fresh(c, "x")
    fs = map(
      fn(a)
        inner = display(c, a)
        if inner.nil?
          y = fresh(c, "y")
          fun_of([y], call_rt("text-of", [type_name(a), y]))
        else
          inner
        end
      end,
      t.a
    )
    fun_of([x], call_rt("shown-in", [t.n, list_of(fs), x]))
  else
    said = "#{t.n}.show"
    if get(tables(c, :fns), said).nil?
      derived_fn?(c, t.n, "show")
    end
    name = given_by(c, said, "std.Show")
    d = get(tables(c, :fns), name)
    vars = unify(
      d.tparams,
      self_type(d, first(d.params).type),
      t,
      self_bound(d, {"#open" => d.tparams}, c)
    )
    x = fresh(c, "x")
    fun_of([x], call_rt("shown-by", [wanted_at(c, name, vars), x]))
  end
end

def written_out(c, v)
  f = display(c, v[1])
  if f.nil?
    call_rt("text-of", [type_name(v[1]), v[0]])
  else
    [f, v[0]]
  end
end

SEEKS = {
  "Vec" => %w[contains index_of],
  "Set" => %w[contains insert remove index_of],
  "Map" => %w[
    contains
    contains_key
    has
    get
    lookup
    get_cloned
    insert
    remove
    index_of_slice_opt
  ]
}

@doc """
kept_word: one word of a list, a set or a map, told the rule its items are compared by when a program gives one.
"""
def kept_word(c, t, kind, name, x, args)
  f = if t != nil and
      get(SEEKS, t.n) != nil and
      member?(name, get(SEEKS, t.n)) and
      length(t.a) > 0
    sameness(c, first(t.a))
  end
  order = if kind == "list-edit" and name == "sort" and length(t.a) > 0
    ranking(c, first(t.a))
  end
  if order != nil
    call_rt(kind, [name, x, list_of([order])])
  elsif f.nil?
    call_rt(kind, [name, x, args])
  else
    call_rt("kept-by", [f, sym("rt-#{kind}"), name, x, args])
  end
end

@doc """
operate: one binary operator on two lowered values of type `t`, exact to that type's size.
"""
def operate(c, op, a, b, t)
  if t != nil and t.n == "simd"
    [
      call_rt("lanes", [op, type_name(first(t.a)), cell_get(c.wraps), a, b]),
      if member?(op, %w[== != < <= > >=])
        ty("simd", [BOOL, t.a[1]])
      else
        t
      end
    ]
  elsif op == "==" or op == "!="
    f = sameness(c, t)
    inner = if t != nil and t.n == "Set" and length(t.a) > 0
      sameness(c, first(t.a))
    end
    same = if inner != nil
      call_rt("kept-by", [inner, sym("rt-same-sets"), "eq", a, list_of([b])])
    elsif t != nil and member?(t.n, %w[Map Set])
      call_rt("same-members", [a, b])
    elsif f.nil?
      [sym("equal?"), a, b]
    else
      [f, a, b]
    end
    [
      if op == "=="
        same
      else
        [sym("not"), same]
      end,
      BOOL
    ]
  elsif member?(op, %w[< <= > >=])
    [compared(c, op, a, b, t), BOOL]
  elsif t != nil and t.n == "bool" and member?(op, %w[& | ^])
    [call_rt("both", [op, a, b]), BOOL]
  elsif fraction?(t) and t.n != "f64" and t.n != "flit"
    [call_rt("narrowed", [t.n, operate(c, op, a, b, ty("f64", []))[0]]), t]
  elsif fraction?(t)
    [
      if op == "%"
        call_rt("float-rem", [a, b])
      elsif op == "/"
        call_rt("float-div", [a, b])
      else
        [sym(op), a, b]
      end,
      t
    ]
  else
    n = machine_type(c, t)
    spec = get(INTS, n)
    if spec.nil?
      refuse("`#{op}` on #{n}")
    end
    l = limits(n)
    form = if member?(op, %w[& | ^])
      [
        sym(get({"&" => "bit_and", "|" => "bit_or", "^" => "bit_xor"}, op)),
        a,
        b
      ]
    elsif op == "<<"
      call_rt("shl", [spec[0], spec[1], a, b])
    elsif op == ">>"
      call_rt("shr", [spec[0], spec[1], a, b])
    elsif cell_get(c.wraps) and op != "/" and op != "%"
      wrapped_step(n, get(NAMES, op), a, b)
    elsif n == "u64" and member?(op, %w[+ - *])
      whole_step(c, op, a, b)
    elsif n == "u64"
      call_rt("#{get(NAMES, op)}-u64", [a, b])
    elsif op == "%"
      call_rt("rem-in", [a, b])
    elsif member?(op, %w[+ - *]) and (spec[0] < 64 or op != "*")
      held_step(c, op, spec[0], l, a, b)
    else
      call_rt("#{get(NAMES, op)}-in", [l[0], l[1], a, b])
    end
    [form, t]
  end
end

@doc """
once: a step built on two values that are each worked out once: a value that is more than a name or a number gets a name first.
"""
def once(c, a, b, build)
  held_as(c, a, (x) -> held_as(c, b, (y) -> build(x, y)))
end

def held_as(c, form, build)
  if list?(form)
    s = fresh(c, "n")
    let_in(s, form, build(s))
  else
    build(form)
  end
end

@doc """
small: the test that a value lies from 0 to below `top`, or from 0 when `top` is nil; nil when it is a number that does.
"""
def small(x, top)
  if integer?(x) and x >= 0 and (top.nil? or x < top)
    nil
  elsif top.nil?
    [sym(">="), x, 0]
  else
    if_of([sym(">="), x, 0], [sym("<"), x, top], false)
  end
end

def when_all(tests, yes, no)
  reduce(
    (form, t) -> if_of(t, form, no),
    yes,
    reverse(filter((t) -> not t.nil?, tests))
  )
end

@doc """
whole_step: one step on two `u64`: in place for the numbers most programs count with, and by the exact word for the rest.
"""
def whole_step(c, op, a, b)
  slow = "#{get(NAMES, op)}-u64"
  once(
    c,
    a,
    b,
    fn(x, y)
      exact = call_rt(slow, [x, y])
      if op == "+"
        when_all(
          [small(x, nil), small(y, nil)],
          [sym("wrapping_add"), x, y],
          exact
        )
      elsif op == "-"
        when_all([small(y, nil), [sym(">="), x, y]], [sym("-"), x, y], exact)
      else
        when_all(
          [small(x, 2_147_483_648), small(y, 2_147_483_648)],
          [sym("*"), x, y],
          exact
        )
      end
    end
  )
end

@doc """
item_step: an element read in place; past the end the exact word says so.
"""
def item_step(c, xs, i)
  once(
    c,
    xs,
    i,
    fn(x, y)
      v = fresh(c, "at")
      let_in(
        v,
        [sym("nth"), y, x],
        if_of([sym("nil?"), v], call_rt("item-at", [x, y]), v)
      )
    end
  )
end

def below_step(c, a, b)
  once(
    c,
    a,
    b,
    fn(x, y)
      when_all(
        [small(x, nil), small(y, nil)],
        [sym("<"), x, y],
        call_rt("below", [x, y])
      )
    end
  )
end

@doc """
held_step: one step on two numbers of a type narrower than 64 bits, or a sum of two `i64`, checked in place against the type's limits; the exact word says what went wrong.
"""
def held_step(c, op, bits, l, a, b)
  once(
    c,
    a,
    b,
    fn(x, y)
      r = fresh(c, "r")
      exact = call_rt("#{get(NAMES, op)}-in", [l[0], l[1], x, y])
      if bits < 64
        let_in(
          r,
          [sym(op), x, y],
          when_all([[sym("<="), l[0], r], [sym("<="), r, l[1]]], r, exact)
        )
      else
        let_in(
          r,
          [sym("wrapping_#{get(NAMES, op)}"), x, y],
          if_of(
            [
              sym("equal?"),
              if op == "+"
                [sym("<"), r, x]
              else
                [sym(">"), r, x]
              end,
              [sym("<"), y, 0]
            ],
            r,
            exact
          )
        )
      end
    end
  )
end

@doc """
count_walk: a loop over a range that nothing leaves early, as a plain `while`.
"""
def count_walk(c, ends, x, body)
  i = fresh(c, "i")
  stop = fresh(c, "stop")
  [
    sym("let*"),
    [[i, ends[0]], [stop, call_rt("stop-of", [i, ends[1], ends[2]])]],
    [
      sym("while"),
      [sym("<"), i, stop],
      let_in(x, i, body),
      [sym("set!"), i, [sym("+"), i, 1]]
    ],
    nil
  ]
end

def compared(c, op, a, b, t)
  if t != nil and t.n == "u64"
    if op == "<"
      below_step(c, a, b)
    elsif op == ">"
      below_step(c, b, a)
    elsif op == "<="
      [sym("not"), below_step(c, b, a)]
    else
      [sym("not"), below_step(c, a, b)]
    end
  elsif int?(t) or fraction?(t) or t != nil and t.n == "lit"
    [sym(op), a, b]
  else
    [sym(op), [value_or(ranking(c, t), sym("rt-order-of")), a, b], 0]
  end
end

def unary(c, env, e, want)
  if e.op == "!"
    v = low(c, env, e.e, BOOL)
    if v[1] != nil and v[1].n == "simd"
      [call_rt("flipped", ["bool", v[0]]), v[1]]
    else
      [[sym("not"), v[0]], BOOL]
    end
  elsif e.op == "-" and e.e.k == :num
    number(e.e.s, want, true)
  else
    v = low(c, env, e.e, want)
    if v[1] != nil and v[1].n == "simd"
      t = type_name(first(v[1].a))
      if e.op == "~"
        [call_rt("flipped", [t, v[0]]), v[1]]
      else
        [
          call_rt(
            "lanes",
            [
              "*",
              t,
              cell_get(c.wraps),
              v[0],
              if fraction?(first(v[1].a))
                -1.0
              else
                -1
              end
            ]
          ),
          v[1]
        ]
      end
    elsif fraction?(v[1])
      [[sym("*"), v[0], -1.0], v[1]]
    else
      n = machine_type(c, v[1])
      spec = get(INTS, n)
      if spec.nil?
        refuse("`#{e.op}` on #{n}")
      end
      if e.op == "~"
        [call_rt("flip-bits", [spec[0], spec[1], v[0]]), v[1]]
      elsif cell_get(c.wraps)
        [call_rt("wrapping", [n, "neg", v[0], 0]), v[1]]
      else
        l = limits(n)
        [call_rt("neg-in", [l[0], l[1], v[0]]), v[1]]
      end
    end
  end
end

def assign(c, env, e)
  if e.op == "=" and e.l.k == :id and e.l.n == "_"
    low(c, env, e.r, nil)[0]
  else
    place = settled(c, env, e.l)
    l = place[1]
    old = low(c, env, l, nil)
    v = if e.op == "="
      low(c, env, e.r, old[1])[0]
    else
      nth(
        0,
        binary(
          c,
          env,
          {k: :bin, op: replace_end(e.op, "="), l:, r: e.r},
          old[1]
        )
      )
    end
    let_all(
      place[0],
      if l.k != :id and calls?(e.r)
        s = fresh(c, "v")
        let_in(s, v, put_place(c, env, l, s))
      else
        put_place(c, env, l, v)
      end
    )
  end
end

@doc """
put_place: the form that stores `v` where `e` names: a local, a field of one, or an element of one.
"""
def list_typed?(t)
  t != nil and t.n == "Vec"
end

def put_place(c, env, e, v)
  if e.k == :window
    put_place(
      c,
      e.env,
      e.o,
      call_rt("splice", [low(c, e.env, e.o, nil)[0], e.from, e.to, v])
    )
  elsif e.k == :either
    held = fresh(c, "put")
    let_in(
      held,
      v,
      if_of(e.picks, put_place(c, env, e.a, held), put_place(c, env, e.b, held))
    )
  elsif e.k == :values
    put_place(
      c,
      env,
      e.o,
      call_rt("with-values", [low(c, env, e.o, nil)[0], v])
    )
  elsif e.k == :call and window_of(c, env, e) != nil
    put_place(c, env, window_of(c, env, e), v)
  elsif e.k == :low
    put_place(c, env, e.of, v)
  elsif e.k == :paren or e.k == :mut
    put_place(c, env, e.e, v)
  elsif e.k == :id
    x = get(env, e.n)
    if x.nil?
      refuse("a store to `#{e.n}`")
    end
    if x[:window] != nil
      put_place(c, env, x.window, v)
    elsif x[:views] != nil
      begin_of(
        cons(
          [sym("set!"), x.s, v],
          map((kv) -> shown_again(c, x.views, kv, x.s), x.views.of)
        )
      )
    elsif x.box
      [sym("cell_put"), x.s, v]
    else
      [sym("set!"), x.s, v]
    end
  elsif e.k == :field and
      path_of(env, e).nil? and
      member?(e.n, STORES) and
      list_typed?(low(c, env, e.o, nil)[1])
    put_place(c, env, e.o, v)
  elsif e.k == :field and viewed(env, e) != nil
    x = get(env, e.o.n)
    place = viewed(env, e)
    begin_of(
      [
        [sym("set!"), x.s, call_rt("with-field", [x.s, e.n, v])],
        shown_again(c, x.views, [e.n, place], x.s)
      ]
    )
  elsif e.k == :field and path_of(env, e).nil?
    put_place(
      c,
      env,
      e.o,
      call_rt("with-field", [low(c, env, e.o, nil)[0], e.n, v])
    )
  elsif e.k == :index and arena?(low(c, env, e.o, nil)[1])
    put_place(c, env, arena_slot(e), v)
  elsif e.k == :index and e.i.k != :range
    put_place(
      c,
      env,
      e.o,
      call_rt(
        "with-index",
        [low(c, env, e.o, nil)[0], low(c, env, e.i, U64)[0], v]
      )
    )
  elsif e.k == :index
    o = low(c, env, e.o, nil)
    put_place(
      c,
      env,
      e.o,
      call_rt("splice", append([o[0]], append(bounds(c, env, e.i), [v])))
    )
  else
    refuse("a store to that place")
  end
end

@doc """
shown_again: the store that puts what a field of a value of writable slices holds back where the slice was cut.
"""
def shown_again(c, views, row, s)
  now = call_rt("field-of", [s, row[0]])
  cut? = row[1].k == :window or row[1].k == :id
  put_place(
    c,
    views.env,
    row[1],
    if cut?
      now
    else
      call_rt("over-start", [low(c, views.env, row[1], nil)[0], now])
    end
  )
end

@doc """
viewed: the place a field of a value of writable slices shows, or nil.
"""
def viewed(env, e)
  if e.o.k == :id and get(env, e.o.n) != nil
    views = get(env, e.o.n)[:views]
    row = if views != nil
      find(views.of, (kv) -> kv[0] == e.n)
    end
    if row != nil
      row[1]
    end
  end
end

def place?(env, e)
  if e.k == :low
    e[:of] != nil and place?(env, e.of)
  elsif e.k == :paren or e.k == :mut
    place?(env, e.e)
  elsif e.k == :window or e.k == :either
    true
  elsif e.k == :call
    window_parts(env, e) != nil and place?(env, first(window_parts(env, e)))
  elsif e.k == :id
    get(env, e.n) != nil
  elsif member?(e.k, %i[field index values])
    place?(env, e.o)
  else
    false
  end
end

@doc """
lent: a call whose arguments include places it may write: each goes in as a cell, and what the cell holds after goes back, whether the call returns or fails.
"""
def lent(c, env, build, places)
  cells = map((_) -> fresh(c, "lent"), places)
  form = build(cells)
  reduce(
    fn(acc, i)
      e = places[i]
      s = cells[i]
      if direct?(env, e)
        let_in(s, get(env, e.n).s, acc)
      elsif place?(env, e)
        let_in(
          s,
          [sym("cell"), low(c, env, e, nil)[0]],
          call_rt(
            "after",
            [thunk(acc), thunk(put_place(c, env, e, [sym("cell_get"), s]))]
          )
        )
      else
        lent_made(c, env, e, s, acc)
      end
    end,
    form,
    range(length(places))
  )
end

def direct?(env, e)
  e.k == :id and get(env, e.n) != nil and get(env, e.n).box
end

def bare(e)
  if e.k == :mut or e.k == :paren
    bare(e.e)
  else
    e
  end
end

@doc """
passed: the call `build` makes of its arguments. An argument that writes what another one lends is worked out before the loan, as a quote is before an argument that reads the builder it grows.
"""
def passed(c, env, args, wants, modes, build)
  worked_first(
    c,
    env,
    args,
    wants,
    (xs, i) -> before_loans?(xs, modes, i),
    (xs) -> passed_plain(c, env, xs, wants, modes, build)
  )
end

@doc """
worked_first: the form `build` makes of the arguments, with each one `early` picks worked out and bound before it.
"""
def worked_first(c, env, args, wants, early, build)
  i = find(range(length(args)), (k) -> early(args, k))
  if i.nil?
    build(args)
  else
    r = low(
      c,
      env,
      args[i],
      if i < length(wants) and args[i].k != :quote
        wants[i]
      end
    )
    s = fresh(c, "q")
    held = yuketsu::miyaku::with_index(args, i, {k: :low, r: [s, r[1]]})
    let_in(s, r[0], worked_first(c, env, held, wants, early, build))
  end
end

def lends?(args, modes, i)
  args[i].k == :mut or i < length(modes) and modes[i] == "mut"
end

@doc """
before_loans?: whether the argument at `i` is worked out before the others are lent: a quote, or one that writes a name another argument lends.

    before_loans?([{k: :num, s: "1"}], [], 0) #=> false
"""
def before_loans?(args, modes, i)
  if args[i].k == :quote
    i > 0
  elsif lends?(args, modes, i)
    false
  else
    any?(
      fn(j)
        j != i and lends?(args, modes, j) and writes_root?(args[j], args[i])
      end,
      range(length(args))
    )
  end
end

@doc """
writes_root?: whether working out an argument may write the name a place starts at. A closure runs later, so it does not.
"""
def writes_root?(place, arg)
  name = root_name(bare(place))
  e = if arg.k == :low
    arg[:was]
  else
    arg
  end
  name != nil and
    e != nil and
    not member?(e.k, %i[closure id num str bool]) and
    stored_to?(name, e)
end

def root_name(e)
  if member?(e.k, %i[field index])
    root_name(e.o)
  elsif e.k == :paren
    root_name(e.e)
  elsif e.k == :low and e[:of] != nil
    root_name(e.of)
  elsif e.k == :id
    e.n
  end
end

@doc """
passed_plain: a call form built from its arguments, each lowered for its parameter, with the ones lent for writing.
"""
def passed_plain(c, env, args, wants, modes, build)
  at = filter((i) -> lends?(args, modes, i), range(length(args)))
  lent(
    c,
    env,
    fn(cells)
      build(
        map(
          fn(i)
            k = seat(i, at)
            if k != nil
              cells[k]
            else
              nth(
                0,
                low(
                  c,
                  env,
                  args[i],
                  if i < length(wants)
                    wants[i]
                  end
                )
              )
            end
          end,
          range(length(args))
        )
      )
    end,
    map((i) -> bare(args[i]), at)
  )
end

def call(c, env, e, want)
  p = path_of(env, e.f)
  if p != nil
    o = if contains?(p, ".")
      operation(c, env, p)
    end
    f = if o.nil?
      resolve(c, :fns, ns_of(env), p)
    end
    tf = if o.nil? and f.nil? and contains?(p, ".")
      static_fn(c, env, e, p, want)
    end
    hoped = if want.nil? and
        f != nil and
        not blues_own?(c, f) and
        fails?(get(tables(c, :fns), f))
      e[:asked]
    else
      want
    end
    if o != nil
      perform(c, env, e, o)
    elsif tf.nil? and f.nil? and output_fn(c, env, p) != nil
      user_call(c, env, output_fn(c, env, p), e.args, [], want)
    elsif tf != nil and tf.word.nil?
      default_of(c, env, tf.type)
    elsif tf != nil
      user_call(
        c,
        env,
        tf.word,
        e.args,
        self_types(c, tf, targs_types(c, env, e)),
        want
      )
    elsif f.nil? and e.f.k == :field and value_path?(c, env, e.f.o)
      method(c, env, e, want)
    elsif f.nil? or blues_own?(c, f)
      known_call(
        c,
        env,
        e,
        if f.nil?
          p
        else
          f
        end,
        want
      )
    elsif member?(f, %w[std.mem.size_of std.mem.align_of]) and
        targs_of(e) != nil
      r = measured(c, env, first(targs_of(e)))
      [
        if f == "std.mem.size_of"
          r.size
        else
          r.align
        end,
        ty("u64", [])
      ]
    else
      user_call(c, env, f, e.args, asked_types(c, env, e, p, f), hoped)
    end
  elsif e.f.k == :variant
    built = construct(c, env, e.f.n, want, e.args, nil)
    if built.nil?
      refuse("the variant `.#{e.f.n}`")
    end
    built
  elsif e.f.k == :field
    method(c, env, e, want)
  else
    f = low(c, env, e.f, nil)
    ts = if f[1] != nil and f[1].n == "fn"
      f[1].a
    else
      []
    end
    form = passed(c, env, e.args, ts, [], (xs) -> cons(f[0], xs))
    cell_put(c.fallible, f[1] != nil and f[1][:fails] == true)
    [
      form,
      if f[1] != nil and f[1].n == "fn"
        f[1].r
      end
    ]
  end
end

@doc """
asked_types: the types a call names: after its own name, or before it where a trait's word is asked of a type.
"""
def asked_types(c, env, e, p, f)
  given = given_types(c, env, e)
  owner = if e.f.k == :field
    targs_of(e.f.o)
  end
  if length(given) == 0 and
      owner != nil and
      length(owner) > 0 and
      get(tables(c, :fns), f)[:self] != nil
    t = type_asked(c, env, e, p)
    if t.nil?
      given
    else
      self_types(c, {word: f, type: t}, given)
    end
  else
    given
  end
end

@doc """
self_types: the type arguments of a method called through its trait, read from the type that has it.
"""
def self_types(c, tf, given)
  d = get(tables(c, :fns), tf.word)
  v = if d[:self] != nil and length(d.tparams) > 0
    unify(d.tparams, d.self, tf.type, {})
  end
  bound = if v.nil?
    []
  else
    filter(known?, map((q) -> get(v, q), d.tparams))
  end
  if length(bound) > 0 and length(bound) == length(d.tparams)
    bound
  else
    given
  end
end

@doc """
rule_of: the rule of a refined type, `T.holds`, as a word that answers whether a value keeps it.
"""
def rule_of(c, env, p)
  full = if last(split(p, ".")) == "holds"
    resolve(c, :types, ns_of(env), butlast_name(p))
  end
  d = if full != nil
    get(tables(c, :types), full)
  end
  if d != nil and d.k == :type and d[:holds] != nil
    keep(
      c,
      :fns,
      "#{full}.holds",
      {
        k: :fn,
        name: "holds",
        ns: d.ns,
        tparams: [],
        params: [{name: "self", type: d.type, mode: nil, default: nil}],
        ret: BOOL,
        checks: [],
        attrs: [],
        body: {k: :block, body: [d.holds]}
      }
    )
    "#{full}.holds"
  end
end

@doc """
sized: a type whose numbers still wait for a size, with the size they take when nothing else gives one.

    sized(ty("()", [LIT, ty("str", [])])) #=> ty("()", [U64, ty("str", [])])
"""
def sized(t)
  if t.nil?
    nil
  elsif t.n == LIT.n
    U64
  elsif t.n == "flit"
    ty("f64", [])
  elsif t[:a].nil?
    t
  else
    assoc(t, :a, map(sized, t.a))
  end
end

@doc """
static_fn: the function a call through a type variable, a type or a trait means, once the type is known: `T.default()`, `Point.of(1)`, `std.Default.default()`.
"""
def static_fn(c, env, e, p, want)
  owner = butlast_name(p)
  name = last(split(p, "."))
  of = resolve(c, :traits, ns_of(env), owner)
  t = if get(vars_of(env), owner) != nil
    get(vars_of(env), owner)
  elsif of != nil
    trait = get(tables(c, :traits), of)
    m = find(trait.members, (x) -> x.name == name)
    at = if m != nil and m.k == :fn
      find(range(length(m.params)), (i) -> tells_self?(m.params[i].type))
    end
    if length(value_or(e[:targs], [])) > 0
      typed(c, env, first(e.targs))
    elsif at != nil and at < length(e.args)
      self_in(m.params[at].type, low(c, env, bare(e.args[at]), nil)[1])
    elsif m != nil and m.k == :fn and tells_self?(m.ret)
      self_in(m.ret, either(want, e[:asked]))
    elsif m.nil? and length(e.args) > 0
      low(c, env, bare(first(e.args)), nil)[1]
    else
      either(want, e[:asked])
    end
  elsif not starts_with?(p, "std.") and
      resolve(c, :types, ns_of(env), owner) != nil
    typed(
      c,
      env,
      ty(
        owner,
        if e.f.k == :field
          value_or(targs_of(e.f.o), [])
        else
          []
        end
      )
    )
  end
  t = sized(t)
  if known?(t)
    f = given_by(c, trait_fn(c, t, name) or unwritten(c, of, t, name), of)
    if f != nil and not (member?(of, NATIVE) and another_rule?(c, f, of))
      {word: f, type: t}
    elsif name == "default"
      {word: nil, type: t}
    end
  end
end

def value_or(x, other)
  if x.nil?
    other
  else
    x
  end
end

@doc """
unwritten: a function a trait writes for every type and this type leaves as it is. No file names it for the type, so the file is found by a function the trait asks each type to write.
"""
def unwritten(c, trait, t, name)
  ms = if trait.nil?
    []
  else
    filter((m) -> m.k == :fn, get(tables(c, :traits), trait).members)
  end
  if any?((m) -> m.name == name and m.body != nil, ms) and
      any?((m) -> m.body.nil? and trait_fn(c, t, m.name) != nil, ms)
    trait_fn(c, t, name)
  end
end

@doc """
tells_self?: whether a written type names the type a trait is for, as itself or inside another.
"""
def tells_self?(t)
  t != nil and (t.n == "Self" or any?(tells_self?, value_or(t[:a], [])))
end

@doc """
self_in: the type that stands where `Self` is written, once the whole type is known; nil when the two are not alike.

    self_in({n: "buf", a: [{n: "Self", a: []}]}, {n: "buf", a: [{n: "u8", a: []}]}).n #=> "u8"
"""
def self_in(written, t)
  if written.n == "Self"
    t
  elsif t != nil
    unify(["Self"], written, t, {})["Self"]
  end
end

@doc """
marked_default?: whether an enum's variant is the one its default is.
"""
def marked_default?(v)
  any?(
    fn(a)
      member?(a.name, %w[std.Default Default]) and
        any?(
          fn(x)
            x.k == :id and x.n == "default" or
              x.k == :label and x.name == "default" and x.e.k == :bool and x.e.v
          end,
          a.args
        )
    end,
    value_or(v[:attrs], [])
  )
end

@doc """
spelled: an expression as a reader would write it, shortened where it is long.

    spelled({k: :bin, op: "==", l: {k: :id, n: "a"}, r: {k: :num, s: "1"}}) #=> "a == 1"
"""
def spelled(e)
  if e.k == :id
    e.n
  elsif e.k == :num
    e.s
  elsif e.k == :bool
    to_s(e.v)
  elsif e.k == :str
    "\"#{join(map(spelled_part, e.parts), "")}\""
  elsif e.k == :field
    "#{spelled(e.o)}.#{e.n}"
  elsif e.k == :bin
    "#{spelled(e.l)} #{e.op} #{spelled(e.r)}"
  elsif e.k == :un
    "#{e.op}#{spelled(e.e)}"
  elsif e.k == :paren
    "(#{spelled(e.e)})"
  elsif e.k == :call
    "#{spelled(e.f)}(#{join(map((a) -> spelled(bare(a)), e.args), ", ")})"
  else
    "<#{e.k}>"
  end
end

def spelled_part(p)
  if string?(p)
    p
  else
    "…"
  end
end

@doc """
failure_label: the message an assertion was written to say, when it is Blood's own `fail_msg_tag(message) == ""`; nil for any other.

    failure_label({k: :id, n: "ok"}) #=> nil
"""
def failure_label(e)
  if e.k == :bin and
      e.op == "==" and
      e.l.k == :call and
      ends_with?(spelled(e.l.f), ".fail_msg_tag")
    bare(first(e.l.args))
  end
end

def asserted(c, env, e)
  holds = low(c, env, e, BOOL)[0]
  label = failure_label(e)
  if label != nil
    call_rt(
      "assert-said",
      [holds, fun_of([], low(c, env, label, ty("str", []))[0])]
    )
  elsif c.traced and e.k == :bin and member?(e.op, %w[== != < <= > >=])
    a = low(c, env, e.l, nil)
    b = low(c, env, e.r, a[1])
    call_rt(
      "assert-told",
      [holds, spelled(e), fun_of([], list_of([a[0], b[0]]))]
    )
  else
    call_rt("assert-true", [holds, spelled(e)])
  end
end

@doc """
started: the value a type starts from by the rule written for it, or part by part where none is.
"""
def started(c, env, t)
  own = if t[:size].nil? and t.n != "()"
    trait_fn(c, t, "default")
  end
  if own.nil?
    first(default_of(c, env, t))
  else
    [wanted(c, own)]
  end
end

@doc """
default_of: the value a type starts from: zero, empty, or each field's own.
"""
def default_of(c, env, t)
  if int?(t)
    [0, t]
  elsif fraction?(t)
    [0.0, t]
  elsif t.n == "bool"
    [false, t]
  elsif t.n == "str"
    ["", t]
  elsif t.n == "Vec" and t[:size] != nil
    one = started(c, env, first(t.a))
    [call_rt("filled", [one, value_or(number_of(c, ns_of(env), t.size), 0)]), t]
  elsif member?(t.n, %w[Vec Map Set])
    [list_of([]), t]
  elsif t.n == "()"
    [
      if length(t.a) == 0
        nil
      else
        list_of(map((x) -> started(c, env, x), t.a))
      end,
      t
    ]
  elsif t.n == "std.Option"
    [call_rt("made", ["std.Option", "None", 0, list_of([]), list_of([])]), t]
  else
    d = get(tables(c, :types), t.n)
    chosen = if d != nil and d.k == :enum
      find(d.variants, marked_default?)
    end
    if d.nil? or d.k != :struct and chosen.nil?
      refuse("the default of `#{t.n}`")
    end
    fields = if chosen.nil?
      d.fields
    else
      chosen.fields
    end
    vars = zip_vars(d.params, t.a)
    parts = map(
      fn(f)
        ft = settle(c, d.ns, f.type, vars)
        if f.default != nil
          first(low(c, assoc(env, "#ns", d.ns), f.default, ft))
        elsif known?(ft)
          started(c, env, ft)
        else
          refuse("the default of `#{t.n}.#{f.name}`")
        end
      end,
      fields
    )
    [
      call_rt(
        "made",
        [
          t.n,
          if chosen != nil
            chosen.name
          end,
          if chosen.nil?
            0
          else
            variant_of(d, chosen.name)
          end,
          list_of(map((f) -> f.name, fields)),
          list_of(parts)
        ]
      ),
      t
    ]
  end
end

def const_in?(c, env, p)
  p != "" and
    (
      resolve(c, :consts, ns_of(env), p) != nil or
      contains?(p, ".") and const_in?(c, env, butlast_name(p))
    )
end

def variant_named?(c, env, p)
  owner = if contains?(p, ".")
    resolve(c, :types, ns_of(env), butlast_name(p))
  end
  d = if owner != nil
    get(tables(c, :types), owner)
  end
  d != nil and
    d.k == :enum and
    any?((v) -> v.name == last(split(p, ".")), d.variants)
end

@doc """
value_path?: whether a dotted name is a constant or a limit of an integer type, so a call after it is a method.
"""
def value_path?(c, env, e)
  p = path_of(env, e)
  if p.nil?
    false
  else
    parts = split(replace(p, "std.", ""), ".")
    const_in?(c, env, p) or
      variant_named?(c, env, p) or
      length(parts) == 2 and
        get(INTS, parts[0]) != nil and
        member?(parts[1], %w[MIN MAX])
  end
end

FAMILIES = {
  "text" => "str",
  "str" => "str",
  "Vec" => "Vec",
  "slice" => "Vec",
  "Map" => "Map"
}

ENGINE = {
  "rt.str_with_capacity" => "str",
  "rt.str_reserve" => "()",
  "rt.str_clear" => "()",
  "rt.str_zeroize" => "()",
  "rt.str_cap" => "u64",
  "rt.mem_replace" => "same",
  "rt.monotonic_ns" => "u64",
  "mem.replace" => "same",
  "perf.heap_allocs" => "u64",
  "perf.heap_bytes" => "u64",
  "perf.steps" => "u64",
  "text.with_capacity" => "str"
}

STATICS = %w[
  Map.new
  Set.new
  Vec.new
  bytes.Bytes.new
  Vec.with_capacity
  bytes.Bytes.with_capacity
  slice.new
  num.min
  num.max
  Ord.cmp
  Eq.eq
  text.show
  text.join
  bytes.find_byte
  bytes.each_line
  verify.property
  tasks.par_map
  tasks.par_for
  tasks.par_map_dynamic
]

@doc """
answered?: whether blue itself answers a word of Blood's library; the others run from Blood's own source.

    [answered?("std.text.trim"), answered?("std.text.pad")] #=> [true, false]
"""
def answered?(p)
  w = after_first(p, "std.")
  parts = split(w, ".")
  family = get(FAMILIES, first(parts))
  (starts_with?(p, "std.") or p == "slice.new") and
    (
      member?(w, STATICS) or
      get(ENGINE, w) != nil or
      length(parts) == 2 and
        get(INTS, first(parts)) != nil and
        knows?("int", parts[1]) or
      length(parts) == 2 and family != nil and knows?(family, parts[1])
    )
end

@doc """
blues_own?: whether blue answers a word in this program: its words for tasks step aside where Blood's own library runs them.
"""
def blues_own?(c, p)
  answered?(p) and not (starts_with?(p, "std.tasks.") and own_tasks?(c))
end

def fails?(d)
  any?((k) -> k.kind == "fails", value_or(d[:checks], []))
end

@doc """
worked_out: the number an intrinsic about a type answers, known while the program is lowered: its size, its alignment, or a mark of its shape in two halves. Nil for any other function.
"""
def worked_out(c, d, vars)
  name = if d.body != nil and d.body.k == :intrinsic
    d.body.name
  end
  t = if length(d.tparams) == 1
    get(vars, first(d.tparams))
  end
  if t.nil?
    nil
  elsif name == "size_of"
    of_settled(c, t, room).size
  elsif name == "align_of"
    of_settled(c, t, room).align
  elsif name == "state_abi_lo" or name == "state_abi_hi"
    yuketsu::miyaku::type_mark(name, of_settled(c, t, shape))
  end
end

@doc """
planned: how a value of a type lies in memory, as a form; `lent` when it is looked at there and not taken out.
"""
def planned(c, t, lent)
  p = if known?(t)
    of_settled(c, t, plan) rescue WHOLE
  else
    WHOLE
  end
  as_form(
    if lent
      seen(p)
    else
      p
    end
  )
end

def as_form(x)
  if list?(x)
    list_of(map(as_form, x))
  else
    x
  end
end

@doc """
gives_out?: whether a call asks where a list lies so that others may write there: the address stays tied to the place the list is in, after the call as well.
"""
def gives_out?(c, env, d, args)
  asks_address?(d) and
    place?(env, bare(first(args))) and
    (
      first(d.params).mode == "mut" or
      first(args).k == :mut or
      lent_here?(env, bare(first(args))) or
      bare(first(args)).k == :call and
        window_of(c, env, bare(first(args))) != nil
    )
end

def asks_address?(d)
  d.body != nil and d.body.k == :intrinsic and d.body.name == "rt_slice_ptr"
end

@doc """
lending: the names of a function, and which of them its caller lent it to write.
"""
def lending(env, params)
  assoc(
    env,
    "#lent",
    map((p) -> p.name, filter((p) -> p.mode == "mut", params))
  )
end

def lent_here?(env, e)
  if e.k == :low
    e[:of] != nil and lent_here?(env, bare(e.of))
  else
    e.k == :id and member?(e.n, value_or(env["#lent"], []))
  end
end

@doc """
place_of: a place as the two functions that read it and write it.
"""
def place_of(c, env, e)
  v = fresh(c, "v")
  call_rt(
    "place",
    [thunk(low(c, env, e, nil)[0]), fun_of([v], put_place(c, env, e, v))]
  )
end

@doc """
OF_ITEMS: the intrinsics that lay a list in memory or read one back, which must be told the type of its items.
"""
OF_ITEMS = %w[rt_slice_ptr rt_slice_from_parts rt_buf_from_parts]

def intrinsic_call(name, ts, xs)
  bits = if length(ts) > 1
    get({"u8" => 8, "u16" => 16, "u32" => 32}, ts[1])
  end
  if bits != nil and member?(name, %w[rotate_left rotate_right])
    call_rt("turned", [bits, name == "rotate_left", xs[0], xs[1]])
  elsif name == "current_tid"
    call_rt("turn-word", ["turn_id", list_of([])])
  elsif starts_with?(name, "turn_")
    call_rt("turn-word", [name, list_of(xs)])
  else
    call_rt(
      if starts_with?(name, "simd_") or
          length(ts) > 1 and starts_with?(ts[1], "simd<")
        "vector-word"
      elsif starts_with?(name, "atomic_")
        "atomic-word"
      elsif starts_with?(name, "host_")
        "host-word"
      else
        "intrinsic"
      end,
      [name, list_of(ts), list_of(xs)]
    )
  end
end

TRAIT_MARK = "#trait"

@doc """
meant: the function a call means where a type has one of its own and one from a trait under the same name: the one that takes as many arguments as the call gives.
"""
def meant(c, f, n)
  own = get(tables(c, :fns), f)
  other = if own != nil and length(own.params) != n
    derived_fn?(c, butlast_name(f), last(split(f, ".")))
    get(tables(c, :fns), "#{f}#{TRAIT_MARK}")
  end
  if other != nil and length(other.params) == n
    "#{f}#{TRAIT_MARK}"
  else
    f
  end
end

@doc """
every_argument: one argument for each parameter of a function or a layer: what the call gives, labels gathered into the record that stands at their place, and the written default for what it leaves out.
"""
def every_argument(d, f, args)
  plain = filter((a) -> a.k != :label, args)
  labels = filter((a) -> a.k == :label, args)
  n = length(d.params)
  tail = length(plain) > 0 and
    length(plain) < n and
    last(d.params).default.nil? and
    d.params[length(plain) - 1].default != nil
  given = if length(labels) > 0
    at = first(filter((i) -> args[i].k == :label, range(length(args))))
    append(
      append(take(at, plain), [{k: :make, of: nil, targs: [], fields: labels}]),
      drop(at, plain)
    )
  elsif tail
    at = length(plain) - 1
    append(
      append(
        take(at, plain),
        map(
          (i) -> {k: :within, ns: d.ns, e: d.params[i].default},
          range(at, n - 1)
        )
      ),
      [last(plain)]
    )
  else
    plain
  end
  if length(given) > n
    refuse("#{length(given)} arguments for `#{f}`")
  end
  append(
    given,
    map(
      fn(i)
        x = if f == "std.dbg"
          {k: :num, s: "0"}
        else
          d.params[i].default
        end
        if x.nil?
          refuse("`#{f}` without its argument `#{d.params[i].name}`")
        end
        {k: :within, ns: d.ns, e: x}
      end,
      range(length(given), n)
    )
  )
end

@doc """
target: what a call means: the function f and its definition d, vars for its type variables, the arguments as they are passed, the type each place wants and the type it answers. Whoever writes the call down, for the VM or for the compiler, asks here.
"""
def target(c, env, f0, args, targs, want)
  f = meant(c, f0, length(args))
  d = get(tables(c, :fns), f)
  all = every_argument(d, f, args)
  hoped = if length(targs) == 0
    unify(d.tparams, d.ret, want, {})
  end
  start = if length(targs) > 0
    zip_vars(d.tparams, targs)
  else
    assoc(
      told_or(told_in_words(c, env, d, all), only_whole(hoped)),
      "#open",
      d.tparams
    )
  end
  open = self_bound(d, start, c)
  read = reduce(
    fn(acc, i)
      v = acc[0]
      a = bare(all[i])
      if length(d.tparams) == 0 or a.k == :closure or a.k == :make and a.of.nil?
        [v, append(acc[1], [all[i]])]
      else
        r = low(c, env, a, settle(c, d.ns, d.params[i].type, v))
        kept = if known?(r[1]) and
            all[i].k != :mut and
            d.params[i].mode != "mut" and
            not (asks_address?(d) and lent_here?(env, bare(all[i])))
          {k: :low, r:, was: a}
        else
          all[i]
        end
        [
          unify(
            d.tparams,
            self_type(d, d.params[i].type),
            if r[1] != nil and r[1].n == "flit"
              sized(r[1])
            else
              r[1]
            end,
            v
          ),
          append(acc[1], [kept])
        ]
      end
    end,
    [open, []],
    range(length(d.params))
  )
  settled = told_by_closures(c, env, d, told_or(read[0], hoped), read[1])
  vars = settled[0]
  {
    f:,
    d:,
    vars:,
    args: settled[1],
    wants: map((q) -> settle(c, d.ns, q.type, vars), d.params),
    ret: settle(c, d.ns, d.ret, vars)
  }
end

def user_call(c, env, f0, args, targs, want)
  at = target(c, env, f0, args, targs, want)
  d = at.d
  vars = at.vars
  wants = at.wants
  ret = at.ret
  worked = worked_out(c, d, vars)
  form = if worked != nil
    worked
  elsif gives_out?(c, env, d, at.args)
    intrinsic_call(
      d.body.name,
      [type_text(ret), type_text(first(wants))],
      [place_of(c, env, bare(first(at.args)))]
    )
  else
    passed(
      c,
      env,
      at.args,
      wants,
      map((q) -> q.mode, d.params),
      fn(xs)
        if d.body != nil and d.body.k == :intrinsic
          whole = starts_with?(d.body.name, "simd_") or
            starts_with?(d.body.name, "type_id") or
            member?(d.body.name, OF_ITEMS) or
            starts_with?(d.body.name, "rotate_") and first(wants).n == "simd"
          spell = if whole
            type_text
          else
            type_name
          end
          ts = append(
            [spell(ret)],
            map(spell, append(wants, map((q) -> get(vars, q), d.tparams)))
          )
          intrinsic_call(
            d.body.name,
            ts,
            if d.body.name == "cell_load_at"
              append(xs, [planned(c, ret, d[:lent] == true)])
            elsif d.body.name == "cell_store_at"
              append(xs, [planned(c, last(wants), false)])
            else
              xs
            end
          )
        else
          cons(wanted_at(c, at.f, vars), xs)
        end
      end
    )
  end
  cell_put(c.fallible, fails?(d) and not quiet_within?(c, d, at.args))
  note_fails(c, d, vars)
  [
    if gives_address?(d)
      laid_out(c, env, at.args, form)
    else
      form
    end,
    ret
  ]
end

@doc """
gives_address?: whether a function is the machine's word for where an atomic lies.
"""
def gives_address?(d)
  d.body != nil and d.body.k == :intrinsic and d.body.name == "atomic_addr"
end

@doc """
laid_out: the address of a field of a `@repr(C)` or `@interior_mut` record, whose other fields get their places beside it first: Blood reaches them by adding to the address.
"""
def laid_out(c, env, args, form)
  e = bare(first(args))
  root = if own_tasks?(c) and e.k == :field and not value_path?(c, env, e.o)
    low(c, env, e.o, nil)
  end
  d = if root != nil and known?(root[1])
    get(tables(c, :types), root[1].n)
  end
  if d != nil and
      d[:attrs] != nil and
      any?((a) -> member?(a.name, %w[repr interior_mut]), d.attrs)
    call_rt("side-by-side", [root[0], thunk(form)])
  else
    form
  end
end

@doc """
quiet_within?: whether a call of a word that fails only as the closure it is given does gets a closure that never fails, so a `?` after it is about the value it answers.
"""
def quiet_within?(c, d, args)
  types = retsu::flat_map(
    filter((k) -> k.kind == "fails", value_or(d[:checks], [])),
    (k) -> value_or(k[:types], [])
  )
  given = filter(
    fn(i)
      i < length(args) and
        d.params[i].type != nil and
        d.params[i].type[:fails] == true
    end,
    range(length(d.params))
  )
  length(types) > 0 and
    length(given) > 0 and
    every?((t) -> resolve(c, :types, d.ns, t.n).nil?, types) and
    every?((i) -> never_fails?(value_or(args[i][:was], args[i])), given)
end

def never_fails?(a)
  a.k == :closure and not asks?(a.body)
end

@doc """
asks?: whether a tree may fail where it stands: it has a `?` or a `fail` that no `try` and no closure of its own keeps in.

    asks?({k: :result, e: {k: :ask, e: {k: :id, n: "x"}}}) #=> false
"""
def asks?(node)
  if list?(node)
    any?(asks?, node)
  elsif map?(node) and node[:k] != nil
    if member?(node.k, %i[closure result])
      false
    elsif node.k == :try
      asks?(node.arms)
    else
      member?(node.k, %i[ask fail]) or
        any?((kv) -> asks?(last(kv)), map_entries(node))
    end
  elsif map?(node)
    any?((kv) -> asks?(last(kv)), map_entries(node))
  else
    false
  end
end

@doc """
note_fails: remember each type a definition says it can fail with, for the `catch` around its call.
"""
def note_fails(c, d, vars)
  types = retsu::flat_map(
    filter((k) -> k.kind == "fails", value_or(d[:checks], [])),
    (k) -> value_or(k[:types], [])
  )
  map((t) -> noted_fault(c, settle(c, d.ns, t, vars)), types)
end

def noted_fault(c, t)
  if known?(t)
    cell_put(c.faults, append(cell_get(c.faults), [t]))
  end
end

@doc """
faulted: what `run` lowers, with the one type it can fail with, or nil when it has none or several.
"""
def faulted(c, run)
  before = cell_get(c.faults)
  cell_put(c.faults, [])
  r = run()
  seen = cell_get(c.faults)
  cell_put(c.faults, before)
  same = length(seen) > 0 and
    length(filter((t) -> type_text(t) != type_text(first(seen)), seen)) == 0
  [
    r,
    if same
      first(seen)
    end
  ]
end

def self_bound(d, vars, c)
  s = d[:self]
  if s.nil?
    vars
  else
    assoc(vars, "Self", settle(c, d.ns, s, vars))
  end
end

EDITS = {
  "Vec" => %w[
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
  ],
  "Set" => %w[insert remove clear],
  "Map" => %w[insert remove clear with_value_mut],
  "str" => %w[push push_str push_char push_byte push_u64 push_i64 reserve clear]
}

ALIASES = {
  "Map" => {
    "insert_str_view" => "insert",
    "insert_str" => "insert",
    "lookup_str" => "lookup",
    "get_str" => "get",
    "get_cloned_str" => "lookup",
    "get_view" => "lookup",
    "get_view_str" => "lookup",
    "contains_str" => "contains",
    "index_of_opt" => "index_of_slice_opt",
    "index_of_str_opt" => "index_of_slice_opt",
    "remove_str" => "remove",
    "into_entries" => "entries",
    "into_keys" => "keys",
    "into_values" => "values"
  },
  "Vec" => {
    "append_cloned" => "extend",
    "append_copy" => "extend",
    "append_move" => "extend",
    "sort_unstable" => "sort",
    "sort_unstable_by" => "sort_by",
    "len_linear" => "len",
    "is_empty_linear" => "is_empty",
    "push_linear" => "push",
    "pop_linear" => "pop",
    "get_view" => "get_cloned",
    "remove_copy" => "remove",
    "insert_copy" => "insert",
    "into_buf" => "clone",
    "into_vec" => "clone",
    "view_linear" => "clone",
    "into_str" => "to_str",
    "sort_u64" => "sort"
  },
  "str" => {
    "trim_view" => "trim",
    "lines_views" => "lines",
    "split_views" => "split",
    "push_ascii" => "push",
    "upper" => "to_upper",
    "to_upper_all" => "to_upper",
    "to_lower_all" => "to_lower",
    "into_bytes" => "to_vec"
  }
}

def plain_name(t, name)
  names = if t != nil
    get(ALIASES, family_of(t))
  end
  if names.nil? or get(names, name).nil?
    name
  else
    get(names, name)
  end
end

def method(c, env, e0, want)
  o0 = e0.f.o
  r = low(c, env, o0, nil)
  t = r[1]
  name = if length(e0.args) == 1 and
      member?(e0.f.n, %w[copy_from_slice copy_from_str])
    "extend"
  else
    plain_name(t, e0.f.n)
  end
  o = if o0.k == :id
    o0
  else
    {k: :low, r:, of: o0}
  end
  f = method_fn(c, t, name)
  if f != nil
    user_call(c, env, f, cons(o, e0.args), targs_types(c, env, e0), want)
  else
    e = {k: :call, f: {k: :field, o:, n: name}, targs: [], args: e0.args}
    built_method(c, env, e, r, name, want)
  end
end

def targs_types(c, env, e)
  ts = targs_of(e)
  if ts.nil? or length(ts) == 0
    []
  else
    map((t) -> typed(c, env, t), ts)
  end
end

OWN_SET = %w[
  append
  union
  intersection
  difference
  symmetric_difference
  is_subset
  is_superset
  is_disjoint
  retain
  items
  items_view
  for_each
  reserve
  capacity
]

@doc """
method_fn: the Blood function a method of a type names: blue's own words first, then the type's, then its trait's.
"""
def method_fn(c, t, name)
  if t.nil?
    only_method(c, name)
  elsif knows?(family_of(t), name) and
      not user_type?(t) and
      not (t.n == "Set" and member?(name, OWN_SET))
    nil
  else
    f = find(
      map((s) -> "#{s}.#{name}", sources_of(t)),
      (k) -> holds?(c, :fns, k)
    )
    if f.nil?
      trait_fn(c, t, name)
    else
      f
    end
  end
end

@doc """
trait_fn: the function a trait gives a type under `name`, looked for through the files that write one for that type.
"""
def trait_fn(c, t, name)
  own = own_name(t)
  f = trait_fn_of(c, own, name)
  if f.nil? and own != t.n
    trait_fn_of(c, t.n, name)
  else
    f
  end
end

@doc """
own_name: the name a type's trait methods are filed under: its own, where two of Blood's types are one of blue's.

    own_name({n: "u8", a: []}) #=> "u8"
"""
def own_name(t)
  if t[:bytes] == true
    "std.bytes.Bytes"
  elsif t[:char] == true
    "std.text.Char"
  elsif t[:named] != nil
    t.named
  elsif t.n == "()" and length(t.a) > 0
    "tuple#{length(t.a)}"
  elsif t.n == "Vec" and t[:size] != nil and t.size.k == :num
    "array#{t.size.s}"
  else
    t.n
  end
end

def filed(own)
  if starts_with?(own, "tuple") and not contains?(own, ".")
    "()"
  elsif starts_with?(own, "array") and not contains?(own, ".")
    "Vec"
  else
    last(split(own, "."))
  end
end

def trait_fn_of(c, own, name)
  key = "#{own}.#{name}"
  if get(tables(c, :fns), key) != nil
    key
  elsif sought(c, "m:#{filed(own)}.#{name}", key)
    key
  elsif derived_fn?(c, own, name)
    key
  end
end

@doc """
output_fn: the full name of a function a derive writes beside a type, or nil.
"""
def output_fn(c, env, p)
  owner = butlast_name(p)
  t = if owner != ""
    resolve(c, :types, ns_of(env), owner)
  end
  key = "#{to_s(t)}.#{last(split(p, "."))}"
  if t != nil and rule_of(c, env, p) != nil
    key
  elsif t != nil and
      (
        get(tables(c, :fns), key) != nil or
        derived_fn?(c, t, last(split(p, ".")))
      )
    key
  end
end

NATIVE = %w[std.Eq std.Default std.Copy std.Clone]

@doc """
derives_of: the traits a type derives through a deriver written in Blood, by full name.
"""
def derives_of(c, target)
  if contains?(target, ".") and not holds?(c, :types, target)
    holds?(c, :services, target)
  end
  d = value_or(
    get(tables(c, :types), target),
    get(tables(c, :services), target)
  )
  attrs = if d.nil?
    []
  else
    value_or(d[:attrs], [])
  end
  traits = retsu::flat_map(
    filter((a) -> a.name == "derive", attrs),
    (a) -> map((x) -> resolve(c, :traits, d.ns, path_words(x)), a.args)
  )
  filter(
    fn(t)
      t != nil and
        not member?(t, NATIVE) and
        any?((a) -> a.name == "deriver", get(tables(c, :traits), t).attrs)
    end,
    traits
  )
end

def path_words(e)
  if e.k == :id
    e.n
  elsif e.k == :field
    "#{path_words(e.o)}.#{e.n}"
  else
    ""
  end
end

def derived_fn?(c, target, name)
  traits = derives_of(c, target)
  own = find(
    traits,
    (t) -> any?((m) -> m.name == name, get(tables(c, :traits), t).members)
  )
  trait = if own != nil
    own
  else
    find(traits, (t) -> length(outputs_of(c, t)) > 0)
  end
  derive_once(c, target, trait) and
    get(tables(c, :fns), "#{target}.#{name}") != nil
end

@doc """
derive_once: a derive run for one type and what it wrote filed, and whether this call ran it.
"""
def derive_once(c, target, trait)
  mark = "#{target}|#{to_s(trait)}"
  before = get(cell_get(c.derived), mark)
  if string?(before)
    refuse(before)
  elsif trait.nil? or before != nil
    false
  else
    cell_put(c.derived, assoc(cell_get(c.derived), mark, true))
    map(
      fn(kv)
        if get(GROUPS, kv[1].k) == :fns
          keep_trait(c, kv[0], assoc(kv[1], :gives, trait))
        else
          keep(c, get(GROUPS, kv[1].k), kv[0], kv[1])
        end
      end,
      derived_now(c, target, trait, mark)
    )
    true
  end
end

def derived_now(c, target, trait, mark)
  cell_get(c.deriver)(target, trait)
rescue e
  refused_derive(c, target, trait, mark, e)
end

def refused_derive(c, target, trait, mark, e)
  why = if e.kind == :unabsorbed or starts_with?(to_s(e.kind), "blood_")
    e.message
  else
    "deriving #{trait} for #{target} broke: #{e.kind}: #{e.message}"
  end
  cell_put(c.derived, assoc(cell_get(c.derived), mark, why))
  refuse(why)
end

@doc """
derived?: whether a type derives a trait.
"""
def derived?(c, target, trait)
  member?(trait, derives_of(c, target))
end

@doc """
holds_trait?: whether a type has a written implementation of a trait.
"""
def holds_trait?(c, t, trait)
  own = filter((m) -> m.k == :fn, get(tables(c, :traits), trait).members)
  any?(
    fn(m)
      key = "#{own_name(t)}.#{m.name}"
      get(tables(c, :fns), key) != nil or
        sought(c, "m:#{filed(own_name(t))}.#{m.name}", key)
    end,
    take(1, own)
  )
end

@doc """
resolve_type: the full name of a type, seen from a namespace.
"""
def resolve_type(c, ns, name)
  resolve(c, :types, ns, name)
end

@doc """
kept_at: the full name of a definition of one kind, seen from a namespace.
"""
def kept_at(c, kind, ns, name)
  resolve(c, kind, ns, name)
end

@doc """
routine: a method written for a type, ready to be lowered as one written by hand.
"""
def routine(m, ns, target, params, body)
  r = assoc(assoc(m, :ns, ns), :body, body)
  if target.nil?
    r
  else
    assoc(
      assoc(r, :self, {n: target, a: map((p) -> {n: p, a: []}, params)}),
      :tparams,
      append(m.tparams, params)
    )
  end
end

def sought(c, shelf_key, name)
  if load(c, shelf_key)
    get(tables(c, :fns), name) != nil or sought(c, shelf_key, name)
  else
    false
  end
end

def user_type?(t)
  family_of(t).nil?
end

def family_of(t)
  if int?(t) or t.n == "lit"
    "int"
  elsif fraction?(t)
    "float"
  elsif t.n == "Set"
    "Vec"
  elsif optional?(t)
    "option"
  elsif member?(t.n, %w[str Vec Map])
    t.n
  end
end

SOURCES = {
  "str" => %w[std.text std.str],
  "Vec" => %w[std.Vec std.slice std.bytes.Bytes std.bytes std.buf],
  "Map" => ["std.Map"],
  "Set" => ["std.Set"],
  "lit" => %w[std.i64 std.u64],
  "flit" => ["std.f64"]
}

def sources_of(t)
  found = get(SOURCES, t.n)
  if found != nil
    found
  elsif int?(t) or fraction?(t) or t.n == "bool"
    ["std.#{t.n}"]
  elsif t.n == "simd"
    ["std.simd.#{first(t.a).n}x#{t.a[1].n}"]
  else
    [t.n]
  end
end

def refuse_unless(ok, what)
  if not ok
    refuse(what)
  end
end

def only_method(c, name)
  hits = filter(
    (k) -> ends_with?(k, ".#{name}") and not starts_with?(k, "std."),
    map(first, map_entries(tables(c, :fns)))
  )
  if length(hits) == 1 and
      not any?((t) -> member?(name, get(EDITS, t)), %w[Vec Map str Set]) and
      not member?(name, %w[len get clone eq cmp first last])
    first(hits)
  end
end

FAILING = {
  "Vec" => %w[get first last pop remove swap_remove remove_copy replace set],
  "Map" => ["get"]
}

@doc """
HARD: what a bare buffer calls the words that answer otherwise past its end than the same word of a list: a read stops the program where a list fails, and a copy fills the spare room.
"""
HARD = {
  "get" => "buf_get",
  "set" => "buf_set",
  "pop" => "buf_pop",
  "copy_from_slice" => "buf_copy",
  "copy_from_str" => "buf_copy",
  "copy_within" => "buf_within"
}

def built_method(c, env, e, r, name, want)
  r_out = built_method_plain(c, env, e, r, name, want)
  names = if r[1] != nil
    get(FAILING, r[1].n)
  end
  cell_put(
    c.fallible,
    names != nil and member?(name, names) and not hard?(r[1], name)
  )
  r_out
end

def hard?(t, name)
  t != nil and t[:raw] == true and get(HARD, name) != nil
end

@doc """
said: the runtime's name for a word of a type.
"""
def said(t, name)
  if hard?(t, name)
    get(HARD, name)
  else
    name
  end
end

def built_method_plain(c, env, e, r, name, _want)
  t = r[1]
  n = if t.nil?
    nil
  else
    t.n
  end
  o = e.f.o
  edits = if n.nil? or get(EDITS, n).nil?
    n.nil? and any?((k) -> member?(name, get(EDITS, k)), %w[Vec Map str])
  else
    member?(name, get(EDITS, n))
  end
  wants = arg_types(t, name)
  if edits
    s = fresh(c, "r")
    kind = if n == "Map"
      "map-edit"
    elsif n == "str"
      "text-edit"
    elsif n == "Vec"
      "list-edit"
    elsif n == "Set"
      "set-edit"
    elsif n.nil?
      "edit"
    else
      refuse("the method `#{name}` of #{n}")
    end
    form = worked_first(
      c,
      env,
      e.args,
      wants,
      (xs, i) -> before_loans?(xs, [], i) or writes_root?(o, xs[i]),
      fn(args)
        passed_plain(
          c,
          env,
          args,
          wants,
          [],
          fn(xs)
            let_in(
              s,
              kept_word(c, t, kind, said(t, name), r[0], list_of(xs)),
              begin_of(
                append(
                  if place?(env, o)
                    [put_place(c, env, o, [sym("first"), s])]
                  else
                    []
                  end,
                  if kind == "list-edit" and name == "retain"
                    [call_rt("let-go", [[sym("second"), s]])]
                  else
                    [[sym("second"), s]]
                  end
                )
              )
            )
          end
        )
      end
    )
    [form, edit_type(t, name)]
  else
    kind = if n != nil and name == "to_owned"
      "same"
    elsif int?(t) or n == "lit" or n == "bool"
      "number"
    elsif fraction?(t)
      "float"
    elsif n == "str"
      "text"
    elsif n == "Vec" or n == "Set"
      "list"
    elsif n == "Map"
      "map"
    elsif optional?(t)
      "option"
    elsif member?(name, %w[clone to_owned])
      "same"
    elsif name == "cmp" and n != nil
      "order"
    elsif name == "eq" and n != nil
      "eq"
    elsif n.nil?
      "any"
    else
      refuse("the method `#{name}` of #{n}")
    end
    if kind == "same"
      r
    else
      args = passed_types(
        c,
        env,
        e.args,
        if kind == "number" and not starts_with?(name, "wrapping_sh")
          [t]
        else
          wants
        end
      )
      forms = args[0]
      form = if kind == "number"
        number_step(
          machine_type(
            c,
            if n == "bool"
              ty("u8", [])
            else
              t
            end
          ),
          name,
          r[0],
          forms
        )
      elsif kind == "order"
        in_order(c, t, cons(r[0], forms))
      elsif kind == "eq"
        operate(c, "==", r[0], first(forms), t)[0]
      elsif kind == "any"
        call_rt("word", [name, r[0], list_of(forms)])
      else
        kept_word(c, t, "#{kind}-word", said(t, name), r[0], list_of(forms))
      end
      [form, word_type(t, name, args[1])]
    end
  end
end

def passed_types(c, env, args, wants)
  rs = map(
    fn(i)
      low(
        c,
        env,
        args[i],
        if i < length(wants)
          wants[i]
        end
      )
    end,
    range(length(args))
  )
  [map(first, rs), map(last, rs)]
end

ORDERING = {n: "std.Ordering", a: []}

def fn_type(a, r)
  {n: "fn", a:, r:}
end

def arg_types(t, name)
  x = arg(t, 0)
  if t.nil?
    []
  elsif t.n == "str"
    [STR, STR]
  elsif t.n == "Map"
    k = arg(t, 0)
    v = arg(t, 1)
    if name == "for_each"
      [fn_type([k, v], UNIT)]
    elsif name == "with_value_mut"
      [U64, fn_type([v], nil)]
    else
      [k, v]
    end
  elsif t.n == "Vec" or t.n == "Set"
    if member?(
      name,
      %w[
        copy_within
        try_remove
        remove_copy
        get
        remove
        swap_remove
        get_cloned
        get_opt
        truncate
        reserve
        swap
      ]
    )
      [U64, U64, U64]
    elsif member?(name, %w[insert set replace insert_copy]) and t.n == "Vec"
      [U64, x]
    elsif member?(name, %w[copy_from_slice copy_from_str])
      [
        U64,
        if name == "copy_from_str"
          STR
        else
          t
        end,
        U64,
        U64
      ]
    elsif name == "resize"
      [U64, x]
    elsif member?(
      name,
      %w[slice slice_u8 view_range to_str_range byte consume drop_front]
    )
      [U64, U64]
    elsif name == "sort_by_key"
      [fn_type([x], nil)]
    elsif name == "sort_by"
      [fn_type([x, x], ORDERING)]
    elsif member?(name, %w[retain filter any all])
      [fn_type([x], BOOL)]
    elsif name == "map" or name == "for_each"
      [fn_type([x], nil)]
    elsif name == "push_u64"
      [U64]
    elsif name == "push_i64"
      [ty("i64", [])]
    elsif member?(name, %w[extend append append_copy push_bytes cmp eq])
      [t]
    else
      [x]
    end
  elsif optional?(t)
    if name == "map"
      [fn_type([x], nil)]
    else
      [t]
    end
  else
    [t]
  end
end

def edit_type(t, name)
  if t != nil and t.n == "Vec" and member?(name, %w[next try_pop try_remove])
    option_type(arg(t, 0))
  else
    edit_answer(t, name)
  end
end

def edit_answer(t, name)
  if t != nil and
      t.n == "Vec" and
      member?(name, %w[pop remove swap_remove remove_copy replace])
    arg(t, 0)
  elsif t != nil and t.n == "Map" and name == "remove"
    option_type(arg(t, 1))
  elsif t != nil and t.n == "Set" and name != "clear"
    BOOL
  elsif t.nil?
    nil
  else
    UNIT
  end
end

def word_type(t, name, arg_ts)
  x = arg(t, 0)
  op = after_first(name, "_")
  if starts_with?(name, "to_") and member?(op, SUFFIXES)
    ty(op, [])
  elsif name == "cmp"
    ORDERING
  elsif member?(name, %w[len count index_of])
    U64
  elsif name == "byte"
    ty("u8", [])
  elsif name == "to_str_range"
    STR
  elsif member?(
    name,
    %w[
      eq
      contains
      is_empty
      starts_with
      ends_with
      contains_key
      has
      any
      all
      is_some
      is_none
      is_ok
      is_err
    ]
  )
    BOOL
  elsif t.nil?
    nil
  elsif t.n == "str"
    if name == "chars"
      vec(CHAR)
    elsif name == "lines" or name == "split"
      vec(STR)
    elsif name == "split_once"
      ty("std.text.Pair", [])
    elsif member?(name, %w[bytes as_bytes to_vec])
      vec(ty("u8", []))
    else
      STR
    end
  elsif t.n == "Vec" or t.n == "Set"
    if name == "clone"
      t
    elsif member?(name, %w[get first last])
      x
    elsif name == "get_cloned" or name == "get_opt"
      option_type(x)
    elsif name == "slice" or name == "slice_u8" or name == "view_range"
      t
    elsif name == "to_str"
      STR
    elsif name == "map"
      vec(
        if first(arg_ts) != nil
          first(arg_ts).r
        end
      )
    elsif name == "fold"
      first(arg_ts)
    elsif name == "for_each"
      UNIT
    else
      vec(x)
    end
  elsif t.n == "Map"
    if name == "get"
      arg(t, 1)
    elsif member?(name, %w[lookup get_cloned lookup_bytes])
      option_type(arg(t, 1))
    elsif name == "index_of_slice_opt"
      option_type(U64)
    elsif name == "keys" or name == "keys_view"
      vec(x)
    elsif name == "values" or name == "values_view"
      vec(arg(t, 1))
    elsif name == "entries"
      vec(ty("()", t.a))
    elsif name == "clone"
      t
    else
      UNIT
    end
  elsif member?(name, %w[count_ones trailing_zeros leading_zeros])
    U64
  else
    t
  end
end

@doc """
known_call: a call of a word Blood's own library holds, answered by the runtime; an integer's method may be called on its type.
"""
def known_call(c, env, e, p, want)
  w = if starts_with?(p, "std.")
    after_first(p, ".")
  else
    p
  end
  parts = split(w, ".")
  if length(parts) == 2 and
      get(FAMILIES, parts[0]) != nil and
      knows?(get(FAMILIES, parts[0]), parts[1]) and
      not member?(w, STATICS) and
      length(e.args) > 0
    o = bare(first(e.args))
    m = {
      k: :call,
      f: {k: :field, o:, n: parts[1]},
      targs: [],
      args: rest(e.args)
    }
    built_method(c, env, m, low(c, env, o, nil), parts[1], want)
  else
    r_out = known_call_plain(c, env, e, p, w, want)
    cell_put(c.fallible, false)
    r_out
  end
end

def known_call_plain(c, env, e, p, w, want)
  parts = split(w, ".")
  ts = given_types(c, env, e)
  owner = resolve(c, :types, ns_of(env), butlast_name(p))
  lower_all = (wants) -> passed_types(c, env, e.args, wants)[0]
  if length(parts) == 2 and
      get(INTS, parts[0]) != nil and
      knows?("int", parts[1])
    t = ty(parts[0], [])
    xs = lower_all([t, t])
    [
      number_step(parts[0], parts[1], first(xs), rest(xs)),
      word_type(t, parts[1], [])
    ]
  elsif member?(w, %w[Map.new Set.new Vec.new bytes.Bytes.new])
    [list_of([]), new_type(parts, ts, want)]
  elsif w == "Vec.with_capacity" or w == "bytes.Bytes.with_capacity"
    [
      begin_of(
        [call_rt("room-for", append([0], lower_all([U64]))), list_of([])]
      ),
      new_type(parts, ts, want)
    ]
  elsif w == "slice.new"
    elem = either(first_or_nil(ts), arg(want, 0))
    n = low(c, env, e.args[0], U64)
    x = low(c, env, e.args[1], elem)
    [call_rt("filled", [x[0], n[0]]), vec(either(elem, x[1]))]
  elsif w == "num.min" or w == "num.max"
    both = passed_types(
      c,
      env,
      e.args,
      if length(ts) > 0
        [ts[0], ts[0]]
      else
        [want, want]
      end
    )
    t = either(first_or_nil(ts), either(both[1][0], both[1][1]))
    xs = lower_all([t, t])
    if known?(t) and
        not (int?(t) or fraction?(t) or t.n == LIT.n or t.n == "flit")
      [cons(wanted_at(c, "std.#{w}", {"T" => t}), xs), t]
    else
      [
        call_rt(
          "number-word",
          [machine_type(c, t), parts[1], xs[0], list_of([xs[1]])]
        ),
        t
      ]
    end
  elsif w == "Ord.cmp"
    both = passed_types(c, env, e.args, [])
    [in_order(c, first_or_nil(filter(known?, both[1])), both[0]), ORDERING]
  elsif w == "Eq.eq"
    [cons(sym("equal?"), lower_all([])), BOOL]
  elsif w == "text.show"
    v = low(c, env, e.args[0], nil)
    [written_out(c, v), STR]
  elsif w == "text.join"
    [cons(sym("join"), lower_all([vec(STR), STR])), STR]
  elsif w == "bytes.find_byte"
    [
      call_rt(
        "find-byte",
        lower_all([vec(ty("u8", [])), U64, U64, ty("u8", [])])
      ),
      U64
    ]
  elsif w == "bytes.each_line"
    b = vec(ty("u8", []))
    [
      passed(
        c,
        env,
        e.args,
        [b, b, fn_type([b, b], nil)],
        [],
        (xs) -> call_rt("each-line", xs)
      ),
      UNIT
    ]
  elsif get(ENGINE, w) != nil
    given = get(ENGINE, w)
    [
      passed(
        c,
        env,
        e.args,
        if given == "same"
          t = low(c, env, bare(first(e.args)), nil)[1]
          [t, t]
        else
          []
        end,
        [],
        (xs) -> call_rt("machine", [w, list_of(xs)])
      ),
      if given == "same"
        low(c, env, bare(first(e.args)), nil)[1]
      else
        ty(given, [])
      end
    ]
  elsif w == "tasks.par_map" or w == "tasks.par_map_dynamic"
    xs = low(c, env, e.args[0], nil)
    f = low(c, env, last(e.args), fn_type([arg(xs[1], 0)], nil))
    [
      [sym("map"), f[0], xs[0]],
      vec(
        if f[1] != nil and f[1].n == "fn"
          f[1].r
        end
      )
    ]
  elsif w == "tasks.par_for"
    xs = low(c, env, e.args[0], nil)
    f = low(c, env, last(e.args), fn_type([arg(xs[1], 0)], nil))
    [call_rt("each-of", [xs[0], f[0]]), UNIT]
  elsif w == "verify.property"
    s = fresh(c, "seed")
    tape = low(
      c,
      bind(env, "#seed", s, U64, false),
      tape_of({k: :id, n: "#seed"}),
      nil
    )
    [
      call_rt(
        "property",
        [
          label_value(c, env, e.args, "seed", 0),
          label_value(c, env, e.args, "trials", 100),
          fun_of([s], tape[0]),
          closure(c, env, last(e.args), fn_type([tape[1]], nil))[0]
        ]
      ),
      UNIT
    ]
  elsif length(e.args) == 1 and named_type(c, env, p) != nil
    t = named_type(c, env, p)
    refined_value(c, env, p, bare(first(e.args)), [first(lower_all([t])), t])
  elsif length(e.args) == 1 and
      last(parts) == "check" and
      rule_of(c, env, "#{butlast_name(p)}.holds") != nil
    t = named_type(c, env, butlast_name(p))
    checked(c, env, butlast_name(p), [first(lower_all([t])), t])
  elsif owner != nil and get(tables(c, :types), owner).k == :enum
    built = construct(
      c,
      env,
      last(parts),
      if want != nil and want.n == owner
        want
      else
        ty(owner, given_types(c, env, e.f.o))
      end,
      e.args,
      nil
    )
    if built.nil?
      asked_of_type(c, env, e, p, want)
    else
      built
    end
  else
    asked_of_type(c, env, e, p, want)
  end
end

@doc """
type_asked: the type a call is asked of, where it is written out before the name, as `Vec<u8>` in `Vec<u8>.json_schema()`; nil for any other call.
"""
def type_asked(c, env, e, p)
  if e.f.k == :field
    typed(c, env, ty(butlast_name(p), value_or(targs_of(e.f.o), []))) rescue nil
  end
end

@doc """
asked_of_type: a call of a word a trait gives a type of Blood's own, asked of the type itself.
"""
def asked_of_type(c, env, e, p, want)
  t = type_asked(c, env, e, p)
  f = if known?(t)
    trait_fn(c, t, last(split(p, ".")))
  end
  if f.nil?
    refuse("the word `#{p}`")
  end
  tf = {word: f, type: t}
  user_call(c, env, f, e.args, self_types(c, tf, targs_types(c, env, e)), want)
end

def keeps_rule(c, env, p, x)
  cons(wanted_at(c, rule_of(c, env, "#{p}.holds"), {}), [x])
end

@doc """
refined_value: a value made by a refined type's own name, `Percent(n)`, which stops the program when the value breaks the type's rule. A literal is left as it is, because Blood's checker has proved it.
"""
def refined_value(c, env, p, written, x)
  if written.k == :num or rule_of(c, env, "#{p}.holds").nil?
    x
  else
    s = fresh(c, "narrow")
    [
      let_in(
        s,
        x[0],
        begin_of(
          [
            call_rt("assert-true", [keeps_rule(c, env, p, s), "requires #{p}"]),
            s
          ]
        )
      ),
      x[1]
    ]
  end
end

@doc """
checked: `Percent.check(n)`, the value when it keeps the type's rule and nothing when it does not.
"""
def checked(c, env, p, x)
  s = fresh(c, "narrow")
  t = option_type(x[1])
  some = construct(c, env, "Some", t, [{k: :low, r: [s, x[1]]}], nil)
  none = construct(c, env, "None", t, [], nil)
  [let_in(s, x[0], if_of(keeps_rule(c, env, p, s), some[0], none[0])), t]
end

@doc """
named_type: the type a call of a type's own name makes a value of, when that type only narrows another.
"""
def named_type(c, env, p)
  full = resolve(c, :types, ns_of(env), p)
  if full != nil and get(tables(c, :types), full).k == :type
    settle(c, ns_of(env), ty(p, []), {})
  end
end

def first_or_nil(xs)
  if length(xs) > 0
    xs[0]
  end
end

def new_type(parts, ts, want)
  if length(ts) > 0
    ty(parts[0], ts)
  elsif parts[0] == "bytes"
    vec(ty("u8", []))
  elsif want != nil
    want
  else
    ty(parts[0], [nil, nil])
  end
end

def label_value(c, env, args, name, default)
  x = find(args, (a) -> a.k == :label and a.name == name)
  if x.nil?
    default
  else
    low(c, env, x.e, U64)[0]
  end
end

@doc """
told_by_closures: the type variables of a call and its arguments, once each closure whose answer is the only one to say what a variable is has been read.
"""
def told_by_closures(c, env, d, vars, args)
  reduce(
    fn(acc, i)
      v = acc[0]
      a = bare(args[i])
      written = d.params[i].type
      if a.k == :closure and
          a[:gives].nil? and
          written != nil and
          written.n == "fn" and
          names_open?(d.tparams, v, written.r)
        want = settle(c, d.ns, written, v)
        r = closure(c, env, a, assoc(want, :r, nil))
        got = r[1].r
        [
          unify(d.tparams, written.r, got, v),
          append(
            acc[1],
            [
              if known?(got) and not any?((t) -> not known?(t), r[1].a)
                {k: :low, r:, was: a}
              else
                args[i]
              end
            ]
          )
        ]
      else
        [v, append(acc[1], [args[i]])]
      end
    end,
    [vars, []],
    range(length(args))
  )
end

@doc """
names_open?: whether a written type names a type variable no argument has told yet.
"""
def names_open?(open, vars, t)
  t != nil and
    (
      member?(t.n, open) and get(vars, t.n).nil? or
      any?((x) -> names_open?(open, vars, x), value_or(t[:a], []))
    )
end

@doc """
closure: a closure as a lambda; a parameter marked `mut` comes in as a cell.
"""
def closure(c, env, e, want)
  ts = if want != nil and want.n == "fn"
    want.a
  else
    []
  end
  lent = if want != nil
    value_or(want[:lent], [])
  else
    []
  end
  given = map(
    fn(i)
      p = e.params[i]
      t = if p.type != nil
        typed(c, env, p.type)
      elsif i < length(ts)
        ts[i]
      end
      box = p.mode == "mut" or i < length(lent) and lent[i]
      {s: fresh(c, "a"), name: p.name, t:, box:}
    end,
    range(length(e.params))
  )
  env2 = reduce((v, g) -> bind(v, g.name, g.s, g.t, g.box), env, given)
  ret = if want != nil and want.n == "fn"
    want.r
  end
  body = body_of(c, env2, e.body, ret)
  [
    fun_of(map((g) -> g.s, given), body[0]),
    {n: "fn", a: map((g) -> g.t, given), r: either(ret, body[1])}
  ]
end

@doc """
body_of: the body of a function or closure, which `return` and a failed `?` on an option leave.
"""
def body_of(c, env, e, ret)
  leaves = cell(false)
  env2 = assoc(
    assoc(assoc(env, "#leaves", leaves), "#ret", ret),
    "#hops",
    cell(false)
  )
  r = low(c, env2, e, ret)
  [
    if cell_get(leaves)
      call_rt("returning", [thunk(r[0])])
    else
      r[0]
    end,
    r[1]
  ]
end

def block(c, env, body, want)
  if any?((s) -> s.k == :defer, body)
    d = fresh(c, "steps")
    r = statements(c, assoc(env, "#steps", d), body, want)
    [call_rt("deferred", [fun_of([d], r[0])]), r[1]]
  else
    statements(c, env, body, want)
  end
end

def statements(c, env, body, want)
  if length(body) == 0
    [nil, UNIT]
  else
    s = first(body)
    more = rest(body)
    last_one = length(more) == 0
    if s.k == :let
      let_statement(c, env, s, more, want)
    elsif s.k == :defer
      f = call_rt(
        "defer-step",
        [env["#steps"], s.always, thunk(low(c, env, s.e, nil)[0])]
      )
      r = statements(c, env, more, want)
      [[sym("begin"), f, r[0]], r[1]]
    elsif last_one
      low(c, env, s, want)
    else
      v = low(c, env, s, nil)
      r = statements(c, env, more, want)
      [[sym("begin"), v[0], r[0]], r[1]]
    end
  end
end

WINDOWS = %w[slice_mut slice_u8_mut as_slice_mut view_of_mut values_view_mut]

OWNERS = %w[
  std.buf
  std.slice
  std.Vec
  buf
  slice
  Vec
  Bytes
  std.bytes.Bytes
  Box
  std.Box
  Map
  std.Map
]

@doc """
window_parts: the owner and the bounds a call for a writable slice names, or nil when a call is anything else.
"""
def window_parts(env, e)
  if e.f.k == :field and member?(e.f.n, WINDOWS)
    path = plain_path(e.f.o)
    if get(env, path).nil? and member?(path, OWNERS)
      e.args
    else
      cons(e.f.o, e.args)
    end
  elsif e.f.k == :id and
      member?(last(split(e.f.n, ".")), WINDOWS) and
      member?(butlast_name(e.f.n), OWNERS)
    e.args
  end
end

def plain_path(e)
  if e.k == :id
    e.n
  elsif e.k == :field
    p = plain_path(e.o)
    if p != nil
      "#{p}.#{e.n}"
    end
  end
end

@doc """
own_window?: whether the owner of a slice call is a type that writes that method itself.
"""
def own_window?(c, env, e, owner)
  t = low(c, env, bare(owner), nil)[1]
  t != nil and user_type?(t) and method_fn(c, t, e.f.n) != nil
end

@doc """
box_window?: whether a writable slice is asked of a box, whose one item lies in its field `slot`.
"""
def box_window?(c, env, e, owner)
  e.f.n == "view_of_mut" and
    place?(env, bare(owner)) and
    low(c, env, bare(owner), nil)[1][:n] == "std.Box"
end

@doc """
shown_whole: the list a type's own method lends for writing, as a place in the value it is asked of; nil where the method lends a part, or is no such method.
"""
def shown_whole(c, env, e)
  if e.f.k == :field and
      ends_with?(e.f.n, "_mut") and
      length(e.args) == 0 and
      place?(env, bare(e.f.o))
    owner = bare(e.f.o)
    f = method_fn(c, low(c, env, owner, nil)[1], e.f.n)
    d = if f != nil
      get(tables(c, :fns), f)
    end
    if d != nil and length(d.params) == 1 and d.ret != nil and d.ret.n == "Vec"
      at = shown_by_call(first(d.params).name, whole(d.body))
      if at != nil
        assoc(at, :o, owner)
      end
    end
  end
end

def shown_by_call(name, body)
  made = last_of(body)
  parts = if made != nil and made.k == :call
    window_parts({}, made)
  end
  if parts != nil and
      (length(parts) == 1 or length_of?(parts[0], parts[2], body))
    place_shown(name, parts)
  end
end

@doc """
length_of?: whether the end a slice is cut at is the length of the list it is cut from, said there or in a name before it.
"""
def length_of?(list, stop, body)
  said = if stop.k == :id
    let = find(
      body.body,
      (s) -> s.k == :let and s.pattern.k == :id and s.pattern.n == stop.n
    )
    if let != nil
      let.value
    end
  else
    stop
  end
  said != nil and
    said.k == :call and
    said.f.k == :field and
    said.f.n == "len" and
    plain_path(said.f.o) == plain_path(bare(list))
end

@doc """
window_of: a writable slice as a window on its owner. Blood lets one writer hold a value at a time, so a read cuts the owner and a write puts the part back, and no address is needed.
"""
def window_of(c, env, e)
  said = window_parts(env, e)
  whole_of = if said.nil? or own_window?(c, env, e, first(said))
    shown_whole(c, env, e)
  end
  parts = if whole_of != nil
    [whole_of]
  elsif said != nil and box_window?(c, env, e, first(said))
    [{k: :field, o: bare(first(said)), n: "slot"}]
  elsif said != nil and e.f.n == "values_view_mut"
    [{k: :values, o: bare(first(said))}]
  else
    said
  end
  if parts != nil and
      place?(env, bare(first(parts))) and
      (parts != said or not own_window?(c, env, e, first(parts)))
    {
      k: :window,
      env:,
      o: bare(first(parts)),
      from: if length(parts) > 1
        low(c, env, bare(parts[1]), U64)[0]
      else
        0
      end,
      to: if length(parts) > 2
        low(c, env, bare(parts[2]), U64)[0]
      end
    }
  end
end

def let_window(c, env, s, w, more, want)
  from = fresh(c, "from")
  to = fresh(c, "to")
  fixed = assoc(assoc(w, :from, from), :to, to)
  seen = low(c, env, fixed, nil)
  env2 = assoc(
    env,
    s.pattern.n,
    {s: from, t: seen[1], box: false, window: fixed}
  )
  r = statements(c, env2, more, want)
  [let_in(from, w.from, let_in(to, w.to, begin_of([seen[0], r[0]]))), r[1]]
end

@doc """
one_of: a writable slice picked by a test: the place to write, with the names to bind before it, or nil when an arm is no writable slice.
"""
def one_of(c, env, e)
  if e.k == :if and e.no != nil
    a = one_of(c, env, e.yes)
    b = one_of(c, env, e.no)
    if a != nil and b != nil
      picks = fresh(c, "picks")
      {
        lets: cons([picks, low(c, env, e.c, BOOL)[0]], append(a.lets, b.lets)),
        at: {k: :either, picks:, a: a.at, b: b.at}
      }
    end
  elsif e.k == :block and length(e.body) == 1
    one_of(c, env, first(e.body))
  elsif e.k == :paren
    one_of(c, env, e.e)
  elsif e.k == :id and get(env, e.n) != nil and get(env, e.n)[:window] != nil
    {lets: [], at: get(env, e.n).window}
  end
end

@doc """
stored_to?: whether what follows a name may write what it holds: a store to it, a loan of it, or a call of a method on it.

    stored_to?("a", {k: :set, l: {k: :index, o: {k: :id, n: "a"}}, r: {k: :num}}) #=> true
"""
def stored_to?(name, node)
  if list?(node)
    any?((x) -> stored_to?(name, x), node)
  elsif map?(node) and node[:k] != nil
    at = if node.k == :set
      node.l
    elsif node.k == :mut
      node.e
    elsif node.k == :call and node.f.k == :field and node.f.n != "len"
      node.f.o
    end
    at != nil and rooted?(name, at) or
      any?((kv) -> stored_to?(name, last(kv)), map_entries(node))
  else
    false
  end
end

def rooted?(name, e)
  root_name(e) == name
end

def let_picked(c, env, s, picked, more, want)
  t = low(c, env, picked.at, nil)[1]
  held = {s: first(first(picked.lets)), t:, box: false, window: picked.at}
  r = statements(c, assoc(env, s.pattern.n, held), more, want)
  [let_all(picked.lets, r[0]), r[1]]
end

def let_statement(c, env, s, more, want)
  w = if s.value.k == :call and s.pattern.k == :id
    window_of(c, env, s.value)
  end
  picked = if s.value.k == :if and
      s.pattern.k == :id and
      stored_to?(s.pattern.n, more)
    one_of(c, env, s.value)
  end
  if picked != nil
    let_picked(c, env, s, picked, more, want)
  elsif w.nil?
    let_value(c, env, s, more, want)
  else
    let_window(c, env, s, w, more, want)
  end
end

@doc """
let_forked: a `let` whose value asks for `fork`, so that what follows it runs once for each program: the rest of the block is a function of that value, and `kept` puts back the names the copy stored to.
"""
def let_forked(c, env, x, v, body)
  pairs = map(
    (h) -> [fresh(c, "was"), h],
    filter(
      (h) -> map?(h) and h[:s] != nil and symbol?(h.s) and h[:window].nil?,
      map(
        last,
        filter((kv) -> not starts_with?(to_s(first(kv)), "#"), map_entries(env))
      )
    )
  )
  kept = thunk(
    [
      sym("let"),
      map(
        fn(p)
          [
            p[0],
            if p[1].box
              [sym("cell_get"), p[1].s]
            else
              p[1].s
            end
          ]
        end,
        pairs
      ),
      thunk(
        begin_of(
          append(
            map(
              fn(p)
                [
                  sym(
                    if p[1].box
                      "cell_put"
                    else
                      "set!"
                    end
                  ),
                  p[1].s,
                  p[0]
                ]
              end,
              pairs
            ),
            [nil]
          )
        )
      )
    ]
  )
  call_rt("copied", [thunk(v), fun_of([x], body), kept])
end

@doc """
views_of: for a call that answers a value of writable slices, each a field of the one it is asked of, the place each field shows; nil for any other. A store through such a field is a store to that place.
"""
def views_of(c, env, e)
  if e.k == :call and
      e.f.k == :field and
      ends_with?(e.f.n, "_mut") and
      place?(env, bare(e.f.o))
    owner = bare(e.f.o)
    f = method_fn(c, low(c, env, owner, nil)[1], e.f.n)
    d = if f != nil
      get(tables(c, :fns), f)
    end
    if d != nil and length(d.params) > 0
      made_of = last_of(whole(d[:body]))
      if made_of != nil and made_of.k == :make
        shown = map(
          (f) -> [f[:name], shown_place(first(d.params).name, f)],
          made_of.fields
        )
        if not any?((kv) -> kv[1].nil?, shown)
          {env:, of: map((kv) -> [kv[0], assoc(kv[1], :o, owner)], shown)}
        end
      end
    end
  end
end

@doc """
windows_in: for a struct written out with writable slices in its fields, the place each of them was cut from, with the names to bind before it; nil for any other.
"""
def windows_in(c, env, e)
  if e != nil and e.k == :make
    rows = reduce(
      (acc, f) -> with_window(c, env, acc, f),
      {lets: [], of: []},
      e.fields
    )
    if length(rows.of) > 0
      assoc(rows, :env, env)
    end
  end
end

def with_window(c, env, acc, f)
  held = if f.k == :label
    bare(f.e)
  else
    f
  end
  if held.k == :id and
      get(env, held.n) != nil and
      get(env, held.n)[:window] != nil
    assoc(acc, :of, append(acc.of, [[value_or(f[:name], held.n), held]]))
  elsif f.k == :label and held.k == :call and window_of(c, env, held) != nil
    w = window_of(c, env, held)
    from = fresh(c, "from")
    to = fresh(c, "to")
    {
      lets: append(acc.lets, [[from, w.from], [to, w.to]]),
      of: append(acc.of, [[f.name, assoc(assoc(w, :from, from), :to, to)]])
    }
  else
    acc
  end
end

@doc """
lent_made: a value written out in a call that may write it: what it holds after goes back where its writable slices were cut.
"""
def lent_made(c, env, e, s, body)
  views = windows_in(c, env, bare(e))
  made = [sym("cell"), low(c, env, e, nil)[0]]
  if views.nil?
    let_in(s, made, body)
  else
    puts = map(
      (kv) -> shown_again(c, views, kv, [sym("cell_get"), s]),
      views.of
    )
    let_all(
      views.lets,
      let_in(s, made, call_rt("after", [thunk(body), thunk(begin_of(puts))]))
    )
  end
end

def last_of(e)
  if e != nil and e.k == :block and length(e.body) > 0
    last_of(last(e.body))
  else
    e
  end
end

def starts_zero?(s)
  s == "0" or s == "0u64"
end

def shown_place(name, f)
  parts = if f.k == :label and f.e.k == :call
    window_parts({}, f.e)
  end
  if parts != nil
    place_shown(name, parts)
  end
end

def place_shown(name, parts)
  at = bare(first(parts))
  if at.k == :field and
      at.o.k == :id and
      at.o.n == name and
      (length(parts) == 1 or parts[1].k == :num and starts_zero?(parts[1].s))
    at
  end
end

def let_value(c, env, s, more, want)
  t = typed(c, env, s.type)
  cell_put(c.forks, false)
  v = low(c, env, s.value, t)
  joined = if cell_get(c.forks)
    (x, value, body) -> let_forked(c, env, x, value, body)
  else
    let_in
  end
  cell_put(c.forks, false)
  vt = either(t, v[1])
  if s.pattern.k == :id and s.pattern.n != "_"
    x = fresh(c, "v_#{s.pattern.n}")
    guess = if known?(vt)
      vt
    else
      later(c, env, s.pattern.n, x, vt, more)
    end
    known = bind(env, s.pattern.n, x, guess, false)
    made = windows_in(c, env, bare(s.value))
    seen = if made != nil
      made
    else
      views_of(c, env, s.value)
    end
    r = statements(
      c,
      if seen.nil?
        known
      else
        assoc(known, s.pattern.n, assoc(get(known, s.pattern.n), :views, seen))
      end,
      more,
      want
    )
    form = joined(x, v[0], r[0])
    [
      if made.nil?
        form
      else
        let_all(made.lets, form)
      end,
      r[1]
    ]
  else
    x = fresh(c, "p")
    p = pattern(c, env, s.pattern, x, vt)
    r = statements(c, bound(env, p.binds), more, want)
    body = wrapped(p.binds, r[0])
    [
      joined(
        x,
        v[0],
        if p.holds == true
          body
        elsif s.other.nil?
          if_of(
            p.holds,
            body,
            call_rt("trap", ["a `let` whose pattern did not match"])
          )
        else
          if_of(p.holds, body, low(c, env, s.other, nil)[0])
        end
      ),
      r[1]
    ]
  end
end

@doc """
later: the type a bare literal takes from how its name is used after it: the other side of an operator, or what is assigned to it.
"""
def later(c, env, name, x, t, more)
  env2 = bind(env, name, x, nil, false)
  hit = use_of(c, env2, name, more)
  if known?(hit)
    hit
  else
    t
  end
end

def use_of(c, env, name, node)
  if list?(node)
    reduce(
      fn(acc, x)
        if acc != nil
          acc
        else
          use_of(c, env, name, x)
        end
      end,
      nil,
      node
    )
  elsif map?(node) and node[:k] != nil
    if node.k == :set and node.l.k == :id and node.l.n == name
      guess_type(c, env, node.r)
    elsif node.k == :bin and
        not member?(node.op, %w[&& || ?? << >>]) and
        names?(node.l, name)
      guess_type(c, env, node.r)
    elsif node.k == :bin and
        not member?(node.op, %w[&& || ?? << >>]) and
        names?(node.r, name)
      guess_type(c, env, node.l)
    elsif node.k == :index and names?(node.i, name)
      U64
    elsif node.k == :for
      s = begin
        iterated(c, env, node.source)
      rescue _e
        [nil, nil]
      end
      if node.pattern.k == :id and known?(s[1])
        use_of(
          c,
          bind(env, node.pattern.n, sym("x"), s[1], false),
          name,
          node.body
        )
      else
        use_of(c, env, name, node.body)
      end
    else
      use_of(c, env, name, map(last, map_entries(node)))
    end
  end
end

def names?(e, name)
  e.k == :id and e.n == name
end

def guess_type(c, env, e)
  t = low(c, env, e, nil)[1] rescue nil
  if known?(t)
    t
  end
end

def if_expr(c, env, e, want)
  no = if e.no.nil?
    [nil, UNIT]
  else
    low(c, env, e.no, want)
  end
  yes_type = cell(nil)
  form = holding(
    c,
    env,
    e.c,
    fn(env2)
      y = low(
        c,
        env2,
        e.yes,
        if e.no.nil?
          nil
        else
          either(want, no[1])
        end
      )
      cell_put(yes_type, y[1])
      y[0]
    end,
    no[0]
  )
  [form, either(cell_get(yes_type), no[1])]
end

@doc """
holding: a condition with what follows it. What `is` binds is in scope in the rest of an `&&` and in `yes`; `no` stands once, as a function, when more than one test can reach it.
"""
def holding(c, env, e, yes, no)
  if e.k == :paren
    holding(c, env, e.e, yes, no)
  elsif e.k == :bin and e.op == "&&"
    if list?(no)
      n = fresh(c, "no")
      let_in(
        n,
        thunk(no),
        holding(c, env, e.l, (env2) -> holding(c, env2, e.r, yes, [n]), [n])
      )
    else
      holding(c, env, e.l, (env2) -> holding(c, env2, e.r, yes, no), no)
    end
  elsif e.k == :is
    x = fresh(c, "is")
    v = low(c, env, e.l, nil)
    p = pattern(c, env, e.r, x, v[1])
    body = wrapped(p.binds, yes(bound(env, p.binds)))
    let_in(
      x,
      v[0],
      if p.holds == true
        body
      else
        if_of(p.holds, body, no)
      end
    )
  else
    if_of(low(c, env, e, BOOL)[0], yes(env), no)
  end
end

def bound(env, binds)
  reduce((v, b) -> bind(v, b.name, b.s, b.t, false), env, binds)
end

def wrapped(binds, body)
  if length(binds) == 0
    body
  else
    [sym("let*"), map((b) -> [b.s, b.form], binds), body]
  end
end

def also(a, b)
  if a == true
    b
  elsif b == true
    a
  else
    if_of(a, b, false)
  end
end

@doc """
bare_variant?: whether a name alone in a pattern is a variant of the value's type, as `None` is of an option, and not a name for the value.
"""
def bare_variant?(c, t, name)
  d = if t != nil
    get(tables(c, :types), t.n)
  end
  capital?(name) and d != nil and variant_of(d, name) != nil
end

@doc """
pattern: a pattern against the value `x` names: `holds`, the form that tests it (or true), and `binds`, what it names.
"""
def pattern(c, env, p, x, t)
  if p.k == :paren or p.k == :mut
    pattern(c, env, p.e, x, t)
  elsif p.k == :rest or p.k == :id and p.n == "_"
    {holds: true, binds: []}
  elsif p.k == :id and
      resolve(c, :consts, ns_of(env), p.n).nil? and
      bare_variant?(c, t, p.n)
    variant_pattern(c, env, p, p.n, t, x)
  elsif p.k == :id and resolve(c, :consts, ns_of(env), p.n).nil?
    {holds: true, binds: [{name: p.n, s: fresh(c, "v_#{p.n}"), form: x, t:}]}
  elsif p.k == :bin and p.op == "|"
    a = pattern(c, env, p.l, x, t)
    b = pattern(c, env, p.r, x, t)
    {
      holds: if a.holds == true or b.holds == true
        true
      else
        if_of(a.holds, true, b.holds)
      end,
      binds: map(
        fn(x_bind)
          other = find(b.binds, (y) -> y.name == x_bind.name)
          assoc(
            x_bind,
            :form,
            if a.holds == true or other.nil?
              reached(a.binds, x_bind.form)
            else
              if_of(
                a.holds,
                reached(a.binds, x_bind.form),
                reached(b.binds, other.form)
              )
            end
          )
        end,
        filter((y) -> y.name != "#q", a.binds)
      )
    }
  elsif p.k == :tuple
    parts = map(
      (i) -> inner_pattern(c, env, p.xs[i], [sym("nth"), i, x], arg(t, i)),
      range(length(p.xs))
    )
    joined(parts)
  elsif p.k == :variant or
      p.k == :call and p.f.k == :variant or
      p.k == :make and p.of != nil and p.of.k == :variant
    name = if p.k == :variant
      p.n
    elsif p.k == :call
      p.f.n
    else
      p.of.n
    end
    variant_pattern(c, env, p, name, t, x)
  elsif p.k == :make or p.k == :call or p.k == :field
    named_pattern(c, env, p, x, t)
  else
    v = low(c, env, p, t)
    {holds: [sym("equal?"), x, v[0]], binds: []}
  end
end

@doc """
reached: a form of one alternative of a pattern with the parts it is reached through bound around it, so that it stands alone.
"""
def reached(binds, form)
  wrapped(filter((b) -> b.name == "#q", binds), form)
end

def inner_pattern(c, env, p, form, t)
  s = fresh(c, "q")
  r = pattern(c, env, p, s, t)
  if r.holds == true
    {
      holds: true,
      binds: map(
        fn(b)
          assoc(
            b,
            :form,
            if equal_form?(b.form, s)
              form
            else
              b.form
            end
          )
        end,
        r.binds
      ),
      via: [s, form]
    }
  else
    {holds: let_in(s, form, r.holds), binds: r.binds, via: [s, form]}
  end
end

def equal_form?(a, b)
  symbol?(a) and symbol?(b) and to_s(a) == to_s(b)
end

@doc """
joined: the parts of a pattern as one; a part that names something inside itself is reached through its own name first.
"""
def joined(parts)
  {
    holds: reduce((a, p) -> also(a, p.holds), true, parts),
    binds: retsu::flat_map(
      parts,
      fn(p)
        if length(p.binds) == 0
          []
        else
          cons({name: "#q", s: p.via[0], form: p.via[1], t: nil}, p.binds)
        end
      end
    )
  }
end

def variant_pattern(c, env, p, name, t, x)
  d0 = if t != nil
    get(tables(c, :types), t.n)
  end
  owner = if d0 != nil and d0.k == :enum
    t.n
  else
    holders = filter(
      (k) -> variant_of(get(tables(c, :types), k), name) != nil,
      map(first, map_entries(tables(c, :types)))
    )
    if length(holders) == 1
      first(holders)
    end
  end
  if owner.nil? or variant_of(get(tables(c, :types), owner), name).nil?
    refuse("the pattern `.#{name}`")
  end
  d = get(tables(c, :types), owner)
  v = d.variants[variant_of(d, name)]
  vars = zip_vars(
    d.params,
    if t != nil and t.n == owner
      t.a
    else
      []
    end
  )
  parts = field_patterns(c, env, p, d, v.fields, vars, x)
  j = joined(parts)
  {holds: also(call_rt("is-a", [x, owner, name]), j.holds), binds: j.binds}
end

def field_patterns(c, env, p, d, fields, vars, x)
  if p.k == :call
    map(
      fn(i)
        inner_pattern(
          c,
          env,
          p.args[i],
          call_rt("field-at", [x, i]),
          settle(c, d.ns, fields[i].type, vars)
        )
      end,
      range(length(p.args))
    )
  elsif p.k == :make
    retsu::flat_map(
      p.fields,
      fn(f)
        if f.k != :label
          []
        else
          i = seat(f.name, map((y) -> y.name, fields))
          if i.nil?
            refuse("the field `#{f.name}` in a pattern")
          end
          [
            inner_pattern(
              c,
              env,
              f.e,
              call_rt("field-at", [x, i]),
              settle(c, d.ns, fields[i].type, vars)
            )
          ]
        end
      end
    )
  else
    []
  end
end

def named_pattern(c, env, p, x, t)
  head = if p.k == :make
    p.of
  elsif p.k == :call
    p.f
  else
    p
  end
  path = path_of(env, head)
  if path.nil?
    refuse("a pattern built from an expression")
  end
  full = resolve(c, :types, ns_of(env), path)
  if full.nil? and member?(path, %w[Some None Ok Err])
    variant_pattern(c, env, p, path, t, x)
  elsif member?(full, HELD) and p.k == :make
    held = find(p.fields, (f) -> f.k == :label and member?(f.name, STORES))
    inner_pattern(c, env, held.e, x, t)
  elsif full != nil
    d = get(tables(c, :types), full)
    j = joined(
      field_patterns(
        c,
        env,
        p,
        d,
        d.fields,
        zip_vars(
          d.params,
          if t != nil and t.n == full
            t.a
          else
            []
          end
        ),
        x
      )
    )
    {holds: also(call_rt("is-a", [x, full, nil]), j.holds), binds: j.binds}
  else
    owner = resolve(c, :types, ns_of(env), butlast_name(path))
    if owner.nil?
      v = low(c, env, p, t)
      {holds: [sym("equal?"), x, v[0]], binds: []}
    else
      variant_pattern(
        c,
        env,
        p,
        last(split(path, ".")),
        if t != nil and t.n == owner
          t
        else
          ty(owner, [])
        end,
        x
      )
    end
  end
end

def arms(c, env, x, t, as, otherwise, want)
  if length(as) == 0
    [otherwise, NEVER]
  else
    a = first(as)
    p = pattern(c, env, a.pattern, x, t)
    env2 = bound(env, p.binds)
    body = if a.body.k == :again
      [call_rt("fail", [x]), NEVER]
    else
      low(c, env2, a.body, want)
    end
    after_it = arms(c, env, x, t, rest(as), otherwise, either(want, body[1]))
    form = if a.guard.nil?
      if p.holds == true
        wrapped(p.binds, body[0])
      else
        if_of(p.holds, wrapped(p.binds, body[0]), after_it[0])
      end
    else
      n = fresh(c, "next")
      inner = wrapped(p.binds, holding(c, env2, a.guard, (_) -> body[0], [n]))
      let_in(
        n,
        thunk(after_it[0]),
        if p.holds == true
          inner
        else
          if_of(p.holds, inner, [n])
        end
      )
    end
    [form, either(body[1], after_it[1])]
  end
end

def ask(c, env, e, want)
  cell_put(c.fallible, false)
  v = low(
    c,
    env,
    if e.e.k == :call
      assoc(e.e, :asked, want)
    else
      e.e
    end,
    nil
  )
  if cell_get(c.fallible)
    cell_put(c.fallible, false)
    v
  elsif optional?(v[1])
    x = fresh(c, "ask")
    ret = env["#ret"]
    good = if v[1].n == "std.Option"
      "Some"
    else
      "Ok"
    end
    bad = if ret != nil and ret.n == v[1].n
      cell_put(env["#leaves"], true)
      call_rt("leave", [x])
    elsif good == "Ok"
      call_rt("fail", [call_rt("field-at", [x, 0])])
    else
      refuse("`?` on an option in a function that answers none")
    end
    [
      let_in(
        x,
        v[0],
        if_of(
          call_rt("is-a", [x, v[1].n, good]),
          call_rt("field-at", [x, 0]),
          bad
        )
      ),
      arg(v[1], 0)
    ]
  elsif want != nil and not known?(v[1])
    low(c, env, e.e, want)
  else
    v
  end
end

def try_expr(c, env, e, want)
  ran = faulted(c, () -> low(c, env, e.body, want))
  b = ran[0]
  x = fresh(c, "e")
  r = arms(c, env, x, ran[1], e.arms, call_rt("fail", [x]), either(want, b[1]))
  [call_rt("guarded", [thunk(b[0]), fun_of([x], r[0])]), either(b[1], r[1])]
end

def in_loop(env, breaks, states)
  assoc(
    assoc(
      assoc(assoc(env, "#hops", cell(false)), "#broke", cell(nil)),
      "#breaks",
      breaks
    ),
    "#states",
    states
  )
end

def while_expr(c, env, e)
  env2 = in_loop(env, nil, [])
  test_type = cell(nil)
  on = fresh(c, "on")
  body = holding(
    c,
    env2,
    e.c,
    fn(env3)
      b = low(c, env3, e.body, nil)
      [sym("begin"), b[0], true]
    end,
    false
  )
  cell_put(test_type, on)
  [
    if cell_get(env2["#hops"])
      call_rt(
        "looped",
        [thunk([sym("begin"), if_of(body, nil, call_rt("stop", [nil]))]), false]
      )
    else
      [sym("while"), body, nil]
    end,
    UNIT
  ]
end

@doc """
iterated: what a `for` walks, as a list form and the type of its elements.
"""
def iterated(c, env, e)
  if e.k == :range
    l1 = low(c, env, e.l, nil)
    r = low(c, env, e.r, l1[1])
    l = if known?(l1[1])
      l1
    else
      low(c, env, e.l, r[1])
    end
    [call_rt("span", [l[0], r[0], e.closed]), either(l[1], r[1])]
  else
    v = low(c, env, e, nil)
    if v[1] != nil and v[1].n == "str"
      refuse("a walk over a text")
    end
    [v[0], arg(v[1], 0)]
  end
end

def for_expr(c, env, e, want)
  s = iterated(c, env, e.source)
  own = if e.source.k != :range
    low(c, env, e.source, nil)[1]
  end
  if own != nil and user_type?(own) and method_fn(c, own, "next") != nil
    low(c, env, by_next(c, e), want)
  else
    for_items(c, env, e, s, want)
  end
end

@doc """
by_next: a walk over a value that says itself what comes next, as the loop that asks it.
"""
def by_next(c, e)
  it = fresh(c, "walk")
  {
    k: :block,
    body: [
      {
        k: :let,
        pattern: {k: :id, n: it},
        type: nil,
        value: e.source,
        other: nil
      },
      {
        k: :loop,
        states: [],
        body: {
          k: :block,
          body: [
            {
              k: :match,
              e: {
                k: :call,
                f: {k: :field, o: {k: :id, n: it}, n: "next"},
                args: [],
                targs: []
              },
              arms: [
                {
                  pattern: {
                    k: :call,
                    f: {k: :variant, n: "Some"},
                    args: [e.pattern],
                    targs: []
                  },
                  guard: nil,
                  body: e.body
                },
                {
                  pattern: {k: :variant, n: "None"},
                  guard: nil,
                  body: {k: :break, e: e.other}
                }
              ]
            }
          ]
        }
      }
    ]
  }
end

@doc """
loop_end: what a loop that no `break` left answers with: its `else`, or nothing.
"""
def loop_end(c, env, e, want)
  if e.other.nil?
    [nil, UNIT]
  else
    low(c, env, e.other, want)
  end
end

def for_items(c, env, e, s, want)
  x = fresh(c, "x")
  seen = either(typed(c, env, e.type), s[1])
  elem = if e.pattern.k == :id and not known?(seen)
    later(c, env, e.pattern.n, x, seen, e.body)
  else
    seen
  end
  env2 = in_loop(env, want, [])
  if e.edits
    refuse_unless(e.pattern.k == :id, "a pattern over elements it edits")
    b = low(c, bind(env2, e.pattern.n, x, elem, true), e.body, nil)
    other = loop_end(c, env, e, want)
    t = fresh(c, "put")
    t2 = fresh(c, "xs")
    [
      begin_of(
        [
          let_in(
            t,
            fun_of([t2], put_place(c, env, e.source, t2)),
            call_rt("edited", [s[0], fun_of([x], b[0]), t, thunk(other[0])])
          )
        ]
      ),
      either(want, other[1])
    ]
  else
    p = pattern(c, env, e.pattern, x, elem)
    b = low(c, bound(env2, p.binds), e.body, nil)
    f = fun_of([x], wrapped(p.binds, b[0]))
    other = loop_end(c, env, e, want)
    if cell_get(env2["#hops"])
      [
        if e.source.k == :range
          call_rt("count-loop", append(rest(s[0]), [f, thunk(other[0])]))
        else
          call_rt("for-loop", [s[0], f, thunk(other[0])])
        end,
        either(want, other[1])
      ]
    else
      walk = if e.source.k == :range
        count_walk(c, rest(s[0]), x, wrapped(p.binds, b[0]))
      else
        call_rt("each-of", [s[0], f])
      end
      [[sym("begin"), walk, other[0]], other[1]]
    end
  end
end

def loop_expr(c, env, e, want)
  states = reduce(
    fn(acc, s)
      t = typed(c, env, s.type)
      v = low(c, env, s.e, t)
      append(
        acc,
        [
          {
            name: s.name,
            s: fresh(c, "v_#{s.name}"),
            form: v[0],
            t: either(t, v[1])
          }
        ]
      )
    end,
    [],
    e.states
  )
  env2 = in_loop(bound(env, states), want, states)
  b = low(c, env2, e.body, want)
  form = call_rt("looped", [thunk(b[0]), length(states) > 0])
  [
    wrapped(states, form),
    if known?(want)
      want
    elsif cell_get(env2["#broke"]) != nil
      cell_get(env2["#broke"])
    elsif b[1] != nil and b[1].n != "()" and b[1] != NEVER
      b[1]
    else
      want
    end
  ]
end

def continue_expr(c, env, e)
  cell_put(env["#hops"], true)
  states = env["#states"]
  if length(e.args) > length(states)
    refuse("a `continue` with #{length(e.args)} values")
  end
  news = map(
    (i) -> [fresh(c, "n"), low(c, env, e.args[i], states[i].t)[0]],
    range(length(e.args))
  )
  sets = map((i) -> [sym("set!"), states[i].s, news[i][0]], range(length(news)))
  [[sym("let"), news, begin_of(append(sets, [call_rt("again", [])]))], NEVER]
end

QUIET = %w[tasks.Tasks.Deterministic tasks.PoolTasks mem.Arena Arena rt.RtSys]

@doc """
provide: tatara-lisp's module export. A bidama exports every def.
"""
def supply(c, env, e, want)
  r = low(c, env, e.body, want)
  form = reduce(
    (body, l) -> call_rt("provided", [layer_form(c, env, l), thunk(body)]),
    r[0],
    reverse(
      wired(c, retsu::flat_map(e.layers, (l) -> spread_layers(c, env, l)), [])
    )
  )
  [form, r[1]]
end

@doc """
wired: the layers of one `provide` in the order they stand: as written, but a layer that needs a service waits for the one in the same list that gives it.
"""
def wired(c, left, placed)
  if length(left) == 0
    placed
  else
    at = find(range(length(left)), (i) -> not waits?(c, left, i, placed)) or 0
    wired(
      c,
      append(take(at, left), drop(at + 1, left)),
      append(placed, [left[at]])
    )
  end
end

def waits?(c, left, i, placed)
  own = served(c, left[i])
  any?(
    fn(s)
      not any?((l) -> member?(s, served(c, l)), placed) and
        any?(
          fn(j)
            theirs = served(c, left[j])
            j > i and
              member?(s, theirs) and
              not any?((o) -> member?(o, theirs), own)
          end,
          range(length(left))
        )
    end,
    services_named(c, layer_part(left[i], :needs), left[i])
  )
end

def layer_part(l, key)
  if l[:layer].nil?
    []
  else
    value_or(get(l.layer, key), [])
  end
end

def served(c, l)
  services_named(c, layer_part(l, :services), l)
end

def services_named(c, ts, l)
  map((t) -> resolve(c, :services, l.layer.ns, t.n) or t.n, ts)
end

@doc """
spread_layers: a layer as written, or the layers a bundle stands for.
"""
def spread_layers(c, env, l)
  if l.k == :set
    spread_layers(c, env, l.r)
  else
    head = if l.k == :call
      l.f
    else
      l
    end
    p = path_of(env, head)
    if p.nil?
      refuse("a layer chosen by an expression")
    end
    full = resolve(c, :layers, ns_of(env), p)
    d = if full != nil
      get(tables(c, :layers), full)
    end
    quiet = replace(
      if full.nil?
        p
      else
        full
      end,
      "std.",
      ""
    )
    if member?(quiet, QUIET)
      [{quiet:}]
    elsif d.nil? and resolve(c, :services, ns_of(env), p) != nil
      [{quiet:}]
    elsif d.nil?
      refuse("the layer `#{p}`")
    elsif d.k == :bundle
      retsu::flat_map(
        d.items,
        (t) -> spread_layers(c, assoc(env, "#ns", d.ns), {k: :id, n: t.n})
      )
    else
      args = if l.k == :call
        l.args
      else
        []
      end
      [{full:, layer: d, args:}]
    end
  end
end

def layer_form(c, env, l)
  if l[:quiet] != nil
    call_rt("quiet", [l.quiet])
  else
    d = l.layer
    wants = map((p) -> settle(c, d.ns, p.type, {}), d.params)
    passed(
      c,
      env,
      every_argument(d, l.full, l.args),
      wants,
      map((p) -> p.mode, d.params),
      (xs) -> cons(wanted(c, l.full), xs)
    )
  end
end

@doc """
at_home: a layer that reads short names where its own name lives: `std.sys.SystemFs`, written in a file of `std`, finds `std.sys.io_of` as `io_of`.

    at_home({ns: "std", name: "std.sys.SystemFs"}).ns #=> "std.sys"
"""
def at_home(d)
  up = if d.nil?
    ""
  else
    join(butlast(split(d.name, ".")), ".")
  end
  if up != "" and starts_with?(up, value_or(d.ns, ""))
    assoc(d, :ns, up)
  else
    d
  end
end

@doc """
layer_maker: a layer as a function of its parameters that answers a fresh provider: its services, and each operation over the layer's own state.
"""
def layer_maker(c, d)
  base = {
    "#ns" => d.ns,
    "#vars" => {},
    "#hops" => cell(false),
    "#states" => [],
    "#leaves" => cell(false)
  }
  ps = map(
    fn(p)
      {
        name: p.name,
        s: fresh(c, "v_#{p.name}"),
        t: settle(c, d.ns, p.type, {}),
        box: p.mode == "mut"
      }
    end,
    d.params
  )
  held = map((p) -> assoc(p, :box, true), ps)
  given = map(
    fn(p)
      [
        p.s,
        if p.box
          p.s
        else
          [sym("cell"), p.s]
        end
      ]
    end,
    ps
  )
  start = reduce((v, p) -> bind(v, p.name, p.s, p.t, true), base, held)
  states = reduce(
    fn(acc, m)
      t = settle(c, d.ns, m.type, {})
      v = low(c, acc[0], m.value, t)
      s = fresh(c, "v_#{m.name}")
      [
        bind(acc[0], m.name, s, either(t, v[1]), true),
        append(acc[1], [[s, [sym("cell"), v[0]]]])
      ]
    end,
    [start, []],
    filter((m) -> m.k == :state, d.members)
  )
  env = states[0]
  undo = map(
    (m) -> thunk(low(c, env, m.value, nil)[0]),
    filter((m) -> m.k == :defer, d.members)
  )
  ops = map(
    fn(m)
      r = lowered(
        c,
        () -> function_in(c, assoc(assoc(m, :ns, d.ns), :self, nil), env),
        names_for(length(m.params))
      )
      list_of([m.name, r.form])
    end,
    filter((m) -> m.k == :fn and m.body != nil, d.members)
  )
  names = map(
    fn(t)
      n = resolve(c, :services, d.ns, t.n)
      if n.nil?
        t.n
      else
        n
      end
    end,
    d.services
  )
  fun_of(
    map((p) -> p.s, ps),
    [
      sym("let*"),
      append(given, states[1]),
      call_rt(
        "provider",
        [
          list_of(names),
          list_of(ops),
          find(d.members, (m) -> m.k == :rest) != nil,
          list_of(undo)
        ]
      )
    ]
  )
end

@doc """
operation: the service and the declaration of the operation a dotted name calls, or nil.
"""
def operation(c, env, p)
  owner = butlast_name(p)
  s = if owner != ""
    resolve(c, :services, ns_of(env), owner)
  end
  if s != nil
    d = get(tables(c, :services), s)
    m = find(d.members, (x) -> x.k == :fn and x.name == last(split(p, ".")))
    if m != nil
      {service: s, op: assoc(m, :ns, d.ns), default: d.default}
    end
  end
end

@doc """
spare_layer: the layer that answers a service no one provides: its own default, else the one named `SERVICE.Host`, else none.
"""
def spare_layer(c, o)
  full = if starts_with?(o.service, "std.tasks.") and not own_tasks?(c)
    nil
  elsif o.default != nil
    resolve(c, :layers, o.op.ns, o.default.n)
  elsif holds?(c, :layers, "#{o.service}.Host")
    "#{o.service}.Host"
  end
  if full != nil
    wanted(c, full)
  end
end

def perform(c, env, e, o)
  d = o.op
  if length(e.args) != length(d.params)
    refuse("#{length(e.args)} arguments for `#{o.service}.#{d.name}`")
  end
  wants = map((q) -> settle(c, d.ns, q.type, {"#open" => d.tparams}), d.params)
  base = if d.body != nil and d.body.k != :str
    key = "#{o.service}.#{d.name}"
    if get(tables(c, :fns), key).nil?
      keep(c, :fns, key, assoc(assoc(d, :self, nil), :body, d.body))
    end
    wanted(c, key)
  elsif d.body != nil and not any?((x) -> not string?(x), d.body.parts)
    if member?("fork", d.body.parts)
      cell_put(c.forks, true)
    end
    name = if fails?(d)
      join(d.body.parts, "")
    else
      "-#{join(d.body.parts, "")}"
    end
    shape = if d.ret != nil
      find(C_SHAPES, (k) -> contains?(type_text(d.ret), "std.ffi.#{k}"))
    end
    if d.ret != nil and contains?(type_text(d.ret), "CStr")
      "*#{name}"
    elsif shape != nil
      "=#{shape}=#{name}"
    else
      name
    end
  end
  spare = spare_layer(c, o)
  form = passed(
    c,
    env,
    e.args,
    wants,
    map((q) -> q.mode, d.params),
    (xs) -> call_rt("perform", [o.service, d.name, list_of(xs), spare, base])
  )
  cell_put(c.fallible, fails?(d))
  note_fails(c, d, {"#open" => d.tparams})
  [form, settle(c, d.ns, d.ret, {"#open" => d.tparams})]
end

@doc """
C_SHAPES: the records of one number that Blood's own `std.ffi` has for C's types; a C word answers the number, and the record is put round it.
"""
C_SHAPES = %w[CSize CSsize CLong CULong CNfds COff MutPtr Ptr]

@doc """
function: one function as the form of its lambda. A form this cannot lower makes a function that says so when it is called.
"""
def function(c, d)
  function_in(c, d, {})
end

def wraps?(d)
  any?(
    fn(a)
      a.name == "overflow" and length(a.args) > 0 and first(a.args).n == "wrap"
    end,
    value_or(d[:attrs], [])
  )
end

@doc """
named_in: the whole name of a function: its own name when that holds its namespace, or both joined.

    named_in({ns: "std.hash", name: "load"}) #=> "std.hash.load"
"""
def named_in(d)
  if d.ns.nil? or d.ns == "" or contains?(d.name, ".")
    d.name
  else
    "#{d.ns}.#{d.name}"
  end
end

def function_in(c, d, outer)
  if d.body.k == :intrinsic
    refuse("the intrinsic `#{d.body.name}` as a value")
  end
  base = reduce(
    (m, kv) -> assoc(m, kv[0], kv[1]),
    outer,
    [
      ["#ns", d.ns],
      [
        "#fails",
        retsu::flat_map(
          filter((k) -> k.kind == "fails", d.checks),
          (k) -> value_or(k[:types], [])
        )
      ],
      [
        "#vars",
        self_bound(d, assoc(value_or_empty(d[:vars]), "#open", d.tparams), c)
      ],
      ["#hops", cell(false)],
      ["#states", []]
    ]
  )
  ps = map(
    fn(p)
      {
        name: p.name,
        s: fresh(c, "v_#{p.name}"),
        t: settle(c, d.ns, p.type, base["#vars"]),
        box: p.mode == "mut"
      }
    end,
    d.params
  )
  env = lending(
    reduce((v, p) -> bind(v, p.name, p.s, p.t, p.box), base, ps),
    d.params
  )
  holds = map(
    fn(k)
      call_rt(
        "assert-true",
        [low(c, env, k.e, BOOL)[0], "requires #{named_in(d)}"]
      )
    end,
    filter((k) -> k.kind == "requires", d.checks)
  )
  held = cell_get(c.wraps)
  cell_put(c.wraps, wraps?(d))
  body = body_of(c, env, whole(d.body), settle(c, d.ns, d.ret, base["#vars"]))
  cell_put(c.wraps, held)
  ret = settle(c, d.ns, d.ret, base["#vars"])
  ends = map(
    fn(k)
      if k.e.k == :closure
        closure(c, env, k.e, fn_type([ret], BOOL))[0]
      else
        fun_of([fresh(c, "out")], low(c, env, k.e, BOOL)[0])
      end
    end,
    filter((k) -> k.kind == "ensures", d.checks)
  )
  whole_body = if length(ends) == 0
    body[0]
  else
    call_rt("ensured", [body[0], list_of(ends), "ensures #{named_in(d)}"])
  end
  fun_of(map((p) -> p.s, ps), begin_of(append(holds, [whole_body])))
end

def lowered(_c, build, params)
  {form: build(), why: nil}
rescue :unabsorbed as e
  {form: fun_of(params, call_rt("missing", [e.message])), why: e.message}
rescue e
  {
    form: fun_of(params, call_rt("missing", ["lowering broke: #{e.message}"])),
    why: "lowering broke: #{e.message}"
  }
end

def value_or_empty(m)
  if m.nil?
    {}
  else
    m
  end
end

def names_for(n)
  map((i) -> sym("skip-#{i}"), range(n))
end

def definition(c, w)
  name = w.full
  d = get(tables(c, :fns), name)
  l = at_home(get(tables(c, :layers), name))
  r = if d.nil? and l != nil
    lowered(c, () -> layer_maker(c, l), names_for(length(l.params)))
  elsif d.nil?
    constant(c, get(tables(c, :consts), name))
  else
    lowered(
      c,
      () -> function(c, assoc(d, :vars, w.vars)),
      names_for(length(d.params))
    )
  end
  if r.why != nil and c.traced
    write_stderr(unlines(["#{name}: #{r.why}"]))
  end
  {name:, form: r.form, why: r.why, fixed: r[:fixed] == true}
end

def constant(c, d)
  env = {
    "#ns" => d.ns,
    "#vars" => {},
    "#hops" => cell(false),
    "#states" => [],
    "#leaves" => cell(false)
  }
  r = lowered(
    c,
    () -> thunk(low(c, env, d.value, settle(c, d.ns, d.type, {}))[0]),
    []
  )
  {form: r.form, why: r.why, fixed: true}
end

def seeds_of(d)
  filter((p) -> p.name == "seed" and d.kind == "test", d.params)
end

@doc """
TRIALS: a property of Blood's: its body runs 100 times, each time with a tape of its own that `std.Gen` draws from.
"""
TRIALS = join(
  [
    "{ for prop_trial in 0u64..100u64 {",
    "let prop_hand = std.gen.open(std.gen.State { tape: std.tape.fresh(prop_trial), events: [] });",
    "provide { std.Gen.Memory(prop_hand) } { prop_body };",
    "let _ = std.gen.close(move prop_hand) } }"
  ],
  " "
)

def grafted(x, name, node)
  if list?(x)
    map((e) -> grafted(e, name, node), x)
  elsif map?(x) and x[:k] == :id and x[:n] == name
    node
  elsif map?(x)
    reduce(
      (m, kv) -> assoc(m, kv[0], grafted(kv[1], name, node)),
      {},
      map_entries(x)
    )
  else
    x
  end
end

@doc """
property_body: a property's body, run for each trial, with what it is given drawn first and its `where` asked.
"""
def property_body(d)
  drawn = map(
    (p) -> given_as(p.name, p.type, expression("std.Gen.any()")),
    d.params
  )
  asked = if d.guard.nil?
    whole(d.body)
  else
    {
      k: :if,
      c: d.guard,
      yes: whole(d.body),
      no: {k: :block, body: [{k: :unit}]}
    }
  end
  grafted(
    expression(TRIALS),
    "prop_body",
    {k: :block, body: append(drawn, [asked])}
  )
end

@doc """
tape_of: the call that makes Blood's own tape from a seed.
"""
def tape_of(seed)
  {
    k: :call,
    f: {
      k: :field,
      o: {k: :field, o: {k: :id, n: "std"}, n: "tape"},
      n: "fresh"
    },
    targs: [],
    args: [seed]
  }
end

def given_as(name, type, value)
  {k: :let, pattern: {k: :id, n: name}, type:, value:, other: nil}
end

@doc """
drawn_as: the value of a type that Blood's own `std.Draw` makes from a tape.
"""
def drawn_as(type, tape)
  {
    k: :call,
    f: {k: :field, o: {k: :field, o: {k: :id, n: "std"}, n: "Draw"}, n: "draw"},
    targs: [type],
    args: [{k: :mut, e: {k: :id, n: tape}}]
  }
end

@doc """
test_body: a test's body with its layers around it and what it is given made before it: a tape Blood fills from the seed, or a value drawn from one.
"""
def test_body(d)
  extra = filter((p) -> p.name != "seed" and d.kind == "test", d.params)
  tape = tape_of({k: :id, n: "seed"})
  tape? = (p) -> last(split(p.type.n, ".")) == "Tape"
  own = if length(filter(tape?, extra)) == length(extra)
    []
  else
    [given_as("#tape", nil, tape)]
  end
  made = map(
    fn(p)
      if tape?(p)
        given_as(p.name, nil, tape)
      else
        given_as(p.name, p.type, drawn_as(p.type, "#tape"))
      end
    end,
    extra
  )
  tapes = append(own, made)
  body = if d.kind == "prop"
    property_body(d)
  else
    {k: :block, body: append(tapes, whole(d.body).body)}
  end
  if length(d.layers) == 0
    body
  else
    {k: :provide, layers: d.layers, body:}
  end
end

@doc """
left_out: why Blood itself leaves a test out on this machine, or nil when it runs it.
"""
def left_out(d)
  skip = find(value_or(d[:attrs], []), (a) -> a.name == "skip")
  target = find(value_or(d[:attrs], []), (a) -> a.name == "target")
  if skip != nil
    "skipped by its own attribute"
  elsif target != nil and not contains?(to_s(target.args), "macos")
    "for another system"
  end
end

@doc """
tests: the tests of a program, each with why Blood leaves it out here, if it does.
"""
def tests(its)
  map(
    fn(d)
      {name: d.name, seeded: length(seeds_of(d)) > 0, left: left_out(d), d:}
    end,
    filter((i) -> i.k == :test, its)
  )
end

@doc """
entry_form: a program's `main` as a form that takes nothing.
"""
def entry_form(c)
  names = filter(
    (n) -> n == "main" or ends_with?(n, ".main"),
    map(first, map_entries(cell_get(c.fns)))
  )
  if names == []
    raise(:unabsorbed, "a program with no main")
  end
  [sym("lambda"), [], [wanted(c, first(names))]]
end

@doc """
test_form: one test as a function of its seed.
"""
def test_form(c, d)
  lowered(
    c,
    fn()
      function(
        c,
        {
          ns: d.ns,
          tparams: [],
          params: seeds_of(d),
          checks: [],
          body: test_body(d),
          ret: UNIT
        }
      )
    end,
    names_for(length(seeds_of(d)))
  ).form
end

test "a number with no size yet takes one, inside a tuple too"
  assert sized(ty("()", [LIT, ty("str", [])])) == ty("()", [U64, ty("str", [])])
  assert sized(nil).nil?
end

test "an array's trait methods are filed by its length, and a list's by none"
  four = {n: "Vec", a: [U64], size: {k: :num, s: "4"}}
  assert own_name(four) == "array4"
  assert own_name(ty("Vec", [U64])) == "Vec"
  assert filed("array4") == "Vec"
  assert filed("app.array4") == "array4"
end

test "a contract names its function in full"
  assert named_in({ns: "std.hash", name: "load"}) == "std.hash.load"
  assert named_in({ns: "std", name: "std.Map.new"}) == "std.Map.new"
  assert named_in({ns: "", name: "main"}) == "main"
end

test "only Blood's labelled assertion has a label"
  said = {k: :str, parts: ["broke"]}
  tag = {k: :call, f: {k: :id, n: "std.test.fail_msg_tag"}, args: [said]}
  empty = {k: :str, parts: []}
  assert failure_label({k: :bin, op: "==", l: tag, r: empty}) == said
  assert failure_label({k: :bin, op: "==", l: empty, r: empty}).nil?
  assert failure_label({k: :id, n: "ok"}).nil?
end

test "a deriver's outputs are read as it wrote them"
  assert spelled_text({k: :str, parts: ["struct {T}.Rows"]}) ==
    "struct {T}.Rows"
  assert spelled_text({k: :id, n: "x"}) == ""
end

test "spelled"
  assert spelled(
    {k: :bin, op: "==", l: {k: :id, n: "a"}, r: {k: :num, s: "1"}}
  ) == "a == 1"
end

test "int?"
  assert int?(ty("u64", [])) == true
end

test "at_home"
  assert at_home({ns: "std", name: "std.sys.SystemFs"}).ns == "std.sys"
end

test "self_in"
  assert self_in(
    {n: "buf", a: [{n: "Self", a: []}]},
    {n: "buf", a: [{n: "u8", a: []}]}
  ).n == "u8"
end

@doc """
refusals: why each definition a program's tests reach is refused, once every one of them is lowered; `[]` when none is.

    refusals("test \"one\" { assert 1 + 1 == 2 }") #=> []
"""
def refusals(text)
  its = items(text)
  c = program(its, (_key) -> [], false)
  map((t) -> test_form(c, t.d), tests(its))
  refused_after(c, 0)
end

def refused_after(c, done)
  asked = drop(done, map_entries(cell_get(c.asked)))
  if asked == []
    []
  else
    said = filter((d) -> d.why != nil, map((kv) -> definition(c, kv[1]), asked))
    append(
      map((d) -> "#{d.name}: #{d.why}", said),
      refused_after(c, done + length(asked))
    )
  end
end

test "every definition a program's tests reach is lowered"
  assert refusals(
    unlines(
      [
        "struct Point { x: i64, y: i64 }",
        "struct Boxed<T> { item: T, few: [T; 2] }",
        "enum Shape { Dot, Ring(u64), Rect { w: u64, h: u64 }, Many(Vec<Shape>) }",
        "enum Level { Low, High }",
        "struct Lost { at: u64 }",
        "struct Full {}",
        "type Small = u64 where self < 100",
        "const LIMIT: u64 = 10",
        "const NAMES: [str; 2] = [\"a\", \"b\"]",
        "trait Area { fn area(s: Self) -> u64; fn twice(s: Self) -> u64 { s.area() * 2 } }",
        "impl Area for Shape { fn area(s: Self) -> u64 { match s { Shape.Dot => 0, Shape.Ring(r) => 3 * r * r, Shape.Rect { w, h } => w * h, Shape.Many(xs) => { let t: u64 = 0; for x in xs { t += x.area() }; t } } } }",
        "impl Area for u64 { fn area(s: Self) -> u64 { s } }",
        "fn Point.sum(p: Point) -> i64 { p.x + p.y }",
        "fn Point.move_by(mut p: Point, d: i64) { p.x += d; p.y = p.y + d }",
        "fn largest<T: Area>(xs: Vec<T>) -> u64 { let best: u64 = 0; for x in xs { if x.area() > best { best = x.area() } }; best }",
        "fn find(xs: Vec<u64>, want: u64) -> u64 fails { Lost, Full } { let i: u64 = 0; while i < xs.len() { if xs[i] == want { return i }; i += 1; if i > 50 { fail Full {} } }; fail Lost { at: i } }",
        "fn safe(xs: Vec<u64>, want: u64) -> i64 { try { let i = find(xs, want)?; i.to_i64() } catch { Lost { at } => 0 - at.to_i64(), Full {} => 99 } }",
        "fn each(n: u64, f: |u64| -> u64) -> u64 { let t: u64 = 0; for i in 0..n { t += f(i) }; t }",
        "fn odd(n: u64) -> Option<u64> { if n % 2 == 1 { .Some(n) } else { .None } }",
        "fn grade(n: u64) -> str { match n { 0 => \"none\", 1 | 2 => \"few\", m if m > LIMIT => \"many\", _ => \"some\" } }",
        "service Clock { fn now() -> u64; fn name() -> str }",
        "layer Fixed: Clock { fn now() -> u64 { 7 } fn name() -> str { \"fixed\" } }",
        "fn later(d: u64) -> u64 needs { Clock } { Clock.now() + d }",
        "test \"values\" { let p = Point { x: 1, y: 2 }; p.move_by(3); assert p.sum() == 9; assert p == Point { x: 4, y: 5 }; let q = Point { ..p, y: 0 }; assert q.x == 4 && q.y == 0 }",
        "test \"shapes\" { let s = Shape.Many([Shape.Dot, Shape.Ring(2), Shape.Rect { w: 2, h: 3 }]); assert s.area() == 18; assert s.twice() == 36; assert largest([1u64, 5u64, 3u64]) == 5; assert Shape.Dot != Shape.Ring(1) }",
        "test \"faults\" { assert safe([4, 5, 6], 5) == 1; assert safe([4], 9) == 0 - 1; assert (find([1], 3) ?? 8) == 8 }",
        "test \"closures\" { let k: u64 = 3; assert each(4, |i| i * k) == 18; assert each(3) { i => i + 1 } == 6 }",
        "test \"options\" { assert odd(3) is .Some(3); assert odd(4) is .None; assert (odd(4) ?? 1) == 1; if odd(5) is .Some(v) { assert v == 5 } else { assert false } }",
        "test \"matches\" { assert grade(0) == \"none\" && grade(2) == \"few\" && grade(11) == \"many\" && grade(5) == \"some\"; let t = (1u8, \"x\"); let (a, b) = t; assert a == 1u8 && b == \"x\" && t.0 == 1u8 }",
        "test \"loops\" { let t: u64 = 0; loop { t += 1; if t == 3 { continue }; if t > 5 { break } }; assert t == 6; for (i, n) in [(0u64, 5u64), (1u64, 6u64)] { t += i * n }; assert t == 12; for i in 0..=2 { t -= i }; assert t == 9 }",
        "test \"numbers\" { let a: u8 = 250; assert a.wrapping_add(10) == 4u8; assert a.to_u32() << 2 == 1000u32; assert a & 0xf == 10 && a | 1 == 251 && a ^ a == 0; assert !(1 > 2) && -3i64 < 0; assert 7 / 2 == 3u64 && 1.5 + 0.25 == 1.75 }",
        "test \"text\" { let n: u64 = 3; let s = \"n is ${n}!\"; assert s == \"n is 3!\"; assert s.len() == 7; assert NAMES[1] == \"b\"; let v: Vec<str> = []; v.push(\"z\"); v.push(\"y\"); assert v.len() == 2 && v[0] == \"z\" }",
        "test \"maps\" { let m: Map<str, u64> = Map.new(); m.insert(\"a\", 1); m.insert(\"b\", 2); assert m.get(\"b\") == 2; assert m.contains(\"a\") && m.len() == 2; let t: u64 = 0; for (k, v) in m { t += v + k.len() }; assert t == 5 }",
        "test \"layers\" { assert provide { Fixed } { later(3) } == 10; provide { Fixed } { assert Clock.name() == \"fixed\" } }",
        "test \"generic\" { let b = Boxed<u8> { item: 1u8, few: [2u8, 3u8] }; assert b.few[1] == 3u8 && b.item == 1u8; let l: Level = .High; assert l == Level.High; let n: Small = 5; assert n + 1 == 6 }"
      ]
    )
  ) == []
end
