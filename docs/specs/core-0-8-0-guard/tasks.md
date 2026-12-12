# core-0-8-0-guard: tasks

**Order:**
- **By day, today:** the user runs T1, the locked edit (design §5), on main before prep. The lead commits the spec,
  plan and decisions on main first (B-107: Hawthorne reads plan.md from main or `ship/<slug>`, never the stage branch).
- **At night:** the tests (T2, T3), then the guard (T4, "+1 review"), then the release notes (T5).
- **Shared files:** `lib/verify/config.sh` and ADAPTER.md: T4 only. Each test task owns only its new files.
- **+1 review:** T4 changes a guard. Its review's fix round gets its own review before the merge (D-6 A, AGENTS.md).
  If the night ends before that second review, it runs by day before the merge, as S1's did.
- **Locked edits:** T1 only, by the user, today. No night task owns a locked test, an existing fixture, a render sum,
  an existing mock line or a pinned source.

**Every night task:** new test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of
twelve-digit runs and of email addresses outside `example.invalid`, need no git history, call the core by path, cover
both mocks copied to `$WORK`, and stub semgrep, gitleaks, bwrap, codex and claude. Before committing, run every
locked `tests/test-verify-guard-keys*.sh` and `tests/test-verify-config-guard-keys*.sh` unchanged (R8).

- [ ] T1: The user's locked edit (design §5), by `.agent/actions/13-s6-t1-locked.sh` on main, which applies
  `13-s6/t1-locked.patch`, runs the file and commits it as `test(T1)`. File: `tests/test-verify-guard-keys-b68-r10-0-8-0.sh`. Verify: `bash tests/test-verify-guard-keys-b68-r10-0-8-0.sh` still passes on main (the
  edited cases hold under today's guard too).
- [ ] T2: Tests for the structural rule, depth and no-loosening (R1-R3, R5, R7-R11, design §6). Files:
  `tests/test-verify-guard-structural-0-8-0.sh` (new), `tests/fixtures/guard-main-config.sh` (new: main's
  `lib/verify/config.sh`, frozen).
- [ ] T3: Tests for the cap and cost (R4, R6, design §4, §6). File: `tests/test-verify-guard-cost-0-8-0.sh` (new).
- [ ] T4: The guard: `av_guard_struct`, the depth limit, `AV_GUARD_MAX=1024`, the guard's comment and ADAPTER.md's
  `EXTRA_FAST_CMD` paragraph (design §2-§4; R9). "+1 review". Files: `lib/verify/config.sh`, `ADAPTER.md`. Verify:
  `bash tests/test-verify-guard-structural-0-8-0.sh && bash tests/test-verify-guard-cost-0-8-0.sh && agent-verify fast`.
- [ ] T5: `release-notes.md` (R10): Changed lines for R1-R5, the new false refusals, Known limits, and the test files
  from `git diff --name-only main...HEAD -- tests/` (T1's edit, on main, named separately), checked again after every fix round. File:
  `docs/specs/core-0-8-0-guard/release-notes.md` (new). Verify: `agent-verify full`.
