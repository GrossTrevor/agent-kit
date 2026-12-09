# core-0-8-0-verify: agent-verify's tier 2 rows and B-68's guard fixes

Roadmap rows C-21, C-23, C-24, C-40 and C-41 (v0.8.0; backlog B-1 to B-5), plus the fixes from the attended review of
core-0-6-2's round-8 guard fix (B-68, roadmap-1-0 D-4 A). Stage S1 of campaign core-0-8-0 (roadmap-1-0 D-5 A), the
first of six.

**Status:** draft, 2026-12-09, for the user's approval.

**Decisions** (this spec's `decisions.md`), both decided by the user on 2026-12-09:
- **D-1 A:** M1 2026-12-10, M2 2026-12-12.
- **D-2 A:** the new scanner excludes apply to semgrep (`full` and `audit`) and `audit`'s working-tree gitleaks only,
  never to `full`'s gitleaks over branch commits.

**Decided in this spec, no brief needed** (reversible, and inside the roadmap's limits):
- The key is `SCAN_EXCLUDES_UNTRACKED`, not C-23's `SCAN_EXCLUDES`: that name is the built-in array in
  `lib/verify/scan.sh:11`, which the locked `tests/test-slot-suggest.sh:113` reads by name. The key is adapter-only
  (as `VALUE_EXCLUDE` is): it narrows a scanner, so a repo's config or the environment never sets it.
- C-41's versions show in `kit-info tools` only. `agent-verify paths` keeps its `<tool> ok` rows, which the locked
  `tests/test-verify-paths.sh:186-189` anchors at the line's end.
- A kit probe's exit 4 (C-40) in agent-verify's semgrep check means "semgrep isn't usable here": `full` falls back or
  fails as it does today for a broken semgrep. Only exit 0 ever reads as working.
- The guard refuses more spellings and accepts the false refusals that come with them (R3, R4), as round 7 did for a
  key before a backslash: the guard is fail-closed (AGENTS.md, "Kit hooks").

**Already decided:** roadmap-1-0 D-4 A (B-68 is reviewed before S1, its fixes land here), D-5 A (this is S1, one spec
a night), D-6 A (this spec sets B-1 to B-5 and B-68 `specced`; release-0-8-0 ticks the roadmap rows), D-7 A (no
structured output here: that's core-0-8-0-review). Campaign core-0-7-0 D-7 A: no task owns a locked test or a pinned
source unless the user edits it at the check-in.

## Context

**The problem.** The work kit still carries copies of five agent-verify behaviours the core lacks (the 0.4.0 plan's
tier 2 and 3, `~/kits/core-0.4.0-plan.md`):
- **C-21.** A kit can't add its own lines to the change report's "Needs attention": only core files can, through the
  internal `AV_ATTENTION_HOOKS` (`lib/verify/diff.sh:12`). The kit's interim is its own `RISK_REPORT_CMD`.
- **C-23.** `full` decides semgrep works by `semgrep --version` (`lib/verify/scan.sh:82-88`), which passes for a
  semgrep that then can't scan; the kit's `kit_probe_tool semgrep` runs a real scan but only `kit-info tools` asks it.
  And the scanners' excludes are a fixed list (`scan.sh:11`), so untracked build output a kit knows about is scanned.
- **C-24.** `full` stops at the first failing scanner (`lib/verify/run.sh:94`, `step` → `fail_now`), so a run that
  fails on semgrep never says whether gitleaks or the value rules would also fail: one re-run per scanner.
- **C-40.** A kit can't say a tool doesn't apply on this machine (an unconfigured server): `kit_probe_tool` has exits
  0, 1 and 3 (ADAPTER.md:518), so the kit marks such tools `required` with a note that they read ok.
- **C-41.** `kit-info tools` shows `ok` without the version, so a report doesn't say which gitleaks or semgrep ran.

**B-68.** The attended review (`.agent/review/b68-core-0-6-2-r8-fix.md`, 2026-12-09, Codex second opinion) found
that `av_extra_fast_guard` (`lib/verify/config.sh:62-80`) lets an `EXTRA_FAST_CMD` set a guard key for the step:
- regression in abef7af: `env PROTECTED_TESTS${e}=x <step>`, `…$e=x`, `…$(:)=x` (b793785 refused all three);
- open since round 7: `((PROTECTED_TESTS++))`, `((++PROTECTED_TESTS))`, `(( PROTECTED_TESTS-- ))`,
  `(( PROTECTED_TESTS = 1 ))`, `(( PROTECTED_TESTS += 1 ))`, `let "PROTECTED_TESTS = 1"`, each then exported;
- the comment and ADAPTER.md:209-216 claim more than the code does ("every operator that assigns counts").

**Who:** kit authors (the keys, the verb, the exit), and every agent and person reading `full`'s output or the
change report. **Why now:** the first stage of v0.8.0, and the review/lean stages build on C-21's verb (IA-8's knip
lines) and on C-40/C-41's probes (IA-11.1's reviewer tool).

## Requirements

### The guard (B-68)

- **R1.** WHEN `EXTRA_FAST_CMD` holds a guard key's name (`AV_GUARD_KEYS` or `AV_STEP_HIDDEN_KEYS`) followed directly by
  one or more expansions (`$name`, `${…}`, `$(…)`, a backquoted command) and then an assigning operator, THE guard
  SHALL exit 2 naming the key, and the step SHALL NOT run.
- **R2.** WHEN `EXTRA_FAST_CMD` holds a guard key's name that is not preceded by `$`, `{` or a name character, followed
  by blanks and then an assigning operator (`=`, `+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=`, never
  `==`, `!=`, `<=` or `>=`), THE guard SHALL exit 2 naming the key.
- **R3.** WHEN `EXTRA_FAST_CMD` holds a guard key's name with `++` or `--` directly before it, or after it (across
  blanks too) and not followed by a name character or `-`, or `++` before it across blanks, or (on a line holding `((`
  or a `let` word) `--` before it across blanks, THE guard SHALL exit 2 naming the key. (`grep -- BASE_BRANCH f` and
  `grep BASE_BRANCH --count f` still run.)
- **R4.** [PROPERTY] THE guard SHALL refuse every line round 7's and round 8's tests refuse, and SHALL let run every
  line they let run (`tests/test-verify-guard-keys-d13-r7-0-6-2.sh`, `…-r8-0-6-2.sh`, unchanged), and for every guard
  key and every generated line that places an R1 to R3 spelling where bash assigns (an `env` or command prefix,
  `export`, `declare`, `((…))`, `$((…))`, `let`) and in which bash does set the key for the step, the guard SHALL refuse
  the line (at least 200 generated lines; a line bash refuses to parse is skipped and counted). The converse isn't
  required: R5's false refusals are by design.
- **R5.** THE comment above `av_extra_fast_guard` and ADAPTER.md's `EXTRA_FAST_CMD` paragraph SHALL list the spellings
  the guard recognises, the read-only lines it refuses as a result (a key before a backslash; a key followed by an
  expansion then `=` in a plain argument, such as `grep "PROTECTED_TESTS${s}=x" f`; a spaced `KEY = x` or `KEY ++`
  argument), and the spellings it doesn't read; neither SHALL say "every operator that assigns".

### Module `attention` verb (C-21)

- **R6.** WHEN `agent-verify diff` collects a repo's changes and the merge-base is known, THE driver SHALL call each
  applied module's `attention <merge-base>`; exit 3 adds nothing; exit 0 adds each non-empty stdout line as a Needs
  attention item, each raising the count and making the level RISK; any other exit SHALL fail the run at a step naming
  the module and verb.
- **R7.** WHEN the module writes markdown to the file `AV_SECTION` names, THE change report SHALL include it under a
  `### <module>` heading inside "Needs attention", at most 200 lines; THE driver SHALL remove that file before the call,
  so a stale one is never shown.
- **R8.** WHEN `agent-verify full` runs, THE driver SHALL call each applied module's `attention` the same way after the
  scanners and before the stamp is written, and SHALL print its lines with the other attention lines before the
  summary; a failing `attention` call SHALL fail the run with no stamp written.
- **R9.** IN a workspace, THE driver SHALL call `attention` per repo, with that repo's merge-base, and prefix each line
  with the repo's name, as the other change-report lines are.

### Scanner probe and excludes (C-23)

- **R10.** WHILE the kit defines `kit_probe_tool`, WHEN `full` or `paths` decides whether semgrep works, THE driver
  SHALL ask `kit_probe_tool semgrep` first, under `KI_TOOL_TIMEOUT` seconds (default 60): exit 0 works; exit 1 doesn't,
  with its first line as the reason; exit 3 falls through to `semgrep --version` as today; exit 4 doesn't, the reason
  starting "not applicable here"; any other exit, a timeout or a crash doesn't, the reason naming it.
- **R11.** THE adapter SHALL have a list key `SCAN_EXCLUDES_UNTRACKED`, default empty, read from the adapter only: a
  value in a repo's config or the environment SHALL NOT be read.
- **R12.** WHEN `full` or `audit` scans a repo, THE driver SHALL add each valid item of `SCAN_EXCLUDES_UNTRACKED` that
  git tracks nothing at or under, in that repo, to semgrep's excludes, and (D-2 A) to the allowlist of `audit`'s
  working-tree gitleaks scan only; never to the gitleaks scan of the branch's commits.
- **R13.** IF an item is tracked (git lists a file at or under it), THEN THE driver SHALL leave it out and warn once per
  run naming the item and the repo. IF an item is invalid (absolute, empty, with a `..` segment, a glob character
  `*?[`, a leading `-`, a tab or a newline), THEN THE driver SHALL leave it out and warn, and `kit-info health` SHALL
  FAIL naming it.
- **R14.** [PROPERTY] With `SCAN_EXCLUDES_UNTRACKED` set, the findings `full` reports SHALL be the findings it reports
  with the key unset, minus those in untracked files under valid items, for any mix of tracked and untracked items
  (at least 50 generated cases).

### Every scanner in full (C-24)

- **R15.** WHEN a scanner step fails in `full` (the code scan: "rule packs exist", "semgrep, new findings", "code
  scanner works", "fallback code scan, new findings"; "gitleaks works", "secret scan, branch commits"; "risky values in
  added lines"), THE driver SHALL show its log tail as today and go on to the next scanner, skipping only the steps of
  the same scanner that need the failed one ("secret scan" after "gitleaks works"; "semgrep, new findings" after "rule
  packs exist"); in a workspace it SHALL go on to the next repo's scanners.
- **R16.** WHEN every scanner has run and one or more failed, THE run SHALL fail with `VERIFY full: FAIL — at
  "<first failed label>"`, followed, when more than one failed, by `; also failed: "<label>", …` in the order they ran
  (with the repo's name in a workspace), and a line before it listing each failed scanner with its log path.
- **R17.** [PROPERTY] IF any scanner step failed, THEN `full` SHALL exit 1 and SHALL NOT write the verify stamp, for any
  subset of failing scanners in any repo (at least 30 generated cases across both mocks).
- **R18.** Build, test, module and extra steps SHALL still stop the run at their first failure, before any scanner runs.

### Probes: not applicable, and versions (C-40, C-41)

- **R19.** WHEN `kit_probe_tool <name>` exits 4, THE `kit-info tools` row SHALL show `-` as its status and the probe's
  first line as its note, whatever the tool's need, and the tool SHALL NOT be in "Needs attention" or change the exit.
- **R20.** WHEN a probe succeeds and prints output, THE `ok` row SHALL end with the first non-empty line, at most 60
  characters, after the note; the core's gitleaks and semgrep probes SHALL print the version line they read on success.
- **R21.** ADAPTER.md's `kit_probe_tool` row SHALL document exit 4.

### Compatibility and release

- **R22.** With `SCAN_EXCLUDES_UNTRACKED` unset, no module answering `attention`, no kit probe exiting 4 and at most
  one failing scanner, both mock kits SHALL behave as on 0.7.0, and every locked test SHALL pass unchanged, apart from
  the fixture lines the user adds at the check-in before S1 (design.md, "Locked edits").
- **R23.** `SCAN_EXCLUDES_UNTRACKED` SHALL have a default in `lib/adapter.sh`, a row in ADAPTER.md and in MIGRATION.md's
  "New adapter keys", a case in a new `tests/test-kit-info-*` file, and a value in the web mock's `adapter.conf`.
- **R24.** THE spec SHALL have `release-notes.md` naming every behaviour change, the new key, the verb, the exit and
  the guard's new refusals.

## What changes, and what must not

- Changes: `lib/verify/config.sh`, `scan.sh`, `run.sh`, `modes.sh`, `diff.sh`, `stacks.sh`, `paths.sh`, `audit.sh`,
  `workspace.sh` (if R15's walk needs it); `lib/install/tools.sh`; `lib/adapter.sh`; `bin/kit-info` (health);
  ADAPTER.md, MIGRATION.md; `tests/mocks/web/kit/adapter.conf` (one added line); new test files.
- Must not change: any `agents/*.md` or `skills/*/SKILL.md` (no render sums move), any locked test, an existing mock
  line, the hooks, the installer (`tools/kit-install.sh`, `lib/install/place.sh`, `rules.sh`), the verify stamp's
  format, and `agent-verify paths`' tool rows.

## Out of scope

- IA-8's knip lines (core-0-8-0-lean uses this verb), structured output for verify results (core-0-8-0-review, D-7 A),
  the lint ratchet (core-0-8-0-ratchet).
- Applying `SCAN_EXCLUDES_UNTRACKED` to the value rules, e2e discovery or the slot scans, which keep the built-in list.
- The guard's documented gaps that remain: a name built by an expansion or an ANSI-C escape inside it, a key set
  through `read`, `printf -v`, `mapfile`, a `for` loop or a nameref.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, and the S1 fixture lines in place | 2026-12-10 |
| M2 | core-0-8-0-verify merged into main, after its guard round's own review | 2026-12-12 |

Targets per D-1 A (proposed, an estimate): S1 runs on the night of 2026-12-10 (roadmap-1-0 D-5 A), and the guard task's
"+1 review" takes a day.
