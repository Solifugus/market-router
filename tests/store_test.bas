' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' store: connect, migrate, convert at the boundary, read a refusal by code.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load store from "../src/store.bas"
load stages from "../src/stages.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/store_test.bas")
db = store.connect(cfg)
m = store.migrate(db)
print "migrated " + string(m.start_version) + " -> " + string(m.end_version) + ", applied " + string(m.applied)
m2 = store.migrate(db)
print "again applied " + string(m2.applied)
stages.seed_rows(db)
stages.seed_rows(db)
print "stages " + string(count(store.query(db, "select no from stage order by no")))
print "edges " + string(count(store.query(db, "select from_no from stage_dependency")))

' NULL leaves as nothing; a boolean goes in as an integer.
id = store.insert_row(db, "insert into organization (name, created_at) values ($1, $2)", ["org", store.now_epoch()])
print "organization " + string(id)
aid = store.insert_row(db, "insert into actor (organization_id, kind, name, role, enabled, created_at) values ($1, 'machine', 'm', 'viewer', $2, $3)", [id, true, store.now_epoch()])
row = store.one(db, "select enabled, token_hash from actor where id = $1", [aid])
print "enabled " + string(row.enabled) + " token_hash " + type(row.token_hash)
print "missing " + string(is_nothing(store.one(db, "select id from actor where id = 99")))

' A CHECK refusal is an error with a code, caught where the handler can act.
function try_bad_role(db, org)
    on error goto next
    store.exec(db, "insert into actor (organization_id, kind, name, role, created_at) values ($1, 'machine', 'bad', 'king', $2)", [org, store.now_epoch()])
    e = error
    if e then
        return store.refusal_code(e)
    end if
    return "accepted"
end function
print "bad role: " + try_bad_role(db, id)

function try_dup(db, org)
    on error goto next
    store.exec(db, "insert into actor (organization_id, kind, name, role, created_at) values ($1, 'machine', 'm', 'viewer', $2)", [org, store.now_epoch()])
    e = error
    if e then
        return store.refusal_code(e)
    end if
    return "accepted"
end function
print "duplicate name: " + try_dup(db, id)
print "downstream of 7: " + json_encode(stages.downstream(7))
store.close(db)
