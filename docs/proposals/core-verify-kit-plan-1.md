### D-1: R6 has `agent-verify --help` list the kit's modes, which fails two locked help tests in every kit that sets `VERIFY_KIT_MODES`. How should --help show them?            [blocks: core-verify-kit T4 (its --help part)]  [reversible: yes]
**Why it matters now:** T4 writes the listing. Built as R6 says, it passes here but fails the work kit's own run of the core's tests once that kit sets the key, and that kit is the reason C-2 exists.
**Context:**
- `tests/lib.sh:10` unsets `KIT_ADAPTER`, so in a kit's vendored `core/` the adapter is `core/../kit/adapter.conf` (`lib/adapter.sh:7-8`): the kit's own.
- `tests/test-verify-docs.sh:24-28` and `tests/test-release-files.sh:117-121` (locked) want `--help` to be exactly `sed -n 3,20p`, stderr included (`tests/lib.sh:16`).
- `tests/test-verify-core.sh:151-154` (locked) does the same on a copy of the web mock, so the web mock can't carry the key under R6 either. The plan puts it in the workspace mock.
**Options:**
  A. List kit modes only when stdout is a terminal (`-t 1`). Captured output stays the header. No locked edit. An agent doesn't see kit modes in `--help`, but `kit-info get VERIFY_KIT_MODES` shows them. About 3 lines.
  B. Drop the listing. `--help` stays the header, and `kit-info health` prints a PASS line for each mode, with its flags. This amends R6.
  C. Keep R6 as written. At the check-in, the user points `KIT_ADAPTER` at an empty adapter in those two tests' help cases.
  (D. defer: the plan is written to A.)
**Recommendation:** A, because the user still sees the modes in their own shell and no locked test changes. Confidence: medium.
  What would change it: if agents need kit modes in `--help`, choose C. If it turns out wrong: a kit's core run fails only those two tests. Undoing it is a one-line revert.
**Timeline impact:** A, B: none. C: about 15 min at the check-in, before S3.
