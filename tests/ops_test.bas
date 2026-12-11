' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' ops: the one door -- authorization, input checking, audit.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/ops_test.bas")
b = bootstrap.prepare(cfg)
print "prepared: token " + string(b.token_made) + ", contracts " + string(count(b.contracts))

admin = ops.system_caller("test")
viewer = { kind: "person", name: "v", actor: "v", role: "viewer", via: "test", client: "" }

function show(label, r)
    data = ""
    if r.ok then
        data = " " + json_encode(r.data)
    else
        data = " " + r.message + " " + json_encode(r.errors) + " needs=" + r.needed
    end if
    print label + ": " + r.outcome + data
    return nothing
end function

show("unknown op", ops.call(admin, "nothing.here", {}))
show("nobody", ops.call(nothing, "product.list", {}))
show("viewer creates", ops.call(viewer, "product.create", { name: "X", brief: "a brief long enough to pass the check" }))
show("bad input", ops.call(admin, "product.create", { name: 7, brief: "short", extra: 1 }))
show("wrong type", ops.call(admin, "product.get", { product_id: "1" }))
show("fraction", ops.call(admin, "product.get", { product_id: 1.5 }))
show("create", ops.call(admin, "product.create", { name: "DBman Pro!", brief: "A desktop environment for engineers working across several databases." }))
show("again", ops.call(admin, "product.create", { name: "dbman pro", brief: "A desktop environment for engineers working across several databases." }))
pl = ops.call(viewer, "product.list", {})
print "list: " + pl.outcome + " " + pl.data.products[0].slug + " v" + string(pl.data.products[0].version_no) + " touched=" + string(pl.data.products[0].stages_touched)
g = ops.call(viewer, "product.get", { product_id: 1 })
print "get: " + g.outcome + " versions=" + string(count(g.data.versions)) + " stages=" + string(count(g.data.stages)) + " first=" + g.data.stages[0].status
show("missing", ops.call(viewer, "product.get", { product_id: 9 }))
ss = ops.call(viewer, "stage.status", { product_id: 1, stage_no: 1 })
print "stage: " + ss.outcome + " " + ss.data.key + " " + ss.data.status + " contract v" + string(ss.data.contract_version_no) + " last_run=" + string(ss.data.last_run)
cg = ops.call(viewer, "contract.get", { stage_no: 1 })
print "contract: " + cg.outcome + " " + cg.data.active.key + " v" + string(cg.data.active.version_no) + " " + cg.data.active.status + " task=" + cg.data.active.task_class + " versions=" + string(count(cg.data.versions)) + " tools=" + cg.data.active.tools_json

' The token the installation wrote identifies the local administrator.
db = store.connect(cfg)
c = ops.caller_for_token(db, bootstrap.local_token(cfg), "mcp")
print "token caller: " + c.kind + " " + c.name + " " + c.role
print "bad token: " + string(is_nothing(ops.caller_for_token(db, "not-a-token", "mcp")))
print "bearer: " + ops.bearer_of({ headers: { authorization: "Bearer abc" } }) + "|" + ops.bearer_of({ headers: {} }) + "|"
rows = store.query(db, "select op, actor, via, outcome, subject_kind, subject_id from audit_event order by id")
print "audit: " + json_encode(rows)
store.close(db)
