READY — NEEDS ATTENTION: untested: file bin/kit-info, lib/common.sh, tools/kit-enable.sh and three new test files (the repo has no stack module; its tests run through tests/run.sh, which ran and passed 203/203); release path tools/kit-enable.sh; S7B-5 open (D-4 A decided but not landed, waits on D-6) and S7B-9 open (waits on D-5); D-5 and D-6 are briefs in docs/proposals/ but not filed in decisions.md yet; R2-1 to R2-6 ship as 0.6.0 known limits

# core-enable-personal, S7b: evidence (campaign core-0-4-0, verifier)

Branch `ship/core-0-4-0-s7b-core-enable-personal` at `6f8e54c`, main checkout, compared with `main` (merge-base
`ff522d5`). "0.5.0" below is `87e0901` (main before S7): there is no v0.5.0 tag, VERSION has read 0.5.0 since `959fa41`,
and nothing under skills/, agents/, templates/ or tools/ changed between the two.

## Needs attention (agent-verify diff)

`CHANGE REPORT: RISK  (14 files, 7 needing attention)`:

- **release**: `tools/kit-enable.sh`
- untested: file bin/kit-info
- untested: file lib/common.sh
- untested: file tests/test-enable-personal-review-s7b-health.sh
- untested: file tests/test-enable-personal-review-s7b-r1.sh
- untested: file tests/test-pipeline-notes-file.sh
- untested: file tools/kit-enable.sh

The "untested" lines are expected here: no stack module checks this repo, and its suite is `tests/run.sh`, which ran
under `agent-verify full` and passed 203 of 203, shellcheck on 284 files included, with every suite this spec added.
The release path (`tools/kit-enable.sh`) had two review rounds with Codex, and the default enable is checked against
0.3.2 and 0.5.0 below. No dependency changes, no deleted tests, no migrations, no auth paths.

Other items:

- **S7B-5 is open.** D-4 A (decided by the run) says a companion `<KIT_NAME>-pre-commit` that is missing, not
  executable or not the current render FAILs health. It is still a WARN (`bin/kit-info:415-417`) because 12 assertions
  in the locked `tests/test-kit-health-precommit.sh` pin the WARN. D-6 asks the user for that edit. Re-run here:
  `r10-companion-and-heredoc.sh` (b) still gives `WARN pre-commit b: ... isn't the current core's hook`, health exit 0,
  and the env-file commit goes through. Listed in release-notes.md.
- **S7B-9 is open** (fails closed). D-5 asks what gitdir enable does with a global or system hooks path. Re-run here:
  `r7-global-hookspath.sh` still gives the step for `$HOME/.githooks/pre-commit`, and after it an unrelated repo's
  commit exits 1 (`mock-web-kit-pre-commit: not found`). Listed in release-notes.md.
- **D-5 and D-6 are not in decisions.md yet.** `kit-status decision list core-enable-personal --open` says "no
  decisions here". D-5 is in `docs/proposals/core-enable-personal-review-s7b-r1.md` (lines 176-191), D-6 is
  `docs/proposals/core-enable-personal-fix-s7b.md`. The lead files both with `kit-status decision add
  core-enable-personal --file <brief> --by hawthorne`, and the user answers them with /decide.
- **R2-1 to R2-6** are `[confirmed]` in the round 2 file, which approves. Each is a 0.6.0 known limit under the D-13
  bucket rule (none fails open against main or HEAD^1), and each is in release-notes.md. Round 1's file still reads
  `fix-needed` on its first line with 9 `[confirmed]` lines; their states are in the table below.
- **An observation, not a reviewer finding (inferred from round 1's r3 repro, not tested end to end):** with `gitdir`
  and a relative, untracked hooks path, health checks the linked worktrees that exist when it runs. A worktree added
  afterwards (a Hawthorne run's agent worktrees under `AGENT_ISOLATION=worktree`, created after preflight's health)
  has no hook until the user acts on the FAIL from the next health run. Only gitdir plus a relative untracked hooks path
  is affected. It doesn't fail open against main, which had no gitdir. A candidate for the known limits next to R2-1.
- e2e: the slot is `playwright (kit)`. Not run, and none applies: the change touches a shell installer step, a health
  check, three templates and docs, with no UI, HTTP route or database. Enable and health are driven end to end on
  scratch repos for both mocks by the suites below.
- Formal: nothing under `formal/` is touched.

## Scope

- Spec: `docs/specs/core-enable-personal/` (requirements R1-R14, design.md, plan.md, tasks.md). Decisions D-1 A, D-2 A,
  D-3 A (the user's), D-4 A (the run's; not landed, see above).
- Tasks covered: T2 (`f4cc63c`), T4 (`0f90a25`), T6 (`f0bd1d4`), merged in S7; T8 (`b82060c` test, `eb96da0` feat)
  this stage; round 1's fix (`3d931f0`, `28f23c5`, `fba5069`, merged at `7bb9089`); round 2 (`6f8e54c`, docs only).
  `kit-status core-enable-personal`: 4/4 tasks done.
- Affected: `tools/kit-enable.sh`, `bin/kit-info` (`health_precommit`, `health_pc_e`, the KIT_NAME check),
  `lib/common.sh` (`kc_holds_line`, check-ignore), `lib/adapter.sh`, `skills/onboard/SKILL.md`, `skills/spec/SKILL.md`,
  `agents/implementer.md`, ADAPTER.md, MIGRATION.md, the fixtures and the web mock.

## Verify

- `agent-verify full`:
  `VERIFY full: PASS (7 steps; untested: 6 files)  logs: /home/trevorgross/kits/agent-kit-core/.agent/logs`
  - steps: `extra: tests/run.sh` ok 484s; test evidence in test output ok; rule packs exist ok; semgrep, new findings
    ok; gitleaks works ok; secret scan, branch commits ok (7 commits, no leaks); risky values in added lines ok.
  - warning: `no stack module checks this repo: nothing was typechecked, linted or tested` (the repo's suite is
    `tests/run.sh`, which ran).
  - `tests/run.sh` (`.agent/logs/full-01-extra-tests-run-sh.log`): `# tests 203`, `# pass 203`, `# fail 0`,
    `ok - shellcheck (284 files)`.
- `agent-verify diff`: `CHANGE REPORT: RISK  (14 files, 7 needing attention)`, `- release: tools/kit-enable.sh`,
  `VERIFY diff: report written (.agent/change-report.md)`.
- Mutation score: no mutation step in this repo. Hand mutants of the fix round's checks, each on a scratch copy of
  HEAD (`.agent/tmp/verify-s7b/mutants.sh`); HEAD's copy passes all three suites (42, 4, 181):

  | mutant | edit | result |
  |---|---|---|
  | M1 (S7B-1) | `bin/kit-info:410,414`: the two `! -x "$e"` FAILs become `if false` | killed: s7b-r1 fails 2 of 42 |
  | M2 (S7B-4) | `lib/common.sh:318`: the exit rule in `kc_holds_line` deleted | killed: s7b-r1 fails 2 of 42 |
  | M3 (S7B-8) | `tools/kit-enable.sh:279`: `env -u GIT_LITERAL_PATHSPECS` dropped | killed: s7b-r1 fails 1 of 42 |
  | M4 (S7B-7) | `tools/kit-enable.sh:186`: `ln --` becomes `ln -f --` | killed: s7b-r1 fails 2 of 42 |

## Exit criterion: default renders byte-identical to 0.5.0

- `tests/test-pipeline-notes-file.sh` 115/115 and `tests/test-pipeline-render.sh` 116/116, run on their own here and
  again inside `tests/run.sh`: the default onboard, spec and implementer renders of both mocks keep
  `tests/fixtures/render-0.4.0.sha256`.
- Direct comparison with `git show`'s trees (`.agent/tmp/verify-s7b/render-compare.sh`): 87e0901 and HEAD extracted with
  `git archive` to the same scratch path, and each mock's kit/ copied to the same path. Each of the three sources
  rendered with `kit-info render` for: 0.5.0's core with 0.5.0's mock, HEAD with its own mock (the web mock sets
  `PROJECT_NOTES_FILE=AGENTS.md` and the other two keys to their defaults), and HEAD with 0.5.0's mock (the keys
  absent). All 12 comparisons `identical` (`cmp`). Sha256 prefixes: web onboard `347445adee90dbbc`, spec
  `0c900f5d9402ac64`, implementer `3474e8dd892dca9a`; workspace onboard `085f560ee2420da0`, spec `d1e7de9ef296af0b`,
  implementer `14560a1091f553db`.
- Control: with `PROJECT_NOTES_FILE=CLAUDE.local.md`, all three renders change (onboard 9 diff lines, spec 2,
  implementer 2), so the comparison isn't vacuous.
- No v0.5.0 tag exists; 87e0901 stands in for it (see the top).

**PASS.**

## Exit criterion: with the defaults, enable writes what 0.3.2 writes

`.agent/tmp/verify-s7b/enable-compare.sh`: three cores, v0.3.2 (the tag), 0.5.0 (87e0901) and HEAD, each extracted with
`git archive`, each run as `<kit>/core/tools/kit-enable.sh <dir>` on a kit built as `tests/install-fixtures.sh`'s
`if_kit` does (the core's shipped directories plus a mock's kit/, with the marker entry `tests/test-enable.sh`
appends). Scratch HOME, `GIT_CONFIG_NOSYSTEM=1`, `GIT_CEILING_DIRECTORIES`, a fixed identity and fixed commit dates,
cwd outside every repo, stdin from /dev/null, CLAUDECODE and KIT_ADAPTER unset. Every kit and repo is at the same
scratch path in every run. tools/kit-install.sh never ran. Each core ran with v0.3.2's mock kit/ (the three 0.6.0 keys
absent) and with this branch's (keys set to their defaults). Compared per run: exit code, stdout, stderr, every
worktree file (path, type, mode, sha256), and per repo `git status --porcelain -uall`, `git ls-files -s`,
`git config --local --list`, info/exclude, the git directory's hooks/ and HEAD.

| scenario | v0.3.2 vs 0.5.0 | 0.5.0 vs HEAD | v0.3.2 vs HEAD |
|---|---|---|---|
| web, branch master | same | same | same |
| web, branch trunk (writes BASE_BRANCH=trunk) | same | same | same |
| web, master, `GIT_LITERAL_PATHSPECS=1` inherited | same | same | same |
| web, master, `.gitignore` ignores REVIEW.md | same | report only (below) | report only (below) |
| workspace (src/alpha, src/beta on trunk, src/notes not a repo) | same | same | same |
| workspace whose root is a repo (ignores src/), src/gamma | same | same | same |

Each row holds for both mock sources (36 comparisons). Every run exited 0.

The one difference, the ignored-REVIEW.md scenario, is S7B-8's staging, the change release-notes.md announces. Files,
modes, git status, the index, git config and info/exclude are identical in all three: `.githooks/pre-commit`,
`.kit/mock.conf`, AGENTS.md and CLAUDE.md staged, REVIEW.md written and not staged, `core.hookspath=.githooks`. Only
the report differs. 0.3.2 and 0.5.0 list REVIEW.md under "created (staged)", add the note "couldn't stage what it
created: stage it yourself", and pass on git's "paths are ignored" hint on stderr. HEAD lists it under "created (not
staged: ignored)", with no note and nothing on stderr. HEAD's report is the accurate one. With this machine's git, the
0.5.0 `git add` stages the other four anyway, so the staged set is the same. 0.3.2 and 0.5.0 agree everywhere, so
there's no 0.5.0-vs-0.3.2 difference to explain.

The `GIT_LITERAL_PATHSPECS=1` row shows S7B-8's fix. Round 1 saw HEAD^1 stage nothing there. HEAD stages all five, as
0.3.2 and 0.5.0 do.

**PASS** (the one difference is the intended one).

## Round 1 findings against round 2's table

Each round 1 repro (`.agent/tmp/review-s7b/`) was re-run here at HEAD (`.agent/tmp/verify-s7b/rerun-r1.sh`):

| id | r2 state | re-run here | test |
|---|---|---|---|
| S7B-1 | closed | (a) and (b): enable prints a `chmod 755` step; health `FAIL pre-commit ... isn't executable: git skips it`, exit 1 | s7b-r1; M1 killed |
| S7B-2 | closed | from the linked worktree: `FAIL pre-commit r (worktree .../wt)`, exit 1, with the step | s7b-r1 |
| S7B-3 | closed | from the worktree outside the workspace: `PASS root`, `FAIL pre-commit src/a`, exit 1 | s7b-r1 |
| S7B-4 | closed as scoped | exit before the line: FAIL, exit 1; the heredoc case still passes (known limit) | s7b-r1; M2 killed |
| S7B-5 | open (D-6) | still a WARN, health exit 0 | none until D-6 |
| S7B-6 | closed | (a) symlinked hooks dir and (b) `KIT_NAME=../../escaped`: enable exit 1, nothing written | s7b-r1, s7b-health |
| S7B-7 | closed | `can't write ... (it may have appeared since the check: left alone)`; the user's hook kept, mode 700 | s7b-r1; M4 killed |
| S7B-8 | closed | old and new both stage all five under `GIT_LITERAL_PATHSPECS=1` | s7b-r1; M3 killed |
| S7B-9 | open (D-5) | the step still names the global hook; an unrelated repo's commit exits 1 | none until D-5 |

All match round 2's table. Reviewer verdicts: round 1 `fix-needed` (9 confirmed, Codex), round 2 `approve` (Codex),
with R2-1 to R2-6 as known limits.

## The two open briefs

Both have every CORE-RULES field: a heading with blocks and reversibility, why it matters now, context with sources,
options with a defer, a recommendation with confidence, what would change it and the cost if wrong, and timeline
impact.

- D-6 (`docs/proposals/core-enable-personal-fix-s7b.md`) is complete. At 367 words it runs past the ~200-word guide.
- D-5 (round 1 file, lines 176-191) is complete, with one stale claim. Its recommendation says "a kit repo missing its
  companion runs no check, but health FAILs it", and its option A says health "still requires the companion (S7B-5 or
  D-4)". At HEAD a missing companion is only a WARN (S7B-5), so that fallback holds only after D-6 A lands. The lead
  should add that dependency (D-5 A relies on D-6 A) when filing it. Its line references are from `0d57d60`. I didn't
  re-check them at HEAD, because the run's guard refuses a command line naming that git config key.

## Tests added (all new, mode 100755, in tests/run.sh)

- `tests/test-kit-info-enable-personal.sh` (284): the three keys, defaults, health value checks, docs, NOTES_IN_AGENTS.
- `tests/test-enable-personal.sh` (242): core files off, gitdir, the companion, staging, R7's property, 0.5.0 defaults.
- `tests/test-kit-health-precommit.sh` (181): gitdir health per repo and workspace; hookspath unchanged.
- `tests/test-pipeline-notes-file.sh` (115): default renders keep the fixture; another notes file changes only the
  Settled lines.
- `tests/test-enable-personal-review-s7b-r1.sh` (42) and `tests/test-enable-personal-review-s7b-health.sh` (4): S7B-1
  to S7B-8 except S7B-5.
- The user's approved locked edits: D-1 A (three forward-only lists, on main earlier) and D-3 A
  (`tests/test-pipeline-skills.sh`, `cd0f9aa`).

## Known limits (release-notes.md)

D-2 A's stale-render FAIL after a sync; S7B-4 and R2-3 (exit spellings, heredoc and conditional shapes); S7B-5 (the
companion WARN, until D-6); S7B-9 (a global hooks path, until D-5); hookspath silencing an existing `.git/hooks/pre-commit`
(0.5.0's behaviour, kept); R2-1 (per-worktree hooks path); R2-2 (a newline in a worktree path); R2-4 (a hooks path
ending in a newline); R2-5 (a directory raced into the hook's path); R2-6 (the report after a partial `git add`). The
verifier's observation above (worktrees added after health) isn't listed yet.

## What the user does

No migrations, deploys, env vars or hosted databases. At the check-in, once the lead has filed D-5 and D-6:

---

**Step 1 — Answer D-5 and D-6** (expect: each brief, then the options to choose from)
```text
/decide core-enable-personal
```

---

If D-6 is A, a later stage lands D-4 A (two lines in `health_pc_e`, plus the S7B-5 test as a new file). The merge and
the 0.6.0 release are the user's, as usual.

## After merge

What could go wrong: everything new sits behind non-default keys (`ENABLE_CORE_FILES=off`, `ENABLE_PRECOMMIT=gitdir`,
another `PROJECT_NOTES_FILE`). The defaults render and enable exactly as 0.5.0 and 0.3.2 do, apart from the more
accurate report for an ignored created path. The default risk is low: a kit that never sets the keys sees no change.
For a kit that turns gitdir on, the risks are the known limits: a hook shape that health accepts but the shell never
reaches (heredoc, `exit;`, `exec`), a bad companion that only WARNs until D-6, a per-worktree or later-created
worktree hooks path, and a global hooks path (fails closed). How it would be noticed: a commit with a real `.env` file
or a secret that should have been refused goes through in a gitdir repo, or health shows a `WARN pre-commit` line for
the companion. Rollback: set `ENABLE_PRECOMMIT=hookspath` in the kit's adapter.conf and re-run enable (gitdir wrote
nothing in the worktree or git config, so delete the core's hook from the git directory's hooks/ by hand), or
`git revert -m 1` the stage's merge on main.

## Open decisions

`kit-status decision list core-enable-personal --open`: "no decisions here". D-5 (S7B-9) and D-6 (S7B-5) are open
briefs not filed yet (see above). They are the user's, through `/decide core-enable-personal` once filed.
