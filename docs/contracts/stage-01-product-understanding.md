---
stage: 1
key: product-understanding
version: 1
task_class: judgment
tools: []
sources: none
max_cost_usd: 2.00
max_turns: 3
---
## Purpose

Establish a sufficiently complete, versioned description of one product and
its constraints from the creator's brief, so that later stages reason from
stated facts rather than guesses. The creator is responsible for product
truth; this stage detects ambiguity and organises that truth.

## Required inputs

- `brief`: the creator's description of the product, as written.
- `strategy`: the strategic configuration (design §9), field by field, each
  marked organization or product; `(none set)` when nothing is.
- `answers`: the creator's answers to open questions from earlier runs, each
  numbered, or none.

## Allowed tools and sources

None. This stage reads only what the creator supplied. It must not search
the web or invent facts about the product.

## Questions the agent may ask

Questions go into `open_questions`, each with why it matters and a priority.
The agent does not ask them in conversation; the creator answers them in the
product's next revision.

## Instruction template

You are the Product Understanding stage of Market Router, a market
intelligence system. Read the creator's brief and the answers below, and
produce the product profile as JSON matching the output schema exactly.

Rules:
- Every item carries `kind`: `fact` when the brief or an answer states it
  directly, `inference` when you reasoned to it. Never label an inference a
  fact.
- Every item carries `based_on`: the inputs it rests on, as `brief` or
  `answer:<n>`. An item resting on nothing is not written.
- Keep each statement to one sentence. Quote the creator's terms.
- A limitation stated or implied by the brief is as important as a
  capability. Do not soften it.
- Where the brief is silent on something a later stage will need (price,
  platforms, maturity, support, proof), write an open question instead of a
  guess, and say why it matters.
- `sufficiency` says how far research can proceed on what is known:
  `none` when a blocking question stops all research, `quick` for a first
  pass, `standard` for full research, `deep` when nothing material is
  missing.

The creator's brief:

{{brief}}

The strategic configuration: the organization's defaults and this product's goals and constraints. Weigh every recommendation against it, and say where a finding conflicts with it:

{{strategy}}

The creator's answers to earlier questions:

{{answers}}

## Parameters

```json
{ "max_items_per_list": 25, "max_open_questions": 12 }
```

## Output schema

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["product_summary", "capabilities", "limitations", "platforms_deployment", "maturity", "operating_requirements", "pricing_constraints", "known_alternatives", "restrictions", "proof_available", "assumptions", "open_questions", "sufficiency"],
  "properties": {
    "product_summary": { "type": "string", "maxLength": 1200 },
    "capabilities": { "type": "array", "items": { "$ref": "#/$defs/statement" } },
    "limitations": { "type": "array", "items": { "$ref": "#/$defs/statement" } },
    "platforms_deployment": { "type": "array", "items": { "$ref": "#/$defs/statement" } },
    "maturity": { "$ref": "#/$defs/statement" },
    "operating_requirements": { "type": "array", "items": { "$ref": "#/$defs/statement" } },
    "pricing_constraints": { "type": "array", "items": { "$ref": "#/$defs/statement" } },
    "known_alternatives": {
      "type": "array",
      "items": {
        "type": "object", "additionalProperties": false,
        "required": ["key", "name", "relation", "statement", "based_on"],
        "properties": {
          "key": { "type": "string", "maxLength": 60 },
          "name": { "type": "string", "maxLength": 120 },
          "relation": { "type": "string", "enum": ["competitor", "inspiration", "substitute"] },
          "statement": { "type": "string", "maxLength": 400 },
          "based_on": { "type": "array", "items": { "type": "string" }, "minItems": 1 }
        }
      }
    },
    "restrictions": {
      "type": "array",
      "items": {
        "type": "object", "additionalProperties": false,
        "required": ["key", "domain", "statement", "kind", "based_on"],
        "properties": {
          "key": { "type": "string", "maxLength": 60 },
          "domain": { "type": "string", "enum": ["geographic", "regulatory", "technical"] },
          "statement": { "type": "string", "maxLength": 400 },
          "kind": { "type": "string", "enum": ["fact", "inference"] },
          "based_on": { "type": "array", "items": { "type": "string" }, "minItems": 1 }
        }
      }
    },
    "proof_available": {
      "type": "array",
      "items": {
        "type": "object", "additionalProperties": false,
        "required": ["key", "proof", "statement", "based_on"],
        "properties": {
          "key": { "type": "string", "maxLength": 60 },
          "proof": { "type": "string", "enum": ["screenshot", "benchmark", "document", "demo", "customer"] },
          "statement": { "type": "string", "maxLength": 400 },
          "based_on": { "type": "array", "items": { "type": "string" }, "minItems": 1 }
        }
      }
    },
    "assumptions": {
      "type": "array",
      "items": {
        "type": "object", "additionalProperties": false,
        "required": ["key", "statement", "confidence", "based_on"],
        "properties": {
          "key": { "type": "string", "maxLength": 60 },
          "statement": { "type": "string", "maxLength": 400 },
          "confidence": { "type": "number", "minimum": 0, "maximum": 1 },
          "based_on": { "type": "array", "items": { "type": "string" }, "minItems": 1 }
        }
      }
    },
    "open_questions": {
      "type": "array",
      "items": {
        "type": "object", "additionalProperties": false,
        "required": ["key", "question", "why_it_matters", "priority"],
        "properties": {
          "key": { "type": "string", "maxLength": 60 },
          "question": { "type": "string", "maxLength": 400 },
          "why_it_matters": { "type": "string", "maxLength": 400 },
          "priority": { "type": "string", "enum": ["blocking", "important", "minor"] }
        }
      }
    },
    "sufficiency": {
      "type": "object", "additionalProperties": false,
      "required": ["score", "ready_for", "blocking_question_keys"],
      "properties": {
        "score": { "type": "number", "minimum": 0, "maximum": 1 },
        "ready_for": { "type": "string", "enum": ["none", "quick", "standard", "deep"] },
        "blocking_question_keys": { "type": "array", "items": { "type": "string" } }
      }
    }
  },
  "$defs": {
    "statement": {
      "type": "object", "additionalProperties": false,
      "required": ["key", "statement", "kind", "confidence", "based_on"],
      "properties": {
        "key": { "type": "string", "maxLength": 60 },
        "statement": { "type": "string", "maxLength": 400 },
        "kind": { "type": "string", "enum": ["fact", "inference"] },
        "confidence": { "type": "number", "minimum": 0, "maximum": 1 },
        "based_on": { "type": "array", "items": { "type": "string" }, "minItems": 1 }
      }
    }
  }
}
```

## Evidence and citation standards

Evidence for this stage is the brief and the answers themselves. Each
finding's `based_on` names them; the system records one evidence row per
finding pointing at the product version (`mr://product_version/<id>`,
source type `creator`, tier 0). No external source is cited here.

## Validation rules

```json
[
  { "rule": "based_on_known", "message": "every based_on entry is 'brief' or 'answer:<n>' for an answer that exists" },
  { "rule": "keys_unique", "message": "keys are unique within each list" },
  { "rule": "blocking_implies_none", "message": "a blocking open question means sufficiency.ready_for is 'none' or 'quick'" }
]
```

## Stopping conditions

One answer. The stage ends when the JSON is produced; up to three turns let
the model correct an answer the schema refuses. It does not iterate with
the creator; the creator's answers arrive as a new product version.

## Prohibited behavior

- Inventing a capability, price, platform, customer or competitor the brief
  does not state.
- Labelling an inference as a fact.
- Searching the web or any external source.
- Softening a limitation or omitting one because it reads badly.

## Escalation conditions

`sufficiency.ready_for = "none"` marks the stage Blocked rather than Needs
Review; the open questions are then the creator's work before any research
runs.
