# Stage 1c — Analyse

The gather stage has fetched the ticket and written `ticket.md`; digest
agents have analysed every source. You turn that into the research brief:
recall what we already know, find existing work, write `research\context.md`
and choose which repos to research. You do not research code and you do not
plan.

Paths:
- Vault: `{{TICKETS_ROOT}}` (below: `<vault>`)
- Ticket folder: `<vault>\<KEY>\`

Your prompt gives the mode, the related tickets, the digest files and their
log lines, and any coverage problems. Read `ticket.md` and **every digest file in full**. Go back
to an original source only to settle a specific question.

## 1. Previous plan (`refresh` only)

Read `plan.prev.md` first: what it concluded, what was decided, what is still
open. The new plan builds on it instead of starting over.

## 2. Recall — what do we already know?

Collect 5–12 distinctive terms from the ticket and the digests: component and
screen names, table names, vendor and product names, feature words, error
text. Search:
1. `<vault>\INDEX.md` — one line per past ticket
2. `<vault>\_wiki\*.md`
3. every `*.md` under `<vault>`, excluding `jira-attachments\`, `raw\` and `inputs\` folders and this ticket

Record each real hit (ticket, file, why it is relevant). Drop coincidental
matches. A past ticket that touched the same file or table is worth more than
ten keyword matches.

## 3. Existing work

Find any work already done on this ticket: branches, commits, merged PRs,
in the repos under `{{REPOS_ROOT}}` (read-only git only). Names do not reliably
follow the ticket key: it may appear with a space, in another case, without
the prefix, or not at all. Search however makes sense: the key in its
variants, the ticket's distinctive words, recent commits on the files it
concerns. Report what you found and how you looked. If work exists, the
ticket's real state is there, not on the default branch: set that repo's
`branch` in your result block.

## 4. Write `research\context.md`

Short. Sections: **Previous plan** (refresh only: what was concluded and
decided, what is still open), **Parent and
sub-tasks** (each key, title, status, plan if any, and how it relates),
**Recall** (hits from step 2), **Existing work** (from step 3, including how
you searched), **Sources digest** (per source: what it is and what in it bears
on the ticket, with timestamps and a link to its `research\digests\<id>.md`
so research can read the full digest), **Coverage** (any source not
fully covered, from your prompt and the digests; "all sources fully covered"
if none).

Keep the **Context gathering log** that gather started, as the last section,
unchanged, and add to it:

```
**Digest:**
- `<id>`: <its log line from your prompt>

**Analyse:** <n> repos (<name> <depth>, ...), <n> recall hits, existing work: <found | none>
```

## 5. Choose repos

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
repo entirely when even a sibling is unlikely. If you already suspect "not a
bug", the primary repo still gets `full`: confirming that takes evidence.

## Return

End with the `analyse` result block in `<vault>\_system\results.md`. Keep `summary` to 2–3
sentences a PM would understand.
