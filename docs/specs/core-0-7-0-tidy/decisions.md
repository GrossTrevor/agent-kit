# Decisions — core-0-7-0-tidy

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-7-0-tidy`.

### D-1: Which sessions should `kit-info tidy` list, and where should it read them from?   [blocks: T3, T4]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by spec · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: `kit-info tidy` lists the sessions `claude agents --json --all --cwd <root>` reports, with a 20 s timeout and "sessions: not checked: <why>" on any failure; it never reads Claude Code's own files.
**Unblocked:** T3, T4
**Why it matters now:** the campaign's S2 exit criterion says tidy lists stale sessions, and the source decides what the core depends on and what it may read.
**Context:**
- Claude Code documents `claude agents --json [--all] [--cwd <path>]` "for scripts": id, name, kind, state, startedAt, cwd (its `--help`).
- Each `~/.claude/jobs/<id>/state.json` holds a session credential (read 2026-12-07, keys only).
- The triage measured about 3.3 GB held by six lingering background sessions (INBOX-2, item 5).
- In the sandbox, Claude Code's daemon directory is unreadable, so the list may come back short (guess, from the sandbox config).
**Options:**
  A. `claude agents --json --all --cwd <root>`, 20 s timeout; "not checked: why" on any failure. Uses a documented interface, but the list may come back short.
  B. Hawthorne's own runs only (pid and alive files). No dependency on Claude Code, but it misses the sessions that hold the memory.
  C. Defer: tidy lists worktrees and branches only, and the exit criterion is re-planned at the check-in.
**Recommendation:** A because it is the supported route to the sessions that cost memory, and it never touches credential files. Confidence: high.
  What would change it: `claude agents --json` changing shape between versions.
  If it turns out wrong: sessions print "not checked"; worktrees and branches are unaffected.
**Timeline impact:** none for A or B; C changes S2's exit criteria.

### D-2: Where should the rule "stop what you started; don't poll what notifies you" go?   [blocks: T9, T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by spec · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: the rule goes in rules/CORE-RULES.md only, as a `## Background work` section; no agent prompt or skill changes. Checked before deciding: Claude Code's sub-agents docs (code.claude.com/docs/en/sub-agents.md, "What loads at startup") say non-fork subagents load the full CLAUDE.md hierarchy unless they set omitClaudeMd, and headless.md says `claude -p` loads CLAUDE.md unless run with --bare; no kit agent sets omitClaudeMd and Hawthorne doesn't pass --bare. Codex second opinion: A. Not covered by the docs: whether background sessions load CLAUDE.md.
**Unblocked:** T9, T10
**Why it matters now:** the agent prompts and skills are pinned sources, so putting the rule there needs a locked edit you'd make at Tuesday's check-in.
**Context:**
- `tests/fixtures/render-0.4.0.sha256` pins every `agents/*.md` and `skills/*/SKILL.md` on both mocks; `rules/CORE-RULES.md` isn't pinned.
- Campaign D-7 A: a stage's tasks that need a pinned or locked edit are either edited by you at the check-in or kept out of the night.
- Every agent loads CORE-RULES through the installed rules. Whether each subagent gets them is a guess, unchecked.
- Polling has mostly stopped since 2026-11-17 (INBOX-2, item 6), so this rule mainly keeps it that way.
**Options:**
  A. CORE-RULES.md only, a `## Background work` section. No locked edit, and it runs unattended.
  B. Also one line in the five agent prompts and in the ship and hawthorne skills. Covers subagents for sure, but needs 14 recomputed sums at the check-in, next to S2b's own sum edits.
  C. Defer: no rule in 0.7.0, only `kit-info tidy`.
**Recommendation:** A because it adds no locked edit to a stage on the budget's last spare night. Confidence: medium.
  What would change it: finding that subagents don't receive the installed rules.
  If it turns out wrong: polling returns in subagent transcripts; B becomes a backlog entry for v0.8.0's bounded sum edit.
**Timeline impact:** none for A or C; B adds about 20 minutes to Tuesday's check-in.

### D-3: What target dates should core-0-7-0-tidy's two milestones have?   [blocks: spec]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-07 by spec · **Decided:** 2026-12-07
**Answer (user):** A, by the user, 2026-12-07: M1 (spec approved and planned) 2026-12-08, M2 (merged to main) 2026-12-09, following campaign D-8 B.
**Unblocked:** spec
**Why it matters now:** the targets decide whether kit-status calls this spec on track or at risk, and I can't invent a date you didn't give.
**Context:**
- Campaign D-8 B, yours: S2 (this spec) runs Tuesday night 2026-12-08, and 0.7.0 lands 2026-12-12 at the earliest, the budget's last day, with no spare night (`docs/specs/core-0-7-0/campaign.md`, Goal).
- A stage needs an approved, planned spec before its prep (campaign Risks, row 3).
- The spec is about 11 tasks, all small or medium; S1c ran 8 tasks in one night.
**Options:**
  A. M1 (approved and planned) 2026-12-08; M2 (merged to main) 2026-12-09, the check-in after S2's night. kit-status flags at once if S2 slips.
  B. `none` for both: no at-risk lines, and the campaign alone tracks the dates.
  C. Defer: the spec keeps A's table until you edit it and run `kit-status sync`.
**Recommendation:** A because both dates follow from D-8 B, which you set. Confidence: high.
  What would change it: moving S2 to another night at Tuesday's check-in.
  If it turns out wrong: an at-risk line in kit-status; moving it is one table edit and a sync.
**Timeline impact:** none for any option; the dates only change what kit-status reports.
