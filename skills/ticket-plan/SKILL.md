---
name: ticket-plan
description: Research tracker tickets in parallel and write a verified plan.md for each into the tickets vault. With ticket keys as arguments, plans those; with none, proposes today's tickets from the worklog and the tracker and asks which to run. Use when the user types /ticket-plan, or asks to plan, research or triage today's tickets.
---

# Plan tickets

Turn tracker tickets into reviewed plans: ticket and attachments, then
research across the relevant repos, then `plan.md`, then a skeptical
verification pass. The heavy lifting runs as a workflow, one pipeline per
ticket, all tickets in parallel.

Vault: `{{TICKETS_ROOT}}` (below: `<vault>`). Read `<vault>\DESIGN.md` before
changing anything in this system.

**This skill plans. It never implements, and never writes to the tracker.**

## 1. Decide which tickets

**Arguments given** (`{{TICKET_PREFIX}}-1234 {{TICKET_PREFIX}}-5678`, optional
`--refresh`): use them. Go to step 2.

**No arguments:** propose today's list from two sources, because neither is
enough on its own. The sprint field may not be used (some teams keep the
sprint in the title), and you often work tickets assigned to someone else.

1. **Worklog** (only if the worklog system is installed — `{{WORKLOG_ROOT}}`
   exists): the newest `{{WORKLOG_ROOT}}\daily\*.md`, plus today's `inbox.md`
   and `session-*.md` if they exist. Take every ticket with a `Next:` or a
   carried item that is not Done. This is the same source `/work-standup`
   builds MUST DO from.
2. **Tracker:** `searchJiraIssuesUsingJql`, cloudId `{{TRACKER_CLOUD_ID}}`,
   `assignee = currentUser() AND statusCategory != Done ORDER BY updated DESC`,
   fields `summary, status`.

Merge the two lists. For each ticket, check `<vault>\<KEY>\plan.md`: if it
exists, read its `planned:` date. Show a short table:
`KEY · title · status · source (worklog/tracker/both) · plan (none / planned <date> / legacy folder)`.

Then ask which to run. Use AskUserQuestion with multiSelect when there are 4 or
fewer tickets; otherwise ask in plain text. Tickets whose plan is current are
skipped by the workflow anyway, unless `--refresh` is given.

## 2. Check the tracker, then sync the research trees (once)

First confirm the tracker MCP answers: one `getJiraIssue` on the first chosen
key. If it fails or times out, stop and ask the user to run `/mcp` — otherwise
every intake fails, and a failed fetch can look like a skip.

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<vault>\_system\scripts\ticket-research-trees.ps1"
```

This fetches every git repo under `{{REPOS_ROOT}}` (or only those in `repos`
in `{{WORK_ROOT}}\workflows.config.json`, if that list is set) and points
`{{RESEARCH_ROOT}}\<repo>` at `origin/main`. Its last line is `REPOS: [...]`,
the repos research can use: pass that list to the workflow in step 3. It runs once here, not per
ticket, because parallel agents would otherwise fetch the same repo
concurrently. If a repo prints `FAILED`, tell the user and continue. Research
on that repo will read a stale tree, so say so.

## 3. Run the workflow

Say roughly what it will cost before starting: 5–11 agents per ticket
(intake, 1–3 research, plan, verify, up to two revise+recheck pairs), about
0.5–0.9M tokens and 10–25 minutes.

Call the Workflow tool:
- `scriptPath`: `{{TICKETS_ROOT}}\_system\workflow\ticket-plans.js`
- `args`: `{"tickets": ["{{TICKET_PREFIX}}-1234", ...], "date": "<today YYYY-MM-DD>", "refresh": <bool>, "repos": <the REPOS list from step 2>}`, passed as a real JSON object, not a string

It runs in the background. Wait for the completion notification. Do not poll,
and do not start researching the tickets yourself in the meantime.

## 4. Record the results

For every ticket with `status: planned`:

1. **INDEX.md:** add or replace the ticket's line in `<vault>\INDEX.md`, at the
   top, in the format described in that file. Link to `KEY/plan.md`. Write
   INDEX.md here, once, never from the workflow: parallel agents writing one
   file would race.
2. **Worklog — only if the worklog system is installed**
   (`{{WORKLOG_ROOT}}\scripts\worklog-append.ps1` exists; otherwise skip this
   item). Tell the daily worklog what the plan found, so standup and checkout
   see it without the user copying anything. Use only `worklog-append.ps1`:
   it appends to today's inbox under a file lock and never edits anything
   else in the worklog.
   ```
   $append = "{{WORKLOG_ROOT}}\scripts\worklog-append.ps1"
   powershell -NoProfile -ExecutionPolicy Bypass -File $append -Type <TYPE> -Ticket "<KEY>" -Text "<text>" -SessionId "<first 8 chars of session id>"
   ```
   Per planned ticket, append:
   - one **NOTE**: `Plan written (<confidence> confidence, verify <verdict>): tickets\<KEY>\plan.md`
   - one **TODO**: `<nextStep> - plan: tickets\<KEY>\plan.md`. At checkout,
     open TODOs become tomorrow's `Next:`, so MUST DO shows the real next step
     instead of a stale "investigate"
   - one **BLOCKER** per item in `blockers`: `Waiting on <waitingOn>: <question> (blocks <blocks>)`.
     Standup always surfaces blockers

   Unescape any HTML entities in the workflow's strings (`&gt;` → `>`) before
   appending.

   **No duplicates.** Before each TODO or BLOCKER, read today's
   `{{WORKLOG_ROOT}}\<date>\inbox.md` and the newest
   `{{WORKLOG_ROOT}}\daily\*.md`. Skip the line if one for the same ticket
   already says the same thing, even if worded slightly differently.
   Re-planning a ticket must not stack up copies. Echo every line you wrote
   back to the user, so a silent failure is impossible.

For every ticket with `status: skipped` and `jiraChanged: true`: write nothing.
Report it in step 5.

## 5. Report

A table: `KEY · mode · one line · confidence · verify (claims checked · majors found · revision rounds · pass/unresolved) · open questions`.
Under it, one line per ticket linking its `plan.md`. Then, clearly separated,
in this order:
- **unresolved** issues: majors that survived two revision rounds, listed in
  full. The plan is not trustworthy on those points until the user looks at
  them. Put this first.
- tickets that **failed**, and at which stage
- tickets **skipped with the tracker changed since the plan**: say what
  changed (`reason`) and suggest `/ticket-plan <KEY> --refresh` only if it
  sounds substantive (a new comment or decision, not a status move). A
  refresh backs up the current plan to `plan.prev.md` first, and keeps the
  user's hand edits
- `attachmentProblems` (for example a video that could not be read)
- recall hits worth the user's attention (a past ticket in the same area)

Finish with the reminder that the plans are for review. Implementation
follows the usual rules (explain before editing, structural fix), one ticket
at a time.

## 6. Watch the system

If something went wrong or was awkward (a bad repo choice, a plan too long, a
verifier that rubber-stamped, a skipped attachment), add one dated line to
`<vault>\IMPROVEMENTS.md` describing what actually happened, and a row to its
Runs table. Do not redesign on a single data point.
