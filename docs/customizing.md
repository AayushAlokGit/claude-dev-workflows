# Customizing for your team

Most of the setup is the config file. These are the parts you are most likely
to change by hand after installing. Edit the **installed** copies; re-running
`install.ps1` overwrites system files, so keep your changes in a fork of this
repo if you upgrade often.

## Standup format

`skills/work-standup/SKILL.md`, section "Emit the framework". The default is
one team's format (BEFORE STANDUP / MUST DO / If Time). Replace the block with
yours. Keep the rules under it: full tracker titles copied word for word,
blockers always explicit, items carried three days or more flagged, and
nothing from Tech/Evidence.

## Impact language

`impactTerms` in the config feeds every "state the impact in … terms" rule. A
B2B SaaS team might use `customer, ARR or support-load`. An internal-tools team
might use `engineer-hours or incident risk`.

## Another issue tracker

Only three places talk to JIRA: `tickets/_system/stages/gather.md` (fetch the
ticket, comments and attachments), `skills/work-standup` (titles and statuses)
and `skills/ticket-plan` (the "assigned to me" query). Swap the Atlassian MCP
calls for your tracker's MCP (Linear, GitHub Issues…). Everything else works
on markdown files.

## Repos and research depth

The analyse step picks repos from `tickets/_wiki/repos.md`: each repo's role, the
"signals" that point to it, where to start reading, and its gotchas. The
better this page is, the better repo choice gets. Retros update it. Keep
`light` depth for repos that only hold a *sibling* of the logic (web ↔ mobile
parity, say). In real use, full research on a parity repo was the most
expensive mistake.

## Databases

Research may run read-only `SELECT`s through whatever database MCP servers you
have configured (a staging connection and a read-only production one work
well). The rules (SELECT only, never copy personal data into a document) are
in `tickets/_system/stages/research.md`.

## Checkpoint cadence

`checkpointIntervalMinutes` (default 60). 120 left too much unrecorded in real
use. Below ~45 risks interrupting mid-task. Log how it feels in
`worklog/IMPROVEMENTS.md` before changing it.

## Without Notion

Leave `notion.*` empty. `/work-sync-notion` will say it isn't configured, and
nothing else depends on it. The markdown log is the source of truth.

## Other platforms

The scripts are Windows PowerShell 5.1, which is what this was built and
tested on. They avoid Windows-only APIs where they can, so PowerShell 7
(`pwsh`) on macOS/Linux is the likely path: register the hooks with `pwsh`
instead of `powershell`, and expect some fixes, mainly path separators in the
installer and skills. This is untested. Contributions welcome.

## Adding a new system

Follow the house rules both systems share:
- the simplest thing that works; correctness before token cost
- a `DESIGN.md` with a plain-language section first and a decision log last
- a short `IMPROVEMENTS.md`: one dated line per problem seen in real use,
  acting on patterns rather than single bad days
- a read-only self-check script
- never post anything under the user's name without approval
