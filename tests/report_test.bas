' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' reports (design §8.3): a snapshot renders to the same Markdown and the
' same PDF bytes every time (its as-of pins the PDF's creation time);
' characters the PDF's fonts lack are spelled out, never guessed; and a
' report made through the catalog is dated, kept, and never rewritten by a
' later one.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"
load reports from "../src/reports.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/report_test.bas")
b = bootstrap.prepare(cfg)

print "-- from the fixture snapshot"
fixture{file} = "tests/fixtures/report_snapshot.json"
snap = decode(read(fixture))
md = reports.markdown(snap)
print md
print "markdown sha256 " + hex_encode(sha256(md))
one = reports.pdf(snap, join_path(cfg.state_dir, "a.pdf"))
two = reports.pdf(snap, join_path(cfg.state_dir, "b.pdf"))
print "pdf sha256 " + one + ", " + string(file_size(join_path(cfg.state_dir, "a.pdf"))) + " bytes; rendered twice alike: " + string(one = two)

print "-- text for the PDF's fonts"
for each t in ["plain ASCII", "café — “quoted” … €5", "a → b ≥ c", "数据 ✓", "tab	and emoji 😀"]
    print "'" + t + "' -> '" + reports.pdf_safe(t) + "'"
end for

print "-- through the catalog"
admin = ops.system_caller("test")
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
for each no in [1, 2, 3]
    q = ops.call(admin, "stage.run", { product_id: 1, stage_no: no })
    db = store.connect(cfg)
    G = runs.tick(db, { children: {}, http: {}, buf: {} }, cfg)
    store.close(db)
end for
r1 = ops.call(admin, "report.create", { product_id: 1 })
print "report 1: " + r1.outcome + " counts " + json_encode(r1.data.counts) + ", " + string(r1.data.sources) + " sources, files " + file_name(r1.data.md_path) + " " + file_name(r1.data.pdf_path)
first{file} = r1.data.md_path
before = hex_encode(sha256(read(first)))
x = ops.call(admin, "finding.decide", { finding_id: 1, action: "approve" })
x = ops.call(admin, "finding.decide", { finding_id: 2, action: "reject", reason: "overstated" })
r2 = ops.call(admin, "report.create", { product_id: 1 })
print "report 2: counts " + json_encode(r2.data.counts)
print "report 1's file unchanged: " + string(before = hex_encode(sha256(read(first))))
g = ops.call(admin, "report.get", { report_id: r2.data.report_id })
print "report.get: " + g.outcome + ", markdown matches its hash " + string(hex_encode(sha256(g.data.markdown)) = g.data.md_hash) + ", pdf hash " + string(len(g.data.pdf_hash)) + " hex"
print "rejected section: " + string(contains(g.data.markdown, "## Rejected")) + "; open questions: " + string(contains(g.data.markdown, "## Open questions"))
print "report.list: " + string(count(ops.call(admin, "report.list", { product_id: 1 }).data.reports)) + " reports"
print "a viewer makes one: " + ops.call({ kind: "person", name: "v", actor: "v", role: "viewer", via: "test", client: "" }, "report.create", { product_id: 1 }).outcome
print "missing: " + ops.call(admin, "report.get", { report_id: 99 }).message
