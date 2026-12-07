#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-status T20, review round 1 (findings R1, R2, R8, R9): cases that failed before the fixes.
# - R1: names of the same length are each replaced (host, user, kit root and repo directory, all five characters), on
#   both mocks. The dedupe is by the literal's text, not its length.
# - R2: bug-report works where the last name it collects is short: a git repo where the kit isn't enabled (no kit
#   root), and a kit repo whose directory name has two characters, on both mocks.
# - R8: health's line for a notifier that isn't executable keeps 0.6.2's wording ("<path> isn't executable").
# - R9: piped output over 128 MiB keeps the last 256 KiB of the whole stream (the final line), and the cut note
#   gives the real size.
# Synthetic data only. No literal run of twelve digits. SHOW=1 prints each command's output.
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
printf '#!/bin/sh\necho hsyn1\n' > "$WORK/bin/hostname"; chmod +x "$WORK/bin/hostname"
export USER=ursyn LOGNAME=ursyn HOSTNAME=hsyn1   # five characters each

# latest <top>: the newest bug report under a top's .agent/bug-reports.
latest() { find "$1/.agent/bug-reports" -maxdepth 1 -type f 2>/dev/null | sort | tail -n 1; }
bug() { local d=$1; shift; out=$(cd "$d" && "$KI" bug-report "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ (in %s) bug-report %s\n%s\n' "$d" "$*" "$out"; fi; }

# ---- R1: same-length names ------------------------------------------------------------------------------------------
for m in web workspace; do
  case $m in
    web) export KIT_ADAPTER="$WEB_A"; top="$WORK/rtsyn"; new_git "$top"; repo=$top; conf="$top/.kit/mock.conf"; names="ursyn hsyn1 rtsyn" ;;
    workspace) export KIT_ADAPTER="$WS_A"; top="$WORK/rtsyn-ws"; mkdir -p "$top/src"; new_git "$top/src/pksyn"; repo="$top/src/pksyn"; conf="$top/.wskit/kit.conf"; names="ursyn hsyn1 pksyn" ;;
  esac
  mkdir -p "$(dirname "$conf")"; printf 'BASE_BRANCH=main\n' > "$conf"
  printf 'error: ursyn on hsyn1 could not open %s config\n' "$(basename "$repo")" > "$WORK/out-$m.txt"
  [[ $m == web ]] || printf 'also %s under %s\n' rtsyn "$(basename "$top")" >> "$WORK/out-$m.txt"
  bug "$repo" --cmd 'make' --output-file "$WORK/out-$m.txt"
  code "R1 $m: bug-report exits 0" 0
  f=$(latest "$repo")
  if [[ -z "$f" ]]; then out="no report"; bad "R1 $m: a report was written"; continue; fi
  out=$(cat "$f")
  for n in $names; do
    if grep -qF -- "$n" "$f"; then out=$(grep -nF -- "$n" "$f"); bad "R1 $m: '$n' is replaced although another name has its length"; else ok; fi
  done
  has "R1 $m: the user token is there" '\[user\]'
  has "R1 $m: the host token is there" '\[host\]'
  has "R1 $m: the repo token is there" '\[repo\]'
done

# ---- R2: a short last name, or no kit root --------------------------------------------------------------------------
export KIT_ADAPTER="$WEB_A"
export USER=ursynth LOGNAME=ursynth
plain="$WORK/plain-synth"; new_git "$plain"
bug "$plain" --cmd 'make' < /dev/null
code "R2 no kit: bug-report exits 0" 0
has "R2 no kit: it prints the wrote line" '^wrote .* replaced\)'
eq "R2 no kit: one report" "$(find "$plain/.agent/bug-reports" -type f 2>/dev/null | wc -l | tr -d ' ')" 1

export KIT_ADAPTER="$WEB_A"
q="$WORK/qa"; new_git "$q"; mkdir -p "$q/.kit"; printf 'BASE_BRANCH=main\n' > "$q/.kit/mock.conf"
bug "$q" --cmd 'make' < /dev/null
code "R2 web, two-character repo dir: exits 0" 0
eq "R2 web, two-character repo dir: one report" "$(find "$q/.agent/bug-reports" -type f 2>/dev/null | wc -l | tr -d ' ')" 1

export KIT_ADAPTER="$WS_A"
w="$WORK/wsq-synth"; mkdir -p "$w/src"; new_git "$w/src/qb"; mkdir -p "$w/.wskit"; printf 'BASE_BRANCH=main\n' > "$w/.wskit/kit.conf"
bug "$w/src/qb" --cmd 'make' < /dev/null
code "R2 workspace, two-character repo dir: exits 0" 0
eq "R2 workspace, two-character repo dir: one report" "$(find "$w/src/qb/.agent/bug-reports" -type f 2>/dev/null | wc -l | tr -d ' ')" 1

# ---- R8: health's wording for a notifier that isn't executable ------------------------------------------------------
for m in web workspace; do
  case $m in
    web) export KIT_ADAPTER="$WEB_A"; r="$WORK/h8-web"; new_git "$r"; mkdir -p "$r/.kit"; printf 'BASE_BRANCH=main\n' > "$r/.kit/mock.conf" ;;
    workspace) export KIT_ADAPTER="$WS_A"; r="$WORK/h8-ws"; mkdir -p "$r/src"; new_git "$r/src/pkg"; mkdir -p "$r/.wskit"; printf 'BASE_BRANCH=main\n' > "$r/.wskit/kit.conf"; r="$r/src/pkg" ;;
  esac
  printf '#!/bin/sh\nexit 0\n' > "$WORK/noexec-$m"; chmod 644 "$WORK/noexec-$m"
  out=$(cd "$r" && HAWTHORNE_NOTIFY="$WORK/noexec-$m" "$KI" health --no-verify 2>&1 < /dev/null | grep -E '^[A-Z]+ +notifier')
  eq "R8 $m: health says it as 0.6.2 did" "$(sed -E 's/^[A-Z]+ +notifier +//' <<<"$out")" "HAWTHORNE_NOTIFY: $WORK/noexec-$m isn't executable: heartbeats won't be sent"
done

# ---- R9: the end of a stream over 128 MiB ---------------------------------------------------------------------------
export KIT_ADAPTER="$WEB_A"
b="$WORK/big-synth"; new_git "$b"; mkdir -p "$b/.kit"; printf 'BASE_BRANCH=main\n' > "$b/.kit/mock.conf"
{ head -c 135000000 /dev/zero | tr '\0' 'a' | fold -w 99; echo; echo 'FINAL FAILURE LINE'; } > "$WORK/big.txt"
size=$(wc -c < "$WORK/big.txt" | tr -d ' ')
out=$(cd "$b" && "$KI" bug-report --cmd 'make build' < "$WORK/big.txt" 2>&1); rc=$?
code "R9: bug-report exits 0" 0
f=$(latest "$b")
if [[ -z "$f" ]]; then out="no report"; bad "R9: a report was written"; else
  if grep -qF 'FINAL FAILURE LINE' "$f"; then ok; else out=$(grep -n 'Only the last' "$f"); bad "R9: the final line of the stream is kept"; fi
  out=$(grep -o 'Only the last .* were cut\.' "$f" || true); has "R9: the cut note gives the whole stream's size" "of $size bytes"
fi

finish
