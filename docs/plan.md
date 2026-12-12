# Market Router — build plan

Companion to `docs/design.md`. Milestones are `M<n>` under lettered phases so
they never collide with the product's Stage 1–12. Each milestone ends with a
working program and `make test` green; **Accept** says what proves it, and
**Delivered.** is written afterwards with what actually happened. Built
skeleton-first: a thin running whole before any part is thick.

## Test strategy

- Golden tests, `tests/NAME_test.bas` beside `NAME_test.out`, run by
  `tests/run.sh` offscreen with a fresh `MARKET_ROUTER_STATE` each; no
  network, no model, no `~/.config`.
- Service tests call `ops.call` and `mcpserver.handle_line` in-process. One
  loopback test spawns `serve --port 0` and connects with `mcp.connect`.
- Run-engine tests drive providers with canned bytes and a fake child script.
- Live checks (`make spikes`, `make live-*`) reach Claude Code or Ollama and
  are never part of `make test`.

## Phase A — Ground

### M0 — Spikes ✅ DONE
- `spikes/claude_schema.bas`: `claude -p --output-format json --json-schema`
  with and without `--tools WebSearch,WebFetch`.
- `spikes/mcp_ui_client.bas` + `mcp_mini_server.bas`: a `ui` window as an
  MCP client over HTTP of a gBASIC server in another process.
- `spikes/gsql_vector.bas`: v1 DDL subset, `vector`/HNSW, refusal codes.
- `spikes/gpdf_table.bas`: byte-stable PDF with a pinned `created:`.
- `spikes/ollama_json.bas`: `llm.request` → `http.start` → `llm.answer`, JSON mode.
- **Accept:** each prints a `VERDICT:` line; findings logged.
- **Delivered.** All five PASS on 2026-12-06. Claude's structured result is
  the `structured_output` record (`result` holds its text); web tools worked
  in 4 turns for about $0.03; `--max-turns 1` still reports `num_turns: 2`.
  The window stayed responsive while calling; `mcp.tools_of` accepts dotted
  names. `CHECK`, `DUPLICATE`, `FOREIGN_KEY` and `TYPE` are catchable by
  code; NULL reads back as `unknown`; HNSW is used only when the ORDER BY is
  over the embedding table alone. Two PDF builds are byte-identical. Ollama
  JSON mode needs `response_format` spliced into `req.body`; the 3070 box was
  unreachable that day, so localhost `llama3.2:3b` answered in 8.6 s.

### M1 — Walking skeleton ✅ DONE
- `config frontmatter result store migrations audit stages jsonschema
  contracts findings providers(mock) runs ops mcpserver bootstrap main`.
- Thread: `init` → `product.create` → `stage.run` (mock) → pump → findings →
  `finding.list`, through `ops.call`, through `mcp.handle` in-process, and
  over loopback via `mcp.connect`.
- **Accept:** `make test` green with `store_test ops_test mcp_test
  skeleton_test loopback_test`; `init` idempotent.
- **Delivered.** 2026-12-06. Eleven catalog operations; a Stage 1 mock run
  yields 16 findings in ten categories with one creator-evidence row each;
  a rerun replaces Proposed findings instead of duplicating them; the
  loopback test reaches the real server with the installation's token and
  watches the pump finish the run.

## Phase B — Service

### M2 — Catalog, authorization, audit ✅ DONE
- Remaining ops: `product.revise product_version.approve run.cancel
  finding.propose finding.decide contract.draft contract.update_draft
  contract.activate event.recent audit.recent`; `actor` management for a
  second token.
- `ops_boundary_test` proves each op's least permission (a viewer is
  refused on every command); `audit_test` shows one row per mutation with
  actor, via and client; `make ops-doc` output committed and diff-clean.
- **Accept:** the tests above green; `docs/ops.md` regenerated.
- **Delivered.** 2026-12-06. 25 catalog operations: the ten above plus
  `actor.list actor.create actor.disable actor.enable` and a `main.bas
  actor-add NAME ROLE` command. `make test` runs 11 golden tests:
  `ops_boundary_test` checks all 25 operations against all four roles, with no
  mismatches, and refuses a viewer on all 13 commands through `ops.call` and
  through MCP; `audit_test` gets 10 rows for 10 attempts (refusals included)
  and finds the issued token in none; `versions_test contract_test
  decide_test actor_test` cover the new operations' behaviour; and the
  loopback test issues a viewer token over MCP and is refused with it. Thin
  where M4 thickens: `finding.decide` does five of the nine actions; product
  approval does not yet start the stale wave; contract activation archives
  but has no side-by-side test or rollback.

### M3 — Run engine, providers, budgets ✅ DONE
- `providers.bas`: `claude_args/claude_prompt/claude_take` (from the spike:
  `--json-schema`, `--max-budget-usd`, `--tools`, `structured_output`,
  `total_cost_usd`, `usage`) and `ollama_request/ollama_take` (JSON mode
  spliced into the body); `runs.start` launches `process.start` and
  `http.start`; `runs.tick` polls children, honours `cancel_requested` and
  `run_timeout`, retries transport and invalid-output failures with
  backoff while `attempt < max_attempts`; `runs.on_http` completes Ollama
  runs; the ladder maps task class → provider/model in settings.
- `runs_test` drives the lifecycle with a fake child (`tests/fixtures/
  fake_claude.bas` printing canned JSON after a delay): states, attempts,
  cancel, timeout, idempotency. `make live-claude` and `make live-ollama`
  complete one Stage 1 run on `tests/fixtures/brief_dbman.md` (manual).
- **Accept:** `runs_test providers_test` green; one live run per provider
  recorded in findings.
- **Delivered.** 2026-12-06. `make test` runs 13 golden tests. `runs_test`
  drives a fake `claude` child through a clean run, a crash then success, an
  invalid answer then success, two invalid answers (failed), a budget refusal
  and a timeout (neither retried), a cancel that stops the live child, a
  restart that recovers the running job, and an idempotent requeue; the
  second attempt is given $1.99 of the $2.00 budget. `providers_test` reads
  canned claude and Ollama answers and checks the ladder. `main.bas run-stage`
  serves `make live-*`: Claude Code finished Stage 1 on DBman in 30 s for
  $0.098 (35 findings); Ollama's llama3.1:8b on the 3070 box finished in 567 s
  (18 findings) because that box runs it on CPU (findings.md). The Ollama
  http path is proven only live; no golden test serves a fake Ollama yet.
  Corrective retry (the errors in the next prompt) remains M4's.

### M4 — Stage 1 as the reference stage; contract workbench core ✅ DONE
- Corrective retry on an invalid output (the errors appended to the prompt);
  `commit_run_output` upsert rules complete (an approved finding is never
  touched; a new Proposed row with a `supersedes` link); `finding.decide`
  state machine (§4.10 actions → §5.2 statuses) writing `decision` rows;
  `stages.propagate` stale wave over `stage_dependency` and
  `finding_link(depends_on)`; `product.revise` + `product_version.approve`
  trigger it; `contract.draft` → `contract.update_draft` →
  `contract.activate` (archives the former active in one transaction).
- **Accept:** `contract_test jsonschema_test commit_test decide_test
  stale_test` green (approve version 2 → dependent findings and stages Stale
  with reasons).
- **Delivered.** 2026-12-06. `make test` runs 16 golden tests. `stale_test`
  approves version 2 of DBman: 15 live Stage 1 findings, the Stage 2
  finding resting on one and the Stage 3 finding resting on that go Stale,
  a rejected and an independent finding do not, stages 1–3 go Stale with
  their own reasons while stage 4 (never started) stays, a public claim
  raises `finding.public_stale`, and a rerun supersedes rather than
  duplicates; `return_to_stage` sends its own wave. `commit_test` proves the
  upsert rules and an all-or-nothing commit; `jsonschema_test` covers the
  validator and found an M1 bug (an object schema without
  `additionalProperties` raised on an extra field); `decide_test` covers all
  eight built actions; `runs_test` shows the corrective prompt reaching the
  retry after an invalid answer and not after a crash. `finding.propose`
  takes `depends_on`. The contract workbench (draft, update, activate) was
  delivered in M2; side-by-side test runs and rollback are not built yet.

## Phase C — GUI

### M5 — Shell and stage workspace ✅ DONE
- `src/gui.bas`: Products window; Stages menu with text status glyphs;
  header "Step X of 12 — Name"; previous/next arrows and shortcuts;
  findings table with kind and status columns; actions Run / Approve /
  Reject / Postpone / Request evidence / Inspect contract, each one
  `mcp.call`; a pump timer polling `run.status`; status bar. Keyboard
  operation throughout; screen-reader support is a platform ask
  (findings.md).
- **Accept:** `gui.bas --self-test` against a spawned mock service,
  offscreen, golden `tests/gui.out`; `parity_test` maps every GUI action
  name in `gui.actions()` to a catalog op.
- **Delivered.** 2026-12-06. `src/gui.bas` (the window and its handlers) and
  `src/workbench.bas` (the pure part: `workbench.actions()`, glyphs, header,
  table rows, detail text). Product choice, the Stages menu with glyphs
  (`[ ] [~] [?] [+] [!] [#] [x]`) and the status in words, a progress strip,
  ◀/▶ with Alt+Left/Alt+Right and Alt+1..9, the findings table, a detail
  pane, Run (Ctrl+R) with a 1 s poll of `run.status`, Approve, Reject,
  Postpone and Request evidence (Ctrl+Shift+A/R/P/E) beside a Reason field
  instead of a dialog, Inspect contract (Ctrl+I), Refresh (F5) and a status
  bar. `gui_test` runs the self-test as a golden (18 tests in all);
  `parity_test` holds every action's operations to the catalog and lists the
  commands with no GUI action yet. A Product tab followed the same night:
  name, version label and brief, Create (Ctrl+N clears the form), Save brief
  as new version (Ctrl+S), Approve latest version (Ctrl+Shift+V, which shows
  the stale wave it starts), and Cancel run (Ctrl+Shift+X). Still without a
  GUI action: finding propose, the contract workbench and actors.
  `--capture PNG` saves a screenshot from the self-test.

## Phase D — Analysis loop

### M6 — Stages 2–7 contracts, research provider, source policy ✅ DONE
- Seed contracts for Value Mapping, Audience Discovery, Market Validation,
  Alternatives, Positioning, Channels; per-stage shapers in `findings.bas`;
  `research.bas` (interface `{ name, args(cv, inputs), take(output) }` with
  the claude-code web-tools implementation); `sources.bas` tiers copied from
  gProperties into `docs/source_policy.md`; evidence validation (URL
  allowed, title, retrieval date, bounded excerpt); typed side tables
  `audience`, `alternative`, `channel`.
- **Accept:** `research_test` (allowed, denied-tier and missing-URL
  fixtures), `sources_test` (substring attack refused, dot boundary
  accepted), each contract parses and validates its fixture;
  `make live-claude STAGE=4` runs one research turn.
- **Delivered.** 2026-12-06. Six contracts (generated once for valid JSON,
  then plain markdown), each stage given its upstream findings and the
  rejected ones; `findings.shape` for every stage; migration 2 (`audience`,
  `alternative`, `channel`, `citation_refused`) and 3 (`model_run.turns`);
  `research.bas`, `sources.bas`, `docs/source_policy.md`. `make test` runs
  21 golden tests: `sources_test` refuses every lookalike and authority
  trick (including `evil.test\@sec.gov`, which gProperties' parser would
  have read as sec.gov); `research_test` vets nine citations and fails a
  run whose only fact cites LinkedIn, after the corrective retry;
  `pipeline_test` runs Stages 1-7 on the mock (each fixture validating
  against its contract) and a version approval then turns all 50 findings
  Stale. Live, on DBman: Stages 1-7 completed for $3.89 in all (Stage 4,
  $0.71 and 32 turns, 15 cited facts and 9 contradicting citations kept;
  Stage 5, 12 alternatives; Stage 6 recommends delaying a broad launch until
  the two beta consultancies are interviewed; Stage 7, 11 channels). The
  first two live Stage 4 runs cited nothing because Claude Code refused the
  web tools without `--allowedTools` (findings.md); `research_cites` now
  refuses such an answer.

### M7 — Opportunities, decisions, deduplication ✅ DONE
- Stage 9 contract and `opportunity` table; identity resolution by
  normalised domain and name keys, plus optional Ollama embeddings in a
  `vector(768)` column with HNSW (nearest-neighbour in a subquery, then the
  join); `finding.decide merge`; a rejected key does not resurface unless a
  `depends_on` input changed, and then with the reason.
- **Accept:** `dedupe_test` green; the vector path skips when no embedding
  model is configured.
- **Delivered.** 2026-12-07. Stage 9 contract, `opportunity` table and shaper;
  `identity.bas`; migration 4 (`opportunity`, `rejection_basis`,
  `finding_suppressed`, `opportunity_embedding` with HNSW); merge. The
  resurfacing rule went wider than planned: it applies to every stage,
  because a rejected finding was getting a fresh Proposed sibling on every
  rerun. `dedupe_test` (22 golden tests in all) shows same-run duplicates
  linked, a merge remembered, a rejected opportunity held back across a
  rerun, then returning once an audience it rests on changes and saying
  which finding changed, and the nearest-neighbour query using the index.
  Live, Stage 9 on DBman found 13 cited opportunities for $0.76; three
  events listed on Sessionize were linked as duplicates of one another,
  which led to ignoring platform domains. Embeddings are stored and searched
  but not yet computed: nothing calls Ollama for them.

### M8 — MCP parity and hardening ✅ DONE
- Resource templates (`market-router://products/{id}/stages/{no}`), `output`
  schemas on read ops, token rotation, `organization_id` scoping on every
  list, request-size and timeout checks; a manual `claude mcp add` check
  recorded in README.
- **Accept:** `mcp_surface_test` lists tools against `ops.catalog()`.
- **Delivered.** 2026-12-07. 26 operations (`actor.rotate_token` added), 12
  reads with declared outputs, two resource templates, organization scoping
  on every id and list, a 1 MiB request limit and a 200 000-character text
  limit, `main.bas rotate-token`. `mcp_surface_test` (23 golden tests in
  all) checks every tool against the catalog, calls every read over MCP so a
  real answer that did not fit its output would fail, reads both templates,
  and shows a second organization seeing none of the first's products,
  findings, runs or events. Claude Code itself was run as an MCP client of
  the service and created and read through the tools (README).

## Phase E — Outputs

### M9 — Reports ✅ DONE
- `reports.bas`: `report_snapshot` rows (as-of, product and config versions,
  contract versions, freshness); gpdf PDF and Markdown of the executive
  summary and the audience, competition and channel sections;
  `report.create`, `report.get`.
- **Accept:** `report_test` byte-compares a PDF and a `.md` from a fixture
  snapshot with a pinned `created:`.
- **Delivered.** 2026-12-07. `reports.bas`, `report.create/get/list`,
  migration 6. One report, not one per section: executive summary,
  audiences and validation, value, competition, channels (with scores),
  opportunities, product understanding, open questions, rejected, freshness,
  sources. `report_test` (24 golden tests) renders the fixture snapshot
  twice to identical bytes and shows a later report leaving an earlier one's
  file unchanged. Making the first live report showed reruns piling up
  (Stage 1 had three runs' findings side by side), which led to withdrawing
  unreproduced findings on commit; `state/reports/dbman-2.md` is tonight's
  live DBman analysis, 203 conclusions and 49 sources.

### M10 — WorkSplicer handoff ✅ DONE
- `handoff.bas`: `handoff.export` writes a WorkSplicer asset/task package
  (`state/exports/<product>-<n>.json`, schema in `docs/handoff.md`: every
  design §12.2 field); `handoff` table; `outcome.accept` stores outcome
  summaries as evidence.
- **Accept:** `handoff_test` golden; a grep test proves no prompt or
  credential is in the package.
- **Delivered.** 2026-12-07. `handoff.bas`, `handoff.export` and
  `outcome.accept` (both class integration), migration 7 (`handoff`,
  `handoff_item`, `opportunity_outcome`), `docs/handoff.md`, and workbench
  actions for a report (Ctrl+Shift+M) and a handoff (Ctrl+Shift+H).
  WorkSplicer has no intake yet, so a task is shaped as WorkSplicer holds
  one: an Instructions asset (its existing type, `config.steps`) and a
  dossier document, beside every §12.2 field. `handoff_test` (25 golden
  tests) exports only approved opportunities, each once; holds back one
  linked as a duplicate of an opportunity already handed off; finds no
  token, prompt, contract text, setting or provider in either package; and
  turns a `declined` outcome into contradicting evidence.

## Phase F — Real use

### M11 — Transward end to end — DONE
- `make live-transward`: a brief from `~/development/transward/docs/
  transward-design.md`; Stages 1–7, 9 and 10 live; decisions in the GUI; one
  report; one handoff export. Contracts and shapers revised from what broke.
- **Accept:** design §16.4 criteria ticked here, with at least one
  non-obvious plausible route found and every material finding carrying
  retrievable evidence.
- **So far.** 2026-12-07. Brief drafted from the design document
  (`tests/fixtures/brief_transward.md`, to be checked); Stages 1-7 and 9 run
  live for $4.24 (Stage 6 failed once on `error_max_turns` and the judgment
  contracts now allow three turns; Stage 5's contract now refuses remarks
  posing as alternatives). Report `state/reports/transward-3.md`: 189
  provisional and 48 unresolved conclusions, 34 sources, 10 alternatives
  (OpCon MFT, GoAnywhere, MOVEit, Files.com, SFTPGo, Co:Z and the status quo
  of scripts among them), 8 channels and 9 opportunities. Recommendation:
  proceed narrowly, selling Revision 1 to teams replacing outbound vendor
  SFTP scripts. §16.4 so far: a real product accepted and clarified (65
  Stage 1 findings, 8 open questions); non-obvious routes found (the MCP
  Registry, the connection inspector as a free standalone tool, the OpCon
  user community); facts carry retrievable citations; every statement is
  labelled; rejections stay down and the stale wave works (tests). Still to
  do: a person's decisions in the workbench, a report after them, and a
  handoff export of approved opportunities.
- **Done.** 2026-12-08. The creator answered Stage 1's open questions
  (OpenSSH is the default engine and Transward's own the backup; FTPS, AS2,
  HTTPS and cloud endpoints are partly built; no customers yet; WorkSplicer,
  Inc. not yet incorporated), which became a revised brief. Stage 1 failed
  once on `error_max_turns` and now allows three turns. All stages were rerun
  ($4.15) and decided stage by stage with the creator, in conversation,
  through `ops.call` as the local administrator: 184 approved, 1 rejected (a
  duplicate), 2 postponed, 47 open questions left open. Report
  `state/reports/transward-4.md`; handoff `state/exports/transward-1.json`,
  8 tasks. Recommendation: proceed narrowly, with design-partner pilots of
  Revision 1 among mid-market teams running vendor SFTP from scripts, and no
  broad paid launch before customer evidence, a security review and a legal
  seller. Not done as written: the decisions were not made in the workbench
  window, which has still been driven only offscreen.

### M12 — Stages 8, 11 and 12 — DONE
- Chosen 2026-12-08 from Stage 8, Stages 11–12, the gCorp publication
  package, the Agent panel and the API adapters: Transward's run left pricing
  against Files.com and Diplomat as its sharpest open matter, and Stage 8 is
  the gap between Stage 7 and Stage 9.
- Stage 8 is a research contract (`stage-08-commercialization-plan.md`):
  two to four plans across deployment, licensing, entry, acquisition and
  support, each with pricing, unit-economics assumptions, adoption friction,
  cost, revenue potential and risks; the free tier judged on design §4.8's
  six questions; one recommendation (adopt a plan, pilot first, or delay).
  Findings `commercial_plan`, `unit_assumption`, `free_tier`,
  `commercial_recommendation`; the report gains a Commercialization section.
  No side table yet: skeleton first.
- **So far.** 2026-12-08. Live on Transward ($0.67, 110 s): three plans (the
  brief's bands as stated; design-partner pilots converting at a founding
  price; perpetual plus maintenance), nine unit-economics assumptions with
  Files.com, escrow, pen-test and conversion-rate sources, a limited free
  tier, six open questions; recommendation: pilot first. The creator
  decided it: 12 approved (the free tier with diagnostics opt-in and
  community-only support), the perpetual plan rejected, the pilot
  conversion rate marked uncertain. Stage 9 rerun on it ($0.80) re-found
  six opportunities already decided, all merged: a stage was never shown
  its own decisions. Now a run is given them (`decided`, and its own
  rejections among `rejected`), and Stage 9's contract uses it. Report
  `state/reports/transward-5.md` with the Commercialization section: 196
  approved, 3 provisional, 2 rejected, 55 unresolved, 39 sources. No new
  handoff: nothing new was approved. Stage 9 rerun again with its
  decisions given ($0.59): three new opportunities and no duplicates (the
  IBM Community AIX forum, a SunSecCon talk at SCaLE 24x with a 15 Dec 2026
  deadline, a Chocolatey listing), all approved. Report
  `state/reports/transward-6.md` (199 approved, 52 unresolved, 41 sources);
  handoff `state/exports/transward-2.json`, 3 tasks.
- Tests refuse to run outside a sandbox (`src/sandbox.bas`, status 78).
- Stage 11 (`stage-11-experiments-and-activation.md`, judgment): bounded
  experiments with design §4.11's ten fields and `tests`, the findings each
  would confirm or refute (table `experiment`, `experiment_test`; schema 8).
  A person approves one and records its result with `experiment.conclude`
  (review): supported or refuted becomes `experiment` evidence on every
  finding it tested, and `experiment.completed` is emitted.
  `experiment.list` reads them. Stage 12 (`stage-12-monitoring-and-learning.md`,
  judgment, on demand) is given `signals` (`findings.signals`: WorkSplicer
  outcomes, concluded experiments, stale stages, web sources older than 90
  days) and proposes `assumption_change` (linked `contradicts` or `supports`
  to the finding it challenges), `comparison` (prediction against actual,
  linked the same way) and `next_action`. The report gains Experiments and
  Monitoring sections. `experiments_test` covers the loop on the mock.
- **Done.** 2026-12-12. Live on Transward: Stage 11 ($0.48, 67 s) proposed
  eight experiments, every field filled and every `tests` link to a real
  finding; Stage 12 ($0.39, 7 s) with no signals proposed no change and one
  `wait` action, as its contract asks. M12 total live spend $2.94.
- Seen, not built: open questions repeat across stages (the endpoint
  definition and the pre-incorporation legal form were asked by Stages 8
  and 11), so a stage should be told the open questions already asked; and
  Stage 12 with `(none)` signals could skip the model (a $0.39 floor for a
  fixed answer). `experiment.conclude` has no workbench action yet.

### M13 — Tool fixes from M12's live runs — DONE
- Open questions are asked once: contracts 2-12 say an open question already
  among the findings is not asked again, and one another stage asked in the
  same words (case and punctuation aside) is held back with the reason; a
  run's summary counts what was held back. Live, Stage 11 rerun ($0.45)
  repeated none of Stage 8's questions.
- Stage 12 with no signals answers `wait` without a model (model `none`,
  cost 0, still validated against the contract). Live: 0 s, $0.
- The workbench concludes an experiment: Ctrl+Shift+C or the button, the
  result typed in Reason as `refuted: what was observed`; enabled on
  experiments only. The self-test drives it on its second product.
  A decision that keeps the status now says so.
- 2026-12-12. Contracts 2-12 activated in the live state at their new
  versions.

### M14 — The MVP's two missing items — DONE
- Checked design §16.2 against the build: two items were missing.
- Item 5, the Anthropic and OpenAI API adapters, "configured but unfunded":
  `anthropic` and `openai` providers over `llm` and `http`, refused before
  any request without a key, a model or a price (`price_<name>`), priced
  conservatively; a contract with tools refused on any provider but
  claude-code; `max_output_tokens` for every HTTP provider (Ollama had
  llm's 1024). Tests unset the keys.
- Item 2, visible organization and product goals and constraints (design
  §9): `strategy_version`, `strategy.get`, `strategy.set_defaults`
  (administer), `strategy.set_goals` (review); every contract takes
  `{{strategy}}`, every run records `strategy_ref`, the report and the
  workbench's Product tab show it. Schema 9; contracts re-activated live
  (Stage 1 as v4 by id: the stray v3 draft of 2026-12-08 is still there).
- 2026-12-12. 27 tests. No live run: Transward's stages are decided, and a
  rerun would only pile proposals beside the decisions. Transward has no
  strategy set; setting it is the creator's call.
- Stages 2-8 take `decided` too (Stage 9 did; 11 and 12 were built with
  it), so a rerun of a decided stage looks past its decisions instead of
  proposing them again. Stage 1 does not: its reruns re-read a revised brief.

### M15 — Next increment
- To choose. Candidates: the workbench used by a person on the desktop (the
  first time), and fixing what that shows; the strategic configuration
  editable in the workbench and starting a stale wave; the Agent panel on `agent.bas` over
  our own catalog; the gCorp publication package.

## What blocks on you, not on code

- ~~Creating `Solifugus/market-router` on GitHub (SSH remote, `master`).~~
  Done 2026-12-06: `git@github.com:Solifugus/market-router.git`.
- The Ollama box (192.168.1.161): back on its GPU since 2026-12-08 (a reboot
  after a driver update); a larger `OLLAMA_CONTEXT_LENGTH` is still open.
- Transward's 47 open questions, several answerable only by you (the first
  audience, the vendor-risk offer, server mode, the public domain).
