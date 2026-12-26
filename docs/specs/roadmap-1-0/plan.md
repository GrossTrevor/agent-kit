# roadmap-1-0: plan

The release order for every open item (requirements.md, Sources). Each release below says why it comes where it does.
Each item's detail stays in its source: the 0.4.0 plan's C-n entry, the INBOX triage section, the follow-ups file, or
the CHANGELOG known-limits line named in the row. "+1 review" marks a row that touches a guard, a hook or the
installer (AGENTS.md).

## Needs attention

1. **Two safety gaps are live today, before any release** (INBOX-2, found along the way):
   - **`/ship` runs Claude Code's built-in, which commits, pushes and opens a PR.** Since Claude Code 2.1.332, the
     built-in `ship` skill takes precedence in interactive sessions, and kit-status still tells you to type `/ship
     <slug>`. Stopgap, yours: set `SKILL_SHIP=overstreet` in the web kit's `lib/kit/adapter.conf` and in the work
     kit's adapter, then reinstall. IB-7 makes it the core default in 0.7.0.
   - **An unattended Hawthorne lead accepts messages from your other sessions.** FB-1 closes it in 0.6.1.
2. **The status files are behind reality.** `kit-status --check` shows 26 mismatches, nearly all merged specs nobody
   marked: core-config-trust and core-stamp-trust still read "tasks in progress", and six more read "verified". H-1 is
   the fix, yours (the action script in this branch's hand-off).
3. **Two rows need your edit of locked tests first:** K-5 (12 assertions in `tests/test-kit-health-precommit.sh`,
   core-enable-personal D-6 A) and G-12 (9 cases in `tests/test-slots.sh` and `tests/test-slots-kit-info.sh`,
   capability-slots D-6 A). Make each at the check-in before the night that needs it.
4. **One row narrows a guard:** G-9 (the env-file rule's heredoc false positives). It gets a decision brief when its
   spec starts. Narrowing a guard is the core owner's call.

## Open questions

Briefs for this spec's decisions.md, written to `docs/proposals/roadmap-1-0-D-name.md` and
`docs/proposals/roadmap-1-0-D-later.md` because a worktree can't write the log. The hand-off's action script files
them.
- **D-1: the official name** (blocks O-1, so 1.0 only). Recommendation: Slickrock, after a trademark check.
- **D-2: where the trigger-bound items go** (IA-4, IA-11.3, IB-3, IA-1.1). Recommendation: `v1.x`, after 1.0.
Every other open decision belongs to one item's spec and is asked when that spec starts (INBOX-2's per-item lists).
None blocks 0.6.1.

## Releases

### 0.6.1: 0.6.0's follow-ups, and the run-safety fixes (patch)

The bugs 0.6.0's campaign found and filed for 0.6.1, the enable decisions you made at the close, and the four run bugs
INBOX-2 found that cost real retries or could cost safety. No new keys. K-3 and FB-1 touch the run guard and
launcher: +1 review each. One night.

### 0.6.2: known limits: guard hardening and the locked-test fixes (patch)

The known limits 0.4.0 to 0.6.0 accepted "for 0.4.1" or "for a later release". Nearly every row touches a guard: +1
review each, so this is its own release, not mixed with features. Doing it before the features means the features
build on guards with no known holes. G-12 needs your locked-test edit first. One night and a fix round.
Added 2026-12-01: K-3 (moved from 0.6.1, core-0-6-1 D-6 B), K-4.1 (0.6.1's known limit), and the notifier fixes RD-5
and RD-7.1 (repo D-5 A, D-7 A, D-8 A). Spec: `docs/specs/core-0-6-2/`.

### 0.7.0: start work safely, and track what's left (minor)

- IB-7 first: the `/ship` clash is live, and it's mechanical.
- IB-12 (the backlog, with INBOX-2 9's kit-issue kind) gives every follow-up list, including this roadmap, one
  home, and turns review follow-ups into backlog entries instead of decision briefs.
- IB-5 (tidy and background hygiene) is cheap, and removes the clutter of stale worktrees and sessions.
- The kit-status rows of the 0.4.0 plan's tiers 2 and 3 (C-26, C-35 to C-38, C-45 to C-47) sit in the same files as
  the backlog.

Spec for the kit-status rows and RD-4, RD-6 and RD-7.2 (repo D-9 A): `docs/specs/core-0-7-0-status/`. The release
runs as Moab campaign core-0-7-0 (`docs/specs/core-0-7-0/campaign.md`): four nights, with FB-6 and IA-3 by hand.

### 0.8.0: verify and review: any reviewer, structured output (minor)

The agent-verify and reviewer rows of tier 2 (C-21, C-23, C-24, C-27, C-40), what the work kit still carries copies of.
IA-6.1 (structured output) and IA-11.1 (reviewer dispatch) ship together, as INBOX.md's triage said: one output schema
for every reviewer, and Codex becomes optional. That's also 1.0's "Codex optional" step. Lean code (IA-8) and the lint
ratchet (IA-5.1) are review rules, so they land here too. C-28 and C-42 touch the installer: +1 review each.

### 0.8.1: campaign tooling fixes (patch)

Six kit-issues and follow-ups core-0-8-0's campaign filed (B-85, B-107, B-123, B-108, B-116, B-95), fixed before
v0.9.0's campaign leans on the same tooling (D-8 A). No new keys and no default changes; one new flag, `moab checkin
--why-file` (repo D-10 A). K-16 touches the Stop hook: +1 review. K-14 and K-17 move 8 locked render sums: your edit
first. The guard holes B-112, B-119, B-120 and B-121 stayed for 0.9.0 (D-8 A); core-0-9-0 D-2 B has since moved them
to 0.9.1. Spec: `docs/specs/core-0-8-1/`.

### 0.8.2: merged stages, review verdicts and the change report's paths (patch)

Four kit-issues from the work-kit triage (B-132 to B-135), fixed before v0.9.0's campaign (D-10 A). No new keys,
commands or flags, and no default changes. K-21 changes code the Stop hook runs: +1 review for a fix round. K-20's skill
text moves 4 locked render sums: your edit. Spec: `docs/specs/core-0-8-2/`.

### 0.8.3: the two Stop gate holes (patch)

Two kit-issues that core-0-8-2 filed (B-141, B-142), fixed before v0.9.0's nights run under the Stop gate (core-0-8-3
D-1 A). No new keys, commands or flags, and no default changes. Gate code: +1 review for a fix round. Spec:
`docs/specs/core-0-8-3/`.

### 0.9.0: runs: Hawthorne tier 2, estimates, notifications (minor)

The Hawthorne rows of tier 2 (C-31 to C-34, C-39, C-44); four of them are guards (+1 review). Then the INBOX cluster
on how you start and watch work:
- the metrics report (IA-7), then the run estimate (IB-10), which shares its readers;
- repo D-1 A's `Stack:` bullets (K-11) and spec approval as yours (FB-5), which mode entry will build on;
- action-notify (IA-14).

Mode entry (IB-8) and heads-up (IB-2) moved to 0.10.0 (core-0-9-0 D-1 A). The release also takes backlog entries
(core-0-9-0 D-2 B, D-3 A): B-136 to B-139 with B-50, B-51 and B-124; the Stop gate follow-ups B-159 and B-161 to
B-163 with B-145 and B-146; and B-57, B-58, B-67, B-71, B-73 and B-74. Campaign `docs/specs/core-0-9-0/campaign.md`:
nine one-night stages from 2026-12-18, target 2026-12-29 (core-0-9-0 D-4 B).

### 0.9.1: the guard holes (patch)

The holes in the `EXTRA_FAST_CMD` guard: B-112, B-119, B-120 and B-121 (core-0-9-0 D-2 B). B-115 closes without its
structural rule: the fixes don't need the past-depth code, which stays as it is (core-0-9-1 D-1 A). Also B-274, so
release-check can pass in the sandbox. B-272's two pushes moved to v0.10.0, as they need new notification kinds
(core-0-9-1 D-2 A). No new keys, commands or flags, and no default changes. Guard change: +1 review for every fix round.
Two nights, target 2026-12-27 (core-0-9-1 D-3 A). Spec: `docs/specs/core-0-9-1/`.

### 0.10.0: agents: context, briefs, second opinions, mode entry (minor)

Agent quality, measured. Context diet (IA-2) needs IA-7's baseline. Agent briefs (IB-13) reuse its eval harness. The
decision second opinion (IB-1) needs IB-13, IA-6.1 and IA-11.1. Ideation (IB-11) needs the backlog as its sink. Mode entry
(IB-8, with IB-4 as its phase 1) and heads-up (IB-2), which needs mode entry's owner record, moved here from 0.9.0
(core-0-9-0 D-1 A); where they sit in 0.10.0 is settled when it's planned.

### 0.11.0: the Codex host (minor)

The Codex host adapter (IA-11.2), which also produces the plugin packages (IA-6.2) that 1.0's install step uses. It moved
here from 0.10.0 (core-0-10-0 D-1 A), so it ports the text and hooks 0.10.0 changes once, after they settle. Its
REL row and target date are added when it is planned.

### 1.0.0: open source, under the official name (major)

The name (D-1) and the rename; the layout and history decisions; LICENSE, SECURITY.md, CONTRIBUTING.md, a quickstart;
CI; the personal-content scrub; one-command install; a security pass over every accepted known limit; the adapter
contract frozen. The rename lands in 1.0 so that 1.0's contract carries the final names, with the old ones kept for a
compatibility period.

### 1.x: when each trigger fires

Items that wait on something outside the kit. D-2 decides whether any of them should hold 1.0 instead.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| IA-1 | S | - | shipped | Stop hook waits for background subagents (INBOX.md 1): core 0.3.0, `hooks/kit-require-verify.sh:44-50` |
| IA-12 | L | - | shipped | Core-workflow extraction and capability slots (INBOX.md 12): core 0.3.0 |
| IA-13 | S | - | shipped | Copy-ready steps for the user (INBOX.md 13): core 0.3.0, `lib/steps.sh`, CORE-RULES "Copy-ready steps" |
| H-1 | S | - | v0.6.1 | Yours: mark the eight merged specs merged and the finished specs closed, so `kit-status --check` shows only real mismatches |
| K-1 | S | - | v0.6.1 | `hw_plan_verifies` takes a task id from its `### Tn` heading only (followups 1); delete the AGENTS.md lesson |
| K-2 | S | - | v0.6.1 | `kit-info render` stacks `{{?A}}{{!B}}` prefixes, default renders byte-identical; un-gate ship's three in-place lines (followups 2) |
| K-4 | S | - | v0.6.1 | Enable: a guarded companion line for a global or system hooks path (core-enable-personal D-5 A, S7B-9) |
| K-5 | S | K-4 | v0.6.1 | Health FAILs on a missing or stale companion (core-enable-personal D-6 A and D-4 A, S7B-5); your edit of 12 locked assertions first |
| K-6 | S | - | v0.6.1 | Fold: `hw_repo_dirty` and `hw_tree_dirty` read newline-named files (core-hawthorne-fold D-6 A) |
| K-7 | S | - | v0.6.1 | Enable warns when `hookspath` shadows an existing `.git/hooks/pre-commit` (0.6.0 known limit) |
| K-8 | M | K-4 | v0.6.1 | Enable and health: R2-1 to R2-6 and S7B-4 (per-worktree hooksPath, newline paths, races, staging message, the holds-the-line parse) |
| K-9 | S | - | v0.6.1 | Kit verify modes Q1 to Q3: a tab in a reserved name or an audit row, anchored VALUE_RULES under grep.column, `--help` listing unreachable modes |
| K-10 | S | - | v0.6.1 | Workspaces: `av_values_init` reads each repo's vendored list; CHECK_WORKSPACE_REPOS path-prefix false touch |
| FB-1 | S | - | v0.6.1 | A run's overlay refuses cross-session messages to the lead, and the overlay lint refuses one that allows them (INBOX-2 2's quick fix); +1 review |
| FB-2 | S | - | v0.6.1 | A ship branch cut mid-run starts from the run's `base_sha`, not the base by name (`skills/hawthorne/SKILL.md:112-114`) |
| FB-3 | S | - | v0.6.1 | Hawthorne init keeps a task that is done but not merged instead of dropping it (`lib/hawthorne/run.sh`, init) |
| FB-4 | S | - | v0.6.1 | Implementer and test-writer run one git command per call, never `git add && git commit` (core-workflow-s4a item 4: 10 gate denials) |
| REL-0.6.1 | S | K-1,K-2,K-5,K-6,K-7,K-8,K-9,K-10,FB-1,FB-2,FB-3,FB-4 | v0.6.1 | VERSION 0.6.1, CHANGELOG, MIGRATION, release-check, tarball |
| G-1 | M | - | v0.6.2 | Raw-rebase refusal covers the `HW_GIT` spellings and wrappers (0.6.0 known limit); +1 review |
| G-2 | M | - | v0.6.2 | Record-hook rule: the 16 wrapper spellings, multi-line `$(`, `case`, empty expansion; `HW_C` before a push; the ancestor rule beyond `rm` (ADAPTER.md Known gaps); +1 review |
| G-3 | S | - | v0.6.2 | The bash guard's length cap counts bytes, not characters (core-stamp-trust review s2d r2); +1 review |
| G-4 | S | - | v0.6.2 | The installer writes `onFailure: "block"` on guard hook entries (ADAPTER.md Known gaps); +1 review |
| G-5 | M | - | v0.6.2 | Every `user` verify mode joins a run's forbidden list and the shell guard (0.4.0 D-5 B); +1 review |
| G-6 | M | - | v0.6.2 | VENDORED_PATHS and IDENTIFIER_PATTERNS stop reaching steps; EXTRA_FAST_CMD can't set guard keys (0.4.0 known limits); +1 review |
| G-7 | M | - | v0.6.2 | `kit_config_file` probe: an exported or kit-set `KA__OK` and the residual D2, D4, D5 shapes (0.4.0 known limits); +1 review |
| G-8 | S | - | v0.6.2 | Guards refuse `systemd-run`, `at` and `crontab` wrapping the user's Hawthorne and Moab commands (INBOX-2, found along the way); +1 review |
| G-9 | S | - | v0.6.2 | The env-file rule stops refusing heredoc text that only names the file type (40 of 76 blocks); narrows a guard: brief first, +1 review |
| G-10 | M | - | v0.6.2 | Decide floor: deferral and confidence parsing, `[ask:]` lookalikes, the session line and /decide route `[ask:]`, USER_LABEL locale, 100 KB speed (0.5.0 known limits) |
| G-11 | S | - | v0.6.2 | Pipeline places: glob characters in SPECS_DIR, link chains, newlines, SPECS_DIR as a file (0.5.0 known limits) |
| G-12 | S | - | v0.6.2 | Capability slots D-6 A: the four adapter-only keys stop reading env and repo config; your edit of 9 locked cases first |
| G-13 | M | - | v0.6.2 | Capability slots follow-ups 2 to 5: a repro each (unquoted FILES globs, a bracket class matching `/`, script-only frameworks, mobile depth); fix what reproduces |
| K-3 | M | - | v0.6.2 | Run guard: `hw_touches_base` only in the run's own repos; `-n` inside a quoted message isn't the hook-skip flag; cases on both sides, +1 review (followups 3); moved from 0.6.1 by core-0-6-1 D-6 B |
| K-4.1 | S | - | v0.6.2 | Enable and health: a worktree hook linked into the global or system hooks directory, or a local hooks path naming it, gets the guarded line (0.6.1 known limit); +1 review |
| RD-5 | M | - | v0.6.2 | Hawthorne heartbeat: pinned contract and 12 stop reasons, `stop_reason` clamped, failure notes, report and health lines, `NOTIFY_CMD` and finish-ping tests (repo D-5 A) |
| RD-7.1 | S | RD-5 | v0.6.2 | A run note for every heartbeat, the notifier exit-code rule, init and start warnings (repo D-7 A, per D-8 A) |
| REL-0.6.2 | S | REL-0.6.1,G-1,G-2,G-3,G-4,G-5,G-6,G-7,G-8,G-9,G-10,G-11,G-12,G-13,K-3,K-4.1,RD-5,RD-7.1 | v0.6.2 | VERSION 0.6.2, CHANGELOG, MIGRATION, release-check, tarball |
| IB-7 | M | - | v0.7.0 | `/ship` becomes `/overstreet` by default (SKILL_SHIP; a MIGRATION renamed-commands row); `ship/` prefix and `--ship` stay; supersedes web D-18 for /ship only |
| IB-5 | M | - | v0.7.0 | tidy-check and background hygiene (INBOX-2 5 and 6): `kit-info tidy` lists stale worktrees, branches and sessions; the rule "stop what you started, don't poll what notifies you" |
| IB-12 | L | - | v0.7.0 | backlog-ledger with /triage (INBOX-2 12, with 9's kit-issue kind and redacted export): typed entries; review follow-ups stop being decision briefs |
| IB-12.1 | S | IB-12 | v0.7.0 | Move this roadmap's open rows and every follow-ups file into the backlog |
| C-26 | M | - | v0.7.0 | Task index column mapping tasks to tasks.md items (0.4.0 plan C-26) |
| C-35 | S | - | v0.7.0 | An answer unblocks the task it blocked; init parks hand-blocked tasks; questions lists tasks with no verify (C-35; only the listing exists) |
| C-36 | S | - | v0.7.0 | The repo decision log in --check, the screen and the report (C-36; only `decision list repo` exists) |
| C-37 | S | - | v0.7.0 | Spec shapes: bugfix.md counts as requirements; a spec with no status file shows its tasks.md progress (C-37) |
| C-38 | S | - | v0.7.0 | The evidence qualifier on the status line and in the report (C-38) |
| C-45 | S | - | v0.7.0 | FORECAST_WORKDAYS for pace and estimates (C-45) |
| C-46 | M | - | v0.7.0 | Milestones done by phase or stage; hand-blocked work makes one at-risk (C-46) |
| C-47 | S | - | v0.7.0 | `kit-status --all`, and "needs reviewers" for a spec in pr-open (C-47) |
| FB-6 | S | IB-12 | v0.7.0 | Read the kit patches kept inside two project repos' `.agent/` and file what still applies into the backlog (INBOX-2, found along the way) |
| IA-3 | S | - | v0.7.0 | Logs from the PC (INBOX.md 3): the tailnet file drop into `~/inbox` (your box setup) and one rule line |
| RD-4 | S | - | v0.7.0 | `REPO_CONFIG_EDIT` (default: the first `REPO_CONFIG` entry) for the core's edit hints, plus ADAPTER.md's "Approved config" line (repo D-4 A, per D-8 A) |
| RD-6 | S | - | v0.7.0 | `kit-info bug-report [--cmd <failing command>]`: versions, health, slots and the command's output through `report_scrub` to `.agent/bug-reports/<ts>.md` (repo D-6 A, per D-8 A) |
| RD-7.2 | S | - | v0.7.0 | `kit-info notify-test`: sends one fixed test line and prints the exit code (repo D-7 A, per D-8 A) |
| REL-0.7.0 | S | REL-0.6.2,IB-7,IB-5,IB-12.1,C-26,C-35,C-36,C-37,C-38,C-45,C-46,C-47,FB-6,IA-3,RD-4,RD-6,RD-7.2 | v0.7.0 | VERSION 0.7.0, CHANGELOG, MIGRATION, release-check, tarball |
| C-21 | M | - | v0.8.0 | Module `attention` verb in the change report (C-21; only the internal AV_ATTENTION_HOOKS exists) |
| C-23 | S | - | v0.8.0 | Semgrep probe through `kit_probe_tool`, and a SCAN_EXCLUDES adapter key for untracked paths only (C-23; today's SCAN_EXCLUDES is a fixed array) |
| C-24 | S | - | v0.8.0 | `full` runs every scanner, then fails, listing each (C-24) |
| C-40 | S | - | v0.8.0 | `kit_probe_tool` exit 4: "not applicable here" (C-40) |
| C-41 | S | C-40 | v0.8.0 | ok rows show the tool's version (C-41) |
| C-27 | S | - | v0.8.0 | SECOND_OPINION_CMD with `{repo}` and `{base}`, once per changed repo (C-27) |
| IA-6.1 | M | - | v0.8.0 | Structured CLI output (INBOX.md 6a): one output schema for review and verify results |
| IA-11.1 | M | C-27,IA-6.1 | v0.8.0 | Reviewer-role dispatch (INBOX.md 11a): any model in any review role; Codex optional |
| IA-8 | M | - | v0.8.0 | Lean code (INBOX.md 8 and 9): reuse and bloat lines for agents, an advisory bloat finding, a code-comments rule |
| IA-5.1 | L | - | v0.8.0 | Lint ratchet (INBOX.md 5a): a baseline so existing code's lint debt can only shrink |
| C-43 | S | - | v0.8.0 | TASK_SIZE_NOTE in the planner and WORKFLOW-RULES (C-43) |
| C-28 | S | - | v0.8.0 | INSTALL_EXTRA_RULES: extra rules targets for the installer (C-28); +1 review |
| C-42 | S | - | v0.8.0 | Pending copies of kept files, with a diff (C-42); +1 review |
| REL-0.8.0 | S | REL-0.7.0,C-21,C-23,C-24,C-41,IA-11.1,IA-8,IA-5.1,C-43,C-28,C-42 | v0.8.0 | VERSION 0.8.0, CHANGELOG, MIGRATION, release-check, tarball |
| K-12 | S | - | v0.8.1 | `kit-status --check` finds a Moab stage's ship branch (ship/<campaign>-<stage>-<slug>) from the campaign's record when ship/<slug> doesn't exist (B-85) |
| K-13 | S | - | v0.8.1 | Hawthorne init reads a spec's plan.md from the run's `--ship` branch first, and warns on a task with no verify line (B-107) |
| K-14 | S | - | v0.8.1 | `moab checkin --record --why-file <f>`, so a reason never meets the shell guard's G-8 (repo D-10 A); your edit of 2 locked render sums first (B-123) |
| K-15 | S | - | v0.8.1 | `kit-info health` FAILs an adapter value naming an unknown key, instead of aborting (B-108) |
| K-16 | M | - | v0.8.1 | The SubagentStop gate stops asking a subagent to run the agent-verify the lead owns; +1 review (B-116) |
| K-17 | S | - | v0.8.1 | Second opinion: no output in 5 minutes means stop, NOT RUN, no retry (reviewer, /decide, /formal-model); your edit of 6 locked render sums first (B-95) |
| REL-0.8.1 | S | REL-0.8.0,K-12,K-13,K-14,K-15,K-16,K-17 | v0.8.1 | VERSION 0.8.1, CHANGELOG, MIGRATION, release-check, tarball |
| K-18 | S | - | v0.8.2 | `moab status` stops asking for a stage's merge once the next stage is prepared stacked on it (B-132) |
| K-19 | M | - | v0.8.2 | A task branch or stage merged by rebase or squash counts as merged, in Hawthorne init and Moab's merge detection (B-133) |
| K-20 | M | K-19 | v0.8.2 | `hawthorne spec <slug> done` refuses an unapproved review once, then finishes the spec as not ready (core-0-8-2 D-1 A); your edit of 4 locked render sums first (B-134) |
| K-21 | M | - | v0.8.2 | The change report, the changed-source list and the untracked-file scan read every path exactly; +1 review for a fix round (B-135) |
| REL-0.8.2 | S | REL-0.8.1,K-18,K-19,K-20,K-21 | v0.8.2 | VERSION 0.8.2, CHANGELOG, MIGRATION, release-check, tarball |
| K-22 | M | - | v0.8.3 | The verify fingerprint covers every file, badly named ones too, or there is no fingerprint; +1 review for a fix round (B-141) |
| K-23 | S | - | v0.8.3 | A `FINGERPRINT_EXCLUDE` that matches the empty string is refused, and `kit-info health` FAILs it; +1 review for a fix round (B-142) |
| REL-0.8.3 | S | REL-0.8.2,K-22,K-23 | v0.8.3 | VERSION 0.8.3, CHANGELOG, MIGRATION, release-check, tarball |
| C-31 | S | - | v0.9.0 | Overlay lint narrowing: OVERLAY_STAR_PREFIXES and OVERLAY_RULE_REFUSE (C-31); +1 review |
| C-32 | M | - | v0.9.0 | An approved overlay copy, and `hawthorne approve` is the user's (C-32); +1 review |
| C-33 | S | - | v0.9.0 | Ask rules overnight: listed at prep, optional refusal (C-33); +1 review |
| C-34 | M | - | v0.9.0 | Run notes, wip branches, action scripts in the morning report (C-34) |
| C-39 | S | - | v0.9.0 | `hawthorne start --per-session N` checkpoints (C-39) |
| C-44 | S | - | v0.9.0 | GUARD_HOOK as a list (C-44); +1 review |
| IA-7 | M | - | v0.9.0 | Metrics report (INBOX.md 7): `kit-metrics report`, transcript and token readers (log and show already exist) |
| IB-10 | M | IA-7 | v0.9.0 | Run estimate (INBOX-2 10): time, tokens and dollars per run mode, from IA-7's readers |
| K-11 | S | - | v0.9.0 | Repo D-1 A: `- Stack:` bullets for `moab prep` (decided, not built) |
| FB-5 | S | - | v0.9.0 | Spec approval is yours: `approved` reserved like the human phases; the spec skill asks, then you set it |
| IA-14 | M | - | v0.9.0 | Action-notify (INBOX.md 14): push only when you have an action, with the action named (D-23, D-24) |
| REL-0.9.0 | S | REL-0.8.0,C-31,C-32,C-33,C-34,C-39,C-44,IB-10,K-11,FB-5,IA-14 | v0.9.0 | VERSION 0.9.0, CHANGELOG, MIGRATION, release-check, tarball |
| K-24 | L | - | v0.9.1 | The `EXTRA_FAST_CMD` guard holes: a key in a brace group, after `$1`, in arithmetic it doesn't recognise, and split before an unreadable string; with B-112, B-120 and B-121; +1 review (B-119) |
| K-25 | S | - | v0.9.1 | New guard rules go in the structural check, so none needs its own check past the depth limit (core-0-9-1 D-1 A); +1 review (B-115) |
| K-26 | S | - | v0.9.1 | release-check's scratch directory has no dot, so it can pass in the sandbox (B-274) |
| REL-0.9.1 | S | REL-0.9.0,K-24,K-25,K-26 | v0.9.1 | VERSION 0.9.1, CHANGELOG, MIGRATION, release-check, tarball |
| IA-2 | L | IA-7 | v0.10.0 | Context diet (INBOX.md 2): smallest high-signal context for every agent, measured against IA-7's baseline |
| IB-13 | L | IA-2 | v0.10.0 | Agent briefs (INBOX-2 13): one brief structure from the multi-agent studies, with an eval harness |
| IB-1 | M | IB-13,IA-11.1,IA-6.1 | v0.10.0 | Decision second opinion (INBOX-2 1): a judge that may only add refusals to overnight decisions |
| IB-11 | M | IB-12 | v0.10.0 | Ideation round (INBOX-2 11): a capped skill that files ideas into the backlog |
| IA-5.2 | M | - | v0.10.0 | Change spec type (INBOX.md 5b): a spec shape for changing existing code |
| IB-8 | L | IB-7,IB-10,K-11,FB-5 | v0.10.0 | Mode entry (INBOX-2 8, with 4 as phase 1): you pick overstreet, Hawthorne or Moab and the kit runs the steps; an owner record per spec |
| IB-2 | M | IB-8 | v0.10.0 | Heads-up to a live run (INBOX-2 2): a `hawthorne headsup` verb that never alters the approved plan |
| REL-0.10.0 | S | REL-0.9.0,IB-1,IB-11,IA-5.2,IB-2 | v0.10.0 | VERSION 0.10.0, CHANGELOG, MIGRATION, release-check, tarball |
| IA-11.2 | L | IA-11.1,REL-0.10.0 | v0.11.0 | Codex host adapter (INBOX.md 11b), which also builds the plugin packages (INBOX.md 6b) |
| O-1 | S | - | v1.0.0 | The official name: D-1, then the trademark and package-name check (INBOX.md 10, step 10) |
| O-2 | S | - | v1.0.0 | Layout (one repo or two) and history and authorship, decided as briefs (INBOX.md 10, steps 2 and 4) |
| O-3 | M | O-1,O-2,REL-0.10.0,IA-11.2 | v1.0.0 | The rename: kit name, install paths, MIGRATION rows, old names kept for a compatibility period |
| O-4 | M | O-1 | v1.0.0 | LICENSE, SECURITY.md, CONTRIBUTING.md and a quickstart README (INBOX.md 10, steps 3 and 9) |
| O-5 | M | - | v1.0.0 | CI: `tests/run.sh` and shellcheck on every pull request (INBOX.md 10, step 8; INBOX-2 9's notes for CI) |
| O-6 | M | O-2 | v1.0.0 | Personal-content scrub in the kit, plus a clean-check word list for it (INBOX.md 10, step 5) |
| O-7 | M | IA-11.2,O-3 | v1.0.0 | One-command install with a dry run, plugin install included (INBOX.md 10, step 6) |
| O-8 | M | REL-0.6.2 | v1.0.0 | A security pass over every accepted known limit, including the fold's: each fixed, or listed in SECURITY.md |
| O-9 | S | O-3 | v1.0.0 | The adapter contract frozen: ADAPTER.md marked stable, deprecated keys removed, the semver policy written |
| REL-1.0.0 | S | O-3,O-4,O-5,O-6,O-7,O-8,O-9 | v1.0.0 | VERSION 1.0.0 under the official name, CHANGELOG, MIGRATION, release-check, tarball |
| IA-4 | M | - | v1.x | Herdr desktop and mobile apps as a session backend (INBOX.md 4); trigger: herdr-core settles |
| IA-11.3 | L | IA-11.2 | v1.x | Kiro host adapter (INBOX.md 11c); trigger: a work repo to try it on |
| IB-3 | M | IB-8 | v1.x | A deferred Moab start you type yourself (INBOX-2 3); trigger: a personal project's first campaign |
| IA-1.1 | S | - | v1.x | Stop hook blocks once per tree (web D-17, deferred with default B); optional |

Critical path (guess, until kit-status computes it): REL-0.6.1 → REL-0.6.2 → IA-7 → IA-2 → IB-13 → IB-1 → REL-0.10.0 →
O-3 → O-7 → REL-1.0.0. Each release waits on the last one's REL row, so they ship in order. Within a release, rows with
no deps can run in parallel, or in any order on one night.

Points per release: 0.6.1 16 · 0.6.2 27 · 0.7.0 25 · 0.8.0 21 · 0.9.0 17 · 0.10.0 25 · 1.0.0 16 · 1.x 9.
