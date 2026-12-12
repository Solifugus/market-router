' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the strategic configuration (design §9): organization defaults and a
' product's goals as versions, the product's value overriding with the
' difference shown; a stage run is given it and records its versions; the
' report shows it.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"

function show(label, r)
    if r.ok then
        print label + ": ok v" + string(r.data.version_no) + " changed " + string(r.data.changed) + " (" + r.data.ref + ")"
    else
        print label + ": " + r.outcome + (" " + json_encode(r["problems"]) if is_array(r["problems"]) and count(r["problems"]) > 0 else (" " + r.message if string(default(r["message"], "")) != "" else ""))
    end if
    return nothing
end function

cfg = config.build()
x = sandbox.require(cfg, "tests/strategy_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
rex = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }
vic = { kind: "person", name: "vic", actor: "vic", role: "viewer", via: "test", client: "" }
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })

g = ops.call(vic, "strategy.get", { product_id: 1 })
print "nothing set: ref " + g.data.ref + "; text " + g.data.text

print "-- setting"
show("a reviewer sets the defaults", ops.call(rex, "strategy.set_defaults", { values: { support_capacity: "one person" } }))
show("defaults", ops.call(admin, "strategy.set_defaults", { values: { support_capacity: "One person, evenings.", pricing_constraints: "Under $100 a seat.", markets: "North America" } }))
show("the same again", ops.call(admin, "strategy.set_defaults", { values: { markets: "North America" } }))
show("a viewer sets goals", ops.call(vic, "strategy.set_goals", { product_id: 1, values: { desired_outcome: "feedback" } }))
show("an unknown field", ops.call(rex, "strategy.set_goals", { product_id: 1, values: { mood: "good" } }))
show("an odd outcome", ops.call(rex, "strategy.set_goals", { product_id: 1, values: { desired_outcome: "fame" } }))
show("not text", ops.call(rex, "strategy.set_goals", { product_id: 1, values: { timing: 3 } }))
show("goals", ops.call(rex, "strategy.set_goals", { product_id: 1, values: { desired_outcome: "feedback", pricing_constraints: "Free while in beta.", excluded: "Government" } }))
show("goals, timing added", ops.call(rex, "strategy.set_goals", { product_id: 1, values: { timing: "Q1 2027" } }))
show("goals, exclusion cleared", ops.call(rex, "strategy.set_goals", { product_id: 1, values: { excluded: "" } }))
show("no such product", ops.call(rex, "strategy.set_goals", { product_id: 9, values: { timing: "now" } }))

g = ops.call(vic, "strategy.get", { product_id: 1 })
print "effective (" + g.data.ref + "):"
for each r in g.data.effective
    print "  " + r.field + " = " + r.value + " [" + r.source + (", over '" + r.overrides + "'" if r.overrides != "" else "") + "]"
end for
print "organization only: " + ops.call(vic, "strategy.get", {}).data.ref + "; no such product: " + ops.call(vic, "strategy.get", { product_id: 9 }).message

print "-- a stage run is given it"
q = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
db = store.connect(cfg)
G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
m = store.one(db, "select request_json from model_run order by id desc limit 1")
user = decode(m.request_json).user
print "prompt holds: " + string(contains(user, "- Pricing constraints: Free while in beta. (product; overrides the organization's: Under $100 a seat.)")) + ", no placeholder left " + string(not contains(user, "{{strategy}}"))
store.close(db)
r = ops.call(vic, "run.status", { run_id: q.data.run_id })
print "run " + r.data.status + " records " + r.data.strategy_ref
x = ops.call(rex, "strategy.set_goals", { product_id: 1, values: { timing: "Q2 2027" } })
print "the run keeps what it was given: " + ops.call(vic, "run.status", { run_id: q.data.run_id }).data.strategy_ref + "; now " + ops.call(vic, "strategy.get", { product_id: 1 }).data.ref

print "-- the report"
rep = ops.call(admin, "report.create", { product_id: 1 })
md = ops.call(vic, "report.get", { report_id: rep.data.report_id }).data.markdown
lines = split(md, chr(10))
for each l, i in lines
    if starts_with(l, "Strategic configuration") then
        print l
        k = i + 1
        while k < count(lines) and starts_with(lines[k], "- ")
            print lines[k]
            k = k + 1
        end while
    end if
end for
db = store.connect(cfg)
print "events: " + json_encode(store.query(db, "select kind, payload_json from event where kind = 'strategy.changed' order by id"))
store.close(db)
