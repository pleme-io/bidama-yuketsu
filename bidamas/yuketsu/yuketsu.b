@moduledoc """
yuketsu: Blood programs run by blue. A Blood file is read, lowered to the tatara-lisp tree blue runs, and evaluated with blue's own words behind it.

    passed(ran("test \"one\" { assert(1 + 1 == 2) }", {})) #=> 1
"""

use("moji", %i[after_first trim])
use("retsu", %i[first flat_map rest])
use("yuketsu/hon", %i[index shelf value_or_none])
use("yuketsu/kumu", [:items])
use("yuketsu/miyaku", [:words])
use("yuketsu/taba", %i[flipped lanes vector_word])
use("yuketsu/utsusu", %i[definition program test_form tests])

@doc """
symbols: the names a form reads, each once.
"""
def symbols(form)
  map(first, map_entries(noted({}, form)))
end

def noted(acc, form)
  if symbol?(form)
    n = to_s(form)
    if starts_with?(n, "rt-") or starts_with?(n, "g_")
      assoc(acc, n, true)
    else
      acc
    end
  elsif list?(form)
    reduce(noted, acc, form)
  else
    acc
  end
end

@doc """
live: a form of a program as a value blue calls, given the runtime and the definitions it names.
"""
def live(p, form)
  names = symbols(form)
  f = eval(
    [first(read_forms("lambda")), map((n) -> first(read_forms(n)), names), form]
  )
  f(
    *map(
      fn(n)
        if starts_with?(n, "rt-")
          word_of(p, after_first(n, "rt-"))
        else
          known(p, n)
        end
      end,
      names
    )
  )
end

ALL = assoc(
  assoc(assoc(words, "lanes", lanes), "flipped", flipped),
  "vector-word",
  vector_word
)

def word_of(p, n)
  f = get(ALL, n)
  if p.traced
    (*xs) -> named_break(n, () -> f(*xs))
  else
    f
  end
end

@doc """
known: a definition by its symbol. It is lowered at its first call, so a program pays only for what it runs, and a constant is worked out once.
"""
def known(p, n)
  kept = get(cell_get(p.made), n)
  if kept != nil
    kept
  else
    held = cell(nil)
    f = if p.traced
      (*xs) -> named_break(n, () -> apply(ready(p, n, held), xs))
    else
      (*xs) -> apply(ready(p, n, held), xs)
    end
    cell_put(p.made, assoc(cell_get(p.made), n, f))
    f
  end
end

@doc """
named_break: a call whose fault, when it is blue's own and not Blood's, says which Blood functions it came through.
"""
def named_break(n, body)
  body()
rescue e
  if starts_with?(to_s(e.kind), "blood_")
    raise(e)
  else
    raise(e.kind, "#{e.message} < #{n}")
  end
end

def ready(p, n, held)
  if cell_get(held).nil?
    d = definition(p.c, get(cell_get(p.c.asked), n))
    f = live(p, d.form)
    cell_put(
      held,
      if d.fixed
        kept(f)
      else
        f
      end
    )
  end
  cell_get(held)
end

def kept(f)
  value = cell(nil)
  fn()
    if cell_get(value).nil?
      cell_put(value, [f()])
    end
    first(cell_get(value))
  end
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
loaded: a Blood program ready to run: nothing of it is lowered yet.
"""
def loaded(its, books)
  {
    c: program(its, finder(books)),
    made: cell({}),
    tests: tests(its),
    traced: getenv("YUKETSU_TRACE") == "on"
  }
end

def outcome(p, t)
  if t.left != nil
    {name: t.name, state: :skip, why: t.left}
  else
    f = live(p, test_form(p.c, t.d))
    map(
      fn(seed)
        f(
          *if t.seeded
            [seed]
          else
            []
          end
        )
      end,
      if t.seeded
        range(8)
      else
        [0]
      end
    )
    {name: t.name, state: :pass, why: ""}
  end
rescue :blood_missing as e
  {name: t.name, state: :missing, why: e.message}
rescue e
  {name: t.name, state: :fail, why: "#{e.kind}: #{e.message}"}
end

@doc """
ran: each test of a Blood text with its outcome: `:pass`, `:fail`, `:skip` when Blood leaves it out here, or `:missing` when it reaches a form not lowered yet. A seeded test runs on seeds 0 to 7, as Blood runs it.
"""
def ran(text, books)
  p = loaded(items(text), books)
  map((t) -> outcome(p, t), p.tests)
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
