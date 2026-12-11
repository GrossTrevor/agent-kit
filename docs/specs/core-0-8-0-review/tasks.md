# core-0-8-0-review: tasks

**Order:**
- **By day, today (design §9):** T2, the lead's key registration, then T1, the user's locked edits, both on
  `ship/core-0-8-0-s4-core-0-8-0-review` cut from main.
- **At night:**
  - health (T3, T4), then the schema and checker (T5, T6), the verify result (T7, T8) and the dry run (T9, T10);
  - then the release notes (T11).
- **Shared files:**
  - `bin/kit-info`: T4 → T6;
  - `ADAPTER.md`: T6 → T8 → T10;
  - `AGENTS.md` (the `--help` range): T6.

  Each test task owns only its new file, so T3, T5, T7 and T9 can be written ahead of their implementers.
- **+1 review:** none. No task changes a guard, a hook or the installer (design §8).
- **Locked edits:** T1 only, by the user, today. No night task owns a locked test, a fixture, a render sum, an
  existing mock line or a pinned source (`agents/*.md`, `skills/*/SKILL.md`).

**Every night task:**
- **New test files must be:**
  - mode 100755;
  - `shellcheck -x -S style` clean from the repo root (0.11);
  - free of twelve-digit runs and of email addresses outside `example.invalid`;
  - runnable with no git history beyond what they make in `$WORK`.
- **They call the core by path** (`$CORE/bin/agent-verify`, `$CORE/bin/kit-info`, `$CORE/bin/hawthorne`).
- **They cover both mocks** (`tests/mocks/web`, `tests/mocks/workspace`, copied to `$WORK`), and stub semgrep,
  gitleaks, bwrap, codex and claude. Never the network, and never a real `claude` or `codex`.
- **They write any file under `.kit/` or `.wskit/` from inside the test script**, never in a Bash command line that
  names the path (journal, S1 quirk).
- **Before committing, run the locked tests the task's files touch, unchanged** (R18). `agent-verify fast` takes
  about 19 minutes here: start it in the background, and write the next test task meanwhile.
- **Commit before reporting** (journal, S3): an agent's handback can end it before an uncommitted commit.
- **Commit subjects** are `test(Tn): …` and `feat(Tn): …`.

**Tasks:**

- [ ] T1: The user's locked edits (design §9), by the action script `.agent/actions/10-s4-t1-locked.sh`, which
  applies `.agent/actions/10-s4/t1-locked.patch` and commits it as `test(T1)`. It changes:
  - `agents/reviewer.md`, `skills/decide/SKILL.md` and `skills/formal-model/SKILL.md`, as `pinned-text.md` shows;
  - `tests/test-pipeline-agents.sh`, `tests/test-pipeline-skills.sh` and `tests/test-pipeline.sh` (`ADDED_080`);
  - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` (three lines each);
  - `tests/fixtures/render-0.4.0.sha256` (six sums and a note).

  Verify: `bash tests/test-pipeline-agents.sh && bash tests/test-pipeline-skills.sh && bash tests/test-pipeline.sh &&
  bash tests/test-pipeline-isolation.sh && bash tests/test-kit-info.sh`.
- [ ] T2: Register the three keys (R1): `KA_KEYS` defaults, ADAPTER.md rows in the agent-template table, MIGRATION.md
  "New adapter keys" rows, and the web mock's three lines (design §1). By the lead, today, before T1.
  Files: `lib/adapter.sh`, `ADAPTER.md`, `MIGRATION.md`, `tests/mocks/web/kit/adapter.conf` (additions).
  Verify: `bash tests/test-migration.sh && bash tests/test-steps-docs.sh`.
- [ ] T3: Tests for the keys' render and health (R2-R6). Render the reviewer, /decide and /formal-model with
  `kit-info render` on scratch adapter copies of both mocks. Cover:
  - **defaults:** R2's strings present, and the lines outside step 5 and the decide and formal-model lines
    byte-identical to the T1 render;
  - **non-Codex values on all three keys:** no `codex` in any case, and the commands and name present. Make it a
    property over at least 200 generated names and commands from a safe alphabet (R3);
  - **`SECOND_OPINION_CMD` empty:** the NONE line, no command, and the description without a second opinion;
  - **`SECOND_OPINION_ASK_CMD` empty:** decide's none line, no formal-model audit line, and no REVIEW.md run;
  - **the workspace line:** present on the workspace mock only (R5);
  - **the JSON twin:** step 7's `.json` sentence and `kit-info result-check` are in every reviewer render (R16);
  - **health:** a FAIL for each R6 case, naming the key; the defaults and both mocks pass, with health's output
    otherwise unchanged.

  Files: `tests/test-review-keys-0-8-0.sh` (new). Verify: it fails until T4, its render cases passing already.
- [ ] T4: The health checks (R6, design §2). Files: `bin/kit-info`. Verify: `bash tests/test-review-keys-0-8-0.sh &&
  bash tests/test-kit-info.sh && agent-verify fast`.
- [ ] T5: Tests for the schema and the checker (R9-R12). Cover:
  - `kit-info result-schema` prints JSON whose `$id` is `agent-kit-result/1`;
  - valid review and verify documents exit 0;
  - each rule broken alone exits 1 with its JSON path: a missing field, an unknown field at each level, a bad enum,
    a mismatched kind and verdict, `steps` on a review, `second_opinion` on a verify, a confirmed finding without
    severity, a dropped one without `why`, `line` 0, a two-line summary;
  - a property of at least 200 generated valid documents and one-rule mutations;
  - a schema copy with an unknown keyword exits 2 naming it (R12);
  - a missing file, bad JSON and no argument exit 2;
  - a document over 200 KiB is checked.

  Files: `tests/test-result-schema-0-8-0.sh` (new). Verify: it fails until T6.
- [ ] T6: The schema, the checker and the two verbs (R9-R12, design §3, §4), with `kit-info`'s header lines for them,
  the `--help` range adjusted (and AGENTS.md's note of it), and ADAPTER.md's "Results" section.
  Files: `lib/result/schema.json` (new), `lib/result/check.jq` (new), `bin/kit-info`, `ADAPTER.md`, `AGENTS.md`.
  Verify: `bash tests/test-result-schema-0-8-0.sh && bash tests/test-kit-info.sh && agent-verify fast`.
- [ ] T7: Tests for the verify result (R13-R15). On both mocks: `fast` and `full`, passing and failing, a skipped
  step, `nothing to check`, and a kit mode.
  - Each writes `<mode>-result.json` that passes `kit-info result-check`, with the verdict, summary and steps
    matching the printed line and logs.
  - `diff` and `paths` write none.
  - A stale `pass` file from an earlier run is gone when a later run of that mode fails or is killed mid-step (R14).
  - stdout, stderr and the exit status equal those of a core copy with the writer shadowed (R15).
  - An unwritable log directory gives the one stderr line and the same exit status.

  Files: `tests/test-verify-result-0-8-0.sh` (new). Verify: it fails until T8.
- [ ] T8: The writer (design §5) and ADAPTER.md's line on the result file. Files: `lib/verify/run.sh`,
  `bin/agent-verify` (only to remove a stale file where `LOGDIR` is made, if run.sh can't), `ADAPTER.md`. Verify:
  `bash tests/test-verify-result-0-8-0.sh && bash tests/test-verify-core.sh && agent-verify fast`.
- [ ] T9: Tests for the dry run (R7, R8).
  - **Refused:** with `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` set to `claude -p …` on scratch adapter
    copies of both mocks, `hawthorne dry-run` shows a REFUSED row for each, naming its key. It counts them in
    "refused or denied" and prints the NOT RUN sentence.
  - **Not refused:** at the defaults, with a non-forbidden other command, and with both empty, the output is
    byte-identical to a core copy with the new loop shadowed. The locked `hawthorne-overlay-0.5.0.txt` test passes.
  - **Nothing loosened:** the overlay written after a refused dry run holds no rule for the command.

  Files: `tests/test-hawthorne-second-opinion-0-8-0.sh` (new). Verify: it fails until T10.
- [ ] T10: The dry-run loop (design §7) and ADAPTER.md's sentence on it. Files: `lib/hawthorne/overlay.sh`,
  `ADAPTER.md`. Verify: `bash tests/test-hawthorne-second-opinion-0-8-0.sh && bash tests/test-contract.sh &&
  agent-verify fast`.
- [ ] T11: `release-notes.md`: the behaviour changes, the new keys with their defaults, and the test files, taken from
  `git diff --name-only 1003257 HEAD -- tests/`. Files: `docs/specs/core-0-8-0-review/release-notes.md` (new).
  Verify: `agent-verify full`.

