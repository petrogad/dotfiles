export const meta = {
  name: 'review-pr',
  description: 'Review a PR with read-only reviewer agents per area, refute each finding, keep what holds',
  whenToUse: 'Started by the review-issue-pr skill for a PR too large or risky to review inline. Needs args: repo, pr, head, worktree, diffFile, context, areas.',
  phases: [
    { title: 'Review', detail: 'one reviewer agent per area of the change' },
    { title: 'Refute', detail: 'one refuter agent per finding' },
    { title: 'Verdict', detail: 'keep what holds, rank by severity (no agent)' },
  ],
}

// args: { repo: 'owner/name', pr: 12, head: '<sha>', worktree: '/abs/path', diffFile: '/abs/file.diff',
//         context: 'requirements or PR description', areas: [{ name: 'hooks', files: ['a', 'b'] }] }
const a = args || {}
for (const key of ['repo', 'pr', 'head', 'worktree', 'diffFile', 'context', 'areas']) {
  if (a[key] === undefined || a[key] === null || a[key] === '') throw new Error(`review-pr: missing args.${key}`)
}
if (!Array.isArray(a.areas) || a.areas.length < 1 || a.areas.length > 5) {
  throw new Error(`review-pr: args.areas must list 1 to 5 areas, got ${Array.isArray(a.areas) ? a.areas.length : typeof a.areas}`)
}
for (const area of a.areas) {
  if (!area.name || !Array.isArray(area.files) || area.files.length === 0) {
    throw new Error(`review-pr: every area needs a name and a non-empty files list: ${JSON.stringify(area)}`)
  }
}

const SEVERITY = ['must', 'should', 'nice']
const FINDINGS = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          title: { type: 'string', description: 'short plain-English name of the problem' },
          file: { type: 'string', description: 'path relative to the worktree root' },
          line: { type: 'string', description: 'line or range in the head version, e.g. "40" or "40-52"' },
          severity: { type: 'string', enum: SEVERITY, description: 'must = blocks the merge; should = real risk or waste; nice = small gain' },
          claim: { type: 'string', description: 'what is wrong, in one or two sentences' },
          failure_scenario: { type: 'string', description: 'the concrete input or situation and the wrong result it leads to' },
          evidence: { type: 'string', description: '"read" or "inferred", then what you read or how you reasoned' },
          fix: { type: 'string', description: 'the smallest fix that works, as a direction' },
        },
        required: ['title', 'file', 'line', 'severity', 'claim', 'failure_scenario', 'evidence', 'fix'],
      },
    },
    not_checked: { type: 'string', description: 'what mattered in your area that you could not check (e.g. tests to run), or ""' },
  },
  required: ['findings', 'not_checked'],
}
const VERDICT = {
  type: 'object',
  properties: {
    holds: { type: 'boolean' },
    reason: { type: 'string', description: 'one or two sentences: what you followed and what stops or confirms it' },
    correction: { type: 'string', description: 'if it holds but is misdescribed (line, severity, cause): the correction; else ""' },
    severity: { type: 'string', enum: SEVERITY, description: 'the severity you would give it' },
  },
  required: ['holds', 'reason', 'correction', 'severity'],
}

const shared = `PR ${a.repo}#${a.pr} at head ${a.head}.
Worktree (read files here): ${a.worktree}
Full diff of the PR: ${a.diffFile}
What the change must do:
${a.context}

You are read-only: report, never change anything.`

const reviewPrompt = (area) => `${shared}

Your area is "${area.name}". Review these changed files, and the callers, interfaces and tests you
need to judge them:
${area.files.map((f) => `- ${f}`).join('\n')}

Read the diff for these files first. Apply the review-rubric skill (it is loaded) to this area only;
other reviewers have the other files. Return every finding that meets the rubric's bar, or none.`

const refutePrompt = (f, area) => `${shared}

A reviewer of the "${area.name}" area raised this finding. Try to disprove it.

Title: ${f.title}
Where: ${f.file}:${f.line}
Severity given: ${f.severity}
Claim: ${f.claim}
Failure case: ${f.failure_scenario}
Reviewer's evidence: ${f.evidence}
Proposed fix: ${f.fix}`

const reviewed = []
const results = await pipeline(
  a.areas,
  (area) => agent(reviewPrompt(area), { agentType: 'reviewer', schema: FINDINGS, label: `review:${area.name}`, phase: 'Review' }),
  (review, area) => {
    if (!review) throw new Error(`reviewer for "${area.name}" returned nothing`)
    reviewed.push({ area: area.name, raised: review.findings.length, not_checked: review.not_checked })
    log(`${area.name}: ${review.findings.length} finding(s)`)
    return parallel(review.findings.map((f, i) => () =>
      agent(refutePrompt(f, area), { agentType: 'refuter', schema: VERDICT, label: `refute:${area.name}:${i + 1}`, phase: 'Refute' })
        .catch(() => null) // a throw (e.g. the budget ceiling) leaves the finding unjudged, not lost
        .then((v) => ({ ...f, area: area.name, verdict: v }))))
  },
)

phase('Verdict')
const failedAreas = a.areas.filter((_, i) => results[i] === null).map((area) => area.name)
const all = results.filter(Boolean).flat().filter(Boolean)
const unjudged = all.filter((f) => !f.verdict)
const judged = all.filter((f) => f.verdict)
const kept = judged
  .filter((f) => f.verdict.holds)
  .map((f) => ({ ...f, severity: f.verdict.severity }))
  .sort((x, y) => SEVERITY.indexOf(x.severity) - SEVERITY.indexOf(y.severity))
const refuted = judged.filter((f) => !f.verdict.holds)
if (failedAreas.length) log(`no review for: ${failedAreas.join(', ')}`)
if (unjudged.length) log(`${unjudged.length} finding(s) had no refuter verdict; returned as unjudged`)
log(`kept ${kept.length} of ${all.length}; refuted ${refuted.length}`)

return {
  stages: {
    review: { agents: a.areas.length, areas: reviewed, failed_areas: failedAreas },
    refute: { agents: all.length, held: kept.length, refuted: refuted.length, no_verdict: unjudged.length },
    verdict: { kept: kept.length },
  },
  kept,
  refuted: refuted.map((f) => ({ title: f.title, file: f.file, line: f.line, area: f.area, reason: f.verdict.reason })),
  unjudged,
}
