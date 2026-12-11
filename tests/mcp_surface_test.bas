' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the MCP surface against the catalog (design §10): every operation is a
' tool with the catalog's required inputs; every read declares its output
' and every real answer fits it; resource templates read a product and a
' stage; an organization sees only its own; a token can be rotated, by its
' holder or an administrator only; oversized requests and inputs are refused.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load mcpserver from "../src/mcpserver.bas"

function rpc(cfg, caller, method, params)
    line = json_encode({ jsonrpc: "2.0", id: 1, method: method, params: params })
    return decode(mcpserver.handle_line(cfg, line, caller))
end function

function call_tool(cfg, caller, name, args)
    reply = rpc(cfg, caller, "tools/call", { name: name, arguments: args })
    return reply.result
end function

function map_first(fields)
    out = []
    for each f in fields
        out = append(out, f[0])
    end for
    return out
end function

function map_ops(rows)
    out = []
    for each r in rows
        out = append(out, r.op + " " + r.outcome)
    end for
    return out
end function

cfg = config.build()
x = sandbox.require(cfg, "tests/mcp_surface_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("mcp")
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
q = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
db = store.connect(cfg)
G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
store.close(db)

print "-- tools against the catalog"
listed = rpc(cfg, admin, "tools/list", {}).result.tools
by_name = {}
for each t in listed
    by_name[t.name] = t
end for
problems = []
with_output = 0
for each op in ops.catalog()
    t = by_name[mcpserver.mcp_name(op.name)]
    if is_unknown(t) then
        problems = append(problems, op.name + " is not published")
    else
        want = []
        for each f in op.input
            if f[2] then
                want = append(want, f[0])
            end if
        end for
        got = default(t.inputSchema["required"], [])
        if sort(want) != sort(got) then
            problems = append(problems, op.name + " requires " + json_encode(got) + ", the catalog " + json_encode(want))
        end if
        declared = has(op, "output")
        published = not is_unknown(t["outputSchema"])
        if declared != published then
            problems = append(problems, op.name + " output declared " + string(declared) + " published " + string(published))
        end if
        if declared then
            with_output = with_output + 1
            if sort(keys(t.outputSchema.properties)) != sort(map_first(op.output)) then
                problems = append(problems, op.name + " publishes other output fields")
            end if
        end if
        if not declared and not ops.mutates(op) then
            problems = append(problems, op.name + " is a read with no output")
        end if
    end if
end for
print "published " + string(count(listed)) + " of " + string(count(ops.catalog())) + "; " + string(with_output) + " declare an output; problems: " + json_encode(problems)

print "-- every read answers what it declares"
reads = [["health_readiness", {}], ["product_list", {}], ["product_get", { product_id: 1 }], ["stage_status", { product_id: 1, stage_no: 1 }],
         ["stage_status", { product_id: 1, stage_no: 2 }], ["run_status", { run_id: q.data.run_id }], ["run_list", { product_id: 1 }],
         ["finding_list", { product_id: 1 }], ["finding_get", { finding_id: 1 }], ["contract_get", { stage_no: 1 }], ["contract_get", { stage_no: 11 }],
         ["event_recent", {}], ["audit_recent", {}], ["actor_list", {}]]
for each r in reads
    res = call_tool(cfg, admin, r[0], r[1])
    print r[0] + " " + json_encode(r[1]) + ": " + ("error " + res.content[0].text if res.isError else "ok, " + string(count(keys(res.structuredContent))) + " fields")
end for

print "-- resource templates"
tl = rpc(cfg, admin, "resources/templates/list", {}).result.resourceTemplates
for each t in tl
    print "template " + t.uriTemplate + " (" + t.name + ")"
end for
stage = rpc(cfg, admin, "resources/read", { uri: "market-router://products/1/stages/1" })
s1 = decode(stage.result.contents[0].text)
print "stage 1: " + s1.status + ", " + string(count(s1.findings)) + " findings, " + stage.result.contents[0].mimeType
product = rpc(cfg, admin, "resources/read", { uri: "market-router://products/1" })
print "product 1: " + decode(product.result.contents[0].text).slug
for each u in ["market-router://products/99", "market-router://products/x/stages/1", "market-router://products/1/stages/13"]
    bad = rpc(cfg, admin, "resources/read", { uri: u })
    print u + ": " + ("error " + string(bad.error.code) if has(bad, "error") else "answered")
end for

print "-- organizations"
db = store.connect(cfg)
store.exec(db, "insert into organization (id, name, created_at) values (2, 'partner', $1)", [store.now_epoch()])
store.close(db)
other_admin = { kind: "person", name: "pat", actor: "pat", role: "administrator", via: "mcp", client: "", organization_id: 2 }
print "products: " + string(count(ops.call(other_admin, "product.list", {}).data.products))
print "product 1: " + ops.call(other_admin, "product.get", { product_id: 1 }).message
print "finding 1: " + ops.call(other_admin, "finding.get", { finding_id: 1 }).message
print "run " + string(q.data.run_id) + ": " + ops.call(other_admin, "run.status", { run_id: q.data.run_id }).message
print "revise product 1: " + ops.call(other_admin, "product.revise", { product_id: 1, brief: "A brief long enough to pass the check." }).message
print "events: " + string(count(ops.call(other_admin, "event.recent", {}).data.events)) + "; home events: " + string(count(ops.call(admin, "event.recent", {}).data.events))
made = ops.call(other_admin, "product.create", { name: "Partner tool", brief: "A product the partner organization made." })
print "partner product: " + string(made.data.product_id) + "; the home list still has " + string(count(ops.call(admin, "product.list", {}).data.products))
print "home admin sees partner product: " + ops.call(admin, "product.get", { product_id: made.data.product_id }).outcome
pa = ops.call(other_admin, "audit.recent", {}).data.audit
print "partner audit: " + string(count(pa)) + " rows, " + json_encode(map_ops(pa))

print "-- tokens"
v = ops.call(admin, "actor.create", { name: "vic", role: "viewer" })
w = ops.call(admin, "actor.create", { name: "wes", role: "viewer" })
db = store.connect(cfg)
vic = ops.caller_for_token(db, v.data.token, "mcp")
store.close(db)
print "vic rotates wes: " + ops.call(vic, "actor.rotate_token", { actor_id: w.data.actor_id }).outcome
r = ops.call(vic, "actor.rotate_token", { actor_id: vic.actor_id })
db = store.connect(cfg)
print "vic rotates own: " + r.outcome + "; old token works " + string(not is_nothing(ops.caller_for_token(db, v.data.token, "mcp"))) + ", new works " + string(not is_nothing(ops.caller_for_token(db, r.data.token, "mcp")))
store.close(db)
print "admin rotates wes: " + ops.call(admin, "actor.rotate_token", { actor_id: w.data.actor_id }).outcome
print "partner rotates wes: " + ops.call(other_admin, "actor.rotate_token", { actor_id: w.data.actor_id }).message

print "-- limits"
big = repeat("x", 200001)
print "a 200001-character brief: " + ops.call(admin, "product.revise", { product_id: 1, brief: big }).message
h = {}
h["authorization"] = "Bearer " + bootstrap.local_token(cfg)
h["content-type"] = "application/json"
resp = mcpserver.answer_http(cfg, { method: "POST", path: "/mcp", headers: h, body: repeat("y", cfg.max_request_bytes + 1) })
print "a request over " + string(cfg.max_request_bytes) + " bytes: " + string(resp.status) + " " + decode(resp.body).error
