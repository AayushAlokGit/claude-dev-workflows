# Daily Work Log — Thu 15 Jan 2026

## Summary
- Found and fixed why profile changes sometimes don't save; fix is in review
- Order export now handles the new CSV layout from the warehouse; two of four formats done
- Waiting on product for the date rule before the export can ship

---

## Tickets

### PROJ-1234 — Save button on the profile page sometimes does nothing
- **State:** Code Review
- **Did:** Found why Save sometimes does nothing: after switching tabs, the
  form still points at the previous record. Fixed it and proved it on staging
  with the steps from the bug report. Added a test that fails without the fix
- **Impact:** Customers think their changes saved when they didn't — support
  tickets and repeat edits, roughly 40 a week
- **Next:** Address review comments and ship with the form speed-up (PROJ-1201)
- **Tech:** `useProfileForm` captured the record ID in a stale closure, so
  submit no-oped after a tab switch. Now reads the ID at submit time
- **Evidence:** PR #123 · `web/src/profile/useProfileForm.ts:88` · plan: tickets\PROJ-1234\plan.md
- **Blocked by:** —

### PROJ-1240 — Order export rejects the warehouse's new CSV layout
- **State:** In Progress
- **Did:** Export now accepts two of the four new file layouts; tested on a
  copy of last week's real files (tests and sample data only, not yet on staging)
- **Impact:** Orders from the new warehouse are not reaching fulfilment —
  shipping delays and refund requests once it goes live
- **Next:** Finish the remaining two layouts, then run on staging
- **Tech:** Parser keyed columns by position; switched to header names. The
  two remaining layouts quote dates differently
- **Evidence:** branch `proj-1240-csv-headers` · `api/src/export/parse.ts:41`
- **Blocked by:** Sam (product): which date to use when the file has both
  "shipped" and "dispatched" columns

---

## Other work
- Reviewed a teammate's PR on the onboarding flow

## Discovered
- Customers who change their email can't log in with the old one for up to an
  hour; the login cache holds the previous address. Not yet ticketed

---

## TODOs
- [x] Reply on PROJ-1234 review thread
- [x] Ask Sam about the export date rule
- [ ] Ticket the login-cache issue from Discovered

## Carried to tomorrow
- PROJ-1240: remaining two CSV layouts (carried 1 day)
- Ticket the login-cache issue
