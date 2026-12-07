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

    function report_list(db, caller, input)
        return result.ok({ reports: store.query(db, "select id, kind, as_of, md_path, pdf_path, created_by from report_snapshot where product_id = $1 order by id desc", [input.product_id]) })
    end function

end library
