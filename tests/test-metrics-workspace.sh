#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-install T16 (R46, R47): `kit-metrics log` in a workspace of several repos and from a linked worktree.
# T15's test-metrics.sh covers one repo; this file covers where the row goes and what it sums when there's more than one
# checkout. Everything is built in $WORK: a workspace under the workspace mock (tests/mocks/workspace) and a repo under
# the web mock (tests/mocks/web).
#
# The contract:
#   In a workspace (WORKSPACE_MODE=multi-repo-workspace), run from the root or anywhere under it, `log <slug>` appends
#   one row to <workspace root>/METRICS_FILE. commits, files, added and removed are each the sum, over every repo the
#   workspace names (WORKSPACE_REPOS) that has the local branch <BRANCH_PREFIX><slug>, of that repo's
#   `rev-list --count <base>..<branch>` and `diff --shortstat <base>...<branch>`. A repo without the branch adds
#   nothing, whatever its HEAD or other branches hold. The change report and the review file are read under the
#   workspace root. Nothing is written inside the repos. If no repo has the branch: zeros, a warning naming the
#   branch, exit 0.
#   In a linked worktree of a repo, `log` appends to the main checkout's METRICS_FILE, reads the change report and the
#   review file from the main checkout, counts the base against <BRANCH_PREFIX><slug> (not the worktree's HEAD), and
#   writes nothing in the worktree.
# KIT_METRICS_BIN points the test at another script (to check a reference). Synthetic data only; no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset METRICS_FILE BRANCH_PREFIX RISK_REPORT_FILE RISK_LEVEL_REGEX REVIEW_PATHS WORKSPACE_MODE WORKSPACE_REPOS

KM=${KIT_METRICS_BIN:-"$CORE/bin/kit-metrics"}
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"   # ENABLE_MARKER .wskit/kit.conf, BRANCH_PREFIX feature/, src/*
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"        # ENABLE_MARKER .kit/mock.conf, BRANCH_PREFIX ship/
for f in "$WS_A" "$WEB_A"; do [[ -f "$f" ]] || { out=""; bad "the mock adapter exists ($f)"; finish; exit 1; }; done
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
base_repo() {  # base_repo <dir>: a repo on main with README and old.txt (4 lines)
  new_git "$1"; lines old 4 > "$1/old.txt"; commit "$1" base
}
row_of() { tail -n1 "$1" 2>/dev/null | cut -d, -f2-; }  # every field but the date
date_of() { tail -n1 "$1" 2>/dev/null | cut -d, -f1; }
nrows() { { wc -l < "$1"; } 2>/dev/null | tr -d ' '; }

# ==== The workspace ======================================================================================================
# src/a and src/b have feature/wsum; src/c doesn't, and sits on another branch with work of its own; src/notes isn't a
# repo. The numbers differ in every column, so the sum can't be mistaken for one repo's, the other's, or a maximum:
#   a: 2 commits, 2 files, +5 -1          b: 3 commits, 3 files, +4 -2          sum: 5 commits, 5 files, +9 -3
W="$WORK/ws"
mkdir -p "$W/.wskit" "$W/src/notes"; : > "$W/.wskit/kit.conf"; echo "not a repo" > "$W/src/notes/readme.txt"
SA="$W/src/a" SB="$W/src/b" SC="$W/src/c"
base_repo "$SA"
git -C "$SA" checkout -qb feature/wsum
lines a1 4 > "$SA/a1.txt"; commit "$SA" "add a1"
{ echo "old line 1"; echo "a's line"; echo "old line 3"; echo "old line 4"; } > "$SA/old.txt"; commit "$SA" "edit old"
git -C "$SA" checkout -q main
lines a-main 6 > "$SA/a-main.txt"; commit "$SA" "a's base moves on"   # after the branch point: not the branch's work
base_repo "$SB"
git -C "$SB" checkout -qb feature/wsum
lines b1 3 > "$SB/b1.txt"; commit "$SB" "add b1"
{ echo "old line 1"; echo "old line 4"; } > "$SB/old.txt"; commit "$SB" "trim old"
lines b2 1 > "$SB/b2.txt"; commit "$SB" "add b2"
git -C "$SB" checkout -q main
base_repo "$SC"
git -C "$SC" checkout -qb feature/other   # left checked out: a HEAD ahead of main, on a different branch
lines c1 7 > "$SC/c1.txt"; commit "$SC" "c's own work"
rm "$SC/old.txt"; commit "$SC" "c drops old"
mkdir -p "$W/.agent/review/feature" "$SA/.agent"
printf '# Change report: RISK\n' > "$W/.agent/change-report.md"
printf -- '- [confirmed] one\n- [rejected] no\n- [confirmed] two\n- [confirmed] three\n' > "$W/.agent/review/feature/wsum.md"
printf '# Change report: LOW\n' > "$SA/.agent/change-report.md"   # a decoy inside a repo: the root's report wins
CSV_W="$W/.agent/metrics.csv"
ra0=$(snap "$SA") rb0=$(snap "$SB") rc0=$(snap "$SC")
mkdir -p "$SB/deep/er"

# ---- two repos on the branch, one without: one row, the two summed, the third skipped (R46, R47) ---------------------
d0=$(date +%F)
KIT_ADAPTER="$WS_A" at "$SB/deep/er" "$KM" log wsum 30 1
d1=$(date +%F)
code "log wsum from deep inside a workspace repo: exit 0" 0
hasnt "no warning that the numbers are zeros, when two repos have the branch" '[Ww]arning.*zero'
[[ -f "$CSV_W" ]] && ok || { bad "the row goes to METRICS_FILE at the workspace root"; }
eq "the workspace's file starts with the web kit's header" "$(head -n1 "$CSV_W" 2>/dev/null)" "$HDR"
eq "one header and exactly one row" "$(nrows "$CSV_W")" 2
eq "the row: a and b summed, c skipped; the root's report and review file" \
  "$(row_of "$CSV_W")" "wsum,feature/wsum,5,5,9,3,RISK,3,30,1"
dt=$(date_of "$CSV_W")
[[ "$dt" =~ $DATE_RE && ( "$dt" == "$d0" || "$dt" == "$d1" ) ]] && ok || { out="got: $dt"; bad "the date column is today's date"; }
eq "nothing was written in src/a" "$(snap "$SA")" "$ra0"
eq "nothing was written in src/c" "$(snap "$SC")" "$rc0"
rmdir "$SB/deep/er" "$SB/deep" 2>/dev/null
eq "nothing was written in src/b" "$(snap "$SB")" "$rb0"
[[ ! -e "$W/src/.agent" && ! -e "$W/src/notes/.agent" ]] && ok || { out=""; bad "nothing was written between the root and the repos"; }
eq "src/c is still on its own branch" "$(git -C "$SC" rev-parse --abbrev-ref HEAD)" "feature/other"

# From the root itself, the same numbers, appended under the same header.
KIT_ADAPTER="$WS_A" at "$W" "$KM" log wsum 0 0
code "log wsum from the workspace root: exit 0" 0
eq "a second row, the header not repeated" "$(grep -c '^date,' "$CSV_W" 2>/dev/null)/$(nrows "$CSV_W")" "1/3"
eq "the second row: the same sum" "$(row_of "$CSV_W")" "wsum,feature/wsum,5,5,9,3,RISK,3,0,0"

# A branch only the third repo has counts that repo alone.
git -C "$SC" branch feature/conly main
git -C "$SC" checkout -q feature/conly
lines conly 2 > "$SC/conly.txt"; commit "$SC" "c only"
git -C "$SC" checkout -q feature/other
KIT_ADAPTER="$WS_A" at "$W/src" "$KM" log conly 1 0
code "log conly, a branch only src/c has: exit 0" 0
eq "only src/c's numbers" "$(row_of "$CSV_W" | cut -d, -f1-6)" "conly,feature/conly,1,1,2,0"

# ---- no repo with the branch: zeros and a warning (R47) ---------------------------------------------------------------
n0=$(nrows "$CSV_W")
KIT_ADAPTER="$WS_A" at "$W" "$KM" log absent 4 2
code "log absent, no repo has the branch: exit 0" 0
has "a warning names the missing branch" '[Ww]arning.*feature/absent|feature/absent.*[Ww]arning'
eq "one more row" "$(nrows "$CSV_W")" "$((n0 + 1))"
eq "its numbers are zeros" "$(row_of "$CSV_W" | cut -d, -f1-6)" "absent,feature/absent,0,0,0,0"
eq "and it keeps the minutes and defects" "$(row_of "$CSV_W" | cut -d, -f9-)" "4,2"
eq "the row has 11 columns" "$(tail -n1 "$CSV_W" | awk -F, '{print NF}')" 11

# A workspace repo's linked worktree still logs at the workspace root.
WT2="$SA/.claude/worktrees/t2"
git -C "$SA" worktree add -q -b task/t2 "$WT2" feature/wsum
lines t2 3 > "$WT2/t2.txt"; commit "$WT2" "a task commit, not yet on the branch"
w20=$(snap "$WT2") n0=$(nrows "$CSV_W")
KIT_ADAPTER="$WS_A" at "$WT2" "$KM" log wsum 2 0
code "log wsum from a workspace repo's linked worktree: exit 0" 0
eq "the row lands at the workspace root" "$(nrows "$CSV_W")/$(row_of "$CSV_W")" "$((n0 + 1))/wsum,feature/wsum,5,5,9,3,RISK,3,2,0"
eq "nothing was written in that worktree" "$(snap "$WT2")" "$w20"

# ==== A linked worktree of a web-mock repo ===============================================================================
# R has ship/beta (2 commits, 2 files, +4 -0). The worktree is on a task branch one commit past ship/beta, holding its
# own decoy change report and review file; the main checkout holds the real ones.
R="$WORK/web"
new_git "$R"
mkdir -p "$R/.kit"; : > "$R/.kit/mock.conf"; commit "$R" "enable"
git -C "$R" checkout -qb ship/beta
lines x 3 > "$R/x.txt"; commit "$R" "add x"
lines y 1 > "$R/y.txt"; commit "$R" "add y"
git -C "$R" checkout -q main
WT="$R/.claude/worktrees/t1"
git -C "$R" worktree add -q -b task/t1 "$WT" ship/beta
lines z 5 > "$WT/z.txt"; commit "$WT" "a task commit, not yet on ship/beta"
mkdir -p "$R/.agent/review/ship" "$WT/.agent/review/ship" "$WT/sub"
printf '# Change report: RISK\n' > "$R/.agent/change-report.md"
printf -- '- [confirmed] real\n' > "$R/.agent/review/ship/beta.md"
printf '# Change report: LOW\n' > "$WT/.agent/change-report.md"
printf -- '- [confirmed] decoy\n- [confirmed] decoy\n' > "$WT/.agent/review/ship/beta.md"
CSV_R="$R/.agent/metrics.csv"
wt0=$(snap "$WT")

# ---- from a linked worktree: the row lands in the main checkout's file, nothing in the worktree (R46) ----------------
KIT_ADAPTER="$WEB_A" at "$WT/sub" "$KM" log beta 12 0
code "log beta from a linked worktree: exit 0" 0
hasnt "no warning: the one repo has the branch" '[Ww]arning'
[[ -f "$CSV_R" ]] && ok || { bad "the row goes to the main checkout's METRICS_FILE"; }
eq "the main checkout's file: the header and one row" "$(head -n1 "$CSV_R" 2>/dev/null)/$(nrows "$CSV_R")" "$HDR/2"
eq "the row: ship/beta against the base, the main checkout's report and review file" \
  "$(row_of "$CSV_R")" "beta,ship/beta,2,2,4,0,RISK,1,12,0"
eq "nothing was written in the worktree" "$(snap "$WT")" "$wt0"
[[ ! -e "$WT/.agent/metrics.csv" ]] && ok || { out=""; bad "no METRICS_FILE in the worktree"; }

KIT_ADAPTER="$WEB_A" at "$WT" "$KM" log beta 5 1
code "log beta again from the worktree's root: exit 0" 0
eq "appended in the main checkout, the header not repeated" "$(grep -c '^date,' "$CSV_R")/$(nrows "$CSV_R")" "1/3"
eq "the second row" "$(row_of "$CSV_R")" "beta,ship/beta,2,2,4,0,RISK,1,5,1"
eq "still nothing in the worktree" "$(snap "$WT")" "$wt0"

# A main checkout whose marker isn't committed (so the worktree doesn't have it) works the same way.
R2="$WORK/web2"
new_git "$R2"
git -C "$R2" checkout -qb ship/delta
lines d 2 > "$R2/d.txt"; commit "$R2" "add d"
git -C "$R2" checkout -q main
mkdir -p "$R2/.kit"; : > "$R2/.kit/mock.conf"   # untracked: only the main checkout has it
WT3="$WORK/elsewhere/t3"
git -C "$R2" worktree add -q -b task/t3 "$WT3" ship/delta
wt30=$(snap "$WT3")
KIT_ADAPTER="$WEB_A" at "$WT3" "$KM" log delta 1 1
code "log delta from a worktree outside the repo, marker only in the main checkout: exit 0" 0
eq "the row is in the main checkout" "$(row_of "$R2/.agent/metrics.csv")" "delta,ship/delta,1,1,2,0,unknown,0,1,1"
eq "nothing was written in that worktree" "$(snap "$WT3")" "$wt30"

finish
