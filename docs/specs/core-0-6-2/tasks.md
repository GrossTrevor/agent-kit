# core-0-6-2: tasks

**Order:**
- The run guard first (K-3), then the run guard's tightening, then the shell guard. Their review rounds then come early.
- Then the installer, verify and config trust, which are the other +1-review rows.
- Then the slots, decisions and spec places, enable, and the notifier.
- `bin/kit-info` is shared, so its tasks go in a chain: T8 → T16 → T21 → T23 → T25. ADAPTER.md is shared too:
  T12 → T25 → T26. `hooks/kit-guard-bash.sh`: T6 → T14. `lib/hawthorne/policy.sh`: T2 → T4.
- G-12 (T18) waits for the user's locked edit (U1), which needs T17's patch, so T17 runs first.
- The review, with one extra round for each task marked +1 review, is the stage's, after T26.

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit runs,
  and need no git history (R33). Write a hook-skip option or an env-file name from pieces (`-""n`), as the existing
  tests do: the guards read test-authors' command lines too.
- Hooks, enable and Hawthorne run only on scratch repos under `tests/lib.sh`'s `HOME`, on both mocks. K-4.1's tests set
  `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` to scratch files.
- Before committing, run the locked tests the task's files touch, unchanged (R32). `agent-verify fast` takes about 4-5
  minutes: write the next test task while it runs.

**Tasks:**

- [ ] T1: Tests for the run guard's redo (R1, R2, R9, R10; design §1(f)). Every case on both sides, both hooks, both
  mocks:
  - Restore the four files removed in 87e9762 as `tests/test-hawthorne-guard-k3-{misreads,r1,r2,r3}.sh`, re-deriving
    each verdict from R1 to R4.
  - Round 4's cases (core-0-6-1 D-6): an apostrophe in a comment on a multi-line command, `bash <<<`, `echo '…' | sh`,
    `bash -c -- '…'`, each with a `git -C <checkout> merge`; a candidate repeated past the cap.
  - R9: `tests/fixtures/policy-0.6.1.sh` (0.6.1's `lib/hawthorne/policy.sh`, byte for byte) and
    `tests/test-hawthorne-guard-k3-property.sh` (round 3's corpus, plus at least 5000 generated lines, fixed seed).

  Files: the five test files and the fixture (new). Verify: they fail until T2, except the R9 corpus rows 0.6.1
  already refuses.
- [ ] T2: The run guard's shape S and base check (design §1(a)-(c), (e); D-2 A). Before committing, run the locked
  `tests/test-contract.sh`, `tests/test-contract-fold.sh` and `tests/test-hawthorne*.sh`. Files:
  `lib/hawthorne/policy.sh`, `hooks/hawthorne-gate.sh`, `hooks/hawthorne-guard.sh`. Verify: `bash
  tests/test-hawthorne-guard-k3-misreads.sh && bash tests/test-hawthorne-guard-k3-property.sh && agent-verify fast`.
  +1 review.
- [ ] T3: Tests for the run guard's tightening (R5-R8). Each on both sides, on both hooks:
  - every wrapper of R5 before `git push`;
  - every git spelling of R6 before `push`, `rebase` and `commit -n`;
  - an inline alias rebase, and a user alias (scratch `GIT_CONFIG_GLOBAL`);
  - `-n>/dev/null`;
  - `systemd-run --user`, `at now <<<`, `echo … | at`, `batch`, `crontab -` with `hawthorne start` and `moab start`;
  - a `user` kit mode by name and by script path (a mock kit with one `user` mode, added to a scratch copy);
  - a message that merely mentions each (allowed).

  Files: `tests/test-hawthorne-guard-tighten.sh` (new). Verify: it fails until T4.
- [ ] T4: `HW_C`, `HW_GIT`, `HW_E`, the alias reads, and the G-8 and G-5 entries (design §1(d)). Files:
  `lib/hawthorne/policy.sh`. Verify: `bash tests/test-hawthorne-guard-tighten.sh && bash
  tests/test-hawthorne-guard-k3-property.sh && agent-verify fast`. +1 review.
- [ ] T5: Tests for the shell guard (R11-R14). Each on both sides:
  - G-2: the 16 wrapper spellings, a multi-line `$(` and `case`, `${x-}` and `$x` before the hook, and `mv`, `rmdir`,
    `find -delete` and `rsync --delete` of an ancestor;
  - G-3: 8000 three-byte characters on one line is refused, and the same count in ASCII is allowed;
  - G-5: a `user` mode by name and by path;
  - G-8: the four schedulers, and `CLAUDECODE` cleared or set, before each user verb.

  Files: `tests/test-kit-guard-bash-0-6-2.sh` (new). Verify: it fails until T6.
- [ ] T6: The record-hook rule, the bytes cap, the user-mode and scheduler entries (design §2). Files:
  `lib/kit-rules.sh`, `hooks/kit-guard-bash.sh`. Verify: `bash tests/test-kit-guard-bash-0-6-2.sh && bash
  tests/test-kit-guard-bash.sh && agent-verify fast`. +1 review.
- [ ] T7: Tests for `onFailure` (R16):
  - the registry gives `"block"` to both guards and nothing else;
  - an install writes it on their settings entries only;
  - a bad value refuses the install, before any write;
  - health WARNs, with a step, on a guard entry without it;
  - the Stop and PostToolUse entries are unchanged.

  Files: `tests/test-install-onfailure.sh` (new). Verify: it fails until T8.
- [ ] T8: `onFailure` in the registry, installer and health; AGENTS.md's timeout line (design §3). Files:
  `hooks/kit-hooks.json`, `lib/install/hooks.sh`, `bin/kit-info` (hooks check only), AGENTS.md (that bullet only).
  Verify: `bash tests/test-install-onfailure.sh && bash tests/test-kit-hooks-health.sh && agent-verify fast`. +1 review.
- [ ] T9: Tests for the guard keys reaching steps (R17):
  - a repo-config `VENDORED_PATHS` and `IDENTIFIER_PATTERNS` are absent from a step's environment;
  - `EXTRA_FAST_CMD=PROTECTED_TESTS=x <step>` exits 2 naming the key;
  - a kit mode's script sees no guard key.

  Files: `tests/test-verify-guard-keys-0-6-2.sh` (new). Verify: it fails until T10.
- [ ] T10: The step environment and `EXTRA_FAST_CMD` check (design §4). Files: `bin/agent-verify`,
  `lib/verify/config.sh`, `lib/verify/run.sh`. Verify: `bash tests/test-verify-guard-keys-0-6-2.sh && agent-verify
  fast`. +1 review.
- [ ] T11: Tests for the config-trust probe (R18): one case per shape, 99 where design §4 closes it, today's answer
  pinned where it doesn't. Files: `tests/test-config-trusted-review-0-6-2.sh` (new). Verify: it fails until T12.
- [ ] T12: The probe's fixes, and ADAPTER.md's load-check limits (design §4). Before committing, run every
  `tests/test-config-trusted*.sh`. Files: `lib/adapter.sh` (`KA_CHILD_PRE`, `KA_CALL_BODY` only), ADAPTER.md (the
  load-check limits paragraph only). Verify: `bash tests/test-config-trusted-review-0-6-2.sh && agent-verify fast`.
  +1 review.
- [ ] T13: Tests for the env-file rule (R15, D-1 A), both sides:
  - the three probes from D-1's context are allowed;
  - a `cat > .env <<'X'` start line is refused;
  - an unquoted delimiter is read as today;
  - `bash <<'X'`, `cat <<'X' | sh` and a heredoc with no closing line, each with an env read in the body, are refused;
  - a second command on the start line is read as today.

  Files: `tests/test-kit-guard-env-heredoc.sh` (new). Verify: it fails until T14.
- [ ] T14: The heredoc body skip (design §2, G-9). Files: `hooks/kit-guard-bash.sh` (the env-file section only).
  Verify: `bash tests/test-kit-guard-env-heredoc.sh && bash tests/test-kit-guard-bash.sh && agent-verify fast`. +1
  review.
- [ ] T15: Tests for the decide floor and routing (R21):
  - deferrals written in backticks or quotes;
  - `[Confidence: medium]`;
  - an `[ask:]` tag with a KELVIN SIGN K;
  - `--line` naming the person an `[ask:]` entry waits on;
  - `USER_LABEL` holding `P²` fails health under a UTF-8 locale;
  - a 100 KB Recommendation line answered in under 1 s.

  Files: `tests/test-status-decide-floor-0-6-2.sh` (new). Verify: it fails until T16.
- [ ] T16: The floor, the line, the skill text and the label check (design §6). Files: `lib/status/decisions.sh`,
  `lib/status/render.jq`, `skills/decide/SKILL.md`, `bin/kit-info` (the `USER_LABEL` line only). Verify: `bash
  tests/test-status-decide-floor-0-6-2.sh && agent-verify fast`.
- [ ] T17: The patch for the user's locked edit (G-12). Edit the 9 cases (`tests/test-slots.sh:155-175, 244-268`,
  `tests/test-slots-kit-info.sh:250`) so the four keys ignore the environment, local and repo config. Write the patch
  to `docs/proposals/core-0-6-2-G-12-locked-edit.patch`, checking it on a scratch copy with `lib/slots.sh:80` changed.
  Write a new test file asserting the same for all four keys. Files: the patch and
  `tests/test-slots-adapter-only-0-6-2.sh` (new). Verify: on the scratch copy, both locked files pass with the patch.
- [ ] U1: Yours: apply T17's patch to the two locked files on main, at the check-in before the night that runs T18.
- [ ] T18: The four keys become adapter-only (design §5). Files: `lib/slots.sh` (line 80). Verify: `bash
  tests/test-slots-adapter-only-0-6-2.sh && bash tests/test-slots.sh && bash tests/test-slots-kit-info.sh &&
  agent-verify fast`. Depends on U1.
- [ ] T19: The capability-slots follow-ups 2 to 5: a repro each, then the fix for each that reproduces, or the
  follow-ups file marking it "not reproduced" (design §5). Files: `tests/test-slots-followups.sh` (new),
  `lib/slots/surface.sh`, `lib/verify/e2e.sh`, `docs/proposals/capability-slots-followups.md`. Verify: `bash
  tests/test-slots-followups.sh && agent-verify fast`.
- [ ] T20: Tests for `specs-ignored` (R22): a `[`, `\`, `*` and `?` in `SPECS_DIR`; a two-link chain; a newline in a
  name; `SPECS_DIR` as a file. Files: `tests/test-kit-info-specs-ignored-0-6-2.sh` (new). Verify: it fails until T21.
- [ ] T21: `specs-ignored` (design §6). Files: `bin/kit-info` (`specs-ignored` only). Verify: `bash
  tests/test-kit-info-specs-ignored-0-6-2.sh && agent-verify fast`.
- [ ] T22: Tests for the shared hook reached another way (R23): review r3 findings 4 and 5 on both sides. Look for
  the guarded line in enable's and health's step, and for one step per shared hook. Files:
  `tests/test-enable-personal-shared-hook.sh` (new). Verify: it fails until T23.
- [ ] T23: Shared by realpath (design §7). Files: `tools/kit-enable.sh`, `bin/kit-info` (the pre-commit check only).
  Verify: `bash tests/test-enable-personal-shared-hook.sh && bash tests/test-kit-health-precommit.sh && agent-verify
  fast`. +1 review.
- [ ] T24: Tests for the notifier (R24-R31):
  - the heartbeat line pinned against ADAPTER.md;
  - the 12 reasons in the docs and in `run.sh`'s array;
  - a stop file holding `nonsense` reads as `other`, with the note;
  - R25's property over 200 random stop-file contents;
  - one note per heartbeat for each outcome (sent, unset, not found, not executable, exit 3, and a stub exiting
    124, which is what `timeout` returns, so no test-only variable is needed);
  - the report line;
  - health's three notifier lines;
  - the init and start warnings;
  - a `NOTIFY_CMD` found on PATH, and the finish heartbeat's text.

  Files: `tests/test-hawthorne-heartbeat-contract.sh`, `tests/test-hawthorne-heartbeat-notes.sh` (new). Verify: they
  fail until T25.
- [ ] T25: The notifier fixes (design §8). Files: `lib/hawthorne/session.sh`, `lib/hawthorne/run.sh` (the reason list,
  `cmd_next`'s read, `cmd_init`'s warning), `lib/hawthorne/report.sh`, `bin/kit-info` (the notifier line), ADAPTER.md
  (the Notifier section). Verify: `bash tests/test-hawthorne-heartbeat-contract.sh && bash
  tests/test-hawthorne-heartbeat-notes.sh && bash tests/test-contract.sh && agent-verify fast`.
- [ ] T26: Release notes and docs (R34, R35):
  - `docs/specs/core-0-6-2/release-notes.md`, from the merged `feat(Tn)` commits;
  - ADAPTER.md's "Known gaps (0.4.1)" trimmed to what's still open;
  - the release notes name the user's CLAUDE.local.md step.

  Files: the release notes, ADAPTER.md (Known gaps only). Verify: `agent-verify fast`.
