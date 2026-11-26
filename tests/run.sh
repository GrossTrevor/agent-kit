#!/usr/bin/env bash
# Every core test: each tests/test-*.sh, then shellcheck on every script when it's on PATH. A kit runs this after
# syncing the core (tools/sync-core.sh) and in its own checks. Prints node-test style totals.
# TEST_JOBS: how many test files run at once (default: the machine's core count; 1 runs them one after another, as
# before 0.4.0). Files that measure the machine itself run alone, after the rest (campaign core-0-4-0 D-5 A).
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
jobs=${TEST_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "TEST_JOBS must be a whole number from 1, not '$jobs'" >&2; exit 2; }
(( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 3) )) || jobs=1  # wait -n is bash 4.3+
# Run alone: test-kit-rules.sh counts processes by the PID counter (R40), and test-tools-check.sh times a probe.
alone=" tests/test-kit-rules.sh tests/test-tools-check.sh "
res=$(mktemp -d) || exit 2
trap 'rm -rf "$res"' EXIT
running=0
spawn() {  # spawn <id> <cmd...>: runs it in the background, at most $jobs at once; output and exit code go to $res/<id>
  local id=$1; shift
  if (( running >= jobs )); then wait -n; running=$((running - 1)); fi
  { "$@" > "$res/$id.out" 2>&1; echo $? > "$res/$id.rc"; } &
  running=$((running + 1))
}
finish() { wait; running=0; }
rc_of() { local rc; rc=$(cat "$res/$1.rc" 2>/dev/null) && [[ -n "$rc" ]] && echo "$rc" || echo 1; }  # no file: it died

pass=0 fail=0
tests=(tests/test-*.sh)
for i in "${!tests[@]}"; do [[ "$alone" == *" ${tests[i]} "* ]] || spawn "t$i" "${tests[i]}"; done
finish
for i in "${!tests[@]}"; do [[ "$alone" == *" ${tests[i]} "* ]] && { "${tests[i]}" > "$res/t$i.out" 2>&1; echo $? > "$res/t$i.rc"; }; done
for i in "${!tests[@]}"; do
  t=${tests[i]} out=$(cat "$res/t$i.out" 2>/dev/null)
  if [[ "$(rc_of "t$i")" == 0 ]]; then pass=$((pass + 1)); echo "ok - $t ($(grep -E '^# tests' <<<"$out" | tail -n1 | sed 's/# //'))"
  else fail=$((fail + 1)); echo "not ok - $t"; grep -E -A12 '^not ok' <<<"$out" | head -n 60 | sed 's/^/    /'; tail -n 3 <<<"$out" | sed 's/^/    /'; fi
done
mapfile -t scripts < <({ ls bin/*; ls lib/*.sh lib/*/*.sh hooks/*.sh tests/*.sh tools/*.sh tests/mocks/*/kit/*.sh tests/mocks/*/bin/* 2>/dev/null; } | sort -u)
if command -v shellcheck >/dev/null; then
  # The same files and flags as one shellcheck call, split into $jobs slices that run at once.
  n=${#scripts[@]} per=$(( (${#scripts[@]} + jobs - 1) / jobs )) k=0
  for (( s = 0; s < n; s += per )); do spawn "sc$k" shellcheck -x -S style "${scripts[@]:s:per}"; k=$((k + 1)); done
  finish
  scrc=0 scout=""
  for (( j = 0; j < k; j++ )); do
    [[ "$(rc_of "sc$j")" == 0 ]] || scrc=1
    scout+=$(cat "$res/sc$j.out" 2>/dev/null)$'\n'
  done
  if (( scrc == 0 )); then pass=$((pass + 1)); echo "ok - shellcheck ($n files)"
  else fail=$((fail + 1)); echo "not ok - shellcheck"; printf "%s\n" "$scout" | head -n 60 | sed "s/^/    /"; fi
else
  echo "# shellcheck isn't on PATH: NOT RUN"
fi
echo "# tests $((pass + fail))"
echo "# pass $pass"
echo "# fail $fail"
(( fail == 0 ))
