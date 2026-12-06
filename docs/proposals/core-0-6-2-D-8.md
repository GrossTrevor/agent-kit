### D-8: R17 hides two repo-config keys from every step, but a second locked test reads those keys from a step to check the config parser. How should that land?            [blocks: T10]  [reversible: yes]

**Why it matters now:** T10 can't pass `agent-verify fast`. It fails 2 locked cases that D-4's patch doesn't cover, so it can't merge at U1 as D-4 planned.

**Context:**
- `tests/test-verify-core.sh:277-293` (r-cfg, R6/R8/D-1 of an earlier spec). `EXTRA_FAST_CMD` prints its environment. `:292` expects `IDENTIFIER_PATTERNS='quoted $HOME value'` to arrive whole, and `:293` expects `export VENDORED_PATHS="vendor/x # kept"` to keep the `#`. These are checks of the parser, read through a step.
- R17 (G-6) says a step's environment never holds a repo-config `VENDORED_PATHS` or `IDENTIFIER_PATTERNS`. T10 does that, and the two cases read `<unset>` (T10 implementer, 2026-12-01).
- D-4 A covered only `tests/test-verify-config-guard-keys.sh:230-234`.
- The plan verb still sees the parsed values, so the parser is unchanged.
**Options:**
  A. A fifth patch at U1's check-in: `docs/proposals/core-0-6-2-G-6-verify-core-locked-edit.patch`. It moves the two parsing probes onto `VALUE_ALLOW` and `VALUE_EXCLUDE`, which R17 leaves visible to steps, and asserts the hidden pair reads `<unset>`. Checked on scratch copies: 137/137 on T10's code, and on today's ship it fails only the 2 new R17 cases. T10 still merges after U1, as D-4 planned.
  B. Narrow R17: the two keys stay hidden from plan steps and the e2e step, but still reach `EXTRA_FAST_CMD`'s step. No locked edit, but G-6 stays half open for the commonest step.
  (C. defer: as B for 0.6.2, and the rest of G-6 moves to 0.7.0.)
**Recommendation:** A because the parser checks keep their meaning on other keys, and R17 holds for every step. Confidence: high.
  What would change it: the user wanting `test-verify-core.sh` kept byte-for-byte. Then B.
  If it turns out wrong: the patched case fails after U1, and it's caught by `agent-verify fast` before T10 merges. Undoing it means reverting the patch.
**Timeline impact:** none for A or B. T10 already waits on U1 under D-4.
