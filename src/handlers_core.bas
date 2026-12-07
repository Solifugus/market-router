' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' handlers_core -- the operations behind the catalog: products, versions,
' stages, runs, findings, health. Each takes (db, caller, input) and answers
' a result. Authorization and input typing happened in ops.call before this.
library handlers_core

    load store from "store.bas"
    load result from "result.bas"
    load stages from "stages.bas"
    load contracts from "contracts.bas"
    load findings from "findings.bas"
    load runs from "runs.bas"
    load config from "config.bas"

    function health_readiness(db, caller, input)
        cfg = config.build()
        counts = {}
        for each r in store.query(db, "select state, count(*) as n from job group by state order by state")
            counts[r.state] = number(r.n)
        end for
        contracts_active = number(store.one(db, "select count(*) as n from contract_version where status = 'active'").n)
        return result.ok({ schema_version: store.schema_version(db), code_version: store.code_version(), provider: cfg.provider, jobs: counts, active_contracts: contracts_active, settings_problem: cfg.problem })
    end function

    ' ---- products ----------------------------------------------------------

    function product_list(db, caller, input)
        rows = store.query(db, "select p.id, p.slug, p.name, p.created_at, (select max(version_no) from product_version v where v.product_id = p.id) as version_no, (select count(*) from stage_state s where s.product_id = p.id and s.status != 'Not Started') as stages_touched from product p where p.organization_id = $1 order by p.id", [number(default(caller["organization_id"], 1))])
        return result.ok({ products: rows })
    end function

    function product_get(db, caller, input)
        p = store.one(db, "select id, slug, name, created_at, created_by from product where id = $1", [input.product_id])
        if is_nothing(p) then
            return result.not_found("no product " + string(input.product_id))
        end if
        p.versions = store.query(db, "select id, version_no, label, status, approved_at, approved_by, created_at from product_version where product_id = $1 order by version_no", [p.id])
        p.brief = store.one(db, "select brief from product_version where product_id = $1 order by version_no desc limit 1", [p.id]).brief
        p.stages = stages.states(db, p.id)
        return result.ok(p)
    end function

    function product_create(db, caller, input)
        name = trim(string(input.name))
        brief = trim(string(input.brief))
        errors = []
        if name = "" then
            errors = append(errors, "name is required")
        end if
        if len(brief) < 20 then
            errors = append(errors, "brief is the creator's description, at least a sentence")
        end if
        if count(errors) > 0 then
            return result.invalid(errors)
        end if
        slug = handlers_core.slugify(name)
        if not is_nothing(store.one(db, "select id from product where slug = $1", [slug])) then
            return result.conflict("a product named '" + name + "' (" + slug + ") exists")
        end if
        t = store.now_epoch()
        store.begin(db)
        on error goto next
        product_id = store.insert_row(db, "insert into product (organization_id, slug, name, created_at, created_by) values ($1, $2, $3, $4, $5)", [number(default(caller["organization_id"], 1)), slug, name, t, string(caller.actor)])
        version_id = store.insert_row(db, "insert into product_version (product_id, version_no, label, brief, status, created_at) values ($1, 1, $2, $3, 'draft', $4)", [product_id, string(default(input["label"], "")), brief, t])
        stages.init_states(db, product_id)
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ product_id: product_id, product_version_id: version_id, slug: slug })
    end function

    ' A new draft version from a revised brief. An older draft nobody approved
    ' is superseded by it; the approved version stays approved until
    ' product_version.approve replaces it.
    function product_revise(db, caller, input)
        brief = trim(string(input.brief))
        if len(brief) < 20 then
            return result.invalid(["brief is the creator's description, at least a sentence"])
        end if
        latest = store.one(db, "select id, version_no, brief from product_version where product_id = $1 order by version_no desc limit 1", [input.product_id])
        if is_nothing(latest) then
            return result.not_found("no product " + string(input.product_id))
        end if
        if brief = latest.brief then
            return result.conflict("the brief is unchanged from version " + string(latest.version_no))
        end if
        version_no = number(latest.version_no) + 1
        t = store.now_epoch()
        store.begin(db)
        on error goto next
        superseded = store.query(db, "select id from product_version where product_id = $1 and status = 'draft'", [input.product_id])
        store.exec(db, "update product_version set status = 'superseded' where product_id = $1 and status = 'draft'", [input.product_id])
        version_id = store.insert_row(db, "insert into product_version (product_id, version_no, label, brief, status, created_at) values ($1, $2, $3, $4, 'draft', $5)", [input.product_id, version_no, string(default(input["label"], "")), brief, t])
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        ids = []
        for each s in superseded
            ids = append(ids, s.id)
        end for
        return result.ok({ product_id: input.product_id, product_version_id: version_id, version_no: version_no, superseded_drafts: ids })
    end function

    function slugify(name)
        s = lower(trim(string(name)))
        s = replace(s, regex("[^a-z0-9]+"), "-")
        while starts_with(s, "-")
            s = mid(s, 1, len(s))
        end while
        while ends_with(s, "-")
            s = mid(s, 0, len(s) - 1)
        end while
        if s = "" then
            s = "product"
        end if
        return s
    end function

    ' ---- stages and runs ----------------------------------------------------

    function stage_status(db, caller, input)
        st = stages.state(db, input.product_id, input.stage_no)
        if is_nothing(st) then
            return result.not_found("no product " + string(input.product_id) + " or no stage " + string(input.stage_no))
        end if
        d = stages.def(input.stage_no)
        st.key = d.key
        st.name = d.name
        cv = contracts.active(db, input.stage_no)
        st.contract_version_id = cv.id if not is_nothing(cv) else nothing
        st.contract_version_no = cv.version_no if not is_nothing(cv) else nothing
        st.last_run = runs.get(db, st.last_run_id) if not is_nothing(st.last_run_id) else nothing
        return result.ok(st)
    end function

    function stage_run(db, caller, input)
        cfg = config.build()
        opts = { cfg: cfg }
        for each k in ["idempotency_key", "provider", "budget_usd"]
            if has(input, k) and not is_nothing(input[k]) then
                opts[k] = input[k]
            end if
        end for
        r = runs.enqueue(db, caller, input.product_id, input.stage_no, opts)
        if not r.ok then
            return result.fail(r.outcome, r.message)
        end if
        return result.ok({ run_id: r.run.id, job_state: "pending", existing: r.existing, status: r.run.status })
    end function

    ' The run's error leaves as `failure`: the stdlib tools layer reads a
    ' tool's answer that carries a string `error` as a failed call, so a
    ' failed run would reach an MCP client as a refusal of run.status.
    function run_status(db, caller, input)
        r = runs.get(db, input.run_id)
        if is_nothing(r) then
            return result.not_found("no run " + string(input.run_id))
        end if
        r.failure = r.error
        return result.ok(remove_key(r, "error"))
    end function

    function run_cancel(db, caller, input)
        return runs.cancel(db, input.run_id)
    end function

    function run_list(db, caller, input)
        return result.ok({ runs: runs.recent(db, input.product_id, number(default(input["limit"], 50))) })
    end function

    ' ---- findings --------------------------------------------------------------

    function finding_list(db, caller, input)
        if is_nothing(store.one(db, "select id from product where id = $1", [input.product_id])) then
            return result.not_found("no product " + string(input.product_id))
        end if
        status = default(input["status"], nothing)
        if not is_nothing(status) and not contains(findings.statuses(), status) then
            return result.invalid(["status is one of " + join(findings.statuses(), ", ")])
        end if
        kind = default(input["kind"], nothing)
        if not is_nothing(kind) and not contains(findings.kinds(), kind) then
            return result.invalid(["kind is one of " + join(findings.kinds(), ", ")])
        end if
        rows = findings.search(db, input.product_id, default(input["stage_no"], nothing), status, kind)
        return result.ok({ findings: rows })
    end function

    function finding_get(db, caller, input)
        f = findings.get(db, input.finding_id)
        if is_nothing(f) then
            return result.not_found("no finding " + string(input.finding_id))
        end if
        return result.ok(f)
    end function

    function contract_get(db, caller, input)
        if is_nothing(stages.def(input.stage_no)) then
            return result.invalid(["stage_no is 1 through 12"])
        end if
        active = contracts.active(db, input.stage_no)
        return result.ok({ stage_no: input.stage_no, active: active, versions: contracts.versions(db, input.stage_no) })
    end function

end library
