# Decisions — core-0-7-0-tidy

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-7-0-tidy`.

### D-1: Which sessions should `kit-info tidy` list, and where should it read them from?   [blocks: T3, T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by spec · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: `kit-info tidy` lists the sessions `claude agents --json --all --cwd <root>` reports, with a 20 s timeout and "sessions: not checked: <why>" on any failure; it never reads Claude Code's own files.
**Unblocked:** T3, T4
**Why it matters now:** the campaign's S2 exit criterion says tidy lists stale sessions, and the source decides what the core depends on and what it may read.
**Context:**
- Claude Code documents `claude agents --json [--all] [--cwd <path>]` "for scripts": id, name, kind, state, startedAt, cwd (its `--help`).
- Each `~/.claude/jobs/<id>/state.json` holds a session credential (read 2026-12-07, keys only).
- The triage measured about 3.3 GB held by six lingering background sessions (INBOX-2, item 5).
- In the sandbox, Claude Code's daemon directory is unreadable, so the list may come back short (guess, from the sandbox config).
**Options:**
  A. `claude agents --json --all --cwd <root>`, 20 s timeout; "not checked: why" on any failure. Uses a documented interface, but the list may come back short.
  B. Hawthorne's own runs only (pid and alive files). No dependency on Claude Code, but it misses the sessions that hold the memory.
  C. Defer: tidy lists worktrees and branches only, and the exit criterion is re-planned at the check-in.
**Recommendation:** A because it is the supported route to the sessions that cost memory, and it never touches credential files. Confidence: high.
  What would change it: `claude agents --json` changing shape between versions.
  If it turns out wrong: sessions print "not checked"; worktrees and branches are unaffected.
**Timeline impact:** none for A or B; C changes S2's exit criteria.

### D-2: Where should the rule "stop what you started; don't poll what notifies you" go?   [blocks: T9, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by spec · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: the rule goes in rules/CORE-RULES.md only, as a `## Background work` section; no agent prompt or skill changes. Checked before deciding: Claude Code's sub-agents docs (code.claude.com/docs/en/sub-agents.md, "What loads at startup") say non-fork subagents load the full CLAUDE.md hierarchy unless they set omitClaudeMd, and headless.md says `claude -p` loads CLAUDE.md unless run with --bare; no kit agent sets omitClaudeMd and Hawthorne doesn't pass --bare. Codex second opinion: A. Not covered by the docs: whether background sessions load CLAUDE.md.
**Unblocked:** T9, T10
**Why it matters now:** the agent prompts and skills are pinned sources, so putting the rule there needs a locked edit you'd make at Tuesday's check-in.
**Context:**
- `tests/fixtures/render-0.4.0.sha256` pins every `agents/*.md` and `skills/*/SKILL.md` on both mocks; `rules/CORE-RULES.md` isn't pinned.
- Campaign D-7 A: a stage's tasks that need a pinned or locked edit are either edited by you at the check-in or kept out of the night.
- Every agent loads CORE-RULES through the installed rules. Whether each subagent gets them is a guess, unchecked.
- Polling has mostly stopped since 2026-11-17 (INBOX-2, item 6), so this rule mainly keeps it that way.
**Options:**
  A. CORE-RULES.md only, a `## Background work` section. No locked edit, and it runs unattended.
  B. Also one line in the five agent prompts and in the ship and hawthorne skills. Covers subagents for sure, but needs 14 recomputed sums at the check-in, next to S2b's own sum edits.
  C. Defer: no rule in 0.7.0, only `kit-info tidy`.
**Recommendation:** A because it adds no locked edit to a stage on the budget's last spare night. Confidence: medium.
  What would change it: finding that subagents don't receive the installed rules.
  If it turns out wrong: polling returns in subagent transcripts; B becomes a backlog entry for v0.8.0's bounded sum edit.
**Timeline impact:** none for A or C; B adds about 20 minutes to Tuesday's check-in.

### D-3: What target dates should core-0-7-0-tidy's two milestones have?   [blocks: spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by spec · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: M1 (spec approved and planned) 2026-12-08, M2 (merged to main) 2026-12-09, following campaign D-8 B.
**Unblocked:** spec
**Why it matters now:** the targets decide whether kit-status calls this spec on track or at risk, and I can't invent a date you didn't give.
**Context:**
- Campaign D-8 B, yours: S2 (this spec) runs Tuesday night 2026-12-08, and 0.7.0 lands 2026-12-12 at the earliest, the budget's last day, with no spare night (`docs/specs/core-0-7-0/campaign.md`, Goal).
- A stage needs an approved, planned spec before its prep (campaign Risks, row 3).
- The spec is about 11 tasks, all small or medium; S1c ran 8 tasks in one night.
**Options:**
  A. M1 (approved and planned) 2026-12-08; M2 (merged to main) 2026-12-09, the check-in after S2's night. kit-status flags at once if S2 slips.
  B. `none` for both: no at-risk lines, and the campaign alone tracks the dates.
  C. Defer: the spec keeps A's table until you edit it and run `kit-status sync`.
**Recommendation:** A because both dates follow from D-8 B, which you set. Confidence: high.
  What would change it: moving S2 to another night at Tuesday's check-in.
  If it turns out wrong: an at-risk line in kit-status; moving it is one table edit and a sync.
**Timeline impact:** none for any option; the dates only change what kit-status reports.

### D-4: Should `kit-info tidy --script` delete a stale `BRANCH_PREFIX` branch that only another `BRANCH_PREFIX` branch holds?   [blocks: T2, T6, T8]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by planner · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: R11 wins. Only the base or a remote-tracking branch of the base holds a `BRANCH_PREFIX` branch; one held only by another `BRANCH_PREFIX` branch (a stacked stage) is listed `kept: unmerged` and never deleted. `BRANCH_PREFIX` branches still hold `worktree-*` branches.
**Unblocked:** T2, T6, T8
**Why it matters now:** the spec says both yes and never, and T1's and T5's tests must pin one. A wrong guess deletes the local ref of a stacked ship branch.
**Context:**
- R2: a local `BRANCH_PREFIX` branch other than itself holds a branch. R8 step 3 deletes each stale, held branch (requirements.md).
- R11: no script line names "a `BRANCH_PREFIX` branch the base doesn't hold" (requirements.md).
- Moab stacks ship branches (`moab prep --stack`, campaign.md S1b), so ship/a inside an unmerged ship/b happens. Its commits survive; its ref goes.
- Elsewhere the spec chooses to keep when unsure (R2's squash merges).
**Options:**
  A. R11 wins. Only the base or its remote-tracking branch holds a `BRANCH_PREFIX` branch; otherwise it's `unmerged`. Prefix branches still hold `worktree-*` ones. Safest.
  B. R2 wins. R11 narrows to "a `BRANCH_PREFIX` branch nothing holds". It cleans more, but can drop a ref still to be pushed.
  C. Defer. A run takes A, the stricter reading.
**Recommendation:** A, because it keeps R11's guarantee and leans towards keeping, as R2 does. Confidence: high.
  What would change it: wanting merged stacked ship branches swept routinely.
  If it turns out wrong: stale ship branches stay listed as `kept: unmerged`. Moving to B is a few lines in lib/tidy.sh and one new test file.
**Timeline impact:** none for A or C. With B, T5's generator changes, which adds about 15 minutes.

### D-5: Which assertion of the locked `tests/test-kit-info-tidy.sh` gives way: the one-row count for the stack branch, or the holder on `worktree-heldpfx`?   [blocks: T2 merge, stage S2's `agent-verify fast`]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by hawthorne · **Decided:** 2026-12-07
**Answer (user):** A, counting by first field: edit the locked tests/test-kit-info-tidy.sh so that `row_of br <name>` counts only lines whose first field is the branch name (and that hold no wtdir- path). A holder named in another branch's row ("held by <name>") then no longer counts as a second row. Line 242's holder check on worktree-heldpfx and line 247's one-row check on <prefix>stackhigh both stay. This pins the branch row's layout to the name first, as lib/tidy.sh prints it (bb39fbb, lib/tidy.sh:202); R1 names the columns but not their order. The user makes the edit at this check-in, on the stage branch.
**Unblocked:** T2 merge, stage S2's `agent-verify fast`
**Why it matters now:** the locked test asks for two things no output can both give, so it fails 2 assertions (one per mock) however `lib/tidy.sh` prints. Only the user edits a locked test, at a check-in.
**Context:**
- `chk br worktree-heldpfx "+$(tok "${p}stackhigh")"` (test line 242) needs the heldpfx row to name `<prefix>stackhigh` as its holder (R2, D-4 A: prefix branches still hold `worktree-*` branches).
- `chk br "${p}stackhigh" ...` (line 247) calls `row_of br`, which fails unless exactly one line without `wtdir-` holds that name (lines 183-191). The heldpfx row is such a line, so stackhigh's own row makes two.
- Result on both mocks: `not ok - one row for br ship/stackhigh (found 2)` (web) and `... feature/stackhigh (found 2)` (workspace). The other 317 of 319 assertions pass.
- The implementation shows the holder, as R1 asks (`held by ship/stackhigh`). Code: `bb39fbb` on `worktree-agent-a4b5d67c3bdf0439e`; test: `37c7a41` on `worktree-agent-a81990de16beb0cb3` (lead's check: `row_of` at test lines 182-191 matches the literal name on any non-`wtdir-` line, so the contradiction is confirmed).
- Also worth knowing: the test's own `sane_full` runs a plain `git status` in `wtdir-stale` and `wtdir-dirty` after `wtage`, which rewrites their index mtime to the real clock (git 2.53 does here). I made `lib/tidy.sh` leave out an mtime later than `KIT_TIDY_NOW` when that hook is set, so the ages read as the test intends. With the real clock a later mtime counts as now.
**Options:**
  A. Edit the test: have `row_of br` skip lines that hold "held by" for the stack case, or have `chk br ... stackhigh` count rows by the line's first field. Effort: a few lines. Rules out nothing; keeps R1's holder in every row.
  B. Edit the test to drop the heldpfx holder token check. Effort: one line. Rules out pinning R2's "first by name" order for `worktree-*` branches.
  C. defer: the stage's `fast` run fails on this test, and T4, T6 and T8 stack on it.
**Recommendation:** A because it pins both R1 and R2 and costs the least. Confidence: high.
  What would change it: a wish to print holders in a different shape (for example on a separate line). If it turns out wrong: the test fails again at the next check-in; cost is one more edit.
**Timeline impact:** A or B: none once edited at the check-in. C: the stage cannot merge.
