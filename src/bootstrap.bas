' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' bootstrap -- everything an installation needs before it serves: the state
' directory, the schema, the twelve stage rows, the local administrator token,
' the seed contracts and the MCP session secret. Idempotent, so `init`,
' `serve` and every test call it.
library bootstrap

    load store from "store.bas"
    load stages from "stages.bas"
    load contracts from "contracts.bas"
    load ops from "ops.bas"
    load mcpserver from "mcpserver.bas"

    ' Answers { migration, token_made, contracts, secret_made }.
    function prepare(cfg)
        d{dir} = cfg.state_dir
        make_dir(d, { parents: true })
        db = store.connect(cfg)
        m = store.migrate(db)
        stages.seed_rows(db)
        made = ops.ensure_token(db, cfg)
        seeded = contracts.seed_all(db, cfg.contracts_dir)
        store.close(db)
        secret = mcpserver.ensure_session_secret(cfg)
        return { migration: m, token_made: made, contracts: seeded, secret_made: secret }
    end function

    ' The service token, for a client on the same machine (the tests, the GUI).
    function local_token(cfg)
        f{file} = cfg.token_path
        return trim(read(f))
    end function

end library
