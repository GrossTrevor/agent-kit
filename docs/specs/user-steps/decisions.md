# Decisions — user-steps

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide user-steps`.

### D-1: What shape does a copy-ready step take in chat: a fenced block per step, or your dashed text inside one fence?   [blocks: user-steps requirements, core-pipeline templates]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: fenced per step. A `---` line, a bold `**Step N — what it does** (expect: what you'll see)` line, a ```bash fence holding only the command, then `---`, with a blank line before each `---`.
**Unblocked:** core-pipeline, templates
**Why it matters now:** the rule is what core-pipeline's templates, the morning report and later item 14's Stop detection cite. Changing it after S3 means editing every template that uses it.
**Context:**
- The chat renders Markdown. A line of dashes right under a text line turns that line into a heading, so in your sample the command just above the closing dashes renders as a heading (INBOX.md item 13).
- A fenced block renders verbatim, and `/copy` can pick out one block.
- Six places ask for "the exact command" and none defines a format: CORE-RULES.md:66, hawthorne SKILL.md:19,80,152,162, status SKILL.md:16, moab SKILL.md:23 (re-checked today).
- The morning report already prints ```bash blocks, and a locked test runs its cleanup block as written (tests/test-contract.sh:195).
**Options:**
  A. Fenced: `---`, then `**Step N — what it does** (expect: what you'll see)`, then a ```bash fence holding only the command, then `---`. `/copy` and triple-click take just the command, and a regex can find the header (item 14). Each `---` needs a blank line above it, or the line above turns into a heading.
  B. Your literal dashed text inside one fence. It looks the way you sketched it, but `/copy` takes the description and dashes too. Pasting that runs `Step 1 - …` as a command: an error at best.
  C. Defer. The agent would use A.
**Recommendation:** A, because a copy must give exactly the command and nothing else. Confidence: high.
  What would change it: if you mostly read steps as raw text, without Markdown rendering. If it turns out wrong: you'll see it in the first hand-off. Before S3, a fix is one CORE-RULES section and the linter's pattern; after S3, it's every template too.
**Timeline impact:** none for either option.

### D-2: Where do action scripts go: `.agent/actions/` in each repo, or one shared directory outside the repos?   [blocks: user-steps requirements]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: `.agent/actions/<NN>-<slug>.sh` in the agent's own checkout, given by absolute path, with an `ACTIONS_DIR` adapter key defaulting to it. Agents that report to a lead list the commands, and the lead writes the script.
**Unblocked:** user-steps, requirements
**Why it matters now:** the rule names the path that every multi-command step points at, and overnight runs must be able to write there without a prompt.
**Context:**
- `.agent/` is git-excluded in kit repos (web kit enable-repo.sh:115, and this repo's .git/info/exclude). The core already keeps its state there (`.agent/tmp`, `.agent/status`; CORE-RULES.md:39).
- Outside the working directory, Claude Code prompts before the file tools write, and the shell sandbox denies writes (this session allows only the checkout and $TMPDIR). A Hawthorne run can't answer a prompt (hawthorne SKILL.md:71-82).
- The triage's fallback for background sessions, a directory under your kits folder, names a path on this box, which the core can't name (core AGENTS.md).
- The morning cleanup removes worktrees (report.sh `hw_cleanup_lines`), so a script left in a worktree can disappear.
**Options:**
  A. `.agent/actions/<NN>-<slug>.sh` in the agent's own checkout, given by absolute path. A new adapter key, `ACTIONS_DIR`, defaults to that directory. Agents that report to a lead don't write scripts: they list the commands, and the lead writes the script. No prompts, and work and personal repos never mix.
  B. One shared directory, e.g. `~/.local/state/<kit>/actions/<repo nickname>/`. That's one place to look, and it survives worktree removal. But every write prompts, it fails overnight, and work and personal steps share a directory.
  C. Defer. The agent would use A.
**Recommendation:** A, because it works unattended and keeps repos apart. Confidence: medium-high.
  What would change it: if you want one list of everything pending across repos; a later `kit-info` listing could give that on top of A. If it turns out wrong: you'd notice by hunting for scripts. Undoing it costs one key default and one rule line.
**Timeline impact:** none for either option.

### D-3: Which line do `steps_lint`'s two end-of-input problems name?            [blocks: user-steps T1]  [reversible: yes]
**Status:** decided-by-hawthorne · **Raised:** 2026-11-15 by hawthorne · **Decided:** 2026-11-15
**Answer (Hawthorne, review in the morning):** Option A. The opening fence is where the fix goes; a missing final --- can only point at the end of input.
  To reverse: Change the line steps_lint reports for those two problems in lib/steps.sh and the two expectations in tests/test-steps.sh. (cost: Minutes; nothing else reads these line numbers yet.)
**Unblocked:** user-steps, T1
**Why it matters now:** T1's tests pin exact `<line>: <problem>` output, and the spec gives no line for `unclosed fence` or `no --- after the last step`. A wrong guess only changes one number in two messages.
**Context:** design.md:92 says each problem prints as `<line>: <problem>`; design.md:124-125 list both as "end of input" rows with no line. requirements.md:80-89 is silent too. Nothing calls `lib/steps.sh` yet (plan.md T1, risk).
**Options:**
  A. `unclosed fence` names the fence's opening line; `no --- after the last step` names the input's last line — points the reader at what to fix.
  B. Both name the input's last line (the line count) — simplest, but an unclosed fence's message points at the end of the file, away from the fence.
  C. defer — the agent would use A.
**Recommendation:** A because the opening fence is where the fix goes, and the end of input is the only line a missing final `---` can point at. Confidence: high.
  What would change it: a consumer (T3's report test, Moab's check-in) that expects the line count. If it turns out wrong: a test fails; changing it is one line in lib/steps.sh and two in tests/test-steps.sh.
**Timeline impact:** none for either option.

### D-4: Where does tonight's core-hooks ship branch start, now that `hawthorne next` runs user-steps T3 before core-hooks?            [blocks: user-steps T3, core-hooks T1-T9]  [reversible: yes]
**Status:** decided-by-hawthorne · **Raised:** 2026-11-15 by hawthorne · **Decided:** 2026-11-15
**Answer (Hawthorne, review in the morning):** Option A. Both plans assume one history (core-hooks T6/T9 need ACTIONS_DIR from user-steps T2); stacking keeps shared edits serial.
  To reverse: git rebase --onto main ship/core-workflow-s1-user-steps ship/core-workflow-s1-core-hooks, then copy T2's ACTIONS_DIR key lines into core-hooks. (cost: About half an hour of rebasing and re-verifying; local branches only, nothing pushed.)
**Unblocked:** user-steps, T3, core-hooks, T1-T9
**Why it matters now:** `hawthorne next` hands out user-steps T3 straight after T2, and the run file gives both specs `from: null` (both ship branches start from `main`). Started from `main`, core-hooks T6 and T9 would miss `ACTIONS_DIR`, and the two specs' edits to the same README.md and ADAPTER.md lines would only meet at the morning merge, as conflicts.
**Context:** reconcile.md §3 (S1 row) orders user-steps T1, T2 → core-hooks T1-T9 → user-steps T3 so shared files change one at a time. user-steps plan.md ("Shared with core-hooks tonight"): T6 and T9 read `ACTIONS_DIR`, which T2 adds. core-hooks plan.md:263-283 shows the same table. Run file `.agent/hawthorne/run-20261114T234958Z.json`: `specs[].from` is null for both. The lead can't change which task `next` gives.
**Options:**
  A. Run user-steps T3 now on its ship branch, then create `ship/core-workflow-s1-core-hooks` from `ship/core-workflow-s1-user-steps`. One history: every shared edit stays serial (us-T2, us-T3, ch-T1, ch-T8), core-hooks gets `ACTIONS_DIR`, and its verify runs T3's report test against T9. Morning: merge user-steps first; core-hooks then adds only its own commits.
  B. Start core-hooks from `main`, as the run file says — T6/T9 lack `ACTIONS_DIR` and are likely to fail or park, and README.md/ADAPTER.md conflict at the morning merge.
  C. defer — the agent would use A.
**Recommendation:** A because it is the single history both plans assume, just with T3 earlier. Confidence: high.
  What would change it: the user wanting the two specs as independent PRs off `main`. If it turns out wrong: `git rebase --onto main ship/core-workflow-s1-user-steps ship/core-workflow-s1-core-hooks` splits them, but then core-hooks needs T2's key line copied in.
**Timeline impact:** none for A; B likely parks core-hooks T6 and T9 tonight.
