> Superseded by the reconcile session (2026-11-14): file `docs/specs/core-workflow/briefs/R1-guard-rules.md` instead. It
> carries the cross-spec facts this draft lacked. This file stays as the history.

### D-?: Which of the shell guard's rules are built into the core, and which move to the web kit's adapter?   [blocks: core-hooks T3, T6; core-install MIGRATION.md]  [reversible: yes]
**Why it matters now:** T3 writes the built-in lists, and MIGRATION.md has to say what the web kit adds. If a rule
moves to the adapter and the kit's sync leaves it out, that guard gets looser without anyone seeing it.
**Context:**
- The web kit's guard (`lib/hooks/guard-bash.sh:31-63`) has these rules:
  - eight hosting-provider rules: Vercel, Netlify, Railway, Firebase, Fly, Cloudflare, Heroku, Supabase;
  - publishing, and Prisma production migrations;
  - non-local databases, a list of five ORMs, and `.env` reads;
  - vitest/jest/playwright snapshot rewrites;
  - JS and Python protected-test globs (`lib-common.sh:205-211`).
- D-21 (decided): the core holds the "baseline production guards (kits only add to them)", the web kit holds the "web
  deploy CLIs", and JS/Python are opt-in stack modules (core-verify, S2).
- During runs, Hawthorne already forbids every deploy CLI (`lib/hawthorne/policy.sh:46`).
**Options:**
  A. The eight providers go to the web kit's `GUARD_PROD_RULES`. Everything else stays built in. This follows D-21,
     and MIGRATION.md lists the eight lines. A pattern for a tool a kit doesn't use never matches, so it costs nothing.
  B. Everything stays built in. It's the simplest and carries no migration risk, but it reads D-21 loosely.
  C. Also move the ORM list, the snapshot rule and the test globs into JS/Python stack modules. S1's hooks would then
     depend on S2, and a kit without those modules has no test protection.
  (Defer: T3 uses A.)
**Recommendation:** A, because it is D-21 as written and the parity test pins the eight rules. Confidence: medium.
  What would change it: the work kit wanting Vercel and the others blocked too (then B).
  If it turns out wrong: moving rules between the core list and the adapter is one task; T6's parity test shows any gap.
**Timeline impact:** none for any option. C would move T3 behind S2.
