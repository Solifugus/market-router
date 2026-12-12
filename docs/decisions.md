# Implementation decisions

Rulings that the design leaves open or that the code cannot explain by
itself, in present tense. Design §18 points here. A ruling that changes is
rewritten, not narrated.

## Storage

- **G-SQL** is the database (`load gsql`), one database per installation at
  `<state>/market-router.gsql`. Every business row carries
  `organization_id`, so a partner workspace later is a filter, not a schema
  change (design §13.2).
- **History is rows.** Product, configuration and contract versions are
  `*_version` tables with a status column. G-SQL's temporal columns are a
  proposal, and version rows are what the GUI shows anyway.
- **Timestamps are epoch seconds** (`integer`, UTC, `to_epoch(now())`),
  rendered at display edges. Booleans are `integer` 0/1. Money is
  `money(USD)`. Structured values are JSON text in `*_json` columns.
- **`store.bas` is the only module that loads `gsql`.** It converts at the
  boundary: NULL comes back as `nothing`, a boolean parameter goes in as 0/1,
  and a `CHECK` or `DUPLICATE` refusal is caught by `error.details.code`
  where the handler can answer `invalid` or `conflict`.
- **Migrations** are `migrations.list()`, applied in order inside one
  transaction each and recorded in `schema_version`; a database newer than
  the code refuses to open.

## Service shape

- **One process, one event loop.** The service is a `server` block in
  `src/main.bas` serving `/health` and MCP over Streamable HTTP at `/mcp`,
  plus a pump timer that advances runs. `workers: 1`, so a raise in a
  handler ends the service: every route goes through `guarded`, and the
  pump body runs under `on error goto next`.
- **The ops catalog is the only service layer.** Every operation is an
  entry in `ops.catalog()` with its least permission, its input fields and
  its handler; `ops.call(caller, name, input)` is the one place a caller is
  checked, the input validated, the database opened and closed, and a
  mutation audited. MCP publishes the catalog; the GUI and the tests call
  it. A route that opens the database itself is a bug.
- **Permissions are a ladder:** `view` < `analyze` < `review` < `administer`,
  held by the roles viewer, analyst, reviewer, administrator (design §13.4).
- **Callers are made from what the database vouches for.** A bearer token's
  SHA-256 hex matches an `actor` row; nothing a client sends names a role.
  The `init` command writes one administrator token to
  `<state>/service.token` (mode 0600).
- **MCP names.** Internal names are `noun.verb`; MCP publishes them with
  `.` spelled `_`, since not every client accepts a dot.
- **Events are rows.** `event.recent(since_id)` is how a client learns what
  changed; there is no server push in MVP. Written today: `stage.needs_review`,
  `stage.blocked`, `product_version.approved`, `contract.activated`.
- **Least permissions.** Reads and `event.recent` need `view`; creating,
  revising, proposing, running, cancelling and drafting a contract need
  `analyze`; approving a product version and deciding a finding need `review`;
  activating a contract, reading the audit and managing actors need
  `administer`. A draft contract changes nothing until it is activated, which
  is why drafting sits below activation. `ops_boundary_test` pins the table.
- **The audit records attempts, not only successes.** Every call of a mutating
  operation by a known caller writes one `audit_event` row with its outcome
  (`ok`, `forbidden`, `invalid`, `conflict`, ...), so a refused attempt is on
  the record. Reads write none. An unauthenticated call has no actor to record
  and never reaches `ops.call` over HTTP (401 first). `actor`, `via` and
  `client` are separate columns; the MCP client's name is never folded into
  the actor's.
- **Tokens.** `actor.create` (or `main.bas actor-add`) answers a new actor's
  bearer token once; the database keeps its SHA-256 hex. An actor cannot
  disable itself, and the last enabled administrator cannot be disabled.
  `actor.rotate_token` replaces a token at once: anyone may rotate their own
  (the one command a viewer may run), another actor's needs administer.
  `main.bas rotate-token` rotates the local administrator's token file.
- **Organizations scope everything** (design §13.2). A caller carries its
  actor's `organization_id`; an id in any input belonging to another
  organization answers `not_found`, exactly as a missing one does, and every
  list (products, actors, audit, events) is filtered to the caller's. Events
  record the organization of the product they concern (migration 5).
  Contracts are the installation's, shared by all.
- **What MCP publishes.** Every read declares its output (`output` in the
  catalog); the stdlib checks each answer against it. A top-level field with
  no value is left out of the answer rather than sent as null, so a field
  that may be empty is declared not required. No answer has a top-level
  `error` field (the stdlib reads one as a failed call).
- **Limits.** A request body over `max_request_bytes` (1 MiB) is refused with
  413 before anything reads it; a text input over 200 000 characters is
  invalid. No request handler waits on anything but the database, so no
  per-request timeout is needed (§6.5).

## Versions and decisions

- **A product revision is always a new draft version.** `product.revise`
  inserts version n+1 as `draft` and supersedes any older draft; the approved
  version stays approved until `product_version.approve` promotes a draft and
  supersedes it. Only a draft is approved. A run is pinned to the latest
  version when it is queued.
- **Contract drafts are whole texts.** `contract.draft` clones the active
  version's text with its front-matter `version:` set to the new number (an
  open draft is answered instead of a second one); `contract.update_draft`
  replaces the text, which must parse and keep its stage, key and version.
- **`finding.decide` maps actions to statuses:** approve → Approved Internally,
  approve_public → Approved for Public Use, reject → Rejected, postpone →
  Postponed, withdraw → Withdrawn (final), request_evidence → Proposed (back
  to research, so the next run may replace a run's finding), mark_uncertain →
  Needs Review, return_to_stage → Stale with the wave below. All but approve,
  approve_public and postpone need a reason. Each decision is a `decision`
  row with the prior and new status. `merge` answers `unready` until identity
  resolution (M7).

## Identity and rejection

- **One opportunity per organization.** An opportunity carries a name key
  (lowercased, punctuation and legal forms such as Inc, LLC and GmbH
  dropped) and a domain key (its own website's host without `www.`; a shared
  platform such as Sessionize, Eventbrite, Meetup or GitHub gives none).
  A new one matching a known one by domain, else by name, is folded into the
  run's own Proposed row, or linked `duplicates` beside a decided one for a
  person to merge. Two in the same run are linked, never folded.
- **A rejection remembers what it rested on.** Rejecting a finding stores
  content hashes of the findings it depended on and, when it rests on the
  creator's word, of the brief (`rejection_basis`). A rerun proposing it
  again (by key, or an opportunity by identity) is held back and recorded in
  `finding_suppressed` unless one of those changed, or it now rests on a
  finding newer than the rejection; then it returns as a new Proposed
  finding whose body begins with what changed, linked `supersedes` to the
  rejected one, with a `finding.resurfaced` event. A rerun alone is no
  change. This holds for every stage, not only opportunities.
- **Merge** (`finding.decide` with `into`) withdraws a finding into another
  of the same product and category: its evidence and links move to the
  target, what rested on it rests on the target, and a later proposal under
  its key is held back as merged.
- **Near duplicates by embedding** are optional: `opportunity_embedding`
  holds `vector(768)` under an HNSW index and `findings.near_opportunities`
  finds neighbours over that table alone, then joins. Nothing computes
  embeddings while `embed_model` is empty, the default; fetching them from
  Ollama is not built yet.

## The stale wave

- **What starts it.** Approving a product version starts it from every live
  finding made on an earlier version that rests on the brief: all of Stage 1,
  and any later finding with a creator evidence row;
  a revision alone does not, since a draft is not yet the product's truth.
  `return_to_stage` starts it from the returned finding.
- **How it travels.** A live finding (Proposed, Evidence Collected, Needs
  Review, either Approved, Postponed) that `depends_on` a stale one goes
  Stale, however far back; a Rejected or Withdrawn finding stays as it is and
  stops the wave. Every stage holding a stale finding, and every stage
  downstream of one over `stage_dependency`, goes Stale unless it was never
  started. Findings reach other stages only through `depends_on` links
  (`based_on` from a run, `depends_on` on `finding.propose`).
- **What it says.** Each stale finding and stage carries its reason: the
  cause itself, "rests on a stale finding: …", "a finding here rests on a
  stale finding: …" or "an upstream stage is stale: …", and the stage keeps
  the source kind and id. Events: `stage.stale` per stage, and
  `finding.public_stale` for a finding that was Approved for Public Use.
- **How it ends.** A rerun inserts fresh Proposed rows beside stale ones,
  linked `supersedes`. A stage keeps its stale reason while In Progress and if
  the rerun fails; a cancelled rerun returns it to Stale; a run that settles
  it (Needs Review, Blocked) clears it.
- **Corrective retry.** When an attempt's answer is not JSON or does not fit
  the contract, the next attempt's prompt ends with the refusal and an
  instruction to correct exactly those problems. It is the job's second and
  last attempt (`max_attempts` 2).
- **A person's finding is never overwritten by a run.** A run replaces only a
  Proposed finding a run made (`created_by` `run:N`); beside anything else
  with the same key it inserts its own, linked `supersedes`.
- **A run's output is the stage's current proposal.** When a run commits, an
  earlier run's finding in that stage which it did not reproduce, and which
  no person proposed or decided on (Proposed, or Stale with no decision), is
  withdrawn as "superseded by run N". A model chooses its keys afresh each
  run, so without this every rerun piled up beside the last.

## Runs

- **No model call inside a request handler.** `stage.run` inserts a
  `stage_run` and a `job` and returns; the pump starts, polls and completes
  jobs from the event loop.
- **A stage run is one structured-output turn** against the stage's active
  contract, validated against the contract's output schema, with one
  corrective retry. It is not built on `stdlib/agent.bas`: the research
  turns run their tools inside `claude -p`, and the claude-code provider is
  a process rather than an `llm` handle. `agent.bas` is the candidate for
  the Agent panel conversation (M12), where our own catalog is the toolset.
- **Providers:** `claude-code` (headless `claude -p`, the subscription,
  `ANTHROPIC_API_KEY` unset in the child's environment), `ollama` (local,
  through `llm.local` and the request/answer pair), `mock` (fixtures, for
  tests), and the stdlib `anthropic`/`openai` adapters configured but
  unfunded. A task class (`judgment`, `bulk`, `research`) maps to a provider
  and model in settings: the model ladder of design §6.2.
- **Research** runs through Claude Code's `WebSearch`/`WebFetch` tools
  behind a `research` interface, so a search API or a self-hosted SearXNG
  can slot in later. Every cited URL passes `sources.classify` before it is
  stored. The contract's tools are passed as both `--tools` (available) and
  `--allowedTools` (approved): a headless run cannot ask, and without the
  approval it refuses some calls.
- **The source policy** (`docs/source_policy.md`) is gProperties' four tiers
  with one change of default: the open web is tier 3, permitted unless
  `web_sources: off`, because market research cites vendor pages, forums and
  job postings that no allowlist could name in advance. Tier 4 refusals are
  checked first; the host is parsed, never searched for. A citation also
  needs a title; its excerpt is held to `excerpt_chars` (500). Every web
  evidence row starts internal (`public_use_ok` 0) with a content hash.
- **What a stage is given.** The live findings of every stage upstream of it
  over `stage_dependency` (Proposed through Approved for Public Use; not
  Postponed, Stale or Withdrawn), one line each with its `finding:<id>` and
  key, and the rejected ones with their reasons so they are not resurfaced
  without cause. An answer citing a `finding:<id>` it was not given is
  refused like any contract violation.
- **What a research answer must carry.** A `fact` cites at least one page
  (`evidence_required`); a research stage cites something somewhere
  (`research_cites`); a fact whose every citation the policy refused fails.
  Refused citations are rows in `citation_refused`. Each failure gets the
  corrective retry.
- **A run's budget** is the settings' budget for its task class, never above
  its contract's `max_cost_usd`; Stages 2-7 carry $1.50.
- **Budgets:** `--max-budget-usd` for Claude Code; Ollama is unpriced and
  bounded by a timeout. A cost is never estimated when no price is known.
  A run's budget is shared by its attempts: each claude-code attempt is given
  what the earlier ones left, and none starts once it is spent.
- **The prompt.** Every provider gets the contract's filled instruction as the
  user turn and one fixed system turn. Claude Code gets the output schema as
  `--json-schema` and the instruction on stdin (never argv, which caps an
  argument at 128 KiB); Ollama gets it in the system turn and as a
  `json_schema` `response_format`, at temperature 0.
- **Attempts.** A job has `max_attempts` (2). A crash, a transport failure, an
  answer that is not JSON or does not fit the contract, a 5xx or 429, and a
  job whose process restarted mid-attempt are retried after
  `retry_backoff × 2^(attempt−1)` seconds; a provider's own refusal (budget,
  max turns, 4xx) and the run timeout are not. Every attempt is a `model_run`
  row with its answer, four token counts, cost and actual model.
- **Claude Code is the default provider for every task class.** The analysis
  is judgment-heavy and the operator's subscription carries a stronger model
  than the local hardware does, so `provider` defaults to `claude-code` and
  the bulk rung is not moved to Ollama by default. Ollama stays configured
  for an operator who sets `provider_bulk`, and for embeddings (M7).
  `tests/run.sh` sets `MARKET_ROUTER_PROVIDER=mock`.
- **Settings for the ladder** are `provider_<class>` and `model_<class>` for
  `judgment`, `bulk` and `research`; empty falls back to `provider` and that
  provider's own model setting. `claude_command` names the CLI (tests point it
  at `tests/fixtures/fake_claude.bas`).
- **The paid APIs are configured, unfunded** (design §16.2). `anthropic` and
  `openai` run through `llm.anthropic`/`llm.openai` over `http`, as Ollama
  does: one request, the schema in the system turn (and as `response_format`
  where the wire has one), validated and retried like any answer. A run is
  refused before any request unless the key (`ANTHROPIC_API_KEY`,
  `OPENAI_API_KEY`, read from the service's environment and handed in, never
  stored), the model (`anthropic_model`, default `claude-sonnet-5-5`;
  `openai_model`) and the price (`price_<name>`, `INPUT/OUTPUT` dollars per
  million tokens) are all set: without a price the cost, and so the budget,
  is unknowable. Cache reads are priced as input and cache writes at 1.25
  times it, never below what was spent. `max_output_tokens` (8192) caps every
  HTTP provider's answer, Ollama's too (it had the llm default of 1024,
  short for a stage answer; whether it ever cut one is not checked). A contract with tools (the research stages) runs only on
  claude-code (or the mock): `stage.run` refuses any other provider for it.
  `tests/run.sh` unsets both keys.
- **The strategic configuration** (design §9) is `strategy_version` rows:
  the organization's defaults at `product_id` 0, a product's goals at its
  id, each change a new version (the same values again make none). Both
  levels take the same thirteen fields (§9.1 and §9.2 together); a product's
  value overrides the organization's, and `strategy.get` and the report say
  what it overrides. Every stage is given it as `strategy` and its run
  records the versions (`stage_run.strategy_ref`, "organization v1 ·
  product v3"). Defaults need administer, a product's goals review. A
  change does not yet start a stale wave; the next run of each stage sees
  it. §9.3 (campaign and experiment settings) is the experiment's own
  fields (Stage 11).
- **The finding is the spine.** Audiences, alternatives, channels and
  opportunities are typed side tables keyed by `finding_id` (migration 2
  added `audience`, `alternative` and `channel`); a finding's body carries the
  same facts in words, so a report or the GUI needs no side table to read it.
  Dependencies are `finding_link(depends_on)` rows written from each output
  item's `based_on`, and the stale wave follows them.

## Reports

- **A report is a snapshot.** `report.create` takes the model as it stands
  into a `report_snapshot` row (product and version, settings, the contract
  version behind each stage's latest findings, each stage's freshness, every
  live conclusion with its label, status and standing, and numbered
  sources) and renders it to `<state>/reports/<slug>-<id>.md` and `.pdf`. A
  later report never touches an earlier one's files.
- **Standing** is approved (Approved Internally or for Public Use),
  provisional, unresolved (an `unknown`), rejected (listed with its reason)
  or stale; the report counts each and only approved ones are a person's
  decision. Contradicting sources are cited as `[n against]`.
- **The PDF is byte-stable**: its creation time is the snapshot's as-of. Its
  core-14 fonts write WinAnsi only, and gpdf refuses anything else rather
  than guess, so the PDF spells a few symbols out (`->`, `>=`) and writes
  any other character as `[U+XXXX]`; the Markdown keeps the exact text.

## Interfaces

- **The GUI is an MCP client** of the service (`mcp.connect` over HTTP), so
  every GUI action is an MCP operation by construction.
- **The workbench asks nothing in a dialog.** A reason is typed in the Reason
  field beside the decision buttons, and a contract or finding is shown in
  the detail pane, so every action is one keystroke from the table and a
  program can drive the window without answering modal boxes. A decision
  that needs a reason and has none says so in the status bar and moves the
  focus to the field.
- **Status is text first.** Every stage status has a glyph (`[ ]` Not
  Started, `[~]` In Progress, `[?]` Needs Review, `[+]` Approved, `[!]`
  Stale, `[#]` Blocked, `[x]` Failed) shown with the word; nothing depends on
  colour (design §7.4).
- **Reports** are `gpdf` PDFs and Markdown written from a dated
  `report_snapshot`.
- **Handoff to WorkSplicer** is a file export first (`docs/handoff.md`),
  since WorkSplicer accepts no machine-facing API apart from its asset
  contract and has not built MCP yet. Only approved opportunities leave,
  each once; a duplicate of one already handed off is held back to be
  merged. Exporting needs review; contacts are roles. WorkSplicer's
  outcomes come back through `outcome.accept`: every one is kept, and
  meeting_scheduled, accepted, partnership_formed and sale_or_referral
  support the opportunity as evidence while no_response and declined
  contradict it.
- **Identity resolution** is normalised domain and name keys, with Ollama
  embeddings in a G-SQL `vector` column for near-duplicates (Phase D).

## Deferred

gCorp publication package; partner workspaces; multi-user locking (the MVP
is one analyst; writes compare `updated_at`); product-portfolio analysis.
