# Ticket index

One line per ticket ever worked. The intake stage searches this first, so a
new ticket can find old ones touching the same area. Maintained by
`/ticket-plan` (adds and refreshes lines) and `/ticket-retro` (marks shipped).
Newest first.

Format: `- **KEY** · tracker status · repos · one line — what it is and why → entry doc`

Write the one line for a future you searching by keyword: name the screen,
table, component and the structural cause, not just the symptom. Example
(delete it once you have real lines):

- **PROJ-1234** · To Do · web, mobile (light) · Saved card charged twice when checkout is retried after a timeout: `useSubmitOrder` makes a new idempotency key per request instead of per checkout attempt; mobile already keys by draft id. Plan: key from the order draft (S) → [plan](PROJ-1234/plan.md)
