# core-0-8-0-ratchet: design

## 1. The baseline file

- **Place.** `lint-baseline.tsv` goes in the directory of the first `REPO_CONFIG` entry, relative to the repo root.
  That's `.kit/lint-baseline.tsv` with the web mock (`REPO_CONFIG=.kit/mock.conf`), and `.wskit/lint-baseline.tsv` in
  each repo of the workspace mock. An entry with no directory puts it at the repo root. This needs no adapter key, and
  so no locked fixture line. A kit that protects its config directory (the web mock's `PROTECTED_PATHS=.kit/*`)
  already keeps a run's commands and edits off it.
- **Format.** Lines starting with `#` are comments. Every other line is `<module>\t<kind>\t<dir>\t<file>\t<count>`:
  - `<module>` is the `VERIFY_STACKS` name;
  - `<kind>` is `lint` or `typecheck`;
  - `<dir>` is the package as the module's plan names it;
  - `<file>` is root-relative, or `-`;
  - `<count>` is a positive integer.
  `--accept` writes the lines sorted, under a header comment saying `agent-verify ratchet --accept` wrote it and the
  user commits it.
- **Read, fail-closed.** Once per run, `git show <merge-base>:<path>`, in memory (no temp file, per the AGENTS.md
  trap). A line that isn't a comment and doesn't match the format, or a duplicate key, means the whole baseline is
  ignored for the run: one warning names the line, and every step fails as on 0.7.0. If `git show` fails because the
  path isn't there, there's no baseline. Any other failure warns and also means no baseline.

## 2. fast and full: the step hook

`lib/verify/stacks.sh` runs each plan `step` line (`:88-99`). For a `lint` or `typecheck` step whose module, kind and
package have baseline rows, the command becomes `av_ratchet_step <module> <kind> <dir> <command>`. It's a function in
a new `lib/verify/ratchet.sh`, run inside `step` so its output goes to the step's log:
1. Run the command as `run_in` does. Exit 0 returns 0 (R8: a passing step is never touched).
2. Otherwise, call `av_call <module> counts <kind> <dir>`, the same call path as the other verbs, with the same
   environment and `AV_MODE`. Check every line against `^[^\t]+\t[1-9][0-9]*$`, and check the exit is 0, 2 or 3
   (R7). The comparison is a jq-free bash loop over at most the package's file count.
3. Every count at or below the baseline: append the "held by the ratchet" warning (`<label>: held by the ratchet,
   <n> findings, baseline <m>`) and return 0. `step` then prints WARN. Otherwise print `ratchet: <file> <old> → <new>`
   for each file that rose, then return the command's own exit status.

A step with no baseline rows keeps its plain command, so a repo without a baseline runs exactly as on 0.7.0 (R13).
`may-be-missing` lint steps keep their exit-127 handling before any ratchet (exit 127 is never counted).

## 3. The modules' `counts` verb

- **js** (`lib/stacks/js.sh`, new `js_counts`):
  - lint: the `lint` script body (`pkg_script_body`) must match a single eslint command (R2). Run `eslint <args>
    --format json` through `pm_exec_cmd` in the package, then count with jq: `.[] | select(.messages | length > 0) |
    [path, (.messages | length)]`, with the path made root-relative.
  - typecheck: the module's own `tsc --noEmit -p .`, or a `tsc` script (R3). Run `tsc --noEmit -p <project> --pretty false`
    (`.` unless the script names one), then count `^(.+)\([0-9]+,[0-9]+\): error TS` per file and `^error TS` as `-`.
  - Exit 2 when the tool exits with something other than 0 or 1 or prints nothing it can parse.
- **py** (`lib/stacks/py.sh`, new `py_counts`): lint is `ruff check --output-format json .` with the step's `uv run`
  prefix, counted per `.filename` (made root-relative as `PY_REL` does). typecheck exits 3.
- Tests stub eslint, tsc and ruff with scripts that print fixture output. The tools are never needed.

## 4. `agent-verify ratchet [--accept]`

A new core mode in `bin/agent-verify` (`:104`'s list, `km_res` at `:54`, the help header) and in `bin/kit-info`'s
core mode names (`:291`). `mode_ratchet` is in `lib/verify/ratchet.sh`:
- In each repo (`av_ws_each` in a workspace), for each applied module and each of its packages (`packages` verb), and
  for both kinds, it calls `counts`. Exit 3 rows go in the report as "can't count".
- It writes `.agent/ratchet/current.tsv` (baseline format) and `.agent/ratchet/report.md`. The report has a table of
  above, below and new rows against the merge-base's baseline.
- It prints `RATCHET: <n> rows, <a> above the baseline, <b> below, <c> packages not counted. Report:
  .agent/ratchet/report.md`, and exits 1 when `<a>` > 0 (R9). It writes no stamp.
- `--accept` (R10): the user check runs first, before any counting, as `bin/agent-verify` does for a `user` kit mode.
  Then it counts and writes the baseline file in the working tree. A note says to review and commit it. It refuses
  when the target's directory doesn't exist.

## 5. The change report

`lib/verify/diff.sh` adds the baseline path as a built-in risk rule labelled `lint baseline`, computed at run time from
§1's path (anchored, dots escaped). It is matched in `risk_label` before the `AV_RISK_DEFAULT` rules, so it shows under
"Needs attention" in `diff`. `full` writes no change report, so a hook that runs only in `full` prints `lint baseline: <path>`
before the summary, as `av_slots_attention` does (R12; plan.md). `RISK_PATHS` still wins with its own label, as D-11 says for
the defaults.

## 6. Why no new guard code (D-1 A)

An agent that edits the baseline on its branch changes nothing its own `fast` or `full` reads (R5: merge-base only).
The edit takes effect only once the user merges it, and the change report puts it first in the hand-off (R12).
`--accept` refuses inside Claude Code (R10). As ADAPTER.md says of `user` modes, that check "stops mistakes" and isn't a
boundary. The merge-base read is the boundary. In a run, a kit's `PROTECTED_PATHS` over its config directory also
refuses the edit.

**Known limit.** An agent committing straight onto the base branch would be reading its own baseline. The workflow
never does that (WORKFLOW-RULES: the user merges), and Hawthorne refuses merging into the base. D-1's option B, a guard for this
case, wasn't chosen.

## 7. Failure modes

| case | result |
|---|---|
| no base branch or merge-base | no baseline; steps fail as on 0.7.0 |
| malformed baseline | ignored for the run, one warning; steps fail as on 0.7.0 |
| `counts` exits 3 | step fails as on 0.7.0, plus "the module can't count it" |
| `counts` exits 2, another status, or a bad line | step fails, naming module and verb |
| lint script also runs prettier (`eslint . && prettier --check .`) | js exits 3 (R2), so a prettier failure is never hidden |
| a new warning under `--max-warnings 0` | counted (R2 counts warnings), so the count rises and the step fails |
| a file renamed, or a new file with findings | above a baseline of 0, so the step fails; the user re-accepts |

## 8. Security and privacy

The baseline holds paths and counts only, never finding text. Tests use synthetic packages. No production action.

## 9. State machine and formal model

None: the ratchet is a pure comparison with no states. R8's property test covers the one invariant.

## 10. Locked edits and locked tests

No locked edit. The planner recounts these on the stage branch's HEAD:
- `tests/test-verify-docs.sh:23-28`, which reads AGENTS.md's `agent-verify` range (the header stays 18 lines: five locked tests pin `3,20`, plan.md);
- `tests/test-verify-core.sh:157`, which checks the mode words in `-h`;
- `tests/test-verify-kit-modes.sh:276`, the core modes list, which a new mode doesn't break;
- `tests/test-verify-stacks.sh`, the module protocol, where an unknown verb exits 3;
- any test that counts `AV_RISK_DEFAULT` or the "Needs attention" lines of a fixed diff (none found by grep on
  2026-12-11).
