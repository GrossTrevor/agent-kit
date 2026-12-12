# core-0-8-0-lean: tasks

**Order:**
- **By day, today (design §8):** after S4 is merged, the lead cuts `ship/core-0-8-0-s5-core-0-8-0-lean` from main,
  does T2, builds T1's patch, and the user runs T1.
- **At night:** the schema (T3, T4), the key's health and the workspace warning (T5, T6), the rules text (T7, T8),
  review r2's fixes (T10, T11), then the release notes (T9), last.
- **Shared files:** `bin/kit-info`: T6 → T11. `ADAPTER.md`: T4 → T6. `MIGRATION.md`: T6. Each test task owns only its
  new file.
- **+1 review:** none. No task changes a guard, a hook or the installer (design §6).
- **Locked edits:** T1 only, by the user, today. No night task owns a locked test, a fixture, a render sum, an
  existing mock line or a pinned source.

**Every night task:** new test files are mode 100755, `shellcheck -x -S style` clean from the repo root (0.11), free of
twelve-digit runs and of email addresses outside `example.invalid`, need no git history, call the core by path, cover
both mocks copied to `$WORK`, and stub semgrep, gitleaks, bwrap, codex and claude. Before committing, run the locked
tests the task's files touch, unchanged (R16).

- [ ] T1: The user's locked edits (design §8), by `.agent/actions/11-s5-t1-locked.sh`, which applies
  `.agent/actions/11-s5/t1-locked.patch` and commits it as `test(T1)`: the six pinned sources (pinned-text.md),
  `ADDED_080`, the two kit-info fixture lines, 11 render sums, and (D-1 A) `rules/WORKFLOW-RULES.md:34` with
  `TASK_SIZE_NOTE` in `tests/test-pipeline-rules.sh`'s key list. Verify: `bash tests/test-pipeline-agents.sh && bash
  tests/test-pipeline-skills.sh && bash tests/test-pipeline.sh && bash tests/test-pipeline-isolation.sh && bash
  tests/test-kit-info.sh && bash tests/test-review-keys-0-8-0.sh && bash tests/test-pipeline-rules.sh`.
- [ ] T2: Register `TASK_SIZE_NOTE` (R5): `KA_KEYS` default, the ADAPTER.md row, the MIGRATION.md row and the web
  mock's line (design §1). By the lead, today, before T1. Files: `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`,
  `tests/mocks/web/kit/adapter.conf` (additions). Verify: `bash tests/test-migration.sh && bash
  tests/test-steps-docs.sh`.
- [ ] T3: Tests for the advisory status (R3, R15): a review with advisories passes `result-check`; an advisory without
  `title` or `source` exits 1 at its path; every S4 example document still passes; a 200-case property. File:
  `tests/test-result-advisory-0-8-0.sh` (new).
- [ ] T4: The schema's `advisory` status and ADAPTER.md's sentence on it (design §2). Files: `lib/result/schema.json`,
  `ADAPTER.md`. Verify: `bash tests/test-result-advisory-0-8-0.sh && bash tests/test-result-schema-0-8-0.sh &&
  agent-verify fast`.
- [ ] T5: Tests for the key (R5-R7, R14; R13's warning deferred, D-2 B): the planner and WORKFLOW-RULES renders at the
  default, at the web mock's value and over a 200-case property; health FAILs an empty value, `{{` and a backtick,
  one line each; both mocks as committed print no line for the key; R12's ADAPTER.md and MIGRATION.md sentences.
  The pinned text's presence: R1, R2, R8-R11's sentences in the renders. File: `tests/test-lean-keys-0-8-0.sh` (new).
- [ ] T6: Health for `TASK_SIZE_NOTE`, and the ADAPTER.md and MIGRATION.md guidance (design §1, §4; WORKFLOW-RULES'
  line moved to T1 by D-1 A, the warning deferred by D-2 B). Files: `bin/kit-info`, `ADAPTER.md`,
  `MIGRATION.md`. Verify: `bash tests/test-lean-keys-0-8-0.sh && bash tests/test-kit-info.sh && bash
  tests/test-pipeline-rules.sh && agent-verify fast`.
- [ ] T7: Tests for CORE-RULES' Code comments (R4): one section, its place, at most 10 lines, the sentences R4 names,
  no `{{`; the installed copy and the Codex body carry it. File: `tests/test-core-rules-comments-0-8-0.sh` (new).
- [ ] T8: The `## Code comments` section (design §2). File: `rules/CORE-RULES.md`. Verify: `bash
  tests/test-core-rules-comments-0-8-0.sh && bash tests/test-steps-docs.sh && bash tests/test-core-rules-backlog.sh &&
  bash tests/test-core-rules-background.sh && agent-verify fast`.
- [ ] T9: `release-notes.md`: the behaviour changes (the rules line's new wording at the default), the key and its
  default, and the test files from `git diff --name-only <the stage's merge-base> HEAD -- tests/`. File:
  `docs/specs/core-0-8-0-lean/release-notes.md` (new). Verify: `agent-verify full`.
- [ ] T10: Tests for review r2's findings (R17-R20), each first failing on the stage branch: a passing and a failing
  run with labels holding each control character below 0x20 (both mocks), the result written and accepted, the label
  whole and the summary one line, stdout, stderr and exit equal to a control copy with the writer a no-op; scratch
  schemas with `$ref` to `#/$defs/step/properties`, `#/$defs/a~1b` (with and without an `a/b` definition) and a valid
  one; documents with `01`, `+1`, `1.`, `.5` as numbers (exit 2) and inside strings (exit 0). File:
  `tests/test-result-r2-fixes-0-8-0.sh` (new).
- [ ] T11: The four fixes (design §5). Files: `lib/verify/run.sh`, `lib/result/check.jq`, `bin/kit-info`. Verify: `bash
  tests/test-result-r2-fixes-0-8-0.sh && bash tests/test-verify-result-0-8-0.sh && bash tests/test-review-fixes-0-8-0.sh
  && bash tests/test-result-schema-0-8-0.sh && agent-verify fast`.
