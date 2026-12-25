# Decisions — repo

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide repo`.

### D-1: Should `moab prep` pass `--from` between specs in the same stage, so the script, not the lead, stacks them?   [blocks: nothing in core-workflow; after the campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-18 by moab-checkin · **Decided:** 2026-11-23
**Answer (user):** Option A: a stage bullet `- Stack: <slug> on <slug>` in campaign.md; `moab prep` turns it into `--from <slug>=<the other spec's ship branch>`, and lint checks both slugs are covered by the stage.
**Unblocked:** nothing, in, core-workflow;, after, the, campaign
**Why it matters now:** three stages (S1, S2e, S3a) put two specs that share files in one night, and each time the run cut both ship branches from the base. The lead had to stack them by hand, from a journal note; if a lead misses it, the second spec's tasks park.
**Context:**
- `lib/moab/stage.sh:128-142` adds `--from` only when the whole stage stacks on an unmerged earlier stage.
- `hawthorne init` already takes `--from <slug>=<branch>`, and a branch that doesn't exist yet at init is fine: the lead cuts it at the spec's first task (`lib/hawthorne/run.sh:353`).
- Journal 2026-11-15T00:39 (S1), 2026-11-17T09:56 (S2e); core-workflow D-29 (S3a).
**Options:**
  A. A stage bullet `- Stack: <slug> on <slug>` in campaign.md; `moab prep` turns it into `--from <slug>=<the other spec's ship branch>`, and lint checks both slugs are covered.
  B. Infer it: when two covered specs' plans name each other's ids, stack the later one on the earlier.
  C. Defer: leads keep stacking from journal notes.
**Recommendation:** A, because it is explicit, lintable and small. Confidence: medium.
  What would change it: a plan format that already records cross-spec deps in a parseable way; then B. If it turns out wrong: one bullet and a few lines in stage.sh to remove.
**Timeline impact:** none for the campaign; about one task after it.

### D-2: Should 0.3.1 narrow the core `ts-eval` semgrep rule for the `new Function(this, $ID, {...})` construct (core-0.4.0 plan C-25, F-7)?   [blocks: core 0.3.1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: narrow `ts-eval` in 0.3.1 with one `pattern-not` for `new Function(this, $ID, {...})` (a construct call), plus a test that `new Function('a','return a')` still fires.
**Unblocked:** core, 0.3.1
**Why it matters now:** C-25 is in 0.3.1, the next release. It narrows a core scanner rule, and the rules say never to loosen a scanner rule without the user.
**Context:**
- `lib/stacks/js/rules.yml:13-20`: `ts-eval` matches every `new Function(...)`.
- The plan (VER-121) adds one `pattern-not`: first argument `this`, an object literal last. The work kit's own copy of the rules already carries it.
- A new test would keep `new Function('a','return a')` flagged.
**Options:**
  A. Take it in 0.3.1, as narrow as planned, with the test that the string form still fires. S.
  B. Leave the core rule alone. The kit keeps its rules copy, or uses a `nosemgrep` comment at the one call site.
  C. Defer to 0.4.0.
**Recommendation:** A. The pattern is narrow, it's a real false positive, and the still-fires test pins the case that matters. Confidence: medium.
  What would change it: if the construct shows up in only one file of one repo, the inline exemption (B) is smaller.
  If it turns out wrong: a dynamic-code bug in the construct goes unflagged. Undo by deleting one `pattern-not`.
**Timeline impact:** none under any option.

### D-3: Should a Hawthorne run fold its own `fixup!` commits overnight (core-0.4.0 plan C-9)?   [blocks: 0.4.0 piece f; the work kit's D-9 switch]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-23 by claude · **Decided:** 2026-11-23
**Answer (user):** Option A: the run's lead folds `fixup!` commits overnight with a core `hawthorne fold` verb, opt-in by key (`RUN_FOLD_FIXUPS`), with the plan's checks plus the four additions: raw rebase refused in runs; refuse if another local ref holds a commit being rewritten; record each ship branch's start; `rebase -i` with a no-op sequence editor. One more review round before the merge.
**Unblocked:** 0.4.0, piece, f;, work, kit's, D-9, switch
**Why it matters now:** this is the plan's only loosening of a run rule. Piece f can't be specced without an answer.
**Context:**
- Read in the code: raw `git rebase` is refused only on the base (`policy.sh:139-150`). `--amend` and `core.hooksPath` are refused everywhere (`policy.sh:43-44`). So "raw rebase stays refused" would be new.
- A run records `base_sha` (`run.sh:321`), not where each `<prefix><slug>` started.
- Local git is 2.43. Non-interactive `--autosquash` needs 2.44.
- A rebase doesn't run `pre-commit`. The identical-tree check is what makes the fold safe.
**Options:**
  A. As the plan has it (opt-in, lead-run `hawthorne fold`), plus: refuse raw rebase in runs; refuse if another local ref holds a commit being rewritten; record each branch's start; `rebase -i` with a no-op editor. L, with one more review round.
  B. The same verb and checks, run by the user as a morning step. M. Adds a step every morning.
  C. Defer; the kit keeps its hawthorne.
**Recommendation:** A with those four additions. An identical tree means the fold changes no code, and the recorded sha undoes it. B makes mornings harder (goal 1). Confidence: medium.
  What would change it: if v5 D-1 needs only the fix loop overnight, take B.
  If it turns out wrong: the report shows a mismatch; reset to the pre-fold sha.
**Timeline impact:** A: piece f goes from M to L. B: less. C: the D-9 switch slips.

### D-4: Should 0.6.2 let a kit name the file the core tells users to edit (a new adapter key), so a hint never points at a file the kit can't approve?            [blocks: 0.6.2 planning]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by claude · **Decided:** 2026-12-01
**Answer (user):** Option A, plus B's sentence: a new adapter key `REPO_CONFIG_EDIT` (default: the first `REPO_CONFIG` entry) that both `ks__repo_cfg` and `kc_config_name` use, and one line in ADAPTER.md's "Approved config": a kit whose `kit_config_file` can answer 2 for a file must offer a way to approve it. In 0.6.2. The key's test case goes in a new test file (test-kit-info.sh is locked); the fixtures get one line each.
**Unblocked:** nothing else
**Why it matters now:** the work kit's workspace hit an approval loop after vendoring 0.6.0. The core's hint sent the user to a file that the kit's `kit_config_file` calls unapproved and that its `approve-config` mode never offers to approve.
**Context:**
- `ks__repo_cfg` (`lib/slots.sh:118`) and `kc_config_name` (`lib/common.sh:147`) both answer "where a user sets a repo key" with the first `REPO_CONFIG` entry, which defaults to the enable marker. About 15 messages use them: slot fixes, the /onboard brief (`lib/slots/brief.sh:83`), base-branch errors, and report warnings.
- The core can't tell which file a kit approves: `kit_config_file` only says whether a file is approved now (ADAPTER.md, "Approved config").
- The real bug is in the work kit, which will be fixed there either way.
**Options:**
  A. New key `REPO_CONFIG_EDIT` (default: the first `REPO_CONFIG` entry), used by both helpers. No change for kits that don't set it. Needs the new-key checklist: a default, an ADAPTER.md row, a test-kit-info case and a mock value. About 1 task.
  B. Document only: a kit whose `kit_config_file` can answer 2 for a file must be able to approve that file. The core is unchanged.
  C. Defer.
**Recommendation:** A, plus B's sentence in ADAPTER.md. The hint is what started the loop. Confidence: medium.
  What would change it: if no other kit approves a subset of its files, B alone is enough.
  If it turns out wrong: an unused key with its default.
**Timeline impact:** A: about one task in 0.6.2. B and C: none.

### D-5: Should 0.6.2 make the Hawthorne heartbeat a pinned contract and report notifier failures, instead of failing silently?            [blocks: 0.6.2 planning]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by claude · **Decided:** 2026-12-01
**Answer (user):** Option A, in 0.6.2: ADAPTER.md's Notifier section states the heartbeat's exact shape and its 12 stop reasons, pinned by a new test; `stop_reason` is clamped to that list where the `stop` file is read; a missing or failing notifier becomes a run note and a line in the morning report; `kit-info health` reports the notifier; new tests cover the `NOTIFY_CMD` lookup and the finish ping.
**Unblocked:** 0.6.2 planning
**Why it matters now:** a work machine got no Hawthorne pings, and nothing anywhere said why. A kit's notifier that allowlists the heartbeat's wording now depends on that wording.
**Context:**
- `hw_heartbeat` (`lib/hawthorne/session.sh:19`) returns 0 without a word when the notifier isn't set, isn't found, can't be run, fails or times out. It also throws away the notifier's output.
- `hw_finalize` copies the `stop` file into `stop_reason` unchecked (`session.sh:268`). The run guard protects `.agent/hawthorne/*` (`policy.sh:31`).
- Only the `HAWTHORNE_NOTIFY` override with the nohup backend is tested (`tests/test-contract.sh:149`). The `NOTIFY_CMD` lookup and the tmux backend aren't.
- The work machine's diagnosis is still running there; its scrubbed report may add to this.
**Options:**
  A. All of it: ADAPTER.md states the heartbeat's exact shape and its 12 stop reasons, with a new test that pins them. `stop_reason` is clamped to that list. A failed notifier becomes a run note and a line in the morning report. `kit-info health` reports the notifier. New tests cover the `NOTIFY_CMD` path and the finish ping. About 2 tasks.
  B. Only the failure reporting and the health line; the wording stays informal. About 1 task.
  C. Defer.
**Recommendation:** A, because a kit's notifier already depends on the wording, and a pinned format makes any change to it deliberate. Confidence: medium.
  What would change it: the work report finding a core bug, which would come first.
  If it turns out wrong: a new stop reason needs a docs line and a test update.
**Timeline impact:** A: about 2 tasks. B: about 1. C: none.

### D-6: Should the core get a formal bug-report path, a `kit-info bug-report` command that writes a scrubbed report?            [blocks: nothing]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by claude · **Decided:** 2026-12-01
**Answer (user):** Option A, in 0.6.2: `kit-info bug-report [--cmd <failing command>]` writes core and kit versions, health, slots and the failing command's output through `report_scrub` (with the kit's IDENTIFIER_PATTERNS) to `.agent/bug-reports/<ts>.md`, ending with a line asking the user to read it before carrying it to another machine.
**Unblocked:** nothing
**Why it matters now:** core bugs found on another machine arrive as raw terminal pastes holding machine names, paths and project names. The core must never carry those, and `tests/test-clean.sh` only knows the words it lists.
**Context:**
- `report_scrub` (`lib/status/report.sh:11`) already removes links, paths, IPs, emails and hosts with a known domain ending, plus the kit's `IDENTIFIER_PATTERNS`. It doesn't remove a bare machine name or a project name the kit doesn't list.
- `kit-info` already prints the core version, `health` and `slots`.
**Options:**
  A. `kit-info bug-report [--cmd <failing command>]` writes core and kit versions, health, slots and the failing command's output through `report_scrub` to `.agent/bug-reports/<ts>.md`. It ends with a line asking you to read it before carrying it over. About 1 task.
  B. A template in `docs/bugs/`, filled in by hand.
  C. Leave it as it is.
**Recommendation:** A, because scrubbing by hand is the step that gets skipped. Confidence: medium.
  What would change it: if bugs from other machines stay rare, B costs less.
  If it turns out wrong: one subcommand to remove.
**Timeline impact:** A: about one task in 0.6.2. B: under an hour. C: none.

### D-7: Should 0.6.2 also require a notifier to exit non-zero when nothing was delivered, and add a send test and a start warning (adding to D-5)?            [blocks: 0.6.2 planning]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by claude · **Decided:** 2026-12-01
**Answer (user):** Option A, in 0.6.2 on top of D-5: a run note for every heartbeat (sent, or why not: not found, not executable, its exit code, a timeout); ADAPTER.md requires the notifier to exit non-zero when nothing was delivered; `kit-info notify-test` sends one fixed test line and prints the exit code; init and start warn when a heartbeat is on but no notifier resolves.
**Unblocked:** 0.6.2 planning
**Why it matters now:** the work machine's report traced weeks of silent runs to a notifier that failed and exited 0. D-5's failure reporting can only report the failures it sees.
**Context:**
- The scrubbed report (2026-12-01) asks for four things: (a) a run note for every heartbeat, (b) an ADAPTER.md rule that the notifier exits non-zero when nothing was delivered, (c) a test command, (d) a warning at init or start when a heartbeat is on but no notifier resolves.
- D-5 A already gives failure notes and a health line that sends nothing. (b), (c), (d) and success notes are new.
- `hw_heartbeat` (`lib/hawthorne/session.sh:19`) ignores the exit code today.
**Options:**
  A. All four: a note per heartbeat (sent, or why not), the exit-code rule, `kit-info notify-test` (sends one fixed line and prints the exit code), and the warning at init and start. About 1 more task.
  B. Only (b) and (d): the rule and the warning. Under half a task.
  C. Defer.
**Recommendation:** A, because (b) is what makes D-5 catch this bug, and (c) replaces a hand-typed probe. Confidence: medium.
  What would change it: if only one kit ever sets NOTIFY_CMD, (c) can wait.
  If it turns out wrong: a subcommand and a docs line to remove.
**Timeline impact:** A: about one task on top of D-5. B: under half. C: none.

### D-8: Which release does each part of D-4 to D-7 land in, given that the roadmap's patch releases add no keys or commands?            [blocks: 0.6.2 spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by claude · **Decided:** 2026-12-01
**Answer (user):** Option A, split by roadmap R2. 0.6.2 gets the fixes: all of D-5, and D-7's run notes, exit-code rule and start warning. 0.7.0 gets D-4's `REPO_CONFIG_EDIT` key and doc line, D-6's `kit-info bug-report`, and D-7's `kit-info notify-test`, added as roadmap rows. This replaces the "in 0.6.2" in D-4, D-6 and D-7's answers for those parts.
**Unblocked:** 0.6.2 spec
**Why it matters now:** D-4 to D-7 were answered "in 0.6.2", but roadmap R2 says a patch release only fixes or tightens and adds no adapter key. The 0.6.2 spec can't be scoped until this is settled.
**Context:**
- `docs/specs/roadmap-1-0/requirements.md` R2. The 0.6.2 plan ("fixes only, not mixed with features") has G-1 to G-13 (21 points) and K-3, due 2026-12-05. 0.7.0 is due 2026-12-09.
- Fixes and tightening: D-5 (all of it) and D-7's run notes, exit-code rule and start warning.
- New key or commands: D-4 (`REPO_CONFIG_EDIT`), D-6 (`kit-info bug-report`) and D-7's `kit-info notify-test`.
**Options:**
  A. Split by R2: the fixes go in 0.6.2 (about 2.5 tasks); D-4, D-6 and `notify-test` go in 0.7.0 (about 2 tasks), as roadmap rows.
  B. Everything in 0.6.2, amending R2 for this release. This is a re-plan of the roadmap (R6, D-2), and it mixes features into the guard release.
  C. Everything in 0.7.0.
**Recommendation:** A, because it keeps R2 and gets the silent-notifier fix out first. Confidence: high.
  What would change it: if the approval hint (D-4) hurts daily at work. The work kit's own fix covers that until 0.7.0.
  If it turns out wrong: moving a roadmap row between releases.
**Timeline impact:** A: 0.6.2 grows by about 2.5 tasks; 0.7.0 by about 2. B: 0.6.2 by about 5, so 2026-12-05 likely slips. C: 0.7.0 by about 5.

### D-9: Which spec comes after release-0-6-2: v0.7.0's status rows, IA-7, or both?   [blocks: v0.7.0 planning]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-06 by lead · **Decided:** 2026-12-06
**Answer (user):** A, by the user, 2026-12-06: the next spec is `core-0-7-0-status`, holding v0.7.0's kit-status rows (C-26, C-35 to C-38, C-45 to C-47) and D-8 A's RD-4, RD-6 and RD-7.2. IB-7, IB-5 and IB-12 get their own specs later; IA-7 waits for its place in the roadmap.
**Unblocked:** v0.7.0 planning
**Why it matters now:** release-0-6-2 is merged and nothing else is in flight, so this choice sets what the next
session works on.
**Context:**
- v0.7.0 has 17 roadmap rows, none waiting on another (`docs/specs/roadmap-1-0/plan.md`, REL-0.7.0's row): eight
  small kit-status rows (C-26, C-35 to C-38, C-45 to C-47), D-8 A's three (RD-4, RD-6, RD-7.2), and the bigger IB-7,
  IB-5 and IB-12.
- About 25 points, roughly 1.3 days of task time at kit-status' 18.6 points a day (a guess; review not included).
- The roadmap guesses REL-0.6.2 → IA-7 → IA-2 → … is the critical path, but files IA-7 under v0.9.0. It has no deps.
**Options:**
  A. `/spec core-0-7-0-status`: the kit-status rows plus RD-4, RD-6 and RD-7.2. Small, separate tasks that run well in
     parallel; IB-7, IB-5 and IB-12 get their own specs later.
  B. `/spec` IA-7 first: shortens the critical path, but out of the roadmap's release order.
  C. Both side by side: double the review load.
**Recommendation:** A because it keeps the release order with low-risk work. Confidence: medium.
  What would change it: needing the metrics report soon, for example to measure the context diet.
  If it turns out wrong: 0.9.0 work waits on IA-7 and we notice then; starting IA-7 later costs nothing extra.
**Timeline impact:** A: v0.7.0 about 2 days nearer. B: v0.7.0 waits about a day. C: both move, with more review.

### D-10: Does a `--why-file <f>` option on `moab checkin --record` count as a new command, which D-8 A keeps out of a patch release?            [blocks: 0.8.1 scope, B-123]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-15 by claude · **Decided:** 2026-12-15
**Answer (user):** A. Not a command: 0.8.1 adds `--why-file <f>` beside `--why`, in the help, the record hint and the moab skill. `--why` is unchanged. By the user.
**Unblocked:** 0.8.1 scope, B-123
**Why it matters now:** B-123's fix depends on it. If a flag counts as a command, 0.8.1 can't fix B-123 except by loosening the guard, which you ruled out.
**Context:**
- Roadmap R2 (`docs/specs/roadmap-1-0/requirements.md:37-39`): a patch "only fixes or tightens and adds no adapter key"; a minor release "adds keys, verbs and skills". D-8 A summed it up as no keys or commands.
- No patch release so far has added a flag (CHANGELOG 0.6.1 and 0.6.2).
- The same shape exists: `kit-status` `--reason-file`, `--answer-file`, `--text-file`, and `moab journal ... --file` (`bin/moab:20`).
- G-8 (`hooks/kit-guard-bash.sh:155`) strips quotes, then cuts at `;` and `(`, so a `--why` reason with `;`, `(`, a comma or the word `at` is refused (B-123). Today's workaround is plain words and full stops (CLAUDE.local.md).
**Options:**
  A. Not a command: 0.8.1 adds `--why-file <f>` beside `--why`, in the help, the record hint and the moab skill. `--why` is unchanged.
  B. A command: 0.8.1 only documents the workaround in the skill and the record hint; `--why-file` becomes a v0.9.0 row.
  C. Loosen G-8 so quoted text reads as text. You ruled it out, and it is a guard change.
**Recommendation:** A because R2 names keys, verbs and skills, a flag is none of them, and it copies `--reason-file`. Confidence: medium.
  What would change it: reading D-8 A as no new command-line surface of any kind.
  If it turns out wrong: one flag listed in 0.8.1's CHANGELOG that belonged in 0.9.0; no default changes, so nothing breaks.
**Timeline impact:** none for A or B; C adds a guard review round.

### D-11: After 0.9.0, does a 0.9.1 patch come first, or does the v0.10.0 campaign start now with those entries folded in?            [blocks: the next spec or campaign]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-24 by lead · **Decided:** 2026-12-24
**Answer (user):** A: a 0.9.1 patch first, from the seven entries that target v0.9.1 (B-112, B-115, B-119, B-120, B-121, B-272, B-274), then the v0.10.0 campaign. v0.10.0's 2027-01-06 target likely moves 2 to 3 days; its own plan sets the real date.
**Unblocked:** the next spec or campaign
**Why it matters now:** nothing is planned after 0.9.0, and the next /spec or /moab plan depends on this. v0.10.0 targets 2027-01-06 (roadmap-1-0 D-11 B), 12 days from today.
**Context:** Seven backlog entries target v0.9.1 (`kit-status backlog list --target v0.9.1`): the guard holes B-112, B-115, B-119, B-120 and B-121 (core-0-9-0 D-2 B), B-272 (two action-notify pushes, notify D-1 A) and B-274 (release-check fails in the sandbox, so a release night can't pass it). The roadmap has no v0.9.1 heading. v0.10.0 holds nine rows, IB-8 the largest (roadmap-1-0 tasks.md). 0.9.0 took 8 days for 12 rows (core-0-9-0 final report).
**Options:**
  A. A 0.9.1 patch first: spec the seven entries now, one or two nights, then plan v0.10.0. Closes known guard bypasses in the shipped 0.9.0 and lets v0.10.0's release night run release-check. Costs about 2 to 3 days of v0.10.0's 12 (a guess).
  B. Plan the v0.10.0 campaign now and put the seven entries in its first stage. One planning sitting, but the guard holes ship only with 0.10.0.
  C. Defer: nothing starts until the user picks; the default the agent would use is A.
**Recommendation:** A, because the guard holes bypass a fail-closed guard kits rely on today, and B-274 blocks the next release night. Confidence: medium.
  What would change it: if no kit runs Hawthorne overnight until 0.10.0, B loses nothing.
  If it turns out wrong: v0.10.0 slips past 2027-01-06 by the patch's days; that shows at v0.10.0's first check-in, and costs only a re-dated target.
**Timeline impact:** A: v0.10.0 likely moves from 2027-01-06 by 2 to 3 days (a guess). B: none to v0.10.0, the guard fixes wait for it. C: every day undecided moves both.
