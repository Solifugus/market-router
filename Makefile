# SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
# Market Router. Development runs from the repository root; the service keeps
# its state under state/ unless MARKET_ROUTER_STATE says otherwise.

.PHONY: check test init serve gui ops-doc spikes live-claude live-ollama live-transward

# Every program parses and loads cleanly.
check:
	@for f in src/*.bas tests/*.bas spikes/*.bas; do [ -f "$$f" ] && { gbasic --check "$$f" || exit 1; }; done; true

# Golden tests: offscreen, loopback only, mock models. Never the network.
test: check
	tests/run.sh

# The state directory, the schema, the service token and the seed contracts.
init:
	gbasic src/main.bas init

# The service: MCP over Streamable HTTP on loopback, plus the run pump.
serve:
	gbasic --line-buffered src/main.bas serve

# The desktop workbench, an MCP client of `make serve`.
gui:
	gbasic src/gui.bas

# docs/ops.md from the catalog, so the two cannot disagree.
ops-doc:
	gbasic src/main.bas ops-doc > docs/ops.md

# The M0 spikes. Some reach the Claude subscription or the Ollama box, so
# they are never part of `make test`.
spikes:
	@for f in spikes/*.bas; do case "$$f" in spikes/mcp_mini_server.bas) continue;; esac; echo "== $$f"; QT_QPA_PLATFORM=offscreen timeout 300 gbasic "$$f" | tail -1; done

# One real Stage 1 run on the fixture brief, per provider, into state/. The
# Ollama host is MARKET_ROUTER_OLLAMA_URL (default localhost), its model
# MARKET_ROUTER_OLLAMA_MODEL (default llama3.1:8b).
live-claude:
	gbasic src/main.bas run-stage --provider claude-code --brief tests/fixtures/brief_dbman.md --stage $(or $(STAGE),1)

live-ollama:
	gbasic src/main.bas run-stage --provider ollama --brief tests/fixtures/brief_dbman.md --stage $(or $(STAGE),1)

# The end-to-end run on Transward (M11): Stages 1-7 and 9 in order, live,
# into state/. STAGES picks others, e.g. make live-transward STAGES="4 5".
live-transward:
	@for s in $(or $(STAGES),1 2 3 4 5 6 7 8 9); do gbasic src/main.bas run-stage --provider claude-code --brief tests/fixtures/brief_transward.md --name Transward --stage $$s || exit 1; done
