' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' audit: one row per attempt at a change, naming the actor, the surface it
' came through and the client; none for a read; never a secret.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load mcpserver from "../src/mcpserver.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/audit_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("cli")
analyst = { kind: "person", name: "ana", actor: "ana", role: "analyst", via: "gui", client: "workbench" }
reviewer = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "mcp", client: "claude-code" }
viewer = { kind: "person", name: "vic", actor: "vic", role: "viewer", via: "mcp", client: "inspector" }
brief = "A desktop environment for engineers working across several databases."

attempts = 0
function attempt(caller, name, input)
    r = ops.call(caller, name, input)
    print name + " by " + caller.actor + ": " + r.outcome
    return r
end function

made = attempt(analyst, "product.create", { name: "DBman", brief: brief })
attempts = attempts + 1
x = attempt(viewer, "product.create", { name: "Other", brief: brief })
attempts = attempts + 1
x = attempt(analyst, "product.revise", { product_id: 1, brief: brief + " It also reads ETL logs." })
attempts = attempts + 1
x = attempt(analyst, "product_version.approve", { product_version_id: 2 })
attempts = attempts + 1
x = attempt(reviewer, "product_version.approve", { product_version_id: 2 })
attempts = attempts + 1
f = attempt(analyst, "finding.propose", { product_id: 1, stage_no: 1, kind: "fact", title: "Runs on Linux and Windows", body: "The creator ships builds for Linux and Windows." })
attempts = attempts + 1
x = attempt(reviewer, "finding.decide", { finding_id: f.data.finding_id, action: "approve" })
attempts = attempts + 1
x = attempt(reviewer, "finding.decide", { finding_id: f.data.finding_id, action: "reject" })
attempts = attempts + 1
person = attempt(admin, "actor.create", { name: "pat", role: "reviewer" })
attempts = attempts + 1

' Through MCP the transport's caller is what the row names.
line = json_encode({ jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "run_cancel", arguments: { run_id: 99 } } })
reply = decode(mcpserver.handle_line(cfg, line, reviewer))
print "run_cancel over MCP: isError=" + string(reply.result.isError)
attempts = attempts + 1

' Reads leave nothing.
for each name in ["product.list", "event.recent", "actor.list"]
    x = ops.call(admin, name, {})
end for
x = ops.call(viewer, "finding.get", { finding_id: f.data.finding_id })

a = ops.call(admin, "audit.recent", {})
print "attempts: " + string(attempts) + ", audit rows: " + string(count(a.data.audit)) + ", last_id: " + string(a.data.last_id)
for each row in a.data.audit
    print string(row.id) + " " + row.op + " actor=" + row.actor + " via=" + row.via + " client=" + row.client + " subject=" + row.subject_kind + ":" + string(row.subject_id) + " " + row.outcome + " " + json_encode(row.details)
end for
later = ops.call(admin, "audit.recent", { since_id: 8, limit: 1 })
print "since 8, limit 1: " + json_encode(later.data.audit[0].op) + " last_id=" + string(later.data.last_id)
print "viewer reads audit: " + ops.call(viewer, "audit.recent", {}).outcome

' The token actor.create answered appears in no row.
db = store.connect(cfg)
leaks = 0
for each row in store.query(db, "select details_json from audit_event")
    if contains(row.details_json, person.data.token) then
        leaks = leaks + 1
    end if
end for
print "rows holding the token: " + string(leaks)
store.close(db)
