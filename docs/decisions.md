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
  changed; there is no server push in MVP.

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
  stored.
- **Budgets:** `--max-budget-usd` for Claude Code; Ollama is unpriced and
  bounded by a timeout. A cost is never estimated when no price is known.
- **The finding is the spine.** Audiences, alternatives, channels and
  opportunities are typed side tables keyed by `finding_id`, added in Phase D.
  Dependencies are `finding_link(depends_on)` rows written from each output
  item's `based_on`, and the stale wave follows them.

## Interfaces

- **The GUI is an MCP client** of the service (`mcp.connect` over HTTP), so
  every GUI action is an MCP operation by construction.
- **Reports** are `gpdf` PDFs and Markdown written from a dated
  `report_snapshot`.
- **Handoff to WorkSplicer** is a file export first (`docs/handoff.md`),
  since WorkSplicer accepts no machine-facing API apart from its asset
  contract and has not built MCP yet.
- **Identity resolution** is normalised domain and name keys, with Ollama
  embeddings in a G-SQL `vector` column for near-duplicates (Phase D).

## Deferred

gCorp publication package; partner workspaces; multi-user locking (the MVP
is one analyst; writes compare `updated_at`); product-portfolio analysis.
