---
name: ticket-retro
description: After a ticket ships (or is abandoned), compare its plan with what actually merged, write retro.md, and fold the lessons into the tickets wiki so future plans improve. Use when the user types /ticket-retro <KEY>, or says a ticket has shipped/merged and asks to close it out.
---

# Ticket retro

The learning half of the ticket workflow. `/ticket-plan` produces plans; this
skill measures them against reality and writes down what the next plan
should know.

Vault: `{{TICKETS_ROOT}}`

Takes one ticket key. If none is given, ask which ticket. To suggest
candidates, list tickets whose `plan.md` has `state: planned` and whose
tracker status is Done — shipped in the tracker, but no retro yet.

Follow `{{TICKETS_ROOT}}\_system\stages\retro.md` exactly. PRs are found with
`gh pr list --repo {{GITHUB_ORG}}/<repo> --state all --search "<KEY>"` for each
repo in the plan's `repos:`. It runs inline, not as a workflow: it concerns
one ticket and needs the user in the loop for the "what surprised you"
question and for approving the wiki edits.

Read-only toward the tracker and GitHub. It never comments, transitions or
approves anything.

Finish by showing:
- the `retro.md` lessons
- each wiki page changed, with a short diff summary
- the knowledge base update items added, if a knowledge base is configured
- the updated INDEX line
