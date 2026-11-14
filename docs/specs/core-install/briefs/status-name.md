### D-3: What is the status skill called, given that Claude Code has a built-in /status?   [blocks: core-pipeline templates, core-install MIGRATION.md, user-steps skills/status]  [reversible: costly]
**Why it matters now:** MIGRATION.md's renamed-commands table, and the templates core-pipeline writes, name this skill. D-18's `/status` can't be reached as a skill, because the built-in takes the name.
**Context:**
- D-18 (the web kit's repo decision log) chose `/status`, and named a clash with a built-in as "what would change it".
- ADAPTER.md has SKILL_STATUS default `status`, with "Claude Code has a built-in /status, so pick another". That default is in lib/adapter.sh KA_KEYS.
- Every kit overrides it today: the web kit as `web-status`, the mock kits as `mw-status` and `ws-status`.
- WEB-RULES' "How work flows" names the status skill, and core-pipeline turns that section into a core template.
**Options:**
  A. Make `/kit-status` the core default (SKILL_STATUS=kit-status). It's the same in every kit, and named after the CLI whose output it quotes. Kits drop their override.
  B. Keep `status` as the default, with every kit overriding it, as today. Names differ per kit, against D-18's aim.
  C. Another generic name, such as `/progress`.
  (Defer: B, and MIGRATION.md tells kits to keep their override.)
**Recommendation:** A, because it keeps one name in every kit and avoids the built-in. Confidence: medium.
  What would change it: preferring a shorter name. If it turns out wrong: change one key default and reinstall. The installer's prune removes the old skill file.
**Timeline impact:** none for any option.
