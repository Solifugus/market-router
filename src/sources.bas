' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' sources -- which web sources a research run may cite (design §14), and the
' enforcement of docs/source_policy.md. A rule that lives only in a document
' is not a control, so every URL a model cites passes `classify` before it
' is stored as evidence.
'
' The tiers are gProperties' (src/sources.bas there), adapted to research
' that cites the open web:
'   1  public records and official statistics   -- use freely
'   2  documented sources, used within terms     -- use; the terms are noted
'   3  other public pages, read as a person      -- ON unless web_sources is
'                                                   off; internal use only,
'                                                   a short excerpt
'   4  named refusals                            -- never
' Refusals are checked first. The host is PARSED, never searched for: a
' substring check would take "https://sec.gov.evil.test/x" as a record.
library sources

    ' Tier 1 by suffix on a dot boundary: government and official statistics.
    function tier1()
        return [{ host: "gov", name: "US government (.gov)" }, { host: "mil", name: "US military (.mil)" },
                { host: "gov.uk", name: "UK government" }, { host: "europa.eu", name: "European Union" },
                { host: "gc.ca", name: "Government of Canada" }, { host: "gov.au", name: "Australian government" },
                { host: "oecd.org", name: "OECD" }, { host: "worldbank.org", name: "World Bank" }]
    end function

    ' Tier 2: documented sources whose terms allow reading and short quotation.
    ' The note is the permission relied on.
    function tier2()
        return [{ host: "github.com", name: "GitHub", terms: "public repositories and issues; quote briefly, link back" },
                { host: "stackoverflow.com", name: "Stack Overflow", terms: "CC BY-SA content; attribute" },
                { host: "wikipedia.org", name: "Wikipedia", terms: "CC BY-SA; attribute" },
                { host: "npmjs.com", name: "npm registry", terms: "public package metadata" },
                { host: "pypi.org", name: "PyPI", terms: "public package metadata" },
                { host: "news.ycombinator.com", name: "Hacker News", terms: "public discussion; quote briefly" },
                { host: "reddit.com", name: "Reddit", terms: "public posts read as a person; quote briefly, no bulk collection" }]
    end function

    ' Tier 4: named refusals, listed because they are the ones reached for
    ' first and a generic "not permitted" would read as an oversight.
    function tier4()
        return [{ host: "linkedin.com", name: "LinkedIn", reason: "its terms forbid automated access; hiQ lost on breach of contract" },
                { host: "facebook.com", name: "Facebook", reason: "its terms forbid automated collection" },
                { host: "instagram.com", name: "Instagram", reason: "its terms forbid automated collection" },
                { host: "x.com", name: "X", reason: "its terms forbid automated collection outside the paid API" },
                { host: "twitter.com", name: "X", reason: "as x.com" },
                { host: "glassdoor.com", name: "Glassdoor", reason: "behind a login wall; its terms forbid scraping" },
                { host: "whitepages.com", name: "Whitepages", reason: "consumer personal data" },
                { host: "spokeo.com", name: "Spokeo", reason: "consumer personal data" },
                { host: "truepeoplesearch.com", name: "TruePeopleSearch", reason: "consumer personal data" },
                { host: "archive.ph", name: "archive.today", reason: "used to get round paywalls; a barrier is a no" },
                { host: "archive.is", name: "archive.today", reason: "as archive.ph" },
                { host: "12ft.io", name: "12ft", reason: "a paywall bypass; a barrier is a no" }]
    end function

    ' The host of an http(s) URL, lowercased, or "" when there is none to
    ' trust. The authority ends at the first / \ ? or # (a browser reads a
    ' backslash as a slash, so "evil.test\@good.gov" is evil.test); then
    ' credentials, a port and a trailing dot go. An IP literal is no host.
    function host_of(url)
        text = trim(lower(string(url)))
        marker = find(text, "://")
        if is_nothing(marker) then
            return ""
        end if
        scheme = mid(text, 0, marker)
        if scheme != "http" and scheme != "https" then
            return ""
        end if
        text = mid(text, marker + 3, len(text))
        cut = len(text)
        for each ender in ["/", "\\", "?", "#"]
            at = find(text, ender)
            if not is_nothing(at) and at < cut then
                cut = at
            end if
        end for
        text = mid(text, 0, cut)
        at = find(text, "@")
        while not is_nothing(at)
            text = mid(text, at + 1, len(text))
            at = find(text, "@")
        end while
        if starts_with(text, "[") then
            return ""
        end if
        colon = find(text, ":")
        if not is_nothing(colon) then
            text = mid(text, 0, colon)
        end if
        while ends_with(text, ".")
            text = mid(text, 0, len(text) - 1)
        end while
        if text = "" or not is_unknown(match(text, "^[0-9.]+$")) or not is_unknown(match(text, "[^a-z0-9.-]")) then
            return ""
        end if
        return text
    end function

    ' `host` is `candidate` or beneath it on a dot boundary; "notsec.gov"
    ' is not beneath "sec.gov".
    function host_matches(host, candidate)
        return host = candidate or ends_with(host, "." + candidate)
    end function

    function find_in(entries, host)
        for each entry in entries
            if sources.host_matches(host, entry.host) then
                return entry
            end if
        end for
        return nothing
    end function

    ' { ok, tier, name, host, reason }; `reason` is fit to show a person.
    ' `web_on` is the web_sources setting: tier 3 is refused when it is off.
    function classify(url, web_on)
        host = sources.host_of(url)
        if host = "" then
            return { ok: false, tier: 0, name: "", host: "", reason: "not an http(s) URL with a host name" }
        end if
        banned = sources.find_in(sources.tier4(), host)
        if not is_nothing(banned) then
            return { ok: false, tier: 4, name: banned.name, host: host, reason: banned.reason }
        end if
        record = sources.find_in(sources.tier1(), host)
        if not is_nothing(record) then
            return { ok: true, tier: 1, name: record.name, host: host, reason: "public record" }
        end if
        licensed = sources.find_in(sources.tier2(), host)
        if not is_nothing(licensed) then
            return { ok: true, tier: 2, name: licensed.name, host: host, reason: licensed.terms }
        end if
        if web_on then
            return { ok: true, tier: 3, name: host, host: host, reason: "public web page, read as a person; internal use, short excerpt" }
        end if
        return { ok: false, tier: 3, name: host, host: host, reason: "web sources are switched off (web_sources); only tiers 1 and 2 may be cited" }
    end function

end library
