# core-stamp-trust: a verify stamp agents can't forge, and preflight from it

Piece b of campaign core-0-4-0 (stage S2), shipping in 0.4.0. Plan items C-15 and C-10 of
`~/kits/core-0.4.0-plan.md`, checked by `~/kits/core-0.4.0-audit/audit.md`. Neither file ships; this spec carries
what the work needs. It builds on core-config-trust (S1), which must be merged first: C-15 trusts verify's own
result, and C-1 is what stops an agent from bending the config verify reads.

**Approved** by the user on 2026-11-26, as written, with its four assumptions and no dates.

**Open decisions:** none. The assumptions a reviewer should check are listed under "Assumptions" at the end.

**Already decided:** campaign D-1 (A): C-15 and C-10 are piece b of 0.4.0, and ship together (plan F-15).

## Context

**The problem.**
- **C-15.** The Stop gate trusts `VERIFY_STAMP`, a file in the checkout (`kit_stamp_ok`, `lib/kit-common.sh:110-117`).
  An agent can write that file, and a probe showed an agent-written stamp passes the 0.3.2 gate. A kit that needs the
  gate to hold keeps its own record hook and its own Stop gates.
- **C-10.** Hawthorne's preflight runs `VERIFY_BIN <fast>` itself (`lib/hawthorne/run.sh:196-203`). Inside Claude
  Code's sandbox, some builds can't run, so `/hawthorne prep` can't pass preflight in such a workspace. Excluding
  preflight from the sandbox widens it, and a step at the user's shell makes prep harder.

**Who uses it:** kits that need the gate to hold (by setting `VERIFY_STAMP_TRUSTED`), agents whose Stop the gate
checks, and the user at `/hawthorne prep` and `/moab checkin`.

**Why now:** the work kit's hooks deletions (its record hook and both Stop gates) and its Hawthorne preflight (HAW-4)
wait on these. C-10 needs C-15, because a preflight that trusted the in-checkout stamp would accept a forged pass.

## Requirements

### The trusted stamp (C-15)
- R1. THE core SHALL have an adapter key `VERIFY_STAMP_TRUSTED`: an absolute or `~/` directory outside every repo,
  default empty. With it empty, every behaviour in this spec is off, and the core behaves as 0.3.2.
- R2. THE core SHALL ship a PostToolUse hook for Bash, `hooks/kit-record-verify.sh`, registered in
  `hooks/kit-hooks.json` with `needs: ["VERIFY_STAMP"]` (amended 2026-11-26 by the user's answer to the S2 plan's
  brief 1, A: the web mock leaves `VERIFY_STAMP_TRUSTED` empty, and R13 has the hook exit at once then).
- R3. WHEN a Bash tool call finishes in a kit-enabled checkout AND its command is bare THE hook SHALL record the
  trusted stamp. Bare means: after leading and trailing blanks, exactly `<VERIFY_CMD> <VERIFY_FAST_MODE|VERIFY_FULL_MODE>`
  followed only by `--all` or `-v` words. No `cd … &&`, `;`, `&`, `|`, `||`, redirection, environment assignment,
  wrapper or subshell.
- R4. THE hook SHALL record only when all of these hold:
  - the last non-empty line of the tool's output, ANSI-stripped, matches `VERIFY_PASS_REGEX` and names the mode the
    command ran;
  - the output has no `SKIPPED BY` line (`lib/verify/run.sh:46`): a skip from the config and one from the
    environment print the same line, so neither records;
  - the fingerprint the hook computes itself equals the one in the checkout's `VERIFY_STAMP`, which verify wrote on
    that pass, and the one verify printed on its own line just before the summary, in that call's output (the last
    clause added 2026-11-27 by the user's answer to D-4, A: agents can write the in-checkout stamp, and a background
    shell could rewrite it after verify, so the call's own output is what ties the record to the pass).
- R5. [PROPERTY] No other command records: piped, `cd … &&`, `; true`, `|| true`, backgrounded, env-prefixed,
  failing, `paths` and `diff` runs, and any command that only prints a passing line, never write the trusted stamp.
- R6. THE trusted stamp SHALL be `<VERIFY_STAMP_TRUSTED>/<sha256 of the scope root's absolute path>`, holding the
  fingerprint and a newline, written atomically. The directory SHALL be created mode 0700.
- R7. WHEN `VERIFY_STAMP_TRUSTED` is set THE Stop gate (`hooks/kit-require-verify.sh`) SHALL pass only on a trusted
  stamp holding the scope's current fingerprint. The in-checkout `VERIFY_STAMP` SHALL no longer satisfy it.
- R8. WHEN the gate blocks with `VERIFY_STAMP_TRUSTED` set THE message SHALL say the pass counts only from a bare
  `<VERIFY_CMD> <fast>` run as a Bash tool call, with nothing around it.
- R9. THE test guard (`hooks/kit-guard-tests.sh`) SHALL refuse an Edit, Write or MultiEdit of any path under
  `VERIFY_STAMP_TRUSTED`.
- R10. THE bash guard (`hooks/kit-guard-bash.sh`) SHALL refuse a command that names the trusted directory together
  with a write (`>`, `tee`, `rm`, `mv`, `cp`, `touch`, `ln`, `chmod`, `truncate`, `sed -i`), as Hawthorne's run guard does
  for protected paths. It SHALL also refuse `kit-record-verify.sh` in command position and `kit_trusted_stamp_write`
  anywhere in a command (added 2026-11-26 by the user's answer to the S2 plan's brief 2, A); a renamed copy of the hook
  still forges with the sandbox off, so the sandbox stays the boundary (ADAPTER.md says so).
- R11. WHEN `VERIFY_STAMP_TRUSTED` is set THE installer's generated settings layer SHALL deny `Edit(<dir>/**)` unless
  `<dir>` is already under `~/.config/<KIT_NAME>/`, which it denies today. THE directory SHALL join a run's protected
  paths (`hw_protected_globs`).
- R12. [PROPERTY] Recording only adds a way to pass: with the key set, no Stop that 0.3.2 blocks passes without a
  trusted stamp holding the current fingerprint.
- R13. WHEN the hook runs on any Bash call THE hook SHALL decide "not a bare verify" with bash pattern matching
  alone, before it loads jq or the libraries, and exit 0. With the key empty it SHALL exit 0 at once.
- R14. IF the hook can't run (jq or git missing, a library won't load, bad JSON) on a command that is a bare verify
  THEN it SHALL record nothing and exit 0, and `kit-info health` SHALL FAIL. A failed record can only block a later
  Stop, never let one through.
- R15. `kit-info health` SHALL FAIL when `VERIFY_STAMP_TRUSTED` is set and isn't absolute or `~/`, is inside a repo of
  the workspace, or when `VERIFY_STAMP` is empty (R4 needs it).

### Preflight from the stamp (C-10)
- R16. THE core SHALL have an adapter key `PREFLIGHT_VERIFY`, `run` or `stamp`, default `run`. With `run`, preflight
  is as in 0.3.2.
- R17. WHILE `PREFLIGHT_VERIFY=stamp` AND `CLAUDECODE` is set, WHEN preflight reaches its verify check on a clean
  base THE core SHALL run no build. It SHALL pass only when the trusted stamp of the main checkout (the workspace root
  in a workspace) holds the current fingerprint, and say when it was recorded.
- R18. IF the stamp is missing or stale THEN preflight SHALL FAIL with a numbered, copy-ready step: run
  `<VERIFY_CMD> <fast>` as a bare command in this session, then preflight again.
- R19. WHILE `PREFLIGHT_VERIFY=stamp` AND `CLAUDECODE` is not set (`moab preflight`, `moab start`, `hawthorne start`
  from the user's shell) THE preflight SHALL run verify as `run` does.
- R20. IF `PREFLIGHT_VERIFY=stamp` AND `VERIFY_STAMP_TRUSTED` is empty THEN `kit-info health` SHALL FAIL, and
  preflight SHALL FAIL rather than accept the in-checkout stamp.
- R21. IF `PREFLIGHT_VERIFY` is neither `run` nor `stamp` THEN `kit-info health` SHALL FAIL, and preflight SHALL act as
  `run`.
- R22. `/hawthorne prep`'s skill text SHALL say, when the key is `stamp`, to run the bare verify command before
  preflight.

### Interface and documentation
- R23. `lib/adapter.sh` SHALL have both keys in `KA_KEYS`. ADAPTER.md SHALL document them (Verification and Kit hooks,
  "The stamp"), and the new hook in the hooks file's section.
- R24. MIGRATION.md SHALL list both keys in `## New adapter keys`, marked `(0.4.0)`. The kit-info fixtures SHALL carry
  them, and the web mock SHALL set `VERIFY_STAMP_TRUSTED` to a directory under the test `HOME`, inert for tests that
  don't use it.
- R25. [PROPERTY] Every test file that existed at 0.3.2 passes unchanged on both mocks. Where a mock sets
  `VERIFY_STAMP_TRUSTED`, the tests that check the in-checkout stamp still pass. If a locked test can't (it writes the
  in-checkout stamp and expects the gate to pass), the mock's value goes in a scratch copy instead, never as an edit to
  that test.
- R26. The spec's CHANGELOG lines SHALL be in `docs/specs/core-stamp-trust/release-notes.md`.

### Every task
- R27. As core-config-trust R27 to R29: new test files only, mode 100755, `shellcheck -x -S style` clean from the root,
  no run of twelve digits, the core by path, `tests/lib.sh`'s `HOME`, both mocks, and `tests/run.sh` and
  `tests/test-clean.sh` pass.

## What changes, and what must not

Changes: `hooks/kit-record-verify.sh` (new), `hooks/kit-hooks.json`, `hooks/kit-require-verify.sh`,
`hooks/kit-guard-tests.sh`, `hooks/kit-guard-bash.sh`, `lib/kit-common.sh`, `lib/kit-rules.sh`,
`lib/install/settings.sh`, `lib/hawthorne/policy.sh` (a protected path, added), `lib/hawthorne/run.sh` (preflight),
`skills/hawthorne/SKILL.md`, `lib/adapter.sh`, `bin/kit-info`, ADAPTER.md, MIGRATION.md, the kit-info fixtures, a mock
value, and new test files.

Must not change: anything when `VERIFY_STAMP_TRUSTED` is empty and `PREFLIGHT_VERIFY` is `run`; the in-checkout
stamp's format or writer; what a run may never do, apart from the added protected path; any existing test file.

## Out of scope
- Recording from the user's own terminal. A trusted stamp comes only from a bare verify run as a Claude Code Bash tool
  call; from the user's shell, preflight runs verify (R19).
- Keeping the config verify reads honest: that's core-config-trust's C-1.
- Signing stamps: the directory's protection is the settings deny, the guards and the sandbox's write list.

## Milestones

| id | milestone | target |
|---|---|---|

No dates: the campaign's budget is the only deadline, and its stage S2 is this spec.

## Assumptions
These are the spec's own choices, not the plan's. Say if one is wrong before approving.
- Preflight from the user's shell runs verify even with `stamp` (R19). The plan says stamp mode builds nothing, but a
  hook can't record a run in the user's terminal, so `moab start` after its base pull could never pass. Running verify
  there is what 0.3.2 does, and an agent that unsets `CLAUDECODE` only gets the stronger check.
- The bash guard refuses writes naming the trusted directory (R10). The plan names the settings deny, the test guard
  and the run's protected paths; without R10 a kit with the sandbox off could still be forged with `echo > <dir>/<id>`.
- The record also needs the in-checkout stamp to agree (R4). That closes the gap between verify finishing and the hook
  hashing the tree, and it means `VERIFY_STAMP` must be set too (R15).
- A run with any skipped step never records (R4). The driver can't tell a skip the approved config asked for from one
  an agent's environment injected (`SKIP`, `AGENT_VERIFY_SKIP`), so a repo whose config skips a step gets no trusted
  pass until the skip is removed. Telling them apart would change a message locked tests pin.
