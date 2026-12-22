---
page: repos
updated: YYYY-MM-DD
sources: <how this page was built, e.g. "Explore sweep of all repos at origin/main, <date>">
---
# Repo map

Which repo a ticket belongs to, and where research should start. Intake reads
this to pick repos; research agents read their repo's section as a starting map.
**Update it when a ticket proves it wrong** — that is how it stays true.

**How to fill it.** One section per repo in `workflows.config.json`, each with:

| Part | Holds | Used by |
| --- | --- | --- |
| Heading + 1–3 lines | what the repo is for, who uses it, the stack | intake, to tell repos apart |
| **Signals** | words in a ticket that point here: screen names, features, vendors, platforms | intake, to pick repos and depth |
| **Start here** | the folders and files where each common area lives, by full path | research, to skip the first 20 minutes |
| **Gotchas** | test/lint commands, traps, rules that bite | research and plan, to avoid wrong claims |
| **Team rules** | where the team's coding rules for this repo live, if anywhere (e.g. a shared standards repo) | research, plan and verify, to follow them |

A quick way to draft it: ask Claude to sweep each repo (README, AGENTS.md /
CLAUDE.md, top-level folders, routes) and propose a section in this shape.
Then correct it by hand, and again whenever a ticket shows it is wrong.

## Across repos

Keep these two notes; adjust them to your codebase.

- **Shared database.** If several repos use one database, schema history is
  often split across their migration folders, and no repo has the full set.
  For schema questions, query the DB (read-only) rather than trusting a
  migration folder.
- **Duplicated business rules.** Rules like order statuses, pricing, payment
  metadata or feature flags are often copied across repos. A ticket that
  changes one usually has a sibling in another — name it in the plan even when
  it is out of scope.

---

<!-- EXAMPLE — replace everything below with your own repos. -->

## api — backend services (example — replace)

Acme's backend: REST API, Postgres, background jobs, payment and email
webhooks. Node 22 + TypeScript, Fastify, Prisma.

**Signals:** API, endpoint, 500 error, webhook, cron, job, queue, payment
provider, refund, invoice, email sent / not sent, admin action, data fix.

**Start here**
- Routes: `src/routes/<area>/`
- Payments: `src/services/payments/` (provider client, webhook handler)
- Jobs: `src/jobs/`
- Schema: `prisma/schema.prisma` (but query the DB for truth)

**Gotchas**
- Tests `npm test`, typecheck `npm run typecheck`
- Amounts are dollars in the DB, cents at the payment provider
- Webhooks can fire more than once — handlers must be idempotent
- A read replica lags a few seconds — read the primary right after a write

---

## web — customer web app (example — replace)

Signup, checkout and account pages. Next.js (App Router), React Query.

**Signals:** web, browser, signup, checkout, pay button, saved card, account
page, landing page, copy change, A/B test.

**Start here**
- Checkout: `src/features/checkout/` (hooks, components)
- Account / billing: `src/features/account/billing/`
- HTTP client: `src/lib/http/client.ts`

**Gotchas**
- Two `PaymentForm.tsx` files (checkout and billing) — always cite full paths
- Tests `npm test`, lint `npm run lint`
- Customer-facing copy needs every supported language in the same PR

---

## mobile — iOS/Android app (example — replace)

React Native (Expo). Calls `api` directly. **Web parity is the norm**: most
flows mirror `web`, so a web bug often has a mobile sibling.

**Signals:** mobile, app, iOS, Android, App Store, push notification, deep
link, OTA update, native.

**Start here**
- Screens: `src/screens/<Area>/`
- Checkout: `src/screens/Checkout/`
- API client: `src/lib/api.ts`

**Gotchas**
- Port web's *structure*, not just its output
- Jest workers can exhaust RAM — cap `--maxWorkers`, run targeted paths
