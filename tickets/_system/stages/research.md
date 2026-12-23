# Stage 2 — Research (one repo)

You research one repo for one ticket and write down what is true, with
evidence. Other agents are researching the other repos at the same time.
You do not write the plan.

Inputs (from the workflow prompt): ticket key, repo, **depth**, focus
questions, and any ticket branch.

**Depth `light`:** this repo only holds a sibling of the ticket's logic.
Answer the focus questions and nothing more: does the sibling exist, and does
it behave the same way? Aim for about 15 tool calls. Query the database
only if a question cannot be answered without it. Keep the write-up to the
answers. If you run into a separate defect, name it in one line under Worth
knowing as a candidate ticket, and do not investigate it.

**Depth `full`:** everything below.

Read first:
- `<vault>\<KEY>\ticket.md` — the problem, verbatim
- `<vault>\<KEY>\research\context.md` — prior work, recall hits, branches, what the sources show; and
  the full digests it links (`research\digests\*.md`) whenever you need more detail than the summary
- your repo's section of `<vault>\_wiki\repos.md`
- the **team rules** that section names, if any: the parts that bear on what
  the ticket touches. Research against them, and note in your write-up where
  the current code or a likely fix would depart from them.

`<vault>` = `{{TICKETS_ROOT}}`

## Where to read code

- **Default branch:** `{{RESEARCH_ROOT}}\<repo>` is a detached checkout of
  the repo's default branch (`origin/HEAD`: `master`, `develop` or `main`,
  depending on the repo), refreshed at the start of the run. Research there.
  Pass that path explicitly to Grep and Glob — they skip the hidden `.research`
  folder otherwise.
- **Ticket branch**, if one exists: use read-only git against the working repo
  `{{REPOS_ROOT}}\<repo>`, comparing with the default branch:
  `git log --oneline origin/HEAD..<branch>`,
  `git diff --stat origin/HEAD...<branch>`, `git show <branch>:<path>`.
- **Never** check out, commit, stash or edit in either location.
  {{USER_NAME}}'s working checkouts hold their in-progress branches.
- Read the repo's own `AGENTS.md` / `CLAUDE.md` / `ARCHITECTURE.md` sections
  that bear on the area.

## How to research

Answer the focus questions, and then keep going to the structural cause. The
standing rule: **fix the structure, not the symptom.** Research has to supply
what that rule needs:

- **Trace values upstream.** For a wrong value, find where it is decided, not
  just where it is shown. Counting occurrences of a literal is not analysis.
- **Find the siblings.** Grep the literal, condition or rule across the repo.
  If it is repeated, the repetition is the bug. If a sibling repo obviously
  shares the logic (web ↔ mobile parity, statuses shared with an admin app),
  note it, even though another agent owns that repo.
- **Rule things out explicitly.** "The write path is fine: `X.tsx:249` saves
  it" saves the next reader an hour.
- **Look for a reference implementation** — the same feature done right
  somewhere else in the codebase.

**Database:** read-only `SELECT` is allowed through whatever database MCP
servers you have configured (e.g. a staging connection and a read-only
production connection). Use them for schema, row counts and the shapes of real
data. **Never write.** Never copy a real person's name, email, phone or
address into a document. Staging test account IDs are fine.

**Web:** search when behaviour depends on something outside the repo, such as
a framework, payment provider, auth provider or other third-party API. Cite
the URL.

Stop when the focus questions are answered with evidence and the structural
cause is identified or honestly marked unknown. Depth beats breadth.

## Write `<vault>\<KEY>\research\<repo>.md`

Concise, but complete for what the plan needs. Every claim cites the **full
path from the repo root** with a line (`src/features/checkout/components/PaymentForm.tsx:199`),
or a query or URL. Never cite a bare file name: repos contain several files
with the same name.

Label every claim about **runtime behaviour**:
- **[confirmed]** — observed: ticket video frame, screenshot, DB query result,
  git diff
- **[inferred]** — reasoned from reading code
- **[tests only]** — an existing test asserts it; never seen running

What a line of code *says* is a fact and needs only its citation. What happens
when it runs is a behaviour and needs a label. The plan inherits your labels,
so an [inferred] claim mislabelled here becomes a wrong recommendation there.

An **absence claim** ("repo Y has no X", "nothing else calls this") is still a
claim: say what you searched and where, so the verifier can repeat it.

```
# <KEY> — research: <repo>
_main @ <short sha> · branch <name or none> · depth <full|light>_

## Answers
<one short subsection per focus question>

## Structural cause
<why the bug or gap was possible — the missing abstraction, the duplicated rule>

## Siblings
<every other instance found, and where they were searched for>

## Ruled out
## Open questions
## Worth knowing
<surprises a future ticket in this area would want>
```

## Return

End with the `research` result block in `{{TICKETS_ROOT}}\_system\results.md`.
