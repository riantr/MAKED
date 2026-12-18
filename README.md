# MAKED

![maked](maked.png)

[![mooncakes](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fmooncakes.io%2Fapi%2Fv0%2Fmodules%2Friantr%2FMAKED&query=%24.version&label=mooncakes&prefix=v)](https://mooncakes.io/docs/riantr/MAKED)
[![release](https://img.shields.io/github/v/release/riantr/MAKED)](https://github.com/riantr/MAKED/releases)
[![license](https://img.shields.io/github/license/riantr/MAKED)](LICENSE)

**An adversarial knowledge loop that shows its working.**

Current release: **v0.1.12** — published as [`riantr/MAKED`](https://mooncakes.io/docs/riantr/MAKED@0.1.12) on mooncakes.io.

MAKED is a five-domain ring — **Model → Data → Experience → Attack → Knowledge** — in which
each domain is the adversarial overcoming of the one before it. The loop is driven by a
*transition table*: which slot can push a position is answered by the table, never by a
hard-coded guess, and a position the table cannot move is reported as blocked rather than
silently skipped.

One ring: **34 positions × 8 slots × 272 rules**. One subject per domain, one group
across the domains (20 states), one society for the collective (13 positions × 8 phases
× 28 transitions). And **262 mutations** across the three suites, every one of which has
to be accounted for — 261 killed by the tests, one deliberately equivalent.

Three layers sit on that ring:

| Layer | What it is |
|---|---|
| **Subject** | One state machine per domain — 34 positions × 8 slots × 272 rules, of which 228 have no way out |
| **Group** | Group states computed across the domains — Scattered → Converging → Common Tongue → Settled (20 states) |
| **Society** | The collective as a communicative whole — 13 positions × 8 phases × 28 transitions, from [riantr/pyroduct](https://mooncakes.io/docs/riantr/pyroduct@0.1.35) |

The state machine is `riantr/pyroduct@0.1.35`. The front end is
[rabbita](https://mooncakes.io/docs/moonbit-community/rabbita@0.18.0), the server is a
Flask-style micro-framework on [moonback](https://mooncakes.io/docs/moonbitlang/moonback@0.9.0),
and the storage is SQLite.

Everything a person would want to change is a **file**: the machine, the table that says what
a document means, the words for the collective, and the corpus the documents come from.
Everything another agent would want to drive is a **tool**: MAKED speaks the Model Context
Protocol over stdio or HTTP.

## Features

* **A five-domain ring**

  Model → Data → Experience → Attack → Knowledge, in that order, each domain
  initialising independently; the starting domain is one request away.

* **Drive slots from the transition table**

  Of the 272 position/slot pairs, 228 are `Block`; the loop reports "no way
  out" instead of pretending to move.

* **Undecided branches stay undecided**

  When the table offers several successors and none is preferred, MAKED lists
  them and lets the caller choose, and says which kind of edge each one is.

* **The reader chooses how the loop runs**

  The panel says which mode is in force (structured, which follows the ring, or
  free, which lets any slot drive) and lets the reader change it; a run can
  also be started again from any domain of the ring.

* **Your own records, and your own corrections**

  A record in the workspace can be written, corrected in place and removed; a
  correction keeps the record's number, its time and its place in the
  workspace's order.

* **The pages say what you say**

  A page can be corrected in place: the page keeps its place in the navigation,
  the correction is in the language you wrote it in, and it is still there
  after the server restarts.

* **The machine is a file, and you can change it while the server runs**

  A model file (JSON or YAML) with its own domains, positions, slots and rules;
  `MAKED_MODEL` names it, and the index page's machine panel swaps the running
  machine for another one without a restart.

* **The mapping table is a file**

  The rules that say what a document means, read top down, first match wins;
  `MAKED_RESEARCH` names it.

* **The corpus is yours**

  A corpus of arxiv, of an RSS feed, or of your own folder of `.txt`, `.md`,
  `.markdown`, `.pdf` and `.json` files; `MAKED_CORPUS` names it.

* **The corpus says what it did not read**

  A corpus of two hundred read as twenty is not a corpus of twenty, so the
  panel, the drive and the causal estimate all say how many the corpus holds
  and how many were read.

* **The collective**

  The Society layer, with its 13 positions, 28 transitions and 8 phases; the
  English words are a file, so `MAKED_SOCIETY` can change them.

* **The collective's words are checked**

  A vocabulary that names a position the machine does not have is a gap, and
  the gaps are reported rather than papered over.

* **Causal estimates that say what they rest on**

  DoubleML, with the treatment, the outcome, the controlled variables, the
  balance table, the overlap and the sensitivity all reported.

* **Two scanners' reports, joined**

  `GET /api/duel` reads two rounds' reports and says where the two sides do not
  agree: the sites only one side reported, and the sites both reported and
  judged differently.

* **A round you can measure**

  One analyser's policy says what its rules mean in which directory; the round's
  findings are written into the ledger as documents, each one takes a ruling, and
  the measurement says what the analyser's own low-confidence band does to the
  chance of a false-positive ruling — holding the finding's class constant, and
  reporting the interval, the balance, the overlap and the sensitivity beside it.

* **Explorations you can take away**

  Named sessions whose every step records why it was possible; replay, branch,
  rename, and export as Markdown or JSON.

* **Two languages, written not translated**

  The loop, the timeline, the measures, the exported document and the pages
  themselves all answer in English or Chinese; the Chinese is the table's own
  wording.

* **An agent's server**

  The Model Context Protocol (2026-07-28) over stdio or HTTP, seven tools,
  every answer in sentences.

* **A discovery document**

  `GET /api/agent`, for an agent that does not speak the protocol: the same
  seven tools, the instructions, and the plain HTTP endpoints.

* **A browser front end**

  A rabbita single-page app served by the same process as the API; no second
  web server, no CORS configuration.

* **A file that cannot be read stops the start-up**

  A half-read machine answers every request confidently and wrongly, which is
  the worst thing a server can do.

## What you get

MAKED is a MoonBit module that ships two packages and three executables, and
it is used in three ways: as a library, as a server, and as an agent's server.

| You use | You get | Shape |
|---|---|---|
| `riantr/MAKED/backend` (native) and `riantr/MAKED/frontend` (js) | the loop, the API and the storage; the single-page app | two MoonBit packages |
| `cmd/server` | the API and the browser app in one process | HTTP |
| `cmd/mcp` | the agent's server | Model Context Protocol 2026-07-28, over stdio or HTTP |
| `GET /api/agent` | the discovery document: the seven tools, their argument schemas, the HTTP endpoints, the four files | JSON |
| `GET /api/model` | the machine as data: the domains, the positions, the slots, and the rule for every pair | JSON |
| `GET /api/sessions/:id/export` | one exploration, taken away | Markdown or JSON |

Every one of those is an explicit value, or a pure function of the files MAKED
runs on: there is no hidden global state and no clock in the answers, which is
why `moon test` can assert on them and why the gates can hold this document to
the tree.

The server and the agent's server are executables in this repository rather
than packages, because they are applications: they open a database and they
listen on a port.

## Capabilities and boundaries

The loop, the API, the storage, the pages and the agent's server — that is the
whole surface. What follows is what each part does and where it stops, so that a
reader can tell before building on it whether a gap is one they can live with.

| Area | What it does | Where the boundary is |
|---|---|---|
| The loop | moves a position when the transition table says it may, and names the rule that said so | it never guesses: a pair the table cannot move is `Block`, and a branch the table declines to choose between stays undecided until you name a target |
| The machine | reads a machine file, runs on it, and can be swapped while the server runs | it is data and not a program: the only way to make a blocked pair move is to change the file |
| The corpus | reads arxiv, an RSS feed, or a folder of your own files | it reads the corpus it is given and nothing else — it does not search, and it does not follow a link out of a document |
| The collective | the society layer, with its own vocabulary file and the gaps it reports out loud | the vocabulary file is written in English; the Chinese names it answers with are pyroduct's own |
| The causal estimate | DoubleML: the treatment, the outcome, the controlled variables, the balance table, the overlap and the sensitivity | it is an estimate over the corpus you gave it, and it reports what it rests on rather than a conclusion |
| A scanner round | the duel, the classifier and the flywheel: two readings joined, one analyser's policy read, the round's findings written down, ruled on and measured | it runs no scanner and judges no code: the reports are written down by the round, the rulings by whoever makes them, and this reads the two and does the arithmetic |
| The pages and the workspace | ten pages, and records you write, correct and remove | there is no auth: anyone who can reach the port can read and delete every entry |
| The agent's server | seven tools over the protocol, and the same questions over plain HTTP | it answers for this server alone — it is not a client of anybody else's |
| The browser app | one single-page app that routes among the ten pages, served by the same process | no second web server and no CORS configuration: the API and the pages are one origin |

### What is not implemented

The absences a reader should know about before they build on this:

- **No authentication and no authorisation.** `backend/api.mbt` says so at the top of
  the file. It is the first thing to change before the server is exposed beyond a local
  process.
- **No calls to any model.** Nothing in the tree talks to a language model: there is no
  provider client, no API key and no prompt anywhere in it. The machine is a transition
  table and the sentences are written in the source, not generated. That is what makes
  the answers reproducible, and it is also why the loop cannot improvise.
- **Two languages, not a localisation framework.** English and Chinese, and the interface
  answers in one of them. A third language is a new vocabulary file and a new set of
  words in the source: the switch itself is a two-case enum.
- **No hosted demo.** Nothing in the tree puts MAKED on a public host. The
  `Dockerfile` and `docker-compose.yml` run it locally, and the ways in are those or
  `moon run` from source.
- **No second machine to be measured against.** The loop is one machine over one corpus,
  and the duel joins two *readings* of the same sites rather than two machines: MAKED
  runs no scanner, so two scanners' reports are two corpora it reads and joins, not two
  machines it drives side by side.
- **No streaming.** Every answer is a complete answer, and the export is a whole
  document rather than the beginning of one.

## Install

### As a MoonBit package

```bash
moon add riantr/MAKED
```

Then add the package you want to your `moon.mod`:

```moonbit nocheck
///|
import {
  "riantr/MAKED/backend@0.1.12" @maked,
}
```

MAKED ships two packages: `riantr/MAKED/backend` (native — the loop, the API and the storage)
and `riantr/MAKED/frontend` (js — the single-page app). The server and the agent's server are
executables in this repository rather than packages, because they are applications: they
open a database and they listen on a port.

### As an application

The first barrier in this project is not the code, it is the installation: a MoonBit
toolchain, a C toolchain, and a build step. If you only want to *look* at MAKED, you should
have to install none of that.

```bash
docker compose up --build
```

Then open <http://127.0.0.1:8080/>. The image holds the server and the browser files it
serves; the database is created and seeded on first run and lives in a named volume, so your
records survive the container being replaced.

The image is also published, so the clone is not needed either:

```bash
docker run --rm -p 8080:8080 -v maked-data:/data ghcr.io/riantr/maked:latest
```

> A package on ghcr.io is private until someone says otherwise, and only the owner can say
> it: **Settings → Package settings → Change visibility → Public**, once, for `riantr/maked`.

The release workflow also builds a ready-to-run build for three platforms, with the browser files
beside the executable:

| Platform | Asset |
|---|---|
| Linux x86-64 | `maked-<version>-linux-x86_64.tar.gz` |
| macOS (Apple Silicon) | `maked-<version>-macos-arm64.tar.gz` |
| Windows x64 | `maked-<version>-windows-x64.zip` |

Unpack it, run the executable in that directory, and open <http://127.0.0.1:8080/>.
The agent's server is in the same directory, for an agent that drives MAKED instead of a
person. `RUN.txt` inside the archive says the same thing. Downloads:
<https://github.com/riantr/MAKED/releases>

**v0.1.10 carries all three archives**, and the macOS one is the first this project
has ever shipped. v0.1.9's page carries two of the three: its Linux and Windows
archives are attached, and the macOS archive was never built. This account was not the
reason: the workflow asked for the `macos-14` label, GitHub had retired the
configuration that label resolved to, and the job was cancelled before it ran a single
step — "The configuration 'macos-14-arm64-us-default' is not supported". The workflow
now asks for `macos-15`, the arm64 label GitHub offers today. Arm64 is not a
preference: the toolchain installer recognises "Darwin arm64", "Linux x86_64" and
"Linux aarch64" only, so the Intel macOS runner GitHub also offers, `macos-15-intel`,
fails with "Unsupported platform".

The label was shown to schedule a runner on this account before anything was built on
it. A probe run (48926744393) dispatched the publish workflow with a tag that does not
exist: the macOS leg was given a `macos-15` runner — the arm64 label, the one this
account offers — and a job with thirteen steps to work through, where the retired label
had given no runner at all. The probe published nothing: the checkout of the
missing tag fails first, and every later step waits on the publish job, so
nothing reached the registry and no release was created. What it settled is one
thing: the runner is there. The build ran on that runner in the release
(48934475885), and `maked-0.1.10-macos-arm64.tar.gz` is on the page.

The archive is not coming from v0.1.9's tag, and a re-run cannot bring it: a re-run uses
the workflow as it was committed at the tag, which still asks for `macos-14`, and that
source pins a dependency the current toolchain refuses to compile — the 0.2.4 sqlite3
release fails with `Error: [4036]` (see **What the release was checked on**). The next
release had to be cut from a tree that compiles, and v0.1.10 is it.

The workflow now attaches whatever the platform builds produced, so one missing runner
can still fail its own platform but can no longer take the other archives down with it —
v0.1.9's page is the one that predates that change, and it is the page that carries two
archives of three. The workflow is what this table describes; the state of one release
page is a fact about that page, and it is written down here rather than left for a
reader to discover.

### What the release was checked on

`moon 0.1.20261207` (`moonc v1.0.0-rc2+ca74ebe6d`) — the toolchain this tree is written
against, and the one every number in this file was measured on.

The workflow installs the toolchain from the official install script, which
serves the **current** release, so the runner's version moves with it. The
tree and the toolchain move together: when upstream changed the spelling of
`derive`, the tree was reformatted to the new one rather than pinned to the
old, because a pinned toolchain is not installable — the release server
publishes `latest` and `nightly`, and every versioned path answers 403.

That is the toolchain this release was **verified** against, not a tested
**minimum**: no older toolchain has been exercised here, and quoting a lower
bound nobody ran would be a claim, not a fact.

Every push to `master` and every pull request is checked by six jobs:

| Job | What it does |
|---|---|
| `Test` | the backend and the frontend suites, and this file's numbers against the tree |
| `Gates` | the contract tests, the component tests, the static analysis, the dynamic analysis, the dependency check, and the two document gates |
| `Build (native)` | the server and the agent's server, compiled |
| `Build (js)` | the browser bundle |
| `Integration` | the suite against a server that is really running |
| `Container` | the image, built, started and asked a question |

The release is a second workflow, and it runs on a tag rather than on a push: it
publishes the module, builds the three archives, attaches whatever those builds
produced to the release page, and pushes the image to `ghcr.io/riantr/maked`.

Nine of the eighteen gates in `ci.sh` are not in that workflow: the two type
checks, the formatter, the dependency tree, the coverage, the benchmark, the
proofs, the behaviour scenarios and the small mutation gate. `ci.sh` is what a
local run and a contributor's own machine use.

The dependencies are checked against the registry rather than left to rot. Every
pin the tree declares is the newest the registry publishes, the whole gate suite was
run again with them, and this file was written afterwards. A release measured
against an older pin is a release measured against something nobody ships.

Those pins moved after v0.1.9 was cut: the published release carries the version of
each dependency it was built against, and a published version is immutable. The tree
in this repository is therefore one step ahead of the release, and it is the tree the
gates run against and the tree this file describes.

The tree no longer depends on the standalone `moonbitlang/async` package at all. The
framework and the MCP SDK both run on the toolchain's own `moonbitlang/core/async`
now, and a tree that drove one async runtime from another would be a tree with two.
The file operations moved with it: `read_file` became `read_text` and `read_binary`,
`write_file` became `write_text`, and a response body is encoded before it is
written, because the writer takes bytes.

One of those pins is a break and not a courtesy. The sqlite3 release that 0.1.9
was published against (0.2.4) does not compile: it constructs a read-only
`StringScanner` as a value, and the compiler rejects that with `Error: [4036]`.
The published source fails the same way under an older compiler — moonc 0.10.22
rejects it too — so the break belongs to the pin and not to the age of the
compiler. The tree pins 0.2.5 — the patch release the registry names — and that
failure is why the upgrade came before the README work. A published version
cannot be edited in place, so the 0.1.9 source keeps the old pin; a version cut
from this tree is how a consumer on the current toolchain gets a release that
builds.

**v0.1.10 is that version, and a consumer has built it.** In a folder of its
own, with no MAKED source in it, `moon add riantr/MAKED` resolved the newest
release and pinned it at 0.1.10; `moon check --target native` reported
no errors, and `moon run` printed `0.1.10` — the version the published package
reports about itself. The same consumer with a call that cannot exist goes red
(`Error: [4021]`, one error), so the green is a check that has the power to say
no and not a file that was never looked at. The published 0.1.9 could not be
checked this way at all: its pin is refused before the compiler is reached.

That check now runs **inside the release**, and there it is a failure rather
than a warning. `tools/dep-check.sh --strict` asks the registry for the current
version of every dependency in `moon.mod`, and the release stops if one has
moved — or if one could not be read at all, because "could not be queried" is
not "is current", and a release that cannot check its dependencies should not
ship. On a push the same script stays a warning: a push should not go red
because somebody published a new version of a dependency an hour ago.

Every job that installs the toolchain refreshes the registry index with
`moon update` before it resolves anything, so the versions it builds against
are the ones the registry has now. Refreshing the index is not the same thing
as moving the pin: `moon update` leaves `moon.mod` where it is, and the
upgrade is `moon add --upgrade <package>@<version>` — a change to the tree,
which goes through the gates like any other.

### What changed in 0.1.12

Four changes, and **none of them breaks the published surface**:

- **The integration suite no longer mistakes a stranger's answers for its own.**
  `tools/integration-test.ps1` and `tools/integration-test.sh` handed out ports as
  offsets from `-Port`, and two sections were given the same one while the four refusal
  cases took a run of four consecutive numbers through the discovery section's port. A
  server that cannot bind its port exits at once while the process that owns the port
  keeps answering, so a readiness probe that only asked whether `/api/status` answered
  200 said ready on answers it did not serve. Ports now come from a counter that cannot
  hand the same number out twice, a port is checked before it is used, readiness asks
  whether the process started survived and whether the port answered, a held main port
  is refused with the command to find the process while a held section port is noted
  and stepped over, stopping a server waits for it to be gone, and the bash twin asks
  the two questions in the same order.
- **The static analyser's paragraph says what it actually read.** Run as
  `moonx riantr/moonbit_static_analysis@latest .` (0.7.3), it reported no actionable
  defect over 79 files, understood 66 of them (83.5%) and stopped 13 at their first
  parse error — 11 on the array spread `[..items]`, one on a function value called out
  of a list, one on a tuple pattern in a `for`. The paragraph now names those
  constructs, the 13 files, the 68 findings past their boundaries, 1183 notices and
  528 of the 2658 call sites reached, and `moon 0.1.20261207` as the toolchain
  exercised.
- **The LunaFlow paragraph says what it found and why none of it is reachable.** Run
  as `moonx riantr/LunaFlow@latest . --funnel` (0.1.50), it parsed 75 files and 1704
  functions, built a CFG for 600 of the 970 functions it analysed, and reported 37
  findings in five families: 20 INDEX-OOB, 11 TAINT-INDEX, 3 TAINT-INDEX-RANGE,
  2 INTEGER-OVERFLOW and 1 INFINITE-LOOP — 22 in project code and 15 in test helpers.
  Each of the 37 was checked against the source and none was a reachable defect; the
  paragraph states the guards the interval domain dropped, the `serve_stdio` loop that
  leaves through `running = false` at end of input (closing stdin on the built
  `mcp.exe` exits 0), the two overflow sites beyond any array a machine can hold, the
  3 findings of the default level, and a contract level that had 14 escalated
  functions and no contract to verify.
- **Two pins moved to what the registry names.** pdflite 0.4.5 → 0.4.11 and
  moonbit_doubleML 0.164.71 → 0.164.74, because a release ships the dependencies the
  registry has now: `tools/dep-check.sh --strict` fails on a release when a pin is
  behind, and both had moved. The whole gate suite ran again with them.

No route, package or public signature changed.

### What changed in 0.1.11

Seven changes, and **none of them breaks the published surface**:

- **Two rounds' reports can be joined.** `GET /api/duel` reads two corpora and says where
  the two sides do not agree: the sites only one side reported, and the sites both of them
  reported and judged differently. The site is the key — the tree, the path and the line
  — because two scanners do not use the same rule ids. A side that is missing, or a side
  that names no site, is refused with a reason: a duel that did not happen is not a duel
  that found nothing.
- **A policy can say what one rule means in one directory.** `GET /api/classify` reads one
  analyser's policy — `maked.analyser.v1`: a rule, a directory and a verdict — and applies
  it to a round's reports. A finding the policy does not cover carries **no verdict**, not
  a default, and is reported as uncovered; a policy is about one analyser at one version,
  so it says nothing about another analyser's findings even when the rule ids match.
- **A round can be written down, ruled on, and measured.** `POST /api/findings` writes the
  round's findings into the ledger as documents, one entry per finding the policy covers;
  `PUT /api/entries/:id/adjudication` writes the ruling **over** the entry, at the head of
  its body, so the round's own verdict and the reader's correction sit side by side; and
  `GET /api/adjudication` measures the rulings. Over the eighty-one findings of the
  round that were ruled on, the effect is **0.223** — the low-confidence band
  raises the chance of a false-positive ruling by about twenty-two points — with a standard
  error of 0.092 and an interval of [0.043, 0.403], holding the finding's class constant.
- **The measurement says what it rests on.** It answers with the estimate, its interval,
  the balance of the two groups, whether they overlap at all, and how wrong the estimate
  could be because of something the controls did not include — and it refuses, with its
  own reason, when the ledger cannot answer: nothing adjudicated, too few findings, two
  vocabularies, no contrast, or groups that do not overlap.
- **The policy names the band the measurement treats against.** A policy says which of its
  own words is the false-positive one and which is the low-confidence one, so the treated
  group is the analyser's word and not MAKED's. A policy that names no such word cannot be
  measured against, and the measurement says so rather than picking a band of its own.
- **The Knowledge page carries the measurement.** It is a section of the page and not a
  replacement for it, and it is computed from the ledger when the page is read — so the
  page and the route cannot disagree about it.
- **The refusals name which side failed.** A policy that is not there, a corpus that is
  not there, a side that could not be read, a ruling that names nothing: each is refused
  with its own reason, in the language the request asked for, over the wire.

MAKED's own published API is unchanged in shape: every route that existed before still
answers as it did, and the three new ones are additions to a map that already had
forty-three entries. What moved is what a reader can ask — a round can now be written
down, ruled on and measured, and the answer says what it rests on.

### What changed in 0.1.10

Five changes, and **none of them breaks the published surface**:

- **Nine of the ten pins moved.** The tree now sits on the versions the registry names:
  rabbita 0.17.0 → 0.18.0, sqlite3 0.2.4 → 0.2.5, yaml 0.0.8 → 0.0.10,
  moonback 0.8.10 → 0.9.0, pdflite 0.4.1 → 0.4.5, x 0.5.7 → 0.5.10,
  moonbit_doubleML 0.164.64 → 0.164.71 and mcp 0.18.2 → 0.22.0. The ninth change
  is a pin that is gone rather than newer: the separate `moonbitlang/async` pin is
  dropped, because the tree moved onto the toolchain's own
  `moonbitlang/core/async`. The tenth, pyroduct, stayed where it was, at 0.1.35.
- **The 0.1.9 source still does not compile, and the reason is written down.** It
  pins sqlite3 0.2.4, and that release constructs a read-only `StringScanner` as a
  value, which the compiler rejects with `Error: [4036]`. The same failure appears
  under the current moonc and under moonc 0.10.22, so the break belongs to the pin
  and not to the age of the compiler. This release pins 0.2.5.
- **The tree's own warnings are gone.** `moon check --target native` reports no
  warnings and no errors; `moon check --target js` reports nineteen — eighteen of
  them `alert_experimental` in the frontend test file, and one
  `alert_xss_vulnerable` that the tree accepts and names, at
  `frontend/views.mbt:169`.
- **The macOS leg asks for a label GitHub still offers, and the release built on it.**
  `macos-15` instead of the retired `macos-14`, and a probe run (48926744393) shows
  that label scheduling an arm64 runner on this account, where the retired one
  scheduled none. The release (48934475885) built `maked-0.1.10-macos-arm64.tar.gz`
  on that runner: the first macOS archive this project has shipped.
- **Two document gates learned to read the tree instead of its names.** They used to
  find the MCP library by looking for its binding in the source, and the PowerShell
  one used to lose a manifest that had a single import. Both now read the manifest,
  and both find the same answer whichever name the binding carries.

MAKED's own published API is unchanged. The renames the toolchain brought with it
— `write_file` becoming `write_text`, and a response body encoded before it is
written — are call sites of the core package, not names MAKED exports, so a
consumer's import list does not move.

### What changed in 0.1.9

Six changes, and **none of them breaks the published surface**:

- **The release now builds the agent's server.** `cmd/mcp` was built by the tree and
  tested by the suite, but the release workflow built only `cmd/web` and `cmd/server`,
  so an agent user had to compile the MCP server themselves. The workflow now builds it
  and stages it in every archive, and the table that names those assets says so.
  v0.1.9's release page carries the Linux and Windows archives; the macOS one was
  never built — the label it asked for had been retired — and it is not coming from
  a re-run of that release.
- **The reader can change the machine from the page.** `PUT /api/model` and a
  machine panel on the index page: which machine is running, the machines the
  server can offer, the folder a machine file of the reader's own goes in, and
  a switch on a click — no terminal, no restart. A file the server cannot read
  is listed with the reason and gets no button, because a button that exists
  and cannot work reads as a broken page. The answer to a switch is a step's
  answer plus the machine, so one click is one hop; and every exploration keeps
  the machine it was run on, because a run of one machine is never described in
  the words of another.
- **The panels are styled, and a gate says so.** Of the 304 classes the views
  draw, 124 had no rule in the stylesheet: three whole panels — the causal
  estimate, the collective, the research list — rendered as browser defaults,
  and so did the button the machine panel switches with. Every one has a rule
  now, and a rule derives the class set twice, once from the views and once
  from the stylesheet, and prints the classes that are missing by name.
- **The words follow the reader's language.** The causal estimate carries a
  language dimension, a refusal speaks the language it was asked in, and the
  mapping table and the example machine have a Chinese name for every name they
  have — held by a gate, because a label that carries only the language it was
  written in is a label the other reader cannot use.
- **A release fails when a dependency has moved.** The dependency check warns
  on a push; it now fails on a release when a pin is behind the registry's
  latest, which is the last moment the difference can still be fixed cheaply.
  The sqlite3 pin moved to the version the registry names, and the gates for
  this release ran against the upgraded pins — that is what "current" has to
  mean here.
- **The published surface has the house shape.** The logo, the license the
  container image carries, and this README were brought to the shape this
  account publishes in, and each of the three gained a gate that holds it
  there: an image label, a logo and a document are all claims, and a claim
  nobody checks is a claim that rots.

### Packages and targets

The module holds two packages and three executables. The **packages** are
libraries and are imported by name; the **executables** are applications and
are run.

| Package | Target | What it is |
|---|---|---|
| `riantr/MAKED/backend` | native | the loop, the API and the storage |
| `riantr/MAKED/frontend` | js | the single-page app |

| Executable | Target | What it is |
|---|---|---|
| `cmd/server` | native | the API and the browser app in one process |
| `cmd/mcp` | native | the agent's server, over stdio or HTTP |
| `cmd/web` | js | the browser bundle |

A module dependency and a package dependency are two different things, and the
toolchain is strict about it. `moon.mod` names the **module** and pins the
version it resolved; `moon.pkg` names the **package** inside a module and takes
**no version at all**. A version in a `moon.pkg` import is not a newer
spelling — it is an import the toolchain cannot find:

```
Cannot find import 'riantr/MAKED/backend@0.1.12' in my/app
```

For the same reason there is no `@latest`: the version is parsed as semver, so
`latest`, `^0.1.12`, `>=0.1.12` and `v0.1.12` are all rejected. A bare
`moon add riantr/MAKED` resolves the newest release and pins the concrete
version it found — that is the "latest" this toolchain has.

## The five domains

The ring has five domains and each one is the adversarial overcoming of the one
before it. The order is **M → D → E → A → K**, and the loop runs it as a ring
rather than a line: the starting domain is one request away from any other.

| Letter | Domain | What it holds |
|---|---|---|
| M | Model | the machine: the rules that say what may move where |
| D | Data | the corpus, and the mapping table that says what a document means |
| E | Experience | the runs: the explorations, their steps and their measures |
| A | Attack | the question the loop cannot answer, and the refusals it returns |
| K | Knowledge | what the ring has worked out, and what it writes down |

Each domain is a state machine of its own, and they initialise independently:
the pointer moves, the states do not reset. Whether a slot can push a position
is answered by the **transition table** and never by a hard-coded guess, and a
position the table cannot move is reported as blocked rather than silently
skipped. Of the 272 position/slot pairs, 228 are `Block`, and the loop says so
in words rather than pretending to move.

Three layers sit on that ring:

| Layer | What it is |
|---|---|
| **Subject** | one state machine per domain — the machine the loop runs on |
| **Group** | the group states computed across the domains — Scattered → Converging → Common Tongue → Settled |
| **Society** | the collective: its own vocabulary file, its own phases and its own moves |

The collective's words are a file (`MAKED_SOCIETY`), not a string in the
binary, and a vocabulary that names a position the machine does not have is a
gap the panel reports out loud.

The mark draws the same five letters, clockwise from the top: M at the top, D
at the right, E at the lower right, A at the lower left and K at the upper
left. The browser app draws it as SVG rather than as a bitmap, so it scales
and themes with the rest of the site.

## Running it

### Command line

```bash
# The web server: the API and the browser app, one process.
moon run --release --target native cmd/server

# The agent's server, over stdio. Spawn this; speak MCP to it.
moon run --release --target native cmd/mcp

# The agent's server, over HTTP, on the port you name.
MAKED_MCP_PORT=8735 moon run --release --target native cmd/mcp
```

From source, `build.ps1` builds the browser bundle, stages it where the server looks for it,
type-checks the backend, runs every test, and builds the server:

```powershell
.\build.ps1
moon run --release --target native cmd/server
```

## API Reference

### The HTTP API

| Method | Path | What it does |
|---|---|---|
| `GET` | `/api/status` | is the server up, how many pages, which domains |
| `GET` | `/api/pages` | the ten pages the server holds, in the language asked for |
| `GET` | `/api/pages/:slug` | one page by slug |
| `PUT` | `/api/pages/:slug` | correct what one page says |
| `GET` | `/api/domains` | the five domains in ring order |
| `GET` | `/api/bootstrap` | pages, workspace entries and session state in one call |
| `GET` | `/api/entries` | the workspace entries |
| `POST` | `/api/entries` | put your own record in the workspace |
| `PUT` | `/api/entries/:id` | correct one |
| `DELETE` | `/api/entries/:id` | remove one |
| `GET` | `/api/sessions` | the named explorations |
| `POST` | `/api/sessions` | start one |
| `GET` | `/api/sessions/:id` | one exploration, with its timeline |
| `POST` | `/api/sessions/:id/activate` | bring one to the front |
| `POST` | `/api/sessions/:id/replay` | re-run a run |
| `POST` | `/api/sessions/:id/branch` | fork an exploration |
| `POST` | `/api/sessions/:id/rename` | rename one |
| `DELETE` | `/api/sessions/:id` | delete one |
| `GET` | `/api/sessions/:id/export` | one exploration as `markdown` or `json` |
| `GET` | `/api/loop/status` | where the loop stands |
| `GET` | `/api/loop/slots` | the eight-slot vocabulary |
| `GET` | `/api/loop/continuations` | what the machine says could happen next |
| `GET` | `/api/loop/mode` | the current mode |
| `POST` | `/api/loop/mode/:mode` | change it |
| `POST` | `/api/loop/step/:slot` | take a move with a named slot |
| `POST` | `/api/loop/step` | take a move and let the table choose |
| `POST` | `/api/loop/reset` | back to Model with an empty history |
| `POST` | `/api/loop/reset/:domain` | back to a chosen domain |
| `GET` | `/api/model` | the machine as data |
| `GET` | `/api/models` | the machines the server can offer: the built-in one and the files beside the running one |
| `PUT` | `/api/model` | change the machine the server runs, without restarting it |
| `GET` | `/api/agent` | the discovery document: the seven tools, the instructions, and the HTTP endpoints |
| `GET` | `/api/research/documents` | the documents the corpus holds |
| `POST` | `/api/research/drive` | drive a document through the loop |
| `GET` | `/api/research/config` | the mapping table, and whether it can be written back |
| `PUT` | `/api/research/config` | put a table of your own |
| `GET` | `/api/research/corpus` | the corpus, and whether it can be written back |
| `PUT` | `/api/research/corpus` | put a corpus of your own |
| `GET` | `/api/research/causal` | the causal estimate, and what it rests on |
| `GET` | `/api/duel` | two corpora joined: the sites the two sides report differently |
| `GET` | `/api/classify` | one analyser's policy applied to a round's findings |
| `POST` | `/api/findings` | write a round's findings into the ledger, one entry per finding |
| `PUT` | `/api/entries/:id/adjudication` | rule on one finding: the ruling is written over the entry |
| `GET` | `/api/adjudication` | the false-positive rate the adjudicated findings say, and what it rests on |
| `GET` | `/api/society` | the collective: where it stands, what it can do |
| `POST` | `/api/society/step` | take a move for the collective |

### The language

The model has two vocabularies — the English reading MAKED was built with,
and the table's own Chinese — and the endpoints that answer about the loop,
the timeline, the research, the pages and the reader's own workspace take
`?lang=`:

| `?lang=` | What comes back |
|---|---|
| *(absent)* | English |
| `zh` | Chinese |

```
GET  /api/loop/status?lang=zh
GET  /api/loop/slots?lang=zh
GET  /api/loop/continuations?lang=zh
POST /api/loop/step?lang=zh
GET  /api/sessions/1?lang=zh
GET  /api/pages?lang=zh
GET  /api/pages/model?lang=zh
GET  /api/bootstrap?lang=zh
GET  /api/research/causal?lang=zh
POST /api/entries?lang=zh
PUT  /api/entries/1?lang=zh
PUT  /api/research/config?lang=zh
PUT  /api/research/corpus?lang=zh
```

The Chinese is the table's own rather than MAKED's translation of it: a
position is called 立位 because pyroduct calls it that, and the sentences are
written in Chinese rather than translated from the English ones.

`GET /api/model` needs no parameter, because the model carries both
vocabularies and a client can choose for itself. A model file with no
Chinese in it is still read, and a reader who asks for Chinese gets the
English names rather than a blank. That is the only rule about the fallback.

The collective (`/api/society`) answers in Chinese as well: its position
names, its glosses and its phases are pyroduct's own, because the
vocabulary file — the reader's own words — is written in English.

The mapping table answers in Chinese as well, and in a different way from the
rest: the table is the reader's own file, so the Chinese in it is the reader's
own too. A rule may carry a Chinese name, a Chinese note and the Chinese words
that make it fire; the words a rule matches are not the reader's language — the
corpus is the reader's own and may hold either — but the name of the rule that
fired is, and that is the one the reader reads.

The measures and the export answer in Chinese as well, and the export is
the one that matters most: it is the thing the reader takes away, and it is
written twice rather than translated, because the shape of an English report
is not the shape a Chinese reader expects.

```
GET  /api/sessions/1/export?format=md&lang=zh
GET  /api/sessions/1/export?format=json&lang=zh
```

The measures are the same numbers in both languages — the measures read the
run, and the run does not change with the language — and the sentences
beside them are not. A reader who cannot read the sentence cannot trust the
number next to it.

The causal estimate answers in the language asked for as well: the treatment it
names, the outcome it scores, the variables it controls for, the reading of the
overlap and the reading of the sensitivity are all written in the language the
request named — and so is a refusal, because a refusal is a sentence too. The
numbers are the same in both languages; the corpus does not change with the
language.

A refusal is in the language asked for on the write paths too. When a record
is refused because its domain is not one of the five, when a mapping table is
refused because it names a slot the model does not have, when a corpus is
refused because it names a source it cannot read — the reason says what is
wrong in the language the request named, because that reason is the one answer
a person who has just typed something wrong is guaranteed to read, and the one
that says what to change.

The agent's server takes the same switch as an argument: `maked_status`,
`maked_options`, `maked_step`, `maked_society`, `maked_sessions` and
`maked_export` all accept `lang`.

### The language in the browser

The page has a switch too, at the top right of the header. It names the
language it switches *to*, so a reader who cannot read the language in force
can still read the button. Pressing it moves the whole interface: the words
the client owns come from the client's own table, and the words the machine
owns come back from the server in the language that was asked for.

The choice is not remembered across a reload. It is a question the reader
asks of the page, and a page that has just been opened has not been asked.
The export links carry the language with them, so the document a reader
downloads is in the language the page is in.

There is nothing left in English for a reader to work around. The pages are
written in both languages and the server sends the one that was asked for, so
the prose of the five domain pages is Chinese in a Chinese interface. That
prose is the project's own writing rather than the machine's, which is why it
lives in the database beside the English of it.

### The agent's server

Seven tools. Every answer is in sentences, with the ids beside them for when you want to be
exact.

| Tool | Arguments | What it answers |
|---|---|---|
| `maked_status` | `lang` | where the loop stands, what the last move did, what the run adds up to, whether it is still finding ground |
| `maked_options` | `depth`, `lang` | the slots that can move, the slots that cannot and why, the successors the table declined to choose between |
| `maked_step` | `slot`, `target`, `lang` | take a move, and say what happened |
| `maked_model` | — | the machine as data: domains, positions, slots, and the rule for every pair |
| `maked_society` | `trigger`, `lang` | where the collective stands; with a trigger, take that move |
| `maked_sessions` | `lang` | the named explorations, and which one is in front of us |
| `maked_export` | `session_id`, `format`, `lang` | one exploration as Markdown (to read) or JSON (to process) |

The suggested order is: `maked_status` → `maked_options` → `maked_step`. `maked_step` with
no slot lets the table choose; with a slot you choose; with a `target` you answer a question
the table asked.

### The discovery document

`GET /api/agent` is the same information for an agent that does not speak the Model Context
Protocol — or that has never heard of it. It carries the seven tools with their argument
schemas, the instructions for calling them, the plain HTTP endpoints that ask the same
questions, and the four files MAKED runs on.

```bash
curl -s http://127.0.0.1:8080/api/agent
```

The tool list in the document and the tool list the protocol server offers come from one
place in the code, and the integration suite compares them against the running server — two
lists of tools are two lists of tools, and the one that drifts is the one nobody is looking
at.

The same material is in **[AGENT.md](AGENT.md)**, for an agent that reads the repository
rather than the server. The integration suite checks that it names the same seven tools.

### The four files

| File | Format | Named by | What it decides |
|---|---|---|---|
| The machine | `maked.model.v1` (JSON or YAML) | `MAKED_MODEL` | the domains, positions, slots and rules the loop runs on |
| The mapping table | `maked.research.v1` (JSON or YAML) | `MAKED_RESEARCH` | what a document means — which words make a rule fire, and which slot it drives |
| The society vocabulary | `maked.society.v1` (YAML) | `MAKED_SOCIETY` | the English words for the collective's positions and moves |
| The corpus | `maked.corpus.v1` (YAML) | `MAKED_CORPUS` | where the documents come from: arxiv, an RSS feed, or your own folder |

A `.yaml` or `.yml` file is read as YAML; every other file is read as JSON. The extension
decides, because a file written in one and read as the other is a file that half-reads.

### Changing the machine while the server runs

The index page carries a **machine panel**. It says which machine is running, lists the ones the
server can offer, and switches on a click — no terminal, no restart. The machines on offer are the
built-in one and the machine files that sit beside the running one: `models/` by default, or the
folder `MAKED_MODEL` names. The panel states that folder, so drop your own machine file there and
it is on the list. A file the server cannot read is listed with the reason and gets no button: a
button that exists and cannot work reads as a broken page.

The same two things over HTTP:

`GET /api/models` lists the machines the server can offer, marking the one that is running.
`PUT /api/model` switches to one of them:

```
curl -X PUT http://127.0.0.1:8080/api/model \
  -H 'Content-Type: application/json' \
  -d '{"path": "models/product-iteration.yaml"}'
```

The file is read before anything changes. A file that cannot be read as a machine is refused
with the reason, and the machine in force keeps running — half a machine is worse than the
one that was there.

The answer to the switch is a step's answer plus the machine: the loop status with the session
state folded in, in the same body. A switch resets the loop and opens a new exploration, so a
client that had only the machine back would be showing the old run's position under the new
machine's names — and the browser is a client whose request chain is the shape it is known to
survive, so the status travels in this answer rather than in a second request.

The exploration does not change with the machine. A session's steps belong to the machine they
were taken on, so every session carries the machine it was run on and is read through that
machine: a run of one machine is never described in the words of another. A change opens a new
exploration on the new machine and leaves the old one where it is, and opening that old
exploration brings its machine back with it.

The change lasts as long as the server runs. `MAKED_MODEL` still decides what the next
start-up runs on.

### Environment Variables

| Variable | Default | Meaning |
|---|---|---|
| `MAKED_PORT` | `8080` | listen port |
| `MAKED_HOST` | `127.0.0.1` | listen address — `0.0.0.0` to be reachable from other machines |
| `MAKED_DB` | `maked.db` | SQLite file path |
| `MAKED_DIST` | `frontend/dist` | frontend build output directory |
| `MAKED_MODEL` | *(unset)* | a machine to run instead of the built-in one |
| `MAKED_RESEARCH` | *(unset)* | a mapping table that says what a document means |
| `MAKED_CORPUS` | *(unset)* | a corpus file: where the documents come from |
| `MAKED_SOCIETY` | *(unset)* | a vocabulary file: the English words for the collective |
| `MAKED_MCP_PORT` | *(unset)* | a port: the agent's server speaks HTTP instead of stdio |

An empty value counts as unset, because an empty environment variable is a mistake rather
than a filename.

### Error handling

There is no auth. That is a real limitation rather than an oversight, and it is stated here
because it is the first thing to change before this is exposed beyond a local process:
anyone who can reach the port can read and delete every entry.

Apart from that, the rules are these:

- **A refused request is an answer, not a crash.** A slot that does not exist comes back as
  `400` with the name of the slot that was asked for. A step that cannot move comes back
  with the reason it cannot, in words.
- **A file that cannot be read stops the start-up.** The reason is printed on stderr, and
  the server does not serve. Unset the variable that names it to run the built-in one.
- **A rule that names a slot the machine does not have is refused.** It is a rule about
  nowhere, and reading it would mean inventing a slot to hold it.
- **A vocabulary that names a position the collective does not have is a gap.** The gaps are
  reported, in the panel and in the API.

## Project Structure

```
MAKED_moonbit/
├── backend/                          # the loop, the API and the storage (native)
│   ├── model.mbt                     # the machine: domains, positions, slots, rules
│   ├── loop.mbt                      # the subject loop and the group states
│   ├── society.mbt                   # the collective
│   ├── step.mbt                      # one step, shared by the API and the agent
│   ├── agent.mbt                     # the agent's payloads, in sentences, and the discovery document
│   ├── bootstrap.mbt                 # the start-up: plan → read → install
│   ├── version.mbt                   # the version the agent reports
│   ├── api.mbt                       # every HTTP route
│   ├── app.mbt                       # the Flask-style app: the route table and the middleware chain
│   ├── maked_app.mbt                 # the app, assembled
│   ├── request.mbt                   # the request wrapper
│   ├── response.mbt                  # the response helpers
│   ├── pages.mbt                     # the content model, and the ten public pages
│   ├── entries.mbt                   # the workspace: the things the reader brings
│   ├── research_config.mbt           # the mapping table
│   ├── research.mbt                  # what a document means
│   ├── corpus.mbt                    # the corpus
│   ├── corpus_sources.mbt            # where the documents come from: arxiv, a feed, a folder
│   ├── duel.mbt                      # the duel: two readings, and where they disagree
│   ├── analyser.mbt                   # the analyser's machine file: what its rules mean, at one version
│   ├── classifier.mbt                 # the classifier: what the policy says about each finding
│   ├── findings.mbt                   # the round's findings, and the documents they become
│   ├── adjudication.mbt               # the measurement over the findings that have been ruled on
│   ├── datafile.mbt                  # a file that may be JSON or YAML
│   ├── causal.mbt                    # the causal estimate
│   ├── narration.mbt                 # the sentences
│   ├── i18n.mbt                      # the language switch
│   ├── export_words.mbt              # the exported document's words, in both languages
│   ├── metrics.mbt                   # the measures, in both languages
│   ├── session.mbt                   # explorations, timelines, exports
│   ├── database.mbt                  # SQLite
│   ├── *_test.mbt                    # 471 tests
│   └── *_wbtest.mbt                  # 78 tests
├── frontend/                         # the single-page app (js)
│   ├── app.mbt                       # the TEA loop and the messages
│   ├── i18n.mbt                      # the words the client owns
│   ├── loop_state.mbt                # the loop's state, and why a step may do nothing
│   ├── society.mbt                   # the society panel
│   ├── session.mbt                   # the explorations panel
│   ├── entries.mbt                   # the workspace panel
│   ├── causal.mbt                    # the causal panel
│   ├── page.mbt                      # the page, and how it is decoded
│   ├── logo.mbt                      # the ring
│   ├── views.mbt                     # the views
│   └── frontend_test.mbt             # 185 tests
├── cmd/
│   ├── server/main.mbt               # the web server
│   ├── mcp/main.mbt                  # the agent's server
│   └── web/main.mbt                  # the browser bundle
├── models/                           # example machines
│   ├── product-iteration.json
│   └── product-iteration.yaml
├── research/                         # example tables, corpora and vocabularies
│   ├── product-iteration.yaml
│   ├── society.yaml
│   ├── corpus-arxiv.yaml
│   ├── corpus-local.yaml
│   ├── qa-flywheel.yaml              # the QA flywheel's mapping table
│   ├── qa-flywheel-corpus.yaml       # the QA flywheel's corpus, and where it lives
│   └── notes/                        # the corpus the local example names
│       └── failed-launch.md
├── tools/
│   ├── integration-test.ps1          # 630 checks against a running server
│   ├── mutate-backend.ps1            # 181 mutations of the backend
│   ├── mutate-frontend.ps1           # 65 mutations of the frontend
│   ├── mutate-loop.ps1               # 16 mutations of the loop
│   ├── check-mutation-anchors.ps1    # 262 anchors, and whether any is dead
│   ├── check-readme.ps1              # the claims this document states, against the tree
│   ├── check-readme.sh               # the same gate, in bash
│   ├── check-docs.ps1                # the other documents' claims, against the tree
│   └── check-docs.sh                 # the same gate, in bash
├── .githooks/                        # the pre-commit hook, and the note beside it
│   ├── pre-commit                    # the hook itself
│   └── README.md                     # what it runs, and how to install it
├── AGENT.md                         # how to drive MAKED from another agent
├── AGENTS.md                        # how to work on MAKED
├── maked.png                        # the logo, at the size the README shows it
├── maked_Logo.png                   # the same mark, at full resolution
├── moon.mod  moon.pkg
├── build.ps1                         # build the bundle, check, test, build the server
├── ci.sh                             # 18 gates
└── Dockerfile  docker-compose.yml
```

## Usage Tips

### Start the loop anywhere

The loop may start at any domain; the starting domain is one request away:

```bash
curl -X POST http://127.0.0.1:8080/api/loop/reset/knowledge
```

The five domains are `model`, `data`, `experience`, `attack` and `knowledge`. Each domain's
state machine initialises independently — only the pointer moves.

### Ask before you move

`GET /api/loop/status` carries the slots that are open from where the loop stands, and
`GET /api/loop/continuations` tells you what the machine says could happen next and how
far away it is. The same information in one place, with the reason each slot cannot move,
is what the agent gets from `maked_options`.

### Read the run as numbers

Every session carries five measures: `New ground`, `Settling`, `Slots used`, `Domains visited`
and `Positions covered`. They are reported together with the comparison of the last window of
steps against the first, so a measure can be checked rather than believed.

### Keep the table and the machine together

A machine of your own has slots of your own, and the built-in table names slots it does not
have. MAKED says so at start-up — but the panel stays quiet until you give it a table that
fits. Keep the two files next to each other, and set both variables.

## Common Pitfalls and Best Practices

### ✅ DO:

1. **Give the machine and the table together.** A table whose rules name slots the running
   machine does not have is refused at start-up, on purpose.

   ```bash
   MAKED_MODEL=models/product-iteration.json \
   MAKED_RESEARCH=research/product-iteration.yaml \
   moon run --release --target native cmd/server
   ```

2. **Ask what the table offers before taking a move.** `maked_options` lists the slots that
   can move and the ones that cannot, and says why. A slot with no road out of a position is
   not a failure of the caller.

3. **Let an undecided branch stay undecided.** When the table offers several successors and
   none is preferred, take the target as an argument rather than picking one for the
   subject.

4. **Read a refusal as an answer.** A refused request comes back with the reason, in words,
   and names the thing that was asked for.

### ❌ DON'T:

1. **Don't treat the ring order as evidence that anything moved.** The ring order
   M → D → E → A → K is the order the logo draws. It is presentation, not state.

2. **Don't mix the protocols on one stream.** The agent's server speaks MCP on stdout.
   Diagnostics belong on stderr — a line of prose in the middle of a protocol stream is a
   line the client cannot parse, and the reason MAKED refused to start is lost in the noise.

3. **Don't read a file you cannot read whole.** MAKED refuses a file it cannot read rather
   than half-reading it, and the start-up stops. Keep that: a half-read machine answers
   every request confidently and wrongly.

4. **Don't hand a table to a machine it does not fit.** A rule that names a slot the
   machine does not have is a rule about nowhere, and reading it would mean inventing a slot
   to hold it.

## Roadmap

- [x] The five-domain ring, with the drive slots taken from the transition table
- [x] The machine as a file
- [x] The mapping table as a file
- [x] The corpus as a file
- [x] The collective, and its words as a file
- [x] Causal estimates that report what they rest on
- [x] Explorations: replay, branch, rename, export
- [x] The agent's server — Model Context Protocol over stdio and HTTP
- [x] A discovery document at `GET /api/agent`, for agents that do not speak MCP
- [x] A Chinese front end
- [x] The measures and the exported document in two languages
- [x] The pages in two languages, and no longer describing a program that is not this one

## Contributing

1. Fork the repository
2. Create a feature branch
3. Add tests for new behaviour
4. Ensure all gates pass with `bash ci.sh`
5. Submit a pull request

The contributor's guide is [AGENTS.md](AGENTS.md): what the gates check, how the mutation
batteries work, and the pre-commit hook.

The gates that matter most are the two that check the tests themselves: `moon fmt --check`
(the formatter rewrites the source, and a mutation anchor that pointed at a line the
formatter has since re-wrapped stops matching — the mutation then never happens and the
suite reports a survivor that is really a claim about nothing), and
`tools/check-mutation-anchors.ps1` (an anchor that does not occur in the file is a guard
that cannot fail). The first is one of the eighteen gates in `ci.sh`; the second is run by
hand, before the batteries that would report its misses as survivors.

Contributions should keep the three rules that the rest of the project rests on: a file that
cannot be read is refused rather than half-read; a rule that names a slot the machine does
not have is refused; and an answer that is a refusal says why, in words.

## Quick Start

Two ways in: the loop in a browser, and the agent's server over the Model
Context Protocol. Both are the same machine; the second one just speaks the
protocol an agent speaks.

### Run the loop

```bash
docker compose up --build
```

Open <http://127.0.0.1:8080/>. The panel shows where the loop stands, what the last move
did in words, and which slots the table offers from here. Take a move, and the run is written
down — every step with the reason it was possible.

### Run it from another agent

The short version:

```bash
curl -s http://127.0.0.1:8080/api/agent
```

That is the discovery document: the seven tools with their argument schemas, the
instructions for calling them, the plain HTTP endpoints that ask the same questions, and the
four files MAKED runs on. An agent that reads it needs nothing else.

MAKED also speaks the Model Context Protocol, version **2026-07-28**. Build the agent's
server and point your agent at it:

```bash
moon build --release --target native cmd/mcp
```

```json
{
  "mcpServers": {
    "maked": {
      "command": "/path/to/MAKED_moonbit/_build/native/release/build/cmd/mcp/mcp.exe"
    }
  }
}
```

The agent's server speaks stdio by default; set `MAKED_MCP_PORT` and it speaks HTTP
instead, on the port you name.

> The agent's server **is** in the published release artifacts: the archive carries the web
> server, the browser bundle and the agent's server. Unpack it and an agent can drive MAKED
> over MCP without a toolchain. (v0.1.9's release page carries the Linux and Windows
> archives; the macOS one is not coming from a re-run of that release — the table
> under **Install** names what the workflow builds.)

Two things about this protocol version are worth knowing before you wire it up:

- **There is no handshake.** `initialize` is not a method in 2026-07-28; the server answers
  it with `-32601 Method not found`. The entry point is `server/discover`.
- **Every request carries its own version.** Each request's `params._meta` must contain
  `io.modelcontextprotocol/protocolVersion` (a string) and
  `io.modelcontextprotocol/clientCapabilities` (an object). A request without them is
  refused with `-32602`.

Over HTTP there are two more: the `MCP-Protocol-Version: 2026-07-28` header, and an
`Mcp-Method: <method>` header naming the method the body carries.

### Write a machine of your own

```bash
MAKED_MODEL=models/product-iteration.json \
MAKED_RESEARCH=research/product-iteration.yaml \
moon run --release --target native cmd/server
```

The loop now runs on *your* domains, positions and slots — and the table is read against
*your* machine, so a rule that names a slot your machine does not have is refused at
start-up rather than ignored.

## Example

Every one of these is a file you write yourself, and every one of them is
refused when it does not fit the machine it is run against — which is the
point: a table that names a slot the running machine does not have is a rule
about nowhere.

### A machine of your own

```json
{
  "format": "maked.model.v1",
  "name": "One small machine",
  "domains": [
    {
      "id": "idea",
      "letter": "I",
      "title": "Idea",
      "title_zh": "想法",
      "role": "the idea",
      "role_zh": "这个想法",
      "anchor": "raw"
    }
  ],
  "positions": [
    {
      "id": "raw",
      "label": "Raw idea",
      "label_zh": "原始想法",
      "gloss": "Nobody has built it yet.",
      "gloss_zh": "还没有人动手做它。",
      "domain": "idea"
    },
    {
      "id": "asked",
      "label": "A question asked",
      "label_zh": "问过了",
      "gloss": "Somebody was asked.",
      "gloss_zh": "有人问过了。",
      "domain": "idea"
    }
  ],
  "slots": [
    {
      "id": "ask",
      "designation": "Ask",
      "designation_zh": "询问",
      "gloss": "Talk to somebody who would use it.",
      "gloss_zh": "去和一个会用到它的人聊。"
    }
  ],
  "rules": [
    {
      "from": "raw",
      "slot": "ask",
      "outcome": { "kind": "moved", "edge": "A customer said no", "to": "asked" }
    }
  ],
  "edges": [
    { "en": "A customer said no", "zh": "客户说不行" }
  ]
}
```

Every name can carry a Chinese twin — `title_zh`, `role_zh`, `label_zh`, `gloss_zh`,
`designation_zh`, and a table of move names — and the server shows the twin when the
request asks for `?lang=zh`. A name with no twin is shown in English, so a machine
written only in English still runs; it just answers in English.

The example that ships with the repository is `models/product-iteration.json`: three domains,
seven positions, four slots. It is a complete machine, not a fragment. A rule that names a
position or a slot the machine does not define is refused at start-up, and so is a domain
whose anchor is not a defined position — such a domain starts nowhere.

That example speaks both languages — every one of its names has a Chinese twin — and it
also ships as `models/product-iteration.yaml`. A test holds the two to each other: the
same machine, name for name, in either syntax.

### A mapping table of your own

```yaml
format: maked.research.v1
mapping:
  - label: A question worth asking
    label_zh: 一个值得问的问题
    keywords:
      - question
      - why
      - unclear
    keywords_zh:
      - 问题
      - 为什么
      - 不清楚
    slot: ask
    notes: The document opens a question rather than answering one.
    notes_zh: 这份文档提出的是问题，而不是答案。
fallback:
  label: Anything else
  label_zh: 其他
  slot: ask
```

The order is the priority: the table is read from the top and the first rule that matches
wins. A rule that names a slot the running machine does not have is refused at start-up.

A rule can carry Chinese as well as English: `label_zh` is the rule's name in Chinese,
`notes_zh` is its note, and `keywords_zh` are the words that make it fire on a Chinese
document. The words a rule matches are not the reader's language — the corpus is the
reader's own and may hold either — but the name of the rule is, so `?lang=zh` shows the
rule in Chinese while the table still reads everything it is given. A rule with no
Chinese name is shown in English, exactly as a name of the machine's is: a table written
only in English still runs, it just answers in English. The table that ships,
`research/product-iteration.yaml`, is written that way: every rule of it has a Chinese
name, a Chinese note and Chinese words.

### A corpus of your own

```yaml
format: maked.corpus.v1
source:
  kind: local
  path: ./notes
  max_results: 20
```

`kind` is `arxiv`, `rss` or `local`. A local corpus is a folder of the reader's own
files: `.txt`, `.md`, `.markdown`, `.pdf` and `.json`. A `.json` file is read as a
Zotero export, and a `.pdf` is read as the text of its pages. MAKED reads them, and
the documents it read are the ones it drives.

### A duel of your own

Two scanners' reports over the same trees are two corpora, and `GET /api/duel`
joins them:

```bash
curl "http://127.0.0.1:8080/api/duel?left=./reports/lunaflow&right=./reports/lunashield"
```

The answer is the sites the two sides do not agree about, and the counts they
came out of: how many findings each side reported, how many sites both of them
reported, how many of those they agreed about, and how many were judged
differently.

**MAKED runs nothing.** It does not execute a scanner, does not call a model and
does not reach outside the files it is given: the scanners run elsewhere, their
reports are written down, and this reads the two sets and joins them. That is
what keeps the answer reproducible — the same two folders give the same
disagreement set on any machine, with no clock and no network.

A report names the site it is about in a few lines at the head of the document,
and those lines are what the join is made of:

```
TREE: moonbit_AddressSanitizer
RULE: MB008
PATH: native/bridge.mbt
LINE: 22
VERDICT: by design
```

The **site** is the key — the tree, the path and the line — and it is small on
purpose: two scanners do not use the same rule ids, so a rule would join nothing.
What two scanners can be said to have looked at in common is *where*. A document
that names no site is a measurement, a statement about the round rather than about
a line of code, and the duel has nothing to say about it.

There are three kinds of disagreement, and they are kept apart because they are
owed different answers: a site **only one side reported** is a site the other
side did not see, and a site both reported and judged **differently** is a site
the two sides read in opposite ways.

A duel with one side missing is refused with a reason, and a side that names a
folder that is not there is refused as a side that could not be read: a duel that
did not happen is not a duel that found nothing, and the two look identical if
neither is said.

### A classification of your own

What a scanner's rule *means* depends on where it fired: the same rule on the same
analyser is a real defect in one directory and a false positive in another. Measured
on one round of 159 findings, eleven of the seventy-seven rules carried more than one
verdict, while the triple (analyser, rule, directory) carried exactly one for every
one of them. So the policy that reads a finding is a rule, a directory and a verdict —
and the directory is what makes the verdict sayable.

`GET /api/classify` reads such a policy and applies it to a round's reports:

```bash
curl "http://127.0.0.1:8080/api/classify?policy=./policy.json&corpus=./reports/last-round"
```

The policy is a **file**, and it is per analyser version. It is not one of the four files
above: those four are read at start-up and the whole server runs on them, while the
policy is named by the request that asks the question.

| File | Format | Named by | What it decides |
|---|---|---|---|
| The analyser's policy | `maked.analyser.v1` (JSON) | the request (`?policy=`) | what one rule of one analyser means, in one directory, at one version |

```json
{
  "format": "maked.analyser.v1",
  "analyser": "moonbit_KuiwanCodeSecurity",
  "version": "1.0.0",
  "false_positive_verdict": "false positive",
  "low_confidence_word": "low",
  "rules": [
    { "rule": "JS001", "directory": "benchmarks/owasp-subset/safe", "verdict": "false positive" }
  ]
}
```

The rules are in priority order and the first one that matches wins, so the order in
the file *is* the priority and a reader can see it. A directory is a path prefix
matched on the boundary: the rule about `benchmarks` is not about `benchmarks-old.js`,
and the rule about `src` is not about `lib/src`.

The policy says which of **its own** words is the false-positive one, and the count is
made by that word. A policy that names none counts no false positives at all, because
a rate of zero that came from not knowing what to count is not a rate of zero.

It says a second word as well: **the word its analyser calls a low confidence**. That
word is what the measurement treats against — the findings the analyser was unsure
about are the treated group — so the word is the analyser's, not MAKED's. A policy
that names no such word cannot be measured against, and the measurement says so rather
than picking a band of its own.

A finding the policy does not cover carries **no verdict** — not "false positive", not
a default. It is reported as uncovered, and the answer says how many there were, so a
rate over the findings the policy covers is a rate over *those* findings and not over
all of them.

A policy is about **one analyser at one version**, so a finding from another analyser
is a finding it says nothing about. This is not a formality: two analysers carry the
same rule ids, and a policy that answered for all of them would be answering about
rules it was never written for.

The policy file is refused, with the reason, when it names no format, no analyser, no
version, or has a rule with no verdict — and the reason is written in the language the
request asked for, because the reader of a policy file is the person who edits it.

**MAKED runs nothing here either.** The findings were written down by the round; this
reads them and asks the policy what they mean. The same folder and the same file give
the same answer on any machine, with no clock and no network.

### The flywheel: a round, a ledger and a measurement

The classifier answers a question about one finding. The flywheel asks a question about
a **round**: *is the analyser's own confidence band worth anything?* Three routes, in
this order.

**1. Write the round down.** `POST /api/findings?policy=<file>&corpus=<folder>`

Every finding the policy covers becomes one entry in the ledger, in the Experience
domain. **The entry IS the document**: the round's own front matter — `TREE`, `RULE`,
`PATH`, `LINE`, `COLUMN`, `CONFIDENCE`, `CLASS`, `VERDICT`, `SLOT` — and the policy's
lines — `POLICY`, `POLICY_VERSION`, `POLICY_VERDICT`, `FALSE_POSITIVE_WORD`,
`LOW_CONFIDENCE_WORD` — titled by the site, with the round's own prose underneath.

The ledger is a record and not a log: a finding already in it is not written twice, and
the answer says how many were already there. The key is the site, the rule and the
policy — the same site under a different policy is a different claim about it, and
belongs in the ledger as its own entry.

**2. Rule on it.** `PUT /api/entries/:id/adjudication` with `{"ruling": "false positive"}`

The ruling is written **over** the entry, at the head of its body under `RULING:`. The
round's own front matter stays where it was, so a reader of the ledger sees a claim and
its correction side by side — and the round's verdict and the policy's verdict are two
different verdicts, and where they differ is where the policy wants revising. A second
ruling replaces the first: the reader takes the first match, so two rulings in one body
would leave the reader reading the older one.

**3. Measure the rulings.** `GET /api/adjudication`

The treatment is the round's confidence — the findings the analyser was unsure about,
which is the band the policy names — and the outcome is the ruling. The effect is what
the confidence band makes to the chance that a finding is ruled a false positive,
holding the finding's class constant.

**Why the class and not the slot.** Measured over the eighty-one findings of one round
that were ruled on, the slot carried the ruling completely: every `act` finding was
ruled a false positive (all fifty-seven of them), every `hold` one by design (twenty),
every `unveil` one a true positive (four). Controlling for the slot would be
controlling for the outcome, and the estimate would be arithmetic about nothing. The
class does not carry it — a benchmark is sometimes a false positive and sometimes a
true one — so the class is what the measurement holds constant. The answer carries the
slot counts beside the estimate, so a reader can see for themselves what the slot
carries.

**What it says.** Over the eighty-one adjudicated findings, twenty-six of them
treated, the effect is **0.223**: the low-confidence band raises the chance of a
false-positive ruling by about twenty-two points, with a standard error of 0.092 and an
interval of [0.043, 0.403]. The crude gap is the same size — 84.6% of the low band
against 63.6% of the high band, twenty-one points.

**And what it rests on.** Inside a class the gap is much smaller: **+1.00** for the
benchmark directory, **+0.18** for the other sites, **−0.10** for the product code and
**0.00** for the examples. The two groups are not balanced on the benchmark class
either — ten of the twenty-six treated findings are benchmarks, against four of the
fifty-five untreated ones — and the sensitivity says that a confounder a quarter as
strong as the ones already controlled for would be enough to flip the estimate. The
honest reading is therefore: the band is not worth nothing, but most of its apparent
power on this round is the benchmark directory's, and the estimate that holds the class
constant is the one to read.

**Where the answer is read.** The Knowledge page carries the measurement, and it is
computed from the ledger when the page is read — so the page and the route cannot
disagree about it. The measurement is a **section** of the page and not a replacement
for it: the page's own words and the reader's correction stay where they were.

**MAKED runs nothing here either.** The findings were written down by the round, and
the rulings are put there by whoever adjudicated them; this reads them and does
arithmetic. The same folder, the same policy and the same ledger give the same
entries, and the same entries give the same measurement, on any machine, with no clock
and no network. A ledger with nothing adjudicated, a ledger too small to estimate
over, a ledger whose findings were judged under two different vocabularies, a ledger
with no contrast in it and a pair of groups that do not overlap are five different
facts, and the measurement refuses each of them with its own reason rather than
answering with a number it cannot stand behind.


### A vocabulary of your own

`research/society.yaml` names the collective's 13 positions, 8 phases and 18 triggers in
English. The ids are pyroduct's own names — an id the file names that pyroduct does not
define is refused, and a position pyroduct defines that the file does not name is a gap the
panel says out loud.

### A record of your own

The pages are the server's and the records are yours: the workspace is the one part of the
server a reader is meant to change. A record is a domain letter, a title and a body:

```bash
curl -X POST http://127.0.0.1:8080/api/entries \
  -H 'Content-Type: application/json' \
  -d '{"domain": "M", "title": "The failure I want to keep", "body": "The loop reached a position it could not leave."}'
```

The domain is one of `M`, `D`, `E`, `A`, `K` — the ring's own letters — and the server
assigns the number and the time. A record is refused, with the reason, when the domain is
not one of the five, when the title is empty, when the title is longer than 200 characters,
or when the body is longer than 20,000.

A record can also be corrected, and it stays the same record — the same number, the same
place in the workspace's order, the same time:

```bash
curl -X PUT http://127.0.0.1:8080/api/entries/1 \
  -H 'Content-Type: application/json' \
  -d '{"domain": "M", "title": "The failure I want to keep, corrected", "body": "The loop reached a position it could not leave."}'
```

The same rules apply to a correction as to a new record: a change the create path would
refuse is not a change, and a record that is not there cannot be corrected.

### Correcting a page

The pages were the project's own words, seeded on every start-up, and there was no way to
change them — so "editable content" meant the workspace and nothing else. A page can now
be corrected too, and the correction is stored beside the seeded words rather than over
them, so it survives the next start-up:

```bash
curl -X PUT http://127.0.0.1:8080/api/pages/model \
  -H 'Content-Type: application/json' \
  -d '{"title": "The model I read it as", "body": "What the model is, in my own words."}'
```

What a correction may change is what the page *says*: its title and its body. The slug,
the letter, the role and the place in the navigation are the site's shape, and a reader
who could move a page into the navigation bar would be editing the site rather than its
content.

A correction belongs to the language it was made in, because a page is said twice:

```bash
curl -X PUT 'http://127.0.0.1:8080/api/pages/model?lang=zh' \
  -H 'Content-Type: application/json' \
  -d '{"title": "我读出来的模型", "body": "用我自己的话说。"}'
```

The English page keeps the English prose until it is corrected in English too. The answer
says whose words these are — the page carries a `corrected` flag and the time of the
correction — and the reader's own words are shown as text, never as markup, because they
are the reader's and not the project's.

A correction needs a title: a page with no name is not a page. A page that is not there
cannot be corrected, and the refusal says which one is missing.

### Driving it from another agent

```bash
$ MAKED_MCP_PORT=8735 moon run --release --target native cmd/mcp &
$ curl -s http://127.0.0.1:8735/mcp \
    -H 'MCP-Protocol-Version: 2026-07-28' \
    -H 'Mcp-Method: tools/list' \
    -H 'Content-Type: application/json' \
    -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}'
```

## Gates and drift detectors

`moon fmt --check`, the two `moon check` targets, the backend and the frontend
suites, and `typos` on the prose are the baseline. A green suite says nothing
about a claim written in prose, so the detectors below run on top of that. The
last column says where each one runs, because a detector nobody runs is a
sentence nobody checks:

| Detector | Catches | Where it runs |
|---|---|---|
| `tools/check-readme.sh` and `tools/check-readme.ps1` | a number, a listing or a path this file states and the tree does not have | the CI, on every push |
| `tools/check-docs.sh` and `tools/check-docs.ps1` | the same, for the architecture documents, their graphs and their evidence tables | the CI, on every push |
| `tools/check-mutation-anchors.ps1` | an anchor that names a line the code has left behind — a guard that cannot fail, and a survivor that means nothing | by hand |
| `tools/mutate-backend.ps1`, `tools/mutate-frontend.ps1`, `tools/mutate-loop.ps1` | a behaviour the tests do not pin: every mutation has to be killed, and one that survives has to be accounted for | by hand — they rewrite the source and re-run the suites 236 times |
| `tools/integration-test.ps1` | a claim about the running server, checked against a server that is really running | the CI, on every push |
| `tools/dep-check.sh` | a pin that has moved under the version that names it — a warning on a push, a failure on a release | the CI, on every push |

The two document gates are twins: the same invariant written twice, once in
bash and once in PowerShell, because the CI runner is ubuntu and carries bash,
and a gate written only in PowerShell is a gate that does not run where the
build runs. Both print the same lines and they go red together.

**Every class a view draws has a rule in the stylesheet.** A class with no rule
is a panel that renders as the browser's default, which is what the loop panel
was before the stylesheet grew a block for it, and what the button the machine
panel switches with still was after it: no test draws a page, so no test can see
a rule that is not there. The gate derives the class set twice — once from the
views, once from the stylesheet — and prints the classes that have no rule by
name. An id is not a class, and neither is the label that points at one, so the
form fields are not demanded to carry rules they do not need.

**Current release**: v0.1.12 · **Repository**: <https://github.com/riantr/MAKED>

### Test and gate counts

| What | How many | How it is checked |
|---|---|---|
| Backend tests | 549 | `moon test --target native backend` |
| Frontend tests | 185 | `moon test --target js frontend` |
| Integration checks | 630 | `tools/integration-test.ps1` — against a server that is really running |
| Backend mutations | 181 | `tools/mutate-backend.ps1` |
| Frontend mutations | 65 | `tools/mutate-frontend.ps1` |
| Loop mutations | 16 | `tools/mutate-loop.ps1` |
| Mutation anchors | 262 | `tools/check-mutation-anchors.ps1` — and whether any is dead |
| CI gates | 18 | `ci.sh` |

The eighteen are the gates in `ci.sh`, and the CI workflow runs nine of them. The
three mutation batteries are not among the eighteen: they rewrite the source and
re-run the suites 262 times, which is an hour of work, and they are run by hand.

## Verification

Every number in this file was measured on the tree in this repository, on the
toolchain the workflow installs. These are the commands that measure it:

```bash
moon check --target native          # the backend type-checks
moon check --target js              # the browser bundle type-checks
moon fmt --check                    # the formatter is a gate
moon test --target native backend   # the backend suite
moon test --target js frontend      # the frontend suite
bash ci.sh                          # every gate, including the slow ones
```

On top of the two suites, a run has these:

| What | How | What it establishes |
|---|---|---|
| The integration suite | `tools/integration-test.ps1` — 630 checks against a server that is really running | the HTTP surface answers as this file says, and not only in the unit tests |
| The mutation batteries | `tools/mutate-backend.ps1`, `tools/mutate-frontend.ps1`, `tools/mutate-loop.ps1` — 262 mutations | the tests pin the behaviour: a mutation that survives is a behaviour nothing pins |
| The document gates | `tools/check-readme.sh` and `tools/check-readme.ps1`, `tools/check-docs.sh` and `tools/check-docs.ps1` | the claims in this file and in the architecture documents are the tree's |
| The anchor gate | `tools/check-mutation-anchors.ps1` | every mutation points at a line the code still has, so a survivor means something |
| The dependency check | `tools/dep-check.sh --strict` | the pins in `moon.mod` are the registry's newest |
| The prose | `typos` | the English is English |

### What has not been verified

Saying this is part of the verification, because a gate that only states what it
proves is a gate whose silence reads as a pass. These are the gaps:

- **No production load.** Nothing here has been run under real traffic. The gates run a
  local server and a local suite; they show that the answers are right, not that the
  server survives a crowd. No claim is made about how this behaves under load.
- **No older toolchain.** `moon 0.1.20261207` is what was exercised. No earlier version
  has been run against this tree, and the install script serves the current release, so a
  lower bound cannot honestly be quoted. The older moonc 0.10.22 was run against the
  published 0.1.9 source, and only to show that the broken pin fails there too.
- **One browser.** The browser app is exercised by the frontend suite and by the
  integration suite. It has not been driven through a matrix of browsers on real
  machines.
- **The macOS archive was built, not run.** v0.1.10 carries a `macos-arm64` archive,
  built on an arm64 `macos-15` runner. Nobody has unpacked it on a Mac and started the
  server, so what is verified is that the workflow builds it and attaches it, not that
  it runs. The `macos-14` label v0.1.9 asked for had been retired by GitHub, which is
  why that page carries two archives of three.
- **The third-party analysers are not gates.** `riantr/LunaFlow` and
  `riantr/moonbit_static_analysis` were run over the tree by hand, and not by the CI.
  LunaFlow — 0.1.50, run as `moonx riantr/LunaFlow@latest . --funnel` over this tree —
  parsed 75 files and 1704 functions, built a CFG for 600 of the 970 functions it
  analysed, and reported 37 findings in five families: 20 INDEX-OOB, 11 TAINT-INDEX,
  3 TAINT-INDEX-RANGE, 2 INTEGER-OVERFLOW and 1 INFINITE-LOOP (22 in project code and
  15 in test helpers). Each of the 37 was checked against the source and none was a
  reachable defect. Every index it flagged is bounded by a loop guard or an equality
  check the interval domain did not carry — `i < pieces.length() - 1` in `folder_of`,
  the length-equality return in `first_difference`, the `index_of` result in `tally` —
  the `serve_stdio` loop leaves through `running = false` at end of input rather than a
  `break` (closing stdin on the built `mcp.exe` exits 0), and the two overflow sites
  are `all.length() + 1` and `i * p + j` at lengths that leave Int32 only in an array
  no machine can hold. At its default level LunaFlow runs only the concrete layer and
  reported 3 findings, all inside that set. Its contract level had 14 escalated
  functions, found no contract to verify and proved nothing; no family was found by
  two independent lenses, and 13 claims could not be decided. The static analyser —
  0.7.3, run as `moonx riantr/moonbit_static_analysis@latest .` — reported no
  actionable defect over 79 files, but it understood 66 of them (83.5%) and stopped 13
  at their first parse error: 11 on the array spread `[..items]`, one on a function
  value called out of a list, one on a tuple pattern in a `for`. All three are syntax
  the compiler accepts, so they are the analyser's blind spot and not defects in the
  tree; the 13 files are where it did not look, and the 68 findings past their
  boundaries are counted and not shown — its silence about them is silence, not a clean
  bill. The same run declared 1183 notices (scope the analyser does not analyse) and
  checked 528 of the 2658 call sites it reached (19.8%).

## Used By

- `riantr/MAKED/backend` and `riantr/MAKED/frontend` — the two packages, used as
  a library: the loop, the API and the storage on one side, the single-page app
  on the other.
- `cmd/server`, `cmd/mcp` and `cmd/web` — the three executables in this module:
  the web server, the agent's server, and the browser bundle.
- [riantr/pyroduct](https://mooncakes.io/docs/riantr/pyroduct@0.1.35) — the
  state machine, the group states and the collective that the ring runs on.
- [riantr/moonbit_doubleML](https://mooncakes.io/docs/riantr/moonbit_doubleML@0.164.74) —
  the causal estimate.

Outside this repository: **none that the registry knows about.** The registry
lists **0 dependents** for `riantr/MAKED`, and nothing is claimed here that
cannot be named.

## Attribution

- License: MIT (see `LICENSE`).
- The state machine, the group states and the collective are
  [riantr/pyroduct](https://mooncakes.io/docs/riantr/pyroduct@0.1.35), and
  MAKED is the ring that runs on them.
- The front end is [rabbita](https://mooncakes.io/docs/moonbit-community/rabbita@0.18.0),
  and the HTTP server the micro-framework sits on is
  [moonback](https://mooncakes.io/docs/moonbitlang/moonback@0.9.0).
- The causal estimate is
  [riantr/moonbit_doubleML](https://mooncakes.io/docs/riantr/moonbit_doubleML@0.164.74).
- The protocol the agent's server speaks is the
  [Model Context Protocol](https://modelcontextprotocol.io), version 2026-07-28.
- The language is the [MoonBit Language Guide](https://www.moonbitlang.com/docs/).

## License

MIT License. See [LICENSE](LICENSE) for details.
