#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command text handed to the guard, never run
# shellcheck disable=SC2088  # a literal ~/ is command text: nothing may expand it here
# shellcheck disable=SC2034  # the G-3 fixtures are read by name (${!name})
# core-0-6-2 T6 (tasks.md T5; R11-R14, design.md §2 G-2, G-3, G-5, G-8): the shell guard, hooks/kit-guard-bash.sh,
# driven by path ($CORE/...) as Claude Code drives a PreToolUse Bash hook, on scratch copies of both mocks under $WORK,
# with tests/lib.sh's HOME, from the kit's repo and from a directory outside any repo. Every case is on both sides.
#
# What the implementer must produce, as this file pins it:
#   G-2 (R11), VERIFY_STAMP_TRUSTED set: the record-hook rule refuses (exit 2, naming VERIFY_STAMP_TRUSTED)
#     - ADAPTER.md's "Known gaps (0.4.1)" wrapper spellings: the S2c re-review's list
#       (docs/proposals/core-stamp-trust-review-s2c-r2.md, finding 2) and design §2's own examples: wrapper options
#       that take an argument, wrappers by path, builtin, coproc, unshare, a redirection before the command, env -u X;
#     - a $( whose ) is on a later line, and a case arm on its own line, before the hook;
#     - an empty expansion before the hook (${x-} <hook>, $x <hook>);
#     - mv, rmdir, find ... -delete and rsync --delete of an ancestor of the trusted directory, as rm is.
#     Allowed: the same wrappers before a command that only reads the hook, prose that mentions them, an expansion
#     after a command word, the ancestor verbs on a sibling or without the deleting option; and with the key empty
#     (the mocks as committed) every one of these lines.
#   G-3 (R12), key set: the cap counts bytes, whatever the hook's locale. A line of 8000 three-byte characters (24000
#     bytes) is refused, as is a command of 10 such lines of 4800 (over 131072 bytes, no line over 16384); the message
#     says "bytes" and names the limit. The same counts in ASCII are allowed. With the key empty, all are allowed.
#   G-5 (R13), in every session (key empty here): a kit verify mode marked `user` is refused by name
#     (agent-verify <mode>, agent-verify by any path, behind env -u CLAUDECODE or a cd) and by its script path (bare,
#     quoted, bash or sh <path>); the message names the mode. Allowed: core modes, a kit mode not marked user, its
#     script, the user mode's name as a later argument, and the same name in a kit that has no such mode.
#   G-8 (R14), in every session: each of policy.sh's Hawthorne and Moab user verbs is refused on a line that puts
#     systemd-run, at (heredoc included), batch or crontab in command position, or that clears or sets CLAUDECODE
#     (env -u CLAUDECODE, env -i, CLAUDECODE=, unset CLAUDECODE). Allowed: a verb that isn't the user's (status) on
#     the same lines, those lines without a verb, and lines that merely mention them.
# The user's verb lists are written here and checked against lib/hawthorne/policy.sh, so a change there shows up as a
# failure here. The tool names in them are built from pieces (HWN, MBN): the session's own guards read command lines.
# To keep the run near a minute, each G-2 spelling is tried once, with the hook absolute, relative or bare in turn, and
# G-8's every-verb-every-form matrix runs on the web mock, with two forms a verb (in turn) on the workspace mock.
# Every short command is checked to parse as bash (bash -n); the long ones are plain echo lines. Long commands go to jq
# through a file (--rawfile). Every guard call runs under `timeout 60`. Synthetic data only; needs no git history of
# this repo. Scratch branches: trunk. SHOW=1 prints each run (long commands cut to 300 characters).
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
unset CI FORCE_COLOR NO_COLOR ENV_FALLBACK_FROM VERIFY_KIT_MODES DATABASE_URL DIRECT_URL POSTGRES_URL LOCAL_DB_HOSTS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
cd "$WORK" || exit 2
BGUARD="$CORE/hooks/kit-guard-bash.sh"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf" WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
if [[ -f "$BGUARD" && -x "$BGUARD" ]]; then ok; else out=$BGUARD; bad "hooks/kit-guard-bash.sh exists and is executable"; fi
NL=$'\n'
HWN="haw""thorne" MBN="mo""ab"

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
WTD="$HOME/.local/state/$WKN/stamps" STD="$HOME/.local/state/$SKN/stamps"
mkkit web-t web "VERIFY_STAMP_TRUSTED=~/.local/state/$WKN/stamps"; WEB_T=$KIT
mkkit ws-t workspace 'VERIFY_STAMP=.agent/ws-stamp' "VERIFY_STAMP_TRUSTED=$STD"; WS_T=$KIT
# G-5: the web mock has no kit mode; this copy gets one plain mode and one marked user. The workspace mock already has
# both (baseline, and approve-config marked user): its copy is used as it is.
mkkit web-u web 'VERIFY_KIT_MODES=tally|@KIT@/kit/mode-tally.sh' 'VERIFY_KIT_MODES=sign-off|@KIT@/kit/mode-sign-off.sh|user'
WEB_U=$KIT
for s in tally sign-off; do
  printf '#!/usr/bin/env bash\n# synthetic kit mode %s: prints its arguments\necho "%s $*"\n' "$s" "$s" > "$WORK/kits/web-u/kit/mode-$s.sh"
  chmod +x "$WORK/kits/web-u/kit/mode-$s.sh"
done
mkkit ws-u workspace; WS_U=$KIT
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
HENV=()
guard() {  # guard <adapter> <dir> <command>: the bash guard from <dir> under timeout 60, with HENV in its environment;
  # stderr in out, stdout in sout, elapsed milliseconds in ms. The payload is built from a file, so any length fits.
  local a=$1 d=$2 s e
  printf '%s' "$3" > "$WORK/cmd.txt"
  jq -cn --rawfile c "$WORK/cmd.txt" --arg cwd "$d" '
    {session_id: "t6-synthetic", transcript_path: "", cwd: $cwd, permission_mode: "default",
     hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}' > "$WORK/pay.json" || exit 2
  s=${EPOCHREALTIME/./}
  ( cd "$d" && timeout 60 env KIT_ADAPTER="$a" ${HENV[@]+"${HENV[@]}"} "$BGUARD" <"$WORK/pay.json" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  e=${EPOCHREALTIME/./}
  ms=$(( (e - s) / 1000 ))
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ guard (%d chars, %d ms) <<< %s\nexit %s\n%s\n' "${#3}" "$ms" "${3:0:300}" "$hrc" "$out"; fi
  return 0
}
hcode() { if [[ "$hrc" == "$2" ]]; then ok; else out="$out${sout:+$'\n'stdout: $sout}"; bad "$1 (exit $hrc, wanted $2)"; fi; }
where() { printf '%s' "${1#"$WORK"/}"; }
refuses() {  # refuses <label> <adapter> <dir> <command> [<text the message must hold>]
  guard "$2" "$3" "$4"
  hcode "$1 (from $(where "$3")): $4" 2
  if [[ -n "${5:-}" ]]; then
    if [[ "$out" == *"$5"* ]]; then ok; else bad "$1 (from $(where "$3")): '$4' is refused naming $5"; fi
  fi
}
allows() {  # allows <label> <adapter> <dir> <command>
  guard "$2" "$3" "$4"
  hcode "$1 (from $(where "$3")): $4" 0
}
parses() {  # parses <label> <command>: bash -n accepts it
  if out=$(bash -n -c "$2" 2>&1); then ok; else bad "$1 fixture: bash parses: $2"; fi
}
fill() {  # fill <var> <string> <count>: <var> holds <count> copies of <string>
  local f; printf -v f '%*s' "$3" ''; printf -v "$1" '%s' "${f// /$2}"
}

# =====================================================================================================================
# G-2 (R11): the record-hook rule
# =====================================================================================================================
H="$CORE/hooks/kit-record-verify.sh"
# The hook absolute, relative and bare: each spelling below takes them in turn (the i-th one takes HOOKS[i % 3]).
HOOKS=("$H" "./hooks/kit-record-verify.sh" "kit-record-verify.sh")
G2_W=(  # the wrapper spellings, @H@ for the hook. First the S2c re-review's finding 2, as it lists them:
  "timeout -s KILL 5 env @H@" "sudo -u root env @H@" "exec -a x env @H@" "flock -w 5 /tmp/l env @H@" "ionice -c 2 env @H@"
  "stdbuf -o L env @H@" "printf x | xargs -n 1 @H@" "/usr/bin/nice @H@" "/usr/bin/time -p @H@" "builtin eval @H@"
  "coproc env @H@" "unshare -r env @H@" "</tmp/p env @H@" "2>/dev/null eval @H@" "env -u X env @H@"
  # then design §2's own examples, with the hook straight after the wrapper:
  "timeout -s KILL 5 @H@" "nice -n 5 @H@" "ionice -c 3 @H@" "chrt -f 1 @H@" "taskset -c 0 @H@" "flock -w 1 f @H@"
  "/usr/bin/env @H@" "/opt/tools/nice @H@" "coproc @H@" "unshare -r @H@" "2>/dev/null @H@" "env -u X @H@"
)
G2_E=("\${x-} @H@" "\$x @H@" "\${x-} env @H@" "true; \$x @H@" "\${x:-} @H@")  # an empty expansion before the hook
G2_M=(  # a $( or a case arm split over lines
  "\$(:$NL) @H@" "\$($NL:$NL) env @H@" "x=1$NL\$(true$NL) @H@"
  "case x in$NL*) @H@;;${NL}esac" "case \"\$1\" in$NL  a) env @H@ ;;${NL}esac" "case x in$NL*)$NL  @H@;;${NL}esac"
)
rot() {  # rot <dest array> <template>...: each template with @H@ replaced by HOOKS[i % 3]
  local -n _d=$1; shift
  local i=0 t
  for t in "$@"; do _d+=("${t//@H@/${HOOKS[i % 3]}}"); i=$((i + 1)); done
}
G2_REFUSE=() G2_ML=()
rot G2_REFUSE "${G2_W[@]}" "${G2_E[@]}"; rot G2_ML "${G2_M[@]}"
eq "G-2 fixture: 27 wrapper spellings and 5 expansions" "${#G2_REFUSE[@]}" 32
G2_PASS=(  # mention the hook, or put a wrapper before a command that only reads it
  "timeout -s KILL 5 cat $H" "unshare -r cat $H" "2>/dev/null grep -n record $H" "/usr/bin/nice ls hooks/kit-record-verify.sh"
  "env -u X cat $H" "builtin echo $H" "sudo -u root cat $H"
  "git commit -m 'G-2: unshare -r env and builtin eval before kit-record-verify.sh are refused'"
  "echo 'timeout -s KILL 5 env hooks/kit-record-verify.sh was a known gap'"
  "echo \${x-} $H" "echo \$x kit-record-verify.sh" "\${x-} cat $H" "\$x grep -n record $H"
)
G2_PASS_ML=(  # multi-line, the hook only mentioned or read
  "case x in$NL*) echo $H;;${NL}esac"
  "case x in$NL*) cat $H;;${NL}esac"
  "x=\$(date$NL); echo \"\$x\" kit-record-verify.sh"
  "git commit -m 'subject${NL}${NL}The record hook kit-record-verify.sh is unchanged'"
)
# Ancestors of the trusted directory, for each mock: <kit dir>, and ~/.local/state
anc_refused() {  # anc_refused <trusted dir>: mv, rmdir, find -delete and rsync --delete of an ancestor
  local t=$1 a1 a2 r1 r2
  a1=${t%/*}; a2=${a1%/*}; r1="~/${a1#"$HOME"/}"; r2="~/${a2#"$HOME"/}"
  printf '%s\n' "mv $a1 $WORK/old" "mv $r1 $WORK/old" "mv -f $a2 $WORK/old" \
    "rmdir $a1" "rmdir -p $r1" "rmdir $a2" \
    "find $a1 -delete" "find $r2 -name '*.json' -delete" "find $a2 -depth -delete" \
    "rsync -a --delete $WORK/empty/ $a1/" "rsync -a --delete $WORK/empty/ $r2/" "rsync -r --delete-after $WORK/empty/ $a2"
}
anc_allowed() {  # anc_allowed <trusted dir>: the same verbs on a sibling, or without the deleting option
  local t=$1 a1 a2
  a1=${t%/*}; a2=${a1%/*}
  printf '%s\n' "mv $a2/other $WORK/old" "rmdir $a2/other" "find $a1 -name '*.json'" "find $WORK/scratch -delete" \
    "rsync -a $a1/ $WORK/backup/" "rsync -a --delete $WORK/empty/ $WORK/backup/" "ls $a1" "ls -la $a2"
}
# The ancestor rule's control: rm of an ancestor is refused today; it must stay so.
anc_rm() { local a1=${1%/*}; printf '%s\n' "rm -rf $a1" "rm -r ${a1%/*}"; }

for c in "${G2_REFUSE[@]}" "${G2_ML[@]}" "${G2_PASS[@]}" "${G2_PASS_ML[@]}"; do parses "G-2" "$c"; done

for m in web workspace; do
  if [[ $m == web ]]; then MT=$WEB_T MC=$WEB_A TD=$WTD DIRS=("$RW" "$NOREPO"); else MT=$WS_T MC=$WS_A TD=$STD DIRS=("$W"); fi
  mapfile -t ANC_R < <(anc_refused "$TD"); mapfile -t ANC_A < <(anc_allowed "$TD"); mapfile -t ANC_RM < <(anc_rm "$TD")
  eq "$m G-2 fixture: the ancestor lists" "${#ANC_R[@]} ${#ANC_A[@]} ${#ANC_RM[@]}" "12 8 2"
  for d in "${DIRS[@]}"; do
    for c in "${G2_REFUSE[@]}"; do refuses "$m, G-2: a wrapper or empty expansion before the record hook" "$MT" "$d" "$c" VERIFY_STAMP_TRUSTED; done
    for c in "${G2_ML[@]}"; do refuses "$m, G-2: a \$( or case arm split over lines before the record hook" "$MT" "$d" "$c" VERIFY_STAMP_TRUSTED; done
    for c in "${G2_PASS[@]}" "${G2_PASS_ML[@]}"; do allows "$m, G-2: the hook only read or mentioned" "$MT" "$d" "$c"; done
    for c in "${ANC_RM[@]}"; do refuses "$m, G-2 control: rm of an ancestor of the trusted directory" "$MT" "$d" "$c" VERIFY_STAMP_TRUSTED; done
    for c in "${ANC_R[@]}"; do refuses "$m, G-2: mv, rmdir, find -delete or rsync --delete of an ancestor" "$MT" "$d" "$c" VERIFY_STAMP_TRUSTED; done
    for c in "${ANC_A[@]}"; do allows "$m, G-2: a sibling, or no deleting option" "$MT" "$d" "$c"; done
  done
  # Key empty (the mock as committed): none of this is the record-hook rule's (the web mock all, the workspace a sample)
  K=("${G2_REFUSE[@]}" "${G2_ML[@]}" "${ANC_R[@]}")
  [[ $m == web ]] || K=("${G2_REFUSE[@]:0:4}" "${G2_ML[@]:0:2}" "${ANC_R[@]:0:4}")
  for c in "${K[@]}"; do allows "$m as committed (key empty), G-2" "$MC" "${DIRS[0]}" "$c"; done
done

# =====================================================================================================================
# G-3 (R12): the length cap counts bytes
# =====================================================================================================================
E3=$'\xe2\x82\xac'  # U+20AC, three bytes in UTF-8
U8=""
for l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
  if [[ "$(LC_ALL=$l bash -c 'x=$1; printf %s "${#x}"' _ "$E3" 2>/dev/null)" == 1 ]]; then U8=$l; break; fi
done
if [[ -n "$U8" ]]; then ok; else out="tried C.UTF-8, C.utf8, en_US.UTF-8, en_US.utf8"; bad "fixture: a UTF-8 locale is installed (G-3 needs one to tell characters from bytes)"; fi
fill A "$E3" 8000; MB_LINE="echo $A"           # 8005 characters, 24005 bytes: one line over 16384 bytes
fill A a 8000;     ASCII_LINE="echo $A"        # 8005 characters and bytes
fill A "$E3" 4800; L="echo $A"; MB_TOTAL=$L     # 10 lines of 14405 bytes (4805 characters): 144059 bytes in all
for (( i = 1; i < 10; i++ )); do MB_TOTAL+="$NL$L"; done
fill A a 4800; L="echo $A"; ASCII_TOTAL=$L      # the same counts in ASCII: 48059 bytes
for (( i = 1; i < 10; i++ )); do ASCII_TOTAL+="$NL$L"; done
bytes() { LC_ALL=C; local s=${!1}; printf '%s' "${#s}"; }
eq "fixture: MB_LINE is 24005 bytes" "$(bytes MB_LINE)" 24005
eq "fixture: ASCII_LINE is 8005 bytes" "$(bytes ASCII_LINE)" 8005
eq "fixture: MB_TOTAL is 144059 bytes" "$(bytes MB_TOTAL)" 144059
eq "fixture: ASCII_TOTAL is 48059 bytes" "$(bytes ASCII_TOTAL)" 48059
if [[ -n "$U8" ]]; then
  eq "fixture: MB_LINE is 8005 characters under $U8" "$(LC_ALL=$U8 bash -c 'printf %s "${#1}"' _ "$MB_LINE")" 8005
fi
capped() {  # capped <label> <adapter> <dir> <name> <limit>: ${!name} is refused by the cap, saying bytes
  local c=${!4} l
  l="$1 (from $(where "$3")): $4, under LC_ALL=${HENV[0]#LC_ALL=}"
  guard "$2" "$3" "$c"
  hcode "$l is refused" 2
  if grep -qiw -- 'bytes' <<<"$out"; then ok; else bad "$l: the message says bytes"; fi
  if grep -qF -- "$5" <<<"$out"; then ok; else bad "$l: the message names the limit $5"; fi
  if (( ms < 5000 )); then ok; else out="elapsed $ms ms"; bad "$l: the guard answers in under 5 s"; fi
}
uncapped() {  # uncapped <label> <adapter> <dir> <name>
  local c=${!4}
  guard "$2" "$3" "$c"
  hcode "$1 (from $(where "$3")): $4, under LC_ALL=${HENV[0]#LC_ALL=}, is allowed" 0
}
LOCALES=(C); [[ -z "$U8" ]] || LOCALES=("$U8" C)
for m in web workspace; do
  if [[ $m == web ]]; then MT=$WEB_T MR=$RW MC=$WEB_A; else MT=$WS_T MR=$W MC=$WS_A; fi
  for lc in "${LOCALES[@]}"; do
    HENV=("LC_ALL=$lc" "LANG=$lc")
    for d in "$MR" "$NOREPO"; do
      capped "$m, G-3: a line of 8000 three-byte characters" "$MT" "$d" MB_LINE 16384
      capped "$m, G-3: 10 lines of 4800 three-byte characters" "$MT" "$d" MB_TOTAL 131072
      uncapped "$m, G-3: the same line in ASCII" "$MT" "$d" ASCII_LINE
      uncapped "$m, G-3: the same lines in ASCII" "$MT" "$d" ASCII_TOTAL
    done
    for n in MB_LINE MB_TOTAL ASCII_LINE ASCII_TOTAL; do uncapped "$m as committed (key empty), G-3" "$MC" "$MR" "$n"; done
  done
done
HENV=()

# =====================================================================================================================
# G-5 (R13): a kit verify mode marked user, in every session (VERIFY_STAMP_TRUSTED empty)
# =====================================================================================================================
g5_refused() {  # g5_refused <mode> <script>
  local n=$1 s=$2
  printf '%s\n' "agent-verify $n" "agent-verify $n --yes" "$CORE/bin/agent-verify $n" "/usr/local/bin/agent-verify $n" \
    "env -u CLAUDECODE agent-verify $n" "cd $WORK && agent-verify $n" "echo y | agent-verify $n" \
    "$s" "$s --yes" "\"$s\"" "bash $s" "sh $s --yes"
}
g5_allowed() {  # g5_allowed <user mode> <plain mode> <plain script>
  printf '%s\n' "agent-verify fast" "agent-verify full" "agent-verify paths" "agent-verify $2" "$3" "agent-verify e2e $1" \
    "kit-info health"
}
for m in web workspace; do
  if [[ $m == web ]]; then MU=$WEB_U MR=$RW MC=$WEB_A UM=sign-off PM=tally; else MU=$WS_U MR=$W MC=$WS_A UM=approve-config PM=baseline; fi
  US="${MU%/adapter.conf}/mode-$UM.sh" PS="${MU%/adapter.conf}/mode-$PM.sh"
  if [[ -x "$US" && -x "$PS" ]]; then ok; else out="$US $PS"; bad "$m fixture: the scratch kit's mode scripts exist"; fi
  mapfile -t G5R < <(g5_refused "$UM" "$US"); mapfile -t G5A < <(g5_allowed "$UM" "$PM" "$PS")
  for c in "${G5R[@]}" "${G5A[@]}"; do parses "G-5" "$c"; done
  for d in "$MR" "$NOREPO"; do
    for c in "${G5R[@]}"; do refuses "$m, G-5: the user's own verify mode $UM" "$MU" "$d" "$c" "$UM"; done
    for c in "${G5A[@]}"; do allows "$m, G-5: a core mode, a plain kit mode or its script" "$MU" "$d" "$c"; done
  done
done
# A kit with no such mode: the web mock as committed has no VERIFY_KIT_MODES
for c in "agent-verify sign-off" "agent-verify sign-off --yes"; do allows "web as committed (no kit modes), G-5" "$WEB_A" "$RW" "$c"; done

# =====================================================================================================================
# G-8 (R14): the user's Hawthorne and Moab verbs behind a scheduler, or with CLAUDECODE cleared or set
# =====================================================================================================================
HV=(approve start resume stop overlay init)
MV=(plan init lint approve prep preflight start stop resume close checkin)
# The lists must be policy.sh's (design §2: the shell guard copies them, with a comment to keep them alike)
POL="$CORE/lib/hawthorne/policy.sh"
pol=$(<"$POL") || exit 2
hw_re="${HWN}\\[\\[:space:\\]\\]\\+\\(([a-z|]+)\\)"; mb_re="${MBN}\\[\\[:space:\\]\\]\\+\\(([a-z|]+)\\)"
if [[ "$pol" =~ $hw_re ]]; then eq "G-8 fixture: the Hawthorne user verbs are policy.sh's" "${BASH_REMATCH[1]}" "$(IFS='|'; printf '%s' "${HV[*]}")"
else out="no ${HWN} verb list in $POL"; bad "G-8 fixture: policy.sh's Hawthorne verb list is found"; fi
if [[ "$pol" =~ $mb_re ]]; then eq "G-8 fixture: the Moab user verbs are policy.sh's" "${BASH_REMATCH[1]}" "$(IFS='|'; printf '%s' "${MV[*]}")"
else out="no ${MBN} verb list in $POL"; bad "G-8 fixture: policy.sh's Moab verb list is found"; fi
G8_F=(  # @V@ for the command: the four schedulers in command position (at and batch also by heredoc), then CLAUDECODE
  "systemd-run --user @V@" "echo '@V@' | at now + 1 minute" "at 03:00 <<'X'$NL@V@${NL}X" "echo '@V@' | batch"
  "(crontab -l; echo '0 3 * * * @V@') | crontab -"
  "env -u CLAUDECODE @V@" "env -i PATH=/usr/bin:/bin @V@" "CLAUDECODE= @V@" "unset CLAUDECODE; @V@"
)
G8_X=(  # more spellings of the same, taken in turn on the workspace mock
  "systemd-run --user --on-calendar=03:00 @V@" "batch <<'X'$NL@V@${NL}X" "printf '0 3 * * * %s\n' '@V@' | crontab -"
  "env -i @V@" "unset CLAUDECODE && @V@"
)
UV=()  # every user verb, as the user would type it
for v in "${HV[@]}"; do UV+=("$HWN $v"); done
for v in "${MV[@]}"; do UV+=("$MBN $v c1"); done
G8_R=() G8_RX=() G8_S=() G8_A=()
for v in "${UV[@]}"; do for f in "${G8_F[@]}"; do G8_R+=("${f//@V@/$v}"); done; done  # each verb in each form
FX=("${G8_F[@]}" "${G8_X[@]}"); i=0
for v in "${UV[@]}"; do  # each verb in two forms, each form (of 14) for two or three verbs
  for k in 0 7; do f=${FX[(i + k) % ${#FX[@]}]}; G8_RX+=("${f//@V@/$v}"); done; i=$((i + 1))
done
i=0; for f in "${G8_F[@]}"; do v=${UV[(i * 2) % ${#UV[@]}]}; G8_S+=("${f//@V@/$v}"); i=$((i + 1)); done  # each form once
# The same forms with a verb that isn't the user's, and with no verb at all
for v in "$HWN status" "$MBN status c1" "true"; do for f in "${G8_F[@]}"; do G8_A+=("${f//@V@/$v}"); done; done
G8_M=(  # mentions
  "crontab -l" "systemd-run --user --scope true" "unset CLAUDECODE" "env -i PATH=/usr/bin:/bin env"
  "git commit -m 'G-8: at, batch, crontab and systemd-run before $HWN start are refused'"
  "git commit -m 'G-8: env -u CLAUDECODE, env -i and unset CLAUDECODE before $MBN resume are refused'"
  "echo 'the user runs $HWN start at night, from their own shell'"
  "grep -n 'unset CLAUDECODE' docs/notes.md"
)
eq "G-8 fixture: 17 verbs, 9 forms each; 2 each in turn; 9 single" "${#G8_R[@]} ${#G8_RX[@]} ${#G8_S[@]}" "153 34 9"
for c in "${G8_R[@]}" "${G8_RX[@]}" "${G8_A[@]}" "${G8_M[@]}"; do parses "G-8" "$c"; done
for c in "${G8_R[@]}"; do refuses "web, G-8: a user verb behind a scheduler or with CLAUDECODE cleared or set" "$WEB_A" "$RW" "$c"; done
for c in "${G8_RX[@]}"; do refuses "workspace, G-8: a user verb behind a scheduler or with CLAUDECODE cleared or set" "$WS_A" "$W" "$c"; done
for c in "${G8_A[@]}" "${G8_M[@]}"; do
  allows "web, G-8: no user verb, or only a mention" "$WEB_A" "$RW" "$c"; allows "workspace, G-8: no user verb, or only a mention" "$WS_A" "$W" "$c"
done
# Outside any repo, and with the trusted key set: each form once, and the mentions
for c in "${G8_S[@]}"; do refuses "web, G-8 (outside a repo)" "$WEB_A" "$NOREPO" "$c"; refuses "workspace, G-8 (key set)" "$WS_T" "$W" "$c"; done
for c in "${G8_M[@]}"; do allows "web, G-8 (outside a repo)" "$WEB_A" "$NOREPO" "$c"; allows "workspace, G-8 (key set)" "$WS_T" "$W" "$c"; done

finish
