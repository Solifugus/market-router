' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' mcpserver -- the catalog, published over MCP (design §10).
'
' Nothing here decides anything. Every tool is a catalog entry in ops.bas,
' called through ops.call with the caller this transport established. One
' function serves every tool, reading which one from `this.name`. Names are
' published with "." spelled "_", since not every client accepts a dot.
library mcpserver

    load mcp
    load tools
    load ops from "ops.bas"

    function surface_version()
        return "1"
    end function

    function mcp_name(op_name)
        return replace(op_name, ".", "_")
    end function

    function op_for(mcp_tool_name)
        for each t in ops.catalog()
            if mcpserver.mcp_name(t.name) = mcp_tool_name then
                return t
            end if
        end for
        return nothing
    end function

    function declaration()
        entries = []
        for each t in ops.catalog()
            entries = append(entries, mcpserver._entry(t))
        end for
        ts = tools.define("market-router", entries)
        return mcp.server(ts, {
            resources: [
                { uri: "market-router://health", name: "health", mime: "application/json", fn: mcpserver._resource,
                  describe: "Whether the service is ready, and what is queued or running." },
                { uri: "market-router://products", name: "products", mime: "application/json", fn: mcpserver._resource,
                  describe: "Every product with its latest version." }
            ],
            templates: [
                { uri: "market-router://products/{product_id}", name: "product", mime: "application/json", fn: mcpserver._template,
                  describe: "One product: its versions, latest brief and the state of each stage." },
                { uri: "market-router://products/{product_id}/stages/{stage_no}", name: "stage", mime: "application/json", fn: mcpserver._template,
                  describe: "One stage of one product: its status and its findings." }
            ],
            prompts: []
        })
    end function

    function _entry(t)
        params = []
        for each f in t.input
            kind = "string"
            if f[1] = "integer" or f[1] = "number" then
                kind = "number"
            end if
            if f[1] = "record" then
                kind = "record"
            end if
            if f[1] = "integers" then
                kind = "array"
            end if
            params = append(params, { name: f[0], type: kind, required: f[2], describe: f[0] })
        end for
        area = split(t.name, ".")[0]
        reads = [area]
        mutates = []
        if ops.mutates(t) then
            mutates = [area]
        end if
        describe = t.summary + " Needs the " + t.perm + " permission."
        e = { name: mcpserver.mcp_name(t.name), describe: describe, fn: mcpserver._tool, params: params, reads: reads, mutates: mutates }
        if has(t, "output") then
            out = []
            for each o in t.output
                out = append(out, { name: o[0], type: o[1], required: o[2], describe: o[0] })
            end for
            e.output = out
        end if
        return e
    end function

    ' Every tool. `this` is the stdlib entry being served; the caller is the
    ' principal the transport verified for this request.
    function _tool(args)
        t = mcpserver.op_for(this.name)
        r = ops.call(principal(), t.name, args)
        return mcpserver._answer(r)
    end function

    ' A refusal is an error result whose text is JSON, so a program can
    ' branch on it and a model can still read it.
    function _answer(r)
        if r.ok then
            return mcpserver._present(r.data)
        end if
        message = r.message
        if r.outcome = "forbidden" then
            message = "This needs the " + r.needed + " permission, which this caller does not have."
        else if r.outcome = "unauthenticated" then
            message = "No identity was presented."
        end if
        return { error: json_encode({ outcome: r.outcome, message: message, needed: r.needed, errors: r.errors }) }
    end function

    ' An answer as MCP carries it: a top-level field with no value is left
    ' out rather than sent as null, which is what a declared output that may
    ' be empty means (the stdlib checks a present field's type).
    function _present(data)
        if not is_record(data) then
            return data
        end if
        out = {}
        for each k in keys(data)
            if not is_nothing(data[k]) and not is_unknown(data[k]) then
                out[k] = data[k]
            end if
        end for
        return out
    end function

    function _resource(parts)
        c = principal()
        if this.name = "health" then
            return mcpserver._data(ops.call(c, "health.readiness", {}))
        end if
        return mcpserver._data(ops.call(c, "product.list", {}))
    end function

    ' A template's {parts} arrive as text; a part that is not a whole number
    ' is not found, as a missing product is.
    function _template(parts)
        c = principal()
        pid = mcpserver._whole(parts["product_id"])
        if this.name = "product" then
            return mcpserver._data(ops.call(c, "product.get", { product_id: pid }))
        end if
        no = mcpserver._whole(parts["stage_no"])
        st = mcpserver._data(ops.call(c, "stage.status", { product_id: pid, stage_no: no }))
        st.findings = mcpserver._data(ops.call(c, "finding.list", { product_id: pid, stage_no: no })).findings
        return mcpserver._present(st)
    end function

    function _whole(text)
        t = trim(string(default(text, "")))
        if is_unknown(match(t, "^[0-9]{1,9}$")) then
            return 0
        end if
        return number(t)
    end function

    function _data(r)
        if r.ok then
            return r.data
        end if
        error { message: r.message, source: "market-router", code: 60 }
    end function

    ' ---- over HTTP -----------------------------------------------------------

    function options(cfg)
        return { name: "market-router", version: mcpserver.surface_version(), origins: [], session_secret: mcpserver.session_secret(cfg) }
    end function

    function session_secret(cfg)
        f{file} = cfg.secret_path
        if not exists(f) then
            mcpserver.ensure_session_secret(cfg)
        end if
        return base64_decode(trim(read(f)))
    end function

    ' Made at `init` and at service start, before any request can race.
    function ensure_session_secret(cfg)
        f{file} = cfg.secret_path
        if exists(f) then
            return false
        end if
        write(f, base64_encode(random_bytes(32)))
        r = process.run({ command: "chmod", args: ["600", cfg.secret_path] })
        return true
    end function

    ' POST, GET and DELETE on /mcp. Who is asking is settled first; the
    ' protocol, sessions and Origin are the library's.
    function answer_http(cfg, req)
        size = byte_count(string(default(req["body"], "")))
        if size > cfg.max_request_bytes then
            h = {}
            h["content-type"] = "application/json"
            return { status: 413, headers: h, body: json_encode({ error: "too_large", message: "A request is at most " + string(cfg.max_request_bytes) + " bytes; this one is " + string(size) + "." }) }
        end if
        who = ops.http_caller(req)
        if is_nothing(who) then
            h = {}
            h["content-type"] = "application/json"
            h["www-authenticate"] = "Bearer"
            return { status: 401, headers: h, body: json_encode({ error: "unauthorized", message: "Present the service token: Authorization: Bearer <token>" }) }
        end if
        opts = mcpserver.options(cfg)
        s = mcp.session_of(opts, req)
        if not is_nothing(s) then
            who.client = string(s.client)
        end if
        return mcp.handle_http(mcpserver.declaration(), opts, req, who)
    end function

    ' ---- in-process, for tests --------------------------------------------------

    ' One JSON-RPC line answered with no transport at all.
    function handle_line(cfg, line, caller)
        opts = { name: "market-router", version: mcpserver.surface_version() }
        return mcp.handle(mcpserver.declaration(), opts, line, caller)
    end function

    ' The markdown table docs/ops.md holds.
    function ops_markdown()
        lines = ["# Operations", "", "Generated from `ops.catalog()` by `make ops-doc`; do not edit. MCP publishes each name with `.` spelled `_`.", "",
                 "| Operation | MCP tool | Class | Needs | Inputs | Summary |", "|---|---|---|---|---|---|"]
        for each t in ops.catalog()
            fields = []
            for each f in t.input
                fields = append(fields, f[0] + ":" + f[1] + ("" if f[2] else "?"))
            end for
            lines = append(lines, "| `" + t.name + "` | `" + mcpserver.mcp_name(t.name) + "` | " + t.class + " | " + t.perm + " | " + join(fields, ", ") + " | " + t.summary + " |")
        end for
        return join(lines, chr(10)) + chr(10)
    end function

end library
