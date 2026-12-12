fix-needed

# Review: ship/core-0-8-0-s5-core-0-8-0-lean (core-0-8-0-lean)

Branch HEAD `852cd32` against base `main` (merge-base `fb46006`), reviewed in the main checkout. Spec: requirements.md
(R1-R20), design.md, plan.md (T1, T2, T4, T6, T8, T11, T9), decisions D-1 A and D-2 B, pinned-text.md.

Two low findings, both small to fix. The token pass, `refkey`, `av_json` and the summary blanking all held up under
probing. T1 matches pinned-text.md byte for byte. Applying its diff to main's six sources reproduces HEAD's files exactly,
and no commit after `test(T1)` touches `agents/`, `skills/`, the fixtures or the mocks.

## Change report and verify logs

- `agent-verify diff` (run now): LOW, 27 files. Its one item says untested status is unknown until `fast` runs. The
  earlier report from the `full` run (12:55) listed the risk paths `ADAPTER.md` and `lib/adapter.sh` (T2, T4 and T6:
  the key's row, the advisory sentence, B-102's sentence) and `rules/CORE-RULES.md` and `rules/WORKFLOW-RULES.md` (T8,
  and T1 by D-1 A). The spec covers all four. No dependency changes, and no test was deleted.
- `.agent/logs/full-01-extra-tests-run-sh.log` (12:55, after HEAD's 12:35 commit) shows `# tests 335`, `# pass 335`,
  `# fail 0`, and shellcheck clean on 420 files. That run includes the four new files (155, 214, 501 and 1142 checks)
  and the locked tests the tasks name (test-kit-info, test-kit-health-precommit, test-review-keys-0-8-0,
  test-result-schema-0-8-0, test-review-fixes-0-8-0, test-verify-result-0-8-0, test-migration, test-steps-docs and
  test-clean). The scanners are clean: semgrep, gitleaks (13 commits) and risky values.
- The new test files are mode 100755.

## Findings

- [confirmed] low — bin/kit-info:873 (`health_task_size`). R7 isn't met when `TASK_SIZE_NOTE` names a key. `ka_val`
  expands `{{KEY}}` before the check runs, which causes two failures:
  - `TASK_SIZE_NOTE={{NOT_A_KEY}}` (a typo) or `{{TASK_SIZE_NOTE}}` (a self-reference) makes `ka_val` return 2 and
    leaves `v` unset. Health then aborts with `line 874: v: unbound variable`. It prints no `FAIL adapter
    TASK_SIZE_NOTE` line, and none of the checks after it run. Meanwhile `kit-info render` exits 0 and writes the
    planner's size line as `- .`, the empty rule R7 exists to catch.
  - `TASK_SIZE_NOTE={{KIT_NAME}}` holds `{{` but passes silently. The planner then renders `- mock-web-kit.`.

  Repro: `bash /home/trevorgross/kits/agent-kit-core/.agent/review/core-0-8-0-lean-repro-task-size.sh`. It prints
  exit=1 with 0 FAIL lines plus the unbound-variable line for `{{NOT_A_KEY}}`, and exit=0 with 0 FAIL lines for
  `{{KIT_NAME}}`.

  Suggested fix:
  - Write `ka_val v TASK_SIZE_NOTE || { hline FAIL adapter "TASK_SIZE_NOTE names a key that doesn't resolve …"; return 0; }`.
  - Test the raw adapter value (`${KA[TASK_SIZE_NOTE]:-}` when `KA_FROM` is set) for `{{`, as R7 and ADAPTER.md's
    row word it.
  - Pin both cases in a new test file, because test-lean-keys-0-8-0.sh is locked.

  Source: codex (both Codex runs), confirmed by claude.
- [confirmed] low — docs/specs/core-0-8-0-lean/release-notes.md:32. The CHANGELOG line says "The ship, hawthorne and
  moab skills send advisory lines to the implementer when the fix is small". Only the ship skill says anything about
  advisory lines (R11). The Hawthorne skill (R9) and the Moab skill (R10) only file backlog entries. The line also
  drops R11's "and inside the task's files". release-0-8-0 copies these lines into CHANGELOG.md.

  Repro: `bash /home/trevorgross/kits/agent-kit-core/.agent/review/core-0-8-0-lean-repro-release-notes.sh`. It prints
  hawthorne 0, moab 0, ship 1.

  Suggested fix: "The ship skill sends `[advisory]` lines to an implementer only when the fix is small and inside the
  task's files. The ship, Hawthorne and Moab skills file backlog entries with `kit-status backlog add`. Hawthorne lists
  them under Known limits when the run refuses that, and Moab's check-in files what the night couldn't."

  Source: claude.
- [dropped] Codex (both runs): `refkey` accepts JSON Pointer escapes that aren't `~0` or `~1`. `#/$defs/a~2b` resolves
  to a `$defs` key `a~2b` (reproduced: exit 0). R19 reads "after decoding `~1` and `~0`", and that is met, because the
  decoded name names a definition. The checker only reads the core's own `lib/result/schema.json`, and a reference
  still can't resolve to a definition that doesn't exist. The decoding order is right: `a~01b` resolves to `a~1b`.
  Filed under Backlog as an idea.
- [dropped] The token pass refusing valid JSON, or letting a non-JSON number through. I probed 40 forms with
  `core-0-8-0-lean-probe-token-pass.sh` and found no case:
  - Refused with exit 2: every form jq 1.8.1 accepts that isn't JSON (`01`, `+1`, `1.`, `.5`, `-01`, `00`, `1.e5`,
    `nan`, `NaN`, `-nan`, `infinity`, `-Infinity`).
  - Accepted: every valid form (`1e2`, `1E+2`, `100.0`, `-0`, numbers next to `]`, `}` and `,`, and whitespace).
    Strings with multibyte text, `\"`, `\\`, a trailing escaped backslash, `\u` escapes and surrogate pairs, raw DEL,
    and number-like text inside strings all check normally.
  - A leading BOM ends in "jq failed (exit 5)", exit 2. That predates this branch, and RFC 8259 bars the BOM.
- [dropped] Large-input cost, because it isn't a regression. `core-0-8-0-lean-probe-cost.sh` on a 2500-step verify
  document (338 KB) times the stages:

  | stage | time |
  |---|---|
  | HEAD's token pass | 18.6 s |
  | the string-blanking `gsub` alone | 18.9 s |
  | main's bare-word pass | 18.8 s |
  | `check.jq` | 0.1 s |

  Nearly all of the cost is the `gsub`, which is unchanged since S4. Design §5's "2.4 s" for the single pass wasn't
  reached, but the branch is no slower than main. A 10000-step document took more than 5 minutes. Filed under Backlog.
- [dropped] `av_json` escaping. It escapes every byte 0x01-0x1f in the C, C.UTF-8 and en_US.UTF-8 locales, including
  next to invalid UTF-8 bytes (`core-0-8-0-lean-probe-av-json.sh`). It holds up under `set -u`, because every
  variable it uses is local. The loop runs only when the text holds a control character. A label with invalid UTF-8
  comes back with U+FFFD in place of the bad bytes, because jq replaces them. That predates this branch and is outside
  R17, so it is filed under Backlog as a limit.
- [dropped] The `[[:cntrl:]]` summary blanking. Widening it to DEL and C1 is already a Known limit in release-notes.md.
  Multibyte text such as the summary's em dash and `é` survives unchanged in C and C.UTF-8, and no control byte is
  left. stdout, stderr and exit status match the control copy (test-result-r2-fixes-0-8-0.sh, in the full log).
- [dropped] `$defs` missing or not an object. Missing: exit 2, naming the `$ref`. An array: jq exits 5 and result-check
  exits 2. That still fails closed, and only the core's own schema is read.
- [dropped] `badrefs` and `errs` disagreeing. `badrefs` walks every place `errs` can follow a `$ref` (`properties`,
  `$defs`, `items`, `if`, `then`, `else`, `not` and `allOf`), so `errs` never meets a null `refkey`.

Codex second opinion: run. `codex review --base main` and `codex exec "Review the diff against main per REVIEW.md.
Report only bugs you can demonstrate."` both completed and reported the same two items: the TASK_SIZE_NOTE expansion
(confirmed above) and the `~2` pointer escape (dropped above). The exec run's own attempt to run `agent-verify diff`
failed on its read-only sandbox, and it wrote nothing.

## Backlog

- follow-up: an adapter value naming an unknown key aborts `kit-info health`. It isn't only `TASK_SIZE_NOTE`:
  `SECOND_OPINION_NAME={{NOT_A_KEY}}` aborts the same way, at `bin/kit-info:864`, `name: unbound variable`. That is
  S4's `health_second_opinion` and is on main. The fix is to check `ka_val`'s status in every health function, or to
  add one health check for references to keys that don't exist.
- follow-up: `kit-info result-check`'s string-blanking `gsub` is roughly quadratic (18.6 s at 2500 steps, more than
  5 minutes at 10000). A single `match("\"(\\\\.|[^\"\\\\])*\"|[-+.0-9A-Za-z_]+"; "g")` that skips string tokens took
  3.6 s on the same document and refused all six non-JSON forms in a spot check.
- idea: `refkey` could refuse `~` followed by anything but `0` or `1` (RFC 6901), so that only valid pointers resolve.
- limit: a verify step label holding invalid UTF-8 comes back from the result file with U+FFFD, not whole. jq
  replaces the bytes, and that predates this branch.
