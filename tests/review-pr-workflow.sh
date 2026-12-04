#!/usr/bin/env bash
# Self-check for universal/.claude/workflows/review-pr.js: runs the script under node with stub
# agent()/pipeline()/parallel() and checks arg validation and the Verdict stage (keep what holds,
# take the refuter's severity, rank must > should > nice, report failed areas). No real agents.
#   bash tests/review-pr-workflow.sh
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="$root/universal/.claude/workflows/review-pr.js"
command -v node >/dev/null || { echo "node not installed; skipping"; exit 0; }

node - "$script" <<'EOF'
const fs = require('fs')
const body = fs.readFileSync(process.argv[2], 'utf8').replace(/^export const meta/m, 'const meta')
const run = new Function('args', 'agent', 'pipeline', 'parallel', 'log', 'phase', `return (async () => {${body}})()`)

// Stubs with the Workflow API's documented semantics: a throwing stage or thunk becomes null.
const parallel = (thunks) => Promise.all(thunks.map((t) => Promise.resolve().then(t).catch(() => null)))
const pipeline = (items, ...stages) => Promise.all(items.map(async (item, i) => {
  let v = item
  try { for (const [n, s] of stages.entries()) v = await s(n === 0 ? item : v, item, i) } catch { return null }
  return v
}))
const finding = (title, severity) => ({ title, file: 'a.js', line: '1', severity, claim: 'c', failure_scenario: 'f', evidence: 'read', fix: 'x' })
const agent = async (prompt, opts) => {
  if (opts.agentType === 'reviewer') {
    if (prompt.includes('"broken"')) return null
    if (prompt.includes('"hooks"')) return { findings: [finding('nice one', 'nice'), finding('false alarm', 'must')], not_checked: '' }
    return { findings: [finding('should one', 'should'), finding('upgraded', 'nice')], not_checked: 'tests' }
  }
  const title = prompt.match(/Title: (.*)/)[1]
  if (title === 'refuter dies') throw new Error('budget ceiling')
  if (title === 'false alarm') return { holds: false, reason: 'guarded', correction: '', severity: 'must' }
  return { holds: true, reason: 'ok', correction: '', severity: title === 'upgraded' ? 'must' : title.split(' ')[0] }
}
const quiet = () => {}
const base = { repo: 'o/r', pr: 1, head: 'abc', worktree: '/w', diffFile: '/d', context: 'req' }
let fails = 0
const check = (name, ok) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}`); if (!ok) fails++ }
const throws = async (a) => { try { await run(a, agent, pipeline, parallel, quiet, quiet); return false } catch { return true } }

;(async () => {
  check('missing arg throws', await throws({ ...base }))
  check('zero areas throws', await throws({ ...base, areas: [] }))
  check('six areas throws', await throws({ ...base, areas: Array.from({ length: 6 }, (_, i) => ({ name: `a${i}`, files: ['x'] })) }))
  check('area without files throws', await throws({ ...base, areas: [{ name: 'a', files: [] }] }))

  const t = await run({ ...base, areas: [{ name: 'dies', files: ['d'] }] }, async (p, o) =>
    o.agentType === 'reviewer' ? { findings: [finding('refuter dies', 'must')], not_checked: '' } : agent(p, o), pipeline, parallel, quiet, quiet)
  check('a throwing refuter leaves its finding unjudged', t.unjudged.length === 1 && t.kept.length === 0 && t.stages.refute.no_verdict === 1)

  const r = await run({ ...base, areas: [{ name: 'hooks', files: ['h'] }, { name: 'skills', files: ['s'] }, { name: 'broken', files: ['b'] }] },
    agent, pipeline, parallel, quiet, quiet)
  check('refuted finding is dropped', !r.kept.some((f) => f.title === 'false alarm') && r.refuted.length === 1)
  check('ranked must > should > nice, refuter severity wins', r.kept.map((f) => f.title).join() === 'upgraded,should one,nice one')
  check('failed area is reported', r.stages.review.failed_areas.join() === 'broken')
  check('stage counts add up', r.stages.refute.agents === 4 && r.stages.refute.held === 3 && r.stages.verdict.kept === 3)
  console.log(fails ? `${fails} failed` : 'all passed')
  process.exit(fails ? 1 : 0)
})()
EOF
