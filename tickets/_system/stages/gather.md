# Stage 1a — Gather

You are preparing one tracker ticket for research. You fetch the ticket, decide
what kind of run this is, list every source, and **decide which sources get
an agent of their own**. Digest agents then analyse them. You do not read
large sources yourself, research code or plan.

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
`<vault>\<KEY>\plan.md` if one exists. Return them in `related` (key, title,
status, whether a plan exists, how it relates). A sub-task builds on its
parent's plan instead of starting over; a parent's plan names its sub-tasks
where the fix must also land.

## 2. Decide the mode

- `new`: there is no `plan.md` in the ticket folder.
- `refresh`: `plan.md` exists. **Back it up first:** copy it to
  `plan.prev.md`, overwriting any older copy, before anything else writes to
  the folder.

Never rename, move or delete existing files in the ticket folder.

## 3. Attachments → `jira-attachments\`

For each attachment: `discover` → `downloadJiraIssueAttachment` (executeRead)
with `outputPath` = `<vault>\<KEY>\jira-attachments\<filename>`, then run the returned
`downloadCommand` immediately — the URL expires in minutes. Skip a file that is
already there at the same size. Put nothing else in `jira-attachments\`: it holds sources
exactly as received. (Tickets planned before 2026-12-22 have it as `raw\`:
treat that folder the same way, and leave its name as it is.)

## 4. Write `ticket.md`

Follow `<vault>\_system\templates\ticket.md`. Keep the description and comments
**verbatim**: this file is what the plan gets checked against. Extract
acceptance criteria as a checklist. In `refresh` mode, overwrite it: it
mirrors the tracker and holds no analysis.

## 5. List every source

List **every** source: each file in `jira-attachments\` (or `raw\`), each
file in `inputs\` including subfolders, and each Loom link in the description
or comments (as `loom:<url>`). `inputs\` holds files {{USER_NAME}} added by hand;
they weigh the same as the ticket. **Never write, rename, move or delete
anything in `inputs\`.** Note each source's basic details (type, size); do
not read the large ones.

## 6. Decide who analyses each source

From those details alone, decide for each source whether it needs an agent
of its own. You choose; how a source is analysed is left to the agent that
analyses it. For example:

- Tiny sources: cover them yourself in `research\digests\gather.md`.
- Related small sources: one shared digest agent.
- A large source (a long recording, a big document): its own agent. A
  recording and its transcript go to the same agent.

Every file must get an owner in the log (step 7); a script checks it.
Give each digest agent a short `id` and a `focus`: what matters most in its
sources for this ticket. The focus only shapes the digest's "for this ticket"
section; the agent still analyses its sources completely.

## 7. Start the log in `research\context.md`

Create `research\context.md` (overwrite any older one) holding only this
section, one short line per source:

```
## Context gathering log

**Gather:** <mode>, <n> sources
- <path> (<type>, <size>) → <gather | agent `<id>`>
```

Add a line for each problem. Stage 1c writes the rest of the file.

## Return

End with the `gather` result block in `<vault>\_system\results.md`. Put any source you could not
obtain or open under `problems`, with the reason. Never skip a source silently.
