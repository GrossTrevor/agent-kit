### D-6: May T16 change skills/decide/SKILL.md and the render fixture's two sums together?            [blocks: T16 skill text, R21's last bullet]  [reversible: yes]
**Why it matters now:** R21 wants /decide's skill text to walk the named person's entries, but the skill's rendered bytes are pinned, so the change turns five locked tests red until the fixture's two sums change.
**Context:** `tests/fixtures/render-0.4.0.sha256:17` and `:31` hold the sums for `web/` and `workspace/skills/decide/SKILL.md`. Five locked tests read them: `test-kit-info-render-stack.sh`, `test-pipeline-isolation.sh`, `test-pipeline-places-review-r1.sh`, `test-pipeline-places-review-s4-r2.sh` and `test-pipeline-specs-untracked.sh`. `tests/test-pipeline-isolation.sh:12` says a later spec updates the fixture in the same commit. The fixture is not in T16's `owns`, and my edit of it was refused. The patch is `docs/proposals/T16-skill-decide.patch`. With it, the new sums are web 832e4894a36ebaa35a96c859e6fe663c6a096665a59fa5da504465a493e64953 and workspace 21dd0b3f9782573ce9f8b1979b7a9f0296dae046e3cd094f81e4d39ebd2bc2a1.
**Options:**
  A. Lead applies the patch and the two fixture lines in one commit on the ship branch — everything else in T16 is unchanged, five tests stay green, R21 is met.
  B. Drop the skill text from R21 — no fixture edit, but the `/decide` walk is not documented.
  C. defer — T16 merges without the skill text (the default I used).
**Recommendation:** A because the fixture's own header says this is the intended path. Confidence: high.
  What would change it: the user wanting the fixture kept as 0.4.0's text. If it turns out wrong: five tests go red at once, and reverting the two lines restores them.
**Timeline impact:** none for A or C; B none.
