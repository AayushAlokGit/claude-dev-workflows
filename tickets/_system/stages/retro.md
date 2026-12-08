# Retro — after a ticket ships

This is where the system learns. A plan by itself teaches nothing; the useful
signal is the **gap between what was planned and what actually shipped**. Run
this once the PR is merged, or when a ticket is abandoned.

`<vault>` = `{{TICKETS_ROOT}}`

## 1. Gather

- `<vault>\<KEY>\plan.md` (or the legacy entry-point document if there is no plan)
- The shipped change: `gh pr list --repo {{GITHUB_ORG}}/<repo> --state all --search "<KEY>"`,
  then `gh pr view <n> --repo {{GITHUB_ORG}}/<repo> --json title,body,files,mergedAt,reviews,comments`
  and `gh pr diff <n> --repo {{GITHUB_ORG}}/<repo>`. Do this for every repo
  in the plan's `repos:`.
- Tracker status and comments posted since the plan (read-only)
- If the worklog system is installed, recent worklog entries for this ticket:
  `{{WORKLOG_ROOT}}\daily\*.md`
- Ask {{USER_NAME}} in one question what surprised them, if anything. Keep it
  short and optional.

## 2. Write `<vault>\<KEY>\retro.md`

At most about 40 lines:

```
# <KEY> — retro
_shipped <date> · PR <links>_

## Plan vs. reality
- **Held:** <what the plan got right>
- **Missed:** <files/siblings/criteria the plan did not foresee — with the PR evidence>
- **Wrong:** <claims that turned out false>

## Surprises
## Review feedback worth remembering
## Lessons
- <each lesson is one line, phrased as a rule a future plan can follow>
```

Set `state: shipped` (or `abandoned`) in the frontmatter of `plan.md`.

## 3. Compound the knowledge

This is the step that makes the next ticket better. For each lesson, decide
where it belongs and write it there:

| Lesson is about | Goes to |
| --- | --- |
| A repo's structure, a gotcha, where to start | that repo's section of `_wiki\repos.md` |
| A product area or domain concept spanning tickets (checkout, invoicing, notifications) | the knowledge base, if one is configured (below); otherwise `_wiki\<concept>.md` — create it if it does not exist, cite the ticket |
| The workflow itself (a stage missed something, a bad repo pick) | one dated line in `<vault>\IMPROVEMENTS.md` |

Edit wiki pages in place: merge the lesson in, correct statements it
disproves, and bump `updated:`. Do not just append a changelog. A wiki page is
the current best understanding, not a history.

### Knowledge base (only if configured)

Read `knowledgeBase` in `{{WORK_ROOT}}\workflows.config.json`. If it is absent,
skip this part. If it is set, ask: **what did this ticket teach about how the
platform works?** Look at the "Wrong" claims above that were about platform
behaviour (not file locations), the root cause in the worklog, and anything
that had to be worked out because the knowledge base did not say it.

Draft zero to three items, each a fact in one or two plain sentences with its
evidence (PR, `plan.md`, `file:line`), and no client or personal names. Many
tickets teach nothing general: then propose none. Show them to {{USER_NAME}}:
"Add to the knowledge base update items? (all / pick / edit / none)". Add each
approved item as `knowledgeBase.addItemInstructions` says, if set; otherwise
run this and echo the line it prints:

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<knowledgeBase.addItemScript>" -Text "<fact>" -Evidence "<evidence>" -Ticket <KEY> -From retro [-Affects <note>]
```

This only queues the items. Never edit the knowledge base's notes here.

Update this ticket's line in `<vault>\INDEX.md` (status, one-line outcome).

Show {{USER_NAME}} the wiki diffs before finishing.
