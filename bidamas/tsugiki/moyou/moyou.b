@moduledoc """
moyou (模様, a pattern): the parts a regular expression is matched with, for any guest whose library has one. A pattern is a function `(cs, i, held, on)`: `cs` the numbers of the text, `i` the place, `held` the places of the groups, and `on` what goes on after it, which answers nil to ask for another way. A guest reads its own syntax and joins these parts.

    begun(every_part([one_of((c) -> c == 97), one_of((c) -> c == 98)]), [97, 98, 99], 0) #=> [2, {}]
"""

use("retsu", %i[first rest])

@doc """
begun: a pattern tried at one place: `[end, groups]`, or nil.
"""
def begun(p, cs, i)
  p(cs, i, {}, (j, held) -> [j, held])
end

@doc """
begun_whole: a pattern that must reach `last`.
"""
def begun_whole(p, cs, i, last)
  p(
    cs,
    i,
    {},
    fn(j, held)
      if j == last
        [j, held]
      end
    end
  )
end

@doc """
sought: the first place from `i` on where a pattern fits: `[start, end, groups]`, or nil. `may_start` is a test of the first character, or nil when any may start it.
"""
def sought(p, cs, i, last, may_start)
  if i > last
    nil
  elsif not may_start.nil? and (i == last or not may_start(cs[i]))
    if i == last
      nil
    else
      sought(p, cs, i + 1, last, may_start)
    end
  else
    r = begun(p, cs, i)
    if r.nil?
      sought(p, cs, i + 1, last, may_start)
    else
      [i, r[0], r[1]]
    end
  end
end

@doc """
one_of: one character that passes a test.
"""
def one_of(fits)
  fn(cs, i, held, on)
    if i < length(cs) and fits(cs[i])
      on(i + 1, held)
    end
  end
end

@doc """
run_of: these characters, one after another.
"""
def run_of(points)
  n = length(points)
  fn(cs, i, held, on)
    if i + n <= length(cs) and same_run(points, cs, i, 0, n)
      on(i + n, held)
    end
  end
end

def same_run(points, cs, i, k, n)
  if k == n
    true
  elsif points[k] == cs[i + k]
    same_run(points, cs, i, k + 1, n)
  else
    false
  end
end

def empty_part()
  (_cs, i, held, on) -> on(i, held)
end

def every_part(ps)
  if ps == []
    empty_part
  elsif length(ps) == 1
    ps[0]
  else
    a = first(ps)
    b = every_part(rest(ps))
    (cs, i, held, on) -> a(cs, i, held, (j, h) -> b(cs, j, h, on))
  end
end

@doc """
either_part: the first of several patterns after which the rest fits.
"""
def either_part(ps)
  (cs, i, held, on) -> first_way(ps, 0, cs, i, held, on)
end

def first_way(ps, k, cs, i, held, on)
  if k < length(ps)
    p = ps[k]
    p(cs, i, held, on) or first_way(ps, k + 1, cs, i, held, on)
  end
end

@doc """
many_of: a run of single characters that pass a test, at least `low` and at most `high` (nil for no end): `:most` first, `:least` first, or `:all` with no way back.
"""
def many_of(fits, low, high, how)
  fn(cs, i, held, on)
    room = length(cs) - i
    top = if high.nil? or high > room
      room
    else
      high
    end
    if top < low
      nil
    elsif how == :least
      if fitting(fits, cs, i, 0, low) == low
        least_first(fits, cs, i, low, top, held, on)
      end
    else
      n = fitting(fits, cs, i, 0, top)
      if n < low
        nil
      elsif how == :all
        on(i + n, held)
      else
        most_first(i, n, low, held, on)
      end
    end
  end
end

def fitting(fits, cs, i, n, top)
  if n < top and fits(cs[i + n])
    fitting(fits, cs, i, n + 1, top)
  else
    n
  end
end

def most_first(i, n, low, held, on)
  r = on(i + n, held)
  if not r.nil?
    r
  elsif n > low
    most_first(i, n - 1, low, held, on)
  end
end

def least_first(fits, cs, i, n, top, held, on)
  r = on(i + n, held)
  if not r.nil?
    r
  elsif n < top and fits(cs[i + n])
    least_first(fits, cs, i, n + 1, top, held, on)
  end
end

@doc """
many_parts: a pattern again and again, as `many_of` counts it. A turn that takes nothing is the last one.
"""
def many_parts(p, low, high, how)
  if how == :all
    alone(many_parts(p, low, high, :most))
  else
    (cs, i, held, on) -> turns(p, low, high, how, cs, i, held, on, 0, -1)
  end
end

def turns(p, low, high, how, cs, i, held, on, n, from)
  again = fn()
    if (high.nil? or n < high) and (i != from or n < low)
      p(cs, i, held, (j, h) -> turns(p, low, high, how, cs, j, h, on, n + 1, i))
    end
  end
  if n < low
    again()
  elsif how == :least
    on(i, held) or again()
  else
    again() or on(i, held)
  end
end

@doc """
alone: a pattern whose first way is its only one.
"""
def alone(p)
  fn(cs, i, held, on)
    r = p(cs, i, held, (j, h) -> [j, h])
    if not r.nil?
      on(r[0], r[1])
    end
  end
end

@doc """
kept: a pattern whose place is kept as group `n`: `[start, end]`.
"""
def kept(n, p)
  fn(cs, i, held, on)
    p(cs, i, held, (j, h) -> on(j, assoc(assoc(h, n, [i, j]), :last, n)))
  end
end

@doc """
again_as: what group `n` held, once more; `alike` compares two characters.
"""
def again_as(n, alike)
  fn(cs, i, held, on)
    g = get(held, n)
    if not g.nil?
      size = g[1] - g[0]
      if i + size <= length(cs) and
          every?((k) -> alike(cs[g[0] + k], cs[i + k]), range(size))
        on(i + size, held)
      end
    end
  end
end

@doc """
when_held: one pattern when group `n` holds something, another when it does not.
"""
def when_held(n, yes, no)
  fn(cs, i, held, on)
    if get(held, n).nil?
      no(cs, i, held, on)
    else
      yes(cs, i, held, on)
    end
  end
end

@doc """
ahead: a pattern that must fit from here, and takes nothing; `back` is how far before here it starts.
"""
def ahead(p, back)
  fn(cs, i, held, on)
    if i >= back
      r = looked(p, cs, i, held, back)
      if not r.nil?
        on(i, r[1])
      end
    end
  end
end

@doc """
not_ahead: the same, when the pattern must not fit.
"""
def not_ahead(p, back)
  fn(cs, i, held, on)
    if i < back or looked(p, cs, i, held, back).nil?
      on(i, held)
    end
  end
end

def looked(p, cs, i, held, back)
  p(
    cs,
    i - back,
    held,
    fn(j, h)
      if back == 0 or j == i
        [j, h]
      end
    end
  )
end

@doc """
where: a place that passes a test of the text and the place.
"""
def where(fits)
  fn(cs, i, held, on)
    if fits(cs, i)
      on(i, held)
    end
  end
end

test "a run gives back what the rest needs"
  a = (c) -> c == 97
  any_one = (_c) -> true
  text = [97, 97, 97, 98]
  assert begun(
    every_part([many_of(a, 0, nil, :most), run_of([97, 98])]),
    text,
    0
  ) == [4, {}]
  assert begun(
    every_part([many_of(a, 0, nil, :all), run_of([97, 98])]),
    text,
    0
  ).nil?
  assert begun(kept(1, many_of(any_one, 1, nil, :least)), text, 0) ==
    [1, {1 => [0, 1], last: 1}]
  assert begun(many_of(a, 5, nil, :most), text, 0).nil?
  assert begun(many_of(a, 0, nil, :most), [], 0) == [0, {}]
end

test "a turn that takes nothing ends the loop"
  p = many_parts(many_of((c) -> c == 97, 0, nil, :most), 0, nil, :most)
  assert begun(p, [97, 97, 98], 0) == [2, {}]
end

test "either way, and what stands before or after"
  a = run_of([97])
  b = run_of([98])
  p = every_part([either_part([a, every_part([a, b])]), ahead(run_of([99]), 0)])
  assert begun(p, [97, 98, 99], 0) == [2, {}]
  assert begun(not_ahead(a, 1), [97, 98], 1).nil?
  assert begun(ahead(a, 1), [97, 98], 1) == [1, {}]
  assert sought(b, [97, 97, 98], 0, 3, nil) == [2, 3, {}]
  assert sought(b, [97], 0, 1, nil).nil?
end

test "a group is found again, and asked for"
  same_one = (x, y) -> x == y
  p = every_part(
    [
      kept(1, many_of((_c) -> true, 1, nil, :most)),
      again_as(1, same_one),
      when_held(1, empty_part, run_of([0]))
    ]
  )
  assert begun_whole(p, [97, 98, 97, 98], 0, 4)[0] == 4
  assert begun_whole(p, [97, 98, 97], 0, 3).nil?
end
