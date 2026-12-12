' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' providers: each request builder and answer reader on canned bytes, and the
' model ladder. Nothing here starts a process or opens a connection.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load contracts from "../src/contracts.bas"
load providers from "../src/providers.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/providers_test.bas")
b = bootstrap.prepare(cfg)
db = store.connect(cfg)
cv = contracts.active(db, 1)
cv4 = contracts.active(db, 4)
store.close(db)

function taken(label, t)
    print label + ": ok=" + string(t.ok) + " retryable=" + string(t.retryable) + " cost=" + string(t.cost_usd) + " tokens=" + string(t.tokens_input) + "/" + string(t.tokens_output) + "/" + string(t.tokens_cache_read) + "/" + string(t.tokens_cache_write) + " model=" + t.model + " ref=" + t.external_ref + " text=" + left(t.text, 40) + (" error=" + t.error if t.error != "" else "")
    return nothing
end function

' ---- the prompt ----
p = providers.prompt(cv, { brief: "BRIEF-TEXT-HERE", answers: "(none)", strategy: "(none set)" })
print "prompt: user has brief " + string(contains(p.user, "BRIEF-TEXT-HERE")) + ", no placeholder left " + string(not contains(p.user, "{{")) + ", schema " + p.schema.type + " requires " + string(count(p.schema.required)) + " fields"
print "system: " + left(p.system, 60)

' ---- claude-code ----
spec = providers.claude_spec(cfg, cv, p, "default", "1.5")
print "command: " + spec.command
flags = []
for each a in spec.args
    if starts_with(a, "-") then
        flags = append(flags, a)
    end if
end for
print "flags: " + join(flags, " ")
print "env: " + json_encode(spec.env)
research = providers.claude_spec(cfg, cv4, p, "default", "1.5")
at = find(research.args, "--allowedTools")
print "research: --tools " + research.args[find(research.args, "--tools") + 1] + ", --allowedTools " + research.args[at + 1] + ", --max-turns " + research.args[find(research.args, "--max-turns") + 1]
named = providers.claude_spec({ claude_command: "gbasic  tests/fixtures/fake_claude.bas" }, cv, p, "claude-opus-5-5", "2")
print "fake: " + named.command + " " + named.args[0] + " ... " + join(slice(named.args, count(named.args) - 2, count(named.args)), " ")

good = json_encode({ type: "result", subtype: "success", is_error: false, num_turns: 2, result: "{}", total_cost_usd: 0.031415926, session_id: "s-1",
                     usage: { input_tokens: 10, output_tokens: 20, cache_read_input_tokens: 30, cache_creation_input_tokens: 40 },
                     modelUsage: { "claude-sonnet-5-5": {}, "claude-haiku-5-5": {} }, structured_output: { product_summary: "x" } })
taken("claude ok", providers.claude_take(good, "", 0))
taken("claude refused", providers.claude_take(json_encode({ type: "result", subtype: "error_max_turns", is_error: true, total_cost_usd: 0.2, result: "Reached max turns" }), "", 1))
taken("claude crashed", providers.claude_take("", "segfault" + chr(10), 139))
taken("claude chatter", providers.claude_take("I cannot do that", "", 0))
taken("claude no structure", providers.claude_take(json_encode({ type: "result", subtype: "success", is_error: false, result: "{\"a\":1}", total_cost_usd: 0.01 }), "", 0))

' ---- ollama ----
cfg.ollama_url = "http://127.0.0.1:9"
req = providers.http_request(cfg, "ollama", "llama3.1:8b", p)
body = decode(req.body)
roles = []
for each msg in body.messages
    roles = append(roles, msg.role)
end for
print "ollama request: " + req.method + " " + req.url + " model=" + body.model + " roles=" + join(roles, ",") + " format=" + body.response_format.type + " schema=" + body.response_format.json_schema.schema.type + " temperature=" + string(body.temperature) + " timeout=" + string(req.timeout)
print "  system carries the schema: " + string(contains(body.messages[0].content, "\"product_summary\""))
answer = json_encode({ id: "c1", model: "llama3.1:8b", choices: [{ index: 0, finish_reason: "stop", message: { role: "assistant", content: "<think>hm</think>```json\n{\"product_summary\": \"y\"}\n```" } }],
                       usage: { prompt_tokens: 111, completion_tokens: 22, total_tokens: 133 } })
taken("ollama ok", providers.http_take(cfg, "ollama", "llama3.1:8b", { transport_ok: true, status: 200 }, answer))
taken("ollama down", providers.http_take(cfg, "ollama", "llama3.1:8b", { transport_ok: false, error: "Couldn't connect to server" }, ""))
taken("ollama 500", providers.http_take(cfg, "ollama", "llama3.1:8b", { transport_ok: true, status: 500 }, "{\"error\":\"model crashed\"}"))
taken("ollama 404", providers.http_take(cfg, "ollama", "llama3.1:8b", { transport_ok: true, status: 404 }, "{\"error\":\"model 'x' not found\"}"))
taken("ollama garbled", providers.http_take(cfg, "ollama", "llama3.1:8b", { transport_ok: true, status: 200 }, "not json"))

' ---- anthropic and openai: configured, unfunded until a key and a price ----
paid = cfg
paid.max_output_tokens = 8192
for each pv in ["anthropic", "openai"]
    print pv + " without a key: " + providers.unready(paid, pv, "m-1", "")
    print pv + " without a model: " + providers.unready(paid, pv, "", "test-key")
    print pv + " without a price: " + providers.unready(paid, pv, "m-1", "test-key")
end for
paid.prices = { anthropic: "3/15", openai: "2.5/10" }
print "anthropic ready: '" + providers.unready(paid, "anthropic", "m-1", "test-key") + "'; ollama needs none: '" + providers.unready(paid, "ollama", "", "") + "'"
a = providers.http_request(paid, "anthropic", "claude-sonnet-5-5", p, "test-key")
ab = decode(a.body)
print "anthropic request: " + a.url + " key header " + string(a.headers["x-api-key"] = "test-key") + " version " + a.headers["anthropic-version"] + " model=" + ab.model + " max_tokens=" + string(ab.max_tokens) + " schema in system " + string(contains(ab.system, "\"product_summary\"")) + " response_format " + string(has(ab, "response_format"))
o = providers.http_request(paid, "openai", "gpt-x", p, "test-key")
ob = decode(o.body)
print "openai request: " + o.url + " bearer " + string(o.headers["authorization"] = "Bearer test-key") + " format=" + ob.response_format.type + " max_tokens=" + string(ob.max_tokens)
print "the stored prompt holds no key: " + string(not contains(json_encode(p), "test-key"))
reply = json_encode({ id: "msg_1", type: "message", role: "assistant", model: "claude-sonnet-5-5", stop_reason: "end_turn",
                      content: [{ type: "text", text: "{\"product_summary\": \"z\"}" }], usage: { input_tokens: 1000, output_tokens: 200 } })
taken("anthropic ok", providers.http_take(paid, "anthropic", "claude-sonnet-5-5", { transport_ok: true, status: 200 }, reply))
taken("anthropic 401", providers.http_take(paid, "anthropic", "claude-sonnet-5-5", { transport_ok: true, status: 401 }, "{\"type\":\"error\",\"error\":{\"type\":\"authentication_error\",\"message\":\"invalid x-api-key\"}}"))
taken("anthropic 529", providers.http_take(paid, "anthropic", "claude-sonnet-5-5", { transport_ok: true, status: 529 }, "{\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\"}}"))
oreply = json_encode({ id: "c2", model: "gpt-x", choices: [{ index: 0, finish_reason: "stop", message: { role: "assistant", content: "{\"product_summary\": \"w\"}" } }],
                       usage: { prompt_tokens: 400, completion_tokens: 100, total_tokens: 500 } })
taken("openai ok", providers.http_take(paid, "openai", "gpt-x", { transport_ok: true, status: 200 }, oreply))
cached = json_encode({ id: "c3", model: "gpt-x", choices: [{ index: 0, finish_reason: "stop", message: { role: "assistant", content: "{}" } }],
                       usage: { prompt_tokens: 400, completion_tokens: 100, total_tokens: 500, prompt_tokens_details: { cached_tokens: 300 } } })
taken("openai cached", providers.http_take(paid, "openai", "gpt-x", { transport_ok: true, status: 200 }, cached))

' ---- the model ladder ----
lad = config.build()
lad.provider = "mock"
lad.claude_model = ""
lad.ollama_model = "llama3.1:8b"
lad.ladder.judgment = { provider: "claude-code", model: "claude-opus-5-5" }
lad.ladder.bulk = { provider: "ollama", model: "" }
for each c in ["judgment", "bulk", "research"]
    pv = config.provider_for(lad, c)
    print "ladder " + c + ": " + pv + " " + config.model_for(lad, pv, c) + "; on ollama: " + config.model_for(lad, "ollama", c) + "; on claude-code: " + config.model_for(lad, "claude-code", c)
end for
