### D-1: Which parts of check-tools.sh and enable-repo.sh move into the core in 0.3.0?   [blocks: core-install requirements, S4 sizing]  [reversible: yes]
**Why it matters now:** S4 is one 6-hour night. The named mechanics already make 15 small tasks, and each extra part adds a test-and-implementation pair.
**Context:**
- The ask names the core's mechanics: the settings merge (with the hooks), hash-skip, the rules block and kit-metrics. INBOX item 12 lists the same.
- check-tools.sh: about 40 of its 74 lines are a generic probe runner. The tool list is mostly web (:40), and the probes are in lib-common.sh:132-175, which core-hooks splits.
- enable-repo.sh: about 40 of its 208 lines are generic (:32, :37-41, :114-117, :200-208). The rest is web: the CI workflow (:123-198) and an earlier kit's migration (:44-89).
**Options:**
  A. Only the named mechanics. Both scripts stay in the kit, and MIGRATION.md says so.
  B. A, plus check-tools' runner as `kit-info tools [--install]`. That's 2 more tasks and about 250 more lines, and it depends on core-hooks' split.
  C. B, plus enable-repo's generic part as `tools/kit-enable.sh`. 2 more tasks.
  (Defer: the agent uses A.)
**Recommendation:** A, because S4 stays one night, and adopting 0.3.0 needs neither script. Confidence: medium. That the work kit has its own checks is a guess.
  What would change it: the work kit duplicating the gitleaks probe or the excludes. If it turns out wrong: a later release moves them, which is additive.
**Timeline impact:** A: none. B: S4 likely needs a second night. C: a second night, almost certainly.
