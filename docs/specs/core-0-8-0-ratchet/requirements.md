# core-0-8-0-ratchet: the lint ratchet

Roadmap row IA-5.1 (v0.8.0; backlog B-10), from INBOX.md 5a. Stage S3 of campaign core-0-8-0 (roadmap-1-0 D-5 A),
the third of six.

**Status:** draft, 2026-12-11, for the user's approval.

**Decisions** (this spec's `decisions.md`), both decided by the user on 2026-12-11:
- **D-1 A:** no guard code. The merge-base read (R5), the Needs attention line (R12) and the user-only `--accept`
  (R10) keep agents off the baseline. No task is +1 review.
- **D-2 A:** M1 2026-12-11, M2 2026-12-13.

**Decided in this spec, no brief needed** (reversible, and inside the roadmap's limits):
- Counts are per file (INBOX.md 5a), with `-` for findings that name no file. Per-package counts, the INBOX's
  fallback, aren't needed: the core's parsers read the tools' JSON or one-line formats, which tests pin with fixtures.
- The baseline sits next to the repo's config file, so no new adapter key and no locked fixture edit are needed
  (design §1).
- The mode is `agent-verify ratchet`, not INBOX.md's `baseline`: the workspace mock already names a kit mode
  `baseline` (`tests/mocks/workspace/kit/adapter.conf:38`), and a core mode's name would make that kit mode fail
  `kit-info health`.
- The core's parsers are eslint, tsc and ruff (the roadmap row). pyright and mypy answer "can't count" (exit 3), so
  their steps fail as on 0.7.0. They go in the backlog.
- A user-accepted baseline isn't a loosening an agent makes. CORE-RULES forbids loosening a check "without the user".
  The user writes this baseline (R9) and commits it, and fast reads it only from the base branch (R5).

**Already decided:** roadmap-1-0 D-4 A (IA-5.1 is in v0.8.0), D-5 A (this is S3, one spec a night), D-6 A (this spec
sets B-10 `specced`; release-0-8-0 ticks the row). Campaign core-0-8-0 D-5 A (S3 runs tonight, stacked on S1 if S1
isn't merged). Campaign core-0-7-0 D-7 A: no task owns a locked test or a pinned source unless the user edits it at the
check-in.

## Context

**The problem.** `agent-verify fast` lints and typechecks whole packages (`lib/stacks/js.sh:121-127`,
`lib/stacks/py.sh:77-79`). A repo with existing lint debt fails `fast` on every change, even one that adds no new
finding. The only way around it is `SKIP=lint` (`lib/verify/run.sh:47-52`), which turns lint off for the whole repo,
new findings included. INBOX.md 5a calls this the biggest gap for existing ("brown") code.

**Users.** People who enable a kit on a repo that already has lint or type errors, and the agents working there. Agents
need `fast` to fail only on what they made worse. The user needs a baseline that only they can raise.

**Why now.** It's a v0.8.0 row (roadmap-1-0 D-4 A), and S1's agent-verify changes are what it builds on (campaign
"Stages", S3 depends on S1).

## Requirements

**The module verb**

R1. WHEN the driver calls a stack module as `<module> counts <lint|typecheck> <dir>` THE module SHALL print one
`<file>\t<count>` line for each file under `<dir>` that has at least one finding, with `<file>` relative to the repo
root, and one `-\t<count>` line for findings that name no file. It SHALL exit 0 when it counted (no lines means no
findings), 3 when it can't count that package's step, and 2 when the tool failed.

R2. WHEN the core's js module counts `lint` THE module SHALL count only when the package's `lint` script is a single
eslint command (no `&&`, `||`, `;`, `|`, `$(`, a backquote or a redirection). It SHALL count every eslint message,
errors and warnings alike, fatal parse errors included. Otherwise it SHALL exit 3.

R3. WHEN the core's js module counts `typecheck` THE module SHALL count only when the package's typecheck step is
`tsc --noEmit -p .` (the module's own), or a typecheck script that is `tsc --noEmit` with at most a `-p` or `--project`
argument. It SHALL count each `error TS` line. Otherwise (`tsc -b`, other flags, any shell operator) it SHALL exit 3.

R4. WHEN the core's py module counts `lint` THE module SHALL count ruff's JSON findings for the package's own
`ruff check .` step, with the same `uv run` prefix. For `typecheck` (pyright, mypy) it SHALL exit 3.

**fast and full**

R5. WHEN a `lint` or `typecheck` step fails in `fast` or `full` THE driver SHALL read the baseline only from the
merge-base commit with the base branch, never from the working tree or the branch's own commits. IF there is no
merge-base, no baseline file there, or no row for that module, kind and package, THEN the step SHALL fail as on 0.7.0.

R6. WHEN that baseline has rows for the failing step's module, kind and package THE driver SHALL call the module's
`counts` verb. IF every current count is at or below its baseline count (a missing baseline row counts as 0) THEN the
step SHALL pass with a warning, so its line shows WARN. The warning SHALL say the step is held by the ratchet and give
both totals, and the step's log SHALL keep the tool's output. OTHERWISE the step SHALL fail, and its output SHALL list each file whose count went up, with both counts.

R7. IF the `counts` verb exits 3 THEN the step SHALL fail as on 0.7.0, with one line saying the module can't count
it. IF it exits with any other status that R1 doesn't allow, or prints a line that isn't `<file>\t<count>`, THEN the
step SHALL fail, naming the module and the verb.

[PROPERTY] R8. The ratchet SHALL never change a step that passed, and never a step of a kind other than `lint` or
`typecheck`. A failing step SHALL pass only if no current count is above its baseline count. Over generated baselines
and counts, the step's verdict SHALL equal "every count at or below the baseline" whenever the module could count.

**The ratchet mode**

R9. WHEN the user runs `agent-verify ratchet` THE driver SHALL count every package of every applied module (as with
`--all`), for both kinds. It SHALL write `.agent/ratchet/current.tsv` and a report, `.agent/ratchet/report.md`, that
compares the counts with the merge-base's baseline. It SHALL print one summary line: rows, above, below, and packages
it couldn't count. It SHALL exit 1 when a count is above the baseline, otherwise 0. It writes no stamp.

R10. WHEN `agent-verify ratchet --accept` runs THE driver SHALL write the current counts to the baseline file in the
working tree, and print that the user commits it. IF `CLAUDECODE` is set, or stdin or stdout isn't a terminal, THEN it
SHALL exit 2 before counting, as a kit `user` mode does (ADAPTER.md, "Kit verify modes").

R11. WHEN a kit lists a `VERIFY_KIT_MODES` item named `ratchet` THE `kit-info health` check SHALL FAIL it as a core
mode's name, and `agent-verify ratchet` SHALL run the core's mode.

**Seen in review**

R12. WHEN a branch changes the baseline file THE change report SHALL list it under "Needs attention" as `lint
baseline`, in `diff` and in `full`.

**Unchanged**

R13. WHILE a repo has no baseline file on its base branch THE driver's `fast`, `full`, `diff`, `audit` and `paths`
SHALL behave as on 0.7.0 on both mock kits, and every locked test SHALL pass unchanged.

R14. WHILE the run is in a workspace THE ratchet SHALL work per repo: each repo's own baseline from its own merge-base,
and `agent-verify ratchet` covering every repo.

**Docs**

R15. ADAPTER.md SHALL document the `counts` verb (verb table), `ratchet` as an `AV_MODE` value, the baseline's place
and format, and what the core's parsers count. `bin/agent-verify --help` SHALL list the mode within its 18-line header, so AGENTS.md's help
range SHALL match it. `release-notes.md` SHALL hold the CHANGELOG and MIGRATION lines and the known limits.

## What changes and what must not

- **Changes:** `bin/agent-verify`, `bin/kit-info` (the core mode names), `lib/verify/` (a new `ratchet.sh`, the step
  hook in `run.sh` or `stacks.sh`, `diff.sh`'s rule), `lib/stacks/js.sh`, `lib/stacks/py.sh`, ADAPTER.md, new test files, `release-notes.md`.
- **Must not change:** any guard or hook (`hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`'s protection,
  `lib/hawthorne/policy.sh`; D-1 A). Also no locked test, fixture, mock line, `agents/*.md` or
  `skills/*/SKILL.md` source, and no adapter key.

## Out of scope

- pyright and mypy counts, and any kit's own module's parsers (a kit's module answers `counts` itself).
- Raising the baseline automatically when counts drop. The report says which files dropped, and the user accepts.
- Following a renamed file's findings. A renamed or new file with findings counts above its baseline of 0.
- Characterization tests, the `change` spec type and the onboarding additions (INBOX.md 5b-5d: v0.9.0 and later).

## Milestones

Targets from D-2 A.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, for tonight's stage | 2026-12-11 |
| M2 | core-0-8-0-ratchet merged into main | 2026-12-13 |
