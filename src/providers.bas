' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' providers -- what each model provider is asked and how its answer is read.
'
' PURE: nothing here sends or waits. The run engine does every process.start
' and http.start, so this library is tested with canned bytes (design §18.5:
' one request builder and one answer reader per provider).
'
'   claude-code  headless `claude -p` under the operator's subscription: the
'                instruction on stdin, the contract's output schema as
'                --json-schema, the answer in `structured_output`, the cost in
'                `total_cost_usd`. ANTHROPIC_API_KEY is unset in the child.
'   ollama       a local model over the OpenAI wire format, through the llm
'                library's request/answer halves, JSON mode spliced into the
'                body. Unpriced: its cost is never estimated.
'   anthropic,   the paid APIs through the same halves (llm.anthropic,
'   openai       llm.openai), the key from ANTHROPIC_API_KEY or OPENAI_API_KEY
'                and never stored; priced from settings (price_<name>), and
'                refused without a key, a model or a price: configured, and
'                unfunded until the operator funds them (design §16.2).
'   mock         a fixture file named for the stage, for tests.
'
' Every reader answers a TAKEN record:
'   { ok, text, cost_usd, tokens_input, tokens_output, tokens_cache_read,
'     tokens_cache_write, model, external_ref, error, retryable }
' `retryable` says whether another attempt could plausibly succeed: a crash
' or a transport failure can, a refusal the provider meant cannot.
library providers

    load llm
    load config from "config.bas"

    function names()
        return ["mock", "claude-code", "ollama", "anthropic", "openai"]
    end function

    function _taken()
        return { ok: true, text: "", cost_usd: nothing, tokens_input: nothing, tokens_output: nothing, tokens_cache_read: nothing,
                 tokens_cache_write: nothing, turns: nothing, model: "", external_ref: "", error: "", retryable: false }
    end function

    function refused(message, retryable)
        t = providers._taken()
        t.ok = false
        t.error = message
        t.retryable = retryable
        return t
    end function

    ' ---- the prompt every provider is given -----------------------------------

    ' The contract's instruction, filled, as the user turn; a short system
    ' turn that fixes the role. Answers { system, user, schema }.
    function prompt(cv, inputs)
        user = cv.instruction_md
        for each k in keys(inputs)
            user = replace(user, "{{" + k + "}}", string(inputs[k]))
        end for
        system = "You are one stage of Market Router, a market intelligence system. Answer only with the structured output the schema describes. Label every statement honestly; an unknown is better than a guess."
        return { system: system, user: user, schema: decode(cv.output_schema_json) }
    end function

    ' The prompt again, with why the last answer was refused: the one
    ' corrective turn a stage run gets (docs/decisions.md).
    function corrected(p, refusal)
        p.user = p.user + chr(10) + chr(10) + "Your previous answer was refused: " + refusal + chr(10) + "Answer again in full, correcting exactly these problems and changing nothing else."
        return p
    end function

    ' ---- mock ------------------------------------------------------------------

    ' The fixture a mock run answers with: <mock_dir>/<stage key>.json, or an
    ' error naming it. Answers { ok, text, error }.
    function mock_answer(cfg, stage_key)
        path = join_path(cfg.mock_dir, stage_key + ".json")
        f{file} = path
        if not exists(f) then
            return { ok: false, text: "", error: "no mock answer at " + path }
        end if
        return { ok: true, text: read(f), error: "" }
    end function

    ' A fixture names upstream findings by key, {{finding:KEY}}, since ids
    ' differ per database; `keys` maps each key to its id here.
    function mock_fill(text, keys_to_ids)
        out = text
        for each k in keys(keys_to_ids)
            out = replace(out, "{{finding:" + k + "}}", "finding:" + string(keys_to_ids[k]))
        end for
        return out
    end function

    function mock_take(text)
        t = providers._taken()
        t.text = text
        t.cost_usd = "0"
        t.tokens_input = 0
        t.tokens_output = 0
        t.model = "mock"
        return t
    end function

    ' ---- claude-code -----------------------------------------------------------

    ' The child to start: { command, args, env }. `cfg.claude_command` may carry
    ' leading arguments ("gbasic tests/fixtures/fake_claude.bas" in tests).
    ' The budget is what is left of the run's, so retries share one ceiling.
    function claude_spec(cfg, cv, p, model, budget_usd)
        words = split(trim(cfg.claude_command), regex("[ ]+"))
        tools = decode(cv.tools_json)
        args = []
        for each w in words
            args = append(args, w)
        end for
        command = take_first(args)
        for each a in ["-p", "--output-format", "json", "--json-schema", json_encode(p.schema),
                       "--system-prompt", p.system, "--tools", join(tools, ","),
                       "--max-turns", string(cv.max_turns), "--max-budget-usd", budget_usd,
                       "--strict-mcp-config", "--setting-sources", "", "--no-session-persistence"]
            args = append(args, a)
        end for
        ' --tools makes the contract's tools available; --allowedTools approves
        ' them, since a headless run cannot ask and otherwise denies some calls.
        if count(tools) > 0 then
            args = append(args, "--allowedTools")
            args = append(args, join(tools, ","))
        end if
        if model != "" and model != "default" then
            args = append(args, "--model")
            args = append(args, model)
        end if
        return { command: command, args: args, env: { ANTHROPIC_API_KEY: nothing } }
    end function

    ' A finished child's stdout and exit code into a TAKEN record.
    function claude_take(stdout, stderr, exit_code)
        d = try_decode(trim(string(stdout)))
        if not d.ok or not is_record(d.value) then
            why = trim(string(stderr))
            if why = "" then
                why = trim(string(stdout))
            end if
            return providers.refused("claude exited " + string(exit_code) + " without a result: " + left(why, 300), true)
        end if
        v = d.value
        t = providers._taken()
        cost = v["total_cost_usd"]
        if is_number(cost) then
            t.cost_usd = string(round(cost, 6))
        end if
        u = v["usage"]
        if is_record(u) then
            t.tokens_input = providers._count(u["input_tokens"])
            t.tokens_output = providers._count(u["output_tokens"])
            t.tokens_cache_read = providers._count(u["cache_read_input_tokens"])
            t.tokens_cache_write = providers._count(u["cache_creation_input_tokens"])
        end if
        mu = v["modelUsage"]
        if is_record(mu) then
            t.model = join(sort(keys(mu)), ",")
        end if
        t.external_ref = string(default(v["session_id"], ""))
        t.turns = providers._count(v["num_turns"])
        if default(v["is_error"], false) = true or string(default(v["subtype"], "success")) != "success" then
            t.ok = false
            said = trim(string(default(v["result"], "")))
            t.error = "claude reported " + string(default(v["subtype"], "an error")) + (": " + left(said, 300) if said != "" else "")
            return t
        end if
        so = v["structured_output"]
        if not is_record(so) then
            t.ok = false
            t.retryable = true
            t.error = "claude answered without structured_output"
            return t
        end if
        t.text = json_encode(so)
        return t
    end function

    function _count(n)
        if is_number(n) and type(n) != "boolean" then
            return round(n)
        end if
        return nothing
    end function

    ' ---- ollama, anthropic, openai: one request, one reply over http ----------

    ' The providers the run engine reaches with http.start rather than a child.
    function over_http()
        return ["ollama", "anthropic", "openai"]
    end function

    ' The environment variable a paid provider's key is read from, by the run
    ' engine; the key is handed in and never stored, in settings, the
    ' database or a log ("" for ollama).
    function key_var(provider)
        return { anthropic: "ANTHROPIC_API_KEY", openai: "OPENAI_API_KEY" }[provider] if contains(["anthropic", "openai"], provider) else ""
    end function

    ' A model handle.
    function http_model(cfg, provider, model, key = "")
        if provider = "anthropic" then
            m = llm.anthropic(model, key)
        else if provider = "openai" then
            m = llm.openai(model, key)
        else
            m = llm.local(cfg.ollama_url, model)
        end if
        m.max_tokens = number(default(cfg["max_output_tokens"], 8192))
        m.temperature = 0
        return m
    end function

    ' Why a run on a paid provider cannot start, or "": its key, its model
    ' and its price must all be set, or its cost and budget are unknowable.
    function unready(cfg, provider, model, key)
        if provider = "anthropic" or provider = "openai" then
            if trim(string(key)) = "" then
                return provider + " is configured but unfunded: set " + providers.key_var(provider) + " in the service's environment"
            end if
            if trim(string(model)) = "" then
                return provider + " has no model: set " + provider + "_model"
            end if
            if is_nothing(config.price(cfg, provider)) then
                return provider + " has no price: set price_" + provider + " to INPUT/OUTPUT dollars per million tokens, or its budget cannot be kept"
            end if
        end if
        return ""
    end function

    ' The request for http.start. The schema goes in the system turn, and
    ' where the wire format has one (openai, ollama) as the body's
    ' response_format, which constrains what is decoded.
    function http_request(cfg, provider, model, p, key = "")
        m = providers.http_model(cfg, provider, model, key)
        system = p.system + chr(10) + chr(10) + "The JSON Schema your answer must match:" + chr(10) + json_encode(p.schema)
        req = llm.request(m, system, [llm.message("user", [llm.text(p.user)])])
        if provider != "anthropic" then
            body = decode(req.body)
            body.response_format = { type: "json_schema", json_schema: { name: "stage_output", schema: p.schema } }
            req.body = json_encode(body)
        end if
        req.timeout = cfg.run_timeout + 30
        return req
    end function

    ' A finished transfer into a TAKEN record. `st` is the handle's status
    ' record: a transport failure has no status, and a 5xx or 429 is worth
    ' another try; any other refusal is not. A priced provider's cost is its
    ' tokens at the settings' price.
    function http_take(cfg, provider, model, st, body)
        if default(st["transport_ok"], false) != true then
            return providers.refused(provider + " unreachable: " + string(default(st["error"], "no response")), true)
        end if
        status = number(default(st["status"], 0))
        if status != 200 then
            return providers.refused(provider + " answered HTTP " + string(status) + ": " + left(string(body), 300), status >= 500 or status = 429)
        end if
        on error goto next
        out = llm.answer(providers.http_model(cfg, provider, model, "unused"), { status: status, body: body })
        e = error
        if e then
            return providers.refused(provider + "'s answer could not be read: " + e.message, true)
        end if
        t = providers._taken()
        t.text = providers._unfenced(string(out.text))
        u = out["usage"]
        if is_record(u) then
            t.tokens_input = providers._count(u["input"])
            t.tokens_output = providers._count(u["output"])
            t.tokens_cache_read = providers._count(u["cache_read"])
            t.tokens_cache_write = providers._count(u["cache_write"])
        end if
        ' Cache reads are priced as input and cache writes at 1.25 times it:
        ' never below what was spent, so a budget is not overrun unseen.
        price = config.price(cfg, provider)
        if not is_nothing(price) and not is_nothing(t.tokens_input) and not is_nothing(t.tokens_output) then
            cached = default(t.tokens_cache_read, 0) * price.input + default(t.tokens_cache_write, 0) * price.input * 1.25
            t.cost_usd = string(round((t.tokens_input * price.input + cached + t.tokens_output * price.output) / 1000000, 6))
        end if
        t.model = string(default(out["model"], model))
        return t
    end function

    ' A local model may wrap JSON in a ``` fence or lead with <think>; the
    ' object is what is between the first { and the last }.
    function _unfenced(text)
        s = trim(text)
        if starts_with(s, "{") then
            return s
        end if
        first = find(s, "{")
        if is_nothing(first) then
            return s
        end if
        last = len(s) - 1
        while last > first and mid(s, last, 1) != "}"
            last = last - 1
        end while
        return mid(s, first, last - first + 1)
    end function

end library
