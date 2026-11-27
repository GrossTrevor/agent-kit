#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-config-trust T4 (R1-R7, R9, R11, R27, R28): config reads ask the kit's kit_config_file which copy to read, and
# agent-verify, kit-status, hawthorne and moab prime the answers and refuse. Both mocks: the workspace mock's own
# functions, and a scratch copy of the web mock's kit/ with them appended (declare -f from a child bash that sources
# the workspace mock's adapter.sh); the web mock as it is, with no kit_config_file, is the "function undefined" case.
# The mock protocol is tests/test-kit-info-config-trust.sh's: MOCK_CONFIG_TRUST names a file of tab-separated
# "<role> <path> <exit> <print>" lines (kill: SIGKILL), MOCK_CALL_LOG gets "kit_config_file <path> <role>" a call.
#
# The interface later code calls (lib/common.sh, design §1):
# - kc_trust <abs path> <config|deny|allow>: returns 0 with KC_READ set to the paths to read, one a line, maybe empty
#   (config: exit 0 the printed copy, 1 nothing, 2 nothing, 3 the file), or returns 2 with KC_TRUST_WHY set: a crash,
#   any exit but 0-3, or exit 0 without printing the absolute path of a readable regular file (a missing path, a
#   directory, a relative path). Asked once per (path, role) per process, cached in KC_TRUST. With kit_config_file
#   undefined it sets KC_READ=<path> and calls nothing (R7).
# - kc_trust_prime <root>: kc_trust <file> config for every REPO_CONFIG file config_files finds for <root>, in the
#   caller's process. Returns 2 on the first refusal, with KC_TRUST_WHY naming the file; sets KC_TRUST_UNAPPROVED to
#   the first exit-2 file's line, which is the kit's line as printed.
# - config_files <root> prints each file's KC_READ in its place, in the same order; cfg_get prints nothing and returns 2
#   on a refusal. An environment variable still wins in cfg_get and av_load_config (R11).
# - agent-verify primes before av_load_config: a refusal exits 1 naming the file and kit_config_file; an unapproved
#   config file (exit 2) prints the kit's line and exits 1. Either way before any step line, writing no stamp.
#   kit-status, hawthorne and moab prime once they find the root and exit nonzero on a refusal, naming the file and
#   kit_config_file. An unapproved file is read as nothing there.
# Cases, on each mock, for the later of two config files (the workspace kit's copy adds REPO_CONFIG=.wskit/local.conf,
# so that both mocks have two), with exits 0, 1, 2, 3, kill, 5 and exit 0 printing a missing path, a directory and a
# relative path; then the call counts (R9), two roots with the same relative path, and the function undefined (R7).
# Synthetic data only. Needs no git history of this repo. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths, and the mock matches paths exactly
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
export CORE_LIB="$CORE/lib"
AV="$CORE/bin/agent-verify" KST="$CORE/bin/kit-status" HW="$CORE/bin/hawthorne" MB="$CORE/bin/moab"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS \
  TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP CT_VALUE KIT_STATUS_NOW AGENT_SKIP_VERIFY_GATE
TRUST="$WORK/trust" CALLS="$WORK/calls.log" VLOG="$WORK/vstub.log" STAMP_REL=.agent/t4-stamp
cd "$WORK" || exit 2

# ---- The kits ------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> [<line>...]: $WORK/kits/<name>/kit, the mock's kit/ with its verify lists dropped
  local d="$WORK/kits/$1/kit" src="$CORE/tests/mocks/$2/kit" l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$src/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$src/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
WSF=$(mkkit wsf workspace "VERIFY_STAMP=$STAMP_REL" 'REPO_CONFIG=.wskit/local.conf') || exit 2
WEBF=$(mkkit webf web "VERIFY_STAMP=$STAMP_REL") || exit 2
WEB0=$(mkkit web0 web "VERIFY_STAMP=$STAMP_REL") || exit 2   # no kit_config_file: for agent-verify's R7 run
WEB="$CORE/tests/mocks/web/kit/adapter.conf"                    # the web mock as it is: kit_config_file undefined
fns=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f kit_config_file kit_test_globs' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" 2>&1); frc=$?
out=$fns; rc=$frc; code "declare -f takes both functions from the workspace mock" 0
printf '\n%s\n' "$fns" >> "${WEBF%/*}/adapter.sh"

# vstub: the only fast step (EXTRA_FAST_CMD). It records what it was run with, and prints test evidence.
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> %q\necho "vstub $*: 3 passed"\n' "$VLOG" > "$WORK/bin/vstub"
chmod +x "$WORK/bin/vstub"

# ---- The roots: a web repo, and a workspace; each has two config files and the same values ---------------------------
# The first file sets CT_VALUE and EXTRA_FAST_CMD to live-first; the later file (later wins) to live-local, and alone
# sets SPECS_DIR=alt-specs. The approved copy of the later file says copy-local and sets no SPECS_DIR.
first_lines() { printf '%s\n' 'CT_VALUE=live-first' 'EXTRA_FAST_CMD=vstub live-first'; }
later_lines() { printf '%s\n' 'CT_VALUE=live-local' 'EXTRA_FAST_CMD=vstub live-local' 'SPECS_DIR=alt-specs'; }
mkdir -p "$WORK/approved/dir" || exit 2
COPY="$WORK/approved/local.conf"
printf '%s\n' 'CT_VALUE=copy-local' 'EXTRA_FAST_CMD=vstub copy-local' > "$COPY"

R="$WORK/web"; new_git "$R" main; mkdir -p "$R/.kit" "$R/.agent" "$R/docs/specs/dflt-spec" "$R/alt-specs/alt-spec"
first_lines > "$R/.kit/mock.conf"
git -C "$R" add .kit/mock.conf; git -C "$R" commit -qm config
later_lines > "$R/.agent/mock.local.conf"
printf '%s\n' 'CT_VALUE=rel-copy' > "$R/.agent/rel-copy.conf"

W="$WORK/ws"; mkdir -p "$W/.wskit" "$W/.agent" "$W/specs/dflt-spec" "$W/alt-specs/alt-spec"; new_git "$W/src/a" main
first_lines > "$W/.wskit/kit.conf"
later_lines > "$W/.wskit/local.conf"
printf '%s\n' 'CT_VALUE=rel-copy' > "$W/.agent/rel-copy.conf"

# ---- Helpers -------------------------------------------------------------------------------------------------------
answer() { printf '%s\t%s\t%s\t%s\n' "$@" > "$TRUST"; }  # answer <role> <path> <exit> <print> [...]: MOCK_CONFIG_TRUST
export MOCK_CONFIG_TRUST="$TRUST"; answer config /nowhere 3 -
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
src() {  # src <adapter> <dir> <body> [args...]: <body> in one child bash in <dir>, with the core's libraries sourced
  local a=$1 d=$2 body=$3; shift 3
  out=$(cd "$d" && KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    warn() { :; }; . "$CORE_LIB/verify/config.sh" || exit 99
    '"$body" _ "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$body" "$rc" "$out"; fi
  return 0
}
cli() {  # cli <adapter> <dir> <command...>: a core CLI by path in <dir>; colours stripped in $out
  local a=$1 d=$2 raw; shift 2
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
VRAN=""
avf() {  # avf <adapter> <dir> <stamp>: agent-verify fast; VRAN is what vstub ran with; the stamp is removed first
  rm -f "$VLOG" "$3"
  cli "$1" "$2" "$AV" fast
  VRAN=$(cat "$VLOG" 2>/dev/null)
}
nonzero() { if [[ "$rc" != 0 ]]; then ok; else bad "$1 (exit 0, wanted nonzero)"; fi; }
names() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
nofile() { if [[ -e "$2" ]]; then out="found $2"; bad "$1"; else ok; fi; }
isfile() { if [[ -s "$2" ]]; then ok; else out="no file $2"; bad "$1"; fi; }
calls() { cat "$CALLS" 2>/dev/null; }

# ---- The cases, for one mock ---------------------------------------------------------------------------------------
cases() {  # cases <label> <adapter> <root> <first file> <later file> <default specs dir>
  local m=$1 a=$2 root=$3 f1=$4 f2=$5 dspecs=$6 stamp="$3/$STAMP_REL" kind p want
  # exit 3: the live file, as 0.3.2 reads it (R5)
  answer config "$f2" 3 -
  src "$a" "$root" 'cfg_get "$1" CT_VALUE' "$root"
  code "$m exit 3: cfg_get runs" 0; eq "$m exit 3: cfg_get reads the live file" "$out" live-local
  src "$a" "$root" 'av_load_config "$1"; printf "%s" "${CT_VALUE:-}"' "$root"
  eq "$m exit 3: av_load_config reads the live file" "$out" live-local
  src "$a" "$root" 'kc_trust "$1" config; printf "rc=%s\nread=%s\n" "$?" "$KC_READ"' "$f2"
  eq "$m exit 3: kc_trust returns 0, KC_READ the file itself" "$out" "rc=0"$'\n'"read=$f2"
  avf "$a" "$root" "$stamp"
  code "$m exit 3: agent-verify fast passes" 0; has "$m exit 3: and says so" 'VERIFY fast: PASS'
  eq "$m exit 3: agent-verify runs the live file's EXTRA_FAST_CMD" "$VRAN" live-local
  isfile "$m exit 3: and writes the stamp" "$stamp"
  cli "$a" "$root" "$KST"
  code "$m exit 3: kit-status runs" 0; has "$m exit 3: kit-status reads SPECS_DIR from the live file" 'Specs with no status file: alt-spec'

  # exit 0: the approved copy, not the live file (R2)
  answer config "$f2" 0 "$COPY"
  src "$a" "$root" 'cfg_get "$1" CT_VALUE' "$root"
  code "$m exit 0: cfg_get runs" 0; eq "$m exit 0: cfg_get reads the approved copy" "$out" copy-local
  src "$a" "$root" 'config_files "$1"' "$root"
  eq "$m exit 0: config_files prints the copy in the file's place" "$out" "$f1"$'\n'"$COPY"
  src "$a" "$root" 'av_load_config "$1"; printf "%s" "${CT_VALUE:-}"' "$root"
  eq "$m exit 0: av_load_config reads the approved copy" "$out" copy-local
  src "$a" "$root" 'kc_trust "$1" config; printf "rc=%s\nread=%s\n" "$?" "$KC_READ"' "$f2"
  eq "$m exit 0: kc_trust returns 0, KC_READ the copy" "$out" "rc=0"$'\n'"read=$COPY"
  avf "$a" "$root" "$stamp"
  code "$m exit 0: agent-verify fast passes" 0
  eq "$m exit 0: agent-verify runs the copy's EXTRA_FAST_CMD" "$VRAN" copy-local
  isfile "$m exit 0: and writes the stamp" "$stamp"
  # R11: an environment variable still wins over the copy
  src "$a" "$root" 'CT_VALUE=from-env cfg_get "$1" CT_VALUE' "$root"
  eq "$m exit 0: the environment wins in cfg_get (R11)" "$out" from-env
  src "$a" "$root" 'export CT_VALUE=from-env; av_load_config "$1"; printf "%s" "${CT_VALUE:-}"' "$root"
  eq "$m exit 0: the environment wins in av_load_config (R11)" "$out" from-env

  # exit 1: nothing from that file, so the earlier file's value stands (R3)
  answer config "$f2" 1 -
  src "$a" "$root" 'cfg_get "$1" CT_VALUE' "$root"
  code "$m exit 1: cfg_get runs" 0; eq "$m exit 1: cfg_get reads nothing from the file; the earlier file's value stands" "$out" live-first
  src "$a" "$root" 'config_files "$1"' "$root"
  eq "$m exit 1: config_files leaves the file out" "$out" "$f1"
  src "$a" "$root" 'av_load_config "$1"; printf "%s" "${CT_VALUE:-}"' "$root"
  eq "$m exit 1: av_load_config reads nothing from the file" "$out" live-first
  src "$a" "$root" 'kc_trust "$1" config; printf "rc=%s\nread=%s\n" "$?" "$KC_READ"' "$f2"
  eq "$m exit 1: kc_trust returns 0, KC_READ empty" "$out" "rc=0"$'\n'"read="
  src "$a" "$root" 'CT_VALUE=from-env cfg_get "$1" CT_VALUE' "$root"
  eq "$m exit 1: the environment still wins in cfg_get (R11)" "$out" from-env
  avf "$a" "$root" "$stamp"
  code "$m exit 1: agent-verify fast passes" 0
  eq "$m exit 1: agent-verify runs the earlier file's EXTRA_FAST_CMD" "$VRAN" live-first

  # exit 2: agent-verify refuses with the kit's line before any step; every other reader reads nothing (R4)
  want="local.conf not approved: run wsctl approve"
  answer config "$f2" 2 "$want"
  avf "$a" "$root" "$stamp"
  code "$m exit 2: agent-verify fast exits 1" 1
  has "$m exit 2: agent-verify prints the kit's line" "^${want}\$"
  hasnt "$m exit 2: agent-verify prints no step line" '▶'
  hasnt "$m exit 2: and no summary line" 'VERIFY fast'
  eq "$m exit 2: no step ran" "$VRAN" ""
  nofile "$m exit 2: no stamp is written" "$stamp"
  src "$a" "$root" 'cfg_get "$1" CT_VALUE' "$root"
  code "$m exit 2: cfg_get runs" 0; eq "$m exit 2: cfg_get reads nothing from the file" "$out" live-first
  src "$a" "$root" 'cfg_get "$1" SPECS_DIR' "$root"
  eq "$m exit 2: a SPECS_DIR set only in that file doesn't apply in cfg_get" "$out" ""
  src "$a" "$root" 'kc_trust "$1" config; printf "rc=%s\nread=%s\n" "$?" "$KC_READ"' "$f2"
  eq "$m exit 2: kc_trust returns 0, KC_READ empty" "$out" "rc=0"$'\n'"read="
  src "$a" "$root" 'kc_trust_prime "$1"; printf "rc=%s\nline=%s\n" "$?" "$KC_TRUST_UNAPPROVED"' "$root"
  eq "$m exit 2: kc_trust_prime returns 0, KC_TRUST_UNAPPROVED the kit's line" "$out" "rc=0"$'\n'"line=$want"
  cli "$a" "$root" "$KST"
  code "$m exit 2: kit-status runs" 0
  has "$m exit 2: kit-status reads SPECS_DIR from nothing there: the default ($dspecs)" 'Specs with no status file: dflt-spec'
  hasnt "$m exit 2: not the unapproved file's SPECS_DIR" 'alt-spec'

  # refusals: a crash, exit 5, and exit 0 printing a missing path, a directory or a relative path (R6)
  for kind in kill 5 missing dir relative; do
    case $kind in
      kill|5) answer config "$f2" "$kind" - ;;
      missing) answer config "$f2" 0 "$WORK/approved/missing.conf" ;;
      dir) answer config "$f2" 0 "$WORK/approved/dir" ;;
      relative) answer config "$f2" 0 .agent/rel-copy.conf ;;
    esac
    p="$m refusal ($kind)"
    src "$a" "$root" 'v=$(cfg_get "$1" CT_VALUE); printf "rc=%s\nvalue=%s\n" "$?" "$v"' "$root"
    eq "$p: cfg_get prints nothing and returns 2" "$out" "rc=2"$'\n'"value="
    src "$a" "$root" 'kc_trust "$1" config; printf "rc=%s\n" "$?"; [[ -n "$KC_TRUST_WHY" ]] && echo why=set' "$f2"
    eq "$p: kc_trust returns 2 with KC_TRUST_WHY set" "$out" "rc=2"$'\n'"why=set"
    src "$a" "$root" 'kc_trust_prime "$1"; printf "rc=%s\nwhy=%s\n" "$?" "$KC_TRUST_WHY"' "$root"
    has "$p: kc_trust_prime returns 2" '^rc=2$'; names "$p: KC_TRUST_WHY names the file" "$f2"
    avf "$a" "$root" "$stamp"
    code "$p: agent-verify fast exits 1" 1
    names "$p: agent-verify names the file" "$f2"; names "$p: agent-verify names kit_config_file" kit_config_file
    hasnt "$p: agent-verify prints no step line" '▶'
    eq "$p: no step ran" "$VRAN" ""
    nofile "$p: no stamp is written" "$stamp"
    cli "$a" "$root" "$KST"
    nonzero "$p: kit-status refuses"; names "$p: kit-status names the file" "$f2"; names "$p: kit-status names kit_config_file" kit_config_file
    cli "$a" "$root" "$HW" status
    nonzero "$p: hawthorne refuses"; names "$p: hawthorne names the file" "$f2"; names "$p: hawthorne names kit_config_file" kit_config_file
    cli "$a" "$root" "$MB" status t4-campaign
    nonzero "$p: moab status refuses"; names "$p: moab names the file" "$f2"; names "$p: moab names kit_config_file" kit_config_file
  done

  # R9: one call per (path, role) per process, across several reads
  answer config "$f2" 0 "$COPY"
  want="kit_config_file $f1 config"$'\n'"kit_config_file $f2 config"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" src "$a" "$root" 'kc_trust_prime "$1" || exit 7
    a=$(cfg_get "$1" CT_VALUE); b=$(cfg_get "$1" EXTRA_FAST_CMD); cfg_get "$1" CT_VALUE >/dev/null
    config_files "$1" >/dev/null; kc_trust "$2" config; av_load_config "$1"
    printf "%s|%s|%s\n" "$a" "$b" "$CT_VALUE"' "$root" "$f2"
  eq "$m R9: primed, every read in the process gets the copy" "$out" 'copy-local|vstub copy-local|copy-local'
  out=$(calls); eq "$m R9: primed, one call per file, in order" "$out" "$want"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" src "$a" "$root" 'cfg_get "$1" CT_VALUE; cfg_get "$1" EXTRA_FAST_CMD; cfg_get "$1" CT_VALUE
    av_load_config "$1"; printf "%s\n" "$CT_VALUE"' "$root"
  eq "$m R9: not primed, reads in one process get the copy" "$out" $'copy-local\nvstub copy-local\ncopy-local\ncopy-local'
  out=$(calls); eq "$m R9: not primed, still one call per file" "$out" "$want"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" cli "$a" "$root" "$KST"
  code "$m R9: kit-status runs" 0
  out=$(calls); eq "$m R9: kit-status asks once per file" "$out" "$want"
  rm -f "$CALLS" "$VLOG"
  MOCK_CALL_LOG="$CALLS" cli "$a" "$root" "$AV" fast
  code "$m R9: agent-verify fast passes" 0
  out=$(calls); eq "$m R9: agent-verify asks once per file" "$out" "$want"
  rm -f "$CALLS"
}

cases web "$WEBF" "$R" "$R/.kit/mock.conf" "$R/.agent/mock.local.conf" docs/specs
cases workspace "$WSF" "$W" "$W/.wskit/kit.conf" "$W/.wskit/local.conf" specs

# ---- R9: two roots holding the same relative config path: separate calls, separate answers -------------------------
two_roots() {  # two_roots <label> <adapter> <relative config path>
  local m=$1 a=$2 c=$3 r1="$WORK/two-$1/one" r2="$WORK/two-$1/two" want
  mkdir -p "${r1}/${c%/*}" "${r2}/${c%/*}" || exit 2
  printf '%s\n' 'CT_VALUE=one-live' > "$r1/$c"; printf '%s\n' 'CT_VALUE=two-live' > "$r2/$c"
  printf '%s\n' 'CT_VALUE=one-copy' > "$WORK/approved/one-$m.conf"
  answer config "$r1/$c" 0 "$WORK/approved/one-$m.conf" config "$r2/$c" 3 -
  rm -f "$CALLS"
  # Each root is read in this process first, then in a $(...) that finds the answer cached.
  MOCK_CALL_LOG="$CALLS" src "$a" "$WORK" 'cfg_get "$1" CT_VALUE >/dev/null; printf "%s|" "$(cfg_get "$1" CT_VALUE)"
    cfg_get "$2" CT_VALUE >/dev/null; printf "%s|" "$(cfg_get "$2" CT_VALUE)"; cfg_get "$1" CT_VALUE' "$r1" "$r2"
  eq "$m two roots: each root's file gets its own answer" "$out" 'one-copy|two-live|one-copy'
  want="kit_config_file $r1/$c config"$'\n'"kit_config_file $r2/$c config"
  out=$(calls); eq "$m two roots: one call for each root's file" "$out" "$want"
  rm -f "$CALLS"
  MOCK_CALL_LOG="$CALLS" src "$a" "$WORK" 'cfg_get "$2" CT_VALUE; cfg_get "$1" CT_VALUE; cfg_get "$2" CT_VALUE' "$r1" "$r2"
  eq "$m two roots: asked the other way round, the same answers" "$out" $'two-live\none-copy\ntwo-live'
  rm -f "$CALLS"
}
two_roots web "$WEBF" .kit/mock.conf
two_roots workspace "$WSF" .wskit/kit.conf

# ---- R7: kit_config_file undefined (the web mock as it is): nothing is asked, and reads are 0.3.2's ---------------
answer '*' '*' kill -
rm -f "$CALLS"
export MOCK_CALL_LOG="$CALLS"
src "$WEB" "$R" 'cfg_get "$1" CT_VALUE' "$R"
code "undefined: cfg_get runs" 0; eq "undefined: cfg_get reads the live files" "$out" live-local
src "$WEB" "$R" 'config_files "$1"' "$R"
eq "undefined: config_files lists the files themselves" "$out" "$R/.kit/mock.conf"$'\n'"$R/.agent/mock.local.conf"
src "$WEB" "$R" 'av_load_config "$1"; printf "%s" "${CT_VALUE:-}"' "$R"
eq "undefined: av_load_config reads the live files" "$out" live-local
src "$WEB" "$R" 'kc_trust "$1" config; printf "rc=%s\nread=%s\n" "$?" "$KC_READ"; kc_trust_prime "$2"; printf "prime=%s\n" "$?"' \
  "$R/.agent/mock.local.conf" "$R"
eq "undefined: kc_trust reads the file itself, and kc_trust_prime returns 0" "$out" "rc=0"$'\n'"read=$R/.agent/mock.local.conf"$'\n'"prime=0"
cli "$WEB" "$R" "$KST"
code "undefined: kit-status runs" 0; has "undefined: kit-status reads SPECS_DIR from the live file" 'Specs with no status file: alt-spec'
avf "$WEB0" "$R" "$R/$STAMP_REL"
code "undefined: agent-verify fast passes" 0
eq "undefined: agent-verify runs the live file's EXTRA_FAST_CMD" "$VRAN" live-local
isfile "undefined: and writes the stamp" "$R/$STAMP_REL"
nofile "undefined: kit_config_file is never called (the call log stays empty)" "$CALLS"
unset MOCK_CALL_LOG

finish
