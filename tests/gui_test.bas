' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the workbench: `gui.bas --self-test` spawns a mock service in this test's
' state directory, drives the window offscreen by keyboard, and prints what
' it saw. Its stdout is this test's.
r = process.run({ command: "gbasic", args: ["src/gui.bas", "--self-test"], timeout: 110 })
print trim(r.stdout)
print "exit: " + string(r.exit_code)
if r.exit_code != 0 then
    print r.stderr
end if
