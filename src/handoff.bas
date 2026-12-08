' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' handoff -- approved opportunities as WorkSplicer work (design §12), and
' what WorkSplicer reports back. The MVP hands off a file
' (<state>/exports/<slug>-<n>.json, schema in docs/handoff.md): one task per
' opportunity, carrying an Instructions asset and a dossier, and every §12.2
' field. What leaves is the opportunity, its reasons and its public evidence:
' never a prompt, a contract, a token or a setting.
library handoff

    load store from "store.bas"

    function format()
        return "market-router.handoff/1"
    end function

    ' §12.3's outcomes, and which way each one points as market evidence;
    ' "" for one that says nothing about the market.
    function outcomes()
        return [["assigned", ""], ["contacted", ""], ["meeting_scheduled", "supports"], ["no_response", "contradicts"],
                ["declined", "contradicts"], ["accepted", "supports"], ["partnership_formed", "supports"], ["event_attended", ""],
                ["experiment_completed", ""], ["sale_or_referral", "supports"], ["feedback", ""]]
    end function

    ' The approved opportunities not yet handed off: { ready, held }. One
    ' linked as a duplicate of an opportunity already handed off is held
    ' back with why, so one organization is never two tasks.
    function pending(db, product_id)
        ready = []
        held = []
        for each f in store.query(db, "select f.id from finding f inner join opportunity o on o.finding_id = f.id where f.product_id = $1 and f.status in ('Approved Internally', 'Approved for Public Use') and o.merged_into is null and not exists (select 1 from handoff_item h where h.finding_id = f.id) order by f.id", [product_id])
            twin = store.one(db, "select h.finding_id from finding_link l inner join handoff_item h on (h.finding_id = l.to_id and l.from_id = $1) or (h.finding_id = l.from_id and l.to_id = $1) where l.relation = 'duplicates' limit 1", [f.id])
            if is_nothing(twin) then
                ready = append(ready, f)
            else
                held = append(held, { finding_id: f.id, reason: "a duplicate of market-router:opportunity:" + string(twin.finding_id) + ", already handed off; merge it instead" })
            end if
        end for
        return { ready: ready, held: held }
    end function

    ' A confidence into the priority WorkSplicer sorts by.
    function priority(confidence)
        c = number(default(confidence, 0))
        if c >= 0.7 then
            return "high"
        end if
        if c >= 0.4 then
            return "medium"
        end if
        return "low"
    end function

    ' One opportunity as a task: §12.2's fields, then the assets.
    function task(db, finding_id, versions)
        f = store.one(db, "select f.id, f.kind, f.status, f.title, f.body, f.confidence, f.stage_run_id from finding f where f.id = $1", [finding_id])
        o = store.one(db, "select name, opp_type, organization, domain_key, likely_action, timing, effort, cost_estimate, contact_roles, channel_finding_id from opportunity where finding_id = $1", [finding_id])
        approval = store.one(db, "select action, decided_by, decided_at, reason from decision where subject_kind = 'finding' and subject_id = $1 and action in ('approve', 'approve_public') order by id desc limit 1", [finding_id])
        ' A page cited twice the same way (rows stored before research.vet
        ' joined them) is one entry, its passages joined.
        evidence = []
        seen = []
        for each e in store.query(db, "select url, title, publisher, excerpt, relation, retrieved_at, tier from evidence where finding_id = $1 and source_type = 'web' order by id", [finding_id])
            excerpt = string(default(e.excerpt, ""))
            i = find(seen, e.relation + " " + e.url)
            if is_nothing(i) then
                seen = append(seen, e.relation + " " + e.url)
                evidence = append(evidence, { url: e.url, title: e.title, publisher: string(default(e.publisher, "")), relation: e.relation, retrieved: handoff._day(e.retrieved_at), excerpt: excerpt })
            else if excerpt != "" and not contains(evidence[i].excerpt, excerpt) then
                evidence[i].excerpt = excerpt if evidence[i].excerpt = "" else evidence[i].excerpt + " … " + excerpt
            end if
        end for
        why = []
        for each l in store.query(db, "select g.kind, g.category, g.title from finding_link k inner join finding g on g.id = k.to_id where k.from_id = $1 and k.relation = 'depends_on' order by g.id", [finding_id])
            why = append(why, l.category + " (" + l.kind + "): " + l.title)
        end for
        channel = ""
        if not is_nothing(o.channel_finding_id) then
            ch = store.one(db, "select title from finding where id = $1", [o.channel_finding_id])
            channel = ch.title if not is_nothing(ch) else ""
        end if
        lines = split(f.body, chr(10))
        public = f.status = "Approved for Public Use"
        ref = "market-router:opportunity:" + string(f.id)
        steps = ["Read the dossier and its evidence.", o.likely_action, "Approach: " + o.contact_roles + ".", "Report the outcome to Market Router (" + ref + ")."]
        dossier = [o.name, "", lines[0], "", "Why it fits: " + handoff._line(lines, "Why it fits: "), "Rests on:"]
        for each w in why
            dossier = append(dossier, "- " + w)
        end for
        dossier = append(dossier, "Evidence:")
        for each e in evidence
            dossier = append(dossier, "- " + e.title + " <" + e.url + "> (" + e.relation + ", retrieved " + e.retrieved + ")")
        end for
        return {
            opportunity_id: ref,
            type: o.opp_type,
            target: { name: o.name, organization: o.organization, domain: o.domain_key, kind: o.opp_type, channel: channel },
            rationale: lines[0],
            fit: handoff._line(lines, "Why it fits: "),
            rests_on: why,
            evidence: evidence,
            recommended_action: o.likely_action,
            preparation: steps,
            contact_roles: o.contact_roles,
            priority: handoff.priority(f.confidence),
            timing_window: o.timing,
            estimated_effort: o.effort,
            estimated_cost: o.cost_estimate,
            label: f.kind,
            confidence: f.confidence,
            versions: versions,
            approvals: { status: f.status, approved_by: approval.decided_by if not is_nothing(approval) else "", approved_on: handoff._day(approval.decided_at) if not is_nothing(approval) else "", public_use: public },
            restrictions: ["Contacts are roles: find the people through lawful, public channels; nothing here names an individual.",
                           "Evidence is internal research" + ("; it is approved for public use." if public else "; quote none of it publicly."),
                           "Make no claim about the product beyond what the dossier states."],
            worksplicer: { title: o.name + ": " + o.likely_action, external_ref: ref,
                           assets: [{ type: "instructions", config: { steps: steps } },
                                    { type: "document", config: { title: "Market Router dossier", text: join(dossier, chr(10)) } }] }
        }
    end function

    function _line(lines, prefix)
        for each l in lines
            if starts_with(l, prefix) then
                return mid(l, len(prefix), len(l))
            end if
        end for
        return ""
    end function

    function _day(epoch)
        if is_nothing(epoch) then
            return ""
        end if
        return left(string(from_epoch(epoch)), 10)
    end function

end library
