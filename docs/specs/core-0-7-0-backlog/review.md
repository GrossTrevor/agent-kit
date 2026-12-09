fix-needed

# Review: ship/core-0-7-0-s3-core-0-7-0-backlog against main (core-0-7-0-backlog, R1-R34)

Reviewer: claude, with a Codex second opinion (`codex exec`, run against main per REVIEW.md; it ran and reported 4
findings, all reproduced below or dropped with a reason).

## Needs attention (agent-verify diff)

- **rules: `rules/CORE-RULES.md`**: explained by R24 (`## Backlog`, last). The section has no `{{KEY}}`, names no kit,
  and `## Background work` stays first after `## Status` (R25; `tests/test-core-rules-backlog.sh` and
  `tests/test-core-rules-background.sh` pass).
- **"untested: file ..." (14 lines)**: the change report has no stack module for bash, so it can't map files to tests.
  `.agent/logs/full-01-extra-tests-run-sh.log` shows `tests/run.sh` ran every new file (`test-status-backlog.sh` 347,
  `-props` 212, `-export` 182, `-check` 90, `test-hawthorne-report-backlog.sh` 128, `test-moab-checkin-backlog.sh` 110,
  `test-core-rules-backlog.sh` 101, `test-backlog-seed.sh` 50) and the affected locked ones (`test-moab.sh`,
  `test-redaction-edges.sh`, `test-redaction-scrub-order.sh`, `test-hawthorne-fold-report.sh`,
  `test-status-handoff.sh`, `test-status-all.sh`, `test-kit-info-bug-report.sh`): 0 `not ok`. I re-ran the six
  kit-status/seed/rules files here: all pass.
- No dependency change, no deleted test. No file under `agents/`, `skills/`, `templates/`, `hooks/`, `lib/install/`,
  `tools/` or `tests/fixtures/` changed, and no existing test file changed (R30).

## Checked and fine

- `git diff main -- docs/specs/roadmap-1-0/tasks.md`: 49 lines removed, 49 added, and each added line is its removed
  line plus ` (B-<n>)` and nothing else (R27).
- `seed.tsv` line k = B-k in `docs/specs/backlog.md` for all 59 (kind, size, target, source, title); every roadmap
  row's `(B-<n>)` names the entry whose source is `roadmap-1-0 <row>`; every IA-/IB- row is `idea`
  (`.agent/review/check-seed.sh`).
- B-50..B-59 match plan.md T9 items 2-6: D-7 A's two (targets none and v0.8.0), /triage (D-5 B, v0.8.0), the
  reconcile entry (D-3 A), the five out-of-scope entries, the `set +f` nit (`core-0-7-0-overstreet evidence`).
- Follow-ups `**Backlog:**` lines: core-0-4-0 items 1-3 are roadmap rows K-1..K-3; capability-slots item 1 is G-12 and
  items 2-5 are "fixed in core-0-6-2 T19", which CHANGELOG.md's "Capability-slots follow-ups (G-13, R20)" bullet
  confirms (items 2, 3, 4, 5), and the named test files exist.
- release-notes.md: its Test files list equals `git diff main --name-only -- tests/` (8 files); "39 follow-ups and 20
  ideas" matches `seed.tsv`'s kinds; the command lines match `bin/kit-status`'s header.
- `--check` with no backlog file: `bl_check` returns before printing anything (`lib/status/backlog.sh:310`), and the
  workspace fixture test passes. `hw_section_later` treats a non-integer mark as missing and always returns 0;
  `mb_filed_later` sends jq's stderr to /dev/null. `backlog_at_start` is left out when the read fails (session.sh:141).
- `bin/kit-status` `--help` range `2,43` ends on the last header line; AGENTS.md says `2,43` (R32).

## Findings

- [confirmed] F1, medium, `lib/status/backlog.sh:302` (R17, privacy: the export leaves the repo). `backlog export`
  prints an absolute or home path that follows `=` or `:`, because `report_scrub`'s path rules need a space, quote,
  backtick or `(` before the `/`, and its "a/b/c" rule needs two slashes after the first segment. A kit-issue text
  `Seen with HOME=/home/alice and cwd:/opt/acme while running.` is exported unchanged.
  Repro: `bash .agent/review/repro-backlog.sh`, section A, prints the line and `A: LEAK (R17 fails)`.
  The R17 property test (`tests/test-status-backlog-export.sh`) passes because its generator never puts a path after
  `=` or `:`, so the fix needs a new test file (e.g. `tests/test-status-backlog-export-paths.sh`: add a kit-issue with
  `KEY=/home/<user>`, `x:/opt/y` and `--flag=~/z`, export, assert no `/home/`, `/opt/` or `~/` survives).
  Smallest fix, without touching the locked `report_scrub`: in `bl_export`, add a path pass after it,
  `report_scrub < "$raw" | sed -E 's#(^|[^A-Za-z0-9._-])(~?/)[A-Za-z0-9._-][A-Za-z0-9._/*-]*#\1[path]#g' > "$out"`,
  keeping the `|| { ...; exit 2; }` on the pipeline (pipefail is on, so a scrub failure still prints nothing). Checked
  by hand: `HOME=/home/alice`, `cwd:/opt/acme` and `--f=~/z` become `[path]`; `https://...` stays `[link]`; `and/or`
  and `S/M` are untouched. Source: claude and codex.
- [confirmed] F2, low, `lib/status/backlog.sh:39` and `:222` (R2, R4, R14). A one-line field holding the line's own
  delimiter corrupts the entry: `--by 'lead · **Filed:** x'` makes the parser read status
  `open · **Filed:** 2026-12-09 by lead`, so the entry vanishes from the default `list` (and `export`), and a target
  holding ` · **Target:** ` survives `set target new` as `old · **Target:** new`.
  Repro: `bash .agent/review/repro-backlog.sh`, section B (`B1: HIDDEN from the default list`, and the B-3 kind line).
  Smallest fix: in `bl_add` and `bl_set`, refuse (exit 2, R6's way) any field or set value that contains ` · **`
  (title excepted; it's on the heading line), with a new test file for it. Source: codex, reproduced by claude.
- [confirmed] F3, low, `lib/status/backlog.sh:308-339` (R20, design §2 "bl_parse is the one reader for ... --check").
  `bl_check` doesn't use `bl_parse`: it finds the kind and status lines by label anywhere in the block, while the parser
  reads them by position, and it cuts the status at the first ` · **Filed:**` while the parser's greedy `.*` cuts at
  the last. So `--check` reports nothing for an entry `list` can't see (kind and status lines swapped: parsed kind and
  status are empty; or F2's status), and it accepts a bare `dropped` status, which isn't one of R5's forms
  (`dropped: <why>`; regex at `:334` is `dropped(: .*)?`).
  Repro: `bash .agent/review/repro-backlog.sh`, section C (`C1: B-4 HIDDEN from list`, then `C2: --check reports
  NOTHING for backlog`).
  Smallest fix: build `bl_check`'s kind and status from `bl_parse`'s fields (empty kind or status = "no kind line" /
  "no status line in the form kit-status writes"), and use `dropped: .+` in the status regex; new test file.
  Source: codex, reproduced by claude.
- [confirmed] F4, low, `lib/status/backlog.sh:13-16` and `:102` (R5, D-6 A). `bl_in` expands its list unquoted, so the
  `?` in `BL_SIZES` is a glob against the caller's cwd. With a one-character file name in the directory `add` runs
  from, the default size is refused (`size: '?' isn't one of: S, M, L, ?`) and `--size x` is accepted and written.
  Repro: `bash .agent/review/repro-glob.sh` (prints the refusal with rc=2, then `B-2 ... x ... three`).
  Smallest fix: `bl_in() { local w ws; read -ra ws <<<"$2"; for w in "${ws[@]}"; do [[ "$w" == "$1" ]] && return 0; done; return 1; }`
  (read -a doesn't glob), with a new test file that runs an add from a directory holding a file named `x`.
  Source: claude and codex.

## Dropped

- [dropped] `report_scrub` itself misses a path after `=` or `:` for `kit-status --report` and `kit-info bug-report`
  too: out of scope here (report_scrub's output is pinned by the locked `tests/test-kit-info-bug-report.sh`, and R16
  says the export doesn't change it). File as a backlog `follow-up`; F1 fixes only the export.
- [dropped] Codex: `[Read](mailto:widget@example.com)` exports as `mailto:[id]`. The address is redacted; no
  identifier or path leaves. Not a leak.
- [dropped] `hw_section_later` prints "Nothing was filed for later." when the backlog read fails at report time (the
  mark was recorded), not a "couldn't read" line. The design names only the missing-mark case; no requirement is
  broken. A wording follow-up for the backlog, if wanted.
- [dropped] `mb_filed_later` prints titles without `hw_clean` (the report cleans them). The rest of the check-in prints
  run-file text raw too; no repro of harm. Out of scope.
- [dropped] `kit-status --check <slug>` doesn't run the backlog check: R20 is about `--check` as a whole, and the
  release notes say "with no slug". As specified.
