#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-status T20, review round 1 (docs item D2): R28 names the tokens bug-report writes. The home directory
# becomes [path], as does the core's own directory, which R28's token set covers; no [home] or [core] token appears.
# On both mocks. Synthetic data only. No literal run of twelve digits. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset IDENTIFIER_PATTERNS HAWTHORNE_NOTIFY
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }

for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
printf '#!/bin/sh\necho hostsynth\n' > "$WORK/bin/hostname"; chmod +x "$WORK/bin/hostname"
export USER=usersynth LOGNAME=usersynth HOSTNAME=hostsynth
export HOME="$WORK/homesynth"; mkdir -p "$HOME"
CORE_REAL=$(cd "$CORE" && pwd -P)

hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not contain $2)"; else ok; fi; }
latest() { find "$1/.agent/bug-reports" -maxdepth 1 -type f 2>/dev/null | sort | tail -n 1; }

for m in web workspace; do
  case $m in
    web) export KIT_ADAPTER="$WEB_A"; top="$WORK/r28-web"; new_git "$top"; repo=$top; conf="$top/.kit/mock.conf" ;;
    workspace) export KIT_ADAPTER="$WS_A"; top="$WORK/r28-ws"; mkdir -p "$top/src"; new_git "$top/src/pkgsynth"; repo="$top/src/pkgsynth"; conf="$top/.wskit/kit.conf" ;;
  esac
  mkdir -p "$(dirname "$conf")"; printf 'BASE_BRANCH=main\n' > "$conf"
  printf 'error: cannot read %s/notes/x.txt\nsee %s/bin/kit-info line 9\n' "$HOME" "$CORE_REAL" > "$WORK/out-$m.txt"
  out=$(cd "$repo" && "$KI" bug-report --cmd 'make' --output-file "$WORK/out-$m.txt" 2>&1); rc=$?
  (( SHOW )) && printf '\n$ (%s) bug-report\n%s\n' "$m" "$out"
  code "$m: bug-report exits 0" 0
  f=$(latest "$repo")
  if [[ -z "$f" ]]; then out="no report"; bad "$m: a report was written"; continue; fi
  out=$(cat "$f")
  hasntF "$m: the home directory isn't in the report" "$HOME"
  hasntF "$m: the core's directory isn't in the report" "$CORE_REAL"
  hasnt "$m: no [home] token (R28 says [path])" '\[home\]'
  hasnt "$m: no [core] token (R28's tokens are [host], [user], [path] and [repo])" '\[core\]'
  has "$m: the [path] token is there" '\[path\]'
done
finish
