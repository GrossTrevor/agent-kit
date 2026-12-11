# core-0-8-0-review: plan

C-27, IA-6.1 and IA-11.1 (backlog B-6, B-7, B-8), for Moab campaign core-0-8-0's stage S4: one unattended Hawthorne
night, 10 h budget, one foreground task at a time (campaign D-1 A, roadmap-1-0 D-5 A). The stage depends on S1 only, so
`ship/core-0-8-0-s4-core-0-8-0-review` is cut from main (`1003257`, S1 merged). Inputs: requirements.md (R1-R18,
milestones M1 and M2), design.md (§1-§11), tasks.md (T1-T11), pinned-text.md, campaign.md (S4's exit criteria).
`kit-status decision list core-0-8-0-review` has no decisions, and none of the repo log's decisions (D-1 to D-9, all
decided) bears on this spec.

**By day:** T2 is committed (`c2227b5`). T1 is the user's locked edit, `.agent/actions/10-s4-t1-locked.sh`, which
applies `.agent/actions/10-s4/t1-locked.patch` and commits it as `test(T1)`. **The night runs T4, T6, T8, T10 and T11.**
Each night task folds in its test-writer box (Needs attention 12).

Every line reference below is to `c2227b5`. Every test file there was recounted: 363 files under `tests/`, 321 of them
`tests/test-*.sh`. T1's patch was applied to a scratch copy of `c2227b5`. Ten locked tests then passed, each with
`# fail 0`:
- T1's own verify: `test-pipeline-agents`, `test-pipeline-skills`, `test-pipeline`, `test-pipeline-isolation` and
  `test-kit-info`;
- `test-pipeline-specs-untracked`, `test-kit-health-precommit`, `test-kit-hooks-health`, `test-tools-check` and
  `test-slots-kit-info`.

## Open questions

None. The spec has no open decisions, and no locked edit is needed beyond T1 (see the pre-scan). The plan settles the
spec's mistakes below as constraints on tasks. None of them changes a requirement.

## Needs attention

1. **No blocker. T1 must be committed before `moab prep`.** Every night task's `fast` run needs T1:
   - `tests/test-kit-info.sh` compares `kit-info --json` with `tests/fixtures/kit-info-full.tsv`, which lacks the three
     keys until T1 adds them;
   - `tests/test-pipeline*.sh` refuse the new `{{SECOND_OPINION_*}}` names until T1's `ADDED_080` lines are in.

   T1 passed on a scratch copy (above). No other locked edit was found: the pre-scan lists each night task's files
   against the locked tests that read them.
2. **design §7 is wrong about `hw_rule_problem`. T10 calls `hw_forbidden` (`lib/hawthorne/policy.sh:391`) instead.**
   `hw_rule_problem` (`lib/hawthorne/overlay.sh:192-224`) checks a *rule body* for the overlay. Its `:195` refuses any
   `"`, so the default `codex exec "<prompt>"`, filled as `codex exec "x"`, would print
   `REFUSED shell syntax doesn't belong in a rule`.

   That would add a row at the defaults on both mocks. It would break R8 and the locked
   `tests/fixtures/hawthorne-overlay-0.5.0.txt` comparison (`tests/test-contract-fold.sh`). It would also add the kit's
   guard and the deny rules, which R7 doesn't ask for.

   R7 says "against what a run never does", and design §7's row text is `a run never does this: …`. That is
   `hw_forbidden` alone. Probed here on both mocks' adapters:
   - `codex review --base main` and `codex exec "x"` pass;
   - `claude -p "x"` and `claude -p x` give "starting another Claude session".

   T11 lists the narrower check as a known limit: a second opinion that only the kit's guard blocks gets no dry-run row.
3. **T10 drops ADAPTER.md, so it depends on T1 and T2 only.** T2's `SECOND_OPINION_CMD` row (`ADAPTER.md:287`) already
   says "In a Hawthorne run, a command that starts another Claude session is refused, and the dry run shows it as
   REFUSED". R17 doesn't name the dry run. Without ADAPTER.md, T10 shares no file with T4, T6 or T8, so a park in that
   chain doesn't block it.
4. **The verify lines change in three ways from tasks.md:**
   - **`agent-verify fast` is dropped** from T4's, T6's, T8's and T10's lines. The run's loop runs the verify line, then
     `agent-verify fast`, on the ship branch (`skills/hawthorne/SKILL.md:137-139`). Leaving it in runs `fast` twice,
     about 38 minutes a task.
   - **T11's `agent-verify full` becomes `bash tests/test-clean.sh && bash tests/test-release-files.sh`.** `full` runs
     at the finish, on the stage branch, by the lead (`SKILL.md:155`), as in S3.
   - **Locked tests are added** to the lines where a task's files are pinned: T4 `test-kit-health-precommit.sh`; T6
     `test-kit-info-notify-test.sh`, `test-tools-check.sh` and `test-release-files.sh`; T8 `test-verify-exit.sh`,
     `test-verify-stacks.sh` and `test-verify-kit-modes.sh`; T10 `test-contract-fold.sh` (the overlay fixture).
5. **T11's test-file command: `git diff --name-only main...HEAD -- tests/`, not `1003257 HEAD`.** Moab's preflight
   merges main into the stage branch if S3 lands on main first. `1003257..HEAD` would then list S3's four test files.
   `main...HEAD` diffs from the merge-base, so it gives this branch's own files either way. Before any merge of main, it
   is the same list as tasks.md's.
6. **T4's health block prints nothing when the keys are valid. It goes away from S3's hunk.**
   - **No PASS line.** `tests/test-kit-health-precommit.sh:968-1018` compares health's whole output, on both mocks at
     the defaults, with a pinned copy of `bin/kit-info`. So the new block prints only FAIL lines.
   - **Where it goes:** a new function, `health_second_opinion`, after `health_isolation` (`bin/kit-info:815-832`).
     One call goes in `cmd_health` after the FORECAST_WORKDAYS block (`:631-636`). S3 edits `:291`
     (`health_verify_keys`), so the hunks stay apart.
7. **T6's help header grows, and AGENTS.md's range moves with it, in the same commit.**
   - **Where the lines go:** the two verb lines go after `kit-info notify-test` (`bin/kit-info:36`) and before
     `# The adapter: …` (`:37`), which stays the header's last line.
   - **The ranges:** `:1042`'s `sed -n '3,37p'` and AGENTS.md:33's `` `kit-info` `3,37` `` both become the new range
     (`3,39` for two lines).
   - **No test pins `3,37` literally** (grepped). These read the range from the files, and pass only if all three agree:
     - `tests/test-kit-info-notify-test.sh:207-215`: AGENTS.md's range is `3,<last header line>`;
     - `tests/test-kit-info-bug-report.sh:335-338`: `--help` is the whole comment block from line 3;
     - `tests/test-tools-check.sh:313-322`: the range runs from `# kit-info ` to `# The adapter: `;
     - `tests/test-slots-kit-info.sh:380-389` and `tests/test-kit-hooks-health.sh:78-84`: it ends on the Exit line;
     - `tests/test-release-files.sh:107-121`: every range AGENTS.md names prints exactly `--help`.
   - **Leave alone** AGENTS.md's `` `agent-verify` `3,20` ``, which `tests/test-kit-info-verify-kit.sh:230` greps.
   - **What the verbs load:** `result-schema` and `result-check` source nothing from `lib/install/`.
     `tests/test-tools-check.sh` runs every other subcommand on a core whose `lib/install/tools.sh` only announces
     itself.
8. **T8 doesn't touch `bin/agent-verify`.** `run.sh` is sourced at `bin/agent-verify:151`. That is after `LOGDIR` is made
   (`:134`) and before any step, so the stale-file removal (R14) goes at `run.sh`'s top level, beside `: > "$WARN_FILE"`
   (`run.sh:13`). S3 edits `bin/agent-verify` in five places, so leaving it out removes that merge risk. More constraints
   on the writer, from the code:
   - **Every step is recorded.** `scan_step` (`run.sh:100-129`) is a step too, so it appends its row like `step`: a
     failed scanner is `fail` and the run goes on. A step the skip list skips returns before `STEPS` counts it
     (`run.sh:61`, `:104`), and it has no log. So the schema makes a step's `log` optional (T6), and the writer leaves it out
     for those.
   - **`diff` and `paths` never write.** `av_result` returns at once when `MODE` is `diff` or `paths`, and that
     includes a `fail_now` in those modes (R13's "write none").
   - **The summary** is the first line of what `fail_now` or `finish` prints, without the colour codes and the
     `  logs: …` tail. That keeps it one line, as the schema asks.
   - **A failed write** prints at most one `agent-verify: could not write <file>` line a run, on stderr. A target that
     is a directory, or a temp file it can't make, is a failure, and the writer never writes inside such a directory.
     The temp file sits in `LOGDIR`, so the `mv` is a rename.
   - **Locked harnesses source `lib/verify/*.sh` under `set -u`,** with only `MODE`, `LOGDIR`, `ROOT` and the flags
     set: `tests/test-verify-audit.sh:289-298`, `test-verify-stacks.sh:146-160`, `test-verify-stamp.sh:128-140` and
     `test-verify-core-self-values.sh:50-62`. So the new top-level lines read only `MODE` and `LOGDIR`, and every
     other variable as `${X:-}`. The writer prints nothing on stdout.
   - **No tool names.** `run.sh` must not name any tool or file that `tests/test-verify-exit.sh:34`, `test-verify-js.sh:175`
     or `test-verify-py.sh:170` grep for (`ws-graph`, `package.json`, `pyproject`, `pyright`, `mypy`, `uv run`,
     `pytest -q`). Comments count.
9. **Kit modes write no result file.** A kit mode execs the kit's script (`bin/agent-verify:74-78`, called at `:124` and `:157`), so
   the core never prints its last line, and R13 covers only modes that end in the core's `VERIFY <mode>:` line.
   tasks.md T7's "Each writes" list includes "a kit mode". There, T7 asserts that no `<kit mode>-result.json` is
   written. `audit`, `e2e` and `formal` end in `finish`, so they do write one. T7 covers `audit` on one mock.
10. **R14 holds as worded, with one gap. T11 lists it, and the lead files it as a follow-up.** Some runs exit before
    `LOGDIR` is made:
    - an unapproved config (`bin/agent-verify:127-130`);
    - not a git repo (`:122`);
    - an unknown mode or argument (`:104-111`).

    Those leave an earlier run's `<mode>-result.json` in place. It was written by a run that exited 0, so R14's
    property holds. But a reader could take it for the latest run. Removing it earlier needs `bin/agent-verify` (Needs
    attention 8) and a root before the trust check, so it is out of scope tonight. Nothing reads the file in 0.8.0.
11. **What T5 pins and T6 follows for `result-check`:**
    - **Problem lines** are `<path>: <reason>`, sorted, where `<path>` is jq-style: `.` for the root, else
      `.findings[0].severity`.
    - **R12's case** uses a scratch copy of the core with an edited `lib/result/schema.json`. No environment variable or
      flag points `kit-info` at another schema: that would be a way to make the check meaningless.
12. **Each test-writer box is folded into its implementer, as S3's plan and every earlier plan here did.** tasks.md's
    T3, T5, T7 and T9 write tests that fail until T4, T6, T8 and T10 land. Merged alone, each turns `fast` red, and the
    loop's verify would fail the task. The night has five tasks: T4, T6, T8, T10 and T11. Each keeps its tasks.md
    number. In each folded task:
    - the test-writer owns only the new test file and commits `test(<row id>): …`;
    - the implementer commits `feat(<row id>): …`.

    The Task index has the five columns the caller asked for, with no `tasks.md` column. So kit-status maps T4 to box
    T4 only. Boxes T3, T5, T7 and T9 match no plan task, and if they are ticked, `kit-status --check` notes them
    (`lib/status/check.sh:101`).
13. **The order is T4 → T6 → T8, with T10 on its own, then T11.**
    - `bin/kit-info` goes T4 → T6.
    - `ADAPTER.md` goes T6 → T8.
    - T8's test calls T6's `kit-info result-check`.
    - T10 needs only the keys (T1, T2).
    - T11 needs all four.

    The run takes them in tasks.md's order: T4, T6, T8, T10, T11. If T4, T6 or T8 parks, the tasks after it in that
    chain wait, but T10 still runs. No task is "+1 review": none touches a guard, a hook, the gate, `policy.sh` or the
    installer (design §8).
14. **`agent-verify fast` takes about 19 minutes here,** past the 600 s foreground limit. The lead starts it with
    `run_in_background` and waits for the notification.
    - **Order:** the verify line runs first, then `fast`. Two agent-verify runs never share a checkout
      (CLAUDE.local.md).
    - **Long lines:** T8's and T10's verify lines run several long tests (`test-contract.sh` runs a whole stubbed
      Hawthorne night), so they start in the background too.
15. **Words the run's guard refuses on a command line** (CLAUDE.local.md, journal S1): a path into `.kit/`, an env
    file's name, git's flag that skips hooks, the user's Moab commands, a cloud provider's name, and the Claude CLI's
    bare name as an argument.
    - **T9's test** writes `SECOND_OPINION_CMD=claude -p …` into a scratch adapter. It writes it with the Write tool,
      from inside the test script, and nobody greps for it on a Bash command line.
    - **T3's and T7's tests** write any `.kit/` or `.wskit/` file from inside the test script.
    - **The verify lines below** hold none of these words.
16. **Merging with S3** (`ship/core-0-8-0-s3-core-0-8-0-ratchet`, unmerged, `daf334e`):

    | file | S3 changes | this plan changes | overlap |
    |---|---|---|---|
    | `bin/kit-info` | `:291`, one line | T4: a new function after `:832` and one call near `:636`; T6: header `:36-37`, dispatch near `:1042`, the `sed -n` range | none |
    | `bin/agent-verify` | header `:11-13`, `:50`, `:54`, `:104`, after `:111`, `:165` | none (Needs attention 8) | none |
    | `ADAPTER.md` | `:113-181` (Verification, Stack modules) | T6, then T8: a new `### Results` section before `### Pipeline templates` (`:279`) | none |
    | `lib/verify/stacks.sh` | the step hook (`av_ratchet_step` through `step`) | none; T8's `step` records it | none textually |
    | `docs/specs/backlog.md` | B-97 to B-101 | the lead's entries, if filed on this branch | **yes: ids** |

    - **After both merge,** a step S3 holds with WARN is recorded `ok`, because its `step` returns 0. That is the right
      verdict.
    - **The backlog ids clash.** main and this branch stop at B-96, and S3's branch holds B-97 to B-101. Entries the
      lead files tonight on this branch would reuse B-97 onward. So tonight the lead lists them in release-notes.md's
      Known limits and in the morning report, and files them on main after S3 merges. Or the lead checks
      `git log main..ship/core-0-8-0-s3-core-0-8-0-ratchet -- docs/specs/backlog.md` first, as CLAUDE.local.md says for
      decisions.
17. **e2e: no e2e task.** `kit-info slots e2e` gives the kit's Playwright slot (`agent-verify e2e`, `npx playwright
    test`), which is for UI journeys and HTTP endpoints. This spec changes command-line tools (`kit-info`,
    `agent-verify`, `hawthorne dry-run`) and docs. It has no UI journey and no HTTP endpoint. Each new test drives
    `$CORE/bin/kit-info`, `$CORE/bin/agent-verify` or `$CORE/bin/hawthorne` end to end, on scratch copies of both mocks.
18. **For the backlog** (the lead files them; T11 lists them under Known limits), beyond requirements.md's "Out of
    scope":
    - the stale result after an early exit (Needs attention 10);
    - the dry run checks only the forbidden list (Needs attention 2);
    - kit modes write no result (Needs attention 9).

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

Recounted on `c2227b5`, with T1's patch applied to a scratch copy: 363 files under `tests/`, 321 of them
`tests/test-*.sh`. This repo's `PROTECTED_TESTS` locks every `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and
`tests/stub-claude.sh`, and the run's test guard locks `tests/*`. None of the four new test files exists yet. No test,
mock or fixture names `result-check`, `result-schema`, `lib/result`, `-result.json` or `SECOND_OPINION` (grepped).
The web mock's three key lines are T2's, and no night task changes them.

**Result: no locked edit beyond T1, as long as each constraint below holds:**

- **(a) T4, `bin/kit-info` health.**
  - `tests/test-kit-health-precommit.sh:968-1018`: health on both mocks equals a pinned `kit-info`'s output.
    **Constraint:** no line when valid (Needs attention 6).
  - `tests/test-kit-info.sh:117`: "a well-formed adapter has no adapter FAILs". The defaults pass R6.
  - `tests/test-pipeline-keys.sh:140-155`: no unknown-key WARN on the mocks. The keys are in `KA_KEYS` (T2).
  - `tests/test-contract.sh:123`, `test-kit-hooks-health.sh`, `test-slots-kit-info.sh` and `test-tools-check.sh` grep
    health for other checks' lines, which don't change.
- **(b) T6, the header, the dispatch, `lib/result/`, ADAPTER.md and AGENTS.md.**
  - **The help range:** Needs attention 7, with its six tests.
  - **ADAPTER.md:**
    - `tests/test-pipeline-keys.sh:158-163` needs `### Pipeline templates` after `### Reviews`. A `### Results`
      section between them keeps that order.
    - `tests/test-kit-info-fold.sh:209-224` reads `### A run's overlay`, and `test-install-mocks.sh:205` counts
      `### Install, tools and enable`. Neither is touched.
    - **Constraint:** no new table whose header row starts with `| verb |` or `| line |`
      (`tests/test-kit-info-verify-kit.sh:197-227`).
  - `tests/run.sh:35` shellchecks `lib/*/*.sh`. `schema.json` and `check.jq` aren't shell. Any helper `.sh` under
    `lib/result/` must be shellcheck-clean.
  - `tests/test-verify-modes.sh:613-630` reads every file under `lib/` for e2e.sh's function names. `check.jq` defines
    none of them.
  - `tests/test-clean.sh` reads every tracked file. The schema and the checker hold no name, address or twelve-digit
    run.
- **(c) T8, `lib/verify/run.sh` and ADAPTER.md.**
  - **The driver greps and sourcing harnesses:** Needs attention 8.
  - **Log names:** `tests/test-verify-core.sh:469,499` pin step-log names, and `test-verify-workspace.sh:173` checks
    `fast-*.log` at the workspace root. The result is `.json`, and the steps list is a dot-file, so no `*.log` is added
    and `bin/agent-verify:135`'s `rm -f "$LOGDIR/$MODE"-[0-9]*.log` is unchanged.
  - **Leaks:** `tests/test-verify-audit.sh:564` and `test-verify-audit-values.sh:226` check that no seeded value is in
    `.agent/logs/`. The result holds the summary line (already on stdout, which they also check), labels and relative
    log paths.
  - **The stamp:** the default `FINGERPRINT_EXCLUDE` (`lib/adapter.sh:95`) excludes `^\.agent/`, so the new files
    don't change the stamp (`tests/test-verify-stamp.sh`).
  - **Output:** every `tests/test-verify-*.sh` pins stdout, stderr or the exit status somewhere. R15 keeps them all,
    and T7 compares run against run with the writer shadowed.
- **(d) T10, `lib/hawthorne/overlay.sh` (`cmd_dry_run` only).**
  - `tests/test-contract-fold.sh` compares the dry run on both mocks as committed with
    `tests/fixtures/hawthorne-overlay-0.5.0.txt`, byte for byte. Both mocks are at the default keys, and `hw_forbidden`
    passes both commands (Needs attention 2), so nothing is printed. There is no managed settings file here
    (`/etc/claude-code` is absent), so the comparison really runs.
  - **Twenty more test files run `hawthorne dry-run`:**
    - `test-contract.sh`;
    - `test-hawthorne-dirty-newline-names.sh`;
    - `test-hawthorne-guard-k3-misreads.sh` and `test-hawthorne-guard-k3-r1.sh` to `-r4.sh`;
    - `test-hawthorne-guard-tighten.sh`;
    - `test-hawthorne-heartbeat-contract.sh` and `test-hawthorne-heartbeat-notes.sh`;
    - `test-hawthorne-overlay-cross-session.sh`;
    - `test-hawthorne-report-backlog.sh` and `test-hawthorne-review-r1.sh`;
    - `test-hawthorne-session-env.sh`;
    - `test-hawthorne-settings-files.sh`, `test-hawthorne-settings-files-edges.sh` and
      `test-hawthorne-settings-non-object.sh`;
    - `test-hawthorne-ship-base-sha.sh`;
    - `test-kit-guard-bash.sh`;
    - `test-steps-report.sh` and `test-steps-report-edges.sh`.

    None sets the keys. The only test that breaks `OVERLAY_FORBIDDEN` (`test-contract.sh:120-123`, where
    `hw_forbidden` then refuses everything) runs no dry run.
  - `cmd_overlay` builds from `dry-run.tsv`'s `prompt` and `sandboxed` rows only (`overlay.sh:333`), so a `refused` row
    adds no rule.
  - `policy.sh`, the guards, the gate and the hooks are unchanged, so every `test-hawthorne-guard*` and
    `test-kit-guard*` test is unaffected.
- **(e) T11.** It is docs only, under `docs/specs/`. `tests/test-release-files.sh` checks that `docs/specs/` isn't
  shipped.
- Each new test file is locked once its `test(Tn)` commit lands. A wrong test gets a new file, never an edit or a
  `git reset` (AGENTS.md, Kit hooks).

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no package graph. `fast` is `tests/run.sh`: every
  `tests/test-*.sh` in parallel, then shellcheck 0.11 over `bin/*`, `lib/*.sh`, `lib/*/*.sh`, `hooks/*.sh`,
  `tests/*.sh`, `tools/*.sh` and the mocks' scripts.
- **The verify lines.** Each task's `- verify:` line is the first bullet under its `### Tn` heading, one backticked
  command (`hw_plan_verifies`, `lib/hawthorne/run.sh:315-328`). It holds tasks.md's verify without `agent-verify`
  (Needs attention 4), plus the locked tests the pre-scan ties to the task.
- **Shared files, one task at a time:**
  - `bin/kit-info`: T4 (health), then T6 (header, dispatch, range);
  - `ADAPTER.md`: T6 (the `### Results` section), then T8 (the verify result's paragraph in it);
  - owned by one task only:
    - AGENTS.md and `lib/result/` (T6);
    - `lib/verify/run.sh` (T8);
    - `lib/hawthorne/overlay.sh` (T10);
    - `release-notes.md` (T11).

## Every task

- A new test file:
  - is mode 100755 (check with `git ls-files -s` after `git add`);
  - is `shellcheck -x -S style` clean from the repo root under 0.11 (SC2329 is split from SC2317, and SC2154 flags
    names set by `printf -v`);
  - passes `bash tests/test-clean.sh`: no run of twelve digits (write `touch -d @<epoch>`), and email addresses only at
    `@example.com`, `@example.org` or `@example.invalid`;
  - needs no git history beyond the scratch repos it builds in `$WORK`, and measures no time.
- Tests:
  - source `tests/lib.sh`, run under its scratch `HOME`, and call the core by path (`$CORE/bin/kit-info`,
    `$CORE/bin/agent-verify`, `$CORE/bin/hawthorne`);
  - cover both mocks, copied to `$WORK` (`tests/mocks/web`, `tests/mocks/workspace`). A scratch adapter replaces the
    web mock's three key lines rather than appending a second copy;
  - put stubs first on PATH for semgrep, gitleaks, bwrap, codex and claude (`tests/stub-claude.sh` may be copied, never
    edited). Nothing reaches the network or a real model;
  - write anything under a scratch repo's `.kit/` or `.wskit/` from inside the test script (Needs attention 15);
  - capture output first, then grep (`pipefail`), and never read a loop from `< <(cmd)` where an empty result would look
    like success;
  - use synthetic data only.
- Before committing: the task's verify line, then the "locked tests to run" listed with it.
- Git: one git command per Bash call. Commit named paths only, never `-A` or `.` (the sandbox's placeholder files).
  Commit before reporting (journal, S3). Never resume a subagent with `SendMessage`: start a fresh foreground one.
- In a worktree, `tests/test-clean.sh` scans untracked files too (`.agent/` logs and action scripts included), so keep
  flagged values out of them.

## Tasks

### T1: The user's locked edits (done by day, by the user)
- verify: `bash tests/test-pipeline-agents.sh && bash tests/test-pipeline-skills.sh && bash tests/test-pipeline.sh && bash tests/test-pipeline-isolation.sh && bash tests/test-kit-info.sh`
- goal: the pinned reviewer, /decide and /formal-model text (pinned-text.md), `ADDED_080` in the three key tests, three
  fixture lines in each kit-info fixture, and six render sums with a note
- requirements: R1 (fixtures), R2-R5 (the templates), R16 (step 7's JSON twin), R18
- size: M (about 80 changed lines, in nine files)
- milestones: M1, M2
- owns: `agents/reviewer.md`, `skills/decide/SKILL.md`, `skills/formal-model/SKILL.md`,
  `tests/test-pipeline-agents.sh`, `tests/test-pipeline-skills.sh`, `tests/test-pipeline.sh`,
  `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`, `tests/fixtures/render-0.4.0.sha256`
- how: the user runs `.agent/actions/10-s4-t1-locked.sh`. It checks the branch, a clean tree and that the last commit is
  `feat(T2)`, applies `.agent/actions/10-s4/t1-locked.patch`, and commits `test(T1): …`.
- deps: T2
- risk: medium. Pinned agent and skill text, and locked tests. Applied attended. Its verify, and five more locked tests,
  passed on a scratch copy (see the top).

### T2: Register the three keys (done by day, `c2227b5`)
- verify: `bash tests/test-migration.sh && bash tests/test-steps-docs.sh`
- goal: `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` in `KA_KEYS`, with ADAPTER.md and
  MIGRATION.md rows and the web mock's three lines
- requirements: R1, R17 (the keys' rows)
- size: S (12 added lines)
- milestones: M1, M2
- owns: `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`, `tests/mocks/web/kit/adapter.conf` (additions)
- deps: none
- risk: medium. It changes the adapter's key list, which every kit reads. Committed: `lib/adapter.sh:121-123`,
  `ADAPTER.md:286-288`, `MIGRATION.md:137-139`, `tests/mocks/web/kit/adapter.conf:80-82`.

### T4: The keys' render tests and the health checks (tasks.md T3 + T4)
- verify: `bash tests/test-review-keys-0-8-0.sh && bash tests/test-kit-info.sh && bash tests/test-kit-health-precommit.sh`
- goal: tests pin how the three keys render in the reviewer, /decide and /formal-model. `kit-info health` FAILs each
  of R6's cases, naming the key, and prints nothing when the keys are valid.
- requirements: R2, R3, R4, R5, R6, R16 (the render), R18
- size: L (test about 260 lines, code about 30)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T3, committed `test(T4): …`): `tests/test-review-keys-0-8-0.sh` (new). It renders
    with `$CORE/bin/kit-info render <template> <out>` and `KIT_ADAPTER` set to scratch copies of both mocks' adapters.
    It covers:
    - **R2, the defaults:**
      - `codex review --base <base>` and `Codex second opinion: NOT RUN` in the reviewer;
      - `codex exec "<prompt>"` in /decide and /formal-model, with their prompts;
      - outside step 5, the reviewer is byte-identical to the render of the committed adapter, and so are /decide
        and /formal-model.
    - **R3, a property:** at least 200 cases with a fixed seed, printed on failure. Each sets all three keys to a name
      and commands drawn from a safe alphabet (letters, digits, `-`, space, with `<base>`, `<repo>` and `<prompt>`
      placed). It never contains `codex` in any case. Each case asserts that no render has `codex` (`grep -i`), and
      that the configured name and commands are where 0.7.0 had Codex's.
    - **R4:**
      - `SECOND_OPINION_CMD` empty: `Second opinion: NONE (not configured)`, no command, and the description without a
        second opinion;
      - `SECOND_OPINION_ASK_CMD` empty: /decide's "configures no second opinion" line, no formal-model audit line, and
        no REVIEW.md run.
    - **R5:** the once-per-repo line is on the workspace mock only.
    - **R16:** step 7's `.json` sentence and `kit-info result-check` are in every reviewer render.
    - **R6, health** (`kit-info health --no-verify`):
      - one `FAIL adapter SECOND_OPINION_…` line naming the key for each case: `<head>` in CMD, `<prompt>` in CMD,
        `<head>` in ASK_CMD, ASK_CMD without `<prompt>`, NAME empty with CMD set, NAME empty with ASK_CMD set;
      - the defaults, both mocks, and both commands empty with NAME empty give no such line;
      - `<base>`, `<repo>` and `<prompt>` where they're allowed give none;
      - the output with a bad value equals the valid one's plus exactly that FAIL line.
    - It fails until the code lands. Its render cases pass already (T1).
  - code (implementer, tasks.md T4, committed `feat(T4): …`), design §2 with Needs attention 6:
    - `bin/kit-info`:
      - `health_second_opinion()` after `health_isolation`, with one call in `cmd_health` after the FORECAST_WORKDAYS
        block;
      - placeholders found with `<[a-z][a-z-]*>`;
      - each failure is `hline FAIL adapter "<KEY> …"`, saying why;
      - no output when valid;
      - values read with `ka_val`, no subshell per key.
- locked tests to run before committing:
  - the two locked tests in its verify;
  - `tests/test-pipeline-keys.sh`, `tests/test-kit-hooks-health.sh`, `tests/test-slots-kit-info.sh` and
    `tests/test-tools-check.sh`;
  - `tests/test-pipeline-agents.sh` and `tests/test-pipeline-isolation.sh`;
  - `tests/test-clean.sh`.
- deps: T1, T2
- risk: medium. `kit-info health` gates the installer and Hawthorne's preflight, so a check that FAILed on the defaults
  would stop every kit. Both mocks and the defaults are pinned to pass, and `test-kit-health-precommit` pins the whole
  output.

### T6: The result schema, the checker and the two verbs (tasks.md T5 + T6)
- verify: `bash tests/test-result-schema-0-8-0.sh && bash tests/test-kit-info.sh && bash tests/test-kit-info-notify-test.sh && bash tests/test-tools-check.sh && bash tests/test-release-files.sh`
- goal:
  - `lib/result/schema.json` (`agent-kit-result/1`, design §3);
  - `kit-info result-schema` prints it;
  - `kit-info result-check <file>` exits 0, 1 (one `<path>: <reason>` line per problem) or 2;
  - an unknown schema keyword exits 2.
- requirements: R9, R10, R11, R12, R17 (the schema, the verbs, the help)
- size: L (test about 220 lines, schema about 110, checker about 150, kit-info about 25, docs about 25)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T5, committed `test(T6): …`): `tests/test-result-schema-0-8-0.sh` (new). It covers:
    - `kit-info result-schema` prints JSON with `$id` `agent-kit-result/1`, equal to `lib/result/schema.json`;
    - valid review and verify documents, minimal and full, exit 0 with no output;
    - each rule broken alone exits 1, with the problem's jq-style path (Needs attention 11):
      - a required field missing;
      - an unknown field at each level (top, `subject`, a finding, a step, `second_opinion`);
      - a bad enum, and a `kind` with the other kind's `verdict`;
      - `steps` on a review, and `second_opinion` on a verify;
      - a confirmed finding without `severity`, and a dropped one without `why`;
      - `second_opinion.status` `not-run` without `detail`;
      - `line` 0, an empty `title`, a two-line `summary`, and a wrong type;
    - a skipped step with no `log` passes (Needs attention 8);
    - the R11 property: at least 200 generated valid documents (exit 0) and one-rule mutations of them (exit 1). It
      uses a fixed seed, printed on failure;
    - R12: a scratch copy of the core whose schema adds `"uniqueItems": true`, and one with `"format"`. Each exits 2,
      names the keyword, and never prints a pass;
    - a missing file, a directory, bad JSON, no argument and two arguments exit 2;
    - a valid document over 200 KiB is checked (exit 0), and the same with one rule broken (exit 1);
    - `--help` lists both verbs;
    - it fails until the code lands.
  - code (implementer, tasks.md T6, committed `feat(T6): …`), design §3 and §4 with Needs attention 7, 8 and 11:
    - `lib/result/schema.json` (new): JSON Schema 2020-12, as design §3, with a step's `log` optional;
    - `lib/result/check.jq` (new):
      - it walks the schema itself, implementing exactly design §4's keywords;
      - it reports the first keyword it doesn't know, anywhere in the schema, as R12's exit-2 line;
      - the schema and the document go in on stdin (`jq -n` with `input`), never through `--argjson`;
    - `bin/kit-info`:
      - two header lines before `# The adapter:`, and `:1042`'s range;
      - `result-schema` and `result-check` in the dispatch, which load nothing from `lib/install/`.
    - `AGENTS.md:33`: `` `kit-info` `3,37` `` becomes the new range.
    - `ADAPTER.md`: a new `### Results` section before `### Pipeline templates`. It holds the schema's fields, the two
      verbs and their exits, that the reviewer writes the review's JSON twin (R16), and that nothing reads the results
      in 0.8.0.
- locked tests to run before committing:
  - the four locked tests in its verify;
  - `tests/test-kit-info-bug-report.sh`, `tests/test-slots-kit-info.sh`, `tests/test-kit-hooks-health.sh` and
    `tests/test-kit-info-tidy.sh`;
  - `tests/test-pipeline-keys.sh`, `tests/test-kit-info-fold.sh` and `tests/test-kit-info-verify-kit.sh`;
  - `tests/test-verify-modes.sh`, `tests/test-review-keys-0-8-0.sh` (T4's, now locked) and `tests/test-clean.sh`.
- deps: T4 (`bin/kit-info`)
- risk: medium. It is a new public contract (a schema others will read) and a hand-written validator. An unknown
  keyword is an error, and the property test pins the enums and the conditional rules. The help range is pinned by six
  locked tests (Needs attention 7).

### T8: The verify result file (tasks.md T7 + T8)
- verify: `bash tests/test-verify-result-0-8-0.sh && bash tests/test-verify-core.sh && bash tests/test-verify-exit.sh && bash tests/test-verify-stacks.sh && bash tests/test-verify-kit-modes.sh`
- goal: every `fast`, `full`, `audit`, `e2e` and `formal` run that ends in `VERIFY <mode>: PASS…` or `FAIL…` leaves
  `.agent/logs/<mode>-result.json`, which passes `result-check`. The stale file is gone before the first step, and
  stdout, stderr and the exit status are unchanged.
- requirements: R13, R14, R15, R17 (the verify result's paragraph)
- size: L (test about 240 lines, code about 50, docs about 8)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T7, committed `test(T8): …`): `tests/test-verify-result-0-8-0.sh` (new). On both mocks
    it covers:
    - **R13:** `fast` and `full`, passing and failing (a failing step, and in `full` a failing scanner, which
      `scan_step` records), a step skipped by `AGENT_VERIFY_SKIP`, `nothing to check`, and `audit` on one mock.
      - Each leaves `<mode>-result.json` that passes `$CORE/bin/kit-info result-check`.
      - `verdict` matches the exit.
      - `summary` equals the printed VERIFY line with the colour codes and `  logs: …` taken off.
      - `steps` are in order, one per `▶` line plus each skipped step, each with its `kind` and `status`, and its
        `log` relative to the root, a file that exists.
    - **What writes none:**
      - `diff`, `paths`, and a kit mode on the workspace mock (`baseline`);
      - a `diff` that fails through `fail_now`, if the test can force one.
    - **R14:**
      - a stale `pass` file from an earlier run is gone when a later run of the mode fails;
      - and when a run is killed mid-step (a stub step that waits on a fifo, and the test kills the driver);
      - a property: at least 200 seeded sequences of pass, fail and kill runs. After each, a file with `verdict` `pass`
        exists only if that run exited 0. It runs on one mock with a one-step plan, so it stays fast. If it can't stay
        under about 60 s, use 200 cases through a sourced `run.sh` in a child bash, as `tests/test-verify-stacks.sh`
        does.
    - **R15:** stdout, stderr and the exit status equal those of a scratch core copy whose `av_result` is a no-op, run
      against run, for each case above.
    - **The write failing:** with `<mode>-result.json` made a non-empty directory first, the run prints exactly one
      `agent-verify: could not write …` line on stderr. The exit status and stdout stay as in the control, and nothing
      is written inside the directory.
    - It fails until the code lands.
  - code (implementer, tasks.md T8, committed `feat(T8): …`), design §5 with Needs attention 8 and 9:
    - `lib/verify/run.sh`:
      - **At the top level:** `rm -f` of `$LOGDIR/$MODE-result.json` and `$LOGDIR/.$MODE-steps.tsv`, beside
        `WARN_FILE`.
      - **`step` and `scan_step`** append `<label>\t<kind>\t<status>\t<log>`: `ok`, `fail`, or `skipped` (the skip list
        with no log, and not-installed with its log).
      - **`av_result pass|fail "<line>"`:**
        - it is called by `finish` and `fail_now` just before they print, and returns at once for `diff` and `paths`;
        - jq builds the document from the TSV: `schema`, `kind` `verify`, `verdict`, `summary`, `subject.mode`,
          `subject.repo` when `AV_REPO_LABEL` is set, `findings: []` and `steps`;
        - it writes a temp file in `LOGDIR`, then renames it;
        - a failure prints the one stderr line, at most once a run;
        - the exit status stays the same.
    - Not `bin/agent-verify` (Needs attention 8). If `run.sh` really can't do the removal, stop and report rather than
      edit it.
    - `ADAPTER.md`, in `### Results`: the verify result file, where it is, when it's written, that it's removed before
      the first step, and that kit modes, `diff` and `paths` write none.
- locked tests to run before committing:
  - the four locked tests in its verify;
  - `tests/test-verify-js.sh` and `tests/test-verify-py.sh`;
  - `tests/test-verify-stamp.sh`, `tests/test-verify-audit.sh`, `tests/test-verify-audit-values.sh` and
    `tests/test-verify-core-self-values.sh`;
  - `tests/test-verify-workspace.sh`, `tests/test-verify-modes.sh` and `tests/test-verify-scan-excludes-0-8-0.sh`;
  - `tests/test-result-schema-0-8-0.sh` (T6's, now locked) and `tests/test-clean.sh`.

  Several run long, so start them in the background.
- deps: T6 (`ADAPTER.md`, `kit-info result-check`)
- risk: medium. It touches the driver every kit runs on every change. A crash in the writer, or a stray line, would
  change the output the Stop hook and every pinned verify test read. R15's run-against-run comparison and the locked
  verify tests guard that. The result is read by nothing yet.

### T10: The dry run shows a refused second opinion (tasks.md T9 + T10)
- verify: `bash tests/test-hawthorne-second-opinion-0-8-0.sh && bash tests/test-contract.sh && bash tests/test-contract-fold.sh`
- goal: when a second-opinion command is one a run never does, `hawthorne dry-run` shows a REFUSED row naming its key,
  counts it, and says the reviewer writes NOT RUN. Otherwise the output is byte-identical.
- requirements: R7, R8
- size: M (test about 160 lines, code about 20)
- milestones: M2
- owns:
  - tests (test-writer, tasks.md T9, committed `test(T10): …`): `tests/test-hawthorne-second-opinion-0-8-0.sh` (new).
    It builds a scratch run on each mock, as `tests/test-contract-fold.sh` does: a stub verify, a fixed clock and a
    throwaway `HOME` with the sandbox on. It covers:
    - **Refused:** `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` set to `claude -p …` forms on scratch adapter
      copies, written from inside the test (Needs attention 15).
      - A `REFUSED` row for each, naming `SECOND_OPINION_CMD` or `SECOND_OPINION_ASK_CMD` and "a run never does this".
      - "refused or denied" counts them.
      - The NOT RUN sentence names the configured `SECOND_OPINION_NAME`.
      - `dry-run.tsv` has a `refused` row for each.
      - Only one of the two refused: one row.
    - **Not refused**, byte-identical to a scratch core copy whose new loop is a no-op, run against run:
      - the defaults, on both mocks;
      - a non-forbidden other command with quotes (`other-tool ask "<prompt>"`), which also pins Needs attention 2;
      - both commands empty.
    - **Nothing loosened:** `hawthorne overlay` after a refused dry run writes an allow list without the command, and
      `hawthorne lint-overlay` passes it.
    - It fails until the code lands.
  - code (implementer, tasks.md T10, committed `feat(T10): …`), design §7 with Needs attention 2:
    - `lib/hawthorne/overlay.sh`, `cmd_dry_run` only:
      - **The loop**, after `:296` (`rm -f "$HW_DIR/.needed"`), before the blank `say`:
        - for each non-empty `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` (read with `ka_get`), fill `<base>` with
          the run's base, `<repo>` with `.` and `<prompt>` with `x`;
        - when `why=$(hw_forbidden "$cmd")` succeeds, print the row in the table's format:
          `REFUSED    a run never does this: <why> (the reviewer's second opinion, <KEY>)`;
        - append `<cmd>\trefused\t<why>\t<KEY>` to `dry-run.tsv`, and count it in `n_no`.
      - **The sentence:** after the summary line (`:306`), when any was refused:
        `The reviewer writes "<name> second opinion: NOT RUN" for a refused second opinion.`
      - **What stays:** no other line changes, nothing else calls `hw_rule_problem`, and `policy.sh`, the overlay's
        rules, the guards, the gate and the hooks are untouched (R8).
    - No ADAPTER.md (Needs attention 3).
- locked tests to run before committing:
  - the two locked tests in its verify;
  - `tests/test-hawthorne-overlay-cross-session.sh`, `tests/test-hawthorne-settings-files.sh` and
    `tests/test-hawthorne-settings-files-edges.sh`;
  - `tests/test-hawthorne-guard-tighten.sh`, `tests/test-kit-guard-bash.sh` and `tests/test-steps-report.sh`;
  - `tests/test-clean.sh`.

  `test-contract.sh` runs a stubbed night, so start the verify line in the background.
- deps: T1, T2
- risk: medium. It is in Hawthorne's overlay file, next to the code that builds a run's permissions. It only adds a
  `refused` row, which `cmd_overlay` never turns into a rule. R8's byte-identity and the locked fixture pin the
  default output. No "+1 review" is needed (design §8): it changes no guard, hook, gate or policy.

### T11: release-notes.md (tasks.md T11)
- verify: `bash tests/test-clean.sh && bash tests/test-release-files.sh`
- goal: `release-notes.md` names the keys, the health checks, the schema, the two verbs, the verify result file and the
  dry-run row, for S6's CHANGELOG and MIGRATION
- requirements: R17 (release notes)
- size: M (about 70 lines)
- milestones: M2
- owns (docs only; no test-writer, the reviewer checks it):
  - `docs/specs/core-0-8-0-review/release-notes.md` (new), laid out like core-0-8-0-ratchet's: `## CHANGELOG lines`,
    `## MIGRATION text`, `## Test files`, `## Known limits`, with no `## Unreleased` heading.
    - **CHANGELOG:**
      - `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD`;
      - the reviewer's workspace line and its JSON twin;
      - health's four FAILs;
      - `kit-info result-schema` and `result-check`;
      - `.agent/logs/<mode>-result.json`;
      - the dry run's REFUSED row.
    - **MIGRATION:**
      - the three keys and their defaults (Codex, unchanged);
      - a kit that carried its own reviewer copy deletes it;
      - a kit that changes the second opinion allows and sandbox-excludes the command in its settings, and lists the
        tool in its own `CHECK_TOOLS`;
      - Claude as the second opinion is refused inside a Hawthorne run.
    - **Test files:** from `git diff --name-only main...HEAD -- tests/` (Needs attention 5).
    - **Known limits:**
      - the second opinion gets no schema (`--output-schema`);
      - nothing reads the JSON results in 0.8.0;
      - WORKFLOW-RULES' and the ship skill's "Codex" wording;
      - `kit-info tools` doesn't check the second-opinion tool;
      - Needs attention 2, 9 and 10.
  - The test-file list is checked again after the review's fix round, whose new tests are the ones most likely missed
    (AGENTS.md "Install, enable and release"). A fix is a `docs(T11): …` commit before the verifier.
- locked tests to run before committing: the two in its verify
- deps: T4, T6, T8, T10
- risk: low. Docs only. The lead runs `agent-verify full` on the stage branch at the finish.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T2 | S | - | M1,M2 | Register the three SECOND_OPINION keys: defaults, ADAPTER.md and MIGRATION.md rows, web mock lines (done by day, c2227b5) |
| T1 | M | T2 | M1,M2 | The user's locked edits: pinned reviewer, decide and formal-model text, ADDED_080, fixture lines, render sums (done by day) |
| T4 | L | T1,T2 | M2 | Render tests for the keys (tasks.md T3) and kit-info health's four FAILs, silent when valid |
| T6 | L | T4 | M2 | Result schema, check.jq, kit-info result-schema and result-check, help range and AGENTS.md (tests: tasks.md T5) |
| T8 | L | T6 | M2 | agent-verify writes <mode>-result.json, stale file removed first, output unchanged (tests: tasks.md T7) |
| T10 | M | T1,T2 | M2 | hawthorne dry-run shows a forbidden second opinion as REFUSED, else byte-identical (tests: tasks.md T9) |
| T11 | M | T4,T6,T8,T10 | M2 | release-notes.md; test files from main...HEAD, re-checked after the fix round |

M1 (the spec approved, the pinned text applied and the plan in, 2026-12-11) has T2 and T1 on its path. Both are done
by day, once the user's T1 commit lands.

## Critical path and the night's hours

Points (S=1, M=2, L=4) for the night: 16. Critical path: T4 → T6 → T8 → T11, 14 points. T10 (2) is off it.

The hour estimates come from S3's run file, `.agent/hawthorne/run-20261211T074028Z.json`. They are an estimate, not
this spec's history:
- 22 minutes from start to the first task;
- L tasks of 29, 47 and 33 minutes, and an S task of 20;
- the finish (`full`, the review with the Codex second opinion, the verifier) took 1 h 16;
- 3 h 26 in all, of 10 h.

`fast` is now about 19 minutes here, and each task includes one.

| task | estimate | why |
|---|---|---|
| start | 15-25 min | prep, the stage branch, the first task's worktree |
| T4 | 40-60 min | about 600 renders for the property, six health cases, two locked tests in the verify line |
| T6 | 50-70 min | a jq validator, 400 property calls, six help-pinning tests |
| T8 | 45-65 min | both mocks, fast and full, kill and write-failure cases, run-against-run comparisons |
| T10 | 30-45 min | a scratch run per mock; `test-contract.sh` is slow |
| T11 | 15-25 min | docs |
| tasks | 3.0-4.4 h | |
| finish | 1.25-2.5 h | `full` (about 20 min, background), the review with the Codex second opinion, one fix round, the verifier; no "+1 review" |
| night | 4.5-7.3 h | of the 10 h budget |

It fits, with 2.7 to 5.5 h to spare: room for one retried L task and a second fix round. No task moves to another run
now. If the night runs long, Hawthorne stops at the budget, and the next check-in splits off what's left. By the
chain's order, that is T8 and T11, then the finish. M2 (2026-12-13) leaves one day for review rounds after the night.

## Risks for the night

| risk | likelihood | impact | mitigation |
|---|---|---|---|
| T1 isn't committed before prep, so every `fast` is red | low | high | Needs attention 1: the user's action script, today. Preflight's `fast` would fail before the night starts |
| The dry run uses `hw_rule_problem` as design §7 says, and the defaults show REFUSED | medium | high | Needs attention 2: `hw_forbidden` only. T9 pins a quoted, non-forbidden command. T10's verify runs the 0.5.0 overlay fixture |
| The health block prints a PASS line, or FAILs on the defaults | medium | medium | Needs attention 6. `test-kit-health-precommit.sh` is in T4's verify line |
| The help range and AGENTS.md disagree | medium | medium | Needs attention 7. Three of the six reading tests are in T6's verify line |
| The verify writer changes output or breaks a sourcing harness (`set -u`, a tool name) | medium | high | Needs attention 8. R15's run-against-run comparison. T8's verify and locked lists hold the harnesses and greps |
| One park in T4 → T6 → T8 blocks what follows | medium | medium | T10 is off that chain (Needs attention 3). A park's brief names the failing case, so the check-in can re-plan |
| The R14 or R11 property runs too slowly under `fast`'s parallel load | medium | low | 200 cases on a one-step plan, or through a sourced harness. No timing assertions |
| The run's guard refuses a command line naming the Claude CLI or `.kit/` | medium | low | Needs attention 15: written from inside the test files, never on a command line |
| S3 lands on main first, and preflight's merge conflicts | low | medium | Needs attention 16: no overlapping hunks. Preflight lists any conflict and never forces |
| Backlog ids collide with S3's B-97 to B-101 | high, if filed tonight | low | Needs attention 16: list them tonight, file them on main after S3 merges |
| Two agent-verify runs in one checkout overwrite each other's logs | low | low | The verify line first, `fast` after it. An empty step log is read as that collision |

## DAG

```mermaid
graph TD
  T2[T2 the three keys, done by day] --> T1[T1 the user's locked edits, done by day]
  T1 --> T4[T4 render tests and health checks, tests T3]
  T2 --> T4
  T4 --> T6[T6 schema, checker, two kit-info verbs, tests T5]
  T6 --> T8[T8 verify result file, tests T7]
  T1 --> T10[T10 dry-run REFUSED row, tests T9]
  T2 --> T10
  T4 --> T11[T11 release notes]
  T6 --> T11
  T8 --> T11
  T10 --> T11
```
