# capability-slots: plan

Stage S3 of the `core-workflow` campaign, run as two nights (core-workflow D-27: A). S3a is T1-T3 here, then
core-pipeline T1-T7. S3b is T4-T8 here. Input: requirements.md (R1-R38), design.md, tasks.md (T1-T8), and the
decided questions: capability-slots D-1 (A), core-workflow D-1, D-5/D-7, D-8, D-13 and D-27, D-20 and D-21 from the
web kit's log as requirements.md cites them, and core-verify D-2 (A) as the precedent for the task shape. This plan
keeps tasks.md's eight ids, their stages and their order. It changes what each id holds (proposed D-2 below): every id
is its own tests and then its code.

## Open questions

Two briefs, written as files because this plan was made in a linked worktree: `docs/proposals/capability-slots-plan.md`
(D-2) and `docs/proposals/capability-slots-plan-2.md` (D-3), one brief per file as `kit-status decision add` needs.
The lead files them with `kit-status decision add capability-slots --file <file> --by planner`, in that order, and the
user answers with `/decide capability-slots`. kit-status assigns the real ids; D-2 and D-3 are what they will be if
nothing else is filed first.

- **D-2 (proposed; blocks S3a's prep; safe to take the default): the test-only ids can't pass Hawthorne's per-task
  check.** tasks.md's T1, T4 and T6 commit a test that is red until the next id. Hawthorne needs each task's verify
  and `agent-verify fast` to pass after the merge, so each would park, as core-verify's did before its D-2. This plan
  is written as option A, the default: each id is tests then code, split by scope as below. If the user picks B, the
  plan's ids still hold, but T1 parks tonight.
- **D-3 (proposed; blocks S3b's prep, not tonight): R16 and R19 as written break nine locked core-verify cases.**
  `tests/test-verify-modes.sh:416-470` runs `e2e` with `E2E_FRAMEWORK` unset and expects the modules' `plan e2e` steps
  to run, where R19 says "otherwise run nothing". `tests/test-verify-workspace-modes.sh:345-357` runs `E2E_CMD` on the
  workspace mock, which T2 gives `E2E_FRAMEWORK=bats`, and R16 probes the framework's tool (not on PATH here) before
  running `E2E_CMD`. T4 below is written as option A, the default: unfilled runs what it runs today, plus the warning,
  and the tool probe guards only the framework's own command.
- **Settled by the spec, the locked tests or the code, noted here so nobody asks again:**
  - *R22 and the attention seam.* Design §5 has T5 append `ks_attention` to `AV_ATTENTION_HOOKS`. core-verify's locked
    `tests/test-verify-diff.sh:229-236` pins that any hook line makes the report `RISK`. Its `:221` (`LOW 2 0`) and
    `:280` (`RISK 21 19`) pin the "needing attention" count on web-mock kits, where e2e is unfilled (and, in `K_PLAIN`,
    stack too). R22 says unfilled leaves the level alone. So T5 renders `### Capability slots` in `diff.sh` itself, and
    only `invalid` lines count toward the number and raise the level to `RISK`. The hook that T5 appends to
    `AV_ATTENTION_HOOKS` prints only in `full`, as the `needs attention:` block. Where the code sits is the campaign's
    to delegate ("May decide").
  - *R23's `slots valid` step* is added only when a slot is `invalid`. On a valid config, `full`'s step count and summary
    are unchanged (`tests/test-verify-core.sh:207`, `:496`).
  - *R10's grep.* `lib/adapter.sh`'s new `E2E_FRAMEWORK_DIRS` default names `@CORE@/lib/slots/e2e`, and hooks source
    `lib/adapter.sh`. So T1 checks that no file under `hooks/`, and none of `lib/kit-common.sh`, `lib/kit-rules.sh` and
    `lib/hawthorne/policy.sh`, contains `slots`, and that `lib/adapter.sh` and `lib/common.sh` never source anything
    under `lib/slots`.
  - *R12* accepts a `KA_FUNCTIONS` name too: the credentials row names `kit_credentials_ok_for`.
  - *R6(b).* T3 adds `(slot: <id>)` to the ADAPTER.md row of every registered key, S1's and S2's included. It's docs
    only. The locked `tests/test-kit-hooks-keys.sh:137-140` reads only the key and default cells.
  - *`kit-info health` with no kit root.* `tests/test-verify-js.sh:181` and `tests/test-verify-py-verbs.sh:198` run
    health on the web mock from a scratch directory and expect no FAIL. There, only the kit-level checks (E6, E7) run.
  - *`paths`' slots block.* New lines go after the four that are there. `tests/test-verify-paths.sh:180-185` takes the
    first line matching a label.
  - *The suggest line when nothing is detected.* R27's `<surfaces>` is then `-`. This is message wording, which the
    campaign delegates.
  - *Where the brief lives.* Design §Components puts the detector and the brief in `lib/slots/surface.sh`. Here, T7's
    brief goes in `lib/slots/brief.sh`, so T6 and T7 own different files. The `kit-info slots` table, its fix lines and
    the e2e detail lines go in `lib/slots/list.sh` (T3), so `lib/slots.sh` and `lib/slots/e2e.sh` each have one owner.
  - *The framework files move from T3 to T2.* E1's list of known frameworks and the R3/R36 enumeration need
    `playwright` to be known, so the four `.conf` files land with the state function.
- **Checked as text only, by design:** R33-R35 and R30's `/onboard` side describe agent behaviour. T8 checks the
  rendered templates' text, as tasks.md says. R11's web kit and work kit layers are outside this repo. Here, only the
  core's layer (e2e unset, the registry rows) is checked, by T1 and T3.
- **Production actions:** none. No deploy, data, migration or hosted service (design.md, "Security and privacy").

## How the plan is built

- **One package.** `agent-verify paths` shows one root and no `package.json`. `fast` is `EXTRA_FAST_CMD=tests/run.sh`:
  every `tests/test-*.sh`, then shellcheck. That takes about 19 min now, and 38 min alongside a review (journal,
  2026-11-18). Each task's verify is its own test file, then `agent-verify fast`, the run Hawthorne's step 5 asks for.
  Tasks never run `full`. This spec is complete only after T8, so its wrap-up (`agent-verify full`, the change report,
  the review with the Codex second opinion, the verifier) runs at the end of S3b, not S3a.
- **`agent-verify` means two things.** The verify the session runs is the installed kit's. The core's
  `bin/agent-verify` runs only inside the tests, called by path (`"$CORE/bin/agent-verify"`), never by the bare name.
- **Tests first, inside each id (D-2 A).** The test-writer writes the files under *tests* and commits them as
  `test(Tn): …`. The implementer then writes the files under *code* and commits them as `feat(Tn): …`. `kit-status
  --check` reads those subjects. The test guard refuses an edit of any test file already on HEAD (journal,
  2026-11-18), so a wrong test goes back to the test-writer, and a later id that needs more cases writes a new file.
  T8 tests code already merged and is green when it lands. If it exposes a defect, the implementer fixes it in the
  file that holds it and says so in the hand-off.
- **The user journey is the command line, with no browser surface.** T4 and T5 run `agent-verify` end to end in
  scratch repos built from `tests/mocks/web` and `tests/mocks/workspace`. T3, T6 and T7 run `kit-info` the same way.
  That is this spec's e2e, so there is no `agent-verify e2e` task.
- **Order and branches.** Hawthorne runs one foreground task at a time. Across specs, the order is fixed
  (core-pipeline tasks.md:3-7): T1-T3 here, then core-pipeline T1-T7 in S3a, then T4-T8 here in S3b, with T8 after
  core-pipeline T4 and T6. `kit-status` refuses another spec's ids in the Task index, so cross-spec dependencies are in
  each task's `deps` line and in the table below. Recommended for prep: create core-pipeline's S3a ship branch with
  `--from` this spec's S3a ship branch (journal, 2026-11-15 00:39 and 2026-11-17 09:56), and don't start core-pipeline
  T1 until T3 here is done. S3b starts from main after both S3a branches merge.
- **Frozen here:** `hooks/`, `lib/kit-*.sh`, `lib/common.sh`, `lib/hawthorne/`, `lib/moab/`, `lib/status/`,
  `templates/morning-actions.txt`, and every existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` and
  `tests/stub-claude.sh` (requirements "Must not change"; D-1). From S2, only the files T4 and T5 name are edited. A
  task that needs anything else frozen stops and reports it.
- **Rules for every task:**
  - **Pin the mock lines you depend on, and nothing a later task changes.** T2 appends E2E lines to both mocks, and
    core-pipeline T2 appends more. So every test builds its kit in `$WORK` from a copy of the mock's `kit/`, with
    `grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)='`, and appends exactly what the case needs. The exception is a
    check of a mock as committed. Never pin the length of `KA_KEYS`, the `kit-info --help` line count or range, or the
    set of `kit-info slots` subcommands. A usage-error case uses `kit-info slots nosuchslot`, never `suggest` or
    `brief`, which T6 and T7 add.
  - Each new `tests/test-*.sh` sources `tests/lib.sh` and is executable. Check that `git ls-files -s` shows `100755`
    before committing (journal, 2026-11-16 08:51). It needs neither this repo's git history nor the web kit's repo,
    and it runs in under a minute. Property cases call the sourced functions, not `kit-info` per case.
  - Under `pipefail`, capture output first, then grep it. Never `cmd | grep -q`. And `x=$(f) || exit 2` where a
    failure must stop the script (AGENTS.md, Traps).
  - Run shellcheck (`-x -S style`) on every file you touch before committing (journal, 2026-11-17 07:28).
    `tests/run.sh` checks `lib/*.sh`, `lib/*/*.sh` and `tests/*.sh`.
  - Framework files and repo config are parsed with `ka_unquote_to` and sed, never sourced or `eval`ed. Nothing a
    hook runs changes.
  - Synthetic data only. `.env` files are made under `$WORK` at test time, with the file tools, and never committed.
    No test or commit message names a deploy command or the cloud provider (journal, 2026-11-18 07:37). Timestamps
    use `touch -d @<epoch>`: `tests/test-clean.sh` rejects twelve-digit runs.
  - Commit named paths only (`git add <files>`), never `-A` (journal, 2026-11-15 00:19).
  - A plan line's deps are written `deps (must merge first): …`, and verify is one backticked command on one line
    (journal, 2026-11-14 23:46 and 2026-11-17 00:02).

## Cross-spec order and the shared files

Both specs edit these, one task at a time. Each later task appends to what the earlier one left; no task rewrites
another's lines. Within each stage, this spec's tasks own disjoint files except where this table says otherwise.

| file | S3a, in order | S3b, in order | what each adds |
|---|---|---|---|
| `lib/adapter.sh` | T1 → core-pipeline T1 | — | T1: two `KA_KEYS` rows right after `VALUE_ALLOW`. core-pipeline T1: five rows as one block right after `EVIDENCE_DOCUMENTED`, and the `SKILL_STATUS` default |
| `tests/fixtures/kit-info-defaults.tsv`, `-full.tsv` | T1 → core-pipeline T1 | — | T1: two lines in each, after `VALUE_ALLOW`, in `KA_KEYS` order. core-pipeline T1: five lines each after `EVIDENCE_DOCUMENTED`, and the one changed `SKILL_STATUS` line |
| `ADAPTER.md` | T3 → core-pipeline T1 → core-pipeline T2 | — | T3: `### Capability slots`, `### Repo config keys`, two key rows, `(slot: <id>)` on the registered keys' rows. core-pipeline T1: its rows and `### Pipeline templates`. core-pipeline T2: `## Skills and rules` |
| `bin/kit-info` | T3 → core-pipeline T2 | T6 → T7 | T3: `cmd_slots`, `health_slots`, two header lines, the range. core-pipeline T2: `render_value` and the name check, header unchanged. T6: `slots suggest e2e`. T7: `slots brief e2e`. Each of T6 and T7 adds one header line and moves the range |
| `AGENTS.md` | T3 | T6 → T7 | the `kit-info` `--help` range only |
| `README.md` | core-pipeline T7 | T4 | core-pipeline T7: the layout block and "What it holds". T4: the `lib/` layout line gains `slots.sh  slots/`, after core-pipeline's edit, so S3a has one owner |
| `tests/mocks/web/kit/adapter.conf` | T2 → core-pipeline T1 | — | T2: `E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e`. core-pipeline T1: five lines at the end. Never an `E2E_FRAMEWORK` line (campaign DoD) |
| `tests/mocks/web/kit/` (new files) | T2 → core-pipeline T1 | — | T2: `e2e/mockwright.conf`. core-pipeline T1: `onboard-steps.md` |
| `tests/mocks/workspace/kit/adapter.conf` | T2 | — | `E2E_FRAMEWORK=bats` |
| `agents/planner.md`, `agents/test-writer.md`, `agents/verifier.md`, `skills/onboard/SKILL.md` | core-pipeline T4, T6 create them | T8 | T8 only fixes a defect its test exposes |
| `lib/verify/e2e.sh` | — | T4 | core-verify's file: `mode_e2e`'s body |
| `lib/verify/diff.sh`, `modes.sh`, `paths.sh` | — | T5 | core-verify's files: the slot block and its count, one call in `mode_full`, one call in `mode_paths` |

Within this spec, `lib/slots.sh` (T1), `lib/slots/e2e.sh` and `lib/slots/e2e/*.conf` (T2), `lib/slots/list.sh` (T3),
`lib/verify/slots.sh` (T5), `lib/slots/surface.sh` and `tests/slot-fixtures.sh` (T6) and `lib/slots/brief.sh` (T7)
have one owner each. A later task sources them and doesn't edit them.

## Tasks

### T1: The slot registry and its resolution
- `goal`: `lib/slots.sh` with the registry (`KS_SLOTS`, the nine rows of design §3), `KS_REPO_KEYS`, `ks_value` (the
  value and its source), the generic `ks_state` (dispatching to `ks_state_<id>` when defined) and `ks_attention`; the
  two `KA_KEYS` rows and their D-5 fixture lines
- `requirements`: R1, R2, R4 and R5 (which slots print an attention line), R6, R7, R10, R12, R13 (the two keys), R37
  (resolution)
- `size`: L (about 280 lines: `lib/slots.sh` about 110, 2 `KA_KEYS` rows, 4 fixture lines, a test of about 170). Not
  split: the campaign fixes the ids (D-27), and each id is its tests and then its code (D-2).
- `milestones`: none
- `verify`: `bash tests/test-slots.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/test-slots.sh` (new). The cases:
      - the registry: eight fields a row; kind `run|list|tool`; required and additive `yes|no`; the ids exactly `e2e
        stack graph formatter scanner-rules secrets prod-guards client-prefixes credentials`; `e2e` and `stack`
        required; `scanner-rules`, `prod-guards` and `client-prefixes` additive;
      - R12: every key a row names is in `KA_KEYS`, `KS_REPO_KEYS` or `KA_FUNCTIONS`;
      - the keys: with an empty adapter, `kit-info get E2E_FRAMEWORK` is empty, and `E2E_FRAMEWORK_DIRS` is
        `$CORE/lib/slots/e2e`, kinds `s` and `a`;
      - R2 and R37: in a `$WORK` repo with two `REPO_CONFIG` files, every subset of {environment, local, repo, kit} set
        for `E2E_FRAMEWORK` and for one plain adapter key. `KS_V` is the highest layer's value. `KS_SRC` is
        `environment`, `local:<file>`, `repo:<file>`, `kit` or `core`. An empty environment variable doesn't win;
      - parity with `cfg_get` (core-verify D-5): `export `, quoted values, a ` # comment` and trailing space parse the
        same, and a linked worktree finds the main checkout's repo config;
      - the generic states: stack `filled` from `VERIFY_STACKS`, or from `EXTRA_FAST_CMD`, else `unfilled`;
        `formatter` unfilled prints no `ks_attention` line (R5), and stack unfilled prints one (R4). An additive slot's
        value is the merged list, default first (R7). A plain key set in the environment or a local file prints an
        attention line saying so (R25's form);
      - R10: the grep in "Settled" above;
      - sourcing `lib/slots.sh` twice prints nothing and changes nothing.

      It doesn't pin e2e's messages, which T2 owns. It checks only that the web mock's e2e, with the E2E lines
      dropped, is `unfilled`.
    - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`: `E2E_FRAMEWORK` (empty), then
      `E2E_FRAMEWORK_DIRS<TAB>$CORE/lib/slots/e2e`, right after the `VALUE_ALLOW` line in each (D-5). The locked
      full-kit adapter doesn't set them, so both files carry the defaults.
  - code (implementer):
    - `lib/slots.sh` (new). It needs `lib/adapter.sh` and `lib/common.sh`, defines functions and arrays only, and
      runs nothing when sourced;
    - `lib/adapter.sh`: `E2E_FRAMEWORK|s||…` and `E2E_FRAMEWORK_DIRS|a|@CORE@/lib/slots/e2e|…`, right after
      `VALUE_ALLOW`.
- `deps` (must merge first): none. It's the first task of S3a, on main after S2g.
- `risk`: medium. `lib/adapter.sh` is the `adapter` risk path, and hooks source it, so the rows add no code. A fixture
  order that differs from `KA_KEYS` fails the locked `tests/test-kit-info.sh:68` and `:197`. Every core-pipeline
  template renders against these rows. If `ks_value` parses differently from `cfg_get`, `kit-info slots` and
  `agent-verify` disagree about the same config.

### T2: The e2e slot's state, validation and framework files
- `goal`: `lib/slots/e2e.sh`. It holds the framework-file parser (`ka_unquote_to`, never sourced, `@KIT@` and
  `@CORE@` expanded, read once a process into `KS_FW_<field>[name]` from `E2E_FRAMEWORK_DIRS`, a kit file replacing
  the core's by name) and `ks_state_e2e`, with E1-E7 (design §4.4, §4.5). Also the four core framework files and the
  mocks' additions.
- `requirements`: R3, R13, R14, R15, R36, R37 (for e2e)
- `size`: L (about 330 lines: `e2e.sh` about 130, four `.conf` files about 44, `mockwright.conf` about 10, 2 mock
  lines, a test of about 150). Not split, for the reason in T1.
- `milestones`: none
- `verify`: `bash tests/test-slots-e2e.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/test-slots-e2e.sh` (new). The cases:
      - the four core files parse, and every field equals design §4.2's table, pinned in the test;
      - the web mock as committed knows `mockwright`. A `$WORK` kit's `e2e/playwright.conf` replaces the core's (its
        `LABEL` wins);
      - E1-E7: each makes the slot `invalid`, with design §4.5's message, where `<file>` is the repo config's name, the
        local file's, `the environment` or `kit/adapter.conf`;
      - E6, each way: a line that isn't `KEY=value`; no `LABEL`, `EVIDENCE` or `TESTS`; neither `SCRIPT` nor `CMD`;
        an `EVIDENCE` that doesn't compile; a file named `custom.conf`, `none.conf` or `Bad_Name.conf`;
      - never sourced: a framework value of `$(touch <marker>)` leaves no marker and reads back literally;
      - `E2E_NONE_REASON` with a framework other than `none` is not an error. Unfilled with `E2E_CMD` set gives a fix
        that suggests `E2E_FRAMEWORK=custom`;
      - the mocks as committed: workspace `filled bats` from `kit`, web `unfilled`;
      - [PROPERTY] all 96 combinations of `E2E_FRAMEWORK` ∈ {unset, playwright, mockwright, custom, none, bogus} ×
        `E2E_CMD` set or not × `E2E_NONE_REASON` set or not × source ∈ {environment, local, repo, kit}. Each case
        checks three things against an expected table the test computes on its own:
        - exactly one of `filled`, `declined`, `unfilled`, `invalid` (R3);
        - `ks_attention` prints an e2e line iff the state is unfilled or invalid or the source is the environment or a
          local file (R36);
        - with a lower layer also set to another value, the higher layer wins (R37).
    - `tests/mocks/web/kit/adapter.conf`: append `E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e` (D-1, an addition).
    - `tests/mocks/workspace/kit/adapter.conf`: append `E2E_FRAMEWORK=bats`.
    - `tests/mocks/web/kit/e2e/mockwright.conf` (new): `LABEL=Mockwright`, `TOOL=mockwright` (a stub the tests put on
      PATH), an `INSTALL` text, `CMD=mockwright run e2e`, `FILES=e2e/**/*.mock`, `EVIDENCE=^mockwright: [1-9][0-9]*
      passed`, `SURFACES=cli`, and a `TESTS` line. T4 depends on these values and pins them.
  - code (implementer): `lib/slots/e2e.sh` (new) and `lib/slots/e2e/{playwright,hurl,bats,maestro}.conf` (new). The
    files moved here from T3 (see "Settled").
- `deps` (must merge first): T1.
- `risk`: medium. The parser reads files a kit supplies, so it must never source or eval them (design, "Security and
  privacy"). E6 fails closed: a malformed file makes the slot invalid and never drops a framework silently. Once T3
  lands, E6 and E7 FAIL `kit-info health`, which Moab's preflight reads, so `mockwright.conf` must stay valid. The
  locked `tests/test-verify-js.sh:181-184` and `tests/test-verify-py-verbs.sh:198-210` expect the web mock's health to
  have no FAIL. The workspace mock's `bats` line meets the locked e2e cases only in T4, under D-3 A.

### T3: `kit-info slots`, the health lines and ADAPTER.md
- `goal`: `kit-info slots [<id>] [--json]`. It uses `lib/slots/list.sh` for the table, the fix lines, the e2e detail
  lines (`run:`, `tests:`, `evidence:`, `tool:`) and the JSON. Also the `slots` FAIL lines in `kit-info health` (E6
  and E7 always; E1-E5 for the kit root's repo config, D-1 A), the header and its range, ADAPTER.md's slot sections
  and AGENTS.md's range.
- `requirements`: R5, R7 (the merged list shown), R9, R11 (the core's layer), R14 (shown), R15, R20 (`kit-info`'s
  part); S3a's exit criterion 4
- `size`: L (about 300 lines: `list.sh` about 80, `bin/kit-info` about 45, ADAPTER.md about 60, AGENTS.md 1, a
  test of about 150). Not split, for the reason in T1.
- `milestones`: none
- `verify`: `bash tests/test-slots-kit-info.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-slots-kit-info.sh` (new), on both mocks. The cases:
    - `kit-info slots` in a web-mock repo: one line per registry id. The e2e line is design §5.1's unfilled line,
      naming the mock's first `REPO_CONFIG` file (`.kit/mock.conf`). `formatter` is `unfilled (optional)`. Exit 0;
    - the workspace mock as committed: `e2e: filled bats (kit)`;
    - `kit-info slots e2e`:
      - filled: `run:`, `tests:` (the framework's `TESTS`), `evidence:` and `tool:`, which reads `tool: mockwright
        (not on PATH: <INSTALL>)` without the stub, and `(on PATH)` with it;
      - declined: `declined none (repo: .kit/mock.conf) — <reason>`;
      - an ignored `E2E_NONE_REASON` is noted;
    - `--json`: an array whose objects have exactly `id kind required additive state value source message fix`,
      checked with jq;
    - exit codes: 1 with any slot invalid; 2 for `kit-info slots nosuchslot`, an unknown flag, and outside any kit
      root;
    - health:
      - E6 (a malformed file in a `$WORK` kit's `e2e/`) and E7 (the adapter's `E2E_FRAMEWORK=none`) FAIL, even from a
        scratch directory with no kit root;
      - E1-E5 each FAIL in a repo, including S3a's two named cases: `none` without `E2E_NONE_REASON`, and `custom`
        without `E2E_CMD`;
      - both mocks as committed exit 0 with no FAIL line (R38);
    - additive: a kit's `SCAN_RULE_PACKS` shows after the default in `kit-info slots` (R7);
    - ADAPTER.md:
      - has `### Capability slots` and `### Repo config keys`, and rows for the two keys;
      - every `KS_REPO_KEYS` key has a row with its default;
      - every registered key's row names `(slot: <id>)` (R6(b));
    - `kit-info --help` names `kit-info slots` and still ends on the Exit line.
  - code (implementer):
    - `lib/slots/list.sh` (new);
    - `bin/kit-info`:
      - `cmd_slots` and its dispatch;
      - `health_slots`, called from `cmd_health`, loading `lib/slots*` tolerantly as it loads `lib/kit-*.sh` (a missing
        file is a `FAIL slots` line, not a crash);
      - two header lines before `# The adapter:`, and the `sed -n` range to match;
    - `ADAPTER.md`: the two sections, the two rows, `(slot: <id>)` on the registered rows;
    - `AGENTS.md`: the `kit-info` help range only.
- `deps` (must merge first): T2. Cross-spec: core-pipeline T1 starts after this.
- `risk`: medium-high. `kit-info health` gates Moab's preflight and Hawthorne's start. A FAIL that fires on a valid
  config would stop every later night, and the locked `tests/test-contract.sh:80,217` and `tests/test-kit-info.sh:171`
  expect clean mocks to exit 0. A missing tool or an unfilled slot is never a WARN or FAIL in health. core-pipeline T1
  and T2 edit ADAPTER.md and `bin/kit-info` right after, so keep this task's edits to new functions and new sections.

### T4: `agent-verify e2e` dispatches on the slot's state
- `goal`: replace `mode_e2e`'s body (`lib/verify/e2e.sh`) with design §4.3, read as D-3 A:
  - invalid FAILs before anything runs, naming the file and the key;
  - declined prints `e2e: none (<reason>)` and ends `PASS (nothing to check)`;
  - unfilled warns `e2e: no framework chosen`, then runs what it runs today (`E2E_CMD`, else the modules' `plan e2e`),
    with the generic test evidence;
  - filled starts the services, then runs `E2E_CMD`, else the modules' planned e2e steps, else the framework's `CMD`
    with the filter appended. The `TOOL` probe and its `INSTALL` hint come right before that `CMD`. Evidence is as
    R16.4 gives it, with R17's warning when there's nothing to run.
- `requirements`: R8, R16, R17, R18, R19, R20 (e2e), R31 (e2e), R36 (e2e's half)
- `size`: L (about 300 lines: `e2e.sh` about 90 changed, a test of about 210). Not split, for the reason in T1.
- `milestones`: none
- `verify`: `bash tests/test-slot-verify.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-slot-verify.sh` (new). Scratch repos come from `tests/mocks/web`, with the E2E
    lines pinned, and the core's `agent-verify` by path. A stub `mockwright` in `$WORK/bin` prints evidence, prints
    nothing, or exits 1, switched by a file. The cases:
    - invalid (`none` without a reason; `custom` without `E2E_CMD`): FAIL naming the file and the key, with the stub
      never run and no services started;
    - declined: the reason, and `PASS (nothing to check)`;
    - filled:
      - with evidence: PASS. Without it: FAIL under `REQUIRE_TESTS=1`, WARN under `0`;
      - nothing to run: WARN naming the globs;
      - tool missing: FAIL with the `INSTALL` text;
      - the filter is appended;
      - `E2E_CMD` replaces the framework's command, with no tool probe;
      - an `E2E_CMD` printing only `Tests: 3` passes under `playwright` (parity with the web kit);
      - `E2E_EVIDENCE_REGEX` replaces both patterns;
      - a module's planned e2e step under a filled framework is held to the generic evidence;
    - unfilled, with and without `E2E_CMD`: warns and passes;
    - environment and local sources: run and pass (the attention lines are T5's);
    - the workspace mock: from inside a repo, the workspace root's choice applies (R31). At the workspace root, still
      "run e2e from inside one repo";
    - the verify stamp is untouched in every case.
  - code (implementer):
    - `lib/verify/e2e.sh`. It sources `lib/slots.sh` and `lib/slots/e2e.sh` itself, once. `mode_e2e` stays the only
      function there that anything else calls (the locked R36 check in `tests/test-verify-modes.sh`);
    - `README.md`: the `lib/` layout line gains `slots.sh  slots/` (after core-pipeline T7's edit in S3a).
- `deps` (must merge first): T3, that is all of S3a. D-3's answer.
- `risk`: medium. Every locked e2e case must pass unchanged: `tests/test-verify-modes.sh:380-470` and
  `tests/test-verify-workspace-modes.sh:345-360` (D-3). `E2E_CMD` runs as today, through `bash -c`, from committed
  config. `e2e` never touches the stamp (core-verify R10).

### T5: Slot reporting in diff, full and paths
- `goal`: `lib/verify/slots.sh` (new). It sources `lib/slots.sh`, appends a hook to `AV_ATTENTION_HOOKS` that prints
  only in `full` (`needs attention:` then `  ! <line>`), adds the `slots valid` step to `full` when a slot is
  invalid, and prints the `paths` lines. In `diff.sh`, the `### Capability slots` block goes under Needs attention,
  after the hooks' lines, and its lines join the stdout summary. Only invalid lines count, and they raise the level to
  `RISK` (see "Settled").
- `requirements`: R4 (diff, full), R20 (full, diff), R21, R22, R23, R24, R25, R26, R31 (reporting); the campaign's DoD
  line on diff, and S3b's exit criterion 2
- `size`: L (about 260 lines: `slots.sh` about 55, `diff.sh` about 20, `modes.sh` and `paths.sh` 2 each, a test of
  about 180). Not split, for the reason in T1.
- `milestones`: none
- `verify`: `bash tests/test-slot-report.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-slot-report.sh` (new), on scratch repos from both mocks. The cases:
    - unfilled:
      - the report has `## Needs attention` and `### Capability slots`, with an e2e line starting exactly `e2e: no
        framework chosen` (the DoD line);
      - its first line, level and count equal the same repo's with `E2E_FRAMEWORK=mockwright` set;
      - `full` prints the `needs attention:` block before the summary, the summary still matches the default
        `VERIFY_PASS_REGEX`, and the stamp is written;
    - invalid: `full` FAILs at `slots valid`, naming the file and the key, and writes no stamp. `diff`'s level is
      `RISK`;
    - environment and local sources: R25's line in `diff` and in `full`;
    - declined, and filled from the repo or the kit: no slot line;
    - R26: `fast`'s output, with timings stripped, is identical across unfilled, invalid, declined, filled and the
      environment source, and `fast` passes when invalid;
    - `paths`: the slots block keeps its four lines first, then one line per registry slot;
    - the workspace mock: one e2e line for the workspace, not one per repo (R31).
  - code (implementer):
    - `lib/verify/slots.sh` (new);
    - `lib/verify/diff.sh`: the slot block, its summary lines and its count, nothing else;
    - `lib/verify/modes.sh`: one call in `mode_full`;
    - `lib/verify/paths.sh`: one call after the four `av_paths_slot` lines.
- `deps` (must merge first): T3. It shares no file with T4 and could run beside it; Hawthorne runs it after T4.
- `risk`: medium-high. `diff` and `full` feed every hand-off and the stamp. Locked tests pin:
  - the counts on web-mock kits (`tests/test-verify-diff.sh:207-236`, `:280`) and the seam's order (`:362-366`);
  - `full`'s step counts (`tests/test-verify-core.sh:207`, `:496`);
  - the first match in `paths`' block (`tests/test-verify-paths.sh:180-185`).

  On a valid config, `fast`, the summary line and the stamp must not change (R23, R26). The new file must not call
  any `e2e.sh` function other than `mode_e2e` (the locked R36 check).

### T6: The surface detector and `kit-info slots suggest e2e`
- `goal`: `lib/slots/surface.sh`. It reads the signals of design §6.1 from files only: the root and up to three levels
  below it, skipping `SCAN_EXCLUDES` (read by sourcing `lib/verify/scan.sh`, which defines only functions and arrays
  when sourced), `.git` and `.claude`. It never opens a `.env*` file and never follows a symlinked directory. It
  recommends as §6.2 says. `kit-info slots suggest e2e` prints `<framework> <confidence> <surfaces>`.
- `requirements`: R27, R29, R31 (the workspace root)
- `size`: L (about 290 lines: `surface.sh` about 110, `bin/kit-info` about 10, AGENTS.md 1, a fixture helper of
  about 80, a test of about 90). Not split, for the reason in T1.
- `milestones`: none
- `verify`: `bash tests/test-slot-suggest.sh && agent-verify fast`
- `owns`:
  - tests (test-writer):
    - `tests/slot-fixtures.sh` (new, sourced, not run by `tests/run.sh`). It builds synthetic repos under `$WORK`, one
      per row of design §6.1, plus web UI with a CLI, for the low-confidence rule:
      - web UI; HTTP API; web UI with an API; CLI; mobile; library; nothing;
      - existing hurl tests; existing tests in two frameworks;
      - web UI with a CLI.

      `.env` files are written by the helper at run time;
    - `tests/test-slot-suggest.sh` (new). The cases:
      - each fixture's line, for example `playwright medium web-ui,http-api` for web UI with an API, `none low
        library`, `custom low -`, and `low` for web UI with a CLI;
      - the two-framework fixture picks the one with more files, at `medium`;
      - a `.env` holding `react-dom` and a marker string in the library fixture changes nothing, and the marker never
        appears (R27);
      - a signal four levels down, or under `node_modules/`, isn't seen. An invalid `package.json` is no signal, not a
        crash;
      - at the workspace mock's root, the repos under `src/*` are read;
      - `kit-info slots suggest` without `e2e` exits 2.
  - code (implementer): `lib/slots/surface.sh` (new); `bin/kit-info` (the `slots suggest e2e` dispatch, one header
    line, the range); `AGENTS.md` (the range).
- `deps` (must merge first): T3.
- `risk`: low-medium. It reads the repo's files and sends nothing anywhere. A `.env*` read would be a privacy bug, so
  the test's marker guards it. It must stay bounded (three levels, the exclusions) on a large monorepo.

### T7: The onboarding brief, `kit-info slots brief e2e`
- `goal`: `lib/slots/brief.sh`. It holds design §6.3's text, filled in from the detector's signals with their files,
  the kit's default, the committed config file's name and, in a workspace, "one choice for every repo here". The
  options come in order: the recommendation, the alternative, `custom`, `none`. Also `kit-info slots brief e2e`.
- `requirements`: R28, R29 (the recommendation's text), R30 (the brief's side), R31
- `size`: M (about 190 lines: `brief.sh` about 80, `bin/kit-info` about 8, AGENTS.md 1, a test of about 100)
- `milestones`: none
- `verify`: `bash tests/test-slot-brief.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-slot-brief.sh` (new). It sources `tests/slot-fixtures.sh` (T6's, read only) and
    builds any further fixture in its own file. For every fixture:
    - the brief passes `kit-status decision add repo --file <brief> --by test` in a scratch kit root, and gets a D-id;
    - it is at most 260 words, and lists each detected signal with its file;
    - its options come in the order above, and its recommendation and confidence match `suggest`;
    - no `<…>` placeholder survives (`dec_lint`'s list);
    - the `.env` marker never appears.

    Also:
    - in the workspace mock, the brief says the choice covers every repo;
    - with `E2E_FRAMEWORK=playwright` appended to a `$WORK` copy of the web mock's adapter, a CLI fixture's brief says
      the kit's default differs from what was detected.
  - code (implementer): `lib/slots/brief.sh` (new); `bin/kit-info` (the `slots brief e2e` dispatch, one header line,
    the range); `AGENTS.md` (the range).
- `deps` (must merge first): T6.
- `risk`: low. It only prints text, and `dec_lint` is the gate. Any fixture or expected text that names an env file
  is written with the file tools (the shell guard scans command lines).

### T8: The pipeline templates take e2e from the slot
- `goal`: a test of core-pipeline's merged templates. It checks R32-R35 and D-13 as text, and the framework-word ban,
  per tasks.md T8.
- `requirements`: R32, R33, R34, R35, R4 and R30 (the onboard template's text); S3b's exit criterion 3
- `size`: M (about 130 lines, a test only)
- `milestones`: none
- `verify`: `bash tests/test-slot-templates.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-slot-templates.sh` (new). The cases:
    - `agents/planner.md`, `agents/test-writer.md`, `agents/verifier.md` and `skills/onboard/SKILL.md` render with
      `kit-info render` for both mock kits: exit 0, and no `{{` left;
    - each contains `kit-info slots e2e`. The planner also contains `e2e: no framework chosen` and `## Needs
      attention`. The onboard skill contains `kit-info slots suggest e2e`, `kit-info slots brief e2e` and `kit-status
      decision add repo`;
    - `grep -rwiE 'playwright|hurl|bats|maestro'` over `agents/ skills/ rules/` matches only lines that use
      `{{E2E_FRAMEWORK}}`;
    - with `E2E_FRAMEWORK=playwright` appended to a `$WORK` copy of the web mock's adapter, the onboard skill renders
      the kit-default line; without it, it doesn't.
  - code (implementer): none expected. If the test exposes a defect, fix it in the template that holds it (one of the
    four above, core-pipeline's files, merged in S3a), and say so in the hand-off.
- `deps` (must merge first): T3. Cross-spec: core-pipeline T4 (`agents/`) and T6 (`skills/onboard/`), merged in
  S3a. It needs neither T6 nor T7: it reads the templates' text and doesn't run the commands they name. So if the
  night runs short and T6 and T7 move to a new stage (tasks.md), T8, which checks S3b's exit criterion 3, can still
  run before them.
- `risk`: low for this repo's code. For the schedule it's medium: if core-pipeline's templates don't carry design §7's
  text, the fix lands in S3b, in another spec's files.

### T9: Slot layers for adapter-only keys and empty overrides (D-5), and one capped re-review of F1-F5
Added at the 2026-11-19 check-in (core-workflow D-30: A, capability-slots D-5: A); runs in S3c, stacked on S3b's
branch. The S3b review is `.agent/review/ship/core-workflow-s3b-capability-slots.md`, its repros are in the directory
next to it, and the verifier's F5 is in `.agent/evidence/ship/core-workflow-s3b-capability-slots.md`.
- `goal`:
  (a) D-5: A, F1. `ks_value` reads every layer only for the repo keys (`KS_REPO_KEYS`) and `E2E_FRAMEWORK`. Every
  other registry key (`VERIFY_STACKS`, `GUARD_*`, `FORMATTERS` and the rest: the keys consumers read only through
  `ka_val`) reads the kit, then the core, so `kit-info slots` and `diff` report what agent-verify and the guards use.
  Before coding, grep the consumers (`lib/verify/`, `lib/kit-rules.sh`, `lib/stacks/`) to confirm that list.
  (b) D-5: A, F2. In `ks__file_get`, an empty `KEY=` on the highest file that has the line wins, as `cfg_get` and
  `av_load_config` do, so an empty `E2E_CMD=` in the local file is what the slot reports.
  (c) ADAPTER.md's Layers sentence (Capability slots) and R2's note say (a) and (b).
  (d) The wrap-up re-reviews S3b's unreviewed fixes (ee4617b F3/F4, 5aead0d F5) and T9 with the Codex second opinion,
  once. A confirmed finding that is a bug is fixed in this task with a case in a new test; one that needs a decision is
  filed as a brief for after the campaign. The round's own fixes get no further re-review.
- `requirements`: R2, R3, R10, R38; the S3b review's F1-F5
- `size`: S (lib/slots.sh about 40 lines, two tests of about 80 each)
- `milestones`: none
- `verify`: `bash tests/test-slots-adapter-layers.sh && bash tests/test-slots-empty-override.sh && agent-verify fast`
- `owns`:
  - tests (test-writer): `tests/test-slots-adapter-layers.sh` (new, D-1): on both mocks, `VERIFY_STACKS` or a
    `GUARD_PROD_RULES` rule set in the environment or the repo config doesn't change `kit-info slots` or `diff`, while
    the same value in the kit's adapter does; `E2E_FRAMEWORK` and the repo keys still read every layer.
    `tests/test-slots-empty-override.sh` (new, D-1): an empty `E2E_CMD=` in the local file over a set one in the repo
    file reports the empty value, as `agent-verify e2e` runs it. The S3b repros `repro-adapter-key-layers.sh`,
    `repro-additive-repo-layer.sh` and `repro-empty-override.sh` exit 0. Every existing test passes unchanged.
  - code (implementer): `lib/slots.sh` (`ks_value`, `ks__file_get` only; D-5 grants this edit to S3a's frozen file),
    the Layers sentence in `ADAPTER.md`. Other files only for a confirmed re-review finding.
- `deps` (must merge first): T4-T8 and the S3b review fixes (on S3b's branch; S3c stacks on it).
- `risk`: medium. `lib/slots.sh` feeds `kit-info health`, `diff` and `full`; no hook reads it (R10, R38), so a guard
  can't change. Run every locked suite against the new tests before committing them (S3a lesson) and shellcheck on
  every touched file.

## Files more than one task edits

Within this spec, each of these is edited by one task at a time, in this order, and each later task adds to what the
earlier one left. The cross-spec order is in the table above.

| file | tasks, in order | what each adds |
|---|---|---|
| `bin/kit-info` | T3, T6, T7 | `slots`, health; `slots suggest e2e`; `slots brief e2e` (each with its header line and the range) |
| `AGENTS.md` | T3, T6, T7 | the `kit-info` help range |

Every other file has one owner in this spec. No task edits `lib/hawthorne/`, `lib/moab/`, `lib/status/`, `hooks/`,
`lib/kit-*.sh`, `lib/common.sh`, or any existing `tests/test-*.sh`, `tests/lib.sh`, `tests/run.sh` or
`tests/stub-claude.sh` (R38, D-1). Each task's test is its own new file.

## Estimate per stage

This is an estimate, not a measurement, and it rests on about a week of nights. It's fitted to the journal: S2a took
4h45m for 8 tasks and its wrap-up, and S2f's tasks took about 11 min for the test-writer and 10 min for the
implementer, with `agent-verify fast` at about 19 min (38 min alongside a review). That gives about 45 min for an L
task and 35 min for an M one. Each night has about 20 min of startup. A spec's wrap-up takes 1-1.5h: `full` about
20 min, a review with Codex 40-85 min, then the verifier.

| stage | this spec | with the rest of the night |
|---|---|---|
| S3a | T1-T3, about 2.3h | core-pipeline's seven tasks (unplanned here; at about 40 min each, about 4.7h) and its wrap-up put S3a at about 8h against a 6h night. S3a will probably checkpoint before core-pipeline's last tasks or its wrap-up, and the check-in splits what's left (campaign Risks) |
| S3b | T4-T8, about 3.5h | about 5.2h with startup and this spec's wrap-up |

## Task index

| id | size | deps | milestones | goal |
|---|---|---|---|---|
| T1 | L | - | - | Slot registry, ks_value resolution with source, generic ks_state and ks_attention; E2E_FRAMEWORK and E2E_FRAMEWORK_DIRS keys and D-5 fixtures |
| T2 | L | T1 | - | e2e state: framework-file parser, ks_state_e2e with E1-E7, the four core framework files, mock additions, R3/R36/R37 property |
| T3 | L | T2 | - | kit-info slots [id] [--json], health FAIL lines (D-1 A), ADAPTER.md slot sections, help range |
| T4 | L | T3 | - | agent-verify e2e dispatches on the slot state (invalid, declined, unfilled, filled; D-3); README lib line |
| T5 | L | T3 | - | Slot reporting: diff Capability slots block, full needs-attention block and slots valid step, paths slots lines |
| T6 | L | T3 | - | Surface detector and kit-info slots suggest e2e, with the shared fixture helper |
| T7 | M | T6 | - | The onboarding brief: kit-info slots brief e2e, accepted by kit-status decision add |
| T8 | M | T3 | - | Test: planner, test-writer, verifier and onboard templates take e2e from the slot (after core-pipeline T4, T6) |
| T9 | S | T4,T5,T6,T7,T8 | - | Slot layers for adapter-only keys and empty overrides (D-5), one capped re-review of S3b's F1-F5 (D-30) |

```mermaid
graph LR
  S2g["S2g merged (main)"] -.-> T1
  T1 --> T2
  T2 --> T3
  T3 -.-> CP1["core-pipeline T1-T7 (S3a)"]
  CP1 -.-> CP4["core-pipeline T4 agents/"]
  CP1 -.-> CP6["core-pipeline T6 skills/onboard/"]
  T3 --> T4
  T3 --> T5
  T3 --> T6
  T6 --> T7
  T3 --> T8
  CP4 -.-> T8
  CP6 -.-> T8
  subgraph S3a
    T1
    T2
    T3
    CP1
    CP4
    CP6
  end
  subgraph S3b
    T4
    T5
    T6
    T7
    T8
  end
```
