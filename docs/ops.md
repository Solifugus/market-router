# Operations

Generated from `ops.catalog()` by `make ops-doc`; do not edit. MCP publishes each name with `.` spelled `_`.

| Operation | MCP tool | Class | Needs | Inputs | Summary |
|---|---|---|---|---|---|
| `health.readiness` | `health_readiness` | read | view |  | Whether the database is open and migrated, which provider is configured, and what is queued or running. |
| `product.list` | `product_list` | read | view |  | Every product, with its latest version number and how many stages have been touched. |
| `product.get` | `product_get` | read | view | product_id:integer | One product: its versions, its latest brief and the state of each of the twelve stages. |
| `product.create` | `product_create` | command | analyze | name:text, brief:text, label:text? | Create a product from a name and the creator's brief. Version 1 is a draft; every stage starts Not Started. |
| `stage.status` | `stage_status` | read | view | product_id:integer, stage_no:integer | One stage of one product: status, stale reason, active contract version and last run. |
| `stage.run` | `stage_run` | command | analyze | product_id:integer, stage_no:integer, idempotency_key:text?, provider:text?, budget_usd:text? | Queue a run of a stage against its active contract. Returns at once with the run id; poll run.status. |
| `run.status` | `run_status` | read | view | run_id:integer | A run's status, provider, cost and model attempts; finished is true once it has ended, and failure says why it failed. |
| `run.list` | `run_list` | read | view | product_id:integer, limit:integer? | The most recent runs of a product. |
| `finding.list` | `finding_list` | read | view | product_id:integer, stage_no:integer?, status:text?, kind:text? | A product's findings, optionally one stage, status or kind, each with its evidence count. |
| `finding.get` | `finding_get` | read | view | finding_id:integer | One finding with its evidence, links and decisions. |
| `contract.get` | `contract_get` | read | view | stage_no:integer | A stage's active contract version and its version history. |
| `product.revise` | `product_revise` | command | analyze | product_id:integer, brief:text, label:text? | A new draft version of a product from a revised brief. An older unapproved draft is superseded. |
| `product_version.approve` | `product_version_approve` | command | review | product_version_id:integer | Approve a draft product version; the version approved before it is superseded. |
| `run.cancel` | `run_cancel` | command | analyze | run_id:integer | Cancel a run. A queued run ends at once; a running one is flagged and the pump stops it. |
| `finding.propose` | `finding_propose` | command | analyze | product_id:integer, stage_no:integer, kind:text, title:text, body:text, category:text?, key:text?, confidence:number?, depends_on:integers? | A person states a finding: fact, inference, prediction, decision or unknown, resting on the findings in depends_on. It is Proposed until decided. |
| `finding.decide` | `finding_decide` | command | review | finding_id:integer, action:text, reason:text?, into:integer? | Decide a finding: approve, approve_public, reject, postpone, withdraw, request_evidence, mark_uncertain, return_to_stage (which marks it and what rests on it Stale) or merge (into another finding of the same category). All but approve, approve_public and postpone need a reason. A rejected finding is not proposed again unless what it rests on changes. |
| `contract.draft` | `contract_draft` | command | analyze | stage_no:integer | A draft cloned from a stage's active contract, or the draft already open. |
| `contract.update_draft` | `contract_update_draft` | command | analyze | contract_version_id:integer, body_md:text | Replace a draft contract's whole text. It must parse and keep its stage, key and version. |
| `contract.activate` | `contract_activate` | command | administer | contract_version_id:integer | Make a draft the stage's active contract; the former active version is archived. |
| `event.recent` | `event_recent` | event | view | since_id:integer?, limit:integer? | Events after since_id, oldest first, and last_id to ask from next time. |
| `audit.recent` | `audit_recent` | read | administer | since_id:integer?, limit:integer? | Audit records after since_id, oldest first: who attempted which change, through what, with what outcome. |
| `actor.list` | `actor_list` | read | administer |  | Every actor that can hold a token, with its role and whether it is enabled. |
| `actor.create` | `actor_create` | command | administer | name:text, role:text, kind:text? | A new person or machine with a role. Answers its bearer token, once; only the token's hash is kept. |
| `actor.disable` | `actor_disable` | command | administer | actor_id:integer | Stop an actor's token working. Not oneself, and not the last enabled administrator. |
| `actor.enable` | `actor_enable` | command | administer | actor_id:integer | Let a disabled actor's token work again. |
| `report.create` | `report_create` | command | analyze | product_id:integer | A dated report of a product as it stands now, as Markdown and PDF: the executive summary, audiences and validation, competition, channels and opportunities, every conclusion labelled, with freshness and numbered sources. |
| `report.get` | `report_get` | read | view | report_id:integer | One report: where its files are, their hashes, and its Markdown. |
| `report.list` | `report_list` | read | view | product_id:integer | A product's reports, newest first. |
| `handoff.export` | `handoff_export` | integration | review | product_id:integer | Hand the approved opportunities not yet handed off to WorkSplicer, as one package file (docs/handoff.md): a task each, with its rationale, evidence, recommended action, timing, effort, cost, versions and restrictions. |
| `strategy.get` | `strategy_get` | read | view | product_id:integer? | The strategic configuration (design §9): the organization's defaults and, with a product_id, the product's goals and constraints over them, field by field, with what each overrides. Stage runs are given it and record its versions. |
| `strategy.set_defaults` | `strategy_set_defaults` | command | administer | values:record | A new version of the organization's defaults: any of desired_outcome, readiness, timing, budget_range, support_capacity, support_tolerance, markets, excluded, deployment_constraints, pricing_constraints, sales_cycles, revenue, constraints, as text; "" clears one. |
| `strategy.set_goals` | `strategy_set_goals` | command | review | product_id:integer, values:record | A new version of a product's goals and constraints, the same fields as strategy.set_defaults; a product's value overrides the organization's. desired_outcome is revenue, adoption, feedback, partnerships or market_share. |
| `experiment.list` | `experiment_list` | read | view | product_id:integer | A product's experiments (Stage 11): hypothesis, what each tests, its measures, limits and responsible role, and once concluded its result. |
| `experiment.conclude` | `experiment_conclude` | command | review | finding_id:integer, result:text, summary:text, occurred_on:text? | Record how an approved experiment came out: supported, refuted or inconclusive, with what was observed. A supported or refuted result becomes evidence on each finding it tested; an experiment.completed event follows. |
| `outcome.accept` | `outcome_accept` | integration | analyze | opportunity_id:text, outcome:text, summary:text?, occurred_on:text? | WorkSplicer's outcome for a handed-off opportunity (assigned, contacted, meeting_scheduled, no_response, declined, accepted, partnership_formed, event_attended, experiment_completed, sale_or_referral, feedback). One that says something about the market becomes evidence on it. |
| `actor.rotate_token` | `actor_rotate_token` | command | view | actor_id:integer | A new bearer token for an actor, answered once; the old one stops working. Anyone may rotate their own; another's needs administer. |

