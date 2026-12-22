READY — NEEDS ATTENTION: 52 "untested: file" lines in the change report (the core has no stack module; tests/run.sh ran all seven new test files, 399 of 399 pass); B-232's 20 dead exit-code checks in the locked r1 test (r2's file holds them correctly; fixing the locked file is the user's edit); B-236's backlog body to narrow at the check-in; 18 of 21 branch commits carry no Co-Authored-By trailer

# Evidence: core-0-9-0-metrics (campaign core-0-9-0, stage S5)

Branch `ship/core-0-9-0-s5-core-0-9-0-metrics`, HEAD 519b9b7 (docs only, on top of 68a0800, the last code commit) plus
this file, from `main` at 9b536ef (the merge-base). Spec: `docs/specs/core-0-9-0-metrics/requirements.md` (R1 to R19),
`design.md`, `plan.md`, `tasks.md` (T1 to T4), `decisions.md` (D-1 A, D-2 A, D-3 A, all decided at the 2026-12-21
check-in; `kit-status decision list core-0-9-0-metrics --open`: no decisions here).

`kit-status core-0-9-0-metrics --line`, read before this evidence was recorded:

```
core-0-9-0-metrics: tasks in progress · 4/4 tasks · M1 2026-12-21 no estimate · next: agent — /overstreet core-0-9-0-metrics (integrate, then review)
```

Affected code: `bin/kit-metrics`, `bin/kit-status`, `lib/metrics/history.sh`, `lib/metrics/report.jq`,
`lib/status/estimate.jq`, `lib/status/estimate.sh` (new or changed), plus `AGENTS.md` (the two `--help` ranges),
`README.md`, `docs/specs/backlog.md` and the release notes. Seven new test files and 41 new fixture files under
`tests/fixtures/metrics/`. No hook, guard, Hawthorne or Moab script, agent or skill source, mock or adapter key changed.

## Needs attention

From `agent-verify diff` on 519b9b7 (`.agent/change-report.md`, "Change report: RISK", 58 changed files): all 52 lines
are `untested: file …`, and nothing else is listed (no migration, auth path, dependency change or deleted test):
- the six code files above (`bin/kit-metrics`, `bin/kit-status`, `lib/metrics/history.sh`, `lib/metrics/report.jq`,
  `lib/status/estimate.jq`, `lib/status/estimate.sh`);
- 39 fixture files under `tests/fixtures/metrics/{estimate,history,report}/` (the two `decisions-*.md` fixtures aren't
  listed);
- the seven new test files.

**Why these are expected, and what does test them.** The core has no stack module (`full-warnings.txt`: "no stack module
checks this repo: nothing was typechecked, linted or tested"), so `agent-verify` can't attribute a test to a shell or jq
file and marks every added file untested. The core's tests run through `tests/run.sh`, a step of the same `full` run,
which ran all seven new test files (counts below) and shellcheck on 487 files. Every code file is exercised by them
through `bin/kit-metrics` and `bin/kit-status` called by path on scratch copies of both mock kits.

Other items for the user:
1. **B-232, a locked test that can't fail.** `tests/test-metrics-review-r1-0-9-0.sh` calls `code "<name>" "$rc" <want>`
   20 times, which `tests/lib.sh` reads as `code <name> <want>`, so those checks compare `$rc` with itself. The file is
   locked (committed on this branch). `tests/test-metrics-review-r2-0-9-0.sh` (section C) holds the same 20 checks written
   correctly, so the behaviour is tested. Three locked tests on main share the pattern. Correcting the locked files, and
   making `code` refuse a third argument, are the user's edits at a check-in.
2. **B-236's body is stale on one point.** It still lists "the estimate when every run file is corrupt" as having no
   direct case. Since 68a0800, `tests/test-metrics-review-r4-0-9-0.sh` covers it and the estimate names `runs`. A run
   can't edit a backlog body (`kit-status backlog set` changes status and target only), so narrowing it is for the
   check-in (release-notes.md's last line, and the review's Backlog section, say the same).
3. **Commit trailers.** Only the three `test(T*)` commits carry the Co-Authored-By trailer; the other 18 (feat, fix,
   docs and merge commits) don't. Two of these come from the guard event below (multi-line `git commit -m` refused).
   The commits are local; rewriting them is the user's call.
4. **Not exercised from PATH.** `kit-metrics` and `kit-status` on PATH are the installed 0.8.3 tonight (plan.md "Needs
   attention" 7), so the new verbs ran only through the tests, by path. Their first real use is after 0.9.0 is installed.

## Verification

| head | what | result |
|---|---|---|
| 68a0800 (last code commit) | `agent-verify full` (lead) | `VERIFY full: PASS (7 steps; untested: 52 files)` |
| 68a0800 | `full-01-extra-tests-run-sh.log` | `# tests 399`, `# pass 399`, `# fail 0`; `ok - shellcheck (487 files)` |
| 519b9b7 | `bash tests/test-clean.sh` (rerun by the verifier) | `# tests 3`, `# pass 3`, `# fail 0` |
| 519b9b7 | `bash tests/test-release-files.sh` (rerun by the verifier) | `# tests 44`, `# pass 44`, `# fail 0` |
| 519b9b7 | `agent-verify diff` | `.agent/change-report.md`: RISK, 52 `untested: file` lines (above) |

`.agent/logs/full-result.json`: verdict `pass`, no findings; all seven steps `ok` (tests/run.sh, test evidence in test
output, rule packs exist, semgrep new findings, gitleaks works, secret scan of branch commits, risky values in added
lines). The one warning is the stack-module line quoted above. No scanner was skipped.

Between 68a0800 and 519b9b7 only `docs/specs/core-0-9-0-metrics/release-notes.md` changed (`git show --stat HEAD`: 1
file, 4 insertions, 2 deletions). `kit-status --check` reports the last passing `agent-verify` "on this exact tree".

The seven new test files in that run:

| file | tests |
|---|---|
| `tests/test-metrics-history-0-9-0.sh` | 65 |
| `tests/test-metrics-report-0-9-0.sh` | 241 |
| `tests/test-status-estimate-0-9-0.sh` | 233 |
| `tests/test-metrics-review-r1-0-9-0.sh` | 52 |
| `tests/test-metrics-review-r2-0-9-0.sh` | 58 |
| `tests/test-metrics-review-r3-0-9-0.sh` | 11 |
| `tests/test-metrics-review-r4-0-9-0.sh` | 16 |

The locked tests R11, R18 and R19 rest on passed unchanged in the same run: `tests/test-metrics.sh` (75),
`tests/test-metrics-workspace.sh` (41), `tests/test-release-files.sh` (44), `tests/test-status-all.sh` (101),
`tests/test-plan-pins-flag.sh` (97).

**e2e: none.** plan.md "Needs attention" 4: "This spec adds two read-only CLI verbs and changes no user journey; the new
tests drive the real `kit-metrics` and `kit-status` on scratch copies of both mocks." No e2e was run tonight.
**Formal: none.** Nothing under `formal/` models this area.

**Mutation score:** no tool-computed score. The r6 review ran the 16 checks of the r4 test against HEAD and nine
`estimate.jq` mutants: every mutant but one failed at least one check. The surviving mutant drops a defensive filter
(estimate.jq:41) that no end-to-end input can reach; the review exercises it directly (`r6-repro-fixed-names.sh`).

## Locked-file check

```
git diff --name-only --diff-filter=M main...HEAD -- tests/
```

Run on 519b9b7: empty output, exit 0. Every change under `tests/` is an add (48 files: 7 test files and 41 fixtures). No
locked test, fixture, render sum, pinned source or mock changed (release-notes.md, "R19").

## Tasks and tests

| task | code | tests |
|---|---|---|
| T1 (R1-R6) | 473a19e | cc70790 `test-metrics-history-0-9-0.sh` |
| T2 (R7-R11, R18) | 37c61bc | ea0bab7 `test-metrics-report-0-9-0.sh` |
| T3 (R12-R18) | 979fbd1 | fe4538a `test-status-estimate-0-9-0.sh` |
| T4 (R19) | 8d3289f (release notes) | the whole `tests/run.sh` |
| r1 fixes (findings 1-11) | cff869c | `test-metrics-review-r1-0-9-0.sh` |
| r2 fixes (A-E) | 4c91a3f | `test-metrics-review-r2-0-9-0.sh` |
| r3 fixes (G, H) | e78e535 | `test-metrics-review-r3-0-9-0.sh` |
| r4 docs (K) | 81ad495 | docs only |
| r5 fix (L) | 2fd39d5 | `test-metrics-review-r4-0-9-0.sh` |

The four tasks are done (`--check`: "done but unticked in tasks.md: T1 T2 T3 T4", a note, normal for pipeline tasks).

## Requirements to tests

Read from the seven files' headers and section labels.

| req | what | tests |
|---|---|---|
| R1 | which run files and transcript directories are read | history (on both mocks) |
| R2 [PROPERTY] | only numbers, model ids, timestamps and event types reach output | history (markers in every text field); report (R2 end to end, text-kept patterns); r1 finding 6 (session ids never printed); r2 D (patterns refuse a trailing newline); r4 L (only the four fixed source names print) |
| R3 [PROPERTY] | no read value reaches arithmetic, `eval` or a subscript | history (hostile values in each numeric field count as skipped, the rest still read) |
| R4 | skip and count; unrecognised source; exit 3 | history (corrupt and missing sources); report (`## Unreadable`, exit 3); r1 findings 1, 4, 5, 9; r2 C (exit 3 for an unreadable-only stream); r4 L (all-corrupt estimate names `runs`) |
| R5 | a session counts once, by its last result event | history; report (the in-run transcript isn't counted again); r1 finding 6; r2 A; r3 G (lookup by object key) |
| R6 | transcripts selected by fixed-string match first | history (a 5 MB line isn't parsed; escaped cost-state text isn't selected) |
| R7 | the six sections, in order, with `--since` | report (exact `## ` lines, per-cell expected values, `--since 2026-11-10`); r1 finding 2 (size and parked kind normalised); r2 B |
| R8 | `--json`, one object, same numbers | report (keys exactly the six; every markdown number in its key) |
| R9 | empty section says so, exit 0 | report (`no Hawthorne runs yet`) |
| R10 | bad `--since`, flag or argument exit 2 with empty stdout; exit 1 outside a kit repo | report; r2 C |
| R11 | `log` and `show` unchanged | locked `tests/test-metrics.sh` (75) and `tests/test-metrics-workspace.sh` (41), unchanged and passing; no new file tests it directly |
| R12 | tasks left from status file, plan.md or tasks.md; `--budget` | estimate (source named; budget parser against `hw_seconds`); r1 findings 7, 10 |
| R13 | ranges per mode | estimate (fixture with hand-computed ranges; scaled L; attended "not estimated"); r1 finding 3; r2 E; r3 H |
| R14 [PROPERTY] | basis line; "too little history" with counts and thresholds | estimate (at least 100 generated histories over both mocks, fixed seed); r4 L |
| R15 | recommendation rules 1 to 4 | estimate (`--budget 14h40m`, `14h39m`, `4h`; rule 1 `/decide <slug>`) |
| R16 | no spec exits 2; nothing left exits 0 | estimate; r1 finding 8 |
| R17 | `--json`; `KIT_STATUS_NOW` | estimate; r1 finding 8 |
| R18 | `--help` lists the verbs; AGENTS.md ranges | report (`kit-metrics --help`, `3,16`); estimate (`kit-status --help`, `2,44`); locked `test-metrics.sh`, `test-release-files.sh`, `test-status-all.sh` |
| R19 | every locked test passes unchanged on both mocks; no adapter key | the whole `tests/run.sh` (399 of 399) and the locked-file check above |

Untested defaults (release-notes.md Known limits, B-236): the pooled per-point fallback when M has no history either, and
an empty session id in the r3 test, have no direct case.

## Review

`.agent/review/ship/core-0-9-0-s5-core-0-9-0-metrics.md`, line 1 `approve` (round r6, on 68a0800), with its JSON twin
(`verdict: approve`; second opinion: Codex `run`, "no demonstrable bugs"). Repros in
`.agent/review/ship/core-0-9-0-s5-core-0-9-0-metrics-repros/`. No open `- [confirmed]` finding: the r6 file's findings
are all `[dropped]`, with reasons.

| round | scope | confirmed | outcome |
|---|---|---|---|
| r1 | T1-T4 | 11 (findings 1-11) | fixed in cff869c, with the r1 test |
| r2 | r1's fixes | 5 (A-E) | fixed in 4c91a3f, with the r2 test (C also rewrites r1's dead exit-code checks) |
| r3 | r2's fixes | 2 (G, H) | fixed in e78e535, with the r3 test; G took a 10-stream report from 36.2 s to 7.5 s |
| r4 | r3's fixes | 1 (K, a docs line) | fixed in 81ad495 |
| r5 | docs | 1 (L) | fixed in 2fd39d5, with the r4 test |
| r6 | L's fix | none | approve |

Codex ran on every code round (r1 to r4 and r6); r5 was a docs-only round. The r6 review asked the lead to confirm that
`tests/test-metrics-review-r4-0-9-0.sh` ran under `run.sh`: it did, `ok - tests/test-metrics-review-r4-0-9-0.sh (tests 16)`.

## Known limits (release-notes.md)

- Attended wall time isn't estimated; attended work isn't measured per task.
- History is this repo's only (D-3 A). The fallback to other repos on the machine is in the backlog.
- Transcript directories are matched by Claude Code's path encoding. A renamed or moved checkout loses its attended
  history, which shows as fewer attended sessions, never another repo's.
- Codex sessions aren't read.
- `review_minutes` and `escaped_defects` stay unfilled by anything but the user; the report shows `not recorded`.
- The estimate isn't wired into the planner or `/hawthorne prep` (IB-8); it is a command to run.
- Untested default: the pooled per-point fallback when M has no history either.
- The verbs run by path until the user installs 0.9.0.

Open after the review, filed tonight in `docs/specs/backlog.md`:
- B-232: dead exit-code checks in the locked r1 test and three locked tests on main.
- B-233: in a partly-timed run, an untimed done task counts as 0 minutes, biasing the time ranges high.
- B-234: an unreadable `.agent/hawthorne` or transcript directory reads as empty, not unreadable.
- B-235: a live run's stream with no events yet makes `streams` "not recognised" (exit 3) when it is the only stream.
- B-236: the pooled per-point fallback and an empty session id have no direct case (its body still lists the all-corrupt
  estimate, now tested: narrow it at the check-in).

## Guard events

None parked a task. Each time the work went on by a route the rules allow:
1. In T3, a test-writer's ad-hoc smoke command naming a `.kit/` path was refused by the shell guard. The test builds its
   repos with the file tools instead.
2. In fix round r1, an implementer's python heredoc editing its own new test file was refused for the same reason. The
   edit was finished with the Edit tool in a fresh agent, as AGENTS.md and the S3 journal say.
3. Two implementers' multi-line `git commit -m` was refused. Their commits used single-line messages without the
   Co-Authored-By trailer (Needs attention 3).

## What could go wrong after merge

Both verbs are read-only and new; `kit-metrics log`/`show` and the forecast are untouched, and the locked tests that pin
them pass unchanged. The likeliest failures are on real data the synthetic fixtures don't have: a run file, stream or
transcript shape the readers don't recognise (shown under `## Unreadable`, or exit 3 for a source with nothing
readable, as B-235 describes for a live run's first minutes), a moved checkout losing its attended history, or estimate
ranges skewed by partly-timed runs (B-233). Each shows in the output itself (an Unreadable count, a "not recognised"
line, a basis line with fewer tasks or nights than expected), not as a crash or a write. A wrong estimate would be
noticed when a night's real time and cost fall outside its range. Nothing reads these verbs' output yet (not wired into
the planner or prep), so rollback is a plain revert of the stage's merge; no data, state file or adapter key needs undoing.

## Morning actions for the user

The Hawthorne report gives the commands; this is what to do:
1. Read this evidence and the r6 review; decide whether to merge `ship/core-0-9-0-s5-core-0-9-0-metrics` into main
   (push, PR and merge are the user's), then record the merge with `kit-status mark`.
2. Narrow B-236's backlog body at the check-in (re-file a narrower entry and set B-236 merged into it, or note it there).
3. Decide on B-232's locked edits: correct the 20 dead checks in `tests/test-metrics-review-r1-0-9-0.sh` and the three
   locked tests on main, and whether `tests/lib.sh`'s `code` should refuse a third argument.
4. Decide whether the 18 commits without the Co-Authored-By trailer need it before the merge (it means rewriting local
   history).
5. After 0.9.0 is released (S9) and installed, try `kit-metrics report` and `kit-status estimate <slug>` from PATH on this
   repo's real history, and check the Unreadable section.
6. No migration, deploy, env var or hosted database step applies.
