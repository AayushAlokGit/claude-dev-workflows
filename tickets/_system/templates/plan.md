---
ticket: {{TICKET_PREFIX}}-0000
title: <tracker summary, verbatim>
jira_status: <status at planning time>
type: bug | feature | chore | investigation
repos: [web]
areas: [checkout]
tables: [orders]
related: []
planned: YYYY-MM-DD
main_at: {web: abc1234}
confidence: high | medium | low
state: planned            # planned -> shipped | abandoned (set by /ticket-retro)
verified:                 # set by the verify stage
---
# {{TICKET_PREFIX}}-0000 — <short human title>

**In one line:** <what is wrong or wanted, and the structural reason — the
sentence a PM could repeat. e.g. "Checkout makes a new idempotency key on
every request, so a retry after a timeout charges the saved card again.">

## Recommendation
<What should happen to this ticket, sized to what it asks. Examples: "Close as
not-a-bug, citing X", "Fix in one file (S)", "Needs a PM decision before any
code". One or two sentences.>

| Option | What | Size | Needs |
| --- | --- | --- | --- |
| **A (recommended)** | <the proportionate fix> | S / M / L | <PM yes, nothing, ...> |
| B | <larger structural change research uncovered, if any> | | |

<Only list B if research found one. The Plan section below details the
recommended option only. Bigger ideas stay here as options, not in the Plan.>

**Rests on:** <the claims the recommendation depends on, each labelled. e.g.
"[confirmed] the second charge carries a different idempotency key (DB query
in research/web.md); [inferred] the first request succeeded after the client
timed out — not seen in logs". If a load-bearing claim is inferred, say what
observation would confirm it.>

## Impact
<{{IMPACT_TERMS}} terms. Who is affected, how often, what it costs. When
counting from data, state the window and pick one long enough to be
representative. Omit only for pure chores.>

## Analysis
<What happens → why, with a citation for every claim. Short code excerpt only
where it IS the argument. Then "What is fine" — what was ruled out, so the
reader does not re-check it.

Every claim about **runtime behaviour** carries one label:
- **[confirmed]** — observed: in the ticket's video/screenshot (cite the frame),
  a database query (cite it), a git diff, or a device/browser walk
- **[inferred]** — reasoned from reading code, never observed
- **[tests only]** — asserted by an existing test, never observed running

What a line of code *says* is a fact and needs only its citation. What happens
when it *runs* is a behaviour and needs a label. Never promote [inferred] to
[confirmed] without an observation.>

## Plan
1. **<change>** — `repo:path:line`. <What changes and why this is the
   structural fix, not the reported instance.>
2. ...

**Siblings:** <other places with the same literal/condition/rule. For each:
covered by this plan, or deferred with a reason. Naming a sibling is required;
fixing it is not. Fold one in only if it is the same bug in the same flow.
"None found — searched X" is an acceptable answer; silence is not.>

## Tests
- <automated: the broken case and its nearest sibling>
- <manual: exact steps on staging, account/role to use, expected result>

## Open questions
- <for PM / QA / the reporter — each one says what it blocks>

## Worth knowing
- <discoveries a future ticket would want: surprising behaviour, a gotcha, a
  wrong assumption in the ticket. These feed `_wiki/`.>

## Files
<Every file the plan cites, by full path from the repo root. In the text above,
a file may be named by its short name only if that short name is unique in
this table **and** unique in the repo. Where it is not (a repo with two
`PaymentForm.tsx` files), use the full path everywhere.>

| Repo | Path | Role |
| --- | --- | --- |
| web | `src/features/checkout/components/PaymentForm.tsx` | <why it matters> |

## Sources
- Research: `research/<repo>.md`
- Evidence: `raw/<file>` (frame `0m24s`), past tickets [[{{TICKET_PREFIX}}-0000]]
