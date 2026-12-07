# core-0-7-0-tidy: tasks

**Order:**
- `lib/tidy.sh` grows in three steps: the walk and listing (T2), sessions (T4), the script (T6). Then health (T8),
  which reuses T2's walk, and the rule (T10), which shares no file with the rest and can run any time.
- `bin/kit-info`: T2 → T4 → T6 → T8. `AGENTS.md`: T2 only (the help range covers every flag, so T2 writes the whole
  header block at once: `tidy [--days <n>] [--no-sessions] [--script]`).
- Each test task owns only its new file, so the test tasks can run side by side once the order allows their writer.
- No task is "+1 review": none touches a guard, a hook or the installer. No task owns a locked test or a pinned
  source (campaign D-7 A's pre-scan: none to edit at the check-in).

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit runs
  (write `touch -d @<epoch>`, not `touch -t`), and need no git history (R18). They call the core by path
  (`$CORE/bin/kit-info`), run under `tests/lib.sh`'s scratch `HOME`, set `KIT_TIDY_NOW` for ages, and put their own
  `claude` stub first on PATH (never edit `tests/stub-claude.sh`). Where a row reads a repo they cover both mocks
  (`tests/mocks/web`, `tests/mocks/workspace`), copied to `$WORK`.
- `git worktree add` in a test runs on scratch repos under `$WORK` only.
- Before committing, run the locked tests the task's files touch, unchanged (R18). `agent-verify fast` takes about 4-5
  minutes: write the next test task while it runs.
- Commit subjects `test(Tn): …` and `feat(Tn): …`, so `kit-status --check` finds them after the branches are gone.

**Tasks:**

- [ ] T1: Tests for the listing (R1 to R6, R14, R17): on each mock, a scratch repo with linked worktrees (fresh and
  stale by `touch -d @<epoch>` on their `HEAD` and `index`, dirty, locked with a reason, prunable, detached) and
  branches (`worktree-*` held by the base, by `refs/remotes/origin/<base>`, by a `ship/` branch, unmerged; a
  `ship/` branch merged into the base; a user branch that must not be listed); each row's fields and verdict; the
  summary line in both forms; `--days 0`, `--days 3650`, and `--days -1`, `--days x`, `--days 3651` exit 2 before any
  read; an unreadable repo (a workspace repo whose `.git` is made unreadable) exits 1 and the other repo still lists;
  outside a kit root it refuses as `kit-info repos` does (exit 2); run from inside a linked worktree, that one is `kept: this
  checkout`; `kit-info --help` lists `tidy` and its three flags. All with `--no-sessions`.
  Files: `tests/test-kit-info-tidy.sh` (new). Verify: it fails until T2.
- [ ] T2: The walk, holders, ages, verdicts and listing (design §2, §3), and `tidy` in `kit-info`'s dispatch and
  header with every flag (`--script` and sessions may print "not yet" until T4 and T6 land, but the flags parse).
  Files: `lib/tidy.sh` (new), `bin/kit-info` (dispatch, header, `--help` range), `AGENTS.md` (the kit-info range, and
  one line on `kit-info tidy`). Verify: `bash tests/test-kit-info-tidy.sh && bash tests/test-kit-info-notify-test.sh
  && bash tests/test-kit-info-bug-report.sh && agent-verify fast`.
- [ ] T3: Tests for sessions (R7): a stub `claude` that answers `agents --json --all --cwd <root>` with two sessions
  (one stale, one fresh; `startedAt` as ISO 8601 and as epoch milliseconds) and records its arguments: the listing
  shows id, name, state and age, and the stub saw exactly `agents --json --all --cwd <kit root>`; no `claude` on PATH,
  a stub that exits 3, one that sleeps past the timeout (with the timeout lowered through a test-only variable, or a
  stub that sleeps 25 s run once), one that prints `{}`, and one that prints text each give `sessions: not checked:
  <why>` and exit 0; `--no-sessions` never calls the stub; a scratch `HOME/.claude/jobs/x/state.json` is never opened
  (the file is mode 000 and the command still exits 0 with no error naming it).
  Files: `tests/test-kit-info-tidy-sessions.sh` (new). Verify: it fails until T4.
- [ ] T4: Sessions (design §5). Files: `lib/tidy.sh`. Verify: `bash tests/test-kit-info-tidy-sessions.sh && bash
  tests/test-kit-info-tidy.sh && agent-verify fast`.
- [ ] T5: Tests for the script and the read-only rule (R8 to R13), on both mocks: the script's exact shape for one
  fixed repo (shebang, `set -euo pipefail`, header, `echo` before each command, `del_branch`, the session comment, the
  nothing-to-clean form); `bash -n` on every generated script; property R11 (≥ 200 generated entries over ≥ 20 repos, a
  seeded generator so a failure prints its seed); property R12 (≥ 20 repos: run the script in a scratch copy, compare refs and
  worktrees to the listed verdicts); a branch moved between listing and running stops the script at `del_branch`
  with exit 1 and deletes nothing after it; a worktree made dirty after listing stops the script at its `worktree
  remove`; property R13 (≥ 20 repos a mock: a checksum of every ref, `git worktree list --porcelain`, `git config --list
  --show-origin`, each worktree's files, and `find .git -printf '%P %T@\n'`, before and after `tidy`, `tidy --script`,
  `--days 0` and `--no-sessions`); paths with spaces and quotes.
  Files: `tests/test-kit-info-tidy-script.sh` (new). Verify: it fails until T6.
- [ ] T6: The script (design §4) and `--no-optional-locks` on every git call (R13). Files: `lib/tidy.sh`. Verify: `bash
  tests/test-kit-info-tidy-script.sh && bash tests/test-kit-info-tidy.sh && bash tests/test-kit-info-tidy-sessions.sh
  && agent-verify fast`.
- [ ] T7: Tests for health's line (R15, R18): on each mock, a repo with two merged, clean, unlocked worktrees idle 8
  days prints exactly one `WARN tidy` line naming 2; one idle 6 days, one dirty, one locked, one unmerged, or a stale
  branch with no worktree prints no `tidy` line; health's output with no linked worktree is byte-for-byte the same
  with and without `lib/tidy.sh`'s check (run health twice, once with `KIT_TIDY_NOW` far in the past so nothing can be
  stale, and compare); a `claude` stub that records calls is never called by health; a `WARN tidy` never makes health
  exit 1. Files: `tests/test-kit-info-tidy-health.sh` (new). Verify: it fails until T8.
- [ ] T8: Health's `tidy` check (design §6). Files: `bin/kit-info` (`cmd_health`), `lib/tidy.sh`
  (`tidy_health_count`). Verify: `bash tests/test-kit-info-tidy-health.sh && bash tests/test-kit-info.sh && bash
  tests/test-kit-hooks-health.sh && agent-verify fast`.
- [ ] T9: Tests for the rule (R16): `rules/CORE-RULES.md` has `## Background work` after `## Status` and before any
  later heading, at most 10 lines, naming Monitor, notification, "stop", and `kit-info tidy --script`; the installed
  rules (a scratch install as `tests/test-install-rules.sh` builds one, run read-only) still put CORE-RULES.md last.
  Files: `tests/test-core-rules-background.sh` (new). Verify: it fails until T10.
- [ ] T10: The rule (design §7). Files: `rules/CORE-RULES.md`. Verify: `bash tests/test-core-rules-background.sh &&
  bash tests/test-hawthorne-session-env.sh && bash tests/test-install-rules.sh && agent-verify fast`.
- [ ] T11: Release notes (R20) and the full check: `docs/specs/core-0-7-0-tidy/release-notes.md` in
  core-0-7-0-status' layout (CHANGELOG lines, new test files, the user's steps: none, known limits); then `tests/run.sh`
  with shellcheck run (no "NOT RUN" line) and `agent-verify full`. Files: `docs/specs/core-0-7-0-tidy/release-notes.md`
  (new). Verify: `agent-verify full`.
