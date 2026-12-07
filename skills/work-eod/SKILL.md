---
name: work-eod
description: End-of-day checkout. Merges today's session worklog files into one consolidated daily log, reconciles open TODOs, and asks what happened outside sessions. No checkout post: the next standup picks up the day's blockers. Purely local - never calls Notion or the tracker.
---

# Checkout

Turn the day's scattered session files into one consolidated log.

**This skill is local only.** Do not call Notion or the tracker. It must work
offline. Syncing is a separate, on-demand step (`/work-sync-notion`).

## Steps

### 1. Read everything from today

Worklog root: `{{WORKLOG_ROOT}}`

Read every file in `<root>\<YYYY-MM-DD>\`:
- `inbox.md` — ad-hoc notes and TODOs from any session
- `session-*.md` — ticket blocks and mechanical facts, one file per session

### 2. Merge by ticket

Three sessions that touched `{{TICKET_PREFIX}}-1234` become **one** block. When
they conflict, the later entry wins for **State**, but **Did** bullets
accumulate. Use the mechanical facts (commits, branches) to fill gaps the
narrative missed.

Keep the two audiences apart, as `/work-checkpoint` defines them: State, Did,
Impact, Next and Blocked by in plain language a PM can read; code detail in
**Tech** and **Evidence**. If a session's Did holds code detail (file, table,
function names), move that detail to Tech and rewrite Did in plain terms.

### 3. Reconcile open TODOs

For each unticked `- [ ]` in the inbox, ask the user: done, carry to tomorrow, or
drop. Tick the done ones. Carried ones go under `## Carried to tomorrow`.

Also check the most recent earlier `daily\` file for items carried into today
that are still open — if something has carried three days, say so plainly.

### 4. Ask what happened outside sessions

The log only sees work done inside assistant sessions. Ask once:

> "Anything today that didn't happen in a session — meetings, tracker grooming,
> chat debugging?"

Fold the answer in. Do not skip this; it is what stops the log quietly being
wrong.

### 5. Write the consolidated file

Write `<root>\daily\<YYYY-MM-DD>.md`:

```markdown
# Daily Work Log — Thu 15 Jan 2026

## Summary
- Three plain-language bullets, the shape of the day

---

## Tickets

### PROJ-1234 — <title>
- **State:** In Progress
- **Did:** ...
- **Impact:** ...
- **Next:** ...
- **Tech:** ...
- **Evidence:** ...
- **Blocked by:** —

---

## Other work
- Reviewed a teammate's PR on the onboarding flow

## Discovered
- ...

---

## TODOs
- [x] Done today
- [ ] Still open

## Carried to tomorrow
- PROJ-1240: remaining two import formats
```

Rewrite the file if it already exists — running `/work-eod` twice must not
duplicate anything.

### 6. Watermark the inbox

Append one line to `<root>\<YYYY-MM-DD>\inbox.md`:

```
<!-- consolidated HH:mm into daily/<YYYY-MM-DD>.md -->
```

Everything above that line is now folded into the consolidated log. The
`SessionStart` hook reads the watermark and shows only what was captured after
it, so a session started later the same day never sees a TODO this checkout
already reconciled or dropped. Append it — never rewrite the inbox — so
`worklog-append.ps1` can keep appending safely.

Running checkout twice appends a second watermark; the hook uses the last one.

### 7. Finish

Tell the user the path of the daily file and the watermark line. Do not write a
checkout post: the next `/work-standup` reads this file and surfaces its
blockers and Next items.

## Formatting constraint

Only Notion-safe markdown: `##`/`###` headings, bullets, `- [ ]` checkboxes,
bold, inline code, links, fenced code, `---`. No tables, no callouts, no `####`.
