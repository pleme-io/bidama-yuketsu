# Casting Blood: from its source to machine code

Status: a program over several files, with enums, options, results, methods and
types that take others, casts today. One that uses most of Blood's own
library does not: the steps below are the plan for it.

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
| ⏳ 6 | a part of a list, `xs[a..b]`, with no copy | 48 benchmark files take one; then `smhasher3-hash` |
| ⏳ 7 | the machine's words of Blood's library, files and arguments | `lz4` |
| ⏳ 8 | `f32`, tuples, maps | `ray-tracer`, `order-book` |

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
| what it is | the list, where the part begins and how long it is: three values, no copy |
| which function takes one | each function is cast once for a whole list and once for a part, by what it is given, as it is for types |
| who owns it | `kuzushi`, since Go's slices are the same thing |
| what it needs of the compiler | `take` and `drop` where a part is kept as a list of its own (`truncate`, `pop`) |

## Rules

- A form with no meaning here is refused by its name. It is never guessed.
- A program that casts prints what Blood's own build prints, byte for byte, or
  it does not count.
- What one value is held as is decided in `hagane` or after it, never in
  `utsusu`.
