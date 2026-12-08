# core-0-7-0-overstreet: tasks

**Order:**
- T1 is attended, at S2b's check-in, before the night: the user's locked fixture edit and the default land together
  on the stage branch (requirements.md, "Decided in this spec"). Every other task starts after it.
- `bin/kit-info`: T5 only. `MIGRATION.md`, `ADAPTER.md`, `lib/adapter.sh`: T1, then T6 for wording. `README.md`: T6.
- T2 and T3 pin behaviour T1 already gives, so they pass on first run: they are regression tests, not test-first.
  T4 is test-first for T5.
- No task is "+1 review": none touches a guard, a hook or the installer (R16). The one locked file is T1's fixture
  line, the user's (campaign D-7 A's pre-scan).

**Every task:**
- New test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of twelve-digit runs,
  and need no git history (R15). They call the core by path (`$CORE/bin/...`), run under `tests/lib.sh`'s scratch
  `HOME`, and cover both mocks (`tests/mocks/web`, `tests/mocks/workspace`) copied to `$WORK`. A kit with no
  override is a copy with its `SKILL_SHIP` line deleted; the mocks take no edit.
- Before committing, run `bash tests/test-kit-info.sh`, `bash tests/test-migration.sh` and the task's own test.
- Commit subjects `test(Tn): …`, `feat(Tn): …` or `docs(Tn): …`.

**Tasks:**

- [ ] T1: (attended, at the check-in) The default (R1, R11, R12's ADAPTER.md `SKILL_*` row, R14). Two commits on the
  stage branch: (1) the user's locked edit, `tests/fixtures/kit-info-defaults.tsv:17` `SKILL_SHIP	ship` →
  `SKILL_SHIP	overstreet`, committed as theirs; (2) `lib/adapter.sh:33` default `overstreet`, MIGRATION.md's "New
  adapter keys" and "Renamed commands" rows (design section 4), ADAPTER.md `:53`. Owns: those four files. Verify:
  `bash tests/test-kit-info.sh && bash tests/test-migration.sh && bash tests/test-steps-docs.sh && bash
  tests/test-kit-hooks-keys.sh`.
- [ ] T2: Tests for the default's reach (R1 to R6): `tests/test-skill-ship-default.sh`. On each mock copy with no
  override: `kit-info get SKILL_SHIP` is `overstreet`; `kit-info render skills/ship/SKILL.md` has `name: overstreet`
  and `# /overstreet <spec slug>`, and the decide and hawthorne renders say `/overstreet`, never `/ship ` or
  `/ship\``; a scratch spec walked through `kit-status set <slug> phase approved`, then planned, then verified, gives
  `/overstreet <slug>` in `kit-status <slug>` and `--line` and never `/ship `. On each mock as is: the same commands
  give `mw-ship` / `ws-ship` (R2). For R5: `kit-info get BRANCH_PREFIX` is `ship/`; `bin/hawthorne --help` still
  lists `--ship`; `tests/fixtures/render-0.4.0.sha256` still lists `<mock>/skills/ship/SKILL.md` for both mocks.
  Owns: that file. Verify: `bash tests/test-skill-ship-default.sh`.
- [ ] T3: Tests for install (R6 to R8): `tests/test-install-skill-rename.sh`, run like `tests/test-install.sh` (its
  scratch `HOME` and stubs first on PATH; never a real install). With a no-override kit copy: the install places
  `~/.claude/skills/overstreet/SKILL.md` and no `skills/ship/`. Upgrade: install once with `SKILL_SHIP=ship` appended to
  the copy, then again without it: `skills/ship/SKILL.md` is gone and listed under Pruned, `skills/overstreet/` is
  placed. Edited: the same, after editing the installed `skills/ship/SKILL.md`: it's kept and listed under Kept.
  Owns: that file. Verify: `bash tests/test-install-skill-rename.sh`.
- [ ] T4: Tests for the health warning (R9, R10): `tests/test-kit-info-skill-names.sh`. Health runs with its
  skip-verify flag (assembled in the test, as `tests/test-kit-info-tidy-review-fixes.sh` does). On each mock copy:
  `SKILL_SHIP=ship` gives exactly the `WARN skill-name SKILL_SHIP=ship: …, and it pushes; … (overstreet)` line;
  `SKILL_SPEC=steward` gives a `WARN skill-name SKILL_SPEC=steward` line without "it pushes" and naming `(spec)`;
  `SKILL_SHIP=ship-local` warns; `SKILL_SHIP=mw-ship`, `shipping`, `my-ship` and the copies as they are give no
  `skill-name` line, and health's output is otherwise byte-identical to the run with no override; no `skill-name`
  line ever makes the exit 1 or prints FAIL. Fails on main until T5. Owns: that file. Verify:
  `bash tests/test-kit-info-skill-names.sh`.
- [ ] T5: The health warning (R9, R10): `KI_CC_SKILLS` and the loop in `cmd_health` (design section 3). Owns:
  `bin/kit-info`. Verify: `bash tests/test-kit-info-skill-names.sh && bash tests/test-kit-info.sh && bash
  tests/test-kit-info-tidy-health.sh`.
- [ ] T6: Docs and release notes (R12, R13): ADAPTER.md `:236` and `:262`, `lib/adapter.sh:67`'s description, README.md
  `:18`; `docs/specs/core-0-7-0-overstreet/release-notes.md` with the CHANGELOG lines (the new default, the health
  warning), the MIGRATION text (that `/ship` is now Claude Code's command and it pushes; delete a `SKILL_SHIP=ship`
  or `=overstreet` override, then reinstall), the user's out-of-repo steps (the web kit's override, profiteer's
  project `ship` skill, filing the supersession of web D-18 for `/ship`), the test files, the user's locked edit, and
  the known limits (design, Failure modes). Then `agent-verify full`. Owns: those files. Verify:
  `agent-verify full`.
