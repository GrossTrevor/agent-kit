# core-hooks review: findings the lead couldn't decide (Hawthorne run 20261115T071754Z, S1b)

From web-reviewer on `ship/core-workflow-s1b-core-hooks` (review: `.agent/review/ship/core-workflow-s1b-core-hooks.md`,
repros beside it). The delegation rules park guard behaviour changes, so each is a brief for the core-hooks log.
Already filed: core-hooks D-2 (kit_changed_source swallows git errors; the reviewer confirmed it, repro
`repro-d2-changed-source.sh`). Fixed tonight: ADAPTER.md's policy-files prose (one ERE per line).

### D-<n>: Should the T9 action-script entry stop refusing reads like `ls -lc` and `wc -c` on ACTIONS_DIR?            [blocks: none; a follow-up task]  [reversible: yes]
**Why it matters now:** R31b says reading an action script stays allowed, but inside a run the guard refuses `ls -lc .agent/actions/` and `wc -c .agent/actions/01-x.sh` (exit 2). The shell guard allows both.
**Context:** `lib/hawthorne/policy.sh:61` starts with `HW_C`, whose `-[a-z]*c` alternative (line 9) treats any `-…c` flag as a shell's `-c`. Repro: `repro-guards.sh` section F3. It only over-blocks, and only in runs. Loosening a run's forbidden list is outside the lead's rules.
**Options:**
  A. A follow-up task uses `(bash|sh)[[:space:]]+-[a-z]*c` in that one entry, with allowed cases added to `tests/test-kit-actions-forbidden.sh` and the blocked cases kept.
  B. Leave it: a run that needs those reads parks.
**Recommendation:** A, because R31b asks for it and the blocked forms stay blocked. Confidence: medium.
  What would change it: a read form that turns out to be able to run the script. If it turns out wrong: test-contract cases catch it; cheap to undo.
**Timeline impact:** A: part of an S task. B: none.

### D-<n>: Should an unreadable deny-commands or allow-commands file refuse every command, as a malformed line does?            [blocks: none; a follow-up task]  [reversible: yes]
**Why it matters now:** With a deny-commands file at mode 000, `lib/kit-rules.sh:104` skips it with only a bash "Permission denied", and a command it lists passes (exit 0). `kit-info health` doesn't FAIL.
**Context:** Repro: `repro-guards.sh` section F2. The web kit does the same (`lib-common.sh:182`), and R36 doesn't cover it. AGENTS.md says a broken pattern refuses everything; ADAPTER.md says a line is never skipped.
**Options:**
  A. A follow-up task adds `[[ -r "$f" ]] || KR_BAD+=(…)` in `kr__policy`, plus a test on both mocks. It goes past web-kit parity, only towards refusing.
  B. Keep parity until the web kit fixes it.
**Recommendation:** A, because a deny list that fails open breaks the core's fail-closed rule. Confidence: high.
  What would change it: a parity test at core-install that pins this behaviour. If it turns out wrong: that test fails; small cost to undo.
**Timeline impact:** A: part of an S task. B: none.

### D-<n>: Should both guards refuse action scripts run from inside ACTIONS_DIR or behind a wrapper?            [blocks: none; a follow-up task]  [reversible: yes]
**Why it matters now:** Both guards pass `cd .agent/actions && bash 01-x.sh`, and `bash 01-x.sh` with the cwd inside the directory. The shell guard also passes `env|exec|nohup|timeout 5 <file>` (the run guard blocks those).
**Context:** core-workflow D-3 lists bash, sh, source, `.` and the path itself; design.md:258-268 pins the regex; R31a says "matched relative to the cwd". Both guards read command text only (policy.sh:4-5 calls them a tripwire). Repro: `repro-guards.sh`, "dropped-candidate probes".
**Options:**
  A. A follow-up task covers the cwd and `cd` forms and adds the wrapper forms to the shell guard. About 20 lines plus tests; some risk of false positives.
  B. Accept it as a tripwire limit and say so in ADAPTER.md.
  C. Defer: B in effect.
**Recommendation:** A for the cwd and wrapper forms, B for deeper indirection. Confidence: medium.
  What would change it: false positives on reads from inside the directory. If it turns out wrong: a blocked read shows at once; cheap to undo.
**Timeline impact:** A: one S task. B, C: none.

### D-<n>: Should the shell guard go past web-kit parity (R3) to close two known bypasses?            [blocks: none; core-install MIGRATION.md]  [reversible: yes]
**Why it matters now:** `psql <non-local URL>; psql <local URL>` and `cp .env.example .env && cat <real env file>` both pass (exit 0). The web kit does the same (`guard-bash.sh:53`, `:90-91`), and R3 requires matching it.
**Context:** Codex review P1s; repro in `repro-guards.sh` section "Codex P1s". The spec's self-critique allows only the tightenings it lists.
**Options:**
  A. A follow-up task checks every URL on a line and strips only the copy's own operands before the env-file check; R3 gets an explicit exception list. About 15 lines plus tests.
  B. Keep parity: fix the web kit first, then port it.
  C. Defer: parity and the bypasses stay.
**Recommendation:** A, because both fail open and a kit may only add to what is blocked. Confidence: medium.
  What would change it: a core-install parity test pinning these answers. If it turns out wrong: that test fails; small cost to undo.
**Timeline impact:** A: one S task. B: a web-kit night first. C: none.
