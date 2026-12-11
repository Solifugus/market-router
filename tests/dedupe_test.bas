' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' opportunities and their identity (design §4.9, §5.2): normalised keys tell
' one organization from another; a duplicate is linked for a person to
' merge; a merge is remembered; a rejected opportunity stays down until
' something it rests on changes, and then says what; near duplicates by
' embedding are skipped while no embedding model is configured.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load identity from "../src/identity.bas"
load findings from "../src/findings.bas"

function run_stage(cfg, no)
    q = ops.call(ops.system_caller("test"), "stage.run", { product_id: 1, stage_no: no })
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    r = runs.get(db, q.data.run_id)
    store.close(db)
    return "stage " + string(no) + " " + r.status + (" " + string(r.error) if not is_nothing(r.error) else "")
end function

function opportunities(cfg)
    db = store.connect(cfg)
    rows = store.query(db, "select f.id, f.key, f.status, o.domain_key, o.name_key, o.merged_into, (select count(*) from evidence e where e.finding_id = f.id and e.source_type = 'web') as web from finding f inner join opportunity o on o.finding_id = f.id order by f.id")
    links = store.query(db, "select l.from_id, l.to_id, l.relation from finding_link l inner join opportunity o on o.finding_id = l.from_id where l.relation in ('duplicates', 'supersedes') order by l.from_id, l.to_id")
    store.close(db)
    for each r in rows
        print "  #" + string(r.id) + " " + r.key + " " + r.status + " domain '" + r.domain_key + "' name '" + r.name_key + "' web " + string(r.web) + (" merged into " + string(r.merged_into) if not is_nothing(r.merged_into) else "")
    end for
    print "  links: " + json_encode(links)
    return nothing
end function

function key_id(cfg, key)
    db = store.connect(cfg)
    r = store.one(db, "select id from finding where key = $1 and status != 'Withdrawn' order by id desc limit 1", [key])
    store.close(db)
    return r.id
end function

print "-- keys"
for each n in ["The ACME Data-Consulting, Inc.", "Acme Data Consulting LLC", "acme data consulting", "Smith & Sons Ltd", "Data Saturday"]
    print "name '" + n + "' -> '" + identity.name_key(n) + "'"
end for
for each d in ["acme-data.example.com", "https://www.Acme-Data.example.com/about", "www.www.acme-data.example.com", "", "not a domain!", "https://sessionize.com/day-of-data-richmond", "pgday.github.io"]
    print "domain '" + d + "' -> '" + identity.domain_key(d) + "'"
end for

cfg = config.build()
x = sandbox.require(cfg, "tests/dedupe_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
rex = { kind: "person", name: "rex", actor: "rex", role: "reviewer", via: "test", client: "" }
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
for each no in [1, 2, 3, 4, 5, 6, 7]
    x = run_stage(cfg, no)
end for

print "-- the first Stage 9 run"
print run_stage(cfg, 9)
opportunities(cfg)

print "-- a person merges the duplicate and rejects the conference"
acme = key_id(cfg, "opp-acme")
again = key_id(cfg, "opp-acme-again")
print "merge, no into: " + ops.call(rex, "finding.decide", { finding_id: again, action: "merge", reason: "same firm" }).message
print "merge into itself: " + ops.call(rex, "finding.decide", { finding_id: again, action: "merge", reason: "same firm", into: again }).message
print "merge into another category: " + ops.call(rex, "finding.decide", { finding_id: again, action: "merge", reason: "same firm", into: key_id(cfg, "ch-dba-forums") }).message
m = ops.call(rex, "finding.decide", { finding_id: again, action: "merge", reason: "same firm", into: acme })
print "merge: " + m.outcome + " " + m.data.prior_status + " -> " + m.data.status
datasat = key_id(cfg, "opp-datasat")
print "reject: " + ops.call(rex, "finding.decide", { finding_id: datasat, action: "reject", reason: "conference talks are a later step" }).outcome
opportunities(cfg)

print "-- the same run again: nothing comes back without cause"
print run_stage(cfg, 9)
opportunities(cfg)
db = store.connect(cfg)
for each r in store.query(db, "select finding_key, matched_finding_id, reason from finding_suppressed order by id")
    print "  held back: " + r.finding_key + " (matches #" + string(r.matched_finding_id) + "): " + r.reason
end for
store.close(db)

print "-- an audience it rests on changes, and the conference returns, saying why"
mock{dir} = join_path(cfg.state_dir, "mock")
make_dir(mock, { parents: true })
for each name in ["product-understanding", "value-mapping", "audience-discovery", "market-validation", "alternatives-and-competition", "positioning-and-segment-selection", "channel-and-route-discovery", "opportunity-discovery"]
    src{file} = join_path("tests/fixtures/mock", name + ".json")
    dst{file} = join_path(join_path(cfg.state_dir, "mock"), name + ".json")
    text = read(src)
    if name = "audience-discovery" then
        text = replace(text, "Data consultancies that inherit client systems need to understand them before they can quote.", "Data consultancies that inherit client systems need to understand them before they can quote, and now buy tools per engagement.")
    end if
    write(dst, text)
end for
cfg.mock_dir = join_path(cfg.state_dir, "mock")
print run_stage(cfg, 3)
print run_stage(cfg, 9)
opportunities(cfg)
for each e in ops.call(admin, "event.recent", {}).data.events
    if e.kind = "finding.resurfaced" then
        print "  event: " + e.kind + " #" + string(e.subject_id) + " (was #" + string(e.payload.rejected) + "): " + e.payload.reason
    end if
end for

print "-- near duplicates by embedding"
print "embed_model: '" + cfg.embed_model + "' -> " + ("skipped: no embedding model is configured" if cfg.embed_model = "" else "on")
function unit(at)
    v = []
    for i = 0 to 767
        v = append(v, 1 if i = at else 0)
    end for
    return vector(v)
end function
db = store.connect(cfg)
store.exec(db, "insert into opportunity_embedding (finding_id, model, e) values ($1, 'hand', $2)", [acme, unit(0)])
store.exec(db, "insert into opportunity_embedding (finding_id, model, e) values ($1, 'hand', $2)", [key_id(cfg, "opp-dba-se"), unit(5)])
near = findings.near_opportunities(db, 1, unit(0), 2)
print "nearest to Acme's vector: " + json_encode(near)
plan = store.query(db, "explain select finding_id from opportunity_embedding order by e <=> $1 limit 2", [unit(0)])[0].plan
print "the inner query uses the index: " + string(contains(lower(string(plan)), "hnsw"))
store.close(db)

print "-- what a rerun of stage 9 is told"
print "approve: " + ops.call(rex, "finding.decide", { finding_id: acme, action: "approve" }).outcome
db = store.connect(cfg)
given = findings.upstream(db, 1, 9)
store.close(db)
print "a rerun of stage 9 is told it decided: " + given.decided
print "and that it rejected: " + split(given.rejected, chr(10))[count(split(given.rejected, chr(10))) - 1]
print "its own findings are not citable: " + string(not contains(given.ids, acme))
