# Decisions — repo

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide repo`.

### D-1: Should `moab prep` pass `--from` between specs in the same stage, so the script, not the lead, stacks them?   [blocks: nothing in core-workflow; after the campaign]  [reversible: yes]
**Status:** open · **Raised:** 2026-11-18 by moab-checkin
**Why it matters now:** three stages (S1, S2e, S3a) put two specs that share files in one night, and each time the run cut both ship branches from the base. The lead had to stack them by hand, from a journal note; if a lead misses it, the second spec's tasks park.
**Context:**
- `lib/moab/stage.sh:128-142` adds `--from` only when the whole stage stacks on an unmerged earlier stage.
- `hawthorne init` already takes `--from <slug>=<branch>`, and a branch that doesn't exist yet at init is fine: the lead cuts it at the spec's first task (`lib/hawthorne/run.sh:353`).
- Journal 2026-11-15T00:39 (S1), 2026-11-17T09:56 (S2e); core-workflow D-29 (S3a).
**Options:**
  A. A stage bullet `- Stack: <slug> on <slug>` in campaign.md; `moab prep` turns it into `--from <slug>=<the other spec's ship branch>`, and lint checks both slugs are covered.
  B. Infer it: when two covered specs' plans name each other's ids, stack the later one on the earlier.
  C. Defer: leads keep stacking from journal notes.
**Recommendation:** A, because it is explicit, lintable and small. Confidence: medium.
  What would change it: a plan format that already records cross-spec deps in a parseable way; then B. If it turns out wrong: one bullet and a few lines in stage.sh to remove.
**Timeline impact:** none for the campaign; about one task after it.
