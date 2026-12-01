# core-0-6-2: the 0.6.2 patch release, fixes only

The v0.6.2 rows of `docs/specs/roadmap-1-0/` (roadmap R2: a patch release only fixes or tightens, and adds no adapter
key, function or command). Cutting the release is a separate small spec, release-0-6-2 (roadmap REL-0.6.2), as for
0.4.0 to 0.6.1.

**Status:** draft, 2026-12-01, for the user's approval.

**Open decisions** (briefs in `docs/proposals/core-0-6-2-D-*.md`, linted with `dec_lint`; the hand-off's action script
files them into this spec's decisions.md):
- **D-1:** G-9: which text should the shell guard's env-file rule stop reading? Blocks T13, T14.
- **D-2:** K-3: the shape of the run guard's two narrowings, after 0.6.1's four failed rounds. Blocks T1, T2.

The spec is written to each recommendation (D-1 A, D-2 A).

**Already decided:**
- core-0-6-1 D-6 B: K-3 moves here, redone from 0.6.1's review repros.
- capability-slots D-6 A (G-12), after the user's edit of 9 locked cases.
- repo D-5 A, and repo D-7 A's run notes, exit-code rule and start warning (repo D-8 A).
- repo D-8 A: D-4's `REPO_CONFIG_EDIT`, D-6's `kit-info bug-report` and D-7's `kit-info notify-test` go to 0.7.0 as
  roadmap rows (RD-4, RD-6, RD-7.2). This branch adds those rows (R40).

## Context

**The problem.** 0.4.0 to 0.6.1 shipped guards with known holes, listed in CHANGELOG's Known limits blocks and
ADAPTER.md's "Known gaps (0.4.1)". 0.6.1 also shipped without K-3: its run-guard change was reverted after four review
rounds, each of which found that the new guard allowed something 0.6.0 refuses (core-0-6-1 D-5, D-6). Separately, a
work machine got no Hawthorne pings for weeks, and nothing said why: the notifier failed and exited 0, and
`hw_heartbeat` ignores every failure (repo D-5, D-7).

**Who it's for:** every kit, since nearly every row hardens a guard the kits share. The work kit is waiting on the
notifier fixes. Unattended Hawthorne runs depend on the run guard.

**Why now:** the features from 0.7.0 on build on these guards. Doing the hardening first means they build on guards
with no known holes (roadmap plan.md, 0.6.2).

**Sources** (read on main at `ba2cc2b`, 2026-12-01):
- roadmap-1-0 plan.md's Task index rows G-1 to G-13, and K-3;
- CHANGELOG.md's Known limits for 0.4.0 (`:529-563`), 0.5.0 (`:339-393`), 0.6.0 (`:199-269`) and 0.6.1 (`:85-93`);
- ADAPTER.md "Known gaps (0.4.1)" (`:388-400`);
- `docs/proposals/capability-slots-followups.md` (items 1 to 5), `docs/proposals/core-0-4-0-followups.md` (item 3);
- `docs/specs/core-0-6-1/release-notes.md:113-123`;
- repo decisions D-4 to D-8 (`docs/specs/decisions.md`);
- `~/kits/INBOX-2.md:148-162` (G-8, G-9).

**The 0.6.1 review files are gone.** `.agent/review/ship/core-0-6-1-r1.md` to `-r4.md` and their repro scripts
aren't on disk in any checkout. Rounds 1 to 3's repros survive as the four test files the user removed in 87e9762
(`git show 87e9762^:tests/test-hawthorne-guard-review-r3.sh`; its item 4 is round 3's regression corpus with the old
verdicts inline). Round 4's findings survive only as text in core-0-6-1 D-6.

## Requirements

### The run guard (K-3, G-1, G-2's run part, G-5 and G-8's run parts) · +1 review

Terms. **The run's repos:** every repo of the main checkout found from the hook's cwd (as 0.6.0 finds it), and, when
`CLAUDE_PROJECT_DIR` is set, every repo of the main checkout found from it; in a workspace, every repo `kc_repos`
lists for each. **Shape S:** a command line that `hw_simple_command` accepts, whose first word is an unquoted `git`,
followed by nothing or one `-C <path>`, then `commit`, then any words. A line `hw_split_cd` accepts (`cd <plain path>
&&` or `;` then the rest) is shape S when its rest is.

- R1. (K-3, D-2 A) WHEN a line is shape S THE run guard and the gate SHALL refuse it as skipping hooks exactly when
  one of its words after `commit`, with quotes removed, is a short-option bundle holding `n` (`-n`, `-qn`, `-nm`), or a
  prefix of `--no-verify` at least `--no-v` long; and as amending exactly when one is a prefix of `--amend` at least
  `--a` long. A `-n` that is only part of a quoted word holding a space or other text (`-m 'turn on -n mode'`) SHALL
  NOT refuse it.
- R2. (K-3, D-2 A) WHEN a line is shape S THE base check SHALL refuse it only when the repo it commits in (the `-C`
  path, else the `cd` path, else the cwd; a relative `-C` path resolves from the `cd` path, else the cwd) has a git common dir equal to one of the run's repos', and that repo is on
  its base. IF any of the run's repos' common dirs can't be read THEN the base check SHALL refuse.
- R3. WHEN a line isn't shape S THE run guard and the gate SHALL read it as 0.6.1 does, on the raw line, plus R4 to R8.
  Neither SHALL ever allow a line because of how a rewritten copy reads (quoted text blanked, one directory chosen
  out of several). An extra read of a rewritten copy, such as newlines folded to `;`, MAY only add refusals.
- R4. (K-3's tightening) WHEN a line that isn't shape S holds a branch-changing git subcommand (`merge`, `rebase`,
  `commit`, `cherry-pick`, `revert`, `am`, `reset`) THE base check SHALL also check every directory the line names
  literally (each `cd` or `pushd` target, each `-C`, `--git-dir` and `--work-tree` value), and refuse when any is one
  of the run's repos on its base. Past 32 such directories it SHALL refuse.
- R5. (K-3, G-2: `HW_C` before a push) THE command position (`HW_C`) SHALL also accept the wrappers the shell guard's
  record-hook prefix knows (`lib/kit-rules.sh:174`): `nice`, `ionice`, `setsid`, `stdbuf`, `chrt`, `taskset`, `flock`,
  `timeout` with options, `env` with options (`env -u X`, `env -i`), `!`, and `if`, `then`, `elif`, `else`, `do`,
  `while`, `until`. The two prefixes SHALL stay alike.
- R6. (K-3, G-1) THE git word (`HW_GIT`) SHALL also accept a quoted or glued `git` (`'git'`, `"git"`, `g''it`), a path
  ending in `/git`, the options `-p`, `-P`, `--no-pager`, a space-separated `--git-dir <x>`, `--work-tree <x>` or
  `--namespace <x>`, and a quoted `-C "a b"`. THE command end (`HW_E`) SHALL also accept `<` and `>`. THE raw-rebase
  entry SHALL also refuse an inline alias (`git -c alias.<x>=…rebase…`) and a user alias whose expansion holds
  `rebase`, `push`, `pull` or `commit` with a hook-skip option, read from `git config --get-regexp '^alias\.'` once per
  call that holds `git` in command position.
- R7. (G-8) THE run's forbidden list SHALL refuse the user's own Hawthorne and Moab commands when `systemd-run`, `at`,
  `batch` or `crontab` is in command position on the line, whatever order they appear in.
- R8. (G-5) FOR every kit verify mode marked `user` THE run's forbidden list SHALL hold a core entry refusing
  `agent-verify <mode>` (in command position, `agent-verify` by any path) and the mode's script path.
- R9. [PROPERTY] For every line in round 3's regression corpus and in a generated set (pieces: wrappers, git spellings,
  quoting, separators, `cd` forms, hook-skip and amend spellings), if 0.6.1's policy refuses it THE new policy SHALL
  refuse it, except for shape-S lines whose only refusal was R1's quoted text or R2's other repo. 0.6.1's
  `lib/hawthorne/policy.sh` is kept as a test fixture, so the test needs no git history.
- R10. Every K-3 case SHALL have a case on both sides, on both hooks, on both mocks, in new test files. Every case in
  `tests/test-contract.sh` and `tests/test-contract-fold.sh` SHALL pass unchanged. A 200 000-character line SHALL get
  each hook's answer within 10 s.

### The shell guard (G-2, G-3, G-5, G-8, G-9) · +1 review

- R11. (G-2) THE record-hook rule SHALL refuse each of ADAPTER.md's "Known gaps (0.4.1)" shapes: the 16 wrapper
  spellings (wrapper options that take an argument, wrappers by path, `builtin`, `coproc`, `unshare`, redirections
  before the command, `env -u X`), a `$(` or `case` arm split over lines, and an empty expansion before the hook (`${x-}
  <hook>`, `$x <hook>`). THE ancestor rule SHALL cover `mv`, `rmdir`, `find … -delete` and `rsync --delete` as it covers
  `rm`.
- R12. (G-3) WHILE `VERIFY_STAMP_TRUSTED` is set THE length cap SHALL count bytes (`LC_ALL=C`), and its messages SHALL
  say bytes. The limits stay 131072 and 16384.
- R13. (G-5) FOR every kit verify mode marked `user` THE shell guard SHALL refuse `agent-verify <mode>` and the mode's
  script path, in every session.
- R14. (G-8) THE shell guard SHALL refuse the user's own Hawthorne and Moab commands (`policy.sh`'s verb lists) on a
  line that also puts `systemd-run`, `at`, `batch` or `crontab` in command position, or clears or sets `CLAUDECODE`
  (`env -u CLAUDECODE`, `env -i`, `CLAUDECODE=`, `unset CLAUDECODE`).
- R15. (G-9, D-1 A) THE env-file rule SHALL NOT read the body of a heredoc whose delimiter is quoted and whose start
  line is only `cat` or `tee` writing to one named file that isn't an env file (`cat > f <<'X'`, `cat <<'X' > f`, `tee
  f <<'X' >/dev/null`). Every other line SHALL be read as in 0.6.1, the heredoc's start line included.
- R16. (G-4) THE hook registry (`hooks/kit-hooks.json`) SHALL give the two guards (`shell-guard`, `test-guard`)
  `"onFailure": "block"`, and the installer SHALL write it on their settings entries, so a guard that can't start,
  crashes or times out blocks the call (Claude Code v2.1.295 or later; https://code.claude.com/docs/en/hooks,
  "onFailure", read 2026-12-01). `kit-info health` SHALL WARN on an installed guard entry without it, with a numbered
  reinstall step. Stop and PostToolUse entries SHALL NOT get it.

### Verify, slots and config trust (G-6, G-7, G-12, G-13) · G-6 and G-7 +1 review

- R17. (G-6) WHEN `agent-verify` runs a step THE step's environment SHALL NOT hold a repo-config `VENDORED_PATHS` or
  `IDENTIFIER_PATTERNS`, so a step's hooks answer as a direct run does. An `EXTRA_FAST_CMD` that assigns a guard key
  SHALL exit 2 naming the key. A kit mode's script SHALL get no guard key in its environment.
- R18. (G-7) THE `kit_config_file` probe SHALL refuse (exit 99, as 0.3.2 did) an exported `KA__OK`, a kit-set
  `KA__OK`, and each shape CHANGELOG 0.4.0's "Config trust" limit and core-config-trust tasks.md:163 (D2, D4, D5) name.
  A shape that can't be closed without a parser SHALL stay a known limit, named in ADAPTER.md with the reason.
- R19. (G-12, capability-slots D-6 A) `VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS` and `CLIENT_EXPOSED_PREFIXES`
  SHALL read the adapter only (`KS_ADAPTER_ONLY`, `lib/slots.sh:80`), so `kit-info slots` and `diff` never show a value
  verify ignores. This lands after the user's edit of the 9 locked cases.
- R20. (G-13) Capability-slots follow-ups 2 to 5 SHALL each get a repro test. One that reproduces SHALL be fixed; one
  that doesn't SHALL be marked "not reproduced" in `docs/proposals/capability-slots-followups.md`, naming the test.

### Decisions and spec places (G-10, G-11)

- R21. (G-10) THE decide floor SHALL read a deferral written in inline code or quotes, and `[Confidence: medium]` as
  medium. It SHALL refuse an `[ask:]` tag holding a non-ASCII letter. THE status line (`kit-status --line`, which a
  kit's session-start hook prints) and `/decide` SHALL route an `[ask: <who>]` entry to the person it names. `USER_LABEL`'s digit check SHALL be ASCII whatever the locale. A
  Recommendation line over 8 KB SHALL be refused as too long before any pattern runs, so a 100 KB one gets its answer
  in under 1 s.
- R22. (G-11) `kit-info specs-ignored` and its step SHALL escape `[`, `\`, `*` and `?` in `SPECS_DIR`'s exclude line,
  give every link in a chain its own line, exit 1 on a name holding a newline, and exit 1 when `SPECS_DIR` is a regular
  file.

### Enable and health (K-4.1, 0.6.1 release notes line 118) · +1 review

- R23. WHEN a worktree's hook is a symlink into the global or system hooks directory, or a repo's local
  `core.hooksPath` names that directory (compared after `realpath`) THE enable and health steps SHALL print the
  guarded line (K-4), not the plain one.

### The Hawthorne notifier (RD-5: repo D-5 A; RD-7.1: repo D-7 A, per D-8 A)

- R24. THE heartbeat SHALL be one compact JSON line, `{"message":"hawthorne: <d>/<t> tasks done, <p> parked,
  <state>","cwd":"/hawthorne"}`, where `<state>` is `running` or `stopped: <reason>`. ADAPTER.md's Notifier section
  SHALL state that shape and the 12 stop reasons: `stopped`, `budget`, `all-done`, `all-parked`, `same-failure`,
  `lead-stalled`, `spend-cap`, `usage-limit`, `verify-broken`, `context`, `usage`, `other`. A new test SHALL pin both.
- R25. [PROPERTY] THE run's `stop_reason` SHALL always be null or one of the 12. WHEN the `stop` file holds anything
  else THE supervisor and `hawthorne next` SHALL read it as `other` and add a note saying so, without its text.
- R26. WHEN a heartbeat is due THE supervisor SHALL add one run note: sent; or not sent, with why: no notifier set, not
  found (naming `NOTIFY_CMD`'s value), not executable, exited `<n>`, or timed out after 20 s. A note SHALL never hold
  the notifier's output.
- R27. WHEN any heartbeat of a run wasn't sent THE morning report SHALL say how many, with the reasons.
- R28. ADAPTER.md SHALL require a notifier to exit non-zero when nothing was delivered.
- R29. `kit-info health` SHALL print one notifier line, sending nothing: PASS naming the path it resolves to; WARN when
  `NOTIFY_CMD` or `$HAWTHORNE_NOTIFY` is set and isn't found or isn't executable; PASS "none set" otherwise.
- R30. WHEN a run's heartbeat is on and no notifier resolves THE `hawthorne init` and `start` SHALL print a warning
  naming the key and the fix, and go on.
- R31. New tests SHALL cover the `NOTIFY_CMD` lookup on PATH and the finish heartbeat, on the nohup backend.

### Across the spec

- R32. THE release SHALL add no adapter key, adapter function, command or verb. The registry's `onFailure` field is the
  core's own file. With every key at its default, every 0.6.1 test file SHALL pass unchanged, apart from the user's
  G-12 edit.
- R33. Every new test file SHALL be mode 100755, `shellcheck -x -S style` clean from the repo root (shellcheck 0.11),
  free of twelve-digit runs, and need no git history. A test that reads `docs/specs/` SHALL skip without it.
- R34. THE spec's `release-notes.md` SHALL hold release-0-6-2's CHANGELOG lines. It SHALL name each behaviour change:
  R1/R2's narrowings, the new refusals (R4-R8, R11, R13, R14), the bytes cap, `onFailure` (a reinstall), G-12's slots,
  and the heartbeat notes.
- R35. THE known limits these fix SHALL leave ADAPTER.md's "Known gaps" and AGENTS.md: "A hook that times out lets the
  call through" changes to say the guards block (R16). The user removes CLAUDE.local.md's "run guard misreads" lesson
  once K-3 lands, since that file isn't tracked.
- R36. THE roadmap SHALL move K-3 to v0.6.2, add K-4.1, RD-5 and RD-7.1 under v0.6.2, and RD-4, RD-6 and RD-7.2 under
  v0.7.0 (done on this branch; repo D-8 A).

## What changes, and what must not

- **Changes:** `lib/hawthorne/policy.sh`, `hooks/hawthorne-gate.sh`, `hooks/hawthorne-guard.sh`; `lib/kit-rules.sh`,
  `hooks/kit-guard-bash.sh`; `hooks/kit-hooks.json`, `lib/install/hooks.sh`; `bin/agent-verify`, `lib/verify/`;
  `lib/adapter.sh` (the probe only); `lib/slots.sh`, `lib/slots/surface.sh`, `lib/verify/e2e.sh`;
  `lib/status/decisions.sh`, `lib/status/` (the `--line` output), `skills/decide/SKILL.md`; `bin/kit-info`; `tools/kit-enable.sh`;
  `lib/hawthorne/session.sh`, `run.sh`, `report.sh`; ADAPTER.md, AGENTS.md, new test files, one test fixture.
- **Must not change:** `lib/adapter.sh`'s key and function tables; every locked test outside G-12's approved edit;
  `templates/settings.json`; the mocks (additions only).

## Out of scope

- RD-4 (`REPO_CONFIG_EDIT`), RD-6 (`kit-info bug-report`), RD-7.2 (`kit-info notify-test`): 0.7.0 (repo D-8 A).
- A plain commit with the cwd inside a scratch repo that isn't the run's: still refused (the cwd's repo counts as the
  run's, as in 0.6.0). `git -C <scratch> commit` and `cd <scratch> && git commit` are allowed (R2).
- The fold's known limits (0.6.0's "Fold" block) and personal enable's, apart from R23: O-8 reviews them for 1.0.
- Cutting the release (VERSION, CHANGELOG, MIGRATION, release-check, tarball): release-0-6-2.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, D-1 and D-2 answered, and the user's G-12 locked edit on main | none |
| M2 | Every task done, with the extra review round for each guard, hook and installer change | 2026-12-05 |

M2 is the roadmap's v0.6.2 target (the user's, 2026-11-30). M1 has no date until the user gives one. The scope grew
from the roadmap's 21 points to about 27 (K-3 moved in, plus K-4.1, RD-5 and RD-7.1), so 2026-12-05 is at risk.
