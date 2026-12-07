' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' sources: a URL to a verdict, with no socket. The host is parsed, never
' searched for; a refusal is checked before a permission; lookalikes and
' authority tricks fail; tier 3 follows the web_sources setting.
load sources from "../src/sources.bas"

function verdict(url, web_on)
    v = sources.classify(url, web_on)
    return ("ok" if v.ok else "REFUSED") + " tier " + string(v.tier) + " host '" + v.host + "'"
end function

print "-- hosts"
for each u in ["https://www.sec.gov/edgar", "https://SEC.GOV:443/x", "https://user:pw@census.gov/x", "https://data.census.gov?q=1", "https://bls.gov#top", "https://bls.gov./x", "http://example.com"]
    print u + " -> '" + sources.host_of(u) + "'"
end for

print "-- tiers"
for each u in ["https://www.census.gov/data", "https://www.gov.uk/guidance", "https://github.com/dbeaver/dbeaver/issues/1", "https://en.wikipedia.org/wiki/ETL", "https://www.jetbrains.com/datagrip/buy/", "https://www.linkedin.com/in/someone", "https://m.facebook.com/page", "https://archive.ph/abc"]
    print u + " -> " + verdict(u, true)
end for

print "-- web sources off"
print "vendor page -> " + verdict("https://www.jetbrains.com/datagrip/buy/", false)
print "public record -> " + verdict("https://www.sec.gov/x", false)
print "reason: " + sources.classify("https://www.jetbrains.com/", false).reason

print "-- attacks"
attacks = ["https://sec.gov.evil.test/x", "https://notsec.gov.evil.test/", "https://evil.test/sec.gov", "https://evil.test\\@sec.gov/", "https://evil.test?@sec.gov", "https://evil.test#@sec.gov", "https://sec.gov@evil.test/", "https://linkedin.com.evil.test/", "https://evil-linkedin.com/"]
for each u in attacks
    print u + " -> " + verdict(u, false)
end for
print "-- dot boundary"
print "www.linkedin.com -> " + verdict("https://www.linkedin.com/x", true)
print "notlinkedin.com -> " + verdict("https://notlinkedin.com/x", true)
print "a.b.census.gov -> " + verdict("https://a.b.census.gov/x", false)
print "census.gov.evil.test -> " + verdict("https://census.gov.evil.test/x", false)

print "-- not URLs"
for each u in ["", "sec.gov", "ftp://sec.gov/x", "javascript:alert(1)", "file:///etc/passwd", "https://127.0.0.1/x", "https://[::1]/x", "https:///x", "mr://product_version/1"]
    print "'" + u + "' -> " + verdict(u, true)
end for
