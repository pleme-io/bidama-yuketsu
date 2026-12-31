@moduledoc """
tsugiki (接ぎ木, a graft): what any language needs to run on blue, whatever its grammar.

Sixteen levels: `tsugiki/shiori` (a reader's place in the tokens), `tsugiki/dansa` (blocks by
indentation), `tsugiki/tomarigi` (a body that stops and goes on), `tsugiki/keta` (whole numbers of
any size), `tsugiki/sekijun` (a table in the order its keys came), `tsugiki/yobisaki` (the class a
name is found in), `tsugiki/nagare` (control flow and traps), `tsugiki/haba` (numbers of
a fixed width), `tsugiki/kura` (a store kept by content), `tsugiki/touketsu`
(freezing a program into a file), `tsugiki/yado` (the host's words), `tsugiki/mihari` (one
place that says which open numbers are ready), `tsugiki/atosaki` (where the calls stand),
`tsugiki/mochimono` (the variables a guest was given), `tsugiki/koutai` (threads that take turns) and `tsugiki/kurai` (how close a program runs to its own language, one position per
axis). The root defines nothing; a `use("tsugiki")` brings them all. A language brings its own
parser and its own lowering: `yuketsu` is the worked example.

    tsugiki::kura::kept(nil, "k", "t", () -> 1, (x) -> x) #=> 1
"""

test "the root reaches each of its levels by the path below it"
  assert tsugiki::kura::kept(nil, "k", "t", () -> 1, (x) -> x) == 1
  assert procedure?(tsugiki::yado::host_word)
  assert procedure?(tsugiki::mihari::changed)
  assert procedure?(tsugiki::touketsu::written)
  assert tsugiki::kurai::positions({}, "blue", {}).short == []
end
