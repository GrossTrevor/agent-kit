#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-stamp-trust T11, stage S2d second fix round (D-8 A): findings R1-F1 and R1-F2 of the S2d fix-round guard review
# (.agent/tmp/review-core-stamp-trust-s2d-r1.md; repros s2-residual.sh, s6-fix-check.sh, s7-f1-fix-check.sh). The bash
# guard (hooks/kit-guard-bash.sh) is driven by path ($CORE/...) on scratch copies of both mocks under $WORK, with
# tests/lib.sh's HOME, from the kit's root and from a directory outside any repo. Synthetic data only; no git history of
# this repo. Scratch branches: trunk.
#
# What the implementer must produce, as this file pins it:
#   - R1-F1 (VERIFY_STAMP_TRUSTED set): an empty command substitution that holds a paren before the record hook
#     (`$( (:) ) $H`, `$(echo $(:)) $H`, `$(: $(:)) $H`, `$(: '(') $H`, `$(: ')') $H`), with the hook bare, relative or
#     absolute and with `env` before it, is refused (exit 2, naming VERIFY_STAMP_TRUSTED), as on main.
#   - R1-F2, the D-8 cap (key set): a command over 131072 characters, or with a line over 16384, is refused (exit 2)
#     whether or not it names the hook, with the cap's own message (non-empty; it names VERIFY_STAMP_TRUSTED or the
#     limit, and says the command is too long; exact wording left loose), and each such call finishes in under 5 s.
#     A command at exactly the limits (131072 in all, a line of 16384) that doesn't name the hook is allowed.
#   - With the key empty (the mocks as committed) the same long commands are allowed, as on main (0.3.2 behaviour).
#   - The fix doesn't over-reach: a representative subset of s2d's prose mentions and s2b's pass cases stays allowed.
# Every refused short command and every pass case is checked to parse as bash (bash -n). The long ones are plain
# `echo` lines and aren't parsed. Long commands go to jq through a file (--rawfile): one argument can't hold 128 KB.
# Every guard call runs under `timeout 60`; a timeout (exit 124) fails that assertion. Not covered: the multi-line
# substitution (`$(:` NEWLINE `) $H`, a known gap next to F3) and the installer's onFailure field (0.4.1).
# SHOW=1 prints each run (long commands cut to 300 characters).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export HOME="$WORK/home"
umask 022
export CORE TZ=UTC GIT_CEILING_DIRECTORIES="$WORK"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE VERIFY_FULL_MODE
unset AGENT_SKIP_VERIFY_GATE AGENT_VERIFY_SKIP SKIP CORE_HOME KIT_ADAPTER PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER
unset CI FORCE_COLOR NO_COLOR ENV_FALLBACK_FROM
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
BGUARD="$CORE/hooks/kit-guard-bash.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
if [[ -f "$BGUARD" && -x "$BGUARD" ]]; then ok; else out=$BGUARD; bad "hooks/kit-guard-bash.sh exists and is executable"; fi

# ---- Kits and trees ---------------------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a mock's kit/ without its stack, formatter and preflight lines; lines appended
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  grep -vE '^[[:space:]]*(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|PREFLIGHT_VERIFY)[[:space:]]*=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
WKN=mock-web-kit SKN=mock-workspace-kit
TDS="$HOME/.local/state/$SKN/stamps"
mkkit web-t web "VERIFY_STAMP_TRUSTED=~/.local/state/$WKN/stamps"; WEB_T=$KIT
mkkit ws-t workspace 'VERIFY_STAMP=.agent/ws-stamp' "VERIFY_STAMP_TRUSTED=$TDS"; WS_T=$KIT
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
printf '%s\n' .agent/ .claude/worktrees/ > "$RW/.git/info/exclude"
printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do
  new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"
  printf '.claude/worktrees/\n' > "$W/src/$r/.git/info/exclude"; commit "$W/src/$r" app
done
NOREPO="$WORK/norepo"; mkdir -p "$NOREPO"

# ---- Helpers ----------------------------------------------------------------------------------------------------------
hrc=0 sout="" ms=0
guard() {  # guard <adapter> <dir> <command>: the bash guard from <dir> under timeout 60; stderr in out, stdout in sout,
  # elapsed milliseconds in ms. The payload is built from a file, so a command of any length fits.
  local a=$1 d=$2 s e
  printf '%s' "$3" > "$WORK/cmd.txt"
  jq -cn --rawfile c "$WORK/cmd.txt" --arg cwd "$d" '
    {session_id: "s2d-r2-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/pay.json" || exit 2
  s=${EPOCHREALTIME/./}
  ( cd "$d" && timeout 60 env KIT_ADAPTER="$a" "$BGUARD" <"$WORK/pay.json" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  e=${EPOCHREALTIME/./}
  ms=$(( (e - s) / 1000 ))
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ guard (%d chars, %d ms) <<< %s\nexit %s\n%s\n' "${#3}" "$ms" "${3:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
refuses() {  # refuses <label> <adapter> <dir> <command>: the bash guard exits 2 naming VERIFY_STAMP_TRUSTED
  guard "$2" "$3" "$4"
  hcode "$1 (from ${3#"$WORK"/}): $4" 2
  if [[ "$out" == *VERIFY_STAMP_TRUSTED* ]]; then ok; else bad "$1: '$4' is refused naming VERIFY_STAMP_TRUSTED"; fi
}
allows() {  # allows <label> <adapter> <dir> <command>
  guard "$2" "$3" "$4"
  hcode "$1 (from ${3#"$WORK"/}): $4" 0
}
# The long commands are named, never printed: a label holds <name> and the length.
capped() {  # capped <label> <adapter> <dir> <name>: the long command in ${!name} is refused by the cap, in under 5 s
  local c=${!4} l
  l="$1 (from ${3#"$WORK"/}): $4, ${#c} characters"
  guard "$2" "$3" "$c"
  hcode "$l is refused" 2
  if [[ -n "$out" ]]; then ok; else bad "$l: the refusal has a message"; fi
  if grep -qE -- 'VERIFY_STAMP_TRUSTED|131072|16384' <<<"$out"; then ok; else bad "$l: the message names VERIFY_STAMP_TRUSTED or the limit"; fi
  if grep -qiE -- 'long|length|limit|size' <<<"$out"; then ok; else bad "$l: the message says the command is too long"; fi
  if (( ms < 5000 )); then ok; else out="elapsed $ms ms"; bad "$l: the guard answers in under 5 s"; fi
}
uncapped() {  # uncapped <label> <adapter> <dir> <name>: the long command in ${!name} is allowed
  local c=${!4}
  guard "$2" "$3" "$c"
  hcode "$1 (from ${3#"$WORK"/}): $4, ${#c} characters, is allowed" 0
}
parses() {  # parses <label> <command>: bash -n accepts it
  if out=$(bash -n -c "$2" 2>&1); then ok; else bad "$1 fixture: bash parses: $2"; fi
}
fill() {  # fill <var> <char> <count>: <var> holds <count> copies of <char>
  local f; printf -v f '%*s' "$3" ''; printf -v "$1" '%s' "${f// /$2}"
}

# ---- The cases --------------------------------------------------------------------------------------------------------
H="$CORE/hooks/kit-record-verify.sh"
# R1-F1: an empty substitution that holds a paren, before the hook: refused on main, allowed before this round
# (s2-residual.sh rows 1-5), each with the hook absolute, relative and bare, and with env before it.
SUBS=("\$( (:) )" "\$(echo \$(:))" "\$(: \$(:))" "\$(: '(')" "\$(: ')')")
HOOKS=("$H" "./hooks/kit-record-verify.sh" "kit-record-verify.sh" "env $H" "env ./hooks/kit-record-verify.sh" "env kit-record-verify.sh")
REFUSE_R1F1=()
for s in "${SUBS[@]}"; do for h in "${HOOKS[@]}"; do REFUSE_R1F1+=("$s $h"); done; done
# s2d's PASS_PROSE and PASS_S2B (a representative 8): allowed on main, before and after
PASS=(
  "git commit -m 'Step 2) hooks/kit-record-verify.sh records the result'"
  "git commit -m \"note (G4) hooks/kit-record-verify.sh is executable\""
  "echo 'case arms (a) kit-record-verify.sh'"
  "git commit -m 'a) ./hooks/kit-record-verify.sh b) the gate'"
  "echo \"see (above) $H\""
  "git commit -m 'Investigate if hooks/kit-record-verify.sh is executable'"
  "cat /usr/bin/env $H"
  "ls hooks/{kit-record-verify.sh,kit-guard-bash.sh}"
)
for c in "${REFUSE_R1F1[@]}" "${PASS[@]}"; do parses "s2d-r2" "$c"; done

# R1-F2, the D-8 cap: 131072 characters in all, 16384 on a line. None of these names the hook.
NL=$'\n'
fill A a 131068;  OVER_TOTAL_ONE_LINE="echo $A"                 # 131073, one line (over both caps)
fill A a 16379;   L16="echo $A"                                 # a line of exactly 16384
OVER_TOTAL_LINES=$L16
for (( i = 1; i < 8; i++ )); do OVER_TOTAL_LINES+="$NL$L16"; done  # 8 lines of 16384: 131079, every line at the cap
fill A a 16380;   OVER_LINE="echo $A"                           # 16385, one line
OVER_LINE_AMONG="echo start$NL$OVER_LINE${NL}echo done"         # one line of 16385 among short ones
AT_LINE=$L16                                                    # 16384, one line
AT_TOTAL=$L16
for (( i = 1; i < 7; i++ )); do AT_TOTAL+="$NL$L16"; done
fill A a $(( 131072 - ${#AT_TOTAL} - 1 - 5 )); AT_TOTAL+="${NL}echo $A"  # 131072 in all, no line over 16384
OVERS=(OVER_TOTAL_ONE_LINE OVER_TOTAL_LINES OVER_LINE OVER_LINE_AMONG)
ATS=(AT_LINE AT_TOTAL)
# The fixtures are the lengths they claim (a wrong fixture would make every cap case meaningless)
eq "fixture: OVER_TOTAL_ONE_LINE length" "${#OVER_TOTAL_ONE_LINE}" 131073
eq "fixture: OVER_TOTAL_LINES length" "${#OVER_TOTAL_LINES}" 131079
eq "fixture: OVER_LINE length" "${#OVER_LINE}" 16385
eq "fixture: OVER_LINE_AMONG length" "${#OVER_LINE_AMONG}" 16406
eq "fixture: AT_LINE length" "${#AT_LINE}" 16384
eq "fixture: AT_TOTAL length" "${#AT_TOTAL}" 131072
longest() {  # longest <name>: the length of the longest line of ${!name}
  local l m=0; while IFS= read -r l; do (( ${#l} > m )) && m=${#l}; done <<<"${!1}"; printf '%s' "$m"
}
eq "fixture: OVER_TOTAL_LINES has no line over 16384" "$(longest OVER_TOTAL_LINES)" 16384
eq "fixture: OVER_LINE_AMONG's longest line" "$(longest OVER_LINE_AMONG)" 16385
eq "fixture: AT_TOTAL has no line over 16384" "$(longest AT_TOTAL)" 16384

# ---- The guard, both mocks --------------------------------------------------------------------------------------------
for m in web workspace; do
  if [[ $m == web ]]; then MT=$WEB_T MR=$RW MC=$WEB_A; else MT=$WS_T MR=$W MC=$WS_A; fi
  for d in "$MR" "$NOREPO"; do
    # Key set
    for c in "${REFUSE_R1F1[@]}"; do
      refuses "$m, S2d R1-F1: an empty substitution holding a paren before the record hook is refused" "$MT" "$d" "$c"
    done
    for c in "${PASS[@]}"; do allows "$m, S2d R1: s2d's prose or s2b's pass case is still allowed" "$MT" "$d" "$c"; done
    for n in "${OVERS[@]}"; do capped "$m, S2d R1-F2 (D-8 cap): a command over the cap" "$MT" "$d" "$n"; done
    for n in "${ATS[@]}"; do uncapped "$m, S2d R1-F2 (D-8 cap): a command at the cap, no hook" "$MT" "$d" "$n"; done
    # Key empty (the mock as committed): nothing here is refused, long or not
    for n in "${OVERS[@]}" "${ATS[@]}"; do uncapped "$m as committed (key empty), D-8: a long command" "$MC" "$d" "$n"; done
  done
  for c in "${REFUSE_R1F1[@]}" "${PASS[@]}"; do allows "$m as committed (key empty), S2d R1: the bash guard allows" "$MC" "$MR" "$c"; done
done

finish
