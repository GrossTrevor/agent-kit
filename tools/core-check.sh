#!/usr/bin/env bash
# core-check.sh — fail if a vendored core differs from its MANIFEST: a file edited, added or removed by hand.
# The core is replaced wholesale by sync-core.sh and never edited in place; a change belongs upstream, in a release.
# Usage: core-check.sh [<core dir>]   (default: the core this script is in). Exit 0 matches, 1 differs, 2 usage.
set -uo pipefail
dir=${1:-"$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.."}
dir=$(cd "$dir" 2>/dev/null && pwd) || { echo "core-check: no such directory: ${1:-}" >&2; exit 2; }
[[ -f "$dir/MANIFEST" ]] || { echo "core-check: $dir has no MANIFEST: it isn't a released core (tools/sync-core.sh vendors one)" >&2; exit 2; }
cd "$dir" || exit 2
bad=0
while IFS= read -r line; do
  printf '%s\n' "$line" | sha256sum -c --quiet --status 2>/dev/null || { echo "changed or missing: ${line#*  }"; bad=1; }
done < MANIFEST
extra=$(comm -13 <(sed 's/^[0-9a-f]*  //' MANIFEST | LC_ALL=C sort) <(find . -type f ! -name MANIFEST | sed 's|^\./||' | LC_ALL=C sort))
if [[ -n "$extra" ]]; then while IFS= read -r f; do echo "not in the release: $f"; done <<<"$extra"; bad=1; fi
lock="$dir/../core.lock"
if [[ -f "$lock" ]]; then
  want=$(sed -n 's/^version=//p' "$lock")
  [[ "$want" == "$(cat VERSION 2>/dev/null)" ]] || { echo "core.lock pins $want, but core/ holds $(cat VERSION 2>/dev/null)"; bad=1; }
fi
if (( bad )); then
  echo "core-check: FAIL. $dir isn't agent-kit-core $(cat VERSION 2>/dev/null) as released. Don't edit the core in place: sync a release (tools/sync-core.sh)."
  exit 1
fi
echo "core-check: ok, agent-kit-core $(cat VERSION) matches its MANIFEST ($(wc -l < MANIFEST | tr -d ' ') files)"
