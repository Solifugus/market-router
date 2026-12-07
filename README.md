# Market Router

An AI-assisted market-intelligence workbench, written in gBASIC. It starts
from a product and works out who may value it, who buys and influences, how it
compares honestly with alternatives, which conventional and unconventional
routes reach likely buyers, and which concrete opportunities deserve action.
Every material statement is labelled fact, inference, prediction, decision or
unknown; evidence, contradictions and human decisions are kept; a product or
market change marks only the dependent conclusions stale.

Market Router is the research and approved-claim authority in a suite:
WorkSplicer coordinates the human relationship work it hands off, and gCorp
publishes what it approves for public use.

- Design: `docs/design.md` (authoritative)
- Build plan: `docs/plan.md` — Phases A–F, milestones M0–M12
- Decisions: `docs/decisions.md`; operations: `docs/ops.md`
- Friction log: `docs/findings.md`

## Running

    make init        # state/, schema, service token, seed contracts
    make serve       # MCP over HTTP on http://127.0.0.1:7420/mcp
    make test        # golden tests, offscreen, no network

The service token is written to `state/service.token` (mode 0600). Any MCP
client presents it as `Authorization: Bearer <token>`; `health.readiness`
needs only the view permission.

Any MCP client can use it. Claude Code, for one, with a config file naming
the server and the token (nothing is added to your Claude settings):

    {"mcpServers": {"market-router": {"type": "http",
      "url": "http://127.0.0.1:7420/mcp",
      "headers": {"Authorization": "Bearer <token>"}}}}

    claude -p --mcp-config mcp.json --strict-mcp-config \
      --allowedTools "mcp__market-router__product_list,mcp__market-router__health_readiness" \
      "List the products and say which provider runs the stages."

Checked on 2026-12-07: Claude Code created a product and read
`health_readiness` and `product_list` through the tools, in 5 turns. The
tools, their inputs and the read operations' outputs are in `docs/ops.md`;
resources are `market-router://health`, `market-router://products`,
`market-router://products/{product_id}` and
`market-router://products/{product_id}/stages/{stage_no}`.
`gbasic src/main.bas rotate-token` replaces the local token.

Settings live in `~/.config/market-router/settings.md` (YAML front matter;
see `config.defaults()` in `src/config.bas` for the names) or the environment
as `MARKET_ROUTER_<NAME>`; `MARKET_ROUTER_STATE` names the state directory.

## Status

Built through M8 (`docs/plan.md`): the service and its catalog of 26
operations, the run engine on Claude Code (the default) and Ollama, Stages
1-7 and 9 with web research under a source policy (`docs/source_policy.md`),
the stale wave, identity resolution and rejections that stay down without
cause, the desktop workbench (`make gui`), and the MCP surface with output
schemas, resource templates and organization scoping, dated reports
(Markdown and PDF, `state/reports/`) and the WorkSplicer handoff
(`docs/handoff.md`, `state/exports/`). M11, the end-to-end run on Transward,
needs its brief and a person's decisions.

## License

GPL-2.0-only (`LICENSE`) with an additional permission for combining with
the gBASIC interpreter and standard libraries (`EXCEPTION`).
