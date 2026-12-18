fix-needed

# Review r2: core-0-9-0-overlay, the fix round for r1

Branch `ship/core-0-9-0-s1b-core-0-9-0-overlay` at 89a142c, against `main` (merge-base 6b2280d). Scope: `git diff 89011fa 89a142c`.
Codex second opinion: RUN, both `codex review --base main` and `codex exec`.

Five findings, all low. The first decides the verdict: the fix round made the gate approve something 89011fa denied.
Repros are in `/home/trevorgross/kits/agent-kit-core/.agent/review/`, on scratch copies, with passing controls, and share
`repro-0-9-0-overlay-r1-lib.sh`. Each exits 1 while its bug is there; the two marked informational always exit 0.

## r1's findings

All six r1 repros now exit 0.

1. Malformed deny hides the ask rules: closed. The gate matches the rules its own checked read printed.
2. A directory as a guard: closed, alone, first and second in the list.
3. An unreadable list key: closed for all three keys; the core's own rules still pass the two narrowing keys.
4. An ask rule on the line as typed: closed for the rules r1 named (see Dropped for the exact rule `Bash(cd sub)`).
5. An unsearchable settings directory: closed, but one of its two new checks has no test (finding 5 below).
6. The release notes: partly closed. The version is named in both files and the list covers r1's five; the fix round itself added one more difference, which the notes deny (finding 2 below).

## Findings

- [confirmed] low, hooks/hawthorne-gate.sh:80, :95 and :99 (R15, a regression of the fix round): under `OVERLAY_ASK_RULES=refuse` the gate approves an ask-covered command when HOME is unset. The ask-rule subshell uses exit 1 for "no ask rule matches", and bash also exits 1 on a fatal error under `set -u`. The new loop at line 80 expands `$HOME` directly in that subshell, so it dies with 1 before reading any settings file, and line 99 reads that as "no match". At 89011fa the same expansion sat inside `$(...) || exit 2`, and the gate denied. Low, because it needs a hook started without HOME, and by reading, `hawthorne start` expands HOME too; but any fatal error in that subshell approves, against AGENTS.md's fail-closed rule. Repro: repro-0-9-0-overlay-r2-gate-fatal-exit.sh. Fix: `exit 3` at line 95 and `3) ;;` at line 99, so that 1 falls through to the deny. Add an unset-HOME case. Checked on a scratch copy: repro-0-9-0-overlay-r2-fix-check.sh. Source: claude.
- [confirmed] low, docs/specs/core-0-9-0-overlay/release-notes.md:11-16 and :55, MIGRATION.md:118 (R27, what's left of r1 finding 6): with the new keys unset, one `GUARD_HOOK` line that can't be read passed every rule in 0.8.3 and refuses every rule now. The list of differences doesn't name it. Line 55 says "a kit with one line behaves as before" and MIGRATION.md says "One line works as before"; both are false for a line that can't be read or that names a directory. design.md:73 has the same claim ("exactly 0.8.3's path"). Repro: repro-0-9-0-overlay-r2-notes-one-line.sh. Fix: widen line 16 to "an entry that is a directory, or a `GUARD_HOOK` that can't be read"; qualify the other sentences with "one line naming an executable file". Source: claude.
- [confirmed] low, hooks/hawthorne-gate.sh:89-92 (R13; not new in the fix round): an ask rule that holds a literal tab never matches. jq's `@tsv` writes the tab as `\t` and `read -r` doesn't undo it, so `npm test --filter<tab>unit` is approved by an allow rule on `npm test *` although an identical ask rule covers it. Codex rated this high; low here, because it needs a tab inside a settings rule. Repro: repro-0-9-0-overlay-r2-gate-tab-ask.sh. Fix: after the empty-rule check, `printf -v rule '%b' "$rule"`, which undoes exactly `@tsv`'s four escapes. Checked by repro-0-9-0-overlay-r2-fix-check.sh. Source: codex (`codex exec`), repro by claude.
- [confirmed] low, bin/hawthorne:69 with lib/hawthorne/overlay.sh:155 (R7; not new in the fix round): `hawthorne lint-overlay` run by itself refuses a campaign's `moab` rules once a narrowing key is set, because it never loads the run. plan.md:97-98 says it reads the run named by `current`. The lint with the run loaded, as approve and start have it, passes the same file, so no stage is stopped, and the error is on the strict side. Repro: repro-0-9-0-overlay-r2-lint-campaign.sh. Fix: set `RUN_JSON` from `$HW_DIR/current` in the `lint-overlay` path when that run file exists; otherwise record it as a known limit. Source: codex (`codex exec`), repro by claude.
- [confirmed] low, tests/test-hawthorne-overlay-review-r1-0-9-0.sh (R26): the new `managed-settings.d` check at hooks/hawthorne-gate.sh:82 has no test. With the line deleted, the new test file still passes, yet the gate then approves an ask-covered command when that directory has mode 600. The other six fix lines I reverted each made the file fail. Repro (informational): repro-0-9-0-overlay-r2-tests-mutation.sh. Fix: a case in a new test file (this one is locked) with `managed-settings.d` at mode 600 under refuse, and its readable neighbour. Source: claude.

## Dropped

- [dropped] `hw_settings_files` skips a file when jq fails for an operational reason, and the gate then approves (codex review, P1). No real file or state that does this was shown; an unreadable file is caught before it. The same at 89011fa.
- [dropped] The dry run, `--add` and the lint miss ask rules beside a malformed deny list (codex review, P2). r1 dropped it to the backlog; no new evidence.
- [dropped] The exact ask rule `Bash(cd sub)` doesn't deny `cd sub && git add x`. Shown in repro-0-9-0-overlay-r2-probes.sh. The core's matcher compares rules with the whole command or the part after the cd, and neither equals `cd sub`. Added to the text-matching limit in the backlog.
- [dropped] A settings file that is a symlink into an unsearchable directory is skipped, and the gate approves. Shown in the probes, the same at 89011fa. Denying on it would also deny on an ordinary dangling link, which Claude Code ignores, so it's in the backlog.
- [dropped] A large list of ask rules could be lost if bash can't write a here-string's temp file. By reading only: it needs more than 64 KB of rules and no writable temp directory.
- [dropped] The change report's three RISK items (ADAPTER.md, hooks/hawthorne-gate.sh, lib/adapter.sh). The spec names all three.

## Checked, no finding

- Exit paths of the ask-rule subshell: 0 and 2 deny, and so does a malformed ask list or `permissions` value (nine shapes tried). Exit 1 is the only one that approves: finding 1.
- `HW_GUARD_UNREADABLE` is set to 0 on every source, so the environment can't preset it. It is checked before `HW_GUARD_CLEARED`.
- The lint against main's: ten rule bodies under four settings of the keys; nothing main refuses passes on the branch, and with the keys unset all ten answers agree.
- `OVERLAY_ASK_RULES=allow`: the gate approves as before, with a malformed deny list and with HOME unset.
- The fix doesn't go beyond the findings, except the `managed-settings.d` check, which belongs to finding 5's fix.
- r1 dropped the backslash candidate because the gate denied. The denial comes from the plain-command check, which refuses any command with an unquoted backslash, not from the ask rule; the conclusion holds for that command.
- I re-ran, at 89a142c: the new test file, test-hawthorne-ask-rules-unreadable.sh (14 of 14), test-hawthorne-ask-rules.sh (654 of 654) and test-hawthorne-guard-hooks.sh (235 of 235). The `full` log in `.agent/logs` predates this fix round (its run has no line for the new test file); `full` on this head is the lead's, after this review.

## Backlog

- follow-up: The overlay check passes a guard that can't start
  `hw_guard_passes` counts every exit but 2 as a pass, so an executable guard with a missing interpreter (127) or one that crashes clears every rule, as in 0.8.3. Refuse on 126 and 127 at least, and decide whether any exit but 0 should refuse.
- follow-up: The dry run and the lint should refuse when a settings file's ask or deny rules can't be read
  `hw_load_settings` hides a jq failure, so a malformed list drops that file's deny and ask rules at the dry run, `--add` and the lint. The gate checks only under `refuse`. Deny rules have been affected since before 0.9.0. The same reader also misses a deny or ask rule holding a literal tab, through `@tsv` (r2; by reading for the deny rules).
- limit: Ask rules are matched against the command text only
  A plan's `timeout 60 npm test` or `CI=1 npm test` isn't matched by an ask rule on `npm test *`, at prep or at the gate. Inferred from `hw_rule_matches`; whether Claude Code strips such wrappers before it applies an ask rule wasn't checked. Likewise the exact rule `Bash(cd sub)` doesn't match `cd sub && git add x` (r2, shown).
- follow-up: hooks/hawthorne-guard.sh's comment on timeouts is out of date
  Line 15 says a hook that times out lets the call through. With `onFailure: "block"` it no longer does. The file was out of scope here.
- follow-up: Under refuse, the gate skips a settings file that is a symlink it can't follow
  A `settings.json` linked into a directory the user can't search isn't listed, so its ask rules are missed and the gate approves (r2, repro-0-9-0-overlay-r2-probes.sh). Decide whether a link that can't be followed should deny, given that a dangling link looks the same and Claude Code ignores it.
