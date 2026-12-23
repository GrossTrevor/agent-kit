# core-0-9-0-fixes: design

## Components

### The second-opinion default: `lib/adapter.sh`, ADAPTER.md, MIGRATION.md (R1 to R5)

- The defaults sit in `lib/adapter.sh:125-127`. With D-1 A only `SECOND_OPINION_ASK_CMD` changes, to `codex exec
  --skip-git-repo-check "<prompt>"`. Nothing in the core fills in placeholders except the dry run
  (`lib/hawthorne/overlay.sh:341`); the agent pastes the rendered value and fills them in.
- The value stays one bare command, which is what the agents' texts ask for ("as the whole command — no `cd … &&`, env
  prefix, pipe or redirect", `agents/reviewer.md:26`, `skills/decide/SKILL.md:37`) and what a kit's `codex exec *`
  exclusion matches (the 2026-12-23 probe, requirements.md). No pinned text changes (R25).
- `kit-info health` (`bin/kit-info:869-896`) checks placeholders only (R3). T1's test runs the dry run's check
  (`overlay.sh:335-348`) on the new value and matches it against `codex exec *` as a glob.
- The rendered `agents/reviewer.md`, `skills/decide/SKILL.md` and `skills/formal-model/SKILL.md` change on the workspace
  mock, which sets no second-opinion key (its three sums in `render-0.4.0.sha256`, a locked edit). The web mock sets all
  three keys, so its sums stay.
- B-124 goes back to the backlog with the probe's result, retargeted by the check-in (D-1 A).

### The installer: `tools/kit-install.sh`, `lib/install/` (R6 to R11)

- A new manifest, `~/.config/<KIT_NAME>/install-home.sha256`, in `installed.sha256`'s line format (`<64 hex>  <path>`),
  paths relative to `INSTALL_HOME`, listed with `find … -type f -print0` (AGENTS.md: never a glob), sorted under `LC_ALL=C`.
  `_ki_line_ok` and `_ki_man_ok` (`lib/install/place.sh:24-33`) are reused or mirrored. A path holding a newline is refused.
- Before step 1's swap (`:203-221`), and after every check: read the manifest, hash the old `INSTALL_HOME`, and for each file
  that differs or isn't listed copy it to `$SCRATCH/pending/install-home/<rel>` and write `<rel>.diff` against the staged
  copy where one exists. The existing pending swap (`:377-400`) then carries them into `~/.config/<KIT_NAME>/pending/`
  with the same modes. A symlink under the old `INSTALL_HOME` is recorded as a symlink (its target), never followed.
- Any failure there (hash, copy, diff other than exit 1) ends the install before the swap (R9). A missing `diff` saves the
  copy with a warning, as `pend_keep` does.
- The summary gets one more section, "Replaced (local edits saved):", one line per file with the path of its saved copy and
  diff, and "Couldn't check INSTALL_HOME for local edits: no record of the last install" when R8 applies.
- The manifest is written after the swap succeeds, through a temp file and `mv`, so a failed install keeps the old record.

### A bounded pinned row: `lib/plan-pins.sh`, `hooks/kit-guard-tests.sh` (R12 to R15)

- Syntax, in plan.md:
  ```
  | `tests/fixtures/render-0.4.0.sha256` | T2 | sum lines: agents/reviewer.md, skills/decide/SKILL.md |
  ```
  `pp_table` validates the list after `sum lines:` (trimmed, comma-split, each entry checked as `file` is). The table's
  columns, the approval hash and `pinned.json`'s shape don't change: the `change` cell is already in both (R15).
- `pp_pinned_ok` stays the whole-file check. A new `pp_pinned_bound <file>` prints a bounded row's sources for the file (none:
  not bounded; any bounded row wins, R15). The guard, at `hooks/kit-guard-tests.sh:89`, calls it after `pp_pinned_ok`
  passes, and for a bounded file builds the content the edit would leave:
  - Write: `content`.
  - Edit: the current file with `old_string` replaced by `new_string` (the first match, or all with `replace_all`), in jq
    with literal string operations (`index`, `split`/`join`), never a regex. `old_string` not found: refuse (R14).
  - MultiEdit: each edit in order, the same way.
  Then it compares with `git show <base>:<rel>` line by line: same line count, and each differing pair is two sum lines
  with the same name, one of the row's sources (R13). Anything else refuses with a message naming the first line that
  isn't allowed.
- Fail-closed throughout (AGENTS.md, Kit hooks). The guard's cost stays bounded: it already caps `pinned.json` at 1 MiB, and
  a bounded file over 1 MiB is refused before it is read.

### `moab close`: `lib/moab/checkin.sh` (R16 to R19)

- With D-2 A: `moab journal <campaign> add follow-up --text …` is a fifth kind (`bin/moab:21`, `lib/moab/campaign.sh:226-228`,
  and the `--help` range if the header changes length). `cmd_close` (`lib/moab/checkin.sh:157-206`) files each
  `**follow-up:**` line with `kit-status backlog add --kind follow-up --title <first sentence, cut at 80> --text-file <f>
  --source "campaign <C> <stage> journal" --by moab`, before the final report.
- No double filing (R18): close records each filed entry's journal line number and B-id in the state file (`.closed_items`
  or similar, through `mb_update`) as it goes, and skips recorded lines on a second run. A failure stops before the
  archive, naming the filed and the unfiled.
- `final-report.md` gets "## Filed in the backlog", one line per B-id. `lessons-proposal.md`'s greps don't match
  `follow-up`, so R16 and R19 need no other change.

### `kit-status`: `lib/status/backlog.sh`, `store.sh`, `view.jq` (R20 to R22)

- B-67, as tested in core-0-7-0's review r3: `bl_parse` adds a private `ks` (true when the line where the kind belongs is a
  status line, so there's no kind line), dropped by `bl_public`, and `bl_check`'s `:334` becomes `if $en.kind == "" and
  $en.ks`.
- B-73: `view_json` (`store.sh:163-189`) passes a small backlog map, `{"B-<n>": {status, specced}}`, from `bl_parse`,
  empty when the backlog is missing or unreadable (R22). `boxes_json` keeps its parse; `view.jq` reads a trailing
  `(B-<n>)` from a task's `text`/`goal`, and the next action (`:167-170`) drops ready tasks whose entry is `open` or
  `specced`, giving R21's line when every ready task was dropped, or the remaining ones otherwise. Every screen gets it
  from `view_json`, so `--line`, the screen and the report agree.

### `lib/steps.sh` (R23)

- `steps_review_units`: move the `case $rc` before the `cat`, removing the file on 3 and on every status but 0, as B-229's
  entry gives.

## Failure modes

- Nights run the installed 0.8.3 tooling, which reads no pinned table, so tonight B-51 is exercised by its tests only.
  After 0.9.0 ships, a plan written for S3's table keeps its meaning: its rows are whole-file rows unless a `change` cell
  happens to start with `sum lines:`.
- R13's base: the run's base ref, as the guard already uses for "an existing test on the base". A sum line added by an
  earlier task on the stage branch isn't on the base, so the bounded edit may change only lines already on the base. A new
  source's first sum line needs a whole-file row.
- The install manifest is per kit name, so two kits sharing a name share it. That's as `installed.sha256` is today.

## Security and privacy

- The bounded row narrows what a run may do; a whole-file row is still the widest. A bounded row never unlocks a file that
  no row pins.
- The installer copies the user's own edited files into the user's own config directory, mode 700 directories and
  `go-rwx` files, as `pend_keep` does. A copied adapter may hold a credential check: it stays local.

## Production actions

None. The user installs the 0.9.0 release by hand, as before (S9).

## Formal model

None needed: no new states or concurrent writers. `moab close`'s resumability (R18) is a two-state record per entry,
covered by a test that fails the third of four filings and runs close again.
