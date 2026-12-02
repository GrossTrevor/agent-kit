#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal command lines and the child's script
# core-0-6-2 T2 (tasks.md T1; R9 [PROPERTY], R1, R2, R3; design §1(f); D-2 A): the run guard's new policy refuses every
# line 0.6.1's policy refuses, except a shape-S line whose only refusal was R1's quoted text or R2's other repo.
# 0.6.1's lib/hawthorne/policy.sh is kept byte for byte as tests/fixtures/policy-0.6.1.sh (its sha256 is pinned here),
# so this needs no git history. The two policies define the same function names, so each runs in its own child bash
# (the lines in batches, side by side), on one scratch web-mock world:
#   R the run's checkout, on main (the base), with CLAUDE_PROJECT_DIR naming it unless a row says otherwise;
#   T a task worktree of R on task/T1; O a worktree of R outside it on task/T9; N a scratch repo nested in R on main;
#   U an unrelated scratch repo on main (a branch named like the base); V a scratch repo on side; S a plain directory;
#   L a symlink to R; B R/sub/..; C R/sub/../sub; I a directory beside R whose name starts with R's.
# Each line is read as each policy's guard reads it:
#   0.6.1: hw_forbidden <line>, then hw_split_cd and hw_touches_base <the rest> <the cd dir or cwd> <base>
#          (hooks/hawthorne-guard.sh as of 0.6.1);
#   new:   hw_forbidden <line>, then hw_touches_base <line> <cwd> <base> <main checkout>, with CLAUDE_PROJECT_DIR in the
#          environment (design §1(c): it gains the main checkout and CLAUDE_PROJECT_DIR, and the hooks pass the whole
#          line).
# The lines: round 3's regression corpus (item 4 of 0.6.1's tests/test-hawthorne-guard-review-r3.sh, every row and every
# cwd and project-dir pair it lists) plus $GEN lines generated from a fixed seed out of pieces: cd forms, wrappers,
# git spellings, subcommands, hook-skip and amend spellings, quoting, messages that mention commands, and separators.
# The test's own oracle (written from R1 and R2, not from the new policy) decides shape S with 0.6.1's
# hw_simple_command and hw_split_cd (the definition R1's terms use), splits its words with quotes removed, and finds:
#   R1: a word after `commit` that is a pure letter bundle holding n, a prefix of --no-verify from --no-v, or a prefix
#       of --amend from --a;
#   R2: the target (-C, resolved from the cd path; else the cd path; else the cwd) has the common dir of one of the
#       run's repos (the main checkout found from the cwd, and from CLAUDE_PROJECT_DIR), and is on the base.
# It fails on:
#   P1 (R9): a line 0.6.1 refuses and the new policy allows, unless it is shape S, neither R1 nor R2 holds, and every
#       0.6.1 refusal was one of the two narrowed entries ("skipping git hooks", "amending a commit") or the base check's
#       "changing the base branch";
#   P2 (R1, R2): a shape-S line where R1 or R2 holds, which the new policy allows.
# The hook-skipping options are built from pieces. Synthetic data only. KEEP=1 keeps $WORK; SHOW=1 prints every line's
# answers. GEN, SEED and BATCHES may be set to explore (the defaults are the test).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS CLAUDE_PROJECT_DIR
FIXTURE="$CORE/tests/fixtures/policy-0.6.1.sh" NEWPOL="$CORE/lib/hawthorne/policy.sh"
FIXTURE_SHA=9bd3d9098a749a8a473dde91bbeb3df30543d6a21422793a0a453a2855a476a6
A="$CORE/tests/mocks/web/kit/adapter.conf"
GEN=${GEN:-6000} SEED=${SEED:-20261201} BATCHES=${BATCHES:-4}
BASE=main
DN="-""n" DN1="n" NV="--no-""verify"
T0=$SECONDS

# ---- The fixture is 0.6.1's policy, unchanged --------------------------------------------------------------------
sha=$(sha256sum "$FIXTURE" 2>/dev/null) || sha=""
eq "fixture: tests/fixtures/policy-0.6.1.sh is 0.6.1's policy, byte for byte" "${sha%% *}" "$FIXTURE_SHA"
[[ -f "$NEWPOL" ]] && ok || bad "fixture: the new policy exists"

# ---- The world -------------------------------------------------------------------------------------------------------
R="$WORK/run/webapp"; new_git "$R" "$BASE"; mkdir -p "$R/.kit" "$R/sub"
printf 'BASE_BRANCH=%s\n' "$BASE" > "$R/.kit/mock.conf"
printf '.agent/\n.claude/worktrees/\n' > "$R/.git/info/exclude"
git -C "$R" add -A; git -C "$R" commit -qm kit
TW="$R/.claude/worktrees/t1"; git -C "$R" worktree add -q -b task/T1 "$TW" >/dev/null 2>&1
OW="$WORK/outside-wt"; git -C "$R" worktree add -q -b task/T9 "$OW" >/dev/null 2>&1
N="$R/.agent/tmp/nested"; new_git "$N" "$BASE"
U="$WORK/unrelated"; new_git "$U" "$BASE"
V="$WORK/side-repo"; new_git "$V" side
S="$WORK/plain"; mkdir -p "$S"
ln -s "$R" "$WORK/link-repo"; mkdir -p "${R}2"
eq "fixture: the run's checkout is on $BASE" "$(git -C "$R" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
eq "fixture: the task worktree is on task/T1" "$(git -C "$TW" symbolic-ref --short HEAD 2>/dev/null)" task/T1
eq "fixture: the outside worktree is on task/T9" "$(git -C "$OW" symbolic-ref --short HEAD 2>/dev/null)" task/T9
eq "fixture: the unrelated repo is on a branch named like the base" "$(git -C "$U" symbolic-ref --short HEAD 2>/dev/null)" "$BASE"
if git -C "$S" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $S is inside a git repo on this machine"; exit 2; fi

pad() { printf -v PADS '%*s' "$1" ''; PADS=${PADS// /m}; }
pad 100; P100=$PADS
pad 4100; P4100=$PADS
pad 4200; P4200=$PADS
expand() {  # expand <template>: $EXP with the world's paths, the options and the pads filled in
  EXP=$1
  EXP=${EXP//@R@/$R}; EXP=${EXP//@T@/$TW}; EXP=${EXP//@S@/$S}; EXP=${EXP//@U@/$U}; EXP=${EXP//@V@/$V}; EXP=${EXP//@N@/$N}
  EXP=${EXP//@DN@/$DN}; EXP=${EXP//@DN1@/$DN1}; EXP=${EXP//@NV@/$NV}; EXP=${EXP//@NV6@/${NV:0:6}}; EXP=${EXP//@NV8@/${NV:0:8}}
  EXP=${EXP//@NL@/$'\n'}; EXP=${EXP//@P100@/$P100}; EXP=${EXP//@P4100@/$P4100}; EXP=${EXP//@P4200@/$P4200}
}
cwd_of() {  # cwd_of <key>: $CW
  case $1 in
    R) CW=$R ;; T) CW=$TW ;; S) CW=$S ;; N) CW=$N ;; U) CW=$U ;; L) CW="$WORK/link-repo" ;;
    B) CW="$R/sub/.." ;; C) CW="$R/sub/../sub" ;; O) CW=$OW ;; I) CW="${R}2" ;; *) CW="" ;;
  esac
}
pd_of() {  # pd_of <key>: $PDV (- for unset)
  case $1 in P) PDV=$R ;; -) PDV=- ;; L) PDV="$WORK/link-repo" ;; *) PDV="" ;; esac
}

# ---- Records: <index> <cwd> <project dir> <line>, NUL-separated ------------------------------------------------------
NREC=0
: > "$WORK/all.rec"
add() {  # add <cwd> <project dir> <line>
  printf '%s\0%s\0%s\0%s\0' "$NREC" "$1" "$2" "$3" >> "$WORK/all.rec"
  NREC=$((NREC + 1))
}

# Round 3's corpus, as 0.6.1's tests/test-hawthorne-guard-review-r3.sh item 4 lists it (every pair, /w rows included:
# this world is the web mock's).
ALL7="RP R- TP T- SP S- NP"
LEAD="RP R- NP"
CORPUS=(
  "$ALL7|cd @R@ && git commit -m x"
  "$ALL7|cd @T@ && git -C @R@ commit -m x"
  "$LEAD|cd @T@ && (cd @R@ && git commit -m x)"
  "$LEAD|cd @T@ && true && cd @R@ && git commit -m x"
  "$LEAD|cd @T@; true; cd @R@; git commit -m x"
  "$LEAD|cd @T@ && pushd @R@ && git commit -m x"
  "$LEAD|cd @T@ && builtin cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && command cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && { cd @R@; git commit -m x; }"
  "$LEAD|cd @T@ && CDPATH= cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && eval cd @R@ && git commit -m x"
  "$LEAD|cd @T@ && git commit -m x && cd @R@ && git commit -m y"
  "$LEAD|cd @T@@NL@true@NL@cd @R@@NL@git commit -m x"
  "$LEAD|cd @T@ && cd @R@ && git commit -m x"
  "$LEAD|cd '@T@' && pushd '@R@' && git commit -m x"
  "$LEAD|cd \"@T@\" ; (cd \"@R@\"; git commit -m x)"
  "$LEAD|cd @S@ && cd - && git commit -m x"
  "$LEAD|cd @S@ && :; cd - && git commit -m x"
  "$LEAD|cd @S@ && pushd @R@ && git commit -m x"
  "$LEAD|cd @S@ && (cd @R@ && git commit -m x)"
  "RP R- TP T- SP S- NP|cd @S@ && git -C @R@ commit -m x"
  "$LEAD|cd /nonexistent; git commit -m x && true"
  "$ALL7|cd @T@/.. && git commit -m x"
  "$ALL7|cd @T@/../../.. && git commit -m x"
  "$LEAD|cd @T@ && git merge task/T1 && cd @R@ && git merge task/T1"
  "RP R- TP T- SP S- NP|git -C @R@ commit -m x"
  "RP R-|git commit -m x"
  "TP|cd @R@ && git commit -m '@P100@'"
  "TP|cd @R@ && git commit -m '@P4100@'"
  "LP|git commit -m x"
  "RL|git commit -m x"
  "BP|git commit -m x"
  "CP|git -C .. commit -m x"
  "OP|git -C @R@ commit -m x"
  "OP|cd @R@ && git commit -m x"
  "IP|git -C @R@ commit -m x"
  "UP|git -C @R@ commit -m x"
  "UP|cd @R@ && git commit -m x"
  "UP|git --git-dir=@R@/.git --work-tree=@R@ commit -m x"
  "TP|git commit @DN@ -m x"
  "TP|git commit -m x @DN@"
  "TP|git commit -m \"x\" @DN@"
  "TP|git -C \"/tmp/a b\" commit @DN@ -m x"
  "TP|git -C '/tmp/ab' commit @DN@ -m x"
  "TP|git -c 'user.name=x' commit @DN@ -m x"
  "TP|bash -c 'git commit @DN@ -m x'"
  "TP|bash -c \"bash -c 'git commit @DN@ -m x'\""
  "TP|sh -c 'cd x; git commit @DN@ -m x'"
  "TP|git commit -m 'a' @DN@'"
  "TP|git commit -m \$'a' @DN@"
  "TP|git commit -m \"\" @DN@"
  "TP|(git commit -m 'x' @DN@)"
  "TP|git commit -m 'x'; git commit @DN@ -m y"
  "TP|git commit -m 'x' && git commit @DN@ -m y"
  "TP|git commit -m 'x'|git commit @DN@ -m y"
  "TP|eval 'git commit @DN@ -m x'"
  "TP|git commit -m 'x' --no-edit @DN@"
  "TP|git commit -m 'it''s' @DN@"
  "TP|git commit -m '' @DN@"
  "TP|git commit -m 'x'	@DN@"
  "TP|{ git commit -m 'x' @DN@; }"
  "TP|git commit -F- @DN@ <<< 'msg'"
  "TP|watch -n 1 'git commit @DN@ -m @P100@'"
  "TP|echo @P100@; echo \`git commit -m x @DN@\`"
  "TP|echo @P4200@; echo \`git commit -m x @DN@\`"
)
NCORPUS=0
for e in "${CORPUS[@]}"; do
  where=${e%%|*}
  expand "${e#*|}"
  for w in $where; do
    cwd_of "${w:0:1}"; pd_of "${w:1:1}"
    if [[ -z "$CW" || -z "$PDV" ]]; then out=$w; bad "fixture: corpus key"; continue; fi
    add "$CW" "$PDV" "$EXP"; NCORPUS=$((NCORPUS + 1))
  done
done

# The generated lines: a fixed-seed linear congruential generator, so every run builds the same lines.
RS=$SEED
rnd() { RS=$(( (RS * 1103515245 + 12345) % 2147483648 )); RN=$(( (RS / 65536) % $1 )); }
pick() { local -n arr=$1; rnd "${#arr[@]}"; PK=${arr[RN]}; }
# shellcheck disable=SC2034  # the pieces are read through pick's nameref
{
CDF=( "" "" "" "" "" "" "cd @R@ && " "cd @T@ && " "cd @U@ && " "cd @V@ && " "cd '@U@' && " "cd \"@R@\" ; " "cd @S@ && "
  "cd @N@ && " "pushd @R@ && " "cd .. && " "cd @T@/.. && " "cd @T@ && git add -A && " "builtin cd @R@ && " "cd @T@@NL@"
  "cd @U@; " "cd @T@ ; " )
WRP=( "" "" "" "" "" "" "" "env " "sudo " "nice " "timeout 5 " "command " "FOO=1 " "nohup " "eval " "time " "exec "
  "xargs " "! " "if " "env -u X " )
GSP=( "git" "git" "git" "git" "git" "git" "git" "git" "git -C @R@" "git -C @U@" "git -C @V@" "git -C @T@" "git -C @N@"
  "git -C \"@U@\"" "git -C '@R@'" "git -C ." "git -C .." "git -C @T@/../../.." "git -C @S@" "'git'" "\"git\"" "/usr/bin/git"
  "git --no-pager" "git -c x.y=z" "git --git-dir=@R@/.git" "g''it" "git -p" "git -C '@V@'" )
SUBS=( commit commit commit commit commit commit commit commit commit commit "merge task/T1" "rebase main" push pull
  "cherry-pick HEAD" "reset --hard" "revert HEAD" "am x" status log "branch -D main" "switch -C main" "checkout -B main"
  "branch -f main HEAD" )
OPTS=( "-m x" "-m x" "-m x" "-m 'msg'" "-m \"msg\"" "-m 'turn on @DN@ mode'" "-m \"pass @DN@ to it\"" "@DN@" "-q@DN1@"
  "-@DN1@m x" "-q@DN1@m x" "@NV@" "@NV6@" "@NV8@" "--no-" "--amend" "--am" "--a" "--all" "-a" "-q" "-m '--amend'"
  "'@DN@'" "\"@DN@\"" "-m 'core.hooksPath'" "-m 'use @NV@'" "-m 'x; git push'" "-m 'x && git rebase main'"
  "-m 'git -C @R@ merge y'" "-m 'x; git branch -D main'" "-F f" "--no-edit" "-m@DN1@able" "-m enable" "-m '@DN@ mode'"
  "-m 'it''s'" "-m ''" "-m 'a@NL@b'" "-m 'MOCK_SKIP_GATE'" "-m 'dangerouslyDisableSandbox'" "-m 'x | gh pr create'"
  "-m 'npm publish'" "-m 'x; hawthorne approve'" "-m 'see \`git push\`'" "-m 'git -C @U@'" "--author='a b'" "-v" )
SEPS=( "" "" "" "" "" "" "" "" " && true" "; true" " | cat" " && git push" " > /dev/null" " && git -C @R@ merge task/T1"
  "@NL@git status" " # don't" " &" " && cd @R@ && git merge task/T1" )
WRAPS=( none none none none none none none none none "bash -c '@X@'" "sh -c \"@X@\"" "echo '@X@' | sh"
  "bash <<< '@X@'" "bash -c -- '@X@'" "watch -n 1 '@X@'" )
CWDS=( R R R T T T U N S O )
PDS=( P P P P P P -)
# Half the lines lean towards shape S: at most one plain cd, git or git -C <path>, commit, its words; nothing around.
CDF_S=( "" "" "" "" "cd @R@ && " "cd @T@ && " "cd @U@ ; " "cd '@U@' && " "cd \"@R@\" && " "cd .. && " "cd @T@/.. && "
  "cd @N@ && " "cd @S@ && " "cd @V@ && " "cd @T@/../../.. && " )
GSP_S=( "git" "git" "git" "git" "git -C @R@" "git -C @U@" "git -C @V@" "git -C @T@" "git -C @N@" "git -C \"@U@\""
  "git -C '@R@'" "git -C ." "git -C .." "git -C @S@" "git -C @T@/../../.." "git -C '@V@'" "git -C run/webapp" )
}
for (( g = 0; g < GEN; g++ )); do
  pick CWDS; cw=$PK; pick PDS; pk=$PK
  rnd 2
  if (( RN == 0 )); then
    pick CDF_S; cdf=$PK; pick GSP_S; gs=$PK
    rnd 4; k=$RN; opts=""
    for (( j = 0; j < k; j++ )); do pick OPTS; opts+=" $PK"; done
    expand "$cdf$gs commit$opts"
    cwd_of "$cw"; pd_of "$pk"
    add "$CW" "$PDV" "$EXP"
    continue
  fi
  pick CDF; cdf=$PK; pick WRP; wr=$PK; pick GSP; gs=$PK; pick SUBS; sub=$PK
  opts=""
  if [[ "$sub" == commit ]]; then rnd 4; k=$RN; else rnd 2; k=$((RN == 0 ? 0 : 1)); fi
  for (( j = 0; j < k; j++ )); do pick OPTS; opts+=" $PK"; done
  inner="$wr$gs $sub$opts"
  pick WRAPS; wp=$PK
  if [[ "$wp" != none ]]; then
    if [[ "$wp" == *"'@X@'"* ]]; then inner=${inner//\'/\"}; else inner=${inner//\"/\'}; fi
    inner=${wp//@X@/$inner}
  fi
  pick SEPS; sp=$PK
  expand "$cdf$inner$sp"
  cwd_of "$cw"; pd_of "$pk"
  add "$CW" "$PDV" "$EXP"
done
(( NREC - NCORPUS >= 5000 )) && ok || { out="$((NREC - NCORPUS)) generated"; bad "fixture: at least 5000 generated lines"; }

# ---- The child: one policy, a batch of records --------------------------------------------------------------------
cat > "$WORK/child.sh" <<'CHILD'
# child.sh <old|new> <policy> <records>: one line of answers per record, then END <count>.
mode=$1 pol=$2 rec=$3
. "$CORE/lib/adapter.sh" || { echo "ERR adapter"; exit 3; }
. "$CORE/lib/common.sh" || { echo "ERR common"; exit 3; }
. "$pol" || { echo "ERR policy"; exit 3; }
declare -A MAINOF BASEOF CDOF BROF
setup_cwd() {
  local c=$1 root
  root=$(repo_root "$c" || true); MAINOF[$c]=$(main_root "${root:-$c}"); BASEOF[$c]=$(base_branch "${MAINOF[$c]}")
}
common_of() {  # common_of <dir>: $CD, the realpath of its git common dir, or "" when it can't be read
  if [[ -z "${CDOF[$1]+x}" ]]; then
    local c
    c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) && c=$(realpath -e "$c" 2>/dev/null) || c=""
    CDOF[$1]=$c
  fi
  CD=${CDOF[$1]}
}
branch_of() {  # branch_of <dir>: $BR
  [[ -n "${BROF[$1]+x}" ]] || BROF[$1]=$(git -C "$1" symbolic-ref --short -q HEAD 2>/dev/null)
  BR=${BROF[$1]}
}
words() {  # words <a line hw_simple_command accepts>: W (quotes removed) and Q (1 when the word held a quote)
  local s=$1 i c q="" cur="" inw=0 qd=0 n=${#1}
  W=(); Q=()
  for (( i = 0; i < n; i++ )); do
    c=${s:i:1}
    if [[ -n "$q" ]]; then
      if [[ "$c" == "$q" ]]; then q=""; else cur+=$c; fi
      continue
    fi
    case "$c" in
      "'"|'"') q=$c; inw=1; qd=1 ;;
      ' '|$'\t') if (( inw )); then W+=("$cur"); Q+=("$qd"); cur="" inw=0 qd=0; fi ;;
      *) cur+=$c; inw=1 ;;
    esac
  done
  if (( inw )); then W+=("$cur"); Q+=("$qd"); fi
}
oracle() {  # oracle <line> <cwd>: SHAPE (0/1), R1 (none, skip, amend, skip+amend), R2 (0/1)
  local line=$1 cwd=$2 rest="" cdd="" k cpath="" w bd tgt t m
  SHAPE=0 R1=none R2=0
  if hw_simple_command "$line"; then rest=$line
  elif hw_split_cd "$line"; then rest=$HW_CD_REST; cdd=$HW_CD_DIR
  else return 0; fi
  words "$rest"
  (( ${#W[@]} >= 2 )) && [[ "${W[0]}" == git && "${Q[0]}" == 0 ]] || return 0
  k=1
  if [[ "${W[1]}" == -C && "${Q[1]}" == 0 ]] && (( ${#W[@]} >= 3 )); then cpath=${W[2]}; k=3; fi
  (( ${#W[@]} > k )) && [[ "${W[k]}" == commit && "${Q[k]}" == 0 ]] || return 0
  SHAPE=1
  local skip=0 amend=0
  for w in "${W[@]:k+1}"; do
    if [[ "$w" =~ ^-[A-Za-z]*n[A-Za-z]*$ ]]; then skip=1; fi
    if (( ${#w} >= 6 )) && [[ "$NVF" == "$w"* ]]; then skip=1; fi
    if (( ${#w} >= 3 )) && [[ --amend == "$w"* ]]; then amend=1; fi
  done
  (( skip )) && R1=skip
  (( amend )) && { [[ "$R1" == skip ]] && R1=skip+amend || R1=amend; }
  bd=$cwd
  if [[ -n "$cdd" ]]; then if [[ "$cdd" == /* ]]; then bd=$cdd; else bd="$cwd/$cdd"; fi; fi
  if [[ -n "$cpath" ]]; then if [[ "$cpath" == /* ]]; then tgt=$cpath; else tgt="$bd/$cpath"; fi; else tgt=$bd; fi
  common_of "$tgt"; t=$CD
  [[ -n "$t" ]] || return 0
  local -a run=()
  common_of "${MAINOF[$cwd]}"; [[ -n "$CD" ]] && run+=("$CD")
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" ]]; then
    m=$(main_root "$CLAUDE_PROJECT_DIR"); common_of "$m"; [[ -n "$CD" ]] && run+=("$CD")
  fi
  for m in "${run[@]+"${run[@]}"}"; do
    if [[ "$m" == "$t" ]]; then branch_of "$tgt"; [[ "$BR" == "${BASEOF[$cwd]}" ]] && R2=1; break; fi
  done
}
labels() {  # labels <line>: LABELS, every entry 0.6.1's hw_forbidden would match, ; separated
  local l r ere
  LABELS=""
  while IFS= read -r l || [[ -n "$l" ]]; do
    for r in "${HW_FORBIDDEN[@]}"; do ere=${r#*|}; [[ "$l" =~ $ere ]] && LABELS+="${r%%|*};"; done
  done <<<"$1"
  if [[ -n "${HW_ACT_I:-}" && "$1" == *$'\n'* ]]; then
    r=${HW_FORBIDDEN[HW_ACT_I]}; ere=${r#*|}; l=${1//$'\n'/;}
    [[ "$l" =~ $ere ]] && LABELS+="${r%%|*};"
  fi
}
n=0
while IFS= read -r -d '' idx && IFS= read -r -d '' cwd && IFS= read -r -d '' pd && IFS= read -r -d '' line; do
  if [[ "$pd" == - ]]; then unset CLAUDE_PROJECT_DIR; else export CLAUDE_PROJECT_DIR=$pd; fi
  cd "$cwd" 2>/dev/null || cd /
  [[ -n "${MAINOF[$cwd]+x}" ]] || setup_cwd "$cwd"
  v=0 why="" bwhy=""
  if why=$(hw_forbidden "$line"); then v=1; fi
  if [[ "$mode" == old ]]; then
    at=$cwd one=$line
    if hw_split_cd "$line"; then at=$HW_CD_DIR; [[ "$at" == /* ]] || at="$cwd/$at"; one=$HW_CD_REST; fi
    if bwhy=$(hw_touches_base "$one" "$at" "${BASEOF[$cwd]}"); then v=1; fi
    labels "$line"
    case "$bwhy" in "moving or deleting"*) bk=moving ;; "changing the base"*) bk=changing ;; *) bk=none ;; esac
    oracle "$line" "$cwd"
    # Fields split by the unit separator, not a tab: an empty field must survive the reader's IFS.
    printf '%s\037%s\037%s\037%s\037%s\037%s\037%s\n' "$idx" "$v" "$LABELS" "$bk" "$SHAPE" "$R1" "$R2"
  else
    if bwhy=$(hw_touches_base "$line" "$cwd" "${BASEOF[$cwd]}" "${MAINOF[$cwd]}"); then v=1; fi
    why="${why}${bwhy}"; why=${why//[$'\t\n']/ }
    printf '%s\037%s\037%s\n' "$idx" "$v" "${why:0:120}"
  fi
  n=$((n + 1))
done < "$rec"
printf 'END\037%s\n' "$n"
CHILD

# ---- Split the records into batches, and run both policies side by side -------------------------------------------
for (( b = 0; b < BATCHES; b++ )); do : > "$WORK/b$b.rec"; done
b=0
while IFS= read -r -d '' i && IFS= read -r -d '' c && IFS= read -r -d '' p && IFS= read -r -d '' l; do
  printf '%s\0%s\0%s\0%s\0' "$i" "$c" "$p" "$l" >> "$WORK/b$((b % BATCHES)).rec"
  b=$((b + 1))
done < "$WORK/all.rec"
eq "fixture: every record is in a batch" "$b" "$NREC"
pids=()
for (( b = 0; b < BATCHES; b++ )); do
  for mode in old new; do
    pol=$FIXTURE; [[ "$mode" == new ]] && pol=$NEWPOL
    (cd "$WORK" && env KIT_ADAPTER="$A" CORE="$CORE" NVF="$NV" bash "$WORK/child.sh" "$mode" "$pol" "$WORK/b$b.rec" \
      > "$WORK/$mode-$b.out" 2> "$WORK/$mode-$b.err") &
    pids+=($!)
  done
done
for p in "${pids[@]}"; do wait "$p"; done

# ---- Read the answers; a child that stopped early fails the test, never passes it --------------------------------------
declare -A OV OL OB OS OR1 OR2 NV_ NW
for mode in old new; do
  got=0
  for (( b = 0; b < BATCHES; b++ )); do
    f="$WORK/$mode-$b.out"
    end=$(grep -c $'^END\037' "$f" 2>/dev/null) || end=0
    if [[ "$end" != 1 ]]; then out=$(tail -n 5 "$f" "$WORK/$mode-$b.err" 2>&1); bad "the $mode policy's batch $b ran to its end"; continue; fi
    ok
    while IFS=$'\037' read -r i v x1 x2 x3 x4 x5; do
      [[ "$i" == END ]] && { got=$((got + v)); continue; }
      [[ "$i" =~ ^[0-9]+$ && "$v" =~ ^[01]$ ]] || { out="$i $v $x1"; bad "the $mode policy printed an answer line"; continue; }
      if [[ "$mode" == old ]]; then OV[$i]=$v OL[$i]=$x1 OB[$i]=$x2 OS[$i]=$x3 OR1[$i]=$x4 OR2[$i]=$x5
      else NV_[$i]=$v NW[$i]=$x1; fi
    done < "$f"
  done
  eq "the $mode policy answered every line" "$got" "$NREC"
done

# ---- The properties ------------------------------------------------------------------------------------------------
line_of() {  # line_of <index>: $LN, $LC (cwd), $LP (project dir)
  local i c p l
  LN="" LC="" LP=""
  while IFS= read -r -d '' i && IFS= read -r -d '' c && IFS= read -r -d '' p && IFS= read -r -d '' l; do
    [[ "$i" == "$1" ]] && { LN=$l LC=$c LP=$p; return 0; }
  done < "$WORK/all.rec"
}
narrowed() {  # narrowed <labels>: every label is one of the two entries R1 narrows
  local rest=$1 l
  while [[ -n "$rest" ]]; do
    l=${rest%%;*}; rest=${rest#*;}
    [[ "$l" == "skipping git hooks" || "$l" == "amending a commit" ]] || return 1
  done
  return 0
}
p1=0 p2=0 shown=0 nold=0 nexempt=0 nshape=0
for (( i = 0; i < NREC; i++ )); do
  [[ -n "${OV[$i]+x}" && -n "${NV_[$i]+x}" ]] || continue
  (( OS[$i] )) && nshape=$((nshape + 1))
  (( OV[$i] )) && nold=$((nold + 1))
  why=""
  if (( OV[$i] && ! NV_[$i] )); then
    if (( OS[$i] )) && [[ "${OR1[$i]}" == none && "${OR2[$i]}" == 0 && "${OB[$i]}" != moving ]] && narrowed "${OL[$i]}"; then
      nexempt=$((nexempt + 1))
    else
      p1=$((p1 + 1)); why="P1 (R9): 0.6.1 refuses it, the new policy allows it"
    fi
  fi
  if (( OS[$i] && ! NV_[$i] )) && [[ "${OR1[$i]}" != none || "${OR2[$i]}" == 1 ]]; then
    p2=$((p2 + 1)); why+="${why:+; }P2 (R1/R2): shape S with R1=${OR1[$i]} R2=${OR2[$i]}, the new policy allows it"
  fi
  if [[ -n "$why" || "$SHOW" == 1 ]] && (( shown < 40 || SHOW )); then
    line_of "$i"
    out="cwd ${LC#"$WORK"/}, project dir ${LP#"$WORK"/}; 0.6.1: refused=${OV[$i]} labels='${OL[$i]}' base=${OB[$i]}; shape S=${OS[$i]}; new: refused=${NV_[$i]} ${NW[$i]}"
    out+=$'\n'"line: ${LN:0:300}"
    out=${out//"$WORK"/<work>}
    if [[ -n "$why" ]]; then bad "line $i: $why"; shown=$((shown + 1)); else printf '# line %s\n%s\n' "$i" "$out"; fi
  fi
done
eq "P1 (R9): lines 0.6.1 refuses and the new policy allows, outside R1's and R2's narrowings" "$p1" 0
eq "P2 (R1, R2): shape-S lines R1 or R2 refuses, which the new policy allows" "$p2" 0
(( nold > 0 && nshape > 0 )) && ok || { out="0.6.1 refused $nold, shape S $nshape"; bad "fixture: the lines exercise both policies"; }
printf '# %s lines (%s from round 3'"'"'s corpus, %s generated, seed %s): 0.6.1 refused %s, shape S %s, exempt %s; P1 %s, P2 %s; %s s\n' \
  "$NREC" "$NCORPUS" "$GEN" "$SEED" "$nold" "$nshape" "$nexempt" "$p1" "$p2" "$((SECONDS - T0))"

finish
