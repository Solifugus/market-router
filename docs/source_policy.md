# Market Router — Source Policy

Which sources a research stage may cite, and on what terms (design §14:
"source and website terms awareness", "configurable restrictions on sources",
"the system must not evade access controls"). `src/sources.bas` enforces it:
every URL a model cites passes `sources.classify` before it is stored as
evidence, and a refused citation is recorded in `citation_refused` with the
reason. A rule that lives only in this page is not a control.

The tiers are gProperties' (its `docs/gproperties_source_policy.md`), whose
reasoning about computer-access law, terms of use, copyright and personal
data carries over unchanged. What differs is the default for the open web:
gProperties looks up a closed list of prospect sources, so it refuses any
host it has not named; market research cites vendor pages, documentation,
forums, reviews and job postings across the whole web, so naming every host
in advance is impossible. Here the open web is tier 3, permitted by default
under conditions, with the named refusals checked first.

**This is an engineering policy, not legal advice.** The contested questions
are flagged for someone qualified rather than settled here.

## The tiers

### Tier 1 — public records and official statistics. Use freely.

Government and intergovernmental sources, matched by suffix on a dot
boundary: `.gov`, `.mil`, `gov.uk`, `europa.eu`, `gc.ca`, `gov.au`,
`oecd.org`, `worldbank.org`. No terms to breach, no copyright in the facts,
and the best provenance there is.

### Tier 2 — documented sources, used within their terms.

Named sources whose terms allow reading and short quotation; the note beside
each in `sources.tier2()` is the permission relied on: GitHub (public
repositories and issues), Stack Overflow and Wikipedia (CC BY-SA, attribute),
npm and PyPI (public package metadata), Hacker News and Reddit (public
discussion read as a person, quoted briefly, never collected in bulk).

### Tier 3 — other public pages, read as a person would. On by default.

A vendor's own pages, its documentation and pricing, public reviews, public
job postings and service listings, news and blogs. Facts are not
copyrightable; short attributed excerpts kept as internal evidence are a
strong fair-use posture; republishing them is not. Conditions, all of them:

- Claude Code's `WebFetch` reads one page at a time, as a person would; the
  research is bounded by the contract's turn and budget limits.
- **No login, no paywall, no CAPTCHA, no rate-limit evasion, no archive or
  bypass service.** Any technical barrier is a no.
- Excerpts are short (at most two sentences asked for, stored to
  `excerpt_chars`, 500 by default), attributed, and **internal only**:
  `public_use_ok` is 0 on every row until a person approves the claim for
  public use (design §20.7).
- A domain is added to tier 4 on request, at once.

`web_sources: off` in the settings (or `MARKET_ROUTER_WEB_SOURCES=off`)
switches the whole tier off; research may then cite only tiers 1 and 2.

### Tier 4 — never.

Named, so the refusal reads as a decision rather than an oversight: LinkedIn,
Facebook, Instagram and X (terms forbid automated collection; LinkedIn
prevailed against hiQ on breach of contract), Glassdoor (a login wall),
people-search sites (Whitepages, Spokeo, TruePeopleSearch: consumer personal
data), and archive or paywall-bypass services (archive.ph, archive.is, 12ft).
Beyond the list: anything behind a login, paywall or CAPTCHA however easy to
get past, consumer or residential personal data, personal data about
individuals at scale, and purchased scraped datasets.

## How a URL is read

The host is **parsed**, never searched for, so a lookalike cannot borrow an
allowed name (`sources_test` holds each of these):

- only `http` and `https`; `ftp:`, `file:`, `javascript:` and bare names are
  refused;
- the authority ends at the first `/`, `\`, `?` or `#` (a browser reads a
  backslash as a slash, so `https://evil.test\@sec.gov/` is evil.test, not
  sec.gov), then credentials, a port and a trailing dot are dropped;
- an IP literal is refused;
- a match is exact or on a dot boundary: `a.b.census.gov` is under
  `census.gov`, `census.gov.evil.test` and `notlinkedin.com` are not.

## What a refusal does

A citation that fails the policy, or has no URL or no title, is dropped and
recorded (`citation_refused`: run, finding key, URL, host, tier, reason). A
statement labelled `fact` whose citations were all refused fails the run's
validation; the retry is told which citations were refused and why, and a
second failure fails the run. Contradicting evidence is kept like supporting
evidence.

## Open questions for someone qualified

- Whether Reddit's current API terms reach a person-like read of public
  posts through a general web fetcher (tier 2 assumes not).
- Whether excerpts stored internally for years remain fair use once the
  source page changes or disappears (the content hash records what was seen).
