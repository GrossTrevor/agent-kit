# Decisions — core-0-9-0-metrics

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-metrics`.

### D-1: Where does the run estimate (IB-10) live: `kit-status estimate <slug>` or `kit-metrics estimate <slug>`?            [blocks: T3]  [reversible: costly]
**Status:** decided · **Raised:** 2026-12-21 by spec · **Decided:** 2026-12-21
**Answer (user):** A: kit-status estimate <slug>, beside the forecast.
**Unblocked:** T3
**Why it matters now:** T3's files, help text and tests follow from it. Once released, moving a verb is a MIGRATION.md rename.
**Context:**
- INBOX-2 10's approach names `kit-status estimate`, next to the date forecast (`lib/status/view.jq`), which already reads plan.md's sizes.
- The history readers (T1) are shared either way (design.md, `lib/metrics/history.sh`).
- `kit-status <word>` falls through to a spec's detail (`bin/kit-status`, `*) cmd_detail`), so `estimate` would shadow a spec slugged `estimate` (none exists).
- `kit-metrics` today only logs and shows shipped specs (`bin/kit-metrics`).
**Options:**
  A. `kit-status estimate <slug>`: plan-aware, beside the forecast, and the skills that quote kit-status can quote it. Costs the slug shadow.
  B. `kit-metrics estimate <slug>`: all cost numbers in one command; kit-metrics would then read plan.md and decision logs too.
  C. Defer: T3 can't start; the night does T1 and T2 only.
**Recommendation:** A, because the estimate is about a spec's plan, which kit-status already reads. Confidence: medium.
  What would change it: wanting every cost figure under one command.
  If it turns out wrong: a rename before 0.9.0 ships costs a short task; after, a MIGRATION.md row.
**Timeline impact:** none for A or B; C moves IB-10 to a later stage.

### D-2: Is the metrics report (IA-7) markdown on stdout with `--json`, or an HTML file?            [blocks: T2]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-21 by spec · **Decided:** 2026-12-21
**Answer (user):** A: markdown tables on stdout, and --json with the same numbers.
**Unblocked:** T2
**Why it matters now:** T2's output, tests and size depend on it.
**Context:**
- INBOX.md 7 proposed `.agent/metrics/report.html`, optionally published as a private artifact, as a weekly static report of about 8 metrics.
- Every other core output is text with a `--json` twin (`kit-status`, `moab status`), read in the terminal and by agents at check-ins.
- An HTML report needs a template and escaping of every value, and its tests would compare HTML.
**Options:**
  A. Markdown tables on stdout, and `--json` with the same numbers. Agents and check-ins can quote it; a later change can render HTML from the JSON.
  B. HTML written to `.agent/metrics/report.html`, plus `--json`. Easier to look at, more to build and test in one night.
  C. Defer: T2 can't start.
**Recommendation:** A, because it fits the night and the kit's other outputs, and the JSON keeps HTML open for later. Confidence: high.
  What would change it: wanting charts you open in a browser now.
  If it turns out wrong: an HTML renderer over `--json` is a small follow-up.
**Timeline impact:** A none; B probably pushes T3 or T4 past the night; C moves IA-7 to a later stage.

### D-3: Does the estimate read only this repo's history, or fall back to other repos on the machine?            [blocks: T1, T3]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-21 by spec · **Decided:** 2026-12-21
**Answer (user):** A: this repo only (main checkout and its worktrees); the basis line says so, and too little history otherwise. The fallback goes to the backlog.
**Unblocked:** T1
**Why it matters now:** T1's readers and T3's basis line depend on it. A new repo has no Hawthorne history, so with this repo only its estimate says "too little history".
**Context:**
- INBOX-2 10's default: this repo, falling back to the whole machine with a label.
- Run files live in each repo's `.agent/hawthorne/`; the core has no list of the machine's repos. Other repos could only be found from transcript directory names (a guess at paths) or a new setting.
- A new adapter key needs a locked fixture edit (AGENTS.md, Locked fixtures); none is planned for S5.
**Options:**
  A. This repo only (main checkout and its worktrees); the basis line says so, and "too little history" otherwise. The fallback goes to the backlog.
  B. Fall back to repos found from `~/.claude/projects` names, labelled "from other repos on this machine". More reading, guessed paths, and another repo's data in this repo's output.
  C. Defer: T1 and T3 wait.
**Recommendation:** A, because it is exact and needs no new setting; this repo has 53 runs. Confidence: medium.
  What would change it: wanting estimates in a kit repo with no runs before 0.10.0.
  If it turns out wrong: we'd see "too little history" in new repos; the fallback is a follow-up.
**Timeline impact:** none for A; B adds about a task; C moves S5.
