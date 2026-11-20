# Decisions — core-workflow

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-workflow`.

### D-1: What may an overnight stage change under tests/, when every file there on main is a protected test?   [blocks: S1, S2, S3, S4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: set PROTECTED_TESTS="tests/test-*.sh tests/lib.sh tests/run.sh tests/stub-claude.sh" in .kit/verify.env. The test-suite files stay locked; the mock kits' files become editable for additions. New cases go in new test files. Changing or removing an existing mock line is parked.
**Unblocked:** S2, S3, S4
**Why it matters now:** each stage adds adapter keys, and the core's rules need a value for each one in a mock kit. As things stand, every one of those edits is blocked overnight, and the task parks.
**Context:**
- With PROTECTED_TESTS unset, the test guard locks `tests/*` (web kit `lib/hooks/lib-common.sh:209`). This repo's `.kit/verify.env` leaves it unset. That locks `tests/mocks/*/kit/adapter.conf`, `tests/lib.sh` and `tests/run.sh` too.
- Core AGENTS.md: a new key needs "a case in tests/test-kit-info.sh, and a value in at least one mock kit".
- `tests/run.sh` runs every `tests/test-*.sh`, so a new test file runs without editing anything.
- `.kit/verify.env` is git-excluded (D-15): local config that never ships.
**Options:**
  A. Set `PROTECTED_TESTS="tests/test-*.sh tests/lib.sh tests/run.sh tests/stub-claude.sh"`. Assertions stay locked and mocks become editable. New cases go in new test files. Must park: changing or removing an existing mock line.
  B. Leave it as is. Every task that adds a key parks, which is most of them.
  C. `touch .agent/allow-test-edits` each night: a blanket unlock, so a stage could loosen an assertion to get green.
**Recommendation:** A, because it unlocks only fixtures, and the morning diff shows any mock change. Confidence: medium-high.
  What would change it: a stage needing to change an existing assertion. That stage parks and comes up at the check-in.
  If it turns out wrong: a mock edit that weakens a test shows in the review diff; revert it and protect `tests/mocks/` again.
**Timeline impact:** A: none. B: about a night more per stage, re-running parked tasks. C: none.

### D-2: Are all six specs written before S1, or each stage's specs at the check-in before it?   [blocks: S1 start, S2-S4 prep]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: all six specs (user-steps, core-hooks, core-verify, core-pipeline, capability-slots, core-install) are written and approved before S1, in this sitting and maybe one more. Check-ins stay at about ten minutes; a later spec changes only through a re-plan and re-approval.
**Unblocked:** S1, start, S2-S4, prep
**Why it matters now:** a stage can't be prepared until its specs are approved, and specs hold the adapter contract (keys, slots, names). Designing that piecemeal risks S1's keys being redone in S3.
**Context:**
- Six specs: user-steps, core-hooks, core-verify, core-pipeline, capability-slots, core-install (campaign.md, Stages).
- Hawthorne's preflight checks that every covered spec is approved (core `lib/hawthorne/run.sh:185`).
- Triage item 12, step 1: contract design comes first and is interactive; new keys go into ADAPTER.md first (core AGENTS.md).
- Check-ins are meant to take about ten minutes (moab skill).
- The time estimates below are guesses based on the triage's 4-8 h of your attention.
**Options:**
  A. All six now, in this sitting and maybe one more, about 2-3 h of your time. Check-ins then stay at ten minutes. A later spec changes only through a re-plan and re-approval.
  B. S1's two now, and each later stage's specs at the check-in before it, which makes those check-ins 30-45 min. Specs can draw on code already moved, but the contract gets designed piecemeal.
**Recommendation:** A, because the contract is one design and the decisions are yours either way. Confidence: medium.
  What would change it: wanting S1 to run tonight. Then B, with the full ADAPTER.md key list designed now.
  If it turns out wrong: re-plans pile up at check-ins. Each costs a re-approval.
**Timeline impact:** A: S1 starts after the specs, probably night 2. B: S1 can start tonight; check-ins get longer.

### D-3: Should the core's shell guard refuse an agent running a script from ACTIONS_DIR?   [blocks: core-hooks, user-steps T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: core-hooks' shell guard and Hawthorne's forbidden list refuse running a file under ACTIONS_DIR (bash, sh, source, ., or the path itself); reading it (cat) stays allowed. Blocked and allowed cases on both mock kits. The user took the recommendation, 2026-11-14, as the up-front approval for the forbidden-list addition.
**Unblocked:** core-hooks, T3
**Why it matters now:** user-steps D-2 puts the user's multi-command steps (pushes, installs, `moab start`) in `.agent/actions/*.sh`, which are the very commands guards block for agents. core-hooks has to know in S1 whether its shell guard gets the rule.
**Context:**
- The guards read command text: "a tripwire and not a boundary: a script that pushes from inside can't be seen" (lib/hawthorne/policy.sh:4-5). `bash .agent/actions/03-push.sh` passes them today.
- The hawthorne skill already tells the lead not to try "a script that does the same thing" (skills/hawthorne/SKILL.md:79-81). That's text, with nothing enforcing it.
- The user runs scripts with `! bash <path>` in a session. The hooks docs say PreToolUse fires "on every tool call inside the agentic loop" and don't mention `!` (code.claude.com/docs/en/hooks). Guess: a guard rule wouldn't block the user's own `!` run. A night task can test it with a logging hook.
**Options:**
  A. core-hooks' shell guard and Hawthorne's forbidden list refuse running a file under ACTIONS_DIR (`bash`, `sh`, `source`, `.`, or the path itself). Reading it (`cat`) stays allowed. Each rule gets blocked and allowed cases on both mock kits. About 15 lines.
  B. The rule text only ("you never run an action script"), relying on review.
  C. Defer. The default is B: core-hooks moves as specified, and user-steps states the rule.
**Recommendation:** A, because it makes the convention we're adding safe. Confidence: medium.
  What would change it: if `!` commands do go through the hook. Then A blocks the user too, and B is right. If it turns out wrong: you'd see it the first time you run a script with `!`. To undo it, remove one pattern.
**Timeline impact:** A: about 30 minutes added to S1's core-hooks work. B: none.

### D-4: What is the status skill called, given that Claude Code already has a built-in /status?   [blocks: core-pipeline T2, core-install MIGRATION.md]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: use kit-status. The status skill is /kit-status in every kit: the core's SKILL_STATUS default becomes kit-status, and the web kit drops its SKILL_STATUS line when it slims.
**Unblocked:** core-pipeline, T2, core-install, MIGRATION.md
**Why it matters now:** D-18 names it `/status`, and core-install's migration note lists every renamed command. A skill that shares a built-in's name may never be reached (a guess: which one wins isn't documented here). If so, the user types `/status` and gets Claude Code's own screen instead.
**Context:**
- D-18 (web kit `docs/specs/decisions.md:257`) picked `/status`. Its "what would change it" is "name clashes with Claude Code built-ins".
- The core already defaults `SKILL_STATUS` to `status` (`lib/adapter.sh:33`), while ADAPTER.md's row says "Claude Code has a built-in `/status`, so pick another". The web kit sets `web-status` (its `lib/kit/adapter.conf`).
- The other D-18 names (`/spec`, `/ship`, `/verify`, `/onboard`) don't match any built-in in this session's command list. That was read today; later Claude Code versions could add one.
**Options:**
  A. `/kit-status`: the same word as the command whose output it explains. The core default becomes `kit-status`, and the web kit drops its `SKILL_STATUS` line when it slims. One name in every kit.
  B. `/progress`: short and unclaimed, but a new word, unrelated to the CLI.
  C. Keep kit-prefixed names (`/web-status`) as the one exception to D-18. No retraining, but the name differs per kit.
  D. `/status` anyway, accepting the clash.
**Recommendation:** A, because it can't clash with a built-in, matches the CLI you already type, and keeps D-18's single name across kits. Confidence: medium.
  What would change it: if you'd rather the skill and the CLI had different names, so it's clear which one you're running. Then B.
  If it turns out wrong: it's one adapter default plus a reinstall, and the migration note names the new command.
**Timeline impact:** none, for every option.

### D-5: How does a new adapter key get into tests/test-kit-info.sh, which checks the exact key list, when D-1 locks that file?   [blocks: S1, S2, S3, S4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: before S1, change tests/test-kit-info.sh once, with the user's OK, so that both expected key lists come from fixture files (tests/fixtures/kit-info-defaults.tsv and tests/fixtures/kit-info-full.tsv). The fixtures are outside PROTECTED_TESTS, so stages add lines there; the assertions stay locked.
**Unblocked:** S1, S2, S3, S4
**Why it matters now:** a new fact, unknown when D-1 was decided. Adding any key to lib/adapter.sh fails a locked test, so every task that adds a key parks, which is the thing D-1 was meant to prevent.
**Context:**
- test-kit-info.sh:68 says "no key is missing or extra" against a literal list (:12-66), and :197 compares a full kit's keys exactly, the same way.
- D-1: `PROTECTED_TESTS` covers `tests/test-*.sh`, and the mock kits take additions. AGENTS.md: a new key gets "a case in tests/test-kit-info.sh".
- user-steps adds `ACTIONS_DIR`. Guess: core-hooks, core-verify, capability-slots and core-install add keys too.
- Adding the keys to the test on main ahead of time fails `tests/run.sh` there, and preflight runs verify on the base.
**Options:**
  A. Before S1, change test-kit-info.sh once, yourself or interactively with your OK, so that both expected lists come from fixture files (`tests/fixtures/kit-info-defaults.tsv`, `-full.tsv`). The fixtures are outside `PROTECTED_TESTS`, so stages add lines there. That's about 10 lines, keeps the assertions locked, and leaves the data editable, in line with D-1.
  B. Unlock test-kit-info.sh for the campaign. A stage could then change its assertions too; the morning diff shows any change.
  C. Defer. Every key-adding task parks, and you add the keys to the test at each check-in.
**Recommendation:** A, because it keeps D-1's rule (assertions locked, data open) and costs one edit. Confidence: medium-high.
  What would change it: you'd rather not touch a test file even once. Then B. If it turns out wrong: a fixture line that weakens a check shows in the review diff; revert it.
**Timeline impact:** A: about 15 minutes before S1. B: none. C: about one night more per stage.

### D-6: What is the status skill called, given that Claude Code has a built-in /status?   [blocks: core-pipeline templates, core-install MIGRATION.md, user-steps skills/status]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A, as already decided in D-4 ("use kit-status"): the status skill is /kit-status in every kit; SKILL_STATUS defaults to kit-status and kits drop their override. D-6 duplicates D-4.
**Unblocked:** core-pipeline, templates, core-install, MIGRATION.md, user-steps, skills, status
**Why it matters now:** MIGRATION.md's renamed-commands table, and the templates core-pipeline writes, name this skill. D-18's `/status` can't be reached as a skill, because the built-in takes the name.
**Context:**
- D-18 (the web kit's repo decision log) chose `/status`, and named a clash with a built-in as "what would change it".
- ADAPTER.md has SKILL_STATUS default `status`, with "Claude Code has a built-in /status, so pick another". That default is in lib/adapter.sh KA_KEYS.
- Every kit overrides it today: the web kit as `web-status`, the mock kits as `mw-status` and `ws-status`.
- WEB-RULES' "How work flows" names the status skill, and core-pipeline turns that section into a core template.
**Options:**
  A. Make `/kit-status` the core default (SKILL_STATUS=kit-status). It's the same in every kit, and named after the CLI whose output it quotes. Kits drop their override.
  B. Keep `status` as the default, with every kit overriding it, as today. Names differ per kit, against D-18's aim.
  C. Another generic name, such as `/progress`.
  (Defer: B, and MIGRATION.md tells kits to keep their override.)
**Recommendation:** A, because it keeps one name in every kit and avoids the built-in. Confidence: medium.
  What would change it: preferring a shorter name. If it turns out wrong: change one key default and reinstall. The installer's prune removes the old skill file.
**Timeline impact:** none for any option.

### D-7: How do new adapter keys pass `tests/test-kit-info.sh`, which checks the exact key list and is locked by D-1?   [blocks: S1, S2, S3, S4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** Close as duplicate: D-7 duplicates D-5; D-5's answer applies (fixture files tests/fixtures/kit-info-defaults.tsv and tests/fixtures/kit-info-full.tsv, one reviewed edit of tests/test-kit-info.sh before S1).
**Unblocked:** S3, S4
**Why it matters now:** every stage adds keys (core-verify adds eight; user-steps proposes `ACTIONS_DIR`). The test fails on any extra key, and no stage may edit it, so each stage would end red.
**Context:**
- `tests/test-kit-info.sh:12-68` compares `kit-info --json` with a fixed list of every key and default: "no key is missing or extra".
- core-workflow D-1: `tests/test-*.sh` stay protected; new cases go in new files; mock kits take additions.
- Core AGENTS.md:28 asks for "a case in tests/test-kit-info.sh" per new key.
**Options:**
  A. Before S1, one reviewed edit: that assertion reads its rows from `tests/fixtures/adapter-keys.tsv` (unprotected), and stages append rows there. The same check, with its data moved. AGENTS.md:28 points at the fixture.
  B. Unprotect `tests/test-kit-info.sh` for the campaign. Stages may only append rows to its list; review rejects anything else.
  C. Keep it locked. Stages park their rows and you add them at each check-in. Each stage's exit criterion fails until then.
**Recommendation:** A, because the assertion stays locked and each added row shows in the morning diff. Confidence: medium.
  What would change it: not wanting any test edit before S1. Then B.
  If it turns out wrong: a fixture row that hides a missing key shows in review; revert it.
**Timeline impact:** A: about 15 minutes before S1. B: none. C: a red exit criterion every stage until its check-in.


### D-8: Does the core's agent-verify support multi-repo workspaces from S2, and where does the stamp live there?   [blocks: S1 (core-hooks' gate), S2 T20-T21]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: support workspaces in S2. The root is the workspace root, modules and scanners run per repo, and one stamp there covers every repo; a linked worktree is verified alone, with its own stamp. This matches the gate rule the core-hooks spec designs (its R13 and kit_scope).
**Unblocked:** S1, (core-hooks', gate), T20-T21
**Why it matters now:** the Stop gate (S1) and agent-verify (S2) must agree on the stamp's root, or every stop in a workspace is blocked, or none is.
**Context:**
- kit-status already reads a workspace's stamp at its root and fingerprints every repo (`lib/status/check.sh:150-153`, `lib/common.sh:110-123`).
- The web kit's driver knows one repo (its `lib/verify:52`); the workspace mock has its own verify command (`adapter.conf:16`).
- D-21 gives the work kit "its build-tool module", which suggests it runs the core's driver (a guess).
- `kc_find_root` would send a worktree inside a workspace to the workspace root, verifying the main repos instead.
**Options:**
  A. Yes: the root is the workspace root, modules and scanners run per repo, and one stamp there covers every repo. A linked worktree is verified alone, with its own stamp. The gate uses the same rule. About 240 lines more.
  B. Not in S2: in a workspace the driver fails with "workspace mode isn't supported yet". A later spec adds it.
  C. Defer: the agent would use A.
**Recommendation:** A, because the work kit is the campaign's second consumer and kit-status already defines the workspace stamp. Confidence: medium.
  What would change it: the work kit keeping its own verify command for now.
  If it turns out wrong: a gate blocking every workspace stop; the both-mocks tests should catch it.
**Timeline impact:** A: about an hour more in S2; T20–T23 may need another night. B: none now.


### D-9: Are stack modules child processes speaking a line protocol, or bash files the driver sources?   [blocks: S2 T5-T10; the work kit's module]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: child process. A module is called as `<module> <verb>`; its plan prints lines the driver checks, then runs. The driver keeps the runner, SKIP, test evidence and the stamp, and the core's js and py modules follow the same contract as a kit's.
**Unblocked:** S2, T5-T10;, the, work, kit's, module
**Why it matters now:** the work kit will write its build-tool module against this contract. Changing it after the release means rewriting every module.
**Context:**
- Core AGENTS.md: a kit's code runs only in a child bash (`ka_call`), so nothing it writes can replace a core function or change the core's state.
- The web kit's `js.sh` and `py.sh` are sourced and call the driver's `step` and `skipped` (`lib/vlib/js.sh:110-146`). A sourced module could redefine `write_stamp`, which clears the Stop gate.
**Options:**
  A. Child process: `<module> <verb>`; `plan` prints `step`, `need`, `note`, `warn` and `untested` lines that the driver checks, then runs (design.md). The driver keeps the runner, SKIP, evidence and stamp.
  B. Sourced, as today: a smaller port, but a kit's module runs inside the driver and can change anything, the stamp included.
  C. Hybrid: the core's modules sourced, kits' as child processes. Two contracts to keep in step.
**Recommendation:** A, because it keeps the core's rule for kit code, and moving a module between layers (D-21) becomes a file move. Confidence: medium-high.
  What would change it: a module that must interleave its own logic between steps. None in the sources does.
  If it turns out wrong: awkward modules. New line kinds can be added without breaking existing ones.
**Timeline impact:** A: about an hour more in S2 than B (an estimate from `js.sh`'s 146 lines). B and C: none.


### D-10: Which of the shell guard's rules are built into the core, and which move to the web kit's adapter?   [blocks: core-hooks T3, T6; core-install T18 MIGRATION.md]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: the eight hosting-provider rules move to the web kit's GUARD_PROD_RULES; publishing, production migrations, non-local databases and ORMs, .env reads and snapshot rewrites stay built into the core. MIGRATION.md lists the eight lines, and core-hooks T6's parity test pins them. Taken knowing that Hawthorne's core forbidden list already names those providers for runs, so a kit that doesn't add the lines has no interactive guard on them.
**Unblocked:** T18, MIGRATION.md
**Why it matters now:** core-hooks T3 writes the built-in lists, and MIGRATION.md must say what the web kit adds. A rule that moves to the adapter and is left out at sync makes that guard looser, unseen.
**Context:**
- The web kit's guard (`lib/hooks/guard-bash.sh:31-63`): eight hosting-provider rules; publishing; Prisma production migrations; non-local databases and ORMs; `.env` reads; snapshot rewrites.
- D-21 (decided): the core holds the "baseline production guards (kits only add to them)"; the web kit the "web deploy CLIs".
- In runs, Hawthorne already forbids every deploy CLI (`lib/hawthorne/policy.sh:46`). core-hooks is written for A.
**Options:**
  A. The eight providers go to the web kit's `GUARD_PROD_RULES`; the rest stays built in. MIGRATION.md lists the eight lines, and T6's parity test pins them.
  B. Everything stays built in. Simplest, no migration risk; reads D-21 loosely.
  C. Also move the ORMs, snapshot rule and test globs to the JS/Python modules. S1 then depends on S2, and a kit without those modules has no test protection.
**Recommendation:** A, because it is D-21 as written and the parity test catches a gap. Confidence: medium.
  What would change it: the work kit wanting those providers blocked too (then B). If it turns out wrong: moving rules between the core list and the adapter is one task.
**Timeline impact:** A and B: none. C: core-hooks T3 moves behind S2.

### D-11: When a kit sets no VERIFY_STAMP, is the Stop gate off, or do the gate and agent-verify fall back to .agent/verify-stamp?   [blocks: core-hooks T4, T7; core-verify T3, T4, T11; core-install T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: with VERIFY_STAMP empty, the Stop gate is off and kit-info health WARNs; agent-verify writes no stamp and paths says so. MIGRATION.md tells kits on the core's agent-verify to set VERIFY_STAMP=.agent/verify-stamp. No fallback path in kit_stamp_file.
**Unblocked:** core-hooks, T4, T7;, T3, T4, T11;, T5
**Why it matters now:** the two specs disagree. core-hooks R14 turns the gate off when the key is empty; core-verify R9 and its `kit_stamp_file` fall back to `.agent/verify-stamp`. They share one function, so S1 has to pick.
**Context:**
- `VERIFY_STAMP` defaults to empty. The web mock sets it; the workspace mock doesn't (its `ws-verify` writes none).
- `kit-status --check` compares a stamp only when the key is set (`lib/status/check.sh:148,186`); the campaign rules out changing kit-status.
- `hooks/kit-hooks.json` marks the gate `needs: [VERIFY_STAMP]`, so core-install skips it for such kits.
**Options:**
  A. Gate off when unset; health WARNs. agent-verify then writes no stamp and `paths` says so. MIGRATION.md tells kits on the core's agent-verify to set `VERIFY_STAMP=.agent/verify-stamp`.
  B. Both fall back to `.agent/verify-stamp`: a kit whose verify writes no stamp is blocked at every stop, and kit-status disagrees with the gate.
  C. Give the key that default: changes kit-status for every kit without it.
**Recommendation:** A, because nothing changes for any kit until it asks for the gate, and the WARN keeps it visible. Confidence: high.
  What would change it: wanting the gate on with no adapter line at all. If it turns out wrong: health's WARN names each kit without a gate; turning it on is one adapter line.
**Timeline impact:** none for any option.

### D-12: Does a kit give its tool install hints as data (TOOL_HINTS) or as a function (kit_tool_hint)?   [blocks: core-verify T1, T2; core-install T1, T2, T9, T10]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: function only. A kit gives install hints through kit_tool_hint <tool> (exit 3: not the kit's), which both agent-verify (lib/verify/tools.sh) and kit-info tools ask; the TOOL_HINTS key is dropped from core-verify.
**Unblocked:** core-verify, T1, T2;, core-install, T1, T2, T9, T10
**Why it matters now:** the two specs add one thing twice. core-verify adds the key `TOOL_HINTS` (`<tool>|<hint>`, read by agent-verify and `lib/verify/tools.sh`). core-install adds `kit_tool_hint <tool>` (exit 3: not mine), read by `kit-info tools`. Kits would fill both, and they could disagree.
**Context:**
- The web kit's hints are `reinstall_hint` (`lib/hooks/lib-common.sh:160-172`). Most are fixed text, but chromium and playwright-mcp are computed from a pinned version and a function (:168-169).
- core-install also adds `kit_probe_tool` and `kit_install_tool`, which have to be code. Hints are read only when a tool fails, never in a hook.
- `kit-info tools` sources core-verify's `lib/verify/tools.sh` for the probes (this reconcile), so both commands can share one hint lookup.
**Options:**
  A. Function only: `kit_tool_hint`, asked by both commands; `TOOL_HINTS` is dropped. It handles computed hints. A child bash per failed tool.
  B. Data only: `TOOL_HINTS`; `kit_tool_hint` is dropped. Visible in `kit-info`, but computed hints become literal text, kept in step by hand.
  C. Both: the function first, then the key. Two places to look.
**Recommendation:** A, because the web kit's hints already need code, and it sits beside the other two tool functions. Confidence: medium.
  What would change it: wanting every hint visible in `kit-info` output. If it turns out wrong: adding a data key later is additive.
**Timeline impact:** none; A removes one key from core-verify T2.

### D-13: May /onboard write E2E_FRAMEWORK into a repo's config without asking, when the kit's default and the detected surface agree?   [blocks: core-pipeline T6; capability-slots T7, T8]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: capability-slots R30 stands. When the e2e slot is filled only by the kit's default and kit-info slots suggest e2e agrees, /onboard writes E2E_FRAMEWORK into the repo's config without asking and names it in the hand-off; otherwise it files the brief. core-pipeline R15 changes to match.
**Unblocked:** core-pipeline, T6;, capability-slots, T7, T8
**Why it matters now:** the two S3 specs say opposite things for the same onboarding step, and the onboard template core-pipeline writes in T6 needs one.
**Context:**
- core-pipeline R15: the agent writes `E2E_FRAMEWORK` only after the user answers the e2e brief.
- capability-slots R30: when the slot is filled only by the kit's default and `kit-info slots suggest e2e` agrees, write it without asking and say so in the hand-off; otherwise file the brief.
- Nothing new runs either way: the kit's default already fills the slot. Writing it pins the choice, so a later kit default doesn't move it.
- Onboarding stages its files and commits nothing; the user sees the staged line (web kit onboard step 9).
**Options:**
  A. capability-slots R30: write when they agree, name it in the hand-off; brief otherwise. One question fewer in the common case.
  B. core-pipeline R15: always file the brief and wait. Every onboarding asks, even when the answer is obvious.
  C. Write nothing when they agree (the kit default fills the slot); brief only when unfilled or they disagree. Nothing pinned.
**Recommendation:** A, because the user still reviews the staged line, and it saves a question. Confidence: medium.
  What would change it: wanting every committed config line to come from an answer. If it turns out wrong: the user deletes one staged line.
**Timeline impact:** none for any option.

### D-14: S2 and S4 each hold more than one night of tasks: re-plan the campaign before approval, or let check-ins split them?   [blocks: campaign re-approval, S2 prep, S4 prep]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: re-plan the campaign before approval into six stages: S1, S2a (core-verify T1-T19), S2b (core-verify T20-T23), S3, S4a (core-install T1-T12), S4b (core-install T13-T19). Six nights, with the USD total raised from $300 to $360. Taken over splitting S2 only (5 nights, $300) and over letting check-ins split the stages.
**Unblocked:** campaign, re-approval, S2, prep, S4, prep
**Why it matters now:** each stage's exit criteria say "every <spec> task is done". A stage too big for its night can't meet them, and campaign changes need your re-plan and re-approval.
**Context:**
- Tasks per stage: S1 12 (user-steps 3, core-hooks 9), S2 23 (core-verify; its tasks.md says T20-T23 may not fit), S3 15, S4 19 (core-install, "likely two nights" after its D-1 = C).
- Only history: two trial runs of 2 small tasks, 8 and 23 minutes, $2.60 and $3.49. Guess: 10-14 tasks of ~200 lines a night.
- Budget: $300 total, so 5 nights at $60. Split points the specs name: core-verify T20-T23; core-install T13-T19.
**Options:**
  A. Re-plan now: S2a (core-verify T1-T19), S2b (T20-T23), S4a (core-install T1-T12), S4b (T13-T19). 6 nights; USD total to $360.
  B. Keep 4 stages; a check-in splits what's left, after a night that ends with an unmet exit criterion.
  C. Cut scope back: core-install D-1 to A, and D-8's workspaces deferred. Supersedes two decisions; S2 still tight.
**Recommendation:** A, because the split points exist and each night can then end clean. Confidence: medium.
  What would change it: S1 finishing its 12 tasks in under 4 hours. If it turns out wrong: merge S2b into S2a at a check-in.
**Timeline impact:** A: 6 of 10 days, +$60. B: the same nights, with longer check-ins. C: 5 nights.

### D-15: How do the campaign's untracked specs get onto main before S1's preflight?            [blocks: S1, prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by lead · **Decided:** 2026-11-14
**Answer (user):** A: the agent commits all of docs/specs/ on main once both plans are written, working files included; one local commit, no push.
**Unblocked:** S1, prep
**Why it matters now:** Hawthorne's preflight FAILs on a dirty tree, and a stage branch cut from main would not contain the specs it implements. S1 can't be prepared until `docs/` is on main.
**Context:** `git status` shows all of `docs/` untracked; `git log -- docs` is empty. 38 files, ~5,700 lines across the six specs and the campaign. Besides the specs, it holds working files: `core-workflow/briefs/R1-R5`, `core-hooks/questions/Q1-Q2`, `*/questions-*.md` and `*/briefs/` (already filed as D-1 to D-14), and `core-workflow/campaign.md.before-replan` (a backup from the D-14 re-plan). web-planner is writing `plan.md` for user-steps and core-hooks now (preflight requires it).
**Options:**
  A. The agent commits all of `docs/specs/` on main once both plans are written: one local commit, no push. Effort: none. Risk: working files are kept in history.
  B. The same, but leaving out `campaign.md.before-replan`, `briefs/` and `questions*`, which the agent deletes after checking each one was filed as a D-id. The history stays cleaner, but it costs a few minutes and removes files that can't be recovered.
  C. The user commits it from their own shell.
**Recommendation:** A, because it's reversible and the working files record why things were decided. Prune later if wanted. Confidence: medium.
  What would change it: wanting the history free of scratch files. If it turns out wrong: a later commit deletes them; no stage depends on them.
**Timeline impact:** none for any option, as long as it's done before tonight.

### D-16: core-hooks never got its review or full verify last night: finish it in the daytime today, or give it tonight?            [blocks: S1 merge, S2a prep]  [reversible: yes]
**Status:** superseded · **Raised:** 2026-11-15 by moab-checkin · **Decided:** 2026-11-15 · **Superseded:** 2026-11-15 by D-18
**Answer (user):** B: tonight is S1b, the core-hooks wrap-up (full verify, change report, review with Codex, fixes for the Stop-gate fail-open and the forbidden-list flag gap, verifier), stacked on S1's branches. S2a moves to the next night. Chosen by the user at the 2026-11-15 check-in.
**Unblocked:** S1, merge
**Why it matters now:** S2a depends on S1 merged. core-hooks (4,899 lines on its ship branch, with user-steps stacked under it) has had no `agent-verify full`, no change report, no review and no verifier, and it holds a known fail-open.
**Context:**
- The 6h budget ran out after T9 (report-20261114T234958Z.md, "no change report, because the run stopped first"); `kit-status core-hooks --line`: "next: agent — /web-ship core-hooks (integrate, then review)".
- `hooks/kit-require-verify.sh:52` on the branch: `changed=$(kit_changed_source …)` ignores the exit status, so an error means an empty list and `exit 0`. That breaks the campaign scope limit "Guards stay fail-closed".
- Journal 06:02: the run forbidden-list action-script entry misses a flag between the shell and the path (`bash -x .agent/actions/x.sh`), and the shell guard catches it.
**Options:**
  A. Today, with you here: `/web-ship core-hooks` (review with Codex, fix both items with tests, full verify, verifier), then you merge both S1 branches. S2a runs tonight from main.
  B. Give tonight to the wrap-up as an "S1b" stage. S2a slips a day.
  C. Stack S2a on the unreviewed branch (`--stack`). S2a would build on a fail-open gate it reads (T11).
**Recommendation:** A. A review is better with you awake, and tonight stays free for new work. Confidence: high.
  What would change it: no time today (then B). If it turns out wrong: the review runs long and S2a starts tomorrow, the same as B.
**Timeline impact:** A none; B +1 day (finish 2026-11-21); C none, but rework risk.

### D-17: S2a (core-verify T1–T19, still unplanned) won't fit one night: split S2 into three stages?            [blocks: S2a prep, campaign re-approval]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-15 by moab-checkin · **Decided:** 2026-11-15
**Answer (user):** A: S2 runs as three stages: S2a core-verify T1-T11, S2b T12-T19, S2c T20-T23, exit criteria moving with their tasks. core-verify gets its plan.md before S2a. Chosen by the user at the 2026-11-15 check-in.
**Unblocked:** S2a, prep, campaign, re-approval
**Why it matters now:** Tonight's stage must fit 6h. If it doesn't, the night ends mid-spec again, with no review.
**Context:**
- Journal lesson (S1): 12 tasks "only just" fit 6h, at 25–45 min each, with fast verify growing from 3 to 9 min; the wrap-up didn't fit.
- core-verify tasks.md: about 2,300 lines; S2a is 19 tasks; there is no plan.md yet (`kit-status core-verify --line`: "plan it").
- Budget: day 2 of 10, $42.76 of $360 spent ($42.76 a stage so far, with a $60 nightly cap).
**Options:**
  A. Three stages: S2a T1–T11 (keys, driver, stacks, js, py, the stamp against S1's gate); S2b T12–T19 (formatter hook, scanners, diff/paths, audit, formal, e2e); S2c T20–T23 (workspaces, exit check). Exit criteria move with their tasks (diff/paths and the formatter slot go to S2b). Plan core-verify today. That makes 7 stages: finish about 2026-11-21, about $300 at the current rate.
  B. Keep S2a at 19 tasks and let the next check-in split what's left.  C. Two stages, re-cut: S2a T1–T11, S2b T12–T23 (12 tasks, S1's size, no room for the wrap-up).
**Recommendation:** A. It's the only cut where each night ends in a reviewed branch. Confidence: medium.
  What would change it: a plan.md showing tasks smaller than S1's. If it turns out wrong: S2a ends early; fold S2c into S2b at the next check-in.
**Timeline impact:** A +1 day; B 0 on paper, likely +1 anyway; C 0, with a review squeezed.

### D-18: S1b can't be a wrap-up alone; give core-hooks a T10 (the two review fixes) so tonight runs its review?            [blocks: S1b prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by moab-checkin · **Supersedes:** D-16 · **Decided:** 2026-11-15
**Answer (user):** A: core-hooks gets T10 (the Stop gate blocks when kit_changed_source fails; T9's forbidden-list entry refuses the flag forms the shell guard refuses), tests in a new file per D-1. S1b covers core-hooks: T10, stacked on S1, and its wrap-up (full verify, change report, review with Codex, verifier) follows. Chosen by the user at the 2026-11-15 check-in.
**Unblocked:** S1b, prep
**Why it matters now:** D-16 chose B (tonight's S1b finishes core-hooks). As planned, that night would stop at once, with no review.
**Context:**
- `hawthorne init` queues only tasks that aren't done (lib/hawthorne/run.sh:300); the wrap-up (`spec`, `complete: true`: full verify, reviewer, verifier) only fires after one of the spec's tasks ran in the night (run.sh:353). core-hooks is 9/9 done. Changing Hawthorne is out of scope.
- Two known defects on the branch break core-hooks' own requirements: the Stop gate passes when `kit_changed_source` errors (hooks/kit-require-verify.sh:52, against requirements.md:20, fail-closed); T9's entry misses a flag before the path (`bash -x …`, against R31b, "the same forms R31a refuses").
**Options:**
  A. Add T10 to core-hooks' plan.md: fail-closed on that error and the flag forms, tests in a new file (D-1). S1b covers `core-hooks: T10`, stacked on S1, and the wrap-up follows.
  B. Do the wrap-up today by hand instead (D-16 A).
  C. Defer: S1b doesn't run tonight, and the campaign loses a night.
**Recommendation:** A: it's what D-16 B meant, done through the tools as they are. Confidence: high.
  What would change it: you'd rather review today. If it turns out wrong: T10 parks, and the morning has the review to do by hand.
**Timeline impact:** A as D-16 B (+1 day); B none; C +1 day more.

### D-19: Which of S1b's open core-hooks review findings go into the follow-up work?            [blocks: S1b exit 2, core-hooks ship]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by moab-checkin · **Decided:** 2026-11-15
**Answer (user):** A: core-hooks gets T11 (D-2: `kc_repo_changed` and `kit_changed_source` propagate git failures; F2: an unreadable deny- or allow-commands file refuses everything; F3: the T9 entry matches only a shell's `-c`, so reads like `ls -lc` and `wc -c` pass) and T12 (the shell guard and the run guard refuse action scripts run after `cd` into ACTIONS_DIR, with the cwd inside it, or behind `env`/`exec`/`nohup`/`timeout`; the shell guard checks every DB URL on a line and strips only the copy's own operands before the env-file check, with R3 and R31a amended). This also confirms core-hooks D-2 (A, decided by Hawthorne). Chosen by the user at the 2026-11-15 afternoon check-in.
**Unblocked:** exit, 2, core-hooks, ship
**Why it matters now:** core-hooks can't be READY with confirmed findings open, and S2a's exit 2 builds on its Stop gate.
**Context:**
- Verifier, `.agent/evidence/ship/core-workflow-s1b-core-hooks.md`: NOT READY, 3 confirmed findings open. They are core-hooks D-2 (`lib/kit-common.sh:59-64,72-77` swallow git failures, so the Stop gate fails open, against R33), F2 (`lib/kit-rules.sh:104` skips an unreadable deny file, so it fails open) and F3 (`HW_C`'s `-[a-z]*c` in `lib/hawthorne/policy.sh:61` refuses `ls -lc`/`wc -c` on ACTIONS_DIR, against R31b).
- `docs/proposals/core-hooks-review.md` on the S1b branch has two more briefs that go past the spec: action scripts run after `cd` or behind `env`/`exec`/`nohup`/`timeout`, and two R3 parity bypasses (two DB URLs on one line; `cp .env.example .env && <read the real env file>`).
**Options:**
  A. T11: D-2, F2, F3. T12: the cwd and wrapper forms and both bypasses, amending R3 (an exception list) and R31a. Both only tighten.
  B. T11 only; the other two are a known tripwire limit, noted in MIGRATION.md.
**Recommendation:** A, because each item fails open and the core may be stricter than a kit. Confidence: medium.
  What would change it: a core-install parity test pinning the web kit's answers. If it turns out wrong: that test fails; cheap to undo.
**Timeline impact:** A: two S tasks. B: one.

### D-20: When does the core-hooks follow-up (T11, T12) run?            [blocks: S2a prep, S1 and S1b merge]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by moab-checkin · **Decided:** 2026-11-15
**Answer (user):** C: today, with the user there, `/web-ship core-hooks` runs T11 and T12 (tests first, implement, review with Codex, full verify, verifier) on top of `ship/core-workflow-s1b-core-hooks`. Then the user merges S1 and S1b, core-verify gets its plan.md, and S2a runs tonight from main. Chosen by the user at the 2026-11-15 afternoon check-in.
**Unblocked:** S2a, prep, S1, and, S1b, merge
**Why it matters now:** S2a depends on S1b, which isn't merged, and core-verify has no plan.md yet (D-17 said it gets one before S2a).
**Context:**
- `moab checkin core-workflow`, 2026-11-15: 2/8 stages, day 2 of 10, $49.43 of $360, forecast 2026-11-21. S1 and S1b are unmerged, stacked.
- `kit-status core-verify --line`: "0/23 tasks, next: plan it".
- S1b fit T10 and the full wrap-up in about 1h20m (journal, 08:37).
**Options:**
  A. Tonight as S1c, stacked on S1b; core-verify planned today. Forecast 2026-11-22.
  B. Fold into S2c; the user merges S1 and S1b today and S2a runs tonight. Forecast 2026-11-21.
  C. Daytime now, by hand: `/web-ship core-hooks` with the user, then the merges, core-verify's plan, and S2a tonight from main.
**Recommendation:** A, because S2a can't run tonight without a plan and its exit 2 checks this gate. Confidence: medium.
  What would change it: the user having time today. If it turns out wrong: S2a slips a day.
**Timeline impact:** A +1 day; B none; C none, at about 1.5h of the user's time today.

### D-21: Where do the D-4 and D-6 fixes (S2a review finding 3, coverage after a run) go tonight?            [blocks: S2b prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by lead · **Decided:** 2026-11-16
**Answer (user):** A. A new core-verify T24, "S2a review follow-ups (D-4, D-6)", in S2b before T8 and T16, with its own test file; S2b's Covers gains T24. The user re-runs moab approve.
**Unblocked:** S2b, prep
**Why it matters now:** core-verify D-4 and D-6 are decided (A, A), but no S2b task owns the files they change. Without a home, tonight's lead builds S2b on top of finding 3 and the evidence stays NOT READY.
**Context:**
- D-6 touches `AV_KINDS` (`lib/verify/stacks.sh:11`), `step_skip_name` (`lib/verify/run.sh:46`), `av_run_plan`, ADAPTER.md and `lib/stacks/js.sh:146`. D-4 touches `av_note_applied` (`stacks.sh:114`). Their plan owners T1, T3, T5 and T7 are done; T8 owns js.sh, and T16 edits run.sh (plan.md, "Files more than one task edits").
- Each is about 10 lines and a test (briefs D-4, D-6). The plan's estimate puts S2b at about 5.5h of the 6h night, and S2a ran at about 0.82 of its estimate (5.5h estimated, 4.5h used).
- campaign.md's S2b Covers names T8 and T12-T19; `moab approve` approves campaign.md as it is now.
**Options:**
  A. A new core-verify T24, "S2a review follow-ups (D-4, D-6)", in S2b before T8 and T16, with its own test file; S2b's Covers gains T24. About 25-30 min. You re-run `moab approve core-workflow`.
  B. Fold both into T8 and widen T8's owns to stacks.sh, run.sh and ADAPTER.md. No re-approval, but T8 becomes L and the ownership table gets an exception.
  C. Defer to S2c: S2b ships with finding 3 open, and its evidence reads NOT READY again.
**Recommendation:** A, because the fix gets its own verify and test and the plan's ownership stays clean. Confidence: high.
  What would change it: not wanting to re-approve this morning (then B).
  If it turns out wrong: S2b runs about 30 min longer; the night cap is 6h.
**Timeline impact:** A: S2b about +0.5h (est. 4.5-6h). B: same. C: S2c +0.5h.

### D-22: S2b left core-verify T24 parked and T8 waiting on it. Fold both into S2c tonight?            [blocks: S2c, prep, campaign, re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by moab-checkin · **Decided:** 2026-11-16
**Answer (user):** A (user). Fold core-verify T24 and T8 into S2c, first in order, and carry S2b's failed exit criteria 2 and 4 into S2c.
**Unblocked:** S2c, prep, campaign, re-approval
**Why it matters now:** S2c can't be prepared until campaign.md says where T24 and T8 go, and S2b's exit criteria 1, 2 and 4 stay failed until they land. Any change to campaign.md needs your `moab approve` again.
**Context:** S2b finished 8 of 10 tasks in 4h 27m of 6h, about 1.8 tasks an hour (report-20261116T045221Z.md). S2c as staged has 7 tasks (core-verify T9 T10 T20-T23, core-hooks T13; campaign.md:89-99). core-verify D-4 blocks T22, so T24 has to come before T22 anyway (core-verify decisions.md). T24's test is already written (97c7a2e on worktree-agent-add6c63aec3aba4a0). Once core-verify D-7 is answered, about 15 minutes of test edits that you approve unblock it. Budget: day 3 of 10, $112 of $360, forecast 2026-11-20.
**Options:**
  A. Add T24 and T8 to S2c (9 tasks), first in order, and carry S2b's failed exit criteria 2 and 4 into S2c. Estimate about 5h of the 6h (a guess, at S2b's rate). Still eight nights.
  B. A short extra stage tonight with only T24 and T8, then S2c tomorrow. Nine nights; the forecast moves to about 2026-11-21.
  C. Finish T24 and T8 interactively today on S2b's branch, then run S2c as staged tonight. Costs about 1-2h of your day.
**Recommendation:** A, because it costs no night and the run has the headroom. Confidence: medium.
  What would change it: tonight's dry run estimating over 6h. Then split T23 out to S3.
  If it turns out wrong: S2c parks or stops on budget, and the leftover moves to S3's night, as T24 did here.
**Timeline impact:** A none; B +1 night; C none, but about 1-2h of your time today.

### D-23: S2c left core-verify T9 parked (D-8) and T10, T22, T23 waiting on it. Add a stage S2d for them before S3?            [blocks: tonight's prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by moab-checkin · **Decided:** 2026-11-17
**Answer (user):** A: add stage S2d (core-verify T9 T10 T22 T23 after D-8, core-verify's review and evidence, a re-review of core-hooks 9ac1151); S3 depends on S2d. Decided by the user at the 2026-11-17 check-in.
**Unblocked:** tonight's, prep, campaign, re-approval
**Why it matters now:** S3 depends on S2c, and S2c's exit criteria 1, 6 and 8 failed. Tonight's prep needs to know which stage runs and what it covers.
**Context:**
- `moab checkin core-workflow`: 5/8 stages done, day 4 of 10, $135.87 of $360 (about $27 a stage). Forecast 2026-11-20 assumes three stages left.
- Left over: core-verify T9 (tests done on worktree-agent-a5c7050ca1419d4f9, 163 checks), T10 (py verbs), T22, T23 (the human read-through), plus core-verify's review and evidence file. S2c fit 5 tasks with wrap-ups in 4h22m.
- S3 is core-pipeline (7 tasks) and capability-slots (8 tasks), both still unplanned. S1's 12 tasks only just fit one night (D-17).
- Core-hooks round-3 fix 9ac1151 has no reviewer re-stamp (`kit-status --check core-hooks`: review verdict fix-needed).
**Options:**
  A. New stage S2d: core-verify T9 T10 T22 T23 (after D-8), core-verify's review and evidence, and a re-review of core-hooks 9ac1151. S3 depends on S2d. One more night: finish about 2026-11-21, still inside 10 days. About $27.
  B. Fold the four tasks into S3. No extra night, but S3 grows to 19 tasks plus two plannings, so it won't fit one night (D-17 precedent).
  C. Defer: S3 runs tonight without them and py waits until after S4b. Risk: core-install ships 0.3.0 with no py module.
**Recommendation:** A, because the leftovers are small and finish one spec's whole review, and S3 is already a full night. Confidence: high. What would change it: if S3 is planned and comes out well under 12 tasks of work. If it turns out wrong: S2d finishes early, and nothing has to be undone.
**Timeline impact:** A: forecast moves one day, to about 2026-11-21. B: no move on paper; S3 likely spills into another night. C: none now; py lands after the release.

### D-24: S2d stopped after 0.8h with T9 parked. Run its scope again tonight as S2e, stacked on S2d, and add core-hooks' follow-up?            [blocks: tonight's prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by moab-checkin · **Decided:** 2026-11-17
**Answer (user):** A: new stage S2e stacked on S2d: core-verify T9 T10 T22 T23 and its wrap-up, plus core-hooks T14 (D-7: A) and its re-review; S3 depends on S2e. The user applies the D-8 patch on the S2d branch first. Decided by the user at the 2026-11-17 check-in.
**Unblocked:** tonight's, prep, campaign, re-approval
**Why it matters now:** S3 depends on S2d, and every S2d exit criterion failed. Tonight's prep needs a stage that can finish them.
**Context:**
- `moab checkin core-workflow`: S2d 0/4 done, $2.25. T9 parked because `hooks/kit-guard-tests.sh` refuses agents an edit to a test that exists on main, even after D-8 (journal quirk 05:46).
- The D-8 patch (`.agent/tmp/d8.patch`), applied by the user on the S2d branch, passes test-verify-js 160/160 and test-verify-py 163/163 with T9's code (7df960e) in a scratch copy.
- S2d's branch holds T9's tests only, so merging it into main breaks main until py.sh lands. Stacking keeps main green.
- core-hooks D-7 (re-review of 9ac1151): A adds a small T14.
**Options:**
  A. New stage S2e, stacked on S2d: core-verify T9 T10 T22 T23 and its wrap-up, plus core-hooks T14 and a re-review if D-7 is A. S3 depends on S2e. Forecast moves to about 2026-11-21.
  B. Fold into S3, which already has 15 unplanned tasks and won't fit.
**Recommendation:** A. The patch removes the only blocker, and S2d's 6h are still unused. Confidence: high. What would change it: if the user wants core-hooks T14 in its own stage. If it turns out wrong: S2e ends early and nothing has to be undone.
**Timeline impact:** A: one more night, to about 2026-11-21, inside the 10 days. B: S3 likely spills into a second night.

### D-25: Add a stage S2f tonight for core-verify T25 and core-hooks T15, before S3?            [blocks: tonight's prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by lead · **Decided:** 2026-11-17
**Answer (user):** A: add S2f tonight (core-verify T25, core-hooks T15), S3 moves to the next night. Chosen by the user at the 2026-11-17 check-in.
**Unblocked:** tonight's, prep, campaign, re-approval
**Why it matters now:** the six decisions made at the 2026-11-17 check-in need code (core-verify D-9 to D-11), a docs edit (D-12), a recorded limit (core-hooks D-9) and two Codex re-reviews. No stage covers them, and S2e's exits 2, 4, 5 and 6 stay failed until they're done.
**Context:** `moab checkin core-workflow` (S2e exits 2, 4-6 fail). core-verify's S2e review fixes 1-8 (e814056) and core-hooks' round-4 fix (08189b7) are not re-reviewed. Codex raised two unconfirmed P2s in lib/stacks/py.sh (31-32, 158-159; .agent/review/ship/core-workflow-s2e-core-hooks/codex-review.out). D-9 A amends the locked tests/test-verify-py.sh:207-208, which the test guard refuses agents (S2d parked on that). S3 is 15 unplanned tasks.
**Options:**
  A. S2f tonight: core-verify T25 (D-9 to D-12, the two Codex P2s, whole-spec re-review) and core-hooks T15 (BASH_ENV limit recorded, T14's risk line reworded, a new test, Codex re-review). About 3h. S3 moves a night; finish about 11-21.
  B. Fold T25 and T15 into S3, which is likely over a night already.
  C. Run S3 tonight; the follow-ups go after S4b, with the findings open on main until then.
**Recommendation:** A, because it's small, closes S2 cleanly, and S3 starts on reviewed code. Confidence: high.
  What would change it: S3 turning out small enough to absorb 3h. If it turns out wrong: a light night, seen in the morning report; the cost is one day of slack.
**Timeline impact:** A: one night; finish about day 8 of 10, about $190 of $360 (estimate from 7 stages averaging $23.56). B: S3 likely spills. C: none now; S2 debt carries to the release.

### D-26: S2f left core-hooks T15 parked (D-10) and both specs' review fixes un-re-reviewed. What runs tonight?   [blocks: tonight's prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by moab-checkin · **Decided:** 2026-11-18
**Answer (user):** A. The user merged both S2f branches. S2g tonight (core-verify T26, core-hooks T15 (d) and (e)) is the last S2 round, with one capped re-review of each: a confirmed finding that tightens only, or a bug with a test, is fixed in the round; anything else is filed as a brief for after the campaign. S3's specs are planned at the 2026-11-19 check-in.
**Unblocked:** tonight's, prep, campaign, re-approval
**Why it matters now:** S3 depends on S2f, and tonight's prep needs a stage. Another uncapped S2 round could spill again; skipping the re-reviews leaves S2f's exit criteria 4 and 6 failing.
**Context:**
- S2f: core-verify T25 done, but the re-review's six fixes (2c252a3) are unreviewed and the verifier says NOT READY; core-hooks T15 parked on D-10, and R5-1 to R5-3's fix (4bafc2d) is unreviewed (moab checkin, S2f exit criteria).
- Journal (S2f lesson): every guard re-review has found new families; a verify-review-fix-verify cycle is about 1h.
- S3 has 15 unplanned tasks (core-pipeline 7, capability-slots 8). A run needs plans at prep (lib/hawthorne/run.sh:188).
- Day 5 of 10, $184.78 of $360 spent.
**Options:**
  A. The user merges both S2f branches; S2g tonight: core-hooks T15 with D-10, core-verify T26 for D-14, and one last re-review of each, capped (tighten-only or bug fixes in the round, the rest filed for after the campaign). Finish about day 10.
  B. Merge S2f; S3a tonight with the S2 leftovers folded in. Saves a night, but a crowded night and a three-spec review.
  C. Merge S2f; drop the re-reviews to follow-ups after the campaign and start S3a. Fastest; S2f's criteria 4 and 6 never pass.
**Recommendation:** A, because it matches D-25 (close review findings before S3) and the cap stops S2 from spilling again. Confidence: medium.
  What would change it: a hard day-10 limit with the leftovers able to ride along (then B). If it turns out wrong: S3 slips a night, visible at the next check-in.
**Timeline impact:** A: S3 starts 2026-11-19, finish about day 10. B: about day 8 to 9. C: about day 8 to 9.

### D-27: S3 holds 15 unplanned tasks across two specs. Split it into S3a and S3b before planning?   [blocks: S3 plans, tonight's prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by moab-checkin · **Decided:** 2026-11-18
**Answer (user):** A. The user merged both S2g branches. S3 splits at the order the specs fix: S3a = capability-slots T1 T2 T3 and core-pipeline T1-T7 (the template-render and D-18 exit criteria); S3b = capability-slots T4-T8 (the e2e Needs-attention criterion), depends on S3a. Both specs are planned at this check-in.
**Unblocked:** S3, plans, tonight's, prep, campaign, re-approval
**Why it matters now:** the planner runs this morning, and tonight's overlay is built from the stage's task list. A stage that doesn't fit one night spills, unplanned, as S2 did (S2a grew to S2g).
**Context:**
- S3 = core-pipeline (7 tasks) + capability-slots (8), campaign.md "S3".
- The order is fixed (core-pipeline tasks.md:3-5): capability-slots T1-T3, then core-pipeline T1-T7, then capability-slots T4-T8.
- Past nights: S1 12 tasks stopped on budget; S2b 10 tasks, 8 done; S2a 8 tasks, all done. 6 h a night (campaign.md Budget).
- Day 5 of 10, $201 of $360, about $22 a stage (moab checkin).
**Options:**
  A. Split at the fixed order: S3a = capability-slots T1-T3 + core-pipeline (10 tasks, the template exit criteria); S3b = capability-slots T4-T8 (5 tasks, the e2e Needs-attention criterion). Adds a stage, about $22.
  B. Keep S3 as one stage of 15 tasks; any spill becomes a follow-up stage.
  C. Defer: B by default.
**Recommendation:** A, because 15 tasks is beyond any night so far, and the split follows the order the specs already fix. Confidence: medium.
  What would change it: a hard stop before day 9. If it turns out wrong: S3b finishes early, and S4a can join it.
**Timeline impact:** A: finish about 2026-11-22, day 9 of 10, one night spare. B: 2026-11-21 if it fits, about day 9 or later if it spills.

### D-28: Both S3 planners put S3a at about 8 h against a 6 h night. Rebalance the split, or give S3a and S3b longer nights?   [blocks: tonight's prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by moab-checkin · **Decided:** 2026-11-18
**Answer (user):** A. Hours a night 6 to 8 in campaign.md's Budget, keeping D-27's split (S3a: capability-slots T1-T3 and core-pipeline T1-T7; S3b: capability-slots T4-T8). Chosen by the user at the 2026-11-18 check-in.
**Unblocked:** tonight's, prep, campaign, re-approval
**Why it matters now:** tonight's overlay is built from S3a's task list and the night's hours. A night that runs out of time checkpoints, and the remainder rolls into S3b, which is already about 5 h.
**Context:**
- Estimates (guesses, from about a week of task times): capability-slots T1-T3 about 2.3 h; core-pipeline T1-T7 about 4.7 h; S3a with both wrap-ups near 8 h; S3b (capability-slots T4-T8 and its wrap-up) about 5.2 h (planner reports for docs/specs/*/plan.md).
- Each task's verify ends in `agent-verify fast`, about 19 min (journal, S2g).
- Budget: 6 h a night, $60 a night, $360 in all; $201 spent; S2g cost $16.65 for 3.6 h (campaign.md Budget; moab checkin).
- D-27: A split at the order the specs fix.
**Options:**
  A. Hours a night 6 to 8 (campaign.md Budget), keeping D-27's split. About $35-40 a night, under the $60 cap; total near $320 of $360 (guess).
  B. Keep 6 h and move core-pipeline T6 T7 to S3b (S3a about 6.7 h, S3b about 6.5 h; the D-18 and template criteria move to S3b).
  C. Defer: keep D-27 as is; S3a checkpoints and S3b grows.
**Recommendation:** A, because the split is fine and only the night is short, and the money fits. Confidence: medium.
  What would change it: preflight saying the Claude login can't last 8 h; then B. If it turns out wrong: the run stops on budget, and the spend shows in the morning report.
**Timeline impact:** A: none, finish about day 9. B: none if both fit. C: likely an S3c, finish day 10 of 10.

### D-29: S3a's run cuts core-pipeline's ship branch from main, but its tasks need capability-slots T1-T3. How does it get stacked tonight?   [blocks: tonight's approval of run 20261118T175848Z]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by moab-checkin · **Decided:** 2026-11-18
**Answer (user):** A. Keep run 20261118T175848Z. The journal tells S3a's lead to cut ship/core-workflow-s3a-core-pipeline from ship/core-workflow-s3a-capability-slots once capability-slots T3 is done, and to park core-pipeline T1, T2, T4, T6 and T7 if capability-slots T1-T3 park. A core brief for after the campaign: moab prep should pass --from within a stage. Chosen by the user at the 2026-11-18 check-in.
**Unblocked:** tonight's, approval, of, run, 20261118T175848Z
**Why it matters now:** core-pipeline T1 adds rows beside capability-slots' in `lib/adapter.sh` and the D-5 fixtures, and T4, T6 and T7 render `{{E2E_FRAMEWORK}}`. Cut from main, those tasks fail or the two branches conflict when merged.
**Context:**
- The run file gives both specs `from: null` (run-20261118T175848Z.json). `moab prep` passes `--from` only when a whole stage stacks (lib/moab/stage.sh:128-142); `hawthorne init` takes `--from <slug>=<branch>` (bin/hawthorne header).
- Both plans say to cut core-pipeline's S3a branch from capability-slots' S3a branch after its T3 (the plan.md files' cross-spec order).
- The same gap hit S1 and S2e; both leads stacked by hand (journal 2026-11-15T00:39, 2026-11-17T09:56). The overlay allows `git switch *`.
**Options:**
  A. Keep this run. Add a journal entry the lead reads first: cut `ship/core-workflow-s3a-core-pipeline` from `ship/core-workflow-s3a-capability-slots` once its T3 is done, and park core-pipeline T1, T2, T4, T6 and T7 if T1-T3 park. File a core brief for after the campaign: `moab prep` should pass `--from` within a stage.
  B. Re-run `hawthorne init` by hand with `--from`. Moab's stage record still names the old run; untested.
  C. Defer: the run goes as is, and core-pipeline's tasks likely park.
**Recommendation:** A, because it worked twice before and the plans already say it. Confidence: medium.
  What would change it: wanting the script, not the lead, to own the stacking tonight. If it turns out wrong: core-pipeline's tasks park and the morning report shows it; nothing to undo.
**Timeline impact:** A: none. B: about 20 minutes now, unknown risk at start. C: core-pipeline likely moves to S3b, and S3b spills.

### D-30: S3b's review is NOT READY (F1/F2 wait on D-5; F3-F5 fixed once, not re-reviewed). Add a stage S3c tonight for those fixes and one capped re-review, before S4a?   [blocks: tonight's, prep, campaign, re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-19 by moab-checkin · **Decided:** 2026-11-19
**Answer (user):** A (the user's, at the S3b check-in 2026-11-19): add stage S3c, stacked on S3b, for the capability-slots D-5 fixes (F1, F2) and one capped re-review of F1-F5. The user merges S3b and S3c together; S4a then depends on S3c, and S4b follows.
**Unblocked:** tonight's, prep, campaign, re-approval
**Why it matters now:** S4a depends on S3b, and S3b's own evidence says NOT READY. Whatever runs tonight has to be chosen and, if campaign.md changes, re-approved before prep.
**Context:**
- Evidence `.agent/evidence/ship/core-workflow-s3b-capability-slots.md`: exit criteria 1-3 pass; F1 medium and F2 low open behind capability-slots D-5; F3, F4, F5 fixed once (ee4617b, 5aead0d), not re-reviewed. None loosens a guard; all are wrong reports or a silent e2e skip.
- Precedent: S1b and S2b-S2g were review-fix and capped re-review stages (campaign.md Stages).
- S4a is 12 tasks; S1's lesson is about 12 tasks a night with no room for review (campaign.md Risks), so the fixes can't ride along with S4a.
- core-install's plan names no S3b file, so stacking is mechanically safe.
- Course: 11/13 stages, day 6 of 10, $264.96 of $360, about $24 a stage (moab checkin).
**Options:**
  A. Add S3c (capability-slots D-5 fixes if D-5 is A, plus one capped re-review of F1-F5), stacked on S3b tonight; the user merges S3b+S3c together; S4a and S4b follow. About 1 day and $24 more.
  B. Merge S3b now as it is and run S4a tonight; fold the fixes into S4b. S4b already ends in the 0.3.0 release, so it would be overloaded and could ship the defects.
  C. Fix during this check-in in a worktree (about 1.5-2 h with fast, full and a re-review), merge, then S4a tonight.
**Recommendation:** A because it follows the campaign's review-stage pattern, keeps defects out of 0.3.0, and still fits the budget. Confidence: medium.
  What would change it: the user wanting S4a tonight and having the morning for C. If it turns out wrong: S3c parks; we notice at the next check-in, cost one night.
**Timeline impact:** A: finish about 22 Nov (from 21 Nov), day 9 of 10, about $337 of $360. B: none on paper, risk to S4b. C: none, but costs the user's morning.

### D-31: S4a's twelve tasks are about 9.2 h against an 8 h night. Re-cut S4 into three stages now?   [blocks: S4a exit criteria, S4b prep, campaign re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-20 by planner · **Decided:** 2026-11-20
**Answer (user):** A (the user's, at the 2026-11-20 check-in): S4 becomes three stages. S4a: core-install T1-T10 (exit: kit-info tools reports every tool's status). S4b: T11-T16 and a review of the installer. S4c: T17-T19 and the spec's wrap-up. campaign.md edited at this check-in; the user re-approves.
**Unblocked:** S4a, exit, criteria
**Why it matters now:** S4a runs T1-T12 tonight. The tasks alone overrun the cap, so it will checkpoint near T10 and fail its installer exit criterion, and S4b as approved has no room to absorb T11-T12.
**Context:**
- Pace: 30-50 min a task with fast at about 22 min (journal, 2026-11-19 10:44); about 12 tasks a night, with no room for review (campaign Risks).
- core-install plan.md "Estimate per stage" (an estimate): S4a 8.8 h of tasks plus 20 min startup, and 11-11.8 h with a wrap-up. S4b 7.7-8.5 h with its wrap-up; T19 alone about 70 min.
- D-17 and D-27 re-cut S2 and S3 the same way.
**Options:**
  A. Cut now: S4a T1-T10 (about 7.5 h; exit: `kit-info tools` reports every tool's status), S4b T11-T16 and a review of the installer (5.9-6.4 h), S4c T17-T19 and the spec's wrap-up (4.8-5.6 h).
  B. Keep two stages. Tonight checkpoints, and the morning check-in re-plans S4b.
  (C. defer: B, which leaves the same tasks done tonight.)
**Recommendation:** A, because it plans the third night calmly and gives the installer, the riskiest code, its own review. Confidence: medium (the estimates).
  What would change it: tonight finishing T12 with time left. If it turns out wrong: S4b has slack and pulls T17 forward.
**Timeline impact:** A and B both add one night (about $60); A decides it now.

### D-32: The money left covers only tonight. Raise the campaign's USD total so S4's remaining nights can pass preflight?   [blocks: S4b prep, S4c prep, campaign, re-approval]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-20 by moab-checkin · **Decided:** 2026-11-20
**Answer (user):** A (the user's, at the 2026-11-20 check-in): USD total $420 (from $360), $60 a night unchanged, so S4b's and S4c's preflight clear the one-night floor (about $404 before S4c, an estimate). Expected real spend about $372; each check-in may lower it again.
**Unblocked:** S4b, prep, S4c, prep, campaign, re-approval
**Why it matters now:** preflight starts a night only if spend plus the night's cap fits the total (lib/moab/stage.sh:223-227). After tonight, the next night fails on money either way S4 is cut (D-31).
**Context:**
- campaign.md Budget: $60 a night, $360 total; spent $274.97 (moab checkin, day 7 of 10).
- Pace (estimate): S3b $23.41 in 5.0 h, S3c $10.01 in 1.7 h, so about $5 an hour. core-install plan.md's estimates (D-31: A): S4a 7.5 h, S4b 6.4 h, S4c 5.6 h, about $37, $32 and $28.
- Expected finish spend about $372. Before S4c's preflight: about $344, which needs a total of at least $404 at a $60 cap.
**Options:**
  A. Total $420, $60 a night. About $15 of margin over the preflight floor. Expected real spend stays about $372.
  B. Total $400, and $45 a night. It fits on paper, but a night that hits $45 checkpoints early.
  C. Keep $360. S4a runs tonight; S4b and S4c can't start, and the rest of core-install runs outside the campaign.
**Recommendation:** A, because the floor is what binds, not the expected spend. Confidence: medium (estimates from two nights).
  What would change it: tonight costing much less than $37. If it turns out wrong: the check-in sees the spend each morning and can lower the total again.
**Timeline impact:** A, B: none (S4c on 22 Nov, day 9-10 of 10). C: core-install T11-T19 move outside the campaign.
