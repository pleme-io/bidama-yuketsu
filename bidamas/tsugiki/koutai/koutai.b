@moduledoc """
koutai (交代, taking turns): the threads of a guest program, one at a time. The main program keeps blue's own stack; every other thread is a body that stops where it waits, such as one `tsugiki/tomarigi` walks. A thread goes on until it waits, and whoever waits lets the ready ones go on meanwhile, so nothing is ever read while another thread changes it.

    t = turns(() -> 0, (_n) -> nil)
    started(t, 2, (_signal) -> [:ended, nil])
    held_up(t, waiting(() -> alone?(t), nil, false)) #=> true
"""

use("kyohi", [:raised])
use("retsu", %i[find_first first])

@doc """
turns: a place for the threads of one program. `clock` tells milliseconds and `rest_for` lets the machine rest for some of them.
"""
def turns(clock, rest_for)
  {
    bodies: cell([]),
    now: cell(nil),
    around: cell((_b, f) -> f()),
    clock:,
    rest_for:
  }
end

@doc """
changing_hands: what a guest does around a thread's turn: `f(body, go)` calls `go` once, and may change what the guest keeps for each thread before and after.
"""
def changing_hands(t, f)
  cell_put(t.around, f)
  nil
end

@doc """
waiting: what a thread waits for: `holds` says it is over; `until` is the time by the clock when it ends anyway, or nil; `outer` says that something outside the program may end it, so it is asked again after a rest.
"""
def waiting(holds, until, outer)
  {holds:, until:, outer:}
end

@doc """
started: a thread that is ready. `go` takes a signal and answers `[:gave, waiting(…)]` or `[:ended, value]`; `kept` is the guest's, for what it holds for each thread.
"""
def started(t, id, go)
  b = {id:, go:, wait: cell(nil), kept: cell(nil)}
  cell_put(t.bodies, append(cell_get(t.bodies), [b]))
  b
end

@doc """
own_id: the id of the thread whose turn it is, or nil in the main program.
"""
def own_id(t)
  b = cell_get(t.now)
  if not b.nil?
    b.id
  end
end

@doc """
alone?: whether no other thread waits for a turn.
"""
def alone?(t)
  cell_get(t.bodies) == []
end

@doc """
late?: whether a wait has reached its time.
"""
def late?(t, w)
  clock = t.clock
  not w.until.nil? and clock() >= w.until
end

@doc """
over?: whether what a wait is for has come, or its time has.
"""
def over?(t, w)
  holds = w.holds
  holds() or late?(t, w)
end

@doc """
turn: one ready thread goes on until it waits or ends; false when none is ready. The thread that went goes behind the others.
"""
def turn(t)
  b = find_first(
    (x) -> cell_get(x.wait).nil? or over?(t, cell_get(x.wait)),
    cell_get(t.bodies)
  )
  if b.nil?
    false
  else
    cell_put(t.bodies, without(t, b))
    before = cell_get(t.now)
    around = cell_get(t.around)
    go = b.go
    cell_put(t.now, b)
    r = begin
      around(b, () -> go([:go, nil]))
    rescue e
      cell_put(t.now, before)
      raise(e)
    end
    cell_put(t.now, before)
    if r[0] == :gave
      cell_put(b.wait, r[1])
      cell_put(t.bodies, append(without(t, b), [b]))
    end
    true
  end
end

def without(t, b)
  filter((x) -> x.id != b.id, cell_get(t.bodies))
end

@doc """
held_up: wait here, on blue's own stack, while the other threads take their turns: true when what the wait is for has come, false when its time came first. Every wait gives the others one turn at least. A wait that nothing can end is refused by name.
"""
def held_up(t, w)
  holds = w.holds
  if holds()
    true
  else
    went = turn(t)
    if holds()
      true
    elsif late?(t, w)
      false
    else
      if not went
        rested(t, w)
      end
      held_up(t, w)
    end
  end
end

@doc """
rested: nothing is ready: the machine rests until the next time a wait names, or a short while when the world outside may end one.
"""
def rested(t, w)
  all = cons(w, map((b) -> cell_get(b.wait), cell_get(t.bodies)))
  times = map((x) -> x.until, filter((x) -> not x.until.nil?, all))
  if any?((x) -> x.outer, all)
    pause(t, 1)
  elsif times == []
    raise(:guest_stuck, "every thread of the program waits for another")
  else
    clock = t.clock
    soonest = reduce(
      fn(a, b)
        if b < a
          b
        else
          a
        end
      end,
      first(times),
      times
    )
    pause(t, soonest - clock())
  end
end

def pause(t, ms)
  rest_for = t.rest_for
  if ms > 0
    rest_for(ms)
  end
end

@doc """
waited: a wait as a body gives it: `inner(signal)` answers `[:gave, w]` until the wait is over, then `[:ended, whether what it is for has come]`.
"""
def waited(t, w)
  gave = cell(false)
  fn(signal)
    holds = w.holds
    if signal[0] == :raise
      raise(signal[1])
    elsif holds()
      [:ended, true]
    elsif cell_get(gave) and late?(t, w)
      [:ended, false]
    else
      cell_put(gave, true)
      [:gave, w]
    end
  end
end

def ticking()
  at = cell(0)
  {at:, t: turns(() -> cell_get(at), (ms) -> cell_put(at, cell_get(at) + ms))}
end

def lasting(t, said, rows)
  left = cell(rows)
  inner = cell(nil)
  fn(signal)
    go = cell_get(inner)
    r = if go.nil?
      [:ended, nil]
    else
      go(signal)
    end
    if r[0] == :gave
      r
    elsif cell_get(left) == []
      [:ended, nil]
    else
      row = cell_get(left)[0]
      cell_put(left, drop(1, cell_get(left)))
      cell_put(said, append(cell_get(said), [row[0]]))
      cell_put(inner, waited(t, row[1]))
      [:gave, waiting(() -> true, nil, false)]
    end
  end
end

test "threads go on in turn until what the main program waits for has come"
  k = ticking
  said = cell([])
  open = cell(false)
  after = (ms) -> waiting(() -> false, ms, false)
  started(k.t, 2, lasting(k.t, said, [[:a, after(5)], [:b, after(20)]]))
  started(k.t, 3, lasting(k.t, said, [[:x, after(9)], [:y, after(9)]]))
  assert held_up(k.t, waiting(() -> length(cell_get(said)) == 4, nil, false))
  assert cell_get(said) == %i[a x b y]
  assert cell_get(k.at) == 9
  assert held_up(k.t, waiting(() -> cell_get(open), 12, false)) == false
  assert cell_get(k.at) == 12
  assert held_up(k.t, waiting(() -> alone?(k.t), nil, false))
end

test "a wait that nothing can end is refused"
  k = ticking
  never = waiting(() -> false, nil, false)
  assert raised(() -> held_up(k.t, never)) == :guest_stuck
  started(k.t, 2, waited(k.t, never))
  assert raised(() -> held_up(k.t, never)) == :guest_stuck
end

test "a turn knows whose it is, and what it raises leaves the place whole"
  k = ticking
  seen = cell([])
  changing_hands(
    k.t,
    fn(b, go)
      cell_put(seen, append(cell_get(seen), [b.id]))
      go()
    end
  )
  started(k.t, 7, (_s) -> raise(:oops, "x"))
  assert raised(() -> turn(k.t)) == :oops
  assert own_id(k.t).nil?
  started(
    k.t,
    8,
    fn(_s)
      cell_put(seen, append(cell_get(seen), [own_id(k.t)]))
      [:ended, nil]
    end
  )
  assert turn(k.t)
  assert turn(k.t) == false
  assert cell_get(seen) == [7, 8, 8]
end

test "a wait gives the others one turn even when its time is now"
  k = ticking
  open = cell(false)
  started(
    k.t,
    2,
    fn(_s)
      cell_put(open, true)
      [:ended, nil]
    end
  )
  assert held_up(k.t, waiting(() -> cell_get(open), 0, false))
end
