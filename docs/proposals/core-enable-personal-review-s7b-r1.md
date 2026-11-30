fix-needed

# core-enable-personal: review, S7b round 1 (T2, T4, T6, T8; range 87e0901..HEAD)

Branch `ship/core-0-4-0-s7b-core-enable-personal` at 0d57d60. Reviewed against requirements.md R1-R14, design.md,
plan.md (Settled, Needs attention), decisions.md (D-1 A, D-2 A, D-3 A) and the campaign journal's two S7 notes.
"Main" below means 87e0901 (main before S7's merge).

**Tests run here** (individual files only; the lead's `agent-verify full` owns the logs): test-enable-personal.sh
242/242, test-kit-health-precommit.sh 181/181, test-kit-info-enable-personal.sh 284/284, test-pipeline-notes-file.sh
115/115, test-pipeline-render.sh 116/116 (default renders keep `tests/fixtures/render-0.4.0.sha256`).

**Codex second opinion:** run (`codex exec`, focused prompt on the fail-open list, against 87e0901). It reported 6
findings; each one was re-run here on a scratch repo and all 6 are confirmed below (S7B-1, -2, -3, -5, -6, -7, -8).

**Repros:** `.agent/tmp/review-s7b/` in the main checkout. Each script sources `common.sh`, which builds a kit
(a copy of this core plus the web mock's `kit/`, with lines appended) and scratch repos under a fresh `$TMPDIR`
directory, with a scratch `HOME` and `GIT_CONFIG_NOSYSTEM=1`. Run each with `bash <path>`.

None of the findings fails open against main in the strict sense: on main, `gitdir` didn't exist and health never
looked at a pre-commit hook in either mode. S7B-7 widens a window main already had. Most of them break the guarantee
this spec adds (R8, F-5: "never let the secret and `.env` guard be silently absent"), so health reports no FAIL while
a commit skips the core's check.

## Findings

- [confirmed] S7B-1 · medium · bin/kit-info:373-374 (health_precommit), tools/kit-enable.sh:139 · fails open vs main:
  no (main had no check), but it is the exact gap R8/F-5 is meant to close · source: claude, codex (its 1)
  With `gitdir`, an effective hook E that is byte-identical to the core's render, or that holds R6's line, passes
  even when it isn't executable. git skips a non-executable hook (`hint: ... ignored because it's not set as
  executable`), so the commit runs no check. Enable's case 1 also says "already there, left alone (the core's hook)"
  and prints no step. The companion WARN already tests `-x`; E doesn't.
  Repro: `.agent/tmp/review-s7b/r1-nonexec.sh` (control with mode 755: `r1-control.sh`).
  Output: (a) after `chmod 644` on G/pre-commit, enable gives `already there, left alone: .../.git/hooks/pre-commit
  (the core's hook)`, health shows `(no pre-commit lines)` / `[health exit 0]`, and the env-file commit gives
  `[commit exit 0]`. (b) An existing 644 hook holding R6's line: also no pre-commit line, health exit 0, and the commit
  succeeds. Control: both commits are refused with `pre-commit: refusing to commit a real .env file`, exit 1.
  Fix: in health, treat E as passing only when `[[ -f $e && -x $e ]]` (FAIL "E isn't executable: git skips it" with a
  `chmod 755` step otherwise). In enable, case 1 and the "holds the line" check also require `-x`, and print a step
  when E isn't executable. Add a case to a new test file.

- [confirmed] S7B-2 · medium · bin/kit-info:362-367, tools/kit-enable.sh:134-135 · fails open vs main: no · source:
  claude, codex (its 2)
  E is resolved once, from the main checkout. With a relative `core.hooksPath`, git resolves it from each worktree's
  top, so a linked worktree (where the kit's agents commit with AGENT_ISOLATION=worktree) runs a different file.
  Health, run from the main checkout or from the linked worktree, checks only the main checkout's E.
  Repro: `.agent/tmp/review-s7b/r3-relative-hookspath-worktree.sh` (local `core.hooksPath=.hooks-local`, an untracked
  hooks directory excluded in info/exclude, created as enable's step says).
  Output: `git status in main: ''`. Health from main and from the linked worktree both give `(no pre-commit lines)` /
  `[health exit 0]`. In the linked worktree `the hook git runs there: .../wt/.hooks-local/pre-commit` (absent), and
  the env-file commit gives `[commit in the linked worktree exit 0]`. The control commit in main is refused (exit 1).
  The same holds for a tracked relative hooks path (husky) whose line the user adds without committing it, except that
  health then FAILs `tree` for the dirty file rather than `pre-commit`.
  Fix: when `git config --get core.hooksPath` is relative, health checks E in every worktree from
  `git worktree list --porcelain` (FAIL per worktree that lacks it), or FAILs/WARNs that a relative hooks path can't be
  wired in once for all worktrees. Enable's step should say so too. The plan's T4 case ("in a linked worktree ...
  when an existing hook runs it through R6's line") used G/pre-commit only.

- [confirmed] S7B-3 · low · bin/kit-info:351 (health_precommit's `kc_find_root "$PWD" || return 0`) · fails open vs
  main: no · source: codex (its 2, second half)
  In a workspace, health run from a repo's linked worktree outside the workspace directory finds the root through
  cmd_health's fallbacks (`PASS root`), but health_precommit uses only `kc_find_root "$PWD"`, so it returns without a
  line.
  Repro: `.agent/tmp/review-s7b/r9-ws-linked-outside.sh`.
  Output: from the workspace root, `FAIL pre-commit src/a: ... neither is the core's hook nor runs it` with the step
  and exit 1. From `outside-wt`: only `PASS root .../ws` and an unrelated `FAIL hooks` (the Stop-gate probe in a
  workspace, journal S2; Codex saw exit 0 without it), with no pre-commit line, and the env-file commit gives
  `[commit exit 0]`.
  Fix: pass cmd_health's resolved `$root` into health_precommit, and move the call after the root is found (or repeat
  the same three fallbacks).

- [confirmed] S7B-4 · low · bin/kit-info:374, tools/kit-enable.sh:199 · fails open vs main: no; as R8 is written
  ("holds R6's line") · source: claude, codex (its 3, first half)
  "Runs the line" is a whole-line `grep -qxF`. A line after an `exit 0` (the natural edit: append at the end), or one
  inside a quoted heredoc, passes, but it never runs.
  Repro: `.agent/tmp/review-s7b/r2-after-exit.sh`, `.agent/tmp/review-s7b/r10-companion-and-heredoc.sh` (a).
  Output: E is `#!/bin/sh / echo team-hook / exit 0 / <R6's line>`. Health gives `(no pre-commit lines)` /
  `[health exit 0]`, the hook prints `team-hook`, and the commit succeeds (`[commit exit 0]`). The heredoc case is the
  same.
  Fix (cheap, within R8): FAIL when a line matching `^[[:space:]]*exit([[:space:]]|$)` comes before R6's line in E, or
  WARN on it. A full parse isn't worth it, so list the heredoc and conditional shapes as a known limit in
  release-notes.md.

- [confirmed] S7B-5 · low · bin/kit-info:375-377 · fails open vs main: no; the plan's Settled made this a WARN, which
  sits awkwardly with D-2 A · source: codex (its 3, second half)
  When E holds R6's line, a companion `G/<KIT_NAME>-pre-commit` with any content gets only a WARN ("an older core's
  check"), so an executable `exit 0` there passes health. By D-2 A, a stale render at E FAILs, but a stale or foreign
  companion doesn't.
  Repro: `.agent/tmp/review-s7b/r10-companion-and-heredoc.sh` (b).
  Output: `WARN pre-commit b: .../mock-web-kit-pre-commit isn't the current core's hook (an older core's check)`,
  `[health exit 0]`, and `[commit exit 0]` for the env file.
  Needs a decision: brief D-4 below.

- [confirmed] S7B-6 · low · tools/kit-enable.sh:132-133, 191, 195 · fails open vs main: no (main's hookspath always
  writes in the worktree), but it breaks R6/R7 for gitdir · source: codex (its 4)
  (a) If `.git/hooks` is a symlink into the worktree (a common way to share hooks), gitdir writes the core's hook
  there. (b) `KIT_NAME` is now part of a path, unchecked: `KIT_NAME=../../escaped` writes `<root>/escaped-pre-commit`,
  and health says nothing about it.
  Repro: `.agent/tmp/review-s7b/r4-writes-outside-gitdir.sh`.
  Output: (a) `?? hooks-shared/pre-commit` in `git status`. (b) `-rwxr-xr-x ... /b/escaped-pre-commit` and
  `?? escaped-pre-commit`. Health has no KIT_NAME line (`(none)`).
  Fix: in the check phase, refuse when `realpath -m "$g"` isn't under `realpath "$c"` (the common dir). Refuse (enable)
  and FAIL adapter (health) for a KIT_NAME holding `/`, or anything outside `[A-Za-z0-9._-]`.

- [confirmed] S7B-7 · low · tools/kit-enable.sh:140, 191, 195 · fails open vs main: narrowly yes. Main's hookspath
  path tests `-e` immediately before its `cp`; gitdir decides in the check phase and copies much later, after the
  ENABLE_FILES writes and the BASE_BRANCH git calls (and, in a workspace, after other repos) · source: codex (its 5)
  A hook created in that window is overwritten in place and chmodded to 755, against R7.
  Repro: `.agent/tmp/review-s7b/r5-race.sh` (a git shim on PATH creates a mode-700 hook at the write phase's
  `origin/HEAD` query, standing in for a concurrent installer).
  Output: after enable, `755 2244` and `0` lines of `users-own-hook`: the user's hook is gone.
  Fix: create without clobbering, e.g. `( set -C; cat -- "$TMP/hook" > "$g/pre-commit" ) && chmod 755 "$g/pre-commit"`,
  or `cp` to a temp name in G and `ln -T` (fails if the name exists) then `rm` the temp. On failure, ki_die (or fall
  back to the beside case).

- [confirmed] S7B-8 · low-medium · tools/kit-enable.sh:229-250 · fails open vs main: no (staging only; the hook in
  `.githooks/` runs either way). It is a default-behaviour change against 0.5.0 (R9: "With the defaults, what is
  staged SHALL be as in 0.5.0") · source: claude, codex (its 6)
  This is journal note 1's deviation from the plan's Settled ("any other exit keeps it, so git add fails"). With
  `GIT_LITERAL_PATHSPECS=1` inherited (git 2.53 refuses it with check-ignore, journal S5), every check-ignore exits 128,
  so the defaults stage nothing. The report still lists every path under "created (staged)".
  Repro: `.agent/tmp/review-s7b/r6-literal-pathspecs.sh` (runs main's `tools/kit-enable.sh`, taken from git, beside
  the branch's).
  Output: main stages all five paths (`A  .githooks/pre-commit`, `A  .kit/mock.conf`, `A  AGENTS.md`, ...). The branch
  prints five `fatal: ...: pathspec magic not supported by this command: 'literal'` lines and lists the same five under
  `created (staged):`, and `git status` shows all five as `??`.
  Fix: run check-ignore as `env -u GIT_LITERAL_PATHSPECS git -C "$root" check-ignore -q --no-index -- "./$p"` (the
  `./` already keeps a name from reading as magic). On any other exit, do as Settled says: keep the path in `to_stage`,
  so `git add` either stages it as 0.5.0 did or fails with 0.5.0's note. Never list an unstaged path under
  "created (staged)".
  Verdict on journal note 1: the deviation on its own is harmless and arguably friendlier, but with this environment
  it changes the defaults and misreports, so go back to the Settled behaviour.

- [confirmed] S7B-9 · low · tools/kit-enable.sh:136, 199-201 (the step) · fails closed, not open · source: claude
  When `core.hooksPath` comes from the global (or system) config, E is a hook every repo on the machine runs. The step
  tells the user to add R6's line there, and then every commit in every repo without `<KIT_NAME>-pre-commit` fails.
  Repro: `.agent/tmp/review-s7b/r7-global-hookspath.sh`.
  Output: `Step 1 — Run the core's pre-commit check from .../home/.githooks/pre-commit`. After the line is added, an
  unrelated repo's commit gives `.../other/.git/hooks/mock-web-kit-pre-commit: not found` and
  `[commit in an unrelated repo exit 1]`.
  Needs a decision: brief D-5 below.

## Dropped

- [dropped] Journal note 2, "kc_repos returns 0 on an empty repo list, so a workspace passes health and enable
  silently": not reproduced. Enable refuses (`error: no repos in the workspace ...`, exit 1), and health FAILs
  `repos: no git repos found`, exit 1, though health_precommit itself loops zero times. A repo the kit lists that
  isn't a git repo is dropped the same way by enable, health and every other kc_repos caller, as on main. Repro:
  `.agent/tmp/review-s7b/r8-empty-repos.sh`.
- [dropped] An empty `core.hooksPath` value: `git rev-parse --git-path hooks` dies (`The empty string is not a valid
  path`), so enable refuses and health FAILs "can't find its hooks". Fails closed. Probe:
  `.agent/tmp/review-s7b/r11-empty-hookspath.sh`.
- [dropped] Default renders and defaults: byte-identical (the two render tests above). The hookspath branch of enable
  is unchanged apart from the staging filter (S7B-8). The bad-value checks refuse in enable and FAIL in health. All
  three keys are documented (ADAPTER.md, MIGRATION.md, KA_KEYS, both fixtures, the web mock). Nothing kit-specific
  is named. No hook gained a per-key subshell (only kit-info health, which isn't a hook).

## Decision briefs (for the lead to file with `kit-status decision add core-enable-personal --file ...`)

### D-4: Should health FAIL, not WARN, when a gitdir repo's companion `<KIT_NAME>-pre-commit` isn't the current render?   [blocks: S7B-5's fix]  [reversible: yes]
**Why it matters now:** when E runs the companion, health only WARNs on what the companion holds, so any executable
there (an `exit 0`) passes. This fails open on R8's intent (repro S7B-5).
**Context:** plan.md Settled, "Health": the two WARNs "only add". D-2 A (decisions.md): a stale render at E FAILs,
because "a stale guard is still a guard the user must look at". bin/kit-info:375-377. Enable refuses a companion
that differs (tools/kit-enable.sh:142), but health doesn't.
**Options:**
  A. FAIL when the companion is missing, not executable, or not the current render, the same as D-2 A for E. The
     refresh is the same by hand (delete it, re-run enable). This also closes the missing-companion case, now a WARN.
  B. FAIL only when it is missing or not executable; WARN when it differs. A tampered companion still passes.
  C. Defer: keep the WARN and list it as a 0.6.0 known limit.
**Recommendation:** A, because it matches D-2 A and enable's own refusal. Confidence: medium.
  What would change it: the work kit syncs often and finds the FAIL noisy. If it turns out wrong: preflight FAILs
  after a sync; B is a one-line change.
**Timeline impact:** A or B: about 20 min in the fix round. C: none.

### D-5: What should gitdir enable do when the hooks path comes from the global or system config?   [blocks: S7B-9's fix]  [reversible: yes]
**Why it matters now:** the step tells the user to add R6's line to a hook every repo on the machine runs, and
following it breaks commits in every repo without the kit (repro S7B-9).
**Context:** tools/kit-enable.sh:136 reads `git config --get` (all scopes). R6: enable SHALL NOT change the repo's
git config. ADAPTER.md's gitdir paragraph doesn't mention scope. `git config --show-scope --get core.hooksPath` gives
the scope.
**Options:**
  A. For a global or system hooks path, print a guarded line instead: run the companion only when it exists,
     `f="$(git rev-parse ...)/hooks/<KIT>-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1`. Health still requires the
     companion (S7B-5 or D-4) in kit repos. Other repos are unaffected.
  B. Refuse with a note: set a local hooks path by hand first. Safe, but more work for the user.
  C. Defer: keep the step, and add a warning to ADAPTER.md and the step text.
**Recommendation:** A, because it keeps the one-line hand edit, and health still fails closed in kit repos.
  Confidence: medium. What would change it: a guarded line counts as fail-open by F-5's reading. If it turns out
  wrong: a kit repo missing its companion runs no check, but health FAILs it.
**Timeline impact:** A: about 30 min with a test. B: about 15 min. C: about 5 min.
