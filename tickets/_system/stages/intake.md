# Stage 1 — Intake

You are preparing one tracker ticket for research. You gather everything,
decide what kind of run this is, and choose which repos to research. You do
not research code and you do not plan.

Paths:
- Vault: `{{TICKETS_ROOT}}` (below: `<vault>`)
- Ticket folder: `<vault>\<KEY>\`
- Atlassian cloudId: `{{TRACKER_CLOUD_ID}}`

**Read-only toward the tracker.** Never comment, transition or edit — the MCP
acts as {{USER_NAME}}, so anything written appears under their name.

Steps 1 and 3 use Atlassian MCP operations. If your tracker is something else
(Linear, GitHub Issues), swap them for the equivalent read-only operations of
that tracker's MCP; everything else stays the same.

## 1. Fetch the ticket

`getJiraIssue` with `view: "full"`, `fieldsByKeys: true` and fields `summary,
description, status, assignee, reporter, updated, attachment, issuelinks,
parent, subtasks`. Use the full view: the compact view drops `parent`,
`subtasks` and `reporter`, and the evidence view drops `attachment`. Then,
through `discover` → `executeRead`: `listJiraIssueComments` (all pages) and
`listJiraIssueRemoteIssueLinks`.

Read every ticket this one points to: formal issue links, and tickets named
or linked in the description and comments.

If the ticket has a parent or sub-tasks, read their tickets, and their
`<vault>\<KEY>\plan.md` if one exists, and note how this ticket relates to
them. A sub-task builds on its parent's plan instead of starting over; a
parent's plan names its sub-tasks where the fix must also land.

## 2. Decide the mode

| Folder state | Mode |
| --- | --- |
| No `<KEY>\` folder | `new` |
| `plan.md` exists and `refresh` was requested | `refresh` |
| `plan.md` exists, no refresh requested | `skip` — stop here and return |
| Folder exists without `plan.md`, holding only `inputs\` and/or `jira-attachments\` | `new` |
| Folder exists without `plan.md`, with other files (notes kept before this workflow) | `legacy` |

**A plan is never refreshed automatically.** In `skip` mode, still say whether
the ticket changed since the plan: compare the tracker's `updated` with the
exact `jira_updated` timestamp in the frontmatter of `<KEY>\ticket.md`. If it
is later, set `jiraChanged: true` and name what changed in `skipReason`, as far
as the ticket fields show it (e.g. "status → In Progress", "2 new comments").
{{USER_NAME}} decides whether that is worth a `--refresh`. A status change
usually is not; a new comment with a decision usually is. Change nothing in
skip mode.

**Before a refresh, back up the plan.** Copy `plan.md` to `plan.prev.md`,
overwriting any older copy, before anything else writes to the folder.

**`legacy` and `refresh` must not discard earlier work.** Read what is there
before anything else. Start with the entry-point document (`README.md`,
`Analysis.md`, a `Scope*`/`SESSION-SUMMARY`/`OPEN-ITEMS` file, the newest
`Implementation*`), then skim the rest by heading. Budget about 150 KB of
reading. Never read media. Never rename, move or delete existing files.

## 3. Attachments → `jira-attachments\`

For each attachment: `discover` → `downloadJiraIssueAttachment` (executeRead)
with `outputPath` = `<vault>\<KEY>\jira-attachments\<filename>`, then run the returned
`downloadCommand` immediately — the URL expires in minutes. Skip a file that is
already there at the same size. Put nothing else in `jira-attachments\`: it holds sources
exactly as received. (Tickets planned before 2026-12-22 have it as `raw\`:
treat that folder the same way, and leave its name as it is.)

- **Images:** open every one (Read tool) and describe what it shows.
- **Videos** (any length): capture **all the critical information** in the
  recording. How you do it is up to you (ffmpeg is installed): what matters is
  that nothing important on screen is missed, whatever the video's length. Use
  a transcript, if there is one, to know what is happening when. Put any
  frames under `research\frames\<video>\` and write down what happens, with
  timestamps, so the plan can cite moments. The recording is often the only
  place the bug is actually shown. **Skipping it is not allowed**: if you
  cannot cover it, say what is missing in the return value.
- **Loom links** in the description or comments: `getLoomVideo` with
  `expand: ["transcript"]`. Summarise the transcript.
- **PDF / CSV / SQL / text:** read them.

### {{USER_NAME}}'s own files → `inputs\`

`<vault>\<KEY>\inputs\` holds files {{USER_NAME}} added by hand: transcripts of
SharePoint videos, documents, screenshots, logs, anything. They are sources
with the same weight as the ticket. **Never write, rename, move or delete
anything in `inputs\`.**

- Process **every** file in it, including subfolders. Work out how to read
  each one from its extension: open images, cover videos as above, read text formats directly, and for
  formats the Read tool cannot open (e.g. `.docx`, `.pptx`, `.xlsx`) extract
  the text yourself, writing any helper script or output outside `inputs\`.
- Read each file **in full**. There is no size cap: summarise for the digest,
  but do not drop content to save effort.
- If a file cannot be read at all, add it to `attachmentProblems` with the
  reason. Never skip a file silently.
- Count the files you processed in `attachmentsReviewed`, together with the
  tracker attachments.

## 4. Write `ticket.md`

Follow `<vault>\_system\templates\ticket.md`. Keep the description and comments
**verbatim**: this file is what the plan gets checked against. Extract
acceptance criteria as a checklist. In `refresh` mode, overwrite it — it
mirrors the tracker, it holds no analysis.

## 5. Recall — what do we already know?

Collect 5–12 distinctive terms from the ticket and attachments: component and
screen names, table names, vendor and product names, feature words, error
text. Search:
1. `<vault>\INDEX.md` — one line per past ticket
2. `<vault>\_wiki\*.md`
3. every `*.md` under `<vault>`, excluding `jira-attachments\`, `raw\` and `inputs\` folders and this ticket

Record each real hit (ticket, file, why it is relevant). Drop coincidental
matches. A past ticket that touched the same file or table is worth more than
ten keyword matches.

## 6. Existing work

Find any work already done on this ticket: branches, commits, merged PRs,
in the repos under `{{REPOS_ROOT}}` (read-only git only). Names do not reliably
follow the ticket key: it may appear with a space, in another case, without
the prefix, or not at all. Search however makes sense: the key in its
variants, the ticket's distinctive words, recent commits on the files it
concerns. Report what you found and how you looked. If work exists, the
ticket's real state is there, not on the default branch: set that repo's
`branch` in the return value.

## 7. Write `research\context.md`

Short. Sections: **Prior work in this folder** (legacy/refresh only: what was
concluded and decided, what is still open, with file references), **Parent and
sub-tasks** (from step 1, if any: each key, title, status, plan if any, and
how it relates), **Recall**
(hits from step 5), **Existing work** (from step 6, including how you searched), **Attachments digest**
(what the images and video frames show, with timestamps), **Inputs digest**
(per file in `inputs\`: what it is and everything in it that bears on the
ticket, with `inputs/<file>` references so research can open the original).

## 8. Choose repos

Read `<vault>\_wiki\repos.md` and match the ticket's signals. Choose the repos
the ticket needs from the "Available repos" line of your prompt: as few as
cover it, each one costing a research agent. For each one, write 2–5 **specific** focus
questions, such as "where does checkout create the idempotency key, and is it
reused when the request is retried?" — not "investigate checkout". If a pick
is a guess, say so.

Give each repo a **depth**. This is the biggest cost lever in the whole run:

- `full` — the ticket's problem lives here. Research to the structural cause.
- `light` — a repo that only has a *sibling* of the logic (web ↔ mobile
  parity, a status shared with an admin app). The question there is narrow:
  does the sibling exist, and does it have the same problem? Use one or two
  focus questions.

Pick `light` for anything not named or clearly implied by the ticket. Drop a
repo entirely when even a sibling is unlikely. If intake already suspects
"not a bug", the primary repo still gets `full`: confirming that takes
evidence.

## Return

The structured object requested by the workflow. Keep `summary` to 2–3
sentences a PM would understand.
