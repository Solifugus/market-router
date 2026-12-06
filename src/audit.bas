' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' audit -- who did what, through which surface, with what outcome.
' Written by ops.call for every mutating operation and by the run engine for
' what it does on its own. Details are JSON text; never a secret.
library audit

    load store from "store.bas"

    function record_event(db, caller, op, subject_kind, subject_id, outcome, details)
        id = store.insert_row(db,
            "insert into audit_event (organization_id, actor, via, client, op, subject_kind, subject_id, outcome, details_json, at) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)",
            [1, string(caller.actor), string(caller.via), string(default(caller["client"], "")), op, string(subject_kind), subject_id, string(outcome), json_encode(details), store.now_epoch()])
        return nothing
    end function

    function recent(db, limit_rows)
        return store.query(db, "select id, actor, via, client, op, subject_kind, subject_id, outcome, details_json, at from audit_event order by id desc limit $1", [limit_rows])
    end function

end library
