@moduledoc """
madoguchi (窓口, the counter where calls arrive): the C library by its own names. A Blood program may declare its own service over `pipe` or `kevent64`, so the C name says what is meant. Each name comes down to blue's own words for the machine.

    c_word("labs")(-3) #=> 3
"""

use("kazu", %i[abs min sum])
use("moji", %i[after_first before_first])
use("retsu", [:first])
use("tsugiki/haken")
use("tsugiki/mihari")
use("tsugiki/nagare", %i[fail_with missing trap])

use(
  "tsugiki/yado",
  %i[
    LATER
    SELF
    cut_to
    ended?
    heard_from
    held
    opened
    patient
    patient?
    piped
    rested
    shut
    sought
    told_to
  ]
)

use("yuketsu/junban", [:waited_outside])
use("yuketsu/miyaku", [:made])

EAGAIN = 35
ECANCELED = 89

def c_failed(code)
  fail_with(
    made(
      "std.os.Errno",
      nil,
      0,
      ["code"],
      [
        if code == LATER
          EAGAIN
        else
          code
        end
      ]
    )
  )
end

def c_ready(fd, out)
  if patient?(fd) and
      waited_outside(() -> rested(fd, out, 0), (ms) -> rested(fd, out, ms)) != 0
    c_failed(ECANCELED)
  end
end

@doc """
c_word: a function of the C library by its C name, or nil. A Blood program may declare its own service over any of them, so the name in C says what is meant, not the service.

    c_word("labs")(-3) #=> 3
"""
def c_word(name)
  if starts_with?(name, "-")
    f = c_word(drop_first(name))
    if f != nil
      (*xs) -> quiet(f, xs)
    end
  else
    stream_word(name) or
      signal_word(name) or
      child_word(name) or
      machine_word(name)
  end
end

@doc """
quiet: a C word whose declaration does not say it fails: it answers -1.
"""
def quiet(f, xs)
  f(*xs)
rescue :guest_fail as _
  -1
end

def drop_first(name)
  replace(name, "-", "")
end

ASKED = cell({})
ECHILD = 10

def child_word(name)
  if name == "posix_spawn_file_actions_init"
    fn(out)
      id = length(map_entries(cell_get(ASKED))) + 1
      cell_put(ASKED, assoc(cell_get(ASKED), to_s(id), []))
      set_put(out, id)
      0
    end
  elsif name == "posix_spawn_file_actions_addopen"
    (out, fd, path, flags, _mode) -> also(out, {act: :open, fd:, path:, flags:})
  elsif name == "posix_spawn_file_actions_adddup2"
    (out, from, to) -> also(out, {act: :double, fd: to, from:})
  elsif name == "posix_spawn_file_actions_addchdir_np"
    (out, path) -> also(out, {act: :dir, path:})
  elsif name == "posix_spawnattr_setflags" or
      name == "posix_spawnattr_setpgroup" or
      name == "posix_spawnattr_setsigmask" or
      name == "posix_spawnattr_setsigdefault"
    (_out, _x) -> 0
  elsif name == "posix_spawn_file_actions_destroy" or
      name == "posix_spawnattr_init" or
      name == "posix_spawnattr_destroy"
    (_out) -> 0
  elsif name == "posix_spawnp"
    spawned
  elsif name == "waitpid"
    fn(pid, out, options)
      r = waited_for(pid, bit_and(options, 1) != 0)
      if r == :running
        0
      else
        v = cell_get(out)
        raw = if r.signal.nil?
          r.status * 256
        else
          r.signal
        end
        cell_put(out, assoc(v, :p, [raw]))
        tsugiki::haken::let_go(r.pid)
        r.pid
      end
    end
  elsif name == "waitid"
    fn(by, id, out, options)
      r = waited_for(
        if by == 0
          -1
        else
          id
        end,
        bit_and(options, 1) != 0
      )
      if r != :running
        v = cell_get(out)
        by_signal = r.signal != nil
        cell_put(
          out,
          assoc(
            v,
            :p,
            append(
              [
                20,
                0,
                if by_signal
                  2
                else
                  1
                end,
                r.pid,
                0,
                if by_signal
                  r.signal
                else
                  r.status
                end
              ],
              drop(6, v.p)
            )
          )
        )
        if bit_and(options, 32) == 0
          tsugiki::haken::let_go(r.pid)
        end
      end
      0
    end
  end
end

def also(out, row)
  id = to_s(set_of(out))
  cell_put(
    ASKED,
    assoc(cell_get(ASKED), id, append(get(cell_get(ASKED), id) or [], [row]))
  )
  0
end

def waited_for(pid, at_once)
  look = () -> tsugiki::haken::ended_of(pid)
  if not at_once
    waited_outside(() -> look() != :running, (ms) -> sleep_ms(min(ms, 2)))
  end
  r = look()
  if r.nil?
    c_failed(ECHILD)
  end
  r
end

@doc """
ways_of: the flags of `open` as what may be done with the file.

    ways_of(1537) #=> ["writes", "makes", "empties"]
"""
def ways_of(flags)
  access = bit_and(flags, 3)
  append(
    if access == 0
      ["reads"]
    elsif access == 1
      ["writes"]
    else
      %w[reads writes]
    end,
    map(
      (kv) -> kv[1],
      filter(
        (kv) -> bit_and(flags, to_int(kv[0])) != 0,
        [%w[512 makes], %w[1024 empties], %w[8 appends], %w[2048 fresh]]
      )
    )
  )
end

@doc """
joined_up: the three streams of a child after what was asked is done in turn: the numbers they are joined to, its folder, the numbers opened on the way, and why it stopped, or 0.
"""
def joined_up(rows)
  reduce(
    fn(acc, row)
      if acc.why != 0
        acc
      elsif row.act == :dir
        assoc(acc, :dir, row.path)
      elsif row.act == :double
        put_end(
          acc,
          row.fd,
          if row.from >= 0 and row.from < 3
            acc.ends[row.from]
          else
            row.from
          end
        )
      elsif row.path == "/dev/null"
        put_end(acc, row.fd, nil)
      else
        r = opened(row.path, ways_of(row.flags))
        if r[0] == 0
          assoc(put_end(acc, row.fd, r[1]), :made, cons(r[1], acc.made))
        else
          assoc(acc, :why, r[0])
        end
      end
    end,
    {ends: [nil, 1, 2], dir: "", made: [], why: 0},
    rows
  )
end

def put_end(acc, fd, to)
  assoc(
    acc,
    :ends,
    map(
      fn(i)
        if i == fd
          to
        else
          acc.ends[i]
        end
      end,
      range(3)
    )
  )
end

def spawned(out, path, actions, _how, args, vars)
  rows = if actions.v == "Some"
    get(cell_get(ASKED), to_s(set_of(actions.p[0]))) or []
  else
    []
  end
  to = joined_up(rows)
  r = if to.why != 0
    [to.why, 0]
  else
    tsugiki::haken::sent_out(
      path,
      drop(1, args),
      {
        dir: to.dir,
        env: map((v) -> [before_first(v, "="), after_first(v, "=")], vars),
        ends: to.ends
      }
    )
  end
  map(shut, to.made)
  if r[0] == 0
    v = cell_get(out)
    cell_put(out, assoc(v, :p, [r[1]]))
  end
  r[0]
end

def stream_word(name)
  if name == "pipe"
    fn(out)
      cell_put(out, assoc(cell_get(out), :p, piped))
      0
    end
  elsif name == "close"
    fn(fd)
      code = shut(fd)
      if code != 0
        c_failed(code)
      end
      0
    end
  elsif name == "write"
    fn(fd, data, count)
      c_ready(fd, true)
      r = told_to(fd, take(count, small_bytes(data)))
      if r[0] != 0
        c_failed(r[0])
      end
      r[1]
    end
  elsif name == "read"
    fn(fd, out, count)
      c_ready(fd, false)
      r = heard_from(fd, count)
      if r[0] != 0
        c_failed(r[0])
      end
      old = cell_get(out)
      new = append(r[1], drop(length(r[1]), small_bytes(old)))
      cell_put(
        out,
        if map?(old)
          assoc(old, :p, new)
        else
          new
        end
      )
      length(r[1])
    end
  elsif name == "kqueue"
    () -> tsugiki::mihari::lookout
  elsif name == "kevent64"
    kevent
  elsif name == "poll"
    polled
  elsif name == "ftruncate"
    fn(fd, size)
      code = cut_to(fd, size)
      if code != 0
        c_failed(code)
      end
      0
    end
  elsif name == "lseek"
    fn(fd, by, whence)
      r = sought(fd, count_of(by), whence)
      if r[0] != 0
        c_failed(r[0])
      end
      if map?(by)
        assoc(by, :p, [r[1]])
      else
        r[1]
      end
    end
  end
end

def signal_word(name)
  if name == "signal"
    fn(sign, handler)
      old = manner(sign)[0]
      if member?(sign, NEVER)
        -1
      else
        behave(sign, [handler, 0, 0])
        old
      end
    end
  elsif name == "sigaction"
    fn(sign, new, old)
      if new.v == "Some" and member?(sign, NEVER)
        c_failed(22)
      end
      cell_put(old, assoc(cell_get(old), :p, manner(sign)))
      if new.v == "Some"
        behave(sign, new.p[0].p)
      end
      0
    end
  elsif name == "raise"
    sent_here
  elsif name == "kill"
    fn(pid, sign)
      if pid == SELF
        sent_here(sign)
      else
        r = tsugiki::haken::told_off(pid, sign)
        if r.nil?
          missing("a signal to another program")
        elsif r != 0
          c_failed(r)
        end
        0
      end
    end
  elsif name == "sigprocmask"
    fn(how, set, old)
      was = cell_get(BLOCKED)
      set_put(old, was)
      bits = bit_and(set_of(set), bit_not(NEVER_BITS))
      cell_put(
        BLOCKED,
        if how == 1
          bit_or(was, bits)
        elsif how == 2
          bit_and(was, bit_not(bits))
        else
          bits
        end
      )
      let_through
      0
    end
  elsif name == "sigpending"
    fn(set)
      set_put(set, sum(map(bit_of, cell_get(WAITING))))
      0
    end
  end
end

BLOCKED = cell(0)
WAITING = cell([])
NEVER_BITS = 65792

def bit_of(sign)
  expt(2, sign - 1)
end

def set_of(set)
  v = if cell?(set)
    cell_get(set)
  else
    set
  end
  v.p[0][0]
end

def set_put(set, bits)
  v = cell_get(set)
  cell_put(set, assoc(v, :p, [cons(bits, drop(1, v.p[0]))]))
end

@doc """
let_through: every signal that waited and is held back no longer, in the order they came.
"""
def let_through()
  held_back = (sign) -> bit_and(bit_of(sign), cell_get(BLOCKED)) != 0
  now = filter((sign) -> not held_back(sign), cell_get(WAITING))
  cell_put(WAITING, filter(held_back, cell_get(WAITING)))
  map(sent_here, now)
end

def machine_word(name)
  if name == "getpid"
    () -> SELF
  elsif name == "geteuid"
    () -> number_said("id", "-u")
  elsif name == "labs"
    abs
  elsif name == "uname"
    fn(out)
      v = cell_get(out)
      cell_put(out, assoc(v, :p, [named(length(v.p[0]))]))
      0
    end
  elsif name == "getloadavg"
    fn(out, n)
      loads = map(
        to_float,
        take(
          3,
          moji::words(
            replace(
              replace(said_by("sysctl", "-n", "vm.loadavg"), "{", ""),
              "}",
              ""
            )
          )
        )
      )
      v = cell_get(out)
      cell_put(out, assoc(v, :p, [append(take(n, loads), drop(n, v.p[0]))]))
      n
    end
  end
end

def said_by(*xs)
  trim(exec_capture(*xs).stdout)
end

def number_said(*xs)
  to_int(said_by(*xs))
end

@doc """
named: `uname`: five fields of 256 bytes each, the system, this machine's name, its release, its version and its CPU, then zeros to `size`.
"""
def named(size)
  fields = retsu::flat_map(
    %w[-s -n -r -v -m],
    fn(flag)
      bs = take(255, text_bytes(said_by("uname", flag)))
      append(bs, zeros(256 - length(bs)))
    end
  )
  append(fields, zeros(size - length(fields)))
end

def zeros(n)
  map((_i) -> 0, range(n))
end

MANNERS = cell({})
NEVER = [9, 17]
QUIET = [16, 18, 19, 20, 21, 22, 23, 28, 29]

@doc """
manner: what this program does with a signal, as C keeps it: the handler, 0 for the default and 1 for none, then the mask and the flags.
"""
def manner(sign)
  get(cell_get(MANNERS), to_s(sign)) or [0, 0, 0]
end

def behave(sign, how)
  cell_put(MANNERS, assoc(cell_get(MANNERS), to_s(sign), how))
end

@doc """
sent_here: a signal this program sends to itself. A lookout that watches it is told, even when the program ignores it. The default for most signals ends the program, and that is a trap.
"""
def sent_here(sign)
  if sign > 0 and bit_and(bit_of(sign), cell_get(BLOCKED)) != 0
    cell_put(
      WAITING,
      append(filter((s) -> s != sign, cell_get(WAITING)), [sign])
    )
    0
  else
    arrived(sign)
  end
end

def arrived(sign)
  tsugiki::mihari::signed(sign)
  handler = manner(sign)[0]
  if handler > 1
    missing("a signal handler of the program's own")
  elsif handler == 0 and sign != 0 and not member?(sign, QUIET)
    trap("the program ended on signal #{sign}")
  end
  0
end

@doc """
polled: `poll`: which of a list of open numbers are ready, for as long as it may wait. A wait below zero has no end.
"""
def polled(out, count, ms)
  ends = now_ns + ms * 1_000_000
  look = () -> map(seen_by_poll, take(count_of(count), rows_in(cell_get(out))))
  some = (rows) -> filter((r) -> r[2] != 0, rows)
  waited_outside(
    () -> length(some(look())) > 0 or ms >= 0 and now_ns >= ends,
    (left) -> sleep_ms(min(left, 2))
  )
  rows = look()
  rows_put(out, rows)
  length(some(rows))
end

def count_of(n)
  if map?(n)
    n.p[0]
  else
    n
  end
end

def seen_by_poll(row)
  [fd, wants] = take(2, row.p)
  bit = fn(n, yes)
    if yes
      n
    else
      0
    end
  end
  asks = (n, out) -> bit(n, bit_and(wants, n) != 0 and rested(fd, out, 0))
  [
    fd,
    wants,
    if fd < 0
      0
    elsif held(fd).nil?
      32
    else
      asks(1, false) + asks(4, true) + bit(16, ended?(fd, false))
    end
  ]
end

KINDS = {
  "-1" => :reads,
  "-2" => :writes,
  "-6" => :sign,
  "-7" => :clock,
  "-10" => :call
}

EV_ERROR = 16384
EV_EOF = 32768
EV_RECEIPT = 64
NOTE_TRIGGER = 16_777_216
ENOTSUP = 45

@doc """
watch_of: one line of a `kevent64` change list as a change to a lookout, or nil for a kind of event blue does not have, such as a signal.
"""
def watch_of(row)
  [on, filter, flags, notes, data, mark] = take(6, row)
  what = get(KINDS, to_s(filter))
  if what != nil
    {
      on:,
      what:,
      how: if bit_and(flags, 2) != 0
        :drop
      elsif bit_and(flags, 1) != 0
        :add
      elsif bit_and(notes, NOTE_TRIGGER) != 0
        :ring
      elsif bit_and(flags, 8) != 0
        :rest
      else
        :wake
      end,
      once: bit_and(flags, 16) != 0,
      edge: bit_and(flags, 32) != 0,
      every: data *
        if bit_and(notes, 4) != 0
          1
        elsif bit_and(notes, 2) != 0
          1000
        elsif bit_and(notes, 1) != 0
          1_000_000_000
        else
          1_000_000
        end,
      apart: if bit_and(flags, 256) != 0
        mark
      end,
      rests: bit_and(flags, 8) != 0,
      flags: bit_and(flags, 49),
      filter:,
      mark:
    }
  end
end

def watch_changed(kq, w)
  if w.nil?
    ENOTSUP
  else
    code = tsugiki::mihari::changed(kq, w)
    if code == 0 and w.how == :add and w.rests
      tsugiki::mihari::changed(kq, assoc(w, :how, :rest))
    else
      code
    end
  end
end

@doc """
rows_in: the lines of a change list, whatever holds them: one line, a batch of eight, or a batch that may be absent.
"""
def rows_in(v)
  if v.v == "None"
    []
  elsif v.v == "Some"
    rows_in(v.p[0])
  elsif length(v.p) == 1
    v.p[0]
  else
    [v]
  end
end

def kevent(kq, changes, count, out, room, flags, timeout)
  answers = filter(
    (r) -> r != nil,
    map(
      fn(row)
        code = watch_changed(kq, watch_of(row.p))
        if code != 0 or bit_and(row.p[2], EV_RECEIPT) != 0
          [row.p[0], row.p[1], EV_ERROR, row.p[3], code, row.p[5]]
        end
      end,
      take(count, rows_in(changes))
    )
  )
  bad = find(answers, (r) -> r[4] != 0)
  if held(kq).nil?
    c_failed(9)
  elsif bad != nil and room == 0
    c_failed(bad[4])
  end
  rows = if length(answers) > 0 or room == 0 or bit_and(flags, 2) != 0
    answers
  else
    waited_rows(kq, room, bit_and(flags, 1) != 0, timeout)
  end
  rows_put(out, take(room, rows))
  min(room, length(rows))
end

def waited_rows(kq, room, at_once, timeout)
  ends = if at_once
    0
  elsif timeout.v == "Some"
    span = timeout.p[0].p
    now_ns + span[0] * 1_000_000_000 + span[1]
  end
  waited_outside(
    fn()
      length(tsugiki::mihari::ready(kq)) > 0 or ends != nil and now_ns >= ends
    end,
    fn(ms)
      if ends.nil? or ends - now_ns > 1_000_000
        sleep_ms(min(ms, 2))
      end
    end
  )
  map(
    fn(w)
      [
        w.on,
        w.filter,
        bit_or(
          w.flags,
          if w.state.over
            EV_EOF
          else
            0
          end
        ),
        0,
        w.state.size,
        w.mark
      ]
    end,
    tsugiki::mihari::told(kq, room)
  )
end

def rows_put(out, rows)
  old = cell_get(out)
  old_rows = rows_in(old)
  new = map(
    fn(i)
      row = old_rows[i]
      if i < length(rows)
        assoc(row, :p, append(rows[i], drop(length(rows[i]), row.p)))
      else
        row
      end
    end,
    range(length(old_rows))
  )
  cell_put(
    out,
    if length(old.p) == 1
      assoc(old, :p, [new])
    else
      new[0]
    end
  )
end

@doc """
refusal: the error number a C word ends on, or 0.
"""
def refusal(f)
  f()
  0
rescue :guest_fail as e
  first(e.data.p)
end

def small_bytes(v)
  if map?(v)
    v.p
  else
    v
  end
end

test "the kernel's list of ready numbers is a lookout", {
  kind: :integration,
  allow: [:network]
}
  row = fn(on, filter, flags, data)
    made(
      "std.os.Kevent64",
      nil,
      0,
      %w[ident filter flags fflags data udata ext],
      [on, filter, flags, 0, data, 5, [0, 0]]
    )
  end
  none = made("std.Option", "None", 0, [], [])
  now = made(
    "std.Option",
    "Some",
    1,
    ["value"],
    [made("std.os.Timespec", nil, 0, %w[sec nsec], [0, 0])]
  )
  p = piped
  kq = c_word("kqueue")()
  out = cell(row(0, 0, 0, 0))
  ask = fn(change, count, room, wait)
    c_word("kevent64")(kq, change, count, out, room, 0, wait)
  end
  assert ask(row(p[0], -1, 1, 0), 1, 0, now) == 0
  assert ask(row(0, 0, 0, 0), 0, 1, now) == 0
  told_to(p[1], [1, 2, 3])
  assert ask(row(0, 0, 0, 0), 0, 1, none) == 1
  assert take(6, cell_get(out).p) == [p[0], -1, 1, 0, 3, 5]
  shut(p[1])
  ask(row(0, 0, 0, 0), 0, 1, now)
  assert cell_get(out).p[2] == EV_EOF + 1
  assert ask(row(999, -1, 65, 0), 1, 1, now) == 1
  assert cell_get(out).p[4] == 9
  assert refusal(() -> ask(row(1, -5, 1, 0), 1, 0, now)) == ENOTSUP
end

test "the C library's own names reach a pipe", {
  kind: :integration,
  allow: [:network]
}
  ends = cell(made("Pair", nil, 0, %w[a b], [0, 0]))
  assert c_word("pipe")(ends) == 0
  p = cell_get(ends).p
  assert c_word("write")(p[1], made("Byte", nil, 0, ["b"], [7]), 1) == 1
  out = cell(made("Byte", nil, 0, ["b"], [0]))
  assert c_word("read")(p[0], out, 1) == 1
  assert cell_get(out).p == [7]
  assert patient(p[0], false) == 0
  assert refusal(() -> c_word("read")(p[0], out, 1)) == EAGAIN
  assert c_word("close")(p[0]) == 0
  assert refusal(() -> c_word("write")(p[1], [1], 1)) == 32
  assert refusal(() -> c_word("close")(p[0])) == 9
  assert c_word("nothing").nil?
end

test "a program's signal to itself follows its manner", {
  kind: :integration,
  allow: [:network]
}
  assert c_word("signal")(30, 1) == 0
  assert c_word("raise")(30) == 0
  assert c_word("signal")(30, 0) == 1
  assert (c_word("raise")(30) rescue 7) == 7
  assert c_word("raise")(28) == 0
  assert c_word("kill")(c_word("getpid")(), 28) == 0
  assert (c_word("kill")(1, 28) rescue 7) == 7
  assert c_word("signal")(9, 1) == -1
end

test "poll says which numbers are ready", {
  kind: :integration,
  allow: [:network]
}
  p = piped
  one = fn(fd, wants)
    made("std.os.PollFd", nil, 0, %w[fd events revents], [fd, wants, 0])
  end
  out = cell(
    made("B", nil, 0, ["items"], [[one(p[0], 1), one(p[1], 4), one(999, 1)]])
  )
  assert c_word("poll")(out, 1, 1) == 0
  assert c_word("poll")(out, made("N", nil, 0, ["raw"], [3]), 0) == 2
  assert map((r) -> r.p[2], cell_get(out).p[0]) == [0, 4, 32]
  shut(p[1])
  assert c_word("poll")(out, 1, -1) == 1
end

test "a signal held back waits until it is let through", {
  kind: :integration,
  allow: [:network]
}
  set = (bits) -> cell(made("S", nil, 0, ["words"], [cons(bits, zeros(15))]))
  was = set(5)
  thirty = set(bit_of(30))
  sigmask = c_word("sigprocmask")
  assert sigmask(1, thirty, was) == 0
  assert set_of(was) == 0
  assert c_word("raise")(30) == 0
  assert c_word("raise")(30) == 0
  waits = set(0)
  c_word("sigpending")(waits)
  assert set_of(waits) == bit_of(30)
  c_word("signal")(30, 1)
  assert sigmask(3, set(0), was) == 0
  assert set_of(was) == bit_of(30)
  c_word("sigpending")(waits)
  assert set_of(waits) == 0
  c_word("signal")(30, 0)
end

test "the machine says what it is", {kind: :integration, allow: [:process]}
  out = cell(made("U", nil, 0, ["bytes"], [zeros(1536)]))
  assert c_word("uname")(out) == 0
  assert length(cell_get(out).p[0]) == 1536
  assert cell_get(out).p[0][1024] > 0
  assert c_word("geteuid")() >= 0
  loads = cell(made("L", nil, 0, ["vals"], [[0.0, 0.0, 0.0]]))
  assert c_word("getloadavg")(loads, 3) == 3
  assert length(cell_get(loads).p[0]) == 3
end

test "a program sent out answers through a pipe and says how it ended", {
  kind: :integration,
  allow: %i[network process]
}
  words = (names) -> cell(made("W", nil, 0, ["words"], [zeros(12)]))
  some = (v) -> made("std.Option", "Some", 1, ["value"], [v])
  asks = words([])
  assert c_word("posix_spawn_file_actions_init")(asks) == 0
  [out, in_end] = piped
  assert c_word("posix_spawn_file_actions_adddup2")(asks, in_end, 1) == 0
  assert c_word("posix_spawn_file_actions_adddup2")(asks, 1, 2) == 0
  assert c_word("posix_spawn_file_actions_addchdir_np")(asks, "/") == 0
  pid = cell(made("P", nil, 0, ["value"], [0]))
  run = fn(script)
    c_word("posix_spawnp")(
      pid,
      "/bin/sh",
      some(cell_get(asks)),
      made("std.Option", "None", 0, [], []),
      ["sh", "-c", script],
      ["A=1"]
    )
  end
  assert run("pwd; echo $A >&2; exit 7") == 0
  status = cell(made("S", nil, 0, ["value"], [0]))
  child = cell_get(pid).p[0]
  assert c_word("waitpid")(child, status, 0) == child
  assert cell_get(status).p[0] == 1792
  assert shut(in_end) == 0
  assert bytes_text(heard_from(out, 64)[1]) == "/#{line_break}1#{line_break}"
  assert heard_from(out, 64) == [0, []]
  assert refusal(() -> c_word("waitpid")(child, status, 0)) == ECHILD
  assert run("sleep 60") == 0
  other = cell_get(pid).p[0]
  assert c_word("waitpid")(other, status, 1) == 0
  assert c_word("kill")(-other, 9) == 0
  c_word("waitpid")(other, status, 0)
  assert cell_get(status).p[0] == 9
  assert c_word("-kill")(other, 0) == -1
  assert c_word("posix_spawnp")(
    pid,
    "/nowhere/at/all",
    some(cell_get(asks)),
    nil,
    ["x"],
    []
  ) == 2
end
