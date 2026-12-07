' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' handlers_output -- what leaves Market Router as a document: dated reports
' (design §8.3). Each takes (db, caller, input) and answers a result.
library handlers_output

    load store from "store.bas"
    load result from "result.bas"
    load config from "config.bas"
    load reports from "reports.bas"
    load handoff from "handoff.bas"
    load audit from "audit.bas"

    ' A snapshot of the product now, rendered to Markdown and PDF under
    ' <state>/reports/. An earlier report's files are never touched.
    function report_create(db, caller, input)
        cfg = config.build()
        as_of = store.now_epoch()
        snap = reports.snapshot(db, input.product_id, as_of, cfg)
        dir{dir} = join_path(cfg.state_dir, "reports")
        make_dir(dir, { parents: true })
        v = store.one(db, "select id from product_version where product_id = $1 order by version_no desc limit 1", [input.product_id])
        id = store.insert_row(db, "insert into report_snapshot (organization_id, product_id, product_version_id, kind, as_of, snapshot_json, md_path, pdf_path, md_hash, pdf_hash, created_by, created_at) values ($1, $2, $3, 'market', $4, $5, '', '', '', '', $6, $7)",
            [number(default(caller["organization_id"], 1)), input.product_id, v.id, as_of, json_encode(snap), string(caller.actor), as_of])
        base = join_path(cfg.state_dir, join_path("reports", snap.product.slug + "-" + string(id)))
        md{file} = base + ".md"
        text = reports.markdown(snap)
        write(md, text)
        pdf_hash = reports.pdf(snap, base + ".pdf")
        md_hash = hex_encode(sha256(text))
        store.exec(db, "update report_snapshot set md_path = $1, pdf_path = $2, md_hash = $3, pdf_hash = $4 where id = $5", [base + ".md", base + ".pdf", md_hash, pdf_hash, id])
        return result.ok({ report_id: id, product_id: input.product_id, as_of: snap.as_of_day, md_path: base + ".md", pdf_path: base + ".pdf", counts: snap.counts, sources: count(snap.sources) })
    end function

    function report_get(db, caller, input)
        r = store.one(db, "select id, product_id, product_version_id, kind, as_of, md_path, pdf_path, md_hash, pdf_hash, created_by from report_snapshot where id = $1 and organization_id = $2", [input.report_id, number(default(caller["organization_id"], 1))])
        if is_nothing(r) then
            return result.not_found("no report " + string(input.report_id))
        end if
        f{file} = r.md_path
        r.markdown = read(f) if exists(f) else ""
        return result.ok(r)
    end function

    ' The approved opportunities not yet handed off, as one WorkSplicer
    ' package file. Nothing to hand off is a conflict, not an empty file.
    function handoff_export(db, caller, input)
        cfg = config.build()
        waiting = handoff.pending(db, input.product_id)
        pending = waiting.ready
        if count(pending) = 0 then
            why = ""
            for each h in waiting.held
                why = why + "; finding " + string(h.finding_id) + " is " + h.reason
            end for
            return result.conflict("no approved opportunity of product " + string(input.product_id) + " is waiting to be handed off" + why)
        end if
        p = store.one(db, "select id, slug, name from product where id = $1", [input.product_id])
        v = store.one(db, "select version_no, status from product_version where product_id = $1 order by version_no desc limit 1", [input.product_id])
        contracts = []
        for each s in [6, 9]
            c = store.one(db, "select cv.version_no, c.key from stage_run r inner join contract_version cv on cv.id = r.contract_version_id inner join contract c on c.id = cv.contract_id where r.product_id = $1 and r.stage_no = $2 and r.status = 'done' order by r.id desc limit 1", [input.product_id, s])
            if not is_nothing(c) then
                contracts = append(contracts, c.key + " v" + string(c.version_no))
            end if
        end for
        versions = { product_version: v.version_no, product_version_status: v.status, contracts: contracts }
        tasks = []
        for each f in pending
            tasks = append(tasks, handoff.task(db, f.id, versions))
        end for
        top = store.one(db, "select max(n) as n from handoff where product_id = $1", [input.product_id])
        n = 1 if is_nothing(top) or is_nothing(top.n) else number(top.n) + 1
        t = store.now_epoch()
        package = { format: handoff.format(), exported_on: left(string(from_epoch(t)), 10), source: { app: "Market Router", product: p.name, product_slug: p.slug, handoff: n }, tasks: tasks }
        dir{dir} = join_path(cfg.state_dir, "exports")
        make_dir(dir, { parents: true })
        path = join_path(join_path(cfg.state_dir, "exports"), p.slug + "-" + string(n) + ".json")
        text = json_encode(package)
        f{file} = path
        write(f, text + chr(10))
        store.begin(db)
        on error goto next
        id = store.insert_row(db, "insert into handoff (organization_id, product_id, n, path, hash, tasks, exported_by, exported_at) values ($1, $2, $3, $4, $5, $6, $7, $8)", [number(default(caller["organization_id"], 1)), input.product_id, n, path, hex_encode(sha256(text)), count(tasks), string(caller.actor), t])
        for each f in pending
            store.exec(db, "insert into handoff_item (handoff_id, finding_id) values ($1, $2)", [id, f.id])
        end for
        x = audit.emit(db, "handoff.exported", "handoff", id, { product_id: input.product_id, n: n, tasks: count(tasks) })
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ handoff_id: id, product_id: input.product_id, n: n, path: path, tasks: count(tasks), held_back: waiting.held })
    end function

    ' WorkSplicer's word on a handed-off opportunity (design §12.3): kept as
    ' an outcome row, and, when it says something about the market, as
    ' evidence on the opportunity, supporting or contradicting it.
    function outcome_accept(db, caller, input)
        ref = trim(input.opportunity_id)
        prefix = "market-router:opportunity:"
        if not starts_with(ref, prefix) or is_unknown(match(mid(ref, len(prefix), len(ref)), "^[0-9]+$")) then
            return result.invalid(["opportunity_id is market-router:opportunity:<id>, as the handoff gave it"])
        end if
        id = number(mid(ref, len(prefix), len(ref)))
        f = store.one(db, "select f.id, f.product_id from finding f inner join handoff_item h on h.finding_id = f.id inner join product p on p.id = f.product_id where f.id = $1 and p.organization_id = $2", [id, number(default(caller["organization_id"], 1))])
        if is_nothing(f) then
            return result.not_found("no handed-off opportunity " + ref)
        end if
        direction = nothing
        names = []
        for each o in handoff.outcomes()
            names = append(names, o[0])
            if o[0] = input.outcome then
                direction = o[1]
            end if
        end for
        if is_nothing(direction) then
            return result.invalid(["outcome is one of " + join(names, ", ")])
        end if
        summary = trim(string(default(input["summary"], "")))
        on_day = trim(string(default(input["occurred_on"], "")))
        if on_day != "" and is_unknown(match(on_day, "^[0-9]{4}-[0-9]{2}-[0-9]{2}$")) then
            return result.invalid(["occurred_on is a date, YYYY-MM-DD"])
        end if
        t = store.now_epoch()
        if on_day = "" then
            on_day = left(string(from_epoch(t)), 10)
        end if
        store.begin(db)
        on error goto next
        oid = store.insert_row(db, "insert into opportunity_outcome (finding_id, outcome, summary, occurred_on, reported_by, at) values ($1, $2, $3, $4, $5, $6)", [id, input.outcome, summary, on_day, string(caller.actor), t])
        eid = nothing
        if direction != "" then
            eid = store.insert_row(db, "insert into evidence (product_id, finding_id, relation, url, title, source_type, tier, retrieved_at, excerpt, public_use_ok, content_hash, created_at) values ($1, $2, $3, $4, $5, 'outcome', 0, $6, $7, 0, $8, $9)",
                [f.product_id, id, direction, "worksplicer://" + ref, "WorkSplicer outcome: " + replace(input.outcome, "_", " ") + " (" + on_day + ")", t, left(summary, 500), hex_encode(sha256(ref + input.outcome + summary)), t])
        end if
        x = audit.emit(db, "opportunity.outcome", "finding", id, { product_id: f.product_id, outcome: input.outcome, evidence: direction })
        e = error
        if e then
            store.rollback(db)
            on error stop
            error e
        end if
        store.commit(db)
        return result.ok({ outcome_id: oid, finding_id: id, outcome: input.outcome, evidence: direction if direction != "" else "none" })
    end function

    function report_list(db, caller, input)
        return result.ok({ reports: store.query(db, "select id, kind, as_of, md_path, pdf_path, created_by from report_snapshot where product_id = $1 order by id desc", [input.product_id]) })
    end function

end library
