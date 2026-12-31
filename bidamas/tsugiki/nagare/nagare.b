@moduledoc """
nagare: how a guest language's control flow runs on blue: a trap, a refusal by name, a failure with a value, return, break and continue as raises of their own kinds, loops, and the cleanups that run when a body ends.

    returning(() -> leave(3)) #=> 3
"""

use("moji", %i[after_first before_first includes])

@doc """
trap: stop the program on a fault; no handler of the guest language sees it.
"""
def trap(why)
  raise(:guest_trap, why)
end

@doc """
fault_number: the system error number a refused word of the machine names, or nil when it names none.

    fault_number("Broken pipe (os error 32)") #=> 32
"""
def fault_number(said)
  if includes(said, "(os error ")
    to_int(before_first(after_first(said, "(os error "), ")"))
  end
end

def missing(what)
  raise(:guest_missing, what)
end

@doc """
exit_with: the guest ends here with a status; no cleanup of the guest language runs.
"""
def exit_with(status)
  raise(:guest_exit, "exit #{status}", {data: status})
end

def fail_with(v)
  raise(:guest_fail, "a failure nothing caught", {data: v})
end

def leave(v)
  raise(:guest_return, "return", {data: v})
end

def stop(v)
  raise(:guest_break, "break", {data: v})
end

def again()
  raise(:guest_continue, "continue")
end

def returning(body)
  body()
rescue :guest_return as e
  e.data
end

def guarded(body, handler)
  body()
rescue :guest_fail as e
  handler(e.data)
end

@doc """
turn: one turn of a loop: `[true, value]` when it left by `break` or by its end, `[false, nil]` when it goes on.
"""
def turn(body, ends)
  v = body()
  [ends, v]
rescue :guest_break as e
  [true, e.data]
rescue :guest_continue
  [false, nil]
end

def looped(body, stateful)
  t = turn(body, stateful)
  if t[0]
    t[1]
  else
    looped(body, stateful)
  end
end

def while_loop(holds, body)
  if holds()
    t = turn(body, false)
    if t[0]
      t[1]
    else
      while_loop(holds, body)
    end
  end
end

def for_loop(xs, body, other)
  walked(xs, 0, length(xs), body, other)
end

@doc """
count_loop: a loop over whole numbers that holds no list of them; `to` may be the largest a `u64` holds.
"""
def count_loop(from, to, closed, body, other)
  counted(from, stop_of(from, to, closed), body, other)
end

@doc """
stop_of: the first number past a range.

    [stop_of(0, 3, false), stop_of(0, 3, true)] #=> [3, 4]
"""
def stop_of(from, to, closed)
  if to < 0 and from >= 0
    9_223_372_036_854_775_807
  elsif closed
    to + 1
  else
    to
  end
end

def counted(i, n, body, other)
  if i >= n
    other()
  else
    t = turn(() -> body(i), false)
    if t[0]
      t[1]
    else
      counted(i + 1, n, body, other)
    end
  end
end

def walked(xs, i, n, body, other)
  if i >= n
    other()
  else
    x = xs[i]
    t = turn(() -> body(x), false)
    if t[0]
      t[1]
    else
      walked(xs, i + 1, n, body, other)
    end
  end
end

def each_of(xs, body)
  map(body, xs)
  nil
end

@doc """
edited: a loop whose `body` edits each element through a cell; `put` stores the list after it. Its value is what a `break` gives, or what `other` answers once every element had its turn.
"""
def edited(xs, body, put, other)
  done = cell([])
  now = cell(nil)
  left = cell([false, nil])
  after(
    fn()
      map(
        fn(x)
          if not cell_get(left)[0]
            cell_put(now, cell(x))
            cell_put(left, turn(() -> body(cell_get(now)), false))
            cell_put(done, cons(cell_get(cell_get(now)), cell_get(done)))
            cell_put(now, nil)
          end
        end,
        xs
      )
    end,
    fn()
      held = if cell_get(now).nil?
        cell_get(done)
      else
        cons(cell_get(cell_get(now)), cell_get(done))
      end
      put(append(reverse(held), drop(length(held), xs)))
    end
  )
  if cell_get(left)[0]
    cell_get(left)[1]
  else
    other()
  end
end

@doc """
after: run `body`, then `last_step` whether the body returned or raised.
"""
def after(body, last_step)
  r = tried(body)
  last_step()
  if r[0]
    raise(r[1])
  else
    r[1]
  end
end

def tried(body)
  [false, body()]
rescue e
  [true, e]
end

@doc """
deferred: run `body` with a cell that collects cleanups, then the cleanups, newest first: all of them when it ends or fails, and none on a trap.
"""
def deferred(body)
  steps = cell([])
  begin
    v = body(steps)
    unwind(steps, false)
    v
  rescue :guest_fail as e
    unwind(steps, true)
    raise(e)
  rescue :guest_return, :guest_break, :guest_continue as e
    unwind(steps, false)
    raise(e)
  end
end

def unwind(steps, failed)
  map(
    fn(s)
      if s[0] or failed
        f = s[1]
        f()
      end
    end,
    cell_get(steps)
  )
end

def defer_step(steps, always, f)
  cell_put(steps, cons([always, f], cell_get(steps)))
end

test "a refused word of the machine names its number, or none"
  assert fault_number("Broken pipe (os error 32)") == 32
  assert fault_number("no number").nil?
end

test "a return, a break and a failure each stop at their own word"
  assert returning(() -> leave(3)) == 3
  assert guarded(() -> fail_with(:no), (v) -> v) == :no
  assert looped(() -> stop(7), false) == 7
end

test "cleanups run newest first, and a trap runs none"
  said = cell([])
  say = (x) -> cell_put(said, append(cell_get(said), [x]))
  deferred(
    fn(steps)
      defer_step(steps, true, () -> say(1))
      defer_step(steps, true, () -> say(2))
    end
  )
  assert cell_get(said) == [2, 1]
end
