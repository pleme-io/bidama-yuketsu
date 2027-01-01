@moduledoc """
madoguchi (窓口, the counter where calls arrive): the C library by its own names. A Blood program may declare its own service over `pipe` or `kevent64`, so the C name says what is meant. Each name comes down to blue's own words for the machine.

    c_word("labs")(-3) #=> 3
"""

use("hizuke", [:rfc3339_of_ms])
use("kazu", %i[abs max min sum])
use("moji", %i[after_first before_first before_last pad_left])
use("retsu", %i[first take_while])
use("tsugiki/haken")
use("tsugiki/kiokuiki", %i[given poked run_to_zero])
use("tsugiki/mihari")
use("tsugiki/mochimono", %i[setting variable_put])
use("tsugiki/nagare", %i[exit_with fail_with missing trap])

use(
  "tsugiki/yado",
  %i[
    LATER
    SELF
    allowed
    argument
    cut_to
    doubled
    ended?
    entry
    folder_made
    gone
    heard_from
    held
    keep
    numbered
    opened
    patient
    patient?
    piped
    read_from
    read_next
    renumbered
    rested
    sent
    shut
    sought
    there_now
    told_to
    wired
    write_next
    write_over
  ]
)

use(
  "yuketsu/jiban",
  %i[address_of ground number_at number_put text_at text_from text_put]
)

use("yuketsu/junban", %i[pump waited waited_outside])
use("yuketsu/miyaku", %i[NONE made some_of])
use("yuketsu/sanbashi")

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

@doc """
c_ready: wait until a number can be read, or written when `out`. A socket's own limit on the wait ends it as C does, with `EAGAIN`.
"""
def c_ready(fd, out)
  if patient?(fd)
    limit = yuketsu::sanbashi::limit_of(fd, out)
    if limit.nil?
      without_limit(fd, out)
    else
      ends = now_ms + limit
      sure_of_wait(
        () -> rested(fd, out, 0) or now_ms >= ends,
        (ms) -> rested(fd, out, min(ms, max(1, ends - now_ms)))
      )
      if not rested(fd, out, 0)
        c_failed(EAGAIN)
      end
    end
  end
end

def without_limit(fd, out)
  if patient?(fd)
    sure_of_wait(() -> rested(fd, out, 0), (ms) -> rested(fd, out, ms))
  end
end

def sure_of_wait(ready, rest)
  if waited_outside(ready, rest) != 0
    c_failed(ECANCELED)
  end
end

@doc """
c_word: a function of the C library by its C name, or nil. A Blood program may declare its own service over any of them, so the name in C says what is meant, not the service.

    c_word("labs")(-3) #=> 3
"""
def c_word(name)
  if starts_with?(name, "*")
    f = c_word(replace(name, "*", ""))
    if f != nil
      (*xs) -> as_c_string(f(*xs))
    end
  elsif starts_with?(name, "=")
    parts = split(name, "=")
    f = c_word(parts[2])
    if f != nil
      (*xs) -> as_shape(parts[1], f(*xs))
    end
  elsif starts_with?(name, "-")
    f = c_word(drop_first(name))
    if f != nil
      (*xs) -> quiet(f, xs)
    end
  else
    stream_word(name) or
      signal_word(name) or
      file_word(name) or
      path_word(name) or
      socket_word(name) or
      child_word(name) or
      machine_word(name)
  end
end

@doc """
quiet: a C word whose declaration does not say it fails: it answers -1.
"""
def quiet(f, xs)
  f(*xs)
rescue :guest_fail as e
  cell_put(LAST_FAILURE, e.data.p[0])
  -1
end

LAST_FAILURE = cell(0)
FAILURE_AT = cell(nil)

@doc """
failure_kept: where C keeps the number of the last failure: the address of four bytes that hold it now.
"""
def failure_kept()
  if cell_get(FAILURE_AT).nil?
    cell_put(FAILURE_AT, text_put("0000"))
  end
  number_put(cell_get(FAILURE_AT), 4, cell_get(LAST_FAILURE))
  some_of(cell_get(FAILURE_AT))
end

@doc """
as_c_string: a text a C word answers with, where the declaration wants a C string: its bytes in memory and their address. A text inside an option stays inside it.
"""
def as_c_string(v)
  if string?(v)
    made("std.ffi.CStr", "Raw", 0, ["addr"], [text_put(v)])
  elsif map?(v) and length(v.p) == 1 and string?(v.p[0])
    assoc(v, :p, [as_c_string(v.p[0])])
  else
    v
  end
end

@doc """
as_shape: a number a C word answers with, in the record that the declaration's type is; inside an option it stays inside it.
"""
def as_shape(kind, v)
  if number?(v)
    field = if member?(kind, %w[Ptr MutPtr])
      "addr"
    else
      "bits"
    end
    made("std.ffi.#{kind}", nil, 0, [field], [v])
  elsif map?(v) and
      length(v.p) == 1 and
      number?(v.p[0]) and
      v != NONE and
      same_kind?(v)
    assoc(v, :p, [as_shape(kind, v.p[0])])
  else
    v
  end
end

@doc """
same_kind?: whether a value is the option that holds something.
"""
def same_kind?(v)
  assoc(v, :p, [0]) == some_of(0)
end

def drop_first(name)
  replace(name, "-", "")
end

TOLD = [
  "Undefined error: 0",
  "Operation not permitted",
  "No such file or directory",
  "No such process",
  "Interrupted system call",
  "Input/output error",
  "Device not configured",
  "Argument list too long",
  "Exec format error",
  "Bad file descriptor",
  "No child processes",
  "Resource deadlock avoided",
  "Cannot allocate memory",
  "Permission denied",
  "Bad address",
  "Block device required",
  "Resource busy",
  "File exists",
  "Cross-device link",
  "Operation not supported by device",
  "Not a directory",
  "Is a directory",
  "Invalid argument",
  "Too many open files in system",
  "Too many open files",
  "Inappropriate ioctl for device",
  "Text file busy",
  "File too large",
  "No space left on device",
  "Illegal seek",
  "Read-only file system",
  "Too many links",
  "Broken pipe"
]

UMASK = cell(18)
ALL = 9_223_372_036_854_775_807
FLOCKS = cell([])

NAMED_TYPES = {
  file: 32768,
  dir: 16384,
  link: 40960,
  pipe: 4096,
  socket: 49152,
  char_device: 8192,
  block_device: 24576
}

@doc """
sure: 0 for no error, or the error raised as C's.
"""
def sure(code)
  if code != 0
    c_failed(code)
  end
  0
end

@doc """
answered: the value of an answer that starts with an error number, or that error raised as C's.
"""
def answered(row)
  sure(row[0])
  row[1]
end

@doc """
status_or: what the machine keeps about a path, or its error raised as C's.
"""
def status_or(path, follow)
  r = wired(() -> file_status(path, follow))
  sure(r[0])
  r[1]
end

@doc """
told_by: a small program of the machine that changes a path: 0, or `code` as C's error when it refuses.
"""
def told_by(code, *words)
  if not exec_ok?(*words)
    c_failed(code)
  end
  0
end

@doc """
text_path: a path as text, from a text of Blood's or from the address of a C string; an empty one, one with a zero inside or one that is not UTF-8 is C's error.

    text_path("/a/b") #=> "/a/b"
"""
def text_path(path)
  text = if string?(path)
    path
  else
    text_at(path.p[0])
  end
  if text.nil?
    c_failed(92)
  elsif text == ""
    c_failed(2)
  elsif contains?(text, "\u{0}")
    c_failed(22)
  end
  text
end

def beside(fd, path)
  text = text_path(path)
  if starts_with?(text, "/") or fd == -2
    text
  elsif held(fd).nil?
    c_failed(9)
  elsif file_status(held(fd).path).kind != :dir
    c_failed(20)
  else
    "#{held(fd).path}/#{text}"
  end
end

@doc """
stat_words: a file's status as Darwin's `struct stat`, in words of 64 bits.

    first(stat_words({device: 1, kind: :file, mode: 420, links: 1})) #=> 424016351330305
"""
def stat_words(s)
  part = (k) -> get(s, k) or 0
  times = retsu::flat_map(
    %i[accessed modified changed modified],
    fn(k)
      ns = part(k)
      [floor(ns / 1_000_000_000), ns % 1_000_000_000]
    end
  )
  append(
    [
      part(:device) +
        (get(NAMED_TYPES, s.kind) + part(:mode)) * 4_294_967_296 +
        part(:links) * 281_474_976_710_656,
      part(:inode),
      part(:owner) + part(:group) * 4_294_967_296,
      0
    ],
    append(
      times,
      [part(:size), floor((part(:size) + 511) / 512), 4096, 0, 0, 0]
    )
  )
end

def stat_put(out, s)
  v = cell_get(out)
  words = stat_words(s)
  cell_put(out, assoc(v, :p, [append(words, drop(length(words), v.p[0]))]))
  0
end

def fd_status(fd)
  h = held(fd)
  if h.nil? and (fd < 0 or fd > 2)
    c_failed(9)
  elsif h.nil?
    {kind: :char_device, mode: 400}
  elsif h[:sock] != nil or h[:wire] != nil
    {kind: :socket, mode: 438}
  elsif h[:lines] != nil
    {kind: :pipe, mode: 384, size: there_now(fd)[1]}
  else
    status_or(h.path, true)
  end
end

@doc """
with_mode: give what was just made its permission bits, when the machine would not have.
"""
def with_mode(path, mode, plain)
  wants = bit_and(mode, bit_not(cell_get(UMASK)))
  if wants != plain
    told_by(1, "chmod", octal(wants), path)
  end
  0
end

@doc """
octal: a number in base 8.

    octal(420) #=> "644"
"""
def octal(n)
  if n < 8
    to_s(n)
  else
    "#{octal(floor(n / 8))}#{n % 8}"
  end
end

def c_open(path, flags, *mode)
  bare = wired(() -> file_status(path, false))
  seen = wired(() -> file_status(path))
  there = seen[0] == 0
  if not member?(bare[0], [0, 2])
    c_failed(bare[0])
  elsif bare[0] == 0 and bit_and(flags, 2560) == 2560
    c_failed(17)
  elsif bare[0] == 0 and bare[1].kind == :link and bit_and(flags, 256) != 0
    c_failed(62)
  elsif not member?(seen[0], [0, 2])
    c_failed(seen[0])
  end
  if there
    kind = seen[1].kind
    if bit_and(flags, 1_048_576) != 0 and kind != :dir
      c_failed(20)
    elsif kind == :pipe and bit_and(flags, 7) == 5
      c_failed(6)
    elsif kind == :pipe and bit_and(flags, 7) != 4
      missing("a wait on a pipe that has a name")
    end
  end
  r = opened(path, ways_of(flags))
  sure(r[0])
  if not there and length(mode) > 0
    with_mode(path, mode[0], 420)
  end
  r[1]
end

def doubled_from(fd)
  if held(fd) != nil
    doubled(fd)
  elsif fd >= 0 and fd <= 2
    numbered({path: "", can: [], at: 0, std: fd, apart: true})
  else
    c_failed(9)
  end
end

@doc """
stamped: give a path its times of access and change; a part of -1 is now, and one of -2 leaves the time as it is.
"""
def stamped(path, times, follow)
  status_or(path, follow)
  map(
    fn(kv)
      [seconds, part] = kv[1].p
      if part != -2
        words = append(
          [kv[0]],
          if follow
            []
          else
            ["-h"]
          end
        )
        at = if part == -1
          []
        else
          ["-d", "#{clock_text(seconds)}.#{pad_left(to_s(part), 9, "0")}Z"]
        end
        told_by(1, "touch", *append(words, append(at, [path])))
      end
    end,
    [["-a", times.p[0]], ["-m", times.p[1]]]
  )
  0
end

def clock_text(seconds)
  before_first(rfc3339_of_ms(seconds * 1000), ".")
end

def file_word(name)
  if name == "open"
    (path, flags, *mode) -> c_open(text_path(path), flags, *mode)
  elsif name == "openat"
    (fd, path, flags, *mode) -> c_open(beside(fd, path), flags, *mode)
  elsif name == "pread"
    fn(fd, out, at)
      if at < 0
        c_failed(22)
      end
      old = cell_get(out)
      r = read_from(fd, at, length(old))
      sure(r[0])
      cell_put(out, append(r[1], drop(length(r[1]), old)))
      length(r[1])
    end
  elsif name == "pwrite"
    fn(fd, bytes, at)
      sure(write_over(fd, at, bytes))
      length(bytes)
    end
  elsif name == "fstat"
    (fd, out) -> stat_put(out, fd_status(fd))
  elsif name == "stat" or name == "lstat"
    (path, out) -> stat_put(out, status_or(text_path(path), name == "stat"))
  elsif name == "fstatat"
    fn(fd, path, out, how)
      stat_put(out, status_or(beside(fd, path), bit_and(how, 32) == 0))
    end
  elsif name == "getrlimit"
    fn(_which, out)
      cell_put(out, assoc(cell_get(out), :p, [ALL, ALL]))
      0
    end
  elsif name == "futimens"
    fn(fd, times)
      fd_status(fd)
      stamped(held(fd).path, times, true)
    end
  elsif name == "utimensat"
    fn(fd, path, times, how)
      stamped(beside(fd, path), times, bit_and(how, 32) == 0)
    end
  elsif name == "dup"
    doubled_from
  elsif name == "dup2"
    fn(from, to)
      if from == to
        fd_status(from)
        to
      elsif held(from) != nil and held(from)[:std] == to
        shut(to)
        to
      else
        renumbered(doubled_from(from), to)
      end
    end
  elsif name == "blood_arg"
    fn(i)
      [there, text] = argument(i)
      if there
        some_of(text)
      else
        NONE
      end
    end
  elsif name == "fsync" or name == "fdatasync"
    fn(fd)
      fd_status(fd)
      0
    end
  elsif name == "fchmod"
    fn(fd, mode)
      if held(fd).nil?
        c_failed(9)
      end
      told_by(1, "chmod", octal(bit_and(mode, 4095)), held(fd).path)
    end
  elsif name == "flock"
    locked_whole
  elsif name == "fcntl"
    (fd, ask, *arg) -> managed(fd, ask, first(arg) or 0)
  elsif name == "fclonefileat"
    (*_xs) -> c_failed(ENOTSUP)
  elsif name == "__getdirentries64"
    (fd, out, _base) -> listed(fd, out)
  end
end

@doc """
WHERE_IT_IS: Darwin's `F_GETPATH`: the whole path of an open file, with no link in it, put in memory as a C string.
"""
WHERE_IT_IS = 50

def told_where(h, at)
  if h.nil? or h.path == ""
    c_failed(9)
  end
  path = exec_capture("realpath", h.path).stdout
  poked(ground, at, append(text_bytes(trim_line(path)), [0]))
  0
end

@doc """
ROOM_KEPT: Darwin's `F_PREALLOCATE`. It keeps room on the disk and changes neither the file nor its length, so here it only says how much it kept.
"""
ROOM_KEPT = 42

@doc """
RANGE_HELD, RANGE_ASKED: Darwin's `F_OFD_SETLK` and `F_OFD_GETLK`: a lock on a part of a file, held by the open file and not by the program.
"""
RANGE_HELD = 90

RANGE_ASKED = 92
READING = 1
LEFT = 2
WRITING = 3
RANGES = cell([])
NO_LAST = 9_223_372_036_854_775_807

@doc """
ranged: `struct flock` in memory taken as a lock, let go, or asked about. A lock goes when its number is shut.
"""
def ranged(fd, ask, at)
  [from, size, rest_of] = map((i) -> number_at(at + 8 * i, 8), range(3))
  kind = bit_and(shift_right_logical(rest_of, 32), 65535)
  to = if size == 0
    NO_LAST
  else
    from + size
  end
  can = allowed(fd)[1]
  if held(fd).nil? or
      not ask and
        (
          kind == READING and bit_and(can, 1) == 0 or
          kind == WRITING and bit_and(can, 2) == 0
        )
    c_failed(9)
  end
  inode = file_status(held(fd).path).inode
  live = filter((l) -> held(l.fd) != nil, cell_get(RANGES))
  other = find(
    live,
    fn(l)
      kind != LEFT and
        l.fd != fd and
        l.inode == inode and
        l.from < to and
        from < l.to and
        (kind == WRITING or l.kind == WRITING)
    end
  )
  if ask and other != nil
    number_put(at, 8, other.from)
    number_put(
      at + 8,
      8,
      if other.to == NO_LAST
        0
      else
        other.to - other.from
      end
    )
    number_put(at + 16, 8, shift_left(other.kind, 32) + 4_294_967_295)
  elsif ask
    number_put(at + 20, 2, LEFT)
  elsif other != nil
    c_failed(EAGAIN)
  else
    [
      own,
      others
    ] = [
      filter((l) -> l.fd == fd and l.inode == inode, live),
      filter((l) -> l.fd != fd or l.inode != inode, live)
    ]
    taken_now = if kind == LEFT
      []
    else
      [{fd:, inode:, kind:, from:, to:}]
    end
    cell_put(
      RANGES,
      append(
        others,
        retsu::flat_map(own, (l) -> outside(l, from, to)),
        taken_now
      )
    )
  end
  0
end

@doc """
outside: what is left of a lock when a part of it is taken away: none, one or two.

    map((l) -> [l.from, l.to], outside({from: 0, to: 9}, 3, 5)) #=> [[0, 3], [5, 9]]
"""
def outside(l, from, to)
  filter(
    (p) -> p.from < p.to,
    [assoc(l, :to, min(l.to, from)), assoc(l, :from, max(l.from, to))]
  )
end

def trim_line(text)
  if ends_with?(text, line_break)
    before_last(text, line_break)
  else
    text
  end
end

@doc """
locked_whole: `flock`: one number holds a file alone, or many share it. A lock goes when its number is shut.
"""
def locked_whole(fd, how)
  h = held(fd)
  if h.nil?
    c_failed(9)
  end
  s = file_status(h.path)
  others = filter((l) -> l.fd != fd and held(l.fd) != nil, cell_get(FLOCKS))
  alone = bit_and(how, 2) != 0
  if bit_and(how, 8) != 0
    cell_put(FLOCKS, others)
  elsif find(others, (l) -> l.inode == s.inode and (alone or l.alone)) != nil
    if bit_and(how, 4) != 0
      c_failed(EAGAIN)
    elsif waited_outside(
        fn()
          find(
            cell_get(FLOCKS),
            fn(l)
              l.fd != fd and
                held(l.fd) != nil and
                l.inode == s.inode and
                (alone or l.alone)
            end
          ).nil?
        end,
        (ms) -> sleep_ms(min(ms, 2))
      ) != 0
      c_failed(ECANCELED)
    end
    locked_whole(fd, how)
  else
    cell_put(FLOCKS, cons({fd:, inode: s.inode, alone:}, others))
  end
  0
end

def managed(fd, ask, arg)
  h = held(fd)
  if h.nil? and (fd < 0 or fd > 2)
    c_failed(9)
  elsif ask == 1
    if h.nil? or h[:passes] != nil
      0
    else
      1
    end
  elsif ask == 2
    if h != nil and bit_and(arg, 1) == 0
      keep(fd, assoc(h, :passes, true))
    elsif h != nil
      keep(fd, dissoc(h, :passes))
    end
    0
  elsif member?(ask, [51, 85])
    0
  elsif ask == WHERE_IT_IS
    told_where(h, arg)
  elsif ask == ROOM_KEPT
    number_put(arg + 24, 8, number_at(arg + 16, 8))
    0
  elsif member?(ask, [RANGE_HELD, RANGE_ASKED])
    ranged(fd, ask == RANGE_ASKED, arg)
  elsif ask == 3
    can = allowed(fd)[1]
    bit_or(
      if can % 4 == 3
        2
      elsif can % 4 == 2
        1
      else
        0
      end,
      bit_or(
        if can > 3
          8
        else
          0
        end,
        if patient?(fd)
          0
        else
          4
        end
      )
    )
  elsif ask == 4
    if h != nil and (h[:lines] != nil or h[:wire] != nil or h[:sock] != nil)
      sure(patient(fd, bit_and(arg, 4) == 0))
    end
    0
  elsif ask == 0 or ask == 67
    own = doubled(fd)
    keep(own, dissoc(held(own), :apart))
    own
  else
    c_failed(ENOTSUP)
  end
end

@doc """
listed: the names in an open folder as Darwin's `struct dirent`, as many as there is room for.
"""
def listed(fd, out)
  old = cell_get(out)
  bytes = entries_in(fd, length(old), [])
  cell_put(out, append(bytes, drop(length(bytes), old)))
  length(bytes)
end

def entries_in(fd, room, done)
  [code, there, name, _kind] = entry(fd)
  sure(code)
  text = text_bytes(name)
  size = floor((length(text) + 29) / 8) * 8
  if not there
    done
  elsif length(done) + size > room
    if length(done) == 0
      c_failed(22)
    end
    done
  else
    sought(fd, 1, 1)
    row = append(
      [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      append(
        [
          size % 256,
          floor(size / 256),
          length(text) % 256,
          floor(length(text) / 256),
          entry_kind(fd, name)
        ],
        text
      )
    )
    entries_in(fd, room, append(done, append(row, zeros(size - length(row)))))
  end
end

def entry_kind(fd, name)
  s = wired(() -> file_status("#{held(fd).path}/#{name}", false).kind)[1]
  get({dir: 4, link: 10, pipe: 1, socket: 12, char_device: 2}, s) or 8
end

@doc """
path_word: a C word on a path. The same meaning has two names: one takes a path, the other, that ends in `at`, takes the number of an open folder too.
"""
def path_word(name)
  if name == "unlink"
    (path) -> unlinked(text_path(path))
  elsif name == "rmdir"
    (path) -> folder_gone(text_path(path))
  elsif name == "unlinkat"
    fn(fd, path, how)
      if bit_and(how, 128) != 0
        folder_gone(beside(fd, path))
      else
        unlinked(beside(fd, path))
      end
    end
  elsif name == "mkdir"
    (path, mode) -> folder_put(text_path(path), mode)
  elsif name == "mkdirat"
    (fd, path, mode) -> folder_put(beside(fd, path), mode)
  elsif name == "rename"
    (from, to) -> renamed(text_path(from), text_path(to))
  elsif name == "renameat"
    (near, from, far, to) -> renamed(beside(near, from), beside(far, to))
  elsif name == "renamex_np"
    (from, to, how) -> renamed_as(text_path(from), text_path(to), how)
  elsif name == "renameatx_np"
    fn(near, from, far, to, how)
      renamed_as(beside(near, from), beside(far, to), how)
    end
  elsif name == "link"
    (from, to) -> linked(text_path(from), text_path(to), false)
  elsif name == "linkat"
    fn(near, from, far, to, how)
      linked(beside(near, from), beside(far, to), bit_and(how, 64) != 0)
    end
  elsif name == "symlink"
    (target, path) -> pointed(text_path(target), text_path(path))
  elsif name == "symlinkat"
    (target, fd, path) -> pointed(text_path(target), beside(fd, path))
  elsif name == "readlink"
    (path, out) -> link_read(text_path(path), out)
  elsif name == "readlinkat"
    (fd, path, out) -> link_read(beside(fd, path), out)
  elsif name == "faccessat"
    (fd, path, mode, _how) -> reachable(beside(fd, path), mode)
  elsif name == "chmod"
    fn(path, mode)
      at = text_path(path)
      status_or(at, true)
      told_by(1, "chmod", octal(bit_and(mode, 4095)), at)
    end
  elsif name == "fchmodat"
    fn(fd, path, mode, how)
      at = beside(fd, path)
      status_or(at, bit_and(how, 32) == 0)
      told_by(1, "chmod", octal(bit_and(mode, 4095)), at)
    end
  elsif name == "mkfifo"
    fn(path, mode)
      at = text_path(path)
      free(at)
      told_by(2, "mkfifo", at)
      with_mode(at, mode, 420)
    end
  elsif name == "umask"
    fn(mask)
      old = cell_get(UMASK)
      cell_put(UMASK, bit_and(mask, 511))
      old
    end
  elsif name == "getcwd"
    fn(out)
      old = cell_get(out)
      bytes = append(text_bytes(cwd), [0])
      if length(bytes) > length(old)
        0
      else
        cell_put(out, append(bytes, drop(length(bytes), old)))
        1
      end
    end
  end
end

def unlinked(path)
  if status_or(path, false).kind == :dir
    c_failed(1)
  end
  sure(wired(() -> rm(path))[0])
end

def folder_gone(path)
  if status_or(path, false).kind != :dir
    c_failed(20)
  end
  sure(gone(path))
end

def folder_put(path, mode)
  free(path)
  sure(folder_made(path))
  with_mode(path, mode, 493)
end

def linked(from, to, follow)
  if status_or(from, follow).kind == :dir
    c_failed(1)
  end
  free(to)
  told_by(
    1,
    "ln",
    if follow
      "-L"
    else
      "-P"
    end,
    from,
    to
  )
end

def pointed(target, path)
  free(path)
  told_by(13, "ln", "-s", target, path)
end

def link_read(path, out)
  if status_or(path, false).kind != :link
    c_failed(22)
  end
  old = cell_get(out)
  bytes = take(
    length(old),
    text_bytes(exec_capture("readlink", "-n", path).stdout)
  )
  cell_put(out, append(bytes, drop(length(bytes), old)))
  length(bytes)
end

def reachable(path, mode)
  status_or(path, true)
  map(
    fn(kv)
      if bit_and(mode, kv[0]) != 0
        told_by(13, "test", kv[1], path)
      end
    end,
    [[4, "-r"], [2, "-w"], [1, "-x"]]
  )
  0
end

def free(path)
  r = wired(() -> file_status(path, false))
  if r[0] == 0
    c_failed(17)
  elsif r[0] != 2
    c_failed(r[0])
  end
end

def renamed(from, to)
  a = status_or(from, false)
  b = wired(() -> file_status(to, false))
  if b[0] == 0 and a.kind == :dir and b[1].kind != :dir
    c_failed(20)
  elsif b[0] == 0 and a.kind != :dir and b[1].kind == :dir
    c_failed(21)
  end
  placed(from, to)
end

def placed(from, to)
  sure(wired(() -> rename_file(from, to))[0])
end

@doc """
renamed_as: a rename that refuses a name already taken when `how` holds 4, or that swaps the two when it holds 2.
"""
def renamed_as(from, to, how)
  if bit_and(how, 4) != 0
    free(to)
    renamed(from, to)
  elsif bit_and(how, 2) != 0
    a = status_or(from, false)
    b = status_or(to, false)
    if a.inode != b.inode or a.device != b.device
      aside = "#{to}.#{now_ns}"
      placed(to, aside)
      placed(from, to)
      placed(aside, from)
    end
    0
  else
    renamed(from, to)
  end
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
    fn(fd, data, *count)
      bytes = small_bytes(data)
      written(
        fd,
        if length(count) == 0
          bytes
        else
          take(count[0], bytes)
        end
      )
    end
  elsif name == "writev"
    fn(fd, parts, *_)
      bytes = if map?(parts)
        append(
          bytes_there(parts.p[0], parts.p[1]),
          bytes_there(parts.p[2], parts.p[3])
        )
      else
        retsu::flat_map(parts, (p) -> p)
      end
      written(fd, bytes)
    end
  elsif name == "read"
    fn(fd, out, *asked)
      count = first(asked) or length(small_bytes(cell_get(out)))
      c_ready(fd, false)
      r = heard_from(fd, count)
      if r[0] == 9
        r = read_next(fd, count)
      end
      if r[0] != 0
        c_failed(r[0])
      end
      old = small_bytes(cell_get(out))
      bytes_put(out, append(r[1], drop(length(r[1]), old)))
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

PEER_PROCESS = [0, 2]

@doc """
socket_word: the C words for sockets. A `sockaddr` is the parts of the guest's own struct.
"""
def socket_word(name)
  if name == "socketpair"
    fn(family, kind, _, out)
      ends = answered(yuketsu::sanbashi::joined_pair(family, kind))
      cell_put(out, assoc(cell_get(out), :p, ends))
      0
    end
  elsif name == "__error"
    () -> failure_kept
  elsif name == "sendfile"
    poured_out
  elsif name == "sendmsg"
    fn(fd, message, flags)
      if message.p[0] != 0 or message.p[6] != 0
        missing("a `sendmsg` that names an address or carries more than bytes")
      end
      rows = range(message.p[4])
      at = message.p[3]
      socket_told(
        fd,
        retsu::flat_map(
          rows,
          fn(i)
            bytes_there(
              number_at(at + 16 * i, 8),
              number_at(at + 16 * i + 8, 8)
            )
          end
        ),
        flags,
        nil
      )
    end
  elsif name == "socket"
    (family, kind, _) -> answered(yuketsu::sanbashi::opened_as(family, kind))
  elsif name == "bind"
    (fd, addr, _) -> sure(yuketsu::sanbashi::bound(fd, addr.p))
  elsif name == "listen"
    (fd, _) -> sure(yuketsu::sanbashi::listening_at(fd))
  elsif name == "accept"
    fn(fd, addr, size)
      without_limit(fd, false)
      r = yuketsu::sanbashi::met(fd)
      sure(r[0])
      address_put(addr, size, r[2])
      r[1]
    end
  elsif name == "connect"
    (fd, addr, _) -> sure(yuketsu::sanbashi::reached(fd, addr.p))
  elsif name == "getsockname" or name == "getpeername"
    fn(fd, addr, size)
      there = answered(yuketsu::sanbashi::end_named(fd, name == "getpeername"))
      address_put(addr, size, there)
      0
    end
  elsif name == "shutdown"
    (fd, how) -> sure(yuketsu::sanbashi::half_shut(fd, how))
  elsif name == "setsockopt"
    fn(fd, level, option, value, size)
      v = first(value.p)
      bytes = if list?(v)
        take(size, v)
      else
        yuketsu::sanbashi::word_bytes(v, 4)
      end
      sure(yuketsu::sanbashi::option_put(fd, level, option, bytes))
    end
  elsif name == "getsockopt"
    fn(fd, level, option, value, size)
      word = if [level, option] == PEER_PROCESS
        me = cell_get(SELF_HERE)
        pid = answered(yuketsu::sanbashi::other_process(fd, me))
        yuketsu::sanbashi::word_bytes(pid, 4)
      else
        answered(yuketsu::sanbashi::option_at(fd, level, option))
      end
      n = length(word)
      v = cell_get(value)
      cell_put(value, assoc(v, :p, [append(word, drop(n, v.p[0]))]))
      cell_put(size, assoc(cell_get(size), :p, [n]))
      0
    end
  elsif name == "getpeereid"
    fn(fd, owner, group)
      answered(yuketsu::sanbashi::other_process(fd, cell_get(SELF_HERE)))
      cell_put(owner, number_said("id", "-u"))
      cell_put(group, number_said("id", "-g"))
      0
    end
  elsif name == "send"
    (fd, data, flags) -> socket_told(fd, data, flags, nil)
  elsif name == "sendto"
    fn(fd, data, flags, addr, _)
      socket_told(fd, data, flags, yuketsu::sanbashi::address_text(addr.p))
    end
  elsif name == "recv"
    (fd, out, flags) -> socket_heard(fd, out, flags)[0]
  elsif name == "recvfrom"
    fn(fd, out, flags, addr, size)
      r = socket_heard(fd, out, flags)
      address_put(addr, size, r[1])
      r[0]
    end
  end
end

def bytes_there(at, n)
  map((i) -> number_at(at + i, 1), range(n))
end

@doc """
poured_out: `sendfile` as Darwin has it: a file's bytes from a place into a socket, with the count that went in `size` even when it fails.
"""
def poured_out(file, fd, at, size, _, _)
  want = cell_get(size)
  cell_put(size, 0)
  if yuketsu::sanbashi::socket_at(fd).nil?
    c_failed(yuketsu::sanbashi::missing_socket(fd))
  end
  poured(
    fd,
    answered(
      read_from(
        file,
        at,
        if want == 0
          HIGHEST
        else
          want
        end
      )
    ),
    size
  )
end

HIGHEST = 9_223_372_036_854_775_807

def poured(fd, bytes, size)
  if length(bytes) > 0
    n = socket_told(fd, bytes, 0, nil)
    cell_put(size, cell_get(size) + n)
    poured(fd, drop(n, bytes), size)
  else
    0
  end
end

PEEK = 2
AT_ONCE = 128

def socket_ready(fd, out, flags)
  if bit_and(flags, AT_ONCE) == 0
    c_ready(fd, out)
  end
end

def socket_told(fd, data, flags, there)
  socket_ready(fd, true, flags)
  answered(yuketsu::sanbashi::told(fd, small_bytes(data), there))
end

def socket_heard(fd, out, flags)
  socket_ready(fd, false, flags)
  old = small_bytes(cell_get(out))
  r = yuketsu::sanbashi::heard_by(fd, length(old), bit_and(flags, PEEK) != 0)
  sure(r[0])
  bytes_put(out, append(r[1], drop(length(r[1]), old)))
  [length(r[1]), r[2]]
end

def bytes_put(out, bytes)
  old = cell_get(out)
  cell_put(
    out,
    if map?(old)
      assoc(old, :p, bytes)
    else
      bytes
    end
  )
end

@doc """
address_put: an address written in the guest's `sockaddr`, with its length beside it. No address leaves both as they are.
"""
def address_put(addr, size, text)
  if text != nil
    v = cell_get(addr)
    parts = yuketsu::sanbashi::address_parts(text, length(v.p[4]))
    cell_put(addr, assoc(v, :p, parts))
    cell_put(size, assoc(cell_get(size), :p, [parts[0]]))
  end
end

def written(fd, bytes)
  c_ready(fd, true)
  h = held(fd)
  r = if h.nil? and (fd == 1 or fd == 2)
    [sent(fd, bytes), length(bytes)]
  elsif h != nil and h[:std] != nil
    [sent(h.std, bytes), length(bytes)]
  else
    told_to(fd, bytes)
  end
  if r[0] == 9
    r = [write_next(fd, bytes), length(bytes)]
  end
  if r[0] != 0
    c_failed(r[0])
  end
  r[1]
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
      if pid == cell_get(SELF_HERE)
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
  elsif name == "sigprocmask" or name == "pthread_sigmask"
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
    () -> cell_get(SELF_HERE)
  elsif name == "getppid"
    fn()
      if cell_get(SELF_HERE) == SELF
        1
      else
        SELF
      end
    end
  elsif name == "fork"
    () -> forked
  elsif name == "_exit" or name == "exit"
    (status) -> exit_with(status)
  elsif name == "alarm"
    (_seconds) -> 0
  elsif name == "usleep"
    fn(us)
      waited(() -> false, us * 1000)
      0
    end
  elsif name == "sched_yield"
    fn()
      pump
      0
    end
  elsif name == "pthread_self"
    () -> 1
  elsif name == "nanosleep"
    fn(wish, rest)
      p = cell_get(wish).p
      if p[0] < 0 or p[1] < 0 or p[1] >= 1_000_000_000
        c_failed(22)
      end
      waited(() -> false, p[0] * 1_000_000_000 + p[1])
      cell_put(rest, assoc(cell_get(rest), :p, [0, 0]))
      0
    end
  elsif name == "getentropy"
    fn(out)
      n = length(small_bytes(cell_get(out)))
      if n > 256
        c_failed(5)
      end
      bytes_put(out, random_bytes(n))
      0
    end
  elsif name == "strchr"
    (text, byte) -> found_byte(c_address(text), byte % 256, c_length(text) + 1)
  elsif name == "memchr"
    (text, byte, n) -> found_byte(c_address(text), byte % 256, count_of(n))
  elsif name == "strstr"
    fn(text, part)
      if contains?(c_text(text), c_text(part))
        before = first(split(c_text(text), c_text(part)))
        some_of(c_address(text) + length(text_bytes(before)))
      else
        NONE
      end
    end
  elsif name == "memmem"
    fn(hay, needle)
      at = place_in(small_bytes(hay), small_bytes(needle), 0)
      if at.nil?
        NONE
      else
        some_of(address_of(hay, nil) + at)
      end
    end
  elsif name == "posix_memalign"
    fn(out, align, size)
      n = count_of(align)
      if n < 8 or bit_and(n, n - 1) != 0
        22
      elsif count_of(size) < 0 or count_of(size) > 1_099_511_627_776
        12
      else
        at = yuketsu::jiban::room_put(count_of(size), n)
        cell_put(out, some_of(as_shape("Ptr", at)))
        0
      end
    end
  elsif name == "free"
    (p) -> yuketsu::jiban::room_back(c_address(p))
  elsif name == "memset"
    fn(at, byte, n)
      map((i) -> number_put(at.p[0] + i, 1, byte % 256), range(count_of(n)))
      at.p[0]
    end
  elsif name == "strerror"
    (code) -> TOLD[code] or "Unknown error: #{code}"
  elsif name == "strlen"
    c_length
  elsif name == "getenv"
    fn(name)
      v = setting(c_text(name))
      if v[0]
        some_of(v[1])
      else
        NONE
      end
    end
  elsif name == "setenv"
    fn(name, value, over)
      if over != 0 or not setting(c_text(name))[0]
        vars_put(c_text(name), c_text(value))
      else
        0
      end
    end
  elsif name == "unsetenv"
    (name) -> vars_put(c_text(name), nil)
  elsif name == "geteuid"
    () -> number_said("id", "-u")
  elsif name == "getegid"
    () -> number_said("id", "-g")
  elsif name == "labs"
    fn(v)
      if map?(v)
        assoc(v, :p, [abs(v.p[0])])
      else
        abs(v)
      end
    end
  elsif name == "uname"
    fn(out)
      v = cell_get(out)
      cell_put(out, assoc(v, :p, [named(length(v.p[0]))]))
      0
    end
  elsif name == "getloadavg"
    fn(out, n)
      loads = map(to_float, take(3, moji::words(busy_text)))
      v = cell_get(out)
      cell_put(out, assoc(v, :p, [append(take(n, loads), drop(n, v.p[0]))]))
      n
    end
  end
end

LOADS = "/proc/loadavg"

def vars_put(name, value)
  done = variable_put(name, value)
  yuketsu::jiban::environ_stale
  sure(
    if done
      0
    else
      tsugiki::yado::INVALID
    end
  )
end

@doc """
c_text: a text argument of a C word: a text of Blood's, or the address of a C string, by itself or inside the one field of a pointer type.
"""
def c_text(v)
  if string?(v)
    v
  elsif map?(v)
    c_text(v.p[0])
  elsif list?(v)
    text_from(take_while((b) -> b != 0, v))
  else
    text_at(v)
  end
end

@doc """
c_address: where a C string is in memory; a text that is not there yet is put there.
"""
def c_address(v)
  if string?(v)
    text_put(v)
  elsif map?(v)
    c_address(v.p[0])
  else
    v
  end
end

@doc """
place_in: where a run of bytes first stands in another, nil when it does not.

    place_in([1, 2, 3], [2, 3], 0) #=> 1
"""
def place_in(hay, needle, at)
  if length(needle) > length(hay) - at
    nil
  elsif take(length(needle), drop(at, hay)) == needle
    at
  else
    place_in(hay, needle, at + 1)
  end
end

def found_byte(at, byte, n)
  if n <= 0
    NONE
  elsif number_at(at, 1) == byte
    some_of(at)
  else
    found_byte(at + 1, byte, n - 1)
  end
end

def c_length(v)
  if string?(v)
    length(text_bytes(v))
  elsif map?(v)
    c_length(v.p[0])
  else
    length(run_to_zero(ground, v))
  end
end

def busy_text()
  if path_exists(LOADS)
    bytes_text(read_bytes(LOADS))
  else
    replace(replace(said_by("sysctl", "-n", "vm.loadavg"), "{", ""), "}", "")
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

MANY_HERE = cell(nil)
SELF_HERE = cell(SELF)

@doc """
copied: C's `fork`, for a `let` whose value asks for it. `rest` is the rest of the block as a function of that value. It runs first as the copy, where `fork` answered 0, on a state of its own that `kept` puts back, and then here, where `fork` answered the copy's number.
"""
def copied(value, rest, kept)
  mem = ground
  back = kept()
  pid = tsugiki::nagare::after(
    fn()
      tsugiki::haken::copied(
        append(
          [
            ASKED,
            BLOCKED,
            FLOCKS,
            MANNERS,
            SELF_HERE,
            UMASK,
            WAITING,
            mem,
            tsugiki::mochimono::VARS,
            yuketsu::jiban::SCOPES
          ],
          yuketsu::junban::held_cells
        ),
        fn()
          yuketsu::junban::alone
          cell_put(SELF_HERE, SELF + 1)
          cell_put(MANY_HERE, 0)
          rest(value())
        end
      )
    end,
    back
  )
  cell_put(MANY_HERE, pid)
  rest(value())
end

def forked()
  n = cell_get(MANY_HERE)
  if n.nil?
    missing("a `fork` whose answer no `let` holds")
  end
  cell_put(MANY_HERE, nil)
  n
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
  allow: %i[clock network]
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
  none = NONE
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
  allow: %i[clock network]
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
  allow: %i[network process]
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
  allow: %i[clock network]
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

test "an open file says its whole path with no link in it, and room kept changes no length", {
  kind: :integration,
  allow: %i[entropy filesystem process]
}
  dir = temp_dir("madoguchi-where")
  write_file("#{dir}/f", "abc")
  c_word("symlink")("f", "#{dir}/l")
  ask = c_word("fcntl")
  fd = opened("#{dir}/l", ["reads"])[1]
  at = given(ground, 1024)
  assert ask(fd, WHERE_IT_IS, at) == 0
  assert text_at(at) == trim_line(exec_capture("realpath", "#{dir}/f").stdout)
  assert refusal(() -> ask(9999, WHERE_IT_IS, at)) == 9
  number_put(at + 16, 8, 500)
  assert ask(fd, ROOM_KEPT, at) == 0
  assert number_at(at + 24, 8) == 500
  assert file_size("#{dir}/f") == 3
  rm_rf(dir)
end

test "a part of a file is locked by one number, asked about, and let go in part", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  dir = temp_dir("madoguchi-range")
  write_file("#{dir}/f", "abc")
  [
    a,
    b,
    r
  ] = [
    opened("#{dir}/f", %w[reads writes])[1],
    opened("#{dir}/f", %w[reads writes])[1],
    opened("#{dir}/f", ["reads"])[1]
  ]
  at = given(ground, 24)
  asked = fn(fd, ask, kind, from, size)
    number_put(at, 8, from)
    number_put(at + 8, 8, size)
    number_put(at + 16, 8, shift_left(kind, 32))
    c_word("fcntl")(fd, ask, at)
    [number_at(at + 20, 2), number_at(at, 8), number_at(at + 8, 8)]
  end
  says = (fd, kind, from, size) -> asked(fd, RANGE_ASKED, kind, from, size)
  sets = (fd, kind, from, size) -> asked(fd, RANGE_HELD, kind, from, size)
  sets(a, WRITING, 10, 10)
  assert says(b, READING, 0, 11) == [WRITING, 10, 10]
  assert says(b, WRITING, 0, 10)[0] == LEFT
  assert says(b, WRITING, 20, 0)[0] == LEFT
  assert says(a, WRITING, 0, 0)[0] == LEFT
  assert refusal(() -> sets(b, WRITING, 19, 1)) == EAGAIN
  sets(a, LEFT, 12, 3)
  assert sets(b, WRITING, 12, 3)[0] == WRITING
  assert says(b, READING, 11, 1) == [WRITING, 10, 2]
  assert says(b, READING, 15, 9) == [WRITING, 15, 5]
  sets(a, READING, 100, 0)
  assert sets(r, READING, 100, 5)[0] == READING
  assert says(b, WRITING, 200, 1) == [READING, 100, 0]
  assert refusal(() -> sets(r, WRITING, 300, 1)) == 9
  shut(a)
  shut(r)
  assert says(b, WRITING, 0, 0)[0] == LEFT
  rm_rf(dir)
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

test "the machine says what it is", {
  kind: :integration,
  allow: %i[clock entropy filesystem process]
}
  out = cell(made("U", nil, 0, ["bytes"], [zeros(1536)]))
  assert c_word("uname")(out) == 0
  assert length(cell_get(out).p[0]) == 1536
  assert cell_get(out).p[0][1024] > 0
  assert c_word("geteuid")() >= 0
  assert c_word("getegid")() >= 0
  draw = cell(zeros(16))
  assert c_word("getentropy")(draw) == 0
  assert cell_get(draw) != zeros(16)
  assert refusal(() -> c_word("getentropy")(cell(zeros(257)))) == 5
  place = text_put("abcd")
  assert c_word("memset")(made("P", nil, 0, ["addr"], [place]), 122, 2) == place
  assert text_at(place) == "zzcd"
  assert c_word("=Ptr=-strchr")(place, 99).p[0].p == [place + 2]
  assert c_word("strchr")(place, 0) == some_of(place + 4)
  assert c_word("memchr")(place, 100, 3) == NONE
  assert c_word("strstr")(place, "cd") == some_of(place + 2)
  assert c_word("strstr")(place, "x") == NONE
  assert c_word("=CSize=-strlen")(place).p == [4]
  got = cell(NONE)
  assert c_word("posix_memalign")(got, 64, 10) == 0
  assert cell_get(got).p[0].p[0] % 64 == 0
  c_word("free")(cell_get(got).p[0])
  assert c_word("posix_memalign")(got, 3, 10) == 22
  assert c_word("sched_yield")() == 0
  loads = cell(made("L", nil, 0, ["vals"], [[0.0, 0.0, 0.0]]))
  assert c_word("getloadavg")(loads, 3) == 3
  assert length(cell_get(loads).p[0]) == 3
end

test "a program sent out answers through a pipe and says how it ended", {
  kind: :integration,
  allow: %i[clock filesystem network process]
}
  words = (_names) -> cell(made("W", nil, 0, ["words"], [zeros(12)]))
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
      some_of(cell_get(asks)),
      NONE,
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
  assert run("while :; do :; done") == 0
  other = cell_get(pid).p[0]
  assert c_word("waitpid")(other, status, 1) == 0
  assert c_word("kill")(-other, 9) == 0
  c_word("waitpid")(other, status, 0)
  assert cell_get(status).p[0] == 9
  assert c_word("-kill")(other, 0) == -1
  assert c_word("posix_spawnp")(
    pid,
    "/nowhere/at/all",
    some_of(cell_get(asks)),
    nil,
    ["x"],
    []
  ) == 2
end

test "a file by the C library's names", {
  kind: :integration,
  allow: %i[clock filesystem network process]
}
  at = temp_dir("madoguchi")
  path = "#{at}/a"
  fd = c_word("open")(path, 1538, 384)
  assert c_word("write")(fd, [104, 105]) == 2
  assert c_word("writev")(fd, [[33], [34, 35]]) == 3
  assert c_word("pwrite")(fd, [72], 0) == 1
  out = cell(zeros(4))
  assert c_word("pread")(fd, out, 1) == 4
  assert cell_get(out) == [105, 33, 34, 35]
  st = cell(made("std.sys.CStat", nil, 0, ["words"], [zeros(18)]))
  assert c_word("fstat")(fd, st) == 0
  assert cell_get(st).p[0][12] == 5
  assert floor(cell_get(st).p[0][0] / 4_294_967_296) % 65536 == 32768 + 384
  assert c_word("fsync")(fd) == 0
  other = c_word("open")(path, 0)
  fd2 = c_word("open")(path, 0)
  spec = (n, part) -> made("std.os.Timespec", nil, 0, %w[sec nsec], [n, part])
  stamps = made(
    "std.os.FileTimes",
    nil,
    0,
    %w[access modified],
    [spec(0, -2), spec(1_577_934_245, 7)]
  )
  assert c_word("flock")(fd, 6) == 0
  assert refusal(() -> c_word("flock")(other, 5)) == EAGAIN
  assert c_word("close")(fd) == 0
  assert c_word("flock")(other, 5) == 0
  assert c_word("fcntl")(other, 3) == 0
  assert c_word("close")(other) == 0
  again = c_word("dup2")(fd2, 0)
  assert again == 0
  assert c_word("read")(0, out) == 4
  assert c_word("close")(0) == 0
  assert c_word("futimens")(fd2, stamps) == 0
  assert file_status(path).modified == 1_577_934_245_000_000_007
  assert refusal(() -> c_word("fsync")(fd)) == 9
end

test "names in a folder by the C library's names", {
  kind: :integration,
  allow: %i[clock filesystem network process]
}
  at = temp_dir("madoguchi")
  c_word("mkdir")("#{at}/d", 448)
  c_word("symlink")("d", "#{at}/l")
  assert refusal(() -> c_word("symlink")("d", "#{at}/l")) == 17
  out = cell(zeros(8))
  assert c_word("readlink")("#{at}/l", out) == 1
  assert first(cell_get(out)) == 100
  assert refusal(() -> c_word("readlink")("#{at}/d", out)) == 22
  assert refusal(() -> c_word("open")("#{at}/l", 256)) == 62
  assert refusal(() -> c_word("unlink")("#{at}/d")) == 1
  assert refusal(() -> c_word("rmdir")("#{at}/l")) == 20
  fd = c_word("open")(at, 1_048_576)
  names = cell(zeros(200))
  st = cell(made("std.sys.CStat", nil, 0, ["words"], [zeros(18)]))
  assert c_word("__getdirentries64")(fd, names, nil) == 96
  assert cell_get(names)[20 + 48] == 4
  assert cell_get(names)[20 + 72] == 10
  assert c_word("__getdirentries64")(fd, names, nil) == 0
  assert c_word("fstatat")(fd, "l", st, 32) == 0
  assert floor(cell_get(st).p[0][0] / 4_294_967_296) % 65536 >= 40960
  assert c_word("mkdirat")(fd, "e", 448) == 0
  assert refusal(() -> c_word("mkdirat")(fd, "e", 448)) == 17
  assert c_word("unlinkat")(fd, "e", 128) == 0
  c_word("close")(fd)
  assert refusal(() -> c_word("openat")(fd, "d", 0)) == 9
  assert c_word("renamex_np")("#{at}/d", "#{at}/l", 2) == 0
  assert c_word("renamex_np")("#{at}/l", "#{at}/l", 2) == 0
  assert refusal(() -> c_word("open")("#{at}/d", 2562, 384)) == 17
  assert file_status("#{at}/l", false).kind == :dir
  assert refusal(() -> c_word("renamex_np")("#{at}/d", "#{at}/l", 4)) == 17
  assert c_word("umask")(63) == 18
  assert c_word("umask")(18) == 63
  c_word("mkfifo")("#{at}/p", 384)
  assert file_status("#{at}/p").mode == 384
end

test "a text of C's comes back as an address where the declaration wants a C string"
  p = c_word("*strerror")(2)
  assert text_at(p.p[0]) == "No such file or directory"
  assert c_word("strlen")(p) == 25
  assert c_word("strlen")("é") == 2
  assert c_word("strerror")(9999) == "Unknown error: 9999"
  assert c_word("*-setenv")("MADOGUCHI_X", "1", 1) == 0
  assert text_at(c_word("*-getenv")("MADOGUCHI_X").p[0].p[0]) == "1"
  assert c_word("setenv")("MADOGUCHI_X", "2", 0) == 0
  assert c_word("getenv")("MADOGUCHI_X").p == ["1"]
  assert c_word("unsetenv")("MADOGUCHI_X") == 0
  assert c_word("*-getenv")("MADOGUCHI_X") == NONE
  assert refusal(() -> c_word("setenv")("A=B", "1", 1)) == 22
end

test "joined sockets take two buffers from memory and a file's bytes, and the last failure stays to be read", {
  kind: :integration,
  allow: %i[clock filesystem network]
}
  pair = cell(made("UnixFdPair", nil, 0, %w[first second], [0, 0]))
  assert c_word("socketpair")(1, 1, 0, pair) == 0
  ends = cell_get(pair).p
  at = text_put("abcde")
  iov = made(
    "NetIov2",
    nil,
    0,
    %w[a_base a_len b_base b_len],
    [at, 2, at + 3, 2]
  )
  assert c_word("writev")(ends[0], iov, 2) == 4
  out = cell(zeros(8))
  assert c_word("recv")(ends[1], out, 0) == 4
  assert take(4, cell_get(out)) == text_bytes("abde")
  path = "#{temp_dir("madoguchi")}/poured"
  write_file(path, "0123456789")
  file = c_word("open")(path, 0)
  size = cell(3)
  assert c_word("-sendfile")(file, ends[0], 4, size, 0, 0) == 0
  assert cell_get(size) == 3
  assert c_word("recv")(ends[1], out, 0) == 3
  assert take(3, cell_get(out)) == text_bytes("456")
  assert c_word("close")(ends[1]) == 0
  assert c_word("-sendfile")(file, ends[0], 0, size, 0, 0) == -1
  place = c_word("=Ptr=-__error")().p[0].p[0]
  assert number_at(place, 4) == 32
  fcntl = c_word("fcntl")
  assert fcntl(ends[0], 1, 0) == 1
  assert fcntl(ends[0], 2, 0) == 0
  assert fcntl(ends[0], 1, 0) == 0
  assert fcntl(ends[0], 2, 1) == 0
  assert fcntl(ends[0], 1, 0) == 1
  fresh = c_word("socket")(2, 1, 0)
  assert fcntl(fresh, 4, 4) == 0
  assert bit_and(fcntl(fresh, 3, 0), 4) == 4
  assert map(c_word("close"), [ends[0], file, fresh]) == [0, 0, 0]
end

test "a copy of the program answers its own number, and leaves this one as it was", {
  kind: :integration,
  allow: %i[clock network process]
}
  me = c_word("getpid")()
  told = cell([])
  pid = copied(
    () -> c_word("fork")(),
    fn(n)
      if n == 0
        cell_put(told, [c_word("getpid")() != me, c_word("getppid")() == me])
        c_word("umask")(0)
        c_word("_exit")(1)
      end
      n
    end,
    () -> () -> nil
  )
  assert cell_get(told) == [true, true]
  assert c_word("getpid")() == me
  assert waited_for(pid, false).status == 1
  assert cell_get(UMASK) == 18
end
