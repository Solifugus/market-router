' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' migrations -- the schema, as the ordered list of changes that build it.
' A released migration is never edited: a database in the field has run it.
' Conventions: epoch-second integers, 0/1 booleans, money(USD), JSON text in
' *_json columns, organization_id on every business row (design §13.2).
library migrations

    function version()
        return 9
    end function

    function steps()
        return [
            { version: 1, name: "skeleton", statements: migrations._v1() },
            { version: 2, name: "research", statements: migrations._v2() },
            { version: 3, name: "turns", statements: ["alter table model_run add column turns integer"] },
            { version: 4, name: "opportunities", statements: migrations._v4() },
            { version: 5, name: "event organization", statements: ["alter table event add column organization_id integer", "update event set organization_id = 1"] },
            { version: 6, name: "reports", statements: ["create table report_snapshot (id integer serial primary key, organization_id integer not null, product_id integer not null references product(id), product_version_id integer not null references product_version(id), kind text not null, as_of integer not null, snapshot_json text not null, md_path text not null, pdf_path text not null, md_hash text not null, pdf_hash text not null, created_by text not null, created_at integer not null)"] },
            { version: 7, name: "handoff", statements: [
                "create table handoff (id integer serial primary key, organization_id integer not null, product_id integer not null references product(id), n integer not null, path text not null, hash text not null, tasks integer not null, exported_by text not null, exported_at integer not null, unique (product_id, n))",
                "create table handoff_item (handoff_id integer not null references handoff(id), finding_id integer not null unique references finding(id), primary key (handoff_id, finding_id))",
                "create table opportunity_outcome (id integer serial primary key, finding_id integer not null references finding(id), outcome text not null, summary text not null, occurred_on text not null, reported_by text not null, at integer not null)"] },
            { version: 8, name: "experiments", statements: [
                "create table experiment (finding_id integer primary key references finding(id), product_id integer not null references product(id), hypothesis text not null, target text not null, intervention text not null, success_measure text not null, failure_measure text not null, duration text not null, cost_ceiling text not null, minimum_sample text not null, stopping_conditions text not null, responsible_role text not null, downstream_decisions text not null, status text not null default 'Planned' check (status in ('Planned','Concluded')), result text check (result in ('supported','refuted','inconclusive')), result_summary text, concluded_on text, concluded_by text)",
                "create table experiment_test (experiment_id integer not null references experiment(finding_id), finding_id integer not null references finding(id), primary key (experiment_id, finding_id))"] },
            { version: 9, name: "strategy", statements: [
                "create table strategy_version (id integer serial primary key, organization_id integer not null, product_id integer not null, version_no integer not null, values_json text not null, created_by text not null, created_at integer not null, unique (organization_id, product_id, version_no))",
                "alter table stage_run add column strategy_ref text"] }
        ]
    end function

    function _v1()
        return [
            "create table organization (id integer serial primary key, name text not null, created_at integer not null)",
            "create table actor (id integer serial primary key, organization_id integer not null references organization(id), kind text not null check (kind in ('person','machine','system')), name text not null unique, role text not null check (role in ('administrator','analyst','reviewer','viewer')), token_hash text, enabled integer not null default 1, created_at integer not null)",
            "create table product (id integer serial primary key, organization_id integer not null references organization(id), slug text not null unique, name text not null, created_at integer not null, created_by text not null)",
            "create table product_version (id integer serial primary key, product_id integer not null references product(id), version_no integer not null, label text not null default '', brief text not null, status text not null check (status in ('draft','approved','superseded')), approved_at integer, approved_by text, created_at integer not null, unique (product_id, version_no))",
            "create table config_version (id integer serial primary key, organization_id integer not null references organization(id), product_id integer, version_no integer not null, body_json text not null, status text not null check (status in ('draft','active','superseded')), created_at integer not null)",
            "create table stage (no integer primary key, key text not null unique, name text not null, purpose text not null)",
            "create table stage_dependency (from_no integer not null references stage(no), to_no integer not null references stage(no), primary key (from_no, to_no))",
            "create table stage_state (product_id integer not null references product(id), stage_no integer not null references stage(no), status text not null check (status in ('Not Started','In Progress','Needs Review','Approved','Stale','Blocked','Failed')), stale_reason text, stale_source_kind text, stale_source_id integer, last_run_id integer, updated_at integer not null, primary key (product_id, stage_no))",
            "create table contract (id integer serial primary key, stage_no integer not null references stage(no), key text not null unique)",
            "create table contract_version (id integer serial primary key, contract_id integer not null references contract(id), version_no integer not null, status text not null check (status in ('draft','active','archived','rolled_back')), task_class text not null, body_md text not null, checksum text not null, purpose text not null, inputs_md text not null, tools_json text not null, questions_md text not null, instruction_md text not null, params_json text not null, output_schema_json text not null, evidence_rules_md text not null, validation_json text not null, stopping_md text not null, prohibited_md text not null, escalation_md text not null, max_cost_usd text not null, max_turns integer not null, created_at integer not null, activated_at integer, activated_by text, unique (contract_id, version_no))",
            "create table job (id integer serial primary key, kind text not null check (kind in ('stage_run','research','report','embed')), ref_id integer not null, state text not null check (state in ('pending','running','done','failed','cancelled')), attempt integer not null default 0, max_attempts integer not null default 2, next_at integer not null, cancel_requested integer not null default 0, locked_at integer, error text, created_at integer not null, updated_at integer not null)",
            "create table stage_run (id integer serial primary key, product_id integer not null references product(id), product_version_id integer not null references product_version(id), config_version_id integer, stage_no integer not null references stage(no), contract_version_id integer not null references contract_version(id), status text not null check (status in ('queued','running','validating','done','failed','cancelled')), idempotency_key text unique, inputs_hash text not null, requested_by text not null, via text not null, provider text not null, budget_usd text not null, cost_usd text, summary text, error text, created_at integer not null, started_at integer, finished_at integer)",
            "create table model_run (id integer serial primary key, stage_run_id integer not null references stage_run(id), job_id integer not null references job(id), provider text not null, model text not null, task_class text not null, contract_version_id integer not null references contract_version(id), attempt integer not null, request_json text not null, response_text text, status text not null check (status in ('running','done','failed','cancelled')), tokens_input integer, tokens_output integer, tokens_cache_read integer, tokens_cache_write integer, cost_usd text, external_ref text, started_at integer not null, finished_at integer, error text)",
            "create table finding (id integer serial primary key, product_id integer not null references product(id), product_version_id integer not null references product_version(id), stage_no integer not null references stage(no), stage_run_id integer, contract_version_id integer, kind text not null check (kind in ('fact','inference','prediction','decision','unknown')), category text not null, key text not null, title text not null, body text not null, confidence number, status text not null check (status in ('Proposed','Evidence Collected','Needs Review','Approved Internally','Approved for Public Use','Rejected','Postponed','Stale','Withdrawn')), status_reason text, stale_reason text, superseded_by integer, created_by text not null, created_at integer not null, updated_at integer not null)",
            "create index finding_lookup on finding (product_id, stage_no, key)",
            "create table finding_link (from_id integer not null references finding(id), to_id integer not null references finding(id), relation text not null check (relation in ('depends_on','supports','contradicts','duplicates','supersedes')), primary key (from_id, to_id, relation))",
            "create table evidence (id integer serial primary key, product_id integer not null references product(id), finding_id integer not null references finding(id), model_run_id integer, relation text not null check (relation in ('supports','contradicts')), url text not null, title text not null, publisher text, source_type text not null, tier integer not null, retrieved_at integer not null, excerpt text, credibility text, version_note text, public_use_ok integer not null default 0, access_note text, content_hash text, created_at integer not null)",
            "create table decision (id integer serial primary key, product_id integer not null references product(id), subject_kind text not null, subject_id integer not null, action text not null check (action in ('approve','approve_public','reject','postpone','request_evidence','mark_uncertain','merge','return_to_stage','withdraw')), reason text not null, prior_status text not null, new_status text not null, decided_by text not null, decided_at integer not null)",
            "create table audit_event (id integer serial primary key, organization_id integer not null, actor text not null, via text not null, client text not null, op text not null, subject_kind text not null, subject_id integer, outcome text not null, details_json text not null, at integer not null)",
            "create table event (id integer serial primary key, kind text not null, subject_kind text not null, subject_id integer not null, payload_json text not null, at integer not null)"
        ]
    end function

    ' Phase D: the typed side tables keyed by the finding they describe
    ' (docs/decisions.md, "the finding is the spine"), and the citations a
    ' run made that the source policy refused.
    function _v2()
        return [
            "create table audience (finding_id integer primary key references finding(id), product_id integer not null references product(id), market_type text not null check (market_type in ('business','professional','consumer','government','education','nonprofit','hybrid')), user_role text not null, buyer_role text not null, beneficiary text not null, influencer text not null, urgency_trigger text not null, likely_objection text not null, willingness text not null)",
            "create table alternative (finding_id integer primary key references finding(id), product_id integer not null references product(id), name text not null, alt_type text not null check (alt_type in ('direct','partial','status_quo')), vendor text not null, pricing_note text not null, jobs_covered text not null, gaps text not null)",
            "create table channel (finding_id integer primary key references finding(id), product_id integer not null references product(id), name text not null, channel_class text not null, lifecycle text not null default 'Discovered' check (lifecycle in ('Discovered','Researching','Approved','Pursuing','Onboarding','Active','Paused','Rejected','Retired')), causal_path text not null, scores_json text not null)",
            "create table citation_refused (id integer serial primary key, stage_run_id integer not null references stage_run(id), finding_key text not null, url text not null, host text not null, tier integer not null, reason text not null, at integer not null)"
        ]
    end function

    ' M7: opportunities with identity keys, rejected findings kept down
    ' unless what they rest on changes, and optional embeddings for near
    ' duplicates (HNSW, nearest-neighbour over the table alone).
    function _v4()
        return [
            "create table opportunity (finding_id integer primary key references finding(id), product_id integer not null references product(id), name text not null, opp_type text not null, organization text not null, domain_key text not null, name_key text not null, channel_finding_id integer, likely_action text not null, timing text not null, effort text not null check (effort in ('low','medium','high')), cost_estimate text not null, contact_roles text not null, merged_into integer)",
            "create index opportunity_domain on opportunity (product_id, domain_key)",
            "create index opportunity_name on opportunity (product_id, name_key)",
            "create table rejection_basis (decision_id integer not null references decision(id), kind text not null check (kind in ('finding','brief')), ref_id integer not null, body_hash text not null, primary key (decision_id, kind, ref_id))",
            "create table finding_suppressed (id integer serial primary key, stage_run_id integer not null references stage_run(id), finding_key text not null, matched_finding_id integer not null, reason text not null, at integer not null)",
            "create table opportunity_embedding (finding_id integer primary key references finding(id), model text not null, e vector(768))",
            "create index opportunity_embedding_e on opportunity_embedding using hnsw (e vector_cosine_ops)"
        ]
    end function

end library
