# release-0-7-0: design

As release-0-6-2's design, with these differences.

## Components
- **No code.** The release adds no key, function or behaviour of its own (R7). Its tasks write three release files,
  tick roadmap rows, and run two tools.
- **Where it lands.** S4 is a Hawthorne stage from main after the user merges S3 (campaign D-2 A), on its ship branch
  (`ship/core-0-7-0-s4-release-0-7-0`, as Moab names it). The release commit is one commit,
  `release: 0.7.0 (VERSION, CHANGELOG, MIGRATION 0.6.2 to 0.7.0)`, as 0.6.2's `b104cd2`; the roadmap ticks are their
  own commit, `docs(release-0-7-0): tick the roadmap's v0.7.0 rows`, so a review fix to one doesn't touch the other.

## CHANGELOG.md
`## 0.7.0 (<date -u +%F>)` above `## 0.6.2 (2026-12-06)`:
- the interface paragraph of R3 (0.6.0's entry is the model for a minor release's);
- `**kit-status and kit-info (core-0-7-0-status)**`: status's CHANGELOG lines, its six behaviour changes first, as
  its notes order them;
- `**Tidy (core-0-7-0-tidy)**`, `**/overstreet (core-0-7-0-overstreet)**`, `**The backlog (core-0-7-0-backlog)**`:
  each spec's lines in its notes' order;
- the "Tests:" bullet: new files by spec, then the locked edits with their decisions;
- `**Known limits** (accepted for 0.7.0)`: the four lists, by spec.

The notes add up to about 460 lines, most of it outside "CHANGELOG lines"; the entry may tighten wording (0.6.2's is
about 290 lines) but keeps each behaviour (R4) and every bold span verbatim (R5). Spec, plan and decision ids stay in,
as earlier entries' do.

## MIGRATION.md
`## 0.6.2 to 0.7.0`, after `## 0.6.1 to 0.6.2`, holding R6's lists. The sync and reinstall steps are 0.6.2's with
the version changed:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.7.0.tar.gz --into <the kit's checkout>/core
```
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
The re-approval line comes from `hw_approval_hash` (the overlay file, the scope and the limits) and
`git diff b104cd2 -- lib/hawthorne/overlay.sh templates/` on the release branch: if neither changes what a prepared
run hashes, it stays approved, and the section says so. Otherwise it gives the `hawthorne overlay` and
`hawthorne approve` steps, as 0.6.1's section does.

## The roadmap
Each covered row goes from `- [ ]` to `- [x]`, its text kept, with `: core 0.7.0, <spec>` added at the end, as the
ticked rows at the top of `docs/specs/roadmap-1-0/tasks.md` read (`: core 0.3.0, <where>`). IB-12's adds
`; /triage is B-52 (D-5 B)`. FB-6 and IA-3 aren't touched (R11).

## The checks
- **R5, bold spans:** a scratch script under `.agent/tmp/` takes each release-notes.md's "CHANGELOG lines" and
  "Known limits" sections and the 0.7.0 entry (from its heading to `## 0.6.2`), joins each into one line with runs of
  white space collapsed to one space (spans wrap), extracts each `**…**` span from the notes and looks for it in the
  entry with `grep -F`. Every miss is a failure.
- **R7, keys:** `git archive b104cd2 lib` into a scratch dir. For it and the release tree, source `lib/adapter.sh` in a
  child bash with no adapter and print `KA_KEYS`' entries (`NAME|type|default|description`, an indexed array) and
  `KA_FUNCTIONS`, sorted. Names new since `b104cd2`, and names whose default differs, must each appear in the new
  MIGRATION section; `KA_FUNCTIONS` must be equal. As of 2026-12-09: 99 keys then, 102 now, 11 functions both.
- **R10, R11, roadmap:** `grep -c` the ticked v0.7.0 rows (16 expected: IB-7, IB-5, IB-12, IB-12.1, C-26, C-35 to
  C-38, C-45 to C-47, RD-4, RD-6, RD-7.2, REL-0.7.0), FB-6 and IA-3 still open; `tests/test-backlog-seed.sh`.
- **R12, the vendored copy:** `grep -l 'docs/specs/' tests/*.sh`; `git archive HEAD` into `.agent/tmp/vendored-check/`
  (which leaves `docs/specs/` out); `bash` each listed file there, one at a time.
- **R9:** read every added line for kit, person, host and cloud names; `tests/test-clean.sh`.

## Authorization
The user owns every outward step: merging S3's and S4's PRs, pushing, tagging, syncing into kits and reinstalling.
S4's lead and agents write and commit on S4's branch only.

## State machine
None. No states.

## Formal model
None. No concurrency or state: release text, roadmap ticks and two scripted tools.

## Failure modes
| failure | effect |
|---|---|
| a locked test reads `docs/specs/` and fails in the vendored copy | R12 finds it before release-check; it becomes a brief, and the task parks |
| a key or function appears outside its spec's MIGRATION rows | T2 stops with a brief (R7); no release commit |
| a bold span from the release notes is missing | the R5 check fails T2; the entry is fixed before committing |
| a tick names a B-id on an open row, or moves a row | `tests/test-backlog-seed.sh` fails; the tick is fixed |
| the review finds a wrong or missing behaviour | fixed in the release files; anything not the release's goes to the backlog (R13) |
| release-check fails | T4 stops with the log's tail; no tarball |
| a fix lands after the tarball | the journal and the evidence name it; the user rebuilds (`make-release.sh` won't overwrite without `--force`) |

## Security and privacy
The tarball is built from `git archive` of a commit: no `.agent/`, no `.env`, no `docs/specs/`. The release adds no
code path. The Known limits name the guards' and the scrubber's gaps; that's deliberate and as before.

## The user's steps, after the release PR merges
Per kit (not this spec's to run; MIGRATION.md carries them):

---

**Step 1 — Sync 0.7.0 into the kit** (expect: sync-core.sh's summary naming 0.7.0)
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.7.0.tar.gz --into <the kit's checkout>/core
```

---

**Step 2 — Reinstall, so `/overstreet` is placed and the old `/ship` skill pruned** (expect: the installer's summary, with `skills/overstreet/SKILL.md` placed)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

---

**Step 3 — Check health in each enabled repo** (expect: no FAIL, and no WARN about `SKILL_SHIP`)
```bash
kit-info health
```

---
