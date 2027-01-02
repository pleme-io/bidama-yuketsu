@moduledoc """
hagane (鋼, steel): a Blood program as blue source that compiles to machine code. Blood's names change, its loops leave early and its `mut` arguments come back changed; `kuzushi/steps` turns each into a definition that changes nothing, and blue checks, runs and compiles the source like any other. A form with no meaning here is refused by name, never guessed.

    cast("namespace a\nfn twice(n: i64) -> i64 { n * 2 }") #=> "def twice(n: Int) -> Int\n(n * 2)\nend\n"
"""

use("junjo", [:sort_by])
use("kuzushi/front", %i[names_in pair_value reach_from])
use("kuzushi/steps", %i[nothing_of tuple_form tuple_name unstepped])
use("kuzushi/written", [:written])
use("moji", [:substring])
use("retsu", %i[first flat_map last rest])
use("tsugiki/haba", [:number_bits])
use("yuketsu/kumu", %i[capital? items])
use("yuketsu/utsusu")

@doc """
KINDS: Blood's numbers and the kind each is held as.
"""
KINDS = [
  ["f64", :float],
  ["i16", :i16],
  ["i32", :i32],
  ["i64", :int],
  ["i8", :i8],
  ["isize", :int],
  ["u16", :u16],
  ["u32", :u32],
  ["u64", :whole],
  ["u8", :byte],
  ["usize", :whole]
]

@doc """
ENDS: the least and the most of each kind that is narrower than the word.
"""
ENDS = [
  [:byte, [0, 255]],
  [:i16, [-32768, 32767]],
  [:i32, [-2_147_483_648, 2_147_483_647]],
  [:i8, [-128, 127]],
  [:u16, [0, 65535]],
  [:u32, [0, 4_294_967_295]]
]

INTS = %i[bits byte i16 i32 i8 int u16 u32 whole]

@doc """
SIZES: how many bits each kind has, and whether it is signed. :bits and :whole are both Blood's u64: :whole is one this program never takes past the largest Int, :bits one that may be, held as the Int with the same bits (tsugiki/haba).
"""
SIZES = [
  [:bits, [64, "#f"]],
  [:byte, [8, "#f"]],
  [:i16, [16, "#t"]],
  [:i32, [32, "#t"]],
  [:i8, [8, "#t"]],
  [:int, [64, "#t"]],
  [:u16, [16, "#f"]],
  [:u32, [32, "#f"]],
  [:whole, [64, "#f"]]
]

UNSIGNED = [
  %w[+ tsugiki/haba/add_u64],
  %w[- tsugiki/haba/sub_u64],
  %w[* tsugiki/haba/mul_u64],
  %w[/ tsugiki/haba/div_u64],
  %w[% tsugiki/haba/rem_u64]
]

WRAPPED = [
  %w[wrapping_add tsugiki/haba/wrap_add],
  %w[wrapping_mul tsugiki/haba/wrap_mul],
  %w[wrapping_sub tsugiki/haba/wrap_sub]
]

SIGNED = %i[i16 i32 i8 int]

LOST = "a name whose value was refused"
BRANCHES = %i[block if match provide try]

@doc """
chooses?: whether an expression's answer comes from one of several places inside it.

    chooses?({k: :loop, body: {k: :block, body: []}}) #=> true
"""
def chooses?(e)
  member?(e.k, BRANCHES) or e.k == :loop or e.k == :for and e[:other] != nil
end

QUIET_LAYERS = %w[
  Arena
  std.mem.Arena
  std.sys.Host
  std.sys.SystemClock
  std.sys.SystemEnv
  std.sys.SystemFs
  std.sys.SystemStdio
  std.tasks.PoolTasks
]

COMPARED = [%w[== equal?], %w[!= not=], %w[< <], %w[<= <=], %w[> >], %w[>= >=]]

BITS = [%w[& bit_and], %w[| bit_or], %w[^ bit_xor]]

JOINED = [%w[&& and], %w[|| or]]

@doc """
STEEL: Blood's library words that have a form of their own here: the word, and the type it answers.
"""
STEEL = [
  ["std.sys.Stdio.eprintln", {word: "kiban/warn_line", t: :unit}],
  ["std.sys.Stdio.println", {word: "kiban/put_line", t: :unit}]
]

@doc """
FALLING: library words that can fail: the word, what it answers, and the number that stands for each failure.
"""
FALLING = [
  [
    "std.num.parse_u64",
    {
      word: "kiban/whole_of",
      t: :whole,
      faults: [["std.Malformed", -1], ["std.Overflow", -2]]
    }
  ]
]

@doc """
FILLER: the one part of a type that has none, since a blue record has at least one.
"""
FILLER = {name: "filler", type: {n: "i64", a: []}, default: {k: :num, s: "0"}}

@doc """
ASKED: what a program may ask of its machine and is answered where it stands.
"""
ASKED = [
  ["yuketsu.given", {word: "kiban/given?", t: :bool}],
  ["yuketsu.said", {word: "kiban/given", t: :str}]
]

@doc """
OPENED: what a program may ask of a file or of its bytes, in the order it is written: the word, what it takes and what it answers.
"""
OPENED = [
  [
    "yuketsu.text_reach",
    {word: "kiban/text_reach", takes: [{list: :byte}], t: :whole}
  ],
  ["yuketsu.text_of", {word: "kiban/text_of", takes: [{list: :byte}], t: :str}],
  ["yuketsu.opened", {word: "kiban/opened", takes: %i[str int], t: :int}],
  ["yuketsu.opened_size", {word: "kiban/opened_size", takes: [:int], t: :int}],
  [
    "yuketsu.opened_bytes",
    {word: "kiban/opened_bytes", takes: %i[int int int], t: {list: :byte}}
  ],
  ["yuketsu.opened_fault", {word: "kiban/opened_fault", takes: [], t: :int}],
  [
    "yuketsu.put_opened",
    {word: "kiban/put_opened", takes: [:int, {list: :byte}], t: :int}
  ],
  ["yuketsu.closed", {word: "kiban/closed", takes: [:int], t: :int}],
  [
    "yuketsu.with_u16",
    {
      word: "tsugiki/taba/stored",
      kind: "u16",
      takes: [{list: :byte}, :whole, :u16],
      t: {list: :byte}
    }
  ],
  [
    "yuketsu.with_u32",
    {
      word: "tsugiki/taba/stored",
      kind: "u32",
      takes: [{list: :byte}, :whole, :u32],
      t: {list: :byte}
    }
  ],
  [
    "yuketsu.with_u64",
    {
      word: "tsugiki/taba/stored",
      kind: "u64",
      takes: [{list: :byte}, :whole, :bits],
      t: {list: :byte}
    }
  ]
]

@doc """
LOADS: the numbers Blood reads straight out of bytes: how many bytes each is, and its kind.
"""
LOADS = [["load_u32_le", [4, :u32]], ["load_u64_le", [8, :bits]]]

@doc """
TOLD: Blood's words on the bits of one number: the word here, and what stands after the number.
"""
TOLD = [
  ["leading_zeros", (w) -> ["tsugiki/haba/leading", [w, 0]]],
  ["popcount", (_w) -> ["tsugiki/haba/bit_count", [0, 0]]],
  ["trailing_zeros", (w) -> ["tsugiki/haba/trailing", [w, 0]]]
]

@doc """
RESAID: library functions written for Blood's own memory (a buffer grown, then filled where it is), and the ones in SAID that say the same with what every list has.
"""
RESAID = [
  %w[yuketsu.put_back yuketsu.put_back],
  %w[yuketsu.spare_copy_within yuketsu.spare_copy_within],
  %w[yuketsu.spare_fill yuketsu.spare_fill],
  %w[std.bytes.SpareWriter.byte_at yuketsu.writer_byte_at],
  %w[std.bytes.SpareWriter.capacity yuketsu.writer_capacity],
  %w[std.bytes.SpareWriter.copy_within yuketsu.writer_copy_within],
  %w[std.bytes.SpareWriter.fill yuketsu.writer_fill],
  %w[std.bytes.SpareWriter.history yuketsu.writer_history],
  %w[std.bytes.SpareWriter.last_byte yuketsu.writer_last_byte],
  %w[std.bytes.SpareWriter.push yuketsu.writer_push],
  %w[std.bytes.SpareWriter.push_bytes yuketsu.writer_push_bytes],
  %w[std.bytes.SpareWriter.push_xor yuketsu.writer_push_xor],
  %w[std.bytes.SpareWriter.remaining yuketsu.writer_remaining],
  %w[std.bytes.SpareWriter.total_len yuketsu.writer_total_len],
  %w[std.bytes.SpareWriter.written yuketsu.writer_written],
  %w[std.bytes.SpareWriter.written_len yuketsu.writer_written_len],
  %w[std.raw_str_view yuketsu.text_of],
  %w[std.bytes.to_str yuketsu.to_str],
  %w[std.bytes.validate_utf8 yuketsu.validated],
  %w[std.bytes.store_u16_le yuketsu.store_u16_le],
  %w[std.bytes.store_u32_le yuketsu.store_u32_le],
  %w[std.bytes.store_u64_le yuketsu.store_u64_le],
  %w[std.bytes.store_u16_le_slice yuketsu.store_u16_le],
  %w[std.bytes.store_u32_le_slice yuketsu.store_u32_le],
  %w[std.bytes.store_u64_le_slice yuketsu.store_u64_le],
  %w[std.Vec.cap yuketsu.cap],
  %w[std.buf.new yuketsu.buf_new],
  %w[std.buf.filled yuketsu.buf_filled],
  %w[std.buf.len yuketsu.buf_len],
  %w[std.buf.get yuketsu.buf_get],
  %w[std.buf.set yuketsu.buf_set],
  %w[std.buf.swap yuketsu.buf_swap],
  %w[std.buf.push yuketsu.buf_push],
  %w[std.buf.pop yuketsu.buf_pop],
  %w[std.buf.truncate yuketsu.buf_truncate],
  %w[std.buf.copy_from_slice yuketsu.buf_copy],
  %w[std.buf.copy_from_str yuketsu.buf_copy_text],
  %w[std.buf.copy_within yuketsu.buf_move],
  %w[std.buf.slice_u8 yuketsu.buf_part],
  %w[std.buf.slice yuketsu.buf_part],
  %w[std.grow_u8 yuketsu.grow_u8],
  %w[std.grow yuketsu.grow],
  %w[std.truncate_len_raw yuketsu.buf_truncate],
  %w[std.text_into_str yuketsu.text_into],
  %w[std.u16.swap_bytes yuketsu.swapped16],
  %w[std.u32.swap_bytes yuketsu.swapped32],
  %w[std.u64.swap_bytes yuketsu.swapped64],
  %w[std.u64.to_f64 yuketsu.to_float],
  %w[std.u8.black_box yuketsu.same],
  %w[std.u16.black_box yuketsu.same],
  %w[std.u32.black_box yuketsu.same],
  %w[std.u64.black_box yuketsu.same],
  %w[std.i8.black_box yuketsu.same],
  %w[std.i16.black_box yuketsu.same],
  %w[std.i32.black_box yuketsu.same],
  %w[std.i64.black_box yuketsu.same],
  %w[std.f64.black_box yuketsu.same],
  %w[std.Vec.reserve yuketsu.reserve],
  %w[std.Vec.resize_u8 yuketsu.resize_u8],
  %w[std.Vec.push_u16_le yuketsu.push_u16_le],
  %w[std.Vec.push_u24_le yuketsu.push_u24_le],
  %w[std.Vec.push_u32_le yuketsu.push_u32_le],
  %w[std.Vec.push_u64_le yuketsu.push_u64_le],
  %w[std.Vec.push_hex yuketsu.push_hex],
  %w[std.os.args yuketsu.args],
  %w[std.sys.Env.arg yuketsu.argument],
  %w[std.sys.Fs.read yuketsu.file_read],
  %w[std.sys.Fs.read_into yuketsu.file_read_into],
  %w[std.sys.Fs.write yuketsu.file_write],
  %w[std.sys.Fs.open yuketsu.file_open],
  %w[std.sys.Fs.size yuketsu.file_size],
  %w[std.sys.Fs.read_at yuketsu.file_read_at],
  %w[std.sys.Fs.write_all yuketsu.file_write_all],
  %w[std.sys.Fs.close yuketsu.file_close],
  %w[std.sys.Fs.close_quiet yuketsu.file_close_quiet]
]

SAID = unlines(
  [
    "namespace yuketsu",
    "pub fn writer_written_len(w: std.bytes.SpareWriter) -> u64 { w.pos - w.start }",
    "pub fn writer_total_len(w: std.bytes.SpareWriter) -> u64 { w.pos }",
    "pub fn writer_remaining(w: std.bytes.SpareWriter) -> u64 { w.cap - w.pos }",
    "pub fn writer_capacity(w: std.bytes.SpareWriter) -> u64 { w.cap - w.start }",
    "pub fn writer_push(mut w: std.bytes.SpareWriter, b: u8) {",
    "  assert w.pos < w.cap",
    "  w.data.push(b)",
    "  w.pos += 1u64",
    "}",
    "pub fn writer_push_bytes(mut w: std.bytes.SpareWriter, b: [u8]) {",
    "  assert b.len() <= w.cap - w.pos",
    "  yuketsu.list_push_bytes(mut w.data, b)",
    "  w.pos += b.len()",
    "}",
    "pub fn writer_fill(mut w: std.bytes.SpareWriter, b: u8, n: u64) {",
    "  assert n <= w.cap - w.pos",
    "  yuketsu.spare_fill(mut w.data, b.to_u64(), n)",
    "  w.pos += n",
    "}",
    "pub fn writer_push_xor(mut w: std.bytes.SpareWriter, a: [u8], b: [u8]) {",
    "  assert a.len() == b.len() && a.len() <= w.cap - w.pos",
    "  for i in 0u64..a.len() { w.data.push(a[i] ^ b[i]) }",
    "  w.pos += a.len()",
    "}",
    "pub fn writer_copy_within(mut w: std.bytes.SpareWriter, dist: u64, n: u64) {",
    "  assert n <= w.cap - w.pos",
    "  assert n == 0u64 || dist > 0u64 && dist <= w.pos",
    "  if n > 0u64 { yuketsu.spare_copy_within(mut w.data, dist, n) }",
    "  w.pos += n",
    "}",
    "pub fn writer_byte_at(w: std.bytes.SpareWriter, i: u64) -> u8 { w.data[i] }",
    "pub fn writer_last_byte(w: std.bytes.SpareWriter) -> u8 { w.data[w.pos - 1u64] }",
    "pub fn writer_written(w: std.bytes.SpareWriter) -> [u8] { w.data[w.start..w.pos] }",
    "pub fn writer_history(w: std.bytes.SpareWriter) -> [u8] { w.data[0u64..w.pos] }",
    "pub fn list_push_bytes(mut v: Vec<u8>, b: [u8]) { v.push_bytes(b) }",
    "pub fn spare_fill(mut v: Vec<u8>, b: u64, n: u64) {",
    "  let x: u8 = b.to_u8()",
    "  for _i in 0u64..n { v.push(x) }",
    "}",
    "pub fn spare_copy_within(mut v: Vec<u8>, dist: u64, n: u64) {",
    "  let from: u64 = v.len() - dist",
    "  for i in 0u64..n { v.push(v[from + i]) }",
    "}",
    "pub fn validated(b: [u8]) fails { std.Malformed } {",
    "  let at: u64 = yuketsu.text_reach(b)",
    "  if at < b.len() { let _ = std.bytes.utf8_step(b, at)? }",
    "}",
    "pub fn to_str(b: [u8]) -> str fails { std.Malformed } {",
    "  yuketsu.validated(b)?",
    "  yuketsu.text_of(b)",
    "}",
    "pub fn store_u16_le(mut b: [u8], at: u64, v: u16) {",
    "  b = yuketsu.with_u16(b, at, v)",
    "}",
    "pub fn store_u32_le(mut b: [u8], at: u64, v: u32) {",
    "  b = yuketsu.with_u32(b, at, v)",
    "}",
    "pub fn store_u64_le(mut b: [u8], at: u64, v: u64) {",
    "  b = yuketsu.with_u64(b, at, v)",
    "}",
    "pub fn cap<T>(v: Vec<T>) -> u64 { v.len() }",
    "pub fn reserve<T>(mut v: Vec<T>, spare: u64) {}",
    "pub fn resize_u8(mut v: Vec<u8>, size: u64, fill: u8) {",
    "  v.truncate(size)",
    "  while v.len() < size { v.push(fill) }",
    "}",
    "pub fn push_u16_le(mut v: Vec<u8>, x: u16) {",
    "  v.push((x & 255u16).to_u8())",
    "  v.push(((x >> 8u16) & 255u16).to_u8())",
    "}",
    "pub fn push_u24_le(mut v: Vec<u8>, x: u32) {",
    "  v.push((x & 255u32).to_u8())",
    "  v.push(((x >> 8u32) & 255u32).to_u8())",
    "  v.push(((x >> 16u32) & 255u32).to_u8())",
    "}",
    "pub fn push_u32_le(mut v: Vec<u8>, x: u32) {",
    "  yuketsu.push_u24_le(mut v, x & 16777215u32)",
    "  v.push(((x >> 24u32) & 255u32).to_u8())",
    "}",
    "pub fn push_u64_le(mut v: Vec<u8>, x: u64) {",
    "  yuketsu.push_u32_le(mut v, (x & 4294967295u64).to_u32())",
    "  yuketsu.push_u32_le(mut v, (x >> 32u64).to_u32())",
    "}",
    "pub fn buf_new<T>() -> Vec<T> { Vec.new() }",
    "pub fn buf_filled<T>(n: u64, move x: T) -> Vec<T> { [x; n] }",
    "pub fn buf_len<T>(b: Vec<T>) -> u64 { b.len() }",
    "pub fn buf_get<T>(b: Vec<T>, i: u64) -> T { b[i] }",
    "pub fn buf_set<T>(mut b: Vec<T>, i: u64, move x: T) { b[i] = x }",
    "pub fn buf_swap<T>(mut b: Vec<T>, i: u64, j: u64) {",
    "  let x: T = b[i]",
    "  b[i] = b[j]",
    "  b[j] = x",
    "}",
    "pub fn buf_push<T>(mut b: Vec<T>, move x: T) { b.push(x) }",
    "pub fn buf_pop<T>(mut b: Vec<T>) -> T {",
    "  let x: T = b[b.len() - 1u64]",
    "  b.truncate(b.len() - 1u64)",
    "  x",
    "}",
    "pub fn buf_truncate<T>(mut b: Vec<T>, size: u64) { b.truncate(size) }",
    "pub fn buf_copy<T>(mut b: Vec<T>, at: u64, xs: [T], from: u64, count: u64) {",
    "  for i in 0u64..count { b[at + i] = xs[from + i] }",
    "}",
    "pub fn buf_copy_text(mut b: Vec<u8>, at: u64, s: str, from: u64, count: u64) {",
    "  for i in 0u64..count { b[at + i] = s.byte(from + i) }",
    "}",
    "pub fn buf_move<T>(mut b: Vec<T>, at: u64, from: u64, count: u64) {",
    "  if at <= from {",
    "    for i in 0u64..count { b[at + i] = b[from + i] }",
    "  } else {",
    "    for i in 0u64..count { b[at + count - 1u64 - i] = b[from + count - 1u64 - i] }",
    "  }",
    "}",
    "pub fn buf_part<T>(b: Vec<T>, from: u64, to: u64) -> [T] { b[from..to] }",
    "pub fn grow_u8(mut b: Vec<u8>, used: u64, size: u64) {",
    "  while b.len() < size { b.push(0u8) }",
    "}",
    "pub fn grow<T>(mut b: Vec<T>, used: u64, size: u64) {}",
    "pub fn text_into(b: Vec<u8>, size: u64) -> str { yuketsu.text_of(b[0u64..size]) }",
    "pub fn swapped16(x: u16) -> u16 { (x >> 8u16) | ((x & 255u16) << 8u16) }",
    "pub fn swapped32(x: u32) -> u32 {",
    "  (x >> 24u32) | ((x >> 8u32) & 65280u32) | ((x & 65280u32) << 8u32) | ((x & 255u32) << 24u32)",
    "}",
    "pub fn swapped64(x: u64) -> u64 {",
    "  let low: u32 = yuketsu.swapped32((x & 4294967295u64).to_u32())",
    "  let high: u32 = yuketsu.swapped32((x >> 32u64).to_u32())",
    "  (low.to_u64() << 32u64) | high.to_u64()",
    "}",
    "pub fn to_float(x: u64) -> f64 {",
    "  if x < 9223372036854775808u64 { x.to_i64().to_f64() } else { ((x >> 1u64) | (x & 1u64)).to_i64().to_f64() * 2.0f64 }",
    "}",
    "pub fn same<T>(x: T) -> T { x }",
    "pub fn put_back<T>(mut all: Vec<T>, at: u64, part: [T]) {",
    "  let i: u64 = 0u64",
    "  while i < part.len() {",
    "    all[at + i] = part[i]",
    "    i = i + 1u64",
    "  }",
    "}",
    "pub fn push_hex(mut v: Vec<u8>, x: u64, width: u64, case: std.enc.Case) {",
    "  let need: u64 = if x == 0u64 { 1u64 } else { (67u64 - x.leading_zeros()) / 4u64 }",
    "  let n: u64 = if width > need { width } else { need }",
    "  for i in 0u64..n {",
    "    let shift: u64 = (n - 1u64 - i) * 4u64",
    "    let digit: u8 = if shift >= 64u64 { 48u8 } else { std.enc.hex_digit_in(x >> shift, case) }",
    "    v.push(digit)",
    "  }",
    "}",
    "pub fn args() -> Vec<str> {",
    "  let out: Vec<str> = Vec.new()",
    "  let i: u64 = 0u64",
    "  while yuketsu.given(i) {",
    "    out.push(yuketsu.said(i))",
    "    i = i + 1u64",
    "  }",
    "  out",
    "}",
    "pub fn argument(i: u64) -> std.Option<str> {",
    "  if yuketsu.given(i) { .Some(yuketsu.said(i)) } else { .None }",
    "}",
    "fn sound(code: i64, path: str) -> i64 fails { std.sys.IoError } {",
    "  if code < 0i64 { fail std.sys.io_of((0i64 - code).to_i32(), path) }",
    "  code",
    "}",
    "fn all_of(f: i64, path: str) -> Vec<u8> fails { std.sys.IoError } {",
    "  let size: i64 = yuketsu.sound(yuketsu.opened_size(f), path)?",
    "  let out: Vec<u8> = yuketsu.opened_bytes(f, 0i64 - 1i64, size)",
    "  let code: i64 = yuketsu.opened_fault()",
    "  let more: u64 = 1u64",
    "  while more > 0u64 && code == 0i64 {",
    "    let next: Vec<u8> = yuketsu.opened_bytes(f, 0i64 - 1i64, 65536i64)",
    "    code = yuketsu.opened_fault()",
    "    more = next.len()",
    "    if more > 0u64 { out.push_bytes(next) }",
    "  }",
    "  yuketsu.closed(f)",
    "  yuketsu.sound(code, path)?",
    "  out",
    "}",
    "pub fn file_read(path: str) -> Vec<u8> fails { std.sys.IoError } {",
    "  let f: i64 = yuketsu.sound(yuketsu.opened(path, 0i64), path)?",
    "  yuketsu.all_of(f, path)?",
    "}",
    "pub fn file_read_into(path: str, mut into: std.bytes.Bytes) fails { std.sys.IoError } {",
    "  let found: Vec<u8> = yuketsu.file_read(path)?",
    "  into.push_bytes(found)",
    "}",
    "pub fn file_write(path: str, bytes: Vec<u8>) fails { std.sys.IoError } {",
    "  let f: i64 = yuketsu.sound(yuketsu.opened(path, 1i64), path)?",
    "  let code: i64 = yuketsu.put_opened(f, bytes)",
    "  yuketsu.closed(f)",
    "  yuketsu.sound(code, path)?",
    "}",
    "pub fn file_open(path: str, how: std.sys.OpenHow) -> std.os.Fd fails { std.sys.IoError } {",
    "  let way: i64 = match how { .Read => 0i64, .Truncate => 1i64, .Append => 2i64, _ => 9i64 }",
    "  let f: i64 = yuketsu.sound(yuketsu.opened(path, way), path)?",
    "  std.os.Fd { raw: f.to_i32() }",
    "}",
    "pub fn file_size(fd: std.os.Fd) -> u64 fails { std.sys.IoError } {",
    "  yuketsu.sound(yuketsu.opened_size(fd.raw.to_i64()), \"\")?.to_u64()",
    "}",
    "pub fn file_read_at(fd: std.os.Fd, at: u64, len: u64, mut into: std.bytes.Bytes) -> u64 fails { std.sys.IoError } {",
    "  let found: Vec<u8> = yuketsu.opened_bytes(fd.raw.to_i64(), at.to_i64(), len.to_i64())",
    "  yuketsu.sound(yuketsu.opened_fault(), \"\")?",
    "  into.push_bytes(found)",
    "  found.len()",
    "}",
    "pub fn file_write_all(fd: std.os.Fd, bytes: [u8]) fails { std.sys.IoError } {",
    "  yuketsu.sound(yuketsu.put_opened(fd.raw.to_i64(), bytes), \"\")?",
    "}",
    "pub fn file_close_quiet(fd: std.os.Fd) { yuketsu.closed(fd.raw.to_i64()) }",
    "pub fn file_close(fd: std.os.Fd) fails { std.sys.IoError } {",
    "  yuketsu.sound(yuketsu.closed(fd.raw.to_i64()), \"\")?",
    "}"
  ]
)

@doc """
resaid: the function that stands for a library one here, brought in the first time a program asks for it; any other is itself.
"""
def resaid(full, c)
  other = pair_value(full, RESAID)
  if other.nil?
    full
  else
    if get(yuketsu::utsusu::tables(c.o, :fns), other).nil?
      yuketsu::utsusu::add_items(c.o, items(SAID))
    end
    other
  end
end

def unsteeled(why)
  raise(:unsteeled, why)
end

@doc """
fun_name: a Blood function's name as blue holds it. blue runs a `main` of its own accord, so Blood's is another word, run once for its status.

    fun_name("main") #=> "%root/main_status"
"""
def fun_name(name)
  if name == "main"
    "%root/main_status"
  else
    "%root/#{name}"
  end
end

def sym(name)
  {sym: name}
end

def call(word, args)
  cons(sym(word), args)
end

@doc """
snake: a Blood type's name as blue writes a name.

    snake("TreeNode") #=> "tree_node"
    snake("Option<u8>") #=> "option_u8"
"""
def snake(name)
  plain_name = replace(
    replace(
      replace(replace(replace(name, "()", "nothing"), ", ", "_"), "<", "_"),
      ">",
      ""
    ),
    ".",
    "_"
  )
  join(
    map(
      fn(i)
        ch = substring(plain_name, i, i + 1)
        low = downcase(ch)
        if low != ch and i > 0 and substring(plain_name, i - 1, i) != "_"
          "_#{low}"
        else
          low
        end
      end,
      range(length(plain_name))
    ),
    ""
  )
end

@doc """
metal: a Blood type as this level holds it: :whole (never below nothing), :bits (a u64 of any size), :int, a narrower number (ENDS), :float, :bool, :str, :bytes, :unit, {list: t}, {lanes: KIND, n: how many}, {pick: KEY, name: n} or {rec: KEY, name: n}.

    metal({n: "Vec", a: [{n: "u64", a: []}]}, started([], (_k) -> [], [])) #=> {list: :whole}
"""
def metal(written_type, c)
  t = if pair_value(written_type.n, KINDS) != nil
    written_type
  else
    yuketsu::utsusu::settle(c.o, c.ns, written_type, c.vars)
  end
  if t.nil?
    unsteeled("the type #{type_key(written_type)}")
  elsif pair_value(t.n, KINDS) != nil
    pair_value(t.n, KINDS)
  elsif t.n == "bool"
    :bool
  elsif t.n == "str"
    :str
  elsif t.n == "()" and empty?(t[:a] or [])
    :unit
  elsif t[:bytes] == true
    :bytes
  elsif t.n == "simd"
    {lanes: first(t.a).n, n: to_int(t.a[1].n)}
  elsif t.n == "Vec"
    {list: widened(metal(first(t.a), c), "[]", c)}
  else
    shape = shape_of(t, c)
    if shape[:picks] != nil
      {pick: shape.key, name: shape.name}
    else
      {rec: shape.key, name: shape.name}
    end
  end
end

@doc """
widened: the kind of a place, :bits where a number of any size was found to land there.

    widened(:whole, "f/n", {keys: ["f/n"]}) #=> :bits
"""
def widened(kind, at, c)
  if (kind.nil? or kind == :whole) and member?(at, c.keys)
    :bits
  elsif map?(kind) and kind[:list] != nil
    {list: widened(kind.list, "[]", c)}
  else
    kind
  end
end

def metal_at(t, at, c)
  kind = if t != nil
    metal(t, c)
  end
  widened(kind, at, c)
end

def part_kind(key, part, c)
  metal_at(part.type, ".#{key}.#{part.name}", c)
end

@doc """
shape_of: how a struct or an enum is held, worked out the first time a program names it with these types. Its record is written down after those it holds.
"""
def shape_of(t, c)
  key = type_key(t)
  held = pair_value(key, cell_get(c.shapes))
  d = get(yuketsu::utsusu::tables(c.o, :types), t.n)
  if held != nil
    held
  elsif t.n == "()"
    kept_shape(
      key,
      short_key({**t, n: "tuple"}),
      {
        k: :struct,
        fields: map((i) -> {name: "p#{i}", type: t.a[i]}, range(length(t.a)))
      },
      t,
      c
    )
  elsif d.nil? or not member?(d.k, %i[enum struct])
    unsteeled("the type #{key}")
  else
    names = map(
      fn(p)
        if string?(p)
          p
        else
          p.name
        end
      end,
      d[:params] or []
    )
    inside = {
      **c,
      ns: d.ns,
      vars: reduce(
        (m, i) -> assoc(m, names[i], t.a[i]),
        {},
        range(length(names))
      )
    }
    kept_shape(key, short_key(t), told_parts(d, inside), t, c)
  end
end

def kept_shape(key, short, item, t, c)
  shape = {
    **shaped(item, key),
    key:,
    type: t,
    name: free_name(
      snake(short),
      snake(key),
      append(map((g) -> {name: g}, c[:globals] or []), names_taken(c))
    )
  }
  cell_put(c.shapes, cons([key, shape], cell_get(c.shapes)))
  if shape[:picks].nil?
    form = record_form(shape, c)
    cell_put(c.records, append(cell_get(c.records), [form]))
  end
  shape
end

@doc """
fail_shape: how the answer of a function that can fail is held: what it answers, or one of its failures whole.
"""
def fail_shape(f, c)
  me = seen_from(f, c)
  told = (t) -> yuketsu::utsusu::settle(c.o, me.ns, t, me.vars)
  ret = if f.ret != nil
    told(f.ret)
  end
  key = "fails<#{join(map(type_key, cons(ret or {n: "()", a: []}, failures_of(f, c))), "|")}>"
  held = pair_value(key, cell_get(c.shapes))
  if held != nil
    held
  else
    whole = (t) -> [{name: "it", type: t}]
    item = {
      k: :enum,
      variants: cons(
        {
          name: "ok",
          fields: if ret.nil? or ret.n == "()" and empty?(ret[:a] or [])
            []
          else
            whole(ret)
          end
        },
        map(
          fn(t)
            {
              name: type_key(t),
              fields: if empty_kind?(metal(t, c), c)
                []
              else
                whole(t)
              end
            }
          end,
          failures_of(f, c)
        )
      )
    }
    kept_shape(
      key,
      join(
        map(
          (t) -> snake(short_key(t)),
          cons(ret or {n: "done", a: []}, failures_of(f, c))
        ),
        "_or_"
      ),
      item,
      {n: key, a: []},
      c
    )
  end
end

def empty_kind?(kind, c)
  map?(kind) and
    kind[:rec] != nil and
    empty?(pair_value(kind.rec, cell_get(c.shapes))[:fields] or [])
end

@doc """
failures_of: the types a function says it can fail with.
"""
def failures_of(f, c)
  me = seen_from(f, c)
  map(
    (t) -> yuketsu::utsusu::settle(c.o, me.ns, t, me.vars),
    flat_map(
      filter((k) -> k.kind == "fails", f[:checks] or []),
      (k) -> k[:types] or []
    )
  )
end

@doc """
may_fail?: whether a failure was found to leave this function. One that only says so, and never does, answers as any other.
"""
def may_fail?(f, c)
  member?("#{f.key}!", c.keys)
end

def fail_way(f, name, c)
  shape = fail_shape(f, c)
  ways = ways_of(shape)
  at = find(range(length(ways)), (i) -> ways[i].name == name)
  if at.nil?
    unsteeled("a failure #{name} that #{f.name} does not name")
  end
  {key: shape.key, shape:, at:, kind: kind_named(shape), parts: ways[at].parts}
end

def told_parts(d, c)
  tell = fn(fields)
    map(
      fn(f)
        t = yuketsu::utsusu::settle(c.o, c.ns, f.type, c.vars)
        if t.nil?
          unsteeled("the type #{type_key(f.type)}")
        end
        {
          name: f.name,
          type: t,
          default: if f[:default] != nil
            {k: :within, ns: c.ns, vars: c.vars, e: f.default}
          end
        }
      end,
      fields
    )
  end
  if d.k == :struct
    {k: :struct, fields: tell(d.fields)}
  else
    {
      k: :enum,
      variants: map(
        (v) -> {name: v.name, fields: tell(v[:fields] or [])},
        d.variants
      )
    }
  end
end

@doc """
free_name: the short name, or the long one where another already has it.

    free_name("pair", "lib_pair", [{name: "pair"}]) #=> "lib_pair"
"""
def free_name(short, long, taken)
  held = map((x) -> x.name, taken)
  if member?(short, held)
    unspelled(long, 0, held)
  else
    short
  end
end

@doc """
names_taken: what the types and the functions of the program are named so far. Blue keeps both in one place, and Blood does not.
"""
def names_taken(c)
  append(map(second, cell_get(c.shapes)), map(second, cell_get(c.asked)))
end

@doc """
short_key: a type as one text with the last word of each name.

    short_key({n: "std.Option", a: [{n: "u8", a: []}]}) #=> "Option<u8>"
"""
def short_key(t)
  type_key(
    {
      n: last(split(t.n, ".")),
      a: map((x) -> {n: short_key(x), a: []}, t[:a] or [])
    }
  )
end

@doc """
type_key: a Blood type as one text, what it is made of included.

    type_key({n: "Option", a: [{n: "u8", a: []}]}) #=> "Option<u8>"
"""
def type_key(t)
  if empty?(t[:a] or [])
    t.n
  else
    "#{t.n}<#{join(map(type_key, t.a), ", ")}>"
  end
end

@doc """
WRITTEN: how blue spells each whole number a list may be told to hold.
"""
WRITTEN = [
  [:byte, "u8"],
  [:i16, "i16"],
  [:i32, "i32"],
  [:i8, "i8"],
  [:u16, "u16"],
  [:u32, "u32"]
]

@doc """
blue_type: that type as blue's own.

    blue_type({list: :float}) #=> [{sym: "List"}, {sym: "Float"}]
    blue_type({list: :u32}) #=> [{sym: "List"}, {sym: "u32"}]
"""
def blue_type(t)
  if t == :unit or member?(t, INTS) or map?(t) and t[:pick] != nil
    sym("Int")
  elsif t == :float
    sym("Float")
  elsif t == :bool
    sym("Bool")
  elsif t == :str
    sym("Str")
  elsif t == :bytes
    [sym("List"), sym("u8")]
  elsif t[:list] != nil and pair_value(t.list, WRITTEN) != nil
    [sym("List"), sym(pair_value(t.list, WRITTEN))]
  elsif t[:list] != nil
    [sym("List"), blue_type(t.list)]
  elsif lanes?(t)
    sym("#{t.lanes}x#{t.n}")
  else
    sym("%root/#{t.name}")
  end
end

@doc """
path_name: a dotted path as one name, or nil when it is none.

    path_name({k: :field, n: "sys", o: {k: :id, n: "std"}}) #=> "std.sys"
"""
def path_name(e)
  if e.k == :id
    e.n
  elsif e.k == :field
    head = path_name(e.o)
    if head != nil
      "#{head}.#{e.n}"
    end
  end
end

def local(env, n)
  held = pair_value(n, env)
  if held != nil and held[:name] == LOST
    unsteeled(LOST)
  end
  held
end

@doc """
OURS: the words of blue's own a cast program is written in. A Blood name that is one of them is given another.
"""
OURS = %w[
  add_u64
  and
  append
  assert
  assert_panics
  begin
  below
  bit_and
  bit_or
  bit_xor
  bits_to_float
  blue
  byte
  case
  concat
  converted
  count
  def
  defmacro
  div_in
  div_u64
  do
  else
  elsif
  end
  ensure
  equal?
  false
  fit
  fits
  floor
  fn
  if
  inf
  infinity
  leave
  length
  let
  list
  map
  mod
  mul_u64
  nan
  next
  nil
  not
  nth
  or
  put_bytes
  put_int
  put_line
  put_text
  quote
  range
  rem_in
  rem_u64
  rescue
  return
  room
  shift_left
  shift_right
  shift_right_logical
  shl
  show_u64
  shr
  sqrt
  sub_u64
  sure
  test
  text_bytes
  to_float
  true
  turned
  unless
  unquote
  unquote_splice
  update_at
  use
  whole
  whole_of
  wrap_add
  wrap_mul
  wrap_sub
]

@doc """
own_name: a Blood name, or one of the cast's own, as the blue source spells it.

    map(own_name, ["start", "end", "_i", "its value", "inf"]) #=> ["start", "n_end", "n_i", "its_value", "n_inf"]
"""
def own_name(n)
  if starts_with?(n, "_")
    "n#{n}"
  elsif member?(n, OURS)
    "n_#{n}"
  else
    join(split(n, " "), "_")
  end
end

@doc """
fresh_name: a name no other in this function and no definition is spelled as.

    fresh_name({used: cell(["its_value", "its_value_v1"]), globals: []}, "its value") #=> "its_value_v2"
"""
def fresh_name(c, n)
  name = unspelled(own_name(n), 0, append(cell_get(c.used), c.globals))
  cell_put(c.used, cons(name, cell_get(c.used)))
  name
end

def unspelled(own, at, taken)
  name = if at == 0
    own
  else
    "#{own}_v#{at}"
  end
  if member?(name, taken)
    unspelled(own, at + 1, taken)
  else
    name
  end
end

def plain(n, t)
  {pre: [], n:, t:}
end

LISTS = %w[Vec buf]

@doc """
met: a value where its place is of type t. A u64 of any size that lands in one held as never past the largest Int is told by the place's name, so the place is made one that holds it (widened) and the program is cast again.
"""
def met(v, t, at, c)
  if v.t == :bits and t == :whole
    if at.nil?
      unsteeled("a u64 past the largest Int here")
    end
    cell_put(c.found, cons(at, cell_get(c.found)))
  elsif map?(v.t) and map?(t) and v.t[:list] == :bits and t[:list] == :whole
    cell_put(c.found, cons("[]", cell_get(c.found)))
  end
  if v.t == :str and t == {list: :byte}
    {**v, n: call("text_bytes", [v.n]), t:}
  else
    v
  end
end

def as_whole(v)
  if v.t == :bits
    {**v, n: call("kiban/whole", [v.n]), t: :whole}
  else
    v
  end
end

def suffix_of(s)
  find(
    KINDS,
    fn(p)
      ends_with?(s, first(p)) and
        not (starts_with?(s, "0x") and first(p) == "f64")
    end
  )
end

@doc """
LEAST: the least Int, which blue has no number for.
"""
LEAST = call("-", [-9_223_372_036_854_775_807, 1])

def number(s, want)
  bare = downcase(join(split(s, "_"), ""))
  hex = starts_with?(bare, "0x")
  suffix = suffix_of(bare)
  digits = if suffix.nil?
    bare
  else
    substring(bare, 0, length(bare) - length(first(suffix)))
  end
  kind = if suffix != nil
    second(suffix)
  elsif not hex and (contains?(bare, ".") or contains?(bare, "e"))
    :float
  elsif want == :float or member?(want, INTS)
    want
  else
    :whole
  end
  if kind == :float
    plain({flt: to_float(digits)}, :float)
  else
    n = number_bits(digits)
    plain(
      if n < -9_223_372_036_854_775_807
        LEAST
      else
        n
      end,
      if n < 0 and kind == :whole
        :bits
      else
        kind
      end
    )
  end
end

@doc """
within: a number as its kind holds it, refused outside its ends; where it is known to lie from least upward, only what it can miss is asked.

    within({sym: "n"}, :u32, nil) #=> [{sym: "kiban/fits"}, {sym: "n"}, 0, 4_294_967_295]
    within({sym: "n"}, :int, nil) #=> {sym: "n"}
"""
def within(n, kind, from)
  ends = pair_value(kind, ENDS)
  if kind == :byte
    call("kiban/byte", [n])
  elsif ends != nil
    call("kiban/fits", cons(n, ends))
  elsif kind == :whole and from != :whole
    call("kiban/whole", [n])
  else
    n
  end
end

@doc """
kind_of: the type an expression answers, asked before it is lowered; nil where only its place can say.
"""
def kind_of(e, env, c)
  if e.k == :num
    if contains?(e.s, ".") or suffix_of(e.s) != nil
      number(e.s, nil).t
    end
  elsif e.k == :paren
    kind_of(e.e, env, c)
  elsif e.k == :un
    kind_of(e.e, env, c)
  elsif e.k == :bin
    if pair_value(e.op, COMPARED) != nil or pair_value(e.op, JOINED) != nil
      :bool
    else
      kind_of(e.l, env, c) or kind_of(e.r, env, c)
    end
  elsif chooses?(e) or e.k == :variant or e.k == :call and e.f.k == :variant
    nil
  else
    low(e, env, nil, c).t
  end
end

def both(a, b)
  append(a, b)
end

@doc """
in_turn: values worked out one after another. One that a later one's steps may change, or come before, is kept as it was in a name of its own.

    in_turn([{pre: [], n: 1, t: :int}, {pre: [[{sym: "act"}, 2]], n: 3, t: :int}], {used: cell([])}) #=> [{pre: [], n: 1, t: :int}, {pre: [[{sym: "act"}, 2]], n: 3, t: :int}]
"""
def in_turn(vs, c)
  map(
    fn(i)
      v = vs[i]
      later = flat_map(drop(i + 1, vs), (x) -> x.pre)
      if empty?(later) or settled?(v, later)
        v
      else
        own = fresh_name(c, "held")
        {
          pre: append(v.pre, [[sym("let"), sym(own), blue_type(v.t), v.n]]),
          n: sym(own),
          t: v.t
        }
      end
    end,
    range(length(vs))
  )
end

@doc """
settled?: whether a value is the same before these steps and after them: one written out, one with no answer, a name they never change, or any where they change nothing outside themselves.
"""
def settled?(v, steps)
  changes = changed_by(steps)
  if not list?(v.n)
    not map?(v.n) or v.n[:sym].nil? or not member?(v.n.sym, changes)
  else
    v.t == :unit or v.t.nil? or empty?(changes)
  end
end

@doc """
changed_by: the names these steps give a new value and do not make themselves, and `act` where one of them does something outside the program.

    changed_by([[{sym: "let"}, {sym: "a"}, {sym: "Int"}, 1], [{sym: "set"}, {sym: "a"}, 2], [{sym: "set"}, {sym: "b"}, 3]]) #=> ["b"]
"""
def changed_by(steps)
  made_here = named_after(steps, ["let"])
  filter((n) -> not member?(n, made_here), named_after(steps, %w[act put set]))
end

def named_after(x, heads)
  if not list?(x) or empty?(x)
    []
  else
    own = if length(x) > 1 and map?(first(x)) and member?(x[0][:sym], heads)
      if x[0].sym == "act"
        ["act"]
      elsif map?(x[1]) and x[1][:sym] != nil
        [x[1].sym]
      else
        ["act"]
      end
    else
      []
    end
    append(own, flat_map(x, (y) -> named_after(y, heads)))
  end
end

def arith(op, l, r, t)
  if t == :float
    if op == "%"
      unsteeled("`%` on floats")
    end
    call(op, [l, r])
  elsif member?(t, SIGNED) and member?(op, %w[/ %])
    if op == "%"
      call("tsugiki/haba/rem_in", [l, r])
    else
      ends = pair_value(t, ENDS) or [LEAST, 9_223_372_036_854_775_807]
      call("tsugiki/haba/div_in", [ends[0], ends[1], l, r])
    end
  elsif op == "/"
    call("floor", [call("/", [l, r])])
  elsif op == "%"
    call("mod", [l, r])
  else
    within(
      call(op, [l, r]),
      t,
      if op != "-"
        :whole
      end
    )
  end
end

def low_bin(e, env, want, c)
  joined = pair_value(e.op, JOINED)
  compared = pair_value(e.op, COMPARED)
  if joined != nil
    l = low(e.l, env, :bool, c)
    r = low(e.r, env, :bool, c)
    joined_up(e.op, l, r, c)
  else
    asked = if compared.nil?
      want
    end
    first_kind = kind_of(e.l, env, c)
    other = if first_kind.nil? or lanes?(first_kind)
      kind_of(e.r, env, c)
    end
    t = first_kind or other or asked
    sides = in_turn(
      [
        low(e.l, env, beside(first_kind, t), c),
        low(e.r, env, beside(other, t), c)
      ],
      c
    )
    l = sides[0]
    r = sides[1]
    pre = both(l.pre, r.pre)
    if lanes?(l.t) or lanes?(r.t) or compared.nil?
      {**worked(e.op, l, r, c), pre:}
    else
      {pre:, n: weighed(compared, l, r), t: :bool}
    end
  end
end

@doc """
joined_up: two questions as one, by `&&` or `||`. The steps of the second are taken only where the first leaves it to be asked.

    joined_up("&&", {pre: [], n: {sym: "a"}, t: :bool}, {pre: [], n: {sym: "b"}, t: :bool}, {used: cell([])}) #=> {pre: [], n: [{sym: "and"}, {sym: "a"}, {sym: "b"}], t: :bool}
"""
def joined_up(op, l, r, c)
  if empty?(r.pre)
    {pre: l.pre, n: call(pair_value(op, JOINED), [l.n, r.n]), t: :bool}
  else
    own = sym(fresh_name(c, "so"))
    asks = append(r.pre, [[sym("set"), own, r.n]])
    {
      pre: append(
        l.pre,
        [
          [sym("let"), own, blue_type(:bool), l.n],
          if op == "&&"
            choice(own, asks, [])
          else
            choice(own, [], asks)
          end
        ]
      ),
      n: own,
      t: :bool
    }
  end
end

@doc """
weighed: a comparison, by size where either side is a u64 of any size.

    weighed("<=", {n: {sym: "a"}, t: :bits}, {n: 1, t: :whole}) #=> [{sym: "not"}, [{sym: "tsugiki/haba/below"}, 1, {sym: "a"}]]
"""
def weighed(word, l, r)
  below = (a, b) -> call("tsugiki/haba/below", [a.n, b.n])
  if l.t != :bits and r.t != :bits or member?(word, %w[equal? not=])
    call(word, [l.n, r.n])
  elsif word == "<"
    below(l, r)
  elsif word == ">"
    below(r, l)
  elsif word == "<="
    call("not", [below(r, l)])
  else
    call("not", [below(l, r)])
  end
end

def sized_call(word, kind, args)
  size = pair_value(kind, SIZES)
  call("tsugiki/haba/#{word}", append([size[0], sym(size[1])], args))
end

@doc """
moved: a number moved up or down by r places. What leaves at the top of a u64 is dropped, so what is left may be of any size.
"""
def moved(op, l, r)
  size = pair_value(l.t, SIZES)
  by = as_whole(r).n
  written = integer?(by) and by >= 0 and by < size[0]
  if op == "<<" and
      written and
      integer?(l.n) and
      l.n >= 0 and
      by < 31 and
      l.n < 2_147_483_648
    plain(shift_left(l.n, by), l.t)
  elsif op == "<<"
    plain(
      sized_call("shl", l.t, [l.n, by]),
      if l.t == :whole
        :bits
      else
        l.t
      end
    )
  elsif written and l.t == :bits
    plain(
      call("shift_right_logical", [l.n, by]),
      if by > 0
        :whole
      else
        :bits
      end
    )
  elsif written
    plain(call("shift_right", [l.n, by]), l.t)
  else
    plain(sized_call("shr", l.t, [l.n, by]), l.t)
  end
end

@doc """
unsigned: arithmetic where either side is a u64 of any size. What is divided by two or more, or left over from one that is never past the largest Int, is not past it either.
"""
def unsigned(op, l, r)
  plain(
    call(pair_value(op, UNSIGNED), [l.n, r.n]),
    if op == "%" and r.t == :whole or op == "/" and integer?(r.n) and r.n > 1
      :whole
    else
      :bits
    end
  )
end

def worked(op, l, r, c)
  bits = pair_value(op, BITS)
  any = l.t == :bits or r.t == :bits
  turning = if c[:wraps] == true
    pair_value(op, TURNING)
  end
  if lanes?(l.t) or lanes?(r.t)
    side_by_side(op, l, r, c)
  elsif turning != nil and member?(l.t, INTS)
    wrapped(turning, l, r)
  elsif bits != nil
    plain(
      call(bits, [l.n, r.n]),
      if op == "&" and any and (l.t == :whole or r.t == :whole)
        :whole
      elsif any
        :bits
      else
        l.t
      end
    )
  elsif member?(op, %w[<< >>])
    moved(op, l, r)
  elsif any
    unsigned(op, l, r)
  elsif l.t == :float and pair_value(op, QUOTIENTS) != nil
    plain(call(pair_value(op, QUOTIENTS), [l.n, r.n]), :float)
  elsif member?(op, %w[+ - * / %])
    plain(
      arith(
        op,
        if r[:as].nil?
          l[:as] or l.n
        else
          l.n
        end,
        r[:as] or r.n,
        l.t
      ),
      l.t
    )
  else
    unsteeled("the operator #{op}")
  end
end

@doc """
TURNING: what a function marked `@overflow(wrap)` means by each of these: what does not fit comes round again.
"""
TURNING = [
  %w[+ tsugiki/haba/wrap_add],
  %w[* tsugiki/haba/wrap_mul],
  %w[- tsugiki/haba/wrap_sub]
]

@doc """
wrapped: two whole numbers worked with by a word that drops what does not fit the size of the first.

    wrapped("tsugiki/haba/wrap_add", {n: {sym: "a"}, t: :whole}, {n: 1, t: :whole}) #=> {pre: [], n: [{sym: "tsugiki/haba/wrap_add"}, {sym: "a"}, 1], t: :bits}
"""
def wrapped(word, l, r)
  whole = call(word, [l.n, r.n])
  plain(
    if pair_value(l.t, SIZES)[0] == 64
      whole
    else
      sized_call("fit", l.t, [whole])
    end,
    if l.t == :whole
      :bits
    else
      l.t
    end
  )
end

@doc """
COMPARES: the questions two bundles are asked lane by lane, each answered by a mark.
"""
COMPARES = %w[!= < <= == > >=]

def lanes?(t)
  map?(t) and t[:lanes] != nil
end

@doc """
marks_of: the kind of the marks a question to a bundle is answered with.

    marks_of({lanes: "u8", n: 16}) #=> {lanes: "bool", n: 16}
"""
def marks_of(t)
  {lanes: "bool", n: t.n}
end

@doc """
lane_kind: how one lane of a bundle is held by itself.

    lane_kind({lanes: "u64", n: 2}) #=> :bits
"""
def lane_kind(t)
  kind = pair_value(t.lanes, KINDS)
  if t.lanes == "bool"
    :bool
  elsif kind == :whole
    :bits
  elsif kind.nil?
    unsteeled("the type #{t.lanes}")
  else
    kind
  end
end

@doc """
beside: what a side of an operator is wanted as: a bundle where it is one, or the one number that stands for every lane.
"""
def beside(own, t)
  if lanes?(t) and not lanes?(own)
    lane_kind(t)
  else
    t
  end
end

@doc """
turned_over: every lane with its sign the other way. A float keeps the sign of its zero, so it is multiplied; a whole number is taken from nothing.

    turned_over({n: {sym: "v"}, t: {lanes: "f64", n: 2}}, {}).n #=> [{sym: "tsugiki/taba/lanes"}, {str: "*"}, {str: "f64"}, {sym: "#f"}, {sym: "v"}, {flt: -1.0}]
"""
def turned_over(v, c)
  kind = lane_kind(v.t)
  if kind == :float
    side_by_side("*", v, plain({flt: -1.0}, kind), c)
  else
    side_by_side("-", plain(0, kind), v, c)
  end
end

def turns(c)
  sym(
    if c[:wraps] == true
      "#t"
    else
      "#f"
    end
  )
end

@doc """
side_by_side: an operator worked on every lane at once. One number on the right stands for every lane.
"""
def side_by_side(op, l, r, c)
  t = if lanes?(l.t)
    l.t
  else
    r.t
  end
  plain(
    call(
      "tsugiki/taba/lanes",
      [
        {str: op},
        {str: t.lanes},
        turns(c),
        if lanes?(l.t)
          l.n
        else
          call("tsugiki/taba/splat", [{str: t.lanes}, t.n, l.n])
        end,
        r.n
      ]
    ),
    if member?(op, COMPARES)
      marks_of(t)
    else
      t
    end
  )
end

@doc """
QUOTIENTS: what is worked out of two floats as IEEE 754 has it, where a zero on the right has an answer.
"""
QUOTIENTS = [%w[/ tsugiki/haba/float_div], %w[% tsugiki/haba/float_rem]]

def as_text(v)
  if map?(v.t)
    unsteeled("text made of a value with parts")
  elsif v.t == :bits
    call("tsugiki/haba/show_u64", [v.n])
  elsif v.t == :float
    call("tsugiki/shousuu/spelled", [v.n])
  else
    v.n
  end
end

@doc """
shown: a value with parts as the text its type's own `show` writes, kept under a name; any other value is itself, with nothing left to do before it.
"""
def shown(v, env, c)
  f = if map?(v.t) and key_of(v.t) != nil
    yuketsu::utsusu::method_fn(c.o, type_told(v.t, c), "show")
  end
  if f.nil?
    {**v, pre: []}
  else
    at = fresh_name(c, "shown")
    done = called_own(
      asked_for(
        f,
        [{k: :known, v: {**v, pre: []}}, {k: :mut, e: {k: :id, n: at}}],
        [],
        cons([at, {name: at, t: :str}], env),
        nil,
        c
      ),
      cons([at, {name: at, t: :str}], env),
      c
    )
    {
      pre: cons([sym("let"), sym(at), sym("Str"), {str: ""}], done.pre),
      n: sym(at),
      t: :str
    }
  end
end

def texted(parts, env, c)
  low_parts = in_turn(
    map(
      fn(p)
        if string?(p)
          plain({str: p}, :str)
        else
          low(p, env, nil, c)
        end
      end,
      parts
    ),
    c
  )
  said = map((p) -> shown(p, env, c), low_parts)
  nodes = map(as_text, said)
  {
    pre: append(
      flat_map(low_parts, (p) -> p.pre),
      flat_map(said, (p) -> p.pre)
    ),
    n: if empty?(nodes)
      {str: ""}
    elsif length(nodes) == 1 and low_parts[0].t == :str
      nodes[0]
    else
      call("concat", nodes)
    end,
    t: :str
  }
end

def record_node(name, given, c)
  shape = pair_value(name, cell_get(c.shapes))
  call(
    "%root/#{shape.name}",
    map((f) -> pair_value(f.name, given), shape.fields)
  )
end

def made(e, env, want, c)
  way = way_at(e.of, want, c) or way_at(e.of, metal(told(e, env, c), c), c)
  if way.nil?
    of_items(e, env, want, c)
  else
    made_way(way, e, env, c)
  end
end

@doc """
of_items: a `Vec` or `Bytes` made of the list it holds, which here is all it is.
"""
def of_items(e, env, want, c)
  if not member?(path_name(e.of), %w[Vec std.Vec std.bytes.Bytes])
    unsteeled("a value of #{path_name(e.of)}")
  end
  f = first(e.fields)
  v = low(
    if f[:e].nil?
      {k: :id, n: f.name}
    else
      f.e
    end,
    env,
    want,
    c
  )
  if path_name(e.of) == "std.bytes.Bytes"
    {**v, t: :bytes}
  else
    v
  end
end

def made_way(way, e, env, c)
  given = map(
    fn(f)
      if not member?(f.k, %i[field label])
        unsteeled("`..` in a value")
      end
      [
        f.name,
        if f[:e].nil?
          {k: :id, n: f.name}
        else
          f.e
        end
      ]
    end,
    e.fields
  )
  built(way, given, env, c)
end

@doc """
tied: a tuple, held as a record of its parts p0, p1 and on. Its type is the one its place wants, or the one its parts have.
"""
def tied(xs, env, want, c)
  if empty?(xs)
    plain(0, :unit)
  else
    tied_parts(xs, env, want, c)
  end
end

def tied_parts(xs, env, want, c)
  asked = pair_value(key_of(want), cell_get(c.shapes))
  kind = if asked != nil and asked.type.n == "()"
    want
  else
    parts = map((x) -> type_told(low(x, env, nil, c).t, c), xs)
    if any?(nil?, parts)
      unsteeled("a tuple whose part nothing says the type of")
    end
    metal({n: "()", a: parts}, c)
  end
  shape = pair_value(key_of(kind), cell_get(c.shapes))
  built(
    {key: shape.key, shape:, at: nil, kind:, parts: shape.fields},
    map((i) -> ["p#{i}", xs[i]], range(length(xs))),
    env,
    c
  )
end

@doc """
part_name: a field as its record calls it: the part 0 of a tuple is p0.

    part_name("0") #=> "p0"
    part_name("len") #=> "len"
"""
def part_name(n)
  if contains?("0123456789", substring(n, 0, 1))
    "p#{n}"
  else
    n
  end
end

@doc """
way_at: the type a path builds and the variant of it, where it names one. A variant written with no type is of the type its place wants; a type that takes others is the one its place wants too.
"""
def way_at(e, want, c)
  asked = key_of(want)
  found = if e.k == :variant
    if asked.nil?
      unsteeled("the variant #{e.n} where nothing says its type")
    end
    [asked, e.n]
  else
    path = path_name(e)
    whole = named_type(path, want, e, c)
    head = if e.k == :field and whole.nil?
      named_type(path_name(e.o), want, e.o, c)
    end
    if whole != nil
      [whole, nil]
    elsif head != nil
      [head, e.n]
    end
  end
  if found != nil
    shape = pair_value(first(found), cell_get(c.shapes))
    ways = ways_of(shape)
    at = if second(found) != nil
      find(range(length(ways)), (i) -> ways[i].name == second(found))
    end
    if second(found).nil? or at != nil
      {
        key: first(found),
        shape:,
        at:,
        kind: kind_named(shape),
        parts: if at.nil?
          shape[:fields] or []
        else
          ways[at].parts
        end
      }
    end
  end
end

def key_of(kind)
  if map?(kind)
    kind[:rec] or kind[:pick]
  end
end

def kind_named(shape)
  if shape[:picks] != nil
    {pick: shape.key, name: shape.name}
  else
    {rec: shape.key, name: shape.name}
  end
end

@doc """
named_type: the key of the struct or enum a path names, or nil. One that takes types is the one written beside it, or the one its place wants.
"""
def named_type(path, want, e, c)
  full = if path != nil
    yuketsu::utsusu::resolve(c.o, :types, c.ns, path)
  end
  d = if full != nil
    get(yuketsu::utsusu::tables(c.o, :types), full)
  end
  asked = key_of(want)
  if d.nil?
    nil
  elsif d.k == :type
    key_of(metal(d.type, {**c, ns: d.ns}))
  elsif not member?(d.k, %i[enum struct])
    nil
  elsif empty?(d[:params] or [])
    key_of(metal({n: full, a: []}, c))
  elsif not empty?(e[:targs] or [])
    key_of(metal({n: full, a: e.targs}, c))
  elsif asked != nil and starts_with?(asked, "#{full}<")
    asked
  end
end

@doc """
ways_of: a type's variants in their order, each with its parts.
"""
def ways_of(shape)
  if shape[:picks] != nil
    map((n) -> {name: n, parts: []}, shape.picks)
  elsif shape[:ways] != nil
    shape.ways
  elsif shape[:full] != nil
    [{name: shape.full, parts: shape.fields}, {name: shape.empty, parts: []}]
  else
    []
  end
end

def slot_of(part)
  part[:slot] or part.name
end

@doc """
built: a value of the type and variant at way, from its parts by name.
"""
def built(way, told_ones, env, c)
  left = filter(
    (p) -> not any?((g) -> first(g) == p.name, told_ones),
    way.parts
  )
  none = find(left, (p) -> p[:default].nil?)
  if none != nil
    unsteeled("a value of #{way.key} without its part #{none.name}")
  end
  given = append(told_ones, map((p) -> [p.name, p.default], left))
  values = map(
    fn(g)
      part = find(way.parts, (x) -> x.name == first(g))
      if part.nil?
        unsteeled("the part #{first(g)} of #{way.key}")
      end
      t = part_kind(way.key, part, c)
      met(low(second(g), env, t, c), t, ".#{way.key}.#{part.name}", c)
    end,
    given
  )
  held = in_turn(values, c)
  slots = map((g) -> slot_of(find(way.parts, (x) -> x.name == first(g))), given)
  nodes = map((i) -> [slots[i], held[i].n], range(length(given)))
  pre = flat_map(held, (v) -> v.pre)
  if way.shape[:picks] != nil
    plain(way.at, way.kind)
  elsif way.shape[:ways] != nil
    {
      pre:,
      n: call(
        "%root/#{way.shape.name}",
        map(
          fn(f)
            if f.name == "tag"
              way.at
            else
              own = pair_value(f.name, nodes)
              if own.nil?
                nothing_of(blue_type(metal(f.type, c)), cell_get(c.records))
              else
                own
              end
            end
          end,
          way.shape.fields
        )
      ),
      t: way.kind
    }
  elsif way.at == 1
    plain([], way.kind)
  else
    {pre:, n: record_node(way.key, nodes, c), t: way.kind}
  end
end

@doc """
is_way: what a value must hold to be of the variant at way, or nothing where there is no other.
"""
def is_way(way, n)
  if way.shape[:picks] != nil
    [call("equal?", [n, way.at])]
  elsif way.shape[:ways] != nil
    [call("equal?", [[sym("blue-field"), n, {kw: "tag"}], way.at])]
  elsif way.at == 1
    [[sym("blue-field"), n, {kw: "nil?"}]]
  elsif way.at == 0 and way.shape[:empty] != nil
    [call("not", [[sym("blue-field"), n, {kw: "nil?"}]])]
  else
    []
  end
end

@doc """
low: an expression as the steps before it, its node and its type. want is the type its place asks for, where it has one.
"""
def low(e, env, want, c)
  k = e.k
  if k == :num
    number(e.s, want)
  elsif k == :known
    e.v
  elsif k == :within
    low(e.e, [], want, {**c, ns: e.ns, vars: e[:vars] or {}})
  elsif k == :paren
    low(e.e, env, want, c)
  elsif k == :bool
    plain(
      sym(
        if e.v
          "#t"
        else
          "#f"
        end
      ),
      :bool
    )
  elsif k == :str and want == {list: :byte} and every?(string?, e.parts)
    plain(call("list", text_bytes(join(e.parts, ""))), want)
  elsif k == :bytes
    plain(
      call("list", flat_map(e.bytes, yuketsu::utsusu::raw_bytes)),
      {list: :byte}
    )
  elsif k == :str
    texted(e.parts, env, c)
  elsif k == :id
    named(e.n, env, c)
  elsif k == :bin and e.op != "??"
    low_bin(e, env, want, c)
  elsif k == :un
    v = low(e.e, env, want, c)
    if lanes?(v.t) and e.op == "-"
      {**turned_over(v, c), pre: v.pre}
    elsif lanes?(v.t)
      {**v, n: call("tsugiki/taba/flipped", [{str: v.t.lanes}, v.n])}
    elsif e.op == "!"
      {**v, n: call("not", [v.n])}
    elsif e.op == "-" and
        c[:wraps] == true and
        not number?(v.n) and
        member?(v.t, INTS)
      {**wrapped("tsugiki/haba/wrap_sub", plain(0, v.t), v), pre: v.pre}
    elsif e.op == "-" and (v.t == :float or member?(v.t, SIGNED)) or
        e.op == "-" and number?(v.n)
      negated(v)
    elsif e.op == "~" and member?(v.t, INTS)
      flipped(v)
    else
      unsteeled("`#{e.op}` here")
    end
  elsif k == :index
    xs = low(e.o, env, nil, c)
    if not listed?(xs.t) and (xs.t != :str or e.i.k != :range)
      unsteeled("an index of something that is no list")
    end
    if e.i.k == :range and all_of?(e.i, e.o)
      xs
    elsif xs.t == :str
      part = part_of(
        {**xs, n: call("text_bytes", [xs.n]), t: {list: :byte}},
        e.i,
        e.o,
        env,
        c
      )
      {**part, n: call("kiban/text_of", [part.n]), t: :str}
    elsif e.i.k == :range
      part_of(xs, e.i, e.o, env, c)
    else
      at = in_turn([xs, as_whole(low(e.i, env, :whole, c))], c)
      {
        pre: both(at[0].pre, at[1].pre),
        n: call("nth", [at[1].n, at[0].n]),
        t: item_of(xs.t)
      }
    end
  elsif k == :field
    fielded(e, env, want, c)
  elsif k == :char
    kind = if want != nil and member?(want, INTS)
      want
    else
      :byte
    end
    code = yuketsu::utsusu::char(e, nil)[0]
    ends = pair_value(kind, ENDS)
    if ends != nil and (code < ends[0] or code > ends[1])
      unsteeled("a character a #{pair_value(kind, NAMED)} cannot hold")
    end
    plain(code, kind)
  elsif k == :list
    xs = in_turn(map((x) -> low(x, env, item_of(want), c), e.xs), c)
    {
      pre: flat_map(xs, (x) -> x.pre),
      n: call("list", map((x) -> x.n, xs)),
      t: {
        list: if empty?(xs)
          item_of(want)
        elsif any?((x) -> x.t == :bits, xs)
          :bits
        else
          xs[0].t
        end
      }
    }
  elsif k == :fill
    filled(e.x, e.count, env, item_of(want), false, c)
  elsif k == :tuple
    tied(e.xs, env, want, c)
  elsif k == :make
    made(e, env, want, c)
  elsif k == :variant
    built(known_way(e, want, c), [], env, c)
  elsif k == :call
    called(e, env, want, c)
  elsif k == :is
    so = asked_of(e, env, c)
    {pre: so.pre, n: so.n, t: :bool}
  elsif k == :ask
    v = low(e.e, env, nil, c)
    if v[:sent] == true
      dissoc(v, :sent)
    else
      passed_on(v, env, c)
    end
  elsif chooses?(e)
    held(e, env, want, c)
  elsif defaulting?(e)
    held(defaulted(e, env, c), env, want, c)
  else
    unsteeled("`#{k}` as a value")
  end
end

def defaulting?(e)
  e.k == :bin and e.op == "??"
end

@doc """
defaulted: `a ?? b` as the choice it is: what an Option holds, or the answer of a call that did not fail, or b.
"""
def defaulted(e, env, c)
  rest_of = {pattern: {k: :id, n: "_"}, guard: nil, body: e.r}
  kind = choice_type(e.l, env, {**c, catcher: (_) -> [], edges: cell([])})
  if starts_with?(key_of(kind) or "", "std.Option<")
    some = {
      pattern: {
        k: :call,
        f: {k: :variant, n: "Some"},
        args: [{k: :id, n: "its value"}]
      },
      guard: nil,
      body: {k: :id, n: "its value"}
    }
    {k: :match, e: e.l, arms: [some, rest_of]}
  else
    {k: :try, body: e.l, arms: [rest_of]}
  end
end

@doc """
passed_on: `?` on a value: what an Option or a Result holds, or the function left with what it lacks. Any other value cannot fail and is itself.
"""
def passed_on(v, env, c)
  key = if map?(v.t)
    v.t[:rec]
  end
  good = if key.nil?
    nil
  elsif starts_with?(key, "std.Option<")
    %w[Some None]
  elsif starts_with?(key, "std.Result<")
    %w[Ok Err]
  end
  if good.nil?
    v
  else
    so = held_still(v, c)
    yes = known_way({k: :variant, n: good[0]}, v.t, c)
    no = known_way({k: :variant, n: good[1]}, v.t, c)
    part = (way) -> [sym("blue-field"), so.n, {kw: slot_of(way.parts[0])}]
    left = if empty?(no.parts)
      {k: :variant, n: good[1]}
    else
      {k: :call, f: {k: :variant, n: good[1]}, args: [{k: :id, n: "its fault"}]}
    end
    away = if empty?(no.parts)
      env
    else
      cons(
        ["its fault", {node: part(no), t: part_kind(no.key, no.parts[0], c)}],
        env
      )
    end
    {
      pre: append(
        so.pre,
        [choice(all_so(is_way(yes, so.n)), [], returned(left, away, c))]
      ),
      n: part(yes),
      t: part_kind(yes.key, yes.parts[0], c)
    }
  end
end

@doc """
part_of: `xs[a..b]`, a list of its own that looks at what it is part of: its ends are held to the list first.
"""
def part_of(xs, span, of, env, c)
  if span[:closed] == true
    unsteeled("a part of a list up to and with its last")
  end
  from = if span.l.nil?
    plain(0, :whole)
  else
    as_whole(low(span.l, env, :whole, c))
  end
  whole = span.r.nil? or end_of?(span.r, of)
  to = if whole
    plain(0, :whole)
  else
    as_whole(low(span.r, env, :whole, c))
  end
  at = map((v) -> kept_once(v, c), in_turn([xs, from, to], c))
  size = call("count", [at[0].n])
  end_at = if whole
    size
  else
    call("kiban/fits", [at[2].n, 0, size])
  end
  top = if whole
    size
  else
    at[2].n
  end
  ends = if at[1].n == 0
    [0, end_at]
  else
    [call("kiban/fits", [at[1].n, 0, top]), call("-", [end_at, at[1].n])]
  end
  {
    pre: flat_map(at, (v) -> v.pre),
    n: cons(sym("retsu/slice"), cons(at[0].n, ends)),
    t: xs.t
  }
end

@doc """
kept_once: a value that is read more than once: one that takes work is kept in a name.

    kept_once({pre: [], n: 3, t: :whole}, {used: cell([])}) #=> {pre: [], n: 3, t: :whole}
"""
def kept_once(v, c)
  if list?(v.n)
    own = fresh_name(c, "held")
    {
      pre: append(v.pre, [[sym("let"), sym(own), blue_type(v.t), v.n]]),
      n: sym(own),
      t: v.t
    }
  else
    v
  end
end

def item_of(want)
  if map?(want) and want[:list] != nil
    want.list
  end
end

@doc """
flipped: a number with each of its bits the other way, in the bits its kind has.

    flipped({pre: [], n: {sym: "a"}, t: :byte}) #=> {pre: [], n: [{sym: "bit_xor"}, {sym: "a"}, 255], t: :byte}
"""
def flipped(v)
  wide = member?(v.t, %i[bits whole])
  all = if wide or member?(v.t, SIGNED)
    -1
  else
    second(pair_value(v.t, ENDS))
  end
  {
    **v,
    n: call("bit_xor", [v.n, all]),
    t: if wide
      :bits
    else
      v.t
    end
  }
end

def negated(v)
  n = if map?(v.n) and v.n[:flt] != nil and v.n.flt != 0.0
    {flt: -v.n.flt}
  elsif v.t == :float
    call("*", [{flt: -1.0}, v.n])
  elsif integer?(v.n)
    -v.n
  else
    within(call("-", [0, v.n]), v.t, :whole)
  end
  {
    **v,
    n:,
    t: if v.t == :whole
      :int
    else
      v.t
    end
  }
end

@doc """
all_of?: whether a range takes the whole of the list it is a range of, so the list itself stands for it.

    all_of?({k: :range, l: {k: :num, s: "0"}, r: nil}, {k: :id, n: "xs"}) #=> true
"""
def all_of?(span, xs)
  from = span.l.nil? or span.l.k == :num and number(span.l.s, nil).n == 0
  from and (span.r.nil? or end_of?(span.r, xs))
end

def end_of?(to, xs)
  size = if to.k == :call
    to.f
  else
    to
  end
  size.k == :field and
    size.n == "len" and
    path_name(size.o) != nil and
    path_name(size.o) == path_name(xs)
end

@doc """
const_of: the constant a path names, worked out the first time the program asks for it, or nil. Its own value is asked for first, so each is written after those it reads.
"""
def const_of(path, c)
  full = yuketsu::utsusu::resolve(c.o, :consts, c.ns, path)
  held = if full != nil
    pair_value(full, cell_get(c.consts))
  end
  if full.nil? or held != nil
    held
  else
    d = get(yuketsu::utsusu::tables(c.o, :consts), full)
    inside = {**c, ns: d.ns, vars: {}}
    name = free_name(
      last(split(d.name, ".")),
      replace(full, ".", "_"),
      map(second, cell_get(c.consts))
    )
    kind = metal_at(d.type, name, inside)
    v = met(low(d.value, [], kind, inside), kind, name, inside)
    it = if v.pre != [] or worked_out?(v.n)
      made_once(name, kind, d, v)
    elsif kind == :str
      {name:, kind:, of: d, node: v.n}
    else
      {
        name:,
        kind:,
        of: d,
        node: sym("%root/#{name}"),
        form: [sym("define"), sym("%root/#{name}"), v.n]
      }
    end
    cell_put(c.consts, append(cell_get(c.consts), [[full, it]]))
    it
  end
end

@doc """
worked_out?: whether a constant's value is made by a function or a record of the program, so no table can hold it as it stands.

    worked_out?([{sym: "list"}, 1, 2]) #=> false
    worked_out?([{sym: "list"}, [{sym: "%root/row"}, 1]]) #=> true
"""
def worked_out?(n)
  list?(n) and
    not empty?(n) and
    (map?(n[0]) and made_by_word?(to_s(n[0][:sym])) or any?(worked_out?, n))
end

@doc """
made_by_word?: whether a name is a word of the program or of a shared package, rather than one of the language.

    made_by_word?("tsugiki/haba/of_bits") #=> true
    made_by_word?("list") #=> false
"""
def made_by_word?(name)
  starts_with?(name, "%root/") or starts_with?(name, "tsugiki/")
end

@doc """
made_once: a constant that takes work, as a name the program works out once by a function that takes nothing, before its `main`.
"""
def made_once(name, kind, d, v)
  by = sym("%root/the_#{downcase(name)}")
  {
    name:,
    kind:,
    of: d,
    node: sym("%root/#{name}"),
    made: [sym("define"), sym("%root/#{name}"), [by]],
    steps: append(
      [sym("steps"), by, [], blue_type(kind)],
      append(v.pre, [[sym("return"), v.n]])
    )
  }
end

def named(n, env, c)
  own = local(env, n)
  held = if own.nil?
    const_of(n, c)
  end
  if own != nil and own[:node] != nil
    plain(own.node, own.t)
  elsif own != nil
    plain(sym(own.name), own.t)
  elsif held != nil
    plain(held.node, held.kind)
  else
    unsteeled("the name #{n}")
  end
end

def fielded(e, env, want, c)
  path = path_name(e)
  far = path != nil and local(env, root_of(e)).nil?
  way = if far
    way_at(e, want, c)
  end
  held = if far and way.nil?
    const_of(path, c)
  end
  if way != nil and way.at != nil
    built(way, [], env, c)
  elsif held != nil
    plain(held.node, held.kind)
  else
    fielded_of(low(e.o, env, nil, c), e, c)
  end
end

def fielded_of(o, e, c)
  if e.n == "items" and listed?(o.t)
    o
  else
    sized_or_read(o, e, c)
  end
end

def sized_or_read(o, e, c)
  if e.n == "len" and member?(o.t, %i[bytes str])
    {
      pre: o.pre,
      n: call(
        "count",
        [
          if o.t == :str
            call("text_bytes", [o.n])
          else
            o.n
          end
        ]
      ),
      t: :whole
    }
  else
    part_read(o, e, c)
  end
end

def part_read(o, e, c)
  if map?(o.t) and o.t[:list] != nil and e.n == "len"
    {pre: o.pre, n: call("count", [o.n]), t: :whole}
  elsif not map?(o.t) or o.t[:rec].nil?
    unsteeled("the field #{e.n} of something with no fields")
  else
    shape = pair_value(o.t.rec, cell_get(c.shapes))
    f = find(shape.fields, (f) -> f.name == part_name(e.n))
    if f.nil?
      unsteeled("the field #{e.n} of #{o.t.rec}")
    end
    {
      pre: o.pre,
      n: [sym("blue-field"), o.n, {kw: f.name}],
      t: part_kind(o.t.rec, f, c)
    }
  end
end

def known_way(e, want, c)
  way = way_at(e, want, c)
  if way.nil?
    unsteeled("the variant #{e.n}")
  end
  way
end

@doc """
choice_type: the type a choice answers, told by its ways: each is worked out and thrown away. A number written bare takes the type of the ways beside it. Where no way tells one, the refusal is the first a way met.
"""
def choice_type(e, env, c)
  heard = cell([])
  unheard = cell([])
  chosen(
    e,
    env,
    {want: nil, give: (_n) -> [], heard:, unheard:},
    {**c, used: cell(cell_get(c.used)), found: cell([])}
  )
  told = reverse(cell_get(heard))
  sure_of = find(told, (h) -> not h.bare) or first_or_nil(told)
  if sure_of.nil?
    unsteeled(
      first_or_nil(reverse(cell_get(unheard))) or
        "a choice whose type nothing says"
    )
  end
  sure_of.t
end

def first_or_nil(xs)
  if empty?(xs)
    nil
  else
    first(xs)
  end
end

def bare?(e)
  e.k == :num and suffix_of(e.s).nil? or
    e.k == :paren and bare?(e.e) or
    e.k == :un and bare?(e.e) or
    e.k == :bin and bare?(e.l) and bare?(e.r)
end

def listened(e, env, sink, c)
  t = low(e, env, nil, c).t
  if t != nil
    cell_put(sink.heard, cons({t:, bare: bare?(e)}, cell_get(sink.heard)))
  end
  []
rescue err
  if err.kind != :unsteeled
    raise(err)
  end
  cell_put(sink.unheard, cons(err.message, cell_get(sink.unheard)))
  []
end

@doc """
held: a choice as a value: a name the choice gives its answer to.
"""
def held(e, env, asked, c)
  x = fresh_name(c, "held")
  at = if c[:me] != nil
    "#{c.me.name}/#{x}"
  end
  want = widened(asked or choice_type(e, env, c), at, c)
  {
    pre: cons(
      [
        sym("let"),
        sym(x),
        blue_type(want),
        nothing_of(blue_type(want), cell_get(c.records))
      ],
      chosen(e, env, {want:, give: (n) -> [[sym("set"), sym(x), n]], at:}, c)
    ),
    n: sym(x),
    t: want
  }
end

def given_to(sink, v, c)
  give = sink.give
  met(v, sink.want, sink[:at], c)
  both(v.pre, give(v.n))
end

@doc """
chosen: an expression whose answer goes to sink: a choice takes the sink into each of its ways.
"""
def chosen(e, env, sink, c)
  k = e.k
  if member?(k, %i[for loop])
    if valued?(e, sink)
      loop_valued(e, env, sink, c)
    else
      statement(e, env, c).steps
    end
  elsif k == :block
    block(e.body, env, sink, c)
  elsif k == :paren
    chosen(e.e, env, sink, c)
  elsif k == :if
    asked = asked_of(e.c, env, c)
    no = if e[:no].nil?
      silent(sink)
    else
      chosen(e.no, env, sink, c)
    end
    so = bound(asked.binds, env, c)
    both(
      asked.pre,
      [choice(asked.n, both(so.lets, chosen(e.yes, so.env, sink, c)), no)]
    )
  elsif k == :provide
    map(
      fn(l)
        if not member?(layer_name(l), QUIET_LAYERS)
          unsteeled("the layer #{layer_name(l)}")
        end
      end,
      e.layers
    )
    chosen(e.body, env, sink, c)
  elsif k == :try
    caught(e, env, sink, c)
  elsif k == :match
    matched(e, env, sink, c)
  elsif member?(k, %i[break continue return])
    statement(e, env, c).steps
  elsif k == :fail
    failing(e.e, env, c)
  elsif k == :again
    if c[:again].nil?
      unsteeled("`?` outside a `catch`")
    end
    failed(c.again, c)
  elsif defaulting?(e)
    chosen(defaulted(e, env, c), env, sink, c)
  elsif k == :call and path_name(e.f) == "std.tasks.par_for_chunks_mut"
    block(in_turns(e), env, sink, c)
  elsif sink[:heard] != nil
    listened(e, env, sink, c)
  else
    given_to(sink, low(e, env, sink.want, c), c)
  end
end

@doc """
asked_of: a question, which may name parts of what it asks (`x is .Some(v) && v > 1`): the steps before it, the question as one value, and the names it gives.
"""
def asked_of(e, env, c)
  if e.k == :paren
    asked_of(e.e, env, c)
  elsif e.k == :is
    v = held_still(low(e.l, env, nil, c), c)
    so = fits(e.r, v.n, v.t, c)
    {pre: v.pre, n: all_so(so.conds), binds: so.binds}
  elsif e.k == :bin and e.op == "&&"
    l = asked_of(e.l, env, c)
    r = asked_of(e.r, append(map(seen_as, l.binds), env), c)
    if r.pre != [] and r.binds != []
      unsteeled("a step inside `&&`")
    end
    so = joined_up("&&", l, r, c)
    {pre: so.pre, n: so.n, binds: append(l.binds, r.binds)}
  else
    v = low(e, env, :bool, c)
    {pre: v.pre, n: v.n, binds: []}
  end
end

def seen_as(b)
  [first(b), {node: second(b), t: third(b)}]
end

def all_so(conds)
  if empty?(conds)
    sym("#t")
  else
    reduce((a, b) -> call("and", [a, b]), first(conds), rest(conds))
  end
end

@doc """
held_still: a value under a name, so it is worked out once however often it is asked.
"""
def held_still(v, c)
  if map?(v.n) and v.n[:sym] != nil
    v
  else
    x = fresh_name(c, "asked")
    {
      pre: append(v.pre, [[sym("let"), sym(x), blue_type(v.t), v.n]]),
      n: sym(x),
      t: v.t
    }
  end
end

@doc """
bound: the names a pattern gives, each a step, and what the names hold from there on.
"""
def bound(binds, env, c)
  reduce(
    fn(acc, b)
      own = fresh_name(c, first(b))
      {
        env: cons([first(b), {name: own, t: third(b)}], acc.env),
        lets: append(
          acc.lets,
          [[sym("let"), sym(own), blue_type(third(b)), second(b)]]
        )
      }
    end,
    {env:, lets: []},
    binds
  )
end

def choice(c, yes, no)
  [sym("if"), c, cons(sym("do"), yes), cons(sym("do"), no)]
end

def silent(sink)
  if sink[:heard] != nil
    []
  elsif sink.want == :unit
    give = sink.give
    give(0)
  else
    unsteeled("an `if` with no `else` where a value is wanted")
  end
end

def falling(e)
  if e.k == :call
    path = path_name(e.f)
    if path != nil
      pair_value(path, FALLING)
    end
  end
end

def all_rest?(fields)
  every?((f) -> f.k == :rest, fields)
end

@doc """
caught: a `try`. A word that can fail answers a number below nothing for each failure, and each arm is asked for by its own; a body with no such word cannot fail, so its arms are never reached.
"""
def caught(e, env, sink, c)
  word = falling(e.body)
  plain_arms = every?(
    fn(a)
      a.pattern.k == :make and a[:guard].nil? and all_rest?(a.pattern.fields)
    end,
    e.arms
  )
  if word.nil? or not plain_arms
    heard(e, env, sink, c)
  else
    args = map((a) -> low(a, env, nil, c), e.body.args)
    x = fresh_name(c, "tried")
    give = sink.give
    ways = reduce(
      fn(rest_of, arm)
        code = pair_value(path_name(arm.pattern.of), word.faults)
        if code.nil?
          unsteeled("a failure #{path_name(e.body.f)} does not have")
        end
        [
          choice(
            call("equal?", [sym(x), code]),
            chosen(arm.body, env, sink, c),
            rest_of
          )
        ]
      end,
      give(sym(x)),
      reverse(e.arms)
    )
    both(
      flat_map(args, (a) -> a.pre),
      cons(
        [
          sym("let"),
          sym(x),
          blue_type(word.t),
          call(word.word, map((a) -> a.n, args))
        ],
        ways
      )
    )
  end
end

@doc """
matched: a `match`, its arms asked in order.
"""
def matched(e, env, sink, c)
  v = held_still(low(e.e, env, nil, c), c)
  both(v.pre, armed(e.arms, v, env, sink, c))
end

def armed(arms, v, env, sink, c)
  if empty?(arms)
    unsteeled("a `match` that may find no arm")
  end
  arm = first(arms)
  asked = fits(arm.pattern, v.n, v.t, c)
  guard = if arm[:guard] != nil
    asked_of(arm.guard, append(map(seen_as, asked.binds), env), c)
  end
  if guard != nil and guard.pre != []
    unsteeled("a step inside a guard")
  end
  conds = if guard.nil?
    asked.conds
  else
    append(asked.conds, [guard.n])
  end
  so = bound(
    if guard.nil?
      asked.binds
    else
      append(asked.binds, guard.binds)
    end,
    env,
    c
  )
  way = both(so.lets, chosen(arm.body, so.env, sink, c))
  if empty?(conds) or length(arms) == 1 and guard.nil?
    way
  else
    [choice(all_so(conds), way, armed(rest(arms), v, env, sink, c))]
  end
end

@doc """
read_as: a name alone in a pattern as what it names: a variant of the value's type, a type, or nothing yet, which is a name for the value. Only a capital opens one of the first two.
"""
def read_as(p, t, c)
  shape = pair_value(key_of(t), cell_get(c.shapes))
  if not capital?(p.n)
    p
  elsif shape != nil and any?((w) -> w.name == p.n, ways_of(shape))
    {k: :variant, n: p.n}
  elsif named_type(p.n, nil, p, c) != nil
    {k: :make, of: p, fields: [{k: :rest}]}
  else
    p
  end
end

@doc """
fits: what a pattern asks of a value, and the names it gives to its parts.
"""
def fits(p, n, t, c)
  k = p.k
  if k == :rest or k == :all or k == :id and p.n == "_"
    {conds: [], binds: []}
  elsif k == :paren
    fits(p.e, n, t, c)
  elsif k == :num or k == :bool or k == :str or k == :un
    {conds: [call("equal?", [n, low(p, [], t, c).n])], binds: []}
  elsif k == :bin and p.op == "|"
    l = fits(p.l, n, t, c)
    r = fits(p.r, n, t, c)
    if l.binds != [] or r.binds != []
      unsteeled("a name given by one of several patterns")
    end
    {conds: [call("or", [all_so(l.conds), all_so(r.conds)])], binds: []}
  elsif k == :range
    at = (x) -> {n: low(x, [], t, c).n, t:}
    from = if p.l != nil
      [weighed(">=", {n:, t:}, at(p.l))]
    end
    to = if p.r != nil
      [
        weighed(
          if p.closed
            "<="
          else
            "<"
          end,
          {n:, t:},
          at(p.r)
        )
      ]
    end
    {conds: append(from or [], to or []), binds: []}
  elsif k == :id and const_of(p.n, c) != nil
    {conds: [call("equal?", [n, const_of(p.n, c).node])], binds: []}
  elsif k == :id and read_as(p, t, c).k != :id
    fits(read_as(p, t, c), n, t, c)
  elsif k == :id
    {conds: [], binds: [[p.n, n, t]]}
  elsif k == :tuple
    parts = pair_value(key_of(t), cell_get(c.shapes)).fields
    inner = map(
      fn(i)
        fits(
          p.xs[i],
          [sym("blue-field"), n, {kw: parts[i].name}],
          part_kind(key_of(t), parts[i], c),
          c
        )
      end,
      range(length(p.xs))
    )
    {
      conds: flat_map(inner, (x) -> x.conds),
      binds: flat_map(inner, (x) -> x.binds)
    }
  elsif k == :call or k == :make or k == :variant or k == :field
    way = known_way(
      if k == :call
        p.f
      elsif k == :make
        p.of
      else
        p
      end,
      t,
      c
    )
    given = if k == :call
      map((i) -> [way.parts[i].name, p.args[i]], range(length(p.args)))
    elsif k == :make
      map(
        (f) -> [f.name, f[:e] or {k: :id, n: f.name}],
        filter((f) -> f.k != :rest, p.fields)
      )
    else
      []
    end
    inner = map(
      fn(g)
        part = find(way.parts, (x) -> x.name == first(g))
        if part.nil?
          unsteeled("the part #{first(g)} of #{way.key}")
        end
        fits(
          second(g),
          [sym("blue-field"), n, {kw: slot_of(part)}],
          part_kind(way.key, part, c),
          c
        )
      end,
      given
    )
    {
      conds: append(is_way(way, n), flat_map(inner, (x) -> x.conds)),
      binds: flat_map(inner, (x) -> x.binds)
    }
  else
    unsteeled("the pattern #{k}")
  end
end

def called(e, env, want, c)
  path = path_name(e.f)
  steel = pair_value(path, STEEL)
  asked_word = pair_value(path, ASKED)
  way = if e.f.k == :variant or path != nil and local(env, root_of(e.f)).nil?
    way_at(e.f, want, c)
  end
  if way != nil and length(way.parts) == length(e.args)
    built(
      way,
      map((i) -> [way.parts[i].name, e.args[i]], range(length(e.args))),
      env,
      c
    )
  elsif pair_value(path, FALLING) != nil
    fallen(pair_value(path, FALLING), e, env, c)
  elsif steel != nil
    args = in_turn(map((a) -> low(a, env, nil, c), e.args), c)
    {
      pre: append(
        flat_map(args, (a) -> a.pre),
        [[sym("act"), call(steel.word, map((a) -> a.n, args))]]
      ),
      n: 0,
      t: steel.t
    }
  elsif path == "std.sys.Clock.now" and empty?(e.args)
    at = fresh_name(c, "now")
    {
      pre: [[sym("let"), sym(at), sym("Int"), call("kiban/clock", [])]],
      n: sym(at),
      t: :whole
    }
  elsif pair_value(path, OPENED) != nil
    of_file(pair_value(path, OPENED), e.args, env, c)
  elsif asked_word != nil
    args = in_turn(map((a) -> as_whole(low(a, env, :whole, c)), e.args), c)
    {
      pre: flat_map(args, (a) -> a.pre),
      n: call(asked_word.word, map((a) -> a.n, args)),
      t: asked_word.t
    }
  elsif member?(path, SPARED)
    spared(first(e.args), rest(e.args), env, c)
  elsif path == ZEROED
    zeroed(first(e.args), rest(e.args), env, c)
  elsif member?(path, %w[std.buf.filled std.slice.new])
    asked = if empty?(e[:targs] or [])
      item_of(want)
    else
      metal(first(e.targs), c)
    end
    filled(second(e.args), first(e.args), env, asked, true, c)
  elsif member?(
    path,
    %w[
      Vec.new
      Vec.with_capacity
      std.Vec.new
      std.Vec.with_capacity
      std.buf.new
      std.buf.with_capacity
    ]
  )
    args = map((a) -> as_whole(low(a, env, :whole, c)), e.args or [])
    t = if empty?(e[:targs] or [])
      item_of(want)
    else
      metal(first(e.targs), c)
    end
    if t.nil?
      unsteeled("a list whose item nothing says")
    end
    if empty?(args)
      {pre: [], n: call("list", []), t: {list: t}}
    elsif list?(args[0].n)
      most = fresh_name(c, "room")
      {
        pre: append(
          args[0].pre,
          [[sym("let"), sym(most), sym("Int"), args[0].n]]
        ),
        n: call("kiban/room", [sym(most)]),
        t: {list: t}
      }
    else
      {**args[0], n: call("kiban/room", [args[0].n]), t: {list: t}}
    end
  elsif member?(path, %w[std.bytes.Bytes.from_vec std.bytes.Bytes.into_vec])
    given = low(first(e.args), env, nil, c)
    if not listed?(given.t) and given.t != :bytes
      unsteeled("#{path} of what is no list")
    end
    {
      **given,
      t: if path == "std.bytes.Bytes.from_vec"
        :bytes
      else
        {list: :byte}
      end
    }
  elsif member?(path, %w[std.bytes.Bytes.new std.bytes.Bytes.with_capacity])
    plain([sym("list")], :bytes)
  elsif path == "std.sys.Stdio.write_out"
    v = low(first(e.args), env, nil, c)
    word = if v.t == :bytes or v.t == {list: :byte}
      "kiban/put_bytes"
    else
      "kiban/put_text"
    end
    {pre: append(v.pre, [[sym("act"), call(word, [v.n])]]), n: 0, t: :unit}
  elsif member?(path, %w[std.text.push_u64 std.text.push_i64])
    grown(first(e.args).e, second(e.args), env, c)
  elsif path == "std.f64.from_bits"
    v = low(first(e.args), env, :bits, c)
    {**v, n: call("tsugiki/haba/of_bits", [v.n]), t: :float}
  elsif e.f.k == :field and
      path == "std.f64.#{e.f.n}" and
      (turned_to(e.f.n) != nil or member?(e.f.n, %w[abs sqrt to_bits]))
    method(
      {**e, f: {k: :field, o: first(e.args), n: e.f.n}, args: rest(e.args)},
      env,
      want,
      c
    )
  elsif path != nil and local(env, root_of(e.f)).nil?
    fun = function_named(path, e, env, want, c)
    if fun != nil
      worded(fun.word, e.args, fun.types, env, want, c)
    elsif e.f.k == :field and const_of(path_name(e.f.o), c) != nil
      method(e, env, want, c)
    else
      unsteeled("the call #{path}")
    end
  elsif e.f.k == :field
    method(e, env, want, c)
  else
    unsteeled("the call of a #{e.f.k}")
  end
end

@doc """
function_named: the function a path calls and the types written beside it, or nil: one the path names, or one a type or a trait gives.
"""
def function_named(path, e, env, want, c)
  full = if pair_value(path, RESAID) != nil
    resaid(path, c)
  else
    yuketsu::utsusu::resolve(c.o, :fns, c.ns, path)
  end
  if full != nil
    {
      word: full,
      types: yuketsu::utsusu::asked_types(c.o, told_env(env, c), e, path, full)
    }
  elsif contains?(path, ".")
    given = yuketsu::utsusu::static_fn(
      c.o,
      told_env(env, c),
      e,
      path,
      type_told(want, c)
    )
    if given != nil and given.word != nil
      {
        word: given.word,
        types: yuketsu::utsusu::self_types(
          c.o,
          given,
          yuketsu::utsusu::targs_types(c.o, told_env(env, c), e)
        )
      }
    end
  end
end

@doc """
worded: a call of a function by its word: one of the machine's is answered here, any other is cast.
"""
def worded(word, args, types, env, want, c)
  full = resaid(word, c)
  d = get(
    yuketsu::utsusu::tables(c.o, :fns),
    yuketsu::utsusu::meant(c.o, full, length(args))
  )
  if pair_value(full, OPENED) != nil
    of_file(pair_value(full, OPENED), args, env, c)
  elsif d != nil and d.body != nil and d.body.k == :intrinsic
    machine(d, args, env, c)
  else
    called_own(asked_for(full, args, types, env, want, c), env, c)
  end
end

@doc """
BUILT_FOR: the system a cast program is built for, as Blood names it, and its number there.
"""
BUILT_FOR = ["Linux", 0]

@doc """
machine: a word Blood leaves to the machine, as the word that answers the same here.
"""
def machine(d, args, env, c)
  word = d.body.name
  if word == "now_ns"
    at = fresh_name(c, "now")
    {
      pre: [[sym("let"), sym(at), sym("Int"), call("kiban/clock", [])]],
      n: sym(at),
      t: :whole
    }
  elsif word == "target_os_enum"
    low({k: :variant, n: BUILT_FOR[0]}, env, metal(d.ret, c), c)
  elsif word == "target_os"
    plain(BUILT_FOR[1], :byte)
  elsif starts_with?(word, "simd_") or
      contains?(word, "rotate_") and lanes?(metal(first(d.params).type, c))
    bundled(d, word, args, env, c)
  elsif pair_value(word, WRAPPED) != nil or
      member?(word, %w[rotate_left rotate_right])
    method_of(
      {f: {k: :field, o: first(args), n: word}, args: rest(args)},
      env,
      nil,
      c
    )
  else
    machined(d, word, args, env, c)
  end
end

def machined(d, word, args, env, c)
  load = pair_value(word, LOADS)
  bits = pair_value(word, TOLD)
  kinds = map((p) -> metal(p.type, c), d.params)
  if load.nil? and bits.nil? and word != "mul_hi" or any?(lent?, d.params)
    unsteeled("the machine's word #{d.ns}.#{d.name}")
  end
  given = in_turn(
    map(
      fn(i)
        v = low(args[i], env, kinds[i], c)
        if load != nil and i == 1
          as_whole(v)
        else
          v
        end
      end,
      range(length(args))
    ),
    c
  )
  pre = flat_map(given, (v) -> v.pre)
  nodes = map((v) -> v.n, given)
  kind = kinds[0]
  if load != nil
    {
      pre:,
      n: call("tsugiki/haba/word_at", append(nodes, [load[0]])),
      t: load[1]
    }
  elsif bits != nil
    so = bits(pair_value(kind, SIZES)[0])
    {pre:, n: call(so[0], cons(nodes[0], so[1])), t: kind}
  elsif kind == :whole
    {pre:, n: call("tsugiki/haba/mul_high", nodes), t: :bits}
  else
    {
      pre:,
      n: call(
        "shift_right_logical",
        [call("tsugiki/haba/wrap_mul", nodes), pair_value(kind, SIZES)[0]]
      ),
      t: kind
    }
  end
end

@doc """
BUNDLED: Blood's words for many numbers in one register, each as the word of `tsugiki/taba` that means it, and what it is told before its arguments: the kind of lanes it answers (`:out`) or is given (`:in`), and how many (`:count`).
"""
BUNDLED = [
  ["simd_alignr", ["slid", [:in]]],
  ["simd_compress", ["packed", [:in]]],
  ["simd_fma", ["summed_product", [:in]]],
  ["simd_from_array", ["made", %i[out count]]],
  ["simd_lane", ["lane_at", [:in]]],
  ["simd_load", ["loaded", %i[out count]]],
  ["simd_load_slice", ["part", %i[out count]]],
  ["simd_madd", ["paired", [:out]]],
  ["simd_movemask", ["marks_bits", []]],
  ["simd_popcount", ["bits_set", [:in]]],
  ["simd_reduce_add", ["total", [:in]]],
  ["simd_sdot", ["dotted", [:out]]],
  ["simd_select", ["chosen", [:out]]],
  ["simd_splat", ["splat", %i[out count]]],
  ["simd_swizzle", ["looked_up", []]],
  ["simd_to_array", ["listed", [:in]]],
  ["simd_udot", ["dotted", [:out]]],
  ["simd_usdot", ["dotted", [:out]]],
  ["simd_widen_i8", ["widened", %i[in out]]],
  ["simd_widen_u8", ["widened", %i[in out]]]
]

@doc """
STORED: the two that write a bundle into a list: as bytes, or as numbers of its own kind.
"""
STORED = [%w[simd_store stored], %w[simd_store_slice put_part]]

@doc """
bundled: a word on many numbers at once, as the shared word that means it.
"""
def bundled(d, word, args, env, c)
  kinds = map((p) -> metal(p.type, c), d.params)
  given = in_turn(
    map(
      fn(i)
        if lent?(d.params[i])
          plain(0, :unit)
        else
          v = low(args[i], env, kinds[i], c)
          if kinds[i] == :whole and i > 0
            as_whole(v)
          else
            v
          end
        end
      end,
      range(length(args))
    ),
    c
  )
  pre = flat_map(given, (v) -> v.pre)
  nodes = map((v) -> v.n, given)
  if pair_value(word, STORED) != nil
    place = if args[1].k == :mut
      args[1].e
    else
      args[1]
    end
    {
      pre: append(
        pre,
        laid(
          pair_value(word, STORED),
          kinds[0],
          place,
          nodes[2],
          nodes[0],
          env,
          c
        )
      ),
      n: 0,
      t: :unit
    }
  else
    out = metal(d.ret, c)
    {
      pre:,
      n: bundle_call(word, kinds[0], out, nodes),
      t: if out == :whole
        :bits
      else
        out
      end
    }
  end
end

@doc """
bundle_call: the shared word itself, told what it has to be told first.

    bundle_call("simd_splat", :byte, {lanes: "u8", n: 16}, [7]) #=> [{sym: "tsugiki/taba/splat"}, {str: "u8"}, 16, 7]
    bundle_call("rotate_right", {lanes: "u32", n: 4}, {lanes: "u32", n: 4}, [{sym: "v"}, 7]) #=> [{sym: "tsugiki/taba/turned_by"}, {str: "u32"}, {sym: "v"}, 25]
"""
def bundle_call(word, kind, out, nodes)
  told = pair_value(word, BUNDLED)
  lane = (t) -> {str: t.lanes}
  if told != nil
    call(
      "tsugiki/taba/#{told[0]}",
      append(
        map(
          fn(x)
            if x == :out
              lane(out)
            elsif x == :in
              lane(kind)
            else
              out.n
            end
          end,
          told[1]
        ),
        nodes
      )
    )
  elsif starts_with?(word, "simd_sat_")
    call(
      "tsugiki/taba/lanes",
      append([{str: replace(word, "simd_", "")}, lane(kind), sym("#f")], nodes)
    )
  elsif member?(word, %w[rotate_left rotate_right])
    wide = pair_value(pair_value(kind.lanes, KINDS), SIZES)[0]
    by = nodes[1]
    call(
      "tsugiki/taba/turned_by",
      [
        lane(kind),
        nodes[0],
        if word == "rotate_left"
          by
        elsif integer?(by)
          bit_and(wide - bit_and(by, wide - 1), wide - 1)
        else
          call("-", [wide, call("bit_and", [by, wide - 1])])
        end
      ]
    )
  else
    unsteeled("the machine's word #{word}")
  end
end

@doc """
laid: a bundle written into a list where it stands. A part lent out is its own list, moved along, so the write is held to the part and lands in the list.
"""
def laid(word, kind, place, at, v, env, c)
  loan = lent_out(place)
  window = window_at(place, env)
  if loan != nil
    own = fresh_name(c, "lent")
    held = lent_as(own, loan, env, c)
    append(
      held.steps,
      laid(word, kind, {k: :id, n: own}, at, v, cons(held.line, env), c)
    )
  elsif window != nil
    size = if word == "stored"
      kind.n * floor(pair_value(lane_kind(kind), WIDTHS) / 8)
    else
      kind.n
    end
    cons(
      [
        sym("act"),
        call("kiban/sure", [call("<=", [call("+", [at, size]), window.size])])
      ],
      laid(
        word,
        kind,
        window.place,
        if window.from == 0
          at
        else
          call("+", [window.from, at])
        end,
        v,
        env,
        c
      )
    )
  else
    held = low(place, env, nil, c)
    append(
      held.pre,
      changed(
        place,
        call("tsugiki/taba/#{word}", [{str: kind.lanes}, held.n, at, v]),
        env,
        c
      )
    )
  end
end

@doc """
WIDTHS: how many bits a lane of each kind takes.
"""
WIDTHS = append([[:float, 64]], map((x) -> [x[0], x[1][0]], SIZES))

SPARED = %w[std.Vec.write_spare_u8 std.bytes.Bytes.write_spare]

ZEROED = "std.Vec.write_zeroed_u8"

@doc """
SPARE_TURN: a writer over spare room as Blood's own record, whose list ends where the writing does.
"""
SPARE_TURN = unlines(
  [
    "namespace yuketsu",
    "fn turn() -> u64 {",
    "  let yk_most: u64 = yk_size",
    "  let yk_was: u64 = yk_list.len()",
    "  let yk_own = std.bytes.SpareWriter { data: yk_list, start: yk_was, pos: yk_was, cap: yk_was + yk_most }",
    "  errdefer { yk_list = yk_own.data; yk_list.truncate(yk_was) }",
    "  yk_body",
    "  yk_list = yk_own.data",
    "  yk_own.pos - yk_was",
    "}"
  ]
)

@doc """
ZERO_TURN: a closure over a list of zeros that answers how many of them it filled.
"""
ZERO_TURN = unlines(
  [
    "namespace yuketsu",
    "fn turn() -> u64 {",
    "  let yk_most: u64 = yk_size",
    "  let yk_own: Vec<u8> = [0u8; yk_most]",
    "  let yk_count: u64 = yk_body",
    "  assert yk_count <= yk_most",
    "  yk_list.push_bytes(yk_own[0u64..yk_count])",
    "  yk_count",
    "}"
  ]
)

@doc """
zeroed: bytes a closure fills in a list of zeros, as many as it says added to the list, and none where it fails.
"""
def zeroed(place, rest_of, env, c)
  target = if place.k == :mut
    place.e
  else
    place
  end
  f = rest_of[1]
  if f.k != :closure or
      length(f.params) != 1 or
      holds?(f.body, %i[again return])
    unsteeled("a writer that is no closure written here, or that leaves early")
  end
  written_by(ZERO_TURN, target, first(rest_of), f, env, c)
end

@doc """
spared: bytes written by a closure at the end of a list, no more than it is given room for, answered by how many it wrote. The closure's own name is the list while it runs.
"""
def spared(place, rest_of, env, c)
  target = if place.k == :mut
    place.e
  else
    place
  end
  f = rest_of[1]
  if f.k != :closure or
      length(f.params) != 1 or
      holds?(f.body, %i[again return])
    unsteeled("a writer that is no closure written here, or that leaves early")
  end
  if leaves?(f.body) or handed_on?(f.body, f.params[0].name)
    written_by(SPARE_TURN, target, first(rest_of), f, env, c)
  else
    spared_here(target, first(rest_of), f, env, c)
  end
end

@doc """
handed_on?: whether a name is used for more than to call its words.

    handed_on?({k: :call, f: {k: :id, n: "g"}, args: [{k: :mut, e: {k: :id, n: "w"}}]}, "w") #=> true
    handed_on?({k: :call, f: {k: :field, o: {k: :id, n: "w"}, n: "push"}, args: []}, "w") #=> false
"""
def handed_on?(e, name)
  if list?(e)
    any?((x) -> handed_on?(x, name), e)
  elsif not map?(e)
    false
  elsif e[:k] == :id
    e.n == name
  elsif e[:k] == :call and e.f.k == :field and e.f.o.k == :id
    handed_on?(e.args, name)
  else
    any?((kv) -> handed_on?(second(kv), name), map_entries(e))
  end
end

@doc """
written_by: bytes a closure writes at the end of a list, said in Blood: the turn names the list, the room, what the closure calls its argument, and its body. A failure gives the list its old length back.
"""
def written_by(turn, target, room, f, env, c)
  body = first(filter((it) -> it[:k] == :fn, items(turn))).body
  low(
    filled_in(
      body,
      [
        ["yk_list", target],
        ["yk_size", room],
        ["yk_own", {k: :id, n: f.params[0].name}],
        ["yk_body", f.body]
      ]
    ),
    env,
    :whole,
    c
  )
end

def spared_here(target, room, f, env, c)
  at = in_turn(
    [low(target, env, nil, c), as_whole(low(room, env, :whole, c))],
    c
  )
  w = fresh_name(c, f.params[0].name)
  was = fresh_name(c, "was")
  most = fresh_name(c, "most")
  kind = {list: :byte}
  inner = cons([f.params[0].name, {name: w, t: kind, room: {was:, most:}}], env)
  {
    pre: reduce(
      append,
      [],
      [
        flat_map(at, (v) -> v.pre),
        [
          [sym("let"), sym(w), blue_type(kind), at[0].n],
          [sym("let"), sym(was), sym("Int"), call("count", [sym(w)])],
          [sym("let"), sym(most), sym("Int"), call("+", [sym(was), at[1].n])]
        ],
        chosen(f.body, inner, NOWHERE, c),
        changed(target, sym(w), env, c)
      ]
    ),
    n: call("-", [call("count", [sym(w)]), sym(was)]),
    t: :whole
  }
end

@doc """
leaves?: whether an expression can leave the function it stands in.

    leaves?({k: :block, body: [{k: :return, e: nil}]}) #=> true
    leaves?({k: :block, body: [{k: :num, s: "1"}]}) #=> false
"""
def leaves?(e)
  holds?(e, %i[again ask fail return])
end

@doc """
holds?: whether a form of one of these kinds stands anywhere in an expression.

    holds?([{k: :return, e: nil}], [:fail]) #=> false
"""
def holds?(e, kinds)
  if list?(e)
    any?((x) -> holds?(x, kinds), e)
  elsif map?(e)
    member?(e[:k], kinds) or
      any?((kv) -> holds?(second(kv), kinds), map_entries(e))
  else
    false
  end
end

@doc """
spare_word: what a closure that fills spare room does with it. Past the room it was given is a fault, before anything is written.
"""
def spare_word(own, m, args, env, c)
  w = sym(own.name)
  size = call("count", [w])
  most = sym(own.room.most)
  if m == "push"
    v = low(first(args), env, :byte, c)
    {
      pre: append(
        v.pre,
        [
          [sym("act"), call("kiban/sure", [call("<", [size, most])])],
          [sym("set"), w, call("append", [w, call("list", [v.n])])]
        ]
      ),
      n: 0,
      t: :unit
    }
  elsif m == "push_bytes"
    v = kept_once(low(first(args), env, {list: :byte}, c), c)
    after = call("+", [size, call("count", [v.n])])
    {
      pre: append(
        v.pre,
        [
          [sym("act"), call("kiban/sure", [call("<=", [after, most])])],
          [sym("set"), w, call("append", [w, v.n])]
        ]
      ),
      n: 0,
      t: :unit
    }
  elsif member?(m, %w[copy_within fill])
    [
      one,
      size_of
    ] = map((a) -> kept_once(as_whole(low(a, env, :whole, c)), c), args)
    asked = asked_for(
      resaid("yuketsu.spare_#{m}", c),
      [
        {k: :mut, e: {k: :id, n: "the writer"}},
        typed_as({**one, pre: []}, c),
        typed_as({**size_of, pre: []}, c)
      ],
      [],
      cons(["the writer", own], env),
      :unit,
      c
    )
    {
      pre: reduce(
        append,
        [],
        [
          one.pre,
          size_of.pre,
          [
            [
              sym("act"),
              call(
                "kiban/sure",
                [call("<=", [call("+", [size, size_of.n]), most])]
              )
            ]
          ],
          called_own(asked, cons(["the writer", own], env), c).pre
        ]
      ),
      n: 0,
      t: :unit
    }
  elsif m == "written_len"
    plain(call("-", [size, sym(own.room.was)]), :whole)
  elsif m == "remaining"
    plain(call("-", [most, size]), :whole)
  else
    unsteeled("the word #{m} of spare room")
  end
end

@doc """
told: the Blood type of an expression, asked of the part that lowers Blood for the VM.
"""
def told(e, env, c)
  t = yuketsu::utsusu::low(c.o, told_env(env, c), e, nil)[1]
  if t.nil?
    unsteeled("a #{e.k} whose type nothing says")
  end
  yuketsu::utsusu::sized(t)
end

def told_env(env, c)
  reduce(
    fn(m, kv)
      if get(m, first(kv)).nil?
        assoc(
          m,
          first(kv),
          {s: sym(first(kv)), t: type_told(second(kv).t, c), box: false}
        )
      else
        m
      end
    end,
    {
      "#ns" => c.ns,
      "#vars" => c.vars,
      "#fails" => [],
      "#hops" => cell(false),
      "#leaves" => cell(false),
      "#states" => []
    },
    env
  )
end

NAMED = [
  [:bits, "u64"],
  [:bool, "bool"],
  [:byte, "u8"],
  [:float, "f64"],
  [:i16, "i16"],
  [:i32, "i32"],
  [:i8, "i8"],
  [:int, "i64"],
  [:str, "str"],
  [:u16, "u16"],
  [:u32, "u32"],
  [:unit, "()"],
  [:whole, "u64"]
]

@doc """
type_told: the Blood type a kind was made from.

    type_told({list: :byte}, {}).a[0].n #=> "u8"
"""
def type_told(kind, c)
  if kind.nil?
    nil
  elsif kind == :bytes
    {n: "Vec", a: [{n: "u8", a: []}], bytes: true}
  elsif not map?(kind)
    {n: pair_value(kind, NAMED), a: []}
  elsif kind[:list] != nil
    {n: "Vec", a: [type_told(kind.list, c)]}
  elsif lanes?(kind)
    {n: "simd", a: [{n: kind.lanes, a: []}, {n: to_s(kind.n), a: []}]}
  else
    pair_value(key_of(kind), cell_get(c.shapes)).type
  end
end

@doc """
asked_for: the function a call means, for the types it is called with, put on the list of those to cast, and its arguments in the order of its places.
"""
def asked_for(word, args, types, env, want, c)
  full = yuketsu::utsusu::meant(c.o, word, length(args))
  d = get(yuketsu::utsusu::tables(c.o, :fns), full)
  at = if empty?(d.tparams or [])
    {
      vars: yuketsu::utsusu::self_bound(d, {}, c.o),
      args: yuketsu::utsusu::every_argument(d, full, args)
    }
  else
    yuketsu::utsusu::target(
      c.o,
      told_env(env, c),
      full,
      args,
      types,
      type_told(want, c)
    )
  end
  {f: cast_once(full, d, at.vars, c), args: map(unread, at.args)}
end

@doc """
unread: an argument as it stood before its type was worked out.

    unread({k: :low, was: {k: :low, was: {k: :id, n: "a"}}}) #=> {k: :id, n: "a"}
"""
def unread(a)
  if a.k == :low and a[:was] != nil
    unread(a.was)
  else
    a
  end
end

@doc """
cast_once: a function for one choice of types, by one name of its own however often it is asked for.
"""
def cast_once(full, d, vars, c)
  types = map((p) -> get(vars, p), d.tparams or [])
  if any?((t) -> t.nil?, types)
    unsteeled("the types `#{full}` is called with")
  end
  key = type_key({n: full, a: types})
  held = pair_value(key, cell_get(c.asked))
  if held != nil
    held
  elsif d.body.nil? or d.body.k == :intrinsic
    unsteeled("the machine's word #{full}")
  else
    long = snake(key)
    short = if member?(d.ns, c.own_ns)
      replace(short_name(d, types), ".", "_")
    else
      long
    end
    f = {
      **d,
      was: d.name,
      key:,
      name: free_name(short, long, names_taken(c)),
      vars:
    }
    cell_put(c.asked, append(cell_get(c.asked), [[key, f]]))
    f
  end
end

def short_name(d, types)
  if empty?(types)
    d.name
  else
    "#{d.name}_#{join(map((t) -> snake(short_key(t)), types), "_")}"
  end
end

def seen_from(f, c)
  {**c, ns: f.ns, vars: f.vars}
end

def param_kind(f, p, c)
  metal_at(p.type, "#{f.name}/#{p.name}", seen_from(f, c))
end

def answer_kind(f, c)
  if may_fail?(f, c)
    kind_named(fail_shape(f, c))
  else
    value_kind(f, c)
  end
end

@doc """
value_kind: what a function answers where it does not fail.
"""
def value_kind(f, c)
  if may_fail?(f, c)
    way = fail_way(f, "ok", c)
    if empty?(way.parts)
      :unit
    else
      part_kind(way.key, way.parts[0], c)
    end
  elsif f.ret.nil?
    :unit
  else
    metal_at(f.ret, "#{f.name}#", seen_from(f, c))
  end
end

@doc """
value_place: what met calls the answer of a function.
"""
def value_place(f, c)
  if may_fail?(f, c)
    ".#{fail_shape(f, c).key}.it"
  else
    "#{f.name}#"
  end
end

@doc """
of_file: a question to a file or to bytes, or a change to either, worked out where it stands and its answer kept under a name.
"""
def of_file(word, args, env, c)
  parts = in_turn(
    map(
      fn(i)
        v = low(args[i], env, word.takes[i], c)
        if word.takes[i] == :whole
          as_whole(v)
        else
          v
        end
      end,
      range(length(args))
    ),
    c
  )
  told = if word[:kind] != nil
    [{str: word.kind}]
  else
    []
  end
  at = fresh_name(
    c,
    if empty?(told)
      "file"
    else
      "held"
    end
  )
  {
    pre: append(
      flat_map(parts, (a) -> a.pre),
      [
        [
          sym("let"),
          sym(at),
          blue_type(word.t),
          call(word.word, append(told, map((a) -> a.n, parts)))
        ]
      ]
    ),
    n: sym(at),
    t: word.t
  }
end

@doc """
filled: a list of one value said n times. A call works out n first, and `[x; n]` works out x first.
"""
def filled(x, count, env, asked, count_first, c)
  n0 = as_whole(
    if map?(count)
      low(count, env, :whole, c)
    else
      plain(count, :whole)
    end
  )
  v0 = low(x, env, asked, c)
  held = if count_first
    in_turn([n0, v0], c)
  else
    reverse(in_turn([v0, n0], c))
  end
  n = held[0]
  v = held[1]
  {
    pre: if count_first
      both(n.pre, v.pre)
    else
      both(v.pre, n.pre)
    end,
    n: call("map", [[sym("lambda"), [sym("_i")], v.n], call("range", [n.n])]),
    t: {
      list: if v.t == :bits
        :bits
      else
        asked or v.t
      end
    }
  }
end

@doc """
LENT: the methods that lend a list, or a part of it, to be changed where it is.
"""
LENT = %w[slice_mut slice_u8_mut view_of_mut]

LENT_BY_NAME = %w[std.buf.slice_mut std.buf.slice_u8_mut vec_slice_mut_raw]

def window_at(place, env)
  own = if place.k == :id
    local(env, place.n)
  end
  if own != nil
    own[:window]
  end
end

@doc """
layer_name: the layer a program is given, whether or not it says which service the layer answers.

    layer_name({k: :set, op: "=", l: {k: :id, n: "Tasks"}, r: {k: :id, n: "Pool"}}) #=> "Pool"
"""
def layer_name(l)
  if l.k == :set
    path_name(l.r)
  else
    path_name(l)
  end
end

@doc """
in_turns: the parts of a list handed one after another to a closure written here, as the statements that do it. Blood runs them side by side; no part touches another and the closure changes nothing else, so the answer is the same.
"""
def in_turns(e)
  [xs, row, f] = e.args
  place = if xs.k == :mut
    xs.e
  else
    xs
  end
  if f.k != :closure or length(f.params) != 2 or leaves?(f.body)
    unsteeled("parts for what is no closure written here, or that leaves early")
  end
  [at, part] = map((p) -> p.name, f.params)
  said = items(
    unlines(
      [
        "fn in_turns() {",
        "  let par_row: u64 = par_given",
        "  assert par_row > 0u64",
        "  let par_all = par_place",
        "  let par_size: u64 = par_all.len()",
        "  let par_at: u64 = 0u64",
        "  while par_at * par_row < par_size {",
        "    let #{at}: u64 = par_at",
        "    let #{part} = par_all.slice_mut(par_at * par_row, if par_size - par_at * par_row < par_row { par_size } else { (par_at + 1u64) * par_row })",
        "    par_body",
        "    par_at = par_at + 1u64",
        "  }",
        "}"
      ]
    )
  )
  lent = lending(place) != nil
  steps = filter(
    (x) -> lent or x.k != :let or x.pattern.n != "par_all",
    first(said).body.body
  )
  filled_in(
    steps,
    append(
      [["par_given", row], ["par_place", place], ["par_body", f.body]],
      if lent
        []
      else
        [["par_all", place]]
      end
    )
  )
end

@doc """
filled_in: a form with each name that stands for another form replaced by it.

    filled_in([{k: :id, n: "x"}], [["x", {k: :num, s: "1"}]]) #=> [{k: :num, s: "1"}]
"""
def filled_in(e, forms)
  if list?(e)
    map((x) -> filled_in(x, forms), e)
  elsif map?(e) and e[:k] == :id and pair_value(e.n, forms) != nil
    pair_value(e.n, forms)
  elsif map?(e)
    kvs = map_entries(e)
    zipmap(map(first, kvs), map((kv) -> filled_in(second(kv), forms), kvs))
  else
    e
  end
end

@doc """
lending: the list a form lends to be changed, and from where to where, or nil. Blood lets no one else touch the list while the loan lasts, so a part lent is the list itself, moved along.

    lending({k: :call, f: {k: :field, n: "view_of_mut", o: {k: :id, n: "v"}}, args: []}) #=> {place: {k: :id, n: "v"}, ends: []}
    lending({k: :id, n: "v"}) #=> nil
"""
def lending(e)
  if e.k == :call and member?(path_name(e.f), LENT_BY_NAME)
    {place: first(e.args).e, ends: rest(e.args)}
  elsif e.k == :call and e.f.k == :field and member?(e.f.n, LENT)
    {place: e.f.o, ends: e.args or []}
  end
end

@doc """
lent_out: what a form handed over with `mut` lends: a loan of its own, or the part a range names.

    lent_out({k: :index, o: {k: :id, n: "v"}, i: {k: :range, l: {k: :num, s: "1"}, r: {k: :num, s: "3"}}}) #=> {place: {k: :id, n: "v"}, ends: [{k: :num, s: "1"}, {k: :num, s: "3"}]}
"""
def lent_out(e)
  if e.k != :index or e.i.k != :range
    lending(e)
  elsif all_of?(e.i, e.o)
    {place: e.o, ends: []}
  else
    if e.i[:closed] == true
      unsteeled("a part lent to its last item")
    end
    {
      place: e.o,
      ends: [
        e.i.l or {k: :num, s: "0"},
        e.i.r or {k: :call, f: {k: :field, o: e.o, n: "len"}, args: []}
      ]
    }
  end
end

@doc """
lent_as: a name for what a form lends: the steps that hold its two ends to the list, and the name's own line in the env.
"""
def lent_as(name, loan, env, c)
  v = low(loan.place, env, nil, c)
  if not listed?(v.t)
    unsteeled("a loan of what is no list")
  end
  all = call("count", [v.n])
  ends = in_turn(map((e) -> as_whole(low(e, env, :whole, c)), loan.ends), c)
  if empty?(ends)
    from = 0
    size = fresh_name(c, "#{name} size")
    steps = [[sym("let"), sym(size), sym("Int"), all]]
  else
    at = fresh_name(c, "#{name} from")
    to = fresh_name(c, "#{name} to")
    size = fresh_name(c, "#{name} size")
    from = sym(at)
    steps = [
      [sym("let"), sym(at), sym("Int"), ends[0].n],
      [sym("let"), sym(to), sym("Int"), ends[1].n],
      [
        sym("act"),
        call(
          "kiban/sure",
          [all_so([call("<=", [sym(at), sym(to)]), call("<=", [sym(to), all])])]
        )
      ],
      [sym("let"), sym(size), sym("Int"), call("-", [sym(to), sym(at)])]
    ]
  end
  {
    steps: append(v.pre, append(flat_map(ends, (x) -> x.pre), steps)),
    line: [
      name,
      {
        name:,
        node: call("retsu/slice", [v.n, from, sym(size)]),
        t: v.t,
        window: {place: loan.place, from:, size: sym(size)}
      }
    ]
  }
end

@doc """
put_back: a list a loan ended as, put where it was lent from.
"""
def put_back(loan, v, env, c)
  item = item_of(v.t) or :byte
  args = [
    {k: :mut, e: loan.place},
    typed_as({pre: [], n: loan.from, t: :whole}, c),
    typed_as(v, c)
  ]
  asked = asked_for(
    resaid("yuketsu.put_back", c),
    args,
    [type_told(item, c)],
    env,
    :unit,
    c
  )
  called_own(asked, env, c).pre
end

@doc """
typed_as: a value already cast, as an argument whose type Blood's own reader is told.
"""
def typed_as(v, c)
  {k: :low, r: [nil, type_told(v.t, c)], was: {k: :known, v:}}
end

@doc """
given_at: a list with one element changed: the board's word, which stops the program past either end as Blood does, or the shared one, which passes over such a place, where the place is known to be there.

    given_at({sym: "xs"}, 2, 7, false) #=> [{sym: "kiban/put_at"}, {sym: "xs"}, 2, 7]
    given_at({sym: "xs"}, [{sym: "kiban/whole"}, {sym: "i"}], 7, false) #=> [{sym: "kiban/put_at"}, {sym: "xs"}, {sym: "i"}, 7]
    given_at({sym: "xs"}, 2, 7, true) #=> [{sym: "retsu/update_at"}, {sym: "xs"}, 2, 7]
"""
def given_at(xs, i, v, there)
  if there
    call("retsu/update_at", [xs, i, v])
  elsif list?(i) and first(i) == {sym: "kiban/whole"}
    call("kiban/put_at", [xs, i[1], v])
  else
    call("kiban/put_at", [xs, i, v])
  end
end

@doc """
changed: a place given a new value, as the step that does it: a name, a field of one, or an item of either.
"""
def changed(place, value, env, c)
  own = if place.k == :id
    local(env, place.n)
  end
  within = if place.k == :index
    window_at(place.o, env)
  end
  if own != nil and own[:window] != nil
    put_back(own.window, {pre: [], n: value, t: own.t}, env, c)
  elsif place.k == :id
    if own.nil?
      unsteeled("a change to #{place.n}")
    end
    [[sym("set"), sym(own.name), value]]
  elsif within != nil
    i = as_whole(low(place.i, env, :whole, c))
    at = {
      k: :known,
      held: true,
      v: {pre: [], n: call("+", [within.from, i.n]), t: :whole}
    }
    both(
      append(
        i.pre,
        [[sym("act"), call("kiban/sure", [call("<", [i.n, within.size])])]]
      ),
      changed({k: :index, o: within.place, i: at}, value, env, c)
    )
  elsif place.k == :field and
      place.n == "items" and
      listed?(low(place.o, env, nil, c).t)
    changed(place.o, value, env, c)
  elsif place.k == :index
    i = as_whole(low(place.i, env, :whole, c))
    o = low(place.o, env, nil, c)
    there = place.i[:held] == true
    now = given_at(o.n, i.n, value, there)
    if place.o.k == :id
      both(i.pre, [[sym("set"), o.n, now]])
    else
      both(both(o.pre, i.pre), changed(place.o, now, env, c))
    end
  elsif place.k == :field
    o = low(place.o, env, nil, c)
    fields = pair_value(o.t.rec, cell_get(c.shapes)).fields
    given = map(
      fn(f)
        [
          f.name,
          if f.name == part_name(place.n)
            value
          else
            [sym("blue-field"), o.n, {kw: f.name}]
          end
        ]
      end,
      fields
    )
    both(o.pre, changed(place.o, record_node(o.t.rec, given, c), env, c))
  else
    unsteeled("a change to a #{place.k}")
  end
end

def grown(place, e, env, c)
  at = low(place, env, nil, c)
  v = low(e, env, nil, c)
  {
    pre: both(
      both(at.pre, v.pre),
      changed(place, call("concat", [at.n, as_text(v)]), env, c)
    ),
    n: 0,
    t: :unit
  }
end

@doc """
of_size: a number's type by how many bits it has, where Blood lets the machine say.

    map(of_size, %w[usize isize u8]) #=> ["u64", "i64", "u8"]
"""
def of_size(name)
  if name == "usize"
    "u64"
  elsif name == "isize"
    "i64"
  else
    name
  end
end

def turned_to(m)
  if starts_with?(m, "to_")
    kind = pair_value(substring(m, 3, length(m)), KINDS)
    if kind != :float
      kind
    end
  end
end

@doc """
turned: a number of one kind as another. What the first can already hold of the second is not asked.

    turned({sym: "n"}, :byte, :u32) #=> {sym: "n"}
    turned({sym: "n"}, :int, :whole) #=> [{sym: "kiban/whole"}, {sym: "n"}]
"""
def turned(n, from, to)
  if holds_all?(from, to)
    n
  elsif from == :bits and to == :int
    within(n, :whole, nil)
  else
    within(n, to, nil)
  end
end

@doc """
holds_all?: whether every number of one kind is a number of the other as it stands.

    map((k) -> holds_all?(k, :int), %i[byte whole bits]) #=> [true, true, false]
"""
def holds_all?(from, to)
  a = pair_value(from, ENDS)
  b = pair_value(to, ENDS)
  if a != nil and b != nil
    a[0] >= b[0] and a[1] <= b[1]
  elsif a != nil
    to == :int or a[0] >= 0
  else
    from == to or from == :whole and to == :int
  end
end

@doc """
turned_round: a number of one kind as another where what does not fit comes round again, so nothing is ever refused: its low places are kept.

    turned_round({sym: "n"}, :whole, :byte).n #=> [{sym: "tsugiki/haba/fit"}, 8, {sym: "#f"}, {sym: "n"}]
    turned_round({sym: "n"}, :int, :whole) #=> {n: {sym: "n"}, t: :bits}
"""
def turned_round(n, from, to)
  if holds_all?(from, to)
    {n:, t: to}
  elsif to == :int
    {n:, t: :int}
  elsif to == :whole
    {n:, t: :bits}
  else
    {n: sized_call("fit", to, [n]), t: to}
  end
end

PUSHED = [["push_byte", :byte], ["push_i64", :int], ["push_u64", :whole]]

def listed?(kind)
  kind == :bytes or map?(kind) and kind[:list] != nil
end

@doc """
pointed?: whether a value is one of the program's own types, whose `clone` may be a function of its own.
"""
def pointed?(kind)
  map?(kind) and key_of(kind) != nil
end

def method(e, env, want, c)
  own = if e.f.o.k == :id
    local(env, e.f.o.n)
  end
  if own != nil and own[:room] != nil
    spare_word(own, e.f.n, e.args or [], env, c)
  elsif member?(e.f.n, %w[write_spare write_spare_u8])
    spared(e.f.o, e.args, env, c)
  elsif e.f.n == "write_zeroed_u8"
    zeroed(e.f.o, e.args, env, c)
  else
    method_of(e, env, want, c)
  end
end

def method_of(e, env, want, c)
  m = e.f.n
  o = low(e.f.o, env, nil, c)
  args = e.args or []
  if e.f.o.k == :field and
      e.f.o.n == "items" and
      listed?(o.t) and
      pair_value("std.buf.#{m}", RESAID) != nil
    me = if member?(m, %w[get len slice slice_u8])
      e.f.o
    else
      {k: :mut, e: e.f.o}
    end
    worded(
      "std.buf.#{m}",
      cons(me, args),
      if member?(m, %w[copy_from_str slice_u8])
        []
      else
        [type_told(item_of(o.t) or :byte, c)]
      end,
      env,
      want,
      c
    )
  elsif m == "len" and map?(o.t) and o.t[:list] != nil or
      m == "len" and o.t == :bytes
    {**o, n: call("count", [o.n]), t: :whole}
  elsif m == "len" and o.t == :str
    {**o, n: call("count", [call("text_bytes", [o.n])]), t: :whole}
  elsif m == "sqrt" and o.t == :float
    {**o, n: call("sqrt", [o.n])}
  elsif pair_value(m, WRAPPED) != nil and member?(o.t, INTS)
    sides = in_turn([o, low(first(args), env, o.t, c)], c)
    {
      **wrapped(pair_value(m, WRAPPED), sides[0], sides[1]),
      pre: both(sides[0].pre, sides[1].pre)
    }
  elsif member?(m, %w[rotate_left rotate_right]) and
      member?(o.t, %i[bits byte u16 u32 whole])
    sides = in_turn([o, as_whole(low(first(args), env, :whole, c))], c)
    left = if m == "rotate_left"
      "#t"
    else
      "#f"
    end
    {
      pre: both(sides[0].pre, sides[1].pre),
      n: call(
        "tsugiki/haba/turned",
        [pair_value(o.t, SIZES)[0], sym(left), sides[0].n, sides[1].n]
      ),
      t: if o.t == :whole
        :bits
      else
        o.t
      end
    }
  elsif m == "abs" and o.t == :float
    bare = call(
      "bit_and",
      [call("tsugiki/haba/bits_of", [o.n]), 9_223_372_036_854_775_807]
    )
    {**o, n: call("tsugiki/haba/of_bits", [bare])}
  elsif m == "to_bits" and o.t == :float
    {**o, n: call("tsugiki/haba/bits_of", [o.n]), t: :bits}
  elsif turned_to(m) != nil and o.t == :float
    {
      **o,
      n: call(
        "tsugiki/haba/converted",
        [{str: "f64"}, {str: of_size(substring(m, 3, length(m)))}, o.n]
      ),
      t: if turned_to(m) == :whole
        :bits
      else
        turned_to(m)
      end
    }
  elsif m == "to_f64" and o.t != :bits and member?(o.t, INTS)
    {**o, n: call("*", [{flt: 1.0}, o.n]), t: :float, as: o.n}
  elsif turned_to(m) != nil and member?(o.t, INTS)
    to = turned_to(m)
    if o.t == :bits and to == :whole
      o
    elsif c[:wraps] == true
      {**o, **turned_round(o.n, o.t, to)}
    else
      {**o, n: turned(o.n, o.t, to), t: to}
    end
  elsif m == "view_of" and
      (o.t == :bytes or o.t == :str or map?(o.t) and o.t[:list] != nil)
    o
  elsif m == "push" and map?(o.t) and o.t[:list] != nil
    v = met(low(first(args), env, o.t.list, c), o.t.list, "[]", c)
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("append", [o.n, call("list", [v.n])]), env, c)
      ),
      n: 0,
      t: :unit
    }
  elsif member?(m, %w[push_i64 push_u64]) and o.t == :str
    v = low(first(args), env, pair_value(m, PUSHED), c)
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("concat", [o.n, as_text(v)]), env, c)
      ),
      n: 0,
      t: :unit
    }
  elsif m == "push" and o.t == :str
    grown(e.f.o, first(args), env, c)
  elsif m == "push_f64" and o.t == :str
    v = low(first(args), env, :float, c)
    places = low(second(args), env, :whole, c)
    said = call("tsugiki/shousuu/fixed", [v.n, places.n])
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("concat", [o.n, said]), env, c)
      ),
      n: 0,
      t: :unit
    }
  elsif m == "clone" and empty?(args) and not pointed?(o.t)
    o
  elsif m == "is_empty" and listed?(o.t)
    {**o, n: call("equal?", [call("count", [o.n]), 0]), t: :bool}
  elsif m == "is_empty" and o.t == :str
    {**o, n: call("equal?", [call("length", [o.n]), 0]), t: :bool}
  elsif m == "truncate" and (listed?(o.t) or o.t == :bytes)
    most = as_whole(low(first(args), env, :whole, c))
    sides = in_turn([o, most], c)
    {
      pre: both(
        both(sides[0].pre, sides[1].pre),
        changed(e.f.o, call("retsu/slice", [sides[0].n, 0, sides[1].n]), env, c)
      ),
      n: 0,
      t: :unit
    }
  elsif m == "byte" and o.t == :str
    i = as_whole(low(first(args), env, :whole, c))
    sides = in_turn([o, i], c)
    {
      pre: both(sides[0].pre, sides[1].pre),
      n: call("nth", [sides[1].n, call("text_bytes", [sides[0].n])]),
      t: :byte
    }
  elsif m == "pop" and listed?(o.t)
    size = call("count", [o.n])
    last_at = call("-", [size, 1])
    x = fresh_name(c, "popped")
    {
      pre: both(
        both(
          o.pre,
          [
            choice(
              call("equal?", [size, 0]),
              failed(fault_named("std.NotFound", c), c),
              []
            ),
            [
              sym("let"),
              sym(x),
              blue_type(o.t.list),
              call("nth", [last_at, o.n])
            ]
          ]
        ),
        changed(e.f.o, call("retsu/slice", [o.n, 0, last_at]), env, c)
      ),
      n: sym(x),
      t: o.t.list
    }
  elsif m == "reserve" and (listed?(o.t) or o.t == :bytes)
    spare = as_whole(low(first(args), env, :whole, c))
    {pre: both(o.pre, spare.pre), n: 0, t: :unit}
  elsif member?(m, %w[sort sort_unstable]) and
      listed?(o.t) and
      empty?(args) and
      member?(item_of(o.t), INTS)
    {
      pre: both(o.pre, changed(e.f.o, in_order(o.n, o.t.list), env, c)),
      n: 0,
      t: :unit
    }
  elsif m == "clear" and (listed?(o.t) or o.t == :str)
    none = if o.t == :str
      {str: ""}
    else
      [sym("list")]
    end
    {pre: both(o.pre, changed(e.f.o, none, env, c)), n: 0, t: :unit}
  elsif member?(m, %w[push_byte push_bytes push_i64 push_str push_u64]) and
      (o.t == :bytes or o.t == {list: :byte})
    v = low(first(args), env, pair_value(m, PUSHED), c)
    more = if m == "push_byte"
      [sym("list"), v.n]
    elsif m == "push_bytes"
      v.n
    elsif m == "push_str"
      call("text_bytes", [v.n])
    else
      call("text_bytes", [call("concat", [as_text(v), {str: ""}])])
    end
    {
      pre: both(
        both(o.pre, v.pre),
        changed(e.f.o, call("append", [o.n, more]), env, c)
      ),
      n: 0,
      t: :unit
    }
  else
    found = yuketsu::utsusu::method_fn(c.o, type_told(o.t, c), m)
    f = if found.nil? or itself?(found, c)
      own_word(o.t, m, c)
    else
      found
    end
    d = if f != nil
      get(yuketsu::utsusu::tables(c.o, :fns), f)
    end
    if d.nil?
      unsteeled("the method #{m}")
    end
    me = if length(d.params) > length(args) and lent?(first(d.params))
      {k: :mut, e: e.f.o}
    else
      e.f.o
    end
    worded(
      f,
      cons(me, args),
      yuketsu::utsusu::targs_types(c.o, told_env(env, c), e),
      env,
      want,
      c
    )
  end
end

@doc """
in_order: a list of numbers, the least first. Two equal numbers are one and the same, so any sort is the stable one; a u64 is set in the order of an Int by turning its highest bit, and turned back.
"""
def in_order(xs, kind)
  if kind == :bits
    turned_high(call("junjo/sort", [turned_high(xs)]))
  else
    call("junjo/sort", [xs])
  end
end

def turned_high(xs)
  x = sym("_word")
  call("map", [[sym("lambda"), [x], call("bit_xor", [x, LEAST])], xs])
end

@doc """
own_word: the function a number's own type gives a name, as `std.u64.leading_zeros`, or nil.
"""
def own_word(kind, m, c)
  if member?(kind, INTS) or kind == :float
    yuketsu::utsusu::resolve(
      c.o,
      :fns,
      c.ns,
      "std.#{pair_value(kind, NAMED)}.#{m}"
    )
  else
    find(
      map((s) -> "#{s}.#{m}", yuketsu::utsusu::sources_of(type_told(kind, c))),
      (k) -> not itself?(k, c) and yuketsu::utsusu::holds?(c.o, :fns, k)
    )
  end
end

@doc """
itself?: whether a word is the function being cast. A `Vec` and a part of one are both lists here, so where a `Vec`'s method asks the same of its items, the part's method is meant.

    itself?("std.Vec.sort", {me: {was: "std.Vec.sort"}}) #=> true
    itself?("std.slice.sort", {me: {was: "std.Vec.sort"}}) #=> false
"""
def itself?(word, c)
  c[:me] != nil and c.me[:was] == word
end

def lent?(p)
  to_s(p[:mode]) == "mut"
end

def outs_of(f, c)
  ret = answer_kind(f, c)
  own = if ret == :unit
    []
  else
    [ret]
  end
  append(own, map((p) -> param_kind(f, p, c), filter(lent?, f.params)))
end

@doc """
kind_word: one of blue's types as part of a name.

    kind_word([{sym: "List"}, {sym: "u8"}]) #=> "list_u8"
    kind_word({sym: "%root/vec_u8_or_error"}) #=> "vec_u8_or_error"
"""
def kind_word(ty)
  if list?(ty)
    join(map(kind_word, ty), "_")
  else
    downcase(last(split(ty.sym, "/")))
  end
end

@doc """
outs_named: what a function gives back, each with its name and its type: its answer, then each thing lent to it. An answer is named by its kind, so that a field of one name holds one kind in every record.
"""
def outs_named(f, c)
  lent = map((p) -> own_name(p.name), filter(lent?, f.params))
  outs = outs_of(f, c)
  names = append(
    map(
      (i) -> "answer_#{kind_word(blue_type(outs[i]))}__0",
      range(length(outs) - length(lent))
    ),
    lent
  )
  map((i) -> [names[i], blue_type(outs[i])], range(length(outs)))
end

def answer_type(f, c)
  outs = outs_named(f, c)
  if empty?(outs)
    sym("Int")
  elsif length(outs) == 1
    outs[0][1]
  else
    sym(tuple_name(fun_name(f.name)))
  end
end

@doc """
called_own: a call of the program's own function. What it changed comes back beside its answer, and each is put where it came from.
"""
def called_own(asked, env, c)
  unfailed(asked.f, called_plain(asked, env, c), c)
end

def called_plain(asked, env, c)
  loans = map(
    fn(a)
      if a.k == :mut and lent_out(a.e) != nil
        name = fresh_name(c, "lent")
        {
          **lent_as(name, lent_out(a.e), env, c),
          a: {k: :mut, e: {k: :id, n: name}}
        }
      else
        {steps: [], line: nil, a:}
      end
    end,
    asked.args
  )
  lines = filter((x) -> x != nil, map((x) -> x.line, loans))
  if empty?(lines)
    called_bare(asked, env, c)
  else
    out = called_bare(
      {**asked, args: map((x) -> x.a, loans)},
      append(lines, env),
      c
    )
    {**out, pre: both(flat_map(loans, (x) -> x.steps), out.pre)}
  end
end

def called_bare(asked, env, c)
  f = asked.f
  given = map(
    fn(i)
      a = asked.args[i]
      t = param_kind(f, f.params[i], c)
      v = if a.k == :mut
        low(a.e, env, nil, c)
      elsif a.k == :within
        low({**a, vars: f.vars}, env, t, c)
      else
        low(a, env, t, c)
      end
      met(v, t, "#{f.name}/#{f.params[i].name}", c)
    end,
    range(length(f.params))
  )
  args = in_turn(given, c)
  pre = flat_map(args, (a) -> a.pre)
  node = call(fun_name(f.name), map((a) -> a.n, args))
  outs = outs_of(f, c)
  ret = answer_kind(f, c)
  places = map((a) -> a.e, filter((a) -> a.k == :mut, asked.args))
  if empty?(places)
    if ret == :unit
      {pre: append(pre, [[sym("act"), node]]), n: 0, t: :unit}
    else
      {pre:, n: node, t: ret}
    end
  elsif length(outs) == 1
    {pre: both(pre, changed(places[0], node, env, c)), n: 0, t: :unit}
  else
    x = fresh_name(c, "back")
    named = outs_named(f, c)
    part = (i) -> [sym("blue-field"), sym(x), {kw: named[i][0]}]
    from = length(outs) - length(places)
    {
      pre: append(
        append(pre, [[sym("let"), sym(x), answer_type(f, c), node]]),
        flat_map(
          range(length(places)),
          (i) -> changed(places[i], part(i + from), env, c)
        )
      ),
      n: if from == 0
        0
      else
        part(0)
      end,
      t: ret
    }
  end
end

def answered(f, name, v, c)
  way = fail_way(f, name, c)
  given = if empty?(way.parts)
    []
  else
    [["it", {k: :known, v:}]]
  end
  built(way, given, [], c).n
end

@doc """
unwound: what the `defer`s in reach still owe, the last written first, on a way out to `stop` (:loop, :try, how many to leave waiting, or nil for the whole function). One of them that fails goes on its way, unless a failure is what is leaving, which is the one that counts; an `errdefer` is owed only then.
"""
def unwound(c, stop, fell)
  waits = c[:waits] or []
  if empty?(waits) or first(waits) == stop or length(waits) == stop
    []
  else
    left = {**c, waits: rest(waits)}
    now = first(waits)
    own = if not map?(now) or not fell and now.always == false
      []
    elsif fell
      chosen(now.e, now.env, NOWHERE, {**left, waits: [], catcher: (_f) -> []})
    else
      chosen(now.e, now.env, NOWHERE, left)
    end
    append(own, unwound(left, stop, fell))
  end
end

@doc """
owing: a sink that first pays what waits up to `stop`, its answer worked out before.
"""
def owing(sink, c, stop)
  give = sink.give
  {
    **sink,
    give: fn(n)
      if sink.want.nil? or sink.want == :unit
        append(unwound(c, stop, false), give(n))
      else
        x = fresh_name(c, "answer")
        append(
          cons(
            [sym("let"), sym(x), blue_type(sink.want), n],
            unwound(c, stop, false)
          ),
          give(sym(x))
        )
      end
    end
  }
end

def waiting(c, what)
  {**c, waits: cons(what, c[:waits] or [])}
end

@doc """
failed: a failure, from where it happens to what hears it: the nearest `catch` around it, or the function's own answer. fault is the value that failed.
"""
def failed(fault, c)
  if c[:catcher] != nil
    catcher = c.catcher
    append(unwound(c, :try, true), catcher(fault))
  elsif c[:me].nil?
    unsteeled("a failure outside a function")
  else
    cell_put(c.found, cons("#{c.me.key}!", cell_get(c.found)))
    if may_fail?(c.me, c)
      up = c.give_up
      append(
        unwound(c, nil, true),
        up(answered(c.me, key_of(fault.t), fault, c))
      )
    else
      []
    end
  end
end

@doc """
unfailed: the answer of a call, its failures sent on their way first.
"""
def unfailed(f, v, c)
  if not may_fail?(f, c) and empty?(failures_of(f, c))
    v
  elsif not may_fail?(f, c)
    if c[:me] != nil and c[:catcher].nil?
      cell_put(c.edges, cons([f.key, c.me.key], cell_get(c.edges)))
    end
    {**v, sent: true}
  else
    so = held_still(v, c)
    shape = fail_shape(f, c)
    names = map((w) -> w.name, ways_of(shape))
    fault = fn(name)
      way = fail_way(f, name, c)
      kind = metal(find(failures_of(f, c), (t) -> type_key(t) == name), c)
      failed(
        {
          pre: [],
          n: if empty?(way.parts)
            built({**way_whole(kind, c)}, [], [], c).n
          else
            [sym("blue-field"), so.n, {kw: slot_of(way.parts[0])}]
          end,
          t: kind
        },
        c
      )
    end
    bad = rest(names)
    sent = reduce(
      fn(left, name)
        [choice(all_so(is_way(fail_way(f, name, c), so.n)), fault(name), left)]
      end,
      fault(last(bad)),
      drop(1, reverse(bad))
    )
    ok = fail_way(f, "ok", c)
    {
      pre: append(so.pre, [choice(all_so(is_way(ok, so.n)), [], sent)]),
      n: if empty?(ok.parts)
        0
      else
        [sym("blue-field"), so.n, {kw: slot_of(ok.parts[0])}]
      end,
      t: value_kind(f, c),
      sent: true
    }
  end
end

def way_whole(kind, c)
  shape = pair_value(key_of(kind), cell_get(c.shapes))
  {key: shape.key, shape:, at: nil, kind:, parts: shape[:fields] or []}
end

@doc """
failing: `fail`: a value of one of the types the function can fail with. A variant written with no type is of the one that has it.
"""
def failing(e, env, c)
  want = if e.k == :variant or
      e.k == :call and e.f.k == :variant or
      e.k == :make and e.of.k == :variant
    name = if e.k == :variant
      e.n
    elsif e.k == :call
      e.f.n
    else
      e.of.n
    end
    find(
      map((t) -> metal(t, c), failures_of(c.me, c)),
      fn(kind)
        any?(
          (w) -> w.name == name,
          ways_of(pair_value(key_of(kind), cell_get(c.shapes)))
        )
      end
    )
  end
  v = held_still(low(e, env, want, c), c)
  both(v.pre, failed({**v, pre: []}, c))
end

@doc """
fitting: the part of a pattern a failure of this kind can fit, or nil.
"""
def fitting(p, kind, c)
  if p.k == :paren
    fitting(p.e, kind, c)
  elsif p.k == :bin and p.op == "|"
    l = fitting(p.l, kind, c)
    r = fitting(p.r, kind, c)
    if l != nil and r != nil
      {**p, l:, r:}
    else
      l or r
    end
  elsif member?(p.k, %i[call field make variant])
    way = way_at(
      if p.k == :call
        p.f
      elsif p.k == :make
        p.of
      else
        p
      end,
      kind,
      c
    )
    if way != nil and way.key == key_of(kind)
      p
    end
  elsif p.k == :id and read_as(p, kind, c).k != :id
    fitting(read_as(p, kind, c), kind, c)
  else
    p
  end
end

@doc """
heard: a `try` any of whose calls can fail. The body leaves its block at the first failure, with that failure in a name of its own kind, and the arms come after; where nothing fails the arms are passed by.
"""
def heard(e, env, sink, c)
  inside = fresh_name(c, "try")
  past = fresh_name(c, "past")
  which = fresh_name(c, "which")
  kinds = cell([])
  catcher = fn(fault)
    key = key_of(fault.t)
    if pair_value(key, cell_get(kinds)).nil?
      cell_put(
        kinds,
        append(
          cell_get(kinds),
          [[key, {name: fresh_name(c, "fault"), t: fault.t}]]
        )
      )
    end
    all = cell_get(kinds)
    at = find(range(length(all)), (i) -> first(all[i]) == key)
    [
      [sym("set"), sym(which), at],
      [sym("set"), sym(second(all[at]).name), fault.n],
      [sym("leave"), sym(inside)]
    ]
  end
  body = chosen(e.body, env, sink, waiting({**c, catcher:}, :try))
  all = map(second, cell_get(kinds))
  if empty?(all)
    body
  else
    way = fn(k)
      arms = filter(
        (a) -> a.pattern != nil,
        map((a) -> {**a, pattern: fitting(a.pattern, k.t, c)}, e.arms)
      )
      fault = {pre: [], n: sym(k.name), t: k.t}
      if empty?(arms)
        failed(fault, c)
      else
        armed(arms, fault, env, sink, {**c, again: fault})
      end
    end
    arms = reduce(
      (left, i) -> [choice(call("equal?", [sym(which), i]), way(all[i]), left)],
      way(last(all)),
      reverse(range(length(all) - 1))
    )
    lets = map(
      fn(k)
        [
          sym("let"),
          sym(k.name),
          blue_type(k.t),
          nothing_of(blue_type(k.t), cell_get(c.records))
        ]
      end,
      all
    )
    append(
      cons([sym("let"), sym(which), sym("Int"), 0], lets),
      [
        append(
          [sym("block"), sym(past)],
          cons(
            append(
              [sym("block"), sym(inside)],
              append(body, [[sym("leave"), sym(past)]])
            ),
            arms
          )
        )
      ]
    )
  end
end

@doc """
fault_named: a library's own failure, by its name. Its parts are not known here, so each is a number below nothing and the failure is `vague`: an arm that reads a part refuses.
"""
def fault_named(name, c)
  kind = metal({n: name, a: []}, c)
  way = way_whole(kind, c)
  given = map(
    fn(q)
      [q.name, {k: :known, v: {pre: [], n: -1, t: part_kind(way.key, q, c)}}]
    end,
    way.parts
  )
  {pre: [], n: built(way, given, [], c).n, t: kind, vague: true}
end

@doc """
fallen: a library word that answers a number below nothing for each failure, each sent on its way.
"""
def fallen(word, e, env, c)
  args = in_turn(map((a) -> low(a, env, nil, c), e.args), c)
  x = fresh_name(c, "tried")
  sent = flat_map(
    word.faults,
    fn(p)
      [
        choice(
          call("equal?", [sym(x), second(p)]),
          failed(fault_named(first(p), c), c),
          []
        )
      ]
    end
  )
  {
    pre: append(
      flat_map(args, (a) -> a.pre),
      cons(
        [
          sym("let"),
          sym(x),
          blue_type(word.t),
          call(word.word, map((a) -> a.n, args))
        ],
        sent
      )
    ),
    n: sym(x),
    t: word.t
  }
end

@doc """
touched: the names these statements may give a new value, as Blood wrote them.
"""
def touched(x)
  if list?(x)
    flat_map(x, touched)
  elsif map?(x)
    own = if x[:k] == :set
      [root_of(x.l)]
    elsif x[:k] == :mut
      [root_of(x.e)]
    elsif x[:k] == :call and x.f.k == :field and writes?(x.f.n)
      [root_of(x.f)]
    else
      []
    end
    append(own, flat_map(map_entries(x), (kv) -> touched(second(kv))))
  else
    []
  end
end

def writes?(m)
  starts_with?(m, "push") or starts_with?(m, "write_spare")
end

def root_of(p)
  if p.k == :id
    p.n
  elsif member?(p.k, %i[field index])
    root_of(p.o)
  end
end

def looped(asked, next, body)
  turn = append([sym("while"), asked], body)
  if empty?(next)
    turn
  else
    append([sym("while"), asked, cons(sym("next"), next)], body)
  end
end

NOWHERE = {want: :unit, give: (_) -> []}

@doc """
statement: one statement as steps, and the names in reach after it.
"""
def statement(s, env, c)
  k = s.k
  if k == :let and s.pattern.k != :id
    v = held_still(
      low(
        s.value,
        env,
        if s[:type] != nil
          metal(s.type, c)
        end,
        c
      ),
      c
    )
    asked = fits(s.pattern, v.n, v.t, c)
    so = bound(asked.binds, env, c)
    other = if s[:other] != nil
      [choice(all_so(asked.conds), [], block(s.other.body, env, NOWHERE, c))]
    elsif asked.conds != []
      unsteeled("a `let` that may not fit")
    else
      []
    end
    {steps: append(append(v.pre, other), so.lets), env: so.env}
  elsif k == :let and lending(s.value) != nil
    so = lent_as(s.pattern.n, lending(s.value), env, c)
    {steps: so.steps, env: cons(so.line, env)}
  elsif k == :let
    t = metal_at(s[:type], "#{c.me.name}/#{s.pattern.n}", c)
    own = fresh_name(c, s.pattern.n)
    if chooses?(s.value) or defaulting?(s.value)
      t = t or choice_type(s.value, env, c)
      ty = blue_type(t)
      {
        steps: cons(
          [sym("let"), sym(own), ty, nothing_of(ty, cell_get(c.records))],
          chosen(
            s.value,
            env,
            {
              want: t,
              give: (n) -> [[sym("set"), sym(own), n]],
              at: "#{c.me.name}/#{s.pattern.n}"
            },
            c
          )
        ),
        env: cons([s.pattern.n, {name: own, t:}], env)
      }
    else
      v = met(low(s.value, env, t, c), t, "#{c.me.name}/#{s.pattern.n}", c)
      held_as = t or v.t
      {
        steps: append(v.pre, [[sym("let"), sym(own), blue_type(held_as), v.n]]),
        env: cons([s.pattern.n, {name: own, t: held_as}], env)
      }
    end
  elsif k == :set
    {steps: assigned(s, env, c), env:}
  elsif k == :return
    {steps: returned(s[:e], env, c), env:}
  elsif k == :assert
    so = low(s.e, env, :bool, c)
    {steps: append(so.pre, [[sym("act"), call("kiban/sure", [so.n])]]), env:}
  elsif k == :break and s[:e] != nil
    if c[:leaving].nil?
      unsteeled("a `break` with a value where nothing takes it")
    end
    {
      steps: append(
        chosen(s.e, env, c.leaving, c),
        append(unwound(c, :loop, false), [[sym("break")]])
      ),
      env:
    }
  elsif member?(k, %i[break continue])
    {
      steps: append(
        turned_on(s[:args] or [], env, c),
        append(unwound(c, :loop, false), [[sym(to_s(k))]])
      ),
      env:
    }
  elsif k == :while
    asked = asked_of(s.c, env, c)
    so = bound(asked.binds, env, c)
    body = both(
      so.lets,
      block(s.body.body, so.env, NOWHERE, waiting({**c, leaving: nil}, :loop))
    )
    {
      steps: if empty?(asked.pre)
        [looped(asked.n, [], body)]
      else
        [
          looped(
            sym("#t"),
            [],
            append(
              append(asked.pre, [choice(asked.n, [], [[sym("break")]])]),
              body
            )
          )
        ]
      end,
      env:
    }
  elsif k == :loop
    {steps: endless(s, env, {**c, leaving: nil}), env:}
  elsif k == :for
    {steps: counted(s, env, NOWHERE, c), env:}
  else
    {steps: chosen(s, env, NOWHERE, c), env:}
  end
end

@doc """
place_key: what met calls a place.
"""
def place_key(place, env, c)
  if place.k == :id
    "#{c.me.name}/#{place.n}"
  elsif place.k == :field
    ".#{low(place.o, env, nil, c).t[:rec]}.#{place.n}"
  else
    "[]"
  end
end

def assigned(s, env, c)
  at = place_key(s.l, env, c)
  spots = map((i) -> as_whole(low(i, env, :whole, c)), indexes_of(s.l))
  n = length(spots)
  if s.op == "="
    t = kind_of(s.l, env, c)
    v = met(low(s.r, env, t, c), t, at, c)
    vs = in_turn(append(spots, [v]), c)
    both(
      flat_map(vs, (x) -> x.pre),
      changed(placed_at(s.l, take(n, vs)), vs[n].n, env, c)
    )
  else
    old = low(placed_at(s.l, map((x) -> {**x, pre: []}, spots)), env, nil, c)
    v = low(s.r, env, beside(kind_of(s.r, env, c), old.t), c)
    vs = in_turn(append(spots, [old, v]), c)
    op = substring(s.op, 0, length(s.op) - 1)
    new = met(worked(op, vs[n], vs[n + 1], c), old.t, at, c)
    both(
      flat_map(vs, (x) -> x.pre),
      changed(placed_at(s.l, take(n, vs)), new.n, env, c)
    )
  end
end

@doc """
indexes_of: the indexes written in a place, from its root out.

    indexes_of({k: :index, o: {k: :id, n: "a"}, i: {k: :id, n: "b"}}) #=> [{k: :id, n: "b"}]
"""
def indexes_of(place)
  if place.k == :index
    append(indexes_of(place.o), [place.i])
  elsif place.k == :field
    indexes_of(place.o)
  else
    []
  end
end

@doc """
placed_at: a place with its indexes already worked out.
"""
def placed_at(place, spots)
  if place.k == :index
    {
      **place,
      o: placed_at(place.o, take(length(spots) - 1, spots)),
      i: {k: :known, held: place.i[:held], v: {**last(spots), pre: []}}
    }
  elsif place.k == :field
    {**place, o: placed_at(place.o, spots)}
  else
    place
  end
end

def endless(s, env, c)
  first_at = (q) -> "#{c.me.name}/#{q.name}"
  kept = map(
    fn(q)
      t = metal_at(q[:type], first_at(q), c)
      v = met(low(q.e, env, t, c), t, first_at(q), c)
      {
        name: q.name,
        own: fresh_name(c, q.name),
        t: t or v.t,
        v:,
        at: first_at(q)
      }
    end,
    s[:states] or []
  )
  given = in_turn(map((q) -> q.v, kept), c)
  append(
    append(
      flat_map(given, (v) -> v.pre),
      map(
        (i) -> [sym("let"), sym(kept[i].own), blue_type(kept[i].t), given[i].n],
        range(length(kept))
      )
    ),
    [
      looped(
        sym("#t"),
        [],
        block(
          s.body.body,
          append(map((q) -> [q.name, {name: q.own, t: q.t}], kept), env),
          NOWHERE,
          waiting({**c, turning: kept}, :loop)
        )
      )
    ]
  )
end

@doc """
turned_on: the next turn of a loop that carries values of its own: each worked out from what this turn had, then all of them given at once.
"""
def turned_on(args, env, c)
  kept = c[:turning] or []
  if length(args) > length(kept)
    unsteeled("a `continue` with more than its loop carries")
  end
  news = map(
    fn(i)
      held_still(
        met(low(args[i], env, kept[i].t, c), kept[i].t, kept[i].at, c),
        c
      )
    end,
    range(length(args))
  )
  append(
    flat_map(news, (v) -> v.pre),
    map((i) -> [sym("set"), sym(kept[i].own), news[i].n], range(length(args)))
  )
end

@doc """
loop_valued: a loop whose place takes its answer: what a `break` gives, or its `else`, waits under a name until the loop is over.
"""
def loop_valued(s, env, sink, c)
  if sink.want.nil? and s.k == :loop and sink[:heard] != nil
    endless(s, env, {**c, leaving: sink})
  elsif sink.want.nil?
    unsteeled("the value of a loop where nothing says its type")
  else
    loop_left(s, env, sink, c)
  end
end

def loop_left(s, env, sink, c)
  give = sink.give
  own = fresh_name(c, "left")
  kept = {
    want: sink.want,
    give: (x) -> [[sym("set"), sym(own), x]],
    at: sink[:at]
  }
  ty = blue_type(sink.want)
  turns = if s.k == :loop
    endless(s, env, {**c, leaving: kept})
  else
    counted(s, env, kept, c)
  end
  append(
    cons(
      [sym("let"), sym(own), ty, nothing_of(ty, cell_get(c.records))],
      turns
    ),
    give(sym(own))
  )
end

def valued?(s, sink)
  s.k == :loop and sink.want != :unit and gives?(s.body.body) or
    s.k == :for and sink.want != :unit and s[:other] != nil
end

@doc """
gives?: whether a loop's own `break` gives a value; one of a loop inside it is that loop's.

    gives?([{k: :break, e: {k: :num, s: "1"}}]) #=> true
    gives?([{k: :loop, body: {k: :block, body: [{k: :break, e: {k: :num, s: "1"}}]}}]) #=> false
"""
def gives?(x)
  if list?(x)
    any?(gives?, x)
  elsif map?(x)
    if member?(x[:k], %i[closure for loop while])
      false
    else
      x[:k] == :break and x[:e] != nil or
        any?((kv) -> gives?(second(kv)), map_entries(x))
    end
  else
    false
  end
end

@doc """
counted: a `for` as a counter that goes up: over numbers, or over where the items of a list stand. A turn that leaves early keeps the counter below its end, so an `else` is taken where the end was reached.
"""
def counted(s, env, sink, c)
  loan = if s[:edits] == true
    lent_out(s.source)
  end
  if loan != nil
    name = fresh_name(c, "lent")
    so = lent_as(name, loan, env, c)
    both(
      so.steps,
      counted({**s, source: {k: :id, n: name}}, cons(so.line, env), sink, c)
    )
  elsif s[:edits] == true
    edited(s, env, sink, c)
  elsif s.source.k == :range
    gone_over(s, numbered(s, env, c), env, sink, c)
  else
    gone_over(s, walked(s, env, c), env, sink, c)
  end
end

@doc """
edited: a `for` whose body may give its items new values. The name stands for the place of the item, so a write to it is a write to the list.
"""
def edited(s, env, sink, c)
  if s.pattern.k != :id or named_again?(s.body, s.pattern.n)
    unsteeled("a `for` that changes its items under a name used twice")
  end
  xs = low(s.source, env, nil, c)
  if not listed?(xs.t)
    unsteeled("a `for` over a #{s.source.k}")
  end
  at = fresh_name(c, "at")
  spot = "its place"
  one = {k: :index, o: s.source, i: {k: :id, n: spot, held: true}}
  walk = {
    pre: xs.pre,
    at:,
    from: 0,
    asked: call("<", [sym(at), call("count", [xs.n])]),
    env: cons([spot, {name: at, t: :whole}], env),
    lets: []
  }
  gone_over(
    {**s, body: filled_in(s.body, [[s.pattern.n, one]])},
    walk,
    env,
    sink,
    c
  )
end

@doc """
named_again?: whether a form gives this name to something of its own.

    named_again?([{k: :let, pattern: {k: :id, n: "x"}, value: {k: :num, s: "1"}}], "x") #=> true
    named_again?([{k: :id, n: "x"}], "x") #=> false
"""
def named_again?(x, name)
  if list?(x)
    any?((y) -> named_again?(y, name), x)
  elsif map?(x)
    member?(name, named_in(x[:pattern])) or
      x[:k] == :closure and any?((p) -> p.name == name, x.params) or
      any?((kv) -> named_again?(second(kv), name), map_entries(x))
  else
    false
  end
end

def named_in(pattern)
  if list?(pattern)
    flat_map(pattern, named_in)
  elsif map?(pattern)
    own = if pattern[:k] == :id
      [pattern.n]
    else
      []
    end
    append(own, flat_map(map_entries(pattern), (kv) -> named_in(second(kv))))
  else
    []
  end
end

@doc """
gone_over: the turns of a `for`, once it is known what it walks.
"""
def gone_over(s, walk, env, sink, c)
  at = sym(walk.at)
  turns = looped(
    walk.asked,
    [[sym("set"), at, call("+", [at, 1])]],
    append(
      walk.lets,
      block(
        s.body.body,
        walk.env,
        NOWHERE,
        waiting(
          {
            **c,
            leaving: if sink.want != :unit
              sink
            end
          },
          :loop
        )
      )
    )
  )
  after = if s[:other] != nil
    [choice(walk.asked, [], block(s.other.body, env, sink, c))]
  else
    []
  end
  append(
    append(walk.pre, [[sym("let"), at, sym("Int"), walk.from], turns]),
    after
  )
end

@doc """
numbered: the walk of a `for` over numbers. One whose body gives its name another value counts under a name of its own.
"""
def numbered(s, env, c)
  from = as_whole(low(s.source.l, env, :whole, c))
  to = as_whole(low(s.source.r, env, :whole, c))
  at = fresh_name(c, s.pattern.n)
  steady = s.source.r.k == :num or
    s.source.r.k == :id and not member?(s.source.r.n, c.touched)
  stop = if steady
    {lets: [], n: to.n}
  else
    x = fresh_name(c, "stop")
    {lets: [[sym("let"), sym(x), sym("Int"), to.n]], n: sym(x)}
  end
  kind = if s[:type] != nil
    metal(s.type, c)
  elsif member?(kind_of(s.source.r, env, c), [:bits, nil])
    :whole
  else
    kind_of(s.source.r, env, c)
  end
  asked = call(
    if s.source[:closed] == true
      "<="
    else
      "<"
    end,
    [sym(at), stop.n]
  )
  so = if member?(s.pattern.n, touched(s.body.body))
    bound([[s.pattern.n, sym(at), kind]], env, c)
  else
    {env: cons([s.pattern.n, {name: at, t: kind}], env), lets: []}
  end
  {
    pre: append(append(from.pre, to.pre), stop.lets),
    at:,
    from: from.n,
    asked:,
    env: so.env,
    lets: so.lets
  }
end

@doc """
walked: the walk of a `for` over a list, by where its items stand. Blood lets no body change the list it walks, so it is read where it is.
"""
def walked(s, env, c)
  xs = low(s.source, env, nil, c)
  if not listed?(xs.t)
    unsteeled("a `for` over a #{s.source.k}")
  end
  seen = held_still(xs, c)
  at = fresh_name(c, "at")
  item = call("nth", [sym(at), seen.n])
  kind = if xs.t == :bytes
    :byte
  else
    item_of(xs.t)
  end
  one = if s.pattern.k == :id
    {pre: [], n: item}
  else
    held_still({pre: [], n: item, t: kind}, c)
  end
  so = fits(s.pattern, one.n, kind, c)
  if so.conds != []
    unsteeled("a `for` whose pattern may not fit")
  end
  names = bound(so.binds, env, c)
  {
    pre: seen.pre,
    at:,
    from: 0,
    asked: call("<", [sym(at), call("count", [seen.n])]),
    env: names.env,
    lets: append(one.pre, names.lets)
  }
end

@doc """
returned: the answer of the function, with what its `mut` names hold now beside it.
"""
def returned(e, env, c)
  give = if not any?(map?, c[:waits] or [])
    c.give
  else
    owing({want: value_kind(c.me, c), give: c.give}, c, nil).give
  end
  if e.nil?
    give(0)
  else
    chosen(
      e,
      env,
      {want: value_kind(c.me, c), give:, at: value_place(c.me, c)},
      c
    )
  end
end

def block(stmts, env, sink, c)
  if empty?(stmts)
    silent(sink)
  else
    s = first(stmts)
    if s.k == :defer
      later = waiting(c, {e: s.e, env:, always: s.always})
      block(
        rest(stmts),
        env,
        owing(sink, later, length(c[:waits] or [])),
        later
      )
    elsif empty?(rest(stmts)) and
        (
          not member?(s.k, %i[assert for let loop set while]) or
          valued?(s, sink)
        )
      noted(c, () -> chosen(s, env, sink, c), [])
    else
      now = noted(
        c,
        () -> statement(s, env, c),
        {steps: [], env: append(lost_by(s), env)}
      )
      left = if empty?(rest(stmts)) and s.k == :loop
        []
      else
        block(rest(stmts), now.env, sink, c)
      end
      both(now.steps, left)
    end
  end
end

@doc """
noted: what f answers; or, where the program is only being asked what it lacks, a refusal written down and other in its place.
"""
def noted(c, f, other)
  if c[:faults].nil?
    f()
  else
    noting(c, f, other)
  end
end

def noting(c, f, other)
  out = answer_or_why(f)
  if out[:why].nil?
    out.answer
  else
    if not contains?(out.why, LOST)
      at = if c[:me].nil?
        ""
      else
        c.me.key
      end
      cell_put(c.faults, append(cell_get(c.faults), [{at:, why: out.why}]))
    end
    other
  end
end

def answer_or_why(f)
  {answer: f()}
rescue e
  {why: e.message}
end

def lost_by(s)
  if s.k == :let and s.pattern.k == :id
    [[s.pattern.n, {name: LOST, t: :unit}]]
  else
    []
  end
end

@doc """
procedure: a Blood function as one `(steps …)` form.
"""
def procedure(f, c0)
  ret = answer_kind(f, c0)
  muts = filter(lent?, f.params)
  env = map(
    (p) -> [p.name, {name: own_name(p.name), t: param_kind(f, p, c0)}],
    f.params
  )
  give = fn(n)
    own = if ret == :unit
      []
    else
      [n]
    end
    outs = append(own, map((p) -> sym(own_name(p.name)), muts))
    answer = if empty?(outs)
      0
    elsif length(outs) == 1
      outs[0]
    else
      call(tuple_name(fun_name(f.name)), outs)
    end
    [[sym("return"), answer]]
  end
  well = fn(n)
    if may_fail?(f, c0)
      give(answered(f, "ok", {pre: [], n:, t: value_kind(f, c0)}, c0))
    else
      give(n)
    end
  end
  c = {
    **c0,
    ns: f.ns,
    vars: f.vars,
    me: f,
    give: well,
    give_up: give,
    catcher: nil,
    again: nil,
    used: cell(map((p) -> own_name(p.name), f.params)),
    touched: distinct(touched(f.body)),
    wraps: yuketsu::utsusu::wraps?(f),
    waits: []
  }
  append(
    [
      sym("steps"),
      sym(fun_name(f.name)),
      map(
        (p) -> [sym(own_name(p.name)), blue_type(param_kind(f, p, c))],
        f.params
      ),
      answer_type(f, c)
    ],
    block(
      f.body.body,
      env,
      {want: value_kind(f, c), give: well, at: value_place(f, c)},
      c
    )
  )
end

@doc """
shaped: a struct or an enum as this level holds one. An enum whose variants carry nothing is a small number (picks). One that holds itself, of a single full variant and at most one empty one, is a record or nil. Any other is one record: a tag, and slots its variants share, each slot for parts of one type.

    shaped({k: :enum, variants: [{name: "A", fields: []}, {name: "B", fields: []}]}, "E") #=> {picks: ["A", "B"]}
"""
def shaped(item, key)
  if item.k == :struct
    {
      fields: if empty?(item.fields)
        [FILLER]
      else
        item.fields
      end
    }
  else
    full = filter((v) -> length(v[:fields] or []) > 0, item.variants)
    bare = filter((v) -> length(v[:fields] or []) == 0, item.variants)
    if empty?(full)
      {picks: map((v) -> v.name, item.variants)}
    elsif length(full) == 1 and
        length(bare) < 2 and
        any?((f) -> type_key(f.type) == key, full[0].fields)
      {
        fields: full[0].fields,
        full: full[0].name,
        empty: if empty?(bare)
          nil
        else
          bare[0].name
        end
      }
    else
      slotted(item.variants)
    end
  end
end

def slotted(variants)
  ways = map(
    fn(v)
      fields = v[:fields] or []
      keys = map((f) -> type_key(f.type), fields)
      {
        name: v.name,
        parts: map(
          fn(i)
            nth_of = length(filter((k) -> k == keys[i], take(i, keys)))
            {
              name: fields[i].name,
              type: fields[i].type,
              default: fields[i][:default],
              slot: "#{snake(short_key(fields[i].type))}__#{nth_of}"
            }
          end,
          range(length(fields))
        )
      }
    end,
    variants
  )
  slots = distinct(
    map((p) -> {name: p.slot, type: p.type}, flat_map(ways, (w) -> w.parts))
  )
  {fields: cons({name: "tag", type: {n: "i64", a: []}}, slots), ways:}
end

def record_form(shape, c)
  name = shape.name
  append(
    [sym("blue-record"), sym("%root/#{name}"), sym("%root/#{name}?")],
    map(
      fn(f)
        if type_key(f.type) == shape.key
          {kw: f.name}
        else
          [{kw: f.name}, blue_type(metal(f.type, c))]
        end
      end,
      shape.fields
    )
  )
end

@doc """
started: a program with nothing of it cast yet. finder brings the file a name leads to; keys are the places found to hold a u64 of any size.
"""
def started(its, finder, keys)
  again_from(
    {
      o: yuketsu::utsusu::program(its, finder, false),
      its:,
      own_ns: distinct(map((i) -> i.ns, its)),
      ns: if empty?(its)
        ""
      else
        first(its).ns
      end,
      vars: {},
      globals: map((f) -> f.name, filter((i) -> i.k == :fn, its))
    },
    keys
  )
end

@doc """
again_from: the same program with nothing of it cast, and every file it has already read still at hand.
"""
def again_from(c, keys)
  {
    **c,
    keys:,
    found: cell([]),
    shapes: cell([]),
    records: cell([]),
    consts: cell([]),
    asked: cell([]),
    edges: cell([]),
    used: cell([])
  }
end

@doc """
forms_of: a parsed Blood file as a program of forms: what its `main` asks for, `main` run last and its answer the program's own. A file with no `main` is cast whole.
"""
def forms_of(its, finder)
  sized_forms(started(its, finder, []))
end

def sized_forms(c)
  begun = roots_of(c)
  done = cast_all(c, [])
  more = spread_to(
    distinct(append(c.keys, cell_get(c.found))),
    cell_get(c.edges)
  )
  if length(more) == length(c.keys)
    forms_with(c, begun, done)
  else
    sized_forms(again_from(c, more))
  end
end

@doc """
lacks: each thing a program asks for that has no meaning here yet, and the function that asks: {at, why}, every function its `main` reaches looked at, where casting stops at the first.
"""
def lacks(its, finder)
  c = {**started(its, finder, []), faults: cell([])}
  noted(c, () -> roots_of(c), false)
  cast_all(c, [])
  cell_get(c.faults)
end

@doc """
spread_to: the places found, with each function that passes on the failure of one that fails.

    spread_to(["a!"], [["a", "b"], ["b", "c"], ["d", "e"]]) #=> ["a!", "b!", "c!"]
"""
def spread_to(found, edges)
  more = distinct(
    append(
      found,
      map(
        (e) -> "#{second(e)}!",
        filter((e) -> member?("#{first(e)}!", found), edges)
      )
    )
  )
  if length(more) == length(found)
    found
  else
    spread_to(more, edges)
  end
end

@doc """
roots_of: what the program starts from, asked for first: its `main`, or, where it has none, each function of the file that takes no types.
"""
def roots_of(c)
  fns = filter(
    (i) -> i.k == :fn and i.body != nil and i.body.k != :intrinsic,
    c.its
  )
  mains = filter((f) -> f.name == "main", fns)
  roots = if empty?(mains)
    filter((f) -> empty?(f.tparams or []), fns)
  else
    mains
  end
  map((f) -> cast_once("#{f.ns}.#{f.name}", f, {}, c), roots)
  not empty?(mains)
end

@doc """
cast_all: each function asked for, cast, until casting one asks for no more.
"""
def cast_all(c, done)
  left = filter((kv) -> pair_value(first(kv), done).nil?, cell_get(c.asked))
  if empty?(left)
    done
  else
    cast_all(
      c,
      append(
        done,
        map(
          fn(kv)
            [
              first(kv),
              noted({**c, me: second(kv)}, () -> procedure(second(kv), c), [])
            ]
          end,
          left
        )
      )
    )
  end
end

def forms_with(c, runs, done)
  if runs and may_fail?(second(first(cell_get(c.asked))), c)
    unsteeled("a `main` a failure leaves")
  end
  asked = in_file_order(c, cell_get(c.asked), (kv) -> second(kv))
  given = map(
    (kv) -> tuple_form(fun_name(second(kv).name), outs_named(second(kv), c)),
    filter((kv) -> length(outs_of(second(kv), c)) > 1, asked)
  )
  held = map(
    second,
    in_file_order(c, cell_get(c.consts), (kv) -> second(kv).of)
  )
  consts = map((it) -> it.form, filter((it) -> it[:form] != nil, held))
  asked_ones = map((it) -> it.steps, filter((it) -> it[:steps] != nil, held))
  made = filter(
    (f) -> f != nil,
    map((kv) -> second(kv)[:made], cell_get(c.consts))
  )
  records = cell_get(c.records)
  defs = unstepped(
    append(asked_ones, map((kv) -> pair_value(first(kv), done), asked)),
    append(records, given)
  )
  ordered = by_need(made, defs)
  run = if runs
    append(ordered, [call("kiban/leave", [[sym(fun_name("main"))]])])
  else
    ordered
  end
  append(append(records, distinct(given)), append(append(consts, defs), run))
end

@doc """
by_need: names the program works out once, each after the ones its making reads, however many functions lie between.

    by_need([], []) #=> []
"""
def by_need(made, defs)
  graph = append(
    map((f) -> [f[1].sym, names_in(f[2])], made),
    map(
      (f) -> [f[1][0].sym, distinct(names_in(drop(2, f)))],
      filter((f) -> list?(f[1]), defs)
    )
  )
  names = map((f) -> f[1].sym, made)
  sort_by(
    fn(f)
      read = reach_from([f[1].sym], [], graph)
      length(filter((n) -> member?(n, read), names))
    end,
    made
  )
end

@doc """
in_file_order: what came from other files as it was asked for, then what this file writes, in its own order.
"""
def in_file_order(c, asked, of)
  here = (kv) -> member?(of(kv).ns, c.own_ns)
  at = fn(kv)
    find(
      range(length(c.its)),
      fn(i)
        c.its[i].ns == of(kv).ns and
          (c.its[i].name == of(kv).name or of(kv)[:was] == c.its[i].name)
      end
    ) or length(c.its)
  end
  append(filter((kv) -> not here(kv), asked), sort_by(at, filter(here, asked)))
end

@doc """
cast: a Blood file's text as blue source.
"""
def cast(text)
  cast_from(items(text), (_k) -> [])
end

@doc """
told_apart: the forms with no record named as a local is. The tree keeps a record's name and a local's apart and blue source does not, so the record takes a name no one has.

    told_apart([[{sym: "blue-record"}, {sym: "%root/p"}, {sym: "%root/p?"}, {kw: "a"}], {sym: "p"}]) #=> [[{sym: "blue-record"}, {sym: "%root/p_v1"}, {sym: "%root/p_v1?"}, {kw: "a"}], {sym: "p"}]
"""
def told_apart(forms)
  taken = symbols_of(forms, {})
  named = flat_map(
    forms,
    fn(f)
      if list?(f) and first_or_nil(f) == sym("blue-record")
        own = replace(f[1].sym, "%root/", "")
        if get(taken, own) == true
          free = find(
            map((i) -> "#{own}_v#{i}", range(1, length(forms) + 2)),
            (x) -> get(taken, x).nil? and get(taken, "its #{x}").nil?
          )
          [
            ["%root/#{own}", "%root/#{free}"],
            ["%root/#{own}?", "%root/#{free}?"]
          ]
        else
          []
        end
      else
        []
      end
    end
  )
  if empty?(named)
    forms
  else
    renamed(forms, named)
  end
end

def symbols_of(n, seen)
  if list?(n)
    reduce((so_far, x) -> symbols_of(x, so_far), seen, n)
  elsif map?(n) and n[:sym] != nil
    assoc(seen, replace(n.sym, "%root/", "its "), true)
  else
    seen
  end
end

def renamed(n, named)
  if list?(n)
    map((x) -> renamed(x, named), n)
  elsif map?(n) and n[:sym] != nil
    sym(pair_value(n.sym, named) or n.sym)
  else
    n
  end
end

@doc """
cast_from: a parsed Blood file as blue source, with a finder that brings the other files its names lead to.
"""
def cast_from(its, finder)
  written(told_apart(distinct(forms_of(its, finder))))
end

def said_by(body)
  cast(join_lines(["namespace a", "", body]))
end

def said_beside(body, far)
  seen = cell(false)
  cast_from(
    items(join_lines(["namespace a", "", body])),
    fn(k)
      if contains?(k, ":std.") and not cell_get(seen)
        cell_put(seen, true)
        items(join_lines(["namespace std", "", far]))
      else
        []
      end
    end
  )
end

def before?(text, one, other)
  parts = split(text, one)
  count(parts) > 1 and contains?(last(parts), other)
end

def told_why(body)
  said_by(body)
  "nothing was refused"
rescue e
  e.message
end

test "a loop that changes its names is a definition that calls itself with the new ones"
  out = said_by(
    join_lines(
      [
        "fn sum(n: u64) -> u64 {",
        "  let mut s: u64 = 0",
        "  let mut i: u64 = 0",
        "  while i < n {",
        "    s += i",
        "    i += 1",
        "  }",
        "  s",
        "}"
      ]
    )
  )
  assert contains?(out, "def sum(n: Int) -> Int")
  assert contains?(out, "def sum__loop_0(")
  assert contains?(out, "i < n")
end

test "the last item leaves its list, and an empty list fails by name"
  out = said_by(
    join_lines(
      [
        "fn last_of(mut xs: Vec<u64>) -> u64 {",
        "  xs.pop() catch { std.NotFound { .. } => 7u64 }",
        "}"
      ]
    )
  )
  assert contains?(out, "count(xs) == 0")
  assert contains?(out, "xs[(count(xs) - 1)]")
  assert contains?(out, "slice(xs, 0, (count(xs) - 1))")
  assert contains?(out, "record not_found(filler: Int)")
end

test "a type's name alone in an arm is that failure and no other"
  out = said_by(
    join_lines(
      [
        "struct Near {}",
        "struct Far {}",
        "fn two(n: u64) -> u64 fails { Near, Far } {",
        "  if n == 1u64 { fail Near {} }",
        "  if n == 2u64 { fail Far {} }",
        "  n",
        "}",
        "fn ask(n: u64) -> u64 {",
        "  two(n) catch { Far => 200u64, Near => 100u64 }",
        "}"
      ]
    )
  )
  assert contains?(out, "200")
  assert contains?(out, "100")
end

test "a function keeps its name beside a record of the same"
  out = said_by(
    join_lines(
      [
        "struct TreeStats { a: u64, b: u64 }",
        "fn tree_stats(n: u64) -> TreeStats {",
        "  TreeStats { a: n, b: n }",
        "}"
      ]
    )
  )
  assert contains?(out, "def tree_stats(n: Int) -> a_tree_stats")
  assert contains?(out, "record a_tree_stats(a: Int, b: Int)")
end

test "a text is as long as its bytes, not its letters"
  out = said_by("fn f(s: str) -> u64 { s.len() }")
  assert contains?(out, "count(text_bytes(s))")
end

test "nothing, written as a value, is a value of a choice"
  out = said_by(
    join_lines(
      [
        "fn f(n: u64) -> u64 {",
        "  let u = if n == 1u64 { () } else { () }",
        "  n",
        "}"
      ]
    )
  )
  assert contains?(out, "def f(n: Int) -> Int")
end

test "what waits to be done is done last first, on a return, a break and a failure, and an answer is worked out before it"
  out = said_by(
    join_lines(
      [
        "struct Bad { at: u64 }",
        "fn step(n: u64) -> u64 fails { Bad } { if n == 3u64 { fail Bad { at: n } } n }",
        "fn walk(n: u64, mut log: Vec<u64>) -> u64 fails { Bad } {",
        "  defer log.push(501u64)",
        "  errdefer log.push(502u64)",
        "  let a = step(n)?",
        "  for i in 0u64..3u64 { defer log.push(503u64) if i == a { break } }",
        "  log.len()",
        "}"
      ]
    )
  )
  assert count(split(out, "[502]")) == 2
  assert count(split(out, "[501]")) == 3
  assert count(split(out, "[503]")) == 3
  assert contains?(out, "answer")
end

test "an answer is worked out before what waits changes what it reads"
  out = said_by(
    join_lines(
      [
        "fn f(mut log: Vec<u64>) -> u64 {",
        "  defer log.push(501u64)",
        "  log.len()",
        "}"
      ]
    )
  )
  assert before?(out, "= count(log)", "501")
end

test "a loop gives what its break says, or its else"
  out = said_by(
    join_lines(
      [
        "fn big(xs: Vec<u64>, least: u64) -> u64 {",
        "  for x in xs { if x > least { break x } } else { 77u64 }",
        "}",
        "fn doubled(n: u64) -> u64 { let i = 1u64 loop { i = i * 2u64 if i > n { break 88u64 } } }"
      ]
    )
  )
  assert contains?(out, "77")
  assert contains?(out, "88")
end

test "a break with a value nothing takes is refused"
  out = said_by(join_lines(["fn f(n: u64) { while n > 0u64 { break } }"]))
  assert contains?(out, "def f(n: Int)")
  assert told_why("fn f(n: u64) { loop { break 5u64 } }") ==
    "a `break` with a value where nothing takes it"
end

test "a text's own field says how many bytes it has"
  out = said_by(join_lines(["fn f(s: str) -> u64 { s.len }"]))
  assert contains?(out, "count(text_bytes(s))")
end

test "a type and a function of one name are two names"
  out = said_by(
    join_lines(
      [
        "struct IoKind { a: u64, b: u64 }",
        "fn made(n: u64) -> u64 { let k = a.io_kind(n) k.a }",
        "fn io_kind(n: u64) -> IoKind { IoKind { a: n, b: n } }"
      ]
    )
  )
  assert count(split(out, "record io_kind(")) == 1 or
    count(split(out, "def io_kind(")) == 1
end

test "a constant a function makes is asked for, and one that is numbers is a table"
  out = said_by(
    join_lines(
      [
        "const KEPT: [u64; 2] = [3u64, 4u64]",
        "const MADE: u64 = a.twice(21u64)",
        "fn twice(n: u64) -> u64 { n + n }",
        "fn f(i: u64) -> u64 { KEPT[i] + MADE }"
      ]
    )
  )
  assert contains?(out, "KEPT = [3, 4]")
  assert contains?(out, "def the_made() -> Int")
  assert contains?(out, "KEPT[i] + MADE)")
  assert before?(out, "def f(i: Int)", "MADE = the_made")
end

test "a constant whose making reads another through a function comes after it"
  out = said_by(
    join_lines(
      [
        "const LATE: u64 = a.more(3u64)",
        "const EARLY: u64 = a.tenfold(2u64)",
        "fn tenfold(n: u64) -> u64 { n * 10u64 }",
        "fn more(n: u64) -> u64 { n + EARLY }",
        "fn f() -> u64 { LATE + EARLY }"
      ]
    )
  )
  assert before?(out, "EARLY = the_early", "LATE = the_late")
end

test "an empty option written with its type's name is the one its place wants"
  out = said_by(
    join_lines(
      [
        "enum Option<T> { None, Some { value: T } }",
        "fn f(n: u64) -> Option<u64> { if n == 4u64 { Option.Some { value: n } } else { Option.None } }"
      ]
    )
  )
  assert contains?(out, "def f(n: Int)")
end

test "a value with parts is written as its type's own show says"
  near = items(
    join_lines(
      [
        "namespace a",
        "struct P { at: u64 }",
        "impl std.Show for P { fn show(x: Self, mut s: str) { s.push(\"<${x.at}>\") } }",
        "fn f(p: P) -> str { \"is $p.\" }"
      ]
    )
  )
  out = cast_from(near, (_k) -> [])
  assert contains?(out, "shown")
  assert contains?(out, "<")
end

test "a file is asked for its bytes, and a read that fails is heard"
  near = items(
    join_lines(
      [
        "namespace a",
        "fn size_of(path: str) -> u64 {",
        "  let b: Vec<u8> = try { std.sys.Fs.read(path)? } catch { _ => return 999u64 }",
        "  b.len()",
        "}"
      ]
    )
  )
  far = items(
    join_lines(
      [
        "namespace std.sys",
        "pub struct IoError { code: i32 }",
        "pub fn io_of(code: i32, path: str) -> std.sys.IoError { std.sys.IoError { code } }"
      ]
    )
  )
  out = cast_from(append(near, far), (_k) -> [])
  assert contains?(out, "opened_bytes(")
  assert contains?(out, "999")
  assert count(split(out, "opened_fault")) == 4
end

test "two functions that shorten to one name are two names"
  near = items(
    join_lines(
      [
        "namespace a",
        "struct P { x: u64 }",
        "fn same<T>(move v: T) -> T { v }",
        "fn f(n: u64) -> u64 { let p = a.same(P { x: n }) let q = a.same(two.P { y: n }) p.x + q.y }"
      ]
    )
  )
  far = items(join_lines(["namespace two", "pub struct P { y: u64 }"]))
  out = cast_from(append(near, far), (_k) -> [])
  assert count(split(out, "def same_p(")) == 2
  assert count(split(out, join_lines(["", "def "]))) == 4
end

test "a float is cut to the number asked for, and its bits and its size are words of the machine"
  out = said_by(
    join_lines(
      [
        "fn a(x: f64) -> u32 { x.to_u32() }",
        "fn b(x: f64) -> usize { std.f64.to_usize(x) }",
        "fn c(x: f64) -> f64 { x.abs() }",
        "fn d(x: f64) -> u64 { x.to_bits() }",
        "fn e(n: u64) -> f64 { std.f64.from_bits(n) }"
      ]
    )
  )
  assert contains?(out, "converted(\"f64\", \"u32\", x)")
  assert contains?(out, "converted(\"f64\", \"u64\", x)")
  assert contains?(out, "of_bits(bit_and(bits_of(x), 9223372036854775807))")
  assert contains?(out, join_lines(["", "bits_of(x)"]))
  assert contains?(out, join_lines(["", "of_bits(n)"]))
end

test "bytes written as text are a list of them, one no letter spells too"
  out = said_by("fn f() -> [u8] { b\"ab\\xff\" }")
  assert contains?(out, "[97, 98, 255]")
end

test "an assert may be the last thing a function does"
  assert contains?(
    said_by("fn f(n: u64) { assert n > 3u64 }"),
    join_lines(["sure((n > 3))", "0"])
  )
end

test "a list by its whole name and an arena by its short one are the same words"
  out = said_by("fn f() -> u64 { provide { Arena } { let b = std.Vec.with_capacity<u64>(8u64) b.push(3u64) b[0] } }")
  assert contains?(out, "room(8)")
end

test "a byte of a text is asked of its bytes"
  out = said_by("fn f(s: str, i: u64) -> u8 { s.byte(i + 1u64) }")
  assert contains?(out, "text_bytes(s)[(i + 1)]")
end

test "a record a local is named as takes another name"
  out = said_by(
    join_lines(
      [
        "struct P { a: u64, b: u64 }",
        "fn f(p: P) -> P {",
        "  P { a: p.b, b: p.a }",
        "}"
      ]
    )
  )
  assert contains?(out, "record p_v1(a: Int, b: Int)")
  assert contains?(out, "def f(p: p_v1) -> p_v1")
  assert contains?(out, "p_v1(p.b, p.a)")
end

test "a choice none of whose ways can be told is refused by what they lack"
  assert contains?(
    told_why("fn f(n: u64) -> u64 { let x = if n > 1u64 { nowhere(n) } else { nowhere(1u64) }; x }"),
    "nowhere"
  )
end

test "a list a function may change comes back, and the caller holds the new one"
  out = said_by(
    join_lines(
      [
        "fn fill(mut xs: Vec<f64>, v: f64) {",
        "  xs[0] = v",
        "}",
        "fn twice(mut xs: Vec<f64>) {",
        "  fill(mut xs, 1.0)",
        "  fill(mut xs, 2.0)",
        "}"
      ]
    )
  )
  assert contains?(out, "def fill(xs: List(Float), v: Float) -> List(Float)")
  assert contains?(out, "put_at(xs, 0, v)")
end

test "two things handed back are a record named for the function"
  out = said_by(
    join_lines(
      [
        "fn step(mut xs: Vec<u64>, mut ys: Vec<u64>) {",
        "  xs[0] = 1",
        "  ys[0] = 2",
        "}"
      ]
    )
  )
  assert contains?(out, "record step__left(xs: List(Int), ys: List(Int))")
end

test "a main is run once, for its status"
  out = said_by(join_lines(["fn main() -> i64 {", "  3", "}"]))
  assert contains?(out, "def main_status() -> Int")
  assert contains?(out, "leave") and not contains?(out, "def main()")
end

test "what has no meaning here is refused by its name"
  assert contains?(told_why("fn f(n: u128) -> u128 { n }"), "the type u128")
  assert contains?(told_why("fn f(n: u64) -> u64 { nowhere(n) }"), "nowhere")
end

test "a narrow number is asked for its ends wherever it is made, and not where it cannot miss them"
  out = said_by("fn f(a: u32, b: u32) -> u32 { a + b }")
  assert contains?(out, "fits((a + b), 0, 4294967295)")
  assert contains?(
    said_by("fn f(a: u32) -> u64 { a.to_u64() }"),
    unlines(["", "a"])
  )
  assert contains?(said_by("fn f(a: u64) -> u32 { a.to_u32() }"), "fits(a, 0,")
  assert contains?(
    said_by("fn f(a: u64) -> i64 { a.to_i64() }"),
    unlines(["", "a"])
  )
  assert contains?(
    said_by("fn f(a: i32) -> i64 { a.to_i64() }"),
    unlines(["", "a"])
  )
  assert contains?(said_by("fn f(a: i32) -> u64 { a.to_u64() }"), "whole(a)")
end

test "a number that may lie below nothing is cut toward nothing when it is divided"
  assert contains?(
    said_by("fn f(a: i64, b: i64) -> i64 { a / b }"),
    "9223372036854775807, a, b)"
  )
  assert contains?(
    said_by("fn f(a: i32, b: i32) -> i32 { a % b }"),
    "rem_in(a, b)"
  )
  assert contains?(said_by("fn f(a: u64, b: u64) -> u64 { a % b }"), "a % b")
end

test "a number written in sixteens, and one with its kind behind it"
  assert number("0xFFFF_FFFFu32", nil) == plain(4_294_967_295, :u32)
  assert number("0xf64", nil) == plain(3940, :whole)
  assert number("12i32", :float) == plain(12, :i32)
  assert number("3", :u16) == plain(3, :u16)
  assert number("2", :float) == plain({flt: 2.0}, :float)
end

test "a list is made empty and grown, and the whole of it is itself"
  out = said_by(
    join_lines(
      [
        "fn f(n: u64) -> u64 {",
        "  let xs: Vec<u64> = Vec.with_capacity(n * 2)",
        "  xs.push(n)",
        "  g(xs[0..xs.len()])",
        "}",
        "fn g(xs: [u64]) -> u64 { xs[0] }"
      ]
    )
  )
  assert contains?(out, "room(n_room")
  assert contains?(out, "append(xs")
  assert contains?(out, "n * 2")
  assert contains?(told_why("fn f(xs: [u64]) -> [u64] { xs[1..=2] }"), "a part")
  assert contains?(
    told_why(join_lines(["fn f() {", "  let xs = Vec.new()", "}"])),
    "item"
  )
end

test "what a program says must be so is asked"
  out = said_by(
    join_lines(["fn f(n: u64) -> u64 {", "  assert n < 9", "  n", "}"])
  )
  assert contains?(out, "sure((n < 9))")
end

test "a u64 of any size is held as its bits, in every place it may land and nowhere else"
  out = said_by(
    join_lines(
      [
        "fn f(n: u64) -> u64 {",
        "  let s: u64 = n",
        "  s = s ^ (s << 13u64)",
        "  s = s ^ (s >> 7u64)",
        "  s",
        "}",
        "fn g(n: u64) -> u64 { f(n) + 1 }",
        "fn h(n: u64) -> u64 { n + 1 }"
      ]
    )
  )
  assert contains?(out, "shl(64, false,")
  assert contains?(out, "shift_right_logical(")
  assert contains?(out, "add_u64(f(n), 1)")
  assert contains?(out, "(n + 1)")
end

test "a full u64 is compared, divided and written by its size"
  out = said_by(
    join_lines(
      [
        "fn f(a: u64) -> str {",
        "  let b: u64 = a.wrapping_mul(0x9e3779b97f4a7c15u64)",
        "  if b < a { return \"less\" }",
        "  if b >= a { return \"$b\" }",
        "  let c: u64 = b % a + b / 2",
        "  \"$c\"",
        "}"
      ]
    )
  )
  assert contains?(out, "below(b__s1, a)")
  assert contains?(out, "(not below(b__s1, a))")
  assert contains?(out, "show_u64(b__s1)")
  assert contains?(out, "(rem_u64(b__s1, a) + div_u64(b__s1, 2))")
end

test "a full u64 in one list makes every list of them one"
  out = said_by(
    join_lines(
      [
        "fn f(mut xs: buf<u64>, n: u64) {",
        "  xs[n] = n.rotate_left(3)",
        "}",
        "fn g(xs: buf<u64>) -> bool { xs[0] < xs[1] }"
      ]
    )
  )
  assert contains?(out, "turned(64, true, n, 3)")
  assert contains?(out, "below(")
end

test "a narrow number wraps at its own width and moves within it"
  out = said_by("fn f(a: u32, b: i32) -> u32 { a.wrapping_mul(7u32) ^ (a << 3u32) }")
  assert contains?(out, "fit(32, false, wrap_mul(a, 7))")
  assert contains?(out, "shl(32, false, a, 3)")
  assert contains?(
    said_by("fn f(a: i32, n: u32) -> i32 { a >> n }"),
    "shr(32, true, a, n)"
  )
  assert contains?(said_by("fn f() -> u64 { 1u64 << 20 }"), "1048576")
end

test "a word of a type is the same word asked of its first argument"
  cut = said_by("fn f(x: f64) -> i64 { (x + 0.5).to_i64() }")
  assert contains?(cut, "converted(\"f64\", \"i64\", (x + 0.5))")
  out = said_by("fn f(x: f64) -> f64 { std.f64.sqrt(x * x) }")
  assert contains?(out, "sqrt((x * x))")
end

test "a Blood name that is a word of blue's own is given another"
  out = said_by(
    join_lines(
      [
        "fn f(end: u64, mut list: [u64]) -> u64 {",
        "  let count: u64 = list.len()",
        "  list[0] = end",
        "  count + end",
        "}"
      ]
    )
  )
  assert contains?(out, "def f(n_end: Int, n_list: List(Int))")
  assert contains?(out, "n_count__s1 = count(n_list)")
end

SHAPES = unlines(
  [
    "enum Side { Bid, Ask }",
    "enum Shape { Dot, Circle(f64), Box { w: f64, h: f64 } }",
    "enum Tree { Leaf, Node { left: i64, right: i64 } }",
    "struct Pair<A, B> { one: A, two: B }"
  ]
)

def said_of(body)
  said_by("#{SHAPES}#{body}")
end

def why_of(body)
  told_why("#{SHAPES}#{body}")
end

test "an enum that carries nothing is a small number, and a comparison of two is one of numbers"
  text = said_of(
    join_lines(
      [
        "fn f(s: Side) -> Side { match s { Side.Bid => .Ask, .Ask => Side.Bid } }",
        "fn g(a: Side) -> bool { a == .Ask }"
      ]
    )
  )
  assert contains?(text, "def f(s: Int) -> Int")
  assert contains?(text, "s == 0")
  assert contains?(text, "a == 1")
  assert not contains?(text, "record side")
end

test "an enum whose variants carry parts is one record with a tag, its parts shared by type"
  text = said_of(
    join_lines(
      [
        "fn f(r: f64) -> Shape { Shape.Circle(r) }",
        "fn g(s: Shape) -> f64 { match s { .Dot => 0.0, .Circle(r) => r, .Box { w, h: tall } => w * tall } }",
        "fn k() -> Shape { Shape.Dot }"
      ]
    )
  )
  assert contains?(text, "record shape(tag: Int, f64__0: Float, f64__1: Float)")
  assert contains?(text, "shape(1, r, 0.0)")
  assert contains?(text, "shape(0, 0.0, 0.0)")
  assert contains?(text, "s.tag == 1")
  assert contains?(why_of("fn f() -> Shape { Shape.Round }"), "Shape")
end

test "an enum that holds itself is a record or nil, and one that does not is held flat"
  text = said_of(
    join_lines(
      [
        "enum Chain { End, Link { next: Chain, at: i64 } }",
        "fn f(t: Chain) -> i64 { match t { .End => 0, .Link { at, .. } => at } }",
        "fn g(t: Tree) -> i64 { match t { .Leaf => 0, .Node { left, .. } => left } }"
      ]
    )
  )
  assert contains?(text, "t.nil?")
  assert not contains?(text, "chain(tag")
  assert contains?(text, "record tree(tag: Int, i64__0: Int, i64__1: Int)")
end

test "a type that takes others is made once for each of them"
  text = said_of(
    join_lines(
      [
        "fn f(a: u8) -> Pair<u8, Side> { Pair { one: a, two: .Ask } }",
        "fn g(a: bool) -> Option<Pair<bool, bool>> { .Some(Pair { one: a, two: a }) }"
      ]
    )
  )
  assert contains?(text, "record pair_u8_side(one: Int, two: Int)")
  assert contains?(text, "record pair_bool_bool(one: Bool, two: Bool)")
  assert contains?(text, "record option_pair_bool_bool(tag: Int")
end

test "an argument asked for is an option like any other, however it is opened"
  text = said_of(
    join_lines(
      [
        "fn f(i: u64) -> str { match std.sys.Env.arg(i) { .Some(v) => v, _ => \"none\" } }",
        "fn g(i: u64) -> str { let .Some(v) = std.sys.Env.arg(i) else { return \"none\" }",
        " v }",
        "fn h() -> u64 { let k: u64 = 0u64",
        " while std.sys.Env.arg(k) is .Some(_) { k = k + 1u64 }",
        " k }"
      ]
    )
  )
  assert length(split(text, "yuketsu_argument(")) == 5
  assert contains?(text, "option_str(1, given(i))")
end

test "a question with steps of its own is asked only where the one before it leaves it to be"
  text = said_of(
    join_lines(
      [
        "fn f(a: u64, xs: Vec<u64>) -> bool { a > 1 && { let b = xs[a]; b > 2 } }",
        "fn g(a: u64, xs: Vec<u64>) -> bool { a > 1 || { let b = xs[a]; b > 2 } }",
        "fn h(a: u64, xs: Vec<u64>) -> u64 { if a > 1 && { let b = xs[a]; b > 2 } { return 7 }",
        " 0 }"
      ]
    )
  )
  assert contains?(text, "so__s")
  assert length(split(text, "xs[a]")) == 4
end

test "the second of two questions is asked where `&&` heard yes, and where `||` heard no"
  a = {pre: [], n: sym("a"), t: :bool}
  b = {pre: [[sym("act"), 1]], n: sym("b"), t: :bool}
  way = (op) -> last(joined_up(op, a, b, {used: cell([]), globals: []}).pre)
  asks = [[sym("act"), 1], [sym("set"), sym("so"), sym("b")]]
  assert way("&&") == choice(sym("so"), asks, [])
  assert way("||") == choice(sym("so"), [], asks)
end

test "a list is cut to its first items and keeps what it has when asked for more, and room for more changes nothing"
  text = said_of(
    join_lines(
      [
        "fn f(n: u64) -> u64 { let xs: buf<u64> = std.buf.new<u64>()",
        " xs.reserve(n)",
        " xs.push(n)",
        " xs.truncate(n)",
        " xs.len }"
      ]
    )
  )
  assert contains?(text, "slice(xs")
  assert contains?(text, "0, n)")
  assert not contains?(text, "reserve")
end

test "a closed range is walked to its last number, and an open one is not"
  text = fn(dots)
    said_of(
      "fn f(n: u64) -> u64 { let s: u64 = 0; for i in 0#{dots}n { s += i }; s }"
    )
  end
  assert contains?(text("..="), "<= n")
  assert not contains?(text(".."), "<= n")
end

test "the `else` of a `for` is taken where the walk reached its end"
  text = said_of(
    join_lines(
      [
        "fn f(n: u64) -> u64 { let s: u64 = 0",
        " for i in 0..n { if i == 7 { break }",
        " s += i } else { s += 1000 }",
        " s }"
      ]
    )
  )
  assert contains?(text, "1000")
end

test "a body that gives the name of its `for` another value changes that turn alone"
  text = said_of(
    join_lines(
      [
        "fn f(n: u64) -> u64 { let s: u64 = 0",
        " for i in 0..n { i = i + 5",
        " s += i }",
        " s }"
      ]
    )
  )
  assert contains?(text, "i_v1")
end

test "a `for` over a list names each item, and its parts where the pattern does"
  text = said_of(
    join_lines(
      [
        "fn f(xs: Vec<u64>) -> u64 { let s: u64 = 0",
        " for x in xs { s += x }",
        " s }",
        "fn g(ps: Vec<(u64, u64)>) -> u64 { let s: u64 = 0",
        " for (a, b) in ps { s += a * b }",
        " s }"
      ]
    )
  )
  assert contains?(text, "count(xs)")
  assert contains?(text, "xs[at")
  assert contains?(told_why("fn f(n: u64) { for x in n { } }"), "a `for` over")
end

test "the bits of a number turned keep to the bits its kind has"
  text = said_of(
    join_lines(
      [
        "fn a(n: u8) -> u8 { ~n }",
        "fn b(n: u32) -> u32 { ~n }",
        "fn c(n: i32) -> i32 { ~n }",
        "fn d(m: u64, n: u64) -> u64 { m & ~(1u64 << n) }"
      ]
    )
  )
  assert contains?(text, "bit_xor(n, 255)")
  assert contains?(text, "bit_xor(n, 4294967295)")
  assert contains?(text, "bit_xor(n, -1)")
end

test "names of the cast's own are spelled as blue's and never as a name the program has"
  text = said_of(
    join_lines(
      [
        "fn g(n: u64) -> Option<u64> { if n > 1 { return .Some(n) }",
        " .None }",
        "fn f(its_value: u64) -> u64 { let end = its_value + 1; let n_end = its_value + 2; (g(end) ?? 7) + end + n_end + its_value }"
      ]
    )
  )
  assert not contains?(text, "its value")
  assert contains?(text, "its_value_v1")
  assert contains?(text, "n_end_v1")
  asked = said_of("fn f(end: u64) -> u64 { let n_end = end + 2; n_end * end }")
  assert contains?(asked, "n_end_v1")
end

test "a guard is asked with what its pattern names, and the arms after it are still tried"
  text = said_of(
    join_lines(
      [
        "fn f(n: i64) -> i64 { match n { 1 | 2 => 7, m if m > 9 => m, _ => 0 } }",
        "fn g(s: Shape) -> i64 { match s { .Circle(r) if r > 1.0 => 1, .Circle(_) => 2, _ => 3 } }"
      ]
    )
  )
  assert contains?(text, "(n == 1) or (n == 2)")
  assert contains?(text, "n > 9")
  assert contains?(text, "s.f64__0 > 1.0")
  assert contains?(
    why_of("fn f(n: i64) -> i64 { match n { a | b => 1, _ => 0 } }"),
    "one of several patterns"
  )
  assert contains?(
    why_of("fn f(n: i64) -> i64 { match n { m if m > 9 => m } }"),
    "no arm"
  )
end

test "a question may name what it finds, in an if, a while and a let"
  text = said_of(
    join_lines(
      [
        "fn one(n: u8) -> Option<u8> { if n > 3u8 { return .Some(n) }",
        " .None }",
        "fn f(n: u8) -> u64 { if one(n) is .Some(v) && v > 4u8 { v.to_u64() } else { 0 } }",
        "fn g(n: u8) -> u64 { let .Some(v) = one(n) else { return 1 }",
        " v.to_u64() }",
        "fn h(n: u8) -> u64 { let mut k = 0u64",
        " while one(n) is .Some(_) { k = k + 1",
        " if k > 3 { break } }",
        " k }"
      ]
    )
  )
  assert contains?(text, "tag == 1")
  assert contains?(text, "u8__0 > 4")
  assert contains?(
    why_of(join_lines(["fn f(n: u8) -> u8 { let .Some(v) = .None", " v }"])),
    "nothing says its type"
  )
  assert contains?(
    why_of(
      join_lines(["fn f(o: Option<u8>) -> u8 { let .Some(v) = o", " v }"])
    ),
    "may not fit"
  )
end

test "a failure asked about with ? leaves the function with it"
  text = said_of(
    join_lines(
      [
        "fn cut(a: i64, b: i64) -> Result<i64, Side> { if b == 0 { return .Err(.Ask) }",
        " .Ok(a / b) }",
        "fn f(a: i64) -> Result<f64, Side> { let q = cut(a, 2)?",
        " .Ok(q.to_f64()) }",
        "fn o(a: Option<i64>) -> Option<bool> { let v = a?",
        " .Some(v > 0) }"
      ]
    )
  )
  assert contains?(text, "result_f64_side(1, 0.0, ")
  assert contains?(text, "option_bool(0, false)")
end

test "a choice takes its type from its ways, a bare number from the way beside it"
  text = said_of(
    join_lines(
      [
        "fn f(a: f64, b: bool) -> f64 { let x = if b { a } else { 1.5 }",
        " x }",
        "fn g(a: u8, b: bool) -> u8 { let x = if b { 1 } else { a }",
        " x }"
      ]
    )
  )
  assert contains?(text, "def f(a: Float, b: Bool) -> Float")
  assert contains?(
    why_of(
      join_lines(
        [
          "fn f(b: bool) -> i64 { let x = if b { return 1 } else { return 2 }",
          " x }"
        ]
      )
    ),
    "nothing says"
  )
end

test "text is not made of a value with parts"
  assert contains?(why_of("fn f(s: Side) -> str { \"$s\" }"), "with parts")
end

test "what is written first is worked out first, and keeps its value when a later part changes it"
  text = said_by(
    join_lines(
      [
        "struct Spot { at: i64 }",
        "fn bump(mut c: Spot) -> i64 { c.at += 1 c.at }",
        "fn f(a: i64) -> i64 { let c = Spot { at: a } c.at + bump(mut c) }",
        "fn g(a: i64) -> i64 { let c = Spot { at: a } c.at += bump(mut c) c.at }"
      ]
    )
  )
  assert contains?(text, "held__s2 = c__s1.at")
  assert contains?(text, "(held__s2 + back")
  assert not contains?(text, "(c__s4.at + back")
end

test "a part left out is its written default, and one with none is refused"
  kind = "struct Step { at: i64, by: i64 = 3 }"
  assert contains?(
    said_by(join_lines([kind, "fn f() -> Step { Step { at: 1 } }"])),
    "step(1, 3)"
  )
  assert contains?(
    told_why(join_lines([kind, "fn f() -> Step { Step { by: 1 } }"])),
    "without its part at"
  )
end

test "a list of one value said many times"
  assert contains?(said_by("fn f() -> [i64; 4] { [7i64; 4] }"), "range(4)")
end

test "a program takes what it asks for from other files, once for each choice of types"
  far = items(
    join_lines(
      [
        "namespace two.far",
        "pub const STEP: u64 = 3u64",
        "pub struct Pair<A, B> { one: A, two: B }",
        "pub fn Pair.turned<A, B>(p: Pair<A, B>) -> Pair<B, A> { Pair { one: p.two, two: p.one } }",
        "pub fn same<T>(x: T) -> T { x }",
        "pub fn unused() -> u64 { 9u64 }"
      ]
    )
  )
  near = items(
    join_lines(
      [
        "namespace two",
        "fn same(x: u64) -> u64 { x + two.far.STEP }",
        "pub fn main() -> u8 {",
        "  let p = two.far.Pair { one: 1u8, two: true }",
        "  let q = p.turned()",
        "  let n = two.far.same(4u64) + same(two.far.same(5u64))",
        "  if q.one && two.far.same(true) && n == 12u64 { 0u8 } else { 1u8 }",
        "}"
      ]
    )
  )
  seen = cell(false)
  text = cast_from(
    near,
    fn(k)
      if contains?(k, "two.far.") and not cell_get(seen)
        cell_put(seen, true)
        far
      else
        []
      end
    end
  )
  assert contains?(text, "STEP = 3")
  assert contains?(text, "record pair_bool_u8(one: Bool, two: Int)")
  assert contains?(text, "def two_far_same_u64(x: Int)")
  assert contains?(text, "def two_far_same_bool(x: Bool)")
  assert length(split(text, "def two_far_same_u64")) == 2
  assert not contains?(text, "unused")
end

test "a list of bytes grows by bytes, text and numbers, is emptied, and is asked whether it holds any"
  text = said_by(
    join_lines(
      [
        "fn f(n: u64) -> bool {",
        "  let out: Vec<u8> = []",
        "  out.push_str(\"n=\")",
        "  out.push_u64(n)",
        "  let kept = out.clone()",
        "  out.clear()",
        "  out.push_bytes(kept)",
        "  kept.is_empty()",
        "}"
      ]
    )
  )
  assert contains?(text, "text_bytes(\"n=\")")
  assert contains?(text, "== 0)")
end

test "a list of bytes goes out as bytes"
  text = said_by("fn f() -> u8 { provide { std.sys.Host } { let b: Vec<u8> = [65u8] try { std.sys.Stdio.write_out(b.view_of())? 0u8 } catch { _ => 1u8 } } }")
  assert contains?(text, "put_bytes(")
  assert not contains?(text, "put_text(")
end

test "a part of a list is held to the list it is a part of, and moves along it in a loop"
  one = said_by("fn f(xs: [u64], a: u64, b: u64) -> [u64] { xs[a..b] }")
  assert contains?(one, "slice(xs, fits(a, 0, b), (fits(b, 0, count(xs)) - a))")
  left = said_by("fn f(xs: [u8]) -> [u8] { xs[9..xs.len()] }")
  assert contains?(left, "slice(xs, fits(9, 0, count(xs)), (count(xs) - 9))")
  first = said_by("fn f(xs: [u8], n: u64) -> [u8] { xs[..n * 2] }")
  assert contains?(first, "= (n * 2)")
  assert contains?(first, "slice(xs, 0, fits(")
  walked = said_by("fn f(key: [u8]) -> u64 { let tail: [u8] = key while tail.len() > 9 { tail = tail[9..tail.len()] } tail.len() }")
  assert contains?(walked, "def f__loop_0(tail: List(u8))")
end

test "the words on a number's bits, and the numbers in a list's bytes"
  word = fn(body)
    its = items(
      unlines(
        [
          "namespace std.u64",
          "pub fn leading_zeros(x: u64) -> u64 = @intrinsic(\"leading_zeros\");",
          "pub fn popcount(x: u64) -> u64 = @intrinsic(\"popcount\");",
          "pub fn mul_hi(x: u64, y: u64) -> u64 = @intrinsic(\"mul_hi\");",
          "pub fn bswap(x: u64) -> u64 = @intrinsic(\"bswap\");"
        ]
      )
    )
    small = items(
      unlines(
        [
          "namespace std.u32",
          "pub fn trailing_zeros(x: u32) -> u32 = @intrinsic(\"trailing_zeros\");",
          "pub fn mul_hi(x: u32, y: u32) -> u32 = @intrinsic(\"mul_hi\");"
        ]
      )
    )
    bytes = items(
      unlines(
        [
          "namespace std.bytes",
          "pub fn load_u32_le(bytes: [u8], at: u64) -> u32 = @intrinsic(\"load_u32_le\");",
          "pub fn load_u64_le(bytes: [u8], at: u64) -> u64 = @intrinsic(\"load_u64_le\");"
        ]
      )
    )
    cast_from(
      append(
        items(join_lines(["namespace a", body])),
        append(its, append(small, bytes))
      ),
      (_k) -> []
    )
  end
  assert contains?(
    word("fn f(n: u64) -> u64 { n.leading_zeros() }"),
    "leading(n, 64, 0)"
  )
  assert contains?(
    word("fn f(n: u32) -> u32 { n.trailing_zeros() }"),
    "trailing(n, 32, 0)"
  )
  assert contains?(
    word("fn f(n: u64) -> u64 { n.popcount() }"),
    "bit_count(n, 0, 0)"
  )
  assert contains?(
    word("fn f(n: u64) -> u64 { n.mul_hi(n) }"),
    "mul_high(n, n)"
  )
  assert contains?(
    word("fn f(n: u32) -> u32 { n.mul_hi(n) }"),
    "shift_right_logical(wrap_mul(n, n), 32)"
  )
  assert contains?(
    word("fn f(b: [u8]) -> u64 { std.bytes.load_u64_le(b, 3) }"),
    "word_at(b, 3, 8)"
  )
  assert contains?(
    word("fn f(b: [u8]) -> u32 { std.bytes.load_u32_le(b, 3) }"),
    "word_at(b, 3, 4)"
  )
  assert contains?(
    word("fn f(n: u64) -> u64 { n.bswap() }") rescue "refused",
    "refused"
  )
end

test "a closure that fills spare room grows the list, a byte at a time or many, and never past its room"
  out = said_by("fn f(mut out: Vec<u8>, xs: [u8]) -> u64 { out.write_spare_u8(9, |mut w| { w.push('a'); w.push_bytes(xs) }) }")
  assert contains?(out, "sure(")
  assert contains?(out, "[97]")
  assert contains?(
    told_why("fn f(mut out: Vec<u8>) -> u64 { out.write_spare_u8(9, |mut w| { return 3u64 }) }"),
    "leaves early"
  )
  assert contains?(told_why("fn f() -> u8 { '€' }"), "a u8 cannot hold")
  assert contains?(said_by("fn f() -> u32 { 'é' }"), "233")
end

test "a file read for one pass is at hand in the next"
  seen = cell([])
  finder = fn(k)
    if k == "f:std.far" and cell_get(seen) == []
      cell_put(seen, [k])
      items(
        join_lines(
          [
            "namespace std",
            "pub fn far(n: u64) -> u64 { n ^ 0xffffffffffffffffu64 }"
          ]
        )
      )
    else
      []
    end
  end
  out = cast_from(
    items(join_lines(["namespace a", "fn f(n: u64) -> u64 { std.far(n) }"])),
    finder
  )
  assert contains?(out, "std_far")
end

TEST_FAILS = unlines(
  [
    "namespace a",
    "enum Bad { Empty, At(u64) }",
    "struct Closed { code: u64 }",
    "fn one(n: u64) -> u64 fails { Bad } { if n == 0u64 { fail .Empty }; if n > 9u64 { fail .At(n) }; n }",
    "fn two(n: u64) -> u64 fails { Closed } { if n == 3u64 { fail Closed { code: n } }; n }"
  ]
)

test "a failure is an answer of its own kind, and ? hands it on"
  out = cast(
    "#{TEST_FAILS}fn both(n: u64) -> u64 fails { Bad, Closed } { one(n)? + two(n)? }"
  )
  assert contains?(out, "record u64_or_bad(tag: Int, u64__0: Int, bad__0: bad)")
  assert contains?(out, "def one(n: Int) -> u64_or_bad")
  assert contains?(out, "def both(n: Int) -> u64_or_bad_or_closed")
  assert contains?(out, "u64_or_bad_or_closed(1, 0, ")
  assert contains?(out, "u64_or_bad_or_closed(2, 0, ")
end

test "a function that says it may fail, and never does, answers as any other"
  out = cast(
    join_lines(
      [
        "namespace a",
        "struct E { }",
        "fn calm(n: u64) -> u64 fails { E } { n }",
        "fn over(n: u64) -> u64 fails { E } { calm(n)? + 1u64 }"
      ]
    )
  )
  assert contains?(out, "def calm(n: Int) -> Int")
  assert contains?(out, "def over(n: Int) -> Int")
end

test "a tuple is a record of its parts, made, taken apart, read by place and changed"
  out = cast(
    join_lines(
      [
        "namespace m",
        "fn two(a: u64) -> (u64, bool) { (a, true) }",
        "fn f() -> u64 { let (x, y) = two(1u64)",
        " let p = two(2u64)",
        " p.0 = 7u64",
        " if y { x } else { p.0 } }",
        "fn g(p: (u64, bool)) -> u64 { match p { (0u64, _) => 1u64, (n, true) => n, _ => 9u64 } }"
      ]
    )
  )
  assert contains?(out, "p0") and contains?(out, "p1")
  assert not contains?(out, "tuple_form")
  refused = told_why("fn f() { let p = (1u64, .None) }")
  assert contains?(refused, "the variant None where nothing says its type")
end

test "the clock is read where it is asked, as often as it is asked"
  out = said_by("fn f(n: u64) -> u64 { provide { std.sys.SystemClock } { let a = std.sys.Clock.now(); let b = std.sys.Clock.now(); b - a + n } }")
  assert count(split(out, "clock")) == 4
  refused = told_why("fn f() -> u8 { provide { std.sys.Loud } { 0u8 } }")
  assert contains?(refused, "the layer std.sys.Loud")
end

test "a catch hears each failure by its type, and an arm that leaves a loop leaves it"
  out = cast(
    "#{TEST_FAILS}fn sum(most: u64) -> u64 { let i: u64 = 0; let s: u64 = 0; while i < most { i += 1; let v = try { one(i)? + two(i)? } catch { Bad.Empty => 0u64, Bad.At(n) if n > 20u64 => break, Closed { .. } => continue, _ => 1u64 }; s += v }; s }"
  )
  assert contains?(out, "def sum(most: Int) -> Int")
  assert not contains?(out, "sum_or")
end

test "an arm that is ? hands its failure on, and ?? gives a value in place of any"
  out = cast(
    join_lines(
      [
        "#{TEST_FAILS}fn again(n: u64) -> u64 fails { Bad } { one(n) catch { Bad.Empty => 0u64, _ => ? } }",
        "fn or_five(n: u64) -> u64 { two(n) ?? 5u64 }"
      ]
    )
  )
  assert contains?(out, "def again(n: Int) -> u64_or_bad")
  assert contains?(out, "def or_five(n: Int) -> Int")
end

test "a failure no function names, and a main one leaves, are refused"
  assert (cast(
    join_lines(
      ["namespace a", "enum Bad { Empty }", "fn f() -> u64 { fail Bad.Empty }"]
    )
  ) rescue
    :refused) == :refused
  assert (cast(
    "#{TEST_FAILS}fn main() -> u64 fails { Bad } { one(1u64)? }"
  ) rescue
    :refused) == :refused
end

test "text written where bytes are wanted is its bytes"
  assert contains?(
    cast(join_lines(["namespace a", "fn f() -> [u8] { \"ab\" }"])),
    "[97, 98]"
  )
end

test "an arm is asked only of the failures it names"
  out = cast(
    "#{TEST_FAILS}fn code(n: u64) -> u64 { try { one(n)? + two(n)? } catch { Bad.Empty => 7001u64, Bad.At(k) => 7002u64, Closed { .. } => 7003u64 } }"
  )
  times = (s) -> length(split(out, s)) - 1
  assert map(times, %w[7001 7002 7003]) == [1, 1, 1]
end

test "what a program lacks is listed whole, each with the function that asks"
  its = items(
    join_lines(
      [
        "namespace a",
        "fn f(n: u64) -> u64 { let x = std.no.such(n); let y = x + 1u64; std.no.other(y) }",
        "fn g(t: std.Nowhere) -> u64 { 1u64 }"
      ]
    )
  )
  found = lacks(its, (_k) -> [])
  assert map((x) -> x.at, found) == %w[a.f a.f a.g]
  assert contains?(found[0].why, "std.no.such")
  assert contains?(found[1].why, "std.no.other")
end

test "a part lent to be changed is changed in its list, held to the part, and handed on from where it starts"
  text = said_by(
    join_lines(
      [
        "fn bump(mut xs: [u64]) { xs[0] = 1u64 }",
        "fn f(mut v: Vec<u64>) -> u64 {",
        "  let m = v.slice_mut(1u64, 4u64)",
        "  m[2u64] = 70u64",
        "  bump(mut m)",
        "  bump(mut v.slice_mut(3u64, 5u64))",
        "  m.len()",
        "}"
      ]
    )
  )
  assert contains?(text, "sure((2 < m_size__s3))")
  assert contains?(text, "update_at(v, (m_from__s1 + 2), 70)")
  assert contains?(
    text,
    "yuketsu_put_back_u64(v__s4, m_from__s1, bump(slice(v__s4, m_from__s1, m_size__s3)))"
  )
  assert contains?(text, "yuketsu_put_back_u64(v__s5, lent_from__s6, bump(")
  assert contains?(text, "(m_to__s2 <= count(v))")
end

test "what a list holds is the list, and the words on it are said in Blood"
  text = said_beside(
    join_lines(
      [
        "fn of(b: buf<u8>) -> Vec<u8> { Vec { items: b } }",
        "fn f(mut v: Vec<u64>, b: buf<u8>) -> u64 {",
        "  v.items.set(1u64, 5u64)",
        "  let m = std.buf.slice_mut(mut v.items, 0u64, 2u64)",
        "  m[1u64] = 3u64",
        "  v.items.get(0u64) + of(b).len()",
        "}"
      ]
    ),
    join_lines(
      [
        "pub struct Vec<T> { items: buf<T> }",
        "pub fn buf.set<T>(mut b: buf<T>, i: u64, x: T) {}",
        "pub fn buf.get<T>(b: buf<T>, i: u64) -> T { b[i] }"
      ]
    )
  )
  assert contains?(text, "def of(b: List(u8)) -> List(u8)")
  assert contains?(text, "yuketsu_buf_set_u64(v, 1, 5)")
  assert contains?(text, "b__s1 = put_at(b, i, x)")
  assert contains?(text, "(m_from__s2 + 1), 3)")
  assert contains?(text, "def yuketsu_buf_get_u64(b: List(Int), i: Int) -> Int")
end

test "a number goes into a list of bytes a byte at a time, and the list is filled up to a size"
  text = said_beside(
    "fn f(mut b: Vec<u8>, x: u32) { b.push_u32_le(x); b.resize_u8(14u64, 33u8) }",
    join_lines(
      [
        "pub fn Vec.push_u32_le(mut v: Vec<u8>, x: u32) {}",
        "pub fn Vec.resize_u8(mut v: Vec<u8>, n: u64, x: u8) {}"
      ]
    )
  )
  assert contains?(text, "byte(bit_and(shift_right(x, 24), 255))")
  assert contains?(text, "yuketsu_push_u24_le(v, bit_and(x, 16777215))")
  assert contains?(text, "v__s1 = slice(v, 0, size)")
  assert contains?(text, "(count(v) < size)")
end

test "bytes are text where all of them are, and what is no text fails where the library says it does"
  text = said_beside(
    "fn f(b: [u8]) -> str fails { std.Malformed } { std.bytes.to_str(b)? }",
    join_lines(
      [
        "pub struct Malformed { at: u64 }",
        "pub fn bytes.to_str(b: [u8]) -> str fails { Malformed } { \"\" }",
        "pub fn bytes.utf8_step(b: [u8], i: u64) -> u64 fails { Malformed } { fail Malformed { at: i } }"
      ]
    )
  )
  assert contains?(text, "text_reach(b)")
  assert contains?(text, "= text_of(b)")
  assert contains?(text, "std_bytes_utf8_step(b, at__s2)")
  assert contains?(text, "if (at__s2 < count(b))")
end

test "a u64 is turned byte for byte, and a full one is a float of its size"
  text = said_beside(
    "fn f(x: u64) -> f64 { let y: u64 = 9223372036854775808u64; (x ^ y).swap_bytes().black_box().to_f64() }",
    join_lines(
      [
        "pub fn u64.swap_bytes(x: u64) -> u64 { x }",
        "pub fn u64.black_box(x: u64) -> u64 { x }",
        "pub fn u64.to_f64(x: u64) -> f64 { 0.0f64 }"
      ]
    )
  )
  assert contains?(
    text,
    "yuketsu_to_float(yuketsu_same_u64(yuketsu_swapped64(bit_xor(x, y__s1))))"
  )
  assert contains?(text, "y__s1 = (-9223372036854775807 - 1)")
  assert contains?(
    text,
    "bit_or(shift_right_logical(x, 1), bit_and(x, 1)) * 2.0"
  )
end

test "a part lent by its range is changed where it stands, held to the list, and the whole of it needs no holding"
  g = "fn g(mut d: [u8]) -> u64 { d[0] = 7u8; 1 }"
  lent = fn(arg)
    said_by("#{g} fn f(mut d: [u8], a: u64) -> u64 { g(mut #{arg}) }")
  end
  part = lent("d[a..9]")
  assert contains?(part, "sure(")
  assert contains?(part, "g(slice(d, lent_from__s1, lent_size__s3))")
  assert contains?(lent("d[a..]"), "lent_to__s2 = count(d)")
  assert not contains?(lent("d[..]"), "sure(")
  assert contains?(
    told_why("#{g} fn f(mut d: [u8]) -> u64 { g(mut d[1..=2]) }"),
    "its last item"
  )
end

test "a for that may change its items writes each where it stands, under a name used once"
  out = said_by("fn f(mut xs: [u32]) -> () { for x in mut xs { x = x * 2u32 } }")
  assert contains?(out, "update_at(xs, at, fits((xs[at] * 2), 0, 4294967295))")
  assert contains?(
    told_why("fn f(mut xs: [u32]) -> () { for x in mut xs { let x = 1u32; x = 2u32 } }"),
    "used twice"
  )
end

test "a loop that names what it carries goes on with new ones, all worked out before any is changed"
  carries = fn(more)
    join_lines(
      [
        "fn f(n: u64) -> u64 {",
        "  loop (k: u64 = n, c: u64 = 0) {",
        "    if k == 0 { break c }",
        "    continue(#{more})",
        "  }",
        "}"
      ]
    )
  end
  out = said_by(carries("k - 1, c + k"))
  assert before?(out, "asked_v1__s2 = (c + k)", "k__s3 = asked__s1")
  assert contains?(out, "f__loop_0(k__s3, c__s4)")
  assert contains?(told_why(carries("1, 2, 3")), "more than its loop carries")
end

test "what ? has asked is not asked again, and a failing function may answer a tuple"
  out = said_by(
    join_lines(
      [
        "struct Bad { at: u64 }",
        "fn g(a: u64) -> (u64, bool) fails { Bad } {",
        "  if a == 0 { fail Bad { at: a } }",
        "  (a, true)",
        "}",
        "fn f(a: u64) -> u64 fails { Bad } {",
        "  let (x, _) = g(a)?",
        "  x",
        "}"
      ]
    )
  )
  assert length(split(out, "g(a)")) == 2
  assert contains?(out, "u64_bool")
end

test "a part of a text is its bytes read as text, so a cut inside a letter is refused"
  out = said_by("fn f(s: str) -> str { s[1..3] }")
  assert contains?(out, "text_of(slice(")
  assert contains?(out, "text_bytes(s)")
end

test "a constant text is written where it is read, and a name that reads as a float is called something else"
  assert contains?(
    said_by(join_lines(["const NAME: str = \"ab\"", "fn f() -> str { NAME }"])),
    "\"ab\""
  )
  assert contains?(
    said_by("fn f(inf: u64, nan: u64) -> u64 { inf + nan }"),
    "(n_inf + n_nan)"
  )
end

def beside_writer(body)
  seen = cell(false)
  cast_from(
    items(join_lines(["namespace a", body])),
    fn(k)
      if contains?(k, ":std.") and not cell_get(seen)
        cell_put(seen, true)
        append(
          items(
            join_lines(["namespace std", "pub struct Vec<T> { items: buf<T> }"])
          ),
          items(
            join_lines(
              [
                "namespace std.bytes",
                "pub struct SpareWriter { data: Vec<u8>, start: u64, pos: u64, cap: u64 }",
                "pub fn SpareWriter.push(mut w: SpareWriter, b: u8) {}"
              ]
            )
          )
        )
      else
        []
      end
    end
  )
end

test "a writer that is handed on is a value of its own, and the list takes back what it wrote"
  out = beside_writer(
    join_lines(
      [
        "fn g(mut w: std.bytes.SpareWriter) { w.push('a') }",
        "fn f(mut out: std.Vec<u8>) -> u64 { out.write_spare_u8(9, |mut w| { g(mut w) }) }"
      ]
    )
  )
  assert contains?(out, "record spare_writer")
  assert contains?(out, "spare_writer(out, yk_was")
  assert contains?(out, "yuketsu_writer_push")
end

test "room asked to be zeroed is zeroes before the closure sees it"
  zero = fn(body)
    "fn f(mut out: std.Vec<u8>) -> u64 { out.write_zeroed_u8(9, |mut w| { #{body} }) }"
  end
  out = beside_writer(zero("w[0u64] = 3u8; 1u64"))
  assert before?(
    out,
    "map(((_i) -> 0), range(yk_most__s2))",
    "put_at(w__s3, 0, 3)"
  )
  assert contains?(out, "sure((yk_count__s6 <= yk_most__s2))")
  assert contains?(
    told_why("fn f(mut out: Vec<u8>) -> u64 { out.write_zeroed_u8(9, |mut w| { return 3u64 }) }"),
    "leaves early"
  )
end

test "where overflow comes round, a conversion and a negation keep the low places and refuse nothing"
  low = said_by("@overflow(wrap) fn f(a: u64) -> u32 { a.to_u32() }")
  assert contains?(low, "fit(32, false, a)")
  assert not contains?(low, "fits(")
  signed = said_by("@overflow(wrap) fn f(a: u32) -> i8 { a.to_i8() }")
  assert contains?(signed, "fit(8, true, a)")
  wide = said_by("@overflow(wrap) fn f(a: i64) -> u64 { a.to_u64() }")
  assert not contains?(wide, "whole(a)")
  less = said_by("@overflow(wrap) fn f(a: i32) -> i32 { -a }")
  assert contains?(less, "fit(32, true, wrap_sub(0, a))")
end

test "elsewhere a conversion that does not fit is refused, and a u64 past the largest i64 is no i64"
  assert contains?(said_by("fn f(a: u64) -> u32 { a.to_u32() }"), "fits(a, 0,")
  past = said_by("fn f(a: u64) -> i64 { (a << 1u64).to_i64() }")
  assert contains?(past, "whole(")
end

test "a word of a type that wraps is the same word asked of its first argument"
  text = said_beside(
    "fn f(x: u32) -> u32 { std.u32.rotate_left(std.u32.wrapping_add(x, 7u32), 3u32) }",
    join_lines(
      [
        "pub fn u32.rotate_left(x: u32, n: u32) -> u32 = @intrinsic(\"rotate_left\");",
        "pub fn u32.wrapping_add(x: u32, y: u32) -> u32 = @intrinsic(\"wrapping_add\");"
      ]
    )
  )
  assert text ==
    said_by("fn f(x: u32) -> u32 { x.wrapping_add(7u32).rotate_left(3u32) }")
end

test "whole numbers are put in order by size, full ones too"
  text = said_by("fn f(mut v: Vec<u32>, mut w: Vec<u64>) { v.sort(); w.push(18446744073709551615u64); w.sort_unstable() }")
  assert contains?(text, "= sort(v)")
  assert contains?(text, "sort(map(")
  assert contains?(text, "bit_xor(")
end

test "floats are divided, turned about and written as IEEE 754 and Blood have them"
  text = said_by("fn f(a: f64, b: f64) -> str { let c = -a / b % 2.0f64; let z = -0.0f64; let q = c + z; \"${q}\" }")
  assert contains?(text, "float_rem(float_div((-1.0 * a), b), 2.0)")
  assert contains?(text, "(-1.0 * 0.0)")
  assert contains?(text, "spelled(q")
end

test "a pool of tasks may be named, and is nothing by itself"
  assert contains?(
    said_by("fn f() -> bool { provide { std.tasks.PoolTasks } { true } }"),
    "true"
  )
end

test "parts of a list handed to a closure are changed one after another where they stand, the last one short"
  text = said_by(
    join_lines(
      [
        "fn f(mut xs: [u32], row: u64) {",
        "  std.tasks.par_for_chunks_mut<u32>(mut xs, row, |i: u64, mut part: [u32]| -> () { part[i] = 7u32 })",
        "}"
      ]
    )
  )
  assert contains?(text, "sure((par_row__s1 > 0))")
  assert contains?(text, "if ((par_at * par_row) < par_size)")
  assert contains?(text, "held__s3 = par_size")
  assert contains?(text, "held__s3 = ((par_at + 1) * par_row)")
  assert contains?(text, "update_at(xs, (part_from__s4 + i__s1), 7)")
  assert contains?(text, "par_at__s8 = (par_at + 1)")
end

test "a closure that leaves early, or is not written there, is not handed parts"
  early = "fn f(mut xs: [u32]) { std.tasks.par_for_chunks_mut<u32>(mut xs, 2u64, |i: u64, mut p: [u32]| -> () { return }) }"
  named = "fn f(mut xs: [u32]) { std.tasks.par_for_chunks_mut<u32>(mut xs, 2u64, g) }"
  assert contains?(told_why(early), "leaves early")
  assert contains?(told_why(named), "no closure written here")
end

test "a layer may say which service it answers, and is known by its own name"
  assert contains?(
    said_by("fn f() -> bool { provide { std.tasks.Tasks = std.tasks.PoolTasks } { true } }"),
    "true"
  )
  assert contains?(
    told_why("fn f() -> bool { provide { std.tasks.Tasks = a.Odd } { true } }"),
    "the layer a.Odd"
  )
end

test "a function marked to wrap drops what does not fit, for each size, by every operator that can go past it"
  text = said_by(
    join_lines(
      [
        "@overflow(wrap) fn f(a: u8, b: i32, c: u64) -> u8 {",
        "  let d: i32 = -b - 1i32",
        "  let e: u64 = c * 3u64 + 1u64",
        "  let n: u8 = a",
        "  n += 7u8",
        "  if d == 0i32 && e == 1u64 { n / 2u8 } else { n & 3u8 }",
        "}",
        "fn g(a: u8, b: i32) -> u8 { if -b == 1i32 { a + 1u8 } else { a } }"
      ]
    )
  )
  assert contains?(
    text,
    "fit(32, true, wrap_sub(fit(32, true, wrap_sub(0, b)), 1))"
  )
  assert contains?(text, "wrap_add(wrap_mul(c, 3), 1)")
  assert contains?(text, "fit(8, false, wrap_add(n__s3, 7))")
  assert contains?(text, "byte((a + 1))")
  assert contains?(text, "fits((0 - b), -2147483648, 2147483647)")
end

@doc """
WIDE: Blood's own declarations of some of its words for many numbers at once, as its library writes them.
"""
WIDE = [
  "pub fn simd.u8x16.splat(x: u8) -> simd<u8, 16> = @intrinsic(\"simd_splat\");",
  "pub fn simd.u8x16.load(bytes: [u8], at: u64) -> simd<u8, 16> = @intrinsic(\"simd_load\");",
  "pub fn simd.u8x16.store(v: simd<u8, 16>, mut dst: [u8], at: u64) = @intrinsic(\"simd_store\");",
  "pub fn simd.u8x16.sat_add(a: simd<u8, 16>, b: simd<u8, 16>) -> simd<u8, 16> = @intrinsic(\"simd_sat_add\");",
  "pub fn simd.boolx16.bitmask(m: simd<bool, 16>) -> u32 = @intrinsic(\"simd_movemask\");",
  "pub fn simd.boolx2.bitmask(m: simd<bool, 2>) -> u64 = @intrinsic(\"simd_movemask\");",
  "pub fn simd.u32x4.load_slice(xs: [u32], at: u64) -> simd<u32, 4> = @intrinsic(\"simd_load_slice\");",
  "pub fn simd.u32x4.store_slice(v: simd<u32, 4>, mut dst: [u32], at: u64) = @intrinsic(\"simd_store_slice\");",
  "pub fn simd.u32x4.rotate_left(v: simd<u32, 4>, n: u32) -> simd<u32, 4> = @intrinsic(\"rotate_left\");",
  "pub fn simd.u32x4.rotate_right(v: simd<u32, 4>, n: u32) -> simd<u32, 4> = @intrinsic(\"rotate_right\");",
  "pub fn simd.u64x2.lane(v: simd<u64, 2>, i: u64) -> u64 = @intrinsic(\"simd_lane\");",
  "pub fn simd.u64x2.odd(v: simd<u64, 2>) -> u64 = @intrinsic(\"simd_odd\");",
  "pub fn simd.f32x8.splat(x: f32) -> simd<f32, 8> = @intrinsic(\"simd_splat\");"
]

def said_wide(lines)
  said_beside(join_lines(lines), join_lines(WIDE))
end

def said_no(lines)
  said_wide(lines)
rescue e
  to_s(e)
end

test "many numbers at once are one value, worked on by one word, and a question to them is answered by marks"
  text = said_wide(
    [
      "fn f(v: simd<u8, 16>, x: u8) -> u32 {",
      "  let m = (v == std.simd.u8x16.splat(x)) | !(v < 3u8)",
      "  std.simd.boolx16.bitmask(m & (v + 1u8 > ~v))",
      "}",
      "@overflow(wrap) fn g(v: simd<i32, 8>, w: simd<f64, 4>) -> simd<i32, 8> { let u = -w; if true { -v + (2i32 - v) } else { v } }"
    ]
  )
  assert contains?(text, "def f(v: u8x16, x: Int) -> Int")
  assert contains?(
    text,
    "lanes(\"==\", \"u8\", false, v, splat(\"u8\", 16, x))"
  )
  assert contains?(text, "flipped(\"bool\", lanes(\"<\", \"u8\", false, v, 3))")
  assert contains?(
    text,
    "lanes(\">\", \"u8\", false, lanes(\"+\", \"u8\", false, v, 1), flipped(\"u8\", v))"
  )
  assert contains?(text, "lanes(\"*\", \"f64\", true, w, -1.0)")
  assert contains?(text, "lanes(\"-\", \"i32\", true, splat(\"i32\", 8, 0), v)")
  assert contains?(text, "lanes(\"-\", \"i32\", true, splat(\"i32\", 8, 2), v)")
end

test "a bundle worked on in place, turned and read keeps its own kind and size"
  text = said_wide(
    [
      "fn f(mut a: simd<u32, 4>, b: simd<u8, 16>, n: u32) -> simd<u8, 16> {",
      "  a ^= a >> 3u32",
      "  a += 1u32",
      "  a = std.simd.u32x4.rotate_right(a, 7u32)",
      "  a = std.simd.u32x4.rotate_right(a, n)",
      "  a = std.simd.u32x4.rotate_left(a, n)",
      "  std.simd.u8x16.sat_add(b, b)",
      "}",
      "fn g(v: simd<u64, 2>, m: simd<bool, 2>) -> u64 { std.simd.u64x2.lane(v, 1u64) ^ std.simd.boolx2.bitmask(m) }"
    ]
  )
  assert contains?(
    text,
    "lanes(\"^\", \"u32\", false, a, lanes(\">>\", \"u32\", false, a, 3))"
  )
  assert contains?(text, unlines([", 1)"]))
  assert contains?(text, ", 25)")
  assert contains?(text, "(32 - bit_and(n, 31))")
  assert contains?(text, ", n)")
  assert contains?(text, "lanes(\"sat_add\", \"u8\", false, b, b)")
  assert contains?(text, "bit_xor(lane_at(\"u64\", v, 1), marks_bits(m))")
end

test "a bundle is told to a function that takes any type, one number beside it is of its kind, and its marks may fill a word"
  text = said_wide(
    [
      "fn same<T>(x: T) -> T { x }",
      "fn f(v: simd<f64, 4>, m: simd<bool, 2>, x: u64) -> bool {",
      "  let w = same(v * 2)",
      "  std.simd.boolx2.bitmask(m) < x",
      "}"
    ]
  )
  assert contains?(text, "lanes(\"*\", \"f64\", false, v, 2.0)")
  assert contains?(text, "(x: f64x4) -> f64x4")
  assert contains?(text, "below(marks_bits(m), x)")
end

test "a bundle is written into a list where it stands, and into a part lent out no further than the part"
  text = said_wide(
    [
      "fn f(mut xs: [u8], v: simd<u8, 16>, at: u64) {",
      "  std.simd.u8x16.store(v, mut xs, at)",
      "}",
      "fn g(mut xs: Vec<u32>, at: u64) {",
      "  let v = std.simd.u32x4.load_slice(xs.view_of(), at)",
      "  std.simd.u32x4.store_slice(v, mut xs.view_of_mut(), at)",
      "  let part = xs.slice_mut(4u64, 12u64)",
      "  std.simd.u32x4.store_slice(v, mut part, 2u64)",
      "}",
      "fn h(mut xs: Vec<u8>, v: simd<u8, 16>) {",
      "  std.simd.u8x16.store(v, mut xs.slice_mut(8u64, 40u64), 1u64)",
      "}"
    ]
  )
  assert contains?(text, "stored(\"u8\", xs, at, v)")
  assert contains?(text, "part(\"u32\", 4, xs, at)")
  assert contains?(text, "sure(((at + 4) <= ")
  assert contains?(text, "sure(((2 + 4) <= ")
  assert contains?(text, "(part_from__s4 + 2)")
  assert contains?(text, "sure(((1 + 16) <= ")
  assert contains?(text, "put_part(\"u32\", ")
end

test "a word on many numbers that nothing here means is refused by its name, and so is a kind no lane has"
  assert contains?(
    said_no(["fn f(v: simd<u64, 2>) -> u64 { std.simd.u64x2.odd(v) }"]),
    "the machine's word simd_odd"
  )
  assert contains?(
    said_no(["fn f(v: simd<f32, 8>) -> simd<f32, 8> { v + 1.0f32 }"]),
    "f32"
  )
end
