# Decisions — core-status-people

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-status-people`.

### D-1: Is C-19's decide floor (high or medium confidence, the brief's own recommendation, never the deferral, never a question for someone else) on for every kit, or opt-in?   [blocks: core-status-people T7, T8; release-0-5-0's CHANGELOG]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-29 by lead · **Decided:** 2026-11-29
**Answer (user):** A: on for every kit, named in CHANGELOG as a tightening. Chosen by the user at S4's check-in, 2026-11-29.
**Unblocked:** core-status-people T7, T8, release-0-5-0's CHANGELOG
**Why it matters now:** campaign.md says this is asked in this spec, before S5. T8's code and the 0.5.0 CHANGELOG line
depend on it.
**Context:**
- Today `hawthorne decide` enforces only reversibility and risk (`lib/hawthorne/run.sh:538-556`). The other four rules
  are skill text the model may skip (plan C-19, "the ledger lists it as a guard the core is weaker on").
- The plan's default is "on for all kits and called out", because it only narrows.
- The campaign's Definition of done names C-19's floor as the one stated exception to "behaves as 0.3.2".
- The locked test stub's in-rules decide passes the floor as written (`tests/stub-claude.sh:31-43`, 94-96).
**Options:**
  A. On for every kit, named in CHANGELOG as a tightening. Runs park a little more; nothing gets looser.
  B. On by default, with a kit opt-out key (`HAWTHORNE_DECIDE_FLOOR=off`). Adds a key that loosens a run rule, which
     the Delegation would have parked.
  C. Defer: opt-in (off by default). That is 0.4.0's behaviour, and the guard stays weaker.
**Recommendation:** A, because a run rule that only narrows shouldn't have an off switch. Confidence: high.
  What would change it: a kit whose briefs never carry a Confidence line.
  If it turns out wrong: B's key, one line and one case.
**Timeline impact:** none for any option.
