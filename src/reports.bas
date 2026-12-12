' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' reports -- dated projections of the market model (design §8.3). A report
' is made from a SNAPSHOT: a record taken from the rows at one moment, kept
' in `report_snapshot`, from which the Markdown and the PDF are rendered.
' Updating the model never rewrites an older report.
'
' A snapshot says what it is as of: the product and its version, the
' settings that matter, the contract version behind each stage's findings,
' each stage's freshness, and every conclusion with its label and standing
' (approved, provisional, rejected, unresolved, stale) and numbered sources.
' Rendering is pure: the same snapshot gives the same bytes, the PDF's
' creation time being the snapshot's as-of.
library reports

    load gpdf
    load store from "store.bas"
    load stages from "stages.bas"
    load strategy from "strategy.bas"

    ' ---- the snapshot ----------------------------------------------------------

    function standing(f)
        if f.status = "Stale" then
            return "stale"
        end if
        if f.status = "Rejected" then
            return "rejected"
        end if
        if f.status = "Approved Internally" or f.status = "Approved for Public Use" then
            return "approved"
        end if
        if f.kind = "unknown" then
            return "unresolved"
        end if
        return "provisional"
    end function

    ' The sections, each the categories it gathers in order (design §8.3:
    ' executive summary, audience and validation, competition, channels,
    ' commercialization plan comparison, experiments, change report).
    function sections()
        return [
            { key: "summary", title: "Executive summary", categories: ["summary", "recommendation", "positioning", "priority_segment", "selling_point", "excluded_segment", "limitation", "product_change"] },
            { key: "audiences", title: "Audiences and validation", categories: ["audience", "ranking", "signal"] },
            { key: "value", title: "Value", categories: ["value_hypothesis", "job", "trigger"] },
            { key: "competition", title: "Competition", categories: ["alternative"] },
            { key: "channels", title: "Channels", categories: ["channel"] },
            { key: "commercial", title: "Commercialization", categories: ["commercial_recommendation", "commercial_plan", "free_tier", "unit_assumption"] },
            { key: "opportunities", title: "Opportunities", categories: ["opportunity"] },
            { key: "experiments", title: "Experiments", categories: ["experiment"] },
            { key: "monitoring", title: "Monitoring and learning", categories: ["assumption_change", "comparison", "next_action"] },
            { key: "product", title: "Product understanding", categories: ["capability", "limitation_stage1", "platform", "maturity", "operations", "pricing_constraint", "known_alternative", "restriction", "proof", "assumption"] },
            { key: "questions", title: "Open questions", categories: ["open_question"] }
        ]
    end function

    ' The model as it stands at `as_of` (epoch seconds), as a record.
    function snapshot(db, product_id, as_of, cfg)
        p = store.one(db, "select id, organization_id, slug, name from product where id = $1", [product_id])
        v = store.one(db, "select id, version_no, status, label from product_version where product_id = $1 order by version_no desc limit 1", [product_id])
        fresh = []
        used = []
        for each s in stages.states(db, product_id)
            last = store.one(db, "select r.finished_at, cv.version_no, c.key from stage_run r inner join contract_version cv on cv.id = r.contract_version_id inner join contract c on c.id = cv.contract_id where r.product_id = $1 and r.stage_no = $2 and r.status = 'done' order by r.id desc limit 1", [product_id, s.no])
            fresh = append(fresh, { stage_no: s.no, name: s.name, status: s.status, last_run: reports._day(last.finished_at) if not is_nothing(last) else "never",
                                    stale_reason: string(default(s.stale_reason, "")) })
            if not is_nothing(last) then
                used = append(used, { stage_no: s.no, key: last.key, version_no: last.version_no })
            end if
        end for
        sources = []
        urls = []
        items = []
        for each f in store.query(db, "select id, stage_no, category, kind, status, status_reason, title, body from finding where product_id = $1 and status != 'Withdrawn' order by stage_no, category, id", [product_id])
            refs = []
            for each e in store.query(db, "select url, title, publisher, retrieved_at, relation from evidence where finding_id = $1 and source_type = 'web' order by id", [f.id])
                at = find(urls, e.url)
                if is_nothing(at) then
                    urls = append(urls, e.url)
                    sources = append(sources, { n: count(urls), url: e.url, title: e.title, publisher: string(default(e.publisher, "")), retrieved: reports._day(e.retrieved_at) })
                    at = count(urls) - 1
                end if
                ref = (at + 1) if e.relation = "supports" else -(at + 1)
                if not contains(refs, ref) then
                    refs = append(refs, ref)
                end if
            end for
            category = f.category
            if f.stage_no = 1 and category = "limitation" then
                category = "limitation_stage1"
            end if
            items = append(items, { id: f.id, stage_no: f.stage_no, category: category, kind: f.kind, status: f.status, standing: reports.standing(f),
                                    title: f.title, text: split(f.body, chr(10))[0], reason: string(default(f.status_reason, "")), sources: refs })
        end for
        scores = {}
        for each c in store.query(db, "select c.finding_id, c.scores_json from channel c where c.product_id = $1", [product_id])
            scores[string(c.finding_id)] = decode(c.scores_json)
        end for
        strat = strategy.effective(db, p.organization_id, product_id)
        counts = { approved: 0, provisional: 0, rejected: 0, unresolved: 0, stale: 0 }
        for each i in items
            counts[i.standing] = counts[i.standing] + 1
        end for
        return { as_of: as_of, as_of_day: reports._day(as_of),
                 product: { id: p.id, slug: p.slug, name: p.name, version_no: v.version_no, version_status: v.status, label: v.label },
                 settings: { provider: cfg.provider, web_sources: "on" if cfg.web_sources else "off" },
                 strategy: { ref: strat.ref, effective: strat.effective },
                 contracts: used, freshness: fresh, counts: counts, items: items, channel_scores: scores, sources: sources }
    end function

    function _day(epoch)
        if is_nothing(epoch) then
            return ""
        end if
        return left(string(from_epoch(epoch)), 10)
    end function

    ' The items of a section, in its categories' order, live ones only.
    function _gather(snap, section)
        out = []
        for each c in section.categories
            for each i in snap.items
                if i.category = c and i.standing != "rejected" and i.standing != "stale" then
                    out = append(out, i)
                end if
            end for
        end for
        return out
    end function

    function _cites(refs)
        out = ""
        for each r in refs
            out = out + ("[" + string(r) + "]" if r > 0 else "[" + string(-r) + " against]")
        end for
        return out
    end function

    ' One bullet. A title that only shortens the statement (with perhaps a
    ' "primary:" or "#1:" before it) is not repeated: the statement is shown
    ' once, after that prefix.
    function _line(i)
        t = i.title
        if ends_with(t, "...") then
            t = mid(t, 0, len(t) - 3)
        end if
        head = ""
        rest = t
        c = find(t, ": ")
        if not is_nothing(c) and starts_with(i.text, mid(t, c + 2, len(t))) then
            head = mid(t, 0, c)
            rest = mid(t, c + 2, len(t))
        end if
        if starts_with(i.text, rest) then
            return "- " + ("**" + head + ":** " if head != "" else "") + i.text
        end if
        return "- **" + i.title + "**" + (" — " + i.text if i.text != i.title else "")
    end function

    function _label(i)
        return i.kind + " · " + i.status
    end function

    ' ---- Markdown ----------------------------------------------------------------

    function markdown(snap)
        p = snap.product
        out = ["# Market report: " + p.name, "",
               "As of " + snap.as_of_day + " · product version " + string(p.version_no) + " (" + p.version_status + (", " + p.label if p.label != "" else "") + ") · provider " + snap.settings.provider + " · web sources " + snap.settings.web_sources, ""]
        used = []
        for each c in snap.contracts
            used = append(used, "stage " + string(c.stage_no) + " " + c.key + " v" + string(c.version_no))
        end for
        out = append(out, "Contracts: " + (join(used, ", ") if count(used) > 0 else "none run"))
        st = snap["strategy"]
        if is_record(st) then
            out = append(out, "")
            out = append(out, "Strategic configuration: " + (st.ref if count(st.effective) > 0 else "none set") + (":" if count(st.effective) > 0 else "."))
            for each r in st.effective
                out = append(out, "- " + r.label + ": " + r.value + " (" + r.source + ("; overrides the organization's: " + r.overrides if r.overrides != "" else "") + ")")
            end for
        end if
        out = append(out, "")
        k = snap.counts
        out = append(out, "Conclusions: " + string(k.approved) + " approved, " + string(k.provisional) + " provisional, " + string(k.unresolved) + " unresolved, " + string(k.rejected) + " rejected, " + string(k.stale) + " stale. Each is labelled fact, inference, prediction, decision or unknown, with its status; only approved ones are a person's decision.")
        for each s in reports.sections()
            items = reports._gather(snap, s)
            if count(items) > 0 then
                out = append(out, "")
                out = append(out, "## " + s.title)
                out = append(out, "")
                for each i in items
                    out = append(out, reports._line(i) + " _(" + reports._label(i) + ")_" + (" " + reports._cites(i.sources) if count(i.sources) > 0 else ""))
                    sc = snap.channel_scores[string(i.id)]
                    if is_record(sc) then
                        parts = []
                        for each key in sort(keys(sc))
                            parts = append(parts, replace(key, "_", " ") + " " + string(sc[key]))
                        end for
                        out = append(out, "  - scores (1-5): " + join(parts, ", "))
                    end if
                end for
            end if
        end for
        rejected = []
        for each i in snap.items
            if i.standing = "rejected" then
                rejected = append(rejected, "- **" + i.title + "** — rejected: " + i.reason)
            end if
        end for
        if count(rejected) > 0 then
            out = concat(out, ["", "## Rejected", ""], rejected)
        end if
        out = concat(out, ["", "## Freshness", "", "| Stage | Status | Last run | Why stale |", "|---|---|---|---|"])
        for each f in snap.freshness
            out = append(out, "| " + string(f.stage_no) + " " + f.name + " | " + f.status + " | " + f.last_run + " | " + f.stale_reason + " |")
        end for
        if count(snap.sources) > 0 then
            out = concat(out, ["", "## Sources", ""])
            for each s in snap.sources
                out = append(out, string(s.n) + ". " + s.title + (", " + s.publisher if s.publisher != "" else "") + ". <" + s.url + "> retrieved " + s.retrieved)
            end for
        end if
        out = append(out, "")
        out = append(out, "_A dated snapshot of the market model; the model itself is the authority. [n] cites a source, [n against] one that contradicts the statement._")
        return join(out, chr(10)) + chr(10)
    end function

    ' ---- PDF ---------------------------------------------------------------------

    ' Text the core-14 fonts can write: WinAnsi as it is, a few symbols
    ' spelled out, anything else as [U+XXXX] (the Markdown keeps it exact).
    function pdf_safe(text)
        extra = "€‚ƒ„…†‡ˆ‰Š‹ŒŽ‘’“”•–—˜™š›œžŸ"
        spelled = { "→": "->", "←": "<-", "↔": "<->", "≥": ">=", "≤": "<=", "≠": "!=", "≈": "~", "✓": "yes", "✗": "no", "−": "-", "′": "'", "″": "\"" }
        out = []
        for i = 0 to len(text) - 1
            ch = mid(text, i, 1)
            n = code(ch)
            if n = 9 then
                out = append(out, " ")
            else if n = 10 or (n >= 32 and n <= 126) or (n >= 160 and n <= 255) or not is_nothing(find(extra, ch)) then
                out = append(out, ch)
            else if not is_unknown(spelled[ch]) then
                out = append(out, spelled[ch])
            else
                out = append(out, "[U+" + reports._hex(n) + "]")
            end if
        end for
        return join(out, "")
    end function

    function _hex(n)
        digits = "0123456789ABCDEF"
        s = ""
        v = n
        while v > 0
            s = mid(digits, mod(v, 16), 1) + s
            v = floor(v / 16)
        end while
        while len(s) < 4
            s = "0" + s
        end while
        return s
    end function

    ' The Markdown's content as a PDF at `path`: headings, paragraphs and
    ' the freshness table. Answers the file's SHA-256 hex.
    function pdf(snap, path)
        created = from_epoch(snap.as_of)
        d = gpdf.document({ size: "letter", title: reports.pdf_safe("Market report: " + snap.product.name), author: "Market Router", creator: "Market Router", created: created })
        d = gpdf.add_page(d)
        width = 612 - 2 * d.margin
        for each line in split(reports.markdown(snap), chr(10))
            if starts_with(line, "| ") or starts_with(line, "|---") then
                continue
            end if
            if starts_with(line, "## Freshness") then
                d = reports._heading(d, width, "Freshness", 13)
                rows = []
                for each f in snap.freshness
                    rows = append(rows, { stage: reports.pdf_safe(string(f.stage_no) + " " + f.name), status: f.status, last: f.last_run })
                end for
                d = gpdf.table(d, rows, { columns: [{ name: "stage", heading: "Stage", width: 260 }, { name: "status", heading: "Status", width: 120 }, { name: "last", heading: "Last run", width: 90 }] })
            else if starts_with(line, "# ") then
                d = reports._heading(d, width, mid(line, 2, len(line)), 17)
            else if starts_with(line, "## ") then
                d = reports._heading(d, width, mid(line, 3, len(line)), 13)
            else if trim(line) = "" then
                d.cursor = { x: d.cursor.x, y: d.cursor.y - 4 }
            else
                d = gpdf.set_font(d, "Helvetica", 9.5)
                text = replace(replace(replace(line, "**", ""), "_(", "("), ")_", ")")
                if starts_with(text, "- ") then
                    text = "• " + mid(text, 2, len(text))
                end if
                if starts_with(text, "  - ") then
                    text = "    " + mid(text, 4, len(text))
                end if
                if starts_with(text, "_") and ends_with(text, "_") then
                    text = mid(text, 1, len(text) - 2)
                end if
                d = gpdf.paragraph(d, width, reports.pdf_safe(text))
            end if
        end for
        gpdf.save(d, path)
        return hex_encode(sha256(read(path)))
    end function

    function _heading(d, width, text, size)
        d.cursor = { x: d.cursor.x, y: d.cursor.y - 6 }
        d = gpdf.set_font(d, "Helvetica-Bold", size)
        d = gpdf.paragraph(d, width, reports.pdf_safe(text))
        return d
    end function

end library
