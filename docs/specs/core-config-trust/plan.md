# core-config-trust: plan

Stage S1 of the campaign core-0-4-0 (piece a: C-1, C-20, C-22). Input: requirements.md (R1-R29, no milestones),
design.md, tasks.md (T1-T10), campaign.md (S1 exit criteria, Scope limits, Delegation). Decisions checked:
core-config-trust has none; repo D-1 to D-3 and campaign D-1 to D-3 are decided, and none of them bears on this
plan beyond campaign D-1 A (C-20 and C-22 ride with C-1).

## Open questions

Two briefs, in `docs/specs/core-config-trust/briefs/` (`plan-fold-test-ids.md`, then `plan-locked-health-test.md`).
They aren't filed yet, because this plan was written in a linked worktree. Once plan.md is on main, each is filed
with `kit-status decision add core-config-trust --file <file> --by planner`, the first one first, and the user
answers them with `/decide core-config-trust` at S1 prep.

- **Fold the five test-only ids into the implementation ids after them** (blocks S1 prep and every task). This plan
  is written to the default, A. Taking the default is safe.
- **Edit the locked `tests/test-kit-hooks-health.sh:76` (R41) to let the hooks call `kit_config_file` and
  `kit_test_globs`** (blocks T4, T6, T10). There's no safe default. Without the edit, T4 turns tests/run.sh red, and
  T4, T6 and T10 park. T2 and T8 land either way, which is why they run first.

**Settled by the spec, the code or the Delegation, noted here so nobody asks again:**
- *The web mock's value is `BASE_BRANCH_FALLBACKS=main mainline master`, not design §4's `main trunk master`.* The
  locked `tests/test-kit-guard-tests.sh:246-254` (web R24) builds a web-mock repo whose only branch is `trunk`. It
  expects HEAD to be protected, with a message naming HEAD, `BASE_BRANCH` and the config file. With `trunk` in the
  web mock's list, the base would be `trunk` and three assertions would fail (R25). No locked test makes a no-base
  repo on `mainline`. T8's cases use `mainline` wherever tasks.md T7 says `trunk`. This is a fixture choice
  (Delegation, "May decide").
- *The kit-info fixtures aren't locked.* This repo's `PROTECTED_TESTS` is `tests/test-*.sh tests/lib.sh tests/run.sh
  tests/stub-claude.sh` (`.kit/verify.env`), and it replaces the built-in globs. So the one line added to each of
  `tests/fixtures/kit-info-{defaults,full}.tsv` is an addition, as the campaign's definition of done asks.
- *Where the key sits.* The `KA_KEYS` row goes right after `WORKSPACE_REPOS`. The fixtures' line goes at the same
  position: `BASE_BRANCH_FALLBACKS<TAB>main master` in both, because the locked `tests/test-kit-info.sh` full-kit
  adapter doesn't set it. The ADAPTER.md row goes in "Repo shape", after `WORKSPACE_REPOS`. Nothing goes inside the
  install block after `REQUIRED_TOOLS`, which `tests/test-install-keys.sh` pins.
- *How MIGRATION.md marks 0.4.0.* The key's row in `## New adapter keys` is
  `` | `BASE_BRANCH_FALLBACKS` (0.4.0) | `main master` | core | … | ``, because test-migration.sh allows a
  parenthesised note after the key. Each function is a bullet in `## New adapter.sh functions` that starts with the
  backticked name and says `(0.4.0)`.
- *The mock protocol* (design §4 names the variables, and T2 fixes their format so that later test-writers agree):
  - `kit_config_file <path> <role>`, in `tests/mocks/workspace/kit/adapter.sh`. When `MOCK_CALL_LOG` is set, it
    appends `kit_config_file <path> <role>` to that file. With `MOCK_CONFIG_TRUST` unset, it exits 3. Otherwise,
    `MOCK_CONFIG_TRUST` names a file of tab-separated `<role> <path> <exit> <print>` lines. The first line whose
    role and path match answers (`*` matches anything). It prints `<print>` unless that is `-`, then exits
    `<exit>`. An `<exit>` of `kill` kills its own bash with SIGKILL, which is the crash case. With no matching
    line, it exits 3.
  - `kit_test_globs <root>` works the same way, with `MOCK_TEST_GLOBS`, and logs `kit_test_globs <root>`. Its lines
    are `<root> <exit> <glob>`. It prints the glob of every matching line (none for `-`) and exits with the first
    matching line's code, or 3 with no match.
  - Web-mock cases (R28) use a scratch copy of `tests/mocks/web/kit` under `$WORK`. They append the two functions,
    taken with `declare -f` from a child bash that sources the workspace mock's `adapter.sh`. Nothing under
    `tests/mocks/web` changes beyond T2's one line.
- *A crashing `kit_test_globs` refuses every edit under that root*, new files included. The test guard calls
  `kh_refuse`, naming `kit-info health`, as R6 does for `kit_config_file`. That is R19's "blocks the edit" read
  fail-closed, and it only tightens (Delegation, "May decide").
- *R7 and R20's "no child process".* This means `kit_config_file` and `kit_test_globs` are never called. When a kit
  has an `adapter.sh`, `ka_has`'s single probe per process is design §1's "Hot path", as approved. With no
  `adapter.sh`, nothing forks.
- *The `bin/` headers stay as they are,* so the `--help` ranges and AGENTS.md's list of them don't change. Priming
  goes below the header.
- *Production actions:* none. Nothing here is deployed, migrated or published, and no hosted database is involved.

## Needs attention

1. **shellcheck isn't installed on this machine.** `command -v shellcheck` finds nothing, and neither do
   `/usr/bin`, `/usr/local/bin`, `~/.local/bin` or mise. tests/run.sh then prints `# shellcheck isn't on PATH: NOT
   RUN` and still passes. S1 exit 1 ("with shellcheck run"), R27 and R29 can't be shown until it's installed. The
   user installs it before `moab preflight`; the lead writes that step.
2. **The Hawthorne hooks aren't primed.** `hooks/hawthorne-guard.sh:20-24` and `hooks/hawthorne-gate.sh:25-27`
   read the base through `base_branch`, and so through `cfg_get`. Design §1's priming list leaves them out, and the
   spec's change list keeps them unchanged. When `kit_config_file` crashes, they read nothing from that file instead
   of blocking, as R6 asks of "a hook". In practice, the kit's `kit-guard-bash.sh` is still in a run's settings, and
   it refuses every Bash command first. The review should confirm that, and file a brief if it doesn't hold.
3. **The night is tight: about 7.3 h of 8 h** (see "Night"). If any task retries, the extra review round is the first
   thing that moves to the check-in.
4. **S1 exit 5 says "unchanged".** If the R41 brief is answered A, `tests/test-kit-hooks-health.sh` is the one 0.3.2
   test that changes, by the user's own edit. The lead's `moab exit` note for criterion 5 should say so.
5. **Out of scope, for the release-0-4-0 check-in:** `tools/kit-enable.sh:132-133` still checks only `main`,
   `master` and `origin/HEAD` when it decides to write `BASE_BRANCH=<current>`, and ignores `BASE_BRANCH_FALLBACKS`.
   The spec doesn't change enable (R12-R15 name `base_branch` only).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD=tests/run.sh`,
  which runs every `tests/test-*.sh` and then shellcheck, and takes about 30 min now. Each task's verify is its own
  test file(s), then `agent-verify fast`, which is the run Hawthorne's step 5 asks for. Tasks never run `full`. The
  lead runs `agent-verify full` on the ship branch after T10, in the background, while the reviewer reads.
- **Tests first, inside each id (brief 1: A).** The test-writer writes only the files under *tests* and commits them
  as `test(Tn): …`. The implementer then writes only the files under *code* and commits them as `feat(Tn): …`.
  `kit-status --check` reads those subjects. tasks.md's T1, T3, T5, T7 and T9 are the test-writer steps of T2, T4,
  T6, T8 and T10, with the same test files and cases. A wrong test goes back to the test-writer: the test guard
  locks it once it's committed, so a later fix goes in a new file.
- **Order: T2, T8, T4, T6, T10.** C-20 (T8) runs before C-1 because it's small and low on review cost, and it doesn't
  depend on the R41 brief. If T4 parks, C-20 still lands. Otherwise the ids follow tasks.md, and the dependencies
  come from shared files: `lib/common.sh` (T8, T4), `bin/kit-info` (T8, T6, T10), `lib/kit-common.sh` and
  `hooks/kit-guard-tests.sh` (T6, T10), and `release-notes.md` (T2, T10). Hawthorne runs one foreground task at a
  time, so the chain costs nothing.
- **e2e:** no e2e task. `kit-info slots e2e` gives the kit's Playwright slot, for UI and HTTP journeys, and this
  spec changes neither. The changes are to command-line tools and hooks. Each one is driven end to end by its task's
  bash test, through the real `bin/` scripts and hook scripts, under `tests/lib.sh`'s throwaway `HOME`.
- **Frozen here:** `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `hooks/hawthorne-*.sh`, `hooks/kit-hooks.json`,
  `hooks/kit-format-and-lint.sh`, `lib/verify/` apart from `config.sh`, `tools/`, every existing `tests/test-*.sh`,
  `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`, and every existing mock line (requirements, "Must not
  change"). Only brief 2 can unfreeze one line, and that is the user's edit. A task that needs anything else frozen
  stops and reports it.
- **Rules for every task:**
  - A new test file is new. Before its first commit, it must be mode 100755 (`git ls-files -s`), `shellcheck -x -S
    style` clean from the repo root, and hold no run of twelve digits (write `touch -d @<epoch>`). It must source
    `tests/lib.sh`, call the core by path (`$CORE/bin/...`, `$CORE/hooks/...`), and cover both mocks wherever the
    code reads the adapter (R27, R28). Aim for under a minute: property cases call the sourced functions, not a
    hook per case.
  - Pin only the mock lines you depend on. Never pin `KA_KEYS`' length, `kit-info`'s line counts or the whole health
    output. Health cases match their own lines.
  - The test-writer checks the cases against a throwaway reference implementation in `$TMPDIR`, and puts the
    signatures later code calls in the test's header comment. The implementer adopts that reference (journal,
    S3a/S4a: every task passed first time this way).
  - Capture output first, then grep it; never `cmd | grep -q` under `pipefail`. Write `x=$(f) || exit 2` where a
    failure must stop the script. A guard never reads an empty capture as "allow" (AGENTS.md, Traps).
  - Hooks and their libraries read keys with `ka_val`, never `$(ka_get`. R39's static check is locked.
  - Run shellcheck from the repo root on every file you touch. Before committing, run the locked suites that read
    your files (each task lists them).
  - Synthetic data only. Write fixtures and policy files with the file tools, under `$WORK`, at test time. No test,
    fixture or commit message names a deploy command, an env file, git's hook-skipping flag, or one of the user's
    Moab commands (CLAUDE.local.md). The Moab case uses `moab status` only.
  - Commit named paths only (`git add <files>`), never `-A`.

## Tasks

### T2: The interface: the key, both functions, docs, fixtures and inert mocks (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-config-trust.sh && bash tests/test-migration.sh && agent-verify fast`
- goal: register `BASE_BRANCH_FALLBACKS`, `kit_config_file` and `kit_test_globs`, document them, and give the mocks
  inert versions
- requirements: R21, R22, R23, R24, R25, R26, R27, R28
- size: M (about 170 lines: a test of about 90; 3 `lib/adapter.sh` lines; about 35 ADAPTER.md lines, 6 MIGRATION.md
  lines, 2 fixture lines, 30 mock lines and 8 release-note lines)
- milestones: none (requirements.md has none)
- owns:
  - tests (test-writer): `tests/test-kit-info-config-trust.sh` (new). The cases:
    - on both mocks, `kit-info get BASE_BRANCH_FALLBACKS` and `--json` give `main master` with no adapter, and
      `main mainline master` on the web mock;
    - `kit-info` lists `kit_config_file()` and `kit_test_globs()` as defined on the workspace mock and not defined on
      the web mock;
    - with no `MOCK_*` variable set, both mock functions exit 3, print nothing and log nothing;
    - with `MOCK_CONFIG_TRUST`, `MOCK_TEST_GLOBS` and `MOCK_CALL_LOG` set, each line format in "Settled" behaves as
      written there, including `kill`;
    - MIGRATION.md has the key's row with `(0.4.0)` and default `main master`, and a bullet for each function with
      `(0.4.0)`;
    - ADAPTER.md has the key in "Repo shape" and both functions in the adapter.sh table. It also has the exit table
      (0-3 and other, per role), the deny union (R8), and a sentence saying an unapproved config file makes
      agent-verify refuse (R22);
    - `docs/specs/core-config-trust/release-notes.md` exists, and CHANGELOG.md has no `## Unreleased` (R26).
  - code (implementer): `lib/adapter.sh` (the `KA_KEYS` row and `KA_FUNCTIONS+=`), `ADAPTER.md`, `MIGRATION.md`,
    `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`,
    `tests/mocks/workspace/kit/adapter.sh` (append only), `tests/mocks/web/kit/adapter.conf` (append one line),
    `docs/specs/core-config-trust/release-notes.md` (new: the C-1 lines and the interface lines).
- deps: none
- before committing: `tests/test-kit-info.sh`, `tests/test-install-keys.sh`, `tests/test-slots.sh`,
  `tests/test-kit-hooks-keys.sh`, `tests/test-steps-docs.sh`, `tests/test-install-mocks.sh` and
  `tests/test-pipeline-keys.sh`. They are locked, and they read KA_KEYS, the fixtures, ADAPTER.md's tables or the
  mocks.
- risk: medium. It's the shared interface every later task reads, and `lib/adapter.sh` and ADAPTER.md are risk
  paths. A misplaced row breaks the locked order checks. A mock function that isn't inert would change every 0.3.2
  test on the workspace mock.

### T8: Base-branch fallbacks (tasks.md T7 + T8)
- verify: `bash tests/test-base-branch-fallbacks.sh && agent-verify fast`
- goal: `base_branch` tries `BASE_BRANCH_FALLBACKS` in order after `BASE_BRANCH` and `origin/HEAD`, and health WARNs
  on a bad entry
- requirements: R12, R13, R14, R15, R27, R28
- size: M (about 140 lines: a test of about 115, about 10 in `base_branch` and about 15 in health)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-base-branch-fallbacks.sh` (new). In scratch repos with no `origin/HEAD`, the
    cases:
    - only `mainline` exists: it's found under the web mock's `main mainline master`, and `main` comes back under the
      default;
    - `main` and `mainline` both exist: `main` wins under the web mock's order;
    - `BASE_BRANCH` and `origin/HEAD` still win over the list;
    - an entry `git check-ref-format --branch` rejects is skipped, and `kit-info health` WARNs naming it;
    - an empty `BASE_BRANCH_FALLBACKS=` counts as the default;
    - the test guard and the Stop gate use the fallback: a test committed on `mainline` is blocked as existing on
      `mainline`, not HEAD, and the gate sees committed changes against `mainline`;
    - R15: `base_branch`'s body reads the key with `ka_val`, with no `$(`, and a logging `git` shim first on PATH
      shows one `rev-parse` per entry tried;
    - the workspace mock's cases use a scratch copy with the key appended.
  - code (implementer): `lib/common.sh` (`base_branch` only), `bin/kit-info` (the WARN line in health's base section;
    `git check-ref-format` runs there only).
- deps: T2
- before committing: `tests/test-kit-guard-tests.sh`, `tests/test-kit-stop-gate.sh`, `tests/test-kit-common.sh`,
  `tests/test-kit-hooks-health.sh`, `tests/test-kit-info.sh` and `tests/test-verify-core.sh`.
- risk: medium. The code is small, but `base_branch` is on the hook path: the test guard, the Stop gate and both
  Hawthorne hooks read it. A wrong base locks or unlocks tests, so this task gets the extra review round.

### T4: The resolver, config reads and the CLIs (tasks.md T3 + T4)
- verify: `bash tests/test-config-trusted.sh && agent-verify fast`
- goal: `kc_trust` and `kc_trust_prime`, with `config_files` and `cfg_get` reading what `kit_config_file` says, and
  agent-verify, kit-status, hawthorne and moab priming and refusing
- requirements: R1, R2, R3, R4 (agent-verify and the CLIs), R5, R6 (the CLIs), R7, R9, R11, R27, R28
- size: L (about 290 lines: a test of about 180, and about 110 of code). It's kept whole because splitting it costs
  one more 30-minute fast run, which the night doesn't have. The code part alone is M.
- milestones: none
- owns:
  - tests (test-writer): `tests/test-config-trusted.sh` (new). The cases are tasks.md T3's, on both mocks:
    - exit 0 with a printed copy: `cfg_get` and agent-verify read the copy's value, not the live file's. On exit 1
      nothing is read from that file, so an earlier file's value stands. On exit 3 the live file is read;
    - exit 2: `$CORE/bin/agent-verify fast`, with a stub `EXTRA_FAST_CMD`, prints the kit's first line, exits 1,
      prints no step line and writes no stamp. `cfg_get` and kit-status read nothing from that file (a `SPECS_DIR`
      set only there doesn't apply);
    - a crash (`kill`), exit 5, exit 0 with a missing path, with a directory and with a relative path: agent-verify,
      kit-status, `hawthorne` and `moab status` exit nonzero, naming the file and `kit_config_file`;
    - an environment variable still wins in `cfg_get` and in `av_load_config` (R11);
    - `MOCK_CALL_LOG` shows one call per (path, role) per process, across several reads in one process. Two
      workspace roots holding the same relative config path get separate calls and answers (R9);
    - with the function undefined (the web mock as it is), the call log stays empty and the values are 0.3.2's
      (R7).
  - code (implementer): `lib/common.sh` (`kc_trust`, `kc_trust_prime`, `config_files`, `cfg_get`),
    `lib/verify/config.sh`, `bin/agent-verify` (priming and the refusal, before `av_load_config`), `bin/kit-status`,
    `bin/hawthorne`, `bin/moab` (priming after the root is found).
- deps: T2, T8
- before committing: `tests/test-kit-guard-round2.sh` (its CFG cases compare `cfg_get` with `av_load_config`),
  `tests/test-kit-common.sh`, `tests/test-kit-hooks-health.sh` (R39, and R41 after brief 2's edit),
  `tests/test-verify-core.sh`, `tests/test-status-*.sh` and `tests/test-moab.sh`. The last is slow; run it once,
  at the end.
- risk: high. Every tool reads config through this, and the refusal paths must stay fail-closed. `config_files` is
  on the hooks' path (R39), and kit-status's and Moab's output must not change when the function is undefined.
  Brief 2 decides whether it can pass at all. It gets the extra review round.

### T6: Policy files, the hooks' priming and kit-info health (tasks.md T5 + T6)
- verify: `bash tests/test-config-trusted-hooks.sh && bash tests/test-config-trusted.sh && agent-verify fast`
- goal: the deny union, allow replacement and refusals in `kit__policy_files`; the three kit hooks prime and refuse;
  and health has a line per config and policy file
- requirements: R4 (the hooks read nothing), R6 (the hooks, the bash guard, health), R8, R10, R27, R28
- size: L (about 280 lines: a test of about 180, and about 100 of code). It's kept whole for the same reason as T4,
  and the code part alone is M.
- milestones: none
- owns:
  - tests (test-writer): `tests/test-config-trusted-hooks.sh` (new). The cases are tasks.md T5's, on both mocks:
    - the test guard uses the approved copy's `PROTECTED_TESTS`, and the vendored-path ask uses the approved
      `VENDORED_PATHS`;
    - a deny line only in the live file refuses at once, and one only in the approved copy refuses too. On exits 1,
      2 and 3, only the live file's lines apply (R8);
    - an allow file's approved copy replaces the live one;
    - a crash refuses the edit (exit 2), refuses every Bash command and blocks Stop, each naming `kit-info health`.
      `LOCAL_DB_HOSTS` and the vendored read refuse too;
    - `kit-info health` prints PASS on exits 0 and 3, WARN with the kit's line on 1 and 2, and FAIL naming the file
      otherwise (R10). With the function undefined, it prints none of these lines;
    - one hook process makes one call per (path, role), from `MOCK_CALL_LOG`.
  - code (implementer): `lib/kit-common.sh` (`kit__policy_files`; `kit_protected_test` and `kit_vendored` treat a
    refused `cfg_get` as protected or refuse), `lib/kit-rules.sh` (only if `kr__policy` needs a line),
    `hooks/kit-guard-tests.sh`, `hooks/kit-guard-bash.sh`, `hooks/kit-require-verify.sh` (priming after
    `kit_scope`, and the refusal through `kh_refuse`), `bin/kit-info` (priming, and `health_config_trust`).
- deps: T4, T8
- before committing: every `tests/test-kit-guard-*.sh`, `tests/test-kit-stop-gate.sh`, `tests/test-kit-fail-closed.sh`,
  `tests/test-kit-hooks-health.sh`, `tests/test-kit-rules.sh`, `tests/test-kit-review-fixes.sh`,
  `tests/test-kit-actions-forbidden.sh` and `tests/test-contract.sh`.
- risk: high. All three guard hooks change, fail-closed. If the deny union is wrong, a removed deny line stops
  applying at once. Brief 2 applies here too. It gets the Codex second opinion and one more round (S1 exit 6).

### T10: Repo-derived protected-test globs (tasks.md T9 + T10)
- verify: `bash tests/test-kit-guard-tests-repo-globs.sh && bash tests/test-config-trusted-hooks.sh && agent-verify fast`
- goal: `kit_protected_test` adds the globs `kit_test_globs <root>` prints, only ever adding, and refuses on a crash
- requirements: R16, R17, R18, R19, R20, R26, R27, R28
- size: M (about 175 lines: a test of about 125, about 45 of code and 5 release-note lines)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-kit-guard-tests-repo-globs.sh` (new). The cases are tasks.md T9's, on both mocks:
    - a printed glob protects a file the built-in globs don't, both with and without a repo `PROTECTED_TESTS`;
    - R17, as a property over at least 200 seeded paths (`RANDOM=<seed>`), through the sourced
      `kit_protected_test`: every path protected without the globs is still protected with them, under both glob
      sets;
    - exit 3 adds nothing. Blank lines, `#` lines and trailing space are skipped;
    - a crash and exit 5: an edit to any file under that root is refused (exit 2, naming `kit-info health`), new
      files included, and health FAILs for that root;
    - `MOCK_CALL_LOG` shows one call per root per process, and two workspace roots get their own calls;
    - with the function undefined, the call log stays empty (R20).
  - code (implementer): `lib/kit-common.sh` (`kit_protected_test`), `hooks/kit-guard-tests.sh` (the crash refusal
    line), `bin/kit-info` (the FAIL line), `docs/specs/core-config-trust/release-notes.md` (the C-20 and C-22
    lines).
- deps: T6
- before committing: `tests/test-kit-guard-tests.sh`, `tests/test-kit-guard-tighten.sh`, `tests/test-kit-common.sh`,
  `tests/test-kit-hooks-health.sh` and `tests/test-kit-fail-closed.sh`.
- risk: high. It's the test guard, and the property is what keeps it add-only. Brief 2 applies (`ka_call
  kit_test_globs`). It gets the extra review round.

### T12: Review round 2's fixes: adapter.sh load failures and two health probes (tasks.md T11 + T12)
- verify: `bash tests/test-config-trusted-review-r2.sh && bash tests/test-config-trusted-review-r1.sh && agent-verify fast`
- goal: an adapter.sh that exits or stops while it loads refuses, never reads as an answer or as "undefined", and
  health FAILs wherever a guard refuses from a linked worktree
- requirements: R6, R7, R19, R27, R28. Decisions: campaign D-9 A, D-5 B, D-6 A
- size: M (about 200 lines: a test of about 150, about 25 in `lib/adapter.sh`, about 20 in `bin/kit-info`, 2
  release-note lines)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-config-trusted-review-r2.sh` (new). The cases are tasks.md T11's. Start from the
    reviewer's repros (`/tmp/claude-1000/review-r2/`, if still there) and the findings
    (`.agent/tmp/review-core-config-trust-r2.md` in the main checkout). Write the repro scripts with the file tools and
    run each by path (the run's gate refuses compound commands). Name scratch repos' branch something other than `main`
    (journal quirk).
  - code (implementer): `lib/adapter.sh` (`ka_call`: `trap "exit 99" EXIT` around the source, cleared before the call;
    `ka_has`: a failed source, plus a function definition of the name in adapter.sh's text, counts as defined and is
    recorded for health), `bin/kit-info` (health's linked-worktree probe of the PWD's checkout, `health_config_trust` on
    `kc_main` when it differs, and the "adapter.sh doesn't load" FAIL), `docs/specs/core-config-trust/release-notes.md`.
- deps: none (T2-T10 are merged). In S2 it runs before core-stamp-trust's T2, which also edits `lib/adapter.sh` and
  `bin/kit-info`.
- before committing: `tests/test-kit-info.sh`, `tests/test-kit-hooks-health.sh`, `tests/test-kit-fail-closed.sh`,
  `tests/test-config-trusted.sh`, `tests/test-config-trusted-hooks.sh` and `tests/test-config-trusted-review-r1.sh`.
- risk: high. `ka_call` and `ka_has` are on every hook's path. It gets S2's review with a Codex second opinion, and,
  per the S1 lesson, a guard review round of its own after any fix round. A finding that only tightens is fixed;
  anything else is filed as a brief.

### T13: The S2 guard review's findings 1-3: the probe's own commands, a kit EXIT trap, and health outside the workspace (S2b, D-8 A)
- verify: `bash tests/test-config-trusted-review-s2b.sh && bash tests/test-config-trusted-review-s2.sh && bash tests/test-config-trusted-review-r2.sh && agent-verify fast`
- goal: a clean adapter.sh answers as on 0.3.2 whatever it names its functions; a kit's EXIT trap can't turn a failed
  load into an answer; health FAILs wherever the bash guard refuses, in a workspace repo's worktree too
- requirements: R6, R7, R19, and "Must not change" (no 0.3.2 change with both functions undefined). Decisions: D-8 A,
  D-7 A (kept: a kit's own top-level EXIT trap still runs after a clean load), campaign D-10 A
- size: M (about 150 lines: a test of about 110, about 15 in `lib/adapter.sh`, about 15 in `bin/kit-info`, 2
  release-note lines)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-config-trusted-review-s2b.sh` (new). The cases are tasks.md T13's. Start from the
    guard review's repros (`/tmp/claude-1000/review-s2b/` `r2.sh` K1, K2, B1; `r2b.sh` K3, G1; `r2d.sh` X3, if still
    there) and its findings (`.agent/tmp/review-core-config-trust-s2-r2.md` in the main checkout). Write the repro
    scripts with the file tools and run each by path. Name scratch repos' branch something other than `main`.
  - code (implementer): `lib/adapter.sh` (`builtin` before the core's own `echo`, `declare`, `trap` and `exit` in
    `ka_call`'s and `ka_has`' probe: the trap strings, the `trap -p` comparison and both bodies; finding 2's
    `|| { builtin declare -F; builtin exit 99; }`), `bin/kit-info` (health's root for a linked worktree outside the
    workspace, found as the guard finds it), `docs/specs/core-config-trust/release-notes.md`.
- deps: T12 (merged in S2). Runs before core-stamp-trust's T10 in S2b; the two share no file.
- before committing: `tests/test-kit-info.sh`, `tests/test-kit-hooks-health.sh`, `tests/test-kit-fail-closed.sh`,
  `tests/test-config-trusted.sh`, `tests/test-config-trusted-hooks.sh`, `tests/test-config-trusted-review-r1.sh`,
  `tests/test-config-trusted-review-r2.sh` and `tests/test-config-trusted-review-s2.sh`.
- risk: high. `ka_call` and `ka_has` are on every hook's path. It gets a guard review with a Codex second opinion
  (AGENTS.md). A finding that only tightens is fixed with a test; anything else is filed as a brief.

### T14: The S2b fix-round review's findings 1-3: detect a lost race, keep the kit's state, and the nested kit.conf (S2c, D-9 A)
- verify: `bash tests/test-config-trusted-review-s2c.sh && bash tests/test-config-trusted-review-s2b-r1.sh && bash tests/test-config-trusted-review-s2b.sh && bash tests/test-config-trusted-review-s2.sh && agent-verify fast`
- goal: whatever a kit does to `builtin`, `unset` or `enable`, the probe either reads the listing or refuses (99),
  never answers 127; the kit's own functions see their own shell state; health FAILs on the nested kit.conf the
  Hawthorne guard reads
- requirements: R6, R7, R19, and "Must not change". Decisions: D-9 A, D-7 A (kept), campaign D-11 A
- size: M (about 170 lines: a test of about 130, about 20 in `lib/adapter.sh`, about 10 in `bin/kit-info`, 2
  release-note lines)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-config-trusted-review-s2c.sh` (new). The cases are tasks.md T14's. Start from
    the review's repros in the main checkout, `.agent/tmp/review-s2b-r2/` (run `mk.sh` first, then `a1.sh`, `g1.sh`,
    `a2.sh`, `h1.sh`, `h2.sh`) and its findings (`.agent/tmp/review-core-config-trust-s2b-r2.md`). Write the repro
    scripts with the file tools and run each by path. Name scratch repos' branch something other than `main`.
  - code (implementer): `lib/adapter.sh` (the `KA__LISTED` sentinel on both failure paths and `KA_UNREAD=1` without
    it; the state changes moved from `KA_CALL_BODY` into the probe child, as `.agent/tmp/review-s2b-r2/mkfix4.sh` and
    `mkfix5.sh` build them on a scratch core), `bin/kit-info` (health's extra check on `kc_find_root "$PWD"`),
    `docs/specs/core-config-trust/release-notes.md`.
- deps: T13 (merged in S2b). Runs after core-stamp-trust's T10 in S2c; the two share no file.
- before committing: every config-trust test file (`tests/test-config-trusted*.sh`, `tests/test-kit-fail-closed.sh`,
  `tests/test-kit-info-config-trust.sh`), `tests/test-kit-info.sh` and `tests/test-kit-hooks-health.sh`.
- risk: high. `ka_call` and `ka_has` are on every hook's path. It gets a guard review with a Codex second opinion
  (AGENTS.md). A finding that fails open against main is fixed with a test. A new spelling that doesn't fail open
  against main is recorded as a known limit in release-notes.md and ADAPTER.md, not another round (campaign "Risks").

### T15: The S2c fix-round review's finding 1, a pre-set KA__OK, and the docs of findings 2-3 (S2d, D-10 A)
- verify: `bash tests/test-config-trusted-review-s2d.sh && bash tests/test-config-trusted-review-s2c-r1.sh && bash tests/test-config-trusted-review-s2c.sh && agent-verify fast`
- goal: a `KA__OK` from the environment or the kit never stands in for the core's own; ADAPTER.md and the release
  notes claim only what the code does
- requirements: R6, R7, R19, and "Must not change". Decisions: D-10 A, D-7 A (kept), campaign D-13 A
- size: S (about 110 lines: a test of about 85, 2 in `lib/adapter.sh`, about 20 of docs)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-config-trusted-review-s2d.sh` (new). The cases are tasks.md T15's. Start from
    the review's repros in the main checkout, `.agent/tmp/review-s2c-r2/` (run the first review's
    `.agent/tmp/review-s2c/mk.sh`, then `mk2.sh`, then `p4.sh`, `p5.sh`, `p6.sh`, `p6b.sh`, `g2.sh`) and its findings
    (`.agent/tmp/review-core-config-trust-s2c-r2.md`). The scripts write under `/tmp/claude-1000/`; copy what a case
    needs into the test. Write scripts with the file tools and run each by path. Name scratch repos' branch something
    other than `main`.
  - code (implementer): `lib/adapter.sh` (`unset KA__OK` in `KA_CHILD_PRE`; in `KA_CALL_BODY`, exit 99 when it's set
    after the source, as `.agent/tmp/review-s2c-r2/mkfixD.sh` builds it on a scratch core), ADAPTER.md (the divergence
    bullet and the limits list, lines 365-372 on S2c's branch), `docs/specs/core-config-trust/release-notes.md`.
- deps: T14 (merged in S2c). Runs after core-stamp-trust's T11 in S2d; both touch ADAPTER.md, in different sections.
- before committing: every config-trust test file (`tests/test-config-trusted*.sh`, `tests/test-kit-fail-closed.sh`,
  `tests/test-kit-info-config-trust.sh`), `tests/test-kit-info.sh` and `tests/test-kit-hooks-health.sh`.
- risk: high. `ka_call` is on every hook's path. It gets a guard review with a Codex second opinion (AGENTS.md). A
  finding that fails open against main gets one tightening fix with a test; any other is recorded as a known limit in
  release-notes.md and ADAPTER.md for 0.4.1 (campaign D-13 A), not another round.

## S2d (campaign D-13 A, D-10 A)

| step | estimate |
|---|---|
| core-config-trust T15: test-writer 25, implementer 10, locked suites 3, fast 5 | 45 min |
| guard review with Codex (45-85), a tightening fix with fast (30), verifier (15) | 1-2.2 h |

core-stamp-trust's T11 shares the run: its plan.md, "S2d". Both together: about 2.5-3 h, without a fix round; the
reviewer's fixD is already tested on a scratch core (seven config-trust test files pass).

## S2c (campaign D-11 A)

| step | estimate |
|---|---|
| core-config-trust T14: test-writer 25, implementer 20, locked suites 3, fast 5 | 55 min |
| guard review with Codex (45-85), a tightening fix with fast (30), verifier (15) | 1.5-2.2 h |

core-stamp-trust's T10 shares the night: its plan.md, "S2c". S2b measured 1.8 h for T13, two review rounds and T10's
test-writer.

## S1 exit criteria, and what proves each

| # | criterion (campaign.md, S1) | proved by |
|---|---|---|
| 1 | every task done; tests/run.sh passes with shellcheck run | each task's `agent-verify fast`, last on the ship branch after T10; the lead's `agent-verify full`. Needs shellcheck installed (Needs attention 1) |
| 2 | the copy is read by agent-verify, the hooks and `cfg_get`; exit 2 refuses with no stamp; exit 1 reads nothing; a crash or unknown exit refuses and health FAILs | T4 (`cfg_get`, agent-verify, the CLIs), T6 (the hooks, health), both mocks |
| 3 | deny is live plus copy; no cached answer crosses workspace roots | T6 (deny union), T4 (two roots, from the call log) |
| 4 | fallbacks after `BASE_BRANCH` and `origin/HEAD`; `kit_test_globs` only adds; a crashing one refuses the edit | T8; T10 (the property and the crash cases) |
| 5 | with both functions undefined and the key unset, every 0.3.2 test passes unchanged | T2's inert-mock cases; every task's `agent-verify fast`, which runs every locked test; T4's, T8's and T10's undefined/unset cases. One line is excepted, if brief 2 is A |
| 6 | review with the Codex second opinion and one more round | the stage's wrap-up after T10, not a task: reviewer on T4, T6, T8 and T10's code, then the fix round's own review (AGENTS.md) |

## Night

Based on the core-workflow journal: fast at about 30 min (S4c, 1795 s), growing about a minute with each new test
file; test-writers at 10-25 min; implementers at 1-15 min; a guard re-review at 41-85 min; and full alongside other
work at 35-50 min. Each test-writer runs while the previous task's fast runs (S4a lesson).

| step | estimate |
|---|---|
| T2: test-writer 15, implementer 8, fast 32 | 55 min |
| T8: implementer 5, fast 33 (test-writer during T2's fast) | 40 min |
| T4: implementer 15, fast 34 | 50 min |
| T6: implementer 15, fast 35 | 50 min |
| T10: implementer 10, fast 35 | 45 min |
| wrap-up: full in the background, reviewer and Codex, fix round with fast, one more review round, verifier | 3.2 h |
| **total** | **about 7.3 h of 8 h** |

That's an estimate from five earlier nights, not a measurement of these tasks. One retry (about 45 min) puts it over.
The second review round is then what moves to the check-in, as campaign "Risks" says (a new stage, never a longer
night). Under brief 1's option B (ten ids), the tasks alone take about 7 h.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | - | Interface: BASE_BRANCH_FALLBACKS, kit_config_file, kit_test_globs, docs, fixtures, inert mocks |
| T8 | M | T2 | - | base_branch tries BASE_BRANCH_FALLBACKS; health WARNs on a bad entry |
| T4 | L | T2,T8 | - | kc_trust resolver, config_files and cfg_get, CLI priming and agent-verify's refusal |
| T6 | L | T4,T8 | - | Policy-file deny union and allow copy, hooks priming and refusal, kit-info health lines |
| T10 | M | T6 | - | kit_protected_test adds kit_test_globs globs, add-only, refuses on a crash |
| T12 | M | - | - | Review round 2: adapter.sh load failures refuse; health probes the worktree and main's config (S2, D-9 A) |
| T13 | M | T12 | - | S2 guard review 1-3: the probe's own commands are builtins; a kit EXIT trap can't hide a failed load; health outside the workspace (S2b, D-8 A) |
| T14 | M | T13 | - | S2b fix-round review 1-3: detect a lost race (KA__LISTED); the kit's state kept; the nested kit.conf (S2c, D-9 A) |
| T15 | S | T14 | - | S2c fix-round review: a pre-set KA__OK gives 99; ADAPTER.md and release notes claim only what the code does (S2d, D-10 A) |

Critical path: T2 → T8 → T4 → T6 → T10, all of it, because every task shares a file with the one before.

```mermaid
graph TD
  T2["T2 interface (M)"] --> T8["T8 base fallbacks (M)"]
  T2 --> T4["T4 resolver and CLIs (L)"]
  T8 --> T4
  T4 --> T6["T6 policy files, hooks, health (L)"]
  T8 --> T6
  T6 --> T10["T10 repo test globs (M)"]
  T10 --> R["wrap-up: full, review + Codex, one more round, verifier"]
  R --> T12["T12 review round 2 fixes (M), in S2"]
  T12 --> T13["T13 S2 guard review fixes (M), in S2b"]
  T13 --> T14["T14 S2b fix-round review fixes (M), in S2c"]
  T14 --> T15["T15 a pre-set KA__OK, and the docs (S), in S2d"]
```
