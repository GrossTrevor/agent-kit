# core-pipeline-places: S5 guard review of T11 (D-10 A), with the Codex second opinion

Branch `ship/core-0-4-0-s5-core-pipeline-places` (ea0a853) against `main` (0fc8911). Scope: T11, which fixes S4 round 2's
findings (R27-R31, plan.md "### T11").

**Verdict: approve.** Under campaign D-13 A, only a finding that fails open against main gets a fix. None of the four
below does. `main` now holds S4's specs-ignored code. I ran every repro on this branch's core and on a scratch copy of
main's core (`git archive main`, from `.agent/tmp/review-s5-t11/extract-main.sh`). In each finding, main is as open or
more open. So all four are 0.5.0 known limits. `release-notes.md` "Known limits" should list them, and finding 3 says
its current finding-5 sentence needs a fix. No finding needs a user decision: D-13 A already settles what happens to
them, so this file has no decision brief.

Repros (untracked, written with the file tools). Each one takes an optional core dir, for example
`/tmp/claude-1000/review-s5-t11/core-main` for main:
- `.agent/tmp/review-s5-t11/repro-specs-walk.sh`: 21 layouts (links, loops, `.git`, the repo top, odd names, tracked
  files, a missing dir, a worktree)
- `.agent/tmp/review-s5-t11/repro-specs-names.sh`: newline names and the literal check
- `.agent/tmp/review-s5-t11/repro-init-odd.sh`: init's step with odd names

Each prints `REPRO <x>: CONFIRMED` / `OVER <x>: CONFIRMED`, or `not reproduced`.

## Findings (all low; none fails open against main)

1. **A chain of links: the link in the middle gets no line** (R27 mismatch). Location: `lib/common.sh:179-182`.
   - **Fails open vs main:** no. Main is worse: the spec files themselves stay visible.
   - **What happens:** `realpath -m` resolves a link's whole target at once, so a link that the target passes through
     is never printed. Example: `docs/specs -> ../bridge`, `bridge -> private/specs`. specs-ignored prints only
     `/docs/specs` and `/private/specs/`. After the step it exits 0, and `git status` shows `?? bridge`. The spec
     files stay hidden; only the middle link is visible, and the clean-tree checks catch it. The same happens with
     `SPECS_DIR=entry/../specs`, `entry -> bridge`, `bridge -> real/child`.
   - **Repro:** `repro-specs-walk.sh` CH1 and CH2. Both are CONFIRMED on the branch. On main both are CONFIRMED, and
     `?? private/specs/demo/requirements.md` and `?? real/specs/...` are visible too.
   - **Fix:** when a component is a link, push its `readlink` target's components onto the walk, with a hop limit of
     40 that returns 1. Every link on the way, inside the top, then gets its own line.
   - **Source:** codex (`codex review` P2 and `codex exec`), confirmed by claude.

2. **A newline in a link target's directory name** splits the printed line, or `$(realpath)` drops it. Location:
   `lib/common.sh:182` and `:186-188`.
   - **Fails open vs main:** no. Main gives the same result in all three cases.
   - **What happens, with `docs/specs -> "../x<newline>/specs"`:** the walk prints `/docs/specs`, `/x` and `/specs/`.
     After the step, specs-ignored exits 0, while `git status` shows `?? "x\n/specs/demo/requirements.md"`.
   - **The second form, with `docs/specs -> "../x<newline>"`:** `$(realpath)` strips the trailing newline, so the line
     is `/x/`. The same thing then happens, also with `SPECS_DIR=docs/specs/inner`. Spec files are visible while it
     exits 0, but only through a directory name that holds a newline.
   - **Repro:** `repro-specs-walk.sh` NL, and `repro-specs-names.sh` NL2 and NL3. All are CONFIRMED on the branch and
     on main.
   - **Fix:** keep trailing newlines with `cur=$(realpath -m -- "$next"; printf x); cur=${cur%$'\n'x}`. Then return 1
     when `cur`, or any line, holds a newline (or any control character).
   - **Source:** claude.

3. **`*` or `?` in SPECS_DIR's name passes, and hides sibling paths too.** Location: `lib/common.sh:181`, `:186`, and
   `release-notes.md:29`.
   - **Fails open vs main:** no. This isn't a fail-open of the specs check: it over-ignores. Main does the same.
   - **What happens:** the printed line is a raw glob, such as `/docs/sp?cs/` or `/notes*/`. After the step
     specs-ignored exits 0 and the specs are hidden. But git also stops showing new files in `docs/spacs/` or
     `notes-src/`, and nothing reports it.
   - **The release note is wrong for these two characters.** The Known limits entry for finding 5 says a glob
     character "stays not ignored" and fails closed. That holds for `[` and `\` (repro-specs-names.sh BL, and
     repro-specs-walk.sh BS: exit 1 after the step). It doesn't hold for `*` and `?`.
   - **Repro:** `repro-specs-walk.sh` QM and STAR. `OVER` is CONFIRMED on the branch and on main.
     `repro-specs-names.sh` QL shows that check-ignore itself reads `?` literally (exit 1), so R29 holds.
   - **Fix:** escape `\ * ? [` in each printed line, which is round 2's suggested fix for finding 5. For 0.5.0, at
     least rewrite the Known limits sentence: `[` and `\` fail closed; `*` and `?` pass and also ignore every sibling
     path the glob matches.
   - **Source:** claude.

4. **A SPECS_DIR that exists as a regular file.** Location: `lib/common.sh:205`.
   - **Fails open vs main:** no. Main gives the same result.
   - **What happens:** `-d` is false, so the slash stays. `check-ignore ./docs/specs/` matches `/docs/specs/`, and
     specs-ignored exits 0 while `git status` shows `?? docs/specs`. No spec file can be written there, and the
     clean-tree checks catch the file.
   - **Repro:** `repro-specs-walk.sh` FILE. CONFIRMED on the branch and on main.
   - **Fix:** in `kc_specs_ignored`, return 1 when the end path exists and isn't a directory.
   - **Source:** claude.

## Checked and dropped (no repro, or it holds)

- **Point 1, the other layouts in `repro-specs-walk.sh` and `repro-specs-names.sh`:**
  - Symlink loops (LOOP, LOOP2) exit 1 with `?`, which fails closed.
  - A link into `.git` (GITDIR) leaves git status clean after the step.
  - A link to the repo top (TOP) exits 1 with `?`. Main exits 0 here, so the branch is stricter.
  - A backslash (BS) and `[` (BL) fail closed.
  - `:`-magic is read literally: `:!specs` (CB), `:(top)specs` (CT) and round 2's `:specs`. Main fails open on CT:
    exit 0 while `?? :(top)specs/...` is visible. The branch fixes it.
  - A leading `!` (BANG) and a leading `-` (DASH) work.
  - A re-including `docs/.gitignore` (NEGUP) is consistent: exit 1.
  - Tracked spec files (TRK1, TRK2) exit 1. Main exits 0 on TRK2, so the branch fixes that too.
  - A missing SPECS_DIR that is created later (MISS) stays hidden.
  - A linked worktree (WTL) exits 1. specs-ignored checks the main checkout's SPECS_DIR by design (`kc_main`).
  - A submodule is finding 5's known limit, which T11's test covers.
- **Point 2 (sourcing):**
  - The `lib/common.sh` diff changes only the bodies of `kc_specs_exclude` and `kc_specs_ignored`, so nothing new runs
    on source.
  - No hook calls either function. `grep` finds callers only in `bin/kit-info` and `lib/hawthorne/run.sh`.
  - The forks, one `realpath` per link and one `git check-ignore` per line, are off every hook path.
- **Point 3 (init's step):** checked with `repro-init-odd.sh`, on these names:
  - a repo path with a space, `%`, `'` and a backtick;
  - a link target with `$`, `'`, `%`, a space and a backtick;
  - a repo path starting with `-` and a `%d%%` target.

  In each case init exits 2 and `steps_lint` passes. The block is one line: `printf '%s\n'` with each line as its own
  `%q` argument, then `>>` and the `%q` exclude file. Running it appends exactly the printed lines. The `%` and the
  leading `-` are safe, because every line is an argument starting with `/`. A target with a backslash still stops
  init after the step (finding 5, fails closed). A newline in a line is split before quoting, which is finding 2.
- **Point 4 (`SPECS_TRACKED=yes`):**
  - Renders stay as they were. The last `agent-verify full` (04:48, after HEAD's 04:35 commit) passed all 174 files,
    including the five that check `tests/fixtures/render-0.4.0.sha256`.
  - I re-ran `test-pipeline-places-review-s4-r2.sh` (243/243) and the locked `test-pipeline-places-review-r1.sh`
    (215/215).
  - `hw_specs_unignored` returns before any git call under `yes`.
  - `kit-info specs-ignored` reads whatever SPECS_TRACKED says, as ADAPTER.md documents, so on D's layout it now prints
    two lines under `yes` too. That is R27's intended change to the verb, not a render.
- **Point 5 (R30's sentence):**
  - A fresh task: HEAD is `test(<task>)`.
  - A task whose tests are already committed: they are committed at HEAD.
  - A resumed task: either HEAD is `test(<task>)`, or a `feat` commit with the tests at HEAD. In both cases it passes.
  - A resumed task with uncommitted work fails the empty `git status --porcelain` check, which fails closed.
  - No layout lets an uncommitted test file through.
- **Change report:**
  - `ADAPTER.md` (an adapter risk path) is in T11's owns list (plan.md, "ADAPTER.md: the kit-info specs-ignored
    paragraph").
  - The "untested: file" lines for `bin/kit-info`, `lib/common.sh`, `lib/hawthorne/run.sh` and the new test come from
    agent-verify's file-to-test heuristic. `tests/test-pipeline-places-review-s4-r2.sh` exercises all three files and
    passes (243/243).
  - There are no dependency changes and no deleted tests.

## Codex second opinion

- `codex review --base main`: one finding, P2, "check symlinks reached through other symlink targets". Kept as
  finding 1.
- `codex exec` (REVIEW.md priorities, the specs-ignored focus): the same finding, with the `docs/specs -> ../bridge`
  layout. Kept as finding 1.
- Codex reported nothing else.
