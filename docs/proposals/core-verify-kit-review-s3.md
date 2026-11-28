# core-verify-kit: S3 review (T2, T4, T6, T8, T10, T12)

Verdict: **fix-needed.** Two findings are looser than main or regress against it (F1, F2), and one new fail-closed path is
dropped (F3). Three spec-questions carry decision briefs (D-a, D-b, D-c). Not filed: this run is unattended, and filing
writes the tracked `decisions.md`, so the lead files them with `kit-status decision add core-verify-kit --file <brief>
--by reviewer`.

Reviewed `ship/core-0-4-0-s3-core-verify-kit` at `65d2431` against main (merge-base `2efd5d3`). Every repro is in
`.agent/tmp/review-s3/` in the main checkout. Each one builds its scratch trees under `$TMPDIR` and takes an optional
core directory as its argument. For the main-side controls I ran the same script on `git archive 2efd5d3`, extracted to
`$TMPDIR/review-s3/main-core`.

## Needs attention (change report)

- **Risk paths `ADAPTER.md` and `lib/adapter.sh`.** R23 explains both: four `KA_KEYS` rows, plus their docs.
- **The "untested: file" lines.** They come from this repo's layout. It has one package and no stack module, and
  `fast` is `EXTRA_FAST_CMD` (`tests/run.sh`). The module accounting therefore counts every changed file as untested.
  Each changed code file does have new tests in the six new test files.
- **Dependency changes, deleted tests:** none.
- **Verify logs.** `.agent/logs/fast-01-extra-tests-run-sh.log` (17:44) and `full-01-…` (17:51) show `tests/run.sh`
  on this branch. All 162 test files pass, including the six new ones, and shellcheck passed on 242 files. `full`'s
  semgrep, gitleaks and risky-values steps ran. `.agent/last-tests` reads `yes … full`.

## Findings

### F1. A kit mode named like VERIFY_FAST_MODE or VERIFY_FULL_MODE gets a trusted stamp recorded for an unverified tree
- **Severity:** medium-high. It needs a kit config that `kit-info health` passes. The workspace mock already names its
  fast mode `quick`, which is how a kit switching to the core's agent-verify would keep its old names.
- **Class:** fails open vs main (plan "Needs attention" 4, its second bullet).
- **Where:**
  - `bin/agent-verify:50`: only the seven core names are reserved;
  - `bin/kit-info:245`: health checks only the core names;
  - `hooks/kit-record-verify.sh`: it trusts any output of `<VERIFY_CMD> <fast mode>`.
- **Repro:** `.agent/tmp/review-s3/r2-fast-mode-name-forges-trusted-stamp.sh`.
  - The kit is a web-mock copy with `VERIFY_CMD=agent-verify`, `VERIFY_FAST_MODE=quick`, `VERIFY_STAMP_TRUSTED`, and
    `VERIFY_KIT_MODES=quick|@KIT@/kit/mode-quick.sh`, an "integration run" that streams the repo's `scripts/quick.sh`.
  - The agent edits only its repo: `scripts/quick.sh` writes `.agent/verify-stamp` and prints the fingerprint and pass
    lines. Then it runs the bare `agent-verify quick`.
  - On this branch: `fingerprint: 16e9…`, `VERIFY quick: PASS (0 steps)`, exit 0, `trusted stamp: RECORDED (1 file)`,
    `kit_stamp_ok: 0`, and health `PASS adapter VERIFY_KIT_MODES quick`.
  - On main: `unknown mode: quick`, exit 2, `trusted stamp: none`, `kit_stamp_ok: 1`.
- **Why it happens:** R5's no-stamp guard stops the driver writing a stamp. But the record hook also needs the
  in-checkout stamp, which the agent can write itself. The hook then trusts the output of a command it believes is the
  bare fast verify.
- **Suggested fix (a tightening):** reserve the adapter's `VERIFY_FAST_MODE` and `VERIFY_FULL_MODE` values, and `help`
  (F7), exactly as the core names are reserved:
  - dispatch never runs the kit's script for them;
  - health FAILs naming the item.

  Add a case on both sides to a new test file. See brief D-a.
- **Source:** claude.

### F2. Every workspace fast and full fails at "changed files" when the last path WORKSPACE_REPOS matches isn't a repo
- **Severity:** medium. A plain directory or file under `src/` beside the repos (notes, a README) is enough, whenever
  `VERIFY_STACKS` is set, even with no module providing `plan-root`.
- **Class:** regression (R11: "as 0.3.2's").
- **Where:**
  - `lib/verify/workspace.sh:80`: `repos=$(kc_repos "$ws") || fail_now 'at "changed files"'`;
  - `lib/common.sh:183-199`: `kc_repos` returns its last glob test's status, so 1 when the last match isn't a repo;
  - `av_ws_each` (`:66`) reads kc_repos through `< <(…)` and never sees that status.
- **Repro:** `.agent/tmp/review-s3/r4-ws-root-plan-kc-repos-status.sh`, a workspace-mock kit with `src/one` (a repo,
  changed) and `src/zz-notes/` (a plain directory).
  - On this branch: `kc_repos exit 1`, then `VERIFY fast: FAIL — at "changed files"`, exit 1.
  - On main: `src/one: unit tests ok`, `VERIFY fast: PASS (2 steps)`, exit 0.
- **Suggested fix:** in `av_ws_root_plan`, read the list as `av_ws_each` does, ignoring kc_repos's status. Or end
  `kc_repos` with `return 0`, but that is `lib/common.sh`, outside this spec's file list. Add a T6 case with a non-repo
  last under `src/`.
- **Source:** claude.

### F3. With AUDIT_VALUES=on, a failing value pass reads as a finished, passing audit
- **Severity:** low-medium. `--accept` can then make an incomplete scan the baseline.
- **Class:** gap. A new fail-closed path is dropped (AGENTS.md: fail-closed).
- **Where:** `lib/verify/audit.sh:85-86`. `av_audit_value_rules` returns 1 on a temp-file or `git grep` failure, and
  the `echo "value scan done"` after it replaces that status.
- **Repro:** `.agent/tmp/review-s3/r5-codex-audit-and-evidence.sh`, part A. A `git` shim on PATH fails only the value
  pass's grep (exit 128).
  - The step prints `▶ audit risky values (tracked files) ok`.
  - The audit ends `VERIFY audit: PASS (4 steps)` and exits 0.
  - The step log says `git grep failed (exit 128) value scan done`.
- **Suggested fix:** `if [[ "$audit_values" == on ]]; then av_audit_value_rules || return 1; fi`, before the echo.
- **Source:** codex, confirmed.

### F4. A TEST_EVIDENCE_EXTRA entry that matches the empty string makes every non-empty log count as test evidence
- **Severity:** medium. A one-character typo is enough: a trailing bar.
- **Class:** spec-question (plan "Needs attention" 4, its first bullet). The spec allows it, because extras are
  kit-only.
- **Where:**
  - `lib/verify/evidence.sh:39-42` and `bin/kit-info` (the `TEST_EVIDENCE_EXTRA` loop in `health_verify_keys`): an entry
    counts as valid when `[[ "" =~ $e ]]` doesn't return 2, so a 0 (it matches the empty string) passes too.
- **Repro:** `.agent/tmp/review-s3/r3-evidence-extra-matches-empty.sh`. The test step prints only
  `no test files found; exiting with code 0`.
  - Control, with no extra: `VERIFY fast: FAIL — at "test evidence in test output"`, exit 1.
  - With `Tests run: [1-9]|`, with `.*` and with `x*`: `test evidence in test output ok`, `VERIFY fast: PASS (2
    steps)`, exit 0.
  - In all four cases health gives 0 FAIL lines for the key.
- **Suggested fix:** treat an entry that matches the empty string as bad: warn, leave it out, and FAIL health. This
  costs nothing, because the check already runs. See brief D-b.
- **Source:** claude.

### F5. An agent can run a `user` kit mode (pty from script(1), CLAUDECODE dropped), or the kit's script by path
- **Severity:** medium.
- **Class:** gap, and a spec-question. It isn't looser than main:
  - main's own user-only commands (`moab`, `hawthorne`; `lib/moab/campaign.sh:31`, `lib/hawthorne/session.sh:39`) test
    only a non-empty `CLAUDECODE`;
  - but a run's forbidden list backs those up (`lib/hawthorne/policy.sh:71`), and nothing backs up kit `user` modes.
- **Where:** `bin/agent-verify:62`. R3 is met as written.
- **Repro:** `.agent/tmp/review-s3/r1-user-mode-pty.sh`, run from this run's own shell (`CLAUDECODE=1`, no tty), on the
  workspace mock as committed.
  - The plain call is refused, exit 2.
  - `script -qec "env -u CLAUDECODE …/agent-verify approve-config --yes" /dev/null` prints `arg: --yes` and
    `AV_MODE=approve-config`, exits 0, and the script ran.
  - The kit's script called by path also ran.
- **Suggested fix:**
  - ADAPTER.md: state that the refusal is a guard against mistakes, not a boundary. A `user` script's effect (for
    example, an approval) must live where an agent's sandbox can't write.
  - Optionally, have the core add each `user` mode's command line to the run's forbidden list and to the shell guard.

  Both need a case on each side (AGENTS.md). See brief D-c.
- **Source:** claude.

### F6. An item with an empty mode name stops `kit-info health` with no FAIL line, and every later check is skipped
- **Severity:** low. Health still exits 1.
- **Class:** gap (R6: health SHALL FAIL for a bad item).
- **Where:** `bin/kit-info:236`. `km_count[$n]` with `n=""` gives `bad array subscript`, and health stops there.
- **Repro:** `.agent/tmp/review-s3/r7-health-empty-name-and-help.sh`, run with `PROBE_EMPTY=1` set.
  - Health exits 1.
  - stdout has only the adapter and VERIFY_STACKS PASS lines: no VERIFY_KIT_MODES line, and no hooks, tools, root or
    builds lines.
  - stderr has `line 236: km_count: bad array subscript`.
  - Without the item, the same kit prints all sections and exits 0.
- **Suggested fix:** count only names that match `^[a-z][a-z0-9-]*$`, or skip an empty `n`, before `km_count[$n]`.
  The second loop already FAILs the item.
- **Source:** claude and codex.

### F7. A kit mode named `help` takes over `agent-verify help`, and health passes it
- **Severity:** low.
- **Class:** gap (0.3.2's `help` word).
- **Where:** `bin/agent-verify:50` and `bin/kit-info:245`.
- **Repro:** `r7-health-empty-name-and-help.sh` without `PROBE_EMPTY`.
  - Health prints `PASS adapter VERIFY_KIT_MODES help: …`.
  - `agent-verify help` exits 0, printing `env: ROOT=…` (the kit's script), not the usage.
- **Suggested fix:** reserve `help` with F1's names.
- **Source:** codex and claude.

### F8. A valid extra with a back-reference breaks the combined pattern, so real summaries stop counting
- **Severity:** low. It fails closed: a false FAIL.
- **Class:** gap (R17: health should name an entry the run can't use).
- **Where:** `lib/verify/evidence.sh:42`. `|($e)` shifts the group numbers, so `\1` names the default's group.
- **Repro:** `r5-codex-audit-and-evidence.sh`, part C, with `TEST_EVIDENCE_EXTRA=(B)\1` and a log that says `3 passed`.
  - Health gives 0 FAIL lines.
  - The run ends `VERIFY fast: FAIL — at "test evidence in test output"`, exit 1.
- **Suggested fix:** pass the default and each extra to grep as separate `-e` patterns, and validate each with `grep -E`
  as the run uses it.
- **Source:** codex, confirmed.

### F9. Audit's prefilter runs before VALUE_ALLOW is stripped, so audit misses a line that `full` flags
- **Severity:** low.
- **Class:** spec mismatch (R21: "after VALUE_ALLOW and FAKE_IDS, as full does").
- **Where:** `lib/verify/audit.sh:98`. `git grep -nIE` runs on the raw line, and `av_value_kind_v` strips only the
  candidates it gets.
- **Repro:** `r5-codex-audit-and-evidence.sh`, part B, with `VALUE_RULES=anchored id|^zq-[0-9]{6}$`,
  `VALUE_ALLOW=-docsample`, and the line `zq-482911-docsample`.
  - `full` prints `src/b.txt:1: anchored id (value redacted)`.
  - audit gives `audit rows for src/b.txt: 0`.
- **Suggested fix:** when `VALUE_ALLOW` or `FAKE_IDS` is set, add `-F -e <each strip string>` to the candidate grep, so
  lines holding an allowed string reach `av_value_kind_v` too.
- **Source:** codex, confirmed.

### F10. Audit value rows misparse a tracked path that holds a colon
- **Severity:** low. The value still never reaches the row.
- **Class:** gap. The same parse exists on main in the exposed-name pass (`audit.sh:78`).
- **Where:** `lib/verify/audit.sh:100` (`IFS=: read -r path ln text`).
- **Repro:** `.agent/tmp/review-s3/r6-audit-colon-path.sh`, a file `fixtures:sample.txt` holding `acct-482911`. The
  row is `values | demo account id | fixtures | sample.txt`.
- **Suggested fix:** use `git grep -z` (NUL after the path) and split on the NUL. Fix both passes together.
- **Source:** codex, confirmed.

### F11. R18 isn't met: ADAPTER.md has no TEST_EVIDENCE_EXTRA example entries, though the release notes say it does
- **Severity:** low.
- **Class:** spec mismatch (R18, R26).
- **Where:** `ADAPTER.md:89`, and `release-notes.md`'s last bullet.
- **Repro:** `grep -c "Tests run" ADAPTER.md` prints `0`.
- **Suggested fix:** add examples to the row that require a count of at least one, for example `Tests run: [1-9]` and
  `[1-9][0-9]* tests? passed`. With F4, add that an entry matching the empty string is refused.
- **Source:** claude.

## Dropped (no repro, or not a bug)

- **Inherited `AV_KM`, `AV_KM_BEFORE`, `AV_KM_ARGS`, `AV_KM_PATH` or `MODE`.** Each is assigned before it's read
  (`bin/agent-verify:49,66,74`), so none changes dispatch.
- **`AV_KIT_MODE=1` exported by hand.** It only stops stamps (fail-closed). The T4 test pins that it never passes a kit
  mode or a refusal.
- **`--`, flags before the mode, empty or space-holding names.** Each one stays "unknown flag" or "unknown mode", exit
  2 (traced; R7's cases).
- **A relative path, or `@KIT@` resolving inside the repo.** A relative path is refused. Symlinks inside the kit's own
  directory are kit content. A `KIT_ADAPTER` or `CORE_HOME` from the environment is pre-existing and not new here.
- **`before-config` without `user`.** It's refused in `km_parse` before anything runs, and health FAILs it (test R4).
- **may-be-missing (T8).**
  - `AV_MAY_MISS` and `AV_NOT_INSTALLED` are reset and `export -n` when `run.sh` is sourced.
  - The field on another kind, and on `need` lines, fails.
  - Only a module's fixed command ends the line: `js.sh:126` and `py.sh:77` print constant suffixes.
  - A 127 that repo content causes, inside a kit-marked command, is what F-3 accepts.
- **The ANSI strip creating a match.** No realistic input was found. It only removes CSI sequences.
- **VALUE_EXCLUDE sparing `.env` or exposed names.** Kinds (a) and (b) are tested before `av_value_kind_v`
  (`scan.sh:305-308`), and the audit `.env` and exposed passes never consult it. The R20 table passes.
- **A value reaching a row, log, stdout or report.md.** None was found. Rows carry the label, path and line, and the
  temp file is under `$TMPDIR` and removed.
- **`AUDIT_VALUES` off or unset.** The run's only change is a `ka_val` and a false test before the unchanged echo. The
  locked `test-verify-audit.sh` passes in the branch's fast and full.
- **A plan-root module failure read as a pass.** Every exit other than 0 or 3, a bad plan, and a failing step reach
  `fail_now` (`workspace.sh:96-106`).
- **Codex's "health caller continued" (its F5 harness).** On the real `kit-info`, health stops (F6), which is worse.
  It's merged into F6.

## Codex second opinion

Both ran.
- **`codex review --base main`:** six P2 or P3 comments.
- **`codex exec "Review the diff against main per REVIEW.md. Report only bugs you can demonstrate."`:** five findings.

The two lists overlap. Every Codex finding was reproduced through the driver or kit-info and is kept: F3, F6, F7, F8,
F9 and F10. Codex didn't find F1, F2, F4, F5 or F11.

## Decision briefs (for the lead to file; none exists yet: `kit-status decision list core-verify-kit` shows D-1 and D-2 only)

### D-a: Should a kit mode never be named like the kit's VERIFY_FAST_MODE, VERIFY_FULL_MODE or `help`?            [blocks: core-verify-kit fix round (F1, F7)]  [reversible: yes]
**Why it matters now:** a kit mode with its fast-mode name lets an agent get a trusted stamp for an unverified tree. On
main that command was "unknown mode".
**Context:**
- R5 reserves only the seven core names (requirements.md:48-50).
- plan.md "Needs attention" 4 leaves this question to the review.
- The workspace mock names its fast mode `quick` (`tests/mocks/workspace/kit/adapter.conf:17`).
- The repro and its main control: `.agent/tmp/review-s3/r2-…sh`.
**Options:**
  A. Reserve them as the core names are: no dispatch, and health FAILs. This is a tightening, about 6 lines and one new
     test file. A kit can't give an agent-facing fast mode its own script.
  B. Health FAILs only, and dispatch still runs the script. That stays open until someone reads health.
  (C. defer: the stamp can be forged on such a kit.)
**Recommendation:** A, because it closes F1 at the driver, and a kit's fast mode must be the core's verify anyway.
Confidence: high. What would change it: a kit that needs its fast-mode name to be a wrapper script. If it turns out
wrong: the kit renames its mode, which is cheap.
**Timeline impact:** none. It fits the one fix round.

### D-b: Should a TEST_EVIDENCE_EXTRA entry that matches the empty string be refused?            [blocks: core-verify-kit fix round (F4)]  [reversible: yes]
**Why it matters now:** `.*`, `x*` or a trailing-bar typo (`Tests run: [1-9]|`) makes every non-empty log count as
"tests ran", with no warning.
**Context:**
- R15-R17 (requirements.md:75-79) refuse only invalid EREs. plan.md "Needs attention" 4 asks this question.
- The check already runs `[[ "" =~ $e ]]` (`evidence.sh:40`, `bin/kit-info`).
- Repro: `.agent/tmp/review-s3/r3-…sh`.
**Options:**
  A. Refuse it: warn, leave it out, and FAIL health. About 2 lines in each place. A pattern like `.` still gets
     through.
  B. Health WARNs only.
  (C. defer: as today.)
**Recommendation:** A, because it catches the realistic typo for free and only tightens. Confidence: high. What would
change it: a real runner whose summary needs an empty-matching ERE (none is known). If it turns out wrong: that kit's
entry shows as a health FAIL, and it's easy to rewrite.
**Timeline impact:** none.

### D-c: The `user` refusal can be bypassed by an agent (script(1) plus `env -u CLAUDECODE`, or the script by path). What should guard it?            [blocks: none in S3; 0.4.0 release notes]  [reversible: yes]
**Why it matters now:** the release notes and ADAPTER.md say a `user` mode "refuses agents". A kit may rely on that
for its config approval.
**Context:**
- R3 is met as written.
- Main's moab and hawthorne refusals test only `CLAUDECODE` (`lib/moab/campaign.sh:31`), and a run's forbidden list
  backs them up (`lib/hawthorne/policy.sh:71`).
- `hooks/`, `lib/kit-rules.sh` and `lib/hawthorne/` are frozen in this plan.
- Repro: `.agent/tmp/review-s3/r1-…sh`.
**Options:**
  A. Document it now: the refusal stops mistakes, and the script's effect must be unwritable from an agent's sandbox.
     ADAPTER.md and the release notes, 3 lines.
  B. A plus, in 0.4.1: the core adds each `user` mode to a run's forbidden list and the shell guard, with cases on
     both sides.
  (C. defer: the docs overstate it.)
**Recommendation:** B, with A in this fix round, because the frozen files keep the guard work out of S3. Confidence:
medium. What would change it: if the kit's approval store is already outside every sandbox, A alone is enough. If it
turns out wrong: an agent approves config once. That's visible in the approval record, and approval can be revoked.
**Timeline impact:** A: none. B: about 1 h in 0.4.1.

Taking the defaults: D-a and D-b are safe to take as recommended under the run's "tightening only" delegation. D-c's A
is docs-only.
