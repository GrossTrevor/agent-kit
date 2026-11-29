#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters and the wrapper's own code
# core-hawthorne-fold T6 (R2, R4-R10, R19, R20; D-2 A): `hawthorne task <slug> <id> start` records each repo's start,
# and `hawthorne fold <slug> [--repo <r>]` folds the night's own linear, unshared fixup! commits on the ship branch in
# place, proves the tree identical, records each outcome in the run JSON, and otherwise leaves the branch exactly where
# it was. On scratch copies of both mocks with RUN_FOLD_FIXUPS=on appended (the off case uses the web mock as
# committed), each with a scratch run made as tests/test-hawthorne-decide-floor.sh makes one (preflight, then init).
# The ship branch is made with `git switch -c` before `hawthorne task <slug> T1 start`, as the skill's step 1 does; the
# commits are made on it in the main checkout, and $CORE/bin/hawthorne fold is called directly. Each case runs on its
# own copy of a template made once, so a case's leftovers never reach the next.
# - "Nothing changed": the ship branch's sha and tree, HEAD (branch and sha), the branch's reflog, every ref
#   (`git for-each-ref`) and `git status` are the same before and after.
# - A git wrapper first on PATH ($WORK/bin/git) records every call the fold makes (argv, PWD, GIT_SEQUENCE_EDITOR and
#   GIT_EDITOR), then runs the real git by its absolute path. Its fault modes are switched by an env var on the fold's
#   call only: GITWRAP_ADD_AFTER commits a change after a rebase succeeds; GITWRAP_FAIL_RESET makes `reset --hard` fail.
# The cases:
# - R5: the start ({branch, sha, at}) at T1's start; a second task's start, a second start of T1 and a resumed run (the
#   run file as `hawthorne resume` leaves it) keep it; the from branch's sha when the ship branch is missing and the
#   spec is stacked; the base's with neither (HEAD elsewhere); one start a repo in the workspace mock. The other side:
#   an earlier night's commit on the ship branch is below the start, and a fixup! of it is refused.
# - R7 and R10: a fold of two fixups (tree byte-identical, no fixup! left, two commits fewer, the commits below the
#   start untouched) and its record; the other side, a commit added after the rebase: reset, diffstat, refused.
# - Nothing to fold; each R4 refusal on its own (exit 3, the reason printed and recorded, nothing changed); R8's conflict;
#   a reset that doesn't hold (halt other, both shas in stop_detail); R6's argv and environment, and no forbidden token
#   in any git call; R2's exit-2 cases; R9 in the workspace mock; a two-line first paragraph as a target's subject.
# Synthetic data only. Scratch branches: trunk, and ship/<slug> (web) or feature/<slug> (workspace), from each mock's
# BRANCH_PREFIX. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
REAL_GIT=$(command -v git) || { echo "Bail out! no git on PATH"; exit 2; }
[[ "$REAL_GIT" == /* ]] || { echo "Bail out! git on PATH isn't a file: $REAL_GIT"; exit 2; }
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS BRANCH_PREFIX GITWRAP_LOG GITWRAP_ADD_AFTER GITWRAP_FAIL_RESET GIT_SEQUENCE_EDITOR GIT_EDITOR
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
SLUG=fold-demo
bail() { echo "Bail out! $*"; exit 2; }

# ---- Stubs: claude (preflight asks it for --help), the kits' verify commands, and the git wrapper -----------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/gitlog" "$WORK/c"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (3 repos)"' > "$WORK/bin/ws-verify"
printf '#!/usr/bin/env bash\nREAL=%q\n' "$REAL_GIT" > "$WORK/bin/git"
cat >> "$WORK/bin/git" <<'EOF'
# The test's git: records each call when GITWRAP_LOG is set, then runs the real git by its absolute path.
if [[ -n "${GITWRAP_LOG:-}" ]]; then
  f="$GITWRAP_LOG/$(date +%s%N).$$.$RANDOM"
  printf '%s\0' "$@" > "$f.argv"
  printf 'PWD=%s\nGIT_SEQUENCE_EDITOR=%s\nGIT_EDITOR=%s\n' "$PWD" "${GIT_SEQUENCE_EDITOR-(unset)}" "${GIT_EDITOR-(unset)}" > "$f.env"
fi
args=("$@") dir=$PWD sub="" i=0
while (( i < ${#args[@]} )); do
  case "${args[$i]}" in
    -C) dir=${args[$((i + 1))]:-$PWD}; i=$((i + 2)) ;;
    -c) i=$((i + 2)) ;;
    -*) i=$((i + 1)) ;;
    *) sub=${args[$i]}; break ;;
  esac
done
hasarg() { local w=$1 x; shift; for x in "$@"; do [[ "$x" == "$w" ]] && return 0; done; return 1; }
if [[ -n "${GITWRAP_FAIL_RESET:-}" && "$sub" == reset ]] && hasarg --hard "$@"; then
  echo "fatal: the test's wrapper makes this reset fail" >&2; exit 128
fi
if [[ -n "${GITWRAP_ADD_AFTER:-}" && "$sub" == rebase ]] && ! hasarg --abort "$@" && ! hasarg --continue "$@" && ! hasarg --skip "$@" && ! hasarg --quit "$@"; then
  "$REAL" "$@" || exit $?
  printf 'a change the fold must not keep\n' >> "$dir/sneaky.txt"
  "$REAL" -C "$dir" add sneaky.txt && "$REAL" -C "$dir" commit -q -m "add a sneaky change"
  exit $?
fi
exec "$REAL" "$@"
EOF
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" "$WORK/bin/git"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
gw=$(command -v git); [[ "$gw" -ef "$WORK/bin/git" ]] || bail "the wrapper isn't first on PATH ($gw)"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
KW_ON=$(mkkit web-on web RUN_FOLD_FIXUPS=on)
KW_OFF="$CORE/tests/mocks/web/kit/adapter.conf"
KS_ON=$(mkkit ws-on workspace RUN_FOLD_FIXUPS=on)
KS_OFF="$CORE/tests/mocks/workspace/kit/adapter.conf"

NOW=1893456000
FROM=""  # where hawthorne runs; empty means $P
hw() {  # hw <args...>: hawthorne from $P (or $FROM) with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "${FROM:-$P}" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "${FROM:-$P}" "$out" "$rc"; fi
  return 0
}
FOLD_ENV=() GLOG=""
fold() {  # fold <case> <args...>: hawthorne fold, its git calls recorded in $WORK/gitlog/<case>; FOLD_ENV adds env vars
  local c=$1; shift
  GLOG="$WORK/gitlog/$c"; mkdir -p "$GLOG"
  NOW=$((NOW + 60))
  out=$(cd "${FROM:-$P}" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" GITWRAP_LOG="$GLOG" "${FOLD_ENV[@]}" "$HW" fold "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne fold %s  (in %s, %s)\n%s\nexit %s\n' "$*" "${FROM:-$P}" "${FOLD_ENV[*]}" "$out" "$rc"; fi
  FOLD_ENV=()
  return 0
}
approve() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
spec_files() {  # spec_files <specs dir>: requirements and a two-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: the first part\n- `verify`: `true`\n### T2\n- `goal`: the second part\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n| T2 | S | - | - | the second part |\n' > "$1/$SLUG/plan.md"
}
runfile() { printf '%s\n' "$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"; }
use() {  # use <template> <case> <ship> <adapter>: a fresh copy of a template; sets P, J (if it has a run), SHIP and A
  P="$WORK/c/$2"; cp -a "$1" "$P" || bail "can't copy $1"
  J=$(runfile); SHIP=$3; A=$4; FROM="" SR=""
}
g() { git -C "$P" "$@"; }  # git in $P (through the wrapper, unrecorded)
gitpath() { git -C "$1" rev-parse --path-format=absolute --git-path "$2"; }
cmt() {  # cmt <repo> <file> <line> <message paragraph...>: append a line to a file and commit it
  local r=$1 f=$2 l=$3 x; shift 3
  local -a m=(); for x in "$@"; do m+=(-m "$x"); done
  printf '%s\n' "$l" >> "$r/$f"
  if ! git -C "$r" add -- "$f" || ! git -C "$r" commit -q "${m[@]}"; then bail "can't commit in $r"; fi
}
put() {  # put <repo> <file> <content> <subject>: write a file and commit it
  printf '%s\n' "$3" > "$1/$2"
  if ! git -C "$1" add -- "$2" || ! git -C "$1" commit -q -m "$4"; then bail "can't commit in $1"; fi
}
five() {  # five <repo>: three commits, then a fixup! of the first and one of the second
  cmt "$1" a.txt alpha-1 "add alpha"; cmt "$1" b.txt beta-1 "add beta"; cmt "$1" c.txt gamma-1 "add gamma"
  cmt "$1" a.txt alpha-2 "fixup! add alpha"; cmt "$1" b.txt beta-2 "fixup! add beta"
}
conflicting() {  # conflicting <repo>: a fixup! whose change can't move past the later commit
  put "$1" f.txt one "add the f file"; put "$1" f.txt two "change the f file"; put "$1" f.txt three "fixup! add the f file"
}
snap() {  # snap <repo> <ship>: what "nothing changed" compares
  local r=$1 b=$2
  printf 'sha %s\n' "$(git -C "$r" rev-parse --verify -q "refs/heads/$b")"
  printf 'tree %s\n' "$(git -C "$r" rev-parse --verify -q "refs/heads/$b^{tree}")"
  printf 'head %s %s\n' "$(git -C "$r" symbolic-ref -q --short HEAD || echo DETACHED)" "$(git -C "$r" rev-parse --verify -q HEAD)"
  printf 'reflog\n%s\n' "$(git -C "$r" reflog show --format='%H %gs' "refs/heads/$b" 2>&1)"
  printf 'refs\n%s\n' "$(git -C "$r" for-each-ref --format='%(refname) %(objectname)')"
  printf 'status\n%s\n' "$(git -C "$r" status --porcelain=v1 --untracked-files=all)"
}
recs() { jq -c --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]]' "$J"; }
nrecs() { jq --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | length' "$J"; }
lastrec() { jq -r --arg s "$SLUG" '[.specs[] | select(.slug == $s) | (.folds // [])[]] | last | '"$1" "$J"; }
starts() { jq -c --arg s "$SLUG" '.specs[] | select(.slug == $s) | .starts' "$J"; }
fixups_left() {  # fixups_left <repo> <start> <ship>: how many fixup! subjects are in start..ship
  local l; l=$(git -C "$1" log --format=%s "$2..refs/heads/$3")
  grep -c '^fixup!' <<<"$l"
}
SNAP="" NR=0 JB="" SR=""  # SR: the repo the snapshot reads, when it isn't $P (a workspace's root isn't a repo)
before() { SNAP=$(snap "${SR:-$P}" "$SHIP"); NR=$(nrecs); JB=$(cat "$J"); }
REPO=.
refused() {  # refused <label> <reason ERE, any case>: the last fold refused in $P, recorded it, and changed nothing
  local L=$1 o=$out why
  code "$L: exit 3" 3
  eq "$L: nothing changed" "$(snap "$P" "$SHIP")" "$SNAP"
  eq "$L: one record more" "$(nrecs)" "$((NR + 1))"
  eq "$L: recorded as refused, for $REPO and $SHIP" "$(lastrec '[.outcome, .repo, .branch] | join(" ")')" "refused $REPO $SHIP"
  why=$(lastrec '.reason // ""')
  if [[ -n "$why" ]] && grep -qiE -- "$2" <<<"$why"; then ok; else out="reason: $why"$'\n'"$o"; bad "$L: the recorded reason says why (wanted /$2/)"; fi
  out=$o; [[ -z "$why" ]] || hasF "$L: the reason is printed" "$(head -n1 <<<"$why")"
  out=$o
}
unchanged2() {  # unchanged2 <label>: the last fold exited 2 and changed nothing, in the repo or the run file
  code "$1: exit 2" 2
  eq "$1: nothing changed" "$(snap "${SR:-$P}" "$SHIP")" "$SNAP"
  if [[ "$(cat "$J")" == "$JB" ]]; then ok; else out=$(diff <(printf '%s\n' "$JB") "$J"); bad "$1: the run file is byte for byte as before"; fi
}
subof() {  # subof <git argv...>: the git subcommand
  local -a a=("$@"); local i=0
  while (( i < ${#a[@]} )); do
    case "${a[$i]}" in -C|-c) i=$((i + 2)) ;; -*) i=$((i + 1)) ;; *) printf '%s' "${a[$i]}"; return 0 ;; esac
  done
}
rebase_calls() {  # rebase_calls <log dir>: the .argv files of the rebase calls that start one (not --abort and the like)
  local f t s; local -a a
  for f in "$1"/*.argv; do
    [[ -f "$f" ]] || continue
    mapfile -d '' -t a < "$f"; s=$(subof "${a[@]}"); [[ "$s" == rebase ]] || continue
    for t in "${a[@]}"; do case "$t" in --abort|--continue|--skip|--quit|--edit-todo|--show-current-patch) continue 2 ;; esac; done
    printf '%s\n' "$f"
  done
}
called() {  # called <log dir> <subcommand> <arg>: did some recorded call run that subcommand with that argument?
  local f t; local -a a
  for f in "$1"/*.argv; do
    [[ -f "$f" ]] || continue
    mapfile -d '' -t a < "$f"; [[ "$(subof "${a[@]}")" == "$2" ]] || continue
    for t in "${a[@]}"; do [[ "$t" == "$3" ]] && return 0; done
  done
  return 1
}

# =====================================================================================================================
# Templates, made once and copied for each case
# =====================================================================================================================
# The web mock: one repo on trunk with the spec approved and committed, preflight passed.
P="$WORK/tpl/web-pre" A=$KW_ON
new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
g add -A; g commit -qm kit
spec_files "$P/docs/specs"; approve
g add -A; g commit -qm "spec $SLUG"
hw preflight "$SLUG"; code "fixture (web): preflight passes" 0
WPRE=$P
WSHIP="ship/$SLUG"
P="$WORK/tpl/web-run"; cp -a "$WPRE" "$P"
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (web): init makes the run" 0
WRUN=$P
P="$WORK/tpl/web-ship"; cp -a "$WRUN" "$P"; J=$(runfile)
g switch -q -c "$WSHIP" || bail "can't make $WSHIP"
hw task "$SLUG" T1 start; code "fixture (web): T1 starts" 0
WSHIPT=$P
TRUNK_W=$(g rev-parse refs/heads/trunk)

# The workspace mock: three repos under src/, specs at a root outside any repo, preflight passed.
P="$WORK/tpl/ws-pre" A=$KS_ON
mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
for r in pkga pkgb pkgc; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
spec_files "$P/specs"; approve
hw preflight "$SLUG"; code "fixture (workspace): preflight passes" 0
SPRE=$P
SSHIP="feature/$SLUG"
P="$WORK/tpl/ws-run"; cp -a "$SPRE" "$P"
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (workspace): init makes the run" 0
SRUN=$P

# =====================================================================================================================
# R5: the start record
# =====================================================================================================================
P=$WSHIPT J=$(runfile) A=$KW_ON
st0=$(starts)
eq "R5 (web): the start is .specs[].starts[\".\"], the ship branch at T1's start" \
  "$(jq -c '.["."] | [.branch, .sha]' <<<"$st0" 2>&1)" "$(jq -cn --arg b "$WSHIP" --arg h "$TRUNK_W" '[$b, $h]')"
eq "R5 (web): one start, for the one repo" "$(jq -c 'keys' <<<"$st0" 2>&1)" '["."]'
eq "R5 (web): its time is T1's start" "$(jq -r '.["."].at' <<<"$st0" 2>&1)" \
  "$(jq -r --arg s "$SLUG" '.tasks[] | select(.slug == $s and .id == "T1") | .started' "$J")"

use "$WSHIPT" r5-again "$WSHIP" "$KW_ON"
cmt "$P" a.txt alpha-1 "add alpha"
hw task "$SLUG" T2 start; code "R5 (web): T2 starts" 0
eq "R5 (web): a second task's start keeps the start" "$(starts)" "$st0"
hw task "$SLUG" T1 start; code "R5 (web): T1 starts again" 0
eq "R5 (web): a second start of T1 keeps the start" "$(starts)" "$st0"
hw halt other --detail "the test stops the run"; code "R5 (web): the run halts" 0
# What `hawthorne resume` writes to the run file (lib/hawthorne/session.sh), then the resumed lead starts its task again.
jq '.stop_reason = null | .stop_detail = null | .finished_at = null | .segment_started = null | .safety = null | .restarts += 1
    | .log += [{at: "2030-01-01T00:00:00Z", text: "resumed"}]' "$J" > "$J.tmp" && mv "$J.tmp" "$J"
cmt "$P" b.txt beta-1 "add beta"
hw task "$SLUG" T1 start; code "R5 (web): T1 starts in the resumed run" 0
eq "R5 (web): a resumed run keeps the start" "$(starts)" "$st0"
# Nothing renders the start (Settled): neither the run's Markdown nor the morning report.
hw report; code "R5 (web): the report is written" 0
report=$out md=$(cat "${J%.json}.md" 2>&1)
for v in "run Markdown" "morning report"; do
  if [[ "$v" == "run Markdown" ]]; then out=$md; else out=$report; fi
  hasnt "R5 (web): the $v doesn't show the start's sha" "${TRUNK_W:0:7}"
  hasnt "R5 (web): the $v doesn't name starts" '(^|[^A-Za-z])starts([^A-Za-z]|$)'
done
eq "R5 (web): the report was read (it isn't empty)" "$([[ -n "$report" && -n "$md" ]] && echo yes)" yes

use "$WPRE" r5-from "$WSHIP" "$KW_ON"
g switch -q -c stack/base && cmt "$P" s.txt stacked "add the stacked work" && g switch -q trunk
STACK=$(g rev-parse refs/heads/stack/base)
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" --from "$SLUG=stack/base"; code "R5 (web, --from): init" 0
J=$(runfile)
hw task "$SLUG" T1 start; code "R5 (web, --from): T1 starts with no ship branch" 0
eq "R5 (web): no ship branch and a stacked spec: the from branch's sha" "$(starts | jq -c '.["."] | [.branch, .sha]')" \
  "$(jq -cn --arg b "$WSHIP" --arg h "$STACK" '[$b, $h]')"

use "$WRUN" r5-base "$WSHIP" "$KW_ON"
g switch -q -c elsewhere && cmt "$P" e.txt elsewhere "add some work elsewhere"
hw task "$SLUG" T1 start; code "R5 (web, base): T1 starts with no ship branch, HEAD elsewhere" 0
eq "R5 (web): no ship branch and no from: the base's sha" "$(starts | jq -c '.["."] | [.branch, .sha]')" \
  "$(jq -cn --arg b "$WSHIP" --arg h "$TRUNK_W" '[$b, $h]')"

# R5, the other side: an earlier night's commit on the ship branch is below the start.
use "$WRUN" r5-earlier "$WSHIP" "$KW_ON"
g switch -q -c "$WSHIP"; cmt "$P" e.txt earlier "add the earlier night's work"
EARLIER=$(g rev-parse HEAD)
hw task "$SLUG" T1 start; code "R5 (web, earlier night): T1 starts" 0
eq "R5 (web): a ship branch from an earlier night: its current sha is the start" "$(starts | jq -r '.["."].sha')" "$EARLIER"
cmt "$P" t.txt tonight "add tonight's work"; cmt "$P" e.txt fixed "fixup! add the earlier night's work"
before; fold r5-earlier "$SLUG"
refused "R5 (web): a fixup! of a commit below the start" "earlier night|not in|no commit|range|start|target"
eq "R5 (web): the earlier night's commit is still on the branch" "$(g merge-base --is-ancestor "$EARLIER" "refs/heads/$WSHIP" && echo yes)" yes

# =====================================================================================================================
# R7, R10 and R6: the fold, its record, and git's argv
# =====================================================================================================================
use "$WSHIPT" r7 "$WSHIP" "$KW_ON"
S0=$TRUNK_W
five "$P"
pre=$(g rev-parse "refs/heads/$WSHIP"); tree=$(g rev-parse "$pre^{tree}"); below=$(g rev-list "$S0")
n_pre=$(g rev-list --count "$S0..$pre")
NR=$(nrecs)
fold r7 "$SLUG"
code "R7 (web): two fixups fold: exit 0" 0
after=$(g rev-parse "refs/heads/$WSHIP")
eq "R7 (web): the tree is byte-identical" "$(g rev-parse "refs/heads/$WSHIP^{tree}")" "$tree"
eq "R7 (web): no fixup! subject remains in start..ship" "$(fixups_left "$P" "$S0" "$WSHIP")" 0
if [[ "$after" != "$pre" ]]; then ok; else out=$after; bad "R7 (web): the after sha differs from the before sha"; fi
eq "R7 (web): the branch has two commits fewer" "$(g rev-list --count "$S0..$after")" "$((n_pre - 2))"
eq "R7 (web): the commits below the start keep their shas" "$(g rev-list "$S0")" "$below"
eq "R7 (web): the start is still an ancestor" "$(g merge-base --is-ancestor "$S0" "$after" && echo yes)" yes
eq "R7 (web): the targets are kept, in order" "$(g log --reverse --format=%s "$S0..$after" | tr '\n' '|')" "add alpha|add beta|add gamma|"
eq "R7 (web): still on the ship branch, the tree clean" "$(g symbolic-ref -q --short HEAD) [$(g status --porcelain)]" "$WSHIP []"
eq "R10 (web): one record" "$(nrecs)" "$((NR + 1))"
eq "R10 (web): the fold's record: repo, branch, start, full before and after shas, fixups 2, outcome folded" \
  "$(lastrec '[.repo, .branch, .start, .before, .after, (.fixups | tostring), .outcome] | join(" ")')" \
  ". $WSHIP $S0 $pre $after 2 folded"
out=$(lastrec '.at // ""'); has "R10 (web): the record has a time" '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}'
# R6: git's argv and environment for the rebase
rb=$(rebase_calls "$GLOG")
eq "R6 (web): the fold ran one rebase" "$(grep -c . <<<"$rb")" 1
rbf=$(head -n1 <<<"$rb")
if [[ -f "$rbf" ]]; then
  mapfile -d '' -t av < "$rbf"
  eq "R6 (web): its argv is -C <repo> rebase -i --autosquash --no-update-refs <start>" \
    "$(printf '%s\n' "${av[@]}")" "$(printf '%s\n' -C "$P" rebase -i --autosquash --no-update-refs "$S0")"
  out=$(cat "${rbf%.argv}.env")
  has "R6 (web): GIT_SEQUENCE_EDITOR is : in its environment" '^GIT_SEQUENCE_EDITOR=:$'
  has "R6 (web): GIT_EDITOR is : in its environment" '^GIT_EDITOR=:$'
else
  out=$(ls "$GLOG"); bad "R6 (web): the rebase call was recorded"
fi

# Nothing to fold
use "$WSHIPT" nothing "$WSHIP" "$KW_ON"
cmt "$P" a.txt alpha-1 "add alpha"; cmt "$P" b.txt beta-1 "add beta"
before; fold nothing "$SLUG"
code "R4 (web): a range with no fixup!: exit 0" 0
has "R4 (web): it prints nothing to fold" '[Nn]othing to fold'
eq "R4 (web): nothing to fold changes nothing" "$(snap "$P" "$SHIP")" "$SNAP"
eq "R4 (web): nothing to fold records nothing" "$(nrecs)" "$NR"
eq "R4 (web): nothing to fold ran no rebase" "$(rebase_calls "$GLOG")" ""

# =====================================================================================================================
# R4: each refusal on its own, on a range that would otherwise fold
# =====================================================================================================================
HELD='held|holds|hold|contain|reachab|shared|another|other ref'
rcase() {  # rcase <case>: a fresh copy of the web ship template with five commits; sets S0
  use "$WSHIPT" "$1" "$WSHIP" "$KW_ON"; S0=$TRUNK_W; five "$P"
}
rcase other-branch; g switch -q -c other-work "$S0"
before; fold other-branch "$SLUG"; refused "R4 (web): HEAD on another branch" "other-work|checked out|HEAD|not on"
rcase detached; g switch -q --detach "refs/heads/$WSHIP"
before; fold detached "$SLUG"; refused "R4 (web): a detached HEAD" "detach|checked out|HEAD|not on"
rcase modified; printf 'edited\n' >> "$P/a.txt"
before; fold modified "$SLUG"; refused "R4 (web): a modified file" "a\.txt|clean|dirty|modified|uncommitted|change"
rcase untracked; printf 'stray\n' > "$P/stray.txt"
before; fold untracked "$SLUG"; refused "R4 (web): an untracked file" "stray\.txt|clean|dirty|untracked"

rcase merging
g switch -q -c side "$S0" && put "$P" a.txt sideways "add alpha sideways" && g switch -q "$WSHIP"
g merge -q side >/dev/null 2>&1; g checkout -q --ours -- a.txt; g add a.txt
if [[ -e "$(gitpath "$P" MERGE_HEAD)" && -z "$(g status --porcelain)" ]]; then ok; else out=$(g status 2>&1); bad "fixture (web): a conflicted merge in progress, resolved to a clean tree"; fi
before; fold merging "$SLUG"; refused "R4 (web): a merge in progress" "merg|in progress"

rcase picking
g switch -q -c pick "$S0" && put "$P" a.txt picked "add alpha picked" && g switch -q "$WSHIP"
g cherry-pick pick >/dev/null 2>&1; g checkout -q --ours -- a.txt; g add a.txt
if [[ -e "$(gitpath "$P" CHERRY_PICK_HEAD)" && -z "$(g status --porcelain)" ]]; then ok; else out=$(g status 2>&1); bad "fixture (web): a conflicted cherry-pick in progress, resolved to a clean tree"; fi
before; fold picking "$SLUG"; refused "R4 (web): a cherry-pick in progress" "cherry|in progress"

rcase reverting
g revert --no-edit "refs/heads/$WSHIP~4" >/dev/null 2>&1; g checkout -q --ours -- a.txt; g add a.txt
if [[ -e "$(gitpath "$P" REVERT_HEAD)" && -z "$(g status --porcelain)" ]]; then ok; else out=$(g status 2>&1); bad "fixture (web): a conflicted revert in progress, resolved to a clean tree"; fi
before; fold reverting "$SLUG"; refused "R4 (web): a revert in progress (the plan's addition)" "revert|sequencer|in progress"

rcase bisecting; g bisect start >/dev/null 2>&1
if [[ -e "$(gitpath "$P" BISECT_LOG)" ]]; then ok; else out=$(ls "$P/.git"); bad "fixture (web): a bisect in progress"; fi
before; fold bisecting "$SLUG"; refused "R4 (web): a bisect in progress (the plan's addition)" "bisect|in progress"

rcase no-start
jq --arg s "$SLUG" '.specs |= map(if .slug == $s then .starts |= del(.["."]) else . end)' "$J" > "$J.tmp" && mv "$J.tmp" "$J"
eq "fixture (web): the start is removed from the run file" "$(starts | jq -c 'has(".")')" false
before; fold no-start "$SLUG"; refused "R4 (web): no recorded start" "start"

rcase not-ancestor
dangling=$(g commit-tree -p "$S0" -m "a commit no branch holds" "$S0^{tree}")
jq --arg s "$SLUG" --arg h "$dangling" '.specs |= map(if .slug == $s then .starts["."].sha = $h else . end)' "$J" > "$J.tmp" && mv "$J.tmp" "$J"
before; fold not-ancestor "$SLUG"; refused "R4 (web): a start that isn't an ancestor of the ship branch" "ancestor|start"

use "$WSHIPT" merge-in-range "$WSHIP" "$KW_ON"; S0=$TRUNK_W
cmt "$P" a.txt alpha-1 "add alpha"
g switch -q -c topic && cmt "$P" d.txt delta-1 "add delta" && g switch -q "$WSHIP"
g merge -q --no-ff -m "Merge topic" topic; g branch -q -D topic
cmt "$P" a.txt alpha-2 "fixup! add alpha"
eq "fixture (web): the range holds one merge" "$(g rev-list --merges --count "$S0..refs/heads/$WSHIP")" 1
before; fold merge-in-range "$SLUG"; refused "R4 (web, D-2 A): a --no-ff merge in the range" "merge"

rcase held-branch; g branch hold-branch "refs/heads/$WSHIP~3"
before; fold held-branch "$SLUG"; refused "R4 (web): the range held by another local branch" "hold-branch|$HELD"
rcase held-tag; g tag hold-tag "refs/heads/$WSHIP~1"
before; fold held-tag "$SLUG"; refused "R4 (web): the range held by a tag" "hold-tag|$HELD"
rcase held-remote; g update-ref refs/remotes/origin/x "refs/heads/$WSHIP"
before; fold held-remote "$SLUG"; refused "R4 (web): the range held by refs/remotes/origin/x" "origin/x|remote|$HELD"
rcase held-stash; printf 'work in progress\n' >> "$P/c.txt"; g stash -q
eq "fixture (web): the stash leaves the tree clean" "$(g status --porcelain)" ""
before; fold held-stash "$SLUG"; refused "R4 (web): the range held by refs/stash" "stash|$HELD"
rcase held-worktree; g worktree add -q --detach "$WORK/wt-held" "refs/heads/$WSHIP~1" >/dev/null 2>&1
if [[ -d "$WORK/wt-held" ]]; then ok; else out=""; bad "fixture (web): a linked worktree with a detached HEAD"; fi
before; fold held-worktree "$SLUG"; refused "R4 (web): the range held by a linked worktree's detached HEAD" "worktree|wt-held|$HELD"

scase() {  # scase <case>: a fresh copy of the web ship template, two plain commits; sets S0
  use "$WSHIPT" "$1" "$WSHIP" "$KW_ON"; S0=$TRUNK_W
  cmt "$P" a.txt alpha-1 "add alpha"; cmt "$P" b.txt beta-1 "add beta"
}
# Settled's check 4 comes first (no fixup! is nothing to fold), so each of these ranges holds a fixup! that would fold.
scase squash; cmt "$P" a.txt alpha-2 "squash! add alpha"; cmt "$P" b.txt beta-2 "fixup! add beta"
before; fold squash "$SLUG"; refused "R4 (web): a squash! commit" "squash!"
scase amend; cmt "$P" a.txt alpha-2 "amend! add alpha"; cmt "$P" b.txt beta-2 "fixup! add beta"
before; fold amend "$SLUG"; refused "R4 (web): an amend! commit" "amend!"
scase nospace; cmt "$P" a.txt alpha-2 "fixup!add alpha"
before; fold nospace "$SLUG"; refused "R4 (web): fixup!x with no space" "fixup!add alpha|space"
scase no-target; cmt "$P" a.txt alpha-2 "fixup! add delta"
before; fold no-target "$SLUG"; refused "R4 (web): a fixup! y with no y in the range" "add delta|no commit|not in|target|range"
scase two-targets; cmt "$P" d.txt alpha-again "add alpha"; cmt "$P" a.txt alpha-2 "fixup! add alpha"
before; fold two-targets "$SLUG"; refused "R4 (web): a fixup! y with two commits subject y" "add alpha|two|2|more than one|ambiguous|exactly one"
use "$WSHIPT" older "$WSHIP" "$KW_ON"; S0=$TRUNK_W
cmt "$P" a.txt alpha-1 "add alpha"; cmt "$P" b.txt beta-0 "fixup! add beta"; cmt "$P" b.txt beta-1 "add beta"
before; fold older "$SLUG"; refused "R4 (web): a fixup! y older than y" "add beta|older|before|newer|after|order"
scase nested; cmt "$P" a.txt alpha-2 "fixup! add alpha"; cmt "$P" a.txt alpha-3 "fixup! fixup! add alpha"
before; fold nested "$SLUG"; refused "R4 (web): a nested fixup! fixup! y" "fixup! fixup!|nested"

# Ship named as the base: a scratch run whose ship branch is trunk
use "$WPRE" ship-is-base trunk "$KW_ON"
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" --ship "$SLUG=trunk"; code "fixture (web): init with the ship branch named trunk" 0
J=$(runfile)
hw task "$SLUG" T1 start; code "fixture (web): T1 starts on trunk" 0
five "$P"
before; fold ship-is-base "$SLUG"; refused "R4 (web): the ship branch is the base" "base|trunk"

# =====================================================================================================================
# R8, the other side of R7, and a reset that doesn't hold
# =====================================================================================================================
use "$WSHIPT" conflict "$WSHIP" "$KW_ON"; S0=$TRUNK_W
conflicting "$P"
pre=$(g rev-parse "refs/heads/$WSHIP"); tree=$(g rev-parse "$pre^{tree}"); NR=$(nrecs)
fold conflict "$SLUG"
code "R8 (web): a conflict: exit 3" 3
if called "$GLOG" rebase --abort; then ok; else out=$(ls "$GLOG"); bad "R8 (web): git rebase --abort ran"; fi
eq "R8 (web): the branch is back at the pre-fold sha" "$(g rev-parse "refs/heads/$WSHIP")" "$pre"
eq "R8 (web): with the same tree" "$(g rev-parse "refs/heads/$WSHIP^{tree}")" "$tree"
eq "R8 (web): HEAD is the ship branch, the tree clean" "$(g symbolic-ref -q --short HEAD) [$(g status --porcelain)]" "$WSHIP []"
eq "R8 (web): no rebase in progress" "$([[ -e "$(gitpath "$P" rebase-merge)" || -e "$(gitpath "$P" rebase-apply)" ]] && echo yes || echo no)" no
eq "R8 (web): the refusal is recorded" "$(nrecs) $(lastrec '.outcome')" "$((NR + 1)) refused"
eq "R8 (web): a conflict doesn't halt the run" "$(jq -r '.stop_reason // "none"' "$J")" none

use "$WSHIPT" added-after "$WSHIP" "$KW_ON"; S0=$TRUNK_W
five "$P"
pre=$(g rev-parse "refs/heads/$WSHIP"); tree=$(g rev-parse "$pre^{tree}"); NR=$(nrecs)
FOLD_ENV=(GITWRAP_ADD_AFTER=1); fold added-after "$SLUG"
code "R7 (web): a commit added after the rebase: exit 3" 3
eq "R7 (web): the branch is reset to the pre-fold sha" "$(g rev-parse "refs/heads/$WSHIP")" "$pre"
eq "R7 (web): with the pre-fold tree" "$(g rev-parse "refs/heads/$WSHIP^{tree}")" "$tree"
has "R7 (web): the diffstat is printed" 'sneaky\.txt'
eq "R7 (web): the tree is clean, the change gone" "[$(g status --porcelain)] $([[ -e "$P/sneaky.txt" ]] && echo kept || echo gone)" "[] gone"
eq "R7 (web): the refusal is recorded" "$(nrecs) $(lastrec '.outcome')" "$((NR + 1)) refused"
if rebase_calls "$GLOG" | grep -q .; then ok; else out=$(ls "$GLOG"); bad "fixture (web): the wrapper saw the rebase it added a commit after"; fi

use "$WSHIPT" reset-fails "$WSHIP" "$KW_ON"; S0=$TRUNK_W
conflicting "$P"
pre=$(g rev-parse "refs/heads/$WSHIP"); NR=$(nrecs)
FOLD_ENV=(GITWRAP_FAIL_RESET=1); fold reset-fails "$SLUG"
code "failure table (web): the reset fails after a conflict: exit 3" 3
if called "$GLOG" reset --hard; then ok; else out=$(ls "$GLOG"); bad "fixture (web): the fold tried reset --hard"; fi
eq "failure table (web): the run's stop_reason is other" "$(jq -r '.stop_reason // "none"' "$J")" other
detail=$(jq -r '.stop_detail // ""' "$J")
out=$detail
hasF "failure table (web): stop_detail names the ship branch" "$WSHIP"
nshas=$(grep -oE '[0-9a-f]{7,40}' <<<"$detail" | grep -c .)
if (( nshas >= 2 )); then ok; else bad "failure table (web): stop_detail holds both shas (found $nshas)"; fi
w=$(grep -oE 'wanted [0-9a-f]{7,40}' <<<"$detail" | head -n1); w=${w#wanted }
if [[ -n "$w" && "$pre" == "$w"* ]]; then ok; else bad "failure table (web): the wanted sha is the pre-fold sha ($pre)"; fi
eq "failure table (web): the refusal is recorded" "$(nrecs) $(lastrec '.outcome')" "$((NR + 1)) refused"

# =====================================================================================================================
# R2: refused before any repo is read
# =====================================================================================================================
rcase off; A=$KW_OFF
before; fold off "$SLUG"; unchanged2 "R2 (web): RUN_FOLD_FIXUPS as the mock is committed (off)"
eq "R2 (web): off ran no rebase" "$(rebase_calls "$GLOG")" ""
rcase linked; g worktree add -q -b lw "$WORK/lw-linked" "$S0" >/dev/null 2>&1
if [[ -d "$WORK/lw-linked" ]]; then ok; else out=""; bad "fixture (web): a linked worktree"; fi
before; FROM="$WORK/lw-linked"; fold linked "$SLUG"; FROM=""
unchanged2 "R2 (web): from a linked worktree"
rcase unknown
before; fold unknown no-such-spec; unchanged2 "R2 (web): an unknown spec"
before; fold unknown "$SLUG" --repo nosuch; unchanged2 "R2 (web): --repo nosuch"
before; fold unknown; unchanged2 "R2 (web): no spec named"
before; fold unknown "$SLUG" --repo .; code "R2 (web): --repo . names the one repo" 0
eq "R2 (web): --repo . folds it" "$(lastrec '.outcome')" folded

# =====================================================================================================================
# A two-line first paragraph as a target's subject: folded tree-identical, or refused unchanged, never a changed tree
# =====================================================================================================================
for v in joined first-line; do
  use "$WSHIPT" "two-line-$v" "$WSHIP" "$KW_ON"; S0=$TRUNK_W
  cmt "$P" t.txt one $'add the two-line\nsubject of this commit' "The body says more."
  cmt "$P" c.txt gamma-1 "add gamma"
  if [[ "$v" == joined ]]; then cmt "$P" t.txt two "fixup! add the two-line subject of this commit"
  else cmt "$P" t.txt two "fixup! add the two-line"; fi
  pre=$(g rev-parse "refs/heads/$WSHIP"); tree=$(g rev-parse "$pre^{tree}"); before
  fold "two-line-$v" "$SLUG"
  L="check 9 (web, $v)"
  eq "$L: the tree is never changed" "$(g rev-parse "refs/heads/$WSHIP^{tree}")" "$tree"
  case "$rc" in
    0) eq "$L: folded, with no fixup! left" "$(fixups_left "$P" "$S0" "$WSHIP") $(lastrec '.outcome')" "0 folded" ;;
    3) eq "$L: refused, with the branch unchanged" "$(snap "$P" "$SHIP")" "$SNAP" ;;
    *) code "$L: exit 0 or 3" 3 ;;
  esac
done

# =====================================================================================================================
# The workspace mock: one start a repo (R5), and each repo on its own (R9)
# =====================================================================================================================
use "$SRUN" ws-ship "$SSHIP" "$KS_ON"
git -C "$P/src/pkga" switch -q -c "$SSHIP"; cmt "$P/src/pkga" a.txt earlier "add pkga's earlier work"
git -C "$P/src/pkgb" switch -q -c "$SSHIP"
SA0=$(git -C "$P/src/pkga" rev-parse HEAD) SB0=$(git -C "$P/src/pkgb" rev-parse HEAD) SC0=$(git -C "$P/src/pkgc" rev-parse refs/heads/trunk)
hw task "$SLUG" T1 start; code "fixture (workspace): T1 starts" 0
SSHIPT=$P
eq "R5 (workspace): one start a repo, keyed by the repo's name" "$(starts | jq -c 'keys')" '["src/pkga","src/pkgb","src/pkgc"]'
eq "R5 (workspace): each repo's ship sha, or its base's where it has no ship branch" \
  "$(starts | jq -c '[.["src/pkga"].sha, .["src/pkgb"].sha, .["src/pkgc"].sha]')" "$(jq -cn --arg a "$SA0" --arg b "$SB0" --arg c "$SC0" '[$a, $b, $c]')"
eq "R5 (workspace): each names the ship branch" "$(starts | jq -c '[.[].branch] | unique')" "[\"$SSHIP\"]"
eq "R5 (workspace): each at T1's start" "$(starts | jq -c '[.[].at] | unique')" \
  "$(jq -c --arg s "$SLUG" '[.tasks[] | select(.slug == $s and .id == "T1") | .started]' "$J")"

wsfix() {  # wsfix <case>: pkga and pkgb with five commits each, pkgb dirty, pkgc with a ship branch and no fixup!
  use "$SSHIPT" "$1" "$SSHIP" "$KS_ON"
  five "$P/src/pkga"; five "$P/src/pkgb"; printf 'edited\n' >> "$P/src/pkgb/a.txt"
  git -C "$P/src/pkgc" switch -q -c "$SSHIP"; cmt "$P/src/pkgc" c.txt gamma-1 "add gamma"
}
wsfix r9
apre=$(git -C "$P/src/pkga" rev-parse "refs/heads/$SSHIP"); atree=$(git -C "$P/src/pkga" rev-parse "$apre^{tree}")
snapb=$(snap "$P/src/pkgb" "$SSHIP"); snapc=$(snap "$P/src/pkgc" "$SSHIP")
fold r9 "$SLUG"
code "R9 (workspace): one repo dirty: exit 3" 3
eq "R9 (workspace): the clean repo is folded tree-identical" "$(git -C "$P/src/pkga" rev-parse "refs/heads/$SSHIP^{tree}")" "$atree"
eq "R9 (workspace): with no fixup! left there" "$(fixups_left "$P/src/pkga" "$SA0" "$SSHIP")" 0
if [[ "$(git -C "$P/src/pkga" rev-parse "refs/heads/$SSHIP")" != "$apre" ]]; then ok; else out=""; bad "R9 (workspace): the clean repo's branch moved"; fi
eq "R9 (workspace): the dirty repo is unchanged" "$(snap "$P/src/pkgb" "$SSHIP")" "$snapb"
eq "R9 (workspace): the repo with no fixup! isn't touched" "$(snap "$P/src/pkgc" "$SSHIP")" "$snapc"
eq "R9 (workspace): one record each for the clean and the dirty repo, none for the third" \
  "$(recs | jq -c 'map([.repo, .outcome, (.fixups | tostring)] | join(" ")) | sort')" '["src/pkga folded 2","src/pkgb refused 0"]'
eq "R9 (workspace): the clean repo's record has its start and both shas" \
  "$(recs | jq -r --arg r src/pkga '.[] | select(.repo == $r) | [.branch, .start, .before, .after] | join(" ")')" \
  "$SSHIP $SA0 $apre $(git -C "$P/src/pkga" rev-parse "refs/heads/$SSHIP")"
out=$(recs | jq -r '.[] | select(.repo == "src/pkgb") | .reason // ""')
has "R9 (workspace): the dirty repo's refusal says why" '[Aa]\.txt|clean|dirty|modified|uncommitted|change'

wsfix only-a
snapb=$(snap "$P/src/pkgb" "$SSHIP"); atree=$(git -C "$P/src/pkga" rev-parse "refs/heads/$SSHIP^{tree}")
fold only-a "$SLUG" --repo src/pkga
code "R9 (workspace): --repo src/pkga alone: exit 0" 0
eq "R9 (workspace): --repo src/pkga folds it, tree-identical" "$(git -C "$P/src/pkga" rev-parse "refs/heads/$SSHIP^{tree}") $(fixups_left "$P/src/pkga" "$SA0" "$SSHIP")" "$atree 0"
eq "R9 (workspace): --repo src/pkga leaves pkgb unchanged" "$(snap "$P/src/pkgb" "$SSHIP")" "$snapb"
eq "R9 (workspace): --repo src/pkga records only pkga" "$(recs | jq -c 'map(.repo)')" '["src/pkga"]'
touched=""
for f in "$GLOG"/*.argv; do
  [[ -f "$f" ]] || continue
  mapfile -d '' -t av < "$f"
  for t in "${av[@]}"; do [[ "$t" == "$P/src/pkgb"* ]] && touched+="$f: $t"$'\n'; done
  grep -qF "PWD=$P/src/pkgb" "${f%.argv}.env" && touched+="$f: run in pkgb"$'\n'
done
out=$touched; eq "R9 (workspace): --repo src/pkga never reads pkgb (no git call there)" "$touched" ""

for r in pkga pkgb; do
  wsfix "ws-exit2-$r"; SR="$P/src/$r"
  before; fold "ws-exit2-$r" "$SLUG" --repo src/nosuch; unchanged2 "R2 (workspace, $r): --repo src/nosuch"
  A=$KS_OFF; before; fold "ws-exit2-$r" "$SLUG"; unchanged2 "R2 (workspace, $r): RUN_FOLD_FIXUPS as the mock is committed (off)"
  SR=""
done

# =====================================================================================================================
# R6: no forbidden token in any git call the fold made, in any case
# =====================================================================================================================
badtok="" nfiles=0
for f in "$WORK"/gitlog/*/*.argv; do
  [[ -f "$f" ]] || continue
  nfiles=$((nfiles + 1))
  mapfile -d '' -t av < "$f"
  for t in "${av[@]}"; do
    case "$t" in --no-verify|--no-verify=*|--exec|--exec=*|--rebase-merges|--rebase-merges=*|--autostash) badtok+="${f#"$WORK"/}: $t"$'\n' ;; esac
    lt=${t,,}; [[ "$lt" == *core.hookspath* ]] && badtok+="${f#"$WORK"/}: $t"$'\n'
  done
  if [[ "$(subof "${av[@]}")" == rebase ]]; then
    hasa=0 hasi=0
    for t in "${av[@]}"; do case "$t" in --autosquash) hasa=1 ;; -i|--interactive) hasi=1 ;; esac; done
    (( hasa && ! hasi )) && badtok+="${f#"$WORK"/}: --autosquash without -i"$'\n'
  fi
done
if (( nfiles > 20 )); then ok; else out="$nfiles calls"; bad "R6: the wrapper recorded the fold's git calls"; fi
out=$badtok; eq "R6: no git call holds --no-verify, --exec, --rebase-merges, --autostash or core.hooksPath, nor --autosquash without -i" "$badtok" ""

finish
