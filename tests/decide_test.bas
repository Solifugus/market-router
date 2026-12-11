' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' a person's hand: proposing a finding, deciding findings with decision rows,
' a rerun that leaves a person's proposal alone, and cancelling runs.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/decide_test.bas")
b = bootstrap.prepare(cfg)
analyst = { kind: "person", name: "ana", actor: "ana", role: "analyst", via: "test", client: "" }
reviewer = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }

function show(label, r)
    print label + ": " + r.outcome + (" " + json_encode(r.data) if r.ok else " " + r.message + " " + json_encode(r.errors))
    return nothing
end function

function pump(cfg)
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    store.close(db)
    return nothing
end function

brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(analyst, "product.create", { name: "DBman", brief: read(brief) })

' ---- proposing ----
show("bad", ops.call(analyst, "finding.propose", { product_id: 1, stage_no: 14, kind: "rumour", title: " ", body: "", confidence: 2 }))
show("no product", ops.call(analyst, "finding.propose", { product_id: 5, stage_no: 1, kind: "fact", title: "t", body: "b" }))
p = ops.call(analyst, "finding.propose", { product_id: 1, stage_no: 1, kind: "fact", title: "Ships for Linux & Windows", body: "The creator ships builds for Linux and Windows.", confidence: 0.9 })
show("propose", p)
show("same title", ops.call(analyst, "finding.propose", { product_id: 1, stage_no: 1, kind: "fact", title: "Ships for Linux & Windows", body: "Again." }))
show("own key", ops.call(analyst, "finding.propose", { product_id: 1, stage_no: 1, kind: "unknown", title: "Is there a Mac build?", body: "Not stated.", key: "no-macos", category: "open_question" }))
g = ops.call(reviewer, "finding.get", { finding_id: p.data.finding_id })
print "proposed: " + g.data.kind + " " + g.data.category + " " + g.data.status + " by " + g.data.created_by + " run=" + string(g.data.stage_run_id) + " evidence=" + string(count(g.data.evidence))

' A run whose output carries the key a person chose leaves the person's
' finding alone and adds its own beside it, linked.
r = ops.call(analyst, "stage.run", { product_id: 1, stage_no: 1 })
pump(cfg)
db = store.connect(cfg)
same_key = store.query(db, "select id, created_by, status from finding where key = 'no-macos' order by id")
links = store.query(db, "select from_id, to_id, relation from finding_link where relation = 'supersedes'")
store.close(db)
print "key no-macos: " + json_encode(same_key) + " links " + json_encode(links)

' ---- deciding ----
fid = p.data.finding_id
show("analyst decides", ops.call(analyst, "finding.decide", { finding_id: fid, action: "approve" }))
show("unknown action", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "bless" }))
show("merge without into", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "merge", reason: "same" }))
show("missing", ops.call(reviewer, "finding.decide", { finding_id: 999, action: "approve" }))
show("approve", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "approve" }))
show("approve again", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "approve" }))
show("public", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "approve_public", reason: "the release page says so" }))
show("reject, no reason", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "reject", reason: "  " }))
show("reject", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "reject", reason: "Windows build is a preview" }))
show("postpone", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "postpone" }))
show("withdraw", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "withdraw", reason: "duplicate of the run's platform finding" }))
show("after withdraw", ops.call(reviewer, "finding.decide", { finding_id: fid, action: "approve" }))
g = ops.call(reviewer, "finding.get", { finding_id: fid })
print "status: " + g.data.status + " reason: " + g.data.status_reason
for each d in g.data.decisions
    print "decision " + string(d.id) + " " + d.action + " " + d.prior_status + " -> " + d.new_status + " by " + d.decided_by + " '" + d.reason + "'"
end for
print "withdrawn key is free again: " + ops.call(analyst, "finding.propose", { product_id: 1, stage_no: 1, kind: "fact", title: "Ships for Linux & Windows", body: "Restated." }).outcome
print "filter Withdrawn: " + string(count(ops.call(reviewer, "finding.list", { product_id: 1, status: "Withdrawn" }).data.findings))

' The actions that send a finding back.
db = store.connect(cfg)
beta = store.one(db, "select id from finding where key = 'beta'").id
store.close(db)
show("evidence, no reason", ops.call(reviewer, "finding.decide", { finding_id: beta, action: "request_evidence" }))
show("approve beta", ops.call(reviewer, "finding.decide", { finding_id: beta, action: "approve" }))
show("request evidence", ops.call(reviewer, "finding.decide", { finding_id: beta, action: "request_evidence", reason: "which two consultancies?" }))
show("mark uncertain", ops.call(reviewer, "finding.decide", { finding_id: beta, action: "mark_uncertain", reason: "the beta may have ended" }))
show("return to stage", ops.call(reviewer, "finding.decide", { finding_id: beta, action: "return_to_stage", reason: "re-ask the creator" }))
show("return again", ops.call(reviewer, "finding.decide", { finding_id: beta, action: "return_to_stage", reason: "again" }))
g = ops.call(reviewer, "finding.get", { finding_id: beta })
print "beta: " + g.data.status + " reason=" + g.data.status_reason + " stale=" + g.data.stale_reason + " decisions=" + string(count(g.data.decisions))
print "stage 1 now: " + ops.call(analyst, "stage.status", { product_id: 1, stage_no: 1 }).data.status

' ---- cancelling ----
show("cancel done run", ops.call(analyst, "run.cancel", { run_id: r.data.run_id }))
show("cancel missing", ops.call(analyst, "run.cancel", { run_id: 50 }))
q = ops.call(analyst, "stage.run", { product_id: 1, stage_no: 1 })
show("cancel queued", ops.call(analyst, "run.cancel", { run_id: q.data.run_id }))
print "stage after cancelling a rerun: " + ops.call(analyst, "stage.status", { product_id: 1, stage_no: 1 }).data.status
show("cancel twice", ops.call(analyst, "run.cancel", { run_id: q.data.run_id }))

' A running job is flagged; the next pump turn ends it.
q2 = ops.call(analyst, "stage.run", { product_id: 1, stage_no: 1 })
db = store.connect(cfg)
store.exec(db, "update job set state = 'running' where ref_id = $1", [q2.data.run_id])
store.exec(db, "update stage_run set status = 'running' where id = $1", [q2.data.run_id])
store.close(db)
show("cancel running", ops.call(analyst, "run.cancel", { run_id: q2.data.run_id }))
pump(cfg)
s = ops.call(analyst, "run.status", { run_id: q2.data.run_id })
print "after pump: " + s.data.status + " finished=" + string(s.data.finished) + " error=" + s.data.failure
db = store.connect(cfg)
print "jobs: " + json_encode(store.query(db, "select id, state, cancel_requested from job order by id"))
store.close(db)
