fix-needed

# Review: ship/core-0-8-0-s3-core-0-8-0-ratchet (core-0-8-0-ratchet, R1-R15)

Base: `100325750d721bf64f95393c97cefc34511abeee` (main at the stage's start; `git merge-base main HEAD` is the same
commit). Reviewer: Claude (reviewer agent), with a Codex second opinion (`codex review --base <base>`, run; five
findings, all five reproduced and kept below, one of them also found by Claude). Unattended Hawthorne run: nothing here
asks the user. Reviewed against requirements.md R1-R15, design.md §1-§10, plan.md ("Needs attention" 1-16, the
locked-file pre-scan) and decisions.md (D-1 A, D-2 A).

## Change report (`agent-verify diff`, RISK, 12 files)

- Needs attention: `ADAPTER.md` (adapter risk path). R15 explains it: the `counts` verb row, the "Lint ratchet"
  paragraph, `ratchet` in the `AV_MODE` row and the core mode list. No dependency changes, no deleted tests.
- "untested: 10 files" is the core's own accounting (no stack module maps `lib/` or `bin/` to tests); the repo's test
  step, `tests/run.sh`, ran in `full`'s log `full-01-extra-tests-run-sh.log`: 325 tests, 0 failed, and every new test
  file ran (`test-verify-ratchet-0-8-0.sh` 323, `test-verify-ratchet-counts-0-8-0.sh` 208,
  `test-verify-ratchet-mode-0-8-0.sh` 103). shellcheck: 410 files clean.

## What was checked and holds

- Step hook (plan.md T4 "high"): the baseline is read only by `git show <merge-base>:<path>` into memory
  (`ratchet.sh:35-38`); a malformed or duplicate row empties both tables (`:58-61`); a `counts` exit other than 0, or
  any line that isn't `<file>\t<positive count>` once per file, returns the step's own status (`:83-97`); the
  comparison is per file with a missing row as 0 (`:99-103`); exit 0 and 127 return before any count (`:79-80`), so
  `may-be-missing` behaves as on 0.7.0; no `fail_now`, `av_stack_fail` or `exit` in the step; the baseline is loaded in
  `av_run_module` before `av_run_plan` (`stacks.sh:153-155`), so `-v`'s subshell only reads it; in a workspace each
  repo's `ROOT` and merge-base are its own; `av_ws_root_plan` calls `av_run_plan` with no module, so a plan-root step
  is never held.
- R13: with no baseline, the step is the plain `run_in` command; the run-against-run comparison in
  `test-verify-ratchet-0-8-0.sh` passes on both mocks, and every locked test passes.
- `--accept`: refused at `bin/agent-verify:113-115`, after the argument loop and before `lib/common.sh`, the config,
  the log directory or any module call; `av_ratchet_accept` writes nothing when a call failed and writes each repo's
  own `RAT_REPO_ROWS`.
- Locked constraints: the help header is still exactly `sed -n 3,20p` (`bin/agent-verify:3-20`); no tool name from
  plan.md "Needs attention" 4 in `bin/agent-verify` or `lib/verify/*.sh` (grep, exit 1); `ratchet.sh` sources cleanly
  under `set -u` with only `MODE`, `LOGDIR` and `ROOT` set (ran it: 12 functions defined, no error).

## Findings

Repro scripts are in `.agent/tmp/review-ratchet/` (untracked). Each sources `tests/lib.sh` for its throwaway `HOME`
and `$WORK`, builds synthetic repos there and removes them. Run each with `bash <path>`.

- [confirmed] HIGH — `lib/stacks/js.sh:257-260` (`js_counts_lint`) and `:274-277` (`js_counts_typecheck`), R2, R3, R8
  and design §7. The js lint step is `npm run lint`, which also runs the package's `prelint` and `postlint` scripts;
  `counts` runs eslint alone. A `postlint` that fails (design §7's own example, `prettier --check .`) fails the step,
  eslint counts 0, and the step is held: WARN, `VERIFY fast: PASS`, stamp written. The same applies to
  `pretypecheck`/`posttypecheck` around a typecheck script. Design §7 promises a prettier failure "is never hidden";
  here it is.
  Repro: `.agent/tmp/review-ratchet/repro-1-npm-postlint.sh` (real npm 11, stub eslint and prettier in
  `node_modules/.bin`, baseline `js lint . src/app.js 1`). Output: `npm run lint exit: 1`, then `▶ lint (repo) WARN`,
  `! js lint .: held by the ratchet, 0 findings, baseline 1`, `VERIFY fast: PASS`, exit 0, with the prettier failure
  in the step's log.
  Fix: in `js_counts`, answer 3 when the package has a `pre<script>` or `post<script>` for the script the step runs
  (lint, or the typecheck script `first_script` picks). As defence in depth in `av_ratchet_step`, never hold a failed
  step whose counts total 0 (a failing eslint, tsc or ruff run always has a finding, so 0 means the count doesn't
  explain the failure). Add to ADAPTER.md's `counts` row that a module answers 3 unless every way the step can fail
  shows up in its count. Source: Claude and Codex (Codex P1).

- [confirmed] MEDIUM — `lib/stacks/js.sh:250-254` (`js_counts_words`), R2 and R8. The script check refuses `$(` but
  not `$` alone, and `read -ra` keeps the word as typed, so a parameter expansion runs expanded in the step and literal
  in the count. With `eslint --no-error-on-unmatched-pattern ${LINT_DIR:-src}`, the step lints `src` (2 findings,
  baseline 1, so it should fail), while the count lints the literal pattern, matches nothing and prints `[]`: held.
  Repro: `.agent/tmp/review-ratchet/repro-2-shell-expansion.sh` (real npm; the eslint stub models eslint's answer to
  an unmatched pattern under that flag). Output: `▶ lint (repo) WARN`, `held by the ratchet, 0 findings, baseline 1`,
  `VERIFY fast: PASS`; eslint's argument log shows `--no-error-on-unmatched-pattern src`, then
  `--no-error-on-unmatched-pattern ${LINT_DIR:-src} --format json`.
  Fix: add `$` (and `~`, `*`, `?`, `[`, `{` if exact equivalence is wanted) to the refused characters, so `counts`
  answers 3. That only fails more steps, never fewer. Source: Codex (P2).

- [confirmed] MEDIUM — `lib/verify/ratchet.sh:132` (`av_ratchet_attention`), R12. `repos=$(kc_repos "$root") ||
  return 0` drops the whole list when `kc_repos` returns its last glob test's status (1 when the last
  `WORKSPACE_REPOS` match isn't a repo). `lib/verify/workspace.sh:80-81` documents that trap (review S3 F2). So `full`
  silently omits every repo's `lint baseline` line in such a workspace.
  Repro: `.agent/tmp/review-ratchet/repro-5-ws-attention.sh` (the workspace mock's kit; `src/pkga` raises its
  baseline on its branch). Control run: `src/pkga: lint baseline: .wskit/lint-baseline.tsv`, then `VERIFY full:
  PASS`. With a plain directory `src/zz-notes` added: only `VERIFY full: PASS`.
  Fix: read the list as `av_ws_each` does: `repos=$(kc_repos "$root") || true`, then go on (each repo's own git
  calls still fail closed in `av_ratchet_changed`). Add a workspace case with a trailing non-repo match. Source: Codex
  (P2).

- [confirmed] LOW — `lib/verify/ratchet.sh:188` and `:195` (`av_ratchet_module`), R9 and R10. The ratchet mode checks
  counts with `^[0-9]{1,9}$`, not the step's `^[1-9][0-9]{0,8}$` (`:92`). A module printing `010` gets a row `010`
  in `current.tsv` and in `RAT_REPO_ROWS`, which `--accept` writes; the loader then rejects the whole baseline. `08`
  hits a bash octal error at `:195` and the row is dropped silently. The core's own modules never print a leading
  zero; a kit's module can.
  Repro: `.agent/tmp/review-ratchet/repro-4-leading-zeros.sh`. Output: `ratchet.sh: line 195: ((: 08: value too
  great for base`, `current.tsv` holds `z lint . src/a.js 010`, and with that row committed as the baseline, `fast`
  warns `count '010' isn't a positive integer; ignored`.
  Fix: use the step's regex in `av_ratchet_module` and report any other line as a failed call (`bad output`), so
  `--accept` writes nothing. Source: Codex (P2).

- [confirmed] LOW — `lib/stacks/js.sh:295` (`js_counts_typecheck`), R1. The path rewrite strips the root and then
  prefixes the package dir. So a diagnostic tsc prints relative to the package (`../lib/src/x.ts`) becomes
  `packages/app/../lib/src/x.ts`, and an absolute one under the repo becomes `packages/app/packages/lib/src/y.ts`.
  Neither is the root-relative path R1 asks for. The keys are stable between `fast` and `ratchet`, so nothing is held
  wrongly, but the report and the baseline name files that don't exist.
  Repro: `.agent/tmp/review-ratchet/repro-3-tsc-paths.sh` (calls `js.sh counts typecheck packages/app` directly,
  with a stub tsc). Output: `packages/app/../lib/src/x.ts 1`, `packages/app/packages/lib/src/y.ts 1`,
  `packages/app/src/a.ts 1`.
  Fix: prefix the package dir only to relative paths, then normalise `..` segments (for example with `realpath -m
  --relative-to="$ROOT"` on the joined path) before grouping. `$ROOT` and `$phys` also go unescaped into a sed regex
  there. Source: Codex (P2).

- [confirmed] LOW — `docs/specs/core-0-8-0-ratchet/release-notes.md:21`, R15. The release notes say `--accept`
  "refuses inside Claude Code, as `audit --accept` does". `audit --accept` refuses nothing: `lib/verify/audit.sh:184`
  accepts with no environment or terminal check, and the only such check for a core mode is
  `bin/agent-verify:113`, for `ratchet`.
  Repro: the locked `tests/test-verify-audit.sh:659-661` runs `audit --accept` with stdin from `/dev/null` and asserts
  exit 0 (it passes in `full-01-extra-tests-run-sh.log`, "ok - tests/test-verify-audit.sh (tests 71)").
  Fix: say "as a kit `user` mode does (ADAPTER.md, Kit verify modes)", which is what R10 says. Source: Claude.

## Dropped

- [dropped] The `ratchet` dispatch before the `ENABLED` check (`bin/agent-verify:169`). Nothing real is lost: that
  block only prints the "isn't kit-enabled" note, `paths` and `audit` are dispatched in the same place, and
  release-notes.md lists the skipped note as a known limit. `--accept` in a repo without the config directory already
  refuses (`ratchet.sh:244-247`).
- [dropped] `BASE_BRANCH` from the environment moves the merge-base (`cfg_get` lets the environment win), so
  `BASE_BRANCH=<the branch> agent-verify fast` would read the branch's own baseline. This was already possible before
  this branch: the same variable already narrows what `fast` checks (committed changes drop out). So the branch adds
  no new way past the Stop gate. Out of scope here; backlog follow-up: decide whether a run with a guard key from the
  environment (`AV_GUARD_INHERITED`) should still write a trusted stamp.
- [dropped] Codex's glob half of its P2 (`eslint src/*.js`): eslint expands the literal pattern itself, so the count
  lints the same files; no wrong hold was shown. The expansion half is kept above.
- [dropped] A step killed by a signal (exit 128 or more) is counted like any failure and could be held. No separate
  repro: it is the same class as the HIGH finding (a failure the count doesn't see), and its suggested driver
  defence (never hold at total 0) covers part of it. Backlog follow-up: consider not holding a step whose exit is
  outside 1-2.
- [dropped] `--accept` across several repos isn't atomic: a failed `mv` in a later repo leaves earlier repos written
  (`ratchet.sh:249-260`). Not reproduced (needs an unwritable directory partway through), and the result is a working
  tree the user reviews before committing.
- [dropped] A bad baseline warns once per `VERIFY_STACKS` module; already a known limit in release-notes.md, and the
  summary deduplicates it.
- [dropped] Whether pnpm runs `pre`/`post` scripts by default wasn't checked here. The HIGH finding's fix (answer 3
  when such a script exists, whatever the package manager) doesn't depend on it.

## Codex second opinion

Run: `codex review --base 100325750d721bf64f95393c97cefc34511abeee` (exit 0). A first attempt with `codex exec … <
/dev/null` failed at once ("failed to initialize in-process app-server client: Read-only file system"): the redirect
takes the command out of the sandbox exclusion. `codex review` reported one P1 and four P2s. All five were reproduced:
the P1 (npm lifecycle scripts) matches Claude's own HIGH finding, and the four P2s are the MEDIUM and LOW findings
above. The glob half of one P2 is dropped.
