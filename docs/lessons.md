# Lessons from real use

Both systems ran daily on a product team (three repos, several parallel Claude
sessions) before being made generic. These lessons are why the designs look
the way they do. Read them before changing either system.

## Worklog

**Make the record a by-product of the work.** The goal isn't note-taking; it's
that standup becomes a paste instead of an act of memory.

- **Hooks over memory rules.** Model instructions are advisory. The capture
  path needs a deterministic mechanism underneath it.
- **Scripts record facts; only the model records *why*.** That narrative is
  also the part that can silently not happen. A `Stop`-hook gate is the only
  thing that makes the model write on a cadence.
- **Gate an expensive hook twice:** elapsed time **and** evidence of work (new
  commits or uncommitted changes). Check `stop_hook_active` first to avoid
  recursion, and run the cheapest checks first.
- **No evidence of work → don't reset the timer.** The checkpoint then fires
  as soon as work appears, rather than a full interval later.
- **Keep timer state per session**, so parallel sessions never race and a
  restart doesn't reset the clock.
- **Split files by how they are written, not by what they hold.** Append-only
  shared files go behind an exclusive lock with retry. Read-modify-write files
  get one file per session and are merged later. Verified: five concurrent
  writers, no lines lost.
- **Create shared files atomically.** Creating the day's inbox with a plain
  overwrite could drop a concurrent writer's first line.
- **User-level hooks fire for every project.** Every hook needs a scope guard
  that compares whole path segments (`acme-archive` must not match `acme`).
- **A hook must never fail the session.** Bad stdin parses to null, and the
  hook exits 0.
- **Project settings aren't inherited from parent folders.** Claude Code reads
  them only from the primary working directory, so global hooks go in user
  settings.
- **Once the consolidated log exists, it outranks the draft inbox.** Showing
  both made a session act on a TODO that checkout had already dropped. A
  watermark written at the source beats every reader guessing the cut-off.
- **Two audiences in one note.** Did / Impact / Next / Blocked by are plain
  language for PMs; Tech / Evidence are for engineers and never reach a post.
  Before this split, every post was reworded by hand.
- **`Next:` is the load-bearing field.** It becomes tomorrow's MUST DO.
- **No network in the capture path.** Checkout stays local, and sync is a
  separate step, so a service outage never blocks the day's log. Markdown is
  the source of truth; Notion is only a destination.
- **The log can't see meetings or chat.** Checkout asks what happened outside
  sessions instead of implying the log is complete.
- **The checkpoint interval is empirical.** 120 minutes left too much
  unrecorded; 60 was better. Make it config and record how it feels.
- **Wait for real loss before adding machinery.** `PreCompact` can't prompt
  the model, so compaction saves only facts. A salvage script was built, then
  cut as overengineering.
- **PowerShell 5.1 can't `ConvertFrom-Json` `~/.claude.json`.** Keys that
  differ only by case make it throw. Use a targeted regex.

## Ticket workflow

**Failures seen, and the fix each led to:**

| Failure seen | Fix |
| --- | --- |
| A "close as not-a-bug" ticket became a two-component refactor | Options table sized S/M/L; bigger ideas only as option B; siblings *named*, not fixed; the verifier flags scope creep |
| Revisions padded the plan | "Every line earns its place", and the verifier flags padding. A 120-line cap was tried and dropped |
| A parity repo given full research was the costliest agent | `full` / `light` depth per repo, the biggest cost lever |
| A summary field came back as a changelog of edits | Schema field descriptions: "verbatim, never a summary of your edits" |
| Two files with the same name made a citation ambiguous | Full paths, a Files table, and the verifier checking that each citation resolves to exactly one file |
| Observed and reasoned claims looked identical | `[confirmed]` / `[inferred]` / `[tests only]` plus **Rests on**; an inferred load-bearing claim caps confidence |
| Nothing checked the reviser's edits | Revise ⇄ recheck, max 2 rounds, with leftovers reported as unresolved |
| "1 still open" hid that it was minor | Rechecks always state major and minor counts separately |
| A clean verify, then a human review found 2 majors (a repo ruled out on a wrong "X doesn't exist" claim) | Research states what it searched; the verifier re-runs absence searches |
| An impact count used too short a window (~5 in 180 days hid ~99 in a year) | State the window and pick a representative one |
| A tracker outage was reported as a "skip" | Make one tracker call before launching; run `/mcp` first |
| Results came back HTML-escaped (`&gt;`) | The plan writer returns plain text, and the skill unescapes before appending |
| Decisions made only in chat were lost on re-plan | Put decisions in the plan; refresh keeps hand edits word for word |
| An automatic refresh fired on status moves and missed same-day edits | Never refresh automatically; compare the exact tracker `updated` timestamp; back up to `plan.prev.md`; report what changed and let the human decide |

**What worked better than expected:**
- **Skip mode is cheap and safe:** 2 agents, ~100k tokens, 30 s, and every
  existing file untouched.
- **The branch check turns up hidden work.** It found a colleague's open PR
  for a ticket assumed untouched.
- **Recall pays off early.** One run pulled 6 useful hits from an older
  ticket's notes.

**Known gaps:**
- Verification spot-checks code claims well (15/15 in one audit) but doesn't
  re-run database figures.
- A plausible but wrong *design choice* can still pass verification. Human
  review is still needed.
- Recommendations vary between runs on judgement calls. That's fine; different
  *facts* between runs would be a defect.

**Infrastructure:**
- Working checkouts sit on old branches, so research reads detached worktrees
  at `origin/main`.
- Concurrent `git fetch` collides on git's lock, so sync once, up front.
- Parallel agents writing one shared file race, so only the skill writes
  `INDEX.md` and the worklog.
- Never parse a human-formatted post (like the standup); parse the structured
  log instead.
- An `in-progress` plan state was dropped because nothing set it reliably,
  and the tracker already tracks it.

**Measured cost:** a single ticket takes 5–9 agents, 0.5–0.85M tokens and
9–24 min. Two tickets in one run took 16 agents, 1.7M tokens and 27 min. The
cleanest run took 9 min: 40 claims checked, 0 majors, 0 revisions.

## Both systems

- **Keep an improvement log of real evidence only** (a note that was useless
  at standup, a plan that had to be rewritten), and act on patterns, not one
  bad day.
- **Self-checks verify wiring rather than assume it.** Hooks must point at
  *this* install's scripts. "Configured" isn't the same as "authenticated".
- **Nothing posts under your name without approval.** The tracker MCP acts as
  you.
- **The simplest thing that works.** Machinery only where correctness needs it.
