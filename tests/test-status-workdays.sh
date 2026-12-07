#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown, jq and regexes
# Working-day forecasts (core-0-7-0-status T12, tasks.md T11, C-45: R19, R20, R21; design §8). On a scratch repo for
# each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root), one fixture, viewed under several kits:
#   History: five finished tasks (S, M, S, L, M: 10 points), the first started Fri 2026-12-04 09:00, finished Mon 7 to
#   Thu 10 Dec; now is Fri 2026-12-11 09:00. The span holds a weekend: 7 calendar days, 5 working days (mon-fri).
#   Milestones: M1 2 points left, M2 4, M3 9 (no targets).
#   1. R20, mon-fri (the web mock itself; a scratch copy of the workspace mock with the line added): the pace divides by
#      5 working days (span_days 5, per_day 2); the note says `working days (mon-fri)` and `at 2 points a working day`,
#      and the detail's forecast basis line says it too. The estimates count working days and land on one: M1 1 day,
#      Mon 2026-12-14 (one calendar day on would be Saturday); M2 2 days, Tue 12-15; M3 5 days, Fri 12-18.
#   2. R20, unset (the workspace mock itself; a scratch copy of the web mock without the line): every number and the
#      note are 0.6.2's, pinned below as literals (computed with the code before T12): span 7, per_day 10/7, M1 2 days
#      Sun 12-13, M2 3 days Mon 12-14, M3 7 days Fri 12-18.
#   3. R19, R20, invalid values (scratch copies of both mocks): the same calendar numbers as unset.
#   4. R21 [PROPERTY]: at least 5000 generated (value, start, d) triples, checked against a day-by-day count written
#      here: the estimate falls on a working day, exactly d working days lie in (start, estimate], and d is 0.6.2's
#      ceil(points left / pace). Driven through the public output (`kit-status <slug> --json`'s milestones[].forecast,
#      days and date), since design §8's walk lives inside milestone_view: per mock, a spec with 64 milestones (Mj
#      holds a chain of j S tasks, so 1 to 64 points) is viewed 40 times, each under a scratch kit with a generated
#      FORECAST_WORKDAYS (R19's examples first, then singles and ranges, wrapping ones included, in any case) and a
#      generated now. Each now falls 0 to 21 days after one of five history clusters (five finished tasks on the five
#      days before it, random sizes), spaced far enough apart that a view sees only its own cluster. Fixed seed,
#      printed; SEED=<n> replays another.
# Cases 1 and 4 fail until T12 lands; 2 and 3 pass before and after. Synthetic data only. SHOW=1 prints each command's
# output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-11T09:00:00Z
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS=""
KEY=FORECAST_WORKDAYS

# ---- Scratch kits: a copy of a mock's kit/ whose adapter.conf has no FORECAST_WORKDAYS line, plus the given lines --
scratch_kit() {  # scratch_kit <mock> <name> [lines...]: prints the copy's adapter.conf
  local mock=$1 name=$2 d lines; shift 2
  d="$WORK/kits/$mock-$name"
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$mock/kit" "$d/" || { echo "Bail out! can't copy the $mock mock" >&2; exit 2; }
  lines=$(grep -v "^$KEY=" "$d/kit/adapter.conf") || (( $? == 1 )) || { echo "Bail out! can't read $d/kit/adapter.conf" >&2; exit 2; }
  printf '%s\n' "$lines" > "$d/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

setup() {  # setup <mock> <dir>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>, and cd there
  M=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  ROOT="$WORK/$2"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  cd "$ROOT" || exit 2
}
spec() {  # spec <slug> <requirements.md text> <plan.md text>: init and sync it
  local d="$SPECS/$1"; mkdir -p "$d"
  printf '%s\n' "$2" > "$d/requirements.md"
  printf '%s\n' "$3" > "$d/plan.md"
  run "$KS" init "$1"; code "$M: init $1" 0
  run "$KS" sync "$1"; code "$M: sync $1" 0
}
done_at() {  # done_at <slug> <task> <timestamp>
  run "$KS" set "$1" task "$2" 'done' --at "$3"; code "$M: $1 $2 done at $3" 0
}
MS_HDR='## Milestones'$'\n''| id | milestone | target |'$'\n''|---|---|---|'
TI_HDR='## Task index'$'\n''| id | size | deps | milestones | goal |'$'\n''|---|---|---|---|---|'

# ---- 1-3: the fixture ---------------------------------------------------------------------------------------------
NOTE_062='estimate from 5 tasks finished over the last 7 days in this repo, at 1.4 points a day (S=1 M=2 L=4); tasks only, not review or deploy'
TP_062='{"ok":true,"tasks":5,"days":4,"points":10,"span_days":7,"per_day":"10/7"}'
MS_062='[{"id":"M1","points_left":2,"forecast":{"days":2,"date":"2026-12-13"}},{"id":"M2","points_left":4,"forecast":{"days":3,"date":"2026-12-14"}},{"id":"M3","points_left":9,"forecast":{"days":7,"date":"2026-12-18"}}]'
TP_MF='{"ok":true,"tasks":5,"days":4,"points":10,"span_days":5,"per_day":2}'
MS_MF='[{"id":"M1","points_left":2,"forecast":{"days":1,"date":"2026-12-14"}},{"id":"M2","points_left":4,"forecast":{"days":2,"date":"2026-12-15"}},{"id":"M3","points_left":9,"forecast":{"days":5,"date":"2026-12-18"}}]'

view_as() {  # view_as <label> <adapter.conf>: the fixture's view under that kit, into V (and the detail into out)
  V=$(KIT_ADAPTER=$2 "$KS" next --json 2>&1) || true
  run env KIT_ADAPTER="$2" "$KS" next; code "$M ($1): the detail prints" 0
}
tp_of() {  # the pace's numbers; a per_day of exactly 10/7 reads "10/7"
  jq -c '.throughput | {ok, tasks, days, points, span_days, per_day: (.per_day | if . == 10 / 7 then "10/7" else . end)}' \
    <<<"$V" 2>/dev/null || echo "(no json: $V)"
}
ms_of() { jq -c '[.milestones[] | {id, points_left, forecast}]' <<<"$V" 2>/dev/null || echo "(no json)"; }
note_of() { jq -r '.throughput.note' <<<"$V" 2>/dev/null || echo "(no json)"; }

calendar_case() {  # calendar_case <label> <adapter.conf>: every number and the note are 0.6.2's
  view_as "$1" "$2"
  eq "$M ($1): the pace is 0.6.2's (7 calendar days, 10/7 points a day)" "$(tp_of)" "$TP_062"
  eq "$M ($1): the note is 0.6.2's" "$(note_of)" "$NOTE_062"
  eq "$M ($1): the milestone estimates are 0.6.2's, in calendar days" "$(ms_of)" "$MS_062"
  has "$M ($1): the detail's forecast basis is 0.6.2's" "forecast basis: estimate from 5 tasks finished over the last 7 days in this repo, at 1\.4 points a day \(S=1 M=2 L=4\); tasks only, not review or deploy"
  hasnt "$M ($1): nothing says working days" '[Ww]orking day'
}
workdays_case() {  # workdays_case <label> <adapter.conf>: mon-fri
  local n
  view_as "$1" "$2"
  has "$M ($1): the detail's forecast basis says working days (mon-fri)" 'forecast basis: .*working days \(mon-fri\)'
  eq "$M ($1): the pace divides by the 5 working days in a span holding a weekend (span_days 5, per_day 2)" "$(tp_of)" "$TP_MF"
  n=$(note_of)
  out=$n; has "$M ($1): the note says working days (mon-fri)" 'working days \(mon-fri\)'
  out=$n; has "$M ($1): the note gives the pace per working day" 'at 2 points a working day'
  out=$n; hasnt "$M ($1): the note no longer says points a day" 'points a day'
  eq "$M ($1): the estimates count working days and land on one (M1 Mon 12-14, not Sat 12-12)" "$(ms_of)" "$MS_MF"
}

fixture() {  # fixture <mock>
  local mock=$1 bad a
  setup "$mock" "$mock"
  spec past "# past"$'\n\n'"Synthetic."$'\n\n'"$MS_HDR"$'\n''| M1 | one | none |' \
    "# Plan"$'\n\n'"$TI_HDR"$'\n''| H1 | S | - | - | first |'$'\n''| H2 | M | - | - | second |'$'\n''| H3 | S | - | - | third |'$'\n''| H4 | L | - | - | fourth |'$'\n''| H5 | M | - | - | fifth |'
  run "$KS" set past task H1 start --at 2026-12-04T09:00:00Z; code "$M: past H1 started Fri 12-04" 0
  done_at past H1 2026-12-07T09:00:00Z
  done_at past H2 2026-12-08T09:00:00Z
  done_at past H3 2026-12-09T09:00:00Z
  done_at past H4 2026-12-10T09:00:00Z
  done_at past H5 2026-12-10T15:00:00Z
  spec next "# next"$'\n\n'"Synthetic."$'\n\n'"$MS_HDR"$'\n''| M1 | one | none |'$'\n''| M2 | two | none |'$'\n''| M3 | three | none |' \
    "# Plan"$'\n\n'"$TI_HDR"$'\n''| N1 | M | - | M1 | a |'$'\n''| N2 | L | - | M2 | b |'$'\n''| N3 | L | - | M3 | c |'$'\n''| N4 | L | - | M3 | d |'$'\n''| N5 | S | - | M3 | e |'

  if [[ $mock == web ]]; then
    a=$(grep -c "^$KEY=mon-fri\$" "$CORE/tests/mocks/web/kit/adapter.conf")
    eq "web: the mock itself sets $KEY=mon-fri" "$a" 1
    workdays_case "the mock, mon-fri" "$CORE/tests/mocks/web/kit/adapter.conf"
    calendar_case "a copy without the line" "$(scratch_kit web unset)"
    calendar_case "a copy with the line empty" "$(scratch_kit web empty "$KEY=")"
  else
    a=$(grep -c "^$KEY=" "$CORE/tests/mocks/workspace/kit/adapter.conf")
    eq "workspace: the mock itself has no $KEY line" "$a" 0
    calendar_case "the mock, unset" "$CORE/tests/mocks/workspace/kit/adapter.conf"
    workdays_case "a copy with mon-fri" "$(scratch_kit workspace monfri "$KEY=mon-fri")"
  fi
  for bad in mon-funday 'mon,,fri' 'sat-'; do
    calendar_case "invalid $bad" "$(scratch_kit "$mock" "bad-${bad//[^a-z]/_}" "$KEY=$bad")"
  done
}
fixture web
fixture workspace

# ---- 4: R21 [PROPERTY] --------------------------------------------------------------------------------------------
SEED=${SEED:-21021}; RANDOM=$SEED
NMS=64 CLUSTERS=5 PER=8   # milestones per view; history clusters and views per cluster, per mock (2 x 5 x 8 x 64 = 5120)
WANT=5000
R=0
rnd() { R=$(( RANDOM % $1 )); }
DAYS=(sun mon tue wed thu fri sat)
SIZES=(S M L)
EXAMPLES=(mon-fri sun-thu 'mon,tue,thu' fri-mon MON-FRI)
VAL="" MASK=""
gen_value() {  # gen_value <i>: a valid FORECAST_WORKDAYS in VAL and its days (index 0 = Sunday) in MASK, worked out here
  local i=$1 n k a b tok w ex
  local -a on=(false false false false false false false) toks=()
  if (( i < ${#EXAMPLES[@]} )); then
    ex=${EXAMPLES[i]}
    case ${ex,,} in
      mon-fri) on=(false true true true true true false) ;;
      sun-thu) on=(true true true true true false false) ;;
      'mon,tue,thu') on=(false true true false true false false) ;;
      fri-mon) on=(true true false false false true true) ;;
    esac
    VAL=$ex
  else
    rnd 3; n=$(( R + 1 ))
    for (( k = 0; k < n; k++ )); do
      rnd 7; a=$R
      rnd 2
      if (( R == 0 )); then
        tok=${DAYS[a]}; on[a]=true
      else
        rnd 6; b=$(( (a + 1 + R) % 7 ))
        tok="${DAYS[a]}-${DAYS[b]}"
        for (( w = a; ; w = (w + 1) % 7 )); do on[w]=true; (( w == b )) && break; done
      fi
      rnd 3
      case $R in 1) tok=${tok^^} ;; 2) tok=${tok^} ;; esac
      toks+=("$tok")
    done
    VAL=$(IFS=,; printf '%s' "${toks[*]}")
  fi
  MASK="[$(IFS=,; printf '%s' "${on[*]}")]"
}
iso() { jq -rn --argjson e "$1" '$e | todate'; }  # iso <epoch>: 2027-10-01T09:00:00Z

ORACLE='
  def eday: . + "T00:00:00Z" | fromdateiso8601 / 86400 | floor;
  def wday: (. + 4) % 7;   # 1970-01-01 was a Thursday; 0 = Sunday
  . as $r
  | if $r.f == null or $r.f.days == null or $r.f.date == null then {ok: false, why: "no estimate", r: $r}
    else ($r.today | eday) as $s | ($r.f.date | eday) as $e
      | ([range($s + 1; $e + 1) | select($r.mask[wday])] | length) as $count
      | (($r.pts / $r.per) | ceil) as $d
      | if $r.f.days < 1 then {ok: false, why: "d < 1", r: $r}
        elif $r.f.days != $d then {ok: false, why: "d is not ceil(points left / pace) = \($d)", r: $r}
        elif $e <= $s then {ok: false, why: "the estimate is not after the start", r: $r}
        elif ($r.mask[$e | wday] | not) then {ok: false, why: "the estimate is not a working day", r: $r}
        elif $count != $r.f.days then {ok: false, why: "\($count) working days lie in (start, estimate], not d", r: $r}
        else {ok: true} end
    end'

r21() {  # r21 <mock>: appends this mock's triples to $WORK/r21.jsonl
  local mock=$1 c k j base t e now today kit v req plan rows i=0 calls=0 sz
  setup "$mock" "$mock-r21"
  req="# prop"$'\n\n'"Synthetic."$'\n\n'"$MS_HDR"; plan="# Plan"$'\n\n'"$TI_HDR"
  for (( j = 1; j <= NMS; j++ )); do
    req+=$'\n'"| M$j | m$j | none |"
    if (( j == 1 )); then plan+=$'\n'"| P1 | S | - | M1 | step 1 |"; else plan+=$'\n'"| P$j | S | P$((j - 1)) | M$j | step $j |"; fi
  done
  spec prop "$req" "$plan"
  kit=$(scratch_kit "$mock" r21)
  rows=$(cat "$kit") || { echo "Bail out! can't read $kit" >&2; exit 2; }
  if [[ $mock == web ]]; then t=2027-10-01; else t=2025-11-03; fi
  base=$(jq -rn --arg t "$t" '$t + "T09:00:00Z" | fromdateiso8601') || { echo "Bail out! jq can't read a date" >&2; exit 2; }
  for (( c = 0; c < CLUSTERS; c++ )); do
    # Five finished tasks on the five days before base; then views 0 to 21 days after it, at any hour.
    plan="# Plan"$'\n\n'"$TI_HDR"
    for (( k = 1; k <= 5; k++ )); do rnd 3; sz=${SIZES[R]}; plan+=$'\n'"| H$k | $sz | - | - | history $k |"; done
    spec "hist-$c" "# hist $c"$'\n\n'"Synthetic."$'\n\n'"$MS_HDR"$'\n''| M1 | one | none |' "$plan"
    for (( k = 1; k <= 5; k++ )); do done_at "hist-$c" "H$k" "$(iso $(( base - (6 - k) * 86400 )))"; done
    for (( k = 0; k < PER; k++ )); do
      gen_value "$i"; i=$((i + 1))
      printf '%s\n%s=%s\n' "$rows" "$KEY" "$VAL" > "$kit"
      rnd 22; e=$(( base - 9 * 3600 + R * 86400 )); rnd 24; e=$(( e + R * 3600 ))
      now=$(iso "$e"); today=${now:0:10}
      v=$(KIT_STATUS_NOW=$now KIT_ADAPTER=$kit "$KS" prop --json 2>&1)
      if ! jq -c --arg val "$VAL" --argjson mask "$MASK" --arg today "$today" --arg mock "$mock" \
          '.throughput as $tp | .milestones[]
           | {mock: $mock, val: $val, mask: $mask, today: $today, pts: .points_left, per: $tp.per_day, f: .forecast}' \
          <<<"$v" >> "$WORK/r21.jsonl" 2>/dev/null; then
        out="$VAL at $now: $v"; bad "$M: R21: kit-status prop --json under $KEY=$VAL at $now"
        continue
      fi
      calls=$((calls + 1))
    done
    rnd 180; base=$(( base + (60 + R) * 86400 ))
  done
  out="$calls views"; eq "$M: R21 ran every view" "$calls" "$(( CLUSTERS * PER ))"
}
: > "$WORK/r21.jsonl"
r21 web
r21 workspace
res=$(jq -sc "[.[] | $ORACLE] as \$a | {n: (\$a | length), bad: (\$a | map(select(.ok | not)) | length), first: (\$a | map(select(.ok | not)) | .[0:3])}" "$WORK/r21.jsonl" 2>&1) \
  || res='{"n":0,"bad":1,"first":"the oracle failed"}'
n=$(jq -r .n <<<"$res" 2>/dev/null); nbad=$(jq -r .bad <<<"$res" 2>/dev/null)
printf '# R21: seed %s, %s (value, start, d) triples over both mocks, %s failing\n' "$SEED" "${n:-0}" "${nbad:-?}"
if [[ "${nbad:-?}" == 0 ]]; then ok
else
  out="the first failures: $(jq -c '.first[]?' <<<"$res" 2>/dev/null || printf '%s' "$res")"
  bad "R21 (seed $SEED): every estimate falls on a working day, d working days after the start (${nbad:-?} of ${n:-0} fail)"
fi
out="${n:-0} triples"
if (( ${n:-0} >= WANT )); then ok; else bad "R21 (seed $SEED): at least $WANT triples checked"; fi

finish
