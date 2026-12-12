' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' handlers_review -- what a person adds and decides: approving a product
' version, proposing a finding, deciding one (design §4.10, §7.3), and
' concluding an experiment (§4.11), and setting the strategic configuration
' (§9): organization defaults and a product's goals and constraints. Each takes
' (db, caller, input) and answers a result; ops.call has already checked
' the caller and typed the input.
library handlers_review

    load store from "store.bas"
    load result from "result.bas"
    load audit from "audit.bas"
    load stages from "stages.bas"
    load findings from "findings.bas"
    load handlers_core from "handlers_core.bas"
    load strategy from "strategy.bas"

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

    function _org(caller)
        return number(default(caller["organization_id"], 1))
    end function

    ' The strategic configuration: the organization's defaults, and with a
    ' product_id its goals over them, field by field.
    function strategy_get(db, caller, input)
        pid = number(default(input["product_id"], 0))
        if pid != 0 and is_nothing(store.one(db, "select id from product where id = $1", [pid])) then
            return result.not_found("no product " + string(pid))
        end if
        e = strategy.effective(db, handlers_review._org(caller), pid)
        return result.ok({ organization: e.organization, product: e.product, effective: e.effective, ref: e.ref, text: e.text })
    end function

    function _strategy_set(db, caller, product_id, values, what)
        bad = strategy.problems(values)
        if count(bad) > 0 then
            return result.invalid(bad)
        end if
        store.begin(db)
        on error goto next
        saved = strategy.save(db, handlers_review._org(caller), product_id, values, string(caller.actor))
        if saved.changed then
            ev = audit.emit(db, "strategy.changed", "product" if product_id != 0 else "organization", product_id if product_id != 0 else handlers_review._org(caller), { level: what, version_no: saved.version_no, fields: keys(values) })
        end if
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        eff = strategy.effective(db, handlers_review._org(caller), product_id)
        return result.ok({ level: what, version_no: saved.version_no, changed: saved.changed, ref: eff.ref, effective: eff.effective })
    end function

    function strategy_set_defaults(db, caller, input)
        return handlers_review._strategy_set(db, caller, 0, input.values, "organization")
    end function

    function strategy_set_goals(db, caller, input)
        if is_nothing(store.one(db, "select id from product where id = $1", [input.product_id])) then
            return result.not_found("no product " + string(input.product_id))
        end if
        return handlers_review._strategy_set(db, caller, input.product_id, input.values, "product")
    end function

    ' The experiments of a product, each with what it tests and, once
    ' concluded, its result.
    function experiment_list(db, caller, input)
        out = []
        for each x in store.query(db, "select x.finding_id, f.status as finding_status, f.title, x.hypothesis, x.target, x.intervention, x.success_measure, x.failure_measure, x.duration, x.cost_ceiling, x.minimum_sample, x.stopping_conditions, x.responsible_role, x.downstream_decisions, x.status, x.result, x.result_summary, x.concluded_on, x.concluded_by from experiment x inner join finding f on f.id = x.finding_id where x.product_id = $1 and f.status != 'Withdrawn' order by x.finding_id", [input.product_id])
            tests = []
            for each t in store.query(db, "select finding_id from experiment_test where experiment_id = $1 order by finding_id", [x.finding_id])
                tests = append(tests, t.finding_id)
            end for
            x.tests = tests
            out = append(out, x)
        end for
        return result.ok({ experiments: out })
    end function

    ' A person records how an approved experiment came out. A supported or
    ' refuted result becomes evidence on every finding it tested (supports or
    ' contradicts), which Monitoring and Learning reads; inconclusive is kept
    ' without evidence. Concluded once.
    function experiment_conclude(db, caller, input)
        x = store.one(db, "select x.finding_id, x.product_id, x.hypothesis, x.status, f.status as finding_status from experiment x inner join finding f on f.id = x.finding_id where x.finding_id = $1", [input.finding_id])
        if is_nothing(x) then
            return result.not_found("no experiment " + string(input.finding_id))
        end if
        if not contains(["Approved Internally", "Approved for Public Use"], x.finding_status) then
            return result.conflict("experiment " + string(x.finding_id) + " is " + x.finding_status + "; only an approved experiment is concluded")
        end if
        if x.status = "Concluded" then
            return result.conflict("experiment " + string(x.finding_id) + " is already concluded")
        end if
        if not contains(["supported", "refuted", "inconclusive"], input.result) then
            return result.invalid(["result is supported, refuted or inconclusive"])
        end if
        summary = trim(string(default(input["summary"], "")))
        if summary = "" then
            return result.invalid(["summary says what was observed"])
        end if
        on_day = trim(string(default(input["occurred_on"], "")))
        if on_day != "" and is_unknown(match(on_day, "^[0-9]{4}-[0-9]{2}-[0-9]{2}$")) then
            return result.invalid(["occurred_on is a date, YYYY-MM-DD"])
        end if
        t = store.now_epoch()
        if on_day = "" then
            on_day = left(string(from_epoch(t)), 10)
        end if
        relation = { supported: "supports", refuted: "contradicts", inconclusive: "" }[input.result]
        tested = []
        store.begin(db)
        on error goto next
        store.exec(db, "update experiment set status = 'Concluded', result = $1, result_summary = $2, concluded_on = $3, concluded_by = $4 where finding_id = $5", [input.result, summary, on_day, string(caller.actor), x.finding_id])
        for each tf in store.query(db, "select finding_id from experiment_test where experiment_id = $1 order by finding_id", [x.finding_id])
            tested = append(tested, tf.finding_id)
            if relation != "" then
                eid = store.insert_row(db, "insert into evidence (product_id, finding_id, relation, url, title, source_type, tier, retrieved_at, excerpt, public_use_ok, content_hash, created_at) values ($1, $2, $3, $4, $5, 'experiment', 0, $6, $7, 0, $8, $9)",
                    [x.product_id, tf.finding_id, relation, "mr://experiment/" + string(x.finding_id), "Experiment " + string(x.finding_id) + ": " + input.result + " (" + on_day + ")", t, left(summary, 500), hex_encode(sha256(string(x.finding_id) + input.result + summary)), t])
            end if
        end for
        ev = audit.emit(db, "experiment.completed", "finding", x.finding_id, { product_id: x.product_id, result: input.result, tested: tested })
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ finding_id: x.finding_id, result: input.result, concluded_on: on_day, evidence_on: tested if relation != "" else [] })
    end function

end library
