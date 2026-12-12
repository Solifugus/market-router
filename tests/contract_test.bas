' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' contract workbench: draft clones the active version, only a draft is
' edited, activation archives the former active version, and a run made
' afterwards records the new version.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load ops from "../src/ops.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/contract_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("test")

function show(label, r)
    print label + ": " + r.outcome + (" " + json_encode(r.data) if r.ok else " " + r.message + " " + json_encode(r.errors))
    return nothing
end function

function history(admin)
    out = []
    for each v in ops.call(admin, "contract.get", { stage_no: 1 }).data.versions
        out = append(out, "v" + string(v.version_no) + ":" + v.status)
    end for
    return join(out, " ")
end function

show("no stage", ops.call(admin, "contract.draft", { stage_no: 13 }))
show("no contract yet", ops.call(admin, "contract.draft", { stage_no: 10 }))
d = ops.call(admin, "contract.draft", { stage_no: 1 })
show("draft", d)
show("draft again", ops.call(admin, "contract.draft", { stage_no: 1 }))
print "history: " + history(admin)

f{file} = "docs/contracts/stage-01-product-understanding.md"
text = read(f)
show("edit active", ops.call(admin, "contract.update_draft", { contract_version_id: 1, body_md: text }))
show("old version line", ops.call(admin, "contract.update_draft", { contract_version_id: d.data.contract_version_id, body_md: text }))
v2 = replace(text, "version: 1", "version: 2")
show("wrong stage", ops.call(admin, "contract.update_draft", { contract_version_id: d.data.contract_version_id, body_md: replace(v2, "stage: 1", "stage: 2") }))
show("no sections", ops.call(admin, "contract.update_draft", { contract_version_id: d.data.contract_version_id, body_md: "---\nstage: 1\n---\nnothing" }))
edited = replace(v2, "## Purpose" + chr(10), "## Purpose" + chr(10) + chr(10) + "Revised in the workbench." + chr(10))
u = ops.call(admin, "contract.update_draft", { contract_version_id: d.data.contract_version_id, body_md: edited })
print "update: " + u.outcome + " v" + string(u.data.version_no) + " checksum changed=" + string(u.data.checksum != ops.call(admin, "contract.get", { stage_no: 1 }).data.active.checksum)

show("activate active", ops.call(admin, "contract.activate", { contract_version_id: 1 }))
show("activate missing", ops.call(admin, "contract.activate", { contract_version_id: 77 }))
show("activate", ops.call(admin, "contract.activate", { contract_version_id: d.data.contract_version_id }))
print "history: " + history(admin)
show("edit archived", ops.call(admin, "contract.update_draft", { contract_version_id: 1, body_md: text }))
show("edit now active", ops.call(admin, "contract.update_draft", { contract_version_id: d.data.contract_version_id, body_md: edited }))
show("next draft", ops.call(admin, "contract.draft", { stage_no: 1 }))
print "history: " + history(admin)

' Re-seeding finds version 1's checksum and adds nothing.
again = bootstrap.prepare(cfg)
print "reseeded: " + string(again.contracts[0].seeded) + "; history: " + history(admin)

x = ops.call(admin, "product.create", { name: "DBman", brief: "A desktop environment for engineers working across several databases." })
q = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1 })
st = ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 })
print "run contract version id " + string(ops.call(admin, "run.status", { run_id: q.data.run_id }).data.contract_version_id) + ", stage shows v" + string(st.data.contract_version_no)
for each e in ops.call(admin, "event.recent", {}).data.events
    print "event " + e.kind + " " + json_encode(e.payload)
end for
