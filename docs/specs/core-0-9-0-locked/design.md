# core-0-9-0-locked: design

Line numbers are main's at `c857faa`, apart from S2's code (`hw_write_approved`, `hw_check_copy`, `hw_segment`'s
launch line, `tests/lib.sh:10`), which is `ship/core-0-9-0-s2-core-0-9-0-approve`'s, merged before the night.

## The table (R1 to R3)

In plan.md, anywhere after the header:

```
## Pinned locked edits

| file | task | change |
|---|---|---|
| `tests/test-contract.sh` | T2 | line 131's expected message gains the built-in refusal's wording |
```

- **Reading.** The section runs from its heading to the next `## ` heading. Rows are lines starting with `|`, without the header
  row or the `|---|` row. Cells are trimmed, and the `file` cell's backticks are stripped (a cell without backticks is
  taken as written). The heading match is case-insensitive.
- **Checks at init (R2).** These are:
  - three non-empty cells;
  - `file` relative, with no `..` segment, no `*`, `?` or `[`, and no control character;
  - `task` one of the plan's `## Task index` ids (the ids `kit-status <slug> --json` gives, as `cmd_init` already reads them).

  A duplicate row (same file and task) is kept once. The same file pinned to two tasks is two rows.
- **The source.** `hw_spec_cat <slug> plan.md <ship>`, the same call `hw_plan_verifies` makes (`lib/hawthorne/run.sh:334`),
  so a stage branch's plan wins as it does for verify commands (B-107).
- **The run file:** `.pinned: [{slug, file, task, change}]`, after `.tasks`. Missing in a run file 0.8.3 wrote, and
  read as `[]`.

## The shared library (R20): `lib/plan-pins.sh`

Sourced by `bin/hawthorne`, `bin/kit-status` and `hooks/kit-guard-tests.sh`; it needs `lib/common.sh`. Functions:
- `pp_table <plan text on stdin>`: prints `file\ttask\tchange` rows, or exits 1 naming the bad row (R2).
- `pp_owns <plan text on stdin> <task id>`: the backticked paths on that task's `- owns:` bullet and its
  more-indented continuation lines, under the `### <id>` heading (`check_branches_ws`'s reading,
  `lib/status/check.sh:62`, narrowed to one task). A parenthesis after a path, like `` `lib/x.sh` (`fn`) ``, isn't
  part of it, and backticked words without a `/` or a `.` aren't paths.
- `pp_locked <root> <rel> <cfgroot>`: 0 when the repo's test globs match `<rel>` (`kit_protected_test`) and it exists
  on the base (`base_ref`, `git cat-file -e`). Sourcing `lib/kit-common.sh` and `lib/kit-rules.sh` happens once, inside it,
  so `kit-status` doesn't load them unless asked.
- `pp_unflagged <slug> <plan text> <root> <cfgroot> <not-done ids>`: `task\tfile` for R17, shared by `questions` and
  `--check`.

Where exactly each one sits, and private helpers' names, are the night's choice (campaign Delegation).

## Prep: init, overlay and the approval hash (R3 to R6)

- `cmd_init` reads each spec's table after its verify commands, refuses on R2, and puts `.pinned` into the run file.
  After `hw_warn_no_verify` it prints R4's block, a row per line: `  <slug> <task>  <file>  (<change>)`.
- `cmd_overlay` prints the same block before "Ask the user".
- `hw_approval_hash` gains `+ (if ((.pinned // []) | length) > 0 then {pinned} else {} end)` inside its jq. That's
  the same pattern as the campaign's branches. An empty table hashes as 0.8.3's (R5).
- `cmd_start` and `cmd_resume`, after `hw_check_approved`, re-read each spec's table (`pp_table`, same source) and
  compare with `.pinned` for that slug (R6). The refusal is
  `refused: plan.md's pinned locked edits for <slug> changed after the run was prepared. Prepare it again: /hawthorne prep <slugs>`.
  An approved run file's `.pinned` can only change by forging the hash, which `hw_check_approved` already refuses.
  This check catches a plan edited after init, which the hash can't see.

## The approved directory (R7, R8)

S2's directory `~/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/` gains `pinned.json`, `jq -c '.pinned // []'`
of the run file. `hw_write_approved` writes it with the copy, temp file and `mv`, mode 600, and reads it back.
`record.json` gains `pinned_sha`. `hw_check_copy` adds a check: `pinned.json` exists, and its sha256 equals
`pinned_sha`. A record without `pinned_sha` (written by S2's code before this stage merged) fails the check; `resume`
rewrites the record as it does after `--budget`. The run file's `.pinned` is approved, so it never changes after
`start`.

## The test guard (R9 to R14, +1 review)

`hooks/kit-guard-tests.sh` today: the trusted-stamp block, then scope, then globs (crash refuses), vendored ask, the
override (three `kit_test_edits_allowed` calls), protected-test match, then the base or HEAD lookup and the block.

Changes:
1. **The override (R9, R13).** `kit_test_edits_allowed` (`lib/kit-common.sh:40`) returns 1 when
   `HAWTHORNE_APPROVED` is set and not empty. Its only other caller is the bash guard's snapshot-rewrite rule
   (`hooks/kit-guard-bash.sh:564`), which therefore also ignores the override in a run. That file doesn't change, and
   the rule only gets stricter there (R9a). T2's test covers it on both sides.
2. **The pinned unlock (R10, R11, R12).** It comes right before the block at the end, where the guard has already decided the
   file is a locked test (on the base, or at HEAD for the implementer). `pp_pinned_ok <file path as R1 writes it>`:
   - `HAWTHORNE_APPROVED` must be absolute, without `..`, and start with `$HOME/.local/state/<KIT_NAME>/hawthorne/approved/` (KIT_NAME by
     `ka_val`). Symlinks are resolved with `realpath -e`, and the result must still sit there.
   - It must name a regular file. `pinned.json` beside it must be a regular file, at most 1 MiB, holding a JSON array, read with
     `jq -e 'type == "array" and all(.[]; type == "object" and (.file | type) == "string")'`.
   - It passes on an exact match: `jq --arg f "$p" 'any(.[]; .file == $f)'`.
   - Any failure is "not pinned". The block message gains one line when `HAWTHORNE_APPROVED` is set:
     `It isn't pinned for this run: plan.md's ## Pinned locked edits names the files a run may change.`
     The `touch .agent/allow-test-edits` hint is left out then, since R9 ignores it.
   - The path is `rel` for a repo. In a workspace it's `<kc_repo_name of the root's main checkout>/<rel>`. A linked worktree's `rel` is already
     the main checkout's.
3. Nothing before the protected-test match moves (R12): the trusted stamp, the glob crash and the vendored ask keep their
   order, and the unlock can only turn a block into an allow for a pinned path.

Why the approved directory, not plan.md or the run file: the lead can write both (the checkout is in its sandbox), and
can't write `~/.local/state` (S2 design, "Where it lives"). Why `HAWTHORNE_APPROVED`, not `HAWTHORNE_RUN`: S2 puts it
in `tests/lib.sh`'s `unset` list, so a night running the locked guard tests in a session that has it set still gets
0.8.3's answers. `HAWTHORNE_RUN` isn't in that list, so keying on it would need a locked edit.

## The override at prep and start (R15, R16)

- `cmd_preflight` and `cmd_init` refuse first thing when `$MAIN/.agent/allow-test-edits` exists:
  `refused: .agent/allow-test-edits exists, which unlocks every existing test. Delete it, and pin the locked edits in plan.md's ## Pinned locked edits instead.`
  Moab's preflight calls `hawthorne preflight`, so it refuses too, with no change in `lib/moab/`.
- `hw_refuse_weakened` (`lib/hawthorne/session.sh:72`) checks the kit's `WEAKENED_FILES` first, as now. Locked
  `tests/test-contract.sh:131` expects the mock's text. Then, if `.agent/allow-test-edits` is in neither list, it
  refuses with the built-in text.

## B-50: flagging (R17 to R19)

- `cmd_questions` gets two sections per slug, after "tasks with no verify command":
  - **R17.** `pp_unflagged` over the not-done tasks, with plan.md from the same source.
  - **R18.** `git log --diff-filter=A --format= --name-only <base> --since=<plan.md's last commit time on the source>`, filtered
    by the test globs. It reads the base only, and a path that's since been deleted is left out.
- `check.sh` calls `pp_unflagged` in `check_tasks`' slug pass and prints a `cnote` per row (R19). It reads plan.md with
  `spec_cat`, as `check_branches_ws` does.

## State machine

There's none: the table is read at init, approved, and frozen in the approved directory for the run's life.

## Failure modes

- **plan.md edited after init:** `start` and `resume` refuse (R6), and the guard reads only `pinned.json` (R14).
- **The run file's `.pinned` edited after approval:** `hw_check_approved` refuses, because the hash changed.
- **`pinned.json` removed or edited mid-run** (only the user can): the next session's check stops the run (R8). The guard,
  meanwhile, unlocks nothing it can't read (R11).
- **A lead that sets `HAWTHORNE_APPROVED` to a path of its own:** the path must be under `~/.local/state/...`, which it can't
  write. If the path doesn't exist, nothing is unlocked.
- **A kit whose `WEAKENED_FILES` already lists the override:** the same refusal at start, plus the new one at prep.

## Locked edits

There are none tonight, by this reading. Before approval, the planner recounts against every test file on S2's merged
head (AGENTS.md: "Before asking for a locked edit, recount it"):
- every test that runs `hawthorne preflight` or `init` with `.agent/allow-test-edits` present;
- every test that hashes an approval and compares it with a literal;
- every test that runs the test guard with `HAWTHORNE_APPROVED` set;
- every test that compares `kit-status --check` output byte for byte (`tests/fixtures/status-check-ws-0.4.0.txt`)
  on a plan whose `owns` names a locked test.

## Security and privacy

- **The trust root.** It's the approved directory, as for S2's copy. Everything the lead can write (plan.md, the run file,
  `.agent/`) is read only at prep, or compared against the approved copy.
- **What it loosens.** A pinned file becomes editable all night, by any of the run's agents, and the user approved that
  at prep (B-136). The override, which unlocked every file, stops working in a run.
- **Known limit (B-136, out of scope).** A Bash `sed -i` on a locked test isn't seen by the test guard, as today.

## Production actions

None.

## Formal model

None. The guard's rule is one membership test against a frozen list, and the property case (R14) covers its inputs.
