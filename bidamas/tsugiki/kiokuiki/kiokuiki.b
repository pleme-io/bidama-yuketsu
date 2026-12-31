@moduledoc """
kiokuiki (記憶域, a storage area): memory with addresses, for a guest language that has pointers. A memory is a cell of 8-byte words by address, little-endian, so a byte, a short word or a whole word is read and written at any address. Address 0 is never given out; a block is freed once, and a read of a freed or never given address traps instead of answering.

    peek(fresh([[4096, 64]]), 4096, 8) #=> 0
"""

use("kazu", %i[max min])
use("retsu", [:flat_map])
use("tsugiki/nagare", [:trap])

HEAP = 268_435_456

WIDE = 1_048_576

SMALL = 1024

@doc """
fresh: an empty memory with fixed areas, each an address and a size in bytes, that are there from the start and read as 0.
"""
def fresh(areas)
  cell(
    reduce(
      (m, a) -> with_block(m, a[0], a[1]),
      {
        words: {},
        pages: {},
        wide: [],
        sizes: {},
        lent: [],
        shut: [],
        next: HEAP,
        live: 0,
        given: 0
      },
      areas
    )
  )
end

@doc """
page: the page of 4 KiB an address lies in, as a key of a memory's `pages`.
"""
def page(addr)
  shift_right_logical(addr, 12)
end

@doc """
corner: the 64 bytes an address lies in, as a key below 0, so that `pages` holds both.
"""
def corner(addr)
  -1 - shift_right_logical(addr, 6)
end

@doc """
pages_of: the keys a block is found by: its corners when it is at most `SMALL` bytes, so that few blocks share a key, and its pages when it is more.
"""
def pages_of(at, size)
  ending = at + max(size, 1) - 1
  if size <= SMALL
    range(corner(ending), corner(at) + 1)
  else
    range(page(at), page(ending) + 1)
  end
end

@doc """
with_block: a memory with one block more. A block is found by its corners or its pages, `pages_of`; one of `WIDE` bytes or more is found in a short list instead, so its size costs nothing. The newest block comes first, since a guest mostly writes to what it was just given.
"""
def with_block(m, at, size)
  found = if size >= WIDE
    assoc(m, :wide, cons([at, size], m.wide))
  else
    assoc(
      m,
      :pages,
      reduce(
        (ps, p) -> assoc(ps, p, cons([at, size], get(ps, p) or [])),
        m.pages,
        pages_of(at, size)
      )
    )
  end
  assoc(found, :sizes, assoc(m.sizes, at, size))
end

@doc """
given: a new block of `size` bytes, its address a multiple of 16.

    given(fresh([]), 24) % 16 #=> 0
"""
def given(mem, size)
  given_on(mem, size, 16)
end

@doc """
given_on: a new block whose address is a multiple of `align`, a power of two.

    given_on(fresh([]), 24, 4096) % 4096 #=> 0
"""
def given_on(mem, size, align)
  m = cell_get(mem)
  if size < 0 or size > 1_099_511_627_776
    trap("a block of #{size} bytes")
  end
  step = max(16, align)
  at = bit_and(m.next + step - 1, -step)
  room = max(16, bit_and(size + 15, -16))
  cell_put(
    mem,
    merged(
      with_block(m, at, size),
      {next: at + room + 16, live: m.live + size, given: m.given + 1}
    )
  )
  at
end

def merged(m, news)
  reduce((acc, kv) -> assoc(acc, kv[0], kv[1]), m, map_entries(news))
end

@doc """
freed: gives a block back; a block that is not there traps, and address 0 is nothing to free.
"""
def freed(mem, at)
  m = cell_get(mem)
  size = get(m.sizes, at)
  if at == 0
    nil
  elsif size.nil?
    trap("a free of #{at}, which is no block")
  else
    left = if size >= WIDE
      without_wide(m, at, size)
    else
      without_pages(m, at, size)
    end
    cell_put(
      mem,
      merged(
        left,
        {
          sizes: dissoc(m.sizes, at),
          live: m.live - size,
          shut: uncovered(m.shut, at, at + size)
        }
      )
    )
    nil
  end
end

def without_pages(m, at, size)
  pages = reduce(
    fn(ps, p)
      left = filter((b) -> b[0] != at, get(ps, p))
      if length(left) == 0
        dissoc(ps, p)
      else
        assoc(ps, p, left)
      end
    end,
    m.pages,
    pages_of(at, size)
  )
  merged(
    m,
    {
      pages:,
      words: without(m.words, range(floor(at / 8), floor((at + size + 7) / 8)))
    }
  )
end

def without_wide(m, at, size)
  merged(
    m,
    {
      wide: filter((b) -> b[0] != at, m.wide),
      words: without(m.words, written_in(m, at, size))
    }
  )
end

def without(words, gone)
  reduce((ws, w) -> dissoc(ws, w), words, gone)
end

@doc """
inside: traps when `n` bytes at an address are not all in one block, or lie where nothing may be read.
"""
def inside(m, addr, n)
  if n > 0 and not in_one?(m, addr, n)
    trap("#{n} bytes at #{addr} are in no block")
  elsif m.shut != [] and n > 0 and barred?(m, addr, n, [:none])
    trap("#{n} bytes at #{addr} are shut")
  end
end

@doc """
kept: traps when `n` bytes at an address may not be written.
"""
def kept(m, addr, n)
  if m.shut != [] and n > 0 and barred?(m, addr, n, %i[none read])
    trap("#{n} bytes at #{addr} may not be written")
  end
end

def barred?(m, addr, n, hows)
  member?(how_at(m, addr), hows) or member?(how_at(m, addr + n - 1), hows)
end

def how_at(m, addr)
  held = find(m.shut, (s) -> s[0] <= addr and addr < s[1])
  if held.nil?
    :open
  else
    held[2]
  end
end

def uncovered(shut, from, to)
  filter((s) -> s[0] < from or s[1] > to, shut)
end

@doc """
protect: says what may be done with a run of bytes from now on: `:none`, `:read`, or `:open` for both. The last word on a byte holds.
"""
def protect(mem, at, size, how)
  m = cell_get(mem)
  left = uncovered(m.shut, at, at + size)
  cell_put(
    mem,
    assoc(
      m,
      :shut,
      if how == :open and not any?((s) -> s[0] < at + size and s[1] > at, left)
        left
      else
        cons([at, at + size, how], left)
      end
    )
  )
  nil
end

@doc """
blank: a run of bytes made 0 again, its words forgotten.
"""
def blank(mem, at, size)
  m = cell_get(mem)
  words = if size < WIDE
    range(floor(at / 8), floor((at + size + 7) / 8))
  else
    written_in(m, at, size)
  end
  cell_put(mem, assoc(m, :words, without(m.words, words)))
  nil
end

def written_in(m, at, size)
  filter(
    (w) -> 8 * w >= at and 8 * w < at + size,
    map((kv) -> kv[0], map_entries(m.words))
  )
end

@doc """
there?: whether `n` bytes at an address are all in one block.

    there?(fresh([[4096, 64]]), 4096, 65) #=> false
"""
def there?(mem, addr, n)
  in_one?(cell_get(mem), addr, n)
end

def in_one?(m, addr, n)
  holds = (b) -> addr >= b[0] and addr + n <= b[0] + b[1]
  any?(holds, get(m.pages, corner(addr)) or []) or
    any?(holds, get(m.pages, page(addr)) or []) or
    any?(holds, m.wide)
end

def word_at(m, w)
  x = get(m.words, w)
  if x.nil?
    0
  elsif map?(x) and x[:lent] != nil
    cell_get(x.lent)
  elsif map?(x) and x[:part] != nil
    cell_get(x.part)[x.at]
  else
    x
  end
end

def with_word(m, w, x)
  held = get(m.words, w)
  if map?(held) and held[:lent] != nil
    cell_put(
      held.lent,
      if boolean?(cell_get(held.lent)) and integer?(x)
        x != 0
      else
        x
      end
    )
    m
  elsif map?(held) and held[:part] != nil
    xs = cell_get(held.part)
    cell_put(
      held.part,
      map(
        fn(i)
          if i == held.at
            x
          else
            xs[i]
          end
        end,
        range(length(xs))
      )
    )
    m
  else
    assoc(m, :words, assoc(m.words, w, x))
  end
end

def mask(n)
  shift_left(1, 8 * n) - 1
end

@doc """
peek: the unsigned number of `n` bytes at an address, the low byte first; a word that holds a guest value and not a number is read whole.
"""
def peek(mem, addr, n)
  m = cell_get(mem)
  inside(m, addr, n)
  w = shift_right_logical(addr, 3)
  o = bit_and(addr, 7)
  whole = word_at(m, w)
  if o == 0 and (n == 8 or not integer?(whole))
    whole
  elsif o + n <= 8
    bit_and(shift_right_logical(number(whole), 8 * o), mask(n))
  else
    low = shift_right_logical(number(whole), 8 * o)
    high = shift_left(number(word_at(m, w + 1)), 8 * (8 - o))
    if n == 8
      bit_or(low, high)
    else
      bit_and(bit_or(low, high), mask(n))
    end
  end
end

def number(x)
  if x == true
    1
  elsif x == false
    0
  elsif integer?(x)
    x
  else
    trap("the bytes of a value that is not a number")
  end
end

@doc """
poke: writes `n` bytes of a number at an address, or a whole guest value where a word starts.
"""
def poke(mem, addr, n, x)
  m = cell_get(mem)
  inside(m, addr, n)
  kept(m, addr, n)
  w = shift_right_logical(addr, 3)
  o = bit_and(addr, 7)
  cell_put(
    mem,
    if o == 0 and (n == 8 or not integer?(x))
      with_word(m, w, x)
    elsif o + n <= 8
      with_word(m, w, spliced(word_at(m, w), o, n, x))
    else
      first_part = 8 - o
      m2 = with_word(m, w, spliced(word_at(m, w), o, first_part, x))
      rest_part = shift_right_logical(x, 8 * first_part)
      with_word(
        m2,
        w + 1,
        spliced(word_at(m2, w + 1), 0, n - first_part, rest_part)
      )
    end
  )
  nil
end

@doc """
spliced: a word with `n` of its bytes from byte `o` on replaced.

    spliced(0, 1, 1, 255) #=> 65280
"""
def spliced(old, o, n, x)
  hole = shift_left(mask(n), 8 * o)
  bit_or(
    bit_and(number(old), bit_not(hole)),
    bit_and(shift_left(x, 8 * o), hole)
  )
end

@doc """
peeked: `n` bytes from an address on, as a list.
"""
def peeked(mem, addr, n)
  m = cell_get(mem)
  if n < WORTH_IT or m.shut != [] or not in_one?(m, addr, n)
    map((i) -> peek(mem, addr + i, 1), range(n))
  else
    words = range(
      shift_right_logical(addr, 3),
      shift_right_logical(addr + n - 1, 3) + 1
    )
    bytes = flat_map(words, (w) -> eight(number(word_at(m, w))))
    take(n, drop(bit_and(addr, 7), bytes))
  end
end

@doc """
eight: the bytes of a word, the low one first.

    eight(258) #=> [2, 1, 0, 0, 0, 0, 0, 0]
"""
def eight(x)
  [
    bit_and(x, 255),
    bit_and(shift_right_logical(x, 8), 255),
    bit_and(shift_right_logical(x, 16), 255),
    bit_and(shift_right_logical(x, 24), 255),
    bit_and(shift_right_logical(x, 32), 255),
    bit_and(shift_right_logical(x, 40), 255),
    bit_and(shift_right_logical(x, 48), 255),
    shift_right_logical(x, 56)
  ]
end

@doc """
WORTH_IT: how many bytes a run holds before it is worth moving by the word.
"""
WORTH_IT = 16

@doc """
run_to_zero: the bytes from an address up to the first 0, which is where a text of C ends.
"""
def run_to_zero(mem, addr)
  run_on(mem, addr, [])
end

def run_on(mem, addr, parts)
  o = bit_and(addr, 7)
  m = cell_get(mem)
  bytes = drop(o, eight(number(word_at(m, shift_right_logical(addr, 3)))))
  ends = position(0, bytes)
  if ends < 0
    inside(m, addr, 8 - o)
    run_on(mem, addr + 8 - o, cons(bytes, parts))
  else
    inside(m, addr, ends + 1)
    flat_map(reverse(cons(take(ends, bytes), parts)), (p) -> p)
  end
end

@doc """
poked: a list of bytes written from an address on.
"""
def poked(mem, addr, bytes)
  n = length(bytes)
  m0 = cell_get(mem)
  if n < WORTH_IT or m0.shut != [] or not in_one?(m0, addr, n)
    each_at(mem, addr, bytes, 1)
  else
    head = bit_and(8 - bit_and(addr, 7), 7)
    words = floor((n - head) / 8)
    done = head + 8 * words
    each_at(mem, addr, take(head, bytes), 1)
    first_word = shift_right_logical(addr + head, 3)
    cell_put(
      mem,
      reduce(
        (m, i) -> with_word(m, first_word + i, joined(bytes, head + 8 * i)),
        cell_get(mem),
        range(words)
      )
    )
    each_at(mem, addr + done, drop(done, bytes), 1)
  end
end

@doc """
joined: the word that eight bytes make, from place `i` of a list on.

    joined([0, 2, 1, 0, 0, 0, 0, 0, 0], 1) #=> 258
"""
def joined(bytes, i)
  reduce(
    (x, k) -> bit_or(shift_left(x, 8), bit_and(bytes[i + 7 - k], 255)),
    0,
    EIGHT
  )
end

EIGHT = range(8)

def each_at(mem, addr, xs, n)
  map((i) -> poke(mem, addr + i * n, n, xs[i]), range(length(xs)))
  nil
end

@doc """
moved: copies `n` bytes; the two places may overlap. Whole words go as they are, so guest values move too.
"""
def moved(mem, to, from, n)
  if bit_and(bit_or(bit_or(to, from), n), 7) == 0
    xs = map((i) -> peek(mem, from + 8 * i, 8), range(n / 8))
    each_at(mem, to, xs, 8)
  else
    poked(mem, to, peeked(mem, from, n))
  end
end

@doc """
order: below, at or above 0 as the bytes at one place come before, with or after those at another.
"""
def order(mem, a, b, n)
  part = min(n, STRETCH)
  xs = peeked(mem, a, part)
  ys = peeked(mem, b, part)
  if xs != ys
    i = find(range(part), (k) -> xs[k] != ys[k])
    xs[i] - ys[i]
  elsif part == n
    0
  else
    order(mem, a + part, b + part, n - part)
  end
end

@doc """
STRETCH: how many bytes are compared at once, so a difference near the start is found without reading the rest.
"""
STRETCH = 256

@doc """
lent: the address of a guest's own cell: a read or a write there is a read or a write of the cell. The same cell has one address.
"""
def lent(mem, held)
  m = cell_get(mem)
  known = find(m.lent, (p) -> same_cell?(p[0], held))
  if known != nil
    known[1]
  else
    at = given(mem, 8)
    now = cell_get(mem)
    cell_put(
      mem,
      merged(
        now,
        {
          words: assoc(now.words, floor(at / 8), {lent: held}),
          lent: append(now.lent, [[held, at]])
        }
      )
    )
    at
  end
end

@doc """
lent_items: the address of a cell that holds an array of 64-bit numbers: each item is one word there, and a write to the word is a write to the item.
"""
def lent_items(mem, held)
  m = cell_get(mem)
  known = find(m.lent, (p) -> same_cell?(p[0], held))
  if known != nil
    known[1]
  else
    n = length(cell_get(held))
    at = given(mem, 8 * n)
    now = cell_get(mem)
    w = floor(at / 8)
    cell_put(
      mem,
      merged(
        now,
        {
          words: reduce(
            (words, i) -> assoc(words, w + i, {part: held, at: i}),
            now.words,
            range(n)
          ),
          lent: append(now.lent, [[held, at]])
        }
      )
    )
    at
  end
end

@doc """
lent_at: the guest's own cell an address was given for, or nil.
"""
def lent_at(mem, addr)
  m = cell_get(mem)
  if bit_and(addr, 7) == 0 and in_one?(m, addr, 8)
    held = get(m.words, shift_right_logical(addr, 3))
    if map?(held)
      held[:lent]
    end
  end
end

@doc """
same_cell?: whether two cells are one: a mark put in the first is seen in the second.
"""
def same_cell?(a, b)
  kept = cell_get(a)
  cell_put(a, :marked_by_same_cell)
  one = cell_get(b) == :marked_by_same_cell
  cell_put(a, kept)
  one
end

test "a run of bytes moved by the word is the one moved byte by byte, at every start and length"
  mem = fresh([])
  a = given(mem, 80)
  b = given(mem, 80)
  xs = map((i) -> i * 37 % 255 + 1, range(80))
  each_at(mem, a, xs, 1)
  one_by_one = (at, n) -> map((i) -> peek(mem, at + i, 1), range(n))
  map(
    fn(o)
      map(
        fn(n)
          assert peeked(mem, a + o, n) == take(n, drop(o, xs))
          each_at(mem, b, map((_) -> 9, xs), 1)
          poked(mem, b + o, take(n, xs))
          assert one_by_one(b, 80) ==
            append(
              map((_) -> 9, range(o)),
              take(n, xs),
              map((_) -> 9, range(80 - o - n))
            )
          assert order(mem, a, b + o, n) == 0
        end,
        [0, 1, 7, 15, 16, 17, 23, 24, 31, 33, 64]
      )
    end,
    range(9)
  )
  assert (peeked(mem, a + 40, 41) rescue :out) == :out
  assert (poked(mem, a + 40, take(41, xs)) rescue :out) == :out
end

test "a text of C ends at its zero, wherever it starts, and one with no zero runs out of its block"
  mem = fresh([])
  a = given(mem, 32)
  poked(mem, a, append(map((i) -> i + 1, range(20)), [0]))
  map(
    (o) -> assert run_to_zero(mem, a + o) == map((i) -> i + 1, range(o, 20)),
    range(21)
  )
  poked(mem, a, map((_) -> 5, range(32)))
  assert (run_to_zero(mem, a) rescue :out) == :out
end

test "every width reads back what was written, at every place in a word"
  mem = fresh([[4096, 64]])
  map(
    fn(at)
      map(
        fn(n)
          poke(mem, 4096 + at, n, 81_985_529_216_486_895)
          assert [at, n, peek(mem, 4096 + at, n)] ==
            [
              at,
              n,
              if n == 8
                81_985_529_216_486_895
              else
                bit_and(81_985_529_216_486_895, mask(n))
              end
            ]
        end,
        [1, 2, 4, 8]
      )
    end,
    range(16)
  )
end

test "a write leaves its neighbours alone"
  mem = fresh([[4096, 64]])
  poke(mem, 4096, 8, -1)
  poke(mem, 4099, 2, 0)
  assert peeked(mem, 4096, 8) == [255, 255, 255, 0, 0, 255, 255, 255]
  poked(mem, 4100, [1, 2, 3, 4, 5, 6])
  assert peeked(mem, 4099, 8) == [0, 1, 2, 3, 4, 5, 6, 0]
end

def stopped(f)
  f()
  :ran
rescue e
  e.kind
end

test "a block is freed once, and nothing is read outside a block"
  mem = fresh([])
  a = given(mem, 24)
  b = given(mem, 0)
  assert a != b
  poke(mem, a + 16, 8, 7)
  assert peek(mem, a + 16, 8) == 7
  assert stopped(() -> peek(mem, a + 17, 8)) == :guest_trap
  assert stopped(() -> peek(mem, 0, 1)) == :guest_trap
  assert [cell_get(mem).live, cell_get(mem).given] == [24, 2]
  freed(mem, a)
  assert stopped(() -> freed(mem, a)) == :guest_trap
  assert stopped(() -> peek(mem, a, 8)) == :guest_trap
  assert freed(mem, 0).nil?
  assert stopped(() -> given(mem, -1)) == :guest_trap
end

test "a block of any size costs one row, and is freed like any other"
  mem = fresh([])
  a = given(mem, 1_073_741_824)
  poke(mem, a + 1_073_741_816, 8, 7)
  assert peek(mem, a + 1_073_741_816, 8) == 7
  assert stopped(() -> peek(mem, a + 1_073_741_817, 8)) == :guest_trap
  assert [
    length(cell_get(mem).wide),
    length(map_entries(cell_get(mem).pages))
  ] == [1, 0]
  freed(mem, a)
  assert stopped(() -> peek(mem, a, 8)) == :guest_trap
  assert stopped(() -> freed(mem, a)) == :guest_trap
  assert length(map_entries(cell_get(mem).words)) == 0
end

test "bytes move over themselves, and compare"
  mem = fresh([[4096, 64]])
  poked(mem, 4096, [1, 2, 3, 4, 5])
  moved(mem, 4097, 4096, 5)
  assert peeked(mem, 4096, 6) == [1, 1, 2, 3, 4, 5]
  assert order(mem, 4096, 4097, 1) == 0
  assert order(mem, 4096, 4097, 2) == -1
  poke(mem, 4104, 8, {guest: true})
  moved(mem, 4112, 4104, 8)
  assert peek(mem, 4112, 8) == {guest: true}
  assert stopped(() -> peek(mem, 4113, 1)) == :guest_trap
end

test "a run that is shut traps, one that is read-only takes no write, and what is opened again is back"
  mem = fresh([])
  at = given_on(mem, 3 * 4096, 4096)
  poke(mem, at + 4096, 8, 7)
  protect(mem, at, 3 * 4096, :none)
  assert (peek(mem, at + 4096, 8) rescue "trap") == "trap"
  protect(mem, at + 4096, 4096, :read)
  assert peek(mem, at + 4096, 8) == 7
  assert (poke(mem, at + 4096, 8, 1) rescue "trap") == "trap"
  assert (peek(mem, at + 8190, 4) rescue "trap") == "trap"
  protect(mem, at + 4096, 4096, :open)
  poke(mem, at + 4096, 8, 1)
  assert peek(mem, at + 4096, 8) == 1
  assert (peek(mem, at, 1) rescue "trap") == "trap"
  protect(mem, at, 3 * 4096, :open)
  assert cell_get(mem).shut == []
  blank(mem, at, 3 * 4096)
  assert peek(mem, at + 4096, 8) == 0
end

test "a cell that holds an array has an address for each item"
  mem = fresh([])
  c = cell([1, 2, 3])
  at = lent_items(mem, c)
  assert lent_items(mem, c) == at
  assert peek(mem, at + 8, 8) == 2
  poke(mem, at + 16, 8, 9)
  assert cell_get(c) == [1, 2, 9]
  cell_put(c, [4, 5, 6])
  assert peek(mem, at, 8) == 4
  assert lent_at(mem, at).nil?
end

test "a cell has one address, and both ways see a write"
  mem = fresh([])
  x = cell(3)
  y = cell(3)
  at = lent(mem, x)
  assert lent(mem, x) == at
  assert same_cell?(lent_at(mem, at), x)
  yes = cell(false)
  told = lent(mem, yes)
  poke(mem, told, 1, 1)
  assert cell_get(yes) == true
  assert peek(mem, told, 1) == true
  assert lent_at(mem, at + 1).nil?
  assert lent_at(mem, given(mem, 8)).nil?
  assert lent_at(mem, 7).nil?
  assert lent(mem, y) != at
  assert peek(mem, at, 8) == 3
  poke(mem, at, 8, 9)
  assert cell_get(x) == 9
  cell_put(x, 4)
  assert peek(mem, at, 8) == 4
  assert cell_get(y) == 3
end
