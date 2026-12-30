@moduledoc """
jiban (地盤, the ground): the words Blood's own runtime asks of the machine about memory, answered on a `tsugiki/kiokuiki` when `at.memory` is `addressed`. Blood's runtime then runs as written, on addresses. A text or a list blue holds has no address of its own, so asking for one makes a copy in memory.

    width_of("u32") #=> 4
"""

use("kazu", [:min])
use("moji", %i[after_first before_first])
use("retsu", %i[first flat_map last])
use("tsugiki/haba", %i[INTS bits_of fit of_bits wrapping])

use("tsugiki/kiokuiki", %i[freed fresh given lent moved order peek peeked poke])

use("tsugiki/nagare", %i[missing trap])
use("tsugiki/namamoji", %i[raw_bytes raw_text])

use("tsugiki/yado", [:variables])
use("yuketsu/junban", %i[LOOKS looked pump waited])
use("yuketsu/miyaku", %i[IN_PLACE inside made merged])

TLS = 65536

ROOT = 131_072

STATE = 196_608

PAGE = 16384

DEADLINES = [5, 15]

HEAP_ALLOCS = 4
ENVIRON = 16

ARENA_CAP = 2
ARENA_ROOM = 1_073_741_824

GROUND = cell(nil)
SCOPES = cell({})
TIMED_OUT = 60
NO_LIMIT = 9_223_372_036_854_775_807

@doc """
ground: the one memory of this run.
"""
def ground()
  if cell_get(GROUND).nil?
    mem = fresh([[TLS, 512], [ROOT, 1024], [STATE, 512]])
    map((slot) -> poke(mem, STATE + 8 * slot, 8, -1), DEADLINES)
    poke(mem, STATE + 8 * ARENA_CAP, 8, ARENA_ROOM)
    cell_put(GROUND, mem)
  end
  cell_get(GROUND)
end

@doc """
cleared: the memory of this run given back, so that the next read of it starts from nothing.
"""
def cleared()
  cell_put(GROUND, nil)
  cell_put(SCOPES, {})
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
  map((i) -> write_at(t, at + n * i, xs[i]), range(length(xs)))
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
  elsif a.o == IN_PLACE
    lent(ground, a.p[0])
  elsif items != nil
    laid(items, a.p[0])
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
      poke(ground, at, 4, TIMED_OUT)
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
        -1
      end
    end
  elsif op == "mmap"
    fn(_hint, size, _prot, _flags, _fd, _off)
      tsugiki::kiokuiki::given_on(ground, size, PAGE)
    end
  elsif op == "munmap"
    fn(at, size)
      if get(cell_get(ground).sizes, at) == size
        freed(ground, at)
      end
      0
    end
  elsif op == "mprotect" or op == "madvise"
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
    (count, size) -> given(ground, count * size)
  elsif op == "realloc"
    fn(at, size)
      made = given(ground, size)
      if at != 0
        moved(ground, made, at, min(size, get(cell_get(ground).sizes, at)))
        freed(ground, at)
      end
      made
    end
  elsif op == "posix_memalign"
    fn(out, align, size)
      cell_put(out, tsugiki::kiokuiki::given_on(ground, size, align))
      0
    end
  end
end

@doc """
text_at: the text of a C string that starts at an address, up to its zero; nil when its bytes are not UTF-8.
"""
def text_at(addr)
  bytes_text(until_zero(addr, []))
end

@doc """
text_put: a text in memory as a C string, by its address.

    text_at(text_put("ab")) #=> "ab"
"""
def text_put(text)
  bytes = text_bytes(text)
  at = given(ground, length(bytes) + 1)
  each_at((i, b) -> poke(ground, at + i, 1, b), bytes)
  at
end

@doc """
room_put: the address of `n` new bytes of memory, on a multiple of `align`.
"""
def room_put(n, align)
  tsugiki::kiokuiki::given_on(ground, n, align)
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

@doc """
environ_stale: the variables changed, so that the next look at `environ` writes them again.
"""
def environ_stale()
  if cell_get(GROUND) != nil
    poke(ground, STATE + 8 * ENVIRON, 8, 0)
  end
end

def until_zero(addr, back)
  b = peek(ground, addr, 1)
  if b == 0
    reverse(back)
  else
    until_zero(addr + 1, cons(b, back))
  end
end

@doc """
ground_word: a word of the runtime on memory, as `[answer]`, or nil when it is not one of these.
"""
def ground_word(name, ts, xs, only)
  a = first(xs)
  t = first(ts)
  if name == "rt_tls_addr"
    [TLS]
  elsif name == "rt_root_addr"
    [ROOT]
  elsif name == "rt_state_get" and
      a == ENVIRON and
      peek(ground, STATE + 8 * a, 8) == 0
    [environ_put]
  elsif name == "rt_state_get"
    [peek(ground, STATE + 8 * a, 8)]
  elsif name == "rt_trap"
    trap(trap_name(a))
  elsif name == "rt_state_set"
    [poke(ground, STATE + 8 * a, 8, xs[1])]
  elsif name == "rt_alloc"
    [given(ground, a)]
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
    [address_of(a, array_in(only, ts[1]))]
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
    [[at, at, 1]]
  elsif name == "park_u32"
    waited(() -> peek(ground, a, 4) != xs[1], nil)
    [nil]
  elsif name == "wake_one_u32" or name == "wake_all_u32"
    [nil]
  elsif name == "atomic_load_at"
    looked
    [read_at(t, a)]
  elsif name == "cell_load_at"
    [read_at(t, a)]
  elsif name == "cell_store_at" or name == "atomic_store_at"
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
    bytes = raw_bytes(a)
    [[laid("u8", append(bytes, [0])), length(bytes), 0]]
  elsif name == "rt_str_from_parts"
    [raw_text(peeked(ground, a, xs[1]))]
  elsif name == "rt_slice_ptr"
    if cell?(a)
      missing("the address of a list lent to be changed")
    end
    [laid(element_of(ts[1]), a)]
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

@doc """
grounded: a table of machine words with memory in front of it: a word on addresses is answered there, and any other as before.
"""
def grounded(f, only)
  fn(name, ts, xs)
    r = ground_word(name, ts, xs, only)
    if name == "atomic_into_inner" and map?(first(xs))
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

test "a word that is not on memory goes to the table behind"
  f = grounded((name, _ts, _xs) -> name, (_t) -> nil)
  assert f("rotate_left", [], []) == "rotate_left"
  assert f("rt_tls_addr", ["u64"], []) == TLS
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
  assert (ground_word("rt_slice_ptr", ["u64", "[u8]"], [cell([1])], none) rescue
    :refused) == :refused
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
