# core-enable-personal: design

Code cited is main at `0fc8911`. S5 and S6 don't touch `tools/kit-enable.sh`; S5 changes `bin/kit-info` (health) and
S6 adds a derived name there, so re-read the line numbers at planning.

## 1. The core's files (R1, R2)
In `tools/kit-enable.sh`'s `ENABLE_FILES` loop (`:83-91`), with `ENABLE_CORE_FILES=off`, skip an item whose template
is `$CORE_HOME/templates/repo/AGENTS.md` or `$CORE_HOME/templates/repo/CLAUDE.md` (after `@CORE@` is expanded), before
`tpl_of` records it. A kit item for the same destination then stands alone. The `@AGENTS.md` note (`:118-120`) is
skipped with `off`.

## 2. The hook (R5-R7)
Rendered once, as today (`:108-111`). The per-repo block (`:148-161`) becomes:
```text
hookspath:  as today
gitdir:
  hooks = git -C <repo> rev-parse --path-format=absolute --git-path hooks
  hp    = git -C <repo> config --get core.hooksPath
  if hp empty and no <hooks>/pre-commit (file or link):
      write <hooks>/pre-commit (755); created "<repo>: <hooks>/pre-commit (in the git directory)"
  else:
      if <hooks>/<KIT_NAME>-pre-commit exists and differs from the rendered hook: refuse (exit 1, nothing written)
      write <hooks>/<KIT_NAME>-pre-commit (755)
      step: add to <hp>/pre-commit, or <hooks>/pre-commit:
            "<hooks>/<KIT_NAME>-pre-commit" || exit 1
```
- The existing "every check before the first write" rule holds: the `<KIT_NAME>-pre-commit` refusal comes in the check
  phase, so a refusal leaves everything as it was.
- Nothing in `gitdir` runs `git config` with a value, and nothing writes under the worktree.
- The step goes in the report as a numbered, copy-ready step (`lib/steps.sh`), after the created and kept lists.

## 3. Staging (R9)
Before `git add -- "${to_stage[@]}"` (`:173-175`): drop each path `git -C <root> check-ignore -q --no-index -- <path>`
says is ignored, and list it under "created (not staged: ignored)". With the defaults nothing is ignored, so the
staged list and the report lines are as today.

## 4. Health (R1, R3, R5, R8)
- `cmd_health` checks the three values (`on|off`, a relative path without `..`, `hookspath|gitdir`).
- `health_precommit` (new), only with `gitdir`, for each repo (`kc_repos`): the effective hook is
  `<core.hooksPath>/pre-commit` (relative to the repo's worktree) or `<git-path hooks>/pre-commit`. PASS when it is
  byte-identical to the rendered core hook, or holds R6's line as a whole line (`grep -qxF`). FAIL otherwise, naming
  the repo and printing R6's step.

## 5. The notes file (R3, R4, R11)
- `KA_KEYS`: `"PROJECT_NOTES_FILE|s|AGENTS.md|the file /onboard writes project facts into, relative to the root"`.
- `is_derived` / `render_value`: `NOTES_IN_AGENTS) [[ "$(ka_get PROJECT_NOTES_FILE)" != AGENTS.md ]] || echo yes`.
- `skills/onboard/SKILL.md`: the description line, "## 2. Write AGENTS.md", its first sentence and the "Never" list
  line name `{{PROJECT_NOTES_FILE}}`; the `@AGENTS.md` line becomes `{{?NOTES_IN_AGENTS}}`. The planner lists each line.
- `skills/spec/SKILL.md:51` and `agents/implementer.md:10`: `{{PROJECT_NOTES_FILE}}`.
- With the default, `{{PROJECT_NOTES_FILE}}` renders `AGENTS.md` and `{{?NOTES_IN_AGENTS}}` keeps the line, so every
  render is byte-identical (R4). The locked forward-only checks (`tests/test-pipeline.sh:87-92`,
  `test-pipeline-ship.sh:399-408`, `test-pipeline-agents.sh:390-399`) refuse both names until brief 1's edit.

## 6. Interface (R10)
- `KA_KEYS`: `"ENABLE_CORE_FILES|s|on|off: kit-enable skips the core's AGENTS.md and CLAUDE.md"`,
  `"ENABLE_PRECOMMIT|s|hookspath|gitdir: the pre-commit hook goes in the git directory, and git config isn't changed"`,
  and `PROJECT_NOTES_FILE` above.

## Authorization: who may do what
- The user runs enable. A kit only chooses a mode; it can't make enable overwrite or delete anything.
- `gitdir` never weakens the secret and `.env` guard: it is installed, or health FAILs until it is wired in (F-5).

## State machine
None.

## Failure modes
| failure | effect |
|---|---|
| an existing hook in `gitdir` | left as it was; the core's hook beside it; a step; health FAILs until the line is added |
| `core.hooksPath` set in `gitdir` | the same: the hook in the git directory, the step names the hooksPath hook |
| a different `<KIT_NAME>-pre-commit` already there | refused before any write |
| `ENABLE_CORE_FILES=off` and no kit item writes the marker | refused, as today with no marker item |
| a created path git ignores | written, not staged, listed |

## Security and privacy
- C-13 touches enable and the pre-commit guard: its review gets one more round (campaign S7).
- The hook in the git directory isn't versioned or shared: that's the point, and ADAPTER.md says so.

## Formal model
Not needed.
