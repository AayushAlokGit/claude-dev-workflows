# Stage 1b — Digest

You analyse the sources named in your prompt for one ticket and write one
digest. How you analyse them is up to you.

Ticket folder: `{{TICKETS_ROOT}}\<KEY>\`. Read its
`ticket.md` first, so you know what matters. Never change anything in
`inputs\` or `jira-attachments\`; put any working files (frames, extracted
text) under `research\`.

## Cover everything critical

Capture **all the critical information** in your sources for this ticket,
whatever their size: no sampling. A recording is often the only place the bug
is actually shown, so it may not be skipped.

## Write `research\digests\<id>.md`

Per source: what it is, then everything in it that bears on the ticket, with
timestamps or page references and its path, so later stages can open the
original.

## Return

End with the `digest` result block in `{{TICKETS_ROOT}}\_system\results.md`. `gaps`: anything you could not
cover, and why. Never report a gap as covered. `report`: one short line for the log:
how you analysed the sources and the result (e.g. "frames at each scene
change + transcript; all covered").
