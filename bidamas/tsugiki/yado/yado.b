@moduledoc """
yado: the machine under a guest program. The guest's own library holds its services, its test layers and its files in memory; only the live layers reach the system, and they reach it through these words. Each answers a system error number and a value, zero for none, and an open file is a number in a table.

    host_word("host_exists", ["/nowhere/at/all"]) #=> [0, false]
"""

use("junjo", [:sort_by])
use("moji", %i[after_first before_first includes])
use("retsu", [:first])
use("tsugiki/nagare")

OPEN = cell({held: {}})

NOT_FOUND = 2
IO_FAULT = 5
BAD_FILE = 9
EXISTS = 17
NOT_DIR = 20
IS_DIR = 21
INVALID = 22
TOO_BIG = 27
WIDEST_GAP = 268_435_456
NOT_EMPTY = 66
BROKEN = 32
UNJOINED = 57
PIPE_ROOM = 65536
LATER = -1
TOO_LATE = -2
NO_ANSWER = -3

@doc """
host_word: a word of the live layers: a file, a stream, the environment or the source of random bytes.

    host_word("host_hear", []) #=> ""
"""
def host_word(name, xs)
  f = get(WORDS, name)
  if f.nil?
    raise(:unabsorbed, "the machine word `#{name}`")
  end
  f(*xs)
end

@doc """
absent: why a path is not there: a name above it is no folder, or nothing has the name.

    absent("/nowhere/at/all") #=> NOT_FOUND
"""
def absent(path)
  above = folder(path)
  if is_dir?(above)
    NOT_FOUND
  elsif path_exists(above)
    NOT_DIR
  elsif above == path or above == "."
    NOT_FOUND
  else
    absent(above)
  end
end

def guarded(path, f)
  if not path_exists(path)
    [absent(path), nil]
  else
    f() rescue [IO_FAULT, nil]
  end
end

def whole(path)
  if is_dir?(path)
    [IS_DIR, []]
  elsif not path_exists(path)
    [absent(path), []]
  else
    [0, read_bytes(path)] rescue [13, []]
  end
end

def put_whole(path, bytes)
  if is_dir?(path)
    IS_DIR
  elsif not is_dir?(folder(path))
    absent(path)
  else
    begin
      write_bytes(path, bytes)
      0
    rescue _
      13
    end
  end
end

def folder(path)
  d = path_dirname(path)
  if d.nil? or d == ""
    "."
  else
    d
  end
end

@doc """
status_of: a file as numbers: the error, 0 for a file or 1 for a directory, its length and when it last changed, in nanoseconds.
"""
def status_of(path)
  if not path_exists(path)
    [absent(path), 0, 0, 0]
  elsif is_dir?(path)
    [0, 1, 0, file_mtime_ms(path) * 1_000_000]
  else
    [0, 0, file_size(path), file_mtime_ms(path) * 1_000_000]
  end
end

HOWS = {
  "Read" => ["reads"],
  "ReadNonBlock" => ["reads"],
  "ReadNonBlockNoFollow" => ["reads"],
  "WriteOnly" => ["writes"],
  "WriteOnlyNoFollow" => ["writes"],
  "ReadWrite" => %w[reads writes],
  "ReadWriteNoFollow" => %w[reads writes],
  "ReadWriteCreate" => %w[reads writes makes],
  "ReadWriteCreateNoFollow" => %w[reads writes makes],
  "ReadCreate" => %w[reads makes],
  "Truncate" => %w[writes makes empties],
  "Append" => %w[writes makes appends],
  "CreateNew" => %w[writes makes fresh],
  "ReadWriteCreateNew" => %w[reads writes makes fresh],
  "ReadWriteCreateTrunc" => %w[reads writes makes empties]
}

@doc """
unlocked: open a file. `how` says what may be done with it, by its name, such as `Read` or `Append`.
"""
def unlocked(path, how)
  opened(path, get(HOWS, how))
end

@doc """
opened: open a file by what may be done with it: it `reads`, `writes`, `makes` a missing file, wants a `fresh` one, `empties` it, or `appends`.

    opened("/nowhere/at/all", ["reads"]) #=> [2, 0]
"""
def opened(path, can)
  there = path_exists(path)
  if there and member?("makes", can) and member?("fresh", can)
    [EXISTS, 0]
  elsif there and
      is_dir?(path) and
      (member?("writes", can) or member?("makes", can))
    [IS_DIR, 0]
  elsif not there and not member?("makes", can)
    [absent(path), 0]
  else
    why = if not there or member?("empties", can)
      put_whole(path, [])
    else
      0
    end
    if why != 0
      [why, 0]
    else
      [0, numbered({path:, can:, at: 0})]
    end
  end
end

def numbered(h)
  t = cell_get(OPEN)
  fd = lowest(t.held, 3)
  cell_put(OPEN, {held: assoc(t.held, fd, h)})
  fd
end

@doc """
lowest: the first number from `n` on that a table does not hold, as a machine numbers what it opens.

    lowest({"3" => 1}, 3) #=> 3
"""
def lowest(held, n)
  if get(held, n).nil?
    n
  else
    lowest(held, n + 1)
  end
end

@doc """
why_of: the system error number that a refused network word names; `TOO_LATE` when the time ran out, and `IO_FAULT` when it names none.

    why_of("Broken pipe (os error 32)") #=> 32
"""
def why_of(said)
  if includes(said, "(os error ")
    n = to_int(before_first(after_first(said, "(os error "), ")"))
    if LINUX
      get(DARWIN, n) or n
    else
      n
    end
  elsif includes(said, "timed out")
    TOO_LATE
  else
    IO_FAULT
  end
end

LINUX = is_dir?("/proc/self")

@doc """
DARWIN: Linux's error numbers that Darwin gives another number; a guest here always sees Darwin's.
"""
DARWIN = {
  11 => 35,
  35 => 11,
  36 => 63,
  38 => 78,
  39 => 66,
  40 => 62,
  71 => 100,
  75 => 84,
  84 => 92,
  88 => 38,
  89 => 39,
  90 => 40,
  91 => 41,
  92 => 42,
  93 => 43,
  95 => 45,
  97 => 47,
  98 => 48,
  99 => 49,
  100 => 50,
  101 => 51,
  103 => 53,
  104 => 54,
  105 => 55,
  106 => 56,
  107 => 57,
  110 => 60,
  111 => 61,
  112 => 64,
  113 => 65,
  114 => 37,
  115 => 36
}

def wired(f)
  [0, f()]
rescue :native_fn as e
  [why_of(e.message), nil]
end

def socket(wire, port)
  [0, numbered({path: "", can: [], at: 0, wire:, port:, waits: true, got: []})]
end

@doc """
piped: the two ends of a pipe inside this program, the one to read and the one to write.
"""
def piped()
  line = cell({bytes: [], reads: 1, writes: 1})
  map((side) -> line_end(assoc({}, side, line), nil), %i[reads writes])
end

@doc """
line_end: a number for an end of a pipe, whose `lines` say what it reads and what it writes; `sock` when it stands for a socket.
"""
def line_end(lines, sock)
  numbered(
    {
      path: "",
      can: map((kv) -> to_s(kv[0]), map_entries(lines)),
      at: 0,
      lines:,
      sock:,
      port: nil,
      waits: true,
      got: []
    }
  )
end

@doc """
paired: two ends that read what the other writes, as a machine's pair of joined sockets.
"""
def paired(sock)
  there = cell({bytes: [], reads: 1, writes: 1})
  back = cell({bytes: [], reads: 1, writes: 1})
  [
    line_end({reads: back, writes: there}, sock),
    line_end({reads: there, writes: back}, sock)
  ]
end

@doc """
line_of: the pipe an end reads from, or writes into when `out`; nil when it has none.

    line_of({lines: {reads: 1}}, true).nil? #=> true
"""
def line_of(h, out)
  get(
    h.lines,
    if out
      :writes
    else
      :reads
    end
  )
end

@doc """
counted: one more or one fewer number for each end of a pipe that this one holds.
"""
def counted(h, by)
  map(
    fn(kv)
      l = cell_get(kv[1])
      cell_put(kv[1], assoc(l, kv[0], get(l, kv[0]) + by))
    end,
    map_entries(h.lines)
  )
end

@doc """
cut_off: an end that no longer reads, or no longer writes when `out`, while its other way goes on.
"""
def cut_off(fd, out)
  h = held(fd)
  side = if out
    :writes
  else
    :reads
  end
  counted({lines: assoc({}, side, get(h.lines, side))}, -1)
  dead = if out
    {bytes: [], reads: 0, writes: 1}
  else
    {bytes: [], reads: 1, writes: 0}
  end
  keep(fd, assoc(h, :lines, assoc(h.lines, side, cell(dead))))
end

def drawn(line, n)
  l = cell_get(line)
  if length(l.bytes) == 0 and l.writes > 0
    [LATER, []]
  else
    cell_put(line, assoc(l, :bytes, drop(n, l.bytes)))
    [0, take(n, l.bytes)]
  end
end

def filled(line, bytes)
  l = cell_get(line)
  room = PIPE_ROOM - length(l.bytes)
  if l.reads == 0
    [BROKEN, 0]
  elsif room == 0 and length(bytes) > 0
    [LATER, 0]
  else
    now = take(room, bytes)
    cell_put(line, assoc(l, :bytes, append(l.bytes, now)))
    [0, length(now)]
  end
end

@doc """
flows?: whether an end of a pipe can be read, or written when `out`, without a wait: a pipe whose other end is shut answers at once.
"""
def flows?(line, out)
  l = cell_get(line)
  if out
    l.reads == 0 or length(l.bytes) < PIPE_ROOM
  else
    l.writes == 0 or length(l.bytes) > 0
  end
end

@doc """
wire_of: the open socket or pipe end of a number, nil when the number is a file or nothing. A socket that is not joined to anything yet has no wire.
"""
def wire_of(fd)
  carry
  h = held(fd)
  if h != nil and (h[:wire] != nil or h[:lines] != nil or h[:sock] != nil)
    h
  end
end

CARRIED = cell([])
CHUNK = 65536

@doc """
doubled: another number for the same open file or end of a pipe, for a program this one starts. An end of a pipe is shut when every number for it is.

    doubled(99).nil? #=> true
"""
def doubled(fd)
  h = held(fd)
  if h != nil
    if h[:lines] != nil
      counted(h, 1)
    end
    numbered(assoc(h, :apart, true))
  end
end

@doc """
lent_to: run something with a hold of its own on every open number. What it shuts stays open here, what it opens is shut at its end, and what it writes into a pipe is there to read.

    lent_to(() -> open_numbers) == open_numbers #=> true
"""
def lent_to(body)
  was = cell_get(OPEN)
  cell_put(
    OPEN,
    {
      held: reduce(
        (m, kv) -> assoc(m, kv[0], lent(kv[1])),
        was.held,
        map_entries(was.held)
      )
    }
  )
  tsugiki::nagare::after(
    body,
    fn()
      map(shut, open_numbers)
      cell_put(OPEN, was)
    end
  )
end

def lent(h)
  if h[:lines] != nil
    counted(h, 1)
  end
  assoc(h, :lent, true)
end

@doc """
carried: from now on, what an open number gives goes to a wire when `way` is `:to`, and what the wire gives goes to the number when it is `:from`. The number is shut at the end. The streams 1 and 2 are this program's own, and no number at all is an empty place.
"""
def carried(wire, fd, way)
  cell_put(CARRIED, append(cell_get(CARRIED), [{wire:, fd:, way:}]))
  carry
end

@doc """
carry: one turn over all that is carried: every byte that can move now does.

    carry.nil? #=> true
"""
def carry()
  rows = cell_get(CARRIED)
  if length(rows) > 0
    cell_put(CARRIED, [])
    left = filter(
      fn(row)
        if row.way == :to
          fed?(row)
        else
          drained?(row)
        end
      end,
      rows
    )
    cell_put(CARRIED, append(left, cell_get(CARRIED)))
  end
  nil
end

def carried_out(row)
  tcp_close(row.wire)
  if row.fd != nil and row.fd > 2
    shut(row.fd)
  end
  false
end

def fed?(row)
  h = if row.fd != nil
    held(row.fd)
  end
  bytes = if h.nil?
    []
  elsif h[:lines] != nil
    take(CHUNK, cell_get(line_of(h, false)).bytes)
  else
    read_from(row.fd, h.at, CHUNK)[1]
  end
  if length(bytes) == 0
    if h != nil and h[:lines] != nil and cell_get(line_of(h, false)).writes > 0
      true
    else
      carried_out(row)
    end
  else
    n = wired(() -> tcp_write(row.wire, bytes))
    if n[0] != 0
      carried_out(row)
    elsif n[1] == 0
      true
    else
      if h[:lines] != nil
        drawn(line_of(h, false), n[1])
      else
        keep(row.fd, assoc(h, :at, h.at + n[1]))
      end
      fed?(row)
    end
  end
end

def drained?(row)
  h = if row.fd != nil
    held(row.fd)
  end
  l = if h != nil and h[:lines] != nil
    cell_get(line_of(h, true))
  end
  room = if l.nil?
    CHUNK
  else
    PIPE_ROOM - length(l.bytes)
  end
  if l != nil and l.reads == 0
    carried_out(row)
  elsif room == 0
    true
  else
    r = wired(() -> [tcp_read(row.wire, room)])
    if r[0] != 0 or r[1][0].nil?
      carried_out(row)
    elsif r[1][0] == []
      true
    else
      if l != nil
        filled(line_of(h, true), r[1][0])
      elsif h != nil
        write_next(row.fd, r[1][0])
      elsif row.fd != nil
        sent(row.fd, r[1][0])
      end
      drained?(row)
    end
  end
end

@doc """
listening: a socket that takes connections at an address such as `127.0.0.1:0`, where 0 picks a free port.
"""
def listening(addr)
  r = wired(() -> tcp_listen(addr))
  if r[0] == 0
    socket(r[1], tcp_port(r[1]))
  else
    [r[0], 0]
  end
end

def dialled(addr, ms)
  r = wired(() -> tcp_connect(addr, ms))
  if r[0] == 0
    socket(r[1], nil)
  else
    [r[0], 0]
  end
end

@doc """
taken: the next connection of a listening socket, `LATER` when none is there yet.

    taken(99) #=> [BAD_FILE, 0]
"""
def taken(fd)
  h = wire_of(fd)
  if h.nil? or h[:wire].nil?
    [BAD_FILE, 0]
  else
    r = wired(() -> tcp_accept(h.wire))
    if r[0] != 0
      [r[0], 0]
    elsif r[1].nil?
      [LATER, 0]
    else
      socket(r[1], nil)
    end
  end
end

@doc """
heard_from: at most `n` bytes from a connection: none with 0 when the peer has closed, none with `LATER` when nothing is there yet.

    heard_from(99, 8) #=> [BAD_FILE, []]
"""
def heard_from(fd, n)
  h = wire_of(fd)
  if h.nil?
    [BAD_FILE, []]
  elsif length(h.got) > 0
    keep(fd, assoc(h, :got, drop(n, h.got)))
    [0, take(n, h.got)]
  elsif h[:lines] != nil
    if may?(h, "reads")
      drawn(line_of(h, false), n)
    else
      [BAD_FILE, []]
    end
  elsif h[:wire].nil?
    [UNJOINED, []]
  else
    r = wired(() -> [tcp_read(h.wire, n)])
    if r[0] != 0
      [r[0], []]
    elsif r[1] == [[]]
      [LATER, []]
    elsif r[1][0].nil?
      [0, []]
    else
      [0, r[1][0]]
    end
  end
end

@doc """
there_now: how many bytes a connection holds that a read would give at once.

    there_now(99) #=> [BAD_FILE, 0]
"""
def there_now(fd)
  h = wire_of(fd)
  if h.nil?
    [BAD_FILE, 0]
  elsif h[:lines] != nil
    [0, length(lined(h))]
  else
    r = heard_from(fd, 65536)
    keep(fd, assoc(h, :got, r[1]))
    [0, length(r[1])]
  end
end

@doc """
lined: the bytes that wait for an end of a line; none for an end that only writes.

    lined({lines: {}}) #=> []
"""
def lined(h)
  line = line_of(h, false)
  if line.nil?
    []
  else
    cell_get(line).bytes
  end
end

@doc """
in_sight: at most `n` of the bytes that `there_now` counts, which stay where they are.

    in_sight(99, 4) #=> []
"""
def in_sight(fd, n)
  h = wire_of(fd)
  if h.nil?
    []
  elsif h[:lines] != nil
    take(n, lined(h))
  else
    take(n, h.got)
  end
end

def told_to(fd, bytes)
  r = put_on(fd, bytes)
  carry
  r
end

def put_on(fd, bytes)
  h = wire_of(fd)
  if h.nil?
    [BAD_FILE, 0]
  elsif h[:lines] != nil
    if may?(h, "writes")
      filled(line_of(h, true), bytes)
    else
      [BAD_FILE, 0]
    end
  elsif h[:wire].nil?
    [UNJOINED, 0]
  else
    r = wired(() -> tcp_write(h.wire, bytes))
    if r[0] == 0
      r
    else
      [r[0], 0]
    end
  end
end

@doc """
rested: wait up to `ms` until a socket can be read, or written when `out`, and answer whether it can.
"""
def rested(fd, out, ms)
  h = wire_of(fd)
  if h.nil? or length(h.got) > 0 and not out
    true
  elsif h[:lines] != nil and line_of(h, out).nil?
    true
  elsif h[:lines] != nil
    if not flows?(line_of(h, out), out) and ms > 0
      sleep_ms(ms)
    end
    flows?(line_of(h, out), out)
  elsif h[:wire].nil?
    true
  else
    side = if out
      :write
    else
      :read
    end
    r = wired(() -> net_wait([[h.wire, side]], ms))
    r[0] != 0 or length(r[1]) > 0
  end
end

@doc """
patient: say whether a read or write of a socket waits, and `patient?` asks it.

    patient(99, true) #=> BAD_FILE
"""
def patient(fd, on)
  h = wire_of(fd)
  if h.nil?
    BAD_FILE
  else
    keep(fd, assoc(h, :waits, on))
    0
  end
end

def patient?(fd)
  h = wire_of(fd)
  h.nil? or h.waits
end

@doc """
ended?: whether the other side of a pipe or a connection is gone, for one who reads, or for one who writes when `out`.
"""
def ended?(fd, out)
  h = wire_of(fd)
  if h.nil?
    false
  elsif h[:lines] != nil and line_of(h, out).nil?
    false
  elsif h[:lines] != nil
    l = cell_get(line_of(h, out))
    if out
      l.reads == 0
    else
      l.writes == 0
    end
  else
    h.port.nil? and not out and rested(fd, false, 0) and there_now(fd)[1] == 0
  end
end

def port_at(fd)
  h = wire_of(fd)
  if h.nil?
    [BAD_FILE, 0]
  elsif h.port.nil?
    [NO_ANSWER, 0]
  else
    [0, h.port]
  end
end

@doc """
may?: whether an open file allows one thing.
"""
def may?(h, t)
  h != nil and member?(t, h.can)
end

@doc """
sought: move the place an open file is read and written at: from its start, from where it is, or from its end.

    sought(99, 0, 0) #=> [BAD_FILE, 0]
"""
def sought(fd, by, whence)
  h = held(fd)
  if h.nil?
    [BAD_FILE, 0]
  else
    from = if whence == 0
      0
    elsif whence == 1
      h.at
    elsif whence == 2
      status_of(h.path)[2]
    end
    if from.nil? or from + by < 0
      [INVALID, 0]
    else
      keep(fd, assoc(h, :at, from + by))
      [0, from + by]
    end
  end
end

def held(fd)
  get(cell_get(OPEN).held, fd)
end

@doc """
open_numbers: every open number of the guest's own, in the order they were opened.

    member?(99, open_numbers) #=> false
"""
def open_numbers()
  map(
    first,
    sort_by(
      (kv) -> kv[0],
      filter((kv) -> kv[1][:apart].nil?, map_entries(cell_get(OPEN).held))
    )
  )
end

@doc """
renumbered: a thing that is open, under another number; what had that number is shut first.
"""
def renumbered(from, to)
  if held(to) != nil
    shut(to)
  end
  t = cell_get(OPEN)
  h = get(t.held, from)
  cell_put(OPEN, {held: assoc(dissoc(t.held, from), to, dissoc(h, :apart))})
  to
end

def keep(fd, h)
  t = cell_get(OPEN)
  cell_put(OPEN, {held: assoc(t.held, fd, h)})
end

@doc """
allowed: what an open file may do, as a sum: 1 to read, 2 to write, 4 to append.

    allowed(99) #=> [BAD_FILE, 0]
"""
def allowed(fd)
  h = held(fd)
  if h.nil?
    [BAD_FILE, 0]
  else
    one = fn(t, n)
      if may?(h, t)
        n
      else
        0
      end
    end
    [0, one("reads", 1) + one("writes", 2) + one("appends", 4)]
  end
end

@doc """
entry: the name at the place an open folder is read from, with whether there is one and 1 for a folder. The names are listed once for each reading from the start.

    entry(99) #=> [BAD_FILE, false, "", 0]
"""
def entry(fd)
  h = held(fd)
  if h.nil?
    [BAD_FILE, false, "", 0]
  elsif not is_dir?(h.path)
    [NOT_DIR, false, "", 0]
  else
    names = if h.at == 0 or h[:names].nil?
      append(%w[. ..], names_in(h.path)[1])
    else
      h.names
    end
    keep(fd, assoc(h, :names, names))
    if h.at >= length(names)
      [0, false, "", 0]
    else
      name = names[h.at]
      [
        0,
        true,
        name,
        if is_dir?("#{h.path}/#{name}")
          1
        else
          0
        end
      ]
    end
  end
end

def shut(fd)
  t = cell_get(OPEN)
  h = get(t.held, fd)
  if h.nil?
    BAD_FILE
  else
    if h[:wire] != nil and h[:lent].nil?
      tcp_close(h.wire)
    elsif h[:lines] != nil
      counted(h, -1)
    end
    cell_put(OPEN, {held: dissoc(t.held, fd)})
    carry
    0
  end
end

@doc """
read_from: at most `n` bytes of an open file from a place. A machine's `u64` past the signed half arrives below zero, and asks for all that is left.

    read_from(99, 0, 1) #=> [9, []]
"""
def read_from(fd, at, n)
  h = held(fd)
  if not may?(h, "reads")
    [BAD_FILE, []]
  elsif at < 0
    [INVALID, []]
  elsif is_dir?(h.path)
    [IS_DIR, []]
  else
    left = max_of(0, file_size(h.path) - at)
    [
      0,
      if n < 0 or n > left
        read_bytes(h.path, at, left)
      else
        read_bytes(h.path, at, n)
      end
    ]
  end
end

def read_next(fd, n)
  h = held(fd)
  if h.nil?
    [BAD_FILE, []]
  elsif wire_of(fd) != nil
    heard_from(fd, n)
  else
    r = read_from(fd, h.at, n)
    keep(fd, assoc(h, :at, h.at + length(r[1])))
    r
  end
end

def write_over(fd, at, bytes)
  h = held(fd)
  if not may?(h, "writes")
    BAD_FILE
  elsif at < 0
    INVALID
  elsif length(bytes) == 0
    0
  elsif at - file_size(h.path) > WIDEST_GAP
    TOO_BIG
  else
    put_at(h.path, bytes, at)
  end
end

@doc """
put_at: bytes put over a part of a file by its path; 0, or the machine's error.
"""
def put_at(path, bytes, at)
  wired(() -> write_bytes(path, bytes, at))[0]
end

def max_of(a, b)
  if a < b
    b
  else
    a
  end
end

def write_next(fd, bytes)
  h = held(fd)
  if h.nil?
    BAD_FILE
  else
    at = if may?(h, "appends")
      file_size(h.path)
    else
      h.at
    end
    why = write_over(fd, at, bytes)
    keep(fd, assoc(h, :at, at + length(bytes)))
    why
  end
end

def cut_to(fd, n)
  h = held(fd)
  if h.nil?
    BAD_FILE
  else
    wired(() -> resize_file(h.path, n))[0]
  end
end

def gone(path)
  if not path_exists(path)
    absent(path)
  elsif is_dir?(path) and length(ls(path)) > 0
    NOT_EMPTY
  else
    wired(() -> rm_rf(path))[0]
  end
end

def folder_made(path)
  if path_exists(path)
    EXISTS
  elsif not is_dir?(folder(path))
    absent(path)
  else
    mkdir(path)
    0
  end
end

def folders_made(path)
  if path_exists(path) and not is_dir?(path)
    EXISTS
  else
    mkdir_p(path)
    0
  end
end

def moved(from, to)
  if not path_exists(from) or not is_dir?(folder(to))
    NOT_FOUND
  else
    rename_file(from, to)
    0
  end
end

def names_in(path)
  if not path_exists(path)
    [absent(path), []]
  elsif not is_dir?(path)
    [NOT_DIR, []]
  else
    [0, map(path_basename, ls(path))]
  end
end

def said(fd, text)
  if fd == 2
    write_stderr(text)
  else
    write_stdout(text)
  end
  0
end

def heard()
  l = read_line_stdin
  if l.nil?
    ""
  else
    "#{l}#{line_break}"
  end
end

VARS = cell(nil)

@doc """
variables: every variable the guest's program was given, as `NAME=value`, in the machine's order, with what the guest itself has changed.
"""
def variables()
  if cell_get(VARS).nil?
    cell_put(VARS, given_variables)
  end
  cell_get(VARS)
end

def given_variables()
  filter(
    (v) -> contains?(v, "="),
    split(exec_capture("env", "-0").stdout, "\u{0}")
  ) rescue
    []
end

@doc """
variable_put: a variable the guest sets for itself and for the programs it starts, or takes away with nil. This program's own stay as they are.

    variable_put("", "x") #=> INVALID
"""
def variable_put(name, value)
  if name == "" or contains?(name, "=")
    INVALID
  else
    others = filter((v) -> not starts_with?(v, "#{name}="), variables)
    cell_put(
      VARS,
      if value.nil?
        others
      else
        append(others, ["#{name}=#{value}"])
      end
    )
    0
  end
end

def setting(name)
  if cell_get(VARS).nil?
    v = getenv(name)
    [v != nil, to_s(v)]
  else
    v = find(cell_get(VARS), (v) -> starts_with?(v, "#{name}="))
    [
      v != nil,
      if v.nil?
        ""
      else
        after_first(v, "=")
      end
    ]
  end
end

def sent(fd, bytes)
  text = bytes_text(bytes) rescue nil
  if text.nil?
    write_bytes(
      if fd == 2
        "/dev/stderr"
      else
        "/dev/stdout"
      end,
      bytes
    )
    0
  else
    said(fd, text)
  end
end

def argument(i)
  xs = cell_get(GIVEN)
  if i >= 0 and i < length(xs)
    [true, xs[i]]
  else
    [false, ""]
  end
end

GIVEN = cell(argv)

@doc """
given: the arguments a program sees as its own.

    given(["a"]) #=> ["a"]
"""
def given(xs)
  cell_put(GIVEN, xs)
end

SELF = bit_and(now_ns, 4_194_303)

@doc """
ran: another program run to its end, no shell between: why it did not start, how it ended, whether its time ran out, and what it said.

    ran("/nowhere/at/all", [], "", [], false, 0)[0] #=> 2
"""
def ran(program, args, dir, vars, alone, limit)
  asked = append([program], args)
  words = if dir == "" and not alone
    asked
  else
    append(
      ["env"],
      append(
        append(
          if alone
            ["-i"]
          else
            []
          end,
          if dir == ""
            []
          else
            ["-C", dir]
          end
        ),
        append(vars, asked)
      )
    )
  end
  got = if limit > 0
    exec_within(limit, *words)
  else
    exec_capture(*words)
  end
  if got.status == 127 and first(words) != program
    [NOT_FOUND, 0, false, "", ""]
  else
    [0, got.status, limit > 0 and got.timed_out, got.stdout, got.stderr]
  end
rescue _
  [NOT_FOUND, 0, false, "", ""]
end

WORDS = {
  "host_run" => ran,
  "host_exists" => (p) -> [0, path_exists(p)],
  "host_read" => whole,
  "host_write" => put_whole,
  "host_status" => status_of,
  "host_open" => (p, how) -> unlocked(p, how.v),
  "host_opened" => opened,
  "host_seek" => sought,
  "host_allowed" => allowed,
  "host_entry" => entry,
  "host_path" => fn(fd)
    if held(fd).nil?
      ""
    else
      held(fd).path
    end
  end,
  "host_read_next" => read_next,
  "host_read_at" => read_from,
  "host_write_next" => write_next,
  "host_write_at" => write_over,
  "host_truncate" => cut_to,
  "host_close" => shut,
  "host_remove" => gone,
  "host_remove_tree" => (p) -> wired(() -> rm_rf(p))[0],
  "host_make_dir" => folder_made,
  "host_make_dirs" => folders_made,
  "host_rename" => moved,
  "host_list" => names_in,
  "host_say" => said,
  "host_put" => sent,
  "host_hear" => () -> heard,
  "host_tty" => is_terminal,
  "host_var" => setting,
  "host_arg" => argument,
  "host_wall" => () -> now_ns,
  "host_cwd" => () -> cwd,
  "host_self" => () -> SELF,
  "host_random" => random_bytes,
  "host_net_listen" => listening,
  "host_net_dial" => dialled,
  "host_net_take" => taken,
  "host_net_port" => port_at,
  "host_net_read" => heard_from,
  "host_net_write" => told_to,
  "host_net_there" => there_now,
  "host_net_rest" => rested,
  "host_net_patient" => patient,
  "host_net_waits" => patient?,
  "host_net_live" => (fd) -> wire_of(fd) != nil
}

test "a pair's two ends each read what the other writes, and one way can end alone"
  ends = paired(nil)
  assert told_to(ends[0], [1, 2]) == [0, 2]
  assert told_to(ends[1], [3]) == [0, 1]
  assert heard_from(ends[1], 8) == [0, [1, 2]]
  assert heard_from(ends[0], 8) == [0, [3]]
  assert heard_from(ends[0], 8) == [LATER, []]
  cut_off(ends[0], true)
  assert heard_from(ends[1], 8) == [0, []]
  assert told_to(ends[0], [1]) == [BROKEN, 0]
  assert told_to(ends[1], [4]) == [0, 1]
  assert heard_from(ends[0], 8) == [0, [4]]
  assert shut(ends[0]) == 0
  assert told_to(ends[1], [5]) == [BROKEN, 0]
  assert shut(ends[1]) == 0
end

test "a file is written, read back by number and removed"
  dir = temp_dir("yado")
  path = "#{dir}/a"
  assert host_word("host_open", [path, {v: "Read"}]) == [NOT_FOUND, 0]
  assert put_whole(path, [1, 2, 3]) == 0
  r = unlocked(path, "ReadWrite")
  assert r[0] == 0
  assert read_next(r[1], 2) == [0, [1, 2]]
  assert read_next(r[1], 9) == [0, [3]]
  assert read_next(r[1], 9) == [0, []]
  assert write_over(r[1], 5, [9]) == 0
  assert whole(path) == [0, [1, 2, 3, 0, 0, 9]]
  assert shut(r[1]) == 0
  assert shut(r[1]) == BAD_FILE
  assert gone(path) == 0
  assert gone(path) == NOT_FOUND
end

test "an open file does only what it was opened for, and its place moves"
  dir = temp_dir("yado")
  path = "#{dir}/a"
  assert opened(path, ["reads"]) == [NOT_FOUND, 0]
  w = opened(path, %w[writes makes fresh])[1]
  assert write_next(w, [1, 2, 3]) == 0
  assert read_from(w, 0, 1) == [BAD_FILE, []]
  assert opened(path, %w[writes makes fresh]) == [EXISTS, 0]
  assert opened(dir, ["writes"]) == [IS_DIR, 0]
  r = opened(path, ["reads"])[1]
  assert write_over(r, 0, [9]) == BAD_FILE
  assert sought(r, -1, 2) == [0, 2]
  assert read_next(r, 9) == [0, [3]]
  assert sought(r, 1, 1) == [0, 4]
  assert sought(r, -1, 0) == [INVALID, 0]
  assert sought(r, 0, 7) == [INVALID, 0]
  assert sought(99, 0, 0) == [BAD_FILE, 0]
  assert read_from(r, -1, 1) == [INVALID, []]
  assert read_from(r, 1, -1) == [0, [2, 3]]
  assert read_from(r, 9, 4) == [0, []]
  assert write_over(w, 9, []) == 0
  assert write_over(w, 9_000_000_000, [1]) == TOO_BIG
  assert whole(path) == [0, [1, 2, 3]]
  a = opened(path, %w[writes appends])[1]
  assert allowed(a) == [0, 6]
  assert allowed(99) == [BAD_FILE, 0]
  assert write_next(a, [4]) == 0
  assert whole(path) == [0, [1, 2, 3, 4]]
end

test "a socket takes a connection, and each side reads what the other wrote"
  l = listening("127.0.0.1:0")[1]
  assert taken(l) == [LATER, 0]
  port = port_at(l)[1]
  assert listening("127.0.0.1:#{port}")[0] > 0
  c = dialled("127.0.0.1:#{port}", 1000)[1]
  assert rested(l, false, 1000)
  s = taken(l)[1]
  assert heard_from(c, 9) == [LATER, []]
  assert not rested(c, false, 0)
  assert told_to(s, [1, 2, 3]) == [0, 3]
  assert rested(c, false, 1000)
  assert there_now(c) == [0, 3]
  assert heard_from(c, 2) == [0, [1, 2]]
  assert heard_from(c, 9) == [0, [3]]
  assert port_at(c) == [NO_ANSWER, 0]
  assert patient?(c)
  assert patient(c, false) == 0
  assert not patient?(c)
  assert shut(s) == 0
  assert rested(c, false, 1000)
  assert heard_from(c, 9) == [0, []]
  assert shut(c) == 0
  assert shut(l) == 0
  assert dialled("127.0.0.1:#{port}", 1000)[0] > 0
end

test "a pipe gives what was written, waits while it is empty, and ends when its writer is shut"
  p = piped
  assert heard_from(p[0], 4) == [LATER, []]
  assert not rested(p[0], false, 1)
  assert rested(p[1], true, 0)
  assert told_to(p[1], [1, 2, 3]) == [0, 3]
  assert there_now(p[0]) == [0, 3]
  assert there_now(p[1]) == [0, 0]
  assert in_sight(p[1], 4) == []
  assert read_next(p[0], 2) == [0, [1, 2]]
  assert told_to(p[0], [1]) == [BAD_FILE, 0]
  assert heard_from(p[1], 1) == [BAD_FILE, []]
  assert shut(p[1]) == 0
  assert heard_from(p[0], 4) == [0, [3]]
  assert heard_from(p[0], 4) == [0, []]
  q = piped
  full = map((_) -> 0, range(PIPE_ROOM + 1))
  assert told_to(q[1], full) == [0, PIPE_ROOM]
  assert told_to(q[1], [1]) == [LATER, 0]
  assert not rested(q[1], true, 0)
  assert shut(q[0]) == 0
  assert told_to(q[1], [1]) == [BROKEN, 0]
  assert taken(q[1]) == [BAD_FILE, 0]
end

test "a number that is no socket is refused, and a file is none"
  dir = temp_dir("yado")
  put_whole("#{dir}/a", [1])
  f = opened("#{dir}/a", ["reads"])[1]
  assert heard_from(f, 1) == [BAD_FILE, []]
  assert told_to(99, [1]) == [BAD_FILE, 0]
  assert taken(99) == [BAD_FILE, 0]
  assert there_now(99) == [BAD_FILE, 0]
  assert port_at(99) == [BAD_FILE, 0]
  assert patient(99, true) == BAD_FILE
  assert why_of("connection timed out") == TOO_LATE
  assert why_of("no number") == IO_FAULT
end

test "an open folder gives its names one at a time, from any place"
  dir = temp_dir("yado")
  put_whole("#{dir}/a", [1])
  mkdir("#{dir}/b")
  d = opened(dir, ["reads"])[1]
  assert entry(d) == [0, true, ".", 1]
  sought(d, 2, 0)
  assert entry(d) == [0, true, "a", 0]
  sought(d, 1, 1)
  assert entry(d) == [0, true, "b", 1]
  sought(d, 1, 1)
  assert entry(d) == [0, false, "", 0]
  assert entry(99) == [BAD_FILE, false, "", 0]
  assert entry(opened("#{dir}/a", ["reads"])[1]) == [NOT_DIR, false, "", 0]
end

test "a way to open a file is known by its name"
  assert HOWS["ReadWriteCreateTrunc"] == %w[reads writes makes empties]
end

test "a name below a file is refused as a file that is no folder"
  dir = temp_dir("yado-below")
  write_file("#{dir}/f", "x")
  below = "#{dir}/f/a/b"
  assert absent(below) == NOT_DIR
  assert absent("#{dir}/a/b") == NOT_FOUND
  assert opened(below, ["reads"]) == [NOT_DIR, 0]
  assert opened(below, %w[writes makes]) == [NOT_DIR, 0]
  assert whole(below) == [NOT_DIR, []]
  assert folder_made(below) == NOT_DIR
  assert first(status_of(below)) == NOT_DIR
  rm_rf(dir)
end

test "a directory refuses what only a file does"
  dir = temp_dir("yado")
  assert whole(dir) == [IS_DIR, []]
  assert folder_made(dir) == EXISTS
  assert folder_made("#{dir}/a/b") == NOT_FOUND
  assert folders_made("#{dir}/a/b") == 0
  assert gone("#{dir}/a") == NOT_EMPTY
  assert names_in(dir) == [0, ["a"]]
  assert names_in("#{dir}/none") == [NOT_FOUND, []]
end

def kind_of(f)
  f()
  nil
rescue e
  e.kind
end

test "a word nobody wrote is refused by name"
  assert kind_of(() -> host_word("host_none", [])) == :unabsorbed
end

test "input, random bytes and the terminal answer", {
  kind: :integration,
  allow: %i[entropy environment terminal]
}
  stdin_push(["one"])
  assert host_word("host_hear", []) == unlines(["one"])
  assert host_word("host_hear", []) == ""
  stdin_pop
  assert length(host_word("host_random", [4])) == 4
  assert host_word("host_tty", [9]) == false
end

test "what a pipe and a wire carry reaches the other side", {
  kind: :integration,
  allow: [:network]
}
  before = length(open_numbers)
  door = listening("127.0.0.1:0")
  [_code, near] = dialled("127.0.0.1:#{port_at(door[1])[1]}", 1000)
  net_wait([[held(door[1]).wire, :read]], 1000)
  far = tcp_accept(held(door[1]).wire)
  [out, in_end] = piped
  other = doubled(in_end)
  assert drop(before, open_numbers) == [door[1], near, out, in_end]
  carried(far, other, :from)
  told_to(near, [1, 2, 3])
  net_wait([[far, :read]], 1000)
  assert heard_from(out, 8) == [0, [1, 2, 3]]
  assert shut(in_end) == 0
  assert heard_from(out, 8) == [LATER, []]
  shut(near)
  net_wait([[far, :read]], 1000) rescue nil
  assert heard_from(out, 8) == [0, []]
  assert shut(out) == 0
  shut(door[1])
  assert length(open_numbers) == before
end

test "ran"
  assert ran("/nowhere/at/all", [], "", [], false, 0)[0] == 2
end

test "given"
  assert given(["a"]) == ["a"]
end

test "a variable the guest sets is seen by the guest, and this program's own stay", {
  kind: :integration,
  allow: %i[environment process]
}
  cell_put(VARS, nil)
  assert setting("YADO_NONE") == [false, ""]
  assert not empty?(variables)
  assert variable_put("YADO_NONE", "a=b") == 0
  assert setting("YADO_NONE") == [true, "a=b"]
  assert getenv("YADO_NONE").nil?
  assert member?("YADO_NONE=a=b", variables)
  assert variable_put("YADO_NONE", nil) == 0
  assert setting("YADO_NONE") == [false, ""]
  assert variable_put("A=B", "x") == INVALID
  cell_put(VARS, nil)
end
