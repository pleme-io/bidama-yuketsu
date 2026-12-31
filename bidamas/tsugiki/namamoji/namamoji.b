@moduledoc """
namamoji (生文字, raw characters): text that may hold any byte, for a guest language whose text is bytes. A blue string is always UTF-8, so a byte that is not is carried as one reserved character, U+10F700 plus the byte, and is given back as that byte wherever bytes are asked for. Real text that uses a reserved character is carried byte by byte too, so nothing is mistaken. It is off until `carried(true)`: then text that is not UTF-8 is nil, as in blue.

    raw_text([195, 169]) #=> "é"
"""

CARRIED = cell(false)

@doc """
carried: whether text holds stray bytes from here on.

    carried(false) #=> nil
"""
def carried(yes)
  cell_put(CARRIED, yes)
  nil
end

def carrier(b)
  bytes_text([244, 143, 156 + shift_right_logical(b, 6), 128 + bit_and(b, 63)])
end

def carrier?(ch)
  bs = text_bytes(ch)
  length(bs) == 4 and
    bs[0] == 244 and
    bs[1] == 143 and
    bs[2] >= 156 and
    bs[2] < 160
end

@doc """
raw_bytes: the bytes a text stands for.

    raw_bytes("é") #=> [195, 169]
"""
def raw_bytes(s)
  bs = text_bytes(s)
  if cell_get(CARRIED) and member?(244, bs)
    flat_map(
      chars(s),
      fn(ch)
        if carrier?(ch)
          c = text_bytes(ch)
          [shift_left(c[2] - 156, 6) + c[3] - 128]
        else
          text_bytes(ch)
        end
      end
    )
  else
    bs
  end
end

@doc """
raw_text: the text of some bytes, or nil when they are not UTF-8 and stray bytes are not carried.

    raw_text([255]) #=> nil
"""
def raw_text(bs)
  whole = bytes_text(bs)
  if not cell_get(CARRIED)
    whole
  elsif whole != nil and not any?(carrier?, chars(whole))
    whole
  else
    join(pieces(bs, 0, length(bs), []), "")
  end
end

def pieces(bs, at, n, acc)
  if at >= n
    reverse(acc)
  else
    size = length_at(bs[at])
    ch = if at + size <= n
      bytes_text(map((i) -> bs[at + i], range(size)))
    end
    if ch.nil? or carrier?(ch)
      pieces(bs, at + 1, n, cons(carrier(bs[at]), acc))
    else
      pieces(bs, at + size, n, cons(ch, acc))
    end
  end
end

def length_at(b)
  if b < 192
    1
  elsif b < 224
    2
  elsif b < 240
    3
  else
    4
  end
end

@doc """
raw_joined: two texts as one, where the end of the first and the start of the second may be halves of one character.

    raw_joined("a", "b") #=> "ab"
"""
def raw_joined(a, b)
  whole = "#{a}#{b}"
  if cell_get(CARRIED) and member?(244, text_bytes(whole))
    raw_text(raw_bytes(whole))
  else
    whole
  end
end

def carrying(f)
  carried(true)
  out = begin
    [f()]
  rescue e
    carried(false)
    raise(e)
  end
  carried(false)
  out[0]
end

@doc """
broken_at: where the first byte that starts no UTF-8 character is, from `i` on, or nil when the bytes are all text.

    broken_at([47, 195, 169, 128], 0) #=> 3
"""
def broken_at(bs, i)
  if i >= length(bs)
    return
  end
  w = length_at(bs[i])
  if i + w > length(bs) or bytes_text(map((k) -> bs[i + k], range(w))).nil?
    i
  else
    broken_at(bs, i + w)
  end
end

def tail_end(bs, at, stop)
  if at < stop and at < length(bs) and bit_and(bs[at], 192) == 128
    tail_end(bs, at + 1, stop)
  else
    at
  end
end

def mended_from(bs, at, acc)
  if at >= length(bs)
    return join(reverse(acc), "")
  end
  stop = tail_end(bs, at + 1, at + length_at(bs[at]))
  ch = bytes_text(map((i) -> bs[at + i], range(stop - at)))
  mended_from(
    bs,
    stop,
    cons(
      if ch.nil?
        MARK
      else
        ch
      end,
      acc
    )
  )
end

MARK = bytes_text([239, 191, 189])

@doc """
mended: a text with the mark for a broken character, U+FFFD, in place of each run of stray bytes that starts one.

    mended("é") #=> "é"
"""
def mended(s)
  if cell_get(CARRIED) and any?(carrier?, chars(s))
    mended_from(raw_bytes(s), 0, [])
  else
    s
  end
end

@doc """
code_text: the text of one code point.

    code_text(233) #=> "é"
"""
def code_text(cp)
  low = (k) -> 128 + bit_and(shift_right(cp, k), 63)
  bytes_text(
    if cp < 128
      [cp]
    elsif cp < 2048
      [192 + shift_right(cp, 6), low(0)]
    elsif cp < 65536
      [224 + shift_right(cp, 12), low(6), low(0)]
    else
      [240 + shift_right(cp, 18), low(12), low(6), low(0)]
    end
  )
end

test "a mended text has one mark for each broken character"
  assert mended_from([97, 226, 130, 98], 0, []) == "a#{MARK}b"
  assert mended_from([128, 128], 0, []) == "#{MARK}#{MARK}"
  assert mended_from(text_bytes("aé€😀"), 0, []) == "aé€😀"
  assert mended_from([], 0, []) == ""
  assert carrying(() -> mended(raw_text([240, 159]))) == MARK
end

test "a broken text says where: a stray byte, a cut character, a surrogate"
  assert broken_at([], 0).nil?
  assert broken_at(text_bytes("aé€😀"), 0).nil?
  assert broken_at([97, 128], 0) == 1
  assert broken_at([120, 226, 130], 0) == 1
  assert broken_at([237, 160, 128], 0) == 0
end

test "every byte comes back as it was, alone and beside text"
  all = range(256)
  assert carrying(() -> raw_bytes(raw_text(all))) == all
  mixed = [97, 255, 195, 169, 195, 40, 240, 159, 0]
  assert carrying(() -> raw_bytes(raw_text(mixed))) == mixed
  assert carrying(() -> length(chars(raw_text(mixed)))) == 8
  assert carrying(() -> raw_text([])) == ""
end

test "real text that uses a reserved character is not mistaken for a byte"
  own = [244, 143, 159, 191]
  assert carrying(() -> raw_bytes(raw_text(own))) == own
  assert carrying(() -> raw_text(own) != raw_text([255]))
  last = [244, 143, 191, 191]
  assert carrying(() -> raw_text(last)) == bytes_text(last)
end

test "two halves of a character join to the character"
  assert carrying(() -> raw_joined(raw_text([195]), raw_text([169]))) == "é"
end

test "nothing is carried until it is asked for"
  assert raw_text([255]).nil?
  assert raw_text([]) == ""
end

test "code_text"
  assert code_text(233) == "é"
end

test "carried"
  assert carried(false).nil?
end
