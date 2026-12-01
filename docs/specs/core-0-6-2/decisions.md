# Decisions — core-0-6-2

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-6-2`.

### D-1: Which text should the shell guard's env-file rule stop reading (G-9)?            [blocks: T13, T14]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by lead · **Decided:** 2026-12-01
**Answer (user):** A. Quoted cat/tee heredocs: skip a heredoc's body only when its delimiter is quoted and its start line is just `cat` or `tee` writing one file that isn't an env file. Commit messages and echo text naming the file stay refused, and every other line reads as today.
**Unblocked:** T13, T14
**Why it matters now:** G-9 narrows a guard, which is your call (roadmap plan.md, Needs attention 4). A rule read too narrowly lets an agent read secrets.
**Context:**
- The rule matches `.env` and `*.env` anywhere on the command line, heredoc bodies included (`hooks/kit-guard-bash.sh:207-240`).
- Probed on 0.6.1 (web mock), refused: a `cat > brief.md <<'EOF'` body saying "Never read .env files"; `git commit -m '… .env …'`; `echo 'add .env to .gitignore' >> TODO.md`. Allowed already: `.env.example` reads and appends.
- Must stay refused: `bash <<'EOF'` or `cat <<'EOF' | sh` whose body reads `.env`, and any redirect into an env file.
- INBOX-2.md:159-162: the rule caused 40 of 76 guard blocks.
**Options:**
  A. Skip a heredoc's body only when its delimiter is quoted and its start line is exactly `cat` or `tee` writing to a named file, with no pipe, separator or other command. Every other line reads as today.
  B. A, plus the quoted text of a simple `git commit -m` or `echo` whose redirect target isn't an env file. Fewer false refusals; a wider narrowing to review.
  (C. defer — the rule stays; agents keep writing such text with the file tools.)
**Recommendation:** A because it removes the commonest block (briefs and docs written by heredoc) and its shape is small enough to enumerate in tests. Confidence: medium.
  What would change it: the gate logs showing most of the 40 blocks were commit messages, not heredocs.
  If it turns out wrong: the G-9 review round finds it; reverting is one function.
**Timeline impact:** A: none (G-9 is planned). B: about half a task more, plus review. C: G-9 leaves 0.6.2.

### D-2: How should 0.6.2 redo the run guard's two narrowings (K-3), after 0.6.1's four failed rounds?            [blocks: T1, T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by lead · **Decided:** 2026-12-01
**Answer (user):** A. One exact shape: only a plain `git [-C <path>] commit …` (optionally after one plain `cd <path> &&`) is read word by word, with quotes removed, for the hook-skip and amend options, and its base check looks only at the run's repos. Every other line keeps 0.6.0's raw-line rules plus additive tightening.
**Unblocked:** T1, T2
**Why it matters now:** K-3 narrows the run guard. In 0.6.1 every fix round opened a hole that 0.6.0 refused, so the shape decides whether a fifth attempt can converge.
**Context:**
- core-0-6-1 D-5 and D-6: the holes came from deciding on a rewritten line (quoted text blanked by `hw_mask`, one directory chosen) and from a cap that allowed past 65 repeats.
- `hw_simple_command` (`lib/hawthorne/policy.sh:178-194`) already accepts only one plain command: no `$`, backtick, backslash, redirect or separator outside quotes.
- The repros survive as the four test files removed in 87e9762 (`git show 87e9762^:tests/test-hawthorne-guard-review-r3.sh` holds round 3's regression corpus). The review files themselves aren't on disk.
**Options:**
  A. A recognizer for one shape: a simple command starting with an unquoted `git`, at most `-C <path>`, then `commit` (also after one plain `cd <path> &&`). For it alone, read the words with quotes removed for the hook-skip and amend options, and compare the base only in the run's repos. Every other line keeps 0.6.0's raw-line rules, plus additive tightening.
  B. Tightening only: close 0.6.0's listed gaps and drop both narrowings. The two false refusals stay.
  (C. defer — K-3 moves to 0.7.0; the guard stays 0.6.0's.)
**Recommendation:** A because nothing inside quotes runs in that shape, so the narrowing can't reach text the shell executes. Confidence: medium.
  What would change it: round 1's review finding an A-shaped line that 0.6.0 refuses and A allows, other than the two intended cases. Then take B for this release.
  If it turns out wrong: the corpus test or the review shows it; removing the recognizer leaves B.
**Timeline impact:** A: none beyond K-3's planned +1 review. B: half a task less. C: 0.6.2 drops K-3.

### D-3: R16 has the installer write `onFailure` on the guards' settings entries, but a locked test pins them without it (R32). How should G-4 land?            [blocks: T8, T17]  [reversible: yes]
**Status:** open · **Raised:** 2026-12-01 by planner
**Why it matters now:** T8 can't pass `agent-verify fast` as specced. The plan needs to know whether T8 waits for a locked edit or leaves 0.6.2.
**Context:**
- `tests/test-install-hooks.sh:142-146` pins both guard groups as exactly `{type, command}`. `:165-167` allows only `command`, `timeout` and `type`, and `:180`'s model copies only those (read on `0f37f77`).
- R32 allows only G-12's locked edit. Only the user edits a locked test, at a check-in (AGENTS.md).
- U1 (T17's G-12 patch) already needs a check-in, and T18 waits on it.
**Options:**
  A. A second locked edit at U1's check-in: T17 also writes a G-4 patch, and T8 moves after T18. Costs one more patch.
  B. Ship the registry field and the docs only, with no installer write and no health WARN. The guards still fail open.
  (C. defer: G-4 moves to 0.7.0, and the plan drops T8.)
**Recommendation:** A, because the check-in happens anyway, and making the guards block on failure is the point of G-4. Confidence: medium.
  What would change it: no check-in before 2026-12-05. Then take C.
  If it turns out wrong: the patched test fails on T8's branch, which costs one more check-in or dropping T8.
**Timeline impact:** A: T8 lands after the check-in, with T18, which M2 already waits on. B: none. C: none for 0.6.2, and 0.7.0 gains a task.
