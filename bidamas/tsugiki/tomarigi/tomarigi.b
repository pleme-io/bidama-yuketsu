@moduledoc """
tomarigi (止まり木, a perch): a body of a guest program that stops in the middle, gives a value, and goes on later from there. A generator, an `async` function and an effect handler are all this one thing.

A body is a tree of steps. A part that never stops is one `act`, an ordinary function that runs at full speed; only the statements around a stop are steps of their own. The place where a body stopped is a list of frames, so it may wait inside any number of loops and handlers and holds no stack of blue.

    resume(walk(give(() -> 7, (_v) -> nil)), [:go, nil]) #=> [:gave, 7]
"""

use("kyohi", [:raised])
use("retsu", %i[first rest])
use("tsugiki/nagare")

@doc """
PASSING: the faults no handler and no cleanup of a guest sees.
"""
PASSING = %i[guest_trap guest_missing guest_exit]

@doc """
act: a step that never stops.
"""
def act(f)
  {k: :act, f:}
end

@doc """
give: stop here with the value of `f`; `into` takes what the caller sends when the body goes on.
"""
def give(f, into)
  {k: :give, f:, into:}
end

@doc """
lend: let `inner` answer until it ends, as `yield from` and `await` do; `into` takes the value it ends with. `inner` is a function from a signal to what `resume` answers.
"""
def lend(inner, into)
  {k: :lend, inner:, into:}
end

@doc """
leave_with: end the body with the value of `f`.
"""
def leave_with(f)
  {k: :leave, f:}
end

def every(steps)
  {k: :every, steps:}
end

def choice(holds, yes, no)
  {k: :choice, holds:, yes:, no:}
end

@doc """
repeat: a loop; `other` runs when it ends by its test and not by a break.
"""
def repeat(holds, body, other)
  {k: :repeat, holds:, body:, other:}
end

@doc """
attempt: a body with its handlers. `caught` answers the step for a fault, or nil when the fault is not its own; `other` runs when nothing failed; `last` runs always. Both may be nil.
"""
def attempt(body, caught, other, last)
  {k: :attempt, body:, caught:, other:, last:}
end

@doc """
walk: a body ready to start.

    ended?(walk(every([]))) #=> false
"""
def walk(step)
  {frames: cell([{k: :step, step:}]), state: cell(:new)}
end

def ended?(w)
  cell_get(w.state) == :ended
end

def state_of(w)
  cell_get(w.state)
end

@doc """
resume: go on until the next stop: `[:gave, value]`, or `[:ended, value]` when the body is over. The signal is `[:go, value]` or `[:raise, fault]`, which the body meets where it stopped. A fault the body does not catch is raised here, and the body is over.
"""
def resume(w, signal)
  held = cell_get(w.state)
  if held == :running
    raise(:guest_walking, "the body is already running")
  elsif held == :ended
    if signal[0] == :raise
      raise(signal[1])
    else
      [:ended, nil]
    end
  else
    cell_put(w.state, :running)
    r = begin
      run(cell_get(w.frames), signal)
    rescue e
      over(w)
      raise(e)
    end
    if r[0] == :gave
      cell_put(w.frames, r[2])
      cell_put(w.state, :waiting)
      [:gave, r[1]]
    else
      over(w)
      r
    end
  end
end

def over(w)
  cell_put(w.frames, [])
  cell_put(w.state, :ended)
end

@doc """
run: take frames off until one of them stops the body or none is left. The signal is `[:go, v]`, `[:raise, fault]`, `[:leave, v]`, `[:stop, fault]` or `[:again, fault]`.
"""
def run(frames, signal)
  if frames == []
    outside(signal)
  else
    top = first(frames)
    under = rest(frames)
    if signal[0] == :go
      forward(top, under, signal[1])
    else
      unwound(top, under, signal)
    end
  end
end

def outside(signal)
  s = signal[0]
  if s == :go
    [:ended, nil]
  elsif s == :leave
    [:ended, signal[1]]
  else
    raise(signal[1])
  end
end

def forward(top, under, v)
  k = top.k
  if k == :step
    perform(top.step, under)
  elsif k == :rest
    run(steps_on(top.steps, under), [:go, nil])
  elsif k == :loop
    turn_of(top.node, under)
  elsif k == :taking
    into = top.into
    run(under, felt(() -> into(v)))
  elsif k == :lending
    lent(top, under, [:go, v])
  elsif k == :guard
    other = top.node.other
    last = lasting(top.node.last, under)
    if other.nil?
      run(last, [:go, nil])
    else
      perform(other, last)
    end
  elsif k == :last
    perform(top.step, under)
  else
    run(under, top.signal)
  end
end

@doc """
unwound: what a frame does with a signal that is not `:go`.
"""
def unwound(top, under, signal)
  k = top.k
  s = signal[0]
  if k == :loop and s == :stop
    run(under, [:go, nil])
  elsif k == :loop and s == :again
    turn_of(top.node, under)
  elsif k == :lending and s == :raise
    lent(top, under, signal)
  elsif k == :guard
    last = lasting(top.node.last, under)
    if s == :raise
      caught = top.node.caught
      answer = felt(() -> caught(signal[1]))
      if answer[0] != :go
        run(last, answer)
      elsif answer[1].nil?
        run(last, signal)
      else
        perform(answer[1], last)
      end
    else
      run(last, signal)
    end
  elsif k == :last
    perform(top.step, cons({k: :owing, signal:}, under))
  else
    run(under, signal)
  end
end

def lasting(last, under)
  if last.nil?
    under
  else
    cons({k: :last, step: last}, under)
  end
end

def steps_on(steps, under)
  if steps == []
    under
  else
    cons(
      {k: :step, step: first(steps)},
      cons({k: :rest, steps: rest(steps)}, under)
    )
  end
end

def perform(step, under)
  k = step.k
  if k == :act
    f = step.f
    run(under, felt(f))
  elsif k == :give
    f = step.f
    r = felt(f)
    if r[0] == :go
      [:gave, r[1], cons({k: :taking, into: step.into}, under)]
    else
      run(under, r)
    end
  elsif k == :lend
    lent({k: :lending, inner: step.inner, into: step.into}, under, [:go, nil])
  elsif k == :leave
    f = step.f
    r = felt(f)
    run(
      under,
      if r[0] == :go
        [:leave, r[1]]
      else
        r
      end
    )
  elsif k == :every
    run(steps_on(step.steps, under), [:go, nil])
  elsif k == :choice
    holds = step.holds
    r = felt(holds)
    if r[0] != :go
      run(under, r)
    elsif r[1]
      perform(step.yes, under)
    else
      perform(step.no, under)
    end
  elsif k == :repeat
    turn_of(step, under)
  else
    perform(step.body, cons({k: :guard, node: step}, under))
  end
end

def turn_of(node, under)
  holds = node.holds
  r = felt(holds)
  if r[0] != :go
    run(under, r)
  elsif r[1]
    perform(node.body, cons({k: :loop, node:}, under))
  elsif node.other.nil?
    run(under, [:go, nil])
  else
    perform(node.other, under)
  end
end

def lent(top, under, signal)
  inner = top.inner
  r = felt(() -> inner(signal))
  if r[0] != :go
    run(under, r)
  elsif r[1][0] == :gave
    [:gave, r[1][1], cons(top, under)]
  else
    into = top.into
    run(under, felt(() -> into(r[1][1])))
  end
end

@doc """
felt: what running `f` signals. A return, a break or a continue of `tsugiki/nagare` inside an `act` moves the body around it; a trap goes straight out.
"""
def felt(f)
  [:go, f()]
rescue e
  signal_of(e)
end

def signal_of(e)
  k = e.kind
  if k == :guest_return
    [:leave, e.data]
  elsif k == :guest_break
    [:stop, e]
  elsif k == :guest_continue
    [:again, e]
  elsif member?(k, PASSING)
    raise(e)
  else
    [:raise, e]
  end
end

@doc """
gathered: everything a body gives until it ends, for a guest's `for` over it.

    gathered(walk(every([give(() -> 1, (_v) -> nil), give(() -> 2, (_v) -> nil)]))) #=> [1, 2]
"""
def gathered(w)
  gathering(w, [])
end

def gathering(w, acc)
  r = resume(w, [:go, nil])
  if r[0] == :gave
    gathering(w, cons(r[1], acc))
  else
    reverse(acc)
  end
end

def told(xs)
  every(map((x) -> give(() -> x, (_v) -> nil), xs))
end

def under_ten(i, step)
  repeat(() -> cell_get(i) < 10, step, told([:over]))
end

def bump(i)
  act(() -> cell_put(i, cell_get(i) + 1))
end

test "a body goes on where it stopped, with what it was sent"
  got = cell([])
  keep = (v) -> cell_put(got, append(cell_get(got), [v]))
  w = walk(
    every([give(() -> 1, keep), give(() -> 2, keep), leave_with(() -> 3)])
  )
  assert resume(w, [:go, nil]) == [:gave, 1]
  assert resume(w, %i[go a]) == [:gave, 2]
  assert resume(w, %i[go b]) == [:ended, 3]
  assert cell_get(got) == %i[a b]
  assert resume(w, [:go, nil]) == [:ended, nil]
end

test "a loop with stops in it breaks and continues from inside an ordinary step"
  i = cell(0)
  body = every(
    [
      bump(i),
      act(
        fn()
          if cell_get(i) % 2 == 0
            tsugiki::nagare::again
          elsif cell_get(i) == 7
            tsugiki::nagare::stop(nil)
          end
        end
      ),
      give(() -> cell_get(i), (_v) -> nil)
    ]
  )
  assert gathered(walk(under_ten(i, body))) == [1, 3, 5]
end

test "the other branch of a loop runs when its test ends it"
  i = cell(8)
  assert gathered(walk(under_ten(i, bump(i)))) == [:over]
end

test "a fault sent into a body is caught where it stopped, and the cleanup runs once"
  said = cell([])
  note = (x) -> act(() -> cell_put(said, cons(x, cell_get(said))))
  w = walk(
    every(
      [
        attempt(
          told([1, 2]),
          fn(e)
            if e.kind == :oops
              told([:caught])
            end
          end,
          note(:other),
          note(:last)
        ),
        told([:after])
      ]
    )
  )
  assert resume(w, [:go, nil]) == [:gave, 1]
  fault = felt(() -> raise(:oops, "x"))[1]
  assert resume(w, [:raise, fault]) == %i[gave caught]
  assert gathered(w) == [:after]
  assert cell_get(said) == [:last]
end

test "a fault nobody catches runs the cleanup, leaves, and ends the body"
  said = cell([])
  w = walk(
    attempt(
      act(() -> raise(:oops, "x")),
      (_e) -> nil,
      nil,
      act(() -> cell_put(said, [:last]))
    )
  )
  assert raised(() -> resume(w, [:go, nil])) == :oops
  assert cell_get(said) == [:last]
  assert ended?(w)
end

test "a cleanup that stops still owes the return it interrupted"
  w = walk(attempt(leave_with(() -> 9), (_e) -> nil, nil, told([:closing])))
  assert resume(w, [:go, nil]) == %i[gave closing]
  assert resume(w, [:go, nil]) == [:ended, 9]
end

test "a lent body answers for the outer one, and gives it its last value"
  got = cell(nil)
  inner = walk(every([told([1, 2]), leave_with(() -> :end)]))
  w = walk(
    every([lend((s) -> resume(inner, s), (v) -> cell_put(got, v)), told([3])])
  )
  assert gathered(w) == [1, 2, 3]
  assert cell_get(got) == :end
end

test "a trap passes every handler and every cleanup"
  said = cell([])
  w = walk(
    attempt(
      act(() -> tsugiki::nagare::trap("bad")),
      (_e) -> told([:caught]),
      nil,
      act(() -> cell_put(said, [:last]))
    )
  )
  assert raised(() -> resume(w, [:go, nil])) == :guest_trap
  assert cell_get(said) == []
end

test "a body cannot resume itself"
  held = cell(nil)
  w = walk(act(() -> resume(cell_get(held), [:go, nil])))
  cell_put(held, w)
  assert raised(() -> resume(w, [:go, nil])) == :guest_walking
end

test "a long loop with stops holds no stack"
  i = cell(0)
  w = walk(
    repeat(
      () -> cell_get(i) < 20000,
      every([bump(i), give(() -> cell_get(i), (_v) -> nil)]),
      nil
    )
  )
  assert length(gathered(w)) == 20000
end
