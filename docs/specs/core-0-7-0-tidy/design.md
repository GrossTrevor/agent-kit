# core-0-7-0-tidy: design

No data model, no migration, no API: one read-only command, one health line, one rules section. No adapter key, so
ADAPTER.md, MIGRATION.md's "New adapter keys" and the kit-info key fixtures don't change.

## 1. Where the code goes

| file | change |
|---|---|
| `lib/tidy.sh` (new) | everything `tidy` computes: the entry walk per repo, ages, what holds a branch, verdicts, the listing, the script, the sessions read. Sourced by `bin/kit-info` only. |
| `bin/kit-info` | `tidy` in the dispatch (`kc_trust_prime_here` first, as `bug-report` does), its header lines, the `--help` range (`3,<last>`), and in `cmd_health` one call per repo to `tidy_health_count` (R15). |
| `rules/CORE-RULES.md` | `## Background work`, after `## Status` (R16). |
| `AGENTS.md` | the kit-info range in the help-range list; one line under "Rules for changes" or a short note: `kit-info tidy` is read-only, and its script is the user's. |
| `tests/test-kit-info-tidy*.sh` (new) | see tasks.md. Each puts its own `claude` stub first on PATH; the locked `tests/stub-claude.sh` is untouched. |

`lib/tidy.sh` reuses `kc_repos`, `kc_main`, `kc_multi`, `kc_repo_name` and `kc_worktrees` (`lib/common.sh`), and the
base resolution the core already uses per repo (`base_branch <repo> <main>`, `lib/common.sh:302`, as Hawthorne's
`hw_base_of` calls it). It
doesn't share code with `hw_cleanup_lines` (`lib/hawthorne/report.sh`): that one reads a run file, and leaving it
alone keeps the morning-actions fixture still.

## 2. The walk (R1 to R4)

Per repo, all reads, every git call `git --no-optional-locks -C <repo> …`:
1. `git worktree list --porcelain -z` through `kc_worktrees`-style parsing with the exit sentinel (AGENTS.md Traps:
   no `while … < <(cmd)` that hides a failure). Per entry: path, `HEAD` sha, branch or detached, `locked [<reason>]`,
   `prunable`. The first entry is the main checkout: never a candidate.
2. The per-worktree git dir: `git -C <wt> rev-parse --git-dir` (absolute). Age = now − max(mtime of `HEAD`, `index`),
   by `stat -c %Y`. A missing `index` (a fresh `--no-checkout` worktree) counts as `HEAD` alone.
3. Dirty: `git --no-optional-locks -C <wt> status --porcelain -z --untracked-files=all`; the first three names, then
   `...`.
4. Branches: `git for-each-ref --format='%(refname:short)%09%(objectname)%09%(committerdate:unix)' refs/heads/`,
   filtered to `worktree-*`, `<BRANCH_PREFIX>*` and the branches the worktree list names, minus the base.
5. Holders, in R2's order: `merge-base --is-ancestor <tip> <holder>` against the base, then each
   `refs/remotes/*/<base>`, then each other `<BRANCH_PREFIX>*` branch, sorted by name so the output is stable.
6. "This checkout": `git rev-parse --show-toplevel` of `$PWD` and its branch, compared by `realpath`.

`now` comes from `KIT_TIDY_NOW` (epoch seconds) when set, else `date +%s`, so tests fix the clock as kit-status's
`KIT_STATUS_NOW` does. It's a test hook, not an adapter key.

## 3. Verdicts (the state table)

An entry's verdict is a pure function of its facts; tests enumerate it.

| kind | stale | held | dirty | locked | prunable | this checkout | verdict |
|---|---|---|---|---|---|---|---|
| worktree | yes | yes | no | no | no | no | `clean up` (remove) |
| worktree | any | any | any | any | yes | no | `clean up` (prune), listed as prunable |
| worktree | otherwise | | | | | | `kept:` + each reason |
| branch | yes | yes | — | — | — | no, and no kept worktree has it | `clean up` (delete) |
| branch | otherwise | | | | | | `kept:` + each reason (`checked out in a kept worktree` is one) |
| session | yes | — | — | — | — | — | listed stale; a `#` comment in the script, never a command |

## 4. The script (R8 to R10)

```bash
#!/usr/bin/env bash
set -euo pipefail
# kit-info tidy --script, <date>, --days 7: removes the merged, idle, clean worktrees and branches it listed.
# Success: it ends with "Done.", and kit-info tidy lists none of them.
del_branch() {  # del_branch <repo> <branch> <sha>: deletes it only while it's still at <sha>
  local now; now=$(git -C "$1" rev-parse --verify -q "refs/heads/$2") || { echo "$2 is already gone in $1"; return 0; }
  [[ "$now" == "$3" ]] || { echo "STOP: $2 in $1 moved from $3 to $now since kit-info tidy listed it" >&2; exit 1; }
  git -C "$1" branch -D -- "$2"
}
rm_worktree() {  # rm_worktree <repo> <path> <sha>: removes it only while its HEAD is still at <sha>
  local now="" f p=""; local -a wl=()
  if [[ -e "$2" ]]; then
    now=$(git -C "$2" rev-parse --verify -q HEAD) || { echo "STOP: can't read the HEAD of $2 in $1" >&2; exit 1; }
  else  # no directory: the HEAD git still records for it, which the prune after this would drop
    mapfile -t -d '' wl < <(git -C "$1" worktree list --porcelain -z; printf '@@exit %d\0' $?)
    [[ "${wl[${#wl[@]}-1]:-}" == "@@exit 0" ]] || { echo "STOP: can't list the worktrees of $1" >&2; exit 1; }
    for f in "${wl[@]}"; do
      case $f in 'worktree '*) p=${f#worktree } ;; 'HEAD '*) [[ "$p" == "$2" ]] && now=${f#HEAD } ;; esac
    done
    [[ -z "$now" || "$now" == "$3" ]] && { echo "$2 is already gone in $1"; return 0; }
  fi
  [[ "$now" == "$3" ]] || { echo "STOP: worktree $2 in $1 moved from $3 to $now since kit-info tidy listed it" >&2; exit 1; }
  git -C "$1" worktree remove "$2"
}
echo "Removing worktree .claude/worktrees/x in /abs/repo"
rm_worktree /abs/repo /abs/repo/.claude/worktrees/x 0123abcd…
echo "Pruning worktrees in /abs/repo"
git -C /abs/repo worktree prune
echo "Deleting branch worktree-x in /abs/repo"
del_branch /abs/repo worktree-x 0123abcd…
# stale session 3b46 (failed, 12 days): claude rm 3b46
echo "Done."
```
The two helpers are the script's only functions (D-6 A added `rm_worktree`, defined only when a line uses it);
everything else is one command a line with its `echo`. `rm_worktree` removes a worktree only while its HEAD is the
commit the listing saw (R9), and stops otherwise. With the directory missing, it reads the HEAD git still records for
it, because the prune after it would drop that record; it says "already gone" only when that HEAD is the listed one
or no record is left. A HEAD moved away and back again passes the check (a known limit). `git worktree remove` without `--force`
refuses a worktree that became dirty or locked after the listing, and `set -e` stops the script there. `branch -D`
refuses a branch checked out anywhere, and `del_branch` refuses one that moved (R9).

## 5. Sessions (R7, D-1 A)

`timeout 20 claude agents --json --all --cwd <root>`, stdout captured whole, then `jq -e 'type == "array" and
all(.[]; type == "object")'`. Fields read: `id`, `name`, `state`, `startedAt` (ISO 8601 or epoch milliseconds: both
parsed; anything else ages as `?` and is never stale). `cwd` and `sessionId` aren't printed. stderr goes to
`/dev/null`; a non-zero exit, a timeout (exit 124) or bad JSON prints `sessions: not checked: <why>` with the reason
in one of four fixed phrasings, never the raw output. `--no-sessions` skips the call. In the sandbox Claude Code's
daemon directory is unreadable, so `claude agents` may report fewer sessions than run; the listing says where its
sessions come from in its header line, so a short list reads as what it is.

## 6. Health (R15)

`tidy_health_count <repo>` runs steps 1, 2, 3 and 5 for worktrees only (no branches, no sessions) with a 7-day
threshold, and prints the count. `cmd_health` prints the WARN line when the count is positive, and nothing otherwise.
A failure to read the repo prints nothing here: health's own repo checks already FAIL on an unreadable repo.

## 7. The rule (R16, D-2 A)

Four bullets under `## Background work`, worded like the rest of CORE-RULES (imperative, no tool internals beyond
"Monitor"), naming `kit-info tidy --script`. CORE-RULES isn't rendered into the pinned sums, and the locked
`tests/test-hawthorne-session-env.sh` only checks that `## Unattended runs` stays after `## Decision briefs`, which a
section after `## Status` keeps.

## State machine

Entries have no lifecycle the core tracks: `tidy` keeps no state between runs. The one sequence that matters is the
user's: listing → script saved → script run, with the repo free to change in between. Section 4's guards cover each
change: a worktree that got dirty or locked (remove refuses), a worktree whose HEAD moved (`rm_worktree` stops,
D-6 A), a branch that moved (`del_branch` stops), a branch checked out again (`branch -D` refuses), a worktree
already gone (`rm_worktree` stops if the HEAD git records for it moved, otherwise says so and goes on; the prune
drops its record). Ignored files are the exception: they
don't make a worktree dirty, and remove deletes them (D-7, deferred: a known limit).

## Authorization

Read-only for everyone: agents and leads may run `kit-info tidy` and `--script` (it's in no forbidden list and writes
nothing), and only the user runs the script, as CORE-RULES already says of every action script. Hawthorne's guard
needs no change: the script's commands run in the user's shell, not a run's.

## Failure modes

| failure | behaviour |
|---|---|
| a repo's worktree list or refs can't be read | that repo prints `cannot read: <why>; the script leaves it out`; exit 1 (R6) |
| a worktree's git dir or index can't be stat'ed | its age is `?`; never stale, so never cleaned |
| `claude` missing, failing, slow or printing junk | `sessions: not checked: <why>` (R7); exit unaffected |
| a name with spaces, quotes or a newline | `printf %q` in the script; the listing prints it quoted the same way |
| `noglob` or a dotfile name | nothing globs: every list comes from git (AGENTS.md Traps) |
| `pipefail` with an early-exit reader | outputs captured first, then filtered (AGENTS.md Traps) |
| a squash-merged branch | reads `unmerged`, so kept: errs on keeping (R2, a known limit) |

## Security and privacy

- Never reads `~/.claude/` (a job's state holds a session credential); only `claude agents --json`'s fields, and
  only four of them are printed.
- Prints paths and branch names, which are local; no network call, no notifier.
- Writes nothing, so it can't leak anything to disk; the user decides where the script goes.

## Production actions

None. Nothing here deploys, migrates or needs an env var or a setting.

## Formal model

None. `tidy` holds no state and runs no concurrent steps; the listing-to-script race is bounded by git's own refusals
and `del_branch`'s compare (section 4), which the R12 property test exercises by moving a branch between listing and
running.
