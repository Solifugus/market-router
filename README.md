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

Settings live in `~/.config/market-router/settings.md` (YAML front matter;
see `config.defaults()` in `src/config.bas` for the names) or the environment
as `MARKET_ROUTER_<NAME>`; `MARKET_ROUTER_STATE` names the state directory.

## Status

Phase A (M0 spikes, M1 walking skeleton) is built: a product is created from a
brief, Stage 1 runs on the mock provider through the run pump, and its
findings and evidence are read back through the catalog, in-process MCP and
MCP over loopback. See `docs/plan.md` for what comes next.

## License

GPL-2.0-only (`LICENSE`) with an additional permission for combining with
the gBASIC interpreter and standard libraries (`EXCEPTION`).
