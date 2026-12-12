' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' The walking skeleton: brief -> product -> stage run (mock) -> pump ->
' findings -> review surface, all through ops.call.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/skeleton_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
brief{file} = "tests/fixtures/brief_dbman.md"
created = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
print "product " + string(created.data.product_id) + " version " + string(created.data.product_version_id)

r5 = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1, provider: "wat" })
print "bad provider: " + r5.outcome + " " + r5.message
r1 = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1, idempotency_key: "first" })
print "run: " + r1.outcome + " run_id=" + string(r1.data.run_id) + " existing=" + string(r1.data.existing)
r2 = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
print "while queued: " + r2.outcome + " " + r2.message
r3 = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1, idempotency_key: "first" })
print "same key: " + r3.outcome + " run_id=" + string(r3.data.run_id) + " existing=" + string(r3.data.existing)
r4 = ops.call(admin, "stage.run", { product_id: 1, stage_no: 10 })
print "stage 10: " + r4.outcome + " " + r4.message
st = ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 })
print "status before pump: " + st.data.status

' The pump, by hand: one tick starts the mock job and completes it.
db = store.connect(cfg)
G = { children: {}, http: {}, buf: {} }
G = runs.tick(db, G, cfg)
store.close(db)

rs = ops.call(admin, "run.status", { run_id: 1 })
print "run after pump: " + rs.data.status + " finished=" + string(rs.data.finished) + " cost=" + string(rs.data.cost_usd) + " model_runs=" + string(count(rs.data.model_runs)) + " provider=" + rs.data.model_runs[0].provider
print "summary: " + mid(string(rs.data.summary), 0, 40) + "..."
st = ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 })
print "status after pump: " + st.data.status + " last_run=" + string(st.data.last_run_id) + " contract v" + string(st.data.contract_version_no)

fl = ops.call(admin, "finding.list", { product_id: 1, stage_no: 1 })
by_cat = {}
for each f in fl.data.findings
    by_cat[f.category] = number(default(by_cat[f.category], 0)) + 1
end for
print "findings: " + string(count(fl.data.findings)) + " " + json_encode(by_cat)
unknowns = ops.call(admin, "finding.list", { product_id: 1, kind: "unknown" })
print "unknowns: " + string(count(unknowns.data.findings)) + " first=" + unknowns.data.findings[0].title
one = ops.call(admin, "finding.get", { finding_id: fl.data.findings[0].id })
print "finding: " + one.data.key + " " + one.data.kind + " " + one.data.status + " evidence=" + string(count(one.data.evidence)) + " " + one.data.evidence[0].source_type + " " + one.data.evidence[0].url
bad = ops.call(admin, "finding.list", { product_id: 1, status: "Maybe" })
print "bad status: " + bad.outcome + " " + bad.message

' A second run replaces Proposed findings rather than piling up copies.
r6 = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
db = store.connect(cfg)
G = runs.tick(db, G, cfg)
n = store.one(db, "select count(*) as n from finding where product_id = 1").n
ev = store.one(db, "select count(*) as n from evidence where product_id = 1").n
jobs = store.query(db, "select id, state, attempt from job order by id")
store.close(db)
print "after rerun: findings=" + string(n) + " evidence=" + string(ev) + " jobs=" + json_encode(jobs)
h = ops.call(admin, "health.readiness", {})
print "health: schema " + string(h.data.schema_version) + " jobs " + json_encode(h.data.jobs) + " contracts " + string(h.data.active_contracts)
rl = ops.call(admin, "run.list", { product_id: 1 })
print "runs: " + string(count(rl.data.runs))
