' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' sandbox -- a test refuses to start anywhere but a fresh state directory
' with the mock provider, which is what tests/run.sh gives it. Run by hand
' as `gbasic tests/X_test.bas`, a test would otherwise read the live
' settings and write to the live state (docs/findings.md, 2026-12-08).
library sandbox

    ' The reasons `cfg` is not a test's sandbox; empty when it is.
    function problems(cfg)
        out = []
        if string(cfg.provider) != "mock" then
            out = append(out, "the provider is " + string(cfg.provider) + ", not mock")
        end if
        if exists(cfg.db_path) then
            out = append(out, "the state directory " + string(cfg.state_dir) + " already holds a database")
        end if
        if exists(cfg.token_path) then
            out = append(out, "the state directory " + string(cfg.state_dir) + " already holds a service token")
        end if
        return out
    end function

    ' Ends the program, status 78, unless `cfg` is a sandbox. Called first,
    ' before anything opens the state.
    function require(cfg, who)
        why = sandbox.problems(cfg)
        if count(why) = 0 then
            return true
        end if
        print to error who + ": refusing to run outside a test sandbox: " + join(why, "; ") + ". Run it through tests/run.sh, or give it MARKET_ROUTER_STATE=$(mktemp -d) MARKET_ROUTER_SETTINGS=/nonexistent MARKET_ROUTER_PROVIDER=mock."
        exit(78)
    end function

end library
