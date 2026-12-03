---
name: work-sync-notion
description: Push a consolidated daily work log to a Notion "Daily Work Log" database. Looks for the consolidated file produced by /work-checkout; if it does not exist, does nothing. Use when the user types /work-sync-notion or asks to sync the worklog to Notion.
---

# Sync to Notion

Push a consolidated daily log to Notion. On demand only — never automatically,
and never as part of checkout. Optional: the worklog is complete without it.

## 0. Is Notion configured?

Database: `{{NOTION_DATABASE_URL}}`
Data source: `{{NOTION_DATA_SOURCE_ID}}`

If either value above is empty (or still reads as a `{{...}}` placeholder),
**stop** and say:

> Notion is not configured for the worklog. Add `notion.databaseUrl` and
> `notion.dataSourceId` to the config and re-run `install.ps1`.

Do not search the workspace for a database to use instead.

## 1. Find the file

Root: `{{WORKLOG_ROOT}}`

Target `daily\<YYYY-MM-DD>.md`. Default to today; use the date given as an
argument (e.g. `/work-sync-notion 2026-01-15`) to backfill.

**If the file does not exist, do nothing.** Say:

> No consolidated log for `<date>` — run `/work-checkout` first.

Do not build one from the raw session files. Do not sync a partial day. This
skill only ever mirrors what checkout has already produced.

## 2. Target database

The database must have these properties (create them once, by hand, in Notion):

| Property | Type | Value |
|---|---|---|
| `Name` | title | `Daily Work Log — Thu 15 Jan 2026` |
| `Date` | date | the ISO date |
| `Tickets` | text | comma-separated ticket keys, e.g. `{{TICKET_PREFIX}}-1234, {{TICKET_PREFIX}}-1240` |
| `Blockers` | text | one line, or empty if none |

If a property is missing or has a different type, stop and name it rather than
writing a partial row.

Write the date via the expanded form: `date:Date:start` as the ISO date, with
`date:Date:is_datetime` set to `0`.

## 3. Create or update

Query the data source filtered on the `Date` property for that date.

- **Found** → update that page in place with `notion-update-page`
- **Not found** → create one with `notion-create-pages`, parent
  `data_source_id: {{NOTION_DATA_SOURCE_ID}}`

Keyed by date, so repeated runs update one row rather than creating duplicates.

Title: `Daily Work Log — <ddd d MMM yyyy>`, so rows are readable in a list.

Page body: the markdown file's content, minus its `#` title line, since Notion
renders the title from the title property and would otherwise show it twice.

## 4. Formatting

The log is already written in Notion-safe markdown. Pass it through unchanged —
do not reformat, and do not introduce tables or callouts. `- [ ]` items must
arrive as real Notion checkboxes; if they render as plain text, the markdown was
altered in transit.

## 5. Report

Give the Notion page URL, and say whether a row was created or updated. If the
day held nothing worth syncing (no tickets, no TODOs), say so rather than
creating an empty row.
