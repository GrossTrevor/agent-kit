# core-0-9-0-fixes: plan

Stage S8 of the campaign core-0-9-0: the small fixes (B-137, B-139, B-51, B-57, B-67, B-73, B-229; B-124 went back to the
backlog, D-1 A). One spec, one stage branch from main, seven tasks, run as one Hawthorne night (10 hours), one
foreground task at a time. Inputs: requirements.md (R1-R27, M1, M2), design.md, tasks.md (T1-T7), decisions.md (D-1 A,
D-2 A), campaign.md (S8's exit criteria, Scope limits, Delegation). Line numbers are main's at `b98758f` (S1 to S7
merged).

## Open questions

None. The recount raised two choices, filed and decided by the user at the 2026-12-23 check-in:
- D-3 A: R4's sentence goes in both rows, as approved, which is one more locked line (Needs attention 2).
- D-4 A: one night, with the cut rules below (Needs attention 9).

## Needs attention

1. **Locked edits: 7 files, 14 changed lines and 1 added comment line, all from T1** (listed below, with exact text).
   The recount ran every test file on `b98758f` (412, the whole `tests/run.sh`) on a scratch copy with stand-ins for
   T1 to T6. Then it ran the 34 files that read the second-opinion keys, the render sums, the fixtures or the repo's own
   `docs/specs/` again with the edits applied. T2 to T6 need no locked edit. From prep until T1 merges, **ten files
   are red on the stage branch**, as expected:
   `test-review-keys-0-8-0.sh` (20 assertions), `test-second-opinion-timeout-0-8-1.sh` (7),
   `test-hawthorne-second-opinion-0-8-0.sh` (1), `test-kit-info.sh` (3), `test-steps-docs.sh` (1, it runs
   `test-kit-info.sh`), and the render-sum readers `test-pipeline-isolation.sh`, `test-pipeline-specs-untracked.sh`,
   `test-pipeline-places-review-r1.sh`, `test-pipeline-places-review-s4-r2.sh` and `test-kit-info-render-stack.sh`
   (3 each). The lead reads exactly those as expected in any run before T1 merges, and nothing else. T1 goes first
   (S7's lesson), and every other task depends on it.
2. **R4 forces one extra locked line.** R4 asks both ADAPTER.md rows to carry the redirect sentence, and
   `tests/test-second-opinion-timeout-0-8-1.sh:253-254` pins both rows byte for byte. The ASK row (:254) moves anyway,
   because its default changes. The CMD row (:253) moves only because of the sentence. Writing the sentence once, in the
   ASK row and naming both keys, would leave :253 alone (tested: green). The plan takes R4 as approved. The brief
   (unfiled) offers the other wording.
3. **The lead's starting list needed three corrections, all tested:**
   - **The web mock's line is a locked edit too**, with its three render sums: `tests/mocks/web/kit/adapter.conf:82`
     sets `SECOND_OPINION_ASK_CMD` to 0.8.3's default, and `test-review-keys-0-8-0.sh:136-144` checks that the defaults
     (left out, and written out) render what the committed web adapter renders. Without the mock edit, six web
     assertions stay red after T1. With it, the web mock's reviewer, decide and formal-model sums move as well (six sum
     lines in all, not three).
   - `test-hawthorne-second-opinion-0-8-0.sh:183`, `test-review-keys-0-8-0.sh:43-44,126,132,214` and
     `test-second-opinion-timeout-0-8-1.sh:39,244-250` need no edit: they follow from `D_ASK` (:45 and :40), or set
     their own values.
   - **MIGRATION.md:143 is T1's, not only `## 0.8.3 to 0.9.0`:** `tests/test-migration.sh` checks that each "New adapter
     keys" row's default cell equals `KA_KEYS`' default, so the `SECOND_OPINION_ASK_CMD` (0.8.0) row's cell moves with
     the default. It isn't a locked file. tasks.md names only the 0.9.0 section, so T1's ownership is wider here.
4. **T1 writes ADAPTER.md's two rows byte for byte as given below,** because the locked edit copies them into the
   timeout test before the night. "Message wording" is the lead's under the Delegation, but not for these two lines.
5. **A trap design.md doesn't name (T2):** step 4 (`tools/kit-install.sh:262-269`) renders the core's rules into
   `INSTALL_HOME/rules/` after the swap. A manifest written right after the swap would leave those files out, so every
   later install would save them as local edits. That would break `test-install-pending-0-8-0.sh`'s exact pending
   listing and `test-install.sh`'s R29 (`:303, 348, 388`). The manifest is written after step 4, the last write under
   `INSTALL_HOME`. The recount's stand-in did that, and every installer test passed.
6. **design.md's manifest format is settled here (T2):** "installed.sha256's line format" is one space and an absolute
   path (`_ki_line_ok`, `lib/install/place.sh:24`), while design.md also says paths relative to `INSTALL_HOME`. The
   plan uses `sha256sum`'s format: `<64 hex>`, two spaces, the path relative to `INSTALL_HOME`, with a validator of its
   own. See Defaults taken.
7. **Not changed, as R25 says:** `skills/moab/SKILL.md:105` and `skills/hawthorne/SKILL.md:99` still list four journal
   kinds, so a lead doesn't learn about `follow-up` from its skill. That's a pinned-source edit (out of scope). T7 lists
   it under Known limits, and the check-in files it.
8. **No e2e task.** `kit-info slots e2e` gives the kit's Playwright slot, which covers UI journeys and HTTP endpoints.
   This spec changes an adapter default, the installer, a hook, shell libraries and jq views, and no user journey. The
   new tests drive the scripts by path on scratch copies of both mocks.
9. **Time** (an estimate from S7's 6.5 hours for four M tasks and four rounds, and S5's and S6's nights). Six code tasks
   at 20 to 70 minutes each, with the property and guard tests dominating, come to about 5 hours. T7 takes about 30
   minutes. Three or four review rounds at 30 to 45 minutes (T2 and T3 are +1 review) take 2.5 to 3 hours. The lead's
   `fast` and `full` runs take 1 to 2 hours. That's **about 8 to 10.5 hours, at the edge of the 10-hour night.** Cut
   rules for the lead:
   - Run `fast` after T1 (it closes the red window), after T3 and after T6, not after every merge.
   - Run `full` once per reviewed head.
   - Past hour 8 with no approve, end the night with T7's notes, the open findings and no unreviewed fix. A resume
     finishes it. The brief (unfiled) offers a two-stage split instead.
10. **`agent-verify fast` takes about 15 minutes here, and `full` longer.** Start each in the background and wait for
    its notification. Never run two at once, or beside another test run. Tasks run in worktrees, where `full` doesn't
    run. I didn't run `agent-verify paths` (the lead's brief); this is one package with no package graph.
11. **Tonight's `agent-verify`, `kit-status`, `hawthorne`, `moab` and guards on PATH are the installed 0.8.3.** It reads
    no pinned table, so B-51 is exercised by its tests only. No night task edits a locked file, so the plan has no
    `## Pinned locked edits` table.
12. **The review** goes at `.agent/review/ship/core-0-9-0-s8-core-0-9-0-fixes.md` (the stage branch's name), written to
    the main checkout's absolute path. T2 (installer) and T3 (guard) are +1 review, so the fix round is reviewed again
    before the merge. Budget four rounds.
13. **The exit criteria map to tasks** as follows:
    - "every core-0-9-0-fixes task is done, and `tests/run.sh` passes with shellcheck run": T1-T7, then the lead's
      `fast` (check that its shellcheck line isn't "NOT RUN").
    - "the default `SECOND_OPINION_ASK_CMD` runs at a workspace root that isn't a git repo and still matches `codex exec
      *`, with its MIGRATION.md line": T1's test.
    - "a second install after a local edit inside INSTALL_HOME keeps the edited copy and a diff under pending and lists
      it": T2's test.
    - "a pinned row bounded to recomputed sum lines lets the run change only those lines, with refusal cases for another
      line and another source": T3's test.
    - "no commit on the stage branch changes a locked test, a fixture, a render sum or a pinned source, unless the user
      made it": no task owns one. The user's one commit holds the edits below.
    - `release-notes.md`, and the review with the Codex second opinion, the fix round reviewed again: T7, then the lead.

## Locked tests (the recount, against every test file on `b98758f`)

**Method.** A scratch copy of `b98758f` (`git archive`, then `docs/specs/` added from the checkout, committed in a
scratch git) got stand-ins written to design.md:
- T1: the new default; both ADAPTER.md rows as below; MIGRATION.md:143 and a paragraph under `## 0.8.3 to 0.9.0`.
- T2: the compare before the swap, the manifest after step 4, and the "Replaced (local edits saved):" section.
- T3: `pp_pinned_bound` and the guard's bounded compare after `pp_pinned_ok`.
- T4: the `follow-up` kind, and close's filing with `.closed_items`.
- T5: `ks`, the cached backlog map and the next action.
- T6: the reordered `case`.

**Result:**
- The whole `tests/run.sh` (412 files): 398 pass. The 14 failures are the ten T1 files above, `test-migration.sh`
  (MIGRATION.md:143, T1's), two that need the repo's `docs/specs/` (absent from `git archive`; both pass with it), and
  shellcheck on the stand-in's own style.
- With the edits below applied, the 34 files that read the second-opinion keys, sums, fixtures or `docs/specs/` all
  pass. That covers the ten above, `test-migration.sh`, `test-backlog-seed.sh` (which runs T5's `--check` on the real
  backlog), `test-release-files.sh` and every `test-pipeline*.sh` and `test-kit-info*.sh` that reads the specs.
- On a copy of `b98758f` with the edits and no stand-in, exactly the ten files above are red, with the counts given.
- The ASK-row-only variant (Needs attention 2) passes `test-second-opinion-timeout-0-8-1.sh` and
  `test-lean-keys-0-8-0.sh`.

| file:line | what it pins | task | locked edit needed |
|---|---|---|---|
| `tests/fixtures/kit-info-defaults.tsv:111`, `kit-info-full.tsv:111` | `kit-info`'s default for `SECOND_OPINION_ASK_CMD` (`test-kit-info.sh`, and `test-steps-docs.sh` through it) | T1 | **yes**: edits 3, 4 |
| `tests/fixtures/render-0.4.0.sha256:22,25,26,36,39,40` | the reviewer, decide and formal-model renders on both mocks (five `test-pipeline*`/render-stack readers) | T1 | **yes**: edit 2 |
| `tests/mocks/web/kit/adapter.conf:82` | the web mock's own value, which `test-review-keys-0-8-0.sh:136-144` expects to render as the defaults do | T1 | **yes**: edit 1 |
| `test-review-keys-0-8-0.sh:45` (`D_ASK`, used at :120, 126, 132, 141, 183, 185, 287, 343, 358-360) | the default text in the renders | T1 | **yes**: edit 5 |
| `test-second-opinion-timeout-0-8-1.sh:40, 253, 254` | the default; ADAPTER.md's two rows byte for byte | T1 | **yes**: edit 6 (:253 only because R4 names both rows) |
| `test-hawthorne-second-opinion-0-8-0.sh:200` | `kit-info get`'s default on the workspace mock | T1 | **yes**: edit 7 |
| `test-hawthorne-second-opinion-0-8-0.sh:183`, the rest of the dry-run cases | kits that set their own values; the dry run's refused rows | T1 | no: the new default isn't refused (R3), as on 0.8.3 |
| `test-lean-keys-0-8-0.sh:218-219` | ADAPTER.md's and MIGRATION.md's `SECOND_OPINION_CMD` rows hold `<repo>` and the workspace example | T1 | no, while the CMD row keeps that text |
| `test-migration.sh` | each "New adapter keys" default cell equals `KA_KEYS` | T1 | no: MIGRATION.md isn't locked; T1 moves :143 |
| `test-install.sh:109-113` | the summary's five headings, in order, matched as `^(Installed|Kept|Pruned|Skipped hooks|Warnings)` | T2 | no, while the new heading starts with none of those words ("Replaced …") |
| `test-install.sh:295-303, 342-348, 382-388` (R29) | a second run with nothing changed leaves every file under HOME byte-identical | T2 | no, while the manifest is deterministic (sorted under C, no time in it) |
| `test-install-pending-0-8-0.sh:108-126, 268-270` | pending holds exactly the kept files; exactly one warning naming diff when diff is missing | T2 | no, while the manifest covers step 4's rules and a missing diff stays one warning |
| `test-install-check.sh:355-376, 378-398` | a second install replaces INSTALL_HOME (a stale file gone); nothing left in TMPDIR; INSTALL_HOME's siblings; a copy that fails keeps the old install | T2 | no: the saved copy goes to pending, scratch files under `$SCRATCH` |
| `test-install-review-r2-0-8-0.sh:165-177`, `-r3-0-8-0.sh:258-268` | nothing named `pending*` under `~/.config/<KIT_NAME>` with a group or other bit; no `pending.new.*`/`.old.*` left | T2 | no, while the manifest's temp file isn't named `pending*` |
| `test-install-check.sh:138-151` | `--help` prints the header comment | T2 | no: the header may change (it's printed, not pinned) |
| `test-kit-hooks-health.sh:52-76` (R39, R41) | no `$(ka_get`, `< <(ka_get` or piped `ka_get` in the hooks, `lib/kit-common.sh` and `lib/kit-rules.sh`; `ka_call` only for three functions | T3 | no, a constraint for the guard |
| `test-plan-pins*.sh`, `test-kit-guard-tests*.sh`, `test-hawthorne-pinned-run*.sh` | `pp_table`, `pp_pinned_ok` and the guard on whole-file rows | T3 | no: no locked case writes a `change` cell starting `sum lines:` |
| `test-moab-flags-0-9-0.sh:334-337`, `test-moab-why-file-0-8-1.sh:241-250` | `moab --help` is 23 lines, line 24 starts `# Exit: ` | T4 | no, while `bin/moab:21` changes in place |
| `test-moab.sh:275, 297-304` | a run may add a journal entry; close writes the report and proposes the lesson | T4 | no, with no follow-up in its journal |
| `test-status-backlog-r2-fixes.sh:78-82`, `-r3-fixes.sh:46-67` | an entry whose first line is a status line is one problem; an empty kind beside a bad status is two | T5 | no, while `ks` means "the first line is a status line" (design.md) |
| `test-backlog-seed.sh` | `kit-status --check` on the real backlog | T5 | no (passes with the stand-in) |
| `test-review-r1-0-9-0-report.sh:57-60`, `test-review-r2-0-9-0-report.sh:49-56`, `test-review-units.sh:253-282` | exit 3 is `undefined`; a lost file on exit 0 is `bad` with nothing on stderr | T6 | no |
| every other test file on `b98758f` | — | T1-T6 | no: green with the stand-ins in the whole-suite run |

## Locked edits needed (the user's, on the S8 stage branch, before `moab prep`)

All are T1's. Apply them in one commit on `ship/core-0-9-0-s8-core-0-9-0-fixes`, cut from main, then switch back to
main (S6's and S7's pattern). Each "from" text occurs exactly once on `b98758f`. A Python script that applies all of
them, refusing unless each old text occurs once, is in the planner's scratch directory
(`s8-locked-edits.py`, named in the planner's report; the lead copies it into `.agent/actions/`). Tested: on a copy with T1's stand-in, every
file below passes. On `b98758f` without T1, the ten files of Needs attention 1 are red.

1. `tests/mocks/web/kit/adapter.conf:82`, from:
   ```
   SECOND_OPINION_ASK_CMD=codex exec "<prompt>"
   ```
   to:
   ```
   SECOND_OPINION_ASK_CMD=codex exec --skip-git-repo-check "<prompt>"
   ```
2. `tests/fixtures/render-0.4.0.sha256`: a new comment line after :19 (`# core-0-9-0-notify (FB-5) …`):
   ```
   # core-0-9-0-fixes (B-137, D-1 A) changed the default SECOND_OPINION_ASK_CMD and the web mock's value with it, so the reviewer, decide and formal-model sums are updated on both mocks (the user's).
   ```
   and six sums (line numbers before the comment is added; each line keeps its two spaces and name):

   | line | name | from | to |
   |---|---|---|---|
   | 22 | `web/agents/reviewer.md` | `f6e904ec158a6928bf57427c628b95ddf54c3fb7da33957982a9229acb441205` | `4465f8c369faa9d3cf3a164fd35321bfa1ce48db61399f9d649b7ab5198b389f` |
   | 25 | `web/skills/decide/SKILL.md` | `efbef469444c560f01f008cd80ce8f74b1bd32ff9e900bcf4841885c31e97108` | `bbaeafa10eaa50e298ea6b69e46a213b5d58c5df82c7e6ae43146ccb5b70ff89` |
   | 26 | `web/skills/formal-model/SKILL.md` | `3c2da109eb9b8558c49be6cc6a0b9e1918201c014d05f9751097d1b7b3115fcf` | `3005d99fb80b188c7486b3fd888b2b2f0fc45d28c3fce25f5e58270e17f48c66` |
   | 36 | `workspace/agents/reviewer.md` | `258694030268198b9aa2a0418e309bda18ed8dc54bab387ada6bb408b0f14f9d` | `777664d167af1719e6b23c7458f790964a6dc4b2730628cc8b4ccc1c26634272` |
   | 39 | `workspace/skills/decide/SKILL.md` | `45377c2b5d0ba11c4beab2ae983fc8f81ed725924939a706e2ebc1c4451c3850` | `e55312f4fbdf15fbce03ef53139822938866644f2e89de4dd0568cb9e684082a` |
   | 40 | `workspace/skills/formal-model/SKILL.md` | `481705aa69048d455eb135cb44b57745dca8f84c7f33232e3aca709438b3326f` | `d066061c53fd11859fa7f64f295202b66c06eafb611dff4a069310ee5868f070` |

   The new sums are what `SHOW_SUMS=1 bash tests/test-pipeline-isolation.sh` printed with edit 1 and the new default.
   They depend only on the default's exact text, `codex exec --skip-git-repo-check "<prompt>"`, not on how T1 is
   written.
3. `tests/fixtures/kit-info-defaults.tsv:111`, from `SECOND_OPINION_ASK_CMD<TAB>codex exec "<prompt>"` to
   `SECOND_OPINION_ASK_CMD<TAB>codex exec --skip-git-repo-check "<prompt>"` (`<TAB>` is the file's one tab).
4. `tests/fixtures/kit-info-full.tsv:111`: the same edit.
5. `tests/test-review-keys-0-8-0.sh:45`, from `D_ASK='codex exec "<prompt>"'` to
   `D_ASK='codex exec --skip-git-repo-check "<prompt>"'`. (The header comment at :12 describes 0.8.0's R2 and stays.)
6. `tests/test-second-opinion-timeout-0-8-1.sh`:
   - :40, the same edit as 5.
   - :254, the `SECOND_OPINION_ASK_CMD` row: from ADAPTER.md:368 as it is on `b98758f` to T1's ASK row, given in full
     under T1 below.
   - :253, the `SECOND_OPINION_CMD` row: from ADAPTER.md:367 as it is on `b98758f` to T1's CMD row under T1 below (the
     old row with one sentence inserted before "`kit-info health` FAILs any other `<placeholder>` |"). Only under R4 as
     written; with the ASK-row-only wording (the brief's B), :253 stays.
7. `tests/test-hawthorne-second-opinion-0-8-0.sh:200`, the last argument of the `eq`, from `'codex exec "<prompt>"'` to
   `'codex exec --skip-git-repo-check "<prompt>"'`.

Then, on the stage branch, run `test-pipeline-isolation.sh`, `test-kit-info.sh` and `test-review-keys-0-8-0.sh` (each
red only in the assertions named in Needs attention 1). Run `test-clean.sh` too, which must pass.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as S1 to S7 did. So T1, T4 and T5 are M, where tasks.md says S: each one's code is under 60
  lines, and its test 120 to 250.
- *Order and deps:* T1, then T2 to T6 in tasks.md's order, each depending on T1 only, then T7 depending on all six.
  Hawthorne takes the first ready task in order, so a parked task among T2 to T6 doesn't block the others. A parked T1
  holds them all, because the stage can't pass while the ten files are red.
- *T1, the default:* `lib/adapter.sh:127` reads `"SECOND_OPINION_ASK_CMD|s|codex exec --skip-git-repo-check
  \"<prompt>\"|…"`. The description text after the third `|` is unchanged. `SECOND_OPINION_CMD` (:126) is unchanged
  (R2).
- *T1, ADAPTER.md's rows*, byte for byte (the locked edit copies them):
  - :368 (ASK):
    ```
    | `SECOND_OPINION_ASK_CMD` | `codex exec --skip-git-repo-check "<prompt>"` | a second opinion that takes a prompt: the reviewer's REVIEW.md run and uncommitted changes, /decide's close calls and /formal-model's invariant audit. Placeholders `<prompt>` (required), `<base>` and `<repo>`; settings as for `SECOND_OPINION_CMD`. `--skip-git-repo-check` (0.9.0) lets it run at a multi-repo workspace's root, which isn't a git repo. Keep the value one bare command: a redirect, pipe or prefix in it takes it out of a `sandbox.excludedCommands` pattern like `codex exec *`. Empty: none of the three asks for one |
    ```
  - :367 (CMD): today's row with this sentence inserted before "`` `kit-info health` FAILs any other `<placeholder>` |``":
    ```
    Keep the value one bare command: a redirect, pipe or prefix in it takes it out of a `sandbox.excludedCommands` pattern like `codex review *`. 
    ```
    (the sentence, then one space, then the row's last sentence).
- *T1, MIGRATION.md:* at :143, the default cell becomes `` `codex exec --skip-git-repo-check "<prompt>"` ``. At the top
  of `## 0.8.3 to 0.9.0` (:876) goes one paragraph that says three things:
  - The default `SECOND_OPINION_ASK_CMD` is now `codex exec --skip-git-repo-check "<prompt>"`, so /decide,
    /formal-model and the reviewer's prompt run work at a multi-repo workspace's root.
  - A kit that sets its own value is unaffected. A workspace kit whose own value runs `codex exec` adds the flag.
  - B-124's stdin fix isn't in 0.9.0: a redirect in the value would take it out of the sandbox exclusion (D-1 A).

  The 0.8.0 section's prose (:671-672) is history and stays.
- *T2, the manifest:* `~/.config/<KIT_NAME>/install-home.sha256`. Each line is `<64 hex>`, two spaces, then the path
  relative to `INSTALL_HOME`. The lines come from `find . \( -type f -o -type l \) -printf '%P\0'` under `LC_ALL=C`,
  sorted with `sort -z`, so the file is deterministic (R29). A symlink's line hashes the text `symlink:<its target>`
  (`readlink`), never the file it points at. A path holding a newline refuses the install (R9).
  - It's written after step 4's rules (`tools/kit-install.sh:269`), through a temp file in `~/.config/<KIT_NAME>/`
    named `.install-home.sha256.XXXXXX` (never `pending*`) and `mv`, with mode 600, as `installed.sha256` is made.
  - Reading it, a line that fails the validator is ignored and warned about, as `ki_prune` does. A manifest that isn't
    a readable regular file refuses before any write, beside the existing `_ki_man_ok` check (`:183`).
- *T2, the compare* runs between the copy into the staging directory (`:210`) and the move aside (`:211`), only when
  `INSTALL_HOME` exists and the manifest does:
  - For each regular file or symlink under the old `INSTALL_HOME` whose hash differs from its line, or that has none,
    it copies the file (`cp -P`, so a link stays a link) to `$SCRATCH/pending/install-home/<rel>`.
  - Where the staged copy has a regular file at `<rel>`, it also writes `<rel>.diff` (`diff -u old staged`; exit 1 is
    normal).
  - Any other failure ends the install with `ki_die` before the swap. The cleanup trap removes the staging directory, so
    `INSTALL_HOME` is unchanged (R9).
  - A file listed in the manifest but missing from the old copy is ignored (the user deleted it).
  - The existing pending swap (`:377-406`) carries `install-home/` into `~/.config/<KIT_NAME>/pending/`, with its modes.
    The rendered `rules/*.md` have no staged counterpart, so an edited one gets its copy and no diff.
- *T2, the summary:* a sixth section, `Replaced (local edits saved):`, printed right after `Kept …`, with `none` when
  empty. Each item is `~/<path under INSTALL_HOME>: replaced; your copy and a diff: ~/.config/<KIT_NAME>/pending/install-home/<rel>`
  and `.diff`, or `your copy:` alone when there's no diff. When R8 applies (INSTALL_HOME exists, no manifest), the
  section's one item is `Couldn't check INSTALL_HOME for local edits: no record of the last install`. That item isn't
  a warning, so the Warnings counts stay as they are. A missing `diff` reuses `pend_keep`'s one warning ("diff isn't on
  PATH"), never a second one.
- *T2, code layout:* the helpers go in a new `lib/install/home.sh` (prefixed `ki_home_`), sourced by
  `tools/kit-install.sh` beside the others. `lib/install/common.sh` is untouched: `test-install-common.sh` pins that
  sourcing it defines functions only. The installer's header comment (`:10-25`) gains one sentence on the new
  manifest and section.
- *T3, the table:* `pp_table` treats a `change` cell starting `sum lines:` as a bounded row. It splits the rest on
  commas, trims each entry, and refuses an empty list or entry, or one that is absolute, holds `..`, a glob character
  or a control character. The message is `plan.md ## Pinned locked edits: <why> in the row: <row>`, like the others.
  Any other `change` text is as in S3.
- *T3, `pp_pinned_bound <file>`* is new, after `pp_pinned_ok`, which stays byte-identical.
  - It resolves `pinned.json` exactly as `pp_pinned_ok` does, with the same checks and 1 MiB cap.
  - It prints one source per line for every row whose `file` equals the argument and whose `change` starts with
    `sum lines:`. When no such row exists it prints nothing and returns 0. On any read failure it returns 1.
  - When a whole-file row and a bounded row name the same file, the bounded row wins (R15).
- *T3, the guard* (`hooks/kit-guard-tests.sh:89`): after `pp_pinned_ok` passes, it calls `pp_pinned_bound "$pin"`.
  - Status 1 refuses (fail-closed). An empty list exits 0, as today.
  - Otherwise it builds the file the edit would leave. Write uses `.tool_input.content`. Edit uses the file on disk with
    the first `old_string` (or every one with `replace_all`) replaced, in jq with `index` and string slicing, never a
    regex. MultiEdit applies each edit in turn.
  - An empty or missing `old_string`, one not found, a payload jq can't read, or any input over 1 MiB (the file, the
    payload's content, or the base) refuses with a message.
  - It compares the result with `git show <base>:<rel>`. `<base>` is the run's base ref: the guard's `base_ref` value
    saved before the implementer's `base=HEAD` override at `:72-76`, never HEAD. The two need the same line count and
    the same final newline (or the same lack of one). Each differing pair must be two lines matching
    `^[0-9a-f]{64}  (.+)$` whose names are equal and equal one of the row's sources, or end in `/` and that source.
    The first other line refuses, named in the message.
  - Content is captured with a sentinel (`$(…; printf x)`, then the `x` stripped), so trailing newlines survive. No
    temp file is used, and no `$(ka_get`.
- *T4:*
  - `bin/moab:21` and `lib/moab/campaign.sh:226` list `decision|lesson|dead-end|quirk|follow-up`, in place, so the help
    stays 23 lines. The error at `:228` becomes "a journal entry is a decision, lesson, dead-end, quirk or follow-up",
    and the journal's opening line at `:175` names follow-ups too.
  - `cmd_close` files before writing the report. For each `**follow-up:**` line (journal line `<n>`) not already in
    `.closed_items` in the state, it first looks for a backlog entry whose source is `campaign <C> journal line <n>
    (<stage>)` (`kit-status backlog list --status all --json`). If there's none, it runs `kit-status backlog add --kind
    follow-up --title <the text's first sentence, cut at 80 characters> --text-file <scratch file> --source "campaign
    <C> journal line <n> (<stage>)" --by moab`.
  - It records `.closed_items["<n>"] = "B-<m>"` with `mb_update` after each filing. So neither a second close nor a
    crash between the add and the record files an entry twice (R18), and `backlog add`'s duplicate-title refusal is
    never hit on a re-run.
  - A failure dies before the archive, naming the filed lines (with their B-ids) and the unfiled ones.
  - `final-report.md` gets `## Filed in the backlog` (one `- B-<m>: <title>` a line, or `None.`) before its last line.
  - The lessons proposal's greps are unchanged (R16, R19).
- *T5, `ks` and the backlog map:* `ks` is as design.md says: true when the entry's first line is a status line.
  `bl_public` drops it, and `bl_check`'s `:334` becomes `if $en.kind == "" and $en.ks then .`.
  - `view_json` builds the map `{"B-<n>": {status}}` once per `kit-status` process. It's cached in `$CTX` and passed
    with `--slurpfile` (never `--argjson`: 128 KiB), and is `{}` when the backlog is missing or `bl_parse` fails (R22).
  - A task's `(B-<n>)` is read from the end of its tasks.md text: the box text for a box task, or the matched items'
    text for a plan task (`tasks_md` or the id match `view.jq` already uses for ticks), with `goal` as the fallback.
- *T5, the line (R21):* ready tasks whose entry is `open` or starts `specced ` leave the start list.
  - When none is left, the action is `<slug>: N rows in the backlog` or `<slug>: N rows in the backlog; next: B-<n>
    specced in <spec>`, owner `agent`.
  - N counts every task not done whose row carries an open or specced `(B-<n>)`. `next` is the first such task, in the
    view's order, whose entry is specced, and `<spec>` is its status after `specced `.
  - When some are left, the action is today's `/<ship> <slug> (start …)` with only those.
- *T6:* the `case $rc` moves before the `cat`, removing the file on 3 (`undefined`) and on every status but 0 (`bad`),
  as B-229 gives. Nothing else in `steps_review_units` changes.
- *No formal model* (design.md).

## How the tasks run

- One package. A task's verify is its named test files, run with `bash` from the repo root, plus the whole shellcheck
  list. The lead runs `agent-verify fast` in the background after T1, T3 and T6 (Needs attention 9), and `full` once
  per reviewed head.
- **Order: T1 → T2 → T3 → T4 → T5 → T6 → T7, one at a time.** A task edits only what it owns. One that needs another
  file stops and reports it.
- Inside each id, tests come first. The test-writer commits only its new test file, `test(Tn): …`, red where the plan
  says so, after proving it green on a throwaway prototype of the change. The implementer runs `git merge --ff-only
  <the test-writer's branch>`, changes only what it owns, and commits `feat(Tn): …` (T7: `docs(T7): …`). Only the
  implementer's branch merges into the stage branch. Each agent commits before it reports. A wrong committed test is
  fixed in another new file, never edited (AGENTS.md, D-1, R45). Fix-round tests go in new files named
  `tests/test-fixes-review-r<N>-0-9-0.sh` (free on HEAD).
- **For every agent's brief** (tasks.md, S6's and S7's journals, AGENTS.md Traps):
  - Before a new test file's first commit, check four things. Mode 100755 (`git ls-files -s`). `shellcheck -x -S
    style <file>` clean from the repo root (0.11: SC2329, SC2154 for `printf -v` names). No run of twelve digits
    (write `touch -d @<epoch>`). No email outside `@example.(invalid|com|org)`, so `bash tests/test-clean.sh` passes.
    The test guard locks the file after that commit, and `tests/run.sh` fails on info notes too.
  - Prefix every new local and helper in a shared, sourced file (`ki_home_`, `pp__b_`, `bl_`, `mb_fu_`…), because
    shellcheck reads a sourced lib as part of each file that sources it, and SC2153 fires there. Run the whole
    `tests/run.sh` shellcheck list from the repo root, not only your own files:
    `{ ls bin/*; ls lib/*.sh lib/*/*.sh hooks/*.sh tests/*.sh tools/*.sh tests/mocks/*/kit/*.sh tests/mocks/*/bin/* 2>/dev/null; } | sort -u | xargs shellcheck -x -S style`
  - A loop over a here-string runs zero times when bash can't create its temp file. Put `|| fail` after `done`, with
    the body ending in status 0. Never `while …; done < <(cmd)` in the guard or the installer without an exit
    sentinel (AGENTS.md Traps).
  - Don't run `agent-verify`; the lead runs it after the merge. Call `code <name> <want>` with two arguments. Show each
    new check red on main (the test-writer names in its report which cases were red and which were green already).
    Edit only with the file tools. Write probes that name an env file or the user's Moab verbs to a file, never on a
    Bash line.
  - Every new test sources `tests/lib.sh`, sets `WORK=$(cd "$WORK" && pwd -P)` and `GIT_CEILING_DIRECTORIES="$WORK"`,
    and unsets the keys it tests plus `HAWTHORNE_RUN HAWTHORNE_APPROVED MOAB_NOW KIT_ADAPTER CORE_HOME GIT_DIR
    GIT_WORK_TREE`. It calls the core by path (`$CORE/bin/…`, `$CORE/lib/…`, `$CORE/hooks/…`,
    `$CORE/tools/kit-install.sh`) on copies of both mocks' kits under `$WORK`, and needs no git history (it runs in a
    kit's vendored `core/` too). It captures output before grepping, gives each refusal a passing nearest neighbour,
    and stays under about 3 minutes. The installer runs only under `tests/lib.sh`'s throwaway `HOME` with
    `tests/install-fixtures.sh`, never for real.
  - Every review round compares the head with main, not only with the last round.

## Tasks

### T1: The second-opinion ask default runs at a workspace root
- goal: the default `SECOND_OPINION_ASK_CMD` becomes `codex exec --skip-git-repo-check "<prompt>"`, with ADAPTER.md's
  rows and MIGRATION.md saying why, and every kit's own value kept
- requirements: R1, R2, R3, R4, R5 (R24's locked edits are the user's)
- size: M (code and docs ~12 lines; the test ~180)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-second-opinion-default-0-9-0.sh` (new)
  - implementer: `lib/adapter.sh` (:127, the default only); `ADAPTER.md` (:367-368, the two rows, exactly as Defaults
    taken gives them); `MIGRATION.md` (:143's default cell, and one paragraph at the top of `## 0.8.3 to 0.9.0`, :876)
- verify: `bash tests/test-second-opinion-default-0-9-0.sh && bash tests/test-second-opinion-timeout-0-8-1.sh && bash tests/test-review-keys-0-8-0.sh && bash tests/test-hawthorne-second-opinion-0-8-0.sh && bash tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-lean-keys-0-8-0.sh && bash tests/test-clean.sh`, then in a background loop `tests/test-pipeline-isolation.sh`, `tests/test-pipeline-specs-untracked.sh`, `tests/test-pipeline-places-review-r1.sh`, `tests/test-pipeline-places-review-s4-r2.sh`, `tests/test-kit-info-render-stack.sh`, `tests/test-steps-docs.sh`, `tests/test-kit-info-health-key-refs-0-8-1.sh` and `tests/test-hawthorne-overlay-narrowing.sh`, and the shellcheck list. All ten red-window files pass after this task. No build needed.
- risk: medium. A changed default reaches every kit that doesn't set the key (API contract with kits, MIGRATION.md).
  The value must stay one bare command, or a kit's `codex exec *` sandbox exclusion stops applying and the second
  opinion fails sandboxed (the D-1 probe).
- **Red before the change** (both mocks, kit copies with the second-opinion lines removed unless the case sets them):
  - R1: `kit-info get SECOND_OPINION_ASK_CMD` is the new value. Then the rendered /decide, /formal-model and reviewer
    commands run: the backticked command, with `<prompt>` filled. A stub `codex` first on PATH exits 1 with codex's
    "Not inside a trusted directory and --skip-git-repo-check was not specified." when `git rev-parse` fails in its
    working directory and the flag is missing, and otherwise exits 0 printing its arguments. Run at a workspace root
    that isn't a git repo, the command exits 0. A control runs 0.8.3's value there, and it fails.
  - R4: ADAPTER.md's ASK row names `--skip-git-repo-check` and the workspace root, and both rows say "redirect, pipe
    or prefix" and `sandbox.excludedCommands`. MIGRATION.md's `## 0.8.3 to 0.9.0` names the new default, "unaffected"
    for a kit's own value, and the flag for a workspace kit's own value. Its :143 cell is the new value.
- **Green already, pinned:**
  - R2: the default `SECOND_OPINION_CMD` is `codex review --base <base>`.
  - R3: the new value matches the glob `codex exec *` (`[[ $v == "codex exec "* ]]`). With `<prompt>` replaced by
    `x`, it holds no `<`, `>`, `|`, `;`, `&`, `$(` or backtick. `kit-info health --no-verify` prints no
    `FAIL adapter SECOND_OPINION_` line. The dry run's second-opinion check (`hw_dry_run_second_opinion`, sourced by
    path) refuses neither the new value nor 0.8.3's.
  - R5: kits that set `codex exec "<prompt>"`, `codex -C <repo> exec "<prompt>"`, an empty value and another tool's
    command each get exactly their own value, from `kit-info get` and in the renders.
- **Traps:** the web mock's line is the new value on the stage branch (locked edit 1), so R5's cases set their values
  explicitly and never rely on the mock's. No real `codex` runs: the stub is first on PATH, and the test fails if the
  stub wasn't called.

### T2: Local edits under INSTALL_HOME are saved before an install replaces them (+1 review)
- goal: the installer records a manifest of `INSTALL_HOME` and, on the next install, saves every file that differs
  from it (with a diff) under the pending directory and lists it, refusing before the swap if it can't
- requirements: R6, R7, R8, R9, R10, R11
- size: M (code ~90 lines; the test ~250)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-install-home-edits-0-9-0.sh` (new)
  - implementer: `tools/kit-install.sh` (the compare between :210 and :211, the manifest after :269, the summary at
    :455-461, the header comment at :10-25, one `.` line for the new library); `lib/install/home.sh` (new)
- verify: `bash tests/test-install-home-edits-0-9-0.sh && bash tests/test-install.sh && bash tests/test-install-check.sh && bash tests/test-install-pending-0-8-0.sh && bash tests/test-clean.sh`, then in a background loop every other `tests/test-install*.sh`, `tests/test-tools-install.sh`, `tests/test-tools-na-install-0-8-0.sh`, `tests/test-kit-info-install-extra-rules-0-8-0.sh`, `tests/test-kit-health-precommit.sh`, `tests/test-enable-personal-global-hookspath.sh`, `tests/test-fingerprint-callers-0-8-3.sh`, `tests/test-release-files.sh` and `tests/test-migration.sh`, and the shellcheck list. No build needed.
- risk: high. The installer replaces the user's whole `INSTALL_HOME`, and a gap loses a local edit unsaved (B-139's
  lost credential check). AGENTS.md's "every check runs before the first write" must hold.
- **Red before the change** (both mocks, under `tests/install-fixtures.sh`'s throwaway HOME):
  - R6, R7: install, then edit `kit/adapter.sh` under `INSTALL_HOME`, add `kit/local-note.md`, and leave the rest.
    Install again. `~/.config/<KIT_NAME>/pending/install-home/kit/adapter.sh` holds the edited copy and `….diff` a
    `diff -u` against the new copy. `local-note.md` is saved with no diff. The untouched files aren't saved. The
    summary's "Replaced (local edits saved):" lists both, and the new `INSTALL_HOME` holds the kit's files.
  - R6: the manifest lists every regular file under `INSTALL_HOME` (`rules/*.md` included), with `sha256sum`'s
    values. It's mode 600 in a mode-700 directory, and it's unchanged by a second install with nothing edited.
  - R8: with the manifest removed and an `INSTALL_HOME` present, the section's one item says it couldn't check, and the
    install exits 0.
  - R9: make the save fail (a read-only `~/.config/<KIT_NAME>/`, or an unreadable edited file under `INSTALL_HOME`).
    The install exits 1 naming the step, and `INSTALL_HOME` is byte-identical to before (`if_files`). No staging
    directory or temp file is left.
  - Symlinks: a link under the old `INSTALL_HOME` pointing outside it is recorded and saved as a link (`readlink` on the
    saved copy). The file it points at is never read or copied. The test proves it by making the target unreadable and
    checking the install doesn't fail on it.
  - Modes: pending directories 700, saved files and diffs without group or other bits.
- **Green already, pinned:** R11. With no local edit, a second install leaves every file under HOME as 0.8.3's installer
  does, apart from the new manifest: `if_files "$HOME"` compared with and without the manifest's line. The summary's
  five old headings come in order, and Warnings holds no new item.
- **Traps:** Needs attention 5 and 6. The table rows for T2 above are constraints, each one a locked test. Use
  `$SCRATCH`, never `$TMPDIR`. List with `find … -print0`, never a glob (AGENTS.md Traps).

### T3: A pinned row bounded to sum lines (+1 review)
- goal: a `## Pinned locked edits` row whose `change` starts `sum lines:` lets a run change only the sum lines of the
  sources it names, and the test guard refuses every other change to that file
- requirements: R12, R13, R14, R15
- size: M (code ~70 lines; the test ~260)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-pinned-bounded-0-9-0.sh` (new)
  - implementer: `lib/plan-pins.sh` (`pp_table` at :10-52, the new `pp_pinned_bound` after `pp_pinned_ok`);
    `hooks/kit-guard-tests.sh` (:89 and the lines it needs around it; the header comment)
- verify: `bash tests/test-pinned-bounded-0-9-0.sh && bash tests/test-plan-pins.sh && bash tests/test-plan-pins-review-r1-0-9-0.sh && bash tests/test-plan-pins-review-r2-0-9-0.sh && bash tests/test-kit-guard-tests-pinned.sh && bash tests/test-kit-hooks-health.sh && bash tests/test-clean.sh`, then in a background loop every other `tests/test-kit-guard-tests*.sh` and `tests/test-plan-pins*.sh`, every `tests/test-hawthorne-pinned-run*.sh`, `tests/test-config-trusted-hooks.sh`, `tests/test-kit-health-precommit.sh`, `tests/test-install-hooks.sh` and `tests/test-install-onfailure.sh`, and the shellcheck list. No build needed.
- risk: high. A hook every session runs on every edit. A hole lets a run rewrite a locked fixture. A crash must refuse,
  never allow (fail-closed, AGENTS.md Kit hooks).
- **Red before the change** (both mocks; a run's approved copy and `pinned.json` built as
  `test-kit-guard-tests-pinned.sh` builds them; `render-0.4.0.sha256`-shaped fixtures with `web/…` and
  `workspace/…` names):
  - R13 allowed: Write, Edit and MultiEdit that change the sum on a named source's line, for both mocks' names (the
    `/` suffix rule).
  - R13 refused: a sum on another source's line; a comment line; an added line; a removed line; two lines swapped; a
    name changed on a sum line; a final newline added or removed. Each has a passing nearest neighbour.
  - R14: an `old_string` not found; an empty `old_string`; an unreadable file; a payload over 1 MiB; a base that `git
    show` can't read (a ref deleted). Each refuses.
  - R15: a whole-file row and a bounded row for one file give the bounded result.
  - R12: `pp_table` refuses `sum lines:` with an empty list, an empty entry, `/abs`, `a/../b`, `a*`, and a control
    character, each with its message, while a good list passes.
- **Green already, pinned:** a whole-file row still unlocks its file whole, as in S3. A file no row pins is still
  refused (the bounded row never unlocks an unpinned file). Neither `pinned.json`'s shape nor the approval hash changes.
- **Traps:**
  - The compare uses the run's base ref, not HEAD (Defaults taken).
  - `pp_pinned_ok` stays byte-identical.
  - The guard gains no `$(ka_get` and no `ka_call` (`test-kit-hooks-health.sh` R39, R41).
  - Bash variables drop NUL and trailing newlines: refuse NUL, and capture with a sentinel.

### T4: Later tasks from the journal are filed at `moab close`
- goal: a fifth journal kind, `follow-up`, which `moab close` files in the backlog (once, safe to re-run) and lists
  in the final report, and never proposes as a lesson
- requirements: R16, R17, R18, R19 (D-2 A)
- size: M (code ~45 lines; the test ~200)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-moab-close-followups-0-9-0.sh` (new)
  - implementer: `lib/moab/checkin.sh` (`cmd_close`, :157-206); `lib/moab/campaign.sh` (:175, :226-228); `bin/moab`
    (:21, in place)
- verify: `bash tests/test-moab-close-followups-0-9-0.sh && bash tests/test-moab-why-file-0-8-1.sh && bash tests/test-moab-flags-0-9-0.sh && bash tests/test-moab-checkin-backlog.sh && bash tests/test-clean.sh`, then in the background `tests/test-moab.sh` (slow: several Hawthorne runs) and every other `tests/test-moab*.sh`, `tests/test-contract.sh`, and the shellcheck list. No build needed.
- risk: medium. It writes the backlog (tracked data) from the user's command. A double filing or a half-done close is
  the failure R18 names.
- **Red before the change** (both mocks; a campaign built with `moab init` from a scratch `campaign.md`, its stages
  marked finished with `jq` on the state, `MOAB_NOW` fixed, never a Hawthorne run):
  - `moab journal <c> add follow-up --text …` records it. Four follow-ups, a lesson, a dead end, a decision and a quirk
    go in, then `moab close`. Four new `follow-up` entries appear in the backlog, each with the journal text, the
    stage, and the campaign in its source. `final-report.md`'s "Filed in the backlog" lists the four B-ids.
    `lessons-proposal.md` holds the lesson, dead end, decision and quirk where they go today, and no follow-up.
  - R18: a copy of the core (`$WORK/core`) whose `bin/kit-status` is a wrapper that fails the third `backlog add` and
    delegates every other call. Close exits non-zero before the archive, names the two filed (with B-ids) and the two
    unfiled, and the campaign isn't closed. With the wrapper removed, a second close files only the third and fourth.
    The backlog holds exactly four follow-ups, and the campaign is archived.
  - An add that lands but reports failure (a wrapper that delegates the add, then exits 1): close stops, and a second
    close finds the entry by its source and doesn't file it again.
- **Green already, pinned:** `moab --help` is 23 lines and line 24 starts `# Exit: `. A journal kind outside the five is
  refused. A campaign with no follow-up closes as on main, with "Filed in the backlog: None.".
- **Traps:** close requires the main checkout (`mb_require_main`), so the backlog entries are filed on main. Capture
  `kit-status` output before grepping for the B-id.

### T5: kit-status: an empty kind with no status line, and backlog rows in the next action
- goal: `--check` reports both missing lines when kind and status are both absent (B-67), and the next action leaves
  out ready rows whose `(B-<n>)` entry is open or specced, saying where they live (B-73)
- requirements: R20, R21, R22
- size: M (code ~40 lines; the test ~200)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-status-backlog-rows-0-9-0.sh` (new)
  - implementer: `lib/status/backlog.sh` (`bl_parse` :25-44, `bl_public` :45, `bl_check` :334); `lib/status/store.sh`
    (`view_json`, :163-191); `lib/status/view.jq` (`next_action` :148-175, the `$ready` list at :222)
- verify: `bash tests/test-status-backlog-rows-0-9-0.sh && bash tests/test-status-backlog-r2-fixes.sh && bash tests/test-status-backlog-r3-fixes.sh && bash tests/test-status-backlog-check.sh && bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`, then in a background loop every other `tests/test-status*.sh` and `tests/test-backlog*.sh`, `tests/test-moab-checkin-backlog.sh`, `tests/test-hawthorne-report-backlog.sh` and `tests/test-contract.sh`, and the shellcheck list. No build needed.
- risk: medium. Every `kit-status` screen starts from `view_json`, so a slow or wrong map changes every status line.
- **Red before the change** (both mocks):
  - R20 (B-67, core-0-7-0 review r3's H and I): an entry whose kind line has an empty kind and that has no status line,
    and one whose kind line is missing with the next line not a status line. Each gives "no kind line" and "no status
    line" in one `--check`.
  - R21: a roadmap-like spec with tasks.md rows ending `(B-1)` (open), `(B-2)` (specced core-x), `(B-3)` (done …) and
    one with no tag. `--line`, the screen and `kit-status` (all specs) agree. The rows for B-1 and B-2 are out of the
    start list, and the other two stay. With only B-1 and B-2 rows unticked, the action is
    `<slug>: 2 rows in the backlog; next: B-2 specced in core-x`. With B-2 done too, it's
    `<slug>: 1 rows in the backlog`. Both a spec with a plan (`tasks_md` column) and one without are covered.
- **Green already, pinned:**
  - R20's J and K: an empty kind with a valid status reports only the kind, and a valid kind with a missing status only
    the status.
  - The swapped kind and status lines stay one problem (the locked pins).
  - R22: a spec with no `(B-<n>)` gives main's `--line`, screen, `--check` and tick counts byte for byte. So does a
    missing backlog, and one `bl_parse` can't read.
- **Traps:**
  - The map goes in through `--slurpfile` (a 700-entry backlog passes 128 KiB, `test-status-backlog-r2-fixes.sh`).
  - The parse runs once per process.
  - `bl_public` drops `ks`, so `backlog list --json` is unchanged.
  - "N rows" keeps that wording even for 1, as R21 gives it.

### T6: `steps_review_units` decides on the exit status before reading the file
- goal: exit 3 prints `undefined` and any other non-zero status `bad` without reading the units file; only exit 0 reads
  it (B-229)
- requirements: R23
- size: S (code ~4 lines; the test ~90)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-steps-review-units-0-9-0.sh` (new)
  - implementer: `lib/steps.sh` (`steps_review_units`, :165-167)
- verify: `bash tests/test-steps-review-units-0-9-0.sh && bash tests/test-review-r1-0-9-0-report.sh && bash tests/test-review-r2-0-9-0-report.sh && bash tests/test-review-units.sh && bash tests/test-clean.sh`, then in a background loop every `tests/test-steps*.sh` and `tests/test-hawthorne-report*.sh`, and the shellcheck list. No build needed.
- risk: low. One function the morning report and the hand-off read.
- **Red before the change** (the web mock's kit copy with `kit_review_units` appended, as
  `test-review-r2-0-9-0-report.sh` does): `kit_review_units` exits 3 after printing a line, and the output file is
  unlinked before the read. `PATH` puts a `cat` stub first that fails for files under the test's `TMPDIR`, which is
  deterministic, unlike a cleaner loop. The result is `undefined`, where main prints `bad`.
- **Green already, pinned:** exit 0 with the file lost gives `bad`, with nothing on stderr. Exits 1, 2 and 127 give
  `bad`. Exit 0 with good lines prints them. No temp file is left under `TMPDIR` in any case.

### T7: Release notes, and the stage's review
- goal: `release-notes.md` covers the stage, then the review with the Codex second opinion, each fix round reviewed
  again before the merge
- requirements: R24, R26 (stated, from the lead's runs), R27
- size: M (docs ~120 lines)
- milestones: M2
- deps: T1, T2, T3, T4, T5, T6
- owns: `docs/specs/core-0-9-0-fixes/release-notes.md` (new). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`. Then the lead runs `agent-verify fast` in the
  background (it runs `tests/run.sh` with shellcheck) and checks that its shellcheck line isn't "NOT RUN".
- risk: low. Docs only; S9 copies the notes into CHANGELOG.md and MIGRATION.md.
- **Must hold:**
  - The format of `docs/specs/core-0-9-0-gate/release-notes.md`. No edit to CHANGELOG.md, VERSION or MIGRATION.md
    (S9's). T1's MIGRATION.md paragraph is already in place, and the notes say so, so S9 doesn't add it twice.
  - The test files, from `git diff --name-only main HEAD -- tests/` on the stage branch, checked again after every fix
    round. The user's locked edits are listed as the user's (their commit on the stage branch, not the night's).
  - The behaviour changes (R27):
    - the new ask default, and what a workspace kit with its own value does;
    - `install-home.sha256`, the `pending/install-home/` copies and diffs, and the new summary section;
    - the bounded row's syntax (`sum lines: <source>, …`) and what the guard refuses;
    - the `follow-up` journal kind, and close's filing and its "Filed in the backlog" section;
    - `--check`'s second line for B-67;
    - the next action for backlog rows.
  - The entries closed: B-137, B-139, B-51, B-57, B-67, B-73 and B-229. B-124 is open (D-1 A).
  - Known limits:
    - the skills still name four journal kinds (Needs attention 7);
    - an edited `rules/*.md` under `INSTALL_HOME` is saved without a diff;
    - a header item under `~/install-home/` would share the pending path with `INSTALL_HOME`'s copies;
    - edits through Bash to a pinned file (S3's limit);
    - open review findings, since the lead can't file backlog entries (CLAUDE.local.md, 0.8.0).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | The second-opinion ask default runs at a workspace root (B-137) |
| T2 | M | T1 | M2 | Local edits under INSTALL_HOME saved before an install replaces them (B-139, +1 review) |
| T3 | M | T1 | M2 | A pinned row bounded to sum lines (B-51, +1 review) |
| T4 | M | T1 | M2 | Later tasks from the journal filed at moab close (B-57) |
| T5 | M | T1 | M2 | kit-status: B-67's second line and backlog rows in the next action (B-73) |
| T6 | S | T1 | M2 | steps_review_units decides on the exit status first (B-229) |
| T7 | M | T1,T2,T3,T4,T5,T6 | M2 | Release notes and the stage's review |

```mermaid
graph LR
  T1["T1 ask default (B-137)"] --> T2["T2 INSTALL_HOME edits (+1 review)"]
  T1 --> T3["T3 bounded pinned row (+1 review)"]
  T1 --> T4["T4 follow-ups at close"]
  T1 --> T5["T5 kit-status B-67, B-73"]
  T1 --> T6["T6 steps_review_units"]
  T2 --> T7["T7 release notes and review"]
  T3 --> T7
  T4 --> T7
  T5 --> T7
  T6 --> T7
```
