---
name: work-checkpoint
description: Record what has been done so far in this session to the daily worklog, as a per-ticket block. Use when the user types /work-checkpoint, when a milestone is reached (PR opened, tests pass, root cause found, ticket switched), or before work risks being lost to compaction.
---

# Checkpoint

Write what this session has done into the worklog. Structured, per ticket, ready
for standup.

## Where to write

Worklog root: `{{WORKLOG_ROOT}}`

Write to `<root>\<YYYY-MM-DD>\session-<id>.md`, where `<id>` is the first 8
characters of this session's id. (GitHub Copilot CLI variant of this skill.)
Find the full session id, in this order:

1. The id the `Stop` hook gave when it asked for this checkpoint ("This
   session's id is ...").
2. Otherwise, the `Worklog:` note the `SessionStart` hook added to your
   context: it says `session id <uuid>` (also `Worklog id: <8 chars>` when
   the session is already recording).
3. Otherwise, use `manual` and tell the user the session id was not in
   context. Never guess one from `~\.copilot\session-state` — parallel
   sessions make the newest folder the wrong answer.

This file belongs to this session alone, so edit it freely. Never edit another
session's file.

**Recording is opt-in.** Before writing, make sure this session is recording
(running `/work-checkpoint` counts as choosing to record it). Use the full
session UUID:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "{{WORKLOG_ROOT}}\scripts\worklog-record.ps1" -SessionId <full session uuid>
```

It is safe to re-run, and it prints the session's log file. Echo that line.
Without this step the hooks keep ignoring the session, so its facts would
never be recorded and no checkpoints would be asked for. If the session id is
unknown (`manual`), skip this step.

## What to write

One `###` block per ticket. **Update the existing block in place** if the ticket
already appears — do not append a second block. Read the file first.

```markdown
### PROJ-1234 — Save button on the profile page sometimes does nothing
- **State:** In Progress
- **Did:** Found why Save sometimes does nothing: after switching tabs, the
  form still points at the previous record. Added a test that catches it
- **Impact:** Customers think their changes saved when they didn't — support
  tickets and repeat edits
- **Next:** Ship the fix together with the form speed-up (PROJ-1201)
- **Tech:** `useProfileForm` captures a stale record ID, so submit silently
  no-ops after a tab switch
- **Evidence:** PR #123 · `useProfileForm.ts:88` · plan: <ticket vault>\PROJ-1234\plan.md
- **Blocked by:** —
```

### Two audiences

Standup and checkout copy **State, Did, Impact, Next and Blocked by** straight
into posts a PM reads. Write those in plain language: what changed in
{{IMPACT_TERMS}} terms, and how you know it works. No file, table, function or
hook names; a PR number in brackets is fine.

Engineering detail goes in **Tech** and **Evidence**. They stay in the log and
never reach the posts.

Test for the plain fields: could a PM repeat this line in a sprint meeting
without asking what a word means?

Field rules:

- **State** — mirror the tracker status if known, else describe plainly
- **Did** — outcomes, not activity. "Found why the button does nothing" beats
  "investigated the bug". Say whether it was proven (on staging, on production
  data, by tests only). One to three bullets
- **Impact** — for anything bug-shaped, state it in {{IMPACT_TERMS}} terms.
  Omit if not a bug
- **Next** — the single most important field. Always fill it. It becomes
  tomorrow's MUST DO
- **Tech** — optional, one or two bullets: root cause in code terms, the key
  change. Only what a future engineer would need
- **Evidence** — PR number, commit, `file.ts:line`. If
  `{{TICKETS_ROOT}}\<KEY>\plan.md` exists (optional ticket workflow), include
  `plan: {{TICKETS_ROOT}}\<KEY>\plan.md`. The ticket retro uses it to line up
  the plan, these notes and the PR
- **Blocked by** — the person and the decision needed from them ("Sam: which
  date rule to use"). Say `—` if nothing. Never leave implicit

Work without a ticket goes under `### No ticket`. Things tripped over while doing
something else go under `### Discovered`: lead each with who is affected, then
the technical detail.

## Formatting constraint

This may sync to Notion, so use only: `##`/`###` headings, bullets, `- [ ]`
checkboxes, bold, inline code, links, fenced code, `---`. No tables, no
callouts, no `####` or deeper.

## What not to write

No transcript, no file-by-file diff narration, no dead ends unless the dead end
was itself the finding. A ticket block should be readable in ten seconds.

## Ad-hoc notes are different

A quick "note that X" from the user is not a checkpoint — append it to the shared
inbox instead:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "{{WORKLOG_ROOT}}\scripts\worklog-append.ps1" -Type TODO -Text "..." -Ticket "{{TICKET_PREFIX}}-1234" -Repo "<repo>" -SessionId "<id>"
```

Types: `TODO`, `NOTE`, `DISCOVERED`, `BLOCKER`. Re-read today's `inbox.md`
first, so you do not duplicate a note another session added. Echo the written
line back to the user so a silent failure is impossible.
