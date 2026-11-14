# user-steps: tasks

Ordered. In each task the tests come first (test-writer), then the implementation (implementer). Each file has one
owning task, except `ADAPTER.md`: T2 owns its key row and T3 its template paragraph, and T3 runs after T2. Every task finishes with `tests/run.sh` passing as well as its own test. In S1 this spec shares the
night with core-hooks, in this order: T1, T2, core-hooks T1 to T9, then T3 (reconcile, 2026-11-14). Both specs edit
`lib/adapter.sh`, `ADAPTER.md`, `README.md`, `tests/mocks/workspace/kit/adapter.conf` and the D-5 fixtures, one task
at a time, and core-hooks T6 and T9 need T2's `ACTIONS_DIR`.

- [ ] T1: The checker and the emitters, `lib/steps.sh` (R12–R15)
  - Tests first, `tests/test-steps.sh` (new):
    - fixtures, good and bad, one for each problem design.md names, each checked for the exact `<line>: <problem>`;
    - `--generated` letting several lines and `#` lines through, while still refusing `$ `;
    - fences that no header precedes are ignored (including a 4-backtick fence holding a step block);
    - `steps_count` on 0, 1 and 3 headers;
    - the emitters' output passes `steps_lint --generated`, and `steps_step` strips `*`;
    - the property test (R13): `RANDOM=13`, 200 generated lists (1–9 steps of bash, text or manual kinds, with or
      without prose, expect and optional notes) all pass, and each of the six mutations of each list fails naming the
      mutated line.
  - Implement: `lib/steps.sh` (about 90 lines: awk for the checker, plain bash for the emitters).
  - Owns: `lib/steps.sh`, `tests/test-steps.sh`.
  - Verify: `bash tests/test-steps.sh`, then `tests/run.sh`.

- [ ] T2: The rule, the key and the skills (R1–R11, R22, R23, R25, R26). Depends on T1.
  - Tests first, `tests/test-steps-docs.sh` (new):
    - CORE-RULES has `## Copy-ready steps`, at no more than 330 words (`wc -w`, the example included);
    - the example between its 4-backtick fences passes `steps_lint`;
    - the text names action scripts, `{{ACTIONS_DIR}}`, `set -euo pipefail`, "Only the user runs action scripts", `! `
      and "relay them exactly as printed";
    - "the exact command" appears in none of CORE-RULES and the four skills, and each of them mentions
      "Copy-ready steps";
    - the step blocks in the hawthorne and moab skills pass `steps_lint`;
    - `kit-info render` of CORE-RULES and of each of the four skills succeeds on both mock kits, with no unknown key;
    - the rendered CORE-RULES names `.agent/actions` for the web mock and `.agent/for-you` for the workspace mock;
    - `kit-info` prints `ACTIONS_DIR` with its default (`KIT_ADAPTER` pointing at a bare adapter) and with the
      workspace mock's value.
  - Implement:
    - `lib/adapter.sh`: the `KA_KEYS` line `"ACTIONS_DIR|s|.agent/actions|where agents write action scripts for the
      user, relative to the root"`, next to `PROPOSALS_DIR`;
    - `ADAPTER.md`: the key's row;
    - `tests/mocks/workspace/kit/adapter.conf`: one added line, `ACTIONS_DIR=.agent/for-you`;
    - `rules/CORE-RULES.md`: the section and line 66, as in design.md, with D-3's wording (D-3 is A);
    - the skill edits in design.md's table.
  - Owns: `lib/adapter.sh`, `ADAPTER.md` (the key row), `tests/mocks/workspace/kit/adapter.conf`,
    `rules/CORE-RULES.md`, `skills/{hawthorne,moab,status,decide}/SKILL.md`, `tests/test-steps-docs.sh`, and one line
    each in `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`.
  - D-5 is A: add `ACTIONS_DIR	.agent/actions` to the defaults fixture, and a set value to the full-kit fixture, in
    `KA_KEYS` order. The fixtures exist once the user's one-time D-5 edit of `tests/test-kit-info.sh` is on main; if it
    isn't, `tests/run.sh` fails at test-kit-info.sh:68 and :197: park T2, and don't edit the test.
  - Verify: `bash tests/test-steps-docs.sh`, then `tests/run.sh`.

- [ ] T3: The morning report in steps, and the template grammar (R16–R21, R24). Depends on T1 and T2.
  - Tests first, `tests/test-steps-report.sh` (new). It sets up its own Hawthorne harness, stub lead and mock verify
    commands, copied from `tests/test-contract.sh`'s setup (D-1: that file stays as it is). Then:
    - one short run on the web mock with a remote and evidence, one on a repo with no remote, and one on the workspace
      mock;
    - for each, `hawthorne report`, after which the `## Morning actions` section passes `steps_lint --generated`;
    - the numbers run from 1 across the section;
    - the lines inside its fences equal a fixture of 0.2.3's lines for that state, minus the comments that moved
      (R17);
    - then, with the run file edited by jq (a campaign name, `partial: true`, no evidence), `hawthorne report` again
      for the campaign, partial and no-evidence layouts, each linted;
    - a tampered copy of the web mock whose template uses `step:` and `note:`: the steps and notes appear, a step
      with no commands is a manual step, and the `{{?EVIDENCE}}` prefixes still apply;
    - the core's own template, rendered on the web mock: three steps, the third manual;
    - a missing template gives a prose line and no step.
  - Implement:
    - `lib/hawthorne/report.sh`: source `lib/steps.sh`. In `hw_actions_for` add the grammar; `hw_local_actions` and
      `hw_section_actions` emit steps as in design.md's table. Wrap the cleanup in one step. Add the zsh line after the
      opening sentence. No change to what any command line says, or to anything outside the Morning actions section;
    - `templates/morning-actions.txt`, as in design.md;
    - `ADAPTER.md`, the template grammar: `step:`, `note:`, the default title;
    - `README.md`, `lib/steps.sh` in the layout list.
  - Owns: `lib/hawthorne/report.sh`, `templates/morning-actions.txt`, `ADAPTER.md` (the template paragraph),
    `README.md`, `tests/test-steps-report.sh`.
  - Verify: `bash tests/test-steps-report.sh`, then `tests/run.sh`, which must pass with `test-contract.sh` and
    `test-moab.sh` unchanged (R24).

## Exit criteria for S1, as these tasks check them
- "CORE-RULES.md defines the step format": T2's `tests/test-steps-docs.sh`.
- "templates/morning-actions.txt and the core skills use it": T3's core-template case, and T2's skill cases.
- "every user-steps task is done, and tests/run.sh passes with shellcheck run": each task's verify.
