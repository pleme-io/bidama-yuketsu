# Casting Blood: from its source to machine code

Status: a program over several files, with enums, options, results, tuples,
methods, failures, parts of lists and types that take others, casts today.
62 of the 140 files of Blood's benchmarks do (2027-01-02). What keeps the rest out
is mostly Blood's own library: the steps below are the plan for it.

```mermaid
flowchart LR
  S[Blood source] --> U[utsusu: names, types, which function a call means]
  U --> V[forms for the VM: any program runs]
  U --> H[hagane: blue source with a type on every name]
  H --> C[kuzushi and chuuzou: machine code]
```

## What is shared

One part decides what Blood means, and two parts write it down.

| Question | Who answers | Used by |
|---|---|---|
| which file holds a name | the library's index (`hon`) | both |
| what a written type is, with its variables filled | `utsusu::settle` | both |
| which function a call or a method means, for which types | `utsusu::target`, split out of `user_call` | both |
| which definitions a program needs | the list `utsusu::wanted_at` keeps | both |
| how a value is held | `miyaku` for the VM, `hagane` for the compiler | one each |

`hagane` had its own small copy of the first three. Steps 1 to 3 took them away.

## Steps

| | Step | Done when |
|---|---|---|
| ✅ 0 | enums, `Option`, `Result`, types that take others, guards, `?` | Blood's own build, blue on the VM and blue compiled print the same |
| ✅ 1 | `target` split out of `user_call`; nothing else changes | every test of `utsusu` still passes |
| ✅ 2 | `hagane` starts at `main` and casts what it asks for, once for each choice of types | the eleven programs cast to the same source as before |
| ✅ 3 | functions that take types, methods, and files beside the one named | a program of two files with a generic function |
| ✅ 4 | the system layers a program is given, and the list words `clear`, `clone`, `is_empty` and `push_*` | a program that uses each prints what Blood's build prints |
| ✅ 5 | failures as values: `fail`, `try`, `catch`, `fails`, `??` | a program of every kind of failure prints what Blood's build prints, on the VM and compiled |
| ✅ 6 | a part of a list, `xs[a..b]`, with no copy; the clock; the arguments a program is given; tuples | `smhasher3-hash` prints what Blood's build prints, compiled |
| ✅ 7 | files, `defer` and `errdefer`, and a loop that is a value | a program of each prints what Blood's build prints, compiled |
| ✅ 7a | a part lent to be changed (`slice_mut`), the raw words on a buffer, numbers packed into bytes, text made of bytes, `sort` of whole numbers | a program of each prints what Blood's build prints, on the VM and compiled |
| ✅ 7b | `@overflow(wrap)`, and the parts of a list handed one by one to a closure (`par_for_chunks_mut`) | a program of each prints what Blood's build prints, on the VM and compiled |
| ✅ 8 | many numbers in one register (`simd`): the type, its operators and its words cast | `lz4` packs and unpacks five files to the bytes of Blood's build, compiled |
| ⏳ 8a | a list is told the size Blood gives its elements: `[u8]` is `List(u8)` | a compiled `lz4` holds a byte in a byte. ✅ the cast says so; ❌ the compiler does not act on it everywhere yet |
| ⏳ 8b | a closure given as a parameter | `markdown` |
| ⏳ 9 | `f32`, maps | `ray-tracer`, `order-book` |

## Failures (step 5)

A function that can fail answers a record: a tag, the answer, and the parts of
each failure it names. That is the form an enum has already, so nothing new is
needed after `hagane`.

| Blood | The form |
|---|---|
| `fail E { at: 3 }` | answers the record with the tag of `E` |
| `f()?` | asks the tag; where it is a failure, answers it as this function's own |
| `try { … } catch { E { at } => … }` | the same question, answered by the arm that names `E` |
| a function that names no failure | keeps its plain answer |

## A part of a list (step 6)

| Question | Answer |
|---|---|
| what it is | `retsu::slice(xs, from, count)`, with both ends held to the list first |
| what it costs | nothing where the part is only read: `kuzushi` looks at the list where it stands |
| who owns that | `kuzushi`, so every language that casts to blue has it, and Go's slices are next |
| a write through a part | Blood refuses it in the source, so no program that casts asks for one |
| a part lent where it is named, `f(mut xs[a..b])` | the same as `slice_mut` below |
| `for x in mut xs { x = … }` | a walk over the places of `xs`, each written back |
| a part that is kept | becomes a list of its own, where it is kept |
| a part lent to be changed, `xs.slice_mut(a, b)` | a name for the place: a write through it is a write to `xs` at `a + i`, held to `b - a`. Handed to a function, the part goes in and what comes back is put where it was |
| why that is sound | Blood lets no one else touch `xs` while the loan lasts |

## Blood's own memory (step 7a)

Blood's library fills raw buffers. Here a list is the buffer, so the words on
one are written again in plain Blood (`SAID`) and cast like any other function.

| Blood | The form |
|---|---|
| `v.items`, `Vec { items: b }` | the list itself |
| `std.buf.get`, `set`, `push`, `copy_from_slice`, … | the same on the list |
| `push_u32_le`, `store_u64_le`, … | a byte at a time |
| `std.bytes.to_str` | `text_reach`, which reads the bytes where they stand, then `text_of` |
| a writer over spare room (`SpareWriter`) | a value that holds the list and how far it is filled; what was written comes back to the list it was made from |
| `copy_within`, `fill` | the same on the list |
| `cap()` | ⚠️ the list's length, as Blood's own VM has it |
| `sort` of structs or floats | ❌ refused: Blood's own algorithm reads addresses |

## Many numbers at once (step 8)

Blood's `simd<u8, 16>` is one value here too, and the processor works on all of
it with one instruction.

| Blood | The form |
|---|---|
| `simd<u8, 16>` | the type `u8x16`, held in one register when compiled |
| `a + b`, `a < b`, `~a`, `v >> 3` | `taba::lanes`, told the kind; a question answers marks, `boolx16` |
| `std.simd.u8x16.load`, `swizzle`, `bitmask`, … | one word of `tsugiki/taba` each (`BUNDLED`), shared by every language |
| `store` into a part lent out | written into the list itself, and held to the part |
| `in_range`, `to_ascii_lower`, `min`, … | Blood's own bodies, cast like any other function |
| `f16`, `f32` lanes | ⚠️ the type casts; one number of it by itself is ❌ refused |

## What does not fit

| Blood | The form |
|---|---|
| `a + b` | held to its size; past it is a fault |
| the same in a function marked `@overflow(wrap)` | `haba::wrap_add`: it comes round again |
| `x.to_u8()`, past what fits | a fault |
| the same in a function marked `@overflow(wrap)` | the low places are kept, and a negation comes round too |
| a loop that carries values, `loop (k: u64 = n) { … continue(k2) … break v }` | a function that calls itself with them, and answers `v` |
| a name that blue reads as a number (`inf`, `nan`, `infinity`) | another name |

Until 2027-01-02 the cast did not read `@overflow(wrap)`, and such a function
stopped with a fault where Blood's goes on. Blood's own build was asked about
each row (0.0.26).

## Floats

Blood divides by zero, has a zero below zero and writes `1e16`. blue's `/`
refuses a zero and writes a float another way, so a cast asks for IEEE 754's
words: `haba::float_div`, `haba::float_rem` and `shousuu::spelled`. Until
2027-01-02 the cast used blue's own, and a program that met one of these got
another answer.

## Files and `defer` (step 7)

| Blood | The form |
|---|---|
| `std.sys.Fs.read`, `open`, `read_at`, `write_all`, … | short functions written in Blood, over six words of `kiban`; what the system says becomes the library's own `IoError` |
| `std.sys.Fs.write` | writes the file where it stands. ⚠️ Blood's writes a second file and renames it, so a crash in the middle leaves Blood's old file whole and not ours |
| `read_text`, `exists` | ❌ refused by name |
| `defer e` | `e` is written again at each way out: the end, `return`, `break`, `continue` and a failure, the last written first |
| `errdefer e` | the same, on a failure only |
| a `defer` that fails | its failure goes on, unless a failure is what is leaving |
| a constant a function makes | a name worked out once, before `main`; compiled, its numbers are in the program, as Blood puts them |
| a write at a place, `xs[i] = v` | a write at a place a guard has checked: past either end it stops the program, as Blood's does |

## Rules

- A form with no meaning here is refused by its name. It is never guessed.
- A program that casts prints what Blood's own build prints, byte for byte, or
  it does not count.
- What one value is held as is decided in `hagane` or after it, never in
  `utsusu`.
