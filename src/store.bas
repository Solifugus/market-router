' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' store -- the one module that talks to G-SQL.
'
' Every other module asks for rows and hands over values; the conversions
' that G-SQL needs happen here and nowhere else (docs/decisions.md):
'   * NULL reads back as `unknown`, which `if` refuses; it leaves here as
'     `nothing`, the value every caller is written against.
'   * a boolean parameter goes in as 1 or 0 (an integer column refuses a
'     boolean), and an integer column refuses an inexact number, so a caller
'     computing one rounds it first.
'   * timestamps are epoch seconds, UTC, from `now_epoch`.
' A refusal raises an ordinary error with G-SQL's code in
' `error.details.code`; `store.refusal_code(e)` reads it so a handler can answer
' `conflict` on DUPLICATE or `invalid` on CHECK instead of dying.
library store

    load gsql
    load migrations from "migrations.bas"

    function connect(cfg)
        parent{dir} = directory_name(cfg.db_path)
        make_dir(parent, { parents: true })
        return gsql.connect(cfg.db_path, { create: true })
    end function

    function close(db)
        gsql.close(db)
        return nothing
    end function

    function now_epoch()
        return round(to_epoch(now()))
    end function

    ' ---- the driver's verbs, converted at the boundary ----------------------

    function query(db, sql, params = nothing)
        if is_nothing(params) then
            return store._absent(gsql.query(db, sql))
        end if
        return store._absent(gsql.query(db, sql, store._params(params)))
    end function

    ' The first row, or `nothing`.
    function one(db, sql, params = nothing)
        rows = store.query(db, sql, params)
        if count(rows) = 0 then
            return nothing
        end if
        return rows[0]
    end function

    ' A statement run for its effect.
    function exec(db, sql, params = nothing)
        r = store.run_sql(db, sql, params)
        return nothing
    end function

    ' A statement whose answer the caller counts: { command, rows_affected }.
    function run_sql(db, sql, params = nothing)
        if is_nothing(params) then
            return gsql.exec(db, sql)
        end if
        return gsql.exec(db, sql, store._params(params))
    end function

    ' An INSERT, answering the id its serial column gave the row.
    function insert_row(db, sql, params)
        rows = gsql.query(db, sql + " returning id", store._params(params))
        return rows[0].id
    end function

    function begin(db)
        gsql.begin(db)
        return nothing
    end function

    function commit(db)
        gsql.commit(db)
        return nothing
    end function

    function rollback(db)
        gsql.rollback(db)
        return nothing
    end function

    ' G-SQL's code on an error snapshot, or "" when it is not G-SQL's.
    function refusal_code(e)
        d = e["details"]
        if not is_record(d) then
            return ""
        end if
        return string(default(d["code"], ""))
    end function

    function _params(params)
        out = []
        for each p in params
            if type(p) = "boolean" then
                out = append(out, 1 if p else 0)
            else
                out = append(out, p)
            end if
        end for
        return out
    end function

    function _absent(rows)
        for i = 0 to count(rows) - 1
            r = rows[i]
            for each k in keys(r)
                if is_unknown(r[k]) then
                    r[k] = nothing
                end if
            end for
            rows[i] = r
        end for
        return rows
    end function

    ' ---- the schema --------------------------------------------------------

    function code_version()
        return migrations.version()
    end function

    ' Highest applied version, or 0 for a fresh database.
    function schema_version(db)
        store.exec(db, "create table if not exists schema_version (version integer primary key, name text not null, applied_at integer not null)")
        row = store.one(db, "select max(version) as v from schema_version")
        if is_nothing(row) or is_nothing(row.v) then
            return 0
        end if
        return number(row.v)
    end function

    ' Apply every migration newer than the database, one transaction each.
    ' A database newer than this code is refused rather than guessed at.
    function migrate(db)
        current = store.schema_version(db)
        highest = store.code_version()
        if current > highest then
            error { message: "the database is schema version " + string(current) + " but this build understands only " + string(highest), source: "store", code: 60 }
        end if
        applied = 0
        for each m in migrations.steps()
            if m.version > current then
                store.begin(db)
                for each stmt in m.statements
                    store.exec(db, stmt)
                end for
                store.exec(db, "insert into schema_version (version, name, applied_at) values ($1, $2, $3)", [m.version, m.name, store.now_epoch()])
                store.commit(db)
                applied = applied + 1
            end if
        end for
        return { start_version: current, end_version: highest, applied: applied }
    end function

end library
