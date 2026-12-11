' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the WorkSplicer handoff (design §12): only approved opportunities leave,
' each once, as a task carrying every §12.2 field; no prompt, contract,
' token or setting is in the package; WorkSplicer's outcomes come back as
' outcome rows and, where they say something about the market, evidence.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"

function key_id(cfg, key)
    db = store.connect(cfg)
    r = store.one(db, "select id from finding where key = $1 and status != 'Withdrawn' order by id desc limit 1", [key])
    store.close(db)
    return r.id
end function

function map_types(assets)
    out = []
    for each a in assets
        out = append(out, a.type)
    end for
    return out
end function

function file_of(path)
    f{file} = path
    return f
end function

function event_kinds(events)
    out = []
    for each e in events
        if starts_with(e.kind, "handoff") or starts_with(e.kind, "opportunity") then
            out = append(out, e.kind)
        end if
    end for
    return out
end function

cfg = config.build()
x = sandbox.require(cfg, "tests/handoff_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
rex = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }
ana = { kind: "person", name: "ana", actor: "ana", role: "analyst", via: "test", client: "" }
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
for each no in [1, 2, 3, 4, 5, 6, 7, 8, 9]
    q = ops.call(admin, "stage.run", { product_id: 1, stage_no: no })
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    store.close(db)
end for

print "nothing approved: " + ops.call(rex, "handoff.export", { product_id: 1 }).message
print "an analyst exports: " + ops.call(ana, "handoff.export", { product_id: 1 }).outcome
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-acme"), action: "approve", reason: "a firm we can reach" })
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-dba-se"), action: "approve_public" })
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-datasat"), action: "reject", reason: "later" })
e1 = ops.call(rex, "handoff.export", { product_id: 1 })
print "export: " + e1.outcome + " " + file_name(e1.data.path) + " with " + string(e1.data.tasks) + " tasks"
pf{file} = e1.data.path
pkg = decode(read(pf))
print "format " + pkg.format + "; source " + json_encode(pkg.source)
fields = ["opportunity_id", "type", "target", "rationale", "evidence", "recommended_action", "preparation", "priority", "timing_window", "estimated_effort", "estimated_cost", "versions", "approvals", "restrictions"]
for each t in pkg.tasks
    missing = []
    for each k in fields
        if not has(t, k) then
            missing = append(missing, k)
        end if
    end for
    print "task " + t.opportunity_id + " (" + t.type + "): " + t.target.name + " <" + t.target.domain + "> via '" + t.target.channel + "'"
    print "  §12.2 fields missing: " + json_encode(missing) + "; priority " + t.priority + ", timing " + t.timing_window + ", effort " + t.estimated_effort + ", cost " + t.estimated_cost
    print "  rationale: " + t.rationale
    print "  rests on " + string(count(t.rests_on)) + ", evidence " + string(count(t.evidence)) + ", versions " + json_encode(t.versions)
    a = t.approvals
    print "  approvals: " + a.status + " by " + a.approved_by + " on " + ("today" if a.approved_on = left(string(now()), 10) else a.approved_on) + ", public use " + string(a.public_use)
    print "  restrictions: " + string(count(t.restrictions)) + "; first: " + t.restrictions[0]
    print "  worksplicer: '" + t.worksplicer.title + "' assets " + json_encode(map_types(t.worksplicer.assets)) + ", " + string(count(t.worksplicer.assets[0].config.steps)) + " steps"
end for

print "again: " + ops.call(rex, "handoff.export", { product_id: 1 }).message
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-dba-se"), action: "postpone" })
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-acme-again"), action: "approve" })
print "a duplicate of a handed-off one: " + ops.call(rex, "handoff.export", { product_id: 1 }).message
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-acme-again"), action: "merge", reason: "same firm", into: key_id(cfg, "opp-acme") })
x = ops.call(rex, "finding.decide", { finding_id: key_id(cfg, "opp-datasat"), action: "approve", reason: "the talk is worth it after all" })
e2 = ops.call(rex, "handoff.export", { product_id: 1 })
print "export 2: " + file_name(e2.data.path) + " with " + string(e2.data.tasks) + " task: " + decode(read(file_of(e2.data.path))).tasks[0].opportunity_id

print "-- nothing internal leaves"
db = store.connect(cfg)
cv = store.one(db, "select instruction_md from contract_version where status = 'active' order by id desc limit 1")
store.close(db)
text = read(file_of(e1.data.path)) + read(file_of(e2.data.path))
print "  the service token present: " + string(contains(text, bootstrap.local_token(cfg)))
for each probe in ["Bearer", "ANTHROPIC", "You are one stage", "Instruction template", left(cv.instruction_md, 60), "mr://", "budget", "claude-code", "mock"]
    print "  '" + left(probe, 24) + "...' present: " + string(contains(text, probe))
end for

print "-- outcomes"
acme = "market-router:opportunity:" + string(key_id(cfg, "opp-acme"))
print "bad ref: " + ops.call(ana, "outcome.accept", { opportunity_id: "opp-acme", outcome: "contacted" }).message
print "not handed off: " + ops.call(ana, "outcome.accept", { opportunity_id: "market-router:opportunity:" + string(key_id(cfg, "opp-datasat")), outcome: "contacted" }).message
print "bad outcome: " + ops.call(ana, "outcome.accept", { opportunity_id: acme, outcome: "won" }).outcome
print "bad date: " + ops.call(ana, "outcome.accept", { opportunity_id: acme, outcome: "contacted", occurred_on: "next week" }).message
for each o in [["contacted", "Emailed the practice lead."], ["declined", "They standardised on DBeaver PRO last year."], ["feedback", "Would revisit if macOS ships."]]
    r = ops.call(ana, "outcome.accept", { opportunity_id: acme, outcome: o[0], summary: o[1], occurred_on: "2026-12-10" })
    print o[0] + ": " + r.outcome + " evidence " + r.data.evidence
end for
g = ops.call(admin, "finding.get", { finding_id: key_id(cfg, "opp-acme") })
for each e in g.data.evidence
    print "  evidence " + e.relation + " " + e.source_type + ": " + e.title + " | " + string(e.excerpt)
end for
print "events: " + json_encode(event_kinds(ops.call(admin, "event.recent", {}).data.events))

