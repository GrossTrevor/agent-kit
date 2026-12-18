approve

# Review r4: core-0-9-0-overlay, the fix round for r3

Branch `ship/core-0-9-0-s1b-core-0-9-0-overlay` at d411853, against `main` (merge-base 6b2280d). Scope: `git diff 8b04649 d411853`.
Codex second opinion: RUN, both `codex review --base main` and `codex exec`.

Nothing confirmed. r3's finding is closed, the three loops are right on normal runs and on failures, and the default path is
unchanged. Codex called the branch fix-needed. Its points are under Dropped: three are repeats, and the new one needs
64 KB of patterns in a kit's adapter and has its cause partly in older code. `agent-verify full` has not run on this head:
the lead runs it next, and this verdict doesn't stand in for it.

## r3's finding

- The gate approves an ask-covered command when bash can't write the ask rules' temp file: closed. repro-0-9-0-overlay-r3-gate-herestring.sh exits 0. The fix also checks the loop over the candidate files, which r3 didn't name and which turns out to matter (see Checked).

## Findings

None confirmed.

## Dropped

- [dropped] Under the same write failure, the lint passes a rule that `OVERLAY_RULE_REFUSE` or a missing `GUARD_HOOK` guard should refuse (codex exec, medium and low; lib/hawthorne/overlay.sh:208, 268, 281). Reproduced end to end in repro-0-9-0-overlay-r4-lint-herestring.sh with 7,000 patterns or 5,000 guards; with 61 of either the rule is refused, temp files or not. No kit's list comes near that size, and bash prints the error on the user's screen at prep. Checking those loops wouldn't close it either: `ka__fill` (lib/adapter.sh:197, older than this branch) has already read the key as empty. Same reasoning as r3's drop of line 208. In the backlog, widened.
- [dropped] No test fails when the new check on the `$set_cands` loop is removed (claude). The check matters: with 350 managed drop-ins (94 KB of paths) and no temp file, the gate denies, and approves without it (repro-0-9-0-overlay-r4-loops.sh, part 3). The code is right, the case needs hundreds of managed settings files and a failing temp directory at once, and the new test file claims only the rules case. In the backlog.
- [dropped] `hw_settings_files` skips a file when its `jq` fails for an operational reason (codex review, P1). r2 and r3 dropped it; still no file or state shown that does it.
- [dropped] An executable guard that can't launch clears every rule (codex review, P1). r1's, already in the backlog and the known limits; no new evidence.
- [dropped] The dry run, `--add` and the lint miss ask rules beside a malformed deny list (codex review, P2). Already in the backlog and the known limits; no new evidence.
- [dropped] The change report's three RISK items (ADAPTER.md, hooks/hawthorne-gate.sh, lib/adapter.sh). The spec names all three.

## Checked, no finding

- The loops on normal runs: none ends non-zero. Each body's last command is an `if`, a `continue` or the checked inner loop, so each loop ends 0. With no settings file, an empty one, no ask rules, an empty or null ask list, blank, non-Bash, backslash and newline rules last in the list, or invalid JSON, an uncovered command is still approved (repro-0-9-0-overlay-r4-loops.sh, part 1).
- The `$set_cands` body had to become an `if`: with `|| exit 2` after the old `&&` list, every uncovered command is denied, and the new test fails 12 times.
- Paths to `exit 3`: none found that skips a rule because a here-string failed. `hw_settings_files` has its own unchecked here-string (lib/hawthorne/overlay.sh:36), but it holds the same list the checked `$set_cands` loop has just read, so a failure there has already denied, unless temp space runs out between the two. `hw_rule_matches` uses none. The ways to miss a rule that remain are the recorded ones: the link that can't be followed, and the backslash with a tab.
- `OVERLAY_ASK_RULES=allow`: the gate is main's byte for byte outside lines 66 to 108, which `allow` skips apart from reading the key. Five commands get the same answers at main, 8b04649 and here, and r3's 234 pairs still match 89a142c.
- The new test file: 27 of 27, mode 100755, shellcheck clean. It tests what it claims, on both sides and both mocks: it fails when the check on the rules loop is removed (2 failures), when the gate denies everything (8), and with the `&&` body (12). Removing the check on `$set_files` alone changes nothing, in the test or the gate, because `$set_cands` covers it (repro-0-9-0-overlay-r4-mutation.sh).
- release-notes.md: true of the code. Its test list matches `git diff --name-only main HEAD -- tests/`, all 15 files, and the two reworded or added known limits match what the repros show.
- The earlier repros: all of r1's and r2's exit 0, except r2's lint-campaign one, the recorded known limit, which still shows its behaviour and fails closed. r2's mutation script was skipped, as briefed.
- Tests run at d411853, all passing: the r1, r2 and r3 review test files, test-hawthorne-ask-rules.sh, test-hawthorne-ask-rules-unreadable.sh and test-clean.sh. The last `full` log (Dec 18, 03:31, PASS) is older than this head.

## Backlog

- follow-up: The overlay check passes a guard that can't start
  `hw_guard_passes` counts every exit but 2 as a pass, so an executable guard with a missing interpreter (127) or one that crashes clears every rule, as in 0.8.3. Refuse on 126 and 127 at least, and decide whether any exit but 0 should refuse. In the same function, the guard loop's here-string isn't checked: `|| return 1` closes that (r3, codex).
- follow-up: The dry run and the lint should refuse when a settings file's ask or deny rules can't be read
  `hw_load_settings` hides a jq failure, so a malformed list drops that file's deny and ask rules at the dry run, `--add` and the lint. The gate checks only under `refuse`. Deny rules have been affected since before 0.9.0. The same reader also misses a deny or ask rule holding a literal tab, through `@tsv` (r2; by reading for the deny rules).
- limit: Ask rules are matched against the command text only
  A plan's `timeout 60 npm test` or `CI=1 npm test` isn't matched by an ask rule on `npm test *`, at prep or at the gate. Inferred from `hw_rule_matches`; whether Claude Code strips such wrappers before it applies an ask rule wasn't checked. Likewise the exact rule `Bash(cd sub)` doesn't match `cd sub && git add x` (r2, shown).
- follow-up: hooks/hawthorne-guard.sh's comment on timeouts is out of date
  Line 15 says a hook that times out lets the call through. With `onFailure: "block"` it no longer does. The file was out of scope here.
- follow-up: Under refuse, the gate skips a settings file that is a symlink it can't follow
  A `settings.json` linked into a directory the user can't search isn't listed, so its ask rules are missed and the gate approves (r2, repro-0-9-0-overlay-r2-probes.sh). Decide whether a link that can't be followed should deny, given that a dangling link looks the same and Claude Code ignores it.
- limit: A standalone `hawthorne lint-overlay` refuses a campaign's moab rules under a narrowing key
  It never loads the run named by `current`, so it doesn't know the campaign's rules are the core's own (r2 finding 4, repro-0-9-0-overlay-r2-lint-campaign.sh). It happens with `OVERLAY_STAR_PREFIXES` set, or with an `OVERLAY_RULE_REFUSE` item that matches them. `approve`, `start` and `resume` pass the same overlay. Fix: set `RUN_JSON` in bin/hawthorne's `lint-overlay` path when that run file exists.
- limit: The core's matcher reads a backslash in an exact or glob rule as an escape
  `hw_rule_matches` compares such a rule as a glob, so a rule holding a backslash doesn't match its own text. The gate's ask check works around it by also matching the form `@tsv` printed, but a rule with both a backslash and a tab is still missed under `refuse` (r3, repro-0-9-0-overlay-r3-probes.sh). What Claude Code makes of a backslash in a rule wasn't checked.
- follow-up: An adapter list past 64 KB reads as empty when bash can't write a temp file
  New in r4 (codex, repro-0-9-0-overlay-r4-lint-herestring.sh). `ka__fill` (lib/adapter.sh:197) feeds each value to a here-string loop and doesn't check it, so by reading it affects every long key, `OVERLAY_FORBIDDEN` included, and is older than 0.9.0. Make `ka__fill` return 2 there. Then check the loops over these lists in lib/hawthorne/overlay.sh (lines 208, 257, 268, 281) too.
- follow-up: Test the gate's check on its list of settings files
  New in r4 (claude, repro-0-9-0-overlay-r4-loops.sh parts 2 and 3). Removing `|| exit 2` from the `$set_cands` loop in hooks/hawthorne-gate.sh fails no test, though the gate then approves an ask-covered command with 350 managed drop-ins and no temp file. Add that case, through `HW_EXTRA_MANAGED_DIR`, in a new test file.
