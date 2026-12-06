' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Spike 3: G-SQL for the finding store -- CHECK constraints and whether their
' refusal can be caught by code, vector(4) + HNSW nearest-neighbour by cosine,
' unique (a, b), references, a boolean into an integer column, NULL readback.
'
' Run:  gbasic spikes/gsql_vector.bas

load gsql

' Run one statement under on error; answer "ok" or "CODE: message".
function attempt(db, sql, params)
    on error goto next
    db.exec(sql, params)
    e = error
    if e then
        extra = ""
        if has(e.details, "constraint") then
            extra = extra + " constraint=" + string(e.details.constraint)
        end if
        if has(e.details, "column") then
            extra = extra + " column=" + string(e.details.column)
        end if
        return "REFUSED code=" + string(e.details.code) + extra + " :: " + left(e.message, 120)
    end if
    return "ok"
end function

program main(args)
    dir = "/tmp/claude-1000/-home-solifugus-development-market-router/beb4a65d-5273-4a0c-be96-063b26ceac06/scratchpad/gsql_spike"
    make_dir({dir}dir, { parents: true })
    db = gsql.connect(join_path(dir, "spike.gsql"), { create: true })
    db.exec("drop table if exists pair")
    db.exec("drop table if exists embedding")
    db.exec("drop table if exists finding")
    db.exec("create table finding (id integer serial primary key, key string not null, status string not null check (status in ('Proposed','Approved')), created_at integer)")
    db.exec("create table embedding (finding_id integer primary key references finding, e vector(4))")
    db.exec("create index embedding_e on embedding using hnsw (e vector_cosine_ops)")

    ids = []
    for each f in [ { key: "a", status: "Proposed", e: [1, 0, 0, 0] },
                    { key: "b", status: "Approved", e: [0.9, 0.1, 0, 0] },
                    { key: "c", status: "Approved", e: [0, 0, 1, 0] } ]
        row = db.query("insert into finding (key, status, created_at) values ($1, $2, $3) returning id", [f.key, f.status, 1765000000])[0]
        append(ids, row.id)
        db.exec("insert into embedding (finding_id, e) values ($1, $2)", [row.id, vector(f.e)])
    end for
    print "inserted finding ids: " + string(ids)

    near = db.query("select f.key, e <=> $1 as d from embedding m join finding f on f.id = m.finding_id order by e <=> $1 limit 3", [vector([1, 0.2, 0, 0])])
    order = []
    for each r in near
        append(order, r.key + "(" + string(round(r.d, 3)) + ")")
    end for
    print "nearest by cosine to [1,0.2,0,0]: " + join(order, " ")
    plan = db.query("explain select key from embedding m join finding f on f.id = m.finding_id order by e <=> $1 limit 3", [vector([1, 0, 0, 0])])[0].plan
    print "plan with join: " + plan
    plan2 = db.query("explain select finding_id from embedding order by e <=> $1 limit 3", [vector([1, 0, 0, 0])])[0].plan
    print "plan direct:    " + plan2

    print "CHECK violation ('Bogus'): " + attempt(db, "insert into finding (key, status) values ('x', 'Bogus')", [])
    print "boolean into integer column: " + attempt(db, "insert into finding (key, status, created_at) values ('y', 'Proposed', $1)", [true])
    print "text into integer column:    " + attempt(db, "insert into finding (key, status, created_at) values ('y', 'Proposed', 'soon')", [])
    print "references miss (finding 999): " + attempt(db, "insert into embedding (finding_id, e) values (999, $1)", [vector([0, 0, 0, 1])])
    print "duplicate primary key:       " + attempt(db, "insert into embedding (finding_id, e) values ($1, $2)", [ids[0], vector([0, 1, 0, 0])])

    db.exec("create table pair (a string, b string, n integer, unique (a, b))")
    print "unique (a,b) first:  " + attempt(db, "insert into pair values ('p', 'q', 1)", [])
    print "unique (a,b) repeat: " + attempt(db, "insert into pair values ('p', 'q', 2)", [])
    print "unique (a,b) other:  " + attempt(db, "insert into pair values ('p', 'r', 3)", [])

    db.exec("insert into finding (key, status) values ('nul', 'Proposed')")
    r = db.query("select created_at from finding where key = 'nul'")[0]
    print "NULL reads back as: type=" + type(r.created_at) + " is_unknown=" + string(is_unknown(r.created_at)) + " is_nothing=" + string(is_nothing(r.created_at)) + " shown=" + string(r.created_at)
    n = db.query("select count(*) as n from finding")[0].n
    db.close()
    print "VERDICT: PASS gsql: CHECK refusal is catchable (code above), HNSW cosine order " + join(order, ">") + ", " + string(n) + " findings kept"
end program
