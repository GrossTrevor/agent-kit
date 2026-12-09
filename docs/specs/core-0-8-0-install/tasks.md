# core-0-8-0-install: tasks

**Order:**
- `tools/kit-install.sh`: T2 → T4. `ADAPTER.md` and `MIGRATION.md`: T4 only. `lib/install/rules.sh`: T4 only.
- C-42 first (T1, T2): it touches only step 5, the check phase and the summary, so C-28's step 5 and 7 changes land on
  top of it, and each gets its own review round.
- **+1 review:** T2 and T4 (both change the installer). Budget two extra review rounds, one per row, before the merge.
- **Locked edits:** the two fixture lines in design.md, "Locked edits", made by the user at the check-in before S2, on
  the stage branch as `test(T3)`. No other task owns a locked test or a pinned source.

**Every task:**
- Tests run the installer only under `tests/lib.sh`'s throwaway `HOME`, with stubs first on PATH, on scratch copies of
  both mocks (`tests/mocks/web`, `tests/mocks/workspace`) in `$WORK`; never for real (AGENTS.md). They use
  `tests/install-fixtures.sh`'s helpers (`if_files`, the settings fixtures) as the locked tests do.
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit runs,
  and need no git history.
- Before committing, run the locked installer tests unchanged (R12). `agent-verify fast` takes about 15 minutes here:
  start it in the background and write the next test task meanwhile.
- Commit subjects `test(Tn): …` and `feat(Tn): …`.

**Tasks:**

- [ ] T1: Tests for pending copies (R6-R10, R11's kept part): on both mocks, install, edit a placed agent and a skill
  file (and an executable skill file), install again: each kept file's copy is the rendered version, byte for byte,
  with its mode, and its `.diff` has the two labels and no timestamp; the Kept line names the diff; a third install
  with nothing changed is byte-identical (R11); undo one edit: its copy and diff are gone; undo both: `pending/` is
  gone; rename an edited agent's key: no pending copy for it; `pending` as a file and as a symlink: refused, nothing
  written; no `diff` on PATH: copies only, one warning; the property (R10): at least 40 generated sequences of edits,
  undos and renames over two installs. Files: `tests/test-install-pending-0-8-0.sh` (new). Verify: it fails until T2.
- [ ] T2: Pending copies (design §3). **+1 review.** Files: `tools/kit-install.sh` (check phase, step 5's `place`,
  the swap, the summary, the header comment). Verify: `bash tests/test-install-pending-0-8-0.sh && bash
  tests/test-install.sh && bash tests/test-install-check.sh && bash tests/test-install-place.sh && bash
  tests/test-install-mocks.sh && agent-verify fast`.
- [ ] T3: Tests for extra rules targets (R1-R5, R11's items, R13): a scratch kit with a block item (an existing file
  with the user's text, and a missing one) and a header item: the block's body equals the Codex block's, and the
  header file holds the header, a blank line, then that body; a second install with nothing changed is byte-identical;
  an edited header item is kept with its pending copy; a header item dropped from the key is kept and listed as "no
  longer installed: remove it yourself", its file untouched; with `INSTALL_CODEX_RULES` empty the items still get the
  body; every R4 shape refused in the check phase with `$HOME` unchanged (`if_files` before and after); `kit-info get
  INSTALL_EXTRA_RULES` on both mocks, and the default. Files: `tests/test-install-extra-rules-0-8-0.sh`,
  `tests/test-kit-info-install-extra-rules-0-8-0.sh` (new), plus the user's two fixture lines. Verify: they fail until T4.
- [ ] T4: Extra rules targets (design §2). **+1 review.** Files: `lib/install/rules.sh`, `tools/kit-install.sh`
  (check phase, step 5, step 7, the prune's wording, the header comment), `lib/adapter.sh`, `ADAPTER.md`,
  `MIGRATION.md`, `tests/mocks/web/kit/adapter.conf` (one added line). Verify: the two T3 files, `bash
  tests/test-install-rules.sh && bash tests/test-install.sh && bash tests/test-install-keys.sh && bash
  tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-install-pending-0-8-0.sh && agent-verify fast`.
- [ ] T5: `release-notes.md` (R14): the key, the pending directory, the Kept wording, the new refusals, and the test
  files from `git diff --name-only main -- tests/`. Files: `docs/specs/core-0-8-0-install/release-notes.md` (new).
  Verify: `bash tests/test-clean.sh && agent-verify fast`.
