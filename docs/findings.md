# Findings

The friction log for Market Router: gBASIC bugs, missing features, doc gaps
and surprises, and the AI agents' own stumbles while building it. Append-only,
newest at the bottom, written before continuing the work. A later fix is a
`Status:` line or a new entry, never an edit. Entries follow
`~/development/gbasic/DOGFOOD.md`'s template plus the `agent-stumble` type.
Nothing here is edited into `~/development/gbasic`; findings reach it through
that repository's own process.

## 2026-12-06 — CC — while: designing the GUI against design §7.4
- **Type:** missing-feature
- **Severity:** high
- **What:** the `ui` module exposes no accessibility API: no accessible name,
  role, description or state announcement on a part, only `tip:` tooltips.
  Design §7.4 asks for screen-reader labels and state announcements.
- **Workaround:** full keyboard operation, text status glyphs beside colour,
  and the MCP surface for alternative clients. Screen-reader support is a
  platform ask.

## 2026-12-06 — CC — while: designing the run engine
- **Type:** missing-feature
- **Severity:** medium
- **What:** `llm.chat`/`llm.ask` block the caller and `llm` has no token
  streaming (a stated non-goal), so a long model call inside the single
  event loop would hold every request.
- **Workaround:** `llm.request(m, system, messages)` → `http.start` →
  `llm.answer(m, { status, body })`, advanced by the event loop; no
  token-level progress for Ollama.

## 2026-12-06 — CC — while: choosing the settings and contract file format
- **Type:** missing-feature
- **Severity:** low
- **What:** the stdlib has no YAML reader (deferred past 1.0).
- **Workaround:** `src/frontmatter.bas`, copied from scifi-writer, reads the
  YAML subset the files use.

## 2026-12-06 — CC — while: planning reports
- **Type:** missing-feature
- **Severity:** medium
- **What:** no Markdown-to-HTML and no templating in the stdlib (the `markdown`
  part renders only inside the UI).
- **Workaround:** reports are `gpdf` PDFs plus raw Markdown; the GUI shows
  Markdown in a `markdown` part.

## 2026-12-06 — CC — while: planning the MCP surface
- **Type:** doc-gap
- **Severity:** medium
- **What:** `docs/mcp_design.md` says the `mcp` client and server are tested
  only against each other; no third-party MCP client (Claude Desktop,
  `claude mcp add`) has been proven against a gBASIC server.
- **Workaround:** none needed for the GUI (gBASIC both ends); M8 adds a manual
  check with `claude mcp add`.

## 2026-12-06 — CC — while: validating contract output
- **Type:** missing-feature
- **Severity:** medium
- **What:** no JSON Schema validator in the stdlib; `tools` checks only its
  own parameter types and `json_schema(shape)` writes a schema but nothing
  reads one against a value.
- **Workaround:** `src/jsonschema.bas`, a validator for the subset the
  contracts use. A `json.validate(schema, value)` builtin would retire it.

## 2026-12-06 — CC — while: planning the claude-code provider
- **Type:** language-surprise
- **Severity:** low
- **What:** `process.read` frames nothing and there is no event source for a
  child's output, so a `claude -p` child must be polled from a timer.
- **Workaround:** the pump timer polls every live child each tick, as
  scifi-writer's `claude_stream` spike does.

## 2026-12-06 — CC — while: writing the schema
- **Type:** missing-feature
- **Severity:** low
- **What:** G-SQL has no partial unique index, so "one active contract
  version per contract" cannot be a constraint.
- **Workaround:** `contracts.activate` archives the former active row in the
  same transaction.

## 2026-12-06 — CC — while: writing the schema
- **Type:** missing-feature
- **Severity:** low
- **What:** G-SQL's temporal columns (`AS OF`) are a proposal, not built.
- **Workaround:** history is ordinary rows: `product_version`,
  `config_version`, `contract_version`, with status columns.

## 2026-12-06 — CC — while: hashing the service token
- **Type:** agent-stumble
- **Severity:** low
- **What:** I assumed `sha256(s)` answered hex text as most languages'
  helpers do; it answers the raw 32 bytes, and `--doc sha256` does not say
  which.
- **Workaround:** `hex_encode(sha256(s))`; probed before any row was written.

## 2026-12-06 — CC — while: hashing PDF bytes for a golden (M0 spike)
- **Type:** doc-gap
- **Severity:** medium
- **What:** `gbasic --doc sha256` says only "message digests"; the family
  answers raw bytes, and the first spike run printed binary as the hash.
- **Workaround:** `hex_encode(sha256(...))`. The doc line should say bytes and
  name `hex_encode`.

## 2026-12-06 — CC — while: looking up verbs before writing (M0 spikes)
- **Type:** doc-gap
- **Severity:** low
- **What:** `gbasic --doc` has no entry for `process.read`, `process.poll`,
  `timer.ticks`, `http.events` (they are handle methods and fields), and for
  `mcp.server`, `mcp.handle_http`, `web.serve`, `tools.define`, `llm.message`
  it prints only a signature and a file:line.
- **Workaround:** read `docs/reference.md` sections and the stdlib source at
  the given line.

## 2026-12-06 — CC — while: writing the MCP HTTP server (M0 spike)
- **Type:** doc-gap
- **Severity:** low
- **What:** `mcp.handle_http` refuses unless `opts` carries `origins` and a
  `session_secret` of at least 32 bytes; neither is in `--doc`, only in
  `docs/mcp_design.md` §8. The `tools.define` entry shape likewise had to
  come from `tests/tools_test.bas`.
- **Workaround:** copied the shapes from Transward's `mcpserver.bas`.

## 2026-12-06 — CC — while: placing a rule under a paragraph in gpdf (M0 spike)
- **Type:** missing-feature
- **Severity:** low
- **What:** `gpdf.rule` needs an absolute `y` and there is no public verb for
  the cursor position or "move down n points"; `doc.cursor` and `doc.margin`
  are internal.
- **Workaround:** read `d.cursor.y` and `d.margin` and assigned `d.cursor`
  directly, since a document is a plain record.

## 2026-12-06 — CC — while: nearest-neighbour over a join (M0 spike)
- **Type:** perf
- **Severity:** medium
- **What:** `... from embedding m join finding f on ... order by e <=> $1 limit
  3` plans as a Nested Loop; the HNSW index is used only when the ORDER BY is
  over `embedding` alone.
- **Workaround:** nearest-neighbour in a derived table over `embedding`, then
  join to `finding`.

## 2026-12-06 — CC — while: adding JSON mode to an llm request (M0 spike)
- **Type:** missing-feature
- **Severity:** low
- **What:** `llm.request`/`llm.local` expose no way to add `response_format`
  (or any extra body field) to the OpenAI-format body; `llm.ask_json` exists
  but blocks.
- **Workaround:** `decode(req.body)`, add the field, `req.body = json_encode(...)`.

## 2026-12-06 — CC — while: Claude Code headless with a schema (M0 spike; not gBASIC)
- **Type:** language-surprise
- **Severity:** low
- **What:** `--max-turns 1` with `--json-schema` reports `num_turns: 2` and is
  not refused; `result` (text) and `structured_output` (record) print the
  same through gBASIC's renderer, only `type()` tells them apart.
- **Workaround:** read `structured_output`; print `type()` when a field's
  kind matters.

## 2026-12-06 — CC — while: re-running the G-SQL spike (agent stumble)
- **Type:** agent-stumble
- **Severity:** low
- **What:** dropped two of the three tables the spike creates, so the second
  run died on `create table`; and piped the run through `tail -4`, which hid
  the error line (stdout block-buffered under a pipe, as UNLEARN warns).
- **Workaround:** `drop table if exists`; look at full output or run with
  `--line-buffered` when piping.

## 2026-12-06 — CC — while: naming the environment variable for the state directory (agent stumble)
- **Type:** agent-stumble
- **Severity:** medium
- **What:** the setting is `state_dir`, so the environment loop looked for
  `MARKET_ROUTER_STATE_DIR` while the tests set `MARKET_ROUTER_STATE`; every
  test shared the repository's `state/` and the second saw the first's
  product. The symptom ("token false", a conflict on a fresh database) pointed
  nowhere near the cause.
- **Workaround:** `config.env_name` maps `state_dir` to `STATE`; the tests
  each get a fresh directory from `tests/run.sh`.

## 2026-12-06 — CC — while: naming library functions (agent stumble)
- **Type:** agent-stumble
- **Severity:** low
- **What:** named library functions `list`, `insert`, `code`, `record`, `seed`,
  `log`, `write`, `all` and `--check` reported each as a note (2102): a
  library function named like a builtin. Harmless while qualified, but a
  load-time note is what kills a detached child.
- **Workaround:** renamed (`steps`, `insert_row`, `refusal_code`,
  `record_event`, `seed_rows`, `seed_all`, `search`, `recent`); the names to
  avoid are in CLAUDE.md.

## 2026-12-06 — CC — while: reading an MCP tool result in the client (agent stumble)
- **Type:** doc-gap
- **Severity:** low
- **What:** `mcp.call` hands back `content` as the text blocks joined, so
  `part.content.field` raises "field access expects a record" while the same
  tool's in-process reply carries `structuredContent`. `--doc mcp.call` says
  "the same shape tools.dispatch returns" without saying the content is text.
- **Workaround:** `decode(part.content)` on the client side.

## 2026-12-06 — CC — while: timing a wait in a test (agent stumble)
- **Type:** language-surprise
- **Severity:** low
- **What:** wrote `monotonic() - started < 30 seconds`; `monotonic()` answers a
  plain number, and the comparison raised "duration comparison requires
  duration values". The server child was left running when the test died.
- **Workaround:** compare with a number; stop the child before any assertion
  that can raise, or run the body under `on error`.

## 2026-12-06 — CC — while: discarding the answer of a statement run for effect
- **Type:** language-surprise
- **Severity:** low
- **What:** `gsql.exec` answers `{ command, rows_affected }`, so every
  `store.exec(...)` written as a statement warned 2101 (result discarded)
  through the whole suite.
- **Workaround:** `store.exec` ends with `return nothing`; `store.run_sql`
  answers the record for a caller that counts rows.

## 2026-12-06 — CC — while: clamping a list limit (M2, agent stumble)
- **Type:** agent-stumble
- **Severity:** low
- **What:** wrote `max(1, min(n, 500))`; gBASIC's `max` and `min` take one
  numeric array, and the call raised "max expects one numeric array, got 2
  arguments" only when the handler ran. `--check` passed it.
- **Workaround:** `max([1, min([n, 500])])`.

## 2026-12-06 — CC — while: proving the permission boundary through MCP (M2)
- **Type:** language-surprise
- **Severity:** low
- **What:** the stdlib `tools` layer checks a tool's required parameters before
  its function runs, so a viewer's `tools/call` with empty arguments is refused
  as a missing parameter (plain text, not our JSON refusal) before `ops.call`
  can say forbidden. Through `ops.call` the order is authorization first.
- **Workaround:** none needed (the schema is public in `tools/list`); the
  boundary test sends well-typed arguments so the refusal it sees is ours.

## 2026-12-06 — CC — while: writing the run-stage command (M3, agent stumble)
- **Type:** agent-stumble
- **Severity:** low
- **What:** renamed a variable `input` (a builtin's name) to `ask` and missed
  one read, `input.stage_no`. `--check` passed the file; the run raised
  "'input' is a built-in function, not a variable". A field read on a builtin's
  name that is never assigned could be a check-time diagnostic.
- **Workaround:** fixed the read; never name a variable like a builtin.

## 2026-12-06 — CC — while: the first live runs (M3; not gBASIC)
- **Type:** surprise
- **Severity:** medium
- **What:** `make live-claude` completed Stage 1 on the DBman brief in 30 s for
  $0.0977 (claude-opus-5-5, 3512 output tokens, 3435 cache-write, 35 findings:
  19 fact, 9 inference, 7 unknown). `make live-ollama` against 192.168.1.161
  with llama3.1:8b also completed and validated first time (18 findings), but
  took 567 s of the 600 s run timeout: `/api/ps` there shows `size_vram: 0`,
  so the 3070 box is running the model on its CPU. It also loads it with
  `context_length: 4096`, which the later stages' prompts will outgrow, and
  the OpenAI-compatible endpoint cannot raise `num_ctx` per request.
- **Workaround:** none in code. The box needs Ollama to see its GPU, and
  `OLLAMA_CONTEXT_LENGTH` raised on the server; until then the bulk rung
  stays on claude-code or a small local model.

## 2026-12-06 — CC — while: reading Claude Code's usage (M3; not gBASIC)
- **Type:** surprise
- **Severity:** low
- **What:** a headless run reports `input_tokens: 2` beside
  `cache_creation_input_tokens: 3435`: almost the whole prompt is counted as a
  cache write, so `tokens_input` alone understates what was sent.
- **Workaround:** all four counts are stored on `model_run`; read input as the
  sum of input, cache read and cache write.

## 2026-12-06 — CC — while: testing the JSON Schema validator (M4, agent stumble)
- **Type:** agent-stumble
- **Severity:** medium
- **What:** M1's `jsonschema.bas` tested `s["additionalProperties"] = false`; on a
  schema without that key the read is `unknown`, the comparison is `unknown`,
  and `else if` raised "unknown cannot be used as a condition" on the first
  extra field. Every shipped contract sets the key, so no run met it; a new
  contract would have crashed its run in validation. RULES card item 10, met
  anyway.
- **Workaround:** `default(s["additionalProperties"], true) = false`;
  `jsonschema_test` pins the open-object case.

## 2026-12-06 — CC — while: declaring the workbench window (M5)
- **Type:** language-surprise
- **Severity:** low
- **What:** `button next( ... )` is a parse error ("unexpected `next`"), although
  UNLEARN lists `next` among the keywords usable as ordinary names; inside a
  `window` a part's name is not an ordinary name. A function named `step` (a
  keyword, `for ... step`) failed the same way where a handler called it.
- **Workaround:** `go_prev`/`go_next` and `move_stage`.

## 2026-12-06 — CC — while: writing the parity test (M5)
- **Type:** language-surprise
- **Severity:** low
- **What:** in a file with no `program` block, a function defined below the
  top-level statement that calls it is "undefined function" at run time,
  though `--check` passes the file. Inside a `program` block (and in a
  library) the order does not matter.
- **Workaround:** define top-level helpers before the statements that use
  them.

## 2026-12-06 — CC — while: running Stage 2 from the workbench (M6)
- **Type:** language-surprise
- **Severity:** medium
- **What:** the stdlib `tools` layer reads any record a tool returns with a
  string `error` field as the tool reporting failure (tools.bas, "a tool may
  also report failure by RETURNING an error"). `run.status` returned the run
  row, whose `error` column is text once a run fails, so over MCP a failed
  run's status arrived as a refused call while in-process it was an ordinary
  answer. The GUI showed the error text as if the call had failed and
  stopped polling. Nothing in `--doc tools.define` says the field name is
  reserved.
- **Workaround:** `run.status` answers the run's error as `failure`. Any
  catalog answer must keep `error` out of its top level.

## 2026-12-06 — CC — while: the first live research run (M6; not gBASIC)
- **Type:** surprise
- **Severity:** high
- **What:** `claude -p --tools WebSearch,WebFetch` makes the tools available
  but does not approve them. A short prompt's single search went through, but
  the Stage 4 prompt's searches and fetches were denied
  (`permission_denials`: 6-7 per run): a headless run cannot ask, so it
  refuses. The first live Stage 4 run then produced 12 signals from the
  inputs alone, all `inference`, citing nothing; the second, after the
  `research_cites` rule was added, failed twice saying its searches had been
  refused. M0's spike passed because its prompt made one search.
- **Workaround:** `claude_spec` adds `--allowedTools` with the contract's
  tools. The same call then ran 20 turns with no denials and cited 14 pages.
  `model_run.turns` now records each attempt's turns, and a research stage
  that cites nothing is refused (`research_cites`).

## 2026-12-06 — CC — while: reading the first live Stage 5 answer (M6; contract)
- **Type:** surprise
- **Severity:** low
- **What:** Stage 5 listed "Positioning gap across alternatives" as an
  alternative (`alt_type: partial`): the model used the list to carry a
  conclusion that belongs to Stage 6. The schema cannot tell an alternative
  from a remark about alternatives.
- **Workaround:** none yet; for M11's contract revision: say in Stage 5's
  instruction that every entry names a product, service or practice a buyer
  could choose instead, and give conclusions to open questions or Stage 6.

## 2026-12-07 — CC — while: reading the first live Stage 9 answer (M7; design)
- **Type:** surprise
- **Severity:** low
- **What:** three different events gave `sessionize.com` as their domain (the
  call-for-papers platform they use), so identity resolution linked them as
  duplicates. A domain identifies an organization only when it is the
  organization's own.
- **Workaround:** `identity.platforms()` lists shared hosts whose domain
  gives no key (the name key decides), and the Stage 9 contract asks for the
  organization's own domain.

## 2026-12-07 — CC — while: declaring outputs for the read tools (M8)
- **Type:** language-surprise
- **Severity:** low
- **What:** a `tools.define` output field is checked with the parameter type
  predicates, so a field whose value is `nothing` fails "should be a string"
  even when the field is declared not required; there is no nullable type.
  Most of our read answers have nullable top-level fields.
- **Workaround:** the MCP edge leaves a top-level field with no value out of
  the answer, and such fields are declared not required. The GUI then met
  absent fields where it had met nulls, and `is_nothing(r["x"])` is false
  for an absent field (it is `unknown`): its reads became
  `default(r["x"], nothing)` (agent stumble, RULES card item 11).

## 2026-12-07 — CC — while: proving a third-party MCP client (M8)
- **Type:** doc-gap
- **Severity:** low
- **Status:** the 2026-12-06 entry "no third-party MCP client has been
  proven against a gBASIC server" is answered for this server: Claude Code
  (`claude -p --mcp-config`, HTTP transport, bearer header) listed the tools,
  created a product and read two others, with no denials once the tools were
  in `--allowedTools`.

## 2026-12-07 — CC — while: making the first live report (M9; design)
- **Type:** surprise
- **Severity:** medium
- **What:** the first report of the live DBman model held 253 conclusions,
  many twice or three times: a rerun replaced only findings whose key it
  reproduced, and a live model picks fresh keys every run, so Stage 1's
  three runs (Claude, Ollama, Claude) and Stage 4's two sat side by side.
  The mock never showed it because its keys never change.
- **Workaround:** a committing run withdraws the earlier runs' undecided
  findings in its stage that it did not reproduce ("superseded by run N");
  anything a person proposed or decided is left alone. Applied once to the
  live state with the same function; the second report holds 203.

## 2026-12-07 — CC — while: the live Transward run (M11; contract)
- **Type:** surprise
- **Severity:** medium
- **What:** Stage 6 failed with `error_max_turns` on its first live
  Transward run: `--max-turns 1` with `--json-schema` passed for Stage 1 and
  for DBman's Stage 6, but this larger answer needed room for Claude Code to
  correct its own structured output, and one turn is none. The refusal is
  the provider's, so the engine rightly did not retry it.
- **Workaround:** the judgment contracts (Stages 2, 3, 6) allow three turns;
  Stage 1 keeps one, having never needed more.

## 2026-12-08 — CC — while: rerunning Stage 1 on Transward's revised brief (M11; contract)
- **Type:** stumble
- **Severity:** low
- **What:** Stage 1 failed with `error_max_turns` (54 s, $0.17) once the
  brief grew by the creator's answers: the same failure Stage 6 had, which I
  had fixed for the judgment stages only, reasoning that Stage 1 "never
  needed more". A longer brief makes a longer answer, and one turn leaves no
  room for Claude Code to correct its structured output.
- **Workaround:** Stage 1 allows three turns too (contract version 2,
  activated by the local administrator). Every structured-output contract
  should have room for a correction; Stages 4, 5, 7 and 9 already do.


## 2026-12-08 — CC — while: reviewing Transward's findings with its creator (M11; evidence)
- **Type:** stumble
- **Severity:** low
- **What:** Many findings showed the same source twice, which I took for a
  double write. It was not: all 24 pairs in the live state came from one
  run citing two different passages of one page (none had the same
  excerpt), and some cite a page once as supporting and once as
  contradicting. `research.vet` kept each citation as its own row, so the
  handoff listed the page twice and the report numbered it twice on one
  finding.
- **Workaround:** `research.vet` joins a page cited twice the same way into
  one row, its passages within `excerpt_chars`; supports and contradicts
  stay apart. The report and the handoff collapse the rows already stored
  the same way; the rows themselves are left as recorded.

## 2026-12-08 — CC — while: the same fix (gBASIC; doc gap)
- **Type:** doc gap
- **Severity:** low
- **What:** `gbasic --doc contains` documents `contains(array, value)` only,
  but `contains("abc def", "c d")` answers true: it is also a substring
  test on text. Probed before relying on it.

## 2026-12-08 — CC — while: building Stage 8 (M12; tests)
- **Type:** stumble
- **Severity:** medium
- **What:** To diff four failing tests I ran them as `gbasic
  tests/X_test.bas` instead of through `tests/run.sh`, so they ran against
  the live `state/` with the live settings (provider claude-code), not a
  temporary state with the mock. They queued four DBman runs (31-34, Stages
  1-4) on claude-code, created a product "DBman Pro!" (id 3) and a Stage 1
  contract draft (v3), and wrote audit rows; two runs' jobs were marked
  running. No claude child survived (the tests died on runtime errors) and
  no cost was recorded.
- **Workaround:** the four runs cancelled through `run.cancel` as the local
  administrator and one pump tick; DBman's stages are back to Needs Review.
  Product 3 and the draft stay: the catalog has no delete for either, and
  both are inert. The audit rows stay as a true record. A single test runs
  only with its own state: `MARKET_ROUTER_STATE=$(mktemp -d)
  MARKET_ROUTER_SETTINGS=/nonexistent MARKET_ROUTER_PROVIDER=mock gbasic
  tests/X_test.bas`. A test that refuses to run against a state directory
  holding a service token would make this mistake impossible; not built.

## 2026-12-08 — CC — while: rerunning Stage 9 on Transward after Stage 8 (M12; dedupe)
- **Type:** surprise
- **Severity:** low
- **What:** The rerun (run 36, $0.80) proposed six opportunities that are all
  ones the creator had already decided: four were matched (Show HN and the
  WinSCP forum by domain, linked `duplicates`; the ACU conference and the
  MCP Registry by key, `supersedes`), two were not. winget came back as
  "Microsoft – Windows Package Manager" at `learn.microsoft.com/...`, a
  shared platform host, so its domain key is empty by design and its name
  key ("microsoft windows package manager") is not the earlier one's
  ("microsoft"); the error-string guides came back as "Transward (own
  content)" rather than the OpenSSH project. I first called the first a
  normaliser bug; it is not. Exact keys miss a reworded name, which is what
  the optional embedding path is for, and it is off here.
- **Workaround:** a person merges them. Worth considering: a rerun of Stage
  9 tells the model which opportunities are already decided, so it looks
  for new ones instead of re-finding the old.

## 2026-12-11 — CC — follow-up: tests against the live state (M12; tests)
- **Type:** stumble (closed)
- **Severity:** low
- **What:** The guard the 2026-12-08 entry called "not built" is built:
  `src/sandbox.bas`. Every test that opens state, and `gui.bas
  --self-test`, calls `sandbox.require(cfg, who)` before anything else and
  exits 78 unless the provider is mock and the state directory holds no
  database and no token. Checked by hand against the live state: three
  refusals, nothing opened.

## 2026-12-12 — CC — while: building the API adapters (M14; providers)
- **Type:** surprise
- **Severity:** low
- **What:** `llm.local`, `llm.anthropic` and `llm.openai` handles default
  to `max_tokens: 1024`, and the Ollama provider never raised it, so every
  Ollama stage run asked for at most 1024 output tokens: short for a stage
  answer of twenty findings. Not checked whether a past Ollama run was cut
  by it. Also found: `ANTHROPIC_API_KEY` is set in the shell the tests run
  from, so a test of the "unfunded" refusal passed or failed by who ran it.
- **Workaround:** `max_output_tokens` (8192) on every HTTP provider's
  handle; `tests/run.sh` unsets `ANTHROPIC_API_KEY` and `OPENAI_API_KEY`.
