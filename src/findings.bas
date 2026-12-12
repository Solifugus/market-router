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
    load identity from "identity.bas"
    load audit from "audit.bas"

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
            store.exec(db, "delete from evidence where finding_id = $1", [existing.id])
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
        return store.insert_row(db, "insert into evidence (product_id, finding_id, model_run_id, relation, url, title, publisher, source_type, tier, retrieved_at, excerpt, credibility, public_use_ok, content_hash, created_at) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)",
            [run.product_id, finding_id, default(ev["model_run_id"], nothing), string(default(ev["relation"], "supports")), string(ev.url), string(ev.title), default(ev["publisher"], nothing), string(ev.source_type), number(ev.tier), number(default(ev["retrieved_at"], store.now_epoch())), default(ev["excerpt"], nothing), default(ev["credibility"], nothing), 0,
             hex_encode(sha256(string(ev.url) + chr(10) + string(default(ev["excerpt"], "")))), store.now_epoch()])
    end function

    ' A run's output is the stage's current proposal: an earlier run's
    ' finding in this stage that this run did not reproduce, and that no
    ' person has proposed or decided on, is withdrawn as superseded. Keys are
    ' the model's to choose, so without this a rerun piles up beside the
    ' last. The caller holds the transaction.
    function retire_unreproduced(db, run)
        for each f in store.query(db, "select f.id from finding f where f.product_id = $1 and f.stage_no = $2 and f.stage_run_id != $3 and f.created_by like 'run:%' and f.status in ('Proposed', 'Stale') and not exists (select 1 from decision d where d.subject_kind = 'finding' and d.subject_id = f.id)", [run.product_id, run.stage_no, run.id])
            store.exec(db, "update finding set status = 'Withdrawn', status_reason = $1, updated_at = $2 where id = $3", ["superseded by run " + string(run.id), store.now_epoch(), f.id])
        end for
        return nothing
    end function

    ' A typed side-table row for a finding (Phase D): `side` is
    ' { table, fields }, replaced whole when the finding is.
    function _side(db, run, finding_id, side)
        if not contains(["audience", "alternative", "channel", "opportunity", "experiment"], side.table) then
            error { message: "no side table '" + string(side.table) + "'", source: "findings", code: 65 }
        end if
        cols = ["finding_id", "product_id"]
        params = [finding_id, run.product_id]
        sets = []
        for each k in keys(side.fields)
            cols = append(cols, k)
            params = append(params, side.fields[k])
            sets = append(sets, k + " = excluded." + k)
        end for
        marks = []
        for i = 1 to count(params)
            marks = append(marks, "$" + string(i))
        end for
        store.exec(db, "insert into " + side.table + " (" + join(cols, ", ") + ") values (" + join(marks, ", ") + ") on conflict (finding_id) do update set " + join(sets, ", "), params)
        return nothing
    end function

    function link(db, from_id, to_id, relation)
        store.exec(db, "insert into finding_link (from_id, to_id, relation) values ($1, $2, $3) on conflict (from_id, to_id, relation) do nothing", [from_id, to_id, relation])
        return nothing
    end function

    ' A validated stage output into rows, in one transaction. `items` is the
    ' flat list the stage's shaper produced: { key, category, kind, title,
    ' body, confidence, based_on, evidence, side }, its `evidence` already
    ' vetted by the source policy; `refused` lists the citations it refused.
    ' An item resting on the brief gets a creator evidence row; each
    ' finding:<id> it rests on becomes a depends_on link. Answers
    ' { findings, evidence, status }.
    function commit_run_output(db, run, items, stage_status, summary, refused = nothing)
        store.begin(db)
        on error goto next
        made = 0
        ev_count = 0
        held = 0
        for each raw in items
            res = findings._resolve(db, run, raw)
            if res.skip then
                store.exec(db, "insert into finding_suppressed (stage_run_id, finding_key, matched_finding_id, reason, at) values ($1, $2, $3, $4, $5)", [run.id, raw.key, res.matched, res.reason, store.now_epoch()])
                held = held + 1
                continue
            end if
            item = res.item
            fid = findings.upsert(db, run, item)
            made = made + 1
            if not is_nothing(res.link) then
                findings.link(db, fid, res.link.to, res.link.relation)
            end if
            if res.resurfaced != "" then
                x = audit.emit(db, "finding.resurfaced", "finding", fid, { product_id: run.product_id, stage_no: run.stage_no, key: item.key, rejected: res.matched, reason: res.resurfaced })
            end if
            from_creator = false
            for each b in item.based_on
                if string(b) = "brief" or starts_with(string(b), "answer:") then
                    from_creator = true
                end if
            end for
            if from_creator then
                eid = findings.add_evidence(db, run, fid, { url: "mr://product_version/" + string(run.product_version_id), title: "Creator's brief, product version " + string(run.product_version_id), source_type: "creator", tier: 0, excerpt: join(item.based_on, ", ") })
                ev_count = ev_count + 1
            end if
            for each ev in default(item["evidence"], [])
                eid = findings.add_evidence(db, run, fid, ev)
                ev_count = ev_count + 1
            end for
            for each b in item.based_on
                if starts_with(string(b), "finding:") then
                    findings.link(db, fid, number(mid(string(b), 8, len(string(b)))), "depends_on")
                end if
            end for
            if is_record(item["side"]) then
                findings._side(db, run, fid, item.side)
            end if
            ' What an experiment tests, and the finding a monitoring item
            ' supports or contradicts.
            for each b in default(item["tests"], [])
                if starts_with(string(b), "finding:") then
                    store.exec(db, "insert into experiment_test (experiment_id, finding_id) values ($1, $2) on conflict (experiment_id, finding_id) do nothing", [fid, number(mid(string(b), 8, len(string(b))))])
                end if
            end for
            for each l in default(item["links"], [])
                if starts_with(string(l.ref), "finding:") then
                    findings.link(db, fid, number(mid(string(l.ref), 8, len(string(l.ref)))), l.relation)
                end if
            end for
        end for
        findings.retire_unreproduced(db, run)
        if held > 0 then
            summary = summary + "; " + string(held) + " held back as already known"
        end if
        t = store.now_epoch()
        for each r in default(refused, [])
            store.exec(db, "insert into citation_refused (stage_run_id, finding_key, url, host, tier, reason, at) values ($1, $2, $3, $4, $5, $6, $7)", [run.id, r.key, r.url, r.host, r.tier, r.reason, t])
        end for
        store.exec(db, "update stage_run set status = 'done', summary = $1, finished_at = $2 where id = $3", [summary, t, run.id])
        stages.set_status(db, run.product_id, run.stage_no, stage_status, run.id)
        event_id = audit.emit(db, "stage.needs_review" if stage_status = "Needs Review" else "stage.blocked", "stage_run", run.id, { product_id: run.product_id, stage_no: run.stage_no, findings: made })
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return { findings: made, evidence: ev_count, status: stage_status, suppressed: held }
    end function

    ' ---- what is already known ---------------------------------------------------

    ' Where an item stands against what the product already holds. By key
    ' first; an opportunity also by identity (domain, then name). A match a
    ' person rejected holds the item back unless something it rests on has
    ' changed since, which is then said (design §5.2). An opportunity matching
    ' a different one is folded into the run's own Proposed row, or linked
    ' `duplicates` beside a decided one for a person to merge. Answers
    ' { item, skip, reason, matched, link, resurfaced }.
    function _resolve(db, run, item)
        out = { item: item, skip: false, reason: "", matched: 0, link: nothing, resurfaced: "" }
        ' An open question another stage already asked, word for word once
        ' case and punctuation are set aside, is not asked twice.
        if item.category = "open_question" then
            q = findings.question_key(item.body)
            for each o in store.query(db, "select id, stage_no, body from finding where product_id = $1 and category = 'open_question' and stage_no != $2 and status != 'Withdrawn' order by id", [run.product_id, run.stage_no])
                if findings.question_key(o.body) = q then
                    out.skip = true
                    out.matched = o.id
                    out.reason = "already asked by stage " + string(o.stage_no) + " as finding:" + string(o.id)
                    return out
                end if
            end for
        end if
        merged = store.one(db, "select id, status_reason from finding where product_id = $1 and stage_no = $2 and key = $3 and status = 'Withdrawn' and status_reason like 'merged into %' order by id desc limit 1", [run.product_id, run.stage_no, item.key])
        if not is_nothing(merged) then
            out.skip = true
            out.matched = merged.id
            out.reason = "a person " + merged.status_reason
            return out
        end if
        m = store.one(db, "select id, key, status, created_by, stage_run_id from finding where product_id = $1 and stage_no = $2 and key = $3 and status != 'Withdrawn' order by id desc limit 1", [run.product_id, run.stage_no, item.key])
        by_identity = false
        side = item["side"]
        if is_nothing(m) and is_record(side) and side.table = "opportunity" then
            m = findings._same_organization(db, run.product_id, side.fields.domain_key, side.fields.name_key)
            by_identity = not is_nothing(m)
        end if
        if is_nothing(m) then
            return out
        end if
        out.matched = m.id
        if m.status = "Rejected" then
            changes = findings._changed_since_rejection(db, run, m.id, item.based_on)
            if count(changes) = 0 then
                rej = store.one(db, "select reason, decided_by from decision where subject_kind = 'finding' and subject_id = $1 and action = 'reject' order by id desc limit 1", [m.id])
                out.skip = true
                out.reason = "rejected by " + string(rej.decided_by) + " (" + string(rej.reason) + "); nothing it rests on has changed"
                return out
            end if
            out.resurfaced = join(changes, "; ")
            item.body = "Resurfaced after a rejection: " + out.resurfaced + chr(10) + chr(10) + item.body
            if by_identity then
                out.link = { to: m.id, relation: "supersedes" }
            end if
            out.item = item
            return out
        end if
        if by_identity then
            if m.stage_run_id != run.id and m.status = "Proposed" and starts_with(m.created_by, "run:") then
                item.key = m.key
                out.item = item
            else
                out.link = { to: m.id, relation: "duplicates" }
            end if
        end if
        return out
    end function

    ' An open question's comparable form: its first line, lower case, words
    ' only.
    function question_key(body)
        q = lower(split(string(body), chr(10))[0])
        q = replace(q, regex("[^a-z0-9]+"), " ")
        return trim(q)
    end function

    ' The opportunity already known as this organization: same domain when
    ' there is one, else same name key; merged and withdrawn ones excepted.
    function _same_organization(db, product_id, domain_key, name_key)
        if domain_key != "" then
            m = store.one(db, "select f.id, f.key, f.status, f.created_by, f.stage_run_id from opportunity o inner join finding f on f.id = o.finding_id where o.product_id = $1 and o.domain_key = $2 and f.status != 'Withdrawn' order by f.id desc limit 1", [product_id, domain_key])
            if not is_nothing(m) then
                return m
            end if
        end if
        if name_key = "" then
            return nothing
        end if
        return store.one(db, "select f.id, f.key, f.status, f.created_by, f.stage_run_id from opportunity o inner join finding f on f.id = o.finding_id where o.product_id = $1 and o.name_key = $2 and f.status != 'Withdrawn' order by f.id desc limit 1", [product_id, name_key])
    end function

    ' The opportunities nearest a vector, nearest first, as { finding_id, d }
    ' (cosine distance). The neighbours are found over the embedding table
    ' alone, where its HNSW index is used, and joined after (findings.md).
    function near_opportunities(db, product_id, v, k)
        return store.query(db, "select n.finding_id, n.d from (select finding_id, e <=> $1 as d from opportunity_embedding order by e <=> $1 limit $2) n inner join opportunity o on o.finding_id = n.finding_id where o.product_id = $3 order by n.d", [v, k, product_id])
    end function

    ' What a finding rests on, as content hashes: each depends_on finding's
    ' title and body, and the brief when it rests on the creator's word.
    function basis(db, finding_id)
        out = []
        for each l in store.query(db, "select f.id, f.title, f.body from finding_link l inner join finding f on f.id = l.to_id where l.from_id = $1 and l.relation = 'depends_on'", [finding_id])
            out = append(out, { kind: "finding", ref_id: l.id, hash: hex_encode(sha256(l.title + chr(10) + l.body)) })
        end for
        mine = store.one(db, "select f.product_id, v.brief from finding f inner join product_version v on v.id = f.product_version_id where f.id = $1", [finding_id])
        creator = store.one(db, "select count(*) as n from evidence where finding_id = $1 and source_type = 'creator'", [finding_id])
        if number(creator.n) > 0 then
            out = append(out, { kind: "brief", ref_id: mine.product_id, hash: hex_encode(sha256(mine.brief)) })
        end if
        return out
    end function

    ' What has changed, in words, between a rejection's snapshot and what a
    ' new item rests on now. Empty means nothing has.
    function _changed_since_rejection(db, run, rejected_id, based_on)
        rej = store.one(db, "select id, decided_at from decision where subject_kind = 'finding' and subject_id = $1 and action = 'reject' order by id desc limit 1", [rejected_id])
        if is_nothing(rej) then
            return []
        end if
        snap = store.query(db, "select kind, ref_id, body_hash from rejection_basis where decision_id = $1", [rej.id])
        changes = []
        for each b in based_on
            text = string(b)
            if text = "brief" or starts_with(text, "answer:") then
                now_brief = store.one(db, "select version_no, brief from product_version where id = $1", [run.product_version_id])
                was = nothing
                for each r in snap
                    if r.kind = "brief" then
                        was = r.body_hash
                    end if
                end for
                if not is_nothing(was) and was != hex_encode(sha256(now_brief.brief)) and not contains(changes, "the brief changed (version " + string(now_brief.version_no) + ")") then
                    changes = append(changes, "the brief changed (version " + string(now_brief.version_no) + ")")
                end if
            else if starts_with(text, "finding:") then
                id = number(mid(text, 8, len(text)))
                f = store.one(db, "select id, title, body, created_at from finding where id = $1", [id])
                if not is_nothing(f) then
                    was = nothing
                    for each r in snap
                        if r.kind = "finding" and r.ref_id = id then
                            was = r.body_hash
                        end if
                    end for
                    if is_nothing(was) then
                        if f.created_at > rej.decided_at then
                            changes = append(changes, "it now rests on " + text + ", which is new since the rejection")
                        end if
                    else if was != hex_encode(sha256(f.title + chr(10) + f.body)) then
                        changes = append(changes, text + " has changed since the rejection")
                    end if
                end if
            end if
        end for
        return changes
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
    ' Stale; merge folds it into another finding (`into`) and withdraws it.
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
            ["merge", "Withdrawn", true]
        ]
    end function

    ' A person's decision on a finding: a `decision` row and the finding's
    ' new status, together or not at all, with the stale wave when the
    ' finding goes back to its stage. A reason is kept (§5.2); a withdrawn
    ' finding is final.
    function decide(db, finding_id, action, reason, by, into = 0)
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
        f = store.one(db, "select id, product_id, stage_no, status, category from finding where id = $1", [finding_id])
        if is_nothing(f) then
            return result.not_found("no finding " + string(finding_id))
        end if
        if action = "merge" then
            dest = store.one(db, "select id, product_id, status, category from finding where id = $1", [into])
            if into = 0 or is_nothing(dest) then
                return result.invalid(["into names the finding to merge into"])
            end if
            if dest.id = f.id or dest.product_id != f.product_id or dest.category != f.category then
                return result.invalid(["into is another finding of the same product and category"])
            end if
            if dest.status = "Withdrawn" or dest.status = "Rejected" then
                return result.conflict("finding " + string(into) + " is " + dest.status + "; merge into a live finding")
            end if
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
        if action = "reject" then
            for each b in findings.basis(db, finding_id)
                store.exec(db, "insert into rejection_basis (decision_id, kind, ref_id, body_hash) values ($1, $2, $3, $4) on conflict (decision_id, kind, ref_id) do nothing", [decision_id, b.kind, b.ref_id, b.hash])
            end for
        end if
        if action = "merge" then
            findings._merge(db, finding_id, into, why)
        end if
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

    ' Fold a finding into another: its evidence and links move to the target,
    ' what rested on it rests on the target, and an opportunity records where
    ' it went. The caller holds the transaction.
    function _merge(db, finding_id, into, why)
        store.exec(db, "update finding set status_reason = $1 where id = $2", ["merged into finding " + string(into) + (": " + why if why != "" else ""), finding_id])
        store.exec(db, "update evidence set finding_id = $1 where finding_id = $2", [into, finding_id])
        for each l in store.query(db, "select to_id, relation from finding_link where from_id = $1 and to_id != $2", [finding_id, into])
            findings.link(db, into, l.to_id, l.relation)
        end for
        for each l in store.query(db, "select from_id, relation from finding_link where to_id = $1 and from_id != $2", [finding_id, into])
            findings.link(db, l.from_id, into, l.relation)
        end for
        findings.link(db, finding_id, into, "duplicates")
        store.exec(db, "update opportunity set merged_into = $1 where finding_id = $2", [into, finding_id])
        return nothing
    end function

    ' ---- what a stage is given ---------------------------------------------------

    ' The findings a stage rests on: the live findings of every stage
    ' upstream of it over stage_dependency, one line each, and the rejected
    ' ones with their reasons; the stage's own findings a person rejected
    ' join `rejected`, and those approved or postponed are `decided`, so a
    ' rerun looks past them. Answers { text, rejected, decided, ids, keys } where
    ' `keys` maps a finding's key to its id (the mock's fixtures use it).
    function upstream(db, product_id, stage_no)
        above = []
        frontier = [stage_no]
        while count(frontier) > 0
            here = take_first(frontier)
            for each e in store.query(db, "select from_no from stage_dependency where to_no = $1", [here])
                if not contains(above, e.from_no) then
                    above = append(above, e.from_no)
                    frontier = append(frontier, e.from_no)
                end if
            end for
        end while
        lines = []
        rejected = []
        ids = []
        known = {}
        decided = []
        for each f in store.query(db, "select f.id, f.stage_no, s.name as stage_name, f.kind, f.status, f.status_reason, f.category, f.key, f.title, f.body from finding f inner join stage s on s.no = f.stage_no where f.product_id = $1 order by f.stage_no, f.category, f.id", [product_id])
            if f.stage_no = stage_no and f.category != "open_question" then
                ' The stage's own earlier findings a person decided: shown so a
                ' rerun looks for new ones, never citable (no finding: id).
                if f.status = "Rejected" then
                    rejected = append(rejected, "#" + string(f.id) + " [stage " + string(f.stage_no) + " · " + f.category + "] " + f.title + " -- rejected: " + string(default(f.status_reason, "")))
                else if contains(["Approved Internally", "Approved for Public Use", "Postponed"], f.status) then
                    decided = append(decided, "#" + string(f.id) + " [" + f.status + " · " + f.category + "] " + f.title)
                end if
            else if contains(above, f.stage_no) then
                line = "finding:" + string(f.id) + " (key " + f.key + ") [stage " + string(f.stage_no) + " " + f.stage_name + " · " + f.kind + " · " + f.status + " · " + f.category + "] " + replace(f.body, chr(10), " ")
                if f.status = "Rejected" then
                    rejected = append(rejected, line + " -- rejected: " + string(default(f.status_reason, "")))
                else if contains(["Proposed", "Evidence Collected", "Needs Review", "Approved Internally", "Approved for Public Use"], f.status) then
                    lines = append(lines, line)
                    ids = append(ids, f.id)
                    known[f.key] = f.id
                end if
            end if
        end for
        return { text: join(lines, chr(10)) if count(lines) > 0 else "(none)", rejected: join(rejected, chr(10)) if count(rejected) > 0 else "(none)",
                 decided: join(decided, chr(10)) if count(decided) > 0 else "(none)", ids: ids, keys: known }
    end function

    ' What has happened since the analysis, for Monitoring and Learning
    ' (design §4.12): WorkSplicer outcomes, concluded experiments, stale
    ' stages, and cited sources older than `stale_days`. "(none)" when
    ' nothing has.
    function signals(db, product_id, stale_days = 90)
        lines = []
        for each o in store.query(db, "select o.finding_id, o.outcome, o.summary, o.occurred_on, f.title from opportunity_outcome o inner join finding f on f.id = o.finding_id where f.product_id = $1 order by o.id", [product_id])
            lines = append(lines, "WorkSplicer outcome on finding:" + string(o.finding_id) + " (" + o.title + "), " + o.occurred_on + ": " + replace(o.outcome, "_", " ") + (": " + o.summary if o.summary != "" else ""))
        end for
        for each x in store.query(db, "select x.finding_id, x.hypothesis, x.result, x.result_summary, x.concluded_on from experiment x where x.product_id = $1 and x.status = 'Concluded' order by x.concluded_on, x.finding_id", [product_id])
            tested = []
            for each t in store.query(db, "select finding_id from experiment_test where experiment_id = $1 order by finding_id", [x.finding_id])
                tested = append(tested, "finding:" + string(t.finding_id))
            end for
            lines = append(lines, "Experiment finding:" + string(x.finding_id) + " (" + x.hypothesis + ") concluded " + x.concluded_on + ": " + x.result + (": " + string(x.result_summary) if string(default(x.result_summary, "")) != "" else "") + (" Tested " + join(tested, ", ") + "." if count(tested) > 0 else ""))
        end for
        for each st in store.query(db, "select stage_no, stale_reason from stage_state where product_id = $1 and status = 'Stale' order by stage_no", [product_id])
            lines = append(lines, "Stage " + string(st.stage_no) + " is stale: " + string(default(st.stale_reason, "")))
        end for
        cutoff = store.now_epoch() - stale_days * 86400
        old = store.one(db, "select count(*) as n, min(e.retrieved_at) as oldest from evidence e inner join finding f on f.id = e.finding_id where f.product_id = $1 and e.source_type = 'web' and f.status != 'Withdrawn' and e.retrieved_at < $2", [product_id, cutoff])
        if number(old.n) > 0 then
            lines = append(lines, string(old.n) + " cited web sources are older than " + string(stale_days) + " days; the oldest was retrieved " + left(string(from_epoch(old.oldest)), 10) + ".")
        end if
        return join(lines, chr(10)) if count(lines) > 0 else "(none)"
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

    ' Any stage's output into the flat item list, its stage status and the
    ' run's summary line.
    function shape(stage_no, output)
        if stage_no = 1 then
            return findings.shape_stage1(output)
        end if
        items = []
        if stage_no = 2 then
            for each v in output.value_hypotheses
                items = findings._add(items, v, "value_hypothesis", v.feature + " → " + findings._title(v.outcome), [v.statement, "Feature: " + v.feature, "Benefit: " + v.benefit, "Outcome: " + v.outcome, "Matters to: " + v.segment_hint], [], nothing)
            end for
            for each j in output.jobs_to_be_done
                items = findings._add(items, j, "job", findings._title(j.job), [j.statement], [], nothing)
            end for
            for each tr in output.trigger_events
                items = findings._add(items, tr, "trigger", findings._title(tr.trigger), [tr.statement], [], nothing)
            end for
        else if stage_no = 3 then
            for each a in output.audiences
                side = { table: "audience", fields: { market_type: a.market_type, user_role: a.user, buyer_role: a.buyer, beneficiary: a.beneficiary, influencer: a.influencer, urgency_trigger: a.urgency_trigger, likely_objection: a.likely_objection, willingness: a.willingness } }
                items = findings._add(items, a, "audience", a.name + " (" + a.market_type + ")", [a.statement, "User: " + a.user, "Buyer: " + a.buyer, "Beneficiary: " + a.beneficiary, "Influencer: " + a.influencer, "Urgency: " + a.urgency_trigger, "Objection: " + a.likely_objection, "Willingness: " + a.willingness], [], side)
            end for
        else if stage_no = 4 then
            for each g in output.signals
                items = findings._add(items, g, "signal", g.direction + ", " + replace(g.signal_type, "_", " ") + ": " + findings._title(g.statement), [g.statement], [g.audience], nothing)
            end for
            for each r in output.rankings
                items = findings._add(items, r, "ranking", "#" + string(r.rank) + ": " + findings._title(r.statement), [r.statement], [r.audience], nothing)
            end for
        else if stage_no = 5 then
            for each a in output.alternatives
                side = { table: "alternative", fields: { name: a.name, alt_type: a.alt_type, vendor: a.vendor, pricing_note: a.pricing_note, jobs_covered: a.jobs_covered, gaps: a.gaps } }
                items = findings._add(items, a, "alternative", a.name + " (" + replace(a.alt_type, "_", " ") + ")", [a.statement, "Covers: " + a.jobs_covered, "Gaps: " + a.gaps, "Pricing: " + a.pricing_note, "Complaints: " + a.complaints], [], side)
            end for
        else if stage_no = 6 then
            for each p in output.selling_points
                items = findings._add(items, p, "selling_point", findings._title(p.statement), [p.statement, "Standing: " + p.standing], p.audiences, nothing)
            end for
            for each l in output.limitations
                items = findings._add(items, l, "limitation", findings._title(l.statement), [l.statement], [], nothing)
            end for
            for each p in output.priority_segments
                items = findings._add(items, p, "priority_segment", p.priority + ": " + findings._title(p.statement), [p.statement], [p.audience], nothing)
            end for
            for each x in output.excluded_segments
                items = findings._add(items, x, "excluded_segment", "excluded: " + findings._title(x.statement), [x.statement], [x.audience], nothing)
            end for
            items = findings._add(items, output.positioning, "positioning", findings._title(output.positioning.statement), [output.positioning.statement], [], nothing)
            for each c in output.product_changes
                items = findings._add(items, c, "product_change", findings._title(c.statement), [c.statement], [], nothing)
            end for
            rec = output.recommendation
            items = findings._add(items, rec, "recommendation", "Recommendation: " + replace(rec.choice, "_", " "), [rec.statement], [], nothing)
        else if stage_no = 7 then
            for each c in output.channels
                side = { table: "channel", fields: { name: c.name, channel_class: c.channel_class, causal_path: c.causal_path, scores_json: json_encode(c.scores) } }
                scored = []
                for each k in keys(c.scores)
                    scored = append(scored, replace(k, "_", " ") + " " + string(c.scores[k]))
                end for
                items = findings._add(items, c, "channel", c.name + " (" + replace(c.channel_class, "_", " ") + ")", [c.statement, "Causal path: " + c.causal_path, "Scores (1-5): " + join(scored, ", ")], c.audiences, side)
            end for
        else if stage_no = 8 then
            for each p in output.plans
                items = findings._add(items, p, "commercial_plan", p.name + " (" + join([replace(p.deployment, "_", " "), p.licensing, replace(p.entry, "_", " "), replace(p.acquisition, "_", " ")], ", ") + ")",
                    [p.statement, "Plan key: " + string(p.key), "Pricing: " + p.pricing, "Support and upgrade: " + p.support_and_upgrade, "Assumptions: " + p.assumptions, "Adoption friction: " + p.adoption_friction, "Cost: " + p.cost, "Revenue potential: " + p.revenue_potential, "Risks: " + p.risks], p.audiences, nothing)
            end for
            for each u in output.unit_economics
                items = findings._add(items, u, "unit_assumption", findings._title(u.statement), [u.statement, "Plan: " + u.plan], [], nothing)
            end for
            t = output.free_tier
            items = findings._add(items, t, "free_tier", "Free tier: " + replace(t.verdict, "_", " "),
                [t.statement, "Discoverability: " + t.discoverability, "Referral potential: " + t.referral_potential, "Upgrade triggers: " + t.upgrade_triggers, "Support cost: " + t.support_cost, "Infrastructure cost: " + t.infrastructure_cost, "Satisfies the entire need: " + t.satisfies_entire_need], [], nothing)
            rec = output.recommendation
            named = rec.plan
            for each p in output.plans
                if p.key = rec.plan then
                    named = p.name
                end if
            end for
            choice = { adopt: "Adopt", pilot_first: "Pilot first", delay: "Delay" }[rec.choice]
            items = findings._add(items, rec, "commercial_recommendation", choice + ": " + named, [rec.statement, "Plan: " + rec.plan], [], nothing)
        else if stage_no = 9 then
            for each o in output.opportunities
                via = string(o.channel)
                refs = o.audiences
                if starts_with(via, "finding:") then
                    refs = append(refs, via)
                end if
                side = { table: "opportunity", fields: { name: o.name, opp_type: o.opp_type, organization: o.organization, domain_key: identity.domain_key(o.domain), name_key: identity.name_key(o.organization if trim(o.organization) != "" else o.name),
                         channel_finding_id: number(mid(via, 8, len(via))) if starts_with(via, "finding:") else nothing, likely_action: o.likely_action, timing: o.timing, effort: o.effort, cost_estimate: o.cost_estimate, contact_roles: o.contact_roles } }
                items = findings._add(items, o, "opportunity", o.name + " (" + replace(o.opp_type, "_", " ") + ")",
                    [o.statement, "Organization: " + o.organization + (" <" + o.domain + ">" if trim(o.domain) != "" else ""), "Why it fits: " + o.fit_rationale, "Likely action: " + o.likely_action, "Timing: " + o.timing, "Effort: " + o.effort + "; cost: " + o.cost_estimate, "Approach: " + o.contact_roles], refs, side)
            end for
        else if stage_no = 11 then
            for each x in output.experiments
                side = { table: "experiment", fields: { hypothesis: x.hypothesis, target: x.target, intervention: x.intervention, success_measure: x.success_measure, failure_measure: x.failure_measure,
                         duration: x.duration, cost_ceiling: x.cost_ceiling, minimum_sample: x.minimum_sample, stopping_conditions: x.stopping_conditions, responsible_role: x.responsible_role, downstream_decisions: x.downstream_decisions } }
                items = findings._add(items, x, "experiment", findings._title(x.hypothesis),
                    [x.statement, "Hypothesis: " + x.hypothesis, "Tests: " + join(x.tests, ", "), "Target: " + x.target, "Intervention: " + x.intervention, "Success: " + x.success_measure, "Failure: " + x.failure_measure,
                     "Duration: " + x.duration + "; cost ceiling: " + x.cost_ceiling + "; minimum sample: " + x.minimum_sample, "Stop when: " + x.stopping_conditions, "Responsible: " + x.responsible_role, "Decisions it changes: " + x.downstream_decisions], x.tests, side)
                items[count(items) - 1].tests = x.tests
            end for
        else if stage_no = 12 then
            for each c in output.assumption_changes
                items = findings._add(items, c, "assumption_change", c.direction + ": " + findings._title(c.statement), [c.statement, "Challenges: " + c.challenges], [c.challenges], nothing)
                items[count(items) - 1].links = [{ ref: c.challenges, relation: "supports" if c.direction = "strengthened" else "contradicts" }]
            end for
            for each c in output.comparisons
                items = findings._add(items, c, "comparison", c.verdict + ": " + findings._title(c.statement), [c.statement, "Prediction: " + c.prediction, "Actual: " + c.actual], [c.prediction], nothing)
                if c.verdict != "unclear" then
                    items[count(items) - 1].links = [{ ref: c.prediction, relation: "supports" if c.verdict = "held" else "contradicts" }]
                end if
            end for
            for each a in output.next_actions
                items = findings._add(items, a, "next_action", replace(a.action, "_", " ") + (" " + string(a.stage_no) if a.action = "rerun_stage" else "") + ": " + findings._title(a.statement), [a.statement], [], nothing)
            end for
        end if
        for each q in default(output["open_questions"], [])
            items = append(items, { key: string(q.key), category: "open_question", kind: "unknown", title: string(q.priority) + ": " + findings._title(q.question), body: string(q.question) + chr(10) + chr(10) + "Why it matters: " + string(q.why_it_matters), confidence: nothing, based_on: ["brief"], evidence: [], cites: [], side: nothing })
        end for
        return items
    end function

    ' One item: the statement's own fields, more lines for the body, and
    ' audience references folded into what it rests on, so the stale wave
    ' reaches it through them. `cites` is what the model cited, still to be
    ' vetted by the run engine.
    function _add(items, s, category, title, lines, refs, side)
        based = []
        for each b in s.based_on
            if not contains(based, b) then
                based = append(based, b)
            end if
        end for
        for each b in refs
            if not contains(based, b) then
                based = append(based, b)
            end if
        end for
        return append(items, { key: string(s.key), category: category, kind: string(s.kind), title: title, body: join(lines, chr(10)),
                               confidence: number(s.confidence), based_on: based, evidence: [], cites: default(s["evidence"], []), side: side })
    end function

    function status_for(stage_no, output)
        if stage_no = 1 then
            return findings.stage1_status(output)
        end if
        return "Needs Review"
    end function

    ' The run's one-line summary: Stage 1's product summary, otherwise what
    ' was found, by category.
    function summary_for(stage_no, output, items)
        if stage_no = 1 then
            return string(default(output["product_summary"], ""))
        end if
        counts = {}
        order = []
        for each i in items
            if not has(counts, i.category) then
                order = append(order, i.category)
                counts[i.category] = 0
            end if
            counts[i.category] = counts[i.category] + 1
        end for
        parts = []
        for each c in order
            parts = append(parts, string(counts[c]) + " " + replace(c, "_", " "))
        end for
        return join(parts, ", ")
    end function

end library
