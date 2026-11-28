# Decisions — release-0-4-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide release-0-4-0`.

### D-1: Which repo config keys should stop reaching the commands agent-verify runs (D-7 C's "config keys don't leak into the suite")?   [blocks: release-0-4-0 T1, T2; S3 prep]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: the four guard keys (PROTECTED_TESTS, BASE_BRANCH, SPECS_DIR, LOCAL_DB_HOSTS) stop reaching run_in commands unless agent-verify's own environment held them; module verbs keep every key; no locked edit. IDENTIFIER_PATTERNS and VENDORED_PATHS still reach steps, a known limit. Decided at S2b's check-in, 2026-11-27.
**Unblocked:** release-0-4-0 T1, T2, S3 prep
**Why it matters now:** T1's test and T2's fix are written to one answer, and S3 runs tonight. Stripping too much fails
locked tests that the run can't edit. Stripping too little leaves D-7's class of bug open.
**Context:**
- The loader exports every config key (`lib/verify/config.sh:80-84`). `run_in` is `bash -c` (`lib/verify/run.sh:75`).
  `cfg_get` takes an environment value over a repo's own file (`lib/common.sh:128`).
- Locked tests pin that a step sees config keys:
  - `tests/test-verify-core.sh` from line 276 (FAKE_IDS, IDENTIFIER_PATTERNS, VENDORED_PATHS, DIFF_CMD, E2E_CMD);
  - `tests/test-verify-scan.sh` from line 466 (DEMO_FB_CFG).
  No test pins PROTECTED_TESTS, BASE_BRANCH, SPECS_DIR or LOCAL_DB_HOSTS (grep of `tests/test-verify-*`, `test-slot*`).
- The hooks read those four through `cfg_get` (`lib/kit-common.sh:320`, `lib/common.sh:152,162`,
  `hooks/kit-guard-bash.sh:133`).
**Options:**
  A. The four guard keys stop reaching `run_in` commands, unless agent-verify's own environment had them. Module verbs
     keep everything. No locked edit. IDENTIFIER_PATTERNS and VENDORED_PATHS still leak (a known limit).
  B. Every key from a config file stops reaching steps. Needs two locked-test edits, and breaks any kit's plan command
     that reads a config key.
  C. Only PROTECTED_TESTS. The smallest change, but BASE_BRANCH and the others still leak into kits' suites.
**Recommendation:** A, because it closes the guard keys with no locked edit and keeps ADAPTER.md's module contract.
Confidence: medium.
  What would change it: a kit's suite tripping on IDENTIFIER_PATTERNS. If it turns out wrong: add the key to the list,
  one line and one case.
**Timeline impact:** A, C: none. B: about 20 min of user edits at the check-in.

### D-2: When does the local workaround EXTRA_FAST_CMD="env -u PROTECTED_TESTS tests/run.sh" come out of .kit/verify.env: at S3's check-in, or after S3 merges?   [blocks: S3 preflight]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: the EXTRA_FAST_CMD workaround comes out at S3's check-in, right after R1 lands; S3's preflight runs the one agent-verify fast that proves it. Checked at S2b's check-in on a scratch copy of main 1d0e334 with R1 and R1b and this repo's PROTECTED_TESTS exported: tests/run.sh 146/146, shellcheck 224 files. Decided at S2b's check-in, 2026-11-27.
**Unblocked:** S3 preflight
**Why it matters now:** S3's preflight runs `agent-verify fast` with whatever `.kit/verify.env` says, so the choice has
to be made at the check-in, before `moab preflight`.
**Context:**
- The `agent-verify` on PATH is the web kit's vendored 0.3.2 (`~/.local/bin/agent-verify` →
  `~/.local/share/web-agent-kit/core`, VERSION 0.3.2), and it stays there until the campaign closes (Scope limits).
  So release-0-4-0 T2's driver fix doesn't change what verifies this repo during the campaign. The `tests/lib.sh` line
  (release-0-4-0 R1, D-7 C) does.
- Measured 2026-11-26 (journal): with PROTECTED_TESTS removed, 128 of 128 files passed in 241 s. S1 and S2 added files
  since then, so whether it still holds is a guess until it's run.
**Options:**
  A. At S3's check-in: make R1, set `EXTRA_FAST_CMD=tests/run.sh`, run `agent-verify fast` once, then preflight. S3's
     night is the proof. Cost: one fast run, about 5 min.
  B. After S3 merges. S3 runs on the workaround, and the check-in after S3 removes it. Proven a night later.
  C. Defer to the campaign's close. The workaround stays until then.
**Recommendation:** A, because R1 is the whole fix for this repo, and a failure shows at the keyboard, where putting
the line back takes a minute. Confidence: medium.
  What would change it: the fast run failing on a key other than PROTECTED_TESTS. If it turns out wrong: restore the
  workaround line and file what failed.
**Timeline impact:** A: about 5 min at the check-in. B, C: none.

### D-3: tools/release-check.sh fails on main today: two locked S1/S2 tests read docs/specs/, which a release doesn't ship. Make the user's edit that skips those checks in a vendored copy?   [blocks: release-0-4-0 T4, S3's exit criterion "release-check passes"]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by moab-checkin · **Decided:** 2026-11-28
**Answer (user):** A: the user applies docs/proposals/release-0-4-0-3.patch (R1b) at S3's check-in, with R1. Checked at S2b's check-in: it still applies to main 1d0e334, and those two files are still the only tests that read docs/specs/. Decided at S2b's check-in, 2026-11-27.
**Unblocked:** release-0-4-0 T4, S3's exit criterion "release-check passes"
**Why it matters now:** a run can't edit a locked test, so without this S3 can't reach `release-check: PASS 0.4.0`, and
0.4.0 doesn't ship.
**Context:**
- Run 2026-11-27 on `d4ead25` plus a docs commit: `release-check: FAIL sync-core`. 142 of 144 files pass in the
  vendored copy.
- The two failures are `tests/test-kit-info-config-trust.sh:249-252` and `tests/test-kit-info-stamp-trust.sh:202-208`.
  Each reads `$CORE/docs/specs/<slug>/release-notes.md`, and `.gitattributes` export-ignores `docs/specs/` (locked R55).
- `tests/test-release-files.sh` already handles this case with a `# SKIP` note.
- The patch is `docs/proposals/release-0-4-0-3.patch`, 28 lines. It wraps the release-notes checks in
  `if [[ -d "$CORE/docs/specs" ]]`, and the CHANGELOG check stays.
  - Proven on the scratch vendored copy: SKIP, 0 fail.
  - Proven on a checkout: every case runs, 0 fail.
  - `shellcheck -x -S style` is clean.
**Options:**
  A. Apply the patch at S3's check-in, with R1's `tests/lib.sh` line.
  B. Ship the release notes outside `docs/specs/`. That's still a locked edit, plus moving files.
  C. Defer: 0.4.0 ships with release-check failing, against the campaign's Definition of done.
**Recommendation:** A, because it is test-release-files.sh's own pattern, already proven. Confidence: high.
  What would change it: S2b editing those lines (check with `git apply --check`). If it turns out wrong: revert two
  hunks.
**Timeline impact:** A: about 5 min at the check-in. C: 0.4.0 slips.

### D-4: Which branch should release-0-4-0's ship branch start from, when `hawthorne next` gives no `from`?            [blocks: release-0-4-0 T2, T3, T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-28 by hawthorne · **Decided:** 2026-11-28
**Answer (user):** A, confirmed by the user at S3's check-in, 2026-11-28: the release branch stays stacked on the core-verify-kit ship branch.
**Unblocked:** release-0-4-0 T2, T3, T4
**Answer (Hawthorne, review in the morning):** Option A. release-0-4-0's plan makes T2 depend on core-verify-kit T4 and T8 and T3/T4 on every S3 task, and campaign.md wants release-check to pass on the stage branch with S1-S3 in it.
  To reverse: git rebase --onto main ship/core-0-4-0-s3-core-verify-kit ship/core-0-4-0-s3-release-0-4-0, then redo T3's CHANGELOG and MIGRATION lines for core-verify-kit and rerun release-check. (cost: about 30 minutes in the morning, plus a release-check run.)
**Why it matters now:** T2 is next. From main, T2 edits `bin/agent-verify` and `lib/verify/run.sh` without core-verify-kit's changes, T3's CHANGELOG and MIGRATION describe code that isn't on the branch, and T4's release-check builds a 0.4.0 without S3.
**Context:**
- `hawthorne next` gives `ship/core-0-4-0-s3-release-0-4-0` with `from: null`; the run's init didn't pass `--from release-0-4-0=...`.
- release-0-4-0 plan.md T2 "deps: core-verify-kit T4 (`bin/agent-verify`) and T8 (`lib/verify/run.sh`), merged earlier the same night"; T3 deps "every core-config-trust, core-stamp-trust and core-verify-kit task (all merged by then)"; Critical path "T2 also waits on core-verify-kit's T4 and T8".
- campaign.md S3 exit criteria: "`tools/release-check.sh` passes on the stage branch" and MIGRATION "lists each key and function S1 to S3 added".
- core-verify-kit's tasks are all built on `ship/core-0-4-0-s3-core-verify-kit`; its wrap-up is partial (D-5 open, filed under T4).
**Options:**
  A. Start `ship/core-0-4-0-s3-release-0-4-0` from `ship/core-0-4-0-s3-core-verify-kit`: the release holds S3, and the user merges the two in order (or only the release branch, which contains both).
  B. Start it from main, as `from: null` reads: the release misses S3, T2 conflicts with core-verify-kit at merge, and T3/T4 describe and build the wrong tree.
  (C. defer: park release-0-4-0 for the check-in.)
**Recommendation:** A, because every dependency in the plan assumes it and the branch base is undone by a rebase. Confidence: high.
  What would change it: if the user meant 0.4.0 to ship without S3. If it turns out wrong: the morning report shows a stacked branch; rebasing the release commits onto main undoes it.
**Timeline impact:** A: none. B: a merge conflict and a re-cut in the morning. C: release-0-4-0 moves to a later run.
