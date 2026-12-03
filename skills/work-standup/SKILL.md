---
name: work-standup
description: Produce the morning standup post in the team's standup framework, from the worklog plus live tracker ticket titles and statuses. Use when the user types /work-standup or asks for their standup update.
---

# Standup

Turn the worklog into a paste-ready standup post.

## 1. Read the worklog

Root: `{{WORKLOG_ROOT}}`

- `daily\<previous working day>.md` — the consolidated previous day (the main
  source). Take the most recent `daily\` file before today, so Monday reads Friday
- `<today>\inbox.md` and `<today>\session-*.md` — anything already captured today
- If the previous day has no consolidated file, fall back to its raw `<date>\`
  folder and say so, since `/work-checkout` was probably not run

Pull from these:
- **Did** → the "Done this week" lines
- **Next** and **Carried to tomorrow** → the MUST DO section
- **Blocked by** → surface prominently; this is what standup is for

Never copy from **Tech** or **Evidence**. The post is read by PMs, so every line
is plain language: what changed in {{IMPACT_TERMS}} terms, and how it was
proven. No file, table, function or hook names; a PR number in brackets is fine.
Older notes may still carry code detail in Did; rewrite those lines in plain
terms rather than copying them.

## 2. Get live ticket data from the tracker

Use the Atlassian MCP. Site cloudId: `{{TRACKER_CLOUD_ID}}`

For each ticket ID in the worklog, call `getJiraIssue` and take:
- `fields.summary` — the full title, used verbatim
- `fields.status.name` — the status chip, used verbatim (e.g. `Done`,
  `In Progress`, `Code Review`, `Backlog`)

Batch with `searchJiraIssuesUsingJql` when there are several:
`key in ({{TICKET_PREFIX}}-1234, {{TICKET_PREFIX}}-1240, {{TICKET_PREFIX}}-1201)`

**Never invent or guess a title or status.** If the tracker is unreachable, emit
the post with the ticket ID and a `[status?]` marker, and say the connection
failed.

This is read-only. Do not transition tickets or post comments here.

## 3. Emit the framework

> **Change this block to match your team's standup format.** What follows is a
> default. The rest of the skill (sources, plain language, never guess a
> status) holds whatever shape you choose.

Match this shape exactly:

```
<Month> <day>

BEFORE STANDUP

PROJ-1201: Speed up the profile form
Done
  <what was done>

MUST DO

PROJ-1234: <full ticket title>
In Progress
  <what must happen today, from Next:>

Push to prod if passes: PROJ-1234: <full ticket title>
Done

If Time:

PROJ-1240: <full ticket title>
Code Review
  <what to attempt>
```

Rules:
- Ticket line is `<KEY>: <full ticket summary>`, then the status chip on its own line
- **BEFORE STANDUP** — finished or ready-to-report work
- **MUST DO** — from `Next:` and `Carried to tomorrow`. Highest-commitment items
- **If Time** — lower priority, carried, or stretch items
- Add a `Push to prod if passes:` line for anything awaiting deploy
- Include blockers explicitly, as who and what decision; never let one stay implicit
- Flag anything carried three or more days — that is worth raising out loud

## 4. Offer the tracker follow-up

If the worklog records a root cause for a ticket whose tracker issue has no such
note, offer to draft a comment. Draft it and show it. **Never post without
explicit approval** — the MCP acts as {{USER_NAME}}, so a comment appears under
their own name.

## Output

Print the post in a fenced block so it can be copied cleanly. Then, separately,
note anything you could not resolve — missing statuses, tickets in the worklog
that no longer exist, gaps where `/work-checkout` was skipped.
