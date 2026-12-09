# core-0-7-0-backlog: release notes

The CHANGELOG lines and MIGRATION text for release-0-7-0 (which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files, the known limits and the user's steps. Built from the requirements (R1 to R34), the
decisions of this spec (`kit-status decision list core-0-7-0-backlog`, D-6 A among them) and the merged `feat(Tn)`
commits of this spec.

## CHANGELOG lines

A minor release addition: a backlog for work found but not done, with its `kit-status backlog` commands, a Filed for
later section in the morning report and the check-in, one CORE-RULES section and new `--check` lines. No new adapter
key.

**New: the backlog and `kit-status backlog`**
- Work found but not done lives in `<specs dir>/backlog.md`, one `### B-<n>: <title>` entry each, with a kind
  (`follow-up`, `idea`, `kit-issue` or `limit`), a size (`S`, `M`, `L` or `?`), a target milestone, a status and a
  source. The file is written only by `kit-status backlog`, never by hand.
- `kit-status backlog add --kind <k> --title <text> (--text <text> | --text-file <f>) [--source <text>] [--target
  <milestone>] [--size S|M|L|?] [--revisit <text>] [--by <who>]` appends the next B-id. A missing `--size` defaults to
  `?`, the "not sized yet" value (D-6 A); an invalid one is refused.
- `kit-status backlog set B-<n> open | specced <slug> | done <where> | merged B-<m> | dropped --reason <text>`, and
  `set B-<n> target <milestone>|none`, change one entry. `dropped` needs a reason, `done` says where.
- `kit-status backlog list [--kind <k>] [--target <m>] [--status open|all|specced|done|merged|dropped] [--json]` and
  `kit-status backlog show B-<n>` read it, from any checkout.
- Writers run in the main checkout only. In a linked worktree `add` and `set` refuse, and say to list the entry in the
  final message so the lead files it. The `bin/kit-status` header lists the verbs, and AGENTS.md's `--help` range
  matches it.

**New: a kit-issue is redacted, and `backlog export`**
- `add --kind kit-issue` runs its title and text through the kit's `IDENTIFIER_PATTERNS` redaction first, because a kit
  issue may leave the repo. If the redaction can't be applied, or the title is empty after it, nothing is written.
- `kit-status backlog export [--kind <k>] [--status open|all|...]` prints scrubbed markdown for a bug report: source
  lines are dropped, and the output is scrubbed with the same patterns. If they can't be applied, nothing is printed
  and it exits 2.

**New: Filed for later**
- The morning report gains `## Filed for later`: the backlog entries above the mark `hawthorne start` recorded as
  `backlog_at_start` in the run file, one line each (`- B-<n> (<kind>): <title>`), then a pointer to
  `kit-status backlog list`. It says "Nothing was filed for later." when there are none, and "Not recorded for this
  run." for a run with no mark (including one started before this release). It never fails the report.
- `moab checkin` prints the same section for the last finished stage's night, from that stage's run file, and stays
  quiet on any failure.

**New: CORE-RULES' Backlog section**
- `rules/CORE-RULES.md` gains `## Backlog`: anything found but not done goes in the backlog, not in a decision brief
  (a brief is only for a choice someone must make now); worktree agents list entries in their final message and the
  lead files them; run leads may add, and adding never changes an approved spec or plan; a wrong kit tool, guard or
  hook is filed as a `kit-issue`, worked around legitimately, and never patched in the installed kit or the vendored
  core.

**Changed: `kit-status --check`**
- `--check` (with no slug) reads the backlog and prints one MISMATCH line per problem: a duplicate id, an id out of
  order, a missing kind or status line, an unknown kind or status, and a `merged into B-<m>` whose target isn't in the
  file. A file that can't be read is one MISMATCH line. With no backlog file, nothing is printed.

**New: the seed**
- `docs/specs/backlog.md` is seeded with B-1 to B-59 from `seed.tsv`: the 1.0 roadmap rows (each with its
  target and size) and the follow-ups and ideas this spec, the overstreet spec and the campaign left (39 follow-ups and 20 ideas). `tests/test-backlog-seed.sh`
  checks each seeded entry against the roadmap.

## MIGRATION text

For MIGRATION.md's "0.6.2 to 0.7.0" section.

No adapter key was added, so there is no key row and nothing to edit in a kit's `adapter.conf`. The backlog file is
created by the first `kit-status backlog add` in the kit's main checkout; a kit with no backlog file sees no change
from `kit-status --check`. A Hawthorne run started before this release has no mark, so its report says "Not recorded
for this run." under Filed for later. Sync the release as usual; nothing else to run.

## Test files

New, all mode 100755, shellcheck clean, with no twelve-digit run, none needing git history:
- `tests/test-backlog-seed.sh`
- `tests/test-core-rules-backlog.sh`
- `tests/test-hawthorne-report-backlog.sh`
- `tests/test-moab-checkin-backlog.sh`
- `tests/test-status-backlog-check.sh`
- `tests/test-status-backlog-export.sh`
- `tests/test-status-backlog-props.sh`
- `tests/test-status-backlog-r2-fixes.sh`
- `tests/test-status-backlog-r3-fixes.sh`
- `tests/test-status-backlog-review-fixes.sh`
- `tests/test-status-backlog.sh`

## The user's steps

None. The backlog is read with `kit-status backlog list`, and the lead files new entries.

## Known limits

- R34's filings aren't enforced: that S3's own review files an unfixed confirmed finding, or a dropped out-of-scope
  candidate, with `kit-status backlog add` instead of a decision brief is a rule for the lead, not something a script
  checks.
- A run lead can't yet file entries without a permission prompt: the overlay allow rule for `kit-status backlog add`
  is itself a backlog entry (B-58), not shipped here.
- A later roadmap row needs its own backlog entry. `tests/test-backlog-seed.sh` enforces it, so adding a row without
  one fails that test.
- `tests/test-backlog-seed.sh` pins each seeded entry's target and size against the roadmap. `kit-status backlog set
  B-<n> target` on a seeded entry, or moving a roadmap row, needs a matching change on the other side, or that test
  fails (B-63).
- `--check` gives one line per problem except in one hand-edited shape: an entry with an empty kind and a missing or
  empty status line gives only "no kind line", and "no status line" shows on the next `--check` (review-r3 R3-2,
  D-8 B, B-67, for v0.8.0). `backlog add` never writes such an entry.
