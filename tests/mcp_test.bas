' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' MCP in-process: JSON-RPC lines through mcpserver.handle_line, no socket.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load ops from "../src/ops.bas"
load mcpserver from "../src/mcpserver.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/mcp_test.bas")
b = bootstrap.prepare(cfg)
admin = ops.system_caller("mcp")
viewer = { kind: "person", name: "v", actor: "v", role: "viewer", via: "mcp", client: "test" }

function rpc(cfg, caller, id, method, params)
    line = json_encode({ jsonrpc: "2.0", id: id, method: method, params: params })
    reply = mcpserver.handle_line(cfg, line, caller)
    return decode(reply)
end function

init = rpc(cfg, admin, 1, "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "0" } })
print "initialize: " + init.result.serverInfo.name + " v" + init.result.serverInfo.version + " protocol " + init.result.protocolVersion
listed = rpc(cfg, admin, 2, "tools/list", {})
names = []
for each t in listed.result.tools
    names = append(names, t.name)
end for
print "tools: " + string(count(names)) + " " + join(names, " ")
for each t in listed.result.tools
    if t.name = "stage_run" then
        print "stage_run schema: " + json_encode(t.inputSchema.required) + " " + join(sort(keys(t.inputSchema.properties)), ",")
    end if
end for
made = rpc(cfg, admin, 3, "tools/call", { name: "product_create", arguments: { name: "DBman", brief: "A desktop environment for engineers working across several databases." } })
print "product_create keys: " + join(sort(keys(made.result)), ",")
print "product_create: isError=" + string(default(made.result["isError"], false)) + " " + made.result.content[0].text
denied = rpc(cfg, viewer, 4, "tools/call", { name: "product_create", arguments: { name: "Other", brief: "A desktop environment for engineers working across several databases." } })
print "viewer product_create: isError=" + string(denied.result.isError) + " " + denied.result.content[0].text
got = rpc(cfg, viewer, 5, "tools/call", { name: "product_get", arguments: { product_id: 1 } })
print "viewer product_get: isError=" + string(default(got.result["isError"], false)) + " stages=" + string(count(decode(got.result.content[0].text).stages))
missing = rpc(cfg, viewer, 6, "tools/call", { name: "product_get", arguments: { product_id: 42 } })
print "missing: isError=" + string(missing.result.isError) + " " + missing.result.content[0].text
unknown_tool = rpc(cfg, viewer, 7, "tools/call", { name: "nope", arguments: {} })
print "unknown tool: isError=" + string(unknown_tool.result.isError)
res = rpc(cfg, viewer, 8, "resources/list", {})
uris = []
for each r in res.result.resources
    uris = append(uris, r.uri)
end for
print "resources: " + join(uris, " ")
health = rpc(cfg, viewer, 9, "resources/read", { uri: "market-router://health" })
print "health resource: " + health.result.contents[0].mimeType
