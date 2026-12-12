' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' workbench -- what the desktop GUI (src/gui.bas) shows and does, as data,
' with no window and no connection: the actions and the catalog operations
' each one calls, the status glyphs, and the text of the header, the stage
' menu, the findings table and the detail pane. Pure, so parity_test and the
' GUI read the same table and a test reads it without a display.
library workbench

    ' Every action the GUI offers, the shortcut it answers to, and the
    ' catalog operations it calls. A GUI action is an MCP call by
    ' construction (design §10.1); parity_test holds every `ops` name here
    ' to ops.catalog().
    function actions()
        return [
            { name: "refresh", label: "Refresh", shortcut: "F5", ops: ["product.list", "product.get", "strategy.get", "finding.list", "stage.status"] },
            { name: "prev", label: "Previous stage", shortcut: "Alt+Left", ops: ["stage.status", "finding.list"] },
            { name: "next", label: "Next stage", shortcut: "Alt+Right", ops: ["stage.status", "finding.list"] },
            { name: "goto_stage", label: "Stage 1-9", shortcut: "Alt+1 .. Alt+9", ops: ["stage.status", "finding.list"] },
            { name: "choose_finding", label: "Choose a finding", shortcut: "", ops: ["finding.get"] },
            { name: "run", label: "Run stage", shortcut: "Ctrl+R", ops: ["stage.run", "run.status"] },
            { name: "approve", label: "Approve", shortcut: "Ctrl+Shift+A", ops: ["finding.decide"] },
            { name: "reject", label: "Reject", shortcut: "Ctrl+Shift+R", ops: ["finding.decide"] },
            { name: "postpone", label: "Postpone", shortcut: "Ctrl+Shift+P", ops: ["finding.decide"] },
            { name: "request_evidence", label: "Request evidence", shortcut: "Ctrl+Shift+E", ops: ["finding.decide"] },
            { name: "conclude_experiment", label: "Conclude experiment", shortcut: "Ctrl+Shift+C", ops: ["experiment.conclude"] },
            { name: "inspect_contract", label: "Inspect contract", shortcut: "Ctrl+I", ops: ["contract.get"] },
            { name: "cancel_run", label: "Cancel run", shortcut: "Ctrl+Shift+X", ops: ["run.cancel"] },
            { name: "new_product", label: "New product", shortcut: "Ctrl+N", ops: ["product.create", "product.list"] },
            { name: "revise_product", label: "Save brief as new version", shortcut: "Ctrl+S", ops: ["product.revise", "product.get"] },
            { name: "approve_version", label: "Approve latest version", shortcut: "Ctrl+Shift+V", ops: ["product_version.approve", "product.get"] },
            { name: "handoff", label: "Hand off approved opportunities", shortcut: "Ctrl+Shift+H", ops: ["handoff.export"] },
            { name: "report", label: "Make a report", shortcut: "Ctrl+Shift+M", ops: ["report.create"] }
        ]
    end function

    ' The Product tab's line about versions, and the latest draft, if any.
    function versions_line(versions)
        out = []
        for each v in versions
            out = append(out, "v" + string(v.version_no) + " " + v.status + (" (" + v.label + ")" if v.label != "" else ""))
        end for
        return "Versions: " + join(out, " · ")
    end function

    ' The Product tab's line about the strategic configuration (design §9),
    ' set over MCP with strategy.set_goals and strategy.set_defaults.
    function strategy_line(st)
        if count(st.effective) = 0 then
            return "Strategic configuration: none set (strategy.set_goals over MCP)."
        end if
        parts = []
        for each r in st.effective
            parts = append(parts, r.label + ": " + r.value + (" [product]" if r.source = "product" else ""))
        end for
        return "Strategic configuration (" + st.ref + "): " + join(parts, " · ")
    end function

    function latest_draft(versions)
        found = nothing
        for each v in versions
            if v.status = "draft" then
                found = v
            end if
        end for
        return found
    end function

    function action(name)
        for each a in workbench.actions()
            if a.name = name then
                return a
            end if
        end for
        return nothing
    end function

    ' MCP publishes `.` as `_` (src/mcpserver.bas).
    function tool(op)
        return replace(op, ".", "_")
    end function

    ' ---- status, shown in text as well as anywhere colour may go (§7.4) --------

    function glyph(status)
        g = { "Not Started": "[ ]", "In Progress": "[~]", "Needs Review": "[?]", "Approved": "[+]", "Stale": "[!]", "Blocked": "[#]", "Failed": "[x]" }
        return string(default(g[status], "[ ]"))
    end function

    ' A Stages menu entry: number, glyph, name and the status in words.
    function stage_label(st)
        return string(st.no) + "  " + workbench.glyph(st.status) + "  " + st.name + " (" + st.status + ")"
    end function

    function header(no, name)
        return "Step " + string(no) + " of 12 — " + name
    end function

    ' The line under the header: status, why it is stale, contract, last run.
    function stage_line(st)
        parts = [workbench.glyph(st.status) + " " + st.status]
        if not is_nothing(default(st["stale_reason"], nothing)) then
            parts = append(parts, "stale: " + string(st["stale_reason"]))
        end if
        if not is_nothing(default(st["contract_version_no"], nothing)) then
            parts = append(parts, "contract v" + string(st["contract_version_no"]))
        else
            parts = append(parts, "no active contract")
        end if
        lr = st["last_run"]
        if is_record(lr) then
            parts = append(parts, "last run " + string(lr.id) + " " + lr.status + " on " + lr.provider + (" ($" + string(lr.cost_usd) + ")" if not is_nothing(lr.cost_usd) else ""))
        else
            parts = append(parts, "never run")
        end if
        return join(parts, " · ")
    end function

    ' The twelve markers of the progress strip: each stage's number and glyph.
    function strip(stages, current)
        out = []
        for each s in stages
            mark = workbench.glyph(s.status)
            out = append(out, (">" if s.no = current else "") + string(s.no) + mark)
        end for
        return join(out, " ")
    end function

    ' ---- findings ---------------------------------------------------------------

    ' The table's rows: what each column shows, in words.
    function rows(findings)
        out = []
        for each f in findings
            out = append(out, { id: f.id, kind: f.kind, status: f.status, category: f.category, title: f.title, evidence: string(f.evidence_count) })
        end for
        return out
    end function

    ' The detail pane for one finding.
    function finding_text(f)
        lines = [f.title, "", f.kind + " · " + f.status + " · " + f.category + " · key " + f.key + " · confidence " + string(default(f["confidence"], "—"))]
        if not is_nothing(default(f["status_reason"], nothing)) then
            lines = append(lines, "Reason: " + string(f["status_reason"]))
        end if
        if not is_nothing(default(f["stale_reason"], nothing)) and f.status = "Stale" then
            lines = append(lines, "Stale: " + string(f["stale_reason"]))
        end if
        lines = append(lines, "")
        lines = append(lines, f.body)
        lines = append(lines, "")
        lines = append(lines, "Evidence (" + string(count(f.evidence)) + "):")
        for each e in f.evidence
            lines = append(lines, "  " + e.relation + ": " + e.title + " <" + e.url + ">")
        end for
        if count(f.decisions) > 0 then
            lines = append(lines, "Decisions:")
            for each d in f.decisions
                lines = append(lines, "  " + d.action + " by " + d.decided_by + ": " + d.prior_status + " -> " + d.new_status + (" (" + d.reason + ")" if d.reason != "" else ""))
            end for
        end if
        return join(lines, chr(10))
    end function

    ' The detail pane for a stage's contract.
    function contract_text(c)
        a = c["active"]
        if not is_record(a) then
            return "Stage " + string(c.stage_no) + " has no active contract."
        end if
        lines = ["Contract " + a.key + " v" + string(a.version_no) + " (" + a.status + ")", "task class " + a.task_class + " · tools " + a.tools_json + " · max $" + a.max_cost_usd + " · max turns " + string(a.max_turns), "", "Versions:"]
        for each v in c.versions
            lines = append(lines, "  v" + string(v.version_no) + " " + v.status)
        end for
        lines = append(lines, "")
        lines = append(lines, a.instruction_md)
        return join(lines, chr(10))
    end function

end library
