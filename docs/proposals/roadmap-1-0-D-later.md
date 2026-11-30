### D-2: Do the trigger-bound items hold 1.0, or follow it as 1.x?            [blocks: v1.0.0's scope]  [reversible: yes]
**Why it matters now:** you asked for 1.0 "at the end of these items". Four items wait on things outside the kit,
so if 1.0 includes them, its date isn't ours to set.
**Context:**
- IA-4 (Herdr desktop and mobile backend) waits until herdr-core settles (INBOX.md 4's triage, "later").
- IA-11.3 (Kiro host adapter) waits for a work repo to try it on (INBOX.md 11c).
- IB-3 (a deferred Moab start) waits for a personal project's first campaign (INBOX-2 3: "defer").
- IA-1.1 (web D-17, the Stop hook blocking once per tree) was deferred with default B, and is optional.
- None changes the adapter contract 1.0 freezes. Each one only adds a backend, a host or a verb, which a 1.x minor can
  carry (requirements.md R2).
**Options:**
  A. 1.x after 1.0: 1.0 ships when the 90 dated rows do. Each 1.x item starts when its trigger fires.
  B. Hold 1.0 for all four: 1.0 is complete as the inbox lists it, but its date depends on herdr-core and a work repo.
  C. Defer: the plan keeps A until you say otherwise.
**Recommendation:** A, because the triggers are outside our control and none touches the frozen contract. Confidence:
  high. What would change it: a trigger firing before 0.10.0. That item then moves into the next release (a re-plan,
  not a new decision). If it turns out wrong, the cost is one minor release after 1.0.
**Timeline impact:** A: none. B: 1.0 has no date until herdr-core and a work repo are ready.
