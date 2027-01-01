@moduledoc """
hon: where each name of a Blood source tree is written, read from its lines without parsing them, so a program loads only the files it uses.

    entries("a.blood", "namespace std\npub fn std.text.len(s: str) -> u64") #=> [["f:std.text.len", "a.blood"]]
"""

use("junjo", [:sort])

use("moji", %i[after_first before_first lines trim])
use("retsu", %i[first flat_map last rest])

use("tsugiki/kura", [:kept])
use("umu", %i[from_nil value_or])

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
  if length(ws) > 0 and starts_with?(first(ws), "@")
    bare_words(past_mark(ws, 0))
  elsif length(ws) > 0 and
      (
        member?(first(ws), MODIFIERS) or
        ends_with?(first(ws), ")") and length(ws) > 1
      )
    bare_words(rest(ws))
  else
    ws
  end
end

@doc """
past_mark: the words after the mark a line starts with, and after all it holds between its brackets.

    past_mark(["@derive(Eq,", "Show,", "Copy)", "pub"], 0) #=> ["pub"]
"""
def past_mark(ws, open)
  if length(ws) == 0
    ws
  else
    now = open + length(split(first(ws), "(")) - length(split(first(ws), ")"))
    if now > 0
      past_mark(rest(ws), now)
    else
      rest(ws)
    end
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

def folder(path)
  parts = split(path, "/")
  join(take(length(parts) - 1, parts), "/")
end

@doc """
home: the nearest folder at or above this one that holds a package's manifest; nil when none does.
"""
def home(dir)
  if dir == ""
    nil
  elsif path_exists("#{dir}/package.blood")
    dir
  else
    home(folder(dir))
  end
end

def quoted_after(text, mark)
  if contains?(text, mark)
    before_first(after_first(text, mark), "\"")
  end
end

@doc """
wants: the packages a manifest asks for, each with its path when it gives one.

    wants("deps: [Dep { name: \"csv\" }, Dep { name: \"b\", source: .Path { path: \"../b\" } }]") #=> [{name: "csv", path: nil}, {name: "b", path: "../b"}]
"""
def wants(text)
  map(
    fn(part)
      {
        name: quoted_after(part, "name: \""),
        path: quoted_after(part, "path: \"")
      }
    end,
    rest(split(text, "Dep {"))
  )
end

def sources(dir, text)
  filter((p) -> not ends_with?(p, "_tests.blood"), written(dir, text))
end

def written(dir, text)
  src = value_or(from_nil(quoted_after(text, "src: \"")), ".")
  root = if src == "."
    dir
  else
    "#{dir}/#{src}"
  end
  filter(
    fn(p)
      ends_with?(p, ".blood") and
        not ends_with?(p, "/package.blood") and
        home(folder(p)) == dir
    end,
    sort(walk_dir(root))
  )
end

def housed(want, dir, roots)
  if want.path.nil?
    first(
      filter(
        (d) -> path_exists("#{d}/package.blood"),
        map((r) -> "#{r}/#{replace(want.name, ".", "/")}", roots)
      )
    )
  else
    "#{dir}/#{want.path}"
  end
end

def heads(text)
  parts = split(replace(replace(text, "(", " "), line_break, " "), ".")
  words = map((part) -> last(split(part, " ")), parts)
  pairs = map(
    (i) -> "#{words[i]}.#{first(split(parts[i + 1], " "))}",
    range(length(words) - 1)
  )
  seen = reduce((m, w) -> assoc(m, w, true), {}, append(words, pairs))
  filter(
    fn(w)
      w == downcase(w) and
        not contains?(w, "/") and
        not member?("", split(w, "."))
    end,
    map(first, map_entries(seen))
  )
end

def named_in(texts, roots, dir)
  words = reduce(
    (m, w) -> assoc(m, w, true),
    {},
    flat_map(texts, (t) -> kept(dir, "heads1", t, () -> heads(t), (x) -> x))
  )
  names = filter(
    fn(w)
      any?(
        (r) -> path_exists("#{r}/#{replace(w, ".", "/")}/package.blood"),
        roots
      )
    end,
    map(first, map_entries(words))
  )
  map((w) -> {name: w, path: nil}, names)
end

@doc """
many?: whether a folder is a workspace of other packages, and no package itself.
"""
def many?(dir)
  path_exists("#{dir}/workspace.blood") and
    not contains?(read_file("#{dir}/workspace.blood"), "\".\"")
end

@doc """
packages: the folders of a package and of everything it asks for or names, each once, the nearest first. A workspace's own folder is not a package.
"""
def packages(dir, roots, seen, store)
  if dir.nil? or
      member?(dir, seen) or
      not path_exists("#{dir}/package.blood") or
      many?(dir)
    seen
  else
    text = read_file("#{dir}/package.blood")
    texts = map(read_file, sources(dir, text))
    reduce(
      (held, want) -> packages(housed(want, dir, roots), roots, held, store),
      append(seen, [dir]),
      append(wants(text), named_in(texts, roots, store))
    )
  end
end

@doc """
beside_tests: the other files of tests in the package of a file of tests, whose helpers it may call.
"""
def beside_tests(path, dir)
  if dir.nil? or not ends_with?(path, "_tests.blood")
    []
  else
    filter(
      (p) -> ends_with?(p, "_tests.blood") and p != path,
      written(dir, read_file("#{dir}/package.blood"))
    )
  end
end

@doc """
packed: a shelf with the files of a program's own package and of the packages it asks for before the rest.
"""
def packed(books, path, roots, store)
  own_home = home(folder(path))
  dirs = packages(own_home, roots, [], store)
  files = append(
    flat_map(dirs, (d) -> sources(d, read_file("#{d}/package.blood"))),
    beside_tests(path, own_home)
  )
  own = reduce(
    fn(m, p)
      text = read_file(p)
      names = kept(
        store,
        "names2",
        text,
        () -> map(first, entries("", text)),
        (x) -> x
      )
      reduce(
        (held, n) -> assoc(held, n, append(value_or_none(get(held, n)), [p])),
        m,
        names
      )
    end,
    {},
    files
  )
  reduce(
    (m, e) -> assoc(m, e[0], append(e[1], value_or_none(get(books, e[0])))),
    books,
    map_entries(own)
  )
end

def value_or_none(x)
  if x.nil?
    []
  else
    x
  end
end

test "a program sees its own package and the packages it asks for", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("hon")
  put = fn(path, text)
    mkdir_p(folder("#{dir}/#{path}"))
    write_file("#{dir}/#{path}", text)
  end
  put(
    "pkg/nut/shell/package.blood",
    "Package { name: \"nut.shell\", src: \".\" }"
  )
  put(
    "pkg/nut/shell/a.blood",
    join_lines(["namespace nut.shell", "pub fn crack() -> i64 { 1 }"])
  )
  put("app/package.blood", "Package { name: \"app\", deps: [] }")
  put(
    "app/main.blood",
    join_lines(["namespace app", "pub fn main() { nut.shell.crack() }"])
  )
  store = "#{dir}/store"
  seen = () -> packed({}, "#{dir}/app/main.blood", ["#{dir}/pkg"], store)
  books = seen()
  assert books["f:nut.shell.crack"] == ["#{dir}/pkg/nut/shell/a.blood"]
  assert books["f:app.main"] == ["#{dir}/app/main.blood"]
  assert seen() == books
  helper = "app/one_tests.blood"
  put(helper, join_lines(["namespace app", "priv fn held() -> i64 { 2 }"]))
  put("app/two_tests.blood", "namespace app")
  assert seen() == books
  beside = packed({}, "#{dir}/app/two_tests.blood", ["#{dir}/pkg"], store)
  assert beside["f:app.held"] == ["#{dir}/#{helper}"]
  rm_rf(dir)
end

test "a declaration is filed whatever mark stands before it on its line"
  text = join_lines(
    [
      "namespace std.tasks;",
      "@derive(std.Eq, std.Show, Copy) pub struct Cancelled {}",
      "@inline(always) @overflow(wrap) priv fn held(a: u64) -> u64 { a }",
      "@derive(Copy) pub enum Kind { A }"
    ]
  )
  assert map(first, entries("t", text)) ==
    %w[t:std.tasks.Cancelled f:std.tasks.held t:std.tasks.Kind]
end
