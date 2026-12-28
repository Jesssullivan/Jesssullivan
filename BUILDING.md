# Building the page

`README.md`, `segments.json`, the SVG files under `img/` and `built/Built.antt` are the output of a program. Do not edit them by hand.

1. Change the data in `data/`, or the program in `src/`, `kit/src/` and `page/`. After a change to `kit/src/`, run `just kit-lock`.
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
| `program` | The page's program | A file in `src/`, `kit/src/` or `page/src/` changes |
| `page` | `README.md`, `segments.json`, the figures, the chips and the day's certificate | The program or the data changes |

The first build runs all four and takes about two hours. After that, a change to the program takes about ten minutes, and a change to the data about one.

## Tests

`just check` runs these with `nix flake check`.

| Test | What fails it |
|---|---|
| `page` | The page is not the one that `page/specs/Lib.antt` describes for `segments.json`, its links are not that file's in order or an address is not in the data. AnTT finds the first two and `jq` the third |
| `committed` | A committed page, segment list, figure or certificate differs from the build by a byte |
| `proof-refusals` | AnTT accepts a page with an added link, a spec that writes a link or an address that the data lacks. Or it accepts a certificate with a name over another mark, two names that meet, sums that do not add up, a faint ink or a claim left out |
| `refusals` | The program accepts data that breaks a rule, or writes a file when it stops |
| `outputs` | A figure loads something, has no ground, has no matching dark form or moves with no rule for reduced motion. The chart names a repository that the snapshot lacks. An image on the page is not a file here. A dash, a phone number or a second mail address is in an output |
| `daily` | The day's recipe commits a path outside its scope, commits on a day with no new data, or pushes an unsigned commit |
| `kit-lock` | `kit.lock.json` is not the lock of the files in `kit/src/` |
| `twin` | The same logic compiled by `rustc`, which checks borrows and overflow, writes other bytes |
| `scripts` | `shellcheck` or `actionlint` finds a fault |

The program's own source is not proved. That needs Rattle's full compiler, which this build does not make. AnTT compiles the program and checks no borrow, no contract and no overflow in it. The `twin` test covers the first and the last on the page's own data.

## Kit and figures

`kit/src/` is a crate of its own: a reader of JSON, text, dates, whole number arithmetic, a palette of roles, a figure as a list of marks, the SVG that it gives and a writer of certificates. A figure names roles and never a colour, so one figure gives its light file and its dark file. `kit.lock.json` holds the sha256 of each file. Another repository takes the kit by copying those files with the lock.

`data/palette.json` gives each role a light and a dark ink. Seven roles are pixels of `img/heron.png`, with their coordinates. The program stops with status 22 when a text ink is under 4.5 to 1 against its ground, or a mark under 3 to 1.

| Figure | What it draws | Its values as text |
|---|---|---|
| `hello` | Her lines, typed one glyph at a time | The folded list under it |
| `map` | Her public repositories, placed by shared topics and language | The two tables and the folded list under it |
| `year` | A cell for each day of the last year, and the heron walking to today | The table of months |
| `work` | A row for each role, by year | The table under it |
| `upstream` | A mark for each merged pull request, by day | The table under it |
| `learning` | Her equation | Its alt text |
| `img/chips/` | One pill for each chip of the data | Its alt text |

A figure that moves holds a still form, which a reader who asks for less motion gets. What is written into the file is the finished state, so a viewer that plays nothing shows that.

## What is proved

AnTT checks two things on each build, and the build has no output until it accepts both.

| Claim | How |
|---|---|
| The page's links are the addresses of its link segments, in order, with no others | Proved for every clean page, in `page/proofs/Reading.antt` |
| `README.md` is the page of `segments.json` | Computed on each build, by `page/check.sh` |
| On the chart, each mark and each name is on the canvas, no two names meet and no name covers another repository's mark | Computed on each build from `built/Built.antt`, by `figure/check.sh` |
| Each month's count is the sum of its days, and the year's count is the sum of the months | The same |
| Each text ink reaches 4.5 to 1 against its ground and each mark 3 to 1 | The same |
| A cell of the year's grid is on the canvas and touches no other, for every column under 53 and row under 7 | Proved for every input, in `figure/src/Layout.antt` |

The certificate holds the boxes and the numbers as the program states them. The program draws from the same values, but no proof ties the bytes of an SVG file to its certificate. That each address is in the data, that each name on the chart is a public repository and that the light and dark files hold the same shapes are tests.

## Data

`data/profile.json` holds the words, the links and the roles. Each sentence names its source. `data/snapshot.json` holds what GitHub and her blog show on one day: her public repositories, a year of her public calendar, her merged pull requests in the projects that the profile lists and her five newest posts. It names no private repository and no fork.

`just import` writes the snapshot with no login, so it reads only what a signed-out reader can. It then tests each sentence given word for word against its source. It exits 5 when a read fails and nothing has changed. It exits 6 when the snapshot is written and a sentence no longer holds. It reads the network, so it is no part of the build.

## The daily build

`just daily` runs `tools/daily.sh` in a clone of its own, on a host of hers. It reads the public data again, builds, runs every test and makes one signed commit of `data/snapshot.json` and the built files. It pushes that commit to main, never forced.

| Exit | What happened |
|---|---|
| 0 | A commit was pushed, or the day brought no new data |
| 3 | The clone was not clean at its branch's head, or a path outside the day's scope changed. Nothing is committed |
| 4 | The build, a test, the commit or the push failed, or the plan named the compiler |
| 5 | The read failed and nothing changed |
| 6 | A commit was pushed, and a sentence given word for word no longer holds at its source |
| 7 | A private repository's name is in what the day adds, or the names could not be read |

A change to the program, the kit, the words or `data/profile.json` cannot pass the scope rule, so it takes a pull request and a review. `just fresh` fails when the data that main shows is more than two days old.

## Workflow

`.github/workflows/verify.yml` runs `nix flake check` on each push and writes nothing. It uses no runner of GitHub's own, and it is skipped until the repository variable `GF_LANE` names a lane. The workflow installs nothing, so that lane has to have Nix with flakes and allow the Nix sandbox.

A pull request from a fork can bring a workflow of its own, which this file cannot stop. Before `GF_LANE` is set, set the repository's approval for fork pull requests to all outside contributors.

## Licences

| Part | Terms |
|---|---|
| The colours in `data/palette.json` | The role `fourth` is from [the xoxd.ai brand kit](https://xoxd.ai/brand). No mark, wordmark, crest or font file of the kit is used here. The ground is GitHub's page colour. The other roles are pixels of `img/heron.png` |
| Rattle, whose library is compiled into the program | Apache License 2.0, copyright 2026 Anthropic PBC. Its source is fetched by hash and is not in this repository |
| `img/heron.png` | The photograph is Jess Sullivan's own. She has stated no licence for it |
