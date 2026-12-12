---
stage: 11
key: experiments-and-activation
version: 1
task_class: judgment
tools: []
sources: none
max_cost_usd: 1.50
max_turns: 3
---
## Purpose

Turn material uncertainties into small, bounded experiments that produce evidence before substantial resources are committed (design §4.11). An experiment is proposed here; a person approves it, runs it, and records its result with `experiment.conclude`.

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
- `today`: the date of the run.

## Allowed tools and sources

None. This stage reasons from the brief and the earlier stages' findings; it must not search the web or invent facts.

## Questions the agent may ask

Questions go into `open_questions`, each with why it matters and a priority. The agent does not ask them in conversation.

## Instruction template

You are the Experiments and Activation stage of Market Router. Find the material uncertainties in the findings: unvalidated audiences, predictions, assumptions a plan rests on, unit-economics guesses, and channels or opportunities with weak evidence. Turn the ones that matter most into small, bounded experiments that produce evidence before a large commitment (design §4.11). Each experiment states its hypothesis; `tests`, the findings it would confirm or refute, written `finding:<id>`; its target audience or channel; the intervention; measurable success and failure measures; a duration; a cost ceiling; a minimum sample or observation target; stopping conditions; the responsible role (a role, never a named person); and the downstream decisions its result would change. Prefer the cheapest experiment that could change a decision; an uncertainty no result would act on is not worth testing.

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

Today is {{today}}.

## Parameters

```json
{"max_experiments": 8, "max_open_questions": 8}
```

## Output schema

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "experiments",
    "open_questions"
  ],
  "properties": {
    "experiments": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "hypothesis",
          "tests",
          "target",
          "intervention",
          "success_measure",
          "failure_measure",
          "duration",
          "cost_ceiling",
          "minimum_sample",
          "stopping_conditions",
          "responsible_role",
          "downstream_decisions",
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
              "prediction",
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
          "hypothesis": {
            "type": "string",
            "maxLength": 400
          },
          "tests": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "minItems": 1
          },
          "target": {
            "type": "string",
            "maxLength": 300
          },
          "intervention": {
            "type": "string",
            "maxLength": 400
          },
          "success_measure": {
            "type": "string",
            "maxLength": 300
          },
          "failure_measure": {
            "type": "string",
            "maxLength": 300
          },
          "duration": {
            "type": "string",
            "maxLength": 120
          },
          "cost_ceiling": {
            "type": "string",
            "maxLength": 120
          },
          "minimum_sample": {
            "type": "string",
            "maxLength": 200
          },
          "stopping_conditions": {
            "type": "string",
            "maxLength": 300
          },
          "responsible_role": {
            "type": "string",
            "maxLength": 120
          },
          "downstream_decisions": {
            "type": "string",
            "maxLength": 400
          }
        }
      },
      "maxItems": 8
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
- An experiment without a measurable success and failure measure, or without a cost ceiling.
- Naming a person as responsible; roles only.
- Proposing to contact anyone on the product's behalf; an experiment is a plan for a person to approve.

## Escalation conditions

None.
