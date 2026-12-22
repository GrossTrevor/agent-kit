#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and awk programs that must stay literal
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-0-9-0-metrics T2 (R7 to R10, R18; R2 end to end): `kit-metrics report [--since YYYY-MM-DD] [--json]`, run through
# $CORE/bin/kit-metrics by path on scratch repos for both mock kits, with run files, streams, transcripts and a
# METRICS_FILE copied from tests/fixtures/metrics/report/ (synthetic, hand-written).
#
# The contract this test pins:
#   Markdown (no --json): the `## ` lines are exactly these six, in this order, and no others:
#     ## Hawthorne runs / ## Tasks by size / ## Tokens and cost by model / ## Attended sessions / ## Reviews /
#     ## Unreadable
#   Each data section is one markdown table: a header row, a |---| row, body rows; every row has the header's number
#   of cells (no value can add a `|`). Cells are found by their column header (case-insensitive ERE, first match) and
#   their row's first cell:
#     Hawthorne runs   first cell: the run's date (YYYY-MM-DD); then a total row whose first cell is `total` (or
#                      `totals`, bold allowed). Columns: campaign /campaign/, stage /^stage/, tasks /^tasks|^done/
#                      (`<done>/<total>` or `<done> of <total>`), parked /^parked/ (a count), $ spent /spent/,
#                      hours /hour/ (used_seconds / 3600), $ per finished task /per/ (`-` for a run with none),
#                      seven-day limit /seven|7-day|limit/ (last - first as a %; `reset` when last < first).
#     Tasks by size    first cell: S, M, L. Columns: finished /finished|done/, p50 /p50/, p90 /p90/ (minutes,
#                      nearest-rank on sorted values), parked /parked/ (`<kind> <share>%` for each parked.kind, as a
#                      share of that size's tasks), retried /retr|attempt/ (share of that size's tasks with attempts >= 1).
#     Tokens and cost by model   first cell: the model id (`other` for one failing ^[A-Za-z0-9._:-]{1,80}$).
#                      Columns: /^input/, /^output/, cache read /read/, cache write /write/, $ /^([$]|usd|cost)/, cache
#                      hit /hit/ (cache-read over input + cache-read + cache-write). Runs' streams and attended
#                      transcripts summed.
#     Attended sessions  first cell: the month, YYYY-MM of startTime. Columns: /session/ (count), /total/ ($),
#                      /median/ ($ per session).
#     Reviews          first cell: the spec (its last METRICS_FILE row). Columns: /finding/, /minute/, /defect|escaped/;
#                      an empty review_minutes or escaped_defects shows exactly `not recorded`.
#     Unreadable       one line, `none` (or `Unreadable: none`), when nothing was skipped; else a line per source
#                      naming it with its count (`runs` and `1`), and a source with files but nothing readable named
#                      with the word "recognised" (or "recognized").
#   A number cell shows its number with an optional leading `$`, thousands commas and a trailing `%`; it is compared at
#   its own rounding (half its last decimal place). A share without `%` is read as a fraction.
#   Text kept: a campaign, stage or METRICS_FILE spec name failing ^[A-Za-z0-9._-]{1,64}$ shows as `?`.
#   A section with no data says so in one line `no ... yet`; Hawthorne runs' is exactly `no Hawthorne runs yet` (R9).
#   --json: stdout is one JSON object, keys exactly runs, sizes, models, attended, reviews, unreadable, and nothing
#   else. Every number cell of a markdown section is a number in the same section's key (a % cell as the percentage or
#   the fraction). unreadable is {skipped: {runs, streams, transcripts, metrics}, unrecognised: [<source>]}.
#   Exit: 0; 3 when a source is unrecognised (after printing everything); 2 with empty stdout for a bad --since (not a
#   real YYYY-MM-DD date), no value after --since, an unknown flag or an extra argument, parsed before the root is
#   found; 1 outside a kit-enabled repo or workspace, naming ENABLE_HINT. report writes nothing anywhere.
#   --help lists `kit-metrics report`, --since, --json and KIT_METRICS_TRANSCRIPTS, and stays one contiguous # block
#   from the line starting `# kit-metrics`; AGENTS.md's `kit-metrics` range prints exactly --help.
#
# Expected values for the R7 fixture (three runs, five attended transcripts, one in-run transcript, four review rows):
#   runs: 2026-11-05 (no campaign): S done 20 min a0, M done 60 a1, M parked decision a2; $6.4, 7200 s (2 h), $3.2 per
#           task, limit 0.10 -> 0.25 = 15%.
#         2026-11-15 (camp-a, S1): S done 40 a0, M done 90 a0, L done 120 a1, L parked retries a3; $12, 5400 s (1.5 h),
#           $4 per task, limit 0.5 -> 0.2 = reset.
#         2026-12-01: M done 30 a0, M parked hand a0; $2, 1800 s (0.5 h), $2 per task, no stream (limit not a number).
#         total: 6/9 done, 3 parked, $20.4, 4 h, $3.4 per task.
#   sizes: S: 2 finished, p50 20, p90 40 ([20,40]: ranks ceil(1)=1, ceil(1.8)=2), nothing parked, 0% retried.
#          M: 3 finished of 5, [30,60,90]: p50 60 (rank 2), p90 90 (rank 3); decision 1/5 = 20%, hand 1/5 = 20%;
#             retried 2/5 = 40% (attempts 1 and 2).
#          L: 1 finished of 2: p50 = p90 = 120; retries 1/2 = 50%; retried 2/2 = 100%.
#   models: model-large-1 = r1 {1000,100,3000,1000,$5} + r2 {2000,200,6000,2000,$12} + a1 {400,40,1200,400,$2}
#             + a4 {600,60,1800,600,$6} = in 4000, out 400, read 12000, write 4000, $25, hit 12000/20000 = 60%.
#           model-small-1 = r1 {100,10,400,100,$1} + a2 {200,20,600,200,$4} + a5 {100,10,600,100,$3} = 400, 40, 1600,
#             400, $8, hit 1600/2400 = 66.7%.  model.v2:mini = a3 {100,10,800,100,$1}, hit 800/1000 = 80%.
#           The in-run transcript (session sess-r2, $50) is r2's stream's session and is not counted again (R5).
#   attended: 2026-10: 1 session, $2, median $2. 2026-11: 3 ($4, $6, $3), $13, median $4. 2026-12: 1, $1, median $1.
#   reviews: old-spec 1, not recorded, not recorded; demo (last row) 4, 15, not recorded; beta 0, 30, 0.
#   --since 2026-11-10: runs 2026-11-15 and 2026-12-01, total 4/6, 2 parked, $14, 2 h, $3.5 per task. S: 1, 40, 40.
#     M: 2 of 3, [30,90]: p50 30, p90 90; hand 1/3 = 33.3%; retried 0%. L unchanged. model-large-1: r2 + a4 = 2600,
#     260, 7800, 2600, $18; model-small-1: a2 + a5 = 300, 30, 1200, 300, $7. No 2026-10 month; no old-spec review.
# KEEP=1 keeps $WORK. Needs no git history and no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW METRICS_FILE KIT_METRICS_TRANSCRIPTS
unset CORE_HOME KIT_ADAPTER WORKSPACE_MODE WORKSPACE_REPOS BRANCH_PREFIX GIT_DIR GIT_WORK_TREE KIT_STATUS_NOW MOAB_NOW
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
mkdir -p "$HOME"
KM="$CORE/bin/kit-metrics"
FIX="$CORE/tests/fixtures/metrics/report"
OUT="$WORK/out.txt" ERR="$WORK/err.txt" MD="$WORK/md.txt"
SIX='["attended","models","reviews","runs","sizes","unreadable"]'
HEADS=$'## Hawthorne runs\n## Tasks by size\n## Tokens and cost by model\n## Attended sessions\n## Reviews\n## Unreadable'

mkdir -p "$WORK/kits/web" "$WORK/kits/ws"
cp -R "$CORE/tests/mocks/web/kit" "$WORK/kits/web/kit"
cp -R "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws/kit"
WEB_A="$WORK/kits/web/kit/adapter.conf" WS_A="$WORK/kits/ws/kit/adapter.conf"   # both: METRICS_FILE .agent/metrics.csv
WEB_HINT='run mock-enable' WS_HINT='run wsctl enable'

enc() { printf '%s' "${1//[^A-Za-z0-9]/-}"; }  # Claude Code's project directory name for a path
put() { mkdir -p "$2"; cp "$FIX/$1" "$2/${3:-$1}"; }   # put <fixture> <dir> [<name>]
snap() {  # every path under <dir> but .git, and each file's hash
  ( cd "$1" || exit 1
    find . -path ./.git -prune -o -print | LC_ALL=C sort
    find . -path ./.git -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum )
}
web_repo() {  # web_repo <dir>: a repo the web mock has enabled
  new_git "$1"; mkdir -p "$1/.kit"; : > "$1/.kit/mock.conf"
  git -C "$1" add -A; git -C "$1" commit -qm enable
}
# km <adapter> <dir> <args...>: kit-metrics from <dir>; stdout in $OUT, stderr in $ERR, the exit code in rc, and both in
# $out. NOTR=1 runs it with KIT_METRICS_TRANSCRIPTS unset.
km() {
  local a=$1 d=$2; shift 2
  if [[ "${NOTR:-0}" == 1 ]]; then
    ( cd "$d" && env -u KIT_METRICS_TRANSCRIPTS KIT_ADAPTER="$a" "$KM" "$@" ) > "$OUT" 2> "$ERR"
  else
    ( cd "$d" && KIT_ADAPTER="$a" "$KM" "$@" ) > "$OUT" 2> "$ERR"
  fi
  rc=$?
  out="exit $rc; stdout:"$'\n'"$(head -c 4000 "$OUT")"$'\n'"stderr: $(head -c 1500 "$ERR")"
  return 0
}
md() { km "$@"; cp "$OUT" "$MD"; }   # md <adapter> <dir> <args...>: km, keeping stdout as the markdown to read
sect() { awk -v h="## $1" '$0 == h { f = 1; next } f && /^## / { exit } f' "$MD"; }   # sect <heading>: its body
# cell <heading> <first-cell ERE> <column ERE>: the trimmed cell in that section's table (header matched lowercased)
cell() {
  awk -v h="## $1" -v rk="$2" -v ch="$3" '
    $0 == h { f = 1; next }
    f && /^## / { exit }
    f && /^\|/ {
      line = $0; sub(/^\|/, "", line); sub(/\|[[:space:]]*$/, "", line); n = split(line, c, "|")
      for (i = 1; i <= n; i++) gsub(/^[[:space:]]+|[[:space:]]+$/, "", c[i])
      if (!hdr) { hdr = 1; for (i = 1; i <= n; i++) if (!col && tolower(c[i]) ~ ch) col = i; next }
      if (c[1] ~ /^:?-+:?$/) next
      if (col && c[1] ~ rk) { print c[col]; exit }
    }' "$MD"
}
rowkeys() {  # rowkeys <heading>: the first cell of every body row, one a line
  awk -v h="## $1" '
    $0 == h { f = 1; next }
    f && /^## / { exit }
    f && /^\|/ {
      if (!hdr) { hdr = 1; next }
      line = $0; sub(/^\|/, "", line); split(line, c, "|"); gsub(/^[[:space:]]+|[[:space:]]+$/, "", c[1])
      if (c[1] !~ /^:?-+:?$/) print c[1]
    }' "$MD"
}
TOTAL='^[*]*[Tt]otals?[*]*$'
cellnum() {  # cellnum <cell>: the number a cell shows, without $, % and commas; nothing when it isn't one
  local c=${1//,/}
  c=${c// /}; c=${c#\$}; c=${c%\%}
  [[ "$c" =~ ^-?[0-9]+(\.[0-9]+)?$ ]] && printf '%s' "$c"
  return 0
}
# near <label> <cell> <expected> [pct]: the cell shows the expected number to its own rounding. With pct, the expected
# value is a fraction: a cell ending in % must show it times 100, a cell without % the fraction itself.
near() {
  local label=$1 c=$2 want=$3 n
  if [[ "${4:-}" == pct && "$c" == *% ]]; then want=$(awk -v w="$want" 'BEGIN { printf "%.10f", w * 100 }'); fi
  n=$(cellnum "$c")
  if [[ -n "$n" ]] && awk -v n="$n" -v w="$want" 'BEGIN { p = index(n, "."); d = p ? length(n) - p : 0
       t = 0.5 * 10 ^ (-d) + 1e-9; exit !((n - w <= t) && (w - n <= t)) }'; then ok
  else out="cell: '$c'; wanted $want${4:+ (a share)}"; bad "$label"; fi
}
frac() {  # frac <label> <cell> <done> <total>: `<done>/<total>` or `<done> of <total>`
  if [[ "$2" =~ ^([0-9]+)\ ?(/|of)\ ?([0-9]+)$ && "${BASH_REMATCH[1]}" == "$3" && "${BASH_REMATCH[3]}" == "$4" ]]; then ok
  else out="cell: '$2'; wanted $3/$4"; bad "$1"; fi
}
kind() {  # kind <label> <cell> <kind> <fraction>: the parked cell gives <kind> that share
  local v
  v=$(sed -nE "s/.*(^|[^a-z])$3([^a-z0-9][^0-9]*)?([0-9]+(\.[0-9]+)?%?).*/\3/p" <<<"$2")
  near "$1" "${v:-missing}" "$4" pct
}
isnum() { if [[ -n "$(cellnum "$2")" ]]; then out="cell: '$2'"; bad "$1"; else ok; fi; }  # isnum <label> <cell>: NOT a number
heads() { eq "$1: the six sections, in order, and no other ## heading" "$(grep '^## ' "$MD")" "$HEADS"; }
cols() {  # cols <label>: every table row has its header's number of cells
  local v
  v=$(awk '/^\|/ { n = gsub(/\|/, "|"); if (!t) { t = 1; w = n } else if (n != w) print NR ": " $0; next } { t = 0 }' "$MD")
  eq "$1: every table row has as many cells as its header" "$v" ""
}
none() {  # none <label>: Unreadable says none, and nothing else
  local v
  v=$(sect Unreadable | grep -v '^[[:space:]]*$')
  if grep -qxE '(Unreadable: )?none\.?' <<<"$v" && [[ $(grep -c . <<<"$v") == 1 ]]; then ok
  else out="Unreadable: $v"; bad "$1: Unreadable says none"; fi
}
# md_nums <heading>: "<value> <tolerance> <pct>" for every number cell in the section's body rows (not the first column)
md_nums() {
  awk -v h="## $1" '
    $0 == h { f = 1; next }
    f && /^## / { exit }
    f && /^\|/ {
      if (!hdr) { hdr = 1; next }
      line = $0; sub(/^\|/, "", line); sub(/\|[[:space:]]*$/, "", line); n = split(line, c, "|")
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", c[1]); if (c[1] ~ /^:?-+:?$/) next
      for (i = 2; i <= n; i++) {
        x = c[i]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", x)
        if (x ~ /^[0-9]+ ?(\/|of) ?[0-9]+$/) { split(x, p, / ?(\/|of) ?/); print p[1], 0.5, 0; print p[2], 0.5, 0; continue }
        if (x !~ /^[$]?[0-9][0-9,]*(\.[0-9]+)?%?$/) continue
        pct = (x ~ /%$/) ? 1 : 0; gsub(/[$,%]/, "", x)
        p = index(x, "."); d = p ? length(x) - p : 0
        printf "%s %.10g %d\n", x, 0.5 * 10 ^ (-d) + 1e-9, pct
      }
    }' "$MD"
}
xcheck() {  # xcheck <heading> <key>: every number cell under ## <heading> is a number in --json's .<key> ($OUT)
  local list miss
  list=$(md_nums "$1")
  [[ -n "$list" ]] && ok || { out=""; bad "R8: ## $1 has number cells to compare"; return 0; }
  miss=$(jq -r --arg list "$list" --arg k "$2" 'def ab: if . < 0 then -. else . end; [.[$k] | .. | numbers] as $ns
    | $list | split("\n")[] | select(length > 0) | split(" ") | (.[0] | tonumber) as $v | (.[1] | tonumber) as $t | .[2] as $p
    | if any($ns[]; ((. - $v) | ab) <= $t or ($p == "1" and (((. * 100) - $v) | ab) <= $t)) then empty
      else "\(.[0])\(if $p == "1" then "%" else "" end)" end' < "$OUT" 2>&1)
  eq "R8: every number under ## $1 is in --json's .$2 (missing listed)" "$miss" ""
}
one_obj() {  # one_obj <label>: stdout is exactly one JSON object with the six keys
  local v
  v=$(jq -s -c --argjson six "$SIX" 'length == 1 and (.[0] | type == "object" and (keys == $six))' < "$OUT" 2>/dev/null)
  eq "$1: stdout is one JSON object with exactly the six keys" "$v" true
}
jq1() { jq -c "$@" < "$OUT" 2>/dev/null; }

# ==== The web mock: three runs, transcripts, METRICS_FILE (R7) =============================================================
R="$WORK/web" T="$WORK/tr"
web_repo "$R"
HWD="$R/.agent/hawthorne"
for id in 20261105T120000Z 20261115T120000Z; do put "run-$id.json" "$HWD"; put "stream-$id.jsonl" "$HWD"; done
put run-20261201T120000Z.json "$HWD"
put metrics.csv "$R/.agent"
E=$(enc "$R")
for f in att-a1.jsonl att-a2.jsonl att-a3.jsonl att-a4.jsonl att-a5.jsonl in-run.jsonl; do put "$f" "$T/$E"; done
put att-a1.jsonl "$HOME/.claude/projects/$E"   # only read when KIT_METRICS_TRANSCRIPTS is unset
export KIT_METRICS_TRANSCRIPTS="$T"
r0=$(snap "$R") t0=$(snap "$T") h0=$(snap "$HOME")

md "$WEB_A" "$R" report
code "R7: report: exit 0" 0
heads "R7"
cols "R7"
cp "$MD" "$WORK/web-full.md"
S='Hawthorne runs'
eq "R7: one row per run, then the total" "$(rowkeys "$S" | grep -vE "$TOTAL")" $'2026-11-05\n2026-11-15\n2026-12-01'
frac "R7: 2026-11-05 tasks done of total" "$(cell "$S" '^2026-11-05$' '^tasks|^done')" 2 3
near "R7: 2026-11-05 parked" "$(cell "$S" '^2026-11-05$' '^parked')" 1
near "R7: 2026-11-05 \$ spent" "$(cell "$S" '^2026-11-05$' 'spent')" 6.4
near "R7: 2026-11-05 hours" "$(cell "$S" '^2026-11-05$' 'hour')" 2
near "R7: 2026-11-05 \$ per finished task" "$(cell "$S" '^2026-11-05$' 'per')" 3.2
near "R7: 2026-11-05 seven-day limit used (0.10 to 0.25)" "$(cell "$S" '^2026-11-05$' 'seven|7-day|limit')" 0.15 pct
eq "R7: 2026-11-15 campaign" "$(cell "$S" '^2026-11-15$' 'campaign')" camp-a
eq "R7: 2026-11-15 stage" "$(cell "$S" '^2026-11-15$' '^stage')" S1
frac "R7: 2026-11-15 tasks done of total" "$(cell "$S" '^2026-11-15$' '^tasks|^done')" 3 4
near "R7: 2026-11-15 \$ spent" "$(cell "$S" '^2026-11-15$' 'spent')" 12
near "R7: 2026-11-15 hours" "$(cell "$S" '^2026-11-15$' 'hour')" 1.5
near "R7: 2026-11-15 \$ per finished task" "$(cell "$S" '^2026-11-15$' 'per')" 4
eq "R7: a limit that went down (0.5 to 0.2) is reset" "$(cell "$S" '^2026-11-15$' 'seven|7-day|limit')" reset
frac "R7: 2026-12-01 tasks done of total" "$(cell "$S" '^2026-12-01$' '^tasks|^done')" 1 2
near "R7: 2026-12-01 hours" "$(cell "$S" '^2026-12-01$' 'hour')" 0.5
near "R7: 2026-12-01 \$ per finished task" "$(cell "$S" '^2026-12-01$' 'per')" 2
isnum "R7: a run without a stream shows no limit figure" "$(cell "$S" '^2026-12-01$' 'seven|7-day|limit')"
frac "R7: total tasks done of total" "$(cell "$S" "$TOTAL" '^tasks|^done')" 6 9
near "R7: total parked" "$(cell "$S" "$TOTAL" '^parked')" 3
near "R7: total \$ spent" "$(cell "$S" "$TOTAL" 'spent')" 20.4
near "R7: total hours" "$(cell "$S" "$TOTAL" 'hour')" 4
near "R7: total \$ per finished task" "$(cell "$S" "$TOTAL" 'per')" 3.4

S='Tasks by size'
eq "R7: sizes S, M, L" "$(rowkeys "$S")" $'S\nM\nL'
near "R7: S finished" "$(cell "$S" '^S$' 'finished|done')" 2
near "R7: S p50 minutes (nearest rank)" "$(cell "$S" '^S$' 'p50')" 20
near "R7: S p90 minutes" "$(cell "$S" '^S$' 'p90')" 40
near "R7: S retried" "$(cell "$S" '^S$' 'retr|attempt')" 0 pct
hasnt_kind=$(cell "$S" '^S$' 'parked')
out="cell: '$hasnt_kind'"; grep -qE 'decision|hand|retries' <<<"$hasnt_kind" && bad "R7: S has nothing parked" || ok
near "R7: M finished" "$(cell "$S" '^M$' 'finished|done')" 3
near "R7: M p50 minutes of [30,60,90]" "$(cell "$S" '^M$' 'p50')" 60
near "R7: M p90 minutes (nearest rank, not interpolated)" "$(cell "$S" '^M$' 'p90')" 90
kind "R7: M parked as decision, of all M tasks" "$(cell "$S" '^M$' 'parked')" decision 0.2
kind "R7: M parked by hand" "$(cell "$S" '^M$' 'parked')" hand 0.2
near "R7: M retried (attempts >= 1)" "$(cell "$S" '^M$' 'retr|attempt')" 0.4 pct
near "R7: L finished" "$(cell "$S" '^L$' 'finished|done')" 1
near "R7: L p50" "$(cell "$S" '^L$' 'p50')" 120
near "R7: L p90" "$(cell "$S" '^L$' 'p90')" 120
kind "R7: L parked on retries" "$(cell "$S" '^L$' 'parked')" retries 0.5
near "R7: L retried" "$(cell "$S" '^L$' 'retr|attempt')" 1 pct

S='Tokens and cost by model'
eq "R7: one row per model, streams and transcripts together" "$(rowkeys "$S" | grep -vE "$TOTAL" | LC_ALL=C sort)" \
  $'model-large-1\nmodel-small-1\nmodel.v2:mini'
near "R7: model-large-1 input (the in-run transcript not counted again)" "$(cell "$S" '^model-large-1$' '^input')" 4000
near "R7: model-large-1 output" "$(cell "$S" '^model-large-1$' '^output')" 400
near "R7: model-large-1 cache read" "$(cell "$S" '^model-large-1$' 'read')" 12000
near "R7: model-large-1 cache write" "$(cell "$S" '^model-large-1$' 'write')" 4000
near "R7: model-large-1 \$" "$(cell "$S" '^model-large-1$' '^([$]|usd|cost)')" 25
near "R7: model-large-1 cache hit" "$(cell "$S" '^model-large-1$' 'hit')" 0.6 pct
near "R7: model-small-1 input" "$(cell "$S" '^model-small-1$' '^input')" 400
near "R7: model-small-1 cache read" "$(cell "$S" '^model-small-1$' 'read')" 1600
near "R7: model-small-1 \$" "$(cell "$S" '^model-small-1$' '^([$]|usd|cost)')" 8
near "R7: model-small-1 cache hit (1600 over 2400)" "$(cell "$S" '^model-small-1$' 'hit')" 0.666667 pct
near "R7: model.v2:mini output" "$(cell "$S" '^model[.]v2:mini$' '^output')" 10
near "R7: model.v2:mini cache hit" "$(cell "$S" '^model[.]v2:mini$' 'hit')" 0.8 pct

S='Attended sessions'
eq "R7: one row per month" "$(rowkeys "$S" | grep -vE "$TOTAL")" $'2026-10\n2026-11\n2026-12'
near "R7: 2026-10 sessions" "$(cell "$S" '^2026-10$' 'session')" 1
near "R7: 2026-11 sessions (the in-run session isn't attended)" "$(cell "$S" '^2026-11$' 'session')" 3
near "R7: 2026-11 total \$" "$(cell "$S" '^2026-11$' 'total')" 13
near "R7: 2026-11 median \$" "$(cell "$S" '^2026-11$' 'median')" 4
near "R7: 2026-12 total \$" "$(cell "$S" '^2026-12$' 'total')" 1

S='Reviews'
eq "R7: one row per spec" "$(rowkeys "$S" | LC_ALL=C sort)" $'beta\ndemo\nold-spec'
near "R7: demo's last row's findings" "$(cell "$S" '^demo$' 'finding')" 4
near "R7: demo's review minutes" "$(cell "$S" '^demo$' 'minute')" 15
eq "R7: demo's empty escaped defects" "$(cell "$S" '^demo$' 'defect|escaped')" "not recorded"
eq "R7: old-spec's empty review minutes" "$(cell "$S" '^old-spec$' 'minute')" "not recorded"
near "R7: beta's escaped defects" "$(cell "$S" '^beta$' 'defect|escaped')" 0
near "R7: beta's review minutes" "$(cell "$S" '^beta$' 'minute')" 30
none "R7"

# ---- R8: --json, the same numbers ---------------------------------------------------------------------------------------
km "$WEB_A" "$R" report --json
code "R8: report --json: exit 0" 0
one_obj "R8"
xcheck 'Hawthorne runs' runs
xcheck 'Tasks by size' sizes
xcheck 'Tokens and cost by model' models
xcheck 'Attended sessions' attended
xcheck 'Reviews' reviews
eq "R8: unreadable: nothing skipped, nothing unrecognised" \
  "$(jq1 '.unreadable == {skipped: {runs: 0, streams: 0, transcripts: 0, metrics: 0}, unrecognised: []}')" true
cp "$OUT" "$WORK/web-full.json"

# ---- --since: every section, and the totals agree with the rows ----------------------------------------------------------
md "$WEB_A" "$R" report --since 2026-11-10
code "since: exit 0" 0
heads "since"
cols "since"
S='Hawthorne runs'
eq "since: the run before it is gone" "$(rowkeys "$S" | grep -vE "$TOTAL")" $'2026-11-15\n2026-12-01'
frac "since: total tasks" "$(cell "$S" "$TOTAL" '^tasks|^done')" 4 6
near "since: total parked" "$(cell "$S" "$TOTAL" '^parked')" 2
near "since: total \$ spent" "$(cell "$S" "$TOTAL" 'spent')" 14
near "since: total hours" "$(cell "$S" "$TOTAL" 'hour')" 2
near "since: total \$ per finished task" "$(cell "$S" "$TOTAL" 'per')" 3.5
for c in spent hour; do
  sum=0
  while IFS= read -r k; do
    v=$(cellnum "$(cell "$S" "^$k\$" "$c")")
    sum=$(awk -v a="$sum" -v b="${v:-0}" 'BEGIN { printf "%.4f", a + b }')
  done < <(rowkeys "$S" | grep -vE "$TOTAL")
  near "since: the $c total is the sum of its rows" "$(cell "$S" "$TOTAL" "$c")" "$sum"
done
S='Tasks by size'
near "since: S finished" "$(cell "$S" '^S$' 'finished|done')" 1
near "since: S p50" "$(cell "$S" '^S$' 'p50')" 40
near "since: M finished" "$(cell "$S" '^M$' 'finished|done')" 2
near "since: M p50 of [30,90] (nearest rank)" "$(cell "$S" '^M$' 'p50')" 30
near "since: M p90" "$(cell "$S" '^M$' 'p90')" 90
kind "since: M parked by hand, 1 of 3" "$(cell "$S" '^M$' 'parked')" hand 0.333333
v=$(cell "$S" '^M$' 'parked'); out="cell: '$v'"; grep -q decision <<<"$v" && bad "since: the old run's decision park is gone" || ok
near "since: M retried" "$(cell "$S" '^M$' 'retr|attempt')" 0 pct
near "since: L unchanged" "$(cell "$S" '^L$' 'p90')" 120
S='Tokens and cost by model'
near "since: model-large-1 input (r2 + a4)" "$(cell "$S" '^model-large-1$' '^input')" 2600
near "since: model-large-1 \$" "$(cell "$S" '^model-large-1$' '^([$]|usd|cost)')" 18
near "since: model-small-1 cache read (a2 + a5)" "$(cell "$S" '^model-small-1$' 'read')" 1200
near "since: model-small-1 \$" "$(cell "$S" '^model-small-1$' '^([$]|usd|cost)')" 7
S='Attended sessions'
eq "since: the month before it is gone" "$(rowkeys "$S" | grep -vE "$TOTAL")" $'2026-11\n2026-12'
near "since: 2026-11 total" "$(cell "$S" '^2026-11$' 'total')" 13
S='Reviews'
eq "since: the review before it is gone" "$(rowkeys "$S" | LC_ALL=C sort)" $'beta\ndemo'
none "since"
km "$WEB_A" "$R" report --since 2026-11-10 --json
code "since --json: exit 0" 0
one_obj "since --json"
xcheck 'Hawthorne runs' runs
xcheck 'Tokens and cost by model' models
eq "since --json: no number of the dropped run or the full totals" \
  "$(jq1 '[.runs | .. | numbers] | any(. == 6.4 or . == 3.2 or . == 20.4)')" false
eq "since --json: no model total from before it" "$(jq1 '[.models | .. | numbers] | any(. == 4000 or . == 25)')" false
eq "since --json: no old month or old review" \
  "$(jq1 '(.attended | tostring | contains("2026-10")) or (.reviews | tostring | contains("old-spec"))')" false
since_json=$(cat "$OUT")
km "$WEB_A" "$R" report --json --since 2026-11-10
eq "since: flags in either order give the same output" "$(cat "$OUT")" "$since_json"

# ---- KIT_METRICS_TRANSCRIPTS unset: $HOME/.claude/projects --------------------------------------------------------------
NOTR=1 md "$WEB_A" "$R" report
code "unset KIT_METRICS_TRANSCRIPTS: exit 0" 0
eq "unset: only the transcript under \$HOME/.claude/projects is attended" "$(rowkeys 'Attended sessions' | grep -vE "$TOTAL")" 2026-10

# ==== R10: refusals, each beside a neighbour that passes ==================================================================
for args in "--since 2026-13-01" "--since x" "--since 2026-02-30" "--since 2026-1-05" "--since" "--frob" "extra" \
  "--json extra" "--since 2026-11-10 extra" "--json --frob"; do
  read -ra av <<<"$args"
  km "$WEB_A" "$R" report "${av[@]}"
  code "R10: report $args: exit 2" 2
  [[ ! -s "$OUT" ]] && ok || bad "R10: report $args prints nothing on stdout"
done
for args in "--since 2026-02-28" "--since 2026-12-01" "--json --since 2026-12-01"; do
  read -ra av <<<"$args"
  km "$WEB_A" "$R" report "${av[@]}"
  code "R10 neighbour: report $args: exit 0" 0
  [[ -s "$OUT" ]] && ok || bad "R10 neighbour: report $args prints the report"
done

P="$WORK/plain" N="$WORK/nogit" WP="$WORK/wsplain"
new_git "$P"; mkdir -p "$N" "$WP"
p0=$(snap "$P") n0=$(snap "$N")
for dir in "$P" "$N"; do
  km "$WEB_A" "$dir" report
  code "R10: report in ${dir##*/}: exit 1" 1
  has "R10: report in ${dir##*/} names ENABLE_HINT" "$WEB_HINT"
  km "$WEB_A" "$dir" report --json
  code "R10: report --json in ${dir##*/}: exit 1" 1
  [[ ! -s "$OUT" ]] && ok || bad "R10: report --json in ${dir##*/} prints nothing on stdout"
  km "$WEB_A" "$dir" report --frob
  code "R10: flags are parsed before the root: report --frob in ${dir##*/}: exit 2" 2
done
km "$WS_A" "$WP" report
code "R10: report outside a workspace: exit 1" 1
has "R10: and names the workspace kit's ENABLE_HINT" "$WS_HINT"
eq "R10: nothing written in the repo without the marker" "$(snap "$P")" "$p0"
eq "R10: nothing written outside git" "$(snap "$N")" "$n0"
eq "R10: report wrote nothing in the main checkout" "$(snap "$R")" "$r0"
eq "R10: report wrote nothing under the transcripts root" "$(snap "$T")" "$t0"
eq "R10: report wrote nothing under HOME" "$(snap "$HOME")" "$h0"

# ==== The workspace mock: the same history at the root gives the same report =============================================
W="$WORK/ws" TW="$WORK/trw"
mkdir -p "$W/.wskit"; : > "$W/.wskit/kit.conf"
new_git "$W/src/a"
for id in 20261105T120000Z 20261115T120000Z; do put "run-$id.json" "$W/.agent/hawthorne"; put "stream-$id.jsonl" "$W/.agent/hawthorne"; done
put run-20261201T120000Z.json "$W/.agent/hawthorne"
put metrics.csv "$W/.agent"
for f in att-a1.jsonl att-a2.jsonl att-a3.jsonl in-run.jsonl; do put "$f" "$TW/$(enc "$W")"; done
for f in att-a4.jsonl att-a5.jsonl; do put "$f" "$TW/$(enc "$W/src/a")"; done
w0=$(snap "$W")
KIT_METRICS_TRANSCRIPTS="$TW" km "$WS_A" "$W/src/a" report
code "workspace: report from a repo inside it: exit 0" 0
eq "workspace: the same report as the web mock's" "$(cat "$OUT")" "$(cat "$WORK/web-full.md")"
KIT_METRICS_TRANSCRIPTS="$TW" km "$WS_A" "$W" report --json
code "workspace: report --json: exit 0" 0
eq "workspace: the same --json as the web mock's" "$(cat "$OUT")" "$(cat "$WORK/web-full.json")"
KIT_METRICS_TRANSCRIPTS="$TW" km "$WS_A" "$W" report --since 2026-13-01
code "workspace: a bad --since: exit 2" 2
eq "workspace: report wrote nothing" "$(snap "$W")" "$w0"

# ==== R9: no data =========================================================================================================
for kit in web ws; do
  if [[ "$kit" == web ]]; then Z="$WORK/empty"; web_repo "$Z"; A=$WEB_A
  else Z="$WORK/ws-empty"; mkdir -p "$Z/.wskit"; : > "$Z/.wskit/kit.conf"; A=$WS_A; fi
  KIT_METRICS_TRANSCRIPTS="$WORK/no-such-root" md "$A" "$Z" report
  code "R9 $kit: an empty repo: exit 0" 0
  heads "R9 $kit"
  eq "R9 $kit: no tables" "$(grep -c '^|' "$MD")" 0
  eq "R9 $kit: Hawthorne runs says so" "$(sect 'Hawthorne runs' | grep -v '^[[:space:]]*$')" "no Hawthorne runs yet"
  for s in 'Tasks by size' 'Tokens and cost by model' 'Attended sessions' 'Reviews'; do
    v=$(sect "$s" | grep -v '^[[:space:]]*$')
    out="## $s: $v"; grep -qxE 'no .+ yet\.?' <<<"$v" && ok || bad "R9 $kit: ## $s says no ... yet"
  done
  none "R9 $kit"
  KIT_METRICS_TRANSCRIPTS="$WORK/no-such-root" km "$A" "$Z" report --json
  code "R9 $kit: --json: exit 0" 0
  one_obj "R9 $kit --json"
done

# ==== R4: corrupt run files ===============================================================================================
C="$WORK/r4" TC="$WORK/tr4"
web_repo "$C"
put run-20261105T120000Z.json "$C/.agent/hawthorne"; put stream-20261105T120000Z.jsonl "$C/.agent/hawthorne"
printf '{not json\n' > "$C/.agent/hawthorne/run-20261106T120000Z.json"
put metrics.csv "$C/.agent"
put att-a1.jsonl "$TC/$(enc "$C")"
KIT_METRICS_TRANSCRIPTS="$TC" md "$WEB_A" "$C" report
code "R4: one corrupt run file beside a good one: exit 0" 0
heads "R4"
eq "R4: the good run is still shown" "$(rowkeys 'Hawthorne runs' | grep -vE "$TOTAL")" 2026-11-05
v=$(sect Unreadable)
out=$v; grep -qE '(^|[^a-z])runs([^a-z]|$).*(^|[^0-9.])1([^0-9.]|$)' <<<"$v" && ok || bad "R4: Unreadable names runs with its count, 1"
grep -qE '(^|[^a-z])none' <<<"$v" && bad "R4: Unreadable doesn't say none" || ok
KIT_METRICS_TRANSCRIPTS="$TC" km "$WEB_A" "$C" report --json
code "R4: --json: exit 0" 0
one_obj "R4 --json"
eq "R4: --json counts the run file" "$(jq1 '[.unreadable.skipped.runs, .unreadable.unrecognised]')" '[1,[]]'

rm -f "$C/.agent/hawthorne/run-20261105T120000Z.json" "$C/.agent/hawthorne/stream-20261105T120000Z.jsonl"
printf '{"tasks": "x", "spent_usd": "1"}\n' > "$C/.agent/hawthorne/run-20261107T120000Z.json"
c0=$(snap "$C")
KIT_METRICS_TRANSCRIPTS="$TC" md "$WEB_A" "$C" report
code "R4: every run file corrupt: exit 3" 3
heads "R4 all corrupt: still printed"
v=$(sect Unreadable)
out=$v; grep -qiE 'runs.*recogni[sz]ed|recogni[sz]ed.*runs' <<<"$v" && ok || bad "R4: Unreadable names runs as not recognised"
eq "R4: the attended sessions are still printed" "$(rowkeys 'Attended sessions' | grep -vE "$TOTAL")" 2026-10
eq "R4: the reviews are still printed" "$(rowkeys 'Reviews' | LC_ALL=C sort)" $'beta\ndemo\nold-spec'
KIT_METRICS_TRANSCRIPTS="$TC" km "$WEB_A" "$C" report --json
code "R4: every run file corrupt, --json: exit 3" 3
one_obj "R4 all corrupt --json"
eq "R4: --json names runs as unrecognised, with both files skipped" \
  "$(jq1 '[.unreadable.skipped.runs, .unreadable.unrecognised]')" '[2,["runs"]]'
eq "R4: report wrote nothing" "$(snap "$C")" "$c0"

# ==== R2 end to end, and the text kept ===================================================================================
# Markers (ZQMARK..) sit in every text field of a stream's and a transcript's lines, and in model ids that fail the
# pattern. A run's campaign is zq|zw, its stage S|2, and a METRICS_FILE spec is bad|spec.
M2="$WORK/r2" T2="$WORK/tr2"
web_repo "$M2"
put run-20261210T120000Z.json "$M2/.agent/hawthorne"; put stream-20261210T120000Z.jsonl "$M2/.agent/hawthorne"
put metrics-pipe.csv "$M2/.agent" metrics.csv
put marker.jsonl "$T2/$(enc "$M2")"
m0=$(snap "$M2")
KIT_METRICS_TRANSCRIPTS="$T2" md "$WEB_A" "$M2" report
code "R2: report: exit 0" 0
heads "R2"
cols "R2: a | in a campaign, stage or spec name"
run cat "$OUT" "$ERR"
hasnt "R2: no marker from a stream or transcript (stdout and stderr)" '[Zz][Qq][Mm][Aa][Rr][Kk]'
hasnt "R2: no session id or uuid" 'sess-|uuid-'
hasnt "R2: no campaign or spec name with a |" 'zw|bad[|]spec|S[|]2'
S='Hawthorne runs'
eq "text kept: a campaign with a | shows as ?" "$(cell "$S" '^2026-12-10$' 'campaign')" '?'
eq "text kept: a stage with a | shows as ?" "$(cell "$S" '^2026-12-10$' '^stage')" '?'
eq "a run with no finished task: \$ per finished task is -" "$(cell "$S" '^2026-12-10$' 'per')" '-'
near "R2: the run is still read" "$(cell "$S" '^2026-12-10$' 'spent')" 1.5
S='Tokens and cost by model'
near "R2: model ids failing the pattern are other (stream and transcript)" "$(cell "$S" '^other$' '^([$]|usd|cost)')" 0.55
near "R2: the stream's good model is read" "$(cell "$S" '^model-large-1$' '^([$]|usd|cost)')" 0.5
near "R2: the transcript's good model is read" "$(cell "$S" '^model-small-1$' '^([$]|usd|cost)')" 0.6
near "R2: the transcript's session is attended" "$(cell 'Attended sessions' '^2026-12$' 'total')" 0.9
S='Reviews'
near "text kept: a spec name with a | shows as ?" "$(cell "$S" '^[?]$' 'finding')" 2
near "and a good spec name is kept" "$(cell "$S" '^good-spec$' 'minute')" 5
KIT_METRICS_TRANSCRIPTS="$T2" km "$WEB_A" "$M2" report --json
code "R2: report --json: exit 0" 0
one_obj "R2 --json"
run cat "$OUT" "$ERR"
hasnt "R2 --json: no marker from a stream or transcript" '[Zz][Qq][Mm][Aa][Rr][Kk]'
hasnt "R2 --json: no session id or uuid" 'sess-|uuid-'
eq "R2: report wrote nothing" "$(snap "$M2")" "$m0"

# ==== R18: --help lists report, and AGENTS.md's range prints exactly --help =============================================
km "$WEB_A" "$N" --help
code "R18: --help exits 0, outside a kit repo too" 0
has "R18: --help lists kit-metrics report" 'kit-metrics report'
has "R18: --help names --since" '--since'
has "R18: --help names --json" '--json'
has "R18: --help names KIT_METRICS_TRANSCRIPTS" 'KIT_METRICS_TRANSCRIPTS'
has "R18: --help still lists log and show" 'kit-metrics log <slug>'
help=$(cat "$OUT")
first=$(grep -n '^# kit-metrics' "$KM" 2>/dev/null | head -n1 | cut -d: -f1)
end=$(awk -v f="${first:-0}" 'NR >= f && f > 0 { if ($0 ~ /^#/) e = NR; else exit } END { print e + 0 }' "$KM" 2>/dev/null)
eq "R18: --help prints the whole contiguous header comment" "$help" "$(sed -n "${first:-1},${end:-1}p" "$KM" 2>/dev/null)"
range=$(grep -oE '`kit-metrics` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
eq "R18: AGENTS.md's kit-metrics range is the whole header" "$range" "$first,$end"
eq "R18: AGENTS.md's kit-metrics range prints exactly --help" "$(sed -n "${range:-1,1}p" "$KM" 2>/dev/null)" "$help"

finish
