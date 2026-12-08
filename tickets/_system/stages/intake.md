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

`getJiraIssue` with `fieldsByKeys: true` and fields `summary, description,
status, assignee, reporter, updated, attachment, issuelinks`. Then, through
`discover` → `executeRead`: `listJiraIssueComments` (all pages) and
`listJiraIssueRemoteIssueLinks`.

## 2. Decide the mode

| Folder state | Mode |
| --- | --- |
| No `<KEY>\` folder | `new` |
| `plan.md` exists and `refresh` was requested | `refresh` |
| `plan.md` exists, no refresh requested | `skip` — stop here and return |
| Folder exists without `plan.md` (notes kept before this workflow) | `legacy` |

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

## 3. Attachments → `raw\`

For each attachment: `discover` → `downloadJiraIssueAttachment` (executeRead)
with `outputPath` = `<vault>\<KEY>\raw\<filename>`, then run the returned
`downloadCommand` immediately — the URL expires in minutes. Skip a file that is
already there at the same size. Put nothing else in `raw\`: it holds sources
exactly as received.

- **Images:** open every one (Read tool) and describe what it shows.
- **Videos** (`.mov .mp4 .webm .m4v`): extract frames, then look at them:
  ```
  powershell -NoProfile -ExecutionPolicy Bypass -File "<vault>\_system\scripts\ticket-frames.ps1" -Video "<vault>\<KEY>\raw\<file>"
  ```
  Frames land in `raw\frames\<video>\f01-0m24s.jpg`. Open them in order and
  write down what happens, with timestamps. The recording is often the only
  place the bug is actually shown. **Skipping it is not allowed** — if frame
  extraction fails, say so in the return value.
- **Loom links** in the description or comments: `getLoomVideo` with
  `expand: ["transcript"]`. Summarise the transcript.
- **PDF / CSV / SQL / text:** read them.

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
3. every `*.md` under `<vault>`, excluding `raw\` folders and this ticket

Record each real hit (ticket, file, why it is relevant). Drop coincidental
matches. A past ticket that touched the same file or table is worth more than
ten keyword matches.

## 6. Ticket branches

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<vault>\_system\scripts\ticket-research-trees.ps1" -Ticket <KEY> -NoSync
```

This lists branches named after the ticket and how far each is ahead of main.
If a branch exists, the ticket's real state is on it, not on main.

## 7. Write `research\context.md`

Short. Sections: **Prior work in this folder** (legacy/refresh only: what was
concluded and decided, what is still open, with file references), **Recall**
(hits from step 5), **Branches** (from step 6), **Attachments digest**
(what the images and video frames show, with timestamps).

## 8. Choose repos

Read `<vault>\_wiki\repos.md` and match the ticket's signals. Choose at most
three repos from the "Available repos" line of your prompt. For each one, write 2–5 **specific** focus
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
