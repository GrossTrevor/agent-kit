### D-4: R17 says a kit mode's script gets no guard key, but a locked test pins that it gets them all (R32). How should G-6's kit-mode part land?            [blocks: T10]  [reversible: yes]
**Why it matters now:** T10 can't pass `agent-verify fast` as specced: the kit-mode fix fails 8 locked cases.
**Context:**
- `tests/test-verify-config-guard-keys.sh:230-234` (both mocks) pins "a kit mode's script gets every key", the four guard keys loaded from repo config included.
- A scratch prototype of R17 passed T10's new test (113/113) and failed only those 8 locked cases (test-writer, 2026-12-01).
- R32 allows only G-12's locked edit; only the user edits a locked test, at a check-in. D-3 A already adds a second patch there.
**Options:**
  A. A third patch at U1's check-in: T17 also patches `:234` to expect the guard keys unset. T10 moves after T18 (its new test holds the kit-mode cases, so it can't merge in halves).
  B. Drop R17's kit-mode clause from 0.6.2: it stays a known limit, and T10's test loses its kit-mode cases.
  (C. defer: as B, and the kit-mode part moves to 0.7.0.)
**Recommendation:** A, because the check-in happens anyway and the leak through a nested `agent-verify` is the limit's worst part. Confidence: medium.
  What would change it: no check-in before the release. Then take B.
  If it turns out wrong: the patched case fails on T10's branch, costing one more check-in.
**Timeline impact:** A: T10 waits on U1, as T18 and T8 do, and T26 behind it. B and C: none.
