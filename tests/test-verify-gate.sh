#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-verify T11 (R9, R11; campaign.md S2a's second exit criterion): the stamp the core's agent-verify fast writes is
# the one S1's Stop gate (hooks/kit-require-verify.sh) reads, on the web mock and on a $WORK copy of the workspace mock
# with VERIFY_STAMP=.agent/ws-stamp appended (the committed workspace mock sets none, D-11: A). Each kit is built from
# a copy of the mock's kit/ with its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped (plan.md "Pin the mock
# lines you depend on"). Each scratch checkout sits on a branch with a committed source change against BASE_BRANCH, so
# the gate can't pass on "nothing changed".
#   - fast passes, then the gate with a Stop payload exits 0;
#   - [PROPERTY] R11, RANDOM=11, 50 seeded edits over both kits: a change, addition or deletion of a file
#     FINGERPRINT_EXCLUDE doesn't exclude makes the gate exit 2; edits only under docs/, *.md and .agent/ leave it at
#     0. Each edit is reverted after its check (the fingerprint hashes contents, so the tree's stamp holds again). In
#     every tenth source case, a new fast on the edited tree clears the gate, with a new fingerprint in the stamp;
#   - a linked worktree (of the web repo, and of a workspace repo): fast writes the worktree's own stamp, the gate
#     passes there, and the main checkout's stamp is untouched (bytes and mtime).
# The driver runs by path ("$CORE/bin/agent-verify"). Synthetic data only; nothing reaches the network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
HOOK="$CORE/hooks/kit-require-verify.sh"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  AGENT_SKIP_VERIFY_GATE VERIFY_STAMP
OLD=1000000000   # a fixed, synthetic mtime (2001) for "the stamp wasn't touched"

# ---- The kits --------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> [<extra adapter line>...]: $WORK/kits/<name>/kit, the mock's kit without its verify lists
  local d="$WORK/kits/$1/kit" m="$CORE/tests/mocks/$2/kit" l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$m/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$m/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
WEB_A=$(mkkit web web) || exit 2
WS_A=$(mkkit ws workspace 'VERIFY_STAMP=.agent/ws-stamp') || exit 2
v=$(grep -E '^VERIFY_STAMP=' "$WEB_A"); eq "the web kit's VERIFY_STAMP is the mock's .agent/verify-stamp" "$v" 'VERIFY_STAMP=.agent/verify-stamp'
v=$(grep -cE '^VERIFY_STAMP=' "$CORE/tests/mocks/workspace/kit/adapter.conf"); eq "the committed workspace mock sets no VERIFY_STAMP" "$v" 0

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
fast() {  # fast <dir>: the core's driver, fast, in <dir> under $A; output in $out, exit in $rc
  local raw
  raw=$(cd "$1" && KIT_ADAPTER="$A" "$AV" fast 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify fast\n%s\n' "$1" "$out"; fi
  return 0
}
fast_ok() {  # fast_ok <label> <dir>: fast passes there
  fast "$2"
  code "$1: fast exits 0" 0
  has "$1: fast's summary is PASS" 'VERIFY fast: PASS'
}
gate() {  # gate <dir>: the Stop gate with a Stop payload whose cwd is <dir>; stderr in $out, exit in $grc
  local p
  p=$(jq -n --arg cwd "$1" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "test",
    last_assistant_message: "done"}')
  ( cd "$1" && printf '%s' "$p" | KIT_ADAPTER="$A" "$HOOK" >/dev/null 2>"$WORK/gate.err" ); grc=$?
  out=$(<"$WORK/gate.err")
  if (( SHOW )); then printf '\n$ gate (%s)\nexit %s\n%s\n' "$1" "$grc" "$out"; fi
  return 0
}
gate_is() {  # gate_is <label> <dir> <want exit>
  gate "$2"
  if [[ "$grc" == "$3" ]]; then ok; else bad "$1 (gate exit $grc, wanted $3)"; fi
}
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
commit() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }
# seed <repo>: the files the edits pick from, committed on main; then branch <br> with a committed source change.
seed() {  # seed <repo> <branch>
  local r=$1
  mkdir -p "$r/src" "$r/lib" "$r/docs" "$r/.agent" || return 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  printf 'export const util = 1;\n' > "$r/lib/util.js"
  printf 'name: synthetic\n' > "$r/config.yml"
  printf 'A synthetic guide.\n' > "$r/docs/guide.txt"
  printf '# Notes\n' > "$r/src/NOTES.md"
  commit "$r" base || return 2
  git -C "$r" checkout -q -b "$2" || return 2
  printf 'export const app = 2;\n' > "$r/src/app.js"
  commit "$r" change || return 2
}

# ---- The web mock: one repo ------------------------------------------------------------------------------------------
WEB="$WORK/web"
new_git "$WEB" main
mkdir -p "$WEB/.kit"; printf 'BASE_BRANCH=main\n' > "$WEB/.kit/mock.conf"
seed "$WEB" ship/x || exit 2
WEB_STAMP="$WEB/.agent/verify-stamp"

# ---- The workspace mock: a workspace root (not a repo) with two repos under src/ -------------------------------------
WS="$WORK/ws"
mkdir -p "$WS/.wskit"; printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf"
new_git "$WS/src/a" main; new_git "$WS/src/b" main
seed "$WS/src/a" feature/x || exit 2
seed "$WS/src/b" feature/y || exit 2
WS_STAMP="$WS/.agent/ws-stamp"

# ---- Baseline: changed source, no stamp blocks; fast passes; then the gate lets the turn end ---------------------------
A=$WEB_A
gate_is "web: changed source and no stamp blocks" "$WEB" 2
fast_ok "web" "$WEB"
if [[ -f "$WEB_STAMP" ]]; then ok; else out="(no $WEB_STAMP)"; bad "web: fast wrote the stamp at <root>/.agent/verify-stamp"; fi
gate_is "web: after a passing fast, the gate exits 0" "$WEB" 0
A=$WS_A
gate_is "ws: changed source and no stamp blocks" "$WS" 2
fast_ok "ws" "$WS"
if [[ -f "$WS_STAMP" ]]; then ok; else out="(no $WS_STAMP)"; bad "ws: fast wrote the stamp at <root>/.agent/ws-stamp"; fi
gate_is "ws: after a passing fast, the gate exits 0" "$WS" 0
gate_is "ws: and from inside a repo of the workspace" "$WS/src/b" 0

# ---- [PROPERTY] R11: 50 seeded edits ---------------------------------------------------------------------------------
# Each case: pick a kit and a repo, then an edit. Source edits change, add or delete a file the exclude ERE doesn't
# match; excluded edits do the same only under docs/, to a *.md file, or under .agent/ (never the stamp itself).
RANDOM=11
SRC_TRACKED=(src/app.js lib/util.js config.yml)
EX_TRACKED=(docs/guide.txt src/NOTES.md)
src_cases=0 ex_cases=0 driver_cases=0 prop_fail=0
for ((i = 1; i <= 50; i++)); do
  if (( RANDOM % 2 )); then A=$WEB_A ROOT=$WEB REPO=$WEB STAMP=$WEB_STAMP K=web
  else A=$WS_A ROOT=$WS STAMP=$WS_STAMP K=ws; if (( RANDOM % 2 )); then REPO=$WS/src/a; else REPO=$WS/src/b; fi; fi
  kind=$((RANDOM % 6)) n=$RANDOM added="" f="" desc=""
  case $kind in
    0) f=${SRC_TRACKED[RANDOM % 3]}; printf '// edit %s\n' "$n" >> "$REPO/$f"; desc="change $f" ;;
    1) case $((RANDOM % 3)) in 0) f="src/new$n.js" ;; 1) f="lib/deep/x$n.ts" ;; *) f="script$n.sh" ;; esac
       mkdir -p "$(dirname "$REPO/$f")"; printf 'synthetic %s\n' "$n" > "$REPO/$f"; added=$f; desc="add $f" ;;
    2) f=${SRC_TRACKED[RANDOM % 3]}; rm -f "$REPO/$f"; desc="delete $f" ;;
    3) f=${EX_TRACKED[RANDOM % 2]}; printf 'more %s\n' "$n" >> "$REPO/$f"; desc="change $f" ;;
    4) case $((RANDOM % 3)) in 0) f="docs/new$n.txt" ;; 1) f="lib/README$n.md" ;; *) f=".agent/scratch$n" ;; esac
       mkdir -p "$(dirname "$REPO/$f")"; printf 'synthetic %s\n' "$n" > "$REPO/$f"; added=$f; desc="add $f" ;;
    *) f=${EX_TRACKED[RANDOM % 2]}; rm -f "$REPO/$f"; desc="delete $f" ;;
  esac
  where="$K ${REPO#"$WORK"/}"
  if (( kind < 3 )); then
    src_cases=$((src_cases + 1))
    gate "$ROOT"
    if [[ "$grc" == 2 ]]; then ok; else bad "R11 case $i ($where: $desc): a source edit blocks (gate exit $grc, wanted 2)"; prop_fail=1; fi
    if (( src_cases % 10 == 1 )); then  # sampled: a new fast on the edited tree clears it
      driver_cases=$((driver_cases + 1))
      before=$(<"$STAMP")
      fast_ok "R11 case $i ($where: $desc)" "$ROOT"
      after=$(<"$STAMP")
      if [[ "$after" != "$before" ]]; then ok; else out="stamp: $after"; bad "R11 case $i: the new fast wrote a new fingerprint"; fi
      gate_is "R11 case $i ($where: $desc): a new fast clears the gate" "$ROOT" 0
      if [[ -n "$added" ]]; then rm -f "$REPO/$added"; else git -C "$REPO" checkout -q -- "$f"; fi
      gate_is "R11 case $i: reverting the edit makes the new stamp stale" "$ROOT" 2
      printf '%s\n' "$before" > "$STAMP"   # the tree is back as it was, so its fingerprint is the old one
      gate_is "R11 case $i: the old stamp holds again on the reverted tree" "$ROOT" 0
      continue
    fi
  else
    ex_cases=$((ex_cases + 1))
    gate "$ROOT"
    if [[ "$grc" == 0 ]]; then ok; else bad "R11 case $i ($where: $desc): an excluded-only edit leaves the gate at 0 (exit $grc)"; prop_fail=1; fi
  fi
  if [[ -n "$added" ]]; then rm -f "$REPO/$added"; else git -C "$REPO" checkout -q -- "$f"; fi
  rmdir "$REPO/lib/deep" 2>/dev/null || true
  gate "$ROOT"
  if [[ "$grc" == 0 ]]; then ok; else bad "R11 case $i: after reverting, the gate is at 0 again (exit $grc)"; prop_fail=1; fi
  (( prop_fail )) && break
done
if (( src_cases > 0 && ex_cases > 0 && driver_cases > 1 )); then ok
else out="source $src_cases, excluded $ex_cases, driver $driver_cases"; bad "R11: the seed covers source edits, excluded edits and several driver runs"; fi
printf '# R11: %d source cases (%d with a new fast), %d excluded cases\n' "$src_cases" "$driver_cases" "$ex_cases"

# ---- Linked worktrees: each its own stamp; the main checkout's is untouched -------------------------------------------
wt_case() {  # wt_case <tag> <repo> <worktree> <branch> <start> <main root> <main stamp> <stamp name>
  local tag=$1 repo=$2 wt=$3 mroot=$6 mstamp=$7 sname=$8 bytes m0
  git -C "$repo" worktree add -q -b "$4" "$wt" "$5" || { out="git worktree add $wt"; bad "$tag: the worktree is made"; return 0; }
  printf 'export const wt = 1;\n' > "$wt/src/wt.js"
  touch -d "@$OLD" "$mstamp" 2>/dev/null || touch -t 200109090146.40 "$mstamp"
  bytes=$(<"$mstamp"); m0=$(mtime "$mstamp")
  gate_is "$tag: changed, with no stamp of its own, blocks there" "$wt" 2
  fast_ok "$tag" "$wt"
  if [[ -f "$wt/$sname" ]]; then ok; else out="(no $wt/$sname)"; bad "$tag: fast wrote the worktree's own stamp"; fi
  gate_is "$tag: the gate passes in the worktree" "$wt" 0
  eq "$tag: the main checkout's stamp keeps its bytes" "$(<"$mstamp")" "$bytes"
  eq "$tag: the main checkout's stamp keeps its mtime" "$(mtime "$mstamp")" "$m0"
  if [[ "$(<"$wt/$sname")" != "$bytes" ]]; then ok; else out="both: $bytes"; bad "$tag: the worktree's stamp is its own fingerprint, not the main checkout's"; fi
  gate_is "$tag: the main checkout's gate is still at 0" "$mroot" 0
  printf 'export const wt = 2;\n' > "$wt/src/wt.js"
  gate_is "$tag: a source edit in the worktree blocks there" "$wt" 2
  gate_is "$tag: and leaves the main checkout at 0" "$mroot" 0
}
A=$WEB_A
wt_case "web worktree" "$WEB" "$WORK/web-wt" ship/wt ship/x "$WEB" "$WEB_STAMP" .agent/verify-stamp
A=$WS_A
wt_case "ws repo worktree" "$WS/src/a" "$WS/src/a/.claude/worktrees/wt" feature/wt feature/x "$WS" "$WS_STAMP" .agent/ws-stamp

finish
