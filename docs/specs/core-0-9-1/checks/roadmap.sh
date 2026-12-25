#!/usr/bin/env bash
# core-0-9-1 T3 (R16): the four v0.9.1 rows of docs/specs/roadmap-1-0/tasks.md are ticked, each naming core-0-9-1, and
# no row under ## v0.9.1 is open. Kept in a script so the task's verify line is plain commands.
set -uo pipefail
root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
s=$(awk '/^## /{p = ($0 == "## v0.9.1")} p' docs/specs/roadmap-1-0/tasks.md) || exit 2
[[ -n "$s" ]] || { echo "not ok no ## v0.9.1 section"; exit 1; }
bad=0
ticked=$(grep -c '^- \[x\] ' <<<"$s")
if [[ "$ticked" == 4 ]]; then echo "ok 4 ticked rows"; else echo "not ok $ticked ticked rows, wanted 4"; bad=1; fi
open=$(grep -c '^- \[ \]' <<<"$s")
if [[ "$open" == 0 ]]; then echo "ok no open row"; else echo "not ok $open open rows"; bad=1; fi
for p in K-24:B-119 K-25:B-115 K-26:B-274; do
  id=${p%%:*} b=${p#*:}
  if grep -qE "^- \[x\] $id .*: core 0\.9\.1, core-0-9-1 \($b\)$" <<<"$s"; then
    echo "ok $id names core-0-9-1 and $b"
  else
    echo "not ok $id isn't ticked naming core-0-9-1 and $b"; bad=1
  fi
done
if grep -qE '^- \[x\] REL-0\.9\.1 .*: core 0\.9\.1, core-0-9-1$' <<<"$s"; then
  echo "ok REL-0.9.1 names core-0-9-1"
else
  echo "not ok REL-0.9.1 isn't ticked naming core-0-9-1"; bad=1
fi
exit "$bad"
