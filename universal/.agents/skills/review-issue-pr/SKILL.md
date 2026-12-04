---
name: review-issue-pr
description: Review the implementation of a GitHub issue from the current repository by resolving its linked pull request and corresponding local worktree, inspecting the full change and surrounding code, running relevant validation, and drafting prioritized, plain-English feedback for the issue and implementor. Use when the user supplies an issue number or a pull request number and asks to review, assess, audit, or give feedback on its implementation or associated PR, especially when the implementation is checked out in another git worktree.
argument-hint: '<issue-number> | --pr <pr-number> [--post]'
---

# Review an Issue PR

Perform a read-only, evidence-based code review unless the user explicitly asks to post comments or modify code.

This is the issue-driven review: start from what the issue asked for and judge the PR against it.
For a review of a working diff with no issue behind it, use the agent's own diff review instead
(`/code-review` in Claude Code, `/review` in Codex).

## Inputs

Require an integer GitHub issue number, or `--pr <number>` to start from a pull request. Treat the current git repository as the repository in scope. Support both a normal checkout and a bare repository used as a worktree coordinator. If the current directory is not in a GitHub-backed repository, stop and ask for the repository.

## Resolve the review target

Started from `--pr <number>`: that PR is the review target, so skip steps 3 to 5. Run
`gh pr view <number> --json number,title,state,url,body,headRefName,headRefOid,baseRefName,baseRefOid,closingIssuesReferences`,
then run the script in step 1 for each issue in `closingIssuesReferences` and read it as in step 2.
A PR that closes no issue is judged against its own description; say so in the issue assessment.

1. Run this skill's `scripts/inspect_issue_context.sh <issue-number>` (it sits beside this `SKILL.md`) from any worktree or from the bare worktree-coordinator directory.
2. Read the issue body, labels, comments, and acceptance criteria. Separate explicit requirements from reasonable inferences.
3. Resolve the implementing PR in this order:
   - PRs returned in the script's `linked_prs` section.
   - A PR whose body explicitly closes or fixes the issue.
   - A PR whose branch, title, body, or commits refer to the issue and whose diff implements it.
4. Never select a PR solely because its number equals the issue number.
5. If several plausible open PRs remain, stop and ask the user which one to review. If one candidate is clearly the implementation, state the evidence supporting that choice.
6. Match the PR head branch or SHA to the `worktrees` section. Prefer the corresponding clean local worktree because it may contain relevant uncommitted review state. Do not switch branches in the user's current worktree.
7. If no matching worktree exists, review the PR patch and current repository contents. Do not create a worktree unless the user asks.

## Establish the change boundary

From the selected worktree, inspect:

- `git status --short` to distinguish PR changes from uncommitted local changes.
- The PR base and head SHAs from GitHub; fetch only if required and permitted by the environment.
- The committed diff using the merge base, normally `git diff <base>...<head>`.
- Uncommitted changes separately. Include them only if the user indicates they belong to the implementation; otherwise note and exclude them.
- PR description, commits, review discussion, checks, and linked issue context.

Do not assume the GitHub patch is complete when a corresponding worktree exists. Do not treat generated files, dependency locks, or snapshots as sufficient evidence without reviewing their source change.

## Review thoroughly

1. Build a requirement checklist from the issue.
2. Map each requirement to implementation and tests, recording missing or partial coverage.
3. Read every changed file, then inspect surrounding callers, interfaces, schemas, migrations, configuration, and tests needed to evaluate behavior.
4. Check correctness, regressions, error paths, boundary cases, compatibility, security, concurrency, performance, observability, and maintainability as relevant to the change.
   - **Judge scale against the expected load.** Find it in the repo (README, deploy config): one person running a script, or many users and processes at once. State the load you assumed. At real load, look for what only breaks under concurrency or volume: check-then-write races, the same work done by every process, a query per item, memory or lists that only grow, per-process state that must be shared.
   - **A `shortcut:` comment is a decision, not a finding.** Code marked `shortcut: <the limit>, <when to upgrade>` (the convention in `AGENTS.md`) accepted that limit on purpose. Report it only when the expected load already crosses the limit it names, or when the comment names no limit.
   - **A change can break code it does not touch.** When a signature, return value or behavior changes, grep every caller, including calls made through an object (`deps.x.y(...)`).
   - **Lean: every extra line must be read, tested and fixed later.** Report code that should not exist or should be smaller: dead code and unused options; a helper the repo already has (name the path); the standard library or platform doing the same job; a new dependency for a few lines; an abstraction with one implementation; near-copies that must change together. Never ask for a split by line count.
5. Look for scope drift: behavior added without an issue requirement and requirements left unimplemented.
6. Run the narrowest relevant tests, linters, type checks, or build steps documented by the repository. Expand validation when risk warrants it. Do not claim a check passed unless it was run successfully.
7. Check repository instructions such as `AGENTS.md` and `CLAUDE.md` and apply them to the worktree under review.

Prioritize concrete defects over stylistic preferences. A finding must describe an observable failure, regression, security risk, or meaningful maintenance hazard. Include the triggering conditions and why the existing code or tests do not prevent it.

## Check before you report

- **No case, no finding.** Every finding names a concrete case: this input or situation leads to this wrong result. Drop style taste, "consider", and vague worries.
- **Re-read the lines and confirm it.** The caller exists, the value can really be empty, the code really is unused. Say for each finding whether you ran it, read it, or inferred it.
- **Propose the smallest fix that works.** Prefer a fix that deletes code. Never propose layers, frameworks or config the problem does not need.

## Produce the review

Write in very simple English: short sentences, everyday words, and a technical term explained the first time it appears. The reader may never have seen this code.

Start with `What this change does:` in two or three sentences, including the load you assumed.

Then the findings in three groups, skipping empty groups, numbered straight through across all groups (1, 2, 3 …, not restarting per group), so the user can answer "fix 2 and 5":

- **Must fix** (blocks the merge): a bug, a security hole, data loss, a break at the expected load, an issue requirement not met, a repository rule broken.
- **Should fix:** risky logic with no test that fails when it breaks, real slowness, duplication, code that should not exist.
- **Nice to have:** small speed-ups, shorter forms.

Every finding has a bold title with a precise file and line reference in the reviewed worktree, then four parts of one or two short sentences each:

2. **Orders land on the wrong day** (`billing/close_day.py:40-52`)
   - **What this is:** At midnight this job closes the day and bills all orders of that day.
   - **Problem:** It takes "today" from the server clock, which runs in UTC. An order placed at 00:30 in Berlin is billed on the day before.
   - **Fix:** Compute the day once in the shop's time zone. One line, nothing else changes.
   - **If we skip it:** Late orders show the wrong date, and accounting fixes them by hand.

Give the fix as a direction; do not rewrite the implementation unless asked.

Then provide:

1. **Issue assessment** — implemented, partially implemented, or not implemented, with requirement coverage and scope drift.
2. **Validation** — commands run and results, plus anything not runnable.
3. **Feedback for the implementor** — a polished, ready-to-send message summarizing required changes and notable strengths. Do not include praise merely to soften findings.
4. **Open questions** — only decisions or ambiguities that materially affect acceptance.

End with:

- `Verdict: Ship.` or `Verdict: fix 1 and 3 first.`
- `Lean: -<N> lines possible.` when lean findings exist.
- `Not checked:` one line, when something mattered and you could not check it.

If there are no findings, say so explicitly, but still report residual risks and validation gaps. Never imply that absence of findings proves correctness.

## Keeping the review

A one-pass review stays in the response. When it is long or will take more than one pass
(the author pushes fixes and you review again), also keep it under `$AGENT_WORK_DIR/reviews/`
following the `agent-docs` skill: `<KEY-or-PR>-<topic>-review.md`, `**Type:** review`, the
reviewed SHA in `**Last verified:**`, and each finding's state (open / addressed / withdrawn)
so a second pass doesn't raise resolved points again. Mark it `delivered` once the feedback is
posted.

## GitHub writes

Draft feedback by default. Post to an issue or PR only when the user explicitly requests posting. Before posting, restate the exact repository and issue or PR target. Preserve the full local review in the response even if the posted version is shorter.
