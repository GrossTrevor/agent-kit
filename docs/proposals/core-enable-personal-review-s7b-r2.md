approve

# core-enable-personal: review, S7b round 2 (C-13's guard round on round 1's fix; range HEAD^1..HEAD)

Branch `ship/core-0-4-0-s7b-core-enable-personal` at 7bb9089 (the fix merge). Reviewed `git diff HEAD^1 HEAD`
(bin/kit-info `health_precommit`/`health_pc_e`, lib/common.sh `kc_holds_line`, tools/kit-enable.sh gitdir check phase,
`create_new`, the worktree loop, the staging change) against round 1's findings
(docs/proposals/core-enable-personal-review-s7b-r1.md) and the fix notes (docs/proposals/core-enable-personal-fix-s7b.md).
"Main" is 87e0901 (before S7). Bucket rule (check-in D-13 precedent): only a finding that fails open against main or
against HEAD^1 needs a tightening fix; anything else is a 0.6.0 known limit.

**Verdict: approve.** Every targeted finding closes. Nothing in the fix fails open against main or HEAD^1: each new
check is stricter than HEAD^1, and the default `hookspath` path differs from main only in S7B-8's staging. The six new
findings below are all known limits: each fails the same way at HEAD^1, or is race-only, or only misreports.
Suggested doc-only follow-up: add R2-1 to R2-5 to release-notes.md's known limits, and reword the S7B-4 entry (see R2-3).

**Tests run here** (individual files; no agent-verify, no tests/run.sh): test-enable-personal-review-s7b-r1.sh 42/42,
test-enable-personal-review-s7b-health.sh 4/4, test-kit-health-precommit.sh 181/181 (locked; still asserts the S7B-5
WARN), test-enable-personal.sh 242/242, test-kit-info-enable-personal.sh 284/284, test-enable.sh 352/352 (0.5.0
defaults), test-clean.sh 3/3. Both new test files are mode 100755. `shellcheck -x -S style` on them and on the three
changed scripts is clean.

**Codex second opinion:** run (`codex exec`, focused prompt on fail-open spellings, diff HEAD^1..HEAD). It reported 4
findings. Codex couldn't write to /tmp, so it used read-only probes. I re-ran each end to end on scratch repos, and all
4 are confirmed below: its 1 is R2-1, 2 is R2-4, 3 is R2-3, 4 is R2-5. None fails open against HEAD^1, and Codex said
so itself for each one.

**Repros:** `.agent/tmp/review-s7b-r2/` in the main checkout. Each one sources round 1's
`.agent/tmp/review-s7b/common.sh`, which builds a kit from this checkout (HEAD). The HEAD^1 and 87e0901 comparisons
take the files from git. Run each with `bash <path>`.

## Round 1's findings

| ID | State | Evidence (round 1's repro re-run at HEAD unless named) |
|---|---|---|
| S7B-1 | closed | `r1-nonexec.sh`: (a) a 644 core render: enable prints `Step 1 — Make .../pre-commit executable` / `chmod 755 ...` and no longer says "(the core's hook)". Health gives `FAIL pre-commit a: ... is the core's hook but isn't executable: git skips it`, exit 1. (b) a 644 hook holding R6's line: `FAIL pre-commit b: ... runs the core's check but isn't executable`, exit 1. The commits still go through, because git skips the hook; health now says so. `r1-control.sh` with 755: both commits refused. |
| S7B-2 | closed | `r3-relative-hookspath-worktree.sh`: from the linked worktree, `FAIL pre-commit r (worktree .../wt): .../wt/.hooks-local/pre-commit neither is the core's hook nor runs it`, exit 1, with the create step. From main, before the worktree exists: no line (correct). A new spelling is open: R2-1. |
| S7B-3 | closed | `r9-ws-linked-outside.sh`: from `outside-wt`, `PASS root .../ws` then `FAIL pre-commit src/a: ...`, exit 1. |
| S7B-4 | closed as scoped | `r2-after-exit.sh`: `FAIL pre-commit b: ... neither is the core's hook nor runs it`, exit 1, and enable prints the step. The heredoc case (`r10-companion-and-heredoc.sh` (a)) still passes health (exit 0) and the commit, as release-notes.md says. New spellings are open: R2-3. |
| S7B-5 | open (deliberate) | `r10-companion-and-heredoc.sh` (b): still `WARN pre-commit b: ... isn't the current core's hook`, health exit 0, commit exit 0. Waits on D-6 (a locked-test edit). Listed in release-notes.md. |
| S7B-6 | closed | `r4-writes-outside-gitdir.sh`: (a) `.git/hooks` a symlink into the worktree: enable exit 1, `git status` empty. (b) `KIT_NAME=../../escaped`: enable exit 1, no `escaped-pre-commit`. (b)'s health line prints `(none)` only because the repo never got enabled. Health's KIT_NAME FAIL is covered by test-enable-personal-review-s7b-health.sh (4/4). A dangling `.git/hooks` symlink is refused too (`p6-head1-and-misc.sh` (c)). |
| S7B-7 | closed | `r5-race.sh`: `error: can't write .../.git/hooks/pre-commit (it may have appeared since the check: left alone)`; after enable `700 30`, and `users-own-hook` count 1. The user's hook is intact, mode kept. A race-only directory/symlink spelling is open: R2-5 (no worse than HEAD^1). |
| S7B-8 | closed | `r6-literal-pathspecs.sh`: main and HEAD both stage all five (`A  .githooks/pre-commit`, `A  .kit/mock.conf`, `A  AGENTS.md`, `A  CLAUDE.md`, `A  REVIEW.md`), and the reports are identical. GIT_GLOB/ICASE/NOGLOB_PATHSPECS stage as main does (`p6` (d)). A misreport after a failed `git add` is open: R2-6. |
| S7B-9 | open (deliberate) | Not re-run; untouched by the fix. Waits on D-5, listed in release-notes.md. |

## Fail-open audit of the fix against main and HEAD^1 (question 2)

- **Defaults** (`hookspath`, core files on): the `hookspath` branch of tools/kit-enable.sh is byte-identical to main's
  apart from the staging block. test-enable.sh is 352/352, and `r6`/`p6` (d) stage exactly what main stages.
  `health_precommit` returns at once unless the mode is `gitdir`, as at HEAD^1.
- **Never overwrite, move or chmod a hook:** `create_new` makes a temp file in G, then `ln`, which refuses an existing
  name, including a dangling symlink. `r5` shows the user's hook kept with mode 700. HEAD^1 used `cp` and `chmod`. The
  only gap is race-only and no worse than HEAD^1 (R2-5). The temp file is `rm -f`'d on every return path. Only a kill
  mid-call could leave a `.kit-enable.*` file in the git directory, and git never runs that name.
- **KIT_NAME:** an anchored ERE with no `..`. A slash, a leading dot or dash, or a newline is refused in enable and
  FAILs `adapter` in health. HEAD^1 had no check at all.
- **Containment:** `realpath -m` on G and on G/<KIT_NAME>-pre-commit, matched against `"$rc"/*` (quoted, and the
  trailing `/` stops a prefix sibling like `.git-shared`). It refuses symlinks out (live or dangling, `p6` (c)) and is
  checked before any write. The core's guards already use `realpath -m` (hooks/kit-guard-tests.sh:32).
- **Worktree listing:** a failed `git worktree list` is `ki_die` in enable and FAIL in health. Spaces, locked entries
  and prunable entries parse correctly (`p2`: steps for main, `locked/` and `wt with space/`; the removed `gone` entry
  is skipped, and nothing can commit there). Newline paths are skipped (R2-2), but HEAD^1 checked no worktree at all.
- **kc_holds_line:** stricter than HEAD^1's `grep -qxF`. Every hook it accepts, grep accepted too. It adds the
  stop-at-exit rule, and an unreadable or non-regular file returns 1 (no FIFO hang). False positives (an `exit` inside a
  function or `if` before the line) FAIL, which fails closed, and enable's step says "before any exit in it".
  False negatives: R2-3.
- **Health root:** `health_precommit` now gets cmd_health's root. That covers every case where HEAD^1's
  `kc_find_root "$PWD"` succeeded, plus the fallbacks.
- **git add failure:** nothing unstaged is listed as staged any more (S7B-8's promise). The opposite misreport is R2-6.

## New findings

- [confirmed] R2-1 · low-medium · bin/kit-info:386-389, tools/kit-enable.sh:146-151 · fails open vs main: no (main has
  no gitdir, and its default never checked a linked worktree's hooks either) · vs HEAD^1: no (HEAD^1 checked only the
  main checkout's E, `p6` (a): `(no pre-commit lines)` / `[health exit 0]`) · bucket: 0.6.0 known limit · source:
  claude, codex (its 1)
  A new spelling of S7B-2. The worktree loop runs only when the main checkout's `core.hooksPath` is non-empty and
  relative. A linked worktree can set its own value (`extensions.worktreeConfig` plus `git config --worktree
  core.hooksPath ...`, or an `includeIf "gitdir:..."`). Health from main and from the worktree both pass, and that
  worktree's commit runs another hook.
  Repro: `.agent/tmp/review-s7b-r2/p1-worktree-config.sh` (a). (Its (b), my includeIf variant, didn't take effect:
  the worktree's value printed `''` and the commit was refused. Codex showed the includeIf spelling with git directly.)
  Output (a): `main's core.hooksPath: ''; the worktree's: '.../a-hooks'`, then from main and from the linked worktree
  `(no pre-commit lines)` / `[health exit 0]`. The worktree prints `personal-hook`, `[commit in the linked worktree
  exit 0]`, and `.env` is committed.
  Fix (0.6.0): always run the loop, in health and in enable, whatever main's `core.hooksPath` is. Compare each listed
  worktree's `git -C <w> rev-parse --path-format=absolute --git-path hooks` with E, and check it with `health_pc_e`
  (and enable's step loop) when it differs.

- [confirmed] R2-2 · low · bin/kit-info:390-395, tools/kit-enable.sh:152-158 · fails open vs main: no · vs HEAD^1: no
  (HEAD^1 checked no linked worktree) · bucket: 0.6.0 known limit · source: claude
  `git worktree list --porcelain` without `-z` prints a path holding a newline on two lines. `worktree /.../wt` isn't
  a directory, so `[[ -d $w ]] || continue` drops it silently, in both enable (no step) and health (no FAIL).
  Repro: `.agent/tmp/review-s7b-r2/p2-worktree-newline.sh` (the listing: `worktree .../wt$` / `two$`) and
  `p2b-newline-full-health.sh`.
  Output (p2b): enable's only step names `.../r/.hooks-local/pre-commit`. Health from main shows only the three
  unrelated WARNs, `[health exit 0]`, and `[commit in the newline worktree exit 0]`.
  Fix (0.6.0): `git worktree list --porcelain -z` (git 2.36+), NUL-separated records. FAIL (health) or refuse
  (enable) for a listed path that isn't a directory, unless its record has `prunable`.

- [confirmed] R2-3 · low · lib/common.sh:313-321 (the exit regex), release-notes.md (S7B-4 entry) · fails open vs main:
  no · vs HEAD^1: no (`grep -qxF` accepted all of these and a plain `exit 0` too; `p6` (b): `exit;` gives `[health
  exit 0]` at HEAD^1) · bucket: 0.6.0 known limit · source: claude, codex (its 3)
  Lines that end the shell before R6's line but don't match `^[[:space:]]*exit([[:space:]]|$)`: `exit;`,
  `exec <cmd>`, `return 0` (dash exits at top level), `{ exit 0; }`, `true && exit 0`. The release note says "no
  unconditional `exit` line before it", but `exit;` is one, so the note overstates the check.
  Repro: `.agent/tmp/review-s7b-r2/p3-holds-line-spellings.sh`.
  Output: for each of the five, `(no pre-commit lines)` / `[health exit 0]` / `team-hook` / `[commit exit 0]`. The
  control `exit"0"` breaks the hook (`exit0: not found`, `[commit exit 1]`).
  Fix: now, doc only. Reword the S7B-4 entry to "an `exit` followed by a blank or the end of the line", and list
  `exit;`, `exec`, `return` and `{ ...; }` / `&&` shapes with the heredoc and conditional ones. For 0.6.0, widen the
  regex to `^[[:space:]]*(exit|return)([[:space:];]|$)` plus `^[[:space:]]*exec[[:space:]]+[^<>[:space:]]` (exec with
  a command, not a bare redirection).

- [confirmed] R2-4 · low (needs a hand-set config value ending in a newline) · bin/kit-info:384, tools/kit-enable.sh:144
  · fails open vs main: no (main's hookspath compares the same stripped value and gives no note) · vs HEAD^1: no
  (`p7` k1: the same output) · bucket: 0.6.0 known limit · source: codex (its 2)
  `h=$(git rev-parse --git-path hooks)` strips trailing newlines, so with `core.hooksPath=$'.githooks\n'`, enable and
  health check `.githooks/pre-commit` while git looks in `.githooks<newline>/`.
  Repro: `.agent/tmp/review-s7b-r2/p7-hookspath-trailing-newline.sh`.
  Output (HEAD and HEAD^1 alike): `core.hooksPath: .githooks$ $`, `(no pre-commit lines)` / `[health exit 0]`,
  `[commit exit 0]`, and `.env` is committed.
  Fix (0.6.0): read it with a sentinel (`h=$(git ...; printf x)`, strip `\nx`). Or refuse/FAIL when
  `git config --get core.hooksPath` holds a newline.

- [confirmed] R2-5 · low (race-only: the check phase refuses an existing G/pre-commit) · tools/kit-enable.sh:186
  (`ln -- "$t" "$2"`) · fails open vs main: no (no gitdir there; main's hookspath `cp` has the same directory
  behaviour) · vs HEAD^1: no (HEAD^1's `cp` also wrote into the directory, and its `chmod 755` then changed the
  directory's mode) · bucket: 0.6.0 known limit · source: claude, codex (its 4)
  Without `-T`, when G/pre-commit becomes a directory, or a symlink to one, between check and write, `ln` makes the
  link inside it and returns 0. Enable then reports `created: .../.git/hooks/pre-commit`. Through a symlink, the file
  lands in the worktree. Health FAILs the directory E afterwards, since it isn't a regular file (by reading
  `health_pc_e`; not run).
  Repro: `.agent/tmp/review-s7b-r2/p4-create-new-dir.sh`.
  Output: (a) `[enable exit 0]`, and `pre-commit/` holds `.kit-enable.mmSMvk` (mode 755). (b) `?? shared/.kit-enable.Vpu1cA`
  in `git status`. (c) HEAD^1: `?? shared/hook`, and the `shared/` directory chmodded to `drwxr-xr-x`.
  Fix (one word, 0.6.0 or now if the lead wants it): `ln -T -- "$t" "$2"`.

- [confirmed] R2-6 · low (a report-only error) · tools/kit-enable.sh:283-296 · fails open vs main: no · vs HEAD^1: no
  (HEAD^1 staged nothing in this case and said so per path) · bucket: 0.6.0 known limit · source: claude
  When check-ignore fails (any exit but 0 keeps the path, as S7B-8 asked) and one created path is ignored, `git add`
  stages the others and exits 1. HEAD then lists all five under "created (not staged: git add failed)". Main lists all
  five as "created (staged)". Each misreports in opposite directions. Neither stages anything main wouldn't.
  Repro: `.agent/tmp/review-s7b-r2/p5-add-partial.sh` (a shim makes check-ignore exit 128; AGENTS.md is in .gitignore).
  Output: HEAD gives `created (not staged: git add failed):` with all five, while `git status` shows
  `A  .githooks/pre-commit`, `A  .kit/mock.conf`, `A  CLAUDE.md`, `A  REVIEW.md`. Main gives `created (staged):` with
  all five, the same status.
  Fix (0.6.0): after a failed add, list `git diff --cached --name-only -- <paths>` as staged and the rest as not.

## Dropped

- [dropped] Codex's probe for its 4 (`/proc/self/cwd`) proves only `ln`'s directory semantics. Kept as R2-5 on my
  end-to-end repro.
- [dropped] `realpath -m` portability (no `-m` in some BSD realpaths): the core's guards already rely on it
  (hooks/kit-guard-tests.sh:32-33), and a failure refuses.
- [dropped] `ln` on a filesystem without hard links: not demonstrated. It would `ki_die`, which fails closed.
- [dropped] False positives of the exit rule (an `exit` inside a function or `if` before R6's line): health FAILs and
  enable prints a step. Fails closed.
- [dropped] Spaces, locked entries and prunable entries in the worktree listing: parsed correctly (`p2`).
- [dropped] A NUL byte in E making `read` accept a line `grep -x` wouldn't: contrived, and not demonstrated to run
  the hook past the line.

## Decision briefs

None needed. Every new finding is a 0.6.0 known limit under the D-13 bucket rule. D-5 (S7B-9) and D-6 (S7B-5) stay
as filed.
