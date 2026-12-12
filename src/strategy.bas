' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' strategy -- the strategic configuration (design §9): organization defaults
' and a product's goals and constraints, visible inputs rather than hidden
' settings. Both levels set the same fields; a product's value overrides the
' organization's and the difference is shown. Each change is a new version
' row, never an edit; a stage run records the versions it was given.
library strategy

    load store from "store.bas"

    ' [field, label] in the order they are shown (§9.1, then §9.2).
    function fields()
        return [["desired_outcome", "Desired outcome"], ["readiness", "Product readiness"], ["timing", "Target timing"],
                ["budget_range", "Budget range"], ["support_capacity", "Team and support capacity"], ["support_tolerance", "Support tolerance"],
                ["markets", "Preferred markets and geographies"], ["excluded", "Excluded markets or channels"],
                ["deployment_constraints", "Deployment constraints"], ["pricing_constraints", "Pricing constraints"],
                ["sales_cycles", "Acceptable sales cycles"], ["revenue", "Preferred revenue characteristics"],
                ["constraints", "Legal, privacy, ethical and brand constraints"]]
    end function

    function outcomes()
        return ["revenue", "adoption", "feedback", "partnerships", "market_share"]
    end function

    ' The latest version at one level (product_id 0 is the organization's):
    ' { id, version_no, values } or nothing.
    function latest(db, organization_id, product_id)
        r = store.one(db, "select id, version_no, values_json, created_by, created_at from strategy_version where organization_id = $1 and product_id = $2 order by version_no desc limit 1", [organization_id, product_id])
        if is_nothing(r) then
            return nothing
        end if
        return { id: r.id, version_no: r.version_no, values: decode(r.values_json), created_by: r.created_by, created_at: r.created_at }
    end function

    ' The problems with `values`, empty when it can be stored.
    function problems(values)
        out = []
        names = []
        for each f in strategy.fields()
            names = append(names, f[0])
        end for
        for each k in keys(values)
            if not contains(names, k) then
                out = append(out, "'" + k + "' is not a strategy field (" + join(names, ", ") + ")")
            else if type(values[k]) != "string" then
                out = append(out, k + " is text")
            else if len(values[k]) > 1000 then
                out = append(out, k + " is longer than 1000 characters")
            end if
        end for
        if count(out) = 0 and has(values, "desired_outcome") and trim(values.desired_outcome) != "" and not contains(strategy.outcomes(), trim(values.desired_outcome)) then
            out = append(out, "desired_outcome is one of " + join(strategy.outcomes(), ", "))
        end if
        return out
    end function

    ' A new version at one level holding `values` merged over the latest:
    ' a field given as "" is cleared. Answers { version_no, changed }; the
    ' same values again make no version. The caller holds no transaction.
    function save(db, organization_id, product_id, values, actor)
        last = strategy.latest(db, organization_id, product_id)
        merged = {} if is_nothing(last) else last.values
        for each k in keys(values)
            v = trim(values[k])
            if v = "" then
                merged = remove_key(merged, k)
            else
                merged[k] = v
            end if
        end for
        ordered = {}
        for each f in strategy.fields()
            if has(merged, f[0]) then
                ordered[f[0]] = merged[f[0]]
            end if
        end for
        if not is_nothing(last) and json_encode(ordered) = json_encode(last.values) then
            return { version_no: last.version_no, changed: false }
        end if
        n = 1 if is_nothing(last) else last.version_no + 1
        id = store.insert_row(db, "insert into strategy_version (organization_id, product_id, version_no, values_json, created_by, created_at) values ($1, $2, $3, $4, $5, $6)",
            [organization_id, product_id, n, json_encode(ordered), actor, store.now_epoch()])
        return { version_no: n, changed: true }
    end function

    ' Both levels and the field-by-field result: { organization, product,
    ' effective: [{ field, label, value, source, overrides }], ref, text }.
    ' `ref` names the versions ("organization v2 · product v1", or "none");
    ' `text` is what a stage is given.
    function effective(db, organization_id, product_id)
        org = strategy.latest(db, organization_id, 0)
        prod = strategy.latest(db, organization_id, product_id) if product_id != 0 else nothing
        ov = {} if is_nothing(org) else org.values
        pv = {} if is_nothing(prod) else prod.values
        rows = []
        lines = []
        for each f in strategy.fields()
            k = f[0]
            if has(pv, k) then
                over = ov[k] if has(ov, k) and ov[k] != pv[k] else ""
                rows = append(rows, { field: k, label: f[1], value: pv[k], source: "product", overrides: over })
                lines = append(lines, "- " + f[1] + ": " + pv[k] + " (product" + ("; overrides the organization's: " + over if over != "" else "") + ")")
            else if has(ov, k) then
                rows = append(rows, { field: k, label: f[1], value: ov[k], source: "organization", overrides: "" })
                lines = append(lines, "- " + f[1] + ": " + ov[k] + " (organization)")
            end if
        end for
        refs = []
        if not is_nothing(org) then
            refs = append(refs, "organization v" + string(org.version_no))
        end if
        if not is_nothing(prod) then
            refs = append(refs, "product v" + string(prod.version_no))
        end if
        return { organization: org, product: prod, effective: rows, ref: join(refs, " · ") if count(refs) > 0 else "none",
                 text: join(lines, chr(10)) if count(lines) > 0 else "(none set)" }
    end function

end library
