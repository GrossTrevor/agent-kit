# release-0-6-2: design

As release-0-6-0's design, with these differences.

## Components
- **No code.** The release adds no key, function or behaviour of its own (R7). Its tasks write three release files and
  run two tools.
- **Where it lands (D-1).** Under D-1 A: after the user merges core-0-6-2's PR, a `ship/release-0-6-2` branch from
  `origin/main`, holding one release commit, `release: 0.6.2 (VERSION, CHANGELOG, MIGRATION 0.6.1 to 0.6.2)`, as
  0.6.1's `a653147`. Under B it stacks on `ship/core-0-6-2`'s head instead; under C the commit goes on
  `ship/core-0-6-2`. Nothing else in this design changes with D-1.

## CHANGELOG.md
`## 0.6.2 (<date -u +%F>)` above `## 0.6.1 (2026-12-01)`:
- the paragraph of R3;
- `**Behaviour changes**`: release-notes.md's bullets in its order (K-3 first, then R4 to R8, R11 to R14, R12/G-3,
  G-9, G-4, G-6, G-12, G-7, the heartbeat notes);
- `**Other fixes**`: its four bullets and the AGENTS.md/ADAPTER.md line;
- the "Tests:" bullets: new files, then the locked edits U1 (D-3, D-4, D-6, D-8, D-9, D-10 A, capability-slots D-6 A,
  R21's skill text), U2 (D-11 A) and U3 (D-12 A, D-13 A); every other 0.6.1 test file passes unchanged;
- `**Known limits** (accepted for 0.6.2)`: release-notes.md's list.

release-notes.md is 295 lines; the entry may tighten wording (0.6.1's is 92 lines) but keeps each behaviour (R4) and
every bold span verbatim (R5). The spec, plan and decision ids stay in, as 0.6.1's do; `docs/specs/` isn't in the
tarball, but the repo's history is.

## MIGRATION.md
`## 0.6.1 to 0.6.2`, after `## 0.6.0 to 0.6.1`, holding the lists of R6. The sync step is 0.6.1's with the version
changed:
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.6.2.tar.gz --into <the kit's checkout>/core
```
and the reinstall is the existing step:
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```
The re-approval line (R6) comes from reading `hw_approval_hash` and `git diff a653147 -- lib/hawthorne/overlay.sh
templates/` on the release branch. `hw_approval_hash` covers the overlay file, the scope and the limits. If none of
those changes when a kit syncs, a prepared run stays approved, and the section says so. Otherwise it gives the
`hawthorne overlay` and `hawthorne approve` steps, as 0.6.1's does.

## The checks
- **R5, bold spans:** a scratch script under `.agent/tmp/` takes release-notes.md's two sections and the 0.6.2 entry
  (from its heading to `## 0.6.1`), joins each into one line with runs of whitespace collapsed to one space (some
  spans wrap across lines), extracts each `**…**` span from the notes (38 as of `b62a6ed`), and looks for each in the
  entry with `grep -F`. Every miss is a failure.
- **R7, keys:** `git archive a653147 lib` into a scratch dir. Then, for it and the release tree, source
  `lib/adapter.sh` in a child bash with no adapter and print the sorted `KA_KEYS` names and `KA_FUNCTIONS`. The two
  lists must be equal (99 and 11 as of `b62a6ed`).
- **R10, the vendored copy:** `grep -l 'docs/specs/' tests/*.sh`; `git archive HEAD` into
  `.agent/tmp/vendored-check/` (which leaves `docs/specs/` out through `.gitattributes`); `bash` each listed file
  there, one at a time.
- **R9:** read every added line for kit, person, host and cloud names; `tests/test-clean.sh`.

## Authorization
The user owns every outward step: merging core-0-6-2's PR, pushing the release branch, the PR, tagging, syncing into
kits and reinstalling. Agents write and commit on the release branch only.

## State machine
None. No states.

## Formal model
None. No concurrency or state; a wording change and two scripted tools.

## Failure modes
| failure | effect |
|---|---|
| a locked test reads `docs/specs/` and fails in the vendored copy | R10 finds it before release-check; it becomes a brief, not a failed release |
| `KA_KEYS` or `KA_FUNCTIONS` differ from 0.6.1's | T2 stops with a brief (R7); no release commit |
| a bold span from the release notes is missing | the R5 check fails T2; the entry is fixed before committing |
| release-check fails | T3 stops with the log's tail; no tarball |
| a fix lands after the tarball | the hand-off names it; the user rebuilds (make-release won't overwrite without `--force`) |
| core-0-6-2's PR changes before it merges (D-1 B or C only) | the release branch is rebased and the tarball rebuilt, by the user |

## Security and privacy
The tarball is built from `git archive` of a commit: no `.agent/`, no `.env`, no `docs/specs/`. The release adds no
code path. CHANGELOG's Known limits name the guards' gaps. That's deliberate and as before: the sandbox is the
boundary, not the guards.

## The user's steps, after the release PR merges
Per kit (not this spec's to run; MIGRATION.md carries them):

---

**Step 1 — Sync 0.6.2 into the kit** (expect: sync-core.sh's summary naming 0.6.2)
```bash
bash <the kit's checkout>/core/tools/sync-core.sh <the directory you copied it to>/agent-kit-core-0.6.2.tar.gz --into <the kit's checkout>/core
```

---

**Step 2 — Reinstall, so the guards get `onFailure`** (expect: kit-install.sh finishes without a refusal)
```bash
bash <the kit's checkout>/core/tools/kit-install.sh
```

---

**Step 3 — Check health in each enabled repo** (expect: no WARN about a guard's `onFailure`)
```bash
kit-info health
```

---
