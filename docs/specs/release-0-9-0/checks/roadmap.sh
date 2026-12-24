#!/usr/bin/env bash
# release-0-9-0 T3 (R10): the twelve v0.9.0 rows of docs/specs/roadmap-1-0/tasks.md are ticked, each naming the spec it
# landed in just before its (B-<n>), and no row under ## v0.9.0 is open. Run from the repo root. Kept in a script so
# the task's verify line is plain commands.
set -uo pipefail
root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
s=$(awk '/^## v0.9.0/,/^## v0.10.0/' docs/specs/roadmap-1-0/tasks.md) || exit 2
[[ -n "$s" ]] || { echo "not ok no ## v0.9.0 section"; exit 1; }
bad=0
ticked=$(grep -cE '^- \[x\] .*: core 0\.9\.0, (core-0-9-0-[a-z]+|release-0-9-0) \(B-[0-9]+\)$' <<<"$s")
if [[ "$ticked" == 12 ]]; then echo "ok 12 ticked rows"; else echo "not ok $ticked ticked rows, wanted 12"; bad=1; fi
open=$(grep -c '^- \[ \]' <<<"$s")
if [[ "$open" == 0 ]]; then echo "ok no open row"; else echo "not ok $open open rows"; bad=1; fi
for p in REL-0.9.0:release-0-9-0 C-31:core-0-9-0-overlay C-33:core-0-9-0-overlay C-44:core-0-9-0-overlay \
  C-32:core-0-9-0-approve C-39:core-0-9-0-approve C-34:core-0-9-0-report IA-7:core-0-9-0-metrics \
  IB-10:core-0-9-0-metrics K-11:core-0-9-0-notify FB-5:core-0-9-0-notify IA-14:core-0-9-0-notify; do
  id=${p%%:*} spec=${p#*:}
  if grep -qE "^- \[x\] ${id//./\\.} .*: core 0\.9\.0, ${spec} \(B-[0-9]+\)$" <<<"$s"; then
    echo "ok $id names $spec"
  else
    echo "not ok $id isn't ticked naming $spec"; bad=1
  fi
done
exit "$bad"
