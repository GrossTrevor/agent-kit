# Decisions — roadmap-1-0

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide roadmap-1-0`.

### D-1: What is the kit's official name for 1.0?            [blocks: O-1, O-3, O-4, REL-1.0.0]  [reversible: costly]
**Status:** deferred-with-default · **Raised:** 2026-11-30 by lead · **Deferred:** 2026-11-30
**Deferred (user):** Deferred. Default: shortlist Slickrock, Millhopper and Canyonlands, and decide at O-1 after the class 9/42 trademark and package-name search; Slickrock if it clears. (Codex second opinion agreed: C, with Slickrock as the default and Millhopper as the fallback.)
**Unblocked:** O-1, O-3, O-4, REL-1.0.0
**Why it matters now:** nothing before 1.0 waits on it. But the rename (O-3) touches install paths, prefixes and
MIGRATION, and a trademark and package-name check takes days. Deciding by 0.9.0 keeps 1.0 on its date.
**Context:**
- The theme is trails: Hawthorne (overnight run), Moab (campaign), overstreet (attended runs, INBOX-2 7).
- INBOX.md 10's triage (lines 607-618) picked Slickrock, called Millhopper the safest, and listed Canyonlands.
  Switchback, Cairn and Trailhead were ruled out as taken or generic. Neither decision log records a name.
- Slickrock is Moab's best-known trail, so the name ties to the campaign mode.
**Options:**
  A. Slickrock: fits the theme and is memorable. It's a common outdoor brand word, so the trademark check is the risk.
  B. Millhopper: least likely to clash, but less evocative, and its tie to the theme needs explaining.
  C. Defer to O-1's check: shortlist A, B and Canyonlands and decide after the search. The default is A, if it clears.
**Recommendation:** C, then A. Confidence: medium.
  What would change it: a registered software mark or a taken package name for Slickrock.
  If it turns out wrong: O-1's search shows it before anything is published, so undoing it costs nothing.
**Timeline impact:** none before 1.0. A or B lets O-3 start at once; C adds about 2 days for the search.

### D-2: Do the trigger-bound items hold 1.0, or follow it as 1.x?            [blocks: v1.0.0]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-30 by lead · **Decided:** 2026-11-30
**Answer (user):** A. 1.x after 1.0: 1.0 ships when the 90 dated rows do, and each 1.x item (IA-4, IA-11.3, IB-3, IA-1.1) starts when its trigger fires.
**Unblocked:** v1.0.0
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
