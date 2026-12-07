' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' findings -- the spine of the market model (design §3.3, §5.2, §8.1).
'
' A finding is one labelled statement: fact, inference, prediction, decision
' or unknown, with a confidence, a status, and the evidence and links that
' hold it up. A stage run's validated output becomes finding, evidence and
' link rows here, in one transaction, so a run that fails halfway leaves
' nothing behind.
library findings

    load store from "store.bas"
    load stages from "stages.bas"
    load result from "result.bas"

    function statuses()
        return ["Proposed", "Evidence Collected", "Needs Review", "Approved Internally", "Approved for Public Use", "Rejected", "Postponed", "Stale", "Withdrawn"]
    end function

    function kinds()
        return ["fact", "inference", "prediction", "decision", "unknown"]
    end function

    ' ---- reading ----------------------------------------------------------------

    function search(db, product_id, stage_no, status, kind)
        sql = "select f.id, f.stage_no, f.stage_run_id, f.kind, f.category, f.key, f.title, f.body, f.confidence, f.status, f.status_reason, f.stale_reason, f.created_at, f.updated_at, (select count(*) from evidence e where e.finding_id = f.id) as evidence_count from finding f where f.product_id = $1"
        params = [product_id]
        if not is_nothing(stage_no) then
            params = append(params, stage_no)
            sql = sql + " and f.stage_no = $" + string(count(params))
        end if
        if not is_nothing(status) then
            params = append(params, status)
            sql = sql + " and f.status = $" + string(count(params))
        end if
        if not is_nothing(kind) then
            params = append(params, kind)
            sql = sql + " and f.kind = $" + string(count(params))
        end if
        return store.query(db, sql + " order by f.stage_no, f.category, f.id", params)
    end function

    function get(db, id)
        f = store.one(db, "select id, product_id, product_version_id, stage_no, stage_run_id, contract_version_id, kind, category, key, title, body, confidence, status, status_reason, stale_reason, superseded_by, created_by, created_at, updated_at from finding where id = $1", [id])
        if is_nothing(f) then
            return nothing
        end if
        f.evidence = store.query(db, "select id, relation, url, title, publisher, source_type, tier, retrieved_at, excerpt, credibility, public_use_ok from evidence where finding_id = $1 order by id", [id])
        f.links = store.query(db, "select from_id, to_id, relation from finding_link where from_id = $1 or to_id = $1 order by relation, from_id, to_id", [id])
        f.decisions = store.query(db, "select id, action, reason, prior_status, new_status, decided_by, decided_at from decision where subject_kind = 'finding' and subject_id = $1 order by id", [id])
        return f
    end function

    ' ---- writing ---------------------------------------------------------------

    ' Insert or replace a Proposed finding by (product, stage, key). A finding
    ' a person has already judged, or proposed, is never touched: the new one
    ' is inserted beside it with a `supersedes` link, for the person to merge
    ' or reject.
    function upsert(db, run, item)
        t = store.now_epoch()
        existing = store.one(db, "select id, status, created_by from finding where product_id = $1 and stage_no = $2 and key = $3 and status != 'Withdrawn' order by id desc limit 1", [run.product_id, run.stage_no, item.key])
        if not is_nothing(existing) and existing.status = "Proposed" and starts_with(existing.created_by, "run:") then
            store.exec(db, "update finding set product_version_id = $1, stage_run_id = $2, contract_version_id = $3, kind = $4, category = $5, title = $6, body = $7, confidence = $8, updated_at = $9 where id = $10",
                [run.product_version_id, run.id, run.contract_version_id, item.kind, item.category, item.title, item.body, item.confidence, t, existing.id])
            store.exec(db, "delete from evidence where finding_id = $1 and source_type = 'creator'", [existing.id])
            return existing.id
        end if
        id = store.insert_row(db, "insert into finding (product_id, product_version_id, stage_no, stage_run_id, contract_version_id, kind, category, key, title, body, confidence, status, created_by, created_at, updated_at) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, 'Proposed', $12, $13, $14)",
            [run.product_id, run.product_version_id, run.stage_no, run.id, run.contract_version_id, item.kind, item.category, item.key, item.title, item.body, item.confidence, "run:" + string(run.id), t, t])
        if not is_nothing(existing) then
            store.exec(db, "insert into finding_link (from_id, to_id, relation) values ($1, $2, 'supersedes') on conflict (from_id, to_id, relation) do nothing", [id, existing.id])
        end if
        return id
    end function

    function add_evidence(db, run, finding_id, ev)
        return store.insert_row(db, "insert into evidence (product_id, finding_id, model_run_id, relation, url, title, publisher, source_type, tier, retrieved_at, excerpt, credibility, public_use_ok, created_at) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)",
            [run.product_id, finding_id, default(ev["model_run_id"], nothing), string(default(ev["relation"], "supports")), string(ev.url), string(ev.title), default(ev["publisher"], nothing), string(ev.source_type), number(ev.tier), number(default(ev["retrieved_at"], store.now_epoch())), default(ev["excerpt"], nothing), default(ev["credibility"], nothing), 0, store.now_epoch()])
    end function

    function link(db, from_id, to_id, relation)
        store.exec(db, "insert into finding_link (from_id, to_id, relation) values ($1, $2, $3) on conflict (from_id, to_id, relation) do nothing", [from_id, to_id, relation])
        return nothing
    end function

    ' A validated stage output into rows, in one transaction. `items` is the
    ' flat list the stage's shaper produced: { key, category, kind, title,
    ' body, confidence, based_on }. Answers { findings, evidence, status }.
    function commit_run_output(db, run, items, stage_status, summary)
        store.begin(db)
        on error goto next
        made = 0
        ev_count = 0
        for each item in items
            fid = findings.upsert(db, run, item)
            made = made + 1
            eid = findings.add_evidence(db, run, fid, { url: "mr://product_version/" + string(run.product_version_id), title: "Creator's brief, product version " + string(run.product_version_id), source_type: "creator", tier: 0, excerpt: join(item.based_on, ", ") })
            ev_count = ev_count + 1
            for each b in item.based_on
                if starts_with(string(b), "finding:") then
                    findings.link(db, fid, number(mid(string(b), 8, len(string(b)))), "depends_on")
                end if
            end for
        end for
        t = store.now_epoch()
        store.exec(db, "update stage_run set status = 'done', summary = $1, finished_at = $2 where id = $3", [summary, t, run.id])
        stages.set_status(db, run.product_id, run.stage_no, stage_status, run.id)
        event_id = store.insert_row(db, "insert into event (kind, subject_kind, subject_id, payload_json, at) values ($1, 'stage_run', $2, $3, $4)", ["stage.needs_review" if stage_status = "Needs Review" else "stage.blocked", run.id, json_encode({ product_id: run.product_id, stage_no: run.stage_no, findings: made }), t])
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return { findings: made, evidence: ev_count, status: stage_status }
    end function

    ' ---- a person's hand ------------------------------------------------------

    ' A finding a person states, Proposed like any other until decided
    ' (design §7.3). `f` is { product_id, stage_no, kind, category, key,
    ' title, body, confidence, depends_on }; the product's latest version is
    ' its basis, and each depends_on id becomes a link the stale wave follows.
    function propose(db, f, by)
        version = store.one(db, "select id from product_version where product_id = $1 order by version_no desc limit 1", [f.product_id])
        if is_nothing(version) then
            return result.not_found("no product " + string(f.product_id))
        end if
        taken = store.one(db, "select id from finding where product_id = $1 and stage_no = $2 and key = $3 and status != 'Withdrawn'", [f.product_id, f.stage_no, f.key])
        if not is_nothing(taken) then
            return result.conflict("finding " + string(taken.id) + " already has the key '" + f.key + "' in stage " + string(f.stage_no))
        end if
        errors = []
        for each d in f.depends_on
            basis = store.one(db, "select id, status from finding where id = $1 and product_id = $2", [d, f.product_id])
            if is_nothing(basis) then
                errors = append(errors, "depends_on: no finding " + string(d) + " in this product")
            else if basis.status = "Withdrawn" then
                errors = append(errors, "depends_on: finding " + string(d) + " is withdrawn")
            end if
        end for
        if count(errors) > 0 then
            return result.invalid(errors)
        end if
        t = store.now_epoch()
        store.begin(db)
        on error goto next
        id = store.insert_row(db, "insert into finding (product_id, product_version_id, stage_no, kind, category, key, title, body, confidence, status, created_by, created_at, updated_at) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, 'Proposed', $10, $11, $12)",
            [f.product_id, version.id, f.stage_no, f.kind, f.category, f.key, f.title, f.body, f.confidence, string(by), t, t])
        for each d in f.depends_on
            findings.link(db, id, d, "depends_on")
        end for
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ finding_id: id, key: f.key, status: "Proposed", depends_on: f.depends_on })
    end function

    ' Design §4.10's actions and the §5.2 status each leads to, and whether
    ' the action needs a reason. request_evidence sends a finding back to be
    ' researched (Proposed, so the next run may replace it); mark_uncertain
    ' holds it for review; return_to_stage makes it and what rests on it
    ' Stale. merge needs identity resolution (M7).
    function decisions()
        return [
            ["approve", "Approved Internally", false],
            ["approve_public", "Approved for Public Use", false],
            ["reject", "Rejected", true],
            ["postpone", "Postponed", false],
            ["withdraw", "Withdrawn", true],
            ["request_evidence", "Proposed", true],
            ["mark_uncertain", "Needs Review", true],
            ["return_to_stage", "Stale", true],
            ["merge", "", true]
        ]
    end function

    ' A person's decision on a finding: a `decision` row and the finding's
    ' new status, together or not at all, with the stale wave when the
    ' finding goes back to its stage. A reason is kept (§5.2); a withdrawn
    ' finding is final.
    function decide(db, finding_id, action, reason, by)
        target = ""
        known = false
        needs_reason = false
        names = []
        for each d in findings.decisions()
            names = append(names, d[0])
            if d[0] = action then
                known = true
                target = d[1]
                needs_reason = d[2]
            end if
        end for
        if not known then
            return result.invalid(["action is one of " + join(names, ", ")])
        end if
        if target = "" then
            return result.fail("unready", "'" + action + "' is not built yet")
        end if
        f = store.one(db, "select id, product_id, stage_no, status from finding where id = $1", [finding_id])
        if is_nothing(f) then
            return result.not_found("no finding " + string(finding_id))
        end if
        why = trim(string(reason))
        if needs_reason and why = "" then
            return result.invalid(["reason is required to " + action])
        end if
        if f.status = "Withdrawn" then
            return result.conflict("finding " + string(finding_id) + " is withdrawn")
        end if
        ' Asking for evidence on a Proposed finding, or doubting one already
        ' held for review, is still a decision worth keeping.
        if f.status = target and not contains(["request_evidence", "mark_uncertain"], action) then
            return result.conflict("finding " + string(finding_id) + " is already " + target)
        end if
        t = store.now_epoch()
        store.begin(db)
        on error goto next
        decision_id = store.insert_row(db, "insert into decision (product_id, subject_kind, subject_id, action, reason, prior_status, new_status, decided_by, decided_at) values ($1, 'finding', $2, $3, $4, $5, $6, $7, $8)",
            [f.product_id, finding_id, action, why, f.status, target, string(by), t])
        store.exec(db, "update finding set status = $1, status_reason = $2, updated_at = $3 where id = $4", [target, why if why != "" else nothing, t, finding_id])
        wave = { findings: [], stages: [] }
        if action = "return_to_stage" then
            told = "returned to stage " + string(f.stage_no) + " by " + string(by) + ": " + why
            store.exec(db, "update finding set stale_reason = $1 where id = $2", [told, finding_id])
            wave = stages.propagate(db, f.product_id, [finding_id], [f.stage_no], told, "decision", decision_id)
        end if
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ finding_id: finding_id, decision_id: decision_id, prior_status: f.status, status: target, stale_findings: wave.findings, stale_stages: wave.stages })
    end function

    ' ---- shaping stage output ---------------------------------------------------

    ' Stage 1's output into the flat item list. Every list of statements maps
    ' to a category; the summary, maturity and sufficiency are single items.
    function shape_stage1(output)
        items = []
        items = append(items, { key: "summary", category: "summary", kind: "inference", title: "Product summary", body: string(output.product_summary), confidence: 0.8, based_on: ["brief"] })
        for each pair in [["capabilities", "capability"], ["limitations", "limitation"], ["platforms_deployment", "platform"], ["operating_requirements", "operations"], ["pricing_constraints", "pricing_constraint"]]
            for each s in default(output[pair[0]], [])
                items = append(items, { key: string(s.key), category: pair[1], kind: string(s.kind), title: findings._title(s.statement), body: string(s.statement), confidence: number(s.confidence), based_on: s.based_on })
            end for
        end for
        m = output["maturity"]
        if is_record(m) then
            items = append(items, { key: string(m.key), category: "maturity", kind: string(m.kind), title: findings._title(m.statement), body: string(m.statement), confidence: number(m.confidence), based_on: m.based_on })
        end if
        for each a in default(output["known_alternatives"], [])
            items = append(items, { key: string(a.key), category: "known_alternative", kind: "fact", title: string(a.name) + " (" + string(a.relation) + ")", body: string(a.statement), confidence: 1, based_on: a.based_on })
        end for
        for each r in default(output["restrictions"], [])
            items = append(items, { key: string(r.key), category: "restriction", kind: string(r.kind), title: string(r.domain) + ": " + findings._title(r.statement), body: string(r.statement), confidence: 1, based_on: r.based_on })
        end for
        for each p in default(output["proof_available"], [])
            items = append(items, { key: string(p.key), category: "proof", kind: "fact", title: string(p.proof) + ": " + findings._title(p.statement), body: string(p.statement), confidence: 1, based_on: p.based_on })
        end for
        for each a in default(output["assumptions"], [])
            items = append(items, { key: string(a.key), category: "assumption", kind: "inference", title: findings._title(a.statement), body: string(a.statement), confidence: number(a.confidence), based_on: a.based_on })
        end for
        for each q in default(output["open_questions"], [])
            items = append(items, { key: string(q.key), category: "open_question", kind: "unknown", title: string(q.priority) + ": " + findings._title(q.question), body: string(q.question) + chr(10) + chr(10) + "Why it matters: " + string(q.why_it_matters), confidence: nothing, based_on: ["brief"] })
        end for
        return items
    end function

    ' The stage status a Stage 1 output earns: Blocked when research cannot
    ' start, Needs Review otherwise.
    function stage1_status(output)
        suff = output["sufficiency"]
        if is_record(suff) and string(default(suff["ready_for"], "")) = "none" then
            return "Blocked"
        end if
        return "Needs Review"
    end function

    function _title(statement)
        s = trim(string(statement))
        if len(s) <= 80 then
            return s
        end if
        return trim(mid(s, 0, 77)) + "..."
    end function

end library
