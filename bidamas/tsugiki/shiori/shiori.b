@moduledoc """
shiori (栞, a bookmark): a reader's place in the tokens of any language. A token is a map with its kind `t` and its text `s`; a word or a sign has kind `:id` or `:op`, and the last token is `:eof`. A refusal is raised under the kind the guest gives, so each language names its own faults.

    advance(reader([{t: :id, s: "a"}, {t: :eof, s: ""}], {fault: :guest_syntax, between: []})).s #=> "a"
"""

use("kazu", [:min])
use("kyohi", [:raised])

@doc """
reader: a place at the first of `toks`. `guest` says what the language calls its fault, and which signs may stand between the members of a list.

    place(reader([{t: :eof, s: ""}], {fault: :guest_syntax, between: [","]})) #=> 0
"""
def reader(toks, guest)
  {toks:, n: length(toks), at: cell(0), head: cell(false), guest:}
end

def place(p)
  cell_get(p.at)
end

@doc """
back_to: put the reader at the token `i`.
"""
def back_to(p, i)
  cell_put(p.at, i)
end

def ahead(p, k)
  p.toks[min(place(p) + k, p.n - 1)]
end

def peek(p)
  p.toks[place(p)]
end

@doc """
advance: the token here, stepping past it; the end is never passed.
"""
def advance(p)
  t = peek(p)
  if t.t != :eof
    back_to(p, place(p) + 1)
  end
  t
end

def op?(t, s)
  t.t == :op and t.s == s
end

def sees?(p, s)
  t = peek(p)
  t.s == s and (t.t == :op or t.t == :id)
end

@doc """
eat: step past `s` when it stands here, and say whether it did.
"""
def eat(p, s)
  if sees?(p, s)
    advance(p)
    true
  else
    false
  end
end

def refuse(p, wanted)
  near = join(map((k) -> ahead(p, k).s, range(5)), " ")
  raise(
    p.guest.fault,
    "token #{place(p)}: wanted #{wanted}, found #{peek(p).t} `#{near}`"
  )
end

def want(p, s)
  if not eat(p, s)
    refuse(p, "`#{s}`")
  end
end

def ident(p)
  if peek(p).t == :id
    advance(p).s
  else
    refuse(p, "a name")
  end
end

@doc """
in_head?: whether the reader stands in a head, where an open brace starts the body and not a value.
"""
def in_head?(p)
  cell_get(p.head)
end

@doc """
with_head: what `f` reads with the head set to `on`; the earlier head comes back after it.
"""
def with_head(p, on, f)
  held = in_head?(p)
  cell_put(p.head, on)
  out = f()
  cell_put(p.head, held)
  out
end

@doc """
until_close: what `one` reads, again and again, up to `close`; one of the guest's signs may stand between.
"""
def until_close(p, close, one)
  reverse(with_head(p, false, () -> gather(p, close, one, [])))
end

def gather(p, close, one, acc)
  if eat(p, close)
    acc
  elsif peek(p).t == :eof
    refuse(p, "`#{close}`")
  else
    x = one(p)
    any?((s) -> eat(p, s), p.guest.between)
    gather(p, close, one, cons(x, acc))
  end
end

@doc """
tried: what `f` reads, or nil with the reader back where it stood when `f` refuses. A fault of any other kind goes on.
"""
def tried(p, f)
  back = place(p)
  held = in_head?(p)
  begin
    f()
  rescue e
    if e.kind != p.guest.fault
      raise(e)
    end
    back_to(p, back)
    cell_put(p.head, held)
    nil
  end
end

def said(words)
  toks = map(
    fn(w)
      {
        t: if member?(w, ["(", ")", ",", ";"])
          :op
        else
          :id
        end,
        s: w
      }
    end,
    words
  )
  reader(
    append(toks, [{t: :eof, s: ""}]),
    {fault: :guest_syntax, between: [","]}
  )
end

test "a list is read up to its close, with or without a sign between"
  p = said(["a", ",", "b", "c", ")", "d"])
  assert until_close(p, ")", ident) == %w[a b c]
  assert ident(p) == "d"
  assert until_close(said([")"]), ")", ident) == []
end

test "a list that never closes is refused as the guest's own fault"
  assert raised(() -> until_close(said(["a"]), ")", ident)) == :guest_syntax
end

test "a reading that fails leaves the reader where it stood"
  p = said(%w[a b])
  got = tried(
    p,
    fn()
      ident(p)
      want(p, "(")
    end
  )
  assert got.nil?
  assert place(p) == 0
  assert tried(p, () -> ident(p)) == "a"
end

test "a fault of another kind is not taken for a reading that failed"
  p = said(["a"])
  assert raised(() -> tried(p, () -> raise(:other, "x"))) == :other
end

test "the end is never passed, and nothing before it is lost"
  p = said(["a"])
  advance(p)
  advance(p)
  advance(p)
  assert peek(p).t == :eof
  assert ahead(p, 9).t == :eof
end

test "a head holds inside, and the earlier one comes back"
  p = said(["a"])
  assert with_head(p, true, () -> in_head?(p))
  assert not in_head?(p)
end
