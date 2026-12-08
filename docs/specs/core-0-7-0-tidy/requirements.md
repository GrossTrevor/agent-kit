# core-0-7-0-tidy: `kit-info tidy` and background hygiene (IB-5)

Roadmap row IB-5 (v0.7.0), from INBOX-2 items 5 ("close agents when not needed") and 6 ("more efficient shell use"),
which the 2026-11-29 triage merged into one rule: stop what you started; don't poll what notifies you. Campaign
core-0-7-0 runs it as stage S2, alone, on Tuesday night 2026-12-08 (campaign D-8 B).

**Status:** draft, 2026-12-07, for the user's approval.

**Open decisions** (briefs in `docs/proposals/core-0-7-0-tidy-D-*.md`, linted with `dec_lint`; the hand-off's action
script files them into this spec's decisions.md):
- **D-1:** what `kit-info tidy` lists as a session, and where it reads them from. Blocks T5, T6.
- **D-2:** where the background-hygiene rule goes: CORE-RULES.md only, or also the five agent prompts and the ship and
  hawthorne skills (pinned sources, so a locked render-sum edit). Blocks T9, T10.
- **D-3:** the target dates for this spec's two milestones. Blocks spec approval.

The spec is written to each recommendation (D-1 A, D-2 A, D-3 A).

**Decided in this spec, no brief needed** (reversible, and inside the campaign's limits):
- No new adapter key. The staleness threshold is a flag, `--days <n>`, default 7, the triage's default. A kit that
  wants another default can ask for a key later; adding one is cheap, removing one isn't.
- The script only ever cleans what's merged, stale, clean and unlocked (the triage's default: branches nothing holds
  are listed as kept, never deleted).
- The core never removes a session. A stale session gets a `#` comment naming `claude rm <id>`, never a command (the
  triage's default: Claude Code retires idle sessions itself).
- Hawthorne's morning report keeps its own cleanup unchanged (Out of scope).

**Already decided:**
- Campaign D-1 A and D-8 B: this spec is S2, tidy alone, merged before S2b (the `/overstreet` rename) starts.
- Campaign D-7 A: no task owns a locked test or a pinned source (`agents/*.md`, `skills/*/SKILL.md`, the sums in
  `tests/fixtures/render-0.4.0.sha256`) unless the user edits it at the check-in. With D-2 A, none does.

## Context

**The problem.** Nothing sweeps what agent work leaves behind across runs.
- Worktrees and branches pile up. The triage counted 24 worktrees (10 to 39 days old) and 31 `worktree-*` branches in
  one project repo, 16 of them already on a ship branch, and 16 worktrees in this repo, 6 unmerged. Claude Code's
  30-day sweep skips a worktree with unpushed commits, which is every kit task branch.
- Background sessions linger: about 3.3 GB of RAM in six of them, one blocked for 11 days on a question.
- Hawthorne's morning report cleans one run's merged branches (`lib/hawthorne/report.sh`, `hw_cleanup_lines`), and
  ship hands over an optional script, but nothing lists leftovers across runs, and nothing tells an agent to stop the
  background shells and monitors it started.
- Polling: one implementer once made 40 Monitor calls as a timer, and leads re-armed Monitors on a background
  `agent-verify` the harness already notifies about. It has mostly stopped since mid-November, but the kit has never
  said so, so nothing keeps it stopped.

**Who it's for.** The user, who cleans up at a check-in or after merging; leads and agents, who should stop what they
start; and a kit's own skills, which can point at `kit-info tidy` in their hand-offs later.

**Why now.** It's the v0.7.0 row named "start work safely": cheap, and it takes away clutter that makes the next
night's worktree list and session list hard to read.

## Requirements

### Listing (`kit-info tidy`)

- R1. WHEN `kit-info tidy` runs inside a kit-enabled repo or workspace THE core SHALL list, for each repo `kit-info
  repos` names, a section headed by the repo (its name in a workspace) and its base branch, holding:
  - every linked worktree (never the main checkout), with its path, its branch or `(detached)`, its age in days,
    whether it's dirty (the first three names it holds that git doesn't have, then `...`), locked (with the lock's
    reason) or prunable (its directory is gone), and what holds its commits;
  - every local branch that is named `worktree-*`, starts with `BRANCH_PREFIX`, or is checked out in a linked
    worktree, other than the base branch, with its age in days and what holds it.
- R2. "What holds it" SHALL be the first of: the base branch, a remote-tracking branch of the base
  (`refs/remotes/*/<base>`), or a local `BRANCH_PREFIX` branch other than itself, whose history contains the branch's
  tip. Otherwise it SHALL say `unmerged`. A squash-merged branch reads as `unmerged`; that's a known limit, said in
  the release notes.
- R3. Age: a worktree's age SHALL be the time since the newest modification of its `HEAD` and `index` in git's
  per-worktree directory; a branch's age SHALL be the time since its tip's committer date. An entry SHALL be stale
  when its age is at least `--days <n>` (a whole number from 0 to 3650, default 7). `--days` with any other value
  SHALL exit 2 with a usage line, before reading any repo.
- R4. Each entry SHALL end with its verdict: `clean up` when the script would remove it (R8), otherwise `kept:`
  and every reason that applies, from `fresh`, `unmerged`, `dirty`, `locked`, `this checkout`.
- R5. WHEN every repo has been listed THE output SHALL end with one summary line: `Nothing stale.`, or `<n> stale: <w>
  worktrees, <b> branches, <s> sessions; <c> to clean up: kit-info tidy --script prints the script.` (`<c>` counts
  the entries whose verdict is `clean up`).
- R6. Exit codes: 0 when every repo was listed; 1 when a repo's worktrees or branches couldn't be read (it names the
  repo, says the script leaves it out, and the other repos are still listed); 2 on a usage error. Outside a
  kit-enabled repo or workspace it SHALL refuse as `kit-info repos` does (exit 2). Sessions that weren't checked (R7) don't
  change the exit code.

### Sessions (D-1 A)

- R7. WHEN `claude` is on PATH and `--no-sessions` isn't given THE core SHALL list the sessions `claude agents --json
  --all --cwd <root>` prints (`<root>` is `kit-info root`), each with its id, name, state and age in days from its
  `startedAt`, stale by R3's rule. IF `claude` isn't on PATH, exits non-zero, takes longer than 20 seconds, or prints
  anything but a JSON array of objects THEN the core SHALL print `sessions: not checked: <why>` and go on. It SHALL
  never read Claude Code's own files (`~/.claude/`, which holds a session credential in each job's state), and SHALL
  run no other `claude` command.

### The cleanup script (`--script`)

- R8. WHEN `kit-info tidy --script` runs THE core SHALL print to stdout, and write no file, a bash action script in
  CORE-RULES.md's format (`#!/usr/bin/env bash`, `set -euo pipefail`, a header comment saying what it does and what
  success looks like, an `echo` before each command) that, for each repo, in this order:
  1. removes each linked worktree that is stale, clean, unlocked, not prunable, not the checkout `kit-info` runs in,
     and whose branch something holds (R2), with `rm_worktree <repo> <path> <sha>` (R9, D-6 A), which runs
     `git -C <repo> worktree remove <path>`, never `--force`;
  2. runs `git -C <repo> worktree prune` when it removed one or git lists one as prunable;
  3. deletes each branch that is stale, held (R2), not checked out in a worktree it keeps, and not the branch of the
     checkout `kit-info` runs in.
  Every path and name SHALL be quoted with `printf %q`, and `<repo>` SHALL be absolute.
- R9. Each branch deletion SHALL happen only while the branch still points at the commit `kit-info tidy` saw; when it
  has moved, the script SHALL stop at that line with a message naming the branch and both commits. Likewise (D-6 A),
  each worktree removal SHALL happen only while the worktree's HEAD is the commit `kit-info tidy` saw; when it has
  moved, the script SHALL stop at that line with a message naming the worktree and both commits.
- R10. Each stale session SHALL appear in the script only as a `#` comment, `# stale session <id> (<state>, <n> days):
  claude rm <id>`. When there's nothing to clean, `--script` SHALL print a script whose only command is an `echo`
  saying so.
- R11. [PROPERTY] Across generated repos (linked worktrees fresh and stale, clean and dirty, locked and unlocked,
  prunable, detached; branches held by the base, by its remote-tracking branch, by a ship branch, or by nothing; the
  current checkout a linked worktree or the main one), every command line of the `--script` output SHALL name only
  entries R8 allows, and SHALL NOT name the base branch, a `BRANCH_PREFIX` branch the base doesn't hold, an unmerged,
  fresh, dirty or locked entry, the main checkout, or the checkout `kit-info` runs in. At least 200 generated entries over at least 20 generated
  repos (a bound on `tests/run.sh`'s time).
- R12. [PROPERTY] Running the script `--script` printed, in a scratch copy of a generated repo, SHALL remove exactly
  the worktrees and branches whose listed verdict was `clean up`, and leave every other ref, worktree and file as it
  was. At least 20 generated repos.

### Read-only

- R13. [PROPERTY] `kit-info tidy`, with or without `--script`, `--days` or `--no-sessions`, SHALL change nothing: every
  ref, the worktree list, each worktree's files and its `HEAD` and `index` (content and modification time), git's
  config and the `.git` directory's file list SHALL be the same after it as before. It SHALL run git only through
  read-only commands, with `--no-optional-locks`, so `git status` never refreshes an index. At least 20 generated
  repos on each mock kit.

### Workspaces

- R14. WHEN the kit is a multi-repo workspace THE listing and the script SHALL go repo by repo, each section and each
  command naming its own repo, and each repo's base SHALL be the one the core already resolves for it.

### Health

- R15. WHEN `kit-info health` checks a repo IF it has one or more linked worktrees that are stale at 7 days by R3, held
  by R2, clean and unlocked THEN health SHALL print one `WARN tidy <repo>: <n> merged worktrees idle 7+ days: kit-info
  tidy lists them, and kit-info tidy --script prints their cleanup`. With none, health SHALL print no `tidy` line at
  all, so its output for a repo with no such worktree is unchanged. Health SHALL never FAIL on tidy, never look at
  branches without a worktree, and never call `claude`.

### The background-hygiene rule (D-2 A)

- R16. `rules/CORE-RULES.md` SHALL gain a `## Background work` section, after `## Status`, saying:
  - don't poll or Monitor what the harness already notifies you about (background shells, subagents, workflows): wait
    for the notification;
  - Monitor only events nothing notifies you of, with a timeout sized to the job, and never use Monitor as a timer;
  - before your final message, stop every background shell and Monitor you started that's still running, or name
    each one you leave running and why;
  - clean-up of worktrees, branches and sessions is the user's: give `kit-info tidy --script`'s output as an action
    script (Copy-ready steps), and never remove another session's worktree or branch.
  It SHALL stay one short section (at most 10 lines), since every agent loads these rules.

### Every row

- R17. `kit-info --help` SHALL list `tidy` with its flags, and stay exactly the header's comment block, with
  AGENTS.md's kit-info range updated to match (the locked `tests/test-kit-info-notify-test.sh` checks both).
- R18. [PROPERTY] With nothing stale and nothing to clean, every locked test SHALL pass unchanged: no adapter key is
  added, no existing command's output changes, and health's output changes only by R15's line.
- R19. No commit SHALL change a guard, a hook, the installer, `tests/fixtures/render-0.4.0.sha256`, an `agents/*.md` or
  `skills/*/SKILL.md` source, a mock's existing line, or a locked test (`PROTECTED_TESTS`).
- R20. The spec SHALL have `release-notes.md` naming the new command, its flags, the health line, the rule, and the
  known limits (squash merges read as unmerged; sessions depend on `claude agents --json`).

## What changes, and what must not

**Changes:** `bin/kit-info` (the `tidy` command, its help lines, health's `tidy` check), a new `lib/tidy.sh`,
`rules/CORE-RULES.md` (one section), `AGENTS.md` (the kit-info help range, one line on `kit-info tidy`), new test
files under `tests/`, and this spec's `release-notes.md`.

**Must not change:** guards and hooks (`hooks/`, `lib/kit-rules.sh`, `lib/hawthorne/policy.sh`), the installer
(`tools/`, `lib/install/`), `lib/hawthorne/` (the morning report's cleanup included), `agents/`, `skills/`,
`templates/`, `lib/adapter.sh` (no key), the locked tests and `tests/fixtures/render-0.4.0.sha256`, existing mock
lines, and `README.md`, `CHANGELOG.md`, `MIGRATION.md` and `VERSION` (release-0-7-0 writes those from the release
notes).

## Out of scope

- The Hawthorne report's `git worktree unlock` for dead locks (triage item 5, step 3): it needs a probe of Claude
  Code's lock reasons and touches the morning-actions fixture. `kit-info tidy` lists locked worktrees with their reason
  instead. A backlog entry for S3.
- The ship skill's hand-off step and the five agent prompts' rule line (D-2 B): pinned sources. A backlog entry.
- The Stop hook's one-time warning for leftover shells: a hook change, which this campaign keeps out.
- The per-session shell and Monitor metric: it belongs to INBOX.md 7's `kit-metrics-report`, not scheduled for 0.7.0.
- Removing anything, automatically or on the lead's own initiative; `claude rm` or `claude stop` from the core.
- Branches outside R1's classes (the user's own feature branches), and squash-merge detection.

## Milestones

| id | milestone | target |
|---|---|---|
| M1 | Spec approved and planned, before S2's prep | 2026-12-08 |
| M2 | `kit-info tidy` and the rule merged to main | 2026-12-09 |

Both dates follow campaign D-8 B (S2 runs Tuesday night, 2026-12-08, and merges at Wednesday's check-in); D-3 asks the
user to confirm them.
