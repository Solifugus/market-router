' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' committing a run's output: a run's own Proposed rows are replaced in place,
' a rejected one is held back while nothing it rests on has changed,
' a finding a person decided is never touched (a new Proposed row stands
' beside it, linked supersedes), a rerun does not pile up copies, and an
' output that breaks halfway leaves nothing behind.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load findings from "../src/findings.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/commit_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
rex = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }

function run_once(cfg, admin)
    q = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    store.close(db)
    return q.data.run_id
end function

function rows_for(cfg, key)
    db = store.connect(cfg)
    rows = store.query(db, "select id, status, stage_run_id, created_by, (select count(*) from evidence e where e.finding_id = f.id) as evidence from finding f where key = $1 order by id", [key])
    store.close(db)
    out = []
    for each r in rows
        out = append(out, "#" + string(r.id) + " " + r.status + " run " + string(r.stage_run_id) + " ev " + string(r.evidence))
    end for
    return join(out, ", ")
end function

function totals(cfg)
    db = store.connect(cfg)
    t = { findings: store.one(db, "select count(*) as n from finding").n, evidence: store.one(db, "select count(*) as n from evidence").n,
          supersedes: store.one(db, "select count(*) as n from finding_link where relation = 'supersedes'").n, decisions: store.one(db, "select count(*) as n from decision").n }
    store.close(db)
    return json_encode(t)
end function

brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
r1 = run_once(cfg, admin)
print "run " + string(r1) + ": " + totals(cfg)
one = ops.call(admin, "finding.list", { product_id: 1, stage_no: 1 }).data.findings
ids = {}
for each f in one
    ids[f.key] = f.id
end for
x = ops.call(rex, "finding.decide", { finding_id: ids["beta"], action: "approve" })
x = ops.call(rex, "finding.decide", { finding_id: ids["dbeaver"], action: "reject", reason: "not a real alternative for this audience" })
x = ops.call(rex, "finding.decide", { finding_id: ids["large-files"], action: "postpone" })
before = ops.call(admin, "finding.get", { finding_id: ids["beta"] }).data

r2 = run_once(cfg, admin)
print "run " + string(r2) + ": " + totals(cfg)
for each k in ["multi-engine", "beta", "dbeaver", "large-files"]
    print "  " + k + ": " + rows_for(cfg, k)
end for
after = ops.call(admin, "finding.get", { finding_id: ids["beta"] }).data
print "  approved row unchanged: " + string(after.title = before.title and after.body = before.body and after.updated_at = before.updated_at and after.stage_run_id = before.stage_run_id)
print "  links of beta's new row: " + json_encode(ops.call(admin, "finding.get", { finding_id: ids["beta"] }).data.links)

r3 = run_once(cfg, admin)
print "run " + string(r3) + ": " + totals(cfg)
for each k in ["multi-engine", "beta"]
    print "  " + k + ": " + rows_for(cfg, k)
end for

' An output that breaks on its third item: no rows, and the run not done.
db = store.connect(cfg)
run = runs.get(db, r3)
good = { key: "k1", category: "capability", kind: "fact", title: "One", body: "One.", confidence: 1, based_on: ["brief"] }
bad = { key: "k3", category: "capability", kind: "rumour", title: "Three", body: "Three.", confidence: 1, based_on: ["brief"] }
on error goto next
made = findings.commit_run_output(db, run, [good, good, bad], "Needs Review", "half")
e = error
on error stop
print "broken output: raised " + store.refusal_code(e) + ", k1 rows " + string(store.one(db, "select count(*) as n from finding where key = 'k1'").n) + ", run summary " + left(string(runs.get(db, r3).summary), 20)
store.close(db)
print "after: " + totals(cfg)

' A rerun whose answer leaves keys out: the undecided findings it did not
' reproduce are withdrawn as superseded; decided ones and a person's stay.
x = ops.call(admin, "finding.propose", { product_id: 1, stage_no: 1, kind: "fact", title: "A person's own note", body: "Kept whatever runs do." })
mock{dir} = join_path(cfg.state_dir, "mock")
make_dir(mock, { parents: true })
src{file} = "tests/fixtures/mock/product-understanding.json"
out = decode(read(src))
kept = []
for each c in out.capabilities
    if c.key != "visual-flows" and c.key != "etl-inspection" then
        kept = append(kept, c)
    end if
end for
out.capabilities = kept
dst{file} = join_path(join_path(cfg.state_dir, "mock"), "product-understanding.json")
write(dst, json_encode(out))
cfg.mock_dir = join_path(cfg.state_dir, "mock")
r4 = run_once(cfg, admin)
print "run " + string(r4) + " without visual-flows and etl-inspection:"
for each k in ["visual-flows", "etl-inspection", "multi-engine", "beta", "dbeaver", "manual-a-person-s-own-note"]
    print "  " + k + ": " + rows_for(cfg, k)
end for
db = store.connect(cfg)
print "  reasons: " + json_encode(store.query(db, "select key, status_reason from finding where status = 'Withdrawn' order by id"))
store.close(db)
