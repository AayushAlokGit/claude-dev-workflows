---
ticket: {{TICKET_PREFIX}}-0000
title: <tracker summary, verbatim>
jira_status: <status>
assignee: <display name>
reporter: <display name>
jira_updated: <exact ISO timestamp from the tracker's `updated` field>
fetched: YYYY-MM-DD
url: {{TRACKER_SITE_URL}}/browse/{{TICKET_PREFIX}}-0000
---
# {{TICKET_PREFIX}}-0000 — <tracker summary>

## Description
<verbatim from the tracker, markdown. Do not paraphrase — this is the source
of truth the plan is checked against.>

## Comments
- **<author>, <date>:** <verbatim or trimmed; keep every decision, answer and
  scope change>

## Attachments
| File | What it shows |
| --- | --- |
| `raw/<file>` | <one line; for videos, the key frames with timestamps> |

## Links
- <linked issues, Loom (with transcript summary), Confluence, Slack threads>

## Acceptance criteria
<extracted from the description/comments as a checklist — what "done" means.
If the ticket has none, say so and infer them, marked as inferred.>
- [ ] ...
