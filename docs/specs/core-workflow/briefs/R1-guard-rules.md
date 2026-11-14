### D-?: Which of the shell guard's rules are built into the core, and which move to the web kit's adapter?   [blocks: core-hooks T3, T6; core-install T18 MIGRATION.md]  [reversible: yes]
**Why it matters now:** core-hooks T3 writes the built-in lists, and MIGRATION.md must say what the web kit adds. A rule that moves to the adapter and is left out at sync makes that guard looser, unseen.
**Context:**
- The web kit's guard (`lib/hooks/guard-bash.sh:31-63`): eight hosting-provider rules; publishing; Prisma production migrations; non-local databases and ORMs; `.env` reads; snapshot rewrites.
- D-21 (decided): the core holds the "baseline production guards (kits only add to them)"; the web kit the "web deploy CLIs".
- In runs, Hawthorne already forbids every deploy CLI (`lib/hawthorne/policy.sh:46`). core-hooks is written for A.
**Options:**
  A. The eight providers go to the web kit's `GUARD_PROD_RULES`; the rest stays built in. MIGRATION.md lists the eight lines, and T6's parity test pins them.
  B. Everything stays built in. Simplest, no migration risk; reads D-21 loosely.
  C. Also move the ORMs, snapshot rule and test globs to the JS/Python modules. S1 then depends on S2, and a kit without those modules has no test protection.
**Recommendation:** A, because it is D-21 as written and the parity test catches a gap. Confidence: medium.
  What would change it: the work kit wanting those providers blocked too (then B). If it turns out wrong: moving rules between the core list and the adapter is one task.
**Timeline impact:** A and B: none. C: core-hooks T3 moves behind S2.
