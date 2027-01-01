@moduledoc """
yomu: Blood source text as tokens. A token is a map: `t` its kind, `s` its text, `nl` whether a line break came before it, `gap` whether anything did. A string carries `parts`, each text or the tokens of an expression inside it.

    map((t) -> t.s, tokens("a + 1")) #=> ["a", "+", "1", ""]
"""

use("moji", %i[is_alpha is_digit trim])
use("retsu", %i[first last rest])
use("tsugiki/namamoji", [:code_text])

OPS3 = %w[..= <<=]

OPS2 = %w[=> -> == != <= >= && || ?? .. << += -= *= /= %= &= |= ^= ::]

ESCAPES_CR = bytes_text([13])

ESCAPES = {
  "n" => line_break,
  "t" => "\t",
  "r" => bytes_text([13]),
  "0" => bytes_text([0]),
  "e" => bytes_text([27])
}

@doc """
tokens: the tokens of `text`, the last of kind `:eof`.

    length(tokens("")) #=> 1
"""
def tokens(text)
  cs = chars(text)
  told(reverse(scan(cs, length(cs), 0, [], false, false)))
end

@doc """
told: tokens whose `///` lines are carried by the token after them, as `doc`.
"""
def told(toks)
  if any?((t) -> t.t == :doc, toks)
    out = reduce(
      fn(acc, t)
        if t.t == :doc
          [acc[0], cons(t.s, acc[1])]
        elsif acc[1] == []
          [cons(t, acc[0]), []]
        else
          [cons(assoc(t, :doc, join(reverse(acc[1]), line_break)), acc[0]), []]
        end
      end,
      [[], []],
      toks
    )
    reverse(out[0])
  else
    toks
  end
end

def token(t, s, nl, gap)
  {t:, s:, nl:, gap:}
end

def at(cs, n, i)
  if i < n
    cs[i]
  else
    ""
  end
end

def scan(cs, n, i, acc, nl, gap)
  if i >= n
    cons(token(:eof, "", true, true), acc)
  else
    c = cs[i]
    if c == line_break
      scan(cs, n, i + 1, acc, true, true)
    elsif c == " " or c == "\t" or c == ESCAPES_CR
      scan(cs, n, i + 1, acc, nl, true)
    elsif c == "/" and at(cs, n, i + 1) == "/" and at(cs, n, i + 2) == "/"
      stop = line_end(cs, n, i)
      said = trim(slice(cs, i + 3, stop))
      scan(cs, n, stop, cons(token(:doc, said, nl, true), acc), nl, true)
    elsif c == "/" and at(cs, n, i + 1) == "/" or i == 0 and c == "#"
      scan(cs, n, line_end(cs, n, i), acc, nl, true)
    else
      one(cs, n, i, c, acc, nl, gap)
    end
  end
end

def one(cs, n, i, c, acc, nl, gap)
  q = at(cs, n, i + 1)
  if c == "\""
    quoted(cs, n, i, acc, nl, gap)
  elsif c == "r" and (q == "\"" or q == "#" and at(cs, n, i + 2) != " ")
    raw(cs, n, i + 1, acc, nl, gap)
  elsif (c == "b" or c == "c") and q == "\""
    r = text_to(cs, n, i + 2, BYTES_STOP, "", [])
    push(cs, n, r[0], assoc(token(:bytes, "", nl, gap), :bytes, r[1]), acc)
  elsif c == "'"
    r = text_to(cs, n, i + 1, "'", "", [])
    push(cs, n, r[0], assoc(token(:char, "", nl, gap), :bytes, r[1]), acc)
  elsif is_alpha(c) or c == "_"
    e = name_end(cs, n, i)
    push(cs, n, e, token(:id, slice(cs, i, e), nl, gap), acc)
  elsif is_digit(c)
    e = number_end(cs, n, i)
    push(cs, n, e, token(:num, slice(cs, i, e), nl, gap), acc)
  else
    op = op_at(cs, n, i, c, q)
    push(cs, n, i + length(chars(op)), token(:op, op, nl, gap), acc)
  end
end

def push(cs, n, i, tok, acc)
  scan(cs, n, i, cons(tok, acc), false, false)
end

def slice(cs, from, to)
  join(map((i) -> cs[i], range(from, to)), "")
end

def line_end(cs, n, i)
  if i >= n or cs[i] == line_break
    i
  else
    line_end(cs, n, i + 1)
  end
end

def name_end(cs, n, i)
  c = at(cs, n, i)
  if c != "" and (is_alpha(c) or is_digit(c) or c == "_")
    name_end(cs, n, i + 1)
  else
    i
  end
end

def number_end(cs, n, i)
  e = name_end(cs, n, i)
  c = at(cs, n, e)
  if c == "." and
      is_digit(at(cs, n, e + 1)) and
      not member?(at(cs, n, i - 1), ["."])
    number_end(cs, n, e + 1)
  elsif (c == "-" or c == "+") and exponent?(cs, i, e)
    name_end(cs, n, e + 1)
  else
    e
  end
end

def exponent?(cs, i, e)
  member?(cs[e - 1], %w[e E]) and
    not member?("x", map((j) -> cs[j], range(i, e)))
end

def op_at(cs, n, i, c, q)
  two = "#{c}#{q}"
  three = "#{two}#{at(cs, n, i + 2)}"
  if member?(three, OPS3)
    three
  elsif member?(two, OPS2)
    two
  else
    c
  end
end

def raw(cs, n, i, acc, nl, gap)
  h = hashes(cs, n, i, 0)
  if at(cs, n, i + h) == "\""
    e = raw_end(cs, n, i + h + 1, h)
    push(cs, n, e + 1 + h, plain(slice(cs, i + h + 1, e), nl, gap), acc)
  else
    e = name_end(cs, n, i + h)
    push(cs, n, e, token(:id, slice(cs, i + h, e), nl, gap), acc)
  end
end

def plain(text, nl, gap)
  assoc(token(:str, text, nl, gap), :parts, [text])
end

def hashes(cs, n, i, k)
  if at(cs, n, i + k) == "#"
    hashes(cs, n, i, k + 1)
  else
    k
  end
end

def raw_end(cs, n, i, h)
  if i >= n
    raise(:blood_syntax, "a raw string does not end")
  elsif cs[i] == "\"" and hashes(cs, n, i + 1, 0) >= h
    i
  else
    raw_end(cs, n, i + 1, h)
  end
end

def quoted(cs, n, i, acc, nl, gap)
  if at(cs, n, i + 1) == "\"" and at(cs, n, i + 2) == "\""
    e = block_end(cs, n, i + 3)
    push(
      cs,
      n,
      e + 3,
      assoc(token(:str, "", nl, gap), :parts, block(slice(cs, i + 3, e))),
      acc
    )
  else
    r = text_to(cs, n, i + 1, "\"", "", [])
    push(cs, n, r[0], assoc(token(:str, "", nl, gap), :parts, r[1]), acc)
  end
end

BLOCK_STOP = bytes_text([0])

@doc """
BYTES_STOP: the end of a text of bytes, in which a dollar is only a dollar.
"""
BYTES_STOP = "b\""

@doc """
block: the pieces of a block string: its first line break and its last go, and so does the closing line's margin at the start of each line.

    block("") #=> []
"""
def block(text)
  ls = split(replace(text, unlines(["\r"]), line_break), line_break)
  body = if length(ls) < 2
    text
  else
    margin = last(ls)
    join(
      map((l) -> after_margin(l, margin), take(length(ls) - 2, rest(ls))),
      line_break
    )
  end
  cs = chars("#{body}#{BLOCK_STOP}")
  text_to(cs, length(cs), 0, BLOCK_STOP, "", [])[1]
end

def after_margin(line, margin)
  if margin != "" and starts_with?(line, margin)
    join(drop(length(chars(margin)), chars(line)), "")
  elsif starts_with?(margin, line)
    ""
  else
    line
  end
end

def block_end(cs, n, i)
  if i >= n
    raise(:blood_syntax, "a block string does not end")
  elsif cs[i] == "\\"
    block_end(cs, n, i + 2)
  elsif cs[i] == "\"" and at(cs, n, i + 1) == "\"" and at(cs, n, i + 2) == "\""
    i
  else
    block_end(cs, n, i + 1)
  end
end

@doc """
text_to: the pieces of a quoted text from `i` to its closing `stop`, and where it ends: text as a string, `$name` and `${expr}` as a list of tokens, `\\\\xNN` as a byte.
"""
def text_to(cs, n, i, stop, buf, parts)
  c = at(cs, n, i)
  if c == ""
    raise(:blood_syntax, "a quoted text does not end")
  elsif c == stop or c == "\"" and stop == BYTES_STOP
    [i + 1, reverse(flush(buf, parts))]
  elsif c == "\\"
    escape(cs, n, i + 1, stop, buf, parts)
  elsif c == "$" and (stop == "\"" or stop == BLOCK_STOP)
    hole(cs, n, i + 1, stop, buf, parts)
  else
    text_to(cs, n, i + 1, stop, "#{buf}#{c}", parts)
  end
end

def flush(buf, parts)
  if buf == ""
    parts
  else
    cons(buf, parts)
  end
end

def escape(cs, n, i, stop, buf, parts)
  c = at(cs, n, i)
  if c == "x"
    b = hex(slice(cs, i + 1, i + 3))
    if b < 128
      text_to(cs, n, i + 3, stop, "#{buf}#{bytes_text([b])}", parts)
    else
      text_to(cs, n, i + 3, stop, "", cons(b, flush(buf, parts)))
    end
  elsif c == "u"
    e = find_char(cs, n, i, "}")
    text_to(
      cs,
      n,
      e + 1,
      stop,
      "#{buf}#{code_text(hex(slice(cs, i + 2, e)))}",
      parts
    )
  else
    text_to(cs, n, i + 1, stop, "#{buf}#{unescaped(c)}", parts)
  end
end

def unescaped(c)
  known = get(ESCAPES, c)
  if known.nil?
    c
  else
    known
  end
end

def hole(cs, n, i, stop, buf, parts)
  c = at(cs, n, i)
  if c == "$"
    text_to(cs, n, i + 1, stop, "#{buf}$", parts)
  elsif c == "{"
    e = hole_end(cs, n, i + 1, 0)
    text_to(
      cs,
      n,
      e + 1,
      stop,
      "",
      cons(tokens(slice(cs, i + 1, e)), flush(buf, parts))
    )
  elsif c != "" and (is_alpha(c) or c == "_")
    e = name_end(cs, n, i)
    text_to(
      cs,
      n,
      e,
      stop,
      "",
      cons(tokens(slice(cs, i, e)), flush(buf, parts))
    )
  else
    text_to(cs, n, i, stop, "#{buf}$", parts)
  end
end

def hole_end(cs, n, i, depth)
  c = at(cs, n, i)
  if c == ""
    raise(:blood_syntax, "a hole in a text does not end")
  elsif c == "}" and depth == 0
    i
  elsif c == "r" and raw_ahead?(cs, n, i)
    h = hashes(cs, n, i + 1, 0)
    hole_end(cs, n, raw_end(cs, n, i + h + 2, h) + 1 + h, depth)
  elsif c == "\""
    hole_end(cs, n, text_to(cs, n, i + 1, "\"", "", [])[0], depth)
  elsif c == "'"
    hole_end(cs, n, text_to(cs, n, i + 1, "'", "", [])[0], depth)
  elsif c == "{"
    hole_end(cs, n, i + 1, depth + 1)
  elsif c == "}"
    hole_end(cs, n, i + 1, depth - 1)
  else
    hole_end(cs, n, i + 1, depth)
  end
end

def raw_ahead?(cs, n, i)
  before = at(cs, n, i - 1)
  at(cs, n, i + 1 + hashes(cs, n, i + 1, 0)) == "\"" and
    not (is_alpha(before) or is_digit(before) or before == "_")
end

def find_char(cs, n, i, c)
  if i >= n
    raise(:blood_syntax, "an escape does not end")
  elsif cs[i] == c
    i
  else
    find_char(cs, n, i + 1, c)
  end
end

HEX = chars("0123456789abcdef")

@doc """
hex: the number a hexadecimal text names.

    hex("fF") #=> 255
"""
def hex(text)
  reduce(
    (a, c) -> a * 16 + position(downcase(c), HEX),
    0,
    chars(replace(text, "_", ""))
  )
end

test "a string holds its text, its holes and its escapes"
  t = first(tokens(join_lines(["\"a$b ${c + 1}", "$$\""])))
  assert map(
    fn(p)
      if string?(p)
        p
      else
        map((x) -> x.s, p)
      end
    end,
    t.parts
  ) == ["a", ["b", ""], " ", ["c", "+", "1", ""], "#{line_break}$"]
end

test "a range is not a decimal point, and an exponent keeps its sign"
  assert map((t) -> t.s, tokens("0..64 1.5e-3 0xe+1")) ==
    ["0", "..", "64", "1.5e-3", "0xe", "+", "1", ""]
end

test "line breaks are kept beside the token after them"
  assert map((t) -> t.nl, tokens(join_lines(["a // b", "c"]))) ==
    [false, true, true]
end

test "a block string loses its closing line's margin and keeps its holes"
  text = join_lines(["", "    a", "", "      $b", "    "])
  t = first(tokens("\"\"\"#{text}\"\"\""))
  assert length(t.parts) == 2
  assert first(t.parts) == join_lines(["a", "", "  "])
  assert block("") == []
end

test "a raw text in a hole keeps its quotes and its braces"
  t = first(tokens("\"a${r#\"${\"\"#}${b} c\""))
  assert length(t.parts) == 4
  assert first(t.parts[1]).parts == ["${\""]
  assert first(t.parts[2]).s == "b"
end

test "a text of bytes has no holes"
  assert length(tokens("b\"${\" x")) == length(tokens("b\"$\" x"))
end

test "hex"
  assert hex("fF") == 255
end
