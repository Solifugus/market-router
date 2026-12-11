' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' Over loopback: the real service in another process, reached as the GUI will
' reach it -- mcp.connect over HTTP with the bearer token the installation
' wrote -- and the pump completing a mock run on its own timer.
load mcp
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/loopback_test.bas")
b = bootstrap.prepare(cfg)
token = bootstrap.local_token(cfg)

child = process.start({ command: "gbasic", args: ["--line-buffered", "src/main.bas", "serve", "--port", "0"], env: { MARKET_ROUTER_STATE: cfg.state_dir } })
banner = ""
started = monotonic()
while find(banner, "/mcp") = nothing and monotonic() - started < 30
    c = child.read()
    banner = banner + c.stdout
    s = child.poll()
    if not s.running then
        print "server exited early: " + banner + c.stderr
        exit(1)
    end if
    sleep(0.05)
end while
m = match(banner, "http://127\\.0\\.0\\.1:([0-9]+)")
if is_unknown(m) then
    print "no port in banner: " + banner
    exit(1)
end if
url = "http://127.0.0.1:" + m.groups[0] + "/mcp"

' Without the token, nothing.
load webclient
denied = webclient.request({ url: url, method: "POST", headers: { "content-type": "application/json", accept: "application/json, text/event-stream" }, body: json_encode({ jsonrpc: "2.0", id: 1, method: "initialize", params: {} }) })
print "no token: " + string(denied.status)

h = mcp.connect({ transport: "http", url: url, headers: { Authorization: "Bearer " + token }, client: "loopback-test", expect: ["health_readiness", "product_create", "stage_run", "run_status", "finding_list"] })
print "tools: " + string(count(mcp.tools_of(h)))
' The client hands back `content` as text; a tool's record is its JSON.
function body(part)
    return decode(part.content)
end function
health = mcp.call(h, "health_readiness", {})
print "health: is_error=" + string(health.is_error) + " provider=" + body(health).provider
brief{file} = "tests/fixtures/brief_dbman.md"
made = mcp.call(h, "product_create", { name: "DBman", brief: read(brief) })
print "product: " + made.content
run = body(mcp.call(h, "stage_run", { product_id: 1, stage_no: 1 }))
print "run queued: " + string(run.run_id) + " " + run.status
status = body(mcp.call(h, "run_status", { run_id: run.run_id }))
waited = monotonic()
while not status.finished and monotonic() - waited < 20
    sleep(0.2)
    status = body(mcp.call(h, "run_status", { run_id: run.run_id }))
end while
print "run finished: " + string(status.finished) + " " + status.status
fl = body(mcp.call(h, "finding_list", { product_id: 1, stage_no: 1 }))
print "findings: " + string(count(fl.findings))
refused = mcp.call(h, "product_get", { product_id: 77 })
print "refused: is_error=" + string(refused.is_error)

' A second token, issued over MCP, holding only the viewer's permission.
issued = body(mcp.call(h, "actor_create", { name: "gui-viewer", role: "viewer" }))
print "issued: " + issued.name + " " + issued.role
h2 = mcp.connect({ transport: "http", url: url, headers: { Authorization: "Bearer " + issued.token }, client: "second-client", expect: ["product_list"] })
print "viewer lists: " + string(count(body(mcp.call(h2, "product_list", {})).products)) + " product(s)"
denied_create = mcp.call(h2, "product_create", { name: "Other", brief: read(brief) })
print "viewer creates: is_error=" + string(denied_create.is_error) + " " + body(denied_create).outcome
x = mcp.close(h2)
for each row in body(mcp.call(h, "audit_recent", {})).audit
    print "audit: " + row.op + " " + row.actor + " via " + row.via + " client " + row.client + " " + row.outcome
end for
x = mcp.close(h)
s = process.stop(child, { force_after: 3 })
print "server stopped: running=" + string(s.running)
