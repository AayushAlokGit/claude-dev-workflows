---
ticket: PROJ-1234
title: Saved card is charged twice when checkout is retried
jira_status: To Do
type: bug
repos: [web, mobile]
areas: [checkout, payments]
tables: [payments, order_drafts]
related: ["[[PROJ-1101]]"]
planned: 2026-11-18
main_at: {web: 3f9c2a1, mobile: 8d04e7b}
confidence: medium
state: planned            # planned -> shipped | abandoned (set by /ticket-retro)
verified: 2026-11-18 — 31 claims checked, 2 issues — revised 2026-11-18 — rechecked: 0 major, 0 minor still open
---
# PROJ-1234 — Double charge on checkout retry (web)

**In one line:** Web checkout makes a new idempotency key on every submit, so
when a slow payment times out and the customer presses Pay again, the
provider sees a new payment and charges the saved card a second time.

## Recommendation
Fix in one hook (S): make the idempotency key belong to the checkout attempt
(the order draft), not to the request. Mobile already does this and is the
reference.

| Option | What | Size | Needs |
| --- | --- | --- | --- |
| **A (recommended)** | Derive the key from `orderDraft.id` in `useSubmitOrder`, so retries reuse it | S | nothing |
| B | Server-side guard in `api`: reject a second capture for the same draft within 10 min | M | api owner's review; covers every client at once |

**Rests on:**
- [confirmed] duplicate charges carry *different* idempotency keys for the
  same draft (prod query, `research/web.md` § Q2)
- [confirmed] the customer pressed Pay again after an error toast
  (`jira-attachments/retry.mp4`, frames `0m12s`, `0m19s`)
- [inferred] the first request succeeded at the provider after the client gave
  up at 15 s — no request logs were checked. Manual test step 3 observes it.

## Impact
Customers with a saved card are charged twice for one order; each case costs a
support ticket and a manual refund. 37 duplicate pairs in the last 12 months
(prod, read-only count; no personal data copied), all on web, none on mobile.
Chargebacks on any of them also cost the dispute fee.

## Analysis
`useSubmitOrder` builds the key inside the submit callback:
`web:src/features/checkout/hooks/useSubmitOrder.ts:41`
`const idempotencyKey = crypto.randomUUID()`. Every call, including a retry,
gets a fresh key, so the provider's 24 h idempotency window never applies
(provider docs: `https://docs.example-payments.com/idempotency`).

The HTTP client aborts after 15 s (`web:src/lib/http/client.ts:22`,
`timeout: 15_000`). [inferred] When capture takes longer, the first request
still completes at the provider while the browser shows "Something went wrong"
and re-enables the button (`web:src/features/checkout/components/PaymentForm.tsx:118`).
[confirmed] The video shows exactly that sequence: spinner (`0m04s`), error
toast (`0m12s`), second press (`0m19s`), confirmation page (`0m23s`).

[confirmed] Prod: every one of the 37 pairs shares an `order_draft_id` and
differs in `idempotency_key`, 16–40 s apart (query in `research/web.md`).

**What is fine**
- Double-click is not the cause: the button is disabled while pending
  (`web:src/features/checkout/components/PaymentForm.tsx:96`) [confirmed] frame
  `0m06s` shows it greyed out.
- The draft is created once per checkout visit
  (`web:src/features/checkout/hooks/useOrderDraft.ts:28`), so it is a safe
  owner for the key.
- `api` forwards the header unchanged
  (`api` not researched; [tests only] `web:src/lib/payments/__tests__/charge.test.ts:57`
  asserts the header is sent).

**Reference implementation:** mobile keys by draft —
`mobile:src/screens/Checkout/useCheckout.ts:58`
``idempotencyKey: `checkout-${draft.id}` ``. Zero duplicate pairs on mobile in
the same 12 months [confirmed] (same query, `research/mobile.md`).

## Plan
1. **Key per attempt** — `web:src/features/checkout/hooks/useSubmitOrder.ts:41`.
   Replace the per-call UUID with `checkout-${orderDraft.id}`, read from the
   draft the hook already receives. This removes the class of bug — any retry
   path (button, network retry, refresh) reuses the key — instead of hiding
   the button after a timeout.
2. **Same key, new attempt** — when the cart changes, `useOrderDraft`
   already creates a new draft (`useOrderDraft.ts:44`), so a changed order
   gets a new key. No change needed; covered by test 2.

**Siblings:**
- `web:src/features/subscriptions/hooks/useRenewNow.ts:31` — same
  `randomUUID()` pattern on "Renew now". Deferred: different flow, no
  reported duplicates; candidate ticket.
- `mobile` — already correct (reference above).
- Searched `randomUUID` and `idempotencyKey` across both repos; no others.

## Tests
- Automated (`useSubmitOrder.test.ts`): a retry after a timeout sends the same
  key; a new draft (cart changed) sends a different key.
- Manual, staging, test account with a saved test card:
  1. Add any item, go to checkout, choose the saved card.
  2. In devtools, throttle the network to "Slow 3G".
  3. Press Pay; wait for the error toast; press Pay again.
  4. Expected: one order, one charge in the provider dashboard (filter by the
     draft id). Before the fix: two charges.

## Open questions
- PM: refund the 37 existing duplicates proactively? (blocks closing the
  ticket, not the code)

## Worth knowing
- The 15 s client timeout is shorter than slow captures; a longer timeout
  alone would only make the bug rarer.
- Candidate ticket: "Renew now" has the same per-call key (`useRenewNow.ts:31`).

## Files
| Repo | Path | Role |
| --- | --- | --- |
| web | `src/features/checkout/hooks/useSubmitOrder.ts` | builds the key — the fix |
| web | `src/features/checkout/hooks/useOrderDraft.ts` | draft lifetime = key lifetime |
| web | `src/features/checkout/components/PaymentForm.tsx` | button state (two `PaymentForm.tsx` exist — this one) |
| web | `src/lib/http/client.ts` | 15 s timeout |
| web | `src/lib/payments/__tests__/charge.test.ts` | header is sent |
| web | `src/features/subscriptions/hooks/useRenewNow.ts` | deferred sibling |
| mobile | `src/screens/Checkout/useCheckout.ts` | reference implementation |

## Sources
- Research: `research/web.md` (full), `research/mobile.md` (light)
- Evidence: `jira-attachments/retry.mp4` (frames `0m04s`–`0m23s`), prod counts in `research/web.md`
- Past tickets: [[PROJ-1101]] (added saved cards; introduced `useSubmitOrder`)
