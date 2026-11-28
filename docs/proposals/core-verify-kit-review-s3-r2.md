approve

# core-verify-kit: S3 fix-round guard review (r2), commits 56dda17 (test) and b01e2be (fix)

Verdict: **merge, with known limits.** This file's first line is `approve` because the metrics read it. Only Q1 fails
open against main, and it needs a kit whose `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` value has a tab inside it. Nothing
is looser than the reviewed branch in a guard. Q2a is a small regression that the fix round's `-z` introduced in the
audit's row text. Q2b and Q3 are gaps, and Q4 is a release-notes wording issue. All five have repros and are low
severity. Q1 and Q2a each take about 2 lines to fix. They can be done now if the run allows a tightening fix, or listed
as 0.4.1 limits.

Reviewed `worktree-agent-a567da17ab75ff40e` (worktree `.claude/worktrees/agent-a567da17ab75ff40e`) against
`ship/core-0-4-0-s3-core-verify-kit` (`8574e66`). Main is merge-base `2efd5d3`. The reviewed branch's core is
extracted with `git archive` to `$TMPDIR/r2/ship-core` for controls. The repros are in `.agent/tmp/review-s3-r2/` in
the main checkout. Each takes an optional core directory and defaults to the fix-round worktree.

## Needs attention

- **Risk paths:** `ADAPTER.md`, plus the guard-adjacent files `bin/agent-verify` (kit-mode dispatch) and `bin/kit-info`
  (health). Findings F1, F4-F8 and F11 of `core-verify-kit-review-s3.md`, and D-3 A and D-4 A, explain them.
- **Dependency changes, deleted tests:** none. There is one new test file, `tests/test-verify-kit-review-s3.sh`.
- **Tests ran:** `env -u PROTECTED_TESTS bash tests/run.sh` in the worktree passed all 163 files, including the
  locked `test-verify-audit.sh` (71), `test-verify-kit-modes.sh` (192), `test-verify-audit-values.sh` (54) and the new
  `test-verify-kit-review-s3.sh` (73). Shellcheck passed on 243 files.
- **Round-1 repros on the fix:**
  - `r2-fast-mode-name-forges-trusted-stamp.sh` now prints `unknown mode: quick`, exit 2, `trusted stamp: none`,
    `kit_stamp_ok: 1`, and a health FAIL naming `quick`.
  - `r4-ws-root-plan-kc-repos-status.sh` now prints `VERIFY fast: PASS (2 steps)`, exit 0.

## Findings

- [confirmed] **Q1. A tab inside VERIFY_FAST_MODE or VERIFY_FULL_MODE escapes the D-3 A reservation, and F1's forged
  trusted stamp comes back. A space-separated value makes health and the driver disagree.**
  - **Severity:** low. The kit's own adapter value has to contain a tab, which agents can't edit and no kit is known to
    write.
  - **Class:** part A fails open vs main. Part B is a gap: health passes a kit mode that the driver never runs.
  - **Where:**
    - `bin/agent-verify:53`. The reserved test splits `$km_fast` and `$km_full` on spaces only:
      `" … help $km_fast $km_full " != *" $1 "*`.
    - `hooks/kit-record-verify.sh:56-57` matches the mode text as written, after `kh__esc`.
    - `bin/kit-info:252` compares the item name with the whole value (`"$n" == "$km_fast"`).
  - **Repro:** `.agent/tmp/review-s3-r2/q1-fast-mode-whitespace.sh`.
    - Part A. A web-mock kit has `VERIFY_FAST_MODE=quick<TAB>-v`, `VERIFY_STAMP_TRUSTED` set, and
      `VERIFY_KIT_MODES=quick|…/mode-quick.sh`, which streams the repo's `scripts/quick.sh`. The bare command
      `agent-verify quick<TAB>-v` prints:
      `script ran with args: -v`, `fingerprint: fb2e…`, `VERIFY x: PASS quick	-v`, `exit 0`,
      `trusted stamp: RECORDED (1 file)`, `kit_stamp_ok: 0`, `PASS adapter VERIFY_KIT_MODES quick: …`.
    - Part B. With `VERIFY_FAST_MODE="quick -v"`, `agent-verify quick` prints `unknown mode: quick`, exit 2. Health
      still prints `PASS adapter VERIFY_KIT_MODES quick`.
  - **Suggested fix:** reserve every whitespace-separated word of the two values, in both places.
    - Driver: `" … help ${km_fast//[[:space:]]/ } ${km_full//[[:space:]]/ } "`.
    - Health: the same word test, with `read -ra` on each value and a check of `n` against each word.
    - Or have health FAIL a `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` that holds a tab or newline.
    - Add a case on both sides to a new test file (the tests lock).
  - **Source:** claude.

- [confirmed] **Q2a. With AUDIT_VALUES=on, a tracked path holding a tab is written raw into findings.tsv, so the row
  has five columns and the report and baseline name the wrong file.**
  - **Severity:** low. The value still never reaches the row.
  - **Class:** regression vs the reviewed branch, introduced by the F10 fix (`-z`). Without `-z`, git quotes such a path
    into one field.
  - **Where:** `lib/verify/audit.sh:111` (`git grep -nIEz`) and `:122` (`printf 'values\t%s\t%s\t%s\n' … "$path"`). The
    semgrep and gitleaks rows go through jq `@tsv`, which escapes tabs.
  - **Repro:** `.agent/tmp/review-s3-r2/q2-audit-z-path-and-git-config.sh`, part A, a file `src/a<TAB>b.txt` that holds
    `zq-482911`.
    - Fix round: `5 columns: values | anchored id | src/a | b.txt | 1`, and the report reads `src/a:b.txt<TAB>1`.
    - Reviewed branch (`$TMPDIR/r2/ship-core`): `4 columns: values | anchored id | "src/a\tb.txt" | 1`.
  - **Suggested fix:** keep the raw path for the `.agent/`, vendored and exclude tests. Escape it only when writing the
    row:
    `p=${path//\\/\\\\}; p=${p//$'\t'/\\t}; p=${p//$'\n'/\\n}; p=${p//$'\r'/\\r}`.
    Add a tab-path case to a new test file.
  - **Source:** codex (`codex review --commit b01e2be`, P2), confirmed.

- [confirmed] **Q2b. A repo's own git config (`grep.column=true` or `color.grep=always`) silently stops anchored
  VALUE_RULES in the audit value pass.**
  - **Severity:** low. `.git/config` is inside the agent's checkout, but audit is a read-only report and not the gate.
    `full`'s value scan uses `git diff --no-color` (`scan.sh:319`) and isn't affected.
  - **Class:** gap. It was already on the reviewed branch (T12), and the fix round didn't introduce it. main has no value
    pass.
  - **Where:** `lib/verify/audit.sh:111`. git grep honours `grep.column` (it adds `col\0`, which `read` glues onto the
    text) and `color.grep` (escapes around the path and the match).
  - **Repro:** `q2-audit-z-path-and-git-config.sh`, part B, the rule `anchored id|^zq-[0-9]{6}$` on `src/c.txt`.
    - The control prints `4 columns: values | anchored id | src/c.txt | 1`.
    - With `grep.column true` there are no rows, and the audit ends `VERIFY audit: PASS (4 steps)`, exit 0.
    - With `color.grep always` there are no rows, and the audit also passes.
    - The same happens on the reviewed branch.
  - **Suggested fix:** `git -C "$ROOT" -c grep.column=false -c color.grep=never grep --no-color -nIEz …`, with a
    case for each config in a new test file. The exposed-name pass (`audit.sh:80`) has the same exposure for its paths.
  - **Source:** codex (`codex exec`, P3, grep.column) and claude (color.grep), confirmed.

- [confirmed] **Q3. On a terminal, `agent-verify --help` still lists kit modes with reserved names, which never run.**
  - **Severity:** low. Health FAILs those items, so a health-clean kit never shows this.
  - **Class:** gap.
  - **Where:** `bin/agent-verify:80-88`. The help listing filters only on the name regex, not on the reserved set.
  - **Repro:** `.agent/tmp/review-s3-r2/q3-help-lists-reserved.sh` (the workspace mock, `VERIFY_FAST_MODE=quick`, under
    script(1)).
    - Help prints `Kit modes:`, then `agent-verify quick`, `agent-verify help`, `agent-verify baseline`.
    - `agent-verify quick` prints `unknown mode: quick`, exit 2.
  - **Suggested fix:** one reserved-name helper, used by dispatch, the help listing and health. That also closes Q1's
    drift.
  - **Source:** codex (`codex review --commit b01e2be`, P3), confirmed.

- [confirmed] **Q4. Two release-notes bullets describe fixes to failures no release ever had.**
  - **Severity:** low.
  - **Class:** spec mismatch (R26, the release notes).
  - **Where:** `docs/specs/core-verify-kit/release-notes.md`, the last two added bullets:
    - "A workspace `fast` or `full` with `VERIFY_STACKS` set no longer fails at "changed files" … as in 0.3.2";
    - "An empty kit-mode name is one health FAIL line, and health goes on to its later sections".
  - **Repro:** round 1's main control, `.agent/tmp/review-s3/r4-ws-root-plan-kc-repos-status.sh` on
    `git archive 2efd5d3`: `VERIFY fast: PASS (2 steps)`, exit 0. `VERIFY_KIT_MODES` and `plan-root` are new in 0.4.0,
    so 0.3.2 users never saw either failure.
  - **Suggested fix:** drop those two clauses. Keep the `AUDIT_VALUES` behaviour bullet, which describes new behaviour.
  - **Source:** claude.

## Dropped

- [dropped] **Codex P2: `av_ws_root_plan` reads `kc_repos` through `< <(…)` and hides discovery failures
  (`workspace.sh:82-86`).**
  - `kc_repos` signals no failure. A failing `kit_list_repos` already falls back to the globs. Its status is only the
    status of its last `[[ -d … ]] && (cd … && pwd)`, and that is 1 for the harmless F2 case.
  - Codex's repro needs `shopt -s failglob`, which nothing in the core sets. There, main's `av_ws_each` (`:66`, the same
    `< <(kc_repos)`) also visits no repo, so the fix isn't looser than main.
  - A fail-closed alternative within F2 would end `kc_repos` with `return 0` and then use
    `repos=$(kc_repos "$ws") || fail_now`. That change is in `lib/common.sh`, outside this spec's files. It's optional
    hardening for 0.4.1.
- [dropped] **Codex exec P2: the audit ignores a failed write to findings.tsv (`/dev/full`).** main's env-file and
  exposed-name passes (`audit.sh:74,79`) write the same unchecked way, so this isn't new or looser.
- [dropped] **The literal-ERE escape of VALUE_ALLOW and FAKE_IDS.** `.agent/tmp/review-s3-r2/p1-escape-and-z.sh`
  runs every ASCII punctuation character, plus `x{2}`, `a\wb`, `[[:alpha:]]`, `\<z`, `q\1`, `^start`, `end$`, `-e`,
  `--`, a trailing `\`, `(?i)k`, `a{1` and a multibyte string, through `git grep -nIE`. It reports 0 mismatches out of
  46: each pattern matches its own line and exactly the lines `grep -F` finds.
  - The extra patterns only add candidates. `av_value_kind_v` still decides every row, so they can't widen what passes.
- [dropped] **The `-z` parse.** The same probe shows `path\0line\0text\n`.
  - A path can't hold a NUL, and the line number is digits, so the fields can't desync.
  - The `seen[$path:$ln]` key can't collide, because a numeric line has no colon.
- [dropped] **pipefail and SIGPIPE in `printf '\n' | grep -Eq -e "$e"` (evidence.sh, kit-info).**
  `.agent/tmp/review-s3-r2/p2-pipefail.sh` ran 3000 times per pattern, and every pattern gave one stable status:
  - `(`, `[[:nope:]]` and `\` gave 2;
  - `x*`, `.*` and `Tests run: [1-9]|` gave 0;
  - `(B)\1`, `MYSUITE ok [1-9]` and `a{1` gave 1.

  grep exits 2 before reading, so printf's SIGPIPE only ever sits to the left of grep's own non-zero status. A match
  can't come before printf's one write.
- [dropped] **`.` or `[[:space:]]` as an extra still passes the empty-line test.** That is the known limit in D-4's
  brief ("A pattern like `.` still gets through"), not a fix-round defect.
- [dropped] **A repo's TEST_EVIDENCE_REGEX.** It is still the only pattern (`EV_ARGS=(-e "$TEST_EVIDENCE_REGEX")`, as
  main's `-- "$EV_RE"` was), and extras are read from the adapter only.
- [dropped] **Reserved-name edge cases:**
  - an empty `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` (it only adds spaces, and an empty `$1` is still "unknown mode",
    as on main);
  - glob characters (the left side is plain text, and `$1` is quoted on the pattern side);
  - a value equal to a core name;
  - a duplicate item with a reserved name.

  I traced each one, and it is fail-closed. Tabs are the one exception, Q1.
- [dropped] **health_verify_keys order and the counting loop.** Every name that reaches `${km_count[$n]}` passed the
  same filter in the counting loop, so the key exists. Bad and empty names FAIL on the first branch. The F6 case shows
  health going on to hooks and builds.
- [dropped] **T4's user refusal** (CLAUDECODE set or empty, terminals, inherited `AV_*`/`MODE`, `--` or flags first,
  duplicates, relative or symlinked paths). The fix round changes only the reserved list (`bin/agent-verify:50-53`), so
  round 1's drops stand. Reserving more names only moves a name from dispatch to "unknown mode".
- [dropped] **AUDIT_VALUES off or unset.** The only change there is `&&` becoming `if …; then …; fi` before the same
  `echo`. The locked `test-verify-audit.sh` passes (71).
- [dropped] **The F5 docs pick a D-5 option.** ADAPTER.md and the release notes now state only what the code does: exit
  2 under `CLAUDECODE` or without a terminal, and "not a boundary" against a pty or a direct path. They promise no
  forbidden-list guard. The text is the shared part of D-5's A and B. If the user takes C, nothing needs undoing, because
  the text is simply accurate. Q1 is the one caveat: "never runs the kit's script for a reserved name" doesn't hold for a
  tab-holding value.

## Codex second opinion

Both ran from the main checkout.
- **`codex review --commit b01e2be`** (`--base` can't point at the worktree's branch from there): three comments.
  - P2 kc_repos: dropped.
  - P2 tab paths in the TSV: Q2a.
  - P3 help listing: Q3.
- **`codex exec -s read-only -C <worktree> "Review the diff … Report only bugs you can demonstrate."`:** three findings.
  - P2 failglob: dropped, the same as the kc_repos comment.
  - P2 `/dev/full`: dropped, pre-existing on main.
  - P3 grep.column: Q2b.

Codex didn't find Q1 or Q4.
