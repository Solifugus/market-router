' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' ops boundary: every operation is refused to each role below its least
' permission and passes authorization for each role at or above it, through
' ops.call and through MCP. Driven by the catalog, so a new operation is
' covered by being declared.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load ops from "../src/ops.bas"
load mcpserver from "../src/mcpserver.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/ops_boundary_test.bas")
b = bootstrap.prepare(cfg)
roles = ["viewer", "analyst", "reviewer", "administrator"]

' Commands anyone may do to themselves; the handler refuses them for
' another actor below administer (mcp_surface_test shows it).
function own_only()
    return ["actor.rotate_token"]
end function

function caller_as(role, via)
    return { kind: "person", name: role, actor: role, role: role, via: via, client: "" }
end function

' Empty input: authorization comes before the input check, so an operation
' that needs inputs answers invalid once it is allowed, never forbidden.
mismatches = []
viewer_commands = 0
viewer_refused = 0
for each t in ops.catalog()
    cells = []
    for each role in roles
        r = ops.call(caller_as(role, "test"), t.name, {})
        allowed = r.outcome != "forbidden"
        cells = append(cells, role + "=" + ("pass" if allowed else "refused"))
        if allowed != ops.may({ role: role }, t.perm) then
            mismatches = append(mismatches, t.name + " as " + role)
        end if
        if role = "viewer" and ops.mutates(t) and not contains(own_only(), t.name) then
            viewer_commands = viewer_commands + 1
            viewer_refused = viewer_refused + (0 if allowed else 1)
        end if
    end for
    print t.name + " (" + t.perm + ", " + t.class + "): " + join(cells, " ")
end for
print "mismatches: " + json_encode(mismatches)
print "viewer refused on every command but its own token's rotation: " + string(viewer_commands = viewer_refused) + " (" + string(viewer_refused) + " of " + string(viewer_commands) + ")"

' The same through MCP: a viewer's tools/call on any command is an error
' whose outcome is forbidden. The stdlib checks required parameters before
' a tool runs, so each gets a value of its declared type.
function typed_args(t)
    out = {}
    for each f in t.input
        if f[2] then
            if f[1] = "integer" or f[1] = "number" then
                out[f[0]] = 1
            else if f[1] = "record" then
                out[f[0]] = {}
            else
                out[f[0]] = "x"
            end if
        end if
    end for
    return out
end function

viewer = caller_as("viewer", "mcp")
through_mcp = 0
for each t in ops.catalog()
    if ops.mutates(t) and not contains(own_only(), t.name) then
        line = json_encode({ jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: mcpserver.mcp_name(t.name), arguments: typed_args(t) } })
        reply = decode(mcpserver.handle_line(cfg, line, viewer))
        if reply.result.isError and decode(reply.result.content[0].text).outcome = "forbidden" then
            through_mcp = through_mcp + 1
        else
            print "MCP let a viewer reach " + t.name
        end if
    end if
end for
print "viewer refused through MCP: " + string(through_mcp) + " of " + string(viewer_commands)

' A disabled or unknown role is no role at all.
print "no role: " + ops.call({ kind: "person", name: "x", actor: "x", role: "owner", via: "test", client: "" }, "product.list", {}).outcome
print "nobody: " + ops.call(nothing, "event.recent", {}).outcome
