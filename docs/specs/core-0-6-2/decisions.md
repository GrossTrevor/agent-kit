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
**Status:** decided · **Raised:** 2026-12-01 by planner · **Decided:** 2026-12-01
**Answer (user):** A. A second locked edit at U1's check-in: T17 also writes a G-4 patch for tests/test-install-hooks.sh, and T8 lands after the check-in.
**Unblocked:** T8, T17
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

### D-4: R17 says a kit mode's script gets no guard key, but a locked test pins that it gets them all (R32). How should G-6's kit-mode part land?            [blocks: T10]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by test-writer · **Decided:** 2026-12-01
**Answer (user):** A. A third patch at U1's check-in: T17 patches tests/test-verify-config-guard-keys.sh:230-234 to expect the guard keys unset for a kit mode's script; T10 merges after U1.
**Unblocked:** T10
**Why it matters now:** T10 can't pass `agent-verify fast` as specced: the kit-mode fix fails 8 locked cases.
**Context:**
- `tests/test-verify-config-guard-keys.sh:230-234` (both mocks) pins "a kit mode's script gets every key", the four guard keys loaded from repo config included.
- A scratch prototype of R17 passed T10's new test (113/113) and failed only those 8 locked cases (test-writer, 2026-12-01).
- R32 allows only G-12's locked edit; only the user edits a locked test, at a check-in. D-3 A already adds a second patch there.
**Options:**
  A. A third patch at U1's check-in: T17 also patches `:234` to expect the guard keys unset. T10 moves after T18 (its new test holds the kit-mode cases, so it can't merge in halves).
  B. Drop R17's kit-mode clause from 0.6.2: it stays a known limit, and T10's test loses its kit-mode cases.
  (C. defer: as B, and the kit-mode part moves to 0.7.0.)
**Recommendation:** A, because the check-in happens anyway and the leak through a nested `agent-verify` is the limit's worst part. Confidence: medium.
  What would change it: no check-in before the release. Then take B.
  If it turns out wrong: the patched case fails on T10's branch, costing one more check-in.
**Timeline impact:** A: T10 waits on U1, as T18 and T8 do, and T26 behind it. B and C: none.

### D-5: In a workspace, is a plain `git commit` in a scratch repo that isn't one of kc_repos' (the hook's cwd in it, on a branch named like the base) refused?            [blocks: T2 (one test case per mock file)]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by test-writer · **Decided:** 2026-12-01
**Answer (user):** A. Refuse, as 0.6.0: the cwd's own repo always counts as one of the run's repos, in a workspace too.
**Unblocked:** T2 (one test case per mock file)
**Why it matters now:** T2's tests can't pin this verdict, because two parts of the spec give opposite answers. Guessing wrong either refuses an agent's harmless scratch commits or allows one the user meant to keep refused.
**Context:**
- R2 (requirements.md): the base check refuses a shape-S line "only when" its repo shares a common dir with one of the run's repos; in a workspace those are what `kc_repos` lists (also design §1(c)).
- requirements.md "Out of scope": such a commit is "still refused (the cwd's repo counts as the run's, as in 0.6.0)".
- On web both agree (refused): the cwd's main checkout is the scratch repo itself. In the workspace mock (`WORKSPACE_REPOS=src/*`), a repo at `<root>/.agent/tmp/scratch` or outside the root isn't in `kc_repos`. 0.6.1 refuses it.
- R9's property allows either answer (shape S, R2's other repo).
**Options:**
  A. Refuse, as 0.6.0: the cwd's own repo always counts as one of the run's repos. Safer; one extra rule.
  B. Allow, as R2 reads: only `kc_repos` count in a workspace. Fewer false refusals; differs from web.
  (C. defer: the tests leave the case unpinned and the implementer picks.)
**Recommendation:** A because it matches web and 0.6.0, and the spec's own Out of scope says so. Confidence: medium.
  What would change it: workspace agents routinely committing in scratch repos under the root.
  If it turns out wrong: a run parks a task on that refusal; one more rule to remove.
**Timeline impact:** none for A, B or C: one test case per file.

### D-6: R18 wants 99 for D2, D4 and D5, but locked tests pin their current answers (R32). How should G-7 land?            [blocks: T12]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-01 by test-writer · **Decided:** 2026-12-01
**Answer (user):** A. A locked edit at U1's check-in: T17 also writes a patch for the D2, D4 and D5 rows (tests/test-config-trusted-review-s2d.sh:258-263, -s2d-r1.sh:296-301), and a follow-up after U1 closes them; if one needs a parser, it stays a known limit named in ADAPTER.md, as R18 allows.
**Unblocked:** T12
**Why it matters now:** if T12 closes D2, D4 or D5, two locked files fail. T12 can't pass its own verify line as specced.
**Context:**
- `tests/test-config-trusted-review-s2d.sh:258-263` and `-s2d-r1.sh:296-301` require exactly 3, 127 and 0 for D2, D4 and D5. The S3, F4 and CX2 rows pin related CHANGELOG shapes the same way (s2d `:169,:297`; s2d-r1 `:205,:318-320,:356`).
- R32 and "Must not change" allow no locked edit besides G-12's. D-3 asks the same for G-4.
- `tests/test-config-trusted-review-0-6-2.sh` (T11's file) expects 99 for L1-L4, which no locked test pins. It pins the rows above to their current answer or 99.
**Options:**
  A. Add a locked edit at U1's check-in: T17 also writes a patch for these rows, and T12's D-shape fix moves after T18. Costs one more patch and another new test file.
  B. Narrow R18 so D2, D4, D5 and the pinned shapes stay known limits in ADAPTER.md, and T12 closes L1-L4 only.
  (C. defer: same as B for 0.6.2.)
**Recommendation:** A, because the check-in happens anyway and R18 names D2, D4 and D5. Confidence: medium.
  What would change it: no check-in before 2026-12-05, or a fix that needs a parser. Then take B.
  If it turns out wrong: the patched rows fail on T12's branch. That costs one more check-in, or falling back to B.
**Timeline impact:** A: T12's second half lands after the check-in, with T18. B and C: none.
