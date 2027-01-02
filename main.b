# `blue main.b ARGS` runs yuketsu; `nix run .#yuketsu -- ARGS` runs it built.
use("yuketsu", [:main])

@doc """
status: The exit code of the command that ran.
"""
status = main(argv)

exit_with(
  if integer?(status)
    status
  else
    0
  end
)
