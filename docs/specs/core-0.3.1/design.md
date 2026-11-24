# core-0.3.1: design

Each item is small (S) and touches its own files, so the tasks can run in parallel after T1. There's no data model and
no migration. The "API" is shell functions and CLI output, given below as contracts.

## 1. Release files (T1, D-1; R1, R2)

`tests/test-release-files.sh` lines 35-48 today:
```
eq "VERSION is exactly 0.3.0" "$ver" "0.3.0"
... [[ "$first" =~ ^'## 0.3.0 ('([0-9]{4}-[0-9]{2}-[0-9]{2})')'$ ]] ...
```
The edit (option A of D-1):
- `VERSION is MAJOR.MINOR.PATCH`: `[[ $ver =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]`.
- The first heading must be `## $ver (YYYY-MM-DD)`, built from VERSION with its dots escaped. The date check stays,
  and so does the no-Unreleased check.
- The header comment's first bullet says the same.
- Nothing else in the file changes.

On 0.3.0 as it stands, the edited test still passes, so T1 can land first. Making the edit needs the test guard's human
override: the user runs `touch .agent/allow-test-edits` for T1 and deletes the file after. Alternatively the user
makes the edit themselves, from the diff the task writes into its proposal.

## 2. e2e slot brief (C-17; R3, R4)

`lib/slots/brief.sh`: `ksb__scan` appends to `KSB_MAN` in `find` order (`:43`). The fix sorts it once, after the scan
loop and before the first print in `ksb_brief`:
`mapfile -t KSB_MAN < <(printf '%s\n' "${KSB_MAN[@]}" | LC_ALL=C sort -u)`, guarded for the empty array. The tests are
already sorted that way (`:85`). Every later print (`:102-103`, and the one-manifest branch) reads the sorted array.

## 3. `ts-eval` (C-25, repo D-2; R5, R6)

`lib/stacks/js/rules.yml`, rule `ts-eval`:
```
patterns:
  - pattern-either:
      - pattern: eval($X)
      - pattern: new Function(...)
  - pattern-not: eval("...")
  - pattern-not: new Function(this, $ID, {...})
```
The comment above it reads "a construct call (`this`, an id, a props object literal) isn't dynamic code". It names no
library (R30). `$ID` is a metavariable, so any expression in second place matches. That's what the plan's form
(VER-121) does, and it's narrow enough because the first and last arguments are pinned.

The test needs semgrep. Under the sandbox, `semgrep --version` waits out its timeout (CLAUDE.local.md), and so does
any run that fetches. The rules are offline, so the test runs `semgrep --config <rules.yml> --metrics=off` on fixture
files in `$WORK`. If semgrep is missing or can't run, the test prints `# SKIP semgrep unavailable` and counts nothing.
It never passes silently. The verifier must run it once where semgrep works and paste the line.

## 4. Redaction (C-16; R7-R10)

**New `lib/redact.sh`**, sourced by `lib/status/report.sh` and `lib/hawthorne/report.sh`. It holds no state and
spawns no subshell per line.
```
# redact_ids <root>: stdin to stdout. ARNs and 12-digit ids become [id], repeated until nothing changes, then the
# kit's IDENTIFIER_PATTERNS (cfg_get <root> IDENTIFIER_PATTERNS). Exit 3 if the patterns couldn't be applied: the
# output then has the built-in rules applied.
REDACT_ARN_SED='s#(^|[^A-Za-z0-9])arn:[a-z][a-z-]*:[^ )|]+#\1[id]#g'
REDACT_ID12_SED=':a; s#(^|[^0-9])[0-9]{12}([^0-9]|$)#\1[id]\2#; ta'
```
`[id]` holds no digit, so the loop always ends: each pass removes 12 digits.

**`report_scrub`** keeps its rule order: link, ARN, 12-digit, IP, email, paths, hosts, files, backticks, then
patterns. Only its ARN and 12-digit expressions now come from `REDACT_*`, and the 12-digit one loops. Line 40's
message becomes `Check that value in $(kc_config_name).`

**`hw_write_report`** pipes the finished report through `redact_ids "$MAIN"` before the `mv`. Steps' commands hold
paths and branch names, which the id rules don't touch. Run ids are `%Y%m%dT%H%M%SZ` (`run.sh:315`), so they never
hold a 12-digit run. On exit 3, the report is written anyway, with a line after the title: `**Warning:** the kit's
IDENTIFIER_PATTERNS couldn't be applied, so only the built-in id rules ran. Check that value in <config file>.`

## 5. Run identity (C-29; R11, R12)

`lib/hawthorne/session.sh` `hw_segment`:
- `args+=(--disallowedTools=AskUserQuestion)`. The `=` form matters: `--disallowedTools <tools...>` is variadic in
  `claude --help`, so a separate word placed before the prompt would take the prompt as a tool name.
- The launch becomes `HAWTHORNE_RUN="$RUN" claude "${args[@]}" "$prompt"`.

`rules/CORE-RULES.md`, in "Unattended runs", gets one added sentence: "A run's sessions have `HAWTHORNE_RUN` set, and
can't ask: `AskUserQuestion` is off." `HAWTHORNE_RUN` is a hint to the model, never a security boundary. Nothing in a
guard or hook trusts it, because any process can set it.

Preflight already greps `claude --help` for the flags a run needs (`run.sh:157-159`). It gains `--disallowedTools`, so
an old CLI fails at preflight, not at 3am.

## 6. Settings files (C-30; R13-R16)

`lib/hawthorne/overlay.sh`:
- `hw_settings_files` lists, lowest precedence to highest: the user's, the project's, the local, then
  `/etc/claude-code/managed-settings.json`, then `/etc/claude-code/managed-settings.d/*.json` in `LC_ALL=C` order.
  If `HW_EXTRA_MANAGED_DIR` is set, its `managed-settings.json` and `managed-settings.d/*.json` follow in the same
  way. The variable exists only for tests (R15). It can only add files, so a stray value can't hide the real managed
  settings from the dry run, the overlay's sandbox merge or preflight.
- A new `hw_settings_bad` prints every file that exists, is non-empty and fails `jq -e .`. `hw_settings_files` still
  returns only the good ones, so no other reader changes.
- The dry run prints `warning  <file> isn't valid JSON: Claude Code ignores it, deny and ask rules included` for each,
  to stderr and in its listing.
- `cmd_preflight` adds `check bad "<file> isn't valid JSON: fix it, or a run goes without its rules"` for each, and
  `check ok "settings files parse"` otherwise.

Guess, to confirm while T10 is written: Claude Code reads the drop-ins in name order after `managed-settings.json`. The
test pins this reader's order. If Claude Code's order differs, only precedence among managed files changes, and managed
settings outrank the others either way.

## 7. Sandbox probe (C-14; R17-R21), +1 review

`lib/install/hooks.sh` keeps `ki_sandbox_fail_closed <var>` as it is (R20). New:
```
# ki_sandbox_setting <var> <existing settings file>: true or false for sandbox.failIfUnavailable.
#   Linux: probe up to KI_PROBE_TRIES (3) times, KI_PROBE_SLEEP (1) apart, with
#   bwrap --ro-bind / / --dev /dev --proc /proc true. First success: true.
#   Every try failed: true if <file> exists and (can't be read, isn't JSON, or has .sandbox.failIfUnavailable == true),
#   with a warning that says it kept true; false otherwise, with 0.3.0's warning.
#   KI_ALLOW_SANDBOX_FAIL_OPEN=1: false whenever every try failed.
#   Not Linux: true, as before.
```
- `KI_PROBE_SLEEP` lets tests run fast, and both `KI_PROBE_*` are environment only.
- `tools/kit-install.sh:158` calls the new function with the settings file the installer merges into (the
  `INSTALL_*` target).
- `ki_settings_layers` already validates the word, and the generated layer already wins, so `settings.sh` shouldn't
  need a change. If the merge turns out to read the user's file before line 158 can, the task moves the call. It
  doesn't add a second reader.
- An unreadable or non-JSON user file makes the merge refuse before any write in 0.3.0 (S4b review). R18 covers it
  anyway, so the probe never decides on an unknown.

## 8. Decision log (K-1, K-2; D-2 = A only; R22-R24)

`lib/status/decisions.sh`:
- **K-1.** `dec_json` gains `blocks_text`: the `[blocks:]` capture split on `[,;]`, trimmed, with blanks and
  `none`/`-` dropped. `.blocks` stays as is, so task and decision matching don't change. Both "Unblocked" builders
  (`:168` and `:174-177`) work on items: an item is free when none of its `.blocks` tokens is held by another open
  decision. They join the free items with `, `.
- **K-2.** In `dec_set_status`, when the status line already carries `**Decided:**` (a `decided-by-hawthorne` entry
  being confirmed), the awk replaces that date rather than appending one. It inserts the user's answer block above
  Hawthorne's `**Answer (Hawthorne…)**` line, and drops the earlier `**Unblocked:**` line, so one remains.
- `dec_set_status`'s entry-count check stays.

## Authorization: who may do what

- **The installer** runs only as the user, outside Claude Code: it refuses inside a session (0.3.0). An agent can't
  set `KI_ALLOW_SANDBOX_FAIL_OPEN` for it. The opt-in only ever allows the 0.3.0 behaviour.
- **Hawthorne:** the run's lead can't reach the user (R11). `HAWTHORNE_RUN` grants nothing. Preflight is the user's
  command (Moab refuses it inside Claude Code), and R14 only adds a FAIL.
- **kit-status:** `decision answer` still runs only from the main checkout (`require_writable`, `dec_write_guard`).
- **Scanner rules:** C-25 narrows a core rule with the user's approval (repo D-2). No other rule is narrowed.

## State machine: a decision entry (K-2)

```
open ──answer──────────────────────────▶ decided | deferred-with-default | superseded
open ──hawthorne decide─────────────────▶ decided-by-hawthorne
decided-by-hawthorne ──user confirms or changes──▶ decided | superseded | deferred-with-default
decided | superseded ──(refused: raise a new entry with --supersedes)
```
K-2 changes only what the `decided-by-hawthorne → decided` edge writes. No edge is added or removed.

## Failure modes

| case | behaviour |
|---|---|
| semgrep missing or offline-blocked | C-25's test prints `# SKIP`, and the verifier must show a real run (§3) |
| a bad `IDENTIFIER_PATTERNS` | status report: dies as before, naming the config file; morning report: written, with the warning (R10) |
| a settings file that isn't JSON | dry run warns, preflight FAILs (R13, R14) |
| no `managed-settings.d` | nothing read, no message |
| bwrap flaky once | retry gives true (R17) |
| bwrap never works and the user had true | true is kept, with a warning saying so; the user can opt in to false (R18) |
| an old claude without `--disallowedTools` | preflight FAILs (§5) |
| a release with VERSION and CHANGELOG out of step | `test-release-files.sh` and `make-release.sh` both refuse |

## Security and privacy

- C-14 and C-30 close two ways a run or an install could end up with fewer rules than the user set.
- C-16 removes identifiers from text that gets forwarded. The tests use synthetic ids, built at run time (R29).
- C-25 is the one narrowing in the release, kept to a pinned shape, and its still-fires cases are tested (R6).
- No production action. Nothing here is deployed. Releasing and syncing are the user's steps:
  1. `tools/make-release.sh` on main;
  2. `sync-core.sh` in each kit.

## Formal model

None. There's no new concurrency. K-2 changes text on one existing edge of the decision states, and C-14 is a pure
function of (existing value, probe outcomes, opt-in), so R21's property test covers all 32 combinations exhaustively.
