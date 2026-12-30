@moduledoc """
kaji (鍛冶, the smith): which Blood functions run as machine code when `at.numbers` is `native`, and when that pays. A function qualifies when it loops or calls itself and every value in it is a number or a truth; `tsugiki/tanzou` forges it. Any other function, and any call that traps, runs where it always ran.

    kind_of({n: "u64", a: []}) #=> :int
"""

use("retsu", %i[first flat_map rest])
use("tsugiki/tanzou", %i[answered forged placed])
use("yuketsu/kumu", [:items])

use("yuketsu/utsusu", %i[definition program self_bound settle tables wanted])

WHOLE = %w[i8 i16 i32 i64 u8 u16 u32 u64]

@doc """
kind_of: how a Blood type travels in a machine word, or nil when it does not.
"""
def kind_of(t)
  if t.nil?
    nil
  elsif member?(t.n, WHOLE)
    :int
  elsif t.n == "f64"
    :float
  elsif t.n == "bool"
    :bool
  end
end

def called_in(form)
  if list?(form)
    flat_map(form, called_in)
  elsif symbol?(form) and starts_with?(to_s(form), "g_")
    [to_s(form)]
  else
    []
  end
end

def loops?(form)
  if list?(form)
    any?(loops?, form)
  else
    symbol?(form) and to_s(form) == "while"
  end
end

@doc """
piece: a lowered function as `tanzou` reads one, or nil when a value of it is not a machine word.
"""
def piece(c, n, form)
  w = get(cell_get(c.asked), n)
  d = get(tables(c, :fns), w.full)
  if d != nil and
      list?(form) and
      length(form) == 3 and
      length(form[1]) == length(d.params)
    vars = self_bound(d, assoc(w.vars or {}, "#open", d.tparams), c)
    kinds = map((p) -> kind_of(settle(c, d.ns, p.type, vars)), d.params)
    ret = kind_of(settle(c, d.ns, d.ret, vars))
    if ret != nil and not any?((k) -> k.nil?, kinds)
      {
        name: n,
        params: map((i) -> [to_s(form[1][i]), kinds[i]], range(length(kinds))),
        ret:,
        body: form[2]
      }
    end
  end
end

@doc """
pieces: a function and every function it reaches, or nil when one of them does not qualify.
"""
def pieces(c, todo, forms, done)
  if length(todo) == 0
    done
  elsif any?((d) -> d.name == first(todo), done)
    pieces(c, rest(todo), forms, done)
  else
    n = first(todo)
    form = get(forms, n) or definition(c, get(cell_get(c.asked), n)).form
    own = piece(c, n, form)
    if own != nil
      pieces(
        c,
        append(rest(todo), called_in(own.body)),
        forms,
        append(done, [own])
      )
    end
  end
end

@doc """
smithed: a function's placed program, or nil when it stays on the VM.
"""
def smithed(p, n, form)
  if loops?(form) or member?(n, called_in(form))
    defs = pieces(p.c, [n], {n => form}, [])
    if defs != nil
      placed(path_join(temp_dir("yuketsu"), "forged"), forged(defs))
    end
  end
rescue :unforged as e
  if p.traced
    write_stderr(unlines(["#{n} stays on the VM: #{e.message}"]))
  end
  nil
end

@doc """
racing: a function that runs where it is quicker. It starts native; a call of fewer than `cycles` cycles moves it to the VM, and a call there of more than `slow_ns` nanoseconds brings it back for good.
"""
def racing(cycles, slow_ns, native, slow)
  at = cell(:native)
  fn(*xs)
    if cell_get(at) == :vm
      began = now_ns
      r = slow(*xs)
      if elapsed_since(began) > slow_ns
        cell_put(at, :proven)
      end
      r
    else
      r = native(xs)
      if r.nil?
        slow(*xs)
      else
        if cell_get(at) == :native and r[1] < cycles
          cell_put(at, :vm)
        end
        first(r)
      end
    end
  end
end

@doc """
quickened: a function as `at.numbers` asks for it.
"""
def quickened(p, n, form, slow)
  if p.config[:at].nil? or p.config.at.numbers != "native"
    slow
  else
    own = smithed(p, n, form)
    if own.nil?
      slow
    else
      racing(
        p.config.native.small_cycles,
        p.config.native.start_ms * 1_000_000,
        (xs) -> answered(own, xs),
        slow
      )
    end
  end
end

test "only a number or a truth travels in a word"
  assert map((n) -> kind_of({n:, a: []}), %w[u8 f64 bool str f32]) ==
    [:int, :float, :bool, nil, nil]
  assert kind_of(nil).nil?
end

test "a function moves to the VM when its call is small, and back when it is not"
  told = cell([])
  say = (x) -> cell_put(told, append(cell_get(told), [x]))
  native = fn(xs)
    say(:native)
    [xs[0], 5]
  end
  slow = fn(x)
    say(:vm)
    x
  end
  f = racing(6, 1_000_000_000_000, native, slow)
  assert [f(1), f(2), f(3)] == [1, 2, 3]
  assert cell_get(told) == %i[native vm vm]
  cell_put(told, [])
  g = racing(5, 0, native, slow)
  assert [g(1), g(2)] == [1, 2]
  assert cell_get(told) == %i[native native]
end

test "a trap in the native program is answered by the slow way"
  f = racing(0, 0, (_xs) -> nil, (x) -> x + 1)
  assert f(1) == 2
end

SAMPLE = [
  "namespace s",
  "fn total(n: u32) -> u32 {",
  "    let t: u32 = 0u32",
  "    for i in 0u32..n { t = t + step(i) }",
  "    t",
  "}",
  "fn step(i: u32) -> u32 { i % 3u32 }",
  "fn once(n: u32) -> u32 { n + 1u32 }",
  "fn said(n: u32) -> str { let t: str = \"b\"; for i in 0u32..n { t = t + \"a\" }; t }"
]

test "a Blood loop on numbers is forged with what it calls, and the rest is not", {
  kind: :integration,
  allow: %i[entropy filesystem process]
}
  c = program(items(join(SAMPLE, line_break)), (_key) -> [], false)
  p = {
    c:,
    traced: false,
    config: {at: {numbers: "native"}, native: {small_cycles: 0, start_ms: 0}}
  }
  made = fn(name)
    n = to_s(wanted(c, name))
    [n, definition(c, get(cell_get(c.asked), n)).form]
  end
  own = made("s.total")
  assert smithed(p, own[0], own[1]).params == [:int]
  other = made("s.once")
  assert smithed(p, other[0], other[1]).nil?
  text = made("s.said")
  assert smithed(p, text[0], text[1]).nil?
  if tsugiki::tanzou::runs_here?
    assert quickened(p, own[0], own[1], (_n) -> :slow)(10) == 9
  end
  assert quickened(p, other[0], other[1], (_n) -> :slow)(10) == :slow
end
