# Roadmap

The two systems cover the **start** of a ticket (understand it, plan it) and
the **day** (capture, checkout, standup). The middle and end of a ticket
(proving the plan, building it, getting it through review) have no system yet,
and nothing looks across a whole week.

| # | System | Status | Build after |
| --- | --- | --- | --- |
| 1 | Verification | idea | — |
| 2 | Implementation | idea | #1 |
| 3 | PR review follow-up | idea | — |
| 4 | Weekly review | idea | — |

## 1. Verification: prove the plan against the real app

A plan's weakest points are its `[inferred]` claims. `/ticket-verify PROJ-1234`
would read the plan's **Rests on** and **Tests** sections, then for each
inferred claim: walk the flow on staging (browser automation for web, an
emulator for mobile), save screenshots and short videos to `PROJ-1234/verify/`,
run read-only DB checks, and relabel the claim `[confirmed]` or refuted. It
would be used twice: before implementing (is the plan right?) and after (does
the fix work?).

One rule to keep: a screen that looks normal after a change is not proof the
change works.

## 2. Implementation: from plan to PR

`/ticket-implement PROJ-1234` works through the plan one step at a time:
explain the change, **wait for OK**, edit, run only the relevant tests (with
capped test workers), checkpoint to the worklog. At the end it drafts the PR
description from the plan (impact, siblings, tests).

## 3. PR review follow-up

Pull unresolved review comments on your open PRs, group them (must-fix /
question / nit), and draft a fix or reply for each. It never posts on its own.

## 4. Weekly review

Read the week's `daily/*.md` and the ticket vault, then write a short report:
shipped · carried 3+ days · recurring blockers · surprises. Cheap, because all
the data already exists.

## Considered and skipped

- **Slack / meeting capture:** a lot of machinery for unclear gain. Checkout
  just asks what happened outside sessions.
- **Anything that posts publicly on its own.** Every system drafts; you approve.
