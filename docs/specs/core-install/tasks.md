# core-install: tasks

These are the tasks for S4, which runs as two stages (D-1 = C; core-workflow D-14: A). The keys come first, then tests before the
implementation of each component, and the release last. Each task is about 200 lines or less.
- Test files are new (D-1, campaign), and mock kits only take additions.
- Every test runs against both mock kits (`tests/mocks/web`, `tests/mocks/workspace`) with a throwaway `HOME`
  (`tests/lib.sh`).
- Network installs are tested against stub `curl`, `uv` and `pipx` on PATH, never the real network.

S4a is T1-T12, S4b is T13-T19. T13-T16 don't depend on each other. T17-T19 need everything, so S4's release exit
criteria (MIGRATION.md, VERSION, CHANGELOG, the release check) belong to S4b; S4a's are T1-T12 done and
`tests/run.sh` passing. The campaign re-plan names them per stage.

- [ ] T1: Tests for the new keys and functions:
  - each key's default as design.md's Adapter keys table gives it;
  - the mocks' values, and `kit-info` showing each with its source;
  - `{{KIT_NAME}}` resolving in `INSTALL_HOME`;
  - an explicitly empty `INSTALL_CODEX_RULES=` read as empty;
  - a kit's `CHECK_TOOLS`, `ENABLE_FILES` and `ENABLE_EXCLUDES` lines added after the core's;
  - the three new functions, and `kit_tool_hint` from S2, known to `kit-info health`;
  - an ADAPTER.md row for every new key and function.
  Files: `tests/test-install-keys.sh`. Verify: `tests/test-install-keys.sh` fails until T2, for the missing keys only.
- [ ] T2: The twelve keys in `lib/adapter.sh` `KA_KEYS`, the three functions in `KA_FUNCTIONS`, and `METRICS_FILE`'s
  description. ADAPTER.md's "Install, tools and enable" section. Mock additions, all synthetic:
  - `tests/mocks/web/kit/`:
    - lines in `adapter.conf`;
    - a `kit_probe_tool` in `adapter.sh`;
    - new files `settings.json`, `rules.md`, `hooks.json` and `hooks/mw-hook.sh`;
    - `claude/agents/mw-extra.md` and `claude/skills/mw-extra/SKILL.md`;
    - `templates/review.md`;
  - `tests/mocks/workspace/kit/adapter.conf`: the `INSTALL_HOME` and `INSTALL_CODEX_RULES=` lines.
  The key list in the locked `tests/test-kit-info.sh` comes from the D-5 fixtures (D-5: A): add the twelve keys'
  lines, in `KA_KEYS` order.
  Files: `lib/adapter.sh`, `ADAPTER.md`, `tests/mocks/*/kit/*`, and D-5's fixtures. Verify: `tests/test-install-keys.sh && tests/test-kit-info.sh`.
- [ ] T3: Tests for placement:
  - the four destination rows and the three prune rows (design.md, State machine);
  - [PROPERTY] R18: over random sequences of install, edit, install, an edited file is never overwritten;
  - [PROPERTY] R20: prune never deletes an edited file, a file outside the manifest, or a file outside the two dirs;
  - manifest paths with spaces (R19), and an emptied skill dir removed.
  Files: `tests/test-install-place.sh`. Verify: `tests/test-install-place.sh` (fails until T4).
- [ ] T4: `lib/install/common.sh` (`ki_expand`, `ki_tilde`, `ki_safe_dir`, `ki_warn`, `ki_die`) and
  `lib/install/place.sh` (`ki_place`, `ki_prune`, the manifest).
  Files: `lib/install/common.sh`, `lib/install/place.sh`. Verify: `tests/test-install-place.sh`.
- [ ] T5: Tests for settings:
  - the layers combine (R21);
  - registration from a fixture `kit-hooks.json` and `INSTALL_HOOKS`: order, absolute paths, null matcher and timeout,
    and an unset `needs` skipped (R22);
  - refusals: another schema, a missing or non-executable script, an unknown event, `PermissionRequest`,
    `hooks/hawthorne-*` (R23), a bad kit layer (R24), a broken `settings.json` left untouched (R28);
  - `failIfUnavailable` with a fake `bwrap` on PATH, working and broken (R25);
  - the merge (R26): old `$HOME/`-form registrations under `INSTALL_HOME` replaced, user hooks kept in order,
    `INSTALL_SETTINGS_REMOVE` applied;
  - [PROPERTY] R27: for generated user settings, every user entry survives except the two allowed removals;
  - merging twice equals merging once.
  Files: `tests/test-install-settings.sh`. Verify: `tests/test-install-settings.sh` (fails until T6).
- [ ] T6: `templates/settings.json`, `lib/install/settings.sh` (`ki_settings_layers`, `ki_settings_merge`,
  `ki_hooks_json`, `ki_sandbox_fail_closed`) and `lib/install/settings.jq`. When S1's `hooks/kit-hooks.json` isn't
  merged yet, the tests' fixture stands in.
  Files: `templates/settings.json`, `lib/install/settings.sh`, `lib/install/settings.jq`. Verify: `tests/test-install-settings.sh`.
- [ ] T7: Tests for the block (R11-R14):
  - the import order (core rules by name, the kit's, then CORE-RULES);
  - Codex contents, and an empty `INSTALL_CODEX_RULES` leaving the file alone;
  - another kit's block kept;
  - a lone begin or end marker: the file untouched, with a warning;
  - [PROPERTY] R13: for random surrounding text, blank lines included, the text outside survives byte for byte across
    three installs, with one blank line before the block.
  Files: `tests/test-install-block.sh`. Verify: `tests/test-install-block.sh` (fails until T8).
- [ ] T8: `lib/install/block.sh` (`ki_put_block`).
  Files: `lib/install/block.sh`. Verify: `tests/test-install-block.sh`.
- [ ] T9: Tests for `kit-info tools`, on both mocks, with stub tools on PATH:
  - every status (`ok`, `MISSING`, `BROKEN`, `INSTALLED`, `-`);
  - a timeout reported;
  - gitleaks too old (no `git` subcommand);
  - bwrap skipped off Linux (faked with a `uname` stub);
  - the kit's `kit_probe_tool` answering for its tool, and exit 3 falling back to the core;
  - a kit line overriding a core tool's need;
  - `--install` through stub `curl`, `uv` and `pipx`, with nothing written outside `INSTALL_BIN` and the stub
    managers' dirs;
  - no sudo is ever run;
  - the PATH-order warning (R35);
  - the exit codes and closing lines (R34);
  - no writes without `--install`;
  - `kit-info --help` listing `tools`.
  Files: `tests/test-tools-check.sh`. Verify: `tests/test-tools-check.sh` (fails until T10).
- [ ] T10: `lib/install/tools.sh` (`ki_tools_run`, `ki_probe`, `ki_install`, `ki_hint`), and in `bin/kit-info` the
  `tools` dispatch with its help lines and their `sed -n` range. `tools.sh` sources core-verify's `lib/verify/tools.sh`
  for the gitleaks and semgrep probes and doesn't copy them. It also changes `TOOLS_CHECK_CMD`'s default (core-pipeline,
  S3) to `kit-info tools`, with that one changed line in `tests/fixtures/kit-info-defaults.tsv`.
  Files: `lib/install/tools.sh`, `bin/kit-info`, `lib/adapter.sh` (that one default), the fixture line. Verify: `tests/test-tools-check.sh && tests/test-kit-info.sh`.
- [ ] T11: End-to-end tests of the installer, on both mocks:
  - a fresh install: files, links, rules, agents and skills by the R15 key rule, the kit's own placed as they are
    (R16), settings, the block, the summary and the tools report at the end (R36);
  - `--print-settings` writing nothing (R3); `--help` and an unknown flag (R4); the link warnings (R8);
  - a copy failing halfway (an unreadable file in the kit) leaving the earlier install whole (R6);
  - refusals that write nothing: root (an `id` stub), `CLAUDECODE`, a missing tool, a bad adapter, a bad `KIT_NAME`,
    each unsafe `INSTALL_HOME` (R7) [PROPERTY], a link over a regular file, a bad `INSTALL_RULES`, a destination
    collision (R17);
  - a renamed agent key: the old file pruned, an edited one kept and listed;
  - [PROPERTY] R29: two installs give byte-identical results.
  Fixture core templates (`agents/`, `skills/`, `rules/WORKFLOW-RULES.md`, `hooks/kit-hooks.json`) are made in `$WORK`
  when S1's and S3's aren't there yet.
  Files: `tests/test-install.sh`. Verify: `tests/test-install.sh` (fails until T12).
- [ ] T12: `tools/kit-install.sh`: flags, the check phase, the write phase with the staged swap, the summary and the
  tools report (design.md, "The installer's sequence"). Its header doubles as `--help`.
  Files: `tools/kit-install.sh`. Verify: `tests/test-install.sh && tests/test-install-place.sh && tests/test-install-settings.sh && tests/test-install-block.sh`.
- [ ] T13: Tests for `kit-enable.sh`:
  - repo mode, on the web mock: the marker, AGENTS.md (`__PROJECT__` from `kit_project_name` or the basename, and
    `{{SKILL_ONBOARD}}` rendered), CLAUDE.md, the kit's extra file, the pre-commit hook (executable) and
    `core.hooksPath`, the excludes with `# <kit>` comments, the created files staged and nothing committed;
  - a kit entry replacing the core's AGENTS.md;
  - CLAUDE.md without `@AGENTS.md` noted (R39);
  - BASE_BRANCH appended when there's no main, master or origin/HEAD (R40);
  - a foreign `core.hooksPath` left alone with a note;
  - refusals: not a repo, a linked worktree, no entry for the marker, a template that won't render;
  - the pre-commit hook itself, in a scratch repo: a staged `.env` and `keys.env` refused, `.env.example` and the
    kit's config `.env` allowed, gitleaks missing (warns, passes) and too old (refuses), through stubs;
  - workspace mode, on the workspace mock: the root's files, hooks and excludes in each repo, nothing staged at the
    root, and the BASE_BRANCH skip noted;
  - [PROPERTY] R44: a second run changes no file, and every file that existed before is byte-identical;
  - shellcheck on `templates/repo/pre-commit` when shellcheck is on PATH.
  Files: `tests/test-enable.sh`. Verify: `tests/test-enable.sh` (fails until T14).
- [ ] T14: `tools/kit-enable.sh` (header as `--help`), and `templates/repo/AGENTS.md`, `CLAUDE.md` and `pre-commit`
  (design.md, Enable).
  Files: `tools/kit-enable.sh`, `templates/repo/*`. Verify: `tests/test-enable.sh`.
- [ ] T15: Tests for kit-metrics, on both mocks:
  - a row's columns from a fixture ship branch, change report and review file;
  - a workspace summing two repos and skipping one without the branch;
  - a missing branch giving zeros and a warning;
  - a bad slug or bad numbers: exit 2, nothing written;
  - outside a kit repo: exit 1 with `ENABLE_HINT`;
  - `show` with and without a file, writing nothing;
  - a linked worktree writing to the main checkout;
  - `--help`.
  Files: `tests/test-metrics.sh`. Verify: `tests/test-metrics.sh` (fails until T16).
- [ ] T16: `bin/kit-metrics`.
  Files: `bin/kit-metrics`. Verify: `tests/test-metrics.sh`.
- [ ] T17: Tests for the migration note and the release metadata:
  - MIGRATION.md has R51's six sections;
  - every `KA_KEYS` key missing from a fixed list of 0.2.3's keys has a row, with its exact default, and so does every
    key whose default changed against that list (R52);
  - every `AGENT_*` and `SKILL_*` key is in the renamed table (R53);
  - every `KA_FUNCTIONS` entry missing from 0.2.3's four is listed;
  - no `RECONCILE` marker is left;
  - `VERSION` is `0.3.0`, `CHANGELOG.md` has `## 0.3.0 (` and no `## Unreleased` (R54);
  - `.gitattributes` export-ignores `docs/specs/` (R55);
  - README's layout names the new paths, and AGENTS.md has the `kit-info` and `kit-metrics` help ranges (R57).
  In a vendored copy (a MANIFEST, no git), checks on files that aren't shipped are skipped with a note.
  Files: `tests/test-migration.sh`. Verify: `tests/test-migration.sh` (fails until T18).
- [ ] T18: Write the release files:
  - `MIGRATION.md`, from design.md's draft with the rows the reconcile session merged;
  - `VERSION` 0.3.0;
  - `CHANGELOG.md`'s `## Unreleased` turned into `## 0.3.0 (<date>)`, covering all six specs;
  - `.gitattributes`;
  - README's layout and "Working on it";
  - AGENTS.md's help ranges and a line each for kit-install, kit-enable and release-check.
  Files: `MIGRATION.md`, `VERSION`, `CHANGELOG.md`, `.gitattributes`, `README.md`, `AGENTS.md`. Verify: `tests/test-migration.sh && tests/test-clean.sh`.
- [ ] T19: `tools/release-check.sh` (R56), then the whole suite and the release check. It has no test of its own:
  running it is the evidence, quoted in the hand-off.
  Files: `tools/release-check.sh`. Verify: `tests/run.sh && tools/release-check.sh`.
- [ ] T20: the S4b review's findings F3-F5, as core-install D-4, D-5 and D-7 decided (added at the 2026-11-22
  check-in; R7, R22, R26). Runs before T18.
  Files: `lib/install/settings.jq`, `lib/install/settings.sh`, `lib/install/common.sh`, `lib/install/hooks.sh`,
  `tests/test-install-review-s4c.sh`. Verify: `bash tests/test-install-review-s4c.sh`.
