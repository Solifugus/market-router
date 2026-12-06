# Operations

Generated from `ops.catalog()` by `make ops-doc`; do not edit. MCP publishes each name with `.` spelled `_`.

| Operation | MCP tool | Class | Needs | Inputs | Summary |
|---|---|---|---|---|---|
| `health.readiness` | `health_readiness` | read | view |  | Whether the database is open and migrated, which provider is configured, and what is queued or running. |
| `product.list` | `product_list` | read | view |  | Every product, with its latest version number and how many stages have been touched. |
| `product.get` | `product_get` | read | view | product_id:integer | One product: its versions and the state of each of the twelve stages. |
| `product.create` | `product_create` | command | analyze | name:text, brief:text, label:text? | Create a product from a name and the creator's brief. Version 1 is a draft; every stage starts Not Started. |
| `stage.status` | `stage_status` | read | view | product_id:integer, stage_no:integer | One stage of one product: status, stale reason, active contract version and last run. |
| `stage.run` | `stage_run` | command | analyze | product_id:integer, stage_no:integer, idempotency_key:text?, provider:text?, budget_usd:text? | Queue a run of a stage against its active contract. Returns at once with the run id; poll run.status. |
| `run.status` | `run_status` | read | view | run_id:integer | A run's status, provider, cost and model attempts. finished is true once it has ended. |
| `run.list` | `run_list` | read | view | product_id:integer, limit:integer? | The most recent runs of a product. |
| `finding.list` | `finding_list` | read | view | product_id:integer, stage_no:integer?, status:text?, kind:text? | A product's findings, optionally one stage, status or kind, each with its evidence count. |
| `finding.get` | `finding_get` | read | view | finding_id:integer | One finding with its evidence, links and decisions. |
| `contract.get` | `contract_get` | read | view | stage_no:integer | A stage's active contract version and its version history. |

