### D-2: Should enable say when core.hooksPath shadows an existing .git/hooks/pre-commit (K-7)?            [blocks: T9, T10]  [reversible: yes]
**Why it matters now:** with the default `ENABLE_PRECOMMIT=hookspath`, enable sets `core.hooksPath`, and an existing
`.git/hooks/pre-commit` then stops running without a word (0.6.0 known limit, `CHANGELOG.md:165-166`).
**Context:**
- The fix point is `tools/kit-enable.sh:257-258`. Enable already prints notes there (`notes+=`, `:260`).
- core-enable-personal R5 says hookspath is "as in 0.5.0". The locked `tests/test-enable-personal.sh:708` pins the
  workspace default report to 0.5.0's, and that case has such a hook.
- Patch: `docs/proposals/core-0-6-1-K-7-locked-edit.patch`, one line comparing the report without the note.
- A health WARN instead would break three or more locked assertions (`tests/test-kit-health-precommit.sh:994`,
  `:1015`, `:1017`).
**Options:**
  A. An enable note plus your one-line edit: enable names the hook, and nothing else changes.
  B. Leave it a known limit: no locked edit, and the hook keeps going quiet.
  C. A health WARN: it's seen on every health run, but needs a larger locked edit.
**Recommendation:** A. Confidence: medium.
  What would change it: wanting the warning after enable too (C).
  If it turns out wrong: a note is cheap to turn into a WARN in 0.6.2.
**Timeline impact:** none for A or B. C adds about an hour, plus your edit.
