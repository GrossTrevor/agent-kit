# core-hooks: design

Requirements are in `requirements.md` (R-numbers). Line references to the web kit are to the web kit's repo as
read on 2026-11-14. That kit is the source, read-only.

## Layout, and why it differs from the brief

| file | what | from |
|---|---|---|
| `hooks/kit-require-verify.sh` | the Stop gate (Stop, SubagentStop) | `lib/hooks/require-verify.sh` (39 lines) |
| `hooks/kit-guard-tests.sh` | the test guard (PreToolUse Edit/Write/MultiEdit) | `lib/hooks/guard-tests.sh` (41) |
| `hooks/kit-guard-bash.sh` | the shell guard (PreToolUse Bash) | `lib/hooks/guard-bash.sh` (109) |
| `hooks/kit-hooks.json` | each hook's event, matcher, script, timeout, needed keys: what core-install registers | `claude/settings.template.json:58-81` |
| `lib/kit-common.sh` | checkout scope, changed source, the stamp, protected tests, vendored paths, policy files | `lib/hooks/lib-common.sh` (the parts below) |
| `lib/kit-rules.sh` | the shell guard's built-in rules, and the compiler for them and the kit's additions | `guard-bash.sh:29-63` |

The brief proposed `hooks/kit/`, but the hooks sit flat as `hooks/kit-*.sh`. The reason is `tests/run.sh`: it
shellchecks `hooks/*.sh`, not `hooks/kit/*.sh`, and D-1 locks it. A subdirectory would ship hooks that shellcheck
never sees. The campaign's delegation leaves "where a moved file sits" to the spec. `lib/kit-rules.sh` is split out of
`lib/kit-common.sh` to keep each file to about 200 lines, and because `kit-info` needs the rules but not the hooks'
helpers.

**What doesn't move from `lib-common.sh`:**
- Already in the core's `lib/common.sh`: `main_root`, `is_linked_worktree`, `repo_root`, `cfg_get`, `base_branch`,
  `base_ref`, `regular_files_z`, `kit_fingerprint` and `hook_root`.
- Hard-coded settings, each replaced as follows (reconcile, 2026-11-14): `KIT_NAME` and `FINGERPRINT_EXCLUDE` are
  existing adapter keys (the web kit already sets `FINGERPRINT_EXCLUDE` to the same value). `KIT_CONF_DIR` is the
  fixed `~/.config/<KIT_NAME>/`, as core-install has it, so no key. `CACHE_EXCLUDE` becomes the constant
  `KIT_CACHE_EXCLUDE` in `lib/kit-common.sh`, which core-verify reads; no key.
- The tool probes (`lib-common.sh:110-173`). They go to core-verify, and the Playwright parts to the web kit.

## How every kit hook starts (fail-closed, R33)

Each hook opens the same way, before it reads its payload:

```bash
set -uo pipefail
kh_refuse() { printf 'Kit guard %s can'"'"'t run: %s. Nothing passes until it is fixed: kit-info health\n' "${0##*/}" "$1" >&2; exit 2; }
trap 'rc=$?; (( rc == 0 || rc == 2 )) || { printf "Kit guard %s failed (exit %s). Nothing passes until it is fixed: kit-info health\n" "${0##*/}" "$rc" >&2; exit 2; }' EXIT
input=$(cat)
# (the Stop gate reads stop_hook_active here, R6: see below)
command -v jq >/dev/null 2>&1 || kh_refuse "jq isn't on PATH"
command -v git >/dev/null 2>&1 || kh_refuse "git isn't on PATH"
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || kh_refuse "can't find the core"
. "$CORE_HOME/lib/adapter.sh"   || kh_refuse "lib/adapter.sh didn't load"
. "$CORE_HOME/lib/common.sh"    || kh_refuse "lib/common.sh didn't load"
. "$CORE_HOME/lib/kit-common.sh" || kh_refuse "lib/kit-common.sh didn't load"
kh_adapter_ok || kh_refuse "$KH_WHY"   # no adapter found (KA_FILE empty), or KA_BAD has lines
```

- **The EXIT trap.** Claude Code treats any exit other than 0 and 2 as a non-blocking error, which means the call
  goes ahead. Without the trap, a bash error inside a guard (an unbound variable under `set -u`, a failed `cd`)
  would fail open. The trap turns every such exit into a block. A script that can't be found at all (exit 127 from
  Claude Code's side) is beyond the trap's reach. Health probes cover that case (see Health), and core-install
  registers absolute paths.
- **The adapter.** An adapter with an unknown key still passes: that's a WARN in `kit-info health`, so a kit written
  for a newer core still works. A line that isn't `KEY=value` refuses.
- **`git` missing.** Without git every repo test would say "not a repo", so the guards would skip their kit-enabled
  checks. That's why its absence refuses, like `jq`'s.
- **`CORE_HOME`** comes from one `$(...)` per process, as in the Hawthorne hooks. It isn't one per key.

## lib/kit-common.sh

The hooks and core-verify both call these. All of them need `lib/adapter.sh` and `lib/common.sh` loaded. Each one
reads keys with `ka_val` (R39).

| function | does | today (web kit) |
|---|---|---|
| `kh_adapter_ok` | 0 when `KA_FILE` is set and `KA_BAD` is empty; otherwise sets `KH_WHY` | (new) |
| `kit_scope <dir>` | sets `KS_ROOT` (the checkout), `KS_CFG` (where config is read), `KS_KIND` (`repo`, `workspace` or `ws-worktree`); returns 1 when the kit isn't on for `<dir>` | `kit_enabled` :32 |
| `kit_config_dir <root>` | `<root>/<directory of ENABLE_MARKER>`; the root itself when the marker has no directory | `.kit/` hard-coded |
| `kit_test_edits_allowed <root>` | `.agent/allow-test-edits` in the root or `kc_main` of it | `test_edits_allowed` :35 |
| `kit_merge_base <repo> [<cfgroot>]` | the merge base with the base ref | `merge_base` :70 |
| `kit_base_missing_msg <repo> [<cfgroot>]` | empty, or the warning that names `kc_config_name` | `base_missing_msg` :71 |
| `kit_changed_source <root> [<cfgroot>]` | changed source files: uncommitted, plus commits not on the base; without `FINGERPRINT_EXCLUDE` paths and paths that exist but aren't regular files. Given a scope root in a workspace, each repo's files prefixed with its path; given one repo and its `<cfgroot>` (core-verify's per-repo call), that repo's files unprefixed | `kit_changed_source` :93 |
| `kit_scope_fingerprint` | the checkout's fingerprint: `kit_fingerprint` for `repo` and `workspace`, `kc_repo_fingerprint` for `ws-worktree` | (new) |
| `kit_stamp_file`, `kit_stamp_ok <dir>`, `kit_stamp_write <dir>` | the stamp (see below) | `require-verify.sh:30`, `modes.sh:13` |
| `kit_protected_test <root> <rel>` | R21 | `is_protected_test` :196 |
| `kit_vendored <root> <rel>` | R22 | `vendored_match` :187 |
| `kit_policy_files <dir> <name>` | the deny-commands or allow-commands files that apply to `<dir>`, deduplicated, in the order below | `policy_lines` :176 |
| `KIT_CACHE_EXCLUDE` (constant) | the ERE of cache paths that never count as source (today's `CACHE_EXCLUDE`) | `lib-common.sh` |

**Scope (R13).**
- *Repo mode:* `KS_ROOT=$(repo_root <dir>)`. A linked worktree is its own checkout, as today. `KS_CFG=KS_ROOT`
  (`config_files` already falls back to the main checkout), and the kit is on when `kc_find_root` finds the marker.
- *Workspace mode:* `kc_find_root <dir>` gives the workspace root `W`. Then:
  - If `<dir>` is in a linked worktree (`is_linked_worktree`), `KS_KIND=ws-worktree`, `KS_ROOT` is that worktree,
    and `KS_CFG=W`. If the worktree isn't under `W`, `W` comes from `kc_find_root` of the worktree's main checkout.
  - Otherwise `KS_KIND=workspace` and `KS_ROOT=KS_CFG=W`.

**`lib/common.sh` changes** (behaviour stays the same, and every existing test passes unchanged):
- Split `kc_repo_fingerprint <repo>` (the repo-mode body) out of `kit_fingerprint`, and call it from there.
- `kit_fingerprint` reads `FINGERPRINT_EXCLUDE` with `ka_val`, not `$(ka_get …)`.
- `kc_repos` reads `WORKSPACE_REPOS` with `ka_val` and a here-string, not `< <(ka_get …)`.
- `kc_config_name` reads `REPO_CONFIG` with `ka_val` and takes the first word, not `ka_get REPO_CONFIG | head -n1`.

## The verify stamp (R15-R17): the interface core-verify writes

```
path:     <KS_ROOT>/<VERIFY_STAMP>          e.g. .agent/verify-stamp
content:  <64 lowercase hex>\n              exactly one line: kit_scope_fingerprint of that checkout
written:  only by kit_stamp_write, only after VERIFY_FAST_MODE or VERIFY_FULL_MODE passes, and only when no
          ad hoc skip (AGENT_VERIFY_SKIP) was used; via <stamp>.tmp.<pid> then mv; the directory is created if needed
read:     by kit_stamp_ok: mapfile the file; ok when it holds exactly one line, that line matches ^[0-9a-f]{64}$, and
          it equals kit_scope_fingerprint. Missing, unreadable, empty, two lines, CRLF: not ok
```

- **Why a bare hash, with no version prefix.** `kit-status --check` already compares `$(cat <stamp>)` with
  `kit_fingerprint "$MAIN"` (`lib/status/check.sh:153,191`). A prefix would change what kit-status reports, and the
  campaign rules that out. A later format change would be a new key, or a version line kit-status learns first.
- **The checkout the stamp covers is the one the gate checks.** Verify writes the stamp for the checkout it ran in
  (`kit_stamp_write "$PWD"`), and the gate checks the checkout the session stops in. The two agree because both go
  through `kit_scope`. In repo mode, the main checkout's stamp is the same file `kit-status --check` reads.
- **The fingerprint covers source only.** `FINGERPRINT_EXCLUDE` is the only list of what isn't source. Verify must
  call `kit_stamp_write` and never hash anything itself.

## The Stop gate (`hooks/kit-require-verify.sh`)

Its order is the web kit's (`require-verify.sh:9-39`). New steps are marked *new*.

1. *New:* read `stop_hook_active` before checking for `jq` (R6). With jq, use `jq -r '.stop_hook_active // false'`.
   Without it, use the bash test `[[ $input =~ \"stop_hook_active\"[[:space:]]*:[[:space:]]*true ]]`. Text quoted
   inside a message can't match, because JSON escapes its quotes as `\"`.
2. `AGENT_SKIP_VERIFY_GATE=1` → 0 (R7).
3. The preamble (above).
4. `cwd` from the payload, else `$PWD`. If `kit_scope` returns 1, exit 0 (R12).
5. *New:* `ka_val stamp VERIFY_STAMP`. If it's empty, exit 0: the gate is off (R14, core-workflow D-11: A).
6. The exemption (R8, R11). This is the web kit's jq expression with the verify command passed in. It returns
   nothing on a parse error, so a bad payload gets no exemption:
   ```
   jq -e --arg v "$VERIFY_CMD" --arg b "$VERIFY_BIN_IF_DIFFERENT" '
     .hook_event_name == "Stop" and (.background_tasks | type) == "array" and any(.background_tasks[];
       (.status == "running" or .status == "pending") and
       ((.type | IN("subagent", "workflow", "teammate")) or
        (.type == "shell" and ((.command // "") | (contains($v) or ($b != "" and contains($b)))))))'
   ```
   In the web kit, the event test sits outside jq. Moving it inside saves one jq process.
7. `changed=$(kit_changed_source "$KS_ROOT")`. Empty → 0. `kit_stamp_ok` → 0.
8. Otherwise exit 2, with the web kit's message (`require-verify.sh:32-38`), its names taken from the adapter:
   ```
   Source changed since the last passing <VERIFY_CMD> run in <KS_ROOT>, so this work isn't done yet.
   Changed (first 5):
     - <file>
   Run: <VERIFY_CMD> <FAST>   (<VERIFY_CMD> <FULL> and <RISK_REPORT_CMD> before review).
   Fix failures and paste the final summary. If verify itself is broken, say so instead of retrying.
   ```
   With `RISK_REPORT_CMD` empty, the bracket reads `(<VERIFY_CMD> <FULL> before review)`.

## State machine

The gate keeps no state of its own. Claude Code's `stop_hook_active` is the only state, and it bounds the loop:

```
            turn ends
               │
               ▼
   Stop / SubagentStop fires ──stop_hook_active──▶ PASS (the agent stops)
               │ no
               ▼
   off? (not enabled, no VERIFY_STAMP, AGENT_SKIP_VERIFY_GATE=1) ──yes──▶ PASS
               │ no
               ▼
   Stop with an exempt background task? ──yes──▶ PASS (the lead waits; the next Stop is gated afresh)
               │ no
               ▼
   no changed source, or the stamp matches ──yes──▶ PASS
               │ no
               ▼
           BLOCK (exit 2) ──▶ the agent keeps working; its next stop carries stop_hook_active=true
```

## The test guard (`hooks/kit-guard-tests.sh`)

The web kit's order (`guard-tests.sh:10-41`):
1. The preamble.
2. *New:* a payload that isn't JSON refuses (R34).
3. Get `file_path`. If there's none, exit 0. A relative path is resolved against `cwd`.
4. `root=$(hook_root …)`. If `root` is empty or `kit_scope "$(dirname "$file")"` returns 1, exit 0. `rel` is the file's
   path relative to its repo.
5. `kit_vendored` → `ask`, with the same JSON (`guard-tests.sh:18-21`).
6. `kit_test_edits_allowed` (on the repo, and in a workspace also on `KS_CFG`) → exit 0.
7. If `kit_protected_test` says no, exit 0.
8. `base=$(base_ref "$root" "$KS_CFG")`. If it's empty, use `HEAD` and a message naming `kc_config_name` (R24).
9. *Changed:* `ka_val impl AGENT_IMPLEMENTER`. If `agent_type` equals it and `HEAD:<rel>` exists, `base=HEAD` (R20).
   The web kit has `web-implementer` hard-coded here.
10. If `git cat-file -e "$base:$rel"` succeeds, exit 2 with the web kit's two-line message (`guard-tests.sh:36-38`).

**Built-in protected-test globs** (`lib-common.sh:205-211`, kept exactly). `[[ $rel == $g ]]` matches across `/`, as
`case` does. Each line is one entry in `KR_TEST_GLOBS`:
```
*.test.ts *.test.tsx *.test.js *.test.jsx *.test.mts *.test.mjs
*.spec.ts *.spec.tsx *.spec.js *.spec.jsx *.e2e.ts *.e2e.js
*/__tests__/* __tests__/* */__snapshots__/* *.snap
e2e/* */e2e/* tests/* */tests/* test/* */test/*
test_*.py */test_*.py *_test.py
formal/*.cfg
```

## The shell guard (`hooks/kit-guard-bash.sh`)

The web kit's order and messages (`guard-bash.sh:18-109`):
1. The preamble.
2. *New:* a payload that isn't JSON refuses (R34). Get `command` and `cwd`, with at most the web kit's two jq calls.
   If there's no command, exit 0.
3. *New:* `kr_compile` (`lib/kit-rules.sh`) builds every rule list once. It reads the built-in arrays, then the
   adapter's `GUARD_*` keys (one `ka_val` each), then each policy file's lines. Any broken entry goes in `KR_BAD`
   (key or file:line, and the label). If `KR_BAD` isn't empty, every command is refused, with the first bad entry
   named (R35, R36).
4. Production rules (R26). Each matches line by line, in-process, as `hw_forbidden` does. An allow-commands line
   exempts a match.
5. Databases (R27, R28): the web kit's `url_host`, `is_local`, the database-client `-h` check and the
   destructive-tool check. The local hosts and the destructive tools come from the compiled lists.
6. `.env` (R29): the web kit's `envref` and the exceptions it strips (`guard-bash.sh:83-94`). Its hard-coded
   `verify(\.local)?\.env` becomes one exception per `REPO_CONFIG` entry whose name ends in `.env`, built at compile
   time. For the web kit (`.kit/verify.env`, `.agent/verify.local.env`) that gives the same two names.
7. Deny lists (R30, R32). The global list always applies. Repo lists apply only when `kit_scope "$cwd"` succeeds.
8. Snapshot rules (R31): only when the kit is on and `kit_test_edits_allowed` doesn't hold.

`block` prints `Blocked by <KIT_NAME> guard: <why>` (`guard-bash.sh:23`).

**Policy files** (`kit_policy_files <dir> <name>`, R30, R32). Let `r` be the repo of `<dir>`, `m` its main checkout,
`W` the workspace root (workspace mode only), and `C` the directory that holds `ENABLE_MARKER`. Files are read in
this order, and duplicates count once:

```
<r>/<C>/<name>  <m>/<C>/<name>  <W>/<C>/<name>  <r>/.agent/<name>  <m>/.agent/<name>  <W>/.agent/<name>  ~/.config/<KIT_NAME>/<name>
```

For the web kit, `C` is `.kit`, which gives today's list (`lib-common.sh:179`).

**Rule entry format** (`GUARD_PROD_RULES`, `GUARD_SNAPSHOT_RULES`, `GUARD_DESTRUCTIVE_DB` and the built-in arrays):
- `label|cmd:<words>` matches `<words>` as a command.
- `label|re:<ERE>` matches the ERE anywhere.
- In both, `@START@` stands for the guard's command start, `S` (`guard-bash.sh:29`). It matches at the start, after a
  separator or space, or after `npx`, `pnpm dlx`, `pnpm exec`, `yarn dlx` or `bunx`. `@END@` stands for
  `([[:space:]]|$)`.
- `cmd:<words>` becomes `@START@(<words with each space as [[:space:]]+>)@END@`.

This is `OVERLAY_FORBIDDEN`'s format with the shell guard's own command start. That start is deliberately looser
than Hawthorne's `HW_C`: it is what the web kit uses today, and it errs towards blocking. An entry is broken when it
has no `|`, has neither `cmd:` nor `re:`, or its ERE doesn't compile (`[[ "" =~ $p ]]` returns 2). `GUARD_LOCAL_DB_HOSTS`
holds hostnames, one or more a line, split on spaces. `PROTECTED_TEST_GLOBS` holds globs, one a line.

**Built-in rules** (core-workflow D-10: A; the web kit's text, with `S` and `E` written as `@START@` and `@END@`):
```
Package publish|re:@START@(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish@END@|@START@gh[[:space:]]+release[[:space:]]+create@END@
Production migration|re:@START@prisma[[:space:]]+migrate[[:space:]]+(deploy|resolve)@END@
```
Destructive database tools (`guard-bash.sh:63`, split one per entry):
```
Prisma reset or push|cmd:prisma migrate (reset|dev)
Prisma db push or execute|cmd:prisma db (push|execute)
Drizzle push or drop|cmd:drizzle-kit (push|migrate|drop)
Knex migration|cmd:knex migrate:(latest|rollback|up|down)
Sequelize migration|cmd:sequelize db:(migrate|drop|seed)
TypeORM migration|cmd:typeorm (migration:run|schema:drop)
```
Action scripts (core-workflow D-3), built at compile time from `ka_val ACTIONS_DIR`, with the path escaped as
`hw_glob_ere` does. The rule matches the directory as written and also as `/<dir>/`, inside an absolute path. It runs
before the allow-commands check, so nothing exempts it:
```
running a user action script|re:@START@(bash|sh|source|\.)[[:space:]]+[^[:space:];&|]*<ACTIONS_DIR>/[^[:space:];&|]+|(^|[;&|(`][[:space:]]*)[^[:space:];&|]*<ACTIONS_DIR>/[^[:space:];&|]+
```
- The first alternative is a shell (`bash`, `sh`, `source`, `.`) given the script.
- The second is the script's path as the command itself. That counts only at the start or after a separator, not
  after any space as `@START@` allows. Otherwise `cat <file>` would match.
- With `ACTIONS_DIR` empty, the rule is left out.
- T6 pins `cat`, `less` and `ls` of a script as allowed.

The same forms go into Hawthorne's forbidden list (R31b, T9): one core `HW_FORBIDDEN` entry in
`lib/hawthorne/policy.sh`, built from `ka_val ACTIONS_DIR` with `hw_glob_ere`, using `HW_C` for the command position so
a commit message that only mentions the path still passes. That is the only change to `lib/hawthorne/` (D-3: A).

Local database hosts: `localhost 127.0.0.1 0.0.0.0 ::1 db postgres mysql mongo redis host.docker.internal`. Database
clients for the `-h` check, fixed, with no key: `psql pg_dump pg_restore mysql mongosh redis-cli`. Snapshot rewrite:
```
Test snapshot rewrite|re:(vitest|jest|playwright[[:space:]]+test|(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+test[^|;&]*)[^|;&]*[[:space:]](-u|--update|--updateSnapshot|--update-snapshots)([[:space:]=]|$)
```

**Moving to the web kit's adapter** (core-workflow D-10: A). core-install puts these lines in MIGRATION.md exactly as written.
The parity test (T6) appends them to a copy of the web mock:
```
GUARD_PROD_RULES=Vercel production deploy|re:@START@vercel([[:space:]][^|;&]*)?[[:space:]](--prod|--production|promote|rollback|alias|remove|rm)@END@
GUARD_PROD_RULES=Netlify production deploy|re:@START@netlify[[:space:]]+deploy[^|;&]*--prod
GUARD_PROD_RULES=Railway deploy or change|re:@START@railway[[:space:]]+(up|redeploy|down|delete|variables[[:space:]]+(set|delete)|volume[[:space:]]+delete)@END@
GUARD_PROD_RULES=Firebase deploy|re:@START@firebase[[:space:]]+(deploy|functions:delete|firestore:delete|database:remove)@END@
GUARD_PROD_RULES=Fly.io deploy or change|re:@START@(fly|flyctl)[[:space:]]+(deploy|destroy|apps[[:space:]]+destroy|secrets[[:space:]]+(set|unset)|scale|releases[[:space:]]+rollback)@END@
GUARD_PROD_RULES=Cloudflare deploy|re:@START@wrangler[[:space:]]+(deploy|publish|delete|rollback|versions[[:space:]]+deploy|secret[[:space:]]+(put|delete))@END@
GUARD_PROD_RULES=Heroku change|re:@START@heroku[[:space:]]+(releases:rollback|ps:scale|config:(set|unset)|pg:reset|apps:destroy)@END@|git[[:space:]]+push[^|;&]*[[:space:]]heroku@END@
GUARD_PROD_RULES=Supabase remote change|re:@START@supabase[[:space:]]+(db[[:space:]]+push|db[[:space:]]+reset[^|;&]*--linked|functions[[:space:]]+deploy|secrets[[:space:]]+(set|unset)|projects[[:space:]]+delete)@END@
```

## Registration: `hooks/kit-hooks.json` (R42)

```json
{
  "schema": 1,
  "hooks": [
    {"id": "shell-guard",        "event": "PreToolUse",   "matcher": "Bash",                 "script": "hooks/kit-guard-bash.sh",     "timeout": null, "needs": []},
    {"id": "test-guard",         "event": "PreToolUse",   "matcher": "Edit|Write|MultiEdit", "script": "hooks/kit-guard-tests.sh",    "timeout": null, "needs": []},
    {"id": "stop-gate",          "event": "Stop",         "matcher": null,                   "script": "hooks/kit-require-verify.sh", "timeout": null, "needs": ["VERIFY_STAMP"]},
    {"id": "subagent-stop-gate", "event": "SubagentStop", "matcher": null,                   "script": "hooks/kit-require-verify.sh", "timeout": null, "needs": ["VERIFY_STAMP"]}
  ]
}
```

- `script` is relative to the core's directory. The registered command is `<installed core dir>/<script>`, as an
  absolute path. Each hook finds its core through `readlink -f` of itself.
- `matcher: null` means the entry is written with no `matcher` field.
- `timeout: null` means Claude Code's default. The web kit sets none for these three.
- `needs` lists adapter keys that must be non-empty for the entry to be registered. Under D-11 (A), a kit with no
  `VERIFY_STAMP` gets no Stop gate, and both core-install and `kit-info health` say so.
- Array order is registration order within an event. The Hawthorne hooks never appear here: they live only in a
  run's overlay (AGENTS.md).
- core-verify T13 adds one `PostToolUse` entry in S2: `{"id": "format-and-lint", "event": "PostToolUse",
  "matcher": "Edit|Write|MultiEdit", "script": "hooks/kit-format-and-lint.sh", "timeout": 120, "needs": ["FORMATTERS"]}`.
  T7's test allows `PostToolUse` for that reason (R42).

## Health, and `kit-info guards` (R37)

`bin/kit-info` sources `lib/kit-common.sh` and `lib/kit-rules.sh`. `cmd_health` gets these lines, after the adapter's
own:
- `FAIL guard GUARD_PROD_RULES entry '<label>' isn't a valid pattern: until it's fixed, the shell guard refuses every command`.
  There's one such line per `KR_BAD` entry, adapter keys first. Then, for the current directory's policy files and
  the global ones, `FAIL guard <file>:<n> isn't a valid ERE: …`.
- Probes. Each runs the hook as Claude Code would, with a synthetic payload on stdin, the same `KIT_ADAPTER` and a
  scratch directory under `$TMPDIR` that health deletes afterwards. In the scratch repo, git runs with
  `-c user.name=kit-info -c user.email=kit-info@example.invalid`.

  | hook | allowed probe (wants 0) | blocked probe (wants 2) |
  |---|---|---|
  | shell guard | `true`, in a directory outside any repo | the built-in publish rule's command, outside any repo |
  | test guard | a new file `tests/new.test.js` in a scratch kit-enabled repo | `tests/a.test.js`, committed on the scratch base |
  | Stop gate | `stop_hook_active: true` | Stop, with one changed file and no stamp (skipped, with a `WARN hooks the Stop gate is off: VERIFY_STAMP isn't set`, when the gate is off) |

  `PASS hooks <script>: answers its probes`, or `FAIL hooks <script>: <probe> gave exit <n>, wanted <m>: <first line of stderr>`.
  The probe commands live in `bin/kit-info` as data. The file is written with the file tools (R46).
- `WARN hooks WEAKENED_ENV doesn't list AGENT_SKIP_VERIFY_GATE: a run could start with the Stop gate off`, and the
  same for `WEAKENED_FILES` and `.agent/allow-test-edits`. They are WARNs, not FAILs, because Hawthorne's own lists
  don't change here.

`kit-info guards` (new) prints the compiled lists, one line each, as
`core|kit<TAB><list><TAB><label><TAB><ERE or value>`, and `BROKEN` lines for `KR_BAD`. core-verify's `paths` mode
can quote it. The header (`--help`) grows, and AGENTS.md's `kit-info 3,18` range moves with it.

## Adapter keys

The core's built-in list is code (`lib/kit-rules.sh`), like `HW_FORBIDDEN`. Each key below holds only the kit's
additions, so its default is empty and nothing a kit sets removes a built-in entry (R43). They are kind `a` (the kit
adds to the default), so `kit-info` and capability-slots show them as lists a kit only adds to (capability-slots
R6(d)); with empty defaults, that behaves as kind `l` does today.

| key | default | layer (D-21) | read by | read by a hook? |
|---|---|---|---|---|
| `GUARD_PROD_RULES` | empty (the core's built-in rules always apply) | core: the mechanism and the publish and migration rules; web kit: the eight hosting providers (D-10); work kit: its own | shell guard, `kit-info health`, `kit-info guards` | yes: `ka_val`, compiled once |
| `GUARD_DESTRUCTIVE_DB` | empty (built in: the six ORM entries) | core; kits add | shell guard, kit-info | yes: `ka_val` |
| `GUARD_LOCAL_DB_HOSTS` | empty (built in: the ten local names) | core; kits add | shell guard, kit-info | yes: `ka_val` |
| `GUARD_SNAPSHOT_RULES` | empty (built in: the vitest/jest/playwright rule) | core; kits add | shell guard, kit-info | yes: `ka_val` |
| `PROTECTED_TEST_GLOBS` | empty (built in: the globs above) | core; kits add | test guard; core-verify's `diff` (deleted tests) | yes: `ka_val` |

**Another spec's key the shell guard and `policy.sh` read:** `ACTIONS_DIR` (user-steps, default `.agent/actions`),
with `ka_val`.

**Existing keys the hooks now read**, all through `ka_val`: `KIT_NAME`, `ENABLE_MARKER`, `REPO_CONFIG`,
`WORKSPACE_MODE`, `WORKSPACE_REPOS`, `VERIFY_CMD`, `VERIFY_BIN`, `VERIFY_FAST_MODE`, `VERIFY_FULL_MODE`,
`VERIFY_STAMP`, `RISK_REPORT_CMD`, `FINGERPRINT_EXCLUDE` and `AGENT_IMPLEMENTER`. None of their defaults change.

**Repo config the hooks read** (`cfg_get`, a sed parse, as in the web kit today; not adapter keys): `BASE_BRANCH`,
`PROTECTED_TESTS`, `VENDORED_PATHS` and `LOCAL_DB_HOSTS`.

**Not keys, on purpose:**
- The `.agent/allow-test-edits` path and the `AGENT_SKIP_VERIFY_GATE` variable keep their generic names, and the
  WARNs above nudge kits to list them as weakened.
- Nothing switches a hook off (R43).
- The `-h` database clients and the `.env` exceptions stay fixed.

**Mock kit additions** (D-1: lines added, none changed):
- `tests/mocks/web/kit/adapter.conf`:
  - `GUARD_PROD_RULES=mock hosting deploy|re:@START@mockhost[[:space:]]+deploy[^|;&]*--prod`
  - `GUARD_DESTRUCTIVE_DB=mock schema reset|cmd:mockorm reset`
  - `GUARD_LOCAL_DB_HOSTS=devdb.mock`
  - `GUARD_SNAPSHOT_RULES=mock snapshot rewrite|cmd:mocktest --rebaseline`
  - `PROTECTED_TEST_GLOBS=*.mockspec`
- `tests/mocks/workspace/kit/adapter.conf`:
  - `GUARD_PROD_RULES=publishing a workspace release|cmd:wsctl (release|publish)`
  - `PROTECTED_TEST_GLOBS=*/checks/*.t`

The workspace mock sets no `VERIFY_STAMP`, and adding one would change what `kit-status --check` reports in the
existing (locked) tests. So the gate tests use a copy of that adapter, in `$WORK`, with
`VERIFY_STAMP=.agent/ws-stamp` appended. The workspace mock as it stands covers "the gate is off" (D-11).

## Failure modes

| what | what happens | how it's seen |
|---|---|---|
| `jq` or `git` missing | every guard refuses; the gate refuses except with `stop_hook_active` | the hook's message; `FAIL tool` in health (`REQUIRED_TOOLS`) |
| adapter missing, or a bad line | refuse | `FAIL adapter` |
| a broken `GUARD_*` entry or policy line | the shell guard refuses every command | `FAIL guard …`; `kit-info guards` shows `BROKEN` |
| a bash error inside a hook | the EXIT trap turns it into exit 2 | the hook's message |
| hook script missing (core moved) | Claude Code reports a non-blocking error and the call goes ahead (fails open; outside the core's reach) | health probes FAIL; core-install registers absolute paths |
| a hook timeout (a huge tree) | the same as above. The fingerprint is the slow part, as in the web kit today | not seen by the core; a residual risk, unchanged by the move |
| no base branch | the test guard protects HEAD; the gate checks uncommitted files only | the message names `BASE_BRANCH` and the config file |
| `VERIFY_STAMP` unset | the gate is off (D-11: A) | `WARN hooks the Stop gate is off` |

## Security and privacy

- The shell guard is a tripwire on command text, not a boundary (as `lib/hawthorne/policy.sh` says). The sandbox and
  the user's permission rules are the boundary.
- To find a destructive tool's database, the guard reads the `DATABASE_URL`-style line of `.env.local` or `.env`, as
  the web kit does today (`guard-bash.sh:66-72`). Its messages give only the host, never the URL or credentials.
- Hooks write nothing. Only `kit_stamp_write` (called by verify) and health's scratch directories write, and the
  scratch directories are under `$TMPDIR` and are deleted.
- No network, and no new dependencies: bash, git, jq and coreutils, as the web kit's hooks use today.
- The test fixtures are synthetic: made-up hosts (`db.example.invalid`), made-up CLIs (`mockhost`, `wsctl`), and
  `.env` content no tool reads.

## Production actions for the user
None. Nothing here deploys, migrates or changes any hosted thing. Syncing a release into a kit, and registering
the hooks, are the user's, after the campaign.

## Formal model
Not worth one. Each hook decides from one payload and the tree, and the only state across calls is Claude Code's
`stop_hook_active`. The properties that matter (R9, R10, R17, R38) are covered by generated cases in tests, as the
web kit's test does with a fixed seed.

## Interfaces with the other core-workflow specs

**Gives:**
- **core-verify (S2):**
  - The stamp format and `kit_stamp_write <dir>`. Verify calls it after `fast` and `full` pass, and never when
    `AGENT_VERIFY_SKIP` was used.
  - `lib/kit-common.sh`'s `kit_scope`, `kit_changed_source`, `kit_merge_base`, `kit_base_missing_msg`,
    `kit_protected_test`, `kit_vendored` and `kit_policy_files`. These are what `lib/verify` and `lib/vlib` use from
    `lib-common.sh` today: `vlib/common.sh:118-322`, `modes.sh:125-158`, `js.sh:91`, `py.sh:19-30`.
  - `kit-info guards`, for `paths`.
  - `format-and-lint.sh` (core-verify's) gets `hook_root`, `kit_scope` and `kit_vendored`, and its preamble can copy
    the one above.
- **core-install (S4):**
  - `hooks/kit-hooks.json` (schema 1, semantics above).
  - For MIGRATION.md:
    - the five new keys and their (empty) defaults;
    - the web kit's eight `GUARD_PROD_RULES` lines, exactly;
    - `GUARD_HOOK=@CORE@/hooks/kit-guard-bash.sh` for the web kit (today `@KIT@/hooks/guard-bash.sh`);
    - the files a kit deletes after syncing: `lib/hooks/require-verify.sh`, `guard-tests.sh`, `guard-bash.sh` and
      `scripts/test-require-verify.sh`, and `lib/hooks/lib-common.sh` once core-verify and `kit-metrics` no longer
      source it;
    - the settings entries pointing at the old paths, which core-install replaces.
  - `kit-metrics` needs only `main_root` and `base_ref`, from `lib/common.sh`.
- **capability-slots (S3):** the five `GUARD_*` and `PROTECTED_TEST_GLOBS` keys are plain adapter keys with built-in
  defaults (the brief's ordering rule). S3 can list them as slots that always have a default and that kits only add
  to. They are never "unfilled".
- **core-pipeline (S3):**
  - the test guard's implementer rule keys on `AGENT_IMPLEMENTER`, so the renamed `implementer` agent works with no
    further change;
  - the ship skill's line from item 1 ("with implementers in flight, end your turn") is core-pipeline's to carry;
  - the agents and skills can name `.agent/allow-test-edits` and `AGENT_SKIP_VERIFY_GATE` as they are;
  - where the policy files live (R30): `kit_config_dir` (the directory of `ENABLE_MARKER`) plus `deny-commands` and
    `allow-commands`. core-pipeline renders them as its derived values `DENY_COMMANDS_FILE` and
    `ALLOW_COMMANDS_FILE`; they are not adapter keys.
- **user-steps (S1, same night):** it provides `ACTIONS_DIR`, which T6 and T9 read (D-3: A). The night runs
  user-steps T1 and T2 before this spec's T1, so the key exists first. Both specs edit `lib/adapter.sh`, `ADAPTER.md`,
  `README.md`, the workspace mock and the D-5 fixtures, one task at a time. The hooks' messages go to the agent, not
  the user, so they keep today's wording: user-steps R8 covers relaying them (reconcile, 2026-11-14).

**Expects:**
- **core-verify:** it writes the stamp only through `kit_stamp_write`, sources `lib/kit-common.sh` instead of keeping
  its own copy of these functions, and keeps the name `AGENT_VERIFY_SKIP`. A kit that uses the core's `agent-verify`
  sets `VERIFY_STAMP` (MIGRATION.md says so).
- **core-install:**
  - it registers exactly what `hooks/kit-hooks.json` says;
  - it skips an entry whose `needs` aren't set, and says so;
  - it puts the core's entries before the kit's own for the same event;
  - it never registers the Hawthorne hooks.
- **capability-slots:** if it renames any key above, it does so in S3 together with the mocks, tests and
  ADAPTER.md. Until then, S1's names stand.
- **The reconcile session (done, 2026-11-14):** the merged contract is `docs/specs/core-workflow/reconcile.md`. The
  flat `hooks/kit-*.sh` layout stands for every spec, core-verify's formatter included.
