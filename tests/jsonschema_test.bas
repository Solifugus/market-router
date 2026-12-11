' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' jsonschema: the subset the contracts use, one keyword at a time, and the
' Stage 1 contract's own schema against the mock answer and broken copies.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load contracts from "../src/contracts.bas"
load jsonschema from "../src/jsonschema.bas"

function show(label, schema, value)
    p = jsonschema.check(schema, value)
    print label + ": " + ("ok" if count(p) = 0 else json_encode(p))
    return nothing
end function

obj = { type: "object", required: ["a"], properties: { a: { type: "integer", minimum: 1, maximum: 3 }, b: { type: "string", enum: ["x", "y"] } }, additionalProperties: false }
show("fits", obj, { a: 2, b: "x" })
show("missing", obj, { b: "x" })
show("extra", obj, { a: 1, c: true })
show("open object", { type: "object", properties: { a: { type: "number" } } }, { a: 1, c: true })
show("enum", obj, { a: 1, b: "z" })
show("range", obj, { a: 4 })
show("fraction for integer", obj, { a: 1.5 })
show("boolean is no number", { type: "number" }, true)
show("wrong type stops there", obj, ["a"])
show("null", { type: "null" }, nothing)
arr = { type: "array", minItems: 1, maxItems: 2, items: { type: "string", minLength: 2, maxLength: 4 } }
show("items", arr, ["ab", "abcd"])
show("too many, too short", arr, ["ab", "a", "abcde"])
show("empty", arr, [])
refs = { type: "object", properties: { s: { "$ref": "#/$defs/stmt" } }, "$defs": { stmt: { type: "object", required: ["key"] } } }
show("ref", refs, { s: { key: "k" } })
show("ref missing", refs, { s: {} })
on error goto next
x = jsonschema.check({ "$ref": "http://elsewhere/schema" }, 1)
print "foreign ref: " + error.message
x = error
on error stop
show("unknown keyword ignored", { type: "string", pattern: "^x" }, "abc")

' The Stage 1 contract against its fixture, and against broken copies.
cfg = config.build()
x = sandbox.require(cfg, "tests/jsonschema_test.bas")
b = bootstrap.prepare(cfg)
db = store.connect(cfg)
cv = contracts.active(db, 1)
store.close(db)
fixture{file} = "tests/fixtures/mock/product-understanding.json"
good = decode(read(fixture))
print "fixture: " + json_encode(contracts.validate_output(cv, good))
broken = good
broken.capabilities[0].kind = "rumour"
broken.sufficiency = remove_key(broken.sufficiency, "ready_for")
print "broken: " + json_encode(contracts.validate_output(cv, broken))
twice = good
twice.capabilities = append(twice.capabilities, good.capabilities[0])
print "repeated key: " + json_encode(contracts.validate_output(cv, twice))
blocked = good
blocked.open_questions[0].priority = "blocking"
blocked.sufficiency.ready_for = "standard"
print "blocking question: " + json_encode(contracts.validate_output(cv, blocked))
