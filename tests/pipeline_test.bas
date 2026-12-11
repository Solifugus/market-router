' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the analysis loop on the mock: Stages 1 to 8 in order, each given the
' findings of the stages above it. Per stage: the run, what it found by
' category, the depends_on links that carry the stale wave, its evidence by
' source tier, refused citations, and the typed side tables.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load findings from "../src/findings.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/pipeline_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })

for each no in [1, 2, 3, 4, 5, 6, 7, 8]
    q = ops.call(admin, "stage.run", { product_id: 1, stage_no: no })
    db = store.connect(cfg)
    if no = 4 then
        given = findings.upstream(db, 1, 4)
        print "stage 4 is given " + string(count(given.ids)) + " findings; first line: " + split(given.text, chr(10))[0]
    end if
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    r = runs.get(db, q.data.run_id)
    print "stage " + string(no) + " (" + q.outcome + ", budget " + r.budget_usd + "): " + r.status + (" " + string(r.error) if not is_nothing(r.error) else "") + " -- " + left(string(r.summary), 70)
    if no > 1 then
        cats = store.query(db, "select category, kind, count(*) as n from finding where stage_no = $1 group by category, kind order by category, kind", [no])
        parts = []
        for each c in cats
            parts = append(parts, c.category + "/" + c.kind + " " + string(c.n))
        end for
        print "  findings: " + join(parts, ", ")
        links = store.one(db, "select count(*) as n from finding_link l inner join finding f on f.id = l.from_id where f.stage_no = $1 and l.relation = 'depends_on'", [no]).n
        tiers = store.query(db, "select e.source_type, e.tier, count(*) as n from evidence e inner join finding f on f.id = e.finding_id where f.stage_no = $1 group by e.source_type, e.tier order by e.source_type, e.tier", [no])
        print "  depends_on links: " + string(links) + "; evidence: " + json_encode(tiers)
    end if
    store.close(db)
end for

db = store.connect(cfg)
print "refused citations: " + json_encode(store.query(db, "select finding_key, host, tier, reason from citation_refused order by id"))
print "audience: " + json_encode(store.query(db, "select a.market_type, a.buyer_role, a.willingness from audience a order by a.finding_id"))
print "alternative: " + json_encode(store.query(db, "select name, alt_type, vendor from alternative order by finding_id"))
for each c in store.query(db, "select name, channel_class, lifecycle, scores_json from channel order by finding_id")
    print "channel: " + c.name + " (" + c.channel_class + ", " + c.lifecycle + ") reach " + string(decode(c.scores_json).reach)
end for
for each c in store.query(db, "select title, body from finding where stage_no = 8 and category in ('commercial_plan', 'free_tier', 'commercial_recommendation') order by id")
    print "stage 8: " + c.title + " | " + split(c.body, chr(10))[1]
end for
ev = store.one(db, "select url, title, publisher, excerpt, tier, credibility, public_use_ok, content_hash from evidence where url like 'https://jobs.example.com/%'")
print "a citation: " + ev.url + " | " + ev.title + " | " + ev.publisher + " | tier " + string(ev.tier) + " | public " + string(ev.public_use_ok) + " | hash " + string(len(ev.content_hash)) + " chars | " + ev.credibility
store.close(db)

' The wave now reaches stage 7 from stage 1.
x = ops.call(admin, "product_version.approve", { product_version_id: 1 })
x = ops.call(admin, "product.revise", { product_id: 1, brief: read(brief) + chr(10) + "It now ships for macOS too." })
w = ops.call(admin, "product_version.approve", { product_version_id: 2 })
print "approve v2: " + string(count(w.data.stale_findings)) + " findings stale, stages " + json_encode(w.data.stale_stages)
db = store.connect(cfg)
print "still live: " + json_encode(store.query(db, "select stage_no, key from finding where status != 'Stale' and category != 'open_question' order by stage_no, key"))
store.close(db)
