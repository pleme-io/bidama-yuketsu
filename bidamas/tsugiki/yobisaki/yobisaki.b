@moduledoc """
yobisaki (呼び先, where a call goes): the order in which an object's classes are asked for a name. The order is C3, which Python, Raku and Dylan share: a class comes before its parents, parents keep the order they were written in, and an order that cannot hold both is refused.

    line_of("d", [["b", "a"], ["c", "a"]]) #=> ["d", "b", "c", "a"]
"""

use("kyohi", [:raised])
use("retsu", %i[first rest])

@doc """
line_of: the order for a class named `own`, whose parents, in the order written, have the orders `lines`. Raised as `:guest_line` when no order keeps every parent's own.

    line_of("a", []) #=> ["a"]
"""
def line_of(own, lines)
  cons(own, merged(append(lines, [map(first, lines)]), []))
end

def merged(lines, acc)
  left = filter((l) -> l != [], lines)
  if left == []
    reverse(acc)
  else
    next = retsu::find_first((l) -> not behind?(l[0], left), left)
    if next.nil?
      raise(
        :guest_line,
        "no order keeps #{join(map((l) -> to_s(l[0]), left), ", ")}"
      )
    end
    head = next[0]
    merged(
      map(
        fn(l)
          if l[0] == head
            rest(l)
          else
            l
          end
        end,
        left
      ),
      cons(head, acc)
    )
  end
end

def behind?(x, lines)
  any?((l) -> member?(x, rest(l)), lines)
end

@doc """
reached: the first class of `line` that has `name`, with what it holds: `[class, value]`, or nil. `held` answers a class's own names as a map.

    reached(["b", "a"], (c) -> get({"b" => {}, "a" => {"f" => 1}}, c), "f") #=> ["a", 1]
"""
def reached(line, held, name)
  owner = retsu::find_first((c) -> not get(held(c), name).nil?, line)
  if not owner.nil?
    [owner, get(held(owner), name)]
  end
end

@doc """
reached_after: the same, asking only the classes behind `own`, as `super` does.
"""
def reached_after(line, own, held, name)
  reached(behind(line, own), held, name)
end

def behind(line, own)
  if line == []
    []
  elsif line[0] == own
    rest(line)
  else
    behind(rest(line), own)
  end
end

def kin(c)
  get(
    {
      "a" => {"f" => 1, "g" => 2},
      "b" => {"f" => 3},
      "c" => {"f" => 4},
      "d" => {}
    },
    c
  )
end

test "a class with no parents is its own order"
  assert line_of("a", []) == ["a"]
end

test "a shared grandparent comes once, after every class that leads to it"
  assert line_of("z", [%w[x a b o], %w[y b c o]]) == %w[z x a y b c o]
end

test "parents that disagree on their order are refused"
  assert raised(() -> line_of("z", [%w[a b], %w[b a]])) == :guest_line
end

test "a name is found in the nearest class, and after a class in the next"
  line = line_of("d", [%w[b a], %w[c a]])
  assert reached(line, kin, "f") == ["b", 3]
  assert reached_after(line, "b", kin, "f") == ["c", 4]
  assert reached(line, kin, "g") == ["a", 2]
  assert reached(line, kin, "h").nil?
  assert reached_after(line, "a", kin, "f").nil?
end
