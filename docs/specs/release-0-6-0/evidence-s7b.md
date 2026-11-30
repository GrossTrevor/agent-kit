READY — NEEDS ATTENTION: untested: file bin/kit-info, lib/common.sh, tools/kit-enable.sh, VERSION and three new test files (no stack module checks this repo; its suite is tests/run.sh, which ran and passed 203/203, test-release-files 44/44 covering VERSION); release path tools/kit-enable.sh (from the stacked core-enable-personal branch); core-enable-personal D-5 and D-6 are briefs in docs/proposals/ but not filed in decisions.md, and the CHANGELOG already cites them by those ids; the T2 review file still opens with fix-needed (all 8 findings fixed at aa73eca, checked below); kit-status --check flags T1's branch as having no commits (T1 commits nothing by design); merge order: the core-enable-personal S7b branch first

# release-0-6-0, S7b: evidence (campaign core-0-4-0, verifier)

`kit-status release-0-6-0 --line` (before this file was recorded):
`release-0-6-0: tasks in progress · 3/3 tasks · M1 2026-11-29 missed · next: agent — /ship release-0-6-0 (integrate, then review)`

Branch `ship/core-0-4-0-s7b-release-0-6-0` at `aa73eca`, main checkout, compared with `main` (merge-base `ff522d5`). It
is stacked on `ship/core-0-4-0-s7b-core-enable-personal` (`544976d`, verified READY needs attention:
`docs/specs/core-enable-personal/evidence-s7b.md`), so the change report below holds that branch's files too. "0.5.0"
is `060f3d2` (the 0.5.0 release merge on main).

## Needs attention (agent-verify diff)

`CHANGE REPORT: RISK  (19 files, 8 needing attention)` (`.agent/change-report.md`):

- **release**: `tools/kit-enable.sh`
- untested: file bin/kit-info
- untested: file lib/common.sh
- untested: file tests/test-enable-personal-review-s7b-health.sh
- untested: file tests/test-enable-personal-review-s7b-r1.sh
- untested: file tests/test-pipeline-notes-file.sh
- untested: file tools/kit-enable.sh
- untested: file VERSION

The "untested" lines are expected: no stack module checks this repo, and its suite is `tests/run.sh`, which ran under
`agent-verify full` and passed 203 of 203 (shellcheck on 284 files included). `VERSION` is checked by
`tests/test-release-files.sh` (44/44: MAJOR.MINOR.PATCH, and CHANGELOG's first heading names it). Everything but
VERSION, CHANGELOG.md, MIGRATION.md and the T2 review file comes from the stacked core-enable-personal branch, whose
evidence covers it (`tools/kit-enable.sh` had two review rounds with Codex there). No dependency changes, no deleted
tests, no migrations, no auth paths.

Other items:

- **core-enable-personal D-5 and D-6 are not in decisions.md.** `kit-status decision list core-enable-personal` shows
  D-1 to D-4 only. D-5 (S7B-9) is in `docs/proposals/core-enable-personal-review-s7b-r1.md`, D-6 (S7B-5) is
  `docs/proposals/core-enable-personal-fix-s7b.md`. CHANGELOG.md:157 and :162 already cite "D-6" and "D-5", so the lead
  must file D-5 before D-6 (`kit-status decision add core-enable-personal --file <brief> --by hawthorne`) for the ids
  to match. The core-enable-personal evidence adds one note for D-5's filing: its fallback relies on D-6 A landing.
- **The T2 review file** (`docs/proposals/release-0-6-0-review-s7b-t2.md`) opens with `fix-needed` and lists T2-1 to
  T2-8 as `[confirmed]`. All eight are fixed in `6ff6f36` (merged at `aa73eca`), checked one by one below. The fix
  round is docs only (CHANGELOG.md and MIGRATION.md), not a guard, hook or installer, so AGENTS.md asks for no further
  round. Nobody has recorded the outcomes in the file, so it still reads as open.
- **`kit-status --check release-0-6-0`**: `MISMATCH release-0-6-0: T1 marked done, but its branch
  ship/core-0-4-0-s7-release-0-6-0 has no commits`. T1 is the vendored-copy check, "Files: none committed"
  (tasks.md), done in S7 (`.agent/hawthorne/run-20261130T045357Z.md:98`: `release-0-6-0/T1 done: VERIFY fast: PASS`).
  The mismatch is expected for a task that commits nothing.
- **The tarball and later commits.** `dist/agent-kit-core-0.6.0.tar.gz` was built from `aa73eca`. The release leaves
  out `docs/specs/` (this file, decisions.md) but ships `docs/proposals/`. Filing D-5 and D-6 (decisions.md) doesn't
  stale it. Any later commit to shipped files (an edit to a `docs/proposals/` file, recording the T2 review's
  outcomes) does: the user then rebuilds the tarball (make-release refuses to overwrite without `--force`, which no
  agent may use).
- **Merge order**: this branch holds the core-enable-personal S7b branch; that one merges first (or both together).
- e2e: the slot is `playwright (kit)`. Not run, and none applies: the change is VERSION and two docs files on top of the
  stacked shell work, with no UI, HTTP route or database.
- Formal: there is no `formal/` directory.

## Scope

- Spec: `docs/specs/release-0-6-0/` (requirements R1-R10, design.md, plan.md, tasks.md). Decisions D-1 A and D-2 A
  (decided; `kit-status decision list release-0-6-0 --open`: "no decisions here").
- Tasks covered: T1 (S7, nothing committed), T2 (`9b99fd9`, merged `5ba2c18`; review `f4fe039`; fixes `6ff6f36`, merged
  `aa73eca`), T3 (release-check and make-release on `aa73eca`, nothing committed). `kit-status release-0-6-0`: 3/3 done.
- Affected by T2: `VERSION`, `CHANGELOG.md`, `MIGRATION.md`. No code.

## Verify

- `agent-verify full`:
  `VERIFY full: PASS (7 steps; untested: 7 files)` (logs in the checkout's `.agent/logs`)
  - steps: `extra: tests/run.sh` ok 479s; test evidence in test output ok; rule packs exist ok; semgrep, new findings
    ok; gitleaks works ok; secret scan, branch commits ok; risky values in added lines ok.
  - warning: `no stack module checks this repo: nothing was typechecked, linted or tested` (the repo's suite is
    `tests/run.sh`, which ran).
  - `tests/run.sh` (`.agent/logs/full-01-extra-tests-run-sh.log`): `# tests 203`, `# pass 203`, `# fail 0`,
    `ok - shellcheck (284 files)`. Among them `tests/test-release-files.sh` (44), `tests/test-migration.sh` (208),
    `tests/test-clean.sh` (3), `tests/test-kit-info.sh` (174).
- `agent-verify diff`: `CHANGE REPORT: RISK  (19 files, 8 needing attention)`, `- release: tools/kit-enable.sh`,
  `VERIFY diff: report written (.agent/change-report.md)`.
- Mutation score: no mutation step in this repo, and T2 has no code to mutate.
- Reviewer verdict: `fix-needed` (8 low, docs only, none fails open, Claude and Codex), all eight fixed (below).

## T2 review findings, re-read against aa73eca

Each checked in the file at HEAD and in `git diff 5ba2c18 aa73eca` (which touches only CHANGELOG.md, MIGRATION.md and
adds the review file):

| id | fix asked | at aa73eca | result |
|---|---|---|---|
| T2-1 | a second run is quiet only once the hook is the core's or holds the line | CHANGELOG.md:67-68 "A second run, once the hook git runs is the core's or holds that line, changes nothing and prints no step; until then it prints the step again." | fixed |
| T2-2 | steps only for a hook that doesn't run the check or isn't executable; empty KIT_NAME FAILs `pre-commit`, a non-name `adapter` | CHANGELOG.md:77-78; MIGRATION.md:432-437 ("or an empty `KIT_NAME`; a `KIT_NAME` that isn't a name FAILs `adapter`", "For a hook that doesn't run the check or isn't executable, it prints the fix as a step") | fixed |
| T2-3 | ignored path: not staged, rest staged; `git add` failure: every path "git add failed" | CHANGELOG.md:84-87; MIGRATION.md:426-428, both with the two sentences | fixed |
| T2-4 | a missing ship branch refuses only in a single repo; a workspace skips, exit 0 | CHANGELOG.md:22-24 "(in a single repo; in a workspace a repo without it is skipped, exit 0, nothing recorded)" | fixed |
| T2-5 | G3, G6 cited to `review-s6-r2.md`, H2 to `-r2b.md`; F8/G7 with the directory | CHANGELOG.md:108 (`docs/specs/core-hawthorne-fold/review-s6-r1.md` F8, `-r2.md` G7) and :117 (`review-s6-r2.md` G3 and G6, `-r2b.md` H2) | fixed |
| T2-6 | name "both prints" | CHANGELOG.md:139-140 "A fix to both dirty-tree reads (`hw_repo_dirty`, `hw_tree_dirty`) is planned for 0.6.1 (D-6 A)." | fixed |
| T2-7 | the line at column 0, or a note on leading spaces | both: the fence and the line now sit at column 0 (MIGRATION.md:405-407, with blank lines around), and :409 adds "Put it on a line of its own with nothing before it, no leading spaces: health matches the whole line." | fixed, byte-identical (below) |
| T2-8 | commit the `.githooks/pre-commit` deletion; health FAILs `tree` until then | MIGRATION.md:414-415 | fixed |

**T2-7, byte check** (`.agent/tmp/verify-s7b-rel/t2-7.sh`, `t2-7-before.sh`): `tools/kit-enable.sh:127` builds the
line with `printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1'`, and
line 326 prints it alone inside a `text` fence (`steps_body`, `lib/steps.sh:127-131`). With `<KIT_NAME>` as the name,
that string equals MIGRATION.md:406 byte for byte (`od -c` identical, no trailing blank or CR). The lines before and
after are the column-0 fence. At `5ba2c18` the fence and the line had two leading spaces; at `aa73eca` none. The same
line in ADAPTER.md:455 and CHANGELOG.md:66 (inline) is identical too.

**PASS.**

## Exit criterion: VERSION, CHANGELOG, MIGRATION (campaign.md S7b, item 4)

- `VERSION`: `0.6.0` (and `0.6.0` inside the tarball).
- CHANGELOG.md's first heading is line 3, `## 0.6.0 (2026-11-30)`, the UTC date of `aa73eca` (2026-11-30T15:57:29Z).
  No `## Unreleased`.
- Every behaviour change: each bullet and known limit of `docs/specs/core-hawthorne-fold/release-notes.md` (3 bullets,
  16 limits) and `docs/specs/core-enable-personal/release-notes.md` (5 bullets, 10 limits) is in the entry, read side
  by side here (and by the T2 review, R3). The entry also names the review-round changes: the KIT_NAME refusal, the
  executable check, the per-worktree check, `kit-info forbidden`, `hawthorne overlay --add` and `--help`. The
  raw-rebase tightening for every kit is named first.
- MIGRATION.md `## 0.5.0 to 0.6.0` (line 373). `git diff 060f3d2 HEAD -- lib/adapter.sh` adds 4 `KA_KEYS` rows and no
  `KA_FUNCTIONS` row:

  | key (lib/adapter.sh default) | MIGRATION.md | default there |
  |---|---|---|
  | `RUN_FOLD_FIXUPS` `off` | :382 | `off` |
  | `ENABLE_CORE_FILES` `on` | :383 | `on` |
  | `ENABLE_PRECOMMIT` `hookspath` | :385 | `hookspath` |
  | `PROJECT_NOTES_FILE` `AGENTS.md` | :387 | `AGENTS.md` |

  MIGRATION.md:390 says "no new adapter.sh function", which matches the diff; the one new verb, `hawthorne fold`, is at
  :391. `tests/test-migration.sh` (208/208) checks every key and function has its row.

**PASS.**

## Exit criterion: release-check and the tarball (campaign.md S7b, item 5)

- Re-run here, in the background, on `aa73eca` (scratch directories only; nothing synced, installed, tagged or pushed;
  the tree stayed clean): `release-check: PASS 0.6.0 (421 files, sha256 07ae6699138cf013c948444f8bd8f1039e9d17a9db3a9a511cf5ed2fc6a84371)`.
  Same as the lead's.
- `sha256sum dist/agent-kit-core-0.6.0.tar.gz`: `07ae6699138cf013c948444f8bd8f1039e9d17a9db3a9a511cf5ed2fc6a84371`.
- `dist/agent-kit-core-0.6.0.tar.gz.sha256`: `07ae6699138cf013c948444f8bd8f1039e9d17a9db3a9a511cf5ed2fc6a84371  agent-kit-core-0.6.0.tar.gz`.
  All three agree, so the build is reproducible from `aa73eca`.
- Contents (`.agent/tmp/verify-s7b-rel/tarball.sh`, extracted to a scratch dir): 421 files tracked at HEAD, every one
  byte-equal to HEAD, plus the generated `MANIFEST`. No `docs/specs/`.

**PASS.**

## What the user does

No migrations, deploys, env vars or hosted databases. Nothing was synced into a kit; the campaign keeps kits on 0.3.2
until it closes.

---

**Step 1 — Answer core-enable-personal D-5 and D-6, once the lead has filed them, D-5 first** (expect: each brief, then
the options to choose from)
```text
/decide core-enable-personal
```

---

**Step 2 — Open the PRs.** Done by hand, in the browser, after pushing both branches yourself: first
`ship/core-0-4-0-s7b-core-enable-personal`, then `ship/core-0-4-0-s7b-release-0-6-0` (it holds the first). Push, merge
and any tag are yours.

---

**Step 3 — Record release-0-6-0's milestone M2** (optional: once you accept this release; expect: the milestone shown
as marked in `kit-status release-0-6-0`)
```bash
kit-status mark release-0-6-0 milestone M2
```

---

If a commit to a shipped file lands on this branch after `aa73eca`, delete `dist/agent-kit-core-0.6.0.tar.gz` and its
`.sha256` by hand and re-run `tools/make-release.sh` from the merged commit.

## After merge

What could go wrong: 0.6.0 itself changes only VERSION and two docs, so the risk is a wrong instruction. The fixed
MIGRATION steps were each reproduced by the T2 reviewer and the hook line is checked byte for byte here. The behaviour
risk is what 0.6.0 carries from its stages: the raw-rebase refusal tightens every kit's runs (a kit whose overlay allows
`git rebase` fails lint until the rule is dropped), and the new keys default to 0.5.0's behaviour, with their known
limits listed in the CHANGELOG (the gitdir companion only WARNs until D-6; a global hooks path fails closed until D-5).
How it would be noticed: `kit-info health` or `hawthorne lint-overlay` failing in a kit after its sync, or a sync step
in MIGRATION that doesn't match what `kit-enable` prints. Rollback: `git revert -m 1` the merge on main and delete the
0.6.0 tarball from `dist/` (campaign.md, Rollback); a kit that synced 0.6.0 syncs the tarball its `core.lock` named
before.

## Open decisions

`kit-status decision list release-0-6-0 --open`: "no decisions here". Open for the user, outside this spec:
core-enable-personal D-5 and D-6, written as briefs in `docs/proposals/` and not filed yet (see Needs attention). They
are the user's, through `/decide core-enable-personal` once filed.
