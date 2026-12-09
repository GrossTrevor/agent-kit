# core-0-8-0-verify: plan

C-21, C-23, C-24, C-40 and C-41 (agent-verify's tier 2 rows) and B-68's guard fixes, for Moab campaign core-0-8-0's
stage S1: one unattended Hawthorne night, Thursday 2026-12-10, 10 h budget, one foreground task at a time (campaign
D-1 A, roadmap-1-0 D-5 A). Inputs: requirements.md (R1-R24, milestones M1 and M2), design.md (§1-§6, "Failure modes",
"Locked edits"), tasks.md (T1-T11), decisions.md (D-1 A, D-2 A, both decided), campaign.md (S1's exit criteria, Scope
limits, Delegation). The code and every test file were read on main at `9ead238`; nothing under `tests/`, `lib/` or
`bin/` changed since design.md's recount at `7302a96`.

## Open questions

None (D-3 A, decided by the user on 2026-12-09: at the check-in, right after the user's `test(T5)`, the lead
commits `feat(T6)`, the key and its two doc rows; Needs attention 1).

## Needs attention

1. **The check-in's two commits, on the stage branch, before prep (D-3 A).** The stage branch is `ship/<the S1
   branch>`; `ship/core-0-8-0-s1-core-0-8-0-verify` by 0.7.0's pattern (a guess: `moab status core-0-8-0` names it once
   prep has made it, and `campaign.json` has no S1 branch yet).
   - The user's locked edit, `test(T5): …`: one line `SCAN_EXCLUDES_UNTRACKED` appended to each of
     `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (after `FORECAST_WORKDAYS`, no tab,
     no value: the default is empty, and the full fixture's demo kit doesn't set it).
   - Then the lead, `feat(T6): register SCAN_EXCLUDES_UNTRACKED (default, ADAPTER.md and MIGRATION.md rows)`, three
     added lines and nothing else:
     - `lib/adapter.sh`, appended after `FORECAST_WORKDAYS` (`:118`), so KA_KEYS order matches the fixtures:
       `"SCAN_EXCLUDES_UNTRACKED|l||<one-line description: untracked paths excluded from semgrep and audit's
       working-tree gitleaks scan; adapter-only>"`;
     - `MIGRATION.md`, "New adapter keys", after `FORECAST_WORKDAYS` (`:134`): `` | `SCAN_EXCLUDES_UNTRACKED` (0.8.0) |
       (none) | kit | optional: … | ``;
     - `ADAPTER.md`, `### Verification`, after the `VALUE_EXCLUDE` row (`:102`): `` | `SCAN_EXCLUDES_UNTRACKED` |
       none | list: … Adapter-only | ``. Its first cell names only this key (`tests/test-kit-info-verify-kit.sh:197-200`
       counts one row per scanner key by its first cell).
   - Check, before prep: `bash tests/test-kit-info.sh && bash tests/test-steps-docs.sh && bash tests/test-migration.sh
     && bash tests/test-kit-info-verify-kit.sh && bash tests/test-pipeline-keys.sh`.
   - Measured on scratch copies of `9ead238` (`git archive`, no history): with only the two fixture lines,
     `tests/test-kit-info.sh` fails 3 of 178 ("every key has its documented default…", "get SCAN_EXCLUDES_UNTRACKED is
     its default", "every key the kit sets is read…") and `tests/test-steps-docs.sh` fails 1 of 147 (it runs
     test-kit-info.sh, `:259-261`); `tests/test-kit-hooks-keys.sh` and `tests/test-migration.sh` pass. With the three
     registration lines and the web mock's line added too, the whole `tests/run.sh` passes: 305 of 305, shellcheck
     run (pre-scan (b)).
   - The night's T6 then owns the key's behaviour, health, the mock line and the final wording of both doc rows.
2. **Test-only boxes are folded into their implementers, as every plan in this repo has done** (the overstreet, tidy,
   status and backlog plans; approved each time). tasks.md's T1, T3, T5, T7 and T9 write tests that fail until T2, T4,
   T6, T8 and T10 land, and `tests/run.sh` runs every `tests/test-*.sh`, so merged alone each would turn `fast` red on
   the stage branch, and the Hawthorne loop already runs the test-writer and then the implementer inside one task
   (`skills/hawthorne/SKILL.md`, the loop's step 3). So the night has six tasks, T2, T4, T6, T8, T10 and T11; every
   tasks.md id keeps its number, and the Task index's `tasks.md` column maps each row to its boxes. The test-writer
   commits `test(<row id>): …`, the implementer `feat(<row id>): …`. The user's fixture commit keeps the subject
   `test(T5)` that design.md gives it; `kit-status --check` only reads subjects as evidence for a row, so the extra
   subject does no harm (`lib/status/check.sh:24-29`).
3. **The night is one chain: T2 → T4 → T6 → T8 → T10 → T11.** tasks.md's shared-file orders (ADAPTER.md T2 → T4 → T6
   → T10; `lib/verify/scan.sh` T4 → T6 → T8; `run.sh` and `modes.sh` T8 → T10) leave no two tasks free to run apart,
   and T11 needs them all. So a park blocks every task after it. T2, the guard, is first and the riskiest. See "Risks
   for the night".
4. **+1 review for T2** (tasks.md; AGENTS.md "Rules for changes"; S1's exit criterion 6). The finish's review with
   the Codex second opinion covers the whole spec. If its fix round touches `lib/verify/config.sh` or ADAPTER.md's
   `EXTRA_FAST_CMD` paragraph, that fix round gets its own reviewer pass (with the Codex second opinion), on just
   those changes, before the verifier, if the night has time; otherwise it is the first thing by day on 2026-12-11,
   before the user merges (M2 2026-12-12, D-1 A).
5. **`agent-verify fast` takes about 15 minutes here**, past the 600 s foreground limit: the lead starts it with
   `run_in_background` and waits for the notification. Each task's `- verify:` line holds the task's own new tests
   first, then the locked tests it touches; the run's loop adds `agent-verify fast` after it (the Hawthorne skill,
   step 5). Run the verify line first and `fast` after it, never both at once: `tests/test-tools-check.sh` times a
   probe, and `tests/run.sh` runs it alone for that reason. One agent-verify per checkout at a time
   (CLAUDE.local.md). A verify line that may pass 600 s (T6's and T8's run `tests/test-verify-scan.sh` and
   `test-verify-audit.sh`) also starts with `run_in_background`.
6. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
   test`) for UI journeys and HTTP endpoints. This spec changes command-line tools (agent-verify, kit-info) and docs,
   with no UI journey or HTTP endpoint. Each new test drives `$CORE/bin/agent-verify` or `$CORE/bin/kit-info` end to
   end on scratch copies of both mocks under `tests/lib.sh`'s throwaway `HOME`.
7. **What the run's guard refuses on a command line** (CLAUDE.local.md): an env file's name, git's hook-skipping flag,
   the user's Moab commands, a cloud provider's name, and the bare word for the Claude CLI as an argument. No verify
   line below holds one. A test that needs such a word (a gitleaks fixture naming an env file, a stub) writes it from
   inside the test file, assembled as `tests/test-kit-health-precommit.sh:29` does, and agents read such files with
   the Read tool.
8. **R22's "behave as on 0.7.0" and R15 read together.** With one failing scanner, 0.8.0 still runs the later
   scanners (R15), so their step lines and design §5's `scanners failed:` list are new output. tasks.md T7 pins what
   stays: the same exit, no stamp, and the FAIL line byte for byte. Every locked test reads the FAIL line with an
   unanchored `FAIL — at "<label>"` or `^VERIFY full: FAIL — at "<label>"` (pre-scan (c)), so that reading holds. Not a
   question: tasks.md settles it.

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

Recounted on main at `9ead238`: `git ls-files tests/` lists 346 files, 304 of them `tests/test-*.sh`. The run's
test guard locks `tests/*` (`lib/kit-rules.sh:50`), and `.kit/verify.env`'s `PROTECTED_TESTS` adds `tests/test-*.sh
tests/lib.sh tests/run.sh tests/stub-claude.sh`. None of the seven new test files exists yet. Also checked: the 28 sums
in `tests/fixtures/render-0.4.0.sha256` (no task touches `agents/` or `skills/`), the guards and hooks (no task touches
`hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh` or `lib/hawthorne/`), and the installer (`tools/kit-install.sh`,
`lib/install/place.sh` and `rules.sh` are untouched; `lib/install/tools.sh` is in requirements.md's "What changes").

**Result: the user's two fixture lines are the only locked edit. No other is needed,** with each constraint below
kept by the task named:

- **(a) The fixtures.** `tests/test-kit-info.sh:22,99` compare `kit-info --json`'s keys with the two fixtures;
  `tests/test-steps-docs.sh:259-261` runs it; `tests/test-kit-hooks-keys.sh:145-150` and `tests/test-steps-docs.sh:241`
  read the fixtures for other keys only. One appended line each, and the key appended last in `lib/adapter.sh`
  (`tests/test-pipeline-keys.sh:58-63` pins only the block after `EVIDENCE_DOCUMENTED`). Measured: Needs attention 1.
- **(b) The scratch copy with the whole registration** (both fixture lines, the three registration lines and the web
  mock's `SCAN_EXCLUDES_UNTRACKED=mock-out`), `tests/run.sh` with shellcheck, `TEST_JOBS=8`, about 21 minutes:
  `# tests 305`, `# pass 305`, `# fail 0`, `ok - shellcheck (389 files)` (every one of the 304 test files, plus
  shellcheck). So option A's commit is enough on its own, and the web mock's line breaks no locked test.
- **(c) Scanner FAIL lines and step counts (T8).** Every locked check of a scanner failure matches the FAIL line's
  start or an unanchored label: `tests/test-verify-exit.sh:199` (`^VERIFY full: FAIL — at "fallback code scan, new
  findings"`), `tests/test-verify-review-s2e.sh:198`, `tests/test-verify-values-ws-vendored.sh:166`, and the
  `fail_label` helpers (`tests/test-verify-scan.sh:218-220`, `test-verify-audit.sh:232-234`,
  `test-verify-value-exclude.sh:111-113`, `test-verify-stacks.sh:133-135`, `test-verify-plan-root.sh:183-185`), which
  take the first `FAIL — at "<label>"` on the line, so `; also failed: …` after it changes nothing. No locked test
  anchors a FAIL line at its end, compares it whole, or counts a full run's steps. The `step_log` helpers
  (`test-verify-value-exclude.sh:120-121`, `test-verify-audit.sh:241-242`) take the last `full log: ` line, and only
  for the values scanner, which runs last. **T8's constraint:** the `scanners failed:` rows must not start with
  `full log: `, and `step` itself is unchanged (R18).
- **(d) `kit-info tools` rows (T4).** `tests/test-tools-check.sh:138-145` and `tests/test-tools-install.sh:212-218`
  read the first 23 characters and an unanchored note regex; no `ok` row is given a note regex
  (`test-tools-check.sh:156,163,175,209,228,249,259`, `test-tools-install.sh:256,270,271,435`). Also unanchored:
  `tests/test-install-review-s4b.sh:62` (`^  semgrep +ok`) and `tests/test-install.sh:114`'s `git[[:space:]]+ok\b`.
  `tests/test-verify-paths.sh:186-189` anchors `agent-verify paths`' `<tool> ok` at the line's end. **T4's
  constraint:** `paths` keeps discarding the probes' output (`lib/verify/paths.sh:86` sends it to `/dev/null` today);
  only `kit-info tools` shows versions. The web mock's `kit_probe_tool` answers 3 for every tool but `mocktool`
  (`tests/mocks/web/kit/adapter.sh:22-26`), so `full` on web-mock kits still uses `semgrep --version` after T6.
- **(e) The guard (T2).** Every line the locked guard tests let run was checked against R1-R3: round 7's controls
  (`--base=${BASE_BRANCH:-main}`, `test "$BASE_BRANCH" = main`, `MY_BASE_BRANCH=x`;
  `tests/test-verify-guard-keys-d13-r7-0-6-2.sh:172-177`), round 8's (`: "$SPECS_DIR$SUFFIX"`, `grep -q
  '^BASE_BRANCH$'`; `…-r8-0-6-2.sh:166-167`), D-13's twins (`echo PROTECTED_TESTS >/dev/null`, `XPROTECTED_TESTS`,
  `PROTECTED_TESTSX`; `…-d13-0-6-2.sh:176-186`) and `tests/test-verify-core.sh:278` (`env FAKE_IDS … IDENTIFIER_PATTERNS
  VENDORED_PATHS`). None has a key before blanks and an assigning operator, `++`/`--` next to a key, or a key followed
  by an expansion and then an operator. A grep of every test file for those shapes finds only two comments.
  **T2's constraint:** `$P` and `$O` in those tests are scratch paths; none holds a key name.
- **(f) Module `attention` (T10).** Every module a locked test applies answers an unknown verb with exit 3, or with
  exit 0 and no output: the core's `js.sh:269` and `py.sh:240`, the workspace mock's `stack-demo.sh` (exit 3 when
  `.demo/attention` is absent), and the scratch modules in `test-verify-scan.sh:118-147`, `test-verify-audit.sh:171-183`,
  `test-verify-diff.sh:74`, `test-verify-stacks.sh:81`, `test-verify-graph.sh:82`, `test-verify-followups.sh:70`, the
  guard tests' modules, and `test-verify-review-fixes.sh:99-106`'s `probe.sh` (no default arm: exit 0, nothing
  printed). Two scratch modules log every call (`calls-scanmod`, `mod-calls`); their checks are `has`/`hasnt` on
  `^scan…` (`test-verify-scan.sh:323-326,379-381,402`, `test-verify-audit.sh:645-646,701-702`), so an `attention`
  line in the log changes nothing. **T10's constraints:** exit 0 with no output and no section file adds nothing (no
  count, no level change, no heading), and `full`'s call runs outside any `step`.
- **(g) Health (T6).** `tests/test-kit-health-precommit.sh:966-1010` compares health's whole output on both mocks with
  a pinned copy of `bin/kit-info`, dropping only the tool, disk and notifier lines. **T6's constraint:** health prints
  nothing at all for a valid `SCAN_EXCLUDES_UNTRACKED` item (no PASS line), only `FAIL scan-excludes <item>: <why>` for
  an invalid one; the web mock's `mock-out` is valid. `bin/kit-info`'s header stays as it is (help range `3,37`).
- **(h) The built-in excludes.** `tests/test-slot-suggest.sh:113` reads `SCAN_EXCLUDES` from `lib/verify/scan.sh` by
  name, and `lib/slots/brief.sh:9` uses it. **T6's constraint:** the array keeps its name and items; the new key is
  read separately.
- **(i) Mocks.** Additions only: one line in `tests/mocks/web/kit/adapter.conf` (T6). T10's test needs a module that
  writes `AV_SECTION`, which `stack-demo.sh` can't ("writes nothing", its header): the test builds its own module in
  `$WORK`, never an edit to the mock. Tests that need `kit_probe_tool` cases build scratch adapters
  (tasks.md "Every task").
- Each new test file is locked once its `test(Tn)` commit lands. A wrong test gets a new file, never an edit or a
  `git reset` (AGENTS.md, Kit hooks).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 over `bin/*`, `lib/**/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts.
- **The verify lines.** Each task's `- verify:` line is the first bullet under its `### Tn` heading, one backticked
  command (`hw_plan_verifies`, `lib/hawthorne/run.sh:315-327`, reads the heading's second word as the id). They are
  tasks.md's, without `agent-verify fast` (the loop adds it, Needs attention 5), with one or two locked tests added
  where the pre-scan found a constraint.
- **Shared files, one task at a time** (tasks.md "Order"):
  - `ADAPTER.md`: the check-in's row (D-3 A), then T2 (`### Repo config keys`, the `EXTRA_FAST_CMD` paragraph,
    `:209-226`), T4 (`## adapter.sh`, the `kit_probe_tool` row, `:518`), T6 (the key's row in `### Verification`), T10
    (`### Stack modules and slots`: the verb table `:121-130` and the environment table `:111-119`).
  - `lib/verify/scan.sh`: T4 (`av_gitleaks_ok`, `av_semgrep_probe` only), T6, T8 (`av_scan`).
  - `lib/verify/run.sh` and `lib/verify/modes.sh`: T8, then T10.
  - `lib/adapter.sh`, `MIGRATION.md`: the check-in, then T6.
  - Only one task each: `lib/verify/config.sh` (T2), `lib/install/tools.sh` (T4), `lib/verify/paths.sh`,
    `audit.sh`, `bin/kit-info`, `tests/mocks/web/kit/adapter.conf` (T6), `lib/verify/workspace.sh` (T8, if needed),
    `lib/verify/diff.sh`, `stacks.sh` (T10), `release-notes.md` (T11).
- **Waves.** None: the chain above is strictly serial (Needs attention 3). A Hawthorne run takes one foreground task
  at a time anyway.

## Every task

- A new test file:
  - is mode 100755 (check with `git ls-files -s` after `git add`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 is separate from SC2317, and SC2154 flags
    names set by `printf -v`);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (write `touch -d @<epoch>`, build ids at run time), and
    email addresses only at `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history, and measures no time: `tests/run.sh`'s list of files that run alone is locked, so a new
    file can't join it. Timeouts are asserted by their verdict and reason, never by elapsed seconds.
- Tests:
  - source `tests/lib.sh`, run under its scratch `HOME`, and call the core by path (`$CORE/bin/agent-verify`,
    `$CORE/bin/kit-info`), never a copy found on PATH;
  - cover both mocks, copied to `$WORK`: `tests/mocks/web` and `tests/mocks/workspace`;
  - stub semgrep, gitleaks and bwrap first on PATH, and never reach the network (semgrep times out offline here,
    CLAUDE.local.md);
  - build their own scratch adapters and modules for `kit_probe_tool` and `attention` cases, never editing a mock;
  - capture output first, then grep (`pipefail`), and never read a loop from `< <(cmd)` where an empty result would
    read as success;
  - synthetic data only.
- Before committing: the task's verify line, then the "locked tests to run" listed with it.
- Git: one git command per Bash call; commit named paths only, never `-A` or `.` (the sandbox's placeholder files);
  never `SendMessage` to resume a subagent, start a fresh foreground one.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs and action scripts included): keep
  flagged values out of them.

## Tasks

### T2: The guard, B-68 (tasks.md T1 + T2) +1 review
- verify: `bash tests/test-verify-guard-keys-b68-0-8-0.sh && bash tests/test-verify-guard-keys-d13-r7-0-6-2.sh && bash tests/test-verify-guard-keys-d13-r8-0-6-2.sh && bash tests/test-verify-guard-keys-d13-0-6-2.sh && bash tests/test-verify-guard-keys-0-6-2.sh`
- goal: `av_extra_fast_guard` refuses a guard key set through an expansion before the operator, a spaced operator,
  `++`/`--` and `let`, and its comment and ADAPTER.md say exactly what it reads and what it refuses
- requirements: R1, R2, R3, R4, R5
- size: L (test about 220 lines, code about 40, comment and docs about 30)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T1, committed `test(T2): …`): `tests/test-verify-guard-keys-b68-0-8-0.sh` (new), on
    the fixture and helpers of `tests/test-verify-guard-keys-d13-0-6-2.sh` (copied into the new file, never sourced
    from the locked one), both mocks:
    - each B-68 line through `agent-verify fast --all`: `env PROTECTED_TESTS${e}=x <step>`, `…$e=x`, `…$(:)=x`,
      `((PROTECTED_TESTS++))`, `((++PROTECTED_TESTS))`, `(( PROTECTED_TESTS-- ))`, `(( PROTECTED_TESTS = 1 ))`,
      `(( PROTECTED_TESTS += 1 ))`, `let "PROTECTED_TESTS = 1"`, each then exported: exit 2, the message names the key,
      the step never runs;
    - the controls still run, with no guard key in the step: round 7's and round 8's (pre-scan (e)) and
      `grep -- BASE_BRANCH f`, `grep BASE_BRANCH --count f`;
    - R5's false refusals refused: a key before a backslash, `grep "PROTECTED_TESTS${s}=x" f`, a spaced
      `KEY = x` and `KEY ++` argument;
    - R4 as a property: at least 200 generated lines over every key of `AV_GUARD_KEYS` and `AV_STEP_HIDDEN_KEYS`,
      placing an R1-R3 spelling where bash assigns (env or command prefix, `export`, `declare`, `((…))`, `$((…))`,
      `let`). Each runs in a child bash with the key unset and `; export KEY; printenv KEY` appended; for each line
      where the child printed a value, `av_extra_fast_guard` must exit 2. Call it directly in a child bash, as
      `tests/test-verify-config-guard-keys.sh:125-136` sources `lib/verify/run.sh` and `config.sh` (`MODE=fast
      LOGDIR=<scratch>`), so 200 lines take seconds, not 200 agent-verify runs. A fixed `RANDOM` seed, printed on
      failure; lines bash can't parse are skipped and counted, and the count of checked lines is at least 200
      (S1 exit criterion 2);
    - it fails until the code lands.
  - code (implementer, tasks.md T2, committed `feat(T2): …`):
    - `lib/verify/config.sh`, `av_extra_fast_guard` only (design §2): the third copy `u` (expansions directly after a
      key removed, repeatedly, nested `${…}` and `$(…)` counted); R1 through the existing operator check on `u`; R2's
      spaced operator, not preceded by `$`, `{` or a name character, never `==`, `!=`, `<=`, `>=`; R3's `++`/`--`
      rules, with `--` before a key across blanks only on a line holding `((` or the word `let`. Any error in the
      function exits 2, never 0 (fail-closed). The comment above it rewritten per R5, without "every operator that
      assigns".
    - `ADAPTER.md`, the `EXTRA_FAST_CMD` paragraph under `### Repo config keys` (`:217-224`): the same list as the
      comment (what it recognises; the read-only lines it refuses, including make's spaced form, which it now
      refuses; what it doesn't read). 0.6.2's release notes stay as shipped.
- locked tests to run before committing: the four in its verify, `tests/test-verify-config-guard-keys.sh`,
  `tests/test-verify-config-guard-keys-review-s3.sh`, `tests/test-verify-core.sh`, `tests/test-clean.sh`
- deps: none (it starts after the check-in's two commits)
- risk: high. It is a guard: a wrong pattern either lets a step set a guard key (it fails open) or refuses ordinary
  lines in every kit's `EXTRA_FAST_CMD`. Fail-closed by construction (only adds refusals), five locked guard tests in
  its verify, a 200-line property, and the +1 review (Needs attention 4).

### T4: Probes: not applicable, and versions (tasks.md T3 + T4)
- verify: `bash tests/test-tools-na-version-0-8-0.sh && bash tests/test-tools-check.sh && bash tests/test-tools-install.sh && bash tests/test-verify-paths.sh && bash tests/test-install-review-s4b.sh`
- goal: a kit probe's exit 4 shows `-` and "not applicable here: …" in `kit-info tools` and never fails it; `ok`
  rows end with the version line, and the core's gitleaks and semgrep probes print theirs
- requirements: R19, R20, R21
- size: M (test about 150 lines, code about 35)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T3, committed `test(T4): …`): `tests/test-tools-na-version-0-8-0.sh` (new), with
    the `tools`/`row` helpers copied from `tests/test-tools-check.sh:126-149`, on both mocks and a scratch kit whose
    `kit_probe_tool` exits 4 for one required and one optional tool:
    - rows `-` with "not applicable here: <the probe's line>", not in Needs attention, exit 0 when nothing else is
      wrong;
    - `ok` rows end with the stubbed version (`git version 9.9.9`) after the note, or alone with no note, cut at 60
      characters; gitleaks' and semgrep's rows show their stubs' version lines; a probe that prints nothing adds
      nothing;
    - `agent-verify paths`' tool rows unchanged (`<tool> ok` at the line's end).
    It fails until the code lands.
  - code (implementer, tasks.md T4, committed `feat(T4): …`):
    - `lib/install/tools.sh`: `ki_probe` maps `kit_probe_tool`'s exit 4 to return 4 with its first line, and on
      return 0 prints the probe's first non-empty line; `ki_tools_run` prints the `-` row before the
      optional/required branch, and appends `· <version>` (60 characters at most) to `ok` rows (design §6).
    - `lib/verify/scan.sh`: `av_gitleaks_ok` echoes the version line it read, `av_semgrep_probe` echoes `semgrep
      --version`'s first line, both on success only. Their callers capture or discard stdout already
      (`scan.sh:152`, `audit.sh:43,143`, `paths.sh:86`), so nothing else prints it.
    - `ADAPTER.md`: the `kit_probe_tool` row (`:518`) documents exit 4.
- locked tests to run before committing: the four in its verify, `tests/test-install.sh`, `tests/test-install-keys.sh`,
  `tests/test-install-mocks.sh`, `tests/test-verify-scan.sh`, `tests/test-verify-audit.sh`, `tests/test-clean.sh`
- deps: T2 (ADAPTER.md)
- risk: medium. `kit-info tools` runs in every install, health and `moab preflight`, and its rows are read by seven
  locked tests (pre-scan (d)). `lib/install/tools.sh` is shared with `tools/kit-install.sh`'s report but is not one
  of the installer files the spec freezes.

### T6: The semgrep probe and the untracked excludes (tasks.md T5 + T6)
- verify: `bash tests/test-verify-scan-excludes-0-8-0.sh && bash tests/test-verify-semgrep-probe-kit-0-8-0.sh && bash tests/test-kit-info-scan-excludes-0-8-0.sh && bash tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-verify-scan.sh && bash tests/test-verify-audit.sh && bash tests/test-slot-suggest.sh`
- goal: `full` and `paths` ask the kit's probe about semgrep first; `SCAN_EXCLUDES_UNTRACKED`'s valid, untracked items
  leave semgrep's scan and `audit`'s working-tree gitleaks scan, never `full`'s commit scan; health FAILs an invalid
  item
- requirements: R10, R11, R12, R13, R14, R23, D-2 A
- size: L (tests about 330 lines, code about 120)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T5, committed `test(T6): …`; the user's fixture lines are already on the branch as
    `test(T5)`):
    - `tests/test-verify-semgrep-probe-kit-0-8-0.sh` (new): a scratch kit's `kit_probe_tool semgrep` exiting 0, 1, 3,
      4, 7, sleeping past `KI_TOOL_TIMEOUT=1`, and crashing; each gives `full`'s and `paths`' semgrep verdict (R10),
      with a stubbed `semgrep` that would say the opposite, so the probe's answer is what's measured;
    - `tests/test-verify-scan-excludes-0-8-0.sh` (new): untracked items excluded from semgrep (the stub records its
      arguments) and from `audit`'s gitleaks `dir` config, never from `full`'s `git` scan (D-2 A); a tracked item
      warned once and scanned; each invalid shape (absolute, empty, `..`, `*?[`, a leading `-`, a tab, a newline)
      warned and scanned; the key unread from a repo's config and from the environment; R14 as a property, at least
      50 generated mixes of tracked and untracked items, the findings equal to the unset run's minus those under valid
      untracked items;
    - `tests/test-kit-info-scan-excludes-0-8-0.sh` (new): `kit-info get SCAN_EXCLUDES_UNTRACKED` empty with no adapter
      and on the workspace mock, `mock-out` on the web mock; health FAILs each invalid item with `FAIL scan-excludes
      <item>: <why>` and prints nothing for a valid one (pre-scan (g));
    - all three fail until the code lands.
  - code (implementer, tasks.md T6, committed `feat(T6): …`), design §4:
    - `lib/verify/scan.sh`: `av_semgrep_works` (kit first, under `_ki_timeout`'s rule, exit map as R10), called by
      `av_scan_code`; `av_untracked_excludes` (once a run per repo, `git -C "$ROOT" ls-files -z -- <item>`); semgrep's
      `--exclude`s in `av_semgrep_args`; `av_gitleaks_config` takes `dir|git` and only `dir` appends the items.
      `SCAN_EXCLUDES` keeps its name and items (pre-scan (h)).
    - `lib/verify/paths.sh`: `:86` asks `av_semgrep_works`, output still discarded.
    - `lib/verify/audit.sh`: `av_gitleaks_config "$cfg" dir`, and semgrep gets the items through `av_semgrep_args`.
    - `lib/adapter.sh`: the description's final wording (the check-in added the key).
    - `bin/kit-info`: health's validation, one FAIL line per invalid item, nothing for a valid one; no header change.
    - `ADAPTER.md` (the key's row) and `MIGRATION.md` (its row): final wording.
    - `tests/mocks/web/kit/adapter.conf`: one added line, `SCAN_EXCLUDES_UNTRACKED=mock-out`.
- locked tests to run before committing: the five in its verify, `tests/test-kit-info-verify-kit.sh`,
  `tests/test-kit-health-precommit.sh`, `tests/test-pipeline-keys.sh`, `tests/test-steps-docs.sh`,
  `tests/test-kit-hooks-keys.sh`, `tests/test-verify-value-exclude.sh`, `tests/test-verify-paths.sh`,
  `tests/test-slot-suggest-excludes.sh`, `tests/test-clean.sh`
- deps: T4 (ADAPTER.md, `lib/verify/scan.sh`)
- risk: high. It narrows a scanner. The narrowing is adapter-only, untracked-only and never in the commit scan
  (design "Security and privacy"); every failure path scans more, never less (design "Failure modes"), and the R14
  property pins it. Health's output is pinned by a locked test (pre-scan (g)).

### T8: Every scanner runs in full (tasks.md T7 + T8)
- verify: `bash tests/test-verify-scanners-all-0-8-0.sh && bash tests/test-verify-scan.sh && bash tests/test-verify-exit.sh && bash tests/test-verify-review-s2e.sh && bash tests/test-verify-stamp.sh`
- goal: a failing scanner in `full` shows its tail and the run goes on to the next scanner (and repo); the FAIL line
  names the first, then `; also failed:` the rest in run order; no stamp
- requirements: R15, R16, R17, R18, R22
- size: L (test about 230 lines, code about 70)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T7, committed `test(T8): …`): `tests/test-verify-scanners-all-0-8-0.sh` (new), on
    both mocks, with semgrep, gitleaks and the value rules failing by stub:
    - every subset of {code, secrets, values} failing, in one repo and across two workspace repos: each failed
      scanner's tail and log path shown, the `scanners failed:` list, the FAIL line's first label and the `; also
      failed:` list in run order (repo-prefixed in a workspace), exit 1 and no stamp; R17 as a property, at least 30
      cases across both mocks;
    - "secret scan, branch commits" skipped after "gitleaks works" fails; "semgrep, new findings" after "rule packs
      exist" fails;
    - one failing scanner: the FAIL line byte for byte as 0.7.0 prints it (Needs attention 8);
    - a failing test step stops the run before any scanner (R18);
    - it fails until the code lands.
  - code (implementer, tasks.md T8, committed `feat(T8): …`), design §5:
    - `lib/verify/run.sh`: `scan_step` (as `step`, but a failure appends `<repo label>\t<label>\t<log>` to
      `$LOGDIR/scan-failures.tsv` and returns 1; a write failure calls `fail_now`); the TSV emptied at the run's start.
      `step` unchanged.
    - `lib/verify/scan.sh`: `av_scan` and `av_scan_code` use `scan_step`, skipping only the dependent step.
    - `lib/verify/modes.sh`: `av_scan_fail_if_any` after `av_ws_each av_scan`, before `write_stamp`: `scanners
      failed:`, then `  <label> (<repo>): <log>` rows (never starting `full log: `, pre-scan (c)), then `fail_now`.
    - `lib/verify/workspace.sh`, only if the walk needs it.
- locked tests to run before committing: the four in its verify, `tests/test-verify-audit.sh`,
  `tests/test-verify-value-exclude.sh`, `tests/test-verify-values-ws-vendored.sh`, `tests/test-verify-review-s2f.sh`,
  `tests/test-verify-review-s2f-round2.sh`, `tests/test-verify-workspace.sh`, `tests/test-slot-report.sh`,
  `tests/test-verify-core-self-values.sh`, `tests/test-clean.sh`
- deps: T6 (`lib/verify/scan.sh`)
- risk: high. It changes when `full` fails and when the stamp is written, which the Stop hook and every kit read. A
  scanner failure that is lost would write a stamp on a failing tree. The TSV write failing calls `fail_now` at once,
  and R17's property covers every subset in both mocks.

### T10: Module attention (tasks.md T9 + T10)
- verify: `bash tests/test-verify-attention-0-8-0.sh && bash tests/test-verify-diff.sh && bash tests/test-verify-workspace.sh && bash tests/test-verify-stacks.sh && bash tests/test-verify-review-fixes.sh`
- goal: a module's `attention <merge-base>` adds Needs attention lines and an optional `### <module>` section to the
  change report, and its lines to `full`'s output before the summary; a failing call fails the run
- requirements: R6, R7, R8, R9, R22
- size: L (test about 220 lines, code about 90)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T9, committed `test(T10): …`): `tests/test-verify-attention-0-8-0.sh` (new):
    - on the workspace mock, `stack-demo.sh` answering from `.demo/attention` and `.demo/exit-attention` (no mock
      edit: it answers every verb from files): lines with exit 0, exit 3, exit 2; the change report's `- **stack-demo**:
      <line>` items, the count, level RISK, a failing call's step naming the module and verb;
    - the section: a scratch module in `$WORK` that writes `$AV_SECTION` (pre-scan (i)): `### <module>` inside Needs
      attention, 201 lines cut to 200, a stale file from an earlier run never shown;
    - `full`: the lines before the summary, `PASS (<n> steps)` unchanged with exit 3, a failing call writes no stamp;
    - per repo in a workspace, with that repo's merge-base, prefixed with its name (R9);
    - the web mock (js and py answer 3): the change report as on 0.7.0 (R22), compared with a run of the same tree
      whose modules never see the verb, not with a fixture;
    - it fails until the code lands.
  - code (implementer, tasks.md T10, committed `feat(T10): …`), design §3:
    - `lib/verify/diff.sh`: `diff_module_attention` in `diff_collect` after `deps-diff` (`:122-123`), only with a
      merge-base; the `msec` sections in `diff_render`, printed only when non-empty (pre-scan (f)).
    - `lib/verify/stacks.sh`: `av_call` exports `AV_SECTION` when set.
    - `lib/verify/modes.sh`: `av_ws_each av_full_attention` after the scanners and before `av_scan_fail_if_any` and
      `write_stamp`, outside any `step`.
    - `lib/verify/run.sh`: `finish` prints `$LOGDIR/attention-full.txt` after `diff_hooks`' lines.
    - `ADAPTER.md`: the verb row (`attention <merge-base>` | Needs attention lines, one a line | 0, 3) and the
      `AV_SECTION` row in the environment table.
- locked tests to run before committing: the four in its verify, `tests/test-verify-graph.sh`,
  `tests/test-verify-scan.sh`, `tests/test-verify-audit.sh`, `tests/test-verify-plan-root.sh`,
  `tests/test-verify-kit-review-s3.sh`, `tests/test-kit-info-verify-kit.sh`, `tests/test-verify-js-verbs.sh`,
  `tests/test-verify-py-verbs.sh`, `tests/test-clean.sh`
- deps: T6 (ADAPTER.md), T8 (`lib/verify/run.sh`, `lib/verify/modes.sh`)
- risk: medium. A new verb every applied module is asked, in `diff` and `full`. Modules that don't know it answer 3
  (pre-scan (f)), and the call can't change the step count or the stamp when it adds nothing.

### T11: release-notes.md (tasks.md T11)
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`
- goal: `release-notes.md` names every behaviour change, the key, the verb, exit 4, and the guard's refusals and
  false refusals, for S6's CHANGELOG
- requirements: R24
- size: S (about 70 lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `docs/specs/core-0-8-0-verify/release-notes.md` (new), in core-0-7-0-backlog's layout: `## CHANGELOG lines`
    (the guard's new refusals and its documented false refusals; `attention` and `AV_SECTION`; `full` asking
    `kit_probe_tool semgrep` first; `SCAN_EXCLUDES_UNTRACKED`; every scanner in `full` and the new FAIL line; exit 4
    and versions in `kit-info tools`), a MIGRATION note (the key's row, `(none)`, kit layer), `## Test files`
    (`git diff --name-only <stage start> HEAD -- tests/` at the time of writing, which on the stage branch also lists
    the user's two fixture files: name those under `## The user's locked edits` instead), `## Known limits` (R5's
    false refusals; the guard's remaining gaps from requirements.md "Out of scope"). No `## Unreleased` heading.
  - The test-file list is checked again after the review's fix round, whose new tests are the ones missed (AGENTS.md
    "Install, enable and release"); a fix is a `docs(T11): …` commit before the verifier.
- locked tests to run before committing: `tests/test-release-files.sh`, `tests/test-clean.sh`
- deps: T2, T4, T6, T8, T10
- risk: low. Docs only. The lead runs `agent-verify full` on the stage branch at the finish (the Hawthorne skill,
  `spec` step).

## Task index

| id | size | deps | milestones | goal | tasks.md |
|---|---|---|---|---|---|
| T2 | L | - | M2 | B-68 guard: expansions, spaced operators, ++/--, let; comment and ADAPTER.md (+1 review) | T1, T2 |
| T4 | M | T2 | M2 | Probes: kit probe exit 4 not applicable, versions on ok rows (tests T3 + code) | T3, T4 |
| T6 | L | T4 | M2 | Semgrep asks the kit probe first; SCAN_EXCLUDES_UNTRACKED; health FAILs bad items | T5, T6 |
| T8 | L | T6 | M2 | Every scanner runs in full; FAIL names the first, also-failed the rest (tests T7 + code) | T7, T8 |
| T10 | L | T6,T8 | M2 | Module attention verb: change report lines and section, full's lines (tests T9 + code) | T9, T10 |
| T11 | S | T2,T4,T6,T8,T10 | M2 | release-notes.md; test files re-checked after the fix round | T11 |

M1 (the spec approved and the fixture lines in place) has no task on its path: it is the check-in's work (Needs
attention 1).

## Critical path and the night's hours

Points (S=1, M=2, L=4): 19. Critical path: T2 → T4 → T6 → T8 → T10 → T11, all 19 points; every task is on it.

Hour estimates, from the last four Hawthorne runs' files (an estimate, not this spec's history): L tasks took 17 to 60
minutes (median about 48), M 16 to 43 (median about 26), S 17 to 58, each including its `fast` run
(`.agent/hawthorne/run-20261207T084553Z.json` to `run-20261209T071025Z.json`).

| task | estimate | why |
|---|---|---|
| T2 | 55-75 min | five locked guard tests on both mocks, a 200-line property |
| T4 | 30-45 min | `tests/test-tools-check.sh` times a probe and runs alone |
| T6 | 60-80 min | three new files, a 50-case `full` property, two scanners |
| T8 | 50-70 min | 30 `full` runs across both mocks, the workspace walk |
| T10 | 50-70 min | diff and full, both mocks, the section file |
| T11 | 15-20 min | docs |
| tasks | 4.3-6.0 h | |
| finish | 1.5-2.5 h | `full` (about 20 min, background), the review with the Codex second opinion, one fix round, T2's extra review pass if its files changed, the verifier |
| night | 5.8-8.5 h | of the 10 h budget |

It fits, with 1.5 to 4 h to spare: about one retried L task. No task moves to a second run now. If the night runs
long, Hawthorne stops at the budget and the check-in on 2026-12-11 splits what's left into its own run (campaign
"Risks", row 1); by the chain's order, that is T10 and T11, then the finish. T2's extra review moves to the day either
way when the night has no room (Needs attention 4).

## Risks for the night

| risk | likelihood | impact | mitigation |
|---|---|---|---|
| D-3 isn't decided at the check-in, or the registration commit is missing: T2's and T4's `fast` fail and park | medium | high | D-3 is the plan's one open question; Needs attention 1 has the commits and the check to run before prep |
| One park blocks every later task (one serial chain) | medium | high | T2, the riskiest, runs first, with the most time behind it; its verify runs every locked guard test; a park's brief names the failing case so the check-in can re-plan the rest |
| The guard (T2) fails open, or refuses common lines | medium | high | Fail-closed by construction; the 200-line property against bash itself; round 7's and 8's controls in its verify; +1 review |
| The scanner change (T8) loses a failure and writes a stamp on a failing tree | low | high | `fail_now` when the TSV can't be written; R17's property over every subset in both mocks; `tests/test-verify-stamp.sh` in its verify |
| The excludes (T6) hide a finding | low | high | Untracked-only, adapter-only, never the commit scan (D-2 A); the R14 property; every failure path scans more |
| A probe timeout flakes under `tests/run.sh`'s parallel load | medium | low | Assert the verdict and reason, never elapsed time; `KI_TOOL_TIMEOUT=1` only against a sleep far longer |
| semgrep or gitleaks unusable in the sandbox (semgrep times out offline) | high | low | Every new test stubs both and bwrap, first on PATH |
| The run's guard refuses a command line (an env file's name in a gitleaks fixture, the CLI's bare name) | medium | low | Such words live inside test files, assembled; read with the Read tool (Needs attention 7) |
| Two agent-verify runs in one checkout overwrite each other's logs | low | low | The verify line first, `fast` after it; an empty step log is read as that collision |

## DAG

```mermaid
graph TD
  C[check-in: user test T5 fixture lines, lead feat T6 registration] --> T2
  T2[T2 B-68 guard, tests T1, +1 review] --> T4[T4 probes exit 4 and versions, tests T3]
  T4 --> T6[T6 semgrep kit probe and untracked excludes, tests T5]
  T6 --> T8[T8 every scanner in full, tests T7]
  T6 --> T10[T10 module attention, tests T9]
  T8 --> T10
  T2 --> T11[T11 release notes]
  T4 --> T11
  T6 --> T11
  T8 --> T11
  T10 --> T11
```
