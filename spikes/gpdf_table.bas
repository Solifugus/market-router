' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
'
' Spike 4: is a gpdf document byte-stable across runs when `created:` is
' pinned, so a PDF golden can be compared by sha256? Builds the same one-page
' PDF twice (two documents, two saves) and compares the files' digests. A
' second invocation of this program compares against the file the first left.
'
' Run:  gbasic spikes/gpdf_table.bas   (twice)

load gpdf

function build(path)
    when {datetime}= "2026-12-06 12:00:00"
    d = gpdf.document({ size: "letter", title: "Market Router findings", author: "spike",
                        creator: "gpdf_table.bas", created: when })
    d = gpdf.add_page(d)
    d = gpdf.set_font(d, "Helvetica-Bold", 16)
    d = gpdf.text(d, "Findings report")
    d = gpdf.set_font(d, "Helvetica", 11)
    d = gpdf.paragraph(d, 460, "Three findings proposed this week, with their status and the score the router gave each. This paragraph exists to prove word wrap lands on the same bytes every run.")
    d = gpdf.rule(d, d.margin, d.cursor.y - 4, d.margin + 460, 0.75)
    d.cursor = { x: d.cursor.x, y: d.cursor.y - 16 }
    rows = [ { key: "F-001", status: "Proposed", score: 0.91 },
             { key: "F-002", status: "Approved", score: 0.77 },
             { key: "F-003", status: "Approved", score: 0.64 } ]
    spec = { columns: [ { name: "key",    heading: "Key",    width: 90 },
                        { name: "status", heading: "Status", width: 150 },
                        { name: "score",  heading: "Score",  width: 80, align: "right", format: 2 } ] }
    d = gpdf.table(d, rows, spec)
    gpdf.save(d, path)
    return hex_encode(sha256(read(path)))
end function

program main(args)
    dir = "/tmp/claude-1000/-home-solifugus-development-market-router/beb4a65d-5273-4a0c-be96-063b26ceac06/scratchpad"
    p1 = join_path(dir, "gpdf_spike_1.pdf")
    p2 = join_path(dir, "gpdf_spike_2.pdf")
    previous = unknown
    if exists(p1) then
        previous = hex_encode(sha256(read(p1)))
    end if
    t0 = monotonic()
    h1 = build(p1)
    h2 = build(p2)
    print "built two PDFs in " + string(round(monotonic() - t0, 3)) + " s; size " + string(file_size(p1)) + " bytes"
    print "sha256 run A: " + h1
    print "sha256 run B: " + h2
    same_now = h1 = h2
    across = "first invocation; run again to compare across processes"
    if not is_unknown(previous) then
        across = "across invocations: " + ("identical" if previous = h1 else "DIFFERENT (" + previous + ")")
    end if
    print across
    print "VERDICT: " + ("PASS" if same_now else "FAIL") + " two builds in one process are " + ("byte-identical" if same_now else "different") + "; " + across
end program
