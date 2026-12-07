### D-1: Which sessions should `kit-info tidy` list, and where should it read them from?   [blocks: T3, T4]  [reversible: yes]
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
