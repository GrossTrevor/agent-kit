#!/usr/bin/env bash
# release-0-9-0 T2 (R1, R6): VERSION is 0.9.0 and MIGRATION.md's placeholder line is gone. Run from the repo root.
# The locked tests in T2's verify line check the rest. Kept in a script so the verify line is plain commands.
set -uo pipefail
root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
bad=0
ver=$(cat VERSION) || exit 2
if [[ "$ver" == 0.9.0 ]]; then echo "ok VERSION is 0.9.0"; else echo "not ok VERSION is '$ver', wanted 0.9.0"; bad=1; fi
mig=$(cat MIGRATION.md) || exit 2
if [[ "$mig" == *'Stage S9 completes this section.'* ]]; then
  echo "not ok MIGRATION.md still says 'Stage S9 completes this section.'"; bad=1
else
  echo "ok MIGRATION.md's placeholder line is gone"
fi
exit "$bad"
