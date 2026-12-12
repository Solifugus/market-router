' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Market Router -- the desktop workbench (design §7), an MCP client of the
' service. Every action is an mcp.call to a catalog operation (design §10.1);
' nothing here opens the database. src/workbench.bas holds what is shown and
' which operations each action calls.
'
'   gbasic src/gui.bas [--url URL] [--token-file FILE]
'   gbasic src/gui.bas --self-test [--capture PNG]
'                                         spawns a mock service, drives the
'                                         window offscreen, prints what it saw
'
' One stage at a time (§7.1): the Stages menu lists all twelve with a text
' glyph and the status in words; Alt+Left/Alt+Right and Alt+1..9 move; the
' header says "Step X of 12 — Name". Everything is reachable by keyboard.
load mcp
load config from "config.bas"
load bootstrap from "bootstrap.bas"
load sandbox from "sandbox.bas"
load workbench from "workbench.bas"

window wb( title: "Market Router", width: 1100, height: 720 )
    menu "Product"
        item act_new_product( label: "New product", shortcut: "Ctrl+N" )
        item act_revise( label: "Save brief as new version", shortcut: "Ctrl+S" )
        item act_approve_version( label: "Approve latest version", shortcut: "Ctrl+Shift+V" )
        separator()
        item act_report( label: "Make a report", shortcut: "Ctrl+Shift+M" )
        item act_handoff( label: "Hand off approved opportunities", shortcut: "Ctrl+Shift+H" )
        separator()
        item act_refresh( label: "Refresh", shortcut: "F5" )
        separator()
        item act_quit( label: "Quit", shortcut: "Ctrl+Q" )
    end menu
    menu "Stages"
        item stage_1( label: "1  Product Understanding", shortcut: "Alt+1" )
        item stage_2( label: "2  Value Mapping", shortcut: "Alt+2" )
        item stage_3( label: "3  Audience Discovery", shortcut: "Alt+3" )
        item stage_4( label: "4  Market Validation", shortcut: "Alt+4" )
        item stage_5( label: "5  Alternatives and Competition", shortcut: "Alt+5" )
        item stage_6( label: "6  Positioning and Segment Selection", shortcut: "Alt+6" )
        item stage_7( label: "7  Channel and Route Discovery", shortcut: "Alt+7" )
        item stage_8( label: "8  Commercialization Plan", shortcut: "Alt+8" )
        item stage_9( label: "9  Opportunity Discovery", shortcut: "Alt+9" )
        item stage_10( label: "10  Human Review and Handoff" )
        item stage_11( label: "11  Experiments and Activation" )
        item stage_12( label: "12  Monitoring and Learning" )
        separator()
        item act_prev( label: "Previous stage", shortcut: "Alt+Left" )
        item act_next( label: "Next stage", shortcut: "Alt+Right" )
    end menu
    menu "Stage"
        item act_run( label: "Run stage", shortcut: "Ctrl+R" )
        item act_contract( label: "Inspect contract", shortcut: "Ctrl+I" )
        item act_cancel( label: "Cancel run", shortcut: "Ctrl+Shift+X" )
    end menu
    menu "Finding"
        item act_approve( label: "Approve", shortcut: "Ctrl+Shift+A" )
        item act_reject( label: "Reject (needs a reason)", shortcut: "Ctrl+Shift+R" )
        item act_postpone( label: "Postpone", shortcut: "Ctrl+Shift+P" )
        item act_evidence( label: "Request evidence (needs a reason)", shortcut: "Ctrl+Shift+E" )
        separator()
        item act_conclude( label: "Conclude experiment (Reason: 'refuted: what you saw')", shortcut: "Ctrl+Shift+C" )
    end menu

    column( margin: 10, spacing: 6 )
        row( spacing: 8 )
            choice product( label: "Product" )
            stretch()
            button run( text: "Run stage", tip: "Ctrl+R" )
            button contract( text: "Inspect contract", tip: "Ctrl+I" )
        end row
        row( spacing: 8 )
            button go_prev( text: "◀", tip: "Previous stage (Alt+Left)" )
            button go_next( text: "▶", tip: "Next stage (Alt+Right)" )
            text header( label: "No product yet", grow: 1 )
        end row
        text stage_line( label: "" )
        text strip( label: "" )
        tabs pages
            tab "Findings"
                table findings to show shown
                    field kind( label: "Kind" )
                    field status( label: "Status" )
                    field evidence( label: "Evidence" )
                    field category( label: "Category" )
                    field title( label: "Finding" )
                end table
                memo detail( label: "" )
                row( spacing: 8 )
                    field reason( label: "Reason" )
                    button approve( text: "Approve", tip: "Ctrl+Shift+A" )
                    button reject( text: "Reject", tip: "Ctrl+Shift+R" )
                    button postpone( text: "Postpone", tip: "Ctrl+Shift+P" )
                    button evidence( text: "Request evidence", tip: "Ctrl+Shift+E" )
                    button conclude( text: "Conclude experiment", tip: "Ctrl+Shift+C; Reason holds 'supported', 'refuted' or 'inconclusive', a colon, and what was observed" )
                end row
            end tab
            tab "Product"
                field pname( label: "Name" )
                field plabel( label: "Version label" )
                text versions( label: "" )
                text goals( label: "" )
                memo brief( label: "The creator's brief" )
                row( spacing: 8 )
                    button create( text: "Create as a new product", tip: "Ctrl+N clears the form first" )
                    button revise( text: "Save brief as new version", tip: "Ctrl+S" )
                    button approve_version( text: "Approve latest version", tip: "Ctrl+Shift+V" )
                    stretch()
                end row
            end tab
        end tabs
    end column

    status
        text msg( label: "Ready" )
        stretch()
        text conn( label: "" )
    end status

    on product.changed
        choose_product()
    end on
    on findings.chosen
        show_finding()
    end on
    on act_new_product.pressed
        new_product_form()
    end on
    on create.pressed
        create_product()
    end on
    on act_revise.pressed
        revise_product()
    end on
    on revise.pressed
        revise_product()
    end on
    on act_approve_version.pressed
        approve_version()
    end on
    on approve_version.pressed
        approve_version()
    end on
    on act_report.pressed
        make_report()
    end on
    on act_handoff.pressed
        hand_off()
    end on
    on act_cancel.pressed
        cancel_run()
    end on
    on act_conclude.pressed
        conclude_experiment()
    end on
    on conclude.pressed
        conclude_experiment()
    end on
    on act_refresh.pressed
        refresh_all()
    end on
    on act_quit.pressed
        ui.stop()
    end on
    on act_prev.pressed
        move_stage(-1)
    end on
    on go_prev.pressed
        move_stage(-1)
    end on
    on act_next.pressed
        move_stage(1)
    end on
    on go_next.pressed
        move_stage(1)
    end on
    on act_run.pressed
        run_stage()
    end on
    on run.pressed
        run_stage()
    end on
    on act_contract.pressed
        inspect_contract()
    end on
    on contract.pressed
        inspect_contract()
    end on
    on act_approve.pressed
        decide_finding("approve")
    end on
    on approve.pressed
        decide_finding("approve")
    end on
    on act_reject.pressed
        decide_finding("reject")
    end on
    on reject.pressed
        decide_finding("reject")
    end on
    on act_postpone.pressed
        decide_finding("postpone")
    end on
    on postpone.pressed
        decide_finding("postpone")
    end on
    on act_evidence.pressed
        decide_finding("request_evidence")
    end on
    on evidence.pressed
        decide_finding("request_evidence")
    end on
    on stage_1.pressed
        goto_stage(1)
    end on
    on stage_2.pressed
        goto_stage(2)
    end on
    on stage_3.pressed
        goto_stage(3)
    end on
    on stage_4.pressed
        goto_stage(4)
    end on
    on stage_5.pressed
        goto_stage(5)
    end on
    on stage_6.pressed
        goto_stage(6)
    end on
    on stage_7.pressed
        goto_stage(7)
    end on
    on stage_8.pressed
        goto_stage(8)
    end on
    on stage_9.pressed
        goto_stage(9)
    end on
    on stage_10.pressed
        goto_stage(10)
    end on
    on stage_11.pressed
        goto_stage(11)
    end on
    on stage_12.pressed
        goto_stage(12)
    end on
end window

' ---- the service ---------------------------------------------------------------

' One catalog operation over MCP: { ok, data, message }. A refusal's JSON is
' read for its outcome; a lost connection is said, never raised into Qt.
function call_op(op, args)
    on error goto next
    part = mcp.call(G.mcp, workbench.tool(op), args)
    e = error
    on error stop
    if e then
        return { ok: false, data: nothing, message: "the service did not answer: " + e.message }
    end if
    body = try_decode(string(part.content))
    if part.is_error then
        message = string(part.content)
        if body.ok and is_record(body.value) then
            message = string(default(body.value["outcome"], "refused")) + ": " + string(default(body.value["message"], ""))
        end if
        return { ok: false, data: nothing, message: message }
    end if
    return { ok: true, data: body.value if body.ok else part.content, message: "" }
end function

function say(text)
    G.said = text
    wb.set("msg", "text", text)
    return nothing
end function

' ---- what is shown -----------------------------------------------------------------

function refresh_all()
    load_products()
    show_stage(G.stage_no)
    return nothing
end function

function load_products()
    r = call_op("product.list", {})
    if not r.ok then
        say(r.message)
        return nothing
    end if
    G.products = r.data.products
    names = []
    at = 0
    for each p, i in G.products
        names = append(names, p.name + " (v" + string(p.version_no) + ")")
        if p.id = G.product_id then
            at = i
        end if
    end for
    G.loading = true
    n = wb.options("product", names)
    if count(names) > 0 then
        G.product_id = G.products[at].id
        wb.set("product", "index", at)
    end if
    G.loading = false
    return nothing
end function

function choose_product()
    if G.loading then
        return nothing
    end if
    at = number(wb.read("product", "index"))
    if at >= 0 and at < count(G.products) then
        G.product_id = G.products[at].id
        show_stage(1)
    end if
    return nothing
end function

function goto_stage(no)
    show_stage(no)
    return nothing
end function

function move_stage(delta)
    no = G.stage_no + delta
    if no < 1 or no > 12 then
        say("There is no stage " + string(no) + ".")
        return nothing
    end if
    show_stage(no)
    return nothing
end function

' The stage header, its status line, the Stages menu, the strip and the
' findings table, for the current product.
function show_stage(no)
    G.stage_no = no
    if G.product_id = 0 then
        wb.set("header", "text", "No product yet")
        return nothing
    end if
    p = call_op("product.get", { product_id: G.product_id })
    if not p.ok then
        say(p.message)
        return nothing
    end if
    G.stages = p.data.stages
    G.versions = p.data.versions
    wb.write("pname", p.data.name)
    wb.write("versions", workbench.versions_line(p.data.versions))
    g = call_op("strategy.get", { product_id: G.product_id })
    wb.write("goals", workbench.strategy_line(g.data) if g.ok else g.message)
    if G.brief_for != G.product_id then
        wb.write("brief", p.data.brief)
        G.brief_for = G.product_id
    end if
    draft = workbench.latest_draft(p.data.versions)
    wb.set("approve_version", "enabled", not is_nothing(draft))
    for each s in G.stages
        wb.set("stage_" + string(s.no), "text", workbench.stage_label(s))
    end for
    wb.set("strip", "text", workbench.strip(G.stages, no))
    st = call_op("stage.status", { product_id: G.product_id, stage_no: no })
    if st.ok then
        wb.set("header", "text", workbench.header(no, st.data.name))
        wb.set("stage_line", "text", workbench.stage_line(st.data))
    end if
    refresh_findings()
    return nothing
end function

function refresh_findings()
    fl = call_op("finding.list", { product_id: G.product_id, stage_no: G.stage_no })
    while count(shown) > 0
        gone = take_first(shown)
    end while
    if fl.ok then
        for each r in workbench.rows(fl.data.findings)
            append(shown, r)
        end for
    end if
    drew = wb.refresh("findings")
    fitted = wb.invoke("findings", "fit_columns")
    wb.write("detail", "")
    return nothing
end function

function chosen_id()
    at = wb.selected("findings")
    if is_unknown(at) or is_nothing(at) then
        return 0
    end if
    return shown[at].id
end function

function show_finding()
    id = chosen_id()
    if id = 0 then
        return nothing
    end if
    f = call_op("finding.get", { finding_id: id })
    if f.ok then
        wb.write("detail", workbench.finding_text(f.data))
        wb.set("conclude", "enabled", f.data.category = "experiment")
    else
        say(f.message)
    end if
    return nothing
end function

' ---- what is done ------------------------------------------------------------------

function run_stage()
    if G.product_id = 0 then
        say("Choose a product first.")
        return nothing
    end if
    r = call_op("stage.run", { product_id: G.product_id, stage_no: G.stage_no })
    if not r.ok then
        say("Run refused: " + r.message)
        return nothing
    end if
    G.run_id = r.data.run_id
    say("Run " + string(r.data.run_id) + " of stage " + string(G.stage_no) + " " + r.data.status + ".")
    show_stage(G.stage_no)
    return nothing
end function

' The pump's mirror: while a run is live, ask how it is doing.
function poll()
    if G.run_id = 0 then
        return nothing
    end if
    s = call_op("run.status", { run_id: G.run_id })
    if not s.ok then
        say(s.message)
        return nothing
    end if
    if s.data.finished then
        done = G.run_id
        G.run_id = 0
        show_stage(G.stage_no)
        say("Run " + string(done) + " " + s.data.status + (": " + string(s.data["failure"]) if not is_nothing(default(s.data["failure"], nothing)) else "") + ".")
    else
        say("Run " + string(G.run_id) + " " + s.data.status + "…")
    end if
    return nothing
end function

function decide_finding(action)
    at = wb.selected("findings")
    id = chosen_id()
    if id = 0 then
        say("Choose a finding first.")
        return nothing
    end if
    why = trim(wb.read("reason"))
    if contains(["reject", "request_evidence"], action) and why = "" then
        say("Type a reason first: " + replace(action, "_", " ") + " keeps one.")
        drew = wb.invoke("reason", "focus")
        return nothing
    end if
    args = { finding_id: id, action: action }
    if why != "" then
        args.reason = why
    end if
    r = call_op("finding.decide", args)
    if not r.ok then
        say(r.message)
        return nothing
    end if
    wb.write("reason", "")
    refresh_findings()
    wb.select("findings", at)
    if r.data.prior_status = r.data.status then
        say("Finding " + string(id) + ": " + replace(action, "_", " ") + " recorded; still " + r.data.status + ".")
    else
        say("Finding " + string(id) + ": " + r.data.prior_status + " -> " + r.data.status + ".")
    end if
    return nothing
end function

' An approved experiment's result, typed in the Reason field as
' "refuted: what was observed" (supported, refuted or inconclusive).
function conclude_experiment()
    at = wb.selected("findings")
    id = chosen_id()
    if id = 0 then
        say("Choose an experiment first.")
        return nothing
    end if
    text = trim(wb.read("reason"))
    colon = find(text, ":")
    if is_nothing(colon) then
        say("Type the result in Reason first: 'supported: …', 'refuted: …' or 'inconclusive: …', then what was observed.")
        drew = wb.invoke("reason", "focus")
        return nothing
    end if
    r = call_op("experiment.conclude", { finding_id: id, result: lower(trim(left(text, colon))), summary: trim(mid(text, colon + 1, len(text))) })
    if not r.ok then
        say(r.message)
        return nothing
    end if
    wb.write("reason", "")
    refresh_findings()
    wb.select("findings", at)
    say("Experiment " + string(id) + " concluded " + r.data.result + "; evidence on " + string(count(r.data.evidence_on)) + " findings it tested.")
    return nothing
end function

function cancel_run()
    if G.run_id = 0 then
        say("No run of this window is in progress.")
        return nothing
    end if
    r = call_op("run.cancel", { run_id: G.run_id })
    say("Cancel run " + string(G.run_id) + ": " + (r.data.status if r.ok else r.message) + ".")
    return nothing
end function

' ---- the Product tab ---------------------------------------------------------------

function new_product_form()
    wb.set("pages", "index", 1)
    wb.write("pname", "")
    wb.write("plabel", "")
    wb.write("brief", "")
    drew = wb.invoke("pname", "focus")
    say("Name the product and paste the creator's brief, then Create.")
    return nothing
end function

function create_product()
    r = call_op("product.create", { name: trim(wb.read("pname")), brief: wb.read("brief"), label: trim(wb.read("plabel")) })
    if not r.ok then
        say("Not created: " + r.message)
        return nothing
    end if
    G.product_id = r.data.product_id
    G.brief_for = r.data.product_id
    load_products()
    show_stage(1)
    say("Created " + trim(wb.read("pname")) + " as product " + string(r.data.product_id) + "; version 1 is a draft.")
    return nothing
end function

function revise_product()
    if G.product_id = 0 then
        say("Choose a product first.")
        return nothing
    end if
    r = call_op("product.revise", { product_id: G.product_id, brief: wb.read("brief"), label: trim(wb.read("plabel")) })
    if not r.ok then
        say("Not saved: " + r.message)
        return nothing
    end if
    load_products()
    show_stage(G.stage_no)
    say("Saved version " + string(r.data.version_no) + " as a draft; approve it to make it the product's truth.")
    return nothing
end function

function approve_version()
    draft = workbench.latest_draft(G.versions)
    if is_nothing(draft) then
        say("There is no draft version to approve.")
        return nothing
    end if
    r = call_op("product_version.approve", { product_version_id: draft.id })
    if not r.ok then
        say("Not approved: " + r.message)
        return nothing
    end if
    show_stage(G.stage_no)
    stale = "" if count(r.data.stale_stages) = 0 else "; stale now: stages " + join(r.data.stale_stages, ", ") + " (" + string(count(r.data.stale_findings)) + " findings)"
    say("Approved version " + string(r.data.version_no) + stale + ".")
    return nothing
end function

function make_report()
    if G.product_id = 0 then
        say("Choose a product first.")
        return nothing
    end if
    r = call_op("report.create", { product_id: G.product_id })
    if not r.ok then
        say("No report: " + r.message)
        return nothing
    end if
    k = r.data.counts
    say("Report " + string(r.data.report_id) + ": " + string(k.approved) + " approved, " + string(k.provisional) + " provisional, " + string(k.unresolved) + " unresolved; " + file_name(r.data.pdf_path) + " and .md in the state directory.")
    return nothing
end function

function hand_off()
    if G.product_id = 0 then
        say("Choose a product first.")
        return nothing
    end if
    r = call_op("handoff.export", { product_id: G.product_id })
    if not r.ok then
        say("Nothing handed off: " + r.message)
        return nothing
    end if
    say("Handed " + string(r.data.tasks) + " opportunities to WorkSplicer in " + file_name(r.data.path) + ".")
    return nothing
end function

function inspect_contract()
    c = call_op("contract.get", { stage_no: G.stage_no })
    if not c.ok then
        say(c.message)
        return nothing
    end if
    wb.set("pages", "index", 0)
    wb.write("detail", workbench.contract_text(c.data))
    say("Contract for stage " + string(G.stage_no) + ".")
    return nothing
end function

' ---- starting ------------------------------------------------------------------------

function flag_value(argv, flag, fallback)
    for each a, i in argv
        if a = flag and i + 1 < count(argv) then
            return argv[i + 1]
        end if
    end for
    return fallback
end function

function open_service(url, token, client)
    G.mcp = mcp.connect({ transport: "http", url: url, headers: { Authorization: "Bearer " + token }, client: client })
    if wb.is_open() then
        wb.set("conn", "text", url)
    end if
    return nothing
end function

' The service in a child process on a free port, from this checkout.
function spawn_service(here, state)
    child = process.start({ command: "gbasic", args: ["--line-buffered", join_path(here, "main.bas"), "serve", "--port", "0"], env: { MARKET_ROUTER_STATE: state } })
    banner = ""
    started = monotonic()
    while find(banner, "/mcp") = nothing and monotonic() - started < 30
        c = child.read()
        banner = banner + c.stdout
        if not child.poll().running then
            error "the service exited: " + banner + c.stderr
        end if
        sleep(0.05)
    end while
    m = match(banner, "http://127\\.0\\.0\\.1:([0-9]+)")
    return { child: child, url: "http://127.0.0.1:" + m.groups[0] + "/mcp" }
end function

function cells_of(at)
    return wb.cell("findings", at, "kind") + " | " + wb.cell("findings", at, "status") + " | " + wb.cell("findings", at, "category") + " | " + wb.cell("findings", at, "title")
end function

function wait_for_run()
    started = monotonic()
    while G.run_id != 0 and monotonic() - started < 30
        sleep(0.2)
        poll()
    end while
    return nothing
end function

' Drive the window as a person would, by keyboard, and print what it shows.
function self_test(cfg)
    x = sandbox.require(cfg, "gui.bas --self-test")
    here = directory_name(program_file())
    b = bootstrap.prepare(cfg)
    svc = spawn_service(here, cfg.state_dir)
    open_service(svc.url, bootstrap.local_token(cfg), "workbench-self-test")
    brief{file} = join_path(join_path(directory_name(here), "tests"), "fixtures/brief_dbman.md")
    made = call_op("product.create", { name: "DBman", brief: read(brief) })
    print "seeded: " + string(made.ok)

    ui.open(wb)
    wb.set("conn", "text", svc.url)
    refresh_all()
    print "product: " + wb.read("product") + "; header: " + wb.read("header", "text")
    print "line: " + wb.read("stage_line", "text")
    print "strip: " + wb.read("strip", "text")
    entries = []
    for each m in wb.menus(1)
        entries = append(entries, "---" if is_unknown(m) else m)
    end for
    print "Stages menu: " + join(entries, " | ")
    print "rows: " + string(count(shown))

    print "Ctrl+R: " + string(wb.key("findings", "Ctrl+R")) + " -> " + G.said
    wait_for_run()
    print "after the run: " + G.said
    print "line: " + wb.read("stage_line", "text")
    print "stage 1 in the menu: " + wb.read("stage_1", "text")
    print "rows: " + string(count(shown)) + "; first: " + cells_of(0)

    x = wb.key("findings", "Alt+Right")
    print "Alt+Right: " + wb.read("header", "text") + " rows " + string(count(shown)) + " line " + wb.read("stage_line", "text")
    x = wb.key("findings", "Ctrl+R")
    print "Ctrl+R on stage 2: " + G.said
    wait_for_run()
    print "  then: " + G.said + " rows " + string(count(shown)) + "; " + wb.read("stage_2", "text")
    x = wb.key("findings", "Alt+1")
    print "Alt+1: " + wb.read("header", "text")
    wb.select("findings", 0)
    print "detail: " + split(wb.read("detail"), chr(10))[0]
    print "Ctrl+Shift+A: " + string(wb.key("findings", "Ctrl+Shift+A")) + " -> " + G.said + " row shows " + wb.cell("findings", 0, "status")
    wb.select("findings", 1)
    x = wb.key("findings", "Ctrl+Shift+R")
    print "reject, no reason: " + G.said + " focus on reason " + string(wb.read("reason", "focused"))
    wb.write("reason", "not what the brief says")
    x = wb.key("findings", "Ctrl+Shift+R")
    print "reject: " + G.said + " row shows " + wb.cell("findings", 1, "status") + "; reason field now '" + wb.read("reason") + "'"
    wb.select("findings", 2)
    x = wb.key("findings", "Ctrl+Shift+P")
    print "postpone: " + G.said
    wb.select("findings", 3)
    wb.write("reason", "which engines exactly?")
    x = wb.key("findings", "Ctrl+Shift+E")
    print "request evidence: " + G.said
    wb.select("findings", 1)
    if G.capture != "" then
        shot = wb.capture(G.capture)
    end if
    print "rejected detail: " + json_encode(slice(split(wb.read("detail"), chr(10)), 2, 2))

    x = wb.key("findings", "Ctrl+I")
    print "Ctrl+I: " + G.said + " " + split(wb.read("detail"), chr(10))[0]
    x = wb.key("findings", "Alt+Left")
    print "Alt+Left: " + wb.read("header", "text")
    x = wb.key("findings", "Alt+Left")
    print "Alt+Left again: " + G.said
    x = wb.key("findings", "Alt+9")
    print "Alt+9: " + wb.read("header", "text")
    x = wb.key("findings", "F5")
    print "F5: " + wb.read("header", "text") + "; strip " + wb.read("strip", "text")

    x = wb.key("findings", "Ctrl+Shift+X")
    print "Ctrl+Shift+X: " + G.said
    x = wb.key("findings", "Ctrl+Shift+H")
    print "Ctrl+Shift+H: " + G.said
    x = wb.key("findings", "Ctrl+Shift+M")
    print "Ctrl+Shift+M: " + replace(G.said, regex("[0-9]+ approved, [0-9]+ provisional, [0-9]+ unresolved"), "<counts>")

    ' The Product tab: a second product, then a new version of the first.
    x = wb.key("findings", "Ctrl+N")
    print "Ctrl+N: tab " + string(wb.read("pages", "index")) + ", name field focused " + string(wb.read("pname", "focused")) + " -> " + G.said
    wb.write("pname", "Transward")
    wb.write("brief", "A route planner for small delivery fleets that reads orders and plans the day.")
    wb.invoke("create", "press")
    print "create: " + G.said + " products now " + string(count(G.products)) + ": " + wb.read("product")
    print "  " + wb.read("versions", "text") + "; approve enabled " + string(wb.read("approve_version", "enabled"))
    print "  " + wb.read("goals", "text")
    wb.set("product", "index", 0)
    print "back to: " + wb.read("product") + " " + wb.read("header", "text") + " brief starts '" + left(replace(wb.read("brief"), chr(10), " "), 30) + "'"
    wb.invoke("approve_version", "press")
    print "approve v1: " + G.said
    x = wb.key("brief", "Ctrl+S")
    print "Ctrl+S unchanged: " + G.said
    wb.write("brief", wb.read("brief") + chr(10) + "It now also converts ETL jobs between tools.")
    wb.write("plabel", "etl")
    x = wb.key("brief", "Ctrl+S")
    print "Ctrl+S: " + G.said + " " + wb.read("versions", "text")
    x = wb.key("brief", "Ctrl+Shift+V")
    print "Ctrl+Shift+V: " + G.said
    print "  stage 1 in the menu: " + wb.read("stage_1", "text") + "; line " + wb.read("stage_line", "text")
    print "  strip " + wb.read("strip", "text") + "; approve enabled " + string(wb.read("approve_version", "enabled"))

    ' On the second product, untouched by the decisions above: Stages 1-9
    ' and 11 on the mock, then an experiment concluded by keyboard.
    wb.set("product", "index", 1)
    for each no in [1, 2, 3, 4, 5, 6, 7, 8, 9, 11]
        goto_stage(no)
        x = wb.key("findings", "Ctrl+R")
        wait_for_run()
        if not starts_with(G.said, "Run ") or contains(G.said, "failed") then
            print "  stage " + string(no) + ": " + G.said
        end if
    end for
    print "stage 11: " + wb.read("header", "text") + " rows " + string(count(shown))
    row = 0
    for each f, i in shown
        if f.category = "experiment" then
            row = i
        end if
    end for
    wb.select("findings", 1 - row)
    print "conclude button on " + shown[1 - row].category + ": " + string(wb.read("conclude", "enabled"))
    wb.select("findings", row)
    print "conclude button on " + shown[row].category + ": " + string(wb.read("conclude", "enabled"))
    x = wb.key("findings", "Ctrl+Shift+C")
    print "conclude, no result: " + G.said
    wb.write("reason", "refuted: No paid seat from 41 trials.")
    x = wb.key("findings", "Ctrl+Shift+C")
    print "conclude before approval: " + G.said
    x = wb.key("findings", "Ctrl+Shift+A")
    wb.write("reason", "maybe: unclear")
    x = wb.key("findings", "Ctrl+Shift+C")
    print "conclude, odd result: " + G.said
    wb.write("reason", "Refuted: No paid seat from 41 trials.")
    x = wb.key("findings", "Ctrl+Shift+C")
    print "Ctrl+Shift+C: " + G.said + " reason field now '" + wb.read("reason") + "'"

    mcp.close(G.mcp)
    stopped = process.stop(svc.child, { force_after: 3 })
    print "service stopped: " + string(not stopped.running)
    wb.close()
    return 0
end function

program main( args )
    cfg = config.build()
    G = { mcp: nothing, product_id: 0, stage_no: 1, stages: [], products: [], versions: [], brief_for: 0, run_id: 0, said: "", loading: false, capture: flag_value(args, "--capture", "") }
    shown = []
    if not ui.can_display() then
        print to error "market-router gui: no display (set QT_QPA_PLATFORM=offscreen to run headless)"
        exit(69)
    end if
    if contains(args, "--self-test") then
        exit(self_test(cfg))
    end if
    url = flag_value(args, "--url", "http://127.0.0.1:" + string(cfg.port) + "/mcp")
    token_file{file} = flag_value(args, "--token-file", cfg.token_path)
    if not exists(token_file) then
        print to error "market-router gui: no token at " + string(token_file) + " (run `make init`, or pass --token-file)"
        exit(66)
    end if
    ui.open(wb)
    on error goto next
    open_service(url, trim(read(token_file)), "market-router-gui")
    if error then
        say("The service at " + url + " did not answer. Start it with `make serve`, then press F5.")
    else
        refresh_all()
    end if
    on error stop

    beat = timer.every(1)
    watch(timer.ticks)
        while count(timer.ticks) > 0
            tk = take_first(timer.ticks)
            on error goto next
            poll()
            if error then
                say("poll: " + error.message)
            end if
        end while
    end watch
    ui.run()
end program
