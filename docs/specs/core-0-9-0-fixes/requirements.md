# core-0-9-0-fixes: the small fixes

Stage S8 of the campaign `docs/specs/core-0-9-0/campaign.md`: backlog B-137 and B-124 (the second-opinion default), B-139
(the installer), B-51 (a pinned row bounded to sum lines), B-57 (`moab close`), B-67 and B-73 (`kit-status`) and B-229
(`steps_review_units`). It depends on S3 (the pinned table, which B-51 builds on) and S4 (`lib/steps.sh`, B-229), both
merged, and starts from main.

+1 review: T2 changes the installer and T3 the test guard, so the stage's fix round gets its own review before the merge
(AGENTS.md, campaign.md S8).

Decisions, in `decisions.md` (decided by the user at the 2026-12-23 check-in, when the spec was approved):
- D-1 A: B-137's flag only. B-124 (stdin) goes back to the backlog, since a redirect breaks the sandbox exclusion (R1 to
  R5). campaign.md's S8 exit criterion 2 is reworded, approved again.
- D-2 A: a `follow-up` journal kind, which `moab close` files in the backlog itself, safe to re-run (R16 to R19).

## Context

Eight entries the campaign kept for v0.9.0 (core-0-9-0 D-2 B, D-3 A), each small, plus B-51, which S3 moved here
(core-0-9-0-locked D-1 B), and B-229, which the user added at the 2026-12-21 check-in:

- **B-124.** codex's `codex exec` appends piped stdin to its prompt and has no flag to skip it. With an open socket on
  stdin it waits on "Reading additional input from stdin..." (B-95: once for 4.5 hours). 0.8.1 bounds the wait at 10
  minutes in the reviewer, /decide and /formal-model (K-17, text in `agents/reviewer.md:30-31`,
  `skills/decide/SKILL.md:42-43`, `skills/formal-model/SKILL.md:27-28`), so a hang costs up to 10 minutes of a review. The
  lasting fix is a default that never reads stdin. A default can change only in a minor release (repo D-8 A).
- **B-137.** The default `SECOND_OPINION_ASK_CMD`, `codex exec "<prompt>"` (`lib/adapter.sh:127`), fails at a multi-repo
  workspace's root, which isn't a git repo: "Not inside a trusted directory and --skip-git-repo-check was not specified."
- **B-139.** `tools/kit-install.sh` swaps the whole `INSTALL_HOME` for a staged copy and removes the old one (step 1,
  `:203-221`) without comparing anything. A kit's credential check that existed only as a local edit to the installed
  `kit/adapter.sh` was lost that way, and the next Moab preflight failed with credentials UNKNOWN. The agents and skills
  that step 5 places have had a manifest (`~/.config/<KIT_NAME>/installed.sha256`) and a pending copy with a diff since
  0.8.0. Nothing under `INSTALL_HOME` is recorded.
- **B-51.** S3's `## Pinned locked edits` table (`lib/plan-pins.sh`, `pp_table`) unlocks a pinned file whole, for the whole
  run: its `change` cell is free text that no code enforces. A task that changes a pinned source (`agents/*.md`,
  `skills/*/SKILL.md`) must also change its lines in `tests/fixtures/render-0.4.0.sha256`. Pinning that fixture today lets
  the run rewrite every line of it, so S1b parked such a task (T6) instead.
- **B-57.** `moab close` (`lib/moab/checkin.sh:189-199`) proposes every `lesson`, `dead-end` and `decision` journal entry for
  AGENTS.md. A "candidate for a later task" line in the journal becomes a lesson proposal and is never filed as work
  (INBOX-2 item 12, step 3).
- **B-67.** `bl_check` (`lib/status/backlog.sh:334-335`) skips the status check when an entry's kind and status both read
  as empty. `bl_parse` gives `""` both for a missing status line and for an empty one, so a hand-edited entry with an
  empty kind and no status line reports only "no kind line". "no status line" appears on the next `--check`.
- **B-73.** `kit-status roadmap-1-0 --line` offers `/overstreet roadmap-1-0 (start C-21, …)` for every ready, unticked
  roadmap row (`lib/status/view.jq:167-170`), though those rows live in the backlog and are built under their own specs.
  `view_json` (`lib/status/store.sh:163-189`) has no backlog input today.
- **B-229.** `steps_review_units` (`lib/steps.sh:156-180`) reads the units file before it checks the exit status. When
  `kit_review_units` exits 3 (0.8.3's steps) and a TMPDIR cleaner unlinks the file first, the report says the units
  couldn't be read and leaves out 0.8.3's steps.

The users are kit maintainers who install and upgrade kits, the agents that run second opinions, and the user, who reads
`kit-status` and closes campaigns.

## Requirements

### The second-opinion default (B-124, B-137)

Probed on 2026-12-23, codex 0.172.0, Claude Code with `codex exec *` in `sandbox.excludedCommands` and the allow rules:
`codex exec --skip-git-repo-check "<p>"` ran outside the sandbox and answered. The same command ending in `</dev/null`,
or starting with it, ran inside the sandbox and failed (read-only file system, network refused). So a redirect in the
value takes codex out of a kit's exclusion, and B-124's fix can't live in the default value. `codex review --help` says
it reads stdin only for a `-` prompt, so `SECOND_OPINION_CMD` never had B-124's hang.

- R1. THE core's default `SECOND_OPINION_ASK_CMD` SHALL run at a multi-repo workspace's root that isn't a git repo. With
  D-1 A it is `codex exec --skip-git-repo-check "<prompt>"`.
- R2. THE core's default `SECOND_OPINION_CMD` SHALL stay `codex review --base <base>`.
- R3. THE new default SHALL pass `kit-info health`'s second-opinion check (`bin/kit-info:869-896`) unchanged, and Hawthorne's
  dry run (`lib/hawthorne/overlay.sh:335-348`) SHALL treat it as it treats 0.8.3's. It SHALL still match `codex exec *`.
- R4. ADAPTER.md's `SECOND_OPINION_ASK_CMD` row SHALL show the new default and say why the flag is there. Both rows SHALL say
  that a redirect, pipe or prefix in a value takes it out of a `sandbox.excludedCommands` pattern like `codex exec *`.
  MIGRATION.md's `## 0.8.3 to 0.9.0` SHALL say the default changed, that a kit which set its own value is unaffected, and
  that a workspace kit with its own value adds the flag.
- R5. A kit that sets either key SHALL get exactly its own value, as in 0.8.3.

### The installer (B-139), +1 review

- R6. WHEN `tools/kit-install.sh` installs THE installer SHALL record the sha256 of every regular file under the new
  `INSTALL_HOME`, by path relative to it, in a manifest under `~/.config/<KIT_NAME>/`, written with the same care as
  `installed.sha256` (mode, a refused symlink or non-regular path).
- R7. WHEN an install finds a recorded manifest THE installer SHALL, before the swap, compare every file under the old
  `INSTALL_HOME` with it. For each file whose sha differs, or that the manifest doesn't list, it SHALL save the old copy
  under `~/.config/<KIT_NAME>/pending/` and, where the new `INSTALL_HOME` has the same file, a `diff -u` between them, and
  SHALL list each in the summary under its own heading. Then it SHALL install as today.
- R8. IF no manifest is recorded (an install over 0.8.3 or older, or a first install over an existing `INSTALL_HOME`) THEN
  the installer SHALL say in the summary that it couldn't check for local edits, and install as today.
- R9. IF the comparison or a save fails THEN the installer SHALL refuse before the swap, with `INSTALL_HOME` unchanged
  (fail closed: a local edit is never removed unsaved). AGENTS.md's "every check runs before the first write" holds.
- R10. A file under `INSTALL_HOME` that a kit marks as the user's (none today) is out of scope. Every file is compared.
- R11. With no local edit, an install SHALL write the same files to the same places as 0.8.3's, apart from the new manifest.

### A pinned row bounded to sum lines (B-51), +1 review

- R12. A `## Pinned locked edits` row whose `change` cell starts with `sum lines:` followed by a comma-separated list of
  repo-relative sources SHALL be a bounded row. `pp_table` SHALL refuse a bounded row whose list is empty, or holds an
  absolute path, `..`, a glob or a control character, as it refuses such a `file`. Any other `change` text is a whole-file
  row, as in S3.
- R13. WHILE a run's approved `pinned.json` holds a bounded row for a file THE test guard SHALL allow a Write, Edit or
  MultiEdit of that file only when the file it would leave differs from the file on the base in sum lines only. A sum line
  matches `^[0-9a-f]{64}  (.+)$`, and its name must equal one of the row's sources or end in `/` and that source. Every
  other line, comments included, stays byte-identical, in the same order, and no line is added or removed.
- R14. IF the guard can't compute the file an edit would leave (an `old_string` not found, an unreadable file or base, a
  tool input it can't parse) THEN it SHALL refuse.
- R15. A file pinned by a whole-file row and a bounded row SHALL be bounded. Nothing about whole-file rows, the approval
  hash or `pinned.json`'s path changes: the `change` cell is already in both.

### `moab close` and later tasks (B-57)

- R16. A journal entry that D-2's answer marks as a later task SHALL NOT appear in `lessons-proposal.md`'s "For AGENTS.md" or "For
  CLAUDE.local.md".
- R17. WHEN `moab close` runs THE close SHALL file each later-task entry in the backlog (`kit-status backlog add --kind
  follow-up`) with the entry's text, the stage and the campaign as its source, before archiving, and SHALL list each new
  B-id in `final-report.md` under its own heading.
- R18. IF filing an entry fails THEN `moab close` SHALL stop before archiving, say which entries were filed and which
  weren't, and a second `moab close` SHALL NOT file an entry twice.
- R19. Lessons, dead ends, decisions and quirks SHALL go where they go in 0.8.3.

### `kit-status` (B-67, B-73)

- R20. WHEN a backlog entry's kind line and status line are both missing or empty THE `kit-status --check` SHALL report
  both "no kind line" and "no status line" in one run. An entry with an empty kind and a valid status reports only the
  kind, and one with a valid kind and a missing status only the status, as today.
- R21. WHEN a spec's ready task comes from a tasks.md row ending in `(B-<n>)` whose backlog entry is `open` or `specced`
  THE next action SHALL leave that task out of the `/<ship> <slug> (start …)` list, and SHALL say instead where it lives:
  `<slug>: N rows in the backlog; next: B-<n> specced in <spec>` when one is specced, or `<slug>: N rows in the backlog`
  otherwise.
- R22. `kit-status --check`, the tick counts, and every spec whose rows carry no open or specced `(B-<n>)` SHALL be
  unchanged. A missing or unreadable backlog SHALL leave the next action as it is today.

### The morning report (B-229)

- R23. `steps_review_units` SHALL decide on the exit status before it reads the units file: on exit 3 it prints
  `undefined`, on any status but 0 and 3 it prints `bad`, and only on 0 it reads the file. A lost file on exit 0 still reads
  as `bad`.

### Compatibility, tests and docs

- R24. Every locked test SHALL pass, apart from the locked edits the user makes on the stage branch before `moab prep`,
  which plan.md lists after a recount against every test file on main. R1 moves at least the `SECOND_OPINION_ASK_CMD` line
  of `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`, three workspace lines of
  `tests/fixtures/render-0.4.0.sha256`, and the defaults and ADAPTER.md rows that
  `tests/test-second-opinion-timeout-0-8-1.sh`, `tests/test-review-keys-0-8-0.sh` and
  `tests/test-hawthorne-second-opinion-0-8-0.sh` pin.
- R25. THE stage SHALL add no adapter key and change no `agents/*.md` or `skills/*/SKILL.md` source.
- R26. Each entry's case SHALL be reproduced by a new test file, shown red on main and green on the stage branch, on both
  mock kits where it applies to both. B-51's test has refusal cases for another line and for another source.
- R27. `release-notes.md` SHALL hold each change's CHANGELOG lines and MIGRATION text (the new default, the new install
  manifest and pending entries, the bounded row's syntax, the journal's later-task entries), the test files and the known
  limits.

## What changes

- `lib/adapter.sh` (one default), ADAPTER.md, MIGRATION.md: R1 to R5.
- `tools/kit-install.sh` and `lib/install/` (a new file if the planner wants one): R6 to R11.
- `lib/plan-pins.sh` and `hooks/kit-guard-tests.sh`: R12 to R15.
- `lib/moab/checkin.sh` (close), and `bin/moab` and `lib/moab/campaign.sh` if D-2 adds a journal kind: R16 to R19.
- `lib/status/backlog.sh` (R20), `lib/status/store.sh` and `lib/status/view.jq` (R21, R22).
- `lib/steps.sh`: R23.
- Must not change: any `agents/*.md` or `skills/*/SKILL.md` source, `kit-guard-bash.sh`, `policy.sh`, the overlay's
  rules, the run guard, any adapter key's name, a whole-file pinned row's meaning.

## Out of scope

- Checking that a bounded row's new sums are right. The guard bounds which lines change; `tests/test-pipeline-isolation.sh`
  checks the values, as it does today.
- Edits through Bash to a pinned file, which the test guard doesn't see (S3's known limit).
- B-124's stdin fix (D-1 A): it needs a way past the redirect, such as a core wrapper a kit excludes, in a later minor.
- Telling agents in their pinned texts about D-2's later-task entries: a pinned-source edit, so a backlog entry if the
  night finds it needed.
- Letting a kit mark files under `INSTALL_HOME` as the user's (R10), or merging a local edit into the new copy.
- The 10-minute bound on the second opinion (K-17) stays, as a backstop.

## Milestones

Dates from the campaign's forecast: one stage a night, S9 (the release) the night after S8 merges.

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned on main | 2026-12-23 |
| M2 | S8 merged on main after its review | 2026-12-24 |
