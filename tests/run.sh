#!/usr/bin/env bash
# Every core test: each tests/test-*.sh, then shellcheck on every script when it's on PATH. A kit runs this after
# syncing the core (tools/sync-core.sh) and in its own checks. Prints node-test style totals.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
pass=0 fail=0
for t in tests/test-*.sh; do
  if out=$("$t" 2>&1); then pass=$((pass + 1)); echo "ok - $t ($(grep -E '^# tests' <<<"$out" | tail -n1 | sed 's/# //'))"
  else fail=$((fail + 1)); echo "not ok - $t"; grep -E -A12 '^not ok' <<<"$out" | head -n 60 | sed 's/^/    /'; tail -n 3 <<<"$out" | sed 's/^/    /'; fi
done
mapfile -t scripts < <({ ls bin/*; ls lib/*.sh lib/*/*.sh hooks/*.sh tests/*.sh tools/*.sh tests/mocks/*/kit/*.sh tests/mocks/*/bin/* 2>/dev/null; } | sort -u)
if command -v shellcheck >/dev/null; then
  if out=$(shellcheck -x -S style "${scripts[@]}" 2>&1); then pass=$((pass + 1)); echo "ok - shellcheck (${#scripts[@]} files)"
  else fail=$((fail + 1)); echo "not ok - shellcheck"; printf "%s\n" "$out" | head -n 60 | sed "s/^/    /"; fi
else
  echo "# shellcheck isn't on PATH: NOT RUN"
fi
echo "# tests $((pass + fail))"
echo "# pass $pass"
echo "# fail $fail"
(( fail == 0 ))
