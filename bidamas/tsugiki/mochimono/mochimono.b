@moduledoc """
mochimono (持ち物, belongings): the variables a guest program was given, with what the guest itself has changed. The variables of this program stay as they are.

    variable_put("", "x") #=> false
"""

use("moji", [:after_first])
use("retsu", [:first])

@doc """
VARS: the guest's variables as `NAME=value`, or nil until somebody asks for all of them.
"""
VARS = cell(nil)

@doc """
variables: every variable the guest's program was given, as `NAME=value`, in the machine's order, with what the guest itself has changed.
"""
def variables()
  if cell_get(VARS).nil?
    cell_put(VARS, given_variables)
  end
  cell_get(VARS)
end

def given_variables()
  filter(
    (v) -> contains?(v, "="),
    split(exec_capture("env", "-0").stdout, "\u{0}")
  ) rescue
    []
end

@doc """
variable_pairs: every variable as its name and its value.
"""
def variable_pairs()
  map((v) -> [first(split(v, "=")), after_first(v, "=")], variables)
end

@doc """
variable_put: a variable the guest sets for itself and for the programs it starts, or takes away with nil. False when no variable can have the name.

    variable_put("A=B", "x") #=> false
"""
def variable_put(name, value)
  if name == "" or contains?(name, "=")
    false
  else
    others = filter((v) -> not starts_with?(v, "#{name}="), variables)
    cell_put(
      VARS,
      if value.nil?
        others
      else
        append(others, ["#{name}=#{value}"])
      end
    )
    true
  end
end

@doc """
setting: one variable: whether it is set, and its value.

    setting("MOCHIMONO_NONE") #=> [false, ""]
"""
def setting(name)
  if cell_get(VARS).nil?
    v = getenv(name)
    [v != nil, to_s(v)]
  else
    v = find(cell_get(VARS), (v) -> starts_with?(v, "#{name}="))
    [
      v != nil,
      if v.nil?
        ""
      else
        after_first(v, "=")
      end
    ]
  end
end

test "a variable the guest sets is seen by the guest, and this program's own stay", {
  kind: :integration,
  allow: %i[environment process]
}
  cell_put(VARS, nil)
  assert setting("YADO_NONE") == [false, ""]
  assert not empty?(variables)
  assert variable_put("YADO_NONE", "a=b")
  assert setting("YADO_NONE") == [true, "a=b"]
  assert getenv("YADO_NONE").nil?
  assert member?("YADO_NONE=a=b", variables)
  assert member?(%w[YADO_NONE a=b], variable_pairs)
  assert variable_put("YADO_NONE", nil)
  assert setting("YADO_NONE") == [false, ""]
  assert not variable_put("A=B", "x")
  cell_put(VARS, nil)
end
