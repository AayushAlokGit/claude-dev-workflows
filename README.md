# claude-dev-workflows

Two Claude Code systems for an engineer's working day. Both came out of daily
use on a real product team and were then rewritten to fit any company.

| System | What it does for you | You type |
| --- | --- | --- |
| **Worklog** | Writes the day down while you work, so standup and end-of-day checkout become a paste rather than an effort to remember | `/work-checkpoint` · `/work-checkout` · `/work-standup` · `/work-sync-notion` |
| **Ticket workflow** | Turns a JIRA ticket into a short, **verified** `plan.md` before you write code, then learns from what actually shipped | `/ticket-plan PROJ-1234` · `/ticket-retro PROJ-1234` |

They work alone or together. Installed together, the worklog tells the ticket
workflow *what to work on*, and the ticket workflow tells the worklog *what it
found and what is blocking*.

```
            ┌──────────────────────── WORKLOG ────────────────────────┐
 you work ─►│ hooks + checkpoints ─► session notes ─► /work-checkout  │─► daily log ─► /work-standup (+JIRA)
            │ "note that X" ──────► inbox ─────────┘                  │             └► /work-sync-notion
            └────────────▲──────────────────────────────┬─────────────┘
                         │ NOTE / TODO / BLOCKER         │ "Next:" items pick today's tickets
            ┌────────────┴──────────── TICKETS ──────────▼─────────────┐
            │ /ticket-plan ─► Intake ─► Research (1 agent per repo) ─► │
            │   Plan ─► Verify (skeptic) ─► revise ⇄ recheck (max 2)   │─► plan.md
            │ /ticket-retro ─► plan vs merged PR ─► lessons into _wiki ─► read by the next Intake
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
  file lock. Each session's notes go in its own file, and `/work-checkout`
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
  each lesson into `_wiki/`. The next ticket's intake reads it.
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
| `repos` | Repo folder names under `workRoot`, each with a short role |
| `ticketPrefix`, `tracker.siteUrl`, `tracker.cloudId` | Your JIRA project and site. The cloudId comes from the Atlassian MCP's `getAccessibleAtlassianResources` |
| `github.org` | Used by `/ticket-retro` to find the merged PR |
| `notion.*` | Optional. The "Daily Work Log" database that `/work-sync-notion` writes to |
| `impactTerms` | How your team measures impact, e.g. `customer, revenue or staff-time` |
| `checkpointIntervalMinutes` | How often the `Stop` hook asks for a checkpoint |

Then restart Claude Code, run `/mcp` to log in, and run both self-checks. The
installer prints their commands. Fill in `tickets\_wiki\repos.md` so intake
knows which repo owns what.

Re-running `install.ps1` upgrades the system files. Your `INDEX.md`,
`IMPROVEMENTS.md` and `_wiki\repos.md` are left alone.

## A day with both

| When | What happens |
| --- | --- |
| Morning | A new session opens with yesterday's log already in context. `/work-standup` produces the post, with live JIRA titles and statuses |
| | `/ticket-plan` proposes tickets from yesterday's `Next:` items and your JIRA queue. You pick two, and both are researched in parallel while you do other work |
| ~20 min later | Two `plan.md` files are ready. Blocking questions land in the worklog as BLOCKERs, and the next step lands as a TODO |
| During the day | You implement. The `Stop` hook asks for a checkpoint every hour of real work, and "note that X" goes to the inbox |
| Evening | `/work-checkout` merges every session, settles TODOs, asks what happened outside Claude, and writes `daily\<date>.md`. Optionally, `/work-sync-notion` |
| After merge | `/ticket-retro` records what the plan missed, and the lesson goes into the wiki for next time |

## Repo layout

```
install.ps1, config.example.json
worklog/     DESIGN.md · IMPROVEMENTS.md · lib/ · scripts/ (hooks, append, self-check)
tickets/     DESIGN.md · INDEX.md · IMPROVEMENTS.md · _wiki/ · _system/ (stages, templates, workflow, scripts)
skills/      work-checkpoint · work-checkout · work-standup · work-sync-notion · ticket-plan · ticket-retro
examples/    daily-log.md · plan.md (the quality bar for a plan)
docs/        customizing.md · lessons.md · roadmap.md
```

Start with `worklog/DESIGN.md` and `tickets/DESIGN.md`. Each opens with a
plain-language section, followed by the full rationale and decision log.

## Cost

The worklog costs almost nothing: one extra model turn per checkpoint. The
ticket workflow uses 5–11 agents per ticket, measured at roughly 0.5–0.9M
tokens and 9–24 minutes. Tickets run in parallel, so a batch takes about as
long as its slowest ticket. A ticket with an up-to-date plan is skipped after
intake.

## License

MIT
