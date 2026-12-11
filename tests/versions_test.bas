' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' product versions: revise makes a draft, approve promotes it and supersedes
' the one before, and each approval is an event a client can poll for.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load ops from "../src/ops.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/versions_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
brief = "A desktop environment for engineers working across several databases."

function version_line(admin)
    g = ops.call(admin, "product.get", { product_id: 1 })
    out = []
    for each v in g.data.versions
        out = append(out, "v" + string(v.version_no) + ":" + v.status + ("" if is_nothing(v.approved_by) else "/" + v.approved_by))
    end for
    return join(out, " ")
end function

function show(label, r)
    print label + ": " + r.outcome + (" " + json_encode(r.data) if r.ok else " " + r.message)
    return nothing
end function

show("create", ops.call(admin, "product.create", { name: "DBman", brief: brief }))
show("approve v1", ops.call(admin, "product_version.approve", { product_version_id: 1 }))
show("approve v1 again", ops.call(admin, "product_version.approve", { product_version_id: 1 }))
print "after v1: " + version_line(admin)
show("unchanged", ops.call(admin, "product.revise", { product_id: 1, brief: "  " + brief + " " }))
show("too short", ops.call(admin, "product.revise", { product_id: 1, brief: "short" }))
show("no product", ops.call(admin, "product.revise", { product_id: 9, brief: brief + " More." }))
show("revise", ops.call(admin, "product.revise", { product_id: 1, brief: brief + " It also reads ETL logs.", label: "etl" }))
show("revise again", ops.call(admin, "product.revise", { product_id: 1, brief: brief + " It also reads and draws ETL logs." }))
print "after two drafts: " + version_line(admin)
show("approve superseded v2", ops.call(admin, "product_version.approve", { product_version_id: 2 }))
show("approve v3", ops.call(admin, "product_version.approve", { product_version_id: 3 }))
show("no version", ops.call(admin, "product_version.approve", { product_version_id: 42 }))
print "after v3: " + version_line(admin)

' A run queued now is pinned to the latest version.
q = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
rs = ops.call(admin, "run.status", { run_id: q.data.run_id })
print "run pinned to version id " + string(rs.data.product_version_id)

ev = ops.call(admin, "event.recent", {})
for each e in ev.data.events
    print "event " + string(e.id) + " " + e.kind + " " + e.subject_kind + ":" + string(e.subject_id) + " " + json_encode(e.payload)
end for
print "last_id: " + string(ev.data.last_id)
after = ops.call(admin, "event.recent", { since_id: ev.data.last_id })
print "nothing newer: " + string(count(after.data.events)) + " last_id=" + string(after.data.last_id)
one = ops.call(admin, "event.recent", { limit: 1 })
print "limit 1: " + one.data.events[0].kind
