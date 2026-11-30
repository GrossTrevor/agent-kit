# core-0-6-1: design

Line numbers are from main at `500f5ab` (0.6.0 plus the roadmap). Three read-only research passes checked each one on
2026-11-30.

## 1. The plan reader (K-1, R1-R2)
`hw_plan_verifies` (`lib/hawthorne/run.sh:301-314`):
- **Today:** line 305 sets the current task from any `^#+ |^[-*] |^\*\*` line, and line 307 takes the first known id
  among its first four words. So `- deps: T2` and `` - `deps` (must merge first): T2. `` (about 80 such bullets in
  real plans) steal the next verify.
- **Fix:** line 305 matches `^#+ ` only, and line 307 becomes `cur = (w[2] in known) ? w[2] : ""`. A non-task heading
  clears the current task.
- **Evidence:** all 18 plans on main use `### Tn` or `### Tn: title`. The fix gives identical output for 17 of them,
  and corrects core-0.3.1's four (R2's property, run over the real plans).

## 2. Template conditions (K-2, R3-R5)
`cmd_render` (`bin/kit-info:745-754`):
- The `if` that strips one prefix becomes a `while` over leading `{{?K}}`/`{{!K}}` prefixes. Every key is checked
  (unknown → exit 2, even after a failing condition), `keep=0` once any condition fails, and every prefix is stripped.
- The help line `bin/kit-info:19` and ADAPTER.md:547-548 say "one or more leading prefixes". The header keeps its line
  count, because AGENTS.md's `3,28` range is tested.
- **Ship skill:** `:10`, `:87` and `:173` get `{{?WORKSPACE}}{{!AGENT_IN_PLACE}}`, WORKSPACE first, because the locked
  `tests/test-pipeline-ship.sh:247-256` greps `^\{\{\?WORKSPACE\}\}` lines. They also get
  `{{?WORKSPACE}}{{?AGENT_IN_PLACE}}` variants: `:10` "the clean tree, the branch, each task's commits" and `:87` "Run
  the kit's checks in each repo."
- **Renders:** no template has a stacked prefix today, and the variants drop out at `worktree`, so the default renders
  and `render-0.4.0.sha256` (taken at `worktree`) don't move.
- **The locked edit (D-1):** `tests/test-kit-info.sh:202-210` pins the old reading: a `{{?NOTIFY_CMD}}{{!NOTIFY_CMD}}`
  line printed with its second marker as text. Patch: `docs/proposals/core-0-6-1-K-2-locked-edit.patch` (template text,
  the label, one expected line dropped).

## 3. The run guard (K-3, R6-R8) · +1 review
- **(a) `hw_touches_base`** (`lib/hawthorne/policy.sh:161-174`; called at `hooks/hawthorne-gate.sh:62` and
  `hooks/hawthorne-guard.sh:50`):
  - it gains the main checkout as an argument;
  - it compares `git -C <dir> rev-parse --path-format=absolute --git-common-dir` with the run's repos' (`kc_repos` in
    a workspace); no match returns 1, before the branch-name check;
  - if git can't read the run's common dir, it refuses.
- **(b) The hook-skip entry** (`policy.sh:62`, its `-…n…` alternative). `hw_forbidden` reads this entry two ways:
  - on the line with quoted text blanked, by a scanner that tracks quotes as `hw_simple_command` does
    (`policy.sh:178-194`);
  - on each quoted string's own text, so `bash -c 'git commit -n'` is still read.

  An unbalanced quote or `$'` makes it match the raw line, which fails closed. `kit-info forbidden` notes that this
  entry is read quote-aware.
- **Why not blank quotes for every entry:** it would open `bash -c '…'`.

## 4. Dirty-tree reads (K-6, R9)
`hw_tree_dirty` (`run.sh:137-147`) and `hw_repo_dirty` (`run.sh:828-838`) print `"${p//$'\n'/\\n}"`, the fix
core-hawthorne-fold D-6 tried. Callers: fold `run.sh:955-956`, preflight `:215`, start `session.sh:109`, resume
`session.sh:181`.

## 5. Enable and health (K-4, K-5, K-7, K-8, R10-R14) · +1 review
- **K-5:** `bin/kit-info:416-417` changes from WARN to `hline FAIL`, using the texts from commit 449b086: "…which is
  missing: every commit fails (run kit-enable)", "…isn't executable: every commit fails", "…isn't the current core's
  hook: delete it and run kit-enable again". Also:
  - the comments at `:345` and `:415` are updated;
  - a non-executable companion joins `KI_PC_X`, so health prints its `chmod` step. Enable still never chmods it.
- **K-5's locked edit** (core-enable-personal D-6 A): `warns()` at `tests/test-kit-health-precommit.sh:811-821`, four
  assertions in each of its three calls. Patch: `docs/proposals/core-0-6-1-K-5-locked-edit.patch`.
- **K-4:**
  - enable reads `git config --show-scope --get core.hooksPath` (`tools/kit-enable.sh:146`);
  - for `global` or `system` the step's line is `f="$(git rev-parse --path-format=absolute
    --git-common-dir)/hooks/<KIT_NAME>-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1`;
  - enable's check (`:242`) and health's (`bin/kit-info:413`) accept that line only for those scopes;
  - in a workspace the step is printed once per hooks path;
  - ADAPTER.md's gitdir paragraph (`:446`) names the scope.
  - K-4 lands after K-5, so a missing companion behind the guarded line FAILs rather than WARNs.
- **K-7:** before `tools/kit-enable.sh:258`, if `<common dir>/hooks/pre-commit` exists (`-e` or `-L`), enable adds a
  note to `notes+=`: "`<path>` stops running once core.hooksPath is set to .githooks: copy its checks into
  .githooks/pre-commit". No health change.
- **K-7's locked edit (D-2):** `tests/test-enable-personal.sh:708` pins the workspace default report to 0.5.0's.
  Patch: `docs/proposals/core-0-6-1-K-7-locked-edit.patch`, which compares the report without that note's line.

| finding | where | fix |
|---|---|---|
| R2-1 | `bin/kit-info:388-391`, `tools/kit-enable.sh:146-151` | Always run the every-worktree loop; check each worktree whose `--git-path hooks` differs from E |
| R2-2 | `kit-info:392-396`, `kit-enable.sh:152-158` | `git worktree list --porcelain -z`; a listed non-directory FAILs or refuses, unless prunable |
| R2-3, S7B-4 | `lib/common.sh:313-321` (regex `:318`) | `^[[:space:]]*(exit\|return)([[:space:];]\|$)` or `^[[:space:]]*exec[[:space:]]+[^<>[:space:]]`. A heredoc or conditional stays a known limit |
| R2-4 | `kit-info:384`, `kit-enable.sh:144` | A hooks path holding a newline FAILs or refuses (read with a sentinel) |
| R2-5 | `kit-enable.sh:186` | `ln -T -- "$t" "$2"` |
| R2-6 | `kit-enable.sh:283-296` | After a failed `git add`, list `git diff --cached --name-only -- <paths>` as staged, the rest as not |

Repros for R2-1 to R2-6 are in the main checkout's `.agent/tmp/review-s7b-r2/` (p1, p2, p2b, p3, p7, p4, p5). The
fixer turns each into a case in the new test file.

## 6. Kit verify modes (K-9, R15-R16) · +1 review
Q1 fails open in kit-mode dispatch, next to where the trusted stamp is recorded, so it gets the extra round.
- **Q1:**
  - `bin/agent-verify:53` and `bin/kit-info:255` normalise the mode values with `${km_fast//[[:space:]]/ }` and match
    whole words;
  - `hooks/kit-record-verify.sh` needs no change: a reserved name exits 2 with no PASS.
- **Q3:** the help listing at `bin/agent-verify:82-88` skips reserved names.
- **Q2a:** `lib/verify/audit.sh:74` and `:122` escape `\`, tab, newline and CR in the path they write. The review named
  only `:122`.
- **Q2b:** `audit.sh:81` and `:112` run `git -c grep.column=false -c color.grep=never grep --no-color`.

## 7. Workspaces (K-10, R17-R18)
- **R17:** `lib/verify/scan.sh:227-230` caches the value-rule state once per run (`AV_VALUES_READY`). `AV_VENDORED`
  (`:251`) is rebuilt when `ROOT` changes (`AV_VALUES_ROOT`); warnings stay once per run. With `-v`, steps run in a
  subshell, which is why the bug hid.
- **R18:** `lib/status/check.sh:41-57` (`check_branches_ws`) reads repo paths from `- owns:` bullet lines and their
  indented continuation lines (core-status-people design §2). It reads the whole plan when there's no `owns` line.

## 8. Run safety (FB-1 to FB-4, R19-R22)
- **FB-1 · +1 review:**
  - `hw_overlay_json` (`lib/hawthorne/overlay.sh:227-237`) adds the top-level `crossSessionInbound: "refuse"`;
  - `cmd_lint_overlay` (`:239-263`) refuses a value other than `refuse`, with its own message. Today a bad overlay
    reads as "holds a forbidden rule" (`:367`), which would mislead.
  - **Why `--settings` works:** the docs say `refuse` in user settings applies "unless managed settings or the
    `--settings` flag set a value", and that `--settings` sets the key, so the run's `--settings` overlay
    (`session.sh:208`) is honoured.
  - **Version:** cross-session messaging needs Claude Code 2.1.224 or later. An older Claude Code ignores the key,
    which is harmless.
- **FB-2:**
  - `next` (`run.sh:440`) adds `start: ($s.from // .base_sha)`: a string in a single repo, `{repo: sha}` in a
    workspace (`base_sha` holds `<repo> <sha>` lines, `run.sh:40-48`);
  - `from` stays, because the locked `tests/stub-claude.sh:76` reads it;
  - `skills/hawthorne/SKILL.md:112-114` says "`git switch -c <ship> <start>`: the stacked branch, else the base's
    commit when the run started, never the base by name". `git switch *` is already allowed (`overlay.sh:133`).
- **FB-3:**
  - init (`run.sh:389-395`) checks, for each done task with a recorded `branch` that `hw_repo_with_branch` finds,
    `merge-base --is-ancestor <branch> <start>`;
  - `<start>` is the existing ship, else `--from`, else the base;
  - if any check fails, init dies before writing the run file, naming each.
  - The dropped-task case: a done T1 merged into an older stage's ship branch, outside base. A new run with a new ship
    drops it, and T2 starts on a branch without T1's code.
- **FB-4:**
  - after the commit lines (`agents/implementer.md:32-34`, `agents/test-writer.md:25-27`), one unconditional line:
    "One git command per Bash call: `git add <files>`, then `git commit -m '…'`. Never chain them with `&&`, `;` or `|`:
    a Hawthorne run's gate denies chains";
  - the gate (`hooks/hawthorne-gate.sh:63`) is unchanged.

## 9. The render fixture
FB-2 and FB-4 change rendered text in `skills/hawthorne/SKILL.md` and the two agents, so their tasks regenerate those
sums in `tests/fixtures/render-0.4.0.sha256` (`SHOW_SUMS=1 bash tests/test-pipeline-isolation.sh`), in the same commit
and with a header line. The fixture isn't a locked test: `PROTECTED_TESTS` is `tests/test-*.sh tests/lib.sh
tests/run.sh tests/stub-claude.sh`, and the fixture's own header asks for this. Two earlier commits did the same
(d8db8d3, 7acd80c).

## Failure modes
- **K-3 and FB-1 change what a run refuses:**
  - K-3 narrows two readings that fail closed today, and each narrowing has a case on both sides;
  - FB-1 only tightens. Its cost: every overlay written by 0.6.0 must be written and approved again (MIGRATION, via
    release-0-6-1).
- **K-5 tightens:** a repo with a stale companion now fails health, and `kit-install.sh` doesn't refuse on a
  pre-commit FAIL, only on an adapter FAIL. The fix is the step health prints.
- **FB-3 refuses init where 0.6.0 silently started:** the message gives both ways out.
- **R2-3 widens the end-of-hook reading,** which only adds FAILs.

## Security and privacy
Nothing here reads a secret or a real `.env`. Every test runs on scratch repos under `tests/lib.sh`'s `HOME`, on both
mocks; K-4's tests use scratch `GIT_CONFIG_GLOBAL` and `GIT_CONFIG_SYSTEM` files, never the user's.

## Your steps
None in production. There are two of yours:
- **Before the run:** the locked edits, as steps in the hand-off.
- **After release-0-6-1 syncs into a kit:** `hawthorne overlay` and `approve` again (release-0-6-1's MIGRATION section
  says so).

## Formal model
None. Nothing here adds state or a workflow. K-3's quote scanner is a parser: its property is that every refusal on a
0.6.0 line still refuses, apart from the named narrowings, and it's covered by the both-sides cases.
