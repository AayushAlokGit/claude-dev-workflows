# Result blocks

Every agent in `/ticket-plan` ends its work with one short block of plain
`label: value` lines: the block for its phase, below. The details live in the
files the agent wrote (`context.md`, the digests, `research\<repo>.md`,
`plan.md`); the block carries only what the next phase and the final report
need. Write `none` for an empty list. Nothing comes after the block.

## gather

```
mode: <new | refresh>
title: <ticket title>
status: <tracker status>
related:
- <KEY> <title> (<status>, plan: <yes | no>): <how it relates>
agents:
- <id>: <source path>, <source path> | focus: <what matters most for this ticket>
problems:
- <a source that could not be obtained or opened, and why>
```

## digest

```
report: <one short line for the log: how you analysed the sources, and the result>
gaps:
- <anything not covered, and why>
```

## analyse

```
kind: <bug | feature | chore | investigation>
summary: <2-3 sentences a PM would understand>
repos:
- <repo> (<full | light>[, branch: <branch>]): <why>
  - <focus question>
recall:
- <file or ticket>: <why it is relevant>
```

## research

```
confidence: <high | medium | low>
cause: <the structural cause, one sentence>
```

## plan

```
one line: <the plan's "In one line" sentence, verbatim>
confidence: <high | medium | low>
lines: <line count of plan.md without frontmatter>
next step: <the single next action for the engineer>
blockers:
- <who>: <question> (blocks <what>)
```

## verify

```
verdict: <pass | revise>
claims checked: <n>
issues:
- [<major | minor>] <claim> | <finding>
```
