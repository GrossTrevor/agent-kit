> Filed (reconcile session, 2026-11-14): Q-A is core-workflow D-7 (closed as a duplicate of D-5), Q-B is D-8, Q-C
> is D-9, and Q-D is core-verify D-1. All are answered, and requirements.md uses those ids. Nothing here is still open.

# Questions from the core-verify spec, for the lead to file

Written from a linked worktree, where `kit-status decision add` refuses to write (CORE-RULES: the lead files them).
The first three touch other specs and go in the campaign log; the last touches only this spec. To file each one,
copy its block into `.agent/tmp/<name>.md` and run:

```bash
kit-status decision add core-workflow --file .agent/tmp/<name>.md --by claude   # Q-A, Q-B, Q-C
kit-status decision add core-verify --file .agent/tmp/<name>.md --by claude     # Q-D
```

Then replace Q-A to Q-D in requirements.md with the ids it assigns. Earliest-blocking first. Q-B, Q-C and Q-D can
safely take the default (the recommendation). Q-A can't: without an answer, every stage that adds a key ends red.

---

### D-?: How do new adapter keys pass `tests/test-kit-info.sh`, which checks the exact key list and is locked by D-1?   [blocks: S1, S2, S3, S4]  [reversible: yes]
**Why it matters now:** every stage adds keys (core-verify adds eight; user-steps proposes `ACTIONS_DIR`). The test fails on any extra key, and no stage may edit it, so each stage would end red.
**Context:**
- `tests/test-kit-info.sh:12-68` compares `kit-info --json` with a fixed list of every key and default: "no key is missing or extra".
- core-workflow D-1: `tests/test-*.sh` stay protected; new cases go in new files; mock kits take additions.
- Core AGENTS.md:28 asks for "a case in tests/test-kit-info.sh" per new key.
**Options:**
  A. Before S1, one reviewed edit: that assertion reads its rows from `tests/fixtures/adapter-keys.tsv` (unprotected), and stages append rows there. The same check, with its data moved. AGENTS.md:28 points at the fixture.
  B. Unprotect `tests/test-kit-info.sh` for the campaign. Stages may only append rows to its list; review rejects anything else.
  C. Keep it locked. Stages park their rows and you add them at each check-in. Each stage's exit criterion fails until then.
**Recommendation:** A, because the assertion stays locked and each added row shows in the morning diff. Confidence: medium.
  What would change it: not wanting any test edit before S1. Then B.
  If it turns out wrong: a fixture row that hides a missing key shows in review; revert it.
**Timeline impact:** A: about 15 minutes before S1. B: none. C: a red exit criterion every stage until its check-in.

---

### D-?: Does the core's agent-verify support multi-repo workspaces from S2, and where does the stamp live there?   [blocks: S1 (core-hooks' gate), S2 T20-T21]  [reversible: costly]
**Why it matters now:** the Stop gate (S1) and agent-verify (S2) must agree on the stamp's root, or every stop in a workspace is blocked, or none is.
**Context:**
- kit-status already reads a workspace's stamp at its root and fingerprints every repo (`lib/status/check.sh:150-153`, `lib/common.sh:110-123`).
- The web kit's driver knows one repo (its `lib/verify:52`); the workspace mock has its own verify command (`adapter.conf:16`).
- D-21 gives the work kit "its build-tool module", which suggests it runs the core's driver (a guess).
- `kc_find_root` would send a worktree inside a workspace to the workspace root, verifying the main repos instead.
**Options:**
  A. Yes: the root is the workspace root, modules and scanners run per repo, and one stamp there covers every repo. A linked worktree is verified alone, with its own stamp. The gate uses the same rule. About 240 lines more.
  B. Not in S2: in a workspace the driver fails with "workspace mode isn't supported yet". A later spec adds it.
  C. Defer: the agent would use A.
**Recommendation:** A, because the work kit is the campaign's second consumer and kit-status already defines the workspace stamp. Confidence: medium.
  What would change it: the work kit keeping its own verify command for now.
  If it turns out wrong: a gate blocking every workspace stop; the both-mocks tests should catch it.
**Timeline impact:** A: about an hour more in S2; T20–T23 may need another night. B: none now.

---

### D-?: Are stack modules child processes speaking a line protocol, or bash files the driver sources?   [blocks: S2 T5-T10; the work kit's module]  [reversible: costly]
**Why it matters now:** the work kit will write its build-tool module against this contract. Changing it after the release means rewriting every module.
**Context:**
- Core AGENTS.md: a kit's code runs only in a child bash (`ka_call`), so nothing it writes can replace a core function or change the core's state.
- The web kit's `js.sh` and `py.sh` are sourced and call the driver's `step` and `skipped` (`lib/vlib/js.sh:110-146`). A sourced module could redefine `write_stamp`, which clears the Stop gate.
**Options:**
  A. Child process: `<module> <verb>`; `plan` prints `step`, `need`, `note`, `warn` and `untested` lines that the driver checks, then runs (design.md). The driver keeps the runner, SKIP, evidence and stamp.
  B. Sourced, as today: a smaller port, but a kit's module runs inside the driver and can change anything, the stamp included.
  C. Hybrid: the core's modules sourced, kits' as child processes. Two contracts to keep in step.
**Recommendation:** A, because it keeps the core's rule for kit code, and moving a module between layers (D-21) becomes a file move. Confidence: medium-high.
  What would change it: a module that must interleave its own logic between steps. None in the sources does.
  If it turns out wrong: awkward modules. New line kinds can be added without breaking existing ones.
**Timeline impact:** A: about an hour more in S2 than B (an estimate from `js.sh`'s 146 lines). B and C: none.

---

### D-?: Does agent-verify parse a repo's verify config as KEY=value lines, as the hooks do, or source it as shell, as the web kit does?   [blocks: S2 T3-T4]  [reversible: yes]
**Why it matters now:** sourcing runs whatever a repo commits in its config, with the agent's rights, and can set `PATH`. Parsing breaks a config that uses shell (`$VAR`, commands).
**Context:**
- The web kit sources each config file (`lib/verify:56`). The hooks read them with a sed parse where the environment wins (`cfg_get`, `lib/common.sh:55-64`), so today the gate and verify can disagree on `BASE_BRANCH`.
- Both configs on this box are plain `KEY=value` lines (the web kit's and this repo's `.kit/verify.env`). Work repos' configs can't be seen from here.
**Options:**
  A. Parse: `KEY=value` with quotes and ` # comments`, an optional `export `, the environment winning, and reserved names (`PATH`, `LD_*` …) refused (R7). A line it can't parse is a warning naming it.
  B. Source, as today: no behaviour change. A repo can still run code, and a file still beats the environment.
**Recommendation:** A, because the gate and verify then read the same values, and config stays data. Confidence: medium.
  What would change it: a work repo whose config relies on shell expansion.
  If it turns out wrong: verify warns about that line on its first run, and MIGRATION.md says how to rewrite it.
**Timeline impact:** none either way.
