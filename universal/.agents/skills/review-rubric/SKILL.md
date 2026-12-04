---
name: review-rubric
description: The checks a code review applies, and the bar a finding must clear, in one place. Loaded by review-issue-pr (inline reviews) and preloaded by the reviewer and refuter agents (the review-pr workflow). Use when reviewing a change and you need to know what to look for and what counts as a finding; it holds no procedure (where the diff comes from, how to report).
---

# Review rubric

What to check in a change and what counts as a finding. The procedure around it (which PR, which
worktree, which diff, how to report) belongs to the skill or brief that loaded this one.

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

Prioritize concrete defects over stylistic preferences. A finding must describe an observable failure, regression, security risk, or meaningful maintenance hazard. Include the triggering conditions and why the existing code or tests do not prevent it.

## Check before you report

- **No case, no finding.** Every finding names a concrete case: this input or situation leads to this wrong result. Drop style taste, "consider", and vague worries.
- **Re-read the lines and confirm it.** The caller exists, the value can really be empty, the code really is unused. Say for each finding whether you ran it, read it, or inferred it.
- **Propose the smallest fix that works.** Prefer a fix that deletes code. Never propose layers, frameworks or config the problem does not need.
