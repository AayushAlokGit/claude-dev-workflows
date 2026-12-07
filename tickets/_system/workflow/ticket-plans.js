export const meta = {
  name: 'ticket-plans',
  description: 'Research tracker tickets in parallel and write a verified plan.md for each',
  whenToUse: 'Run by the /ticket-plan skill with args {tickets, date, refresh}',
  phases: [
    { title: 'Intake', detail: 'ticket, attachments, video frames, recall, repo choice' },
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

const { tickets, date, refresh = false, repos } = args || {}
const REPOS = Array.isArray(repos) && repos.length ? repos : {{REPOS_JSON}}
if (!Array.isArray(tickets) || !tickets.length || !date) {
  throw new Error('args must be {tickets: ["PROJ-1234"], date: "YYYY-MM-DD", refresh?: boolean, repos?: string[]}')
}

const STR = { type: 'string' }
const STRS = { type: 'array', items: STR }

const INTAKE = {
  type: 'object',
  properties: {
    mode: { type: 'string', enum: ['new', 'refresh', 'legacy', 'skip'] },
    skipReason: STR,
    jiraChanged: { type: 'boolean', description: 'skip mode only: JIRA updated is later than ticket.md jira_updated' },
    title: STR,
    jiraStatus: STR,
    kind: { type: 'string', enum: ['bug', 'feature', 'chore', 'investigation'] },
    summary: STR,
    attachmentsReviewed: { type: 'integer' },
    attachmentProblems: STRS,
    recall: STRS,
    repos: {
      type: 'array',
      maxItems: 3,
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
  required: ['mode', 'title', 'summary', 'repos'],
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

const results = await pipeline(
  tickets,

  async key => {
    const intake = await agent(
      `${head(key)}\nRead and follow ${STAGE('intake')}.\nRefresh requested: ${refresh}.\nAvailable repos: ${REPOS.join(', ') || 'none'}.`,
      { label: `intake:${key}`, phase: 'Intake', schema: INTAKE },
    )
    if (!intake) return { key, status: 'failed', stage: 'intake' }
    if (intake.mode === 'skip') {
      return { key, status: 'skipped', title: intake.title, reason: intake.skipReason, jiraChanged: Boolean(intake.jiraChanged) }
    }
    return { key, status: 'running', intake }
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
    if (missing.length) log(`${key}: research failed for ${missing.join(', ')} - plan will say so`)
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
      `\nRead and follow ${STAGE('plan-writer')}.`,
      { label: `plan:${key}`, phase: 'Plan', schema: PLAN },
    )
    if (!plan) return { ...ctx, status: 'failed', stage: 'plan' }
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
    if (unresolved.length) log(`${key}: ${unresolved.length} major issue(s) still open after ${rounds} revision round(s) - see report`)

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
      verdict: !first ? 'not run' : unresolved.length ? 'unresolved' : 'pass',
      claimsChecked: first ? first.claimsChecked : 0,
      majorFound: first ? first.issues.filter(i => i.severity === 'major').length : 0,
      revisionRounds: rounds,
      unresolved: unresolved.map(i => `${i.claim} - ${i.finding}`),
      recall: intake.recall || [],
      attachmentProblems: intake.attachmentProblems || [],
    }
  },
)

return results.map((r, i) => r || { key: tickets[i], status: 'failed', stage: 'unknown' })
