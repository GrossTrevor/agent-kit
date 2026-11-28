### D-2: When does the local workaround EXTRA_FAST_CMD="env -u PROTECTED_TESTS tests/run.sh" come out of .kit/verify.env: at S3's check-in, or after S3 merges?   [blocks: S3 preflight]  [reversible: yes]
**Why it matters now:** S3's preflight runs `agent-verify fast` with whatever `.kit/verify.env` says, so the choice has
to be made at the check-in, before `moab preflight`.
**Context:**
- The `agent-verify` on PATH is the web kit's vendored 0.3.2 (`~/.local/bin/agent-verify` →
  `~/.local/share/web-agent-kit/core`, VERSION 0.3.2), and it stays there until the campaign closes (Scope limits).
  So release-0-4-0 T2's driver fix doesn't change what verifies this repo during the campaign. The `tests/lib.sh` line
  (release-0-4-0 R1, D-7 C) does.
- Measured 2026-11-26 (journal): with PROTECTED_TESTS removed, 128 of 128 files passed in 241 s. S1 and S2 added files
  since then, so whether it still holds is a guess until it's run.
**Options:**
  A. At S3's check-in: make R1, set `EXTRA_FAST_CMD=tests/run.sh`, run `agent-verify fast` once, then preflight. S3's
     night is the proof. Cost: one fast run, about 5 min.
  B. After S3 merges. S3 runs on the workaround, and the check-in after S3 removes it. Proven a night later.
  C. Defer to the campaign's close. The workaround stays until then.
**Recommendation:** A, because R1 is the whole fix for this repo, and a failure shows at the keyboard, where putting
the line back takes a minute. Confidence: medium.
  What would change it: the fast run failing on a key other than PROTECTED_TESTS. If it turns out wrong: restore the
  workaround line and file what failed.
**Timeline impact:** A: about 5 min at the check-in. B, C: none.
