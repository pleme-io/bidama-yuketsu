@moduledoc """
madoguchi (窓口, the counter where calls arrive): the C library by its own names. A Blood program may declare its own service over `pipe` or `kevent64`, so the C name says what is meant. Each name comes down to blue's own words for the machine.

    c_word("labs")(-3) #=> 3
"""

use("kazu", %i[abs min])
use("retsu", [:first])
use("tsugiki/mihari")
use("tsugiki/nagare", [:fail_with])

use(
  "tsugiki/yado",
  %i[LATER heard_from held patient patient? piped rested shut told_to]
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
  elsif name == "labs"
    abs
  end
end

KINDS = {"-1" => :reads, "-2" => :writes, "-7" => :clock, "-10" => :call}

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
    (ms) -> sleep_ms(min(ms, 2))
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
        assoc(row, :p, append(rows[i], drop(6, row.p)))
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
  assert refusal(() -> ask(row(1, -6, 1, 0), 1, 0, now)) == ENOTSUP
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
