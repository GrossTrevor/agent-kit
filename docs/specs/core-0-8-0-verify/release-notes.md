# core-0-8-0-verify: release notes

The CHANGELOG lines and MIGRATION note for release-0-8-0 (which owns CHANGELOG.md, VERSION, README.md and
MIGRATION.md), the new test files, the user's locked edits and the known limits. Built from requirements.md (R1 to
R24) and its "Out of scope", the decisions of this spec (`kit-status decision list core-0-8-0-verify`, D-2 A among
them) and the merged `feat(Tn)` commits, with the wording read from the diff of `lib/`, `bin/`, ADAPTER.md and
MIGRATION.md.

## CHANGELOG lines

A minor release addition: one new adapter key, one new module verb, and changes to `agent-verify full`, `paths`, `diff`
and `audit`, to `kit-info tools` and `health`, and to the `EXTRA_FAST_CMD` guard. With `SCAN_EXCLUDES_UNTRACKED` unset,
no module answering `attention`, no kit probe exiting 4 and at most one failing scanner, a kit behaves as on 0.7.0.

**Changed: the `EXTRA_FAST_CMD` guard refuses more spellings of a guard key being set (B-68)**
- The guard (`av_extra_fast_guard`) exits 2 naming the key, and the step doesn't run, when a guard key (`AV_GUARD_KEYS`
  or `AV_STEP_HIDDEN_KEYS`) is followed by:
  - one or more expansions (`${e}`, `$(:)`, a backquote, `$e`, `$1`, `$@`) and then an assigning operator
    (`env PROTECTED_TESTS${e}=x`, which 0.6.2's last round let through);
  - blanks and then `=` or an assigning operator (`(( PROTECTED_TESTS = 1 ))`, `let "PROTECTED_TESTS += 1"`), never `==`,
    `!=`, `<=` or `>=`;
  - `++` or `--` directly after it, whatever follows (`((PROTECTED_TESTS++))`, `((PROTECTED_TESTS++1))`,
    `((PROTECTED_TESTS--1))`), or after blanks and then not a name character or `-`, or with `++` or `--` directly before
    it (`((++PROTECTED_TESTS))`); `++ KEY` across blanks counts anywhere, `-- KEY` across blanks only on a line with
    `((`, `$[`, `[[`, `:(` or the word `let`, so `grep -- BASE_BRANCH f` and `grep BASE_BRANCH --count f` still run;
  - a brace group right after it holding `,`, `..` or `=` (`export PROTECTED_TESTS{=x,}`, `env PROTECTED_TESTS{,}=x`).
- The expansions after a key are also read on the raw line, the way bash reads them: a quoted or escaped `}`, `)`, `(`
  or backquote inside one doesn't end it (`env PROTECTED_TESTS${e:+'}'}=x`, `$(: ')')`, `$(: \))`, a backquote holding
  `\``, `${e//x/\}}`), and `$'..'` right after a key is one too (`env PROTECTED_TESTS$'\0'=x`); a `"` or `$"` right after a key or an
  expansion is dropped and what is inside is read next (`PROTECTED_TESTS"$e=x"`).
  When the end of an expansion right after a key can't be found with confidence (unbalanced, or a `case` pattern's `)`
  inside `$( )`), the line is refused if an `=`, `++` or `--` appears anywhere after the key.
- `let` is recognised: a line holding `((` or the word `let` is read as arithmetic.
- The guard's comment and ADAPTER.md's `EXTRA_FAST_CMD` paragraph list what it recognises, what it refuses as a result
  and what it doesn't read, and no longer say "every operator that assigns".
- Documented false refusals (lines that only read a key and are refused anyway, by design, as round 7 did for a key
  before a backslash): a key before a backslash (`grep 'PROTECTED_TESTS\s' f`); a key, an expansion and `=` in a plain
  argument (`grep "PROTECTED_TESTS${s}=x" f`); a spaced `KEY = x` or `KEY ++` argument, make's spaced form included;
  `KEY++x`, `KEY--x` or `KEY{a,b}` as an argument; a key, an expansion the scan can't read and an `=` later on the line.
  A step that takes such a word as an argument has to be written another way.
- An internal error in the guard (a pattern bash can't compile) exits 2 and refuses; it never reads as "no match".

**New: a module's `attention <merge-base>` verb and `AV_SECTION` (C-21)**
- A stack module may answer `attention <merge-base>`: exit 0 prints Needs attention lines, one a line; exit 3 adds
  nothing; any other exit fails the run at a step naming the module and verb. It is called only when the repo has a
  merge-base, per repo in a workspace.
- `agent-verify diff`: each non-empty line is a Needs attention item (`- **<module>**: <line>`), raising the count and
  making the level RISK. In a workspace, a repo with no changed files and no attention lines still shows the section a
  module wrote to `AV_SECTION`.
- `AV_SECTION` is set on the `attention` call only: an absolute path the module may write markdown to. The driver
  removes it before the call; a non-empty file shows in the change report as `### <module>` and its first 200 lines,
  inside Needs attention.
- `agent-verify full` calls it after the scanners and before the stamp is written, and prints the lines (as
  `<module>: <line>`, with the repo's name before it in a workspace) with the other attention lines before the
  summary. A failing `attention` call fails the run with no stamp. The section file isn't shown in `full`.
- ADAPTER.md documents the verb and `AV_SECTION`.

**Changed: `full` and `paths` ask the kit's semgrep probe first (C-23)**
- When the kit defines `kit_probe_tool`, `full`, `paths` and `audit` ask `kit_probe_tool semgrep` before
  `semgrep --version`, under `KI_TOOL_TIMEOUT` seconds (default 60), run as `kit-info tools` runs it: exit 0 works;
  exit 1 doesn't, with the first line as the reason; exit 3 falls through to `semgrep --version`; exit 4 doesn't, the
  reason reading `not applicable here: <line>`; a timeout, a crash or any other exit doesn't, the reason naming it.
  With no `kit_probe_tool`, the check is `semgrep --version` as before.

**New adapter key: `SCAN_EXCLUDES_UNTRACKED` (C-23)**
- A list of paths, empty by default, adapter-only (a repo's config or the environment is never read, as for
  `VALUE_EXCLUDE`). Not C-23's `SCAN_EXCLUDES`, which is the built-in array in `lib/verify/scan.sh`.
- Each valid item that git tracks nothing at or under, in that repo, is added to semgrep's excludes (`full` and
  `audit`; written `--exclude /<item>`, anchored at the repo root, so `out` is `<root>/out` and never `pkg/out`) and
  to the allowlist of `audit`'s working-tree gitleaks scan. Untracked files under an item are dropped from the list of
  new untracked files `full` hands semgrep too. Never `full`'s scan of the branch's commits (D-2 A), the value rules,
  e2e discovery or the slot scans.
- An item git tracks is left out (the file stays scanned) and warned about, once per run, naming the item and the
  repo; so is an item git can't be asked about. An invalid item (empty, absolute, a `..` or `.` or empty segment, a glob
  or quote character `* ? [ ] \ ' "`, a leading `-`, a control character such as a tab or newline, or a leading or
  trailing space) is left out, warned about and scanned.
- `kit-info health` prints a `FAIL scan-excludes` line for each invalid item, with the reason. A valid item prints
  nothing.

**Changed: `full` runs every scanner and names every failure (C-24)**
- The scanners are the code scan ("rule packs exist", "semgrep, new findings", "code scanner works", "fallback code
  scan, new findings"), the secret scan ("gitleaks works", "secret scan, branch commits") and "risky values in added
  lines". A failing one shows its log tail and the log path as before, and the run goes on to the next scanner, in a
  workspace to the next repo too. Only a step that needs the failed one is skipped ("secret scan" after "gitleaks
  works", "semgrep, new findings" after "rule packs exist").
- When all have run and any failed, the run prints `scanners failed:` with one line a failed scanner and its log path
  (the repo's name in parentheses in a workspace), then fails with `VERIFY full: FAIL — at "<first failed label>"`, and,
  when more than one failed, `; also failed: "<label>", ...` in run order (`<repo>: <label>` in a workspace). Exit 1,
  and no stamp is written.
- Build, test, module and extra steps still stop the run at their first failure, before any scanner runs. A failure
  that can't be recorded in the list is fatal at once, so none is lost.

**Changed: `kit_probe_tool` exit 4 and versions in `kit-info tools` (C-40, C-41)**
- `kit_probe_tool <name>` may exit 4, "not applicable here": the `kit-info tools` row's status is `-` and its note is
  `not applicable here: <the probe's first line>`, whatever the tool's need. It isn't in Needs attention and doesn't
  change the exit, also when the exit 4 comes from the probe after `--install`'s install. ADAPTER.md documents exit 4.
- A probe that succeeds and prints output now ends its `ok` row with the first non-empty line, at most 60 characters,
  after the note. The core's own gitleaks and semgrep probes print the version line they read. `agent-verify paths`
  keeps its `<tool> ok` rows.

## MIGRATION text

For MIGRATION.md's "0.7.0 to 0.8.0" section, and the key's row, already in "New adapter keys" (added by `feat(T6)`):

| key | default | layer | |
|---|---|---|---|
| `SCAN_EXCLUDES_UNTRACKED` (0.8.0) | (none) | kit | optional: untracked paths, anchored at each repo's root, that semgrep and audit's working-tree gitleaks scan skip; a tracked or invalid item is warned about and still scanned, and `full`'s commit scan never skips anything. Adapter-only |

Nothing is required: with the key unset a kit's `full` is as before for a run with at most one failing scanner. A kit
with a `kit_probe_tool` can now answer exit 4 for a tool that doesn't apply on a machine, instead of marking it
`required` with a note. A kit whose `EXTRA_FAST_CMD` holds a guard key's name in a read-only argument (see Known
limits) must write that step another way; `agent-verify full` shows the refusal. Sync the release as usual.

## Test files

New or changed under `tests/` since the stage started (`git diff --name-only 85360f50434e16729c3349985494daa6667ae860
HEAD -- tests/`, minus the two fixtures below), the eleven new files mode 100755 and shellcheck clean:
- `tests/mocks/web/kit/adapter.conf` (one added line: a value for the key)
- `tests/test-kit-info-scan-excludes-0-8-0.sh`
- `tests/test-tools-na-install-0-8-0.sh` (review r1: exit 4 after `--install`'s install)
- `tests/test-tools-na-version-0-8-0.sh`
- `tests/test-verify-attention-0-8-0.sh`
- `tests/test-verify-attention-ws-section-0-8-0.sh` (review r1: a clean workspace repo's section)
- `tests/test-verify-guard-keys-b68-0-8-0.sh`
- `tests/test-verify-guard-keys-b68-r9-0-8-0.sh` (review r1: quoted delimiters, `++N`/`--N`, brace groups, ANSI-C)
- `tests/test-verify-guard-keys-b68-r10-0-8-0.sh` (review r2: quoted expansions, `$"..."`, cross-nesting, split key, the cap)
- `tests/test-verify-scan-excludes-0-8-0.sh`
- `tests/test-verify-scanners-all-0-8-0.sh`
- `tests/test-verify-semgrep-probe-kit-0-8-0.sh`

Re-check this list against the diff after the review's fix round, whose new tests are the ones missed.

## The user's locked edits

Made at the check-in before the stage, as the user's `test(T5)` commit (one added line each, for the new key):
- `tests/fixtures/kit-info-defaults.tsv`
- `tests/fixtures/kit-info-full.tsv`

## The user's steps

None.

## Known limits

The guard (B-68):
- R5's false refusals above are by design: the guard is fail-closed.
- Beyond R5's list, more read-only spellings are refused: `grep KEY -- f` (a key, blanks, then a bare `--`);
  `--KEY` or `++KEY` directly before a key, anywhere on the line; `KEY =~ x` with a bare key (the `=` is read as an
  assignment); `KEY++x`, `KEY--x` (`++` or `--` directly after a key, whatever follows); `KEY{a,b}` (a brace group with
  `,`, `..` or `=` right after a key); `-- KEY` with a blank on a line that also holds `[[`, `$[` or `:(`; and a key
  followed by an expansion whose end the scan can't find (unbalanced, a `case` pattern) with an `=`, `++` or `--` later
  on the line.
- The scan of an expansion's end is bash's rules in a small scanner, not bash's parser: a form it misreads without
  noticing (an exotic nesting of quotes inside a here-document or a `$(( ))` with a quoted `)`) can still let a line
  through. The property test's generator covers quoted and escaped `}`, `)`, `(`, `{` and backquotes, `case`, nested
  `$( )`, `${ }` inside `$( )` and the reverse, and double-quoted and `$"..."` forms.
- Review r2 fixes: a double-quoted string after a key that starts with an expansion is no longer removed whole (only its
  quote marks are dropped, so an `=` inside it counts); `$"..."` is read as a double-quoted string; `${ }` inside
  `$( )` and the reverse is read whole; the split-key check no longer depends on the raw line not naming the key; a
  line over 4096 bytes is refused before any scan (the scan's cost grew about cubically with a long line).
- More false refusals by design: a key spelled with quote marks or a backslash, then `${`, `$(` or a backquote, is
  refused when the line holds an `=` anywhere, before the key too (`X=1 grep PROTECTED_"TESTS"${e} f`); an
  `EXTRA_FAST_CMD` over 4096 bytes (move it into a script file). A double-quoted string with text after an expansion
  (`PROTECTED_TESTS"$x-tail"=value`) is no longer refused: bash sets nothing there.
- Review r3 (`review-r3.md`) found more lines the guard lets through, all let through by 0.7.0's guard too (backlog
  B-96): a split key followed by a simple expansion (`$e`) before `${`, `$(` or a backquote; a bare `{` inside `${ }`;
  a backquote inside a double-quoted string; and an `=` that comes from an expansion's value or sits inside the
  operator (`KEY${e:-=x}`, `KEY+$e=x`, or a config value such as `SUFFIX==x` used as `KEY$SUFFIX`). About 2000 nested
  `${` after a key, under the cap, crash the guard with exit 139 (the step still doesn't run), and lines just under the
  cap take up to 30 s (B-90). A guard spec before the 0.8.0 release refuses any key followed directly by an expansion
  (campaign core-0-8-0 D-6 A).
- Not read, as before: a name built by an expansion or spelled with an ANSI-C escape inside it, and a key set through
  `read`, `printf -v`, `mapfile`, a `for` loop or a nameref.

`SCAN_EXCLUDES_UNTRACKED`:
- An empty item or a newline inside an item can't be written in `adapter.conf`, so neither is tested (backlog B-87).
- The anchored `--exclude /<item>` form was tested against a stub that reads gitignore syntax, not a real semgrep. If a
  real semgrep reads it differently, `audit` scans more, never less (B-87).

`full`:
- When a scanner failed and then a module's `attention` call fails, the run fails with no stamp and prints the
  `scanners failed:` list, but the FAIL line names only the attention call, with no `also failed` suffix.
- A crash in the kit's semgrep probe is recognised by exit codes 129 to 159; a lower exit reads as `kit_probe_tool
  exited N` (still not working).
