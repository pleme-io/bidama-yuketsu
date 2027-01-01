@moduledoc """
junban: Blood's tasks, scopes, locks and channels run in turn. A fork waits in a queue; it runs when somebody joins it, when a wait needs it, or when its scope ends. Time in a sleep passes at once. A wait that nothing left can end is a trap, never a hang.

    turn_word("turn_now", []) >= 0 #=> true
"""

use("kazu", %i[max min])
use("kyohi", [:raised])
use("moji", %i[after_first before_first])
use("retsu", %i[first last rest])
use("tsugiki/haba", [:wrapping])
use("tsugiki/nagare", %i[after fail_with missing trap tried])

use(
  "yuketsu/miyaku",
  %i[as_result clock_set failure made merged now_here pass_time perform]
)

ROOT = {
  cancelled: cell(false),
  deadline: nil,
  late: cell(false),
  parent: nil,
  tasks: cell([])
}

HERE = cell(ROOT)
WATCHES = cell([])
QUEUE = cell([])
BENEATH = cell([])
PATIENCE = cell(nil)
TANGLED = "two tasks that wait for each other in turn on one stack"
STEP_MS = 20
SHORT_MS = 2
NO_END = 1_000_000_000
MANY_ROUNDS = 100
FOREVER = 4_611_686_018_427_387_904
NAMED = cell(0)
WHO = cell(1)
NOW = cell(nil)
ROUNDS = cell(0)
ASKING = cell(false)
FORKS = cell(1)

@doc """
held_cells: the cells that hold where the tasks of a run are.
"""
def held_cells()
  [HERE, WHO, NOW, FORKS, WATCHES, QUEUE, BENEATH, SLOTS, ROOMS, LOOKS]
end

@doc """
alone: the tasks and the waits of a copy of the program, which has only the one that made it.
"""
def alone()
  cell_put(NOW, nil)
  cell_put(QUEUE, [])
  cell_put(BENEATH, [])
end

ABORTS = %i[guest_assert guest_exit guest_missing guest_trap]

@doc """
within: a body run in a scope, whose tasks all end before the scope does. When the body fails, its tasks see that they are cancelled and still run to their end. A trap stops them all.
"""
def within(scope, body)
  held = cell_get(HERE)
  cell_put(HERE, scope)
  after(
    fn()
      out = tried(body)
      if out[0]
        if not member?(out[1].kind, ABORTS)
          cancel(scope)
          drain(scope)
        end
        raise(out[1])
      end
      drain(scope)
      out[1]
    end,
    fn()
      cell_put(scope.cancelled, true)
      cell_put(HERE, held)
    end
  )
end

@doc """
raced: Blood's `race { … }`: each arm a task, and the first value or failure is the answer. The others see that they are cancelled, and end before the race does.

    raced([() -> 1, () -> 2]) #=> 1
"""
def raced(arms)
  won = cell(nil)
  scope = opened(nil)
  within(
    scope,
    fn()
      arms_run(
        arms,
        fn(r)
          if cell_get(won).nil?
            cell_put(won, r)
            cancel(scope)
          end
        end
      )
    end
  )
  opened_up(cell_get(won))
end

@doc """
raced_ok: Blood's `race_ok { … }`: the first value is the answer, and when every arm fails, the first failure.

    raced_ok([() -> fail_with(1), () -> 2]) #=> 2
"""
def raced_ok(arms)
  won = cell(nil)
  lost = cell(nil)
  scope = opened(nil)
  within(
    scope,
    fn()
      arms_run(
        arms,
        fn(r)
          if r.v == "Ok" and cell_get(won).nil?
            cell_put(won, r)
            cancel(scope)
          elsif r.v != "Ok" and cell_get(lost).nil?
            cell_put(lost, r)
          end
        end
      )
    end
  )
  opened_up(cell_get(won) or cell_get(lost))
end

@doc """
all_of: Blood's `all { … }`: each arm a task, and the values of all in their order. The first failure cancels the others, which still run to their end, and is the failure of the whole.

    all_of([() -> 1, () -> 2]) #=> [1, 2]
"""
def all_of(arms)
  lost = cell(nil)
  scope = opened(nil)
  tasks = within(
    scope,
    fn()
      arms_run(
        arms,
        fn(r)
          if r.v != "Ok" and cell_get(lost).nil?
            cell_put(lost, r)
            cancel(scope)
          end
        end
      )
    end
  )
  if cell_get(lost) != nil
    opened_up(cell_get(lost))
  end
  map((t) -> opened_up(opened_up(cell_get(t.out))), tasks)
end

def arms_run(arms, told)
  map(
    fn(arm)
      fork(
        fn()
          r = as_result(arm)
          told(r)
          r
        end
      )
    end,
    arms
  )
end

def opened_up(r)
  if r.v == "Ok"
    r.p[0]
  else
    fail_with(r.p[0])
  end
end

def opened(deadline)
  {
    cancelled: cell(false),
    deadline:,
    late: cell(false),
    parent: cell_get(HERE),
    tasks: cell([])
  }
end

def drain(scope)
  t = find(cell_get(scope.tasks), (t) -> cell_get(t.state) == :waiting) or
    parked_in(scope)
  if t != nil
    ended_turn(t)
    drain(scope)
  end
end

def parked_in(scope)
  find(cell_get(scope.tasks), (t) -> cell_get(t.state) == :parked)
end

def cancelled?(scope)
  if scope.nil?
    false
  elsif cell_get(scope.cancelled)
    true
  else
    cancelled?(scope.parent)
  end
end

@doc """
cancel: a scope cancelled, and everyone who watches it or a scope inside it told, each once.
"""
def cancel(scope)
  cell_put(scope.cancelled, true)
  told = filter((w) -> cancelled?(w.scope), cell_get(WATCHES))
  cell_put(WATCHES, filter((w) -> not cancelled?(w.scope), cell_get(WATCHES)))
  map((w) -> (w.fire)(), told)
  nil
end

@doc """
watched: `fire` runs when the scope is cancelled, until `unwatched` takes the key away. False when the scope is cancelled already, and then nothing is kept.
"""
def watched(scope, key, fire)
  if cancelled?(scope)
    false
  else
    cell_put(WATCHES, append(cell_get(WATCHES), [{fire:, key:, scope:}]))
    true
  end
end

@doc """
unwatched: the newest watch with this key taken away. Tasks run on one stack, so the newest wait is the first to end.
"""
def unwatched(key)
  ws = cell_get(WATCHES)
  at = find(reverse(range(length(ws))), (i) -> ws[i].key == key)
  if at != nil
    cell_put(WATCHES, append(take(at, ws), drop(at + 1, ws)))
  end
end

@doc """
scoped: Blood's `scope { … }`.
"""
def scoped(body)
  within(opened(nil), body)
end

@doc """
timed: Blood's `with_timeout(d) { … }`: the body in a scope that ends at a time, and `late` as the failure when it did.
"""
def timed(ns, body, late)
  if ns <= 0
    fail_with(late)
  end
  scope = opened(now_here + ns)
  out = begin
    [within(scope, body)]
  rescue :guest_fail as e
    if not cell_get(scope.late)
      raise(e)
    end
    []
  end
  if length(out) == 0 or cell_get(scope.late)
    fail_with(late)
  else
    first(out)
  end
end

@doc """
fork: a task put in the queue of the scope it is written in.
"""
def fork(body)
  scope = cell_get(HERE)
  cell_put(FORKS, cell_get(FORKS) + 1)
  t = {
    body:,
    here: cell(scope),
    out: cell(nil),
    scope:,
    state: cell(:waiting),
    wait: cell(nil),
    who: cell_get(FORKS)
  }
  cell_put(scope.tasks, append(cell_get(scope.tasks), [t]))
  cell_put(QUEUE, append(cell_get(QUEUE), [t]))
  t
end

@doc """
take_turn: a task run until it ends or stops to wait, with the place of the caller kept beside it.
"""
def take_turn(t)
  cell_put(t.state, :running)
  cell_put(QUEUE, filter((q) -> q.who != t.who, cell_get(QUEUE)))
  held = cell_get(HERE)
  caller = cell_get(WHO)
  before = cell_get(NOW)
  cell_put(HERE, cell_get(t.here))
  cell_put(WHO, t.who)
  cell_put(NOW, t)
  cell_put(t.wait, nil)
  after(
    () -> cell_put(t.out, as_result(t.body)),
    fn()
      cell_put(t.here, cell_get(HERE))
      cell_put(HERE, held)
      cell_put(WHO, caller)
      cell_put(NOW, before)
      if cell_get(t.wait).nil?
        cell_put(t.state, :done)
      else
        cell_put(t.state, :parked)
        cell_put(QUEUE, append(cell_get(QUEUE), [t]))
      end
    end
  )
end

@doc """
stopped?: whether the task that runs was set aside to wait for `w` and has come back. False when it cannot stop here, and then the wait holds the stack.
"""
def stopped?(_w)
  false
end

@doc """
waiter: what somebody waits for: `ready` says it came, `rest` waits for the outside, and `ends` is the scope whose end stops the wait.
"""
def waiter(ready, ns, rest, ends)
  now = now_here
  limits = filter(
    (at) -> at != nil,
    [
      if ns != nil and ns < FOREVER
        now + ns
      end,
      if ends != nil
        ends.deadline
      end
    ]
  )
  {
    ends:,
    ready:,
    rest:,
    scope: cell_get(HERE),
    since: now_ns,
    spins: false,
    wake: soonest(limits)
  }
end

def soonest(times)
  reduce(
    fn(a, b)
      if a.nil? or b < a
        b
      else
        a
      end
    end,
    nil,
    times
  )
end

@doc """
spinner: the wait of somebody who reads a value over and over: it can always go on, after the others.
"""
def spinner()
  {**waiter(() -> true, nil, nil, nil), spins: true}
end

def asked(ready)
  held = cell_get(ASKING)
  cell_put(ASKING, true)
  after(ready, () -> cell_put(ASKING, held))
end

def due?(w)
  asked(w.ready) or
    w.wake != nil and now_here >= w.wake or
    w.rest != nil and cancelled?(w.scope)
end

def settle(w)
  if not due?(w)
    if not stopped?(w)
      push_on(w)
    end
    settle(w)
  end
end

@doc """
push_on: one step nearer to the end of a wait that holds the stack: another task runs, or time passes when none can.
"""
def push_on(w)
  t = next_up(w)
  if t != nil
    above(w, () -> take_turn(t))
  elsif (w.wake.nil? or w.rest != nil) and find(cell_get(BENEATH), due?) != nil
    missing(TANGLED)
  else
    time_on(w)
  end
end

@doc """
next_up: the task to run next: the first that can go on, and one that only spins after the others. Spinners alone do not hold the clock for ever.
"""
def next_up(w)
  q = cell_get(QUEUE)
  t = find(
    q,
    fn(t)
      at = cell_get(t.wait)
      at.nil? or not at.spins and due?(at)
    end
  )
  if t != nil
    cell_put(ROUNDS, 0)
    t
  else
    s = find(q, (t) -> cell_get(t.wait).spins)
    if s != nil and (cell_get(ROUNDS) < MANY_ROUNDS or not timed?(w))
      cell_put(ROUNDS, cell_get(ROUNDS) + 1)
      s
    end
  end
end

def waits_of(w)
  filter(
    (w) -> w != nil,
    cons(w, map((t) -> cell_get(t.wait), cell_get(QUEUE)))
  )
end

def timed?(w)
  find(waits_of(w), (w) -> w.wake != nil or w.rest != nil) != nil
end

@doc """
time_on: nobody can go on, so time passes: at once up to the next end of a wait, or for real while somebody waits for the outside.
"""
def time_on(w)
  waits = waits_of(w)
  next_end = soonest(filter((at) -> at != nil, map((w) -> w.wake, waits)))
  outside = filter((w) -> w.rest != nil, waits)
  fresh = find(outside, (w) -> not too_long?(w.since))
  cell_put(ROUNDS, 0)
  if fresh != nil
    left = if next_end.nil?
      NO_END
    else
      next_end - now_here
    end
    step = if length(outside) == 1
      STEP_MS
    else
      SHORT_MS
    end
    (fresh.rest)(min(step, floor(left / 1_000_000) + 1))
  elsif next_end != nil
    pass_time(max(0, next_end - now_here))
  elsif length(outside) > 0
    trap("deadlock: nothing came from outside")
  else
    trap("deadlock: every task waits, and none is left to run")
  end
end

def too_long?(since)
  cell_get(PATIENCE) != nil and now_ns - since > cell_get(PATIENCE)
end

@doc """
overdue: a wait that stopped because a scope around it came to its end: the scope is late, and all in it are told.
"""
def overdue(w)
  if w.ends != nil and now_here >= w.ends.deadline
    cell_put(w.ends.late, true)
    cancel(w.ends)
  end
end

@doc """
wait_through: a wait that no end of a scope stops, such as for a task of that scope. An end that comes meanwhile is told once.
"""
def wait_through(ready)
  w = waiter(ready, nil, nil, nearest_end(cell_get(HERE), nil, true))
  settle(w)
  if not ready()
    overdue(w)
    wait_through(ready)
  end
end

@doc """
ended_turn: a task brought to its end.
"""
def ended_turn(t)
  if cell_get(t.state) == :waiting
    take_turn(t)
  end
  if cell_get(t.state) != :done
    wait_through(() -> cell_get(t.state) == :done)
  end
end

@doc """
pump: somebody else lets run for a moment, and whether there was anybody.

    pump #=> false
"""
def pump()
  if stopped?(spinner)
    true
  else
    t = next_up(nil)
    if t != nil
      take_turn(t)
      true
    elsif timed?(nil)
      time_on(nil)
      true
    else
      false
    end
  end
end

@doc """
idle: no task waits and no scope is open, as when a program starts.
"""
def idle()
  cell_put(QUEUE, [])
  cell_put(BENEATH, [])
  cell_put(HERE, ROOT)
  cell_put(WHO, 1)
  cell_put(NOW, nil)
  cell_put(ROUNDS, 0)
  cell_put(ASKING, false)
  cell_put(FORKS, 1)
  cell_put(WATCHES, [])
  cell_put(LOOKS, 0)
  clock_set
  cell_put(ROOT.cancelled, false)
  cell_put(ROOT.late, false)
  cell_put(ROOT.tasks, [])
end

@doc """
waited: whether `ready` came true, running the other tasks in turn until it does. With no task left it waits for `ns` or the scope's end, whichever comes first, and with neither it is a trap.
"""
def waited(ready, ns)
  w = waiter(ready, ns, nil, nearest_end(cell_get(HERE), nil, false))
  settle(w)
  if not ready()
    overdue(w)
  end
  ready()
end

@doc """
above: run something while a wait stays under it.
"""
def above(w, f)
  held = cell_get(BENEATH)
  cell_put(BENEATH, append(held, [w]))
  after(f, () -> cell_put(BENEATH, held))
end

@doc """
waited_outside: wait for something outside this program, such as a socket. The other tasks run first; then `rest` waits for real, for the milliseconds it is given. Answers 0 when it came, 1 when the scope was cancelled first. A wait that is met while a task holds the stack on top of it is refused by name.
"""
def waited_outside(ready, rest)
  w = waiter(ready, nil, rest, nearest_end(cell_get(HERE), nil, false))
  settle(w)
  if ready()
    0
  else
    if not cancelled?(w.scope)
      overdue(w)
    end
    1
  end
end

@doc """
nearest_end: the scope around whose time ends first; `ahead` leaves out those that are late already.
"""
def nearest_end(scope, best, ahead)
  if scope.nil?
    best
  elsif scope.deadline != nil and
      (best.nil? or scope.deadline < best.deadline) and
      not (ahead and cell_get(scope.late))
    nearest_end(scope.parent, scope, ahead)
  else
    nearest_end(scope.parent, best, ahead)
  end
end

@doc """
sleep: Blood's `std.tasks.sleep`: whether it was cancelled.
"""
def sleep_here(ns)
  scope = cell_get(HERE)
  if cancelled?(scope)
    true
  elsif ns <= 0
    pump_all(length(cell_get(QUEUE)) + 1)
    cancelled?(scope)
  else
    waited(() -> cancelled?(scope), ns)
  end
end

def pump_all(most)
  if most > 0 and pump
    pump_all(most - 1)
  end
end

def joined(t)
  if cell_get(t.state) == :running
    trap("deadlock: a task joins itself")
  end
  ended_turn(t)
  cell_get(t.out)
end

@doc """
locked: a body run on the value a lock holds, written back in place.
"""
def locked(m, body)
  slot = m.p[0]
  me = cell_get(WHO)
  if cell_get(m.p[1]) == me and not cell_get(m.p[2])
    trap("mutex re-entered")
  end
  if cell_get(m.p[1]) != false and not cell_get(m.p[2])
    wait_through(() -> cell_get(m.p[1]) == false)
  end
  if cell_get(m.p[2])
    trap("mutex poisoned")
  end
  cell_put(m.p[1], me)
  begin
    r = body(slot)
    cell_put(m.p[1], false)
    r
  rescue :guest_trap as e
    cell_put(m.p[2], true)
    raise(e)
  rescue e
    cell_put(m.p[1], false)
    raise(e)
  end
end

@doc """
trapped: what a run that must stop reports, in Blood's own words for a trap, or an empty text when the run ends by itself. Blood asks this of a forked child; here the run happens in place and its trap is caught.

    trapped(() -> 1) #=> ""
    trapped(() -> trap("index 4 is outside a list of 2")) #=> "blood trap: bounds_check in index 4 is outside a list of 2"
"""
def trapped(f)
  f()
  ""
rescue :guest_assert as e
  "blood trap: #{asserted(e.message)} in #{after_contract(e.message)} (expr 0)"
rescue :guest_trap as e
  "blood trap: #{label_of(e.message)} in #{e.message}"
end

def after_contract(why)
  if starts_with?(why, "requires ") or starts_with?(why, "ensures ")
    after_first(why, " ")
  else
    why
  end
end

def asserted(why)
  if starts_with?(why, "requires ") or starts_with?(why, "ensures ")
    "#{before_first(why, " ")}_violation"
  else
    "assertion_failed"
  end
end

ROOMS = cell({})

ROOM = 4096

@doc """
place: the cell at an address of a room that `turn_room` gave and `turn_free` has not taken back; a store makes the cell, and a read of one nothing was stored to is refused.

    cell_get(place(turn_word("turn_room", []) + 8, true)) #=> nil
"""
def place(address, storing)
  key = to_s(floor(address / ROOM))
  held = get(cell_get(ROOMS), key)
  if held.nil?
    missing("the memory at an address no room holds")
  end
  at = to_s(address)
  if storing and get(held, at).nil?
    cell_put(ROOMS, assoc(cell_get(ROOMS), key, assoc(held, at, cell(nil))))
  end
  get(get(cell_get(ROOMS), key), at) or
    missing("the memory at an address nothing was stored to")
end

LABELS = [
  %w[overflow integer_overflow],
  ["division by zero", "division_by_zero"],
  ["shift by", "shift_out_of_bounds"],
  ["is outside a list", "bounds_check"],
  ["splits a character", "utf8_boundary"],
  ["a value that is not there", "empty_read"],
  ["mutex poisoned", "std.sync.mutex_trap_unrecoverable"],
  ["mutex re-entered", "std.sync.mutex_trap_deadlock"],
  %w[deadlock deadlock]
]

def label_of(why)
  row = find(LABELS, (r) -> contains?(why, r[0]))
  if row.nil?
    "trap"
  else
    row[1]
  end
end

@doc """
turn_word: one word of the tasks layer.
"""
def turn_word(name, xs)
  a = first(xs)
  if name == "turn_now"
    now_here
  elsif name == "turn_fork"
    fork(a)
  elsif name == "turn_join"
    joined(a)
  elsif name == "turn_ended"
    cell_get(a.state) == :done
  elsif name == "turn_done"
    if cell_get(a.state) == :waiting
      take_turn(a)
    elsif cell_get(a.state) == :parked
      pump
    end
    cell_get(a.state) == :done
  elsif name == "turn_cancel"
    cancel(a)
  elsif name == "turn_cancel_task"
    cancel(a.scope)
  elsif name == "turn_scope"
    cell_get(HERE)
  elsif name == "turn_state"
    here = cell_get(HERE)
    if cancelled?(here)
      2
    elsif here.parent.nil?
      0
    else
      1
    end
  elsif name == "turn_watch"
    watched(a, xs[1], xs[2])
  elsif name == "turn_unwatch"
    unwatched(a)
  elsif name == "turn_source"
    opened(nil)
  elsif name == "turn_cancelled"
    cancelled?(a)
  elsif name == "turn_sleep"
    sleep_here(a)
  elsif name == "turn_until"
    waited(a, xs[1])
  elsif name == "turn_ever"
    waited(a, nil)
  elsif name == "turn_outside"
    waited_outside(a, xs[1])
  elsif name == "turn_with"
    locked(a, xs[1])
  elsif name == "turn_room"
    cell_put(NAMED, cell_get(NAMED) + 1)
    cell_put(ROOMS, assoc(cell_get(ROOMS), to_s(cell_get(NAMED)), {}))
    ROOM * cell_get(NAMED)
  elsif name == "turn_store"
    cell_put(place(a, true), xs[1])
    nil
  elsif name == "turn_load"
    cell_get(place(a, false))
  elsif name == "turn_free"
    cell_put(ROOMS, dissoc(cell_get(ROOMS), to_s(floor(a / ROOM))))
    nil
  elsif name == "turn_trapped"
    trapped(a)
  elsif name == "turn_yield"
    pump
    nil
  elsif name == "turn_id"
    cell_get(WHO)
  elsif name == "turn_name"
    cell_put(NAMED, cell_get(NAMED) + 1)
    cell_get(NAMED)
  end
end

@doc """
slot_word: a table of values kept by number, for a program that hands a number to a host and gets it back. A slot is idle, or busy while its value is out.

    slot_word("atomic_slot_state", [0]) #=> 0
"""
def slot_word(name, xs)
  id = first(xs)
  rows = cell_get(SLOTS)
  if name == "atomic_slot_new"
    raw = length(map_entries(rows)) + 1
    cell_put(SLOTS, assoc(rows, raw, {state: 2, v: id}))
    raw
  elsif name == "atomic_slot_state"
    row = get(rows, id)
    if row.nil?
      0
    else
      row.state
    end
  else
    row = get(rows, id)
    cell_put(
      SLOTS,
      assoc(
        rows,
        id,
        if name == "atomic_slot_take"
          {state: 1, v: nil}
        elsif name == "atomic_slot_give"
          {state: 2, v: xs[1]}
        else
          {state: 0, v: nil}
        end
      )
    )
    row.v
  end
end

SLOTS = cell({})

LOOKS = cell(0)

READS = cell(0)

@doc """
MANY_LOOKS: the reads of shared values, with no write between them, after which a task is taken to wait in a loop.
"""
MANY_LOOKS = 1000

@doc """
looked: a read of a shared value. A task that only reads, over and over, waits for another task, so past `MANY_LOOKS` each read lets another task run.
"""
def looked()
  n = cell_get(LOOKS) + 1
  cell_put(LOOKS, n)
  cell_put(READS, cell_get(READS) + 1)
  if n > MANY_LOOKS and not cell_get(ASKING)
    pump
    if cell_get(READS) % MANY_LOOKS == 0 and tangled?
      missing(TANGLED)
    end
  end
end

@doc """
tangled?: whether a task has run on top of another task's wait for longer than a test may wait. A task that spins on a value only the task under it can write never ends.
"""
def tangled?()
  under = cell_get(BENEATH)
  length(under) > 0 and too_long?(last(under).since)
end

@doc """
atomic_word: a word on a cell that tasks share. Tasks run in turn, so each is one step already. A word that ends in `_at` takes an address in a room `turn_room` gave.

    atomic_word("atomic_load", ["u64"], [cell(3)]) #=> 3
"""
def atomic_word(name, ts, xs)
  if ends_with?(name, "_at")
    atomic_word(
      replace(name, "_at", ""),
      ts,
      cons(place(first(xs), name == "atomic_store_at"), rest(xs))
    )
  else
    shared_word(name, ts, xs)
  end
end

def shared_word(name, ts, xs)
  a = if map?(first(xs)) and name != "atomic_new"
    first(xs).p[0]
  else
    first(xs)
  end
  if name == "atomic_new"
    cell(a)
  elsif starts_with?(name, "atomic_slot_")
    slot_word(name, xs)
  elsif name == "atomic_fence"
    nil
  elsif name == "atomic_addr"
    missing("the address of a value, which blue has none of")
  elsif name == "atomic_load"
    looked
    cell_get(a)
  elsif name == "atomic_into_inner"
    cell_get(a)
  elsif name == "atomic_store"
    cell_put(LOOKS, 0)
    cell_put(a, xs[1])
    nil
  elsif name == "atomic_compare_exchange"
    old = cell_get(a)
    if old == xs[1]
      cell_put(a, xs[2])
    end
    [old, old == xs[1]]
  else
    old = cell_get(a)
    b = xs[1]
    t = ts[0]
    cell_put(
      a,
      if name == "atomic_swap"
        b
      elsif name == "atomic_fetch_add"
        wrapping(t, "add", old, b)
      elsif name == "atomic_fetch_sub"
        wrapping(t, "sub", old, b)
      elsif name == "atomic_fetch_and"
        merged("&", old, b)
      else
        merged("|", old, b)
      end
    )
    old
  end
end

@doc """
performed: an operation of a service, with the tasks service answered here.
"""
def performed(service, op, args, spare, base)
  if service == "std.tasks.Tasks" and op == "width"
    1
  elsif service == "std.tasks.Tasks" and op == "carrier_limit"
    64
  elsif service == "std.tasks.Tasks" and op == "is_cancelled"
    cancelled?(first(first(args).p))
  elsif service == "std.tasks.Tasks" and op == "cancel"
    cancel(first(first(args).p))
  elsif service == "std.tasks.Tasks" and op == "scope_context"
    made("std.tasks.CancelToken", "", 0, ["scope"], [cell_get(HERE)])
  else
    perform(service, op, args, spare, base)
  end
end

test "a task that spins on top of the wait it blocks is refused by name"
  cell_put(PATIENCE, 1_000_000)
  under = waiter(() -> false, nil, nil, nil)
  said = above(under, () -> map((_i) -> looked, range(2_000_000))) rescue
    :refused
  cell_put(PATIENCE, nil)
  assert said == :refused
  assert not tangled?
end

test "a cancelled scope tells who watches it, or a scope inside it, once"
  heard = cell([])
  hear = (word) -> () -> cell_put(heard, append(cell_get(heard), [word]))
  outer = opened(nil)
  inner = {**opened(nil), parent: outer}
  assert watched(inner, 1, hear("inner"))
  assert watched(outer, 2, hear("outer"))
  assert watched(outer, 2, hear("gone"))
  assert watched(opened(nil), 3, hear("other"))
  unwatched(2)
  cancel(outer)
  cancel(outer)
  assert cell_get(heard) == %w[inner outer]
  assert not watched(inner, 4, hear("late"))
  unwatched(3)
end

test "a wait on the outside runs the other tasks first, ends with its scope, and refuses a wait on its own stack"
  door = cell(false)
  rests = cell(0)
  rest = (_ms) -> cell_put(rests, cell_get(rests) + 1)
  scoped(
    fn()
      fork(() -> cell_put(door, true))
      assert waited_outside(() -> cell_get(door), rest) == 0
      assert cell_get(rests) == 0
    end
  )
  assert waited_outside(() -> cell_get(rests) == 2, rest) == 0
  out = timed(
    30_000_000,
    () -> waited_outside(() -> false, (ms) -> sleep(ms)),
    failure("Late")
  ) rescue
    :late
  assert out == :late
  lock = begin
    scoped(
      fn()
        open = cell(false)
        fork(
          fn()
            cell_put(open, true)
            waited_outside(() -> false, rest)
          end
        )
        waited_outside(() -> cell_get(open), rest)
      end
    )
  rescue _
    :stuck
  end
  assert lock == :stuck
  cell_put(PATIENCE, 1)
  gone = waited_outside(() -> false, (_ms) -> sleep(1)) rescue :gone
  cell_put(PATIENCE, nil)
  assert gone == :gone
end

test "a join runs the task, and a scope runs the rest"
  seen = cell([])
  add = (x) -> cell_put(seen, append(cell_get(seen), [x]))
  scoped(
    fn()
      fork(() -> add(1))
      t = fork(() -> add(2))
      joined(t)
    end
  )
  assert cell_get(seen) == [2, 1]
end

test "a wait runs the task that ends it, and none is a trap"
  door = cell(false)
  scoped(
    fn()
      fork(() -> cell_put(door, true))
      assert waited(() -> cell_get(door), nil)
    end
  )
  out = waited(() -> false, nil) rescue :stuck
  assert out == :stuck
end

test "a scope with an end is late"
  out = begin
    timed(5, () -> sleep_here(10), :late)
  rescue :guest_fail as e
    e.data
  end
  assert out == :late
end

test "a race ends when every arm has, and the first to answer wins"
  seen = cell(0)
  count = fn(v)
    fn()
      cell_put(seen, cell_get(seen) + 1)
      v
    end
  end
  assert raced([count(1), count(2), count(3)]) == 1
  assert cell_get(seen) == 3
  lost = begin
    raced([() -> fail_with(:first), count(2)])
  rescue :guest_fail as e
    e.data
  end
  assert lost == :first
end

test "a race for a value passes over a failure, and all failures give the first"
  assert raced_ok([() -> fail_with(1), () -> 2, () -> 3]) == 2
  assert raised(() -> raced_ok([() -> fail_with(1), () -> fail_with(2)])) ==
    :guest_fail
end

test "all gives each value in its place, and a failure lets the others end"
  assert all_of([() -> 1, () -> 2]) == [1, 2]
  seen = cell(0)
  assert raised(() -> all_of([() -> fail_with(1), () -> cell_put(seen, 1)])) ==
    :guest_fail
  assert cell_get(seen) == 1
  assert all_of([]) == []
end

test "a trap in a scope stops the tasks that wait"
  seen = cell(0)
  assert raised(
    fn()
      scoped(
        fn()
          fork(() -> cell_put(seen, 1))
          trap("overflow")
        end
      )
    end
  ) == :guest_trap
  assert cell_get(seen) == 0
  idle
end

test "no task is an answer too"
  assert pump == false
  assert scoped(() -> 4) == 4
end

test "a trap report names its kind and the function whose contract broke"
  broke = trapped(() -> raise(:guest_assert, "requires std.hot.take"))
  assert broke == "blood trap: requires_violation in std.hot.take (expr 0)"
  said = trapped(() -> raise(:guest_assert, "a == b"))
  assert said == "blood trap: assertion_failed in a == b (expr 0)"
  assert trapped(() -> 1) == ""
end

test "a task that only reads lets another task run"
  cell_put(QUEUE, [])
  done = cell(0)
  scoped(
    fn()
      fork(() -> atomic_word("atomic_store", ["u64"], [done, 1]))
      map((_i) -> atomic_word("atomic_load", ["u64"], [done]), range(1500))
      assert cell_get(done) == 1
    end
  )
end

test "a program that starts again has no task left from before"
  fork(() -> 1)
  cell_put(ROOT.cancelled, true)
  idle
  assert not pump
  assert cell_get(cell_get(HERE).cancelled) == false
end

test "a room holds a value at each address, and holds none once it is given back"
  room = turn_word("turn_room", [])
  on = (name, at, more) -> atomic_word(name, ["u32"], cons(room + at, more))
  on("atomic_store_at", 0, [7])
  on("atomic_store_at", 40, [1])
  assert on("atomic_fetch_add_at", 0, [2]) == 7
  assert [on("atomic_load_at", 0, []), on("atomic_load_at", 40, [])] == [9, 1]
  assert on("atomic_compare_exchange_at", 40, [1, 5]) == [1, true]
  assert on("atomic_compare_exchange_at", 40, [1, 6]) == [5, false]
  assert turn_word("turn_load", [room + 40]) == 5
  assert raised(() -> on("atomic_load_at", 8, [])) == :guest_missing
  turn_word("turn_free", [room])
  assert raised(() -> on("atomic_load_at", 0, [])) == :guest_missing
  assert raised(() -> on("atomic_store_at", 0, [1])) == :guest_missing
end

test "each task has a number of its own, and its caller's is back after it"
  idle
  one = fork(() -> turn_word("turn_id", []))
  two = fork(() -> turn_word("turn_id", []))
  mine = turn_word("turn_id", [])
  pump_all(3)
  seen = [mine, cell_get(one.out).p[0], cell_get(two.out).p[0]]
  assert length(distinct(seen)) == 3
  assert turn_word("turn_id", []) == mine
end
