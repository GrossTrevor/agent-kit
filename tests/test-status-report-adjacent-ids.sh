#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold regexes
# kit-status --report's id scrubbing (core-0.3.1 T6, C-16: R7, R8, R29). Spec titles carry the ids, because a title
# reaches the report's In progress and Next lines as it is. On both mocks: two ids one character apart (a space, a
# comma) both become [id], so do three in a row; an id inside a 13-digit run stays; the report holds no run of exactly
# 12 digits; scrubbing a scrubbed title changes nothing (it goes back in as another spec's title). On the web mock, a
# seeded property case: random titles of ids, longer and shorter digit runs, words and separators keep both rules
# (SEED=<n> replays one). Then a bad IDENTIFIER_PATTERNS refuses naming the kit's first REPO_CONFIG entry, on each
# mock. Ids are built at run time: no literal run of twelve digits in this file (tests/test-clean.sh). Synthetic
# data only. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset IDENTIFIER_PATTERNS
export KIT_STATUS_NOW=2026-11-24T08:00:00Z
ID=$(printf '%s%s' 123456 789012); ID2=$(printf '%s%s' 210987 654321); ID3=$(printf '%s%s' 555000 111222)
ID13=$(printf '%s%s%s' 123456 789012 3)
B12='(^|[^0-9])[0-9]{12}([^0-9]|$)'

setup() {  # setup <mock> <dir>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>, and cd there.
  # Sets KIT_ADAPTER, ROOT, SPECS and CONF (the kit's first REPO_CONFIG entry: what kc_config_name names).
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  CONF=$(sed -n 's/^REPO_CONFIG=//p' "$KIT_ADAPTER" | head -n1)
  ROOT="$WORK/$2"
  case "$1" in
    web) new_git "$ROOT"; SPECS=docs/specs ;;
    workspace) mkdir -p "$ROOT/src"; new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$(dirname "$CONF")"; printf 'BASE_BRANCH=main\n' > "$ROOT/$CONF"
  cd "$ROOT" || exit 2
}
titled() {  # titled <slug> <title>: a spec titled <title>, tracked by kit-status
  mkdir -p "$SPECS/$1"; printf '# %s\n\nSomething small.\n' "$2" > "$SPECS/$1/requirements.md"
  if out=$(kit-status init "$1" --title "$2" 2>&1); then ok; else bad "kit-status init $1"; fi
}
report() { run kit-status --report --no-record; }
next_of() {  # next_of <report> <prefix>: the scrubbed title of the spec whose title starts "<prefix> ", from Next
  awk '/^\*\*Next\*\*$/ {on = 1; next} on && /^$/ {exit} on' <<<"$1" \
    | P="- $2 " awk 'index($0, ENVIRON["P"]) == 1' | sed -E 's/^- //; s/: Finish writing the spec\.$//' | head -n1
}

cases() {  # cases <mock>: the fixed adjacency, 13-digit and idempotence cases on one mock
  local m=$1 rep rep2 p s
  setup "$m" "$m-fixed"
  titled sp "Sp $ID $ID2 end"
  titled cm "Cm $ID,$ID2 end"
  titled cs "Cs $ID, $ID2 end"
  titled tr "Tr $ID $ID2 $ID3 end"
  titled th "Th $ID13 end"
  titled tn "Tn $ID13 $ID end"
  report; code "$m: the report prints" 0; rep=$out
  eq "$m: two ids a space apart both become [id]" "$(next_of "$rep" Sp)" "Sp [id] [id] end"
  eq "$m: two ids a comma apart both become [id]" "$(next_of "$rep" Cm)" "Cm [id],[id] end"
  eq "$m: two ids a comma and a space apart both become [id]" "$(next_of "$rep" Cs)" "Cs [id], [id] end"
  eq "$m: three ids a space apart all become [id]" "$(next_of "$rep" Tr)" "Tr [id] [id] [id] end"
  eq "$m: an id inside a 13-digit run stays" "$(next_of "$rep" Th)" "Th $ID13 end"
  eq "$m: a 13-digit run stays, the id after it doesn't" "$(next_of "$rep" Tn)" "Tn $ID13 [id] end"
  out=$rep; hasnt "$m: the report holds no run of exactly 12 digits" "$B12"
  # Idempotence: each scrubbed title goes back in as a spec's title, in a fresh repo, and comes out as it went in.
  setup "$m" "$m-again"
  for p in Sp Cm Cs Tr Th Tn; do s=$(next_of "$rep" "$p"); titled "re-${p,,}" "Re$s"; done
  report; code "$m: the report of scrubbed titles prints" 0; rep2=$out
  for p in Sp Cm Cs Tr Th Tn; do
    s=$(next_of "$rep" "$p"); eq "$m: scrubbing $p's scrubbed title again changes nothing" "$(next_of "$rep2" "Re$p")" "Re$s"
  done
}
cases web
cases workspace

# ---- R7 as a property: seeded random titles on the web mock ------------------------------------------------------
SEED=${SEED:-$(( $(date +%s) % 32768 ))}; RANDOM=$SEED
WORDS=(acct job build x run)
digits() {  # digits <n>: n random digits
  local s=""; while (( ${#s} < $1 )); do s+=$(( RANDOM % 10 )); done; printf '%s' "$s"
}
token() {  # an id, a longer or shorter digit run, or a word
  case $(( RANDOM % 7 )) in
    0|1|2) digits 12 ;;
    3) digits 13 ;;
    4) digits 11 ;;
    5) digits $(( 1 + RANDOM % 4 )) ;;
    6) printf '%s' "${WORDS[RANDOM % ${#WORDS[@]}]}" ;;
  esac
}
sep() { case $(( RANDOM % 6 )) in 0|1) printf ' ' ;; 2) printf ',' ;; 3) printf ', ' ;; 4) printf -- '-' ;; 5) printf ';' ;; esac; }
sample() { local i n s; s=$(token); n=$(( 5 + RANDOM % 4 )); for (( i = 0; i < n; i++ )); do s+=$(sep)$(token); done; printf '%s' "$s"; }
setup web web-property
N=10
declare -a SAMPLE=() SCRUB=()
for (( k = 0; k < N; k++ )); do SAMPLE[k]=$(sample); titled "p$k" "P$k ${SAMPLE[k]}"; done
report; code "property (seed $SEED): the report prints" 0; REP1=$out
hasnt "property (seed $SEED): no run of exactly 12 digits in the report" "$B12"
setup web web-property-again
for (( k = 0; k < N; k++ )); do s=$(next_of "$REP1" "P$k"); SCRUB[k]=${s#"P$k "}; titled "q$k" "Q$k ${SCRUB[k]}"; done
report; code "property (seed $SEED): the report of scrubbed titles prints" 0; REP2=$out
nonidem=""
for (( k = 0; k < N; k++ )); do
  s=$(next_of "$REP2" "Q$k"); s=${s#"Q$k "}
  [[ "$s" == "${SCRUB[k]}" ]] || nonidem+="input: ${SAMPLE[k]}"$'\n'"once:  ${SCRUB[k]}"$'\n'"twice: $s"$'\n'
done
eq "property (seed $SEED): scrubbing a scrubbed title changes nothing" "$nonidem" ""

# ---- R8: a bad IDENTIFIER_PATTERNS names the kit's first REPO_CONFIG entry, on each mock ---------------------------
for m in web workspace; do
  setup "$m" "$m-badpattern"
  eq "$m: the mock's first REPO_CONFIG entry is its own, not .kit/verify.env" "$([[ -n "$CONF" && "$CONF" != .kit/verify.env ]] && echo own)" own
  titled bad "Bad $ID"
  printf 'IDENTIFIER_PATTERNS=tenant-(\n' >> "$ROOT/$CONF"
  report
  code "$m: a bad IDENTIFIER_PATTERNS refuses" 2
  has "$m: the refusal names the kit's first REPO_CONFIG entry ($CONF)" "Check that value in ${CONF//./\\.}\."
  hasnt "$m: and not a hard-coded verify.env" 'verify\.env'
  hasnt "$m: no report is printed" '^## Project update'
done

finish
