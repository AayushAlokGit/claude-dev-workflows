# Ticket Workflow — Design

## What it is

A workflow that researches tracker tickets (JIRA by default) and writes a
**checked plan** for each one before any code is touched. Several tickets run
at once, and each ticket's research runs across the relevant repos at once.

It does two jobs:
1. **Plans** — every ticket starts from a `plan.md` whose claims have been
   checked against the code.
2. **Memory** — this folder keeps what each ticket taught, so the next ticket
   starts smarter. It is shaped to grow into a "second brain" (Karpathy's
   LLM-wiki pattern: raw sources, compiled wiki pages, and rules for
   maintaining them).

It never implements, and never writes to the tracker.

## How the system works (plain version)

**The job:** turn a ticket into a short plan you can trust, and remember what
each ticket taught.

**The parts, and what each one is responsible for:**

| Part | Think of it as | Responsible for |
| --- | --- | --- |
| `/ticket-plan` | the **front desk** (the command you type) | picking tickets, starting the work, filing the results |
| `/ticket-plan` step 3 | the **conductor** | starting each phase's agents (Agent tool) in the right order, tickets and repos in parallel; every agent may start helpers of its own |
| **Gather** agent | the **collector** | fetching the ticket, listing every source file, deciding from type and size which ones get an agent of their own |
| **Digest** agents | the **readers**, as many as gather decides | covering their sources completely, by whatever method they choose |
| **Analyse** agent | the **briefer** | recalling past tickets, finding existing work, choosing which repos to research |
| **Research** agents | the **investigators**, one per repo | finding the real cause in the code, with evidence |
| **Plan** agent | the **writer** | turning evidence into `plan.md`: recommendation, fix, tests |
| **Verify** agent | the **skeptic** | checking every claim against the code; sending the plan back if it's wrong, then rechecking the fix |
| `_system\stages\*.md` | the **rulebook** | the instructions each agent follows, in plain English you can edit |
| `ticket-research-trees.ps1` | the **clean copy** | giving agents an up-to-date copy of each repo, without touching your branches |
| `INDEX.md` + `_wiki\` | the **memory** | what past tickets were, and what we've learned about the code |
| `/ticket-retro` | the **teacher** | after a ticket ships, comparing plan with reality and writing the lessons into memory |
| `IMPROVEMENTS.md` | the **complaints book** | recording what went wrong with the system itself, so it gets fixed together |
| `ticket-selfcheck.ps1` | the **health check** | confirming every part exists and is connected |

**How they fit together:**

```
you type /ticket-plan PROJ-1234
   front desk ── updates the clean copies ──► conductor starts
                                                │
      collector ── fetches the ticket, lists every file, decides who reads what
          │
      readers ── one per large file, at the same time, cover it completely
          │
      briefer ── the MEMORY (past tickets, wiki), existing work; which repos, how deep
          │
      investigators ── one per repo, at the same time, gather evidence
          │
      writer ── plan.md, every claim labelled "seen" or "reasoned"
          │
      skeptic ── checks everything ── wrong? ──► writer fixes ──► skeptic rechecks
          │                                        (at most twice, then tells you)
   front desk ── files it: INDEX.md + notes in your worklog ── shows you a summary

days later, ticket ships:
   /ticket-retro ── teacher compares plan vs reality ──► writes lessons into MEMORY
                                                                    │
                                    the next ticket's collector reads them ◄┘
```

**The three ideas that make it trustworthy:**
1. **Evidence, not confidence.** Every claim cites an exact file and line, and
   every claim about behaviour says whether it was *seen* or *reasoned*.
2. **A second pair of eyes.** A separate skeptic checks the writer, and then
   checks the writer's fixes.
3. **Nothing hidden.** Anything the skeptic still disputes is shown to you,
   not smoothed over.

The rest of this document is the technical detail behind each part.

## The flow

```
/ticket-plan  (you run it)
  1. pick tickets        worklog + tracker, you confirm
  2. sync repo copies    once, before any agent starts
  3. run the phases ───────────► for EACH ticket, all at the same time:
                                   Gather    ticket, list sources, plan digests
                                   Digest    the planned agents, in parallel
                                   Analyse   past tickets, existing work, repos
                                   Research  one agent per repo, in parallel
                                   Plan      write plan.md
                                   Verify    check every claim
                                     └► if wrong: revise → recheck (max 2 rounds)
  4. record results      INDEX.md line + worklog NOTE, TODO (next step), BLOCKERs
  5. report to you       table, plus anything still unresolved

later, when the ticket ships:
/ticket-retro KEY → retro.md + wiki updates → read by the next Analyse
```

Three feedback loops:

| Loop | Speed | What it does |
| --- | --- | --- |
| verify → revise → recheck | minutes, per ticket | catches wrong claims before you read the plan |
| tickets side by side | one run | total time ≈ the slowest ticket, not the sum |
| retro → wiki → recall | weeks | makes future plans better. The easiest to skip, so it has its own skill |

## A day with both systems

How this workflow and the daily worklog (`{{WORKLOG_ROOT}}`) work together.
The worklog is optional; without it, steps marked "worklog" simply don't
happen and you pass ticket keys by hand. The tickets below are fictional.

| Time | What happens | System |
| --- | --- | --- |
| 9:00 | You open Claude Code. The startup hook prints yesterday's log: PROJ-1234 has `Next: investigate double charge on retry` | worklog |
| 9:05 | `/work-standup` turns that log into the standup post, with live tracker titles and statuses | worklog |
| 9:10 | `/ticket-plan` reads the **same** `Next:` items plus "assigned to me" in the tracker and asks which to plan. You pick PROJ-1234 and PROJ-1240 | both |
| 9:10–9:25 | Both tickets are researched in parallel: attachments, video frames, recall of PROJ-1101's notes, research per repo, plan, verification. You do other work | tickets |
| 9:25 | The results are written to the worklog inbox: a **NOTE** "plan written", a **BLOCKER** "PM: refund the existing duplicate charges?", and a **TODO** "implement option A (key per checkout attempt)" | both |
| 9:30 | You read `plan.md` in about 5 minutes instead of researching all morning, and message the PM | — |
| 14:00 | The PM answers. You implement option A: the plan names the exact files, the deferred siblings and the test steps | — |
| 15:30 | `/work-checkpoint` records what you did, and its `Evidence:` links the plan | worklog |
| 18:30 | `/work-eod` merges the day into `daily\<date>.md`. The blocker is resolved, and the TODO becomes tomorrow's `Next: open PR` | worklog |
| next day | Standup now says something concrete ("PR ready, waiting on QA") | worklog |
| a week later | The PR merges. `/ticket-retro PROJ-1234` reads the plan, that week's worklog entries and the PR. It records what the plan missed (e.g. "said S, took 2 days: the renew-now button needed the same change"), puts the lesson in `_wiki\`, and marks the plan `shipped` | tickets |

**In short:** the worklog tells the ticket workflow *what to work on*. The
ticket workflow tells the worklog *what it found and what's blocking*. The
retro reads both to learn. The systems never write into each other's files;
they only exchange notes through the worklog inbox, via `worklog-append.ps1`.

**Growth over time.** The worklog grows by *adding*: one file per day, never
rewritten, a diary. The vault grows by *rewriting*: wiki pages hold the
current best understanding, a reference. Month 1 brings the first recall hits
and re-plans that build on the previous plan. Month 3 brings reliable
repo choice and shorter plans that link to wiki pages. Month 6+ is the
"second brain". None of this happens unless retros are run.

## The four stages

The procedure for each stage is plain markdown in `_system\stages\`. The
script only decides what runs, in what order, and what runs in parallel.

### 1. Context gathering — three steps

Context gathering is split so that no single agent has to hold every source.
Its product is `research\context.md`, which ends with a **context gathering
log**: a few short lines from each step (which sources, who analysed each and
how, what analyse chose), so a weak plan can be traced to the step that
slipped. Each step also prints a one-line report per ticket during the run.

**1a. Gather — `stages\gather.md`**
- **Fetches** the ticket, all comments and links (Atlassian MCP, read-only).
- **Picks a mode:** `new` (no `plan.md` yet) or `refresh` (a plan exists: it
  is backed up to `plan.prev.md`, and the new plan keeps what is still true,
  keeps your hand edits word for word, and adds a "Changes since" section).
- **Downloads attachments** into `jira-attachments\`. The MCP returns a short-lived signed
  URL plus a `curl` command, which is run immediately.
- **Lists every source** (attachments, `inputs\`, Loom links) with its basic
  details (type, size) and **decides which sources get a digest agent of
  their own**; tiny ones it covers itself, small related ones share an agent.
  It does not say how a source is analysed: that is the digest agent's call.
  `ticket-check-sources.ps1` checks in code that every source is assigned, and reports any
  that is not.

**1b. Digest — `stages\digest.md`**: the agents gather decided on run in
parallel. Each chooses how to analyse its sources, covers them completely (no sampling) and writes
`research\digests\<id>.md`. A failed agent is retried once; anything still
not covered is reported, and the plan lists it under Open questions.

**1c. Analyse — `stages\analyse.md`**: reads `ticket.md` and every digest, then:

- **Recall:** searches `INDEX.md`, `_wiki\` and past tickets' notes for this
  ticket's distinctive terms.
- **Existing work:** looks for branches, commits and PRs on this ticket, by
  whatever search fits (names don't reliably carry the ticket key). A carried
  ticket's real state lives there.
- **Chooses the repos the ticket needs** (as few as cover it) from `_wiki\repos.md`, each with specific focus
  questions and a depth:

  | Depth | For | Scope |
  | --- | --- | --- |
  | `full` | the repo where the problem lives | research down to the structural cause |
  | `light` | a repo that only has a *sibling* copy of the logic (web ↔ mobile parity) | about 15 tool calls: "does the sibling exist, and does it behave the same?" |

### 2. Research — `stages\research.md`

One agent per chosen repo, all running at once. Each one:
- reads code on `origin/main` in `{{RESEARCH_ROOT}}\<repo>`, and the ticket
  branch through read-only git
- traces values upstream, finds siblings, rules things out explicitly, and
  looks for a reference implementation
- may run read-only `SELECT` queries through whatever database MCP servers you
  have configured, and search the web for the behaviour of external APIs
- writes `research\<repo>.md`, with a full-path citation and an evidence label
  on every claim

### 3. Plan — `stages\plan-writer.md`

Writes `plan.md` from `templates\plan.md`. The style reference is
`examples/plan.md` in the template repo. Sections:

| Section | Holds |
| --- | --- |
| In one line | the problem and its structural cause, in a sentence a PM could repeat |
| Recommendation | the proportionate action, an options table (A recommended, B bigger, C close) with sizes, and **Rests on**: the labelled claims the recommendation depends on |
| Impact | {{IMPACT_TERMS}} terms |
| Analysis | what happens and why, cited and labelled, plus "What is fine" |
| Plan | steps for option A only, plus a mandatory **Siblings** line |
| Tests | the broken case and its nearest sibling; exact manual steps on staging |
| Open questions / Worth knowing | what blocks what; discoveries and candidate tickets |
| Files | every cited file, by full path |

Plans are concise but have **no fixed length**. Every line must earn its
place, and padding is what gets cut.

### 4. Verify — `stages\verify.md`

A separate agent told to find what is **wrong**. It checks, in order:

1. every citation resolves to **exactly one file**, and the Files table is
   complete
2. each cited line says what the plan claims
3. evidence labels are honest, and `confidence` matches them
4. root cause vs. symptom; it greps for siblings itself
5. every acceptance criterion is covered or explicitly flagged
6. nothing is invented (files, tables, functions, behaviour)
7. the tests are real and followable, and observe the inferred claims
8. proportion: no scope creep, no padding

Any `major` issue starts **revise → recheck**, for at most two rounds. The
recheck confirms each fix against the code and puts every new or changed claim
through checks 1–3 and 6, because a revision can fix five problems and
introduce a sixth. Majors still open after two rounds are **reported to you as
unresolved**, never hidden. The plan's `verified:` line records the whole
history.

## Rules that keep plans correct

**Evidence labels.** Every claim about how the app *behaves* carries one:

| Label | Means |
| --- | --- |
| **[confirmed]** | observed: video frame, screenshot, DB query, git diff, device walk |
| **[inferred]** | worked out from reading code, never observed |
| **[tests only]** | an existing test asserts it; never seen running |

What a line of code *says* is a fact and needs only its citation. What happens
when it *runs* needs a label. A recommendation that rests on an [inferred]
claim can never be `high` confidence.

**Full-path citations.** Repos have several files with the same name (two
`PaymentForm.tsx` or `Layout.tsx` files is common). Cite paths from the repo
root. A short name is allowed only if it is unique in the repo.

**Proportion vs. structure.** "Fix the structure, not the symptom" makes a plan
grow, and "size the fix to the ticket" holds it back. The balance:
- the fix removes what made *this* bug possible
- bigger ideas become option B, with a size, never plan steps
- a second defect becomes a "candidate ticket" line
- siblings must be *named* (covered or deferred), not necessarily fixed

## Files and folders

```
{{TICKETS_ROOT}}\
  DESIGN.md            this file
  IMPROVEMENTS.md      problems seen in use - the evidence for changes
  INDEX.md             one line per ticket, ever; searched first by recall
  _wiki\
    repos.md           what each repo owns, where to start, gotchas
    <concept>.md       cross-ticket knowledge, created by retros
  _system\
    stages\            gather.md digest.md analyse.md research.md
                       plan-writer.md verify.md retro.md
    templates\         ticket.md plan.md
    results.md         the short result block each phase's agent ends with
    scripts\           ticket-research-trees.ps1
                       ticket-selfcheck.ps1 ticket-config.ps1
  PROJ-1234\           one folder per ticket (see below)

{{RESEARCH_ROOT}}\<repo>\     read-only copies of each repo at origin/main
{{WORK_ROOT}}\workflows.config.json   repo list the scripts read at runtime
~\.claude\skills\ticket-plan\  ticket-retro\
```

`_wiki` and `_system` start with `_` so they sort above ticket folders.

**Inside a ticket folder**, files are split by who writes them and whether
they can be rebuilt:

| File | Written by | Rebuildable? |
| --- | --- | --- |
| `inputs\` | you: any file you drop in (transcripts, docs, screenshots); every file is digested | **no** — never touched by the workflow |
| `jira-attachments\` | downloaded from the tracker (`raw\` in tickets planned before 2026-12-22) | yes |
| `research\digests\<id>.md` — everything in the sources that bears on the ticket | gather (tiny sources), digest agents | yes |
| `research\frames\<video>\` | digest agents, from any video: whatever it needs to capture the video's critical information (no fixed method) | yes |
| `ticket.md` — ticket verbatim, acceptance criteria | gather | yes, overwritten on refresh |
| `research\context.md` — previous plan, recall, branches, sources digest, coverage, context gathering log | gather starts the log; analyse writes the rest | yes |
| `research\<repo>.md` — evidence per repo | research | yes, but costly |
| `plan.md` | plan writer + verifier, then you | **no** — once you edit it, it's yours |
| `retro.md` | retro, with you | **no** — the lessons exist only here |

Sources (`jira-attachments\`, `inputs\`) are never edited, so notes can always be traced back to them.
A folder without `plan.md` is planned as a `new` ticket. Existing files are
never renamed or deleted.

**Frontmatter** on every plan makes the folder searchable by field:

```yaml
ticket: PROJ-1234
repos: [web, mobile]
areas: [checkout]
tables: [payments]
related: ["[[PROJ-1101]]"]   # Obsidian wikilinks: the folder opens as a vault as-is
state: planned              # -> shipped | abandoned (set by the retro)
```

## Scripts and skills

| Script | Does |
| --- | --- |
| `ticket-research-trees.ps1` | Keeps a **detached worktree** per repo at `origin/main` in `{{RESEARCH_ROOT}}`: a second checkout sharing the repo's history (no clone, little disk). Your working checkouts and branches are never touched. A repo with submodules (`.gitmodules`) also gets every submodule filled in, each at its own default branch. `-NoSync` skips fetching |
| `ticket-selfcheck.ps1` | Read-only: checks that every piece exists and is wired up |
| `ticket-config.ps1` | Shared helper: finds the work root and reads the repo list from `workflows.config.json` |

Why the worktrees: working checkouts sit on old branches (often a ticket
branch that already shipped), and research there describes code that isn't on
main. The skill syncs **once**. The agents use `-NoSync`, because concurrent
`git fetch` on one repo fails on git's lock file.

| Skill | Reads from | Does |
| --- | --- | --- |
| `/ticket-plan [KEY...]` | tracker, git | pick tickets → sync trees → run workflow → INDEX + worklog → report |
| `/ticket-retro KEY` | tracker, GitHub | compare plan with merged PR → `retro.md` → wiki updates → INDEX |

### GitHub Copilot CLI

Install with `install.ps1 -Target copilot|both`. The vault, stages, templates,
scripts and `/ticket-retro` are shared unchanged. Retro already runs inline and
uses no Claude-only tool.

`/ticket-plan` has a Copilot variant in `copilot\skills\ticket-plan\`, because
Copilot has no AskUserQuestion and its subagents work differently. Like the
Claude skill, it is itself the orchestrator and runs each stage as a
**subagent**, with the same prompts and the same stage files. The
stages and limits are unchanged: gather, the digest agents it plans, analyse, then one research agent per chosen repo, then the
plan writer, then verify, then at most two revise ⇄ recheck rounds. Each
subagent ends with its phase's plain-text block from `_system\results.md`.
The per-ticket result has the same fields and
statuses (`planned` / `failed` with `stage`), so steps 4–5
(INDEX, worklog, report) are identical. Ticket choice is asked in plain text.
The Claude skill's step 3 is the reference: when it changes, update the
variant to match.

Unverified: whether Copilot runs the subagents truly in parallel. The skill
asks for that, but sequential runs give the same plans, only slower. A
subagent that returns no result block counts as a failed stage.

`ticket-selfcheck.ps1 -Target copilot` checks the `~\.copilot` skills,
confirms the installed `ticket-plan` is the subagent variant, checks the
instructions block, and runs `copilot mcp list` to find the `atlassian` server.

## How it improves over time

Nothing learns automatically. It improves because these files are read at the
start of each run and written at the end of each ticket:

| File | Read by | Written by | Holds |
| --- | --- | --- | --- |
| `INDEX.md` | analyse (recall) | plan skill, retro | one line per past ticket |
| `_wiki\*.md` | analyse, research | retro | current understanding of repos and domains |
| `IMPROVEMENTS.md` | you, before changing the system | both skills | where the *workflow* went wrong |

The retro is where knowledge compounds. It compares the plan with what really
shipped, then folds each lesson into the right wiki page. For example, "the
banner text comes from `orders.note`, not the support ticket note" goes into
an orders page. Wiki pages are **edited in place** as the current best
understanding, never appended to as a log, so they stay readable.

## Worklog connections

Optional: active only if the worklog system is installed
(`{{WORKLOG_ROOT}}\scripts\worklog-append.ps1` exists). Without it, the plan
skill skips step 4's worklog part and everything else works the same.

Three links with the daily worklog. The plan lives in this vault, which
standup and checkout never read, so anything important in a plan is copied
into the worklog **inbox** as a one-line note. Each link only *appends*
through the worklog's own `worklog-append.ps1` (file-locked), so the worklog's
format, which standup depends on, never changes. The worklog's `DESIGN.md`
lists this as one of its writers.

| # | What goes into the worklog | Written by | Where it shows up | Gain |
| --- | --- | --- | --- | --- |
| 1 | **BLOCKER** per blocking open question: `Waiting on <who>: <question> (blocks <what>)` | plan skill, step 4, from the plan's `blockers` | standup (it always surfaces blockers) | you don't have to remember to raise it |
| 2 | **TODO** with the plan's next step, plus a link to `plan.md` | plan skill, step 4, from the plan's `nextStep` | checkout turns open TODOs into tomorrow's `Next:` → MUST DO | no stale "investigate PROJ-1234" |
| 3 | `plan: tickets\<KEY>\plan.md` in a checkpoint's `Evidence:` | `/work-checkpoint` | the day's log | the retro can line up plan → daily notes → PR |

Plus the plain **NOTE** "plan written (confidence, verify result)" from step 4.

**No duplicates:** before adding a TODO or BLOCKER, the skill reads today's
inbox and the newest daily log, and skips a line that already says the same
thing for that ticket. So re-planning never stacks up copies.

**Direction:** the worklog feeds the workflow (the `Next:` items pick today's
tickets), and the workflow feeds the worklog (these notes). Neither ever edits
the other's files.

## Scope for extension

Designed or identified, **not built**. Build each one when real use shows it
is needed, not before.

### Toward a second brain

**Where it stands.** There is no "second brain" feature yet. What exists is
the foundation, and a basic version of the learning loop:

- **Built:** raw sources kept apart from notes, frontmatter on every plan, the
  `INDEX.md` catalogue, the `_wiki\` folder (starts with `repos.md`), and a
  retro that writes lessons into it
- **Loop:** the retro writes to INDEX and the wiki, and the next ticket's
  analyse and research read them back. So a lesson from one ticket does reach
  the next
- **Limit:** recall is keyword search (grep over markdown), not understanding

**What the retro does** (for reference): writes `retro.md` (plan vs. merged
PR), edits the right `_wiki\` page for each lesson, adds workflow problems to
`IMPROVEMENTS.md`, updates the ticket's INDEX line, and marks the plan
`shipped` or `abandoned`.

**What a full second brain would add:**

| Extension | What it means | Build when |
| --- | --- | --- |
| **Concept pages** | wiki pages per product area (`checkout.md`, `invoicing.md`, `web-mobile-parity.md`), grown by retros | first retros produce lessons about an area. The retro can already create these |
| **Maintenance rules** (Karpathy's "schema" layer) | a `CLAUDE.md` in this folder telling *any* session how to keep the wiki: edit in place, cite tickets, resolve contradictions. Today only `stages\retro.md` holds these rules | a second skill needs to edit the wiki |
| **Lint** | a periodic skill that finds wiki pages contradicting each other, stale claims, and shipped tickets without a retro | ~10 wiki pages exist |
| **Smarter recall** | find related tickets that use *different words* (keyword search misses them) | recall visibly misses a relevant past ticket; log it in `IMPROVEMENTS.md` first |
| **Ask it questions** | a command like "what do we know about checkout retries?" that answers from the wiki and past plans | the wiki is big enough that reading it by hand is slow |
| **Obsidian** | open this folder as a vault for the linked graph view | any time; it already works with no changes |

**The dependency:** every row above needs retros to be run. If they're
skipped, INDEX still grows but the wiki stays thin.

## Safety rules

- **Tracker read-only.** The MCP acts as you, so anything posted would appear
  under your name.
- **Never implements.** No edits in any repo; research reads
  `{{RESEARCH_ROOT}}` and uses read-only git.
- **Databases: `SELECT` only.** Real people's personal details never go into
  a document.
- **Never deletes or renames** existing ticket files.

## Running it

**Check the wiring** (read-only):
```
powershell -NoProfile -ExecutionPolicy Bypass -File "{{TICKETS_ROOT}}\_system\scripts\ticket-selfcheck.ps1"
```
It covers stage files, templates, result blocks, scripts, both skills, the
config file, ffmpeg, git, gh, the research trees, the Atlassian MCP config,
leftover placeholders, the optional worklog link, and INDEX coverage.

**Cost:** per ticket, gather, the digest agents it plans, analyse, one research
per repo (usually 1–3), plan, verify, plus up to two revise+recheck pairs.
Before the digest step: about 0.5–0.9M tokens and 9–24 min per ticket;
digests add to that in proportion to the sources. Correctness comes before cost.

**Known limitations**
- If your tracker's sprint field isn't used (some teams put the sprint in the
  title), today's list comes from the worklog plus "assigned to me", and you
  confirm it.
- Tickets assigned to someone else are proposed only if the worklog mentions
  them. Otherwise pass the keys explicitly.
- Verification catches wrong and invented claims well. A plausible but wrong
  *design choice* can still pass, and so can a wrong *absence* claim ("repo Y
  has no X"). That is what your review is for.
- Agents need the MCP servers logged in; if the tracker MCP is logged out or
  times out, every gather fails. Run `/mcp` first.
- Research trees have no `node_modules`, so lookups into dependencies use the
  working checkout or the web.
- The scripts assume each repo's default branch is `origin/main`.
- Gather uses Atlassian MCP operations. Another tracker (Linear, GitHub
  Issues) needs `stages\gather.md` step 1 and 3 swapped for that tracker's MCP.

## Decision log

Each line: what was chosen — why.

- **Workflow for the parallel part, skill for anything touching you or shared
  files** — parallel agents writing INDEX.md or the worklog would overwrite
  each other.
- **Stage instructions in markdown, not in the script** — the procedure
  changes most, and editing it shouldn't mean editing JavaScript.
- **Worklog + tracker for picking tickets, not the standup post** — the post
  is formatted for humans, so parsing it would break when its format changes.
- **Worktrees at `origin/main`, not your working checkouts** — the checkouts
  sat on stale branches.
- **Sync once, `-NoSync` in agents** — concurrent fetches collide on git's lock.
- **`light` research depth** — an early run sent the mobile repo to full
  research on a web-only ticket, and it became the most expensive agent of
  the run.
- **Proportion rules and option B** — an early run turned a "close as
  not-a-bug" ticket into a refactor across two navigation components.
- **Revise → recheck, max 2 rounds** (was one unchecked round) — nothing
  checked the reviser's own edits. It is bounded so that a disagreement
  reaches you instead of looping forever.
- **Evidence labels + full-path citations** — adopted after two files with the
  same name made a plan ambiguous, and seen vs. reasoned claims looked
  identical. You can see what was observed versus reasoned, and open the right
  file.
- **No length limit on plans** — a 120-line cap was tried and dropped; some
  tickets need long plans. "Every line earns its place" does the job instead.
- **Two modes only, `new` and `refresh`; back up before a refresh** — the
  earlier `skip` and `legacy` modes were dropped on 2026-12-23 as needless
  complexity for now. Choosing a ticket that already has a plan re-plans it;
  the backup and the kept hand edits protect your work.
- **Phases run by the skill with the Agent tool, not the Workflow tool** —
  adopted 2026-12-23. A test showed agents inside a workflow cannot start
  agents of their own; agents started with the Agent tool can. The script's
  one code check moved to `ticket-check-sources.ps1`.
- **Plain result blocks, not JSON** — adopted 2026-12-23. Agents end with a
  few `label: value` lines (`_system\results.md`), readable by you and by
  the skill alike. The source check lists the ticket's files itself and
  looks for each in gather's log, instead of trusting gather's own list.
- **Intake split into gather → digest → analyse** — adopted 2026-12-23 after
  one intake agent holding a 28-min recording, its transcript and screenshots
  sampled the video (ISOFST2-14219, run 1). Gather decides from type and size
  which sources get their own reader; each reader chooses its own method.
- **Worklog connections append only, through `worklog-append.ps1`** — the
  worklog's format feeds standup and must not change; appending with its
  locked script is the one safe way in. Duplicates are checked, because
  re-planning is normal.
- **No `in-progress` state** — nothing would set it reliably, and the tracker
  already tracks it. Plans go `planned → shipped | abandoned`.
- **Retro as its own skill** — it happens days later, after the merge, and
  needs your judgment.
- **Scripts read `workflows.config.json` at runtime, not placeholders** — the
  repo list changes; one config file is easier to keep right than copies
  baked into scripts.
