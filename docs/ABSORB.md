# Absorb the next language

Up: [README](../README.md) · Doctrine: [`theory/TSUGIKI.md`](https://github.com/pleme-io/theory/blob/main/TSUGIKI.md) · Worked example: `bidamas/yuketsu` (Blood)

```mermaid
flowchart LR
  T[source text] --> K[kumu<br/>a tree] --> U[utsusu<br/>blue's own forms]
  U -->|live| R[run, each definition at its first call]
  U -->|frozen| Z[touketsu<br/>a blue program]
  G[tsugiki<br/>shared by every guest language] --> U
  G --> R
  L[layers<br/>parts of the guest's library, replaced by name] --> U
```

## What you get, and what you write

| Part | Who has it | Where |
|---|---|---|
| Return, break, failure, trap, cleanups | ✅ shared | `tsugiki/nagare` |
| Integers and floats of a fixed width | ✅ shared | `tsugiki/haba` |
| A parse kept under the hash of its text | ✅ shared | `tsugiki/kura` |
| A lowered program written as a blue program | ✅ shared | `tsugiki/touketsu` |
| Files, streams, pipes, sockets, clock, other programs | ✅ shared | `tsugiki/yado` |
| Which open files, sockets and clocks are ready | ✅ shared | `tsugiki/mihari` |
| Tokens and grammar | ❌ you write it | `yuketsu/yomu`, `yuketsu/kumu` |
| Names to files | ❌ you write it | `yuketsu/hon` |
| Tree to forms | ❌ you write it | `yuketsu/utsusu` |
| Words of its standard types | ❌ you write it | `yuketsu/miyaku` |
| Tasks run in turn, vectors as lists | 🟡 still tied to Blood | `yuketsu/junban`, `yuketsu/taba` |

## The order that worked

1. **Parse the whole tree of its own source first.** The parse rate is the first honest number.
2. **Lower at the first call.** A gap then costs one test, not the program.
3. **Refuse by name.** Each gap raises `:guest_missing` with the word that is missing. The tally of those names is the work list.
4. **Run its own tests.** They are the specification. Compare output byte for byte with the real compiler.
5. **Replace the machine by name.** Write a layer in the guest language over the few functions that touch memory or the kernel.
6. **Freeze last.** The frozen program starts at once.

## Traps we paid for

| Trap | Rule |
|---|---|
| A local variable had the name of a type, and 45 tests failed | a local name always wins |
| `0.0 - x` loses the sign of zero | negate with `x * -1.0` |
| Two workers wrote one cache file | a random name, then a rename |
| A new field in the tree was not in the list of names | each run parsed the file again; raise `FORM` and add the name |
| A test read the guest's own memory layout | count those tests apart; they are not a gap in the language |
| Text with control characters froze wrong, so one file gave 55 of 110 frozen and 108 live | run a sample live and frozen before a full count |
