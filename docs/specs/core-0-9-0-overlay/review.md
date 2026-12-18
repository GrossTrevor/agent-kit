fix-needed

# Review r1: core-0-9-0-overlay (T1 to T5, R1-R27)

Branch `ship/core-0-9-0-s1b-core-0-9-0-overlay` at 89011fa, against `main` (merge-base 6b2280d).
Codex second opinion: RUN, both `codex review --base main` and `codex exec`.

Every repro is in `/home/trevorgross/kits/agent-kit-core/.agent/review/`, works on scratch copies, has passing controls,
and exits 1 while the bug is there. They share `repro-0-9-0-overlay-r1-lib.sh`.

## Findings

- [confirmed] medium, hooks/hawthorne-gate.sh:80-83 (with lib/hawthorne/overlay.sh:65-69): under `OVERLAY_ASK_RULES=refuse` the gate approves an ask-covered command when the same settings file's `permissions.deny` has the wrong shape (R13, R15). The gate checks that `.permissions.ask` extracts on its own, throws that output away, then matches against `hw_load_settings`, whose one jq program prints deny before ask. A malformed deny ends it before any ask rule is printed, the failure is hidden, the ask list is empty, and "no match" reads as approval. release-notes.md:40 says this case denies. Repro: repro-0-9-0-overlay-r1-gate-deny-shape.sh. Fix: match against the ask rules the checked extraction printed, not a second read; deny when the extraction fails. Add a test with a malformed deny beside a valid ask. Source: claude, codex (both runs; it rated this high/P1).
- [confirmed] medium, lib/hawthorne/overlay.sh:201 and :269: a `GUARD_HOOK` entry that is a directory passes `-x`, running it exits 126, and 126 isn't 2, so every rule passes with that guard never asked. R17 wants every rule refused, naming the guard. Health FAILs the same path, because it also tests `-f`. 0.8.3 had the hole for its one guard. Repro: repro-0-9-0-overlay-r1-guard-directory.sh. Fix: test `-f` and `-x` in both places. Add a directory case, first and second in the list; tests/test-hawthorne-guard-hooks.sh covers only a missing and a non-executable file. Source: the lead's candidate, claude, codex (both runs; high/P1).
- [confirmed] medium, lib/hawthorne/overlay.sh:196 and :237: an unreadable list key counts as empty, so the check it holds is switched off. One item with a bad `{{KEY}}` reference makes `ka_get` fail for the whole list, and `|| true` drops the failure: no guard is asked, `OVERLAY_RULE_REFUSE` refuses nothing, and any ` *` passes. `hw_ask_refuse` treats the same failure as refuse. For `GUARD_HOOK` this lets through something 0.8.3 refused: with a bad line followed by a good guard, main takes the last line and refuses the rule, and the branch writes it. `kit-info health` FAILs the key and `moab` preflight reads health, so a campaign is stopped there; a plain run isn't. Repro: repro-0-9-0-overlay-r1-unreadable-key.sh. Fix: keep `ka_get`'s status; when it fails, refuse every rule for `GUARD_HOOK`, and every rule outside the core's for the two narrowing keys, naming the key. Add a case per key. Source: claude.
- [confirmed] low, hooks/hawthorne-gate.sh:83: the gate asks about the part after `cd <dir> &&` only, so an ask rule that matches the line as typed (`Bash(cd *)`, `Bash(cd * && git add *)`) doesn't deny under `refuse`. R13 says any ask rule that matches the command. design.md (The gate) says to match after the split, so the code follows the design, and the design falls short of R13. Repro: repro-0-9-0-overlay-r1-gate-cd-ask.sh. Fix: match `$full` as well as `$cmd`; that only adds denials. Correct design.md's sentence. Source: codex (`codex review`, P1), repro by claude; low because the `cd` stays inside the run's checkout.
- [confirmed] low, hooks/hawthorne-gate.sh:76-77 (with lib/hawthorne/overlay.sh:15-19): R15 denies for a settings file of mode 000, but one whose directory can't be searched is never seen (`[[ -f ]]` is false), so the gate approves. Claude Code, as the same user, couldn't read it either, hence low. Repro: repro-0-9-0-overlay-r1-gate-unsearchable-dir.sh. Fix: in the gate's check, deny when a settings file's parent directory exists and isn't searchable. Source: claude.
- [confirmed] low, docs/specs/core-0-9-0-overlay/release-notes.md:10 and :33, MIGRATION.md:868 (R27): the notes say two things differ from 0.8.3 with the new keys unset. Three more do, all stated further down the same file: the ask-rule list `hawthorne overlay` prints by default, both guards asked when a kit has two `GUARD_HOOK` lines, and `kit-info --json` giving `GUARD_HOOK` as an array. Line 33's "the only output that changes under the default" also misses B-58's dry-run row. Neither file says that blocking on failure needs Claude Code v2.1.295 or later (AGENTS.md, ADAPTER.md:504); an older one ignores the field. Repro: repro-0-9-0-overlay-r1-release-notes.sh. Fix: list all five, limit line 33 to the ask-rule change, and name the version in both files. S9 copies these lines, so fix them here. Source: claude.

## Dropped

- [dropped] A guard that is an executable file but can't start (a missing interpreter, exit 127) passes every rule. Real, and shown by the guard-directory repro's info lines, but 0.8.3 does the same and R17 defines a pass as "doesn't exit 2". In the backlog below.
- [dropped] At the dry run, `--add` and the lint, settings files that can't be read lose their ask rules under `refuse`. The release notes' Known limits say so, R15 covers the gate only, and the gate is the backstop.
- [dropped] `hawthorne overlay` can print "the gate approves them" under `refuse`. By reading only, not run: it needs the key changed between the dry run and the overlay, and the gate still denies.
- [dropped] A bad ERE isn't named when the star rule or a broad-rule check refuses the same rule first. Every such rule is still refused, which is what R6 protects.
- [dropped] A backslash in an ask rule might be missed, because `@tsv` doubles it. Tried in the cd repro: the gate denies.
- [dropped] `onFailure: "block"` might block ordinary calls through a stray exit code of the run guard. By reading: every path in hooks/hawthorne-guard.sh ends in `exit 0` or `exit 2`.
- [dropped] The change report's "untested" files and RISK items. The spec names each changed file, the locked edits are the user's commits 40405c9 and 1471448, and `full` ran every test file (367 of 367 steps of tests/run.sh passed).

## Checked, no finding

- The new keys at their defaults: apart from the documentation points above, the diff shows no change beyond R10, R16, R19, R20 and R22. The gate reads no settings under `allow`.
- B-58 is the only new allow rule; the gate tests pin its neighbours (R23).
- A bad `OVERLAY_ASK_RULES` acts as refuse everywhere it is read. A bad ERE refuses every rule but the core's.
- The gate's ask check runs inside a subshell whose exit codes other than 0 and 1 deny. It isn't bounded by the 7 s deadline; a gate that times out gives no answer, which in a run is a denial.
- New test files have mode 100755. I re-ran test-hawthorne-ask-rules-unreadable.sh (14 of 14) and test-hawthorne-guard-hooks.sh (235 of 235). I did not re-run `full`.

## Backlog

- follow-up: The overlay check passes a guard that can't start
  `hw_guard_passes` counts every exit but 2 as a pass, so an executable guard with a missing interpreter (127) or one that crashes clears every rule, as in 0.8.3. Refuse on 126 and 127 at least, and decide whether any exit but 0 should refuse.
- follow-up: The dry run and the lint should refuse when a settings file's ask or deny rules can't be read
  `hw_load_settings` hides a jq failure, so a malformed list drops that file's deny and ask rules at the dry run, `--add` and the lint. The gate checks only under `refuse`. Deny rules have been affected since before 0.9.0.
- limit: Ask rules are matched against the command text only
  A plan's `timeout 60 npm test` or `CI=1 npm test` isn't matched by an ask rule on `npm test *`, at prep or at the gate. Inferred from `hw_rule_matches`; whether Claude Code strips such wrappers before it applies an ask rule wasn't checked.
- follow-up: hooks/hawthorne-guard.sh's comment on timeouts is out of date
  Line 15 says a hook that times out lets the call through. With `onFailure: "block"` it no longer does. The file was out of scope here.
