#!/usr/bin/env bash
# Every check of this repo: each tests/test-*.sh. mock-verify runs it.
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 2
bad=0
for t in tests/test-*.sh; do
  if bash "$t"; then echo "ok - $t"; else echo "not ok - $t"; bad=1; fi
done
exit "$bad"
