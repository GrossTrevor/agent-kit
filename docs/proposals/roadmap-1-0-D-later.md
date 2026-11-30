### D-2: Do the trigger-bound items hold 1.0, or follow it as 1.x?            [blocks: v1.0.0]  [reversible: yes]
**Why it matters now:** you asked for 1.0 "at the end of these items". Four of them wait on things outside the kit,
so if 1.0 includes them, its date isn't ours to set.
**Context:**
- IA-4 (Herdr desktop and mobile backend): waits for herdr-core to settle (INBOX.md 4).
- IA-11.3 (Kiro host adapter): waits for a work repo to try it on (INBOX.md 11c).
- IB-3 (a deferred Moab start): waits for a personal project's first campaign (INBOX-2 3).
- IA-1.1 (web D-17, the Stop hook blocking once per tree): deferred with default B, and optional.
- None changes the adapter contract 1.0 freezes; each only adds a backend, a host or a verb, which a 1.x minor can
  carry (requirements.md R2).
**Options:**
  A. 1.x after 1.0: 1.0 ships when the 90 dated rows do, and each 1.x item starts when its trigger fires.
  B. Hold 1.0 for all four: complete as the inbox lists it, but 1.0's date depends on herdr-core and a work repo.
  C. Defer: the plan keeps A until you say otherwise.
**Recommendation:** A. Confidence: high.
  What would change it: a trigger firing before 0.10.0; that item then moves into the next release (a re-plan).
  If it turns out wrong: the cost is one minor release after 1.0.
**Timeline impact:** A: none. B: 1.0 has no date until herdr-core and a work repo are ready.
