#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown and regexes
# An answer unblocks the task whose reason names only it (core-0-7-0-status T18, tasks.md T17: R9, R32; design §4
# "Answering unblocks"; R33 and D-3 A make R9 a deliberate change). On a scratch repo for each mock (mocks/web, one
# repo; mocks/workspace, specs at a workspace root); the mocks are never changed.
#   0. The design's exact-id pattern, (?<![A-Za-z0-9-])D-[0-9]+(?![A-Za-z0-9]), runs on the jq this suite uses and
#      reads `D-2.` as D-2 and `repo-D-3`, `D-20x` as no id. If that jq can't run it, the test bails out loudly.
#   1. R9, `decided`: every task blocked by hand whose reason's decision ids are exactly the answered one goes back
#      to pending (in_progress when it had started), its reason cleared, with a history entry {what: task, id,
#      action: unblock, decision, by: decision}; the answer prints `Unblocked by the answer: <ids>` before the lines
#      it printed in 0.6.2, and "Marked blocked by hand" names only what's still blocked. A reason with no id, two
#      ids, or only `repo-D-1` leaves its task blocked with the reason unchanged.
#   2. R9: `deferred-with-default` and `decided-by-hawthorne` unblock the same way.
#   3. R9: a `superseded` answer, and an answer in the repo log, unblock nothing and print no such line.
#   4. Unchanged (R33): a reason with no decision id ("a synthetic vendor reply") keeps 0.6.2's output exactly:
#      no new line, and the "Marked blocked by hand" line as before.
#   5. R32 [PROPERTY]: at least 1000 generated reasons per mock (other ids, two ids, the answered id with another,
#      `repo-D-n`, `D-nx`, prefixed ids, no id at all), with a fixed seed printed first: after the answer every one
#      of those tasks is still blocked with its reason byte for byte. Control tasks in the same answer, whose reasons
#      name exactly the answered id, are unblocked, so the property can't pass by unblocking nothing.
# Fail until T18: every unblock, the new line, the narrowed "Marked blocked by hand" line and the controls in 5.
# Pass before and after: 0, the cases that stay blocked, 3, 4 and the property itself. Synthetic data only.
# SEED=<n> replays one property run. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-07T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
KS="$CORE/bin/kit-status"
SEED=${SEED:-20261207}
PROP_N=${PROP_N:-1000}
PAT='(?<![A-Za-z0-9-])D-[0-9]+(?![A-Za-z0-9])'
M="" ROOT="" SPECS="" KIT=""
bail() { echo "Bail out! $*"; exit 2; }

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasX() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

setup() {  # setup <mock> <dir>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>
  M=$1; ROOT="$WORK/$2"; KIT="$CORE/tests/mocks/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$SPECS"
}
ks() { out=$(cd "$ROOT" && KIT_ADAPTER="$KIT" "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
ksok() { (cd "$ROOT" && KIT_ADAPTER="$KIT" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* ($M)"; }
sfile() { printf '%s\n' "$ROOT/.agent/status/$1.json"; }
sj() {  # sj <slug> <jq filter> [jq args...]: the filter on the spec's status file
  local s=$1 f=$2; shift 2; jq -r "$@" "$f" "$(sfile "$s")" 2>&1
}
task() { sj "$1" '.tasks[] | select(.id == $i) | "\(.status)|\(.reason // "null")|\(if .started then "started" else "never" end)"' --arg i "$2"; }

body() {  # the rest of a complete brief (CORE-RULES labels in full)
  printf '%s\n' '**Why it matters now:** synthetic.' '**Context:** synthetic.' '**Options:**' \
    '  A. One, small.' '  B. Two, large.' \
    "**Recommendation:** A because it's smaller. Confidence: high." \
    '  What would change it: nothing. If it turns out wrong: an hour.' '**Timeline impact:** none.'
}
entry() {  # entry <n> <question> <blocks> : one open log entry, to stdout
  printf '\n### D-%s: %s   [blocks: %s]  [reversible: yes]\n%s\n' "$1" "$2" "$3" '**Status:** open · **Raised:** 2026-12-01 by lead'
  body
}
log_head() { printf '# Decisions - %s\n\nSynthetic.\n' "$1"; }
mkspec() {  # mkspec <slug> <task count> [<decisions.md content>]: requirements, a plan of T1..T<n>, init, sync, approved
  local i
  mkdir -p "$ROOT/$SPECS/$1"
  printf '# %s\n\nSynthetic.\n' "$1" > "$ROOT/$SPECS/$1/requirements.md"
  { printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|'
    for (( i = 1; i <= $2; i++ )); do printf '| T%s | S | - | - | synthetic step %s |\n' "$i" "$i"; done
  } > "$ROOT/$SPECS/$1/plan.md"
  [[ -z "${3:-}" ]] || printf '%s\n' "$3" > "$ROOT/$SPECS/$1/decisions.md"
  ksok init "$1"; ksok sync "$1"; ksok set "$1" phase approved
  [[ -f "$(sfile "$1")" ]] || bail "no status file at $(sfile "$1") ($M)"
}
block() {  # block <slug> <id> <reason>: by hand, through kit-status (the reason through a file)
  printf '%s' "$3" > "$WORK/reason.txt"; ksok set "$1" task "$2" block --reason-file "$WORK/reason.txt"
}
lineno() { local n; n=$(grep -nF -m1 -- "$1" <<<"$out" | cut -d: -f1); printf '%s\n' "${n:-0}"; }

# ---- 0: the pattern on this suite's jq ------------------------------------------------------------------------------
jqout=$(jq -cn --arg p "$PAT" '"see D-2. and repo-D-3, D-20x, xD-4, d-5, D-6_ok (D-7) D-8" | [scan($p)]' 2>&1); jqrc=$?
if (( jqrc != 0 )); then
  echo "Bail out! this suite's jq ($(jq --version 2>&1)) can't run the design's exact-id pattern $PAT: $jqout"
  echo "Bail out! design §4 relies on Oniguruma look-behind in jq's scan; without it an answer would unblock nothing."
  exit 2
fi
out=$jqout; eq "the design's pattern runs on $(jq --version 2>&1) and reads ids as design §4 says" "$jqout" '["D-2","D-6","D-7","D-8"]'

# ---- 1: decided (R9) -----------------------------------------------------------------------------------------------
decided_cases() {  # decided_cases <mock>
  local h a b
  setup "$1" "$1-decided"
  mkspec alpha 6 "$(log_head alpha; entry 1 'Which synthetic vendor should T1 use?' 'T1, T3'; entry 2 'Which synthetic font should T4 use?' 'T9')"
  block alpha T1 'waiting on D-1'
  ksok set alpha task T2 start; block alpha T2 'D-1: the synthetic vendor reply.'
  block alpha T3 'a synthetic vendor reply'
  block alpha T4 'waiting on D-1 and D-2'
  block alpha T5 'see repo-D-1 first'
  block alpha T6 '(D-1) then D-1 again.'
  ks decision answer alpha D-1 --status decided --answer 'A, the small one.'
  code "$M: R9: the answer exits 0" 0
  hasX "$M: R9: it prints the tasks it unblocked, in plan order" 'Unblocked by the answer: T1, T2, T6'
  a=$(lineno 'Unblocked by the answer:'); b=$(lineno 'D-1 decided (recorded in')
  if (( a > 0 && b > 0 && a < b )); then ok; else bad "$M: R9: the new line comes before the lines 0.6.2 printed (at $a, the record line at $b)"; fi
  hasX "$M: R9: Marked blocked by hand names only what's still blocked" \
    'Marked blocked by hand, so still blocked until the lead clears them: T3 (a synthetic vendor reply)'
  eq "$M: R9: T1 (never started) goes back to pending, reason cleared" "$(task alpha T1)" 'pending|null|never'
  eq "$M: R9: T2 (started) goes back to in_progress, reason cleared" "$(task alpha T2)" 'in_progress|null|started'
  eq "$M: R9: T6 names D-1 twice, which is still only D-1" "$(task alpha T6)" 'pending|null|never'
  eq "$M: R9: T3 (no id) stays blocked, reason unchanged" "$(task alpha T3)" 'blocked|a synthetic vendor reply|never'
  eq "$M: R9: T4 (D-1 and D-2) stays blocked, reason unchanged" "$(task alpha T4)" 'blocked|waiting on D-1 and D-2|never'
  eq "$M: R9: T5 (repo-D-1 isn't an id) stays blocked, reason unchanged" "$(task alpha T5)" 'blocked|see repo-D-1 first|never'
  h=$(sj alpha '[.history[] | select(.what == "task" and .action == "unblock") | "\(.id) \(.decision // "-") \(.by)"] | join(",")')
  eq "$M: R9: one history entry per unblocked task, by: decision, naming D-1" "$h" 'T1 D-1 decision,T2 D-1 decision,T6 D-1 decision'
}
decided_cases web
decided_cases workspace

# ---- 2: deferred-with-default and decided-by-hawthorne (R9) ------------------------------------------------------------
other_status_cases() {  # other_status_cases <mock>
  local st slug
  setup "$1" "$1-other"
  for st in deferred-with-default decided-by-hawthorne; do
    slug="beta-${st%%-*}"
    mkspec "$slug" 2 "$(log_head "$slug"; entry 1 'Which synthetic colour should T1 use?' 'T1')"
    block "$slug" T1 'waiting on D-1'
    ksok set "$slug" task T2 start; block "$slug" T2 'D-1'
    ks decision answer "$slug" D-1 --status "$st" --answer 'A applies.'
    code "$M: R9: $st exits 0" 0
    hasX "$M: R9: $st prints the line" 'Unblocked by the answer: T1, T2'
    eq "$M: R9: $st sets T1 back to pending" "$(task "$slug" T1)" 'pending|null|never'
    eq "$M: R9: $st sets T2 back to in_progress" "$(task "$slug" T2)" 'in_progress|null|started'
  done
}
other_status_cases web
other_status_cases workspace

# ---- 3: superseded, and the repo log (R9) ---------------------------------------------------------------------------
nothing_cases() {  # nothing_cases <mock>
  setup "$1" "$1-nothing"
  mkspec gamma 1 "$(log_head gamma; entry 1 'Which synthetic badge should T1 use?' 'T1')"
  block gamma T1 'waiting on D-1'
  ks decision answer gamma D-1 --status superseded --answer 'by a later entry.'
  code "$M: R9: superseded exits 0" 0
  hasntF "$M: R9: superseded prints no unblock line" 'Unblocked by the answer'
  eq "$M: R9: superseded leaves T1 blocked, reason unchanged" "$(task gamma T1)" 'blocked|waiting on D-1|never'

  mkspec delta 1
  block delta T1 'waiting on D-1'
  { log_head repo; entry 1 'Which synthetic border should every table use?' 'T1'; } > "$ROOT/$SPECS/decisions.md"
  ks decision answer repo D-1 --status decided --answer 'A, the small one.'
  code "$M: R9: a repo-log answer exits 0" 0
  hasntF "$M: R9: a repo-log answer prints no unblock line" 'Unblocked by the answer'
  eq "$M: R9: a repo-log answer leaves a spec's T1 blocked" "$(task delta T1)" 'blocked|waiting on D-1|never'
}
nothing_cases web
nothing_cases workspace

# ---- 4: unchanged with no id in the reason (R33) ----------------------------------------------------------------------
unchanged_cases() {  # unchanged_cases <mock>
  setup "$1" "$1-unchanged"
  mkspec eps 1 "$(log_head eps; entry 1 'Which synthetic icon should T1 use?' 'T1')"
  block eps T1 'a synthetic vendor reply'
  ks decision answer eps D-1 --status decided --answer 'A, the small one.'
  code "$M: unchanged: the answer exits 0" 0
  hasntF "$M: unchanged: no unblock line" 'Unblocked by the answer'
  hasX "$M: unchanged: Marked blocked by hand as in 0.6.2" \
    'Marked blocked by hand, so still blocked until the lead clears them: T1 (a synthetic vendor reply)'
  eq "$M: unchanged: T1 still blocked" "$(task eps T1)" 'blocked|a synthetic vendor reply|never'
}
unchanged_cases web
unchanged_cases workspace

# ---- 5: R32, the property -----------------------------------------------------------------------------------------
# The generator never runs in a subshell: bash reseeds RANDOM in each one, so $(...) would lose the fixed seed. Each
# function leaves its result in a global (PK, OID, NID, RSN) instead of printing it.
WORDS=(waiting on the synthetic vendor reply see note after licence check from review and or "then" before ticket)
SEPS=(" " ", " "; " " and " " / " " (" ") " ". " ": " " or ")
LETTERS=(x a Z q b)
PK=""
pick() { local a=("$@"); PK=${a[RANDOM % $#]}; }  # pick <items...>: one of them, in PK
OID=""
other_id() {  # other_id <n>: a decision id that isn't D-<n>, often one that shares its digits, in OID
  local n=$1 m
  case $((RANDOM % 5)) in
    0) m="$n$((RANDOM % 10))" ;;
    1) m="$((RANDOM % 9 + 1))$n" ;;
    2) m=$((n + 1 + RANDOM % 50)) ;;
    3) m=$(( n > 1 ? RANDOM % (n - 1) + 1 : n + 100 )) ;;
    *) m=$((RANDOM % 500 + 1)) ;;
  esac
  [[ "$m" == "$n" ]] && m=$((n + 1000))
  OID="D-$m"
}
NID=""
not_id() {  # not_id <n>: text that holds D-<n>'s characters but is no decision id, in NID
  local n=$1
  pick "${LETTERS[@]}"
  case $((RANDOM % 9)) in
    0) NID="repo-D-$n" ;;
    1) NID="D-$n$PK" ;;
    2) NID="${PK}D-$n" ;;
    3) NID="$((RANDOM % 10))D-$n" ;;
    4) NID="-D-$n" ;;
    5) NID="d-$n" ;;
    6) NID="D$n" ;;
    7) NID="D-x$n" ;;
    *) NID="ADR-D-$n$PK" ;;
  esac
}
RSN=""
reason() {  # reason <n>: one generated reason whose ids are never exactly D-<n>, in RSN
  local n=$1 parts=() i k a b c
  other_id "$n"; a=$OID; other_id "$n"; b=$OID; other_id "$n"; c=$OID
  case $((RANDOM % 8)) in
    0) parts=("$a") ;;                                         # another id alone
    1) parts=("D-$n" "$a") ;;                                  # two ids
    2) parts=("$a" "D-$n" "D-$n") ;;                           # the answered one twice, and another
    3) not_id "$n"; parts=("$NID") ;;                          # repo-D-n, D-nx and the like alone
    4) not_id "$n"; parts=("$NID" "$a") ;;                     # not an id, and another id
    5) parts=() ;;                                             # no id at all
    6) parts=("$a" "$b" "$c") ;;                               # several others
    *) not_id "$n"; parts=("$NID" "D-$n" "$a"); not_id "$n"; parts+=("$NID") ;;
  esac
  k=$((RANDOM % 3))
  for (( i = 0; i < k; i++ )); do pick "${WORDS[@]}"; parts+=("$PK"); done
  if (( ${#parts[@]} == 0 )); then pick "${WORDS[@]}"; parts=("$PK"); pick "${WORDS[@]}"; parts+=("$PK"); fi
  # Shuffle, then join with separators: a word never touches an id without one between.
  local j t
  for (( i = ${#parts[@]} - 1; i > 0; i-- )); do j=$((RANDOM % (i + 1))); t=${parts[i]}; parts[i]=${parts[j]}; parts[j]=$t; done
  RSN=${parts[0]}
  for (( i = 1; i < ${#parts[@]}; i++ )); do pick "${SEPS[@]}"; RSN+=$PK${parts[i]}; done
}
CONTROLS=("D-@" "waiting on D-@." "(D-@)" "D-@, D-@ again" "repo-D-@ and D-@" "D-@x then D-@" "see D-@/vendor")  # @ is the answered n
property_cases() {  # property_cases <mock> <answered n> <seed>
  local n=$2 i total reasons ctl st f res
  setup "$1" "$1-property"
  RANDOM=$3
  echo "# R32 ($M): seed $3, answering D-$n, $PROP_N generated reasons and ${#CONTROLS[@]} controls"
  : > "$WORK/reasons-$M.txt"
  for (( i = 0; i < PROP_N; i++ )); do reason "$n"; printf '%s\n' "$RSN" >> "$WORK/reasons-$M.txt"; done
  for ctl in "${CONTROLS[@]}"; do printf '%s\n' "${ctl//@/$n}" >> "$WORK/reasons-$M.txt"; done
  total=$((PROP_N + ${#CONTROLS[@]}))
  reasons=$(jq -Rsc 'split("\n") | map(select(. != ""))' "$WORK/reasons-$M.txt") || bail "can't read the generated reasons ($M)"
  [[ "$(jq length <<<"$reasons")" == "$total" ]] || bail "a generated reason was empty or held a newline ($M, seed $3)"
  # The generator itself is checked with the design's pattern: none of the generated reasons names exactly D-<n>.
  st=$(jq -r --arg p "$PAT" --arg id "D-$n" --argjson k "$PROP_N" '.[:$k][] | select(([scan($p)] | unique) == [$id])' <<<"$reasons") \
    || bail "jq can't check the generated reasons ($M)"
  if [[ -z "$st" ]]; then ok; else out=$st; bad "$M: R32: the generator made reasons that name exactly D-$n (seed $3)"; fi
  local d=""; for (( i = 1; i <= n; i++ )); do d+=$(entry "$i" "Which synthetic layout should part $i use?" "T$i"); done
  mkspec prop "$total" "$(log_head prop; printf '%s\n' "$d")"
  f=$(sfile prop)
  jq --argjson r "$reasons" '.tasks |= map(((.id | ltrimstr("T") | tonumber) - 1) as $i | . + {status: "blocked", reason: $r[$i]})' \
    "$f" > "$WORK/prop.json" || bail "can't block the property's tasks ($M)"
  cp "$WORK/prop.json" "$f" || bail "can't write the property's status file ($M)"
  [[ "$(jq '[.tasks[] | select(.status == "blocked")] | length' "$f")" == "$total" ]] || bail "the property's tasks aren't all blocked ($M)"
  ks decision answer prop "D-$n" --status decided --answer 'A, the small one.'
  code "$M: R32: the answer exits 0 with $total blocked tasks" 0
  [[ "$(jq '.tasks | length' "$f")" == "$total" ]] || bail "the property's status file lost tasks ($M)"
  res=$(jq -r --argjson r "$reasons" --argjson k "$PROP_N" '
    .tasks[] | ((.id | ltrimstr("T") | tonumber) - 1) as $i | select($i < $k)
    | select(.status != "blocked" or .reason != $r[$i]) | "\(.id): \(.status), reason now \(.reason // "null"), was \($r[$i])"' "$f" 2>&1) \
    || bail "can't read the property's tasks back ($M): $res"
  eq "$M: R32: none of $PROP_N generated reasons (seed $3) unblocked its task, every reason unchanged" "${res:-none}" none
  res=$(jq -r --argjson k "$PROP_N" '.tasks[] | select(((.id | ltrimstr("T") | tonumber) - 1) >= $k)
    | select(.status != "pending" or .reason != null) | "\(.id): \(.status) (\(.reason))"' "$f" 2>&1) \
    || bail "can't read the property's controls back ($M): $res"
  eq "$M: R32 control: the ${#CONTROLS[@]} reasons naming exactly D-$n are unblocked in the same answer" "${res:-none}" none
}
property_cases web 3 "$SEED"
property_cases workspace 12 "$((SEED + 1))"

finish
