# Decisions — core-0-9-0-report

Every question put to the user, and their answer. Managed by `kit-status decision`; answer with `/decide core-0-9-0-report`.

### D-1: When the installed CLI has no `--json-schema`, should the run fall back or refuse?            [blocks: T6]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-20 by lead · **Decided:** 2026-12-20
**Answer (user):** A, by the user at the S3 check-in: fall back to 0.8.3's launch and record json_schema off; no locked edit
**Unblocked:** T6
**Why it matters now:** T6's tests and preflight depend on it. Guessed wrong, either old CLIs lose overnight runs, or the night needs a locked edit nobody planned.
**Context:** Preflight already requires `--settings`, `--permission-prompts` and `--disallowedTools` in `claude --help` (`lib/hawthorne/run.sh:204-205`). The shared test stub's help lists only those (`tests/stub-claude.sh:5`), and that file is locked. The CLI here is 2.1.353, which lists `--json-schema`. The structured result is recorded and reported only; nothing decides on it (R29).
**Options:**
  A. Fall back: start the session as 0.8.3 does and record `json_schema: off` in the run file. No locked edit, and the report is unchanged (R27, R32). An old CLI just gives no session lines.
  B. Refuse: preflight FAILs without the flag. That needs a locked edit of `tests/stub-claude.sh`'s help line at this check-in, and it stops runs on older CLIs for a feature that only reports.
  (C. defer: the night builds A, the plan's default.)
**Recommendation:** A, because the result only reports and must never cost a night. Confidence: high.
  What would change it: a later release starting to decide on the lead's result. If it turns out wrong: a run file shows `off` on a CLI that should have had it; making it a preflight check later is small.
**Timeline impact:** A: none. B: a locked edit now, about 10 minutes.

### D-2: When do you apply the hawthorne skill's text for notes, wip branches and action scripts?            [blocks: nothing tonight; S9's release notes]  [reversible: yes]
**Status:** decided · **Raised:** 2026-12-20 by lead · **Decided:** 2026-12-20
**Answer (user):** A, by the user at the S3 check-in: apply the skill text at S6's check-in with FB-5's pinned text and one sums update
**Unblocked:** nothing tonight, S9's release notes
**Why it matters now:** without the text, a lead learns about `note`, `park --branch` and `# spec:` headers only from `hawthorne --help`. The skill is a pinned source, so the night can't add it (campaign.md Scope limits).
**Context:** design.md, "The skill's text", quotes four sentences for `skills/hawthorne/SKILL.md`'s "Decide or park". Applying it moves `tests/fixtures/render-0.4.0.sha256` (AGENTS.md, Locked fixtures). S6's check-in already has you apply FB-5's pinned text with its sums (campaign.md S6). Tonight's lead runs the installed 0.8.3 skill anyway (CLAUDE.local.md, core-0-8-0 notes), so text applied now changes nothing tonight.
**Options:**
  A. At S6's check-in, with FB-5's text: one sums update for both, after S4 merges. The text reaches 0.9.0.
  B. Now, before tonight: a pinned edit and a sums update this morning, for no gain tonight.
  C. In 0.10.0: 0.9.0 ships the verbs with only `--help` to point to them.
**Recommendation:** A, because it shares S6's pinned edit and still makes the release. Confidence: high.
  What would change it: S6 slipping out of 0.9.0. If it turns out wrong: S9's check-in applies it instead, about 10 minutes.
**Timeline impact:** A: about 5 minutes more at S6's check-in. B: about 10 minutes now. C: none.
