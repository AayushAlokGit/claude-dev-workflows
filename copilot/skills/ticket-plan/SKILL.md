---
name: ticket-plan
description: Research tracker tickets in parallel and write a verified plan.md for each into the tickets vault. With ticket keys as arguments, plans those; with none, proposes today's tickets from the worklog and the tracker and asks which to run. Use when the user types /ticket-plan, or asks to plan, research or triage today's tickets.
---

# Plan tickets (GitHub Copilot CLI)

Turn tracker tickets into reviewed plans: ticket and attachments, then
research across the relevant repos, then `plan.md`, then a skeptical
verification pass. The heavy lifting runs in **subagents**, one pipeline per
ticket, all tickets in parallel. You are the orchestrator.

This is the Copilot variant of the skill. Claude Code runs the same pipeline
from `{{TICKETS_ROOT}}\_system\workflow\ticket-plans.js`; that file is the
reference for the orchestration below, and the stage files it names are
shared. If the two ever disagree, the JS file wins.

Arguments: `$ARGUMENTS`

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
2. **Tracker:** `searchJiraIssuesUsingJql` on the `atlassian` MCP server,
   cloudId `{{TRACKER_CLOUD_ID}}`,
   `assignee = currentUser() AND statusCategory != Done ORDER BY updated DESC`,
   fields `summary, status`.

Merge the two lists. For each ticket, check `<vault>\<KEY>\plan.md`: if it
exists, read its `planned:` date. Show a short table:
`KEY · title · status · source (worklog/tracker/both) · plan (none / planned <date> / legacy folder)`.

Then ask in plain text which to run (numbers or keys, and whether to
`--refresh`), and **wait for the answer** before going on. Tickets whose plan
is current are skipped by the pipeline anyway, unless `--refresh` is given.

## 2. Check the tracker, then sync the research trees (once)

First confirm the tracker MCP answers: one `getJiraIssue` on the first chosen
key. If it fails or times out, stop and ask the user to check the `atlassian`
server with `/mcp` — otherwise every intake fails, and a failed fetch can look
like a skip.

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<vault>\_system\scripts\ticket-research-trees.ps1"
```

This fetches every git repo under `{{REPOS_ROOT}}` (or only those in `repos`
in `{{WORK_ROOT}}\workflows.config.json`, if that list is set) and points
`{{RESEARCH_ROOT}}\<repo>` at `origin/main`. Its last line is `REPOS: [...]`,
the repos research can use: put it in the intake prompt, and in place of
`<REPOS>` in the INTAKE schema below. It runs once here, not per
ticket, because parallel agents would otherwise fetch the same repo
concurrently. If a repo prints `FAILED`, tell the user and continue. Research
on that repo will read a stale tree, so say so.

## 3. Run the pipeline with subagents

Say roughly what it will cost before starting: 5–11 subagents per ticket
(intake, 1–3 research, plan, verify, up to two revise+recheck pairs), about
0.5–0.9M tokens and 10–25 minutes.

### How to run a stage

Every stage is one **subagent** (your task / subagent tool, general-purpose
agent type), started with a fresh context and the exact prompt given below.
You do none of the stage work yourself: do not read the tickets, the code or
the stage files on a subagent's behalf, and do not edit `plan.md`.

Append this to every stage prompt, with the stage's schema from the
"Return schemas" section filled in:

> When you are done, end your reply with exactly one fenced ```json block
> holding an object that matches this schema, and nothing after it:
> `<schema>`

Take the result from that last ```json block. If the subagent failed, or its
block is missing or does not parse, that stage **failed** (`null` below).
Never fill a result in yourself.

**Parallelism.** Run independent subagents at the same time — start them
together (in one turn, or as background agents) rather than one after
another: all tickets' intakes at once; then every research subagent of every
ticket at once. Each ticket then moves through plan → verify → revise ⇄
recheck on its own, without waiting for the other tickets. If your tools can
only run one subagent at a time, run them in that order anyway; the results
are the same, only slower.

Below, `<head>` is these three lines, with `<date>` today's `YYYY-MM-DD`:

```
Ticket <KEY>. Today is <date>. Ticket folder: {{TICKETS_ROOT}}\<KEY>\
```

and `<stage X>` is `{{TICKETS_ROOT}}\_system\stages\X.md`.

### Stage 1 — Intake (per ticket)

Prompt:
```
<head>
Read and follow <stage intake>.
Refresh requested: <true|false>.
Available repos: <the REPOS list from step 2, comma-separated>.
```
Schema: INTAKE.

- `null` → result `{key, status: "failed", stage: "intake"}`. Stop this ticket.
- `mode: "skip"` → result `{key, status: "skipped", title, reason: skipReason, jiraChanged: Boolean(jiraChanged)}`. Stop this ticket.
- Otherwise go on with `intake`.

### Stage 2 — Research (per repo in `intake.repos`, all in parallel)

Prompt for each repo `r`:
```
<head>
Repo: <r.name>
Depth: <r.depth or "full">
Ticket branch: <r.branch or "none">
Focus questions:
- <question 1>
- <question 2>

Read and follow <stage research>.
```
Schema: RESEARCH.

Keep the ones that returned. `missing` = repos whose research failed (tell
the user "`<KEY>`: research failed for ..."). If `intake.repos` was not empty
and **none** returned → result `{key, status: "failed", stage: "research"}`.
Stop this ticket. An empty `intake.repos` is fine (investigation only).

### Stage 3 — Plan

Prompt:
```
<head>
Mode: <intake.mode>
Researched: research\<repo>.md, research\<repo>.md   (or: no repos (investigation only))
Research FAILED for: <missing> - list this under Open questions.   (only this line if missing is not empty)

Read and follow <stage plan-writer>.
```
Schema: PLAN. `null` → result `{key, status: "failed", stage: "plan"}`. Stop
this ticket.

### Stage 4 — Verify, then revise ⇄ recheck (at most 2 rounds)

`<branches>` = `name: branch` for each intake repo that has a branch, joined
with `; `, or `none`. `<issue list>` = the verdict's issues, numbered:
```
1. [major] <claim>
   Finding: <finding>
```

Verify prompt:
```
<head>
Mode: verify
Plan: {{TICKETS_ROOT}}\<KEY>\plan.md
Ticket branches: <branches>

Read and follow <stage verify>.
```
Schema: VERDICT. Call its result `first`; set `latest = first`,
`final = plan`, `rounds = 0`.

While `latest` is not null, `latest.verdict == "revise"` and `rounds < 2`:

1. `rounds += 1`. Revise prompt (schema PLAN):
   ```
   <head>
   Mode: revise
   The verifier found these problems in plan.md:
   <issue list of latest>

   Read and follow <stage plan-writer> (revise mode). Afterwards append " - revised <date>" to the frontmatter `verified:` line.
   ```
   If it returns `null`, stop looping. Otherwise `final = ` its result.
2. Recheck prompt (schema VERDICT); its result becomes the new `latest`:
   ```
   <head>
   Mode: recheck
   Plan: {{TICKETS_ROOT}}\<KEY>\plan.md
   Ticket branches: <branches>
   Earlier findings the revision was meant to fix:
   <issue list of the previous latest>

   Read and follow <stage verify> (recheck mode).
   ```

A revision can introduce new errors, which is why every revise is rechecked.
Whatever is still wrong after two rounds is reported, never hidden.

`unresolved` = the `major` issues in `latest` (none if `latest` is null).

Result for the ticket:
```
{ key, status: "planned", mode: intake.mode, title: intake.title,
  jiraStatus: intake.jiraStatus, kind: intake.kind, summary: intake.summary,
  repos: ["<name> (<depth or full>)", ...],
  oneLine, lines, confidence, openQuestions (or []), nextStep, blockers (or [])   <- all from final
  verdict: first is null ? "not run" : unresolved not empty ? "unresolved" : "pass",
  claimsChecked: first ? first.claimsChecked : 0,
  majorFound: number of major issues in first (0 if null),
  revisionRounds: rounds,
  unresolved: ["<claim> - <finding>", ...],
  recall: intake.recall or [], attachmentProblems: intake.attachmentProblems or [] }
```

A ticket with no result at all is `{key, status: "failed", stage: "unknown"}`.

### Return schemas

Pass these to the subagents verbatim (as JSON Schema).

INTAKE:
```json
{"type":"object","required":["mode","title","summary","repos"],"properties":{
 "mode":{"type":"string","enum":["new","refresh","legacy","skip"]},
 "skipReason":{"type":"string"},
 "jiraChanged":{"type":"boolean","description":"skip mode only: JIRA updated is later than ticket.md jira_updated"},
 "title":{"type":"string"},"jiraStatus":{"type":"string"},
 "kind":{"type":"string","enum":["bug","feature","chore","investigation"]},
 "summary":{"type":"string"},
 "attachmentsReviewed":{"type":"integer"},
 "attachmentProblems":{"type":"array","items":{"type":"string"}},
 "recall":{"type":"array","items":{"type":"string"}},
 "repos":{"type":"array","maxItems":3,"items":{"type":"object","required":["name","depth","why","questions"],"properties":{
   "name":{"type":"string","enum":<REPOS>},
   "depth":{"type":"string","enum":["full","light"],"description":"full = the problem lives here; light = sibling/parity check only"},
   "why":{"type":"string"},"branch":{"type":"string"},
   "questions":{"type":"array","items":{"type":"string"}}}}}}}
```

RESEARCH:
```json
{"type":"object","required":["structuralCause","keyFiles","confidence"],"properties":{
 "structuralCause":{"type":"string"},
 "keyFiles":{"type":"array","items":{"type":"string"}},
 "siblings":{"type":"array","items":{"type":"string"}},
 "openQuestions":{"type":"array","items":{"type":"string"}},
 "confidence":{"type":"string","enum":["high","medium","low"]}}}
```

PLAN:
```json
{"type":"object","required":["oneLine","lines","confidence","nextStep","blockers"],"properties":{
 "oneLine":{"type":"string","description":"The plan's In one line sentence, verbatim - never a summary of your edits"},
 "lines":{"type":"integer","description":"Line count of plan.md excluding frontmatter"},
 "confidence":{"type":"string","enum":["high","medium","low"]},
 "openQuestions":{"type":"array","items":{"type":"string"}},
 "nextStep":{"type":"string","description":"The single next action for the engineer, from the Recommendation - becomes a worklog TODO"},
 "blockers":{"type":"array","description":"Open questions that block something - each becomes a worklog BLOCKER. Empty if none block.","items":{"type":"object","required":["waitingOn","question","blocks"],"properties":{
   "waitingOn":{"type":"string"},"question":{"type":"string"},"blocks":{"type":"string"}}}}}}
```

VERDICT:
```json
{"type":"object","required":["verdict","claimsChecked","issues"],"properties":{
 "verdict":{"type":"string","enum":["pass","revise"]},
 "claimsChecked":{"type":"integer"},
 "issues":{"type":"array","items":{"type":"object","required":["severity","claim","finding"],"properties":{
   "severity":{"type":"string","enum":["major","minor"]},"claim":{"type":"string"},"finding":{"type":"string"}}}}}}
```

## 4. Record the results

For every ticket with `status: planned`:

1. **INDEX.md:** add or replace the ticket's line in `<vault>\INDEX.md`, at the
   top, in the format described in that file. Link to `KEY/plan.md`. Write
   INDEX.md here, once, never from a subagent: parallel agents writing one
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
   The session id is in the `Worklog:` note the SessionStart hook added to
   your context; leave `-SessionId` out if it is not there.

   Per planned ticket, append:
   - one **NOTE**: `Plan written (<confidence> confidence, verify <verdict>): tickets\<KEY>\plan.md`
   - one **TODO**: `<nextStep> - plan: tickets\<KEY>\plan.md`. At checkout,
     open TODOs become tomorrow's `Next:`, so MUST DO shows the real next step
     instead of a stale "investigate"
   - one **BLOCKER** per item in `blockers`: `Waiting on <waitingOn>: <question> (blocks <blocks>)`.
     Standup always surfaces blockers

   Unescape any HTML entities in the subagents' strings (`&gt;` → `>`) before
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
verifier that rubber-stamped, a skipped attachment, a subagent that returned
no JSON), add one dated line to `<vault>\IMPROVEMENTS.md` describing what
actually happened, and a row to its Runs table. Note that the run was on
Copilot CLI. Do not redesign on a single data point.
