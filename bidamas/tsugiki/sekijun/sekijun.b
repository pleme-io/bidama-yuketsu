@moduledoc """
sekijun (席順, the order of seats): a table that changes in place and keeps its keys in the order they came, as Python, Ruby and JavaScript promise. The guest says which keys are equal: `bucket` answers a text, a number or a keyword that equal keys share, and `same` settles two keys of one bucket.

    pairs(filled([["b", 1], ["a", 2], ["b", 3]])) #=> [["b", 3], ["a", 2]]
"""

use("retsu", [:first])

@doc """
table: an empty table under a guest's idea of equal keys.
"""
def table(bucket, same)
  {
    bucket:,
    same:,
    slots: cell({}),
    index: cell({}),
    next: cell(0),
    held: cell(0)
  }
end

@doc """
plain: an empty table whose keys are equal when blue says so.

    count_of(plain) #=> 0
"""
def plain()
  table((k) -> k, (a, b) -> a == b)
end

def bucket_of(d, k)
  bucket = d.bucket
  unless_nil(bucket(k), :no_bucket)
end

def unless_nil(x, other)
  if x.nil?
    other
  else
    x
  end
end

def filled(rows)
  d = plain
  map((r) -> put(d, r[0], r[1]), rows)
  d
end

def count_of(d)
  cell_get(d.held)
end

@doc """
slot_of: where a key stands, or nil.
"""
def slot_of(d, k)
  same = d.same
  slots = cell_get(d.slots)
  retsu::find_first(
    (i) -> same(get(slots, i)[0], k),
    unless_nil(get(cell_get(d.index), bucket_of(d, k)), [])
  )
end

@doc """
found: `[value]` for a key the table has, and nil for one it lacks, so a value of nil is told apart from no value.
"""
def found(d, k)
  i = slot_of(d, k)
  if not i.nil?
    [get(cell_get(d.slots), i)[1]]
  end
end

@doc """
put: hold `v` under `k`. A key already here keeps its place and its first spelling.
"""
def put(d, k, v)
  i = slot_of(d, k)
  if i.nil?
    b = bucket_of(d, k)
    new = cell_get(d.next)
    cell_put(d.slots, assoc(cell_get(d.slots), new, [k, v]))
    cell_put(
      d.index,
      assoc(
        cell_get(d.index),
        b,
        append(unless_nil(get(cell_get(d.index), b), []), [new])
      )
    )
    cell_put(d.next, new + 1)
    cell_put(d.held, cell_get(d.held) + 1)
  else
    slots = cell_get(d.slots)
    cell_put(d.slots, assoc(slots, i, [get(slots, i)[0], v]))
  end
  nil
end

@doc """
taken: remove a key: `[value]`, or nil when the table lacks it.
"""
def taken(d, k)
  i = slot_of(d, k)
  if not i.nil?
    v = get(cell_get(d.slots), i)[1]
    b = bucket_of(d, k)
    left = filter((j) -> j != i, get(cell_get(d.index), b))
    cell_put(d.slots, dissoc(cell_get(d.slots), i))
    cell_put(
      d.index,
      if left == []
        dissoc(cell_get(d.index), b)
      else
        assoc(cell_get(d.index), b, left)
      end
    )
    cell_put(d.held, cell_get(d.held) - 1)
    [v]
  end
end

@doc """
pairs: every key with its value, in order.
"""
def pairs(d)
  slots = cell_get(d.slots)
  filter((p) -> not p.nil?, map((i) -> get(slots, i), range(cell_get(d.next))))
end

@doc """
after_slot: the first pair at or behind the slot `i`, as `[slot, key, value]`, or nil: a guest's loop over a table it is changing asks for one pair at a time.
"""
def after_slot(d, i)
  if i < cell_get(d.next)
    p = get(cell_get(d.slots), i)
    if p.nil?
      after_slot(d, i + 1)
    else
      [i, p[0], p[1]]
    end
  end
end

def emptied(d)
  cell_put(d.slots, {})
  cell_put(d.index, {})
  cell_put(d.next, 0)
  cell_put(d.held, 0)
end

test "a key written again keeps its place, and one removed and written again goes last"
  d = filled([["b", 1], ["a", 2], ["c", 3]])
  put(d, "b", 9)
  assert pairs(d) == [["b", 9], ["a", 2], ["c", 3]]
  assert taken(d, "b") == [9]
  put(d, "b", 1)
  assert map(first, pairs(d)) == %w[a c b]
  assert count_of(d) == 3
end

test "no value and a value of nil are told apart"
  d = filled([["a", nil]])
  assert found(d, "a") == [nil]
  assert found(d, "b").nil?
  assert taken(d, "b").nil?
end

test "a nil key is a key"
  d = filled([[nil, 1]])
  assert found(d, nil) == [1]
end

test "keys the guest calls equal are one key, and keys that only share a bucket are two"
  d = table((k) -> k % 10, (a, b) -> a % 100 == b % 100)
  put(d, 1, :a)
  put(d, 101, :b)
  put(d, 11, :c)
  assert pairs(d) == [[1, :b], [11, :c]]
  assert taken(d, 201) == [:b]
  assert found(d, 11) == [:c]
end

test "a loop that asks one pair at a time passes over what was removed"
  d = filled([["a", 1], ["b", 2], ["c", 3]])
  taken(d, "b")
  assert after_slot(d, 1) == [2, "c", 3]
  assert after_slot(d, 3).nil?
  emptied(d)
  assert after_slot(d, 0).nil?
  assert count_of(d) == 0
end
