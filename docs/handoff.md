# WorkSplicer handoff package

What Market Router hands WorkSplicer (design §12): approved opportunities as
work. WorkSplicer accepts no machine-facing API apart from its asset
contract and has not built an intake for this yet, so the MVP hands off a
**file**, `<state>/exports/<product-slug>-<n>.json`, made by
`handoff.export` (MCP `handoff_export`, needs the review permission). When
WorkSplicer publishes an operation for it, the same package is its body.

## Rules

- Only opportunities a person approved (Approved Internally or Approved for
  Public Use) leave, each **once**: a handed-off opportunity is never in a
  later package. One linked as a duplicate of an opportunity already handed
  off is held back with the reason, to be merged instead.
- Contacts are **roles**, never named individuals.
- Nothing internal leaves: no prompt, contract, instruction, token, setting,
  budget or provider. `handoff_test` searches every package for them.
- Evidence is internal unless the opportunity is Approved for Public Use;
  `restrictions` says which.

## The package

```json
{
  "format": "market-router.handoff/1",
  "exported_on": "2026-12-07",
  "source": { "app": "Market Router", "product": "DBman", "product_slug": "dbman", "handoff": 1 },
  "tasks": [ <task>, ... ]
}
```

## A task

Every field of design §12.2, then the task as WorkSplicer would hold it.

| Field | §12.2 | What it holds |
|---|---|---|
| `opportunity_id` | opportunity identifier | `market-router:opportunity:<finding id>`, stable; outcomes refer to it |
| `type` | type | `direct_buyer`, `reseller`, `referral_partner`, `msp`, `integrator`, `association`, `buying_group`, `marketplace`, `partner_program`, `creator`, `publication`, `community`, `conference`, `sponsorship`, `speaking` or `experiment` |
| `target` | target organization, person, event, community or program | `{ name, organization, domain, kind, channel }`; `domain` is the organization's own host or `""` |
| `rationale`, `fit`, `rests_on` | rationale | the statement, why it fits, and the findings it rests on (`category (kind): title`) |
| `evidence` | evidence | `[{ url, title, publisher, relation, retrieved, excerpt }]`, web sources only |
| `recommended_action` | recommended action | the likely action, in one sentence |
| `preparation`, `contact_roles` | suggested communication or preparation | steps to take first, and the roles to approach |
| `priority` | priority | `high` (confidence ≥ 0.7), `medium` (≥ 0.4) or `low` |
| `timing_window` | timing window | as the research found it, e.g. "Next quarter", "Spring" |
| `estimated_effort`, `estimated_cost` | estimated effort and cost | `low`/`medium`/`high`, and the cost in words |
| `versions` | product and strategy versions | `{ product_version, product_version_status, contracts }`, the contract versions behind positioning (Stage 6) and the opportunity (Stage 9) |
| `approvals`, `restrictions` | restrictions or approvals | `{ status, approved_by, approved_on, public_use }`, and what the receiver may and may not do |
| `label`, `confidence` | | the finding's kind (fact, inference, prediction) and confidence |
| `worksplicer` | | `{ title, external_ref, assets }`: an `instructions` asset whose `config.steps` is the preparation (WorkSplicer's Instructions asset type), and a `document` asset holding the dossier as text |

## Outcomes back

`outcome.accept` (MCP `outcome_accept`, analyze permission) records
WorkSplicer's word on a handed-off opportunity:

```json
{ "opportunity_id": "market-router:opportunity:51", "outcome": "declined",
  "summary": "They standardised on DBeaver PRO last year.", "occurred_on": "2026-12-10" }
```

`outcome` is one of design §12.3's: `assigned`, `contacted`,
`meeting_scheduled`, `no_response`, `declined`, `accepted`,
`partnership_formed`, `event_attended`, `experiment_completed`,
`sale_or_referral`, `feedback`. Every one is an `opportunity_outcome` row
and an `opportunity.outcome` event. One that says something about the
market also becomes evidence on the opportunity (source type `outcome`):
`meeting_scheduled`, `accepted`, `partnership_formed` and `sale_or_referral`
support it; `no_response` and `declined` contradict it. WorkSplicer remains
the authority for the communication itself; only the summary is kept.
