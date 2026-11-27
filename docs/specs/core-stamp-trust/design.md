# core-stamp-trust: design

Code cited is 0.3.2's (main at `5107c87`), plus core-config-trust's resolver, which lands first (S1).

## 1. Recording (C-15; R2-R6, R13, R14)

`hooks/kit-record-verify.sh`, PostToolUse, matcher `Bash`:

```text
1. VERIFY_STAMP_TRUSTED empty (read with ka_val after lib/adapter.sh, the one load it can't avoid)  → exit 0
2. .tool_input.command from the payload, by bash pattern on the raw JSON first: no "<VERIFY_CMD> " in it → exit 0
3. jq: command, cwd, output. Bare test (R3) as one anchored ERE built from VERIFY_CMD (each word escaped),
   the two mode names and the two flags                                                       → else exit 0
4. kit_scope <cwd>; the last non-empty output line, ANSI-stripped (sed 's/\x1b\[[0-9;]*[A-Za-z]//g'), matches
   VERIFY_PASS_REGEX and contains "VERIFY <mode>:"; no "SKIPPED BY" line                       → else exit 0
5. fp=$(kit_scope_fingerprint); fp == the in-checkout VERIFY_STAMP's line                     → else exit 0
6. write <dir>/<sha256 of KS_ROOT>: mkdir -m 700 -p, tmp file, mv                           → exit 0
```
- Steps 1 and 2 keep the hook cheap on every other Bash call (R13).
- **Payload (a guess, checked in T1):** Claude Code's PostToolUse payload for Bash carries the output in
  `.tool_response.stdout` (and `.stderr`). T1 checks this against Claude Code's hook documentation, and the test
  payloads follow it. AGENTS.md: don't "fix" hook behaviour without re-probing Claude Code.
- Errors: the hook never blocks (PostToolUse can't undo a call). Any failure records nothing (R14), and `kit-info
  health` probes the hook the way it probes the others (`health_hooks`).

New in `lib/kit-common.sh`:
```bash
kit_trusted_stamp_file <dir>   # <VERIFY_STAMP_TRUSTED>/<sha256 of KS_ROOT>, ~ expanded; returns 1 when the key is empty
kit_trusted_stamp_write <dir>  # as kit_stamp_write, into that file, the directory mode 0700
kit_stamp_ok <dir>             # with the key set, reads only the trusted file (R7); otherwise as 0.3.2
```

## 2. The gate and the guards (R7-R12)
- `hooks/kit-require-verify.sh` keeps its order. Only `kit_stamp_ok` changes underneath, and the block message adds
  R8's line when the key is set.
- `hooks/kit-guard-tests.sh`: before the vendored check, a file under the trusted directory (after `realpath -m`) is
  blocked (exit 2), naming the rule.
- `hooks/kit-guard-bash.sh`: one built-in rule, built when the key is set: the same write-verb ERE as
  `lib/hawthorne/policy.sh:55`, with the trusted directory's two spellings (absolute and `~/`) as the path part.
- `lib/install/settings.sh` (`ki_settings_layers`): adds `Edit(<dir>/**)` to the generated deny list unless `<dir>`
  is under `~/.config/<KIT_NAME>/`.
- `lib/hawthorne/policy.sh` (`hw_protected_globs`): prints the directory as one more glob when the key is set.
- `hooks/kit-hooks.json`: `{"id": "record-verify", "event": "PostToolUse", "matcher": "Bash", "script":
  "hooks/kit-record-verify.sh", "timeout": null, "needs": ["VERIFY_STAMP"]}` (R2, as amended by brief 1 A).

## 3. Preflight from the stamp (C-10; R16-R22)
`lib/hawthorne/run.sh`, the verify check (`:196-203`):

```text
on base and clean:
  mode = PREFLIGHT_VERIFY (anything else → run, with health FAILing)
  if mode == stamp and CLAUDECODE is set:
    VERIFY_STAMP_TRUSTED empty        → bad "PREFLIGHT_VERIFY=stamp needs VERIFY_STAMP_TRUSTED"
    kit_stamp_ok "$MAIN" (trusted)    → ok "verify stamp matches the base (recorded <mtime>)"
    else                              → bad, with the numbered step: run "<VC> <FAST>" as a bare command here
  else: hw_verify as 0.3.2
```
- In a workspace, `MAIN` is the workspace root, whose stamp covers every repo (as the in-checkout stamp does).
- `skills/hawthorne/SKILL.md`, the prep step: when `kit-info get PREFLIGHT_VERIFY` is `stamp`, run the bare verify
  command first.

## 4. Interface, docs and mocks (R23-R26)
- `KA_KEYS`:
  - `"VERIFY_STAMP_TRUSTED|s||a directory outside every repo where a hook records bare verify passes; the Stop gate trusts only these (empty: off)"`
  - `"PREFLIGHT_VERIFY|s|run|run: preflight runs verify; stamp: inside Claude Code it checks the trusted stamp instead"`
- ADAPTER.md: both keys, "The stamp" rewritten for both stamps, and the new hook in the hooks-file section.
- MIGRATION.md rows `(0.4.0)`, the fixtures' lines, and `release-notes.md`.
- Mock: the web mock's `adapter.conf` gets `VERIFY_STAMP_TRUSTED` only if T2's run of every locked suite passes with
  it. Otherwise the tests set it in a scratch copy of the mock, and the mock keeps its lines (R25).

## Authorization: who may do what
- Only the hook writes the trusted stamp, and only after a bare verify that passed with the tree it hashes.
- Agents can't write the directory: file tools are denied (settings) and blocked (test guard), shell writes are refused
  (bash guard) and outside the sandbox's write list, and in a run it is a protected path.
- The user turns it on per kit. Nothing in a repo can turn it on or off.

## State machine
None beyond 0.3.2's: the trusted stamp is a file that holds the fingerprint of the last recorded pass, or doesn't exist.

## Failure modes
| failure | effect |
|---|---|
| the hook can't run | nothing recorded; the next Stop blocks until a bare verify records; health FAILs |
| the tree changes between verify's end and the hook | the fingerprints differ (R4); nothing recorded |
| verify is run in the user's own terminal | nothing recorded; the agent runs the bare command, or preflight in the user's shell runs verify (R19) |
| the base moves after prep (`moab start` pulls) | preflight from the user's shell runs verify, so it still checks the new base |
| the payload has no output field | nothing records (T1's probe catches this before any code depends on it) |
| a forged stamp in the checkout | ignored when the key is set (R7) |
| the tree is swapped after the call passed | the call's `fingerprint:` line (printed just before the summary, key set only) differs from the tree's; nothing recorded (D-4 A) |
| the tree is swapped before verify's fingerprint is taken | not detected: the line and the stamp both hold the swapped tree's fingerprint (a swap after it is refused: the line is the value verify computed). Left open; the boundary is the sandbox (ADAPTER.md) |

## Security and privacy
- The stamp holds only a hash; the file name is a hash of a path. Nothing about the repo leaks into `~/.config`.
- This tightens the gate for kits that opt in, and changes nothing for others.

## Formal model
Not needed: one writer (the hook), atomic replacement, and a read that compares one line.
