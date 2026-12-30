@moduledoc """
touketsu (凍結), freezing: a lowered Blood program as one text of forms, which a blue macro expands. A frozen program starts at once, and every engine of blue can compile it.
"""

use("retsu", %i[first rest])

@doc """
written: a form as the text that reads back as it.

    written([1, nil, true]) #=> "(1 () #t)"
"""
def written(form)
  if list?(form)
    "(#{join(map(written, form), " ")})"
  elsif string?(form)
    json_write(form)
  elsif form.nil?
    "()"
  elsif form == true
    "#t"
  elsif form == false
    "#f"
  elsif map?(form)
    raise(:unabsorbed, "a value inside a form")
  elsif symbol?(form) or keyword?(form) or number?(form)
    to_s(form)
  else
    raise(:unabsorbed, "a value inside a form")
  end
end

@doc """
defined: one definition of a frozen program.
"""
def defined(name, form)
  "(define #{name} #{form})"
end

@doc """
reached: every definition the roots reach, each once, with its text. `made` answers a definition by its name; one that cannot be made stands as a raise, so it costs only the test that calls it.
"""
def reached(roots, named, made)
  grown({}, roots, named, made)
end

def grown(done, todo, named, made)
  if todo == []
    done
  else
    n = first(todo)
    if get(done, n) != nil
      grown(done, rest(todo), named, made)
    else
      d = tried(made, n)
      grown(
        assoc(done, n, written(d)),
        append(filter((x) -> get(done, x).nil?, named(d)), rest(todo)),
        named,
        made
      )
    end
  end
end

def tried(made, n)
  d = made(n)
  written(d)
  d
rescue e
  [
    word_named("lambda"),
    [word_named("&rest"), word_named("_xs")],
    [word_named("thaw-lost"), to_s(e.kind), e.message]
  ]
end

def word_named(name)
  first(read_forms(name))
end
