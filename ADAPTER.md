# The adapter contract

agent-kit-core is the generic part of an agent kit: Hawthorne (the unattended overnight run), kit-status (where specs
stand, and the decision log), the `/decide`, `/hawthorne` and status skills, and the core rules. A kit vendors it
as a pinned, checksummed copy and describes itself through an **adapter**. The core knows nothing about any kit
except what its adapter says, and a kit reaches into the core only through the commands below.

```
<kit>/<dir>/core/             the vendored core, replaced wholesale by tools/sync-core.sh, never edited
<kit>/<dir>/kit/adapter.conf   required: KEY=value lines
<kit>/<dir>/kit/adapter.sh    optional: functions, run by the core in a child bash
```

The core finds the adapter at `$KIT_ADAPTER`, or else `<core>/../kit/adapter.conf`. Vendor `core/` and `kit/` side by
side under the directory your installer copies, so the same path works in the kit's checkout and where it's
installed. In values, `@KIT@` is the directory holding `kit/` (the kit's checkout of that directory, or its installed
copy), and `@CORE@` is the core's own directory.

## adapter.conf

- One `KEY=value` a line. Blank lines and lines starting with `#` are ignored. A value may be wrapped in `"…"` or
  `'…'`; otherwise a ` # comment` after it is dropped.
- **It is parsed, never sourced.** `$(...)`, `$VAR` and backticks are kept as text. Nothing in it runs.
- It holds no secrets, and must not: it is committed with the kit. It is `.conf` rather than `.env` because kits' secret
  guards treat any `*.env` file as one.
- A **list** key takes one item a line: repeat the key. Setting a list key replaces its default, except where the
  table says the kit adds to it.
- An unknown key is a `WARN` in `kit-info health`, and a line that isn't `KEY=value` is a `FAIL`.
- `kit-info` shows every key, its value, and whether the kit set it.

### Identity

| key | default | |
|---|---|---|
| `KIT_NAME` | `agent-kit` | the kit's name, in messages; `kit-info --version` prints it with `KIT_VERSION` |
| `KIT_VERSION` | `0.0.0` | the kit's own version |
| `MOAB_STATUS` | `experimental` | the multi-night campaign tier (`moab`, `/moab`): `experimental`, or `off` to refuse it |
| `MOAB_MAX_UNATTENDED_NIGHTS` | `2` | how many nights in a row a campaign may run without a check-in: `1` or `2`. A campaign's own `UNATTENDED_NIGHTS` can only be lower, and nothing allows more than 2 |
| `KIT_CREDENTIALS` | empty | `none`: the kit's runs need no credentials beyond Claude's login, so `kit-info credentials` says OK without `kit_credentials_ok_for`. Empty: ask that function, and without it the answer is UNKNOWN, which stops a Moab stage (slot: credentials) |

### Layout and names

| key | default | |
|---|---|---|
| `ENABLE_MARKER` | `.kit/kit.env` | a file, relative to a repo (or workspace) root, that turns the kit on there |
| `ENABLE_HINT` | `create {{ENABLE_MARKER}}` | what turns the kit on, for errors that end "… first" |
| `REPO_CONFIG` | `{{ENABLE_MARKER}}`, `.agent/kit.local.env` | list: per-repo config, `KEY=value`, read with a sed parse; later wins. The core reads `BASE_BRANCH`, `SPECS_DIR` and `IDENTIFIER_PATTERNS` from it. An environment variable of the same name wins |
| `REPO_CONFIG_EDIT` | (none: the first `REPO_CONFIG` entry) | the `REPO_CONFIG` file the core's hints tell users to edit. It must equal one of `REPO_CONFIG`'s entries; `kit-info health` FAILs otherwise, and the hints name the first entry |
| `REPO_DECISIONS_FILE` | (none: `<SPECS_DIR>/decisions.md`) | the repo decision log, relative to the main checkout, with no `..` component; `kit-info health` FAILs otherwise, and the default is used |
| `SPECS_DIR` | `docs/specs` | where specs live; a repo's own `SPECS_DIR` config wins |
| `BRANCH_PREFIX` | `ship/` | a spec's integration branch is `<prefix><slug>` |
| `AGENT_PLANNER`, `AGENT_TEST_WRITER`, `AGENT_IMPLEMENTER`, `AGENT_REVIEWER`, `AGENT_VERIFIER` | `planner`, `test-writer`, `implementer`, `reviewer`, `verifier` | the kit's subagents |
| `SKILL_SPEC`, `SKILL_SHIP`, `SKILL_VERIFY`, `SKILL_ONBOARD` | `spec`, `overstreet`, `verify`, `onboard` | the kit's skills, as `/name` |
| `SKILL_STATUS` | `kit-status` | the name the core's status skill is installed under: the name of the CLI whose output it explains |
| `PROPOSALS_DIR` | `docs/proposals` | where agents in a worktree leave proposals for the lead to file |
| `ACTIONS_DIR` | `.agent/actions` | where agents write action scripts (`<NN>-<slug>.sh`) for the user to run, in their own checkout |
| `METRICS_FILE` | `.agent/metrics.csv` | one row a finished task, if the kit keeps metrics |

### Status

| key | default | |
|---|---|---|
| `FORECAST_WORKDAYS` | (none: every day) | the days kit-status forecasts count: day names `mon` to `sun`, single or ranges (`fri-mon` wraps), comma-separated, e.g. `mon-fri`. `kit-info health` FAILs on an invalid value, and every day is counted |

### Repo shape

| key | default | |
|---|---|---|
| `WORKSPACE_MODE` | `repo` | `repo`: one git repo. `multi-repo-workspace`: a directory holding `ENABLE_MARKER`, with git repos below it |
| `WORKSPACE_REPOS` | `src/*` | list of globs, relative to the workspace root, naming its repos. `kit_list_repos` replaces it |
| `BASE_BRANCH_FALLBACKS` | `main master` | branch names, space-separated, tried in order when neither `BASE_BRANCH` nor `origin/HEAD` names the base: the first that exists as a local branch is the base, else `main`. An entry that isn't a valid branch name is skipped, and `kit-info health` WARNs naming it. Empty counts as the default |

In a workspace, run state (`.agent/`) and specs live at the workspace root, a spec's branch is made in each repo a
task touches, the safety checks and morning actions cover every repo, and `kit-status --check`'s git checks say
they weren't run.

### Verification

| key | default | |
|---|---|---|
| `VERIFY_CMD` | none: **required** | the verify command as agents type it, such as `agent-verify` |
| `VERIFY_BIN` | `{{VERIFY_CMD}}` | the command the core runs itself, when that's a path rather than what's on PATH |
| `VERIFY_FAST_MODE`, `VERIFY_FULL_MODE` | `fast`, `full` | modes: one task; a finished spec |
| `VERIFY_PASS_REGEX` | `VERIFY [a-z0-9]+: PASS` | a passing summary line |
| `VERIFY_LINE_REGEX` | `VERIFY [a-z0-9]+: (PASS\|FAIL)` | any summary line |
| `VERIFY_STAMP` | none | a file verify writes on a pass, holding `kit_fingerprint`; `kit-status --check` compares it |
| `VERIFY_STAMP_TRUSTED` | none | a directory outside every repo, where the `record-verify` hook records a bare verify pass. With it set, the Stop gate trusts only that record, not the `VERIFY_STAMP` file in the checkout. Empty: off. See "The stamp" |
| `PREFLIGHT_VERIFY` | `run` | `run`: preflight runs verify itself. `stamp`: inside Claude Code, preflight checks the trusted stamp instead of running verify (it needs `VERIFY_STAMP_TRUSTED`) |
| `FINGERPRINT_EXCLUDE` | `^(\.agent/\|docs/\|\.claude/worktrees/)\|\.md$` | an ERE of paths that aren't source. It must match what your verify command uses for `VERIFY_STAMP`, and must not match the empty string |
| `RISK_REPORT_CMD` | none | the command that writes the change (risk) report |
| `RISK_REPORT_FILE` | `.agent/change-report.md` | where it writes it; a run keeps a copy per spec |
| `RISK_LEVEL_REGEX` | `^# Change report: ([A-Z]+)` | reads the level from the report's first line |
| `VERIFY_STACKS` | none | list: stack modules `agent-verify` runs. A bare name is a core module (`$CORE_HOME/lib/stacks/<name>.sh`); a path (with `@KIT@`, `@CORE@`) is the kit's own. Empty: no module runs, and `fast` says so. A kit's list replaces the default (slot: stack) |
| `VERIFY_GRAPHS` | none | list: `<stack>|<command>` replaces that module's affected-package graph (slot: graph) |
| `FORMATTERS` | none | list: modules whose `format` verb the format hook asks, in order. Empty: the hook does nothing (slot: formatter) |
| `VERIFY_KIT_MODES` | none | list: `<mode>\|<path>[\|user,before-config]`, the kit's own verify modes. `agent-verify <mode> …` runs `<path>` with the rest of its arguments unchanged. See "Kit verify modes" |
| `TEST_EVIDENCE_EXTRA` | none | list: EREs OR-ed onto the default test-evidence pattern, for runners whose summary it misses. Each entry is its own pattern beside the default, so a back-reference counts only its own groups. Require a count of at least one where the format has one, for example `Tests run: [1-9]` or `[1-9][0-9]* tests? passed`, so a zero-test summary isn't evidence. An entry that isn't a valid ERE, or that matches the empty string (`.*`, a trailing `\|`), is warned and left out, and health FAILs. A repo's `TEST_EVIDENCE_REGEX` replaces both |
| `SCAN_RULE_PACKS` | none | list: semgrep rule pack paths, added after the enabled modules' rules. A missing path fails the run (slot: scanner-rules) |
| `CLIENT_EXPOSED_PREFIXES` | none | list: env var prefixes a browser bundle exposes, each `^[A-Z][A-Z0-9_]*$`. Flagged when followed by a secret-looking word. Empty: the check doesn't run (slot: client-prefixes) |
| `VALUE_RULES` | none | list: `<label>\|<ERE>`: risky values in added lines. A match prints the label, never the value |
| `VALUE_ALLOW` | none | list: strings removed from a line before `VALUE_RULES` match (documented fake values) |
| `VALUE_EXCLUDE` | none | list: path globs (bash patterns, relative to each repo's root) exempt from `VALUE_RULES` and `IDENTIFIER_PATTERNS` only; the `.env` and client-exposed name checks still apply. Adapter-only |
| `SCAN_EXCLUDES_UNTRACKED` | none | list: untracked paths, anchored at each repo's root (`out` is `<root>/out`, never a `pkg/out` below it), excluded from semgrep and `audit`'s working-tree gitleaks scan. An item git tracks is warned about once a run and still scanned; an invalid one (absolute, empty, a `..` or `.` segment, a glob or quote character, a leading `-`, a control character) is warned about and scanned, and `kit-info health` FAILs it. `full`'s commit scan never uses the key. Adapter-only: a repo config or the environment is never read |
| `AUDIT_VALUES` | `off` | `on`: `agent-verify audit` checks tracked files against `VALUE_RULES` and `IDENTIFIER_PATTERNS`, one `values` row a hit, never the value. Anything else is off |

### Stack modules and slots

A stack module is an executable called as `<module> <verb> [args]`, with the repo root as cwd and stdin from
`/dev/null`. Exit 3 means "this module doesn't provide that verb"; any status the table doesn't allow fails the run at
a step naming the module and verb. Environment: the exported repo config, `CORE_HOME`, `KIT_DIR`, and:

| variable | |
|---|---|
| `AV_ROOT` | the repo the module works on |
| `AV_MAIN` | its main checkout |
| `AV_MODE` | `fast`, `full`, `e2e`, `diff`, `audit`, `paths` or `ratchet` |
| `AV_ALL` | `1` with `--all` |
| `AV_CHANGED` | a file: changed source under `AV_ROOT`, one path a line |
| `AV_TARGETS` | a file: `<dir>\t<reason>`, this module's affected packages, for `plan` |
| `AV_STATE` | `<root>/.agent/verify/<module name>/`, for the module's own state |
| `AV_SECTION` | set on the `attention` call only: an absolute path the module may write a markdown section to (removed before the call; a non-empty file shows as `### <module>` and its first 200 lines in the change report's Needs attention) |

| verb | prints | exit |
|---|---|---|
| `detect` | one line: what it found | 0 applies here, 1 doesn't |
| `packages` | `<dir>\t<name>` per package | 0, 3 |
| `affected` | `<dir>\t<reason>` per affected package | 0, 3 |
| `plan <fast\|full\|e2e>` | plan lines | 0, 3 |
| `plan-root <fast\|full>` | plan lines for the workspace root, run before any repo's (workspace only, cwd and `AV_ROOT` the root) | 0, 3 |
| `deps-diff <merge-base>` | `<dir>\t<added\|removed\|changed\|new-package>\t<dep>\t<from>\t<to>` | 0, 3 |
| `attention <merge-base>` | Needs attention lines, one a line (each counts as one item in the change report, and `full` prints them before its summary); called only when the repo has a merge-base | 0, 3 |
| `rules` | semgrep config paths, one a line | 0, 3 |
| `scan new` | findings in added lines, `path:line: <rule> <message>` | 0 none, 1 some, 3 |
| `scan all <tsv>` | appends `<tool>\t<rule>\t<file>\t<line>` rows to `<tsv>` | 0, 3 |
| `paths`, `tools` | lines for `agent-verify paths`; tool names to probe | 0, 3 |
| `format <file>` | problems left after fixing | 0 clean, 1 problems, 3 not my file |
| `counts <lint\|typecheck> <dir>` | `<file>\t<count>` per file with findings, root-relative, `-` for a finding with no file (the core's js and py modules count lint, js also typecheck) | 0 counted, 2 the tool failed, 3 can't count |

Plan lines are tab-separated, and the driver checks them all before running any:

| line | the driver |
|---|---|
| `need\t<tool>` | runs a step `<tool> works` |
| `step\t<kind>\t<label>\t<dir>\t<command>` | runs `bash -c <command>` in `<root>/<dir>`; `kind` is one of `install typecheck lint test suite property build mutation e2e extra`; SKIP names no `suite` (`SKIP=test` doesn't skip it), and its log is test evidence like `test` |
| `step\tlint\t<label>\t<dir>\t<command>\tmay-be-missing` | as a `lint` step, except that exit 127 (the tool isn't installed) prints `SKIPPED: not installed`, warns, and counts in the summary instead of failing. Only `lint` steps take the sixth field |
| `untested\t<package>\t<why>` | a warning, and one untested package |
| `note\t<text>` / `warn\t<text>` | a note / a warning |

**Lint ratchet.** A repo can hold a lint or typecheck step at its accepted count instead of failing it. The baseline is
`lint-baseline.tsv` in the directory of the first `REPO_CONFIG` entry (the repo root when that entry has no directory),
so `.kit/lint-baseline.tsv` for a kit whose first entry is `.kit/mock.conf`. Each non-comment line is five tab-separated
fields, `<module>\t<lint|typecheck>\t<dir>\t<file>\t<count>`: the module is its file name without `.sh`, the dir is the
package's (a leading `./` and a trailing `/` don't matter), the file is root-relative (`-` for findings with no file), and
the count is a positive integer. `#` starts a comment line. The file is read only from the merge-base with the base
branch, never from the working tree or the branch's own commits, so a branch can't raise its own limit. A malformed or
duplicate row, or a key listed twice, discards the whole baseline with one warning naming the line, and every step runs as
without one; no merge-base or no file is silent. When a `lint` or `typecheck` step fails and the baseline has rows for its
module, kind and dir, the driver calls the module's `counts` verb: if no file's count is above its row (a missing row is
0), the step passes with a WARN (`held by the ratchet, <n> findings, baseline <m>`) and its log keeps the tool's output;
otherwise it fails, listing `ratchet: <file> <old> → <new>` for each file that rose. A `counts` exit of 3, an exit of 2 or
any other status, or an output line that isn't `<file>\t<positive count>` fails the step too, naming the module. A step
that passes is never counted, and a plan-root step is never held. A change to the baseline file is a `lint baseline` line
in `diff`'s Needs attention and before `full`'s summary; a `RISK_PATHS` label for the same path wins in `diff`.
`agent-verify ratchet` counts every package of every applied module in every repo (`counts lint` and `counts typecheck`,
with `AV_MODE=ratchet`), compares each row with the merge-base's baseline, writes `.agent/ratchet/current.tsv` and
`report.md`, prints one `RATCHET:` line and exits 1 when a row is above its baseline or a `counts` call failed (a module
that can't count, exit 3, is only reported). `agent-verify ratchet --accept` is for the user's own terminal (it exits 2
with the agent's environment variable set, or stdin or stdout not a terminal). It writes each repo's `lint-baseline.tsv`
from those counts under a header comment, only when no call failed and only into a directory that exists; the user then
commits it.

Slots are plain keys with core defaults: the affected-package graph (`VERIFY_GRAPHS`), the formatter (`FORMATTERS`),
code-scanner rule packs (`SCAN_RULE_PACKS`), stack steps (`VERIFY_STACKS`), client-exposed prefixes
(`CLIENT_EXPOSED_PREFIXES`) and value rules (`VALUE_RULES`, `VALUE_ALLOW`). Each is empty by default.

**Kit verify modes.** Each `VERIFY_KIT_MODES` item names a mode, an absolute path after `@KIT@` expands, and optional
flags. Only the first argument dispatches: `agent-verify <mode> …` runs the script from the root with the rest of the
arguments unchanged, after repo config is approved and loaded, unless the item says `before-config` (which needs
`user`). Its environment: `ROOT`, `LOGDIR` (created), `CORE_HOME`, `KIT_DIR`, `AV_MODE=<mode>`, `AV_KIT_MODE=1`,
`MODE` (as `AV_MODE`), `VERBOSE=0`, and the exported repo config (not under `before-config`). It may source
`$CORE_HOME/lib/verify/run.sh` for `step` and `finish`. A `user` mode is meant for the user: with `CLAUDECODE` set, or
stdin or stdout not a terminal, `agent-verify <mode>` exits 2 before anything runs. That stops mistakes; it is
not a boundary against an agent that drops `CLAUDECODE` under a pty, or runs the kit's script by path, so a kit must
keep a `user` mode's effect (an approval, say) where an agent can't write it. No kit mode writes a stamp. A core mode's name (`fast`, `full`, `e2e`, `formal`, `diff`, `audit`, `paths` or `ratchet`),
`help`, the kit's own `VERIFY_FAST_MODE` or `VERIFY_FULL_MODE` value, a missing or non-executable script, a relative
path, a duplicate name, an empty name or a bad flag fails `kit-info health`; `agent-verify` never runs the kit's script
for a reserved name.

### Capability slots

A capability slot is a named place a repo needs filled: its e2e framework, its stack, its formatter. The registry is
`KS_SLOTS` in `lib/slots.sh`; each row names keys that already exist, and `kit-info slots` prints where each stands. A
slot is `filled`, `declined` (e2e only: the repo chose `none`, with a reason), `unfilled` or `invalid`. Layers, highest
first: the environment, the repo's config files (the last `REPO_CONFIG` entry first), the kit's `adapter.conf`, then
the core's default. That holds for the repo keys and
`E2E_FRAMEWORK`. `VERIFY_STACKS`, the `GUARD_*` keys, `PROTECTED_TEST_GLOBS`, `VERIFY_GRAPHS`, `FORMATTERS`,
`SCAN_RULE_PACKS` and `CLIENT_EXPOSED_PREFIXES` are adapter-only: the kit, then the core's default, and a repo file
or the environment never sets them. An empty
`KEY=` line in the highest file that has the key wins, so `E2E_FRAMEWORK=` leaves the slot unfilled even when the kit
sets one, except an additive key (`SCAN_RULE_PACKS`, `CLIENT_EXPOSED_PREFIXES`), where an empty line adds nothing. A list slot marked additive (scanner rules, the guards, client prefixes) shows the merged list, the
lower layer first; a higher layer adds and never removes.

```
kit-info slots                 one line a slot, in registry order; exit 1 when any slot is invalid
kit-info slots e2e             the e2e slot with its run:, tests:, evidence: and tool: lines
kit-info slots [<id>] --json   an array of {id, kind, required, additive, state, value, source, message, fix}
```

An unfilled slot and a missing framework tool are never a `WARN` or `FAIL` in `kit-info health`. A `FAIL slots` line
means a config that can't work: a malformed framework file, or the adapter setting `E2E_FRAMEWORK=custom` or `none`
(always checked), and an invalid e2e choice in the repo's config (checked when `kit-info` runs in a kit root).

An e2e framework is a file `<name>.conf` in a directory listed by `E2E_FRAMEWORK_DIRS`: `LABEL`, `TOOL`, `INSTALL`,
`SCRIPT` or `CMD`, `FILES`, `EVIDENCE` (an ERE the run's output must match), `SURFACES` and `TESTS`. A kit's file of the
same name replaces the core's. `custom` and `none` are reserved: they are a repo's choice, not a file.

| key | default | |
|---|---|---|
| `E2E_FRAMEWORK` | empty | the e2e framework: a file's name, or in a repo's config `custom` or `none`. Empty: a repo must choose. The adapter may name a framework file, never `custom` or `none` (slot: e2e) |
| `E2E_FRAMEWORK_DIRS` | `@CORE@/lib/slots/e2e` | list: directories of framework files, read in order; a later file of the same name replaces an earlier one. A kit adds its own directory (slot: e2e) |

### Repo config keys

Read from the repo's config files (`REPO_CONFIG`), as `KEY=value` lines, parsed and never sourced. They are not adapter
keys: `kit-info` doesn't list them, and the adapter setting one is an unknown key.

| key | default | |
|---|---|---|
| `E2E_FRAMEWORK` | empty | see above; the repo's own choice (slot: e2e) |
| `E2E_CMD` | empty | the command `agent-verify e2e` runs for `custom`, or in place of a framework's own (slot: e2e) |
| `E2E_NONE_REASON` | empty | why the repo has no e2e; needed with `E2E_FRAMEWORK=none`, ignored otherwise (slot: e2e) |
| `E2E_EVIDENCE_REGEX` | empty | an ERE the e2e run's output must match, in place of the framework's `EVIDENCE` (slot: e2e) |
| `E2E_COMPOSE` | empty | the compose file or services the e2e run needs started first (slot: e2e) |
| `EXTRA_FAST_CMD` | empty | a command `fast` runs when no stack module applies (slot: stack) |
| `TEST_EVIDENCE_REGEX` | empty | an ERE that counts a test run's output as evidence; empty uses the module's own |

The four guard keys, `PROTECTED_TESTS`, `BASE_BRANCH`, `SPECS_DIR` and `LOCAL_DB_HOSTS`, are read by the driver and
its modules like any other key, but they never reach a step command (`EXTRA_FAST_CMD`, a module's plan steps) unless
agent-verify's own environment held them with a non-empty value (this is on by default). A kit hook reads them through
`cfg_get`, where an environment value wins, so an outer repo's config no longer changes what a hook decides on another
repo a step works in. This isn't a boundary:
- `VENDORED_PATHS` and `IDENTIFIER_PATTERNS` no longer reach a step either: a step's environment holds neither unless
  agent-verify's own environment did.
- A repo's own `EXTRA_FAST_CMD` that sets a guard key exits 2 naming the key (core-0-6-2 D-13, core-0-8-0 B-68). The
  guard reads the line raw, with quote marks, `$'`, `$"` and backslashes taken out, and with every expansion that
  directly follows a key name taken out as well (`${e}`, `$(:)`, a backquote, `$e`, `$1`, `$@`, `$'..'`, repeatedly),
  on the raw line too, where an expansion's end is found the way bash reads it: a quoted or escaped `}`, `)`, `(` or
  backquote inside it (`${e:+'}'}`, `$(: ')')`, `$(: \))`, `${e//x/\}}`), or a `${ }` inside a `$( )` and the reverse
  (`$(: ${x#)})`, `${e:+$(: })}`), doesn't end it. A `"` or `$"` right after a key or an expansion is dropped and what
  is inside is read next, so `PROTECTED_TESTS"$e=x"` and `PROTECTED_TESTS$"$(: ")")"=x` are read like the unquoted
  forms. An expansion right after a key whose end can't be found with confidence (unbalanced, or a `case` pattern's
  `)` inside `$( )`), or a double-quoted string after a key that starts with an expansion and has no end, refuses the
  line when an `=`, `++` or `--` appears anywhere after it. A line over 1024 bytes is refused before any of this is
  read, so a long step belongs in a script file. The scanners read at most 32 levels of nesting; deeper counts as no
  confident end. A key (not after a name character, `$` or `{`) followed directly by `${`, `$(`, `$name`, `$1`, `$@` and the
  like or a backquote, after any quote marks or backslashes (the key may be split by them), after `+`, after blanks on a
  line with arithmetic, or by `$'..'` or `$".."` with a confident end, is refused with no `=` needed. This adds four false
  refusals, accepted because the guard fails closed: `grep "PROTECTED_TESTS$x" f`, `printf '%s\n' PROTECTED_TESTS"$x-tail"=value`,
  `echo SPECS_DIR$1` and `grep -q '^BASE_BRANCH$' f && echo 'done'`. A fifth, only past the depth limit: after a key and
  more than 32 levels of nested expansion, a `{` anywhere on the line followed later by `,` or `..`, quoted or not, closed or
  not, refuses the line (`echo $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo {a,`); the line is also refused when a `++` or
  `--` follows, spelled with quote marks or backslashes inside it (`echo $SPECS_DIR` and 33 nested `${e:-`..`}`, then `; echo +"+"`). A step that needs one belongs in a script file.
  It also refuses, with no `=` needed (core-0-9-1), a key inside a brace group at any position or nesting, unless a blank
  outside quotes and expansions stands between the `{` and the key (`env {X,PROTECTED_TESTS}=x`); after a nested
  expansion, in quotes or not, or an unclosed quote, it no longer looks for that blank. It reads a key right after a positional parameter as if
  alone (`env $1PROTECTED_TESTS=x`), and on a line with arithmetic a key after `++` or `--` and expansions
  (`((++${e}PROTECTED_TESTS))`). A subscript (`${a[NAME $OP 5]}`, `a=([NAME $OP 5]=1)`), a substring offset or length
  (`${x: NAME $OP 1}`) and a declaration with the integer attribute (`declare +x -i y; y="NAME $OP 5"`) make a line
  arithmetic. A split key, then a `$'` or `$"` string with no confident end, then `=`, `++` or `--`, is refused. More
  false refusals, accepted for the same reason: a key in braces that sets nothing (`grep -E '{PROTECTED_TESTS,x}' f`,
  `jq '{a, SPECS_DIR}' f`); a key, a blank and an expansion, or `-- NAME`, on a line with a subscript, a glob like one, a
  substring such as `${x:0:3}`, or `]=` (`ls x[0-9]; echo PROTECTED_TESTS $e`, `ls x[0-9]; grep -- PROTECTED_TESTS f`,
  `a=([0]=1); echo PROTECTED_TESTS $e`); a split key's anchor with an `=` later (`grep -q '^BASE_'BRANCH'$' f || X=1`);
  and on a line with arithmetic, `++` or `--` before an expansion and later a key (`((n = 1)); echo --${e}PROTECTED_TESTS`).
  It also reads a key after `$name` and then quote marks or backslashes as if it stood alone
  (`((++$e"PROTECTED_TESTS"))`), a `$[ ]` holding a `[` or `]` as a nested expansion, the `<(` in `$<(`, a substring
  offset that starts with a quote mark or backslash (`${x:""-1}`), and, as one with the integer attribute, a
  declaration with an expansion, brace group or redirection among its option words (`declare $e -i y`) or touching the
  word itself (`declare$e -i y`, `declare>f -i y`), and, after `$name` and quote marks, a declaration
  (`$e"declare" -i y`) or `let` (`$e"let" "++${e}PROTECTED_TESTS"`). False refusals, accepted for the same reason: a
  `${ }` holding a colon that reads as a substring, in a default or a trim
  (`echo ${URL:-http://x}; echo PROTECTED_TESTS $e`, or with `grep -- PROTECTED_TESTS f`;
  `echo ${x##*:}; echo PROTECTED_TESTS $e`, `${x%%:*}`, `${x/:/-}`); a declaration word touching an expansion, brace
  group or redirection in plain text (`echo export$X; echo PROTECTED_TESTS $e`,
  `echo readonly>out; echo PROTECTED_TESTS $e`), or `let` after `$name` and quote marks there
  (`echo $e"let"; echo PROTECTED_TESTS $e`); a
  key after a closed group in the same word (`ls {a,b}/PROTECTED_TESTS`); an integer declaration, then a harmless key,
  a blank and an expansion (`declare -i n=1; echo PROTECTED_TESTS $e`); the same after
  `export $e; echo PROTECTED_TESTS $e`; on a line with arithmetic, a key after `$name` and quote marks
  (`((n = 1)); echo "$e"PROTECTED_TESTS $e`); and a group and a key after a nested expansion
  (`echo "$(dirname "$0")"; echo {a,b} PROTECTED_TESTS`, `echo $[a[0] + 1] {a,b} PROTECTED_TESTS`).
  The structure and the operators are also read with each backslash escape from the first `$'` on as a blank
  (`let ++$'\t'${e}PROTECTED_TESTS`). As one with the integer attribute, too: a declaration whose first non-option word
  isn't plain (letters, digits, `_-+./:@%,`, or a name before `=`), since a glob or tilde there may be `-i`. New false
  refusals, accepted: `printf $'\nPROTECTED_TESTS=x\n' >f`, `export "A=1"; echo PROTECTED_TESTS $e`,
  `export ~x; echo PROTECTED_TESTS $e`, `declare -p zz?; echo PROTECTED_TESTS $e`,
  `grep 'export ' f; echo PROTECTED_TESTS $e`.
  A second escape reading keeps a splitting backslash (`KEY\S`), and `let` and the declaration words are read on both.
  As one with the integer attribute, too: a declaration with a glob or expansion in a `name=` word and then an `-i`, or a
  word that may be it (`command declare zz=* -i y`). A quoted or escaped blank in such a word isn't read inside an eval
  string (`eval 'command declare zz=" "* -i y'`), nor after a quote nested in a quoted expansion (`"$(: '"')"`) or a
  `\'` in `$'..'`, on 0.9.0 too; after either quote, nor is a quoted `;`. The key's own `$` isn't an expansion
  before it (`-- "$SPECS_DIR"`).
  That refuses falsely `export A=* B=$x; echo PROTECTED_TESTS $e`, `export A="a b*" B=$x; echo PROTECTED_TESTS $e` and
  `printf $'\nlet\n'; echo PROTECTED_TESTS $e`. A quoted declaration word in plain text is read the same way, with the
  quoted or escaped blanks and separators in and after it left out, which refuses falsely
  `grep "export;" *.ts; echo PROTECTED_TESTS $e`, `grep "declare" "my dir"/*; echo PROTECTED_TESTS $e` and
  `echo $a"export" A=" "* -i; echo PROTECTED_TESTS $e`.
  A declaration word directly before a `,` or `}` counts as one with the integer attribute, since a brace group around
  it hides its `-i` (`{declare,-i} y`). False refusals, accepted: `cp {local,x} d; echo PROTECTED_TESTS $e`,
  `echo ${readonly}; echo PROTECTED_TESTS $e`.
  It refuses a key followed by:
  - an operator ending in `=`: `NAME=x` before the command, after `env` or a wrapper, after `&&` or `;`, with `export`,
    as an argument (`make test PROTECTED_TESTS=x`, and make's `:=`, `::=`, `:::=`, `?=` and `!=`), in a `${NAME:=x}`
    default or a compound assignment (`((PROTECTED_TESTS|=1))`), with the name split by quote marks, `$'...'`, `$"..."`
    or a backslash, or with an expansion between the name and the `=` (`env PROTECTED_TESTS${e}=x`);
  - blanks and then `=` or an assigning operator (`(( PROTECTED_TESTS = 1 ))`, `let "PROTECTED_TESTS += 1"`), never
    `==`, `!=`, `<=` or `>=`;
  - `++` or `--` directly after it, whatever follows (`((PROTECTED_TESTS++))`, `((PROTECTED_TESTS++1))`,
    `((PROTECTED_TESTS--1))`), or `++` or `--` before it (`((++PROTECTED_TESTS))`), or `++ NAME` across blanks anywhere;
    `NAME ++` (blanks, then not a name character or `-`) too; `-- NAME` with a blank between counts only on a line with
    `((`, `$[`, `[[`, `:(` or the word `let`, so `grep -- NAME f` and `grep NAME --count f` still run;
  - a brace group holding `,`, `..` or `=` (`export PROTECTED_TESTS{=x,}`, `env PROTECTED_TESTS{,}=x`);
  - a backslash, on the raw line (`$'PROTECTED_TESTS\075x'`).

  So the guard also refuses lines that only read a key: a key before a backslash (`grep 'PROTECTED_TESTS\s' f`); a key,
  an expansion and `=` in a plain argument (`grep "PROTECTED_TESTS${s}=x" f`); a spaced `NAME = x` or `NAME ++`
  argument, make's spaced form (`'PROTECTED_TESTS = x'`) included; `NAME++x`, `NAME--x` and `NAME{a,b}` as an
  argument; a key, an expansion the scan can't read, and an `=` later on the line. A step that takes such a word as an
  argument has to be written another way. Also refused with no assignment: a key spelled with quote marks or a
  backslash and then `${`, `$(` or a backquote (`X=1 grep PROTECTED_"TESTS"${e} f`) when the line holds an `=`
  anywhere, before the key too. Not read: a name built by an expansion; a name, operator or word spelled with an ANSI-C
  escape; a key set without `=` (`read`, `printf -v`, a nameref: `declare -n r=PROTECTED_TESTS; export r=x`).
  Bash drops the rest of a `$'..'` after a NUL escape (`\0`, `\x0`, `\u0`, `\c@` and the like), so one that follows a
  `$'`, not right before a `'`, refuses a line with a key, the harmless `printf $'a\0b'; echo PROTECTED_TESTS` too.
- A kit mode's script gets no guard key.

### Reviews

| key | default | |
|---|---|---|
| `REVIEW_UNIT` | `PR` | `PR` or `CR`: what the user opens in the morning |
| `MORNING_ACTIONS_TEMPLATE` | `@CORE@/templates/morning-actions.txt` | the commands the morning report suggests, per spec (and per repo in a workspace). **Text for the human; nothing ever runs it.** A repo with no remote gets the core's local review and merge instead, since there is nothing to push to |
| `REVIEW_PATHS` | `.agent/review/{branch}.md` | list: where the reviewer writes its verdict (first line `approve`, `fix-needed` or `spec-question`) |
| `EVIDENCE_PATHS` | `.agent/evidence/{branch}.md` | list: where the verifier writes evidence (first line `READY` or `NOT READY`); the first that exists wins |
| `EVIDENCE_DOCUMENTED` | none | the evidence path your docs name, when the verifier may write another; `--check` notes the difference |
| `HANDOFF_TEMPLATE` | none | a file (`@KIT@` and `@CORE@` expand) of the steps the `SKILL_SHIP` skill's hand-off gives the user, printed by `kit-status handoff <slug>` in place of the built-in push and browser steps. It uses the morning-actions syntax and variables below. **Text for the human; nothing ever runs it.** Empty: the built-in steps |

`{slug}` and `{branch}` (`<BRANCH_PREFIX><slug>`) are filled in. The morning-actions template (and `HANDOFF_TEMPLATE`'s) takes:

- `{{SHIP}}`, `{{BASE}}`, `{{SLUG}}`, `{{TITLE}}` (quotes, `$`, backticks and backslashes removed), `{{EVIDENCE}}`,
  `{{EVIDENCE_Q}}` (shell-quoted), `{{REPO}}` (the repo's path in a workspace, `.` otherwise), `{{REVIEW_UNIT}}`.
- A line starting `{{?EVIDENCE}}` stays only when there is an evidence file, `{{!EVIDENCE}}` only when there isn't.
- After those, a line starting `step: <title>` closes the current step and opens one (an empty title takes the
  default, `Send <ship> for review`), and a line starting `note: <text>` is prose for the current step (for the
  spec's section when no step has opened; in a workspace it is held and printed under the next step's header, so it
  never follows a closed block). Any other line is a command line of the current step, and a step with no command
  lines and no note is one the user does by hand: it gets the line "Do this by hand." A template with no `step:` line is one step with the default title.
  The prefixes aren't `{{...}}` so that `kit-info render` doesn't see an unknown key.
- A line starting `unit-step: <title>` opens a step like `step:` that repeats once per review unit `kit_review_units` printed, with
  `{{UNIT}}`, `{{UNIT_REPO}}`, `{{UNIT_BRANCH}}`, `{{UNIT_ONTO}}` and `{{UNIT_TITLE}}` filled from that unit. A line starting
  `spec-step: <title>` opens a step printed once per spec. In a workspace the order is the per-repo steps (each repo's `step:`
  blocks), then "Go back to the workspace root", then the spec pass: the `spec-step:` and `unit-step:` blocks, once per spec,
  never once per repo. With `kit_review_units` undefined or exiting 3, `unit-step:` blocks are dropped and `spec-step:` reads
  as `step:`; with no units left the report says so, and with units that couldn't be read it prints the steps without the unit
  steps and says that. The `UNIT*` values are shell-quoted on a command line, like notes, and cleaned on a `step:` or `note:` line.
- `{{NOTE_<KEY>}}` (`KEY` is `[A-Z][A-Z0-9_]{0,31}`) is the text of the note the lead recorded on the spec with
  `hawthorne spec <slug> note <KEY>`. A line starting `{{?NOTE_<KEY>}}` stays only when the note is set and `{{!NOTE_<KEY>}}`
  only when it isn't; a line naming a note the spec doesn't have is left out. On a command line the text is already
  `printf %q`-quoted, so don't quote it again in the template; on a `step:` or `note:` line quotes, `$`, backquotes and
  backslashes are removed, as for `{{TITLE}}`. `kit-info render` accepts these names and renders them as an unset note.

The `kit-status mark` lines that follow are the core's.

### Results

A review or a verify run can leave a result as one JSON document, `agent-kit-result/1`, described by
`lib/result/schema.json` (JSON Schema 2020-12). Fields:

- `schema` (the constant `agent-kit-result/1`), `kind` (`review` or `verify`), `verdict`, `summary` (non-empty, one
  line) and `findings` (an array, possibly empty) are required. `subject` is optional: `slug`, `branch`, `base`, `mode`
  and `repo`, all strings.
- `verdict` is `approve`, `fix-needed` or `spec-question` for a review, and `pass` or `fail` for a verify.
- A finding has `status` (`confirmed`, `dropped` or `advisory`), `title` and `source`, and optionally `file`, `line` (an
  integer of 1 or more), `evidence`, `fix`, `severity` (`high`, `medium`, `low`; required when confirmed) and `why`
  (required when dropped). An `advisory` needs only `status`, `title` and `source`.
- `steps` is required on a verify and refused on a review. A step has `label`, `kind`, `status` (`ok`, `fail`,
  `skipped`) and an optional `log`, a path relative to the repo root.
- `second_opinion` is required on a review and refused on a verify: `name`, `status` (`run`, `not-run`, `none`) and
  `detail`, which is required unless the status is `run`.
- No other field is allowed at any level.

A verify run leaves its result at `.agent/logs/<mode>-result.json` (`verdict` `pass` or `fail`, `summary` the printed
`VERIFY <mode>:` line, `steps` in order, each `log` relative to the directory holding `.agent/logs`). It is written by
runs that end in `VERIFY <mode>: PASS…` or `FAIL…`, and removed before the first step, so a stale file never outlives
a run that didn't finish. Kit modes, `diff` and `paths` write none. If it can't be written, one
`agent-verify: could not write <file>` line goes to stderr and the exit status is unchanged.

Two `kit-info` commands:

- `kit-info result-schema` prints the schema file as it is. Exit 0.
- `kit-info result-check <file>` checks a document against it. Exit 0 and no output when it's valid; exit 1 and one
  `<path>: <reason>` line per problem (jq-style paths, `.` for the document itself, sorted); exit 2 for a missing,
  unreadable or non-JSON file, a directory, a usage error, or a schema that uses a keyword the checker doesn't
  implement (`result-check: the schema uses <keyword>, which the checker doesn't implement`).

The reviewer writes the review file as before, then its JSON twin beside it (the review file's path with `.json` in
place of its extension) and runs `result-check` on it until it passes. Nothing reads the results in 0.8.0: the
markdown stays the source for `kit-status --check` and `kit-metrics`.

### Pipeline templates

| key | default | |
|---|---|---|
| `TEST_STACK_HINTS` | empty | the test frameworks and property tools the test-writer's brief names; a kit sets its own wording |
| `WORKTREE_DEPS_NOTE` | empty | a note in the implementer's brief about dependencies in a worktree |
| `REVIEW_CHECKS` | `authorization gaps (client and server side)`, `data loss in migrations`, `injection`, `secrets in output or logs`, `cross-package breakage`, `races`, `tests that assert implementation details` | list the kit adds to: what the reviewer checks for |
| `SECOND_OPINION_NAME` | `Codex` | what the reviewer, /decide and /formal-model call the second opinion, as in `<name> second opinion: NOT RUN (<error>)`. `kit-info health` FAILs it empty while either command below is set |
| `SECOND_OPINION_CMD` | `codex review --base <base>` | the reviewer's second opinion on committed work, run as the whole command. The agent fills in `<base>` (the base branch) and `<repo>` (the repo's path; in a multi-repo workspace it runs once per changed repo). Empty: the kit has no second opinion, and the reviewer writes `Second opinion: NONE (not configured)`. Adapter-only. The kit's settings must allow the command, and list it in `sandbox.excludedCommands` when it needs a login the sandbox hides (the web kit does both for `codex review *` and `codex exec *`). In a multi-repo workspace, set a command that names `<repo>`, such as `codex -C <repo> review --base <base>` (`-C` is Codex's top-level `--cd`); the allow rule and the `sandbox.excludedCommands` entry then become `codex -C * review *`, never `codex -C *`. In a Hawthorne run, a command that starts another Claude session is refused, and the dry run shows it as REFUSED. Keep the value one bare command: a redirect, pipe or prefix in it takes it out of a `sandbox.excludedCommands` pattern like `codex review *`. `kit-info health` FAILs any other `<placeholder>` |
| `SECOND_OPINION_ASK_CMD` | `codex exec --skip-git-repo-check "<prompt>"` | a second opinion that takes a prompt: the reviewer's REVIEW.md run and uncommitted changes, /decide's close calls and /formal-model's invariant audit. Placeholders `<prompt>` (required), `<base>` and `<repo>`; settings as for `SECOND_OPINION_CMD`. `--skip-git-repo-check` (0.9.0) lets it run at a multi-repo workspace's root, which isn't a git repo. Keep the value one bare command: a redirect, pipe or prefix in it takes it out of a `sandbox.excludedCommands` pattern like `codex exec *`. Empty: none of the three asks for one |
| `TASK_SIZE_NOTE` | `~200 changed lines per task` | the task-size rule, one phrase: the planner's `- <note>.` line and WORKFLOW-RULES' "Small tasks (<note>)". A kit with a stricter rule states it here (for example `~150 changed lines of code and ~150 of tests per task`). `kit-info health` FAILs it empty, or holding `{{` or a backtick |
| `ONBOARD_STEPS_FILE` | empty | a file of onboarding steps the onboard template includes (`{{?…}}` lines) |
| `TOOLS_CHECK_CMD` | empty | the command the onboard template runs to check the kit's tools (`{{?…}}` and `{{!…}}` lines) |
| `AGENT_ISOLATION` | `worktree` | where the test-writer and implementer run: `worktree` (each task in its own git worktree), `none` (in place, in the main checkout of each repo, one task at a time) or `caller` (the skills run `kit-info isolation <dir>` before each spawn, which asks `kit_isolation`) |
| `SPECS_TRACKED` | `yes` | `no`: specs are personal. The `SKILL_SHIP` skill reads them from the main checkout's `SPECS_DIR`, never commits them, and `kit-info specs-ignored` checks that git ignores them |
| `USER_LABEL` | `user` | the name `kit-status decision answer` writes for the person who answered, as `**Answer (<label>):**`. Letters, digits, `.`, `_` and `-`, starting with a letter, at most 32 characters; `kit-info health` FAILs otherwise |
| `CHECK_WORKSPACE_REPOS` | `off` | `on`: in a multi-repo workspace, `kit-status --check` also runs its git checks (task commits, branches, merges) in each repo. `off` or `on`; `kit-info health` FAILs anything else |

The label is written into the spec's tracked `decisions.md`, so it goes into git history and onto any shared branch:
use a name you are happy to publish. An invalid `USER_LABEL` makes the writer fall back to `user`; `kit-info get
USER_LABEL` still returns the raw value.

These are read at render time, by `kit-info render`, and by no hook. `kit-info isolation [<dir>]` also reads
`AGENT_ISOLATION`, and `hawthorne preflight` and `hawthorne init` read `SPECS_TRACKED`. `kit-info specs-ignored [<dir>]`
checks whatever `SPECS_TRACKED` says: on exit 1 it prints each repo that would see `SPECS_DIR`, a tab, and a line
that repo's `.git/info/exclude` needs, one output line per exclude line (append every line), relative to the repo
(`/docs/specs/`, and `/docs/specs` with no slash for each symlink on the way, which git never matches to a
directory pattern, so a link into `/private/specs/` prints both).

The templates test these through derived names, which `kit-info render` knows and which aren't adapter keys (an
adapter line setting one is an unknown key): `AGENT_IN_WORKTREE` (set when `AGENT_ISOLATION=worktree`),
`AGENT_IN_PLACE` (`none`), `AGENT_BY_PLACE` (`caller`), `SPECS_UNTRACKED` (`SPECS_TRACKED=no`) and `NOTES_IN_AGENTS`
(`PROJECT_NOTES_FILE=AGENTS.md`). Each is `yes` or empty, for `{{?…}}` and `{{!…}}` lines.

### A run's overlay

| key | default | |
|---|---|---|
| `OVERLAY_ALLOW_CANDIDATES` | none | list: `rule body\|example command\|why`, rules a run may need, offered to the dry run |
| `OVERLAY_FORBIDDEN` | none | list: `label\|cmd:<words>` or `label\|re:<ERE>`. Added to the core's list |
| `OVERLAY_FORBIDDEN_SUMMARY` | none | prose for `/hawthorne prep`: what the kit forbids beyond the core, ending `, ` |
| `OVERLAY_STAR_PREFIXES` | none | list: command prefixes (`git`, `npm test`). A rule outside the core's may end in ` *` only after one of them; empty means any |
| `OVERLAY_RULE_REFUSE` | none | list: an ERE a line. A rule outside the core's that matches one is refused at the dry run, `--add` and the lint. A bad ERE refuses every such rule, and health FAILs |
| `OVERLAY_ASK_RULES` | `allow` | `allow` or `refuse`. `refuse` parks a command the user's ask rules cover, in the dry run, `--add`, the lint and the run's gate. Anything else is read as `refuse`, and health FAILs |
| `PROTECTED_PATHS` | none | list: globs, relative to the root, that a run may never write, by command or by edit |
| `WEAKENED_ENV` | none | list: `VAR\|what it switches off`. A run won't start with it set, and the supervisor unsets it |
| `WEAKENED_FILES` | none | list: `path\|what it unlocks`. A run won't start while it exists |
| `GUARD_HOOK` | none | list: the kit's own PreToolUse Bash guards, one a line. Every overlay rule must pass every one |
| `SANDBOX_PROBE_CMD` | none | a sandbox-excluded command whose result shows where it ran. When the overlay excludes it, `start` runs it once under the overlay in a short headless session and refuses if it ran sandboxed |
| `RUN_FOLD_FIXUPS` | `off` | `off` or `on` (health FAILs anything else). `on` lets the lead fold the night's own `fixup!` commits with `hawthorne fold` (below), adds `Bash(hawthorne fold *)` to the overlay and the fold lines to the hawthorne skill |

**The core's forbidden list always applies, and a kit can only add to it.** No adapter key removes or narrows a core
pattern. The core forbids, in command position: pushing, pulling, git config/remote/raw refs, skipping hooks,
amending, rewriting history (raw `git rebase`, in any repo and on any branch, for every kit: use `hawthorne fold`),
opening or changing a PR or CR (`gh`, `glab`, `hub`), deploy CLIs, publishing, package scripts that
deploy or publish, nested `claude`, `--dangerously-*` and `dangerouslyDisableSandbox`, the user's own `hawthorne`
and `kit-status mark` commands, answering a decision as the user, and writing the run's controls
(`.agent/hawthorne/`, `.claude/settings*`) or any `PROTECTED_PATHS`. Merging into the base branch is refused by
`hw_touches_base`. `kit-info forbidden` prints the whole list.

`cmd:<words>` matches those words as a command: at the start, after a separator, or after a wrapper such as `env`,
`xargs` or `bash -c '`. A message that only mentions them (`git commit -m "before cr"`) doesn't match. The words are an
ERE in which a space matches any run of spaces, so `cmd:tool (sync|push)` covers both. `re:<ERE>` matches anywhere in
the command. An entry whose ERE doesn't compile fails closed: until it's fixed, a run refuses every command, and
`kit-info health` and `kit-info forbidden` say which entry it is. The edit guard checks `PROTECTED_PATHS` as globs
against each edited file's path, relative to its repo (and, in a workspace, to the workspace root).

**`hawthorne fold <slug> [--repo <r>]`** (opt-in: `RUN_FOLD_FIXUPS=on`; with `off` it refuses with exit 2 and changes
nothing) is the lead's, run from the main checkout after the last review fix round. It folds the night's own `fixup!
<subject>` commits into the commits they fix, in place only: a range that holds a merge is refused, so a worktree-mode
ship branch never folds. Every `hawthorne task <slug> <id> start` records where the spec's ship branch started in each
repo, whatever the key says, and the range is `<recorded start>..<ship branch>`. In each repo, in this order, the fold
refuses (exit 3, the reason recorded, nothing changed) when:
1. the ship branch doesn't exist in the repo (in a workspace, that repo is skipped);
2. the run has no recorded start for the ship branch in that repo;
3. the recorded start isn't an ancestor of the ship branch;
4. (not a refusal) no subject in the range starts with `fixup!`: it prints "nothing to fold", exits 0 for that repo
   and records nothing;
5. the ship branch isn't checked out in that repo's main checkout (a detached HEAD is refused), or it is the base;
6. the tree isn't clean (sandbox masks aside), or a rebase, merge, cherry-pick, revert, sequencer or bisect is in
   progress;
7. the range holds a merge commit (`git rev-list --merges`);
8. any other ref (every ref but the ship branch: other branches, remotes, tags, the stash, notes) or any other
   worktree's HEAD holds a commit of the range;
9. a subject starts with `squash!` or `amend!`, or with `fixup!` and no space after it, or a `fixup! <s>` doesn't
   have exactly one commit in the range, older than it, whose subject is exactly `<s>` and isn't itself a fixup.

The fold is `GIT_SEQUENCE_EDITOR=: GIT_EDITOR=: git rebase -i --autosquash --no-update-refs <start>` (git 2.38 or
later), never with `--exec`, `--rebase-merges` or anything that skips hooks. After it, the ship branch's tree must be
byte-identical to the tree before it and no `fixup!` may remain in the range; otherwise, and when the rebase stops, the
fold aborts, resets the branch to the pre-fold sha, checks it is back, and exits 3 with the fixups kept. A reset that
doesn't hold halts the run. In a workspace each repo folds on its own, or only `--repo <r>`. Each fold is recorded in
the run file (the repo, the branch, the start, the before and after shas, how many fixups, the time), and so is each
refusal with its reason. The morning report shows both, with a step that undoes a fold before you push:
`git -C <repo> branch -f <ship> <before>` (switch that checkout to the base first if git says the branch is checked
out).

### Kit hooks

| key | default | |
|---|---|---|
| `GUARD_PROD_RULES` | none | list: `label\|cmd:<words>` or `label\|re:<ERE>`. Production commands the guard refuses, added to the built-in list (slot: prod-guards) |
| `GUARD_DESTRUCTIVE_DB` | none | list: `label\|cmd:<words>` or `label\|re:<ERE>`. Destructive database commands, added to the built-in list (slot: prod-guards) |
| `GUARD_LOCAL_DB_HOSTS` | none | list: database hosts that count as local, added to the built-in list (slot: prod-guards) |
| `GUARD_SNAPSHOT_RULES` | none | list: `label\|cmd:<words>` or `label\|re:<ERE>`. Commands that rewrite snapshots, added to the built-in list (slot: prod-guards) |
| `PROTECTED_TEST_GLOBS` | none | list: globs of test files the guard protects, added to the built-in list (slot: prod-guards) |

**The built-in lists always apply, and a kit can only add to them.** Each key defaults to empty, a kit's lines come
after the built-in ones, and no key removes, narrows or switches off a built-in rule or a hook.

**Policy files.** Besides the keys, a kit or a user can add lines to `deny-commands` and `allow-commands`, one
rule per line. Each non-blank line that doesn't start with `#` is one extended regular expression (ERE), with no
label or prefix; trailing whitespace is dropped, and blank lines and `#` comment lines are skipped. They're read from
the config directory of `ENABLE_MARKER` and from `.agent/` in the repo, its main checkout and the workspace root, and
from `~/.config/<KIT_NAME>/`. A line that isn't a valid ERE refuses every command; it is never skipped.

**Approved config.** A kit that approves a repo's config and policy files defines `kit_config_file` in `adapter.sh`
(below). Before the core reads a repo config file (each `REPO_CONFIG` file it finds) or a policy file, it calls
`kit_config_file <absolute path> <config|deny|allow>` once per path and role in a process, and reads what the exit
says. An unapproved config file (exit 2) makes agent-verify refuse: it prints the function's first line and exits 1
before any step, writing no stamp, while the hooks, kit-status, Hawthorne, Moab and kit-info read nothing from it.
A deny file is always read live, and on exit 0 its approved copy too, so the lines that apply are their union:
adding a deny line applies at once, and removing one waits for approval. With the function undefined, every file
is read as it is. A kit whose `kit_config_file` can answer 2 for a file must offer a way to approve that file. A kit
that approves only some of its `REPO_CONFIG` files sets `REPO_CONFIG_EDIT` to one it approves, so the hints name a file
the user can approve.

| exit | `config` | `allow` | `deny` |
|---|---|---|---|
| 0, printing the absolute path of a readable regular file | the printed copy | the printed copy | the live file and the printed copy |
| 1 | nothing | nothing | the live file |
| 2 | nothing; agent-verify refuses | nothing | the live file |
| 3 | the live file | the live file | the live file |
| other, a crash, or 0 without a readable path | refuse | refuse | refuse |

To refuse is fail-closed: a hook blocks the tool call naming `kit-info health`, the bash guard refuses every command,
agent-verify, kit-status, Hawthorne and Moab exit nonzero naming the file and the function, and `kit-info health`
FAILs naming the file.

**The stamp.** There are two stamps. The Stop gate compares the checkout's fingerprint with a stamp: one line of 64
lowercase hex characters. Anything else counts as no stamp.
- `VERIFY_STAMP` is the in-checkout stamp: a file in the repo, written by `kit_stamp_write` after verify passes. With
  `VERIFY_STAMP` empty, the gate is off. An agent that can write files can forge this one.
- `VERIFY_STAMP_TRUSTED` (empty: off) names a directory outside every repo. The `record-verify` hook
  (`hooks/kit-record-verify.sh`) writes the trusted stamp there, and only after a bare verify command passed: the
  verify command alone, as typed, with no `&&`, `;`, pipe, redirect or substitution around it. With the key set, the
  gate reads only the trusted stamp and ignores the one in the checkout. A renamed copy of the hook, or a script that
  writes the file, forges it as well: the boundary is the sandbox, which keeps an agent's shell and file tools out of
  that directory, not the hook.
  With the key set, verify also prints `fingerprint: <hex>` (the stamp it just wrote) on the line just before its
  summary, and the hook records only when that line, the tree's fingerprint and the in-checkout stamp all agree, so a
  tree swapped after verify's fingerprint is not recorded (the printed value is the one verify computed, not a re-read
  of the stamp file). One window stays open: a swap before verify's fingerprint is taken is recorded as that run's pass.
  Output with the key unset is unchanged.
  With the key set, the bash guard also refuses a command over 131072 bytes, or with any line over 16384, before
  any pattern runs, and says it is too long. The cap keeps the guard well inside Claude Code's 600 s default timeout
  (per its hooks docs). Since 0.6.2 a guard that times out blocks the call, because the installer registers both guards
  with `onFailure: "block"` (Claude Code v2.1.295 or later; reinstall the kit to get it). It counts bytes (`LC_ALL=C`,
  since 0.6.2), so multibyte text can't hide under the limit, and its messages say bytes. It bounds the length of what
  the patterns read, not the number of lines or `cd` commands (see "Known gaps"). It doesn't make the patterns a
  parser. With the key empty the cap does not apply.
- Known gaps (0.4.1, trimmed in 0.6.2). The guard's rule against running the record hook by hand is a pattern on one
  command line, not a parser. 0.6.2 closed the 16 wrapper spellings, a `$(` or `case` arm split over lines, an empty
  expansion before the hook, the run guard's `HW_C` wrappers before a push, `mv`, `rmdir`, `find -delete` and `rsync
  --delete` under the ancestor rule, and the character count of the length cap. What is still open: a wrapper outside
  the list the pattern knows is not seen, and prose is read as the pattern reads it (a line with `case ... in` before a
  `)`, or `case` inside a word such as `showcase`, is refused only when the hook path follows the `)`). The pattern's
  `.*` makes a long line cost more, and the cap counts bytes of length, not the number of lines or `cd` commands; the
  number of a kit's deny lines is not bounded either. None of this is a boundary: the sandbox is.

**`GUARD_HOOK`** (above, under the overlay keys) lists the kit's own PreToolUse Bash guards; they are separate from
the kit hooks here, which the core ships.

### Notifier

| key | default | |
|---|---|---|
| `NOTIFY_CMD` | none | reads one JSON line, `{"message": …}`, on stdin. The core sends counts and a state, never a repo name or task text. `$HAWTHORNE_NOTIFY` overrides it |
| `NOTIFY_ACTIONS` | none | any value, e.g. `on`, installs the core's `Notification` hook, which pushes the same notifier when Claude needs the user to act. Empty: nothing is installed, sent or logged |

The notifier reads one compact JSON line on stdin, always this shape:

```
{"message":"hawthorne: <d>/<t> tasks done, <p> parked, <state>","cwd":"/hawthorne"}
```

`<d>`, `<t>` and `<p>` are counts. `<state>` is `running`, or `stopped: <reason>` with one of the 12 stop reasons:
`stopped`, `budget`, `all-done`, `all-parked`, `same-failure`, `lead-stalled`, `spend-cap`, `usage-limit`,
`verify-broken`, `context`, `usage` and `other`. Anything else in a stop file reads as `other`.

A notifier exits 0 only when it delivered the message, and non-zero when nothing was delivered. The core never reads
the notifier's output (stdout and stderr go to `/dev/null`), so the exit code is all it learns. It waits 20 s, then
gives up. Each heartbeat leaves one run note saying it was sent or why it wasn't, the morning report counts the ones
that weren't, and `kit-info health` prints one `notifier` line without sending anything. `kit-info notify-test` sends that line with zero counts, `hawthorne: 0/0 tasks done, 0 parked, running`, through the same lookup and timeout, and prints `sent (exit 0)` or `not sent: <why>` (exit 0 only when sent).

With `NOTIFY_ACTIONS` set, the notifier also gets an action line, one compact JSON line with four fields:

```
{"message":"Approval needed [<tag>]","cwd":"/<tag>","kind":"approval","priority":"high"}
```

`kind` is `approval`, `input`, `signin` or `halftime`. `priority` is `high` for the first three and `min` for
`halftime`. `<tag>` is the first line of `.agent/notify-tag` in the main checkout when it is 1 to 12 characters of
`a-z`, `0-9` and `-`, else a plain word picked from a fixed list by the main checkout's path. The four texts are fixed:
`Approval needed [<tag>]`, `Input needed [<tag>]`, `Sign-in needed [<tag>]` and
`Hawthorne halftime [<tag>]: <done>/<total> done, <parked> parked`. Nothing from the event, the repo or a spec reaches
the notifier. The hook maps `permission_prompt` to `approval`, `elicitation_dialog` and `agent_needs_input` to `input`,
and `auth_storage_failure` to `signin`; any other notification sends nothing. The same kind is sent at most once in
30 minutes; each call that reaches the send decision adds a line to `.agent/notify/log` in the main checkout
(`<UTC time>`, tab, `<kind>`, tab, `sent`, `dropped` or `failed`). The hook never blocks and always exits 0.

### Health

| key | default | |
|---|---|---|
| `REQUIRED_TOOLS` | `git jq claude` | the kit adds to these; health checks each is on PATH |
| `MIN_DISK_MB` | `1024` | health fails below this much free disk |

### Install, tools and enable

`tools/kit-install.sh` installs a kit into the user's home, `kit-info tools` probes the tools it needs, and
`tools/kit-enable.sh` turns it on in a repo or workspace. None of these keys is read by a hook. `@KIT@` is the
directory holding `kit/`, and a `~/` stays in the value until the installer expands it. An agent, skill or header file
the user has edited is kept, not overwritten: the installer writes the version it would have installed, and a `diff -u`
of the kept file against it, under `~/.config/<KIT_NAME>/pending/` (the path under `$HOME`, `.diff` added), and
replaces that directory whole on every install.

| key | default | |
|---|---|---|
| `INSTALL_HOME` | `~/.local/share/{{KIT_NAME}}` | where the installer puts the kit (its `core/` and `kit/`); an earlier install of the same kit there is replaced. It must be the kit's own directory under `$HOME`, never `$HOME`, a shared directory such as `~/.claude` or `~/.local/share`, or an ancestor of one |
| `INSTALL_BIN` | `~/.local/bin` | where the installer links the core's commands and the kit's own; `kit-info tools --install` puts it first on PATH for its probes |
| `INSTALL_LINKS` | empty | list: `name\|path`, a command to link into `INSTALL_BIN` and the executable file it runs, relative to the kit directory |
| `INSTALL_RULES` | empty | list: the kit's rules files (paths under `@KIT@`), read between the core's `WORKFLOW-RULES.md` and `CORE-RULES.md` in the shared-rules block |
| `INSTALL_SETTINGS` | empty | a JSON file: the kit's settings layer, over the core's `templates/settings.json`. Its lists add to the core's; it can't carry `hooks` or set `sandbox.enabled: false` |
| `INSTALL_SETTINGS_REMOVE` | empty | list: `dotted.path\|entry`, an entry the installer removes from that list in the user's settings, such as a command the kit no longer excludes from the sandbox |
| `INSTALL_CLAUDE_DIR` | empty | a directory whose `agents/*.md` and `skills/*/` are installed as they are, after the core's rendered ones. Two sources for one destination stop the install |
| `INSTALL_HOOKS` | empty | a hooks file of the kit's own, registered after the core's `hooks/kit-hooks.json` (below) |
| `INSTALL_CODEX_RULES` | `~/.codex/AGENTS.md` | the Codex rules file the installer writes its block into. Set it empty (`INSTALL_CODEX_RULES=`) to leave Codex alone |
| `INSTALL_EXTRA_RULES` | empty | list: `<target>\|<header>`, another tool's rules file the installer writes the shared rules into (the Codex block's body, even when `INSTALL_CODEX_RULES` is empty). `<target>` is an absolute or `~/` path strictly under `$HOME`. With no header, the kit's marked block goes into the target in step 7, the user's own text around it kept. With a header (`@KIT@/…`, a readable file in the kit), the whole file is the header's bytes, one blank line, then the body, placed through the manifest: an edited copy is kept, with a pending copy and diff, and one dropped from the list is never deleted but listed under Kept until removed. A malformed item, or a target the installer writes anyway (`CLAUDE.md`, `settings.json`, the Codex file, `INSTALL_HOME`, `INSTALL_BIN`, `~/.config/<KIT_NAME>/`, `~/.claude/agents/`, `~/.claude/skills/`, another item), refuses the install before any write |
| `CHECK_TOOLS` | `git required`, `jq required`, `claude required`, `bwrap required needed for Claude Code's sandbox (Linux only; skipped elsewhere)`, `gitleaks required secret scanning: agent-verify and the pre-commit hook`, `semgrep optional agent-verify's code scanner` | list the kit adds to: `<name> <required\|optional> [note]`, whitespace-separated. `kit-info tools` probes each by running it; a later item for a name replaces an earlier one |
| `ENABLE_FILES` | `@CORE@/templates/repo/AGENTS.md AGENTS.md`, `@CORE@/templates/repo/CLAUDE.md CLAUDE.md` | list the kit adds to: `<template> <destination>`, the destination relative to the repo (or workspace) root. A kit's item for the same destination replaces the core's |
| `ENABLE_EXCLUDES` | `.agent/`, `/.claude/worktrees/` | list the kit adds to: lines `kit-enable` adds to each repo's `info/exclude`, under a `# <KIT_NAME>` comment |
| `ENABLE_CORE_FILES` | `on` | `on` or `off` (health FAILs anything else). `off`: `kit-enable` skips the core's own `ENABLE_FILES` items (its `templates/repo/AGENTS.md` and `CLAUDE.md`) and the note on CLAUDE.md importing AGENTS.md. A kit's items are written as before; one of them must write `ENABLE_MARKER`, or it must exist |
| `ENABLE_PRECOMMIT` | `hookspath` | `hookspath` or `gitdir` (health FAILs anything else). `hookspath`: `.githooks/pre-commit` in each repo's worktree and `core.hooksPath` in its config, as 0.5.0. `gitdir`: the hook goes in the repo's git directory and nothing in the worktree or the git config changes (below) |
| `PROJECT_NOTES_FILE` | `AGENTS.md` | the file /onboard writes project facts into, relative to the root. Health FAILs an empty value, an absolute path or one with a `..` segment |

**`ENABLE_PRECOMMIT=gitdir`.** Two names: G is the `hooks/` directory of the repo's common git directory, which
linked worktrees share, and E is the hook git actually runs (`core.hooksPath`'s `pre-commit` when that is set, else
`G/pre-commit`). `kit-enable` writes only into G. That hook isn't versioned or shared: it lives in this clone only, and
a teammate's clone doesn't get it. With no `core.hooksPath` and nothing at `G/pre-commit`, the core's hook is written
as `G/pre-commit`, so it is E. Otherwise E is left exactly as it was, the core's hook is written beside it as
`G/<KIT_NAME>-pre-commit`, and `kit-enable` prints a step: add this line, before any `exit`, to E (when a hooks path
has no `pre-commit` yet, create E first with `#!/bin/sh` and mode 755):

```text
"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
```

When the hooks path comes from the global or system git config (`git config --show-scope` says which), E is shared with
repos that don't have the kit, whose `G/<KIT_NAME>-pre-commit` doesn't exist. The step's line is then this guarded one,
printed once per hooks path, which runs the companion only when it exists:

```text
f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1
```

`kit-enable` and `kit-info health` accept the guarded line only for those two scopes; a local hooks path gets the
first line. `kit-info health` FAILs (as `pre-commit`) for each repo until E is the core's hook or runs that line, and
also when E runs it but `G/<KIT_NAME>-pre-commit` is missing, not executable (with a `chmod` step) or not the current
core's hook. `kit-enable` never chmods it. A different
`G/<KIT_NAME>-pre-commit` already there makes `kit-enable` refuse before it writes anything. A second run, with E the
core's hook or holding the line, changes nothing and prints no step. After a core sync that changes the hook,
`kit-enable` leaves the old copy as it is: delete `G/pre-commit` (or `G/<KIT_NAME>-pre-commit`) and run `kit-enable`
again to refresh it.

To move a repo from `hookspath` to `gitdir` by hand: unset `core.hooksPath` in its local config, delete
`.githooks/pre-commit` (and `.githooks/` if it's empty), then run `kit-enable` again with `gitdir`. `kit-enable` never
deletes `.githooks/` or unsets the config itself.

**The hooks file.** The installer registers the core's `hooks/kit-hooks.json`, then the kit's `INSTALL_HOOKS` file.
Both are schema 1: `{"schema": 1, "hooks": [{"id", "event", "matcher", "script", "timeout", "needs"}]}`. In the core's
file `script` is relative to the core; in the kit's it is relative to the kit directory (the one holding `kit/`), and
must name an executable file there. `matcher` and `timeout` may be null; a timeout is a positive whole number of
seconds. `needs` lists adapter keys that must be set, and an entry whose keys aren't is skipped and reported (the core's
`record-verify` entry, `hooks/kit-record-verify.sh`, needs `VERIFY_STAMP`). The
events a hook may use are `PreToolUse`, `PostToolUse`, `Stop`, `SubagentStop`, `UserPromptSubmit`, `Notification`,
`SessionStart`, `SessionEnd` and `PreCompact`; `PermissionRequest` is refused. Another schema, a missing or
non-executable script, an unknown event or a bad timeout stops the install. Each entry becomes one group in
`~/.claude/settings.json`, with an absolute command path into `INSTALL_HOME`.

**Functions** (in `adapter.sh`, run with `ka_call` in a child bash; see below):

| function | |
|---|---|
| `kit_probe_tool <name>` | probes one `CHECK_TOOLS` tool: exit 0 means it works; exit 1 means it doesn't, and the one line printed says why; exit 3 means it isn't the kit's tool, so the core probes it; exit 4 means not applicable here (the line printed says why): shown as `-`, never a failure; on exit 0 the first non-empty line printed is the version, shown at the end of the `ok` row |
| `kit_install_tool <name>` | installs one tool for `kit-info tools --install`: exit 0 installed, 1 failed; exit 3 means it isn't the kit's tool, so the core's installer (if it has one) runs |
| `kit_project_name` | prints the project's name, which `kit-enable` puts for `__PROJECT__` in its templates. Undefined: the root directory's name |

`kit-info tools` asks the kit's function first for each tool, and uses the core's own probe, installer or hint only when
the function isn't defined or exits 3. For a missing tool's fix line it asks `kit_tool_hint <tool>` (listed under
adapter.sh below), the same lookup `agent-verify` uses.

## adapter.sh

Optional. The core runs a function from it as `bash -c 'source adapter.sh; <function> <args>'`, in the repo or
workspace root, with `KIT_DIR`, `CORE_HOME` and `KIT_ROOT` set. Because it's a child process, nothing in it can
replace a core function or change the core's state. A function the file doesn't define is reported as not defined;
the core never guesses its answer.

Known limits of the load check. The checks are tighter than 0.3.2 in the cases the tests cover (a failed load that
0.3.2 let through now refuses), and not tighter everywhere: some paths below give 0.3.2's answer. They are not
airtight.
- The `KA__*` names (`KA__LISTED`, `KA__LOADED`, `KA__OK`) belong to the core; a kit must not use them. The probe and
  the call child clear a `KA__OK` they inherited, and a kit that writes `KA__OK` (at load time, plainly, readonly or
  with `declare -g`, or only in the call) or declares it readonly with no value gets 99 instead of its function's
  answer. That holds when the kit also keeps a pass-through `builtin()` alive past the source (`readonly -f`, its own
  `unset()`, a disabled `unset`) or exits 0 from its own EXIT trap: the call child reports the reserved name on fd 3
  with a fatal expansion error, which no function or EXIT trap can rewrite, and the parent shell returns the 99.
- The probe's `KA__LISTED` and `KA__LOADED` marker lines can be forged by a kit's own EXIT trap, or by a pass-through
  `builtin` kept alive with `readonly -f`, an alias or an `unset()` function. Without `KA__OK` written at load time, a
  forged line gives 0.3.2's answer (a helper-defined function can read as undefined).
- A clean kit whose own EXIT trap prints the line `KA__LOADED reserved` gets 99 (a refusal, not a looser answer).
- Not closable by a probe that runs in the kit's shell: the probe reaches the real builtins only through `builtin`,
  `unset`, `enable` and `declare`, so a kit that disables or replaces them decides what the probe lists. A kit that
  disables one of them gets 99 for a function the failed load defines. A kit that defines a `builtin()` that drops
  `declare` and also disables `unset` gets 127 (not 99), and its functions read as undefined.
- A failed load that also disables `echo` refuses (99), even for a kit that defines no 0.4.0 function.
- A divergence between the probe and the call that a kit's trap or a disabled `exit` swallows gives the same answer as
  0.3.2: a helper that fails only in the call returns that exit code. A helper that writes `KA__OK` and then ends the
  call's shell with a non-zero status while adapter.sh sources (an exit or a `set -u` trip: core-config-trust's D2 and
  D4) gets 99 (decision D-6 of core-0-6-2): the call child's EXIT trap writes the fd 3 line then, so a `builtin()` or a
  disabled `exit` can't turn it back. So does one that exits 0 there (D5 and S3, decision D-12 of core-0-6-2), which
  answered 0 with no output before, whatever value it wrote (an empty one, or an array with an element). An empty
  array, or a nameref to an unset name, counts as nothing written: behind a kit's `builtin()` it answers 0, as a
  helper that writes nothing does. Still open: one that replaces the EXIT trap first decides its exit; and
  one that also closes the copy of fd 3 bash keeps while adapter.sh sources, and keeps a `builtin()` alive, gets its
  exit code back. After a clean source the core puts back the EXIT trap a function sees with `command trap` or
  `trap`; a kit that defeats both (a `trap()` that sets nothing, and a disabled `command`) gets 99 for any answer,
  a zero one too.
- Not closable by a probe that runs in the kit's shell: a kit's DEBUG trap (with `extdebug`) runs before every command
  the core runs after the source, the fd 3 line included, so it can exit 0 before the function runs and answer 0 with
  no output. 0.3.2 is open the same way.
- A kit that sets shell state the core doesn't reset can still change what the call runs.
- A kit function that reads `trap -p EXIT` sees the core's EXIT trap, so a kit can read it, and a kit function runs in a
  shell whose builtins the kit may have changed (the core re-enables only the probe's).

| function | |
|---|---|
| `kit_health` | prints `PASS\|WARN\|FAIL <check> <message>` lines; `kit-info health` adds them after its own. Lines in another shape become a `WARN`, and a nonzero exit a `FAIL` |
| `kit_credentials_ok_for <hours>` | exit 0 if the credentials the work needs will last that many hours, nonzero if not; print one line saying why. Undefined: `UNKNOWN`, which a caller that needs an answer treats as a stop (slot: credentials) |
| `kit_list_repos` | prints the workspace's repos, one a line, absolute or relative to the root. Replaces `WORKSPACE_REPOS` |
| `kit_config_file <path> <config\|deny\|allow>` | says which copy of a repo config or policy file the core reads: exit 0 printing an approved copy's absolute path, 1 for nothing, 2 for an unapproved config file (agent-verify refuses with its first line), 3 for the file itself; anything else refuses. See "Approved config" under Kit hooks. Undefined: every file is read as it is, and nothing is called |
| `kit_test_globs <root>` | prints globs, one a line and relative to `<root>`, of test files the test guard protects there, added to the globs in force (never replacing them). Blank and `#` lines are skipped. Exit 3 adds nothing; any other nonzero exit, or a crash, protects every file under `<root>`, and `kit-info health` FAILs for it. Undefined: nothing is called |
| `kit_isolation <root>` | says where a task that changes the repo at `<root>` runs, for `AGENT_ISOLATION=caller` (`kit-info isolation` calls it; no other value does): exit 0 printing `worktree` or `none` is that answer, and exit 3 means `worktree`. Anything else, or other output, means `none` with a warning on stderr (in place can't lose the test guard's HEAD lock), and `kit-info health` FAILs. Undefined: `worktree`, and health FAILs `caller` |
| `kit_tool_hint <tool>` | prints one line saying how to install a missing tool the kit's modules need, and exits 3 for a tool that isn't the kit's. Undefined: the core prints a generic line |
| `kit_overlay_candidates` | prints `rule body<TAB>example command<TAB>why` lines for this repo, such as its package manager's test commands. They go through the same checks as every other rule |
| `kit_review_units <slug> <ship> <base>` | prints the review units a spec still has to open, one a line: `<unit><TAB><repo><TAB><branch><TAB><onto><TAB><title>`, the first four non-empty, `<repo>` a repo of the run (`.` in a single repo), `<branch>` and `<onto>` valid branch names, no control characters. Runs under a 10 s timeout. Exit 0 with lines: those are the units; exit 0 with no lines: none is left to open. Exit 3 or undefined: 0.8.3's steps, unchanged (`unit-step:` blocks aren't printed, `spec-step:` reads as `step:`). Any other exit, a line in another shape or the timeout: the units "couldn't be read", and the report says so |

Moab's preflight always checks Claude's own login too (`claude auth status`), whatever the kit says.

The core's own health checks are: the adapter itself, `REQUIRED_TOOLS`, free disk, each repo's base branch and
clean tree, and `VERIFY_BIN <fast mode>` on the base when every repo is clean and on it.

## Skills and rules

The core's skills (`skills/*/SKILL.md`), agents (`agents/*.md`) and rules (`rules/CORE-RULES.md`,
`rules/WORKFLOW-RULES.md`) are templates. A kit's installer renders
them with `kit-info render <template> <out>`: `{{KEY}}` becomes the key's value, and a line starting `{{?KEY}}` stays
only when the key is set (`{{!KEY}}`, only when it isn't). A line may start with one or more such prefixes, and stays only when all hold. `{{?WORKSPACE}}` is set only in a multi-repo workspace, and
`{{CORE_VERSION}}` is the core's version. An unknown key is an error, in a condition too, so a typo can't ship.

Four more values are derived, not adapter keys, so a kit can't set them (a line naming one in `adapter.conf` is an
unknown key): `REVIEW_PATH` and `EVIDENCE_PATH` are the first line of `REVIEW_PATHS` and `EVIDENCE_PATHS`;
`DENY_COMMANDS_FILE` and `ALLOW_COMMANDS_FILE` are `deny-commands` and `allow-commands` in the directory of
`ENABLE_MARKER` (the bare name when the marker has no `/`). A template's rendered `name:` is the name it's installed under.

## Environment variables

These are read from the environment, not from `adapter.conf`. They are not adapter keys: a kit can't set them there,
and `KA_KEYS` doesn't list them.

- `KI_ALLOW_SANDBOX_FAIL_OPEN`: when it is `1`, the installer may write `sandbox.failIfUnavailable: false` over a
  `true` in the user's settings after every probe try fails. Unset (the default), it never does, and it keeps `true`
  over a setting it can't read.
- `HAWTHORNE_RUN`: set by the core to the run's id in each session a Hawthorne run starts. Read it to tell a run's
  session from a person's; don't set it by hand.
- `HW_EXTRA_MANAGED_DIR`: test-only; it only adds a managed-settings location after the real ones, never replaces one.

## Versions

`VERSION` is the core's version. `tools/make-release.sh` builds `dist/agent-kit-core-<ver>.tar.gz`, its `.sha256` and
a `MANIFEST` of every file's sha256. In a kit, `core/tools/sync-core.sh <tarball> --into <dir>/core` checks the
checksum and every file's, replaces `core/` wholesale, pins the release in `<dir>/core.lock`, runs the core's tests and
reads the kit's adapter with the new core. `core/tools/core-check.sh` fails if `core/` differs from its `MANIFEST` or
from the version `core.lock` pins. Kits never
share files or history with each other, only a release of the core.
