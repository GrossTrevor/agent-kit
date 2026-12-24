#!/usr/bin/env bash
# release-0-9-0 T1 (R12): every test file that names docs/specs passes, or skips, in a copy of the core without
# docs/specs/, as a kit's vendored core/ is. Run from the repo root; takes 60 to 80 minutes, so start it in the
# background. Kept in a script so the task's verify line is one plain command a run's overlay can allow.
# Prints one "not ok <file>" per failure, then "vendored-check: <n> files, <failed> failed, logs in <dir>".
set -uo pipefail
root=$(git rev-parse --show-toplevel) || { echo "vendored-check: not in a git checkout" >&2; exit 2; }
cd "$root" || exit 2
work=$(mktemp -d "${TMPDIR:-/tmp}/vendored-check.XXXXXX") || { echo "vendored-check: no scratch directory" >&2; exit 2; }
copy="$work/core" logs="$work/logs"
mkdir -p "$copy" "$logs" || exit 2
archive=$(git archive HEAD | tar -x -C "$copy" 2>&1; echo "rc=${PIPESTATUS[0]}${PIPESTATUS[1]}")
[[ "$archive" == *"rc=00" ]] || { echo "vendored-check: git archive failed: $archive" >&2; exit 2; }
[[ ! -e "$copy/docs/specs" ]] || { echo "vendored-check: the copy still has docs/specs" >&2; exit 2; }
# Inside a git checkout the tests would take the repo's path, not the vendored one (release-0-6-2 plan, attention 2).
if git -C "$copy" rev-parse --show-toplevel >/dev/null 2>&1; then
  echo "vendored-check: $copy is inside a git checkout; set TMPDIR outside one" >&2; exit 2
fi
# find, not a glob: a glob skips nothing here, but noglob would turn it off (AGENTS.md, Traps).
list=$(cd "$copy" && find tests -maxdepth 1 -type f -name 'test-*.sh' -print0 | xargs -0 grep -l 'docs/specs' | sort) \
  || { echo "vendored-check: could not list the test files" >&2; exit 2; }
n=0 fails=0
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  n=$((n + 1))
  if ! (cd "$copy" && bash "$f") >"$logs/${f#tests/}.log" 2>&1; then
    echo "not ok $f"
    fails=$((fails + 1))
  fi
done <<<"$list"
echo "vendored-check: $n files, $fails failed, logs in $logs"
# The plan counted 164 such files on 2026-12-24; fewer means the list itself went wrong.
[[ "$n" -ge 164 && "$fails" -eq 0 ]]
