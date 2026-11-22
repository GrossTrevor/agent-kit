# core-install: plan

Stage S4 of the `core-workflow` campaign, re-cut into three nights at the 2026-11-20 check-in (core-workflow D-31: A,
replacing D-14's two): S4a is T1-T10, S4b is T11-T16 and a review of the installer, S4c is T17-T19 and the wrap-up. Was:
S4a T1-T12, S4b T13-T19. Input: requirements.md (R1-R58), design.md, tasks.md (T1-T19), and the decided questions: core-install D-1
(C), core-workflow D-4, D-5 (A), D-10 to D-14 (A), as requirements.md cites them, and capability-slots D-2 (A) and
core-verify D-2 (A) as the precedent for the task shape. This plan keeps tasks.md's nineteen ids, their stages and
their order. It changes what each id holds (core-install D-2: A): every id is its own tests and then its
code.

## Open questions

Three briefs, written to `docs/proposals/core-install-plan-questions.md` because this plan was made in a linked
worktree. `kit-status decision add` takes one brief a file, so the lead splits that file at its `### D-` headings and
files the first two with `kit-status decision add core-install --file <file> --by planner`, in order, and the third with
`kit-status decision add core-workflow --file <file> --by planner`. The user answers with `/decide core-install` and
`/decide core-workflow`. The ids below are what kit-status will assign if nothing else is filed first. All three can
safely take the default tonight; the plan is written to the defaults.

- **core-install D-2 (decided A by the user, 2026-11-20 check-in): the test-only ids can't pass Hawthorne's per-task
  check.** tasks.md's T1, T3, T5, T7, T9, T11, T13, T15 and T17 commit a test that stays red until the next id, so each
  would park. This plan is written as option A: each id is tests then code, split by scope as the Tasks section says.
  If the user picks B, the ids still hold, but T1 parks tonight.
- **core-install D-3 (decided A by the user, 2026-11-20 check-in): `TOOLS_CHECK_CMD`'s new default breaks
  two locked assertions.** tasks.md has T10 change the default to `kit-info tools`. The locked
  `tests/test-pipeline-ship.sh:137` pins the workspace mock's value as empty, and `:313` expects the workspace mock's
  onboard skill to carry the `{{!TOOLS_CHECK_CMD}}` line (`skills/onboard/SKILL.md:15`). The workspace mock can't set
  the key empty instead: the locked `tests/test-pipeline-keys.sh:136-138` wants its value to be the core's default, from
  the default. Option A, the default: the default stays empty in 0.3.0, T10 doesn't touch it, and MIGRATION.md's row
  (T17) tells a kit to set `TOOLS_CHECK_CMD=kit-info tools`. Under B, the user amends both lines on the S4a branch at
  the check-in before prep, and T10 also owns the `lib/adapter.sh` default, its line in
  `tests/fixtures/kit-info-defaults.tsv` and the ADAPTER.md row.
- **core-workflow D-31 (decided A by the user, 2026-11-20 check-in: three stages): S4a doesn't fit one night.**
  The estimate below puts T1-T12 at about 9.2 h against the 8 h cap, before any wrap-up, and S4b as approved at 7.7-8.5
  h before it absorbs anything S4a leaves. The brief recommends A: three stages, cut now (S4a T1-T10, S4b T11-T16 and a
  review of the installer, S4c T17-T19 and the spec's wrap-up). If nobody decides, S4a runs as approved and checkpoints
  near T10, which leaves the same tasks done; the check-in then re-plans.
- **Settled by the spec, the code or the locked tests, noted here so nobody asks again:**
  - *The probes core-verify ships.* `lib/verify/tools.sh` holds only `probe_tool`, `reinstall_hint` and `need`. The
    gitleaks and semgrep probes are `av_gitleaks_ok` and `av_semgrep_probe` in `lib/verify/scan.sh` (core-verify T14),
    and design's `semgrep_spec` doesn't exist. `lib/install/tools.sh` sources both files, which define only functions
    and arrays when sourced, and copies neither (design, Interfaces).
  - *No fixture core templates.* `hooks/kit-hooks.json` (five entries, `format-and-lint` on PostToolUse with timeout
    120 and needs `FORMATTERS`), `agents/`, `skills/` and `rules/WORKFLOW-RULES.md` are all on main. Tests use the real
    files, and build a broken copy in `$WORK` only for the refusal cases. tasks.md T6's and T11's stand-in fixtures are
    moot.
  - *No `## Unreleased` in CHANGELOG.md.* No earlier stage added one, so T18 writes the 0.3.0 entry from the stage merge
    commits on main (design, Interfaces: "If one doesn't, S4 writes them").
  - *Where the keys go.* One block of twelve in `KA_KEYS`, right after `REQUIRED_TOOLS`, in design's "Adapter keys"
    table order. Kinds: `INSTALL_HOME`, `INSTALL_BIN`, `INSTALL_SETTINGS`, `INSTALL_CLAUDE_DIR`, `INSTALL_HOOKS` and
    `INSTALL_CODEX_RULES` are `s`; `INSTALL_LINKS`, `INSTALL_RULES` and `INSTALL_SETTINGS_REMOVE` are `l`;
    `CHECK_TOOLS`, `ENABLE_FILES` and `ENABLE_EXCLUDES` are `a`. `kit-info get INSTALL_HOME` keeps the `~/`;
    `ki_expand` expands it. An explicit empty `INSTALL_CODEX_RULES=` already reads as empty (`ka_load` sets the value
    and its source), so `lib/adapter.sh` gets rows, not code.
  - *Files the campaign lets the plan split* (Delegation, "May decide"). `ki_hooks_json` and `ki_sandbox_fail_closed`
    go in `lib/install/hooks.sh` (T5), and the layers and the merge in `lib/install/settings.sh` (T6), so the two tasks
    own different files. `INSTALL_RULES`' checks, the block's import order and its Codex contents go in
    `lib/install/rules.sh` (T8), apart from `ki_put_block` (T7). The `ki_*` names design lists keep their names.
  - *Replacing a block.* An existing block is replaced where it is. A new one is appended at the end, after exactly one
    blank line. That keeps the text outside byte for byte (R13) without moving another kit's block.
  - *The probe timeout.* 60 s, as design says. The tests shorten it through an environment variable,
    `KI_TOOL_TIMEOUT` (seconds), which is not an adapter key, like `GITLEAKS_VERSION`.
  - *The web mock's hook path.* `INSTALL_HOOKS` scripts are relative to the kit directory (the one holding `kit/`), so
    the mock's `hooks.json` names `kit/hooks/mw-hook.sh`.
  - *`kit-info tools` is loaded lazily.* `bin/kit-info` sources `lib/install/tools.sh` only in its `tools` branch, so
    `health`, `render` and every other path run exactly as today.
  - *T19's verify* drops tasks.md's separate `tests/run.sh`: `agent-verify fast` is `tests/run.sh` here, so running it
    twice would cost about 25 minutes for nothing.
  - *`tests/test-tools.sh` exists already* (make-release, sync-core and core-check). T9's file is
    `tests/test-tools-check.sh`, as tasks.md names it.
- **Checked by running or by review only, by design:** R56 has no test of its own; running `tools/release-check.sh`
  in T19 is the evidence, quoted in the hand-off. R54's "covers all six specs" is a review judgement; T18's test checks
  the heading. R33's real downloads are tested only against stub `curl`, `uv` and `pipx`.
- **Production actions:** none. No deploy, data, migration or hosted service. No task runs `tools/kit-install.sh` or
  `tools/kit-enable.sh` against the real home directory or this repo: only inside a test's throwaway `HOME` and scratch
  repos, and in T19 a scratch `HOME`. Building the real release and syncing it into a kit is the user's, after the merge
  (design, "What the user does after S4").

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD=tests/run.sh`:
  every `tests/test-*.sh`, then shellcheck. That took about 22 min at S3b (1264-1344 s, journal 2026-11-19 10:44) and
  about 38 min alongside a review (2026-11-18 08:19). Each task's verify is its own test file, then `agent-verify fast`,
  the run Hawthorne's step 5 asks for. Tasks never run `full`. This spec is complete only after T19, so its wrap-up
  (`agent-verify full`, the change report, the review with the Codex second opinion, the verifier) runs at the end of
  the last S4 stage.
- **`agent-verify` means two things.** The verify the session runs is the installed kit's. The core's
  `bin/agent-verify` runs only inside the tests, called by path, never by the bare name.
- **Tests first, inside each id (D-2 A).** The test-writer writes the files under *tests* and commits them as
  `test(Tn): …`. The implementer then writes the files under *code* and commits them as `feat(Tn): …`. `kit-status
  --check` reads those subjects. The test guard refuses an edit of any test file already on HEAD (journal, 2026-11-18
  05:38), so a wrong test goes back to the test-writer, and a later id that needs more cases writes a new file. A test
  that lands green because an earlier id already did the work (T16 can) is fine; its id then has no code.
- **The user journey is the command line, with no browser surface.** T11 and T12 run `tools/kit-install.sh` end to end
  against a scratch kit built from each mock; T14 runs `tools/kit-enable.sh` on scratch repos and a scratch workspace;
  T9, T10, T15 and T16 run `kit-info tools` and `kit-metrics` the same way. That is this spec's e2e, so there is no
  `agent-verify e2e` task.
- **Order and branches.** One spec a stage, so nothing is stacked: S4a starts from main, which holds S3b and S3c.
  Hawthorne runs one foreground task at a time, in index order.
- **Frozen here:** `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `hooks/` (every script and `kit-hooks.json`),
  `lib/kit-*.sh`, `lib/common.sh`, `lib/slots.sh`, `lib/slots/`, `lib/verify/` (T9 sources two of its files, read only),
  `tools/make-release.sh`, `tools/sync-core.sh`, `tools/core-check.sh`, and every existing `tests/test-*.sh`,
  `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh` (requirements "Must not change"; D-1). `kit-info health`'s
  checks don't change, and no health check reads the new keys. A task that needs anything else frozen stops and reports
  it.
- **Rules for every task:**
  - **Never run the installer or the enable script for real.** Every run is under `tests/lib.sh`'s throwaway `HOME`,
    with stubs first on PATH for `bwrap`, `id`, `uname`, `curl`, `uv`, `pipx`, `sudo`, `gitleaks`, `semgrep` and the
    mocks' `REQUIRED_TOOLS` (`node`, `make`), as each case needs. The real `bwrap` may not run inside the sandbox, so a
    test never leaves it to chance. No test touches the network.
  - **Pin the mock lines you depend on, and nothing a later task changes.** T2 appends to both mocks. A case that needs
    another value builds its kit in `$WORK` from `cp -R` of the mock's `kit/` and edits the copy. Never pin the length of
    `KA_KEYS`, the `kit-info --help` line count or range, or the set of `kit-info` subcommands.
  - Each new `tests/test-*.sh` sources `tests/lib.sh` and is executable. Check that `git ls-files -s` shows `100755`
    before committing (journal, 2026-11-16 08:51). It needs neither this repo's git history nor the web kit's repo.
    Aim for under a minute, and under two for T11, T12 and T14. Property cases call the sourced `ki_*` functions, never
    the installer per case.
  - A function a later task calls gets its signature in the test's header comment. The test-writer checks against a
    throwaway reference in `$TMPDIR` (journal, 2026-11-18 21:02), and later tasks call it as written there.
  - Under `pipefail`, capture output first, then grep it. Never `cmd | grep -q`. And `x=$(f) || exit 2` where a failure
    must stop the script (AGENTS.md, Traps).
  - Run shellcheck (`-x -S style`) on every file you touch before committing (journal, 2026-11-17 07:28), and every
    locked suite that reads the files you touch (journal, 2026-11-19 00:27): for the keys and mocks, at least
    `tests/test-kit-info.sh`, `tests/test-contract.sh`, `tests/test-pipeline-keys.sh` and `tests/test-pipeline-ship.sh`.
  - Config, policy files and hook registries are parsed with jq, `ka_unquote_to` and sed, never sourced or `eval`ed.
  - Synthetic data only. Env files and anything naming a deploy command are written with the file tools, at test time,
    under `$WORK`, never committed (journal, 2026-11-18 07:37). No test, fixture or commit message names the cloud
    provider, or spells git's hook-skipping flag (journal, 2026-11-15 22:06). Timestamps use `touch -d @<epoch>`, and no
    tracked file holds a twelve-digit run (`tests/test-clean.sh`; the settings backup's name exists only at run time).
  - Nothing kit-specific in any file this spec adds (R58; core AGENTS.md "Nothing kit-specific"). Old command names are
    written `/<prefix>-spec`.
  - Commit named paths only (`git add <files>`), never `-A` (journal, 2026-11-15 00:19).
  - A plan line's deps are written `deps (must merge first): …`, and verify is one backticked command on one line
    (journal, 2026-11-14 23:46 and 2026-11-17 00:02).

## Tasks

### T1: The install, tools and enable keys, and three functions
- `goal`: the twelve `KA_KEYS` rows as one block right after `REQUIRED_TOOLS` (see "Settled"), with design's defaults;
  `kit_probe_tool`, `kit_install_tool` and `kit_project_name` in `KA_FUNCTIONS`; `METRICS_FILE`'s description "one
  row per shipped spec"; the D-5 fixture lines
- `requirements`: the keys and functions R6-R12, R15, R16, R21, R22, R24, R26, R30, R31, R38, R43 and R46 read; R58
- `size`: M (about 150 lines: 12 rows, 2 changed lines, 24 fixture lines, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-install-keys.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/test-install-keys.sh` (new). The cases:
      - with no adapter, each key's default and kind through `kit-info get` and `kit-info --json`: `INSTALL_HOME` is
        `~/.local/share/agent-kit`, `INSTALL_BIN` `~/.local/bin`, `INSTALL_CODEX_RULES` `~/.codex/AGENTS.md`, the five
        list keys empty; `CHECK_TOOLS` is design's six items in order; `ENABLE_FILES` the two `templates/repo/` lines
        with `@CORE@` filled in; `ENABLE_EXCLUDES` `.agent/` and `/.claude/worktrees/`;
      - no default item holds a `|`, and every `CHECK_TOOLS` item is `<name> required|optional [note]`;
      - in a `$WORK` adapter: `{{KIT_NAME}}` resolves in `INSTALL_HOME`; an explicit `INSTALL_CODEX_RULES=` reads
        empty with source `adapter`; a `CHECK_TOOLS`, `ENABLE_FILES` and `ENABLE_EXCLUDES` line each come after the
        core's items, never instead of them;
      - `kit-info` lists the three new functions and `kit_tool_hint` as `- not defined` with no adapter, and as
        `adapter defined` for a `$WORK` kit whose `adapter.sh` defines them;
      - `kit-info health --no-verify` on that `$WORK` kit has no `FAIL adapter` line;
      - `METRICS_FILE`'s description is the new one.
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: the twelve lines, right after the
      `REQUIRED_TOOLS` line in each, in `KA_KEYS` order (D-5). The locked full-kit adapter sets `KIT_NAME=demo-kit`, so
      its `INSTALL_HOME` line is `~/.local/share/demo-kit`.
  - code (implementer): `lib/adapter.sh` (the twelve rows, the three names in `KA_FUNCTIONS`, `METRICS_FILE`'s
    description; no code).
- `deps` (must merge first): none. The first task of S4a, on main after S3c.
- `risk`: medium. `lib/adapter.sh` is the `adapter` risk path and every hook sources it, so this adds rows only. A
  fixture order that differs from `KA_KEYS` fails the locked `tests/test-kit-info.sh:68` and `:197`. A default holding
  `|` would split into list items (`ka_load`).

### T2: The mocks' install lines and files, and ADAPTER.md's section
- `goal`: the mock additions design's "Adapter keys" lists, all synthetic, and ADAPTER.md's "Install, tools and enable"
  section with every new key, function and the hooks file this spec reads
- `requirements`: R16, R22 (the kit's file), R31 (the mock's `kit_probe_tool`), R57 (ADAPTER.md), R58
- `size`: M (about 210 lines: mock lines and files about 60, ADAPTER.md about 50, a test of about 100)
- `milestones`: none
- `verify`: `bash tests/test-install-mocks.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/test-install-mocks.sh` (new). The cases:
      - each line T2 adds reads back on its mock through `kit-info get`, with source `adapter`; `CHECK_TOOLS`,
        `ENABLE_FILES` and `ENABLE_EXCLUDES` show the core's items, then the mock's;
      - every file the web mock's lines name exists. `hooks.json` is schema 1, names an executable script and uses
        an event design lists; `settings.json` is valid JSON with no `hooks` key and no `sandbox.enabled: false`;
      - `kit_probe_tool` (through `ka_call`) answers for the mock's tool and exits 3 for `git`; the workspace mock
        defines none of the three new functions;
      - both mocks as committed: `kit-info health --no-verify` has no `FAIL` line;
      - ADAPTER.md has `### Install, tools and enable`, a row for each of the twelve keys whose default cell matches
        `KA_KEYS`, the three functions and `kit_tool_hint`, and names `hooks/kit-hooks.json`.
    - `tests/mocks/web/kit/adapter.conf` (lines appended, D-1): `INSTALL_LINKS` (one `name|path` naming an executable
      file in the mock, e.g. `kit/guard.sh`), `INSTALL_RULES=@KIT@/kit/rules.md`, `INSTALL_SETTINGS=@KIT@/kit/settings.json`,
      one `INSTALL_SETTINGS_REMOVE` entry, `INSTALL_CLAUDE_DIR=@KIT@/kit/claude`, `INSTALL_HOOKS=@KIT@/kit/hooks.json`,
      one `CHECK_TOOLS` line (the mock's tool, optional), one `ENABLE_FILES` line (`@KIT@/kit/templates/review.md
      REVIEW.md`) and one `ENABLE_EXCLUDES` line.
    - `tests/mocks/web/kit/adapter.sh` (a function appended): `kit_probe_tool` for the mock's tool only, exit 3 for the
      rest.
    - New web mock files: `kit/settings.json`, `kit/rules.md`, `kit/hooks.json` (one PreToolUse entry, script
      `kit/hooks/mw-hook.sh`), `kit/hooks/mw-hook.sh` (executable, exits 0), `kit/claude/agents/mw-extra.md`,
      `kit/claude/skills/mw-extra/SKILL.md`, `kit/templates/review.md`.
    - `tests/mocks/workspace/kit/adapter.conf` (lines appended): an `INSTALL_HOME` that R7 accepts (e.g.
      `~/.local/share/mock-workspace-home`) and `INSTALL_CODEX_RULES=`.
  - code (implementer): `ADAPTER.md` (the section only).
- `deps` (must merge first): T1.
- `risk`: medium. Nearly every test reads the mocks, and Moab's preflight reads `kit-info health`, so both mocks must
  stay health-clean (the locked `tests/test-contract.sh:80,217`, `tests/test-kit-info.sh:171`). Additions only, never a
  changed line (D-1). `tests/test-contract.sh` copies the web mock's files without `-r`, so the new directories add
  "omitting directory" lines there; it still passes (journal, 2026-11-18 21:02).

### T3: The installer's shared helpers and the INSTALL_HOME safety check
- `goal`: `lib/install/common.sh` with `ki_expand` (`~/` to `$HOME`), `ki_tilde` (the `~/` form), `ki_safe_dir`
  (R7), `ki_warn` (collects warnings for the summary) and `ki_die` (names the reason, exits 1)
- `requirements`: R2 (the refusal's form), R7 [PROPERTY] (at the function level)
- `size`: M (about 160 lines: `common.sh` about 50, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-install-common.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-common.sh` (new). The cases:
    - `ki_expand` and `ki_tilde` are inverses on paths under `$HOME`, and leave other absolute paths alone;
    - `ki_safe_dir` refuses `~`, `~/a`, each shared directory (`~/.claude`, `~/.codex`, `~/.config`, `~/.local`,
      `~/.local/share`, `~/.local/bin` and the given `INSTALL_BIN`), any path outside `$HOME`, and the same reached
      through `..` or a symlink; accepts a missing path, an empty directory and an earlier install (holding
      `core/VERSION` and `kit/adapter.conf`); refuses a non-empty directory without them;
    - [PROPERTY] over generated paths (random depth, `..`, `.`, double slashes, trailing slashes, symlinked parents),
      `ki_safe_dir` never accepts a path that resolves to `$HOME`, an ancestor of it, a shared directory or an ancestor
      of one;
    - `ki_die` exits 1 and prints the reason on stderr; `ki_warn` lines come back in order;
    - sourcing the file twice prints nothing and changes nothing.
  - code (implementer): `lib/install/common.sh` (new; functions only, nothing runs when sourced).
- `deps` (must merge first): none.
- `risk`: high. `ki_safe_dir` is all that stands between a misconfigured `INSTALL_HOME` and removing a home directory
  (design, Failure modes). It must resolve paths without following a symlink out of `$HOME`, and fail closed when it
  can't resolve one.

### T4: Placing agents and skills, the manifest and the prune
- `goal`: `lib/install/place.sh` with `ki_place` (design's State machine, four destination rows), `ki_prune` (its three
  prune rows) and the manifest (`<sha256> <path>`, the path everything after the first space, rewritten sorted)
- `requirements`: R18 [PROPERTY], R19, R20 [PROPERTY], R15 (`.md` rendered, other files copied: the caller's
  content, placed the same way)
- `size`: L (about 250 lines: `place.sh` about 90, a test of about 160). Not split: the campaign fixes the ids, and each
  id is its tests and then its code (D-2).
- `milestones`: none
- `verify`: `bash tests/test-install-place.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-place.sh` (new). The cases:
    - the four destination rows: missing, equal, differs and matches the manifest (overwritten), differs and matches
      nothing (kept, listed, the old line kept);
    - the three prune rows: missing (dropped); unedited under `~/.claude/agents/` or `~/.claude/skills/` (deleted, the
      skill directory removed when left empty); edited or outside those two (kept, listed every time);
    - manifest paths with spaces read and written correctly (R19), and the web kit's format read as it is;
    - [PROPERTY] R18: over random sequences of install, edit, install, an edited file is never overwritten;
    - [PROPERTY] R20: prune never deletes an edited file, a file outside the manifest, or a file outside the two
      directories.
  - code (implementer): `lib/install/place.sh` (new). It sources `lib/install/common.sh`.
- `deps` (must merge first): T3.
- `risk`: high. It overwrites and deletes files in the user's `~/.claude`. The hash is the only proof a file is ours,
  so a parse error in the manifest must keep files, never delete them.

### T5: Hook registration and the sandbox's fail-closed flag
- `goal`: `lib/install/hooks.sh` with `ki_hooks_json` (groups from `hooks/kit-hooks.json`, then `INSTALL_HOOKS`, as
  R22 says, and R23's refusals) and `ki_sandbox_fail_closed` (R25)
- `requirements`: R22, R23 [PROPERTY], R25
- `size`: M (about 200 lines: `hooks.sh` about 70, a test of about 130)
- `milestones`: none
- `verify`: `bash tests/test-install-hooks.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-hooks.sh` (new). The cases:
    - from the real `hooks/kit-hooks.json` and the web mock's `hooks.json`: one group an entry, the core's before the
      kit's within an event, no `matcher` key when it's null, an absolute command path into `INSTALL_HOME` (`core/hooks/…`
      for the core's, the kit-relative path for the kit's), `timeout` only when not null (`format-and-lint`'s 120);
    - `needs`: on the workspace mock (no `VERIFY_STAMP`, no `FORMATTERS`) the two stop gates and `format-and-lint` are
      skipped and reported by id; on the web mock all five register;
    - refusals, from `$WORK` files: another schema; a missing script; a script that isn't executable; an event outside
      design's list; `PermissionRequest`; a script `hooks/hawthorne-*.sh`; a timeout of 0, -1, 1.5 or text;
    - [PROPERTY] R23: over generated entries, the output never holds `PermissionRequest` or a `hawthorne-` path;
    - R25: a stub `bwrap` that works gives `true`, one that fails or is missing gives `false` with a warning, and off
      Linux (a `uname` stub) `true` without probing.
  - code (implementer): `lib/install/hooks.sh` (new). It sources `lib/install/common.sh` and reads the needs with
    `ka_val`.
- `deps` (must merge first): T2, T3.
- `risk`: high. Registration decides which guards run in every session. A guard silently left out is fail-open, and a
  Hawthorne hook registered outside a run would answer the user's prompts (core AGENTS.md). Fails closed on anything
  it can't parse.

### T6: The settings layers and the merge
- `goal`: `templates/settings.json` (design's base), `lib/install/settings.sh` (`ki_settings_layers`,
  `ki_settings_merge`) and `lib/install/settings.jq` (design's merge sketch, with the `ours` filter, `firsts` and
  `$rm`)
- `requirements`: R21, R24, R26 (the merge; the backup is T12's), R27 [PROPERTY], R28, R29 (the settings half)
- `size`: L (about 300 lines: the template 20, `settings.sh` about 60, `settings.jq` about 50, a test of about 170). Not
  split, for the reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-install-settings.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-settings.sh` (new). The cases:
    - R21: the base, the web mock's layer and the generated layer combine; the kit's permission and sandbox lists add
      to the base's; the `Edit` denies are in `~/` form; `failIfUnavailable` and `hooks` come from the generated
      layer only;
    - R24: a kit layer that isn't JSON, sets `sandbox.enabled: false`, or has `hooks` is refused;
    - R26: lists are unions; the user's `sandbox.enabled: false` is kept; groups under `INSTALL_HOME` in absolute and
      `$HOME/` form are dropped; the result is the core's groups, the kit's, then the user's, de-duplicated with the
      first kept; `INSTALL_SETTINGS_REMOVE` entries are removed; other keys take the new value;
    - R28: a broken `settings.json` is refused and left byte-identical;
    - [PROPERTY] R27: for generated user settings (random permission rules, sandbox entries and hook groups, some under
      `INSTALL_HOME`), every user entry survives except the two allowed removals;
    - merging the result again gives the same bytes.
  - code (implementer): `templates/settings.json`, `lib/install/settings.sh`, `lib/install/settings.jq` (all new).
    `settings.sh` sources `lib/install/hooks.sh` for the generated layer.
- `deps` (must merge first): T2, T5.
- `risk`: high. It merges the user's real `~/.claude/settings.json`: a dropped permission rule or hook group is lost
  config, and a dropped deny is a loosening. R27's property is the guard. Every list stays a union, and a kit can only
  add (design, Authorization).

### T7: The shared-rules block
- `goal`: `lib/install/block.sh` with `ki_put_block` (R11's markers as whole lines, R13, R14; replaced where it is, or
  appended after exactly one blank line; see "Settled")
- `requirements`: R11 (the markers), R13 [PROPERTY], R14, R29 (the block half)
- `size`: M (about 170 lines: `block.sh` about 50, a test of about 120)
- `milestones`: none
- `verify`: `bash tests/test-install-block.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-block.sh` (new). The cases:
    - a missing file is created holding only the block; a file with text gets one blank line, then the block;
    - a second put replaces the block and leaves the file otherwise byte-identical;
    - another kit's block, before or after ours, is kept as it is; a file never holds two of ours;
    - a lone begin marker, a lone end marker, and an end before a begin: the file untouched, a warning, exit 0;
    - markers inside a line don't count;
    - [PROPERTY] R13: for random surrounding text (blank lines, trailing spaces, no final newline included), the text
      outside survives byte for byte across three puts, with exactly one blank line before the block.
  - code (implementer): `lib/install/block.sh` (new).
- `deps` (must merge first): T3.
- `risk`: medium. It edits the user's `~/.claude/CLAUDE.md` and Codex rules file. The old awk dropped everything after a
  lone begin marker (design, Failure modes); this must never truncate.

### T8: The rules files' checks, order and Codex contents
- `goal`: `lib/install/rules.sh` with `ki_rules_check` (R10), `ki_rules_order` (the core's rules other than
  `CORE-RULES.md` by name, the `INSTALL_RULES` files in order, then `CORE-RULES.md`) and `ki_block_body` (the Claude
  body of `@<~/ path>` imports, or the Codex body of the files' contents, in the same order)
- `requirements`: R10, R11 (the order), R12 (the contents)
- `size`: M (about 160 lines: `rules.sh` about 50, a test of about 110)
- `milestones`: none
- `verify`: `bash tests/test-install-rules.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-rules.sh` (new). The cases:
    - R10: an `INSTALL_RULES` path that doesn't exist, lies outside the kit directory (directly, through `..`, or
      through a symlink), or has the name of a core rules file is refused, naming the path;
    - the order, with the real `rules/` and the web mock's `rules.md`, and with a `$WORK` core holding two
      non-CORE rules (by name) and a kit with two files (their order);
    - the Claude body is one `@` line a file, in `~/` form under `$HOME`;
    - the Codex body is the files' contents in the same order, and holds no `@` import line.
  - code (implementer): `lib/install/rules.sh` (new). It sources `lib/install/common.sh`.
- `deps` (must merge first): T2, T3.
- `risk`: low-medium. A wrong order changes which rules a session reads last. R10 keeps the installer from reading files
  outside the kit.

### T9: `kit-info tools`: the probes, the hints and the report
- `goal`: `lib/install/tools.sh` with the `CHECK_TOOLS` reader (a later item for a name replaces an earlier one),
  `ki_probe` (`kit_probe_tool` first; on exit 3 or no function, R32's core probes, each under `timeout`), `ki_hint`
  (`reinstall_hint`, which asks `kit_tool_hint` first, plus the core's own lines for its six tools) and
  `ki_tools_run` (design's output shape, R34's closing lines and exit codes). In `bin/kit-info`, the `tools [--install]`
  dispatch, its header lines and the `sed -n` range, and AGENTS.md's `kit-info` range.
- `requirements`: R30, R31 (probe and hint), R32, R34, R57 (`kit-info`'s range)
- `size`: L (about 290 lines: `tools.sh` about 100, `bin/kit-info` about 8, AGENTS.md 1, a test of about 180). Not
  split, for the reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-tools-check.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-tools-check.sh` (new), on both mocks, with stub tools first on PATH. The cases:
    - every status: `ok`, `MISSING`, `BROKEN`, and `-` for an optional tool that's absent or broken;
    - a probe that hangs is reported as a timeout (`KI_TOOL_TIMEOUT=1`);
    - gitleaks older than 8.19 is `BROKEN` with the reason; semgrep whose `--version` fails is `BROKEN`;
    - bwrap: a stub that can't run a trivial sandbox is `BROKEN` on Linux, and the row is skipped off Linux (a `uname`
      stub);
    - the web mock's `kit_probe_tool` answers for its tool, and its exit 3 falls back to the core's probe for `git`;
    - a kit `CHECK_TOOLS` line for `semgrep required` makes semgrep's absence count;
    - R34: `Needs attention: <names>` and exit 1, or `All required tools work.` and exit 0; the header line and the
      row format;
    - nothing is written: `$HOME` and the cwd are unchanged;
    - `kit-info --help` lists `kit-info tools`, still ends on its Exit line, and AGENTS.md's range prints exactly it.
  - code (implementer):
    - `lib/install/tools.sh` (new). It sources `lib/verify/tools.sh` and `lib/verify/scan.sh` for the gitleaks and
      semgrep probes, and copies neither (see "Settled");
    - `bin/kit-info`: the `tools` dispatch, loading `lib/install/tools.sh` only there; header lines before `# The
      adapter:`; the range;
    - `AGENTS.md`: the `kit-info` help range only.
- `deps` (must merge first): T2.
- `risk`: medium. `bin/kit-info` gates Moab's preflight and Hawthorne's start through `health`, so the new branch must
  change nothing else (the locked `tests/test-kit-info.sh`, `tests/test-slots-kit-info.sh:378-387`). A probe runs a
  binary from PATH, so each runs with stdin from `/dev/null` and a timeout.

### T10: `kit-info tools --install`, and the PATH-order check
- `goal`: in `lib/install/tools.sh`, `ki_install` (`kit_install_tool` first; then the core's: gitleaks at
  `GITLEAKS_VERSION`, default 8.24.0, from its release into `INSTALL_BIN` on Linux x64 or arm64, else the hint;
  semgrep through `uv`, else `pipx`, else `pip --user`; the rest print their install command, with `sudo` written but
  never run), the `--install` branch of `ki_tools_run` (`INSTALL_BIN` first on PATH for its probes, a re-probe,
  `INSTALLED` or the hint) and R35's check on the user's own PATH
- `requirements`: R31 (install), R33, R35
- `size`: M (about 210 lines: `tools.sh` about 70 more, a test of about 140)
- `milestones`: none
- `verify`: `bash tests/test-tools-install.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-tools-install.sh` (new), on both mocks. The cases:
    - a stub `curl` serving a tarball built in `$WORK` (holding a stub gitleaks): gitleaks becomes `INSTALLED`, in
      `INSTALL_BIN`, from the pinned version's URL; `GITLEAKS_VERSION` changes the URL;
    - stub `uv`, and with `uv` absent stub `pipx`: semgrep becomes `INSTALLED`;
    - off Linux, or on another architecture (a `uname` stub): the hint only, and `curl` is never called;
    - a failing install leaves the tool `MISSING` or `BROKEN` with its hint, and the rest go on;
    - the web mock's `kit_install_tool` installs its tool; its exit 3 falls back to the core;
    - a `sudo` stub that records calls is never called;
    - nothing is written outside `INSTALL_BIN` and the stub managers' directories (a before and after listing of
      `$HOME`);
    - R35: an old gitleaks first on the user's PATH and a working one in `INSTALL_BIN`: the reorder line, and the
      tool counts under Needs attention.
  - code (implementer): `lib/install/tools.sh` (T9's file: `ki_install`, the `--install` branch, R35). Under D-3 B
    only: the `TOOLS_CHECK_CMD` default in `lib/adapter.sh`, its line in `tests/fixtures/kit-info-defaults.tsv` and
    its ADAPTER.md row.
- `deps` (must merge first): T9.
- `risk`: medium. It downloads and writes binaries: only gitleaks' release URL at the pinned version and uv's own
  installer, as today (design, Security), and never with sudo. A test that reached the network would be a bug, so
  every downloader is a stub.

### T11: The installer's flags, check phase and staged copy
- `goal`: `tools/kit-install.sh` with its header as `--help`, the flags (`--print-settings`, `--help`; anything else
  exits 2), every step of design's check phase (with `KIT_ADAPTER` unset before the adapter is read, R1), and the write
  phase's first two steps: the staged copy and swap (R6) and the config directory with its two policy files
- `requirements`: R1, R2, R3, R4, R6, R7 [PROPERTY] (wired in), R8 (the refusal), R10, R15 (the dry render and the key
  rule), R17, R22-R24 and R28 (wired into the check phase)
- `size`: L (about 300 lines: the script's first part about 110, a fixture helper about 50, a test of about 140). Not
  split, for the reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-install-check.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/install-fixtures.sh` (new, sourced, not run by `tests/run.sh`). It builds a scratch kit directory in
      `$WORK` from this repo's shipped directories as `core/` and a `cp -R` of a mock's `kit/`, and puts the stubs
      first on PATH. T12 sources it and can't edit it, so it covers both mocks and every stub from the start;
    - `tests/test-install-check.sh` (new). The cases:
      - `--help` prints the header and exits 0; an unknown flag exits 2;
      - refusals that write nothing (a listing of `$HOME` before and after): root (an `id` stub), `CLAUDECODE` set, a
        `REQUIRED_TOOLS` item off PATH, an adapter with a `FAIL adapter` line, a `KIT_NAME` of `..` or `Bad Name`,
        each unsafe `INSTALL_HOME` (a few cases; the property is T3's), a link path holding a regular file, a bad
        `INSTALL_RULES`, a destination collision (a kit agent with a rendered agent's name), a template that won't
        render, a broken hooks file, a bad kit settings layer, a broken `settings.json`;
      - `$KIT_ADAPTER` pointing at another kit is ignored;
      - the R15 key rule in the dry render: the web mock's `AGENT_PLANNER=mw-planner` and `SKILL_STATUS=mw-status`
        name their destinations, and a template with no key keeps its name;
      - `--print-settings` prints valid JSON equal to `ki_settings_merge`'s and writes nothing (R3);
      - a fresh run creates `INSTALL_HOME` as a copy of the kit directory, the config directory and its two policy
        files with one-line headers; a second run keeps edited policy files;
      - a copy that fails halfway (an unreadable file in the kit) leaves the earlier install whole, and no sibling
        staging directory is left behind.
  - code (implementer): `tools/kit-install.sh` (new; header, flags, check phase, write steps 1-2). Until T12 it ends
    after step 2; its hand-off says so.
- `deps` (must merge first): T2, T3, T5, T6, T8.
- `risk`: high. It's the entry point, and every refusal must come before the first write (R2). The swap removes the old
  install only through `ki_safe_dir`'s answer. An agent session has `CLAUDECODE` set, so the refusal also keeps a
  run from installing over the user's real setup; the sandbox is the backstop (design, Authorization).

### T12: The installer's write phase, summary and tools report
- `goal`: in `tools/kit-install.sh`, write steps 3-9 of design's sequence: the links (R8's warnings), the rules
  rendered with the installed core's `kit-info render` (R9), agents and skills placed and pruned with the manifest, the
  settings backed up and written through a temp file, the two blocks (`INSTALL_CODEX_RULES` empty leaves Codex alone),
  the summary (R5), then the installed copy's `kit-info tools` as a report whose exit never changes the installer's
  (R36)
- `requirements`: R5, R8, R9, R11, R12, R15, R16, R18-R20 (wired in), R26 (the backup), R29 [PROPERTY], R36
- `size`: L (about 240 lines: the script about 60 more, a test of about 180). Not split, for the reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-install.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install.sh` (new), on both mocks, sourcing `tests/install-fixtures.sh`. The
    cases:
    - a fresh install: every core `bin/*` and the web mock's `INSTALL_LINKS` item linked in `INSTALL_BIN`; the rules
      rendered with `@KIT@` as the installed path; agents and skills at R15's names, rendered, non-`.md` files copied;
      the mock's `claude/` placed as it is (R16); `settings.json` with the hooks registered or reported skipped; the
      block in `~/.claude/CLAUDE.md` and, on the web mock, in `~/.codex/AGENTS.md`; on the workspace mock, no Codex
      file; the summary's sections; the tools report last;
    - R8: a symlink pointing outside `INSTALL_HOME` replaced with a warning; `INSTALL_BIN` off PATH warned;
    - an existing `settings.json`: a timestamped backup next to it, and the merged result;
    - a renamed agent key between two installs: the old file pruned; an edited one kept and listed in the summary;
    - an edited placed file kept and listed (R18, wired);
    - a tools report that ends with Needs attention doesn't change the installer's exit 0;
    - [PROPERTY] R29: two installs leave `settings.json`, both block files, the manifest and every placed file
      byte-identical (backups aside), on both mocks.
  - code (implementer): `tools/kit-install.sh` (T11's file: write steps 3-9). It sources `lib/install/place.sh`,
    `block.sh` and `rules.sh`.
- `deps` (must merge first): T4, T7, T10, T11.
- `risk`: high. It writes the user's settings, CLAUDE.md and agents, and R29 is the guard against drift. After the
  check phase only I/O can fail, so the summary must name the step that did and a re-run must finish the job.

### T13: The repo templates and the pre-commit hook
- `goal`: `templates/repo/AGENTS.md` (the web kit's template made generic: "the kit's rules", `/{{SKILL_ONBOARD}}`),
  `templates/repo/CLAUDE.md` (`@AGENTS.md`) and `templates/repo/pre-commit` (the web kit's hook with
  `__CONFIG_ENV_FILES__` and the `{{KIT_NAME}}: kit-info tools --install` hint), from design's "Enable"
- `requirements`: R38 (the templates render), R41 (the hook's template), R42
- `size`: L (about 240 lines: three templates about 100, a test of about 140). Not split, for the reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-enable-templates.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-enable-templates.sh` (new). The cases:
    - each template renders with `kit-info render` for both mocks: exit 0, no `{{` left; AGENTS.md names the mock's
      onboard skill and still holds `__PROJECT__` and `__SPECS__`; CLAUDE.md holds `@AGENTS.md`;
    - the hook, rendered and with `__CONFIG_ENV_FILES__` filled by the test, in a scratch repo: a staged `.env` and
      `keys.env` refused; `.env.example`, `.env.sample`, `x.template` and the filled config `.env` path allowed (as
      fixed strings: a regex-looking path doesn't match others); gitleaks missing warns and passes; too old refuses; a
      stub gitleaks finding refuses;
    - shellcheck on the rendered hook when shellcheck is on PATH (`tests/run.sh` doesn't cover `templates/`).
  - code (implementer): `templates/repo/AGENTS.md`, `templates/repo/CLAUDE.md`, `templates/repo/pre-commit` (all
    new; the web kit's `lib/templates/` read only).
- `deps` (must merge first): none.
- `risk`: medium. The pre-commit hook is a secret guard in every enabled repo: it must refuse what the web kit's
  refuses, and only a missing gitleaks may pass with a warning (R42). Env-file fixtures are written by the test at run
  time; the test never commits with hooks skipped.

### T14: `tools/kit-enable.sh`
- `goal`: `tools/kit-enable.sh` (header as `--help`): repo and workspace mode (R37), `ENABLE_FILES` written only when
  missing with `__PROJECT__` and `__SPECS__` filled (R38), the CLAUDE.md note (R39), BASE_BRANCH (R40), the hook and
  `core.hooksPath` in each repo (R41), the excludes with `# <KIT_NAME>` lines (R43), staging and the report (R45)
- `requirements`: R37, R38, R39, R40, R41, R43, R44 [PROPERTY], R45
- `size`: L (about 330 lines: the script about 130, a test of about 200). Not split, for the reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-enable.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-enable.sh` (new). The cases:
    - repo mode on the web mock: the marker, AGENTS.md (`__PROJECT__` from `kit_project_name` when a `$WORK` kit
      defines it, else the root's basename), CLAUDE.md, the mock's `REVIEW.md`, the hook (executable) and
      `core.hooksPath`, the excludes with `# mock-web-kit` lines, the created files staged, nothing committed, the
      report ending "nothing is committed";
    - a kit `ENABLE_FILES` entry for `AGENTS.md` replacing the core's;
    - CLAUDE.md without `@AGENTS.md` left alone, with a note (R39);
    - no `main`, `master` or `origin/HEAD`: `BASE_BRANCH=<current>` appended to the first `REPO_CONFIG` file, with a
      note (R40);
    - a foreign `core.hooksPath` left alone, with a note;
    - an exclude already in `.gitignore` not added again;
    - refusals that write nothing: not a repo, a linked worktree, no entry writing the marker, a template that won't
      render;
    - workspace mode on the workspace mock: the root's files at the root, the hook and excludes in each repo, nothing
      staged at the root, the BASE_BRANCH skip noted;
    - [PROPERTY] R44: a second run changes no file, and every file that existed before is byte-identical.
  - code (implementer): `tools/kit-enable.sh` (new). It sources `lib/adapter.sh`, `lib/common.sh` (`kc_repos`) and
    `lib/install/common.sh`.
- `deps` (must merge first): T2, T3, T13.
- `risk`: medium. It writes into the user's repos and their git config. A file that exists is never touched (R44),
  and nothing is committed. The workspace shape is a guess from the mock (D-1 accepted it).

### T15: `kit-metrics` for one repo
- `goal`: `bin/kit-metrics` (header as `--help`): `log <slug> [review_minutes] [escaped_defects]` in repo mode (R46,
  R47: base to `<BRANCH_PREFIX><slug>`, the change level, the confirmed findings, zeros and a warning without the
  branch), its refusals (R48, R49) and `show` (R50); AGENTS.md's `kit-metrics` range
- `requirements`: R46, R47 (one repo), R48, R49, R50, R57 (`kit-metrics`' range)
- `size`: M (about 210 lines: the script about 80, AGENTS.md 1, a test of about 130)
- `milestones`: none
- `verify`: `bash tests/test-metrics.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-metrics.sh` (new), on the web mock. The cases:
    - a row's columns from a fixture ship branch, change report and review file, under the web kit's header;
    - no change report: `unknown`; no review file: 0;
    - a missing branch: zeros and a warning;
    - a bad slug or a bad number: exit 2, nothing written;
    - outside a kit repo: exit 1 naming `ENABLE_HINT`;
    - `show` with and without a file, writing nothing (`no metrics yet`);
    - `--help` prints the header, and AGENTS.md's `kit-metrics` range prints exactly it.
  - code (implementer): `bin/kit-metrics` (new); `AGENTS.md` (the `kit-metrics` help range only).
- `deps` (must merge first): none.
- `risk`: low. It writes one CSV file in the main checkout. The slug rule keeps commas out of the row.

### T16: `kit-metrics` in workspaces and linked worktrees
- `goal`: in `bin/kit-metrics`, the sum over every repo that has the branch (`kc_repos`), the workspace root's metrics
  file, and a linked worktree writing to the main checkout's file
- `requirements`: R46 (the main checkout or the workspace root), R47 (summed over repos)
- `size`: S (about 110 lines: the script about 20 more, a test of about 90)
- `milestones`: none
- `verify`: `bash tests/test-metrics-workspace.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-metrics-workspace.sh` (new). The cases:
    - the workspace mock with two repos on the branch and one without: one row, the two summed, the third skipped;
    - no repo with the branch: zeros and a warning;
    - from a linked worktree of the web mock repo: the row lands in the main checkout's file, and nothing in the
      worktree.
  - code (implementer): `bin/kit-metrics` (T15's file). If T15's code already passes, there is nothing to change, and
    the hand-off says so.
- `deps` (must merge first): T15.
- `risk`: low.

### T17: MIGRATION.md
- `goal`: `MIGRATION.md` at the root, from design's draft: R51's six sections, re-checked against what S1 to S3
  shipped (`KA_KEYS` and `KA_FUNCTIONS` as they are now), with D-3's answer in the `TOOLS_CHECK_CMD` row
- `requirements`: R51, R52, R53, R58
- `size`: L (about 260 lines: MIGRATION.md about 130, a fixture about 20, a test of about 110). Not split, for the
  reason in T4.
- `milestones`: none
- `verify`: `bash tests/test-migration.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/fixtures/keys-0.2.3.tsv` (new): 0.2.3's `KA_KEYS` names and defaults, and its four `KA_FUNCTIONS`,
      captured once from the 0.2.3 commit, so the test needs no git history;
    - `tests/test-migration.sh` (new). The cases:
      - R51's six section headings;
      - every `KA_KEYS` key not in the fixture has a row whose default is exactly `KA_KEYS`', and so does every key
        whose default changed against it (`SKILL_STATUS`);
      - every `AGENT_*` and `SKILL_*` key is in the renamed table with its 0.3.0 default;
      - every `KA_FUNCTIONS` name not among 0.2.3's four is listed;
      - no `RECONCILE` marker, and no `/web-` or kit name (`tests/test-clean.sh` covers the rest).
  - code (implementer): `MIGRATION.md` (new).
- `deps` (must merge first): T2, T10.
- `risk`: low for the code, medium for the release: both kits adopt 0.3.0 by this file, and a missing key row is a
  silent default for the work kit, which nobody here can see.

### T18: The release files: VERSION, CHANGELOG, .gitattributes, README and AGENTS.md
- `goal`: `VERSION` 0.3.0; `CHANGELOG.md`'s `## 0.3.0 (<date>)` covering all six specs, written from the stage merge
  commits (see "Settled"); `.gitattributes` with `docs/specs/ export-ignore`; README's layout and "Working on it";
  AGENTS.md's line each for kit-install, kit-enable and release-check
- `requirements`: R54, R55, R57
- `size`: M (about 180 lines: CHANGELOG about 50, README about 20, AGENTS.md about 5, a test of about 100)
- `milestones`: none
- `verify`: `bash tests/test-release-files.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-release-files.sh` (new). The cases:
    - `VERSION` is `0.3.0`; `CHANGELOG.md` has `## 0.3.0 (` with a date and no `## Unreleased`;
    - `.gitattributes` export-ignores `docs/specs/`, and `git archive HEAD` of a scratch clone leaves it out;
    - README's layout names `tools/kit-install.sh`, `tools/kit-enable.sh`, `tools/release-check.sh`, `lib/install/`,
      `templates/settings.json`, `templates/repo/`, `bin/kit-metrics` and `MIGRATION.md`;
    - AGENTS.md's `kit-info` and `kit-metrics` ranges print exactly each one's `--help`, and AGENTS.md names
      kit-install, kit-enable and release-check;
    - in a vendored copy (a `MANIFEST`, no git), the checks on unshipped files are skipped with a note.
  - code (implementer): `VERSION`, `CHANGELOG.md`, `.gitattributes` (new), `README.md`, `AGENTS.md` (the three lines).
- `deps` (must merge first): T12, T14, T16, T17, T20.
- `risk`: medium. `VERSION` and the CHANGELOG entry gate `make-release.sh`, and `.gitattributes` changes what ships.
  The locked tests that read `docs/specs` build their own in `$WORK`, so a release without it still passes; T19 proves
  that.

### T19: `tools/release-check.sh`, and the release check run
- `goal`: `tools/release-check.sh` (R56, design's eight steps), then the run of it as the evidence
- `requirements`: R56
- `size`: S (about 80 lines; no test of its own)
- `milestones`: none
- `verify`: `tools/release-check.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): none. Running it is the evidence, quoted in the hand-off (tasks.md).
  - code (implementer): `tools/release-check.sh` (new).
- `deps` (must merge first): T18.
- `risk`: low for the code; it writes only in its scratch directory and never `dist/` in the repo. Its run includes
  the release's own `tests/run.sh` through `sync-core.sh`, so the verify is about 50 minutes: run it in the background
  (journal, 2026-11-15 08:37). It installs into a scratch `HOME` only.

### T20: S4b review findings F3, F4 and F5 (core-install D-4, D-5, D-7)
Added at the 2026-11-22 check-in. The S4b review of T1-T12 (`.agent/review/ship/core-workflow-s4b-core-install.md`)
confirmed these three with repros; the user decided each, and requirements.md and design.md now say so. S4c runs it
first, so T18's CHANGELOG and S4c's review include it.
- `goal`:
  - F3 (D-4: A): `INSTALL_SETTINGS_REMOVE` items apply to the user's file (`$o`) only, before the union, so no entry of
    the core's base, the kit's `INSTALL_SETTINGS` or the generated layer can be removed (R26);
  - F5 (D-5: A): `ki_safe_dir` refuses an `INSTALL_HOME` that is, holds or is inside `~/.config/<KIT_NAME>`,
    `~/.claude/agents` or `~/.claude/skills` (R7). The `KIT_NAME` match is already in S4b's F8 fix (cac3d19,
    `lib/install/common.sh` `ki_safe_dir`'s third argument); keep it, and test it here as R7;
  - F4 (D-7: A): a hook command's path is bare, and single-quoted only when it holds a character outside
    `[A-Za-z0-9._/+@-]`; the check phase refuses an `INSTALL_HOME` holding a single quote; `ours` matches both forms
    (R22, R26).
- `requirements`: R7, R22, R26, R27
- `size`: M (about 160 lines: code about 30, a test of about 130)
- `milestones`: none
- `verify`: `bash tests/test-install-review-s4c.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-install-review-s4c.sh` (new), under a throwaway `HOME` like
    `tests/test-install-review-s4b.sh`, on both mocks where it applies. The cases, from the review's repros:
    - r5: a remove item naming `Read(~/.ssh/**)` or the generated `Edit(<INSTALL_HOME>/**)` deny leaves both in
      `--print-settings`; a remove item naming an entry only in the user's file still removes it;
    - r9: `INSTALL_HOME=~/.config/<KIT_NAME>`, `~/.claude/agents/x` and `~/.claude/skills` each exit 1 and write
      nothing, and a second install leaves `deny-commands`, `allow-commands` and the manifest as they were;
    - r8: an `INSTALL_HOME` holding another kit's install (another `KIT_NAME`) exits 1 and removes nothing;
    - r7: with a space in `HOME`, every registered command is single-quoted, and running it from `bash -c` reaches the
      script (not 127); without one, every command is the bare path, byte for byte as before; a second install leaves
      one group per hook, not two (`ours` matched the quoted form); a `HOME` holding a `'` exits 1 and writes nothing.
  - code (implementer): `lib/install/settings.jq` and `lib/install/settings.sh` (T6's), `lib/install/common.sh`
    (T3's), `lib/install/hooks.sh` (T5's), and `tools/kit-install.sh` (T11-T12's) only if the check phase needs a call.
    No existing `tests/test-*.sh` is edited (D-1); the locked bare-form assertions in `tests/test-install-hooks.sh`
    must keep passing unchanged.
- `deps` (must merge first): T12.
- `risk`: medium. It changes the merge and the guard registration, both on every install. A wrong `ours` doubles the
  hook groups or drops the user's own; the r7 and second-install cases are there for that.

## Files more than one task edits

Each of these is edited by one task at a time, in this order, and each later task adds to what the earlier one left.

| file | tasks, in order | what each adds |
|---|---|---|
| `lib/install/tools.sh` | T9, T10 | T9: the `CHECK_TOOLS` reader, `ki_probe`, `ki_hint`, `ki_tools_run` without `--install`. T10: `ki_install`, the `--install` branch, R35's check |
| `tools/kit-install.sh` | T11, T12 | T11: the header, the flags, the check phase, write steps 1-2. T12: write steps 3-9 |
| `bin/kit-metrics` | T15, T16 | T15: the script for one repo, its header. T16: the workspace sum and the main-checkout path |
| `AGENTS.md` | T9, T15, T18 | T9: the `kit-info` help range. T15: the `kit-metrics` help range. T18: a line each for kit-install, kit-enable and release-check |

Under D-3 B only, T10 also edits `lib/adapter.sh` (after T1), `tests/fixtures/kit-info-defaults.tsv` (after T1) and
`ADAPTER.md` (after T2).

Every other file has one owner. `lib/adapter.sh` and the D-5 fixtures are T1's; the mocks and ADAPTER.md are T2's;
`lib/install/common.sh` (T3), `place.sh` (T4), `hooks.sh` (T5), `settings.sh` and `settings.jq` (T6), `block.sh`
(T7), `rules.sh` (T8), `tests/install-fixtures.sh` (T11), `templates/settings.json` (T6) and `templates/repo/` (T13)
have one owner each, and later tasks source them without editing them, except T20 (added 2026-11-22), which edits `common.sh`, `hooks.sh`, `settings.sh` and
`settings.jq` after their owners merged. Parallel-capable tasks (T3 with T1-T2; T7 and
T8 with T4-T6; T9-T10 with T3-T8; T13 and T15 with each other) share no file. No task edits `lib/hawthorne/`,
`lib/moab/`, `lib/status/`, `hooks/`, `lib/kit-*.sh`, `lib/common.sh`, `lib/slots*`, `lib/verify/`, the three release
tools, or any existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` or `tests/stub-claude.sh` (D-1). Each task's
test is its own new file.

## Estimate per stage

This is an estimate, not a measurement. It rests on the journal's last week of nights: S3a and S3b tasks took 30-50
min each (test-writer 6-22 min, implementer 2-8 min, `agent-verify fast` about 20-22 min, 1227-1344 s of
`tests/run.sh`), and a night has about 20 min of startup. This spec's tasks carry more code than S3b's, and twelve new
test files (the installer's the heaviest) should grow `fast` to about 25-27 min by T12, so it uses 40 min for an S or M
task and 50 min for an L one. T19 is 70 min, since its verify runs the suite twice. A spec's wrap-up is 1.8-2.6 h:
`full` about 25 min, a review with Codex 40-85 min (fast alongside it runs at about double), the verifier about 15 min,
and one fix round about 30 min (S2f, S2g, S3c).

| stage | tasks | estimate | against the 8 h cap |
|---|---|---|---|
| S4a as approved | T1-T12: 5 L, 7 S/M | 8.8 h + 0.3 h startup = **about 9.2 h**; with this spec's wrap-up, 11.0-11.8 h | **does not fit.** It will checkpoint near T10, and T11 and T12 (about 1.7 h) roll over. The installer's end-to-end exit criterion fails |
| S4b as approved | T13-T19 + the wrap-up | 5.6 h + 0.3 h + 1.8-2.6 h = **7.7-8.5 h** | at or over the cap before it takes T11 and T12; with them, 9.4-10.2 h |
| S4a, D-31 A | T1-T10 | 7.2 h + 0.3 h = **about 7.5 h** | fits, with little margin. If T10 doesn't, it moves to S4b ahead of T12 at no other cost |
| S4b, D-31 A | T11-T16 + a review of the installer (T1-T12) | 4.6 h + 0.3 h + 1-1.5 h = **5.9-6.4 h** | fits |
| S4c, D-31 A | T17-T19 + the spec's wrap-up | 2.7 h + 0.3 h + 1.8-2.6 h = **4.8-5.6 h** | fits; slack for a second fix round |

So T1-T12 plus the spec's wrap-up does not fit S4a, by about 3-4 h, and T1-T12 alone overruns by about 1.2 h. Either
way S4 needs a third night (about $60 more); D-31 asks whether to cut it now.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | - | Twelve install, tools and enable keys, three functions, METRICS_FILE's description, D-5 fixture lines |
| T2 | M | T1 | - | Mock install lines and files (both mocks, additions only) and ADAPTER.md's Install, tools and enable section |
| T3 | M | - | - | lib/install/common.sh: ki_expand, ki_tilde, ki_safe_dir (R7 property), ki_warn, ki_die |
| T4 | L | T3 | - | lib/install/place.sh: ki_place, ki_prune, the manifest (R18, R20 properties, R19) |
| T5 | M | T2,T3 | - | lib/install/hooks.sh: ki_hooks_json (R22, R23 property) and ki_sandbox_fail_closed (R25) |
| T6 | L | T2,T5 | - | templates/settings.json, settings.sh and settings.jq: the layers and the merge (R21, R24, R26-R28) |
| T7 | M | T3 | - | lib/install/block.sh: ki_put_block (R13 property, R14) |
| T8 | M | T2,T3 | - | lib/install/rules.sh: INSTALL_RULES checks (R10), the import order and the Codex contents (R11, R12) |
| T9 | L | T2 | - | kit-info tools: CHECK_TOOLS, probes, hints, report and exit codes (R30-R32, R34); kit-info help and range |
| T10 | M | T9 | - | kit-info tools --install (gitleaks pinned, semgrep, never sudo) and the PATH-order check (R33, R35) |
| T11 | L | T2,T3,T5,T6,T8 | - | tools/kit-install.sh: flags, check phase, staged copy and config dir (R1-R4, R6, R7, R17) |
| T12 | L | T4,T7,T10,T11 | - | tools/kit-install.sh: links, rules, placing, settings, blocks, summary, tools report (R5, R8, R9, R29, R36) |
| T13 | L | - | - | templates/repo/ AGENTS.md, CLAUDE.md and the pre-commit hook (R42) |
| T14 | L | T2,T3,T13 | - | tools/kit-enable.sh in repo and workspace mode (R37-R41, R43-R45) |
| T15 | M | - | - | bin/kit-metrics for one repo: log, show, refusals, help range (R46-R50) |
| T16 | S | T15 | - | kit-metrics in workspaces and linked worktrees (R46, R47) |
| T17 | L | T2,T10 | - | MIGRATION.md checked against KA_KEYS and 0.2.3's keys (R51-R53) |
| T18 | M | T12,T14,T16,T17,T20 | - | VERSION 0.3.0, CHANGELOG entry, .gitattributes, README layout, AGENTS.md lines (R54, R55, R57) |
| T19 | S | T18 | - | tools/release-check.sh, and the release check run as the evidence (R56) |
| T20 | M | T12 | - | S4b review F3-F5 (D-4, D-5, D-7): remove items on the user's file only, R7's three directories, hook paths quoted only when needed |

```mermaid
graph LR
  %% Subgraphs are the stages as approved (core-workflow D-14). D-31 A would move T11-T12 to S4b and T17-T19 to S4c.
  S3c["S3c merged (main)"] -.-> T1
  T1 --> T2
  T3 --> T4
  T2 --> T5
  T3 --> T5
  T2 --> T6
  T5 --> T6
  T3 --> T7
  T2 --> T8
  T3 --> T8
  T2 --> T9
  T9 --> T10
  T2 --> T11
  T3 --> T11
  T5 --> T11
  T6 --> T11
  T8 --> T11
  T4 --> T12
  T7 --> T12
  T10 --> T12
  T11 --> T12
  T2 --> T14
  T3 --> T14
  T13 --> T14
  T15 --> T16
  T2 --> T17
  T10 --> T17
  T12 --> T18
  T14 --> T18
  T16 --> T18
  T17 --> T18
  T18 --> T19
  T12 --> T20
  T20 --> T18
  subgraph S4a
    T1
    T2
    T3
    T4
    T5
    T6
    T7
    T8
    T9
    T10
    T11
    T12
  end
  subgraph S4b
    T13
    T14
    T15
    T16
    T17
    T18
    T19
  end
```
