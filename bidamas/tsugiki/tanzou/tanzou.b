@moduledoc """
tanzou (鍛造, forging): a guest language's typed functions as machine code. It reads the lowered forms any guest makes from `tsugiki/haba`'s words, never the guest's grammar, and writes one static x86-64 program through `kikaigo` and `kaaneru/erufu`.

Only a function whose every step is on whole words, doubles and truths is forged; any other is refused by name and stays where it ran. A forged function has no effects, so a trap in it is no answer at all: the caller runs the same call the slow way, which gives the exact value or the exact report.

    kind_name(:float) #=> "a double"
"""

use("junjo", [:sort_by])
use("kaaneru/erufu", [:executable])
use("kikaigo", [:assemble])
use("retsu", %i[first flat_map last rest])
use("shisutemu", %i[status_of stdout_of])
use("tsugiki/haba", %i[bits_of of_bits])

HOMES = %w[rbx r12 r13 r14 r15]

@doc """
kind_name: a kind of value as a reader says it.

    kind_name(:int) #=> "a word"
"""
def kind_name(kind)
  if kind == :int
    "a word"
  elsif kind == :float
    "a double"
  elsif kind == :bool
    "a truth"
  else
    "nothing"
  end
end

def unforged(why)
  raise(:unforged, why)
end

def head_of(f)
  if list?(f) and length(f) > 0 and symbol?(f[0])
    to_s(f[0])
  end
end

@doc """
atom?: Whether x is a scalar rather than a list; false for nil.
"""
def atom?(f)
  not list?(f)
end

def bindings(f)
  h = head_of(f)
  if h == "let" or h == "let*"
    f[1]
  else
    []
  end
end

@doc """
weights: how often each name is used in a form, a use inside a loop counted eight times for each loop round it.
"""
def weights(m, f, w)
  if symbol?(f)
    n = to_s(f)
    assoc(m, n, (get(m, n) or 0) + w)
  elsif list?(f)
    inner = if head_of(f) == "while"
      w * 8
    else
      w
    end
    reduce((acc, x) -> weights(acc, x, inner), m, f)
  else
    m
  end
end

@doc """
names_in: every name a form binds, in order.
"""
def names_in(f)
  if list?(f)
    append(map((b) -> to_s(b[0]), bindings(f)), flat_map(f, names_in))
  else
    []
  end
end

@doc """
homes: where each name of a function lives: the busiest in the registers a call keeps, a parameter where the caller put it, any other in a slot of the frame.
"""
def homes(d)
  own = names_in(d.body)
  params = map((p) -> p[0], d.params)
  all = append(params, own)
  if length(map_entries(reduce((m, n) -> assoc(m, n, true), {}, all))) !=
      length(all)
    unforged("a name bound twice")
  end
  used = weights({}, d.body, 1)
  ranked = reverse(sort_by((n) -> get(used, n) or 0, all))
  chosen = take(length(HOMES), ranked)
  n = length(params)
  kept = reduce(
    (m, i) -> assoc(m, chosen[i], {reg: HOMES[i]}),
    {},
    range(length(chosen))
  )
  with_params = reduce(
    (m, i) -> or_put(m, params[i], {disp: 16 + 8 * (n - 1 - i)}),
    kept,
    range(n)
  )
  slots = filter((x) -> get(with_params, x).nil?, own)
  {
    at: reduce(
      (m, i) -> assoc(m, slots[i], {disp: -8 * (i + 1)}),
      with_params,
      range(length(slots))
    ),
    regs: take(length(chosen), HOMES),
    slots: length(slots),
    moved: filter((i) -> get(kept, params[i]) != nil, range(n))
  }
end

def or_put(m, k, v)
  if get(m, k).nil?
    assoc(m, k, v)
  else
    m
  end
end

def small?(n)
  n >= -2_147_483_648 and n <= 2_147_483_647
end

def constant(n, dst)
  if small?(n)
    [{op: "mov", dst:, imm: n}]
  else
    [{op: "movabs", dst:, imm: n}]
  end
end

def home_of(env, name)
  h = get(env, name)
  if h.nil?
    unforged("the name `#{name}`")
  end
  h
end

@doc """
fetched: the code that puts a constant or a name into a register, and its kind.
"""
def fetched(env, f, dst)
  if f.nil?
    [[], :nil]
  elsif f == true or f == false
    [
      constant(
        if f
          1
        else
          0
        end,
        dst
      ),
      :bool
    ]
  elsif integer?(f)
    [constant(f, dst), :int]
  elsif float?(f)
    [constant(bits_of(f), dst), :float]
  elsif symbol?(f)
    h = home_of(env, to_s(f))
    if h.at[:reg] == dst
      [[], h.kind]
    elsif h.at[:reg] != nil
      [[{op: "mov", dst:, src: h.at.reg}], h.kind]
    else
      [[{op: "load", dst:, disp: h.at.disp}], h.kind]
    end
  else
    unforged("a constant that is not a number")
  end
end

def stored(h, src)
  if h.at[:reg] != nil
    [{op: "mov", dst: h.at.reg, src:}]
  else
    [{op: "store", src:, disp: h.at.disp}]
  end
end

def label(c)
  cell_put(c.labels, cell_get(c.labels) + 1)
  "l#{cell_get(c.labels)}"
end

@doc """
operands: the code that leaves `a` in rax and says where `b` is: a register or a small constant.
"""
def operands(c, env, a, b)
  h = if symbol?(b)
    home_of(env, to_s(b))
  end
  if integer?(b) and small?(b)
    x = value(c, env, a)
    {code: x[0], a: x[1], b: :int, by: {imm: b}}
  elsif h != nil and h.at[:reg] != nil
    x = value(c, env, a)
    {code: x[0], a: x[1], b: h.kind, by: {src: h.at.reg}}
  elsif atom?(b)
    x = value(c, env, a)
    y = fetched(env, b, "rcx")
    {code: append(x[0], y[0]), a: x[1], b: y[1], by: {src: "rcx"}}
  else
    y = value(c, env, b)
    x = value(c, env, a)
    code = if atom?(a)
      append(y[0], [{op: "mov", dst: "rcx", src: "rax"}], x[0])
    else
      append(y[0], [{op: "push", src: "rax"}], x[0], [{op: "pop", dst: "rcx"}])
    end
    {code:, a: x[1], b: y[1], by: {src: "rcx"}}
  end
end

def ints(o, what)
  if o.a != :int or o.b != :int
    unforged("`#{what}` of #{kind_name(o.a)} and #{kind_name(o.b)}")
  end
  o
end

def by(op, o)
  if o.by[:imm].nil?
    {op:, dst: "rax", src: o.by.src}
  else
    {op:, dst: "rax", imm: o.by.imm}
  end
end

@doc """
in_rcx: an operand that must be in a register, moved to rcx when it is a constant.
"""
def in_rcx(o)
  if o.by[:imm].nil?
    [[], o.by.src]
  else
    [[{op: "mov", dst: "rcx", imm: o.by.imm}], "rcx"]
  end
end

def trap_if(cond)
  [{op: "j", cond:, label: "trap"}]
end

DOUBLE = {"+" => "addsd", "-" => "subsd", "*" => "mulsd", "/" => "divsd"}

def doubles(o)
  y = in_rcx(o)
  append(
    o.code,
    y[0],
    [
      {op: "movq_in", dst: "xmm0", src: "rax"},
      {op: "movq_in", dst: "xmm1", src: y[1]}
    ]
  )
end

def double_step(o, op)
  append(
    doubles(o),
    [
      {op: get(DOUBLE, op), dst: "xmm0", src: "xmm1"},
      {op: "movq_out", dst: "rax", src: "xmm0"}
    ]
  )
end

WORDS = {"+" => "add", "-" => "sub", "*" => "imul"}

@doc """
arith: `+`, `-` or `*` on two words or two doubles; a word that leaves 64 bits traps when `checked`.
"""
def arith(c, env, op, a, b, checked)
  o = operands(c, env, a, b)
  if o.a == :float and o.b == :float
    [double_step(o, op), :float]
  else
    ints(o, op)
    y = if op == "*"
      in_rcx(o)
    else
      [[], nil]
    end
    step = if op == "*"
      {op: "imul", dst: "rax", src: y[1]}
    else
      by(get(WORDS, op), o)
    end
    guard = if checked
      trap_if("o")
    else
      []
    end
    [append(o.code, y[0], [step], guard), :int]
  end
end

@doc """
power_of_two: which power of two a number is, from 2 up, or nil.

    [power_of_two(8), power_of_two(6)] #=> [3, nil]
"""
def power_of_two(n)
  if n != nil
    find(range(1, 31), (k) -> shift_left(1, k) == n)
  end
end

@doc """
unsigned: one checked operation on unsigned 64-bit words.
"""
def unsigned(c, env, op, a, b)
  o = ints(operands(c, env, a, b), op)
  y = in_rcx(o)
  power = if op == "div" or op == "rem"
    power_of_two(o.by[:imm])
  end
  step = if op == "add" or op == "sub"
    append([by(op, o)], trap_if("b"))
  elsif power != nil and op == "rem"
    [{op: "and", dst: "rax", imm: o.by.imm - 1}]
  elsif power != nil
    [{op: "shr", dst: "rax", imm: power}]
  elsif op == "mul"
    append(y[0], [{op: "mul", dst: y[1]}], trap_if("o"))
  else
    append(
      y[0],
      [{op: "cmp", dst: y[1], imm: 0}],
      trap_if("e"),
      [{op: "xor", dst: "rdx", src: "rdx"}, {op: "div", dst: y[1]}],
      if op == "rem"
        [{op: "mov", dst: "rax", src: "rdx"}]
      else
        []
      end
    )
  end
  [append(o.code, step), :int]
end

@doc """
signed: a division or remainder that truncates; a divisor of 0 or -1 traps, so the slow way decides it.
"""
def signed(c, env, op, a, b)
  o = ints(operands(c, env, a, b), op)
  y = in_rcx(o)
  guard = if o.by[:imm] != nil and o.by.imm > 0
    []
  else
    append(
      [{op: "cmp", dst: y[1], imm: 0}],
      trap_if("e"),
      [{op: "cmp", dst: y[1], imm: -1}],
      trap_if("e")
    )
  end
  tail = if op == "rem"
    [{op: "mov", dst: "rax", src: "rdx"}]
  else
    []
  end
  [
    append(o.code, y[0], guard, [{op: "cqo"}, {op: "idiv", src: y[1]}], tail),
    :int
  ]
end

LOWEST = -9_223_372_036_854_775_807 - 1

HIGHEST = 9_223_372_036_854_775_807

def against(n, cond)
  if small?(n)
    append([{op: "cmp", dst: "rax", imm: n}], trap_if(cond))
  else
    append(
      [{op: "movabs", dst: "rcx", imm: n}, {op: "cmp", dst: "rax", src: "rcx"}],
      trap_if(cond)
    )
  end
end

@doc """
within: a trap when the word in rax is outside `low` to `high`.
"""
def within(low, high)
  if low == LOWEST and high == HIGHEST
    []
  elsif low == 0
    against(high, "a")
  else
    append(against(low, "l"), against(high, "g"))
  end
end

@doc """
fitted: the low `bits` bits of the word in rax, read as signed or not.
"""
def fitted(bits, signed)
  if bits == 64
    []
  else
    [
      {op: "shl", dst: "rax", imm: 64 - bits},
      {
        op: if signed
          "sar"
        else
          "shr"
        end,
        dst: "rax",
        imm: 64 - bits
      }
    ]
  end
end

def shifted_by(c, env, op, a, n, bits)
  o = ints(operands(c, env, a, n), op)
  if o.by[:imm] != nil
    if o.by.imm < 0 or o.by.imm >= bits
      unforged("a shift past the width")
    end
    [
      append(
        o.code,
        if o.by.imm == 0
          []
        else
          [{op:, dst: "rax", imm: o.by.imm}]
        end
      ),
      :int
    ]
  else
    moved = if o.by.src == "rcx"
      []
    else
      [{op: "mov", dst: "rcx", src: o.by.src}]
    end
    [
      append(
        o.code,
        moved,
        [{op: "cmp", dst: "rcx", imm: bits}],
        trap_if("ae"),
        [{op:, dst: "rax"}]
      ),
      :int
    ]
  end
end

@doc """
CODES: for each comparison of signed words, the condition that holds when it is false.

    get(CODES, "<") #=> "ge"
"""
CODES = {
  "<" => "ge",
  ">" => "le",
  "<=" => "g",
  ">=" => "l",
  "equal?" => "ne",
  "rt-below" => "ae"
}

FLOAT_CODES = {
  "<" => [true, "be"],
  ">" => [false, "be"],
  "<=" => [true, "b"],
  ">=" => [false, "b"]
}

def compared(c, env, op, a, b, to)
  o = operands(c, env, a, b)
  if o.a == :float and o.b == :float and op == "equal?"
    append(
      doubles(o),
      [
        {op: "ucomisd", dst: "xmm0", src: "xmm1"},
        {op: "j", cond: "p", label: to},
        {op: "j", cond: "ne", label: to}
      ]
    )
  elsif o.a == :float and o.b == :float and get(FLOAT_CODES, op) != nil
    row = get(FLOAT_CODES, op)
    pair = if row[0]
      {op: "ucomisd", dst: "xmm1", src: "xmm0"}
    else
      {op: "ucomisd", dst: "xmm0", src: "xmm1"}
    end
    append(doubles(o), [pair, {op: "j", cond: row[1], label: to}])
  elsif o.a == o.b and (o.a == :int or o.a == :bool and op == "equal?")
    append(o.code, [by("cmp", o), {op: "j", cond: get(CODES, op), label: to}])
  else
    unforged("`#{op}` of #{kind_name(o.a)} and #{kind_name(o.b)}")
  end
end

@doc """
branch_unless: the code that jumps to `to` when a form is false.
"""
def branch_unless(c, env, f, to)
  core = exact(f)
  h = head_of(core)
  if core == true
    []
  elsif core == false
    [{op: "jmp", label: to}]
  elsif get(CODES, h or "") != nil
    compared(c, env, h, core[1], core[2], to)
  elsif h == "not"
    over = label(c)
    append(
      branch_unless(c, env, core[1], over),
      [{op: "jmp", label: to}, {op: "label", name: over}]
    )
  elsif h == "if" and core[3] == false
    append(
      branch_unless(c, env, core[1], to),
      branch_unless(c, env, core[2], to)
    )
  elsif h == "if"
    other = label(c)
    done = label(c)
    append(
      branch_unless(c, env, core[1], other),
      branch_unless(c, env, core[2], to),
      [{op: "jmp", label: done}, {op: "label", name: other}],
      branch_unless(c, env, core[3], to),
      [{op: "label", name: done}]
    )
  elsif h == "begin"
    append(
      flat_map(but_last(rest(core)), (x) -> value(c, env, x)[0]),
      branch_unless(c, env, last(core), to)
    )
  else
    x = value(c, env, core)
    if x[1] != :bool
      unforged("a test of #{kind_name(x[1])}")
    end
    append(
      x[0],
      [{op: "cmp", dst: "rax", imm: 0}, {op: "j", cond: "e", label: to}]
    )
  end
end

def but_last(xs)
  take(length(xs) - 1, xs)
end

SAME = {
  "+" => "add",
  "-" => "sub",
  "*" => "mul",
  "wrapping_add" => "add",
  "wrapping_sub" => "sub",
  "wrapping_mul" => "mul",
  "<" => "below",
  "rt-add-u64" => "add",
  "rt-sub-u64" => "sub",
  "rt-mul-u64" => "mul",
  "rt-below" => "below",
  "rt-add-in" => "add",
  "rt-sub-in" => "sub",
  "rt-mul-in" => "mul"
}

def meant(f)
  h = head_of(f)
  op = if h != nil
    get(SAME, h)
  end
  if op != nil and atom?(f[length(f) - 1]) and atom?(f[length(f) - 2])
    [op, f[length(f) - 2], f[length(f) - 1]]
  end
end

@doc """
endings: the forms a choice may answer with, a value it named first read as what it stands for.
"""
def endings(f)
  h = head_of(f)
  if h == "if" and length(f) == 4
    append(endings(f[2]), endings(f[3]))
  elsif h == "let" and length(f[1]) == 1 and head_of(f[2]) == "if"
    own = f[1][0]
    map(
      fn(x)
        if x == own[0]
          own[1]
        else
          x
        end
      end,
      endings(f[2])
    )
  else
    [f]
  end
end

TESTS = %w[if < > <= >= equal? not rt-below]

@doc """
quiet_test?: whether a test only compares names and constants, so leaving it out changes nothing.
"""
def quiet_test?(f)
  atom?(f) or
    member?(head_of(f), TESTS) and not any?((x) -> not quiet_test?(x), rest(f))
end

def quiet_tests?(f)
  h = head_of(f)
  if h == "if"
    quiet_test?(f[1]) and quiet_tests?(f[2]) and quiet_tests?(f[3])
  elsif h == "let"
    quiet_tests?(f[2])
  else
    true
  end
end

def mentions?(f, names)
  if list?(f)
    any?((x) -> mentions?(x, names), f)
  else
    symbol?(f) and member?(to_s(f), names)
  end
end

@doc """
exact: the one checked operation a choice between a fast way and a safe way stands for, or the form itself. Both ways give the same number wherever neither traps.
"""
def exact(f)
  h = head_of(f)
  if h != "if" and h != "let"
    f
  else
    ends = endings(f)
    safe = find(ends, (x) -> starts_with?(head_of(x) or "", "rt-"))
    want = if safe != nil
      meant(safe)
    end
    if want != nil and
        not any?((x) -> meant(x) != want, ends) and
        quiet_tests?(f) and
        not mentions?(safe, names_in(f))
      safe
    else
      f
    end
  end
end

def bound(c, env, pairs, body)
  if length(pairs) == 0
    body(env)
  else
    p = first(pairs)
    x = value(c, env, p[1])
    if x[1] == :nil
      unforged("a name for nothing")
    end
    name = to_s(p[0])
    h = {at: get(c.homes, name), kind: x[1]}
    y = bound(c, assoc(env, name, h), rest(pairs), body)
    [append(x[0], stored(h, "rax"), y[0]), y[1]]
  end
end

def sequence(c, env, xs)
  if length(xs) == 0
    [[], :nil]
  else
    ys = map((x) -> value(c, env, x), xs)
    [flat_map(ys, first), last(ys)[1]]
  end
end

def chosen(c, env, f)
  other = label(c)
  done = label(c)
  guard = branch_unless(c, env, f[1], other)
  a = value(c, env, f[2])
  b = if length(f) > 3
    value(c, env, f[3])
  else
    [[], :nil]
  end
  kind = if a[1] == b[1]
    a[1]
  elsif a[1] == :nil or b[1] == :nil
    :nil
  else
    unforged("a choice between #{kind_name(a[1])} and #{kind_name(b[1])}")
  end
  [
    append(
      guard,
      a[0],
      [{op: "jmp", label: done}, {op: "label", name: other}],
      b[0],
      [{op: "label", name: done}]
    ),
    kind
  ]
end

def truth(c, env, f)
  no = label(c)
  done = label(c)
  [
    append(
      branch_unless(c, env, f, no),
      [
        {op: "mov", dst: "rax", imm: 1},
        {op: "jmp", label: done},
        {op: "label", name: no},
        {op: "mov", dst: "rax", imm: 0},
        {op: "label", name: done}
      ]
    ),
    :bool
  ]
end

def called(c, env, name, args)
  d = get(c.fns, name)
  if d.nil?
    unforged("a call of `#{name}`")
  end
  xs = map((a) -> value(c, env, a), args)
  if map((x) -> x[1], xs) != map((p) -> p[1], d.params)
    unforged("a call of `#{name}` with other kinds")
  end
  [
    append(
      flat_map(xs, (x) -> append(x[0], [{op: "push", src: "rax"}])),
      [
        {op: "call_label", label: name},
        {op: "add", dst: "rsp", imm: 8 * length(xs)}
      ]
    ),
    d.ret
  ]
end

BITS = {"bit_and" => "and", "bit_or" => "or", "bit_xor" => "xor"}

WRAPS = {"wrapping_add" => "+", "wrapping_sub" => "-", "wrapping_mul" => "*"}

UNSIGNED = {
  "rt-add-u64" => "add",
  "rt-sub-u64" => "sub",
  "rt-mul-u64" => "mul",
  "rt-div-u64" => "div",
  "rt-rem-u64" => "rem"
}

INSIDE = {"rt-add-in" => "+", "rt-sub-in" => "-", "rt-mul-in" => "*"}

SIGNED_WIDTHS = {"i8" => 8, "i16" => 16, "i32" => 32, "i64" => 64}

UNSIGNED_WIDTHS = {"u8" => 8, "u16" => 16, "u32" => 32, "u64" => 64}

@doc """
value: the code that leaves a form's value in rax, and the value's kind.
"""
def value(c, env, whole)
  f = exact(whole)
  h = head_of(f)
  if atom?(f)
    fetched(env, f, "rax")
  elsif h == "let" or h == "let*"
    bound(c, env, f[1], (e) -> sequence(c, e, drop(2, f)))
  elsif h == "begin"
    sequence(c, env, rest(f))
  elsif h == "if"
    chosen(c, env, f)
  elsif h == "set!"
    x = value(c, env, f[2])
    own = home_of(env, to_s(f[1]))
    if x[1] != own.kind
      unforged("`#{to_s(f[1])}` set to another kind")
    end
    [append(x[0], stored(own, "rax")), :nil]
  elsif h == "while"
    top = label(c)
    done = label(c)
    [
      append(
        [{op: "label", name: top}],
        branch_unless(c, env, f[1], done),
        sequence(c, env, drop(2, f))[0],
        [{op: "jmp", label: top}, {op: "label", name: done}]
      ),
      :nil
    ]
  elsif get(CODES, h or "") != nil or h == "not"
    truth(c, env, f)
  elsif member?(h, %w[+ - *]) and length(f) == 3
    arith(c, env, h, f[1], f[2], true)
  elsif h == "-" and length(f) == 2
    negated(value(c, env, f[1]))
  elsif get(WRAPS, h or "") != nil
    arith(c, env, get(WRAPS, h), f[1], f[2], false)
  elsif get(BITS, h or "") != nil
    o = ints(operands(c, env, f[1], f[2]), h)
    [append(o.code, [by(get(BITS, h), o)]), :int]
  elsif h == "bit_not"
    x = value(c, env, f[1])
    [append(x[0], [{op: "not", dst: "rax"}]), :int]
  elsif h != nil and starts_with?(h, "rt-")
    guest_word(c, env, h, rest(f))
  elsif h != nil
    called(c, env, h, rest(f))
  else
    unforged("a call of a value")
  end
end

def negated(x)
  if x[1] == :float
    [
      append(
        x[0],
        [
          {op: "movabs", dst: "rcx", imm: LOWEST},
          {op: "xor", dst: "rax", src: "rcx"}
        ]
      ),
      :float
    ]
  elsif x[1] == :int
    [append(x[0], [{op: "neg", dst: "rax"}], trap_if("o")), :int]
  else
    unforged("the negative of #{kind_name(x[1])}")
  end
end

def guest_word(c, env, h, xs)
  if get(UNSIGNED, h) != nil
    unsigned(c, env, get(UNSIGNED, h), xs[0], xs[1])
  elsif get(INSIDE, h) != nil
    x = arith(c, env, get(INSIDE, h), xs[2], xs[3], true)
    [append(x[0], within(xs[0], xs[1])), x[1]]
  elsif h == "rt-rem-in"
    signed(c, env, "rem", xs[0], xs[1])
  elsif h == "rt-div-in"
    x = signed(c, env, "div", xs[2], xs[3])
    [append(x[0], within(xs[0], xs[1])), :int]
  elsif h == "rt-fit" and integer?(xs[0]) and boolean?(xs[1])
    x = value(c, env, xs[2])
    [append(x[0], fitted(xs[0], xs[1])), :int]
  elsif h == "rt-shl" and integer?(xs[0])
    x = shifted_by(c, env, "shl", xs[2], xs[3], xs[0])
    [append(x[0], fitted(xs[0], xs[1])), :int]
  elsif h == "rt-shr" and integer?(xs[0])
    shifted_by(
      c,
      env,
      if xs[1]
        "sar"
      else
        "shr"
      end,
      xs[2],
      xs[3],
      xs[0]
    )
  elsif h == "rt-float-div"
    o = operands(c, env, xs[0], xs[1])
    if o.a != :float or o.b != :float
      unforged("a division of #{kind_name(o.a)} by #{kind_name(o.b)}")
    end
    [double_step(o, "/"), :float]
  elsif h == "rt-narrowed" and xs[0] == "f64"
    value(c, env, xs[1])
  elsif h == "rt-stop-of"
    past(c, env, xs)
  elsif h == "rt-number-word" and length(xs) == 4 and length(xs[3]) == 1
    turned(c, env, xs[0], xs[1], xs[2])
  elsif h == "rt-float-word" and xs[0] == "sqrt"
    x = value(c, env, xs[1])
    [
      append(
        x[0],
        [
          {op: "movq_in", dst: "xmm0", src: "rax"},
          {op: "sqrtsd", dst: "xmm0", src: "xmm0"},
          {op: "movq_out", dst: "rax", src: "xmm0"}
        ]
      ),
      :float
    ]
  else
    unforged("the word `#{h}`")
  end
end

@doc """
past: the first number after a range; a stop with its top bit set traps, so the slow way walks it.
"""
def past(c, env, xs)
  x = value(c, env, xs[1])
  if x[1] != :int or not boolean?(xs[2])
    unforged("a range that is not of words")
  end
  step = if xs[2]
    append([{op: "add", dst: "rax", imm: 1}], trap_if("o"))
  else
    []
  end
  over = label(c)
  y = value(c, env, xs[0])
  [
    append(
      x[0],
      [
        {op: "cmp", dst: "rax", imm: 0},
        {op: "j", cond: "ge", label: over},
        {op: "push", src: "rax"}
      ],
      y[0],
      [{op: "cmp", dst: "rax", imm: 0}],
      trap_if("ge"),
      [{op: "pop", dst: "rax"}, {op: "label", name: over}],
      step
    ),
    :int
  ]
end

@doc """
turned: a number taken to another width or to a double, where that is the same number; any other turn is refused or traps.
"""
def turned(c, env, from, name, a)
  to = after_the(name)
  x = value(c, env, a)
  if x[1] != :int
    unforged("a turn of #{kind_name(x[1])}")
  end
  if to == "f64"
    guard = if from == "u64"
      append([{op: "cmp", dst: "rax", imm: 0}], trap_if("l"))
    else
      []
    end
    [
      append(
        x[0],
        guard,
        [
          {op: "movq_in", dst: "xmm0", src: "rax"},
          {op: "cvtsi2sd", dst: "xmm0", src: "rax"},
          {op: "movq_out", dst: "rax", src: "xmm0"}
        ]
      ),
      :float
    ]
  elsif get(UNSIGNED_WIDTHS, from) != nil and
      (
        get(UNSIGNED_WIDTHS, to) != nil and
          get(UNSIGNED_WIDTHS, to) >=
            get(
              UNSIGNED_WIDTHS,
              from
            ) or
        get(SIGNED_WIDTHS, to) != nil and
          get(SIGNED_WIDTHS, to) > get(UNSIGNED_WIDTHS, from)
      )
    x
  elsif get(SIGNED_WIDTHS, from) != nil and
      get(SIGNED_WIDTHS, to) != nil and
      get(SIGNED_WIDTHS, to) >= get(SIGNED_WIDTHS, from)
    x
  else
    unforged("the turn `#{name}` of `#{from}`")
  end
end

def after_the(name)
  parts = split(name, "_")
  if first(parts) == "to" and length(parts) == 2
    parts[1]
  else
    unforged("the word `#{name}` of a number")
  end
end

@doc """
routine: the code of one function.
"""
def routine(c, d)
  own = homes(d)
  env = reduce(
    (m, p) -> assoc(m, p[0], {at: get(own.at, p[0]), kind: p[1]}),
    {},
    d.params
  )
  x = value(assoc(c, :homes, own.at), env, d.body)
  if x[1] != d.ret
    unforged("`#{d.name}` answers #{kind_name(x[1])}, not #{kind_name(d.ret)}")
  end
  n = length(d.params)
  append(
    [
      {op: "label", name: d.name},
      {op: "push", src: "rbp"},
      {op: "mov", dst: "rbp", src: "rsp"},
      {op: "sub", dst: "rsp", imm: 8 * own.slots}
    ],
    map((r) -> {op: "push", src: r}, own.regs),
    map(
      fn(i)
        {
          op: "load",
          dst: get(own.at, d.params[i][0]).reg,
          disp: 16 + 8 * (n - 1 - i)
        }
      end,
      own.moved
    ),
    x[0],
    map((r) -> {op: "pop", dst: r}, reverse(own.regs)),
    [{op: "mov", dst: "rsp", src: "rbp"}, {op: "pop", dst: "rbp"}, {op: "ret"}]
  )
end

def leave(status)
  [
    {op: "mov", dst: "rax", imm: 60},
    {op: "mov", dst: "rdi", imm: status},
    {op: "syscall"}
  ]
end

@doc """
entered: the code round the functions: each argument from the command line as sixteen hex digits, one call, and on stdout the answer and the cycles the call took, the same way. A trap leaves with 3.
"""
def entered(name, n)
  append(
    [{op: "mov", dst: "r11", src: "rsp"}],
    flat_map(
      range(n),
      fn(i)
        [
          {op: "load", dst: "rsi", base: "r11", disp: 16 + 8 * i},
          {op: "mov", dst: "r8", imm: 0},
          {op: "mov", dst: "r9", imm: 16},
          {op: "label", name: "read-#{i}"},
          {op: "load_byte", dst: "rax", base: "rsi"},
          {op: "sub", dst: "rax", imm: 48},
          {op: "cmp", dst: "rax", imm: 10},
          {op: "j", cond: "l", label: "ten-#{i}"},
          {op: "sub", dst: "rax", imm: 39},
          {op: "label", name: "ten-#{i}"},
          {op: "shl", dst: "r8", imm: 4},
          {op: "or", dst: "r8", src: "rax"},
          {op: "add", dst: "rsi", imm: 1},
          {op: "sub", dst: "r9", imm: 1},
          {op: "cmp", dst: "r9", imm: 0},
          {op: "j", cond: "ne", label: "read-#{i}"},
          {op: "push", src: "r8"}
        ]
      end
    ),
    ticks,
    [
      {op: "mov", dst: "r10", src: "rax"},
      {op: "call_label", label: name},
      {op: "mov", dst: "r8", src: "rax"}
    ],
    ticks,
    [{op: "sub", dst: "rax", src: "r10"}, {op: "mov", dst: "r10", src: "rax"}],
    shown("answer"),
    [{op: "mov", dst: "r8", src: "r10"}],
    shown("cycles"),
    leave(0),
    [{op: "label", name: "trap"}],
    leave(3)
  )
end

@doc """
ticks: the code that leaves the processor's cycle counter in rax.
"""
def ticks()
  [
    {op: "rdtsc"},
    {op: "shl", dst: "rdx", imm: 32},
    {op: "or", dst: "rax", src: "rdx"}
  ]
end

@doc """
shown: the code that writes the word in r8 on stdout as sixteen hex digits.
"""
def shown(name)
  [
    {op: "mov", dst: "r9", imm: 16},
    {op: "sub", dst: "rsp", imm: 16},
    {op: "mov", dst: "rsi", src: "rsp"},
    {op: "label", name: "digit-#{name}"},
    {op: "mov", dst: "rax", src: "r8"},
    {op: "shr", dst: "rax", imm: 60},
    {op: "cmp", dst: "rax", imm: 10},
    {op: "j", cond: "l", label: "decimal-#{name}"},
    {op: "add", dst: "rax", imm: 39},
    {op: "label", name: "decimal-#{name}"},
    {op: "add", dst: "rax", imm: 48},
    {op: "store_byte", src: "rax", base: "rsi"},
    {op: "add", dst: "rsi", imm: 1},
    {op: "shl", dst: "r8", imm: 4},
    {op: "sub", dst: "r9", imm: 1},
    {op: "cmp", dst: "r9", imm: 0},
    {op: "j", cond: "ne", label: "digit-#{name}"},
    {op: "mov", dst: "rax", imm: 1},
    {op: "mov", dst: "rdi", imm: 1},
    {op: "mov", dst: "rsi", src: "rsp"},
    {op: "mov", dst: "rdx", imm: 16},
    {op: "syscall"}
  ]
end

@doc """
forged: a program that answers one call of `name`, the first of `defs`, as the bytes of a static executable. A definition is its name, its parameters as pairs of a name and a kind, the kind it answers and its body.
"""
def forged(defs)
  c = {
    fns: reduce((m, d) -> assoc(m, d.name, d), {}, defs),
    homes: {},
    labels: cell(0)
  }
  d = first(defs)
  code = append(
    entered(d.name, length(d.params)),
    flat_map(defs, (x) -> routine(c, x))
  )
  {
    code: executable(assemble(code), false),
    params: map((p) -> p[1], d.params),
    ret: d.ret
  }
end

def as_word(kind, x)
  if kind == :float
    bits_of(x)
  elsif x == true
    1
  elsif x == false
    0
  else
    x
  end
end

@doc """
to_hex: a word as sixteen hex digits, the high one first.

    to_hex(-2) #=> "fffffffffffffffe"
"""
def to_hex(n)
  digits = chars("0123456789abcdef")
  join(
    map(
      (i) -> digits[bit_and(shift_right_logical(n, 60 - 4 * i), 15)],
      range(16)
    ),
    ""
  )
end

@doc """
of_hex: a word from sixteen hex digits.

    of_hex("fffffffffffffffe") #=> -2
"""
def of_hex(text)
  reduce(
    (n, ch) -> bit_or(shift_left(n, 4), index_in("0123456789abcdef", ch)),
    0,
    chars(text)
  )
end

def index_in(text, ch)
  find(range(length(chars(text))), (i) -> chars(text)[i] == ch)
end

@doc """
placed: a forged program written to a path, ready to be asked.
"""
def placed(path, program)
  write_bytes(path, program.code)
  exec_capture("chmod", "+x", path)
  {path:, params: program.params, ret: program.ret}
end

@doc """
answered: what a placed program gives for some arguments, and the cycles that took; nil when it trapped or could not run.
"""
def answered(at, xs)
  words = map((i) -> to_hex(as_word(at.params[i], xs[i])), range(length(xs)))
  r = exec_capture(at.path, *words)
  if status_of(r) == 0
    digits = chars(stdout_of(r))
    n = of_hex(join(take(16, digits), ""))
    [
      if at.ret == :float
        of_bits(n)
      elsif at.ret == :bool
        n == 1
      else
        n
      end,
      of_hex(join(drop(16, digits), ""))
    ]
  end
end

@doc """
runs_here?: whether this machine can run what `forged` makes.
"""
def runs_here?()
  r = exec_capture("uname", "-sm")
  status_of(r) == 0 and contains?(stdout_of(r), "Linux x86_64")
end

@doc """
PROGRAMS: one-parameter functions a forged program must answer as the slow way does: the body, the kind of `n`, the kind answered, the argument and the answer; no answer is a trap.
"""
PROGRAMS = [
  ["(+ n 1)", :int, :int, 41, [42]],
  ["(+ n 1)", :int, :int, 9_223_372_036_854_775_807, nil],
  ["(wrapping_mul (bit_xor n 255) 1099511628211)", :int, :int, 255, [0]],
  ["(rt-sub-u64 n 2)", :int, :int, 1, nil],
  ["(rt-sub-u64 n 2)", :int, :int, -1, [-3]],
  ["(rt-mul-u64 n 2)", :int, :int, -1, nil],
  ["(rt-div-u64 n 2)", :int, :int, -2, [9_223_372_036_854_775_807]],
  ["(rt-div-u64 n 8)", :int, :int, -1, [2_305_843_009_213_693_951]],
  ["(rt-rem-u64 n 8)", :int, :int, -1, [7]],
  ["(rt-rem-u64 n 7)", :int, :int, -1, [1]],
  ["(rt-rem-u64 7 n)", :int, :int, 0, nil],
  ["(rt-rem-in n 7)", :int, :int, -9, [-2]],
  ["(rt-add-in 0 255 n 1)", :int, :int, 255, nil],
  ["(rt-add-in -128 127 n 1)", :int, :int, 126, [127]],
  ["(rt-fit 8 true n)", :int, :int, 255, [-1]],
  ["(rt-shl 32 false n 4)", :int, :int, 4_294_967_295, [4_294_967_280]],
  ["(rt-shr 64 false n 60)", :int, :int, -1, [15]],
  ["(rt-shr 64 true -8 n)", :int, :int, 64, nil],
  ["(rt-below n 2)", :int, :bool, -1, [false]],
  ["(if (< n 0) (- n) n)", :int, :int, -5, [5]],
  ["(* n 0.5)", :float, :float, 3.0, [1.5]],
  ["(- n)", :float, :float, 1.5, [-1.5]],
  ["(< n 2.0)", :float, :bool, 1.0, [true]],
  ["(rt-float-word \"sqrt\" n (list))", :float, :float, 9.0, [3.0]],
  ["(rt-number-word \"u8\" \"to_f64\" n (list))", :int, :float, 7, [7.0]],
  [
    "(let ((s 0)) (let* ((i 0) (z (rt-stop-of i n false))) (while (< i z) (set! s (wrapping_add s i)) (set! i (+ i 1)))) s)",
    :int,
    :int,
    10,
    [45]
  ],
  [
    "(if (rt-below n 2) n (rt-add-u64 (f (rt-sub-u64 n 1)) (f (rt-sub-u64 n 2))))",
    :int,
    :int,
    15,
    [610]
  ],
  [
    "(let ((a 1) (b 2) (c 3) (d 4) (e 5) (g 6) (h 7)) (+ (* a (+ b c)) (- (* (+ d e) (+ g h)) n)))",
    :int,
    :int,
    2,
    [120]
  ]
]

def written(body, takes, gives)
  form = truths(read_forms(body)[0])
  forged([{name: "f", params: [["n", takes]], ret: gives, body: form}])
end

@doc """
truths: a form read from text, its `true` and `false` made values, as a guest's lowering writes them.
"""
def truths(f)
  if list?(f)
    map(truths, f)
  elsif symbol?(f) and member?(to_s(f), %w[true false])
    to_s(f) == "true"
  else
    f
  end
end

test "a forged program answers as the slow way does, and a trap is no answer", {
  kind: :integration,
  allow: %i[entropy filesystem process]
}
  path = path_join(temp_dir("tanzou"), "forged")
  if runs_here?
    map(
      fn(p)
        r = answered(placed(path, written(p[0], p[1], p[2])), [p[3]])
        assert [p[0], p[3], take(1, r or [])] == [p[0], p[3], p[4] or []]
      end,
      PROGRAMS
    )
  else
    map((p) -> assert length(written(p[0], p[1], p[2]).code) > 0, PROGRAMS)
  end
end

def why(body)
  written(body, :int, :int)
  :forged
rescue e
  e.kind
end

test "what is not on numbers is refused by name"
  assert why("(string_append n n)") == :unforged
  assert why("(if n 1 2)") == :unforged
  assert why("(+ n 1.0)") == :unforged
  assert why("(let ((a 1)) (let ((a 2)) a))") == :unforged
  assert why("(f n n)") == :unforged
  assert why("(< n 1)") == :unforged
end

test "a choice between a fast and a safe way is the one safe operation"
  form = read_forms("(if (>= a 0) (wrapping_add a b) (rt-add-u64 a b))")[0]
  assert to_s(exact(form)) == to_s(read_forms("(rt-add-u64 a b)")[0])
  other = read_forms("(if (>= a 0) (wrapping_add a c) (rt-add-u64 a b))")[0]
  assert exact(other) == other
  loud = read_forms("(if (g a) (wrapping_add a b) (rt-add-u64 a b))")[0]
  assert exact(loud) == loud
  named = nth(
    0,
    read_forms("(let ((n (g a))) (if (>= n 0) (wrapping_add n 1) (rt-add-u64 n 1)))")
  )
  assert exact(named) == named
end

test "words cross as hex digits"
  assert to_hex(255) == "00000000000000ff"
  assert of_hex("00000000000000ff") == 255
  assert as_word(:float, 1.0) == 4_607_182_418_800_017_408
  assert [as_word(:bool, true), as_word(:bool, false)] == [1, 0]
end
