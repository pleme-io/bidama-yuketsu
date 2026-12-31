@moduledoc """
kura: what a pure word makes of a text, kept in a directory under the hash of the text, so a source file is parsed once and read back after that. A value that would not come back equal is not kept.

    alive({"k" => :k, "id" => :id}, {"k" => "id"}) == {k: :id} #=> true
"""

@doc """
alive: a tree read back from text, its field names and kinds keywords again. `names` holds each keyword a tree may use by its text.

    alive({}, []) #=> []
"""
def alive(names, x)
  if list?(x)
    map((y) -> alive(names, y), x)
  elsif map?(x)
    reduce((m, kv) -> revived(names, m, kv), {}, map_entries(x))
  else
    x
  end
end

def revived(names, m, kv)
  key = to_s(kv[0])
  assoc(
    m,
    get(names, key),
    if key == "k"
      get(names, kv[1])
    else
      alive(names, kv[1])
    end
  )
end

@doc """
kept: what a pure word makes of a text, from the directory when it is there under the hash of the text and of `kind`, and put there when it is not. A value that would not come back equal is not kept, and with no directory it is only worked out.
"""
def kept(dir, kind, text, make, read)
  kept_in_part(dir, kind, text, make, read, read)
end

@doc """
kept_in_part: `kept` for a tree that is read back in part. `whole` reads all of it, and is what a value must come back equal through; `read` is what a later run gets, which may leave a branch as it was stored.
"""
def kept_in_part(dir, kind, text, make, whole, read)
  if dir.nil?
    make()
  else
    held = "#{dir}/#{blake3_hex("#{kind}#{text}")}.json"
    if path_exists(held)
      read(json_read(read_file(held)))
    else
      made = make()
      said = json_write(made)
      if whole(json_read(said)) == made
        mkdir_p(dir)
        own = "#{held}.#{join(map(to_s, random_bytes(8)), "")}"
        write_file(own, said)
        rename_file(own, held)
      end
      made
    end
  end
end

test "no items is a tree too"
  assert alive({}, []) == []
end

test "a word is worked out once for each text", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("kura")
  asked = cell(0)
  make = fn()
    cell_put(asked, cell_get(asked) + 1)
    ["x"]
  end
  same = (x) -> x
  assert kept(dir, "k", "text", make, same) == ["x"]
  assert kept(dir, "k", "text", make, same) == ["x"]
  assert cell_get(asked) == 1
  assert kept(nil, "k", "text", make, same) == ["x"]
  assert cell_get(asked) == 2
  rm_rf(dir)
end

test "a part left as it was stored is held to the whole that was made", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("kura-part")
  asked = cell(0)
  make = fn()
    cell_put(asked, cell_get(asked) + 1)
    [{k: :id}]
  end
  whole = (x) -> alive({"k" => :k, "id" => :id}, x)
  part = (x) -> [:later, x]
  assert kept_in_part(dir, "k", "a", make, whole, part) == [{k: :id}]
  assert kept_in_part(dir, "k", "a", make, whole, part) ==
    [:later, [{"k" => "id"}]]
  assert cell_get(asked) == 1
  kept_in_part(dir, "k", "b", make, part, part)
  kept_in_part(dir, "k", "b", make, part, part)
  assert cell_get(asked) == 3
  rm_rf(dir)
end
