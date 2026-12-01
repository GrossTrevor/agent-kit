# core-0-6-2: design

Line numbers are from main at `ba2cc2b` (0.6.1 plus repo D-4 to D-8), read on 2026-12-01. Every section that touches a
guard, a hook or the installer gets one more review round before the merge (AGENTS.md).

## 1. The run guard (K-3, G-1, G-2's run part, G-5, G-8; R1-R10) · +1 review

**The lesson from 0.6.1.** Each of four rounds decided on something other than the raw line: quoted text blanked
(`hw_mask`), one directory chosen out of several, a cap that stopped checking. Each time, a line the shell runs
differently from how the guard read it got through. So 0.6.2 has one rule: **narrow only by recognizing an exact
shape on the raw line; tighten only by adding alternatives.** Nothing is ever blanked, chosen or folded.

**(a) Shape S** (`policy.sh`, a new `hw_shape_commit <line>` next to `hw_simple_command` at `:178`):
- `hw_simple_command` accepts the line, or `hw_split_cd` (`:199`) accepts it and its rest. That rules out `$`, a
  backtick, a backslash, redirections, separators and newlines outside quotes, and `$`, backtick and backslash inside
  double quotes. So nothing inside a quote is run by the shell.
- The first word is the literal, unquoted `git`. Next comes nothing, or `-C` and one path. Then the literal `commit`.
  No `-c`, `--git-dir`, `--work-tree`, `--exec-path` or alias can appear, so git doesn't run quoted text either.
- The words are split honouring quotes and then have their quotes removed, which is exact for a line
  `hw_simple_command` accepts.
- `bash -c '…'`, `eval`, `xargs`, `env`, `sudo` and other wrappers aren't shape S, because the first word isn't `git`.

**(b) Hook-skip and amend for shape S (R1).** Apply the word rules to each word after `commit`:
- `^-[A-Za-z]*n` (a bundle holding `n` before any non-letter; `-menable` reads as one too, and fails closed as 0.6.0
  did) refuses as skipping hooks.
- A word of at least `--no-v` that `--no-verify` starts with refuses as skipping hooks.
- A word of at least `--a` that `--amend` starts with refuses as amending.

For a shape-S line, the core entries "skipping git hooks" (`:62`) and "amending a commit" (`:63`) are decided by
these rules instead of their EREs. The `--no-verify` and `core\.hooksPath` alternatives still read the raw line, so
they only add refusals. Every other core entry and every kit entry (`OVERLAY_FORBIDDEN`) still reads the raw line.

**(c) The base check (R2, R4)** (`hw_touches_base`, `:161-174`):
- It gains the main checkout (`$main`, the hooks' existing variable) and `CLAUDE_PROJECT_DIR`. From these it lists the
  run's repos: `kc_repos` for a workspace, else `main_root`. For each it reads `git -C <r> rev-parse
  --path-format=absolute --git-common-dir`, then `realpath`. If any read fails, it refuses.
- For shape S, the target is the `-C` path, else the `cd` path, else the cwd. If the target's common dir can't be read,
  or matches one of the run's repos', 0.6.0's branch check applies. Otherwise it returns 1 (R2).
- For any other line, 0.6.0's check runs unchanged. Then, if the line holds a branch-changing subcommand, every
  literal directory on it is checked too (R4). These come from a scan of the raw line for `cd`, `pushd`, `-C`,
  `--git-dir[= ]` and `--work-tree[= ]`: a plain or quoted word, relative to the cwd. A word holding `$`, a backtick or
  a glob isn't resolved, and 0.6.0's check still covers the cwd. Past 32 directories, it refuses.
- Both hooks call it as they do now (`hawthorne-guard.sh:50`, `hawthorne-gate.sh:62`). Today the guard passes
  `hw_split_cd`'s rest and the gate passes the whole line. Both now pass the whole line, and shape S handles the `cd`
  form itself.

**(d) Tightening (R5-R8)** (`:10-13`, `:58-75`):
- `HW_C` gains `lib/kit-rules.sh:174`'s wrapper prefix (`kg`), so the two stay alike. `HW_GIT` gains the spellings in
  R6, and `HW_E` gains `<>`. All three are alternatives added to an ERE, so each can only match more.
- Before merging, check the additions against `tests/test-contract.sh`'s "a message that merely mentions a command"
  cases. Shape S keeps those passing for a plain `git commit -m`, since its message is never read by a core entry.
- G-1's inline alias: an alternative on the rebase entry, `${HW_C}${HW_GIT}` with `-c[[:space:]]*alias\.[^=]*=[^;&|]*`
  then `rebase`. The user's own aliases: when the line holds `git` in command position, `hw_forbidden` reads `git
  config --get-regexp '^alias\.'` once. It refuses a line naming an alias whose expansion matches the push, pull,
  rebase or hook-skip entries.
- G-8: one core entry, `(systemd-run|at|batch|crontab)` in command position with a `hawthorne` or `moab` user verb
  anywhere on the line. It's read on the raw line and on the whole command with newlines folded, like the
  action-script entry (`HW_ACT_I`), because `at` reads its command from a heredoc.
- G-5: for each `VERIFY_KIT_MODES` entry with `user`, one core entry built at load, as `OVERLAY_FORBIDDEN`'s are
  (`:87-101`): `agent-verify` by any path, then the mode word; and the mode's script path through `hw_glob_ere`.

**(e) Cost (R10).** Shape S runs only after `hw_simple_command`, which is linear. R4's scan is linear and capped at 32
directories, each one `git rev-parse`. The 200 000-character case from round 1's repro stays.

**(f) Tests.**
- Restore the four 0.6.1 files as new files (`git show 87e9762^:tests/<name>`), renamed `test-hawthorne-guard-k3-*.sh`.
  Re-derive each expected verdict from R1 to R8, not from the reverted T2.
- Round 3's item 4 corpus becomes R9's fixed corpus. Copy 0.6.1's `lib/hawthorne/policy.sh` byte for byte to
  `tests/fixtures/policy-0.6.1.sh`.
- R9's generator builds lines from pieces (wrappers × git spellings × quoting × separators × `cd` forms × options),
  with a fixed seed and at least 5000 lines. It runs both policies in-process and fails on any line the old policy
  refuses and the new one allows, unless the line is shape S and the new answer is R1's or R2's.
- Round 4's findings (D-6 context) get their own cases: a multi-line command with an apostrophe in a comment, `bash
  <<<`, `echo '…' | sh`, `bash -c -- '…'`, and a repeated candidate past the cap.

## 2. The shell guard (G-2, G-3, G-5, G-8, G-9; R11-R15) · +1 review

- **G-2** (`lib/kit-rules.sh:170-179`, the `kit-record-verify` entry): `kg` gains the wrappers' argument-taking options
  (`timeout -s KILL 5`, `nice -n 5`, `ionice -c 3`, `chrt -f 1`, `taskset -c 0`, `flock -w 1 f`), a wrapper by path
  (`/usr/bin/env`, `*/nice`), `builtin`, `coproc`, `unshare`, leading redirections (`2>/dev/null <hook>`) and `env -u
  X`.
  - Multi-line `$(` and `case`: the entry is also read on the whole command with newlines folded to `;`, as
    `hw_forbidden` does for the action-script entry.
  - Empty expansion: `\$(\{[^}]*\}|[A-Za-z_][A-Za-z0-9_]*)[[:space:]]+` joins the prefix.
  - The ancestor rule (`:169`) gains `mv`, `rmdir`, `find … -delete` and `rsync … --delete`.
- **G-3** (`hooks/kit-guard-bash.sh:59-67`): take the lengths under `LC_ALL=C` in a subshell-free way (`local
  LC_ALL=C` around the `${#…}` reads), and say "bytes".
- **G-5:** `lib/kit-rules.sh` builds one entry per `user` mode, as `kit_rules_load` builds `KR_TRUST`. It refuses in
  every session, with the message "this is the user's own verify mode <mode>; give the user the command".
- **G-8:** one entry in the shell guard with the same pattern as §1(d). It also refuses `env -u CLAUDECODE`, `env -i`,
  `CLAUDECODE=` and `unset CLAUDECODE` on a line naming a user verb. The verb lists come from `policy.sh`'s two entries,
  copied with a comment to keep them alike, because hooks don't source each other's libraries.
- **G-9 (D-1 A)** (`:205-240`): before the `envref` match, drop the body of each heredoc that meets all of these:
  - its start line is `cat` or `tee` with exactly one target file, whose name `envref` doesn't match;
  - the delimiter is quoted (`<<'X'`, `<<"X"`, `<<-'X'`);
  - nothing else is on the start line.
  
  The body runs from the line after the start to the first line equal to the delimiter. If there's no closing line,
  the body isn't dropped. The start line itself is still read. A heredoc into `bash`, `sh`, `source`, a pipe or
  `xargs` keeps its body.

## 3. The installer and health: `onFailure` (G-4; R16) · +1 review

- `hooks/kit-hooks.json` gains `"onFailure"` per entry: `"block"` for `shell-guard` and `test-guard`, `null` for the
  rest. `_ki_hooks_entries` (`lib/install/hooks.sh:12-45`) validates it (`null` or `"block"`, else E) and writes it
  into the settings entry beside `timeout`.
- `kit-info health`'s hooks check compares the installed entry with the registry. A guard entry without `onFailure` is
  a WARN with a numbered reinstall step (not a FAIL, so existing installs keep passing until they reinstall).
- The docs say `onFailure` needs Claude Code v2.1.295 or later. The release notes say so. Health doesn't probe the
  version.
- AGENTS.md's "A hook that times out lets the call through" becomes: the guards block on failure or timeout once
  installed by 0.6.2, and the record and format hooks still don't.

## 4. Verify and config trust (G-6, G-7; R17-R18) · +1 review

- **G-6** (`bin/agent-verify` step runner; `lib/verify/config.sh`):
  - The keys a step must not get from repo config (`VENDORED_PATHS`, `IDENTIFIER_PATTERNS`) join the list the driver
    already removes for the four guard keys.
  - `EXTRA_FAST_CMD` is checked for a leading `NAME=` assignment of a guard key, and refused.
  - A kit mode's script gets the config without the guard keys.
  - Each change gets a case where a step's guard used to answer "ask" and now refuses, as a direct run does.
- **G-7** (`lib/adapter.sh`, `KA_CHILD_PRE` and `KA_CALL_BODY`): extend core-config-trust T15's fix to the listed
  shapes, one case per shape in `tests/test-config-trusted-review-0-6-2.sh`. The CHANGELOG's own words say some shapes
  (a kit that disables `builtin`, `unset`, `enable` or `declare`) can't be closed by a probe running inside the kit's
  shell. Those get a case that pins today's answer, and a line in ADAPTER.md's load-check limits.

## 5. Slots (G-12, G-13; R19-R20)

- **G-12:** one line, `lib/slots.sh:80`. Its tests are the user's edit of `tests/test-slots.sh:155-175, 244-268` and
  `tests/test-slots-kit-info.sh:250`, plus a new file asserting that the four keys ignore the environment, local and
  repo config. T17 prepares the patch, `docs/proposals/core-0-6-2-G-12-locked-edit.patch`, for the user to apply at
  the check-in.
- **G-13:** one repro case each in `tests/test-slots-followups.sh`:
  - item 2: `ksf_fw_match` (`lib/slots/surface.sh:54`) with the cwd elsewhere, and a file that matches the glob there;
  - item 3: `ksf_glob_match` (`:13`) with `[a/]` against `x/y`;
  - item 4: `lib/verify/e2e.sh:87-90` with a framework that exists only as a package script;
  - item 5: an AndroidManifest at depth 5 plus `ios/*.xcodeproj` (`surface.sh:95`, `-maxdepth 4`).
  
  Item 5 may be the intended bound (design §6.1 of capability-slots). If the repro shows it is, the follow-ups file
  says so, and nothing changes.

## 6. Decisions and spec places (G-10, G-11; R21-R22)

- **G-10** (`lib/status/decisions.sh`; the `--line` render in `lib/status/render.jq`; `skills/decide/SKILL.md`):
  - Deferral: strip one level of backticks and quotes from the option's first word before the `defer` test.
  - Confidence: allow a trailing `]` or `)` after the value.
  - `[ask:]`: `LC_ALL=C` and refuse any byte above 0x7F in the tag.
  - Routing: the line names the person after "waiting on", from the tag. The skill walks that person's entries when
    the user is named.
  - `USER_LABEL`: the class is already spelled out (`bin/kit-info:511`), but `0-9` under some locales matches `²`, so
    spell the digits out too, and match under `LC_ALL=C`.
  - Speed: refuse a Recommendation line over 8 KB before any pattern, with a message saying why.
- **G-11** (`bin/kit-info:710-…`, `specs-ignored`): escape glob characters in the exclude line with `\`. Walk a link
  chain with `readlink` until a non-link, at most 40 steps, each link getting a line. Refuse names holding a newline
  (exit 1, naming the path). Test `-f` before `-d`.

## 7. Enable and health (K-4.1; R23) · +1 review

`tools/kit-enable.sh:149-160` and `:263`, and health's twin in `bin/kit-info`, decide "guarded" from the scope that
`git config --show-scope` gives. Add a second test: `realpath` of the effective hook file (or of the hooks
directory, for a local `core.hooksPath`) equals `realpath` of the global or system hooks path, or lies inside it.
Either one makes the hook shared, so it gets the guarded line, and the one-step-per-shared-hook rule from core-0-6-1's
review r2 applies. New cases: review r3 findings 4 and 5, both sides, on scratch `GIT_CONFIG_GLOBAL` and
`GIT_CONFIG_SYSTEM` files.

## 8. The notifier (RD-5, RD-7.1; R24-R31)

- **`hw_heartbeat`** (`lib/hawthorne/session.sh:19-25`) returns a reason and adds a note. The resolution order stays:
  `$HAWTHORNE_NOTIFY`, else `command -v "$NOTIFY_CMD"`. Each outcome gets a note:
  - `heartbeat sent (<state>)`;
  - `heartbeat not sent: no notifier set`;
  - `… NOTIFY_CMD <value> not found` (the value is the adapter's, a command name, never a repo name);
  - `… <path> not executable`;
  - `… exited <n>`;
  - `… timed out after 20 s` (exit 124 from `timeout`).
  
  The notifier's stdout and stderr still go to `/dev/null`. The heartbeat's text doesn't change, so R24 pins today's
  shape.
- **The clamp** (`session.sh:268`, `run.sh:445`): a shared `hw_stop_reason <text>` prints the text if it's one of the
  12 (an array in `run.sh`, the one list the docs test reads), else `other`. Both call sites use it, and a clamped read
  adds the note "the stop file held an unknown reason; read as other". `cmd_halt` already limits its own five.
- **Report** (`lib/hawthorne/report.sh`): count notes starting `heartbeat not sent`. If any, one line under the run's
  state: "Heartbeats: <n> of <m> not sent (<reasons, deduplicated>)".
- **Health** (`bin/kit-info`): one `notifier` line, per R29. It runs `command -v` and `-x`, and never the notifier.
- **Warning** (`cmd_init`, `run.sh:335`; `cmd_start`, `session.sh:100`): when `heartbeat_seconds > 0` and resolution
  fails, print to stderr: "heartbeats are on, but no notifier resolves (NOTIFY_CMD <v>: not found). Set
  HAWTHORNE_NOTIFY, or put <v> on PATH, or init with --heartbeat 0." Then go on.
- **ADAPTER.md** Notifier section: the line's shape, the 12 reasons, the exit-code rule (0 means delivered, anything
  else means not), and that the core never reads the output. `tests/test-hawthorne-heartbeat-contract.sh` greps the
  section for the shape and each reason, and checks the array in `run.sh` holds exactly those 12.

## State machine

A run's `stop_reason` (R25). Every arrow sets it once, from null. `resume` returns it to null
(`session.sh:184`).

```
null --(hawthorne next: all done)-----------> all-done
null --(hawthorne next: none ready)---------> all-parked
null --(stop file: "stopped" / "budget")----> stopped / budget
null --(stop file: anything else)-----------> other            [new: the clamp]
null --(hawthorne halt <why>)---------------> verify-broken | same-failure | context | usage | other
null --(run.sh:553 repeated infra failure)--> same-failure
null --(classify_end)-----------------------> spend-cap | usage-limit
null --(supervisor: 3 stalled sessions / end of run)--> lead-stalled
any reason --(hawthorne resume)--> null
```

A heartbeat is sent while running (`running`) and once at finalize (`stopped: <reason>`). Each attempt makes one note.

## Failure modes

- A shape-S recognizer bug could allow a line 0.6.0 refuses. Guards against it: R9's property test against the frozen
  0.6.1 policy, round 3's corpus, and the extra review round. If round 1 finds one, D-2's flip condition applies:
  remove the recognizer (B).
- R4's directory scan could refuse a safe chain (`cd sub && git commit` while the parent is on the base). That fails
  closed, and is named in the release notes.
- `onFailure` on an older Claude Code: the docs give no behaviour for an unknown field. The release notes say v2.1.295
  or later.
- The notifier notes add up to about four lines a night at the 2 h default.

## Security and privacy

- The heartbeat still carries only counts and a state. The clamp means a stop file's text can never reach the third
  party. Notes never hold the notifier's output, which may hold tokens or URLs.
- Test data is synthetic. The hooks run only on scratch repos under `tests/lib.sh`'s `HOME`.

## Production actions for the user

None in this spec. After release-0-6-2, each kit reinstalls so its guard entries get `onFailure` (health's WARN gives
the step). MIGRATION.md's 0.6.1 to 0.6.2 section is release-0-6-2's.

## Formal model

None. The guard is stateless per call, and R9's property test is the check that matters. The stop reason has the
small state machine above, already covered by R25's property.
