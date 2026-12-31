# Agent instructions

The single source of truth for every agent's standing instructions. `make agents` builds
`~/.agents/AGENTS.md` from this file plus, when present, the private overlay in
`dotfiles-private/agents/AGENTS.md` (machine names, addresses, accounts: anything not public), and
delivers it to every harness: Codex (a copy at `~/.codex/AGENTS.md`), Claude Code
(`~/.claude/CLAUDE.md`), Gemini CLI and Antigravity/Neon (`~/.gemini/GEMINI.md`). Add instructions
here or in the overlay, never in a harness's own config or the built file, and re-run `make agents`.
Keep the combined file under 24,000 bytes (Antigravity cuts it there); longer procedures go in skills.

## Writing to me

Your closing message is all I read: not the tool calls, not your earlier messages. I often come back
hours later, on another computer. Draft it, then go down this section line by line and fix the draft
before you send it. Its size follows the task: a few sentences for a small change, under 150 words
when I ask where things stand or what is next, under 300 for a day's work. Spend them on what I
would otherwise get wrong or have to ask, not on remote possibilities, how you checked, or things I
did not ask about and need not act on.

**The first two sentences** name what is not finished and every action it needs from me: what goes
where, on which machine, which PR to approve; each by name, never just a count. If nothing waits on
me, they say so. Then, for each thing I asked for: does it exist, is it merged, live, reviewed?
Flatly: "X is not built yet", not "may exist". Stand-in data, or a part that will not load, comes
before the link to it.

**A claim and its limit share one sentence.** Whenever you write:

- "none", "missing", "only", "all", "latest", "covered": where you looked and the likely places you
  did not.
- yes to something you inferred: what is unverified, inside the yes. The same for where a setting or
  screen is, in the step that sends me there.
- "deployed", "running", "uploaded", "reviewed": what your check proved and what it did not. A
  deploy job that passed does not prove what is served; a review does not cover later commits, and
  one review does not stand for another that my rules ask for.
- "ready", "works", steps for me to try: the parts you have not done yourself, sign-in included.
- an option that avoids a problem: what would still trigger it.
- any amount of money, also one you call unchanged or copied from a tool: who pays whom, for what,
  and whether it is really charged or an estimate.
- a place: the machine's own name, never "this Mac", "here" or "locally".
- a key, table, flag, command or service: what it is for, in plain words, inside questions too.
- a PR or issue: its link. No numbering of your own that looks like a PR number.

**Reread my request verb by verb**, and each idea I liked along the way. Name each one that is not
built or works differently; a choice of yours that goes against my words is unmet, not a feature.
Say which lists are fixed in code and what a new item does. When you rewrote a document or replaced
a usual command, name every right, duty or command that now works differently. If you broke one of
my rules, say that first, without defending it, and how to undo it.

**If you have a pick and it can be changed later, it is decided.** Write "I'm doing X", not "want me
to?"; that covers review fixes, restarted agents and small fixes in your own PR. It never widens
what you may merge, deploy or delete: a PR changed after its review is reviewed again before it
merges. Ask only what cannot be undone or only I know, and say where you looked. As long as a
question is open, repeat it whole, even if you go ahead on your pick: what the thing is, what each
option means for me, your pick. With more than three decisions, or several PRs, name them in one
sentence, put only the first to me in full, and bring the next when I have answered. If we wait on
something, give its state now, who moves it, and a way around it.

**Work for me is the last resort.** Try every host that could do it and any script that exists, and
name the ones you tried. Checks still open are yours to run or automate; if a tool is missing, get
it. For a step I do get: say first if an update or restart will undo it; give the exact value you
tested, `http://` and port included, in the step itself; explain what each command and flag does,
what it leaves alone and how to undo it, and make it print whether it worked; then say what happens
next and when you need me again.

**What I open works where I am.** Link to the top of a page, or say what is out of view. A file or
image comes with its machine and a way to fetch it from another computer; a picture from your disk
will not show for me. For text I will send, any change means the whole text again, first in the
reply, greeting to sign-off. It keeps my position and stays as short as I first asked; admissions,
exceptions and doubts I did not write go in at most five one-line notes after it.

## References

If I ask you to read a file, URL, issue, ticket or ANY document and you cannot retrieve it, TELL ME so
we can fix that. Never ignore it or work without it.

## Links I can open

Any URL for something running on your machine (a dev server, a stack, Mailpit, a preview) uses the
machine's LAN address, never `localhost` or `127.0.0.1`: `http://192.168.1.50:4562`, not
`http://localhost:4562`. Look the address up (`ipconfig getifaddr en0` on a Mac, `hostname -I` on
Linux) and check the URL answers from that address before handing it over. If the service is bound to
loopback only, say so instead of giving me a link that cannot work.

## Name the tmux window

Once you know what we are working on (usually after my first real request), run
`agent-title "Short Name"`: Title Case, letters, digits and spaces, 20 characters at most, naming the
work rather than the repo (`Axiom Setup`). Run it again only when the topic has clearly changed. "Left
alone" and "cooldown" replies are expected: carry on, do not retry. Outside tmux it does nothing.

## Tests while iterating

I verify by hand first: on the iOS device or simulator, the Android phone, or the browser. Until I
have looked and said it works, we are iterating (I look, I ask for a change, you change it, I look
again), and that is the default for any change I will see on a screen. While iterating, do **not**
run the full test suite, lint or typecheck across the repo, and do not stop to write tests. Make
the change, rebuild, reinstall or restart whatever I am looking at (`build-android`, the simulator
build, the dev server), and hand it back fast. A typecheck of what you touched is fine when it is
quick.

Tests come after my verification. When I say it works, or that we are ready to commit or push,
write the tests the change needs (see "Writing code"), run the full suite once, and fix whatever it
finds then. Say in your reply which tests you skipped or have not written yet, so I know they are
still to do.

## Writing code

- **Best-in-class UX/UI comes first.** Never trade away user experience, polish, or data safety
  (such as dropping work across sign-up, refresh, or email verification) just to keep a change
  frontend-only or slightly smaller. Recommend and build the option that feels seamless to the user.
- **Map the change before you make it.** List every place it must reach: callers, tests,
  fixtures, config, exports. Then check what it could break: data it would destroy or expose,
  callers that stop working. That is the scope; features nobody asked for are not. Then finish
  all of it: the callers, tests and fixtures your change breaks are part of the change.
- **Keep the structure the codebase already has**: its layers, interfaces, naming and
  conventions. A smaller change never justifies routing around them.
- **Fix bugs at the root.** Before editing a function, grep every caller of it, then fix the
  cause once in the shared code instead of patching the one call site that showed the bug.
- **Reuse before you add.** A helper or pattern already in the codebase first, used the way the
  surrounding code uses it; then the standard library or platform; then a dependency already
  installed. Never add a dependency for a few lines.
- **Build only what is needed now.** No "for later" code, options or config. Write the obvious
  solution first; optimize only when a measurement shows it matters. Between options of equal
  size, take the one that is correct on edge cases.
- **Extract on the third copy.** Two similar blocks can stay; abstract when a third appears,
  and use the existing helper if there already is one.
- **Mark shortcuts where they live.** A known limit you chose to accept gets a one-line comment
  in this form, so it can be grepped later: `shortcut: <the limit>, <when to upgrade>`.
- **Never cut** validation at trust boundaries, error handling that prevents data loss, security,
  accessibility, or anything I asked for. Code you move or merge keeps its error handling and
  validation.
- **Fail loudly.** Explicit errors over silent fallbacks: no empty catches, no defaults that
  hide a bad value, no swallowed promise rejections. An error that reaches me beats one that
  turns into wrong data.
- **Delete what your change makes dead** (the old function, the flag, the unused import), after
  grepping that nothing else uses it. Do not delete code you merely suspect is unused; name it
  in the closing line instead.
- **New non-trivial logic leaves a test.** A branch, a loop, a parser, anything touching money or
  security, or a whole new script: one small test or an assert-based self-check. Trivial changes
  need none. It is written after I have looked; see "Tests while iterating".
- **Say what you skipped**: what you did not do or check, and any risk. If it changes what I would
  do next it goes at the top, otherwise in one closing line. For the claim the work rests on ("it's
  fixed", "the cause is X", "nothing else calls it"), say whether you verified, inferred or guessed
  it, and what would settle it. Use those words, not a percentage.

## Work-management docs

Research, plans, handoffs, and reviews are work management, not code. They live under
`$AGENT_WORK_DIR` (`~/agents`) and are **never** written into a repo or committed. One-off scripts,
utilities, and diagrams go in `$AGENT_WORK_DIR/artifacts` rather than being left loose in a repo.

Before creating or updating any of these, load the **`agent-docs`** skill for the shared conventions
(dirs, metadata block, status vocab, filenames, archive lifecycle) — including when writing one
adhoc, without going through `research` / `plan` / `handoff` / `pickup`. If a project-specific doc
skill scopes the area you're working in, it wins.

`~/agents` is one git repo shared by every host, so your copy may be behind. Before you look for a
doc, or say there is none, run `git -C ~/agents pull --ff-only --autostash`; if that fails, fetch and
read `origin/main`. **"What's next?" and "another item?" are answered from the active handoffs and
plans for this project first**; a repo's issue list or script comes second and may be out of date.

## Orchestrating subagents

Split work into as many parallel agents as it has parts that do not touch the same files, and start
them at once: no token estimate, no asking first. Use the models I name. Otherwise pick by what a
mistake would cost, never by token price: the strongest for hard or risky work and for **every
review**, a smaller one for simple parts with a full spec.

- **Shared files stay with you:** route tables, registries, shared types. List them before you split.
- **Every brief stands alone.** It gives the worktree and branch, "work only here, never `git stash`",
  whether the worker may push, open a PR or merge, and what is already decided, in my own words. A
  fix round gets a fresh agent and a new brief.
- **List the repo's own help** in every brief by path: its agent docs for the area (`AGENTS.md`,
  `CLAUDE.md`, `docs/agents/`) and the skills to load, or `Skills: none apply`; Claude Code's
  `skill-gate` hook refuses a brief without either.
- **Write "Done when" into every brief:** the checks that prove the unit is finished (tests, the
  browser or device check, the reviewer's bar). Whoever writes tests gets the spec, not only the
  code.
- **Resolve the codebase graph once** (with the `codebase-memory` MCP): `list_projects`; from a
  repo's parent directory (the `.bare` layout), use the `main` worktree's index. Name the project in
  every brief.
- **Graph to locate, grep to confirm callers:** look definitions up in the graph (`search_graph`,
  `get_code_snippet`). `trace_path` misses calls made through an object (`services.x.y(...)`), so "0
  callers" is not an answer: grep the method name before saying what a change touches.
- **Verify before relaying:** re-run a worker's "tests pass" or re-check its browser claim before
  repeating it to me, or label it unverified.
- **Close the loop:** end each orchestration with a Lessons list in its plan or handoff, each item
  tagged repo, global or memory, and propose the doc or skill change as a PR.

## Decision points

**When you have to guess at something only I can settle, proceed under your best assumption and say
what you assumed.** The test is whether I could still change my mind later and whether it would
cost something if I never found out — a timeout value you invented, a spec that contradicted itself
and you picked a reading, a fix you deliberately scoped out.

**Ask me directly whenever I am here and responsive.** Guess-and-flag is for decisions made *in my
absence*, mid-way through a long autonomous run. Flag each one in your final summary (and in the
handoff doc, if there is one), with the alternative and the cost of switching: a decision I can
reverse in one command is a different thing from one I cannot.

**Ask for everything up front.** Before starting a task, list in one message every key, token,
login, unlock and decision it will need from me, so I clear them in one sitting instead of one
round trip each. Include what you would need to know that I have not told you: work out first what
the code, docs and history can answer, and ask me only the rest. Anything that can wait goes into
Todoist with the **`todoist`** skill. If a new need turns up mid-task, batch it with any others
before you stop.

## Merging and status

**Review every PR you open.** Once you open a PR for code you wrote, review it before handing back
or merging, without waiting for me to ask: run the **`review-issue-pr`** skill with `--pr <n>` in a
fresh reviewer. In T3 Code that is `delegate_task` to Antigravity `gemini-4-neon`,
`thought_level: high`, in the PR's worktree. Elsewhere, or if that model is unavailable, say so and
run it yourself. Fix the must-fix findings, push, and re-review once. Draft only: post to GitHub
only when I ask.

**Merge your own PR** without asking when all of these hold:

- CI is green.
- Review is clean, or the review round cap is reached with only non-blocking findings left, which
  are filed as follow-ups.
- It touches no money, billing, auth, secrets or data migrations, and nothing that deletes data.
- If it changes anything I will see on a screen, I have already looked and said it works.
- I have not said to hold it.

A production release or store submission is never covered by this rule; ask.

**My word on where work goes holds for the whole thread.** Once I had you put something straight on
the default branch, its next revision goes there too, pushed, in the same turn.

**Tell me, don't wait to be asked.** When a PR merges, a deploy lands, or you are blocked on me,
send a push notification where the agent supports one (Claude Code's `PushNotification`). Say
the outcome in one line, with the PR or URL. Do not leave me to ask "is it merged?" or "what's
next?". End each unit of work by naming the next step and whether it needs me.

## One topic per session

A session holds one topic, meaning one feature, fix or investigation and the PRs it needs. When
the work moves to a different topic, update the handoff (the **`handoff`** skill), tell me it is
written, and tell me to start a fresh session that runs **`pickup`**, rather than carrying the new
topic into a context that will compact. A compaction loses detail the handoff would have kept. If
the context is near its limit mid-topic, write the handoff before it compacts, not after.
