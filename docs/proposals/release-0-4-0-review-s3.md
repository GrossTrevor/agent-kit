fix-needed

# release-0-4-0: S3 review (T2 guard keys, T3 release files)

Scope: `git diff ship/core-0-4-0-s3-core-verify-kit ship/core-0-4-0-s3-release-0-4-0` (T2: `lib/verify/config.sh`,
`lib/verify/run.sh`, `bin/agent-verify`, ADAPTER.md, `release-notes.md`, `tests/test-verify-config-guard-keys.sh`;
T3: VERSION, CHANGELOG.md, MIGRATION.md). Reviewed against requirements R1-R19, design.md, decisions.md, AGENTS.md
and the campaign journal.

**Nothing here is looser than main (merge-base 2efd5d3).** T2 only takes away exports, in `run_in`'s subshell. No
hook and no `cfg_get` changed (R6: the diff touches no file under `hooks/` and not `lib/common.sh`). Every finding
below is a gap or a docs mismatch.

Codex second opinion: RAN (`codex exec`, scoped to this diff). Its output is in `.agent/tmp/review-rel-s3/codex-exec.txt`.

Repros, all on scratch copies under mktemp, with no branch named main, in `.agent/tmp/review-rel-s3/`:
- `repro-guard-keys.sh` (F1, F2, F3, F6; covers findings 1-3 and 7);
- `repro-before-config.sh` (finding 8);
- `repro-docs.sh` (findings 4-6 and 7).

Checks that passed: `tests/test-verify-config-guard-keys.sh` (323/323), `tests/test-migration.sh` (178/178),
`tests/test-release-files.sh` (44/44) and `tests/test-clean.sh` (3/3), each run by path with
`env -u PROTECTED_TESTS`. The new test file is mode 100755 and passes `shellcheck -x -S style`. The last fast log
(19:56, after the 19:37 head commit) shows 164 files passing with 0 failures.

## Findings

- [confirmed] **Medium. Docs mismatch: claims more than the code does.** CHANGELOG.md:103-104,
  docs/specs/release-0-4-0/release-notes.md:2 and ADAPTER.md:202-205 say that, because a hook reads the four keys
  environment-first, "a step command can no longer use a repo's config to change what a hook enforces (for example,
  to unprotect a test file from inside a step)". That is false in two ways:
  - **VENDORED_PATHS still gets through.** A hook still reads it through `cfg_get` (`hooks/kit-guard-tests.sh:52` →
    `lib/kit-common.sh:284`), and it still reaches every step. Repro `repro-guard-keys.sh` F2: the outer config holds
    `VENDORED_PATHS=a.test.js`, with no guard key in the environment. The step's `kit-guard-tests.sh`, run on a scratch
    repo whose own config sets nothing, gives `guard=0 decision=ask` for that repo's built-in protected test. Run
    directly, the same hook gives `exit 2` (refused). design.md §1 calls VENDORED_PATHS and IDENTIFIER_PATTERNS "a
    known limit, written in ADAPTER.md". Neither ADAPTER.md nor CHANGELOG's Known limits mentions them (`repro-docs.sh`:
    0 lines in each).
  - **The step's command is itself repo config.** F4: `EXTRA_FAST_CMD=PROTECTED_TESTS=checks/* <step>` gives the
    step's hook `guard=0`.

  The change fixes D-7: an outer repo's config no longer leaks into the scratch repos a step creates. It is not a
  boundary. It is also on for every kit, but CHANGELOG.md:9 says the default-on changes are marked "on by default",
  and the guard-keys bullet (line 101) isn't marked.

  **Fix:** reword all three places along these lines: "so an outer repo's config no longer changes what a hook
  decides on another repo a step works in (D-7); this isn't a boundary, since a step's command is repo config
  itself". Add `VENDORED_PATHS` and `IDENTIFIER_PATTERNS` as still reaching a step, both to ADAPTER.md (as design §1
  says) and to CHANGELOG's Known limits. Mark the bullet "on by default". Source: claude.

- [confirmed] **Low. Gap against R4, not looser than main.** lib/verify/config.sh:59. `av_guard_env_init` counts a key
  as inherited when it is *set*, even to an empty value. But `av_load_config` (line 87) and `cfg_get` treat an empty
  environment value as absent, so the config's value replaces it. That value is then exported to the step.
  - Repro `repro-guard-keys.sh` F1: `env PROTECTED_TESTS= agent-verify fast --all` with `PROTECTED_TESTS=checks/*` in
    the config. The step sees `PROTECTED_TESTS=checks/*`, and its hook gives `guard=0`: this is D-7's leak.
  - Main's driver (2efd5d3, from `git archive`) does the same, so this is a gap, not a regression.
  - R5 ("a guard key that was in agent-verify's environment ... as in 0.3.2") arguably covers it, but the value the
    step gets is one the environment never held.

  **Fix:** in `av_guard_env_init`, record only a non-empty key: `[[ -z "${!k:-}" ]] || AV_GUARD_INHERITED+="$k "`.
  This matches `cfg_get`, where an empty value and an unset one mean the same. Add a case in a new test file.
  Source: claude.

- [confirmed] **Low. Gap, undocumented.** bin/agent-verify:72-74 and 154. A kit mode's script gets the exported config,
  guard keys included, as R5 requires. So any `agent-verify` that the script starts records the outer config's guard
  keys as "inherited" and passes them to its steps.
  - Repro F3: a kit mode `nested` runs `exec agent-verify fast --all`, and the nested run's step sees
    `PROTECTED_TESTS=checks/*` with `guard=0`. The run then exits 1 at "write the verify stamp", but the step has
    already run.
  - ADAPTER.md:202-204's "never reach a step command ... unless agent-verify's own environment held them" is
    literally true of the nested run, but the case isn't named.

  **Fix:** a Known limits line in CHANGELOG and a sentence in ADAPTER.md: "a kit mode's script gets them, and so does
  anything it starts, including a nested agent-verify". Source: claude.

- [confirmed] **Low. Docs mismatch against R10.** CHANGELOG.md:111-120 (the Tests bullet). Repro `repro-docs.sh`:
  - It doesn't name the core-stamp-trust D-5 A edit to `tests/test-stamp-record.sh` and
    `tests/test-stamp-trust-review-s2.sh` (commit 1d0e334).
  - It files `tests/lib.sh` under "(D-3 A)", where R10 says campaign D-7 C.
  - It lists `tests/test-kit-info-verify-kit.sh` as a locked-test edit, but that file was only ever added, in 2eb9cac,
    and never modified.
  - It names no new test file by spec ("a contract test per change, in new files"), where R10 asks for them, as 0.3.1's
    entry (line 170) does.
  - The D-6 A SC2154 directive in `lib/hawthorne/policy.sh` (2e49571) isn't mentioned.

  **Fix:** rewrite the bullet with one clause per edit and its decision. Add the stamp pass stubs (core-stamp-trust
  D-5 A), move `tests/lib.sh` to campaign D-7 C, drop `test-kit-info-verify-kit.sh` from the edits, and list the new
  files by spec. Source: claude and codex.

- [confirmed] **Low. Docs mismatch against R11.** CHANGELOG.md:5-9. The opening paragraph names none of R11's
  interface: the seven keys, `kit_config_file`, `kit_test_globs`, `hooks/kit-record-verify.sh`, `plan-root` and
  `may-be-missing` (`repro-docs.sh`: all 12 "intro MISSING"). Design §2's `- **Adapter interface.**` line isn't there,
  and it says only "every new key", not "key and function".

  **Fix:** add the interface lines straight after the paragraph, as the design sketch has them. Source: claude and
  codex.

- [confirmed] **Low. Docs mismatch against R12.** MIGRATION.md:249-258 and the end of the section.
  - The new keys are a `|` table (9 rows starting with `|`), where R12 and design §2 say "Lists, not tables".
    `tests/test-migration.sh` passes today only because it reads named sections.
  - There is no line for the verb `plan-root` or the field `may-be-missing` saying what happens when they're absent.

  **Fix:** turn the table into one bullet per key with its default, and add the verb and field lines ("a module
  without it: nothing runs at the root"; "a plan line without it: exit 127 fails, as in 0.3.2"). Source: claude and
  codex.

- [confirmed] **Low. Docs mismatch.** CHANGELOG.md:43 and MIGRATION.md:285. Both say agent-verify prints `fingerprint:`
  "when it wrote a stamp", but `lib/verify/modes.sh:27` sets `AV_STAMP_FP` only when `VERIFY_STAMP_TRUSTED` is set.
  core-stamp-trust's release notes say "only when `VERIFY_STAMP_TRUSTED` is set". Repro `repro-guard-keys.sh`, the F5
  block: on the web mock (VERIFY_STAMP set, VERIFY_STAMP_TRUSTED empty) the run wrote a stamp, and its output has
  `VERIFY fast: PASS` but no `fingerprint:` line.

  **Fix:** add "with `VERIFY_STAMP_TRUSTED` set" in both places. Source: codex (confirmed by claude).

- [confirmed] **Low. Docs mismatch.** CHANGELOG.md:72-73 says a kit mode runs "after repo config is approved". A
  `user,before-config` mode runs at bin/agent-verify:121, before the approval checks at 124-127. Repro
  `repro-before-config.sh`: on the workspace mock with `kit_config_file` answering 2 for every config file, `fast`
  prints "isn't approved (kit_config_file exited 2)" and exits 1. The `approve|...|user,before-config` mode, from a
  pty with CLAUDECODE unset, exits 0 and its script ran.

  **Fix:** "after repo config is approved (a `before-config` mode runs before, and loads no config)". The release
  notes have the same sentence. Source: codex (confirmed by claude).

## Dropped

- [dropped] Codex: "MIGRATION omits R12's installer ordering (install with VERIFY_STAMP set before
  VERIFY_STAMP_TRUSTED)". MIGRATION.md's key row says "Needs `VERIFY_STAMP`; the installer then registers
  `hooks/kit-record-verify.sh`". Health FAILs the key set with VERIFY_STAMP empty. The installer's `Edit(<dir>/**)`
  deny needs the key set when it runs, so "re-run the installer when you set it" (MIGRATION.md:276) is the order that
  works. Nothing demonstrable is wrong.
- [dropped] An inherited `AV_GUARD_INHERITED` widening what passes. `run.sh:88` unsets it when sourced, a repo config
  can't set `AV_*` (reserved, config.sh:14), and the test's case passes.
- [dropped] Other routes for a guard key to reach a command `run_in` starts. None were found:
  - `ENV_FALLBACK_FROM` templates are recorded after `av_guard_env_init`, so they are unexported too.
  - `DIFF_CMD` (diff.sh:166), both e2e commands, plan steps, plan-root steps (workspace.sh:108 → `av_run_plan`) and
    workspace mode all go through `run_in`.
  - A `before-config` kit mode loads no config.
  - Formal mode runs only `tlc`.
  - Module verbs (`av_call`) and `docker compose` keep the full environment, by design (R5) and as in 0.3.2.
  - `DATABASE_URL` (kit-guard-bash.sh:197) and `AGENT_SKIP_VERIFY_GATE` reaching steps were already so in 0.3.2,
    and are out of scope (brief 1 B).
- [dropped] core-verify-kit D-5 picked by the docs. CHANGELOG says "still open: a 0.4.1 guard for it is proposed".
  Options A, B and C all accept the docs-only limit for 0.4.0, so this picks none of them.
- [dropped] R13. All 7 `KA_KEYS` and 2 `KA_FUNCTIONS` names missing from `git show 5107c87:lib/adapter.sh` are in
  MIGRATION's section, each with its default as `KA_KEYS` holds it. T2 adds no key or function.
- [dropped] R14. No kit, person, host, employer or cloud name in any added line of CHANGELOG, MIGRATION, ADAPTER or the
  release notes. The only match, CHANGELOG.md:155, is the 0.3.2 entry.
- [dropped] The release-notes coverage of S1, S2, S2b and S2c, read bullet by bullet. Every behaviour that differs
  from 0.3.2 is in the entry. What isn't (the record-hook rule "no longer over-reaches onto `if`", "stores the
  fingerprint it checked") only changes behaviour between intermediate builds, not against 0.3.2.

## Not checked

- Whether the journal's S2 quirk is still true and so belongs in Known limits: on the workspace mock with VERIFY_STAMP
  set, health FAILs the Stop gate probe.
