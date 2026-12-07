' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' runs -- stage runs as rows advanced by the event loop (design §6.5).
'
' THE RULE: no model call happens inside a request handler. `enqueue` inserts
' a stage_run and a job and returns at once; the pump in main.bas calls `tick`
' on a timer, which starts pending jobs, polls live ones and completes them.
' A record passed to a function is a copy, so `tick` RETURNS the updated
' table of live handles (G) for main to assign back.
library runs

    load store from "store.bas"
    load stages from "stages.bas"
    load contracts from "contracts.bas"
    load findings from "findings.bas"
    load providers from "providers.bas"
    load config from "config.bas"
    load result from "result.bas"

    ' ---- enqueue -----------------------------------------------------------

    ' Validate and queue a run. Answers { ok, outcome, message, run }.
    function enqueue(db, caller, product_id, stage_no, opts)
        product = store.one(db, "select id from product where id = $1", [product_id])
        if is_nothing(product) then
            return { ok: false, outcome: "not_found", message: "no product " + string(product_id), run: nothing }
        end if
        if is_nothing(stages.def(stage_no)) then
            return { ok: false, outcome: "invalid", message: "stage_no is 1 through 12", run: nothing }
        end if
        version = store.one(db, "select id, brief from product_version where product_id = $1 order by version_no desc limit 1", [product_id])
        cv = contracts.active(db, stage_no)
        if is_nothing(cv) then
            return { ok: false, outcome: "unready", message: "stage " + string(stage_no) + " has no active contract", run: nothing }
        end if
        key = string(default(opts["idempotency_key"], ""))
        if key != "" then
            same = store.one(db, "select id from stage_run where idempotency_key = $1", [key])
            if not is_nothing(same) then
                return { ok: true, outcome: "ok", message: "that run already exists", run: runs.get(db, same.id), existing: true }
            end if
        end if
        live = store.one(db, "select id from stage_run where product_id = $1 and stage_no = $2 and status in ('queued', 'running', 'validating')", [product_id, stage_no])
        if not is_nothing(live) then
            return { ok: false, outcome: "conflict", message: "run " + string(live.id) + " of stage " + string(stage_no) + " is still in progress", run: nothing }
        end if
        provider = string(default(opts["provider"], ""))
        if provider = "" then
            provider = config.provider_for(opts.cfg, cv.task_class)
        end if
        if not contains(providers.names(), provider) then
            return { ok: false, outcome: "invalid", message: "provider is one of " + join(providers.names(), ", "), run: nothing }
        end if
        budget = string(default(opts["budget_usd"], ""))
        if budget = "" then
            budget = config.budget_for(opts.cfg, cv.task_class)
        end if
        t = store.now_epoch()
        store.begin(db)
        on error goto next
        run_id = store.insert_row(db, "insert into stage_run (product_id, product_version_id, stage_no, contract_version_id, status, idempotency_key, inputs_hash, requested_by, via, provider, budget_usd, created_at) values ($1, $2, $3, $4, 'queued', $5, $6, $7, $8, $9, $10, $11)",
            [product_id, version.id, stage_no, cv.id, key if key != "" else nothing, hex_encode(sha256(string(version.brief))), string(caller.actor), string(caller.via), provider, budget, t])
        job_id = store.insert_row(db, "insert into job (kind, ref_id, state, next_at, created_at, updated_at) values ('stage_run', $1, 'pending', $2, $3, $4)", [run_id, t, t, t])
        stages.set_status(db, product_id, stage_no, "In Progress", run_id)
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return { ok: true, outcome: "ok", message: "", run: runs.get(db, run_id), existing: false }
    end function

    function get(db, run_id)
        r = store.one(db, "select id, product_id, product_version_id, stage_no, contract_version_id, status, idempotency_key, requested_by, via, provider, budget_usd, cost_usd, summary, error, created_at, started_at, finished_at from stage_run where id = $1", [run_id])
        if is_nothing(r) then
            return nothing
        end if
        r.finished = contains(["done", "failed", "cancelled"], r.status)
        r.model_runs = store.query(db, "select id, provider, model, attempt, status, tokens_input, tokens_output, cost_usd, external_ref, started_at, finished_at, error from model_run where stage_run_id = $1 order by id", [run_id])
        return r
    end function

    function recent(db, product_id, limit_rows)
        return store.query(db, "select id, stage_no, status, provider, requested_by, via, cost_usd, summary, created_at, finished_at from stage_run where product_id = $1 order by id desc limit $2", [product_id, limit_rows])
    end function

    ' ---- the pump ----------------------------------------------------------

    ' One turn of the pump. Starts pending jobs up to the concurrency limit,
    ' advances live ones, and answers the updated handle table.
    function tick(db, G, cfg)
        for each job in store.query(db, "select id, ref_id from job where state = 'running' and cancel_requested = 1")
            runs._cancel_now(db, job.id, job.ref_id, "cancelled while running")
        end for
        running = store.query(db, "select id from job where state = 'running'")
        room = cfg.concurrency - count(running)
        if room > 0 then
            pending = store.query(db, "select id, kind, ref_id, attempt, max_attempts from job where state = 'pending' and next_at <= $1 order by id limit $2", [store.now_epoch(), room])
            for each job in pending
                G = runs.start(db, G, cfg, job)
            end for
        end if
        return G
    end function

    ' Start one job on its provider. The mock answers at once.
    function start(db, G, cfg, job)
        run = runs.get(db, job.ref_id)
        cv = contracts.by_id(db, run.contract_version_id)
        t = store.now_epoch()
        store.exec(db, "update job set state = 'running', attempt = attempt + 1, locked_at = $1, updated_at = $2 where id = $3", [t, t, job.id])
        store.exec(db, "update stage_run set status = 'running', started_at = $1 where id = $2 and started_at is null", [t, run.id])
        version = store.one(db, "select brief from product_version where id = $1", [run.product_version_id])
        prompt = contracts.render(cv, { brief: string(version.brief), answers: "(none)" })
        model_run_id = store.insert_row(db, "insert into model_run (stage_run_id, job_id, provider, model, task_class, contract_version_id, attempt, request_json, status, started_at) values ($1, $2, $3, $4, $5, $6, $7, $8, 'running', $9)",
            [run.id, job.id, run.provider, runs._model_name(cfg, run.provider), cv.task_class, cv.id, job.attempt + 1, json_encode({ system: prompt, schema: decode(cv.output_schema_json) }), t])
        if run.provider = "mock" then
            a = providers.mock_answer(cfg, cv.key)
            if not a.ok then
                runs.fail(db, job.id, model_run_id, a.error)
                return G
            end if
            made = runs.complete(db, job.id, model_run_id, providers.mock_take(a.text))
            return G
        end if
        runs.fail(db, job.id, model_run_id, "provider '" + run.provider + "' is not wired yet (Phase B)")
        return G
    end function

    function _model_name(cfg, provider)
        if provider = "ollama" then
            return cfg.ollama_model
        end if
        if provider = "claude-code" then
            return cfg.claude_model if cfg.claude_model != "" else "default"
        end if
        return "mock"
    end function

    ' A provider's finished answer: parse, validate against the contract, and
    ' commit the findings. An output the contract refuses fails the job
    ' with the reasons stored (the corrective retry arrives in Phase B).
    function complete(db, job_id, model_run_id, taken)
        mr = store.one(db, "select id, stage_run_id, contract_version_id from model_run where id = $1", [model_run_id])
        run = runs.get(db, mr.stage_run_id)
        cv = contracts.by_id(db, mr.contract_version_id)
        t = store.now_epoch()
        store.exec(db, "update model_run set response_text = $1, status = 'done', cost_usd = $2, tokens_input = $3, tokens_output = $4, external_ref = $5, finished_at = $6 where id = $7",
            [taken.text, taken.cost_usd, taken.tokens_input, taken.tokens_output, taken.external_ref, t, model_run_id])
        d = try_decode(taken.text)
        if not d.ok then
            runs.fail(db, job_id, nothing, "the answer is not JSON: " + d.message)
            return nothing
        end if
        store.exec(db, "update stage_run set status = 'validating' where id = $1", [run.id])
        problems = contracts.validate_output(cv, d.value)
        if count(problems) > 0 then
            runs.fail(db, job_id, nothing, "the answer does not fit the contract: " + join(problems, "; "))
            return nothing
        end if
        items = findings.shape_stage1(d.value) if run.stage_no = 1 else []
        status = findings.stage1_status(d.value) if run.stage_no = 1 else "Needs Review"
        summary = string(default(d.value["product_summary"], ""))
        made = findings.commit_run_output(db, run, items, status, summary)
        store.exec(db, "update stage_run set cost_usd = $1 where id = $2", [taken.cost_usd, run.id])
        store.exec(db, "update job set state = 'done', updated_at = $1 where id = $2", [t, job_id])
        return made
    end function

    ' An http.events event: a transfer this engine started (Phase B wires
    ' ollama here). An event for a handle nobody here knows is ignored.
    function on_http(db, G, cfg, ev)
        return G
    end function

    ' ---- cancelling ----------------------------------------------------------

    ' A queued run ends now; a running one is flagged for the pump, which
    ' alone touches live children. Answers a result.
    function cancel(db, run_id)
        run = runs.get(db, run_id)
        if is_nothing(run) then
            return result.not_found("no run " + string(run_id))
        end if
        if run.finished then
            return result.conflict("run " + string(run_id) + " has already ended: " + run.status)
        end if
        job = store.one(db, "select id, state from job where kind = 'stage_run' and ref_id = $1", [run_id])
        if job.state = "pending" then
            runs._cancel_now(db, job.id, run_id, "cancelled before it started")
            return result.ok({ run_id: run_id, status: "cancelled", cancel_requested: false })
        end if
        store.exec(db, "update job set cancel_requested = 1, updated_at = $1 where id = $2", [store.now_epoch(), job.id])
        return result.ok({ run_id: run_id, status: run.status, cancel_requested: true })
    end function

    ' The job, its live model run and the stage run all end cancelled; the
    ' stage goes back to what its finished runs say.
    function _cancel_now(db, job_id, run_id, message)
        t = store.now_epoch()
        store.exec(db, "update model_run set status = 'cancelled', error = $1, finished_at = $2 where job_id = $3 and status = 'running'", [message, t, job_id])
        store.exec(db, "update job set state = 'cancelled', error = $1, updated_at = $2 where id = $3", [message, t, job_id])
        store.exec(db, "update stage_run set status = 'cancelled', error = $1, finished_at = $2 where id = $3", [message, t, run_id])
        run = store.one(db, "select product_id, stage_no from stage_run where id = $1", [run_id])
        done = store.one(db, "select id from stage_run where product_id = $1 and stage_no = $2 and status = 'done' order by id desc limit 1", [run.product_id, run.stage_no])
        stages.set_status(db, run.product_id, run.stage_no, "Needs Review" if not is_nothing(done) else "Not Started", run_id)
        return nothing
    end function

    ' A job that cannot go on: the model run (if any), the job and the stage
    ' run all say why, and the stage shows Failed.
    function fail(db, job_id, model_run_id, message)
        t = store.now_epoch()
        job = store.one(db, "select id, ref_id, attempt, max_attempts from job where id = $1", [job_id])
        if not is_nothing(model_run_id) then
            store.exec(db, "update model_run set status = 'failed', error = $1, finished_at = $2 where id = $3", [message, t, model_run_id])
        end if
        store.exec(db, "update job set state = 'failed', error = $1, updated_at = $2 where id = $3", [message, t, job_id])
        store.exec(db, "update stage_run set status = 'failed', error = $1, finished_at = $2 where id = $3", [message, t, job.ref_id])
        run = store.one(db, "select product_id, stage_no from stage_run where id = $1", [job.ref_id])
        stages.set_status(db, run.product_id, run.stage_no, "Failed", job.ref_id)
        return nothing
    end function

end library
