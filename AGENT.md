# Driving MAKED from another agent

MAKED is an adversarial knowledge loop: five domains in a ring — Model, Data,
Experience, Attack, Knowledge — each the overcoming of the one before it. Which
slot can push a position is answered by the transition table, never by a
hard-coded guess, and a position the table cannot move is reported as blocked
rather than silently skipped.

Two things an agent can do with it: **read** where the loop stands and what it
may do next, and **move** it. There are two ways in, and they answer the same
questions.

## The short version

```
1. GET /api/agent
```

That is the discovery document. It carries the seven tools with their argument
schemas, the instructions for calling them, the plain HTTP endpoints that ask
the same questions, and the four files MAKED runs on. An agent that reads it
needs nothing else to drive the loop.

## The Model Context Protocol

MAKED speaks MCP, version **2026-07-28**. Build the server and point your
agent at it:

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

The server speaks stdio by default. Set `MAKED_MCP_PORT` and it speaks HTTP
instead, on the port you name, at `/mcp`.

Two things about this protocol version are worth knowing before you wire it up:

- **There is no handshake.** `initialize` is not a method in 2026-07-28; the
  server answers it with `-32601 Method not found`. The entry point is
  `server/discover`.
- **Every request carries its own version.** Each request's `params._meta` must
  contain `io.modelcontextprotocol/protocolVersion` (a string) and
  `io.modelcontextprotocol/clientCapabilities` (an object). A request without
  them is refused with `-32602`.

Over HTTP there are two more: the `MCP-Protocol-Version: 2026-07-28` header,
and an `Mcp-Method: <method>` header naming the method the body carries.

> The agent's server **is** in the published release artifacts: the archive
> carries the web server, the browser bundle and the agent's server.

## The seven tools

| Tool | Arguments | What it answers |
|---|---|---|
| `maked_status` | `lang` | where the loop stands, what the last move did, what the run adds up to, whether it is still finding ground |
| `maked_options` | `depth`, `lang` | the slots that can move, the slots that cannot and why, the successors the table declined to choose between |
| `maked_step` | `slot`, `target`, `lang` | take a move, and say what happened |
| `maked_model` | — | the machine as data: domains, positions, slots, and the rule for every pair |
| `maked_society` | `trigger`, `lang` | where the collective stands; with a trigger, take that move |
| `maked_sessions` | `lang` | the named explorations, and which one is in front of us |
| `maked_export` | `session_id`, `format`, `lang` | one exploration as Markdown (to read) or JSON (to process) |

The order that works: **`maked_status` → `maked_options` → `maked_step`**.

`maked_step` with no slot lets the table choose; with a slot you choose; with
a `target` you answer a question the table asked. Every answer is in
sentences, with the ids beside them for when you want to be exact.

`lang` is the language to answer in: `"en"` or `"zh"`, and `"en"` when it is
left out. The Chinese is the table's own vocabulary — a position is called 立位
because pyroduct calls it that — and the sentences are written in Chinese
rather than translated from the English ones.

## The same questions over plain HTTP

| Method | Path | Tool |
|---|---|---|
| `GET` | `/api/loop/status` | `maked_status` |
| `GET` | `/api/loop/continuations` | `maked_options` |
| `POST` | `/api/loop/step` | `maked_step` |
| `POST` | `/api/loop/step/:slot` | `maked_step` |
| `GET` | `/api/model` | `maked_model` |
| `GET` | `/api/society` | `maked_society` |
| `POST` | `/api/society/step` | `maked_society` |
| `GET` | `/api/sessions` | `maked_sessions` |
| `GET` | `/api/sessions/:id/export` | `maked_export` |

The loop, the timeline and the research endpoints take `?lang=zh` as well:
`GET /api/loop/status?lang=zh`. The export takes it too:
`GET /api/sessions/1/export?format=md&lang=zh`. `GET /api/model` does not
need it — the model carries both vocabularies, so a client can choose for
itself.

## Driving a QA round

The seven tools above move the subject loop. A **QA round** is a different
thing — a round of a scanner's findings, written down, ruled on, and measured —
and it has its own routes. They are listed apart from the tools in the
discovery document, under `qa`, so the two can be told apart.

| Method | Path | What it takes |
|---|---|---|
| `GET` | `/api/classify` | policy=<file>&corpus=<folder> |
| `POST` | `/api/findings` | policy=<file>&corpus=<folder> |
| `GET` | `/api/entries` | — |
| `PUT` | `/api/entries/:id/adjudication` | {"ruling": "<the word you rule by>"} |
| `GET` | `/api/adjudication` | analyser=<name>, or nothing |
| `GET` | `/api/pages/:slug` | slug=knowledge |

The order is the order the flywheel turns in.

1. **`GET /api/classify`** says what one analyser's policy means about a
   round's findings. The policy is a file, and it is per analyser version.
2. **`POST /api/findings`** writes those findings into the ledger, one entry
   per finding the policy covers. The entry is the document: the round's own
   front matter and the policy's words, titled by the site. Writing the same
   round twice writes nothing the second time.
3. **`PUT /api/entries/:id/adjudication`** is your ruling on one finding. It
   is written **over** the entry, at the head of its body under `RULING:`, so
   the round's own verdict is still there beside it to be compared with.
   A second ruling replaces the first.
4. **`GET /api/adjudication`** measures the rulings: what the round's low
   confidence does to the chance that a finding is ruled a false positive,
   holding the finding's class constant. It answers with the estimate, its
   interval, the balance of the two groups, whether they overlap, and how
   wrong the estimate could be. It refuses, with a reason, when the ledger
   cannot answer — and a refusal carries no number, because a zero next to no
   data is a finding nobody made.
5. **`GET /api/pages/:slug`**, with the slug `knowledge`, is where the answer is
   read. The Knowledge page carries the measurement on it, computed from the
   ledger when the page is read; the page's own words stay where they were.

MAKED records the rulings and does the arithmetic. **What a finding IS, is
yours** — MAKED does not run the analyser, does not judge the code, and does
not decide the ruling.

## Changing the machine

The machine is a file, and it can be changed while the server runs.
`GET /api/models` lists the machines on offer — the built-in one, and the
machine files that sit beside the running one — and `PUT /api/model` switches
to one of them:

```
PUT /api/model
{"path": "models/product-iteration.yaml"}
```

A file that cannot be read as a machine is refused with the reason, and the
machine in force keeps running. An empty path is the built-in machine, which
is the way back to it.

The answer is a step's answer plus the machine: the loop status with the
session state folded in. A switch resets the loop and opens a new exploration,
so a client that took only the machine back would be showing the old run's
position under the new machine's names — read `current_domain`, `slots` and
`session_state` out of this one body rather than asking again.

The index page offers the same switch as a machine panel, so a person needs no
terminal for it.

Every exploration carries the machine it was run on and is read through that
machine, so a run of one machine is never described in the words of another.
A change opens a new exploration on the new machine and leaves the old one
where it is; opening that old exploration brings its machine back with it.

## The four files

Everything a person would want to change is a file, and the environment
variable names it.

| File | Named by | What it decides |
|---|---|---|
| The machine | `MAKED_MODEL` | the domains, positions, slots and rules the loop runs on |
| The mapping table | `MAKED_RESEARCH` | what a document means — which words make a rule fire, and which slot it drives |
| The society vocabulary | `MAKED_SOCIETY` | the English words for the collective's positions and moves |
| The corpus | `MAKED_CORPUS` | where the documents come from: arxiv, a feed, or your own folder |

A file that cannot be read stops MAKED before it serves anything, and the
reason is on stderr. A rule that names a slot the running machine does not
have is refused at start-up: it is a rule about nowhere.

A rule of the mapping table may carry Chinese as well as English:
`label_zh`, `notes_zh` and `keywords_zh`. The words a rule matches are not the
reader's language — the corpus is the reader's own and may hold either — but
the name of the rule that fired is, so a request that asks for Chinese is
answered with the Chinese name of the rule. A rule with no Chinese name is
shown in English, exactly as a name of the machine's is.

## Working *on* MAKED rather than driving it

If your job is to change MAKED — not to run it — read [AGENTS.md](AGENTS.md)
instead: the MoonBit conventions, the build rules, and the two gates that
check the tests themselves.
