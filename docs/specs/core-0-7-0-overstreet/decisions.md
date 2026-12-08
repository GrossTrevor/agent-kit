# Decisions — core-0-7-0-overstreet

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-7-0-overstreet`.

### D-1: Should `kit-info health` warn when a kit names one of its skills after a Claude Code built-in (`ship`, `ship-local`, `steward`)?   [blocks: T4, T5]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by spec · **Decided:** 2026-12-08
**Answer (user):** A: WARN per `SKILL_*` key whose value is on a fixed list of three (`ship`, `ship-local`, `steward`); never FAIL. One list in `bin/kit-info`, tasks T4 and T5.
**Unblocked:** T4, T5
**Why it matters now:** the new default fixes kits on the default, but a kit that overrides `SKILL_SHIP=ship` keeps the clash silently, and following kit-status then runs Claude Code's `/ship`, which pushes.
**Context:**
- Claude Code's docs, as the INBOX-2 triage (item 7) quotes them: a user skill named `ship`, `ship-local` or `steward` isn't loaded where `/ship` is available.
- MIGRATION.md's "Renamed commands" (0.3.0) told kits with a kit-prefixed name to delete their override; one that set `ship` itself keeps it.
- Health already WARNs on adapter problems without failing (`bin/kit-info:571-580`); neither mock uses a listed name, so no existing health output changes.
**Options:**
  A. WARN per `SKILL_*` key whose value is on a fixed list of three; never FAIL. One list in `bin/kit-info`, two tasks (T4, T5), no locked edit.
  B. No warning; MIGRATION.md and the release notes tell kits to delete the override. S2b is T1-T3 and T6 only.
  (C. defer — B now, the warning as a backlog entry for S3.)
**Recommendation:** A because the clash pushes code, health is where a kit looks after syncing, and it costs two small tasks. Confidence: medium.
  What would change it: wanting S2b to stay purely mechanical.
  If it turns out wrong: a stale list under-warns and never fails; removing the loop is one task.
**Timeline impact:** A: about an hour inside S2b's night; B, C: none.

### D-2: What target dates should core-0-7-0-overstreet's two milestones have?   [blocks: spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-08 by spec · **Decided:** 2026-12-08
**Answer (user):** A: M1 2026-12-09 and M2 2026-12-10, the campaign's nights.
**Unblocked:** spec
**Why it matters now:** kit-status forecasts against these, and the campaign's last day is 2026-12-12, so a slipped S2b moves S3 and S4.
**Context:**
- Campaign core-0-7-0 (campaign.md, Stages) runs S2b on Wednesday night 2026-12-09, after S2 and S2c merged (PR #32 is on main).
- M1 is the spec approved plus T1 landed at S2b's check-in; M2 is S2b merged into main, normally at the next morning's check-in.
- core-0-7-0-tidy used the same two-milestone shape (its D-3 A).
**Options:**
  A. M1 2026-12-09 and M2 2026-12-10, the campaign's nights.
  B. No dates: kit-status shows "no estimate", and the campaign's own forecast still applies.
  (C. defer — the draft's dates, A, stand until changed.)
**Recommendation:** A because they are the campaign's own dates, so kit-status and moab agree. Confidence: high.
  What would change it: running S2b tonight (2026-12-08), the spare night, which would move both a day earlier.
  If it turns out wrong: kit-status shows a late milestone; `kit-status sync` after editing the table fixes it.
**Timeline impact:** none for either option.
