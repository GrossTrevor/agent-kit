NOT READY: review finding 2 (confirmed, medium) is open: in a workspace at the default `SECOND_OPINION_CMD`, the per-repo second opinion has no `<repo>` to fill, and fixing it needs the user's locked edit or the user's acceptance as a known limit. Review line 1 is still `fix-needed`, and the fix round was not re-reviewed.

## Check-in, 2026-12-12 (the lead)

- Finding 2: the user accepted it as a 0.8.0 known limit (D-1 B, backlog B-102); core-0-8-0-lean adds the workspace
  guidance and a health warning. release-notes.md lists it.
- The fix round was re-reviewed (D-2 B): `review-r2.md`, `fix-needed`, four low findings, one a regression from the
  fix round. The user chose to merge now and fix them in core-0-8-0-lean before 0.8.0 ships (D-3 C); release-notes.md
  lists them as known limits.
- So the NOT READY line below is answered by the user's decisions, not by a fix on this branch.

# Evidence: core-0-8-0-review (campaign core-0-8-0, stage S4)

Branch `ship/core-0-8-0-s4-core-0-8-0-review`, HEAD 928aa53, base `main` (merge-base 3c2f562). Spec
`docs/specs/core-0-8-0-review/` (requirements.md R1-R18, design.md, plan.md, tasks.md, release-notes.md). Tasks
covered: T1 (the user's locked edits, by day), T2 (by day, c2227b5), T4, T6, T8, T10 and T11 by night, then the review
r1 fix round (36c0d40, 6e4bfdc, c55bf65). `kit-status` shows 7/7 tasks done. Affected: `bin/kit-info`,
`lib/adapter.sh`, `lib/result/` (new), `lib/verify/run.sh`, `lib/hawthorne/overlay.sh`, `agents/reviewer.md`,
`skills/decide/SKILL.md`, `skills/formal-model/SKILL.md`, ADAPTER.md, MIGRATION.md, AGENTS.md, tests.

Assembled by the verifier from the lead's verify runs on HEAD (the verifier didn't rerun `fast`, `full` or `e2e`). It
reran `tests/test-review-fixes-0-8-0.sh` (88 tests, 0 failed) and `tests/test-result-schema-0-8-0.sh` (0 failed) on
HEAD to confirm the mapping below.

## Verify

- `VERIFY full: PASS (7 steps; untested: 18 files)` on HEAD, after the fix round (logs from 21:16; HEAD committed
  20:56). `tests/run.sh` ran all 330 `tests/test-*.sh` files plus shellcheck (416 files): 331 tests, 0 failed. The new
  files: `test-review-keys-0-8-0.sh` (287), `test-result-schema-0-8-0.sh` (663), `test-verify-result-0-8-0.sh` (666),
  `test-hawthorne-second-opinion-0-8-0.sh` (174), `test-review-fixes-0-8-0.sh` (88); the locked files T1 edited:
  `test-pipeline-agents.sh` (430), `test-pipeline-skills.sh` (216), `test-pipeline.sh` (297). Test evidence was found
  in every test step. semgrep: no new findings; gitleaks: 14 commits, no leaks; risky values in added lines: none.
- Its one warning: `no stack module checks this repo: nothing was typechecked, linted or tested`. That is the core's
  usual state: `tests/run.sh` (`EXTRA_FULL_CMD`) is the test step.
- The `agent-verify` on PATH is the installed release, so the run above didn't write a `full-result.json` itself. The
  branch's writer is covered by `test-verify-result-0-8-0.sh` and `test-review-fixes-0-8-0.sh`, which call the
  branch's copy by path.
- Before the fix round, each task's verify line and `agent-verify fast` passed before it was marked done (T4: PASS,
  untested 10; T6: 13; T8: 15; T10: 17; T11: `full` PASS, untested 17).
- `agent-verify diff`: `Change report: RISK` (25 changed files; Needs attention: `ADAPTER.md`, `lib/adapter.sh`, both
  adapter risk paths). No dependency changes and no deleted tests.
- e2e: not applicable. `kit-info slots e2e` gives the kit's Playwright slot (UI journeys and HTTP endpoints). This
  spec changes only command-line tools and docs (plan.md Needs attention 17).
- formal: nothing under `formal/` is touched. Mutation score: not available (the core has no mutation step).
- The review's JSON twin (`.agent/review/ship/core-0-8-0-s4-core-0-8-0-review.json`) passes the branch's
  `kit-info result-check` (exit 0): verdict `fix-needed`, 12 findings, 7 confirmed.

## Needs attention

1. **review.md line 1 still reads `fix-needed`, and the fix round wasn't re-reviewed.** Findings 1 and 3-7 were fixed
   in one round, `fix(review-r1)` 6e4bfdc, with a case group each in `tests/test-review-fixes-0-8-0.sh` (36c0d40).
   AGENTS.md asks for a second review only when a fix round touches a guard, a hook or the installer. This one touched
   `lib/result/check.jq`, `lib/result/schema.json`, `bin/kit-info`, `lib/verify/run.sh` and release-notes.md. For
   `kit-status --check`, line 1 means not approved.
2. **Finding 2 is open, and it's the user's call.** In a multi-repo workspace at the default keys, the rendered
   reviewer says to run the second opinion "once per changed repo, with that repo's path as `<repo>`". But the
   default `codex review --base <base>` holds no `<repo>`, and the same step forbids `cd … &&`, so each per-repo run is
   the same command from the same directory. R5's text is rendered and tested, but its purpose (C-27) isn't met at
   the defaults. Fixing it needs the pinned `agents/reviewer.md` text, the locked render sums
   (`tests/fixtures/render-0.4.0.sha256`) or the R1/R2 default to change, and only the user can make those edits, at
   a check-in. It's in neither release-notes.md's Known limits nor the backlog: B-6 is the C-27 row itself, not this
   follow-up. Repro: `.agent/review/ship/core-0-8-0-s4-core-0-8-0-review-repro/r5-workspace-repo-placeholder.sh`.
3. **`ADAPTER.md` and `lib/adapter.sh`** (adapter risk paths): three keys added to `KA_KEYS` with their defaults; the
   three rows and the "Results" section in ADAPTER.md (R1, R17). Additions only.
4. **"untested: file" ×18** is the core's usual accounting: no stack module maps `lib/`, `bin/` or `tests/` files to
   tests, so every changed file is listed (6 product files, 4 fixtures/mock files, 8 test files). `tests/run.sh` is
   the test step and ran every file above. Each changed product file has a new test file.
5. **Locked edits on this branch are the user's T1** (design §9): the two kit-info fixtures, the render sums, one
   `ADDED_080` line in each of the three `tests/test-pipeline*.sh`, and the pinned reviewer, /decide and /formal-model
   text. Must-not-change paths are untouched: `git diff --name-only main...HEAD` shows nothing under `hooks/`, `rules/`
   or `lib/install/`, and no change to `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/policy.sh`,
   `tools/kit-install.sh` or `templates/settings.json`.

## Requirements to tests

| req | covered by |
|---|---|
| R1 | `test-kit-info.sh` (locked): every key and its default from `kit-info-defaults.tsv`, every key read from `kit-info-full.tsv` (the three lines T1 added); `test-pipeline*.sh` `ADDED_080`; the web mock's three values, used by `test-review-keys` R2 and `test-hawthorne-second-opinion`. **The ADAPTER.md rows and MIGRATION.md's "New adapter keys" rows are checked by reading only** (present: ADAPTER.md's agent-template table, MIGRATION.md:137-139) |
| R2 | review-keys R2 (both mocks): the reviewer's `codex review --base <base>`, `Codex second opinion: NOT RUN`, step 5 and description, REVIEW.md and uncommitted prompts; /decide and /formal-model `codex exec "<prompt>"` with their prompts; keys left out and keys set to their defaults render byte for byte what the committed adapter renders. `test-pipeline-agents.sh:280-281` (locked) passes |
| R3 | review-keys `[PROPERTY]`: 200 seeded cases, half on each mock: no `codex` in any case, and each render is the default render with the configured name and commands in Codex's places |
| R4 | review-keys R4: CMD empty (NONE line, no command or name, no NOT RUN, no REVIEW.md run, one step 5, description without a second opinion); CMD empty with the kit's own ASK_CMD; ASK_CMD empty (/decide's "no second opinion" line, no /formal-model audit line, no prompt-taking run in the reviewer, committed-work command kept); both empty |
| R5 | review-keys R5: the once-per-repo line is in the workspace mock's reviewer only, once, in step 5, and absent when CMD is empty. Text only: at the defaults the command has no `<repo>` (open finding 2) |
| R6 | review-keys R6: each bad value gives exactly one `FAIL adapter SECOND_OPINION_…` line naming the key, exit 1, and otherwise the valid output line for line; the defaults, both mocks as committed, all three empty and the allowed placeholders print no such line and exit 0 |
| R7 | second-opinion R7 (both mocks): both refused (a REFUSED row per key with hw_forbidden's reason, counted in "refused or denied", `dry-run.tsv` refused rows, the NOT RUN sentence naming the name, once, after the summary; the rest equals the control); only ASK_CMD refused; placeholders filled before the check (`<base>` as the run's base, `<repo>` as `.`, `<prompt>` as `x`) |
| R8 | second-opinion R8: the defaults, a quoted non-forbidden command and both empty give stdout, stderr and `dry-run.tsv` byte-identical to a control core with the loop a no-op; the overlay after a refused dry run equals the default one and passes `lint-overlay`; `test-contract-fold.sh` (locked `hawthorne-overlay-0.5.0.txt`) passes. **"No change to policy.sh, the guards, the gate, the overlay's rules, the kit hooks or the installer" is checked by the diff, not a test** (Needs attention 5) |
| R9 | result-schema R9: `result-schema` prints `lib/result/schema.json` byte for byte, exit 0, nothing on stderr, `$id` `agent-kit-result/1`, 2020-12 |
| R10 | result-schema R10: minimal and full review and verify documents exit 0 silently; each rule broken alone exits 1 with sorted `<path>: <reason>` lines; missing, directory, unreadable, bad JSON, no argument and two arguments exit 2; both mocks' adapters; a document over 200 KiB. Fix round: a file name starting with `-` checks the same; bare `Infinity`, `-Infinity` and `NaN` exit 2, and the same words inside strings pass (findings 6, 7) |
| R11 | result-schema `[PROPERTY]`: 200 seeded valid documents exit 0, and a one-rule mutation of each (missing required field, unknown field, enum, kind/verdict pair, type) exits 1 at the mutated path |
| R12 | result-schema R12: scratch cores whose schema adds `uniqueItems` or `format` exit 2 naming the keyword, on valid and invalid documents, with no problem line. Fix round: an unresolvable `$ref` (a typo, a remote URL, a pointer to a string) exits 2 naming it, and a resolving one still checks (finding 1) |
| R13 | verify-result R13 (both mocks): `fast` and `full`, passing and failing (a failing step, a failing scanner), a skip-list step, a not-installed step, nothing to check, and `audit` leave a result that `result-check` accepts, whose verdict, summary (no colours) and steps (label, kind, status, log, in order) match the printed run; `diff`, a `fail_now` diff, `paths` and a kit mode write none. Fix round: labels with a tab, newline, quote or backslash come back whole, and `result-check` accepts the file (finding 4). Fix round: the summary pattern compiles as ECMAScript with `u` (when node is on PATH) and in jq matches one line only (finding 5) |
| R14 | verify-result R14: a stale pass file is gone after a failing run; a run killed mid-step removed it before its first step ended and leaves none; `[PROPERTY]` 200 seeded pass/fail/kill sequences: a `pass` file exists only after a run that exited 0 |
| R15 | verify-result R15: for every R13 case, stdout, stderr and exit equal a control core's whose writer is a no-op; an unwritable result path gives exactly one `agent-verify: could not write` line and the same exit. Fix round: an unwritable steps file gives one such line, no result file and the same exit (finding 3). The locked `test-verify-exit.sh`, `test-verify-stacks.sh` and `test-verify-kit-modes.sh` pass. "Unchanged from 0.7.0" is tested against the control copy, not a 0.7.0 build |
| R16 | review-keys R16: every reviewer render holds step 7's `.json` sentence, `kind` `review` and `kit-info result-check`; `test-pipeline-agents.sh:277` (locked) still pins `approve`, `fix-needed`, `spec-question`, `- [confirmed]` and `- [dropped]`. Whether a reviewer really writes and checks the twin is checked by practice only: this branch's own review wrote one, and it passes |
| R17 | result-schema: `--help` lists `result-schema` and `result-check <file>`; `test-kit-info-notify-test.sh` (locked): AGENTS.md's kit-info range is the header (`3,39`). **The ADAPTER.md text (the keys, the placeholders, the allow and sandbox-exclusion note, the "Results" section) and release-notes.md are checked by reading only.** The release notes' "Test files" equals `git diff --name-only main...HEAD -- tests/` (12 files), checked after the fix round |
| R18 | `tests/run.sh` in `full`: every locked test passes on HEAD, with the keys at their defaults; the only locked edits are T1's (Needs attention 5) |

No requirement is uncovered. Text checked only by reading: R1 (ADAPTER.md and MIGRATION.md rows), R8 (must-not-change,
by diff), R17 (ADAPTER.md wording, release notes). R5 is covered as text, but finding 2 shows the text doesn't achieve
its purpose at the defaults.

## Review and fix round

Review r1 (Claude, plus Codex second opinion: `codex review --base main` with 5 findings and `codex exec` with 4, both
ran): `fix-needed`, 7 confirmed and 5 dropped. Copied verbatim to `docs/specs/core-0-8-0-review/review.md`, with its
JSON twin at `.agent/review/ship/core-0-8-0-s4-core-0-8-0-review.json`. One fix round: test 36c0d40, fix 6e4bfdc,
docs c55bf65, merged 928aa53.
- F1 MEDIUM, fixed: `lib/result/check.jq` accepted an unresolvable or non-local `$ref`. It now exits 2 naming it (R12).
- F2 MEDIUM, **not fixed**: the workspace per-repo second opinion has no `<repo>` at the default command (Needs
  attention 2). Needs the user's locked edit.
- F3 LOW, fixed: an unwritable steps file printed bash's own error per step and published `pass` with no steps. Now
  it prints one `could not write` line and writes no result.
- F4 LOW, fixed: a tab or newline in a step label split the TSV record. Steps are now recorded as JSON lines.
- F5 LOW, fixed: the summary pattern `\A[^\n]*\z` wasn't ECMAScript. It's now `^[^\n]*$`.
- F6 LOW, fixed: `result-check -review.json` read the name as a jq option. The document is now read by redirection.
- F7 LOW, fixed: bare `Infinity` and `NaN` were accepted. They now exit 2.

The fix round dropped the two matching lines from release-notes.md's Known limits ("No step has one today" and the
summary pattern).

## Known limits and follow-ups

From release-notes.md's Known limits:
- the second opinion gets no schema (`--output-schema` and `--json-schema` aren't passed);
- nothing reads the JSON results in 0.8.0;
- WORKFLOW-RULES and the ship skill still say Codex;
- `kit-info tools` doesn't check the second-opinion tool;
- the dry run checks only `hw_forbidden`, so a second opinion that only the kit's guard or the overlay rules would
  refuse gets no row;
- kit modes write no result file;
- a run that exits before `LOGDIR` exists leaves an earlier run's result in place;
- `mv -T` is GNU-only.

Plan.md Needs attention 18 names three of these for the backlog. Finding 2 isn't in the list yet (Needs attention 2).

## What the user must do

Nothing to deploy, migrate or configure. Before the PR:
1. Decide finding 2. Either make the locked edit at a check-in (reviewer text that runs each repo's second opinion
   from that repo's directory, or a workspace default that names `<repo>`), or accept it as a 0.8.0 known limit plus a
   backlog follow-up.
2. Optionally ask for a re-review of the fix round, so review.md's line 1 can become `approve`.
3. Then the Hawthorne morning report writes the steps: push the ship branch, open its PR into main, and
   `kit-status mark core-0-8-0-review pr-open`.

## What could go wrong after merge

Most of the change is additive and off by default. The keys default to the 0.7.0 Codex text, which the locked render
sums pin. The result file is new, and nothing reads it yet. The dry-run row appears only for a refused command.

The real risk is in `lib/verify/run.sh`, which every `agent-verify` mode sources. A writer bug that printed to stdout
or changed the exit status would change every kit's verify output and the Stop hook's stamp. R15's control-copy
comparison guards against that on both mocks. If it slipped through, kits would see an extra stderr line or a changed
`VERIFY` line after syncing 0.8.0. Rolling back means reverting the T8 and review-r1 commits in `lib/verify/run.sh`,
with no state to migrate.

A wrong `kit-info health` FAIL would block a kit whose adapter holds a stray `<placeholder>`. It shows at
`kit-info health`, and MIGRATION.md tells kits to fix the value.

Open decisions (`kit-status decision list core-0-8-0-review --open`): none filed. Finding 2's choice above is the
user's and should be filed as a brief or a backlog entry by the lead.
