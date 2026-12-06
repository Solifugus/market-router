' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' contracts -- versioned stage contracts (design §6.3).
'
' A contract file is YAML front matter (the frontmatter subset) over twelve
' `##` sections. `contract_version` rows are authoritative; the files under
' docs/contracts/ seed version 1 of each stage, by checksum, so re-running the
' seed changes nothing. The active version is never edited in place: a draft
' is cloned, edited, and activated, which archives the former active row in
' the same transaction.
library contracts

    load store from "store.bas"
    load frontmatter from "frontmatter.bas"
    load jsonschema from "jsonschema.bas"

    function sections()
        return ["Purpose", "Required inputs", "Allowed tools and sources", "Questions the agent may ask",
                "Instruction template", "Parameters", "Output schema", "Evidence and citation standards",
                "Validation rules", "Stopping conditions", "Prohibited behavior", "Escalation conditions"]
    end function

    ' The files that seed version 1. Named, not listed from the directory,
    ' so a stray file cannot become a contract.
    function seed_files()
        return ["stage-01-product-understanding.md"]
    end function

    ' ---- parsing -----------------------------------------------------------

    ' { ok, error, meta, sections, instruction, params, output_schema,
    '   validation, checksum, text }
    function parse(text)
        out = { ok: true, error: "", meta: {}, sections: {}, instruction: "", params: {}, output_schema: {}, validation: [], checksum: hex_encode(sha256(text)), text: text }
        doc = frontmatter.parse(text)
        if not doc.ok then
            return contracts._refuse(out, "front matter line " + string(doc.line) + ": " + doc.error)
        end if
        if not doc.has_front then
            return contracts._refuse(out, "a contract starts with front matter (stage, key, version, task_class, ...)")
        end if
        f = frontmatter.fields(doc)
        for each k in ["stage", "key", "version", "task_class", "tools", "sources", "max_cost_usd", "max_turns"]
            if not has(f, k) then
                return contracts._refuse(out, "front matter lacks '" + k + "'")
            end if
        end for
        tools = f.tools
        if is_string(tools) then
            tools = [] if tools = "" else [tools]
        end if
        out.meta = { stage: number(f.stage), key: string(f.key), version: number(f.version), task_class: string(f.task_class),
                     tools: tools, sources: string(f.sources), max_cost_usd: string(f.max_cost_usd), max_turns: number(f.max_turns) }
        secs = contracts._sections(doc.body)
        for each name in contracts.sections()
            if not has(secs, name) then
                return contracts._refuse(out, "the contract lacks a '## " + name + "' section")
            end if
        end for
        out.sections = secs
        out.instruction = trim(secs["Instruction template"])
        p = contracts._fence(secs["Parameters"])
        if not p.ok then
            return contracts._refuse(out, "Parameters: " + p.error)
        end if
        out.params = p.value
        sch = contracts._fence(secs["Output schema"])
        if not sch.ok then
            return contracts._refuse(out, "Output schema: " + sch.error)
        end if
        out.output_schema = sch.value
        v = contracts._fence(secs["Validation rules"])
        if not v.ok then
            return contracts._refuse(out, "Validation rules: " + v.error)
        end if
        out.validation = v.value
        return out
    end function

    function _refuse(out, message)
        out.ok = false
        out.error = message
        return out
    end function

    ' The body split at `## ` headings: heading text -> section text.
    function _sections(body)
        out = {}
        current = ""
        buf = []
        for each line in split(body, chr(10))
            if starts_with(line, "## ") then
                if current != "" then
                    out[current] = join(buf, chr(10))
                end if
                current = trim(mid(line, 3, len(line)))
                buf = []
            else if current != "" then
                buf = append(buf, line)
            end if
        end for
        if current != "" then
            out[current] = join(buf, chr(10))
        end if
        return out
    end function

    ' The JSON inside the first ```json fence of a section.
    function _fence(text)
        start = find(text, "```json")
        if start = nothing then
            return { ok: false, error: "no ```json fence", value: nothing }
        end if
        rest = mid(text, start + 7, len(text))
        finish = find(rest, "```")
        if finish = nothing then
            return { ok: false, error: "the ```json fence is never closed", value: nothing }
        end if
        d = try_decode(trim(mid(rest, 0, finish)))
        if not d.ok then
            return { ok: false, error: d.message, value: nothing }
        end if
        return { ok: true, error: "", value: d.value }
    end function

    ' ---- storage -----------------------------------------------------------

    ' Insert the file's contract unless a version with its checksum exists.
    ' The first version of a stage becomes active. Returns what happened.
    function seed_one(db, path)
        f{file} = path
        if not exists(f) then
            error { message: "no contract file " + path, source: "contracts", code: 66 }
        end if
        c = contracts.parse(read(f))
        if not c.ok then
            error { message: path + ": " + c.error, source: "contracts", code: 65 }
        end if
        row = store.one(db, "select id from contract where key = $1", [c.meta.key])
        if is_nothing(row) then
            contract_id = store.insert_row(db, "insert into contract (stage_no, key) values ($1, $2)", [c.meta.stage, c.meta.key])
        else
            contract_id = row.id
        end if
        same = store.one(db, "select id from contract_version where contract_id = $1 and checksum = $2", [contract_id, c.checksum])
        if not is_nothing(same) then
            return { key: c.meta.key, seeded: false, contract_version_id: same.id }
        end if
        active = store.one(db, "select id from contract_version where contract_id = $1 and status = 'active'", [contract_id])
        status = "draft" if not is_nothing(active) else "active"
        top = store.one(db, "select max(version_no) as v from contract_version where contract_id = $1", [contract_id])
        version_no = 1
        if not is_nothing(top) and not is_nothing(top.v) then
            version_no = number(top.v) + 1
        end if
        t = store.now_epoch()
        s = c.sections
        id = store.insert_row(db, "insert into contract_version (contract_id, version_no, status, task_class, body_md, checksum, purpose, inputs_md, tools_json, questions_md, instruction_md, params_json, output_schema_json, evidence_rules_md, validation_json, stopping_md, prohibited_md, escalation_md, max_cost_usd, max_turns, created_at, activated_at, activated_by) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21, $22, $23)",
            [contract_id, version_no, status, c.meta.task_class, c.text, c.checksum, trim(s["Purpose"]), trim(s["Required inputs"]), json_encode(c.meta.tools), trim(s["Questions the agent may ask"]), c.instruction, json_encode(c.params), json_encode(c.output_schema), trim(s["Evidence and citation standards"]), json_encode(c.validation), trim(s["Stopping conditions"]), trim(s["Prohibited behavior"]), trim(s["Escalation conditions"]), c.meta.max_cost_usd, c.meta.max_turns, t, t if status = "active" else nothing, "seed" if status = "active" else nothing])
        return { key: c.meta.key, seeded: true, contract_version_id: id }
    end function

    function seed_all(db, dir)
        out = []
        for each name in contracts.seed_files()
            out = append(out, contracts.seed_one(db, join_path(dir, name)))
        end for
        return out
    end function

    ' The active version for a stage, or nothing.
    function active(db, stage_no)
        return store.one(db, "select cv.id, cv.contract_id, cv.version_no, cv.status, cv.task_class, cv.instruction_md, cv.params_json, cv.output_schema_json, cv.validation_json, cv.tools_json, cv.max_cost_usd, cv.max_turns, cv.checksum, c.key, c.stage_no from contract_version cv inner join contract c on c.id = cv.contract_id where c.stage_no = $1 and cv.status = 'active'", [stage_no])
    end function

    function by_id(db, id)
        return store.one(db, "select cv.id, cv.contract_id, cv.version_no, cv.status, cv.task_class, cv.instruction_md, cv.params_json, cv.output_schema_json, cv.validation_json, cv.tools_json, cv.max_cost_usd, cv.max_turns, cv.checksum, c.key, c.stage_no from contract_version cv inner join contract c on c.id = cv.contract_id where cv.id = $1", [id])
    end function

    function versions(db, stage_no)
        return store.query(db, "select cv.id, cv.version_no, cv.status, cv.task_class, cv.checksum, cv.created_at, cv.activated_at, cv.activated_by, c.key from contract_version cv inner join contract c on c.id = cv.contract_id where c.stage_no = $1 order by cv.version_no", [stage_no])
    end function

    ' ---- use -----------------------------------------------------------------

    ' The instruction with its {{placeholders}} filled from `inputs`.
    function render(cv, inputs)
        text = cv.instruction_md
        for each k in keys(inputs)
            text = replace(text, "{{" + k + "}}", string(inputs[k]))
        end for
        return text
    end function

    ' Every problem with a run's output: the schema's, then the contract's
    ' own rules. Empty means the output stands.
    function validate_output(cv, value)
        schema = decode(cv.output_schema_json)
        problems = jsonschema.check(schema, value)
        if count(problems) > 0 then
            return problems
        end if
        rules = decode(cv.validation_json)
        for each r in rules
            problems = concat(problems, contracts._rule(string(r.rule), value))
        end for
        return problems
    end function

    ' The cross-field rules a schema cannot say. Unknown rule names are
    ' ignored: a contract may name a rule for the model's benefit.
    function _rule(name, value)
        if name = "keys_unique" then
            out = []
            for each k in keys(value)
                v = value[k]
                if is_array(v) then
                    seen = []
                    for each item in v
                        if is_record(item) and has(item, "key") then
                            if contains(seen, item.key) then
                                out = append(out, "$." + k + ": key '" + string(item.key) + "' repeats")
                            end if
                            seen = append(seen, item.key)
                        end if
                    end for
                end if
            end for
            return out
        end if
        if name = "based_on_known" then
            out = []
            for each k in keys(value)
                v = value[k]
                items = v if is_array(v) else [v]
                for each item in items
                    if is_record(item) and has(item, "based_on") then
                        for each b in item.based_on
                            if string(b) != "brief" and not starts_with(string(b), "answer:") and not starts_with(string(b), "finding:") then
                                out = append(out, "$." + k + ": based_on '" + string(b) + "' names no input")
                            end if
                        end for
                    end if
                end for
            end for
            return out
        end if
        if name = "blocking_implies_none" then
            qs = value["open_questions"]
            suff = value["sufficiency"]
            if is_array(qs) and is_record(suff) then
                for each q in qs
                    if is_record(q) and string(default(q["priority"], "")) = "blocking" and not contains(["none", "quick"], string(default(suff["ready_for"], ""))) then
                        return ["$.sufficiency.ready_for: a blocking question allows only none or quick"]
                    end if
                end for
            end if
            return []
        end if
        return []
    end function

end library
