' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' research: each citation a model makes is vetted -- allowed, refused by
' tier, missing a URL or a title -- and a fact whose only citations are
' refused fails the run, with the reason, after its corrective retry.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load research from "../src/research.bas"

function map_tiers(kept)
    out = []
    for each k in kept
        out = append(out, k.tier)
    end for
    return out
end function

cfg = config.build()
x = sandbox.require(cfg, "tests/research_test.bas")
b = bootstrap.prepare(cfg)
print "backends: " + research.backends()[0].name + " with " + join(research.claude_web().tools, ", ")

long = repeat("A sentence about the market that goes on. ", 30)
cites = [{ url: "https://www.sec.gov/cgi-bin/browse-edgar", title: "EDGAR filing", excerpt: "Revenue grew.", publisher: "SEC" },
         { url: "https://github.com/x/y/issues/2", title: "Slow on big files", excerpt: long, relation: "contradicts" },
         { url: "https://vendor.example.com/pricing", title: "Pricing", excerpt: "From $20 a month." },
         { url: "https://www.linkedin.com/in/person", title: "A profile", excerpt: "x" },
         { url: "", title: "No URL", excerpt: "x" },
         { title: "Absent URL", excerpt: "x" },
         { url: "https://vendor.example.com/about", title: "  ", excerpt: "x" },
         { url: "https://vendor.example.com/a", title: "Odd relation", excerpt: "x", relation: "maybe" },
         { url: "ftp://files.example.com/x", title: "FTP", excerpt: "x" }]
v = research.vet(cites, cfg, 1700000000)
for each k in v.kept
    print "kept: tier " + string(k.tier) + " " + k.relation + " " + k.url + " excerpt " + string(len(k.excerpt)) + " chars" + (" ends …" if ends_with(k.excerpt, "…") else "") + " at " + string(k.retrieved_at) + " publisher " + string(k.publisher)
end for
for each r in v.refused
    print "refused: tier " + string(r.tier) + " '" + r.url + "' " + r.reason
end for
off = cfg
off.web_sources = false
w = research.vet(cites, off, 1700000000)
print "web sources off: kept " + string(count(w.kept)) + " (tiers " + json_encode(map_tiers(w.kept)) + "), refused " + string(count(w.refused))

' One page cited for two passages is one row; cited both ways it is two.
twice = [{ url: "https://vendor.example.com/pricing", title: "Pricing", excerpt: "From $20 a month." },
         { url: "https://vendor.example.com/pricing", title: "Pricing", excerpt: "Teams pay $90." },
         { url: "https://vendor.example.com/pricing", title: "Pricing", excerpt: "From $20 a month." },
         { url: "https://vendor.example.com/pricing", title: "Pricing", excerpt: "No free tier.", relation: "contradicts" },
         { url: "https://github.com/x/y/issues/2", title: "Slow", excerpt: long },
         { url: "https://github.com/x/y/issues/2", title: "Slow", excerpt: "Second passage." }]
for each k in research.vet(twice, cfg, 1700000000).kept
    print "same page: " + k.relation + " " + k.url + " | " + (k.excerpt if len(k.excerpt) < 80 else string(len(k.excerpt)) + " chars")
end for

' Enforcement in a run: stages 1-3 on the ordinary mock, then a Stage 4
' answer whose only fact cites LinkedIn alone.
admin = ops.system_caller("test")
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
G = { children: {}, http: {}, buf: {} }
for each no in [1, 2, 3]
    q = ops.call(admin, "stage.run", { product_id: 1, stage_no: no })
    db = store.connect(cfg)
    G = runs.tick(db, G, cfg)
    store.close(db)
end for
mock{dir} = join_path(cfg.state_dir, "mock")
make_dir(mock, { parents: true })
bad = { signals: [{ key: "sig-only-linkedin", statement: "Consultancies hire for multi-engine work.", kind: "fact", confidence: 0.6, based_on: ["{{finding:aud-data-consultancies}}"],
                    audience: "{{finding:aud-data-consultancies}}", signal_type: "job_posting", direction: "supports",
                    evidence: [{ url: "https://www.linkedin.com/jobs/view/1", title: "Data consultant", excerpt: "Several engines.", relation: "supports" }] }],
        rankings: [], open_questions: [] }
f{file} = join_path(join_path(cfg.state_dir, "mock"), "market-validation.json")
write(f, json_encode(bad))
cfg4 = cfg
cfg4.mock_dir = join_path(cfg.state_dir, "mock")
cfg4.retry_backoff = 0
q = ops.call(admin, "stage.run", { product_id: 1, stage_no: 4 })
db = store.connect(cfg)
G = runs.tick(db, G, cfg4)
G = runs.tick(db, G, cfg4)
r = runs.get(db, q.data.run_id)
print "stage 4: " + r.status + " after " + string(count(r.model_runs)) + " attempts"
print "  error: " + r.error
second = store.one(db, "select request_json from model_run where stage_run_id = $1 order by id desc limit 1", [q.data.run_id])
print "  the retry was told why: " + string(contains(decode(second.request_json).user, "facts left with no citation the source policy allows"))
print "  stage: " + ops.call(admin, "stage.status", { product_id: 1, stage_no: 4 }).data.status + "; signals kept: " + string(store.one(db, "select count(*) as n from finding where stage_no = 4").n)
store.close(db)
