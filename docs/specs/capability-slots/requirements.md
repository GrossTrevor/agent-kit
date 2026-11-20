# capability-slots: requirements

**Decided:** D-1: A (2026-11-14, `decisions.md`). An invalid e2e config fails `agent-verify e2e` and `full`, and
`kit-info health` FAILs on it. core-workflow D-13: A (2026-11-14): R30 stands, and core-pipeline R15 follows it.

Stage S3 of the `core-workflow` campaign, built in the same night as core-pipeline. Read with `design.md` (the
contract, the slot list, the e2e slot end to end) and `tasks.md`. Decided elsewhere and not reopened here: D-18
(generic names), D-19 (`agent-verify` keeps its name), D-20 (an unset e2e slot shows under Needs attention and is not
a hard fail), D-21 (each default sits at the lowest layer that's right for every consumer), all in the web kit's repo
decision log. D-1 and D-2 are in the campaign log.

## Context

Some parts of the workflow can't be moved into the core as they are, because they depend on the stack: which e2e tool
runs, which formatter, which package graph, which scanner rules, which deploy CLIs to guard. Each of these becomes a
**capability slot**. A slot is a contract (what runs, and what output counts as evidence), plus a default where a
generic one exists, plus a required choice where none does. An unfilled slot is never skipped silently.

e2e is the first slot that gets the full treatment. Today the web kit's `mode_e2e` (`lib/vlib/modes.sh:41-57`, checked
2026-11-14) runs `E2E_CMD` or any `test:e2e` scripts. When there's nothing to run it prints a note ("no e2e") or a
warning, so a repo with no e2e tests passes quietly. The agent prompts also hardcode Playwright
(`claude/agents/web-test-writer.md:13`, `web-planner.md:28`).

**Who it's for**
- Kit authors (the web kit, the work kit, later kits). They fill slots in `kit/adapter.conf` and add stack modules.
- People onboarding a repo. They choose a framework once, guided by a decision brief.
- The pipeline's agents (planner, test-writer, verifier, onboard). They read the repo's choice when they run instead
  of assuming Playwright.

**Why now:** S1 (the guards) and S2 (the verify stack modules, formatter and graph) add stack-dependent keys before
this spec is built. They need one contract now, so S3 only has to register those keys, not rename them.

**Layers** (used throughout): `core` is a default shipped here. `kit` is a kit's `kit/adapter.conf`. `repo` is the
repo's committed config: the first `REPO_CONFIG` file, `.kit/verify.env` in the web kit. `local` is any later
`REPO_CONFIG` file, such as `.agent/verify.local.env`. `environment` is an environment variable of the key's name.

## Requirements

### The slot contract
- R1. THE core SHALL describe each capability slot by one entry in a registry (`lib/slots.sh`). An entry gives the
  slot's id, its kind (`run`, `list` or `tool`), whether it is required, whether it is additive, the keys that fill it,
  the owning spec, what runs and what counts as evidence.
- R2. WHEN a slot key is read for a repo, THE core SHALL take the first value found in this order: environment, local,
  repo, kit, core default. It SHALL record which of these the value came from, as the slot's *source*.
  Note (D-5: A, D-6: B, D-7: A): this order holds for the repo keys and `E2E_FRAMEWORK`. The adapter-only keys
  (`VERIFY_STACKS`, the `GUARD_*` keys and `PROTECTED_TEST_GLOBS`) read the kit, then the core default. The other list
  keys (`VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS`, `CLIENT_EXPOSED_PREFIXES`) keep reading every layer until a
  follow-up makes them adapter-only. An empty `KEY=` in the highest file that has the line wins, as `cfg_get` does, so
  an empty `E2E_FRAMEWORK=` leaves the slot unfilled. An additive key (`SCAN_RULE_PACKS`,
  `CLIENT_EXPOSED_PREFIXES`) is the exception: an empty line adds nothing.
- [PROPERTY] R3. For every combination of slot keys across every layer, a slot SHALL be in exactly one of four
  states: `filled` (with its source), `declined` (an explicit `none` with a reason), `unfilled` or `invalid`.
- R4. WHEN a required slot is `unfilled`, THE core SHALL list it under Needs attention in `agent-verify diff` and
  `full`, and `/onboard` SHALL file a decision brief for it. Being unfilled SHALL NOT, on its own, fail any verify
  mode (D-20).
- R5. WHEN an optional slot is `unfilled`, THE core SHALL show it in `kit-info slots` and `agent-verify paths`, and
  SHALL NOT list it under Needs attention.
- R6. A plain adapter key or repo-config key SHALL conform to the contract, with no slot code, when it meets all of
  these:
  - (a) it has a default, in `KA_KEYS` for an adapter key or in ADAPTER.md's repo-config section for a repo key;
  - (b) its ADAPTER.md row names the slot it fills;
  - (c) code reading it never takes an empty value as a pass, and either uses the default or says what wasn't done;
  - (d) a list that guards something is kind `a` (the kit adds to it).

  Registering such a key in S3 SHALL NOT rename it or change what it does.
- R7. IF a slot is additive (the production guards, client-exposed prefixes) THEN no higher layer SHALL remove or
  narrow what a lower layer set, and `kit-info slots` SHALL show the merged list.
- R8. WHERE a slot runs something, THE step SHALL count as done only when the output matches the slot's evidence
  pattern. IF a run prints no evidence THEN the step SHALL fail when `REQUIRE_TESTS=1` (the default), and warn when
  it's `0`. Missing evidence is never reported as a plain pass.
- R9. WHEN `kit-info slots [<id>] [--json]` runs inside a kit root, THE core SHALL print every slot (or the one
  named) with its state, value and source. For a slot that is `unfilled` or `invalid` it SHALL also print the exact
  config line that fixes it. It SHALL exit 1 when any slot is `invalid`, and 0 otherwise.
- [PROPERTY] R10. No hook SHALL source `lib/slots.sh` or `lib/slots/*`. Hooks SHALL read slot keys only through
  `ka_val`, so registering a slot changes no hook's decision and adds no subshell to any hook.

### The slot list
- R11. THE core SHALL register the slots in design.md's `## The slot list`, with the layer that fills each as D-21
  says: the core ships slot contracts, e2e unset, the baseline production guards, gitleaks, and JS and Python as
  opt-in stack modules. The web kit fills e2e with `playwright`, turns JS and Python on, and adds the web semgrep pack,
  the client-exposed prefixes and the web deploy CLIs. The work kit adds its build-tool module, its credential check
  and its own guard patterns.
- R12. IF a registry entry names a key that is neither in `KA_KEYS` nor in the documented repo-config keys THEN
  `tests/test-slots.sh` SHALL fail, so a key that is renamed in reconcile can't leave the registry stale.

### The e2e slot: config and validation
- R13. THE e2e slot SHALL be filled by `E2E_FRAMEWORK`, which is set in a repo's config or as a kit default in
  `adapter.conf`. Its allowed values are one of the known frameworks, `custom` or `none`. Its core default is unset.
  The repo-config keys `E2E_CMD`, `E2E_NONE_REASON` and `E2E_EVIDENCE_REGEX` complete it.
- R14. THE core SHALL ship four framework definitions as parsed (never sourced) files: `playwright`, `hurl`, `bats`
  and `maestro`. A kit SHALL be able to add frameworks, or replace one by name, through `E2E_FRAMEWORK_DIRS`. The
  names `custom` and `none` are reserved.
- R15. IF the repo's e2e config is any of these THEN the slot SHALL be `invalid`, with the message design.md gives
  for each (E1 to E7):
  - an unknown framework;
  - `none` without `E2E_NONE_REASON`;
  - `custom` without `E2E_CMD`;
  - `none` together with `E2E_CMD`;
  - an `E2E_EVIDENCE_REGEX` that doesn't compile;
  - a framework file that is malformed;
  - `custom` or `none` set as a kit default.
- R16. WHEN `agent-verify e2e` runs with the slot `filled`, THE core SHALL:
  1. start the dev services as today;
  2. check that the framework's tool is on PATH, failing with its install hint if it isn't;
  3. run `E2E_CMD` if set, else the steps the enabled stack modules plan for e2e (core-verify's `plan e2e`; the js
     module plans the `test:e2e` package script where a package has it), else the framework's command, with the
     filter argument appended;
  4. require evidence as R8 says. That is `E2E_EVIDENCE_REGEX` if it's set. Otherwise it is the framework's
     `EVIDENCE` when its own command ran, and the generic test evidence (`TEST_EVIDENCE_REGEX` or its default) when
     `E2E_CMD` or a module's planned e2e step ran. The last case matches today's web kit, so an existing `E2E_CMD` keeps passing.
- R17. WHEN the slot is `filled` but there's nothing to run (no `E2E_CMD`, no module plans an e2e step, and the
  framework's test-file globs match nothing), THE core SHALL warn "e2e: <framework> chosen but no e2e tests here (looked for
  <globs>)". This keeps the web kit's behaviour, a warning rather than a fail.
- R18. WHEN the slot is `declined`, `agent-verify e2e` SHALL print "e2e: none (<reason>)", run nothing, and end
  `PASS (nothing to check)`.
- R19. WHEN the slot is `unfilled`, `agent-verify e2e` SHALL warn "e2e: no framework chosen". It SHALL run `E2E_CMD`
  if that is set (requiring the generic test evidence), and otherwise run nothing. It SHALL NOT fail for this reason
  alone (D-20).
- R20. WHEN the slot is `invalid`, THE core SHALL:
  - fail `agent-verify e2e` before running anything;
  - fail `agent-verify full` (D-1, default A);
  - list it under Needs attention in `diff` and raise the report level to `RISK`;
  - make `kit-info slots` exit 1;
  - make `kit-info health` print a FAIL line (D-1, default A).

  Every message SHALL name the file and the key to fix.

### Reporting
- R21. WHEN `agent-verify diff` runs and any registered slot is `unfilled` (and required), `invalid`, or `filled`
  from the `environment` or `local` source, THE change report SHALL have a `### Capability slots` list under
  `## Needs attention`, with one line per slot. When e2e is unfilled, its line SHALL start with the exact text
  `e2e: no framework chosen`.
- R22. An `unfilled` or non-committed slot alone SHALL NOT change the change report's level or its first line
  (`# Change report: <LEVEL>`). Only `invalid` raises the level, to `RISK`.
- R23. WHEN `agent-verify full` runs, THE core SHALL print the same lines in a `needs attention:` block before the
  summary line. The summary line SHALL keep its form, so `VERIFY_PASS_REGEX` matches exactly as it did before, and
  the verify stamp SHALL be written as before, except when a slot is `invalid` (R20).
- R24. WHEN `agent-verify paths` runs, THE core SHALL list every slot's state, value and source.
- R25. WHEN a slot is filled from the `environment` or `local` source, its Needs attention line SHALL say so, for
  example: "e2e: E2E_FRAMEWORK=none comes from the environment, not .kit/verify.env". A choice made outside the
  committed config is never silent.
- R26. `agent-verify fast` SHALL NOT change: no slot lines, and no new failure.

### Onboarding
- R27. WHEN `kit-info slots suggest e2e` runs in a repo, THE core SHALL detect the project's surfaces from files only
  (manifests and test files, never a `.env`), using design.md's signals. It SHALL print one line:
  `<framework> <confidence> <surfaces>`.
- R28. WHEN `kit-info slots brief e2e` runs, THE core SHALL print a decision brief that `kit-status decision add`
  accepts. The brief SHALL:
  - be at most 260 words;
  - list each detected signal with its file in the Context;
  - offer the recommended framework, the surface table's alternative, `custom` and `none`;
  - recommend as R29 says.
- R29. THE recommendation SHALL follow this precedence: existing tests of exactly one framework (confidence high),
  then mobile → maestro, web UI → playwright, HTTP API → hurl, CLI → bats (confidence medium with one surface, low
  with several), then a library → `none` (low), then nothing detected → `custom` (low).
- R30. WHEN the e2e slot is filled only by a kit default and the suggestion agrees, `/onboard` SHALL write
  `E2E_FRAMEWORK=<it>` into the repo's config and say so in its hand-off, without asking. WHEN the slot is unfilled,
  or the suggestion disagrees, `/onboard` SHALL file the brief with `kit-status decision add repo`. Both specs
  agree on this (core-workflow D-13: A); core-pipeline's onboard template carries it (its R15).
- R31. In a multi-repo workspace, THE e2e slot SHALL be one choice at the workspace root, and the brief SHALL say so.

### Agent and skill templates
- R32. The planner, test-writer, verifier and onboard templates SHALL get their e2e wording from
  `kit-info slots e2e` at run time. They SHALL name no framework except through `{{E2E_FRAMEWORK}}`.
- R33. WHEN the planner plans a spec that changes a user journey, and e2e is unfilled, THE planner SHALL put
  "e2e: no framework chosen" first under plan.md's `## Needs attention` heading, naming the journeys and the repo's
  e2e decision (core-pipeline R11). Not under `## Open questions`, which stop `/ship` (D-20: never a hard fail). It SHALL plan no e2e task in
  a framework it picked itself.
- R34. THE test-writer SHALL write e2e tests only in the framework `kit-info slots e2e` reports, as its `tests:`
  line says. When the slot is `declined` or `unfilled`, it SHALL write none and say so in its final message.
- R35. THE verifier's evidence SHALL state the e2e slot's state: the framework and its result, `none` and its
  reason, or "e2e: no framework chosen" under Needs attention.

### Invariants
- [PROPERTY] R36. Never silent. For every e2e config (each value of `E2E_FRAMEWORK`, set or not, × `E2E_CMD` set or
  not × `E2E_NONE_REASON` set or not × each source), one of these holds:
  - the slot is `filled` from repo, kit or core;
  - it is `declined`;
  - `diff` has an e2e line under Needs attention, and `agent-verify e2e` prints a warning or fails.
- [PROPERTY] R37. Precedence. A kit default never overrides a repo choice, and a repo choice never overrides a local
  or environment value. When a local or environment value wins, R25 reports it.
- [PROPERTY] R38. No behaviour change outside the slots. Hawthorne's, Moab's, kit-status's and every hook's existing
  tests SHALL pass unchanged, with any e2e config that is valid.

## What changes, and what must not

**Changes, in this repo only:**
- `lib/slots.sh`, `lib/slots/e2e.sh`, `lib/slots/surface.sh` and `lib/slots/e2e/*.conf`, all new;
- two `KA_KEYS` lines in `lib/adapter.sh`;
- `bin/kit-info` (the `slots` subcommand, health lines, and the range of its help header);
- ADAPTER.md (a slot section, and the repo-config keys);
- core-verify's e2e mode and its report output (built in S2, edited here);
- additions to the mock kits;
- new test files `tests/test-slot*.sh`.

**Must not change:**
- `hooks/`, `lib/hawthorne/`, `lib/moab/`, `lib/status/`;
- any existing `tests/test-*.sh`, `tests/lib.sh` or `tests/run.sh` (D-1);
- existing mock-kit lines;
- `templates/morning-actions.txt`;
- anything in the web kit's repo.

## Out of scope
- More than one e2e framework per repo, or per package in a monorepo. A repo that needs two uses `custom` with an
  `E2E_CMD` that runs both. The same applies to per-repo choices inside a multi-repo workspace.
- Installing a framework's tool. `kit-info slots` prints the framework's install hint, and installing is the kit's
  `check-tools` or the user's job.
- Browser tooling (the Playwright MCP). It stays in the web kit's rules section and its `check-tools`, and has no
  core key this campaign. It is listed in the slot table only so the list is complete.
- Building the other slots' behaviour. S1 and S2 build those keys; S3 only registers them and reports their state.
- Slimming the web kit, and adopting the release in the work kit (D-22). Both happen after the campaign.
- A hard fail for an unset e2e slot (D-20 chose B).

## Milestones

None: the campaign's budget governs (specs brief), so the table has no rows.

| id | milestone | target |
|---|---|---|
