# core-0-6-1: tasks

**Order:**
- The guard changes come first (K-3, FB-1), so their review findings come early.
- Then the Hawthorne run fixes, then enable and health (after the user's K-5 edit).
- Then render, verify and status, which share `bin/kit-info` with enable, so they run after it.
- The agent text (FB-4) waits for T6, because both regenerate the render fixture.
- The review with its extra round covers T2, T4, T8, T10 and T14 (+1 review); it's the stage's, after T17.

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), and have no run of twelve
  digits (R24).
- Enable and Hawthorne run only on scratch repos under `tests/lib.sh`'s `HOME`, on both mocks. K-4's tests set
  `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` to scratch files, never the user's own.
- Before committing, run the locked tests the task's files touch, unchanged (R23). `agent-verify fast` takes about 4-5
  minutes: run the next test task while it runs.

**Tasks:**

- [ ] T1: Tests for the run guard (R6-R8). Every case is on both sides, on both hooks:
  - a scratch repo under TMPDIR on `main`: `git commit -m x` is allowed;
  - the run's checkout on its base, and a linked worktree on it, are refused;
  - `git -C <scratch> commit` from the checkout is allowed; `git -C <checkout> commit` from scratch is refused;
  - `git commit -m 'turn on -n mode'` is allowed; `git commit -n -m x`, `-m x -n` and `-qnm x` are refused;
  - `bash -c 'git commit -n -m x'`, an unbalanced quote and a `$'…'` message holding `-n` are refused;
  - an unreadable common dir refuses.

  Files: `tests/test-hawthorne-guard-commit-misreads.sh` (new; write `-""n` as the existing tests do). Verify: it fails
  until T2.
- [ ] T2: The run guard (design §3), plus `kit-info forbidden`'s note. Before committing, run the locked
  `tests/test-contract.sh`, `tests/test-contract-fold.sh` and `tests/test-hawthorne*.sh`. Files:
  `lib/hawthorne/policy.sh`, `hooks/hawthorne-gate.sh`, `hooks/hawthorne-guard.sh`. Verify: `bash
  tests/test-hawthorne-guard-commit-misreads.sh && agent-verify fast`. +1 review.
- [ ] T3: Tests for the overlay's cross-session key (R19):
  - `hawthorne overlay` writes `"crossSessionInbound": "refuse"` at the top level, and lint passes;
  - the key removed, or set to `hold` or `accept`: lint refuses, exit 2, naming the key and the fix;
  - `approve` refuses such an overlay;
  - `start` and `resume` refuse one edited after approval.

  Files: `tests/test-hawthorne-overlay-cross-session.sh` (new). Verify: it fails until T4.
- [ ] T4: The overlay key and its lint (design §8, FB-1). Files: `lib/hawthorne/overlay.sh`, `lib/hawthorne/session.sh`
  (only if start's message needs it). Verify: `bash tests/test-hawthorne-overlay-cross-session.sh && agent-verify
  fast`. +1 review.
- [ ] T5: Tests for the run fixes (R1, R2, R9, R20, R21), one file each:
  - `tests/test-hawthorne-plan-verifies.sh`:
    - `### T3`, then `- deps: T2`, then `- verify:` files under T3;
    - the backticked deps form does the same;
    - `### T3: title` and `### T3 — title` both work;
    - a verify under `## How the plan is built` goes to no task;
    - Task index rows are ignored;
    - [PROPERTY] R2 over every `docs/specs/*/plan.md`, skipping without `docs/specs`.
  - `tests/test-hawthorne-dirty-newline-names.sh`:
    - a tracked file named `$'\n'` with an edit: both functions print something;
    - the fold refuses, and the edit survives;
    - preflight and start say "not clean";
    - ordinary paths print byte-identical output, and a clean tree prints nothing.
  - `tests/test-hawthorne-init-unmerged-done.sh`:
    - an unmerged done T1 makes init refuse, naming it, with no run file written;
    - `--from` the holding branch passes;
    - merged into the base passes;
    - a deleted branch passes;
    - an existing ship holding T1 passes.
  - `tests/test-hawthorne-ship-base-sha.sh`:
    - `next.start` equals `base_sha`;
    - with `--from`, it's the branch;
    - the base moved after start: `start` doesn't change;
    - a workspace gives a per-repo object;
    - the rendered skill says `<start>`.

  Verify: they fail until T6.
- [ ] T6: The run fixes (design §1, §4, §8 FB-2 and FB-3). Also the hawthorne skill's sums in
  `tests/fixtures/render-0.4.0.sha256`, with a header line. Files: `lib/hawthorne/run.sh`, `skills/hawthorne/SKILL.md`,
  `tests/fixtures/render-0.4.0.sha256`. Verify: `bash tests/test-hawthorne-plan-verifies.sh &&
  bash tests/test-hawthorne-dirty-newline-names.sh && bash tests/test-hawthorne-init-unmerged-done.sh && bash
  tests/test-hawthorne-ship-base-sha.sh && agent-verify fast`.
- [ ] T7: Tests for the companion and the global hooks path (R10, R11, R14). Needs the user's K-5 edit on main (M1).
  - `tests/test-kit-health-companion-fail.sh`:
    - a companion that exits 0, a removed one, and one at mode 644 each FAIL, exit 1;
    - the 644 one also gets a chmod step;
    - a current companion: no FAIL;
    - a linked worktree's FAIL names it.
  - `tests/test-enable-personal-global-hookspath.sh`:
    - a global hooks path: enable prints the guarded line, not R6's;
    - a hook holding the guarded line with a current companion: no FAIL;
    - the companion removed: FAIL;
    - a repo without the kit still commits through the global hook;
    - a local hooks path still gets R6's line;
    - [PROPERTY] R14 over global, system and local starting states.

  Verify: they fail until T8.
- [ ] T8: Health's FAIL and the guarded line (design §5 K-5, K-4), with ADAPTER.md's gitdir paragraph. Before
  committing, run the locked `tests/test-kit-health-precommit.sh` (as the user edited it), `tests/test-enable*.sh` and
  `tests/test-install*.sh`. Files: `bin/kit-info`, `tools/kit-enable.sh`, `ADAPTER.md`. Verify: `bash
  tests/test-kit-health-companion-fail.sh && bash tests/test-enable-personal-global-hookspath.sh && agent-verify fast`.
  +1 review.
- [ ] T9: Tests for the s7b r2 findings and the shadowed hook (R12, R13). Turn each repro in the main checkout's
  `.agent/tmp/review-s7b-r2/` into a case.
  - `tests/test-enable-personal-review-s7b-r2.sh`, one case per finding:
    - R2-1: a worktree with its own hooks path is checked;
    - R2-2: a listed non-directory FAILs, and a prunable one doesn't;
    - R2-3: each of `exit`, `return` and `exec cmd` ends the hook; `exec <file` doesn't;
    - R2-4: a hooks path holding a newline FAILs or refuses;
    - R2-5: `ln -T` onto an existing directory name;
    - R2-6: a failed add reports staged and unstaged paths.
  - `tests/test-enable-hookspath-shadow.sh`:
    - an existing `.git/hooks/pre-commit` gets the note, with its bytes unchanged;
    - no hook, no note;
    - a dangling link gets the note;
    - a foreign hooks path gets only 0.6.0's note;
    - a workspace gets a note per repo.

  Verify: they fail until T10.
- [ ] T10: The s7b r2 fixes and the shadowed-hook note (design §5 K-8, K-7). Needs the user's K-7 edit on main (D-2).
  Files: `bin/kit-info`, `tools/kit-enable.sh`, `lib/common.sh`. Verify: `bash
  tests/test-enable-personal-review-s7b-r2.sh && bash tests/test-enable-hookspath-shadow.sh && agent-verify fast`. +1
  review.
- [ ] T11: Tests for stacked conditions (R3-R5). Needs the user's K-2 edit on main (D-1).
  - `tests/test-kit-info-render-stack.sh`:
    - `{{?A}}{{?B}}` keeps the line only with both set, and prints no `{{`;
    - `{{?A}}{{!B}}` works in both orders;
    - a typo in the second prefix exits 2, naming it;
    - a workspace in-place ship render has none of the three lines and none of the refused strings;
    - workspace `worktree` and `caller` renders keep the three lines;
    - the default renders match `render-0.4.0.sha256`.

  Verify: it fails until T12.
- [ ] T12: Stacked conditions and the ship lines (design §2), with the help text and ADAPTER.md. Files: `bin/kit-info`,
  `skills/ship/SKILL.md`, `ADAPTER.md`. Verify: `bash tests/test-kit-info-render-stack.sh && agent-verify fast`.
- [ ] T13: Tests for kit modes and workspaces (R15-R18):
  - `tests/test-verify-kit-reserved-ws.sh`:
    - `quick<TAB>-v` is refused (exit 2, no trusted stamp) and FAILs health;
    - `"quick -v"` agrees between driver and health;
    - the help under `script(1)` omits reserved names.
  - `tests/test-verify-audit-rows.sh`:
    - a tab path in a value row and an env-file row: four columns;
    - `grep.column=true` and `color.grep=always` still give the anchored row.
  - `tests/test-verify-values-ws-vendored.sh`:
    - the fail-open case is flagged and the fail-closed case is clean, in `full` and in `audit`;
    - a single repo is unchanged;
    - the same with `-v`.
  - `tests/test-status-check-workspace-owns.sh`:
    - a prose mention alone: no MISMATCH;
    - `owns` in two repos with the branch in one: one MISMATCH;
    - a continuation line counts;
    - a backticked path counts;
    - a plan without `owns` reads as in 0.6.0.

  Verify: they fail until T14.
- [ ] T14: Kit modes, audit rows, the vendored list and the owns reading (design §6, §7). Files: `bin/agent-verify`,
  `bin/kit-info`, `lib/verify/audit.sh`, `lib/verify/scan.sh`, `lib/status/check.sh`. Verify: the four T13 files &&
  `agent-verify fast`. +1 review (Q1).
- [ ] T15: Tests for the one-git-command rule (R22). Check each of the four renders (web and workspace, implementer and
  test-writer), plus the in-place render, for the rule, and that the gate still denies `git add x && git commit -m y`.
  Files: `tests/test-agents-one-git-command.sh` (new). Verify: it fails until T16.
- [ ] T16: The rule in both agents, and their sums in `tests/fixtures/render-0.4.0.sha256`. Files:
  `agents/implementer.md`, `agents/test-writer.md`, `tests/fixtures/render-0.4.0.sha256`. Verify: `bash
  tests/test-agents-one-git-command.sh && agent-verify fast`.
- [ ] T17: Remove AGENTS.md's two workaround lessons (R26), and write `docs/specs/core-0-6-1/release-notes.md` (R25):
  the CHANGELOG lines, with each behaviour change named, the new test files, and the three locked edits with their
  decisions. Files: `AGENTS.md`, `docs/specs/core-0-6-1/release-notes.md`. Verify: `agent-verify full`.
