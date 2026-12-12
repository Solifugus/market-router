' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' ops -- every operation Market Router performs, as one catalog.
'
' The GUI, MCP, the CLI and the tests all reach the application through
' `ops.call`, so each operation has exactly one authorization check, one
' definition of its inputs, one audit record, and means the same thing to
' every surface. Design §10.1 rests on this; docs/ops.md is generated from it.
'
' A CALLER is who is asking, made here from what the database vouches for:
'   { kind, name, actor, role, via, client }
' kind is person, machine or system; role is one of the ladder below; via is
' mcp, cli or gui; client names the MCP client when there is one. Nothing a
' client sends names a role.
'
' Named `ops` because the stdlib owns `tools`, which `load mcp` brings in.
library ops

    load store from "store.bas"
    load result from "result.bas"
    load audit from "audit.bas"
    load config from "config.bas"
    load handlers_core from "handlers_core.bas"
    load handlers_review from "handlers_review.bas"
    load handlers_admin from "handlers_admin.bas"
    load handlers_output from "handlers_output.bas"

    ' ---- permissions ---------------------------------------------------------

    ' The ladder: a role holds its own permission and every one below.
    function ladder()
        return ["view", "analyze", "review", "administer"]
    end function

    function role_permission(role)
        if role = "viewer" then
            return "view"
        else if role = "analyst" then
            return "analyze"
        else if role = "reviewer" then
            return "review"
        else if role = "administrator" then
            return "administer"
        end if
        return ""
    end function

    function may(caller, perm)
        held = ops.role_permission(string(default(caller["role"], "")))
        if held = "" then
            return false
        end if
        return find(ops.ladder(), held) >= find(ops.ladder(), perm)
    end function

    ' ---- callers --------------------------------------------------------------

    ' The program itself, from the command line: an administrator.
    function system_caller(via)
        return { kind: "system", name: "system", actor: "system", role: "administrator", via: string(via), client: "", organization_id: 1 }
    end function

    ' The actor a bearer token stands for, or nothing.
    function caller_for_token(db, presented, via)
        token = trim(string(default(presented, "")))
        if token = "" then
            return nothing
        end if
        row = store.one(db, "select id, organization_id, kind, name, role, enabled from actor where token_hash = $1", [hex_encode(sha256(token))])
        if is_nothing(row) or number(row.enabled) != 1 then
            return nothing
        end if
        return { kind: string(row.kind), name: string(row.name), actor: string(row.name), role: string(row.role), via: string(via), client: "", actor_id: row.id, organization_id: row.organization_id }
    end function

    ' The bearer token of an HTTP request, or "".
    function bearer_of(req)
        hdrs = default(req["headers"], {})
        auth = string(default(hdrs["authorization"], ""))
        if lower(mid(auth, 0, 7)) != "bearer " then
            return ""
        end if
        return trim(mid(auth, 7, len(auth)))
    end function

    function http_caller(req)
        presented = ops.bearer_of(req)
        if presented = "" then
            return nothing
        end if
        db = store.connect(config.build())
        c = ops.caller_for_token(db, presented, "mcp")
        store.close(db)
        return c
    end function

    ' Make (or keep) the local administrator token: a 0600 file in the state
    ' directory whose SHA-256 the `actor` row holds. Answers whether it was made.
    function ensure_token(db, cfg)
        f{file} = cfg.token_path
        if exists(f) then
            token = trim(read(f))
            if not is_nothing(store.one(db, "select id from actor where token_hash = $1", [hex_encode(sha256(token))])) then
                return false
            end if
        else
            token = secure_token(43)
            write(f, token + chr(10))
            r = process.run({ command: "chmod", args: ["600", cfg.token_path] })
        end if
        store.exec(db, "insert into organization (id, name, created_at) values (1, 'default', $1) on conflict (id) do nothing", [store.now_epoch()])
        store.exec(db, "insert into actor (organization_id, kind, name, role, token_hash, enabled, created_at) values (1, 'machine', 'local-administrator', 'administrator', $1, 1, $2) on conflict (name) do update set token_hash = excluded.token_hash", [hex_encode(sha256(token)), store.now_epoch()])
        return true
    end function

    ' ---- the catalog ---------------------------------------------------------

    ' `perm` is the least permission the operation needs; `input` lists
    ' [field, type, required] with types integer, number, text, record and
    ' integers (a list of whole numbers); a read's `output` lists [field,
    ' type, required] of its answer, a field that may be empty not required;
    ' `class` is design §10.2's: read, command, integration, event.
    function catalog()
        return [
            { name: "health.readiness", perm: "view", class: "read", handler: handlers_core.health_readiness, input: [],
              output: [["schema_version", "number", true], ["code_version", "number", true], ["provider", "string", true], ["jobs", "record", true], ["active_contracts", "number", true], ["settings_problem", "string", true]],
              summary: "Whether the database is open and migrated, which provider is configured, and what is queued or running." },
            { name: "product.list", perm: "view", class: "read", handler: handlers_core.product_list, input: [],
              output: [["products", "array", true]],
              summary: "Every product, with its latest version number and how many stages have been touched." },
            { name: "product.get", perm: "view", class: "read", handler: handlers_core.product_get, input: [["product_id", "integer", true]],
              output: [["id", "number", true], ["slug", "string", true], ["name", "string", true], ["created_at", "number", true], ["created_by", "string", true], ["versions", "array", true], ["stages", "array", true], ["brief", "string", true]],
              summary: "One product: its versions, its latest brief and the state of each of the twelve stages." },
            { name: "product.create", perm: "analyze", class: "command", handler: handlers_core.product_create, input: [["name", "text", true], ["brief", "text", true], ["label", "text", false]],
              summary: "Create a product from a name and the creator's brief. Version 1 is a draft; every stage starts Not Started." },
            { name: "stage.status", perm: "view", class: "read", handler: handlers_core.stage_status, input: [["product_id", "integer", true], ["stage_no", "integer", true]],
              output: [["product_id", "number", true], ["stage_no", "number", true], ["key", "string", true], ["name", "string", true], ["status", "string", true], ["stale_reason", "string", false], ["stale_source_kind", "string", false], ["stale_source_id", "number", false], ["last_run_id", "number", false], ["last_run", "record", false], ["contract_version_id", "number", false], ["contract_version_no", "number", false], ["updated_at", "number", true]],
              summary: "One stage of one product: status, stale reason, active contract version and last run." },
            { name: "stage.run", perm: "analyze", class: "command", handler: handlers_core.stage_run, input: [["product_id", "integer", true], ["stage_no", "integer", true], ["idempotency_key", "text", false], ["provider", "text", false], ["budget_usd", "text", false]],
              summary: "Queue a run of a stage against its active contract. Returns at once with the run id; poll run.status." },
            { name: "run.status", perm: "view", class: "read", handler: handlers_core.run_status, input: [["run_id", "integer", true]],
              output: [["id", "number", true], ["product_id", "number", true], ["product_version_id", "number", true], ["stage_no", "number", true], ["contract_version_id", "number", true], ["status", "string", true], ["finished", "boolean", true], ["idempotency_key", "string", false], ["requested_by", "string", true], ["via", "string", true], ["provider", "string", true], ["budget_usd", "string", true], ["cost_usd", "string", false], ["summary", "string", false], ["failure", "string", false], ["strategy_ref", "string", false], ["created_at", "number", true], ["started_at", "number", false], ["finished_at", "number", false], ["model_runs", "array", true]],
              summary: "A run's status, provider, cost and model attempts; finished is true once it has ended, and failure says why it failed." },
            { name: "run.list", perm: "view", class: "read", handler: handlers_core.run_list, input: [["product_id", "integer", true], ["limit", "integer", false]],
              output: [["runs", "array", true]],
              summary: "The most recent runs of a product." },
            { name: "finding.list", perm: "view", class: "read", handler: handlers_core.finding_list, input: [["product_id", "integer", true], ["stage_no", "integer", false], ["status", "text", false], ["kind", "text", false]],
              output: [["findings", "array", true]],
              summary: "A product's findings, optionally one stage, status or kind, each with its evidence count." },
            { name: "finding.get", perm: "view", class: "read", handler: handlers_core.finding_get, input: [["finding_id", "integer", true]],
              output: [["id", "number", true], ["product_id", "number", true], ["product_version_id", "number", true], ["stage_no", "number", true], ["stage_run_id", "number", false], ["contract_version_id", "number", false], ["kind", "string", true], ["category", "string", true], ["key", "string", true], ["title", "string", true], ["body", "string", true], ["confidence", "number", false], ["status", "string", true], ["status_reason", "string", false], ["stale_reason", "string", false], ["superseded_by", "number", false], ["created_by", "string", true], ["created_at", "number", true], ["updated_at", "number", true], ["evidence", "array", true], ["links", "array", true], ["decisions", "array", true]],
              summary: "One finding with its evidence, links and decisions." },
            { name: "contract.get", perm: "view", class: "read", handler: handlers_core.contract_get, input: [["stage_no", "integer", true]],
              output: [["stage_no", "number", true], ["active", "record", false], ["versions", "array", true]],
              summary: "A stage's active contract version and its version history." },
            { name: "product.revise", perm: "analyze", class: "command", handler: handlers_core.product_revise, input: [["product_id", "integer", true], ["brief", "text", true], ["label", "text", false]],
              summary: "A new draft version of a product from a revised brief. An older unapproved draft is superseded." },
            { name: "product_version.approve", perm: "review", class: "command", handler: handlers_review.product_version_approve, input: [["product_version_id", "integer", true]],
              summary: "Approve a draft product version; the version approved before it is superseded." },
            { name: "run.cancel", perm: "analyze", class: "command", handler: handlers_core.run_cancel, input: [["run_id", "integer", true]],
              summary: "Cancel a run. A queued run ends at once; a running one is flagged and the pump stops it." },
            { name: "finding.propose", perm: "analyze", class: "command", handler: handlers_review.finding_propose,
              input: [["product_id", "integer", true], ["stage_no", "integer", true], ["kind", "text", true], ["title", "text", true], ["body", "text", true], ["category", "text", false], ["key", "text", false], ["confidence", "number", false], ["depends_on", "integers", false]],
              summary: "A person states a finding: fact, inference, prediction, decision or unknown, resting on the findings in depends_on. It is Proposed until decided." },
            { name: "finding.decide", perm: "review", class: "command", handler: handlers_review.finding_decide, input: [["finding_id", "integer", true], ["action", "text", true], ["reason", "text", false], ["into", "integer", false]],
              summary: "Decide a finding: approve, approve_public, reject, postpone, withdraw, request_evidence, mark_uncertain, return_to_stage (which marks it and what rests on it Stale) or merge (into another finding of the same category). All but approve, approve_public and postpone need a reason. A rejected finding is not proposed again unless what it rests on changes." },
            { name: "contract.draft", perm: "analyze", class: "command", handler: handlers_admin.contract_draft, input: [["stage_no", "integer", true]],
              summary: "A draft cloned from a stage's active contract, or the draft already open." },
            { name: "contract.update_draft", perm: "analyze", class: "command", handler: handlers_admin.contract_update_draft, input: [["contract_version_id", "integer", true], ["body_md", "text", true]],
              summary: "Replace a draft contract's whole text. It must parse and keep its stage, key and version." },
            { name: "contract.activate", perm: "administer", class: "command", handler: handlers_admin.contract_activate, input: [["contract_version_id", "integer", true]],
              summary: "Make a draft the stage's active contract; the former active version is archived." },
            { name: "event.recent", perm: "view", class: "event", handler: handlers_admin.event_recent, input: [["since_id", "integer", false], ["limit", "integer", false]],
              output: [["events", "array", true], ["last_id", "number", true]],
              summary: "Events after since_id, oldest first, and last_id to ask from next time." },
            { name: "audit.recent", perm: "administer", class: "read", handler: handlers_admin.audit_recent, input: [["since_id", "integer", false], ["limit", "integer", false]],
              output: [["audit", "array", true], ["last_id", "number", true]],
              summary: "Audit records after since_id, oldest first: who attempted which change, through what, with what outcome." },
            { name: "actor.list", perm: "administer", class: "read", handler: handlers_admin.actor_list, input: [],
              output: [["actors", "array", true]],
              summary: "Every actor that can hold a token, with its role and whether it is enabled." },
            { name: "actor.create", perm: "administer", class: "command", handler: handlers_admin.actor_create, input: [["name", "text", true], ["role", "text", true], ["kind", "text", false]],
              summary: "A new person or machine with a role. Answers its bearer token, once; only the token's hash is kept." },
            { name: "actor.disable", perm: "administer", class: "command", handler: handlers_admin.actor_disable, input: [["actor_id", "integer", true]],
              summary: "Stop an actor's token working. Not oneself, and not the last enabled administrator." },
            { name: "actor.enable", perm: "administer", class: "command", handler: handlers_admin.actor_enable, input: [["actor_id", "integer", true]],
              summary: "Let a disabled actor's token work again." },
            { name: "report.create", perm: "analyze", class: "command", handler: handlers_output.report_create, input: [["product_id", "integer", true]],
              summary: "A dated report of a product as it stands now, as Markdown and PDF: the executive summary, audiences and validation, competition, channels and opportunities, every conclusion labelled, with freshness and numbered sources." },
            { name: "report.get", perm: "view", class: "read", handler: handlers_output.report_get, input: [["report_id", "integer", true]],
              output: [["id", "number", true], ["product_id", "number", true], ["product_version_id", "number", true], ["kind", "string", true], ["as_of", "number", true], ["md_path", "string", true], ["pdf_path", "string", true], ["md_hash", "string", true], ["pdf_hash", "string", true], ["created_by", "string", true], ["markdown", "string", true]],
              summary: "One report: where its files are, their hashes, and its Markdown." },
            { name: "report.list", perm: "view", class: "read", handler: handlers_output.report_list, input: [["product_id", "integer", true]],
              output: [["reports", "array", true]],
              summary: "A product's reports, newest first." },
            { name: "handoff.export", perm: "review", class: "integration", handler: handlers_output.handoff_export, input: [["product_id", "integer", true]],
              summary: "Hand the approved opportunities not yet handed off to WorkSplicer, as one package file (docs/handoff.md): a task each, with its rationale, evidence, recommended action, timing, effort, cost, versions and restrictions." },
            { name: "strategy.get", perm: "view", class: "read", handler: handlers_review.strategy_get, input: [["product_id", "integer", false]],
              output: [["organization", "record", false], ["product", "record", false], ["effective", "array", true], ["ref", "string", true], ["text", "string", true]],
              summary: "The strategic configuration (design §9): the organization's defaults and, with a product_id, the product's goals and constraints over them, field by field, with what each overrides. Stage runs are given it and record its versions." },
            { name: "strategy.set_defaults", perm: "administer", class: "command", handler: handlers_review.strategy_set_defaults, input: [["values", "record", true]],
              summary: "A new version of the organization's defaults: any of desired_outcome, readiness, timing, budget_range, support_capacity, support_tolerance, markets, excluded, deployment_constraints, pricing_constraints, sales_cycles, revenue, constraints, as text; \"\" clears one." },
            { name: "strategy.set_goals", perm: "review", class: "command", handler: handlers_review.strategy_set_goals, input: [["product_id", "integer", true], ["values", "record", true]],
              summary: "A new version of a product's goals and constraints, the same fields as strategy.set_defaults; a product's value overrides the organization's. desired_outcome is revenue, adoption, feedback, partnerships or market_share." },
            { name: "experiment.list", perm: "view", class: "read", handler: handlers_review.experiment_list, input: [["product_id", "integer", true]],
              output: [["experiments", "array", true]],
              summary: "A product's experiments (Stage 11): hypothesis, what each tests, its measures, limits and responsible role, and once concluded its result." },
            { name: "experiment.conclude", perm: "review", class: "command", handler: handlers_review.experiment_conclude, input: [["finding_id", "integer", true], ["result", "text", true], ["summary", "text", true], ["occurred_on", "text", false]],
              summary: "Record how an approved experiment came out: supported, refuted or inconclusive, with what was observed. A supported or refuted result becomes evidence on each finding it tested; an experiment.completed event follows." },
            { name: "outcome.accept", perm: "analyze", class: "integration", handler: handlers_output.outcome_accept, input: [["opportunity_id", "text", true], ["outcome", "text", true], ["summary", "text", false], ["occurred_on", "text", false]],
              summary: "WorkSplicer's outcome for a handed-off opportunity (assigned, contacted, meeting_scheduled, no_response, declined, accepted, partnership_formed, event_attended, experiment_completed, sale_or_referral, feedback). One that says something about the market becomes evidence on it." },
            { name: "actor.rotate_token", perm: "view", class: "command", handler: handlers_admin.actor_rotate_token, input: [["actor_id", "integer", true]],
              summary: "A new bearer token for an actor, answered once; the old one stops working. Anyone may rotate their own; another's needs administer." }
        ]
    end function

    function entry(name)
        for each t in ops.catalog()
            if t.name = name then
                return t
            end if
        end for
        return nothing
    end function

    ' Whether an operation changes anything, read from its class.
    function mutates(t)
        return t.class != "read" and t.class != "event"
    end function

    ' ---- the one door ----------------------------------------------------------

    function call(caller, name, input)
        t = ops.entry(name)
        if is_nothing(t) then
            return result.not_found("no operation '" + string(name) + "'")
        end if
        if is_nothing(caller) or string(default(caller["role"], "")) = "" then
            return result.denied("unauthenticated", t.perm)
        end if
        if not ops.may(caller, t.perm) then
            return ops._audited(nothing, caller, t, input, result.denied("forbidden", t.perm))
        end if
        checked = ops.check_input(t, input)
        if count(checked.errors) > 0 then
            return ops._audited(nothing, caller, t, input, result.invalid(checked.errors))
        end if
        cfg = config.build()
        db = store.connect(cfg)
        outside = ops._outside(db, caller, checked.input)
        if outside != "" then
            r = ops._audited(db, caller, t, checked.input, result.not_found(outside))
            store.close(db)
            return r
        end if
        on error goto next
        r = t.handler(db, caller, checked.input)
        e = error
        on error stop
        if e then
            print to error ("market-router: " + name + " failed: " + e.message)
            r = result.fail("failed", name + " failed: " + e.message)
        end if
        r = ops._audited(db, caller, t, checked.input, r)
        store.close(db)
        return r
    end function

    ' The organization a caller acts in; the program itself and a test's
    ' hand-made caller act in the installation's first.
    function org_of(caller)
        return number(default(caller["organization_id"], 1))
    end function

    ' An id in the input that belongs to another organization reads as not
    ' found, so one tenant cannot learn what another holds (design §13.2).
    ' Answers "" when every id is the caller's.
    function _outside(db, caller, input)
        org = ops.org_of(caller)
        checks = [["product_id", "select organization_id as o from product where id = $1"],
                  ["product_version_id", "select p.organization_id as o from product_version v inner join product p on p.id = v.product_id where v.id = $1"],
                  ["run_id", "select p.organization_id as o from stage_run r inner join product p on p.id = r.product_id where r.id = $1"],
                  ["finding_id", "select p.organization_id as o from finding f inner join product p on p.id = f.product_id where f.id = $1"],
                  ["into", "select p.organization_id as o from finding f inner join product p on p.id = f.product_id where f.id = $1"],
                  ["actor_id", "select organization_id as o from actor where id = $1"],
                  ["report_id", "select organization_id as o from report_snapshot where id = $1"]]
        for each c in checks
            if has(input, c[0]) then
                row = store.one(db, c[1], [input[c[0]]])
                if not is_nothing(row) and number(row.o) != org then
                    return "no " + replace(replace(c[0], "_id", ""), "_", " ") + " " + string(input[c[0]])
                end if
            end if
        end for
        return ""
    end function

    ' Every attempt at a change by a known caller leaves one audit row, with
    ' its outcome, refusals included; a read leaves none. Answers `r`.
    function _audited(db, caller, t, input, r)
        if not ops.mutates(t) then
            return r
        end if
        own = is_nothing(db)
        if own then
            db = store.connect(config.build())
        end if
        given = input if is_record(input) else {}
        audit.record_event(db, caller, t.name, ops._subject_kind(t.name), ops._subject_id(t.name, r.data, given), r.outcome, ops._redacted(given))
        if own then
            store.close(db)
        end if
        return r
    end function

    ' Required fields present, every field declared, every value its type.
    ' Answers { input, errors } with integers rounded from JSON numbers.
    function check_input(t, input)
        errors = []
        out = {}
        if not is_record(input) then
            return { input: {}, errors: ["input is a record"] }
        end if
        declared = []
        for each f in t.input
            declared = append(declared, f[0])
            v = input[f[0]]
            if is_unknown(v) or is_nothing(v) then
                if f[2] then
                    errors = append(errors, f[0] + " is required")
                end if
            else if f[1] = "integer" then
                if not is_number(v) or type(v) = "boolean" or floor(v) != v then
                    errors = append(errors, f[0] + " is a whole number")
                else
                    out[f[0]] = round(v)
                end if
            else if f[1] = "number" then
                if not is_number(v) or type(v) = "boolean" then
                    errors = append(errors, f[0] + " is a number")
                else
                    out[f[0]] = v
                end if
            else if f[1] = "text" then
                if not is_string(v) then
                    errors = append(errors, f[0] + " is text")
                else if len(v) > ops.max_text() then
                    errors = append(errors, f[0] + " is longer than " + string(ops.max_text()) + " characters")
                else
                    out[f[0]] = v
                end if
            else if f[1] = "record" then
                if not is_record(v) then
                    errors = append(errors, f[0] + " is a record")
                else
                    out[f[0]] = v
                end if
            else if f[1] = "integers" then
                whole = is_array(v)
                if whole then
                    for each n in v
                        if not is_number(n) or type(n) = "boolean" or floor(n) != n then
                            whole = false
                        end if
                    end for
                end if
                if not whole then
                    errors = append(errors, f[0] + " is a list of whole numbers")
                else
                    ids = []
                    for each n in v
                        ids = append(ids, round(n))
                    end for
                    out[f[0]] = ids
                end if
            end if
        end for
        for each k in keys(input)
            if not contains(declared, k) then
                errors = append(errors, "'" + k + "' is not an input of " + t.name)
            end if
        end for
        return { input: out, errors: errors }
    end function

    ' The longest text any input field takes: a brief or a contract is well
    ' under it, and nothing larger belongs in one request.
    function max_text()
        return 200000
    end function

    function _subject_kind(name)
        return split(name, ".")[0]
    end function

    ' The id of what an operation acted on: `<kind>_id` from its answer or,
    ' when it was refused, from its input; then the first id either names.
    function _subject_id(name, data, input)
        wanted = [ops._subject_kind(name) + "_id", "product_id", "run_id", "finding_id", "contract_version_id", "actor_id"]
        for each k in wanted
            for each source in [data, input]
                if is_record(source) and has(source, k) and is_number(source[k]) and type(source[k]) != "boolean" then
                    return round(source[k])
                end if
            end for
        end for
        return nothing
    end function

    ' Inputs as the audit keeps them: a long brief is summarised by length.
    function _redacted(input)
        out = {}
        for each k in keys(input)
            v = input[k]
            if is_string(v) and len(v) > 200 then
                out[k] = "<" + string(len(v)) + " characters>"
            else
                out[k] = v
            end if
        end for
        return out
    end function

end library
