# Daily Work Log — Design

## Purpose

Most teams run a standup each morning and some kind of checkout each evening.
Both require recalling what was worked on, which tickets moved, what got stuck,
and what comes next. That recall usually happens from memory, at the moment it
is least reliable — first thing in the morning, across several repos and
several parallel Claude sessions.

This workflow makes the record a by-product of the work instead of an act of
memory. Sessions capture what happened as it happens; a consolidation step turns
the day's captures into one readable log; a further step formats that log into
the standup framework, filling ticket titles and statuses from the tracker.

**The goal is not note-taking. It is that standup becomes a paste,
not a recall exercise.**

Secondary benefits:

- A searchable history of why a change was made, months later
- Bugs recorded in {{IMPACT_TERMS}} language, so they are PM-ready when raised
- Carried-over items become visible instead of quietly slipping week to week

## How the pieces fit together

The sections below describe each component on its own. This one is how they
combine, because the shape of the system is not in any single piece.

The whole thing is one idea: **three streams of writing run all day into
scratch files, one step collapses them into a single record for the date, and
three readers use that record.** Everything else is detail about keeping those
streams from colliding.

```
DURING THE DAY                          ONCE A DAY              AFTER

you: "note that X"  ──► inbox.md ───┐
                                     │
Claude: checkpoints ─┐               ├──► /work-eod ──► daily/<date>.md
                     ├──► session-<id>.md                            │
hooks: facts  ───────┘   (one per session)                           │
                                                                     ├──► SessionStart hook
                                                                     ├──► /work-standup  (+ tracker)
                                                                     └──► /work-sync-notion (→ Notion, optional)
```

### The write path — how things get in

Up to four writers, and they are deliberately not alike. Writer 4 exists only
if the optional ticket workflow is installed; it uses writer 1's script, so it
inherits the file lock.

| # | Writer | Goes to | Fires when |
|---|---|---|---|
| 1 | `worklog-append.ps1`, run by Claude when you say "note that X" | today's `inbox.md` | you ask, any session, any time |
| 2 | **Claude**, following `work-checkpoint` | this session's `session-<id>.md` | you type `/work-checkpoint`, a milestone lands, or the `Stop` gate asks |
| 3 | `worklog-session-facts.ps1` | this session's `session-<id>.md` | `SessionEnd`, `PreCompact` |
| 4 | `/ticket-plan` (optional ticket workflow), via `worklog-append.ps1` | today's `inbox.md` | after a ticket plan is written: one NOTE, one TODO (the plan's next step), one BLOCKER per blocking question; deduplicated against the inbox and latest daily log. See `{{TICKETS_ROOT}}\DESIGN.md` |

The important difference is **what can be relied on**. Writers 1 and 3 are
scripts: given the event, they always run, and they only record what a script
can be certain of — the note you dictated, or the repo, branch and commits.
Writer 2 is the model, and it is the only one that can say *why* a change was
made. That is also the only one that can silently not happen.

That gap is what the `Stop` gate exists to close. It runs after every reply,
exits in milliseconds almost every time, and asks for a checkpoint only once an
interval has passed **and** there is evidence of real work. It is the hinge of
the whole design: it converts the narrative from something hoped for into
something that happens on a cadence. Nothing else in the system can make the
model write.

Writers 1 and 2 also explain the two kinds of file. The inbox is shared by every
session and only ever appended to, so parallel writes are safe behind a lock. A
session file is rewritten in place as a ticket's status changes, which would race
if sessions shared one — so each session owns its own, and they are merged later.
See *Why files are split this way*.

### The collapse — one step, once a day

`/work-eod` is the only place the day's scattered writes become a record.
It reads every `session-*.md` plus `inbox.md`, merges blocks by ticket so three
sessions touching `{{TICKET_PREFIX}}-1234` become one entry, asks you what
happened outside Claude entirely, settles each open TODO as done / carried /
dropped, and writes `daily\<date>.md`. It then appends a watermark to the inbox
marking everything above it as folded in.

From that moment the daily file — not the scratch files — is the day's record.
That is why the `SessionStart` hook prefers it, and why the watermark exists: so
a session opened ten minutes later sees the reconciled version rather than the
draft it superseded.

### The read path — how it comes back out

| Reader | Reads | Produces |
|---|---|---|
| `SessionStart` hook (`worklog-context.ps1`) | today's record — the daily file if checked out, else inbox + last daily file | context printed into every new session, in any repo |
| `/work-standup` | today's and yesterday's daily files, plus the tracker for live titles and statuses | the standup post, ready to paste |
| `/work-sync-notion` | `daily\<date>.md` | a Notion row, keyed by date so re-running updates rather than duplicates |

Only the two skills reach the network, and only when you run them. Nothing in the
capture path makes a network call, so the record is still written when the
tracker or Notion is down.

### Why it holds together

Each component is chosen so a failure stays local. A hook that throws exits
quietly instead of failing your session. A skill that cannot reach the tracker
still has the local log. A session that dies without a checkpoint still leaves
its facts. The system degrades to a worse log — never to a broken session, and
never to a lost day.

## Problem constraints

These shaped the design and are the reason it is not simply "one markdown file".

| Constraint | Consequence |
|---|---|
| Work happens across several repos ({{REPOS}}) | Config must be global; one worklog path shared by all repos |
| Several Claude sessions run at once | Concurrent writes must not lose data |
| Long sessions get compacted, losing early detail | Capture must happen during the session, not only at its end |
| Model instructions are advisory, not guaranteed | A deterministic mechanism (hooks) must underwrite the model-written notes |
| Some work happens outside Claude (meetings, tracker UI, chat) | The log cannot claim to be complete; checkout must ask |
| Output may sync to Notion | Only Notion-representable markdown may be used |

## Layout

Everything lives under one folder, including the scripts.

```
{{WORKLOG_ROOT}}\
  DESIGN.md                  this file
  IMPROVEMENTS.md            running log of friction observed in daily use
  lib\
    hooks-common.ps1         shared hook helpers - scope guard, stdin parsing, config
  scripts\
    worklog-append.ps1       append one line to today's inbox (file-locked)
    worklog-session-facts.ps1  hook: record mechanical facts for a session
    worklog-context.ps1      hook: print today's log into a starting session
    worklog-checkpoint-gate.ps1  hook: ask for a checkpoint when due
    worklog-record.ps1       turn recording on for one session (opt-in)
    worklog-statusline.ps1   status line: recording or not, and the log file
    worklog-selfcheck.ps1    verify the whole system is wired up (read-only)
  .state\
    recording-<session>        marker: this session is recorded
    checkpoint-<session>.json  last checkpoint time and commit, per session
                               (both removed after 14 days untouched)
  2026-01-15\
    inbox.md                 ad-hoc notes + TODOs, shared, append-only
    session-<id>.md          per-session ticket notes and facts
  daily\
    2026-01-15.md            consolidated day, produced by /work-eod
```

Scripts resolve the worklog root from their own location (`$PSScriptRoot`), so
the folder can be moved without editing paths. They contain no placeholders;
the one tunable (`checkpointIntervalMinutes`) is read at runtime from
`{{WORK_ROOT}}\workflows.config.json`, with a default of 60 if the file is
missing or unreadable.

### Shared helpers

`lib\hooks-common.ps1` holds what every hook needs, so it is written once
rather than copied into each script:

| Function | Purpose |
|---|---|
| `Test-WorkScope` | True only at or under `{{WORK_ROOT}}`, or `{{REPOS_ROOT}}` when `reposRoot` is set. Compares whole path segments, so a sibling like `acme-archive` next to `acme` does not wrongly match a bare prefix |
| `Read-HookInput` | Parses the hook's stdin JSON, returning `$null` rather than throwing — a hook must never fail the session it is attached to |
| `Get-WorkRoot` / `Get-WorklogRoot` | Paths derived from the library's own location (work root = parent of the worklog folder) |
| `Get-SessionShortId` | Filename-safe short session id (first 8 characters) |
| `Get-WorkflowsConfig` | Reads `workflows.config.json`; returns `$null` if missing or invalid, so every caller has a default |

Any future hook should dot-source this and use `Test-WorkScope` first. Hooks
are registered in user settings and therefore fire for every project on the
machine; the guard is not optional.

### Why files are split this way

Split by **how they are written**, not by what they contain:

- **Append-only** (inbox) — safe to share across sessions behind an exclusive
  file lock, because each write only adds to the end. The file itself is
  created with an atomic create-if-absent, so two sessions writing the day's
  first line cannot truncate each other.
- **Read-modify-write** (session notes) — a ticket block is rewritten as its
  status changes during the day. Two sessions doing that to one file would race,
  so each session owns its own file and they are merged at checkout.

Verified: five concurrent writers, five lines, none lost — both into an
existing inbox and into a day with no inbox yet.

## Components

### Capture — hooks

Hooks are commands the harness runs automatically. They are what make the record
reliable rather than dependent on the model remembering.

| Event | Script | Purpose |
|---|---|---|
| `SessionStart` | `worklog-context.ps1` | Prints the day's current record into the new session, so every session in every repo opens knowing the day. Before checkout that is today's inbox plus the last consolidated log; after checkout it is today's consolidated log plus only the notes captured since. Also prints the session's short id. First, for every in-scope session (recorded or not), it adds the user's shared session context: `contextFile` from `workflows.config.json`, else `{{WORK_ROOT}}\session-context.md` if present (first 150 lines) |
| `SessionEnd` | `worklog-session-facts.ps1` | Records repo, branch, commits, uncommitted file count |
| `PreCompact` | `worklog-session-facts.ps1` | Same, run before the conversation is summarised, so early work is not lost |
| `Stop` | `worklog-checkpoint-gate.ps1` | After every reply, but almost always exits silently. Asks for a checkpoint only when the interval has passed AND work has happened |

The `Stop` gate is the one hook that costs anything, because firing it triggers
an extra model turn. It is therefore gated twice — on elapsed time and on
evidence of work (new commits or uncommitted changes) — and keeps per-session
state in `.state\checkpoint-<session>.json` so parallel sessions never race and
a restart does not reset the clock. It checks `stop_hook_active` first and exits,
which is what stops it recursing into itself. When there is no evidence of work
it deliberately does *not* reset the timer, so the checkpoint fires as soon as
work appears rather than waiting another full interval. Outside a git repo there
is no evidence to read, so time alone decides. The interval is
`checkpointIntervalMinutes` in `workflows.config.json` (default 60); treat its
value as an open question and record how it feels in `IMPROVEMENTS.md`.

Hooks record only what a script can be certain of. They never interpret.

**Recording is opt-in, per session.** A session in scope is recorded only once
its marker `.state\recording-<session>` exists. `worklog-record.ps1` creates
the marker when the user says "record this session", and `/work-checkpoint`
does the same. Until then:
- `SessionEnd`, `PreCompact` and `Stop` do nothing
- `SessionStart` loads no log and only tells the user how to start
- the status line (`worklog-statusline.ps1`) shows a bold **NOT RECORDING**
  banner with that instruction for the whole session

Once the session is recording, the status line shows **RECORDING** and the
session's log file, and `SessionStart` does the same for a resumed session,
which keeps its id and so its marker. This lets the work root be broad (even
the Desktop) without logging every quick, unrelated session.

They are registered in **user settings** (`~\.claude\settings.json`) by
`install.ps1 -RegisterHooks`, because Claude Code reads `.claude\settings.json`
from the session's primary working directory and does not walk up parent
directories — a config at `{{WORK_ROOT}}` would silently miss any session
started inside one of the repos. Each script therefore carries its own scope
guard and exits immediately unless the session's working directory is at or
under `{{WORK_ROOT}}`.

### Capture — ad-hoc, on request

Any session, at any time:

> "note that we need to check the nightly import handles the new CSV format"

appends to today's inbox via `worklog-append.ps1`, and the written line is echoed
back so a silent failure is impossible. Types: `TODO` (gets a checkbox), `NOTE`,
`DISCOVERED`, `BLOCKER`. Ticket is inferred from context where possible.

Before appending, the inbox is re-read from disk — a note added by another
session an hour ago would otherwise be invisible.

### Note schema

One block per ticket, updated in place, not a stream of events.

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
- **Evidence:** PR #123 · `useProfileForm.ts:88`
- **Blocked by:** —
```

**Two audiences.** State, Did, Impact, Next and Blocked by are copied into posts
PMs read, so they are plain language. Code detail lives in Tech and Evidence,
which stay in the log and never reach the posts. Without this split, Did ends up
carrying code detail and standup copies it straight through.

| Field | Feeds |
|---|---|
| Ticket ID | The key everything merges on; standup is ticket-first |
| State | The status chip in the standup post |
| Did | "Done this week" lines — plain-language outcomes, not activity |
| **Next** | Tomorrow's MUST DO. The load-bearing field |
| Impact | {{IMPACT_TERMS}} framing, so bugs are PM-ready |
| Tech | Engineering detail (root cause in code terms). Log only, never posted |
| Evidence | Links, and the basis of any tracker comment. Includes `plan: <ticket vault>\<KEY>\plan.md` when the ticket has a plan (optional ticket workflow), so the ticket retro can line up plan, notes and PR |
| Blocked by | Who, and the decision needed from them. The thing standup exists to surface |

Plus three non-ticket buckets: `No ticket` (reviews, ad-hoc investigation),
`Discovered` (things tripped over), `Carried over` (promised and not done).

Deliberately excluded: transcripts, file-by-file diff narration, dead ends that
were not themselves findings. Target is a ticket block readable in ten seconds.

See `examples/daily-log.md` in the template repo for a full consolidated day.

### Skills

| Skill | Network | Does |
|---|---|---|
| `/work-checkpoint` | none | Force a note now — before switching tickets, after a PR |
| `/work-eod` | none | Merge the day's session files into `daily\<date>.md`, reconcile open TODOs, ask what happened outside sessions |
| `/work-standup` | tracker | Read yesterday + today, emit the standup framework with real titles and statuses |
| `/work-sync-notion` | Notion | If `daily\<date>.md` exists, push it to Notion. If not, do nothing and say so. Optional |

Checkout and sync are deliberately independent. Checkout is local and must work
offline; syncing is on demand and never a precondition for the day's log being
complete.

Sync is keyed by date, so re-running updates the same row rather than creating
duplicates, and can backfill an earlier day.

Skill definitions live in `~\.claude\skills\` because Claude Code only discovers
them there, and are prefixed `work-` so they are obviously part of this
system. That is the one thing not under this folder, and it is a harness
requirement rather than a choice.

### Integrations

- **Atlassian MCP** (`https://mcp.atlassian.com/v2/mcp`) — OAuth, acts as the
  signed-in user with their exact permissions. Site cloudId
  `{{TRACKER_CLOUD_ID}}`. Used read-only for ticket titles and statuses. Writes
  (comments, transitions) are drafted for approval and never posted
  automatically, because they appear under the user's own name.
- **Notion MCP** (`https://mcp.notion.com/mcp`) — optional. OAuth. Used only by
  `/work-sync-notion`, writing to a **Daily Work Log** database with
  properties `Name` (title), `Date` (date), `Tickets` (text), `Blockers` (text).

Neither is called from a hook. Network calls on every session make everything
slow and introduce a failure mode in the capture path, which must stay local.

Notion write tools need explicit permission rules, since MCP rules cannot be
scoped to one page or database — allowing `mcp__notion__notion-update-page` and
`notion-create-pages` in user settings grants write access to the whole
workspace, not just this database. Decide that knowingly.

## Notion-safe markdown

Notion stores blocks, not markdown, so only constructs that survive conversion
are used — in every worklog file, whether or not you sync, so turning sync on
later needs no rewrite:

| Used | Avoided |
|---|---|
| `##` / `###` headings | `####` and deeper (Notion has three levels) |
| Bullets, nested bullets | Callouts, toggles, columns |
| `- [ ]` checkboxes → real tickable boxes | Tables holding formatted content |
| Bold, inline code, links | Front matter |
| Fenced code blocks, `---` dividers | |

## Verifying it works

Nothing here should depend on remembering that it works. Run:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "{{WORKLOG_ROOT}}\scripts\worklog-selfcheck.ps1"
```

It checks the scripts, the shared library, the config file, all four hooks
(including that each points at *this* worklog's script and that it exists), all
four skills (and that the installer replaced their placeholders), the MCP
servers (Atlassian required; Notion reported as optional), and that the
worklog is writable — then reports today's state. Read-only.

It checks that MCP servers are **configured**, which is not the same as
**authenticated**; `/mcp` confirms the login. Servers added as claude.ai
connectors do not appear in `~\.claude.json`, so `/mcp` is the authority there.

The signal that needs no command: when a session starts at or under
`{{WORK_ROOT}}`, the `SessionStart` hook prints the day's current record (once
there is one). If that does not appear, the hooks are not loaded — usually
because Claude Code has not been restarted since they were registered.

## Known limitations

- **Only sees work done inside Claude sessions.** Meetings, tracker grooming,
  chat debugging are invisible. `/work-eod` therefore ends by asking what
  happened outside sessions rather than implying the log is complete.
- **A session open since morning holds a stale view of the inbox.** Mitigated by
  re-reading from disk before every append.
- **Ticket inference is best-effort**, from branch name and context. Untagged
  notes are filed rather than blocking to ask.
- **`PreCompact` cannot ask for a checkpoint** — only `Stop`/`SubagentStop` can
  return a continuation prompt — so compaction captures facts only. The `Stop`
  gate's cadence is what keeps the narrative from being lost.
- **Work after the last checkpoint can be lost.** A session that ends between
  checkpoints keeps only its facts (repo, branch, commits). A shorter interval
  narrows the gap at the cost of more interruptions.
- **Windows PowerShell only.** The scripts target Windows PowerShell 5.1; the
  design ports, the scripts do not.

## GitHub Copilot CLI

The same worklog also serves GitHub Copilot CLI (tested on 1.0.118), installed
with `install.ps1 -Target copilot|both`. Both tools write to one worklog, so a
day can mix Claude and Copilot sessions and `/work-eod` merges them the same way.

**Shared:** every script in `scripts\` and `lib\`, the on-disk layout, the
opt-in recording marker, the note schema and the skills (except
`work-checkpoint`, below).

**Different:**
- *Registration.* Copilot does not read `~\.claude`. Hooks go in
  `~\.copilot\hooks\worklog.json` (`{"version":1,"hooks":{...}}`, one
  `powershell` command per event). They are registered under Claude's event
  names, so Copilot sends Claude's field names (`session_id`, `cwd`,
  `hook_event_name`, `stop_hook_active`). The status line goes in
  `~\.copilot\settings.json`, and only if none is set. Skills go in
  `~\.copilot\skills\`.
- *Payload.* `lib\hooks-common.ps1` reads `session_id` or `sessionId`, and
  `cwd` or `workspace.current_dir`, so the scripts tolerate either harness.
- *Output.* Inside a Copilot hook `COPILOT_CLI=1` is set, and the scripts
  answer in the shape Copilot reads. `SessionStart` emits **top-level**
  `{"systemMessage","additionalContext"}`. Copilot ignores
  `hookSpecificOutput.additionalContext` and plain stdout. `Stop` emits
  `{"decision":"block","reason":…}`. Copilot ignores
  `hookSpecificOutput.continueWorking`. Both were verified on 1.0.118.
  Claude's output is unchanged.
- *Session id.* Claude exposes it through the scratchpad path, and Copilot
  does not. The context hook therefore prints the full session id, and
  `copilot\skills\work-checkpoint` reads it from the `SessionStart` note or
  the `Stop` reason.
- *Instructions.* A marked block in `~\.copilot\copilot-instructions.md`
  (between `<!-- claude-dev-workflows:begin/end -->`) tells Copilot how to
  handle "record this session" and "note that X", where the worklog lives, and
  that Atlassian is read-only. `install.ps1` rewrites only that block.

**Unverified:** the status line's stdin field names (the script falls back to
the current folder, and prints nothing without a session id). Whether
`SessionEnd` and `PreCompact` fire under those names in Copilot. If they do
not, only the facts capture is lost; checkpoints come from `Stop`.

Check the wiring with `worklog-selfcheck.ps1 -Target copilot` (or `both`).

## Decision log

- **Hooks over memory rules** — memory is advisory; the capture path must not
  depend on the model choosing to comply.
- **Global config, one worklog path** — the per-project memory directory is keyed
  by working directory, so per-project rules would fragment across the repos.
- **Markdown as source of truth, Notion as a destination** — files are greppable,
  need no auth, and cannot fail mid-write because a service is down.
- **Checkout and sync separated** — a network dependency inside checkout would
  mean a Notion outage blocks the day's log from being written.
- **Per-session files rather than one shared file** — read-modify-write on a
  shared file loses data under parallel sessions.
- **The consolidated log outranks the inbox once it exists** — the inbox is a
  draft, the log is the reconciled record. Showing both to a session started
  later the same day surfaces TODOs the checkout already dropped. Checkout
  appends a `<!-- consolidated HH:mm -->` watermark so the cut is stated at the
  source rather than guessed by every reader. The last watermark wins.
- **Two audiences in one block** — plain fields for PMs, Tech/Evidence for
  engineers. Posts never copy Tech or Evidence, so nobody rewrites standup by hand.
- **Checkpoint interval starts at 60 minutes** — 120 left too much of a day
  unrecorded. It is config, not code, because the right value is empirical.
- **No salvage script for compaction** — one was built and cut as
  overengineering. Revisit only if a day's work is actually lost that way.
- **Recording opt-in per session, with a status line** — with a broad work
  root, recording every session filled checkout with noise, interrupted
  unrelated sessions with checkpoint requests and loaded the log into each
  one. Disk use was never the problem; it is a few KB a day. A hook cannot ask
  a question, so the choice is shown as a notice instead (asking at every
  session start was rejected as nagging). The notice lives in the status line
  so it stays visible for the whole session.
- **Scripts read config at runtime; only docs and skills use placeholders** —
  scripts derive every path from their own location, so the installer never
  has to rewrite code.
