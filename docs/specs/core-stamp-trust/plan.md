# core-stamp-trust: plan

Stage S2 of the campaign core-0-4-0 (piece b: C-15, C-10). It runs Thursday night, right after S1 (core-config-trust)
is merged, and builds on S1's code. Input: requirements.md (R1-R27, no milestones), design.md, tasks.md (T1-T9), and
campaign.md (S2's exit criteria, Scope limits, Delegation). Decisions checked: core-stamp-trust has none.
core-config-trust D-1 A and D-2 A, campaign D-1 to D-6 (D-2 superseded) and repo D-1 to D-3 are all decided. This
plan applies core-config-trust D-1 A (fold test-only ids), campaign D-5 A (`agent-verify fast` takes about 5 min) and
campaign D-4 A (S2 has about 6-8 h, the review and its extra round included).

## Open questions

Two briefs, in `docs/specs/core-stamp-trust/briefs/`. They aren't filed yet, because this plan was written in a
linked worktree. Once plan.md is on main, the lead files each one with `kit-status decision add core-stamp-trust
--file <file> --by planner`, the first one first, and the user answers them with `/decide core-stamp-trust` at S2 prep.

- `docs/specs/core-stamp-trust/briefs/plan-record-needs.md`: **should the record hook's registry entry need
  `VERIFY_STAMP` instead of R2's `VERIFY_STAMP_TRUSTED`?** (blocks S2 prep, T2 and every later task.) **There's no
  safe default.** R2 as written fails three locked install checks at T2 on the web mock. The web mock can't carry the
  key to fix them, because after T6 that fails the locked Stop-gate tests. This plan is written to option A. Under B,
  T2's file list stays the same, and the user's three locked-test edits go on main before S2 starts.
- `docs/specs/core-stamp-trust/briefs/plan-hook-forge.md`: **should the bash guard also refuse running the record
  hook, or `kit_trusted_stamp_write`, by hand?** (blocks T6.) **Taking the default (A) is safe.** It only tightens a
  guard, which the Delegation allows ("how a review finding that only tightens is fixed"). This plan is written to A.
  Under B, T6 drops those two names and their cases.

**Settled by the spec, the code or the Delegation, noted here so nobody asks again:**
- *Folding the test ids (core-config-trust D-1 A, the precedent; not asked again).* tasks.md's test-only T1, T3, T5
  and T7 are the test-writer steps of T2, T4, T6 and T8, with the same test files and cases (two moved; see below).
  Each id is a `test(Tn)` commit by the test-writer, then a `feat(Tn)` commit by the implementer. T9 already holds its
  own tests, and runs the same way.
- *`VERIFY_STAMP_TRUSTED` has no line in either committed mock (R25 decides it).* In the web mock, the key turns
  the Stop gate to the trusted stamp from T6 on. Then the locked `tests/test-kit-stop-gate.sh`, `test-kit-common.sh`
  and `test-verify-stamp.sh` cases fail, because they write the in-checkout stamp and expect the gate to pass. In the
  workspace mock, R15 makes health FAIL, because `VERIFY_STAMP` is empty there, and the locked
  `tests/test-install-mocks.sh:192-199` wants both mocks health-clean. So every case that needs the key builds a
  scratch copy of the mock under `$WORK`, which is R25's fallback and design §4's rule. The web mock gets
  `PREFLIGHT_VERIFY=run`, the default, written out so the key has a mock value. `stamp` would make health FAIL there
  (R20).
- *Two of tasks.md T1's cases move to T8.* tasks.md T1 asks for health FAILs on `PREFLIGHT_VERIFY=stamp` without
  `VERIFY_STAMP_TRUSTED`, and on a bad value. Those lines are T8's code (`bin/kit-info`), so under T2 they would fail
  T2's own verify. They go in T8's test file instead.
- *The payload (tasks.md T1's probe, done at planning).* Claude Code's hooks reference (code.claude.com, "PostToolUse
  input" and "PostToolUse decision control", read 2026-11-26) says:
  - Bash's `tool_response` is an object with `stdout`, `stderr`, `interrupted` and `isImage`;
  - PostToolUse runs after a call that succeeded. For a failed call that still reaches PostToolUse (from managed
    settings), `tool_response` is the error text, as a string;
  - `tool_input` has `command`, `description`, `timeout` and `run_in_background`;
  - hook commands run unsandboxed.

  So the hook reads `.tool_response.stdout`, and records nothing when `tool_response` isn't an object, when
  `interrupted` is true, or when `run_in_background` is true. T4's test header quotes this, with the source. No test
  starts a real `claude`. The lead notes in the stage journal that this was read from the docs, not probed.
- *"Names the mode" (R4) is a word match, not design §1's literal `VERIFY <mode>:`.* That literal only fits the
  default `VERIFY_PASS_REGEX`. The workspace mock prints `ws-verify quick: OK`. So the last line must match
  `VERIFY_PASS_REGEX` and contain the mode that ran as a whole word. A passing line for the other mode doesn't count.
- *Where the keys sit.* Both `KA_KEYS` rows go right after `VERIFY_STAMP`: `VERIFY_STAMP_TRUSTED`, then
  `PREFLIGHT_VERIFY`. The fixture lines go at the same place. In `kit-info-defaults.tsv` they are
  `VERIFY_STAMP_TRUSTED` (empty) and `PREFLIGHT_VERIFY<TAB>run`. `kit-info-full.tsv` gets the same two lines, because
  the locked full adapter in `tests/test-kit-info.sh` sets neither. ADAPTER.md lists them in "Verification", and
  MIGRATION.md gives them `` | `VERIFY_STAMP_TRUSTED` (0.4.0) | (none) | core | … | `` and
  `` | `PREFLIGHT_VERIFY` (0.4.0) | `run` | core | … | ``. The registry entry goes last in `hooks/kit-hooks.json`.
- *The new hook prints no health line while it's off.* Without this, `health_hooks` would print a new WARN ("…
  is off") on every kit that doesn't opt in. The spec's "Must not change" covers health output too. T9 leaves the
  "off" line out for `hooks/kit-record-verify.sh` alone. The Stop gate's own "off" line already says when
  `VERIFY_STAMP` is empty. No locked test reads that WARN, so the interval from T2 to T9 is green.
- *How health checks a hook that always exits 0 (R14).* An exit-code probe can't see a hook that can't run, because
  R14 has it exit 0 either way. A probe that records would write into the real trusted directory, which a sandboxed
  `kit-info health` can't do. So T9 checks what the hook needs: it's executable and `bash -n` clean, jq, git and the
  core's hash tool are on PATH, and `lib/adapter.sh`, `lib/common.sh` and `lib/kit-common.sh` load in a child bash
  with the kit's adapter. It also probes by exit code, as the other hooks are probed: a non-verify command exits 0.
  Any failure is a FAIL naming the hook.
- *The trusted-directory checks come before any scope exit.* The test guard returns at `hook_root` for a file outside
  every repo (`hooks/kit-guard-tests.sh:30`), and the trusted directory is outside every repo. So T6's check goes
  right after the file path is read. The bash guard compiles its built-in rules before it checks scope
  (`hooks/kit-guard-bash.sh:35`), so its rule applies everywhere.
- *Spellings.* R10's rule matches the directory as absolute, `~/`, `$HOME/` and `${HOME}/`, and
  `hw_protected_globs` prints the absolute and `~/` forms. Every form beyond the four is the review's.
- *The R18 step's shape, which T8's test-writer and implementer share:* the FAIL line is followed by a line that
  starts with `Step 1` and says to run the bare command as a Bash tool call in this session. Next is a line holding
  exactly `<VERIFY_CMD> <VERIFY_FAST_MODE>` after its indent. Then a `Step 2` line says to rerun
  `hawthorne preflight <slugs>`.
- *T4's test file is `tests/test-stamp-record.sh`, not tasks.md's `tests/test-kit-record-verify.sh`* (test layout is
  the lead's call, Delegation). Under brief 2 A, the guard refuses `kit-record-verify.sh` in command position, so a
  test with that name would be refused by name in any kit that syncs this core.
- *Production actions:* none. Nothing is deployed, migrated or published, and no hosted database is involved.

## Needs attention

1. **Brief 1 has no safe default.** The user answers it at S2 prep, before `hawthorne init`. Under B, the user makes
   the three locked-test edits (`tests/test-install-hooks.sh:140`, `:163-164` and
   `tests/test-install-review-s4c.sh:59-64`) and commits them on main before S2 starts.
2. **The campaign's Definition of done asks for "a value in at least one mock kit"** for every new key.
   `VERIFY_STAMP_TRUSTED` gets one only in the tests' scratch copies (see "Settled"). The lead's `moab exit` note for
   S2, and release-0-4-0's MIGRATION section, should say so.
3. **Known limits for the review, not fixed here:**
   - R10 and Hawthorne's protected-path rule read command text. `cd <dir> && echo x > f` names the directory before
     the write verb, so it isn't refused. The sandbox's write list is the boundary.
   - `hw_protected_path` matches paths relative to a root, so in a run, file tools under the trusted directory are
     stopped by the test guard (R9), not by the run's guard.
   - Under brief 2 A, a copy of the hook under another name still forges when the sandbox is off.
4. **This repo's own sessions use the web kit's vendored core 0.3.2,** so none of S2's hooks guard tonight's run.
   The tests drive the hooks by path.
5. **The review also reads three choices made here:**
   - with the key empty, health prints no line for the new hook;
   - R14's health check reads the hook's preconditions, not a recorded probe;
   - R4's mode test is a whole-word match.

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is
  `EXTRA_FAST_CMD=tests/run.sh`, which runs every `tests/test-*.sh` (in parallel since D-5 A) and then shellcheck.
  It takes about 5 min. shellcheck 0.11.0 is installed (`/usr/bin/shellcheck`). Each task's verify is its own test
  file(s), then `agent-verify fast`. Tasks never run `full`. The lead runs `agent-verify full` on the ship branch
  after T9, in the background, while the reviewer reads.
- **Tests first, inside each id (core-config-trust D-1 A).** The test-writer writes only the files under *tests*, and
  commits them as `test(Tn): …`. The implementer then writes only the files under *code*, and commits them as
  `feat(Tn): …`. A wrong test goes back to the test-writer. Once a test is committed, the test guard locks it, so a
  later fix goes in a new file.
- **Order: T2, T4, T6, T8, T9.** This is tasks.md's order, and every task shares a file or a function with the one
  before:
  - T2 and T4 share `hooks/kit-record-verify.sh`;
  - T4 and T6 share `lib/kit-common.sh`;
  - T8's preflight reads T6's `kit_stamp_ok`;
  - T8 and T9 share `bin/kit-info`, and T9 probes T4's hook;
  - T2 and T9 share `release-notes.md`.

  Hawthorne runs one foreground task at a time, so the chain costs nothing.
- **What S1 owns, which S2 leaves alone.** S1 adds these:
  - `kc_trust` and its priming, in `lib/common.sh`, each CLI, and right after `kit_scope` in the three kit hooks;
  - `kit__policy_files`, `kit_protected_test` and `kit_vendored`, in `lib/kit-common.sh`;
  - `base_branch`;
  - three `bin/kit-info` health items: the base-branch WARN, `health_config_trust` and the test-globs FAIL;
  - the `BASE_BRANCH_FALLBACKS` row after `WORKSPACE_REPOS`, in `lib/adapter.sh`, the fixtures and ADAPTER.md's
    "Repo shape";
  - in ADAPTER.md, the adapter.sh function rows, the policy-file exit table and "Approved config";
  - the mock functions.

  S2 doesn't edit any of these lines. Its hook changes sit next to them:
  - in the gate, the stamp check and its message;
  - in the test guard, a check before `hook_root`;
  - in the bash guard, a built-in rule in `lib/kit-rules.sh`.

  In `lib/hawthorne/policy.sh`, the lead's uncommitted SC2154 lines near `:80` (campaign D-6 A) aren't S2's. T6
  touches `hw_protected_globs` (`:29`) only.
- **e2e:** no e2e task. `kit-info slots e2e` gives the kit's Playwright slot, for UI and HTTP journeys, and this spec
  changes neither. Its changes are to hooks and command-line tools. Each task's bash test drives them end to end,
  through the real hook scripts and `bin/` commands, with Claude Code's JSON payloads, under `tests/lib.sh`'s
  throwaway `HOME`.
- **Frozen here:**
  - every existing `tests/test-*.sh`, plus `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`;
  - every existing mock line;
  - `hooks/hawthorne-*.sh`, `hooks/kit-format-and-lint.sh`, `lib/verify/`, `bin/agent-verify` (the in-checkout
    stamp's writer and format), `lib/moab/`, `lib/status/` and `tools/`. One exception, for T10 only (D-4 A): the
    line that prints the stamped fingerprint, with `VERIFY_STAMP_TRUSTED` set;
  - in `lib/hawthorne/policy.sh`, `HW_FORBIDDEN`'s entries, apart from the protected path R11 adds.

  A task that needs anything else frozen stops and reports it.
- **Rules for every task:**
  - A new test file must be mode 100755 (`git ls-files -s`) and `shellcheck -x -S style` clean from the repo root
    before its first commit. It must hold no run of twelve digits (write `touch -d @<epoch>`). It sources
    `tests/lib.sh` and calls the core by path (`$CORE/hooks/...`, `$CORE/bin/...`). It covers both mocks wherever
    the code reads the adapter, through scratch copies under `$WORK` that append `VERIFY_STAMP_TRUSTED` (and, on
    the workspace mock, `VERIFY_STAMP`). Aim for under a minute: property cases call sourced functions, not a hook
    per case.
  - The trusted directory in every test is under `tests/lib.sh`'s `HOME` (`~/.local/state/<name>/stamps`). Tests
    that check permissions read the mode with `stat`, and never assume a umask.
  - Tests set `CLAUDECODE` explicitly in each case that depends on it. An agent's test run inherits
    `CLAUDECODE=1`.
  - Pin only what you depend on. Never pin `KA_KEYS`' length, `kit-info`'s line counts or the whole health output.
  - The test-writer checks the cases against a throwaway reference implementation in `$TMPDIR`, and puts the
    signatures later code calls in the test's header comment. The implementer adopts that reference (journal,
    S3a/S4a).
  - Capture first, then grep; never `cmd | grep -q` under `pipefail`. A guard never reads an empty capture as
    "allow" (AGENTS.md, Traps).
  - Hooks and their libraries read keys with `ka_val`, never `$(ka_get`, because R39's locked static check
    (`tests/test-kit-hooks-health.sh:67-69`) covers every `hooks/kit-*.sh`. No new `ka_call` (R41, `:74-76`).
  - Synthetic data only. Payloads and fixtures are written under `$WORK` at test time. No test, fixture or commit
    message names a deploy command, an env file, git's hook-skipping flag, or one of the user's Moab commands
    (CLAUDE.local.md).
  - Commit named paths only (`git add <files>`), never `-A`.

## Tasks

### T2: The interface: both keys, the registry entry, a stub hook, docs and fixtures (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-stamp-trust.sh && agent-verify fast`
- goal: register `VERIFY_STAMP_TRUSTED` and `PREFLIGHT_VERIFY`, register `record-verify` with a stub that exits 0,
  and document both stamps
- requirements: R1, R2, R16, R23, R24, R25, R26, R27
- size: M (about 160 lines: a test of about 90; 2 `lib/adapter.sh` lines, 1 registry line, a 4-line stub, about 30
  ADAPTER.md lines, 2 MIGRATION.md lines, 4 fixture lines, 1 mock line and about 15 release-note lines)
- milestones: none (requirements.md has none)
- owns:
  - tests (test-writer): `tests/test-kit-info-stamp-trust.sh` (new). The cases:
    - with no adapter, on both mocks, `kit-info get` and `--json` give `VERIFY_STAMP_TRUSTED` empty and
      `PREFLIGHT_VERIFY` `run`. The web mock's `PREFLIGHT_VERIFY` reads `source adapter`;
    - `hooks/kit-hooks.json` has exactly `{"id": "record-verify", "event": "PostToolUse", "matcher": "Bash",
      "script": "hooks/kit-record-verify.sh", "timeout": null, "needs": ["VERIFY_STAMP"]}`, last. The needs are
      `["VERIFY_STAMP_TRUSTED"]` if brief 1 is B;
    - the script is executable, and exits 0 with nothing on stdout for an empty, a non-JSON and a Bash payload;
    - MIGRATION.md has both rows with `(0.4.0)` and the defaults `(none)` and `run`;
    - ADAPTER.md's "Verification" has both keys, and "The stamp" names `VERIFY_STAMP_TRUSTED`, the bare-command
      rule and the sandbox as the boundary. The hooks-file paragraph names `hooks/kit-record-verify.sh`;
    - `docs/specs/core-stamp-trust/release-notes.md` exists, and CHANGELOG.md has no `## Unreleased` (R26);
    - neither committed mock sets `VERIFY_STAMP_TRUSTED` (R25, "Settled").
  - code (implementer):
    - `lib/adapter.sh` (two `KA_KEYS` rows after `VERIFY_STAMP`, with design §4's text);
    - `hooks/kit-hooks.json` (one entry, last);
    - `hooks/kit-record-verify.sh` (new: the stub, with a header naming T4);
    - `ADAPTER.md` ("Verification" rows, "The stamp" rewritten for both stamps, and the hooks-file paragraph);
    - `MIGRATION.md` (two rows);
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (two lines each);
    - `tests/mocks/web/kit/adapter.conf` (append `PREFLIGHT_VERIFY=run`);
    - `docs/specs/core-stamp-trust/release-notes.md` (new: a CHANGELOG line for each behaviour, C-15 and C-10).
- deps: none (S1 merged)
- before committing, the locked suites that read these files:
  - `tests/test-kit-info.sh`, `test-migration.sh`, `test-kit-hooks-health.sh`, `test-install-hooks.sh`,
    `test-install-review-s4c.sh` and `test-install.sh`;
  - `test-install-settings.sh`, `test-install-mocks.sh`, `test-install-keys.sh`, `test-kit-hooks-keys.sh`,
    `test-verify-keys.sh`, `test-verify-format.sh` and `test-steps-docs.sh`.
- risk: medium. It's the shared interface. The registry feeds the installer, `kit-info health` and the release check.
  A misplaced row breaks the locked order checks. Brief 1 decides whether it can pass.

### T4: The record hook and its library functions (tasks.md T3 + T4)
- verify: `bash tests/test-stamp-record.sh && agent-verify fast`
- goal: `hooks/kit-record-verify.sh` writes `<dir>/<sha256 of the scope root>` only after a bare verify that passed
  on the tree it hashes
- requirements: R3, R4, R5, R6, R13, R14 (the hook's side), R27
- size: L (about 260 lines: a test of about 170, about 65 of hook and about 25 in `lib/kit-common.sh`). It's kept
  whole because the hook and its two functions are one unit, and most of the test is a table of payloads. The code
  alone is M.
- milestones: none
- owns:
  - tests (test-writer): `tests/test-stamp-record.sh` (new). The header quotes the payload facts in "Settled", with
    their source. Payloads go to the hook by path, on scratch copies of both mocks, with the in-checkout stamp
    written by `kit_stamp_write` and stub verify output in `.tool_response.stdout`. The cases:
    - a bare `fast`, a bare `full --all` and a bare `fast -v`, each with leading and trailing blanks, record. The
      file is named by the scope root's sha256 and holds the fingerprint and a newline. The directory is mode 0700,
      and is created when it's missing;
    - none of these record (R5, as a table run through the hook):
      - piped, `cd x &&`, `; true`, `|| true`, `&`, `FOO=1 …`, `bash -c '…'`, `(…)` and `> log`;
      - an unknown word after the mode;
      - a failing run, a passing line for the other mode, a `SKIPPED BY` line, and the pass line not last (a line
        after it);
      - `paths` and `diff`, and an `echo` of a passing line;
      - a fingerprint unlike the in-checkout stamp's, and no in-checkout stamp;
      - a string `tool_response`, `interrupted: true` and `run_in_background: true`;
    - ANSI colour around the pass line still records (the strip);
    - the workspace mock's `ws-verify quick` and `ws-verify release` record at the workspace root. A repo's linked
      worktree gets its own file;
    - with the key empty: nothing records, and the hook exits 0 even when `lib/common.sh` can't load (a scratch core
      copy). A logging `jq` shim first on PATH is never called for a non-verify command (R13);
    - R14: jq missing, a library that won't load, and bad JSON on a bare verify all record nothing and exit 0;
    - an existing trusted file is replaced atomically: no `*.tmp.*` file is left behind.
  - code (implementer):
    - `hooks/kit-record-verify.sh` (design §1's steps 1-6, replacing the stub);
    - `lib/kit-common.sh`: `kit_trusted_stamp_file` and `kit_trusted_stamp_write`, after `kit_stamp_ok`, as design
      §1 gives them. `kit_stamp_ok` is T6's.
- deps: T2
- before committing: `tests/test-kit-hooks-health.sh` (R39, R41 and the registry), `tests/test-kit-common.sh` and
  `tests/test-verify-stamp.sh`.
- risk: high. A new hook on every Bash call writes the record the gate trusts. The bare-command rule is what keeps
  forging hard. It gets the Codex second opinion and the extra review round.

### T6: The gate, the guards, settings and protected paths (tasks.md T5 + T6)
- verify: `bash tests/test-kit-stamp-trusted.sh && bash tests/test-stamp-record.sh && agent-verify fast`
- goal: with the key set, Stop passes only on the trusted stamp; the directory is refused to file tools, to shell
  writes, in the generated settings and in a run
- requirements: R7, R8, R9, R10, R11, R12, R25, R27
- size: L (about 270 lines: a test of about 180, and about 90 of code across seven files). Each file's part is small
  and they share one test, so splitting them costs more than it saves. The code alone is M.
- milestones: none
- owns:
  - tests (test-writer): `tests/test-kit-stamp-trusted.sh` (new). On scratch copies of both mocks with the key set,
    unless a case says otherwise:
    - Stop: an in-checkout stamp written by `kit_stamp_write` (the agent's forgery) doesn't pass. A trusted stamp
      written by `kit_trusted_stamp_write` passes, and a stale one blocks. SubagentStop is the same;
    - R12, as a property over 200 seeded cases (`RANDOM=<seed>`):
      - each case draws the in-checkout stamp (none, stale or matching), the trusted stamp (none, stale or
        matching) and the changed source (some or none);
      - with the key set, Stop passes only when 0.3.2 would, or when the trusted stamp matches;
      - nothing passes on the in-checkout stamp alone;
    - the block message has R8's line, naming the mock's `VERIFY_CMD` and fast mode;
    - the test guard refuses Write, Edit and MultiEdit under the directory by its absolute path, through a symlink
      to it, and from a cwd outside every repo (exit 2, naming the rule). A file beside the directory is allowed;
    - the bash guard refuses `echo x > <dir>/f`, `tee`, `rm`, `mv`, `cp`, `touch`, `ln`, `chmod`, `truncate` and
      `sed -i` into it, for each of the four spellings in "Settled". `cat <dir>/f` and `ls <dir>` are allowed;
    - brief 2 A: the bash guard refuses `<core>/hooks/kit-record-verify.sh`, `bash <it>`, `printf x | <it>` and any
      command naming `kit_trusted_stamp_write`. `cat <it>` and `grep x <it>` are allowed;
    - `ki_settings_layers` adds `Edit(<dir>/**)` for a directory outside `~/.config/<KIT_NAME>/`, and doesn't add a
      second deny for one inside it;
    - `hw_protected_globs` prints both forms of the directory. A run's forbidden check refuses a write into it and
      allows a read (the contract's two sides, in this new file);
    - with the key empty, on the mocks as committed: an in-checkout stamp passes Stop, nothing above is refused,
      and the settings layer and `hw_protected_globs` are byte-identical to 0.3.2's.
  - code (implementer):
    - `lib/kit-common.sh` (`kit_stamp_ok` only);
    - `hooks/kit-require-verify.sh` (R8's line in the block message);
    - `hooks/kit-guard-tests.sh` (the directory check, right after the file path is read);
    - `lib/kit-rules.sh` (the built-in rule, built when the key is set, plus brief 2 A's two names);
    - `hooks/kit-guard-bash.sh` (only if the rule needs a line there);
    - `lib/install/settings.sh` (`ki_settings_layers`);
    - `lib/hawthorne/policy.sh` (`hw_protected_globs` only).
- deps: T4
- before committing, the locked suites that read these files:
  - `tests/test-kit-stop-gate.sh`, `test-kit-common.sh`, every `test-kit-guard-*.sh`, `test-kit-fail-closed.sh`,
    `test-kit-rules.sh` and `test-kit-review-fixes.sh`;
  - `test-install-settings.sh`, `test-contract.sh`, `test-hawthorne-session-env.sh` and
    `test-kit-hooks-health.sh`.
- risk: high. The Stop gate, both kit guards, the installer's settings and a run's controls all change, and each
  must stay fail-closed. With the key empty, every one must be 0.3.2's. It gets the Codex second opinion and the extra
  round (S2 exit 5).

### T8: Preflight from the stamp, its health lines and the prep step (tasks.md T7 + T8)
- verify: `bash tests/test-hawthorne-preflight-stamp.sh && agent-verify fast`
- goal: `PREFLIGHT_VERIFY=stamp` inside Claude Code checks the trusted stamp of the main checkout instead of building;
  anything else runs verify as 0.3.2 does
- requirements: R17, R18, R19, R20, R21, R22, R27
- size: M (about 190 lines: a test of about 140, about 30 in `cmd_preflight`, about 15 in health and 3 skill lines)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-hawthorne-preflight-stamp.sh` (new). `VERIFY_BIN` is a stub that appends to a
    log and fails, so any call to it shows. The cases:
    - stamp, with `CLAUDECODE=1`: a matching trusted stamp passes, with "recorded" and a time in the line, and the
      log stays empty;
    - stale, missing, and in-checkout-only stamps each FAIL with R18's step lines ("Settled"), and verify isn't
      called;
    - stamp with `CLAUDECODE` unset: verify runs (the log has one call), and the result is 0.3.2's;
    - `run`, and the key unset: verify runs, as 0.3.2;
    - stamp with `VERIFY_STAMP_TRUSTED` empty FAILs naming it, and an in-checkout stamp doesn't help (R20);
    - `kit-info health` FAILs on `stamp` without `VERIFY_STAMP_TRUSTED` (R20), and on `PREFLIGHT_VERIFY=sometimes`
      (R21). The latter's preflight runs verify;
    - on a scratch copy of the workspace mock, the workspace root's trusted stamp is the one read;
    - `skills/hawthorne/SKILL.md`'s prep step names `PREFLIGHT_VERIFY` and the bare verify command (R22).
  - code (implementer):
    - `lib/hawthorne/run.sh` (the verify check in `cmd_preflight`, `:196-203`; `hw_mtime` gives the time);
    - `bin/kit-info` (the two health lines);
    - `skills/hawthorne/SKILL.md` (one sentence in the prep step, `{{VERIFY_CMD}} {{VERIFY_FAST_MODE}}`).
- deps: T6
- before committing: `tests/test-contract.sh`, `tests/test-pipeline-skills.sh`, `tests/test-pipeline.sh`,
  `tests/test-hawthorne-session-env.sh`, `tests/test-kit-info.sh` and `tests/test-moab.sh`. The last is slow; run it
  once, at the end.
- risk: high. Preflight decides whether a night starts on a passing base. A wrong check here starts a run on a base
  nothing built. `CLAUDECODE` is the switch, so both sides need cases.

### T9: Health for the trusted stamp, and the release notes (tasks.md T9)
- verify: `bash tests/test-kit-info-stamp-dir.sh && bash tests/test-kit-info-stamp-trust.sh && agent-verify fast`
- goal: `kit-info health` FAILs on a bad `VERIFY_STAMP_TRUSTED`, on a record hook that can't run, and prints nothing
  for the hook while it's off
- requirements: R14 (health), R15, R26, R27
- size: M (about 150 lines: a test of about 100, about 40 in `bin/kit-info` and about 5 release-note lines)
- milestones: none
- owns:
  - tests (test-writer, first in this task): `tests/test-kit-info-stamp-dir.sh` (new). On scratch copies of both
    mocks:
    - `VERIFY_STAMP_TRUSTED` relative, inside the repo, inside a workspace repo and inside the workspace root each
      FAIL, naming the key. An absolute path and a `~/` path outside them pass;
    - the key set with `VERIFY_STAMP` empty FAILs (R15);
    - R14: with jq hidden from the hook's PATH, with a copied core whose `lib/kit-common.sh` won't load, and with
      the hook not executable, health FAILs naming `hooks/kit-record-verify.sh`. A clean copy prints
      `PASS hooks hooks/kit-record-verify.sh: …`;
    - with the key empty, on the mocks as committed: no health line names `kit-record-verify`, and the Stop gate's
      own line is unchanged.
  - code (implementer): `bin/kit-info` (`health_hooks`' "off" line and a precondition check for the record hook, and a
    `VERIFY_STAMP_TRUSTED` section), `docs/specs/core-stamp-trust/release-notes.md` (the health lines, and a final
    read against R1-R26).
- deps: T8
- before committing: `tests/test-kit-hooks-health.sh`, `tests/test-verify-format.sh` (the Stop gate's line, byte for
  byte), `tests/test-install-mocks.sh` (both mocks health-clean), `tests/test-verify-health.sh` and
  `tests/test-kit-info.sh`.
- risk: medium. It's only health, but it's the FAIL that R14 relies on, and health output is pinned by many locked
  tests.

### T10: The trusted-stamp race (review finding 1) and the guard review's G1-G4 (S2b, D-4 A)
- verify: `bash tests/test-stamp-trust-review-s2b.sh && bash tests/test-stamp-trust-review-s2.sh && bash tests/test-stamp-record.sh && agent-verify fast`
- goal: a trusted record is tied to the call that passed, by the fingerprint verify printed in that call's output,
  never by the agent-writable in-checkout stamp alone; the guard gaps G1-G3 close, and G4's over-reach goes
- requirements: R4 (amended by D-4 A), R5, R10, R11, R12. Decisions: D-4 A, D-3 A (kept: the one-argument
  `kit_trusted_stamp_write`), campaign D-10 A
- size: L (about 260 lines: a test of about 180, about 5 in verify, about 15 in the hook, about 30 in the guard rules
  and `hw_protected_globs`, about 3 in the installer, about 15 of docs)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-stamp-trust-review-s2b.sh` (new). The cases are tasks.md T10's, on both mocks.
    Start from the review's repros (`/tmp/claude-1000/review-st/` `r1-race-swap.sh`, `r4-codex-items.sh` (b);
    `/tmp/claude-1000/review-st2/` `r1-guard-gaps.sh` A and D, `r5-overreach.sh`, `r6-old-rules.sh`, if still there)
    and the findings (`.agent/tmp/review-core-stamp-trust-s2.md` and `-s2-r2.md` in the main checkout). The race case
    drives the real hook with the payload of a real `agent-verify fast` call and a tree swapped after it. Write the
    repro scripts with the file tools and run each by path.
  - code (implementer): `lib/verify/modes.sh` (`write_stamp`) or `bin/agent-verify`: the fingerprint line, printed
    only with `VERIFY_STAMP_TRUSTED` set, just before the summary; `hooks/kit-record-verify.sh` (R4's amended bullet:
    read the line just before the summary, record only when it equals the tree's fingerprint and the in-checkout
    stamp); `lib/install/settings.sh` (G1), `lib/kit-rules.sh` (G2-G4), `lib/hawthorne/policy.sh`
    (`hw_protected_globs` only, G2), ADAPTER.md (the window left open: a swap while verify runs),
    `docs/specs/core-stamp-trust/design.md` ("Failure modes"), `docs/specs/core-stamp-trust/release-notes.md`.
- deps: T9 (merged in S2). Runs after core-config-trust's T13 in S2b; the two share no file.
- before committing: `tests/test-stamp-record.sh`, `tests/test-kit-stamp-trusted.sh`,
  `tests/test-stamp-trust-review-s2.sh`, `tests/test-hawthorne-preflight-stamp.sh`, `tests/test-verify-format.sh`
  (byte for byte, key unset), `tests/test-kit-rules.sh`, `tests/test-install-settings.sh` and
  `tests/test-contract.sh`. If a locked test pins agent-verify's output line by line with the key set, stop and
  report it (D-4's "what would change it").
- risk: high. It's the record hook, the bash guard and verify's output. G4 loosens S2's own rules (never main's), so
  it gets a guard review with a Codex second opinion (AGENTS.md). A finding that only tightens is fixed with a test;
  anything else is filed as a brief.

### T11: The S2c fix-round review's finding 1, the record-hook rule's bare `)`, and findings 2-3 as known gaps (S2d, D-6 B)
- verify: `bash tests/test-stamp-trust-review-s2d.sh && bash tests/test-stamp-trust-review-s2c.sh && bash tests/test-stamp-trust-review-s2b.sh && agent-verify fast`
- goal: text that only mentions the record hook after a `)` passes again, as on main; every refusal S2c pins still
  holds; the spellings left open are named in ADAPTER.md, not claimed closed
- requirements: R10. Decisions: D-6 B, D-4 A (kept), campaign D-13 A
- size: S (about 90 lines: a test of about 70, about 3 in `lib/kit-rules.sh`, about 15 of docs)
- milestones: none
- owns:
  - tests (test-writer): `tests/test-stamp-trust-review-s2d.sh` (new). The cases are tasks.md T11's: part B of the
    review's `g4-corpus.sh` as pass cases, its case-arm and `;;` shapes as refuse cases. Repros and findings in the main
    checkout: `.agent/tmp/review-st3-r2/` (copied from `/tmp/claude-1000/review-st3-r2/` at the check-in) and
    `.agent/tmp/review-core-stamp-trust-s2c-r2.md`. Write the repro scripts with the file tools and run each by path.
  - code (implementer): `lib/kit-rules.sh` (the record-hook rule's command start: drop the bare `)`, add the `case ...
    in` and `;;` alternatives), ADAPTER.md (the known gaps: findings 2 and 3, and the first S2c review's finding 5),
    `docs/specs/core-stamp-trust/release-notes.md` (the "again refuses" line).
- deps: T10 (merged in S2c). Runs before core-config-trust's T15 in S2d; the two share ADAPTER.md only, in different
  sections, so T15's worktree starts after T11's merge.
- before committing: `tests/test-stamp-trust-review-s2c.sh`, `-s2b.sh`, `-s2.sh`, `tests/test-stamp-record.sh`,
  `tests/test-kit-stamp-trusted.sh`, `tests/test-kit-rules.sh` and `tests/test-contract.sh`.
- risk: medium. It's the bash guard, and it narrows S2c's own rule (never main's), so it gets a guard review with a
  Codex second opinion (AGENTS.md). A finding that fails open against main gets one tightening fix with a test; any
  other is recorded in ADAPTER.md as a known limit for 0.4.1 (campaign D-13 A), not another round.

## S2d (campaign D-13 A, D-6 B)

| step | estimate |
|---|---|
| core-stamp-trust T11: test-writer 20, implementer 15, locked suites 5, fast 5 | 45 min |
| full in the background (10), guard review with Codex (45-85), a tightening fix with fast (30), verifier (15) | 1.2-2.3 h |

core-config-trust's T15 shares the run: its plan.md, "S2d". S2c measured 2.8 h for T10 and T14, each with a review, a
fix round and the fix round's review. S2d has no planned fix round.

## S2c (campaign D-11 A, D-5 A)

T10 parked in S2b on two locked tests that fed the hook pass output with no fingerprint line. Under D-5 A the user's
locked edit is on main before S2c: the pass stubs in `tests/test-stamp-record.sh` (`web_pass`, `ws_pass`, their ANSI
case, and `hook()` putting in the in-checkout stamp's fingerprint for `@FP@`) and `tests/test-stamp-trust-review-s2.sh`
(`pass_out`) print `fingerprint: <hex>` just before the summary. Checked at the check-in: both pass on main and on
S2b's reference implementation. T10 is as specced (no R4 change).
- The test-writer's step is done: commit 5c18cb7 on branch `worktree-agent-a2ab34bd12b84138b` adds
  `tests/test-stamp-trust-review-s2b.sh`. Cherry-pick it into T10's worktree first. Once it's committed there, the test
  guard locks it, so any fix to it goes in another new file.
- S2b's reference passes it, and every locked suite once the edit is in (`/tmp/claude-1000/t10x/ref`, scratch, so
  it may be gone). Use it as a guide only; the implementer writes the change.

| step | estimate |
|---|---|
| core-stamp-trust T10: cherry-pick the tests, implementer 25, locked suites 5, fast 5 | 40 min |
| full in the background (10), guard review with Codex (45-85), a tightening fix with fast (30), verifier (15) | 1.7-2.3 h |

## S2b (campaign D-10 A)

Same figures as "Night" below, with S2's measured run (5.7 h for six tasks and two review rounds) as the check.

| step | estimate |
|---|---|
| core-config-trust T13: test-writer 20, implementer 15, locked suites 3, fast 5 | 45 min |
| core-stamp-trust T10: test-writer 30, implementer 20, locked suites 3, fast 5 (test-writer during T13's fast) | 55 min |
| per spec: full in the background (10), guard review with Codex (45-85), a tightening fix with fast (30), verifier (15) | 1.7-2.3 h each |
| **total** | **about 5-6 h, of 8 h** |

An estimate from earlier nights, not a measurement. A second fix round on either spec doesn't fit and goes to the next
check-in as a brief.

## S2 exit criteria, and what proves each

| # | criterion (campaign.md, S2) | proved by |
|---|---|---|
| 1 | every task done; tests/run.sh passes with shellcheck run | each task's `agent-verify fast`, last on the ship branch after T9; then the lead's `agent-verify full` |
| 2 | only a bare `fast\|full` pass records; piped, `cd … &&`, `; true`, `\|\| true`, failing and `paths` runs don't; a Write or Edit into the directory is refused | T4 (the record table, both mocks); T6 (the test guard's Write, Edit and MultiEdit cases) |
| 3 | with the key set, an agent-written in-checkout stamp doesn't satisfy Stop; unset, the gate is 0.3.2's | T6 (the forgery case and the R12 property); every locked gate test, run unchanged by each `fast` |
| 4 | `PREFLIGHT_VERIFY=stamp` passes on a matching trusted stamp without running verify, FAILs on stale or missing with a numbered step, and is a health FAIL without the key | T8 (the stub's empty log, R18's step lines, R20's health case) |
| 5 | review with the Codex second opinion and one more round | the stage's wrap-up after T9, not a task: the reviewer on T4, T6, T8 and T9, then the fix round's own review (AGENTS.md: it touches hooks, guards and the installer) |

## Night

This estimate uses the core-workflow journal's figures, as S1's plan did: test-writers at 10-25 min, implementers at
1-15 min, and a guard re-review at 41-85 min. It uses D-5 A's figure for `fast`: about 5 min (measured at 3.5-4 min
for the tests at 8 jobs, plus shellcheck). The locked suites before a commit take about 2-3 min.

| step | estimate |
|---|---|
| T2: test-writer 15, implementer 10, locked suites 3, fast 5 | 35 min |
| T4: test-writer 25, implementer 15, fast 5 | 45 min |
| T6: test-writer 25, implementer 15, locked suites 3, fast 5 | 50 min |
| T8: test-writer 20, implementer 12, fast 5 (plus test-moab once) | 40 min |
| T9: test-writer 15, implementer 10, fast 5 | 30 min |
| wrap-up: full in the background (about 10), reviewer and Codex (60), fix round with its tests and fast (35), one more round (45-85), verifier (15) | 2.6-3.3 h |
| **total** | **about 6-6.6 h, of a 6-8 h budget** |

That's an estimate from earlier nights, not a measurement of these tasks. Prep isn't in it (the two briefs, and
under brief 1 B the user's locked edits). A retry of one task (about 40 min) still fits in 8 h. A second fix round
doesn't fit, so it goes to the next check-in as a brief (campaign "Risks").

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | M | - | - | Interface: VERIFY_STAMP_TRUSTED, PREFLIGHT_VERIFY, record-verify entry and stub, docs, fixtures |
| T4 | L | T2 | - | Record hook: bare-verify rule, pass line, fingerprint match, trusted stamp write |
| T6 | L | T4 | - | Stop gate trusts only the trusted stamp; test guard, bash guard, settings deny, protected path |
| T8 | M | T6 | - | Preflight from the trusted stamp under CLAUDECODE, its health lines, the prep step |
| T9 | M | T8 | - | Health for VERIFY_STAMP_TRUSTED and the record hook, and the release notes |
| T10 | L | T9 | - | The trusted-stamp race: the record hook checks the fingerprint verify printed; guard review G1-G4 (S2b, D-4 A) |
| T11 | S | T10 | - | S2c fix-round review: the record-hook rule's bare `)` goes; findings 2-3 as known gaps in ADAPTER.md (S2d, D-6 B) |

Critical path: T2 → T4 → T6 → T8 → T9, all of it, because every task shares a file or a function with the one before.

```mermaid
graph TD
  T2["T2 interface (M)"] --> T4["T4 record hook (L)"]
  T4 --> T6["T6 gate, guards, settings, protected path (L)"]
  T6 --> T8["T8 preflight from the stamp (M)"]
  T8 --> T9["T9 health and release notes (M)"]
  T9 --> R["wrap-up: full, review + Codex, one more round, verifier"]
  R --> T10["T10 trusted-stamp race and G1-G4 (L), in S2b"]
  T10 --> T11["T11 the bare ) and the known gaps (S), in S2d"]
```
