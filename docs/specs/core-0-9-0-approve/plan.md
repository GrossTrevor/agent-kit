# core-0-9-0-approve: plan

Stage S2 of the campaign core-0-9-0: the approved overlay copy (C-32, B-16) and per-session checkpoints (C-39, B-19).
One spec, one stage branch (`ship/core-0-9-0-s2-core-0-9-0-approve`), five tasks in a chain. It runs unattended as one
Hawthorne night, one foreground task at a time.
Inputs: requirements.md (R1-R28, M1, M2), design.md, tasks.md (T1-T5), decisions.md (D-1 A, D-2 A, D-3 A, all decided),
campaign.md (S2's exit criteria, Scope limits, Delegation). Every decision in the `repo` log is decided. Source and test
line numbers are those of `ship/core-0-9-0-s1b-core-0-9-0-overlay` at `df0b9cb`, which the user merges into main
before the night.

## Open questions

1. **R21 and R23 contradict each other in the code as it stands: D-4, decided A (the default below).** `hw_segment` clears `.segment_started` when a session ends (`lib/hawthorne/session.sh:272`),
   and the supervisor only then calls `cmd_next` (`:330`). Under R23, `hawthorne next` never returns a checkpoint with
   no `segment_started`, so the supervisor would never see the checkpoint that R21 acts on: its note would never be
   written. D-4 A: the checkpoint condition is one jq
   definition in `lib/hawthorne/run.sh`, used by `cmd_next` (which also requires `.segment_started`, R23) and by the
   supervisor after a session ends (which reads `.finished_at_launch`, left in place until the next launch). The
   supervisor treats a session that ended with a `task` or `spec` action and the condition met as a checkpoint (R21).
   Nothing else in the spec changes.

Nothing here needs a production action. The pushes, PRs, merges and installs are the user's.

## Needs attention

1. **The skill's locked edit goes on the stage branch before prep (M1).** design.md's "Locked edits" item 1:
   `skills/hawthorne/SKILL.md:105` reworded, and the `checkpoint` paragraph added after the `**`stop`**` paragraph
   (`:169-170`), with the two sums it moves in `tests/fixtures/render-0.4.0.sha256` (`:25`, `web/skills/hawthorne/SKILL.md`,
   and `:39`, `workspace/...`) and a comment line like the header's others (`:8`). Commit plan.md and decisions.md on
   main first (AGENTS.md, Moab). The lead then gives the user these steps: `git switch -c
   ship/core-0-9-0-s2-core-0-9-0-approve main`; the edit and the sums made with an editor (sums as
   `tests/test-pipeline-isolation.sh` computes them, `SHOW_SUMS=1`); `HAWTHORNE_APPROVED` added to `tests/lib.sh:10`'s `unset` list (D-5 A); `git add` of the three files by name; a commit
   `test(T3): locked edits for core-0-9-0-approve (the user's, design.md Locked edits)`; `git switch main`. Then
   `moab prep` and the user's start. The recount below found no other edit that tonight needs.
2. **One more locked edit, made tonight with the skill's (D-5 A): `tests/lib.sh:10`.** After T2, a lead
   session has `HAWTHORNE_APPROVED` set, and every Bash command it runs inherits it. Under an installed 0.9.0, a night
   (or a kit's) that runs `tests/run.sh` would feed the night's real approved copy to every locked gate test
   (`tests/test-contract.sh:152`, `test-hawthorne-guard-tighten.sh:172`, the `k3` tests, `test-hawthorne-ask-rules.sh`,
   `test-agents-one-git-command.sh`), which then answer from the wrong allow list and fail. The fix is one word:
   `HAWTHORNE_APPROVED` added to `tests/lib.sh:10`'s `unset` list. Tonight's run uses the installed release, which
   never sets the variable, so tonight's tests are unaffected. The new test files unset it themselves.
3. **T1 and T2 are +1 review** (requirements.md, C-32): their fix round gets its own review before the merge, and its
   brief forbids changes beyond the findings it names. Budget one more round (M2 on 2026-12-20). The review goes at
   `.agent/review/ship/core-0-9-0-s2-core-0-9-0-approve.md` (B-179).
4. **`agent-verify fast` and `full` take 27-28 minutes now.** Start each in the background and wait for it; never two
   at once, and never beside another test run. `full` runs once per reviewed head.
5. **`tests/stub-claude.sh` is locked and doesn't know `checkpoint`** (`:58-60` treats any action but `stop` and `spec`
   as a task). The new tests that turn `--per-session` on use their own stub lead, written in the test file. No
   locked test turns it on (R22).
6. **Tonight's run doesn't run on the approved copy.** The `hawthorne` on PATH is the installed release; S2's code is
   exercised only by its tests. The copy's first real night is the first after 0.9.0 is installed.
7. **`bin/hawthorne:8`'s help lists `--per-session N` from T1 on, while T3 adds the flag** (tasks.md gives both help
   lines to T1, so `bin/hawthorne` is touched once). On the stage branch between T1 and T3 the help names a flag
   `resume` refuses as unknown. Nothing reads it in between.

## Locked-file recount (every test file on `df0b9cb`)

Searched every test that runs `hawthorne approve`, `start`, `resume`, `next` or the supervisor, feeds the gate, reads
the run file, renders or hashes `skills/hawthorne/SKILL.md`, runs `hawthorne --help` or `moab --help`, or reads
MIGRATION.md; and every test that sets `HOME` (only guard and install tests, none of which starts a run).

**design.md's list is right for tonight:** item 1 (the skill text and its two render sums) is the only edit the
night needs. No test asserts `SKILL.md:105`'s text or the `stop` paragraph (searched "Repeat until", "says stop",
"**`stop`**", "end your turn", "Stopping cleanly"); every other reader of the hawthorne skill asserts text that stays,
and `tests/test-pipeline-places-review-r1.sh:405-426` extracts only item 3 of the loop. The sums are read only through
`tests/fixtures/render-0.4.0.sha256`.

**`tests/test-hawthorne-overlay-cross-session.sh:159-162` still passes, as design.md argues.** The copy is written by
the start at `:148`, from the overlay written at `:145` with the user's settings restored at `:119`. At `:159` `hw
overlay` builds from the same `dry-run.tsv` (written once, at `:103`) and the same `$HOME/.claude/settings.json`,
through the same jq (`hw_overlay_json`, `lib/hawthorne/overlay.sh:290-301`: `unique` allow list, fixed hook
commands), so its bytes equal the copy's. The scope in the hash (`overlay.sh:438-442`) doesn't change between `:146`
and `:160`, so the re-approval records the same hash, and the record still matches it at step 5 of `resume`. The
refusals at `:141` and `:155` come from `hw_check_approved`'s lint, which runs before any copy is written or read.
The test-writer confirms this on both mocks before T1 is done (design.md); if `:162` fails, T1 parks naming it.

**One more, tonight with the skill's (D-5 A): `tests/lib.sh:10`**, `HAWTHORNE_APPROVED` added to the `unset` list (Needs attention 2).

**No edit, but each holds the implementer to something:**

| locked test | what it pins | the constraint |
|---|---|---|
| `test-hawthorne-overlay-cross-session.sh:141-143`, `:155-158` | start and resume refuse an edited overlay with the lint's message naming the fix, and start no session | `hw_check_approved` stays first in `cmd_start` and `cmd_resume`; the copy is written or compared only after it |
| `test-hawthorne-overlay-onfailure.sh:83-87` | sources `overlay.sh` with only `CORE_HOME`, `OVERLAY` and `RUN_JSON` set (under `set -u`) and calls `hw_approval_hash` | `hw_approval_hash` keeps its name, its inputs and its output; `overlay.sh` gains functions only, no top-level code (the gate sources it too, `hooks/hawthorne-gate.sh:74`) |
| `test-hawthorne-overlay-onfailure.sh:95-111` | resume, with each wrong overlay and a re-recorded `.approved.sha`, is refused by the lint, never "changed after it was approved" | as above; the copy check never runs before the lint |
| `test-hawthorne-overlay-onfailure.sh:112-123`, `:166-168` | the session started after a re-approval gets `--settings` with `"onFailure": "block"` on the guard; resume after an identical re-approval goes ahead | the stub copies whatever `--settings` names, so the copy must be the live overlay byte for byte (it is: `hw overlay` rewrites the same bytes) |
| `test-hawthorne-overlay-onfailure.sh:191-197` | MIGRATION.md has one `## 0.8.3 to 0.9.0` heading | T5 adds lines inside that section, never a second heading |
| `test-hawthorne-session-env.sh:149-150` | no `hooks/*.sh`, `lib/kit-*.sh` or `policy.sh` contains the text `HAWTHORNE_RUN` | the gate's new lines and comments never name `HAWTHORNE_RUN` (say "the run's other variables", or nothing) |
| `test-hawthorne-session-env.sh:78-89` | a segment's argv: one word an argument, `--disallowedTools=AskUserQuestion` one word, the prompt last and once; `HAWTHORNE_RUN` is the run id | `HAWTHORNE_APPROVED` goes in the environment beside `HAWTHORNE_RUN` (`session.sh:249`), never in argv; `--settings` keeps one word for the path |
| `test-hawthorne-heartbeat-notes.sh:114-117`, `:302-306` | heartbeat notes counted by `^heartbeat (sent\|not sent)`; start's stdout holds no `[Nn]otifier\|NOTIFY_CMD\|HAWTHORNE_NOTIFY` | new run notes and R2's line use none of those words. No test counts all of a run's notes (`nlog` is only an offset) |
| `test-hawthorne-dirty-newline-names.sh:229-234` | a start refused for a dirty tree records no `base_sha` and never reaches the launch | writing the copy before that refusal is harmless (a throwaway `HOME`); it sets nothing in the run file |
| `test-contract.sh:130-133` | a weakened variable or file refuses `start`; `CLAUDECODE` refuses it | unchanged order after the copy is written |
| `test-moab.sh:178-179` | `hawthorne approve`'s output on a stage doesn't contain `hawthorne start` | R1 changes what approve records, not what it prints |
| `test-moab.sh:271-286` | a stage stopped and resumed with no overlay change goes ahead | resume's step 3 passes when copy and live are equal; nothing new is asked of `moab resume` without flags |
| `test-moab-why-file-0-8-1.sh:244`, `:250`; `test-kit-info-fold.sh:154-166`; `test-release-files.sh` | `moab --help` is 23 lines and `bin/moab:24` starts `# Exit: `; `hawthorne --help` keeps the fold line under `/hawthorne run` and ends on `HAWTHORNE_NOW`; AGENTS.md's ranges print exactly `--help` | help lines edited in place only (`bin/hawthorne:5`, `:8`; `bin/moab:14`, `:18`) |
| `test-hawthorne-ship-base-sha.sh:128`, `test-hawthorne-review-r1.sh:151`, `test-core-0-8-2-review-r1.sh:285`, `test-hawthorne-spec-verdict-0-8-2.sh:53`, `:218`, `:265` | `hawthorne next`'s action and fields with `.per_session` unset | R22: with `.per_session` null, `cmd_next`'s output is unchanged byte for byte |
| `tests/stub-claude.sh:58-60` | the shared stub lead loops on `next` until `stop` | never used with `--per-session` (Needs attention 5) |
| gate callers (`test-contract.sh:152`, `test-hawthorne-guard-tighten.sh:172`, `test-hawthorne-ask-rules.sh`, `test-agents-one-git-command.sh`, `test-hawthorne-guard-r4b-0-6-2.sh:50`, `test-hawthorne-guard-r6-0-6-2.sh`, the `k3` tests) | the gate answers from `$main/.agent/hawthorne/settings.json`, within its deadline | with `HAWTHORNE_APPROVED` unset the gate does exactly 0.8.3's work (R14) |

Every locked test that starts a run uses `tests/lib.sh`'s throwaway `HOME` (`:8`), so copies land under `$WORK`, which
the sandbox can write. No locked test reads the run file's whole shape, so `.per_session`, `.finished_at_launch` and
`.approved.in_claude_code` break none; `run-<id>.md` (`lib/hawthorne/run.sh:117`) prints `.approved.at` only.

## Defaults taken (so nobody asks)

- *Sizes count the new tests*, as the S1 plan did, so T2 to T4 are M where tasks.md says S.
- *T3 owns a helper next to `cmd_next`* in `lib/hawthorne/run.sh` (the shared checkpoint condition), not `cmd_next`
  only, if the open question is answered A.
- *`.finished_at_launch` is set at every launch* (design.md), with `.per_session` null too. R22 is about `next`'s
  answers and the supervisor's actions; no locked test reads the field.
- *Directory modes:* the levels `approved/`, `<key>/` and `<run>/` are 700 (made under `umask 077`, and `chmod 700`
  when they exist); a parent that already exists (`~/.local/state`, `~/.local/state/<KIT_NAME>`) is left as it is.
  A path component that is a symlink refuses (R5).
- *R2's line* is printed by `start` and `resume` both, just before `hw_launch`.
- *A failed `hw_check_copy` at resume* (step 5, for instance the record's hash differs from a re-recorded
  `.approved.sha`) names the check and the fix: `hawthorne approve`, then `hawthorne resume <run> --new-overlay`.
- *`--per-session N`* accepts `^[0-9]+$` (read base 10); `start` refuses 0, `resume --per-session 0` stores null.
- *The checkpoint note* is `checkpoint after <n> tasks; starting a fresh session`, and it does `.restarts += 1`, in
  place of the "lead ended with work left" note.
- *Moab refuses a flag it doesn't know* on `start` and `resume`, naming it (today extra words are ignored, so a
  mistyped `--per-sesion 3` would start without checkpoints). No locked test passes `moab start` or `resume` an extra
  word. T5 lists it under behaviour changes.
- *No e2e task:* `kit-info slots e2e` gives the kit's Playwright slot, for UI journeys and HTTP endpoints. This spec
  changes shell libraries and a hook; the new tests drive the real commands and hooks on scratch copies of both mocks.
- *No formal model* (design.md).

## How the tasks run

- One package; `agent-verify paths` shows no package graph. A task's verify is its named test files, run with bash.
  The lead runs `agent-verify fast` (27-28 minutes, in the background, one at a time) after each merge into the
  stage branch, and `full` once per reviewed head.
- Inside each id, tests first: the test-writer commits only its new test file, `test(Tn): …`, red where the plan says
  so. The implementer runs `git merge --ff-only <the test-writer's branch>`, changes only the files it owns, and
  commits `feat(Tn): …` (T5: `docs(T5): …`). Only the implementer's branch merges into the stage branch. Each commits
  before it reports. A wrong committed test is fixed in another new file, never edited.
- T1 to T3 all edit `lib/hawthorne/session.sh`, so the chain is serial; each starts from a stage branch that holds the
  one before. A task that needs a file it doesn't own stops and reports it.
- **Every new test file** (R28): mode 100755 before its first commit; `shellcheck -x -S style` clean from the repo
  root (shellcheck 0.11: SC2329, and SC2154 for `printf -v` names); no run of twelve digits (run ids such as
  `20261218T220000Z` are fine; write `touch -d @<epoch>`); `tests/test-clean.sh` passes. It sources `tests/lib.sh`,
  `unset`s `HAWTHORNE_APPROVED`, `HAWTHORNE_RUN` and `HAWTHORNE_NOW` at the top, calls the core by path (`$CORE/bin/…`,
  `$CORE/hooks/…`), works under `$WORK` with the throwaway `HOME`, runs on both mocks, uses synthetic data, needs no
  git history and measures no time. Capture first, then grep. Each guard-side requirement has both sides: the refused
  case and its nearest neighbour that passes.
- **Property cases** (R15) use a fixed seed, print it and the failing case, and fail if fewer than 100 cases ran.
- Commit named paths only, never `-A` or `.`.

### For the implementer briefs (S1b journal, design.md)

- A subshell that answers by exit status needs a status of its own for "no match", since bash exits 1 on a fatal
  error.
- Check here-string loops with `|| exit 2` (or `|| return 1`).
- Test `-f` together with `-x`, since a directory is executable.
- Never turn a failed `ka_get` into an empty list.
- Run `agent-verify full` once per reviewed head, never beside another test run (each takes 27 to 28 minutes).
- In a campaign stage, the review goes at `.agent/review/ship/core-0-9-0-s2-core-0-9-0-approve.md` (B-179).

## Tasks

### T1: C-32, the copy at start and resume
- goal: `.approved.in_claude_code`, the approval line at launch, the approved copy and its record written by `start`
  and `resume`, `resume` refusing a changed overlay, `--new-overlay` with its allow-rule diff, the record rewritten on
  `--budget`, and a copy for a run that has none
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R9 (and R26 for `bin/hawthorne`, R28)
- size: M (code ~90 lines; the test ~250)
- milestones: M2
- deps: none
- owns:
  - test-writer: `tests/test-hawthorne-approved-copy.sh` (new)
  - implementer: `lib/hawthorne/overlay.sh` (`cmd_approve`, `hw_approval_hash`, and the new `hw_approved_dir`,
    `hw_approval_hash_of`, `hw_write_approved`, `hw_check_copy` after `hw_check_approved`);
    `lib/hawthorne/session.sh` (`cmd_start`, `cmd_resume`); `bin/hawthorne` (help lines 5 and 8 only)
- verify: `bash tests/test-hawthorne-approved-copy.sh && bash tests/test-hawthorne-overlay-cross-session.sh && bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-hawthorne-heartbeat-notes.sh && bash tests/test-hawthorne-session-env.sh && bash tests/test-hawthorne-dirty-newline-names.sh && bash tests/test-kit-info-fold.sh && bash tests/test-release-files.sh && bash tests/test-contract.sh`
- risk: high. It decides what a run launches under (the trust root of C-32) and must fail closed (R5); every locked
  start and resume runs through it.
- **Red before the change** (both mocks, a stub lead that records `--settings` and ends the run):
  - R1: `approve` with `CLAUDECODE=1` records `in_claude_code: true`, with it empty or unset `false`; it doesn't refuse.
  - R2: start's and resume's stdout hold `approved <at>, in your shell` (or `inside Claude Code`); a run file whose
    `.approved` lacks the field prints `approved <at>`.
  - R3, R4: after start, `$HOME/.local/state/<KIT_NAME>/hawthorne/approved/<16 hex>/<run>/` holds `settings.json`
    equal to the live overlay byte for byte and `record.json` with `approval` equal to `.approved.sha`, `copy_sha` its
    sha256 and `by: "start"`; modes 700 and 600; two repos with the same run id get different `<key>`s.
  - R5: an unwritable `approved/` directory (mode 500; skipped as root, saying so), or a `HOME` that is empty or not
    absolute, refuses start naming the path, and no session starts.
  - R6: live overlay changed and approved again after start: resume refuses (exit 2), naming `hawthorne resume <run>
    --new-overlay`, and starts no session; its neighbour, an identical re-approval, goes ahead.
  - R7: with `--new-overlay`, resume prints the allow rules added and removed (`+ Bash(…)`, `- Bash(…)`), rewrites
    the copy and record (`by: "resume --new-overlay"`) and goes ahead; with the overlay failing `hw_check_approved`,
    `--new-overlay` still refuses with today's message.
  - R8: `resume --budget 1h` rewrites the record with the new `.approved.sha` (`by: "resume --budget"`).
  - R9: with the copy directory removed, resume writes a fresh one as start does.
- **Green already, pinned:** the refusals of an edited overlay at start and resume keep today's messages and come
  before any copy is touched; `hw_approval_hash`'s output for a fixed overlay and run file is unchanged.
- **Traps:** `hw_approval_hash` keeps its name and inputs (`test-hawthorne-overlay-onfailure.sh:83-87`); new code in
  `overlay.sh` is functions only. Write each file to a temp file in the same directory, then `mv`; read it back and
  compare with `cmp -s`. `XDG_STATE_HOME` is never read (design.md). The approval hash's inputs don't change (R28).

### T2: C-32, every session on the copy
- goal: the supervisor checks the copy before each session and stops as `other` when a check fails, launches with
  `--settings <copy>` and `HAWTHORNE_APPROVED`, and the gate answers from that file only, denying when it can't
- requirements: R10, R11, R12, R13, R14, R15, R16
- size: M (code ~30 lines, the gate ~12 of them; the test ~250)
- milestones: M2
- deps: T1
- owns:
  - test-writer: `tests/test-hawthorne-approved-copy-sessions.sh` (new)
  - implementer: `lib/hawthorne/session.sh` (`hw_segment`, `hw_supervise`); `hooks/hawthorne-gate.sh`
- verify: `bash tests/test-hawthorne-approved-copy-sessions.sh && bash tests/test-hawthorne-ask-rules.sh && bash tests/test-hawthorne-guard-tighten.sh && bash tests/test-agents-one-git-command.sh && bash tests/test-hawthorne-guard-r6-0-6-2.sh && bash tests/test-hawthorne-session-env.sh && bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-contract.sh`
- risk: high. The gate answers every prompt of the night and must deny on any failure; the supervisor's check is what
  stops a run whose overlay or approval was tampered with.
- **Red before the change:**
  - R10, R13: each session's argv has `--settings <the copy's absolute path>`, and its environment has
    `HAWTHORNE_APPROVED` set to that path.
  - R11, R12: before a later session, each of these stops the run with `stop_reason` `other`, a `stop_detail` naming
    the check, and no new session: the live overlay changed; the copy changed; the copy deleted; the record's
    approval differing from a forged `.approved.sha`. The report shows `stopped: other`.
  - R14: with `HAWTHORNE_APPROVED` set, the gate approves a command on the copy's allow list and denies one only the
    live overlay allows; it denies every request, with a reason, when the variable names a missing file, a directory,
    a relative path, an unreadable file (skipped as root), invalid JSON or a JSON array.
  - R15 [PROPERTY]: at least 100 generated write sequences to the live overlay between sessions (overwrite, delete,
    add a rule, change one byte, forge `.approved.sha`): each next session runs on the approved bytes and the gate
    answers from the approved list, or the run stops as R12 says before that session.
- **Green already, pinned:** R14's unset case: the gate reads `$main/.agent/hawthorne/settings.json` as 0.8.3 does
  (the locked gate tests); R16: the run guard still refuses `hawthorne approve`, `start`, `resume` and `overlay`.
- **Traps:** the gate never names `HAWTHORNE_RUN` (`test-hawthorne-session-env.sh:149-150`); its check of the
  variable runs only when it is set, so the unset gate does no more work (its deadline). Don't touch
  `hooks/hawthorne-guard.sh` or `lib/hawthorne/policy.sh` (R16). The 12 stop reasons stay (R12). The property
  case may drive `hw_check_copy` and `hw_segment` through a driver that sources the core's libs, as
  `test-hawthorne-dirty-newline-names.sh` does, rather than a full run per case.

### T3: C-39, per-session checkpoints
- goal: `--per-session N` on start and resume, `.finished_at_launch`, the checkpoint in `hawthorne next`, and the
  supervisor's fresh session without a stall
- requirements: R17, R18, R19, R20, R21, R22, R23 (R24 is the user's locked edit)
- size: M (code ~45 lines; the test ~200)
- milestones: M2
- deps: T2, and the open question's answer
- owns:
  - test-writer: `tests/test-hawthorne-per-session.sh` (new)
  - implementer: `lib/hawthorne/run.sh` (`cmd_next`, and one helper next to it for the checkpoint condition);
    `lib/hawthorne/session.sh` (`cmd_start`, `cmd_resume` flag parsing, `hw_segment`, `hw_supervise`)
- verify: `bash tests/test-hawthorne-per-session.sh && bash tests/test-hawthorne-heartbeat-contract.sh && bash tests/test-hawthorne-ship-base-sha.sh && bash tests/test-hawthorne-heartbeat-notes.sh && bash tests/test-hawthorne-spec-verdict-0-8-2.sh && bash tests/test-contract.sh && bash tests/test-moab.sh`
- risk: medium. It changes the supervisor's loop and `next`, which every run reads; off by default (R22).
- **Before it starts:** the open question is answered. On any answer but A, T3 follows it; with none, it parks.
- **Red before the change** (its own stub lead, which marks tasks done or parked in the run file and ends its turn
  on `checkpoint`):
  - R17: `start --per-session 2` stores 2; `start --per-session 0`, `-1`, `x` and a missing value refuse; `resume
    --per-session 0` stores null, `resume` without the flag keeps the value.
  - R18: each launch records `.finished_at_launch` as the count of done and parked tasks then.
  - R19: with N=2, after two tasks finish (one done and one parked counts), `next` returns `{"action":
    "checkpoint", "finished": 2, "then": …}` in place of the task; after one, the task.
  - R20: a stop file, or every task finished, gives `stop`, never `checkpoint`.
  - R21: the supervisor starts a fresh session after a checkpoint, adds the note, and three checkpoints in a row
    never stop the run as `lead-stalled`.
  - R23: `next` with no session going never returns `checkpoint`.
- **Green already, pinned:** R22: with `.per_session` null, `next`'s output and the supervisor's notes for the same
  run file are as without the change.
- **Traps:** a `stop` still wins inside the jq program (R20): only a would-be `task` or `spec` is replaced.
  `tests/stub-claude.sh` doesn't know `checkpoint`. `--per-session` isn't part of the approval hash.

### T4: Moab passes the flags on
- goal: `--per-session N` on `moab start` and `moab resume`, `--new-overlay` on `moab resume`, and their help lines
- requirements: R25, R26 (for `bin/moab`)
- size: M (code ~20 lines; the test ~150)
- milestones: M2
- deps: T3
- owns:
  - test-writer: `tests/test-moab-flags-0-9-0.sh` (new)
  - implementer: `lib/moab/stage.sh` (`cmd_start`, `cmd_resume`); `bin/moab` (help lines 14 and 18 only)
- verify: `bash tests/test-moab-flags-0-9-0.sh && bash tests/test-moab.sh && bash tests/test-moab-why-file-0-8-1.sh && bash tests/test-release-files.sh`
- risk: medium. These are the user's commands; they must keep refusing inside Claude Code and stay preflight-first.
- **Red before the change:** on both mocks, `moab start <c> --per-session 2` (also after `--usage-reset`) leaves the
  stage's run file with `.per_session` 2; `moab resume <c> --per-session 0` stores null; `moab resume <c>
  --new-overlay` after a changed, re-approved overlay goes ahead where plain `moab resume` refuses naming the flag;
  an unknown flag refuses, naming it; `moab --help` lists the flags on lines 14 and 18.
- **Green already, pinned:** `moab start` and `resume` with no flags behave as before; `CLAUDECODE` refuses both.
- **Traps:** `moab` checks nothing about N; `hawthorne` does. Pass the flags after the run id. Keep `--help` at 23
  lines.

### T5: Release notes and MIGRATION.md
- goal: `release-notes.md` with the behaviour changes, the copy's path, the new flags and the known limits, and
  MIGRATION.md's lines in the `0.8.3 to 0.9.0` section
- requirements: R27
- size: S (docs ~80 lines)
- milestones: M2
- deps: T4
- owns: `docs/specs/core-0-9-0-approve/release-notes.md` (new); `MIGRATION.md` (lines inside `## 0.8.3 to 0.9.0`,
  before "Stage S9 completes this section."). No test-writer: it changes no code.
- verify: `bash tests/test-clean.sh && bash tests/test-migration.sh && bash tests/test-hawthorne-overlay-onfailure.sh`
- risk: low. Docs only; S9 copies them into CHANGELOG.md.
- **Must hold:** the copy's path and modes; that `start` and `resume` write it and `resume` refuses a changed overlay
  without `--new-overlay`; that a run stops as `other` when a check fails; `--per-session` (off by default) and what
  it counts; Moab's pass-through and its refusal of unknown flags; Known limits: the user's sandbox write list
  reaching `~/.local/state/<KIT_NAME>/` (unchecked), old copies never removed, `--new-overlay`'s diff showing allow
  rules only (not scope); the test files from `git diff
  --name-only main HEAD -- tests/`, checked again after every fix round; open review findings under Known limits.

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | M | - | M2 | C-32: the approved copy at start and resume |
| T2 | M | T1 | M2 | C-32: every session on the copy, and the gate reading it |
| T3 | M | T2 | M2 | C-39: per-session checkpoints |
| T4 | M | T3 | M2 | Moab passes --per-session and --new-overlay on |
| T5 | S | T4 | M2 | Release notes and MIGRATION.md |

```mermaid
graph LR
  T1["T1 C-32 copy at start/resume"] --> T2["T2 C-32 sessions and gate"]
  T2 --> T3["T3 C-39 checkpoints"]
  T3 --> T4["T4 moab flags"]
  T4 --> T5["T5 release notes"]
```
