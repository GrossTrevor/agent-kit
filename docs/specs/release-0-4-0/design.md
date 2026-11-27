# release-0-4-0: design

Code cited is main at `d4ead25` (S1 and S2 merged). S2b (core-config-trust T13), S2c (core-stamp-trust T10, core-config-trust T14) and S3's
core-verify-kit tasks land before these tasks run, so the implementer re-reads every line number below.

## 1. Guard keys don't reach a step's commands (R3-R7)

```bash
# lib/verify/config.sh (it already needs run.sh's warn, so run.sh's list is there)
av_guard_env_init() {  # once a run, before the first av_load_config: which guard keys the environment held
  [[ -z "${AV_GUARD_INHERITED+x}" ]] || return 0   # a workspace loads each repo's config: record only the first time
  AV_GUARD_INHERITED=" "; local k
  for k in "${AV_GUARD_KEYS[@]}"; do [[ -z "${!k+x}" ]] || AV_GUARD_INHERITED+="$k "; done
}

# lib/verify/run.sh (a kit mode's script may source run.sh alone, so the list and the helper live here)
AV_GUARD_KEYS=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS)   # read by the kit hooks through cfg_get
av_guard_unexport() {  # in run_in's subshell: stop exporting each guard key the environment didn't bring
  [[ -n "${AV_GUARD_INHERITED+x}" ]] || return 0   # never initialised (a kit mode's script): 0.3.2's run_in
  local k
  for k in "${AV_GUARD_KEYS[@]}"; do
    [[ "$AV_GUARD_INHERITED" == *" $k "* ]] || export -n "$k" 2>/dev/null
  done
  return 0
}
run_in() { (cd "$1" && av_guard_unexport && bash -c "$2"); }
```
(The private names are the implementer's, under the Delegation. The list is one array, and T1's test pins its four
names.)
- **Where it's called.** `av_guard_env_init` runs once in `bin/agent-verify`, before the config loads.
  core-verify-kit T4 and core-stamp-trust T10 both edit the driver's start, so the call goes wherever their merged
  code loads config. That is one line, and it may sit at the top of `av_load_config`, under a guard, instead.
  - If `av_guard_env_init` never ran, `av_guard_unexport` strips nothing, so the run behaves as 0.3.2.
  - A sourcer of `run.sh` that doesn't load config, such as a kit mode's script, gets 0.3.2's `run_in`.
- **`export -n`, not `unset`.** It runs in `run_in`'s subshell only, so the driver's in-process functions keep the
  value. `av_value_hits` reads `IDENTIFIER_PATTERNS` this way. Only the `bash -c` child loses the key.
- **What it covers.** Everything through `run_in`:
  - `extra_fast` (`lib/verify/modes.sh:27`);
  - every plan step (`lib/verify/stacks.sh:88`);
  - both e2e commands (`lib/verify/e2e.sh:77,94`);
  - core-verify-kit's root steps, which go through `av_run_plan`.
- **What it leaves alone.**
  - `av_call` (`lib/verify/stacks.sh:49-59`): module verbs keep the exported config ADAPTER.md promises.
  - `need`, and the driver's own step functions.
- **Why these four.** They are the repo config keys a hook reads through `cfg_get`, where an environment value wins:
  - `PROTECTED_TESTS` at `lib/kit-common.sh:320`;
  - `SPECS_DIR` at `lib/common.sh:152`;
  - `BASE_BRANCH` at `lib/common.sh:162`;
  - `LOCAL_DB_HOSTS` at `hooks/kit-guard-bash.sh:133`.
  `cfg_get` also reads `IDENTIFIER_PATTERNS` and `VENDORED_PATHS`. Locked `tests/test-verify-core.sh` pins those two
  as visible to a step, so they stay a known limit, written in ADAPTER.md. `tests/lib.sh` already unsets
  `BASE_BRANCH` and `SPECS_DIR` for the same reason.
- **The test** (`tests/test-verify-config-guard-keys.sh`, new), on both mocks:
  - **The repro.** A repo config sets `PROTECTED_TESTS=checks/*`, `BASE_BRANCH=trunk`, `SPECS_DIR=elsewhere`,
    `LOCAL_DB_HOSTS=db.invalid` and a sentinel `GK_SENTINEL=kept`, and `EXTRA_FAST_CMD` runs a script under `$WORK`.
    The script prints each key, or `<unset>`, and then runs `kit-guard-tests.sh` on a scratch repo of its own.
  - **It checks:**
    - the four print `<unset>` and the sentinel prints `kept`;
    - the scratch repo's built-in protected test is still refused, which is D-7's repro, inverted;
    - a plan step from a scratch stack module prints the same;
    - the module's own `plan` verb still sees all five;
    - `BASE_BRANCH=trunk` set in agent-verify's environment reaches the step;
    - `agent-verify --help` and a run with no repo config are unchanged.
  - The test sets everything in repo config files. It never relies on R1, and passes before and after it.

## 2. Release files (R8-R14)

### CHANGELOG.md

The entry goes above `## 0.3.2 (2026-11-26)`, in the house style: bold-led bullets, each saying what a kit sees.
```text
## 0.4.0 (<date -u +%F of the release commit>)

<paragraph: cut 1 of the 0.4.0 plan: approved config, a stamp agents can't forge, kit verify modes. N keys, 2 functions,
 1 hook, 1 module verb and 1 plan field, each off or 0.3.2's behaviour by default; MIGRATION.md has the section.>

- **Adapter interface.** <R11's list, one line each, with defaults>
- <core-config-trust's sections, as bullets>            (C-1, C-20, C-22; review rounds folded into their bullets)
- <core-stamp-trust's bullets>                          (C-15, C-10; S2c's T10 lines folded in)
- <core-verify-kit's bullets>                           (C-2, C-3, C-4, C-5, C-18)
- **agent-verify's commands don't inherit the guard keys** (D-7 C) …
- **`tests/run.sh` runs test files in parallel** (D-5 A): `TEST_JOBS`, the machine-sensitive files alone after the batch,
  `TEST_JOBS=1` for the old serial run.
- shellcheck 0.11: targeted SC2329 and SC2154 directives (D-6 A).
- Tests: <new files, by spec>. Locked tests changed at the user's approval: <R10's list>.
```
- **What the "review round" bullets become.** core-config-trust's release notes keep them as separate sections
  ("Review round 2", "Review round 3"). In CHANGELOG they are folded into the feature they tighten, because a kit reads
  behaviour, not history. No behaviour is dropped: the before-committing check reads each release-notes bullet against
  the entry.
- **The date** is set in the same commit as VERSION. If the release commit is amended past UTC midnight, the date moves
  with it, and `tests/test-release-files.sh` checks only that it is real.

### MIGRATION.md
- `## 0.3.2 to 0.4.0` goes after `## 0.3.1 to 0.3.2`, in the same shape. It holds:
  - "Nothing in a kit has to change: every new key and function defaults to 0.3.2's behaviour.";
  - the sync step;
  - "New keys" and "New functions and module interface" as bullet lists (R12);
  - "Install again" (record-verify, R12);
  - "What behaves differently".
- Every key's default is copied from `kit-info` on a kit with no adapter. The before-committing check compares the
  section with a diff of `KA_KEYS` and `KA_FUNCTIONS` against `git show 5107c87:lib/adapter.sh` (R13).
- No `|` table, so `tests/test-migration.sh`'s key-row rules (they read only its named sections) never see these lines.

### VERSION
`0.4.0`, in the same commit as CHANGELOG.md and MIGRATION.md, so `make-release.sh`'s CHANGELOG check
(`tools/make-release.sh:14`) and R54 hold at every commit.

## 3. Release check and tarball (R15-R17)
- **`tools/release-check.sh`, in the background.**
  - It clones the committed HEAD, so the release commit comes first.
  - Its header says about 30 minutes. With the parallel suite it is shorter: today's measured time goes in the plan.
  - Foreground Bash calls stop at 10 minutes, so a run lead starts it with `run_in_background`. Nothing in a run's
    rules refuses a background Bash call. Background subagents are what the gate denies (skills/hawthorne, line 79).
  - If a run can't start a background call, the task parks with the command for the user. It never waits on a
    foreground call that is cut off.
- **`tools/make-release.sh`**, in the stage's checkout, after release-check passes.
  - It refuses tracked changes only (`--untracked-files=no`), so the sandbox's untracked bind mounts don't stop it.
  - The tarball is reproducible from the commit, so the user can rebuild it after the merge.
  - The morning report gets the path and sha256.
- No step names a kit's directory or runs `tools/sync-core.sh`. A run's forbidden list (`lib/hawthorne/policy.sh`)
  doesn't name `sync-core.sh`, so R17 rests on the task text and the sandbox's write list. Neither
  `~/.local/share/web-agent-kit` nor `~/kits/web-agent-kit` is in this session's sandbox write list. That a run's
  sandbox is the same is a guess.
  Making a run refuse `sync-core.sh` is a forbidden-list change, which the Delegation parks, so it isn't done here.

## Authorization: who may do what
- The user only: R1's edit to `tests/lib.sh`, R2's edit to `.kit/verify.env` (local, untracked), merging, tagging,
  pushing, syncing 0.4.0 into a kit.
- The run: everything else, on the stage branch.

## State machine
None.

## Failure modes
| failure | effect |
|---|---|
| R1 isn't on main when S3 starts | a run with the workaround still passes. One that took it out first fails preflight with D-7's 17 files: put the workaround back, or make R1 |
| a guard key a kit's step command relied on is gone | that command sees no value. Named in CHANGELOG and MIGRATION. The command reads the repo file itself, or the user exports the key |
| a release-notes bullet is left out of CHANGELOG | caught by the before-committing read, and by the review |
| a key S3 adds isn't in MIGRATION's 0.4.0 section | caught by R13's diff before committing |
| release-check fails | the task fails with its log's tail. The run doesn't make the tarball, and the stage is NOT READY |
| make-release finds `dist/agent-kit-core-0.4.0.tar.gz` already there | it refuses. The lead doesn't pass `--force`, and reports it |

## Security and privacy
- R3-R5 only narrow what a child inherits. No hook, guard or scanner changes (R6).
- CHANGELOG and MIGRATION are read for kit, person and host names (R14). `tests/test-clean.sh` checks the words it
  knows.

## Formal model
Not needed.
