# Market Router

## Product and Technical Design

**Status:** Baseline; implemented per `docs/plan.md`, rulings in `docs/decisions.md`  
**Date:** December 3, 2026  
**Primary implementation language:** gBASIC  
**Initial use:** Internal market intelligence and route-to-market planning  
**Future access:** Selected partners through restricted workspaces, interfaces, and MCP operations

---

## 1. Executive Summary

Market Router is an AI-assisted market intelligence system that begins with a product and determines:

- who may receive meaningful value from it;
- who may buy, recommend, distribute, or influence its adoption;
- which product benefits are genuine selling points for each audience;
- what direct competitors, partial substitutes, and status-quo alternatives exist;
- how the product compares honestly with those alternatives;
- which conventional and unconventional routes can reach likely buyers;
- which deployment, packaging, pricing, licensing, and free-tier strategies are plausible;
- which concrete organizations, communities, events, marketplaces, or people represent actionable opportunities; and
- what actual market results imply for future campaigns and product development.

Market Router is not a CRM and is not the public product website. It is the market-research, reasoning, evidence, decision, and channel-intelligence authority within a larger application suite.

- **Market Router** determines what appears true, why it appears true, which opportunities deserve action, and how confident the system should be.
- **WorkSplicer** manages people, communications, assignments, meetings, follow-ups, agreements, and other ongoing relationship work.
- **gCorp** turns approved product and market information into public product pages, comparisons, white papers, support materials, and corrections.

WorkSplicer today is a task-centred work application and gCorp the commercial platform (licences, billing, hosting). The relationship-style handoff intake in WorkSplicer and the publication-package intake in gCorp are new scope for those applications; the MVP hands off to WorkSplicer as an exported asset/task package file (§12), with an MCP operation to follow.

Market Router retains structured, versioned state. Printable reports and PDFs are dated projections of that state, not the source of truth.

The system is designed around a guiding principle:

> Anything meaningful a human can do through the GUI should have an equivalent authorized MCP operation.

This supports AI agents, application integration, automation, accessibility, alternative interfaces, and future partner workflows without creating separate behavioral paths.

---

## 2. Product Goals

### 2.1 Primary goals

1. Help a product creator discover plausible markets even when the creator does not already know the correct audience.
2. Convert product capabilities into evidence-backed, audience-specific value propositions.
3. Discover routes to market broadly rather than limiting channels to conventional resellers or advertising.
4. Preserve sources, assumptions, uncertainty, contradictory evidence, decisions, and reasoning.
5. Allow a human to challenge, refine, approve, reject, postpone, or request more evidence for AI findings.
6. Prevent repeated suggestions of prospects or channels already evaluated, rejected, active, or present in WorkSplicer.
7. Respond intelligently when a product, competitor, market, or strategy changes.
8. Convert approved intelligence into actionable work for WorkSplicer and approved public content for gCorp.
9. Learn from experiments and actual channel performance.
10. Remain useful as an internal strategic capability even if it is never sold as a standalone product.

### 2.2 Non-goals

Market Router will not initially:

- act as a full CRM;
- own email, telephone, meeting, travel, or relationship histories;
- autonomously publish public claims;
- silently change approved strategy;
- automatically contact prospects without explicit authorization;
- treat AI output as fact without evidence and status labeling;
- guarantee that market predictions are correct;
- require that a product be B2B, consumer, government, or education focused in advance; or
- expose internal strategy, prompts, pricing analysis, prospects, or credentials to partners by default.

---

## 3. Core Concepts

### 3.1 The living market model

Each product has a persistent market model containing product facts, versions, assumptions, value hypotheses, audiences, alternatives, positioning, routes, opportunities, decisions, experiments, outcomes, and supporting evidence.

The living market model is authoritative. Conversations, agent runs, reports, and integrations interact with this model; they do not replace it.

### 3.2 The river and the wave

The accumulated market model is the river. A product revision, new competitor, changed price, expired source, channel result, or partner response creates a wave through that river.

The system identifies which conclusions depend on the changed information and marks only affected material stale. It then offers selective reevaluation rather than restarting the entire process.

Examples:

- A new ETL-conversion feature may create a new value proposition for migration consultancies.
- A competitor price change may affect packaging and positioning but not product capabilities.
- A rejected prospect may become relevant if the rejection reason was a missing feature that now exists.
- A channel performing worse than predicted may change route rankings and audience assumptions.

### 3.3 Fact, inference, prediction, and decision

Every material statement should be labeled as one of the following:

- **Fact:** Directly supported by a product owner or source.
- **Inference:** A reasoned interpretation of facts.
- **Prediction:** A claim about likely future behavior or results.
- **Decision:** A human-approved choice governing strategy or action.
- **Unknown:** A material question that remains unanswered.

Confidence scores supplement these labels but never replace them.

### 3.4 User, buyer, beneficiary, influencer, and channel

Market Router must not assume these roles are held by the same party.

- The **user** operates or directly experiences the product.
- The **buyer** authorizes or funds the purchase.
- The **beneficiary** receives the economic or operational outcome.
- The **influencer** shapes trust or selection.
- The **channel** provides a repeatable path to discovery, trust, acquisition, purchase, or adoption.

### 3.5 Broad definition of a channel

A channel is any repeatable route that places a product before a meaningful concentration of likely users or buyers. Channel classes may include:

- application stores and software repositories;
- marketplaces such as cloud, procurement, or retail marketplaces;
- package managers such as WinGet;
- resellers, distributors, consultants, MSPs, and systems integrators;
- associations, buying groups, conferences, and training organizations;
- creators, newsletters, publications, podcasts, and review sites;
- forums, communities, gaming communities, Discord servers, and user groups;
- search, documentation, tutorials, and useful free tools;
- embedded integrations, bundling, and OEM relationships; and
- direct product-led adoption by individual professionals.

Unconventional channels are encouraged, but every recommendation must explain the causal route from audience presence to a plausible action and business outcome.

---

## 4. Workflow Stages

Market Router implements twelve stages. The stages provide orientation and governance; they are not a rigid waterfall. Stages 2 through 6 form an iterative analysis loop, and later results may send a wave back through earlier stages.

| No. | Stage | Purpose | Primary outputs |
|---:|---|---|---|
| 1 | Product Understanding | Establish a sufficiently complete, versioned description of the product and its constraints. | Product profile, capability map, limitations, open questions, confirmed facts, assumptions |
| 2 | Value Mapping | Translate features into possible outcomes, use cases, pain relief, and urgency triggers. | Value hypotheses, jobs-to-be-done, trigger events, benefit chains |
| 3 | Audience Discovery | Discover plausible users, buyers, beneficiaries, and influencers without assuming the creator already knows them. | Candidate audiences, roles, market types, buying contexts |
| 4 | Market Validation | Seek evidence that proposed audiences experience the problem and may act or pay. | Evidence-backed demand signals, contradictions, confidence, market ranking |
| 5 | Alternatives and Competition | Examine direct competitors, partial substitutes, and the status quo. | Alternative catalog, feature and job comparison, pricing evidence, complaints, gaps |
| 6 | Positioning and Segment Selection | Refine genuine differentiators and select priority segments. | Approved positioning, segment priorities, rejected segments, unresolved risks |
| 7 | Channel and Route Discovery | Find conventional and unconventional paths to selected audiences. | Channel hypotheses, causal explanations, reach estimates, fit and friction scores |
| 8 | Commercialization Plan | Compare deployment, packaging, licensing, pricing, free-tier, trial, and sales motions. | Alternative market plans, unit-economics assumptions, recommended plan, risks |
| 9 | Opportunity Discovery | Find concrete organizations, people, communities, events, stores, or programs. | Evidence-backed opportunity dossiers, identity resolution, deduplication, scores |
| 10 | Human Review and Handoff | Approve, reject, postpone, or deepen research; transfer approved opportunities. | Decisions, reasons, WorkSplicer action packages, publication eligibility |
| 11 | Experiments and Activation | Test uncertain assumptions before committing substantial resources. | Hypotheses, test plans, cost ceilings, success measures, outcomes |
| 12 | Monitoring and Learning | Track freshness, channel performance, outcomes, and changes. | Stale-state events, channel metrics, changed assumptions, recommended next actions |

### 4.1 Stage 1: Product Understanding

The product creator supplies a rough description. The agent asks focused questions until the product is sufficiently understood for the intended research depth.

The stage captures:

- capabilities and limitations;
- supported platforms and deployment options;
- product maturity and readiness;
- expected operating and support requirements;
- known pricing or pricing constraints;
- known competitors or inspirations;
- geographic, regulatory, or technical restrictions;
- available proof, screenshots, benchmarks, documents, or demonstrations; and
- unresolved questions.

The creator is responsible for product truth. The agent is responsible for detecting ambiguity and organizing that truth.

### 4.2 Stage 2: Value Mapping

This stage separates features from benefits and audience-specific selling points.

Example:

- Feature: supports several database systems.
- Benefit: reduces switching among separate database tools.
- Segment-specific value: lets a consultant understand an unfamiliar client estate faster.

Values remain hypotheses until supported by evidence.

### 4.3 Stage 3: Audience Discovery

The agent actively discovers audiences across:

- businesses;
- individual professionals and consumers;
- government;
- education;
- nonprofit organizations; and
- hybrid or product-led routes.

For each audience, the system identifies the user, buyer, beneficiary, influencer, urgency trigger, likely objection, and plausible willingness to act.

### 4.4 Stage 4: Market Validation

Validation searches for real-world evidence, including:

- job postings;
- public project descriptions;
- service offerings;
- product reviews and complaints;
- community discussions;
- purchasing or procurement behavior;
- migration and compliance activity;
- search and content activity where accessible and lawful; and
- partner or customer feedback.

Contradictory and negative evidence must be preserved. The agent must not collapse disagreement into unjustified certainty.

### 4.5 Stage 5: Alternatives and Competition

Alternatives include:

1. direct competitors;
2. partial products that solve one portion of the job; and
3. the status quo, including scripts, spreadsheets, manual processes, or disconnected tools.

Comparison focuses on customer jobs and outcomes rather than feature count alone. Public claims retain source, retrieval date, product version where known, qualifications, and approval status.

### 4.6 Stage 6: Positioning and Segment Selection

The system revises earlier hypotheses using validated evidence. It may conclude that a presumed advantage is commonplace or that a secondary capability is the true differentiator.

Outputs include:

- priority markets;
- approved and provisional selling points;
- honest limitations;
- excluded segments and reasons;
- recommended product positioning; and
- product changes that may unlock a stronger market.

“Do nothing,” “delay launch,” and “change the product” are valid recommendations.

### 4.7 Stage 7: Channel and Route Discovery

Each route is evaluated for:

- target-audience concentration;
- reach;
- credibility and trust;
- product compatibility;
- economics and incentive;
- support burden;
- access difficulty;
- competitive conflict;
- time to first evidence; and
- ability to scale.

An unusual channel is not rejected because it is unusual. It is rejected when its causal path is weak, unsupported, uneconomic, or impractical.

### 4.8 Stage 8: Commercialization Plan

The system compares viable combinations of:

- desktop, on-premises, cloud, and hybrid deployment;
- perpetual, subscription, usage, team, enterprise, or partner licensing;
- paid-only, time-limited trial, freemium, community edition, student edition, or free viewer;
- direct, product-led, partner-led, and hybrid acquisition; and
- support, onboarding, and upgrade mechanisms.

Competitor behavior is evidence, not a command. A free tier is evaluated according to discoverability, referral potential, upgrade triggers, support cost, infrastructure cost, and the danger that the free edition satisfies the entire need.

The stage should normally produce several viable plans and compare their assumptions, risks, cost, adoption friction, and revenue potential.

### 4.9 Stage 9: Opportunity Discovery

Opportunities may include:

- a direct buyer;
- reseller or referral partner;
- MSP or integrator;
- association or buying group;
- marketplace or partner program;
- creator or publication;
- community or forum;
- conference, sponsorship, or speaking opportunity; or
- a proposed experiment.

Each dossier contains the fit rationale, supporting evidence, confidence, likely action, timing, estimated effort, estimated cost, and relevant contacts or roles when lawfully available.

Identity resolution prevents duplicate organizations and recognizes aliases, subsidiaries, domains, and existing WorkSplicer relationships.

### 4.10 Stage 10: Human Review and Handoff

A human may:

- approve;
- approve for public use;
- reject with a reason;
- postpone;
- request deeper research;
- mark uncertain;
- merge duplicates; or
- return the item to an earlier stage.

Approved opportunities can be emitted to WorkSplicer. Approved public claims become eligible for gCorp retrieval.

### 4.11 Stage 11: Experiments and Activation

Each material uncertainty can become a small, bounded experiment containing:

- hypothesis;
- target audience or channel;
- proposed intervention;
- success and failure measures;
- duration;
- cost ceiling;
- minimum sample or observation target;
- stopping conditions;
- responsible party; and
- expected downstream decisions.

The experiment stage turns research hypotheses into evidence before large commitments are made.

### 4.12 Stage 12: Monitoring and Learning

Monitoring covers:

- source freshness;
- product and competitor changes;
- channel lifecycle and performance;
- opportunity outcomes from WorkSplicer;
- experiment results;
- pricing and packaging changes; and
- assumptions invalidated by new evidence.

The system compares predicted and actual outcomes and proposes changes for human approval.

---

## 5. Stage Status and Decision State

### 5.1 Stage status

Each stage uses a concise status vocabulary:

- Not Started
- In Progress
- Needs Review
- Approved
- Stale
- Blocked
- Failed

A stale stage must show why it is stale, which upstream change caused it, and which findings may be affected.

### 5.2 Finding status

Findings may be:

- Proposed
- Evidence Collected
- Needs Review
- Approved Internally
- Approved for Public Use
- Rejected
- Postponed
- Stale
- Withdrawn

Rejections retain a reason. A rejected item may return only when changed facts invalidate the original rejection reason, and the system must explain why it is resurfacing the item.

### 5.3 Channel lifecycle

Channels may be:

- Discovered
- Researching
- Approved
- Pursuing
- Onboarding
- Active
- Paused
- Rejected
- Retired

### 5.4 Opportunity lifecycle

Market Router tracks intelligence states; WorkSplicer tracks relationship execution. Market Router may mirror high-level outcome states received from WorkSplicer but does not reproduce its communication history.

---

## 6. Agent Architecture

### 6.1 Provider-neutral cloud agents

Market Router calls model providers behind one internal interface: `claude-code` (a headless Claude Code subprocess under the operator's subscription, which also supplies web research tools), `ollama` (local models), and `mock` (recorded answers for tests). Anthropic and OpenAI API adapters exist in gBASIC's `llm` library and are configured behind the same interface; they run live once funded.

Configuration includes:

- provider and model per task class;
- maximum cost per run;
- token, time, and source limits;
- research depth;
- geographic and language boundaries;
- evidence threshold;
- model fallback policy; and
- whether a run may continue unattended.

### 6.2 Model ladder

The strongest model need not process every page. A model ladder should support:

- lower-cost models for bulk collection, extraction, classification, and deduplication;
- stronger models for ambiguous judgment, comparison, contradiction analysis, and synthesis; and
- optional independent review by a second model for high-impact findings.

Every run records provider, model, contract version, parameters, token usage, cost, start and completion time, and result status.

### 6.3 Stage contracts

Each stage is governed by a versioned agent contract containing:

1. purpose;
2. required inputs;
3. allowed tools and sources;
4. questions the agent may ask;
5. instruction template;
6. configurable parameters;
7. required output schema;
8. evidence and citation standards;
9. validation rules;
10. stopping conditions;
11. prohibited behavior; and
12. escalation conditions.

The active contract is never edited in place. Editing clones it into a draft. A draft may be tested against the active version and promoted deliberately. Historical outputs retain the exact contract version that produced them.

### 6.4 Contract workbench

The contract editor includes:

- overview;
- instruction template;
- input and output schemas;
- parameters and defaults;
- tools and sources;
- validation and evidence rules;
- side-by-side test execution;
- diff and regression results; and
- version history with active, draft, archived, and rolled-back versions.

### 6.5 Deterministic orchestration

gBASIC code controls:

- workflow state;
- dependencies;
- stale propagation;
- retries and idempotency;
- concurrency and budgets;
- persistence;
- permissions;
- audit logs;
- MCP calls; and
- validation.

AI handles interpretation, hypothesis generation, research judgment, comparison, and explanation inside those boundaries.

### 6.6 Agent quality evaluation

Maintain benchmark products and expected findings to test:

- audience recall and relevance;
- evidence quality;
- unsupported-claim rate;
- duplicate rate;
- source freshness;
- schema compliance;
- cost and runtime; and
- regression between contract versions.

---

## 7. Human Interaction and GUI

### 7.1 Navigation

The desktop GUI shows one stage at a time.

- A top-level **Stages** menu lists all numbered stages with status indicators.
- The stage header shows “Step X of 12 — Stage Name.”
- Left and right arrows navigate to the previous and next stages.
- Optional keyboard shortcuts provide equivalent navigation.
- A compact progress strip may show twelve numbered markers without consuming tab-width space.
- Navigation remains available even when dependencies are incomplete; affected stages show warnings or stale status rather than becoming inaccessible.

Configuration, product selection, contract management, integrations, report generation, and administrative functions reside in top menus rather than workflow tabs.

### 7.2 Stage workspace

Each stage uses a consistent layout:

- **Header:** product, product version, stage number, status, last run, contract version, freshness.
- **Main area:** living structured document, findings, tables, comparisons, evidence, and decisions.
- **Agent panel:** contextual conversation about the selected stage or finding.
- **Actions:** run, rerun, approve, reject, postpone, request evidence, compare versions, export, and inspect contract.

### 7.3 Conversation and authoritative state

Chat is a means to interrogate and refine the work. It is not the authoritative record.

An agent may propose a change after discussion, but approved material is not silently altered. Proposed changes are shown as a change set for acceptance or rejection.

### 7.4 Accessibility

The GUI must independently support:

- full keyboard operation;
- meaningful focus order;
- screen-reader labels and state announcements;
- non-color status indicators;
- scalable text and layouts; and
- accessible tables, dialogs, and validation errors.

MCP expands access through voice, automation, and alternative clients but does not substitute for an accessible primary GUI.

The gBASIC `ui` module exposes no accessible names, roles or announcements today (`docs/findings.md`). Keyboard operation and non-colour status indicators are implemented; screen-reader support is a platform request to gBASIC.

---

## 8. Persistent State and Reports

### 8.1 Structured state

The system stores structured entities rather than only prose documents. Core entities include:

- Organization / Workspace
- User and Role
- Partner Workspace
- Product
- Product Version
- Strategic Configuration Version
- Stage Definition
- Stage Run
- Agent Contract and Contract Version
- Finding
- Claim
- Evidence Source
- Audience
- Alternative / Competitor
- Positioning Statement
- Channel
- Opportunity
- Organization and Contact Reference
- Decision
- Discussion Thread
- Proposed Change Set
- Experiment
- Metric and Observation
- Report Snapshot
- Integration Handoff
- Audit Event

### 8.2 Evidence provenance

Evidence retains:

- source URL or internal reference;
- title and publisher;
- retrieval date;
- quoted or extracted support within permitted limits;
- the claim it supports or contradicts;
- source type and credibility assessment;
- product or competitor version where known;
- freshness policy; and
- access or public-use restrictions.

### 8.3 Reports

Reports are generated from a dated snapshot of structured state. Report types may include:

- full market strategy;
- executive summary;
- audience and validation analysis;
- competitive analysis;
- channel portfolio;
- commercialization plan comparison;
- approved opportunity package;
- experiment report; and
- change report between product or strategy versions.

Each report identifies:

- “as of” date;
- product and product version;
- strategic configuration version;
- contract versions used;
- research freshness;
- approved, provisional, rejected, and unresolved conclusions; and
- sources and appendices.

PDFs remain historical snapshots. Updating the live state does not rewrite an older report.

---

## 9. Strategic Configuration

Strategic constraints are visible inputs, not hidden technical settings.

### 9.1 Organization defaults

- budget range;
- team and support capacity;
- preferred markets and geographies;
- legal, privacy, ethical, and brand constraints;
- acceptable sales cycles;
- preferred revenue characteristics; and
- default model and research budgets.

### 9.2 Product goals and constraints

- desired outcome: revenue, adoption, feedback, partnerships, or market share;
- product readiness;
- target timing;
- support tolerance;
- deployment constraints;
- pricing constraints; and
- excluded markets or channels.

### 9.3 Campaign and experiment settings

- audience;
- duration;
- cost ceiling;
- success threshold;
- responsible party; and
- approved communications or actions.

Lower-level configuration may override higher-level defaults, with differences displayed clearly. Every run records the configuration version used.

---

## 10. MCP-First Application Architecture

### 10.1 Unified service layer

The GUI and MCP server call the same application service. Business rules, permissions, validation, and audit behavior must not be duplicated in the interface layer.

### 10.2 MCP capability classes

The MCP surface includes:

**Read operations**

- list products and versions;
- retrieve stage and stale status;
- retrieve findings, evidence, claims, channels, opportunities, experiments, and metrics;
- retrieve report snapshots and approved publication packages.

**Command operations**

- create or revise a product;
- run or rerun a stage;
- propose a change;
- approve, reject, postpone, or withdraw a finding;
- activate a contract version;
- create or conclude an experiment;
- create a report; and
- create an integration handoff.

**Integration operations**

- expose approved public product packages to gCorp;
- emit approved opportunity packages to WorkSplicer;
- accept outcome summaries from WorkSplicer; and
- accept authorized product or factual updates from other suite applications.

**Event operations** (rows a client reads with `event.recent(since_id)`; there is no server push)

- product version approved;
- stage needs review;
- stage became stale;
- public claim became stale or withdrawn;
- opportunity approved;
- experiment completed; and
- new approved publication package available.

### 10.3 Reliability requirements

Commands should:

- return stable identifiers;
- use idempotency keys where repetition could duplicate work;
- support bounded retries;
- provide structured errors;
- record the actor and originating application;
- enforce authorization identically across GUI and MCP; and
- create audit records.

Method names, inputs and permissions are generated from the operations catalog into `docs/ops.md`; MCP publishes each name with `.` spelled `_`.

---

## 11. gCorp Integration

### 11.1 Responsibility boundary

Market Router is the research and approved-claim authority. gCorp is the public publishing, product presence, white-paper, comparison, support-content, and errata authority.

gCorp does not participate in Market Router’s research stages. When authorized for a new or revised product, it requests an approved publication package through MCP. That intake is new scope for gCorp and follows the MVP.

### 11.2 Approved publication package

The package may contain:

- approved product description and capabilities;
- target audiences and use cases;
- approved selling points and positioning;
- verified comparisons;
- known limitations and qualifications;
- selected pricing, packaging, and deployment plan;
- approved diagrams, evidence, and citations;
- white-paper material;
- support information;
- public-use restrictions; and
- freshness and review dates.

### 11.3 Structured public claims

Each public comparison claim includes:

- subject product and version;
- competitor or alternative and version where known;
- comparison dimension;
- our capability;
- alternative capability;
- better, equivalent, worse, mixed, or uncertain assessment;
- supporting sources;
- qualifications;
- approval status;
- approval and expiration dates; and
- stable claim identifier.

Honest weaknesses are retained. Credibility is more valuable than claiming superiority in every category.

### 11.4 Pull plus events

gCorp pulls approved packages. Market Router does not directly rewrite public pages. Events inform gCorp when a new package exists or a published claim becomes stale, corrected, or withdrawn.

gCorp owns public artifact versions and errata. Market Router corrects the underlying knowledge so the error does not recur.

---

## 12. WorkSplicer Integration

### 12.1 Responsibility boundary

Market Router identifies and qualifies opportunities. WorkSplicer coordinates human action and preserves relationship history. WorkSplicer accepts no machine-facing API apart from its asset contract, so the handoff arrives as an asset/task package: a file export in the MVP, an MCP operation once WorkSplicer publishes one.

### 12.2 Opportunity action package

An approved handoff may request:

- contact an organization or decision-maker;
- apply to a partner or marketplace program;
- attend, sponsor, or present at a conference;
- approach a creator, association, or publication;
- participate in a community; or
- run a bounded market experiment.

The package contains:

- opportunity identifier;
- type;
- target organization, person, event, community, or program;
- rationale and evidence;
- recommended action;
- suggested communication or preparation;
- priority;
- timing window;
- estimated effort and cost;
- product and strategy versions; and
- restrictions or approvals.

### 12.3 Outcome feedback

WorkSplicer may report:

- assigned;
- contacted;
- meeting scheduled;
- no response;
- declined;
- accepted;
- partnership formed;
- event attended;
- experiment completed;
- sale or referral produced; and
- qualitative feedback or objection.

Market Router consumes summarized outcomes as market evidence while WorkSplicer remains authoritative for communications and relationships.

---

## 13. Deployment Model

### 13.1 Recommended architecture

Market Router should begin as a centrally hosted service with the gBASIC GUI acting as a client.

The service owns:

- structured state;
- cloud API credentials;
- long-running and scheduled agent jobs;
- source evidence;
- reports;
- MCP services and events;
- permissions; and
- audit records.

This allows agents to continue when a desktop is closed and gives gCorp and WorkSplicer a stable endpoint.

### 13.2 Initial deployment

- one controlled server;
- one active internal organization;
- internal users and roles;
- server-side API keys;
- backup and recovery;
- secure MCP access; and
- partner-ready identifiers and permission boundaries, without enabling a full partner portal.

### 13.3 Future partner access

Partner workspaces may permit partners to:

- view explicitly shared products and materials;
- see assigned opportunities or territories;
- comment or supply market information;
- accept or decline assigned actions; and
- report outcomes.

Partners must not see unrelated prospects, other partners, internal prompts, private strategy, credentials, or confidential product plans.

Initial partner access may be delivered through a restricted browser interface or scoped MCP integration rather than the full internal gBASIC workbench.

### 13.4 Roles

Initial role concepts:

- System Administrator
- Internal Analyst
- Internal Reviewer / Approver
- Product Owner
- Partner Manager
- Partner Participant
- Read-Only Auditor

Permissions apply at organization, product, stage, finding, opportunity, and integration level where appropriate.

---

## 14. Security, Privacy, and Governance

Market Router may collect commercially sensitive research and personal business-contact information. It therefore requires:

- encryption in transit and at rest;
- server-side secret storage;
- role-based authorization;
- organization and partner isolation;
- detailed audit logs;
- backup and recovery procedures;
- data-retention controls;
- source and website terms awareness;
- lawful handling of contact information;
- suppression and do-not-contact lists;
- human approval before external communication or publication; and
- configurable restrictions on sources and jurisdictions.

Agent contracts must define permitted research behavior. The system must not evade access controls or treat unavailable private information as permission to acquire it indirectly.

---

## 15. Channel Performance and Attribution

Active channels may track:

- audience reached;
- visits or views;
- downloads or trials;
- leads;
- qualified opportunities;
- purchases and revenue;
- partner-originated revenue;
- acquisition cost;
- time and labor;
- support burden;
- conversion rate;
- retention and renewal; and
- attribution confidence.

Market Router should support first-touch, last-touch, and assisted attribution. It should not pretend one channel caused an outcome when several contributed.

Predicted and actual performance are compared. Recommendations may include increasing investment, changing an offer, testing another message, pausing a channel, or finding similar audiences. Humans approve strategy changes.

---

## 16. MVP Boundary

### 16.1 MVP objective

The MVP should prove the complete path:

> Product brief → evidence-backed market understanding → approved channels and opportunities → WorkSplicer-ready handoff.

It should be tested with a real internal product, preferably Transward, rather than only a fictional demonstration.

### 16.2 Included in MVP

1. Product creation and versioned product understanding.
2. Visible organization and product goals and constraints.
3. Stage framework, status, dependencies, and stale indicators.
4. Versioned agent contracts with one active contract per implemented stage.
5. A provider abstraction with claude-code and Ollama working and the Anthropic and OpenAI API adapters configured but unfunded.
6. Audience, value, validation, alternatives, positioning, and channel research sufficient to identify promising routes.
7. Opportunity dossiers with evidence, scoring, identity resolution, and manual decisions.
8. Living structured state with sources, assumptions, findings, discussions, and approvals.
9. Basic PDF or printable report generation.
10. MCP read and command coverage for every included GUI action.
11. A basic WorkSplicer handoff package, even if the first implementation is an export or a narrow MCP operation.
12. Audit records, cost tracking, and secure API-key storage.

The MVP may present the full twelve-stage navigation while marking unimplemented later stages as planned, or it may expose only implemented stages until the workflow is extended. The underlying stage model must support the full design.

### 16.3 Deferred beyond MVP

- scheduled continuous monitoring;
- automated source-refresh policies;
- advanced experiments and statistical evaluation;
- full channel-performance dashboards;
- multi-touch attribution;
- automated WorkSplicer outcome synchronization;
- full gCorp publication-package workflow;
- partner portal and partner workspaces;
- multi-organization production tenancy;
- sophisticated contract regression suite;
- autonomous communications;
- advanced model routing and independent multi-model review; and
- product-portfolio cross-selling analysis.

### 16.4 MVP success criteria

The MVP succeeds if it can:

- accept a real product and clarify it effectively;
- discover at least several non-obvious, plausible audiences or routes;
- support material claims with retrievable evidence;
- distinguish facts, inferences, predictions, and decisions;
- avoid resurfacing rejected or known opportunities without cause;
- preserve a human-reviewed market model across runs;
- mark downstream results stale after a relevant product change;
- produce an understandable report; and
- hand an approved action to WorkSplicer without re-entering the research manually.

---

## 17. Recommended Implementation Sequence

Build milestones are M0–M12 in `docs/plan.md`; they are not the product's stages.

1. Define core entities, versioning, decisions, evidence, and audit schema.
2. Implement the central service and shared authorization layer.
3. Implement provider-neutral model calls, budgets, and run logging.
4. Implement Stage 1 and its contract workbench as the reference stage.
5. Implement the shared stage workspace and navigation.
6. Implement the analysis loop through Channel and Route Discovery.
7. Add opportunity dossiers, decisions, and deduplication.
8. Expose equivalent MCP reads and commands as GUI capabilities are added.
9. Add basic reports.
10. Add the first WorkSplicer handoff.
11. Run the complete workflow on Transward and revise contracts and schemas.
12. Plan the next increment: commercialization, experiments, gCorp handoff, or monitoring based on what the real use reveals.

---

## 18. Decisions

Each of these is resolved as follows; `docs/decisions.md` carries the detail.

1. **Database:** G-SQL. Versions are rows (`*_version` tables); near-duplicate detection uses a `vector` column with an HNSW index; there is no full-text search.
2. **Client protocol:** the desktop GUI is an MCP client of the service over Streamable HTTP, so every GUI action is an MCP operation by construction.
3. **Long-running jobs:** rows advanced by the service's event loop; cancellation is a flag the pump honours; progress is polled, not streamed.
4. **Research tools:** Claude Code's web tools behind a `research` interface, with a tiered source policy applied to every cited URL; a search API or self-hosted engine can replace it.
5. **Provider abstraction:** one request builder and one answer reader per provider, with no I/O of their own.
6. **Model policy:** a task class (judgment, bulk, research) maps to a provider and model in settings; default budgets per class; no independent reviewer model in the MVP.
7. **Report engine:** gBASIC's `gpdf` plus Markdown, from a dated snapshot.
8. **Identity resolution:** normalised domain and name keys, optional embeddings for near matches, and a merge decision by a person.
9. **MCP schemas:** generated from the catalog into `docs/ops.md`.
10. **WorkSplicer integration:** a file export whose schema is `docs/handoff.md`.
11. **gCorp integration:** deferred past the MVP.
12. **Partner model:** deferred; every row carries `organization_id` so partner scoping is a filter.
13. **Multi-user collaboration:** one analyst in the MVP; writes compare `updated_at`.
14. **Source retention:** URL, title, retrieval date, a bounded excerpt and a content hash; no page snapshots.
15. **Product portfolio intelligence:** deferred.

---

## 19. Example: DBman

DBman is a hypothetical multi-database engineering environment that connects to several database platforms, parses large files, helps build complex queries and data flows, inspects ETL, and visualizes data movement.

Market Router would not ask the creator to name the correct customers. It would generate and validate hypotheses such as:

- data consultancies inheriting unfamiliar client systems;
- companies migrating or consolidating databases after acquisitions;
- regulated organizations with complex feeds and weak lineage documentation;
- mixed-platform data teams;
- ETL modernization projects; and
- software vendors supporting customer data across several database engines.

It would then compare direct IDE competitors, partial tools such as lineage or ETL products, and the status quo of scripts and disconnected applications. The research might reveal that DBman’s strongest position is not “another SQL editor,” but “the environment for understanding complex and inherited data systems.”

Possible routes might include individual professional adoption, database training organizations, migration consultancies, package managers, software stores, technical creators, conferences, or partner bundling. Commercialization could compare professional desktop licensing, team subscriptions, enterprise deployment, free viewers, student editions, or product-led adoption.

This example demonstrates why audience, value, alternatives, and positioning must form an iterative loop rather than a fixed questionnaire.

---

## 20. Architectural Principles

1. Structured state is authoritative; prose and PDFs are projections.
2. AI proposes and explains; humans approve consequential changes.
3. Evidence accompanies material claims.
4. Uncertainty and contradiction remain visible.
5. The system remembers decisions and their reasons.
6. Product and market changes propagate selectively through dependencies.
7. Public content requires a separate public-use approval state.
8. Market Router does intelligence; WorkSplicer does relationships; gCorp does publication.
9. GUI and MCP share one service and one authorization model.
10. Accessibility is native, not delegated to automation.
11. The best model is used where judgment warrants its cost; routine work may use cheaper models.
12. Small experiments are preferred to large commitments based only on analysis.
13. “Do nothing,” “delay,” and “change the product” are legitimate conclusions.
14. Partner access is scoped explicitly and never inferred.
15. The initial internal system should preserve a path to partner collaboration without prematurely becoming a public SaaS product.

---

## 21. Conclusion

Market Router is a stateful market-intelligence workbench, not merely a prompt-driven prospect finder. Its value comes from combining agentic research with durable evidence, explicit human decisions, versioned product understanding, broad route discovery, and feedback from real market activity.

The proposed architecture supports immediate internal use while preserving future collaboration with partners. A focused MVP can deliver practical value for Transward without building the entire twelve-stage vision. The full design then grows through observed needs rather than speculation, while the stable stage, contract, state, and MCP foundations prevent that growth from requiring a rewrite.
