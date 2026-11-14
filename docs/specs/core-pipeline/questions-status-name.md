> Filed as core-workflow D-4 and answered A (2026-11-14): the status skill is `/kit-status`. D-6 duplicated it. Nothing
> here is still open.

### D-?: What is the status skill called, given that Claude Code already has a built-in /status?   [blocks: core-pipeline T2, core-install MIGRATION.md]  [reversible: yes]
**Why it matters now:** D-18 names it `/status`, and core-install's migration note lists every renamed command. A skill that shares a built-in's name may never be reached (a guess: which one wins isn't documented here). If so, the user types `/status` and gets Claude Code's own screen instead.
**Context:**
- D-18 (web kit `docs/specs/decisions.md:257`) picked `/status`. Its "what would change it" is "name clashes with Claude Code built-ins".
- The core already defaults `SKILL_STATUS` to `status` (`lib/adapter.sh:33`), while ADAPTER.md's row says "Claude Code has a built-in `/status`, so pick another". The web kit sets `web-status` (its `lib/kit/adapter.conf`).
- The other D-18 names (`/spec`, `/ship`, `/verify`, `/onboard`) don't match any built-in in this session's command list. That was read today; later Claude Code versions could add one.
**Options:**
  A. `/kit-status`: the same word as the command whose output it explains. The core default becomes `kit-status`, and the web kit drops its `SKILL_STATUS` line when it slims. One name in every kit.
  B. `/progress`: short and unclaimed, but a new word, unrelated to the CLI.
  C. Keep kit-prefixed names (`/web-status`) as the one exception to D-18. No retraining, but the name differs per kit.
  D. `/status` anyway, accepting the clash.
**Recommendation:** A, because it can't clash with a built-in, matches the CLI you already type, and keeps D-18's single name across kits. Confidence: medium.
  What would change it: if you'd rather the skill and the CLI had different names, so it's clear which one you're running. Then B.
  If it turns out wrong: it's one adapter default plus a reinstall, and the migration note names the new command.
**Timeline impact:** none, for every option.
