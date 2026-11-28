# core-stamp-trust: release notes

CHANGELOG lines for 0.4.0.

- New adapter key `VERIFY_STAMP_TRUSTED` (default empty: off, and the core behaves as 0.3.2): an absolute or `~/`
  directory outside every repo. A new PostToolUse hook, `hooks/kit-record-verify.sh` (registered when `VERIFY_STAMP`
  is set), records a trusted stamp, `<dir>/<sha256 of the scope root's path>`, after a bare
  `<VERIFY_CMD> <fast or full mode>` Bash call (only `--all` or `-v` may follow) that printed a passing line for that
  mode, with no `SKIPPED BY` line, when the fingerprint it computes equals the one in the checkout's `VERIFY_STAMP`.
  Piped, chained, backgrounded or env-prefixed commands, failing runs, `paths` and `diff` never record. With the key
  set, the Stop gate trusts only that record, so a stamp forged in the checkout no longer satisfies it, and its block
  message says the pass counts only from a bare `<VERIFY_CMD> <fast>` run as a Bash tool call. The sandbox is still
  the boundary: with it off, a renamed copy of the hook can forge a record.
- With `VERIFY_STAMP_TRUSTED` set, the test guard refuses edits under the directory, the bash guard refuses a write
  that names it together with `kit-record-verify.sh` in command position or `kit_trusted_stamp_write` anywhere, the
  installer's settings layer denies `Edit(<dir>/**)`, and the directory joins a run's protected paths.
- New adapter key `PREFLIGHT_VERIFY` (default `run`): `stamp` makes preflight, inside Claude Code (`CLAUDECODE` set),
  run no build and pass only when the trusted stamp holds the current fingerprint, saying when it was recorded. A
  missing or stale stamp fails with a step to run the bare verify command, then preflight again. From the user's
  shell (`moab preflight`, `moab start`, `hawthorne start`) preflight still runs verify. `stamp` needs
  `VERIFY_STAMP_TRUSTED`; `/hawthorne prep` tells the user to run the bare verify first.
- `kit-info health` has new FAILs: `VERIFY_STAMP_TRUSTED` not absolute or `~/`, or resolving inside the repo, a
  workspace repo or the workspace root; the key set with `VERIFY_STAMP` empty; `PREFLIGHT_VERIFY=stamp` with the key
  empty, or a value other than `run` or `stamp`; and a record hook that can't run (jq or git missing, its libraries
  won't load, or not executable), as `hooks/kit-record-verify.sh: <why>`. A hook that can't run records nothing and
  never lets a Stop through. With the key empty, health prints no line for the record hook.
- Tightened (S2 review fixes), all only when `VERIFY_STAMP_TRUSTED` is set: the record hook stores the fingerprint it
  checked, not a fresh hash; a `VERIFY_STAMP_TRUSTED` that isn't absolute, or has a `.` or `..` component, is never
  trusted (Stop blocks, stamp-mode preflight fails, health and the installer name the key); the bash guard also
  refuses `install`, `dd of=`, `rsync`, `python`, `"$HOME"/` spellings, doubled slashes and `rm` of a parent directory
  against the directory, and refuses running the record hook through `{`, `!`, `if`, `then`, `eval`, `xargs`, `env`,
  a path-qualified shell or zsh, dash and ksh.
- Tightened (S2b/S2c, T10), only when `VERIFY_STAMP_TRUSTED` is set: verify prints `fingerprint: <hex>` just before its
  summary and the record hook records only when it matches the tree and the in-checkout stamp, so a tree swapped after
  the call is not recorded (a swap while verify runs is still not caught). The installer refuses a non-absolute key; the
  bash guard and `hw_protected_globs` collapse doubled slashes, the guard covers `$HOME` spellings of a parent `rm`, and
  its record-hook rule no longer over-reaches onto plain words like `if` or `time` away from a command start.
- Tightened (S2c review fixes), only when `VERIFY_STAMP_TRUSTED` is set: the printed `fingerprint:` line is the value verify computed when it wrote the stamp, never a re-read of the file, and comes from a reserved driver variable (`AV_STAMP_FP`) that is cleared at start, so a swap after verify's fingerprint is not recorded and no inherited or tree-set value prints; the guard's record-hook rule again refuses the hook behind `VAR=value`, `nice`, `setsid`, `stdbuf`, `flock`, `ionice`, `chrt`, `taskset`, a case arm (a `)` after `case ... in`, including `in(`, or after `;;`), a `$(...)` before the hook (any `$(` followed later on the line by a `)`) and a blank after a `-c` quote; other wrapper spellings are not covered (see "Known gaps (0.4.1)" in ADAPTER.md); `hw_protected_globs` covers a `//` value in both spellings.
- Length cap (S2d fix round 2), only when `VERIFY_STAMP_TRUSTED` is set: the bash guard refuses a command over 131072
  characters, or with any line over 16384, before any pattern runs, and says it is too long. It counts characters in
  the hook's locale, not bytes. It limits how long one line's patterns can run but is not a bound on the guard's time,
  and a PreToolUse hook that times out lets the call through (Claude Code's default is 600 s). Measured worst cases
  under the cap, on a loaded machine: ASCII about 4.8 s per 16 KB line; 65536 one-character lines 70.8 s; a multibyte
  input of eight 16383-character lines (327 KB) 506 s, the same as main, which has no cap. See "Known gaps (0.4.1)" in
  ADAPTER.md. With the key empty nothing changes.
  Still open (0.4.1): a `$(` split over lines and a multi-line `case` arm (the guard matches line by line), the 16
  wrapper spellings, `HW_C`, the `rm`-only ancestor rule, case prose refused only when the hook path follows the `)`,
  and an installer field `onFailure: "block"` for the hook entries.
