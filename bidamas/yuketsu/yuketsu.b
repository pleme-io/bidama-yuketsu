@moduledoc """
__NAME__ greets the first argument it is given, or the world.

    greeting(["ryn"]) #=> "hello, ryn"
"""

use("retsu", [:first])

# The greeting for a program's arguments: the first one, or the world.
def greeting(args)
  who = first(args)
  if who.nil?
    "hello, world"
  else
    "hello, #{who}"
  end
end

# The program: what `main.b` runs.
def main(args)
  write_stdout(unlines([greeting(args)]))
end

test "with no arguments it greets the world"
  assert greeting([]) == "hello, world"
end

test "it greets the first argument and ignores the rest"
  assert greeting(%w[blue red]) == "hello, blue"
end

test "an empty name is still a name"
  assert greeting([""]) == "hello, "
end
