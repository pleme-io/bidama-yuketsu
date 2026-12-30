@moduledoc """
kiokuiki (記憶域, a storage area): memory with addresses, for a guest language that has pointers. A memory is a cell of 8-byte words by address, little-endian, so a byte, a short word or a whole word is read and written at any address. Address 0 is never given out; a block is freed once, and a read of a freed or never given address traps instead of answering.

    peek(fresh([[4096, 64]]), 4096, 8) #=> 0
"""

use("tsugiki/nagare", [:trap])

HEAP = 268_435_456

WIDE = 1_048_576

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
        next: HEAP,
        live: 0,
        given: 0
      },
      areas
    )
  )
end

def page(addr)
  shift_right_logical(addr, 12)
end

def pages_of(at, size)
  range(page(at), page(at + max(size, 1) - 1) + 1)
end

@doc """
with_block: a memory with one block more. A block is found by its pages; one of `WIDE` bytes or more is found in a short list instead, so its size costs nothing.
"""
def with_block(m, at, size)
  found = if size >= WIDE
    assoc(m, :wide, cons([at, size], m.wide))
  else
    assoc(
      m,
      :pages,
      reduce(
        (ps, p) -> assoc(ps, p, append(get(ps, p) or [], [[at, size]])),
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
      merged(left, {sizes: dissoc(m.sizes, at), live: m.live - size})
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
  written = filter(
    (w) -> 8 * w >= at and 8 * w < at + size,
    map((kv) -> kv[0], map_entries(m.words))
  )
  merged(
    m,
    {wide: filter((b) -> b[0] != at, m.wide), words: without(m.words, written)}
  )
end

def without(words, gone)
  reduce((ws, w) -> dissoc(ws, w), words, gone)
end

@doc """
inside: traps when `n` bytes at an address are not all in one block.
"""
def inside(m, addr, n)
  holds = (b) -> addr >= b[0] and addr + n <= b[0] + b[1]
  if n > 0 and
      not any?(holds, get(m.pages, page(addr)) or []) and
      not any?(holds, m.wide)
    trap("#{n} bytes at #{addr} are in no block")
  end
end

def word_at(m, w)
  x = get(m.words, w)
  if x.nil?
    0
  elsif map?(x) and x[:lent] != nil
    cell_get(x.lent)
  else
    x
  end
end

def with_word(m, w, x)
  held = get(m.words, w)
  if map?(held) and held[:lent] != nil
    cell_put(held.lent, x)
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
  if integer?(x)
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
  map((i) -> peek(mem, addr + i, 1), range(n))
end

@doc """
poked: a list of bytes written from an address on.
"""
def poked(mem, addr, bytes)
  each_at(mem, addr, bytes, 1)
end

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
  i = find(range(n), (k) -> peek(mem, a + k, 1) != peek(mem, b + k, 1))
  if i.nil?
    0
  else
    peek(mem, a + i, 1) - peek(mem, b + i, 1)
  end
end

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
same_cell?: whether two cells are one: a mark put in the first is seen in the second.
"""
def same_cell?(a, b)
  kept = cell_get(a)
  cell_put(a, :marked_by_same_cell)
  one = cell_get(b) == :marked_by_same_cell
  cell_put(a, kept)
  one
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

test "a cell has one address, and both ways see a write"
  mem = fresh([])
  x = cell(3)
  y = cell(3)
  at = lent(mem, x)
  assert lent(mem, x) == at
  assert lent(mem, y) != at
  assert peek(mem, at, 8) == 3
  poke(mem, at, 8, 9)
  assert cell_get(x) == 9
  cell_put(x, 4)
  assert peek(mem, at, 8) == 4
  assert cell_get(y) == 3
end
