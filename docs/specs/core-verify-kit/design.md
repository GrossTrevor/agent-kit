# core-verify-kit: design

Code cited is 0.3.2's (main at `5107c87`), plus core-config-trust's resolver and core-stamp-trust's writers.

## 1. Kit verify modes (C-2; R1-R7)

`bin/agent-verify`, before its flag loop:
```text
load lib/adapter.sh (moved up from after the loop; nothing else moves)
if $1 is a VERIFY_KIT_MODES name:
  core mode name               → never reached: health FAILs, and the core mode runs (R5)
  bad item / flag / not +x     → exit 2, naming kit-info health
  user flag: CLAUDECODE set, or ! -t 0, or ! -t 1 → exit 2: "the user runs agent-verify <mode> from their own shell"
  before-config (needs user)   → kit_scope, cd ROOT, exec the script with "${@:2}"
  otherwise                    → kit_scope, cd ROOT, resolve config (kc_trust_prime; R4), source lib/verify/*.sh,
                                 av_load_config, then exec the script with "${@:2}"
```
- The script's environment: `ROOT`, `LOGDIR` (created), `CORE_HOME`, `KIT_DIR`, `AV_MODE=<mode>`,
  `AV_KIT_MODE=1`, and the exported repo config (except under `before-config`).
- `kit_stamp_write` and core-stamp-trust's `kit_trusted_stamp_write` return 1 without writing when `AV_KIT_MODE=1`
  (R5). The record hook doesn't fire either, because a kit mode isn't a bare `fast` or `full`.
- `--help`: after `sed -n '3,20p'`, a "Kit modes" block from the key, one line each (`<mode>  (user, before-config)`).
  The header range doesn't change (R25).
- `kit-info health`: `health_verify_keys` gets the checks of R4 to R6.

## 2. Workspace-root plan (C-3; R8-R11)

```bash
# lib/verify/workspace.sh
av_ws_root_plan() {  # av_ws_root_plan <fast|full>: before av_ws_each in mode_fast/mode_full, workspace only
  # skip unless av_ws_active, and (ALL or any repo has changed source; the list av_ws_each would use)
  # for each VERIFY_STACKS module: av_call <module> <name> plan-root <mode>, cwd the workspace root
  #   3 → next; 0 → av_plan_check, then av_run_plan with ROOT the workspace root; anything else → av_stack_fail
}
```
- `av_run_plan` already adds `test`, `suite`, `property` and `e2e` logs to `TEST_LOGS`, so root logs count (R10).
- `mode_fast` and `mode_full` (`lib/verify/modes.sh:38-50`) call it first. A root step failing calls `fail_now`, so
  the per-repo loop never starts (R9).
- The changed-repo test reuses `kit_changed_source` per repo, as `av_ws_each` does. When no module provides the
  verb, nothing else differs (R11).

## 3. `may-be-missing` lint steps (C-4; R12-R14)
- `av_plan_line_ok` (`lib/verify/stacks.sh:13-30`): a step line whose last tab field is exactly `may-be-missing` is
  valid only when its kind is `lint`, and then needs the usual four fields before it.
- `av_run_plan`: strips the field from `cmd` and sets `AV_MAY_MISS=1` for that one `step` call.
- `step` (`lib/verify/run.sh:52-74`): when `AV_MAY_MISS=1` and `rc == 127`, prints ` SKIPPED: not installed`, warns
  `SKIPPED: not installed (<label>)`, counts `NOT_INSTALLED`, and returns 0. Any other rc is as now.
- `finish`: the PASS line's parenthesis gains `; <n> step(s) skipped: not installed` when `NOT_INSTALLED > 0`.

## 4. Evidence (C-5; R15-R18)
`check_tests_ran` (`lib/verify/evidence.sh:24-43`):
```text
re = TEST_EVIDENCE_REGEX, if set; else TEST_EVIDENCE_DEFAULT | (e1) | (e2) …  for each valid TEST_EVIDENCE_EXTRA entry
for each log: sed $'s/\e\\[[0-9;?]*[A-Za-z]//g' log > tmp; grep -Eq -- "$re" tmp     (no pipe: AGENTS.md "Traps")
```
An entry is valid when `[[ "" =~ $e ]]` doesn't return 2. A bad one warns once and is left out (R17).

## 5. Value excludes and the audit value pass (C-18; R19-R22)
- `av_values_init` reads `VALUE_EXCLUDE` once. `av_value_hits` (`lib/verify/scan.sh:264-290`) skips the VALUE_RULES
  and IDENTIFIER_PATTERNS tests for a path the globs match. Its `.env` and exposed-name tests come first and don't
  look at the list (R20).
- The rule match moves into `av_value_kind <path> <text>`, which prints the label or nothing, so `full` and `audit`
  share it.
- `av_audit_values` (`lib/verify/audit.sh:71-84`), when `AUDIT_VALUES=on`: candidate lines from `git grep -nIE`, one
  per VALUE_RULES pattern and IDENTIFIER_PATTERNS, over tracked files, minus vendored paths and `VALUE_EXCLUDE`. Then
  `av_value_kind` on each, which applies VALUE_ALLOW and FAKE_IDS. One row per hit, `values\t<label>\t<file>\t<line>`.
  The text never reaches a row, a log or the report (the redaction test R30 already pins this for other rows).

## 6. Interface, docs and mocks (R23-R26)
- `KA_KEYS`:
  - `"VERIFY_KIT_MODES|l||kit verify modes: <mode>|<path>[|user,before-config]"`
  - `"TEST_EVIDENCE_EXTRA|l||EREs OR-ed onto the default test-evidence pattern"`
  - `"VALUE_EXCLUDE|l||path globs exempt from VALUE_RULES and IDENTIFIER_PATTERNS only"`
  - `"AUDIT_VALUES|s|off|on: audit checks tracked files against VALUE_RULES and IDENTIFIER_PATTERNS"`
- Mocks: the web mock sets `VERIFY_KIT_MODES` (a mock `baseline` and a `user` `approve-config`, scripts under
  `kit/modes/`), `TEST_EVIDENCE_EXTRA` and `VALUE_EXCLUDE`. `AUDIT_VALUES` stays unset there (R22, and the locked R33).
  The workspace mock's `stack-demo.sh` gets `plan-root`, exiting 3 unless `MOCK_PLAN_ROOT` is set.

## Authorization: who may do what
- Kit modes are the kit's committed code, run with the user's rights. `user` modes are the user's alone: an agent gets
  exit 2.
- `may-be-missing` and the evidence extras come only from the kit (module plans, adapter), never from repo config.
- `VALUE_EXCLUDE` is adapter-only.

## State machine
None.

## Failure modes
| failure | effect |
|---|---|
| a kit mode's script is missing or not executable | exit 2; health FAILs |
| an agent runs a `user` mode | exit 2 before anything runs |
| `plan-root` crashes | the run fails at a step naming the module and verb, before per-repo steps |
| a lint tool is missing on a step without the field | fails, as 0.3.2 |
| a bad evidence extra | warned and left out; health FAILs; evidence never gets easier to find |
| ANSI codes in a log | stripped before matching |

## Security and privacy
- Evidence and skips are the two loosenings here (plan F-3, F-4). Both are kit-only, narrow and loud.
- Audit rows never carry a value. `VALUE_EXCLUDE` can't reach the `.env` or exposed-name checks.

## Formal model
Not needed.
