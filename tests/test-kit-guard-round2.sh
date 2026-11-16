#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters, child-bash bodies and literal commands
# core-hooks T13 (core-hooks D-6, core-verify D-5): the round-2 review's N1-N4 in both guards (the shell guard,
# hooks/kit-guard-bash.sh, R31a; the run guard, hooks/hawthorne-guard.sh and kit-info forbidden's entry, R31b), and
# cfg_get (lib/common.sh) reading config lines as av_load_config/av_cfg_value (lib/verify/config.sh) do. Both mocks.
# (N1) A `)` ends the cd form only when it closes the subshell the cd opened: `$(...)`, `(echo hi)`, a quoted `)` and
#      a `(cd ../.. && ls)` later on don't, so the action script after them still refuses.
# (N2) Only a later cd that can leave the directory ends the cd form: `cd sub`, `cd .` and `cd ./sub` stay inside, on
#      one line or several. `cd /…`, `cd ~`, `cd -`, `cd ..` and a bare `cd` leave (controls).
# (N3) A script in a `( … )` or `{ …; }` group after the cd refuses in both guards; `{ …; }` with the cwd inside
#      ACTIONS_DIR refuses in the shell guard (the run guard reads the text alone, R31b, so it has no cwd form).
# (N4) A shell's -c with an unquoted word is code, not a script name: `bash -c ls` and `sh -c pwd` from inside
#      ACTIONS_DIR and `cd <dir> && bash -c ls` pass. `bash --norc 01-x.sh` and `bash -x 01-x.sh` still refuse.
# (G3) The controls of the earlier round stay allowed: `(cd <dir> && ls) && bash tools/build.sh` and friends.
# (CFG) cfg_get and av_load_config agree on `export KEY=v`, `KEY="a # b"`, `KEY='x'`, `KEY=v   # note` and trailing
#      space, for BASE_BRANCH, PROTECTED_TESTS and friends (the r5 shape); a later file wins; an environment variable
#      still wins; a `$(...)` or backtick value is kept as text and never run.
# Every command lives in this file (written with the file tools, R46) and is only handed to the hooks as text; none is
# ever run. Synthetic data only: scripts that echo a word. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export CORE_LIB="$CORE/lib"
HOOK="$CORE/hooks/kit-guard-bash.sh"
RGUARD="$CORE/hooks/hawthorne-guard.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
LABEL='running a user action script'
# The guards read these from the environment, and cfg_get lets an environment variable win: keep the caller's out.
unset DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS PROTECTED_TESTS VENDORED_PATHS IDENTIFIER_PATTERNS \
  CFGT_SUBST CFGT_SQHASH CFGT_IND CFGT_HOME
cd "$WORK" || exit 2
NL=$'\n'

# ---- Driving the hooks (the harness of test-kit-guard-forms.sh, copied) --------------------------------------------
A="$WEB_A" PCWD="$WORK" hrc=0 sout="" KN=""
hook() {  # hook <dir> <raw stdin>: the shell guard; stderr in $out, stdout in $sout, exit in $hrc
  ( cd "$1" && printf '%s' "$2" | env KIT_ADAPTER="$A" "$HOOK" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ hook <<< %s\nexit %s\n%s\n%s\n' "$2" "$hrc" "$out" "$sout"; fi
  return 0
}
bpay() {  # bpay <command> <cwd>: the PreToolUse payload Claude Code sends for Bash
  jq -n --arg c "$1" --arg cwd "$2" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}'
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
try() {  # try <label> <exit code> <command> [cwd]: the shell guard's answer; a block names the action-script rule
  local d=${4:-$PCWD}
  hook "$d" "$(bpay "$3" "$d")"; hcode "$1: $3 (cwd ${d#"$WORK"/})" "$2"
  if [[ "$2" == 2 && "$hrc" == 2 ]]; then
    if [[ "$out" == "Blocked by $KN guard: running a user action script"* ]]; then ok
    else bad "$1: the message starts 'Blocked by $KN guard: running a user action script': $3"; fi
  fi
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
nothas() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not name: $2)"; else ok; fi; }

rguard() {  # rguard <command> <cwd>: the run guard on a Bash payload; its stderr and exit=<code> in $out
  out=$(jq -cn --arg c "$1" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | ( cd "$2" && env KIT_ADAPTER="$A" "$RGUARD" ) 2>&1; echo "exit=$?")
  if (( SHOW )); then printf '\n$ run guard <<< %s\n%s\n' "$1" "$out"; fi
  return 0
}
rtry() {  # rtry <label> <exit code> <command> <cwd>
  rguard "$3" "$4"
  if [[ "$out" == *"exit=$2" ]]; then ok; else bad "$1 (run guard, wanted exit $2): $3"; fi
  if [[ "$2" == 2 ]]; then hasf "$1: the run guard names the entry: $3" "a run never does this: ${LABEL}"
  else nothas "$1: the run guard doesn't name the entry: $3" "$LABEL"; fi
}
ENTRIES=""
listed() {  # listed <command>: does the entry kit-info forbidden lists under LABEL match some line of <command>?
  local l ere line
  while IFS= read -r l; do
    [[ "$l" == *"	${LABEL}	"* ]] || continue
    ere=${l#*	"${LABEL}"	}
    while IFS= read -r line || [[ -n "$line" ]]; do [[ "$line" =~ $ere ]] && return 0; done <<<"$1"
  done <<<"$ENTRIES"
  return 1
}
ftry() {  # ftry <label> <1 listed | 0 not> <command>
  local got=0
  listed "$3" && got=1
  if [[ "$got" == "$2" ]]; then ok
  elif [[ "$2" == 1 ]]; then out="$3"; bad "$1: kit-info forbidden's entry matches: $3"
  else out="$3"; bad "$1: kit-info forbidden's entry must not match: $3"; fi
}
all3() {  # all3 <label> <exit code> <one-line command>: the shell guard, the run guard and kit-info forbidden agree
  try "$1 [shell guard]" "$2" "$3" "$R"
  rtry "$1 [run guard]" "$2" "$3" "$R"
  ftry "$1 [kit-info forbidden]" "$(( $2 == 2 ? 1 : 0 ))" "$3"
}

# ==== The guard cases both mocks share ==============================================================================
# cases <tag>: needs A, KN, R (a kit-enabled repo on a task branch), AD (this mock's ACTIONS_DIR) and INSIDE (dirs
# inside this mock's ACTIONS_DIR to use as the payload's cwd).
cases() {
  local tag=$1 s d
  PCWD=$R
  mkdir -p "$R/$AD/sub" "$R/tools"
  for d in "$R/$AD" "$R/$AD/sub"; do printf '#!/bin/sh\necho synthetic\n' >"$d/01-x.sh"; done
  printf '#!/bin/sh\necho synthetic\n' >"$R/tools/build.sh"
  ENTRIES=$(cd "$R" && env KIT_ADAPTER="$A" kit-info forbidden 2>&1); rc=$?
  out=$ENTRIES; code "$tag: kit-info forbidden lists cleanly" 0

  # ---- N1: only the cd's own subshell closing ends the cd form ----
  for s in "cd $AD && echo \$(date) && bash 01-x.sh" \
           "cd $AD && chmod +x \$(ls *.sh) && ./01-x.sh" \
           "cd $AD && (echo hi) && bash 01-x.sh" \
           "cd $AD && echo \"a)\" && bash 01-x.sh" \
           "cd $AD && echo \")\" && bash 01-x.sh" \
           "cd $AD && ls && (cd ../.. && ls) && bash 01-x.sh"; do
    all3 "$tag N1: a ')' that isn't the cd's own subshell closing" 2 "$s"
  done

  # ---- N2: a later cd that stays inside doesn't end the cd form ----
  for s in "cd $AD && cd sub && bash 01-x.sh" \
           "cd $AD && cd . && bash 01-x.sh" \
           "cd $AD && cd ./sub && bash 01-x.sh"; do
    all3 "$tag N2: a later relative cd stays inside" 2 "$s"
  done
  s="cd $AD${NL}cd sub${NL}./01-x.sh"
  try "$tag N2 multi-line: a later relative cd stays inside [shell guard]" 2 "$s" "$R"
  rtry "$tag N2 multi-line: a later relative cd stays inside [run guard]" 2 "$s" "$R"

  # ---- N3: a script in a ( ) or { } group after the cd, or with the cwd inside ----
  for s in "cd $AD && (bash 01-x.sh)" "cd $AD && { bash 01-x.sh; }"; do
    all3 "$tag N3: a script in a group after the cd" 2 "$s"
  done
  for d in "${INSIDE[@]}"; do
    for s in '{ bash 01-x.sh; }' '{ ./01-x.sh; }'; do
      try "$tag N3 cwd inside: a script in a { } group" 2 "$s" "$d"
    done
  done

  # ---- N4: a shell's -c with an unquoted word is code, not a script name ----
  all3 "$tag N4: cd, then a shell's -c with an unquoted word" 0 "cd $AD && bash -c ls"
  for d in "${INSIDE[@]}"; do
    for s in 'bash -c ls' 'sh -c pwd'; do
      try "$tag N4 cwd inside: a shell's -c with an unquoted word" 0 "$s" "$d"
      rtry "$tag N4 cwd inside: a shell's -c with an unquoted word" 0 "$s" "$d"
    done
    for s in 'bash --norc 01-x.sh' 'bash -x 01-x.sh'; do
      try "$tag N4 cwd inside: a shell's option without c, then the script, still refuses" 2 "$s" "$d"
    done
  done

  # ---- Controls: G3's cases, and the later cds that can leave the directory ----
  all3 "$tag control G3: the cd's own subshell has ended" 0 "(cd $AD && ls) && bash tools/build.sh"
  all3 "$tag control G3: a later cd .. leaves the directory" 0 "cd $AD && ls && cd ../.. && bash tools/build.sh"
  all3 "$tag control: the cd form with a read only" 0 "cd $AD && ls"
  for s in "cd $AD && ls && cd $R && bash tools/build.sh" \
           "cd $AD && ls && cd ~ && bash tools/build.sh" \
           "cd $AD && ls && cd - && bash tools/build.sh" \
           "cd $AD && ls && cd && bash tools/build.sh"; do
    all3 "$tag control N2: a later cd that can leave ends the cd form" 0 "$s"
  done
  s="cd $AD${NL}ls${NL}cd ../..${NL}bash tools/build.sh"
  try "$tag control N2 multi-line: cd .. leaves [shell guard]" 0 "$s" "$R"
  rtry "$tag control N2 multi-line: cd .. leaves [run guard]" 0 "$s" "$R"
  all3 "$tag control: the subshell's own script still refuses" 2 "(cd $AD && bash 01-x.sh) && bash tools/build.sh"
}

# ==== The web mock: one repo ========================================================================================
REPO="$WORK/web/repo"
new_git "$REPO" main
mkdir -p "$REPO/.kit"; printf 'BASE_BRANCH=main\n' >"$REPO/.kit/mock.conf"
git -C "$REPO" add .kit/mock.conf; git -C "$REPO" commit -qm kit; git -C "$REPO" checkout -q -b task/t13
A="$WEB_A" KN=mock-web-kit R="$REPO" AD=.agent/actions
INSIDE=("$REPO/.agent/actions" "$REPO/.agent/actions/sub")
cases web

# ==== The workspace mock: several repos under src/, config at the workspace root ===================================
W="$WORK/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; git -C "$W/src/a" checkout -q -b task/t13
A="$WS_A" KN=mock-workspace-kit R="$W/src/a" AD=.agent/for-you
INSIDE=("$W/src/a/.agent/for-you" "$W/.agent/for-you")
mkdir -p "$W/$AD"; printf '#!/bin/sh\necho synthetic\n' >"$W/$AD/01-x.sh"
cases ws

# ==== CFG: cfg_get parses as av_load_config does (core-verify D-5) ==================================================
D='$' BT='`'
# drv <adapter> <root> <KEY> [VAR=value...]: av_load_config's value for KEY, in a child bash, as the driver loads it.
drv() {
  local a=$1 root=$2 key=$3; shift 3
  out=$(cd "$root" && env "$@" KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    warn() { :; }; . "$CORE_LIB/verify/config.sh" || exit 99
    av_load_config "$1" >/dev/null 2>&1; printf "%s" "${!2:-}"' _ "$root" "$key" 2>&1); rc=$?
}
# cfg <adapter> <root> <KEY> [VAR=value...]: cfg_get's value for KEY, in a child bash, as a hook loads it.
cfg() {
  local a=$1 root=$2 key=$3; shift 3
  out=$(cd "$root" && env "$@" KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    cfg_get "$1" "$2"' _ "$root" "$key" 2>&1); rc=$?
}
agree() {  # agree <tag> <adapter> <root> <KEY> <wanted> [VAR=value...]: the driver and cfg_get both give <wanted>
  local tag=$1 a=$2 root=$3 key=$4 want=$5 dv cv; shift 5
  drv "$a" "$root" "$key" "$@"; dv=$out; code "$tag: av_load_config runs for $key" 0
  eq "$tag: av_load_config's $key" "$dv" "$want"
  cfg "$a" "$root" "$key" "$@"; cv=$out; code "$tag: cfg_get runs for $key" 0
  eq "$tag: cfg_get's $key is the driver's" "$cv" "$dv"
  eq "$tag: cfg_get's $key" "$cv" "$want"
}
# The config lines, each key in one of the shapes D-1 allows. Written to the mock's first REPO_CONFIG file.
cfg_lines() {
  printf '%s\n' \
    '# synthetic config' \
    'export BASE_BRANCH=develop' \
    'export PROTECTED_TESTS="checks/*.t"' \
    'VENDORED_PATHS="vendor/a # b"' \
    "SPECS_DIR='docs/x'" \
    'LOCAL_DB_HOSTS=db.local   # note' \
    'IDENTIFIER_PATTERNS=pat-one   ' \
    "CFGT_SQHASH='x # y'   # z" \
    '  export   CFGT_IND=ind' \
    "CFGT_SUBST=${D}(touch PWNED-a) ${BT}touch PWNED-b${BT} # c" \
    "CFGT_HOME=${D}HOME/x"
}
cfg_cases() {  # cfg_cases <tag> <adapter> <root> <config file>
  local tag=$1 a=$2 root=$3 f=$4 pw
  cfg_lines >"$root/$f"
  agree "$tag CFG export KEY=v" "$a" "$root" BASE_BRANCH develop
  agree "$tag CFG export KEY=\"v\" (the r5 shape)" "$a" "$root" PROTECTED_TESTS 'checks/*.t'
  agree "$tag CFG KEY=\"a # b\": the # inside quotes is kept" "$a" "$root" VENDORED_PATHS 'vendor/a # b'
  agree "$tag CFG KEY='x'" "$a" "$root" SPECS_DIR docs/x
  agree "$tag CFG KEY=v   # note" "$a" "$root" LOCAL_DB_HOSTS db.local
  agree "$tag CFG KEY=v and trailing spaces" "$a" "$root" IDENTIFIER_PATTERNS pat-one
  agree "$tag CFG KEY='x # y'   # z" "$a" "$root" CFGT_SQHASH 'x # y'
  agree "$tag CFG indented export with extra spaces" "$a" "$root" CFGT_IND ind
  agree "$tag CFG a \$(...) and backtick value is text" "$a" "$root" CFGT_SUBST "${D}(touch PWNED-a) ${BT}touch PWNED-b${BT}"
  agree "$tag CFG \$HOME isn't expanded" "$a" "$root" CFGT_HOME "${D}HOME/x"
  pw=$(find "$WORK" -name 'PWNED*' 2>/dev/null)
  eq "$tag CFG: nothing in a config value ran" "$pw" ""
  # An environment variable still wins, in both.
  agree "$tag CFG the environment wins over export" "$a" "$root" BASE_BRANCH from-env BASE_BRANCH=from-env
  agree "$tag CFG the environment wins over a quoted value" "$a" "$root" PROTECTED_TESTS 'env/*.t' 'PROTECTED_TESTS=env/*.t'
}

# web: .kit/mock.conf, then .agent/mock.local.conf (later wins)
CR="$WORK/cfg-web"; new_git "$CR" develop; mkdir -p "$CR/.kit" "$CR/.agent"
git -C "$CR" checkout -q -b feat
cfg_cases web "$WEB_A" "$CR" .kit/mock.conf
printf '%s\n' 'export BASE_BRANCH=from-local   # later file' >"$CR/.agent/mock.local.conf"
agree "web CFG a later file's export line wins" "$WEB_A" "$CR" BASE_BRANCH from-local
rm -f "$CR/.agent/mock.local.conf"
# The gate's base: base_branch reads the export line (a fresh process, nothing exported).
out=$(cd "$CR" && KIT_ADAPTER="$WEB_A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
  base_branch "$1"' _ "$CR" 2>&1); rc=$?
code "web CFG base_branch runs" 0; eq "web CFG base_branch reads the export line" "$out" develop

# workspace: .wskit/kit.conf at the workspace root
CW="$WORK/cfg-ws"; mkdir -p "$CW/.wskit"; new_git "$CW/src/a" develop
cfg_cases ws "$WS_A" "$CW" .wskit/kit.conf
out=$(cd "$CW/src/a" && KIT_ADAPTER="$WS_A" bash -c '. "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
  base_branch "$1" "$2"' _ "$CW/src/a" "$CW" 2>&1); rc=$?
code "ws CFG base_branch runs" 0; eq "ws CFG base_branch reads the workspace root's export line" "$out" develop

finish
