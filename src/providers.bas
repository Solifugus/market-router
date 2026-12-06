' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' providers -- what each model provider is asked and how its answer is read.
'
' PURE: nothing here sends or waits. The run engine does every process.start
' and http.start, so this library is tested with canned bytes. Phase B adds
' the claude-code and ollama builders; the skeleton ships the mock, which
' answers from a fixture file named for the stage.
library providers

    function names()
        return ["mock", "claude-code", "ollama"]
    end function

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

    ' A provider's finished output as { ok, text, cost_usd, tokens_input,
    ' tokens_output, external_ref, error }. The mock has no cost.
    function mock_take(text)
        return { ok: true, text: text, cost_usd: "0", tokens_input: 0, tokens_output: 0, external_ref: "", error: "" }
    end function

end library
