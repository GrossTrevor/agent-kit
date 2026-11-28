### D-1: Which repo config keys should stop reaching the commands agent-verify runs (D-7 C's "config keys don't leak into the suite")?   [blocks: release-0-4-0 T1, T2; S3 prep]  [reversible: yes]
**Why it matters now:** T1's test and T2's fix are written to one answer, and S3 runs tonight. Stripping too much fails
locked tests that the run can't edit. Stripping too little leaves D-7's class of bug open.
**Context:**
- The loader exports every config key (`lib/verify/config.sh:80-84`). `run_in` is `bash -c` (`lib/verify/run.sh:75`).
  `cfg_get` takes an environment value over a repo's own file (`lib/common.sh:128`).
- Locked tests pin that a step sees config keys:
  - `tests/test-verify-core.sh` from line 276 (FAKE_IDS, IDENTIFIER_PATTERNS, VENDORED_PATHS, DIFF_CMD, E2E_CMD);
  - `tests/test-verify-scan.sh` from line 466 (DEMO_FB_CFG).
  No test pins PROTECTED_TESTS, BASE_BRANCH, SPECS_DIR or LOCAL_DB_HOSTS (grep of `tests/test-verify-*`, `test-slot*`).
- The hooks read those four through `cfg_get` (`lib/kit-common.sh:320`, `lib/common.sh:152,162`,
  `hooks/kit-guard-bash.sh:133`).
**Options:**
  A. The four guard keys stop reaching `run_in` commands, unless agent-verify's own environment had them. Module verbs
     keep everything. No locked edit. IDENTIFIER_PATTERNS and VENDORED_PATHS still leak (a known limit).
  B. Every key from a config file stops reaching steps. Needs two locked-test edits, and breaks any kit's plan command
     that reads a config key.
  C. Only PROTECTED_TESTS. The smallest change, but BASE_BRANCH and the others still leak into kits' suites.
**Recommendation:** A, because it closes the guard keys with no locked edit and keeps ADAPTER.md's module contract.
Confidence: medium.
  What would change it: a kit's suite tripping on IDENTIFIER_PATTERNS. If it turns out wrong: add the key to the list,
  one line and one case.
**Timeline impact:** A, C: none. B: about 20 min of user edits at the check-in.
