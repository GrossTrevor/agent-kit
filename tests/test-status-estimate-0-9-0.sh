#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and awk programs that must stay literal
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-metrics T3 (R12 to R18): `kit-status estimate <slug> [--budget <duration>] [--json]`, run through
# $CORE/bin/kit-status by path on scratch repos for both mock kits, with Hawthorne run files and streams copied from
# tests/fixtures/metrics/estimate/ (synthetic, hand-written) or generated here (R14).
#
# The contract this test pins:
#   Markdown (no --json):
#     - a basis line holding "based on <n> finished tasks over <m> nights in this repo, <first> to <last>" (task and
#       night may be singular; with no counted run the line ends at "in this repo" and isn't checked further). <n> is
#       the done tasks of the counted runs, <m> the counted runs (readable, with at least one done task), <first> and
#       <last> their earliest and latest `created` dates. It comes before every figure line: a line holding `$`, `%`,
#       a table row (`|`), or a duration (`<h>h`, `<m>m`) other than the budget line.
#     - a line holding "tasks left" (the count); a line holding "budget" and the --budget text as given (default `8h`).
#     - the source of the tasks: "status file" (from the status file), "plan.md" (plan.md's Task index, no status
#       file), or "tasks.md" and "as M" (tasks.md's boxes counted as M: no plan, whether or not there is a status file).
#     - enough history: one table. Column headers (lowercased, first match): time /time|wall|hour/, nights
#       /night|stage/, $ /cost|[$]|usd/, limit /seven|7-day|limit/. Rows by their first cell (lowercased, `*`
#       removed): attended, hawthorne, moab. A time cell shows `<a> to <b>` as durations `<h>h <mm>m` (or `<h>h`,
#       `<m>m`); attended's time cell says "not estimated" and, on the same line, "measured" (the reason). A $ cell
#       shows two `$<x>` figures; a limit cell two `<x>%` figures (percent of the seven-day window). Moab's nights
#       cell holds only its number of nights. The output says "lower bound" (the limit share). A size with no done
#       task in history gets a line holding "scaled" and the size letter.
#     - too little history (fewer than 5 finished tasks or fewer than 3 counted runs): a line holding "too little
#       history" with both counts and both thresholds (5 and 3); no `$`, no `%`, no table; every line holding a digit
#       is the basis line, a "too little history" line, the budget line or the "tasks left" line.
#     - one line holding "recommend" (case-insensitive): the mode by name (Attended, Hawthorne, Moab); for rule 1,
#       `/decide <slug>`; for Moab, "<n> stage(s)"; for rules 3 and 4 with too little history, exactly
#       `Hawthorne or Moab: too little history to say`.
#   --json: stdout is one JSON object and nothing else. Keys read here:
#     budget (the text given), budget_seconds; tasks_left: {source: "status"|"plan"|"tasks", count, sizes: {S, M, L}};
#     basis: {tasks, nights, first, last}; too_little_history (bool); scaled: [size letters scaled for want of
#     history, among the tasks left]; modes: {attended: {minutes: null, usd, limit7, and a string holding "not
#     estimated"}, hawthorne: {minutes, usd, limit7}, moab: {minutes, nights, usd, limit7}}, each range {p25, p75};
#     minutes in minutes, usd in dollars, limit7 a fraction of the window (a percentage is accepted too);
#     recommendation ("attended", "hawthorne", "moab", or "hawthorne or moab", compared lowercased); stages (Moab's
#     count, else anything); reason (a string; rule 1's holds `/decide <slug>`). With too little history no number
#     sits anywhere but under basis, tasks_left, budget_seconds or thresholds.
#   Every task done: exit 0, stdout holds "nothing left to estimate".
#   Exit 2, empty stdout: no spec directory, no slug, --budget 0 / 0h / 0h0m0s / 08h / 1h08m / 1234567 / x / none
#   given, --frob, an extra argument. Neighbours exit 0: --budget 90m, 1h30m, 8h, 999999, 52800.
#   `lib/status/estimate.sh` can be sourced alone and defines `_kse_seconds <text>`: prints the seconds, or fails
#   with nothing on stdout. It equals `hw_seconds` (lib/hawthorne/run.sh) on hw_seconds' clean inputs (plain 1 to 6
#   digits and groups of 1 to 6 digits, neither with a leading zero, units h m s in any order, repeated). It never
#   names lib/kit-common.sh, and bin/kit-status' module loop doesn't load it.
#   --help lists `kit-status estimate <slug>` and --budget; AGENTS.md's kit-status range prints exactly --help.
#   estimate writes nothing (the repo, HOME and the transcripts root are equal before and after).
#
# The history fixture (five run files; ratio = done minutes / (used_seconds / 60); limit = last - first utilization):
#   2026-11-02  S 20, M 60 done             $6   9600 s  ratio 0.5   limit 0.10 -> 0.20 = 0.10   $3 a task
#   2026-11-09  S 40, M 80, M 120 done,     $12  36000 s ratio 0.4   limit 0.30 -> 0.36 = 0.06   $4 a task
#               L parked
#   2026-11-16  M 100, S 30 done            $4   0 s (no ratio)      limit 0.5 -> 0.2: reset     $2 a task
#   2026-11-23  M 40 done                   $5   2400 s  ratio 1.0   limit 0.40 -> 0.52 = 0.12   $5 a task
#   2026-11-30  M parked, nothing done: not a counted run (no stream)
#   Basis: 8 finished tasks over 4 nights, 2026-11-02 to 2026-11-23.
#   Per size (nearest rank): S [20,30,40] p25 20, p75 40. M [40,60,80,100,120] p25 60, p75 100. L: none, so M x 2:
#   120, 200 (scaled). Ratio: median of [0.4, 0.5, 1.0] = 0.5.
#   Spec demo: T1 S (done), T2 S, T3 M, T4 M, T5 L: 4 left. Hawthorne: (20+60+60+120)/0.5 = 520 min to
#   (40+100+100+200)/0.5 = 880 min. Budget 8h (480 min): Moab, nights ceil(520/480) = 2 to ceil(880/480) = 2, 2 stages.
#   $: per task [2,3,4,5]: p25 2, p75 4, times 4 left = $8 to $16 (every mode). Limit per night [0.06,0.10,0.12]: p25
#   0.06, p75 0.12. Hawthorne 6% to 12%; Moab and attended times the nights (2): 12% to 24%.
#   --budget 14h40m (880 min): Hawthorne (p75 fits); 14h39m: Moab, 2 stages; 4h: Moab, 4 stages.
# R14 [PROPERTY]: generated histories (fixed seed, printed; SEED=<n> replays another), at least 100, over both mocks.
# KEEP=1 keeps $WORK. Needs no git history and no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW METRICS_FILE KIT_METRICS_TRANSCRIPTS
unset CORE_HOME KIT_ADAPTER WORKSPACE_MODE WORKSPACE_REPOS BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_STATUS_NOW MOAB_NOW
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
mkdir -p "$HOME" "$WORK/transcripts"
export KIT_METRICS_TRANSCRIPTS="$WORK/transcripts"
export KIT_STATUS_NOW=2026-12-21T09:00:00Z
KS="$CORE/bin/kit-status"
FIX="$CORE/tests/fixtures/metrics/estimate"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
OUT="$WORK/out.txt" ERR="$WORK/err.txt" MD="$WORK/md.txt" JS="$WORK/js.txt"
FIVE=(20261102T200000Z 20261109T200000Z 20261116T200000Z 20261123T200000Z 20261130T200000Z)
A="" D="" SP=""

# ---- Setup ------------------------------------------------------------------------------------------------------------
use() {  # use web|ws <dir>: a kit-enabled repo (web) or workspace (ws) at <dir>; later helpers act on it
  if [[ $1 == web ]]; then
    A=$WEB_A D=$2 SP=docs/specs
    new_git "$D"; mkdir -p "$D/.kit"; : > "$D/.kit/mock.conf"
    git -C "$D" add -A; git -C "$D" commit -qm enable
  else
    A=$WS_A D=$2 SP=specs
    mkdir -p "$D/.wskit"; : > "$D/.wskit/kit.conf"
    new_git "$D/src/a"
  fi
}
hist() {  # hist <run id>...: the fixture's run files, and their streams where there is one, into $D/.agent/hawthorne
  local id
  mkdir -p "$D/.agent/hawthorne"
  for id in "$@"; do
    cp "$FIX/run-$id.json" "$D/.agent/hawthorne/"
    [[ -f "$FIX/stream-$id.jsonl" ]] && cp "$FIX/stream-$id.jsonl" "$D/.agent/hawthorne/"
  done
  return 0
}
plan() {  # plan <slug> "<id> <size>"...: requirements.md and plan.md with that Task index
  local s=$1 r; shift
  mkdir -p "$D/$SP/$s"
  printf '# %s\n\nSynthetic.\n' "$s" > "$D/$SP/$s/requirements.md"
  { printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|'
    for r in "$@"; do printf '| %s | %s | - | - | a synthetic goal |\n' "${r% *}" "${r#* }"; done; } > "$D/$SP/$s/plan.md"
}
boxes() {  # boxes <slug> <line>...: tasks.md
  local s=$1; shift
  mkdir -p "$D/$SP/$s"
  [[ -f "$D/$SP/$s/requirements.md" ]] || printf '# %s\n\nSynthetic.\n' "$s" > "$D/$SP/$s/requirements.md"
  printf '%s\n' '# Tasks' '' "$@" > "$D/$SP/$s/tasks.md"
}
ks() {  # ks <args...>: kit-status in $D; stdout in $OUT, stderr in $ERR, the exit code in rc, both in $out
  ( cd "$D" && KIT_ADAPTER="$A" "$KS" "$@" ) > "$OUT" 2> "$ERR"
  rc=$?
  out="exit $rc; stdout:"$'\n'"$(head -c 4000 "$OUT")"$'\n'"stderr: $(head -c 1500 "$ERR")"
  return 0
}
track() {  # track <slug> [done id]...: init and sync its status file, then mark those tasks done
  local s=$1 t; shift
  ks init "$s"; code "setup: init $s" 0
  ks sync "$s"; code "setup: sync $s" 0
  for t in "$@"; do ks set "$s" task "$t" 'done'; code "setup: $s $t done" 0; done
}
md() { ks estimate "$@"; cp "$OUT" "$MD"; }            # md <args...>: estimate's markdown, kept in $MD
js() { ks estimate "$@" --json; cp "$OUT" "$JS"; }     # js <args...>: estimate --json, kept in $JS
snap() {  # every path under <dir> but .git, and each file's hash
  ( cd "$1" || exit 1
    find . -path ./.git -prune -o -print | LC_ALL=C sort
    find . -path ./.git -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum )
}

# ---- Reading the output -----------------------------------------------------------------------------------------------
jv() { jq -c "$1" < "$JS" 2>/dev/null; }   # jv <jq filter>: on $JS
# jn <label> <jq filter> <want> [pct]: a JSON number near <want>; with pct, a fraction or its percentage
jn() {
  local v; v=$(jv "$2")
  if [[ -n "$v" ]] && jq -en --argjson v "$v" --argjson w "$3" --arg p "${4:-}" \
      'def ab: if . < 0 then -. else . end; ($v | type) == "number"
       and ((($v - $w) | ab) <= 1e-6 * ([1, ($w | ab)] | max) or ($p == "pct" and (($v - $w * 100) | ab) <= 1e-4 * ([1, ($w | ab)] | max)))' >/dev/null 2>&1
  then ok; else out="$2 = ${v:-<nothing>}; wanted $3${4:+ (a fraction or its percentage)}"; bad "$1"; fi
}
one_obj() {  # one_obj <label>: $JS is exactly one JSON object
  local v; v=$(jq -s -c 'length == 1 and (.[0] | type == "object")' < "$JS" 2>/dev/null)
  out=$(head -c 2000 "$JS"); eq "$1: stdout is one JSON object and nothing else" "${v:-false}" true
}
# tcell <row ERE> <column ERE>: a cell of the markdown's first table, by its row's first cell and its column's header
tcell() {
  awk -v rk="$1" -v ch="$2" '
    /^[[:space:]]*\|/ {
      line = $0; sub(/^[[:space:]]*\|/, "", line); sub(/\|[[:space:]]*$/, "", line); n = split(line, c, "|")
      for (i = 1; i <= n; i++) gsub(/^[[:space:]]+|[[:space:]]+$/, "", c[i])
      k = tolower(c[1]); gsub(/\*/, "", k)
      if (!hdr) { hdr = 1; for (i = 1; i <= n; i++) if (!col && tolower(c[i]) ~ ch) col = i; next }
      if (c[1] ~ /^:?-+:?$/) next
      if (col && k ~ rk) { print c[col]; exit }
      next
    }
    hdr { exit }' "$MD"
}
durs() {  # durs <text>: the minutes of each duration it shows (<h>h <mm>m, <h>h or <m>m), one a line
  grep -oE '[0-9]+h( ?[0-9]+m)?|[0-9]+m' <<<"$1" \
    | awk '{ h = 0; m = 0; if (match($0, /[0-9]+h/)) h = substr($0, RSTART, RLENGTH - 1)
             if (match($0, /[0-9]+m/)) m = substr($0, RSTART, RLENGTH - 1); print h * 60 + m }'
}
money() { grep -oE '[$][0-9][0-9,]*(\.[0-9]+)?' <<<"$1" | tr -d '$,'; }   # money <text>: each $ figure
pcts() { grep -oE '[0-9]+(\.[0-9]+)?%' <<<"$1" | tr -d '%'; }             # pcts <text>: each % figure
# near2 <label> <figures, one a line> <want lo> <want hi> [tolerance]: exactly two figures, each near its value. With no
# tolerance a figure is compared at its own rounding (half its last decimal place).
near2() {
  local v
  v=$(awk -v lo="$3" -v hi="$4" -v tol="${5:-}" 'NF { n++; x[n] = $1 }
    END { if (n != 2) { print "not two figures"; exit }
          for (i = 1; i <= 2; i++) { w = (i == 1) ? lo : hi; p = index(x[i], "."); d = p ? length(x[i]) - p : 0
            t = (tol != "") ? tol : 0.5 * 10 ^ (-d) + 1e-9
            if (x[i] - w > t || w - x[i] > t) print "figure " i " is " x[i] ", wanted " w } }' <<<"$2")
  out="figures: $(tr '\n' ' ' <<<"$2")"$'\n'"$v"; [[ -z "$v" ]] && ok || bad "$1"
}
basis_re() {  # basis_re <n> <m> [<first> <last>]: the basis line's ERE
  local r="based on $1 finished tasks? over $2 nights? in this repo"
  [[ -n "${3:-}" ]] && r+=", $3 to $4"
  printf '%s' "$r"
}
basis_first() {  # basis_first <label>: on $MD, the basis line comes before every figure line
  local v
  v=$(awk '!b && /based on [0-9]+ finished task/ { b = NR }
    { l = tolower($0); fig = ($0 ~ /[$%]/ || $0 ~ /^[[:space:]]*\|/ || ($0 ~ /[0-9]h|[0-9]m([^a-z]|$)/ && l !~ /budget/)) }
    fig && !b { print NR ": " $0; exit }
    END { if (!b) print "no basis line" }' "$MD")
  out=$(head -c 3000 "$MD"); eq "$1: the basis line comes before every figure (R14)" "$v" ""
}
rec_line() { grep -iE 'recommend' "$MD" | head -n1; }   # the recommendation line
mdhas() { out=$(cat "$MD"); has "$@"; }                 # mdhas <label> <ERE>: on $MD
mdhasnt() { out=$(cat "$MD"); hasnt "$@"; }

# ---- R13: the fixed history, on spec demo (4 tasks left: S, M, M, L; from its status file) ----------------------------
r13() {  # r13 <mock label>: $D holds the fixture's history and spec demo
  local m=$1 c
  md demo
  code "$m R13: estimate demo: exit 0" 0
  mdhas "$m R14: the basis line, with the counted runs only" "$(basis_re 8 4 2026-11-02 2026-11-23)"
  basis_first "$m"
  mdhas "$m R12: the tasks come from the status file" 'status file'
  mdhas "$m R12: the tasks-left line" '[Tt]asks left'
  out=$(grep -i budget "$MD"); has "$m R12: the budget is named, default 8h" '(^|[^0-9])8h'
  c=$(tcell '^hawthorne$' 'time|wall|hour')
  near2 "$m R13: Hawthorne time = sum of per-size p25 / p75 over the median ratio (520 to 880 min)" "$(durs "$c")" 520 880 1
  c=$(tcell '^moab$' 'time|wall|hour')
  near2 "$m R13: Moab time is Hawthorne's" "$(durs "$c")" 520 880 1
  c=$(tcell '^moab$' 'night|stage')
  out="cell: $c"; [[ -n "$c" ]] && ! grep -oE '[0-9]+' <<<"$c" | grep -vxq 2 && ok || bad "$m R13: Moab's nights are ceil(time / budget) = 2"
  c=$(tcell '^attended$' 'time|wall|hour')
  out="cell: $c"; grep -qi 'not estimated' <<<"$c" && ok || bad "$m R13: attended time says not estimated"
  out=$(grep -i 'not estimated' "$MD"); has "$m R13: with its reason (wall time isn't measured)" '[Nn]ot estimated.*measured'
  [[ -z "$(durs "$c")" ]] && ok || { out="cell: $c"; bad "$m R13: attended time shows no duration"; }
  for c in attended hawthorne moab; do
    near2 "$m R13: $c \$ = p25 and p75 of \$ per finished task times 4 left (\$8 to \$16)" "$(money "$(tcell "^$c\$" 'cost|[$]|usd')")" 8 16
  done
  near2 "$m R13: Hawthorne's seven-day share is one night's (6% to 12%)" "$(pcts "$(tcell '^hawthorne$' 'seven|7-day|limit')")" 6 12
  near2 "$m R13: Moab's seven-day share is times its nights (12% to 24%)" "$(pcts "$(tcell '^moab$' 'seven|7-day|limit')")" 12 24
  near2 "$m R13: attended's seven-day share is Moab's (12% to 24%)" "$(pcts "$(tcell '^attended$' 'seven|7-day|limit')")" 12 24
  mdhas "$m R13: the limit share is labelled a lower bound" '[Ll]ower bound'
  out=$(grep -i scaled "$MD"); has "$m R13: L, with no history, says it was scaled" '(^|[^A-Za-z])L([^A-Za-z]|$)'
  out=$(rec_line); has "$m R15: over the budget: Moab, with 2 stages" 'Moab.*(^|[^0-9])2 stages?'

  js demo
  code "$m R17: estimate demo --json: exit 0" 0
  one_obj "$m R17"
  eq "$m R17: the four keys are there" "$(jv '[has("basis"), has("modes"), has("recommendation"), has("reason"), has("too_little_history")]')" '[true,true,true,true,true]'
  eq "$m R14 --json: the basis" "$(jv '.basis | {tasks, nights, first, last}')" '{"tasks":8,"nights":4,"first":"2026-11-02","last":"2026-11-23"}'
  eq "$m R14 --json: enough history" "$(jv .too_little_history)" false
  eq "$m R12 --json: tasks left from the status file" "$(jv '.tasks_left | {source, count, sizes: (.sizes | {S, M, L})}')" \
    '{"source":"status","count":4,"sizes":{"S":1,"M":2,"L":1}}'
  eq "$m R12 --json: the budget, default 8h" "$(jv '[.budget, .budget_seconds]')" '["8h",28800]'
  for c in hawthorne moab; do
    jn "$m R13 --json: $c minutes p25" ".modes.$c.minutes.p25" 520
    jn "$m R13 --json: $c minutes p75" ".modes.$c.minutes.p75" 880
  done
  eq "$m R13 --json: Moab's nights" "$(jv '.modes.moab.nights | {p25, p75}')" '{"p25":2,"p75":2}'
  eq "$m R13 --json: attended minutes are null" "$(jv '.modes.attended | has("minutes") and .minutes == null')" true
  eq "$m R13 --json: attended says not estimated" "$(jv '[.modes.attended | .. | strings | select(test("not estimated"))] | length > 0')" true
  for c in attended hawthorne moab; do
    jn "$m R13 --json: $c usd p25" ".modes.$c.usd.p25" 8
    jn "$m R13 --json: $c usd p75" ".modes.$c.usd.p75" 16
  done
  jn "$m R13 --json: hawthorne limit7 p25" '.modes.hawthorne.limit7.p25' 0.06 pct
  jn "$m R13 --json: hawthorne limit7 p75" '.modes.hawthorne.limit7.p75' 0.12 pct
  for c in attended moab; do
    jn "$m R13 --json: $c limit7 p25" ".modes.$c.limit7.p25" 0.12 pct
    jn "$m R13 --json: $c limit7 p75" ".modes.$c.limit7.p75" 0.24 pct
  done
  eq "$m R13 --json: only L is scaled" "$(jv .scaled)" '["L"]'
  eq "$m R15 --json: Moab, 2 stages" "$(jv '[(.recommendation | ascii_downcase), .stages]')" '["moab",2]'
  eq "$m R15 --json: a reason" "$(jv '.reason | type == "string" and length > 0')" true

  ks estimate demo --json; cp "$OUT" "$WORK/again.json"
  eq "$m R17: KIT_STATUS_NOW gives the same --json twice" "$(cat "$WORK/again.json")" "$(cat "$JS")"
  ks estimate demo; cp "$OUT" "$WORK/again.md"
  eq "$m R17: and the same markdown twice" "$(cat "$WORK/again.md")" "$(cat "$MD")"
}

# ---- R12: where the tasks left come from (no status file: plan.md; no plan either: tasks.md) --------------------------
r12() {  # r12 <mock label>: specs planned (plan, T1 ticked), boxes (tasks.md only), boxst (status file, tasks.md, no plan)
  local m=$1
  md planned
  code "$m R12: plan.md without a status file: exit 0" 0
  mdhas "$m R12: says the tasks come from plan.md" 'plan\.md'
  js planned
  eq "$m R12 --json: plan.md's Task index, T1 ticked in tasks.md" "$(jv '.tasks_left | {source, count, sizes: (.sizes | {S, M, L})}')" \
    '{"source":"plan","count":3,"sizes":{"S":0,"M":2,"L":1}}'
  md boxes
  code "$m R12: tasks.md only: exit 0" 0
  out=$(grep -iE 'tasks\.md' "$MD"); has "$m R12: says tasks.md's tasks count as M" 'as M([^A-Za-z]|$)'
  js boxes
  eq "$m R12 --json: tasks.md's unticked boxes, as M" "$(jv '.tasks_left | {source, count, sizes: (.sizes | {S, M, L})}')" \
    '{"source":"tasks","count":3,"sizes":{"S":0,"M":3,"L":0}}'
  md boxst
  code "$m R12: a status file but no plan: exit 0" 0
  out=$(grep -iE 'tasks\.md' "$MD"); has "$m R12: no plan: says tasks.md's tasks count as M" 'as M([^A-Za-z]|$)'
  js boxst
  eq "$m R12 --json: sizes null count as M" "$(jv '.tasks_left | {count, sizes: (.sizes | {S, M, L})}')" '{"count":2,"sizes":{"S":0,"M":2,"L":0}}'
  eq "$m R12 --json: the source is the status file or tasks.md" "$(jv '.tasks_left.source | IN("status", "tasks")')" true
}

specs_r12() {
  plan planned "T1 S" "T2 M" "T3 L" "T4 M"
  boxes planned '- [x] T1 first' '- [ ] T2 second' '- [ ] T3 third' '- [ ] T4 fourth'
  boxes boxes '- [x] T1 first' '- [ ] T2 second' '- [ ] T3 third' '- [ ] 4. fourth'
  boxes boxst '- [ ] T1 first' '- [ ] T2 second' '- [x] T3 third'
  ks init boxst; code "setup: init boxst" 0
}

# ==== The web mock ======================================================================================================
use web "$WORK/web"
WEB=$D
hist "${FIVE[@]}"
plan demo "T1 S" "T2 S" "T3 M" "T4 M" "T5 L"
track demo T1
specs_r12
plan alldone "T1 S" "T2 M"
track alldone T1 T2
boxes ticked '- [x] T1 first' '- [x] T2 second'
plan dec "T1 S" "T2 M" "T3 L" "T4 M"; cp "$FIX/decisions-open.md" "$D/$SP/dec/decisions.md"
plan decd "T1 S" "T2 M" "T3 L" "T4 M"; cp "$FIX/decisions-decided.md" "$D/$SP/decd/decisions.md"
plan decsmall "T1 S" "T2 M" "T3 M"; cp "$FIX/decisions-open.md" "$D/$SP/decsmall/decisions.md"
plan three "T1 S" "T2 M" "T3 M"
plan threel "T1 S" "T2 M" "T3 L"
plan four "T1 S" "T2 S" "T3 M" "T4 M"
w0=$(snap "$WEB") t0=$(snap "$KIT_METRICS_TRANSCRIPTS") h0=$(snap "$HOME")

r13 web
r12 web

# ---- R15: each rule wins in order ------------------------------------------------------------------------------------------
md dec; code "R15: dec: exit 0" 0
out=$(rec_line); has "R15 rule 1: an open decision: attended, after /decide dec" 'Attended.*/decide dec'
js dec
eq "R15 rule 1 --json: attended, the reason names /decide dec" "$(jv '[(.recommendation | ascii_downcase), (.reason | test("/decide dec"))]')" '["attended",true]'
js decsmall
eq "R15 rule 1 beats rule 2 (an open decision and 3 small tasks)" "$(jv '[(.recommendation | ascii_downcase), (.reason | test("/decide decsmall"))]')" '["attended",true]'
js decd
eq "R15 rule 1 neighbour: decided and deferred decisions aren't open: Moab" "$(jv '.recommendation | ascii_downcase')" '"moab"'
md three; code "R15: three: exit 0" 0
out=$(rec_line); has "R15 rule 2: 3 tasks, none L: attended" 'Attended'
hasnt "R15 rule 2: and no /decide" '/decide'
js three --budget 100h
eq "R15 rule 2 beats rule 3: 3 small tasks with room in the budget: attended" "$(jv '.recommendation | ascii_downcase')" '"attended"'
js threel
eq "R15 rule 2 neighbour: 3 tasks with an L: not attended" "$(jv '.recommendation | ascii_downcase')" '"moab"'
js four
eq "R15 rule 2 neighbour: 4 tasks, none L: not attended" "$(jv '.recommendation | ascii_downcase')" '"moab"'
md demo --budget 14h40m; code "R15: --budget 14h40m: exit 0" 0
out=$(rec_line); has "R15 rule 3: p75 (880 min) fits in 14h40m: Hawthorne" 'Hawthorne'
hasnt "R15 rule 3: not Moab" 'Moab'
out=$(grep -i budget "$MD"); has "R12: the budget line names 14h40m" '14h40m'
js demo --budget 52800
eq "R15 rule 3: plain seconds (52800 = 14h40m): Hawthorne" "$(jv '[(.recommendation | ascii_downcase), .budget_seconds]')" '["hawthorne",52800]'
c=$(jv '[.modes.moab.nights.p25, .modes.moab.nights.p75]')
eq "R13: Moab's nights at 14h40m: ceil(520/880) = ceil(880/880) = 1" "$c" '[1,1]'
jn "R13: Moab's limit share at 1 night is one night's (p25)" '.modes.moab.limit7.p25' 0.06 pct
jn "R13: Moab's limit share at 1 night is one night's (p75)" '.modes.moab.limit7.p75' 0.12 pct
js demo --budget 14h39m
eq "R15 rule 4: a minute short: Moab, 2 stages" "$(jv '[(.recommendation | ascii_downcase), .stages]')" '["moab",2]'
md demo --budget 4h
out=$(rec_line); has "R15 rule 4: 4h: Moab, ceil(880/240) = 4 stages" 'Moab.*(^|[^0-9])4 stages'
js demo --budget 4h
eq "R15 rule 4 --json: 4 stages" "$(jv '[(.recommendation | ascii_downcase), .stages]')" '["moab",4]'

# ---- R16: refusals, each beside a neighbour that passes ---------------------------------------------------------------------
for args in "nosuchspec" "" "demo --budget 0" "demo --budget 0h" "demo --budget 0h0m0s" "demo --budget 08h" \
  "demo --budget 1h08m" "demo --budget 1234567" "demo --budget x" "demo --budget" "demo --frob" "demo extra" \
  "demo --json extra" "nosuchspec --json"; do
  read -ra av <<<"$args"
  ks estimate "${av[@]}"
  code "R16: estimate $args: exit 2" 2
  [[ ! -s "$OUT" ]] && ok || bad "R16: estimate $args prints nothing on stdout"
done
for args in "demo --budget 90m" "demo --budget 1h30m" "demo --budget 8h" "demo --budget 999999"; do
  read -ra av <<<"$args"
  ks estimate "${av[@]}"
  code "R16 neighbour: estimate $args: exit 0" 0
  [[ -s "$OUT" ]] && ok || bad "R16 neighbour: estimate $args prints the estimate"
done
md demo --budget 90m
out=$(grep -i budget "$MD"); has "R12: --budget 90m is named" '90m'
js demo --budget 1h30m
eq "R12: --budget 1h30m is 5400 s" "$(jv '[.budget, .budget_seconds]')" '["1h30m",5400]'
md alldone
code "R16: every task done (status file): exit 0" 0
mdhas "R16: says nothing left to estimate" 'nothing left to estimate'
md ticked
code "R16: every box ticked (tasks.md only): exit 0" 0
mdhas "R16: tasks.md: says nothing left to estimate" 'nothing left to estimate'

eq "estimate wrote nothing in the repo" "$(snap "$WEB")" "$w0"
eq "estimate wrote nothing under the transcripts root" "$(snap "$KIT_METRICS_TRANSCRIPTS")" "$t0"
eq "estimate wrote nothing under HOME" "$(snap "$HOME")" "$h0"

# ---- Too little history (runs of 2026-11-02 and 11-09 only: 5 finished tasks over 2 nights) ---------------------------------
use web "$WORK/few"
hist "${FIVE[0]}" "${FIVE[1]}"
plan six "T1 S" "T2 M" "T3 L" "T4 M" "T5 S" "T6 M"
plan three "T1 S" "T2 M" "T3 M"
plan dec "T1 S" "T2 M" "T3 L" "T4 M"; cp "$FIX/decisions-open.md" "$D/$SP/dec/decisions.md"
md six
code "R14: too little history: exit 0" 0
mdhas "R14: the basis line still" "$(basis_re 5 2 2026-11-02 2026-11-09)"
out=$(grep -i 'too little history' "$MD" | grep -E '(^|[^0-9])5([^0-9]|$)' | grep -E '(^|[^0-9])2([^0-9]|$)' | grep -E '(^|[^0-9])3([^0-9]|$)')
[[ -n "$out" ]] && ok || { out=$(cat "$MD"); bad "R14: too little history, with both counts (5, 2) and both thresholds (5, 3)"; }
mdhasnt "R14: no \$ or % figure" '[$%]'
mdhasnt "R14: no table" '^[[:space:]]*\|'
mdhas "R15: rules 3 and 4 with too little history" 'Hawthorne or Moab: too little history to say'
js six
eq "R14 --json: too_little_history" "$(jv .too_little_history)" true
eq "R14 --json: the basis" "$(jv '.basis | {tasks, nights, first, last}')" '{"tasks":5,"nights":2,"first":"2026-11-02","last":"2026-11-09"}'
eq "R14 --json: no figure but the basis, the tasks left and the budget" \
  "$(jv '[paths(type == "number") | .[0]] | unique - ["basis", "tasks_left", "budget_seconds", "thresholds"]')" '[]'
eq "R15 --json: hawthorne or moab" "$(jv '.recommendation | ascii_downcase')" '"hawthorne or moab"'
js three
eq "R15 rule 2 applies with too little history" "$(jv '.recommendation | ascii_downcase')" '"attended"'
js dec
eq "R15 rule 1 applies with too little history" "$(jv '[(.recommendation | ascii_downcase), (.reason | test("/decide dec"))]')" '["attended",true]'

# ==== The workspace mock: the same history at the root ==========================================================================
use ws "$WORK/ws"
WS=$D
hist "${FIVE[@]}"
plan demo "T1 S" "T2 S" "T3 M" "T4 M" "T5 L"
track demo T1
specs_r12
s0=$(snap "$WS")
D="$WS/src/a"; r13 "workspace (from a repo inside it)"
D=$WS; r12 workspace
ks estimate nosuchspec
code "workspace R16: no such spec: exit 2" 2
eq "workspace: estimate wrote nothing" "$(snap "$WS")" "$s0"

# ==== R16: the budget parser equals hw_seconds on its clean inputs =================================================================
SEED=${SEED:-31013}; RANDOM=$SEED
R=0
rnd() { R=$(( RANDOM % $1 )); }
digits() {  # digits <max length>: 1 to that many digits, no leading zero, in G
  local n k; rnd "$1"; n=$(( R + 1 )); rnd 9; G=$(( R + 1 ))
  for (( k = 1; k < n; k++ )); do rnd 10; G+="$R"; done
}
G="" UNITS=(h m s)
: > "$WORK/budgets.txt"
for (( i = 0; i < 60; i++ )); do digits 6; printf '%s\n' "$G" >> "$WORK/budgets.txt"; done
for (( i = 0; i < 260; i++ )); do
  rnd 4; s=""
  for (( k = 0; k <= R; k++ )); do digits 6; rnd 3; s+="$G${UNITS[R]}"; done
  printf '%s\n' "$s" >> "$WORK/budgets.txt"
done
printf '%s\n' 1h30m 90m 8h 45s 1s1s 2m1h >> "$WORK/budgets.txt"
nb=$(grep -c . "$WORK/budgets.txt")
hw_out=$(bash -c '. "$1" || exit 9; while IFS= read -r x; do printf "%s=%s\n" "$x" "$(hw_seconds "$x" 2>&1)"; done < "$2"' _ \
  "$CORE/lib/hawthorne/run.sh" "$WORK/budgets.txt" 2>&1)
kse_out=$(bash -c '. "$1" || exit 9; while IFS= read -r x; do printf "%s=%s\n" "$x" "$(_kse_seconds "$x" 2>&1)"; done < "$2"' _ \
  "$CORE/lib/status/estimate.sh" "$WORK/budgets.txt" 2>&1)
printf '# R16: seed %s, %s budgets compared with hw_seconds\n' "$SEED" "$nb"
out="$nb budgets"; (( nb >= 300 )) && ok || bad "R16: at least 300 budgets compared"
diffs=$(diff <(printf '%s\n' "$hw_out") <(printf '%s\n' "$kse_out") | head -n 12)
out="seed $SEED; the first differences (< hw_seconds, > _kse_seconds):"$'\n'"$diffs"
[[ -z "$diffs" && -n "$kse_out" ]] && ok || bad "R16: _kse_seconds (lib/status/estimate.sh) equals hw_seconds on its clean inputs"
refused=$(bash -c '. "$1" || exit 9; shift; for x in "$@"; do if v=$(_kse_seconds "$x" 2>/dev/null); then echo "accepted [$x] as [$v]"
  elif [[ -n "$v" ]]; then echo "refused [$x] but printed [$v]"; fi; done' _ "$CORE/lib/status/estimate.sh" \
  0 0h 0h0m0s 08h 1h08m 007h 1234567 1234567h x '' 1d h 1.5h -1 '1h 30m' 1H 2>&1)
rc=$?
out="$refused (exit $rc)"; [[ $rc == 0 && -z "$refused" ]] && ok || bad "R16: _kse_seconds refuses 0, a total of 0, a leading zero, 7 digits and non-durations"
taken=$(bash -c '. "$1" || exit 9; shift; for x in "$@"; do printf "%s=%s " "$x" "$(_kse_seconds "$x" 2>&1)"; done' _ \
  "$CORE/lib/status/estimate.sh" 1 999999 1h 90m 1h30m 45s 999999h 2>&1)
eq "R16 neighbours: _kse_seconds takes the nearest good values" "$taken" \
  "1=1 999999=999999 1h=3600 90m=5400 1h30m=5400 45s=45 999999h=3599996400 "

# ---- Load isolation: estimate.sh never names kit-common, and isn't in kit-status' module loop ----------------------------------
if [[ -f "$CORE/lib/status/estimate.sh" ]] && ! grep -q 'kit-common' "$CORE/lib/status/estimate.sh"; then ok
else out=""; bad "lib/status/estimate.sh exists and never names lib/kit-common.sh"; fi
loop=$(grep -E '^for m in ' "$CORE/bin/kit-status")
out=$loop; hasnt "bin/kit-status' module loop doesn't load estimate (it is sourced at dispatch)" 'estimate'

# ---- R18: --help lists estimate, and AGENTS.md's range prints exactly --help ---------------------------------------------------
run "$KS" --help
code "R18: --help exits 0" 0
help=$out
has "R18: --help lists kit-status estimate <slug>" '^# +kit-status estimate <slug>'
has "R18: --help names --budget" '--budget'
has "R18: --help keeps kit-status [--all]" '^# +kit-status +\[?--all\]?( |$)'
has "R18: --help keeps kit-status handoff <slug>" 'kit-status handoff <slug>'
end=$(awk 'NR == 1 { next } /^#/ { e = NR; next } { exit } END { print e + 0 }' "$KS" 2>/dev/null)
eq "R18: --help prints the whole header comment" "$help" "$(sed -n "2,${end:-2}p" "$KS")"
range=$(grep -oE '`kit-status` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
eq "R18: AGENTS.md's kit-status range is the whole header" "$range" "2,${end:-2}"
eq "R18: AGENTS.md's kit-status range prints exactly --help" "$(sed -n "${range:-1,1}p" "$KS" 2>/dev/null)" "$help"

# ==== R14 [PROPERTY]: generated histories, both mocks ===========================================================================
SIZES=(S M L)
NH=${NH:-55}   # per mock: 2 x 55 = 110 histories, each estimated as markdown and as --json
hhmm() { printf '%02d:%02d' $(( $1 / 60 )) $(( $1 % 60 )); }
gen_hist() {  # gen_hist <dir>: 0 to 7 runs (dates 2026-11-01 to 11-28) in <dir>/.agent/hawthorne; the expected basis in EN EM EF EL, a summary in EDESC
  local hw="$1/.agent/hawthorne" k i t day=0 date nt size mins cum dn tasks task spent used kind id u1 u2
  mkdir -p "$hw"
  EN=0 EM=0 EF="" EL="" EDESC=""
  rnd 11; k=$(( R > 7 ? 7 : R ))
  for (( i = 0; i < k; i++ )); do
    rnd 4; day=$(( day + 1 + R )); date=$(printf '2026-11-%02d' "$day"); id="${date//-/}T000000Z"
    rnd 5; nt=$R; tasks="" cum=0 dn=0
    for (( t = 0; t < nt; t++ )); do
      rnd 3; size=${SIZES[R]}; rnd 180; mins=$(( R + 1 ))
      rnd 3
      if (( R < 2 )); then
        dn=$(( dn + 1 ))
        task="{\"id\":\"T$t\",\"size\":\"$size\",\"status\":\"done\",\"attempts\":0,\"parked\":null,\"started\":\"${date}T$(hhmm "$cum"):00Z\",\"finished\":\"${date}T$(hhmm $(( cum + mins ))):00Z\"}"
      else
        task="{\"id\":\"T$t\",\"size\":\"$size\",\"status\":\"parked\",\"attempts\":1,\"parked\":{\"kind\":\"retries\"},\"started\":\"${date}T$(hhmm "$cum"):00Z\",\"finished\":null}"
      fi
      cum=$(( cum + mins )); tasks+=${tasks:+,}$task
    done
    rnd 2000; spent=$(printf '%d.%02d' $(( R / 100 )) $(( R % 100 )))
    rnd 30000; used=$(( 600 + R ))
    rnd 8; kind=$R
    case $kind in
      0) printf '{"created":"%sT00:00:00Z","campaign":null,"spent_usd":"%s","used_seconds":%s,"tasks":[%s]}\n' \
           "$date" "$spent" "$used" "$tasks" > "$hw/run-$id.json"; EDESC+="$date:$dn/$nt(bad-usd) " ;;
      1) printf '{not json\n' > "$hw/run-$id.json"; EDESC+="$date:(not-json) " ;;
      *) printf '{"created":"%sT00:00:00Z","campaign":null,"spent_usd":%s,"used_seconds":%s,"tasks":[%s]}\n' \
           "$date" "$spent" "$used" "$tasks" > "$hw/run-$id.json"
         EDESC+="$date:$dn/$nt "
         if (( dn > 0 )); then EN=$(( EN + dn )); EM=$(( EM + 1 )); [[ -n "$EF" ]] || EF=$date; EL=$date; fi ;;
    esac
    rnd 2
    if (( R == 0 )); then
      rnd 100; u1=$R; rnd 100; u2=$R
      printf '%s\n' "{\"type\":\"rate_limit_event\",\"rate_limit_info\":{\"unifiedWindows\":{\"seven_day\":{\"utilization\":0.$(printf '%02d' "$u1")}}}}" \
        "{\"type\":\"rate_limit_event\",\"rate_limit_info\":{\"unifiedWindows\":{\"seven_day\":{\"utilization\":0.$(printf '%02d' "$u2")}}}}" > "$hw/stream-$id.jsonl"
    fi
  done
}
prop_check() {  # prop_check <tag>: prints what's wrong with history <tag>'s two outputs, nothing when right
  local p="$WORK/p/$1" tl=false re v
  (( EN < 5 || EM < 3 )) && tl=true
  [[ "$(cat "$p.mdrc")" == 0 ]] || echo "markdown: exit $(cat "$p.mdrc")"
  [[ "$(cat "$p.jsrc")" == 0 ]] || echo "--json: exit $(cat "$p.jsrc")"
  if (( EM > 0 )); then re=$(basis_re "$EN" "$EM" "$EF" "$EL"); else re=$(basis_re 0 0); fi
  grep -qE -- "$re" "$p.md" || echo "markdown: no basis line /$re/"
  v=$(awk '!b && /based on [0-9]+ finished task/ { b = NR }
    { l = tolower($0); fig = ($0 ~ /[$%]/ || $0 ~ /^[[:space:]]*\|/ || ($0 ~ /[0-9]h|[0-9]m([^a-z]|$)/ && l !~ /budget/)) }
    fig && !b { print NR ": " $0; exit }' "$p.md")
  [[ -z "$v" ]] || echo "markdown: a figure before the basis line: $v"
  if [[ $tl == true ]]; then
    v=$(grep -i 'too little history' "$p.md" | grep -E "(^|[^0-9])$EN([^0-9]|\$)" | grep -E "(^|[^0-9])$EM([^0-9]|\$)" \
      | grep -E '(^|[^0-9])5([^0-9]|$)' | grep -E '(^|[^0-9])3([^0-9]|$)')
    [[ -n "$v" ]] || echo "markdown: no too-little-history line with $EN, $EM, 5 and 3"
    v=$(grep -E '[$%]|^[[:space:]]*\|' "$p.md"); [[ -z "$v" ]] || echo "markdown: a figure with too little history: $v"
    v=$(grep -E '[0-9]' "$p.md" | grep -viE 'based on|too little history|budget|tasks left'); [[ -z "$v" ]] || echo "markdown: a number with too little history: $v"
    grep -qF 'Hawthorne or Moab: too little history to say' "$p.md" || echo "markdown: no 'Hawthorne or Moab: too little history to say'"
  else
    v=$(grep -i 'too little history' "$p.md"); [[ -z "$v" ]] || echo "markdown: too little history with enough: $v"
    v=$(grep -iE 'recommend' "$p.md" | head -n1); grep -qE 'Hawthorne|Moab' <<<"$v" || echo "markdown: no Hawthorne or Moab recommendation: $v"
  fi
  v=$(jq -s -r --argjson n "$EN" --argjson m "$EM" --arg f "$EF" --arg l "$EL" --argjson tl "$tl" '
    if length != 1 or (.[0] | type) != "object" then "not one JSON object" else .[0] |
    [ (if .basis.tasks != $n or .basis.nights != $m then "basis counts \(.basis.tasks)/\(.basis.nights)" else empty end),
      (if $m > 0 and (.basis.first != $f or .basis.last != $l) then "basis dates \(.basis.first) to \(.basis.last)" else empty end),
      (if .too_little_history != $tl then "too_little_history \(.too_little_history)" else empty end),
      (if $tl then
         ([paths(type == "number") | .[0]] | unique - ["basis", "tasks_left", "budget_seconds", "thresholds"]
          | if length > 0 then "figures under \(.)" else empty end),
         (if (.recommendation | ascii_downcase) != "hawthorne or moab" then "recommendation \(.recommendation)" else empty end)
       else
         (if ([.modes.hawthorne.minutes.p25, .modes.hawthorne.minutes.p75, .modes.hawthorne.usd.p25, .modes.hawthorne.usd.p75]
              | all(type == "number")) and .modes.hawthorne.minutes.p25 <= .modes.hawthorne.minutes.p75
          then empty else "no Hawthorne figures" end)
       end) ] | join("; ") end' < "$p.json" 2>&1)
  [[ -z "$v" ]] || echo "--json: $v"
}
mkdir -p "$WORK/p"
SEED14=${SEED14:-14014}; RANDOM=$SEED14
ncase=0 nbad=0 nbtl=0 fails=""
declare -a P_TAG=() P_EXP=()
for mock in web ws; do
  for (( h = 0; h < NH; h++ )); do
    use "$mock" "$WORK/p/$mock-$h"
    plan demo "T1 S" "T2 M" "T3 L" "T4 M" "T5 S" "T6 M"
    gen_hist "$D"
    P_TAG+=("$mock-$h"); P_EXP+=("$EN|$EM|$EF|$EL|$EDESC")
    ( cd "$D" || exit 1
      KIT_ADAPTER="$A" "$KS" estimate demo > "$WORK/p/$mock-$h.md" 2> "$WORK/p/$mock-$h.mderr"; echo "$?" > "$WORK/p/$mock-$h.mdrc"
      KIT_ADAPTER="$A" "$KS" estimate demo --json > "$WORK/p/$mock-$h.json" 2> "$WORK/p/$mock-$h.jserr"; echo "$?" > "$WORK/p/$mock-$h.jsrc" ) &
    (( (h + 1) % 8 == 0 )) && wait
  done
  wait
done
for (( i = 0; i < ${#P_TAG[@]}; i++ )); do
  IFS='|' read -r EN EM EF EL EDESC <<<"${P_EXP[i]}"
  ncase=$(( ncase + 1 )); (( EN < 5 || EM < 3 )) && nbtl=$(( nbtl + 1 ))
  v=$(prop_check "${P_TAG[i]}")
  if [[ -n "$v" ]]; then
    nbad=$(( nbad + 1 ))
    (( nbad <= 3 )) && fails+="case ${P_TAG[i]} (runs: ${EDESC:-none}; want $EN tasks over $EM nights ${EF:+$EF to $EL}):"$'\n'"$v"$'\n'"markdown:"$'\n'"$(head -c 1500 "$WORK/p/${P_TAG[i]}.md")"$'\n'"stderr: $(head -c 300 "$WORK/p/${P_TAG[i]}.mderr")"$'\n'
  fi
done
printf '# R14: seed %s, %s generated histories (%s with too little history), %s failing\n' "$SEED14" "$ncase" "$nbtl" "$nbad"
out=$fails; (( nbad == 0 )) && ok || bad "R14 (seed $SEED14): every number sits under the right basis line; too little history gives no figure ($nbad of $ncase fail)"
out="$ncase histories, $nbtl with too little history"
(( ncase >= 100 && nbtl >= 20 && ncase - nbtl >= 20 )) && ok || bad "R14 (seed $SEED14): at least 100 histories, at least 20 on each side of the threshold"

finish
