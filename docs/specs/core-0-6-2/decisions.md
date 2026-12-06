# Decisions — core-0-6-2

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-6-2`.

### D-1: Which text should the shell guard's env-file rule stop reading (G-9)?            [blocks: T13, T14]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by lead · **Decided:** 2026-12-01
**Answer (user):** A. Quoted cat/tee heredocs: skip a heredoc's body only when its delimiter is quoted and its start line is just `cat` or `tee` writing one file that isn't an env file. Commit messages and echo text naming the file stay refused, and every other line reads as today.
**Unblocked:** T13, T14
**Why it matters now:** G-9 narrows a guard, which is your call (roadmap plan.md, Needs attention 4). A rule read too narrowly lets an agent read secrets.
**Context:**
- The rule matches `.env` and `*.env` anywhere on the command line, heredoc bodies included (`hooks/kit-guard-bash.sh:207-240`).
- Probed on 0.6.1 (web mock), refused: a `cat > brief.md <<'EOF'` body saying "Never read .env files"; `git commit -m '… .env …'`; `echo 'add .env to .gitignore' >> TODO.md`. Allowed already: `.env.example` reads and appends.
- Must stay refused: `bash <<'EOF'` or `cat <<'EOF' | sh` whose body reads `.env`, and any redirect into an env file.
- INBOX-2.md:159-162: the rule caused 40 of 76 guard blocks.
**Options:**
  A. Skip a heredoc's body only when its delimiter is quoted and its start line is exactly `cat` or `tee` writing to a named file, with no pipe, separator or other command. Every other line reads as today.
  B. A, plus the quoted text of a simple `git commit -m` or `echo` whose redirect target isn't an env file. Fewer false refusals; a wider narrowing to review.
  (C. defer — the rule stays; agents keep writing such text with the file tools.)
**Recommendation:** A because it removes the commonest block (briefs and docs written by heredoc) and its shape is small enough to enumerate in tests. Confidence: medium.
  What would change it: the gate logs showing most of the 40 blocks were commit messages, not heredocs.
  If it turns out wrong: the G-9 review round finds it; reverting is one function.
**Timeline impact:** A: none (G-9 is planned). B: about half a task more, plus review. C: G-9 leaves 0.6.2.

### D-2: How should 0.6.2 redo the run guard's two narrowings (K-3), after 0.6.1's four failed rounds?            [blocks: T1, T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by lead · **Decided:** 2026-12-01
**Answer (user):** A. One exact shape: only a plain `git [-C <path>] commit …` (optionally after one plain `cd <path> &&`) is read word by word, with quotes removed, for the hook-skip and amend options, and its base check looks only at the run's repos. Every other line keeps 0.6.0's raw-line rules plus additive tightening.
**Unblocked:** T1, T2
**Why it matters now:** K-3 narrows the run guard. In 0.6.1 every fix round opened a hole that 0.6.0 refused, so the shape decides whether a fifth attempt can converge.
**Context:**
- core-0-6-1 D-5 and D-6: the holes came from deciding on a rewritten line (quoted text blanked by `hw_mask`, one directory chosen) and from a cap that allowed past 65 repeats.
- `hw_simple_command` (`lib/hawthorne/policy.sh:178-194`) already accepts only one plain command: no `$`, backtick, backslash, redirect or separator outside quotes.
- The repros survive as the four test files removed in 87e9762 (`git show 87e9762^:tests/test-hawthorne-guard-review-r3.sh` holds round 3's regression corpus). The review files themselves aren't on disk.
**Options:**
  A. A recognizer for one shape: a simple command starting with an unquoted `git`, at most `-C <path>`, then `commit` (also after one plain `cd <path> &&`). For it alone, read the words with quotes removed for the hook-skip and amend options, and compare the base only in the run's repos. Every other line keeps 0.6.0's raw-line rules, plus additive tightening.
  B. Tightening only: close 0.6.0's listed gaps and drop both narrowings. The two false refusals stay.
  (C. defer — K-3 moves to 0.7.0; the guard stays 0.6.0's.)
**Recommendation:** A because nothing inside quotes runs in that shape, so the narrowing can't reach text the shell executes. Confidence: medium.
  What would change it: round 1's review finding an A-shaped line that 0.6.0 refuses and A allows, other than the two intended cases. Then take B for this release.
  If it turns out wrong: the corpus test or the review shows it; removing the recognizer leaves B.
**Timeline impact:** A: none beyond K-3's planned +1 review. B: half a task less. C: 0.6.2 drops K-3.

### D-3: R16 has the installer write `onFailure` on the guards' settings entries, but a locked test pins them without it (R32). How should G-4 land?            [blocks: T8, T17]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by planner · **Decided:** 2026-12-01
**Answer (user):** A. A second locked edit at U1's check-in: T17 also writes a G-4 patch for tests/test-install-hooks.sh, and T8 lands after the check-in.
**Unblocked:** T8, T17
**Why it matters now:** T8 can't pass `agent-verify fast` as specced. The plan needs to know whether T8 waits for a locked edit or leaves 0.6.2.
**Context:**
- `tests/test-install-hooks.sh:142-146` pins both guard groups as exactly `{type, command}`. `:165-167` allows only `command`, `timeout` and `type`, and `:180`'s model copies only those (read on `0f37f77`).
- R32 allows only G-12's locked edit. Only the user edits a locked test, at a check-in (AGENTS.md).
- U1 (T17's G-12 patch) already needs a check-in, and T18 waits on it.
**Options:**
  A. A second locked edit at U1's check-in: T17 also writes a G-4 patch, and T8 moves after T18. Costs one more patch.
  B. Ship the registry field and the docs only, with no installer write and no health WARN. The guards still fail open.
  (C. defer: G-4 moves to 0.7.0, and the plan drops T8.)
**Recommendation:** A, because the check-in happens anyway, and making the guards block on failure is the point of G-4. Confidence: medium.
  What would change it: no check-in before 2026-12-05. Then take C.
  If it turns out wrong: the patched test fails on T8's branch, which costs one more check-in or dropping T8.
**Timeline impact:** A: T8 lands after the check-in, with T18, which M2 already waits on. B: none. C: none for 0.6.2, and 0.7.0 gains a task.

### D-4: R17 says a kit mode's script gets no guard key, but a locked test pins that it gets them all (R32). How should G-6's kit-mode part land?            [blocks: T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by test-writer · **Decided:** 2026-12-01
**Answer (user):** A. A third patch at U1's check-in: T17 patches tests/test-verify-config-guard-keys.sh:230-234 to expect the guard keys unset for a kit mode's script; T10 merges after U1.
**Unblocked:** T10
**Why it matters now:** T10 can't pass `agent-verify fast` as specced: the kit-mode fix fails 8 locked cases.
**Context:**
- `tests/test-verify-config-guard-keys.sh:230-234` (both mocks) pins "a kit mode's script gets every key", the four guard keys loaded from repo config included.
- A scratch prototype of R17 passed T10's new test (113/113) and failed only those 8 locked cases (test-writer, 2026-12-01).
- R32 allows only G-12's locked edit; only the user edits a locked test, at a check-in. D-3 A already adds a second patch there.
**Options:**
  A. A third patch at U1's check-in: T17 also patches `:234` to expect the guard keys unset. T10 moves after T18 (its new test holds the kit-mode cases, so it can't merge in halves).
  B. Drop R17's kit-mode clause from 0.6.2: it stays a known limit, and T10's test loses its kit-mode cases.
  (C. defer: as B, and the kit-mode part moves to 0.7.0.)
**Recommendation:** A, because the check-in happens anyway and the leak through a nested `agent-verify` is the limit's worst part. Confidence: medium.
  What would change it: no check-in before the release. Then take B.
  If it turns out wrong: the patched case fails on T10's branch, costing one more check-in.
**Timeline impact:** A: T10 waits on U1, as T18 and T8 do, and T26 behind it. B and C: none.

### D-5: In a workspace, is a plain `git commit` in a scratch repo that isn't one of kc_repos' (the hook's cwd in it, on a branch named like the base) refused?            [blocks: T2 (one test case per mock file)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by test-writer · **Decided:** 2026-12-01
**Answer (user):** A. Refuse, as 0.6.0: the cwd's own repo always counts as one of the run's repos, in a workspace too.
**Unblocked:** T2 (one test case per mock file)
**Why it matters now:** T2's tests can't pin this verdict, because two parts of the spec give opposite answers. Guessing wrong either refuses an agent's harmless scratch commits or allows one the user meant to keep refused.
**Context:**
- R2 (requirements.md): the base check refuses a shape-S line "only when" its repo shares a common dir with one of the run's repos; in a workspace those are what `kc_repos` lists (also design §1(c)).
- requirements.md "Out of scope": such a commit is "still refused (the cwd's repo counts as the run's, as in 0.6.0)".
- On web both agree (refused): the cwd's main checkout is the scratch repo itself. In the workspace mock (`WORKSPACE_REPOS=src/*`), a repo at `<root>/.agent/tmp/scratch` or outside the root isn't in `kc_repos`. 0.6.1 refuses it.
- R9's property allows either answer (shape S, R2's other repo).
**Options:**
  A. Refuse, as 0.6.0: the cwd's own repo always counts as one of the run's repos. Safer; one extra rule.
  B. Allow, as R2 reads: only `kc_repos` count in a workspace. Fewer false refusals; differs from web.
  (C. defer: the tests leave the case unpinned and the implementer picks.)
**Recommendation:** A because it matches web and 0.6.0, and the spec's own Out of scope says so. Confidence: medium.
  What would change it: workspace agents routinely committing in scratch repos under the root.
  If it turns out wrong: a run parks a task on that refusal; one more rule to remove.
**Timeline impact:** none for A, B or C: one test case per file.

### D-6: R18 wants 99 for D2, D4 and D5, but locked tests pin their current answers (R32). How should G-7 land?            [blocks: T12]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by test-writer · **Decided:** 2026-12-01
**Answer (user):** A. A locked edit at U1's check-in: T17 also writes a patch for the D2, D4 and D5 rows (tests/test-config-trusted-review-s2d.sh:258-263, -s2d-r1.sh:296-301), and a follow-up after U1 closes them; if one needs a parser, it stays a known limit named in ADAPTER.md, as R18 allows.
**Unblocked:** T12
**Why it matters now:** if T12 closes D2, D4 or D5, two locked files fail. T12 can't pass its own verify line as specced.
**Context:**
- `tests/test-config-trusted-review-s2d.sh:258-263` and `-s2d-r1.sh:296-301` require exactly 3, 127 and 0 for D2, D4 and D5. The S3, F4 and CX2 rows pin related CHANGELOG shapes the same way (s2d `:169,:297`; s2d-r1 `:205,:318-320,:356`).
- R32 and "Must not change" allow no locked edit besides G-12's. D-3 asks the same for G-4.
- `tests/test-config-trusted-review-0-6-2.sh` (T11's file) expects 99 for L1-L4, which no locked test pins. It pins the rows above to their current answer or 99.
**Options:**
  A. Add a locked edit at U1's check-in: T17 also writes a patch for these rows, and T12's D-shape fix moves after T18. Costs one more patch and another new test file.
  B. Narrow R18 so D2, D4, D5 and the pinned shapes stay known limits in ADAPTER.md, and T12 closes L1-L4 only.
  (C. defer: same as B for 0.6.2.)
**Recommendation:** A, because the check-in happens anyway and R18 names D2, D4 and D5. Confidence: medium.
  What would change it: no check-in before 2026-12-05, or a fix that needs a parser. Then take B.
  If it turns out wrong: the patched rows fail on T12's branch. That costs one more check-in, or falling back to B.
**Timeline impact:** A: T12's second half lands after the check-in, with T18. B and C: none.

### D-7: With a script-only e2e framework (SCRIPT, no CMD) and no `test:e2e`, should the js module run that package script for `agent-verify e2e`?            [blocks: T19]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-02 by implementer · **Decided:** 2026-12-02
**Answer (user):** A, refined (per the Codex second opinion): the verifier passes the chosen framework's SCRIPT to the js module as a private input (no new adapter key, function, command or verb), and `js_e2e_plan` plans `<pm> run <SCRIPT>` only after both existing test:e2e paths (root, then affected packages) find nothing. No locked edit.
**Unblocked:** T19

**Why it matters now:** T19's items 2, 3 and 5 are fixed, but its committed repro file also asserts item 4 (the script runs), so T19 can't merge until this is settled. Changing direction after it merges needs a locked edit.

**Context:**
- `docs/specs/capability-slots/design.md:149`: SCRIPT is "shown by kit-info slots e2e. The e2e mode doesn't run it itself": the enabled modules do. The js module runs only `test:e2e` (`lib/stacks/js.sh:162-172`).
- `lib/verify/e2e.sh:87-90`: with no CMD it warns "no e2e tests here (looked for a package script X)" and passes "nothing to check", even when package.json has X. Follow-up item 4 names this; core-0-6-2 R20 says one that reproduces is fixed.
- T19's first try ran the script from `lib/verify/e2e.sh`. It passed all 27 repro cases, but the locked `tests/test-verify-js.sh:175` (R18) refuses any `package.json` in `lib/verify/*.sh`, so it was reverted (T19 implementer, 2026-12-01).
**Options:**
  A. The js module runs it: when the root has no `test:e2e` and the chosen framework's SCRIPT exists in the root package.json, `js_e2e_plan` plans `<pm> run <SCRIPT>`. That matches design §4.2 ("the modules do"). T19 gains `lib/stacks/js.sh`; about 15 lines (a guess until the implementer reads how the module learns the chosen framework).
  B. Keep SCRIPT display-only and fix only the message. T19's committed repro asserts the script runs, so its tests are rewritten in a new file without those three cases.
  (C. defer: as B for 0.6.2; item 4 is named "not fixed" in the follow-ups file.)
**Recommendation:** A because it fixes the defect where the design already puts script running, and needs no locked edit. Confidence: medium.
  What would change it: a locked js-module test that pins `js_e2e_plan` to `test:e2e` only. Then B.
  If it turns out wrong: a kit's e2e run starts a script it didn't expect; undoing it is the module change plus a locked edit to the repro.
**Timeline impact:** none for A or B; T19 merges a few hours later than its other items.

### D-8: R17 hides two repo-config keys from every step, but a second locked test reads those keys from a step to check the config parser. How should that land?            [blocks: T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-02 by implementer · **Decided:** 2026-12-02
**Answer (user):** A. A fifth patch at U1's check-in: docs/proposals/core-0-6-2-G-6-verify-core-locked-edit.patch moves the two parser probes onto VALUE_ALLOW and VALUE_EXCLUDE and asserts the hidden pair reads <unset>; T10 merges after U1.
**Unblocked:** T10

**Why it matters now:** T10 can't pass `agent-verify fast`. It fails 2 locked cases that D-4's patch doesn't cover, so it can't merge at U1 as D-4 planned.

**Context:**
- `tests/test-verify-core.sh:277-293` (r-cfg, R6/R8/D-1 of an earlier spec). `EXTRA_FAST_CMD` prints its environment. `:292` expects `IDENTIFIER_PATTERNS='quoted $HOME value'` to arrive whole, and `:293` expects `export VENDORED_PATHS="vendor/x # kept"` to keep the `#`. These are checks of the parser, read through a step.
- R17 (G-6) says a step's environment never holds a repo-config `VENDORED_PATHS` or `IDENTIFIER_PATTERNS`. T10 does that, and the two cases read `<unset>` (T10 implementer, 2026-12-01).
- D-4 A covered only `tests/test-verify-config-guard-keys.sh:230-234`.
- The plan verb still sees the parsed values, so the parser is unchanged.
**Options:**
  A. A fifth patch at U1's check-in: `docs/proposals/core-0-6-2-G-6-verify-core-locked-edit.patch`. It moves the two parsing probes onto `VALUE_ALLOW` and `VALUE_EXCLUDE`, which R17 leaves visible to steps, and asserts the hidden pair reads `<unset>`. Checked on scratch copies: 137/137 on T10's code, and on today's ship it fails only the 2 new R17 cases. T10 still merges after U1, as D-4 planned.
  B. Narrow R17: the two keys stay hidden from plan steps and the e2e step, but still reach `EXTRA_FAST_CMD`'s step. No locked edit, but G-6 stays half open for the commonest step.
  (C. defer: as B for 0.6.2, and the rest of G-6 moves to 0.7.0.)
**Recommendation:** A because the parser checks keep their meaning on other keys, and R17 holds for every step. Confidence: high.
  What would change it: the user wanting `test-verify-core.sh` kept byte-for-byte. Then B.
  If it turns out wrong: the patched case fails after U1, and it's caught by `agent-verify fast` before T10 merges. Undoing it means reverting the patch.
**Timeline impact:** none for A or B. T10 already waits on U1 under D-4.

### D-9: R22 escapes a glob in SPECS_DIR's exclude line, but a locked test pins the old known limit that the line still fails. How should that land?            [blocks: T21]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-02 by implementer · **Decided:** 2026-12-02
**Answer (user):** A. A patch at U1's check-in: docs/proposals/core-0-6-2-G-11-s4-r2-locked-edit.patch changes tests/test-pipeline-places-review-s4-r2.sh:281 to want exit 0; T21 merges after U1.
**Unblocked:** T21

**Why it matters now:** T21 is done but fails one locked case, so it can't merge until this is settled.

**Context:**
- `tests/test-pipeline-places-review-s4-r2.sh:281` (R31 B2, core-pipeline-places): with `SPECS_DIR=docs/sp[e]cs`, after the step `specs-ignored` "still exits 1 (fail-closed; a known limit)".
- R22 (G-11) closes that limit: the step now writes `/docs/sp\[e]cs/`, git ignores the real directory, and `specs-ignored` exits 0. T21's new test pins this, 260/260 (T21 implementer, 2026-12-02).
- Only `:281` conflicts. `:279`, before the step, still exits 1.
- R32 allows no other locked edit without the user. The user took A for the same kind of conflict in D-3, D-4 and D-6.
**Options:**
  A. A patch at U1's check-in: `docs/proposals/core-0-6-2-G-11-s4-r2-locked-edit.patch` changes `:281` to want exit 0. On a scratch copy with T21's code the file passes 243/243. T21 merges after U1.
  B. Leave glob escaping out of 0.6.2: B2 stays a known limit, and T21 drops the glob part, so its new test loses those cases.
  (C. defer: as B, and the glob part moves to 0.7.0.)
**Recommendation:** A because the locked case pins the exact defect R22 fixes, and the edit is one line. Confidence: high.
  What would change it: the user wanting the 0.5.0 tests kept byte-for-byte. Then B.
  If it turns out wrong: undoing it means reverting one line and T21's escape.
**Timeline impact:** A: T21 merges with the U1 batch, which M2 already waits on. B: none.

### D-10: R29 adds a notifier line to `kit-info health`, but a locked test pins health's output to an older copy. How should R29 land?            [blocks: T25]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-02 by test-writer · **Decided:** 2026-12-02
**Answer (user):** A. A locked edit at U1's check-in: docs/proposals/core-0-6-2-R29-precommit-locked-edit.patch makes the test's norm drop notifier lines too; T25 merges after U1.
**Unblocked:** T25

**Why it matters now:** T25's health line fails five locked cases, so T25 can't merge as specified.

**Context:**
- `tests/test-kit-health-precommit.sh:986` (`def_case`, `:995-1020`) wants health's output to equal a `kit-info` pinned "as it was when T6 started" (`:44`). Its `norm` (`:977`) drops only the tool and disk lines.
- R29 always prints one notifier line, so all five cases fail. With R24-R31 simulated on a scratch copy, these were the only locked failures caused by T25.
- `if_kit` copies the web mock, which sets `NOTIFY_CMD`.
- The user chose A for the same kind of conflict in D-3, D-4 and D-6.

**Options:**
  A. Make a locked edit at U1's check-in. `docs/proposals/core-0-6-2-R29-precommit-locked-edit.patch` makes `norm` drop `notifier` lines too, and the scratch copy then passes 181/181. T25 merges after U1.
  B. Print the line only when something is set. That fixes just the two workspace cases, so the edit is still needed.
  (C. defer: T25 ships without the health line, and R29 moves to 0.7.0.)

**Recommendation:** A, because the pin freezes the pre-commit check, not every line of health. Confidence: high.
  What would change it: you want that pin kept byte for byte. Then C.
  If it turns out wrong: reverting the two-line patch undoes it.

**Timeline impact:** A: T25 joins the U1 batch, which M2 already waits on. B and C: none.

### D-11: T19's item 4 repro builds a kit with no stack module, so D-7's fix (the js module runs SCRIPT) can't pass it. How should that land?            [blocks: T19's verify, the review phase]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-05 by implementer · **Decided:** 2026-12-05
**Answer (user):** A: apply docs/proposals/core-0-6-2-D-11-slots-followups-locked-edit.patch on ship/core-0-6-2 as the user's locked edit (adds VERIFY_STACKS=js to item 4's kit). No code change; D-7 stands.
**Unblocked:** the review phase
**Why it matters now:** 4 of the 27 cases in `tests/test-slots-followups.sh` fail on `ship/core-0-6-2` after the D-7 fix, so `agent-verify fast` there stays red and the review can't start. The file is committed, so it's locked.
**Context:**
- `tests/test-slots-followups.sh:39` (`mkkit`) strips `VERIFY_STACKS` from every kit, and `:151` gives item 4's kit only `E2E_FRAMEWORK=smoke`. `lib/verify/e2e.sh` runs only the modules in `VERIFY_STACKS`, so the js module never sees the script.
- D-7 A (answered) puts the run in `js_e2e_plan`, `lib/stacks/js.sh`. The locked `tests/test-verify-js.sh:175` refuses `package.json` in `lib/verify/*.sh`. T19's new `tests/test-verify-e2e-script-0-6-2.sh` (kit with `VERIFY_STACKS=js`) passes 7/7.
- Checked: `docs/proposals/core-0-6-2-D-11-slots-followups-locked-edit.patch` (one line, adds `VERIFY_STACKS=js` to item 4's kit) makes the file pass 27/27 with no code change (lead, on a scratch copy of T19's tree).
**Options:**
  A. Apply the patch on `ship/core-0-6-2` as the user's locked edit. No code change, and D-7 stands as answered.
  B. `e2e.sh` runs the js module for a script-only framework even when `VERIFY_STACKS` lacks it. The repro passes as is, but it breaks "kits only opt in to modules" and puts a new rule in the verifier.
  (C. defer: revert item 4's code and leave item 4 "not fixed". That still needs a locked edit to drop item 4's cases, so it is A's cost with less fixed.)
**Recommendation:** A because a real JS repo's kit has `js` in `VERIFY_STACKS`; the repro's kit simply lacks it. Confidence: high.
  What would change it: wanting e2e package scripts to run in kits that enable no stack module. Then B.
  If it turns out wrong: a kit with no stack module and a script-only framework still warns "no e2e tests here"; we'd notice in its e2e output, and B is a small change later.
**Timeline impact:** A: one locked edit now, then review starts; M2 (2026-12-05) holds. B: about half a day for an implementer and its review.

### D-12: R18 wants 99 for config-trust D5, but locked rows pin its twin S3 at 0. Close D5 and S3 together, or ship them as a named limit?            [blocks: a T27 follow-up]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-05 by implementer · **Decided:** 2026-12-05
**Answer (user):** A: close D5 and S3 together. The lead writes a checked patch for the three locked files (S3 and D5 rows accept 99), the user applies it at the same check-in as D-13's locked edit, then a follow-up drops the zero-exit pass in KA_CHILD_PRE, with one config-trust review round.
**Unblocked:** a T27 follow-up
**Why it matters now:** T27 closed D2 and D4 (99). D5 can't close alone: any fix that refuses it also refuses S3, which locked rows pin at exactly 0.
**Context:**
- D5 is `declare -g KA__OK=1; exit 0` in a call-only helper; S3 is the same without `declare -g` (`tests/test-config-trusted-review-s2d.sh:268-271`, `:304`; `-s2d-r1.sh:301`, `:356`). U1 patched D5's rows, not S3's (D-6 A).
- The fix drops one condition, the zero-exit pass in `lib/adapter.sh`'s `KA_CHILD_PRE`. T27 probed it: every config-trust file still passes except S3 (both files) and T27's own D5, D5c and Z14t rows (`tests/test-config-trusted-d6-0-6-2.sh:161-164`, `:234`), now locked too.
- Today a kit whose `kit_test_globs` helper does this answers 0 with no output, so `src/*.sh` goes unprotected. ADAPTER.md names it as a limit.
**Options:**
  A. Close them: the lead writes a checked patch for the three locked files (S3 and D5 rows accept 99), you apply it, and a follow-up drops the pass. About 10 lines of code, with one more config-trust review round.
  B. Ship 0.6.2 with D5 and S3 as the named limit ADAPTER.md already states, and add a roadmap row to close them in 0.6.3.
  (C. defer: same as B.)
**Recommendation:** A because R18 names D5 and the probe shows nothing else moves. Confidence: medium.
  What would change it: wanting 0.6.2 out by M2 (2026-12-05) with no second check-in. Then B.
  If it turns out wrong: the follow-up's rows fail on its branch; putting the condition back restores today's answers.
**Timeline impact:** A: about half a day and a second check-in, so M2 is at risk. B and C: none.

### D-13: May EXTRA_FAST_CMD refuse a guard key written as KEY=value anywhere, which a locked test says must pass as an argument?  [blocks: T10 review finding 7, core-0-6-2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-05 by implementer · **Decided:** 2026-12-05
**Answer (user):** A: refuse KEY= anywhere in EXTRA_FAST_CMD, with the user's edit to the locked row at tests/test-verify-guard-keys-0-6-2.sh:228-232 (expect exit 2), then a small fix round.
**Unblocked:** core-0-6-2
**Why it matters now:** Finding 7 wants fail-closed refusal of `KEY=` anywhere in EXTRA_FAST_CMD, closing `/usr/bin/env BASE_BRANCH=x npm test` and `make test BASE_BRANCH=x`. A locked test pins the opposite for one form, so the fix can't land without a locked-test edit.
**Context:** `tests/test-verify-guard-keys-0-6-2.sh:228-232` runs `EXTRA_FAST_CMD="<step> <out> <payload> PROTECTED_TESTS=x"` and requires exit 0 ("a guard key's name as an argument after the command assigns nothing"). Only the user edits a locked test (AGENTS.md, Tests rule). The review finding is in `.agent/review/ship/core-0-6-2.md` (finding 7), repro `r-extra-fast-guard.sh`. `env`, `make`, `export`, `&&` chains and wrappers all set a variable for the step; telling an argument from an assignment needs knowing the command, which no list can.
**Options:**
  A. Refuse any `KEY=` anywhere, and edit locked test line 228 to expect exit 2 — closes every spelling; costs one user-approved locked-test edit before the fix lands; breaks a repo that passes `KEY=value` as a plain argument.
  B. Keep the draft (a word is let through after a "plain" command; wrapper names listed) — no locked edit; stays open to a wrapper outside the list, a path to env and `make` variables.
  C. defer — ship 0.6.2 with the leading-assignment check only; ADAPTER.md names the open spellings (done in this round's finding 14 commit). Default.
**Recommendation:** A because a guard that depends on a wrapper list fails open on the next wrapper. Confidence: medium.
  What would change it: a real repo whose step takes `PROTECTED_TESTS=x` as an argument. If it turns out wrong: that repo's verify exits 2 naming the key; reverting is one line.
**Timeline impact:** A: one check-in for the locked edit, then a small fix round. B: none, hole stays. C: none.

### D-14: Guard review rounds keep finding spellings main already allows. Stop after round 5 and name the rest, or keep going?            [blocks: verify, hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-05 by lead · **Decided:** 2026-12-05
**Answer (user):** A: stop the run-guard review rounds and name the rest. Rounds 5 and 6 already ran under this default (fixes 737003d and 1f9a41b); the gaps main shares are named in release-notes Known limits for 0.6.3. D-12's and D-13's fix rounds still get their own reviews.
**Unblocked:** verify, hand-off
**Why it matters now:** each guard fix round needs its own review (AGENTS.md), and rounds 2–4 each found new spellings, mostly ones main allows too. With no stopping rule, verify never comes.
**Context:**
- Round 4 (`.agent/review/ship/core-0-6-2-r4.md`) found 6: 2 regressions from round 3 and 4 that main answers the same. All 6 are being fixed now.
- Known pre-existing gaps: `git bisect run git push`, G-8's per-line reading, R4's `cd "$x"`.
- No text guard reads every shell spelling; the run's sandbox still applies behind it.
**Options:**
  A. Run round 5. Fix only regressions it finds, and anything it shows a run can push or move main with that is cheap to refuse. Name the rest in release-notes Known limits and a 0.6.3 roadmap row.
  B. Keep running rounds until one finds nothing. That's unbounded: four rounds so far.
  (C. defer: A is what the lead does.)
**Recommendation:** A because 0.6.2 already closes more than main, and the leftovers are spellings main shares. Confidence: medium.
  What would change it: round 5 finding a regression in a fix that can't be refused cheaply. Then that one gets a sixth round.
  If it turns out wrong: a later review finds a run pushing through a named limit. 0.6.3 closes it, at the cost of one patch release.
**Timeline impact:** A: about a day for round 5 and its fixes. B: open-ended.

### D-15: Ship 0.6.2 with round 7's two stale test comments as they are, or correct them first?            [blocks: verify, hand-off]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by verifier · **Decided:** 2026-12-06
**Answer (user):** A: accept both stale comments as they are; an agent adds one release-notes line naming both. No locked edit.
**Unblocked:** verify, hand-off
**Why it matters now:** the verify gate needs no open confirmed review findings, and these two are the only ones left; both are comments, not behaviour.
**Context:**
- Round 7 finding 5 (`.agent/review/ship/core-0-6-2-r7.md:48`): `tests/test-verify-guard-keys-d13-0-6-2.sh:4-7` says each row "ran the step with the key set" before the fix; its plain-argument row never set the key. The file is locked (e2a95e1). The reviewer's fix: say so in a new file's header or the release notes.
- Round 7 finding 6 (`core-0-6-2-r7.md:55`): locked `tests/test-config-trusted-review-s2d.sh:15` still lists S3 as residual, while line 304 says closed by D-12 A. Only the user edits it.
- Full verify passed at abef7af: 265 test files, 0 failures.
**Options:**
  A. Accept both as they are; an agent adds one release-notes line naming both stale comments. No locked edit; ships today.
  B. Release-notes line for finding 5, plus a user locked edit (U4) dropping S3 from line 15. Exact text, one more commit and a verify run.
  (C. defer: the branch stays NOT READY; the lead would take A.)
**Recommendation:** A because both are comment-only and every assertion is right. Confidence: high.
  What would change it: a later round needing to trust those headers.
  If it turns out wrong: a reader of the header is misled; 0.6.3 corrects it in a new file at no cost.
**Timeline impact:** A: minutes. B: one check-in edit and a verify run (about 15 minutes).
