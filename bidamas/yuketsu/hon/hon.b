@moduledoc """
hon: where each name of a Blood source tree is written, read from its lines without parsing them, so a program loads only the files it uses.

    entries("a.blood", "namespace std\npub fn std.text.len(s: str) -> u64") #=> [["f:std.text.len", "a.blood"]]
"""

use("moji", %i[after_first before_first lines trim])
use("retsu", %i[first rest])

MODIFIERS = %w[pub priv linear shareable extern]

KINDS = {
  "fn" => "f",
  "struct" => "t",
  "enum" => "t",
  "type" => "t",
  "const" => "c",
  "trait" => "r",
  "impl" => "i",
  "service" => "s",
  "layer" => "l"
}

@doc """
full: a declared name in full: one that already starts at its namespace's root stays as it is.

    [full("std.bits", "std.u8.bit"), full("a.b", "c")] #=> ["std.u8.bit", "a.b.c"]
"""
def full(ns, name)
  if ns == "" or starts_with?(name, "#{before_first(ns, ".")}.")
    name
  else
    "#{ns}.#{name}"
  end
end

def words_of(line)
  filter((w) -> w != "", split(line, " "))
end

def bare_words(ws)
  if length(ws) > 0 and member?(first(ws), MODIFIERS)
    bare_words(rest(ws))
  else
    ws
  end
end

def name_in(text)
  reduce(
    (t, stop) -> before_first(t, stop),
    text,
    ["(", "<", "{", ":", "=", ";", " "]
  )
end

def entries(path, text)
  ns = cell("")
  filter((e) -> e != nil, map((l) -> entry(path, ns, l), lines(text)))
end

def entry(path, ns, line)
  if starts_with?(line, "namespace ")
    cell_put(ns, trim(name_in(after_first(line, " "))))
    nil
  elsif line == "" or not member?(char_at(line, 0), %w[p f s e t c i l])
    nil
  else
    ws = bare_words(words_of(replace(line, "r#", "")))
    kind = if length(ws) > 1
      get(KINDS, name_in(ws[0]))
    end
    if kind == "i"
      target = trim(name_in(after_first(line, " for ")))
      ["i:#{full(cell_get(ns), target)}", path]
    elsif kind != nil
      ["#{kind}:#{full(cell_get(ns), name_in(ws[1]))}", path]
    end
  end
end

def char_at(s, _i)
  first(chars(s))
end

@doc """
index: every entry of a list of files, as text: one name and its file on each line.
"""
def index(paths)
  found = par_map((p) -> entries(p, read_file(p)), paths)
  join(
    map(
      (es) -> join(map((e) -> "#{e[0]}\t#{e[1]}", es), line_break),
      filter((es) -> length(es) > 0, found)
    ),
    line_break
  )
end

@doc """
shelf: an index read back: each name with the files that write it.

    get(shelf("f:a.b\tx\nf:a.b\ty"), "f:a.b") #=> ["x", "y"]
"""
def shelf(text)
  reduce(
    fn(m, l)
      k = before_first(l, "\t")
      assoc(m, k, append(value_or_none(get(m, k)), [after_first(l, "\t")]))
    end,
    {},
    filter((l) -> l != "", lines(text))
  )
end

def value_or_none(x)
  if x.nil?
    []
  else
    x
  end
end
