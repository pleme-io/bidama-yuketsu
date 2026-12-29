@moduledoc """
yuketsu: Blood programs run by blue. A Blood file is read, lowered to the tatara-lisp tree blue runs, and evaluated with blue's own words behind it.

    passed(ran("test \"one\" { assert(1 + 1 == 2) }", {})) #=> 1
"""

use("moji", [:trim])
use("retsu", %i[first flat_map last rest])
use("yuketsu/hon", %i[index shelf value_or_none])
use("yuketsu/kumu", [:items])
use("yuketsu/miyaku", [:words])
use("yuketsu/utsusu", [:whole])

@doc """
tree: the one form a Blood program lowers to: a function of the runtime words that answers its tests and its definitions.
"""
def tree(w)
  names = map((kv) -> first(read_forms("rt-#{kv[0]}")), map_entries(words))
  [first(read_forms("lambda")), names, w.form]
end

@doc """
finder: brings in the items of the files that write a name, each file once, by a shelf of names.
"""
def finder(books)
  seen = cell({})
  fn(key)
    paths = filter(
      (p) -> get(cell_get(seen), p).nil?,
      value_or_none(get(books, key))
    )
    flat_map(
      take(1, paths),
      fn(p)
        cell_put(seen, assoc(cell_get(seen), p, true))
        items(read_file(p)) rescue []
      end
    )
  end
end

@doc """
loaded: a Blood program ready to run: what was lowered, with its live tests and its entry.
"""
def loaded(its, books, entry)
  w = whole(its, finder(books), entry)
  f = eval(tree(w))
  live = f(*map(last, map_entries(words)))
  {whole: w, tests: live[0], entry: live[1]}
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
def ran(text, books)
  p = loaded(items(text), books, nil)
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

def report(path, books)
  outs = ran(read_file(path), books)
  lost = filter((o) -> o.state != :pass, outs)
  "#{path}: #{passed(outs)} of #{length(outs)}#{join(map((o) -> "#{line_break}  #{o.state} #{o.name}: #{o.why}", lost), "")}"
rescue e
  "#{path}: not run: #{e.kind}: #{e.message}"
end

@doc """
tally: each test of each file as one line: file, test, outcome and why.
"""
def tally(path, books)
  join(
    map(
      (o) -> join([path, plain(o.name), to_s(o.state), plain(o.why)], "\t"),
      ran(read_file(path), books)
    ),
    line_break
  )
rescue e
  join([path, "", "unread", plain("#{e.kind}: #{e.message}")], "\t")
end

def plain(text)
  replace(replace(text, "\t", " "), line_break, " ")
end

def main(args)
  if first(args) == "index"
    write_stdout(index(split(trim(read_file(args[1])), line_break)))
  elsif first(args) == "tally"
    books = shelf(read_file(args[1]))
    write_stdout(
      unlines(
        par_map(
          (p) -> tally(p, books),
          split(trim(read_file(args[2])), line_break)
        )
      )
    )
  else
    books = shelf(read_file(first(args)))
    map((p) -> write_stdout("#{report(p, books)}#{line_break}"), rest(args))
  end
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
  assert map((o) -> o.state, ran(text, {})) == %i[pass pass fail]
end
