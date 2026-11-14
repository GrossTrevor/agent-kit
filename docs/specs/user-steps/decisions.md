# Decisions — user-steps

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide user-steps`.

### D-1: What shape does a copy-ready step take in chat: a fenced block per step, or your dashed text inside one fence?   [blocks: user-steps requirements, core-pipeline templates]  [reversible: costly]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: fenced per step. A `---` line, a bold `**Step N — what it does** (expect: what you'll see)` line, a ```bash fence holding only the command, then `---`, with a blank line before each `---`.
**Unblocked:** core-pipeline, templates
**Why it matters now:** the rule is what core-pipeline's templates, the morning report and later item 14's Stop detection cite. Changing it after S3 means editing every template that uses it.
**Context:**
- The chat renders Markdown. A line of dashes right under a text line turns that line into a heading, so in your sample the command just above the closing dashes renders as a heading (INBOX.md item 13).
- A fenced block renders verbatim, and `/copy` can pick out one block.
- Six places ask for "the exact command" and none defines a format: CORE-RULES.md:66, hawthorne SKILL.md:19,80,152,162, status SKILL.md:16, moab SKILL.md:23 (re-checked today).
- The morning report already prints ```bash blocks, and a locked test runs its cleanup block as written (tests/test-contract.sh:195).
**Options:**
  A. Fenced: `---`, then `**Step N — what it does** (expect: what you'll see)`, then a ```bash fence holding only the command, then `---`. `/copy` and triple-click take just the command, and a regex can find the header (item 14). Each `---` needs a blank line above it, or the line above turns into a heading.
  B. Your literal dashed text inside one fence. It looks the way you sketched it, but `/copy` takes the description and dashes too. Pasting that runs `Step 1 - …` as a command: an error at best.
  C. Defer. The agent would use A.
**Recommendation:** A, because a copy must give exactly the command and nothing else. Confidence: high.
  What would change it: if you mostly read steps as raw text, without Markdown rendering. If it turns out wrong: you'll see it in the first hand-off. Before S3, a fix is one CORE-RULES section and the linter's pattern; after S3, it's every template too.
**Timeline impact:** none for either option.

### D-2: Where do action scripts go: `.agent/actions/` in each repo, or one shared directory outside the repos?   [blocks: user-steps requirements]  [reversible: yes]
**Status:** decided · **Raised:** 2026-11-14 by claude · **Decided:** 2026-11-14
**Answer (user):** A: `.agent/actions/<NN>-<slug>.sh` in the agent's own checkout, given by absolute path, with an `ACTIONS_DIR` adapter key defaulting to it. Agents that report to a lead list the commands, and the lead writes the script.
**Unblocked:** user-steps, requirements
**Why it matters now:** the rule names the path that every multi-command step points at, and overnight runs must be able to write there without a prompt.
**Context:**
- `.agent/` is git-excluded in kit repos (web kit enable-repo.sh:115, and this repo's .git/info/exclude). The core already keeps its state there (`.agent/tmp`, `.agent/status`; CORE-RULES.md:39).
- Outside the working directory, Claude Code prompts before the file tools write, and the shell sandbox denies writes (this session allows only the checkout and $TMPDIR). A Hawthorne run can't answer a prompt (hawthorne SKILL.md:71-82).
- The triage's fallback for background sessions, a directory under your kits folder, names a path on this box, which the core can't name (core AGENTS.md).
- The morning cleanup removes worktrees (report.sh `hw_cleanup_lines`), so a script left in a worktree can disappear.
**Options:**
  A. `.agent/actions/<NN>-<slug>.sh` in the agent's own checkout, given by absolute path. A new adapter key, `ACTIONS_DIR`, defaults to that directory. Agents that report to a lead don't write scripts: they list the commands, and the lead writes the script. No prompts, and work and personal repos never mix.
  B. One shared directory, e.g. `~/.local/state/<kit>/actions/<repo nickname>/`. That's one place to look, and it survives worktree removal. But every write prompts, it fails overnight, and work and personal steps share a directory.
  C. Defer. The agent would use A.
**Recommendation:** A, because it works unattended and keeps repos apart. Confidence: medium-high.
  What would change it: if you want one list of everything pending across repos; a later `kit-info` listing could give that on top of A. If it turns out wrong: you'd notice by hunting for scripts. Undoing it costs one key default and one rule line.
**Timeline impact:** none for either option.
