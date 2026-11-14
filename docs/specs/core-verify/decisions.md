# Decisions — core-verify

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-verify`.

### D-1: Does agent-verify parse a repo's verify config as KEY=value lines, as the hooks do, or source it as shell, as the web kit does?   [blocks: S2 T3-T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: parse. KEY=value lines with quotes and trailing comments, an optional `export `, the environment winning, and reserved names (PATH, LD_* and the rest of R7) refused; a line it can't parse is a warning naming it.
**Unblocked:** S2, T3-T4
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
