# core-config-trust: design

Three changes to the reads the guards depend on. Each is off unless the kit defines a function or sets the key. The
code cited is 0.3.2's (main at `5107c87`).

## 1. Asking which copy to read (C-1; R1-R11)

### One resolver, primed in the parent
`cfg_get` is mostly called inside `$(…)`, so a refusal there can't set a variable the caller sees, and a cache filled
there is lost. So the answer is asked once, in the parent process, before any subshell needs it:

```bash
# lib/common.sh
# kc_trust <abs path> <config|deny|allow>: sets KC_READ (the paths to read, one a line; may be empty) and returns 0,
# or returns 2 with KC_TRUST_WHY set (R6). Cached in KC_TRUST["<role>:<path>"] as "<rc><TAB><printed path>", so
# each (path, role) is asked once per process (R9). With kit_config_file undefined it sets KC_READ=<path> and
# never forks (R7): ka_has is checked once per process, and only when the kit has an adapter.sh.
# kc_trust_prime <root>: kc_trust for every REPO_CONFIG file config_files finds for <root>. Returns 2 on the first
# refusal (KC_TRUST_WHY names the file), and sets KC_TRUST_UNAPPROVED to the first exit-2 file's line (R4).
```

| exit | `config` | `allow` | `deny` |
|---|---|---|---|
| 0, printed path is a readable regular file | the printed path | the printed path | the live file and the printed path |
| 1 | nothing | nothing | the live file |
| 2 | nothing; agent-verify refuses | nothing | the live file |
| 3 | the live file | the live file | the live file |
| other, crash, 0 with a bad path | refuse | refuse | refuse |

- `config_files <root>` keeps its name and order, and prints each file's `KC_READ` (from the cache) in place of the
  file. It calls `kc_trust` itself on a cache miss, so a reader that wasn't primed still gets the right copy, at one
  fork per file per subshell.
- `cfg_get` prints nothing and returns 2 when a file's answer is a refusal. Its environment override (R11) is checked
  first, as now.
- **Entry points prime.** Each of these calls `kc_trust_prime` on its root (and on the config root, `KS_CFG`, when
  that differs) before it reads config:
  - `hooks/kit-guard-tests.sh` and `hooks/kit-require-verify.sh` after `kit_scope`, and `hooks/kit-guard-bash.sh`
    where it now resolves `base`. A refusal goes to `kh_refuse`.
  - `bin/agent-verify` before `av_load_config`. A refusal exits 1. An unapproved file (exit 2) prints
    `KC_TRUST_UNAPPROVED` and exits 1, before any step and with no stamp (R4).
  - `bin/kit-status`, `bin/hawthorne`, `bin/moab` and `bin/kit-info` after they find their root. A refusal dies,
    except in `kit-info health`, which reports it (R10).
- **Guard callers that capture `cfg_get`** treat exit 2 as refuse: `kit_protected_test` returns 0 (protected), and the
  vendored-path and local-host reads refuse the call.

### Policy files
`kit__policy_files <dir> <name>` asks `kc_trust <file> deny|allow` for each file it finds. It puts the `KC_READ` paths
into `KIT_POLICY_FILES` (for `deny`, the live file first, then the copy), and appends `"<file>: <KC_TRUST_WHY>"` to
`KR_BAD` on a refusal. `kr_compile` already refuses every command when `KR_BAD` isn't empty. `lib/verify/paths.sh` and
`kit-info` read through the same function.

### Hot path
Hooks run on every tool call. With no `adapter.sh`, or no `kit_config_file` in it, nothing changes: `ka_has` returns
from its cache, and before that from `KA_SH` being empty. With the function defined, a hook process pays one
`ka_has` fork (cached) and one `ka_call` per config or policy file it reads, which is a handful per call. The test
asserts the count (R9) with a mock function that appends to a log.

### kit-info
`health_config_trust`: when `ka_has kit_config_file`, one line per config and policy file of the current root (R10).
`kit-info` already lists every `KA_FUNCTIONS` name as defined or not.

## 2. Base-branch fallbacks (C-20; R12-R15)

```bash
base_branch() {  # base_branch <repo> [<cfgroot>]
  # BASE_BRANCH (repo config), else origin/HEAD, else the first BASE_BRANCH_FALLBACKS entry that exists locally,
  # else main. An entry that isn't a valid branch name is skipped (kit-info health WARNs).
}
```
- `BASE_BRANCH_FALLBACKS` is kind `s` with the default `main master`. An empty value counts as the default. It is read
  with `ka_val`, with no subshell. Validity is checked with a bash pattern in `base_branch` (no fork), and with
  `git check-ref-format --branch` in health only.
- The Stop gate and the test guard read the base through `base_branch`, so this is on the hook path: +1 review.

## 3. Repo-derived protected-test globs (C-22; R16-R20)

```bash
# kit_protected_test <root> <rel> [<cfgroot>]: as 0.3.2 (PROTECTED_TESTS replaces the built-in and kit globs),
# then the globs kit_test_globs <root> prints are added, whichever set is in force (R17). Cached per root in
# KC_TGLOBS["<root>"]. Exit 3 adds nothing. Any other nonzero exit, or a crash, makes every file under <root>
# protected, and KC_TGLOBS_BAD["<root>"] records it for health (R19).
```
- Lines are globs relative to `<root>`. Blank and `#` lines are skipped, and trailing space is dropped.
- With the function undefined, nothing is called (R20).

## 4. Interface, docs and mocks (R21-R26)
- `lib/adapter.sh`: `KA_FUNCTIONS+=(kit_config_file kit_test_globs)` and the `KA_KEYS` row
  `"BASE_BRANCH_FALLBACKS|s|main master|branches tried, in order, when BASE_BRANCH and origin/HEAD name no base"`.
- ADAPTER.md: both functions in the adapter.sh table, the exit table above under "Policy files" and a new "Approved
  config" paragraph, and the key in "Repo shape".
- MIGRATION.md: one `## New adapter keys` row and two `## New adapter.sh functions` bullets, each `(0.4.0)`.
- `tests/fixtures/kit-info-defaults.tsv` and `kit-info-full.tsv`: a `BASE_BRANCH_FALLBACKS` line each.
- `tests/mocks/workspace/kit/adapter.sh`: `kit_config_file` and `kit_test_globs`, each exiting 3 unless a test sets
  `MOCK_CONFIG_TRUST` or `MOCK_TEST_GLOBS`, plus a call log under `MOCK_CALL_LOG` when set (R25).
  `tests/mocks/web/kit/adapter.conf`: `BASE_BRANCH_FALLBACKS=main trunk master`.

## Authorization: who may do what
- The kit's author decides which copy is read, in `adapter.sh`, which agents don't write: it is the kit's committed
  code, run in a child bash.
- An agent can still edit the live repo config. With the function defined, that edit applies only once the kit's
  approval covers it (`config`, `allow`), or at once when it adds a deny line.
- The user approves files through whatever the kit provides. The core never approves anything.

## State machine
None: each answer is a pure function of the file and the kit's state, asked once per process.

## Failure modes
| failure | effect |
|---|---|
| `kit_config_file` crashes, exits 4+, or prints a missing path | refuse: hooks block, the bash guard refuses all, CLIs exit nonzero, health FAILs (R6) |
| a config file is unapproved (exit 2) | agent-verify refuses with the kit's line; hooks and the other tools read nothing from it |
| a cache key collides across workspace roots | prevented: the key is the absolute path and the role (R9), with a test |
| `kit_test_globs` crashes | every file under that root counts as protected; health FAILs (R19) |
| a bad `BASE_BRANCH_FALLBACKS` entry | skipped, with a health WARN (R14) |
| a reader isn't primed | `config_files` asks on a cache miss; slower, never wrong |

## Security and privacy
- Nothing new is sourced from a repo: config stays parsed, and the kit's functions run in a child bash.
- Every new path only adds a check or keeps 0.3.2's. The one way a kit can make the core read less is its own
  `kit_config_file`, which is the purpose, and the deny union keeps deny lines from being dropped by it.
- No production action, env var or deploy is involved.

## Formal model
Not needed: there is no concurrency or state over time. The cache is per process and write-once per key.
