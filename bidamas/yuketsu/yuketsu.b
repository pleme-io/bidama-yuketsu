@moduledoc """
yuketsu: Blood programs run by blue. A Blood file is read, lowered to the tatara-lisp tree blue runs, and evaluated with blue's own words behind it.

    passed(ran("test \"one\" { assert(1 + 1 == 2) }")) #=> 1
"""

use("retsu", [:last])
use("yuketsu/kumu", [:items])
use("yuketsu/miyaku", [:words])
use("yuketsu/utsusu", [:whole])

@doc """
tree: the one form a Blood program lowers to: a function of the runtime words that answers its tests and its definitions.
"""
def tree(w)
  names = map(
    (kv) -> retsu::first(read_forms("rt-#{kv[0]}")),
    map_entries(words)
  )
  [retsu::first(read_forms("lambda")), names, w.form]
end

@doc """
loaded: a Blood program ready to run: what was lowered, with its live tests and definitions.
"""
def loaded(its)
  w = whole(its)
  f = eval(tree(w))
  live = f(*map(last, map_entries(words)))
  {whole: w, tests: live[0], defs: live[1]}
end

def outcome(name, f, params)
  f(*map((_) -> cell(1), params))
  {name:, state: :pass, why: ""}
rescue :blood_missing as e
  {name:, state: :missing, why: e.message}
rescue e
  {name:, state: :fail, why: "#{e.kind}: #{e.message}"}
end

@doc """
ran: each test of a Blood text with its outcome: `:pass`, `:fail`, or `:missing` when it reaches a form not lowered yet.
"""
def ran(text)
  ran_items(items(text))
end

def ran_items(its)
  p = loaded(its)
  map(
    (i) -> outcome(p.whole.tests[i].name, p.tests[i], p.whole.tests[i].params),
    range(length(p.tests))
  )
end

@doc """
passed: how many outcomes passed.

    passed([]) #=> 0
"""
def passed(outs)
  length(filter((o) -> o.state == :pass, outs))
end

def report(path)
  outs = ran(read_file(path))
  lost = filter((o) -> o.state != :pass, outs)
  "#{path}: #{passed(outs)} of #{length(outs)}#{join(map((o) -> "#{line_break}  #{o.state} #{o.name}: #{o.why}", lost), "")}"
rescue e
  "#{path}: not run: #{e.kind}: #{e.message}"
end

def main(paths)
  map((p) -> write_stdout("#{report(p)}#{line_break}"), paths)
end

test "a program runs with its own types, loops and failures"
  text = unlines(
    [
      "struct Point { x: i64, y: i64 }",
      "fn double(n: u64) -> u64 { n * 2 }",
      "test \"math\" { assert(double(4) == 8) }",
      "test \"loops\" { let mut t: u64 = 0",
      "  for i in 0..5 { t += i }",
      "  assert(t == 10) }",
      "test \"wrong\" { assert(1 == 2) }"
    ]
  )
  assert map((o) -> o.state, ran(text)) == %i[pass pass fail]
end
