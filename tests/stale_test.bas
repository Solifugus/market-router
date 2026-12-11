' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the stale wave (design §3.2): approving product version 2 marks Stage 1's
' findings Stale, then what rests on them through depends_on, then the
' stages they touch and the stages downstream, each with its reason; what
' rests on nothing stale is left alone; a rerun supersedes the stale rows;
' and return_to_stage sends a wave of its own.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/stale_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
rex = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }

function pump(cfg)
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    store.close(db)
    return nothing
end function

function stage_line(admin)
    out = []
    for each s in ops.call(admin, "product.get", { product_id: 1 }).data.stages
        if s.status != "Not Started" then
            out = append(out, string(s.no) + ":" + s.status)
        end if
    end for
    return join(out, " ")
end function

function finding_line(admin, ids)
    out = []
    for each id in ids
        f = ops.call(admin, "finding.get", { finding_id: id }).data
        out = append(out, string(id) + ":" + f.status)
    end for
    return join(out, " ")
end function

function key_id(admin, key)
    for each f in ops.call(admin, "finding.list", { product_id: 1, stage_no: 1 }).data.findings
        if f.key = key and f.status != "Stale" and f.status != "Withdrawn" then
            return f.id
        end if
    end for
    return nothing
end function

brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
x = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
pump(cfg)
first = ops.call(admin, "product_version.approve", { product_version_id: 1 })
print "approve v1: stale findings " + string(count(first.data.stale_findings)) + ", stages " + json_encode(first.data.stale_stages)

engines = key_id(admin, "multi-engine")
etl = key_id(admin, "etl-inspection")
nomac = key_id(admin, "no-macos")
x = ops.call(rex, "finding.decide", { finding_id: engines, action: "approve_public" })
x = ops.call(rex, "finding.decide", { finding_id: nomac, action: "reject", reason: "a macOS build is planned" })

' Stages 2 and 3 as later work will leave them, with findings resting on
' Stage 1's; one Stage 2 finding rests on nothing.
a = ops.call(admin, "finding.propose", { product_id: 1, stage_no: 2, kind: "inference", title: "Consultants inheriting client estates value five engines", body: "Because it connects to five engines.", depends_on: [engines] }).data.finding_id
lone = ops.call(admin, "finding.propose", { product_id: 1, stage_no: 2, kind: "prediction", title: "Students will try it", body: "Independent of the brief." }).data.finding_id
c = ops.call(admin, "finding.propose", { product_id: 1, stage_no: 3, kind: "inference", title: "Migration consultancies are an audience", body: "From the consultants' value.", depends_on: [a, etl] }).data.finding_id
print "bad depends_on: " + ops.call(admin, "finding.propose", { product_id: 1, stage_no: 3, kind: "fact", title: "t", body: "b", depends_on: [999, 1.5] }).outcome + " " + ops.call(admin, "finding.propose", { product_id: 1, stage_no: 3, kind: "fact", title: "t2", body: "b", depends_on: [999] }).message
db = store.connect(cfg)
store.exec(db, "update stage_state set status = 'Needs Review' where product_id = 1 and stage_no in (2, 3)")
store.close(db)
print "before: " + stage_line(admin)

x = ops.call(admin, "product.revise", { product_id: 1, brief: read(brief) + chr(10) + "It now also converts ETL jobs between tools." })
print "after revise (a draft): " + stage_line(admin)
second = ops.call(rex, "product_version.approve", { product_version_id: 2 })
print "approve v2: stale findings " + string(count(second.data.stale_findings)) + ", stages " + json_encode(second.data.stale_stages)
print "after: " + stage_line(admin)
print "findings: engines/etl/no-macos " + finding_line(admin, [engines, etl, nomac]) + "; stage 2 " + finding_line(admin, [a, lone]) + "; stage 3 " + finding_line(admin, [c])
for each n in [1, 2, 3, 4]
    st = ops.call(admin, "stage.status", { product_id: 1, stage_no: n }).data
    print "stage " + string(n) + ": " + st.status + " source=" + string(st.stale_source_kind) + ":" + string(st.stale_source_id) + " reason=" + string(st.stale_reason)
end for
print "finding " + string(engines) + ": " + ops.call(admin, "finding.get", { finding_id: engines }).data.stale_reason
print "finding " + string(c) + ": " + ops.call(admin, "finding.get", { finding_id: c }).data.stale_reason
db = store.connect(cfg)
print "stale in stage 1: " + string(store.one(db, "select count(*) as n from finding where stage_no = 1 and status = 'Stale'").n) + " of " + string(store.one(db, "select count(*) as n from finding where stage_no = 1").n)
store.close(db)

' Rerunning Stage 1 on version 2 adds fresh rows beside the stale ones.
x = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
pump(cfg)
db = store.connect(cfg)
print "after rerun: stage 1 rows " + string(store.one(db, "select count(*) as n from finding where stage_no = 1").n) + ", supersedes links " + string(store.one(db, "select count(*) as n from finding_link where relation = 'supersedes'").n)
store.close(db)
s1 = ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 }).data
print "stage 1: " + s1.status + " reason=" + string(s1.stale_reason) + "; " + stage_line(admin)

' return_to_stage: the finding, what rests on it, its stage and downstream.
fresh = key_id(admin, "large-files")
d = ops.call(admin, "finding.propose", { product_id: 1, stage_no: 2, kind: "inference", title: "Auditors need large-file parsing", body: "Rests on large files.", depends_on: [fresh] }).data.finding_id
print "return, no reason: " + ops.call(rex, "finding.decide", { finding_id: fresh, action: "return_to_stage" }).outcome
r = ops.call(rex, "finding.decide", { finding_id: fresh, action: "return_to_stage", reason: "the limit on file size is unclear" })
print "return: " + r.outcome + " " + r.data.prior_status + " -> " + r.data.status + " stale findings " + json_encode(r.data.stale_findings) + " stages " + json_encode(r.data.stale_stages)
print "  " + finding_line(admin, [fresh, d]) + "; " + stage_line(admin)
print "  stage 1 reason: " + ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 }).data.stale_reason
print "  finding " + string(d) + ": " + ops.call(admin, "finding.get", { finding_id: d }).data.stale_reason

for each e in ops.call(admin, "event.recent", {}).data.events
    print "event " + e.kind + " " + e.subject_kind + ":" + string(e.subject_id) + (" " + e.payload.prior_status if has(e.payload, "prior_status") else "")
end for
