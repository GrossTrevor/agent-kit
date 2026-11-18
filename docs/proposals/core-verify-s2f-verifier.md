### D-a: When VENDORED_PATHS covers a whole workspace repo, should full say that semgrep and gitleaks skipped it?   [blocks: nothing]  [reversible: yes]
**Why it matters now:** Today the step prints `ok` and the summary says nothing, so a broad value can turn off scanning
for every repo without anyone noticing.
**Context:** lib/verify/scan.sh:243 and audit.sh:174 return 0 with only a log line, and scan.sh:251 adds a `.*` gitleaks allowlist.
D-10 C lets `src` match both forms. I probed it: `VENDORED_PATHS=src` gives `PASS (4 steps…)` with no warning, while an empty value FAILs. WEB-RULES asks hand-offs to name skipped scanners.
**Options:**
  A. Add a summary warning ("! semgrep and gitleaks skip <repo>: VENDORED_PATHS covers it whole"). Small change and a new test; nothing is ruled out.
  B. Leave it as it is. The only cost is visibility.
  C. Defer. The default is B until someone re-reviews.
**Recommendation:** A, because a scanner that skips silently is what this kit warns about everywhere else. Confidence: medium.
  What would change it: if no real workspace keeps repos under a directory someone would also name per repo. If it turns out wrong: one noisy line, removed in a single commit.
**Timeline impact:** A costs about one small task in the re-review round. B and C cost none.
