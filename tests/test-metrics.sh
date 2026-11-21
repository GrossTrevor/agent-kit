#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-install T15 (R46-R50, R57): `kit-metrics` for one repo, on the web mock, in scratch repos under $WORK with a
# fixture ship branch, change report and review file. Workspaces and linked worktrees are T16's (test-metrics-workspace).
#
# The contract (bin/kit-metrics; its header comment is its --help):
#   kit-metrics log <slug> [review_minutes] [escaped_defects]
#     appends one row to <main checkout>/METRICS_FILE, writing the header first when the file is new:
#       date,spec,branch,commits,files,added,removed,change_level,review_findings_confirmed,review_minutes,escaped_defects
#     date is `date +%F`; branch is <BRANCH_PREFIX><slug>; commits is `rev-list --count <base>..<branch>`; files, added
#     and removed are `diff --shortstat <base>...<branch>` (the branch's own work: a commit on the base after the
#     branch point doesn't count); change_level is RISK_LEVEL_REGEX's first group on RISK_REPORT_FILE's first line, else
#     `unknown`; review_findings_confirmed counts lines starting `- [confirmed]` in the first REVIEW_PATHS file that
#     exists ({slug} and {branch} filled in), else 0. Every path is under the main checkout. Exit 0.
#     Without the branch: commits, files, added and removed are 0, a line says "warning" and names the branch, exit 0.
#   A slug not matching ^[a-z0-9][a-z0-9._-]*$ (or none), or a review_minutes or escaped_defects that isn't a whole
#   number of zero or more: exit 2, and nothing is written (no file, no directory, the CSV unchanged).
#   Outside a kit-enabled repo (a git repo without ENABLE_MARKER, or no git repo at all): exit 1, the output naming
#   ENABLE_HINT, nothing written. `show` refuses the same way.
#   kit-metrics show: the file as a table (no commas; the header's names and each row's fields in order, separated by
#   whitespace), or `no metrics yet` when there is none. Exit 0 either way, and it writes nothing.
#   kit-metrics --help: the header comment, exactly (from the line starting `# kit-metrics` to the end of that comment
#   block), exit 0, from anywhere. AGENTS.md names the range as `kit-metrics` `<first>,<last>`, and sed -n of that
#   range prints exactly what --help prints. Any other subcommand: exit 2.
# KIT_METRICS_BIN and KIT_METRICS_AGENTS_MD point the test at another script or AGENTS.md (to check a reference).
# Synthetic data only; needs no git history and no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset METRICS_FILE BRANCH_PREFIX RISK_REPORT_FILE RISK_LEVEL_REGEX REVIEW_PATHS

KM=${KIT_METRICS_BIN:-"$CORE/bin/kit-metrics"}
AGENTS_MD=${KIT_METRICS_AGENTS_MD:-"$CORE/AGENTS.md"}
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
[[ -f "$WEB_A" ]] || { out=""; bad "the web mock's adapter exists"; finish; exit 1; }
export KIT_ADAPTER="$WEB_A"
MARKER=.kit/mock.conf HINT='run mock-enable'  # the web mock's ENABLE_MARKER and ENABLE_HINT
HDR="date,spec,branch,commits,files,added,removed,change_level,review_findings_confirmed,review_minutes,escaped_defects"
DATE_RE='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
[[ -x "$KM" ]] && ok || { out=""; bad "kit-metrics exists and is executable ($KM)"; }

at() { local d=$1; shift; out=$(cd "$d" && "$@" 2>&1); rc=$?; return 0; }  # at <dir> <cmd...>: run from <dir>
snap() {  # every path under <dir> but .git, and each file's hash
  ( cd "$1" || exit 1
    find . -path ./.git -prune -o -print | LC_ALL=C sort
    find . -path ./.git -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum )
}
lines() { local i; for ((i = 1; i <= $2; i++)); do printf '%s line %d\n' "$1" "$i"; done; }  # lines <tag> <n>
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
kit_repo() {  # kit_repo <dir>: a kit-enabled repo on main: README, the marker, old.txt (4 lines), docs/notes.md
  new_git "$1"
  mkdir -p "$1/.kit" "$1/docs"; : > "$1/$MARKER"
  lines old 4 > "$1/old.txt"; echo notes > "$1/docs/notes.md"
  commit "$1" base
}
row_of() { tail -n1 "$1" 2>/dev/null | cut -d, -f2-; }  # every field but the date
date_of() { tail -n1 "$1" 2>/dev/null | cut -d, -f1; }
nf_of() { tail -n1 "$1" 2>/dev/null | awk -F, '{print NF}'; }

# ---- Fixture A: ship/alpha, three commits, 3 files +8 -2; the base moves on after the branch point --------------------
A="$WORK/a"
kit_repo "$A"
git -C "$A" checkout -qb ship/alpha
mkdir -p "$A/src"; lines a 5 > "$A/src/a.txt"; commit "$A" "add a"
{ echo "old line 1"; echo "new line"; echo "old line 4"; } > "$A/old.txt"; commit "$A" "edit old"
lines b 2 > "$A/src/b.txt"; commit "$A" "add b"
git -C "$A" checkout -q main
lines main-only 7 > "$A/main-only.txt"; commit "$A" "base moves on"
mkdir -p "$A/.agent/review/ship"
printf '# Change report: RISK\n\nNeeds attention\n# Change report: NONE\n' > "$A/.agent/change-report.md"
printf 'approve\n- [confirmed] a synthetic finding\n- [rejected] not one\n- [confirmed] another\n- [plausible] maybe\n' \
  > "$A/.agent/review/ship/alpha.md"
CSV_A="$A/.agent/metrics.csv"

# ---- log: a row's columns under the web kit's header (R46, R47) --------------------------------------------------------
d0=$(date +%F)
at "$A/docs" "$KM" log alpha 25 1
d1=$(date +%F)
code "log alpha: exit 0" 0
[[ -f "$CSV_A" ]] && ok || bad "log writes METRICS_FILE in the main checkout"
eq "the first line is the web kit's header" "$(head -n1 "$CSV_A" 2>/dev/null)" "$HDR"
eq "one header and one row" "$({ wc -l < "$CSV_A"; } 2>/dev/null | tr -d ' ')" 2
eq "the row has 11 columns" "$(nf_of "$CSV_A" 2>/dev/null)" 11
eq "the row: spec, branch, commits, files, added, removed, level, findings, minutes, defects" \
  "$(row_of "$CSV_A" 2>/dev/null)" "alpha,ship/alpha,3,3,8,2,RISK,2,25,1"
dt=$(date_of "$CSV_A" 2>/dev/null)
[[ "$dt" =~ $DATE_RE && ( "$dt" == "$d0" || "$dt" == "$d1" ) ]] && ok || { out="got: $dt"; bad "the date column is today's date"; }
[[ ! -e "$A/docs/.agent" ]] && ok || { out=""; bad "nothing is written under the directory it ran from"; }

at "$A" "$KM" log alpha 0 0
code "log again, zeros allowed: exit 0" 0
eq "a second row is appended, the header not repeated" "$(grep -c '^date,' "$CSV_A" 2>/dev/null)/$({ wc -l < "$CSV_A"; } 2>/dev/null | tr -d ' ')" "1/3"
eq "the second row ends in the two zeros" "$(row_of "$CSV_A")" "alpha,ship/alpha,3,3,8,2,RISK,2,0,0"

# ---- Fixture B: no change report gives unknown; no review file gives 0 (R47) -------------------------------------------
B="$WORK/b"
kit_repo "$B"
git -C "$B" checkout -qb ship/gamma
lines g 1 > "$B/g.txt"; commit "$B" "add g"
git -C "$B" checkout -q main
CSV_B="$B/.agent/metrics.csv"
at "$B" "$KM" log gamma 3 0
code "log gamma: exit 0" 0
eq "no change report: unknown; no review file: 0" "$(row_of "$CSV_B" 2>/dev/null)" "gamma,ship/gamma,1,1,1,0,unknown,0,3,0"
# A report whose first line doesn't match RISK_LEVEL_REGEX is unknown too, whatever a later line says.
mkdir -p "$B/.agent"
printf 'Nothing to report\n# Change report: LOW\n' > "$B/.agent/change-report.md"
at "$B" "$KM" log gamma 3 0
code "log gamma with an unmatched report: exit 0" 0
eq "a first line the regex doesn't match: unknown" "$(row_of "$CSV_B")" "gamma,ship/gamma,1,1,1,0,unknown,0,3,0"
rm -f "$B/.agent/change-report.md"

# ---- A missing branch: zeros and a warning (R47) ------------------------------------------------------------------------
at "$B" "$KM" log nobranch 1 2
code "log without the branch: exit 0" 0
has "a warning names the missing branch" '[Ww]arning.*ship/nobranch|ship/nobranch.*[Ww]arning'
eq "the missing branch's row: zeros" "$(row_of "$CSV_B" | cut -d, -f1-6)" "nobranch,ship/nobranch,0,0,0,0"
eq "and its minutes and defects" "$(row_of "$CSV_B" | cut -d, -f9-)" "1,2"
eq "the missing branch's row has 11 columns" "$(nf_of "$CSV_B")" 11

# ---- A bad slug or number: exit 2, nothing written (R48) ----------------------------------------------------------------
b0=$(snap "$B")
for args in "Bad" "a,b" "-x" "" "../x" ".hidden" "Beta_1" "gamma -1" "gamma 1.5" "gamma abc" "gamma 2 x" "gamma 2 -3" \
  "gamma 1,2"; do
  if [[ -z "$args" ]]; then at "$B" "$KM" log ""; else read -ra av <<<"$args"; at "$B" "$KM" log "${av[@]}"; fi
  code "log '$args': exit 2" 2
done
at "$B" "$KM" log
code "log without a slug: exit 2" 2
at "$B" "$KM" frobnicate
code "an unknown subcommand: exit 2" 2
at "$B" "$KM"
code "no subcommand: exit 2" 2
eq "the refusals left the repo and its CSV as they were" "$(snap "$B")" "$b0"

C="$WORK/c"
kit_repo "$C"
c0=$(snap "$C")
at "$C" "$KM" log Bad 1 1
code "log Bad in a repo with no metrics yet: exit 2" 2
at "$C" "$KM" log fine 1x
code "log fine 1x in a repo with no metrics yet: exit 2" 2
eq "no METRICS_FILE and no directory were created" "$(snap "$C")" "$c0"

# ---- Outside a kit-enabled repo: exit 1, naming ENABLE_HINT (R49) -------------------------------------------------------
P="$WORK/plain"
new_git "$P"
git -C "$P" checkout -qb ship/alpha
git -C "$P" checkout -q main
N="$WORK/nogit"
mkdir -p "$N"
p0=$(snap "$P") n0=$(snap "$N")
for dir in "$P" "$N"; do
  at "$dir" "$KM" log alpha 1 1
  code "log in ${dir##*/}: exit 1" 1
  has "log in ${dir##*/} names ENABLE_HINT" "$HINT"
  at "$dir" "$KM" show
  code "show in ${dir##*/}: exit 1" 1
  has "show in ${dir##*/} names ENABLE_HINT" "$HINT"
done
eq "nothing was written in the repo without the marker" "$(snap "$P")" "$p0"
eq "nothing was written in the directory outside git" "$(snap "$N")" "$n0"

# ---- show, with and without a file, writing nothing (R50) ---------------------------------------------------------------
at "$C" "$KM" show
code "show with no file: exit 0" 0
has "show with no file says so" '^no metrics yet$'
eq "show with no file wrote nothing" "$(snap "$C")" "$c0"

a0=$(snap "$A")
at "$A/docs" "$KM" show
code "show with a file: exit 0" 0
hasnt "show prints a table, not the CSV" ','
hasnt "show with a file doesn't say there are none" 'no metrics yet'
has "show's first line is the header's names, in order" \
  '^date[[:space:]]+spec[[:space:]]+branch[[:space:]]+commits[[:space:]]+files[[:space:]]+added[[:space:]]+removed[[:space:]]+change_level[[:space:]]+review_findings_confirmed[[:space:]]+review_minutes[[:space:]]+escaped_defects[[:space:]]*$'
has "show prints the first row's fields, in order" \
  '^[0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]+alpha[[:space:]]+ship/alpha[[:space:]]+3[[:space:]]+3[[:space:]]+8[[:space:]]+2[[:space:]]+RISK[[:space:]]+2[[:space:]]+25[[:space:]]+1[[:space:]]*$'
eq "show prints the header and both rows" "$(grep -c . <<<"$out")" 3
eq "show with a file wrote nothing" "$(snap "$A")" "$a0"

# ---- The paths and the prefix come from the adapter keys (R46, R47) -----------------------------------------------------
K="$WORK/k2"
mkdir -p "$K"
cp -R "$CORE/tests/mocks/web/kit" "$K/kit"
{ echo "BRANCH_PREFIX=feat/"
  echo "METRICS_FILE=.agent/m/rows.csv"
  echo "RISK_REPORT_FILE=.agent/reports/risk.md"
  echo "RISK_LEVEL_REGEX=^Risk level: ([A-Z]+)"
  echo "REVIEW_PATHS=.agent/nope/{slug}.md"
  echo "REVIEW_PATHS=.agent/rev/{branch}-review.md"
  echo "REVIEW_PATHS=.agent/review/{branch}.md"; } >> "$K/kit/adapter.conf"  # exists too, but isn't the first
D="$WORK/d"
kit_repo "$D"
git -C "$D" checkout -qb feat/beta
lines x 3 > "$D/x.txt"; lines y 1 > "$D/y.txt"; commit "$D" "add x and y"
git -C "$D" checkout -q main
git -C "$D" checkout -qb ship/beta
lines decoy 9 > "$D/decoy.txt"; commit "$D" "decoy one"; lines decoy2 2 > "$D/decoy2.txt"; commit "$D" "decoy two"
git -C "$D" checkout -q main
mkdir -p "$D/.agent/reports" "$D/.agent/rev/feat" "$D/.agent/review/ship" "$D/.agent/review/feat"
printf 'Risk level: LOW\n' > "$D/.agent/reports/risk.md"
printf '# Change report: NONE\n' > "$D/.agent/change-report.md"
printf -- '- [confirmed] the one\n' > "$D/.agent/rev/feat/beta-review.md"
printf -- '- [confirmed] decoy\n- [confirmed] decoy\n- [confirmed] decoy\n' > "$D/.agent/review/ship/beta.md"
printf -- '- [confirmed] decoy\n- [confirmed] decoy\n' > "$D/.agent/review/feat/beta.md"
KIT_ADAPTER="$K/kit/adapter.conf" at "$D" "$KM" log beta 7 2
code "log beta under the copied kit's keys: exit 0" 0
eq "the row is in that kit's METRICS_FILE, from its prefix, report, regex and review path" \
  "$(row_of "$D/.agent/m/rows.csv" 2>/dev/null)" "beta,feat/beta,1,2,4,0,LOW,1,7,2"
eq "that file starts with the header" "$(head -n1 "$D/.agent/m/rows.csv" 2>/dev/null)" "$HDR"
[[ ! -e "$D/.agent/metrics.csv" ]] && ok || { out=""; bad "the default METRICS_FILE isn't written when the kit sets another"; }
KIT_ADAPTER="$K/kit/adapter.conf" at "$D" "$KM" show
code "show under the copied kit's keys: exit 0" 0
has "show reads that kit's METRICS_FILE" '[[:space:]]beta[[:space:]]+feat/beta[[:space:]]'

# ---- --help prints the header, and AGENTS.md's range prints exactly it (R57) ---------------------------------------------
at "$N" "$KM" --help
code "--help exits 0, outside a kit repo too" 0
has "--help shows log" 'kit-metrics log <slug> \[review_minutes\] \[escaped_defects\]'
has "--help shows show" 'kit-metrics show'
help=$out
first=$(grep -n '^# kit-metrics' "$KM" 2>/dev/null | head -n1 | cut -d: -f1)
end=$(awk -v f="${first:-0}" 'NR >= f && f > 0 { if ($0 ~ /^#/) e = NR; else exit } END { print e + 0 }' "$KM" 2>/dev/null)
[[ -n "$first" && "$end" -ge "$first" ]] && ok || { out="first=$first end=$end"; bad "the header starts with a '# kit-metrics' line"; }
eq "--help prints the whole header comment" "$help" "$(sed -n "${first:-1},${end:-1}p" "$KM" 2>/dev/null)"
# shellcheck disable=SC2016  # the backticks are markdown
range=$(grep -oE '`kit-metrics` `[0-9]+,[0-9]+`' "$AGENTS_MD" | head -n1 | grep -oE '[0-9]+,[0-9]+')
[[ -n "$range" ]] && ok || { out=""; bad "AGENTS.md names kit-metrics' --help range"; }
eq "AGENTS.md's kit-metrics range is the whole header" "$range" "$first,$end"
eq "AGENTS.md's kit-metrics range is what --help prints" "$(sed -n "${range:-1,1}p" "$KM" 2>/dev/null)" "$help"

finish
