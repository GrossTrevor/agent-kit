# core-workflow: reconcile notes (2026-11-14)

What the reconcile session found across the six specs, what it changed in them, and what it left to briefs. The
briefs in `briefs/` (R1 to R5) were filed as core-workflow D-10 to D-14 and all answered A on 2026-11-14 (section 6);
the specs now follow the answers. Each spec cites this file where it took a
name or an order from it.

## 1. The adapter contract, merged

Every new or changed adapter key, in the stage that adds it. Kind is `KA_KEYS`' letter: `s` one value, `l` a list
that replaces the default, `a` a list the kit adds to. Every new key gets its two lines in the D-5 fixtures
(`tests/fixtures/kit-info-defaults.tsv`, `-full.tsv`) in the task named, in `KA_KEYS` order.

| key | kind | default | owner (stage, task) | a hook reads it? |
|---|---|---|---|---|
| `ACTIONS_DIR` | s | `.agent/actions` | user-steps (S1, T2) | yes: shell guard and `policy.sh`, `ka_val` |
| `GUARD_PROD_RULES` | a | empty (built-ins in `lib/kit-rules.sh`) | core-hooks (S1, T1) | yes: `ka_val`, compiled once |
| `GUARD_DESTRUCTIVE_DB` | a | empty (built-ins) | core-hooks (S1, T1) | yes: `ka_val` |
| `GUARD_LOCAL_DB_HOSTS` | a | empty (built-ins) | core-hooks (S1, T1) | yes: `ka_val` |
| `GUARD_SNAPSHOT_RULES` | a | empty (built-ins) | core-hooks (S1, T1) | yes: `ka_val` |
| `PROTECTED_TEST_GLOBS` | a | empty (built-ins) | core-hooks (S1, T1) | yes: `ka_val` |
| `VERIFY_STACKS` | l | empty | core-verify (S2, T2) | no |
| `VERIFY_GRAPHS` | l | empty | core-verify (S2, T2) | no |
| `FORMATTERS` | l | empty | core-verify (S2, T2) | yes: format hook, `ka_val` |
| `SCAN_RULE_PACKS` | a | empty | core-verify (S2, T2) | no |
| `CLIENT_EXPOSED_PREFIXES` | a | empty (words, no trailing `_`) | core-verify (S2, T2) | no |
| `VALUE_RULES` | a | empty | core-verify (S2, T2) | no |
| `VALUE_ALLOW` | a | empty | core-verify (S2, T2) | no |
| `TEST_STACK_HINTS` | s | empty | core-pipeline (S3, T2) | no |
| `WORKTREE_DEPS_NOTE` | s | empty | core-pipeline (S3, T2) | no |
| `REVIEW_CHECKS` | a | seven generic checks | core-pipeline (S3, T2) | no |
| `ONBOARD_STEPS_FILE` | s | empty | core-pipeline (S3, T2) | no |
| `TOOLS_CHECK_CMD` | s | empty in S3; `kit-info tools` from S4 T10 | core-pipeline (S3, T2); core-install (S4, T10) changes it | no |
| `SKILL_STATUS` (existing) | s | `status` → `kit-status` (D-4) | core-pipeline (S3, T2): one changed fixture line | no |
| `E2E_FRAMEWORK` | s | empty | capability-slots (S3, T2) | no (R10: no hook reads slots) |
| `E2E_FRAMEWORK_DIRS` | a | `@CORE@/lib/slots/e2e` | capability-slots (S3, T2) | no |
| `INSTALL_HOME`, `INSTALL_BIN`, `INSTALL_LINKS`, `INSTALL_RULES`, `INSTALL_SETTINGS`, `INSTALL_SETTINGS_REMOVE`, `INSTALL_CLAUDE_DIR`, `INSTALL_HOOKS`, `INSTALL_CODEX_RULES`, `CHECK_TOOLS`, `ENABLE_FILES`, `ENABLE_EXCLUDES` | as core-install design.md | as there | core-install (S4, T2) | no |

Not adapter keys: the repo keys `E2E_CMD`, `E2E_NONE_REASON`, `E2E_EVIDENCE_REGEX` (capability-slots, ADAPTER.md's
"Repo config keys"); the derived render values `REVIEW_PATH`, `EVIDENCE_PATH`, `DENY_COMMANDS_FILE`,
`ALLOW_COMMANDS_FILE` (core-pipeline); the constant `KIT_CACHE_EXCLUDE` (core-hooks); the environment variable
`GITLEAKS_VERSION` (core-install). New adapter functions: `kit_tool_hint` (core-verify, S2, T2;
D-12), and `kit_probe_tool`, `kit_install_tool`, `kit_project_name` (core-install, S4).

### Flags, and what became of each

| flag | specs | resolution |
|---|---|---|
| duplicate: tool hints as a key and as a function | core-verify `TOOL_HINTS`; core-install `kit_tool_hint` | D-12 (A): the function only, registered by core-verify in S2; `TOOL_HINTS` dropped |
| duplicate claim: `CLIENT_EXPOSED_PREFIXES` "proposed" by three specs | core-verify, core-pipeline, capability-slots | owned by core-verify; the other two cite it |
| expected, never given: `E2E_TEST_KIND` | core-pipeline | dropped: the kind of test is the `tests:` line of `kit-info slots e2e` (capability-slots R34) |
| expected, never given: `DENY_COMMANDS_FILE`, `ALLOW_COMMANDS_FILE` as core-hooks keys | core-pipeline | core-pipeline's derived values, from `ENABLE_MARKER`'s directory (core-hooks R30) |
| "become adapter keys" but nobody registers them: `KIT_CONF_DIR`, `CACHE_EXCLUDE` | core-hooks | the fixed `~/.config/<KIT_NAME>/`; the constant `KIT_CACHE_EXCLUDE` |
| conflicting names: capability-slots' proposals (`VERIFY_GRAPH`, `SEMGREP_PACKS`, `GUARD_DEPLOY_PATTERNS`, `GUARD_DB_PATTERNS`, `FORMATTERS` as `glob\|command`) | capability-slots | the owners' names and formats, above |
| conflicting kind: guard keys `l` against capability-slots' "guard lists are kind `a`" (its R6(d)) | core-hooks, capability-slots | kind `a`; with empty defaults, behaviour is the same |
| conflicting default: `VERIFY_STAMP` empty (gate off, against a `.agent/verify-stamp` fallback) | core-hooks R14, core-verify R9 | D-11 (A): gate off, no stamp, health WARNs; no fallback |
| conflicting default: `TOOLS_CHECK_CMD` empty, against `kit-info tools` | core-pipeline, core-install | empty in S3; core-install T10 changes it with its command |
| changed default: `SKILL_STATUS` | core-pipeline, core-install | D-4; the one changed (not added) fixture line |
| related, not duplicate: `REQUIRED_TOOLS` (existing; the installer refuses without them) and `CHECK_TOOLS` (new; what `kit-info tools` probes) | core-install, core-verify | both stay; ADAPTER.md should say how they differ |
| hook-read, not parse-once: `kc_config_name` runs `ka_get REPO_CONFIG \| head -n1` | core-hooks (via `kit_base_missing_msg`) | core-hooks R39 and T2 move it to `ka_val`; the static check now also catches `ka_get … \|` |
| hook-read via a subshell, out of scope: `hw_protected_globs` in `lib/hawthorne/policy.sh` reads `PROTECTED_PATHS` with `ka_get` in one `< <(…)` per process | Hawthorne (existing) | not changed: Hawthorne-only, pre-existing, once per process; listed so nobody counts it as new |

## 2. Interfaces: every "expects" against a "gives"

Status after the edits. "Fixed" means one side's name or format was changed to match the other's.

| expects | from | gives | status |
|---|---|---|---|
| core-verify: `kit_stamp_file`, `kit_stamp_write` | core-hooks R16 | both, plus `kit_stamp_ok` | fixed (R16 names `kit_stamp_file`) |
| core-verify: `merge_base`, `base_missing_msg`, `vendored_match`, `is_protected_test`, `policy_lines`, a cache ERE, a kit-enabled test | core-hooks `lib/kit-common.sh` | `kit_merge_base`, `kit_base_missing_msg`, `kit_vendored`, `kit_protected_test`, `kit_policy_files`, `KIT_CACHE_EXCLUDE`, `kit_scope` | fixed (core-verify uses core-hooks' names) |
| core-verify: `kit_changed_source <repo> [<cfgroot>]` | core-hooks | `kit_changed_source <scope root>` | fixed (core-hooks takes `[<cfgroot>]`) |
| core-verify: `hooks/kit/`, a lint test for it | core-hooks | flat `hooks/kit-*.sh`, `hooks/kit-hooks.json` | fixed (flat; `tests/run.sh` shellchecks `hooks/*.sh`; the extra lint test is dropped) |
| core-verify, core-install: a `PostToolUse` registry entry | core-hooks R42 (allowed only PreToolUse, Stop, SubagentStop) | — | fixed (R42 allows `PostToolUse`; core-verify T13 adds the entry) |
| core-hooks: core-verify writes the stamp only through `kit_stamp_write` | core-verify R9 | wrote it itself, with a fallback path | fixed (the empty case by D-11) |
| core-hooks, user-steps: D-3's forbidden-list entry | D-3 answer | core-hooks R31a said the list "doesn't change" | fixed (R31b, T9) |
| capability-slots: `v_attention` | core-verify | `AV_ATTENTION_HOOKS` | fixed (capability-slots appends to the array) |
| capability-slots: `js_run_script` | core-verify | the module protocol's `plan e2e` | fixed (R16, R17, §4.2, §4.3 use `plan e2e`) |
| capability-slots: `SCAN_EXCLUDES` | core-verify | not named in Interfaces | fixed (core-verify gives it, in `lib/verify/scan.sh`) |
| capability-slots: `lib/verify/e2e.sh`, `mode_e2e` | core-verify | the same | matches |
| core-pipeline: the `e2e` line of `agent-verify paths` | capability-slots | `kit-info slots e2e` (R32) | fixed (core-pipeline R9) |
| core-pipeline: `kit-info slots --brief e2e` | capability-slots | `kit-info slots brief e2e` (R28) | fixed |
| core-pipeline: planner flag under `## Needs attention` (R11) | — | capability-slots R33 said "open questions" | fixed (R33 and §7 use Needs attention; open questions stop `/ship`) |
| core-pipeline: user-steps' linter, "if any" | user-steps | `steps_lint` | fixed (core-pipeline's test runs it) |
| core-pipeline, user-steps: user-steps D-2 "open" | user-steps | decided | fixed |
| core-install: tool probes in a file it can source | core-verify | `lib/verify/tools.sh` | fixed (named on both sides) |
| core-install: `hooks/kit-hooks.json`, schema 1 | core-hooks | the same | matches |
| core-install: WORKFLOW-RULES, kit rules, CORE-RULES order | core-pipeline | the same | matches |
| core-install: `TOOLS_CHECK_CMD` default `kit-info tools` | core-pipeline | empty | fixed (staged, as above) |
| core-install: every spec's MIGRATION rows | all | — | filled in core-install design.md, settled by D-10 to D-12 |
| core-pipeline, core-install: `/kit-status` | D-4 | the same | matches |

## 3. File ownership

No file has two owners **within** a spec. Across specs, these files are shared, and each stage runs one foreground task
at a time, so the order below settles it:

| stage | shared files | order |
|---|---|---|
| S1 | `lib/adapter.sh`, `ADAPTER.md`, `README.md`, `tests/mocks/workspace/kit/adapter.conf`, the D-5 fixtures | user-steps T1, T2 → core-hooks T1–T9 → user-steps T3 |
| S2 | (one spec) the web mock's adapter: each `VERIFY_STACKS`/`FORMATTERS`/`SCAN_RULE_PACKS` line lands with what it names, or `kit-info health` FAILs and `tests/test-contract.sh:80,:217` break | T2 (rule pack), T5 (workspace module), T8 (js), T10 (py) |
| S3 | `lib/adapter.sh`, `ADAPTER.md`, `bin/kit-info`, `README.md`, the web mock, the D-5 fixtures | capability-slots T1–T3 → core-pipeline T1–T7 → capability-slots T4–T8 |
| S4 | (one spec) `lib/adapter.sh`: T2 and T10 | in task order |

Across stages, later stages edit files earlier ones created (`bin/kit-info`, `hooks/kit-hooks.json`,
`lib/verify/e2e.sh`), each named as an owned change in the later task.

## 4. Stage sizing and exit criteria

| stage | tasks | fits 6 hours? | exit criteria checkable? |
|---|---|---|---|
| S1 | 12 (user-steps 3, core-hooks 9) | probably, the guess being 10 to 14 tasks a night | yes: each criterion maps to a task's test (user-steps tasks.md; core-hooks tasks.md table) |
| S2 | 23 | unlikely; core-verify says T20–T23 may not fit | yes, after the edits: T22 covers "fast, full, diff, paths", T11 the stamp (web mock, plus a workspace copy with `VERIFY_STAMP`), T7–T10 the modules, T12–T13 and T5 the slots. D-14 (A) splits it: S2a T1–T19, S2b T20–T23 |
| S3 | 15 | borderline | yes: T3 (render), T3's R7 case (D-18 grep), capability-slots T4 (Needs attention and the errors) |
| S4 | 19 | unlikely; core-install says "likely two nights" | yes: core-install T14–T19 cover MIGRATION, VERSION and the release check. D-14 (A) splits it: S4a T1–T12, S4b T13–T19 (the release) |

The only history is two trial runs of two small tasks each (8 and 23 minutes, $2.60 and $3.49), so these are guesses.

## 5. D-18 and test-clean

- `tests/test-clean.sh`: 3/3 pass. It checks tracked files only, and docs/specs is untracked, so its word, email and
  12-digit-id checks were also run over `docs/specs/`: no hits.
- D-18 grep over the specs: every hit cites a web-kit source file or lists names to forbid, except core-pipeline's
  MIGRATION guidance (`/web-spec` → `/{{SKILL_SPEC}}`), now written as `/<prefix>-spec`.
- Paths into the web kit's repo were reworded in core-hooks design.md and capability-slots requirements.md.
  campaign.md and specs-brief.md still name it; they weren't edited (by request).

## 6. The briefs, filed and decided

All five were answered A on 2026-11-14 (D-10 to D-14 in `decisions.md`, recorded from the main checkout).

| brief | id | question | answer (A) |
|---|---|---|---|
| R1 | D-10 | which shell-guard rules are built in, and which move to a kit's `GUARD_PROD_RULES` | the eight hosting providers move to the web kit's adapter; the rest stays built in |
| R2 | D-11 | what the gate and agent-verify do with `VERIFY_STAMP` empty | gate off, no stamp, health WARNs |
| R3 | D-12 | `TOOL_HINTS` key or `kit_tool_hint` function | the function only |
| R4 | D-13 | may /onboard write `E2E_FRAMEWORK` without asking when the default and the detection agree | yes (capability-slots R30; core-pipeline R15 follows) |
| R5 | D-14 | re-plan S2 and S4 into two nights each, or let check-ins split them | re-plan into six stages, USD total $360 (the campaign re-plan is the user's) |

core-hooks' `questions/Q1` and `Q2` are superseded by D-10 and D-11.
