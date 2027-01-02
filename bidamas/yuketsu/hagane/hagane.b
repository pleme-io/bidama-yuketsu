@moduledoc """
hagane (鋼, steel): a Blood program as blue source that compiles to machine code. Blood's names change, its loops leave early and its `mut` arguments come back changed; `kuzushi/steps` turns each into a definition that changes nothing, and blue checks, runs and compiles the source like any other. A form with no meaning here is refused by name, never guessed.

    cast("namespace a\nfn twice(n: i64) -> i64 { n * 2 }") #=> "def twice(n: Int) -> Int\n(n * 2)\nend\n"
"""

use("kuzushi/front", [:pair_value])
use("kuzushi/steps", %i[nothing_of tuple_form tuple_name unstepped])
use("kuzushi/written", [:written])
use("moji", [:substring])
use("retsu", %i[first flat_map rest])
use("tsugiki/haba", [:number_bits])
use("yuketsu/kumu", [:items])

@doc """
KINDS: Blood's numbers and the kind each is held as.
"""
KINDS = [
  ["bits64", :bits],
  ["f64", :float],
  ["i16", :i16],
  ["i32", :i32],
  ["i64", :int],
  ["i8", :i8],
  ["isize", :int],
  ["u16", :u16],
  ["u32", :u32],
  ["u64", :whole],
  ["u8", :byte],
  ["usize", :whole]
]

@doc """
ENDS: the least and the most of each kind that is narrower than the word.
"""
ENDS = [
  [:byte, [0, 255]],
  [:i16, [-32768, 32767]],
  [:i32, [-2_147_483_648, 2_147_483_647]],
  [:i8, [-128, 127]],
  [:u16, [0, 65535]],
  [:u32, [0, 4_294_967_295]]
]

INTS = %i[bits byte i16 i32 i8 int u16 u32 whole]

@doc """
SIZES: how many bits each kind has, and whether it is signed. :bits and :whole are both Blood's u64: :whole is one this program never takes past the largest Int, :bits one that may be, held as the Int with the same bits (tsugiki/haba).
"""
SIZES = [
  [:bits, [64, "#f"]],
  [:byte, [8, "#f"]],
  [:i16, [16, "#t"]],
  [:i32, [32, "#t"]],
  [:i8, [8, "#t"]],
  [:int, [64, "#t"]],
  [:u16, [16, "#f"]],
  [:u32, [32, "#f"]],
  [:whole, [64, "#f"]]
]

UNSIGNED = [
  %w[+ tsugiki/haba/add_u64],
  %w[- tsugiki/haba/sub_u64],
  %w[* tsugiki/haba/mul_u64],
  %w[/ tsugiki/haba/div_u64],
  %w[% tsugiki/haba/rem_u64]
]

WRAPPED = [
  %w[wrapping_add tsugiki/haba/wrap_add],
  %w[wrapping_mul tsugiki/haba/wrap_mul],
  %w[wrapping_sub tsugiki/haba/wrap_sub]
]

SIGNED = %i[i16 i32 i8 int]

BRANCHES = %i[block if match provide try]

QUIET_LAYERS = %w[std.sys.SystemEnv std.sys.SystemStdio std.mem.Arena]

COMPARED = [%w[== equal?], %w[!= not=], %w[< <], %w[<= <=], %w[> >], %w[>= >=]]

BITS = [%w[& bit_and], %w[| bit_or], %w[^ bit_xor]]

JOINED = [%w[&& and], %w[|| or]]

@doc """
STEEL: Blood's library words that have a form of their own here: the word, and the type it answers.
"""
STEEL = [
  ["std.sys.Stdio.eprintln", {word: "kiban/warn_line", t: :unit}],
  ["std.sys.Stdio.println", {word: "kiban/put_line", t: :unit}]
]

@doc """
FALLING: library words that can fail: the word, what it answers, and the number that stands for each failure.
"""
FALLING = [
  [
    "std.num.parse_u64",
    {
      word: "kiban/whole_of",
      t: :whole,
      faults: [["std.Malformed", -1], ["std.Overflow", -2]]
    }
  ]
]

def unsteeled(why)
  raise(:unsteeled, why)
end

@doc """
fun_name: a Blood function's name as blue holds it. blue runs a `main` of its own accord, so Blood's is another word, run once for its status.

    fun_name("main") #=> "%root/main_status"
"""
def fun_name(name)
  if name == "main"
    "%root/main_status"
  else
    "%root/#{name}"
  end
end

def sym(name)
  {sym: name}
end

def call(word, args)
  cons(sym(word), args)
end

@doc """
snake: a Blood type's name as blue writes a name.

    snake("TreeNode") #=> "tree_node"
    snake("Option<u8>") #=> "option_u8"
"""
def snake(name)
  plain_name = replace(
    replace(replace(replace(name, ", ", "_"), "<", "_"), ">", ""),
    ".",
    "_"
  )
  join(
    map(
      fn(i)
        ch = substring(plain_name, i, i + 1)
        low = downcase(ch)
        if low != ch and i > 0 and substring(plain_name, i - 1, i) != "_"
          "_#{low}"
        else
          low
        end
      end,
      range(length(plain_name))
    ),
    ""
  )
end

@doc """
metal: a Blood type as this level holds it: :whole (never below nothing), :bits (a u64 of any size), :int, a narrower number (ENDS), :float, :bool, :str, :bytes, :unit, {list: t}, or {rec: NAME}.

    metal({n: "Vec", a: [{n: "u64"}]}, {types: []}) #=> {list: :whole}
"""
def metal(t, c)
  n = t.n
  if pair_value(n, KINDS) != nil
    pair_value(n, KINDS)
  elsif n == "bool"
    :bool
  elsif n == "str"
    :str
  elsif n == "()"
    :unit
  elsif member?(n, LISTS)
    {list: metal(first(t.a), c)}
  elsif n == "std.bytes.Bytes"
    :bytes
  else
    key = type_key(t)
    own = pair_value(key, c.types)
    if own.nil?
      unsteeled("the type #{key}")
    elsif own[:picks] != nil
      {pick: key}
    else
      {rec: key}
    end
  end
end

@doc """
type_key: a Blood type as one text, what it is made of included.

    type_key({n: "Option", a: [{n: "u8", a: []}]}) #=> "Option<u8>"
"""
def type_key(t)
  if empty?(t[:a] or [])
    t.n
  else
    "#{t.n}<#{join(map(type_key, t.a), ", ")}>"
  end
end

@doc """
blue_type: that type as blue's own.

    blue_type({list: :float}) #=> [{sym: "List"}, {sym: "Float"}]
"""
def blue_type(t)
  if t == :unit or member?(t, INTS) or map?(t) and t[:pick] != nil
    sym("Int")
  elsif t == :float
    sym("Float")
  elsif t == :bool
    sym("Bool")
  elsif t == :str
    sym("Str")
  elsif t == :bytes
    [sym("List"), sym("Int")]
  elsif t[:list] != nil
    [sym("List"), blue_type(t.list)]
  else
    sym("%root/#{snake(t.rec)}")
  end
end

@doc """
path_name: a dotted path as one name, or nil when it is none.

    path_name({k: :field, n: "sys", o: {k: :id, n: "std"}}) #=> "std.sys"
"""
def path_name(e)
  if e.k == :id
    e.n
  elsif e.k == :field
    head = path_name(e.o)
    if head != nil
      "#{head}.#{e.n}"
    end
  end
end

def local(env, n)
  pair_value(n, env)
end

@doc """
OURS: the words of blue's own a cast program is written in. A Blood name that is one of them is given another.
"""
OURS = %w[
  add_u64
  and
  append
  assert
  assert_panics
  begin
  below
  bit_and
  bit_or
  bit_xor
  bits_to_float
  blue
  byte
  case
  concat
  converted
  count
  def
  defmacro
  div_in
  div_u64
  do
  else
  elsif
  end
  ensure
  equal?
  false
  fit
  fits
  floor
  fn
  if
  leave
  length
  let
  list
  map
  mod
  mul_u64
  next
  nil
  not
  nth
  or
  put_bytes
  put_int
  put_line
  put_text
  quote
  range
  rem_in
  rem_u64
  rescue
  return
  room
  shift_left
  shift_right
  shift_right_logical
  shl
  show_u64
  shr
  sqrt
  sub_u64
  sure
  test
  text_bytes
  to_float
  true
  turned
  unless
  unquote
  unquote_splice
  update_at
  use
  whole
  whole_of
  wrap_add
  wrap_mul
  wrap_sub
]

@doc """
own_name: a Blood name as the blue source spells it.

    map(own_name, %w[start end _i]) #=> ["start", "n_end", "n_i"]
"""
def own_name(n)
  if starts_with?(n, "_")
    "n#{n}"
  elsif member?(n, OURS)
    "n_#{n}"
  else
    n
  end
end

def fresh_name(c, n)
  used = cell_get(c.used)
  at = length(filter((x) -> x == n, used))
  cell_put(c.used, cons(n, used))
  own = own_name(n)
  if at == 0 and not member?(own, c.globals)
    own
  else
    "#{own}_v#{at}"
  end
end

def plain(n, t)
  {pre: [], n:, t:}
end

LISTS = %w[Vec buf]

@doc """
met: a value where its place is of type t. A u64 of any size that lands in one held as never past the largest Int is told by the place's name, so the place is made one that holds it (settled_types) and the program is cast again.
"""
def met(v, t, at, c)
  if v.t == :bits and t == :whole
    if at.nil?
      unsteeled("a u64 past the largest Int here")
    end
    cell_put(c.found, cons(at, cell_get(c.found)))
  elsif map?(v.t) and map?(t) and v.t[:list] == :bits and t[:list] == :whole
    cell_put(c.found, cons("[]", cell_get(c.found)))
  end
  v
end

def as_whole(v)
  if v.t == :bits
    {**v, n: call("kiban/whole", [v.n]), t: :whole}
  else
    v
  end
end

BITS64 = {n: "bits64", a: []}

def each_field(f, x)
  reduce((m, kv) -> assoc(m, kv[0], f(kv[1])), {}, map_entries(x))
end

def any_size(t, at, keys)
  if member?(at, keys) and (t.nil? or member?(t.n, %w[u64 usize]))
    BITS64
  else
    t
  end
end

def listed_sizes(x, keys)
  if list?(x)
    map((y) -> listed_sizes(y, keys), x)
  elsif not map?(x)
    x
  elsif member?("[]", keys) and
      member?(x[:n], LISTS) and
      list?(x[:a]) and
      length(x.a) == 1 and
      member?(x.a[0][:n], %w[u64 usize])
    {**x, a: [BITS64]}
  else
    each_field((y) -> listed_sizes(y, keys), x)
  end
end

@doc """
settled_types: a parsed file with the type of each named place that holds a u64 of any size written so.
"""
def settled_types(its, keys)
  map(
    fn(i)
      own = listed_sizes(i, keys)
      if i.k == :fn
        {
          **own,
          params: map(
            (p) -> {**p, type: any_size(p.type, "#{i.name}/#{p.name}", keys)},
            own.params
          ),
          ret: any_size(own.ret, "#{i.name}#", keys),
          body: let_sizes(own.body, i.name, keys)
        }
      elsif i.k == :const
        {**own, type: any_size(own.type, i.name, keys)}
      elsif i.k == :struct
        {**own, fields: field_sizes(own.fields, i.name, keys)}
      elsif i.k == :enum
        {
          **own,
          variants: map(
            fn(v)
              if v[:fields].nil?
                v
              else
                {**v, fields: field_sizes(v.fields, i.name, keys)}
              end
            end,
            own.variants
          )
        }
      else
        own
      end
    end,
    its
  )
end

def field_sizes(fields, name, keys)
  map((f) -> {**f, type: any_size(f.type, ".#{name}.#{f.name}", keys)}, fields)
end

def let_sizes(x, me, keys)
  if list?(x)
    map((y) -> let_sizes(y, me, keys), x)
  elsif not map?(x)
    x
  else
    inner = each_field((y) -> let_sizes(y, me, keys), x)
    if x[:k] == :let and x[:pattern] != nil and string?(x.pattern[:n])
      {**inner, type: any_size(x[:type], "#{me}/#{x.pattern.n}", keys)}
    else
      inner
    end
  end
end

def suffix_of(s)
  find(
    KINDS,
    fn(p)
      ends_with?(s, first(p)) and
        not (starts_with?(s, "0x") and first(p) == "f64")
    end
  )
end

def number(s, want)
  bare = downcase(join(split(s, "_"), ""))
  hex = starts_with?(bare, "0x")
  suffix = suffix_of(bare)
  digits = if suffix.nil?
    bare
  else
    substring(bare, 0, length(bare) - length(first(suffix)))
  end
  kind = if suffix != nil
    second(suffix)
  elsif not hex and (contains?(bare, ".") or contains?(bare, "e"))
    :float
  elsif want == :float or member?(want, INTS)
    want
  else
    :whole
  end
  if kind == :float
    plain({flt: to_float(digits)}, :float)
  else
    n = number_bits(digits)
    plain(
      n,
      if n < 0 and kind == :whole
        :bits
      else
        kind
      end
    )
  end
end

@doc """
within: a number as its kind holds it, refused outside its ends; where it is known to lie from least upward, only what it can miss is asked.

    within({sym: "n"}, :u32, nil) #=> [{sym: "kiban/fits"}, {sym: "n"}, 0, 4_294_967_295]
    within({sym: "n"}, :int, nil) #=> {sym: "n"}
"""
def within(n, kind, from)
  ends = pair_value(kind, ENDS)
  if kind == :byte
    call("kiban/byte", [n])
  elsif ends != nil
    call("kiban/fits", cons(n, ends))
  elsif kind == :whole and from != :whole
    call("kiban/whole", [n])
  else
    n
  end
end

@doc """
kind_of: the type an expression answers, asked before it is lowered; nil where only its place can say.
"""
def kind_of(e, env, c)
  if e.k == :num
    if contains?(e.s, ".") or suffix_of(e.s) != nil
      number(e.s, nil).t
    end
  elsif e.k == :paren
    kind_of(e.e, env, c)
  elsif e.k == :un
    kind_of(e.e, env, c)
  elsif e.k == :bin
    if pair_value(e.op, COMPARED) != nil or pair_value(e.op, JOINED) != nil
      :bool
    else
      kind_of(e.l, env, c) or kind_of(e.r, env, c)
    end
  elsif member?(e.k, BRANCHES) or
      e.k == :variant or
      e.k == :call and e.f.k == :variant
    nil
  else
    low(e, env, nil, c).t
  end
end

def both(a, b)
  append(a, b)
end

def arith(op, l, r, t)
  if t == :float
    if op == "%"
      unsteeled("`%` on floats")
    end
    call(op, [l, r])
  elsif member?(t, SIGNED) and member?(op, %w[/ %])
    if op == "%"
      call("tsugiki/haba/rem_in", [l, r])
    else
      ends = pair_value(t, ENDS) or
        [call("-", [-9_223_372_036_854_775_807, 1]), 9_223_372_036_854_775_807]
      call("tsugiki/haba/div_in", [ends[0], ends[1], l, r])
    end
  elsif op == "/"
    call("floor", [call("/", [l, r])])
  elsif op == "%"
    call("mod", [l, r])
  else
    within(
      call(op, [l, r]),
      t,
      if op != "-"
        :whole
      end
    )
  end
end

def low_bin(e, env, want, c)
  joined = pair_value(e.op, JOINED)
  compared = pair_value(e.op, COMPARED)
  if joined != nil
    l = low(e.l, env, :bool, c)
    r = low(e.r, env, :bool, c)
    if r.pre != []
      unsteeled("a step inside `#{e.op}`")
    end
    {pre: l.pre, n: call(joined, [l.n, r.n]), t: :bool}
  else
    asked = if compared.nil?
      want
    end
    t = kind_of(e.l, env, c) or kind_of(e.r, env, c) or asked
    l = low(e.l, env, t, c)
    r = low(e.r, env, t, c)
    pre = both(l.pre, r.pre)
    if compared != nil
      {pre:, n: weighed(compared, l, r), t: :bool}
    else
      {**worked(e.op, l, r), pre:}
    end
  end
end

@doc """
weighed: a comparison, by size where either side is a u64 of any size.

    weighed("<=", {n: {sym: "a"}, t: :bits}, {n: 1, t: :whole}) #=> [{sym: "not"}, [{sym: "tsugiki/haba/below"}, 1, {sym: "a"}]]
"""
def weighed(word, l, r)
  below = (a, b) -> call("tsugiki/haba/below", [a.n, b.n])
  if l.t != :bits and r.t != :bits or member?(word, %w[equal? not=])
    call(word, [l.n, r.n])
  elsif word == "<"
    below(l, r)
  elsif word == ">"
    below(r, l)
  elsif word == "<="
    call("not", [below(r, l)])
  else
    call("not", [below(l, r)])
  end
end

def sized_call(word, kind, args)
  size = pair_value(kind, SIZES)
  call("tsugiki/haba/#{word}", append([size[0], sym(size[1])], args))
end

@doc """
moved: a number moved up or down by r places. What leaves at the top of a u64 is dropped, so what is left may be of any size.
"""
def moved(op, l, r)
  size = pair_value(l.t, SIZES)
  by = as_whole(r).n
  written = integer?(by) and by >= 0 and by < size[0]
  if op == "<<" and
      written and
      integer?(l.n) and
      l.n >= 0 and
      by < 31 and
      l.n < 2_147_483_648
    plain(shift_left(l.n, by), l.t)
  elsif op == "<<"
    plain(
      sized_call("shl", l.t, [l.n, by]),
      if l.t == :whole
        :bits
      else
        l.t
      end
    )
  elsif written and l.t == :bits
    plain(
      call("shift_right_logical", [l.n, by]),
      if by > 0
        :whole
      else
        :bits
      end
    )
  elsif written
    plain(call("shift_right", [l.n, by]), l.t)
  else
    plain(sized_call("shr", l.t, [l.n, by]), l.t)
  end
end

@doc """
unsigned: arithmetic where either side is a u64 of any size. What is divided by two or more, or left over from one that is never past the largest Int, is not past it either.
"""
def unsigned(op, l, r)
  plain(
    call(pair_value(op, UNSIGNED), [l.n, r.n]),
    if op == "%" and r.t == :whole or op == "/" and integer?(r.n) and r.n > 1
      :whole
    else
      :bits
    end
  )
end

def worked(op, l, r)
  bits = pair_value(op, BITS)
  any = l.t == :bits or r.t == :bits
  if bits != nil
    plain(
      call(bits, [l.n, r.n]),
      if op == "&" and any and (l.t == :whole or r.t == :whole)
        :whole
      elsif any
        :bits
      else
        l.t
      end
    )
  elsif member?(op, %w[<< >>])
    moved(op, l, r)
  elsif any
    unsigned(op, l, r)
  elsif member?(op, %w[+ - * / %])
    plain(
      arith(
        op,
        if r[:as].nil?
          l[:as] or l.n
        else
          l.n
        end,
        r[:as] or r.n,
        l.t
      ),
      l.t
    )
  else
    unsteeled("the operator #{op}")
  end
end

def as_text(v)
  if map?(v.t)
    unsteeled("text made of a value with parts")
  elsif v.t == :bits
    call("tsugiki/haba/show_u64", [v.n])
  else
    v.n
  end
end

def texted(parts, env, c)
  low_parts = map(
    fn(p)
      if string?(p)
        plain({str: p}, :str)
      else
        low(p, env, nil, c)
      end
    end,
    parts
  )
  nodes = map(as_text, low_parts)
  {
    pre: flat_map(low_parts, (p) -> p.pre),
    n: if empty?(nodes)
      {str: ""}
    elsif length(nodes) == 1 and low_parts[0].t == :str
      nodes[0]
    else
      call("concat", nodes)
    end,
    t: :str
  }
end

def record_node(name, given, c)
  fields = pair_value(name, c.types).fields
  call("%root/#{snake(name)}", map((f) -> pair_value(f.name, given), fields))
end

def made(e, env, want, c)
  way = way_at(e.of, want, c)
  given = map(
    fn(f)
      if not member?(f.k, %i[field label])
        unsteeled("`..` in a value")
      end
      [
        f.name,
        if f[:e].nil?
          {k: :id, n: f.name}
        else
          f.e
        end
      ]
    end,
    e.fields
  )
  built(way, given, env, c)
end

@doc """
way_at: the type a path builds and the variant of it, where it names one. A variant written with no type is of the type its place wants; a type that takes others is the one its place wants too.
"""
def way_at(e, want, c)
  asked = if map?(want)
    want[:rec] or want[:pick]
  end
  found = if e.k == :variant
    if asked.nil?
      unsteeled("the variant #{e.n} where nothing says its type")
    end
    [asked, e.n]
  else
    path = path_name(e)
    whole = pair_value(path, c.types)
    head = if e.k == :field
      path_name(e.o)
    end
    if whole != nil and whole[:fields] != nil and not varied?(whole)
      [path, nil]
    elsif head != nil and pair_value(head, c.types) != nil
      [head, e.n]
    elsif head != nil and asked != nil and starts_with?(asked, "#{head}<")
      [asked, e.n]
    elsif asked != nil and starts_with?(asked, "#{path}<")
      [asked, nil]
    end
  end
  if found != nil
    shape = pair_value(first(found), c.types)
    ways = ways_of(shape)
    at = if second(found) != nil
      find(range(length(ways)), (i) -> ways[i].name == second(found))
    end
    if second(found).nil? or at != nil
      {
        key: first(found),
        shape:,
        at:,
        parts: if at.nil?
          shape.fields
        else
          ways[at].parts
        end
      }
    end
  end
end

def varied?(shape)
  shape[:picks] != nil or shape[:ways] != nil or shape[:full] != nil
end

@doc """
ways_of: a type's variants in their order, each with its parts.
"""
def ways_of(shape)
  if shape[:picks] != nil
    map((n) -> {name: n, parts: []}, shape.picks)
  elsif shape[:ways] != nil
    shape.ways
  elsif shape[:full] != nil
    [{name: shape.full, parts: shape.fields}, {name: shape.empty, parts: []}]
  else
    []
  end
end

def slot_of(part)
  part[:slot] or part.name
end

@doc """
built: a value of the type and variant at way, from its parts by name.
"""
def built(way, given, env, c)
  low_parts = map(
    fn(g)
      part = find(way.parts, (x) -> x.name == first(g))
      if part.nil?
        unsteeled("the part #{first(g)} of #{way.key}")
      end
      t = metal(part.type, c)
      [
        slot_of(part),
        met(low(second(g), env, t, c), t, ".#{way.key}.#{part.name}", c)
      ]
    end,
    given
  )
  nodes = map((g) -> [first(g), second(g).n], low_parts)
  pre = flat_map(low_parts, (g) -> second(g).pre)
  if way.shape[:picks] != nil
    plain(way.at, {pick: way.key})
  elsif way.shape[:ways] != nil
    {
      pre:,
      n: call(
        "%root/#{snake(way.key)}",
        map(
          fn(f)
            if f.name == "tag"
              way.at
            else
              own = pair_value(f.name, nodes)
              if own.nil?
                nothing_of(blue_type(metal(f.type, c)), c.records)
              else
                own
              end
            end
          end,
          way.shape.fields
        )
      ),
      t: {rec: way.key}
    }
  elsif way.at == 1
    plain([], {rec: way.key})
  else
    {pre:, n: record_node(way.key, nodes, c), t: {rec: way.key}}
  end
end

@doc """
is_way: what a value must hold to be of the variant at way, or nothing where there is no other.
"""
def is_way(way, n)
  if way.shape[:picks] != nil
    [call("equal?", [n, way.at])]
  elsif way.shape[:ways] != nil
    [call("equal?", [[sym("blue-field"), n, {kw: "tag"}], way.at])]
  elsif way.at == 1
    [[sym("blue-field"), n, {kw: "nil?"}]]
  elsif way.at == 0 and way.shape[:empty] != nil
    [call("not", [[sym("blue-field"), n, {kw: "nil?"}]])]
  else
    []
  end
end

@doc """
low: an expression as the steps before it, its node and its type. want is the type its place asks for, where it has one.
"""
def low(e, env, want, c)
  k = e.k
  if k == :num
    number(e.s, want)
  elsif k == :paren
    low(e.e, env, want, c)
  elsif k == :bool
    plain(
      sym(
        if e.v
          "#t"
        else
          "#f"
        end
      ),
      :bool
    )
  elsif k == :str
    texted(e.parts, env, c)
  elsif k == :id
    named(e.n, env, c)
  elsif k == :bin
    low_bin(e, env, want, c)
  elsif k == :un
    v = low(e.e, env, want, c)
    if e.op == "!"
      {**v, n: call("not", [v.n])}
    elsif e.op == "-" and (v.t == :float or member?(v.t, SIGNED)) or
        e.op == "-" and number?(v.n)
      negated(v)
    else
      unsteeled("`#{e.op}` here")
    end
  elsif k == :index
    xs = low(e.o, env, nil, c)
    if not map?(xs.t) or xs.t[:list].nil?
      unsteeled("an index of something that is no list")
    end
    if e.i.k == :range
      if not all_of?(e.i, e.o)
        unsteeled("a part of a list")
      end
      xs
    else
      i = as_whole(low(e.i, env, :whole, c))
      {pre: both(xs.pre, i.pre), n: call("nth", [i.n, xs.n]), t: xs.t.list}
    end
  elsif k == :field
    fielded(e, env, c)
  elsif k == :list
    xs = map((x) -> low(x, env, item_of(want), c), e.xs)
    {
      pre: flat_map(xs, (x) -> x.pre),
      n: call("list", map((x) -> x.n, xs)),
      t: {
        list: if empty?(xs)
          item_of(want)
        elsif any?((x) -> x.t == :bits, xs)
          :bits
        else
          xs[0].t
        end
      }
    }
  elsif k == :make
    made(e, env, want, c)
  elsif k == :variant
    built(known_way(e, want, c), [], env, c)
  elsif k == :call
    called(e, env, want, c)
  elsif k == :is
    so = asked_of(e, env, c)
    {pre: so.pre, n: so.n, t: :bool}
  elsif k == :ask
    if falling(e.e) != nil
      unsteeled("`?` on a word whose failure leaves the function")
    end
    passed_on(low(e.e, env, nil, c), env, c)
  elsif member?(k, BRANCHES)
    held(e, env, want, c)
  else
    unsteeled("`#{k}` as a value")
  end
end

@doc """
passed_on: `?` on a value: what an Option or a Result holds, or the function left with what it lacks. Any other value cannot fail and is itself.
"""
def passed_on(v, env, c)
  key = if map?(v.t)
    v.t[:rec]
  end
  good = if key.nil?
    nil
  elsif starts_with?(key, "Option<")
    %w[Some None]
  elsif starts_with?(key, "Result<")
    %w[Ok Err]
  end
  if good.nil?
    v
  else
    so = held_still(v, c)
    yes = known_way({k: :variant, n: good[0]}, v.t, c)
    no = known_way({k: :variant, n: good[1]}, v.t, c)
    part = (way) -> [sym("blue-field"), so.n, {kw: slot_of(way.parts[0])}]
    left = if empty?(no.parts)
      {k: :variant, n: good[1]}
    else
      {k: :call, f: {k: :variant, n: good[1]}, args: [{k: :id, n: "its fault"}]}
    end
    away = if empty?(no.parts)
      env
    else
      cons(["its fault", {node: part(no), t: metal(no.parts[0].type, c)}], env)
    end
    {
      pre: append(
        so.pre,
        [choice(all_so(is_way(yes, so.n)), [], returned(left, away, c))]
      ),
      n: part(yes),
      t: metal(yes.parts[0].type, c)
    }
  end
end

def item_of(want)
  if map?(want) and want[:list] != nil
    want.list
  end
end

def negated(v)
  n = if map?(v.n) and v.n[:flt] != nil
    {flt: -v.n.flt}
  elsif integer?(v.n)
    -v.n
  else
    call("-", [0, v.n])
  end
  {
    **v,
    n:,
    t: if v.t == :whole
      :int
    else
      v.t
    end
  }
end

@doc """
all_of?: whether a range takes the whole of the list it is a range of, so the list itself stands for it.

    all_of?({k: :range, l: {k: :num, s: "0"}, r: nil}, {k: :id, n: "xs"}) #=> true
"""
def all_of?(span, xs)
  from = span.l.nil? or span.l.k == :num and number(span.l.s, nil).n == 0
  to = span.r
  from and
    (
      to.nil? or
      to.k == :call and
        to.f.k == :field and
        to.f.n == "len" and
        path_name(to.f.o) != nil and
        path_name(to.f.o) == path_name(xs)
    )
end

def named(n, env, c)
  own = local(env, n)
  held = pair_value(n, c.consts)
  if own != nil and own[:node] != nil
    plain(own.node, own.t)
  elsif own != nil
    plain(sym(own.name), own.t)
  elsif held != nil
    plain(sym("%root/#{n}"), held)
  else
    unsteeled("the name #{n}")
  end
end

def fielded(e, env, c)
  path = path_name(e)
  way = if path != nil and local(env, root_of(e)).nil?
    way_at(e, nil, c)
  end
  if way != nil
    built(way, [], env, c)
  else
    fielded_of(low(e.o, env, nil, c), e, c)
  end
end

def fielded_of(o, e, c)
  if map?(o.t) and o.t[:list] != nil and e.n == "len"
    {pre: o.pre, n: call("count", [o.n]), t: :whole}
  elsif not map?(o.t) or o.t[:rec].nil?
    unsteeled("the field #{e.n} of something with no fields")
  else
    f = find(pair_value(o.t.rec, c.types).fields, (f) -> f.name == e.n)
    if f.nil?
      unsteeled("the field #{e.n} of #{o.t.rec}")
    end
    {pre: o.pre, n: [sym("blue-field"), o.n, {kw: e.n}], t: metal(f.type, c)}
  end
end

def known_way(e, want, c)
  way = way_at(e, want, c)
  if way.nil?
    unsteeled("the variant #{e.n}")
  end
  way
end

@doc """
choice_type: the type a choice answers, told by its ways: each is worked out and thrown away. A number written bare takes the type of the ways beside it.
"""
def choice_type(e, env, c)
  heard = cell([])
  chosen(
    e,
    env,
    {want: nil, give: (_n) -> [], heard:},
    {**c, used: cell(cell_get(c.used)), found: cell([])}
  )
  told = reverse(cell_get(heard))
  sure_of = find(told, (h) -> not h.bare) or first_or_nil(told)
  if sure_of.nil?
    unsteeled("a choice whose type nothing says")
  end
  sure_of.t
end

def first_or_nil(xs)
  if empty?(xs)
    nil
  else
    first(xs)
  end
end

def bare?(e)
  e.k == :num and suffix_of(e.s).nil? or
    e.k == :paren and bare?(e.e) or
    e.k == :un and bare?(e.e) or
    e.k == :bin and bare?(e.l) and bare?(e.r)
end

def listened(e, env, sink, c)
  t = low(e, env, nil, c).t rescue nil
  if t != nil
    cell_put(sink.heard, cons({t:, bare: bare?(e)}, cell_get(sink.heard)))
  end
  []
end

@doc """
held: a choice as a value: a name the choice gives its answer to.
"""
def held(e, env, asked, c)
  want = asked or choice_type(e, env, c)
  x = fresh_name(c, "held")
  {
    pre: cons(
      [
        sym("let"),
        sym(x),
        blue_type(want),
        nothing_of(blue_type(want), c.records)
      ],
      chosen(e, env, {want:, give: (n) -> [[sym("set"), sym(x), n]]}, c)
    ),
    n: sym(x),
    t: want
  }
end

def given_to(sink, v, c)
  give = sink.give
  met(v, sink.want, sink[:at], c)
  both(v.pre, give(v.n))
end

@doc """
chosen: an expression whose answer goes to sink: a choice takes the sink into each of its ways.
"""
def chosen(e, env, sink, c)
  k = e.k
  if k == :block
    block(e.body, env, sink, c)
  elsif k == :paren
    chosen(e.e, env, sink, c)
  elsif k == :if
    asked = asked_of(e.c, env, c)
    no = if e[:no].nil?
      silent(sink)
    else
      chosen(e.no, env, sink, c)
    end
    so = bound(asked.binds, env, c)
    both(
      asked.pre,
      [choice(asked.n, both(so.lets, chosen(e.yes, so.env, sink, c)), no)]
    )
  elsif k == :provide
    map(
      fn(l)
        if not member?(path_name(l), QUIET_LAYERS)
          unsteeled("the layer #{path_name(l)}")
        end
      end,
      e.layers
    )
    chosen(e.body, env, sink, c)
  elsif k == :try
    caught(e, env, sink, c)
  elsif k == :match
    matched(e, env, sink, c)
  elsif member?(k, %i[break continue return])
    statement(e, env, c).steps
  elsif sink[:heard] != nil
    listened(e, env, sink, c)
  else
    given_to(sink, low(e, env, sink.want, c), c)
  end
end

@doc """
asked_of: a question, which may name parts of what it asks (`x is .Some(v) && v > 1`): the steps before it, the question as one value, and the names it gives.
"""
def asked_of(e, env, c)
  if e.k == :paren
    asked_of(e.e, env, c)
  elsif e.k == :is
    v = held_still(low(e.l, env, nil, c), c)
    so = fits(e.r, v.n, v.t, c)
    {pre: v.pre, n: all_so(so.conds), binds: so.binds}
  elsif e.k == :bin and e.op == "&&"
    l = asked_of(e.l, env, c)
    r = asked_of(e.r, append(map(seen_as, l.binds), env), c)
    if r.pre != []
      unsteeled("a step inside `&&`")
    end
    {pre: l.pre, n: call("and", [l.n, r.n]), binds: append(l.binds, r.binds)}
  else
    v = low(e, env, :bool, c)
    {pre: v.pre, n: v.n, binds: []}
  end
end

def seen_as(b)
  [first(b), {node: second(b), t: third(b)}]
end

def all_so(conds)
  if empty?(conds)
    sym("#t")
  else
    reduce((a, b) -> call("and", [a, b]), first(conds), rest(conds))
  end
end

@doc """
held_still: a value under a name, so it is worked out once however often it is asked.
"""
def held_still(v, c)
  if map?(v.n) and v.n[:sym] != nil
    v
  else
    x = fresh_name(c, "asked")
    {
      pre: append(v.pre, [[sym("let"), sym(x), blue_type(v.t), v.n]]),
      n: sym(x),
      t: v.t
    }
  end
end

@doc """
bound: the names a pattern gives, each a step, and what the names hold from there on.
"""
def bound(binds, env, c)
  reduce(
    fn(acc, b)
      own = fresh_name(c, first(b))
      {
        env: cons([first(b), {name: own, t: third(b)}], acc.env),
        lets: append(
          acc.lets,
          [[sym("let"), sym(own), blue_type(third(b)), second(b)]]
        )
      }
    end,
    {env:, lets: []},
    binds
  )
end

def choice(c, yes, no)
  [sym("if"), c, cons(sym("do"), yes), cons(sym("do"), no)]
end

def silent(sink)
  if sink[:heard] != nil
    []
  elsif sink.want == :unit
    give = sink.give
    give(0)
  else
    unsteeled("an `if` with no `else` where a value is wanted")
  end
end

def falling(e)
  if e.k == :call
    path = path_name(e.f)
    if path != nil
      pair_value(path, FALLING)
    end
  end
end

@doc """
caught: a `try`. A word that can fail answers a number below nothing for each failure, and each arm is asked for by its own; a body with no such word cannot fail, so its arms are never reached.
"""
def caught(e, env, sink, c)
  word = falling(e.body)
  if word.nil?
    chosen(e.body, env, sink, c)
  else
    args = map((a) -> low(a, env, nil, c), e.body.args)
    x = fresh_name(c, "tried")
    give = sink.give
    ways = reduce(
      fn(rest_of, arm)
        code = pair_value(path_name(arm.pattern.of), word.faults)
        if code.nil?
          unsteeled("a failure #{path_name(e.body.f)} does not have")
        end
        [
          choice(
            call("equal?", [sym(x), code]),
            chosen(arm.body, env, sink, c),
            rest_of
          )
        ]
      end,
      give(sym(x)),
      reverse(e.arms)
    )
    both(
      flat_map(args, (a) -> a.pre),
      cons(
        [
          sym("let"),
          sym(x),
          blue_type(word.t),
          call(word.word, map((a) -> a.n, args))
        ],
        ways
      )
    )
  end
end

@doc """
matched: a `match`, its arms asked in order.
"""
def matched(e, env, sink, c)
  if e.e.k == :call and path_name(e.e.f) == "std.sys.Env.arg"
    at = low(first(e.e.args), env, :whole, c)
    some = find(e.arms, (a) -> a.pattern.k == :call)
    none = find(e.arms, (a) -> a.pattern.k == :variant)
    x = first(some.pattern.args).n
    own = fresh_name(c, x)
    inner = cons([x, {name: own, t: :str}], env)
    both(
      at.pre,
      [
        choice(
          call("kiban/given?", [at.n]),
          cons(
            [sym("let"), sym(own), sym("Str"), call("kiban/given", [at.n])],
            chosen(some.body, inner, sink, c)
          ),
          chosen(none.body, env, sink, c)
        )
      ]
    )
  else
    v = held_still(low(e.e, env, nil, c), c)
    both(v.pre, armed(e.arms, v, env, sink, c))
  end
end

def armed(arms, v, env, sink, c)
  if empty?(arms)
    unsteeled("a `match` that may find no arm")
  end
  arm = first(arms)
  asked = fits(arm.pattern, v.n, v.t, c)
  guard = if arm[:guard] != nil
    asked_of(arm.guard, append(map(seen_as, asked.binds), env), c)
  end
  if guard != nil and guard.pre != []
    unsteeled("a step inside a guard")
  end
  conds = if guard.nil?
    asked.conds
  else
    append(asked.conds, [guard.n])
  end
  so = bound(
    if guard.nil?
      asked.binds
    else
      append(asked.binds, guard.binds)
    end,
    env,
    c
  )
  way = both(so.lets, chosen(arm.body, so.env, sink, c))
  if empty?(conds) or length(arms) == 1 and guard.nil?
    way
  else
    [choice(all_so(conds), way, armed(rest(arms), v, env, sink, c))]
  end
end

@doc """
fits: what a pattern asks of a value, and the names it gives to its parts.
"""
def fits(p, n, t, c)
  k = p.k
  if k == :rest or k == :all or k == :id and p.n == "_"
    {conds: [], binds: []}
  elsif k == :paren
    fits(p.e, n, t, c)
  elsif k == :num or k == :bool or k == :str or k == :un
    {conds: [call("equal?", [n, low(p, [], t, c).n])], binds: []}
  elsif k == :bin and p.op == "|"
    l = fits(p.l, n, t, c)
    r = fits(p.r, n, t, c)
    if l.binds != [] or r.binds != []
      unsteeled("a name given by one of several patterns")
    end
    {conds: [call("or", [all_so(l.conds), all_so(r.conds)])], binds: []}
  elsif k == :range
    at = (x) -> {n: low(x, [], t, c).n, t:}
    from = if p.l != nil
      [weighed(">=", {n:, t:}, at(p.l))]
    end
    to = if p.r != nil
      [
        weighed(
          if p.closed
            "<="
          else
            "<"
          end,
          {n:, t:},
          at(p.r)
        )
      ]
    end
    {conds: append(from or [], to or []), binds: []}
  elsif k == :id and pair_value(p.n, c.consts) != nil
    {conds: [call("equal?", [n, sym("%root/#{p.n}")])], binds: []}
  elsif k == :id
    {conds: [], binds: [[p.n, n, t]]}
  elsif k == :call or k == :make or k == :variant or k == :field
    way = known_way(
      if k == :call
        p.f
      elsif k == :make
        p.of
      else
        p
      end,
      t,
      c
    )
    given = if k == :call
      map((i) -> [way.parts[i].name, p.args[i]], range(length(p.args)))
    elsif k == :make
      map(
        (f) -> [f.name, f[:e] or {k: :id, n: f.name}],
        filter((f) -> f.k != :rest, p.fields)
      )
    else
      []
    end
    inner = map(
      fn(g)
        part = find(way.parts, (x) -> x.name == first(g))
        if part.nil?
          unsteeled("the part #{first(g)} of #{way.key}")
        end
        fits(
          second(g),
          [sym("blue-field"), n, {kw: slot_of(part)}],
          metal(part.type, c),
          c
        )
      end,
      given
    )
    {
      conds: append(is_way(way, n), flat_map(inner, (x) -> x.conds)),
      binds: flat_map(inner, (x) -> x.binds)
    }
  else
    unsteeled("the pattern #{k}")
  end
end

def called(e, env, want, c)
  path = path_name(e.f)
  fun = pair_value(path, c.fns)
  steel = pair_value(path, STEEL)
  way = if e.f.k == :variant or path != nil and local(env, root_of(e.f)).nil?
    way_at(e.f, want, c)
  end
  if fun != nil
    called_own(fun, e, env, c)
  elsif way != nil and length(way.parts) == length(e.args)
    built(
      way,
      map((i) -> [way.parts[i].name, e.args[i]], range(length(e.args))),
      env,
      c
    )
  elsif steel != nil
    args = map((a) -> low(a, env, nil, c), e.args)
    {
      pre: append(
        flat_map(args, (a) -> a.pre),
        [[sym("act"), call(steel.word, map((a) -> a.n, args))]]
      ),
      n: 0,
      t: steel.t
    }
  elsif member?(path, %w[std.buf.filled std.slice.new])
    n = as_whole(low(first(e.args), env, :whole, c))
    asked = if empty?(e[:targs] or [])
      item_of(want)
    else
      metal(first(e.targs), c)
    end
    v = low(second(e.args), env, asked, c)
    t = if v.t == :bits
      :bits
    else
      asked or v.t
    end
    {
      pre: both(n.pre, v.pre),
      n: call("map", [[sym("lambda"), [sym("_i")], v.n], call("range", [n.n])]),
      t: {list: t}
    }
  elsif member?(path, %w[Vec.new Vec.with_capacity])
    args = map((a) -> as_whole(low(a, env, :whole, c)), e.args or [])
    t = if empty?(e[:targs] or [])
      item_of(want)
    else
      metal(first(e.targs), c)
    end
    if t.nil?
      unsteeled("a list whose item nothing says")
    end
    if empty?(args)
      {pre: [], n: call("list", []), t: {list: t}}
    elsif list?(args[0].n)
      most = fresh_name(c, "room")
      {
        pre: append(
          args[0].pre,
          [[sym("let"), sym(most), sym("Int"), args[0].n]]
        ),
        n: call("kiban/room", [sym(most)]),
        t: {list: t}
      }
    else
      {**args[0], n: call("kiban/room", [args[0].n]), t: {list: t}}
    end
  elsif path == "std.bytes.Bytes.with_capacity"
    plain([sym("list")], :bytes)
  elsif path == "std.sys.Stdio.write_out"
    v = low(first(e.args), env, nil, c)
    word = if v.t == :bytes
      "kiban/put_bytes"
    else
      "kiban/put_text"
    end
    {pre: append(v.pre, [[sym("act"), call(word, [v.n])]]), n: 0, t: :unit}
  elsif member?(path, %w[std.text.push_u64 std.text.push_i64])
    grown(first(e.args).e, second(e.args), env, c)
  elsif path != nil and starts_with?(path, "std.f64.")
    method(
      {**e, f: {k: :field, o: first(e.args), n: e.f.n}, args: rest(e.args)},
      env,
      want,
      c
    )
  elsif e.f.k == :field
    method(e, env, want, c)
  else
    unsteeled("the call #{path}")
  end
end

@doc """
changed: a place given a new value, as the step that does it: a name, a field of one, or an item of either.
"""
def changed(place, value, env, c)
  if place.k == :id
    own = local(env, place.n)
    if own.nil?
      unsteeled("a change to #{place.n}")
    end
    [[sym("set"), sym(own.name), value]]
  elsif place.k == :index
    i = as_whole(low(place.i, env, :whole, c))
    if place.o.k == :id
      both(i.pre, [[sym("put"), low(place.o, env, nil, c).n, i.n, value]])
    else
      o = low(place.o, env, nil, c)
      both(
        both(o.pre, i.pre),
        changed(place.o, call("retsu/update_at", [o.n, i.n, value]), env, c)
      )
    end
  elsif place.k == :field
    o = low(place.o, env, nil, c)
    fields = pair_value(o.t.rec, c.types).fields
    given = map(
      fn(f)
        [
          f.name,
          if f.name == place.n
            value
          else
            [sym("blue-field"), o.n, {kw: f.name}]
          end
        ]
      end,
      fields
    )
    both(o.pre, changed(place.o, record_node(o.t.rec, given, c), env, c))
  else
    unsteeled("a change to a #{place.k}")
  end
end

def grown(place, e, env, c)
  at = low(place, env, nil, c)
  v = low(e, env, nil, c)
  {
    pre: both(
      both(at.pre, v.pre),
      changed(place, call("concat", [at.n, as_text(v)]), env, c)
    ),
    n: 0,
    t: :unit
  }
end

def turned_to(m)
  if starts_with?(m, "to_")
    kind = pair_value(substring(m, 3, length(m)), KINDS)
    if kind != :float
      kind
    end
  end
end

@doc """
turned: a number of one kind as another. What the first can already hold of the second is not asked.

    turned({sym: "n"}, :byte, :u32) #=> {sym: "n"}
    turned({sym: "n"}, :int, :whole) #=> [{sym: "kiban/whole"}, {sym: "n"}]
"""
def turned(n, from, to)
  a = pair_value(from, ENDS)
  b = pair_value(to, ENDS)
  held = if a != nil and b != nil
    a[0] >= b[0] and a[1] <= b[1]
  elsif a != nil
    to == :int or a[0] >= 0
  else
    from == to or from == :whole and to == :int
  end
  if held
    n
  else
    within(n, to, nil)
  end
end

def method(e, env, _want, c)
  m = e.f.n
  o = low(e.f.o, env, nil, c)
  args = e.args or []
  if m == "len" and map?(o.t)
    {**o, n: call("count", [o.n]), t: :whole}
  elsif m == "len" and o.t == :str
    {**o, n: call("length", [o.n]), t: :whole}
  elsif m == "sqrt" and o.t == :float
    {**o, n: call("sqrt", [o.n])}
  elsif pair_value(m, WRAPPED) != nil and member?(o.t, INTS)
    v = low(first(args), env, o.t, c)
    whole = call(pair_value(m, WRAPPED), [o.n, v.n])
    {
      pre: both(o.pre, v.pre),
      n: if pair_value(o.t, SIZES)[0] == 64
        whole
      else
        sized_call("fit", o.t, [whole])
      end,
      t: if o.t == :whole
        :bits
      else
        o.t
      end
    }
  elsif member?(m, %w[rotate_left rotate_right]) and
      member?(o.t, %i[bits byte u16 u32 whole])
    v = as_whole(low(first(args), env, :whole, c))
    left = if m == "rotate_left"
      "#t"
    else
      "#f"
    end
    {
      pre: both(o.pre, v.pre),
      n: call(
        "tsugiki/haba/turned",
        [pair_value(o.t, SIZES)[0], sym(left), o.n, v.n]
      ),
      t: if o.t == :whole
        :bits
      else
        o.t
      end
    }
  elsif m == "to_i64" and o.t == :float
    {
      **o,
      n: call("tsugiki/haba/converted", [{str: "f64"}, {str: "i64"}, o.n]),
      t: :int
    }
  elsif m == "to_f64" and o.t != :bits and member?(o.t, INTS)
    {**o, n: call("*", [{flt: 1.0}, o.n]), t: :float, as: o.n}
  elsif turned_to(m) != nil and member?(o.t, INTS)
    to = turned_to(m)
    if o.t == :bits and to == :whole
      o
    else
      {**o, n: turned(o.n, o.t, to), t: to}
    end
  elsif m == "view_of"
    o
  elsif m == "push" and map?(o.t) and o.t[:list] != nil
    v = met(low(first(args), env, o.t.list, c), o.t.list, "[]", c)
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("append", [o.n, call("list", [v.n])]), env, c)
      ),
      n: 0,
      t: :unit
    }
  elsif m == "push" and o.t == :str
    grown(e.f.o, first(args), env, c)
  elsif m == "push_f64" and o.t == :str
    v = low(first(args), env, :float, c)
    places = low(second(args), env, :whole, c)
    said = call("tsugiki/shousuu/fixed", [v.n, places.n])
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("concat", [o.n, said]), env, c)
      ),
      n: 0,
      t: :unit
    }
  elsif member?(m, %w[push_byte push_str]) and o.t == :bytes
    v = low(first(args), env, nil, c)
    more = if m == "push_byte"
      [sym("list"), v.n]
    else
      call("text_bytes", [v.n])
    end
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("append", [o.n, more]), env, c)
      ),
      n: 0,
      t: :unit
    }
  else
    unsteeled("the method #{m}")
  end
end

def lent?(p)
  to_s(p[:mode]) == "mut"
end

def outs_of(f, c)
  ret = metal(f.ret, c)
  own = if ret == :unit
    []
  else
    [ret]
  end
  append(own, map((p) -> metal(p.type, c), filter(lent?, f.params)))
end

def outs_named(f, c)
  lent = map((p) -> own_name(p.name), filter(lent?, f.params))
  outs = outs_of(f, c)
  names = append(take(length(outs) - length(lent), ["answer__0"]), lent)
  map((i) -> [names[i], blue_type(outs[i])], range(length(outs)))
end

def answer_type(f, c)
  outs = outs_named(f, c)
  if empty?(outs)
    sym("Int")
  elsif length(outs) == 1
    outs[0][1]
  else
    sym(tuple_name(fun_name(f.name)))
  end
end

@doc """
called_own: a call of the program's own function. What it changed comes back beside its answer, and each is put where it came from.
"""
def called_own(f, e, env, c)
  args = map(
    fn(i)
      a = e.args[i]
      if a.k == :mut
        t = metal(f.params[i].type, c)
        met(low(a.e, env, nil, c), t, "#{f.name}/#{f.params[i].name}", c)
      else
        t = metal(f.params[i].type, c)
        met(low(a, env, t, c), t, "#{f.name}/#{f.params[i].name}", c)
      end
    end,
    range(length(f.params))
  )
  pre = flat_map(args, (a) -> a.pre)
  node = call(fun_name(f.name), map((a) -> a.n, args))
  outs = outs_of(f, c)
  ret = metal(f.ret, c)
  places = map((a) -> a.e, filter((a) -> a.k == :mut, e.args or []))
  if empty?(places)
    if ret == :unit
      {pre: append(pre, [[sym("act"), node]]), n: 0, t: :unit}
    else
      {pre:, n: node, t: ret}
    end
  elsif length(outs) == 1
    {pre: both(pre, changed(places[0], node, env, c)), n: 0, t: :unit}
  else
    x = fresh_name(c, "back")
    named = outs_named(f, c)
    part = (i) -> [sym("blue-field"), sym(x), {kw: named[i][0]}]
    from = length(outs) - length(places)
    {
      pre: append(
        append(pre, [[sym("let"), sym(x), answer_type(f, c), node]]),
        flat_map(
          range(length(places)),
          (i) -> changed(places[i], part(i + from), env, c)
        )
      ),
      n: if from == 0
        0
      else
        part(0)
      end,
      t: ret
    }
  end
end

@doc """
touched: the names these statements may give a new value, as Blood wrote them.
"""
def touched(x)
  if list?(x)
    flat_map(x, touched)
  elsif map?(x)
    own = if x[:k] == :set
      [root_of(x.l)]
    elsif x[:k] == :mut
      [root_of(x.e)]
    elsif x[:k] == :call and x.f.k == :field and starts_with?(x.f.n, "push")
      [root_of(x.f)]
    else
      []
    end
    append(own, flat_map(map_entries(x), (kv) -> touched(second(kv))))
  else
    []
  end
end

def root_of(p)
  if p.k == :id
    p.n
  elsif member?(p.k, %i[field index])
    root_of(p.o)
  end
end

def looped(asked, next, body)
  turn = append([sym("while"), asked], body)
  if empty?(next)
    turn
  else
    append([sym("while"), asked, cons(sym("next"), next)], body)
  end
end

NOWHERE = {want: :unit, give: (_) -> []}

@doc """
statement: one statement as steps, and the names in reach after it.
"""
def statement(s, env, c)
  k = s.k
  if k == :let and s.pattern.k != :id
    v = held_still(
      low(
        s.value,
        env,
        if s[:type] != nil
          metal(s.type, c)
        end,
        c
      ),
      c
    )
    asked = fits(s.pattern, v.n, v.t, c)
    so = bound(asked.binds, env, c)
    other = if s[:other] != nil
      [choice(all_so(asked.conds), [], block(s.other.body, env, NOWHERE, c))]
    elsif asked.conds != []
      unsteeled("a `let` that may not fit")
    else
      []
    end
    {steps: append(append(v.pre, other), so.lets), env: so.env}
  elsif k == :let
    t = if s[:type] != nil
      metal(s.type, c)
    end
    own = fresh_name(c, s.pattern.n)
    if member?(s.value.k, BRANCHES)
      t = t or choice_type(s.value, env, c)
      ty = blue_type(t)
      {
        steps: cons(
          [sym("let"), sym(own), ty, nothing_of(ty, c.records)],
          chosen(
            s.value,
            env,
            {
              want: t,
              give: (n) -> [[sym("set"), sym(own), n]],
              at: "#{c.me.name}/#{s.pattern.n}"
            },
            c
          )
        ),
        env: cons([s.pattern.n, {name: own, t:}], env)
      }
    else
      v = met(low(s.value, env, t, c), t, "#{c.me.name}/#{s.pattern.n}", c)
      held_as = t or v.t
      {
        steps: append(v.pre, [[sym("let"), sym(own), blue_type(held_as), v.n]]),
        env: cons([s.pattern.n, {name: own, t: held_as}], env)
      }
    end
  elsif k == :set
    {steps: assigned(s, env, c), env:}
  elsif k == :return
    {steps: returned(s[:e], env, c), env:}
  elsif k == :assert
    so = low(s.e, env, :bool, c)
    {steps: append(so.pre, [[sym("act"), call("kiban/sure", [so.n])]]), env:}
  elsif member?(k, %i[break continue])
    {steps: [[sym(to_s(k))]], env:}
  elsif k == :while
    asked = asked_of(s.c, env, c)
    so = bound(asked.binds, env, c)
    body = both(so.lets, block(s.body.body, so.env, NOWHERE, c))
    {
      steps: if empty?(asked.pre)
        [looped(asked.n, [], body)]
      else
        [
          looped(
            sym("#t"),
            [],
            append(
              append(asked.pre, [choice(asked.n, [], [[sym("break")]])]),
              body
            )
          )
        ]
      end,
      env:
    }
  elsif k == :loop
    {steps: [looped(sym("#t"), [], block(s.body.body, env, NOWHERE, c))], env:}
  elsif k == :for
    {steps: counted(s, env, c), env:}
  else
    {steps: chosen(s, env, NOWHERE, c), env:}
  end
end

@doc """
place_key: what met calls a place.
"""
def place_key(place, env, c)
  if place.k == :id
    "#{c.me.name}/#{place.n}"
  elsif place.k == :field
    ".#{low(place.o, env, nil, c).t[:rec]}.#{place.n}"
  else
    "[]"
  end
end

def assigned(s, env, c)
  at = place_key(s.l, env, c)
  if s.op == "="
    t = kind_of(s.l, env, c)
    v = met(low(s.r, env, t, c), t, at, c)
    both(v.pre, changed(s.l, v.n, env, c))
  else
    old = low(s.l, env, nil, c)
    v = low(s.r, env, old.t, c)
    op = substring(s.op, 0, length(s.op) - 1)
    new = met(worked(op, old, v), old.t, at, c)
    both(both(old.pre, v.pre), changed(s.l, new.n, env, c))
  end
end

def counted(s, env, c)
  if s.source.k != :range
    unsteeled("a `for` over a #{s.source.k}")
  end
  from = as_whole(low(s.source.l, env, :whole, c))
  to = as_whole(low(s.source.r, env, :whole, c))
  i = fresh_name(c, s.pattern.n)
  steady = s.source.r.k == :num or
    s.source.r.k == :id and not member?(s.source.r.n, c.touched)
  stop = if steady
    {lets: [], n: to.n}
  else
    x = fresh_name(c, "stop")
    {lets: [[sym("let"), sym(x), sym("Int"), to.n]], n: sym(x)}
  end
  kind = if s[:type] != nil
    metal(s.type, c)
  elsif member?(kind_of(s.source.r, env, c), [:bits, nil])
    :whole
  else
    kind_of(s.source.r, env, c)
  end
  inner = cons([s.pattern.n, {name: i, t: kind}], env)
  append(
    append(append(from.pre, to.pre), stop.lets),
    [
      [sym("let"), sym(i), sym("Int"), from.n],
      looped(
        call("<", [sym(i), stop.n]),
        [[sym("set"), sym(i), call("+", [sym(i), 1])]],
        block(s.body.body, inner, NOWHERE, c)
      )
    ]
  )
end

@doc """
returned: the answer of the function, with what its `mut` names hold now beside it.
"""
def returned(e, env, c)
  give = c.give
  if e.nil?
    give(0)
  else
    chosen(e, env, {want: metal(c.me.ret, c), give:, at: "#{c.me.name}#"}, c)
  end
end

def block(stmts, env, sink, c)
  if empty?(stmts)
    silent(sink)
  else
    s = first(stmts)
    if empty?(rest(stmts)) and not member?(s.k, %i[for let loop set while])
      chosen(s, env, sink, c)
    else
      now = statement(s, env, c)
      left = if empty?(rest(stmts)) and s.k == :loop
        []
      else
        block(rest(stmts), now.env, sink, c)
      end
      both(now.steps, left)
    end
  end
end

@doc """
procedure: a Blood function as one `(steps …)` form.
"""
def procedure(f, c0)
  ret = metal(f.ret, c0)
  muts = filter(lent?, f.params)
  env = map(
    (p) -> [p.name, {name: own_name(p.name), t: metal(p.type, c0)}],
    f.params
  )
  give = fn(n)
    own = if ret == :unit
      []
    else
      [n]
    end
    outs = append(own, map((p) -> sym(own_name(p.name)), muts))
    answer = if empty?(outs)
      0
    elsif length(outs) == 1
      outs[0]
    else
      call(tuple_name(fun_name(f.name)), outs)
    end
    [[sym("return"), answer]]
  end
  c = {
    **c0,
    me: f,
    give:,
    used: cell(map((p) -> p.name, f.params)),
    touched: distinct(touched(f.body))
  }
  append(
    [
      sym("steps"),
      sym(fun_name(f.name)),
      map(
        (p) -> [sym(own_name(p.name)), blue_type(metal(p.type, c))],
        f.params
      ),
      answer_type(f, c)
    ],
    block(f.body.body, env, {want: ret, give:, at: "#{f.name}#"}, c)
  )
end

@doc """
PRELUDE: the types every Blood file has.
"""
PRELUDE = [
  {
    k: :enum,
    name: "Option",
    params: ["T"],
    variants: [
      {name: "None", fields: []},
      {name: "Some", fields: [{name: "0", type: {n: "T", a: []}}]}
    ]
  },
  {
    k: :enum,
    name: "Result",
    params: %w[T E],
    variants: [
      {name: "Ok", fields: [{name: "0", type: {n: "T", a: []}}]},
      {name: "Err", fields: [{name: "0", type: {n: "E", a: []}}]}
    ]
  }
]

@doc """
shaped: a struct or an enum as this level holds one. An enum whose variants carry nothing is a small number (picks). One of a single full variant with named parts and at most one empty one is a record or nil. Any other is one record: a tag, and slots its variants share, each slot for parts of one type.

    shaped({k: :enum, variants: [{name: "A", fields: []}, {name: "B", fields: []}]}) #=> {picks: ["A", "B"]}
"""
def shaped(item)
  if item.k == :struct
    {fields: item.fields}
  else
    full = filter((v) -> length(v[:fields] or []) > 0, item.variants)
    bare = filter((v) -> length(v[:fields] or []) == 0, item.variants)
    if empty?(full)
      {picks: map((v) -> v.name, item.variants)}
    elsif length(full) == 1 and
        length(bare) < 2 and
        full[0].fields[0].name != "0"
      {
        fields: full[0].fields,
        full: full[0].name,
        empty: if empty?(bare)
          nil
        else
          bare[0].name
        end
      }
    else
      slotted(item.variants)
    end
  end
end

def slotted(variants)
  ways = map(
    fn(v)
      fields = v[:fields] or []
      keys = map((f) -> type_key(f.type), fields)
      {
        name: v.name,
        parts: map(
          fn(i)
            nth_of = length(filter((k) -> k == keys[i], take(i, keys)))
            {
              name: fields[i].name,
              type: fields[i].type,
              slot: "#{snake(keys[i])}__#{nth_of}"
            }
          end,
          range(length(fields))
        )
      }
    end,
    variants
  )
  slots = distinct(
    map(
      (p) -> {name: p.slot, type: {n: p.type.n, a: p.type[:a] or []}},
      flat_map(ways, (w) -> w.parts)
    )
  )
  {fields: cons({name: "tag", type: {n: "i64", a: []}}, slots), ways:}
end

@doc """
instances: the types the program makes of a type that takes others, each once, by its key.
"""
def instances(its, generic)
  found = distinct(flat_map(its, (x) -> types_in(x, generic)))
  instances_from(found, [], generic)
end

def instances_from(asked, done, generic)
  fresh = filter((t) -> pair_value(type_key(t), done).nil?, asked)
  if empty?(fresh)
    done
  else
    made_now = map(
      (t) -> [type_key(t), filled_in(pair_value(t.n, generic), t.a)],
      fresh
    )
    instances_from(
      distinct(flat_map(map(second, made_now), (x) -> types_in(x, generic))),
      append(done, made_now),
      generic
    )
  end
end

def types_in(x, generic)
  if list?(x)
    flat_map(x, (y) -> types_in(y, generic))
  elsif map?(x)
    own = if string?(x[:n]) and
        list?(x[:a]) and
        x[:a] != [] and
        pair_value(x.n, generic) != nil
      [{n: x.n, a: x.a}]
    else
      []
    end
    append(own, flat_map(map_entries(x), (kv) -> types_in(second(kv), generic)))
  else
    []
  end
end

@doc """
filled_in: a type with each type it takes put where its name stood.
"""
def filled_in(item, given)
  names = map(
    fn(p)
      if string?(p)
        p
      else
        p.name
      end
    end,
    item.params
  )
  put_types(
    {**item, params: []},
    map((i) -> [names[i], given[i]], range(length(names)))
  )
end

def put_types(x, given)
  if list?(x)
    map((y) -> put_types(y, given), x)
  elsif not map?(x)
    x
  elsif string?(x[:n]) and empty?(x[:a] or []) and pair_value(x.n, given) != nil
    pair_value(x.n, given)
  else
    each_field((y) -> put_types(y, given), x)
  end
end

def record_form(p, c)
  name = snake(first(p))
  append(
    [sym("blue-record"), sym("%root/#{name}"), sym("%root/#{name}?")],
    map(
      fn(f)
        if f.type.n == first(p)
          {kw: f.name}
        else
          [{kw: f.name}, blue_type(metal(f.type, c))]
        end
      end,
      second(p).fields
    )
  )
end

@doc """
forms_of: a parsed Blood file as a program of forms, its `main` run last and its answer the program's own.
"""
def forms_of(its)
  sized_forms(its, [])
end

def sized_forms(its, keys)
  found = cell([])
  forms = forms_with(settled_types(its, keys), found, keys)
  more = distinct(append(keys, cell_get(found)))
  if length(more) == length(keys)
    forms
  else
    sized_forms(its, more)
  end
end

def sized_parts(p, keys)
  item = second(p)
  if item.k == :struct
    {**item, fields: field_sizes(item.fields, first(p), keys)}
  else
    {
      **item,
      variants: map(
        (v) -> {**v, fields: field_sizes(v[:fields] or [], first(p), keys)},
        item.variants
      )
    }
  end
end

def forms_with(its, found, keys)
  of = (k) -> filter((i) -> i.k == k, its)
  own = append(of(:struct), of(:enum))
  takes = (i) -> not empty?(i[:params] or [])
  generic = map((i) -> [i.name, i], append(PRELUDE, filter(takes, own)))
  types = append(
    map((i) -> [i.name, shaped(i)], filter((i) -> not takes(i), own)),
    map(
      (p) -> [first(p), shaped(sized_parts(p, keys))],
      instances(its, generic)
    )
  )
  fns = of(:fn)
  ns = map((i) -> i.ns, its)
  c1 = {
    types:,
    fns: append(
      map((f) -> [f.name, f], fns),
      map((f) -> ["#{f.ns}.#{f.name}", f], fns)
    ),
    consts: [],
    globals: map((f) -> f.name, fns),
    used: cell([]),
    found:,
    ns:
  }
  c2 = {**c1, consts: map((k) -> [k.name, metal(k.type, c1)], of(:const))}
  records = map(
    (p) -> record_form(p, c2),
    filter((p) -> second(p)[:picks].nil?, types)
  )
  c = {**c2, records:}
  given = map(
    (f) -> tuple_form(fun_name(f.name), outs_named(f, c)),
    filter((f) -> length(outs_of(f, c)) > 1, fns)
  )
  consts = map(
    fn(k)
      [
        sym("define"),
        sym("%root/#{k.name}"),
        met(
          low(k.value, [], metal(k.type, c), c),
          metal(k.type, c),
          k.name,
          c
        ).n
      ]
    end,
    of(:const)
  )
  run = if any?((f) -> f.name == "main", fns)
    [call("kiban/leave", [[sym(fun_name("main"))]])]
  else
    []
  end
  append(
    append(records, distinct(given)),
    append(
      append(
        consts,
        unstepped(map((f) -> procedure(f, c), fns), append(records, given))
      ),
      run
    )
  )
end

@doc """
cast: a Blood file's text as blue source.
"""
def cast(text)
  written(distinct(forms_of(items(text))))
end

def said_by(body)
  cast(join_lines(["namespace a", "", body]))
end

def told_why(body)
  said_by(body)
  "nothing was refused"
rescue e
  e.message
end

test "a loop that changes its names is a definition that calls itself with the new ones"
  out = said_by(
    join_lines(
      [
        "fn sum(n: u64) -> u64 {",
        "  let mut s: u64 = 0",
        "  let mut i: u64 = 0",
        "  while i < n {",
        "    s += i",
        "    i += 1",
        "  }",
        "  s",
        "}"
      ]
    )
  )
  assert contains?(out, "def sum(n: Int) -> Int")
  assert contains?(out, "def sum__loop_0(")
  assert contains?(out, "i < n")
end

test "a list a function may change comes back, and the caller holds the new one"
  out = said_by(
    join_lines(
      [
        "fn fill(mut xs: Vec<f64>, v: f64) {",
        "  xs[0] = v",
        "}",
        "fn twice(mut xs: Vec<f64>) {",
        "  fill(mut xs, 1.0)",
        "  fill(mut xs, 2.0)",
        "}"
      ]
    )
  )
  assert contains?(out, "def fill(xs: List(Float), v: Float) -> List(Float)")
  assert contains?(out, "update_at(xs, 0, v)")
end

test "two things handed back are a record named for the function"
  out = said_by(
    join_lines(
      [
        "fn step(mut xs: Vec<u64>, mut ys: Vec<u64>) {",
        "  xs[0] = 1",
        "  ys[0] = 2",
        "}"
      ]
    )
  )
  assert contains?(out, "record step__left(xs: List(Int), ys: List(Int))")
end

test "a main is run once, for its status"
  out = said_by(join_lines(["fn main() -> i64 {", "  3", "}"]))
  assert contains?(out, "def main_status() -> Int")
  assert contains?(out, "leave") and not contains?(out, "def main()")
end

test "what has no meaning here is refused by its name"
  assert contains?(told_why("fn f(n: u128) -> u128 { n }"), "the type u128")
  assert contains?(told_why("fn f(n: u64) -> u64 { nowhere(n) }"), "nowhere")
end

test "a narrow number is asked for its ends wherever it is made, and not where it cannot miss them"
  out = said_by("fn f(a: u32, b: u32) -> u32 { a + b }")
  assert contains?(out, "fits((a + b), 0, 4294967295)")
  assert contains?(
    said_by("fn f(a: u32) -> u64 { a.to_u64() }"),
    unlines(["", "a"])
  )
  assert contains?(said_by("fn f(a: u64) -> u32 { a.to_u32() }"), "fits(a, 0,")
  assert contains?(
    said_by("fn f(a: u64) -> i64 { a.to_i64() }"),
    unlines(["", "a"])
  )
  assert contains?(
    said_by("fn f(a: i32) -> i64 { a.to_i64() }"),
    unlines(["", "a"])
  )
  assert contains?(said_by("fn f(a: i32) -> u64 { a.to_u64() }"), "whole(a)")
end

test "a number that may lie below nothing is cut toward nothing when it is divided"
  assert contains?(
    said_by("fn f(a: i64, b: i64) -> i64 { a / b }"),
    "9223372036854775807, a, b)"
  )
  assert contains?(
    said_by("fn f(a: i32, b: i32) -> i32 { a % b }"),
    "rem_in(a, b)"
  )
  assert contains?(said_by("fn f(a: u64, b: u64) -> u64 { a % b }"), "a % b")
end

test "a number written in sixteens, and one with its kind behind it"
  assert number("0xFFFF_FFFFu32", nil) == plain(4_294_967_295, :u32)
  assert number("0xf64", nil) == plain(3940, :whole)
  assert number("12i32", :float) == plain(12, :i32)
  assert number("3", :u16) == plain(3, :u16)
  assert number("2", :float) == plain({flt: 2.0}, :float)
end

test "a list is made empty and grown, and the whole of it is itself"
  out = said_by(
    join_lines(
      [
        "fn f(n: u64) -> u64 {",
        "  let xs: Vec<u64> = Vec.with_capacity(n * 2)",
        "  xs.push(n)",
        "  g(xs[0..xs.len()])",
        "}",
        "fn g(xs: [u64]) -> u64 { xs[0] }"
      ]
    )
  )
  assert contains?(out, "room(n_room")
  assert contains?(out, "append(xs")
  assert contains?(out, "n * 2")
  assert contains?(told_why("fn f(xs: [u64]) -> [u64] { xs[1..2] }"), "a part")
  assert contains?(
    told_why(join_lines(["fn f() {", "  let xs = Vec.new()", "}"])),
    "item"
  )
end

test "what a program says must be so is asked"
  out = said_by(
    join_lines(["fn f(n: u64) -> u64 {", "  assert n < 9", "  n", "}"])
  )
  assert contains?(out, "sure((n < 9))")
end

test "a u64 of any size is held as its bits, in every place it may land and nowhere else"
  out = said_by(
    join_lines(
      [
        "fn f(n: u64) -> u64 {",
        "  let s: u64 = n",
        "  s = s ^ (s << 13u64)",
        "  s = s ^ (s >> 7u64)",
        "  s",
        "}",
        "fn g(n: u64) -> u64 { f(n) + 1 }",
        "fn h(n: u64) -> u64 { n + 1 }"
      ]
    )
  )
  assert contains?(out, "shl(64, false,")
  assert contains?(out, "shift_right_logical(")
  assert contains?(out, "add_u64(f(n), 1)")
  assert contains?(out, "(n + 1)")
end

test "a full u64 is compared, divided and written by its size"
  out = said_by(
    join_lines(
      [
        "fn f(a: u64) -> str {",
        "  let b: u64 = a.wrapping_mul(0x9e3779b97f4a7c15u64)",
        "  if b < a { return \"less\" }",
        "  if b >= a { return \"$b\" }",
        "  let c: u64 = b % a + b / 2",
        "  \"$c\"",
        "}"
      ]
    )
  )
  assert contains?(out, "below(b__s1, a)")
  assert contains?(out, "(not below(b__s1, a))")
  assert contains?(out, "show_u64(b__s1)")
  assert contains?(out, "(rem_u64(b__s1, a) + div_u64(b__s1, 2))")
end

test "a full u64 in one list makes every list of them one"
  out = said_by(
    join_lines(
      [
        "fn f(mut xs: buf<u64>, n: u64) {",
        "  xs[n] = n.rotate_left(3)",
        "}",
        "fn g(xs: buf<u64>) -> bool { xs[0] < xs[1] }"
      ]
    )
  )
  assert contains?(out, "turned(64, true, n, 3)")
  assert contains?(out, "below(")
end

test "a narrow number wraps at its own width and moves within it"
  out = said_by("fn f(a: u32, b: i32) -> u32 { a.wrapping_mul(7u32) ^ (a << 3u32) }")
  assert contains?(out, "fit(32, false, wrap_mul(a, 7))")
  assert contains?(out, "shl(32, false, a, 3)")
  assert contains?(
    said_by("fn f(a: i32, n: u32) -> i32 { a >> n }"),
    "shr(32, true, a, n)"
  )
  assert contains?(said_by("fn f() -> u64 { 1u64 << 20 }"), "1048576")
end

test "a word of a type is the same word asked of its first argument"
  cut = said_by("fn f(x: f64) -> i64 { (x + 0.5).to_i64() }")
  assert contains?(cut, "converted(\"f64\", \"i64\", (x + 0.5))")
  out = said_by("fn f(x: f64) -> f64 { std.f64.sqrt(x * x) }")
  assert contains?(out, "sqrt((x * x))")
end

test "a Blood name that is a word of blue's own is given another"
  out = said_by(
    join_lines(
      [
        "fn f(end: u64, mut list: [u64]) -> u64 {",
        "  let count: u64 = list.len()",
        "  list[0] = end",
        "  count + end",
        "}"
      ]
    )
  )
  assert contains?(out, "def f(n_end: Int, n_list: List(Int))")
  assert contains?(out, "n_count__s1 = count(n_list)")
end

SHAPES = unlines(
  [
    "enum Side { Bid, Ask }",
    "enum Shape { Dot, Circle(f64), Box { w: f64, h: f64 } }",
    "enum Tree { Leaf, Node { left: i64, right: i64 } }",
    "struct Pair<A, B> { one: A, two: B }"
  ]
)

def said_of(body)
  said_by("#{SHAPES}#{body}")
end

def why_of(body)
  told_why("#{SHAPES}#{body}")
end

test "an enum that carries nothing is a small number, and a comparison of two is one of numbers"
  text = said_of(
    join_lines(
      [
        "fn f(s: Side) -> Side { match s { Side.Bid => .Ask, .Ask => Side.Bid } }",
        "fn g(a: Side) -> bool { a == .Ask }"
      ]
    )
  )
  assert contains?(text, "def f(s: Int) -> Int")
  assert contains?(text, "s == 0")
  assert contains?(text, "a == 1")
  assert not contains?(text, "record side")
end

test "an enum whose variants carry parts is one record with a tag, its parts shared by type"
  text = said_of(
    join_lines(
      [
        "fn f(r: f64) -> Shape { Shape.Circle(r) }",
        "fn g(s: Shape) -> f64 { match s { .Dot => 0.0, .Circle(r) => r, .Box { w, h: tall } => w * tall } }",
        "fn k() -> Shape { Shape.Dot }"
      ]
    )
  )
  assert contains?(text, "record shape(tag: Int, f64__0: Float, f64__1: Float)")
  assert contains?(text, "shape(1, r, 0.0)")
  assert contains?(text, "shape(0, 0.0, 0.0)")
  assert contains?(text, "s.tag == 1")
  assert contains?(why_of("fn f() -> Shape { Shape.Round }"), "Shape")
end

test "an enum of one full variant and one empty is a record or nil"
  text = said_of(
    join_lines(
      [
        "fn f(t: Tree) -> i64 { match t { .Leaf => 0, .Node { left, .. } => left } }",
        "fn g() -> Tree { .Leaf }"
      ]
    )
  )
  assert contains?(text, "t.nil?")
  assert not contains?(text, "tree(tag")
end

test "a type that takes others is made once for each of them"
  text = said_of(
    join_lines(
      [
        "fn f(a: u8) -> Pair<u8, Side> { Pair { one: a, two: .Ask } }",
        "fn g(a: bool) -> Option<Pair<bool, bool>> { .Some(Pair { one: a, two: a }) }"
      ]
    )
  )
  assert contains?(text, "record pair_u8_side(one: Int, two: Int)")
  assert contains?(text, "record pair_bool_bool(one: Bool, two: Bool)")
  assert contains?(text, "record option_pair_bool_bool(tag: Int")
end

test "a guard is asked with what its pattern names, and the arms after it are still tried"
  text = said_of(
    join_lines(
      [
        "fn f(n: i64) -> i64 { match n { 1 | 2 => 7, m if m > 9 => m, _ => 0 } }",
        "fn g(s: Shape) -> i64 { match s { .Circle(r) if r > 1.0 => 1, .Circle(_) => 2, _ => 3 } }"
      ]
    )
  )
  assert contains?(text, "(n == 1) or (n == 2)")
  assert contains?(text, "n > 9")
  assert contains?(text, "s.f64__0 > 1.0")
  assert contains?(
    why_of("fn f(n: i64) -> i64 { match n { a | b => 1, _ => 0 } }"),
    "one of several patterns"
  )
  assert contains?(
    why_of("fn f(n: i64) -> i64 { match n { m if m > 9 => m } }"),
    "no arm"
  )
end

test "a question may name what it finds, in an if, a while and a let"
  text = said_of(
    join_lines(
      [
        "fn one(n: u8) -> Option<u8> { if n > 3u8 { return .Some(n) }",
        " .None }",
        "fn f(n: u8) -> u64 { if one(n) is .Some(v) && v > 4u8 { v.to_u64() } else { 0 } }",
        "fn g(n: u8) -> u64 { let .Some(v) = one(n) else { return 1 }",
        " v.to_u64() }",
        "fn h(n: u8) -> u64 { let mut k = 0u64",
        " while one(n) is .Some(_) { k = k + 1",
        " if k > 3 { break } }",
        " k }"
      ]
    )
  )
  assert contains?(text, "tag == 1")
  assert contains?(text, "u8__0 > 4")
  assert contains?(
    why_of(join_lines(["fn f(n: u8) -> u8 { let .Some(v) = .None", " v }"])),
    "nothing says its type"
  )
  assert contains?(
    why_of(
      join_lines(["fn f(o: Option<u8>) -> u8 { let .Some(v) = o", " v }"])
    ),
    "may not fit"
  )
end

test "a failure asked about with ? leaves the function with it"
  text = said_of(
    join_lines(
      [
        "fn cut(a: i64, b: i64) -> Result<i64, Side> { if b == 0 { return .Err(.Ask) }",
        " .Ok(a / b) }",
        "fn f(a: i64) -> Result<f64, Side> { let q = cut(a, 2)?",
        " .Ok(q.to_f64()) }",
        "fn o(a: Option<i64>) -> Option<bool> { let v = a?",
        " .Some(v > 0) }"
      ]
    )
  )
  assert contains?(text, "result_f64_side(1, 0.0, ")
  assert contains?(text, "option_bool(0, false)")
end

test "a choice takes its type from its ways, a bare number from the way beside it"
  text = said_of(
    join_lines(
      [
        "fn f(a: f64, b: bool) -> f64 { let x = if b { a } else { 1.5 }",
        " x }",
        "fn g(a: u8, b: bool) -> u8 { let x = if b { 1 } else { a }",
        " x }"
      ]
    )
  )
  assert contains?(text, "def f(a: Float, b: Bool) -> Float")
  assert contains?(
    why_of(
      join_lines(
        [
          "fn f(b: bool) -> i64 { let x = if b { return 1 } else { return 2 }",
          " x }"
        ]
      )
    ),
    "nothing says"
  )
end

test "text is not made of a value with parts"
  assert contains?(why_of("fn f(s: Side) -> str { \"$s\" }"), "with parts")
end
