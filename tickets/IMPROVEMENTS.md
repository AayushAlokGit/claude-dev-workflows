# Ticket Workflow — Improvement Log

Problems seen in real use: the evidence for changing the system. Add one dated
line when something is noticed (what happened, not a fix). Act on patterns, not
single bad runs. Once fixed, move it to Resolved with the fix.

**Counts as evidence:** a plan you had to rewrite · something the plan missed ·
the verifier passing something wrong (or flagging something right) · a wrong or
missed repo · a skipped attachment · recall missing a past ticket · a step you
keep skipping (a design flaw, not discipline) · a run far costlier than the
ticket deserved.

**Priority:** technical correctness first; tokens later.

Keep entries to one line. Runs and Resolved are tables.

## Runs

One row per `/ticket-plan` run. Agents, tokens and time come from the workflow's
completion notice.

| Run | Tickets | Agents | Tokens | Time | Outcome |
| --- | --- | --- | --- | --- | --- |

## Open

<!-- - MM-DD — **Short title** (KEY, run N): what happened, in one line. -->

## Resolved

| Date | Problem | Fix |
| --- | --- | --- |
