@moduledoc """
jiban (地盤, the ground): the words Blood's own runtime asks of the machine about memory, answered on a `tsugiki/kiokuiki` when `at.memory` is `addressed`. Blood's runtime then runs as written, on addresses. A text or a list blue holds has no address of its own, so asking for one makes a copy in memory.

    width_of("u32") #=> 4
"""

use("kazu", [:min])
use("moji", %i[after_first before_first])
use("retsu", %i[first flat_map last])
use("tsugiki/haba", %i[INTS bits_of fit of_bits wrapping])

use(
  "tsugiki/kiokuiki",
  %i[
    blank
    freed
    fresh
    given
    lent
    lent_at
    lent_items
    lent_side_by_side
    moved
    order
    peek
    peeked
    poke
    poked
    protect
    run_to_zero
    there?
  ]
)

use("tsugiki/mochimono", [:variables])
use("tsugiki/nagare", %i[after missing trap])
use("tsugiki/namamoji", %i[raw_bytes raw_text])

use("tsugiki/yado", %i[allowed argument held put_at read_from])
use("yuketsu/junban", %i[LOOKS by_itself? looked pump turn_word waited])
use("yuketsu/miyaku", %i[IN_PLACE inside made merged provided quiet])

TLS = 65536

ROOT = 131_072

STATE = 196_608

PAGE = 16384

DEADLINES = [5, 15]

HEAP_ALLOCS = 4
ENVIRON = 16

ARGC = 9

ARGV = 10

PROGRAM = "blood"

ARENA_CAP = 2

@doc """
ARENA_ROOM: the bytes of the block a Blood program starts with for its regions, `std.rt.ARENA_SLAB_BYTES`; a larger region chains more.
"""
ARENA_ROOM = 1_048_576

ARENA_BASE = 0
ARENA_USED = 1
REGIONS = %w[Arena mem.Arena]

GROUND = cell(nil)
SCOPES = cell({})
TIMED_OUT = 60
BAD_FILE = 9
DENIED = 13
NO_DEVICE = 19
INVALID = 22
SHARED = 1
TO_WRITE = 2

@doc """
FAILED: what `mmap` answers when it maps nothing: every bit set, which a `u64` here holds as -1.
"""
FAILED = -1

@doc """
LAST_ERROR: the error the last system word of the runtime left behind, which the guest reads at the address `darwin_error` gives.
"""
LAST_ERROR = cell(TIMED_OUT)

NO_LIMIT = 9_223_372_036_854_775_807

@doc """
ground: the one memory of this run.
"""
def ground()
  if cell_get(GROUND).nil?
    mem = fresh([[TLS, 512], [ROOT, 1024], [STATE, 512]])
    map((slot) -> poke(mem, STATE + 8 * slot, 8, -1), DEADLINES)
    poke(mem, STATE + 8 * ARENA_CAP, 8, ARENA_ROOM)
    poke(
      mem,
      STATE + 8 * ARENA_BASE,
      8,
      tsugiki::kiokuiki::given_on(mem, ARENA_ROOM, 64)
    )
    cell_put(GROUND, mem)
  end
  cell_get(GROUND)
end

@doc """
cleared: the memory of this run given back, so that the next read of it starts from nothing.
"""
def cleared()
  cell_put(GROUND, nil)
  cell_put(GIVEN_OUT, [])
  cell_put(SHARED_MAPS, [])
  cell_put(KEPT_WHOLE, {})
  cell_put(TEXTS, [0, {}])
  cell_put(SCOPES, {})
  cell_put(PARKED, [])
  cell_put(PLACES, {})
  cell_put(BLOCKS, {})
end

@doc """
regioned: a body under a provider; when that is a region, what the body took from it is over at the end. All tasks share one region here, so it goes back only when no other task runs.
"""
def regioned(p, body)
  if member?(p.name, REGIONS)
    used = STATE + 8 * ARENA_USED
    mark = peek(ground, used, 8)
    after(
      () -> provided(p, body),
      fn()
        if by_itself?
          poke(ground, used, 8, mark)
        end
      end
    )
  else
    provided(p, body)
  end
end

@doc """
PARKED: who waits for a wake at an address: the address, and whether the wake came.
"""
PARKED = cell([])

@doc """
parked: wait at an address until somebody wakes it or the number there is no longer the one expected.
"""
def parked(at, expected)
  if peek(ground, at, 4) == expected
    woken = cell(false)
    row = {at:, who: turn_word("turn_id", []), woken:}
    cell_put(PARKED, append(cell_get(PARKED), [row]))
    after(
      fn()
        waited(() -> cell_get(woken) or peek(ground, at, 4) != expected, nil)
      end,
      () -> cell_put(PARKED, filter((r) -> r.who != row.who, cell_get(PARKED)))
    )
  end
  nil
end

def woke(at, all)
  rows = filter((r) -> r.at == at and not cell_get(r.woken), cell_get(PARKED))
  map(
    (r) -> cell_put(r.woken, true),
    if all
      rows
    else
      take(1, rows)
    end
  )
  nil
end

@doc """
BLOCKS: where each thread but the first keeps what is its own.
"""
BLOCKS = cell({})

def own_block()
  who = to_s(turn_word("turn_id", []))
  at = get(cell_get(BLOCKS), who)
  if who == "1"
    TLS
  elsif at.nil?
    new = given(ground, 512)
    map((i) -> poke(ground, new + 8 * i, 8, 0), range(64))
    cell_put(BLOCKS, assoc(cell_get(BLOCKS), who, new))
    new
  else
    at
  end
end

@doc """
PLACES: the structs a guest asked the address of that hold cells: each is known by the place of its first cell and its type, and reading it there gives the struct itself.
"""
PLACES = cell({})

def first_cell(x)
  if cell?(x)
    x
  elsif map?(x) and x[:o] == IN_PLACE
    held = x.p[0]
    if cell?(held)
      held
    end
  elsif map?(x) and x[:p] != nil
    reduce((found, y) -> found or first_cell(y), nil, x.p)
  end
end

@doc """
side_by_side: the fields of a record that Blood reaches by adding to the address of the first get addresses one word after the other, before anybody asks for one of them; then `next` runs.
"""
def side_by_side(x, next)
  parts = filter(
    (y) -> cell?(y) or number?(y),
    map((y) -> first_cell(y) or y, x.p)
  )
  if length(parts) > 1 and cell?(parts[0])
    lent_side_by_side(ground, parts)
  end
  next()
end

def struct_place(a, c)
  at = lent(ground, c)
  cell_put(PLACES, assoc(cell_get(PLACES), "#{at} #{a.s}", a))
  at
end

@doc """
width_of: how many bytes a type takes in memory; a value that is not a number takes one word.
"""
def width_of(t)
  spec = get(INTS, t)
  if spec != nil
    min(8, floor(spec[0] / 8))
  elsif t == "bool"
    1
  else
    8
  end
end

@doc """
stored_as: a value as it lies in memory.

    [stored_as("bool", true), stored_as("f64", 1.0)] #=> [1, 4607182418800017408]
"""
def stored_as(t, x)
  if t == "bool" or x == true or x == false
    if x == true
      1
    else
      0
    end
  elsif t == "f64"
    bits_of(x)
  else
    x
  end
end

@doc """
read_as: what lies in memory as a value of a type.

    [read_as("bool", 1), read_as("i8", 255)] #=> [true, -1]
"""
def scope_addr(scope)
  if scope.nil?
    0
  else
    at = lent(ground, scope.cancelled)
    cell_put(SCOPES, assoc(cell_get(SCOPES), at, scope))
    at
  end
end

def read_as(t, x)
  spec = get(INTS, t)
  if spec != nil and (x == true or x == false)
    stored_as("bool", x)
  elsif t == "bool" and integer?(x)
    x != 0
  elsif t == "f64" and integer?(x)
    of_bits(x)
  elsif spec != nil and spec[0] <= 64 and integer?(x)
    fit(spec[0], spec[1], x)
  else
    x
  end
end

def read_at(t, addr)
  read_as(t, peek(ground, addr, width_of(t)))
end

def write_at(t, addr, x)
  poke(ground, addr, width_of(t), stored_as(t, x))
end

@doc """
element_of: the type of the items of a list type, by its name.

    element_of("Vec<u16>") #=> "u16"
"""
def element_of(t)
  if contains?(t, "<")
    inner = after_first(t, "<")
    join(take(length(chars(inner)) - 1, chars(inner)), "")
  elsif starts_with?(t, "[")
    after_first(replace(t, "]", ""), "[")
  else
    "u8"
  end
end

@doc """
laid: a list copied into memory, and where it lies.
"""
def laid(t, xs)
  n = width_of(t)
  at = given(ground, n * length(xs))
  if n == 1
    poked(ground, at, map((x) -> stored_as(t, x), xs))
  else
    map((i) -> write_at(t, at + n * i, xs[i]), range(length(xs)))
  end
  at
end

@doc """
address_of: where a value lies: a cell is its own place, a run of bytes is the header Blood gives it, which holds where they lie, how many they are and the room they have, and a struct is its fields, or its one array, whose items are of the type `items`.

    peek(ground, address_of([7, 8], nil) + 8, 8) #=> 2
"""
def address_of(a, items)
  if cell?(a)
    lent(ground, a)
  elsif list?(a)
    laid("u64", header(a))
  elsif a.o == IN_PLACE and items == "u64"
    lent_items(ground, a.p[0])
  elsif a.o == IN_PLACE
    lent(ground, a.p[0])
  elsif items != nil
    laid(items, a.p[0])
  elsif first_cell(a) != nil
    struct_place(a, first_cell(a))
  else
    laid(
      "u64",
      flat_map(
        a.p,
        fn(x)
          if list?(x)
            header(x)
          else
            [x]
          end
        end
      )
    )
  end
end

@doc """
GIVEN_OUT: the lists a guest gave the address of to have them changed: where the copy lies, how it is filled from the place the list is in, and how that place gets what memory holds.
"""
GIVEN_OUT = cell([])

@doc """
STILL_GOOD: how many such addresses stay good. An older one is freed, so that a word told it stops by name.
"""
STILL_GOOD = 64

@doc """
given_out: the address of a list lent to be changed. The list and its copy in memory are kept the same around each word that is told the address, see `through_lent`.
"""
def given_out(t, a)
  xs = (a.read)()
  at = laid(t, xs)
  size = width_of(t) * length(xs)
  load = () -> all_put(t, at, (a.read)())
  save = (_was) -> (a.write)(all_read(t, at, size))
  all = cons({at:, size:, load:, save:}, cell_get(GIVEN_OUT))
  map((g) -> freed(ground, g.at), drop(STILL_GOOD, all))
  cell_put(GIVEN_OUT, take(STILL_GOOD, all))
  at
end

@doc """
SHARED_MAPS: the parts of files mapped to be shared, held as `GIVEN_OUT` holds lists.
"""
SHARED_MAPS = cell([])

@doc """
shared: a part of a file in memory, seen by every reader of the file. It is read again before a word is told an address in it, and what that word changed goes to the file.
"""
def shared(size, prot, fd, off)
  at = tsugiki::kiokuiki::given_on(ground, size, PAGE)
  path = held(fd).path
  load = fn()
    bytes = read_bytes(path, off, size) rescue []
    poked(ground, at, bytes)
    bytes
  end
  save = fn(was)
    now = peeked(ground, at, length(was))
    if now != was
      put_at(path, now, off)
    end
  end
  load()
  cell_put(
    SHARED_MAPS,
    cons(
      {
        at:,
        size:,
        load:,
        save: if bit_and(prot, TO_WRITE) != 0
          save
        else
          (_was) -> nil
        end
      },
      cell_get(SHARED_MAPS)
    )
  )
  at
end

@doc """
through_lent: what a word answers when one of its arguments is an address in a list that was given out or in a file mapped to be shared: memory gets the list as it is now, and the list gets what the word wrote.

    through_lent([1], () -> 2) #=> 2
"""
def through_lent(args, f)
  told = filter(
    (g) -> any?((x) -> integer?(x) and x >= g.at and x < g.at + g.size, args),
    append(cell_get(GIVEN_OUT), cell_get(SHARED_MAPS))
  )
  if told == []
    f()
  else
    was = map((g) -> (g.load)(), told)
    after(f, () -> map((i) -> (told[i].save)(was[i]), range(length(told))))
  end
end

def all_put(t, at, xs)
  n = width_of(t)
  map((i) -> write_at(t, at + n * i, xs[i]), range(length(xs)))
end

def all_read(t, at, size)
  n = width_of(t)
  map((i) -> read_at(t, at + n * i), range(size / n))
end

@doc """
KEPT_WHOLE: the values stored at an address that are not all plain numbers, by the address.
"""
KEPT_WHOLE = cell({})

@doc """
value_put: a value stored at an address by the plan of its type, `yuketsu::sunpou::plan`: each number at its own bytes, or the value kept whole. The address of a cell of blue's own holds the whole value. `value_at` reads it back; an address with no such value is read as the number `t`.
"""
def value_put(plan, at, x)
  kind = plan[0]
  own = lent_at(ground, at)
  if own != nil and kind != "cell"
    cell_put(own, x)
  elsif kind == "number"
    write_at(plan[1], at, x)
  elsif kind == "cell"
    write_at(plan[1], at, now_in(x))
  elsif kind == "text"
    map((i) -> write_at("u64", at + 8 * i, text_words(x)[i]), range(3))
  elsif kind == "list"
    parts_put(map((i) -> [plan[2] * i, plan[3]], range(plan[1])), at, x)
  elsif kind == "tuple"
    parts_put(plan[1], at, x)
  elsif kind == "struct"
    parts_put(plan[3], at, x.p)
  else
    cell_put(KEPT_WHOLE, assoc(cell_get(KEPT_WHOLE), at, [x]))
  end
  nil
end

@doc """
now_in: the number an atomic holds, whichever way blue has it: a cell, a struct around one, or a place in memory.
"""
def now_in(x)
  if cell?(x)
    now_in(cell_get(x))
  elsif map?(x) and x[:lies] != nil
    read_at(x.as, x.lies)
  elsif map?(x) and x[:p] != nil
    now_in(x.p[0])
  else
    x
  end
end

def parts_put(parts, at, xs)
  map(
    (i) -> value_put(parts[i][1], at + parts[i][0], xs[i]),
    range(length(parts))
  )
end

def value_at(plan, at, t)
  kind = plan[0]
  parts = (ps) -> map((p) -> value_at(p[1], at + p[0], t), ps)
  own = lent_at(ground, at)
  if own != nil and kind != "cell"
    cell_get(own)
  elsif kind == "number"
    read_at(plan[1], at)
  elsif kind == "place"
    made(plan[2], nil, IN_PLACE, [plan[3]], [{lies: at, as: plan[1]}])
  elsif kind == "cell"
    made(plan[2], nil, IN_PLACE, [plan[3]], [cell(read_at(plan[1], at))])
  elsif kind == "text"
    text_of(map((i) -> read_at("u64", at + 8 * i), range(3)))
  elsif kind == "list"
    map((i) -> value_at(plan[3], at + plan[2] * i, t), range(plan[1]))
  elsif kind == "tuple" and plan[1] == []
    nil
  elsif kind == "tuple"
    parts(plan[1])
  elsif kind == "struct"
    made(plan[1], nil, 0, plan[2], parts(plan[3]))
  else
    kept = get(cell_get(KEPT_WHOLE), at)
    if kept.nil?
      read_at(t, at)
    else
      first(kept)
    end
  end
end

@doc """
held_by: the cell an atomic is, or that lies in it.
"""
def held_by(x)
  if cell?(x)
    x
  else
    x.p[0]
  end
end

def header(xs)
  [laid("u8", xs), length(xs), length(xs)]
end

@doc """
array_in: the type of the items when a struct holds one array of a fixed size and nothing else, else nil; `only` answers the one field of such a struct.
"""
def array_in(only, t)
  field = only(before_first("#{t}<", "<"))
  if field != nil and field.type[:size] != nil
    first(field.type.a).n
  end
end

@doc """
stepped: one atomic step at an address: the value before it, with the value after it stored.
"""
def stepped(name, t, addr, x)
  old = read_at(t, addr)
  write_at(
    t,
    addr,
    if contains?(name, "swap") or contains?(name, "store")
      x
    elsif contains?(name, "add")
      wrapping(t, "add", old, x)
    elsif contains?(name, "sub")
      wrapping(t, "sub", old, x)
    elsif contains?(name, "and")
      merged("&", old, x)
    else
      merged("|", old, x)
    end
  )
  old
end

TRAPS = %w[
  integer_overflow
  division_by_zero
  shift_out_of_bounds
  bounds_check
  requires_violation
  ensures_violation
  arena_out_of_memory
  step_budget_exceeded
  assertion_failed
  utf8_boundary
  heap_budget_exceeded
  callback_off_thread
  host_memory_limit
  host_depth_limit
  buffer_copy_budget_exceeded
  host_step_limit
  empty_read
  use_after_free
  double_free
  change_under_view
  deadlock
]

@doc """
trap_name: a trap of Blood's runtime by its number, the fatal bit left out.

    trap_name(7) #=> "arena_out_of_memory"
"""
def trap_name(kind)
  n = bit_and(kind, 127)
  if n >= 1 and n <= length(TRAPS)
    TRAPS[n - 1]
  else
    "trap #{kind}"
  end
end

@doc """
mapped: new pages, empty or with the bytes of an open file from a place on. A private map is a copy of the file.
"""
def mapped(size, prot, flags, fd, off)
  if fd < 0
    at = room_or(size, PAGE, FAILED)
    if at != FAILED and how_of(prot) != :open
      protect(ground, at, size, how_of(prot))
    end
    at
  else
    code = unmappable(size, prot, flags, fd, off)
    if code == 0 and bit_and(flags, SHARED) != 0
      shared(size, prot, fd, off)
    elsif code == 0
      at = tsugiki::kiokuiki::given_on(ground, size, PAGE)
      poked(ground, at, read_from(fd, off, size)[1])
      at
    else
      cell_put(LAST_ERROR, code)
      FAILED
    end
  end
end

@doc """
FIXED: the flag of a map that takes the place of the pages at its address.
"""
FIXED = 16

NO_MEMORY = 12

@doc """
how_of: what the protection bits of the system allow.

    how_of(1) #=> :read
"""
def how_of(prot)
  if bit_and(prot, TO_WRITE) != 0
    :open
  elsif bit_and(prot, 1) != 0
    :read
  else
    :none
  end
end

def unmappable(size, prot, flags, fd, off)
  h = held(fd)
  can = allowed(fd)[1]
  writes = bit_and(flags, SHARED) != 0 and bit_and(prot, TO_WRITE) != 0
  if h.nil?
    BAD_FILE
  elsif size <= 0 or off < 0 or off % PAGE != 0
    INVALID
  elsif bit_and(can, 1) == 0 or writes and bit_and(can, 2) == 0
    DENIED
  elsif h.path == "" or is_dir?(h.path)
    NO_DEVICE
  else
    0
  end
end

@doc """
system_word: what the system answers about memory, as `[f]`, or nil when it is another matter: pages come from the one memory, and an optional symbol is one that is not there.
"""
def system_word(service, op)
  if service == "std.rt.JobSys" and op == "run"
    (code, _env) -> peek(ground, code, 8)()
  elsif op == "issetugid"
    () -> 0
  elsif op == "hook"
    () -> made("std.ffi.CFn", "", 0, ["addr"], [0])
  elsif service == "std.rt.ThreadSys" and op == "yield_now"
    fn()
      pump
      0
    end
  elsif service == "std.rt.ThreadSys" and op == "config"
    (_name) -> 1
  elsif service == "std.rt.ThreadSys" and op == "self_id"
    () -> 1
  elsif op == "darwin_error"
    fn()
      at = given(ground, 16)
      poke(ground, at, 4, cell_get(LAST_ERROR))
      made(
        "std.Option",
        "Some",
        1,
        ["value"],
        [made("std.ffi.Ptr", nil, 0, ["addr"], [at])]
      )
    end
  elsif op == "thread_right"
    () -> 1
  elsif op == "os_sync_wait_timeout"
    fn(at, held, size, _flags, _clock, ns)
      if waited(() -> peek(ground, at, size) != held, ns)
        0
      else
        cell_put(LAST_ERROR, TIMED_OUT)
        -1
      end
    end
  elsif op == "mmap"
    fn(hint, size, prot, flags, fd, off)
      if fd < 0 and bit_and(flags, FIXED) != 0 and there?(ground, hint, size)
        blank(ground, hint, size)
        protect(ground, hint, size, how_of(prot))
        hint
      else
        mapped(size, prot, flags, fd, off)
      end
    end
  elsif op == "munmap"
    fn(at, size)
      if get(cell_get(ground).sizes, at) == size
        freed(ground, at)
        cell_put(SHARED_MAPS, filter((m) -> m.at != at, cell_get(SHARED_MAPS)))
      end
      0
    end
  elsif op == "mprotect"
    fn(at, size, prot)
      if there?(ground, at, size)
        protect(ground, at, size, how_of(prot))
        0
      else
        cell_put(LAST_ERROR, NO_MEMORY)
        -1
      end
    end
  elsif op == "madvise"
    (_at, _size, _how) -> 0
  elsif op == "dlsym"
    (_handle, _name) -> 0
  elsif op == "dlerror" or op == "pthread_is_threaded"
    () -> 0
  elsif op == "getrlimit"
    fn(_resource, out)
      cell_put(
        out,
        made("std.os.RlimitBuf", "", 0, %w[cur max], [NO_LIMIT, NO_LIMIT])
      )
      0
    end
  elsif op == "getpagesize"
    () -> PAGE
  elsif op == "calloc"
    fn(count, size)
      if count > 0 and size > MOST / count
        room_or(MOST + 1, 16, 0)
      else
        room_or(count * size, 16, 0)
      end
    end
  elsif op == "realloc"
    fn(at, size)
      made = room_or(size, 16, 0)
      if made != 0 and at != 0
        moved(ground, made, at, min(size, get(cell_get(ground).sizes, at)))
        freed(ground, at)
      end
      made
    end
  elsif op == "posix_memalign"
    fn(out, align, size)
      at = room_or(size, align, 0)
      cell_put(out, at)
      if at == 0
        NO_MEMORY
      else
        0
      end
    end
  end
end

@doc """
text_at: the text of a C string that starts at an address, up to its zero; nil when its bytes are not UTF-8.
"""
def text_at(addr)
  raw_text(run_to_zero(ground, addr))
end

@doc """
text_from: the text some bytes of C's stand for; bytes that are no text are refused by name, unless stray bytes are carried.

    text_from([97, 98]) #=> "ab"
"""
def text_from(bytes)
  text = raw_text(bytes)
  if text.nil?
    missing("a text of C's that is not UTF-8, without `at.text: bytes`")
  end
  text
end

@doc """
text_put: a text in memory as a C string, by its address.

    text_at(text_put("ab")) #=> "ab"
"""
def text_put(text)
  bytes = raw_bytes(text)
  at = given(ground, length(bytes) + 1)
  poked(ground, at, bytes)
  at
end

@doc """
MOST: the largest block a program can ask for; `size` is a `u64`, so one past the signed half is below zero here.
"""
MOST = 1_099_511_627_776

@doc """
room_or: a new block, or `none` with the error set when its size or its place is one that no machine gives.

    room_or(-184, 16, 0) #=> 0
"""
def room_or(size, align, none)
  if size < 0 or size > MOST or align <= 0 or bit_and(align, align - 1) != 0
    cell_put(LAST_ERROR, NO_MEMORY)
    none
  else
    tsugiki::kiokuiki::given_on(ground, size, align)
  end
end

@doc """
room_put: the address of `n` new bytes of memory, on a multiple of `align`, or 0 where no machine gives that many.
"""
def room_put(n, align)
  room_or(n, align, 0)
end

@doc """
room_back: gives back what `room_put` gave.
"""
def room_back(at)
  freed(ground, at)
end

@doc """
number_at: the whole number that `width` bytes of memory hold.
"""
def number_at(at, width)
  peek(ground, at, width)
end

@doc """
number_put: a whole number written in `width` bytes of memory.
"""
def number_put(at, width, n)
  poke(ground, at, width, n)
end

def each_at(f, xs)
  reduce(
    fn(i, x)
      f(i, x)
      i + 1
    end,
    0,
    xs
  )
end

@doc """
environ_put: C's `environ` in memory: the address of each variable's text, then a zero.
"""
def environ_put()
  vars = variables
  at = given(ground, 8 * (length(vars) + 1))
  each_at((i, v) -> poke(ground, at + 8 * i, 8, text_put(v)), vars)
  poke(ground, STATE + 8 * ENVIRON, 8, at)
  at
end

def words_from(i)
  [there, text] = argument(i)
  if there
    cons(text, words_from(i + 1))
  else
    []
  end
end

@doc """
argv_put: C's `argv` in memory: the program's name and the words it was started with, then a zero. Their count goes beside it.
"""
def argv_put()
  said = cons(PROGRAM, words_from(0))
  at = given(ground, 8 * (length(said) + 1))
  each_at((i, w) -> poke(ground, at + 8 * i, 8, text_put(w)), said)
  poke(ground, STATE + 8 * ARGV, 8, at)
  poke(ground, STATE + 8 * ARGC, 8, length(said))
end

@doc """
environ_stale: the variables changed, so that the next look at `environ` writes them again.
"""
def environ_stale()
  if cell_get(GROUND) != nil
    poke(ground, STATE + 8 * ENVIRON, 8, 0)
  end
end

@doc """
ground_word: a word of the runtime on memory, as `[answer]`, or nil when it is not one of these.
"""
def ground_word(name, ts, xs, only)
  a = first(xs)
  t = first(ts)
  if name == "rt_tls_addr"
    [own_block]
  elsif name == "rt_root_addr"
    [ROOT]
  elsif name == "rt_state_get" and
      a == ENVIRON and
      peek(ground, STATE + 8 * a, 8) == 0
    [environ_put]
  elsif name == "rt_state_get" and
      (a == ARGC or a == ARGV) and
      peek(ground, STATE + 8 * ARGV, 8) == 0 and
      peek(ground, STATE + 8 * ARGC, 8) == 0
    argv_put
    [peek(ground, STATE + 8 * a, 8)]
  elsif name == "rt_state_get"
    [peek(ground, STATE + 8 * a, 8)]
  elsif name == "rt_trap"
    trap(trap_name(a))
  elsif name == "rt_state_set"
    [poke(ground, STATE + 8 * a, 8, xs[1])]
  elsif name == "rt_alloc"
    [room_put(a, 16)]
  elsif name == "rt_free"
    [freed(ground, a)]
  elsif starts_with?(name, "rt_load_u")
    [peek(ground, a + xs[1], width_of(after_first(name, "rt_load_")))]
  elsif starts_with?(name, "rt_store_u")
    [poke(ground, a + xs[1], width_of(after_first(name, "rt_store_")), xs[2])]
  elsif name == "rt_memcpy" or name == "rt_memmove"
    [moved(ground, a + xs[1], xs[2] + xs[3], xs[4])]
  elsif name == "rt_memcmp"
    [order(ground, a, xs[1], xs[2])]
  elsif name == "rt_atomic_load_u64"
    [peek(ground, a + xs[1], 8)]
  elsif name == "rt_atomic_store_u64"
    [poke(ground, a + xs[1], 8, xs[2])]
  elsif name == "rt_atomic_add_i64"
    [stepped("add", "i64", a + xs[1], xs[2])]
  elsif name == "atomic_scope_addr"
    [scope_addr(a)]
  elsif name == "atomic_scope_parent"
    [scope_addr(a.parent)]
  elsif name == "atomic_scope_of"
    [get(cell_get(SCOPES), a)]
  elsif name == "atomic_addr"
    [
      if starts_with?(after_first(ts[1], "<"), "[u64;")
        lent_items(ground, held_by(a))
      else
        address_of(a, array_in(only, before_first(ts[1], "<")))
      end
    ]
  elsif name == "turn_room"
    [tsugiki::kiokuiki::given_on(ground, PAGE, PAGE)]
  elsif name == "turn_store"
    write_at(ts[0], a, xs[1])
    [nil]
  elsif name == "turn_load"
    [read_at(ts[0], a)]
  elsif name == "turn_free"
    freed(ground, a)
    [nil]
  elsif name == "rt_job_parts"
    at = given(ground, 8)
    poke(ground, at, 8, a)
    [[at, at, 8]]
  elsif name == "park_u32"
    [parked(a, xs[1])]
  elsif name == "wake_one_u32" or name == "wake_all_u32"
    [woke(a, name == "wake_all_u32")]
  elsif name == "atomic_load_at"
    looked
    [read_at(t, a)]
  elsif name == "cell_load_at"
    [get(cell_get(PLACES), "#{a} #{t}") or value_at(xs[1], a, t)]
  elsif name == "cell_store_at"
    cell_put(LOOKS, 0)
    value_put(xs[2], a, xs[1])
    [nil]
  elsif name == "atomic_store_at"
    cell_put(LOOKS, 0)
    write_at(ts[2], a, xs[1])
    [nil]
  elsif name == "atomic_compare_exchange_at"
    old = read_at(ts[2], a)
    if old == xs[1]
      write_at(ts[2], a, xs[2])
    end
    [[old, old == xs[1]]]
  elsif starts_with?(name, "atomic_") and ends_with?(name, "_at")
    [stepped(name, ts[2], a, xs[1])]
  elsif name == "rt_str_parts"
    [text_parts(a)]
  elsif name == "rt_str_from_parts"
    [text_of(xs)]
  elsif name == "rt_slice_ptr"
    if map?(a) and a[:write] != nil
      [given_out(element_of(ts[1]), a)]
    else
      [laid(element_of(ts[1]), a)]
    end
  elsif name == "rt_slice_from_parts" or name == "rt_buf_from_parts"
    base = nth(
      length(xs) -
        if name == "rt_buf_from_parts"
          3
        else
          2
        end,
      xs
    )
    own = element_of(t)
    n = width_of(own)
    count = if name == "rt_buf_from_parts"
      xs[1]
    else
      last(xs)
    end
    [map((i) -> read_at(own, base + n * i), range(count))]
  end
end

INLINE = -6_917_529_027_641_081_856

HOLDS_TEXTS = 4096

@doc """
TEXTS: how many places are held, and where the texts of this run lie, by the text: the three words Blood knows one by, an address, a length and a room, or 23 bytes and fewer in the words themselves when the last is below `INLINE`.
"""
TEXTS = cell([0, {}])

@doc """
text_of: the text three words stand for, which is known by them from then on.
"""
def text_of(words)
  s = raw_text(
    if words[2] < INLINE
      take(inline_length(words[2]), flat_map(words, spelled_word))
    else
      peeked(ground, words[0], words[1])
    end
  )
  if s != nil and s != ""
    known_by(s, words)
  end
  s
end

def inline_length(word)
  bit_and(shift_right_logical(word, 56), 31)
end

@doc """
spelled_word: the 8 bytes of a word, the low one first.

    spelled_word(258) #=> [2, 1, 0, 0, 0, 0, 0, 0]
"""
def spelled_word(w)
  map((i) -> bit_and(shift_right_logical(w, 8 * i), 255), range(8))
end

def known_by(s, words)
  [n, held] = cell_get(TEXTS)
  cell_put(
    TEXTS,
    if n < HOLDS_TEXTS
      [n + 1, assoc(held, s, words)]
    else
      [1, assoc({}, s, words)]
    end
  )
end

@doc """
text_words: the three words a text is known by. A text keeps its place while its bytes are there, and one that has none yet is laid out with a zero after it.
"""
def text_words(s)
  bytes = raw_bytes(s)
  n = length(bytes)
  known = get(cell_get(TEXTS)[1], s)
  if known != nil and
      (
        known[2] < INLINE or
        there?(ground, known[0], n) and peeked(ground, known[0], n) == bytes
      )
    known
  else
    fresh_words = [laid("u8", append(bytes, [0])), n, 0]
    known_by(s, fresh_words)
    fresh_words
  end
end

@doc """
text_parts: where the bytes of a text lie, how many they are and their room; the bytes of an inline one are laid out for the asker.
"""
def text_parts(s)
  words = text_words(s)
  if words[2] < INLINE
    [laid("u64", words), inline_length(words[2]), words[2]]
  else
    words
  end
end

@doc """
place_in: where in memory an atomic lies that was looked at there, or nil.
"""
def place_in(x)
  if map?(x) and x[:o] == IN_PLACE and map?(x.p[0]) and x.p[0][:lies] != nil
    x.p[0]
  end
end

@doc """
on_place: a word on an atomic that lies in memory, which `value_at` tells by its address and its type: the word is done there.
"""
def on_place(name, place, xs)
  at = place.lies
  t = place.as
  if name == "atomic_addr"
    at
  elsif name == "atomic_load" or name == "atomic_into_inner"
    looked
    read_at(t, at)
  else
    cell_put(LOOKS, 0)
    if name == "atomic_compare_exchange"
      old = read_at(t, at)
      if old == xs[1]
        write_at(t, at, xs[2])
      end
      [old, old == xs[1]]
    else
      old = stepped(name, t, at, xs[1])
      if name != "atomic_store"
        old
      end
    end
  end
end

@doc """
grounded: a table of machine words with memory in front of it: a word on addresses is answered there, and any other as before.
"""
def grounded(f, only)
  fn(name, ts, xs)
    place = place_in(first(xs))
    r = if place != nil
      nil
    elsif cell_get(GIVEN_OUT) == [] and cell_get(SHARED_MAPS) == []
      ground_word(name, ts, xs, only)
    else
      through_lent(xs, () -> ground_word(name, ts, xs, only))
    end
    if place != nil
      on_place(name, place, xs)
    elsif name == "atomic_into_inner" and map?(first(xs))
      worn(only, first(ts), inside(first(xs), 0))
    elsif r.nil?
      f(name, ts, xs)
    elsif name == "atomic_load_at" or name == "cell_load_at"
      worn(only, first(ts), first(r))
    else
      first(r)
    end
  end
end

@doc """
worn: a value read at an address as the type that asks for it. A struct of one field takes the same bytes as its field, so it is put on or taken off here; `only` names the one field of such a type, and is nil for any other.

    worn((t) -> if t == "Wrap" {name: "inner"} else nil end, "Wrap", 7).p #=> [7]
"""
def worn(only, t, x)
  want = before_first("#{t}<", "<")
  own = if map?(x)
    x[:s]
  end
  if own == want or want == ""
    x
  elsif only(want) != nil
    made(want, nil, 0, [only(want).name], [x])
  elsif own != nil and only(own) != nil
    worn(only, t, inside(x, 0))
  else
    x
  end
end

test "the fields of a record that is reached by adding to an address lie side by side"
  prev = made("Cell", nil, IN_PLACE, ["at"], [cell(5)])
  node = made(
    "Node",
    nil,
    0,
    %w[prev mark pin],
    [prev, 7, made("Pin", nil, 0, [], [])]
  )
  at = side_by_side(node, () -> address_of(prev, nil))
  assert peek(ground, at, 8) == 5
  assert peek(ground, at + 8, 8) == 7
end

test "a word that is not on memory goes to the table behind"
  f = grounded((name, _ts, _xs) -> name, (_t) -> nil)
  assert f("rotate_left", [], []) == "rotate_left"
  assert f("rt_tls_addr", ["u64"], []) == TLS
end

test "who waits at an address goes on when it is woken or the number changed"
  at = given(ground, 8)
  poke(ground, at, 4, 5)
  parked(at, 6)
  assert cell_get(PARKED) == []
  woken = cell(false)
  cell_put(PARKED, [{at:, who: 7, woken:}, {at:, who: 8, woken: cell(false)}])
  woke(at, false)
  assert map((r) -> cell_get(r.woken), cell_get(PARKED)) == [true, false]
  woke(at, true)
  assert map((r) -> cell_get(r.woken), cell_get(PARKED)) == [true, true]
  cell_put(PARKED, [])
end

test "a struct with a cell in it is the same one when it is read back from its address"
  c = cell(3)
  inner = made("std.sync.Atomic", nil, IN_PLACE, ["v"], [c])
  outer = made("Scope", nil, 0, %w[name live], ["x", inner])
  cell_put(first_cell(outer), 4)
  assert cell_get(c) == 4
  assert first_cell(made("Plain", nil, 0, ["n"], [1])).nil?
  at = struct_place(outer, c)
  assert struct_place(inner, c) == at
  assert get(cell_get(PLACES), "#{at} Scope").s == "Scope"
  assert get(cell_get(PLACES), "#{at} std.sync.Atomic").s == "std.sync.Atomic"
end

test "a number is read back by its type"
  at = given(ground, 16)
  write_at("i8", at, -3)
  assert [read_at("i8", at), read_at("u8", at)] == [-3, 253]
  write_at("f64", at + 8, 2.5)
  assert read_at("f64", at + 8) == 2.5
  write_at("bool", at, true)
  assert read_at("bool", at) == true
end

def none(_t)
  nil
end

test "the runtime's words work on one memory"
  word = (name, ts, xs) -> first(ground_word(name, ts, xs, none))
  tls = word("rt_tls_addr", ["u64"], [])
  word("rt_store_u64", %w[() u64 u64 u64], [tls, 8, 77])
  assert word("rt_load_u64", %w[u64 u64 u64], [tls, 8]) == 77
  assert word("rt_state_get", %w[u64 u8], [5]) == -1
  word("rt_state_set", %w[() u8 u64], [HEAP_ALLOCS, 3])
  assert word("rt_state_get", %w[u64 u8], [HEAP_ALLOCS]) == 3
  at = word("rt_alloc", %w[u64 u64], [32])
  word("atomic_store_at", %w[() u64 u32 O], [at, 5, nil])
  assert word("atomic_fetch_add_at", %w[u32 u64 u32 O], [at, 2, nil]) == 5
  assert word(
    "atomic_compare_exchange_at",
    ["(u32, bool)", "u64", "u32", "u32", "O", "O"],
    [at, 7, 9, nil, nil]
  ) == [7, true]
  assert word("atomic_load_at", %w[u32 u64 O], [at, nil]) == 9
  parts = word("rt_str_parts", %w[x str], ["hey"])
  assert word("rt_str_from_parts", %w[str u64 u64 u64], parts) == "hey"
  assert word(
    "rt_slice_from_parts",
    ["[u16]", "u64", "u64"],
    [laid("u16", [1, 2, 300]), 3]
  ) == [1, 2, 300]
  ran = cell(0)
  job = word("rt_job_parts", %w[x fn], [() -> cell_put(ran, 1)])
  assert peek(ground, job[1], job[2]) == peek(ground, job[1], 8)
  system_word("std.rt.JobSys", "run")(job[0], job[1])
  assert cell_get(ran) == 1
  assert ground_word("rotate_left", [], [], none).nil?
end

test "a value has an address its bytes are read back from"
  held = cell(5)
  assert address_of(held, nil) == address_of(held, nil)
  bytes = address_of([104, 105], nil)
  assert peek(ground, bytes + 8, 8) == 2
  assert peeked(ground, peek(ground, bytes, 8), 2) == [104, 105]
  name = address_of(made("Name", nil, 0, ["bytes"], [[104, 0]]), "u8")
  assert peeked(ground, name, 2) == [104, 0]
  pair = address_of(made("Pair", nil, 0, %w[a b], [3, 4]), nil)
  assert peek(ground, pair + 8, 8) == 4
end

test "what a region took is over at its end, when no other task runs"
  cleared
  used = STATE + 8 * ARENA_USED
  claim = (n) -> poke(ground, used, 8, peek(ground, used, 8) + n)
  region = (body) -> regioned(quiet("mem.Arena"), body)
  claim(8)
  region(
    fn()
      claim(100)
      region(() -> claim(50))
      assert peek(ground, used, 8) == 108
    end
  )
  assert peek(ground, used, 8) == 8
  regioned(quiet("tasks.PoolTasks"), () -> claim(5))
  assert peek(ground, used, 8) == 13
  cleared
end

test "the system gives pages, and keeps bytes when a block grows"
  at = system_word("std.rt.RtSys", "mmap")(0, 40000, 3, 34, -1, 0)
  assert at % PAGE == 0
  poke(ground, at + 39992, 8, 5)
  assert system_word("std.rt.RtSys", "munmap")(at, 40000) == 0
  a = system_word("std.rt.RtSys", "calloc")(2, 8)
  poke(ground, a + 8, 8, 6)
  b = system_word("std.rt.RtSys", "realloc")(a, 64)
  assert peek(ground, b + 8, 8) == 6
  out = cell(0)
  assert system_word("std.rt.RtSys", "posix_memalign")(out, 64, 10) == 0
  assert cell_get(out) % 64 == 0
  assert system_word("std.rt.RtSys", "dlsym")(0, "malloc_trim") == 0
  assert system_word("std.rt.RtSys", "fork").nil?
end

test "a file is mapped as a copy of its bytes, and what cannot be mapped says why", {
  kind: :integration,
  allow: %i[entropy filesystem]
}
  cleared
  dir = temp_dir("jiban-map")
  path = "#{dir}/f"
  write_bytes(path, append(map((_) -> 1, range(PAGE)), [7, 8, 9]))
  opened = (how) -> tsugiki::yado::opened(path, how)[1]
  fd = opened(["reads"])
  last = () -> peek(ground, system_word("", "darwin_error")().p[0].p[0], 4)
  at = mapped(4, 1, 2, fd, PAGE)
  assert peeked(ground, at, 4) == [7, 8, 9, 0]
  assert peek(ground, mapped(4, 1, 2, fd, 0), 4) == 16_843_009
  refused = fn(size, prot, flags, fd, off)
    assert mapped(size, prot, flags, fd, off) == FAILED
    last()
  end
  assert refused(4, 1, 2, fd, 5) == INVALID
  assert refused(0, 1, 2, fd, 0) == INVALID
  assert refused(4, 1, 2, 9999, 0) == BAD_FILE
  assert refused(4, 1, 2, opened(["writes"]), 0) == DENIED
  assert refused(4, 3, 1, fd, 0) == DENIED
  both = opened(%w[reads writes])
  see = mapped(8, 1, 1, fd, 0)
  change = mapped(8, 3, 1, both, 0)
  peeks = (a) -> through_lent([a], () -> peek(ground, a, 1))
  assert peeks(see) == 1
  through_lent([change + 2], () -> poke(ground, change + 2, 1, 5))
  assert peeks(see + 2) == 5
  assert read_bytes(path, 0, 4) == [1, 1, 5, 1]
  write_bytes(path, [9, 9])
  assert peeks(change + 1) == 9
  assert file_size(path) == 2
  system_word("std.rt.RtSys", "munmap")(change, 8)
  system_word("std.rt.RtSys", "munmap")(see, 8)
  assert cell_get(SHARED_MAPS) == []
  rm_rf(dir)
end

test "a list whose address was given out is the same in memory and in the guest around each word told it"
  xs = cell([1, 2, 3])
  place = {read: () -> cell_get(xs), write: (v) -> cell_put(xs, v)}
  out = () -> ground_word("rt_slice_ptr", ["u64", "[u64]"], [place], none)[0]
  at = out()
  assert peek(ground, at + 8, 8) == 2
  cell_put(xs, [4, 5, 6])
  told = through_lent(
    [0, at],
    fn()
      was = peek(ground, at + 8, 8)
      poke(ground, at + 16, 8, 9)
      was
    end
  )
  assert told == 5
  assert cell_get(xs) == [4, 5, 9]
  poke(ground, at, 8, 7)
  assert through_lent([at + 24], () -> :other) == :other
  assert cell_get(xs) == [4, 5, 9]
  store = grounded((name, _ts, _xs) -> name, none)
  store("rt_store_u64", ["()"], [at, 8, 1])
  assert cell_get(xs) == [4, 1, 9]
  assert store("rt_load_u64", ["u64"], [at, 8]) == 1
  map((_) -> out(), range(STILL_GOOD - 1))
  assert peek(ground, at + 8, 8) == 1
  out()
  assert (peek(ground, at + 8, 8) rescue :gone) == :gone
end

test "a value lies at its own bytes when it is all numbers, and is kept whole when not"
  cleared
  at = given(ground, 64)
  head = [
    "struct",
    "Head",
    %w[a b c],
    [[8, %w[number u8]], [0, %w[number u64]], [9, %w[number bool]]]
  ]
  x = made("Head", nil, 0, %w[a b c], [7, 500, true])
  value_put(head, at, x)
  assert peek(ground, at, 8) == 500
  assert peek(ground, at + 9, 1) == 1
  assert value_at(head, at, "Head") == x
  poke(ground, at + 8, 1, 9)
  assert value_at(head, at, "Head").p[0] == 9
  rows = ["list", 2, 2, ["tuple", [[1, %w[number u8]], [0, %w[number u8]]]]]
  value_put(rows, at + 16, [[1, 2], [3, 4]])
  assert peeked(ground, at + 16, 4) == [2, 1, 4, 3]
  assert value_at(rows, at + 16, "()") == [[1, 2], [3, 4]]
  map((v) -> value_put(["whole"], at + 32, v), ["text"])
  assert value_at(["whole"], at + 32, "str") == "text"
  assert value_at(["whole"], at, "u64") == 500
  assert value_at(["tuple", []], at, "()").nil?
end

test "a value stored at the address of a cell is the cell's"
  c = cell(nil)
  at = lent(ground, c)
  pair = ["tuple", [[0, %w[number u64]], [8, %w[number u64]]]]
  value_put(pair, at, [1, 2])
  assert cell_get(c) == [1, 2]
  cell_put(c, [3, 4])
  assert value_at(pair, at, "u64") == [3, 4]
  value_put(%w[number i32], at, -5)
  assert cell_get(c) == -5
end

test "an atomic read from memory is the one that lies there"
  at = given(ground, 8)
  value_put(%w[cell u32 Seat at], at + 4, cell(5))
  out = value_at(%w[cell u32 Seat at], at + 4, "u32")
  assert inside(out, 0) == 5
  assert place_in(out).nil?
  a = place_in(value_at(%w[place u32 Seat at], at + 4, "u32"))
  assert on_place("atomic_load", a, [a, nil]) == 5
  assert on_place("atomic_fetch_add", a, [a, 2, nil]) == 5
  assert on_place("atomic_store", a, [a, 9, nil]).nil?
  assert peek(ground, at + 4, 4) == 9
  assert on_place("atomic_compare_exchange", a, [a, 9, 1, nil, nil]) ==
    [9, true]
  assert on_place("atomic_compare_exchange", a, [a, 9, 2, nil, nil]) ==
    [1, false]
  assert on_place("atomic_addr", a, [a]) == at + 4
  value_put(%w[cell u32 Seat at], at, a)
  assert peek(ground, at, 4) == 1
end

test "a text keeps its place, and a short one lies in its own three words"
  cleared
  long = "a text of more than twenty-three bytes"
  p = text_parts(long)
  assert p[1] == 38
  assert text_parts(long) == p
  assert text_of([p[0] + 2, 4, 0]) == "text"
  assert text_parts("text") == [p[0] + 2, 4, 0]
  tag = shift_left(128 + 2, 56)
  assert text_of([26984, 0, tag]) == "hi"
  assert text_parts("hi")[1] == 2
  assert peeked(ground, text_parts("hi")[0], 2) == [104, 105]
  at = given(ground, 24)
  value_put(["text"], at, "hi")
  assert peek(ground, at, 8) == 26984
  assert value_at(["text"], at, "str") == "hi"
  value_put(["text"], at, long)
  assert peek(ground, at, 8) == p[0]
  assert value_at(["text"], at, "str") == long
  freed(ground, p[0])
  assert text_parts(long)[0] != p[0]
  assert text_parts("")[1] == 0
end

test "environ is a list of texts in memory that ends in a zero, written again after a change", {
  kind: :integration,
  allow: [:process]
}
  cleared
  at = ground_word("rt_state_get", %w[u64 u8], [ENVIRON], nil)[0]
  n = length(variables)
  assert n > 0
  assert text_at(peek(ground, at, 8)) == first(variables)
  assert peek(ground, at + 8 * n, 8) == 0
  assert ground_word("rt_state_get", %w[u64 u8], [ENVIRON], nil)[0] == at
  environ_stale
  assert ground_word("rt_state_get", %w[u64 u8], [ENVIRON], nil)[0] != at
  cleared
end

test "argv is the program's name and its words in memory, ended by a zero", {
  kind: :integration,
  allow: [:process]
}
  cleared
  n = ground_word("rt_state_get", %w[u64 u8], [ARGC], nil)[0]
  at = ground_word("rt_state_get", %w[u64 u8], [ARGV], nil)[0]
  assert n == 1 + length(words_from(0))
  assert text_at(peek(ground, at, 8)) == PROGRAM
  assert peek(ground, at + 8 * n, 8) == 0
  cleared
end

test "a block of a size no machine gives is refused with an error, not a trap"
  word = (name) -> system_word("std.rt.RtSys", name)
  assert [
    word("calloc")(-1, 8),
    word("calloc")(MOST, MOST),
    word("realloc")(0, -184),
    word("mmap")(0, -4096, 3, 34, -1, 0),
    room_put(16, 24)
  ] == [0, 0, 0, FAILED, 0]
  out = cell(1)
  assert [word("posix_memalign")(out, 64, -8), cell_get(out)] == [NO_MEMORY, 0]
  assert word("posix_memalign")(out, 64, 8) == 0 and cell_get(out) % 64 == 0
end
