@moduledoc """
hon: where each name of a Blood source tree is written, read from its lines without parsing them, so a program loads only the files it uses.

    entries("a.blood", "namespace std\npub fn std.text.len(s: str) -> u64") #=> [["f:std.text.len", "a.blood"]]
"""

use("moji", %i[after_first before_first lines trim])
use("retsu", %i[first flat_map last rest])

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
  if length(ws) > 0 and
      (
        member?(first(ws), MODIFIERS) or
        starts_with?(first(ws), "@") or
        ends_with?(first(ws), ")") and length(ws) > 1
      )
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
  inside = cell(nil)
  flat_map(
    lines(text),
    fn(l)
      e = entry(path, ns, l)
      if e != nil and starts_with?(e[0], "i:")
        cell_put(inside, kin(trim(after_first(l, " for "))))
      elsif starts_with?(l, "}") or e != nil
        cell_put(inside, nil)
      end
      ms = members(path, cell_get(inside), l)
      if e.nil?
        ms
      else
        cons(e, ms)
      end
    end
  )
end

@doc """
kin: the last word of an implemented type's name, which its methods are filed under.

    [kin("std.text.Char {"), kin("Vec<T> {"), kin("[u8] {")] #=> ["Char", "Vec", "Vec"]
"""
def kin(target)
  if starts_with?(target, "[")
    "Vec"
  elsif starts_with?(target, "(")
    "()"
  else
    last(split(trim(name_in(target)), "."))
  end
end

def members(path, target, line)
  if target.nil? or not contains?(line, "fn ")
    []
  else
    map(
      (part) -> ["m:#{target}.#{trim(name_in(part))}", path],
      rest(split(" #{line}", " fn "))
    )
  end
end

def entry(path, ns, line)
  if starts_with?(line, "namespace ")
    cell_put(ns, trim(name_in(replace(after_first(line, " "), "r#", ""))))
    nil
  elsif line == "" or not member?(char_at(line, 0), %w[p f s e t c i l @])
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
  if starts_with?(text, "{")
    json_read(text)
  else
    shelf_of_lines(text)
  end
end

def shelf_of_lines(text)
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
