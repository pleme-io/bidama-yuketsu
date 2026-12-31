@moduledoc """
kumiki (組木, joined pieces of wood): the pieces a lowered program is joined from, and the door that makes a form a value blue calls. A form names the words of its runtime as `rt-…`; nothing else of blue is in reach unless the form spells it.

    alive(call_rt("add", [1, 2]), (_n) -> (a, b) -> a + b) #=> 3
"""

use("moji", [:after_first])
use("retsu", [:first])

SPOKEN = cell({})

@doc """
sym: the symbol a name spells. Reading one is kept, since a program spells few names many times.
"""
def sym(name)
  known = get(cell_get(SPOKEN), name)
  if known.nil?
    s = first(read_forms(name))
    cell_put(SPOKEN, assoc(cell_get(SPOKEN), name, s))
    s
  else
    known
  end
end

def call_rt(name, args)
  cons(sym("rt-#{name}"), args)
end

def fun_of(params, body)
  [sym("lambda"), params, body]
end

def thunk(body)
  fun_of([], body)
end

def let_in(s, value, body)
  [sym("let"), [[s, value]], body]
end

def begin_of(forms)
  if length(forms) == 1
    first(forms)
  else
    cons(sym("begin"), forms)
  end
end

def if_of(c, yes, no)
  [sym("if"), c, yes, no]
end

def list_of(forms)
  cons(sym("list"), forms)
end

@doc """
symbols: the names in a form that start with one of `marks`, each once.

    symbols(call_rt("add", [sym("x"), sym("g_y")]), ["rt-", "g_"]) #=> ["g_y", "rt-add"]
"""
def symbols(form, marks)
  map(first, map_entries(noted({}, form, marks)))
end

def noted(acc, form, marks)
  if symbol?(form)
    n = to_s(form)
    if any?((m) -> starts_with?(n, m), marks)
      assoc(acc, n, true)
    else
      acc
    end
  elsif list?(form)
    reduce((a, x) -> noted(a, x, marks), acc, form)
  else
    acc
  end
end

@doc """
bound: a form as a value, with each name of `names` standing for what `value_of` answers.
"""
def bound(form, names, value_of)
  f = eval(fun_of(map(sym, names), form))
  f(*map(value_of, names))
end

@doc """
alive: a form as a value, with every word of its runtime answered by `word`, asked by its name without `rt-`.
"""
def alive(form, word)
  bound(form, symbols(form, ["rt-"]), (n) -> word(after_first(n, "rt-")))
end

test "a form reaches the words it names, each worked out once"
  asked = cell(0)
  word = fn(_n)
    cell_put(asked, cell_get(asked) + 1)
    (x) -> x * 2
  end
  x = sym("x")
  double = alive(
    fun_of([x], let_in(x, call_rt("two", [x]), call_rt("two", [x]))),
    word
  )
  assert double(3) == 12
  assert cell_get(asked) == 1
end

test "one form stands as itself, and many run in order"
  assert begin_of([sym("a")]) == sym("a")
  assert length(begin_of([1, 2])) == 3
  assert alive(if_of(true, list_of([1, 2]), nil), (_n) -> nil) == [1, 2]
  assert alive(thunk(7), (_n) -> nil)() == 7
end

test "symbols"
  assert symbols(call_rt("add", [sym("x"), sym("g_y")]), %w[rt- g_]) ==
    %w[g_y rt-add]
end
