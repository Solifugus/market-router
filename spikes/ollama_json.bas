' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Spike 5: an Ollama model answering JSON through the llm library's request
' and answer halves, sent over the asynchronous `http` module and consumed by
' a watch on http.events, so a window or server would not block.
'
' Run:  gbasic spikes/ollama_json.bas

load llm
load http
load webclient

' The model names an Ollama at this origin serves, or unknown when it does
' not answer within 5 s. Never raises.
function models_at(base)
    on error goto next
    r = webclient.request({ url: base + "/api/tags", method: "GET", timeout: 5 })
    if error then
        return unknown
    end if
    if r.status != 200 then
        return unknown
    end if
    names = []
    for each m in decode(r.body)["models"]
        append(names, m.name)
    end for
    return names
end function

program main(args)
    base = "http://192.168.1.161:11434"
    names = models_at(base)
    if is_unknown(names) then
        print "unreachable: " + base
        base = "http://localhost:11434"
        names = models_at(base)
        if is_unknown(names) then
            print "VERDICT: SKIPPED neither 192.168.1.161:11434 nor localhost:11434 answered /api/tags in 5 s"
            return
        end if
    end if
    ' llama3.1:8b where it is; otherwise the first chat model the host has.
    model = "llama3.1:8b"
    if not contains(names, model) then
        model = names[0]
        for each n in names
            if starts_with(n, "llama") then model = n
        end for
    end if
    print "ollama at " + base + "; models: " + join(names, ",") + "; using " + model
    m = llm.local(base, model)
    req = llm.request(m, "Answer only in JSON.",
                      [ llm.message("user", [ llm.text("Give two uses of a hammer as {\"uses\":[...]}") ]) ])
    print "request keys: " + join(sort(keys(req)), ",") + "; url=" + req.url + "; timeout=" + string(req.timeout)
    body = decode(req.body)
    print "body keys before: " + join(sort(keys(body)), ",")
    body.response_format = { type: "json_object" }
    req.body = json_encode(body)
    req.timeout = 120

    g = { done: false, status: 0, body: "", started: 0, seconds: 0, err: "" }
    watch(http.events)
        while count(http.events) > 0
            e = take_first(http.events)
            if e.kind = "data" then
                g.body = g.body + http.read(e.handle).body
            end if
            if e.kind = "done" then
                g.body = g.body + http.read(e.handle).body
                g.status = e.status
                st = e.handle.poll()
                g.err = string(default(st["error"], ""))
                g.seconds = monotonic() - g.started
                g.done = true
            end if
        end while
    end watch

    g.started = monotonic()
    h = http.start(req)
    wait until g.done for 150 seconds

    print "http status: " + string(g.status) + (" error=" + g.err if g.err != "" else "") + "; wall: " + string(round(g.seconds, 2)) + " s"
    out = llm.answer(m, { status: g.status, body: g.body })
    print "text: " + string(out.text)
    print "usage: " + string(out.usage) + "; stop_reason: " + string(out.stop_reason) + "; model: " + string(out.model)
    parsed = try_decode(string(out.text))
    uses = unknown
    if parsed.ok then
        if is_record(parsed.value) then
            uses = parsed.value["uses"]
        end if
    end if
    print "parsed uses: " + string(uses)
    ok = parsed.ok and is_array(uses)
    print "VERDICT: " + ("PASS" if ok else "FAIL") + " llm.request+http.start+llm.answer against " + base + " " + model + " in " + string(round(g.seconds, 1)) + " s; json_object mode " + ("gave a parseable record" if ok else "did not yield {uses:[...]}: " + left(string(out.text), 120))
end program
