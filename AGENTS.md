# AGENTS.md — agent-kit-core

Read by Claude Code (via CLAUDE.md), Codex and other agents working on the core itself. What the core is, its layout
and how to release it are in README.md; the adapter contract is ADAPTER.md.

## Where you are

- **In this repo** (the source): change things here, add tests, check a release with `tools/release-check.sh` and build
  it with `tools/make-release.sh`. Never push, tag or publish; the user does.
- **In a kit's `core/` directory** (a vendored release): never edit it. `core-check.sh` fails the kit's checks if you do,
  and the next sync throws the edit away. Make the change in this repo, release it, and sync the release into the kit.
  A fix the kit needs today goes in the kit's adapter if the contract allows it; otherwise say so and stop.

## Rules for changes

- **Nothing kit-specific.** The core never names a kit, a person, an employer, an internal tool, a host or an account id.
  Everything a kit differs on is an adapter key (ADAPTER.md lists them all) or an adapter function. `tests/test-clean.sh`
  checks the words it knows; it can't know them all, so read what you write.
- **The adapter is parsed, never sourced.** `lib/adapter.sh` reads `kit/adapter.conf` once when it's sourced, caches
  every key, and `ka_val` reads a value without a subshell. Hooks run on every tool call, so keep them free of
  subshells per key. A kit's functions (`adapter.sh`) only ever run in a child bash, through `ka_call`.
- **A kit can only add to what a run may never do.** The core's forbidden list comes first, then `OVERLAY_FORBIDDEN`.
  `PROTECTED_PATHS` joins the run's own controls. A broken pattern, or a guard hook that can't run, refuses
  everything and makes `kit-info health` FAIL. Keep both of those fail-closed.
- **A forbidden-command change needs a case on both sides** in `tests/test-contract.sh`, like any guard. Commit
  messages that merely mention a command must keep passing; the command-position part of `HW_C`
  (`lib/hawthorne/policy.sh`) is there for that.
- **Moving roadmap rows between version headings also moves their seed targets** in
  `docs/specs/core-0-7-0-backlog/seed.tsv`, or `tests/test-backlog-seed.sh` turns main red and preflight refuses the
  next stage. Run that test after any roadmap move or backlog retarget, before committing (B-78).
- **New adapter keys** get a default, a row in ADAPTER.md, a case in `tests/test-kit-info.sh`, and a value in at least
  one mock kit. An unknown `{{KEY}}` in a template is an error, so a renamed key can't ship silently. A new `AGENT_*`
  or `SKILL_*` key also needs a row under MIGRATION.md's "Renamed commands" (marked when it isn't a rename):
  `tests/test-migration.sh` treats every such key as a renamed command.
- Each `bin/` script's header comment doubles as its `--help` (`sed -n`: `hawthorne` `2,30`, `kit-status` `2,44`,
  `kit-info` `3,39`, `kit-metrics` `3,18`, `moab` `2,24`, `agent-verify` `3,20`). Adjust the range when the header changes length.
- **`kit-info tidy` (`lib/tidy.sh`) is read-only:** it writes nothing in any repo, and its `--script` output is the user's
  to read and run, never an agent's.
- **A review's fix round gets its own review** before the merge when it touches a guard, a hook or the installer.
  Fix rounds there have loosened what they fixed more than once (a pre-commit fix that failed open, a glob bound copied
  into e2e discovery, guard rounds that each found new spellings), so budget one more round per review.
- **A fix round's brief forbids changes beyond the findings it names.** Removing a condition widens a claim: in
  0.8.0's release review, an implementer widened a claim beyond its finding, and it took rounds r3 and r4 to undo.
- **The lead reads each fix round's diff before its review, and every round compares the head with main** as well as
  with the last round. In core-0-9-0, a fix capped run-file numbers at 1e9 and so the budget never ended a run, with
  every test passing (S2); another let through a value main refused, which only r3's whole-branch check found (S7).

## Kit hooks (`hooks/kit-*.sh`, `hooks/kit-hooks.json`, `lib/kit-*.sh`)

Three hooks a kit installs into its own settings: `kit-guard-bash.sh` (PreToolUse Bash: production, destructive-DB,
snapshot and `.env` rules), `kit-guard-tests.sh` (PreToolUse edits: protected test files) and `kit-require-verify.sh`
(Stop: the verify-stamp gate). `hooks/kit-hooks.json` is the registry the kit's installer and `kit-info health` read.
`lib/kit-common.sh` holds checkout scope, changed source, the stamp and policy files; `lib/kit-rules.sh` holds the
built-in rule lists and the matching.
- **Fail-closed.** A broken rule or policy line, or a hook that can't run, refuses; it never allows.
- **Kits only add.** The built-in lists always apply; adapter keys and policy files append to them and nothing
  removes, narrows or switches one off.
- **The guards block on failure.** The registry gives `shell-guard` and `test-guard` `"onFailure": "block"`, and the
  installer writes it into each guard's hook object, so a guard that can't start, crashes or times out blocks the call
  (Claude Code v2.1.295 or later; an older one ignores the field). No other hook has it. A bad value refuses the whole
  install, and `kit-info health` WARNs on an installed guard without it. Keep a guard's cost bounded anyway, or refuse
  oversized input before any pattern runs, as `kit-guard-bash.sh` does (today only while `VERIFY_STAMP_TRUSTED` is set).
- **A rule that re-reads text past a limit reuses the main reading, never re-derives it.** 0.8.0's raw-text fallback
  past the depth limit took three fix rounds, each finding a spelling the main reading refuses and the fallback missed
  (a brace after `$$`, a brace before the key, a quote-split `++`). B-115 holds the structural alternative.
- **Tests (D-1, R45).** Existing test-suite files are locked: new cases go in new test files. Mocks take
  additions only. The lock covers every test file on the branch's HEAD, not only main's, so a fix to a test written
  earlier the same night goes in another new file, never a `git reset` to edit the committed one (a branch that did
  that can't be merged). An approved edit to a locked test is the user's, made at the check-in before the night that
  needs it.
- **Locked fixtures move with ordinary changes.** A new adapter key needs one added line in each of
  `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`, and an edit to any `agents/*.md` or
  `skills/*/SKILL.md` source moves its sums in `tests/fixtures/render-0.4.0.sha256`. Both are locked, so the plan names
  the fixture edit and the user makes it at the check-in before the stage. Before asking for a locked edit, recount it
  against every test file on the branch's HEAD, a fix round's new tests included.

## kit-status (`bin/kit-status` → `lib/status/`)

`kit-status` dispatches; `store.sh` holds paths, the lock, and safe reads and writes; `write.sh` has `init`/`sync`/`set`/`mark`;
`decisions.sh` the log; `backlog.sh` the backlog (`kit-status backlog`, `docs/specs/backlog.md`: `bl_parse` is its one reader); `render.sh`, `check.sh` and `report.sh` the outputs. The arithmetic is jq (`view.jq`: DAG,
critical path, forecast, next action; `render.jq`; `report.jq`), because it's date maths and graph walking. Every output
starts from `view_json`, so screens, checks and reports can't disagree.
- **State is `.agent/status/<slug>.json` in the main checkout, not next to the spec.** If it were tracked, it would dirty
  the tree the ship skill needs clean and differ by branch. `decisions.md` is tracked and can sit on a ship branch, so
  `spec_cat` reads the live copy and `dec_write_guard` refuses a write that would fork it.
- **`decision add` files into the branch that's checked out.** Campaign briefs belong on main: after filing spec
  briefs on a ship branch, switch back to main before filing a campaign brief.
- **`--check` reads a review's line 1 as `^approve`.** A reviewer briefed by hand still writes the reviewer agent's
  verdict words (`approve`, `fix-needed`, `spec-question`; `agents/reviewer.md`), or `--check` reports a mismatch.
- **Linked worktrees read but never write** (`require_writable`): the lead records what agents report.
- **`--check` relies on subjects** (`feat(<task-id>)`, `test(<task-id>)`), because worktree branches get deleted after
  merging. Kits' agents must keep those subjects.
- **Passing text:** kits' guards scan command lines, so briefs and reasons that name a deploy command or env file go
  through `--file`, `--answer-file` and `--reason-file`. Test fixtures hit this too; edit them with the file tools.
- **Briefs filed later are linted now.** A brief written in a worktree for the lead or the user to file later must
  pass `dec_lint` (`lib/status/decisions.sh`) before the hand-off, or `decision add` refuses it at the user's step.
  Write the format's labels in full: "If it turns out wrong:", not "If wrong:". While `ship/<slug>` holds the live
  `decisions.md`, filing happens on that branch in the main checkout, so a lead whose own worktree has it checked
  out detaches first (`git switch --detach`) to free it.

## Hawthorne (`bin/hawthorne` → `lib/hawthorne/`, `hooks/`)

`run.sh` owns the state in `.agent/hawthorne/run-<ts>.json` (rendered to `.md` after every change) and what the lead
asks and tells it. `overlay.sh` handles the dry run, overlay and approval, `session.sh` the launcher and supervisor,
and `report.sh` the morning report. `policy.sh` says what a run may never do, and the two hooks share it.
- **The script owns anything that must hold when the model doesn't:** retry counts, stop conditions, the reversibility
  floor on decisions, the report. Keep it that way. A new rule goes in the script or a hook, and the skill only says
  how to use it.
- **`hawthorne-gate.sh` and `hawthorne-guard.sh` exist only in a run's overlay,** never in a kit's settings. Allow rules
  can't beat `ask` rules, so the gate (`PermissionRequest`) is what answers prompts. It doesn't fire for background
  subagents (their calls are denied), so only one foreground task runs at a time. `dontAsk` denies before the hook
  runs, so the run uses `--permission-mode auto`. Don't "fix" either without re-probing Claude Code.
- **Nothing in the core can turn a run's sandbox off.**
- **Never continue a subagent with SendMessage during a run.** It resumes in the background, where its permission
  prompts are denied and its commit fails. Start a fresh foreground agent for any follow-up.
- **Check an option against the locked tests before deciding it.** An option that needs a locked test changed can't
  land in the run that decides it (only the user edits a locked test, at a check-in). Park it, naming the locked edit,
  rather than deciding it and shipping the old behaviour as a known limit.
- **How a task's agents hand over.** The implementer fast-forwards the test-writer's branch first (`git merge --ff-only
  <its branch>`), and only the implementer's branch merges into ship. Brief every agent to commit before it reports: a
  handback can end it first. The lead runs `full` and the change report itself and writes the evidence; a verifier
  told to run `full` was cut off at its handback, one told not to ran fine.
- **What the lead's briefs say** (core-0-9-0): test-writers, like implementers, don't run agent-verify (one spent 30
  of its 57 minutes in `fast` for the Stop hook, proving nothing); a reviewer's refused command ends that line of work,
  never a retry in another form, and the committed tests are how it exercises a guard. Start each review beside
  `full`, and run `full` once per reviewed head. A locked edit that is red until a task lands fails every `fast`
  before it, so that task goes first.
- **The lead never `cd`s into an agent's worktree** in a command of its own: the session's directory moves there, and
  `hawthorne` and `moab` then refuse to record (S9 lost its first lead session to it).
- **A run-file field the lead can write never reaches bash arithmetic or a `test -gt`** in the supervisor, the hooks
  or the report: bash runs a command substitution inside an array subscript there, outside the sandbox. Check for
  digits first (`hw_int`, `lib/hawthorne/run.sh`), and test with epoch-sized times, which small fake clocks hide.
- In a multi-repo workspace, every git step (tree, base, refs, task branches, cleanup, morning actions) is per repo.
  Test both shapes: `tests/mocks/web` and `tests/mocks/workspace`.

## Moab (`bin/moab` → `lib/moab/`, `skills/moab/`, experimental)

`campaign.sh` parses `campaign.md` (headings and bullet labels, so the template's must stay), lints it and owns the state
in `.agent/moab/<campaign>/campaign.json` and the journal. `stage.sh` prepares a stage (Hawthorne's init with `--only`,
`--ship`, `--from` and `--campaign`), runs preflight and wraps `hawthorne start|stop|resume`. `checkin.sh` has the
check-in, status and close. `view.jq` is the one view that `moab status`, the check-in and `kit-status campaign` share.
- **There's no Moab runner.** A stage is a Hawthorne run, so every Hawthorne rule holds; Moab only adds what spans
  nights. The script, not the skill, enforces the locked defaults: one stage a night, a check-in unless the last night
  was clean (at most 2 nights in a row), preflight before every start, approval of `campaign.md` as it is now.
- **The user's commands refuse inside Claude Code** (`approve`, `preflight`, `start`, `resume`), and Hawthorne's
  forbidden list stops a run's lead from running any of the user's Moab commands. The lead may only use `journal`,
  `exit` and `status`.
- **Preflight never forces.** It fast-forwards the base and merges it into a stage branch without a checkout; a
  conflict is a FAIL listing the files.
- **A stage's plan and decisions are committed on main before prep.** Hawthorne's init reads `plan.md` from
  the stage branch named by `--ship` first (B-107), then `ship/<slug>`, main and the base. Still commit them on main
  first: committed on the stage branch and copied to main, they make preflight's merge conflict on any file both sides
  appended to (`backlog.md`), unless main is merged into the stage branch by hand before start.
- **A stage's review is named after the stage branch:** the run reads `.agent/review/ship/<campaign>-s<n>-<slug>.md`,
  not `ship/<slug>.md`, and with no file there the spec finishes without a review, saying so in one line. Give the
  reviewer that exact path.
- `tests/test-moab.sh` runs a three-stage campaign with a fake clock (`MOAB_NOW`) on both mock kits. It's slow
  (several real Hawthorne runs); keep new cases inside the existing nights where you can.

## agent-verify (`bin/agent-verify` → `lib/verify/`, `lib/stacks/`)

`bin/agent-verify` is the driver. It owns the runner (one line per step, full logs on disk), SKIP, the test evidence
check and the verify stamp the Stop hook reads. The stacks it knows (`lib/stacks/`) are modules; the module protocol
lives in ADAPTER.md, so read it before adding one.
- **Nothing kit-specific.** A kit changes what runs through config and adapter keys, never by editing the driver.
- **Tests call the core's copy by path** (`$CORE/bin/agent-verify`), never one found on PATH, so they hold in a kit's
  vendored `core/` too.
- **`agent-verify fast` and `full` take about 27 to 35 minutes each here** (`fast` always runs `tests/run.sh`), past the
  600 s foreground limit of an agent's shell: start them in the background and wait, rather than letting one time out
  mid-run. A run keeps all 8 cores busy, so never run one beside another test run.

## Install, enable and release (`tools/`, `lib/install/`, `templates/`)

- **`tools/kit-install.sh`** puts the kit next to this core on the user's machine. Every check runs before the first
  write, so a refusal changes nothing. Never run it for real: tests run it under `tests/lib.sh`'s throwaway `HOME`, with
  stubs first on PATH.
- **`tools/kit-enable.sh`** turns the kit on in a repo or a workspace. It writes only what's missing, never overwrites
  or deletes a file, and never commits. Tests run it on scratch repos in `$WORK`.
- **`tools/release-check.sh`** builds the release from a scratch clone of `HEAD`, syncs it into a scratch copy of
  `tests/mocks/web`, installs it under a scratch `HOME` and enables a scratch repo. It writes nothing outside its
  scratch directory. Its sync runs the release's whole `tests/run.sh`, so start it in the background; `tests/run.sh`
  never runs it.
- **`tools/agent-eval.sh`** runs agent eval sweeps on the tasks in `tools/eval/tasks/`. Only the user starts `run`: it
  spends money, and it refuses inside Claude Code and Hawthorne runs. Agents may use `list`, `size` and `compare`.
  `tools/eval/tasks/` and `tools/eval/grade-lib.sh` must not change between a baseline and the sweeps compared with it.
  A new test of it puts a CLI stub first on `PATH` and stops if that stub isn't the one found.
- **Run release-check once by day on the release's base, before the release night,** so a test that fails only in its
  scratch kit is found while it can still be fixed (S9 found one at release time, B-274).
- **Build the tarball once, after the last review round.** `tools/make-release.sh` won't overwrite an existing
  `dist/` tarball of the same version without `--force`, so a tarball built before a fix round stays in `dist/`, stale.
- **Release notes list test files from the diff,** never from memory: `git diff --name-only <last release commit> HEAD
  -- tests/` (not `main`, once main holds the work), checked again after every fix round, whose new tests are the ones
  missed.

## Traps

- Under `pipefail`, `cmd | grep -q` fails when grep exits early (SIGPIPE). Capture first, then grep. And
  `x=$(fn_that_dies)` doesn't stop the script: write `|| exit 2`.
- `while …; done < <(cmd)` hides `cmd`'s failure, even under `set -e`: the loop just runs zero times. In a guard, hook
  or check, capture first (`x=$(cmd) || fail`), or read through process substitution that ends with an exit sentinel
  the reader checks, and refuse when it's empty but shouldn't be. Not a temp file: another process can unlink it
  before the read, which reads as empty. Diagnostics go to stderr: a warning printed to stdout inside a redirected
  block ends up in the file.
- More guard traps from core-0-9-0's reviews: a loop reading a here-string runs zero times when bash can't make its
  temp file, so end it `done <<<"$x" || return 1` and make the body end in status 0. A subshell that answers by exit
  status needs its own status for "no match", since bash exits 1 on a fatal error. Test `-f` with `-x`: a directory is
  executable. A failed `ka_get` is a refusal, never an empty list.
- Prefix every local in a sourced shared lib (`_sft_tl`, not `tl`): an unprefixed name made `shellcheck -x` flag
  SC2178, SC2128 and SC2153 in locked tests that use it otherwise, so `tests/run.sh` failed with every verify file
  green. Implementers run `tests/run.sh`'s whole shellcheck list, not only their own files.
- A guard or check that lists files never relies on a shell glob: `noglob` (or `SHELLOPTS`) turns it off, and
  `*` skips names starting with `.`. List with `find … -print0`.
- Before a new test file's first commit (the test guard locks it after): mode 100755 (`git ls-files -s`),
  `shellcheck -x -S style` clean from the repo root, and no run of twelve digits, which `tests/test-clean.sh` refuses
  (write `touch -d @<epoch>`, not `touch -t`). Review files, briefs and docs hit the same check: quote a twelve-digit
  name as `<twelve digits>`.
- A committed test can't be fixed on its branch, so prove a new test red, then green against the real fix, before its
  first commit. Call `code <name> <want>` with two arguments (it reads `$rc` itself: core-0-9-0 S5 shipped 20 checks
  comparing rc with rc) and see each exit check fail once. Give a time limit a wide margin (30 s for 1 s of work).
  A broken committed test is redone from a fresh worktree, its assertions in a new file, the old branch left unmerged.
- `tests/test-clean.sh` refuses any email address outside `@example.(invalid|com|org)` and `@anthropic.com`, in every
  tracked file, `decisions.md` included. Run it before committing a new test file, and in a brief write such a value
  as `ops at host.invalid`.
- Feed large JSON to jq on stdin, never through `--argjson`, which breaks past 128 KiB (one argument's limit). And a
  fix round that merges two independent checks into one `elif` drops the second: keep them independent.
- `tests/run.sh` also runs inside a kit, on the vendored copy, where the core is a plain directory in someone else's
  repo. Tests must not need this repo's git history.
