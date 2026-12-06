# core-0-6-2: release notes

The CHANGELOG lines for release-0-6-2 (which owns CHANGELOG.md, VERSION, README.md and MIGRATION.md), the new test
files, the user's locked edits, the user's steps and the known limits. Built from the requirements (R1 to R36), the
decisions D-1 to D-10 (`kit-status decision list core-0-6-2`) and the merged `feat(Tn)` commits of this spec.

## CHANGELOG lines

A patch release: it only fixes or tightens. It adds no adapter key, adapter function, command or verb (R32). Most of
it hardens guards that every kit shares, so most behaviour changes below are new refusals.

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
  line is refused, as blunt rules that fail closed: git spelled with quote marks, a backslash or `$'...'` and `$"..."`
  pieces (`g\it`, `g''it -C <wt>/b`, `g$'i't -C <wt>/b`; `"git"` is fine, and so is `g''it` followed straight by its
  subcommand, which has no option to hide a `-C`); a subcommand spelled with quote marks, a backslash or `$'...'`
  inside it (`find -execdir git -C <wt>/b me''rge`; a pair of quotes only around it, `'merge'`, is read as the word);
  a global option's value holding `$`, a backtick or a backslash (`-C "$(echo b)"`, `-C b$x`, `-c x=$v`),
  which the guard can't resolve and the shell may split into more words, **so `git -C "$dir" commit` is refused**:
  write the path; a value the scan reads holding an unquoted glob or brace (`find -execdir git --attr-source {HEAD,-C}
  <wt>/b merge`, which the shell reads as `HEAD -C`; quoted, `-c 'x.y={a,b}'`, it is fine);
  options followed, where the subcommand goes, by text the shell may turn into more words (an
  expansion, a backslash, a quote not followed by a letter, a redirection, a glob or a brace: `--attr-source $(echo
  merge) -C b merge`, `git -C <p> >log -C b merge`, `git -C <p> {-C,b} merge`), **which also refuses a commit message
  that isn't shape S and names git before such text (`-m "use git $(date)"`)**; a global option the guard doesn't
  know; and an option word with quote marks or a backslash (`"--no-pager"`), which the shell drops. A message that
  ends with a git option glued to its closing quote (`git add -A && git commit -m 'explain git --attr-source'`, `-m
  "R4 refuses git -C"`) passes: a known option followed by a quote mark that doesn't pair within the word ends that git's
  text (were the quote to open one instead, the shell would glue what follows into the word, and git refuses it as an
  unknown option). An unknown option, or one glued to a pair of quotes (`--attr-source'' HEAD -C b`), is still refused.
  Every check also reads the line with its backslash-newlines joined (`g\<newline>it -C <wt>/b merge`, and
  `g\<newline>it merge` run in a worktree on the base). **On any line, `$'...'` quoting with an escape that can spell a
  letter (`\x..`, `\u..`, `\U..`, an octal `\1..` to `\7..`) is refused**, since the guard can't read the word it spells
  (`g$'\x69't merge`), also when a backslash-newline splits it (`g$\<newline>'\x69't`), and **so is the same text
  where the shell wouldn't expand it**, in a message or a quoted string (`-m "docs: the guard refuses g$'\x69't"`,
  `printf '%s' "$'\x41'"`), as a message naming git before `$(` is; `$'\n'`, `$'\t'` and `$'\0'` are fine. A `cd` or `pushd` path with an expansion is still not
  resolved: only 0.6.1's check of the cwd covers it.
- **R5, R6: the run guard's command position and git word are wider, so more lines are refused.** `HW_C` accepts the
  shell guard's wrappers (`nice`, `ionice`, `setsid`, `stdbuf`, `chrt`, `taskset`, `flock`, `timeout` and `env` with
  options, `!`, and the keywords `if`, `then`, `elif`, `else`, `do`, `while`, `until`), also before a push. `HW_GIT`
  accepts a quoted or glued `git`, a path ending in `/git`, `-p`, `-P`, `--no-pager`, a space-separated `--git-dir`,
  `--work-tree`, `--namespace`, `--attr-source` or `--shallow-file`, and a quoted `-C "a b"`. A command ends at `<`
  and `>` too. An inline `git -c alias.x=...rebase...` and a user alias whose expansion holds `rebase`, `push`, `pull`
  or `commit` with a hook-skip option are refused (aliases are read from git's config once per call that has `git` in
  command position).
  **An alias is resolved only on a plain line** (`git`, then only `-p`, `-P`, `--paginate`, `--no-pager` or `-c
  <word>`, then an unquoted word, and nothing else), where git reads the config the guard reads. A `-c` value holding a
  newline isn't plain (`git -c 'x.y=a<newline>b' p`, or `push`): the entries read a line at a time and would see
  neither the alias nor the push, so the quote that runs past the line is refused as below. On any other line with
  git in command position, a subcommand that isn't one of git's built-in commands (`git --list-cmds=builtins`) is
  refused. The subcommand is the word after git's global options as git 2.53 names them, each value read as one run
  of plain characters and quoted strings (`--attr-source <tree-ish>` and `--shallow-file <file>` take one too, so `git
  --attr-source status p` reads `p`), and a global option the guard doesn't know is refused there, since it may take
  the next word as its value. Where the shell may read those words differently, the line is refused rather than
  parsed: a global option's value holding `$`, a backtick or a backslash, even quoted (`git --attr-source $(echo
  status) p`, `-C \<newline><dir> p`, **and also `git -C "$dir" status`**), a quote that runs past the value onto the
  next line, an unquoted glob or brace, a redirection or substitution where the subcommand goes (`git >/dev/null p`,
  ``git `echo p` ``), and a line where only the copy without quote marks puts git in command position when it holds a
  backslash or a quoted space. Every forbidden entry also reads the command with its backslash-newlines joined
  (`gi\<newline>t pu\<newline>sh`). Refused: an alias
  from another repo's config (`-C`, `--git-dir`, `cd`, `GIT_DIR`, `HOME`), **and also `git lfs`, `git submodule` or
  the user's own harmless alias after a `cd` or a `-C`**; run those as a plain line. A quoted,
  escaped or expanded subcommand (`git 'push'`, `git pu\sh`, `git $x`), git behind `xargs` with no subcommand, a line
  that sets git config through the environment (`GIT_CONFIG_COUNT`, `_KEY_<n>`, `_PARAMETERS`, `_GLOBAL`, `_SYSTEM`)
  or `--config-env`, and `-c include...` are refused, and `core.hooksPath` is read in any case and with its quote
  marks taken out (`-c CORE.HOOKSPATH=...`).
  A line that makes the run guard's cost grow is refused past the hook's deadline, not allowed; a 200 000-character
  line gets an answer in 10 s (R10).
  **The run guard and the gate refuse a line when their own check crashes** (a `set -u` error, or any answer but
  allow or refuse), for a small command and in the bounded child alike; 0.6.1 read a crash as allowed. The
  forbidden list's own entries (push, pull, config, deploy, publish and the rest) and 0.6.1's checks for moving,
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
  (`<kit>/./mode-x.sh`, `cd <kit> && bash ./mode-x.sh`), also read with quote marks taken out. A plain kit mode
  whose script shares that base name is refused too.
- **R11: the shell guard's record-hook rule refuses the shapes 0.4.1 listed as gaps.** The 16 wrapper spellings
  (wrapper options that take an argument, wrappers by path, `builtin`, `coproc`, `unshare`, redirections before the
  command, `env -u X`), a `$(` or `case` arm split over lines, and an empty expansion before the hook (`${x-} <hook>`,
  `$x <hook>`). The ancestor rule now covers `mv`, `rmdir`, `find ... -delete` and `rsync --delete`, as it covers `rm`.
- **R13, R14: more refusals in every session.** The shell guard refuses `agent-verify <mode>` and the script of a
  verify mode marked `user`, run by its path as configured or by its file name after any path (`<kit>/./x.sh`,
  `<kit>//x.sh`, `./x.sh` after a `cd`, and a kit directory holding a space, quoted or escaped: `"<dir>/x.sh"`,
  `'<dir>'/'x.sh'`, `<d>\ <ir>/x.sh`), so **a script elsewhere with the same file name is refused too: give a user
  mode's script a distinctive name**. Each line is also read with its quotes and backslashes taken out, as the run
  guard reads it, so a name split by them (`x''.sh`, `x\.sh`, `a"-"b.sh`, `agent-verify 'mode'`, `ag'e'nt-verify`) is
  refused too, and so is quoted text that reads as one without its quotes (`echo 'a;' x.sh`). A command holding a
  backslash-newline is also read with those joined, as the shell joins them, so a name split over lines
  (`x\<newline>.sh`, `agent-veri\<newline>fy <mode>`) is refused too; a line ending in an escaped backslash (`\\`) is
  joined as well, which only adds a line to try, and a joined line naming `agent-verify` or the script counts toward
  the caps below like any other (1000 continued lines of 1 KB joined into `agent-verify fast` are refused for its
  length). With a user mode set,
  **a line that names `agent-verify` or a user mode's script file name (as written or without its quotes) and is over
  16384 bytes is refused, and so is a command whose such lines come to over 32768 bytes in all** (each distinct line
  counted once, and its unquoted copy once more when it differs; a repeated line counts once), before the pattern runs:
  its cost grows about as the square of a line's length. A line naming neither never reaches it, at any length. It
  refuses the user's Hawthorne and Moab commands on
  a line that also puts `systemd-run`, `at`, `batch` or `crontab` in command position (or a command word holding an
  expansion, a glob or a comma, which may be one: `b=batch; $b`, `$(echo at)`, `$e -i` with `e=env`; also on a line
  holding `<<` before a later line naming one) or clears or sets `CLAUDECODE` (`env -u CLAUDECODE` in any spelling,
  `env -i`, `env -`, `CLAUDECODE=`, `export CLAUDECODE=`, `unset`, `export -n`, `declare +x`, also by path, inside
  `bash -c '...'` or
  `eval '...'`, and with the name quoted or not written out), and a user command run anywhere in a command that names
  `CLAUDECODE` or clears a name on another line (a newline is a `;`), behind a wrapper (`sudo`, `script`, `watch`,
  `find -exec`, `xargs` and the like) or with the command or verb not written out (`$M start`, a function's `"$@"`,
  `$(...)`, a backtick, `mo''ab`, `moab${IFS}start`, a glob, `{moab,start}`, `alias`, `hash -p`). A command word that is
  or begins with a backtick substitution (`` `echo env` -i ``, `` `echo at` now ``, `` e`echo nv` -i ``) holds an
  expansion, as `$(...)` does, inside double quotes too. A `(` or `{` after a word other than `if`, `then`, `elif`,
  `else`, `do`, `while`, `until`, `time` or `coproc` starts no command (bash reads it as a syntax error, the `(` of a
  `NAME()` definition, a case pattern or a brace word), so the quoted text after it in a message isn't read as one:
  `'docs (v1,v2): ...'`, `"(main, ship)"`, `"(\$n times)"` and `{a,b}` beside a user verb pass, as they did before
  round 2. After `function NAME` a `(` or `{` opens the function's body and starts a command
  (`function worker { env -i <verb>; }` is refused, as are `NAME () {`, `NAME() (` and a `{` starting the next line),
  wherever the word `function` stands, so a message naming `function NAME (a,b)` beside a user verb is refused. A user
  command run
  behind `sudo`, `su`, `runuser`, `doas`, `setpriv` or `exec -c` (which reset the environment) is refused on its own,
  and so is a name built at run time (`local $n`, `export "$n"=`, `read "$n"`, `printf -v "$n"`) beside one. The check
  reads the command with its quotes taken out, so a quoted `;` or newline counts: a commit message holding
  `; moab start`, or a line starting `moab start`, that also names `CLAUDECODE` is refused. So do a quoted `$(`, a
  quoted backtick, a `)` (a case arm) and a keyword before `(`: a message line naming a user verb is refused when it
  starts with `` `...` `` or `` - `...` `` (as a heredoc body fed to a shell would run it), or holds `(a) $x`,
  `then (a,b)` or `if (a,b)`. Nothing is refused by it
  unless the command, quotes and backslashes taken out, names `hawthorne`, `moab` or `CLAUDECODE`. It needs `awk`: a
  command with a quote or backslash, or naming one of those, is refused while `awk` fails.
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
  backslash after it;
  a kit mode's script gets no guard key. A kit that read these from a step now gets them unset, and **a repo whose
  `EXTRA_FAST_CMD` passes a guard key's `NAME=value` as a plain argument (`make test BASE_BRANCH=x`) now exits 2**:
  write it another way, and so does one that names a key just before a backslash (`grep 'BASE_BRANCH\s'`). Not read: a name built by an expansion or spelled with an ANSI-C escape inside it, one set
  without `=` (`read`, `printf -v`, a nameref) and make's spaced `'KEY = x'` (ADAPTER.md).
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

## Test files

New, all mode 100755, shellcheck clean, with no twelve-digit run (R33): `test-hawthorne-guard-k3-r1.sh` to `-r4.sh`,
`test-hawthorne-guard-k3-misreads.sh`, `test-hawthorne-guard-k3-property.sh` (with `tests/fixtures/policy-0.6.1.sh`),
`test-hawthorne-guard-tighten.sh`, `test-kit-guard-bash-0-6-2.sh`, `test-kit-guard-env-heredoc.sh`,
`test-install-onfailure.sh`, `test-verify-guard-keys-0-6-2.sh`, `test-config-trusted-review-0-6-2.sh`,
`test-slots-adapter-only-0-6-2.sh`, `test-slots-followups.sh`, `test-verify-e2e-script-0-6-2.sh`,
`test-status-decide-floor-0-6-2.sh`, `test-kit-info-specs-ignored-0-6-2.sh`, `test-enable-personal-shared-hook.sh`,
`test-hawthorne-heartbeat-contract.sh`, `test-hawthorne-heartbeat-notes.sh` and
`test-hawthorne-guard-review-0-6-2.sh`. From the review rounds: `test-kit-guard-review-0-6-2.sh`,
`test-kit-guard-r2-0-6-2.sh` to `-r4-`, `test-hawthorne-guard-r2-0-6-2.sh`, `-r2b-`, `-r3-`, `-r3b-`, `-r3c-`, `-r4-` and
`-r4b-`, `-r5-` and `-r6-`, `test-hawthorne-notifier-hang-0-6-2.sh`, `test-slots-review-0-6-2.sh`, `test-specs-walk-dotdot-0-6-2.sh`,
`test-verify-e2e-evidence-r2-0-6-2.sh` and `test-config-trusted-d6-0-6-2.sh`. From D-12 A and D-13 A:
`test-config-trusted-d12-0-6-2.sh` and `test-verify-guard-keys-d13-0-6-2.sh`, and from their review (round 7)
`test-config-trusted-d12-r7-0-6-2.sh` and `test-verify-guard-keys-d13-r7-0-6-2.sh`, and from round 8
`test-verify-guard-keys-d13-r8-0-6-2.sh`.

## The user's locked edits

The user's U1 check-in edited these locked files (D-3, D-4, D-6, D-8, D-9, D-10 A, capability-slots D-6 A and R21's
skill text): `tests/test-slots.sh`, `test-slots-kit-info.sh`, `test-slots-empty-additive.sh`,
`test-install-hooks.sh`, `test-verify-config-guard-keys.sh`, `test-verify-core.sh`,
`test-config-trusted-review-s2d.sh`, `test-config-trusted-review-s2d-r1.sh`, `test-pipeline-places-review-s4-r2.sh`,
`test-kit-health-precommit.sh`, `tests/fixtures/render-0.4.0.sha256` and `skills/decide/SKILL.md`. Later edits, each
the user's: U2 (D-11 A) gave item 4's kit in `tests/test-slots-followups.sh` the js stack module; U3 (D-12 A, D-13 A,
`docs/proposals/core-0-6-2-D-12-D-13-locked-edit.patch`) moved S3 in `test-config-trusted-review-s2d.sh` and
`-s2d-r1.sh`, and D5, D5c and Z14t in `test-config-trusted-d6-0-6-2.sh`, to 99, and the argument row in
`test-verify-guard-keys-0-6-2.sh` to exit 2. Every other 0.6.1 test file passes unchanged.

## The user's steps

1. **CLAUDE.local.md** (R35; the file isn't tracked): remove the "run guard misreads" lesson from the core-0-4-0
   campaign section. K-3 landed, so a commit on a branch named like the base in a scratch repo, and a message holding a
   word then `-n`, are no longer misread.
2. **Each kit reinstalls after the release** so its guard entries get `onFailure`; `kit-info health` WARNs until it
   does and prints the step. MIGRATION.md's 0.6.1 to 0.6.2 section (release-0-6-2's) carries it.

## Known limits

- Two test comments are stale (D-15 A; review round 7, findings 5 and 6), and every assertion in both files is right:
  the header of `tests/test-verify-guard-keys-d13-0-6-2.sh` says each row ran its step with the key set before the
  fix, but the plain-argument row never set it; and line 15 of `tests/test-config-trusted-review-s2d.sh` still lists
  S3 as residual, while its row is closed by D-12 A. Both files are locked; 0.6.3 corrects them in new files.
- The shell guard is still a pattern on one command line, not a parser. A wrapper outside its list isn't seen, and its
  cost still grows with a long line; the cap bounds length (bytes), not the number of lines, `cd` commands or a kit's
  deny lines. ADAPTER.md's "Known gaps" holds what is left. The Hawthorne and Moab check (R14) costs time linear in
  the command, with no length cap (one `awk` pass, then word splitting; under 10 s for each 1 MB command tried, under
  gawk and mawk). A wrapper outside its list, a command whose names are all built at run time (neither `hawthorne`,
  `moab` nor `CLAUDECODE` written, even split by quotes), a script file or a copy of `moab` or `hawthorne` under
  another name run with `CLAUDECODE` cleared, and a copy of a user mode's script under another name aren't seen. R14
  reads each line on its own, so a `$(...)` or backtick substitution split over lines (`` `echo e\ `` then
  `` nv` -i <verb> ``) isn't read as the command word it makes. The
  shell guard's other rules still cost more than linear on some long commands (100 KB of `(` takes over 40 s, with or
  without a user mode, as on main; 100 KB of `{` takes under 1 s); only `onFailure: block` (G-4) stops one that times
  out from passing. A user mode's rule (R13) reads only a line naming `agent-verify` or the mode's script (as written
  or without its quotes), and refuses one over 16384 bytes and a command whose such lines come to over 32768 bytes:
  under those caps, the slowest command tried (two distinct lines of 15000 `{` then `agent-verify`) takes about 6 s
  for each mode marked user, at any number of lines (48 copies of a 16000-`{` line: 4 s; 200 copies: 7 s). Many
  lines cost the shell guard's other rules about 0.5 ms each, with or without a user mode, as before (10 000 lines:
  about 5 s), and 50 000 backticks on one line take about 12 s (100 000: about 49 s) in a rule outside R13 and R14,
  as before this release.
- Config trust (D-6 A, T27): **a kit whose helper writes `KA__OK` and then exits non-zero or trips `set -u` while
  adapter.sh sources in the call now gets 99** (D2, D4), where its exit code came through before; so does a non-zero
  answer from a kit that both replaces `trap` with a function that sets nothing and disables `command`. **So does the
  same helper exiting 0** (D5 and its twin S3, D-12 A, after the user's edit of the locked rows; also with `KA__OK`
  written empty or as an array with an element, behind a kit's `builtin()`), which answered 0 with no output before, so a test-guard caller read "no globs"; and so does a zero answer from that trap-defeating
  kit. ADAPTER.md's load-check limits name what stays open.
- The run guard reads git's aliases with its own process's directory and environment. A plain `git <alias>` is read
  against that config, so a hook started in another directory than the command's cwd reads another repo's aliases. A
  config file the agent writes with the file tools (a repo's `.git/config`, a `HOME` it then names) can still set
  `core.hooksPath` for a built-in such as `commit`; only the line's own spellings are refused.
- An older Claude Code ignores `onFailure`, so a guard timeout there lets the call through, as in 0.6.1. A run's own
  overlay doesn't set `onFailure` on `hawthorne-guard.sh` either, so the hook itself crashing or timing out (as
  opposed to a check inside it, which is refused) lets the call through; the run's sandbox stays the boundary.
- Six review rounds of the guards each found shell spellings a text guard misses. Following D-14, what main shares
  is named here for 0.6.3 rather than chased further: `git bisect run git push`, `fd -x git push`, a repo alias that
  pushes behind find (`find -execdir git p`), a command word built by an expansion (`g${x}t -C <b> merge`, `$(echo git)
  push`), R4 not resolving a `cd` or `pushd` path with an expansion, a merge or commit behind `find <dir> -execdir`,
  which runs in each matched entry's directory where 0.6.1's check reads the cwd, the shell guard reading R14 one line at a time (an
  alias or function defined on an earlier line), and a user mode's script name with a `$'...'` piece
  (`mode-approve-con$'f'ig.sh`).
- None of the guards is a boundary: the sandbox is.
