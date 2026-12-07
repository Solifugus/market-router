' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' A stand-in for `claude -p --output-format json` in the run tests. Each
' invocation takes the first line of $MARKET_ROUTER_STATE/fake_claude.script
' as its mode (ok when the script is empty or missing), logs what it was
' given to fake_claude.log beside it, and prints what that mode prints:
'   ok       a success carrying the Stage 1 mock fixture as structured_output
'   slow     ok, after 1.5 s
'   invalid  a success whose structured_output does not fit the contract
'   crash    "boom" on stderr, exit 3, no JSON
'   budget   is_error with subtype error_max_budget_usd
'   hang     ok, after 30 s (the run timeout stops it first)

function next_mode(dir)
    script{file} = join_path(dir, "fake_claude.script")
    if not exists(script) then
        return "ok"
    end if
    lines = split(trim(read(script)), chr(10))
    if count(lines) = 0 or trim(lines[0]) = "" then
        return "ok"
    end if
    mode = trim(take_first(lines))
    write(script, join(lines, chr(10)))
    return mode
end function

function flag(args, name)
    for each a, i in args
        if a = name and i + 1 < count(args) then
            return args[i + 1]
        end if
    end for
    return "(absent)"
end function

function result_of(mode, so, cost)
    return { type: "result", subtype: "success", is_error: false, num_turns: 2, result: json_encode(so), total_cost_usd: cost,
             usage: { input_tokens: 1200, output_tokens: 800, cache_read_input_tokens: 300, cache_creation_input_tokens: 0 },
             session_id: "fake-" + mode, modelUsage: { "claude-fake-1": { costUSD: cost } }, structured_output: so }
end function

program main(args)
    dir = default(env("MARKET_ROUTER_STATE"), ".")
    mode = next_mode(dir)
    chars = 0
    corrective = false
    line = input()
    while not is_nothing(line)
        chars = chars + len(line) + 1
        if contains(line, "Your previous answer was refused") then
            corrective = true
        end if
        line = input()
    end while
    log{file} = join_path(dir, "fake_claude.log")
    entry = { mode: mode, p: contains(args, "-p"), schema: flag(args, "--json-schema") != "(absent)", tools: flag(args, "--tools"),
              max_turns: flag(args, "--max-turns"), budget: flag(args, "--max-budget-usd"), model: flag(args, "--model"),
              stdin_chars: chars, corrective: corrective, api_key_unset: is_unknown(env("ANTHROPIC_API_KEY")) }
    append(log, json_encode(entry) + chr(10))

    fixture{file} = "tests/fixtures/mock/product-understanding.json"
    good = decode(read(fixture))
    if mode = "slow" then
        sleep(1.5)
    else if mode = "hang" then
        sleep(30)
    else if mode = "crash" then
        print to error "boom"
        exit(3)
    else if mode = "budget" then
        print json_encode({ type: "result", subtype: "error_max_budget_usd", is_error: true, num_turns: 3, total_cost_usd: 0.05, session_id: "fake-budget", usage: { input_tokens: 10, output_tokens: 5 } })
        exit(1)
    else if mode = "invalid" then
        print json_encode(result_of(mode, { product_summary: "only a summary" }, 0.01))
        exit(0)
    end if
    print json_encode(result_of(mode, good, 0.02))
end program
