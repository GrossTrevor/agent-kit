fix-needed

# Review r3: core-0-9-0-overlay, the fix round for r2

Branch `ship/core-0-9-0-s1b-core-0-9-0-overlay` at 8b04649, against `main` (merge-base 6b2280d). Scope: `git diff 89a142c 8b04649`.
Codex second opinion: RUN, both `codex review --base main` and `codex exec`.

One confirmed finding, low. The fix round closed what r2 asked and loosened nothing. The finding is older than the round:
r2 dropped it as "by reading only", and it now has a repro, so it's reopened. It's unlikely in practice (it needs over
64 KB of ask rules in one file and no temp space at the same moment), but it's a fail-open in this branch's own code
against R15, isn't in the known limits, and takes two short additions to close.

## r2's findings

1. The gate approves when its ask-rule subshell dies with 1: closed. The r2 repro exits 0, and the new test fails when the exit status is put back.
2. The notes on one `GUARD_HOOK` line: closed in release-notes.md, MIGRATION.md and design.md. The r2 repro exits 0.
3. An ask rule holding a literal tab: closed. The r2 repro exits 0. See Dropped for a rule holding both a backslash and a tab.
4. The standalone `lint-overlay`: recorded as a known limit, as decided. Its repro still shows the behaviour, which fails closed.
5. No test for the `managed-settings.d` check: closed. With the check deleted, the new test file fails on both mocks.

## Findings

- [confirmed] low, hooks/hawthorne-gate.sh:95-97 (R13, R15; not new in the fix round): under `OVERLAY_ASK_RULES=refuse` the gate approves an ask-covered command when bash can't write the temp file behind `done <<<"$rules"`. Past 64 KB of rules in one settings file, bash 5.3 puts a here-string in a temp file. When that write fails, as on a full disk, the loop never runs, nothing checks its status, and the subshell reaches `exit 3`, "no match". In the repro, about 700 rules (65,071 bytes) still deny and 800 (74,371 bytes) approve; with temp files working, 3,000 rules deny. Codex rated it high; low here, because both conditions must hold at once and the command must also be on the approved allow list. Repro: repro-0-9-0-overlay-r3-gate-herestring.sh. Fix: `done <<<"$rules" || exit 2` at line 95 and `done <<<"$set_files" || exit 2` at line 96. The same script checks that on a scratch copy: it denies, and an uncovered command is still approved with few and with many rules. Add a test with both sides (`ulimit -f 0` with SIGXFSZ ignored makes the write fail). Source: codex (`codex exec`), repro by claude.

## Dropped

- [dropped] `hw_guard_passes` (lib/hawthorne/overlay.sh:208) has the same unchecked here-string (codex exec, medium). It needs over 64 KB of `GUARD_HOOK` lines, hundreds of guards each run per rule, which no kit can have. In the backlog, because `|| return 1` is cheap.
- [dropped] An ask rule with no trailing ` *` that holds both a backslash and a tab still doesn't match its own command. Shown in repro-0-9-0-overlay-r3-probes.sh, the same at 89a142c. The cause is the core's matcher (`hw_rule_matches` in lib/hawthorne/policy.sh, outside this branch), which reads a backslash in such a rule as a glob escape; the undecoded form only works around it. In the backlog.
- [dropped] release-notes.md:117 says the standalone lint refuses the `moab` rules "with either narrowing key set". With `OVERLAY_RULE_REFUSE` it does so only when an item matches one of them, and `OVERLAY_STAR_PREFIXES=moab` passes them (shown in the probes). It overstates a limit that fails closed. If line 117 is touched anyway: "with `OVERLAY_STAR_PREFIXES` set, or an `OVERLAY_RULE_REFUSE` item that matches them".
- [dropped] A rule holding two backslashes now also denies the command with one. Stricter than 89a142c, and harmless.
- [dropped] `hw_settings_files` skips a file when jq fails for an operational reason (codex review, P2). r2 dropped it; still no file or state shown that does it.
- [dropped] The standalone lint doesn't load the run (codex review, P2). r2's finding 4, now a known limit.
- [dropped] The dry run, `--add` and the lint miss ask rules beside a malformed deny list (codex review, P2). Already in the backlog; no new evidence.
- [dropped] The change report's three RISK items (ADAPTER.md, hooks/hawthorne-gate.sh, lib/adapter.sh). The spec names all three.

## Checked, no finding

- Looser than 89a142c: no. 18 ask rules against 13 commands, with tabs, backslashes, newlines and globs: nothing 89a142c denied or left unanswered is approved now. By reading, the added matches can only add denials.
- Exit status 3: nothing the subshell calls exits 3 by itself. jq's own statuses become 2, and the one `exit 3` in lib/hawthorne/policy.sh is in a nested bash. The only wrong way to 3 found is the finding above.
- `OVERLAY_ASK_RULES=allow`: the same 234 pairs give the same answers as 89a142c, and every changed line of the gate is inside the block that `allow` skips.
- The new test file: 64 of 64, mode 100755, shellcheck clean. It fails when `exit 3` is undone, when either matching form is removed, and when the `managed-settings.d` check or its `-x` half is deleted. Deleting only `-r` changes nothing, because `find` fails on such a directory and that denies too. Each refusal has a neighbour that passes.
- release-notes.md, MIGRATION.md's `GUARD_HOOK` row and 0.9.0 section, and design.md: true of the code, apart from the sentence under Dropped. The test file list matches the diff.
- All six r1 repros exit 0. r2's informational mutation script hit my 300 s limit and wasn't finished; repro-0-9-0-overlay-r3-mutation.sh covers the fix round instead.
- The verify logs predate this round: the last `full` ran on Dec 18 at 01:32, before 8b04649. `full` on this head is the lead's. I ran, at 8b04649: the r1 and r2 test files, test-hawthorne-ask-rules-unreadable.sh, test-hawthorne-ask-rules.sh and test-clean.sh.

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
