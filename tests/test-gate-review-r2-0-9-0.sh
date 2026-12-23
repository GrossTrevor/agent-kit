#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, injected functions and step commands: nothing may expand here
# Review r2 of core-0-9-0-gate, G1 to G3. Each case runs on scratch copies of the mock kits, beside its passing neighbour.
#   - G1: agent-verify's repo loop and the root plan's read a repo's name as it is in a UTF-8 locale, so a changed repo
#     is never taken for a clean one whose name is a byte shorter; the steps keep the caller's locale.
#   - G2: a repo kc_repos can't enter leaves the others listed and the status failed, so the run guard keeps them while
#     the fingerprint and the changed source still refuse.
#   - G3: kit_changed_source fails when one repo's file loop can't start and a later repo's can.
# SHOW=1 prints each command's output. Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE LANG \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN CLAUDE_PROJECT_DIR WORKSPACE_REPOS BASH_ENV
cd "$WORK" || exit 2
bail() { echo "test-gate-review-r2-0-9-0: $*" >&2; exit 2; }
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
chmod +x "$WORK"/bin/*

# ---- Kits and trees -------------------------------------------------------------------------------------------------------
A=""
kit() {  # kit <name> [<adapter line>...]: A, the adapter of a copy of the workspace mock's kit, with a stamp
  local d="$WORK/kits/$1/kit"; shift
  A="$d/adapter.conf"
  { mkdir -p "$d" && cp -R "$CORE/tests/mocks/workspace/kit/." "$d/"; } || bail "can't copy the mock kit"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
    "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$A" || bail "can't write the adapter"
  printf '%s\n' VERIFY_STAMP=.agent/verify-stamp "$@" >> "$A"
}
listing() { printf '\nkit_list_repos() { printf "%%s\\n" src/*; }\n' >> "${A%/*}/adapter.sh"; }
TOP=""
ws() {  # ws <name> [<repo directory name>...]: TOP, a workspace with those repos under src/
  local r; TOP="$WORK/trees/$1"; shift
  mkdir -p "$TOP/.wskit" "$TOP/src"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf" || bail "$TOP"
  for r in "$@"; do new_git "$TOP/src/$r"; done
}

# ---- Running the code under test ------------------------------------------------------------------------------------------
cat > "$WORK/call.sh" <<'EOF'
set -uo pipefail
. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
eval "$INJ" || exit 97
if [[ "$CAP" == 1 ]]; then trap '' XFSZ; ulimit -Sf 1 || exit 98; fi
eval "$2"
EOF
INJ="" CAP=0 LOC=C
lib() {  # lib <code>: with the libraries loaded as a hook loads them; stdout in $out, stderr in $err, exit in $rc
  env LC_ALL="$LOC" KIT_ADAPTER="$A" INJ="$INJ" CAP="$CAP" TOP="$TOP" CORE_UNDER_TEST="$CORE" \
    bash "$WORK/call.sh" "$CORE" "$1" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  out=$(<"$WORK/o"); err=$(<"$WORK/e")
  if (( SHOW )); then printf '\n$ %s (%s, cap %s): exit %s\n%s\n%s\n' "$1" "$LOC" "$CAP" "$rc" "${out:0:600}" "${err:0:600}"; fi
  (( rc < 97 || rc > 99 )) || bail "call.sh couldn't run $1 (exit $rc)"
}
av() {  # av <mode> [<flag>...]: agent-verify at $TOP; both streams in $out, the exit in $rc, the checked places in $seen
  rm -rf "$TOP/.agent" "$SEEN"; : > "$SEEN"
  out=$(cd "$TOP" && env LC_ALL="$LOC" KIT_ADAPTER="$A" "$CORE/bin/agent-verify" "$@" 2>&1 </dev/null); rc=$?
  seen=$(LC_ALL=C sort "$SEEN")
  if (( SHOW )); then printf '\n$ agent-verify %s (%s) in %s: exit %s\n%s\nchecked:\n%s\n' "$*" "$LOC" "$TOP" "$rc" "$out" "$seen"; fi
}
stamped() { if [[ -e "$TOP/.agent/verify-stamp" ]]; then echo stamp; else echo none; fi; }
gate() {  # gate: the Stop hook at $TOP; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  out=$(cd "$TOP" && env LC_ALL="$LOC" KIT_ADAPTER="$A" "$CORE/hooks/kit-require-verify.sh" 2>&1 >/dev/null <<<"$p"); rc=$?
}

# ---- G1: the repo's name in agent-verify's loops ---------------------------------------------------------------------------
export SEEN="$WORK/seen"
locales=$(locale -a 2>/dev/null || true)
UTF=$(grep -iE -m1 '^en_US\.utf-?8$' <<<"$locales" || true)
TWIN=$'d\xe9\x01x' LONG=$'d\xe9\x01\x01x'  # a UTF-8 locale's read drops one of LONG's bytes, which spells TWIN (B-145)
RAW=1
(mkdir "$WORK/$LONG") 2>/dev/null || RAW=""
[[ -n "$UTF" ]] || echo "# no en_US UTF-8 locale here: the G1 UTF-8 cases are NOT RUN"
[[ -n "$RAW" ]] || echo "# this file system refuses a name that isn't UTF-8: the G1 cases are NOT RUN"
CHECK='printf "%s|%s\n" "$PWD" "${LC_ALL:-}" >> "$SEEN"; printf "# tests 1\n# pass 1\n# fail 0\n"'
plan() {  # plan <dir> <plan name> <label>: a stack plan whose one step records where it ran and under what locale
  { mkdir -p "$1/.demo" && : > "$1/.demo/detect" && printf 'step\ttest\t%s\t.\t%s\n' "$3" "$CHECK" > "$1/.demo/$2"; } || bail "$1"
}
if [[ -n "$RAW" ]]; then
  for how in globs list; do
    kit "g1-$how" 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh'
    [[ $how == globs ]] || listing
    ws "g1-$how" "$TWIN" "$LONG"
    for r in "$TWIN" "$LONG"; do
      plan "$TOP/src/$r" plan-fast "unit tests"
      { git -C "$TOP/src/$r" add -A && git -C "$TOP/src/$r" commit -qm plan; } || bail "can't commit the plan"
    done
    plan "$TOP" plan-root-fast "root check"
    echo change > "$TOP/src/$LONG/new.ts"
    for LOC in C ${UTF:+"$UTF"}; do
      t="G1 $how $LOC"
      av fast; code "$t: fast passes" 0; eq "$t: stamped" "$(stamped)" stamp
      eq "$t: the root plan and the changed repo are checked" "$seen" "$TOP/src/$LONG|$LOC"$'\n'"$TOP|$LOC"
      has "$t: the step is labelled with the changed repo" "src/$LONG: unit tests"
      gate; code "$t: the gate accepts the stamp" 0
      av fast --all; code "$t: fast --all passes" 0
      eq "$t: --all checks each repo once" "$seen" "$TOP/src/$LONG|$LOC"$'\n'"$TOP/src/$TWIN|$LOC"$'\n'"$TOP|$LOC"
    done
    LOC=C
  done
fi

# ---- G2: one repo that can't be entered ------------------------------------------------------------------------------------
# The fault is injected: the subshell that resolves src/a is killed at pwd, or its cd fails.
KILLED='pwd() { [[ "$PWD" == */src/a && "${1:-}" != -P ]] && kill -KILL "$BASHPID"; builtin pwd "$@"; }'
NOCD='cd() { [[ "$1" != */src/a ]] || return 1; builtin cd "$@"; }'
GUARD='. "$CORE_UNDER_TEST/lib/hawthorne/policy.sh"; hw__run_repos "$TOP" "$TOP" 2>/dev/null
for r in b c; do if hw__is_run "$(hw__common "$TOP/src/$r")"; then echo "$r kept"; else echo "$r lost"; fi; done'
for how in globs list; do
  kit "g2-$how"
  [[ $how == globs ]] || listing
  ws "g2-$how" a b c
  echo change > "$TOP/src/b/new.ts"
  all="$TOP/src/a"$'\n'"$TOP/src/b"$'\n'"$TOP/src/c" rest="$TOP/src/b"$'\n'"$TOP/src/c"
  INJ=""
  lib 'kc_repos "$TOP"'; code "G2 $how control: listed" 0; eq "G2 $how control: all three" "$out" "$all"
  lib "$GUARD"; eq "G2 $how control: the run guard's repos" "$out" $'b kept\nc kept'
  lib 'kit_fingerprint "$TOP"'; code "G2 $how control: fingerprint" 0
  lib 'kit_changed_source "$TOP"'; code "G2 $how control: changed source" 0; eq "G2 $how control: the file" "$out" "src/b/new.ts"
  for f in killed nocd; do
    if [[ $f == killed ]]; then INJ=$KILLED; else INJ=$NOCD; fi
    t="G2 $how $f"
    lib 'kc_repos "$TOP"'; code "$t: status" 1; eq "$t: the other two are listed" "$out" "$rest"
    lib "$GUARD"; eq "$t: the run guard keeps them" "$out" $'b kept\nc kept'
    lib 'kit_fingerprint "$TOP"'; code "$t: fingerprint refuses" 1; eq "$t: no fingerprint" "$out" ""
    lib 'kit_changed_source "$TOP"'; code "$t: changed source refuses" 1; eq "$t: no list" "$out" ""
  done
  INJ=""
done

# ---- G3: one repo's file loop, with another repo after it ------------------------------------------------------------------
# The fault is real: with the file size capped, bash can't create the temp file a here-string over 64 KB needs, so only
# the loop over src/a's long file list fails.
kit g3
ws g3 a b
pad=$(printf 'n%.0s' {1..150})
for i in {1000..1499}; do echo x > "$TOP/src/a/$pad-$i.ts" || bail "can't write under src/a"; done
echo change > "$TOP/src/b/new.ts"
CAP=0; lib 'kit_changed_source "$TOP"'; code "G3 control: listed" 0
eq "G3 control: both repos' files" "$(grep -c '^src/a/n' <<<"$out") $(grep -c '^src/b/new\.ts$' <<<"$out")" "500 1"
CAP=1; lib 'kit_changed_source "$TOP"'; code "G3: the first repo's loop can't start" 1; eq "G3: nothing on stdout" "$out" ""
if [[ "$err" == *"cannot create temp file"* ]]; then ok; else bad "G3: the fault never happened"; fi
CAP=0

finish
