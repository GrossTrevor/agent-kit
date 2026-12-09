# capability-slots: follow-ups for after the core-workflow campaign

**Backlog:** 1. G-12; 2. fixed in core-0-6-2 T19 (`tests/test-slots-followups.sh`); 3. fixed in core-0-6-2 T19 (`tests/test-slots-followups.sh`); 4. fixed in core-0-6-2 T19 (`tests/test-verify-e2e-script-0-6-2.sh`); 5. fixed in core-0-6-2 T19 (`tests/test-slots-followups.sh`).

Filed at the 2026-11-20 check-in (the user's choice: one brief, no decision asked now). None blocks a stage.
None loosens a guard: hooks don't read `lib/slots.sh` or `lib/slots/` (R10, R38). When one is picked up, it gets a
decision brief in `docs/specs/capability-slots/decisions.md` and a task with its own new test file (D-1).

1. **D-6 option A: the other four adapter-only keys.** `VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS` and
   `CLIENT_EXPOSED_PREFIXES` still read the environment and repo config in `ks_value`, so `kit-info slots` and `diff`
   can show a repo-set value that verify ignores (F1's misreport, which D-6: B accepted). The fix is a one-list change
   in `lib/slots.sh` plus 9 locked cases (`tests/test-slots.sh:155-175, 244-268`, `tests/test-slots-kit-info.sh:250`),
   which needs the user's OK to edit locked tests. About 30 minutes plus verify.
2. **Unquoted FILES globs.** `ksf_fw_match` (`lib/slots/surface.sh:55`) expands a framework's FILES globs unquoted,
   against the current directory rather than the repo root (the S3c fixer's note). Reproduced and fixed in core-0-6-2 T19: `ksf_fw_match` splits the globs with `read -ra`, so none expands against the cwd
   (`tests/test-slots-followups.sh`, "item 2 repro" cases).
3. **Bracket classes matching a slash.** `ksf_glob_match` (`lib/slots/surface.sh:13`): a positive bracket class
   can match `/`, which a shell glob never does (the S3c fixer's note). Reproduced and fixed in core-0-6-2 T19: a positive class drops `/` from its body (`tests/test-slots-followups.sh`,
   "item 3 repro" cases).
4. **Script-only frameworks.** Codex P2 in the S3c re-review: `lib/verify/e2e.sh:87-90` (from T4) doesn't run a
   framework that is only a package script. Reproduced in core-0-6-2 T19 and fixed per D-7: `agent-verify e2e` hands the
   chosen framework's SCRIPT to the js module (private `AV_E2E_SCRIPT`), and `js_e2e_plan` plans `<pm> run <SCRIPT>` after
   both `test:e2e` paths find nothing. It needs `js` in the kit's VERIFY_STACKS (`tests/test-verify-e2e-script-0-6-2.sh`).
5. **Native-mobile detection depth.** Codex in the S3c re-review: an AndroidManifest at depth 5 plus an
   `ios/*.xcodeproj` directory isn't detected, because the mobile signals use `-maxdepth 4` (design §6.1's bound).
   Reproduced and fixed in core-0-6-2 T19: `ksf__scan` checks the root for `android/app/src/main/AndroidManifest.xml`
   plus `ios/*.xcodeproj` directly; the walk's depth is unchanged (`tests/test-slots-followups.sh`, "item 5 repro").

Sources: `.agent/review/ship/core-workflow-s3c-capability-slots.md` (Dropped), `moab journal core-workflow`
(2026-11-19T21:06 lesson), capability-slots D-6.
