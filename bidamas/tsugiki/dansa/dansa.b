@moduledoc """
dansa (段差, a step between two floors): blocks written by indentation. A guest's own lexer gives each line its column and its tokens; here the steps between lines become tokens, so a grammar reads a block between `:indent` and `:dedent` as it would between braces.

    map((t) -> t.t, stepped([{col: 0, toks: []}, {col: 2, toks: []}], :guest_syntax)) #=> [:newline, :indent, :newline, :dedent, :eof]
"""

use("kyohi", [:raised])
use("retsu", [:flat_map])

@doc """
column_of: the column where a line starts. A tab goes on to the next multiple of `tab`, and a form feed starts the line again.

    column_of([" ", "\t", " "], 8) #=> 9
"""
def column_of(blanks, tab)
  reduce(
    fn(col, c)
      if c == "\t"
        col + tab - col % tab
      elsif c == " "
        col + 1
      else
        0
      end
    end,
    0,
    blanks
  )
end

@doc """
stepped: the tokens of every line in one list, each line closed by `:newline`, with a token for each step in or out. A step out to a column no open block has is raised as `fault`. The list ends with `:eof`.
"""
def stepped(lines, fault)
  done = reduce(
    fn(acc, line)
      moved = moved_to(acc[0], line, fault)
      [
        moved[0],
        cons([mark(:newline, line)], cons(line.toks, cons(moved[1], acc[1])))
      ]
    end,
    [[0], []],
    lines
  )
  open = length(done[0]) - 1
  foot = {n: 0}
  tail = append(
    map((_i) -> mark(:dedent, foot), range(open)),
    [mark(:eof, foot)]
  )
  flat_map(reverse(cons(tail, done[1])), (x) -> x)
end

def mark(t, line)
  {t:, s: "", n: line[:n]}
end

@doc """
moved_to: the open columns once `line` starts, innermost first, and the tokens of the step.
"""
def moved_to(open, line, fault)
  col = line.col
  if col > open[0]
    [cons(col, open), [mark(:indent, line)]]
  else
    left = filter((c) -> c <= col, open)
    if left == [] or left[0] != col
      raise(fault, "line #{to_s(line[:n])}: this step out meets no open block")
    end
    [left, map((_i) -> mark(:dedent, line), range(length(open) - length(left)))]
  end
end

def shape(cols)
  map((t) -> t.t, stepped(map((col) -> {col:, toks: []}, cols), :guest_syntax))
end

test "no lines are only the end"
  assert shape([]) == [:eof]
end

test "one line may close many blocks"
  assert shape([0, 2, 4, 0]) ==
    %i[newline indent newline indent newline dedent dedent newline eof]
end

test "lines on one floor have no step between them"
  assert shape([0, 0]) == %i[newline newline eof]
end

test "a step out to a floor nobody opened is refused"
  assert raised(() -> shape([0, 4, 2])) == :guest_syntax
end
