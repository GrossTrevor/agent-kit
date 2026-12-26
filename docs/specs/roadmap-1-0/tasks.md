# roadmap-1-0: tasks

One box per row of plan.md's Task index, in release order. Tick a box when the item lands, and add where it landed to
the line (requirements.md R7: tick, never `kit-status set … done`). The detail is in plan.md and in each row's source.

## shipped

- [x] IA-1 Stop hook waits for background subagents (INBOX.md 1): core 0.3.0, `hooks/kit-require-verify.sh:44-50`
- [x] IA-12 Core-workflow extraction and capability slots (INBOX.md 12): core 0.3.0
- [x] IA-13 Copy-ready steps for the user (INBOX.md 13): core 0.3.0, `lib/steps.sh`, CORE-RULES "Copy-ready steps"

## v0.6.1

- [x] H-1 Yours: mark the eight merged specs merged and the finished specs closed, so `kit-status --check` shows only real mismatches
- [x] K-1 `hw_plan_verifies` takes a task id from its `### Tn` heading only (followups 1); delete the AGENTS.md lesson: core 0.6.1, core-0-6-1 (f02b2f4)
- [x] K-2 `kit-info render` stacks `{{?A}}{{!B}}` prefixes, default renders byte-identical; un-gate ship's three in-place lines (followups 2): core 0.6.1, core-0-6-1 (83c2ff8)
- [x] K-4 Enable: a guarded companion line for a global or system hooks path (core-enable-personal D-5 A, S7B-9): core 0.6.1, core-0-6-1 (ed6f6e4)
- [x] K-5 Health FAILs on a missing or stale companion (core-enable-personal D-6 A and D-4 A, S7B-5); your edit of 12 locked assertions first: core 0.6.1, core-0-6-1 (ed6f6e4)
- [x] K-6 Fold: `hw_repo_dirty` and `hw_tree_dirty` read newline-named files (core-hawthorne-fold D-6 A): core 0.6.1, core-0-6-1 (f02b2f4)
- [x] K-7 Enable warns when `hookspath` shadows an existing `.git/hooks/pre-commit` (0.6.0 known limit): core 0.6.1, core-0-6-1 (763fbb9)
- [x] K-8 Enable and health: R2-1 to R2-6 and S7B-4 (per-worktree hooksPath, newline paths, races, staging message, the holds-the-line parse): core 0.6.1, core-0-6-1 (763fbb9)
- [x] K-9 Kit verify modes Q1 to Q3: a tab in a reserved name or an audit row, anchored VALUE_RULES under grep.column, `--help` listing unreachable modes: core 0.6.1, core-0-6-1 (3604b81)
- [x] K-10 Workspaces: `av_values_init` reads each repo's vendored list; CHECK_WORKSPACE_REPOS path-prefix false touch: core 0.6.1, core-0-6-1 (3604b81)
- [x] FB-1 A run's overlay refuses cross-session messages to the lead, and the overlay lint refuses one that allows them (INBOX-2 2's quick fix); +1 review: core 0.6.1, core-0-6-1 (fa2133d)
- [x] FB-2 A ship branch cut mid-run starts from the run's `base_sha`, not the base by name (`skills/hawthorne/SKILL.md:112-114`): core 0.6.1, core-0-6-1 (f02b2f4)
- [x] FB-3 Hawthorne init keeps a task that is done but not merged instead of dropping it (`lib/hawthorne/run.sh`, init): core 0.6.1, core-0-6-1 (f02b2f4)
- [x] FB-4 Implementer and test-writer run one git command per call, never `git add && git commit` (core-workflow-s4a item 4: 10 gate denials): core 0.6.1, core-0-6-1 (6eb3436)
- [x] REL-0.6.1 VERSION 0.6.1, CHANGELOG, MIGRATION, release-check, tarball: core 0.6.1, ship/release-0-6-1 (a653147)

## v0.6.2

- [x] G-1 Raw-rebase refusal covers the `HW_GIT` spellings and wrappers (0.6.0 known limit); +1 review: core 0.6.2, core-0-6-2 (7298091); left: B-70
- [x] G-2 Record-hook rule: the 16 wrapper spellings, multi-line `$(`, `case`, empty expansion; `HW_C` before a push; the ancestor rule beyond `rm` (ADAPTER.md Known gaps); +1 review: core 0.6.2, core-0-6-2 (cf8aead, 7298091)
- [x] G-3 The bash guard's length cap counts bytes, not characters (core-stamp-trust review s2d r2); +1 review: core 0.6.2, core-0-6-2 (cf8aead)
- [x] G-4 The installer writes `onFailure: "block"` on guard hook entries (ADAPTER.md Known gaps); +1 review: core 0.6.2, core-0-6-2 (505a44d); left: B-71
- [x] G-5 Every `user` verify mode joins a run's forbidden list and the shell guard (0.4.0 D-5 B); +1 review: core 0.6.2, core-0-6-2 (7298091, cf8aead)
- [x] G-6 VENDORED_PATHS and IDENTIFIER_PATTERNS stop reaching steps; EXTRA_FAST_CMD can't set guard keys (0.4.0 known limits); +1 review: core 0.6.2, core-0-6-2 (ee3e919, abef7af); left: B-68
- [x] G-7 `kit_config_file` probe: an exported or kit-set `KA__OK` and the residual D2, D4, D5 shapes (0.4.0 known limits); +1 review: core 0.6.2, core-0-6-2 (5ec5797, eb3e1f2); left: B-69
- [x] G-8 Guards refuse `systemd-run`, `at` and `crontab` wrapping the user's Hawthorne and Moab commands (INBOX-2, found along the way); +1 review: core 0.6.2, core-0-6-2 (7298091, cf8aead)
- [x] G-9 The env-file rule stops refusing heredoc text that only names the file type (40 of 76 blocks); narrows a guard: brief first, +1 review: core 0.6.2, core-0-6-2 (eb27c88)
- [x] G-10 Decide floor: deferral and confidence parsing, `[ask:]` lookalikes, the session line and /decide route `[ask:]`, USER_LABEL locale, 100 KB speed (0.5.0 known limits): core 0.6.2, core-0-6-2 (ac9c010)
- [x] G-11 Pipeline places: glob characters in SPECS_DIR, link chains, newlines, SPECS_DIR as a file (0.5.0 known limits): core 0.6.2, core-0-6-2 (de7052a)
- [x] G-12 Capability slots D-6 A: the four adapter-only keys stop reading env and repo config; your edit of 9 locked cases first: core 0.6.2, core-0-6-2 (cb314e6)
- [x] G-13 Capability slots follow-ups 2 to 5: a repro each (unquoted FILES globs, a bracket class matching `/`, script-only frameworks, mobile depth); fix what reproduces: core 0.6.2, core-0-6-2 (d8eef11, 8dcdd28)
- [x] K-3 Run guard: `hw_touches_base` only in the run's own repos; `-n` inside a quoted message isn't the hook-skip flag; cases on both sides, +1 review (followups 3); moved from 0.6.1 by core-0-6-1 D-6 B, redone in core-0-6-2: core 0.6.2, core-0-6-2 (f01126d)
- [x] K-4.1 Enable and health: a worktree hook linked into the global or system hooks directory, or a local hooks path naming it, gets the guarded line (0.6.1 known limit, review r3 findings 4 and 5); +1 review: core 0.6.2, core-0-6-2 (a668c7e)
- [x] RD-5 Hawthorne heartbeat: a pinned contract and its 12 stop reasons, `stop_reason` clamped, failure notes, a report line, a health line, `NOTIFY_CMD` and finish-ping tests (repo D-5 A): core 0.6.2, core-0-6-2 (c9a62dc)
- [x] RD-7.1 A run note for every heartbeat, the notifier exit-code rule, and init and start warnings (repo D-7 A, per D-8 A): core 0.6.2, core-0-6-2 (c9a62dc)
- [x] REL-0.6.2 VERSION 0.6.2, CHANGELOG, MIGRATION, release-check, tarball: core 0.6.2, release-0-6-2 (b104cd2)

## v0.7.0

- [x] IB-7 `/ship` becomes `/overstreet` by default (SKILL_SHIP; a MIGRATION renamed-commands row); `ship/` prefix and `--ship` stay; supersedes web D-18 for /ship only: core 0.7.0, core-0-7-0-overstreet
- [x] IB-5 tidy-check and background hygiene (INBOX-2 5 and 6): `kit-info tidy` lists stale worktrees, branches and sessions; the rule "stop what you started, don't poll what notifies you": core 0.7.0, core-0-7-0-tidy
- [x] IB-12 backlog-ledger with /triage (INBOX-2 12, with 9's kit-issue kind and redacted export): typed entries; review follow-ups stop being decision briefs: core 0.7.0, core-0-7-0-backlog; /triage is B-52 (D-5 B)
- [x] IB-12.1 Move this roadmap's open rows and every follow-ups file into the backlog: core 0.7.0, core-0-7-0-backlog
- [x] C-26 Task index column mapping tasks to tasks.md items (0.4.0 plan C-26): core 0.7.0, core-0-7-0-status
- [x] C-35 An answer unblocks the task it blocked; init parks hand-blocked tasks; questions lists tasks with no verify (C-35; only the listing exists): core 0.7.0, core-0-7-0-status
- [x] C-36 The repo decision log in --check, the screen and the report (C-36; only `decision list repo` exists): core 0.7.0, core-0-7-0-status
- [x] C-37 Spec shapes: bugfix.md counts as requirements; a spec with no status file shows its tasks.md progress (C-37): core 0.7.0, core-0-7-0-status
- [x] C-38 The evidence qualifier on the status line and in the report (C-38): core 0.7.0, core-0-7-0-status
- [x] C-45 FORECAST_WORKDAYS for pace and estimates (C-45): core 0.7.0, core-0-7-0-status
- [x] C-46 Milestones done by phase or stage; hand-blocked work makes one at-risk (C-46): core 0.7.0, core-0-7-0-status
- [x] C-47 `kit-status --all`, and "needs reviewers" for a spec in pr-open (C-47): core 0.7.0, core-0-7-0-status
- [x] FB-6 Read the kit patches kept inside two project repos' `.agent/` and file what still applies into the backlog (INBOX-2, found along the way): read 2026-12-09; 20 of 24 changes fixed or obsolete by core 0.7.0, filed B-75, B-76, B-77, and one for web-agent-kit
- [x] IA-3 Logs from the PC (INBOX.md 3): the tailnet file drop into `~/inbox` (your box setup) and one rule line: the box setup (taildrop-inbox user units, 2026-12-09) and web-agent-kit (afe2e51); the first send from the PC is still to try
- [x] RD-4 `REPO_CONFIG_EDIT`: the file the core's hints send users to edit, and ADAPTER.md's "Approved config" line (repo D-4 A, moved to 0.7.0 by D-8 A): core 0.7.0, core-0-7-0-status
- [x] RD-6 `kit-info bug-report [--cmd <failing command>]`: a scrubbed report under `.agent/bug-reports/` (repo D-6 A, moved to 0.7.0 by D-8 A): core 0.7.0, core-0-7-0-status
- [x] RD-7.2 `kit-info notify-test`: sends one fixed test line and prints the exit code (repo D-7 A, moved to 0.7.0 by D-8 A): core 0.7.0, core-0-7-0-status
- [x] REL-0.7.0 VERSION 0.7.0, CHANGELOG, MIGRATION, release-check, tarball: core 0.7.0, release-0-7-0

## v0.8.0

- [x] C-21 Module `attention` verb in the change report (C-21; only the internal AV_ATTENTION_HOOKS exists): core 0.8.0, core-0-8-0-verify (B-1)
- [x] C-23 Semgrep probe through `kit_probe_tool`, and a SCAN_EXCLUDES adapter key for untracked paths only (C-23; today's SCAN_EXCLUDES is a fixed array): core 0.8.0, core-0-8-0-verify (B-2)
- [x] C-24 `full` runs every scanner, then fails, listing each (C-24): core 0.8.0, core-0-8-0-verify (B-3)
- [x] C-40 `kit_probe_tool` exit 4: "not applicable here" (C-40): core 0.8.0, core-0-8-0-verify (B-4)
- [x] C-41 ok rows show the tool's version (C-41): core 0.8.0, core-0-8-0-verify (B-5)
- [x] C-27 SECOND_OPINION_CMD with `{repo}` and `{base}`, once per changed repo (C-27): core 0.8.0, core-0-8-0-review (B-6)
- [x] IA-6.1 Structured CLI output (INBOX.md 6a): one output schema for review and verify results: core 0.8.0, core-0-8-0-review (B-7)
- [x] IA-11.1 Reviewer-role dispatch (INBOX.md 11a): any model in any review role; Codex optional: core 0.8.0, core-0-8-0-review (B-8)
- [x] IA-8 Lean code (INBOX.md 8 and 9): reuse and bloat lines for agents, an advisory bloat finding, a code-comments rule: core 0.8.0, core-0-8-0-lean (B-9)
- [x] IA-5.1 Lint ratchet (INBOX.md 5a): a baseline so existing code's lint debt can only shrink: core 0.8.0, core-0-8-0-ratchet (B-10)
- [x] C-43 TASK_SIZE_NOTE in the planner and WORKFLOW-RULES (C-43): core 0.8.0, core-0-8-0-lean (B-11)
- [x] C-28 INSTALL_EXTRA_RULES: extra rules targets for the installer (C-28); +1 review: core 0.8.0, core-0-8-0-install (B-12)
- [x] C-42 Pending copies of kept files, with a diff (C-42); +1 review: core 0.8.0, core-0-8-0-install (B-13)
- [x] REL-0.8.0 VERSION 0.8.0, CHANGELOG, MIGRATION, release-check, tarball: core 0.8.0, release-0-8-0 (B-14)

## v0.8.1

- [x] K-12 `kit-status --check` finds a Moab stage's ship branch (ship/<campaign>-<stage>-<slug>) from the campaign's record when ship/<slug> doesn't exist: core 0.8.1, core-0-8-1 (B-85)
- [x] K-13 Hawthorne init reads a spec's plan.md from the run's `--ship` branch first, and warns on a task with no verify line: core 0.8.1, core-0-8-1 (B-107)
- [x] K-14 `moab checkin --record --why-file <f>`, so a reason never meets the shell guard's G-8 (repo D-10 A); your edit of 2 locked render sums first: core 0.8.1, core-0-8-1 (B-123)
- [x] K-15 `kit-info health` FAILs an adapter value naming an unknown key, instead of aborting: core 0.8.1, core-0-8-1 (B-108)
- [x] K-16 The SubagentStop gate stops asking a subagent to run the agent-verify the lead owns; +1 review: core 0.8.1, core-0-8-1 (B-116)
- [x] K-17 Second opinion: no output in 5 minutes means stop, NOT RUN, no retry (reviewer, /decide, /formal-model); your edit of 6 locked render sums first: core 0.8.1, core-0-8-1 (B-95)
- [x] REL-0.8.1 VERSION 0.8.1, CHANGELOG, MIGRATION, release-check, tarball: core 0.8.1, core-0-8-1

## v0.8.2

- [x] K-18 `moab status` stops asking for a stage's merge once the next stage is prepared stacked on it: core 0.8.2, core-0-8-2 (B-132)
- [x] K-19 A task branch or stage merged by rebase or squash counts as merged, in Hawthorne init and Moab's merge detection: core 0.8.2, core-0-8-2 (B-133)
- [x] K-20 `hawthorne spec <slug> done` refuses an unapproved review once, then finishes the spec as not ready (core-0-8-2 D-1 A); your edit of 4 locked render sums first: core 0.8.2, core-0-8-2 (B-134)
- [x] K-21 The change report, the changed-source list and the untracked-file scan read every path exactly; +1 review for a fix round: core 0.8.2, core-0-8-2 (B-135)
- [x] REL-0.8.2 VERSION 0.8.2, CHANGELOG, MIGRATION, release-check, tarball: core 0.8.2, core-0-8-2

## v0.8.3

- [x] K-22 The verify fingerprint covers every file, badly named ones too, or there is no fingerprint; +1 review for a fix round: core 0.8.3, core-0-8-3 (B-141)
- [x] K-23 A `FINGERPRINT_EXCLUDE` that matches the empty string is refused, and `kit-info health` FAILs it; +1 review for a fix round: core 0.8.3, core-0-8-3 (B-142)
- [x] REL-0.8.3 VERSION 0.8.3, CHANGELOG, MIGRATION, release-check, tarball: core 0.8.3, core-0-8-3

## v0.9.0

- [x] C-31 Overlay lint narrowing: OVERLAY_STAR_PREFIXES and OVERLAY_RULE_REFUSE (C-31); +1 review: core 0.9.0, core-0-9-0-overlay (B-15)
- [x] C-32 An approved overlay copy, and `hawthorne approve` is the user's (C-32); +1 review: core 0.9.0, core-0-9-0-approve (B-16)
- [x] C-33 Ask rules overnight: listed at prep, optional refusal (C-33); +1 review: core 0.9.0, core-0-9-0-overlay (B-17)
- [x] C-34 Run notes, wip branches, action scripts in the morning report (C-34): core 0.9.0, core-0-9-0-report (B-18)
- [x] C-39 `hawthorne start --per-session N` checkpoints (C-39): core 0.9.0, core-0-9-0-approve (B-19)
- [x] C-44 GUARD_HOOK as a list (C-44); +1 review: core 0.9.0, core-0-9-0-overlay (B-20)
- [x] IA-7 Metrics report (INBOX.md 7): `kit-metrics report`, transcript and token readers (log and show already exist): core 0.9.0, core-0-9-0-metrics (B-21)
- [x] IB-10 Run estimate (INBOX-2 10): time, tokens and dollars per run mode, from IA-7's readers: core 0.9.0, core-0-9-0-metrics (B-22)
- [x] K-11 Repo D-1 A: `- Stack:` bullets for `moab prep` (decided, not built): core 0.9.0, core-0-9-0-notify (B-23)
- [x] FB-5 Spec approval is yours: `approved` reserved like the human phases; the spec skill asks, then you set it: core 0.9.0, core-0-9-0-notify (B-24)
- [x] IA-14 Action-notify (INBOX.md 14): push only when you have an action, with the action named (D-23, D-24): core 0.9.0, core-0-9-0-notify (B-27)
- [x] REL-0.9.0 VERSION 0.9.0, CHANGELOG, MIGRATION, release-check, tarball: core 0.9.0, release-0-9-0 (B-28)

## v0.9.1

- [x] K-24 The `EXTRA_FAST_CMD` guard holes: a key in a brace group, after `$1`, in arithmetic it doesn't recognise, and split before an unreadable string; with B-112, B-120 and B-121; +1 review: core 0.9.1, core-0-9-1 (B-119)
- [x] K-25 New guard rules go in the structural check, so none needs its own check past the depth limit (core-0-9-1 D-1 A); +1 review: core 0.9.1, core-0-9-1 (B-115)
- [x] K-26 release-check's scratch directory has no dot, so it can pass in the sandbox: core 0.9.1, core-0-9-1 (B-274)
- [x] REL-0.9.1 VERSION 0.9.1, CHANGELOG, MIGRATION, release-check, tarball: core 0.9.1, core-0-9-1

## v0.10.0

- [ ] IA-2 Context diet (INBOX.md 2): smallest high-signal context for every agent, measured against IA-7's baseline (B-29)
- [ ] IB-13 Agent briefs (INBOX-2 13): one brief structure from the multi-agent studies, with an eval harness (B-30)
- [ ] IB-1 Decision second opinion (INBOX-2 1): a judge that may only add refusals to overnight decisions (B-31)
- [ ] IB-11 Ideation round (INBOX-2 11): a capped skill that files ideas into the backlog (B-32)
- [ ] IA-5.2 Change spec type (INBOX.md 5b): a spec shape for changing existing code (B-33)
- [ ] IB-8 Mode entry (INBOX-2 8, with 4 as phase 1): you pick overstreet, Hawthorne or Moab and the kit runs the steps; an owner record per spec (B-25)
- [ ] IB-2 Heads-up to a live run (INBOX-2 2): a `hawthorne headsup` verb that never alters the approved plan (B-26)
- [ ] REL-0.10.0 VERSION 0.10.0, CHANGELOG, MIGRATION, release-check, tarball (B-35)

## v0.11.0

- [ ] IA-11.2 Codex host adapter (INBOX.md 11b), which also builds the plugin packages (INBOX.md 6b) (B-34)

## v1.0.0

- [ ] O-1 The official name: D-1, then the trademark and package-name check (INBOX.md 10, step 10) (B-36)
- [ ] O-2 Layout (one repo or two) and history and authorship, decided as briefs (INBOX.md 10, steps 2 and 4) (B-37)
- [ ] O-3 The rename: kit name, install paths, MIGRATION rows, old names kept for a compatibility period (B-38)
- [ ] O-4 LICENSE, SECURITY.md, CONTRIBUTING.md and a quickstart README (INBOX.md 10, steps 3 and 9) (B-39)
- [ ] O-5 CI: `tests/run.sh` and shellcheck on every pull request (INBOX.md 10, step 8; INBOX-2 9's notes for CI) (B-40)
- [ ] O-6 Personal-content scrub in the kit, plus a clean-check word list for it (INBOX.md 10, step 5) (B-41)
- [ ] O-7 One-command install with a dry run, plugin install included (INBOX.md 10, step 6) (B-42)
- [ ] O-8 A security pass over every accepted known limit, including the fold's: each fixed, or listed in SECURITY.md (B-43)
- [ ] O-9 The adapter contract frozen: ADAPTER.md marked stable, deprecated keys removed, the semver policy written (B-44)
- [ ] REL-1.0.0 VERSION 1.0.0 under the official name, CHANGELOG, MIGRATION, release-check, tarball (B-45)

## v1.x

- [ ] IA-4 Herdr desktop and mobile apps as a session backend (INBOX.md 4); trigger: herdr-core settles (B-46)
- [ ] IA-11.3 Kiro host adapter (INBOX.md 11c); trigger: a work repo to try it on (B-47)
- [ ] IB-3 A deferred Moab start you type yourself (INBOX-2 3); trigger: a personal project's first campaign (B-48)
- [ ] IA-1.1 Stop hook blocks once per tree (web D-17, deferred with default B); optional (B-49)
