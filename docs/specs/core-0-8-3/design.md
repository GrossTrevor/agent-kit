# core-0-8-3: design

Two fixes and a release: one spec, one branch. No adapter key, command, flag, default, hook file or installer change.
Both holes sit in how `FINGERPRINT_EXCLUDE` is applied, so one task fixes them together.

The approach was tried in a scratch clone of `ae0be48` on 2026-12-16: every probe in requirements.md's table came out as
expected, and the core repo's own fingerprint didn't change. The prototype was T1's code without T2's. 133 related
locked test files pass on it, every locked test T1 and T2 name included. `tests/test-kit-rules.sh` failed one
process-count case while six tests ran at once, and passes alone, as it does on main.

## One check on the pattern: `kc_exclude_ok` (R1, R3)
In `lib/common.sh`, which the hook, `agent-verify`, `kit-info`, `kit-status` and `hawthorne` all load:

```
kc_exclude_ok <pattern>:  0 when the pattern is usable; else 1, with the reason on stderr
  printf '\n' | LC_ALL=C grep -Eq -e <pattern>:  exit 1 is usable; 0 "matches the empty string"; above 1 "isn't valid"
```

- It is the test `kit-info health` already makes on `TEST_EVIDENCE_EXTRA` entries (`bin/kit-info:271`).
- A pattern that matches the empty string and has no anchors matches every path. `^$` is the exception: it excludes
  nothing today and is refused too. It has no use, and telling it apart would need a second rule.
- `kc_repo_changed` calls it after its "nothing changed" return and before its `grep`, so R4 holds.
- The Stop hook isn't edited. `kit_changed_source` returns 1, so the hook refuses as it does for an invalid pattern. Its
  stderr isn't redirected, so the reason prints above "couldn't list the changed source … kit-info health" (R2).
- `cmd_health` adds one `hline FAIL adapter` line from it. The installer already stops on those.

## The fingerprint: all the files or nothing (R5, R6, R8, R9)
`kc_repo_lines` in `lib/common.sh`:

- Runs under `local -x LC_ALL=C`, not just its `grep`: bash's own `read` in `regular_files_z` can drop a control byte
  after an invalid UTF-8 byte in a UTF-8 locale (the fault in B-145), and the file would then be missed. `-x` matters,
  because a plain `local` isn't exported when the caller's environment has no `LC_ALL`.
- Passes the pattern with `-e`, so one that starts with `-` isn't read as an option. `kc_repo_changed`'s `grep` needs the
  same: `kc_exclude_ok` calls `-e.` usable, and without `-e` it empties the change list.
- `regular_files_z` prints a name that starts with `-` as `./<name>`, so `sha256sum` doesn't read it as an option, which
  makes it refuse the whole batch. `sha256sum --` isn't enough, because `-` alone still means stdin. Only those names
  get the prefix: on every name it would move every stamp (R9).
- Reads `PIPESTATUS`: `git ls-files` must exit 0, `grep` at most 1, and `xargs` 0 or 123. `xargs` exits 123 when a
  `sha256sum` call fails, as an unreadable file makes it, which stays as it is (Out of scope). Any other status means it
  couldn't run the hashing (review round 1).

`kc_repo_fingerprint` and `kit_fingerprint` hash through a `pipefail` pipeline and print the hash only if it succeeded.
The lines are never captured in a variable first, because bash can lose bytes from such names there. In a workspace, a
failing repo ends the loop with a failure, and `sed` gets `LC_ALL=C` too.

**The contract changes.** Today `kit_fingerprint` "can exit 1 with the right hash on stdout", and two comments say so
(`lib/kit-common.sh:149`, `lib/verify/evidence.sh:101`). With R6 the exit status and the output agree, so both comments
are corrected in T1.

## Callers when there is no fingerprint (R7)

| caller | today | change |
|---|---|---|
| `kit_stamp_write`, `kit_trusted_stamp_write`, `kit_stamp_ok`, `hooks/kit-record-verify.sh` | need 64 hex digits | none |
| `lib/verify/evidence.sh:102`, `lib/verify/diff.sh:66` | need 64 hex digits | none |
| `lib/hawthorne/run.sh:285` (preflight) | writes whatever it gets | compute it before `bad` is tested; no fingerprint is a `check bad` |
| `lib/hawthorne/run.sh:440` (init) | compares two strings | refuse when there is no fingerprint |
| `lib/status/check.sh:243`, `:291` | compare with the stamp's text | no fingerprint never counts as a match |

Without the last two rows the fix would open a new hole: an empty fingerprint compared with an empty recorded one is
"equal".

## Failure modes
- The dangerous error is an empty or partial list read as "everything", so every doubt ends with no fingerprint, and no
  fingerprint matches nothing.
- The price is refusals where 0.8.2 went on. A kit with such a pattern gets no pass from `agent-verify` and no reinstall
  until it fixes the line. MIGRATION.md says how (R12).
- A checkout where `git ls-files` fails now fails verify. 0.8.2 stamped the hash of no input.

## Security and privacy
This closes two ways past the Stop gate. An agent can't edit the adapter of an installed kit, but a kit's author could
ship such a pattern by mistake, and a file name is anyone's to choose. No secrets, network access or new permissions.
The refusal doesn't print the pattern or any file name.

## User actions
None during the work. At the end: the push, the PR, the merge, the tag, and syncing the release into a kit. The lead
gives each as a copy-ready step.

## Formal model
None: no states and no concurrency. R8 to R10 are property tests.
