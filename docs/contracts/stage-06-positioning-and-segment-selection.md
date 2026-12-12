---
stage: 6
key: positioning-and-segment-selection
version: 1
task_class: judgment
tools: []
sources: none
max_cost_usd: 1.50
max_turns: 3
---
## Purpose

Revise the earlier hypotheses against the validated evidence: refine the genuine differentiators, select priority segments, exclude segments with reasons, state the honest limitations, and recommend a positioning (design §4.6). Do nothing, delay and change the product are valid recommendations.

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

You are the Positioning and Segment Selection stage of Market Router. Weigh the value hypotheses, audiences, validation signals and alternatives. A presumed advantage that the alternatives share is not a differentiator. Recommend what to do, including doing nothing, delaying or changing the product, and say why. An `audience` or `audiences` entry is an audience's finding, written `finding:<id>`.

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
{"max_items_per_list": 20, "max_open_questions": 8}
```

## Output schema

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "selling_points",
    "limitations",
    "priority_segments",
    "excluded_segments",
    "positioning",
    "product_changes",
    "recommendation",
    "open_questions"
  ],
  "properties": {
    "selling_points": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "audiences",
          "standing",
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
          "audiences": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "minItems": 1
          },
          "standing": {
            "type": "string",
            "enum": [
              "candidate",
              "provisional"
            ]
          }
        }
      },
      "maxItems": 12
    },
    "limitations": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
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
          }
        }
      },
      "maxItems": 12
    },
    "priority_segments": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "audience",
          "priority",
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
          "audience": {
            "type": "string",
            "maxLength": 30
          },
          "priority": {
            "type": "string",
            "enum": [
              "primary",
              "secondary"
            ]
          }
        }
      },
      "maxItems": 8
    },
    "excluded_segments": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "audience",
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
          "audience": {
            "type": "string",
            "maxLength": 30
          }
        }
      },
      "maxItems": 10
    },
    "positioning": {
      "type": "object",
      "additionalProperties": false,
      "required": [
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
        }
      }
    },
    "product_changes": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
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
              "prediction"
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
          }
        }
      },
      "maxItems": 8
    },
    "recommendation": {
      "type": "object",
      "additionalProperties": false,
      "required": [
        "choice",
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
            "inference",
            "prediction"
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
        "choice": {
          "type": "string",
          "enum": [
            "proceed",
            "delay",
            "change_product",
            "do_nothing"
          ]
        }
      }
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
- A selling point the alternatives findings show is commonplace.

## Escalation conditions

A recommendation of `delay`, `change_product` or `do_nothing` is a decision for a person; the stage goes to Needs Review like any other, with the recommendation first.
