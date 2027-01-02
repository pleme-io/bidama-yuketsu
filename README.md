# bidama-yuketsu 輸血 — Blood programs run by blue

yuketsu reads the source of the [Blood](https://github.com/anomalyco/blood)
language and makes it blue. No part of Blood's toolchain takes part. blue never
loads this package: it is built with blue and is not a part of it.

| Package | What it holds |
|---|---|
| [`tsugiki`](https://github.com/pleme-io/bidama-tsugiki) 接ぎ木, its own repository | what any absorbed language needs: control flow, number widths, a parse store, freezing, the host |
| `bidamas/yuketsu` 輸血 | Blood itself: its grammar, its names, its types and its words |
| `layers/` | parts of Blood's library, written in Blood, that replace its machine code by name; `at/AXIS/POSITION` holds only at that position |

## Use it

Blood's source is not in this repository. The counts in blue's `docs/BLOOD.md` are for this one:

```text
git clone --filter=blob:none --no-checkout https://github.com/anomalyco/blood blood
git -C blood sparse-checkout set std skills
git -C blood checkout 63957438838641e0ab7f2f815806e92fcb69530c
```

```text
export YUKETSU_LIBRARY__DIR=$PWD/blood/std          # the switch: unset, nothing of Blood is read
export YUKETSU_LIBRARY__LAYERS=$PWD/layers
blue run main.b - FILE                          # run the tests of a file
blue run main.b run - FILE ARGS                 # run a program
blue run main.b cast FILE > out.b               # the same program as blue source, to compile
blue run main.b freeze - FILE OUT               # write it as a blue program
```

`nix run .#blood -- run - FILE` is the same program from the flake.

Try `blood/skills/blood/examples/hello.blood`. The first run reads the whole library (13 s); with
`YUKETSU_STORE__DIR` set, the next takes about 1 s (measured 2026-12-30).

`-` means the library of the settings. A path in its place is a shelf made by
`blue run main.b index FILES.txt LAYERS… > shelf.tsv`.

## Settings

Off by default. They live in `~/.config/yuketsu/yuketsu.yaml`, or in the environment.

| Setting | Default | What it does |
|---|---|---|
| `library.dir` | unset | the folder of Blood's own library |
| `library.layers` | unset | the layers that win over it, with `:` between them: files, or a folder. In a folder, `at/AXIS/POSITION.blood` holds only at that position of `at` |
| `store.dir` | unset | keeps each parsed file by its content |
| `run.packages` | unset | the folder of Blood's own packages |
| `run.items` | `134217728` | the most items one list may be made with; a longer one ends its test by name |
| `run.wait_ms` | `20000` | the longest a test waits for a peer; a program waits as long as it takes |
| `run.traced` | `false` | names the calls that lead to a refusal |
| `run.like` | `blue` | `blood` takes Blood's own position on every axis below |
| `at.memory` | `values` | what a pointer is: `addressed` gives it a number, as the full count does |
| `at.numbers` | `vm` | `native` makes machine code of number loops, on x86-64 Linux |
| `at.text` | `utf8` | `bytes` lets a text hold bytes that are no characters |
| `at.tasks` | `turns` | what a task runs on: `coroutines` runs Blood's own task library |
| `run.forms` | `false` | prints each lowered form |

## What it does not do

- ❌ It does not run Blood's checker: it accepts some programs that Blood refuses.
- ❌ Nothing runs at the same time as something else. Tasks take turns, as in Blood's own test engine. With `YUKETSU_AT__TASKS=coroutines` each has a stack of its own; at the default, two that wait for each other are refused by name.
- ❌ It makes no machine code for a program, so a program that measures its own machine (heap bytes, instruction counts, the width of the thread pool) sees other numbers.
- ❌ A program cannot signal another program, handle a signal itself, or wait on a named pipe.
- ❌ Addresses are off by default; `YUKETSU_AT__MEMORY=addressed` gives them. A program that needs what is missing stops with its name.

## Develop

```text
blue test bidamas/yuketsu/yuketsu.b     # one package
blue test spec/check.b                  # the spec against the code
nix flake check                         # every check
```

The spec comes first: [spec/README.md](spec/README.md). After an edit, `blue lock --keep .`
writes the lock and `nix run .#regen` writes the catalogue. `bidamas/`, `layers/`, `spec/`,
`docs/`, the baseline in `gen/` and the locks belong to this repository; the other files are
rendered by repo-forge from this repository's row in its `repos.lisp`.

The way to absorb another language: [bidama-tsugiki, docs/ABSORB.md](https://github.com/pleme-io/bidama-tsugiki/blob/main/docs/ABSORB.md).

The names and signatures in `layers/` follow Blood's standard library, which is
MIT licensed: [layers/LICENSE](layers/LICENSE).
