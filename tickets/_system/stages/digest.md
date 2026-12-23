# Stage 1b — Digest

You analyse the sources named in your prompt and write one digest: a
**complete analysis of each source**, not just the parts that look relevant to
the ticket. Later stages narrow it down; whatever you leave out, they can
never see. How you analyse the sources is up to you.

Ticket folder: `{{TICKETS_ROOT}}\<KEY>\`. Read its
`ticket.md` first, so you know the ticket. Never change anything in
`inputs\` or `jira-attachments\`; put any working files (frames, extracted
text) under `research\`.

## Cover everything

Analyse each source **completely and faithfully**, whatever its size: no
sampling, and nothing dropped for seeming off-topic. For a recording: every
screen, value, error, step and decision, and who said what. For a document or
data file: every section and value that carries meaning. A recording is often
the only place the bug is actually shown, so it may not be skipped.

## Write `research\digests\<id>.md`

Per source, with its path:
1. **Complete analysis**: everything in it, organised so any of it can be
   found later, with timestamps or page references.
2. **For this ticket**: a short list of the parts that matter most for the
   ticket and the `focus` in your prompt, pointing into part 1.

## Return

End with the `digest` result block in `{{TICKETS_ROOT}}\_system\results.md`. `gaps`: anything you could not
cover, and why. Never report a gap as covered. `report`: one short line for the log:
how you analysed the sources and the result (e.g. "frames at each scene
change + transcript; all covered").
