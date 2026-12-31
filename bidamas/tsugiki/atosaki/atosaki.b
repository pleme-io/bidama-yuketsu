@moduledoc """
atosaki (後先, what came before and what comes after): where a guest's calls stand, so a fault can say the way it came. Each call is a frame that knows the one before it and the line it is on. A call that a fault leaves does no work: whoever catches the fault reads the frames still above it and puts the stack back.

    row(entered(stack, "main", 3)).line #=> 3
"""

@doc """
stack: a place for the frames of a running program, with none yet.
"""
def stack()
  {now: cell(nil), count: cell(0)}
end

@doc """
entered: a new frame on top: `of` is what the guest says of the call, `line` where it starts.
"""
def entered(s, of, line)
  f = standing(s, of, cell(line))
  again_in(s, f)
end

@doc """
standing: a frame that is on no stack yet, for a body that starts later; its line is what `at` holds.
"""
def standing(s, of, at)
  id = cell_get(s.count) + 1
  cell_put(s.count, id)
  {id:, of:, at:, back: cell(nil), deep: cell(0)}
end

@doc """
again_in: a frame that was left goes on, called from where the program is now.
"""
def again_in(s, f)
  b = cell_get(s.now)
  cell_put(f.back, b)
  cell_put(
    f.deep,
    if b.nil?
      1
    else
      cell_get(b.deep) + 1
    end
  )
  cell_put(s.now, f)
  f
end

@doc """
left: the frame on top is done.
"""
def left(s)
  f = cell_get(s.now)
  if not f.nil?
    cell_put(s.now, cell_get(f.back))
  end
  nil
end

@doc """
now: the frame on top, nil when the program is in none.
"""
def now(s)
  cell_get(s.now)
end

@doc """
back_to: the stack as it was when `f` was on top, for a fault that is caught and forgotten.
"""
def back_to(s, f)
  cell_put(s.now, f)
  nil
end

@doc """
deep: how many calls a frame has under it, itself counted.
"""
def deep(f)
  cell_get(f.deep)
end

@doc """
row: a frame as it stands: what the guest says of it and its line.
"""
def row(f)
  {of: f.of, line: cell_get(f.at), frame: f}
end

@doc """
came_by: the frames from `base` up to the top, `base` first, and the stack put back to `base`. With no base, every frame.
"""
def came_by(s, base)
  rows = down_to(cell_get(s.now), base, [])
  cell_put(s.now, base)
  rows
end

def down_to(f, base, acc)
  if f.nil?
    acc
  elsif not base.nil? and f.id == base.id
    cons(row(f), acc)
  else
    down_to(cell_get(f.back), base, cons(row(f), acc))
  end
end

@doc """
over: the frame `n` calls before the top, or nil.
"""
def over(s, n)
  steps_back(cell_get(s.now), n)
end

def steps_back(f, n)
  if n == 0 or f.nil?
    f
  else
    steps_back(cell_get(f.back), n - 1)
  end
end

test "a frame that is left gives back the one before"
  s = stack
  a = entered(s, "a", 1)
  entered(s, "b", 5)
  assert over(s, 1).of == "a"
  assert deep(now(s)) == 2
  assert over(s, 2).nil?
  left(s)
  assert now(s).of == a.of
  left(s)
  left(s)
  assert now(s).nil?
end

test "the way a fault came is read once, and the stack is whole again"
  s = stack
  a = entered(s, "a", 1)
  b = entered(s, "b", 5)
  cell_put(a.at, 2)
  cell_put(b.at, 6)
  assert map((r) -> [r.of, r.line], came_by(s, a)) == [["a", 2], ["b", 6]]
  assert now(s).of == "a"
  assert map((r) -> r.of, came_by(s, nil)) == ["a"]
  assert came_by(s, nil) == []
  back_to(s, a)
  assert deep(now(s)) == 1
end

test "a frame that goes on again is called from where the program is"
  s = stack
  g = entered(s, "g", 1)
  left(s)
  entered(s, "h", 9)
  again_in(s, g)
  assert over(s, 1).of == "h"
end
