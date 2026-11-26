# core-config-trust: approved config, base fallbacks and repo-derived test globs

Piece a of campaign core-0-4-0 (stage S1), shipping in 0.4.0. Plan items C-1, C-20 and C-22 of
`~/kits/core-0.4.0-plan.md`, checked by `~/kits/core-0.4.0-audit/audit.md`. Neither file ships; this spec carries
what the work needs.

**Approved** by the user on 2026-11-26, as written, with its three assumptions and no dates.

**Open decisions:** none. The assumptions a reviewer should check are listed under "Assumptions" at the end.

**Already decided:** campaign D-1 (A): this piece is in 0.4.0 with C-20 and C-22, because they sit in C-1's files.

## Context

**The problem.** Three gaps keep a kit from using the core's hooks and agent-verify without loss:
- **C-1.** Some kits approve a repo's config and policy files before an unsandboxed verify reads them, because an agent
  can edit those files. The core reads the live file everywhere (`config_files`, `lib/common.sh:45-54`; `cfg_get`;
  `av_load_config`, `lib/verify/config.sh`; `kit__policy_files`, `lib/kit-common.sh:122-140`), so such a kit keeps its
  own copies of the hooks and agent-verify. Today, an agent that edits `PROTECTED_TESTS` or `VENDORED_PATHS` in the
  repo config narrows what the guards check (plan F-9).
- **C-20.** `base_branch` (`lib/common.sh:86-91`) falls back to `main`, then `master`. A repo whose base is another
  name and has no `origin/HEAD` gets no base. The test guard then locks HEAD, and the Stop gate sees only uncommitted
  files.
- **C-22.** The protected-test globs are the built-in list plus `PROTECTED_TEST_GLOBS`. A kit whose test layout comes
  from each repo's build config (a test root named there) can't add those paths without its own edit hook.

**Who uses it:** kit authors (through `kit/adapter.sh` and `kit/adapter.conf`) and, through them, every agent whose
edits and commands the hooks check. The user sees new `kit-info health` lines.

**Why now:** the work kit's agent-verify switch (its D-6) and the hooks deletions wait on C-1, and C-20 and C-22 sit
in the same reads. Cut 1 of the campaign (0.4.0) starts here.

## Requirements

### Approved config and policy files (C-1)
- R1. WHEN the core is about to read a repo config file (each `REPO_CONFIG` entry `config_files` finds) or a policy
  file (`deny-commands`, `allow-commands`) AND the kit's `adapter.sh` defines `kit_config_file`, THE core SHALL call
  `kit_config_file <absolute path> <config|deny|allow>` (through `ka_call`) and act on its exit code as R2 to R6 say.
- R2. IF `kit_config_file` exits 0 for a `config` or `allow` file THEN THE core SHALL read the absolute path it
  printed instead of the file.
- R3. IF `kit_config_file` exits 1 for a `config` or `allow` file THEN THE core SHALL read nothing from that file.
- R4. IF `kit_config_file` exits 2 for a `config` file THEN agent-verify SHALL print the function's first output line
  and exit 1 before it runs any step, writing no stamp, AND every other reader (the hooks, `cfg_get`, kit-status,
  Hawthorne, Moab, kit-info) SHALL read nothing from that file. For an `allow` file, exit 2 reads nothing, as exit 1.
- R5. IF `kit_config_file` exits 3 THEN THE core SHALL read the file itself, as 0.3.2 does.
- R6. IF `kit_config_file` exits with any other code, crashes, or exits 0 without printing the absolute path of a
  readable regular file THEN THE core SHALL refuse:
  - a hook SHALL block the tool call (exit 2) and name `kit-info health`;
  - the bash guard SHALL refuse every command, as it does for a broken policy line;
  - agent-verify, kit-status, Hawthorne and Moab SHALL exit nonzero, naming the file and the function;
  - `kit-info health` SHALL FAIL, naming the file.
- R7. WHEN `adapter.sh` doesn't define `kit_config_file` THE core SHALL read every file as 0.3.2 does and SHALL NOT
  start a child process to ask.
- R8. [PROPERTY] For a `deny` policy file, THE core SHALL always read the live file, and on exit 0 the printed copy
  too, so the lines that apply are their union: adding a deny line applies at once, and removing one waits for
  approval. Exits 1, 2 and 3 read the live file alone; R6 still refuses.
- R9. [PROPERTY] Within one process, THE core SHALL call `kit_config_file` at most once per (absolute path, role),
  and an answer for one path SHALL never be used for another. In a workspace, a file under one root is never answered
  from a file under another.
- R10. WHEN `kit_config_file` is defined THE `kit-info health` output SHALL have one line for each config and policy
  file of the current root: PASS when it reads an approved copy or the file itself (exits 0 or 3), WARN when the file
  is unapproved (exit 1 or 2, with the function's line), and FAIL as in R6.
- R11. An environment variable still wins over every config file in `cfg_get` and `av_load_config`, as in 0.3.2.

### Base-branch fallbacks (C-20)
- R12. THE core SHALL have an adapter key `BASE_BRANCH_FALLBACKS`, a space-separated list of branch names. Its default
  is `main master`.
- R13. WHEN neither `BASE_BRANCH` nor `origin/HEAD` names the base THE `base_branch` function SHALL return the first
  `BASE_BRANCH_FALLBACKS` entry that exists as a local branch, in order. IF none exists THEN it SHALL return `main`,
  as 0.3.2 does.
- R14. IF a `BASE_BRANCH_FALLBACKS` entry isn't a valid branch name (`git check-ref-format --branch`) THEN
  `kit-info health` SHALL WARN naming it, and `base_branch` SHALL skip it. An empty value SHALL count as the default.
- R15. `base_branch` SHALL read the key with `ka_val` and add no child process beyond 0.3.2's `git rev-parse` per
  entry tried.

### Repo-derived protected-test globs (C-22)
- R16. WHEN `adapter.sh` defines `kit_test_globs` AND `kit_protected_test` decides whether a file under `<root>` is a
  protected test THE core SHALL call `kit_test_globs <root>` (through `ka_call`) at most once per root per process,
  and add each non-blank, non-`#` line it prints (one glob, relative to the root) to the globs in force.
- R17. [PROPERTY] The globs `kit_test_globs` adds SHALL only add: every file protected without them is still
  protected with them. That holds whether the globs in force are the built-in and kit lists or a repo's
  `PROTECTED_TESTS`.
- R18. IF `kit_test_globs` exits 3 THEN it SHALL add nothing for that root.
- R19. IF `kit_test_globs` exits with any code other than 0 or 3, or crashes, THEN `kit_protected_test` SHALL treat
  every file under that root as protected (the test guard blocks the edit, naming `kit-info health`), AND
  `kit-info health` SHALL FAIL for that root.
- R20. WHEN `adapter.sh` doesn't define `kit_test_globs` THE `kit_protected_test` function SHALL behave as in 0.3.2
  and start no child process to ask.

### Interface and documentation
- R21. `lib/adapter.sh` SHALL list `kit_config_file` and `kit_test_globs` in `KA_FUNCTIONS`, and `BASE_BRANCH_FALLBACKS`
  in `KA_KEYS`, with its default and description.
- R22. ADAPTER.md SHALL document both functions (the adapter.sh table, with R2 to R6's exit table and R8's union) and
  the key (the Repo shape table), and say that an unapproved config file makes agent-verify refuse.
- R23. MIGRATION.md SHALL list the key in `## New adapter keys` and both functions in `## New adapter.sh functions`,
  each marked `(0.4.0)`, so the locked `tests/test-migration.sh` passes.
- R24. The kit-info fixtures (`tests/fixtures/kit-info-*.tsv`) SHALL carry the new key, and at least one mock kit SHALL
  set `BASE_BRANCH_FALLBACKS` and define both functions.
- R25. [PROPERTY] A mock's functions SHALL do nothing unless a test asks: `kit_config_file` exits 3 and
  `kit_test_globs` exits 3 unless an environment variable a test sets says otherwise. So every test file that existed
  at 0.3.2 passes unchanged on both mocks.
- R26. The spec's CHANGELOG lines SHALL be in `docs/specs/core-config-trust/release-notes.md`, for the 0.4.0 release
  stage. No `## Unreleased` heading is added to CHANGELOG.md.

### Every task
- R27. Every new test file is new (existing tests are locked), mode 100755, `shellcheck -x -S style` clean from the repo
  root, has no run of twelve digits, calls the core by path (`$CORE/...`), and runs under `tests/lib.sh`'s throwaway
  `HOME`.
- R28. Anything that reads the adapter is tested against both `tests/mocks/web` and `tests/mocks/workspace`.
- R29. `tests/run.sh` passes with shellcheck run, and `tests/test-clean.sh` passes.

## What changes, and what must not

Changes: `lib/adapter.sh`, `lib/common.sh`, `lib/kit-common.sh`, `lib/kit-rules.sh`, `lib/verify/config.sh`,
`bin/agent-verify`, `bin/kit-info`, the three kit hooks only if a refusal path needs a line, ADAPTER.md, MIGRATION.md,
`tests/fixtures/kit-info-*.tsv`, the mocks' `kit/adapter.conf` and `kit/adapter.sh` (additions only), and new test files.

Must not change: any 0.3.2 behaviour when the two functions are undefined and the key is unset; any existing test file;
an existing mock line; Hawthorne's forbidden list or the overlay; kit-status's and Moab's output.

## Out of scope
- A repo config key that exempts paths or chooses the approved copy: an agent can write the repo config (plan F-8).
- Making `PROTECTED_TESTS` add-only for every kit (plan F-9): it would change other kits' behaviour. C-1 closes it
  for kits that approve their config.
- The trusted stamp (C-15) and preflight from it (C-10): piece b, stage S2.
- How a kit approves a file. The core only asks which copy to read.

## Milestones

| id | milestone | target |
|---|---|---|

No dates: the campaign's budget (16 days from approval) is the only deadline, and its stage S1 is this spec.

## Assumptions
These are the spec's own choices, not the plan's. Say if one is wrong before approving.
- `kit_test_globs` adds to a repo's `PROTECTED_TESTS` too, not only to the built-in and kit globs (R17). The plan says
  "added to the built-in and kit globs"; adding to both only tightens.
- `BASE_BRANCH_FALLBACKS` is a plain value, not a list key, so a kit can put its own name before `master` (R12). A list
  key would always keep the defaults first.
- A crashing `kit_config_file` stops kit-status, Hawthorne and Moab as well as the hooks and verify (R6). That is
  fail-closed, and it means a broken function blocks the morning tools until it's fixed.
