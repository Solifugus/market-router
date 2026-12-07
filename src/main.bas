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
load handlers_core from "handlers_core.bas"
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
    print "       gbasic src/main.bas run-stage --brief FILE [--name NAME] [--stage N] [--provider P]"
    print "       gbasic src/main.bas rotate-token     a new local administrator token in the token file"
    return 64
end function

' One live run from the command line (make live-claude, live-ollama): the
' product named by --name (or the brief's file name) is created or revised
' to the brief, and the stage is queued. Answers the run id.
function queue_live_run(cfg, argv)
    path = flag_value(argv, "--brief", "")
    f{file} = path
    if path = "" or not exists(f) then
        print to error "run-stage: --brief names the creator's brief, a file"
        exit(64)
    end if
    brief = read(f)
    name = flag_value(argv, "--name", replace(replace(file_name(path), ".md", ""), "brief_", ""))
    who = ops.system_caller("cli")
    made = ops.call(who, "product.create", { name: name, brief: brief })
    if made.ok then
        product_id = made.data.product_id
    else
        product_id = 0
        for each p in ops.call(who, "product.list", {}).data.products
            if p.slug = handlers_core.slugify(name) then
                product_id = p.id
            end if
        end for
        if product_id = 0 then
            print to error ("run-stage: " + made.message)
            exit(65)
        end if
        revised = ops.call(who, "product.revise", { product_id: product_id, brief: brief })
    end if
    ask = { product_id: product_id, stage_no: number(flag_value(argv, "--stage", "1")) }
    provider = flag_value(argv, "--provider", "")
    if provider != "" then
        ask.provider = provider
    end if
    q = ops.call(who, "stage.run", ask)
    if not q.ok then
        print to error ("run-stage: " + q.outcome + ": " + q.message)
        exit(65)
    end if
    print "product " + string(product_id) + " (" + name + "), stage " + string(ask.stage_no) + ": run " + string(q.data.run_id) + " queued"
    return q.data.run_id
end function

' What the run came to, for the person at the terminal. Answers the exit code.
function report_live_run(db, run_id)
    r = runs.get(db, run_id)
    print "run " + string(r.id) + ": " + r.status + ", provider " + r.provider + ", cost " + string(default(r.cost_usd, "unpriced")) + " of " + r.budget_usd + ", " + string(default(r.finished_at, 0) - default(r.started_at, 0)) + " s"
    for each m in r.model_runs
        print "  attempt " + string(m.attempt) + ": " + m.status + " " + m.model + " turns " + string(m.turns) + " tokens " + string(m.tokens_input) + "/" + string(m.tokens_output) + " cost " + string(m.cost_usd) + (" -- " + m.error if not is_nothing(m.error) else "")
    end for
    if r.status = "done" then
        kinds = {}
        for each f in store.query(db, "select kind from finding where stage_run_id = $1", [run_id])
            kinds[f.kind] = number(default(kinds[f.kind], 0)) + 1
        end for
        print "  findings: " + json_encode(kinds)
        print "  summary: " + string(r.summary)
        return 0
    end if
    return 1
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
    else if command = "rotate-token" then
        report_prepare(cfg, false)
        db = store.connect(cfg)
        me = ops.caller_for_token(db, bootstrap.local_token(cfg), "cli")
        store.close(db)
        r = ops.call(ops.system_caller("cli"), "actor.rotate_token", { actor_id: me.actor_id })
        f{file} = cfg.token_path
        write(f, r.data.token + chr(10))
        print "rotated the token of " + r.data.name + " in " + cfg.token_path + "; the old one no longer works"
        exit(0)
    else if command != "serve" and command != "run-stage" then
        exit(usage())
    end if

    ' serve, or run-stage: the same pump, with a listener or with one run.
    report_prepare(cfg, false)
    G.db = store.connect(cfg)
    G.watching = 0
    G.done = false
    if command = "serve" then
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
    else
        G.watching = queue_live_run(cfg, args)
    end if

    ' The run pump. Guarded: a raise in a watch body ends the process.
    pump = timer.every(0.5)
    watch(timer.ticks)
        while count(timer.ticks) > 0
            tk = take_first(timer.ticks)
            on error goto next
            G = runs.tick(G.db, G, G.cfg)
            if G.watching > 0 then
                G.done = runs.get(G.db, G.watching).finished
            end if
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

    if command = "run-stage" then
        wait until G.done for (G.cfg.run_timeout + 60) * 2 seconds
        exit(report_live_run(G.db, G.watching))
    end if
end program
