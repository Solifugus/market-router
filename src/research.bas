' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' research -- how a research stage reaches the web, behind one interface so
' a search API or a self-hosted engine can replace Claude Code's tools later
' (design §18.4):
'
'   { name, tools, take }
'
' `tools` are what the provider is given (claude-code's --tools); `take(cites,
' cfg, at)` turns what the model cited into evidence rows and refusals. Every
' URL passes sources.classify; a citation also needs a title, and its excerpt
' is held to cfg.excerpt_chars. Pure: nothing here fetches anything.
library research

    load sources from "sources.bas"

    function claude_web()
        return { name: "claude-web", tools: ["WebSearch", "WebFetch"], take: research.vet }
    end function

    function backends()
        return [research.claude_web()]
    end function

    ' Citations into { kept, refused }. A kept one is an evidence row's
    ' fields; a refused one says which URL and why. A page cited twice the
    ' same way is one row, its passages joined within the excerpt limit; the
    ' same page both supporting and contradicting stays two.
    function vet(cites, cfg, at)
        kept = []
        refused = []
        seen = []
        passages = []
        for each c in default(cites, [])
            url = trim(string(default(c["url"], "")))
            v = sources.classify(url, cfg.web_sources)
            title = trim(string(default(c["title"], "")))
            relation = string(default(c["relation"], "supports"))
            if url = "" then
                refused = append(refused, { url: "", host: "", tier: 0, reason: "the citation has no URL" })
            else if not v.ok then
                refused = append(refused, { url: url, host: v.host, tier: v.tier, reason: v.reason })
            else if title = "" then
                refused = append(refused, { url: url, host: v.host, tier: v.tier, reason: "the citation has no title" })
            else if relation != "supports" and relation != "contradicts" then
                refused = append(refused, { url: url, host: v.host, tier: v.tier, reason: "relation is supports or contradicts" })
            else
                excerpt = trim(string(default(c["excerpt"], "")))
                i = find(seen, relation + " " + url)
                if is_nothing(i) then
                    seen = append(seen, relation + " " + url)
                    passages = append(passages, excerpt)
                    kept = append(kept, { url: url, title: left(title, 200), publisher: c["publisher"] if not is_unknown(c["publisher"]) else nothing,
                                          excerpt: research.bounded(excerpt, cfg.excerpt_chars), relation: relation,
                                          source_type: "web", tier: v.tier, credibility: v.name + ": " + v.reason, retrieved_at: at })
                else if excerpt != "" and not contains(passages[i], excerpt) then
                    passages[i] = excerpt if passages[i] = "" else passages[i] + " … " + excerpt
                    kept[i].excerpt = research.bounded(passages[i], cfg.excerpt_chars)
                end if
            end if
        end for
        return { kept: kept, refused: refused }
    end function

    ' An excerpt no longer than `limit` characters, cut at a word and marked.
    function bounded(text, limit)
        s = trim(text)
        if len(s) <= limit then
            return s
        end if
        cut = mid(s, 0, limit - 1)
        space = len(cut) - 1
        while space > limit / 2 and mid(cut, space, 1) != " "
            space = space - 1
        end while
        if space > limit / 2 then
            cut = mid(cut, 0, space)
        end if
        return trim(cut) + "…"
    end function

end library
