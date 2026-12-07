' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' stages -- the twelve workflow stages (design §4), their dependency edges
' (§3.2), and a product's state in each (§5.1). The stale wave lives here.
library stages

    load store from "store.bas"
    load audit from "audit.bas"

    function defs()
        return [
            { no: 1, key: "product-understanding", name: "Product Understanding", purpose: "Establish a sufficiently complete, versioned description of the product and its constraints." },
            { no: 2, key: "value-mapping", name: "Value Mapping", purpose: "Translate features into possible outcomes, use cases, pain relief, and urgency triggers." },
            { no: 3, key: "audience-discovery", name: "Audience Discovery", purpose: "Discover plausible users, buyers, beneficiaries, and influencers." },
            { no: 4, key: "market-validation", name: "Market Validation", purpose: "Seek evidence that proposed audiences experience the problem and may act or pay." },
            { no: 5, key: "alternatives-and-competition", name: "Alternatives and Competition", purpose: "Examine direct competitors, partial substitutes, and the status quo." },
            { no: 6, key: "positioning-and-segment-selection", name: "Positioning and Segment Selection", purpose: "Refine genuine differentiators and select priority segments." },
            { no: 7, key: "channel-and-route-discovery", name: "Channel and Route Discovery", purpose: "Find conventional and unconventional paths to selected audiences." },
            { no: 8, key: "commercialization-plan", name: "Commercialization Plan", purpose: "Compare deployment, packaging, licensing, pricing, free-tier, trial, and sales motions." },
            { no: 9, key: "opportunity-discovery", name: "Opportunity Discovery", purpose: "Find concrete organizations, people, communities, events, stores, or programs." },
            { no: 10, key: "human-review-and-handoff", name: "Human Review and Handoff", purpose: "Approve, reject, postpone, or deepen research; transfer approved opportunities." },
            { no: 11, key: "experiments-and-activation", name: "Experiments and Activation", purpose: "Test uncertain assumptions before committing substantial resources." },
            { no: 12, key: "monitoring-and-learning", name: "Monitoring and Learning", purpose: "Track freshness, channel performance, outcomes, and changes." }
        ]
    end function

    ' Static edges: a stale stage marks these stale in turn.
    function edges()
        return [[1, 2], [2, 3], [3, 4], [4, 5], [5, 6], [6, 7], [7, 8], [7, 9], [8, 9], [9, 10], [10, 11], [11, 12]]
    end function

    function statuses()
        return ["Not Started", "In Progress", "Needs Review", "Approved", "Stale", "Blocked", "Failed"]
    end function

    function def(no)
        for each d in stages.defs()
            if d.no = no then
                return d
            end if
        end for
        return nothing
    end function

    ' Idempotent: rows already present are left alone.
    function seed_rows(db)
        for each d in stages.defs()
            store.exec(db, "insert into stage (no, key, name, purpose) values ($1, $2, $3, $4) on conflict (no) do nothing", [d.no, d.key, d.name, d.purpose])
        end for
        for each e in stages.edges()
            store.exec(db, "insert into stage_dependency (from_no, to_no) values ($1, $2) on conflict (from_no, to_no) do nothing", e)
        end for
        return nothing
    end function

    ' A new product starts every stage Not Started.
    function init_states(db, product_id)
        t = store.now_epoch()
        for each d in stages.defs()
            store.exec(db, "insert into stage_state (product_id, stage_no, status, updated_at) values ($1, $2, 'Not Started', $3) on conflict (product_id, stage_no) do nothing", [product_id, d.no, t])
        end for
        return nothing
    end function

    function states(db, product_id)
        rows = store.query(db, "select s.no, s.key, s.name, st.status, st.stale_reason, st.stale_source_kind, st.stale_source_id, st.last_run_id, st.updated_at from stage s inner join stage_state st on st.stage_no = s.no where st.product_id = $1 order by s.no", [product_id])
        return rows
    end function

    function state(db, product_id, stage_no)
        return store.one(db, "select product_id, stage_no, status, stale_reason, stale_source_kind, stale_source_id, last_run_id, updated_at from stage_state where product_id = $1 and stage_no = $2", [product_id, stage_no])
    end function

    function set_status(db, product_id, stage_no, status, last_run_id)
        if not contains(stages.statuses(), status) then
            error { message: "'" + string(status) + "' is not a stage status", source: "stages", code: 65 }
        end if
        store.exec(db, "update stage_state set status = $1, last_run_id = $2, updated_at = $3 where product_id = $4 and stage_no = $5", [status, last_run_id, store.now_epoch(), product_id, stage_no])
        ' Why a stage was stale stays while it is rerun, and if the rerun
        ' fails; a run that settles the stage, or a fresh start, clears it.
        if contains(["Needs Review", "Approved", "Blocked", "Not Started"], status) then
            store.exec(db, "update stage_state set stale_reason = null, stale_source_kind = null, stale_source_id = null where product_id = $1 and stage_no = $2", [product_id, stage_no])
        end if
        return nothing
    end function

    ' ---- the wave (design §3.2) ----------------------------------------------

    ' The statuses a wave turns Stale. A rejected or withdrawn finding stays
    ' as it is, and the wave does not pass through it.
    function live_statuses()
        return ["Proposed", "Evidence Collected", "Needs Review", "Approved Internally", "Approved for Public Use", "Postponed"]
    end function

    ' From `seed_findings` and `seed_stages`, mark Stale every live finding
    ' that rests on a stale one through finding_link(depends_on), however far
    ' back, and every touched stage and every stage downstream of one over
    ' stage_dependency, unless it was never started. Each says why and what
    ' caused it. The caller holds the transaction. Answers
    ' { findings: [ids], stages: [numbers] }.
    function propagate(db, product_id, seed_findings, seed_stages, reason, source_kind, source_id)
        t = store.now_epoch()
        stale_ids = []
        touched = []
        why_stage = {}
        for each s in seed_stages
            touched = append(touched, s)
            why_stage[string(s)] = reason
        end for
        seen = []
        frontier = []
        for each f in seed_findings
            frontier = append(frontier, f)
        end for
        while count(frontier) > 0
            fid = take_first(frontier)
            if not contains(seen, fid) then
                seen = append(seen, fid)
                seed = contains(seed_findings, fid)
                f = store.one(db, "select id, stage_no, status, title from finding where id = $1 and product_id = $2", [fid, product_id])
                live = not is_nothing(f) and contains(stages.live_statuses(), f.status)
                ' A seed already Stale (a finding returned to its stage) passes
                ' the wave on without being marked again.
                if live or (seed and not is_nothing(f) and f.status = "Stale") then
                    why = reason if seed else "rests on a stale finding: " + reason
                    if live then
                        store.exec(db, "update finding set status = 'Stale', stale_reason = $1, updated_at = $2 where id = $3", [why, t, fid])
                        if f.status = "Approved for Public Use" then
                            x = audit.emit(db, "finding.public_stale", "finding", fid, { product_id: product_id, stage_no: f.stage_no, title: f.title, reason: why })
                        end if
                        stale_ids = append(stale_ids, fid)
                    end if
                    if not contains(touched, f.stage_no) then
                        touched = append(touched, f.stage_no)
                        why_stage[string(f.stage_no)] = reason if seed else "a finding here rests on a stale finding: " + reason
                    end if
                    for each d in store.query(db, "select from_id from finding_link where to_id = $1 and relation = 'depends_on'", [fid])
                        frontier = append(frontier, d.from_id)
                    end for
                end if
            end if
        end while
        queue = []
        for each s in touched
            queue = append(queue, s)
        end for
        while count(queue) > 0
            here = take_first(queue)
            for each e in store.query(db, "select to_no from stage_dependency where from_no = $1 order by to_no", [here])
                if not contains(touched, e.to_no) then
                    touched = append(touched, e.to_no)
                    why_stage[string(e.to_no)] = "an upstream stage is stale: " + reason
                    queue = append(queue, e.to_no)
                end if
            end for
        end while
        changed = []
        for each s in sort(touched)
            st = stages.state(db, product_id, s)
            if not is_nothing(st) and st.status != "Not Started" and st.status != "Stale" then
                why = why_stage[string(s)]
                store.exec(db, "update stage_state set status = 'Stale', stale_reason = $1, stale_source_kind = $2, stale_source_id = $3, updated_at = $4 where product_id = $5 and stage_no = $6", [why, source_kind, source_id, t, product_id, s])
                x = audit.emit(db, "stage.stale", "stage", s, { product_id: product_id, stage_no: s, prior_status: st.status, reason: why })
                changed = append(changed, s)
            end if
        end for
        return { findings: stale_ids, stages: changed }
    end function

    ' Downstream stage numbers of `stage_no`, transitively, in order.
    function downstream(stage_no)
        out = []
        frontier = [stage_no]
        while count(frontier) > 0
            here = take_first(frontier)
            for each e in stages.edges()
                if e[0] = here and not contains(out, e[1]) then
                    out = append(out, e[1])
                    frontier = append(frontier, e[1])
                end if
            end for
        end while
        return sort(out)
    end function

end library
