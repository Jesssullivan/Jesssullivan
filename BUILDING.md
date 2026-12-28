# Building the page

`README.md`, `segments.json` and the SVG files in `img/` are the output of a program. Do not edit them by hand.

1. Change the data in `data/`, or the program in `src/` and `page/`.
2. Run `just write`. It builds the page and puts it in place.
3. Run `just check`.
4. Commit the source and the page together, signed.

The build needs Nix with flakes on x86-64 Linux, and nothing else from the host.

## Steps

The program is written in [Rattle](https://github.com/anthropics/rattle), a research preview. `flake.nix` pins Rattle, the Rust toolchain and Nixpkgs by revision, and `flake.lock` pins each by hash. Each step is a Nix derivation. It runs in the Nix sandbox with no network, and stops if it finds a network or no sandbox.

| Step | What it makes | When it runs again |
|---|---|---|
| `antt` | AnTT, the proof assistant that runs Rattle's reference compiler | A pin changes |
| `library` | The compiled steps of Rattle's library | A pin or `os/` changes |
| `program` | The page's program | A file in `src/` or `page/src/` changes |
| `page` | `README.md`, `segments.json` and the figures | The program or the data changes |

The first build runs all four and takes about two hours. After that, a change to the program takes about ten minutes, and a change to the data about one.

## Tests

`just check` runs these with `nix flake check`.

| Test | What fails it |
|---|---|
| `page` | The page is not the one that `page/specs/Lib.antt` describes for `segments.json`, its links are not that file's in order or an address is not in the data. AnTT finds the first two and `jq` the third |
| `committed` | A committed page, segment list or figure differs from the build by a byte |
| `proof-refusals` | AnTT accepts a page with an added link, a spec that writes a link or an address that the data lacks |
| `refusals` | The program accepts data that breaks a rule, or writes a file when it stops |
| `outputs` | A figure loads something or has no matching dark form, an image on the page is not a file here, or a dash, a phone number or a second mail address is in an output |
| `twin` | The same logic compiled by `rustc`, which checks borrows and overflow, writes other bytes |
| `scripts` | `shellcheck` or `actionlint` finds a fault |

The program's own source is not proved. That needs Rattle's full compiler, which this build does not make. AnTT compiles the program and checks no borrow, no contract and no overflow in it. The `twin` test covers the first and the last on the page's own data.

## Data

`just import` reads each address that the data cites and tests the data against it. An address that leads to another host fails, because a sign-in page answers too. It then writes the date. It reads the network, so it is no part of the build. No schedule runs it.

## Workflow

`.github/workflows/verify.yml` runs `nix flake check` on each push and writes nothing. It uses no runner of GitHub's own, and it is skipped until the repository variable `GF_LANE` names a lane. The workflow installs nothing, so that lane has to have Nix with flakes and allow the Nix sandbox.

A pull request from a fork can bring a workflow of its own, which this file cannot stop. Before `GF_LANE` is set, set the repository's approval for fork pull requests to all outside contributors.

## Licences

| Part | Terms |
|---|---|
| The six colours in `data/palette.json` | From [the xoxd.ai brand kit](https://xoxd.ai/brand). No mark, wordmark, crest or font file of the kit is used here |
| Rattle, whose library is compiled into the program | Apache License 2.0, copyright 2026 Anthropic PBC. Its source is fetched by hash and is not in this repository |
| `img/heron.png` | The photograph is Jess Sullivan's own. She has stated no licence for it |
