#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal command text: nothing may expand
# core-stamp-trust T4 (R3, R4, R5, R6, R13, R14's hook side, R27): hooks/kit-record-verify.sh, the PostToolUse (Bash)
# hook that records a bare verify pass in the trusted stamp, and lib/kit-common.sh's kit_trusted_stamp_file and
# kit_trusted_stamp_write. Payloads go to the hook by path on stdin, as Claude Code sends them, on scratch copies of
# both mocks with VERIFY_STAMP_TRUSTED pointed at a directory under $WORK, outside every scratch repo. The in-checkout
# stamp is written by kit_stamp_write (as verify writes it on a pass), and the stub verify output goes in
# .tool_response.stdout.
#
# The payload, quoted from plan.md, "Settled", "The payload (tasks.md T1's probe, done at planning)": "Claude Code's
# hooks reference (code.claude.com, "PostToolUse input" and "PostToolUse decision control", read 2026-11-26) says:
#   - Bash's `tool_response` is an object with `stdout`, `stderr`, `interrupted` and `isImage`;
#   - PostToolUse runs after a call that succeeded. For a failed call that still reaches PostToolUse (from managed
#     settings), `tool_response` is the error text, as a string;
#   - `tool_input` has `command`, `description`, `timeout` and `run_in_background`;
#   - hook commands run unsandboxed.
#   So the hook reads `.tool_response.stdout`, and records nothing when `tool_response` isn't an object, when
#   `interrupted` is true, or when `run_in_background` is true."
# Also from "Settled": "names the mode" (R4) is a whole-word match of the mode that ran in the last line, which must
# match VERIFY_PASS_REGEX (the workspace mock prints `ws-verify quick: OK`). The pass line here is bin/agent-verify's
# own (lib/verify/run.sh: `VERIFY <mode>: PASS (<n> steps)  logs: <dir>`), and a skip prints `SKIPPED BY CONFIG: <x>`.
#
# The file name (R6, design.md §1): <VERIFY_STAMP_TRUSTED>/<sha256 of KS_ROOT>, read here as the sha256 of the path's
# bytes with nothing added (printf '%s' "$KS_ROOT" | sha256sum). It holds the fingerprint and one newline; the
# directory is created mode 0700 (umask 022 here, so a plain mkdir would give 0755). The hook always exits 0.
#
# The cases (plan.md T4):
#   - bare `fast`, `full --all`, `fast -v` (and `fast -v --all`), each with leading and trailing blanks, record, on
#     both mocks; so does a run from a subdirectory (the scope root's file). The directory is made when missing;
#   - R5 as a table through the hook, on both mocks: wrappers and operators, an unknown word after the mode, a
#     failing run, the other mode's pass line, a SKIPPED BY line, the pass line not last, `paths`, `diff`, an echo of
#     a pass line, a fingerprint unlike the in-checkout stamp's, no in-checkout stamp, a string tool_response,
#     interrupted and run_in_background; and [PROPERTY] R5 over 30 seeded wrapped commands per mock (RANDOM=<seed>);
#   - ANSI colour around the pass line still records;
#   - the workspace mock's `ws-verify quick|release` record at the workspace root (from it and from a repo in it), and
#     a linked worktree gets its own file (a workspace repo's, and a web repo's);
#   - the key empty: nothing records, exit 0 even with lib/common.sh unloadable (a scratch core copy), and a logging
#     jq shim first on PATH is never called; with the key set it isn't called for a non-verify command (R13);
#   - R14: jq missing, git missing, a library that won't load and bad JSON on a bare verify: nothing, exit 0;
#   - an existing trusted file is replaced atomically (a new inode), and no `*.tmp.*` is left;
#   - the two functions called directly, and the `~/` form of the key.
# Synthetic data only; every tree is built under $WORK. Needs no git history of this repo. Scratch branches: trunk.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
umask 022
HOOK="$CORE/hooks/kit-record-verify.sh"
export CORE
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED AGENT_VERIFY_SKIP SKIP CORE_HOME
cd "$WORK" || exit 2
REALJQ=$(command -v jq) || { echo "jq is needed to build the payloads" >&2; exit 2; }

if [[ -f "$HOOK" && -x "$HOOK" ]]; then ok; else out=$HOOK; bad "hooks/kit-record-verify.sh exists and is executable"; fi

# ---- Kits, trees and helpers ---------------------------------------------------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock kit, with lines appended; its adapter in KIT
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -r "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
TW="$WORK/trusted-web" TWS="$WORK/trusted-ws" TH="$HOME/trusted-home"
mkkit web-t web "VERIFY_STAMP_TRUSTED=$TW"; WEB_T=$KIT
mkkit web-off web; WEB_OFF=$KIT
mkkit web-home web 'VERIFY_STAMP_TRUSTED=~/trusted-home'; WEB_HOME=$KIT
mkkit ws-t workspace 'VERIFY_STAMP=.agent/ws-stamp' "VERIFY_STAMP_TRUSTED=$TWS"; WS_T=$KIT

commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
RW="$WORK/web/repo"
new_git "$RW" trunk; mkdir -p "$RW/.kit" "$RW/src"
printf 'SPECS_DIR=docs/specs\n' > "$RW/.kit/mock.conf"; printf 'export const one = 1;\n' > "$RW/src/app.js"; commit "$RW" kit
W="$WORK/ws/root"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for r in a b; do new_git "$W/src/$r" trunk; printf 'export const %s = 1;\n' "$r" > "$W/src/$r/app.js"; commit "$W/src/$r" app; done
PLAIN="$WORK/plain"; new_git "$PLAIN" trunk; printf 'x\n' > "$PLAIN/app.js"; commit "$PLAIN" app

# libs <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook loads them.
libs() {
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE/lib/adapter.sh" || exit 99; . "$CORE/lib/common.sh" || exit 99; . "$CORE/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
# falsy <label>: the last run said no (not 0), and not because a function or a library was missing.
falsy() { if (( rc != 0 && rc != 99 && rc != 126 && rc != 127 )); then ok; else bad "$1 (exit $rc, wanted a no)"; fi; }
sha() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }
fp_of() { libs "$1" 'kit_scope_fingerprint "$1"' "$2"; }
stamp() {  # stamp <adapter> <dir>: the in-checkout stamp, through the writer verify uses
  libs "$1" 'kit_stamp_write "$1"' "$2" || { out="kit_stamp_write $2 failed"; bad "the in-checkout stamp is written for $2"; }
}
stamp_path() { libs "$1" 'kit_stamp_file "$1"' "$2"; }

# The payload Claude Code sends after a Bash call ("Settled", quoted above). payload <cwd> <command> <stdout> [<jq>]:
# the last argument is a jq filter applied to the whole object, to vary one field.
payload() {
  "$REALJQ" -n --arg cwd "$1" --arg c "$2" --arg o "$3" '
    {session_id: "t4-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PostToolUse", tool_name: "Bash",
     tool_input: {command: $c, description: "synthetic", timeout: 600000, run_in_background: false},
     tool_response: {stdout: $o, stderr: "", interrupted: false, isImage: false},
     tool_use_id: "toolu_t4_synthetic"} | '"${4:-.}"
}
H=$HOOK hrc=0
hook() {  # hook <adapter> <dir> <raw stdin> [VAR=value...]: run $H by path from <dir>; stderr and stdout in out
  local a=$1 d=$2 in=$3 sf fp=""; shift 3
  if [[ "$in" == *@FP@* ]]; then
    if sf=$(stamp_path "$a" "$d" 2>/dev/null) && [[ -f "$sf" ]]; then fp=$(<"$sf"); fi
    in=${in//@FP@/$fp}
  fi
  ( cd "$d" && printf '%s' "$in" | env KIT_ADAPTER="$a" "$@" "$H" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err")$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n' "${in:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else bad "$1 (exit $hrc, wanted $2)"; fi; }
holds() {  # holds <label> <file> <fingerprint>: the file is exactly the fingerprint and one newline
  if [[ -f "$2" ]] && cmp -s "$2" <(printf '%s\n' "$3"); then ok
  else out="$2: $(ls -la "${2%/*}" 2>&1; od -c "$2" 2>&1 | head -n 6)"; bad "$1 (wanted $2 holding $3 and a newline)"; fi
}
recorded() {  # recorded <label> <trusted dir> <scope root> <fingerprint>
  hcode "$1: exit 0" 0
  holds "$1: records <dir>/<sha256 of the scope root>" "$2/$(sha "$3")" "$4"
}
none() {  # none <label> <trusted dir>: exit 0 and no file in the trusted directory
  local l
  hcode "$1: exit 0" 0
  l=$(find "$2" -type f 2>/dev/null)
  if [[ -z "$l" ]]; then ok; else out=$l; bad "$1: records nothing"; fi
}
mode700() { local m; m=$(stat -c %a "$2" 2>/dev/null) || m="(missing)"; eq "$1: the directory is mode 0700" "$m" 700; }
notmp() {
  local l; l=$(find "$2" -name '*.tmp.*' 2>/dev/null)
  if [[ -z "$l" ]]; then ok; else out=$l; bad "$1: no *.tmp.* file is left"; fi
}
written_since() {  # written_since <label> <marker>: no file under $WORK is newer than <marker> (the hook's own logs aside)
  local l; l=$(find "$WORK" -type f -newer "$2" ! -path "$WORK/hook.out" ! -path "$WORK/hook.err" ! -path "$WORK/jq.log" 2>/dev/null)
  if [[ -z "$l" ]]; then ok; else out=$l; bad "$1: writes nothing anywhere"; fi
}

# Stub verify output, as bin/agent-verify and the workspace mock's verify print it.
# A pass prints the fingerprint it stamped directly before its summary (core-stamp-trust D-5 A). @FP@ stands for it:
# hook() puts in what the in-checkout stamp of its directory holds, as agent-verify prints the one it wrote.
web_pass() { printf '▶ lint  ok\n▶ unit tests  ok\nfingerprint: @FP@\nVERIFY %s: PASS (2 steps)  logs: .agent/logs\n' "$1"; }
web_fail() { printf '▶ lint  ok\n▶ unit tests  FAILED\nVERIFY %s: FAIL — unit tests (log: .agent/logs/x.log)\n' "$1"; }
ws_pass() { printf 'make %s ... ok\nfingerprint: @FP@\nws-verify %s: OK\n' "$1" "$1"; }
ws_fail() { printf 'make %s ... error 2\nws-verify %s: FAILED\n' "$1" "$1"; }

# ==== The two functions, called directly ============================================================================
SH_RW=$(sha "$RW")
run libs "$WEB_T" 'kit_trusted_stamp_file "$1"' "$RW"; code "kit_trusted_stamp_file with the key set" 0
eq "kit_trusted_stamp_file prints <VERIFY_STAMP_TRUSTED>/<sha256 of the scope root>" "$out" "$TW/$SH_RW"
run libs "$WEB_T" 'kit_trusted_stamp_file "$1"' "$RW/src"
eq "kit_trusted_stamp_file from a subdirectory names the scope root's file" "$out" "$TW/$SH_RW"
run libs "$WEB_HOME" 'kit_trusted_stamp_file "$1"' "$RW"
eq "kit_trusted_stamp_file expands a ~/ key against HOME" "$out" "$TH/$SH_RW"
run libs "$WEB_OFF" 'kit_trusted_stamp_file "$1"' "$RW"; falsy "kit_trusted_stamp_file with the key empty returns 1"
eq "and prints nothing" "$out" ""
run libs "$WEB_T" 'kit_trusted_stamp_file "$1"' "$PLAIN"; falsy "kit_trusted_stamp_file where the kit isn't on: no"
eq "and prints nothing" "$out" ""
FP_RW=$(fp_of "$WEB_T" "$RW")
if [[ "$FP_RW" =~ ^[0-9a-f]{64}$ ]]; then ok; else out=$FP_RW; bad "the web repo has a fingerprint"; fi
rm -rf "$TW"
run libs "$WEB_T" 'kit_trusted_stamp_write "$1"' "$RW"; code "kit_trusted_stamp_write with the key set" 0
holds "kit_trusted_stamp_write writes the scope's fingerprint and a newline" "$TW/$SH_RW" "$FP_RW"
mode700 "kit_trusted_stamp_write makes the missing directory" "$TW"; notmp "kit_trusted_stamp_write" "$TW"
rm -rf "$TW"; touch "$WORK/mark"
run libs "$WEB_OFF" 'kit_trusted_stamp_write "$1"' "$RW"; falsy "kit_trusted_stamp_write with the key empty returns 1"
written_since "kit_trusted_stamp_write with the key empty" "$WORK/mark"
run libs "$WEB_T" 'kit_trusted_stamp_write "$1"' "$PLAIN"; falsy "kit_trusted_stamp_write where the kit isn't on: no"
none "kit_trusted_stamp_write where the kit isn't on" "$TW"

# ==== One mock's cases: the bare forms, R5's table and its property, the strip ======================================
# suite <tag>: needs A (adapter), R (the cwd, a checkout root), T (its trusted dir), VC, FAST, FULL, PASS and FAIL
# (functions printing verify output for a mode) and SRCF (a source file in the scope).
suite() {
  local tag=$1 fp stf c m i last bare body; local -a forms modes cmds
  stamp "$A" "$R"; fp=$(fp_of "$A" "$R"); stf=$(stamp_path "$A" "$R")
  if [[ -f "$stf" ]]; then ok; else out=$stf; bad "$tag: the in-checkout stamp exists"; fi

  # R3: bare, with leading and trailing blanks; the output ends with blank lines (the last non-empty line counts).
  forms=("  $VC $FAST  " $'\t'"$VC $FULL --all " " $VC $FAST -v"$'\t' "$VC $FAST -v --all")
  modes=("$FAST" "$FULL" "$FAST" "$FAST")
  for i in "${!forms[@]}"; do
    rm -rf "$T"
    hook "$A" "$R" "$(payload "$R" "${forms[$i]}" "$("$PASS" "${modes[$i]}")"$'\n\n')"
    recorded "$tag: bare '${forms[$i]}' records" "$T" "$R" "$fp"
    (( i == 0 )) && mode700 "$tag: the hook makes the missing directory" "$T"
  done
  rm -rf "$T"; mkdir -p "$R/sub"
  hook "$A" "$R/sub" "$(payload "$R/sub" "$VC $FAST" "$("$PASS" "$FAST")")"
  recorded "$tag: a bare run from a subdirectory records the scope root's file" "$T" "$R" "$fp"
  rmdir "$R/sub"

  # R5: wrapped, chained or redirected, with a passing output; then each output that mustn't count.
  bare="$VC $FAST"; last=$("$PASS" "$FAST" | tail -n 1)
  cmds=("$bare | cat" "cd $R && $bare" "$bare; true" "$bare || true" "$bare &" "FOO=1 $bare" "bash -c '$bare'"
        "($bare)" "$bare > log" "$bare"$'\n'"true" "$bare extra" "$bare --force" "echo $bare" "echo '$last'")
  for c in "${cmds[@]}"; do
    rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$c" "$("$PASS" "$FAST")")"; none "$tag R5: '$c' doesn't record" "$T"
  done
  for m in paths diff; do
    rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$VC $m" "$("$PASS" "$m")")"; none "$tag R5: '$VC $m' doesn't record" "$T"
  done
  local -a outs=("$("$FAIL" "$FAST")" "$("$PASS" "$FULL")" "warnings:"$'\n'"  ! SKIPPED BY CONFIG: lint"$'\n'"$("$PASS" "$FAST")"
                 "$("$PASS" "$FAST")"$'\n'"one more line" "$("$PASS" "${FAST}x")" "")
  local -a why=("a failing run" "the other mode's pass line" "a SKIPPED BY line" "the pass line not last"
                "the mode only as part of a word" "no output")
  for i in "${!outs[@]}"; do
    rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$bare" "${outs[$i]}")"; none "$tag R4: ${why[$i]} doesn't record" "$T"
  done
  body=$(<"$SRCF"); printf 'changed after verify\n' >> "$SRCF"
  rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$bare" "$("$PASS" "$FAST")")"
  none "$tag R4: a fingerprint unlike the in-checkout stamp's doesn't record" "$T"
  printf '%s\n' "$body" > "$SRCF"
  rm -f "$stf"; rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$bare" "$("$PASS" "$FAST")")"
  none "$tag R4: no in-checkout stamp doesn't record" "$T"
  stamp "$A" "$R"
  rm -rf "$T"; hook "$A" "$R" "$("$REALJQ" -c --arg s "$("$PASS" "$FAST")" '.tool_response = $s' <<<"$(payload "$R" "$bare" "")")"
  none "$tag: a string tool_response (a failed call) doesn't record" "$T"
  rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$bare" "$("$PASS" "$FAST")" '.tool_response.interrupted = true')"
  none "$tag: interrupted: true doesn't record" "$T"
  rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$bare" "$("$PASS" "$FAST")" '.tool_input.run_in_background = true')"
  none "$tag: run_in_background: true doesn't record" "$T"
  # The control: the same bare payload, unchanged, still records after all that.
  rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$bare" "$("$PASS" "$FAST")")"
  recorded "$tag: the unchanged bare payload records (control)" "$T" "$R" "$fp"

  # The strip: colour codes around the pass line.
  rm -rf "$T"
  hook "$A" "$R" "$(payload "$R" "$bare" "$(printf '\033[2m▶ lint\033[0m  ok\nfingerprint: @FP@\n\033[1;32m%s\033[0m\n' "$last")")"
  recorded "$tag: ANSI colour around the pass line still records" "$T" "$R" "$fp"
}

# prop <tag> <seed> <n>: [PROPERTY] R5: a bare command with any wrapper, operator or extra word around it records nothing.
prop() {
  local tag=$1 n=$3 i p s c; local -a pre suf fl
  pre=("" "cd $R && " "FOO=1 " "env " "time " "nice " "command " "exec " "sudo " "( " "{ " "bash -c '" "! " "true; "
       "true && " "false || " "echo x | " "nohup " "./" "x" "\\")
  suf=("" " | cat" " | tee log" "; true" " || true" " && true" " &" " > log" " 2>&1" " >> log" " < /dev/null" " )"
       "; }" "'" " # c" " extra" " --all x" " -vv" " --verbose" " $FAST" "x" $'\n'"true" " &&" " |" " 2>/dev/null"
       " &>log")
  fl=("" " --all" " -v" " -v --all")
  RANDOM=$2
  for (( i = 0; i < n; i++ )); do
    p=${pre[RANDOM % ${#pre[@]}]}; s=${suf[RANDOM % ${#suf[@]}]}
    [[ -n "$p$s" ]] || s=" | cat"
    c="$p$VC $FAST${fl[RANDOM % ${#fl[@]}]}$s"
    rm -rf "$T"; hook "$A" "$R" "$(payload "$R" "$c" "$("$PASS" "$FAST")")"
    none "$tag R5 property (seed $2, case $i): '$c' doesn't record" "$T"
  done
}

A=$WEB_T R=$RW T=$TW VC=mock-verify FAST=fast FULL=full PASS=web_pass FAIL=web_fail SRCF="$RW/src/app.js"
suite web; prop web 4242 30
A=$WS_T R=$W T=$TWS VC=ws-verify FAST=quick FULL=release PASS=ws_pass FAIL=ws_fail SRCF="$W/src/a/app.js"
suite workspace; prop workspace 1717 30
# Cross-checks on the mode names: the web kit's line doesn't pass the workspace kit's regex.
stamp "$WS_T" "$W"; rm -rf "$TWS"
hook "$WS_T" "$W" "$(payload "$W" "ws-verify quick" "$(web_pass quick)")"
none "workspace: a line that doesn't match VERIFY_PASS_REGEX doesn't record" "$TWS"

# ==== The workspace root, and linked worktrees ======================================================================
FP_W=$(fp_of "$WS_T" "$W"); SH_W=$(sha "$W")
for m in quick release; do
  rm -rf "$TWS"; hook "$WS_T" "$W" "$(payload "$W" "ws-verify $m" "$(ws_pass "$m")")"
  recorded "workspace: 'ws-verify $m' at the workspace root records there" "$TWS" "$W" "$FP_W"
  rm -rf "$TWS"; hook "$WS_T" "$W/src/a" "$(payload "$W/src/a" "ws-verify $m" "$(ws_pass "$m")")"
  recorded "workspace: 'ws-verify $m' in a repo of the workspace records at the workspace root" "$TWS" "$W" "$FP_W"
done
WWT="$W/src/a/.claude/worktrees/wt"; git -C "$W/src/a" worktree add -q -b t4-wt "$WWT"
stamp "$WS_T" "$W"; FP_W=$(fp_of "$WS_T" "$W")
rm -rf "$TWS"; hook "$WS_T" "$W" "$(payload "$W" "ws-verify quick" "$(ws_pass quick)")"
recorded "workspace: the root records with a worktree present" "$TWS" "$W" "$FP_W"
stamp "$WS_T" "$WWT"; FP_WWT=$(fp_of "$WS_T" "$WWT")
hook "$WS_T" "$WWT" "$(payload "$WWT" "ws-verify quick" "$(ws_pass quick)")"
recorded "workspace: a repo's linked worktree gets its own file" "$TWS" "$WWT" "$FP_WWT"
holds "workspace: the root's file is still there, unchanged" "$TWS/$SH_W" "$FP_W"
n=$(find "$TWS" -type f | wc -l); eq "workspace: two files, one per checkout" "$n" 2

WT="$RW/.claude/worktrees/wt"; git -C "$RW" worktree add -q -b t4-wt "$WT"
stamp "$WEB_T" "$RW"; FP_RW=$(fp_of "$WEB_T" "$RW")
rm -rf "$TW"; hook "$WEB_T" "$RW" "$(payload "$RW" "mock-verify fast" "$(web_pass fast)")"
recorded "web: the repo records with a worktree present" "$TW" "$RW" "$FP_RW"
stamp "$WEB_T" "$WT"; FP_WT=$(fp_of "$WEB_T" "$WT")
hook "$WEB_T" "$WT" "$(payload "$WT" "mock-verify fast" "$(web_pass fast)")"
recorded "web: a repo's linked worktree gets its own file" "$TW" "$WT" "$FP_WT"
holds "web: the repo's file is still there, unchanged" "$TW/$SH_RW" "$FP_RW"

# ==== Where the kit isn't on, and the ~/ key =========================================================================
rm -rf "$TW"; hook "$WEB_T" "$PLAIN" "$(payload "$PLAIN" "mock-verify fast" "$(web_pass fast)")"
none "a repo the kit isn't on in records nothing" "$TW"
mkdir -p "$WORK/norepo"; hook "$WEB_T" "$WORK/norepo" "$(payload "$WORK/norepo" "mock-verify fast" "$(web_pass fast)")"
none "a directory outside every repo records nothing" "$TW"
rm -rf "$TH"; stamp "$WEB_HOME" "$RW"
hook "$WEB_HOME" "$RW" "$(payload "$RW" "mock-verify fast" "$(web_pass fast)")"
recorded "a ~/ key records under HOME" "$TH" "$RW" "$FP_RW"; mode700 "a ~/ key" "$TH"

# ==== The key empty, and R13 =========================================================================================
for c in nocommon nokitcommon; do mkdir -p "$WORK/core-$c"; cp -r "$CORE/hooks" "$CORE/lib" "$CORE/VERSION" "$WORK/core-$c/"; done
printf 'return 1\n' > "$WORK/core-nocommon/lib/common.sh"
rm -f "$WORK/core-nokitcommon/lib/kit-common.sh"
stamp "$WEB_OFF" "$RW"; BARE_RW=$(payload "$RW" "mock-verify fast" "$(web_pass fast)")
rm -rf "$TW" "$TH"; touch "$WORK/mark"
hook "$WEB_OFF" "$RW" "$BARE_RW"; hcode "key empty: a bare verify exits 0" 0
written_since "key empty: a bare verify records nothing" "$WORK/mark"
H="$WORK/core-nocommon/hooks/kit-record-verify.sh"
hook "$WEB_OFF" "$RW" "$BARE_RW"; hcode "key empty: exit 0 even when lib/common.sh can't load" 0
hook "$WEB_OFF" "$RW" "$(payload "$RW" "ls -la" $'a\nb')"; hcode "key empty, lib/common.sh broken: a non-verify command exits 0" 0
written_since "key empty, lib/common.sh broken" "$WORK/mark"
H=$HOOK

SHIM="$WORK/shim"; JQLOG="$WORK/jq.log"; mkdir -p "$SHIM"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> %q\nexec %q "$@"\n' "$JQLOG" "$REALJQ" > "$SHIM/jq"; chmod +x "$SHIM/jq"
jqcalls() { if [[ -f "$JQLOG" ]]; then cat "$JQLOG"; fi; }
rm -f "$JQLOG"; hook "$WEB_OFF" "$RW" "$(payload "$RW" "ls -la" $'a\nb')" PATH="$SHIM:$PATH"
hcode "R13, key empty: a non-verify command exits 0" 0; eq "R13, key empty: jq is never called for a non-verify command" "$(jqcalls)" ""
rm -f "$JQLOG"; hook "$WEB_OFF" "$RW" "$BARE_RW" PATH="$SHIM:$PATH"
eq "R13, key empty: jq isn't called even for a bare verify (exit at once)" "$(jqcalls)" ""
stamp "$WEB_T" "$RW"
for c in "ls -la" "git status" "cat mock-verify.log" "npm test -- fast"; do
  rm -f "$JQLOG"; rm -rf "$TW"; hook "$WEB_T" "$RW" "$(payload "$RW" "$c" "$(web_pass fast)")" PATH="$SHIM:$PATH"
  hcode "R13, key set: '$c' exits 0" 0; eq "R13, key set: jq is never called for '$c'" "$(jqcalls)" ""
  none "R13, key set: '$c'" "$TW"
done
rm -f "$JQLOG"; rm -rf "$TW"; hook "$WEB_T" "$RW" "$BARE_RW" PATH="$SHIM:$PATH"
recorded "R13, key set: a bare verify with the shim first on PATH records" "$TW" "$RW" "$FP_RW"
if [[ -s "$JQLOG" ]]; then ok; else out="(no calls)"; bad "R13 control: the shim is the jq the hook finds for a bare verify"; fi

# ==== R14: the hook can't run, on a bare verify =====================================================================
NOJQ="$WORK/path-nojq" NOGIT="$WORK/path-nogit"
mkpath() {  # mkpath <dir> <tool>: a PATH directory of symlinks to everything on PATH but <tool>
  local d f n; local -a ds fs; local -A seen=()
  mkdir -p "$1"; IFS=: read -ra ds <<<"$PATH"
  for d in "${ds[@]}"; do
    [[ -d "$d" ]] || continue
    fs=()
    for f in "$d"/*; do
      n=${f##*/}
      [[ "$n" == "$2" || -n "${seen[$n]:-}" || -d "$f" || ! -x "$f" ]] && continue
      seen[$n]=1; fs+=("$f")
    done
    (( ${#fs[@]} == 0 )) || ln -s -t "$1" "${fs[@]}"
  done
}
mkpath "$NOJQ" jq; mkpath "$NOGIT" git
run env PATH="$NOJQ" bash -c 'command -v jq || echo none'; eq "jq is hidden in the jq-less PATH" "$out" none
run env PATH="$NOGIT" bash -c 'command -v git || echo none'; eq "git is hidden in the git-less PATH" "$out" none
stamp "$WEB_T" "$RW"
rm -rf "$TW"; hook "$WEB_T" "$RW" "$BARE_RW" PATH="$NOJQ"; none "R14: jq missing" "$TW"
rm -rf "$TW"; hook "$WEB_T" "$RW" "$BARE_RW" PATH="$NOGIT"; none "R14: git missing" "$TW"
H="$WORK/core-nocommon/hooks/kit-record-verify.sh"
rm -rf "$TW"; hook "$WEB_T" "$RW" "$BARE_RW"; none "R14: lib/common.sh won't load" "$TW"
H="$WORK/core-nokitcommon/hooks/kit-record-verify.sh"
rm -rf "$TW"; hook "$WEB_T" "$RW" "$BARE_RW"; none "R14: lib/kit-common.sh missing" "$TW"
H=$HOOK
rm -rf "$TW"; hook "$WEB_T" "$RW" "${BARE_RW:0:$(( ${#BARE_RW} - 40 ))}"; none "R14: truncated JSON for a bare verify" "$TW"
rm -rf "$TW"; hook "$WEB_T" "$RW" 'mock-verify fast VERIFY fast: PASS (2 steps)'; none "R14: not JSON at all" "$TW"
rm -rf "$TW"; hook "$WEB_T" "$RW" "$BARE_RW"
recorded "R14 control: the same payload, with everything there, records" "$TW" "$RW" "$FP_RW"

# ==== R6: an existing trusted file is replaced atomically ===========================================================
STALE=$(printf 'f%.0s' {1..64})
rm -rf "$TW"; mkdir -m 700 "$TW"; printf '%s\n' "$STALE" > "$TW/$SH_RW"; ino=$(stat -c %i "$TW/$SH_RW")
hook "$WEB_T" "$RW" "$BARE_RW"
recorded "R6: an existing (stale) trusted file is replaced" "$TW" "$RW" "$FP_RW"
ino2=$(stat -c %i "$TW/$SH_RW" 2>/dev/null) || ino2=""
if [[ -n "$ino2" && "$ino2" != "$ino" ]]; then ok; else out="inode before $ino, after $ino2"; bad "R6: replaced by a rename (a new inode), not rewritten in place"; fi
notmp "R6: the replacement" "$TW"
n=$(find "$TW" -mindepth 1 | wc -l); eq "R6: the directory holds only the one file" "$n" 1

finish
