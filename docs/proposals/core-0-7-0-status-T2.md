### D-1: May T2's three new keys be added to the two kit-info fixtures that tests/test-kit-info.sh reads?            [blocks: T2 verify (tests/test-kit-info.sh), every later task's agent-verify]  [reversible: yes]
**Why it matters now:** adding the three adapter keys makes two locked cases of `tests/test-kit-info.sh` fail ("every key has its documented default, and no key is missing or extra" and "every key the kit sets is read"), 172 of 174 pass. The plan freezes "the existing fixtures", so T2 can't make them pass alone.
**Context:** `tests/test-kit-info.sh:11-13` says "a new key is one added line in each" fixture (core-workflow D-5), so the test itself is not edited. The fixtures are `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`. plan.md Needs attention 4 says the campaign's "May decide" covers fixtures. The three lines needed in each, after `MIN_DISK_MB`, in KA_KEYS order, are `REPO_CONFIG_EDIT<tab>`, `REPO_DECISIONS_FILE<tab>` and `FORECAST_WORKDAYS<tab>` (empty values, since the demo adapter sets none of them). The change is additions only; no existing line changes. T2's implementation is otherwise complete (the new test passes 285 of 285).
**Options:**
  A. Add the three lines to each of the two fixtures, in a small follow-up commit by the lead (or T2's owns widened) — restores a green suite, additions only, no assertion loosened.
  B. Leave the fixtures alone — `tests/test-kit-info.sh` keeps failing two cases, so `agent-verify fast` fails for every task after T2.
  C. defer — the default is B, and the stage cannot verify.
**Recommendation:** A because the test's own header names this as the intended way to add a key. Confidence: high.
  What would change it: a ruling that "existing fixtures" are untouchable even for additions. If it turns out wrong: the added lines are removed in one commit, nothing else depends on them.
**Timeline impact:** A: none. B: blocks the stage's verify until decided.
