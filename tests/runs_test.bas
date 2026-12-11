' SPDX-License-Identifier: GPL-2.0-only WITH LicenseRef-gBASIC-exception
' Copyright 2026 Matthew C. Tedder
' the run engine against a fake `claude` child: a run's states and attempts,
' retries of crashes and invalid output within max_attempts, a refusal that
' is not retried, the run timeout, cancelling a live child, recovering a job
' after a restart, idempotency, and one budget shared by every attempt.
load config from "../src/config.bas"
load sandbox from "../src/sandbox.bas"
load bootstrap from "../src/bootstrap.bas"
load store from "../src/store.bas"
load ops from "../src/ops.bas"
load runs from "../src/runs.bas"

cfg = config.build()
x = sandbox.require(cfg, "tests/runs_test.bas")
b = bootstrap.prepare(cfg)
cfg.claude_command = "gbasic tests/fixtures/fake_claude.bas"
cfg.retry_backoff = 0
cfg.run_timeout = 2
cfg.concurrency = 1
admin = ops.system_caller("test")
brief{file} = "tests/fixtures/brief_dbman.md"
x = ops.call(admin, "product.create", { name: "DBman", brief: read(brief) })
script{file} = join_path(cfg.state_dir, "fake_claude.script")
log{file} = join_path(cfg.state_dir, "fake_claude.log")

function pump_until(cfg, G, run_id)
    db = store.connect(cfg)
    started = monotonic()
    finished = false
    while not finished and monotonic() - started < 20
        G = runs.tick(db, G, cfg)
        finished = runs.get(db, run_id).finished
        if not finished then
            sleep(0.1)
        end if
    end while
    store.close(db)
    return G
end function

function report(label, run_id)
    r = ops.call(ops.system_caller("test"), "run.status", { run_id: run_id })
    tries = []
    for each m in r.data.model_runs
        tries = append(tries, string(m.attempt) + ":" + m.status + (" (" + left(m.error, 60) + ")" if not is_nothing(m.error) else ""))
    end for
    print label + ": " + r.data.status + " cost=" + string(r.data.cost_usd) + " attempts=" + json_encode(tries) + (" error=" + left(r.data.failure, 70) if not is_nothing(r.data.failure) else "")
    return r
end function

function queue(script, modes)
    write(script, join(modes, chr(10)))
    q = ops.call(ops.system_caller("test"), "stage.run", { product_id: 1, stage_no: 1, provider: "claude-code" })
    return q.data.run_id
end function

G = { children: {}, http: {}, buf: {} }

' A clean run.
id = queue(script, ["ok"])
G = pump_until(cfg, G, id)
r = report("ok", id)
m = r.data.model_runs[0]
print "  model=" + m.model + " tokens=" + string(m.tokens_input) + "/" + string(m.tokens_output) + " ref=" + m.external_ref + " provider=" + m.provider
print "  findings=" + string(count(ops.call(admin, "finding.list", { product_id: 1, stage_no: 1 }).data.findings)) + " stage=" + ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 }).data.status

' Retried: a crash, then an answer that does not fit the contract.
id = queue(script, ["crash", "ok"])
G = pump_until(cfg, G, id)
x = report("crash then ok", id)
id = queue(script, ["invalid", "ok"])
G = pump_until(cfg, G, id)
x = report("invalid then ok", id)
id = queue(script, ["invalid", "invalid"])
G = pump_until(cfg, G, id)
x = report("invalid twice", id)
print "  stage=" + ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 }).data.status

' Not retried: the provider's own refusal, and the run timeout.
id = queue(script, ["budget", "ok"])
G = pump_until(cfg, G, id)
x = report("over budget", id)
id = queue(script, ["hang", "ok"])
G = pump_until(cfg, G, id)
x = report("hang", id)
print "  children left: " + string(count(keys(G.children)))

' Cancelled while its child runs: once the child has logged, so the log
' below does not depend on how fast a process starts.
function log_lines(log)
    if not exists(log) then
        return 0
    end if
    return count(split(trim(read(log)), chr(10)))
end function

id = queue(script, ["slow"])
before = log_lines(log)
db = store.connect(cfg)
G = runs.tick(db, G, cfg)
waited = monotonic()
while log_lines(log) = before and monotonic() - waited < 10
    sleep(0.05)
end while
print "cancel: live children " + string(count(keys(G.children))) + ", " + ops.call(admin, "run.cancel", { run_id: id }).outcome
G = runs.tick(db, G, cfg)
store.close(db)
x = report("cancelled", id)
print "  children left: " + string(count(keys(G.children))) + " stage=" + ops.call(admin, "stage.status", { product_id: 1, stage_no: 1 }).data.status

' A restart: the job is running but this process holds no child for it.
id = queue(script, ["slow", "ok"])
before = log_lines(log)
db = store.connect(cfg)
G = runs.tick(db, G, cfg)
store.close(db)
waited = monotonic()
while log_lines(log) = before and monotonic() - waited < 10
    sleep(0.05)
end while
G = { children: {}, http: {}, buf: {} }
G = pump_until(cfg, G, id)
x = report("after restart", id)
sleep(1.6)

' The same idempotency key while running answers the same run.
write(script, "slow")
a = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1, provider: "claude-code", idempotency_key: "k1" })
db = store.connect(cfg)
G = runs.tick(db, G, cfg)
store.close(db)
c = ops.call(admin, "stage.run", { product_id: 1, stage_no: 1, provider: "claude-code", idempotency_key: "k1" })
print "idempotent: same run " + string(a.data.run_id = c.data.run_id) + " existing=" + string(c.data.existing) + " status=" + c.data.status
G = pump_until(cfg, G, a.data.run_id)
x = report("k1", a.data.run_id)

db = store.connect(cfg)
print "jobs: " + json_encode(store.query(db, "select state, count(*) as n from job group by state order by state"))
store.close(db)

' What each child was given: the flags, the budget left, stdin, no API key.
for each line in split(trim(read(log)), chr(10))
    e = decode(line)
    print "child " + e.mode + ": p=" + string(e.p) + " schema=" + string(e.schema) + " tools='" + e.tools + "' turns=" + e.max_turns + " budget=" + e.budget + " model=" + e.model + " stdin>1000=" + string(e.stdin_chars > 1000) + " corrective=" + string(e.corrective) + " key_unset=" + string(e.api_key_unset)
end for
