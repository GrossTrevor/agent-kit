# core-0-7-0-tidy: plan

IB-5 (`kit-info tidy` and background hygiene), for Moab campaign core-0-7-0's stage S2: one unattended Hawthorne night,
2026-12-08, 10 h budget (campaign D-8 B). Inputs: requirements.md (R1-R20, milestones M1 and M2), design.md (§1-§7),
tasks.md (T1-T11), decisions.md (D-1 A, D-2 A, D-3 A, all decided), campaign.md (S2's exit criteria, Scope limits,
Delegation) and the campaign journal. The code was read on `worktree-spec-core-0-7-0-tidy` at `2b9a991`, level with main.

## Open questions

1. **D-4 (brief: `docs/proposals/core-0-7-0-tidy-plan-D-4.md`, for the lead to file; D-4 is the id it should get):
   R2 and R8 contradict R11 on a `BRANCH_PREFIX` branch that only another `BRANCH_PREFIX` branch holds.** R2 counts "a
   local `BRANCH_PREFIX` branch other than itself" as a holder, and R8 step 3 deletes every stale, held branch. R11 says
   no script line names "a `BRANCH_PREFIX` branch the base doesn't hold". A stale `ship/a` stacked inside an unmerged
   `ship/b` (Moab's `--stack`) satisfies R8 and breaks R11. T1's listing tests, T5's R11 generator and T7's health count
   each need one reading. The recommendation is A (R11 wins), and it is safe to take as the default: it only tightens.
   **Answer it at Tuesday's check-in, before S2's prep.** Its `[blocks: T2, T6, T8]` makes Hawthorne's init park T2
   (and so the whole chain) while it's open. Under A, the base means the local base branch or any
   `refs/remotes/*/<base>`, so a ship branch that `origin/<base>` holds is cleaned whether or not the local base was
   pulled.

## Needs attention

1. **The night's estimate is 6.5 to 8 h of the 10 h budget.** It's a guess from S1c's run file
   (`.agent/hawthorne/run-20261207T084553Z.json`), not this spec's history. With `agent-verify fast` at about 15
   minutes, S1c's M task took 44 minutes and its L tasks 47 to 60 minutes (mean 53), each including the test-writer,
   implementer, merge and fast run. The six tasks here come to about 4.8 h: T2 55 min, T4 45, T6 60, T8 45, T10 40 and
   T11 45, the last one including `agent-verify full`. The finish (the review with the Codex second opinion, one fix
   round, evidence) adds 1.5 to 3 h. If the night runs short, the Task index order leaves T10 and T11 for last. T10
   shares no file with the rest and can be done attended at the check-in, as S1c's T23 and T24 were.
2. **Test ids are folded into the implementer ids, as every spec here has done.** The user gave the same answer each
   time: core-install D-2, core-verify D-2, capability-slots D-2, core-config-trust D-1 A, and the core-0-6-1,
   core-0-6-2 and core-0-7-0-status plans. A test-only task merged on its own turns `agent-verify fast` red on the stage
   branch, since `tests/run.sh` runs every `tests/test-*.sh`. So T1 is T2's test-writer step, T3 is T4's, T5 is T6's, T7
   is T8's and T9 is T10's. The test-writer commits `test(Tn)` with only the new test files, and the implementer commits
   `feat(Tn)`, where `Tn` is the even id. The Task index has 6 rows, not 11, and every tasks.md id still appears in it.
   The installed kit-status (core 0.6.0) matches tasks.md's boxes by id, so the ticked odd boxes show in the "ticked
   box matches no plan task" note. The installed `sync` reads five columns, so there's no `tasks.md` column.
3. **T5's tests are split into two files**, a plan choice inside the campaign's "May decide" (test file layout).
   `tests/test-kit-info-tidy-script.sh` holds R8 to R12. The new `tests/test-kit-info-tidy-readonly.sh` holds R13 (at
   least 20 repos per mock, times four invocations). `tests/run.sh` runs files in parallel, and each file should stay
   under about 60 s, as the property tests here always have. Neither file exists today.
4. **The run's guard refuses `claude` in command position** ("starting another Claude session",
   `lib/hawthorne/policy.sh:120`). S1c lost a command that created a `claude` stub inline (its report, "Denied during
   the run"). T3's and T7's stubs, and T5's stubs for its runs without `--no-sessions`, are written inside the test file
   (a function that writes `$WORK/bin/claude`), never by a Bash call. Nobody runs `claude agents` to probe it. The same
   goes for `git config`, `git update-ref` and the rest of the forbidden list: repos are set up inside the test files,
   which the guard sees only as `bash tests/…`. `tests/lib.sh` puts `$WORK/bin` first on PATH but installs no `claude`.
   A test that runs `tidy` without `--no-sessions` must add its own stub, or the suite calls the real `claude`.
5. **`agent-verify fast` takes about 15 minutes (journal, S1c), past the 600 s foreground limit.** Start it with
   `run_in_background` and wait for its notification. Don't poll it with Monitor, which is this spec's own rule.
   `agent-verify full` (T11) takes longer still. Foreground subagents only: never continue one with SendMessage (journal,
   S1: its commit fails). Start a fresh foreground Agent for any follow-up.
6. **`tests/test-clean.sh` before every new test file's first commit** (journal, S1c). It refuses any run of twelve
   digits, and R7's `startedAt` in epoch milliseconds is 13 digits. T3's test computes it (`$(( epoch * 1000 ))`), never
   writes it as a literal, and keeps it out of messages that could land in `.agent/logs` (in a linked worktree,
   test-clean scans untracked files too, per the journal). Emails: `@example.com` only. Write ages with
   `touch -d @<epoch>`, not `touch -t`.
7. **`<root>` for sessions is `kit-info root` (R7), which in a linked worktree is that worktree.** `claude agents --cwd
   <path>` shows "only background sessions started under <path>" (its `--help`), so run from a worktree, tidy lists
   only that worktree's sessions. The plan follows R7 as written, since the spec is explicit. T11's known limits say
   "run it from the main checkout to see every session". If the reviewer thinks it should be `kc_main`, that's a
   follow-up brief, not a change made tonight.
8. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`npx playwright test`), which covers UI
   journeys and HTTP endpoints. This spec changes command-line tools and one rules file only. Every new test drives
   `$CORE/bin/kit-info` end to end on scratch repos under `tests/lib.sh`'s `HOME`, on both mocks.
9. **No row needs the +1 review.** None touches a guard, a hook or the installer. If a task finds it must touch
   `hooks/`, `lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/` or `lib/common.sh`, it stops and parks.
10. **Milestones.** M1 (spec approved and planned, 2026-12-08) is this plan, with no task on it. Every task is on M2
    (merged to main, 2026-12-09).

## Locked-file pre-scan (campaign D-7 A)

Every task's owned files were checked against: `PROTECTED_TESTS` (`tests/test-*.sh` as they exist today,
`tests/lib.sh`, `tests/run.sh`, `tests/stub-claude.sh`; `.kit/verify.env` in the main checkout),
`tests/fixtures/render-0.4.0.sha256`, `agents/*.md`, `skills/*/SKILL.md`, the guards and hooks (`hooks/`,
`lib/kit-rules.sh`, `lib/kit-common.sh`, `lib/hawthorne/policy.sh`), the installer (`tools/`, `lib/install/`),
`lib/hawthorne/`, `lib/adapter.sh` and the mocks' existing lines. **Result: none owned. No locked edit is needed at the
check-in.**
- Owned code and docs: `lib/tidy.sh` (new), `bin/kit-info` (not a guard or hook; S1 and S1c edited it),
  `AGENTS.md`, `rules/CORE-RULES.md` (not in the render sums, which pin only `agents/` and `skills/`; it is a
  `RISK_PATHS` "rules" path, so `agent-verify diff` flags it), and `docs/specs/core-0-7-0-tidy/release-notes.md` (new).
- Owned tests, all new (none exists at `2b9a991`): `tests/test-kit-info-tidy.sh`, `tests/test-kit-info-tidy-sessions.sh`,
  `tests/test-kit-info-tidy-script.sh`, `tests/test-kit-info-tidy-readonly.sh`, `tests/test-kit-info-tidy-health.sh`
  and `tests/test-core-rules-background.sh`. Each is locked once its `test(Tn)` commit lands. A wrong test gets a new
  file, never an edit or a `git reset`.
- Not owned by anyone: `lib/common.sh`. `lib/tidy.sh` reuses `kc_repos`, `kc_main`, `kc_multi`, `kc_repo_name`,
  `base_branch` and `kc_find_root` as they are, because the hooks source that file too.

## Settled by the spec, the code or this plan (noted so nobody asks again)

- *`--no-optional-locks` reaches the reused helpers.* `base_branch`, `main_root` and the rest call plain `git`. The tidy
  entry points export `GIT_OPTIONAL_LOCKS=0`, which git documents as equivalent to `--no-optional-locks`, so R13 holds
  for every git call in the process without touching `lib/common.sh`. `tidy`'s own calls also pass the flag (design §2).
- *Flags parse before anything is read.* `cmd_tidy` parses `--days`, `--no-sessions` and `--script` first, then calls
  `kc_trust_prime_here "$PWD"` (as `bug-report` does), then finds the root. T1 proves "exit 2 before any read" by
  running `--days x` outside any kit root: it prints the usage line, not the not-inside refusal.
- *R4's reasons gain design §3's sixth, `checked out in a kept worktree`.* It covers a stale, held branch that a kept
  worktree (the main checkout included) has checked out. Without it R4's list would print a bare `kept:`.
- *A detached worktree is held when R2's holders contain its `HEAD` commit*, since R1 says "what holds its commits".
- *Health counts R8 step 1's candidates*: stale at 7 days, held, clean, unlocked, not prunable, not this checkout. A
  prunable worktree has no directory to read as clean. Health checks the cheap facts first (age, then holder) and runs
  `git status` only on worktrees that are still candidates, because `moab preflight` runs health in the main checkout
  (`lib/moab/stage.sh:244`, where a WARN becomes a `note`), and a project repo's worktrees can be large.
- *Test hooks, named here so the test-writer and the implementer agree.* `KIT_TIDY_NOW` (epoch seconds; design §2)
  sets the clock for ages and for the script's header date. `KIT_TIDY_SESSIONS_SECS` (default 20) is the `claude
  agents` timeout, which tasks.md T3 lets a test lower. Neither is an adapter key, as with `KIT_STATUS_NOW` and
  `HW_NOTIFY_SECS`.
- *`claude agents` runs with stdin from `/dev/null`.* The real CLI, run under `timeout` from a terminal, stops on
  SIGTTIN (`tests/stub-claude.sh`'s note on `auth status`). T3's stub records whether stdin was `/dev/null`.
- *Tests read the mock's prefix.* `BRANCH_PREFIX` is `ship/` on the web mock and `feature/` on the workspace mock
  (`tests/mocks/*/kit/adapter.conf`). Tests take it from `kit-info get BRANCH_PREFIX`, never a literal `ship/`.
- *R12's "scratch copy".* `cp -a` of a repo with linked worktrees breaks their absolute `gitdir` links (they'd all read
  as prunable). The generated repos are already scratch under `$WORK`, so the script runs in place, or in a repo
  regenerated from the same seed.
- *Tonight's tools are the installed core (0.6.0).* Tests call `$CORE/bin/kit-info` by path. `kit-info tidy` doesn't
  exist in the installed core until REL-0.7.0 syncs.
- *No build.* Each verify line is the task's new tests, the locked tests it touches, and `agent-verify fast`. T11 runs
  `agent-verify full` on its worktree, which holds every merged task, and the lead runs `full` again on the stage branch
  at the finish.

## How the plan is built

- **One package.** `agent-verify paths` shows one root with no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 on `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `hooks/*.sh`, `tests/*.sh`,
  `tools/*.sh` and the mocks' scripts.
- **Verify lines.** Each `- verify:` is the first bullet under its `### Tn` heading, as one backticked command
  (`hw_plan_verifies`, `lib/hawthorne/run.sh:301`).
- **Tests first, inside each id.** The test-writer writes only the files under *tests* (all new) and commits
  `test(Tn): …`. The implementer writes only the files under *code* and commits `feat(Tn): …`. Write the next id's
  tests while `agent-verify fast` runs in the background.
- **Shared-file chains** (tasks.md "Order"): `lib/tidy.sh` T2 → T4 → T6 → T8; `bin/kit-info` T2 → T8; `AGENTS.md`
  T2 only. T6 also needs T4's session list for R10's `#` comments.
- **Parallel waves**, with owned files disjoint within each wave. A Hawthorne run takes them one at a time, foreground
  only, so the waves only show what may overlap (a test-writer ahead of its turn):
  - wave 1: T2, T10;
  - wave 2: T4;
  - wave 3: T6;
  - wave 4: T8;
  - wave 5: T11.
- **Rules for every task** (tasks.md "Every task", AGENTS.md Traps, the journal):
  - A new test file is mode 100755 (`git ls-files -s`), `shellcheck -x -S style` clean from the repo root (0.11:
    SC2329, and SC2154 after `printf -v`), passes `bash tests/test-clean.sh` (no twelve-digit run, `@example.com`
    emails only), and needs no git history (R18).
  - Tests source `tests/lib.sh`, call `$CORE/bin/kit-info` by path, run under its scratch `HOME`, set `KIT_TIDY_NOW`,
    and cover both mocks (copied to `$WORK`) wherever the row reads a repo. `git worktree add` runs only on scratch
    repos under `$WORK`. A test that makes a `.git` unreadable restores its mode before it exits.
  - Capture first, then grep (`pipefail`). Never `while … done < <(cmd)` where an empty result would read as "fine".
    In `lib/tidy.sh`, parse `git worktree list --porcelain -z` with an exit sentinel as `kc_worktrees` does. Every
    list comes from git, never from a glob.
  - Property tests use a fixed seed, print it on failure, and keep each file under about 60 s.
  - One git command per Bash call. Commit named paths only (CLAUDE.local.md: never `-A` or `.`). Synthetic data only.
  - Before committing, run the locked tests the task lists, unchanged. `agent-verify fast` then runs them all.

## Tasks

### T2: The walk, holders, ages, verdicts and listing (tasks.md T1 + T2)
- verify: `bash tests/test-kit-info-tidy.sh && bash tests/test-kit-info-notify-test.sh && bash tests/test-kit-info-bug-report.sh && agent-verify fast`
- goal: `kit-info tidy [--days <n>] [--no-sessions] [--script]` lists each repo's linked worktrees and R1's branches,
  with age, holder and verdict, and the summary line. `--script` and sessions may print "not yet" until T6 and T4.
- requirements: R1, R2 (with D-4's answer), R3, R4, R5 (worktrees and branches), R6, R14, R17, R18
- size: L (test about 260, `lib/tidy.sh` about 200, `bin/kit-info` about 12, `AGENTS.md` 2). It's one design section
  (§2 and §3), and any split would be serial on the same two files.
- milestones: M2
- owns:
  - tests (test-writer, T1): `tests/test-kit-info-tidy.sh` (new), with tasks.md T1's cases, all with `--no-sessions`,
    on both mocks:
    - linked worktrees: fresh and stale (`touch -d @<epoch>` on the per-worktree `HEAD` and `index`), dirty (first
      three names, then `...`), locked with a reason, prunable, detached;
    - branches: `worktree-*` held by the base, by `refs/remotes/origin/<base>`, and by a `<prefix>` branch; unmerged;
      a `<prefix>` branch merged into the base; under D-4 A, a `<prefix>` branch only another `<prefix>` branch holds,
      listed as `kept: unmerged`; a user branch that must not be listed;
    - each row's fields and verdict, and the summary line in both forms;
    - `--days 0` and `--days 3650` accepted; `--days -1`, `--days x` and `--days 3651` exit 2 with the usage line,
      including from outside any kit root;
    - a workspace repo with an unreadable `.git` exits 1, names the repo, and the other repo still lists;
    - outside a kit root it refuses as `kit-info repos` does (exit 2);
    - run from inside a linked worktree, that worktree is `kept: this checkout`;
    - `kit-info --help` lists `tidy` and its three flags.
  - code (implementer, T2):
    - `lib/tidy.sh` (new): the per-repo walk (design §2), holders in R2's order (as D-4 answers), ages from
      `KIT_TIDY_NOW` or `date +%s`, the verdict table (design §3), the listing and the summary, and
      `GIT_OPTIONAL_LOCKS=0`.
    - `bin/kit-info`: `tidy` in the dispatch, with `cmd_tidy` parsing flags before `kc_trust_prime_here`; a
      `# shellcheck source=../lib/tidy.sh` line and the source; the header line
      `kit-info tidy [--days <n>] [--no-sessions] [--script]` with its description, inside the comment block.
    - `AGENTS.md`: the `kit-info` `sed -n` range (`3,33` becomes `3,<last>`), and one line saying `kit-info tidy` is
      read-only and its script is the user's.
- locked tests to run before committing: `tests/test-kit-info*.sh`, `tests/test-contract.sh`,
  `tests/test-kit-health-precommit.sh`, `tests/test-slots-kit-info.sh`, `tests/test-tools-check.sh`,
  `tests/test-pipeline-isolation.sh`, `tests/test-clean.sh`
- deps: none (D-4 answered)
- risk: medium. `bin/kit-info` serves every kit, two locked tests pin its `--help` range against AGENTS.md, and the
  holder logic decides what the script may later delete.

### T4: Sessions (tasks.md T3 + T4)
- verify: `bash tests/test-kit-info-tidy-sessions.sh && bash tests/test-kit-info-tidy.sh && agent-verify fast`
- goal: the listing shows `claude agents --json --all --cwd <root>`'s sessions (id, name, state, age, stale by R3), or
  `sessions: not checked: <why>`, and never reads `~/.claude/`
- requirements: R7, R5 (the sessions count), D-1 A
- size: M (test about 150, code about 50)
- milestones: M2
- owns:
  - tests (test-writer, T3): `tests/test-kit-info-tidy-sessions.sh` (new), with tasks.md T3's cases:
    - a stub `claude`, written by the test into `$WORK/bin`, answers with two sessions, one stale and one fresh, with
      `startedAt` in ISO 8601 and in epoch milliseconds (computed, never a literal);
    - the stub records its arguments (exactly `agents --json --all --cwd <kit root>`) and that stdin was `/dev/null`;
    - each failure gives `sessions: not checked: <why>` and exit 0: no `claude` on PATH, exit 3, a sleep past
      `KIT_TIDY_SESSIONS_SECS=1`, `{}`, and plain text;
    - `--no-sessions` never calls the stub;
    - a mode-000 `$HOME/.claude/jobs/x/state.json` is never opened: exit 0, and no message names it;
    - both mocks.
  - code (implementer, T4): `lib/tidy.sh` (design §5: `timeout "${KIT_TIDY_SESSIONS_SECS:-20}"`, stdin `/dev/null`,
    stderr dropped, the `jq -e` shape check, four fixed reasons, ISO and epoch-ms `startedAt`, anything else ages `?`,
    and the header line saying where sessions come from).
- locked tests to run before committing: `tests/test-kit-info-tidy.sh` (T2's, now locked), `tests/test-clean.sh`
- deps: T2 (`lib/tidy.sh`)
- risk: low to medium. It calls an external CLI whose JSON may change shape. The shape check and the "not checked"
  fallback contain that, and it touches no credential file.

### T6: The script and the read-only rule (tasks.md T5 + T6)
- verify: `bash tests/test-kit-info-tidy-script.sh && bash tests/test-kit-info-tidy-readonly.sh && bash tests/test-kit-info-tidy.sh && bash tests/test-kit-info-tidy-sessions.sh && agent-verify fast`
- goal: `kit-info tidy --script` prints design §4's action script (remove, prune, `del_branch`, session comments, the
  nothing-to-clean form), and no form of `tidy` changes anything in the repo
- requirements: R8, R9, R10, R11, R12, R13
- size: L (tests about 330 over two files, code about 110). The script and its property tests are one design section,
  and any split would be serial on `lib/tidy.sh`.
- milestones: M2
- owns:
  - tests (test-writer, T5), on both mocks:
    - `tests/test-kit-info-tidy-script.sh` (new) covers:
      - the exact shape for one fixed repo: shebang, `set -euo pipefail`, the header with its `KIT_TIDY_NOW` date, an
        `echo` before each command, `del_branch`, the session comment, `Done.`, and the nothing-to-clean form;
      - `bash -n` on every generated script;
      - R11: at least 200 entries over at least 20 repos, seeded, reusing R12's repos, with D-4's answer in the
        forbidden set;
      - R12: at least 20 repos, the script run in place, with refs and worktrees compared to the listed verdicts and
        everything else unchanged;
      - a branch moved after the listing stops the script at `del_branch` with exit 1, and deletes nothing after it;
      - a worktree made dirty after the listing stops the script at its `worktree remove`;
      - paths with spaces and quotes.
    - `tests/test-kit-info-tidy-readonly.sh` (new) covers R13: at least 20 repos per mock (in the workspace mock,
      several repos per workspace so one call covers many). It takes a checksum of every ref, `git worktree list
      --porcelain`, `git config --list --show-origin`, each worktree's files, and `find .git -printf '%P %T@\n'`,
      before and after `tidy`, `tidy --script`, `--days 0` and `--no-sessions`. The runs with sessions use a stub
      `claude`.
  - code (implementer, T6): `lib/tidy.sh` (the script per design §4, `printf %q` on every path and name, absolute
    `<repo>`, R8's three steps in order per repo, R10's comments and empty form, and `--no-optional-locks` on every
    git call).
- locked tests to run before committing: `tests/test-kit-info-tidy.sh`, `tests/test-kit-info-tidy-sessions.sh`,
  `tests/test-clean.sh`
- deps: T4 (`lib/tidy.sh`; R10 needs its session list)
- risk: medium. It prints commands that delete branches and remove worktrees. R11, R12 and R13 are the guard, and the
  script never uses `--force`.

### T8: Health's `tidy` line (tasks.md T7 + T8)
- verify: `bash tests/test-kit-info-tidy-health.sh && bash tests/test-kit-info.sh && bash tests/test-kit-hooks-health.sh && bash tests/test-kit-health-precommit.sh && agent-verify fast`
- goal: `kit-info health` prints one `WARN tidy <repo>: <n> merged worktrees idle 7+ days: …` line per repo that has
  any, and nothing otherwise
- requirements: R15, R18
- size: M (test about 140, code about 35)
- milestones: M2
- owns:
  - tests (test-writer, T7): `tests/test-kit-info-tidy-health.sh` (new), with tasks.md T7's cases on both mocks:
    - two merged, clean, unlocked worktrees idle 8 days give exactly one `WARN tidy` line naming 2;
    - each of these gives no `tidy` line: idle 6 days, dirty, locked, unmerged, or a stale branch with no worktree;
    - with no linked worktree, health's output is the same with `KIT_TIDY_NOW` far in the past and unset, dropping
      the disk and tool lines as `tests/test-kit-health-precommit.sh` does;
    - a recording `claude` stub is never called;
    - a `WARN tidy` never makes health exit 1.
  - code (implementer, T8): `lib/tidy.sh` (`tidy_health_count <repo> <main>`: R8 step 1's candidates at 7 days,
    cheap checks first, prints nothing on a read failure); `bin/kit-info` (`cmd_health`'s per-repo loop calls it after
    the `tree` line).
- locked tests to run before committing: `tests/test-kit-info*.sh`, `tests/test-kit-hooks-health.sh`,
  `tests/test-kit-health-precommit.sh`, `tests/test-contract*.sh`, `tests/test-hawthorne-preflight-stamp.sh`,
  `tests/test-hawthorne-heartbeat-notes.sh`, `tests/test-moab.sh` (slow; `fast` runs it too)
- deps: T6 (`lib/tidy.sh`), T2 (`bin/kit-info`)
- risk: medium. Health runs in every kit and in `moab preflight`. A locked test compares its output with a pinned copy,
  and every scratch worktree there is fresh, so no line should appear.

### T10: The background-hygiene rule (tasks.md T9 + T10)
- verify: `bash tests/test-core-rules-background.sh && bash tests/test-hawthorne-session-env.sh && bash tests/test-install-rules.sh && bash tests/test-steps-docs.sh && agent-verify fast`
- goal: `rules/CORE-RULES.md` gains `## Background work` after `## Status`: wait for notifications, Monitor only
  what nothing notifies, stop what you started, and leave cleanup to the user through `kit-info tidy --script`
- requirements: R16, D-2 A
- size: M (test about 60, rule about 10)
- milestones: M2
- owns:
  - tests (test-writer, T9): `tests/test-core-rules-background.sh` (new). The section comes after `## Status` and
    before any later heading, and is at most 10 lines. It names Monitor, notification, "stop", and
    `kit-info tidy --script`. A scratch install, built as `tests/test-install-rules.sh` builds one, still puts
    CORE-RULES.md last.
  - code (implementer, T10): `rules/CORE-RULES.md` (one section, four bullets, design §7). It names the action-script
    directory only as Copy-ready steps does, through `{{ACTIONS_DIR}}` or not at all, never the literal path:
    `tests/test-steps-docs.sh:146` refuses that literal anywhere in the file. It adds no step block, since
    `steps_lint` reads the whole file (`:117`). `## Status` keeps its "Copy-ready steps" mention (`:156`).
- locked tests to run before committing: `tests/test-steps-docs.sh`, `tests/test-hawthorne-session-env.sh`,
  `tests/test-install-rules.sh`, `tests/test-pipeline-rules.sh`, `tests/test-install.sh`, `tests/test-clean.sh`
- deps: none
- risk: low. Every agent loads this file, so it stays short. It's a `RISK_PATHS` "rules" path, so the change report
  flags it.

### T11: Release notes and the full check (tasks.md T11)
- verify: `agent-verify full`
- goal: `release-notes.md` names the new command, its flags, the health line, the rule and the known limits, and the
  stage branch passes `tests/run.sh` (shellcheck ran) and `agent-verify full`
- requirements: R20, R18, R19
- size: S (about 50 lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it): `docs/specs/core-0-7-0-tidy/release-notes.md` (new), in
  core-0-7-0-status' layout (`## CHANGELOG lines`, `## Test files`, `## The user's locked edits` (none),
  `## The user's steps` (none), `## Known limits`). It names:
  - `kit-info tidy`, `--days`, `--no-sessions`, `--script`, and that tidy and `--script` write nothing;
  - the health WARN line;
  - CORE-RULES.md's `## Background work`;
  - D-4's answer;
  - the six new test files;
  - known limits: squash merges read as unmerged, sessions depend on `claude agents --json`, sessions listed from a
    linked worktree are only that worktree's, and dead locks are listed, not unlocked.

  No `## Unreleased` heading (R54, `tests/test-release-files.sh`). `agent-verify full` runs in the background (about
  15 minutes or more), and the summary line goes in the hand-off with no "NOT RUN" line.
- deps: T8, T10 (and so every id)
- risk: low. It's docs only. The full run is the stage's last check before the review.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | L | - | M2 | kit-info tidy: walk, holders, ages, verdicts, listing, dispatch and help (tests T1 + code) |
| T4 | M | T2 | M2 | Sessions from claude agents --json, or not checked (tests T3 + code) |
| T6 | L | T4 | M2 | The --script action script and the read-only property (tests T5 + code) |
| T8 | M | T6 | M2 | Health's WARN tidy line (tests T7 + code) |
| T10 | M | - | M2 | CORE-RULES.md Background work section (tests T9 + rule) |
| T11 | S | T8,T10 | M2 | Release notes and agent-verify full |

Points (S=1, M=2, L=4): 15. Critical path: T2 → T4 → T6 → T8 → T11, 13 points, about 4.2 h of the 4.8 h task estimate
(Needs attention 1). T10 is the only task off the chain.

## DAG

```mermaid
graph TD
  T2[T2 listing, tests T1] --> T4[T4 sessions, tests T3]
  T4 --> T6[T6 script and read-only, tests T5]
  T6 --> T8[T8 health line, tests T7]
  T10[T10 Background work rule, tests T9]
  T8 --> T11[T11 release notes, full]
  T10 --> T11
  D4{{D-4: prefix branch held by a prefix branch}} -.-> T2
  D4 -.-> T6
  D4 -.-> T8
```
