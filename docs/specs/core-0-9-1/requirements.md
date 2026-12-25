# core-0-9-1: 0.9.1, the guard holes and release-check in the sandbox

The backlog entries that target v0.9.1 (repo D-11 A), and the release that ships them: B-112, B-115, B-119, B-120 and
B-121 (the guard), B-272 (two action-notify pushes) and B-274 (release-check). A patch release: fixes only (roadmap R2,
repo D-8 A).

**Status:** approved by the user, 2026-12-24.

**Open decisions:** none.

**Already decided:**
- core-0-9-1 D-1 A (2026-12-24): the past-depth code stays, and new checks go in the structural check (R6). This departs
  from the roadmap's 0.9.1 paragraph, which expected B-115's structural rule.
- core-0-9-1 D-2 A (2026-12-24): B-272 moves to v0.10.0 (R12).
- core-0-9-1 D-3 A (2026-12-24): two nights, 2026-12-25 and 2026-12-26, with a target of 2026-12-27.
- core-0-9-1 D-4 A (2026-12-24): the guard task also closes two neighbours of B-120 and B-121 (R2, R3, R10).
- core-0-9-1 D-6 A (2026-12-25, replaces D-5): the lead's result schema loses its `$schema` line (R22).
- repo D-11 A (2026-12-24): this patch comes before the v0.10.0 campaign, from these seven entries.
- core-0-9-0 D-2 B: the guard holes go in 0.9.1, with B-115.
- repo D-8 A, roadmap R2: a patch adds no adapter key and no command.
- core-0-8-0-guard: a step that meets a false refusal belongs in a script file; the guard fails closed.
- release-0-9-0: the tarball is built once, after the last review round; release notes list test files from the diff.

## Context

**Which guard.** The five entries say "Guard", and they mean the `EXTRA_FAST_CMD` guard in `lib/verify/config.sh`
(`av_extra_fast_guard`), not the shell guard. `lib/kit-rules.sh`, `hooks/kit-guard-bash.sh` and
`lib/hawthorne/policy.sh` have no part in these holes and don't change. `agent-verify fast` runs a repo's
`EXTRA_FAST_CMD`, and this guard exits 2 when that line sets one of the six guard keys, so a step can't change the
repo's own `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR`, `LOCAL_DB_HOSTS`, `VENDORED_PATHS` or `IDENTIFIER_PATTERNS`.

**Current behaviour,** probed on 53c49a9 (0.9.0's guard, bash 5.3.9, 2026-12-24). `<step>` prints the key it sees:

| entry | line | the guard | the step sees |
|---|---|---|---|
| B-119 | `env {PROTECTED_TESTS,X}=x <step>`, and nested or second in the group | runs it | `x` |
| B-120 | `env $1PROTECTED_TESTS=x <step>`, `$9`, `(($1PROTECTED_TESTS=3))` | runs it | the value |
| B-121 | `${a[PROTECTED_TESTS $OP 5]}`, `${x: PROTECTED_TESTS $OP 1}`, with `OP==` in the config | runs it | the value |
| B-121, found here | `a[KEY $OP 5]=1`, `test -v 'a[KEY $OP 5]'`, `declare -i y; y="KEY $OP 5"`, `${a[-- KEY]}` | runs it | the value |
| B-120, D-4 | `((++${e}KEY))`, `((--$@KEY))`, `((++$(:)KEY))`, `((++$1KEY))`, after `set -a` | runs it | `1` or `-1` |
| B-121, D-4 | `a=([KEY $OP 5]=1)`, after `set -a` | runs it | `5` |
| B-112 | `: BASE_$'BRANCH'$"x$(case x in x) :;; esac)" =; <step>` | runs it; the plain key is refused | nothing: no line that sets a key was found |

B-115 is a limit, not a hole: past 32 levels of nesting, a rule added to the guard's u2/u2t loop needs a matching check
of its own.

**B-274.** `tools/release-check.sh` names its scratch directory `release-check.XXXXXX`. The locked
`tests/test-hawthorne-report-numbers.sh` refuses a path with a dot and falls back to `/tmp`, which is read-only in the
sandbox. Reproduced: with `TMPDIR` in a directory with a dot the test exits 2 on the read-only file system; in one
without, 836 of 836 pass.

**Who it's for:** every kit that syncs 0.9.1, whose guard keys a repo's own config line can change today; and the user,
whose release nights can't run release-check in the sandbox.

**Why now:** the holes are in the shipped 0.9.0, and v0.10.0's release night needs release-check to pass (repo D-11).

## Requirements

*The line*, *refused*, *t* and *expansion start* mean what they do in core-0-8-0-guard's requirements. *Runs* means the
guard exits 0. A *guard key* is any name in `AV_GUARD_KEYS` or `AV_STEP_HIDDEN_KEYS`, spelled plain or split by quote
marks, backslashes, `$'..'` or `$".."`.

### The guard (T2, +1 review)

- R1 (B-119). [PROPERTY] WHEN a guard key is inside a brace group (after a `{` that isn't part of `${`, with a `,` or
  `..` later on the line) and no unquoted blank outside an expansion stands between that `{` and the key, THE guard
  SHALL refuse the line, with no `=` needed. This covers any position and nesting, what follows the group (`}=x`,
  `}{=x,}`, `}$SFX`), and a quoted blank before the key, a split key included (`env {"a b",PROTECTED_TEST\S,X}=x`, which
  the prototype missed).
- R2 (B-120). [PROPERTY] WHEN a guard key directly follows a positional parameter (`$0` to `$9`), THE guard SHALL decide
  as if the key stood there alone, in every rule: `env $1KEY=x`, `(($9KEY=3))`, `env $1KEY$SFX`, `env {$1KEY,X}=x`,
  `((++$1KEY))`, `((-- $1KEY))`, `let ++$1$2KEY`. And (D-4 A) WHEN a line is arithmetic and one or more expansions of
  any kind stand between a `++` or `--` and a guard key, THE guard SHALL refuse it: `((++${e}KEY))`, `((--$@KEY))`,
  `((++$(:)KEY))`.
- R3 (B-121). [PROPERTY] THE guard SHALL also read a line as arithmetic when it holds a subscript (`name[`, in
  `${a[..]}`, `a[..]=` or a quoted word), a substring offset or length (`${x: ..}`, `${x:0:..}`), or a declaration with
  the integer attribute (`declare`, `typeset`, `local`, `readonly` or `export`, with an option word holding `i`, after
  other option words too: `declare +x -i y`), or (D-4 A) a subscript with no name before it, `]=` in an array's list
  (`a=([..]=1)`). So a key, blanks and an expansion there are refused, and so is `-- KEY`.
- R4 (B-112). WHEN a split guard key is followed (after any `+`, quote marks and backslashes) by `$'` or `$"` whose
  string has no confident end, and an `=`, `++` or `--` follows, THE guard SHALL refuse the line, as it does for the
  plain key.
- R5. [PROPERTY] For generated lines that combine R1's to R4's forms with 0.8.0's (split keys, empty expansions, nesting
  past 32 levels), every line with which bash sets a guard key for the step SHALL be refused. The generator is seeded,
  prints its seed on a failure, and proves it isn't vacuous: 0.9.0's guard must let some of the same lines run.
- R6 (B-115, D-1 A). No new rule SHALL be added to the u2/u2t loop, and the code past the depth limit SHALL stay as in
  0.9.0. R1, R3, R4 and R2's D-4 A form read only the line and t. The rest of R2 only widens what may stand before a key
  in the rules that exist: the structural check already refuses such a key directly before an expansion, so that needs
  no past-depth twin either. A comment there SHALL say that a new rule goes in the structural check, and a test SHALL
  show that R1's to R4's lines are refused with more than 32 levels of nesting after the key too.
- R7. [PROPERTY] Nothing loosens: every line 0.9.0's guard refuses, this one SHALL refuse. The test uses a frozen copy
  of `v0.9.0`'s `lib/verify/config.sh` as a new fixture.
- R8. For every line of at most 1,024 bytes THE guard SHALL exit 0 or 2, within 5 s, repeated `{` and `{KEY,` at the cap
  included.
- R9. These lines SHALL still run (new controls, both directly and through `agent-verify fast`):
  `cp {a,b} "$SPECS_DIR"`, `cp {a,b} "${SPECS_DIR}/"`, `echo {a,b} PROTECTED_TESTS`,
  `{ echo PROTECTED_TESTS; echo a,b; }`, `echo $1 PROTECTED_TESTS`, `echo PROTECTED_TESTS $e`,
  `ls x[0-9]; echo PROTECTED_TESTS`, `a=([0]=1); echo PROTECTED_TESTS`, `echo --${e}PROTECTED_TESTS`,
  `((n++)); echo PROTECTED_TESTS`, and every line a locked guard test pins as running.
- R10. ADAPTER.md's `EXTRA_FAST_CMD` paragraph and the guard's comment SHALL state R1 to R4 and the new false refusals,
  accepted because the guard fails closed, each pinned as refused by a test. All run on 0.9.0:
  - a key in braces that sets nothing: `grep -E '{PROTECTED_TESTS,x}' f`, `jq '{SPECS_DIR, a}' f`;
  - a key, a blank and an expansion on a line that also has a subscript, a glob such as `x[0-9]`, or `${x:0:3}`:
    `ls x[0-9]; echo PROTECTED_TESTS $e`; the same with `grep -- PROTECTED_TESTS f`;
  - a split key's anchor with an `=` later: `grep -q '^BASE_'BRANCH'$' f || X=1`;
  - (D-4 A) on a line with arithmetic, a `++` or `--` before an expansion and then a key: `((n = 1)); echo --${e}KEY`;
  - (D-4 A) a key, a blank and an expansion on a line with `]=`: `a=([0]=1); echo PROTECTED_TESTS $e`.

### release-check (T1)

- R11 (B-274). `tools/release-check.sh` SHALL create its scratch directory with a name it gives no dot
  (`release-check-XXXXXX`). IF `TMPDIR` itself has a dot THEN nothing changes: that's the caller's path.

### The lead's result schema (T6, D-6)

- R22 (B-287). `lib/hawthorne/lead-result.schema.json` SHALL hold no `$schema` key, because CLI 2.1.358 refuses the
  2020-12 one and every lead session then exits at launch. Nothing else in the schema changes.

### The action-notify pushes (D-2)

- R12 (B-272, D-2 A). THE entry SHALL be retargeted to v0.10.0 with `kit-status backlog set`, and `lib/notify.sh`, the
  Stop hook and the test guard SHALL stay as in 0.9.0. Reason: both pushes need new notification kinds, which a patch
  can't add.

### Release (REL-0.9.1)

- R13. VERSION SHALL be `0.9.1`, and CHANGELOG.md's first `## ` heading `## 0.9.1 (<date>)`, the release commit's UTC
  date. The entry says it's a patch (no adapter key, command, flag or changed default), has one bullet per entry with
  its B-id and row, names R10's false refusals, lists under "Tests:" the files `git diff --name-only v0.9.0 HEAD --
  tests/` shows, and ends with **Known limits**: 0.9.0's that still hold (without the three this closes), and "Out of
  scope" here.
- R14. MIGRATION.md SHALL gain `## 0.9.0 to 0.9.1`: the sync and reinstall steps; that a repo's `EXTRA_FAST_CMD` can now
  exit 2 where it ran, with R10's examples and the script-file way out; and whether a run prepared under 0.9.0 must be
  approved again, checked against `hw_approval_hash_of` and `git diff v0.9.0 -- lib/hawthorne templates`, not assumed.
- R15. [PROPERTY] `KA_KEYS`, every key's default and kind, and `KA_FUNCTIONS` SHALL equal `v0.9.0`'s.
- R16. THE roadmap's v0.9.1 rows SHALL be ticked, each naming `core 0.9.1, core-0-9-1` before its `(B-<n>)`, and
  `tests/test-backlog-seed.sh` passes.
- R17. Every fix round on T2 SHALL get its own review (AGENTS.md), its brief forbidding changes beyond the findings it
  names, and every round comparing the head with main as well as the last round. The release text gets one review with
  the Codex second opinion before release-check.
- R18. Only after the last review round, `tools/release-check.sh` SHALL print `release-check: PASS 0.9.1` on the release
  branch's head, and `tools/make-release.sh` SHALL build the tarball and its `.sha256` once.
- R19. [PROPERTY] Nothing syncs the release into a kit, runs `tools/kit-install.sh` for real, tags, pushes, merges,
  opens a PR or publishes. The hand-off gives the user the push, tag, and `gh release create v0.9.1 … --latest` steps,
  with the notes file already built.
- R20. After the merge, the lead SHALL set B-112, B-115, B-119, B-120, B-121, B-274, B-280 and B-287 `done "core 0.9.1, core-0-9-1"`
  on main. B-272 isn't among them (R12).

### Every task

- R21. Existing test files, fixtures and mocks stay unchanged. New cases go in
  new files, mode 100755, `shellcheck -x -S style` clean from the repo root, with no run of twelve digits. Nothing
  kit-specific, no person's name. `agent-verify full` PASSes on the branch's head.

## The user's locked edits

**One,** for R22, made by the user on 2026-12-25 (f030ca4): `tests/test-hawthorne-lead-result.sh` no longer demands the
`$schema` line. For the rest, none. Counted on 53c49a9 by running the locked tests on a scratch prototype of R1 to R4 and
R11:
- the 15 files that test this guard (`tests/test-verify-guard-*.sh`, `tests/test-verify-config-guard-keys*.sh`) pass;
- the other 97 locked test files that use `EXTRA_FAST_CMD`, load `config.sh` or name release-check pass;
- the rest of `tests/` wasn't run on the prototype;
- no `agents/*.md`, `skills/*/SKILL.md`, render sum, kit-info fixture or mock is touched.

The plan recounts this against HEAD, a fix round's new test files included.

## What changes, and what must not

Changes: `lib/verify/config.sh`, ADAPTER.md's `EXTRA_FAST_CMD` paragraph, `tools/release-check.sh` (one line), new files
under `tests/`, `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `docs/specs/roadmap-1-0/` and `docs/specs/backlog.md`
(kit-status only).
Must not change: `lib/adapter.sh`, `lib/notify.sh`, every file in `hooks/`, `lib/kit-rules.sh`, `lib/hawthorne/` but
for R22's one line, the installer, agents and skills, the guard's 1,024-byte cap and 32-level limit, and any kit.

## Out of scope

- **A key name that an expansion builds**, `env {PROTECTED,X}_TESTS=x` and `env PROTECTED_{TESTS,X}=x` among them. Both
  set the key and run today (probed). ADAPTER.md already names built-up names as not read, and B-119 is about a whole
  key in a group. A known limit.
- A key set with no operator the guard can see: `read`, `printf -v`, a nameref (ADAPTER.md names them).
- The shell guard, the run's guard and the test guard.
- release-check inside a `TMPDIR` that has a dot (R11).

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved, D-1 to D-4 answered | none |
| M2 | release-check PASS 0.9.1 and the tarball built | 2026-12-27 |

M2's target is D-3 A. The user gave no date for M1.
