# roadmap-1-0: every open item, in release order, from 0.6.1 to 1.0.0

Written 2026-11-30, the day 0.6.0 shipped. A tracker, not a feature: kit-status tracks it like any spec, so `kit-status
roadmap-1-0` shows what's left per release, the critical path and a forecast. Each row in plan.md's Task index still
becomes its own spec (`/spec <slug>`) or a task in a release spec when work starts; this spec only orders them.

## Sources

Everything still open on 2026-11-30, read against main at `b9fd5b9` (0.6.0). Three read-only audits checked each item
against the code; items they found done are ticked in tasks.md, with where they landed.
- `~/kits/core-0.4.0-plan.md`: tier 2 (C-20..C-40) and tier 3 (C-41..C-47). Campaign core-0-4-0 shipped tier 1, C-20
  and C-22, and scoped out the rest (`docs/specs/core-0-4-0/campaign.md`, Scope limits). Left: C-21, C-23, C-24, C-26
  to C-28, C-31 to C-47. C-35 and C-36 are partly there (visibility only).
- The 0.4.0 to 0.6.0 follow-ups and known limits: `docs/proposals/core-0-4-0-followups.md` (three bugs, plus
  core-enable-personal D-5 A and D-6 A), `docs/proposals/capability-slots-followups.md` (five items), CHANGELOG.md's
  Known limits blocks, ADAPTER.md's "Known gaps", and repo D-1 A (`- Stack:` bullets, decided, not built).
- `~/kits/INBOX.md` (14 items, triage 2026-11-13) and `~/kits/INBOX-2.md` (13 items and seven "found along the way"
  bugs, triage 2026-11-29). Both files now carry a status line per item that points here.

## Ids

kit-status reads a task id from a tasks.md box only in the form letters, an optional dash, then digits and dots, so
every id here has that shape:
- `C-nn`: the 0.4.0 plan's own id, unchanged.
- `K-n`: a follow-up or known limit that's a fix (0.6.1). `G-n`: a known limit that hardens a guard, or a limit that
  needs your locked-test edit (0.6.2).
- `IA-n` (INBOX.md item n) and `IB-n` (INBOX-2.md item n). A part the triage split gets a dot: `IA-11.1` is 11a.
- `FB-n`: an INBOX-2 "found along the way" bug.
- `RD-n`: a repo decision D-n (`docs/specs/decisions.md`) that became work. A part split across releases gets a dot.
  `K-4.1` is a leftover of K-4.
- `O-n`: 1.0's open-source work. `H-n`: housekeeping that's yours. `REL-x.y.z`: cutting that release.

## Requirements

- **R1.** Every open item from the sources is a row in plan.md's Task index, or merged into one, with the merge named in
  its goal. An item the audits found done is a ticked box in tasks.md, under milestone `shipped`.
- **R2.** A **patch** release (0.6.x) only fixes or tightens and adds no adapter key, as 0.3.1 did. A **minor** release
  (0.7.0 to 0.11.0) adds keys, verbs and skills. Every new key's default keeps the previous release's behaviour, and a
  renamed command has a row in MIGRATION.md's "Renamed commands".
- **R3.** Releases go in this order: what 0.6.0 left behind (0.6.1, 0.6.2), then what makes daily work safe and
  trackable (0.7.0), then what the work kit still needs from the 0.4.0 plan's tier 2 (0.7.0 to 0.9.0), then the
  agent-quality work (0.10.0), then open source under the official name (1.0.0).
- **R4.** Within a release, rows that touch a guard, a hook or the installer are marked "+1 review" (AGENTS.md), and the
  release's plan budgets that round.
- **R5.** 1.0.0 ships the kit's official name (D-1 in this spec's decisions.md, once filed), a LICENSE, CI and a frozen
  adapter contract, and every accepted known limit is either fixed or listed in SECURITY.md.
- **R6.** Items that wait on something outside the kit (a herdr-core release, a work repo to try Kiro on, a personal
  project's first campaign) sit under milestone `v1.x` with no target date, and their trigger is in the goal. Moving one
  into a dated release is a re-plan (D-2).
- **R7.** As an item lands, the lead ticks its box in tasks.md and notes where it landed (the spec, the commit or the
  CHANGELOG version), in the same commit or the release's. It doesn't use `kit-status set roadmap-1-0 task <id> done`:
  the work's commits are named after its own spec's task ids, not this spec's, so `--check` would call that a MISMATCH.
  A ticked box is "done outside the pipeline", a note. You mark each release: `kit-status mark roadmap-1-0 milestone
  v0.6.1`. Once IB-12 (the backlog) ships, IB-12.1 moves the rows that
  are still open into it, and this spec closes with 1.0.0.

## Milestones

| id | milestone | target |
|---|---|---|
| shipped | Done before this roadmap: in 0.3.0 to 0.6.0 | none |
| v0.6.1 | 0.6.0's follow-ups and the run-safety fixes: fixes only | 2026-12-02 |
| v0.6.2 | Known limits: guard hardening and the locked-test fixes: fixes only | 2026-12-05 |
| v0.7.0 | Start work safely and track what's left: overstreet, tidy, backlog, kit-status tier 2 | 2026-12-09 |
| v0.8.0 | Verify and review: any reviewer, structured output, scanners, lean code | 2026-12-14 |
| v0.8.1 | Campaign tooling fixes before v0.9.0: fixes only | 2026-12-16 |
| v0.8.2 | Merged stages, review verdicts and the change report's paths: fixes only | 2026-12-16 |
| v0.8.3 | The two Stop gate holes: fixes only | 2026-12-17 |
| v0.9.0 | Runs: Hawthorne tier 2, metrics and estimates, notifications | 2026-12-29 |
| v0.9.1 | The `EXTRA_FAST_CMD` guard holes, and release-check in the sandbox: fixes only | 2026-12-27 |
| v0.10.0 | Agents: context diet, agent briefs, second opinions, ideation; mode entry and heads-up | 2027-01-08 |
| v0.11.0 | The Codex host adapter and plugin packages | none |
| v1.0.0 | Open source under the official name | 2027-01-21 |
| v1.x | After 1.0, when each item's trigger fires | none |

The targets are estimates, not commitments. 0.4.0 to 0.6.0 averaged one release about every 1.5 days, with each stage's
review leftovers needing a day run of their own. Each release here is 15 to 23 points (S=1, M=2, L=4), about one night
plus a fix round. The 1.0 date also allows for steps paced by you (the name, its trademark check, the license). Check
`kit-status roadmap-1-0` for the computed forecast once it's synced.
