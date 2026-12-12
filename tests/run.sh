#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
# Run every golden test: a .bas beside a .out holding its exact stdout.
# Offscreen, loopback only, mock models; no test reads ~/.config or the
# network. A .bas with no .out is a failure, not a skip.
set -u
cd "$(dirname "$0")/.." || exit 2
export QT_QPA_PLATFORM=offscreen
export MARKET_ROUTER_SETTINGS=/nonexistent/settings.md
export MARKET_ROUTER_PROVIDER=mock
# No test reaches a paid API, whatever the shell holds.
unset ANTHROPIC_API_KEY OPENAI_API_KEY
pass=0
fail=0
for bas in tests/*_test.bas; do
    out="${bas%.bas}.out"
    if [ ! -f "$out" ]; then
        fail=$((fail + 1))
        echo "FAIL $bas (no $out)"
        continue
    fi
    state=$(mktemp -d)
    if got=$(MARKET_ROUTER_STATE="$state" timeout 120 gbasic "$bas" 2>tests/.stderr) && [ "$got" = "$(cat "$out")" ]; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
        echo "FAIL $bas"
        printf '%s\n' "$got" | diff "$out" - | head -30
        head -10 tests/.stderr
    fi
    rm -rf "$state"
done
rm -f tests/.stderr
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
