@moduledoc """
junban: Blood's tasks, scopes, locks and channels run in turn. A fork waits in a queue; it runs when somebody joins it, when a wait needs it, or when its scope ends. Time in a sleep passes at once. A wait that nothing left can end is a trap, never a hang.

    turn_word("turn_now", []) >= 0 #=> true
"""

use("junjo", [:sort_by])
use("kyohi", [:raised])
use("moji", %i[after_first before_first])
use("retsu", %i[first rest])
use("tsugiki/haba", [:wrapping])
use("tsugiki/koutai")
use("tsugiki/nagare", %i[after fail_with missing trap tried])

use(
  "yuketsu/miyaku",
  %i[
    LAYERS
    as_result
    clock_apart
    clock_set
    failure
    made
    merged
    pass_time
    perform
    provider
    rested_for
    turn_clock
  ]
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
FOREVER = 4_611_686_018_427_387_904
NAMED = cell(0)
WHO = cell(1)
FORKS = cell(1)

@doc """
TURNS: the tasks of the running program, by its own clock in nanoseconds.
"""
TURNS = {
  **tsugiki::koutai::turns(() -> turn_clock, (ns) -> pass_time(ns)),
  tick: 1_000_000
}

@doc """
patient: the real nanoseconds a wait for the outside may last before it is taken to have no end; nil waits as long as it takes.
"""
def patient(ns)
  tsugiki::koutai::patient_for(TURNS, ns)
end

@doc """
on_their_own: whether Blood's own library runs the tasks: then they tell the time by a clock of their own, as its fibers do.
"""
def on_their_own(on)
  clock_apart(on)
  cell_put(OWN, on)
  if on
    tsugiki::koutai::stops_anywhere(TURNS)
  else
    tsugiki::koutai::stopping(TURNS, (_w) -> false)
  end
end

OWN = cell(false)

@doc """
held_cells: the cells that hold where the tasks of a run are.
"""
def held_cells()
  append(
    [HERE, WHO, FORKS, FIBERS, ENDED, WATCHES, SLOTS, ROOMS, LOOKS],
    tsugiki::koutai::cells_of(TURNS)
  )
end

@doc """
alone: the tasks and the waits of a copy of the program, which has only the one that made it.
"""
def alone()
  tsugiki::koutai::emptied(TURNS)
end

@doc """
by_itself?: whether only the main program runs: no task was left behind, and none has its turn.
"""
def by_itself?()
  tsugiki::koutai::alone?(TURNS) and tsugiki::koutai::own_id(TURNS).nil?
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

@doc """
raced_on: `race` and `race_ok` where Blood's own library runs the arms: `run` takes functions, and the one that answers true ends the others.

    raced_on(false, [() -> 1, () -> 2], (arms) -> map((a) -> a(), arms)) #=> 1
"""
def raced_on(ok, arms, run)
  won = cell(nil)
  lost = cell(nil)
  run(
    map(
      fn(i)
        fn()
          r = as_result(arms[i])
          first? = cell_get(won).nil? and (not ok or r.v == "Ok")
          if first?
            cell_put(won, r)
          elsif r.v != "Ok" and (cell_get(lost).nil? or i < cell_get(lost).at)
            cell_put(lost, {at: i, r:})
          end
          first?
        end
      end,
      range(length(arms))
    )
  )
  opened_up(cell_get(won) or cell_get(lost).r)
end

@doc """
all_on: `all` where Blood's own library runs the arms. Of the arms that failed, one that did so before the others were told to stop is the failure of the whole, and `Cancelled` only when no other failed.
"""
def all_on(arms, run, over)
  rows = cell([])
  run(
    map(
      fn(i)
        fn()
          r = as_result(arms[i])
          late = over()
          cell_put(rows, append(cell_get(rows), [{at: i, late:, r:}]))
          r.v != "Ok"
        end
      end,
      range(length(arms))
    )
  )
  lost = sort_by(rank_of, filter((x) -> x.r.v != "Ok", cell_get(rows)))
  if lost != []
    opened_up(first(lost).r)
  end
  map((x) -> opened_up(x.r), sort_by((x) -> x.at, cell_get(rows)))
end

def rank_of(x)
  late = if x.late
    2_000_000
  else
    0
  end
  told = if x.r.p[0][:s] == "std.tasks.Cancelled"
    1_000_000
  else
    0
  end
  late + told + x.at
end

@doc """
timed_on: `with_timeout` where Blood's own library runs the body beside a wait for the time: whoever ends first says how it went.
"""
def timed_on(ns, body, late, run, elapsed)
  if ns <= 0
    fail_with(late)
  end
  won = cell(nil)
  claimed = fn(r)
    first? = cell_get(won).nil?
    if first?
      cell_put(won, r)
    end
    first?
  end
  run([() -> claimed(as_result(body)), () -> elapsed(ns) and claimed(:late)])
  if cell_get(won) == :late
    fail_with(late)
  else
    opened_up(cell_get(won))
  end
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

@doc """
shielded: a body that no end of a scope around it reaches, as Blood runs what `defer` keeps for the end. A scope opened in it is heard as always, and a task of it still belongs to the scope around.

    shielded(() -> 1) #=> 1
"""
def shielded(body)
  here = cell_get(HERE)
  if here.parent.nil?
    body()
  else
    cell_put(
      HERE,
      {**opened(nil), behind: here, parent: nil, tasks: here.tasks}
    )
    after(body, () -> cell_put(HERE, here))
  end
end

@doc """
open_scope: the scope the program is in, which a shield leaves as it is.
"""
def open_scope()
  here = cell_get(HERE)
  here[:behind] or here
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
  scope = opened(turn_clock + ns)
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
  t = begun(scope, body)
  cell_put(scope.tasks, append(cell_get(scope.tasks), [t]))
  t
end

@doc """
start: a task in the queue, which stops in the middle where Blood's own library runs the tasks, and holds the stack while it waits where it does not.
"""
def start(who, go)
  if cell_get(OWN)
    tsugiki::koutai::carried(TURNS, who, go)
  else
    tsugiki::koutai::started(
      TURNS,
      who,
      fn(_signal)
        go()
        [:ended, nil]
      end
    )
  end
end

def begun(scope, body)
  who = cell_get(FORKS) + 1
  cell_put(FORKS, who)
  out = cell(nil)
  state = cell(:waiting)
  turn = start(who, () -> cell_put(out, as_result(body)))
  cell_put(
    turn.kept,
    {here: cell(scope), layers: cell(cell_get(LAYERS)), state:}
  )
  {out:, scope:, state:, turn:, who:}
end

@doc """
FIBERS: the threads that Blood's own task library started and that have not ended, by number.
"""
FIBERS = cell({})

@doc """
ENDED: the numbers of the threads that ended, the last one first, which the next threads take over.
"""
ENDED = cell([])

LIFE = 16_777_216

@doc """
next_number: the number of a new thread: the place of one that ended, in its next life, or a new place. Blood keeps the life above the lowest 24 bits.
"""
def next_number()
  free = cell_get(ENDED)
  if free == []
    cell_get(FORKS) + 1
  else
    cell_put(ENDED, rest(free))
    first(free) + LIFE
  end
end

@doc """
fiber: a thread of Blood's own task library, which keeps no scope of its own, and its number.
"""
def fiber(body)
  who = next_number
  t = begun(
    ROOT,
    fn()
      body()
      cell_put(FIBERS, dissoc(cell_get(FIBERS), to_s(who)))
      cell_put(ENDED, cons(who, cell_get(ENDED)))
    end
  )
  cell_put(FIBERS, assoc(cell_get(FIBERS), to_s(who), t))
  who
end

def fiber_joined(who)
  t = get(cell_get(FIBERS), to_s(who))
  if t != nil
    ended_turn(t)
  end
end

def fiber_slept(ns)
  if ns == 0
    pump
  else
    settle(waiter(() -> false, ns, nil, nil))
  end
end

@doc """
own_place: a turn of a task, with the place of the caller kept beside it.
"""
def own_place(turn, go)
  p = cell_get(turn.kept)
  held = cell_get(HERE)
  caller = cell_get(WHO)
  layers = cell_get(LAYERS)
  cell_put(HERE, cell_get(p.here))
  cell_put(LAYERS, cell_get(p.layers))
  cell_put(WHO, turn.id)
  cell_put(p.state, :running)
  r = after(
    go,
    fn()
      cell_put(p.here, cell_get(HERE))
      cell_put(p.layers, cell_get(LAYERS))
      cell_put(HERE, held)
      cell_put(LAYERS, layers)
      cell_put(WHO, caller)
      cell_put(p.state, :done)
    end
  )
  if r[0] == :gave
    cell_put(p.state, :parked)
  end
  r
end

tsugiki::koutai::changing_hands(TURNS, own_place)

@doc """
waiter: what somebody waits for: `ready` says it came, `rest` waits for the outside, and `ends` is the scope whose end stops the wait.
"""
def waiter(ready, ns, rest, ends)
  scope = cell_get(HERE)
  until = if ns != nil and ns < FOREVER
    turn_clock + ns
  end
  until = if ends != nil and (until.nil? or ends.deadline < until)
    ends.deadline
  else
    until
  end
  w = if rest.nil?
    tsugiki::koutai::waiting(ready, until, false)
  else
    tsugiki::koutai::resting(
      () -> ready() or cancelled?(scope),
      until,
      (ms) -> rested_for(rest, ms)
    )
  end
  {**w, ends:, scope:}
end

@doc """
settle: a wait brought to its end, while the other tasks run.
"""
def settle(w)
  tsugiki::koutai::held_up(TURNS, w)
rescue :guest_stuck as e
  trap("deadlock: #{e.message}")
rescue :guest_tangled as e
  missing(e.message)
end

@doc """
overdue: a wait that stopped because a scope around it came to its end: the scope is late, and all in it are told.
"""
def overdue(w)
  if w.ends != nil and turn_clock >= w.ends.deadline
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
    tsugiki::koutai::given(TURNS, t.turn)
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
  tsugiki::koutai::give_way(TURNS)
rescue :guest_stuck as e
  trap("deadlock: #{e.message}")
end

@doc """
idle: no task waits and no scope is open, as when a program starts.
"""
def idle()
  tsugiki::koutai::emptied(TURNS)
  cell_put(HERE, ROOT)
  cell_put(WHO, 1)
  cell_put(FORKS, 1)
  cell_put(FIBERS, {})
  cell_put(ENDED, [])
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
    pump_all(length(cell_get(TURNS.bodies)) + 1)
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
    turn_clock
  elsif name == "turn_fork"
    fork(a)
  elsif name == "turn_fiber"
    fiber(a)
  elsif name == "turn_fiber_join"
    fiber_joined(a)
    nil
  elsif name == "turn_fiber_sleep"
    fiber_slept(a)
    nil
  elsif name == "turn_join"
    joined(a)
  elsif name == "turn_ended"
    cell_get(a.state) == :done
  elsif name == "turn_done"
    if cell_get(a.state) == :waiting
      tsugiki::koutai::given(TURNS, a.turn)
    elsif cell_get(a.state) == :parked
      pump
    end
    cell_get(a.state) == :done
  elsif name == "turn_cancel"
    cancel(a)
  elsif name == "turn_cancel_task"
    cancel(a.scope)
  elsif name == "turn_scope"
    open_scope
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
  if n > MANY_LOOKS and not tsugiki::koutai::asked?(TURNS)
    pump
    if cell_get(READS) % MANY_LOOKS == 0 and tsugiki::koutai::tangled?(TURNS)
      missing(tsugiki::koutai::TANGLED)
    end
  end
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
    made("std.tasks.CancelToken", "", 0, ["scope"], [open_scope])
  else
    perform(service, op, args, spare, base)
  end
end

@doc """
performed_on: an operation of a service, where Blood's own library runs the tasks: the job of a fork sees the services that hold where it is written.
"""
def performed_on(service, op, args, spare, base)
  if service == "std.tasks.Tasks" and op == "fork"
    job = args[1]
    held = cell_get(LAYERS)
    inside = fn()
      own = cell_get(LAYERS)
      cell_put(LAYERS, held)
      after(job, () -> cell_put(LAYERS, own))
    end
    perform(service, op, [args[0], inside], spare, base)
  else
    perform(service, op, args, spare, base)
  end
end

test "the first arm to succeed is the answer, and the failure of the first arm when none does"
  run = (arms) -> map((a) -> a(), arms)
  gone = (x) -> () -> raise(:guest_fail, "x", {data: x})
  assert raced_on(false, [() -> 1, () -> 2], run) == 1
  assert raced_on(true, [gone(3), () -> 2], run) == 2
  assert raised(() -> raced_on(true, [gone(3), gone(4)], run)) == :guest_fail
  assert all_on([() -> 1, () -> 2], run, () -> false) == [1, 2]
  assert raised(() -> all_on([() -> 1, gone(4)], run, () -> false)) ==
    :guest_fail
end

test "a body has its time, and whoever ends first says how it went"
  run = (arms) -> reduce((done, a) -> done or a(), false, arms)
  spent = (_ns) -> true
  assert timed_on(5, () -> 8, {s: "late"}, run, spent) == 8
  assert raised(() -> timed_on(0, () -> 8, {s: "late"}, run, spent)) ==
    :guest_fail
  slow = (arms) -> run(drop(1, arms))
  assert raised(() -> timed_on(5, () -> 8, {s: "late"}, slow, spent)) ==
    :guest_fail
end

test "a thread a library started has a number, is waited for once, and sees the services of its place"
  idle
  seen = cell([])
  say = (x) -> cell_put(seen, append(cell_get(seen), [x]))
  n = turn_word("turn_fiber", [() -> say(:ran)])
  assert n == 2
  turn_word("turn_fiber_sleep", [0])
  assert cell_get(seen) == [:ran]
  turn_word("turn_fiber_join", [n])
  turn_word("turn_fiber_join", [n])
  assert turn_word("turn_fiber", [() -> nil]) == n + 16_777_216
  on_their_own(true)
  before = turn_word("turn_now", [])
  turn_word("turn_fiber_sleep", [500])
  assert turn_word("turn_now", []) == before + 500
  on_their_own(false)
  held = cell_get(LAYERS)
  jobs = cell(nil)
  tasks = provider(
    ["std.tasks.Tasks"],
    [["fork", (_f, job) -> cell_put(jobs, job)]],
    false,
    []
  )
  cell_put(LAYERS, [tasks])
  performed_on(
    "std.tasks.Tasks",
    "fork",
    [nil, () -> say(length(cell_get(LAYERS)))],
    nil,
    nil
  )
  cell_put(LAYERS, held)
  job = cell_get(jobs)
  job()
  assert cell_get(seen) == [:ran, 1]
  assert cell_get(LAYERS) == held
end

@doc """
rally: a ball hit back each time it comes, `left` times; for the test below.
"""
def rally(ball, mine, left)
  if left > 0
    turn_word("turn_ever", [() -> cell_get(ball) % 2 == mine])
    cell_put(ball, cell_get(ball) + 1)
    rally(ball, mine, left - 1)
  end
end

test "two tasks that wait for each other in turn both end where the library runs its own"
  idle
  on_their_own(true)
  ball = cell(0)
  a = turn_word("turn_fiber", [() -> rally(ball, 0, 3)])
  b = turn_word("turn_fiber", [() -> rally(ball, 1, 3)])
  turn_word("turn_fiber_join", [a])
  turn_word("turn_fiber_join", [b])
  assert cell_get(ball) == 6
  on_their_own(false)
  idle
end

test "a task that spins on top of the wait it blocks is refused by name"
  patient(1_000_000)
  under = waiter(() -> false, nil, nil, nil)
  said = tsugiki::koutai::over(
    TURNS,
    under,
    () -> map((_i) -> looked, range(2_000_000))
  ) rescue
    :refused
  patient(nil)
  assert said == :refused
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
  patient(1)
  gone = waited_outside(() -> false, (_ms) -> sleep(1)) rescue :gone
  patient(nil)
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
  idle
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

test "what a defer keeps for the end does not hear the scope around it"
  heard = cell([])
  hear = fn()
    cell_put(heard, append(cell_get(heard), [turn_word("turn_state", [])]))
  end
  scoped(
    fn()
      cancel(open_scope)
      shielded(
        fn()
          hear()
          assert not sleep_here(5)
          scoped(
            fn()
              hear()
              cancel(open_scope)
              assert sleep_here(5)
              shielded(hear)
            end
          )
          assert cancelled?(open_scope)
        end
      )
      hear()
    end
  )
  assert cell_get(heard) == [0, 1, 0, 2]
  assert raised(() -> scoped(() -> shielded(() -> fail_with(1)))) == :guest_fail
  assert cell_get(HERE).parent.nil?
end
