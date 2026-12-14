# release-0-8-0: design

As release-0-7-0's design, with these differences.

## Components
- **No code.** The release adds no key, function or behaviour of its own (R7). Its tasks write three release files,
  tick roadmap rows, set backlog entries, and run two tools.
- **Where it lands.** S7 is a Hawthorne stage from main after the user merges S6 (campaign D-9 A), on its ship branch
  (`ship/core-0-8-0-s7-release-0-8-0`, as Moab names it). The release commit is one commit,
  `release: 0.8.0 (VERSION, CHANGELOG, MIGRATION 0.7.0 to 0.8.0)`, as 0.7.0's `98d817d`; the roadmap ticks are their
  own commit, `docs(release-0-8-0): tick the roadmap's v0.8.0 rows`.
- **The locked edit (T1, B-78).** By the user on main at S7's check-in, before prep, from
  `.agent/actions/15-s7-b78-locked.sh` (patch `.agent/actions/15-s7/b78-locked.patch`): `tests/test-backlog-seed.sh`
  check 2 compares kind, size, source and title but not target, and check 4 drops its two target pins (50 checks become
  48). Checked on scratch copies of main: 48/48 as main is, and 48/48 with B-51 at v0.9.0 and B-52 at v0.10.0; the
  unedited test fails check 2 on the retargeted copy. Then the lead runs `kit-status backlog set B-51 target v0.9.0`,
  `B-52 target v0.10.0` and `B-78 done "core 0.8.0, release-0-8-0 T1"` on main (R11).

## CHANGELOG.md
`## 0.8.0 (<date -u +%F>)` above `## 0.7.0 (2026-12-09)`:
- the interface paragraph of R3 (0.7.0's entry is the model);
- `**agent-verify and the guard keys (core-0-8-0-verify)**`, `**The installer (core-0-8-0-install)**`,
  `**The lint ratchet (core-0-8-0-ratchet)**`, `**Any reviewer, one output schema (core-0-8-0-review)**`,
  `**Lean code and the task-size note (core-0-8-0-lean)**`, `**The EXTRA_FAST_CMD guard's structural rule
  (core-0-8-0-guard)**`: each spec's lines in its notes' order;
- the "Tests:" bullet: new files by spec, then the locked and pinned edits with their decisions;
- `**Known limits** (accepted for 0.8.0)`: the six lists, by spec.

The entry may tighten wording but keeps each behaviour (R4) and every bold span verbatim (R5). Spec, plan and decision
ids stay in, as earlier entries' do.

## MIGRATION.md
`## 0.7.0 to 0.8.0`, after `## 0.6.2 to 0.7.0`, holding R6's lists. The sync and reinstall steps are 0.7.0's with the
version changed:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.8.0.tar.gz --into <the kit's checkout>/core
```
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
The re-approval line comes from `hw_approval_hash` and `git diff 0082910 -- lib/hawthorne/overlay.sh templates/` on the
release branch, as in 0.7.0's design.

## The roadmap
Each of the fourteen rows goes from `- [ ]` to `- [x]`, its text and `(B-<n>)` kept, with `: core 0.8.0, <spec>` put
just before ` (B-<n>)`, which stays last because the locked seed test reads a row's B-id only there (D-2 A):
`- [x] <row text>: core 0.8.0, <spec> (B-<n>)`. No other row is touched.

## The backlog
Every write is `kit-status backlog set`, in the main checkout, never an edit of `docs/specs/backlog.md`. A Hawthorne
run's overlay allows `kit-status set|sync|init` and the decision verbs, not `backlog` (`lib/hawthorne/overlay.sh:136-141`;
journal, S4's quirk), so S7's night can't write the backlog; R12's sets are made at the check-in after S7 (D-1 A).

## The checks
- **R5, bold spans; R7, keys; R13, the vendored copy; R9:** as release-0-7-0's design, with `0082910` for `b104cd2`.
  The vendored copy is `git archive HEAD` (which leaves `docs/specs/` out), with every file that names `docs/specs/`
  run there one at a time.
- **R10, roadmap:** `grep -c` the ticked v0.8.0 rows (14 expected) and no open row left under `## v0.8.0`;
  `tests/test-backlog-seed.sh`.
- **R11, R12, backlog:** `kit-status backlog list --status all --json` with jq: each named entry's status and target.

## Authorization
The user owns every outward step: merging S6's and S7's PRs, pushing, tagging, syncing into kits and reinstalling, and
T1's locked edit. S7's lead and agents write and commit on S7's branch only.

## State machine
None. No states.

## Formal model
None. No concurrency or state: release text, roadmap ticks, backlog sets and two scripted tools.

## Failure modes
| failure | effect |
|---|---|
| a test reads `docs/specs/` and fails in the vendored copy | R13 finds it before release-check; a brief, and the task parks |
| a key or function appears outside its spec's MIGRATION rows | T3 stops with a brief (R7); no release commit |
| a bold span from the release notes is missing | the R5 check fails T3; the entry is fixed before committing |
| T1 isn't on main at prep | B-51 and B-52 can't move; S7's prep waits, or the release ships them at v0.8.0 with a note |
| a tick names a B-id wrongly, or moves a row | `tests/test-backlog-seed.sh` fails; the tick is fixed |
| the review finds a wrong or missing behaviour | fixed in the release files; anything not the release's goes to the backlog at the check-in (R14) |
| release-check fails | T5 stops with the log's tail; no tarball |
| a fix lands after the tarball | the journal and the evidence name it; the user rebuilds (`make-release.sh` won't overwrite without `--force`) |

## Security and privacy
The tarball is built from `git archive` of a commit: no `.agent/`, no env files, no `docs/specs/`. The release adds no
code path. The Known limits name the guards' gaps, the guard's accepted false refusals among them; that's deliberate.

## The user's steps, after the release PR merges
Per kit (not this spec's to run; MIGRATION.md carries them):

---

**Step 1 — Sync 0.8.0 into the kit** (expect: sync-core.sh's summary naming 0.8.0)
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.8.0.tar.gz --into <the kit's checkout>/core
```

---

**Step 2 — Reinstall** (expect: the installer's summary)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

---

**Step 3 — Check health in each enabled repo** (expect: no FAIL)
```bash
kit-info health
```

---
