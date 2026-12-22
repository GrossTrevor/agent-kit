# core-0-9-0-gate: design

## Components

### The fingerprint: `lib/common.sh`

- `kc_repos` (R2, D-1 A): end the glob branch with `return 0`. The `kit_list_repos` branch already returns 0. The list
  itself doesn't change, so `tests/test-kit-common.sh:94-96` keeps passing. Callers that ignore the status keep working.
  The ones that fail on it (`lib/tidy.sh`, `lib/plan-pins.sh`, `lib/status/check.sh`, `lib/status/handoff.sh`) stop
  failing on a harmless last glob miss. Update the comments that describe the old status (`lib/verify/ratchet.sh:132`,
  `lib/verify/workspace.sh:80`, `lib/hawthorne/policy.sh:735`), and leave their `|| true` alone.
- `kit_fingerprint` (R1, R4): capture first, as AGENTS.md's Traps say: `repos=$(kc_repos "$main") || return 1`, then
  `[[ -n "$repos" ]] || return 1`. Then loop over the captured list with a here-string, not a process substitution. Add
  the prefix in bash, not `sed`: a read loop under `LC_ALL=C` that prints `${l%%  *}`, two spaces, the name, `/`, and
  `${l#*  }`. That is the hash (with sha256sum's leading `\` when it has one), then the path, split at the first two
  spaces, which is the split 0.8.3's `s|  |  name/|` makes. `awk` is allowed if the name goes in through `ENVIRON` and
  the line is built with `index`/`substr`. `-v` and `sub()` both read escapes or `&`. The pipeline's status checks
  (pipefail and `|| exit 1`) stay.
- `kc_repo_lines` (R3): `(( ps[0] == 0 && ps[1] <= 1 && ps[2] <= 1 && (ps[3] == 0 || ps[3] == 123) ))`. Update the comment
  above it.
- The shared exclude (R7): one function, say `kc_exclude_z <pattern>`, that filters NUL-separated raw names on stdin
  with `LC_ALL=C grep -zEv -e "$pattern"`, treats grep's 1 (nothing left) as success, and fails on anything else.
  `kc_repo_lines` uses it in place of its inline `grep -zEv`. Its place in the pipeline and `PIPESTATUS`' indexes stay.
  If the function adds a stage, recount the indexes. `kc_exclude_ok` stays the check before either use.
- Locals in these shared files get a `kc_`-style or otherwise unique name where a sourcer might read the same name in
  capitals (S6's SC2153 lesson). `shellcheck -x` runs over every sourcer in `tests/run.sh`'s list.

### The change list: `lib/kit-common.sh`

- `kc_changed_paths` gains a `-z` form for the kit's own use: the same records, raw, NUL-separated, sorted and unique
  under `LC_ALL=C` (`sort -zu`). The line form stays the default and stays byte-identical (R9). It keeps being "the only
  reader of git's path output for a change list" (K-21): the line form is the `-z` form with `\n` written for a
  newline, then the same `LC_ALL=C sort -u` as today. `kc_nul_paths` gets a NUL form the same way, or `kc_changed_paths
  -z` reads the diff records itself. The planner picks one, keeping one reader per git command.
- B-145 (R10, R11): both functions read under the C locale, through `local -x LC_ALL=C` as `kc_repo_lines` does, or
  with the read loop in a subshell. Whichever is used, a test shows that the caller's `LC_ALL` is unchanged in each of
  three cases: unset, `C` and a UTF-8 locale (R11). git's stderr stays visible.
- `kc_repo_changed` (R7): `kc_changed_paths "$root" -z "${args[@]}" | kc_exclude_z "$ex"`, with every stage's status
  checked (capture first, or `PIPESTATUS`). Then write `\n` for each newline, then the same final `sort -u` as today, so
  the order is 0.8.3's (R9). Keep the name and the `<repo> <cfgroot>` arguments (R14). `kit_changed_source` stays as it is.

### What's printed: `lib/kit-common.sh`, `hooks/kit-require-verify.sh`, `lib/verify/diff.sh`

- One function, say `kc_print_path`, prints its argument with each byte 0x01 to 0x1f and 0x7f written as `\xHH` (R12),
  under `LC_ALL=C`, so a multibyte character is left as it is. It never touches a backslash, so `\n` stays.
- The Stop hook: `head -n 5 <<<"$changed"` goes through it before the `  - ` prefix. The decision before it uses the
  exact list (R13).
- `agent-verify diff`: the places that put `$f` into `attn` (risk and vendored lines) and `removed`, and the untested
  lines, print through it. `risk_label`, `kit_vendored` and `kit_protected_test` get the exact name. Where the escape goes
  (in `diff_collect` or `diff_render`) is the planner's choice. Either way the locked R23 comparison (0.8.1's
  `diff_collect` in a copy of the core, plain names only) still matches (R14).

## State machine

None: no new states. The gate's decision table is unchanged apart from R1. A workspace with no repo, or a failed repo
list, now has no fingerprint, so the gate blocks a change (when there is one) and verify FAILs, where both used to pass
with the fixed hash.

## Failure modes

- A killed or failed stage in either pipeline leaves no fingerprint, or no change list, and every caller already treats
  that as a refusal (the gate fails closed, verify FAILs at "changed files"). Nothing here turns a failure into a pass.
- An empty workspace (no repo cloned yet) now fails verify with "no fingerprint". The gate still passes it while
  nothing changed, because `kit_changed_source` lists nothing. This goes in the release notes.
- A pattern `kc_exclude_ok` refuses still refuses both the list and the fingerprint, as today.

## Security and privacy

- B-162 is a code-injection hole in a hook's input: the directory name is attacker-shaped data in a shared workspace.
  R4 removes interpretation altogether rather than escaping for `sed`.
- B-146: an escape sequence in a file name can rewrite the terminal an agent's or the user's output goes to. Escaping
  at print keeps the decision exact and the screen honest.
- No production action. Nothing here needs a deploy, a hosted database or an environment variable.

## Formal model

None. The properties (R5, R6, R8, R9, R11, R13) are byte-level, and generated names in tests check them better than a
model would.

## Locked edits

One, under D-3 A: `tests/test-verify-diff-paths-0-8-2.sh:122` (plan.md, Locked edits needed). D-2 A avoids the
other the recount found. The planner recounted against every test file on HEAD, and especially `tests/test-changed-paths-0-8-2.sh`
(R23's put-back of `kc_repo_changed` and `diff_collect`, R24's list), `tests/test-fingerprint-0-8-3.sh` (R8's list in
C, R7a's caller state), `tests/test-fingerprint-callers-0-8-3.sh`, `tests/test-kit-common.sh` (`kc_repos`),
`tests/test-kit-stop-gate*.sh` (the message's lines) and `tests/test-core-0-8-[23]-review-r*.sh`. If the recount finds
one, it becomes a decision at this check-in, not a night's edit.
