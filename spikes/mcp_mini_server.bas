' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Companion to mcp_ui_client.bas: the smallest gBASIC MCP server over
' Streamable HTTP. One tool, echo.say. Bearer token "spike". Prints its port
' on the first line; run it with --line-buffered so the parent sees it.
'
' Run:  gbasic --line-buffered spikes/mcp_mini_server.bas

load web
load mcp
load tools

function say(args)
    return "echo: " + string(args.text)
end function

function declaration()
    ts = tools.define("spike", [
        { name: "echo.say", describe: "Answer the text given, prefixed with echo:",
          params: [ { name: "text", type: "string", describe: "what to echo", required: true } ],
          reads: [], mutates: [], fn: say }
    ])
    return mcp.server(ts, {})
end function

function options()
    return { name: "spike", version: "1", origins: [],
             session_secret: "spike-session-secret-of-at-least-32-bytes-long" }
end function

function answer(req)
    auth = default(req.headers["authorization"], "")
    if auth != "Bearer spike" then
        return { status: 401, body: json_encode({ error: "unauthorized" }) }
    end if
    return mcp.handle_http(declaration(), options(), req)
end function

server rpc( port: 0 )
    post "/mcp"( req )
        return answer(req)
    end post
    get "/mcp"( req )
        return answer(req)
    end get
    delete "/mcp"( req )
        return answer(req)
    end delete
end server

program main(args)
    h = web.serve(rpc)
    print string(h.port)
end program
