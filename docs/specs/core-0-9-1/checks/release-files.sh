#!/usr/bin/env bash
# core-0-9-1 T3 (R13-R15): VERSION, the CHANGELOG entry with its test files, the MIGRATION section, and an adapter
# interface equal to v0.9.0's. The locked tests in T3's verify line check the rest. Kept in a script so that line is
# plain commands.
set -uo pipefail
root=$(git rev-parse --show-toplevel) || exit 2
cd "$root" || exit 2
bad=0
no() { echo "not ok $1"; bad=1; }

ver=$(cat VERSION) || exit 2
m="VERSION is 0.9.1 (it is '$ver')"
if [[ "$ver" == 0.9.1 ]]; then echo "ok $m"; else no "$m"; fi

entry=$(awk '/^## /{n++} n == 1' CHANGELOG.md) || exit 2
head=${entry%%$'\n'*}
m="CHANGELOG's first heading is 0.9.1's (it is '$head')"
if [[ "$head" =~ ^'## 0.9.1 ('[0-9]{4}-[0-9]{2}-[0-9]{2}')'$ ]]; then echo "ok $m"; else no "$m"; fi

mig=$(grep -c '^## 0\.9\.0 to 0\.9\.1$' MIGRATION.md)
m="MIGRATION.md has one '## 0.9.0 to 0.9.1' (it has $mig)"
if [[ "$mig" == 1 ]]; then echo "ok $m"; else no "$m"; fi

tests=$(git diff --name-only v0.9.0 HEAD -- tests/) || exit 2
m="the diff against v0.9.0 names test files"
if [[ -n "$tests" ]]; then echo "ok $m"; else no "$m"; fi
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  m="the 0.9.1 entry names $f"
  if [[ "$entry" == *"$f"* ]]; then echo "ok $m"; else no "$m"; fi
done <<<"$tests" || exit 2

iface() {  # iface <adapter.sh>: every key and function entry, whole, one a line
  # shellcheck disable=SC2016  # expands in the child bash
  env -u KIT_ADAPTER -u KIT_DIR bash -c '
    . "$1" || exit 2
    (( ${#KA_KEYS[@]} > 0 && ${#KA_FUNCTIONS[@]} > 0 )) || exit 2
    printf "key %s\n" "${KA_KEYS[@]}"; printf "function %s\n" "${KA_FUNCTIONS[@]}"' _ "$1"
}
work=$(mktemp -d "${TMPDIR:-/tmp}/release-files-XXXXXX") || exit 2
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/lib" || exit 2
# All of v0.9.0's lib/ and its VERSION: adapter.sh reads both.
git archive v0.9.0 lib VERSION | tar -x -C "$work" || exit 2
now=$(iface "$root/lib/adapter.sh") || { echo "not ok can't read lib/adapter.sh's keys"; exit 1; }
old=$(iface "$work/lib/adapter.sh") || { echo "not ok can't read v0.9.0's keys"; exit 1; }
m="KA_KEYS and KA_FUNCTIONS equal v0.9.0's"
if [[ "$now" == "$old" ]]; then echo "ok $m"; else no "$m"; fi
exit "$bad"
