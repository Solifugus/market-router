---
stage: 9
key: opportunity-discovery
version: 2
task_class: research
tools: [WebSearch, WebFetch]
sources: web
max_cost_usd: 1.50
max_turns: 30
---
## Purpose

Find concrete organizations, communities, events, marketplaces, partner programs, creators and publications that are actionable opportunities on the selected channels, each as an evidence-backed dossier: fit rationale, likely action, timing, estimated effort and cost, and the roles to approach (design §4.9). Identity resolution keeps one opportunity per organization and keeps rejected ones from returning without cause.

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
  settled: do not propose them again, under any name; find new ones.
- `today`: the date of the run.

## Allowed tools and sources

`WebSearch` and `WebFetch`, inside Claude Code. Every cited URL passes the
source policy (docs/source_policy.md) before it is stored: tier 4 refusals
(LinkedIn, Facebook, people-search, paywall bypass) and anything that is not
a public http(s) page are refused, and the refusal is recorded.

## Questions the agent may ask

Questions go into `open_questions`, each with why it matters and a priority. The agent does not ask them in conversation.

## Instruction template

You are the Opportunity Discovery stage of Market Router. For the channels (category `channel`) and priority segments in the findings, find concrete, named opportunities: an organization, community, event, marketplace, program, creator or publication. Give each its own website domain where it has one (not a platform it is listed or hosted on, such as Sessionize, Eventbrite, Meetup or GitHub), so the system can tell it from others; name roles to approach, never private individuals. A channel's or audience's finding is written `finding:<id>`; `channel` is the one this opportunity is reached through, or empty.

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
- This is a research stage: work from the web, not from the inputs alone.
  First run WebSearch for each item in scope and WebFetch the most relevant
  results; then write each item from what a fetched page says. The inputs
  say what to look for; `based_on` names the input finding an item is about
  (an audience, a value, a segment), and the page that supports it goes in
  `evidence`. An answer that cites no fetched page is refused.
- Research with WebSearch and WebFetch. Every `fact` cites at least one
  source in `evidence`: its URL exactly as fetched, its title, the publisher
  where known, and an excerpt of no more than two sentences quoted from the
  page. Use `contradicts` for a source that cuts against the statement, and
  keep contradicting evidence: do not collapse disagreement into certainty.
- Do not use LinkedIn, Facebook, Instagram, X, Glassdoor, people-search
  sites, or any page behind a login, paywall or CAPTCHA, and do not use
  archive or paywall-bypass services. A citation to any of these is refused
  and the statement loses its support.
- Prefer primary sources: the vendor's own pages, official records, the
  practitioners' own words in public forums, job postings and service
  listings. Record the evidence you found, not the evidence you hoped for.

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
    "opportunities",
    "open_questions"
  ],
  "properties": {
    "opportunities": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": [
          "name",
          "opp_type",
          "organization",
          "domain",
          "channel",
          "audiences",
          "fit_rationale",
          "likely_action",
          "timing",
          "effort",
          "cost_estimate",
          "contact_roles",
          "key",
          "statement",
          "kind",
          "confidence",
          "based_on",
          "evidence"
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
          "name": {
            "type": "string",
            "maxLength": 160
          },
          "opp_type": {
            "type": "string",
            "enum": [
              "direct_buyer",
              "reseller",
              "referral_partner",
              "msp",
              "integrator",
              "association",
              "buying_group",
              "marketplace",
              "partner_program",
              "creator",
              "publication",
              "community",
              "conference",
              "sponsorship",
              "speaking",
              "experiment"
            ]
          },
          "organization": {
            "type": "string",
            "maxLength": 160
          },
          "domain": {
            "type": "string",
            "maxLength": 120
          },
          "channel": {
            "type": "string",
            "maxLength": 30
          },
          "audiences": {
            "type": "array",
            "items": {
              "type": "string"
            },
            "minItems": 1
          },
          "fit_rationale": {
            "type": "string",
            "maxLength": 500
          },
          "likely_action": {
            "type": "string",
            "maxLength": 300
          },
          "timing": {
            "type": "string",
            "maxLength": 200
          },
          "effort": {
            "type": "string",
            "enum": [
              "low",
              "medium",
              "high"
            ]
          },
          "cost_estimate": {
            "type": "string",
            "maxLength": 120
          },
          "contact_roles": {
            "type": "string",
            "maxLength": 200
          },
          "evidence": {
            "type": "array",
            "items": {
              "type": "object",
              "additionalProperties": false,
              "required": [
                "url",
                "title",
                "excerpt",
                "relation"
              ],
              "properties": {
                "url": {
                  "type": "string",
                  "maxLength": 600
                },
                "title": {
                  "type": "string",
                  "maxLength": 200
                },
                "publisher": {
                  "type": "string",
                  "maxLength": 120
                },
                "excerpt": {
                  "type": "string",
                  "maxLength": 600
                },
                "relation": {
                  "type": "string",
                  "enum": [
                    "supports",
                    "contradicts"
                  ]
                }
              }
            },
            "maxItems": 6
          }
        }
      },
      "maxItems": 25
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

Every `fact` cites at least one source. Each citation keeps its URL, title,
publisher, a quoted excerpt of at most two sentences (stored to 500
characters) and whether it supports or contradicts the statement; the system
adds the retrieval date and the source tier. Citations are internal evidence:
none is approved for public use until a person says so (design §8.2, §20.7).
A citation the source policy refuses is dropped and recorded in
`citation_refused`; a fact left with no citation fails validation and the
run is retried once with the reason.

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
  },
  {
    "rule": "evidence_required",
    "message": "every item labelled fact cites at least one source in evidence"
  },
  {
    "rule": "research_cites",
    "message": "a research stage cites at least one fetched page somewhere in its answer"
  }
]
```

## Stopping conditions

The research ends when every audience or item in scope has at least one
supporting or contradicting signal, or when the turn or budget limit is
reached; an item that could not be researched becomes an open question.

## Prohibited behavior

- Inventing a capability, price, customer, competitor or statistic.
- Labelling an inference or a prediction as a fact.
- Citing a finding id that was not given.
- Resurfacing a rejected finding without saying what changed.
- Citing a page not actually fetched, or an excerpt not on the page.
- Using a refused source, a login, a paywall or a bypass service.
- Collecting personal data about individuals.
- Naming a private individual, or a personal email or phone number; contacts are roles.
- Proposing an opportunity a person rejected, unless what it rests on has changed.

## Escalation conditions

An opportunity that matches one already known (same domain, or same name once legal forms are set aside) is resolved by the system: folded into the run's own proposal, linked as a duplicate of a decided one for a person to merge, or held back if it was rejected and nothing it rests on has changed.
