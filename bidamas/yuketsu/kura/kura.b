@moduledoc """
kura: parsed Blood files kept in a directory, each under the hash of its text, so a file is parsed once and read back after that. A tree that would not come back equal is not kept.

    alive(json_read(json_write([{k: :id, n: "x"}]))) == [{k: :id, n: "x"}] #=> true
"""

use("yuketsu/kumu", [:items])

FORM = "10"

NAMES = reduce(
  (m, n) -> assoc(m, to_s(n), n),
  {},
  %i[
    a
    again
    all
    always
    args
    arms
    ask
    assert
    at
    attrs
    b
    bin
    block
    body
    bool
    break
    bundle
    byte
    bytes
    c
    call
    cast
    char
    checks
    closed
    closure
    comprehension
    const
    continue
    count
    d
    default
    defer
    doc
    e
    edits
    enum
    f
    fail
    fails
    field
    fields
    fill
    fn
    for
    fork
    gives
    guard
    holds
    hole
    i
    id
    if
    impl
    index
    intrinsic
    is
    items
    k
    kind
    l
    label
    layer
    layers
    let
    list
    loop
    make
    manifest
    match
    max
    members
    mode
    mut
    n
    name
    no
    ns
    num
    o
    of
    ok
    op
    other
    params
    paren
    parts
    pattern
    positional
    private
    provide
    quote
    r
    race
    range
    rest
    result
    ret
    return
    s
    scope
    service
    services
    set
    size
    slice
    source
    spread
    state
    states
    str
    struct
    target
    targs
    test
    timeout
    tparams
    trait
    trap
    try
    tuple
    type
    types
    un
    unabsorbed
    unit
    v
    value
    variant
    variants
    what
    while
    why
    x
    xs
    yes
  ]
)

@doc """
alive: a tree read back from text, its field names and kinds keywords again.

    alive([]) #=> []
"""
def alive(x)
  if list?(x)
    map(alive, x)
  elsif map?(x)
    reduce(revived, {}, map_entries(x))
  else
    x
  end
end

def revived(m, kv)
  key = to_s(kv[0])
  assoc(
    m,
    get(NAMES, key),
    if key == "k"
      get(NAMES, kv[1])
    else
      alive(kv[1])
    end
  )
end

@doc """
kept: what a pure word makes of a text, from the directory when it is there under the hash of the text and of `kind`, and put there when it is not. A value that would not come back equal is not kept, and with no directory it is only worked out.
"""
def kept(dir, kind, text, make, read)
  if dir.nil?
    make()
  else
    held = "#{dir}/#{blake3_hex("#{kind}#{text}")}.json"
    if path_exists(held)
      read(json_read(read_file(held)))
    else
      made = make()
      said = json_write(made)
      if read(json_read(said)) == made
        mkdir_p(dir)
        own = "#{held}.#{join(map(to_s, random_bytes(8)), "")}"
        write_file(own, said)
        rename_file(own, held)
      end
      made
    end
  end
end

@doc """
stored: the items of a Blood file, parsed once for each text.
"""
def stored(dir, path)
  text = read_file(path)
  kept(dir, FORM, text, () -> items(text), alive)
end

test "a tree comes back as it was"
  text = unlines(
    [
      "/// Says hello.",
      "@derive(Show) pub struct P { x: i64 = -1, y: [u8; 4] }",
      "fn f<T>(mut a: T, b: |u64| -> str) -> u64 fails E { let c = \"n ${a}\" ; b(1)?; match a { 1 | 2 => { return 3 }, _ if c => 'x' } }"
    ]
  )
  its = items(text)
  assert alive(json_read(json_write(its))) == its
end

test "no items is a tree too"
  assert alive([]) == []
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
