# Casting Blood: from its source to machine code

Status: a program in one file with enums, options, results and types that take
others casts today. A program over several files, or one that uses Blood's
library, does not: the steps below are the plan for it.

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

`hagane` has its own small copy of the first three today. Each step below
takes one away.

## Steps

| | Step | Done when |
|---|---|---|
| ✅ 0 | enums, `Option`, `Result`, types that take others, guards, `?` | Blood's own build, blue on the VM and blue compiled print the same |
| ✅ 1 | `target` split out of `user_call`; nothing else changes | every test of `utsusu` still passes |
| ⏳ 2 | `hagane` starts at `main` and casts what it asks for, once for each choice of types | the eleven programs cast to the same source as before |
| ⏳ 3 | functions that take types, methods, and files beside the one named | a program of two files with a generic function |
| ⏳ 4 | Blood's own library, cast from its source: bytes, text, parts of a list | `lz4` and `smhasher3-hash` |
| ⏳ 5 | `f32`, tuples, maps | `ray-tracer`, `order-book` |

## Rules

- A form with no meaning here is refused by its name. It is never guessed.
- A program that casts prints what Blood's own build prints, byte for byte, or
  it does not count.
- What one value is held as is decided in `hagane` or after it, never in
  `utsusu`.
