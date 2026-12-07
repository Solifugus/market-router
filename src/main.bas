' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Market Router -- the service.
'
'   gbasic src/main.bas init          state directory, schema, token, contracts
'   gbasic src/main.bas serve         MCP over HTTP on loopback + the run pump
'   gbasic src/main.bas seed-contracts
'   gbasic src/main.bas ops-doc       docs/ops.md from the catalog
'   gbasic src/main.bas check         configuration and database, no listener
'   gbasic src/main.bas actor-add NAME ROLE [--kind person|machine]
'                                     a second token, printed once
'
' The server block and the watches live here because a library may hold only
' declarations. Every route goes through `guarded`: with one worker, a raise
' in a handler ends the service.
load config from "config.bas"
load store from "store.bas"
load ops from "ops.bas"
load mcpserver from "mcpserver.bas"
load runs from "runs.bas"
load stages from "stages.bas"
load contracts from "contracts.bas"
load bootstrap from "bootstrap.bas"
load http

server app( port: 7420 )

    get "/health"( req )
        return guarded(req, "health", get_health)
    end get

    post "/mcp"( req )
        return guarded(req, "mcp", get_mcp)
    end post

    get "/mcp"( req )
        return guarded(req, "mcp", get_mcp)
    end get

    delete "/mcp"( req )
        return guarded(req, "mcp", get_mcp)
    end delete

end server

function guarded(req, name, handler)
    on error goto next
    res = handler(req)
    if error then
        print to error ("market-router: unhandled error in " + name + ": " + error.message)
        h = {}
        h["content-type"] = "application/json"
        return { status: 500, headers: h, body: json_encode({ error: "internal", handler: name }) }
    end if
    return res
end function

function get_health(req)
    r = ops.call(ops.system_caller("http"), "health.readiness", {})
    h = {}
    h["content-type"] = "application/json"
    return { status: 200 if r.ok else 503, headers: h, body: json_encode(r) }
end function

function get_mcp(req)
    return mcpserver.answer_http(G.cfg, req)
end function

' ---- commands ------------------------------------------------------------------

' Prepare the installation and say what was done.
function report_prepare(cfg, say)
    b = bootstrap.prepare(cfg)
    if say then
        print "state:      " + cfg.state_dir
        print "schema:     " + string(b.migration.end_version) + " (" + string(b.migration.applied) + " migration(s) applied)"
        print "token:      " + cfg.token_path + (" (new)" if b.token_made else "")
        for each s in b.contracts
            print "contract:   " + s.key + (" (seeded)" if s.seeded else " (unchanged)")
        end for
        if cfg.problem != "" then
            print to error ("settings: " + cfg.problem)
        end if
    end if
    return nothing
end function

function usage()
    print "usage: gbasic src/main.bas init | serve [--port N] [--address A] | seed-contracts | ops-doc | check | actor-add NAME ROLE [--kind person|machine]"
    return 64
end function

function flag_value(argv, flag, fallback)
    for each a, i in argv
        if a = flag and i + 1 < count(argv) then
            return argv[i + 1]
        end if
    end for
    return fallback
end function

program main( args )
    if count(args) = 0 then
        exit(usage())
    end if
    command = args[0]
    cfg = config.build()
    G = { cfg: cfg, db: nothing, children: {}, http: {}, buf: {} }

    if command = "init" then
        report_prepare(cfg, true)
        exit(0)
    else if command = "seed-contracts" then
        db = store.connect(cfg)
        for each s in contracts.seed_all(db, cfg.contracts_dir)
            print s.key + (" seeded" if s.seeded else " unchanged")
        end for
        store.close(db)
        exit(0)
    else if command = "ops-doc" then
        print mcpserver.ops_markdown()
        exit(0)
    else if command = "check" then
        report_prepare(cfg, true)
        r = ops.call(ops.system_caller("cli"), "health.readiness", {})
        print json_encode(r.data)
        exit(0)
    else if command = "actor-add" then
        if count(args) < 3 then
            exit(usage())
        end if
        report_prepare(cfg, false)
        r = ops.call(ops.system_caller("cli"), "actor.create", { name: args[1], role: args[2], kind: flag_value(args, "--kind", "person") })
        if not r.ok then
            print to error ("actor-add: " + r.outcome + ": " + r.message)
            exit(65)
        end if
        print "actor:  " + r.data.name + " (" + r.data.kind + ", " + r.data.role + ")"
        print "token:  " + r.data.token
        print "The token is shown once; only its hash is kept."
        exit(0)
    else if command != "serve" then
        exit(usage())
    end if

    ' serve
    report_prepare(cfg, false)
    G.db = store.connect(cfg)
    address = flag_value(args, "--address", cfg.address)
    port = number(flag_value(args, "--port", string(cfg.port)))
    if not contains(["127.0.0.1", "::1"], address) then
        print to error ("refusing to listen on " + address + ": the MVP serves loopback only")
        exit(60)
    end if
    configured = web.configure(app, { address: address, port: port })
    h = web.serve(configured)
    print "Market Router listening on http://" + address + ":" + string(h.port)
    print "MCP: POST http://" + address + ":" + string(h.port) + "/mcp (bearer token in " + cfg.token_path + ")"

    ' The run pump. Guarded: a raise in a watch body ends the process.
    pump = timer.every(0.5)
    watch(timer.ticks)
        while count(timer.ticks) > 0
            tk = take_first(timer.ticks)
            on error goto next
            G = runs.tick(G.db, G, G.cfg)
            if error then
                print to error ("market-router: pump: " + error.message)
            end if
        end while
    end watch

    ' Declared before any transfer starts, so the loop holds its handles.
    watch(http.events)
        while count(http.events) > 0
            ev = take_first(http.events)
            on error goto next
            G = runs.on_http(G.db, G, G.cfg, ev)
            if error then
                print to error ("market-router: http: " + error.message)
            end if
        end while
    end watch
end program
