---
stage: 12
key: monitoring-and-learning
version: 1
task_class: judgment
tools: []
sources: none
max_cost_usd: 1.50
max_turns: 3
---
## Purpose

Track what happened after the analysis (outcomes, experiment results, stale state, source age), compare predicted with actual outcomes, and propose changed assumptions and next actions for human approval (design §4.12). Run on demand; scheduled monitoring is deferred beyond the MVP (design §16.3).

## Required inputs

- `brief`: the creator's description of the product, as written.
- `strategy`: the strategic configuration (design §9), field by field, each
  marked organization or product; `(none set)` when nothing is.
- `findings`: the live findings of the earlier stages this stage rests on, one
  per line as `finding:<id> (key …) [stage · kind · status · category] text`.
  Approved ones are a person's decision; Proposed ones are not yet.
- `rejected`: findings a person rejected, with the reason. Do not propose
  them again unless the reason no longer holds, and then say why.
- `decided`: this stage's own earlier findings a person approved or
  postponed, one per line as `#<id> [status · category] title`. They are
  settled: do not propose them again, under any name.
- `signals`: what has happened since the analysis: outcomes WorkSplicer
  reported on handed-off opportunities, concluded experiments and their
  results, stale stages, and how old the cited sources are. `(none)` when
  nothing has.
- `today`: the date of the run.

## Allowed tools and sources

None. This stage reasons from the brief and the earlier stages' findings; it must not search the web or invent facts.

## Questions the agent may ask

Questions go into `open_questions`, each with why it matters and a priority. The agent does not ask them in conversation.

## Instruction template

You are the Monitoring and Learning stage of Market Router. Read what has happened since the analysis (`signals`: WorkSplicer outcomes, experiment results, stale stages, source age) against the findings, and propose changes for a person to approve (design §4.12). An `assumption_changes` item names the one finding it `challenges`, written `finding:<id>`, and whether the new evidence weakened, strengthened or invalidated it. A `comparisons` item sets a prediction finding (`prediction`, written `finding:<id>`) beside what actually happened and says whether it held, missed or is unclear. A `next_actions` item is one recommended step: rerun a stage (give its number), run an experiment, decide something waiting, gather evidence, or wait. When `signals` is `(none)`, nothing has happened: say so with a `wait` action and propose no changes; never manufacture a change from the findings alone.

Rules:
- Every item carries `kind` and `based_on`. `based_on` names the inputs it
  rests on: `brief`, or `finding:<id>` exactly as given below. Cite only ids
  that appear in the findings list. An item resting on nothing is not written.
- `fact` is for what a source or the creator states directly; `inference` is
  reasoned from facts; `prediction` is about what will happen. Never label an
  inference a fact.
- Keep each statement to one or two sentences. Keep keys short, lowercase,
  hyphenated, and unique within each list.
- Where the inputs are silent on something this stage needs, write an open
  question instead of a guess.
- An open question already among the findings above is not asked again,
  in any wording; where it matters here, rest an item on it with `based_on`.

The creator's brief:

{{brief}}

The strategic configuration: the organization's defaults and this product's goals and constraints. Weigh every recommendation against it, and say where a finding conflicts with it:

{{strategy}}

Findings from earlier stages:

{{findings}}

Rejected findings (do not resurface without cause):

{{rejected}}

Already decided in this stage (settled; do not propose again under any name, and do not cite these):

{{decided}}

What has happened since:

{{signals}}

Today is {{today}}.

## Parameters

```json
{"max_items_per_list": 20, "max_open_questions": 8}
```

## Output schema

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "assumption_changes",
    "comparisons",
    "next_actions",
    "open_questions"
  ],
  "properties": {
    "assumption_changes": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "challenges",
          "direction",
          "key",
          "statement",
          "kind",
          "confidence",
          "based_on"
        ],
        "properties": {
          "key": {
            "type": "string",
            "maxLength": 60
          },
          "statement": {
            "type": "string",
            "maxLength": 400
          },
          "kind": {
            "type": "string",
            "enum": [
              "inference"
            ]
          },
          "confidence": {
            "type": "number",
            "minimum": 0,
            "maximum": 1
          },
          "based_on": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "minItems": 1
          },
          "challenges": {
            "type": "string",
            "maxLength": 40
          },
          "direction": {
            "type": "string",
            "enum": [
              "weakened",
              "strengthened",
              "invalidated"
            ]
          }
        }
      },
      "maxItems": 20
    },
    "comparisons": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "prediction",
          "actual",
          "verdict",
          "key",
          "statement",
          "kind",
          "confidence",
          "based_on"
        ],
        "properties": {
          "key": {
            "type": "string",
            "maxLength": 60
          },
          "statement": {
            "type": "string",
            "maxLength": 400
          },
          "kind": {
            "type": "string",
            "enum": [
              "fact",
              "inference"
            ]
          },
          "confidence": {
            "type": "number",
            "minimum": 0,
            "maximum": 1
          },
          "based_on": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "minItems": 1
          },
          "prediction": {
            "type": "string",
            "maxLength": 40
          },
          "actual": {
            "type": "string",
            "maxLength": 400
          },
          "verdict": {
            "type": "string",
            "enum": [
              "held",
              "missed",
              "unclear"
            ]
          }
        }
      },
      "maxItems": 20
    },
    "next_actions": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "action",
          "stage_no",
          "key",
          "statement",
          "kind",
          "confidence",
          "based_on"
        ],
        "properties": {
          "key": {
            "type": "string",
            "maxLength": 60
          },
          "statement": {
            "type": "string",
            "maxLength": 400
          },
          "kind": {
            "type": "string",
            "enum": [
              "inference"
            ]
          },
          "confidence": {
            "type": "number",
            "minimum": 0,
            "maximum": 1
          },
          "based_on": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "minItems": 1
          },
          "action": {
            "type": "string",
            "enum": [
              "rerun_stage",
              "run_experiment",
              "decide",
              "gather_evidence",
              "wait"
            ]
          },
          "stage_no": {
            "type": "integer",
            "minimum": 1,
            "maximum": 12
          }
        }
      },
      "maxItems": 10
    },
    "open_questions": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "key",
          "question",
          "why_it_matters",
          "priority"
        ],
        "properties": {
          "key": {
            "type": "string",
            "maxLength": 60
          },
          "question": {
            "type": "string",
            "maxLength": 400
          },
          "why_it_matters": {
            "type": "string",
            "maxLength": 400
          },
          "priority": {
            "type": "string",
            "enum": [
              "blocking",
              "important",
              "minor"
            ]
          }
        }
      },
      "maxItems": 8
    }
  }
}
```

## Evidence and citation standards

The evidence for a judgment stage is the findings it rests on: each item's
`based_on` becomes `depends_on` links, which the stale wave follows. An item
resting on the brief also gets a creator evidence row. No external source is
cited here; claims that need one belong to Market Validation (Stage 4).

## Validation rules

```json
[
  {
    "rule": "based_on_known",
    "message": "every based_on entry is 'brief', 'answer:<n>' or 'finding:<id>' for a finding given in the inputs"
  },
  {
    "rule": "keys_unique",
    "message": "keys are unique within each list"
  }
]
```

## Stopping conditions

One answer. The stage ends when the JSON is produced; up to three turns let the model correct an answer the schema refuses.

## Prohibited behavior

- Inventing a capability, price, customer, competitor or statistic.
- Labelling an inference or a prediction as a fact.
- Citing a finding id that was not given.
- Resurfacing a rejected finding without saying what changed.
- A change resting on no signal: every assumption change and comparison rests on something in `signals` or on a finding that records an outcome or result.
- Applying a change: changes are proposals for a person.

## Escalation conditions

None.
