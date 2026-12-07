' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' audit -- who did what, through which surface, with what outcome; and the
' event rows a client polls to learn what changed (design §10.2).
' Audit rows are written by ops.call for every attempt at a mutating
' operation and by the run engine for what it does on its own. Details are
' JSON text; never a secret.
library audit

    load store from "store.bas"

    function record_event(db, caller, op, subject_kind, subject_id, outcome, details)
        id = store.insert_row(db,
            "insert into audit_event (organization_id, actor, via, client, op, subject_kind, subject_id, outcome, details_json, at) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)",
            [number(default(caller["organization_id"], 1)), string(caller.actor), string(caller.via), string(default(caller["client"], "")), op, string(subject_kind), subject_id, string(outcome), json_encode(details), store.now_epoch()])
        return nothing
    end function

    ' Audit rows after `since_id`, oldest first, with details decoded.
    function recent(db, org, since_id, limit_rows)
        rows = store.query(db, "select id, actor, via, client, op, subject_kind, subject_id, outcome, details_json, at from audit_event where organization_id = $1 and id > $2 order by id limit $3", [org, since_id, limit_rows])
        return audit._decoded(rows, "details_json", "details")
    end function

    ' ---- events ------------------------------------------------------------

    ' An event row: what a polling client sees changed. Answers its id.
    ' The organization is the product's when the payload names one.
    function emit(db, kind, subject_kind, subject_id, payload)
        org = 1
        if is_record(payload) and not is_unknown(payload["product_id"]) then
            p = store.one(db, "select organization_id from product where id = $1", [payload.product_id])
            if not is_nothing(p) then
                org = p.organization_id
            end if
        end if
        return store.insert_row(db, "insert into event (organization_id, kind, subject_kind, subject_id, payload_json, at) values ($1, $2, $3, $4, $5, $6)", [org, kind, subject_kind, subject_id, json_encode(payload), store.now_epoch()])
    end function

    ' Events after `since_id`, oldest first, with payloads decoded.
    function events_since(db, org, since_id, limit_rows)
        rows = store.query(db, "select id, kind, subject_kind, subject_id, payload_json, at from event where organization_id = $1 and id > $2 order by id limit $3", [org, since_id, limit_rows])
        return audit._decoded(rows, "payload_json", "payload")
    end function

    function _decoded(rows, from_field, to_field)
        out = []
        for each r in rows
            r[to_field] = decode(r[from_field])
            r = remove_key(r, from_field)
            out = append(out, r)
        end for
        return out
    end function

end library
