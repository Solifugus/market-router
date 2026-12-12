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
    load research from "research.bas"
    load strategy from "strategy.bas"
    load http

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
        ' A contract's tools (web research) run only inside Claude Code.
        tools = decode(cv.tools_json)
        if count(tools) > 0 and not contains(["claude-code", "mock"], provider) then
            return { ok: false, outcome: "invalid", message: "stage " + string(stage_no) + "'s contract uses " + join(tools, ", ") + ", which only claude-code provides; " + provider + " cannot run it", run: nothing }
        end if
        budget = string(default(opts["budget_usd"], ""))
        if budget = "" then
            ' The settings' budget for the class, never above the contract's own ceiling.
            budget = config.budget_for(opts.cfg, cv.task_class)
            if number(cv.max_cost_usd) < number(budget) then
                budget = cv.max_cost_usd
            end if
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
        r = store.one(db, "select id, product_id, product_version_id, stage_no, contract_version_id, status, idempotency_key, requested_by, via, provider, budget_usd, cost_usd, summary, error, strategy_ref, created_at, started_at, finished_at from stage_run where id = $1", [run_id])
        if is_nothing(r) then
            return nothing
        end if
        r.finished = contains(["done", "failed", "cancelled"], r.status)
        r.model_runs = store.query(db, "select id, provider, model, attempt, status, turns, tokens_input, tokens_output, cost_usd, external_ref, started_at, finished_at, error from model_run where stage_run_id = $1 order by id", [run_id])
        return r
    end function

    function recent(db, product_id, limit_rows)
        return store.query(db, "select id, stage_no, status, provider, requested_by, via, cost_usd, summary, created_at, finished_at from stage_run where product_id = $1 order by id desc limit $2", [product_id, limit_rows])
    end function

    ' ---- the pump ----------------------------------------------------------
    '
    ' G holds what only this process can touch: G.children (claude-code
    ' children, by job id) and G.http (ollama, anthropic and openai transfers, by handle id), each
    ' { job_id, model_run_id, started, ... }. Rows say everything else.

    ' One turn of the pump: honour cancels, poll children, time out what has
    ' run too long, recover jobs whose handle this process does not hold,
    ' then start pending jobs up to the concurrency limit.
    function tick(db, G, cfg)
        for each job in store.query(db, "select id, ref_id from job where state = 'running' and cancel_requested = 1")
            G = runs._drop_live(G, job.id)
            runs._cancel_now(db, job.id, job.ref_id, "cancelled while running")
        end for
        G = runs._poll_children(db, G, cfg)
        G = runs._expire_transfers(db, G, cfg)
        held = runs._held_jobs(G)
        for each job in store.query(db, "select id from job where state = 'running'")
            if not contains(held, job.id) then
                mr = store.one(db, "select id from model_run where job_id = $1 and status = 'running' order by id desc limit 1", [job.id])
                runs.settle(db, cfg, job.id, mr.id if not is_nothing(mr) else nothing, providers.refused("the service stopped while this attempt ran", true))
            end if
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

    ' Stage 12's answer when there are no signals: no change, one wait.
    function nothing_happened()
        return { assumption_changes: [], comparisons: [], open_questions: [],
                 next_actions: [{ key: "wait-for-signals", statement: "Nothing has happened since the analysis: no WorkSplicer outcomes, experiment results, stale stages or aged sources. Wait for one before changing any assumption.",
                                  kind: "inference", confidence: 1, based_on: ["brief"], action: "wait", stage_no: 12 }] }
    end function

    ' Start one attempt of a job on its provider. The mock answers at once;
    ' a claude-code child and an ollama transfer are left in G for the pump.
    function start(db, G, cfg, job)
        run = runs.get(db, job.ref_id)
        cv = contracts.by_id(db, run.contract_version_id)
        t = store.now_epoch()
        attempt = job.attempt + 1
        store.exec(db, "update job set state = 'running', attempt = $1, locked_at = $2, updated_at = $3 where id = $4", [attempt, t, t, job.id])
        store.exec(db, "update stage_run set status = 'running', started_at = $1 where id = $2 and started_at is null", [t, run.id])
        store.exec(db, "update stage_run set status = 'running' where id = $1", [run.id])
        version = store.one(db, "select brief from product_version where id = $1", [run.product_version_id])
        given = findings.upstream(db, run.product_id, run.stage_no)
        sig = findings.signals(db, run.product_id)
        org = store.one(db, "select organization_id from product where id = $1", [run.product_id])
        strat = strategy.effective(db, org.organization_id, run.product_id)
        store.exec(db, "update stage_run set strategy_ref = $1 where id = $2", [strat.ref, run.id])
        p = providers.prompt(cv, { brief: string(version.brief), answers: "(none)", findings: given.text, rejected: given.rejected, decided: given.decided, signals: sig, strategy: strat.text, today: left(string(now()), 10) })
        p.finding_ids = given.ids
        ' Monitoring with nothing to monitor has one answer; no model is asked.
        if run.stage_no = 12 and sig = "(none)" then
            model_run_id = store.insert_row(db, "insert into model_run (stage_run_id, job_id, provider, model, task_class, contract_version_id, attempt, request_json, status, started_at) values ($1, $2, $3, 'none', $4, $5, $6, $7, 'running', $8)",
                [run.id, job.id, run.provider, cv.task_class, cv.id, attempt, json_encode(p), t])
            taken = providers.mock_take(json_encode(runs.nothing_happened()))
            taken.model = "none"
            runs.settle(db, cfg, job.id, model_run_id, taken)
            return G
        end if
        refused = store.one(db, "select error from model_run where job_id = $1 and status = 'failed' order by id desc limit 1", [job.id])
        if not is_nothing(refused) and runs.correctable(string(refused.error)) then
            p = providers.corrected(p, string(refused.error))
        end if
        model = config.model_for(cfg, run.provider, cv.task_class)
        model_run_id = store.insert_row(db, "insert into model_run (stage_run_id, job_id, provider, model, task_class, contract_version_id, attempt, request_json, status, started_at) values ($1, $2, $3, $4, $5, $6, $7, $8, 'running', $9)",
            [run.id, job.id, run.provider, model, cv.task_class, cv.id, attempt, json_encode(p), t])
        if run.provider = "mock" then
            a = providers.mock_answer(cfg, cv.key)
            taken = providers.mock_take(providers.mock_fill(a.text, given.keys)) if a.ok else providers.refused(a.error, false)
            runs.settle(db, cfg, job.id, model_run_id, taken)
            return G
        end if
        if run.provider = "claude-code" then
            left_usd = number(run.budget_usd) - runs.spent(db, run.id)
            if left_usd <= 0 then
                runs.settle(db, cfg, job.id, model_run_id, providers.refused("the run's budget of $" + run.budget_usd + " is spent", false))
                return G
            end if
            spec = providers.claude_spec(cfg, cv, p, model, string(round(left_usd, 4)))
            on error goto next
            child = process.start({ command: spec.command, args: spec.args, env: spec.env, stdin: "pipe" })
            n = child.write(p.user)
            closed = child.close_stdin()
            e = error
            on error stop
            if e then
                runs.settle(db, cfg, job.id, model_run_id, providers.refused("claude could not be started: " + e.message, false))
                return G
            end if
            G.children[string(job.id)] = { child: child, job_id: job.id, model_run_id: model_run_id, started: monotonic(), out: [], err: [] }
            return G
        end if
        if contains(providers.over_http(), run.provider) then
            key = "" if providers.key_var(run.provider) = "" else trim(string(default(env(providers.key_var(run.provider)), "")))
            why = providers.unready(cfg, run.provider, model, key)
            if why = "" and number(run.budget_usd) - runs.spent(db, run.id) <= 0 then
                why = "the run's budget of $" + run.budget_usd + " is spent"
            end if
            if why != "" then
                runs.settle(db, cfg, job.id, model_run_id, providers.refused(why, false))
                return G
            end if
            on error goto next
            h = http.start(providers.http_request(cfg, run.provider, model, p, key))
            e = error
            on error stop
            if e then
                runs.settle(db, cfg, job.id, model_run_id, providers.refused(run.provider + " could not be reached: " + e.message, true))
                return G
            end if
            store.exec(db, "update model_run set external_ref = $1 where id = $2", ["http:" + string(h.id), model_run_id])
            G.http[string(h.id)] = { handle: h, job_id: job.id, model_run_id: model_run_id, provider: run.provider, model: model, started: monotonic(), body: [] }
            return G
        end if
        runs.settle(db, cfg, job.id, model_run_id, providers.refused("no provider '" + run.provider + "'", false))
        return G
    end function

    ' Read what every child has printed; settle the ones that have exited
    ' and stop the ones past the run timeout.
    function _poll_children(db, G, cfg)
        for each key in keys(G.children)
            c = G.children[key]
            got = c.child.read()
            c.out = append(c.out, got.stdout)
            c.err = append(c.err, got.stderr)
            st = c.child.poll()
            if not st.running then
                got = c.child.read()
                c.out = append(c.out, got.stdout)
                c.err = append(c.err, got.stderr)
                G.children = remove_key(G.children, key)
                runs.settle(db, cfg, c.job_id, c.model_run_id, providers.claude_take(join(c.out, ""), join(c.err, ""), st.exit_code))
            else if monotonic() - c.started > cfg.run_timeout then
                stopped = process.stop(c.child, { force_after: 2 })
                G.children = remove_key(G.children, key)
                runs.settle(db, cfg, c.job_id, c.model_run_id, providers.refused("timed out after " + string(cfg.run_timeout) + " s", false))
            else
                G.children[key] = c
            end if
        end for
        return G
    end function

    function _expire_transfers(db, G, cfg)
        for each key in keys(G.http)
            x = G.http[key]
            if monotonic() - x.started > cfg.run_timeout then
                stopped = http.stop(x.handle)
                G.http = remove_key(G.http, key)
                runs.settle(db, cfg, x.job_id, x.model_run_id, providers.refused("timed out after " + string(cfg.run_timeout) + " s", false))
            end if
        end for
        return G
    end function

    ' An http.events event: a transfer this engine started. An event for a
    ' handle nobody here knows is ignored.
    function on_http(db, G, cfg, ev)
        key = string(ev.id)
        x = G.http[key]
        if not is_record(x) then
            return G
        end if
        x.body = append(x.body, http.read(ev.handle).body)
        if ev.kind != "done" then
            G.http[key] = x
            return G
        end if
        st = ev.handle.poll()
        released = ev.handle.release()
        G.http = remove_key(G.http, key)
        runs.settle(db, cfg, x.job_id, x.model_run_id, providers.http_take(cfg, x.provider, x.model, st, join(x.body, "")))
        return G
    end function

    ' The job ids this process holds a live child or transfer for.
    function _held_jobs(G)
        out = []
        for each key in keys(G.children)
            out = append(out, G.children[key].job_id)
        end for
        for each key in keys(G.http)
            out = append(out, G.http[key].job_id)
        end for
        return out
    end function

    ' Stop and forget whatever this process runs for a job.
    function _drop_live(G, job_id)
        for each key in keys(G.children)
            if G.children[key].job_id = job_id then
                stopped = process.stop(G.children[key].child, { force_after: 2 })
                G.children = remove_key(G.children, key)
            end if
        end for
        for each key in keys(G.http)
            if G.http[key].job_id = job_id then
                stopped = http.stop(G.http[key].handle)
                G.http = remove_key(G.http, key)
            end if
        end for
        return G
    end function

    ' ---- settling an attempt -----------------------------------------------

    ' Every finding id an answer cites, anywhere in it, as "finding:<id>".
    function finding_refs(value)
        out = []
        if is_string(value) then
            if starts_with(value, "finding:") then
                n = number(mid(value, 8, len(value)))
                out = append(out, n)
            end if
        else if is_array(value) then
            for each v in value
                out = concat(out, runs.finding_refs(v))
            end for
        else if is_record(value) then
            for each k in keys(value)
                out = concat(out, runs.finding_refs(value[k]))
            end for
        end if
        return out
    end function

    ' The refusals the model can fix by being told: an answer that is not
    ' JSON or does not fit the contract. Every such message starts so.
    function correctable(message)
        return starts_with(message, "the answer is not JSON") or starts_with(message, "the answer does not fit the contract")
    end function

    ' What an attempt came to. A good answer that fits the contract becomes
    ' findings; anything else is a failed attempt, retried or final.
    function settle(db, cfg, job_id, model_run_id, taken)
        if not taken.ok then
            runs._attempt_failed(db, cfg, job_id, model_run_id, taken.error, taken.retryable, taken)
            return nothing
        end if
        d = try_decode(taken.text)
        if not d.ok then
            runs._attempt_failed(db, cfg, job_id, model_run_id, "the answer is not JSON: " + d.message, true, taken)
            return nothing
        end if
        mr = store.one(db, "select stage_run_id, contract_version_id, request_json from model_run where id = $1", [model_run_id])
        run = runs.get(db, mr.stage_run_id)
        cv = contracts.by_id(db, mr.contract_version_id)
        problems = contracts.validate_output(cv, d.value)
        given = default(decode(mr.request_json)["finding_ids"], [])
        for each ref in runs.finding_refs(d.value)
            if not contains(given, ref) then
                problems = append(problems, "finding:" + string(ref) + " is not one of the findings given")
            end if
        end for
        if count(problems) > 0 then
            runs._attempt_failed(db, cfg, job_id, model_run_id, "the answer does not fit the contract: " + join(problems, "; "), true, taken)
            return nothing
        end if
        ' Citations pass the source policy; a fact left with none fails.
        items = findings.shape(run.stage_no, d.value)
        refused = []
        bare = []
        at = store.now_epoch()
        for each item, i in items
            v = research.vet(default(item["cites"], []), cfg, at)
            for each ev, j in v.kept
                ev.model_run_id = model_run_id
                v.kept[j] = ev
            end for
            item.evidence = v.kept
            items[i] = item
            for each r in v.refused
                r.key = item.key
                refused = append(refused, r)
            end for
            if item.kind = "fact" and count(default(item["cites"], [])) > 0 and count(v.kept) = 0 then
                bare = append(bare, item.key)
            end if
        end for
        if count(bare) > 0 then
            why = []
            for each r in refused
                why = append(why, r.url + " (" + r.reason + ")")
            end for
            runs._attempt_failed(db, cfg, job_id, model_run_id, "the answer does not fit the contract: facts left with no citation the source policy allows: " + join(bare, ", ") + "; refused: " + join(why, "; "), true, taken)
            return nothing
        end if
        runs._record_attempt(db, model_run_id, "done", "", taken)
        store.exec(db, "update stage_run set status = 'validating' where id = $1", [run.id])
        made = findings.commit_run_output(db, run, items, findings.status_for(run.stage_no, d.value), findings.summary_for(run.stage_no, d.value, items), refused)
        store.exec(db, "update stage_run set cost_usd = $1 where id = $2", [runs._spent_text(db, run.id), run.id])
        store.exec(db, "update job set state = 'done', error = null, updated_at = $1 where id = $2", [store.now_epoch(), job_id])
        return nothing
    end function

    ' A failed attempt: another after a backoff while attempts remain and the
    ' failure is one another try could fix, otherwise the run fails.
    function _attempt_failed(db, cfg, job_id, model_run_id, message, retryable, taken)
        if not is_nothing(model_run_id) then
            runs._record_attempt(db, model_run_id, "failed", message, taken)
        end if
        job = store.one(db, "select id, ref_id, attempt, max_attempts, cancel_requested from job where id = $1", [job_id])
        store.exec(db, "update stage_run set cost_usd = $1 where id = $2", [runs._spent_text(db, job.ref_id), job.ref_id])
        if retryable and job.attempt < job.max_attempts and number(job.cancel_requested) = 0 then
            wait_s = round(cfg.retry_backoff * pow(2, job.attempt - 1))
            t = store.now_epoch()
            store.exec(db, "update job set state = 'pending', next_at = $1, error = $2, updated_at = $3 where id = $4", [t + wait_s, message, t, job_id])
            return nothing
        end if
        runs.fail(db, job_id, nothing, message)
        return nothing
    end function

    ' The model_run row an attempt leaves: its answer, usage, cost and model.
    function _record_attempt(db, model_run_id, status, message, taken)
        store.exec(db, "update model_run set status = $1, error = $2, response_text = $3, cost_usd = $4, tokens_input = $5, tokens_output = $6, tokens_cache_read = $7, tokens_cache_write = $8, finished_at = $9 where id = $10",
            [status, message if message != "" else nothing, taken.text if taken.text != "" else nothing, taken.cost_usd, taken.tokens_input, taken.tokens_output, taken.tokens_cache_read, taken.tokens_cache_write, store.now_epoch(), model_run_id])
        if not is_nothing(taken.turns) then
            store.exec(db, "update model_run set turns = $1 where id = $2", [taken.turns, model_run_id])
        end if
        if taken.model != "" then
            store.exec(db, "update model_run set model = $1 where id = $2", [taken.model, model_run_id])
        end if
        if taken.external_ref != "" then
            store.exec(db, "update model_run set external_ref = $1 where id = $2", [taken.external_ref, model_run_id])
        end if
        return nothing
    end function

    ' What a run's attempts have cost, in USD. An unpriced attempt adds
    ' nothing: a cost is never estimated.
    function spent(db, run_id)
        total = 0
        for each r in store.query(db, "select cost_usd from model_run where stage_run_id = $1 and cost_usd is not null", [run_id])
            total = total + number(r.cost_usd)
        end for
        return total
    end function

    ' The same as text for the stage_run row, or nothing when no attempt
    ' was priced.
    function _spent_text(db, run_id)
        priced = store.one(db, "select count(*) as n from model_run where stage_run_id = $1 and cost_usd is not null", [run_id])
        if number(priced.n) = 0 then
            return nothing
        end if
        return string(round(runs.spent(db, run_id), 6))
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
    ' stage goes back to Stale if it was, else to what its finished runs say.
    function _cancel_now(db, job_id, run_id, message)
        t = store.now_epoch()
        store.exec(db, "update model_run set status = 'cancelled', error = $1, finished_at = $2 where job_id = $3 and status = 'running'", [message, t, job_id])
        store.exec(db, "update job set state = 'cancelled', error = $1, updated_at = $2 where id = $3", [message, t, job_id])
        store.exec(db, "update stage_run set status = 'cancelled', error = $1, finished_at = $2 where id = $3", [message, t, run_id])
        run = store.one(db, "select product_id, stage_no from stage_run where id = $1", [run_id])
        done = store.one(db, "select id from stage_run where product_id = $1 and stage_no = $2 and status = 'done' order by id desc limit 1", [run.product_id, run.stage_no])
        st = stages.state(db, run.product_id, run.stage_no)
        if not is_nothing(st.stale_reason) then
            stages.set_status(db, run.product_id, run.stage_no, "Stale", run_id)
        else
            stages.set_status(db, run.product_id, run.stage_no, "Needs Review" if not is_nothing(done) else "Not Started", run_id)
        end if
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
