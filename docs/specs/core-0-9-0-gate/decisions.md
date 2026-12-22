# Decisions — core-0-9-0-gate

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-gate`.

### D-1: Should `kc_repos` return 0 whenever it finishes, so `kit_fingerprint` can treat a non-zero status as a failed repo list (B-159)?            [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-22 by spec · **Decided:** 2026-12-22
**Answer (user):** A: kc_repos ends with return 0, so a non-zero status means it was killed or crashed, and kit_fingerprint refuses on that status or on an empty list (R1, R2). The callers that fail on the old status stop failing on a harmless last glob miss.
**Unblocked:** T1
**Why it matters now:** B-159's exit criterion asks for no fingerprint when the repo list is empty or the call failed. Today `kc_repos`'s status means nothing, so the second half can't be detected unless its status is made to mean something.
**Context:**
- `kc_repos` (`lib/common.sh:405-421`) ends with its last glob test, so it returns 1 when the last directory a `WORKSPACE_REPOS` glob matches isn't a repo. Readers work around this with `|| true` (`lib/verify/ratchet.sh:132-134`, `lib/hawthorne/policy.sh:735`, `tests/test-enable-personal.sh:112`).
- Four callers fail on that status: `lib/tidy.sh:380` and `:443`, `lib/plan-pins.sh:87`, `lib/status/check.sh:30` and `lib/status/handoff.sh:33`. They break on such a workspace today (a guess from the code, not reproduced).
- No locked test asserts that `kc_repos` returns 1. `tests/test-kit-common.sh:94-96` checks only what it lists.
**Options:**
  A. `kc_repos` ends with `return 0`, so non-zero means it was killed or crashed. `kit_fingerprint` refuses on that status or on an empty list. The four callers above stop failing on a harmless last glob miss.
  B. Leave `kc_repos` as it is. `kit_fingerprint` refuses only on an empty list. A list cut short by a kill still gives a fingerprint over fewer repos.
  (C. defer: B, the narrower change.)
**Recommendation:** A because only A meets the exit criterion's "failed" case, and it fixes the callers' spurious failures. Confidence: medium.
  What would change it: a caller that relies on the status being 1 (none found in lib/, bin/ or tests/).
  If it turns out wrong: a caller that needed the 1 would show up in `tests/run.sh`. Undoing it means removing one line.
**Timeline impact:** none for either option.

### D-2: Under noglob, should `kc_repos` fail (status 1, as 0.8.3 does) rather than return 0 with an empty list?            [blocks: T1]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-22 by planner · **Decided:** 2026-12-22
**Answer (user):** A: kc_repos' glob branch returns 1 while noglob is set, because globs it can't expand are a failed list. Everywhere else D-1 A holds (0 whenever it finishes). No locked edit.
**Unblocked:** T1
**Why it matters now:** with R2 (D-1 A), `kc_repos` under noglob returns 0 and lists nothing, so `hawthorne fold` says "no repos to fold in" and the locked `tests/test-hawthorne-fold-review-r5.sh:278` (it wants "can't list the repos") goes red.
**Context:**
- A stand-in T1 on a scratch copy of `95c157e`: only :278 fails; HEAD passes 158 of 158 (the planner's runs).
- `cmd_fold`, `lib/hawthorne/run.sh:1330-1331`: `|| die "can't list the repos"`, then `[[ -n "$list" ]] || die "no repos to fold in"`.
- On HEAD under `set -f`, `kit_fingerprint` prints the hash of no input (B-159's hole); with T1 it prints nothing, under either option.
**Options:**
  A. `kc_repos`' glob branch returns 1 while noglob is set (unreadable globs are a failed list); D-1 A elsewhere. No locked edit; the scratch copy passes 158 of 158.
  B. R2 to the letter; the user widens :278's text to `"can't list the repos|no repos to fold in"` on the stage branch before prep (passes on HEAD and with T1).
**Recommendation:** A because it keeps D-1's meaning (non-zero is a failed list), needs no locked edit, and the fold's message stays true. Confidence: medium.
  What would change it: wanting R2's wording kept exactly. If it turns out wrong: a caller wanting an empty list under noglob shows up in `tests/run.sh`; undoing it is one line.
**Timeline impact:** none for either option.

### D-3: Should `agent-verify diff` escape control bytes in the report's "Changed files" list too (R12 as written), with one locked edit?            [blocks: T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-22 by planner · **Decided:** 2026-12-22
**Answer (user):** A: the change report's Changed files list escapes control bytes too (R12 as written). The user changes the second want element at tests/test-verify-diff-paths-0-8-2.sh:122 to the escaped tab on the S7 stage branch before prep; that file is red there until T3 merges, and the lead expects it.
**Unblocked:** T3
**Why it matters now:** R12 names change-report.md, but design.md and tasks.md list only the risk, vendored, removed and untested lines. Escaping the list turns the locked `tests/test-verify-diff-paths-0-8-2.sh:129` red, because it wants the raw tab in `migrations/ta<TAB>b.ts` (line 122). Not escaping it leaves B-146 open in that section.
**Context:**
- A scratch copy with stand-in T1-T3 that escapes the list fails exactly 2 assertions, both at :129. With :122's element changed to `'- migrations/ta\x09b.ts'` it passes, and HEAD then fails those 2 (the planner's runs).
- The terminal never prints that list (`diff_summary_lines`, `lib/verify/diff.sh:234`); only change-report.md holds it (`:229-230`).
**Options:**
  A. Escape it; the user makes the :122 edit on the stage branch before prep. That file is red there until T3 merges (2 assertions), and the lead expects that.
  B. Leave it raw: no locked edit. The release notes list it as a known limit, and B-146 stays open for that section.
**Recommendation:** A because R12 and B-146 both name the report, and the edit is one string. Confidence: medium.
  What would change it: preferring a night with no red file before T3. If it turns out wrong: the next check-in reverts one line of diff.sh and the edit.
**Timeline impact:** none for either option.
