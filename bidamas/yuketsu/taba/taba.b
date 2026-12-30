@moduledoc """
taba: Blood's `simd<T, N>` vectors as lists of N lanes. Every operator works lane by lane with the scalar rules, so a vector program gives the same answer with no vector machine under it.

    lanes("+", "u8", false, [1, 2], [3, 4]) #=> [4, 6]
"""

use("retsu", %i[first flat_map])

use(
  "tsugiki/haba",
  %i[
    below
    bits_of
    converted
    exact
    flip_bits
    fused
    of_bits
    saturating
    shl
    shr
    wrapping
  ]
)

use("tsugiki/nagare", [:missing])

use(
  "yuketsu/miyaku",
  %i[cut filled intrinsic item_at number_word size_bits splice]
)

NAMES = {"+" => "add", "-" => "sub", "*" => "mul", "/" => "div", "%" => "rem"}
FLOATS = %w[f16 f32 f64]

@doc """
lane: one lane of an operator on lanes of type `t`, trapping as a scalar does, or wrapping when `wraps` says so.
"""
def lane(op, t, wraps, a, b)
  if op == "=="
    a == b
  elsif op == "!="
    a != b
  elsif op == "<"
    less?(t, a, b)
  elsif op == ">"
    less?(t, b, a)
  elsif op == "<="
    not_a_number?(a, b) == false and not less?(t, b, a)
  elsif op == ">="
    not_a_number?(a, b) == false and not less?(t, a, b)
  elsif t == "bool"
    if op == "&"
      a and b
    elsif op == "|"
      a or b
    else
      a != b
    end
  elsif op == "&"
    bit_and(a, b)
  elsif op == "|"
    bit_or(a, b)
  elsif op == "^"
    bit_xor(a, b)
  elsif op == "<<"
    shl(size_bits(t), starts_with?(t, "i"), a, b)
  elsif op == ">>"
    shr(size_bits(t), starts_with?(t, "i"), a, b)
  elsif member?(t, FLOATS)
    float_lane(op, t, a, b)
  elsif wraps and op != "/" and op != "%"
    wrapping(t, get(NAMES, op), a, b)
  else
    exact(t, get(NAMES, op), a, b)
  end
end

def less?(t, a, b)
  if t == "u64"
    below(a, b)
  else
    a < b
  end
end

def not_a_number?(a, b)
  a != a or b != b
end

def float_lane(op, t, a, b)
  r = if op == "+"
    a + b
  elsif op == "-"
    a - b
  elsif op == "*"
    a * b
  else
    yuketsu::miyaku::float_div(a, b)
  end
  converted("f64", t, r)
end

@doc """
lanes: an operator over two vectors, or over a vector and one number for every lane.

    lanes(">>", "u8", false, [240], 4) #=> [15]
"""
def lanes(op, t, wraps, a, b)
  step = lane_step(op, t, wraps)
  if list?(b)
    map((i) -> step(a[i], b[i]), range(length(a)))
  else
    map((x) -> step(x, b), a)
  end
end

@doc """
lane_step: an operator on lanes of one type, chosen once for the whole vector.
"""
def lane_step(op, t, wraps)
  whole = starts_with?(t, "u")
  if whole and op == "^"
    bit_xor
  elsif whole and op == "&"
    bit_and
  elsif whole and op == "|"
    bit_or
  elsif whole and wraps and op == "+" and t != "u64"
    mask = shift_left(1, size_bits(t)) - 1
    (x, y) -> bit_and(x + y, mask)
  elsif wraps and op == "+" and t == "u64"
    wrapping_add
  else
    (x, y) -> lane(op, t, wraps, x, y)
  end
end

@doc """
inside: the lane type and the lane count a type's text names.

    inside("simd<u8,16>") #=> ["u8", 16]
"""
def inside(text)
  known = get(cell_get(READ), text)
  if known.nil?
    cell_put(READ, assoc(cell_get(READ), text, read_inside(text)))
    get(cell_get(READ), text)
  else
    known
  end
end

READ = cell({})

def read_inside(text)
  if starts_with?(text, "simd<")
    parts = split(replace(replace(text, "simd<", ""), ">", ""), ",")
    [parts[0], to_int(parts[1])]
  else
    [text, 0]
  end
end

@doc """
vector_word: one of Blood's vector intrinsics, with the texts of its answer's type and of its arguments' types.

    vector_word("simd_splat", ["simd<u8,4>", "u8"], [7]) #=> [7, 7, 7, 7]
"""
def vector_word(name, ts, xs)
  a = first(xs)
  out = inside(ts[0])
  t = inside(ts[1])
  if name == "simd_splat"
    filled(a, out[1])
  elsif name == "simd_from_array" or name == "simd_to_array"
    a
  elsif name == "simd_lane"
    item_at(a, xs[1])
  elsif name == "simd_load_slice"
    cut(a, xs[1], xs[1] + out[1])
  elsif name == "simd_load"
    loaded(out, a, xs[1])
  elsif name == "simd_store" or name == "simd_store_slice"
    part = if name == "simd_store"
      flat_map(a, (x) -> spelled(t[0], x))
    else
      a
    end
    at = xs[2]
    cut(cell_get(xs[1]), at, at + length(part))
    cell_put(xs[1], splice(cell_get(xs[1]), at, at + length(part), part))
    nil
  elsif name == "simd_movemask"
    reduce(
      fn(acc, i)
        if a[i]
          bit_or(acc, shift_left(1, i))
        else
          acc
        end
      end,
      0,
      range(length(a))
    )
  elsif name == "simd_select"
    map(
      fn(i)
        if a[i]
          xs[1][i]
        else
          xs[2][i]
        end
      end,
      range(length(a))
    )
  elsif name == "simd_fma"
    if out[1] == 0
      fused(out[0], a, xs[1], xs[2])
    else
      map((i) -> fused(out[0], a[i], xs[1][i], xs[2][i]), range(length(a)))
    end
  elsif name == "simd_reduce_add"
    summed(t[0], a)
  elsif name == "simd_sat_add" or name == "simd_sat_sub"
    op = replace(name, "simd_sat_", "")
    map((i) -> saturating(t[0], op, a[i], xs[1][i]), range(length(a)))
  elsif starts_with?(name, "rotate_")
    turned(name, t[0], a, xs[1])
  elsif name == "simd_popcount"
    map((x) -> number_word(t[0], "count_ones", x, []), a)
  elsif name == "simd_alignr"
    k = xs[2]
    map(
      fn(i)
        if i + k < length(a)
          a[i + k]
        elsif i + k < 2 * length(a)
          xs[1][i + k - length(a)]
        else
          0
        end
      end,
      range(length(a))
    )
  elsif name == "simd_swizzle"
    map(
      fn(i)
        k = xs[1][i]
        if k < 16
          a[16 * floor(i / 16) + k]
        else
          0
        end
      end,
      range(length(a))
    )
  elsif member?(name, %w[simd_sdot simd_udot simd_usdot])
    dotted(out[0], a, xs[1], xs[2])
  elsif name == "simd_madd"
    map(
      fn(i)
        wrapping(
          out[0],
          "add",
          a[2 * i] * xs[1][2 * i],
          a[2 * i + 1] * xs[1][2 * i + 1]
        )
      end,
      range(out[1])
    )
  elsif name == "simd_compress"
    kept = filter((i) -> chosen?(xs[1], i), range(length(a)))
    append(map((i) -> a[i], kept), filled(0, length(a) - length(kept)))
  elsif starts_with?(name, "simd_widen_")
    a
  else
    missing("the intrinsic `#{name}`")
  end
end

def turned(name, t, xs, by)
  n = size_bits(t)
  back = bit_and(by, n - 1)
  k = if name == "rotate_left"
    back
  else
    bit_and(n - back, n - 1)
  end
  if starts_with?(t, "u") and n < 64
    mask = shift_left(1, n) - 1
    map(
      fn(x)
        bit_and(bit_or(shift_left(x, k), shift_right_logical(x, n - k)), mask)
      end,
      xs
    )
  else
    map((x) -> intrinsic(name, [t, t], [x, by]), xs)
  end
end

def chosen?(mask, i)
  if list?(mask)
    mask[i] == true
  else
    bit_and(shift_right_logical(mask, i), 1) == 1
  end
end

def summed(t, xs)
  if member?(t, FLOATS)
    reduce((acc, x) -> float_lane("+", t, acc, x), 0.0, xs)
  else
    reduce((acc, x) -> wrapping(t, "add", acc, x), 0, xs)
  end
end

def dotted(t, acc, a, b)
  map(
    fn(k)
      sum = reduce((s, j) -> s + a[4 * k + j] * b[4 * k + j], 0, range(4))
      wrapping(t, "add", acc[k], sum)
    end,
    range(length(acc))
  )
end

def bytes_of(t)
  if t == "f64"
    8
  elsif t == "f32"
    4
  elsif t == "f16"
    2
  else
    size_bits(t) / 8
  end
end

def loaded(out, bytes, at)
  n = bytes_of(out[0])
  part = cut(bytes, at, at + n * out[1])
  if out[0] == "u8"
    part
  else
    map(
      fn(i)
        bits = reduce(
          (acc, j) -> bit_or(acc, shift_left(part[i * n + j], 8 * j)),
          0,
          range(n)
        )
        if out[0] == "f64"
          of_bits(bits)
        elsif member?(out[0], FLOATS)
          intrinsic("bitcast", [out[0], "u32"], [bits])
        else
          wrapping(out[0], "add", bits, 0)
        end
      end,
      range(out[1])
    )
  end
end

def spelled(t, x)
  bits = if t == "f64"
    bits_of(x)
  elsif member?(t, FLOATS)
    intrinsic("bitcast", ["u32", t], [x])
  else
    x
  end
  map((j) -> bit_and(shift_right_logical(bits, 8 * j), 255), range(bytes_of(t)))
end

def flipped(t, xs)
  map(
    fn(x)
      if t == "bool"
        not x
      else
        flip_bits(size_bits(t), starts_with?(t, "i"), x)
      end
    end,
    xs
  )
end

test "lanes follow the scalar rules"
  assert lanes("+", "u8", true, [255, 1], [1, 1]) == [0, 2]
  assert lanes("<", "u64", false, [1], [-1]) == [true]
  assert lanes(">>", "u8", false, [240], 4) == [15]
end

test "vector words"
  assert vector_word("simd_splat", ["simd<u8,4>", "u8"], [7]) == [7, 7, 7, 7]
  assert vector_word(
    "simd_movemask",
    ["u32", "simd<bool,3>"],
    [[true, false, true]]
  ) == 5
  assert vector_word(
    "simd_load",
    ["simd<u16,2>", "Vec<u8>", "u64"],
    [[1, 0, 0, 1], 0]
  ) == [1, 256]
  assert vector_word(
    "simd_alignr",
    ["simd<u8,2>", "simd<u8,2>", "simd<u8,2>", "u32"],
    [[1, 2], [3, 4], 1]
  ) == [2, 3]
end

test "a vector turns as its lanes do"
  assert map(
    fn(k)
      vector_word(
        "rotate_left",
        ["simd<u32,1>", "simd<u32,1>"],
        [[2_147_483_649], k]
      )
    end,
    [0, 1, 31, 32]
  ) == [[2_147_483_649], [3], [3_221_225_472], [2_147_483_649]]
  assert vector_word(
    "rotate_right",
    ["simd<u32,1>", "simd<u32,1>"],
    [[1], 1]
  ) == [2_147_483_648]
end
