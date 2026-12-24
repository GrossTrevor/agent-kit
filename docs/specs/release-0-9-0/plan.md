# release-0-9-0: plan

Release 0.9.0 (roadmap row REL-0.9.0, backlog B-28), stage S9 of Moab campaign core-0-9-0, the campaign's last: one
unattended Hawthorne night from main, 10 h budget, one foreground task at a time. Inputs: requirements.md (R1-R16,
milestones M1 and M2, approved 2026-12-24), design.md, tasks.md (T1-T5), campaign.md (S9's exit criteria), the eight
release-notes files (`docs/specs/core-0-9-0-{overlay,approve,locked,report,metrics,notify,gate,fixes}/release-notes.md`),
0.8.3's release (the `v0.8.3` tag, `0248669`), MIGRATION.md's `## 0.8.3 to 0.9.0`, and release-0-8-0's plan, which this one
follows. `kit-status decision list release-0-9-0` has none yet; `decision list repo` has D-1 to D-10, all decided, and
repo D-8 A (a minor release adds keys and commands, each defaulting to the release before's behaviour) applies.
`kit-info slots e2e` is Playwright (UI journeys and HTTP endpoints); this release changes neither, so no e2e task.

Facts below were read on 2026-12-24 from main at `887f1b2`. S8 is already merged there (`0134b14`, PR #53), so
core-0-9-0-fixes's release notes are read from main. T1 and T2 recount everything on the ship branch; a number that
differs is a fact for the evidence, not a failure.

**By day, in this order (the 2026-12-24 check-in):**
1. The lead commits the spec (requirements.md's status line is still uncommitted) and this plan on main. Hawthorne reads
   plan.md from the stage branch named by `--ship` first, then `ship/<slug>`, then main (AGENTS.md, Moab).
2. The lead files D-1 (Needs attention 1) into release-0-9-0's log and commits `decisions.md` on main.
   The user answers it with `/decide release-0-9-0`. If D-1 is A, the user applies the hawthorne skill's text and its
   render sum on main now.
3. The lead edits S9's `Covers:` line in campaign.md (Needs attention 3) and commits it on main. The user approves
   campaign.md again, pushes main (start's preflight refuses a main that origin doesn't have), then prepares and starts
   S9.

**The night runs T1, T2, T3 and T4,** with the review and its fix round inside T4, before release-check. T5 is the
lead's at the check-in after S9 (campaign S9 exit 4), never in the night.

## Open questions

None that stop the night. The decision this plan raises (D-1) is under Needs attention, with the default the night
takes if nobody answers. Nothing in the spec needs a production action: syncing, installing, tagging,
pushing, the PR and the GitHub release are the user's (R15).

## Needs attention

1. **D-1 (to be filed): the hawthorne skill's text for run notes, wip branches and action scripts.** It decides one
   Known limit's wording in T2, and whether the user makes a pinned edit before prep. Default if unanswered: B. The brief
   passes `dec_lint`; to file it, copy it from its heading to its last line into `.agent/tmp/release-0-9-0-d1.md`:

### D-1: Does 0.9.0 ship the hawthorne skill's text for run notes, wip branches and action scripts?            [blocks: T2 (one Known limit's wording), the S9 prep]  [reversible: yes]
**Why it matters now:** core-0-9-0-report D-2 A put this text in 0.9.0, applied at S6's check-in. It wasn't applied, and only the user can apply it, before S9 is prepared. Without it, a lead learns `note`, `park --branch` and `# spec:` headers only from `hawthorne --help`.
**Context:** The four sentences are in `docs/specs/core-0-9-0-report/design.md`, "The skill's text". `skills/hawthorne/SKILL.md` last changed in 136283e (S2). It is a pinned source, so applying it also moves `tests/fixtures/render-0.4.0.sha256`, as 136283e, 7ee6736 and 5178b0a did this campaign. That brief named this fallback ("S9's check-in applies it instead, about 10 minutes"). This spec's design.md says no locked edit, because no S9 task needs one.
**Options:**
  A. The user applies the text and its sum on main before prep. T2 lists the commit with the other user edits and drops the Known limit. About 10 minutes.
  B. Ship without it. T2 says the skill doesn't mention the verbs in 0.9.0, and the check-in after S9 files a follow-up. This supersedes report D-2 A.
  C. Defer: B, the default the night takes.
**Recommendation:** A, because report D-2 A already chose this, at this cost. Confidence: medium.
  What would change it: no attended time before prep. If it turns out wrong: a test reading the skill fails at preflight; revert the one commit.
**Timeline impact:** A: about 10 minutes before prep. B and C: none.

2. **Fixed in the spec, so no D-2.** requirements.md (R5 to R7) and design.md kept release-0-8-0's numbering (T3 for the
   release-file checks); the lead changed them to T2, as tasks.md has it, and named the v0.8.3 tag for every 0.8.3
   comparison, before the spec and plan were committed.

3. **Keep T5 out of the night with campaign.md's `Covers:` line.** S9 reads `- Covers: release-0-9-0` with no task list,
   so `moab prep` runs `hawthorne init` without `--only` (`lib/moab/stage.sh:140`) and the run would import T5, which a
   night can't do (a night runs the installed 0.8.3, whose overlay has no `kit-status backlog` rule). Parked, T5 would end
   the spec `complete: false`, and the skill would then skip `full`, the review and the verifier. Write
   `- Covers: release-0-9-0: T1 T2 T3 T4` (S1b's form, campaign.md:72). Exit criterion 1 already says "every
   release-0-9-0 night task", so it needs no rewording. campaign.md's sha changes, so the user approves it again.
4. **Every task here commits no test and gets no test-writer.** R16 forbids adding or editing a test file. Hawthorne runs
   the test-writer unless the plan says its tests are already committed: each task below says so, and names the
   committed tests that check it. T1 and T4 commit nothing of their own and run in place, in the main checkout on the
   ship branch (`hawthorne task release-0-9-0 <id> done --branch <ship>`); T4 must, because `tools/make-release.sh`
   writes `dist/` in the checkout it runs in. T2 and T3 are an implementer's each (a worktree is fine). Brief
   implementers to edit only with the file tools, to commit before they report, and not to run `agent-verify` (S5
   journal): the lead runs it after each merge.
5. **R7, recounted on main.** From a child bash that sources each `lib/adapter.sh` with no adapter, whole
   `NAME|kind|default|description` entries: `KA_KEYS` has 112 entries against the v0.8.3 tag's 108. Four new names
   (`NOTIFY_ACTIONS`, `OVERLAY_ASK_RULES` default `allow`, `OVERLAY_RULE_REFUSE`, `OVERLAY_STAR_PREFIXES`), none removed;
   `GUARD_HOOK`'s kind `s` became `a` (and its description changed); `SECOND_OPINION_ASK_CMD`'s default became
   `codex exec --skip-git-repo-check "<prompt>"`. `KA_FUNCTIONS` grew from 11 to 12 names (`kit_review_units`), none
   removed. Every one is named by the notes and already has its MIGRATION.md row (`MIGRATION.md:118-121`, `:145`,
   `:165`). The tag's `lib/adapter.sh` is byte for byte `f9e8a73`'s, the commit the spec first named.
6. **The Tests bullet (R4) diffs against the v0.8.3 tag (`0248669`), as every check does.** The spec first named
   `f9e8a73`, but 0.8.3's review fix rounds landed after it (`9d52571` added `tests/test-core-0-8-3-review-r1.sh`, which
   0.8.3's own entry names). `git diff --name-only --diff-filter=A 0248669 HEAD -- 'tests/test-*.sh'` lists 58 new test
   files, each named in some spec's notes; with fixtures, 99 added files (41 under `tests/fixtures/metrics/`).
   `--diff-filter=M` lists 18, exactly the user's locked edits and mock additions the notes name: `40405c9` and
   `1471448` (overlay), `136283e` (approve), `7ee6736` (notify), `bb8318f` (gate), `5178b0a` (fixes), and the mock lines
   of overlay, report and notify. If D-1 is A, the user's skill commit is the seventh edit. The spec now names the tag for
   `KA_KEYS` and the re-approval diff too.
7. **R5, recounted:** 38 bold spans in the eight notes' "CHANGELOG lines" and "Known limits" (overlay 5, approve 4,
   locked 3, report 7, metrics 2, notify 4, gate 6, fixes 7), all distinct. Several hold a code span (`kit-metrics report
   [--since D] [--json]`, `` `GUARD_HOOK` ``); compare them verbatim, code spans included. No code span in those sections
   holds `**`. design.md's eight bold lead-ins are added to the entry; they are not among the 38.
8. **Known limits a later spec of the same release fixed.** Carried as written, these would be false for 0.9.0:
   approve's "The morning report (`lib/hawthorne/report.sh:74` and `:311`) still evaluates ..." (fixed by
   core-0-9-0-report, B-180), and the report's own two lines it promises "below"; report's bold
   `**Open review finding (r3, low, not fixed: the night's budget ran out).**` (fixed by core-0-9-0-fixes, B-229: keep the
   span verbatim for R5 and say it was fixed); report's "The hawthorne skill doesn't mention the new verbs until S6's
   check-in (D-2 A)" and its CHANGELOG line "D-2 A: ... waits for S6's check-in" (S6's check-in didn't apply it:
   `skills/hawthorne/SKILL.md` last changed in `136283e`; write what D-1 decides). Carry each with what happened, so no
   behaviour is dropped and none reads wrong (R4). Drop working notes that aren't limits: gate's "To file in the backlog
   at the check-in, once S6 is merged" preamble, and metrics' "narrow it at the check-in" aside on B-236.
9. **MIGRATION: what S9 adds, by spec, and what is already there.** The section (`MIGRATION.md:876-919`, 44 lines) has
   B-137's paragraph, the re-approval paragraphs, the approved copy, `--per-session`, unknown flags and the pinned table.
   S9 adds: the sync and reinstall steps first; overlay's two lines (`GUARD_HOOK` as an array in `kit-info --json`; two
   `GUARD_HOOK` lines now both asked); report's verbs, template prefixes, run-file fields and `--json-schema` use;
   metrics' four lines (two verbs, `KIT_METRICS_TRANSCRIPTS`, `kit-status estimate` shadowing a spec slugged
   `estimate`, the moved `--help` ranges); notify's `NOTIFY_ACTIONS`, the hook, the user's own Notification hook to
   remove by hand, and agents refused `set phase approved`; gate's three lines; fixes' five lines, not B-137's paragraph
   or table cell again (S8 journal). Keep `test-second-opinion-default-0-9-0.sh`'s R4 sentence intact ("own value ...
   unaffected", "workspace kit ... own value ... adds ... flag", one sentence each) and
   `test-hawthorne-overlay-onfailure.sh`'s R20 words (one heading, `0.8.3`, `hawthorne overlay`, `hawthorne approve`,
   `again`). Expect 110-150 lines when done. Lists and step blocks only (R6): no new table row, and no second line
   holding ``| `SECOND_OPINION_CMD` (0.8.0) |`` (`tests/test-lean-keys-0-8-0.sh` wants exactly one).
10. **MIGRATION must not name a kit.** `tests/test-migration.sh` refuses kit names and `/web-` anywhere in MIGRATION.md
    (R9). notify's text says to edit `~/.claude/settings.json` by hand: keep it generic ("your own Notification hook
    with no matcher, in your Claude Code user settings").
11. **The re-approval line (R6), as read on main.** `git diff v0.8.3 HEAD -- lib/hawthorne/overlay.sh templates/`
    changes `hw_approval_hash` into `hw_approval_hash_of <overlay> [<run file>]` (`overlay.sh:445`), which hashes the
    run file's `.pinned` rows only when there are some (locked notes: with nothing pinned the hash is 0.8.3's), adds
    the onFailure lint and the `kit-status backlog add` core rule, and `templates/campaign.md` gains one line (the
    `Stack:` comment). So: an overlay 0.8.3 wrote fails the lint at approve, start and resume (already in the section);
    a run 0.8.3 started has no approved copy until a 0.9.0 resume makes one (approve notes). T2 re-reads this on the
    branch and says what it read (R6: checked, not assumed).
12. **R8: README needs two Layout lines, not none.** 0.9.0 added `hooks/kit-notify.sh` (notify's `action-notify` hook) and
    `lib/plan-pins.sh` (locked), and neither spec touched README's Layout. The `hooks/` row "kit-*.sh  the kit's four hooks
    (Bash guard, test guard, verify-stamp Stop gate, format-and-lint)" now misses action-notify; T2 adds it to that row
    (the count was already short of `kit-record-verify.sh` in 0.8.3: correct it on the same line, or list it for the
    backlog). T2 adds `plan-pins.sh` to the `lib/` row. AGENTS.md: nothing for R8. Its "Three hooks a kit installs" line
    names the guards and the Stop gate the paragraph is about, and was partial before 0.9.0 (for the backlog). README's
    kit-metrics and kit-status lines and AGENTS.md's `--help` ranges are already 0.9.0's (metrics' commit).
13. **Size of T2: L, not tasks.md's M.** The eight notes hold 312 non-blank lines of "CHANGELOG lines", 230 of "Known
    limits" and 39 of MIGRATION text; 0.8.0's entry is 578 lines (`CHANGELOG.md:177-754`) and its MIGRATION section 132.
    Expect 550-700 lines of CHANGELOG and 70-110 added to MIGRATION. It can't be split: design.md makes it one release
    commit, `release: 0.9.0 (VERSION, CHANGELOG, MIGRATION 0.8.3 to 0.9.0)`.
14. **R12's list: 164 files, run all of them.** `grep -l 'docs/specs' tests/test-*.sh` lists 164 on main, plus
    `tests/slot-fixtures.sh` (a helper, noted separately). 35 of them are new since 0.8.3; none reads the core's own
    `$CORE/docs/specs` (grep). The planner ran four of the new ones in a `git archive` copy of main without
    `docs/specs/`: `test-plan-pins-flag.sh` 97/97, `test-status-backlog-rows-0-9-0.sh` 140/140,
    `test-status-approve-user-0-9-0.sh` 261/261 and `test-status-estimate-0-9-0.sh` 233/233.
15. **The vendored copy goes under `$TMPDIR/vendored-check/`,** outside any git checkout, so `git rev-parse
    --show-toplevel` fails there and the tests take the vendored path (release-0-6-2 plan, Needs attention 2).
16. **Scratch files of T2 go under `$TMPDIR`, never `.agent/tmp/` in the worktree.** In a linked worktree
    `tests/test-clean.sh` scans untracked files too (CLAUDE.local.md), and R9's pattern file holds the very words it
    refuses. Write the pattern file with the Write tool and use `grep -f`, never the words on a command line.
17. **Long runs go in the background, one at a time.** `agent-verify fast` runs `tests/run.sh` every time
    (`EXTRA_FAST_CMD`), 27-35 minutes now (S1b and S7 journal); `full` about 35; `tools/release-check.sh` about 40 (its
    sync runs the release's whole `tests/run.sh`, 418 test files); T1's loop about 60-80 (0.8.0's 116 files took about
    45). All exceed the 600 s foreground limit. Never two in one checkout, and never `full` beside release-check or T1's
    loop: timing tests slow under load (CLAUDE.local.md; S8 journal). The `agent-verify` on PATH is the installed 0.8.3,
    so 0.9.0's driver is exercised by `tests/run.sh` and release-check only.
18. **The review comes inside T4, before release-check (R13, R14).** Order: T2 and T3 merged; `agent-verify full` started
    in the background on that head, with the reviewer started beside it (S4, S6, S7 journal: the reviewer reads and
    diffs, and runs only small locked tests); one fix round on the confirmed findings; a short round 2 on the fix diff
    that also compares the head with main (S7 journal); `full` once more on the approved head; release-check; make-release.
    design.md says a fix round on release text needs no second review, and AGENTS.md asks for one only for guards, hooks
    and the installer; round 2 is here because without it the review file's line 1 stays `fix-needed`, and
    `kit-status --check` then reports a mismatch, which the campaign's Definition of done forbids.
    - The review the run reads is named after the stage branch: the main checkout's absolute
      `.agent/review/ship/core-0-9-0-s9-release-0-9-0.md` (S1b journal). Brief the reviewer with that path; before round
      2, the lead copies round 1 to `...-r1.md`, and the last round's verdict stays in the plain file.
    - The reviewer brief says, from the S8 journal: **a refused command ends that line of work, with no retry in another
      form;** the release has no guard change, so read and diff, and to exercise a guard use the committed tests (R16's
      locked files), never a hand-made repro.
    - If Codex prints only "Reading additional input from stdin..." for 5 minutes (B-124 is still open), stop it and write
      `Codex second opinion: NOT RUN` with the reason.
    - Findings that aren't the release's go in the evidence and a "for the backlog" list; the check-in files them (a
      night's overlay has no `kit-status backlog` rule).
19. **At `spec complete`, the review and `full` are T4's.** The last `full` summary before release-check is the one for
    `hawthorne spec release-0-9-0 done --verify-line`. The verifier is told not to run `full` itself (AGENTS.md,
    Hawthorne). Release evidence goes in the main checkout's untracked `.agent/evidence/`, as 0.8.0's and 0.8.3's did,
    so writing it moves no commit. Draft it before the last `full` (S8 journal) and add the tarball's path and sha256
    after. Anything committed after the tarball (a `decisions.md` from `hawthorne decide` included) moves HEAD past it,
    because the tarball's mtime is the commit's time (`tools/make-release.sh:26`): the journal and the evidence name it,
    and the user rebuilds (R14).
20. **The CHANGELOG date** is `date -u +%F` when T2 commits (R2). The night starts 2026-12-24 Pacific and likely commits
    on 2026-12-25 UTC. A fix round on a later day keeps it.
21. **Words the run's guard refuses on a command line** (CLAUDE.local.md; `lib/hawthorne/policy.sh`): an env file's
    name, a path into the kit config directory, git's hook-skipping flag, the user's Moab and Hawthorne commands, a cloud
    provider's name, the Claude CLI's bare name as an argument, `git remote`, `git config` and `gh`. No verify line below
    holds any of them.
22. **T5 at the check-in: two entries close with part of their row deferred, and the deferred part needs an entry.**
    The campaign's Definition of done wants all 32 `done`, and each spec's notes say it closes its entries, so R11's "open
    with a note" branch doesn't apply. But B-27 (IA-14): notify D-1 A moved the Stop hook's "Your turn" push and the test
    guard's "Test edit needs your OK" push "to the backlog for 0.9.1" (notify requirements.md:10-11, :122-123), and no
    backlog entry holds them (searched for both texts). B-50: its planner half is B-202; its pinned-source half (flagging
    a task that owns an `agents/*.md` or `skills/*/SKILL.md` source) isn't built (`pp_locked` checks the test globs only,
    `lib/plan-pins.sh:93-102`) and had no entry. Both are filed (2026-12-24 check-in): B-272 (the two pushes, v0.9.1) and B-273 (the pinned-source half). Also file what T2 and T4
    list for the backlog (Needs attention 12, the review's findings, and D-1's follow-up if it is B).

## Locked-file pre-scan (campaign core-0-7-0 D-7 A, recounted for this stage)

`PROTECTED_TESTS` locks every `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and `tests/stub-claude.sh`; the run's
test guard locks `tests/*`. No task owns a test file, a fixture, a mock line, a render sum or an `agents/*.md` or
`skills/*/SKILL.md` source, and nothing is pinned (below). The locked files that read what the night writes, each run by
the task that writes it (the planner's runs on main, 2026-12-24):
- VERSION and CHANGELOG.md: `tests/test-release-files.sh` (39 checks: first `## ` heading `## <VERSION> (YYYY-MM-DD)`, no
  `## Unreleased`, README's Layout names, AGENTS.md's `--help` line), `tests/test-kit-info.sh` (187; `kit-info
  --version` reads VERSION), and the `## Unreleased` checks in twelve other files that name CHANGELOG (among them
  `test-kit-info-config-trust.sh`, `-stamp-trust.sh` and `-verify-kit.sh`).
- MIGRATION.md: `tests/test-migration.sh` (251; sections, key rows, kit names anywhere), `tests/test-lean-keys-0-8-0.sh`
  (214, about 2 minutes; Needs attention 9), `tests/test-second-opinion-default-0-9-0.sh` (220) and
  `tests/test-hawthorne-overlay-onfailure.sh` (297, about 100 s), which read the 0.9.0 section, and the tests reading
  "New adapter keys" and "New adapter.sh functions" (`test-kit-info-overlay-keys-0-9-0.sh`, `test-notify-actions-0-9-0.sh`,
  `test-review-units.sh` and older ones), which T2 leaves alone.
- README.md: `tests/test-release-files.sh` (Layout names). AGENTS.md, if T2 touched it after all:
  `tests/test-install-onfailure.sh` (its onFailure and `2.1.295` lines) and the two `--help` range tests of metrics.
- `docs/specs/roadmap-1-0/tasks.md`: `tests/test-backlog-seed.sh` (48), `tests/test-status-backlog.sh` and
  `tests/test-hawthorne-plan-verifies.sh`.
- Every tracked file: `tests/test-clean.sh` (3).
All of them pass on main today. `agent-verify full` runs every one.

## Pinned locked edits

None. No task needs a locked test, fixture, render sum or pinned source changed (design.md, "No locked edit"). The
section has no table, so `hawthorne init` reads no rows (`lib/plan-pins.sh:36`, only `|` lines under this exact heading
count), stores `.pinned` as `[]`, and the approval hash is 0.8.3's (`lib/hawthorne/run.sh:385-398`, `:522-523`). Keep
this heading exactly as written: one that begins with the same words but goes on refuses init (`lib/plan-pins.sh:37-41`).
If D-1 is A, that edit is the user's on main before prep, not the night's.

## Every task

- Git: one git command per Bash call; commit named paths only, never `-A` or `.` (bind-mounted placeholders at the
  repo root). Commit before reporting. Never resume a subagent with `SendMessage`.
- R9 for every added line: no kit name, person's name, host, account or cloud provider; no run of twelve digits; email
  addresses only at the reserved example domains (`tests/test-clean.sh`); lines of 120 characters or fewer in CHANGELOG
  and MIGRATION, as the files' own style (roadmap rows keep their length).
- Edit only with the file tools, never through a heredoc or `sed -i` (S3 and S5 journal).
- Nothing kit-specific is fixed by guessing: a fact the notes and the code don't settle becomes a brief in
  `docs/proposals/release-0-9-0-<n>.md` that passes `dec_lint` (labels in full), and the task parks.
- Never `--force`, sync into a kit, run `tools/kit-install.sh` for real, tag, push or open a PR (R15).

## Tasks

### T1: The vendored-copy check (tasks.md T1)
- verify: `cd "$TMPDIR/vendored-check" && test ! -e docs/specs && n=0 && fails=0 && for f in $(grep -l 'docs/specs' tests/test-*.sh); do n=$((n+1)); bash "$f" > "$TMPDIR/vendored-check-logs/${f#tests/}.log" 2>&1 || { echo "not ok $f"; fails=$((fails+1)); }; done; echo "vendored-check: $n files, $fails failed"; test "$n" -ge 164 && test "$fails" = 0`
- goal: every test file that reads `docs/specs` passes (a `# SKIP` counts) in a copy of the core without `docs/specs/`,
  as a kit's vendored `core/` is; any that fails becomes a brief for the user's edit (R12)
- requirements: R12, R16
- size: S (nothing committed)
- milestones: M2
- owns: nothing committed. Scratch only under `$TMPDIR/vendored-check/` and `$TMPDIR/vendored-check-logs/`. A failure:
  `docs/proposals/release-0-9-0-<n>.md`, a brief that passes `dec_lint`, and the task parks.
- in place: the lead (or an implementer without worktree isolation), in the main checkout on the ship branch, clean
  tree; `hawthorne task release-0-9-0 T1 done --branch <ship>`.
- steps:
  1. `grep -l 'docs/specs' tests/test-*.sh | wc -l` (164 on main; Needs attention 14).
  2. `git archive --format=tar -o "$TMPDIR/vendored-check.tar" HEAD`
  3. `mkdir -p "$TMPDIR/vendored-check" "$TMPDIR/vendored-check-logs"`
  4. `tar -xf "$TMPDIR/vendored-check.tar" -C "$TMPDIR/vendored-check"`
  5. The verify line, in the background (about 60-80 minutes), with nothing else running.
  6. `bash "$TMPDIR/vendored-check/tests/slot-fixtures.sh"`, and note its exit (a helper, not a test).
  7. `agent-verify fast` in the background, after the loop, for the passing line `hawthorne task ... done` takes.
- tests: already committed (the 164 locked files are the check; R16 adds none). No test-writer.
- deps: none (S8 merged and S9 prepared from main)
- risk: low. A failure parks T2 until the user decides; a locked-test edit is the user's.

### T2: VERSION, CHANGELOG and MIGRATION for 0.9.0, one release commit (tasks.md T2)
- verify: `test "$(cat VERSION)" = 0.9.0 && ! grep -qF 'Stage S9 completes this section.' MIGRATION.md && bash tests/test-release-files.sh && bash tests/test-migration.sh && bash tests/test-kit-info.sh && bash tests/test-clean.sh && bash tests/test-second-opinion-default-0-9-0.sh && bash tests/test-hawthorne-overlay-onfailure.sh && bash tests/test-lean-keys-0-8-0.sh`
- goal: the repo describes 0.9.0, in one commit, `release: 0.9.0 (VERSION, CHANGELOG, MIGRATION 0.8.3 to 0.9.0)`
- requirements: R1, R2, R3, R4, R5, R6, R7, R8, R9, R16
- size: L (Needs attention 13; one commit by design, so it can't be split)
- milestones: M2
- owns: `VERSION`; `CHANGELOG.md` (only the new entry, above `## 0.8.3 (2026-12-17)` at `:3`); `MIGRATION.md` (only
  the `## 0.8.3 to 0.9.0` section, the last, `:876`); `README.md` (the Layout block's hooks and lib rows, Needs
  attention 12); `AGENTS.md` only under R8 (nothing expected). If R7 fails: a brief at
  `docs/proposals/release-0-9-0-keys.md` and no commit. Scratch scripts under `$TMPDIR` (Needs attention 16).
- what goes in: design.md's "CHANGELOG.md" and "MIGRATION.md".
  - CHANGELOG `## 0.9.0 (<date -u +%F>)`: R3's paragraph, linking MIGRATION.md's `## 0.8.3 to 0.9.0`: the four keys and
    their 0.8.3-behaviour defaults and `GUARD_HOOK`'s new kind; the one changed default (`SECOND_OPINION_ASK_CMD`, B-137;
    a kit's own value is kept); the new function `kit_review_units`; the new commands, verbs and flags (`hawthorne start
    --per-session N`, `hawthorne resume --per-session N` and `--new-overlay`, `moab start --per-session N`, `moab resume
    --per-session N` and `--new-overlay`, plan.md's `## Pinned locked edits` table and its `sum lines:` rows, `hawthorne
    spec <slug> note <KEY>`, `hawthorne task ... park ... --branch <b>`, the `{{NOTE_<KEY>}}` template prefixes and
    `unit-step:`/`spec-step:` lines, `kit-metrics report`, `kit-status estimate`, `kit-status mark <slug> approved`, the
    `- Stack: <a> on <b>` bullet, the `action-notify` hook, `moab journal <campaign> add follow-up`; T2 rechecks the
    list against the notes); and that an overlay 0.8.3 wrote must be prepared and approved again. Then the eight blocks
    under design.md's bold lead-ins, in campaign order, with no `###`; the "Tests:" bullet (Needs attention 6);
    `**Known limits** (accepted for 0.9.0)` by spec (Needs attention 8), ending with B-124 (not in 0.9.0).
  - MIGRATION `## 0.8.3 to 0.9.0`, in `## 0.7.0 to 0.8.0`'s shape: the sync step with the 0.9.0 tarball and the
    reinstall step first (one command per fence, as design.md); every line already there kept, only "Stage S9 completes
    this section." removed; each key with its default and what a kit that set it does; each spec's MIGRATION text not
    yet there, for any kit (Needs attention 9, 10); the re-approval line (Needs attention 11); the behaviour changes in
    brief, ending with a pointer to 0.9.0's Known limits. Lists and step blocks only.
- before committing:
  - read every bullet of the eight notes against the entry (R4): nothing dropped, nothing narrower;
  - R5: the bold-span check, line by line (38 spans on main; recount);
  - R7: the key and function comparison (Needs attention 5); stop with the brief if it fails;
  - R6: the re-approval line, read from `hw_approval_hash_of` and `git diff v0.8.3 -- lib/hawthorne/overlay.sh
    templates/`;
  - D-1's answer, read from `kit-status decision list release-0-9-0` and `git log 0248669..HEAD --
    skills/hawthorne/SKILL.md`, for the skill's Known limit and the Tests bullet;
  - R9: every added line through the pattern file (`grep -f`, Needs attention 16), no run of twelve digits;
  - the verify line (about 5 minutes).
- tests: already committed (the seven locked files in the verify line; R16 adds none). No test-writer.
- deps: T1, with no unresolved failure brief
- risk: low for code (none changes), high for the release: a missed or narrowed behaviour misleads every kit that
  syncs, a wrong re-approval line strands a prepared run, a named kit fails R9. The review in T4 reads all of it.

### T3: Tick the roadmap's twelve v0.9.0 rows (tasks.md T3)
- verify: `s=$(awk '/^## v0.9.0/,/^## v0.10.0/' docs/specs/roadmap-1-0/tasks.md) && test "$(grep -cE '^- \[x\] .*: core 0\.9\.0, (core-0-9-0-[a-z]+|release-0-9-0) \(B-[0-9]+\)$' <<<"$s")" = 12 && test "$(grep -c '^- \[ \]' <<<"$s")" = 0 && grep -qE '^- \[x\] REL-0\.9\.0 .*: core 0\.9\.0, release-0-9-0 \(B-28\)$' <<<"$s" && n=0 && for p in C-31:overlay C-33:overlay C-44:overlay C-32:approve C-39:approve C-34:report IA-7:metrics IB-10:metrics K-11:notify FB-5:notify IA-14:notify; do grep -qE "^- \[x\] ${p%%:*} .*: core 0\.9\.0, core-0-9-0-${p#*:} \(B-[0-9]+\)$" <<<"$s" && n=$((n+1)); done; test "$n" = 11 && bash tests/test-backlog-seed.sh && bash tests/test-clean.sh`
- goal: the twelve rows ticked, each keeping its text and `(B-<n>)` and naming where it landed, in one commit,
  `docs(release-0-9-0): tick the roadmap's v0.9.0 rows`
- requirements: R10, R16
- size: S (12 changed lines)
- milestones: M2
- owns: `docs/specs/roadmap-1-0/tasks.md`, the `## v0.9.0` section only
- what goes in (design.md "The roadmap", release-0-8-0 D-2 A): `- [x] <row text>: core 0.9.0, <spec> (B-<n>)`, the note
  between the row's text and its B-id. Rows: C-31 (B-15), C-33 (B-17), C-44 (B-20) and `core-0-9-0-overlay`; C-32
  (B-16), C-39 (B-19) and `core-0-9-0-approve`; C-34 (B-18) and `core-0-9-0-report`; IA-7 (B-21), IB-10 (B-22) and
  `core-0-9-0-metrics`; K-11 (B-23), FB-5 (B-24), IA-14 (B-27) and `core-0-9-0-notify`; REL-0.9.0 (B-28) and
  `release-0-9-0`. No other row moves.
- tests: already committed (`tests/test-backlog-seed.sh`, 48 checks, and `tests/test-clean.sh`). No test-writer.
- deps: T2 (the ticks name a release that exists on the branch)
- risk: low. The seed test catches a wrong B-id, a moved row or a note after the B-id; the verify line catches a row
  naming the wrong spec.

### T4: Review, release check and tarball (tasks.md T4)
- verify: `grep -q "^release-check: PASS 0\.9\.0 (.*, sha256 $(cut -d' ' -f1 dist/agent-kit-core-0.9.0.tar.gz.sha256))" .agent/tmp/release-check-0.9.0.log && (cd dist && sha256sum -c agent-kit-core-0.9.0.tar.gz.sha256) && test "$(tar -xzOf dist/agent-kit-core-0.9.0.tar.gz agent-kit-core-0.9.0/VERSION)" = 0.9.0`
- goal: the release files and ticks reviewed with the Codex second opinion and fixed, then `tools/release-check.sh`
  passes on the branch's head and `tools/make-release.sh` builds `dist/agent-kit-core-0.9.0.tar.gz` and its `.sha256`
  once, from that head (the verify line ties the two: release-check's tarball and make-release's have the same sum, and
  the tarball is reproducible only from the same commit)
- requirements: R13, R14, R15, R16
- size: S (nothing committed apart from the review's fix round)
- milestones: M2
- owns: nothing committed by the task itself; the fix round owns `VERSION`, `CHANGELOG.md`, `MIGRATION.md`, `README.md`
  and `docs/specs/roadmap-1-0/tasks.md`, the same lines as T2 and T3. The review files under the main checkout's
  `.agent/review/ship/`; the release-check log at `.agent/tmp/release-check-0.9.0.log`; `dist/` (ignored); the evidence
  under `.agent/evidence/` (untracked).
- in place: the lead, in the main checkout on the ship branch with a clean tree (make-release refuses a dirty one);
  the reviewer and the fix round's implementer are spawned from there (Needs attention 4, 18).
- steps (Needs attention 18, 19):
  1. `agent-verify full` in the background on T2's and T3's head, and the reviewer beside it: Codex second opinion on
     `main...HEAD`, R1-R10 against the eight notes and `KA_KEYS`, R9, the re-approval line, every MIGRATION step followed
     literally, briefed as Needs attention 18 says. A FAIL of `full` stops here.
  2. One fix round on the confirmed findings, by an implementer briefed to change nothing beyond the findings it names
     (AGENTS.md), `fix(release-0-9-0): review r1 ...`; then a short round 2 on the fix diff, comparing the head with main
     as well. A round-2 finding gets one more fix commit; the evidence says why no round 3.
  3. `agent-verify full` again, in the background, if anything was committed in 2.
  4. `tools/release-check.sh > .agent/tmp/release-check-0.9.0.log 2>&1`, in the background (about 40 minutes), with
     nothing else running.
  5. Only after `release-check: PASS 0.9.0`: `tools/make-release.sh`. Never `--force`. `dist/` holds tarballs up to
     0.8.3 and no 0.9.0, so the first build succeeds.
  6. The verify line; the path, the commit and the sha256 go in the evidence.
- tests: already committed (release-check runs the release's whole `tests/run.sh` in a scratch kit; `full` runs it
  here). No test-writer.
- deps: T2, T3
- risk: low. A FAIL is reported with its log's tail and M2 isn't reached; it's never worked around. Nothing is synced,
  installed for real, tagged, pushed or published (R15).

### T5: The backlog's `done` sets (by the lead on main at the check-in after S9; tasks.md T5)
- verify: `kit-status backlog list --status all --json | jq -e '{"15":"core-0-9-0-overlay","17":"core-0-9-0-overlay","20":"core-0-9-0-overlay","58":"core-0-9-0-overlay","71":"core-0-9-0-overlay","16":"core-0-9-0-approve","19":"core-0-9-0-approve","50":"core-0-9-0-locked","136":"core-0-9-0-locked","18":"core-0-9-0-report","74":"core-0-9-0-report","138":"core-0-9-0-report","180":"core-0-9-0-report","21":"core-0-9-0-metrics","22":"core-0-9-0-metrics","23":"core-0-9-0-notify","24":"core-0-9-0-notify","27":"core-0-9-0-notify","145":"core-0-9-0-gate","146":"core-0-9-0-gate","159":"core-0-9-0-gate","161":"core-0-9-0-gate","162":"core-0-9-0-gate","163":"core-0-9-0-gate","51":"core-0-9-0-fixes","57":"core-0-9-0-fixes","67":"core-0-9-0-fixes","73":"core-0-9-0-fixes","137":"core-0-9-0-fixes","139":"core-0-9-0-fixes","229":"core-0-9-0-fixes","28":"release-0-9-0"} as $m | [.[] | ($m[.num | tostring]) as $s | select($s != null and (.status | startswith("done core 0.9.0, " + $s)))] | length == 32'`
- goal: the 32 entries R11 names `done`, each naming where it landed (R11, campaign S9 exit 4)
- requirements: R11
- size: S (32 `kit-status backlog set` lines, and the follow-ups of Needs attention 22)
- milestones: none
- owns: `docs/specs/backlog.md`, through `kit-status backlog add` and `set` only, on main
- what goes in: first the follow-ups Needs attention 22 names (B-27's two pushes, B-50's pinned-source half, and what T2
  and T4 listed for the backlog), with `kit-status backlog add --kind follow-up`. Then `kit-status backlog set B-<n>
  done "core 0.9.0, <spec>"`: B-15, B-17, B-20, B-58 and B-71 `core-0-9-0-overlay`; B-16 and B-19
  `core-0-9-0-approve`; B-50 and B-136 `core-0-9-0-locked`; B-18, B-74, B-138 and B-180 `core-0-9-0-report`; B-21 and
  B-22 `core-0-9-0-metrics`; B-23, B-24 and B-27 `core-0-9-0-notify`; B-145, B-146, B-159 and B-161 to B-163
  `core-0-9-0-gate`; B-51, B-57, B-67, B-73, B-137, B-139 and B-229 `core-0-9-0-fixes`; B-28 `release-0-9-0`. All 32 are
  `open` today (the planner's read). B-124 stays open at v0.10.0 (core-0-9-0-fixes D-1 A). Then
  `kit-status set release-0-9-0 task T5 done --owner lead`.
- R11's exception: an entry the lead finds closed only in part, on reading its notes, stays open with a note. The verify
  line then counts 31, and the campaign's Definition of done fails on that entry: report it; never loosen the line.
- not in the night: a run's overlay under the installed 0.8.3 doesn't allow `kit-status backlog`, and the stage's
  `Covers:` line leaves T5 out (Needs attention 3).
- tests: none apply; the verify line reads the result.
- deps: T4
- risk: low. An entry left unset shows in the Definition of done's backlog check at `moab close`.

## Estimate

An estimate, not a commitment, from release-0-8-0's plan (5-7 h for the same four night steps) and the core-0-9-0
journal's measured timings (`fast` and `full` 27-35 minutes each, as `fast` always runs `tests/run.sh`; a review with
Codex 10-40 minutes; a docs fix round 20-30 minutes). The agents' writing times are guesses.

| step | estimate |
|---|---|
| T1 vendored-copy check (164 files, in the background), then `fast` | 95-115 min |
| T2 release files, checks, then `fast` after the merge (L: about 0.8.0's input) | 110-140 min |
| T3 roadmap ticks, then `fast` | 40-50 min |
| T4: `full` beside review r1 with Codex, fix round, round 2, `full` again | 100-130 min |
| T4: release-check in the background, then make-release | 40-50 min |
| verifier and evidence (the verifier doesn't run `full`) | 20-30 min |
| **total** | **about 7-8.5 h**, inside the 10 h night, with little room for a retry of T2 |

If the night runs short, the step that waits is release-check and the tarball (M2 moves a day, inside the campaign's
2026-12-29 target); nothing is built before the review's fixes are in. The check-in reruns release-check in the
background (design.md, Failure modes).

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | S | - | M2 | Vendored-copy check: every test naming docs/specs passes in a core copy without it |
| T2 | L | T1 | M2 | VERSION 0.9.0, CHANGELOG's 0.9.0 entry, MIGRATION's 0.8.3 to 0.9.0, one release commit |
| T3 | S | T2 | M2 | Tick the roadmap's twelve v0.9.0 rows, each naming where it landed |
| T4 | S | T2,T3 | M2 | Review with Codex and fixes, then release-check PASS 0.9.0 and the tarball |
| T5 | S | T4 | - | The backlog's done sets for the 32 entries, by the lead at the check-in after S9 |

M2's critical path is T1 → T2 → T3 → T4, every night task. No task is on M1's path: M1 is the check-in's steps (spec
approved and planned, S8 merged, S9 prepared). `kit-status` prints the whole DAG's critical path, which ends at T5; T5
is on no milestone's path, and the campaign's Definition of done checks it at `moab close`.

```mermaid
graph TD
  T1["T1 vendored-copy check (S)"] --> T2["T2 release files, one release commit (L)"]
  T2 --> T3["T3 roadmap ticks (S)"]
  T2 --> T4["T4 full and review with Codex, fixes, release-check, make-release (S)"]
  T3 --> T4
  T4 --> T5["T5 backlog done sets (lead, check-in after S9)"]
```
