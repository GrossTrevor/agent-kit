# core-0-9-0-approve: design

Read with requirements.md. Line numbers are from `ship/core-0-9-0-s1b-core-0-9-0-overlay` at df0b9cb, which S2
starts from once it is merged.

## The approved copy (C-32; R3 to R16)

### Where it lives (D-1 A)

`~/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/`, where:
- `~` is `$HOME`. `XDG_STATE_HOME` is deliberately not read: `tests/lib.sh` gives each test a throwaway `HOME` but
  leaves the caller's `XDG_*` variables alone, so honouring it would let a locked test write into the user's real
  state directory, or fail in the sandbox, which can't write there. The kit already uses fixed paths under `$HOME`
  (`~/.config/<KIT_NAME>/`, ADAPTER.md).
- `<KIT_NAME>` comes from `ka_val` (default `agent-kit`).
- `<key>` is the first 16 hex characters of the sha256 of `$MAIN`'s absolute path. It keeps runs of two repos apart,
  since run ids are only timestamps.
- `<run>` is the run id.

It holds two files:
- `settings.json`: the copy, byte for byte.
- `record.json`: `{"approval": "<hash>", "copy_sha": "<sha256 of settings.json>", "written_at": "<iso>", "by":
  "start|resume|resume --new-overlay|resume --budget"}`.

Directories are 700 and files 600. Each file is written to a temp file in the same directory and `mv`d into place,
and `start` reads it back (R4, R5).

Why outside the workspace: a run's sandbox lets the lead write the checkout and `$TMPDIR`, not `~/.local/state`. Its
Edit and Write calls outside the checkout need a permission, and the gate denies any that aren't on the allow list,
which holds only Bash rules. Why `start` writes it, not `approve`: `approve` may run inside Claude Code (D-9 A), whose
sandbox can't write there either. `start` and `resume` already refuse inside Claude Code (`hw_refuse_if_agent`,
`lib/hawthorne/session.sh:64`), so they always run in the user's own shell.

### New functions (in `lib/hawthorne/overlay.sh`, after `hw_check_approved`)

- `hw_approved_dir`: prints the directory above. It fails when `$HOME` is empty or not absolute.
- `hw_approval_hash_of <overlay file>`: `hw_approval_hash` with the overlay file as an argument.
  `hw_approval_hash` becomes `hw_approval_hash_of "$OVERLAY"`, with the same output. The approval hash's inputs don't
  change (R28).
- `hw_write_approved <by>`: writes both files from the live overlay, then checks R4. It returns 1 with a message on any
  failure (R5).
- `hw_check_copy`: the checks of R11, returning 1 and printing which one failed. It is used by the supervisor and by
  `resume` (R6).

### `start` (`cmd_start`, session.sh:126)

The order is: `hw_check_approved` as now, then `hw_write_approved start` (or refuse), then the rest as now, and
`hw_launch` last. R2's line comes just before `hw_launch`:
`approved <at>, <in your shell | inside Claude Code>`. For a run whose `.approved` has no `in_claude_code` field (one
approved by 0.8.3), it prints `approved <at>`.

### `resume` (`cmd_resume`, session.sh:188)

The flags are `--budget`, `--new-overlay` and `--per-session N`. The order:
1. `hw_check_approved`, as now. It runs first, so an edited overlay is still refused with today's message, the one
   that names `hawthorne overlay` (locked `tests/test-hawthorne-overlay-cross-session.sh` relies on it).
2. With no copy, write one (R9).
3. Otherwise, if the copy's bytes differ from the live overlay's:
   - without `--new-overlay`, refuse (R6), saying when the copy was written and that the overlay was approved again at
     `<at>`;
   - with it, print the allow-rule diff (`comm` of the two sorted lists) and rewrite the copy (R7).
4. `--budget`, as now. Then rewrite the record, because the hash changed (R8).
5. `hw_check_copy`, then launch.

Locked `tests/test-hawthorne-overlay-cross-session.sh:159-162` approves again and then resumes, expecting it to go
ahead. Its `hw overlay` rebuilds the same overlay from the same dry run and settings, so the bytes match the copy and
step 3 passes. The test-writer confirms this on both mocks before T1 is done.

### The supervisor (`hw_segment`, session.sh:238; `hw_supervise`, :315)

`hw_segment` runs `hw_check_copy` first. On failure it does
`st_update '.stop_reason = "other" | .stop_detail = $d | note(...)'` and returns without launching (R12). The loop in
`hw_supervise` already breaks on a stop reason, and `hw_finalize` keeps the reason. The `--settings` argument becomes
the copy's path (R10). The launch line gains `HAWTHORNE_APPROVED=<copy path>` next to `HAWTHORNE_RUN` (R13).

### The gate (`hooks/hawthorne-gate.sh:31`)

`overlay=${HAWTHORNE_APPROVED:-$dir/settings.json}`. When `HAWTHORNE_APPROVED` is set:
- it must be an absolute path to a regular, readable file holding one JSON object, or every request is denied with
  the reason (R14);
- the allow-list read at :111 already runs on `$overlay`, so it follows.

Unset, the gate behaves exactly as in 0.8.3, which is what the gate's locked tests (they set `HAWTHORNE_RUN` and not
the new variable) exercise. The variable comes from the supervisor's environment, through Claude Code to the hook
process. A lead's Bash command can't change the environment of Claude Code's own hook processes.

### State machine: a run's approved copy

```
            approve (any shell)            start (user's shell)
 unapproved ───────────────► approved ─────────────────────────► copied ──► session launched ──┐
     ▲  overlay or scope          │  hash or lint fails: refuse    │  ▲          (R10, R13)      │
     │  changed                   ▼                                │  │ R11 passes              │ session ends
     └──────────────────── (stays approved)                        │  └──────── before every ◄──┘
                                                                   │            session
                 resume: hash ok, copy == live ─────────────────►  │
                 resume: copy != live, no --new-overlay: refuse    │
                 resume --new-overlay: hash ok → copy rewritten ►  │
                 R11 fails before a session: stop "other" ─────────┴──► stopped (resume to continue)
```

### Failure modes

- **`$HOME` isn't writable** (an odd box, a read-only home): `start` refuses with the path (R5). The run never starts
  on the live file.
- **The copy is deleted overnight:** this needs a write outside the sandbox, so something other than the lead did it.
  The next session's R11 check stops the run. `resume` then writes a fresh copy (R9) after `hw_check_approved`.
- **The live overlay is edited overnight:** the session already running is unaffected. Before the next session, R11
  stops the run with a `stop_detail` that names the file. That is the signal: nothing legitimate writes the overlay
  during a run, since the run's controls refuse `hawthorne overlay`.
- **The run file's `.approved.sha` is forged overnight:** R11 compares it with the record outside the workspace, so it
  stops the run.
- **Two repos, same run id:** the per-repo key separates them.

### Security notes

- **The trust root is the user's own `start` and `resume`.** The copy is made from what passed `hw_check_approved` in
  the user's shell, and nothing after that reads the live file for permissions.
- **Known limit: the sandbox write list.** A user whose sandbox write list (in their own settings, merged into the
  overlay's sandbox block) reaches `~/.local/state/<KIT_NAME>/` would let the lead's sandboxed commands write the
  copy. The core doesn't check this. Backlog it, with the probe's way of reading the merged sandbox block.
- **Known limit: old copies are never removed.** A copy holds no secret, only rule bodies, which are already in the
  repo's `.agent/`.

## Per-session checkpoints (C-39; R17 to R25)

### The run file

- `.per_session`: null, or N of 1 or more.
- `.finished_at_launch`: a number, the finished-task count when the current session launched. `hw_segment` sets it
  next to `segment_started`.

A task is finished when its status is `done` or `parked` (D-3 A).

### `hawthorne next` (`cmd_next`, run.sh:513)

Inside the jq program:
- After `.stop_reason` and `$stopped` are handled, and before the task and spec branches, it computes
  `$fin = [.tasks[] | select(.status == "done" or .status == "parked")] | length`.
- If `.per_session` and `.segment_started` are set, and `$fin - .finished_at_launch >= .per_session`, it emits the
  checkpoint (R19).
- Only a would-be `task` or `spec` action is replaced. When nothing is ready, the stop branch still runs (R20).
- The `then` text: "Commit what passed, then end your turn. Say nothing further. The supervisor starts a fresh session,
  which picks up from the run file."

### The supervisor

`action=$(cmd_next ...)` is already read after each session. On `checkpoint`:
- it adds the note `checkpoint after <n> tasks; starting a fresh session` and does `.restarts += 1`, as for any fresh
  session;
- it skips the stall counter (R21);
- it loops, and `hw_segment` resets `.finished_at_launch`.

The new session's prompt is `/hawthorne resume <run>`, as for any restart.

### `start` and `resume`

Both parse `--per-session N`. `start` takes 1 or more, `resume` 0 or more (0 is stored as null). The value is stored
before launch. It isn't part of the approval hash, because the user sets it in their own shell at start.

### Moab (R25)

`lib/moab/stage.sh`:
- `cmd_start` parses `--per-session N` beside `--usage-reset` and passes it to `HW start`;
- `cmd_resume` parses `--per-session N` and `--new-overlay` and passes them to `HW resume`.

The values are checked by `hawthorne`; `moab` just passes them on.

### Help lines (R26)

These are edited in place, so the line count and the AGENTS.md ranges stay:
- `bin/hawthorne:5` becomes `hawthorne start [run] [--per-session N]`;
- `bin/hawthorne:8` becomes `hawthorne resume [run] [--budget 2h] [--per-session N] [--new-overlay]`;
- `bin/moab:14` gains `[--per-session N]`;
- `bin/moab:18` gains `[--per-session N] [--new-overlay]`.

## Locked edits

These are recounted against every test file on `ship/core-0-9-0-s1b-core-0-9-0-overlay` (df0b9cb). The planner
recounts again on the stage branch and names any it finds.

1. **`skills/hawthorne/SKILL.md` (pinned, R24).** The user makes this edit on the stage branch at the check-in, with
   the two render sums it moves in `tests/fixtures/render-0.4.0.sha256` and a comment line like the file's others.
   - Line 105 changes from:
     `Repeat until \`hawthorne next\` says stop:`
     to:
     `Repeat until \`hawthorne next\` says stop (a \`checkpoint\` ends this session, not the run):`
   - After the `**\`stop\`**` paragraph (line 169-170), add this paragraph:
     ```
     **`checkpoint`** (`finished`): this session has finished the tasks `--per-session` gives it. Commit what passed and
     **end your turn**. Say nothing further. The supervisor starts a fresh session, which picks up from the run file. In a
     campaign stage, don't check the exit criteria at a checkpoint: that waits for `stop`.
     ```
2. **`tests/lib.sh:10` (D-5 A).** In the same commit, the user adds `HAWTHORNE_APPROVED` to the `unset` list, so a
   locked gate test run inside a 0.9.0 night doesn't read that night's approved copy.
3. **None other for C-32**, provided the overlay's bytes are deterministic (see `resume` above). If the test-writer finds
   `tests/test-hawthorne-overlay-cross-session.sh:162` failing, T1 parks with that line named; it is not loosened.

## Formal model

Not needed. The copy's life is a straight line with one loop, the per-session check, and every transition is a
single-writer step in the user's shell or the supervisor. The race that matters, the live file changing between check
and copy, is closed by hashing the copy itself (R4), not by ordering.

## For the implementer briefs (S1b journal, 2026-12-18)

- A subshell that answers by exit status needs a status of its own for "no match", since bash exits 1 on a fatal
  error.
- Check here-string loops with `|| exit 2` (or `|| return 1`).
- Test `-f` together with `-x`, since a directory is executable.
- Never turn a failed `ka_get` into an empty list.
- Run `agent-verify full` once per reviewed head, never beside another test run (each takes 27 to 28 minutes).
- In a campaign stage, the review goes at `.agent/review/ship/core-0-9-0-s2-core-0-9-0-approve.md` (B-179).
