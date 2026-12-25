# Changelog

## 0.9.1 (2026-12-25)

A patch release of one spec (core-0-9-1): holes in the `EXTRA_FAST_CMD` guard, `tools/release-check.sh` in the sandbox,
and the lead's result schema. No new adapter key, no changed default, no new adapter.sh function, no new command and no
new flag. [MIGRATION.md](MIGRATION.md) has the section `## 0.9.0 to 0.9.1`, with the steps.

The guard is `av_extra_fast_guard` in `lib/verify/config.sh`. `agent-verify fast` and `full` exit 2 when a repo's
`EXTRA_FAST_CMD` sets a guard key (`PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR`, `LOCAL_DB_HOSTS`, `VENDORED_PATHS`,
`IDENTIFIER_PATTERNS`). Below, `KEY` is one of them and `$OP` is a value from the repo's config, such as `=`. A line
0.9.0 refused is still refused.

**Fixed**
- **B-119 (K-24).** A key inside a brace group, at any position or nesting, is refused with no `=` needed:
  `env {KEY,X}=x make` ran, and the step saw `KEY`.
- **B-120 (K-24).** A key right after a positional parameter is read as if it stood alone: `env $1KEY=x`. On a line with
  arithmetic, so is a key after `++` or `--` and expansions: `((++${e}KEY))`.
- **B-121 (K-24).** A subscript (`${a[KEY $OP 5]}`, `a=([KEY $OP 5]=1)`), a substring offset or length
  (`${x: KEY $OP 1}`) and a declaration with the integer attribute (`declare +x -i y; y="KEY $OP 5"`) make a line
  arithmetic.
- **B-112 (K-24).** A split key, then a `$'` or `$"` string with no confident end, then `=`, `++` or `--`, is refused,
  as the plain key was.
- **B-280 (K-24).** A quoted or escaped blank in a `name=` word with a glob no longer hides a later `-i`:
  `command declare zz=" "* -i y`. B-289 and B-290, under Known limits, are the cases still open.
- **More openings the reviews of these fixes found (K-24),** all of which 0.9.0 ran: a key after `$name` and quote
  marks; a key read with the backslash escapes of a `$'..'` as blanks; a NUL escape that makes bash drop the rest of a
  `$'..'`; a declaration whose `-i` may come from an expansion, a brace group, a redirection, a glob or a tilde; and a
  quoted declaration word. ADAPTER.md's `EXTRA_FAST_CMD` text has each in full.
- **B-115 (K-25).** The guard's code past 32 levels of nesting is 0.9.0's. New checks read the line itself, so none
  needs a matching check past that limit, and a comment in the guard says to add rules there (core-0-9-1 D-1 A).
- **B-274 (K-26).** `tools/release-check.sh` names its scratch directory `release-check-XXXXXX`. The dot in the old name
  sent `tests/test-hawthorne-report-numbers.sh` to `/tmp`, which is read-only in the sandbox.
- **B-287 (core-0-9-1 D-6 A).** `lib/hawthorne/lead-result.schema.json` no longer has a `$schema` line. Claude Code
  2.1.358 refuses that line, so 0.9.0 couldn't start a lead session there. A run approved under 0.9.0 stays approved.

**New false refusals** (accepted, because the guard fails closed). 0.9.0 ran each of these lines, and 0.9.1 exits 2. A
step that needs one belongs in a script file. ADAPTER.md states the rules behind them.
- A key in braces that sets nothing: `grep -E '{PROTECTED_TESTS,x}' f`, `jq '{a, SPECS_DIR}' f`.
- A key, a blank and an expansion, or `-- KEY`, on a line with a subscript, a glob like one, a substring or `]=`:
  `ls x[0-9]; echo PROTECTED_TESTS $e`, `ls x[0-9]; grep -- PROTECTED_TESTS f`, `echo ${x:0:3}; echo PROTECTED_TESTS $e`,
  `a=([0]=1); echo PROTECTED_TESTS $e`.
- A split key's anchor with an `=` later: `grep -q '^BASE_'BRANCH'$' f || X=1`.
- On a line with arithmetic, `++` or `--` before an expansion and later a key: `((n = 1)); echo --${e}PROTECTED_TESTS`.
  Also a key after `$name` and quote marks there: `((n = 1)); echo "$e"PROTECTED_TESTS $e`.
- A `${ }` holding a colon that reads as a substring, in a default or a trim:
  `echo ${URL:-http://x}; echo PROTECTED_TESTS $e` (or with `grep -- PROTECTED_TESTS f`), and the same after
  `echo ${x##*:}`, `echo ${x%%:*}` or `echo ${x/:/-}`.
- A declaration word touching an expansion, brace group or redirection, or `let` after `$name` and quote marks, in
  plain text: `echo export$X; echo PROTECTED_TESTS $e`, `echo readonly>out; echo PROTECTED_TESTS $e`,
  `echo $e"let"; echo PROTECTED_TESTS $e`, `echo ${readonly}; echo PROTECTED_TESTS $e`.
- A declaration word directly before a `,` or `}`: `cp {local,x} d; echo PROTECTED_TESTS $e`.
- A variable named after a declaration word counts as the word (B-292; ADAPTER.md doesn't name this one):
  `cp "$local" "$remote"; echo SPECS_DIR $e`, `cp "$local" "my dir/$x"; echo SPECS_DIR $e`.
- A quoted declaration word in plain text: `grep "export;" *.ts; echo PROTECTED_TESTS $e`,
  `grep "declare" "my dir"/*; echo PROTECTED_TESTS $e`, `echo $a"export" A=" "* -i; echo PROTECTED_TESTS $e`.
- A declaration whose first non-option word isn't plain, or a glob or expansion in a `name=` word before another such
  word: `export "A=1"; echo PROTECTED_TESTS $e`, `export ~x; echo PROTECTED_TESTS $e`,
  `declare -p zz?; echo PROTECTED_TESTS $e`, `grep 'export ' f; echo PROTECTED_TESTS $e`,
  `export A=* B=$x; echo PROTECTED_TESTS $e`, `export A="a b*" B=$x; echo PROTECTED_TESTS $e`.
- An integer declaration or `export $e`, then a harmless key, a blank and an expansion:
  `declare -i n=1; echo PROTECTED_TESTS $e`, `export $e; echo PROTECTED_TESTS $e`.
- A key after a closed brace group in the same word, or a group and a key after a nested expansion:
  `ls {a,b}/PROTECTED_TESTS`, `echo "$(dirname "$0")"; echo {a,b} PROTECTED_TESTS`,
  `echo $[a[0] + 1] {a,b} PROTECTED_TESTS`.
- In a `$'..'`: `printf $'\nPROTECTED_TESTS=x\n' >f`, `printf $'\nlet\n'; echo PROTECTED_TESTS $e`,
  `printf $'a\0b'; echo PROTECTED_TESTS`.

0.9.0 refused these already, and 0.9.1 still does: `grep "PROTECTED_TESTS$x" f`,
`printf '%s\n' PROTECTED_TESTS"$x-tail"=value`, `echo SPECS_DIR$1`, `grep -q '^BASE_BRANCH$' f && echo 'done'`,
`grep 'PROTECTED_TESTS\s' f` and `grep "PROTECTED_TESTS${s}=x" f`.

**Tests:** `tests/fixtures/guard-0-9-0-config.sh` (new: a frozen copy of 0.9.0's guard),
`tests/test-hawthorne-lead-result.sh` (changed: it no longer demands the `$schema` line),
`tests/test-hawthorne-lead-schema-0-9-1.sh`, `tests/test-release-check-scratch-0-9-1.sh`,
`tests/test-verify-guard-holes-0-9-1.sh`, `tests/test-verify-guard-property-0-9-1.sh`,
`tests/test-verify-guard-r1-0-9-1.sh`, `tests/test-verify-guard-r2-0-9-1.sh`, `tests/test-verify-guard-r2b-0-9-1.sh`,
`tests/test-verify-guard-r3-0-9-1.sh`, `tests/test-verify-guard-r3b-0-9-1.sh`, `tests/test-verify-guard-r4-0-9-1.sh`,
`tests/test-verify-guard-r5-0-9-1.sh`, `tests/test-verify-guard-r5b-0-9-1.sh`, `tests/test-verify-guard-r6-0-9-1.sh`
and `tests/test-verify-guard-r6b-0-9-1.sh` (the others new).

**Known limits** (accepted for 0.9.1)

The `EXTRA_FAST_CMD` guard is a check on a repo's own config line, not a boundary. Each line below that sets a key runs
on 0.9.1, as on 0.9.0:
- A key name that an expansion builds: `env {PROTECTED,X}_TESTS=x`, `env PROTECTED_{TESTS,X}=x`.
- A key set with no operator the guard can see: `read`, `printf -v`, a nameref.
- A name, word, operator or option that an escape or expansion spells (B-282): `export PROTECTED_TE$'\0zz'STS=x`,
  `dec${e}lare -i y`, `let $'\x2b\x2b'KEY`, `g='* -i'; command declare zz=$g y`.
- An expansion inside an operator (`((+${e}+KEY))`, `((KEY +${e}= 5))`), a subscript after a name that ends in an
  expansion (`test -v "${n}[KEY $OP 5]"`), and the variables that are integers without a declaration
  (`RANDOM="KEY $OP 5"`, `OPTIND=..`) (B-283).
- A brace group after a key is cut at an expansion's closing brace (`export KEY{${e}=x,}`), and `eval` can join quoted
  pieces into a group (B-284).
- A quoted blank in a `name=` word inside an `eval` string hides a later `-i`:
  `eval 'command declare zz=" "* -i y'` (B-289).
- When a quote nested in a quoted expansion, or a `\'` in `$'..'`, comes earlier on the line, a quoted blank (B-290),
  `;` (B-291) or `&` (B-294) in a `name=` word hides a later `-i` the same way. ADAPTER.md names the blank and the `;`.
- A declaration word held by a variable with another name isn't read: `d=declare; "$d" ..` (B-293).

The shell guard, the run's guard and the test guard are 0.9.0's. `tools/release-check.sh` still takes a `TMPDIR` that
holds a dot as it is.

From 0.9.0, unchanged:
- The run overlay's guards:
  - The list of ask-covered rules comes from the dry run, so a rule added with `--add` that an ask rule covers isn't in
    it, though under `allow` the gate approves it.
  - The lint's message for an overlay 0.8.3 wrote names no missing field.
  - Only the gate checks for a settings file it can't read, or whose ask rules it can't extract. The dry run, `--add`
    and the lint miss such a file's rules, deny rules included.
  - An executable guard that can't start (exit 127) or that crashes passes every rule in the overlay check: only exit 2
    refuses.
  - Ask rules are matched against the command text, so `timeout 60 npm test` isn't matched by one on `npm test *`.
  - A comment in `hooks/hawthorne-guard.sh` still says a timeout lets the call through.
  - `hawthorne lint-overlay` run by itself doesn't load the run, so it can refuse a campaign overlay's `moab` rules that
    `approve`, `start` and `resume` pass.
  - Under `refuse`, an ask rule without a trailing ` *` that holds both a backslash and a tab is missed, and so are the
    ask rules of a settings file that is a symlink the gate can't follow.
  - At the dry run, `--add` and the lint, a deny or ask rule holding a literal tab isn't matched, and an adapter list
    past 64 KB reads as empty when bash can't write a temp file.
  - No test fails when the gate's check on its list of settings files is removed.
  - An `OVERLAY_STAR_PREFIXES` item that holds a `*` matches nothing, and health doesn't say so.
  - The gate hook has no `onFailure`: a gate that fails gives no answer, which in a run is a denial.
  - The lint checks the core's rule list once per rule, so its cost grows with the overlay (B-166).
- The approved copy and per-session checkpoints:
  - Nothing checks whether the user's own sandbox write list reaches `~/.local/state/<KIT_NAME>/`.
  - Old copies are never removed.
  - `--new-overlay` shows the allow rules that changed, not a changed scope, budget or sandbox block.
  - A run that stops on a failed check before its first session may finish before `start` sees it alive (read from the
    code, not seen in a test).
  - A run started by 0.8.3 has no copy until it is resumed under 0.9.0 or later.
  - Only the overlay is compared before each session; a changed scope is refused at the next `resume`.
  - A lead that writes a later `.segment_started` into the run file can outlast the time budget.
  - A stop asked for between two lead sessions starts one more session.
  - The hooks and supervisor write `gate.log` and other files in `.agent/hawthorne/` through a symlink the lead can
    make.
  - `--new-overlay`'s diff doesn't strip the C1 control characters.
  - A campaign stage whose time is used up is told to run `hawthorne resume <run> --budget 2h`, which refuses for a
    stage, and `moab resume` has no `--budget`.
  - `moab`'s preflight puts `.budget.days` from campaign.json into bash arithmetic (by reading only).
  - `start` trusts the approval in the run file it is given; a run file forged under a new id is caught by `resume` only.
- Pinned locked edits:
  - The planner doesn't write the table; the lead writes it at prep.
  - A pinned file is open all night to every agent of the run.
  - The test guard covers Edit and Write only, so a Bash edit of a locked or pinned test isn't seen.
  - The shell guard's message for a refused snapshot rewrite still names `.agent/allow-test-edits`, which a run ignores,
    and `kit-info health` still WARNs when `WEAKENED_FILES` doesn't list that file.
  - In a workspace, the override is looked for in the main checkout only, and `--check` notes need
    `CHECK_WORKSPACE_REPOS=on`.
  - "Tests locked since plan.md was last committed" prints only when plan.md is read from a branch, never in a
    workspace, and it compares commit dates, so a test committed on a side branch and merged later isn't listed.
  - The guard doesn't check that the approved copy belongs to this checkout or run.
  - The guard blocks a pinned file when it can't be sure of the repo's name: a workspace reached through a symlink or
    inside another one, a kit marker file below the root on the way to the file, or a repo at the workspace's root.
  - A lead can take a test out of the lock without a pin: by moving, removing or hiding the kit's directory, by making a
    git repo inside the tests directory, or through a link outside a workspace. The repros ran the hooks only.
  - Three odd layouts open an unpinned locked test through a pin: a repo whose `.git` is a file naming the pinned repo;
    a marker above the workspace beside a linked worktree and a pinned repo named like the workspace; and a file named
    as the pinned one plus a newline.
  - `hawthorne start` doesn't print the pinned rows, so a row added between `approve` and `start`, with a new hash, is
    shown by no command; the overlay's allow rules have the same gap.
  - In a workspace, a marker file an agent writes below the root with `PROTECTED_TESTS=none` switches the test lock off
    for the repos under it.
  - Some spellings of the table read as nothing pinned (two spaces after `##`, `###`, an indented heading, rows without
    a leading `|`), and a table quoted in a code fence counts as the real one.
  - The test guard misses an edit through a link that sits in another git repo inside the checkout.
  - `init` accepts a pin that can never match, and a table over 1 MiB passes `start` and unlocks nothing.
  - Printed rows keep two-byte C1 control characters and Unicode direction marks.
- The morning report:
  - An action script whose mtime the night set back isn't listed.
  - A CLI that lists `--json-schema` but rejects it fails the session at launch (B-223).
  - A spec's notes show only when the spec has a Morning actions section.
  - R20 of core-0-9-0-report holds only for templates without `unit-step:` or `spec-step:` lines.
  - The lead's structured result is its own claim, recorded and reported only. A task id is capped at 200 characters.
  - The stream's last result event is read twice.
  - `{{NOTE_lower}}` renders as literal text and exits 0.
  - Where `--json-schema`'s result sits in a stream-json event is unprobed.
  - `tests/test-review-r2-0-9-0-report.sh`'s unlinked-file case races a background cleaner.
  - Under uutils `timeout`, a `kit_review_units` that ignores TERM leaves its child running.
  - A template `note:` line starting `#`, `>` or `~~~` is wrapped in parentheses inside unit blocks.
- Metrics and the estimate:
  - Attended wall time isn't estimated, and attended work isn't measured per task.
  - History is this repo's only. A renamed or moved checkout loses its attended history, and two paths that differ only
    outside A-Z, a-z and 0-9 share it.
  - Codex sessions aren't read, `review_minutes` and `escaped_defects` are only filled by the user, and the estimate
    isn't wired into the planner or `/hawthorne prep`.
  - The pooled per-point fallback with no M history, and an empty session id, have no direct test (B-237).
  - `tests/test-metrics-review-r1-0-9-0.sh` and three other locked test files pass `$rc` as the wanted exit code, so
    those checks can't fail (B-232).
  - In a partly-timed run an untimed done task counts as 0 minutes (B-233); an unreadable `.agent/hawthorne` or
    transcript directory reads as empty (B-234); and a live run's stream with no events yet, when it is the only one,
    makes `streams` "not recognised" (B-235).
- Notifications, Stack bullets and spec approval:
  - A read-only `.agent/notify/` sends without the log; one that can't be created sends without the dedupe or the log.
  - A killed sender can leave `.agent/notify/lock`, after which sends wait 2 s and go unlocked, and a second push of the
    same kind behind a slow sender can duplicate. `.agent/notify/log` grows without bound.
  - The hook writes `.agent/notify/log` wherever it is installed with `NOTIFY_ACTIONS` set.
  - `moab preflight` doesn't create the branch of a spec stacked on another spec of the same stage.
  - The Stop hook's "Your turn" push and the test guard's "Test edit needs your OK" push are now v0.10.0's (B-272,
    core-0-9-1 D-2 A).
  - A permission prompt inside a Hawthorne run may push "Approval needed".
  - `CLAUDECODE` is a hint, not a boundary, and `kit-status mark <slug> approved` doesn't check it.
- The Stop gate:
  - A workspace whose own path ends in a newline isn't gated.
  - `av_coverage`, the stacks loops in `lib/verify/workspace.sh` and `diff.sh`, and the policy-file loop in
    `lib/kit-common.sh` don't check for bash failing to feed them, which could drop files or deny rules (read, not
    reproduced).
  - Other readers of `kc_repos` ignore its status, so a failed list reads as a short one, and other loops read repo
    names in the caller's locale.
  - A `DIFF_CMD` that reads stdin would drop the remaining repos from the change report, and `diff_render` ignores a
    file list it can't read back.
  - Workspace repo names print as they are, control bytes included, and bytes 0x80 to 0x9f aren't escaped.
  - Lines that stack modules write, and dependency lines, aren't escaped, and neither is a backtick or other markdown
    in a name. A repo path holding a newline isn't supported by `kit_list_repos`, so its changes can pass the Stop
    gate. The pipeline status checks ran on bash 5.3 only.
- The installer:
  - The next install that works replaces `pending/`, saved edits included.
  - After an install that failed past the swap, the next can list the kit's own changes as local edits. A saved
    directory that clashes with a new edit makes each install refuse until it is moved.
  - An edit made while the installer runs isn't saved; neither is a mode-only change, an empty directory or a special
    file. An edited `rules/*.md` is saved without a diff.
  - A kit's link replaced by a file holding `symlink:<its target>` isn't saved, and an install stopped between its two
    moves leaves the old `INSTALL_HOME` beside the new one.
  - GNU diffutils before 3.4 fails on an edited binary file, which refuses the install. The `shasum` fallback was checked
    on Linux only.
- The bounded row, `moab close` and `kit-status`:
  - Claude Code may remove the newline after `old_string` when `new_string` is empty, so a file already changed outside
    the guard can slip by one newline (from memory, not checked).
  - `base_ref` returns a bare branch name, and git resolves a tag of the same name first (read, not reproduced).
  - A source written in backticks in a `sum lines:` cell matches nothing, and a bounded row for a file that isn't on the
    base branch doesn't bound it. A `change` cell that nearly starts `sum lines:`, such as `Sum lines:`, reads as a
    whole-file row.
  - A closed campaign's name reused after its archive is moved can take a new follow-up as filed.
  - The hawthorne and moab skills still name four journal kinds, so a night's lead doesn't learn of `follow-up`.
  - A `(B-<n>)` on a wrapped second line of a tasks.md row isn't seen, and the backlog line doesn't mention an untagged
    task that waits only on a backlog row.
- A second-opinion command can still wait on an open stdin (B-124).

## 0.9.0 (2026-12-24)

A minor release of eight specs: the run overlay's guards (core-0-9-0-overlay), the approved overlay copy and per-session
checkpoints (core-0-9-0-approve), locked test edits a plan pins (core-0-9-0-locked), the morning report
(core-0-9-0-report), the metrics report and run estimate (core-0-9-0-metrics), action-notify, `Stack:` bullets and spec
approval (core-0-9-0-notify), the Stop gate follow-ups (core-0-9-0-gate) and the small fixes (core-0-9-0-fixes).
[MIGRATION.md](MIGRATION.md) has the section `## 0.8.3 to 0.9.0`, with each key, its default and the steps.

The interface it adds or changes:
- 4 new adapter keys, each defaulting to 0.8.3's behaviour: `OVERLAY_STAR_PREFIXES` (empty), `OVERLAY_RULE_REFUSE`
  (empty), `OVERLAY_ASK_RULES` (`allow`) and `NOTIFY_ACTIONS` (empty).
- `GUARD_HOOK` changes kind, from a single value to a list a kit adds to.
- One changed default: `SECOND_OPINION_ASK_CMD` is now `codex exec --skip-git-repo-check "<prompt>"` (B-137). A kit that
  sets its own value keeps it.
- One new adapter.sh function, `kit_review_units`.
- New commands, verbs and flags: `hawthorne start --per-session N`, `hawthorne resume --per-session N` and
  `--new-overlay`, `moab start --per-session N`, `moab resume --per-session N` and `--new-overlay`, plan.md's
  `## Pinned locked edits` table and its `sum lines:` rows, `hawthorne spec <slug> note <KEY>`, `hawthorne task ... park
  ... --branch <b>`, the `{{NOTE_<KEY>}}` template prefixes and the `unit-step:` and `spec-step:` lines, `kit-metrics
  report`, `kit-status estimate`, `kit-status mark <slug> approved`, the `- Stack: <a> on <b>` bullet, the
  `action-notify` hook and `moab journal <campaign> add follow-up`.

An overlay that 0.8.3 wrote must be prepared and approved again (`hawthorne overlay`, then `hawthorne approve`).

**The run overlay's guards (core-0-9-0-overlay)**

What a run's overlay may hold is narrower where a kit asks for it, and the run guard fails closed. With the new keys
unset, these differ from 0.8.3:
- An overlay 0.8.3 wrote must be written and approved again.
- A run may file backlog entries, so the dry run has one more row and the overlay one more rule.
- `hawthorne overlay` lists the allow rules the user's ask rules cover, when there are any.
- A kit with two `GUARD_HOOK` lines gets both guards asked; 0.8.3 used the last.
- `kit-info --json` gives `GUARD_HOOK` as an array.
- A `GUARD_HOOK` that names a directory, or that can't be read (a bad `{{KEY}}` reference), refuses every rule; 0.8.3
  passed every rule.

**Changed: the run guard blocks on failure (B-71; R19, R20)**
- The overlay sets `"onFailure": "block"` on `hawthorne-guard.sh`'s hook object, and on no other hook. A run guard that
  can't start, crashes or times out now blocks the call; before, the call went through and only the sandbox stood.
  This needs Claude Code v2.1.295 or later: an older one ignores the field, and behaves as before. Checked on Claude
  Code 2.1.352 with a hook whose command doesn't exist: the call was blocked, and without the field it ran (design.md,
  Probe).
- The lint refuses an overlay without the field, with another value, or with it on another hook, so `hawthorne approve`,
  `start` and `resume` refuse an overlay that 0.8.3 wrote. Run `hawthorne overlay` and `hawthorne approve` again.

**New: two adapter keys that narrow what an overlay may hold (C-31; R1 to R8)**
- `OVERLAY_STAR_PREFIXES` (list, default empty): command prefixes, matched word for word. Once it holds one, a rule may
  end in ` *` only after one of them: `npm test` lets through `npm test *` and `npm test --ci *`, not `npm tester *`.
- `OVERLAY_RULE_REFUSE` (list, default empty): EREs. A rule whose body matches one is refused. It applies to rules
  only: a matching command still runs sandboxed when no rule covers it.
- Both apply at the dry run (REFUSED, left out of the overlay), at `--add` and in the lint. Neither applies to the
  core's own rules (git, the verify command, `kit-status`, `hawthorne`, and `moab` in a campaign), so a kit can't stop a
  run from committing. They only narrow: nothing 0.8.3 refused passes.
- A bad ERE refuses every rule but the core's, and `kit-info health` FAILs it. So does either key when it can't be read,
  as with a bad `{{KEY}}` reference in one of its lines.

**New: ask rules at prep, and `OVERLAY_ASK_RULES` (C-33; R9 to R15)**
- `hawthorne overlay` now lists each allow rule that one of the user's ask rules covers, with the ask rule and its file,
  and says that tonight the gate approves them without asking. Under the default, nothing else about ask rules changes.
- `OVERLAY_ASK_RULES` (default `allow`, which is 0.8.3's behaviour) can be set to `refuse`. Then the dry run, `--add`
  and the lint refuse a rule an ask rule covers, and the gate denies a command an ask rule matches even when an allow
  rule covers it.
- `refuse` covers the core's own rules too. If your ask rules cover `git commit *`, every commit rule is REFUSED, and
  every task parks at its first commit. Narrow the ask rule or keep `allow`.
- Any other value, an empty one included, is read as `refuse`, and health FAILs it.
- At the gate, an ask rule counts against the command as typed and against the part after `cd <dir> &&`.
- Under `refuse` the gate denies when it can't list the settings files, can't search a settings directory that exists,
  can't read a file that exists, or can't extract the ask rules of one that is valid JSON. A file that isn't valid JSON
  is skipped, as Claude Code ignores it.

**Changed: `GUARD_HOOK` is a list (C-44; R16 to R18)**
- A kit with several guards gives one `GUARD_HOOK` line each. A run's overlay passes only a rule that every guard
  passes. One entry that isn't an executable file refuses every rule, and so does a `GUARD_HOOK` that can't be read.
  Health FAILs each bad entry by name. 0.8.3 used the last line only; a kit with one line naming an executable file
  behaves as before.
- `kit-info --json` shows `GUARD_HOOK` as an array (`[]`, or `["<path>"]`), where 0.8.3 gave a string. `kit-info get`
  and the table read as before for one line.

**New: a run can file backlog entries (B-58; R22, R23)**
- The core's own rules gain `kit-status backlog add *`. No other `kit-status backlog` command gets a rule.

**The approved overlay copy and per-session checkpoints (core-0-9-0-approve)**

A run now works from a private copy of the overlay you approved, checked before every session, and a long night can be
split into several lead sessions. With no new flag, these differ from 0.8.3:
- `start` and `resume` write a file outside the repo, and refuse when they can't.
- `resume` after a re-approval that changed something needs `--new-overlay`.
- A run whose overlay, copy or recorded approval changed stops before its next session.
- `hawthorne start`, `moab start` and `moab resume` refuse a flag they don't know; they ignored it before.

**New: the approved overlay copy (C-32; R1 to R16)**
- `hawthorne approve` records in the run file whether it ran inside Claude Code (`.approved.in_claude_code`). It doesn't
  refuse there. `start` and `resume` print when the approval was given and where.
- `hawthorne start` copies the overlay, byte for byte, to
  `~/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/settings.json`, with a `record.json` beside it that holds
  the approval hash and the copy's sha256. `<key>` is the first 16 hex characters of the sha256 of the main checkout's
  path. The three levels from `approved/` down are mode 700, and the files 600. `XDG_STATE_HOME` isn't read.
- `start` refuses, naming the path, when the copy can't be written or doesn't read back, when `HOME` is empty or not
  absolute, or when a directory from `<KIT_NAME>` down is a symlink.
- Every lead session runs with `--settings` on the copy. Before each one the supervisor checks the copy against its
  record, the record against the run file's approval, and the live overlay against the copy. If a check fails, no
  session starts: the run stops with reason `other`, and the report names the check.
- The gate answers from the copy, whose path it gets in `HAWTHORNE_APPROVED`. While that is set, even to nothing, a file
  that isn't one readable JSON object denies every request. Unset, the gate reads the live overlay, as in 0.8.3.
- `hawthorne resume` refuses when the live overlay or the approval isn't the one in the copy and its record. With
  `--new-overlay` it prints the allow rules added (`+`) and removed (`-`), and takes the approved overlay.
- `hawthorne resume --budget` checks the copy and its record before it adds time, then records the new approval hash. It
  never copies the live overlay again.
- A run with no copy (one started before 0.9.0) gets one at `resume`. When another run of the same repo has a copy, that
  needs `--new-overlay`, which then prints every allow rule as added (D-6 A).
- For a campaign stage, a refused resume names `moab resume <campaign> --new-overlay`.

**Fixed: the supervisor no longer evaluates what the lead wrote (review r1, finding 1)**
- A run's lead can write the files in `.agent/hawthorne/`. The supervisor put the text of `stop.grace`, and of numbers
  in the run file, into bash arithmetic, which runs a command hidden in them, outside the sandbox. 0.8.3 and earlier
  have this too. Now `stop.grace` must be digits, and the supervisor checks each run-file number where it uses it. It
  also resets one that is missing or out of range to a safe default, around each session and before the report. A budget
  that isn't a number becomes 0, which stops the run. The report's own two lines are fixed in this release too (B-180,
  in the morning report's block below).

**New: per-session checkpoints (C-39; R17 to R24)**
- `hawthorne start --per-session N` starts a fresh lead session after every N tasks that end done or parked. It is off
  by default. `resume` takes it too: `0` turns it off, and without the flag the run keeps its value.
- Past N, `hawthorne next` answers `{"action": "checkpoint", "finished": <count>, "then": "<what to do>"}` in place of a
  `task` or a `spec`. A stop comes first. With no session going it never answers `checkpoint`.
- The supervisor notes `checkpoint after <n> tasks; starting a fresh session`. A checkpoint never counts towards the
  three stalls that stop a run, and it resets the count.
- The hawthorne skill says what the lead does at a checkpoint.

**Changed: Moab passes the flags on (R25, R26)**
- `moab start` and `moab resume` take `--per-session N`, and `moab resume` takes `--new-overlay`. Hawthorne checks the
  values. When `moab resume` has no stopped stage to continue, it says that the flags weren't used.

The run file gains `.approved.in_claude_code`, `.per_session` and `.finished_at_launch`. None of the three is part of
the approval hash, whose inputs they leave unchanged.

**Locked test edits a plan pins (core-0-9-0-locked)**

A plan can now name the locked tests a night may change, and a run unlocks those files and no others. The blanket
override `.agent/allow-test-edits` no longer works in a run. With no table in plan.md, these differ from 0.8.3:
- `hawthorne preflight` and `init` refuse while `.agent/allow-test-edits` exists. `start` and `resume` do too, whether
  or not the kit's `WEAKENED_FILES` lists it.
- In a run, the test guard and the shell guard's snapshot rule ignore that file.
- `hawthorne questions` and `kit-status --check` can print new lines about locked tests (below). `--check`'s exit code
  doesn't change.

**New: pinned locked edits (B-136; R1 to R8)**
- plan.md may hold one table, anywhere after the header. `file` is relative to the repo (in a workspace, to the
  workspace root), and `task` is an id of the plan's `## Task index`:

  ```
  ## Pinned locked edits

  | file | task | change |
  |---|---|---|
  | `tests/test-contract.sh` | T2 | line 131's expected message gains the built-in refusal's wording |
  ```

- `hawthorne init` reads the table from the same plan.md as the verify commands, stores it as `.pinned` in the run file,
  and prints the rows. `hawthorne overlay` prints them again before it asks for approval, `hawthorne approve` prints
  them after its "approved:" line, and `resume --new-overlay` prints the rows it wrote to `pinned.json`. Control
  characters in a printed row show as `?`. `init` refuses, and writes no run file, when a row has an empty cell, a
  `file` that is absolute or holds `..`, a glob character or a control character, a `change` holding a control character
  (a tab is fine), or a task the plan doesn't have. It also refuses a table it would otherwise read only in part: a
  heading that begins `## Pinned locked edits` but isn't exactly it, an indented `|` line in the section, a CRLF plan.md
  that holds the section, and a plan.md with a NUL byte that holds the section.
- The approval hash covers the rows. With nothing pinned the hash is what it was in 0.8.3.
- `hawthorne start` and `resume` read the table again and refuse when it isn't the one that was approved:
  `refused: plan.md's pinned locked edits for <slug> changed after the run was prepared. Prepare it again:
  /hawthorne prep <slugs>`.
- When a run pins something, `start` and `resume` write the rows as `pinned.json` beside the approved copy of the
  overlay (mode 600), and the copy's `record.json` gains `pinned_sha`, its sha256. Before each session the supervisor
  checks the file against the record. A run that pins nothing has neither, and a `pinned.json` there fails the check
  (D-2 B). A failed check stops the run with reason `other`, and the report names the file.

**Changed: the test guard in a run (B-136; R9 to R14)**
- While `HAWTHORNE_APPROVED` is set, as it is in a run's sessions, a locked test can be edited only when `pinned.json`
  beside that approved copy names exactly that file. The block says
  `It isn't pinned for this run: plan.md's ## Pinned locked edits names the files a run may change.`
- Anything the guard can't read or trust there counts as "not pinned": a path outside
  `~/.local/state/<KIT_NAME>/hawthorne/approved/`, a missing, malformed or oversized (over 1 MiB) `pinned.json`, or a
  link. It blocks the locked test and leaves every other edit alone.
- A pin opens the lock on existing tests only. An edit under `VERIFY_STAMP_TRUSTED`, a vendored path's question and a
  crashed `kit_test_globs` get the answer they got before.
- Outside a run nothing changes, the override included.

**New: flagging a locked test nobody pinned (B-50; R17 to R19)**
- `hawthorne questions <slug>` lists, for each task not yet done, the existing tests on its `- owns:` bullet that the
  table doesn't pin to that task, under `<slug>: tasks that own a locked file plan.md doesn't pin`.
- It also lists tests the base branch gained after plan.md's last commit, under `<slug>: tests locked since plan.md was
  last committed`.
- `kit-status --check` gives a note for each file of the first kind: `<task> owns <file>, a locked test plan.md doesn't
  pin`.

The run file gains `.pinned`, part of the approval hash when it isn't empty; `record.json` gains `pinned_sha`, and
`pinned.json` sits beside it, both only when something is pinned.

**The morning report: run notes, wip branches, review units (core-0-9-0-report)**

The morning report reads every run-file number through `hw_int`, shows the lead's notes, wip branches and action
scripts, and repeats a template's review-unit steps from an optional kit function. Without notes, wip branches, changed
action scripts, `kit_review_units` and a CLI with `--json-schema`, the report is byte-identical to 0.8.3's (R32).

**Fixed: run-file numbers in the report (B-180; R1 to R3)**
- `gate_lines_at_start`, `budget_seconds` and `used_seconds` go through `hw_int`, so a value that isn't 1 to 10 digits
  counts as 0 and no array subscript runs a command substitution, outside the sandbox. This was the last known way
  around the approved copy; 0.8.3 has it too.
- `hw_duration` prints `?` for anything but a whole number of seconds.

**New: run notes (C-34; R4 to R10)**
- `hawthorne spec <slug> note <KEY> --text <t>|--text-file <f>` records a note; the same key replaces it. Refused (exit
  2, run file unchanged): a key outside `[A-Z][A-Z0-9_]{0,31}`, empty or over-200-character text after cleaning, a spec
  not in the run, a 21st note. Control, C1 and direction characters become a space and newlines are joined.
- Templates take `{{NOTE_<KEY>}}`, `{{?NOTE_<KEY>}}` and `{{!NOTE_<KEY>}}`; `kit-info render` accepts them. The report
  lists each spec's notes under its morning actions.

**New: wip branches (C-34; R11 to R14)**
- `hawthorne task ... park ... --branch <b>` records where unfinished work is committed. Refused: an invalid name, a
  branch no repo of the run has, the ship branch or a base branch. The report shows the branch with the parked task (the
  repo in a workspace, commits ahead of the ship branch), and its cleanup step never deletes it or removes its worktree.

**New: the night's action scripts (C-34; R15 to R18)**
- A file in `ACTIONS_DIR` changed during the run is listed as a step: its header comment as prose and
  `bash <absolute path>` as the block, under its spec when it has a `# spec: <slug>` header, else under its own heading.
  The report says the night wrote it and to read it first, quotes the path, cleans the prose, never runs it, and warns
  when the cleanup removes the worktree holding it.

**New: review units (B-138; R19 to R25)**
- Optional `kit_review_units <slug> <ship> <base>` (ADAPTER.md). `unit-step:` repeats per unit and `spec-step:` prints
  once per spec, after the per-repo steps in a workspace. Undefined or exit 3: 0.8.3's output. No lines: the report says
  none is left. Anything else, a bad line or the 10 s timeout: the report says the units couldn't be read.

**New: the lead's structured output (B-74, +1 review; R26 to R31)**
- When the CLI's `--help` lists `--json-schema`, each lead session gets the core's result schema (`outcome`, `summary`,
  `tasks`). The supervisor records the result per session (or `none`) and the Timeline lists them, only when at least
  one exists, and says when a session's outcome disagrees with the run file. The run file stays the only authority
  (R29).
- D-1 A: on a CLI without the flag the session starts as 0.8.3's and the run file records `json_schema: "off"`.

The hawthorne skill's text now tells the lead about these verbs: `park ... --branch`, `spec ... note` and the
`# spec: <spec>` header of an action script (core-0-9-0-report D-2 A, applied for this release, D-1 A).

**The metrics report and run estimate (core-0-9-0-metrics)**

Two read-only verbs read this repo's Hawthorne run files and streams, `METRICS_FILE` and Claude Code transcripts.
Neither writes anything. `kit-metrics log` and `show` are byte for byte as in 0.8.3 (R11).

**New: `kit-metrics report [--since D] [--json]` (IA-7; R1 to R11)**
- Prints six sections as markdown tables: `## Hawthorne runs`, `## Tasks by size`, `## Tokens and cost by model`,
  `## Attended sessions`, `## Reviews` and `## Unreadable`. `--json` prints one object with the keys `runs`, `sizes`,
  `models`, `attended`, `reviews` and `unreadable`, with the same numbers (D-2 A). An empty section prints a
  "no ... yet" line.
- `--since D` (`YYYY-MM-DD`) drops runs by their `created` date, attended sessions by their start date and
  `METRICS_FILE` rows by their `date`. A bad date, an unknown flag or an extra argument exits 2 with nothing on stdout.
- Exit 0; 1 when not in a kit-enabled repo or workspace; 2 usage; 3 when a source isn't recognised (it has files and
  none can be read), after printing everything it could read.
- Only numbers and a few checked names reach the output (R2): model ids matching `^[A-Za-z0-9._:-]{1,80}$` (else
  `other`), campaign, stage and spec names matching `^[A-Za-z0-9._-]{1,64}$` (else `?`), and dates. Never prompt,
  message or tool text.
- A value read from a file never reaches shell arithmetic, an array subscript or `eval` (R3). Only JSON numbers inside a
  bound count. An unreadable record is skipped and counted under `## Unreadable`: a run file that is empty or not JSON,
  a malformed `rate_limit_info` (not an object, or a seven-day `utilization` that is present but not a number from 0 to
  1; one without a seven-day window is fine), a stream file that can't be read, a transcript `grep` can't read, a
  `METRICS_FILE` that can't be read, whose header isn't `kit-metrics`' eleven fields or whose row has another field
  count. One bad record never drops another source's records. A task `size` other than S, M or L reads as none (M in the
  estimate).

**New: `kit-status estimate <slug> [--budget D] [--json]` (IB-10; R12 to R17)**
- Prints time, dollar and seven-day-limit ranges for the tasks left, per run mode (attended, Hawthorne, Moab), under a
  basis line ("based on N finished tasks over M nights in this repo, first to last"), then a recommended mode and its
  reason. `--budget` is a night's length (`8h` by default, `90m`, `1h30m`); the output names it. `--json` prints one
  object, also when nothing is left (`"nothing_left": true`); markdown then prints "nothing left to estimate".
- Exit 0, including "too little history" and "nothing left to estimate". Exit 2 for an unknown spec, a bad `--budget`
  (0, `08h`, `x`, a group over 6 digits), an unknown flag or argument, or outside a kit repo.
- `KIT_STATUS_NOW` fixes the clock, so the same input prints the same output twice (R17).

**Action-notify, Stack bullets and spec approval (core-0-9-0-notify)**

Claude Code's Notification hook can push the user only when they have an action, Hawthorne sends one halftime push, a
stage can stack one spec on another, and `kit-status set` no longer lets an agent approve a spec. With `NOTIFY_ACTIONS`
unset and no `Stack:` bullet, nothing new is sent and nothing new runs (R11, R22).

**Changed: spec approval is the user's (FB-5, B-24; R1 to R6)**
- While `CLAUDECODE` is set, `kit-status set <slug> phase approved` and any step out of `drafting` are refused with
  exit 2. Nothing changes, and the message gives the user's command (D-2 A). A human phase is still refused first, with
  its own message.
- `kit-status mark <slug> approved` is the user's step. It sets the phase to `approved` and records `by: "mark"`. Past
  `approved` it refuses with exit 2 and points to `kit-status mark <slug> phase <p>`.
- The next action for a spec in `drafting` still starts "read the spec and approve it" and now names `kit-status mark
  <slug> approved` as the user's step.
- With `CLAUDECODE` unset, `set phase` behaves as in 0.8.3 for every phase (R4).

**New: `Stack:` bullets (K-11, B-23; R7 to R10)**
- A stage bullet `- Stack: <a> on <b>` makes `moab prep` pass `--from <a>=<b's branch in this stage>` to `hawthorne
  init`. `moab lint` refuses it unless `<a>` and `<b>` are both in the stage's `Covers`, differ, `<b>` comes before
  `<a>` in `Covers`, `<a>` is stacked only once in the stage, and the bullets hold no cycle. With `--stack`, the bullet
  wins for `<a>`.
- A stage with no `Stack:` bullet gets the same arguments as in 0.8.3 (R9). The campaign template shows the bullet in a
  comment.

**New: action pushes (IA-14, B-27; R11 to R18, R21)**
- New adapter key `NOTIFY_ACTIONS` (default empty, layer kit). Set it, for example to `on`, to turn the new pushes on.
- New hook `action-notify` (`hooks/kit-notify.sh`): event `Notification`, matcher
  `permission_prompt|elicitation_dialog|agent_needs_input|auth_storage_failure`, timeout 30, needs `NOTIFY_ACTIONS`. It
  sends "Approval needed [tag]", "Input needed [tag]" or "Sign-in needed [tag]". Any other type, `idle_prompt` included,
  or input it can't read, sends nothing. It always exits 0 and prints nothing.
- The push goes to the heartbeat's notifier as one JSON line with `message`, `cwd` (`/<tag>`), `kind` and `priority`
  (`high` for an action, `min` for information). The message is a fixed text with only the tag and counts filled in:
  never a repo name, path, branch, task text or Claude's message. The heartbeat's line is unchanged.
- The tag is the first line of `.agent/notify-tag` in the main checkout when it is 1 to 12 of `a-z`, `0-9` and `-`.
  Otherwise it is a word from a fixed list, chosen by the main checkout's path, so every worktree of a repo
  gets the same word.
- The same kind from the same repo within 30 minutes is dropped. Every send, drop and failure is one line in
  `.agent/notify/log`. A symlink at `.agent`, `.agent/notify`, the log or `.agent/notify-tag` counts as absent, so a
  cloned repo can't make the hook write or read a file outside it: the push still goes, without the log unless only
  `notify-tag` is a link. A symlinked `.agent` or `notify-tag` makes the tag the word from the list.

**New: Hawthorne halftime (IA-14; R19)**
- With `NOTIFY_ACTIONS` set, the supervisor sends "Hawthorne halftime [tag]: <done>/<total> done, <parked> parked" once,
  when used time first reaches half the budget, or spend first reaches half of `max_usd` when that is set. It records
  `halftime_sent` in the run file and leaves one run note, whatever happened. A run that stops before halftime sends
  none. The heartbeat and the stop push are unchanged.

D-1 A: this release lands the sender, the Notification hook and halftime. The Stop hook's and the test guard's pushes
are 0.9.1's. D-2 A: both `set phase approved` and any step out of `drafting` are refused while `CLAUDECODE` is set.
D-3 A: the user made the locked edits on the stage branch at the check-in.

**The Stop gate follow-ups (core-0-9-0-gate)**

The verify stamp and the Stop gate's change list now agree on every file, and neither can lose a repo or a file without
saying so. For ordinary names nothing moves: the fingerprint is byte-identical to 0.8.3's, so existing stamps still
hold.

**Fixed: a fingerprint that didn't cover every file (B-159, B-162, B-163; R1 to R6)**
- In a workspace, `kit_fingerprint` prints nothing and fails when the repo list fails or is empty. An empty list used to
  hash to a fixed value that every later stamp check matched.
- A repo's directory name is no longer put into a `sed` script. A name such as `a|;d;#` used to drop that repo from the
  fingerprint, so its edits passed the gate.
- A killed `regular_files_z` gives no fingerprint; it used to give one that missed files.
- `kc_repos` reads `kit_list_repos`' output in the C locale, so a repo whose name holds a control byte after an invalid
  UTF-8 byte is no longer skipped. It returns 1 when a repo can't be entered (the others are still listed), when a repo
  that `WORKSPACE_REPOS` matches has a newline in its path, or when its list can't be read.
- `kc_repos` returns 0 whenever it finishes its list (D-1 A), so a non-zero status means a failed list. `kit-info tidy`
  and the other callers that read the status no longer fail when the last match of `WORKSPACE_REPOS` isn't a repo. Under
  `noglob` it returns 1, as in 0.8.3 (D-2 A).

**Fixed: the change list and the fingerprint could disagree (B-161, B-145; R7 to R11)**
- Both apply `FINGERPRINT_EXCLUDE` through one function, to the real name, in the C locale. A pattern that can match a
  newline used to leave a file out of one and not the other, so a change could pass the gate with no verify.
- In a UTF-8 locale, `kc_changed_paths` and `kc_nul_paths` no longer drop a control byte that follows an invalid UTF-8
  byte.

**Fixed: a failed repo or file list read as "nothing changed" (review r1)**
- `kit_changed_source` fails, printing nothing, when the repo list fails, so the Stop gate refuses. It used to pass:
  with `SHELLOPTS=noglob`, a workspace's unverified changes got through.
- `agent-verify` stops at "changed files" when a workspace's repo list fails. A list cut short used to leave repos
  unchecked under a stamp that covered them.
- The same places fail when bash can't create the temp file a long list needs (a full disk, no free file descriptor).
  The loop used to run zero times.

**Fixed: `agent-verify` could check the wrong repo (review r2)**
- In a UTF-8 locale, a workspace repo whose name holds a control byte after an invalid UTF-8 byte was looked up one byte
  short. When a clean repo with that shorter name existed, the changed one was never checked, and the run still stamped
  it.

**Fixed: a repo's directory name could run as a command in `agent-verify diff` (review r1)**
- In a workspace, the change report put the name into a `sed` script, and GNU sed's `e` flag runs a shell command. The
  name is now only text.

**Changed: control bytes in names are printed escaped (B-146; R12, R13)**
- The Stop hook's "Changed (first 5)" lines and `agent-verify diff` (its terminal lines and `change-report.md`, "Changed
  files" and a workspace repo's own name included: D-3 A) write each byte 0x01 to 0x1f and 0x7f of a name as `\x` and
  two hex digits, so a name can't send the terminal an escape sequence. Rules still match the exact name.

**The small fixes (core-0-9-0-fixes)**

**Changed: the default `SECOND_OPINION_ASK_CMD` runs at a workspace's root (B-137; R1 to R5)**
- It is now `codex exec --skip-git-repo-check "<prompt>"`. The old default failed at a multi-repo workspace's root,
  which isn't a git repo. A kit that sets its own value keeps it.
- ADAPTER.md says to keep both second-opinion values one bare command: a redirect, pipe or prefix takes the command out
  of a `sandbox.excludedCommands` pattern like `codex exec *`.

**Added: an install saves your local edits under `INSTALL_HOME` (B-139; R6 to R11)**
- Each install records every file and link under `INSTALL_HOME` in `~/.config/<KIT_NAME>/install-home.sha256`. The next
  one compares before it replaces anything. A file that differs from the record, or isn't in it, is saved under
  `~/.config/<KIT_NAME>/pending/install-home/`, with a diff where the new copy has the same file.
- The summary lists them under "Replaced (local edits saved):". With no record yet (the first install of 0.9.0 over an
  older one), it says it couldn't check.
- If comparing or saving fails, the install refuses and `INSTALL_HOME` is unchanged.
- An install that fails after the swap keeps the edits in `~/.config/<KIT_NAME>/.install-home-edits.*` and names the
  directory on stderr. The next install that works moves them to `pending/`.
- The kit's version of a kept header item under `~/install-home/` goes to `pending/install-home.kit/`.

**Added: a pinned row can be bounded to sum lines (B-51; R12 to R15)**
- In plan.md's `## Pinned locked edits`, a `change` cell of `sum lines: <source>, <source>` lets a run change only the
  sums of those sources in that file. A sum line is `<64 hex>`, two spaces and a name that is the source or ends in `/`
  and it.
- The test guard works out the file an edit would leave and compares it with the base branch. It refuses any other
  changed line, an added or removed line, and any edit whose result it can't work out. An edit that would take too much
  work to check is refused. A file that also has a whole-file row is bounded.
- `hawthorne` refuses a plan whose bounded row has an empty source, an absolute path, `..`, a glob or a control
  character.
- Whole-file rows, the approval hash and `pinned.json` are unchanged.

**Added: `moab close` files later tasks from the journal (B-57; R16 to R19)**
- `moab journal <campaign> add follow-up --text …` is a fifth kind of entry. `moab close` files each one in the backlog
  as a `follow-up`, lists the new ids under "Filed in the backlog" in `final-report.md`, and never proposes one
  as a lesson.
- If one can't be filed, close stops before the archive and says which are filed. Running it again files only the rest.

**Fixed: `kit-status --check` reports both missing lines of a backlog entry at once (B-67; R20)**
- An entry with neither a kind nor a status gives "no kind line" and "no status line" in one run.

**Changed: the next action leaves out rows that live in the backlog (B-73; R21, R22)**
- A ready tasks.md row ending in `(B-<n>)`, whose entry is open or specced, is no longer offered as `/overstreet <slug>
  (start …)`. When only such rows are ready, and nothing is in progress or blocked, the next action is `<slug>: N rows
  in the backlog`, with `next: B-<n> specced in <spec>` when one is specced. N counts every unfinished row of that kind.

**Fixed: the morning report could lose its steps to a cleaned temp file (B-229; R23)**
- `kit_review_units` exiting 3 now gives 0.8.3's steps even when its output file is gone.

**Tests and tooling**
- Tests: new files by spec.
  - core-0-9-0-overlay: `tests/test-hawthorne-ask-rules.sh`, `tests/test-hawthorne-ask-rules-unreadable.sh`,
    `tests/test-hawthorne-guard-hooks.sh`, `tests/test-hawthorne-overlay-narrowing.sh`,
    `tests/test-hawthorne-overlay-onfailure.sh`, `tests/test-hawthorne-overlay-review-r1-0-9-0.sh`,
    `tests/test-hawthorne-overlay-review-r2-0-9-0.sh`, `tests/test-hawthorne-overlay-review-r3-0-9-0.sh` and
    `tests/test-kit-info-overlay-keys-0-9-0.sh`.
  - core-0-9-0-approve: `tests/test-hawthorne-approved-copy.sh`, `tests/test-hawthorne-approved-copy-sessions.sh`,
    `tests/test-hawthorne-per-session.sh`, `tests/test-hawthorne-resume-budget-record.sh`,
    `tests/test-hawthorne-approve-review-r1-0-9-0.sh`, `tests/test-hawthorne-approve-review-r2-0-9-0.sh`,
    `tests/test-hawthorne-session-time-0-9-0.sh` and `tests/test-moab-flags-0-9-0.sh`.
  - core-0-9-0-locked: `tests/test-plan-pins.sh`, `tests/test-kit-guard-tests-pinned.sh`,
    `tests/test-hawthorne-pinned-run.sh`, `tests/test-plan-pins-flag.sh`, `tests/test-plan-pins-review-r1-0-9-0.sh` and
    `tests/test-plan-pins-review-r2-0-9-0.sh`.
  - core-0-9-0-report: `tests/test-hawthorne-report-numbers.sh`, `tests/test-hawthorne-wip-branch.sh`,
    `tests/test-hawthorne-report-actions.sh`, `tests/test-hawthorne-notes.sh`, `tests/test-review-units.sh`,
    `tests/test-hawthorne-lead-result.sh`, `tests/test-review-r1-0-9-0-report.sh` and
    `tests/test-review-r2-0-9-0-report.sh`.
  - core-0-9-0-metrics: `tests/test-metrics-history-0-9-0.sh`, `tests/test-metrics-report-0-9-0.sh`,
    `tests/test-status-estimate-0-9-0.sh` and `tests/test-metrics-review-r1-0-9-0.sh` to
    `tests/test-metrics-review-r4-0-9-0.sh`, with synthetic fixtures under `tests/fixtures/metrics/`.
  - core-0-9-0-notify: `tests/test-notify-actions-0-9-0.sh`, `tests/test-hawthorne-halftime-0-9-0.sh`,
    `tests/test-status-approve-user-0-9-0.sh`, `tests/test-moab-stack-0-9-0.sh`,
    `tests/test-notify-review-r1b-0-9-0.sh` and `tests/test-moab-stack-review-r1b-0-9-0.sh`.
  - core-0-9-0-gate: `tests/test-fingerprint-repos-0-9-0.sh`, `tests/test-changed-exclude-0-9-0.sh`,
    `tests/test-path-print-0-9-0.sh`, `tests/test-gate-review-r1-0-9-0.sh`, `tests/test-gate-review-r1b-0-9-0.sh`,
    `tests/test-gate-review-r2-0-9-0.sh` and `tests/test-gate-review-r3-0-9-0.sh`.
  - core-0-9-0-fixes: `tests/test-second-opinion-default-0-9-0.sh`, `tests/test-install-home-edits-0-9-0.sh`,
    `tests/test-pinned-bounded-0-9-0.sh`, `tests/test-moab-close-followups-0-9-0.sh`,
    `tests/test-status-backlog-rows-0-9-0.sh`, `tests/test-steps-review-units-0-9-0.sh` and
    `tests/test-fixes-review-r1b-0-9-0.sh`.
- Mock additions: `tests/mocks/web/kit/adapter.conf` (overlay, D-4 A; notify, `NOTIFY_ACTIONS=on`), and one function
  each in `tests/mocks/web/kit/adapter.sh` and `tests/mocks/workspace/kit/adapter.sh` (report).
- The user's locked and pinned edits:
  - `40405c9` (overlay, D-1 A, D-3 A): `tests/fixtures/hawthorne-overlay-0.5.0.txt`,
    `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv` and `tests/test-kit-hooks-keys.sh`.
  - `1471448` (overlay, D-6 A): `tests/test-contract-fold.sh`.
  - `136283e` (approve, D-5 A): `tests/fixtures/render-0.4.0.sha256` and `tests/lib.sh`, with
    `skills/hawthorne/SKILL.md`.
  - `7ee6736` (notify, D-3 A): `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`,
    `tests/fixtures/render-0.4.0.sha256`, `tests/test-install-hooks.sh`, `tests/test-install-onfailure.sh`,
    `tests/test-install-settings.sh` and `tests/test-kit-hooks-health.sh`, with `skills/spec/SKILL.md`.
  - `bb8318f` (gate, D-3 A): `tests/test-verify-diff-paths-0-8-2.sh`.
  - `5178b0a` (fixes, D-1 A, D-3 A): `tests/fixtures/kit-info-defaults.tsv`, `tests/fixtures/kit-info-full.tsv`,
    `tests/fixtures/render-0.4.0.sha256`, `tests/mocks/web/kit/adapter.conf`,
    `tests/test-hawthorne-second-opinion-0-8-0.sh`, `tests/test-review-keys-0-8-0.sh` and
    `tests/test-second-opinion-timeout-0-8-1.sh`.
  - `ee3271d` (release-0-9-0, D-1 A): `tests/fixtures/render-0.4.0.sha256`, with `skills/hawthorne/SKILL.md`.
- Every other 0.8.3 test file passes unchanged.

**Known limits** (accepted for 0.9.0)

The run overlay's guards (core-0-9-0-overlay):
- The list of ask-covered rules (R10) comes from the dry run. A rule added with `--add` that an ask rule covers isn't
  in it, though under `allow` the gate approves it just the same.
- The lint's message for an overlay 0.8.3 wrote is "the overlay holds more than allow rules and the kit's own settings:"
  with nothing after it: it prints extra lines only, never a missing one. MIGRATION.md says what to do.
- Only the gate checks for a settings file it can't read, or whose ask rules it can't extract. At the dry run, `--add`
  and the lint such a file's rules, deny rules included, are missed, as in 0.8.3 (review r1, for the backlog).
- An executable guard that can't start (a missing interpreter, exit 127) or that crashes passes every rule in the
  overlay check, as in 0.8.3: only exit 2 refuses (review r1, for the backlog).
- Ask rules are matched against the command text, so `timeout 60 npm test` isn't matched by an ask rule on `npm test *`,
  at prep or at the gate (review r1, for the backlog).
- `hooks/hawthorne-guard.sh`'s comment on timeouts (line 15) still says a timeout lets the call through (review r1, for
  the backlog).
- `hawthorne lint-overlay` run by itself doesn't load the run, so it refuses a campaign overlay's `moab` rules when
  `OVERLAY_STAR_PREFIXES` is set, or when an `OVERLAY_RULE_REFUSE` item matches them. `approve`, `start` and `resume`
  load the run and pass the same overlay (review r2 finding 4, for the backlog).
- The core's matcher reads a backslash in an exact or glob rule as an escape. The gate's ask check works around it, but
  an ask rule without a trailing ` *` that holds both a backslash and a tab is still missed under `refuse` (review r3,
  for the backlog).
- Under `refuse`, the gate skips a settings file that is a symlink it can't follow, so it misses that file's ask rules
  (review r2, for the backlog).
- At the dry run, `--add` and the lint, a deny or ask rule holding a literal tab isn't matched; the gate matches such an
  ask rule (review r2, for the backlog).
- At the dry run, `--add` and the lint, an adapter list past 64 KB reads as empty when bash can't write a temp file (a
  full disk), so a rule it should refuse passes. No kit's list comes near that size (review r4, for the backlog).
- No test fails when the gate's check on its list of settings files (the `set_cands` loop) is removed (review r4, for
  the backlog).
- An `OVERLAY_STAR_PREFIXES` item that holds a `*` matches nothing, and health doesn't say so.
- The gate hook has no `onFailure`: a gate that fails gives no answer, which in a run is a denial.
- The lint checks the core's rule list once per rule rather than once per command. The result is the same; the cost
  grows with the overlay (B-166).
- The guard holes B-112, B-119, B-120 and B-121 are unchanged (0.9.1).

The approved overlay copy and per-session checkpoints (core-0-9-0-approve):
- Nothing checks whether the user's own sandbox write list reaches `~/.local/state/<KIT_NAME>/`. If it does, a lead's
  sandboxed command could write the copy and its record (for the backlog).
- Old copies are never removed. Each holds only rule bodies and settings that the repo's `.agent/` holds too (for the
  backlog).
- `--new-overlay` shows the allow rules that changed, not a changed scope, budget or sandbox block.
- A run that stops on a failed check before its first session may finish before `hawthorne start` sees it alive. `start`
  then says that the run didn't start, while the report has the reason. Read from the code, not seen in a test (for the
  backlog).
- A run started by an installed 0.8.3 has no copy until it is resumed under 0.9.0.
- The approved scope (budget, spend cap, delegation, tasks) isn't recomputed before each session, only the overlay is
  compared. The next `resume` refuses a changed scope (review r1, for the backlog).
- A lead that writes a later `.segment_started` into the run file during its session can outlast the time budget, as in
  0.8.3 (for the backlog).
- The morning report's evaluation of `.gate_lines_at_start` and `.budget_seconds` from the run file, which review r1 to
  r3 of this spec left open, is fixed in this release (B-180).
- The supervisor doesn't look for a stop between two lead sessions, so a stop asked for in that pause (5 seconds by
  default) starts one more session. After a checkpoint as after any session, as in 0.8.3 (review r3, for the backlog).
- The run's hooks and supervisor write `gate.log` and other files in `.agent/hawthorne/` through a symlink the lead can
  make, as in 0.8.3 (review r1, for the backlog).
- `--new-overlay`'s diff strips control characters, but not the C1 range (U+0080 to U+009F), which some terminals act on
  (review r2, for the backlog).
- A campaign stage whose time is used up is told to run `hawthorne resume <run> --budget 2h`, which refuses for a stage,
  and `moab resume` has no `--budget`. 0.8.3 does the same (review r2, for the backlog).
- `moab`'s preflight puts `.budget.days` from campaign.json into bash arithmetic (`lib/moab/stage.sh`). By reading only,
  and 0.8.3 has it (review r2, for the backlog).
- `start` trusts the approval in the run file it is given. A run file forged overnight under a new id is caught by
  `resume`, not by `start` (for the backlog).

Locked test edits a plan pins (core-0-9-0-locked):
- The planner doesn't write the table yet: `agents/planner.md` is a pinned source. Until a check-in changes it, the lead
  writes the table at prep.
- A pinned file is open all night to every agent of the run, not only to its task's agent. A `sum lines:` row bounds
  what can change in it.
- The test guard covers Edit and Write only. A Bash `sed -i` on a locked test isn't seen, as in 0.8.3.
- The shell guard's message for a refused snapshot rewrite (`hooks/kit-guard-bash.sh`) still says the user can
  `touch .agent/allow-test-edits`, which a run now ignores.
- `kit-info health` still WARNs when a kit's `WEAKENED_FILES` doesn't list the override, though the core now refuses it
  itself.
- In a workspace, `preflight`, `init`, `start` and `resume` look for the override in the main checkout only, not in each
  repo. A run ignores it in all of them.
- A default workspace gets no `--check` notes: they need `CHECK_WORKSPACE_REPOS=on`, like the other git checks there.
- "Tests locked since plan.md was last committed" prints only when plan.md is read from a branch such as `ship/<slug>`.
  At a usual prep, with the base branch checked out, plan.md is read from the working tree and the section is left out,
  even when plan.md is committed (plan.md's Defaults; for the backlog). A workspace never gets it.
- That section compares commit dates. A test committed on a side branch before plan.md's last commit, and merged after
  it, isn't listed (for the backlog).
- The guard checks that the approved copy is under `approved/`, not that it belongs to this checkout or this run. Only
  the launcher sets the path, and a lead can't write there (for the backlog).
- The guard blocks a pinned file when it can't be sure of the repo's name as plan.md writes it: in a workspace reached
  through a symlink, in one that sits inside another enabled workspace, when a kit marker file lies anywhere below the
  root on the way to the file (the repo's own marker included), and for a repo at the workspace's own root (review r1 to
  r3, for the backlog).
- A lead can still take a test out of the lock without a pin, as in 0.8.3 (review r3, for the backlog): by moving,
  removing or hiding the kit's own directory, by making a new git repo inside the tests directory, or, in a workspace,
  by an edit through a link that sits outside it. The repros ran the hooks only, so whether a run's sandbox stops the
  first isn't known.
- Three odd layouts open an unpinned locked test through a pin (review r3, for the backlog): a repo whose `.git` was
  replaced by a file that names the pinned repo; a marker above the workspace with a linked worktree beside it and a
  pinned repo named like the workspace's directory; and a file whose name is the pinned one plus a newline.
- `hawthorne start` doesn't print the pinned rows. A process that can write the checkout between `approve` and `start`
  can add a row to plan.md and the run file and record the new hash, and no command shows it. The overlay's allow rules
  have the same gap, as in 0.8.3 (review r2, for the backlog).
- In a workspace, a marker file an agent writes below the root, holding `PROTECTED_TESTS=none`, switches the test lock
  off for the repos under it, as in 0.8.3 (review r2, for the backlog).
- Some spellings of the table are still read as nothing pinned, and the night blocks on the edit: two spaces after `##`,
  `###`, a heading indented by a space, and rows without a leading `|`. A table quoted in a code fence counts as the
  real one, and `init` shows it (review r2, for the backlog).
- The test guard misses an edit through a link that sits in another git repo inside the checkout, as in 0.8.3 (review
  r1, for the backlog).
- `init` accepts a pin that can never match, such as `./tests/a.sh` or a file that doesn't exist, and the night then
  blocks on the edit (review r1, for the backlog).
- A table over 1 MiB passes `start` and unlocks nothing: only the guard has the size cap (review r1, for the backlog).
- Two-byte C1 control characters (U+0080 to U+009F) and Unicode direction marks aren't stripped from printed rows
  (review r1 and r2, for the backlog).

The morning report (core-0-9-0-report):
- Action scripts are selected by mtime: one whose mtime the night set back isn't listed.
- A CLI that lists `--json-schema` but rejects it fails the session at launch; `--help` is read again only on the next
  supervisor start.
- A spec's notes show in the report only when the spec has a Morning actions section; the run file's `.md` always shows
  them.
- R20 holds for templates without `unit-step:` or `spec-step:` lines: 0.8.3 printed those lines as commands.
- The lead's structured result is the lead's claim, recorded and reported only (R29).
- The recorder caps a task id at 200 characters, stricter than the schema, which has no per-id length.
- `hw_classify_end` and `hw_record_session` each read the stream's last result event; a later change could parse it
  once.
- T2's R9 said `{{NOTE_lower}}` exits 2, but `kit-info render` leaves it as literal text and exits 0 (render's regex
  only catches upper-case names). Unchanged.
- Where `--json-schema`'s result sits in a stream-json event is unprobed: the recorder reads `.structured_output`, else
  `.result` parsed as an object.
- **Open review finding (r3, low, not fixed: the night's budget ran out).** Fixed later in this release (B-229):
  `steps_review_units` (`lib/steps.sh`) read the units file before it checked the exit status, so when
  `kit_review_units` exited 3 and a TMPDIR cleaner deleted the output file first, the result was `bad` instead of
  `undefined`. It now checks the exit status first.
- `tests/test-review-r2-0-9-0-report.sh`'s unlinked-file case races a background cleaner against a 1 s stub (about 4.5x
  headroom under load, review r3). If it flakes, delete the file from inside the stub instead.
- Under uutils `timeout`, a `kit_review_units` that ignores TERM leaves its child running after the 10 s bound; the call
  itself returns.
- A template `note:` line starting `#`, `>` or `~~~` is wrapped in parentheses inside unit blocks (cosmetic).

The metrics report and run estimate (core-0-9-0-metrics):
- Attended wall time isn't estimated; attended work isn't measured per task.
- History is this repo's only (D-3 A). The fallback to other repos on the machine is in the backlog.
- Transcript directories are matched by Claude Code's path encoding (the path as given and as `pwd -P` prints it). A
  renamed or moved checkout loses its attended history, which shows as fewer attended sessions. Two paths that differ
  only in which characters outside A-Z, a-z and 0-9 they hold, such as `a_b` and `a-b`, share their attended history.
- Codex sessions aren't read.
- `review_minutes` and `escaped_defects` stay unfilled by anything but the user; the report shows `not recorded`.
- The estimate isn't wired into the planner or `/hawthorne prep` (IB-8); it is a command to run.
- Untested default: the pooled per-point fallback when M has no history either. The estimate when every run file is
  corrupt is tested (r4) and names the unrecognised source.
- `kit-metrics` and `kit-status` on PATH are the installed release until the user installs 0.9.0, so until then the
  verbs run by path (`bash bin/kit-metrics report`).
- B-232: `tests/test-metrics-review-r1-0-9-0.sh`'s 20 exit-code checks pass `$rc` as the wanted code and can't fail (the
  file is locked; r2's file holds the same checks correctly). Three locked tests on main share the pattern.
- B-233: in a partly-timed run, an untimed done task counts as 0 minutes, which biases the estimate's time ranges high.
- B-234: an unreadable `.agent/hawthorne` or transcript directory reads as empty, not as unreadable.
- B-235: a live run's stream with no events yet makes `streams` "not recognised" (exit 3) when it is the only stream.
- B-236: the pooled per-point fallback and an empty session id have no direct test case.

Action-notify, Stack bullets and spec approval (core-0-9-0-notify):
- A read-only `.agent/notify/` sends without writing the log (it still dedupes when it can read one); one that can't be
  created sends without the dedupe or the log.
- The lock is removed with `rmdir` after the send, not by a trap. A killed sender can leave `.agent/notify/lock`, after
  which later sends wait 2 s and go unlocked.
- `.agent/notify/log` grows without bound.
- The hook runs wherever it is installed with `NOTIFY_ACTIONS` set, kit-enabled repo or not, and writes
  `.agent/notify/log` there, which can leave an untracked `.agent/` in a repo that doesn't ignore it.
- A second push of the same kind, while a sender slower than 2 s holds the lock, goes out unlocked and can duplicate
  (design.md's stated failure mode).
- `moab preflight` no longer creates the branch of a spec stacked on another spec of the same stage: the lead cuts it at
  that spec's first task, from the other spec's branch (r1 review F2).
- The Stop hook's "Your turn" push and the test guard's "Test edit needs your OK" push are 0.9.1's (D-1 A).
- A `permission_prompt` Notification inside a Hawthorne run may push "Approval needed": the hook doesn't read
  `HAWTHORNE_RUN`, and no hook may (`tests/test-hawthorne-session-env.sh:149-150` pins that).
- `CLAUDECODE` is a hint, not a boundary: an agent can unset it. The refusal stops the honest path, as `moab approve`
  does. `kit-status mark <slug> approved` doesn't check it.
- Open review findings: none. Review r1 found four (F1 to F4), all fixed in the r1 fix round; r2 approved the fixes. The
  reviews' backlog lines are filed as B-238 to B-241, and Needs attention 11 as B-242.

The Stop gate follow-ups (core-0-9-0-gate):
- A workspace whose own path ends in a newline isn't gated, and `agent-verify fast` exits 0 there without a stamp. 0.8.3
  does the same (review r4).
- `av_coverage` (`lib/verify/graph.sh`) doesn't check its two loops over the changed files. If bash can't create their
  temp file, files no module checked aren't recorded as untested. Read, not reproduced.
- Other loops over a here-string have the same gap for shorter lists, when no file descriptor is left: the stacks loops
  in `lib/verify/workspace.sh` and `lib/verify/diff.sh`, and the policy-file loop over `KC_READ` in `lib/kit-common.sh`,
  which could drop deny rules. Read, not reproduced.
- Other readers of `kc_repos` still ignore its status, so a failed list reads as a short one: `tools/kit-enable.sh` (it
  can enable part of a workspace and exit 0), `bin/kit-metrics`, `bin/kit-info`, `lib/slots/surface.sh`,
  `lib/slots/brief.sh`, `lib/status/store.sh`, `lib/hawthorne/policy.sh`, `lib/hawthorne/run.sh`,
  `lib/hawthorne/report.sh`, `lib/moab/stage.sh`, `lib/metrics/history.sh` and `av_ratchet_attention`.
- Other loops still read repo names in the caller's locale: `av_ws_base_warnings` and `av_ws_cwd_repo`
  (`lib/verify/workspace.sh`), the ratchet, `lib/status/store.sh`, `lib/status/handoff.sh`, `lib/tidy.sh`,
  `bin/kit-metrics`, `lib/slots/brief.sh` and `lib/slots/surface.sh`. Read, not reproduced.
- `DIFF_CMD` inherits the workspace's repo list on stdin (`lib/verify/diff.sh`). A command that reads stdin would drop
  the remaining repos from the change report. Read, not reproduced; 0.8.3 has it too.
- `diff_render` (`lib/verify/diff.sh`) ignores a file list it can't read back. A whole `agent-verify diff` fails
  earlier, at the same list, so no report is lost today.
- Step labels, `full`'s attention lines and warnings print a workspace repo's name as it is, control bytes included.
- Bytes 0x80 to 0x9f aren't escaped (R12 stops at 0x7f), and some terminals act on them.
- By design: lines that stack modules write, and dependency lines, aren't escaped, and neither is a backtick or other
  markdown in a name. `kit_list_repos` prints one repo a line, so a repo path that holds a newline isn't supported
  there: its changes can pass the Stop gate, as in 0.8.3. git's own error messages in the change list are now in
  English, because git runs in the C locale there. The pipeline status checks were run on bash 5.3 only; no older bash
  was available.

The small fixes (core-0-9-0-fixes), the installer:
- The next install that works replaces `pending/` whole, so a saved edit nobody has looked at is deleted then.
- After an install that failed past the swap, the next one can list files the kit itself changed as local edits, and the
  user's own copy may be the one named `<file>.earlier-1`. Nothing is lost.
- An edit made while the installer runs, between the comparison and the swap, isn't saved.
- A saved directory left by a failed install, whose files and directories clash with a new edit's, makes each install
  refuse until the user moves it. The error names it.
- An edited `rules/*.md` under `INSTALL_HOME` is saved without a diff.
- A mode-only change, an empty directory or a special file such as a FIFO under `INSTALL_HOME` isn't saved or listed.
- The `shasum` fallback was checked on Linux only, function by function, not on macOS.
- The record doesn't tell a link from a file: a kit's link replaced by a file holding exactly `symlink:<its target>` is
  replaced without being saved (review r2).
- An install stopped between its two moves leaves the old `INSTALL_HOME` beside the new one, as in 0.8.3 (review r2,
  read).
- An idea from review r1: when `diff` fails on a saved edit, warn instead of refusing the install. GNU diffutils before
  3.4 fails on any edited binary file.

The small fixes, the bounded row:
- The guard judges the edit it is given. Claude Code may also remove the newline after `old_string` when `new_string` is
  empty. That is from memory, not checked: the run's guard refused the command that would have. The guard refuses such
  an edit when the file on disk is as long as the base's copy; a file already changed outside the guard can still slip
  by one newline.
- Edits through Bash to a pinned file aren't seen, as in core-0-9-0-locked.
- `base_ref` returns a bare branch name, and git resolves a tag of the same name first, so a tag called `main` would
  change what the whole test guard compares with. Read, not reproduced; older than this release.
- A source written in backticks in the `change` cell matches nothing, so the edit is refused.
- A bounded row for a file that isn't on the base branch doesn't bound it. Such a file isn't locked either, so the row
  opens nothing (review r2, read).
- An idea from review r1: warn on a `change` cell that nearly starts `sum lines:`, such as `Sum lines:`. It reads as a
  whole-file row, as R12 says.

The small fixes, `moab close` and `kit-status`:
- An entry is recognised as filed by its campaign, journal line and stage. If a closed campaign's archive is moved away
  and its name reused, a new follow-up on the same line and stage is taken as filed.
- The hawthorne and moab skills still name four journal kinds, so a night's lead doesn't learn of `follow-up` from them.
  That is a pinned-source edit.
- A `(B-<n>)` on a wrapped second line of a tasks.md row isn't seen.
- The backlog line doesn't mention an untagged task that waits only on a backlog row.

And not in 0.9.0: B-124 (codex waiting on an open stdin) is still open. The 10-minute limit on a second opinion stays as
the backstop.

## 0.8.3 (2026-12-17)

A patch release that closes two holes in the Stop hook, through which unverified work could pass as verified
(core-0-8-3). It adds no adapter key, command or flag, changes no default and adds no adapter.sh function;
`lib/adapter.sh` is 0.8.2's. A Hawthorne run prepared under 0.8.2 stays approved. [MIGRATION.md](MIGRATION.md) has the
section `## 0.8.2 to 0.8.3`. These change behaviour:

**Fixes**
- **The verify fingerprint covers every file, or there is none** (B-141, K-22). In a UTF-8 locale, 0.8.2 left a file
  whose name isn't valid UTF-8 out of the fingerprint, so editing it kept the old stamp good. A file at the repo's
  root whose name starts with `-`, such as `-e.ts`, was worse: every file hashed in the same batch dropped out with
  it, which in most repos is all of them, so after one verify every later edit passed the Stop hook. Both are covered
  now, and the fingerprint is the same in every locale. When git can't list the files, the pattern can't be used, or
  `xargs` can't run the hashing, there is no fingerprint: no stamp is written or matches, `agent-verify fast` and
  `full` FAIL, `hawthorne preflight` FAILs and removes its `preflight-ok`, `hawthorne init` refuses, and `kit-status
  --check` doesn't say "on this exact tree". 0.8.2 made a hash all the same, usually that of no input.
- **A `FINGERPRINT_EXCLUDE` that matches the empty string is refused** (B-142, K-23). An empty value, or a stray `|` as
  in `x|`, matches every path, so 0.8.2's Stop hook saw no changes and let the stop through. It now refuses once
  anything has changed, and says why. `kit-info health` prints a `FAIL adapter` line for such a pattern, and for one
  that isn't a valid extended regular expression, so `tools/kit-install.sh` refuses the kit before it writes anything.
  A pattern that starts with `-` is read as a pattern; 0.8.2 passed it to `grep` as an option, so one such as `-e.` hid
  every change too.

**Tests and tooling**
- Tests: new files for the two entries: `tests/test-core-0-8-3-review-r1.sh` (the release review's finding),
  `tests/test-fingerprint-0-8-3.sh` and `tests/test-fingerprint-callers-0-8-3.sh`. Every 0.8.2 test file passes
  unchanged.

**Known limits** (accepted for 0.8.3)
- A pattern that excludes every path without matching the empty string, such as `.`, still turns the Stop hook off. An
  empty `VERIFY_STAMP` is the documented way to do that.
- A file that can't be read is left out of the fingerprint, as in 0.8.2.
- A file name that holds a newline is matched as it is for the fingerprint, and with the newline written `\n` for the
  change list. So a kit's own pattern can leave the file out of one of them only, and an edit to it can pass, as in
  0.8.2. The default pattern treats both the same.
- In a workspace, a repo whose directory name holds a `|`, or a backslash and a digit, in most cases now gives no
  fingerprint, so verify FAILs there; 0.8.2 left that repo out silently, and a name that happens to form a valid `sed`
  script still does. The repos are hashed in the locale's order, so a workspace with mixed-case repo names can have
  one fingerprint per locale: that can ask for another verify, never skip one. A workspace whose repo list comes back
  empty still gets a fixed fingerprint.
- From 0.8.2, unchanged:
  - Other readers of git's paths still have faults: the scan of untracked files ignores a failing git (B-143), the
    Python and JS stack modules misread quoted manifest names (B-144), and in a UTF-8 locale the change list drops a
    control byte after an invalid UTF-8 byte (B-145).
  - A squash merge isn't seen when the base changed the same lines again before Moab or init looked. Record the stage
    with `--merged`; outside a campaign, init's refusal says to rename or delete the branch. A branch that holds a
    merge commit is in the same position after a rebase. So is any squash or rebase merge when the temporary directory
    can't be written, or when the repo's path holds a newline.
  - A commit that was picked into the base and later reverted there still counts as merged.
  - The review check finds a review only through the status file's link or the run's ship branch. A stage's review
    written under `<BRANCH_PREFIX><slug>` with no link, or a link to a file that doesn't exist, reads as "no review
    found".
  - A night that ends with a not-ready spec can still count as clean for Moab's nights in a row.
  - File names print as they are, apart from a newline, which prints as `\n`. A control character in a name reaches the
    terminal and the change report.
  - Guard rule G-8 still refuses some read-only searches (B-140).

## 0.8.2 (2026-12-16)

A patch release with four fixes to what the core reports about finished work (core-0-8-2). It adds no adapter key,
command or flag, changes no default and adds no adapter.sh function; `lib/adapter.sh` is 0.8.1's. A Hawthorne run
prepared under 0.8.1 stays approved. [MIGRATION.md](MIGRATION.md) has the section `## 0.8.1 to 0.8.2`. These change
behaviour:

**Fixes**
- **`moab status` no longer asks for a merge that nothing waits for** (B-132, K-18). The line "merge S3's review before
  S4 can start from the base" leaves out a later stage that is prepared stacked on S3, and one that is already finished.
  With no stage left to name, the line isn't printed. `moab status`, the check-in and `kit-status campaign` share it.
  The check-in's "Reviews to merge" still lists every unmerged stage.
- **A squash or rebase merge counts as merged** (B-133, K-19). `hawthorne init`'s check on done tasks, and Moab's own
  merge detection, accept a branch when the start holds it as an ancestor, when merging it would change nothing, or when
  every one of its commits was picked with the same exact patch, white space included, and at the same place in the file
  (core-0-8-2 D-3 A, D-5 A). With `--campaign`, init also accepts a branch that a merged stage of that campaign recorded
  in one of its tips. The test merge runs in an empty throwaway repo, so no merge driver or git setting (a changelog set
  to `merge=union`, say) can hide a difference. Any doubt, a git failure included, is "not merged", as in 0.8.1. The
  refusal keeps its text and adds one line for a branch whose code changed again after the merge.
- **`hawthorne spec <slug> done` reads the review's verdict** (B-134, K-20; core-0-8-2 D-1 A, D-4 A). It reads line 1 of
  the spec's review: the status file's review link, else the first `REVIEW_PATHS` file that exists, `{branch}` being the
  run's ship branch. If that line doesn't start with `approve`, the first call exits 2, leaves the spec unfinished and
  asks for a second review in the same file. A later call finishes the spec as **not ready**: its phase is `review`, and
  the morning report says so above the push steps. A `spec-question` verdict finishes as not ready at once. A review
  that doesn't exist is reported in one line and changes nothing else; `--partial` skips the check. The hawthorne and
  moab skills say all this.
- **Every changed path is read exactly** (B-135, K-21). The change report, the changed-source list behind the Stop hook,
  and the scan of untracked files read git's paths NUL-separated. In 0.8.1 a path holding a space, a quote, a backslash,
  a tab or a non-ASCII letter could be misread, so a change to a risk path could report LOW. A rename now lists both
  paths, so moving a file out of a risk path, or out of the source the Stop hook watches, shows too. When git can't list
  the changes, the report fails rather than showing none. A `FINGERPRINT_EXCLUDE` that isn't a valid pattern now makes
  the Stop hook refuse; in 0.8.1 it hid every change and let the stop through.

**Tests and tooling**
- Tests: new files for the four entries: `tests/test-changed-paths-0-8-2.sh`,
  `tests/test-core-0-8-2-review-r1.sh` and `tests/test-core-0-8-2-review-r2.sh` (the release reviews' findings),
  `tests/test-git-holds-0-8-2.sh`, `tests/test-git-holds-place-0-8-2.sh`,
  `tests/test-hawthorne-init-squash-merged-0-8-2.sh`, `tests/test-hawthorne-spec-verdict-0-8-2.sh`,
  `tests/test-moab-status-stacked-0-8-2.sh` and `tests/test-verify-diff-paths-0-8-2.sh`. Every 0.8.1 test file
  passes unchanged.
- `tests/fixtures/render-0.4.0.sha256` updates the 4 sums of the hawthorne and moab skills (web and workspace) that K-19
  and K-20 changed, with a header line naming core-0-8-2: the user's locked edit (T5).

**Known limits** (accepted for 0.8.2)
- A squash merge isn't seen when the base changed the same lines again before Moab or init looked. Record the stage with
  `--merged`; outside a campaign, init's refusal says to rename or delete the branch. A branch that holds a merge commit
  is in the same position after a rebase. So is any squash or rebase merge when the temporary directory can't be
  written, or when the repo's path holds a newline.
- A commit that was picked into the base and later reverted there still counts as merged, as a merged and reverted
  branch did in 0.8.1.
- The review check finds a review only through the status file's link or the run's ship branch. A stage's review written
  under `<BRANCH_PREFIX><slug>` with no link, or a link to a file that doesn't exist, reads as "no review found".
- A night that ends with a not-ready spec can still count as clean for Moab's nights in a row.
- File names print as they are, apart from a newline, which prints as `\n`. A control character in a name reaches the
  terminal and the change report; 0.8.1 printed git's quoted form.
- The verify stamp leaves out a file whose name isn't valid UTF-8 when the locale is UTF-8, so editing one doesn't undo
  a passing verify. 0.8.1 did the same.
- Guard rule G-8 still refuses some read-only searches (B-140).

## 0.8.1 (2026-12-15)

A patch release that fixes the campaign tooling before v0.9.0 (core-0-8-1). It adds no adapter key, changes no
default and adds no adapter.sh function; `KA_KEYS` and `KA_FUNCTIONS` are 0.8.0's. Its one new flag is
`moab checkin --record --why-file <f>`, beside `--why` (repo D-10 A: a flag on an existing verb, not a command).
A Hawthorne run prepared under 0.8.0 stays approved. [MIGRATION.md](MIGRATION.md) has the section `## 0.8.0 to 0.8.1`.
These change behaviour:

**Fixes**
- **`kit-status --check` finds a Moab stage's ship branch** (B-85, K-12). When `<BRANCH_PREFIX><slug>` doesn't exist,
  `--check` takes the spec's ship branch from the newest Hawthorne run file (`.agent/hawthorne/run-*.json`, by
  `created`) whose specs name the slug. Every ship-branch check uses it: the phase checks, the task evidence, the
  workspace branch check and the messages. `{branch}` in `REVIEW_PATHS` and `EVIDENCE_PATHS` is filled with it, and the
  "evidence is at" note isn't given. A spec no run file names gets 0.8.0's output, byte for byte, and nothing else
  `kit-status` prints changes.
- **`hawthorne init` reads plan.md from the run's own ship branch** (B-107, K-13). With `--ship <slug>=<branch>`, the
  verify commands come from `<branch>` first, then `<BRANCH_PREFIX><slug>`, the working tree and the base; without it,
  the order is 0.8.0's. When a task in the new run has no verify command, init prints one line on stderr naming the
  spec, the task ids and where plan.md was read from (`hawthorne: <slug>: no verify command in plan.md for <ids>
  (plan.md read from <source>)`), and still exits 0. AGENTS.md's new Moab lesson (below) says so.
- **`moab checkin --record --why-file <f>`** (B-123, K-14). The reason is the file's text, trailing newlines removed,
  and is used as `--why`'s is. Both flags together, an unreadable file, empty or blank text, or more than one line exit 2
  and record nothing. `bin/moab`'s help, the record hint and the moab skill's step 7 name it; the skill says to use it,
  written with the Write tool, for a reason holding punctuation, which the shell guard refuses on a command line.
- **`kit-info health` no longer aborts on an unknown key** (B-108, K-15). A value, or a default it follows, that names
  a key that doesn't exist, or a key that refers to itself, gives one `FAIL adapter <KEY> can't be resolved: <cause>`
  line per affected key, and health goes on to every later check and its summary, exiting 1. `TASK_SIZE_NOTE` keeps its
  own one line (core-0-8-1 D-2 A).
- **The SubagentStop gate names lead-owned verify** (B-116, K-16; core-0-8-1 D-1 A). When it blocks a subagent, the
  message adds one line before its last: if the brief says the lead runs verify in this checkout, don't run it, say so
  in the final message and stop. What the gate blocks and passes is unchanged, and the Stop event's message is
  byte-identical.
- **A second opinion that hangs is NOT RUN** (B-95, K-17). The reviewer agent, the decide skill and the formal-model
  skill say to run the second opinion in the foreground with the Bash tool's timeout at 600000 ms, and that a run the
  timeout ends is `<SECOND_OPINION_NAME> second opinion: NOT RUN (no result after 10 minutes)` and isn't retried. The
  `SECOND_OPINION_*` defaults and ADAPTER.md are unchanged.

**Tests and tooling**
- Tests: a contract test per entry, in new files: `tests/test-hawthorne-init-ship-plan-0-8-1.sh`,
  `tests/test-kit-info-health-key-refs-0-8-1.sh`, `tests/test-kit-stop-gate-lead-verify-0-8-1.sh`,
  `tests/test-moab-why-file-0-8-1.sh`, `tests/test-second-opinion-timeout-0-8-1.sh` and
  `tests/test-status-check-run-ship-0-8-1.sh`, and the release review's cases in `tests/test-core-0-8-1-review-r1.sh`
  (`--why` and `--why-file` refused together even with an empty value, and `--check`'s requirements message naming the
  branch it read). Every 0.8.0 test file passes unchanged.
- `tests/fixtures/render-0.4.0.sha256` updates the 8 sums of the reviewer, decide, formal-model and moab sources (web
  and workspace) that K-14 and K-17 changed, with a header line naming core-0-8-1: the user's locked edit (T7).
- AGENTS.md gains four lessons from 0.8.0's campaign: a fix round's brief forbids changes beyond its findings, a rule
  that re-reads text past a limit reuses the main reading, how a task's agents hand over, and a Moab stage's plan and
  decisions are committed on main before prep (which K-13 updates).

**Known limits** (accepted for 0.8.1)
- A second opinion that hangs now costs up to 10 minutes of a review before it is NOT RUN. The lasting fix, a default
  ask command that doesn't read stdin (codex 0.172.0 appends piped stdin to the prompt and has no flag to skip it),
  changes a default, so it waits for v0.9.0.
- The SubagentStop gate still blocks a subagent whose lead owns verify; the message only tells it what to do. Telling
  the gate itself that the lead owns verify (D-1 B) was not taken.
- The guard holes B-112, B-119, B-120 and B-121 stay open, for v0.9.0.

## 0.8.0 (2026-12-14)

A minor release of six specs: agent-verify and the guard keys (core-0-8-0-verify), the installer (core-0-8-0-install),
the lint ratchet (core-0-8-0-ratchet), any reviewer with one output schema (core-0-8-0-review), lean code and the
task-size note (core-0-8-0-lean) and the `EXTRA_FAST_CMD` guard's structural rule (core-0-8-0-guard). The interface it
adds is 6 adapter keys (`INSTALL_EXTRA_RULES`, `SCAN_EXCLUDES_UNTRACKED`, `SECOND_OPINION_NAME`, `SECOND_OPINION_CMD`,
`SECOND_OPINION_ASK_CMD`, `TASK_SIZE_NOTE`), each defaulting to 0.7.0's behaviour (the `SECOND_OPINION_*` defaults are
the Codex commands 0.7.0 ran, and `TASK_SIZE_NOTE`'s default leaves the planner as it was), and no new adapter.sh
function. It adds `agent-verify ratchet [--accept]`, the module verbs `attention <merge-base>` and
`counts <lint|typecheck> <dir>`, the `AV_SECTION` path a module's `attention` call may write to, exit 4 of
`kit_probe_tool` ("not applicable here"), `kit-info result-schema` and `kit-info result-check <file>`, the result file
`.agent/logs/<mode>-result.json`, and the directory `~/.config/<KIT_NAME>/pending/` for the kit's version of a file you
edited. [MIGRATION.md](MIGRATION.md) has the section `## 0.7.0 to 0.8.0`, with each key, its default and the steps.
With no new key set, no baseline file, no module answering `attention`, no kit probe exiting 4 or answering `semgrep`,
no kit mode named `ratchet`, no kept file and at most one failing scanner, a kit behaves as on 0.7.0, apart from what
the guard now refuses (below, including any line over 1,024 bytes), WORKFLOW-RULES' reworded task-size line, and, when
a scanner fails, the later scanners' step lines and the `scanners failed:` list. These
change behaviour:

**agent-verify and the guard keys (core-0-8-0-verify)**

A minor release addition: one new adapter key, one new module verb, and changes to `agent-verify full`, `paths`, `diff`
and `audit`, to `kit-info tools` and `health`, and to the `EXTRA_FAST_CMD` guard. With `SCAN_EXCLUDES_UNTRACKED` unset,
no module answering `attention`, no kit probe exiting 4 or answering `semgrep` and at most one failing scanner, a kit
behaves as on 0.7.0.

**Changed: the `EXTRA_FAST_CMD` guard refuses more spellings of a guard key being set (B-68)**
- The guard (`av_extra_fast_guard`) exits 2 naming the key, and the step doesn't run, when a guard key (`AV_GUARD_KEYS`
  or `AV_STEP_HIDDEN_KEYS`) is followed by:
  - one or more expansions (`${e}`, `$(:)`, a backquote, `$e`, `$1`, `$@`) and then an assigning operator
    (`env PROTECTED_TESTS${e}=x`, which 0.6.2's last round let through);
  - blanks and then `=` or an assigning operator (`(( PROTECTED_TESTS = 1 ))`, `let "PROTECTED_TESTS += 1"`), never
    `==`, `!=`, `<=` or `>=`;
  - `++` or `--` directly after it, whatever follows (`((PROTECTED_TESTS++))`, `((PROTECTED_TESTS++1))`,
    `((PROTECTED_TESTS--1))`), or after blanks and then not a name character or `-`, or with `++` or `--` directly
    before it (`((++PROTECTED_TESTS))`); `++ KEY` across blanks counts anywhere, `-- KEY` across blanks only on a line
    with `((`, `$[`, `[[`, `:(` or the word `let`, so `grep -- BASE_BRANCH f` and `grep BASE_BRANCH --count f` still
    run;
  - a brace group right after it holding `,`, `..` or `=` (`export PROTECTED_TESTS{=x,}`, `env PROTECTED_TESTS{,}=x`).
- The expansions after a key are also read on the raw line, the way bash reads them: a quoted or escaped `}`, `)`, `(`
  or backquote inside one doesn't end it (`env PROTECTED_TESTS${e:+'}'}=x`, `$(: ')')`, `$(: \))`, a backquote holding
  `\``, `${e//x/\}}`), and `$'..'` right after a key is one too (`env PROTECTED_TESTS$'\0'=x`); a `"` or `$"` right
  after a key or an expansion is dropped and what is inside is read next (`PROTECTED_TESTS"$e=x"`).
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

**The installer (core-0-8-0-install)**

A minor release addition: one new adapter key and a pending directory for kept files. With `INSTALL_EXTRA_RULES` unset
and no kept file, an install is as in 0.7.0.

**New adapter key: `INSTALL_EXTRA_RULES`**
- A list of `<target>|<header>` items, one per other tool's rules file that the installer writes the shared rules into
  (the Codex block's body, even when `INSTALL_CODEX_RULES` is empty). `<target>` is an absolute or `~/` path strictly
  under `$HOME`. The default is empty.
- **Block item** (no header): the kit's marked block goes into the target in step 7, with the user's own text around
  it kept, as for `~/.claude/CLAUDE.md`.
- **Header item** (`@KIT@/...`, a readable file in the kit): the whole file is the header's bytes, one blank line, then
  the rules body. It is placed through the manifest with the agents and skills, so an edited copy is kept. A file
  dropped from the list is never deleted: it is listed under Kept as `<~ path>: no longer installed: remove it
  yourself`, edited or not. A header that doesn't end in a newline gets one, then the blank line.

**New: `~/.config/<KIT_NAME>/pending/`**
- An agent, skill or header file you edited is still kept, and the install now also writes the kit's version of it to
  `~/.config/<KIT_NAME>/pending/<path>` and a unified diff (yours against the kit's) to `<path>.diff` beside it.
- The Kept item reads `<~ path>: edited, so not overwritten; the kit's version and a diff: <~ pending path>.diff`.
  Without a diff it reads `...; the kit's version: <~ pending path>`.
- `pending/` is replaced whole each install, through a sibling directory and a swap: a file no longer kept (it now
  matches, was updated or is no longer installed) has no copy or diff afterwards, and with nothing kept `pending/`
  does not exist.
- If `diff` is not on PATH, the install writes the copies only and warns once: `diff isn't on PATH: <~ pending> holds
  the kit's versions of the kept files, with no diffs`. A `diff` that fails on one file warns for that file.
- Pending copies are private from the moment they're written: they are copied into a mode-0700 holder, made private,
  and only then moved into place, so no group- or other-readable `pending.new.*` exists, even if a chmod fails.
- If `pending/` can't be made private after the copy, the install stops at step 5 naming the path and leaves no
  readable `pending/`; the earlier steps' writes stay.

**New refusals, all in the check phase (nothing is written)**
- An `INSTALL_EXTRA_RULES` item that is malformed (not a target, one bar, then a header or nothing); whose target is
  not an absolute or `~/` path, has an empty, `.` or `..` segment, cannot be resolved, or is not strictly under HOME;
  whose target is one the installer writes itself (`CLAUDE.md`, `settings.json`, the Codex file, `INSTALL_HOME`,
  `INSTALL_BIN`, `~/.config/<KIT_NAME>/`, `~/.claude/agents/`, `~/.claude/skills/`, or inside one); that names the same
  target as another item; whose header is not a readable file inside the kit; a header item whose target exists and
  is not a regular file, or is a symlink; or a block item whose target, its link resolved, is not a readable regular
  file (a dangling link with a missing parent directory included). The message names the item.
- An item whose target is a directory above another item's target (in either order), or equal to or above
  `~/.claude`, `~/.config/<KIT_NAME>`, `INSTALL_HOME`, `INSTALL_BIN` or the Codex file's directory. Paths are
  compared by component, so `~/.loc` or `~/xs01` beside `~/xs01x/R.md` still install.
- `pending/` is now mode 0700, and each pending copy and `.diff` has no group or other permission bits, so a diff
  quoting a private edit isn't readable by others.
- An item whose target is a symlink with a trailing slash in its text (`~/lnk` pointing at `~/.claude/settings.json/`),
  or a resolved target ending in `/`, `/.` or `/..`: the link's resolved path is now compared too, so these no
  longer slip past the checks above. A target below a file the installer writes (`~/.claude/CLAUDE.md/x`,
  `~/.claude/settings.json/x`, below the Codex file) is refused as well.
- A header whose last byte is NUL now gets the blank line (it was treated as ending in a newline).
- An item whose target is the very file the installer writes `~/.claude/CLAUDE.md` or the Codex file through, when
  that is a link (a trailing-slash link, or a chain of links): the path `readlink -f` gives is protected too.
- `~/.config/<KIT_NAME>/pending` that exists and is not a plain directory (a file, or a symlink): `<path> isn't a plain
  directory: move it, then install again`.

**Docs**
- `tools/kit-install.sh`'s header comment describes the key, `pending/` and the new refusals. ADAPTER.md has the key's
  row.

**The lint ratchet (core-0-8-0-ratchet)**

A minor release addition: a lint and typecheck ratchet. With no baseline file committed, a kit's lint and typecheck
steps run as on 0.7.0.

**New: `agent-verify ratchet [--accept]`**
- Counts the lint and typecheck findings of every package of every applied module (all packages, whatever changed), in
  every repo of a workspace. It writes `.agent/ratchet/current.tsv` and `.agent/ratchet/report.md` and prints one line:
  `RATCHET: <n> rows, <a> above the baseline, <b> below, <c> packages not counted. Report: .agent/ratchet/report.md`.
- Exits 1 when a count rose above the baseline (a file with no baseline row counts as above) or a `counts` call failed;
  a package a module can't count (exit 3) is listed under "Can't count" and doesn't fail the run on its own.
- `--accept` writes each repo's baseline from the current counts (`lint-baseline.tsv`, sorted, not committed) and is the
  user's to run: it refuses inside Claude Code, as a kit `user` mode does. It writes nothing when a count failed, or
  when the baseline's directory doesn't exist.
- `ratchet` is now a core mode name in `kit-info health`.

**New: a module's `counts <lint|typecheck> <dir>` verb**
- Prints `<file><TAB><count>`, one line a file with findings. Exit 3 means the module can't count that kind. Any other
  non-zero exit fails the counts call.
- js: for lint, eslint's JSON messages per file; for typecheck, `tsc --noEmit --pretty false` errors per file, with `-`
  as the file for an error that has no file.
- py: for lint, ruff's JSON per file. py typecheck can't count, so it exits 3.

**New: the held step, and the risen failure**
- When a lint or typecheck step fails and the baseline covers it, the step is held: a count that has not risen above the
  baseline in any file turns the failure into a WARN, `<module> <kind> <dir>: held by the ratchet, <n> findings,
  baseline <m>`, and the run goes on.
- When a file's count rose, the step still fails, and the failure lists each one as `ratchet: <file> <old> → <new>`.
- When the counts can't be read, the failed step stands and says why.

**New: `lint baseline` in the change report and in `full`**
- `agent-verify diff` lists `lint baseline` among Needs attention (RISK) when the branch or the working tree changed the
  baseline file.
- `agent-verify full` prints a `lint baseline: <path>` line (the repo's name before it in a workspace) with the other
  attention lines before the summary.

**Any reviewer, one output schema (core-0-8-0-review)**

A minor release addition: the reviewer's second opinion is configurable, and reviews and verify runs can leave a
checked JSON result. At the defaults, the reviewer still runs Codex as on 0.7.0.

**New: three adapter keys for the second opinion**
- `SECOND_OPINION_NAME` (default `Codex`): what the reviewer, /decide and /formal-model call the second opinion, as in
  `<name> second opinion: NOT RUN (<error>)`.
- `SECOND_OPINION_CMD` (default `codex review --base <base>`): the reviewer's second opinion on committed work, run as
  the whole command. `<base>` and `<repo>` are filled in by the agent. Empty means no second opinion, and the reviewer
  writes `Second opinion: NONE (not configured)`.
- `SECOND_OPINION_ASK_CMD` (default `codex exec "<prompt>"`): a second opinion that takes a prompt, used by the
  reviewer (REVIEW.md's priorities, uncommitted changes), /decide (close calls) and /formal-model (invariant audit).
  Placeholders `<prompt>` (required), `<base>`, `<repo>`. Empty means none of the three asks for one.
- The reviewer, /decide and /formal-model render these keys instead of the fixed `codex` text.

**New: the reviewer's workspace line, and its JSON twin**
- In a multi-repo workspace, the reviewer runs the second opinion once per changed repo, with that repo's path as
  `<repo>`. Single-repo kits don't get the line.
- After the review file, the reviewer writes the same review as JSON beside it (the review file's path with `.json` in
  place of its extension, `kind` `review`) and runs `kit-info result-check` on it until it exits 0. The markdown
  stays the source for `kit-status --check` and `kit-metrics`.

**New: `kit-info health` checks the keys (four FAILs, nothing printed when they are valid)**
- `SECOND_OPINION_CMD` uses a placeholder other than `<base>` and `<repo>`.
- `SECOND_OPINION_ASK_CMD` uses a placeholder other than `<prompt>`, `<base>` and `<repo>`.
- `SECOND_OPINION_ASK_CMD` is set but has no `<prompt>`.
- `SECOND_OPINION_NAME` is empty while either command is set.

**New: `kit-info result-schema` and `kit-info result-check <file>`**
- `result-schema` prints `lib/result/schema.json` (`agent-kit-result/1`, JSON Schema 2020-12) as it is. Exit 0.
- `result-check` exits 0 with no output for a valid document; exits 1 with one `<path>: <reason>` line a problem
  (jq-style paths, `.` for the document itself, sorted); exits 2 for a missing, unreadable or non-JSON file, a
  directory, a usage error, or a schema that uses a keyword the checker doesn't implement.
- Both are in `kit-info`'s `--help` header (AGENTS.md's range is now `3,39`).

**New: `.agent/logs/<mode>-result.json`**
- A verify run that ends in `VERIFY <mode>: PASS…` or `FAIL…` leaves its result there (`kind` `verify`, `verdict`
  `pass` or `fail`, `summary` the printed line, `steps` in order, each `log` relative to the repo root).
- It is removed before the first step, so a stale file doesn't outlive a run that didn't finish. If it can't be written,
  one `agent-verify: could not write <file>` line goes to stderr and the exit status is unchanged.
- `diff`, `paths` and kit modes write none.

**New: the dry run shows a refused second opinion**
- `hawthorne dry-run` checks `SECOND_OPINION_CMD` and `SECOND_OPINION_ASK_CMD` (placeholders filled in) against what a
  run never does. A refused one is a `REFUSED` row naming the key, counted in "refused or denied", a `refused` row in
  `dry-run.tsv`, and a closing sentence that the reviewer will write `<name> second opinion: NOT RUN`. Nothing changes
  at the defaults, and a refused command never becomes an allow rule.

**Lean code and the task-size note (core-0-8-0-lean)**

A minor release addition: agents are told to write less code and fewer comments, a task-size key, advisory findings,
and four fixes from review r2.

**New: `TASK_SIZE_NOTE` (default `~200 changed lines per task`)**
- One phrase, used by the planner's `- <note>.` line and by WORKFLOW-RULES' "Small tasks (<note>)". A kit with a
  stricter rule states it there.
- `kit-info health` FAILs it when it is empty, holds `{{` or holds a backtick (one line each, nothing printed when
  valid). The `{{` check reads the raw value, so a value naming any template key (`{{KIT_NAME}}`, an unknown key,
  itself) gets its one line and never aborts health (review r1).

**Changed: WORKFLOW-RULES' rendered line**
- At the default, "Small tasks (~200 lines)" now reads "Small tasks (~200 changed lines per task)" (D-1 A). The
  planner's line is unchanged in meaning.

**New: lean, comments, advisory and backlog text in the agents and skills**
- Implementer: write the least code that does the task, reuse what the repo or platform has, never cut validation,
  security, accessibility or error handling to save lines; comments say why, not what.
- CORE-RULES gains `## Code comments` (comment the why; no restating or change-narrating comments; docstrings on public
  interfaces only; a contradicted comment is a bug).
- Reviewer: bloat is reported as a `- [advisory]` line (file:line, what to reuse or remove), never changes the verdict,
  and an `advisory` finding in the JSON twin carries `status` `advisory`. The reviewer lists out-of-scope findings under
  `## Backlog` at the end of the review file.
- The result schema (`agent-kit-result/1`) accepts finding `status` `advisory`, which needs only `status`, `title` and
  `source`. ADAPTER.md's Results section says so.
- The ship skill sends advisory lines to the implementer when the fix is small and inside the task's files; the ship,
  hawthorne and moab skills file backlog entries with `kit-status backlog add` (listing them under Known limits when a
  run can't).

**New: guidance for a multi-repo workspace's second opinion (B-102)**
- ADAPTER.md and MIGRATION.md say to set `SECOND_OPINION_CMD` to `codex -C <repo> review --base <base>` and to allow
  and sandbox-exclude `codex -C * review *`, never `codex -C *`.

**Fixed: review r2 (R17-R20)**
- A step label holding a control character (0x01-0x1f) is escaped in the result record, so the file is written and
  the label comes back whole (R17).
- The summary's control characters become spaces, so `kit-info result-check` accepts a failing run's summary (R18).
- A `$ref` is decoded only as `#/$defs/<name>` (one segment, `~1` and `~0` decoded); anything else exits 2 naming the
  `$ref` (R19).
- `kit-info result-check` refuses the non-JSON number forms `01`, `+1`, `1.`, `.5` and `-01` with exit 2, as it did
  Infinity and NaN. `-0`, `1e5`, `1E+2`, `0.5e-3` and `-1.5` stay valid (R20).

**The EXTRA_FAST_CMD guard's structural rule (core-0-8-0-guard)**

A guard tightening for `EXTRA_FAST_CMD`: one structural rule instead of a chase over spellings, a smaller cap and a
depth limit. Nothing the old guard refused runs now (R7), including past the depth limit: there the guard reads the
whole line read so far as the old guard does (quote marks and backslashes out) and refuses a `{` followed later by `,`
or `..`, because such a group could expand into a key name. A `++` or `--` split by quote marks or backslashes is read
the same way.

**Changed: the structural rule (R1)**
- A guard key (`AV_GUARD_KEYS`, `AV_STEP_HIDDEN_KEYS`) not preceded by a name character, `$` or `{` and followed
  directly by an expansion start (`${`, `$(`, `$name`, `$1`, `$@`, `$*`, `$#`, `$?`, `$$`, `$!`, `$-` or a backquote),
  after any quote marks or backslashes, is refused naming the key, with no `=` needed and whatever the expansion holds
  (`${e:-=x}`, `$(echo =x)`, `$SUFFIX` with `SUFFIX==x` in the config). The split spellings are covered
  (`PROTECTED_"TESTS"$e`, `PROTECTED_TEST\S$e`, `SPEC'S_DIR'$*`, and a key split by `$'..'` or `$".."`:
  `PROTECTED_$'TESTS'`). This closes review r3's four bypasses (a split key and two expansions, a bare `{` in `${ }`,
  a backquote in `"..."` in an expansion, an `=` from an expansion's value).

**Changed: `$'..'` and `$".."` after a key (R2, with D-1)**
- A guard key followed (after any `+`, quote marks and backslashes) by `$'` or `$"` whose string has a confident end
  is refused (`env PROTECTED_TESTS$'\075x'`, `env PROTECTED_TESTS$''=x`). By D-1 A the clause also covers the split key,
  split by quote marks, backslashes, `$'..'` or `$".."` between its letters (`export PROTECTED_"TESTS"$'\075'=x`,
  `env PROTECTED_$'TESTS'$'\075'x`). With no confident end the guard decides as before: a `$` before a closing
  quote is a regex anchor and runs (`grep -q '^BASE_BRANCH$' f || <step>`), and the line is refused when an `=`, `++`
  or `--` follows.

**Changed: `+` and arithmetic forms (R3)**
- A guard key followed by `+` and then an expansion start is refused (`export PROTECTED_TESTS+$e=x`,
  `export PROTECTED_TESTS+$()=x`, `export PROTECTED_TESTS+"$e"=x`).
- On a line with arithmetic (`((`, `$[`, `[[`, `:(` or the word `let`), a key followed by blanks and then an expansion
  start is refused (`((PROTECTED_TESTS $e = 1))`). `echo PROTECTED_TESTS $e` still runs.

**Changed: the cap is 1,024 bytes, was 4,096 (R4)**
- A line over 1,024 bytes is refused before any scan, with `EXTRA_FAST_CMD is over 1024 bytes (<n>)`. Bytes are
  counted, not characters. Review r3 measured 15 to 30 s for a line just under the old cap.

**Changed: the depth limit of 32 (R5)**
- `av_guard_end` and `av_guard_dq` read at most 32 levels of nesting; deeper is "no confident end", so the line is
  refused when an `=`, `++` or `--` follows the key and runs otherwise. One more false refusal comes with it: past 32
  levels of nesting after a key, a `{` anywhere on the line followed later by `,` or `..`, quoted or not, closed or
  not, refuses the line (`echo $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo {a,` exits 2), because past the
  limit the guard can't tell quoting.
  The line is also refused when a `++` or `--` follows, spelled with quote marks or backslashes inside it (`echo
  $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo +"+"` exits 2). For every line of at most 1,024 bytes the guard
  exits 0 or 2, never 139. The depth counter (`AV_GD`) is set to 0 when the guard loads and inside
  `av_extra_fast_guard`, so a value in the caller's environment changes nothing.

**Fixed: B-90 and B-96**
- B-90: 2,000 `${` under the old cap overflowed bash's stack (exit 139), and a line just under the old cap took 15 to
  30 s to scan. The line is now over the cap and exits 2 with the cap's message; nesting inside the cap stops at 32.
  (The backlog's B-90 is the stack overflow and the cost just under the cap.)
- B-96: review r3's four bypasses (a split key and two expansions, a bare `{` in `${ }`, a backquote in `"..."` in an
  expansion, an `=` from an expansion's value). The structural rule (R1) closes them.

**Measured cost (the cost test, on the ship branch, at the 1,024-byte cap)**
- Worst shape: 0.571 s (`$SPECS_DIR${` repeated; 0.573 s when re-measured on this branch), inside S6's 2 s exit
  criterion and R6's 5 s test bound.
- `$SPECS_DIR"$(` repeated 0.427 s, `$PROTECTED_TESTS"$(` repeated 0.327 s, `SPECS_DIR"$(` repeated 0.001 s;
  500 nested `${` or `$(` after `$SPECS_DIR` (1,015 bytes) 0.011 s; 336 nested `"$(` (1,023 bytes) 0.008 s.
- B-90's 4,014-byte line is refused by the cap in 0.000 s (it was exit 139).

The guard's new false refusals, by design (it fails closed; each step runs from a script file): a line over 1,024
bytes; a guard key directly before an expansion, even when the line only reads the key (`grep "PROTECTED_TESTS$x" f`,
`printf '%s\n' PROTECTED_TESTS"$x-tail"=value`, `echo SPECS_DIR$1`); `grep -q '^BASE_BRANCH$' f && echo 'done'` (a regex
anchor before a closing quote, then another quote mark later on the line); and, past the depth limit, a `{` followed
later by `,` or `..`, or a `++` or `--` spelled with quote marks or backslashes. MIGRATION.md lists them.

**Tests:**
- New test files, all mode 100755, shellcheck clean, with no twelve-digit run (`git diff --name-only --diff-filter=A
  0082910 HEAD -- tests/` lists 37 test files and the fixture `tests/fixtures/guard-main-config.sh`, all below):
  - verify (core-0-8-0-verify): `test-kit-info-scan-excludes-0-8-0.sh`, `test-tools-na-install-0-8-0.sh` (review r1:
    exit 4 after `--install`'s install), `test-tools-na-version-0-8-0.sh`, `test-verify-attention-0-8-0.sh`,
    `test-verify-attention-ws-section-0-8-0.sh` (review r1: a clean workspace repo's section),
    `test-verify-guard-keys-b68-0-8-0.sh`, `test-verify-guard-keys-b68-r9-0-8-0.sh` (review r1: quoted delimiters,
    `++N`/`--N`, brace groups, ANSI-C), `test-verify-guard-keys-b68-r10-0-8-0.sh` (review r2: quoted expansions,
    `$"..."`, cross-nesting, split key, the cap), `test-verify-scan-excludes-0-8-0.sh`,
    `test-verify-scanners-all-0-8-0.sh` and `test-verify-semgrep-probe-kit-0-8-0.sh`.
  - install (core-0-8-0-install): `test-install-extra-rules-0-8-0.sh`, `test-install-pending-0-8-0.sh`,
    `test-install-review-0-8-0.sh`, `test-install-review-r2-0-8-0.sh`, `test-install-review-r3-0-8-0.sh` and
    `test-kit-info-install-extra-rules-0-8-0.sh`.
  - ratchet (core-0-8-0-ratchet): `test-verify-ratchet-0-8-0.sh`, `test-verify-ratchet-counts-0-8-0.sh`,
    `test-verify-ratchet-mode-0-8-0.sh` and `test-verify-ratchet-review-r1-0-8-0.sh`.
  - review (core-0-8-0-review): `test-hawthorne-second-opinion-0-8-0.sh`, `test-result-schema-0-8-0.sh`,
    `test-review-keys-0-8-0.sh`, `test-verify-result-0-8-0.sh` and `test-review-fixes-0-8-0.sh` (the review's fix
    round).
  - lean (core-0-8-0-lean): `test-result-advisory-0-8-0.sh`, `test-lean-keys-0-8-0.sh`,
    `test-core-rules-comments-0-8-0.sh`, `test-result-r2-fixes-0-8-0.sh` and `test-lean-keys-r1-0-8-0.sh` (review r1).
  - guard (core-0-8-0-guard): `test-verify-guard-cost-0-8-0.sh` (prints each shape's time as `# cost <shape>: <seconds>
    s`), `test-verify-guard-structural-0-8-0.sh`, `test-verify-guard-r1-0-8-0.sh` (review r1's F1-F3 cases),
    `test-verify-guard-r2-0-8-0.sh` (review r2's N1 and N2), `test-verify-guard-r3-0-8-0.sh` (review r3's P1 and P2) and
    `test-verify-guard-r4-0-8-0.sh` (review r4's Q1), with `tests/fixtures/guard-main-config.sh`, main's
    `lib/verify/config.sh` as the stage started, frozen for R7's "nothing loosens" property.
  - The web mock's `tests/mocks/web/kit/adapter.conf` gained one line for each of `INSTALL_EXTRA_RULES`,
    `SCAN_EXCLUDES_UNTRACKED`, `TASK_SIZE_NOTE` and the second opinion's keys (an addition; mocks take additions only).
- Locked or pinned test files the user edited, each at a check-in in its own commit naming the decision:
  - verify: `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv`, one added line each for
    `SCAN_EXCLUDES_UNTRACKED` (`2400b07`, core-0-8-0-verify D-3 A).
  - install: the same two fixtures, a line each for `INSTALL_EXTRA_RULES` (`ff3d01c`, core-0-8-0-install D-2 A).
  - review: the same two fixtures, `tests/fixtures/render-0.4.0.sha256`, and `tests/test-pipeline-agents.sh`,
    `tests/test-pipeline-skills.sh` and `tests/test-pipeline.sh`, for the second opinion's keys in the reviewer, decide
    and formal-model sources (`d791f2c`, core-0-8-0-review, at the 2026-12-11 check-in).
  - lean: the same fixtures, render sums and `tests/test-pipeline-agents.sh`, `tests/test-pipeline-rules.sh` and
    `tests/test-pipeline.sh`, for the lean, advisory and backlog lines, `TASK_SIZE_NOTE` and the rules key list
    (`81b67c9`, core-0-8-0-lean D-1 A).
  - guard: `tests/test-verify-guard-keys-b68-r10-0-8-0.sh` drops the `PROTECTED_TESTS"$x-tail"=value` control (end to
    end on both mocks and in the direct list) and shrinks its "at the cap" filler from 3,805 to 1,005 bytes
    (`05919fe`, by the user at the 2026-12-12 check-in); `tests/test-verify-guard-r1-0-8-0.sh` and
    `tests/test-verify-guard-structural-0-8-0.sh` now fail when their end-to-end setup fails (`748b5f3`, review r2 N3,
    B-113, by the user at the 2026-12-13 check-in).
  - release-0-8-0: `tests/test-backlog-seed.sh` no longer pins a seeded entry's target, so B-51 and B-52 can move to
    their later releases (`bf4721d`, B-78, campaign D-4 A, by the user at the S7 check-in); it has 48 checks, was 50.
  Every other 0.7.0 test file passes unchanged.

**Known limits** (accepted for 0.8.0)

agent-verify and the guard keys (core-0-8-0-verify):
- The guard (B-68): R5's false refusals above are by design: the guard is fail-closed.
- Beyond that list, more read-only spellings are refused: `grep KEY -- f` (a key, blanks, then a bare `--`); `--KEY` or
  `++KEY` directly before a key, anywhere on the line; `KEY =~ x` with a bare key (the `=` is read as an assignment);
  `KEY++x`, `KEY--x` (`++` or `--` directly after a key, whatever follows); `KEY{a,b}` (a brace group with `,`, `..` or
  `=` right after a key); `-- KEY` with a blank on a line that also holds `[[`, `$[` or `:(`; and a key followed by an
  expansion whose end the scan can't find (unbalanced, a `case` pattern) with an `=`, `++` or `--` later on the line.
- The scan of an expansion's end is bash's rules in a small scanner, not bash's parser: a form it misreads without
  noticing (an exotic nesting of quotes inside a here-document or a `$(( ))` with a quoted `)`) can still let a line
  through. The property test's generator covers quoted and escaped `}`, `)`, `(`, `{` and backquotes, `case`, nested
  `$( )`, `${ }` inside `$( )` and the reverse, and double-quoted and `$"..."` forms.
- Review r2 fixes: a double-quoted string after a key that starts with an expansion is no longer removed whole (only its
  quote marks are dropped, so an `=` inside it counts); `$"..."` is read as a double-quoted string; `${ }` inside
  `$( )` and the reverse is read whole; the split-key check no longer depends on the raw line not naming the key; and a
  line over 4096 bytes was refused before any scan (the scan's cost grew about cubically with a long line). The cap is
  1,024 bytes since core-0-8-0-guard (R4).
- More false refusals by design: a key spelled with quote marks or a backslash, then `${`, `$(` or a backquote, is
  refused when the line holds an `=` anywhere, before the key too (`X=1 grep PROTECTED_"TESTS"${e} f`); and an
  `EXTRA_FAST_CMD` over 4096 bytes (now over 1,024: move it into a script file). core-0-8-0-verify no longer refused a
  double-quoted string with text after an expansion (`PROTECTED_TESTS"$x-tail"=value`: bash sets nothing there), and
  the user's locked edit `05919fe` dropped that control; core-0-8-0-guard's structural rule refuses it again, because
  a key directly before an expansion is refused (below, and MIGRATION.md).
- Review r3 (`review-r3.md`) found more lines the guard lets through, all let through by 0.7.0's guard too: a split key
  followed by a simple expansion (`$e`) before `${`, `$(` or a backquote; a bare `{` inside `${ }`; a backquote inside
  a double-quoted string; and an `=` that comes from an expansion's value or sits inside the operator (`KEY${e:-=x}`,
  `KEY+$e=x`, or a config value such as `SUFFIX==x` used as `KEY$SUFFIX`). Fixed in 0.8.0 by core-0-8-0-guard (B-96,
  campaign core-0-8-0 D-6 A): its structural rule refuses any key followed directly by an expansion. About 2000 nested
  `${` after a key, under the old cap, crashed the guard with exit 139 (the step still didn't run), and lines just
  under the old cap took up to 30 s (B-90): fixed by core-0-8-0-guard's 1,024-byte cap and depth limit of 32.
- Not read, as before: a name built by an expansion or spelled with an ANSI-C escape inside it, and a key set through
  `read`, `printf -v`, `mapfile`, a `for` loop or a nameref.
- `SCAN_EXCLUDES_UNTRACKED`: an empty item or a newline inside an item can't be written in `adapter.conf`, so neither
  is tested (backlog B-87).
- The anchored `--exclude /<item>` form was tested against a stub that reads gitignore syntax, not a real semgrep. If a
  real semgrep reads it differently, `audit` scans more, never less (B-87).
- `full`: when a scanner failed and then a module's `attention` call fails, the run fails with no stamp and prints the
  `scanners failed:` list, but the FAIL line names only the attention call, with no `also failed` suffix.
- A crash in the kit's semgrep probe is recognised by exit codes 129 to 159; a lower exit reads as `kit_probe_tool
  exited N` (still not working).

The installer (core-0-8-0-install):
- A header file is copied byte for byte and never rendered: `kit-info render` does not expand anything in it.
- No `kit-info health` or `kit-info tidy` line reports pending copies. They are listed only in the install summary.
- No pending copies for the marked blocks (they are rewritten every install) or for `~/.claude/settings.json` (which
  has its backup).
- Review findings left open, each in the backlog:
  - B-79: a kept file named `X` and one named `X.diff` collide under `pending/`.
  - B-80: a header item changed to a block item for the same target is still listed as "no longer installed".
  - B-81: a target reached through a symlink under HOME gets its copy at `pending//<absolute path>`.
  - B-82: under a HOME with a trailing slash, every `~/` `INSTALL_EXTRA_RULES` item is refused. A fix would loosen a
    refusal, so it needs its own review.
  - B-83: on a case-insensitive filesystem, R4 compares paths as strings; a signal during the swap can leave
    `pending.new.*` or `pending.old.*` behind.
  - B-84: the swap's failure paths have no tests yet. The link-destination protection covers `~/.claude/settings.json`
    as well as CLAUDE.md and the Codex file.
  - B-86: under a setgid TMPDIR, `pending/` is mode 2700 (still owner-only), so the mode-700 check fails there.

The lint ratchet (core-0-8-0-ratchet):
- Renames: a renamed file has no baseline row under its new name, so it counts as new (above the baseline) until the
  baseline is accepted again.
- pyright and mypy findings aren't counted (py typecheck exits 3).
- A commit straight onto the base branch (design section 6): the baseline is read from the merge-base, so there the
  baseline and the code it covers arrive together.
- `--accept` isn't covered by the shell guard or a run's policy, unlike a kit `user` mode; it has only the Claude Code
  and terminal check (D-1 A).
- The verify skill doesn't name the mode yet: `skills/verify/SKILL.md` can't change while skills are pinned by
  `tests/fixtures/render-0.4.0.sha256`.
- A first `REPO_CONFIG` entry under `.agent/` puts the baseline there, where `diff` never looks and git usually ignores
  it.
- In js scripts, quoted arguments, backslashes, newlines and the characters the shell rewrites (`$`, `~`, `{`, `!`, `#`)
  make `counts` answer 3 (for example `eslint 'src/**'`, `eslint ${DIR:-src}`). `* ? [` patterns still count.
- js `counts` answers 3 for a package with a `pre<script>` or `post<script>` for its lint script or its typecheck
  script, because npm runs them and a count can't see them. Such a step fails as on 0.7.0.
- js typecheck keys are root-relative with `..` resolved. A tsc path that still lies outside the root after that stays
  an absolute, normalised path.
- Follow-up: the driver doesn't refuse to hold a failed step whose counts total 0 (the review's backstop). The locked
  R8 property in `tests/test-verify-ratchet-0-8-0.sh` expects a hold when every count is at or below its baseline, zero
  findings included, so it needs a locked-test edit first.
- Follow-up: a step killed by a signal (exit 128 or more) can still be held. Consider holding only on exit 1 or 2.
- Follow-up: ADAPTER.md's `counts` row should say that a module answers 3 unless every way the step can fail shows up
  in its count (ADAPTER.md was outside the fix round's files).
- Follow-up: a run with a guard key from the environment (`BASE_BRANCH`) can still write a trusted stamp; this predates
  the ratchet.
- `ratchet --accept` across several repos isn't atomic: a failed write in a later repo leaves earlier repos written.
- Several `VERIFY_STACKS` modules in one repo each reload the baseline, so a bad baseline warns once per module. The
  summary deduplicates it.
- In a workspace, the root `current.tsv` has a sixth, leading column: the repo name.
- `ratchet` skips the "repo isn't kit-enabled" note and the base-missing warnings.
- In `ratchet` mode, a file with no baseline row counts as above, and a baseline row with no current count counts as
  below.
- R5's "no merge-base" is tested only through a missing base branch. An unrelated history already fails at "changed
  files".

Any reviewer, one output schema (core-0-8-0-review):
- The second opinion gets no schema: `--output-schema` (Codex) and `--json-schema` (Claude) aren't passed, so the
  reviewer writes the JSON twin itself and checks it. Backlog.
- Nothing reads the JSON results in 0.8.0. `kit-status`, `kit-metrics` and the morning report keep reading the markdown
  and the summary line.
- WORKFLOW-RULES' "review with a Codex second opinion" and the ship skill's "Claude + Codex review" description still
  say Codex whatever the keys hold; tests pin the former. Backlog.
- In a multi-repo workspace at the default `SECOND_OPINION_CMD`, the reviewer's "once per changed repo" second opinion
  has no `<repo>` to fill, and the same step forbids `cd … &&`, so each per-repo run is the same command from the same
  directory (review r1 finding 2, B-102; fixing it needs the user's edit to the pinned reviewer text and its render
  sums, or to the default). core-0-8-0-lean added guidance only: ADAPTER.md and MIGRATION.md tell a workspace kit to set
  `codex -C <repo> review --base <base>`. Its health warning was deferred (B-105, below), and the default and the
  reviewer text are unchanged. Follow-up.
- Review r2 (`review-r2.md`, D-3 C), fixed in 0.8.0 by core-0-8-0-lean (R17-R20): a step label holding a control
  character other than tab, LF or CR leaves no result file; a failing step's label with a newline gives a summary
  result-check refuses; a `$ref` to a non-definition object checks nothing; and result-check accepts the number forms
  `01`, `+1` and `1.`. None of these remains.
- `kit-info tools` doesn't check the second-opinion tool. A kit that changes it lists the tool in its own
  `CHECK_TOOLS`.
- The dry run checks only what a run never does (`hw_forbidden`). A second opinion that only the kit's guard blocks, or
  that the overlay's rules would refuse, gets no row. `hw_rule_problem` would flag the default `codex exec "x"`, so it
  isn't used.
- Kit modes write no result file: a kit mode runs the kit's script, so the core never prints the last line the result
  comes from. `audit`, `e2e` and `formal` do write one.
- A run that exits before `LOGDIR` is made (an unapproved config, not a git repo, an unknown mode or argument) leaves an
  earlier run's `<mode>-result.json` in place. That file was written by a run that exited 0, but a reader could take it
  for the latest run. Removing it earlier needs `bin/agent-verify`. Follow-up.
- The result writer renames its temp file with `mv -T`, which is GNU coreutils; a system without it writes no result
  and prints the one stderr line.

Lean code and the task-size note (core-0-8-0-lean):
- B-105: R13's workspace WARN for a `SECOND_OPINION_CMD` that names no `<repo>` is deferred (D-2 B): it needs edits to
  locked tests. A workspace kit at the default key gets the guidance above, not a health warning.
- B-106: a bash string can't hold NUL, so R17 covers 0x01-0x1f; a label can't hold 0x00.
- The summary blanking uses `[[:cntrl:]]`, so DEL (0x7f) and, in a UTF-8 locale, C1 characters also become spaces: wider
  than R18's "below 0x20", and still one line.
- The lean and comment rules are agent text. Nothing measures them; only the reviewer's `[advisory]` lines act on them,
  and they never change a verdict.

The EXTRA_FAST_CMD guard's structural rule (core-0-8-0-guard): what the guard still doesn't read. The scanners and the
repo's other checks are the second layer for these.
- A key name built by an expansion (`$a$b` where the pieces join into a guard key) isn't read: the guard never runs
  anything and never reads an expansion's value.
- A key set without an `=` on the line isn't seen (the guard looks for `=`, `++` and `--` after a key).
- A key named inside a brace alternation (`env {PROTECTED_TESTS,X}=x <step>`, `export {PROTECTED_TESTS,X}=x`) or
  after an empty positional parameter (`env $1PROTECTED_TESTS=x <step>`) still sets it and runs, as on 0.7.0 (review
  r1; backlog follow-ups for a later release).
- B-89's and B-96's forms reached through `$KEY` or `${KEY...}` (reading a key, never setting it) are out of scope
  (requirements.md, "Out of scope") and stay with the scanners.
- Review r3's findings 2 and 3 (a bare `{` in `${ }`, a backquote inside `"..."`) aren't fixed in the scanners: every
  repro has the key directly before the expansion, so R1 refuses it. A form that doesn't put a key there still reaches
  the scanners as before.
- The four false refusals above, the one past the depth limit (a `{` followed later by `,` or `..` after more than 32
  levels of nesting, quoted or not, closed or not, or a `++` or `--` spelled with quote marks or backslashes), and any
  line over 1,024 bytes, are refused even when harmless; a script file is the way out.
- The hook guards (`hooks/kit-guard-*.sh`) and Hawthorne's guard are unchanged.
- Open after review r5 (nothing open): review r2 (`review-r2.md`) read the r1 fix round alone and confirmed three
  findings; review r3 read the r2 fix round alone and confirmed three more; review r4 read the r3 fix round alone and
  confirmed two; review r5 read the r4 fix round alone and approved under campaign D-10 A's stopping rule (no line that
  sets a key gets through; its two docs findings are fixed here).
  - N1 (low), N2 (medium) and N3 (low) are fixed. N1 and N2: the brace trigger fires only when a scan stopped at the
    depth limit. `tests/test-verify-guard-r2-0-8-0.sh` holds the cases. N3: `748b5f3` (the user's locked edit) makes the
    r1 and structural files fail when their end-to-end setup fails.
  - Review r3's P1, P2 and P3 are fixed by the r3 fix round. P1 and P2: past the depth limit the brace check reads the
    whole line read so far plus the rest as `u2t` is read, and matches a `{` followed anywhere later by `,` or `..`
    (`tests/test-verify-guard-r3-0-8-0.sh` holds the cases). P3: the wider false refusal that costs is documented in
    the depth-limit entry above and in MIGRATION.md's list. R7 holds past the depth limit.
  - Review r4's Q1 and Q2 are fixed by the r4 fix round. Q1: past the depth limit a `++` or `--` split by a quote mark,
    a backslash, `''`, `$'..'` or `$".."` is read as `u2t` reads it (`av_guard_ops`), so main's refusal holds
    (`tests/test-verify-guard-r4-0-8-0.sh` holds the cases). Q2: the `av_extra_fast_guard` comment states the one
    past-depth rule.

## 0.7.0 (2026-12-09)

A minor release of four specs: kit-status and kit-info (core-0-7-0-status), tidy (core-0-7-0-tidy), the renamed
pipeline skill (core-0-7-0-overstreet) and the backlog (core-0-7-0-backlog). The interface it adds is 3 adapter keys
(`FORECAST_WORKDAYS`, `REPO_CONFIG_EDIT`, `REPO_DECISIONS_FILE`), each defaulting to 0.6.2's behaviour, and no new
adapter.sh function. It changes one default: `SKILL_SHIP` is now `overstreet` (was `ship`), because Claude Code ships
its own `/ship`, which takes that name in interactive sessions and commits, pushes and opens a PR. It adds
`kit-status --all`, `kit-status backlog` (`add`, `set`, `list`, `show`, `export`), `kit-info tidy`,
`kit-info bug-report` and `kit-info notify-test`. [MIGRATION.md](MIGRATION.md) has the section `## 0.6.2 to 0.7.0`,
with each key, the new default and the steps. With none of the new inputs present, every kit-status output is 0.6.2's
except the six behaviour changes listed first under kit-status, the next actions, which name `/overstreet` (the new
`SKILL_SHIP` default, below), and a repo decision log that already exists at `<specs dir>/decisions.md`, whose entries
now show on the screen, `--line`, `--check` and `--report` (R13 to R15). These change behaviour:

**kit-status and kit-info (core-0-7-0-status)**

A minor release: three adapter keys, each defaulting to 0.6.2's behaviour, a `kit-status --all` flag and two
`kit-info` commands.

**Behaviour changes with no new input** (D-3 A: each row states its change, and no locked test pins the old output)
- **R9: answering a decision unblocks the task waiting on it.** `kit-status decision answer <slug> D-<n>` with
  `decided`, `deferred-with-default` or `decided-by-hawthorne` sets back every task of the spec that is blocked by hand
  with a reason naming exactly `D-<n>` and no other decision: to `in_progress` if it had started, else `pending`, with
  its reason cleared and a history entry (`by: decision`). It prints `Unblocked by the answer: <ids>`. A reason naming
  another decision as well, or none, leaves the task blocked, and the "Marked blocked by hand" line lists it as before.
  A `superseded` answer and an answer in the repo log unblock nothing.
- **R10: a Hawthorne run parks a task that was blocked by hand before it started** (park kind `hand`), instead of
  importing it as ready. The morning report says "it was blocked before the run: <reason>".
- **R11: `hawthorne questions` lists two more things per spec:** the tasks plan.md gives no verify command, and the
  tasks already blocked by hand or waiting on a decision, with why.
- **R17: `kit-status <slug>` and `kit-status <slug> --line` for a spec with a directory but no status file** give its
  tasks.md progress (`<ticked>/<total> boxes ticked in tasks.md`, or `no tasks.md`) and the next step
  (`kit-status init <slug> && kit-status sync <slug>`), and **exit 0, not 2**. `--json` still refuses (exit 2), so
  Hawthorne and Moab read such a spec as untracked, as before.
- **R23: a milestone with a target and a remaining task blocked by hand is `at-risk`** (unless its target has passed),
  and the detail, screen and report name the blocked tasks: `at risk: blocked by hand (T4, T7)`.
- **R26: `kit-status --report` lists a spec in `pr-open`** under "Decisions or help needed" as
  `<title>: the pull request needs reviewers`.

**New adapter keys** (R1, R2; each has an ADAPTER.md row, a MIGRATION.md "New adapter keys" row and a value in the
web mock; none is an `AGENT_*` or `SKILL_*` key)
- `REPO_CONFIG_EDIT` (default: the first `REPO_CONFIG` entry): the `REPO_CONFIG` file the core's "edit this file"
  hints name (slot fixes, the /onboard brief, base-branch errors, report warnings), for a kit that approves only some
  of its config files (RD-4, repo D-4 A). ADAPTER.md's "Approved config" says such a kit sets it (R4).
- `REPO_DECISIONS_FILE` (default: `<SPECS_DIR>/decisions.md`): where the repo decision log lives, relative to the main
  checkout. Every reader and writer of the `repo` log uses it (R12).
- `FORECAST_WORKDAYS` (default: every day counts): the days kit-status forecasts count, as day names, ranges and
  commas (`mon-fri`, `sun-thu`, `fri-mon` wraps). The forecast basis then says `working days (<value>)`, and a
  milestone's estimate falls on a working day (R19 to R21).
- An invalid value (`REPO_CONFIG_EDIT` that isn't a `REPO_CONFIG` entry, a `FORECAST_WORKDAYS` that doesn't parse, a
  `REPO_DECISIONS_FILE` that is absolute or holds `..`) FAILs `kit-info health` `adapter` naming the key, and every
  command that reads it uses the default.

**New commands**
- `kit-status --all` (R25): the screen with the finished specs too (closed, or deployed to every planned stage), after
  the active ones under a `Finished:` heading. Without `--all` the screen is 0.6.2's.
- `kit-info bug-report [--cmd <text>] [--output-file <file>]` (R27 to R29, RD-6, repo D-6 A): writes
  `.agent/bug-reports/<UTC timestamp>.md` (mode 600) at the top of the checkout it runs in, holding the core's and the
  kit's versions, `kit-info health --no-verify`, `kit-info slots`, and, when given, the command's text and its output
  (from `--output-file`, or from stdin when stdin isn't a terminal). **It never runs `--cmd`** (D-1 A): the text is
  only recorded. Everything goes through the report scrubber with the kit's `IDENTIFIER_PATTERNS`, then the host name,
  user name, home and core directories, and repo directory names become `[host]`, `[user]`, `[path]` and `[repo]`. If
  any step of the scrub fails, nothing is written and it exits 2; outside a git repo it exits 2. It prints the file's
  path and the number of values replaced, and the file ends with a line asking the user to read it before carrying it
  to another machine.
- `kit-info notify-test` (R30, RD-7.2, repo D-7 A): resolves the notifier as a heartbeat does (`$HAWTHORNE_NOTIFY`,
  else `NOTIFY_CMD` on PATH), sends ADAPTER.md's pinned heartbeat line
  `{"message":"hawthorne: 0/0 tasks done, 0 parked, running","cwd":"/hawthorne"}` with the heartbeat's timeout (20 s,
  or `HW_NOTIFY_SECS`), and prints `sent (exit 0)`, `not sent: exited <n>`, `not sent: timed out after <secs> s` or
  `not sent: <why it didn't resolve>` (`no notifier set` when there is none), on one line, with the notifier's own
  output dropped. It exits 0 when sent and 1 otherwise. The heartbeat, `kit-info health` and this command now share one
  notifier lookup (`lib/notify.sh`); the heartbeat's timeout, notes and messages, and health's wording, are 0.6.2's.

**New optional inputs**
- **A `tasks.md` column in plan.md's Task index** (R5 to R8, C-26), as the last column after `goal`: the tasks.md
  items each task covers (`2.1, 2.2`, `T3`). `sync` reads it, the view counts a task's box ticked when every item it
  lists is ticked, and `--check` reports an item that isn't a box. Without the column, the table reads as in 0.6.2,
  a goal holding `|` included. The planner agent says when to write it: when tasks.md's numbering isn't the plan's.
- **A `done when` column in requirements.md's Milestones** (R22, R24, C-46): a fourth column headed `done when`
  (any case), holding a phase name or `deployed:<stage>`. A fourth column with any other header is ignored, as in 0.6.2.
  The milestone is done once the spec reaches it, dated by the first history entry that did (a redeploy doesn't move
  it), with no `mark milestone` (a `mark milestone` date still wins). The view computes it and never writes it. The
  detail reads `done <date> (phase <p>)` or `(stage <s>)` (D-6 A), and `--json` gives `done_by` only for a milestone
  with a `done when` value. `sync` refuses any other value, naming the milestone.
- **`bugfix.md` read as a spec's requirements** (R16, C-37) when there is no requirements.md: for the next action,
  `--check` and `sync`'s title and milestones.
- **A `READY — <qualifier>` evidence line** (R18, C-38): in `verified`, `handoff` or `pr-open`, the spec's `--line`
  and screen block add `READY — <qualifier>`, and `--report` adds `<title>: verified, with a caveat: <qualifier>` to its
  risks. Plain `READY` adds nothing.
- **The repo decision log on every surface** (R13 to R15, C-36): with open entries, the screen shows
  `repo decisions: <n> open, waiting on you: <ids>` and `--line` adds ` · repo: <n> decision(s) waiting on you
  (/decide repo)`, also with no active spec; `--check` checks the log as a spec's (findings under `repo`); `--report`
  lists its open entries as `Across the project: <question>` and its decided ones under "Done". The prefix's count is
  still the specs' count.

**Docs and skills**
- The status, hawthorne and decide skills describe `--all`, the repo line, the qualifier, done-when milestones, working
  days, the `hand` park kind, the new `questions` sections and an answer's unblock (T23).
- `bin/kit-status`'s and `bin/kit-info`'s headers list the new flag and commands, and AGENTS.md's `--help` ranges match
  (R34). ADAPTER.md's "Notifier" names the shared lookup.

**Tidy (core-0-7-0-tidy)**

A minor release addition: one new `kit-info` command, one new `kit-info health` line and one new rules section. No new
adapter key. With no linked worktree that has been idle for 7 days, `kit-info health` prints what it did in 0.6.2.

**New command**
- `kit-info tidy [--days <n>] [--no-sessions] [--script]` (R1 to R14, R17): lists what is stale in each repo of the
  kit: its linked worktrees, its `worktree-*` branches and its `BRANCH_PREFIX` branches. Each row shows its age, what
  holds its commits, and a verdict (`clean up`, or `kept: <why>`; a worktree whose `git status` fails is
  `kept: status unreadable`, and one with a populated submodule is `kept: submodules`, because git refuses to remove it
  and the script never uses `--force`). A summary line follows, with the counts of stale worktrees, branches and
  sessions, and how many are to clean up.
  - `--days <n>` sets the idle age, from 0 to 3650 (default 7). Anything else prints the usage line and exits 2, before
    anything is read.
  - `--no-sessions` skips the sessions list, so the claude CLI is never called.
  - `--script` prints an action script instead of the listing: an `rm_worktree` guard that removes a worktree only
    while its HEAD is still the commit that was listed (D-6 A), `worktree prune`, and a `del_branch` guard that
    deletes a branch only if it still points at the commit that was listed. Either guard stops the script, naming
    both commits, when something moved. It never uses `--force`. A session is only ever a `#` comment in it, never a
    command. With nothing to clean it prints the nothing-to-clean form. You read the script and run it yourself.
  - **`kit-info tidy` and `--script` write nothing.** Every git call is read-only and takes no optional locks, so not
    even an index is refreshed. A property test checks this on 40 or more generated repos.
  - Sessions come from `claude agents --json --all --cwd <root>` with a 20 s timeout (`timeout -k 2`: the CLI is killed
    2 s after the first signal if it ignores it; see Known limits for its children), and stdin from `/dev/null`
    (D-1 A). Any failure prints `sessions: not checked: <why>` and the listing goes on. Claude Code's own files under
    `~/.claude/` are never read.
  - **D-4's answer (A):** only the base branch, or a remote-tracking branch of the base, holds a `BRANCH_PREFIX`
    branch. A `BRANCH_PREFIX` branch that only another `BRANCH_PREFIX` branch holds (a stacked stage) is listed
    `kept: unmerged` and is never in the script. `BRANCH_PREFIX` branches still hold `worktree-*` branches.
  - An unreadable repo is named, the other repos still list, and the exit is 1. Outside a kit root it refuses as
    `kit-info repos` does (exit 2).

**New health line**
- `kit-info health` prints `WARN tidy <repo>: <n> merged worktrees idle 7+ days: kit-info tidy lists them, and
  kit-info tidy --script prints their cleanup`, one line per repo that has any (R15). It counts the worktrees the
  script would remove: idle 7 days or more, held (by the base, its remote-tracking branch, or a `BRANCH_PREFIX`
  branch), clean, readable, with no populated submodule, unlocked, and not the checkout you are in. A WARN
  never makes health exit 1, and with no such worktree health's output is unchanged. Health never calls the claude
  CLI.

**New rule**
- `rules/CORE-RULES.md` gains `## Background work` after `## Status` (R16, D-2 A): wait for a notification instead of
  polling, use Monitor only for what nothing notifies, stop what you started, and leave cleanup of worktrees,
  branches and sessions to the user through `kit-info tidy --script`. It is four bullets (8 lines with its heading) and
  carries R16's clauses: Monitor with a timeout sized to the job and never as a timer, name what you leave running and
  why, and give the cleanup as an action script. No agent prompt or skill changed, so no render sum moved.

**Docs**
- `bin/kit-info`'s header lists `tidy`, and AGENTS.md's `kit-info` `--help` range matches (R17). AGENTS.md says
  `kit-info tidy` is read-only and its script is the user's.

**/overstreet (core-0-7-0-overstreet)**

A minor release change: one adapter default changes, and `kit-info health` gains one warning. No new adapter key. A kit
that sets its own `SKILL_SHIP` sees no change in what it installs.

**Changed default**
- `SKILL_SHIP` defaults to `overstreet` (was `ship`) (R1 to R4, R7). With no override, the pipeline skill installs as
  `/overstreet`, its rendered `name:` and heading say `overstreet`, the decide and hawthorne skills say `/overstreet`,
  and kit-status's next actions read `/overstreet <slug> ...`. Claude Code now ships its own `/ship`, which takes that
  name in interactive sessions and commits, pushes and opens a PR, so the old default ran the wrong command.
- An upgrade from a kit that installed `skills/ship/SKILL.md` places `skills/overstreet/SKILL.md` and prunes the old
  file, or keeps it and lists it under Kept if you edited it (R8; the installer already did this).
- Unchanged (R5, R6): the `skills/ship/` source folder, the `BRANCH_PREFIX` default `ship/`, Hawthorne's `--ship` flag
  and `.ship` field, Moab's stage branch names and the `{{SHIP}}` template value. There is no `/ship` alias.

**New health line**
- `kit-info health` prints one `WARN skill-name <KEY>=<value>: Claude Code's own /<value> takes this name in
  interactive sessions[, and it pushes]; set another name, or delete the override for the default (<default>)` per
  `SKILL_*` key whose value is exactly `ship`, `ship-local` or `steward` (R9, R10, D-1 A). ", and it pushes" is added
  for `ship` only. A WARN never makes health exit 1, values are compared whole (`mw-ship` doesn't match), and with no
  such value health's output is unchanged.

**Docs**
- ADAPTER.md's `SKILL_*` row gives `overstreet`, and its `HANDOFF_TEMPLATE` and `SPECS_TRACKED` rows, with
  `lib/adapter.sh`'s `HANDOFF_TEMPLATE` description, name the skill by its key. README.md says the pipeline skill
  installs as `/overstreet` unless the kit's `SKILL_SHIP` says otherwise (R12).

**The backlog (core-0-7-0-backlog)**

A minor release addition: a backlog for work found but not done, with its `kit-status backlog` commands, a Filed for
later section in the morning report and the check-in, one CORE-RULES section and new `--check` lines. No new adapter
key.

**New: the backlog and `kit-status backlog`**
- Work found but not done lives in `<specs dir>/backlog.md`, one `### B-<n>: <title>` entry each, with a kind
  (`follow-up`, `idea`, `kit-issue` or `limit`), a size (`S`, `M`, `L` or `?`), a target milestone, a status and a
  source. The file is written only by `kit-status backlog`, never by hand.
- `kit-status backlog add --kind <k> --title <text> (--text <text> | --text-file <f>) [--source <text>] [--target
  <milestone>] [--size S|M|L|?] [--revisit <text>] [--by <who>]` appends the next B-id. A missing `--size` defaults to
  `?`, the "not sized yet" value (D-6 A); an invalid one is refused.
- `kit-status backlog set B-<n> open | specced <slug> | done <where> | merged B-<m> | dropped --reason <text>`, and
  `set B-<n> target <milestone>|none`, change one entry. `dropped` needs a reason, `done` says where.
- `kit-status backlog list [--kind <k>] [--target <m>] [--status open|all|specced|done|merged|dropped] [--json]` and
  `kit-status backlog show B-<n>` read it, from any checkout.
- Writers run in the main checkout only. In a linked worktree `add` and `set` refuse, and say to list the entry in the
  final message so the lead files it. The `bin/kit-status` header lists the verbs, and AGENTS.md's `--help` range
  matches it.

**New: a kit-issue is redacted, and `backlog export`**
- `add --kind kit-issue` runs its title and text through the kit's `IDENTIFIER_PATTERNS` redaction first, because a kit
  issue may leave the repo. If the redaction can't be applied, or the title is empty after it, nothing is written.
- `kit-status backlog export [--kind <k>] [--status open|all|...]` prints scrubbed markdown for a bug report: source
  lines are dropped, and the output is scrubbed with the same patterns. If they can't be applied, nothing is printed
  and it exits 2.

**New: Filed for later**
- The morning report gains `## Filed for later`: the backlog entries above the mark `hawthorne start` recorded as
  `backlog_at_start` in the run file, one line each (`- B-<n> (<kind>): <title>`), then a pointer to
  `kit-status backlog list`. It says "Nothing was filed for later." when there are none, and "Not recorded for this
  run." for a run with no mark (including one started before this release). It never fails the report.
- `moab checkin` prints the same section for the last finished stage's night, from that stage's run file, and stays
  quiet on any failure.

**New: CORE-RULES' Backlog section**
- `rules/CORE-RULES.md` gains `## Backlog`: anything found but not done goes in the backlog, not in a decision brief
  (a brief is only for a choice someone must make now); worktree agents list entries in their final message and the
  lead files them; run leads may add, and adding never changes an approved spec or plan; a wrong kit tool, guard or
  hook is filed as a `kit-issue`, worked around legitimately, and never patched in the installed kit or the vendored
  core.

**Changed: `kit-status --check`**
- `--check` (with no slug) reads the backlog and prints one MISMATCH line per problem: a duplicate id, an id out of
  order, a missing kind or status line, an unknown kind or status, and a `merged into B-<m>` whose target isn't in the
  file. A file that can't be read is one MISMATCH line. With no backlog file, nothing is printed.

**New: the seed**
- `docs/specs/backlog.md` is seeded with B-1 to B-59 from `seed.tsv`: the 1.0 roadmap rows (each with its target and
  size) and the follow-ups and ideas this spec, the overstreet spec and the campaign left (39 follow-ups and 20
  ideas). `tests/test-backlog-seed.sh` checks each seeded entry against the roadmap.

**Tests**
- New test files, all mode 100755, shellcheck clean, with no twelve-digit run (the tidy, overstreet and backlog files
  need no git history):
  - status (core-0-7-0-status): `test-kit-info-0-7-0-keys.sh`, `test-config-edit-hint.sh`,
    `test-status-tasksmd-column.sh` (with the R31 property: 2000 tables), `test-status-spec-shapes.sh`,
    `test-status-ready-qualifier.sh`, `test-status-all.sh`, `test-status-workdays.sh` (with the R21 property: 5120
    triples), `test-status-milestones-auto.sh`, `test-status-repo-log.sh`, `test-status-answer-unblocks.sh` (with the
    R32 property: 1000 reasons a mock), `test-hawthorne-init-blocked.sh`, `test-kit-info-bug-report.sh`,
    `test-kit-info-notify-test.sh`, and the review round 1 cases `test-status-review-r1-0-7-0.sh`,
    `test-kit-info-review-r1-0-7-0.sh` and `test-kit-info-bug-report-r28-0-7-0.sh`.
  - tidy (core-0-7-0-tidy): `test-kit-info-tidy.sh` (the listing, holders, ages, verdicts, the summary line, `--days`
    bounds, an unreadable repo and `--help`, on both mocks), `test-kit-info-tidy-sessions.sh` (sessions from a stub
    claude, each "not checked" reason, `--no-sessions`, and no read of `~/.claude/`), `test-kit-info-tidy-script.sh`
    (the script's exact shape, R11's forbidden set over 200 or more entries, R12's run in place over 20 or more repos,
    a moved branch or a dirtied worktree stopping the script, and odd paths), `test-kit-info-tidy-readonly.sh` (R13: a
    before and after snapshot of 20 or more repos per mock across four invocations),
    `test-kit-info-tidy-health.sh`, `test-core-rules-background.sh`, `test-kit-info-tidy-review-fixes.sh`
    (regression cases for the review's findings, on both mocks: a failing `git status` is
    `kept: status unreadable`, a nameless session still ages, a CLI that ignores the first signal is killed, a
    populated submodule is `kept: submodules`, and R16's four clauses), `test-kit-info-tidy-moved-head.sh` (D-6 A:
    `rm_worktree` stops on a worktree that got a commit after the listing and keeps the commit, removes an unchanged
    one, and calls one deleted after the listing "already gone") and `test-kit-info-tidy-gone-head.sh` (D-6 A, fix
    round 2: a worktree whose directory is missing or unsearchable when the script runs is checked against the HEAD git
    records for it: moved, the script stops and the commit stays recorded; unmoved, or with no record left, it is
    "already gone").
  - overstreet (core-0-7-0-overstreet): `test-skill-ship-default.sh`, `test-install-skill-rename.sh`,
    `test-kit-info-skill-names.sh` and `test-kit-info-skill-names-exact.sh` (a value matches only when it equals a
    listed name: `stew`, `hip`, `ship-loc` and the multi-word `ship ship-local` give no line), on both mocks.
  - backlog (core-0-7-0-backlog): `test-backlog-seed.sh`, `test-core-rules-backlog.sh`,
    `test-hawthorne-report-backlog.sh`, `test-moab-checkin-backlog.sh`, `test-status-backlog-check.sh`,
    `test-status-backlog-export.sh`, `test-status-backlog-props.sh`, `test-status-backlog-r2-fixes.sh`,
    `test-status-backlog-r3-fixes.sh`, `test-status-backlog-review-fixes.sh` and `test-status-backlog.sh`.
- Locked test files the user edited, each at a check-in in its own commit naming the decision:
  - status: `tests/fixtures/render-0.4.0.sha256`, the two `agents/planner.md` sums for the `tasks.md` column paragraph
    (D-5 A) and the six `skills/status`, `skills/hawthorne` and `skills/decide` sums (campaign core-0-7-0 D-7 A), each
    with its header line; and `tests/test-kit-info-bug-report.sh` line 273, whose corpus email became
    `ops@example.invalid`, the domain `tests/test-clean.sh` allows, so the test's meaning is unchanged (D-7 A).
  - tidy: D-5 A, `tests/test-kit-info-tidy.sh`, so `row_of br <name>` counts a branch row by its first field (the test
    asked for a holder name in another row and a one-row count that no output could both give); and D-6 A (2026-12-08),
    `tests/test-kit-info-tidy-script.sh` (its header, `fmt_check`'s function check, `remove_line`, the main-checkout
    check and the "two removes come first" check) and `tests/test-kit-info-tidy-review-fixes.sh` (the readable
    worktree's remove line), which now expect `rm_worktree <repo> <path> <HEAD sha>` where they expected
    `git -C <repo> worktree remove <path>`.
  - overstreet: `tests/fixtures/kit-info-defaults.tsv:17`, the `SKILL_SHIP` default `ship` became `overstreet` (T1,
    2026-12-08), since the fixture records every key's default and the two could not land one without the other.
    `tests/fixtures/keys-0.2.3.tsv` keeps `ship`: it records what 0.2.3 shipped.
  - backlog: none.
  - status, decided by Hawthorne (D-4 A): the three new keys' rows appended to `tests/fixtures/kit-info-defaults.tsv`
    and `tests/fixtures/kit-info-full.tsv`, which record every key. The web mock's `kit/adapter.conf` also gained the
    three keys' values (an addition; mocks take additions only).
  Every other 0.6.2 test file passes unchanged.

**Known limits** (accepted for 0.7.0)

kit-status and kit-info:
- design.md §9 writes an auto-done milestone's detail as `(by phase merged)`; the code and the locked test say
  `(phase merged)` (D-6 A). The meaning is the same.
- `kit-info bug-report`'s scrub is pattern-based, like the report's: a machine name or identifier that matches none of
  its patterns and isn't the host, user, home or repo name passes through. A host, user or directory name under three
  characters, and the host name `localhost`, are never replaced (replacing them would mangle ordinary text), so a
  two-letter user name stays in the report. The closing line asks the user to read the file for that reason.
- Piped output is read to its end, and only its last 256 KiB goes in the report, with a note giving the full size.
- `kit-info notify-test` checks that the notifier accepts the line and exits 0, not that a message arrived.

Tidy:
- A branch that was squash-merged reads as unmerged: its commits are not in the base's history, so it is listed
  `kept: unmerged` and is never in the script.
- Sessions depend on the claude CLI's `agents --json`. If its shape changes, or the CLI is missing, slow or failing,
  tidy prints `sessions: not checked: <why>`. In the sandbox the list may also come back short.
- Sessions are listed for the kit root that `kit-info root` gives. Run from a linked worktree, that is the
  worktree, so only that worktree's sessions show. Run it from the main checkout to see them all.
- Dead locks are listed, not unlocked. A locked worktree is `kept: locked`, with its reason, and the script never
  names it. Unlock it by hand if the lock is dead.
- A session is never cleaned up by the script. It appears only as a `#` comment.
- Health's count (`tidy_health_count` in `lib/tidy.sh`) repeats the age and holder logic of `tidy_scan` so it can check
  the cheap facts first. A change to R2's holders or R3's age rule must touch both.
- Ages come from the modification time of each linked worktree's `HEAD` and `index`, whichever is newer. A tool that
  touches them (a plain `git status`) makes a worktree look fresh.
- `rm_worktree` compares the worktree's HEAD when the script runs with the one listed. A commit made after the
  listing and then left behind by moving HEAD back to the listed commit (`git checkout --detach <sha>`, `reset --hard`)
  passes the check, and the commit goes with the worktree's reflog. Re-list right before running the script.
- Ignored files in a removed worktree (such as notes under `.agent/`) are deleted with it, because they don't make a
  worktree dirty and `git worktree remove` deletes them without `--force` (D-7, deferred by the user: this note is
  its default). Keep anything you need out of a worktree's ignored paths before running the script.
- The sessions timeout bounds the claude CLI's own process, not its children, under uutils `timeout` (as on Ubuntu's
  default `/usr/bin/timeout`): a child that ignores the signal can keep `kit-info tidy` waiting past 20 s. GNU
  `timeout` doesn't have this. `--no-sessions` skips the call (D-8 B).
- A worktree whose `git status` fails is kept (`kept: status unreadable`), but its reasons also say `submodules`
  even when it has none, because the submodule check can't read the index either. The verdict is right; the extra
  reason is not (D-8 B).

/overstreet:
- Muscle memory: a user who types `/ship` in an interactive session runs Claude Code's built-in, as before. The
  release notes and MIGRATION say so, and kit-status stops suggesting it.
- The list of names in `KI_CC_SKILLS` (`ship ship-local steward`) goes stale as Claude Code adds bundled skills: health
  under-warns, never over-warns. It only WARNs, so a stale list breaks nothing. If Claude Code later bundles a skill
  named `overstreet` (none found at the triage), the list gains it in a patch.
- Headless runs always loaded the kit's skill, so overnight Hawthorne runs were never affected; the clash was only in
  attended sessions.

The backlog:
- R34's filings aren't enforced: that S3's own review files an unfixed confirmed finding, or a dropped out-of-scope
  candidate, with `kit-status backlog add` instead of a decision brief is a rule for the lead, not something a script
  checks.
- A run lead can't yet file entries without a permission prompt: the overlay allow rule for `kit-status backlog add`
  is itself a backlog entry (B-58), not shipped here.
- A later roadmap row needs its own backlog entry. `tests/test-backlog-seed.sh` enforces it, so adding a row without
  one fails that test.
- `tests/test-backlog-seed.sh` pins each seeded entry's target and size against the roadmap. `kit-status backlog set
  B-<n> target` on a seeded entry, or moving a roadmap row, needs a matching change on the other side, or that test
  fails (B-63).
- `--check` gives one line per problem except in one hand-edited shape: an entry with an empty kind and a missing or
  empty status line gives only "no kind line", and "no status line" shows on the next `--check` (review-r3 R3-2,
  D-8 B, B-67, for v0.8.0). `backlog add` never writes such an entry.

## 0.6.2 (2026-12-06)

A patch release that fixes and tightens 0.6.1 (core-0-6-2). It adds no adapter key, no adapter.sh function, no command
and no verb. Most of it hardens guards every kit shares, so most behaviour changes below are new refusals. Each kit
reinstalls after syncing so its guards get `onFailure` ([MIGRATION.md](MIGRATION.md) has the section
`## 0.6.1 to 0.6.2`). These now refuse, or change, what 0.6.1 accepted: `git -C "$dir"` in a run, an `EXTRA_FAST_CMD`
that names a guard key's `NAME=` (exit 2), the four slot keys (read from the adapter only), and a notifier that exits 0
on failure (counted as sent):

**Behaviour changes**
- **K-3: the run guard's two narrowings, redone** (D-2 A, D-5 A). Only a plain `git [-C <path>] commit ...`, optionally
  after one plain `cd <path> &&`, is read word by word (shape S). For that shape alone:
  - **R1:** a quoted `-n` that is only part of a longer word (`-m 'turn on -n mode'`) no longer reads as skipping hooks.
    A short-option bundle holding `n` (`-n`, `-qn`, `-nm`), a prefix of `--no-verify` of `--no-v` or longer, and a
    prefix of `--amend` of `--a` or longer are refused, as before.
  - **R2:** the base check refuses only when the repo the commit lands in is one of the run's repos and is on its base.
    A scratch repo on a branch named like the base is no longer refused, except the repo of the hook's own cwd, which
    always counts as one of the run's repos, in a workspace too (D-5 A: as 0.6.0). When any of the run's repos' git
    common dirs can't be read, the check refuses.
  Every other line keeps 0.6.0's raw-line reading plus the tightening below, and neither hook ever allows a line
  because a rewritten copy reads clean (R3).
- **R4: a line that isn't shape S and holds a branch-changing git command also checks every directory it names.** A
  chain such as `cd sub && git commit` is now refused when any named directory (`cd`, `pushd`, `-C`, `--git-dir`,
  `--work-tree`) is one of the run's repos on its base. **A safe `cd sub && git commit` chain is also refused** when the
  parent checkout is on the base and the line isn't shape S (for example a second command in the chain): the scan fails
  closed rather than guess which directory the commit lands in. Past 32 such directories it refuses. Chained `-C`
  values compose as git composes them (`git -C <parent> -C b` is checked as `<parent>/b`), also past another global
  option's value (`git -C <parent> --attr-source merge -C b`), and a relative `--git-dir` or `--work-tree` after a
  `-C` resolves from it. A value or path written as quoted and unquoted pieces with no expansion is read as one word
  with its quote marks taken out (`-C "<wt>"/b`, `--attr-source x"y"`, `--attr-source='x y'`). Every git word on a line
  that may change a branch (read with its newlines folded, so behind `find -execdir` too) must also read plainly, or the
  line is refused, as blunt rules that fail closed:
  - git spelled with quote marks, a backslash or `$'...'` and `$"..."` pieces (`g\it`, `g''it -C <wt>/b`,
    `g$'i't -C <wt>/b`; `"git"` is fine, and so is `g''it` followed straight by its subcommand, which has no option to
    hide a `-C`);
  - a subcommand spelled with quote marks, a backslash or `$'...'` inside it (`find -execdir git -C <wt>/b me''rge`; a
    pair of quotes only around it, `'merge'`, is read as the word);
  - a global option's value holding `$`, a backtick or a backslash (`-C "$(echo b)"`, `-C b$x`, `-c x=$v`), which the
    guard can't resolve and the shell may split into more words, **so `git -C "$dir" commit` is refused**: write the
    path;
  - a value the scan reads holding an unquoted glob or brace (`find -execdir git --attr-source {HEAD,-C} <wt>/b merge`,
    which the shell reads as `HEAD -C`; quoted, `-c 'x.y={a,b}'`, it is fine);
  - options followed, where the subcommand goes, by text the shell may turn into more words (an expansion, a
    backslash, a quote not followed by a letter, a redirection, a glob or a brace: `--attr-source $(echo merge) -C b
    merge`, `git -C <p> >log -C b merge`, `git -C <p> {-C,b} merge`), **which also refuses a commit message that isn't
    shape S and names git before such text (`-m "use git $(date)"`)**;
  - a global option the guard doesn't know, and an option word with quote marks or a backslash (`"--no-pager"`), which
    the shell drops.

  A message that ends with a git option glued to its closing quote (`git add -A && git commit -m 'explain git
  --attr-source'`, `-m "R4 refuses git -C"`) passes: a known option followed by a quote mark that doesn't pair within
  the word ends that git's text (were the quote to open one instead, the shell would glue what follows into the word,
  and git refuses it as an unknown option). An unknown option, or one glued to a pair of quotes (`--attr-source''
  HEAD -C b`), is still refused. Every check also reads the line with its backslash-newlines joined (`g\<newline>it -C
  <wt>/b merge`, and `g\<newline>it merge` run in a worktree on the base). **On any line, `$'...'` quoting with an
  escape that can spell a letter (`\x..`, `\u..`, `\U..`, an octal `\1..` to `\7..`) is refused**, since the guard
  can't read the word it spells (`g$'\x69't merge`), also when a backslash-newline splits it (`g$\<newline>'\x69't`),
  and **so is the same text where the shell wouldn't expand it**, in a message or a quoted string (`-m "docs: the guard
  refuses g$'\x69't"`, `printf '%s' "$'\x41'"`), as a message naming git before `$(` is; `$'\n'`, `$'\t'` and `$'\0'`
  are fine. A `cd` or `pushd` path with an expansion is still not resolved: only 0.6.1's check of the cwd covers it.
- **R5, R6: the run guard's command position and git word are wider, so more lines are refused.** `HW_C` accepts the
  shell guard's wrappers (`nice`, `ionice`, `setsid`, `stdbuf`, `chrt`, `taskset`, `flock`, `timeout` and `env` with
  options, `!`, and the keywords `if`, `then`, `elif`, `else`, `do`, `while`, `until`), also before a push. `HW_GIT`
  accepts a quoted or glued `git`, a path ending in `/git`, `-p`, `-P`, `--no-pager`, a space-separated `--git-dir`,
  `--work-tree`, `--namespace`, `--attr-source` or `--shallow-file`, and a quoted `-C "a b"`. A command ends at `<`
  and `>` too. An inline `git -c alias.x=...rebase...` and a user alias whose expansion holds `rebase`, `push`, `pull`
  or `commit` with a hook-skip option are refused (aliases are read from git's config once per call that has `git` in
  command position).
  - **An alias is resolved only on a plain line** (`git`, then only `-p`, `-P`, `--paginate`, `--no-pager` or `-c
    <word>`, then an unquoted word, and nothing else), where git reads the config the guard reads. A `-c` value
    holding a newline isn't plain (`git -c 'x.y=a<newline>b' p`, or `push`): the entries read a line at a time and
    would see neither the alias nor the push, so the quote that runs past the line is refused as below.
  - On any other line with git in command position, a subcommand that isn't one of git's built-in commands (`git
    --list-cmds=builtins`) is refused. The subcommand is the word after git's global options as git 2.53 names them,
    each value read as one run of plain characters and quoted strings (`--attr-source <tree-ish>` and `--shallow-file
    <file>` take one too, so `git --attr-source status p` reads `p`), and a global option the guard doesn't know is
    refused there, since it may take the next word as its value.
  - Where the shell may read those words differently, the line is refused rather than parsed: a global option's value
    holding `$`, a backtick or a backslash, even quoted (`git --attr-source $(echo status) p`, `-C \<newline><dir> p`,
    **and also `git -C "$dir" status`**), a quote that runs past the value onto the next line, an unquoted glob or
    brace, a redirection or substitution where the subcommand goes (`git >/dev/null p`, ``git `echo p` ``), and a line
    where only the copy without quote marks puts git in command position when it holds a backslash or a quoted space.
  - Every forbidden entry also reads the command with its backslash-newlines joined (`gi\<newline>t pu\<newline>sh`).
  - Refused: an alias from another repo's config (`-C`, `--git-dir`, `cd`, `GIT_DIR`, `HOME`), **and also `git lfs`,
    `git submodule` or the user's own harmless alias after a `cd` or a `-C`**; run those as a plain line. A quoted,
    escaped or expanded subcommand (`git 'push'`, `git pu\sh`, `git $x`), git behind `xargs` with no subcommand, a line
    that sets git config through the environment (`GIT_CONFIG_COUNT`, `_KEY_<n>`, `_PARAMETERS`, `_GLOBAL`, `_SYSTEM`)
    or `--config-env`, and `-c include...` are refused, and `core.hooksPath` is read in any case and with its quote
    marks taken out (`-c CORE.HOOKSPATH=...`).
  - A line that makes the run guard's cost grow is refused past the hook's deadline, not allowed; a 200 000-character
    line gets an answer in 10 s (R10).
  - **The run guard and the gate refuse a line when their own check crashes** (a `set -u` error, or any answer but
    allow or refuse), for a small command and in the bounded child alike; 0.6.1 read a crash as allowed.
  - The forbidden list's own entries (push, pull, config, deploy, publish and the rest) and 0.6.1's checks for moving,
    deleting or committing on the base branch read a command after `find -execdir`, `-ok` and `-okdir` as they already
    did after `-exec`, also with the predicate quoted (`"-execdir"`) or followed by one of the wrappers above (`-exec
    nice git push`, `-execdir stdbuf -o0 git push`). So a push behind them is refused, and so is a commit message that
    names one before `git push` or a base move (`-m 'find -execdir git branch -D main is refused'`), as one naming
    `-exec git push` already was. Each find predicate counts toward the line's density, so a long line of them is read
    under the deadline. R6's git-word rules still don't read behind find: a repo alias that pushes (`find -execdir git
    p`) isn't seen there, and 0.6.1's check of a commit or merge on the base reads the hook's cwd, not the directory
    `-execdir` runs in (see Known limits).
- **R7, R8: the run's forbidden list grows.** The user's own Hawthorne and Moab commands are refused behind
  `systemd-run`, `at`, `batch` and `crontab`, in either order. Each kit verify mode marked `user` gets a core entry
  refusing `agent-verify <mode>` and the mode's script, by its path and by its base name after any path or none
  (`<kit>/./mode-x.sh`, `cd <kit> && bash ./mode-x.sh`), also read with quote marks taken out. A plain kit mode whose
  script shares that base name is refused too.
- **R11: the shell guard's record-hook rule refuses the shapes 0.4.1 listed as gaps.** The 16 wrapper spellings
  (wrapper options that take an argument, wrappers by path, `builtin`, `coproc`, `unshare`, redirections before the
  command, `env -u X`), a `$(` or `case` arm split over lines, and an empty expansion before the hook (`${x-} <hook>`,
  `$x <hook>`). The ancestor rule now covers `mv`, `rmdir`, `find ... -delete` and `rsync --delete`, as it covers `rm`.
- **R13, R14: more refusals in every session.** The shell guard refuses `agent-verify <mode>` and the script of a
  verify mode marked `user`, run by its path as configured or by its file name after any path (`<kit>/./x.sh`,
  `<kit>//x.sh`, `./x.sh` after a `cd`, and a kit directory holding a space, quoted or escaped: `"<dir>/x.sh"`,
  `'<dir>'/'x.sh'`, `<d>\ <ir>/x.sh`), so **a script elsewhere with the same file name is refused too: give a user
  mode's script a distinctive name**.
  - Each line is also read with its quotes and backslashes taken out, as the run guard reads it, so a name split by
    them (`x''.sh`, `x\.sh`, `a"-"b.sh`, `agent-verify 'mode'`, `ag'e'nt-verify`) is refused too, and so is quoted
    text that reads as one without its quotes (`echo 'a;' x.sh`). A command holding a backslash-newline is also read
    with those joined, as the shell joins them, so a name split over lines (`x\<newline>.sh`, `agent-veri\<newline>fy
    <mode>`) is refused too; a line ending in an escaped backslash (`\\`) is joined as well, which only adds a line to
    try, and a joined line naming `agent-verify` or the script counts toward the caps below like any other (1000
    continued lines of 1 KB joined into `agent-verify fast` are refused for its length).
  - With a user mode set, **a line that names `agent-verify` or a user mode's script file name (as written or without
    its quotes) and is over 16384 bytes is refused, and so is a command whose such lines come to over 32768 bytes in
    all** (each distinct line counted once, and its unquoted copy once more when it differs; a repeated line counts
    once), before the pattern runs: its cost grows about as the square of a line's length. A line naming neither never
    reaches it, at any length.
  - It refuses the user's Hawthorne and Moab commands on a line that also puts `systemd-run`, `at`, `batch` or
    `crontab` in command position (or a command word holding an expansion, a glob or a comma, which may be one:
    `b=batch; $b`, `$(echo at)`, `$e -i` with `e=env`; also on a line holding `<<` before a later line naming one) or
    clears or sets `CLAUDECODE` (`env -u CLAUDECODE` in any spelling, `env -i`, `env -`, `CLAUDECODE=`, `export
    CLAUDECODE=`, `unset`, `export -n`, `declare +x`, also by path, inside `bash -c '...'` or `eval '...'`, and with
    the name quoted or not written out), and a user command run anywhere in a command that names `CLAUDECODE` or
    clears a name on another line (a newline is a `;`), behind a wrapper (`sudo`, `script`, `watch`, `find -exec`,
    `xargs` and the like) or with the command or verb not written out (`$M start`, a function's `"$@"`, `$(...)`, a
    backtick, `mo''ab`, `moab${IFS}start`, a glob, `{moab,start}`, `alias`, `hash -p`). A command word that is or
    begins with a backtick substitution (`` `echo env` -i ``, `` `echo at` now ``, `` e`echo nv` -i ``) holds an
    expansion, as `$(...)` does, inside double quotes too.
  - A `(` or `{` after a word other than `if`, `then`, `elif`, `else`, `do`, `while`, `until`, `time` or `coproc`
    starts no command (bash reads it as a syntax error, the `(` of a `NAME()` definition, a case pattern or a brace
    word), so the quoted text after it in a message isn't read as one: `'docs (v1,v2): ...'`, `"(main, ship)"`,
    `"(\$n times)"` and `{a,b}` beside a user verb pass, as they did before round 2. After `function NAME` a `(` or `{`
    opens the function's body and starts a command (`function worker { env -i <verb>; }` is refused, as are `NAME () {`,
    `NAME() (` and a `{` starting the next line), wherever the word `function` stands, so a message naming `function
    NAME (a,b)` beside a user verb is refused.
  - A user command run behind `sudo`, `su`, `runuser`, `doas`, `setpriv` or `exec -c` (which reset the environment) is
    refused on its own, and so is a name built at run time (`local $n`, `export "$n"=`, `read "$n"`, `printf -v "$n"`)
    beside one. The check reads the command with its quotes taken out, so a quoted `;` or newline counts: a commit
    message holding `; moab start`, or a line starting `moab start`, that also names `CLAUDECODE` is refused. So do a
    quoted `$(`, a quoted backtick, a `)` (a case arm) and a keyword before `(`: a message line naming a user verb is
    refused when it starts with `` `...` `` or `` - `...` `` (as a heredoc body fed to a shell would run it), or holds
    `(a) $x`, `then (a,b)` or `if (a,b)`.
  - Nothing is refused by it unless the command, quotes and backslashes taken out, names `hawthorne`, `moab` or
    `CLAUDECODE`. It needs `awk`: a command with a quote or backslash, or naming one of those, is refused while `awk`
    fails.
- **R12, G-3: the length cap counts bytes** (while `VERIFY_STAMP_TRUSTED` is set). The limits stay 131072 and 16384 and
  the messages say bytes. A command of multibyte text that fit under the old character count and is over the byte
  count is now refused, as it can approach the hook's timeout.
- **G-9: the env-file rule skips a heredoc's body in one case** (R15, D-1 A). The body of a heredoc whose delimiter is
  quoted and whose start line is only `cat` or `tee` writing one file that isn't an env file (`cat > f <<'X'`,
  `cat <<'X' > f`, `tee f <<'X' >/dev/null`) is not read. Every other line reads as in 0.6.1, the heredoc's start line
  included, and a commit message or `echo` that names an env file is still refused. A line that could move the next
  line out of command position or end a body where the skip doesn't stops any further skipping: a quote, `$`,
  bracket, `<` or `>` (a heredoc or here-string of its own), a glob, or `history`/`histexpand` (a later `!!` could
  rerun a dropped body's words).
- **G-4: the guards' settings entries carry `"onFailure": "block"`** (R16, D-3 A). `hooks/kit-hooks.json` and the
  installer give `shell-guard` and `test-guard` the field, so a guard that can't start, crashes or times out blocks the
  call instead of letting it through. **An existing install needs a reinstall to get it**, and `kit-info health` WARNs
  on an installed guard entry without it, with a numbered reinstall step. It needs Claude Code v2.1.295 or later; an
  older version's behaviour for the unknown field is undocumented. Stop and PostToolUse entries don't get it.
- **G-6: guard keys no longer reach a verify step** (R17, D-4 A, D-8 A). A step's environment holds no repo-config
  `VENDORED_PATHS` or `IDENTIFIER_PATTERNS`, so a step's hooks answer as a direct run does; an `EXTRA_FAST_CMD` that
  holds a guard key's `NAME=` anywhere exits 2 naming it (D-13 A): before the command, after `env` or a wrapper, after
  `&&` or `;`, with `export`, in a `${KEY:=x}` default or a compound assignment, or as an argument after the command
  (make's `:=`, `::=`, `:::=`, `?=` and `!=` too), also with quote marks, `$'...'` or a backslash in the name, or a
  backslash after it; a kit mode's script gets no guard key. A kit that read these from a step now gets them unset, and
  **a repo whose `EXTRA_FAST_CMD` passes a guard key's `NAME=value` as a plain argument (`make test BASE_BRANCH=x`)
  now exits 2**: write it another way, and so does one that names a key just before a backslash (`grep
  'BASE_BRANCH\s'`). Not read: a name built by an expansion or spelled with an ANSI-C escape inside it, one set without
  `=` (`read`, `printf -v`, a nameref) and make's spaced `'KEY = x'` (ADAPTER.md).
- **G-12: `VERIFY_GRAPHS`, `FORMATTERS`, `SCAN_RULE_PACKS` and `CLIENT_EXPOSED_PREFIXES` now read the adapter only**
  (R19, capability-slots D-6 A). **A kit that set one of them in repo config, local config or the environment loses
  it**: verify already ignored those layers, and now `kit-info slots` and `diff` stop showing a value verify ignores.
  Move the value into the kit's adapter.
- **G-7: the config-trust probe refuses more** (R18, D-6 A). It answers 99 for an exported `KA__OK`, a kit-set `KA__OK`
  and the reserved-name shapes L1 to L4; ADAPTER.md names what a probe in the kit's shell can't close.
- **Heartbeat notes** (R24 to R31, repo D-5 A, D-7 A, D-8 A). The heartbeat is one compact JSON line,
  `{"message":"hawthorne: <d>/<t> tasks done, <p> parked, <state>","cwd":"/hawthorne"}`, with `<state>` `running` or
  `stopped: <reason>` and 12 stop reasons. A `stop` file holding anything else reads as `other`, with a note and
  without its text. Each due heartbeat adds one run note: sent, or not sent and why (no notifier set, not found,
  not executable, exited `<n>`, timed out after 20 s), never holding the notifier's output. The morning report counts
  the unsent ones with their reasons, `kit-info health` prints one notifier line and sends nothing, and `hawthorne
  init` and `start` warn when the heartbeat is on and no notifier resolves. ADAPTER.md requires a notifier to exit
  non-zero when nothing was delivered: **a notifier that exits 0 on failure now shows up as sent, so fix it.** About
  four notes a night at the 2 h default.

**Other fixes**
- **Decisions** (G-10, R21; the user's U1 edit covers the skill text): the decide floor reads a deferral in inline code
  or quotes and `[Confidence: medium]` as medium, and refuses an `[ask:]` tag with a non-ASCII letter. `kit-status
  --line` and `/decide` route an `[ask: <who>]` entry to the person it names. `USER_LABEL`'s digit check is ASCII in
  any locale. A Recommendation line over 8 KB is refused as too long before any pattern runs.
- **Spec places** (G-11, R22; D-9 A): `kit-info specs-ignored` and its step escape `[`, `\`, `*` and `?` in
  `SPECS_DIR`'s exclude line, give every link of a chain its own line, and exit 1 for a name holding a newline and for
  a `SPECS_DIR` that is a regular file.
- **Enable and health** (K-4.1, R23): a hook that is a symlink into the global or system hooks directory, or a repo
  whose `core.hooksPath` names it (compared after `realpath`), gets the guarded line, not the plain one.
- **Capability-slots follow-ups** (G-13, R20; `docs/proposals/capability-slots-followups.md`). Item 2: `ksf_fw_match`
  splits a framework's FILES globs without expanding them against the cwd. Item 3: a positive bracket class in
  `ksf_glob_match` no longer matches `/`. Item 5: native mobile is detected for an AndroidManifest at depth 5 plus an
  `ios/*.xcodeproj` directory, by a root check; the walk's depth is unchanged. Item 4 (D-7 A): `agent-verify e2e`
  runs a script-only e2e framework's SCRIPT through the js module, so only in a kit whose `VERIFY_STACKS` includes
  `js`, and only after both `test:e2e` paths (root, then affected packages) find nothing. No new adapter key or
  command: the verifier hands the SCRIPT to the module privately.
- AGENTS.md's "A hook that times out lets the call through" now says the guards block (R35), and ADAPTER.md's
  length-cap paragraph counts bytes.

**Tests and tooling**
- Tests: a contract test per change, in new files, all mode 100755 and shellcheck clean:
  `tests/test-hawthorne-guard-k3-r1.sh` to `-r4.sh`, `test-hawthorne-guard-k3-misreads.sh`,
  `test-hawthorne-guard-k3-property.sh` (with `tests/fixtures/policy-0.6.1.sh`), `test-hawthorne-guard-tighten.sh`,
  `test-kit-guard-bash-0-6-2.sh`, `test-kit-guard-env-heredoc.sh`, `test-install-onfailure.sh`,
  `test-verify-guard-keys-0-6-2.sh`, `test-config-trusted-review-0-6-2.sh`, `test-slots-adapter-only-0-6-2.sh`,
  `test-slots-followups.sh`, `test-verify-e2e-script-0-6-2.sh`, `test-status-decide-floor-0-6-2.sh`,
  `test-kit-info-specs-ignored-0-6-2.sh`, `test-enable-personal-shared-hook.sh`,
  `test-hawthorne-heartbeat-contract.sh`, `test-hawthorne-heartbeat-notes.sh` and
  `test-hawthorne-guard-review-0-6-2.sh`.
- From the review rounds: `test-kit-guard-review-0-6-2.sh`, `test-kit-guard-r2-0-6-2.sh` to `-r4-`,
  `test-hawthorne-guard-r2-0-6-2.sh`, `-r2b-`, `-r3-`, `-r3b-`, `-r3c-`, `-r4-`, `-r4b-`, `-r5-` and `-r6-`,
  `test-hawthorne-notifier-hang-0-6-2.sh`, `test-slots-review-0-6-2.sh`, `test-specs-walk-dotdot-0-6-2.sh`,
  `test-verify-e2e-evidence-r2-0-6-2.sh` and `test-config-trusted-d6-0-6-2.sh`. From D-12 A and D-13 A:
  `test-config-trusted-d12-0-6-2.sh` and `test-verify-guard-keys-d13-0-6-2.sh`; from their review (round 7)
  `test-config-trusted-d12-r7-0-6-2.sh` and `test-verify-guard-keys-d13-r7-0-6-2.sh`; from round 8
  `test-verify-guard-keys-d13-r8-0-6-2.sh`.
- Locked tests changed at the user's approval. U1 (D-3, D-4, D-6, D-8, D-9, D-10 A, capability-slots D-6 A and R21's
  skill text): `tests/test-slots.sh`, `test-slots-kit-info.sh`, `test-slots-empty-additive.sh`,
  `test-install-hooks.sh`, `test-verify-config-guard-keys.sh`, `test-verify-core.sh`,
  `test-config-trusted-review-s2d.sh`, `test-config-trusted-review-s2d-r1.sh`, `test-pipeline-places-review-s4-r2.sh`,
  `test-kit-health-precommit.sh`, `tests/fixtures/render-0.4.0.sha256` and `skills/decide/SKILL.md`. U2 (D-11 A) gave
  item 4's kit in `tests/test-slots-followups.sh` the js stack module. U3 (D-12 A, D-13 A) moved S3 in
  `test-config-trusted-review-s2d.sh` and `-s2d-r1.sh`, and D5, D5c and Z14t in `test-config-trusted-d6-0-6-2.sh`, to
  99, and the argument row in `test-verify-guard-keys-0-6-2.sh` to exit 2. Every other 0.6.1 test file passes
  unchanged.

**Known limits** (accepted for 0.6.2)
- Two test comments are stale (D-15 A; review round 7, findings 5 and 6), and every assertion in both files is right:
  the header of `tests/test-verify-guard-keys-d13-0-6-2.sh` says each row ran its step with the key set before the
  fix, but the plain-argument row never set it; and line 15 of `tests/test-config-trusted-review-s2d.sh` still lists
  S3 as residual, while its row is closed by D-12 A. Both files are locked; 0.6.3 corrects them in new files.
- The shell guard is still a pattern on one command line, not a parser. A wrapper outside its list isn't seen, and its
  cost still grows with a long line; the cap bounds length (bytes), not the number of lines, `cd` commands or a kit's
  deny lines. ADAPTER.md's "Known gaps" holds what is left.
  - The Hawthorne and Moab check (R14) costs time linear in the command, with no length cap (one `awk` pass, then word
    splitting; under 10 s for each 1 MB command tried, under gawk and mawk). A wrapper outside its list, a command
    whose names are all built at run time (neither `hawthorne`, `moab` nor `CLAUDECODE` written, even split by
    quotes), a script file or a copy of `moab` or `hawthorne` under another name run with `CLAUDECODE` cleared, and a
    copy of a user mode's script under another name aren't seen. R14 reads each line on its own, so a `$(...)` or
    backtick substitution split over lines (`` `echo e\ `` then `` nv` -i <verb> ``) isn't read as the command word it
    makes.
  - The shell guard's other rules still cost more than linear on some long commands (100 KB of `(` takes over 40 s,
    with or without a user mode, as on main; 100 KB of `{` takes under 1 s); only `onFailure: block` (G-4) stops one
    that times out from passing. A user mode's rule (R13) reads only a line naming `agent-verify` or the mode's script
    (as written or without its quotes), and refuses one over 16384 bytes and a command whose such lines come to over
    32768 bytes: under those caps, the slowest command tried (two distinct lines of 15000 `{` then `agent-verify`)
    takes about 6 s for each mode marked user, at any number of lines (48 copies of a 16000-`{` line: 4 s; 200 copies:
    7 s). Many lines cost the shell guard's other rules about 0.5 ms each, with or without a user mode, as before
    (10 000 lines: about 5 s), and 50 000 backticks on one line take about 12 s (100 000: about 49 s) in a rule
    outside R13 and R14, as before this release.
- Config trust (D-6 A, T27): **a kit whose helper writes `KA__OK` and then exits non-zero or trips `set -u` while
  adapter.sh sources in the call now gets 99** (D2, D4), where its exit code came through before; so does a non-zero
  answer from a kit that both replaces `trap` with a function that sets nothing and disables `command`. **So does the
  same helper exiting 0** (D5 and its twin S3, D-12 A, after the user's edit of the locked rows; also with `KA__OK`
  written empty or as an array with an element, behind a kit's `builtin()`), which answered 0 with no output before, so
  a test-guard caller read "no globs"; and so does a zero answer from that trap-defeating kit. ADAPTER.md's load-check
  limits name what stays open.
- The run guard reads git's aliases with its own process's directory and environment. A plain `git <alias>` is read
  against that config, so a hook started in another directory than the command's cwd reads another repo's aliases. A
  config file the agent writes with the file tools (a repo's `.git/config`, a `HOME` it then names) can still set
  `core.hooksPath` for a built-in such as `commit`; only the line's own spellings are refused.
- An older Claude Code ignores `onFailure`, so a guard timeout there lets the call through, as in 0.6.1. A run's own
  overlay doesn't set `onFailure` on `hawthorne-guard.sh` either, so the hook itself crashing or timing out (as
  opposed to a check inside it, which is refused) lets the call through; the run's sandbox stays the boundary.
- Six review rounds of the guards each found shell spellings a text guard misses. Following D-14, what main shares is
  named here for 0.6.3 rather than chased further: `git bisect run git push`, `fd -x git push`, a repo alias that
  pushes behind find (`find -execdir git p`), a command word built by an expansion (`g${x}t -C <b> merge`, `$(echo
  git) push`), R4 not resolving a `cd` or `pushd` path with an expansion, a merge or commit behind `find <dir>
  -execdir`, which runs in each matched entry's directory where 0.6.1's check reads the cwd, the shell guard reading
  R14 one line at a time (an alias or function defined on an earlier line), and a user mode's script name with a
  `$'...'` piece (`mode-approve-con$'f'ig.sh`).
- None of the guards is a boundary: the sandbox is.

## 0.6.1 (2026-12-01)

A patch release that fixes and tightens what 0.6.0 shipped (core-0-6-1). It adds no adapter key, no adapter.sh
function and no verb; `hawthorne next` gains a `start` field. Every 0.6.0 Hawthorne overlay must be written and
approved again, and a broken companion pre-commit now FAILs health: [MIGRATION.md](MIGRATION.md) has the section
`## 0.6.0 to 0.6.1`. These change behaviour:

**Behaviour changes**
- **A broken companion pre-commit is a FAIL, not a WARN** (K-5; core-enable-personal D-6 A). When a repo's effective
  hook holds the companion line and `<git hooks dir>/<KIT_NAME>-pre-commit` is missing, not executable, or not the
  current render, `kit-info health` prints one FAIL pre-commit line naming that file and exits 1. A non-executable one
  also gets a numbered `chmod` step. `enable` never chmods it.
- **Every 0.6.0 overlay needs approving again** (FB-1). The run overlay now sets the top-level
  `"crossSessionInbound": "refuse"`, so an unattended lead no longer accepts messages from the user's other sessions.
  `hawthorne lint-overlay`, `approve`, `start` and `resume` refuse an overlay without it, or with any other value, and
  the message names the key and the fix (`hawthorne overlay`, then approve again).
- **`hawthorne init` refuses a task that is done but not merged** (FB-3; core-0-6-1 D-3 A). A done task whose recorded
  branch exists and isn't an ancestor of the run's start point for that spec (the existing ship branch, else `--from`,
  else the base) stops init before it writes anything. In a workspace every repo that has the branch is checked. The
  message names the spec, the task, the branch and (in a workspace) the repo that lacks it, and offers both fixes:
  merge it, or pass `--from`. A done task with no recorded branch, or a branch that's gone, still counts as merged.
- **A plan's task comes only from a task heading** (K-1). `hawthorne init` takes the current task only from a Markdown
  heading whose first word after the `#`s is a task id; a heading that names no task clears it, and bullets and bold
  lines no longer change it. core-0.3.1's T3, T7, T13 and T15 verifies, which 0.6.0 filed under T2, T6, T12 and T14,
  now belong to themselves. Every other plan on main reads as it did.
- **`enable` notes a `hooks/pre-commit` that `core.hooksPath` silences** (K-7; core-0-6-1 D-2 A). With
  `ENABLE_PRECOMMIT=hookspath`, when the repo's `hooks/pre-commit` (a file or a link) exists, `enable` adds a note
  naming it and saying it "stops running once core.hooksPath is set". The file is left as it was.

**Other fixes**
- **Template conditions stack** (K-2; core-0-6-1 D-1 A): a template line may start with several `{{?KEY}}` or
  `{{!KEY}}` prefixes. It is kept only if every condition holds, every prefix is stripped, and an unknown key in any of
  them exits 2. With every key at its default the renders are byte-identical to 0.6.0's. The ship skill's three
  per-repo lines render only in a workspace whose agents aren't in place, with in-place variants of two of them.
- **Run fixes:** a path whose name holds a newline now reads a tree as dirty in `hw_tree_dirty` and `hw_repo_dirty`, so
  fold, preflight, start and resume refuse it (K-6). `hawthorne next` gives a `start` field (the stacked branch, else
  the run's `base_sha`, a per-repo object in a workspace) and the Hawthorne skill cuts a new ship branch from it, never
  from the base by name (FB-2).
- **Enable and health** (K-4, K-8; core-0-6-1 D-4 A): for a `core.hooksPath` from the global or system git config,
  `enable` prints a step whose line runs the companion only when it exists, once per hooks path, and `health` accepts
  that guarded line only for those two scopes, read per worktree; health's fix-up step prints the same guarded line.
  A hook file reached through global or system scope from any checkout is shared: it gets the guarded line and one
  step everywhere. Worktree hooks are checked whatever the main worktree's hooks path; worktrees are listed
  NUL-separated, and a listed path that isn't a directory (unless git marks it prunable) FAILs or refuses; a hooks
  path holding a newline, trailing ones included, FAILs or refuses; a line starting with `exit`, `return` or an `exec`
  of a command reads as ending the hook, while an `exec` of redirections only (`exec 1>&2`, as in git's sample hook)
  doesn't; links use `ln -T --`; after a failed `git add`, `enable` reports which paths are staged and which aren't.
- **Kit verify modes** (K-9): `VERIFY_FAST_MODE` and `VERIFY_FULL_MODE` holding whitespace of any kind reserve each
  word, so `quick<TAB>-v` makes `quick` unknown to the driver and health (exit 2, no stamp). `agent-verify --help`
  lists no reserved name. The audit's value and env-file rows escape tab, newline, carriage return and backslash in a
  path, so each row has four columns, and its `git grep` ignores the user's `grep.column` and `color.grep` settings.
- **Workspaces** (K-10): the value rules' vendored list is the current repo's, with or without `-v`, and one repo's
  `VENDORED_PATHS` never exempts another's files. `kit-status --check` reads a workspace plan's repo paths only from
  `- owns:` bullets and their continuation lines; a plan with no `owns` line is read whole, as before.
- **Agents** (FB-4): the rendered implementer and test-writer say one git command per Bash call, never chained with
  `&&`, `;` or `|`, in every isolation mode. The gate is unchanged.
- AGENTS.md drops the two workaround lessons these fixes make obsolete ("Template conditions don't stack" and "A plan's
  `verify:` goes straight under its task heading"), and gains one on linting a decision brief before a hand-off.

**Not in this release**
- **K-3, the run guard refusing less by mistake, moves to 0.6.2** (core-0-6-1 D-6 B). The Hawthorne run guard, the
  gate and `lib/hawthorne/policy.sh` are byte-identical to 0.6.0's. Four review rounds each found that the new guard
  allowed a command 0.6.0 refuses, so the change was reverted rather than shipped. 0.6.2 redoes it with a design that
  reads the raw command line only.

**Tests and tooling**
- Tests: a contract test per change, in new files: `tests/test-agents-one-git-command.sh`,
  `tests/test-enable-hookspath-shadow.sh`, `tests/test-enable-personal-global-hookspath.sh`,
  `tests/test-enable-personal-review-r1.sh`, `tests/test-enable-personal-review-r2.sh`,
  `tests/test-enable-personal-review-s7b-r2.sh`, `tests/test-hawthorne-dirty-newline-names.sh`,
  `tests/test-hawthorne-init-unmerged-done.sh`, `tests/test-hawthorne-overlay-cross-session.sh`,
  `tests/test-hawthorne-plan-verifies.sh`, `tests/test-hawthorne-review-r1.sh`, `tests/test-hawthorne-ship-base-sha.sh`,
  `tests/test-kit-health-companion-fail.sh`, `tests/test-kit-info-render-stack.sh`,
  `tests/test-status-check-workspace-owns.sh`, `tests/test-verify-audit-rows.sh`,
  `tests/test-verify-kit-reserved-ws.sh` and `tests/test-verify-values-ws-vendored.sh`.
- Locked tests changed at the user's approval: `tests/test-kit-health-precommit.sh` (the WARN becomes a FAIL;
  core-enable-personal D-6 A), `tests/test-kit-info.sh` (two lines, so a stacked condition renders; core-0-6-1 D-1 A),
  `tests/test-enable-personal.sh` (one line, for K-7's note; D-2 A) and `tests/test-pipeline-ship-handoff.sh` (one
  check narrowed to a stack on a `HANDOFF_TEMPLATE` line; D-7 A). Every other 0.6.0 test file passes unchanged.
- `tests/fixtures/render-0.4.0.sha256` updates the sums of the four agents and two Hawthorne skills whose templates
  FB-2 and FB-4 changed, with a comment line for each, as the fixture's header asks.

**Known limits** (accepted for 0.6.1)
- A locked worktree whose directory is gone now FAILs health even with no hooks path.
- An `exec` whose redirection target holds `$(` or a backtick still reads as ending the hook. This fails closed.
- A worktree hook that is a symlink to the shared global hook file, or a repo whose local config names the global
  hooks directory, still gets the plain companion line, not the guarded one, in enable's and health's step (0.6.2).
- The run guard's known gaps are 0.6.0's, unchanged (K-3, 0.6.2): the base check follows the call's cwd, the hook-skip
  rule matches `-n` inside quoted text, and these aren't read: wrappers such as `nice`, `setsid`, `stdbuf`, `timeout`
  or `env -u`; `if`, `while` or `!` before `git commit`; a quoted or glued `git` word (`'git' commit`); `git -p` or
  `-P`; and the hook-skip option glued to a redirection (`-n>/dev/null`).

## 0.6.0 (2026-11-30)

Two changes: an overnight fold of a run's own `fixup!` commits (core-hawthorne-fold) and a personal enable for repos a
team owns (core-enable-personal). The interface it adds is 4 adapter keys (`RUN_FOLD_FIXUPS`, `ENABLE_CORE_FILES`,
`ENABLE_PRECOMMIT`, `PROJECT_NOTES_FILE`), no new adapter.sh function, and 1 verb (`hawthorne fold <slug> [--repo
<r>]`). Each key defaults to 0.5.0's behaviour, so a kit that sets none keeps working, apart from the raw-rebase
refusal below, which tightens every kit. [MIGRATION.md](MIGRATION.md) has the section `## 0.5.0 to 0.6.0`, with each
key and the verb. These change behaviour:

**Overnight fold**
- **Raw `git rebase` refused in a run** (C-9; core-hawthorne-fold D-1 A): a tightening for every kit, with no key to
  turn it off. A run's forbidden list now refuses raw `git rebase` in command position, in any repo and on any branch,
  as "rewriting history (use hawthorne fold)"; 0.5.0 refused it only on the base. A commit message that only mentions
  it still passes. `hawthorne lint-overlay` and `hawthorne overlay --add` refuse an overlay rule that allows it, with
  the same reason, and `kit-info forbidden` lists it. A kit whose overlay allows `git rebase` must drop that rule.
- **New adapter key `RUN_FOLD_FIXUPS`** (C-9; default `off`, as 0.5.0) and the verb `hawthorne fold <slug> [--repo
  <r>]`: the one opt-in relaxation of a run rule. With `on`, a run's lead folds the night's own `fixup!` commits into
  the commits they fix, in place only, after the last review fix round and before the verifier. With `off` the verb
  refuses with exit 2 and changes nothing. `kit-info health` FAILs anything but `off` or `on`.
  - What it refuses (exit 3, the reason recorded in the run file, the branch, tree and reflog as they were): a ship
    branch that doesn't exist (in a single repo; in a workspace a repo without it is skipped, exit 0, nothing
    recorded), a run with no recorded start there, a start that isn't an ancestor of the
    branch, a branch that isn't checked out in the main checkout (or is the base), a tree that isn't clean or a rebase,
    merge, cherry-pick, revert or bisect in progress, a range that holds a merge, a commit that another ref or
    worktree holds, a `squash!` or `amend!` commit, or a fixup without exactly one target. Merges are refused (D-2 A),
    so a worktree-mode run, whose ship branch holds the tasks' `--no-ff` merges, never folds; its fixups stay on the
    branch, as in 0.5.0. A range with no `fixup!` prints "nothing to fold", exits 0 and records nothing.
  - How it folds: `git rebase -i --autosquash --no-update-refs <start>` with a no-op sequence editor (git 2.38 or
    later), never `--exec`, `--rebase-merges` or anything that skips hooks. In a workspace each repo folds on its own,
    or only `--repo <r>`. It keeps the tree byte-identical or resets the branch: after the rebase the tree must equal
    the pre-fold tree, no `fixup!` may remain and the range's count must drop by exactly the number of fixups folded
    (a commit that becomes empty fails that). Otherwise, and when the rebase stops, the fold aborts, resets the branch
    to the pre-fold sha, checks it is back, and exits 3 with the fixups kept. A reset that doesn't hold halts the run.
  - It refuses while `GIT_DIR`, `GIT_COMMON_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY`,
    `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, `GIT_REPLACE_REF_BASE`, `GIT_GRAFT_FILE` or `GIT_SHALLOW_FILE`
    is set, and when the repo has a grafts file or is shallow. It reads what holds the range without replace refs, and
    each worktree's admin dir under the common dir itself, so a worktree made with git's relative paths folds. It
    refuses when a worktree's `gitdir` file is missing, its directory is gone, its common dir isn't this repo's or its
    HEAD can't be read.
  - The record: each fold, and each refusal with its reason, goes in the run file (the repo, the branch, the start,
    the before and after shas, how many fixups, the time), and the run's Markdown gains a "Folds" section. The morning
    report lists each one and, for each repo's newest fold, an optional step that undoes it before the push (`git -C
    <repo> branch -f <ship> <before>`, only while the branch is still where the fold left it; otherwise it says the
    branch has moved). It prints short shas, so redaction can't turn the step into `[id]`.
  - The skills: with `on`, the overlay gains `Bash(hawthorne fold *)`, and the hawthorne skill tells the lead to commit
    each review fix as `fixup! <subject of the commit it fixes>`, run `hawthorne fold <spec>` after the last fix round
    and before the verifier, keep the fixups and carry on after exit 3 (a refused fold is not a park), and stop on a
    halt. `hawthorne --help` gains the fold line.
- **The start record** (C-9): every run now records, at each spec's first `hawthorne task <slug> <id> start`, where
  its ship branch started in each repo (the ship branch's sha, else the `from` branch's, else the base's), whatever
  `RUN_FOLD_FIXUPS` says. It is in the run file's JSON only, and only the fold reads it.

**Personal enable**
- **New adapter key `ENABLE_CORE_FILES`** (C-13; default `on`, as 0.5.0): with `off`, `kit-enable` skips the core's own
  AGENTS.md and CLAUDE.md and the note on CLAUDE.md importing AGENTS.md, for repos a team owns. A kit's items are
  written as before, and one of them must write `ENABLE_MARKER` (or it must exist), or enable refuses. `kit-info
  health` FAILs anything but `on` or `off`.
- **New adapter key `ENABLE_PRECOMMIT`** (C-13; default `hookspath`, as 0.5.0): with `gitdir`, `kit-enable` writes the
  core's pre-commit hook into each repo's git directory and changes nothing in the worktree or the git config. With
  no `core.hooksPath` and no hook there, it is `hooks/pre-commit`. Otherwise the hook git runs is left exactly as it
  was, an existing hook is never moved or overwritten, the core's hook goes beside it as `hooks/<KIT_NAME>-pre-commit`
  (`<KIT_NAME>` is the adapter's `KIT_NAME`, which `kit-info get KIT_NAME` prints), and enable prints a step that adds
  one line to the hook that runs, before any `exit`:
  `"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1`.
  That hook lives in this clone only: a teammate's clone doesn't get it. A second run, once the hook git runs is the
  core's or holds that line, changes nothing and prints no step; until then it prints the step again. A different
  file already at `hooks/<KIT_NAME>-pre-commit` makes enable refuse (exit 1) before it writes. Enable also refuses a
  `KIT_NAME` that isn't a name (letters, digits, `.`, `_`, `-`; starts with a letter or digit;
  no `..`), a hooks directory or companion that resolves outside the git directory, and a bad value of either enable
  key. With a relative `core.hooksPath`, each linked worktree reads its own hook, so the step covers every worktree's.
  - `kit-info health` FAILs anything but `hookspath` or `gitdir`. With `gitdir` it FAILs `pre-commit`, for each repo,
    when the hook git runs neither is the core's nor holds that line as a whole line with no `exit` line before it,
    when it is the core's or runs the core's check but isn't executable (git skips it), when the hooks directory or
    companion resolves outside the git directory, when it can't read the repo's git config or find its hooks, and, for
    a relative hooks path, the same for every worktree. It FAILs when `KIT_NAME` is empty (`pre-commit`) or not a
    name (`adapter`). For a hook that doesn't run the core's check or isn't executable, it prints the fix as a step.
    A companion that is missing, not executable or not the current render is a WARN, not a FAIL.
- **New adapter key `PROJECT_NOTES_FILE`** (C-13; default `AGENTS.md`): the file /onboard writes project facts into.
  `kit-info health` FAILs an empty value, an absolute path or one with a `..` segment. /onboard, /spec and the
  implementer name it where they named AGENTS.md. With a value other than `AGENTS.md`, /onboard also drops its step
  that makes CLAUDE.md import `@AGENTS.md`. With the default, every render is byte-identical to 0.5.0.
- **Staging** (C-13): `kit-enable` no longer stages a path it created that git ignores (`.gitignore` or `info/exclude`),
  and lists it as "created (not staged: ignored)", and stages the rest. If `git add` itself fails, it lists every path
  it gave it as "created (not staged: git add failed)". In 0.5.0 one ignored path made the whole `git add` fail. It
  applies in repo mode, the only mode that stages.
- Two derived template names, `FOLD_FIXUPS` (`RUN_FOLD_FIXUPS=on`) and `NOTES_IN_AGENTS` (`PROJECT_NOTES_FILE` is
  `AGENTS.md`), which `kit-info render` knows and which aren't adapter keys.

**Tests and tooling**
- Tests: a contract test per change, in new files: core-hawthorne-fold (`tests/test-contract-fold.sh`,
  `tests/test-hawthorne-fold.sh`, `tests/test-hawthorne-fold-report.sh`, `tests/test-kit-info-fold.sh`,
  `tests/test-hawthorne-fold-review-r1.sh` to `-r7.sh`) and core-enable-personal (`tests/test-enable-personal.sh`,
  `tests/test-kit-health-precommit.sh`, `tests/test-kit-info-enable-personal.sh`, `tests/test-pipeline-notes-file.sh`,
  `tests/test-enable-personal-review-s7b-r1.sh`, `tests/test-enable-personal-review-s7b-health.sh`), with a new fixture
  (`tests/fixtures/hawthorne-overlay-0.5.0.txt`). Locked tests changed at the user's approval: `tests/test-pipeline.sh`,
  `tests/test-pipeline-ship.sh` and `tests/test-pipeline-agents.sh` each add `ADDED_060=(PROJECT_NOTES_FILE
  NOTES_IN_AGENTS)` to the names their forward check allows (core-enable-personal D-1 A),
  `tests/test-pipeline-skills.sh` the same (D-3 A), and `tests/test-hawthorne-fold-review-r4.sh` skips its
  relative-paths case on a git without `relative-paths` (core-hawthorne-fold D-5 A).
  Additions only: `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv` gain a row for each of the four
  keys, the web mock's adapter.conf gains `RUN_FOLD_FIXUPS`, `ENABLE_CORE_FILES`, `ENABLE_PRECOMMIT` and
  `PROJECT_NOTES_FILE`, and the workspace mock's gains `RUN_FOLD_FIXUPS`.
  The 0.4.0 render and morning-actions fixtures weren't edited: a default render and report are as before.

**Known limits** (accepted for 0.6.0)
- Raw-rebase refusal (`docs/specs/core-hawthorne-fold/review-s6-r1.md` F8, `-r2.md` G7): it misses the spellings
  `HW_GIT` shares with the push entry: a quoted `-C "a b"` path, `/usr/bin/git`, a quoted `"git"`, a user's own git
  alias, the pager flags `git -P`
  and `git -p`, and a space-separated `--git-dir <x>` or `--work-tree <x>` before the subcommand (`HW_GIT` knows only
  `-c`, `-C <x>` and `--long[=x]`). It also misses an inline alias (`git -c alias.<x>=rebase <x>`), and the wrappers
  the run's guard doesn't know (`nice`, `ionice`, `stdbuf`, a leading `! `), which skip the push entry too. None of
  them loosens anything against 0.5.0, which allowed a rebase anywhere but the base; widening `HW_GIT` would change the
  other entries too.
- Fold, still open in 0.6.0, from the S6 reviews
  (`docs/specs/core-hawthorne-fold/review-s6-r2.md` G3 and G6, `-r2b.md` H2; and in
  `docs/proposals/`: `core-hawthorne-fold-review-s6b.md` R5-4 to R5-6, `-review-s6b-r6.md` R6-3 and R6-4,
  `-review-s6c-r7.md` R7-1, R7-3 and R7-4, all with the `core-hawthorne-fold` prefix; D-5 A and D-6 A):
  - It assumes nothing else writes the checkout while it runs. An edit made to a tracked file during the fold is
    discarded when the fold resets the branch, and a branch switch made by another process isn't guarded against.
  - A worktree on an unborn branch (`git worktree add --orphan`) is refused ("whose HEAD git cannot read") until it
    has a commit. When the fold's repo is itself a linked worktree (possible in a workspace), its own admin dir's HEAD
    counts as holding the range, so the fold there is always refused.
  - It reads history through git's object store and trusts it. A rewritten loose commit object (same id, a different
    parent) can hide a branch that holds the range from `for-each-ref --contains` and `merge-base`, the same class as
    replace refs; the identical-tree after-check doesn't catch it when the tree matches. Forged packs, a commit-graph
    or an alternate store do the same. The rebase itself still sees replace refs (the fold doesn't export
    `GIT_NO_REPLACE_OBJECTS`), so a replace ref can change what the rebase replays; the after-check catches a
    different result: the branch is reset and the fold refused.
  - Under `SHELLOPTS=noglob`, each glob in `WORKSPACE_REPOS` (the default `src/*`) matches nothing. When the list's
    last entry is a glob, the fold stops at "can't list the repos" (exit 2, nothing changed). Otherwise it folds only
    in the repos named by literal paths and skips the others without saying so. With `kit_list_repos`, the fold lists
    the repos and reads each one's worktrees as usual.
  - It trusts the tools it finds on PATH and the shell's environment: a PATH entry or an exported function that
    replaces `git`, `find` or another tool it calls can make it see nothing holding the range, or see a dirty tree as
    clean, and then the rebase stops and the reset discards the uncommitted change.
  - A tracked file whose whole name is newlines, with an uncommitted change, reads as a clean tree: the rebase stops,
    and the reset discards that change. A fix to both dirty-tree reads (`hw_repo_dirty`,
    `hw_tree_dirty`) is planned for 0.6.1 (D-6 A).
  - A ship branch name or repo path holding twelve digits in a row is redacted in the morning report, so its undo step
    names `[id]` and git refuses it. The report shows short shas, so redaction can't turn the step into `[id]` by
    them; but in a repo of more than about four million objects a short sha can have twelve or more characters, and
    one that is all digits can still be redacted. Read the full shas in the run file then.
  - When the run lock is held as the fold halts with the branch left folded, the halt isn't recorded: the fold exits 3
    and prints a "halted" line with both shas, but the run file keeps only the note naming the pre-fold sha, and the
    morning report doesn't show the fold.
- Personal enable, still open in 0.6.0 (`docs/proposals/core-enable-personal-review-s7b-r1.md`, `-review-s7b-r2.md`,
  `-fix-s7b.md`):
  - (core-enable-personal D-2 A) With `ENABLE_PRECOMMIT=gitdir`, a repo whose hook is an older core render FAILs
    `kit-info health` after a sync that changes the hook template, until the user deletes the core's hook and re-runs
    enable (ADAPTER.md gives the steps). Enable never overwrites a hook.
  - (S7B-4, R2-3) "Holds the line" is a whole-line match with no line before it that starts with `exit` followed by a
    blank or the end of the line. The line inside a quoted heredoc or a conditional, or after `exit;`, `exec <cmd>`,
    `return 0`, `{ exit 0; }` or `true && exit 0`, still passes health and enable, though the shell never runs it. A
    full parse isn't worth it.
  - (S7B-5, core-enable-personal D-4 A and D-6, open) `kit-info health` reports a companion `<KIT_NAME>-pre-commit` that
    is missing, not executable or not the current render as a WARN, not the FAIL D-4 A asked for: the locked
    `tests/test-kit-health-precommit.sh` asserts the WARN, and only the user can edit it. A missing or non-executable
    companion makes every commit in that repo fail; a changed one that exits 0 lets commits through with only the
    WARN. It lands once D-6 is decided.
  - (S7B-9, core-enable-personal D-5, open) When `core.hooksPath` comes from the global or system git config, the
    effective hook is one every repo on the machine runs, and enable gives the same step (add the line there).
    Following it makes commits in repos without the kit fail, as `<KIT_NAME>-pre-commit` isn't found. It fails closed;
    the user decides D-5.
  - With the default `hookspath`, enable sets `core.hooksPath` even when `.git/hooks/pre-commit` exists, so that hook
    stops running without a word. This is 0.5.0's behaviour, kept; a candidate for a later release.
  - (R2-1) The every-worktree check runs only when the main checkout's `core.hooksPath` is relative. A hooks path set
    per worktree (`extensions.worktreeConfig`, `git config --worktree`) isn't checked in the other worktrees. With a
    relative, untracked hooks path, health checks only the worktrees that exist when it runs: one added later (an
    agent's worktree in a run, made after preflight) has no hook until health runs again.
  - (R2-2) A linked worktree whose path holds a newline is skipped by the `git worktree list --porcelain` read.
  - (R2-4) A `core.hooksPath` that ends in a newline is read without it, so health and enable check another file than
    the one git runs.
  - (R2-5) Between enable's check and its write, a directory (or a link to one) that appears at the hook's path
    receives the hook inside it, and enable says "created".
  - (R2-6) When check-ignore fails and `git add` stages some paths but exits 1, enable lists every path as not staged.

## 0.5.0 (2026-11-29)

Two changes for kits whose repos or review systems differ from the core's defaults: where agents run and whether specs
are committed (pipeline places), and who answers a decision and how the floor treats a run's choices (status and
people). The interface it adds is 5 adapter keys (`AGENT_ISOLATION`, `SPECS_TRACKED`, `HANDOFF_TEMPLATE`, `USER_LABEL`,
`CHECK_WORKSPACE_REPOS`), 1 adapter.sh function (`kit_isolation`), 3 commands (`kit-info isolation`, `kit-info
specs-ignored`, `kit-status handoff`) and 1 decision-header tag (`[ask: <who>]`). Each defaults to 0.4.0's behaviour, so
a kit that sets none keeps working, apart from the decide floor (C-19) below, which tightens every kit.
[MIGRATION.md](MIGRATION.md) has the section `## 0.4.0 to 0.5.0`, with each key, function and command. These change
behaviour:

**Pipeline places**
- **New adapter key `AGENT_ISOLATION`** (C-6; default `worktree`, under which this key changes no render; the decide and hawthorne skills change for C-19 below):
  `worktree`, `none` or `caller`. `none` runs each task in place, in the main checkout of each repo, one at a time;
  `caller` asks a new optional adapter.sh function, `kit_isolation <root>`, through the new `kit-info isolation [<dir>]`,
  which prints `worktree` or `none` for the place. With no `kit_isolation`, `caller` prints `worktree`.
- **New adapter key `SPECS_TRACKED`** (C-7; default `yes`, as 0.4.0): `no` makes specs personal. /ship reads them from
  the main checkout's `SPECS_DIR` and never commits them, and the new `kit-info specs-ignored [<dir>]` checks that git
  ignores them in every repo. While git can still see them, `hawthorne preflight` FAILs and `hawthorne init` stops.
- **New adapter key `HANDOFF_TEMPLATE`** (C-8; default empty, and /ship's hand-off is 0.4.0's): a file of hand-off steps
  in the morning-actions syntax, printed by the new `kit-status handoff <slug>` in place of the built-in push and
  browser steps. Text for the human; nothing runs it.
- Templates test the new keys through four derived names, `AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`, `AGENT_BY_PLACE` and
  `SPECS_UNTRACKED`, which `kit-info render` knows and which aren't adapter keys.
- `kit-info specs-ignored` walks `SPECS_DIR` a component at a time (R27, R28, R29, R30): every `link` on the way inside
  the repo gets its own exclude line, beside the end's, so print and append every line; a `.gitignore` inside
  `SPECS_DIR` no longer counts as the directory being ignored; each line is asked about as a literal pathspec
  (`GIT_LITERAL_PATHSPECS` is refused by `git check-ignore`, so the path gets a `./` in front), so a name such as
  `:specs` is no pathspec magic; and the in-place check before an implementer starts asks for the `test(<id>)` commit
  only when the test-writer just ran, so a task whose tests are already committed, and a resumed task, pass when they
  are committed at HEAD.

**Status and people**
- **The decide floor** (C-19): `hawthorne decide` is a tightening for every kit, with no key to turn it off. It refuses
  an answer unless the brief's confidence is high or medium, the answer is the brief's own recommendation, it is never
  the deferral, and the header carries no `[ask: <who>]` naming someone else. It checks the brief file and, for a brief
  already logged, the logged entry too; a refusal exits 3 and records no answer; a brief it had to file first stays in the log as an open entry.
- **The `[ask: <who>]` tag** (C-19): a decision header may carry `[ask: <who>]`. `kit-status` leaves it out of the
  question text, and an open entry that names someone other than the user (or `USER_LABEL`) is not counted as "waiting
  on you"; the outputs say `get D-<n> answered by <who>` instead.
- **New adapter key `USER_LABEL`** (C-11; default `user`, e.g. `demo-user`): the name `kit-status decision answer`
  writes for the person who answered. It is written into the spec's tracked `decisions.md`, so pick a name you are
  happy to publish. `kit-info health` FAILs a value outside `^[A-Za-z][A-Za-z0-9._-]{0,31}$`.
- **New adapter key `CHECK_WORKSPACE_REPOS`** (C-12; default `off`, as 0.4.0): `on` makes `kit-status --check` run its
  git checks in each repo of a multi-repo workspace. With `on`, a spec with `plan.md` and no status file is a MISMATCH
  (`--check` exits 1) instead of a note, in a single repo too. `kit-info health` FAILs anything but `off` or `on`.
- `kit-status decision add` now accepts `Confidence: High` (and `Medium`, `Low`) in any case; the `Confidence:` line is
  still required. It also accepts the bold key, `**Confidence:** high`.

**Tests and tooling**
- Tests: a contract test per change, in new files: core-pipeline-places (`tests/test-kit-info-pipeline-places.sh`,
  `tests/test-pipeline-isolation.sh`, `tests/test-pipeline-specs-untracked.sh`, `tests/test-pipeline-ship-handoff.sh`,
  `tests/test-hawthorne-specs-untracked.sh`, `tests/test-kit-guard-tests-inplace.sh`,
  `tests/test-pipeline-places-review-r1.sh`, `tests/test-pipeline-places-review-s4-r2.sh`) and core-status-people
  (`tests/test-kit-info-status-people.sh`, `tests/test-status-answer-label.sh`, `tests/test-status-ask-tag.sh`,
  `tests/test-status-check-workspace.sh`, `tests/test-status-handoff.sh`, `tests/test-hawthorne-decide-floor.sh`,
  `tests/test-status-people-review-s5-r1.sh`, `tests/test-status-people-review-s5-r2.sh`,
  `tests/test-status-people-review-s5-r3.sh`, `tests/test-status-people-review-s5b.sh`,
  `tests/test-status-people-review-s5b-r4.sh`, `tests/test-status-people-review-s5b-r5.sh`,
  `tests/test-status-people-review-s5b-r6.sh`), with new fixtures (`tests/fixtures/morning-actions-0.4.0.txt`,
  `render-0.4.0.sha256`, `status-check-ws-0.4.0.txt`, `status-decisions-0.4.0.txt`) and `tests/mocks/web/kit/handoff.txt`.
  Locked tests changed at the user's approval: `tests/test-pipeline.sh`, `tests/test-pipeline-ship.sh` and
  `tests/test-pipeline-agents.sh` each add five template names (`AGENT_IN_WORKTREE`, `AGENT_IN_PLACE`,
  `AGENT_BY_PLACE`, `SPECS_UNTRACKED`, `HANDOFF_TEMPLATE`) to the names their forward check allows (core-pipeline-places
  D-2 A). Status and people made no locked-test edit. Additions only: `tests/fixtures/kit-info-defaults.tsv` and
  `kit-info-full.tsv` gain a row for each new key, and the web mock's adapter.conf gains `SPECS_TRACKED` and `USER_LABEL`, and the workspace mock's gains
  `AGENT_ISOLATION` and `kit_isolation`.

**Known limits** (accepted for 0.5.0)
- Pipeline places. Finding 5: a `[` or `\` glob character in `SPECS_DIR` (`docs/sp[e]cs`) and a `SPECS_DIR` inside a
  submodule stay "not ignored" after the step. It fails closed: `kit-info specs-ignored` exits 1 and the user checks
  that repo by hand. A `*` or `?` is different: the check passes, and the printed line also hides sibling paths it
  matches (`docs/spacs/`). Escape them in the exclude file by hand.
- Pipeline places, from the S5 guard review of T11 (docs/proposals/core-pipeline-places-review-s5-t11.md, D-11 A),
  still open in 0.5.0: a chain of links (`docs/specs` to `../bridge`, which links to `private/specs`) gives the middle link no exclude line, so
  git still shows `bridge` after the step; a newline in a directory or link target name splits or drops a printed line,
  and the check can pass while git shows spec files; a `SPECS_DIR` that is a regular file passes the check while git
  shows it.
- `kit-info render` can't stack conditions, so the three /ship SKILL lines that need a workspace and in-place together
  stay in the workspace `none` render. For the same reason, the `none` render keeps three worktree reasons that need
  specs and isolation together: the actions stay right, the reasons don't hold in place (/ship's step 1 "agent
  worktrees are made from commits", its step 3 "Before any worktree starts", and /hawthorne prep's step 2 "worktrees
  only see commits").
- In a workspace with `HANDOFF_TEMPLATE` set, the "repeat the push" sentence stays, followed by the line naming
  `kit-status handoff` (D-8 A). An empty `note:` line in a hand-off template behaves as in 0.4.0 (D-9 A). In a
  workspace, a repo's own `.agent/allow-test-edits` covers in-place edits only; the workspace root's covers both (D-6
  A). An in-place retry builds on the failed attempt's commits (D-7 A).
- The decide floor reads a deferral only as a parenthesised option, or one whose text starts "defer" (in any case,
  bullets and markdown aside). `C. Wait` and `C. Leave it open` are not read as the deferral. Write it `(C. defer — …)`.
  A deferral written in inline code or quotes (`` `Defer` ``, `"Defer"`) is not read either. Write it plainly.
- The floor reads the option as one letter (`B`, `Option B`, `(B)`), the confidence as exactly `high` or `medium`, and
  every `[ask: <who>]` tag in the header, in any case. An Option field or confidence it can't read, it refuses. A
  Recommendation is refused for the second-choice forms below, when the floor can't read a leading letter (`either A or
  B works`, `"A" or "B"`), or when two Recommendation lines disagree; other text after the letter is a reason.
- The `Confidence:` key counts only after a line start, whitespace, or one of `*`, `(`, `[`, `>` (with one `_` after
  it). `Over-confidence:` and `Self-confidence:` are not the field, but the floor still reads their value and refuses a
  low one. A space-like character other than ASCII whitespace after the colon (an EM SPACE, say) is not read as space,
  so the brief is refused. The floor reads the confidence only on the Recommendation line and the line after it.
  `[Confidence: medium]` is the field, but it is refused because its value reads `medium]`; `[Confidence: medium.]` is
  decided. `smaller.Confidence: high` is not read as the field, so the confidence is missing and the brief is refused.
  `Confidence: high — the tests pin it.` is refused: end the value with a period, `Confidence: high.`.
- A reason that mentions another option is decided (`A because B needs a migration`, `plan B`, `B-tree`, `A because
  C-19's floor …` all leave the recommendation as A). Only a second option letter of the brief, joined to the leading
  one by `or` or `and` (in any case), `/`, `+`, `&`, `,`, `;` or `|`, is refused (`A or B`, `A/B`, `A OR B`, `Option A
  or Option B`, `A or OPTION B`, `A, B`, `A & C`), with markdown, quotes or spaces around either letter (`**A** or
  **B**`). Every capital in a joined run is checked, so `A or X or B`, `A or
  X2 or B`, `A, 2, B` and `A, I or B` are refused; a capital that isn't one of the brief's options (`A, I think, …`) is
  not a second choice unless another joined capital follows it. `A or A` is not a second choice. A capital followed by a
  digit counts as a letter, so `A or B2` is refused. `A, C-19 says so` is refused too when the brief has a C: the floor can't tell it from a second
  choice, so it fails closed. Write `A because C-19 says so`. A capital right after a digit or a space, without a
  separator (`A or X2B`, `A or X B`), isn't joined, so that brief is decided as A.
- `or` or `and` with a letter glued on still reads as a separator, so `A orB`, `A, 2 orB` and `A, 2andB` are refused (it
  fails closed). Put a space after the word. A separator broken by an invisible character (a zero width space inside
  `or`, say) is not read as one, so that brief is decided as A. A second option joined by any other word (`A vs B`, `A
  then B`, `A, or perhaps B`) is decided as A. Write one letter, then `because`.
- An `[ask:]` tag spelled with a lookalike non-ASCII letter (a KELVIN SIGN K, say) is routed by the status views but not
  refused by the floor. The session-start line and `/decide` don't yet route an `[ask: <who>]` entry to the person it
  names.
- The digits in `USER_LABEL` depend on the locale: health can pass `P²` under a UTF-8 locale.
- A Recommendation line of 100 KB or more takes seconds to check (about 10 s at 100 KB). A timeout leaves the brief
  unanswered, though it may already be filed as an open entry.
- With `CHECK_WORKSPACE_REPOS=on`, a repo counts as touched when the plan names a path that starts with the repo's path
  (`src/app/`, not `src/web/src/app/`). A sentence in the plan's prose that names a repo's path counts too.

## 0.4.0 (2026-11-28)

Three changes to who the core trusts and what `agent-verify` can run for a kit: a kit can approve a repo's config files,
the Stop gate can trust a stamp an agent can't forge, and a kit can add verify modes of its own. Every new key has a
default that keeps 0.3.2's behaviour, so a kit that sets none keeps working; [MIGRATION.md](MIGRATION.md) has the
section `## 0.3.2 to 0.4.0`, with each key and function. The interface it adds is 7 adapter keys
(`BASE_BRANCH_FALLBACKS`, `VERIFY_STAMP_TRUSTED`, `PREFLIGHT_VERIFY`, `VERIFY_KIT_MODES`, `TEST_EVIDENCE_EXTRA`,
`VALUE_EXCLUDE`, `AUDIT_VALUES`), 2 adapter.sh functions (`kit_config_file`, `kit_test_globs`), 1 hook
(`hooks/kit-record-verify.sh`), 1 stack-module verb (`plan-root`) and 1 plan-line field (`may-be-missing`). A kit that
sets none of them still sees the behaviour changes marked "on by default" below. These change behaviour:

**Config trust**
- **A kit can approve a repo's config and policy files** (new optional adapter.sh function `kit_config_file <path>
  <config|deny|allow>`). The core then reads the approved copy of each `REPO_CONFIG` file and `allow-commands` file,
  reads nothing from an unapproved one, and reads a `deny-commands` file live plus its approved copy, so a new deny
  line applies at once and a removed one waits for approval. `agent-verify` refuses to run on an unapproved config file
  and writes no stamp; kit-status, Hawthorne and Moab ask the kit before they read one. A crashing or unknown answer
  refuses: the hooks block, the bash guard refuses every command, the CLIs exit nonzero and `kit-info health` FAILs.
  With the function undefined, nothing differs from 0.3.2.
- **`base_branch` tries `BASE_BRANCH_FALLBACKS` in order** (new key, default `main master`) when neither `BASE_BRANCH`
  nor `origin/HEAD` names the base, so a repo whose base has another name is found without config. An entry that isn't
  a valid branch name is skipped, and `kit-info health` WARNs naming it. With the default, 0.3.2's two names are tried
  as before.
- **A kit can add protected-test globs per root** (new optional adapter.sh function `kit_test_globs <root>`). The test
  guard adds them to the globs in force, and they only ever add. Exit 3 adds nothing. A crash or any other exit
  protects every file under that root: the test guard refuses every edit there, new files included, and health FAILs.
- **An adapter.sh that stops loading refuses** (on by default). An exit, a `set -u` trip or a failed source while a kit
  function is loaded makes `ka_call` return 99, and the guards refuse instead of reading the function as undefined.
  `kit-info health` FAILs "adapter.sh doesn't load", probes a linked worktree's `kit_test_globs` and config files, a
  workspace repo's worktree and the nested kit root the Hawthorne guard reads, prints one line per config or policy file
  and finds its root the way the bash guard does. A kit's own top-level EXIT trap still runs after a clean load, as in
  0.3.2. A kit that writes the reserved name `KA__OK`, `KA__LOADED` or `KA__LISTED` gets a refusal or, in the cases
  under Known limits, 0.3.2's answer.

**Trusted verify stamp**
- **A stamp an agent can't forge** (new key `VERIFY_STAMP_TRUSTED`, default empty: off, and the core behaves as 0.3.2): an
  absolute or `~/` directory outside every repo. A new PostToolUse hook, `hooks/kit-record-verify.sh` (registered when
  `VERIFY_STAMP` is set), records `<dir>/<sha256 of the scope root's path>` after a bare `<VERIFY_CMD> <fast or full
  mode>` Bash call (only `--all` or `-v` may follow) that printed a passing line for that mode, with no `SKIPPED BY`
  line, when the fingerprint it computes equals the one in the checkout's `VERIFY_STAMP`. Piped, chained, backgrounded
  or env-prefixed commands, failing runs, `paths` and `diff` never record. With the key set, the Stop gate trusts only
  that record, so a stamp forged in the checkout no longer satisfies it, and its block message says the pass counts only
  from a bare run. The sandbox is still the boundary: with it off, a renamed copy of the hook can forge a record.
- **`agent-verify` prints `fingerprint: <hex>` just before its summary** (when it wrote a stamp and `VERIFY_STAMP_TRUSTED` is set) and the record hook records only when it
  matches the tree and the in-checkout stamp, so a tree swapped after the call is not recorded (a swap while verify runs
  is still not caught). The value is the one verify computed when it wrote the stamp, from a reserved driver variable
  (`AV_STAMP_FP`) cleared at start. Both stamp writers
  return 1 under kit-mode, so a kit mode script that runs a stamped `fast` fails at "write the verify stamp".
- With `VERIFY_STAMP_TRUSTED` set, the test guard refuses edits under the directory, the bash guard refuses a write that
  names it together with the record hook in command position or `kit_trusted_stamp_write` anywhere, the installer
  denies `Edit(<dir>/**)` and refuses a value that isn't absolute or has a `.` or `..` component, and the directory
  joins a run's protected paths (doubled slashes and `$HOME` spellings included). A value that isn't absolute, or has a
  `.` or `..` component, is never trusted. The guard also refuses `install`, `dd of=`, `rsync`, `python` and `rm` of a
  parent directory against the directory, and running the record hook through `{`, `!`, `if`, `then`, `eval`, `xargs`,
  `env`, a path-qualified shell, zsh, dash, ksh, `VAR=value`, `nice`, `setsid`, `stdbuf`, `flock`, `ionice`, `chrt`,
  `taskset`, a case arm, a `$(...)` before the hook or a blank after a `-c` quote.
- **The bash guard refuses a command over 131072 characters, or with any line over 16384,** while
  `VERIFY_STAMP_TRUSTED` is set, before any pattern runs, and says it is too long: a PreToolUse hook that times out
  lets the call through, and the cap bounds how long one line's patterns can run. It counts characters in the hook's
  locale, not bytes (see Known limits).
- **New key `PREFLIGHT_VERIFY`** (default `run`): `stamp` makes preflight, inside Claude Code (`CLAUDECODE` set), run no
  build and pass only when the trusted stamp holds the current fingerprint, saying when it was recorded. A missing or
  stale stamp fails with a step to run the bare verify command, then preflight again. From the user's shell preflight
  still runs verify. `stamp` needs `VERIFY_STAMP_TRUSTED`, and `/hawthorne prep` tells the user to run the bare verify
  first.
- `kit-info health` has new FAILs: `VERIFY_STAMP_TRUSTED` not absolute or `~/`, or inside the repo, a workspace repo or
  the workspace root; the key set with `VERIFY_STAMP` empty; `PREFLIGHT_VERIFY=stamp` with the key empty, or a value
  other than `run` or `stamp`; and a record hook that can't run, as `hooks/kit-record-verify.sh: <why>`. A hook that
  can't run records nothing and never lets a Stop through.

**Kit verify modes and evidence**
- **A kit can add `agent-verify` modes** (new key `VERIFY_KIT_MODES`, default empty): one
  `<mode>|<path>[|user,before-config]` a line. `agent-verify <mode> ...` runs the kit's script from the root with the
  rest of its arguments unchanged, after repo config is approved (a `before-config` mode runs before the approval check
  and loads no config), and never writes a stamp. A `user` mode exits 2 when
  `CLAUDECODE` is set or stdin or stdout isn't a terminal; that stops mistakes and is not a boundary (see Known limits).
  **These names are reserved: a core mode's name, `help`, and the kit's own `VERIFY_FAST_MODE` and `VERIFY_FULL_MODE`
  values.** `agent-verify` never runs a kit script for them, and `kit-info health` FAILs them, a missing, relative or
  non-executable path, a duplicate or empty name and a bad flag.
- Stack modules may answer a new verb, `plan-root <fast|full>`: in a workspace, its plan runs at the workspace root
  before any repo's steps, and its test logs count as evidence. A module that doesn't provide it changes nothing.
- A `lint` plan line may end in a sixth field, `may-be-missing`: exit 127 then prints `SKIPPED: not installed`, warns,
  and is counted in the PASS line instead of failing. No other kind takes the field.
- **ANSI colour codes are stripped from test logs before the evidence check** (on by default), so a coloured summary
  counts. Stripping can't add a count, so no run that failed the check before passes it now without a real summary.
- **New key `TEST_EVIDENCE_EXTRA`** (default empty): EREs checked beside the default test-evidence pattern, each as its
  own pattern. **An entry that matches the empty string (`.*`, a trailing bar), or isn't a valid ERE, is warned and
  left out, and health FAILs** (a pattern that matched everything would make every run count as evidence). A repo's
  `TEST_EVIDENCE_REGEX` still replaces both. ADAPTER.md's examples require a count of at least one where the format has
  one (`Tests run: [1-9]`), so a zero-test summary is not evidence.
- **New keys `VALUE_EXCLUDE`** (default empty) and **`AUDIT_VALUES`** (default `off`): `VALUE_EXCLUDE` exempts path
  globs from `VALUE_RULES` and `IDENTIFIER_PATTERNS` only (the env-file and client-exposed name checks still apply), and
  `AUDIT_VALUES=on` makes `agent-verify audit` check tracked files against them, one `values` row a hit, never the
  value. With it on, a value pass that can't finish fails the audit, so `--accept` can't save an incomplete scan; a line
  that holds a `VALUE_ALLOW` or `FAKE_IDS` string is still checked, as `full` does; and a tracked path holding a colon
  gets its own name and line in the row. A repo's config or the environment never sets `VALUE_EXCLUDE`.

**The guard keys**
- **`agent-verify` no longer passes the four guard keys from a repo's config** (on by default; `PROTECTED_TESTS`,
  `BASE_BRANCH`, `SPECS_DIR`, `LOCAL_DB_HOSTS`) to the commands its steps run (`EXTRA_FAST_CMD` and a module's plan
  steps). A key that `agent-verify`'s own environment already held with a non-empty value still passes through (an empty
  one counts as absent, as `cfg_get` reads it), and the driver and the stack modules still read every config key. A kit
  hook reads those four keys with an environment value first, so an outer repo's config no longer changes what a hook
  decides on another repo a step works in. This isn't a boundary (see Known limits). A step that read one of these
  four from its environment now has to read the repo's config file itself.

**Tests and tooling**
- **`tests/run.sh` runs the test files in parallel** (`TEST_JOBS`, default the machine's core count; `1` runs them one
  after another, as 0.3.2 did), with `test-kit-rules.sh` and `test-tools-check.sh` alone after the rest, and runs
  shellcheck in slices. The totals line is unchanged. A kit that runs it after a sync gets the same pass or fail, faster.
- Tests: a contract test per change, in new files: core-config-trust (`tests/test-config-trusted*.sh`,
  `tests/test-base-branch-fallbacks.sh`, `tests/test-kit-guard-tests-repo-globs*.sh`,
  `tests/test-kit-info-config-trust.sh`), core-stamp-trust (`tests/test-stamp-record.sh`,
  `tests/test-stamp-trust-review-*.sh`, `tests/test-kit-stamp-trusted.sh`, `tests/test-kit-info-stamp-*.sh`,
  `tests/test-hawthorne-preflight-stamp.sh`), core-verify-kit (`tests/test-verify-kit-modes.sh`,
  `tests/test-verify-kit-review-s3.sh`, `tests/test-verify-plan-root.sh`, `tests/test-verify-lint-skipped.sh`,
  `tests/test-verify-evidence-extra.sh`, `tests/test-verify-value-exclude.sh`, `tests/test-verify-audit-values.sh`,
  `tests/test-kit-info-verify-kit.sh`) and release-0-4-0 (`tests/test-verify-config-guard-keys.sh`,
  `tests/test-verify-config-guard-keys-review-s3.sh`). Locked tests changed at the user's approval:
  - the pass stubs in `tests/test-stamp-record.sh` and `tests/test-stamp-trust-review-s2.sh` print the stamped
    fingerprint line (core-stamp-trust D-5 A);
  - `tests/lib.sh` (campaign D-7 C) also unsets `PROTECTED_TESTS`, so the repo's config key can't leak into the tests'
    scratch kits;
  - the release-notes checks in `tests/test-kit-info-config-trust.sh` and `tests/test-kit-info-stamp-trust.sh` print
    `# SKIP` where `docs/specs/` isn't shipped, so a vendored copy passes;
  - `tests/run.sh` runs in parallel (campaign D-5 A);
  - `tests/test-redaction-edges.sh`, `tests/test-redaction-scrub-order.sh` and `tests/test-slots.sh` list SC2329 beside
    SC2317 in their shellcheck disables, and `lib/hawthorne/policy.sh` gains a comment-only SC2154 directive
    (shellcheck 0.11 splits the code; campaign D-6 A);
  - `tests/test-kit-hooks-health.sh`'s R41 check also allows `kit_config_file` and `kit_test_globs` (core-config-trust
    D-2 A);
  - `tests/fixtures/kit-info-defaults.tsv` and `tests/fixtures/kit-info-full.tsv` gain a row for each new key, and the
    mock kits' adapters gain the new keys and functions (additions only).

**Known limits** (accepted for 0.4.1; each is in ADAPTER.md or the proposal named)
- Config trust. A kit that writes `KA__OK` at load time and also keeps a pass-through `builtin()` or `unset()` alive past
  the source (by `readonly -f`, its own `unset()`, or a disabled `unset`) can answer 0 with no output, and a kit that
  writes `KA__OK` only in the call and exits 0 from its own EXIT trap answers 0 with no output too; in both the test
  guard passes where 0.3.2 refused (core-config-trust D-11 A; docs/proposals/core-config-trust-s2d-accept-or-rethink.md).
  Also open: a kit that declares `KA__OK` readonly with no value and exits 0 from its EXIT trap, a kit DEBUG trap (0.3.2
  too), a helper that writes `KA__OK` and then exits or fails only in the call, the core's EXIT trap showing in
  `trap -p EXIT` inside a kit's function, a kit that disables `builtin`, `unset`, `enable` or `declare` (99), a
  `builtin()` that drops `declare` together with a disabled `unset` (127, not 99), and a clean kit whose own EXIT trap
  prints the line `KA__LOADED reserved` (99, a refusal). A kit can forge the probe's marker lines from its own EXIT trap
  or a pass-through `builtin`, which gives 0.3.2's answer in the cases the tests cover.
- Stamp trust. The bash guard matches line by line, so a `$(` split over two lines and a multi-line `case` arm still
  reach the record hook, as do 16 wrapper spellings, `HW_C` (a wrapper before a push), the `rm`-only ancestor rule and
  case prose refused only when the hook path follows the `)`. The length cap counts characters, so multibyte input under
  it takes as long as on 0.3.2 (506 s for eight 16383-character lines), and it bounds one line's patterns, not the
  guard's time: ASCII takes about 4.8 s per 16 KB line, and 65536 one-character lines 70.8 s. The guard's own pattern
  cost on a long line is about quadratic (12.8 s at 104 KB). Whether a timed-out guard lets the command through is
  untested. The installer has no `onFailure: "block"` for the hook entries. A swap while verify runs is not caught.
  ADAPTER.md's "Known gaps (0.4.1)" lists them.
- Kit modes. A `user` mode's refusal stops mistakes only: an agent that drops `CLAUDECODE` under a pty, or runs the
  kit's script by path, bypasses it, so a kit must keep a `user` mode's effect where an agent can't write it (core-verify-kit
  D-5 B: 0.4.1 adds each `user` mode to a run's forbidden list and to the shell guard). A tab in `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` escapes the
  reserved-name check in the driver (the reservation splits on spaces only), and health and the driver disagree on a value
  with a space (Q1). With `AUDIT_VALUES=on`, a tracked path holding a tab is written raw into the row and so breaks its
  columns (Q2a), and a repo's own git config (`grep.column=true`, `color.grep=always`) silently stops anchored
  `VALUE_RULES` in the audit's value pass (Q2b; `full` isn't affected). On a terminal, `agent-verify --help` lists kit
  modes whose reserved names never run (Q3). All four are in docs/proposals/core-verify-kit-review-s3-r2.md.
- Guard keys. The change above stops the four keys only. Other repo-config keys still reach steps and can change what
  a hook answers (`VENDORED_PATHS`, `IDENTIFIER_PATTERNS`: a step's test guard gives "ask" where a direct run refuses).
  A repo's own `EXTRA_FAST_CMD` can set a guard key for its step (`PROTECTED_TESTS=x <step>`). A kit mode's script gets
  the guard keys (the driver exports the whole config to it), so anything it starts, a nested `agent-verify` included,
  records them as inherited and passes them on to its steps.
- Workspaces. `av_values_init` builds its patterns once per shell, the vendored list included, so in a workspace every repo
  after the first uses the first repo's vendored list, in `full` and in the audit's value pass. This was already so in
  0.3.2 for `full`.

## 0.3.2 (2026-11-26)

Two fixes from the first kit on 0.3.1 (web-agent-kit's core-0.3-adoption). No adapter key or function changes
(`KA_KEYS` and `KA_FUNCTIONS` are as they were), so a kit syncs it as it is: [MIGRATION.md](MIGRATION.md) has the short
section. These change behaviour:

- **The state locks hold one writer at a time on every `mkdir`** (D-5). kit-status, Hawthorne and Moab each took their
  lock with `mkdir`, and uutils coreutils 0.10 (Ubuntu 26.04's default `mkdir`) tells more than one racing caller it
  made the directory. Parallel `kit-status set … task … start` calls lost updates on every run there: 4 to 7 of 8
  landed. The three locks now share `kc_lock_try` (`lib/common.sh`), a file created with `O_EXCL` that holds the
  taker's pid. `.lock` is a file, not a directory; a 0.3.1 lock directory left behind counts as held, and the message
  names the command that removes either kind.
- **The core's own files trip no client-exposed value check** (D-7 B). A kit that vendors the core without naming it in
  `VENDORED_PATHS` scans the core's lines as its own added lines, and one audit fixture spelled a secret-looking name
  behind `PUBLIC` in its source, so `agent-verify full` failed at "risky values in added lines". The fixture builds the
  name at runtime; the file its test writes is unchanged.
- `sync-core.sh` names a tarball that doesn't exist, instead of printing the usage line.
- Tests: a contract test per change, in new files (`tests/test-locks.sh`, `tests/test-verify-core-self-values.sh`,
  `tests/test-sync-core-args.sh`). `tests/test-locks.sh` puts a `mkdir` that always says yes first on PATH, so it fails
  on a `mkdir` lock whatever the host's `mkdir` does. The locked `tests/test-verify-audit.sh` changed at the user's
  approval (the fixture line).

## 0.3.1 (2026-11-24)

Fixes from the first week on 0.3.0. No adapter key or function changes (`KA_KEYS` and `KA_FUNCTIONS` are as they were),
so a kit syncs it as it is: [MIGRATION.md](MIGRATION.md) has the short section. These change behaviour:

- **The e2e slot brief prints manifests in `LC_ALL=C` order** (C-17), whatever order the scan found them in and
  whatever the locale, so the same repo gives the same brief on every box.
- **The installer's sandbox probe retries up to 3 times and never opens the sandbox on one bad probe** (C-14). One failed
  `bwrap` try on a busy box used to write `sandbox.failIfUnavailable: false`. It now writes false only when every try
  fails and nothing says true was wanted: it never writes false over a `true` or over a settings file it can't read or
  parse, and warns that it kept true. `KI_ALLOW_SANDBOX_FAIL_OPEN=1` allows the downgrade (ADAPTER.md, "Environment
  variables").
- **Reports redact adjacent ids and say when they couldn't** (C-16). Two 12-digit ids one character apart are both
  redacted (the first match used to eat the separator the second needed). The error when `IDENTIFIER_PATTERNS` can't be
  applied names the kit's own config file, not a fixed one. The Hawthorne morning report is redacted too, with the same
  built-in rules and `IDENTIFIER_PATTERNS` as `kit-status --report` (`lib/redact.sh`); when the patterns fail, or the
  redaction itself fails, the report is still written, with a warning before its first section.
- **The `ts-eval` rule no longer flags `new Function(this, <id>, {...})`** (C-25), a call that builds an object and
  isn't dynamic code. A narrowing: nothing it flagged before is newly flagged, and `new Function(<string>)` is still
  flagged. The js stack's `rules.yml` checksum changed with it.
- **A run's sessions know they're in a run** (C-29). Each session starts with `HAWTHORNE_RUN` set and
  `--disallowedTools=AskUserQuestion`, so a night's lead can't wait on a question nobody is there to answer.
  Preflight requires `--disallowedTools` in the installed `claude`'s help and FAILs without it.
- **Settings files that aren't one JSON object are caught** (broken JSON, several documents, `null`, `false` and other non-objects, dangling symlinks) (C-30). The dry run warns about each, and preflight FAILs on one,
  instead of reading it as empty. Drop-ins under `managed-settings.d` are read along with `managed-settings.json`.
- **The decision log's Unblocked list shows items as written** (K-1), not cut down. **Confirming a Hawthorne answer
  keeps one Decided entry and one Unblocked entry** (K-2), where it used to leave two of one.
- Tests: a contract test per change, in new files. Locked tests changed at the user's approval:
  `tests/test-release-files.sh`'s pins are relaxed, `tests/stub-claude.sh`'s `--help` also lists `--disallowedTools`, and
  `tests/test-verify-js-verbs.sh`'s `rules.yml` checksum is re-pinned.

## 0.3.0 (2026-11-22)

The workflow moves into the core: the kit hooks, `agent-verify`, the pipeline's agents, skills and rules, the
capability slots, and the installer, tool checker and enable script. A kit keeps only what makes it different, in its
adapter. Every new key has a default, so a kit that sets none keeps working; [MIGRATION.md](MIGRATION.md) lists what a
kit on 0.2.3 changes, in order, and which of its own files it can then delete.

- **Every command an agent gives the user is a numbered, copy-ready step** (`lib/steps.sh`): one command a step, each
  in its own fenced block with what to expect, in hand-offs, `/decide` follow-ups, status answers, the morning report
  and the Moab check-in. Scripts the user runs from a step live under `ACTIONS_DIR` (default `.agent/actions`), and
  no agent may run one; reading one is fine.
- **The kit hooks are in the core** (`hooks/kit-guard-bash.sh`, `hooks/kit-guard-tests.sh`,
  `hooks/kit-require-verify.sh`, registered in `hooks/kit-hooks.json`). The shell guard blocks publishing,
  production migrations, non-local databases, destructive ORM commands, `.env` reads and snapshot rewrites; the test
  guard locks existing test files; the Stop gate wants a fresh verify stamp. They're fail-closed: no `jq` or `git`, a
  bad adapter or rule line, or a payload that isn't JSON refuses everything, and `kit-info health` FAILs on each. A
  kit adds its own hosting and deploy CLIs with `GUARD_PROD_RULES`, and adds to every other list with a `GUARD_*` or
  `PROTECTED_TEST_GLOBS` key; nothing it sets removes a built-in rule. With no `VERIFY_STAMP`, the Stop gate is off and
  health WARNs.
- **`agent-verify` is in the core** (`bin/agent-verify`, `lib/verify/`), with its stacks as modules (`lib/stacks/`:
  `js` and `py`, or a kit's own) that run as child processes and speak a line protocol (ADAPTER.md). It covers `fast`,
  `full`, `e2e`, `formal`, `diff`, `audit` and `paths`, in a repo or a workspace of repos, with one stamp at the
  workspace root. A repo's verify config is read as data, never run, and the environment wins over it. The scanners
  take a kit's rule packs, client-exposed prefixes and value rules (`SCAN_RULE_PACKS`, `CLIENT_EXPOSED_PREFIXES`,
  `VALUE_RULES`), and `hooks/kit-format-and-lint.sh` formats and lints a file after an edit (`FORMATTERS`).
- **Capability slots.** A part of the workflow that depends on the stack is a slot: a contract, a default where a
  generic one exists, and a required choice where none does. An unfilled slot is never skipped silently. e2e is the
  first (`E2E_FRAMEWORK`, `lib/slots/e2e/`): unset, it shows under Needs attention in `diff` and `full` and never fails;
  invalid, it fails `e2e` and `full` and health FAILs. `kit-info slots` shows each slot, `kit-info slots suggest e2e`
  reads the repo's files, and `kit-info slots brief e2e` writes onboarding's decision brief.
- **The pipeline is in the core as templates** (`agents/`, `skills/{spec,ship,verify,onboard,formal-model}/`,
  `rules/WORKFLOW-RULES.md`), rendered with the kit's keys. The agents and skills install under generic names
  (`planner`, `test-writer`, `implementer`, `reviewer`, `verifier`; `/spec`, `/ship`, `/verify`, `/onboard`), and the
  status skill is `/kit-status`. A kit describes its stack with keys such as `TEST_STACK_HINTS`, `REVIEW_CHECKS` and
  `ONBOARD_STEPS_FILE` instead of editing prompts.
- **The installer is in the core** (`tools/kit-install.sh`, `lib/install/`). It checks everything before the first
  write, so a refusal leaves the machine as it was, and refuses root, a run inside Claude Code and a missing required
  tool. It places the agents and skills without overwriting an edited one and prunes the ones it no longer installs,
  merges `~/.claude/settings.json` from the core's layer (`templates/settings.json`), the kit's and the user's, writes
  the hooks with absolute paths, and writes the kit's block into `~/.claude/CLAUDE.md` and Codex's rules.
  `--print-settings` shows the merge and writes nothing. The `INSTALL_*` keys say where everything goes. Review
  fixes: `INSTALL_SETTINGS_REMOVE` removes entries only from the user's own settings file, never the core's or the
  kit's layer; `INSTALL_HOME` may not be, hold or sit inside `~/.config/<kit name>`, `~/.claude/agents` or
  `~/.claude/skills`; a hook command's path is written bare and single-quoted only when it holds a character outside
  `[A-Za-z0-9._/+@-]`, and an install directory or a kit hook's script path holding a single quote is refused; a
  settings path that is a list on one side and not a list on the other (a scalar in the user's own settings.json where
  a layer has a list, say) is refused before any write, with the path named, and so are a kit layer's null
  permissions or sandbox section and a `KIT_NAME` built from another key; re-installing no longer adds a blank line
  before the rules block.
- **`kit-info tools` checks the tools by running them** (`CHECK_TOOLS`, plus a kit's `kit_probe_tool`,
  `kit_install_tool` and `kit_tool_hint`), and `--install` installs what it can.
- **`tools/kit-enable.sh` turns a kit on in a repo or a workspace**: the starting files (`templates/repo/`, plus a
  kit's `ENABLE_FILES`), git excludes (`ENABLE_EXCLUDES`) and the secret-scanning pre-commit hook. It writes only what's
  missing and never commits. The pre-commit hook catches C-quoted paths, names that aren't valid UTF-8 and a `.env`
  symlink replaced by a real file, and refuses the commit when git can't list the staged files.
- **`kit-metrics` is in the core** (`bin/kit-metrics`): a row per shipped spec, in one repo or a workspace.
- **Releases leave `docs/specs/` out** (`.gitattributes`), and `tools/release-check.sh` builds a release from a scratch
  clone, syncs it into a scratch kit, installs it under a scratch `HOME` and enables a scratch repo, writing nothing
  else.
- Tests: a contract test per change, against both mock kits; existing test files are locked, so later cases go in new
  files.

## 0.2.3 (2026-11-13)

Found by the first live Moab trial's two nights and check-ins. No adapter key changes, so a kit syncs it as it is.

- **The morning cleanup works as written.** It used to give `git worktree prune && git branch -D <task branches>`,
  which fails for a branch still checked out in a worktree and missed the test-writer's and review-fix worktrees. It
  now removes each worktree inside the repo whose branch a ship branch holds, task branches' too, then deletes the
  branches. A worktree holding files git doesn't track gets `--force`, with the files named so they're read first.
  A branch no ship branch holds is kept and listed.
- **The checkout goes back to the base when a run ends**, when it's on the run's ship branch with nothing
  uncommitted. The report's Evidence section says where it was left, and why when it wasn't moved.
- **The gate approves `git commit -q -m` and `-q -F`** (two new overlay rules), and judges `cd <dir> && <one command>`
  (or `;`) as that command run in `<dir>`, when `<dir>` is inside the run's checkout: subagents write it to commit in
  their worktree. The run guard checks the base branch in `<dir>` too. Anything else is still one plain command only.
- **A repo with no remote gets a local review** in the morning actions (`git diff`, then a local `--no-ff` merge and
  `kit-status mark <slug> merged`) instead of the kit's push and PR template.
- **Questions the night filed that block nothing are shown**: the report's Needs you has "Questions waiting on you",
  and the check-in has "Still open". A parked task's question isn't listed twice.
- **`hawthorne spec <slug> done` moves the spec's phase on** (`handoff`, or `verified` when the evidence is missing or
  says NOT READY), so kit-status no longer says "integrate, then review" after a finished night. A partial run, or a
  campaign stage covering part of a spec, doesn't.
- **Moab sees a merge in git.** A finished stage whose branches' tips are in the base is marked merged by itself, so
  `moab prep` no longer needs `--merged` recorded first. The tips are kept when the stage finishes, so deleting the
  branch or adding commits before merging doesn't hide it. A squash or rebase merge still needs `--merged`.
- **The forecast gives each stage left at least a day** (one stage a night). It said "averaging 0 days a stage" and a
  finish date of today with a stage to go.
- **The check-in no longer prints a jq error** once every stage is done, and spend is shown in whole cents.
- Tests: the stub lead can work in a worktree, stay on its ship branch, write evidence and file a follow-up; its cost
  is settable (`STUB_COST`). New cases in `test-contract.sh` and `test-moab.sh`, each checked to fail on 0.2.2.

## 0.2.2 (2026-11-12)

Found by the first live Moab trial: S1's preflight failed in the user's terminal.

- **The Claude login check gives `claude auth status` no stdin.** `timeout` runs it in its own process group, so from
  a terminal claude stopped on SIGTTIN until it was killed at 30 seconds, and preflight read that as no answer
  (UNKNOWN, so the stage didn't start). The sandbox probe's command gets no stdin either.
- The test stub now answers `auth status` only when its stdin is `/dev/null`, and S1's start in `test-moab.sh` runs
  with stdin left open, so this can't come back unnoticed.

## 0.2.1 (2026-11-12)

Found by the first live Moab trial, before any real stage ran.

- **A campaign's stage starts only through `moab`.** `hawthorne start` and `hawthorne resume` refused nothing for a
  stage, and `hawthorne approve` told the user to run `hawthorne start`, which skipped the stage's preflight (base
  merged in, login and credentials, days and money left). Both now refuse a stage that Moab didn't start and name
  the command: `moab start <campaign>` or `moab resume <campaign>`. A run without a campaign works as before.
- **`moab status` and `kit-status campaign` see a stage's approval.** They said "hawthorne approve <run>" for a stage
  already approved; now it is "prepared and approved: from your own shell: moab start <campaign>".

## 0.2.0 (2026-11-11)

Adds Moab, the multi-night tier, marked experimental. Everything from 0.1.0 works as before; the Hawthorne changes are
new flags and fields that a run without a campaign doesn't use.

- **Moab** (`bin/moab`, `lib/moab/`, `skills/moab/`, `templates/campaign.md`): a campaign of nightly Hawthorne stages
  with a daily check-in. `plan`, `lint`, `init`, `approve`, `checkin` (and `--record` with the one-line verdict),
  `prep`, `preflight`, `start`, `status`, `stop`, `resume`, `close`, plus `journal` and `exit` for a stage's lead.
  Locked defaults: one stage a night, each on its own branch; the next starts from the base after the merge, or stacks
  on the last stage's branch if the user chose that; a check-in every morning, unless `UNATTENDED_NIGHTS: 2` and the
  last night was clean, and never more than 2 nights in a row. Preflight before every stage: approval, days, USD,
  a usage-limit stop, Claude's login, the kit's credentials (UNKNOWN stops), health, the base fast-forwarded and merged
  into the stage branch (a conflict lists the files and doesn't start), and Hawthorne's preflight. `close` writes the
  final report and a lessons proposal for AGENTS.md / CLAUDE.local.md, then archives the state.
- **Hawthorne**: `init` takes `--only <slug>=<T1,T2>`, `--ship <slug>=<branch>`, `--from <slug>=<branch>` and
  `--campaign <c>/<stage>`. `task done` checks the merge into the spec's own ship branch. Decisions record their risk.
  A new forbidden entry, the user's own Moab commands, and `.agent/moab/*` is protected. The report reviews a stacked
  branch onto the branch it stacks on, and a campaign stage points at `moab checkin` instead of `kit-status mark`.
- **kit-status**: `kit-status campaign [<name>] [--json|--line]`, and a Campaigns section in `--report`.
- **Adapter keys**: `MOAB_STATUS` now defaults to `experimental`; new `MOAB_MAX_UNATTENDED_NIGHTS` (1 or 2) and
  `KIT_CREDENTIALS` (`none` for a kit whose runs need nothing beyond Claude's login).
- **Rules**: CORE-RULES.md has a Campaigns section.
- **Tests**: `test-moab.sh`, a three-stage campaign over simulated nights on both mock kits; new kit-info and contract
  cases for the new keys and the Moab forbidden entry.

## 0.1.0 (2026-11-11)

The first release, extracted from the web agent kit. With the web kit's adapter, the web kit's own kit-status and
Hawthorne tests pass against it unchanged (237 and 450).

- **Adapter contract** (ADAPTER.md): `kit/adapter.conf`, parsed and never sourced, and an optional `kit/adapter.sh`
  whose functions run in a child bash. Every key has a default; `kit-info` shows each with where it came from.
- **kit-info**: `show`, `get`, `--json`, `health` (PASS/WARN/FAIL lines, the kit's own `kit_health` passed through),
  `credentials <hours>` (OK, EXPIRED, or UNKNOWN when the kit has no check: never a guess), `root`, `repos`,
  `render` for the skill and rule templates, and `forbidden`.
- **kit-status**: moved from the web kit; branch prefix, paths, names, the verify command and its stamp come from the
  adapter. In a multi-repo workspace, `--check`'s git checks say they weren't run.
- **Hawthorne**: moved from the web kit and generalized the same way. The forbidden list is the core's plus the kit's
  `OVERLAY_FORBIDDEN`, and `PROTECTED_PATHS` joins the run's own controls; a kit can only add. A broken entry or an
  unrunnable `GUARD_HOOK` fails closed. Morning actions come from the kit's template. A multi-repo workspace works:
  preflight, base and refs checks, task branches, morning actions and cleanup are per repo.
- **Skills** (`/hawthorne`, `/decide`, status) and **CORE-RULES.md** (truthfulness, decision briefs, unattended runs,
  status), as templates.
- **Tools**: `make-release.sh`, `sync-core.sh` (which pins the release in `core.lock` and reads the kit's adapter with
  the new core), `core-check.sh`.
- **Tests**: contract tests on two mock kits (138), kit-info (118), the release tools (49), and a check that the core
  holds no personal or employer-specific words. They all run in a vendored copy too, which is what sync-core does.
- **AGENTS.md**: the rules for changing the core, here or (never) in a kit's vendored copy.
