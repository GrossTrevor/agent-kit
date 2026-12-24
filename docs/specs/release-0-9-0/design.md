# release-0-9-0: design

As release-0-8-0's design, with these differences.

## Components
- **No code.** The release adds no key, function or behaviour of its own (R7). Its tasks write three release files,
  tick roadmap rows, and run two tools; the backlog sets come at the check-in after.
- **Where it lands.** S9 is a Hawthorne stage from main after the user merges S8 (the 2026-12-24 check-in), on its ship
  branch (`ship/core-0-9-0-s9-release-0-9-0`, as Moab names it). The release commit is one commit,
  `release: 0.9.0 (VERSION, CHANGELOG, MIGRATION 0.8.3 to 0.9.0)`, as 0.8.0's `d984313`; the roadmap ticks are their
  own commit, `docs(release-0-9-0): tick the roadmap's v0.9.0 rows`.
- **No locked edit.** Unlike release-0-8-0's T1, nothing locked moves: `tests/test-backlog-seed.sh` already reads a
  ticked row's B-id last (release-0-8-0 D-2 A) and doesn't pin targets (B-78), and no test pins VERSION's value.

## CHANGELOG.md
`## 0.9.0 (<date -u +%F>)` above `## 0.8.3 (2026-12-17)`:
- the interface paragraph of R3 (0.8.0's entry is the model);
- one bold lead-in per spec, in campaign order, each naming its spec:
  `**The run overlay's guards (core-0-9-0-overlay)**`, `**The approved overlay copy and per-session checkpoints
  (core-0-9-0-approve)**`, `**Locked test edits a plan pins (core-0-9-0-locked)**`, `**The morning report: run notes,
  wip branches, review units (core-0-9-0-report)**`, `**The metrics report and run estimate (core-0-9-0-metrics)**`,
  `**Action-notify, Stack bullets and spec approval (core-0-9-0-notify)**`, `**The Stop gate follow-ups
  (core-0-9-0-gate)**`, `**The small fixes (core-0-9-0-fixes)**`: each spec's lines in its notes' order;
- the "Tests:" bullet: new files by spec, then the locked and pinned edits with their decisions;
- `**Known limits** (accepted for 0.9.0)`: the eight lists, by spec, then B-124.

The entry may tighten wording but keeps each behaviour (R4) and every bold span verbatim (R5). Spec, plan, decision and
backlog ids stay in, as earlier entries' do. It will be long (0.8.0's ran about 580 lines); that's expected.

## MIGRATION.md
`## 0.8.3 to 0.9.0` exists. T3 puts the sync and reinstall steps first (0.8.0's, with the version changed), keeps every
paragraph already there, adds what each release-notes.md's "MIGRATION text" lists for S9 (report, metrics, notify, gate
and fixes have the most; overlay, approve and locked say most of theirs is in), and ends with the behaviour changes in
brief and the Known limits pointer, in place of "Stage S9 completes this section.":
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.9.0.tar.gz --into <the kit's checkout>/core
```
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
The re-approval paragraph is already there (an overlay written by 0.8.3 is refused at start and resume). T3 reads
`hw_approval_hash` and `git diff f9e8a73 -- lib/hawthorne/overlay.sh templates/` on the release branch to check that
nothing else in the approval changed (the pinned rows, the approved copy), and adds a line if something did.

Several specs' notes say a skill's text changed (the hawthorne skill's checkpoint steps, FB-5's spec approval): the
section says to reinstall so the installed skills match, as it already does for `--per-session`.

## The roadmap
Each of the twelve rows goes from `- [ ]` to `- [x]`, its text and `(B-<n>)` kept, with `: core 0.9.0, <spec>` put just
before ` (B-<n>)`: `- [x] <row text>: core 0.9.0, <spec> (B-<n>)`. No other row is touched.

## The backlog
Every write is `kit-status backlog set`, in the main checkout, at the check-in after S9, never an edit of
`docs/specs/backlog.md`. A night runs the installed 0.8.3, whose overlay has no `kit-status backlog` rule. Before each
`done`, the lead reads that entry's spec notes: an entry a spec closed only in part (one whose notes say "rest to" or
file a follow-up for it) stays open with a note instead (R11).

## The checks
- **R5, bold spans; R7, keys and functions; R12, the vendored copy; R9:** as release-0-8-0's design, with `f9e8a73`
  for `0082910`. R7 also checks kinds (`GUARD_HOOK`) and that `KA_FUNCTIONS` only grew (`kit_review_units`).
- **R10, roadmap:** 12 ticked rows and no open row left under `## v0.9.0`; `tests/test-backlog-seed.sh`.
- **R11, backlog:** `kit-status backlog list --status all --json` with jq: each named entry's status.

## The review (R13)
One reviewer round with the Codex second opinion on the release commit and the ticks, against the eight release-notes
files and `KA_KEYS`. The brief says, from S8's journal: a refused command ends that line of work, with no retry in
another form; the release has no guard change, so the reviewer reads and diffs, and runs only the locked tests named in
R16. A fix round on release text needs no second review (no guard, hook or installer change).

## Authorization
The user owns every outward step: merging S8's and S9's PRs, pushing, tagging, the GitHub release, syncing into kits
and reinstalling. S9's lead and agents write and commit on S9's branch only.

## State machine
None. No states.

## Formal model
None. No concurrency or state: release text, roadmap ticks, backlog sets and two scripted tools.

## Failure modes
| failure | effect |
|---|---|
| S8 isn't merged at prep | `moab prep` refuses; S9 waits a night, or the user chooses `--stack` (the check-in chose merge) |
| a test reads `docs/specs/` and fails in the vendored copy | R12 finds it before release-check; a brief, and the task parks |
| a key or function appears that no spec's notes name | T3 stops with a brief (R7); no release commit |
| a bold span from the release notes is missing | the R5 check fails T3; the entry is fixed before committing |
| a tick names a B-id wrongly, or moves a row | `tests/test-backlog-seed.sh` fails; the tick is fixed |
| the review finds a wrong or missing behaviour | fixed in the release files; anything not the release's goes to the backlog at the check-in (R13) |
| release-check fails | T5 stops with the log's tail; no tarball |
| release-check runs past the night's hours (it runs the whole `tests/run.sh`, over 415 files) | T5 parks; the check-in reruns it in the background |
| a fix lands after the tarball | the journal and the evidence name it; the user rebuilds (`make-release.sh` won't overwrite without `--force`) |

## Security and privacy
The tarball is built from `git archive` of a commit: no `.agent/`, no env files, no `docs/specs/`. The release adds no
code path. The Known limits name the guards' gaps; that's deliberate.

## The user's steps, after the release PR merges
Per kit (not this spec's to run; MIGRATION.md carries them):

---

**Step 1 — Sync 0.9.0 into the kit** (expect: sync-core.sh's summary naming 0.9.0)
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.9.0.tar.gz --into <the kit's checkout>/core
```

---

**Step 2 — Reinstall** (expect: the installer's summary; the first 0.9.0 install says it couldn't check local edits under `INSTALL_HOME`)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

---

**Step 3 — Check health in each enabled repo** (expect: no FAIL)
```bash
kit-info health
```

---
