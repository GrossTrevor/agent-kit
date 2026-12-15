# core-0-8-1: 0.8.1, the campaign tooling fixes

Roadmap rows K-12 to K-17 and REL-0.8.1 (`docs/specs/roadmap-1-0/tasks.md`, `## v0.8.1`), scoped by roadmap-1-0 D-8 A:
six backlog entries core-0-8-0's campaign filed (B-85, B-107, B-123, B-108, B-116, B-95), and the release that ships
them. A patch release: fixes only (roadmap R2, repo D-8 A).

**Status:** approved by the user, 2026-12-15.

**Open decisions:** none.

**Already decided:**
- core-0-8-1 D-1 A (2026-12-15): B-116 is a message-only fix; the SubagentStop gate decides as in 0.8.0 (R13, R14).
- core-0-8-1 D-2 A (2026-12-15, raised by the planner): `health_key_refs` prints no line for TASK_SIZE_NOTE, whose own
  check already reports it (R11).
- roadmap-1-0 D-8 A (2026-12-15): these six entries; the guard holes B-112, B-119, B-120 and B-121 stay in v0.9.0.
- repo D-10 A (2026-12-15): `moab checkin --record --why-file <f>` is a flag, not a command, so it may ship in a patch.
- repo D-8 A, roadmap R2: a patch adds no adapter key and changes no default. SECOND_OPINION_ASK_CMD's default stays
  `codex exec "<prompt>"`.
- roadmap-1-0 D-6 A: /spec sets each entry `specced core-0-8-1`; the release ticks the rows, and each entry is set
  `done` once the release lands.
- From release-0-6-0 to release-0-8-0: the tarball is built once, after the last review round; release notes list test
  files from `git diff --name-only <0.8.0's release commit> HEAD -- tests/`, checked again after every fix round.

## Context
**The problem.** core-0-8-0's campaign ran seven nights on Moab and Hawthorne, and six pieces of their tooling cost
retries, workarounds or hours:
- `kit-status --check` reports a MISMATCH on every unmerged Moab stage, because it looks for `ship/<slug>` and a stage's
  branch is `ship/<campaign>-<stage>-<slug>` (B-85).
- `hawthorne init` reads plan.md from `ship/<slug>`, the working tree or the base, never the run's own `--ship` branch,
  so a plan committed only on a stage branch gave every task a null verify command and the overlay no verify allow
  rules (B-107, worked around at S5 by cherry-picking onto main).
- The shell guard's G-8 rule refuses `moab checkin --record --why "<reason>"` when the reason holds `;`, `(`, a comma
  or the word `at` (B-123). The guard is right to fail closed; the reason needs a way around the command line.
- `kit-info health` aborts with an unbound variable on an adapter value naming an unknown key (`{{NOT_A_KEY}}`),
  instead of printing a FAIL line (B-108).
- The Stop hook's SubagentStop gate asks a read-only reviewer or a test-writer to run `agent-verify fast` in a checkout
  whose verification the lead owns; two runs in one checkout collide (B-116).
- A reviewer's `codex exec "<prompt>"` waits on its open stdin forever: 4.5 hours at 0% CPU once (B-95).

**Who it's for:** the user, who runs v0.9.0's campaign on this tooling next, and every kit that syncs 0.8.1.

**Why now:** v0.9.0's campaign (Hawthorne tier 2, mode entry, notifications) runs nightly stages on exactly these
paths. Each entry has a workaround in AGENTS.md or CLAUDE.local.md today.

## Requirements

### B-85 (K-12): `kit-status --check` finds a stage's ship branch
- R1. WHEN `kit-status --check <slug>` runs and `<BRANCH_PREFIX><slug>` doesn't exist THE check SHALL take the spec's
  ship branch from the newest Hawthorne run file (`.agent/hawthorne/run-*.json` in the main checkout) whose `specs[]`
  names the slug, its `ship` field. IF no run file names it THEN the ship branch is `<BRANCH_PREFIX><slug>`, as in 0.8.0.
- R2. THE ship branch R1 finds SHALL be the one every ship-branch check in `lib/status/check.sh` uses: the phase
  checks (exists, commits ahead of the base, already on the base), the task evidence (`task_evidence`), the workspace
  branch check, and the messages that name the branch.
- R3. WHEN R1 found the ship branch in a run file and it differs from `<BRANCH_PREFIX><slug>` THE `{branch}` in REVIEW_PATHS and EVIDENCE_PATHS SHALL be filled with
  it for `--check`, and the "evidence is at …; … name …" note SHALL NOT be given (a run writes its evidence at
  `{branch}`).
- [PROPERTY] R4. For a spec no run file names, `kit-status --check` output and exit code SHALL be byte-identical to
  0.8.0's. Nothing else `kit-status` prints changes; `spec_cat` and the decision log keep reading `ship/<slug>`.

### B-107 (K-13): Hawthorne reads the run's own ship branch
- R5. WHEN `hawthorne init` is given `--ship <slug>=<branch>` THE verify commands it reads from plan.md (`hw_plan_verifies`)
  SHALL come from `<branch>` first, then `<BRANCH_PREFIX><slug>`, the working tree and the base, in 0.8.0's order.
  Without `--ship`, the order is 0.8.0's.
- R6. WHEN `hawthorne init` has created the run and a task in it has no verify command THE init SHALL print one warning
  line naming the spec, the task ids and where plan.md was read from, on stderr, and still exit 0.
- R7. AGENTS.md's Moab lesson that names B-107 SHALL say that init now reads the stage branch, and keep its point that a
  stage's plan and decisions are committed on main before prep (the preflight merge conflict on `backlog.md`).

### B-123 (K-14): `moab checkin --record --why-file`
- R8. `moab checkin <campaign> --record` SHALL take `--why-file <f>` in place of `--why <text>`: the reason is the
  file's text, with trailing newlines removed. Every other use of the reason (the state, the printed line, the
  check-in record) is as for `--why`.
- R9. IF both `--why` and `--why-file` are given, the file doesn't exist or can't be read, or its text is empty or only
  spaces THEN the command SHALL exit 2 with a message and record nothing. IF the text holds more than one line THEN it
  SHALL exit 2 ("one line"), as `--why` is one line.
- R10. `bin/moab`'s header, the record hint (`lib/moab/checkin.sh`) and the moab skill's step 7 SHALL name
  `--why-file <f>` beside `--why <text>`, and the skill SHALL say to use it for a reason holding punctuation, written
  with the Write tool. The header keeps its line count (`sed -n 2,24p`).

### B-108 (K-15): `kit-info health` never aborts on an unknown key
- R11. WHEN an adapter value (or a default it follows) names a key that doesn't exist, or a key refers to itself,
  `kit-info health` SHALL print one FAIL line per affected key naming the key and the cause, and SHALL go on to every
  later check and to its summary, exiting as for any FAIL. TASK_SIZE_NOTE's one line stays its own "holds {{" line
  (D-2 A).
- [PROPERTY] R12. For every adapter key K, `kit-info health` with `K={{NOT_A_KEY}}` added to a mock's adapter SHALL
  exit 1 with a FAIL line naming K, and never with an unbound-variable error or exit 2 (both mocks).

### B-116 (K-16): the SubagentStop gate and lead-owned verify (D-1)
- R13. WHEN the gate blocks a SubagentStop THE message SHALL keep every line it prints in 0.8.0, and add one line
  before its last: when the subagent's brief says the lead runs verify for this checkout, it does not run it, says so in
  its final message, and stops again (the second stop passes on `stop_hook_active`).
- [PROPERTY] R14. What the gate blocks and passes SHALL be unchanged: for every input the locked
  `tests/test-kit-stop-gate.sh` and `tests/test-kit-fail-closed.sh` cover, the exit code is 0.8.0's. The Stop event's
  message is byte-identical.

### B-95 (K-17): a second opinion that hangs is NOT RUN
- R15. The reviewer agent, the decide skill and the formal-model skill SHALL say, where each runs a second opinion
  command: run it in the foreground with the Bash tool's `timeout` at 600000 ms (10 minutes, the tool's maximum); a
  run the timeout ends counts as `<SECOND_OPINION_NAME> second opinion: NOT RUN (no result after 10 minutes)` and is
  never retried. The lines stay inside their `{{?SECOND_OPINION_CMD}}` or `{{?SECOND_OPINION_ASK_CMD}}` prefixes.
- R16. SECOND_OPINION_CMD's and SECOND_OPINION_ASK_CMD's defaults, ADAPTER.md's rows for them and every other line the
  locked `tests/test-review-keys-0-8-0.sh`, `tests/test-pipeline-agents.sh` and
  `tests/test-hawthorne-second-opinion-0-8-0.sh` read SHALL be unchanged.
- R17. A backlog entry (kind follow-up, target v0.9.0) SHALL record the stdin-free default: codex 0.172.0 appends piped
  stdin to the prompt and has no flag to skip it, so the lasting fix changes the default or the kit's sandbox
  exclusion, which a patch can't.

### The user's locked edit
- R18. `tests/fixtures/render-0.4.0.sha256` SHALL get 8 new sums and one header line naming core-0-8-1: reviewer,
  decide, formal-model (R15) and moab (R10), each for the web and workspace mocks. The user makes it, from an action
  script the lead writes once the template text is final, before the branch's `full` run; no agent edits it.

### Release (REL-0.8.1)
- R19. VERSION SHALL be `0.8.1`. CHANGELOG.md's first `## ` heading SHALL be `## 0.8.1 (<date>)`, the release commit's
  UTC date, with no `## Unreleased`. The entry opens by saying it is a patch: no adapter key, no default changed, no
  adapter.sh function; one new flag, `--why-file` (repo D-10 A). Then one bullet per entry, naming its B-id and row,
  then "Tests:" naming the new test files and the user's locked edit (R18), then `**Known limits**`.
- R20. THE "Tests:" bullet SHALL list exactly the test files `git diff --name-only <0.8.0's release commit> HEAD --
  tests/` shows on the release branch, re-run after every fix round.
- R21. MIGRATION.md SHALL gain `## 0.8.0 to 0.8.1` after `## 0.7.0 to 0.8.0`: the sync and reinstall steps with the
  0.8.1 tarball; "no new keys, no changed defaults"; whether a Hawthorne run prepared under 0.8.0 must be approved again,
  checked against `hw_approval_hash` and the diff of `lib/hawthorne/overlay.sh` and `templates/`, not assumed; and the
  behaviour changes in brief. Lists and step blocks only, so the locked `tests/test-migration.sh` reads no key rows.
- [PROPERTY] R22. `KA_KEYS`, every key's default and `KA_FUNCTIONS` at the release commit SHALL equal 0.8.0's release
  commit's. `kit-info` with no arguments prints the same table on both mocks (`tests/fixtures/kit-info-*.tsv` unchanged).
- R23. THE seven v0.8.1 rows SHALL be ticked in `docs/specs/roadmap-1-0/tasks.md`, each keeping its text and its
  `(B-<n>)` and naming where it landed (`: core 0.8.1, core-0-8-1`) just before ` (B-<n>)`.
- R24. The branch SHALL get a review with the second opinion before release-check. K-16's fix round, if any, gets its
  own review (AGENTS.md, +1 review), and every fix round's brief forbids changes beyond the findings it names.
- R25. Only after R24's last round, `tools/release-check.sh` SHALL print `release-check: PASS 0.8.1`, run in the
  background, and `tools/make-release.sh` SHALL build `dist/agent-kit-core-0.8.1.tar.gz` and its `.sha256` once.
- R26. B-85, B-107, B-123, B-108, B-116 and B-95 SHALL be `done` ("core 0.8.1, core-0-8-1"), through
  `kit-status backlog set` on main, by the lead after the user merges the release.
- [PROPERTY] R27. Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, merges,
  opens a PR or publishes.

### Every task
- R28. Existing test files stay unchanged (D-1, R45 in AGENTS.md); new cases go in new files, each mode 100755,
  `shellcheck -x -S style` clean under 0.11 from the repo root, with no run of twelve digits. Mocks take additions
  only. `tests/test-clean.sh` passes. Nothing kit-specific and no person's name. `agent-verify full` PASSes on the
  branch's head.

## What changes, and what must not
Changes: `lib/status/check.sh` and `lib/status/store.sh` (K-12); `lib/hawthorne/run.sh`, `AGENTS.md` (K-13);
`lib/moab/checkin.sh`, `bin/moab`, `skills/moab/SKILL.md` (K-14); `bin/kit-info` (K-15);
`hooks/kit-require-verify.sh` (K-16); `agents/reviewer.md`, `skills/decide/SKILL.md`, `skills/formal-model/SKILL.md`
(K-17); new `tests/test-*-0-8-1.sh` files; `tests/fixtures/render-0.4.0.sha256` (the user's, R18); `VERSION`,
`CHANGELOG.md`, `MIGRATION.md`, the roadmap's tasks.md ticks, and `docs/specs/backlog.md` through kit-status.
Must not change: `lib/adapter.sh`'s keys and defaults, ADAPTER.md's key rows, `hooks/kit-hooks.json`, the installer,
`hooks/kit-guard-bash.sh` and every other guard, any existing test file or fixture besides R18's, and any kit.

## Out of scope
- The guard holes B-112, B-119, B-120 and B-121 (v0.9.0), and loosening G-8 (repo D-10).
- A stdin-free SECOND_OPINION_ASK_CMD default (R17's backlog entry, v0.9.0).
- `spec_cat`, `kit-status decision` and the backlog reading a stage branch: the decision log's branch rules stay
  (CLAUDE.local.md). Only `--check` learns the stage branch.
- Exempting any subagent from the SubagentStop gate (D-1 B, not chosen).
- Syncing 0.8.1 into a kit, reinstalling, tagging, pushing and the PR: the user's.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, D-1 answered | 2026-12-15 |
| M2 | release-check PASS 0.8.1 and the tarball built | 2026-12-16 |

M2 is roadmap-1-0's v0.8.1 target (D-8 A).
