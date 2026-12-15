#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-8-1 T4 (K-15, B-108; R11, R12, D-2 A): kit-info health never aborts on an unknown key. For every key K in
# kit-info's table (--json), on both mocks, K={{NOT_A_KEY}} and K={{K}} replace the mock's own K lines in turn: health
# exits 1, never 2 and never "unbound variable"; every key that no longer resolves (K, and any key whose default
# follows it, as lib/adapter.sh's own ka_val reports) gets a FAIL line naming it and the cause (NOT_A_KEY, or
# "itself"), except TASK_SIZE_NOTE, which gets exactly one line naming it, its own (D-2 A); and health still reaches
# its later checks (notifier, root) and the kit's own last check. Named too: the B-108 repro (SECOND_OPINION_NAME),
# VERIFY_BIN after VERIFY_CMD, and ENABLE_HINT after ENABLE_MARKER with the mock's ENABLE_HINT line dropped. Both
# mocks as committed: exit 0, no FAIL and no key-reference line. Runs kit-info by path on scratch copies of the mocks'
# kits from $WORK, outside any repo; the tools are stubs first on PATH. Health takes ~0.5 s, so the cases run
# KEYREFS_JOBS at a time (default 4). Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
JOBS=${KEYREFS_JOBS:-4}
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "KEYREFS_JOBS must be a whole number from 1" >&2; exit 2; }
unset TASK_SIZE_NOTE SECOND_OPINION_NAME
for t in semgrep gitleaks bwrap codex claude node make; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
cd "$WORK" || exit 2

# set_adapter <dir> <mock> <key> <value> [<dropped key>...]: <dir>/kit holds the mock's kit, its adapter without any
# line for <key> or a dropped key, plus <key>=<value>. Prints the adapter's path. Case directories are numbered, so
# no path in health's output names a key.
set_adapter() {
  local d=$1 m=$2 k=$3 v=$4 base x; shift 4
  rm -rf "$d"; mkdir -p "$d/kit" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/kit/" || return 2
  base=$(grep -v "^$k=" "$CORE/tests/mocks/$m/kit/adapter.conf") || return 2
  for x in "$@"; do base=$(grep -v "^$x=" <<<"$base") || return 2; done
  { printf '%s\n' "$base"; printf '%s=%s\n' "$k" "$v"; } > "$d/kit/adapter.conf" || return 2
  printf '%s\n' "$d/kit/adapter.conf"
}
# unresolved <adapter>: every key lib/adapter.sh can't resolve with this adapter, one a line, then END.
unresolved() {
  (
    unset CORE_HOME; export KIT_ADAPTER=$1
    # shellcheck source=../lib/adapter.sh
    . "$CORE/lib/adapter.sh" 2>/dev/null || exit 9
    local k v
    for k in "${KA_ORDER[@]}"; do v=""; ka_val v "$k" 2>/dev/null || printf '%s\n' "$k"; done
    echo END
  )
}
# one_case <dir> <mock> <key> <value> [<dropped key>...]: health's stdout, stderr and exit in <dir>/{out,err,rc}, and
# the unresolved keys in <dir>/keys. A case that dies leaves no rc, which reads as a failure.
one_case() {
  local d=$1 a
  a=$(set_adapter "$@") || return 0
  unresolved "$a" > "$d/keys"
  (cd "$WORK" && KIT_ADAPTER="$a" "$KI" health "$NV" > "$d/out" 2> "$d/err" </dev/null; echo $? > "$d/rc")
}
running=0
spawn() {  # spawn <args of one_case>: at most $JOBS at once
  if (( running >= JOBS )); then wait -n; running=$((running - 1)); fi
  one_case "$@" &
  running=$((running + 1))
}
# load <dir>: H (health's stdout), E (its stderr), rc and keys from one case. The assertions overwrite $out, so
# health's output is kept in H.
load() {
  H=$(cat "$1/out" 2>/dev/null); E=$(cat "$1/err" 2>/dev/null)
  rc=$(cat "$1/rc" 2>/dev/null); [[ -n "$rc" ]] || rc=none
  keys=$(cat "$1/keys" 2>/dev/null)
}
names() {  # names <key>: the lines of H naming <key> as a whole word
  grep -E "(^|[^A-Z0-9_])$1([^A-Z0-9_]|$)" <<<"$H"
}
no_unbound() { out=$E; hasnt "$1: no 'unbound variable'" 'unbound variable'; }
# reached <label> <mock>: health went on to its later checks and the kit's own last check.
reached() {
  out=$H
  has "$1: health reaches the notifier check" '^(PASS|WARN|FAIL) notifier '
  has "$1: health reaches the root check" '^(PASS|WARN|FAIL) root '
  has "$1: health reaches the kit's own last check (${LAST[$2]})" "^(PASS|WARN|FAIL) ${LAST[$2]} "
}
# names_cause <label> <key> <cause>: a FAIL line names <key> and holds <cause>.
names_cause() {
  local l
  l=$(names "$2" | grep -E '^FAIL ' | grep -F -- "$3")
  if [[ -n "$l" ]]; then ok; else out=$H; bad "$1: a FAIL line names $2 and the cause ($3)"; fi
}
one_line() {  # one_line <label> <key>: exactly one line names <key>, and it is a FAIL
  local n
  n=$(names "$2" | grep -c .)
  eq "$1: exactly one line names $2 (D-2 A)" "$n" 1
  n=$(names "$2" | grep -c '^FAIL ')
  eq "$1: $2's one line is a FAIL" "$n" 1
}

declare -A LAST=() IDX=()
KEYLIST=""
for m in web workspace; do
  # Both mocks as committed: no line from the key check (R11: the valid output gains no line).
  rm -rf "$WORK/valid-$m"; mkdir -p "$WORK/valid-$m/kit" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$WORK/valid-$m/kit/" || exit 2
  a="$WORK/valid-$m/kit/adapter.conf"
  run env KIT_ADAPTER="$a" "$KI" health "$NV"
  code "$m as committed: health exits 0" 0
  hasnt "$m as committed: no FAIL line" '^FAIL '
  hasnt "$m as committed: no line about a key reference" 'NOT_A_KEY|no adapter key|refers to itself|\{\{'
  hasnt "$m as committed: no 'unbound variable'" 'unbound variable'
  last=$(tail -n1 <<<"$out")
  if [[ "$last" =~ ^(PASS|WARN|FAIL)\ ([^ ]+)\  ]]; then LAST[$m]=${BASH_REMATCH[2]}; ok
  else LAST[$m]='(none)'; bad "$m as committed: the last line is a check line"; fi
  if [[ -z "$KEYLIST" ]]; then
    KEYLIST=$(KIT_ADAPTER="$a" "$KI" --json </dev/null | jq -r '.keys | keys_unsorted[]') || exit 2
  fi
done
read -ra KEYS <<<"$(tr '\n' ' ' <<<"$KEYLIST")"
if (( ${#KEYS[@]} >= 50 )); then ok; else out="${#KEYS[@]} keys: $KEYLIST"; bad "kit-info --json lists every adapter key (50 or more)"; fi
for i in "${!KEYS[@]}"; do IDX[${KEYS[i]}]=$i; done

# The property cases, then the named extra one, run $JOBS at a time.
for m in web workspace; do
  for i in "${!KEYS[@]}"; do
    k=${KEYS[i]}
    spawn "$WORK/c/$m-unknown-$i" "$m" "$k" '{{NOT_A_KEY}}'
    spawn "$WORK/c/$m-self-$i" "$m" "$k" "{{$k}}"
  done
  spawn "$WORK/c/$m-hint" "$m" ENABLE_MARKER '{{NOT_A_KEY}}' ENABLE_HINT
done
wait

# [PROPERTY] R12 and R11, for every key, both values, both mocks.
for m in web workspace; do
  for v in unknown self; do
    if [[ $v == unknown ]]; then cause=NOT_A_KEY; else cause=itself; fi
    for i in "${!KEYS[@]}"; do
      k=${KEYS[i]}
      if [[ $v == unknown ]]; then val='{{NOT_A_KEY}}'; else val="{{$k}}"; fi
      L="R12 ($m, $k=$val)"
      load "$WORK/c/$m-$v-$i"
      code "$L: health exits 1" 1
      no_unbound "$L"
      eq "$L: the case ran to the end" "$(tail -n1 <<<"$keys")" END
      if grep -qx -- "$k" <<<"$keys"; then ok; else out=$keys; bad "$L: lib/adapter.sh can't resolve $k (the case's premise)"; fi
      while IFS= read -r j; do
        [[ -n "$j" && "$j" != END ]] || continue
        if [[ $j == TASK_SIZE_NOTE ]]; then one_line "$L" TASK_SIZE_NOTE
        else names_cause "$L, unresolved $j" "$j" "$cause"; fi
      done <<<"$keys"
      reached "$L" "$m"
    done
  done
done

# The cases the requirements name, read from the property's runs (and the one extra run).
for m in web workspace; do
  load "$WORK/c/$m-unknown-${IDX[SECOND_OPINION_NAME]}"
  L="B-108 repro ($m, SECOND_OPINION_NAME={{NOT_A_KEY}})"
  code "$L: health exits 1" 1
  no_unbound "$L"
  names_cause "$L" SECOND_OPINION_NAME NOT_A_KEY
  reached "$L" "$m"

  load "$WORK/c/$m-unknown-${IDX[VERIFY_CMD]}"
  L="R11 ($m, VERIFY_CMD={{NOT_A_KEY}})"
  names_cause "$L" VERIFY_CMD NOT_A_KEY
  names_cause "$L: VERIFY_BIN, whose default follows it" VERIFY_BIN NOT_A_KEY

  load "$WORK/c/$m-hint"
  L="R11 ($m, ENABLE_MARKER={{NOT_A_KEY}}, no ENABLE_HINT line)"
  code "$L: health exits 1" 1
  no_unbound "$L"
  names_cause "$L" ENABLE_MARKER NOT_A_KEY
  names_cause "$L: ENABLE_HINT, whose default follows it" ENABLE_HINT NOT_A_KEY
  reached "$L" "$m"

  load "$WORK/c/$m-self-${IDX[TASK_SIZE_NOTE]}"
  one_line "D-2 A ($m, TASK_SIZE_NOTE={{TASK_SIZE_NOTE}})" TASK_SIZE_NOTE
  load "$WORK/c/$m-unknown-${IDX[TASK_SIZE_NOTE]}"
  one_line "D-2 A ($m, TASK_SIZE_NOTE={{NOT_A_KEY}})" TASK_SIZE_NOTE
done
finish
