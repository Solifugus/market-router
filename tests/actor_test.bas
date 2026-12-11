' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' actors: a second token, made by an administrator, answered once, kept
' only as a hash, carrying its own role; disabling stops it working.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/actor_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")

function show(label, r)
    print label + ": " + r.outcome + (" " + json_encode(remove_key(r.data, "token")) if r.ok else " " + r.message + " " + json_encode(r.errors))
    return nothing
end function

show("bad", ops.call(admin, "actor.create", { name: " ", role: "owner", kind: "robot" }))
v = ops.call(admin, "actor.create", { name: "vic", role: "viewer" })
show("create viewer", v)
show("same name", ops.call(admin, "actor.create", { name: "vic", role: "analyst" }))
m = ops.call(admin, "actor.create", { name: "ci", role: "analyst", kind: "machine" })
show("create machine", m)
print "token: " + string(len(v.data.token)) + " characters, differs from the other: " + string(v.data.token != m.data.token)

db = store.connect(cfg)
stored = store.one(db, "select token_hash from actor where name = 'vic'").token_hash
print "kept as its hash: " + string(stored = hex_encode(sha256(v.data.token))) + ", never itself: " + string(stored != v.data.token)
c = ops.caller_for_token(db, v.data.token, "mcp")
print "vic's token: " + c.kind + " " + c.name + " " + c.role + " id=" + string(c.actor_id)
store.close(db)
print "vic lists products: " + ops.call(c, "product.list", {}).outcome
print "vic creates a product: " + ops.call(c, "product.create", { name: "X", brief: "A brief long enough to pass the check." }).outcome
print "vic lists actors: " + ops.call(c, "actor.list", {}).outcome

for each a in ops.call(admin, "actor.list", {}).data.actors
    print "actor " + string(a.id) + " " + a.kind + " " + a.name + " " + a.role + " enabled=" + string(a.enabled) + " fields=" + join(keys(a), ",")
end for

show("disable vic", ops.call(admin, "actor.disable", { actor_id: v.data.actor_id }))
show("disable again", ops.call(admin, "actor.disable", { actor_id: v.data.actor_id }))
db = store.connect(cfg)
print "vic's token after: " + string(is_nothing(ops.caller_for_token(db, v.data.token, "mcp")))
local = ops.caller_for_token(db, bootstrap.local_token(cfg), "mcp")
store.close(db)
show("enable vic", ops.call(admin, "actor.enable", { actor_id: v.data.actor_id }))
show("enable again", ops.call(admin, "actor.enable", { actor_id: v.data.actor_id }))
show("no actor", ops.call(admin, "actor.disable", { actor_id: 40 }))

' The installation can always be administered.
show("disable oneself", ops.call(local, "actor.disable", { actor_id: local.actor_id }))
show("last administrator", ops.call(admin, "actor.disable", { actor_id: local.actor_id }))
second = ops.call(admin, "actor.create", { name: "ada", role: "administrator" })
show("with a second administrator", ops.call(admin, "actor.disable", { actor_id: local.actor_id }))
