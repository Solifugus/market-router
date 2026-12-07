' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' identity -- when two opportunities are the same organization (design §4.9,
' §18.8): normalised domain and name keys, compared exactly. Near matches by
' embedding are a separate, optional path (runs.bas). Pure.
library identity

    load sources from "sources.bas"

    ' Legal forms and filler words that do not tell two organizations apart.
    function filler()
        return ["the", "inc", "incorporated", "llc", "ltd", "limited", "plc", "gmbh", "ag", "sa", "sarl", "bv", "nv", "pty",
                "co", "corp", "corporation", "company", "group", "holdings", "lp", "llp"]
    end function

    ' "The ACME Data-Consulting, LLC" -> "acme data consulting".
    function name_key(name)
        s = lower(trim(string(name)))
        s = replace(s, "&", " and ")
        s = replace(s, regex("[^a-z0-9]+"), " ")
        words = []
        for each w in split(trim(s), " ")
            if w != "" and not contains(identity.filler(), w) then
                words = append(words, w)
            end if
        end for
        return join(words, " ")
    end function

    ' Hosts many organizations share -- event, publishing and code platforms
    ' -- so a domain under one says nothing about which organization it is.
    function platforms()
        return ["sessionize.com", "eventbrite.com", "eventbrite.co.uk", "meetup.com", "lu.ma", "github.com", "gitlab.com", "github.io",
                "youtube.com", "medium.com", "substack.com", "linktr.ee", "google.com", "forms.gle", "notion.site",
                "wordpress.com", "wixsite.com", "squarespace.com", "learn.microsoft.com", "reddit.com", "linkedin.com"]
    end function

    ' A website or bare domain to its registrable-looking host, without
    ' "www.": "https://www.Acme-Data.example.com/about" -> "acme-data.example.com".
    ' "" when there is none, or when it is a shared platform's.
    function domain_key(text)
        t = trim(string(text))
        if t = "" then
            return ""
        end if
        if is_nothing(find(t, "://")) then
            t = "https://" + t
        end if
        host = sources.host_of(t)
        while starts_with(host, "www.")
            host = mid(host, 4, len(host))
        end while
        for each p in identity.platforms()
            if host = p or ends_with(host, "." + p) then
                return ""
            end if
        end for
        return host
    end function

end library
