#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-install T9 (R30, R31, R32, R34, R57): `kit-info tools`, its probes, its hints and its report, on both mocks, with
# stub tools first on a PATH mirror that holds none of the real ones, so nothing real is ever probed.
#
# The contract (lib/install/tools.sh; T10 adds --install and calls these as written here):
#   lib/install/tools.sh is sourced after lib/adapter.sh and defines functions only. It sources lib/verify/tools.sh
#   and lib/verify/scan.sh (relative to itself) and copies neither. bin/kit-info sources it only in its `tools` branch.
#   ki_tools_list            CHECK_TOOLS, one tool a line: <name><TAB><required|optional><TAB><note>. A later item for a
#                            name replaces the earlier one and keeps its place.
#   ki_probe <name>          exit 0: it works. Exit 1: it doesn't, and the one line printed says why (a timeout says
#                            "timed out"). Exit 2: it isn't on PATH, and it prints "not installed". The kit's
#                            kit_probe_tool is asked first (ka_call); its exit 3, or no such function, means the core's
#                            probe (R32): git, jq, claude and any other tool `<name> --version`; bwrap a trivial sandbox,
#                            on Linux (`uname -s`) only; gitleaks av_gitleaks_ok (8.19 or later); semgrep
#                            av_semgrep_probe. Every probe, the kit's too, runs with stdin from /dev/null and under
#                            `timeout`: 60 s, or KI_TOOL_TIMEOUT seconds (an environment variable, not an adapter key).
#   ki_hint <name>           one fix line: the kit's kit_tool_hint when it prints one, else the core's own line for git,
#                            jq, claude, bwrap, gitleaks and semgrep, else lib/verify/tools.sh's generic reinstall_hint.
#   ki_tools_run [--install] the report on stdout; exit 0, 1 (Needs attention) or 2 (usage: an unknown argument).
# `kit-info tools` prints:
#   Tools (probed, not just found):          the header, the first line
#   printf '  %-10s %-10s %s\n' <name> <status> <note>, one row per CHECK_TOOLS tool, in ki_tools_list's order, with
#                                            status ok; MISSING or BROKEN for a required tool (the note holds the reason
#                                            and ki_hint's line); - for an optional one that's absent or broken (the note
#                                            holds the reason). Off Linux, bwrap has no row at all.
#   then, as the last line, `Needs attention: <names>` (the required tools that aren't ok, space-separated, in row
#   order) and exit 1, or `All required tools work.` and exit 0. It writes nothing: $HOME and the cwd are unchanged.
#   It needs none of the tools it probes (no git, no jq).
# `kit-info --help` lists `kit-info tools`, still ends on its Exit line, and AGENTS.md's kit-info range is exactly the
# header (read from the files, never pinned). health and the other subcommands behave as without lib/install/tools.sh.
# Synthetic data only; needs no git history and no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset KI_TOOL_TIMEOUT GITLEAKS_VERSION MOCK_TOOL_BROKEN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK CHECK_TOOLS

KI="$CORE/bin/kit-info"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
PROBED=(git jq claude bwrap gitleaks semgrep mocktool othertool hangtool node make)

# ---- A PATH mirror without any probed tool, and the stubs -------------------------------------------------------------
SYS="$WORK/sys"
mkdir -p "$SYS"
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ "$d" == /* && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  ln -s "$d"/* "$SYS/" 2>/dev/null
done
for t in "${PROBED[@]}"; do rm -f "$SYS/$t"; done
command -v timeout >/dev/null 2>&1 || { out=""; bad "timeout is installed (the probes need it)"; finish; exit 1; }

# Every stub first checks that its stdin is /dev/null: the report always runs with a file of lines on stdin.
printf 'a line a probe must never read\nanother\n' > "$WORK/stdin.txt"
stub() {  # stub <dir> <name> <mode>
  local f="$1/$2"
  printf '#!/bin/bash\nif IFS= read -r -t 1 l; then echo "%s: stdin was open: $l"; exit 1; fi\n' "$2" > "$f"
  case "$3" in
    ok) printf 'echo "%s 1.0.0"; exit 0\n' "$2" ;;
    strict) printf '[[ "${1:-}" == --version ]] && { echo "%s 1.0.0"; exit 0; }\necho "unexpected arguments: $*"; exit 1\n' "$2" ;;
    broken) printf 'echo "%s: error while loading shared libraries: libstub-t9.so"; exit 1\n' "$2" ;;
    hang) printf 'sleep 20\necho "%s 1.0.0"; exit 0\n' "$2" ;;
    gl-ok) printf 'case "${1:-}" in version|--version) echo 8.24.0 ;; esac\nexit 0\n' ;;
    gl-old) printf 'case "${1:-}" in\n  version|--version) echo 8.10.0 ;;\n  git|dir) echo "Error: unknown command \\"$1\\" for \\"gitleaks\\""; exit 1 ;;\nesac\nexit 0\n' ;;
    nosandbox) printf '[[ "${1:-}" == --version ]] && { echo "bubblewrap 0.9.0"; exit 0; }\necho "bwrap: setting up uid map: Permission denied"; exit 1\n' ;;
    darwin) printf 'case "${1:-}" in -m) echo arm64 ;; *) echo Darwin ;; esac\n' ;;
  esac >> "$f"
  chmod +x "$f"
}
# stubs <set> <tool>=<mode>...: $WORK/stubs/<set>, holding only the tools named; prints the directory.
stubs() {
  local d="$WORK/stubs/$1" a; shift
  mkdir -p "$d"
  for a in "$@"; do stub "$d" "${a%%=*}" "${a#*=}"; done
  printf '%s\n' "$d"
}
ALL_OK=(git=ok jq=ok claude=ok bwrap=ok gitleaks=gl-ok semgrep=ok)
S_OK=$(stubs ok "${ALL_OK[@]}")
S_MIXED=$(stubs mixed jq=broken claude=ok bwrap=nosandbox gitleaks=gl-old)      # git and semgrep absent
S_SGBAD=$(stubs sgbad git=ok jq=ok claude=ok bwrap=ok gitleaks=gl-ok semgrep=broken)
S_NOSG=$(stubs nosg git=ok jq=ok claude=ok bwrap=ok gitleaks=gl-ok othertool=strict)
S_GITBAD=$(stubs gitbad git=broken jq=ok claude=ok bwrap=ok gitleaks=gl-ok semgrep=ok)
S_HANG=$(stubs hang git=hang jq=ok claude=ok bwrap=ok gitleaks=gl-ok semgrep=ok)
S_DARWIN=$(stubs darwin uname=darwin git=ok jq=ok claude=ok gitleaks=gl-ok semgrep=ok)   # no bwrap at all
S_NOGIT=$(stubs nogit jq=ok claude=ok bwrap=ok gitleaks=gl-ok semgrep=ok)

# Kits built from the mocks, each with lines of its own added (the mocks themselves are never edited).
mkkit() {  # mkkit <name> <mock> <CHECK_TOOLS item>...: prints the copy's adapter.conf
  local k="$WORK/kits/$1" m=$2 i; shift 2
  mkdir -p "$k"; cp -R "$CORE/tests/mocks/$m/kit" "$k/" || exit 2
  for i in "$@"; do printf 'CHECK_TOOLS=%s\n' "$i" >> "$k/kit/adapter.conf"; done
  printf '%s\n' "$k/kit/adapter.conf"
}
REQ_A=$(mkkit req workspace "semgrep required the kit's scanner" "othertool required a tool of the kit's own")
REPL_A=$(mkkit repl workspace "git optional replaced note")
MREQ_A=$(mkkit mreq web "mocktool required now the kit needs it")
HANG_A=$(mkkit hangkit web "hangtool required a tool whose probe hangs")
cat >> "${HANG_A%/*}/adapter.sh" <<'EOF'

kit_probe_tool() {  # the hang kit's: hangtool never answers in time
  case "${1:-}" in
    hangtool) sleep 20; return 0 ;;
    mocktool) echo "mocktool: works" ;;
    *) return 3 ;;
  esac
}

kit_tool_hint() {  # the hang kit's: its own line for git too, which must win over the core's
  case "${1:-}" in
    git) echo "git: the hang kit's own fix line" ;;
    *) return 3 ;;
  esac
}
EOF

mkdir -p "$WORK/cwd/sub" "$HOME/.config"
cd "$WORK/cwd" || exit 2
# R30: it writes nothing. Snapshots of $HOME and the cwd before the first run, compared after the last tools run.
snap() { (cd "$1" && find . -printf '%p %y %s %m %T@\n' | LC_ALL=C sort); }
printf 'synthetic\n' > "$HOME/.config/keep.txt"
printf 'synthetic\n' > "$WORK/cwd/sub/keep.txt"
h0=$(snap "$HOME"); c0=$(snap "$WORK/cwd")

tools() {  # tools <adapter> <stub dir> [VAR=value...]: kit-info tools, stdin a file of lines
  local a=$1 s=$2; shift 2
  run env KIT_ADAPTER="$a" PATH="$s:$SYS" "$@" "$KI" tools < "$WORK/stdin.txt"
}
ki_bash() {  # ki_bash <adapter> <stub dir> <body> [args...]: a child bash with lib/adapter.sh and lib/install/tools.sh
  local a=$1 s=$2 body=$3; shift 3
  run env KIT_ADAPTER="$a" PATH="$s:$SYS" bash -c 'set -uo pipefail; . "$1/lib/adapter.sh" || exit 9
    [[ -f "$1/lib/install/tools.sh" ]] || { echo "no lib/install/tools.sh"; exit 9; }
    . "$1/lib/install/tools.sh" || exit 9; shift; '"$body" _ "$CORE" "$@" < "$WORK/stdin.txt"
}
row_line() { grep -E "^  $1 " <<<"$out" | head -n1; }
row() {  # row <label> <name> <status> [<note regex>]: the row's shape and status, and its note
  local line want
  line=$(row_line "$2"); want=$(printf '  %-10s %-10s' "$2" "$3")
  if [[ "${line:0:23}" == "$want" && ( ${#line} -le 23 || "${line:23:1}" == " " ) ]]; then ok
  else bad "$1: $2's row is '  %-10s %-10s %s' with status $3 (got: '$line')"; fi
  [[ -n "${4:-}" ]] || return 0
  if grep -qE -- "$4" <<<"${line:24}"; then ok; else bad "$1: $2's note matches /$4/ (got: '${line:24}')"; fi
}
no_row() { if [[ -z "$(row_line "$2")" ]]; then ok; else bad "$1: no row for $2"; fi; }
header() { eq "$1: the first line is the header" "$(head -n1 <<<"$out")" "Tools (probed, not just found):"; }
last() { eq "$1: the last line" "$(tail -n1 <<<"$out")" "$2"; }

# ---- Every tool works: ok rows, the shape, exit 0 ------------------------------------------------------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  tools "$a" "$S_OK"
  code "$m, all working: exit 0" 0
  header "$m, all working"
  for t in git jq claude bwrap gitleaks semgrep; do row "$m, all working" "$t" ok; done
  last "$m, all working (R34)" "All required tools work."
  hasnt "$m, all working: no Needs attention" '^Needs attention'
  hasnt "$m, all working: no stub ever read stdin" 'stdin was open'
done
# The web mock's kit_probe_tool answers for mocktool (not on PATH at all), and its exit 3 hands git to the core's probe.
tools "$WEB_A" "$S_OK"
row "web: kit_probe_tool answers for mocktool (R31)" mocktool ok
tools "$WS_A" "$S_OK"
no_row "workspace: mocktool is the web mock's, not the workspace's" mocktool

# ---- MISSING, BROKEN and -: git absent, jq broken, bwrap without a sandbox, gitleaks too old, semgrep absent -----------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  tools "$a" "$S_MIXED"
  code "$m, mixed: exit 1 (R34)" 1
  header "$m, mixed"
  row "$m, mixed: an absent required tool" git MISSING 'not installed'
  row "$m, mixed: a broken required tool, the stub's own words" jq BROKEN 'libstub-t9\.so'
  row "$m, mixed: a working one" claude ok
  row "$m, mixed: bwrap that answers --version but can't run a sandbox (R32)" bwrap BROKEN 'Permission denied'
  row "$m, mixed: gitleaks 8.10 (R32)" gitleaks BROKEN '8\.10'
  row "$m, mixed: gitleaks' reason names 8.19" gitleaks BROKEN '8\.19'
  row "$m, mixed: an optional tool absent is -" semgrep - 'not installed'
  last "$m, mixed (R34)" "Needs attention: git jq bwrap gitleaks"
  hasnt "$m, mixed: no All required line" '^All required tools work\.'
  hasnt "$m, mixed: no stub ever read stdin" 'stdin was open'
done
# A required tool's MISSING or BROKEN row carries its fix line (ki_hint).
tools "$WS_A" "$S_MIXED"
declare -A mixed_row=()
for t in git jq bwrap gitleaks; do mixed_row[$t]=$(row_line "$t"); done
for t in git jq bwrap gitleaks; do
  ki_bash "$WS_A" "$S_MIXED" 'ki_hint "$1"' "$t"
  h=$(head -n1 <<<"$out")
  if [[ -n "$h" ]] && grep -qF -- "$h" <<<"${mixed_row[$t]}"; then ok
  else out="row: ${mixed_row[$t]}"$'\n'"hint: $h"; bad "the $t row holds ki_hint $t's line"; fi
done

# ---- An optional tool that's broken is -, and doesn't count ---------------------------------------------------------------
tools "$WS_A" "$S_SGBAD"
code "semgrep broken, optional: exit 0" 0
row "semgrep broken, optional: - with semgrep's own words" semgrep - 'libstub-t9\.so'
last "semgrep broken, optional" "All required tools work."
tools "$WEB_A" "$S_OK" MOCK_TOOL_BROKEN=stub-reason
code "mocktool broken, optional: exit 0" 0
row "mocktool broken, optional: - with the kit's line" mocktool - 'broken \(stub-reason\)'
last "mocktool broken, optional" "All required tools work."

# ---- A kit's CHECK_TOOLS line: semgrep required, and a tool of its own probed with --version ---------------------------
tools "$REQ_A" "$S_NOSG"
code "semgrep required and absent: exit 1" 1
row "semgrep required and absent" semgrep MISSING 'not installed'
row "a kit's own tool: <tool> --version (R32)" othertool ok
last "semgrep required and absent (R34)" "Needs attention: semgrep"
tools "$REQ_A" "$S_SGBAD"
code "semgrep required and broken: exit 1" 1
row "semgrep required and broken (R32)" semgrep BROKEN 'libstub-t9\.so'
row "a kit's own tool, absent" othertool MISSING 'not installed'
last "semgrep required and broken (R34)" "Needs attention: semgrep othertool"
# A later item replaces the earlier: git optional now, so its absence doesn't count.
tools "$REPL_A" "$S_NOGIT"
code "git replaced by an optional line, absent: exit 0" 0
row "git replaced by an optional line, absent" git - 'not installed'
last "git replaced by an optional line" "All required tools work."
# The kit's tool made required: its probe's line and its hint (kit_tool_hint) in the row.
tools "$MREQ_A" "$S_OK" MOCK_TOOL_BROKEN=stub-reason
code "mocktool required and broken: exit 1" 1
row "mocktool required and broken: the kit's reason" mocktool BROKEN 'broken \(stub-reason\)'
row "mocktool required and broken: the kit's hint (R31)" mocktool BROKEN 'install it with the mock installer'
last "mocktool required and broken" "Needs attention: mocktool"
tools "$MREQ_A" "$S_OK"
row "mocktool required and working" mocktool ok
last "mocktool required and working" "All required tools work."

# ---- The web mock's exit 3 falls back to the core's probe ------------------------------------------------------------------
tools "$WEB_A" "$S_GITBAD"
row "web, git broken: the core probed git after kit_probe_tool's exit 3" git BROKEN 'libstub-t9\.so'
last "web, git broken" "Needs attention: git"

# ---- A probe that hangs is a timeout ---------------------------------------------------------------------------------------
start=$SECONDS
tools "$WS_A" "$S_HANG" KI_TOOL_TIMEOUT=1
took=$((SECONDS - start))
code "a hanging core probe: exit 1" 1
row "a hanging core probe is reported as a timeout (R32)" git BROKEN 'timed out'
last "a hanging core probe" "Needs attention: git"
if (( took < 12 )); then ok; else out="took ${took}s"; bad "KI_TOOL_TIMEOUT=1 cut the 20 s probe short"; fi
start=$SECONDS
tools "$HANG_A" "$S_OK" KI_TOOL_TIMEOUT=1
took=$((SECONDS - start))
code "a hanging kit_probe_tool: exit 1" 1
row "a hanging kit_probe_tool is reported as a timeout" hangtool BROKEN 'timed out'
row "the other tools still probed" git ok
last "a hanging kit_probe_tool" "Needs attention: hangtool"
if (( took < 12 )); then ok; else out="took ${took}s"; bad "KI_TOOL_TIMEOUT=1 cut the kit's 20 s probe short"; fi

# ---- bwrap off Linux: no row, and its absence doesn't count ------------------------------------------------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  tools "$a" "$S_DARWIN"
  code "$m, off Linux without bwrap: exit 0" 0
  no_row "$m, off Linux: bwrap's row is skipped (R32)" bwrap
  row "$m, off Linux: the rest still probed" git ok
  last "$m, off Linux" "All required tools work."
done

# ---- Usage --------------------------------------------------------------------------------------------------------------------
run env KIT_ADAPTER="$WS_A" PATH="$S_OK:$SYS" "$KI" tools --no-such-flag < "$WORK/stdin.txt"
code "an unknown argument is a usage error" 2

# ---- The functions T10 calls ----------------------------------------------------------------------------------------------------
want=$(printf '%s\t%s\t%s\n' git required "" jq required "" claude required "" \
  bwrap required "needed for Claude Code's sandbox (Linux only; skipped elsewhere)" \
  gitleaks required "secret scanning: agent-verify and the pre-commit hook" semgrep optional "agent-verify's code scanner")
ki_bash "$WS_A" "$S_OK" 'ki_tools_list'
eq "ki_tools_list: the core's six, in order" "$out" "$want"
ki_bash "$WEB_A" "$S_OK" 'ki_tools_list'
eq "ki_tools_list: the web mock's item last" "$(tail -n1 <<<"$out")" "$(printf 'mocktool\toptional\tthe mock kit'"'"'s synthetic tool')"
ki_bash "$REPL_A" "$S_OK" 'ki_tools_list'
eq "ki_tools_list: a later item replaces the earlier one in its place" "$(head -n1 <<<"$out")" "$(printf 'git\toptional\treplaced note')"
eq "ki_tools_list: one line per name" "$(grep -c $'^git\t' <<<"$out")" 1
ki_bash "$WS_A" "$S_OK" 'ki_probe git; echo "rc=$?"'
has "ki_probe: a working tool is exit 0" '^rc=0$'
ki_bash "$WS_A" "$S_NOGIT" 'ki_probe git; echo "rc=$?"'
has "ki_probe: an absent tool is exit 2" '^rc=2$'
has "ki_probe: an absent tool says not installed" '^not installed$'
ki_bash "$WS_A" "$S_MIXED" 'ki_probe jq; echo "rc=$?"'
has "ki_probe: a broken tool is exit 1" '^rc=1$'
eq "ki_probe: a broken tool prints one line" "$(grep -vc '^rc=' <<<"$out")" 1
ki_bash "$WS_A" "$S_HANG" 'KI_TOOL_TIMEOUT=1 ki_probe git; echo "rc=$?"'
has "ki_probe: a timeout is exit 1" '^rc=1$'
has "ki_probe: a timeout says so" 'timed out'
ki_bash "$WEB_A" "$S_OK" 'ki_probe mocktool; echo "rc=$?"'
has "ki_probe: the kit's probe first, for a tool not on PATH" '^rc=0$'
ki_bash "$WEB_A" "$S_OK" 'MOCK_TOOL_BROKEN=x ki_probe mocktool; echo "rc=$?"'
has "ki_probe: the kit's exit 1 is exit 1" '^rc=1$'
has "ki_probe: with the kit's line" 'mocktool: broken \(x\)'
ki_bash "$WEB_A" "$S_OK" 'ki_hint mocktool'
eq "ki_hint: the kit's kit_tool_hint first" "$out" "mocktool: install it with the mock installer"
ki_bash "$HANG_A" "$S_OK" 'ki_hint git'
eq "ki_hint: the kit's line wins over the core's own for git (R31)" "$out" "git: the hang kit's own fix line"
ki_bash "$HANG_A" "$S_OK" 'ki_hint jq'
hasnt "ki_hint: the kit's exit 3 falls back to the core's line" "hang kit"
eq "ki_hint: the fallback is one line" "$(grep -c . <<<"$out")" 1
ki_bash "$WS_A" "$S_OK" 'ki_hint nosuchtool; echo "rc=$?"'
has "ki_hint: another tool gets the generic line" 'nosuchtool'
has "ki_hint: exit 0" '^rc=0$'
for t in git jq claude bwrap gitleaks semgrep; do
  ki_bash "$WS_A" "$S_OK" 'ki_hint "$1"' "$t"
  eq "ki_hint $t: one line" "$(grep -c . <<<"$out")" 1
done

# ---- It wrote nothing: every tools run and function call above left $HOME and the cwd as they were (R30) ------------------
eq "\$HOME is unchanged (R30)" "$(snap "$HOME")" "$h0"
eq "the cwd is unchanged (R30)" "$(snap "$WORK/cwd")" "$c0"

# ---- --help and AGENTS.md's range (R57)---------------------------------------------------------------------------------------------
run "$KI" --help
code "--help exits 0" 0
has "the header lists kit-info tools" '^#   kit-info tools'
eq "the header still ends on the Exit line" "$(tail -n1 <<<"$out" | grep -c 'Exit: 0 fine, 1 a FAIL, 2 usage\.$')" 1
help=$out
# shellcheck disable=SC2016  # the backticks are markdown
range=$(grep -oE '`kit-info` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
first=$(grep -n '^# kit-info ' "$KI" | head -n1 | cut -d: -f1)
end=$(grep -n '^# The adapter: ' "$KI" | head -n1 | cut -d: -f1)
eq "AGENTS.md's kit-info range is the whole header" "$range" "$first,$end"
eq "AGENTS.md's kit-info range is what --help prints" "$(sed -n "${range:-1,1}p" "$KI")" "$help"

# ---- health and the rest are as they were: lib/install/tools.sh is loaded only for tools ---------------------------------------
# A copy of the core whose lib/install/tools.sh only announces itself: no other subcommand may load it.
PLAIN="$WORK/plain"
mkdir -p "$PLAIN"
for e in "$CORE"/*; do [[ "${e##*/}" == tests || "${e##*/}" == docs ]] || cp -R "$e" "$PLAIN/"; done
mkdir -p "$PLAIN/lib/install"
printf '# shellcheck shell=bash\necho "T9-MARKER: lib/install/tools.sh was sourced" >&2\nreturn 0\n' > "$PLAIN/lib/install/tools.sh"
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
same() {  # same <label> <adapter> <args...>: the real core and the copy agree, and the copy never sourced tools.sh
  local label=$1 a=$2 o1 r1; shift 2
  run env KIT_ADAPTER="$a" "$KI" "$@"; o1=$out; r1=$rc
  run env KIT_ADAPTER="$a" "$PLAIN/bin/kit-info" "$@"
  hasnt "$label: lib/install/tools.sh isn't loaded" 'T9-MARKER'
  out=${out//"$PLAIN"/"$CORE"}
  eq "$label: the same output" "$out" "$o1"
  eq "$label: the same exit" "$rc" "$r1"
}
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  same "$m health" "$a" health
  same "$m --version" "$a" --version
  same "$m get CHECK_TOOLS" "$a" get CHECK_TOOLS
  same "$m show" "$a"
  same "$m forbidden" "$a" forbidden
  same "$m guards" "$a" guards
done
run env KIT_ADAPTER="$WS_A" "$PLAIN/bin/kit-info" tools < "$WORK/stdin.txt"
has "the tools branch loads <core>/lib/install/tools.sh" 'T9-MARKER'

finish
