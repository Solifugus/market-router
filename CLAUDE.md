# Market Router — notes for agents

An AI-assisted market-intelligence workbench in gBASIC: twelve workflow
stages, versioned agent contracts, a living evidence-backed market model, an
MCP-first service and a desktop GUI that is its client. Read
`docs/design.md` first; it is authoritative, and a contradiction with it is
reported to the author, never silently edited either way. `docs/plan.md` is
the build plan (Phases A–F, milestones M0–M12), `docs/decisions.md` the
implementation rulings, `docs/findings.md` the friction log.

## Standing rules

- **Before writing gBASIC**, read `~/development/gbasic/docs/ai/START-HERE.md`
  and follow it (RULES, then UNLEARN, then GSQL). Ask the binary before
  guessing: `gbasic --doc NAME`, then `gbasic --check FILE` until clean, then
  run. The binary outranks every page.
- **Log findings as they happen**, in `docs/findings.md`, *before continuing*:
  gBASIC bugs, missing features, doc gaps and surprises, **and your own
  stumbles**. Append-only, DOGFOOD template, newest at the bottom.
- **Never edit `~/development/gbasic`.** Findings reach it through that
  repository's own process.
- **Every library lives in `src/`**, loaded as `load NAME from "../src/NAME.bas"`
  from tests and spikes. One file loaded by two spellings of its path is two
  libraries. Never name a file like a stdlib library (`web llm mcp crypto
  tools agent decision market discovery scoring retrieval reasoning rules
  persist intake schedule estate insight grid pdf nlq finance lending chart
  dates frame stats notation mail`), and never name a library function like
  a builtin (`list insert code record seed log write all`): `--check` reports
  the clash as a note, and a load-time note kills a detached child.
- **Tests never touch the network or a model.** `make test` runs
  `tests/run.sh`: each `tests/*_test.bas` beside its `.out`, byte for byte,
  with its own temporary `MARKET_ROUTER_STATE` and `MARKET_ROUTER_SETTINGS`
  pointed at nothing. Live checks are `make spikes` and `make live-*`.
  Every test that opens state calls `sandbox.require(cfg, ...)` first, and
  refuses (status 78) a provider other than mock or a state directory that
  already holds a database or token; a new test does the same.
- **Every `.bas` file starts with**
  `' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception`
  and `' Copyright 2026 Matthew C. Tedder`.
- **Build skeleton first** (`docs/plan.md`): each milestone a working whole,
  thin everywhere, before any part is thick. Milestones are `M<n>`, never
  "Stage": the product's own workflow owns Stage 1–12.

## Invariants (with design references)

- **Every operation is a catalog entry** in `src/ops.bas`, and `ops.call` is
  the only door: one authorization check, one input check, one audit record
  (design §10.1). A route or GUI action that opens the database itself is a
  bug. MCP (`src/mcpserver.bas`) publishes the catalog with `.` spelled `_`.
- **No model call inside a request handler** (§6.5). `stage.run` inserts
  rows; the pump in `src/main.bas` advances them from a timer. A record
  passed to a function is a copy, so `runs.tick` RETURNS the live-handle
  table `G` and main assigns it back.
- **Structured state is authoritative** (§20.1): findings, evidence, links,
  decisions and runs are rows; reports and chat are projections.
- **Every material statement is labelled** fact, inference, prediction,
  decision or unknown (§3.3), and nothing a model produces is approved until
  a person decides (§7.3). The active contract version is never edited in
  place (§6.3).
- **`store.bas` is the only module that loads `gsql`.** It converts at the
  boundary: NULL leaves as `nothing`, booleans go in as 0/1, integer columns
  take `round(x)`. Catch refusals by `store.refusal_code(e)` (`CHECK`,
  `DUPLICATE`, ...), never by message text.
- **Secrets never reach the database or a log.** The service token is a
  0600 file whose SHA-256 hex the `actor` row holds; model keys stay in the
  environment; the claude-code child runs with `ANTHROPIC_API_KEY` unset.
- **Loopback only** until TLS and roles are built (§13.2, §14).

## gBASIC traps met here

- `workers: 1`: a raise in a route handler ends the service, so every route
  goes through `guarded`; a raise in a watch body ends the process, so the
  pump body runs under `on error goto next` and prints the error.
- The event loop runs after `main` returns: never loop or sleep after
  `web.serve`. Report the port from `h.port`.
- `watch(http.events)` is declared before any `http.start`, or the loop
  drops the handle.
- `sha256(s)` answers raw bytes: `hex_encode(sha256(s))`.
- `find` misses with `nothing`: test `!= nothing`. `r["k"]` on a missing key
  is `unknown`, and `if` refuses an unknown: wrap with `default(...)`.
- `1 = true` is true: branch on `type(v) = "boolean"` where a value may be a
  number. Front matter and settings values are text for this reason.
- `mcp.call` hands back `content` as TEXT (the blocks joined); a tool's
  record is `decode(part.content)`. In-process, `mcp.handle` answers a
  record result as `structuredContent` beside the text block.
- `monotonic()` is a plain number of seconds, not a datetime: compare it
  with a number, never `< 30 seconds`.
- `--max-turns 1` with `--json-schema` reports `num_turns: 2`: structured
  output costs an internal turn. Read `structured_output` (a record), not
  `result` (its text).
- Settings are named in `config.defaults()`; the environment variable is
  `MARKET_ROUTER_<NAME>` except `MARKET_ROUTER_STATE` for `state_dir`.
- The G-SQL owner process lingers 3 s after the last close; a test that
  deletes its state directory at once is fine, the owner notices.

## Commands

    make init        state dir, schema, token, contracts (idempotent)
    make serve       the service on loopback: /health, /mcp, the run pump
    make test        golden tests, no network (make check parses everything)
    make ops-doc     regenerate docs/ops.md from the catalog
    gbasic src/main.bas actor-add NAME ROLE   a second token, printed once
    make live-claude / live-ollama            one real Stage 1 run (costs money / needs the box)
    make gui         the workbench, against `make serve` (gui.bas --self-test drives it offscreen)
    make spikes      the M0 proofs; some reach Claude or Ollama
