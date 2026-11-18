# Decisions — core-verify

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-verify`.

### D-1: Does agent-verify parse a repo's verify config as KEY=value lines, as the hooks do, or source it as shell, as the web kit does?   [blocks: S2 T3-T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: parse. KEY=value lines with quotes and trailing comments, an optional `export `, the environment winning, and reserved names (PATH, LD_* and the rest of R7) refused; a line it can't parse is a warning naming it.
**Unblocked:** S2, T3-T4
**Why it matters now:** sourcing runs whatever a repo commits in its config, with the agent's rights, and can set `PATH`. Parsing breaks a config that uses shell (`$VAR`, commands).
**Context:**
- The web kit sources each config file (`lib/verify:56`). The hooks read them with a sed parse where the environment wins (`cfg_get`, `lib/common.sh:55-64`), so today the gate and verify can disagree on `BASE_BRANCH`.
- Both configs on this box are plain `KEY=value` lines (the web kit's and this repo's `.kit/verify.env`). Work repos' configs can't be seen from here.
**Options:**
  A. Parse: `KEY=value` with quotes and ` # comments`, an optional `export `, the environment winning, and reserved names (`PATH`, `LD_*` …) refused (R7). A line it can't parse is a warning naming it.
  B. Source, as today: no behaviour change. A repo can still run code, and a file still beats the environment.
**Recommendation:** A, because the gate and verify then read the same values, and config stays data. Confidence: medium.
  What would change it: a work repo whose config relies on shell expansion.
  If it turns out wrong: verify warns about that line on its first run, and MIGRATION.md says how to rewrite it.
**Timeline impact:** none either way.

### D-2: tasks.md's ten test-only tasks can't pass Hawthorne's per-task check. Make each id tests-then-code, keeping the 23 ids?   [blocks: S2a prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-15 by web-planner · **Decided:** 2026-11-15
**Answer (user):** A: keep the 23 ids, stages and order; each id is its own tests, then its code, with each former pair's work split by scope as plan.md lists. tasks.md's lines are updated to match. Chosen by the user at the 2026-11-15 afternoon check-in.
**Unblocked:** nothing else
**Why it matters now:** Hawthorne merges each task, then its verify and `agent-verify fast` must pass on the stage branch (skills/hawthorne/SKILL.md:109-113; `hawthorne task done` refuses a non-passing line, lib/hawthorne/run.sh:408). T1, T3, T5 … T20 leave a red test there by design ("red until T2"), and fast runs every `tests/test-*.sh`. T1 would fail three times and park, blocking the rest.
**Context:**
- tasks.md:22-113: ten pairs, tests in one id and code in the next. No other spec does this.
- Each Hawthorne task already runs the test-writer, then the implementer (SKILL.md:106), as core-hooks' plan does.
- campaign.md's stages name ids, not their contents.
**Options:**
  A. Keep the 23 ids. Split each pair's work by scope, so each id is its own tests and then its code. plan.md lists the split.
  B. Renumber into 13 test-and-code tasks: about 3h less over S2 (ten fewer verify cycles), but five tasks of 400-700 lines, bigger than any in S1, and campaign.md needs re-approval.
  C. Defer: S2a runs plan.md as written (A), while tasks.md still describes the old split.
**Recommendation:** A: ids, stages and status records stay, and tasks stay S1-sized, cheaper to retry and review. Confidence: medium.
  What would change it: S1-sized tasks proving slow tonight.
  If it turns out wrong: tonight's task times show it, and the check-in re-cuts S2b and S2c.
**Timeline impact:** A none (D-3 covers the fit); B about 3h less over S2; C none.

### D-3: S2a as staged (core-verify T1-T11) needs about 7 hours with its wrap-up. Move T8-T10 out, so S2a is T1-T7 and T11?   [blocks: S2a prep, campaign re-approval]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-15 by web-planner · **Decided:** 2026-11-15
**Answer (user):** A: S2a covers core-verify T1-T7 and T11; S2b covers T8 and T12-T19; S2c covers T9, T10 and T20-T23. "Python opt-in" and py's formatter move to S2c's exit criteria. campaign.md is edited to match and the user re-approves it (moab approve core-workflow). Chosen by the user at the 2026-11-15 afternoon check-in.
**Unblocked:** S2a, prep, campaign, re-approval
**Why it matters now:** campaign.md gives S2a T1-T11 in a 6-hour night. A run that goes over stops before its wrap-up (full verify, review, verifier), as S1 did, and S1b had to follow.
**Context:**
- S1 (`.agent/hawthorne/run-20261114T234958Z.json`): M tasks took 18-24 min, L 32-46, with fast at 3-9 min. Fast is ~10 min now and runs twice a task (journal, 08:37). S1b: 23 min startup, 32 min wrap-up.
- Estimate (a guess fitted to those): 18 min + 0.07 min a changed line per task, 20 min startup, 45 min wrap-up. T1-T11 under D-2 A: ~6.8h.
- T8 (js's other verbs), T9 and T10 (py) aren't needed for S2a's stamp-and-gate criterion.
**Options:**
  A. S2a T1-T7, T11 (~5.5h); S2b T8, T12-T19 (~5.5h); S2c T9, T10, T20-T23 (~3.6h). "Python opt-in" and py's formatter move to S2c's criteria.
  B. S2a T1-T6, T11 (~4.9h), and a fourth night for the rest.
  C. Keep T1-T11: the night checkpoints without its review; the check-in splits what's left.
**Recommendation:** A: each night fits with its wrap-up, and S2 stays three nights. Confidence: medium.
  What would change it: tonight's tasks averaging under 25 min.
  If it turns out wrong: S2a ends early or late, and the check-in moves T8 or T9 back.
**Timeline impact:** A none; B +1 night; C likely +1 night (S1b's pattern).

### D-4: Does a module that applies but answers `plan <mode>` with exit 3 (or plans no step) still "cover" its targets?            [blocks: T6 follow-up, T22]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by reviewer · **Decided:** 2026-11-16
**Answer (user):** A. Cover only after a plan exits 0 and runs at least one step: exit 3, or a plan with no step, leaves the files untested. Small change in stacks.sh, plus a graph test.
**Unblocked:** T6, T22
**Why it matters now:** today such a module makes changed files under its targets count as checked. The run prints
`PASS (nothing to check)` and writes the stamp, though nothing ran (repro `r3-plan-exit3-covers.sh`: `pkg/b.txt` changed,
no `untested:`). That is the "untested passing quietly" that R15 exists to stop.
**Context:** R13 says files outside every target "that an enabled stack module **checked**" (requirements.md). design.md's
coverage says "under a target directory of a module that **applied**", and its verb table allows `plan` to exit 3. In the
code, `av_note_applied` runs before the plan (stacks.sh). js never exits 3 for `plan fast|full`, so only kit modules hit
this.
**Options:**
  A. Cover only after a plan exits 0 and runs at least one step: exit 3, or a plan with no step, leaves the files untested. Small change in stacks.sh, plus a graph test.
  B. Keep the design's "applied": no change, and kit modules must emit `untested` themselves.
  C. Defer: B stays.
**Recommendation:** A, because R13's wording and R15's intent both point there. Confidence: medium.
  What would change it: a kit module that legitimately applies with nothing to run on every change.
  If it turns out wrong: noisy `untested:` counts on such a module, undone by reverting one condition.
**Timeline impact:** none (about 10 lines and a test, in S2b).


### D-5: `export KEY=value` lines: the driver reads them (D-1), but the hooks' `cfg_get` ignores them. Which side changes?            [blocks: none in S2a; core-hooks follow-up]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by reviewer · **Decided:** 2026-11-16
**Answer (user):** A. Teach `cfg_get` the same parse (`export`, trailing-space trim), in a core-hooks follow-up task. The hooks then match D-1.
**Unblocked:** in, S2a;, core-hooks, follow-up
**Why it matters now:** with `export PROTECTED_TESTS=…` or `export BASE_BRANCH=…`, the driver uses the value, while the
guards and the Stop gate (`cfg_get`, `lib/common.sh:55-64`) see nothing. Test protection is then silently off, and the
gate's "nothing changed" base differs. Repro: `r5-export-line-disagrees.sh` prints `develop|checks/*.t` for the driver
and `|` for cfg_get.
**Context:** D-1 (A) chose "an optional `export `". design.md promises that the gate and the driver agree on
`BASE_BRANCH`, `PROTECTED_TESTS` and `VENDORED_PATHS`. `lib/common.sh` belongs to core-hooks and is frozen in S2
(plan.md). The stamp is unaffected: the fingerprint doesn't depend on the base.
**Options:**
  A. Teach `cfg_get` the same parse (`export`, trailing-space trim), in a core-hooks follow-up task. The hooks then match D-1.
  B. The driver warns on `export ` lines and ignores them. This reverses part of D-1, and the user decided D-1.
  C. Defer: the mismatch stays, and nobody is told.
**Recommendation:** A, because D-1 is decided and the fix is one sed in `cfg_get`. Confidence: medium.
  What would change it: the user preferring a single parser that the hooks also call (a bigger refactor).
  If it turns out wrong: little lost, since both parsers are small.
**Timeline impact:** A: one small task outside S2 (core-hooks). B: none. C: none.


### D-6: Which plan-line kind should js use for `JS_FAST_CMD`, which must run whatever SKIP says and still count as test evidence?            [blocks: fix for js.sh:146]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by reviewer · **Decided:** 2026-11-16
**Answer (user):** A. Add a kind, such as `suite` (no SKIP name, its log required evidence), to `AV_KINDS`, `step_skip_name`, `av_run_plan` and ADAPTER.md.
**Unblocked:** fix, for, js.sh:146
**Why it matters now:** as `test`, it is skipped by `SKIP=test` (review finding 3). As `typecheck` or `extra`, it would
run, but its log would no longer be required test evidence. The web kit runs it and adds its log to TEST_LOGS.
**Context:** design.md's plan lines: SKIP applies by kind, and only `test`, `property` and `e2e` logs count as evidence.
`step_skip_name` is in run.sh. The web kit's behaviour is in its `lib/vlib/js.sh:133-136`.
**Options:**
  A. Add a kind, such as `suite` (no SKIP name, its log required evidence), to `AV_KINDS`, `step_skip_name`, `av_run_plan` and ADAPTER.md.
  B. Plan it as `typecheck` and accept optional evidence. Smaller, but a silent `JS_FAST_CMD` then passes.
  C. Defer: SKIP=test keeps skipping the repo's whole check.
**Recommendation:** A: it keeps R21's parity exactly. Confidence: medium.
  What would change it: the user deciding that SKIP=test should skip a combined command.
  If it turns out wrong: one kind to remove, with no data involved.
**Timeline impact:** none (about 10 lines; fits S2b's T8, js's other verbs).

### D-7: T24 can't meet "every existing test passes unchanged". May the six locked assertions that pin the old behaviour be amended?            [blocks: T24, T8]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by hawthorne · **Decided:** 2026-11-16
**Answer (user):** A (user). Amend the 6 locked assertions (test-verify-js.sh:369,376: test becomes suite; test-verify-diff.sh prime: the demo gets a one-step plan-fast), and implement D-4 as (a)+(b) so test-verify-graph.sh stays untouched.
**Unblocked:** T24, T8
**Why it matters now:** D-4 and D-6 (both decided A) change behaviour that three existing, locked test files assert. An implementation that follows the spec breaks them, but T24's plan (plan.md "T24", owns) says every existing test must pass unchanged. Locked files can't be edited without the user (D-1), so T24 parks. T8 waits on T24 because both edit `lib/stacks/js.sh`.
**Context:** The T24 test-writer checked this against a scratch copy with a minimal fix (stacks.sh plus js.sh:146). Its new test, `tests/test-verify-followups.sh` (44 cases), is committed on branch `worktree-agent-add6c63aec3aba4a0` (97c7a2e) and isn't merged into the ship branch.
- `tests/test-verify-js.sh:369` and `:376` assert the plan line `step\ttest\tJS fast: …`, but D-6 makes it `step\tsuite\t…`. That's 2 failures, and no implementation avoids them.
- `tests/test-verify-diff.sh` `prime` (line 150) runs fast with the demo module and no plan-fast (exit 3), which is exactly the review's r3 shape. D-4 makes those files untested, so LOW becomes RISK. That's 4 failures, and none are avoidable.
- `tests/test-verify-graph.sh` R15 property: gp's plans can have only `untested` lines. A literal "no step line" fix fails 33 cases. All 358 pass if (a) `AV_APPLIED` still counts a module that applies (so the R13 warning, not R14), and (b) an `untested` line also counts as accounting for the module's targets.
**Options:**
  A. Amend the 6 js and diff assertions (js: `test` becomes `suite`; diff: give `prime`'s demo a one-step plan-fast), and implement D-4 as (a)+(b), so graph stays untouched.
  B. Implement D-4 literally (no step line means uncovered; R14 when nothing ran a step), and also amend graph's R15 expectations (33 cases).
  C. Defer: T24 stays unmerged, and review findings r3 and r6 stay open.
**Recommendation:** A, because it touches the fewest locked lines, and (b) avoids counting the same change twice (as a package and as files). Confidence: medium. What would change it: reading D-4 as "uncovered" even for plans that have only `untested` lines. If it turns out wrong: a graph-test amendment later, about an hour.
**Timeline impact:** A: about 15 minutes of user-approved test edits, then T24 and T8 in the next stage. B: about an hour. C: T24 and T8 slip to the next stage.

### D-8: May the locked assertion `tests/test-verify-js.sh:178` ("one VERIFY_STACKS line") be amended so T9 can append `VERIFY_STACKS=py` to the web mock?            [blocks: T9 (implementer), T10, T22]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-16 by hawthorne · **Decided:** 2026-11-17
**Answer (user):** A: amend tests/test-verify-js.sh:178-179 to check that the first VERIFY_STACKS line is VERIFY_STACKS=js (head -n1), as test-verify-js-verbs.sh:201 does; T9 appends VERIFY_STACKS=py to the web mock. Decided by the user at the 2026-11-17 check-in.
**Unblocked:** T9, (implementer), T10, T22
**Why it matters now:** T9's implementer must append `VERIFY_STACKS=py` to `tests/mocks/web/kit/adapter.conf`. A locked T7 assertion requires exactly one `VERIFY_STACKS` line there, so any correct T9 merge fails `test-verify-js.sh` and `agent-verify fast`, and the task parks.
**Context:**
- `tests/test-verify-js.sh:178-179` compares every `^VERIFY_STACKS=` line of the mock, joined, against `VERIFY_STACKS=js`.
- plan.md T9 owns: the mock "appended: `VERIFY_STACKS=py`"; design.md:327 lists both lines for the web kit. A list key accumulates (ADAPTER.md "adapter.conf"; checked: with the line appended, `kit-info get VERIFY_STACKS` prints `js` then `py`, so js stays on).
- `tests/test-verify-js-verbs.sh:201` already pins the FORMATTERS line with `head -n1`, so T10's append doesn't hit the same problem.
- D-1 locks existing test files. D-7 (A) is the precedent for amendments the user approves.
**Options:**
  A. Amend lines 178-179 to "the first VERIFY_STACKS line is VERIFY_STACKS=js" (`head -n1`), as js-verbs:201 does. One line. `tests/test-verify-py.sh` pins both lines.
  B. Don't append to the mock: T22 builds its own kit. This contradicts plan T9 and design.md:327, and health on the mock never covers py.
  C. Defer: T9 parks after its test commit, and T10 and T22 wait.
**Recommendation:** A, because it's one assertion, it follows the existing FORMATTERS pattern, and it keeps the intent (js stays on). Confidence: high. What would change it: a reason the mock must keep js as its only stack. If it turns out wrong: revert one line.
**Timeline impact:** A: about 5 minutes. B: none now, and T22 grows a little. C: T9, T10 and T22 slip a stage.

### D-9: Should the py module apply to Python code that has no pyproject.toml anywhere?            [blocks: fix for py.sh detect]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by web-reviewer · **Decided:** 2026-11-17
**Answer (user):** A: detect also exits 0 when py_unmanaged is non-empty; plan emits only the untested lines (no need uv), and rules and scan apply. The user approves amending the locked assertion in tests/test-verify-py.sh ("detect: exit 1 with no project"). Chosen by the user at the 2026-11-17 check-in.
**Unblocked:** py.sh, detect
**Why it matters now:** a Python-only change can pass silently when another module covers `.` (f6), and py's semgrep
pack never runs for such repos (f6b). R22 and R26 say it must.
**Context:** design.md's py `detect` is "any pyproject.toml to depth 4". tests/test-verify-py.sh (locked, D-1) pins
"detect: exit 1 with no project". The web kit ran `py_unmanaged_warn` and its Python pack always
(web-agent-kit/lib/vlib/py.sh:42-44, common.sh:119-122).
**Options:**
  A. `detect` also exits 0 when `py_unmanaged` is non-empty. `plan` then emits only the `untested` lines, with no `need
     uv`, and `rules` and `scan` apply. This amends one locked assertion (as D-7 and D-8 did). Small.
  B. Keep `detect`, and have the driver collect `rules` from every enabled module. That fixes R26 only, and f6 stays.
  C. Defer: unmanaged Python stays silent under a covering module.
**Recommendation:** A, because it restores R22 and R26 together. Confidence: medium.
  What would change it: wanting `detect` to mean "a project exists" for other kits' modules. If it turns out wrong: a repo with stray Python files gets untested warnings it doesn't want; the cost to undo is one detect line and the amended assertion.
**Timeline impact:** none (one task, about 40 lines).

### D-10: In a workspace, what base are VENDORED_PATHS relative to?            [blocks: fix for format hook, scan.sh, guard-tests]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by web-reviewer · **Decided:** 2026-11-17
**Answer (user):** C: accept both forms; a VENDORED_PATHS entry matches either the raw path or the repo-relative path, in the format hook, scan.sh, paths.sh, py.sh and kit-guard-tests.sh. Chosen by the user at the 2026-11-17 check-in.
**Unblocked:** fix, for, format, hook, scan.sh, guard-tests
**Why it matters now:** no value works everywhere (f2). Vendored code is reformatted in one place and flagged in another.
**Context:** the config lives at the workspace root. The hook at the root uses workspace-relative paths. The hook in a
worktree and the driver per repo use repo-relative paths. kit-guard-tests.sh (core-hooks) has the same split.
**Options:**
  A. Repo-relative everywhere: at the workspace root, the hooks strip the repo prefix before matching. One helper in
     kit-common.sh, used by three call sites.
  B. Workspace-relative everywhere: the worktree and per-repo callers add the repo's path. They need the repo's path
     inside the workspace, which a worktree outside it lacks.
  C. Accept both forms: match either the raw or the repo-relative path.
**Recommendation:** C, because existing configs keep working whichever form they use. Confidence: medium.
  What would change it: wanting a vendored path in one repo not to hide the same path in another (then A). If it turns out wrong: a vendored path in one repo also hides the same path in another, seen in the format hook or a scan; switching to A is one helper.
**Timeline impact:** none.

### D-11: When a path matches both a default risk rule and a labelled RISK_PATHS entry, which label wins?            [blocks: nothing]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by web-reviewer · **Decided:** 2026-11-17
**Answer (user):** A: RISK_PATHS first, as the web kit does; reorder risk_label and add a test in a new file. Chosen by the user at the 2026-11-17 check-in.
**Unblocked:** nothing else
**Why it matters now:** the report shows "API surface" where the repo asked for "billing" (f7). The level and count don't change.
**Context:** R32 and plan T16: "the web kit's defaults, then RISK_PATHS". The web kit (modes.sh:107-122) tries
RISK_PATHS first. R8: the keys keep their meaning.
**Options:**
  A. RISK_PATHS first, as the web kit does. Reorder risk_label, and add a test in a new file.
  B. Keep the defaults first, and read R32 as written.
**Recommendation:** A, because a repo's own label is the more specific one. Confidence: high.
  What would change it: R32's order was meant as precedence on purpose. If it turns out wrong: a default label like "auth" is hidden behind a repo's own label in the report; the level is unchanged, and undoing it is reordering two loops.
**Timeline impact:** none.

### D-12: May R2's sentence on the default regexes be scoped to the fast/full/e2e/formal lines?            [blocks: nothing]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by web-reviewer · **Decided:** 2026-11-17
**Answer (user):** A: amend R2 so the default regexes match the PASS and FAIL lines; docs only. Chosen by the user at the 2026-11-17 check-in.
**Unblocked:** nothing
**Why it matters now:** R2 claims the default `VERIFY_LINE_REGEX` matches `VERIFY diff: report written` and `AUDIT:`.
It can't (f10), and R39 forbids changing the default.
**Context:** lib/adapter.sh:44. Hawthorne uses the regex only for fast and full lines (lib/hawthorne/run.sh:194,560).
**Options:**
  A. Amend R2: "match the PASS and FAIL lines". A docs-only change.
  B. Leave it as is: a stated requirement stays unmet.
**Recommendation:** A. Confidence: high.
  What would change it: a consumer that greps the diff or audit line with this regex (none found). If it turns out wrong: a consumer that greps diff or audit lines with the default regex misses them, seen in that consumer's tests; undoing it is a docs edit.
**Timeline impact:** none.

### D-13: Under D-10 C, how does a workspace-relative VENDORED_PATHS value match in a worktree and per repo?            [blocks: T25]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-17 by hawthorne · **Decided:** 2026-11-17 · **Decided:** 2026-11-18
**Answer (user):** A, confirmed by the user at the 2026-11-18 check-in: keep the workspace-relative VENDORED_PATHS form in worktrees and per repo.
**Unblocked:** T25
**Answer (Hawthorne, review in the morning):** Option A. D-10 C says either form keeps working everywhere, and plan.md T25 (b) and its test require it in worktrees and per repo.
  To reverse: drop the workspace-relative form from the kit-common.sh helper and from av_vendored_list in lib/verify/scan.sh, and its assertions in tests/test-verify-review-s2f.sh case 3. (cost: a few lines and one test case; no other caller depends on it.)
**Unblocked:** T25
**Why it matters now:** in a worktree and per repo the raw and repo-relative paths are the same (`vendor/x.js`), so a workspace-relative value (`src/pkga/vendor`) matches nothing unless the helper also builds the workspace-relative path. T25's test (tests/test-verify-review-s2f.sh, case 3, 10 assertions) expects both forms to hide the path everywhere, as plan.md T25 (b) says.
**Context:** D-10 answer C, "existing configs keep working whichever form they use" (decisions.md D-10). plan.md T25 (b): one helper in lib/kit-common.sh used by kit_vendored, av_vendored/AV_VENDORED (scan.sh) and py_vendored (py.sh). The repo's path inside the workspace can be derived from the main checkout's location under the workspace config root (KS_CFG), per the test-writer. semgrep's --exclude and the gitleaks allowlist come from av_vendored_list in scan.sh, so that list must carry both forms too: slightly wider than "the vendored match only" in plan.md T25's owns line.
**Options:**
  A. The helper matches the value against the raw path, the repo-relative path and the workspace-relative path (repo prefix derived from the main checkout under the workspace root); av_vendored_list emits both forms. Meets the plan and the test.
  B. Match only raw and repo-relative, literally; the workspace-relative form stops working in worktrees and per repo, and case 3's 10 assertions are dropped.
**Recommendation:** A, because it is what D-10 C intends and what the plan's test line says; it only adds matches. Confidence: medium.
  What would change it: the user reading D-10 C literally. If it turns out wrong: remove the third form from the helper and av_vendored_list (a few lines).
**Timeline impact:** none.

### D-14: When VENDORED_PATHS covers a whole workspace repo, should full say that semgrep and gitleaks skipped it?   [blocks: nothing]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by web-verifier · **Decided:** 2026-11-18
**Answer (user):** A. When VENDORED_PATHS covers a whole workspace repo, full and audit add a summary warning naming the repo and the scanners it skips; the step's result doesn't change. With a new test. Runs in S2g as core-verify T26 (core-workflow D-26: A).
**Unblocked:** nothing
**Why it matters now:** Today the step prints `ok` and the summary says nothing, so a broad value can turn off scanning
for every repo without anyone noticing.
**Context:** lib/verify/scan.sh:243 and audit.sh:174 return 0 with only a log line, and scan.sh:251 adds a `.*` gitleaks allowlist.
D-10 C lets `src` match both forms. I probed it: `VENDORED_PATHS=src` gives `PASS (4 steps…)` with no warning, while an empty value FAILs. WEB-RULES asks hand-offs to name skipped scanners.
**Options:**
  A. Add a summary warning ("! semgrep and gitleaks skip <repo>: VENDORED_PATHS covers it whole"). Small change and a new test; nothing is ruled out.
  B. Leave it as it is. The only cost is visibility.
  C. Defer. The default is B until someone re-reviews.
**Recommendation:** A, because a scanner that skips silently is what this kit warns about everywhere else. Confidence: medium.
  What would change it: if no real workspace keeps repos under a directory someone would also name per repo. If it turns out wrong: one noisy line, removed in a single commit.
**Timeline impact:** A costs about one small task in the re-review round. B and C cost none.
