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
        return { kind: "system", name: "system", actor: "system", role: "administrator", via: string(via), client: "" }
    end function

    ' The actor a bearer token stands for, or nothing.
    function caller_for_token(db, presented, via)
        token = trim(string(default(presented, "")))
        if token = "" then
            return nothing
        end if
        row = store.one(db, "select id, kind, name, role, enabled from actor where token_hash = $1", [hex_encode(sha256(token))])
        if is_nothing(row) or number(row.enabled) != 1 then
            return nothing
        end if
        return { kind: string(row.kind), name: string(row.name), actor: string(row.name), role: string(row.role), via: string(via), client: "", actor_id: row.id }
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
    ' [field, type, required] with types integer, number, text and record;
    ' `class` is design §10.2's: read, command, integration, event.
    function catalog()
        return [
            { name: "health.readiness", perm: "view", class: "read", handler: handlers_core.health_readiness, input: [],
              summary: "Whether the database is open and migrated, which provider is configured, and what is queued or running." },
            { name: "product.list", perm: "view", class: "read", handler: handlers_core.product_list, input: [],
              summary: "Every product, with its latest version number and how many stages have been touched." },
            { name: "product.get", perm: "view", class: "read", handler: handlers_core.product_get, input: [["product_id", "integer", true]],
              summary: "One product: its versions and the state of each of the twelve stages." },
            { name: "product.create", perm: "analyze", class: "command", handler: handlers_core.product_create, input: [["name", "text", true], ["brief", "text", true], ["label", "text", false]],
              summary: "Create a product from a name and the creator's brief. Version 1 is a draft; every stage starts Not Started." },
            { name: "stage.status", perm: "view", class: "read", handler: handlers_core.stage_status, input: [["product_id", "integer", true], ["stage_no", "integer", true]],
              summary: "One stage of one product: status, stale reason, active contract version and last run." },
            { name: "stage.run", perm: "analyze", class: "command", handler: handlers_core.stage_run, input: [["product_id", "integer", true], ["stage_no", "integer", true], ["idempotency_key", "text", false], ["provider", "text", false], ["budget_usd", "text", false]],
              summary: "Queue a run of a stage against its active contract. Returns at once with the run id; poll run.status." },
            { name: "run.status", perm: "view", class: "read", handler: handlers_core.run_status, input: [["run_id", "integer", true]],
              summary: "A run's status, provider, cost and model attempts. finished is true once it has ended." },
            { name: "run.list", perm: "view", class: "read", handler: handlers_core.run_list, input: [["product_id", "integer", true], ["limit", "integer", false]],
              summary: "The most recent runs of a product." },
            { name: "finding.list", perm: "view", class: "read", handler: handlers_core.finding_list, input: [["product_id", "integer", true], ["stage_no", "integer", false], ["status", "text", false], ["kind", "text", false]],
              summary: "A product's findings, optionally one stage, status or kind, each with its evidence count." },
            { name: "finding.get", perm: "view", class: "read", handler: handlers_core.finding_get, input: [["finding_id", "integer", true]],
              summary: "One finding with its evidence, links and decisions." },
            { name: "contract.get", perm: "view", class: "read", handler: handlers_core.contract_get, input: [["stage_no", "integer", true]],
              summary: "A stage's active contract version and its version history." }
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
            return result.denied("forbidden", t.perm)
        end if
        checked = ops.check_input(t, input)
        if count(checked.errors) > 0 then
            return result.invalid(checked.errors)
        end if
        cfg = config.build()
        db = store.connect(cfg)
        on error goto next
        r = t.handler(db, caller, checked.input)
        e = error
        if e then
            print to error ("market-router: " + name + " failed: " + e.message)
            store.close(db)
            return result.fail("failed", name + " failed: " + e.message)
        end if
        if r.ok and ops.mutates(t) then
            audit.record_event(db, caller, name, ops._subject_kind(name), ops._subject_id(r.data), "ok", ops._redacted(checked.input))
        end if
        store.close(db)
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
                else
                    out[f[0]] = v
                end if
            else if f[1] = "record" then
                if not is_record(v) then
                    errors = append(errors, f[0] + " is a record")
                else
                    out[f[0]] = v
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

    function _subject_kind(name)
        return split(name, ".")[0]
    end function

    function _subject_id(data)
        if not is_record(data) then
            return nothing
        end if
        for each k in ["product_id", "run_id", "finding_id", "contract_version_id", "id"]
            if has(data, k) and is_number(data[k]) then
                return data[k]
            end if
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
