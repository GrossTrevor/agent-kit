### D-1: Which text should the shell guard's env-file rule stop reading (G-9)?            [blocks: T13, T14]  [reversible: yes]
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
