# yuketsu 輸血 — Blood programs run by blue

yuketsu reads the source of the [Blood](https://github.com/anomalyco/blood)
language and makes it blue. No part of Blood's toolchain takes part. blue never
loads this package: it is built with blue and is not a part of it.

| Package | What it holds |
|---|---|
| `bidamas/tsugiki` 接ぎ木 | what any absorbed language needs: control flow, number widths, a parse store, freezing, the host |
| `bidamas/yuketsu` 輸血 | Blood itself: its grammar, its names, its types and its words |
| `layers/` | parts of Blood's library, written in Blood, that replace its machine code by name |

## Use it

```text
export YUKETSU_LIBRARY__DIR=…/blood/std          # the switch: unset, nothing of Blood is read
export YUKETSU_LIBRARY__LAYERS=layers/shapes.blood:layers/in_turn.blood:layers/host.blood:layers/ciphers.blood
blue run main.b - FILE                          # run the tests of a file
blue run main.b run - FILE ARGS                 # run a program
blue run main.b freeze - FILE OUT               # write it as a blue program
```

`-` means the library of the settings. A path in its place is a shelf made by
`blue run main.b index FILES.txt LAYERS… > shelf.tsv`.

## Settings

Off by default. They live in `~/.config/yuketsu/yuketsu.yaml`, or in the environment.

| Setting | Default | What it does |
|---|---|---|
| `library.dir` | unset | the folder of Blood's own library |
| `library.layers` | unset | the layers that win over it, with `:` between them |
| `store.dir` | unset | keeps each parsed file by its content |
| `run.packages` | unset | the folder of Blood's own packages |
| `run.traced` | `false` | names the calls that lead to a refusal |
| `run.forms` | `false` | prints each lowered form |

## What it does not do

- ❌ It does not run Blood's checker: it accepts some programs that Blood refuses.
- ❌ It has no addresses, no sockets and no real threads. A program that needs one stops with the name of what is missing.

The way to absorb another language: [docs/ABSORB.md](docs/ABSORB.md).

The names and signatures in `layers/` follow Blood's standard library, which is
MIT licensed, copyright its authors.
