' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' GUI parity (design §1, §10.1): every action the workbench offers names the
' catalog operations it calls, each of them exists, and each is published
' over MCP; and every catalog command a reviewer acts with in the workbench
' is reachable from an action.
load ops from "../src/ops.bas"
load mcpserver from "../src/mcpserver.bas"
load workbench from "../src/workbench.bas"

function map_tools(ops_list)
    out = []
    for each op in ops_list
        out = append(out, workbench.tool(op))
    end for
    return out
end function

names = []
for each t in ops.catalog()
    names = append(names, t.name)
end for
missing = []
for each a in workbench.actions()
    for each op in a.ops
        if not contains(names, op) then
            missing = append(missing, a.name + " -> " + op)
        end if
    end for
    print a.name + " (" + (a.shortcut if a.shortcut != "" else "no shortcut") + "): " + join(a.ops, ", ") + " as " + join(map_tools(a.ops), ", ")
end for
print "actions naming an operation the catalog lacks: " + json_encode(missing)

' The tool names the GUI calls are the ones the server publishes.
same = true
for each a in workbench.actions()
    for each op in a.ops
        if workbench.tool(op) != mcpserver.mcp_name(op) then
            same = false
        end if
    end for
end for
print "GUI and server spell tools alike: " + string(same)

' Which commands the workbench reaches, and which wait for later screens.
used = []
for each a in workbench.actions()
    for each op in a.ops
        if not contains(used, op) then
            used = append(used, op)
        end if
    end for
end for
reached = []
later = []
for each t in ops.catalog()
    if ops.mutates(t) then
        if contains(used, t.name) then
            reached = append(reached, t.name)
        else
            later = append(later, t.name)
        end if
    end if
end for
print "commands the workbench reaches: " + join(reached, ", ")
print "commands with no GUI action yet: " + join(later, ", ")
