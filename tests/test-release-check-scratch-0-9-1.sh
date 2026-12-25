#!/usr/bin/env bash
# release-check's scratch directory has no dot of its own (core-0-9-1 R11, B-274).
# Runs only the script's own mktemp line: the whole script takes about 40 minutes and builds a release.
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

line=$(grep -E '^[[:space:]]*S=\$\(mktemp ' "$CORE/tools/release-check.sh")
n=$(grep -c . <<<"$line")
eq "release-check.sh has exactly one S=\$(mktemp ...) line" "$n" 1
if [[ $n != 1 ]]; then finish; exit 1; fi

scratch() { run env TMPDIR="$1" bash -c "$line"$'\nprintf "%s\\n" "$S"'; }  # scratch <TMPDIR>: $out is the directory made

# Only the basename is checked: $WORK, from a bare mktemp, has a dot itself.
for t in plain with.dot; do
  mkdir "$WORK/$t"
  scratch "$WORK/$t"; made=$out
  code "TMPDIR $t: the line succeeds" 0
  if [[ -n $made && -d $made ]]; then ok; else bad "TMPDIR $t: the directory exists"; fi
  eq "TMPDIR $t: it sits directly in TMPDIR" "${made%/*}" "$WORK/$t"
  out=${made##*/}
  has "TMPDIR $t: its own name has no dot" '^release-check-[A-Za-z0-9]+$'
done

# Without this, a child that hid mktemp's failure would pass the exit checks above for the wrong reason.
scratch "$WORK/missing"
code "a TMPDIR that doesn't exist: the line fails" 1
has "a TMPDIR that doesn't exist: it says why" '^release-check: FAIL setup: no scratch directory$'

finish
