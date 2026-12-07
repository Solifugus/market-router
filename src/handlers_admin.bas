' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' handlers_admin -- the installation's own machinery: the contract workbench
' (design §6.3), the event and audit feeds (§10.2, §14) and the actors who
' hold tokens. Each takes (db, caller, input) and answers a result.
library handlers_admin

    load store from "store.bas"
    load result from "result.bas"
    load audit from "audit.bas"
    load stages from "stages.bas"
    load contracts from "contracts.bas"

    ' ---- contracts -------------------------------------------------------------

    function contract_draft(db, caller, input)
        if is_nothing(stages.def(input.stage_no)) then
            return result.invalid(["stage_no is 1 through 12"])
        end if
        return contracts.draft(db, input.stage_no)
    end function

    function contract_update_draft(db, caller, input)
        return contracts.update_draft(db, input.contract_version_id, input.body_md)
    end function

    function contract_activate(db, caller, input)
        return contracts.activate(db, input.contract_version_id, caller.actor)
    end function

    ' ---- feeds -------------------------------------------------------------------

    ' What changed since `since_id`, and the id to ask from next time.
    function event_recent(db, caller, input)
        since = number(default(input["since_id"], 0))
        rows = audit.events_since(db, number(default(caller["organization_id"], 1)), since, handlers_admin._limit(input))
        return result.ok({ events: rows, last_id: rows[count(rows) - 1].id if count(rows) > 0 else since })
    end function

    function audit_recent(db, caller, input)
        since = number(default(input["since_id"], 0))
        rows = audit.recent(db, number(default(caller["organization_id"], 1)), since, handlers_admin._limit(input))
        return result.ok({ audit: rows, last_id: rows[count(rows) - 1].id if count(rows) > 0 else since })
    end function

    function _limit(input)
        n = number(default(input["limit"], 100))
        return max([1, min([n, 500])])
    end function

    ' ---- actors ------------------------------------------------------------------

    function roles()
        return ["viewer", "analyst", "reviewer", "administrator"]
    end function

    function actor_list(db, caller, input)
        return result.ok({ actors: store.query(db, "select id, kind, name, role, enabled, created_at from actor where organization_id = $1 order by id", [number(default(caller["organization_id"], 1))]) })
    end function

    ' A new actor and its bearer token. The token is answered here once and
    ' never again: the database keeps only its SHA-256.
    function actor_create(db, caller, input)
        name = trim(input.name)
        kind = string(default(input["kind"], "person"))
        errors = []
        if name = "" then
            errors = append(errors, "name is required")
        end if
        if not contains(handlers_admin.roles(), input.role) then
            errors = append(errors, "role is one of " + join(handlers_admin.roles(), ", "))
        end if
        if not contains(["person", "machine"], kind) then
            errors = append(errors, "kind is person or machine")
        end if
        if count(errors) > 0 then
            return result.invalid(errors)
        end if
        token = secure_token(43)
        on error goto next
        id = store.insert_row(db, "insert into actor (organization_id, kind, name, role, token_hash, enabled, created_at) values ($1, $2, $3, $4, $5, 1, $6)", [number(default(caller["organization_id"], 1)), kind, name, input.role, hex_encode(sha256(token)), store.now_epoch()])
        e = error
        if e then
            if store.refusal_code(e) = "DUPLICATE" then
                return result.conflict("an actor named '" + name + "' exists")
            end if
            on error stop
            error e
        end if
        return result.ok({ actor_id: id, kind: kind, name: name, role: input.role, token: token })
    end function

    ' Refused for oneself and for the last enabled administrator, so the
    ' installation can always be administered.
    function actor_disable(db, caller, input)
        a = store.one(db, "select id, name, role, enabled from actor where id = $1", [input.actor_id])
        if is_nothing(a) then
            return result.not_found("no actor " + string(input.actor_id))
        end if
        if number(a.enabled) != 1 then
            return result.conflict("actor '" + a.name + "' is already disabled")
        end if
        if number(default(caller["actor_id"], 0)) = a.id then
            return result.conflict("an actor cannot disable itself")
        end if
        if a.role = "administrator" then
            others = store.one(db, "select count(*) as n from actor where role = 'administrator' and enabled = 1 and id != $1", [a.id])
            if number(others.n) = 0 then
                return result.conflict("'" + a.name + "' is the last enabled administrator")
            end if
        end if
        store.exec(db, "update actor set enabled = 0 where id = $1", [a.id])
        return result.ok({ actor_id: a.id, name: a.name, enabled: false })
    end function

    ' A new token for an actor, answered once; the old one stops working at
    ' once. Anyone may rotate their own; another actor's needs administer.
    function actor_rotate_token(db, caller, input)
        a = store.one(db, "select id, name from actor where id = $1", [input.actor_id])
        if is_nothing(a) then
            return result.not_found("no actor " + string(input.actor_id))
        end if
        if number(default(caller["actor_id"], 0)) != a.id and string(default(caller["role"], "")) != "administrator" then
            return result.denied("forbidden", "administer")
        end if
        token = secure_token(43)
        store.exec(db, "update actor set token_hash = $1 where id = $2", [hex_encode(sha256(token)), a.id])
        return result.ok({ actor_id: a.id, name: a.name, token: token })
    end function

    function actor_enable(db, caller, input)
        a = store.one(db, "select id, name, enabled from actor where id = $1", [input.actor_id])
        if is_nothing(a) then
            return result.not_found("no actor " + string(input.actor_id))
        end if
        if number(a.enabled) = 1 then
            return result.conflict("actor '" + a.name + "' is already enabled")
        end if
        store.exec(db, "update actor set enabled = 1 where id = $1", [a.id])
        return result.ok({ actor_id: a.id, name: a.name, enabled: true })
    end function

end library
