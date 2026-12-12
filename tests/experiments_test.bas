' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' experiments and monitoring (design §4.11, §4.12): Stage 11 proposes an
' experiment with what it tests; a person approves and concludes it, and
' the result becomes evidence on the findings it tested; Stage 12 is told
' what happened (signals) and proposes changes that link to the findings
' they challenge.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load findings from "../src/findings.bas"

function key_id(cfg, key)
    db = store.connect(cfg)
    r = store.one(db, "select id from finding where key = $1 and status != 'Withdrawn' order by id desc limit 1", [key])
    store.close(db)
    return r.id
end function

function run_stage(cfg, admin, no)
    q = ops.call(admin, "stage.run", { product_id: 1, stage_no: no })
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    r = runs.get(db, q.data.run_id)
    store.close(db)
    return "stage " + string(no) + ": " + r.status + (" " + string(r.error) if not is_nothing(r.error) else "") + " -- " + string(r.summary)
end function

function signals_now(cfg)
    db = store.connect(cfg)
    s = findings.signals(db, 1)
    store.close(db)
    return s
end function

cfg = config.build()
x = sandbox.require(cfg, "tests/experiments_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
rex = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }
ana = { kind: "person", name: "ana", actor: "ana", role: "analyst", via: "test", client: "" }
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
for each no in [1, 2, 3, 4, 5, 6, 7, 8, 9]
    s = run_stage(cfg, admin, no)
end for
print "signals before anything happens: " + signals_now(cfg)
print run_stage(cfg, admin, 12)
db = store.connect(cfg)
m = store.one(db, "select model, cost_usd from model_run order by id desc limit 1")
print "  asked no model: " + m.model + ", cost " + string(m.cost_usd)
store.close(db)

print "-- Stage 11"
print run_stage(cfg, admin, 11)
db = store.connect(cfg)
for each h in store.query(db, "select finding_key, reason from finding_suppressed order by id")
    print "  held back " + h.finding_key + ": " + h.reason
end for
store.close(db)
xs = ops.call(ana, "experiment.list", { product_id: 1 }).data.experiments
e = xs[0]
print "experiment #" + string(e.finding_id) + " " + e.status + " (" + e.finding_status + "): " + e.hypothesis
print "  tests " + json_encode(e.tests) + " = ue-trial-conversion " + string(key_id(cfg, "ue-trial-conversion")) + ", plan-desktop-seat " + string(key_id(cfg, "plan-desktop-seat"))
print "  success: " + e.success_measure + " | ceiling: " + e.cost_ceiling + " | sample: " + e.minimum_sample + " | responsible: " + e.responsible_role

print "-- concluding"
print "not yet approved: " + ops.call(rex, "experiment.conclude", { finding_id: e.finding_id, result: "refuted", summary: "x" }).message
x = ops.call(rex, "finding.decide", { finding_id: e.finding_id, action: "approve" })
print "an analyst concludes: " + ops.call(ana, "experiment.conclude", { finding_id: e.finding_id, result: "refuted", summary: "x" }).outcome
print "odd result: " + ops.call(rex, "experiment.conclude", { finding_id: e.finding_id, result: "maybe", summary: "x" }).message
print "no summary: " + ops.call(rex, "experiment.conclude", { finding_id: e.finding_id, result: "refuted", summary: " " }).message
print "not an experiment: " + ops.call(rex, "experiment.conclude", { finding_id: 1, result: "refuted", summary: "x" }).message
c = ops.call(rex, "experiment.conclude", { finding_id: e.finding_id, result: "refuted", summary: "No paid seat from 41 trials.", occurred_on: "2027-02-15" })
print "conclude: " + c.outcome + " " + json_encode(c.data)
print "again: " + ops.call(rex, "experiment.conclude", { finding_id: e.finding_id, result: "supported", summary: "x" }).message
db = store.connect(cfg)
for each ev in store.query(db, "select finding_id, relation, source_type, url, title, excerpt from evidence where source_type = 'experiment' order by finding_id")
    print "  evidence on #" + string(ev.finding_id) + ": " + ev.relation + " " + ev.url + " | " + ev.title + " | " + ev.excerpt
end for
ev = store.one(db, "select kind, payload_json from event where kind = 'experiment.completed'")
print "  event " + ev.kind + " " + ev.payload_json
store.close(db)
print "listed: " + ops.call(ana, "experiment.list", { product_id: 1 }).data.experiments[0].status
print "signals now: " + signals_now(cfg)

print "-- Stage 12"
print run_stage(cfg, admin, 12)
db = store.connect(cfg)
for each f in store.query(db, "select id, category, kind, title from finding where stage_no = 12 and status != 'Withdrawn' order by id")
    print "  #" + string(f.id) + " " + f.category + "/" + f.kind + ": " + f.title
end for
for each l in store.query(db, "select f.category, l.relation, g.key from finding_link l inner join finding f on f.id = l.from_id inner join finding g on g.id = l.to_id where f.stage_no = 12 and l.relation != 'depends_on' order by f.id")
    print "  link: " + l.category + " " + l.relation + " " + l.key
end for
m = store.one(db, "select request_json from model_run order by id desc limit 1")
print "  stage 12 was told the experiment: " + string(contains(decode(m.request_json).user, "concluded 2027-02-15: refuted"))
store.close(db)

print "-- providers a stage cannot use"
print "research on ollama: " + ops.call(admin, "stage.run", { product_id: 1, stage_no: 4, provider: "ollama" }).message
print "judgment on anthropic, unfunded: " + ops.call(admin, "stage.run", { product_id: 1, stage_no: 6, provider: "anthropic" }).outcome
db = store.connect(cfg)
G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
r = store.one(db, "select status, error from stage_run where stage_no = 6 order by id desc limit 1")
print "  then: " + r.status + ": " + r.error
store.close(db)

print "-- a rerun is told what its stage decided"
db = store.connect(cfg)
f2 = store.one(db, "select id from finding where stage_no = 2 and category != 'open_question' and status = 'Proposed' order by id limit 1")
store.close(db)
x = ops.call(rex, "finding.decide", { finding_id: f2.id, action: "approve" })
s = run_stage(cfg, admin, 2)
db = store.connect(cfg)
m = store.one(db, "select request_json from model_run order by id desc limit 1")
u = decode(m.request_json).user
print "stage 2 rerun lists #" + string(f2.id) + " as decided: " + string(contains(u, "#" + string(f2.id) + " [Approved Internally")) + "; no placeholder left " + string(not contains(u, "{{"))
store.close(db)
