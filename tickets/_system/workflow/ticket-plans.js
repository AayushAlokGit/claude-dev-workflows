export const meta = {
  name: 'ticket-plans',
  description: 'Research tracker tickets in parallel and write a verified plan.md for each',
  whenToUse: 'Run by the /ticket-plan skill with args {tickets, date, repos}',
  phases: [
    { title: 'Gather', detail: 'ticket, list sources, decide which get their own agent' },
    { title: 'Digest', detail: 'the digest agents gather decided on, in parallel' },
    { title: 'Analyse', detail: 'recall, existing work, context.md, repo choice' },
    { title: 'Research', detail: 'one agent per relevant repo, in parallel' },
    { title: 'Plan', detail: 'write plan.md' },
    { title: 'Verify', detail: 'skeptical check of every claim; revise -> recheck, max 2 rounds' },
  ],
}

// Orchestration only. What each agent does lives in _system\stages\*.md, so the
// procedure can be edited as markdown without touching this file.
// VAULT is filled in by install.ps1. REPOS comes from args.repos (the REPOS:
// line ticket-research-trees.ps1 prints), falling back to config's repos list.
const VAULT = {{TICKETS_ROOT_JSON}}
const STAGE = name => `${VAULT}\\_system\\stages\\${name}.md`

const { tickets, date, repos } = args || {}
const REPOS = Array.isArray(repos) && repos.length ? repos : {{REPOS_JSON}}
if (!Array.isArray(tickets) || !tickets.length || !date) {
  throw new Error('args must be {tickets: ["<KEY>"], date: "YYYY-MM-DD", repos?: string[]}')
}

const STR = { type: 'string' }
const STRS = { type: 'array', items: STR }

const GATHER = {
  type: 'object',
  properties: {
    mode: { type: 'string', enum: ['new', 'refresh'], description: 'refresh = plan.md existed and was backed up to plan.prev.md' },
    title: STR,
    jiraStatus: STR,
    related: { type: 'array', items: STR, description: 'parent, sub-tasks and linked tickets: "KEY - title - status - plan: yes/no - how it relates"' },
    sources: {
      type: 'array',
      description: 'every source: jira-attachments, inputs (recursive), loom links',
      items: {
        type: 'object',
        properties: {
          path: { type: 'string', description: 'relative to the ticket folder, e.g. inputs/walkthrough.mp4, or loom:<url>' },
          kind: { type: 'string', enum: ['image', 'video', 'audio', 'document', 'text', 'loom', 'other'] },
          sizeBytes: { type: 'integer' },
          pairedWith: { type: 'string', description: 'the transcript of this recording, or the recording of this transcript' },
        },
        required: ['path', 'kind'],
      },
    },
    coveredByGather: { type: 'array', items: STR, description: 'tiny sources gather digested itself into research/digests/gather.md' },
    digests: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          id: STR,
          sources: STRS,
          goal: STR,
        },
        required: ['id', 'sources', 'goal'],
      },
    },
    problems: STRS,
  },
  required: ['mode', 'title', 'sources', 'coveredByGather', 'digests'],
}

const DIGEST = {
  type: 'object',
  properties: {
    covered: STRS,
    gaps: STRS,
    report: { type: 'string', description: 'one short line for the context log: how the sources were analysed, and the result' },
  },
  required: ['covered', 'gaps', 'report'],
}

const ANALYSE = {
  type: 'object',
  properties: {
    kind: { type: 'string', enum: ['bug', 'feature', 'chore', 'investigation'] },
    summary: STR,
    recall: STRS,
    repos: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          name: REPOS.length ? { type: 'string', enum: REPOS } : STR,
          depth: { type: 'string', enum: ['full', 'light'], description: 'full = the problem lives here; light = sibling/parity check only' },
          why: STR,
          branch: STR,
          questions: STRS,
        },
        required: ['name', 'depth', 'why', 'questions'],
      },
    },
  },
  required: ['kind', 'summary', 'repos'],
}

const RESEARCH = {
  type: 'object',
  properties: {
    structuralCause: STR,
    keyFiles: STRS,
    siblings: STRS,
    openQuestions: STRS,
    confidence: { type: 'string', enum: ['high', 'medium', 'low'] },
  },
  required: ['structuralCause', 'keyFiles', 'confidence'],
}

const PLAN = {
  type: 'object',
  properties: {
    oneLine: { type: 'string', description: "The plan's In one line sentence, verbatim - never a summary of your edits" },
    lines: { type: 'integer', description: 'Line count of plan.md excluding frontmatter' },
    confidence: { type: 'string', enum: ['high', 'medium', 'low'] },
    openQuestions: STRS,
    nextStep: { type: 'string', description: 'The single next action for the engineer, from the Recommendation - becomes a worklog TODO' },
    blockers: {
      type: 'array',
      description: 'Open questions that block something - each becomes a worklog BLOCKER. Empty if none block.',
      items: {
        type: 'object',
        properties: { waitingOn: STR, question: STR, blocks: STR },
        required: ['waitingOn', 'question', 'blocks'],
      },
    },
  },
  required: ['oneLine', 'lines', 'confidence', 'nextStep', 'blockers'],
}

const VERDICT = {
  type: 'object',
  properties: {
    verdict: { type: 'string', enum: ['pass', 'revise'] },
    claimsChecked: { type: 'integer' },
    issues: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          severity: { type: 'string', enum: ['major', 'minor'] },
          claim: STR,
          finding: STR,
        },
        required: ['severity', 'claim', 'finding'],
      },
    },
  },
  required: ['verdict', 'claimsChecked', 'issues'],
}

const head = key => `Ticket ${key}. Today is ${date}. Ticket folder: ${VAULT}\\${key}\\`

// One very short line per ticket per phase: logged live and returned in `reports`.
const report = (ctx, text) => { const line = `${ctx.key} ${text}`; ctx.reports.push(line); log(line) }
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`

// Every source must reach gather or a digest agent. Plain code, so a gap can't be talked away.
const unassigned = g => {
  const assigned = new Set([...(g.coveredByGather || []), ...g.digests.flatMap(d => d.sources)])
  return g.sources.filter(s => !assigned.has(s.path)).map(s => `${s.path}: not given to any digest`)
}

const digestPrompt = (key, g, d) => {
  const pairs = g.sources.filter(s => d.sources.includes(s.path) && s.pairedWith).map(s => `${s.path} <-> ${s.pairedWith}`)
  return `${head(key)}\nDigest id: ${d.id}\nSources:\n${d.sources.map(s => `- ${s}`).join('\n')}\n` +
    (pairs.length ? `Recording/transcript pairs: ${pairs.join('; ')}\n` : '') +
    `Goal: ${d.goal}\n\nRead and follow ${STAGE('digest')}.`
}

const results = await pipeline(
  tickets,

  // Context gathering = Gather -> Digest -> Analyse. Its product is research\context.md,
// which ends with a short log from each of the three steps.
// Gather: fetch the ticket, list every source, decide which get their own agent.
  async key => {
    const ctx = { key, reports: [] }
    const g = await agent(
      `${head(key)}\nRead and follow ${STAGE('gather')}.`,
      { label: `gather:${key}`, phase: 'Gather', schema: GATHER },
    )
    if (!g) return { key, status: 'failed', stage: 'gather' }
    const coverage = unassigned(g)
    report(ctx, `gather: ${g.mode}, ${plural(g.sources.length, 'source')}, ${plural(g.digests.length, 'digest agent')}` +
      (coverage.length ? `, ${coverage.length} not assigned` : ''))
    return { ...ctx, status: 'running', gather: g, problems: [...(g.problems || []), ...coverage] }
  },

  // Digest: run exactly the agents gather planned. A failed agent is retried once.
  async ctx => {
    if (ctx.status !== 'running') return ctx
    const { key, gather: g } = ctx
    const run = (d, attempt) => agent(digestPrompt(key, g, d),
      { label: `digest${attempt}:${key}:${d.id}`, phase: 'Digest', schema: DIGEST })
    const digests = await parallel(g.digests.map(d => async () => {
      const r = (await run(d, '')) || (await run(d, '-retry'))
      return { id: d.id, sources: d.sources, result: r }
    }))
    const problems = [...ctx.problems]
    for (const d of digests) {
      if (!d.result) problems.push(`digest ${d.id} failed twice: ${d.sources.join(', ')} not analysed`)
      else problems.push(...d.result.gaps.map(gap => `digest ${d.id}: ${gap}`))
    }
    const done = digests.filter(d => d.result).length
    report(ctx, `digest: ${done}/${digests.length} done, ` + (problems.length ? plural(problems.length, 'gap') : 'all sources covered'))
    const files = digests.filter(d => d.result).map(d => `research\\digests\\${d.id}.md`)
    if ((g.coveredByGather || []).length) files.unshift('research\\digests\\gather.md')
    const logLines = digests.map(d => `\`${d.id}\`: ${d.result ? d.result.report : 'failed twice'}`)
    return { ...ctx, digestFiles: files, logLines, problems }
  },

  // Analyse: recall, existing work, context.md, repo choice - from the digests.
  async ctx => {
    if (ctx.status !== 'running') return ctx
    const { key, gather: g, digestFiles, logLines, problems } = ctx
    const a = await agent(
      `${head(key)}\nMode: ${g.mode}\n` +
      `Related tickets:\n${(g.related || []).map(r => `- ${r}`).join('\n') || '- none'}\n` +
      `Digest files:\n${digestFiles.map(f => `- ${f}`).join('\n') || '- none (no sources)'}\n` +
      `Digest log lines:\n${logLines.map(l => `- ${l}`).join('\n') || '- none'}\n` +
      `Coverage problems:\n${problems.map(p => `- ${p}`).join('\n') || '- none'}\n` +
      `Available repos: ${REPOS.join(', ') || 'none'}.\n\nRead and follow ${STAGE('analyse')}.`,
      { label: `analyse:${key}`, phase: 'Analyse', schema: ANALYSE },
    )
    if (!a) return { ...ctx, status: 'failed', stage: 'analyse' }
    report(ctx, `analyse: ${a.kind}, ${plural(a.repos.length, 'repo')}` +
      (a.repos.length ? ` (${a.repos.map(r => `${r.name} ${r.depth}`).join(', ')})` : '') +
      `, ${plural((a.recall || []).length, 'recall hit')}`)
    const intake = { mode: g.mode, title: g.title, jiraStatus: g.jiraStatus, sourcesReviewed: g.sources.length, ...a }
    return { ...ctx, intake }
  },

  async ctx => {
    if (ctx.status !== 'running') return ctx
    const { key, intake } = ctx
    const research = await parallel(intake.repos.map(r => () =>
      agent(
        `${head(key)}\nRepo: ${r.name}\nDepth: ${r.depth || 'full'}\nTicket branch: ${r.branch || 'none'}\n` +
        `Focus questions:\n${r.questions.map(q => `- ${q}`).join('\n')}\n\n` +
        `Read and follow ${STAGE('research')}.`,
        { label: `research:${key}:${r.name}`, phase: 'Research', schema: RESEARCH },
      ).then(res => res && { repo: r.name, ...res })))
    const done = research.filter(Boolean)
    const missing = intake.repos.map(r => r.name).filter(n => !done.some(d => d.repo === n))
    report(ctx, `research: ${done.length}/${intake.repos.length} done` +
      (done.length ? ` (${done.map(d => `${d.repo} ${d.confidence}`).join(', ')})` : '') +
      (missing.length ? `, failed: ${missing.join(', ')}` : ''))
    if (intake.repos.length && !done.length) return { ...ctx, status: 'failed', stage: 'research' }
    return { ...ctx, research: done, missing }
  },

  async ctx => {
    if (ctx.status !== 'running') return ctx
    const { key, intake, research, missing } = ctx
    const plan = await agent(
      `${head(key)}\nMode: ${intake.mode}\n` +
      `Researched: ${research.map(r => `research\\${r.repo}.md`).join(', ') || 'no repos (investigation only)'}\n` +
      (missing.length ? `Research FAILED for: ${missing.join(', ')} - list this under Open questions.\n` : '') +
      (ctx.problems.length ? `Sources NOT fully covered (see research\\context.md, Coverage) - list this under Open questions:\n${ctx.problems.map(p => `- ${p}`).join('\n')}\n` : '') +
      `\nRead and follow ${STAGE('plan-writer')}.`,
      { label: `plan:${key}`, phase: 'Plan', schema: PLAN },
    )
    if (!plan) return { ...ctx, status: 'failed', stage: 'plan' }
    report(ctx, `plan: ${plan.lines} lines, ${plan.confidence} confidence, ${plural(plan.blockers.length, 'blocker')}`)
    return { ...ctx, plan }
  },

  async ctx => {
    if (ctx.status !== 'running') return ctx
    const { key, intake, plan } = ctx
    const branches = intake.repos.filter(r => r.branch).map(r => `${r.name}: ${r.branch}`).join('; ') || 'none'
    const list = issues => issues.map((i, n) => `${n + 1}. [${i.severity}] ${i.claim}\n   Finding: ${i.finding}`).join('\n')

    const first = await agent(
      `${head(key)}\nMode: verify\nPlan: ${VAULT}\\${key}\\plan.md\nTicket branches: ${branches}\n\n` +
      `Read and follow ${STAGE('verify')}.`,
      { label: `verify:${key}`, phase: 'Verify', schema: VERDICT },
    )

    // Revise, then recheck the revision - a fix can introduce a new error. Bounded
    // at MAX_ROUNDS; whatever is still wrong after that is reported, not hidden.
    const MAX_ROUNDS = 2
    let final = plan
    let latest = first
    let rounds = 0
    while (latest && latest.verdict === 'revise' && rounds < MAX_ROUNDS) {
      rounds++
      const again = await agent(
        `${head(key)}\nMode: revise\nThe verifier found these problems in plan.md:\n${list(latest.issues)}\n\n` +
        `Read and follow ${STAGE('plan-writer')} (revise mode). ` +
        `Afterwards append " - revised ${date}" to the frontmatter \`verified:\` line.`,
        { label: `revise${rounds}:${key}`, phase: 'Verify', schema: PLAN },
      )
      if (!again) break
      final = again
      latest = await agent(
        `${head(key)}\nMode: recheck\nPlan: ${VAULT}\\${key}\\plan.md\nTicket branches: ${branches}\n` +
        `Earlier findings the revision was meant to fix:\n${list(latest.issues)}\n\n` +
        `Read and follow ${STAGE('verify')} (recheck mode).`,
        { label: `recheck${rounds}:${key}`, phase: 'Verify', schema: VERDICT },
      )
    }
    const unresolved = latest ? latest.issues.filter(i => i.severity === 'major') : []
    const majorFound = first ? first.issues.filter(i => i.severity === 'major').length : 0
    const verdict = !first ? 'not run' : unresolved.length ? 'unresolved' : 'pass'
    report(ctx, `verify: ${verdict}` + (first ? `, ${first.claimsChecked} claims, ${plural(majorFound, 'major')} found` : '') +
      (rounds ? `, ${plural(rounds, 'revision round')}` : '') + (unresolved.length ? `, ${unresolved.length} still open` : ''))

    return {
      key,
      status: 'planned',
      mode: intake.mode,
      title: intake.title,
      jiraStatus: intake.jiraStatus,
      kind: intake.kind,
      summary: intake.summary,
      repos: intake.repos.map(r => `${r.name} (${r.depth || 'full'})`),
      oneLine: final.oneLine,
      lines: final.lines,
      confidence: final.confidence,
      openQuestions: final.openQuestions || [],
      nextStep: final.nextStep,
      blockers: final.blockers || [],
      verdict,
      claimsChecked: first ? first.claimsChecked : 0,
      majorFound,
      revisionRounds: rounds,
      unresolved: unresolved.map(i => `${i.claim} - ${i.finding}`),
      recall: intake.recall || [],
      sourcesReviewed: intake.sourcesReviewed,
      attachmentProblems: ctx.problems,
      reports: ctx.reports,
    }
  },
)

return results.map((r, i) => r || { key: tickets[i], status: 'failed', stage: 'unknown' })
