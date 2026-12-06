' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Spike 1: can `claude -p --output-format json --json-schema` be driven from
' gBASIC with process.start, the prompt on stdin, polled by a timer, and the
' final JSON read with try_decode? Which field carries the structured result,
' and do web tools work in a second run?
'
' Run:  timeout 300 gbasic spikes/claude_schema.bas

' One headless run. Returns { parsed, raw, stderr, exit_code, seconds }.
function run_claude(prompt, schema, tools, max_turns)
    argv = [ "-p", "--output-format", "json", "--json-schema", json_encode(schema),
             "--system-prompt", "You answer tersely.", "--tools", tools,
             "--max-turns", string(max_turns), "--max-budget-usd", "0.50",
             "--strict-mcp-config", "--setting-sources", "", "--no-session-persistence" ]
    g = { buf: "", err: "", done: false, code: -1, started: monotonic(), seconds: 0, ticks: 0 }
    child = process.start({ command: "claude", args: argv, stdin: "pipe",
                            env: { ANTHROPIC_API_KEY: nothing } })
    n = child.write(prompt)
    x = child.close_stdin()
    beat = timer.every(0.2)
    watch(timer.ticks)
        while count(timer.ticks) > 0
            ev = take_first(timer.ticks)
            g.ticks = g.ticks + 1
            if not g.done then
                out = child.read()
                g.buf = g.buf + out.stdout
                g.err = g.err + out.stderr
                st = child.poll()
                if not st.running then
                    out = child.read()
                    g.buf = g.buf + out.stdout
                    g.err = g.err + out.stderr
                    g.code = st.exit_code
                    g.seconds = monotonic() - g.started
                    g.done = true
                end if
            end if
        end while
    end watch
    wait until g.done for 280 seconds
    stopped = timer.stop(beat)
    r = try_decode(trim(g.buf))
    return { parsed: r, raw: g.buf, stderr: g.err, exit_code: g.code, seconds: g.seconds, ticks: g.ticks }
end function

function has_field(rec, name)
    return name + "=" + ("present" if has(rec, name) else "ABSENT")
end function

function report(label, res)
    print "--- " + label
    print "exit code: " + string(res.exit_code) + "; wall: " + string(round(res.seconds, 2)) + " s; ticks: " + string(res.ticks)
    if not res.parsed.ok then
        print "stdout was not JSON: " + res.parsed.message
        print "raw: " + left(res.raw, 600)
        print "stderr: " + left(res.stderr, 600)
        return nothing
    end if
    v = res.parsed.value
    print "top-level keys: " + join(sort(keys(v)), ",")
    print has_field(v, "structured_output") + " " + has_field(v, "result") + " " + has_field(v, "total_cost_usd") + " " + has_field(v, "usage") + " " + has_field(v, "is_error") + " " + has_field(v, "session_id") + " " + has_field(v, "num_turns")
    print "structured_output (" + type(v["structured_output"]) + "): " + string(v["structured_output"])
    print "result (" + type(v["result"]) + "): " + left(string(v["result"]), 300)
    print "is_error: " + string(v["is_error"]) + "; num_turns: " + string(v["num_turns"]) + "; total_cost_usd: " + string(v["total_cost_usd"]) + "; subtype: " + string(v["subtype"])
    if trim(res.stderr) != "" then
        print "stderr: " + left(res.stderr, 400)
    end if
    return nothing
end function

program main(args)
    schema1 = { type: "object", properties: { uses: { type: "array", items: { type: "string" } } },
                required: ["uses"], additionalProperties: false }
    r1 = run_claude("Name two uses of a hammer.", schema1, "", 1)
    report("run 1: no tools, schema {uses:[string]}", r1)

    schema2 = { type: "object", properties: { version: { type: "string" }, url: { type: "string" } },
                required: ["version", "url"], additionalProperties: false }
    r2 = run_claude("What is the current stable version of PostgreSQL? Cite the URL.", schema2, "WebSearch,WebFetch", 6)
    report("run 2: WebSearch,WebFetch, schema {version,url}", r2)

    ok1 = r1.parsed.ok and r1.exit_code = 0
    ok2 = r2.parsed.ok and r2.exit_code = 0
    if not ok1 then
        print "VERDICT: FAIL claude run 1 failed (exit " + string(r1.exit_code) + "): " + left(trim(r1.stderr + " " + r1.raw), 300)
        return
    end if
    v1 = r1.parsed.value
    so = v1["structured_output"]
    carrier = "structured_output" if not is_unknown(so) else ("result" if not is_unknown(v1["result"]) else "NEITHER")
    web = "run2 failed"
    if ok2 then
        v2 = r2.parsed.value
        s2 = v2["structured_output"]
        url = "" if is_unknown(s2) else string(s2["url"])
        web = "web tools num_turns=" + string(v2["num_turns"]) + " url=" + url + " cost=" + string(v2["total_cost_usd"])
    end if
    print "VERDICT: " + ("PASS" if ok1 and ok2 else "PARTIAL") + " structured result in `" + carrier + "`; run1 " + string(round(r1.seconds, 1)) + " s cost " + string(v1["total_cost_usd"]) + "; " + web
end program
