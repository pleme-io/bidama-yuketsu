@moduledoc """
tsugiki (接ぎ木, a graft): what any language needs to run on blue, whatever its grammar.

Five levels: `tsugiki/nagare` (control flow and traps), `tsugiki/haba` (numbers of
a fixed width), `tsugiki/kura` (a store kept by content), `tsugiki/touketsu`
(freezing a program into a file) and `tsugiki/yado` (the host's words). The root
defines nothing; a `use("tsugiki")` brings all five. A language brings its own
parser and its own lowering: `yuketsu` is the worked example.

    tsugiki::kura::kept(nil, "k", "t", () -> 1, (x) -> x) #=> 1
"""

test "the root reaches each of its levels by the path below it"
  assert tsugiki::kura::kept(nil, "k", "t", () -> 1, (x) -> x) == 1
  assert procedure?(tsugiki::yado::host_word)
  assert procedure?(tsugiki::touketsu::written)
end
