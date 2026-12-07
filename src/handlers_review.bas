' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' handlers_review -- what a person adds and decides: approving a product
' version, proposing a finding, deciding one (design §4.10, §7.3). Each takes
' (db, caller, input) and answers a result; ops.call has already checked
' the caller and typed the input.
library handlers_review

    load store from "store.bas"
    load result from "result.bas"
    load audit from "audit.bas"
    load stages from "stages.bas"
    load findings from "findings.bas"
    load handlers_core from "handlers_core.bas"

    ' A draft becomes the product's approved version; the one approved
    ' before it is superseded. Only a draft is approved.
    function product_version_approve(db, caller, input)
        v = store.one(db, "select id, product_id, version_no, status from product_version where id = $1", [input.product_version_id])
        if is_nothing(v) then
            return result.not_found("no product version " + string(input.product_version_id))
        end if
        if v.status != "draft" then
            return result.conflict("version " + string(v.version_no) + " is " + v.status + "; only a draft is approved")
        end if
        former = store.one(db, "select id from product_version where product_id = $1 and status = 'approved'", [v.product_id])
        former_id = former.id if not is_nothing(former) else nothing
        t = store.now_epoch()
        store.begin(db)
        on error goto next
        if not is_nothing(former_id) then
            store.exec(db, "update product_version set status = 'superseded' where id = $1", [former_id])
        end if
        store.exec(db, "update product_version set status = 'approved', approved_at = $1, approved_by = $2 where id = $3", [t, string(caller.actor), v.id])
        event_id = audit.emit(db, "product_version.approved", "product_version", v.id, { product_id: v.product_id, version_no: v.version_no, superseded: former_id })
        ' What rests on the brief of an earlier version starts the wave: all of
        ' Stage 1, and any later finding with a creator evidence row. The rest
        ' is reached through what rests on them.
        older = []
        for each f in store.query(db, "select f.id, f.status from finding f where f.product_id = $1 and f.product_version_id != $2 and (f.stage_no = 1 or exists (select 1 from evidence e where e.finding_id = f.id and e.source_type = 'creator')) order by f.id", [v.product_id, v.id])
            if contains(stages.live_statuses(), f.status) then
                older = append(older, f.id)
            end if
        end for
        wave = { findings: [], stages: [] }
        if count(older) > 0 then
            wave = stages.propagate(db, v.product_id, older, [1], "product version " + string(v.version_no) + " was approved; this rested on an earlier version", "product_version", v.id)
        end if
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ product_version_id: v.id, product_id: v.product_id, version_no: v.version_no, superseded_id: former_id, stale_findings: wave.findings, stale_stages: wave.stages })
    end function

    function finding_propose(db, caller, input)
        errors = []
        if is_nothing(stages.def(input.stage_no)) then
            errors = append(errors, "stage_no is 1 through 12")
        end if
        if not contains(findings.kinds(), input.kind) then
            errors = append(errors, "kind is one of " + join(findings.kinds(), ", "))
        end if
        title = trim(input.title)
        body = trim(input.body)
        if title = "" then
            errors = append(errors, "title is required")
        end if
        if body = "" then
            errors = append(errors, "body is required")
        end if
        confidence = default(input["confidence"], nothing)
        if not is_nothing(confidence) and (confidence < 0 or confidence > 1) then
            errors = append(errors, "confidence is between 0 and 1")
        end if
        if count(errors) > 0 then
            return result.invalid(errors)
        end if
        key = trim(string(default(input["key"], "")))
        if key = "" then
            key = "manual-" + handlers_core.slugify(title)
        end if
        category = trim(string(default(input["category"], "")))
        f = { product_id: input.product_id, stage_no: input.stage_no, kind: input.kind, category: category if category != "" else "manual",
              key: key, title: title, body: body, confidence: confidence, depends_on: default(input["depends_on"], []) }
        return findings.propose(db, f, caller.actor)
    end function

    function finding_decide(db, caller, input)
        return findings.decide(db, input.finding_id, input.action, default(input["reason"], ""), caller.actor, number(default(input["into"], 0)))
    end function

end library
