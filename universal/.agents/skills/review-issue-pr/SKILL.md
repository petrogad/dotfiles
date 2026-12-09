---
name: review-issue-pr
description: Review the implementation of a GitHub issue from the current repository by resolving its linked pull request and corresponding local worktree, inspecting the full change and surrounding code, running relevant validation, and drafting prioritized, plain-English feedback for the issue and implementor. Small, low-risk changes are reviewed inline; larger or risky ones go through the review-pr workflow (reviewer and refuter agents). Use when the user supplies an issue number or a pull request number and asks to review, assess, audit, or give feedback on its implementation or associated PR, especially when the implementation is checked out in another git worktree.
argument-hint: '<issue-number> | --pr <pr-number> [--post]'
---

# Review an Issue PR

Perform a read-only, evidence-based code review unless the user explicitly asks to post comments or modify code.

This is the issue-driven review: start from what the issue asked for and judge the PR against it.
For a review of a working diff with no issue behind it, use the agent's own diff review instead
(`/code-review` in Claude Code, `/review` in Codex, or a direct diff review in other harnesses).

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

## Choose the depth

Count the changed lines of the committed diff (`git diff --shortstat <base>...<head>`), leaving out
test files, lockfiles, snapshots and generated files. Tests do not raise the depth: the risk sits in
the code they test, and the review still reads them.

- **Inline** when the change is small and low risk: about 200 changed lines or fewer, and nothing
  that touches money, billing, auth, secrets, data migrations, or code that deletes data. Review
  it yourself (next section).
- **Workflow** otherwise, in Claude Code: run the saved `review-pr` workflow with the PR number.
  This sentence is your opt-in to the Workflow tool; tell the user in one line which path you took
  and why. Call `Workflow({name: "review-pr", args})` with these `args`:
  - `repo` (`owner/name`), `pr` (number), `head` (the head SHA), and `worktree` (absolute path of
    the reviewed worktree, or the current checkout when there is none);
  - `diffFile`: the committed diff saved to a temporary file (your scratchpad if you have one) with
    `git diff <base>...<head> > <file>`;
  - `context`: the requirement checklist from the issue, or the PR description when it closes no
    issue, in a few lines;
  - `areas`: 1 to 5 groups of changed files that belong together, `[{name, files: [...]}]`, with
    every changed file in exactly one group. A change that hangs together is one group.

  It runs one `reviewer` agent per area and one `refuter` per finding, and returns the findings
  that held (`kept`, ranked), the ones that were refuted, and counts per stage. The reviewers cannot
  run commands, so the next section's validation and instruction checks are still yours. Before
  you report, handle what did not finish:
  - an area in `stages.review.failed_areas` got no review: review it inline, or rerun the workflow
    with only that area;
  - a finding in `unjudged` had no refuter verdict: check it yourself against the rubric;
  - each area's `not_checked` goes into your `Not checked:` line unless you then checked it.
- **Other harnesses** (Codex, Gemini CLI, Antigravity/Neon): without Claude Code's saved `review-pr`
  workflow, either mirror the same reviewer → refuter → verdict pass using native subagents or a
  native workflow runner (e.g. `run_workflow` in Antigravity, with every reviewer/refuter loading
  `review-rubric`), or review inline when subagents are unavailable.
- If the user asks for either path, take it; that overrides the size rule.

## Review

Load the `review-rubric` skill and apply it to the change: it holds every check and the bar a
finding must clear. On the workflow path, the returned findings have already been through it;
re-read any you are unsure of before reporting them. Then, on either path:

1. Run the narrowest relevant tests, linters, type checks, or build steps documented by the repository. Expand validation when risk warrants it. Do not claim a check passed unless it was run successfully.
2. Check repository instructions such as `AGENTS.md` and `CLAUDE.md` and apply them to the worktree under review.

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

A workflow review always keeps a stage log at `$AGENT_WORK_DIR/reviews/<repo>-pr-<n>-review.md`
(`<repo>` without the owner), in the format below. Write it yourself from the workflow's return
value, after the report: the workflow cannot write files. A second run on the same PR adds a new
`## Run` section on top and keeps the old ones.

```markdown
# <repo> PR <n> review: <PR title>

**Type:** review
**Status:** in-progress
**PR:** <url>
**Last verified:** <head SHA>

## Run <YYYY-MM-DD>, <head SHA short>, workflow path

| Stage | Agents | Raised | Held | Refuted |
|---|---|---|---|---|
| Review | <n> reviewers: <area names> | <n> | | |
| Refute | <n> refuters | | <n> | <n> |
| Verdict | none (script) | | <kept> | |

Failed areas: <names, and how you covered them, or none>. Unjudged: <titles, and your call, or none>.

Findings (number as in the report; state open / addressed / withdrawn):
1. <title> (`file:line`): open
Refuted: <title>: <the refuter's reason, one line>
```

An inline review stays in the response. When it is long or will take more than one pass
(the author pushes fixes and you review again), also keep it under `$AGENT_WORK_DIR/reviews/`
following the `agent-docs` skill: `<KEY-or-PR>-<topic>-review.md`, `**Type:** review`, the
reviewed SHA in `**Last verified:**`, and each finding's state (open / addressed / withdrawn)
so a second pass doesn't raise resolved points again. Mark it `delivered` once the feedback is
posted.

## GitHub writes

Draft feedback by default. Post to an issue or PR only when the user explicitly requests posting. Before posting, restate the exact repository and issue or PR target. Preserve the full local review in the response even if the posted version is shorter.
