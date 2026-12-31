@moduledoc """
haken (派遣, sending workers out): the programs a guest starts and does not wait for. Each runs beside this one, its three streams joined to the guest's open numbers, until the guest asks how it ended.

    ended_of(1) #=> nil
"""

use("moji", [:after_first])
use("tsugiki/nagare", %i[exit_with missing trap])

use(
  "tsugiki/yado",
  %i[
    carried
    carry
    doubled
    heard_from
    held
    piped
    sent
    setting
    shut
    told_to
    why_of
  ]
)

COPIES = 10_000_000
ABORTED = 6

NOT_THERE = 11

NOT_ALLOWED = 10

SENT = cell([])
KNOWN = cell([])
MADE = cell(COPIES)
NO_CHILD = 3

@doc """
sent_out: start a program and answer at once: why it did not start, or 0, and its number. `ends` are the open numbers its input, output and errors are joined to; 1 and 2 are this program's own, and nil is an empty place. `env` is all the variables it sees.

    sent_out("/nowhere/at/all", [], {dir: "", env: [], ends: [nil, nil, nil]})[0] #=> 2
"""
def sent_out(program, args, how)
  [input, output, errors] = how.ends
  merged = output != nil and output == errors
  c = exec_open(
    {
      dir: if how.dir != ""
        how.dir
      end,
      alone: true,
      env: how.env,
      merged:
    },
    found_here(program),
    *args
  )
  cell_put(SENT, append(cell_get(SENT), [{pid: c.pid, child: c.child}]))
  cell_put(KNOWN, cons(c.pid, cell_get(KNOWN)))
  carried(c.stdin, own(input), :to)
  carried(c.stdout, own(output), :from)
  if not merged
    carried(c.stderr, own(errors), :from)
  end
  [0, c.pid]
rescue :native_fn as e
  [why_of(e.message), 0]
end

KEEPERS = %w[/bin /usr/bin]

@doc """
found_here: where a program is on this machine. A bare name is looked for in the guest's `PATH`, as C's `posix_spawnp` does, whatever variables the program itself is given. A path in `/bin` or `/usr/bin` that this machine does not have goes by its name, for a machine that keeps its programs elsewhere.

    found_here("/nowhere/at/all") #=> "/nowhere/at/all"
"""
def found_here(program)
  here = path_dirname(program)
  if contains?(program, "/") and
      (path_exists(program) or not member?(here, KEEPERS))
    program
  else
    name = path_basename(program)
    dir = find(
      split(setting("PATH")[1], ":"),
      (d) -> d != "" and path_exists("#{d}/#{name}")
    )
    if dir.nil?
      program
    else
      "#{dir}/#{name}"
    end
  end
end

def own(fd)
  if fd.nil? or held(fd).nil?
    fd
  else
    doubled(fd)
  end
end

@doc """
ended_of: how a program that was sent out ended: `:running` while it does, nil when there is none, else its number, its status and the signal that ended it. A number below zero but -1 names the group a program leads, and -1 any program. What it said has arrived by then.
"""
def ended_of(which)
  carry
  mine = filter((r) -> which == -1 or r.pid == abs_of(which), cell_get(SENT))
  if length(mine) == 0
    nil
  else
    row = find(mine, (r) -> end_of(r) != nil)
    if row.nil?
      :running
    else
      carry
      end_ = end_of(row)
      {pid: row.pid, status: end_.status, signal: end_.signal}
    end
  end
end

def end_of(r)
  r[:ended] or exec_ended(r.child)
end

@doc """
copied: the number of a copy of the guest that has already run. C's `fork` answers twice, once in each program. Here the whole state of the guest is a value, so the copy runs first, on the state it was given, and then every cell of `cells` is put back. What it wrote into a pipe or a file stays, as it does on a machine. A copy that waits for the program it was copied from is refused by name.
"""
def copied(cells, body)
  pid = cell_get(MADE) + 1
  cell_put(MADE, pid)
  was = map(cell_get, cells)
  earlier = cell_get(SENT)
  cell_put(SENT, [])
  ended = tsugiki::nagare::after(
    () -> tsugiki::yado::lent_to(() -> last_of(body)),
    fn()
      map((i) -> cell_put(cells[i], was[i]), range(length(cells)))
      cell_put(SENT, earlier)
    end
  )
  cell_put(SENT, append(earlier, [{pid:, child: nil, ended:}]))
  pid
end

def last_of(body)
  body()
  missing("a copy of the program that goes on past the block it was made in")
rescue :guest_exit as e
  {status: bit_and(e.data, 255), signal: nil}
rescue :guest_trap, :guest_assert as e
  if contains?(e.message, "deadlock")
    missing("a copy that waits for the program it was copied from")
  end
  report = text_bytes("trap: #{e.message}#{line_break}")
  if held(2).nil?
    sent(2, report)
  else
    told_to(2, report)
  end
  {status: -1, signal: signal_in(e.message)}
end

@doc """
signal_in: the signal a trap ends a program with: the one it names, a page fault for a place in no block or one that is shut, else an abort.

    signal_in("8 bytes at 0 are in no block") #=> 11
"""
def signal_in(message)
  if contains?(message, "ended on signal ")
    to_int!(after_first(message, "ended on signal "))
  elsif ends_with?(message, "are in no block")
    NOT_THERE
  elsif ends_with?(message, "are shut") or
      ends_with?(message, "may not be written")
    NOT_ALLOWED
  else
    ABORTED
  end
end

def abs_of(n)
  if n < 0
    -n
  else
    n
  end
end

@doc """
let_go: the guest has heard how a program ended, so its number is free.
"""
def let_go(pid)
  cell_put(SENT, filter((r) -> r.pid != pid, cell_get(SENT)))
end

@doc """
told_off: send a signal to a program that was sent out, to one that it started itself, or to the group it leads when the number is below zero: 0, why not, or nil for a program that is somebody else's. A program that ended and that nobody has asked about still takes a signal.
"""
def told_off(which, sign)
  pid = abs_of(which)
  here = find(cell_get(SENT), (r) -> r.pid == pid)
  if not member?(pid, cell_get(KNOWN))
    told_beneath(which, sign)
  elsif here != nil and end_of(here) != nil and which > 0
    0
  elsif which > 0 and here.nil?
    NO_CHILD
  elsif exec_ok?("sh", "-c", "kill -#{sign} -- #{which}")
    0
  elsif here != nil
    0
  else
    NO_CHILD
  end
end

def told_beneath(pid, sign)
  r = exec_capture("ps", "-o", "pgid=", "-p", to_s(pid))
  group = trim(r.stdout)
  if pid < 2
    nil
  elsif group == ""
    NO_CHILD
  elsif not member?(to_int!(group), cell_get(KNOWN))
    nil
  elsif exec_ok?("sh", "-c", "kill -#{sign} -- #{pid}")
    0
  else
    NO_CHILD
  end
end

test "a copy of the program runs on a state of its own, and its end is asked for by its number", {
  kind: :integration,
  allow: %i[network process]
}
  [out, out_in] = piped
  state = cell(1)
  pid = copied(
    [state],
    fn()
      cell_put(state, 2)
      told_to(out_in, [7])
      shut(out)
      exit_with(263)
    end
  )
  assert cell_get(state) == 1
  assert ended_of(pid) == {pid:, status: 7, signal: nil}
  assert ended_of(-1).pid == pid
  let_go(pid)
  assert ended_of(pid).nil?
  assert heard_from(out, 8) == [0, [7]]
  assert shut(out_in) == 0
  assert heard_from(out, 8) == [0, []]
  shut(out)
  trapped = copied([], () -> trap("the program ended on signal 9"))
  assert ended_of(trapped).signal == 9
  assert ended_of(copied([], () -> trap("overflow"))).signal == ABORTED
  assert (copied([], () -> nil) rescue nil).nil?
end

test "a program that a sent one started takes a signal, and a stranger does not", {
  kind: :integration,
  allow: %i[network process]
}
  [out, out_in] = piped
  r = sent_out(
    "sh",
    ["-c", "while :; do :; done & echo $!; wait"],
    {dir: "", env: [], ends: [nil, out_in, nil]}
  )
  tsugiki::yado::rested(out, false, 5000)
  mine = to_int!(trim(exec_capture("sh", "-c", "echo $PPID").stdout))
  below = to_int!(trim(bytes_text(heard_from(out, 32)[1])))
  assert told_off(below, 0) == 0
  assert told_off(below, 9) == 0
  assert told_off(mine, 0).nil?
  assert until_ended(r[1], 500) != :running
  assert told_off(99_999_999, 0) == NO_CHILD
  let_go(r[1])
  map(shut, [out, out_in])
end

test "a program is sent out, answers while it runs, and is told to stop", {
  kind: :integration,
  allow: %i[network process]
}
  [ask, ask_in] = piped
  [out, out_in] = piped
  r = sent_out("cat", [], {dir: "", env: [], ends: [ask, out_in, nil]})
  assert r[0] == 0
  assert ended_of(r[1]) == :running
  assert told_off(1, 0).nil?
  assert told_off(r[1], 0) == 0
  assert told_off(-r[1], 15) == 0
  assert until_ended(r[1], 500).signal == 15
  let_go(r[1])
  assert ended_of(r[1]).nil?
  assert told_off(r[1], 0) == NO_CHILD
  map(shut, [ask, ask_in, out_in])
  assert heard_from(out, 8) == [0, []]
end

def until_ended(pid, left)
  r = ended_of(pid)
  if r != :running or left == 0
    r
  else
    exec_ok?("sleep", "0.02")
    until_ended(pid, left - 1)
  end
end

test "a trap on memory ends a program as a page fault does"
  assert signal_in("8 bytes at 0 are in no block") == NOT_THERE
  assert signal_in("1 bytes at 4096 are shut") == NOT_ALLOWED
  assert signal_in("1 bytes at 4096 may not be written") == NOT_ALLOWED
  assert signal_in("the program ended on signal 9") == 9
  assert signal_in("assert") == ABORTED
end
