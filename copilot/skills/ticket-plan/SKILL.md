---
name: ticket-plan
description: Research tracker tickets in parallel and write a verified plan.md for each into the tickets vault. With ticket keys as arguments, plans those; with none, proposes today's tickets from the worklog and the tracker and asks which to run. Use when the user types /ticket-plan, or asks to plan, research or triage today's tickets.
---

# Plan tickets (GitHub Copilot CLI)

Turn tracker tickets into reviewed plans: ticket and attachments, then
research across the relevant repos, then `plan.md`, then a skeptical
verification pass. The heavy lifting runs in **subagents**, one pipeline per
ticket, all tickets in parallel. You are the orchestrator.

This is the Copilot variant of the skill. The Claude Code skill
(`skills\ticket-plan\SKILL.md`, step 3) runs the same phases with the same
stage files and result blocks (`{{TICKETS_ROOT}}\_system\results.md`); it is
the reference. If the two ever disagree, the Claude skill wins.

Arguments: `$ARGUMENTS`

Vault: `{{TICKETS_ROOT}}` (below: `<vault>`). Read `<vault>\DESIGN.md` before
changing anything in this system.

**This skill plans. It never implements, and never writes to the tracker.**

## 1. Decide which tickets

**Arguments given** (`<KEY> <KEY2>`): use them. Go to step 2.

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
`KEY · title · status · source (worklog/tracker/both) · plan (none / planned <date>)`.

Then ask in plain text which to run (numbers or keys), and **wait for the
answer** before going on. A ticket that already has a plan is re-planned
(`refresh`): its plan is backed up to `plan.prev.md` first, and the new plan
keeps the user's hand edits. Say so for those tickets.

## 2. Check the tracker, then sync the research trees (once)

First confirm the tracker MCP answers: one `getJiraIssue` on the first chosen
key. If it fails or times out, stop and ask the user to check the `atlassian`
server with `/mcp` — otherwise every gather fails.

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<vault>\_system\scripts\ticket-research-trees.ps1"
```

This fetches every git repo under `{{REPOS_ROOT}}` (or only those in `repos`
in `{{WORK_ROOT}}\workflows.config.json`, if that list is set) and points
`{{RESEARCH_ROOT}}\<repo>` at `origin/main`. Its last line is `REPOS: [...]`,
the repos research can use: put it in the analyse prompt in step 3. It runs once here, not per
ticket, because parallel agents would otherwise fetch the same repo
concurrently. If a repo prints `FAILED`, tell the user and continue. Research
on that repo will read a stale tree, so say so.

## 3. Run the phases with subagents

Say roughly what it will cost before starting: per ticket, gather, the digest
agents it decides on (none to a few), analyse, one research per repo (usually
1–3), plan, verify, up to two revise+recheck pairs, plus any helpers those
agents start themselves. Earlier runs took about 0.5–0.9M tokens and 10–25
minutes per ticket.

You run the phases yourself: every phase is one **subagent** (your task /
subagent tool, general-purpose agent type), started with a fresh context and
the exact prompt below. You do none of the phase work yourself: do not read the tickets, the
code or the stage files on an agent's behalf, and do not edit `plan.md`.

### How to start an agent

General-purpose agent type, in the background where your tools allow, and
the prompt given below for its phase. End **every** prompt with these lines, `<phase>`
being gather, digest, analyse, research, plan or verify:

```
If your tools let you start helper agents, you may use them for any part of
the work too big for your own context; give each a precise task and name each
helper in your output files.
End your final reply with the "<phase>" result block from
<vault>\_system\results.md, and nothing after it.
```

Read the result from that block. If the agent failed, or the block is
missing, the agent **failed** (`null` below). Never fill a result in
yourself.

**Parallel:** start independent agents in the same turn: every ticket's gather
at once; then each ticket's digests together; each ticket's research agents
together. A ticket moves on as soon as its own agents are back; it does not
wait for other tickets. If your tools can only run one subagent at a time, run them in this order
anyway; the results are the same, only slower.

`<head>` below is: `Ticket <KEY>. Today is <date>. Ticket folder: <vault>\<KEY>\`
and `<stage X>` is `<vault>\_system\stages\X.md`.

**Phase reports:** when a phase ends, tell the user one short line per ticket
and keep it for step 5:
`<KEY> gather: <mode>, <n> sources, <n> digest agents[, <n> not assigned]` ·
`<KEY> digest: <done>/<n> done, <all sources covered | n gaps>` ·
`<KEY> analyse: <kind>, <n> repos (<name> <depth>, ...), <n> recall hits` ·
`<KEY> research: <done>/<n> done (<repo> <confidence>, ...)` ·
`<KEY> plan: <lines> lines, <confidence> confidence, <n> blockers` ·
`<KEY> verify: <verdict>, <claims> claims, <n> majors found[, <n> revision rounds]`

### Context gathering

**Gather.** Prompt: `<head>` / `Read and follow <stage gather>.` Result
block `gather`. `null` → ticket failed at `gather`. Then check in code that
every file in the ticket folder got an owner in gather's log:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<vault>\_system\scripts\ticket-check-sources.ps1" -Ticket "<vault>\<KEY>"
```

`problems` = gather's `problems` plus every line the check printed other than
`OK: ...`.

**Digest**, one agent per line in gather's `agents`, all at once. Prompt:

```
<head>
Digest id: <id>
Sources:
- <each source>
Analyse every source completely, not only what bears on the ticket.
Focus, for the "For this ticket" section only: <focus>

Read and follow <stage digest>.
```

Result block `digest`. A `null` digest is started once more; still `null` →
add `digest <id> failed twice: <sources> not analysed` to `problems`. Add each
of its gaps as `digest <id>: <gap>`. Log lines: `` `<id>`: <report> `` (or
`failed twice`). Digest files: `research\digests\gather.md` if it exists,
plus `research\digests\<id>.md` per digest that returned.

**Analyse.** Prompt:

```
<head>
Mode: <mode>
Related tickets:
- <each of related, or none>
Digest files:
- <each, or none (no sources)>
Digest log lines:
- <each, or none>
Coverage problems:
- <each of problems, or none>
Available repos: <REPOS from step 2, comma-separated>.

Read and follow <stage analyse>.
```

Result block `analyse`. `null` → ticket failed at `analyse`. A repo name not in
REPOS counts as a problem: report it and drop that repo.

### Research, one agent per repo in `repos`, all at once

```
<head>
Repo: <name>
Depth: <depth>
Ticket branch: <branch or none>
Focus questions:
- <each question>

Read and follow <stage research>.
```

Result block `research`. `missing` = repos whose agent returned `null`. If `repos`
was not empty and none returned → ticket failed at `research`.

### Plan

```
<head>
Mode: <mode>
Researched: research\<repo>.md, ...   (or: no repos (investigation only))
Research FAILED for: <missing> - list this under Open questions.   (only if missing)
Sources NOT fully covered (see research\context.md, Coverage) - list this under Open questions:   (only if problems)
- <each of problems>

Read and follow <stage plan-writer>.
```

Result block `plan`. `null` → ticket failed at `plan`. Otherwise `final` = it.

### Verify, then revise ⇄ recheck (at most 2 rounds)

`<branches>` = `name: branch` for each repo with a branch, joined by `; `, or
`none`. `<issues>` = the verdict's issues numbered as
`1. [major] <claim>` / `   Finding: <finding>`.

1. Verify (result block `verify`): `<head>` / `Mode: verify` /
   `Plan: <vault>\<KEY>\plan.md` / `Ticket branches: <branches>` /
   `Read and follow <stage verify>.` Call it `first`; `latest = first`.
2. While `latest` is `revise` and fewer than 2 rounds ran:
   - Revise (result block `plan`): `<head>` / `Mode: revise` /
     `The verifier found these problems in plan.md:` / `<issues of latest>` /
     ``Read and follow <stage plan-writer> (revise mode). Afterwards append " - revised <date>" to the frontmatter `verified:` line.``
     `null` → stop looping; otherwise `final` = it.
   - Recheck (result block `verify`), which becomes the new `latest`: `<head>` /
     `Mode: recheck` / `Plan: ...` / `Ticket branches: <branches>` /
     `Earlier findings the revision was meant to fix:` / `<issues of the previous latest>` /
     `Read and follow <stage verify> (recheck mode).`

A fix can introduce a new error, which is why every revision is rechecked.
`unresolved` = the `major` issues in `latest`. Verdict: `not run` if `first`
is `null`, `unresolved` if any remain, else `pass`.

**Result per ticket**, used in steps 4–5: `status: planned` with mode, title,
jiraStatus, kind, summary, repos (`<name> (<depth>)`), and from `final`:
oneLine, lines, confidence, openQuestions, nextStep, blockers; plus verdict,
claimsChecked and majorFound (from `first`), revisionRounds, unresolved
(`<claim> - <finding>`), recall, `attachmentProblems` = `problems`, and the
ticket's phase-report lines. A ticket that failed is `status: failed` with
its stage.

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

## 5. Report

A table: `KEY · mode · one line · confidence · verify (claims checked · majors found · revision rounds · pass/unresolved) · open questions`.
Under it, one line per ticket linking its `plan.md`, then that ticket's
`reports` (one short line per phase) as they are. Then, clearly separated,
in this order:
- **unresolved** issues: majors that survived two revision rounds, listed in
  full. The plan is not trustworthy on those points until the user looks at
  them. Put this first.
- tickets that **failed**, and at which stage
- `attachmentProblems`: sources not fully covered (for example a recording
  a digest agent could not finish)
- recall hits worth the user's attention (a past ticket in the same area)

Finish with the reminder that the plans are for review. Implementation
follows the usual rules (explain before editing, structural fix), one ticket
at a time.

## 6. Watch the system

If something went wrong or was awkward (a bad repo choice, a plan too long, a
verifier that rubber-stamped, a skipped attachment, a subagent that returned
no result block), add one dated line to `<vault>\IMPROVEMENTS.md` describing what
actually happened, and a row to its Runs table. Note that the run was on
Copilot CLI. Do not redesign on a single data point.
