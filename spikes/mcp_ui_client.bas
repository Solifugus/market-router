' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Spike 2: a `window` program as an MCP client over HTTP of a gBASIC MCP
' server in ANOTHER process (spikes/mcp_mini_server.bas, started here).
' A timer clicks the button; the handler calls the remote tool and shows the
' answer in the field; the timer keeps ticking throughout.
'
' Run:  QT_QPA_PLATFORM=offscreen gbasic spikes/mcp_ui_client.bas

load mcp

window client( title: "MCP client spike", width: 420, height: 160 )
    column( margin: 10, spacing: 8 )
        field answer( label: "Answer" )
        row
            stretch()
            button go( text: "Call echo.say" )
        end row
    end column

    ' The handler reaches G by name: a global assigned in main.
    on go.pressed
        part = mcp.call(G.mcp, "echo.say", { text: "hello from the window" })
        G.calls = G.calls + 1
        G.last = part
        client.write("answer", string(part.content))
    end on
end window

' Wait for the child's first line: its port.
function read_port(child)
    buf = ""
    t0 = monotonic()
    while find(buf, chr(10)) = nothing
        out = child.read()
        buf = buf + out.stdout
        st = child.poll()
        if not st.running then
            error "server exited early: " + out.stderr
        end if
        if monotonic() - t0 > 10 then
            error "server printed no port in 10 s"
        end if
        sleep(0.05)
    end while
    return number(trim(mid(buf, 0, find(buf, chr(10)))))
end function

program main(args)
    if not ui.can_display() then
        print "VERDICT: FAIL no display (set QT_QPA_PLATFORM=offscreen)"
        return
    end if
    here = directory_name(program_file())
    child = process.start({ command: "gbasic", args: ["--line-buffered", join_path(here, "mcp_mini_server.bas")] })
    port = read_port(child)
    url = "http://127.0.0.1:" + string(port) + "/mcp"
    print "server port: " + string(port)

    G = { mcp: unknown, calls: 0, last: unknown, ticks: 0, clicked: false }
    ui.open(client)

    t0 = monotonic()
    G.mcp = mcp.connect({ transport: "http", url: url, headers: { Authorization: "Bearer spike" }, client: "spike-ui" })
    names = []
    for each t in mcp.tools_of(G.mcp)
        append(names, t.name)
    end for
    print "connected in " + string(round(monotonic() - t0, 3)) + " s; tools: " + join(names, ",")

    beat = timer.every(0.1)
    watch(timer.ticks)
        while count(timer.ticks) > 0
            ev = take_first(timer.ticks)
            G.ticks = G.ticks + 1
            if G.ticks = 3 and not G.clicked then
                G.clicked = true
                client.click("go")
            end if
            if G.ticks >= 8 then
                stopped = timer.stop(beat)
                ui.stop()
            end if
        end while
    end watch
    ui.run()

    shown = client.read("answer")
    print "field shows: " + shown
    print "calls made: " + string(G.calls) + "; ticks: " + string(G.ticks)
    print "result part: " + string(G.last)
    mcp.close(G.mcp)
    st = process.stop(child, { force_after: 2 })
    print "server stopped: running=" + string(st.running)

    ok = shown = "echo: hello from the window" and G.calls = 1 and G.ticks >= 8 and names = ["echo.say"]
    print "VERDICT: " + ("PASS" if ok else "FAIL") + " ui window called echo.say over MCP/HTTP in another process; field=" + shown + "; timer ticked " + string(G.ticks) + " times (window stayed responsive)"
end program
