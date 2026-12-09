#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown with backticks
# The backlog's write properties (core-0-7-0-backlog T2, tasks.md T1: R3 and R4 [PROPERTY]; design §2, §3 and §11).
# On a scratch repo for each mock (mocks/web, docs/specs; mocks/workspace, specs at the workspace root), a random
# sequence of at least 100 operations from a fixed RANDOM seed: adds, sets and adds or sets that must be refused.
# Titles, fields, reasons and text are generated with backticks, `#`, `%`, `\`, `$`, spaces at the line ends,
# `### ` inside a line but never at its start, and text lines that look like an entry's own `- **Status:**` and
# `- **Target:**` lines.
#   - R3: after each add, every byte before the old end of the file is unchanged (cmp -n), the file grew, and its
#     new heading is `### B-<highest + 1>: ` (R2), once.
#   - R4: after each set, the file has as many lines as before, and at most one differs: the named entry's status
#     line (its third), now `- **Status:** <status> · **Filed:**` and the old line's rest; or, for `set … target`,
#     its kind line (its second), now ending ` · **Target:** <milestone>`.
#   - R6, R7, R8: a refused operation (a text line starting `### `, a title matching an entry that isn't dropped once
#     normalised, a set on an id not in the file) exits 2 and leaves the file byte for byte.
#   - At the end, `list --status all --json` has one entry per add, in order.
# A failure prints the seed and the operation, and stops that mock. BACKLOG_SEED=<n> replays another seed,
# BACKLOG_OPS=<n> changes the count (at least 100 by default). Fails until T2 lands: kit-status has no backlog verb.
# Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
KS="$CORE/bin/kit-status"
SEED=${BACKLOG_SEED:-90417}
OPS=${BACKLOG_OPS:-105}
[[ "$SEED" =~ ^[0-9]+$ && "$OPS" =~ ^[0-9]+$ ]] || { echo "Bail out! BACKLOG_SEED and BACKLOG_OPS are whole numbers" >&2; exit 2; }
M="" ROOT="" SPECS="" BL="" OLD="" TF="" RF=""
T="" TXT="" DESC=""
MAXID=0
declare -a IDS=() LINES=() ARGS=()
declare -A TITLE=() DROPPED=()

setup() {  # setup <mock>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<mock>
  M=$1; ROOT="$WORK/$1"
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$SPECS"; BL="$ROOT/$SPECS/backlog.md"
  OLD="$WORK/$1-old.md" TF="$WORK/$1-text.md" RF="$WORK/$1-reason.md"
  MAXID=0; IDS=(); TITLE=(); DROPPED=()
}
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
size_of() { if [[ -f "$1" ]]; then stat -c %s "$1"; else echo 0; fi; }
changed() {  # changed <old> <new>: the numbers of the lines that differ, one a line, or LEN when the counts differ
  awk 'NR == FNR { a[FNR] = $0; n = FNR; next } { m = FNR; if (a[FNR] != $0) print FNR } END { if (n != m) print "LEN" }' "$1" "$2"
}

# ---- Generators: every RANDOM draw happens in this shell, never in a $(...), so a seed replays exactly ---------------
WORDS=(alpha beta gamma delta synthetic widget queue '`code`' '`a # b`' '#tag' 'a#b' '###' 'x ### y' '**bold**' '_em_'
  '[ref]' '\back' '$dollar' '%pct' '%s' "it's" '"quoted"' '<angle>' '&amp' '|pipe|' '~tilde' '`### q`')
pick_words() {  # pick_words <n>: n random words into DESC, space-separated
  local i; DESC=""
  for (( i = 0; i < $1; i++ )); do DESC+="${DESC:+ }${WORDS[RANDOM % ${#WORDS[@]}]}"; done
}
gen_title() {  # gen_title <op>: a unique title in T, some with spaces at the end
  pick_words $(( RANDOM % 5 + 1 ))
  T="Synthetic $1 $DESC"
  (( RANDOM % 3 )) || T+="  "
}
gen_text() {  # gen_text <op>: 1-6 lines into LINES: never a line starting "### ", never blank first or last
  local n=$(( RANDOM % 6 + 1 )) i k
  LINES=()
  pick_words $(( RANDOM % 6 + 1 )); LINES+=("Synthetic text $1: $DESC")
  for (( i = 1; i < n; i++ )); do
    k=$(( RANDOM % 8 ))
    pick_words $(( RANDOM % 6 + 1 ))
    case $k in
      0) LINES+=("and $DESC") ;;
      1) LINES+=("then $DESC   ") ;;
      2) LINES+=("## a synthetic subheading $DESC") ;;
      3) LINES+=("#hash at the start $DESC") ;;
      4) LINES+=('- **Status:** open (a text line, not the status line)') ;;
      5) LINES+=('- **Target:** v9.9.9 (a text line, not the kind line)') ;;
      6) if (( i < n - 1 )); then LINES+=(""); else LINES+=("last, $DESC"); fi ;;
      7) LINES+=("x ### y in the middle, $DESC") ;;
    esac
  done
}

fail_stop() {  # fail_stop <op>: print how to replay, once
  printf '# property failed: seed %s, mock %s, operation %d (%s). Replay: BACKLOG_SEED=%s bash tests/test-status-backlog-props.sh\n' \
    "$SEED" "$M" "$1" "$DESC" "$SEED"
}

# ---- The operations ---------------------------------------------------------------------------------------------------
op_add() {  # op_add <op>: a valid add; R2's id, R3's prefix
  local op=$1 kinds=(follow-up idea limit) sizes=(S M L '?') before id
  gen_title "$op"; gen_text "$op"
  ARGS=(backlog add --kind "${kinds[RANDOM % 3]}" --size "${sizes[RANDOM % 4]}" --title "$T")
  (( RANDOM % 2 )) && ARGS+=(--target "v0.$(( RANDOM % 12 )).0")
  pick_words 2; (( RANDOM % 2 )) && ARGS+=(--source "synthetic-$op $DESC")
  pick_words 2; (( RANDOM % 3 )) || ARGS+=(--revisit "when $DESC")
  (( RANDOM % 2 )) && ARGS+=(--by test-writer)
  if (( RANDOM % 2 )); then printf '%s\n' "${LINES[@]}" > "$TF"; ARGS+=(--text-file "$TF")
  else printf -v TXT '%s\n' "${LINES[@]}"; ARGS+=(--text "${TXT%$'\n'}"); fi
  DESC="add, title '$T'"
  before=$(size_of "$OLD"); id=$(( MAXID + 1 ))
  ks "${ARGS[@]}"
  if [[ "$rc" != 0 ]]; then bad "$M: op $op: a valid add exits 0 (exit $rc)"; return; fi
  if ! grep -qE "^B-$id added to " <<<"$out"; then bad "$M: op $op: R2: the add is B-$id"; return; fi
  if [[ ! -f "$BL" ]] || ! cmp -s -n "$before" "$OLD" "$BL" || (( $(size_of "$BL") <= before )); then
    out=$(diff "$OLD" "$BL" 2>&1 | head -n 20); bad "$M: op $op: R3: an add leaves every byte before the old end of the file"; return
  fi
  if [[ "$(grep -c -- "^### B-$id: " "$BL")" != 1 ]]; then out=$(tail -n 20 "$BL"); bad "$M: op $op: R2: the new heading is ### B-$id, once"; return; fi
  ok
  MAXID=$id; IDS+=("$id"); TITLE[$id]=$T; DROPPED[$id]=0
}

op_set() {  # op_set <op>: a valid set; R4's one line
  local op=$1 n m h k want line diffs pat=' · **Target:** ' tgt what
  n=${IDS[RANDOM % ${#IDS[@]}]}
  h=$(grep -n -m1 -- "^### B-$n: " "$OLD" | cut -d: -f1)
  [[ -n "$h" ]] || { out=$(cat "$OLD"); bad "$M: op $op: B-$n's heading is in the file"; return; }
  k=$(( RANDOM % 7 ))
  if (( k == 3 && ${#IDS[@]} < 2 )); then k=0; fi
  line=$(sed -n "$((h + 2))p" "$OLD")
  case $k in
    0) ARGS=(backlog set "B-$n" open); want="open" ;;
    1) ARGS=(backlog set "B-$n" specced "synth-slug-$op"); want="specced synth-slug-$op" ;;
    2) ARGS=(backlog set "B-$n" 'done' "v0.$op.0"); want="done v0.$op.0" ;;
    3) m=$n; while (( m == n )); do m=${IDS[RANDOM % ${#IDS[@]}]}; done
       ARGS=(backlog set "B-$n" merged "B-$m"); want="merged into B-$m" ;;
    4) pick_words 3; ARGS=(backlog set "B-$n" dropped --reason "Synthetic reason $op, $DESC")
       want="dropped: Synthetic reason $op, $DESC" ;;
    5) pick_words 3; printf '%s\n' "Synthetic reason $op, $DESC" 'A second synthetic line, not kept.' > "$RF"
       ARGS=(backlog set "B-$n" dropped --reason-file "$RF"); want="dropped: Synthetic reason $op, $DESC" ;;
    6) if (( RANDOM % 4 )); then tgt="v0.$(( RANDOM % 12 )).0"; else tgt=none; fi
       ARGS=(backlog set "B-$n" target "$tgt"); line=$(sed -n "$((h + 1))p" "$OLD") ;;
  esac
  what=status
  if (( k == 6 )); then
    want="${line%"$pat"*}$pat$tgt"; h=$((h + 1)); what=kind
  else
    [[ "$line" == '- **Status:** '*' · **Filed:**'* ]] || { out=$line; bad "$M: op $op: B-$n's third line is its status line"; return; }
    want="- **Status:** $want · **Filed:**${line#*' · **Filed:**'}"; h=$((h + 2))
  fi
  DESC="${ARGS[*]:1}"
  ks "${ARGS[@]}"
  if [[ "$rc" != 0 ]]; then bad "$M: op $op: a valid set exits 0 (exit $rc)"; return; fi
  diffs=$(changed "$OLD" "$BL" | paste -sd' ' -)
  if [[ -n "$diffs" && "$diffs" != "$h" ]]; then
    out="lines that differ: $diffs (only line $h may)"$'\n'"$(diff "$OLD" "$BL" 2>&1 | head -n 20)"
    bad "$M: op $op: R4: a set changes only B-$n's line $h (its $what line)"; return
  fi
  line=$(sed -n "${h}p" "$BL")
  if [[ "$line" != "$want" ]]; then out="got:    $line"$'\n'"wanted: $want"; bad "$M: op $op: R4: the line set writes"; return; fi
  ok
  case $k in 4|5) DROPPED[$n]=1 ;; 6) : ;; *) DROPPED[$n]=0 ;; esac
}

op_bad() {  # op_bad <op>: an add or set that must be refused, leaving the file byte for byte
  local op=$1 k=$(( RANDOM % 3 )) n="" i u
  if (( k == 2 )); then
    for i in "${IDS[@]}"; do (( DROPPED[$i] )) || { n=$i; break; }; done
    [[ -n "$n" ]] || k=0
  fi
  case $k in
    0) gen_title "$op"; gen_text "$op"; LINES+=("### B-$(( MAXID + 1 )): a synthetic heading inside the text" 'Synthetic.')
       printf '%s\n' "${LINES[@]}" > "$TF"
       ARGS=(backlog add --kind idea --size S --title "$T" --text-file "$TF"); DESC="add with a ### line in its text" ;;
    1) ARGS=(backlog set "B-$(( MAXID + 7 ))" open); DESC="set B-$(( MAXID + 7 )), not in the file" ;;
    2) u=${TITLE[$n]^^}; u="  ${u// /  } "
       ARGS=(backlog add --kind idea --size S --title "$u" --text 'Synthetic duplicate.'); DESC="add B-$n's title again, '$u'" ;;
  esac
  ks "${ARGS[@]}"
  if [[ "$rc" != 2 ]]; then bad "$M: op $op: a refused operation exits 2 (exit $rc)"; return; fi
  if [[ -f "$OLD" && ! -s "$OLD" && ! -f "$BL" ]] || cmp -s "$OLD" "$BL"; then ok
  else out=$(diff "$OLD" "$BL" 2>&1 | head -n 20); bad "$M: op $op: R6-R8: a refused operation writes nothing"; fi
}

props() {  # props <mock> <seed offset>
  local op f0 r
  setup "$1"
  RANDOM=$(( SEED + $2 ))
  for (( op = 1; op <= OPS; op++ )); do
    if [[ -f "$BL" ]]; then cp "$BL" "$OLD"; else : > "$OLD"; fi
    f0=$fail
    r=$(( RANDOM % 10 ))
    if (( ${#IDS[@]} == 0 || r < 5 )); then op_add "$op"
    elif (( r < 9 )); then op_set "$op"
    else op_bad "$op"; fi
    (( fail > f0 )) && { fail_stop "$op"; return; }
  done
  ks backlog list --status all --json
  if [[ "$rc" == 0 ]] && jq -e --argjson ids "$(printf '%s\n' "${IDS[@]}" | jq -sc .)" 'map(.num) == $ids' <<<"$out" >/dev/null 2>&1; then ok
  else bad "$M: R2, R14: list --status all --json has one entry per add, in order"; fi
}
props web 0
props workspace 1

finish
