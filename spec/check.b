@moduledoc """
The spec held against the code, both ways: `blue run spec/check.b` says where they part, one sentence each, and ends with status 1 when they do. A law of this project alone is one more list appended in `found`.

    found #=> []
"""

use("genba", %i[checkout drift status tests_under])
use("junjo", [:sort])
use("retsu", [:flat_map])
use("shiyou", %i[owed promises])
use("tsukiawase", [:verdict])

@doc """
found: Every place the spec and the code part, as sentences.

    found #=> []
"""
def found()
  append(drift(promises, owed, tests_under(checkout)), tied(shared))
end

GUEST_WORDS = ["\"yuketsu/", "\"yuketsu\"", ":blood_", "\"hebi/", ":python_"]

@doc """
shared: Every file of the parts all guest languages use, as path and text.
"""
def shared()
  map(
    (f) -> [f, read_file(f)],
    filter(
      (f) -> ends_with?(f, ".b"),
      sort(walk_dir("#{checkout}/bidamas/tsugiki"))
    )
  )
end

@doc """
tied: The shared files that load a guest or raise a fault under its name, as sentences: a part every language uses knows none of them.

    tied([["a.b", "raise(:blood_syntax)"]]) #=> ["a.b is shared, and it holds `:blood_`"]
"""
def tied(files)
  flat_map(
    files,
    fn(f)
      map(
        (w) -> "#{f[0]} is shared, and it holds `#{w}`",
        filter((w) -> text_index(f[1], w, 0) >= 0, GUEST_WORDS)
      )
    end
  )
end

test "the shared parts are read, and none of them knows a guest"
  assert length(shared) >= 18
  assert tied(shared) == []
  assert length(tied([["a.b", "use(\"yuketsu/yomu\")"]])) == 1
end

test "the spec and the code agree"
  assert found == []
end

def main()
  parted = found
  write_stdout(unlines(verdict(parted, owed)))
  exit_with(status(parted))
end
