# claude-dev-workflows

Two Claude Code systems for an engineer's working day. Both came out of daily
use on a real product team and were then rewritten to fit any company.

| System | What it does for you | You type |
| --- | --- | --- |
| **Worklog** | Writes the day down while you work, so standup becomes a paste rather than an effort to remember | `/work-checkpoint` · `/work-eod` · `/work-standup` · `/work-sync-notion` |
| **Ticket workflow** | Turns a JIRA ticket into a short, **verified** `plan.md` before you write code, then learns from what actually shipped | `/ticket-plan PROJ-1234` · `/ticket-retro PROJ-1234` |

They work alone or together. Installed together, the worklog tells the ticket
workflow *what to work on*, and the ticket workflow tells the worklog *what it
found and what is blocking*.

```
            ┌──────────────────────── WORKLOG ────────────────────────┐
 you work ─►│ hooks + checkpoints ─► session notes ─► /work-eod  │─► daily log ─► /work-standup (+JIRA)
            │ "note that X" ──────► inbox ─────────┘                  │             └► /work-sync-notion
            └────────────▲──────────────────────────────┬─────────────┘
                         │ NOTE / TODO / BLOCKER         │ "Next:" items pick today's tickets
            ┌────────────┴──────────── TICKETS ──────────▼─────────────┐
            │ /ticket-plan ─► Gather ─► Digest ─► Analyse ─► Research  │
            │   Plan ─► Verify (skeptic) ─► revise ⇄ recheck (max 2)   │─► plan.md
            │ /ticket-retro ─► plan vs merged PR ─► lessons into _wiki ─► read by the next Analyse
            └──────────────────────────────────────────────────────────┘
```

## Why it works

**Worklog**
- **Hooks, not good intentions.** Claude Code hooks record facts (repo, branch,
  commits) at session end and before compaction. A `Stop` hook asks for a
  narrative checkpoint every ~60 min, and only when work has actually happened.
  Capturing notes doesn't depend on anyone remembering.
- **Opt-in per session.** Nothing is recorded until you say "record this
  session" (or run `/work-checkpoint`). A status line always shows whether the
  session is being recorded, and if so, its log file.
- **Safe with parallel sessions.** The shared inbox is append-only behind a
  file lock. Each session's notes go in its own file, and `/work-eod`
  merges them by ticket.
- **Two audiences.** `State / Did / Impact / Next / Blocked by` are plain
  language a PM can read. `Tech / Evidence` hold the code detail and never
  reach the posts.
- **Local first.** Nothing in the capture path calls the network. JIRA and
  Notion are touched only by the skills you run.

**Ticket workflow**
- **Evidence, not confidence.** Every claim cites `repo:path:line`. Every
  claim about runtime behaviour is labelled `[confirmed]`, `[inferred]` or
  `[tests only]`. A recommendation that rests on `[inferred]` can't be rated
  high confidence.
- **A second pair of eyes.** A separate verifier agent hunts for what is wrong,
  checking citations, siblings, acceptance criteria, invented detail and scope
  creep. Revise ⇄ recheck runs at most twice. Anything still disputed is shown
  to you, never smoothed over.
- **Proportionate.** The fix removes what made *this* bug possible. Bigger
  ideas become a sized "option B", never plan steps.
- **It learns.** `/ticket-retro` compares the plan with the merged PR and folds
  each lesson into `_wiki/`. The next ticket's analyse step reads it.
- **Safe by default.** Read-only toward JIRA and the database (`SELECT` only).
  It never posts under your name, never implements, and never deletes
  existing files.

## Install

Requirements: [Claude Code](https://claude.com/claude-code), Windows PowerShell
5.1+ (see [Other platforms](docs/customizing.md#other-platforms)), git. For
the ticket workflow you also need the Atlassian MCP server, `gh` (for retros),
`ffmpeg` (to turn video attachments into frames) and Claude Code's Workflow
tool. Notion is optional.

```powershell
git clone https://github.com/AayushAlokGit/claude-dev-workflows
cd claude-dev-workflows
copy config.example.json my-config.json     # fill it in, see below
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Config my-config.json -RegisterHooks
```

| Config key | What it is |
| --- | --- |
| `workRoot` | The folder that holds your repos. `worklog\` and `tickets\` are created here, and hooks only fire for sessions under it. In JSON, double the backslashes: `C:\\work\\acme` |
| `reposRoot` | Optional. Where the repos are, if not in `workRoot` (e.g. keep `worklog` and `tickets` in a synced folder and clone repos to `C:\\repos`). Hooks also fire for sessions under it, and the research trees go in `<reposRoot>\.research` |
| `repos` | Optional. Repo folder names under `reposRoot` (or `workRoot`), each with a short role, to limit the ticket workflow to those. Leave it out and every git repo found there is used, so a newly cloned repo is picked up with no config change |
| `tracker.siteUrl`, `tracker.cloudId` | Your JIRA site (any project key works). The cloudId comes from the Atlassian MCP's `getAccessibleAtlassianResources` |
| `github.org` | Used by `/ticket-retro` to find the merged PR |
| `notion.*` | Optional. The "Daily Work Log" database that `/work-sync-notion` writes to |
| `impactTerms` | How your team measures impact, e.g. `customer, revenue or staff-time` |
| `checkpointIntervalMinutes` | How often the `Stop` hook asks for a checkpoint |
| `contextFile` | Optional. A Markdown file of your own that the `SessionStart` hook adds to every session under `workRoot` or `reposRoot` (first 150 lines), e.g. which knowledge bases and tool repos to use. Relative paths are under `workRoot`. Default: `<workRoot>\session-context.md`, if it exists |
| `knowledgeBase` | Optional. A knowledge base of your own that `/ticket-retro` feeds: platform lessons are proposed as items to add to it instead of `_wiki\<concept>.md`. `addItemScript` = script that queues an item (`-Text -Evidence -Ticket -From retro [-Affects]`); `addItemInstructions` = optional text to follow instead of calling the script directly; `name` = how to refer to it |

Then restart Claude Code, run `/mcp` to log in, and run both self-checks. The
installer prints their commands. Fill in `tickets\_wiki\repos.md` so the analyse step
knows which repo owns what.

Re-running `install.ps1` upgrades the system files. Your `INDEX.md`,
`IMPROVEMENTS.md` and `_wiki\repos.md` are left alone.

## GitHub Copilot CLI

Both systems also run in [GitHub Copilot CLI](https://github.com/github/copilot-cli)
(tested on 1.0.118). Install for it, or for both, with `-Target`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Config my-config.json -Target both -RegisterHooks
```

`-Target` defaults to `claude`, which behaves exactly as before.

**Shared.** The worklog and ticket vault on disk, every hook script, the
stage files, the self-checks and all skills except two. One worklog serves
both tools, so a day can mix Claude and Copilot sessions.

**Different for Copilot.**
- Skills go to `~\.copilot\skills\`. Hooks go to `~\.copilot\hooks\worklog.json`,
  under Claude event names so Copilot sends Claude's payload fields. The
  status line goes in `~\.copilot\settings.json` (only if you have none). A
  marked block in `~\.copilot\copilot-instructions.md` explains "record this
  session", "note that X" and read-only Atlassian use.
- `copilot\skills\` holds Copilot variants. `ticket-plan` runs the same
  pipeline as `ticket-plans.js` (gather → digest → analyse → research → plan → verify → revise ⇄
  recheck) with Copilot subagents instead of the Workflow tool, and asks in
  plain text instead of AskUserQuestion. `work-checkpoint` takes the session
  id from hook output, since Copilot has no scratchpad path.
- The hooks detect Copilot (`COPILOT_CLI=1`) and answer in the shape it
  reads. For `SessionStart` that is top-level `additionalContext`, and for
  `Stop` it is `{"decision":"block","reason":…}`. Both are verified.

**Not verified yet.** The status line's stdin fields (the script accepts
either naming and falls back to the current folder). `SessionEnd` and
`PreCompact` firing under those names. Parallel subagents in `ticket-plan`
(if they run one at a time, the plans still come out right, just slower).

Self-checks take the same switch: `worklog-selfcheck.ps1 -Target copilot`
(or `both`).

## A day with both

| When | What happens |
| --- | --- |
| Morning | A new session opens with yesterday's log already in context. `/work-standup` produces the post, with live JIRA titles and statuses |
| | `/ticket-plan` proposes tickets from yesterday's `Next:` items and your JIRA queue. You pick two, and both are researched in parallel while you do other work |
| ~20 min later | Two `plan.md` files are ready. Blocking questions land in the worklog as BLOCKERs, and the next step lands as a TODO |
| During the day | You implement. The `Stop` hook asks for a checkpoint every hour of real work, and "note that X" goes to the inbox |
| Evening | `/work-eod` merges every session, settles TODOs, asks what happened outside Claude, and writes `daily\<date>.md`. Optionally, `/work-sync-notion` |
| After merge | `/ticket-retro` records what the plan missed, and the lesson goes into the wiki for next time |

## Repo layout

```
install.ps1, config.example.json
copilot/     skills/ - Copilot CLI variants (ticket-plan, work-checkpoint) that replace the shared ones
worklog/     DESIGN.md · IMPROVEMENTS.md · lib/ · scripts/ (hooks, append, self-check)
tickets/     DESIGN.md · INDEX.md · IMPROVEMENTS.md · _wiki/ · _system/ (stages, templates, workflow, scripts)
skills/      work-checkpoint · work-eod · work-standup · work-sync-notion · ticket-plan · ticket-retro
examples/    daily-log.md · plan.md (the quality bar for a plan)
docs/        customizing.md · lessons.md · roadmap.md
```

Start with `worklog/DESIGN.md` and `tickets/DESIGN.md`. Each opens with a
plain-language section, followed by the full rationale and decision log.

## Cost

The worklog costs almost nothing: one extra model turn per checkpoint. The
ticket workflow, before the digest step, was measured at roughly 0.5–0.9M
tokens and 9–24 minutes per ticket; digest agents add to that in proportion
to the ticket's sources. Tickets run in parallel, so a batch takes about as
long as its slowest ticket.

## License

MIT
