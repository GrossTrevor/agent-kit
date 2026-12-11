#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-8-0-verify T4 (tasks.md T3; R19, R20, R21; design.md §6): a kit probe's exit 4 is "not applicable here", and
# an ok row ends with the probe's version line. On scratch copies of both mocks (tests/mocks/web, tests/mocks/workspace,
# copied into $WORK) and on scratch kits built from each, whose kit_probe_tool exits 4 for a required tool (bwrap) and an
# optional one (natool, a CHECK_TOOLS line of the scratch kit's own). The mocks themselves are never edited.
#
# What this pins (design.md §6):
#   - kit_probe_tool <name> exits 4: ki_probe returns 4 and prints the probe's first line; the `kit-info tools` row is
#     printf '  %-10s %-10s %s' <name> - "not applicable here: <that line>", whatever the tool's need (no "(optional: …)"
#     suffix), the tool is never in "Needs attention", and with nothing else wrong the run ends "All required tools work."
#     and exits 0.
#   - A probe that succeeds: ki_probe prints its first non-empty output line; the ok row's note is "<note> · <version>"
#     (space, U+00B7 MIDDLE DOT, space), or "<version>" alone when the tool has no note, the version cut to its first 60
#     characters. A probe that prints nothing adds nothing: the row is exactly as before.
#   - av_gitleaks_ok prints the version line it read (`gitleaks version`'s first line) and av_semgrep_probe
#     `semgrep --version`'s first line, on success.
#   - agent-verify paths' tool rows are unchanged: "  <tool> … ok" with nothing after ok, and "code scanner: semgrep".
#   - ADAPTER.md's kit_probe_tool row documents exit 4 (R21).
# Stubs first on a PATH mirror that holds none of the probed tools; nothing reaches the network. Synthetic data only;
# no git history needed; no elapsed time measured.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset KI_TOOL_TIMEOUT GITLEAKS_VERSION MOCK_TOOL_BROKEN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK CHECK_TOOLS SKIP \
  AGENT_VERIFY_SKIP VERIFY_STACKS FORMATTERS REQUIRED_TOOLS VERIFY_STAMP SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
AV="$CORE/bin/agent-verify"
for m in web workspace; do
  [[ -f "$CORE/tests/mocks/$m/kit/adapter.conf" ]] || { out=""; bad "the $m mock exists"; finish; exit 1; }
done
# git and jq stay in the mirror (agent-verify needs them); the tools runs shadow both with stubs.
HIDE=(claude bwrap gitleaks semgrep docker tlc node make mocktool natool quiettool longtool blanktool)

# ---- A PATH mirror without the hidden tools, and the stubs ------------------------------------------------------------
SYS="$WORK/sys"
mkdir -p "$SYS"
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ "$d" == /* && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  find "$d" -mindepth 1 -maxdepth 1 ! -type d -print0 2>/dev/null | xargs -0 -r ln -s -t "$SYS" -- 2>/dev/null
done
for t in "${HIDE[@]}"; do rm -f "$SYS/$t"; done
for t in "${HIDE[@]}"; do [[ ! -e "$SYS/$t" ]] || { out="$SYS/$t"; bad "precondition: $t is hidden"; }; done
for t in git jq timeout; do
  [[ -e "$SYS/$t" ]] || { out=""; bad "precondition: $t is on this box's PATH"; finish; exit 1; }
done

# A long version line, built at run time: 105 characters, no blanks, so the 60-character cut is unambiguous.
LONG="longtool-build-"
for _ in 1 2 3 4 5 6 7 8 9; do LONG+="abcdefghij"; done
CUT=${LONG:0:60}

stub() {  # stub <dir> <name> <mode>
  local f="$1/$2"
  printf '#!/bin/bash\n' > "$f"
  case "$3" in
    git) printf 'echo "git version 9.9.9"; exit 0\n' ;;
    gitbad) printf 'echo "git: error while loading shared libraries: libstub-na.so"; exit 1\n' ;;
    jq) printf 'echo "jq-1.7.1"; exit 0\n' ;;
    plain) printf 'echo "%s 1.0.0 (synthetic)"; exit 0\n' "$2" ;;
    bwrap) printf '[[ "${1:-}" == --version ]] && echo "bubblewrap 0.9.0"\nexit 0\n' ;;   # the sandbox call prints nothing
    gitleaks) printf 'case "${1:-}" in version|--version) echo "v8.24.0" ;; git|dir) echo "Usage: gitleaks $1" ;; esac\nexit 0\n' ;;
    semgrep) printf 'for a in "$@"; do [[ "$a" == --version ]] && { echo "1.99.0"; echo "a second line never shown"; exit 0; }; done\nexit 0\n' ;;
    long) printf 'echo "%s"; exit 0\n' "$LONG" ;;
    blank) printf 'echo; echo "blanktool 2.0.0"; exit 0\n' ;;
  esac >> "$f"
  chmod +x "$f"
}
stubs() {  # stubs <set> <tool>=<mode>...: $WORK/stubs/<set>, holding only the tools named; prints the directory
  local d="$WORK/stubs/$1" a; shift
  mkdir -p "$d"
  for a in "$@"; do stub "$d" "${a%%=*}" "${a#*=}"; done
  printf '%s\n' "$d"
}
COMMON=(jq=jq claude=plain bwrap=bwrap gitleaks=gitleaks semgrep=semgrep longtool=long blanktool=blank)
S_OK=$(stubs ok git=git "${COMMON[@]}")
S_GITBAD=$(stubs gitbad git=gitbad "${COMMON[@]}")
S_PATHS=$(stubs paths bwrap=bwrap gitleaks=gitleaks semgrep=semgrep node=plain make=plain)   # the real git and jq

# ---- Kits: plain copies of both mocks, and a scratch kit built from each ----------------------------------------------
copykit() {  # copykit <name> <mock>: a copy of the mock's kit; prints its adapter.conf
  local k="$WORK/kits/$1"
  mkdir -p "$k" && cp -R "$CORE/tests/mocks/$2/kit" "$k/" || exit 2
  printf '%s\n' "$k/kit/adapter.conf"
}
nakit() {  # nakit <name> <mock>: the copy, plus CHECK_TOOLS lines and a kit_probe_tool that exits 4; prints adapter.conf
  local a; a=$(copykit "$1" "$2")
  printf '%s\n' 'CHECK_TOOLS=natool optional a tool this host can'"'"'t use' \
    'CHECK_TOOLS=quiettool optional a tool whose probe prints nothing' \
    'CHECK_TOOLS=longtool optional a tool with a long version line' \
    'CHECK_TOOLS=blanktool optional' >> "$a"
  cat >> "${a%/*}/adapter.sh" <<'EOF'

kit_probe_tool() {  # the scratch kit's: exit 4 (not applicable here) for bwrap and natool; exit 3 hands the rest to the core
  case "${1:-}" in
    bwrap) echo "no user namespaces in this synthetic container"; echo "a second line never shown"; return 4 ;;
    natool) echo "natool only runs on a synthetic host"; return 4 ;;
    quiettool) return 0 ;;
    mocktool) echo "mocktool: works" ;;
    *) return 3 ;;
  esac
}
EOF
  printf '%s\n' "$a"
}
declare -A PLAIN=() NA=()
for m in web workspace; do
  PLAIN[$m]=$(copykit "plain-$m" "$m")
  NA[$m]=$(nakit "na-$m" "$m")
done

# ---- Helpers (tools and row copied from tests/test-tools-check.sh) ---------------------------------------------------
mkdir -p "$WORK/cwd"
cd "$WORK/cwd" || exit 2
tools() {  # tools <adapter> <stub dir> [VAR=value...]: kit-info tools
  local a=$1 s=$2; shift 2
  run env KIT_ADAPTER="$a" PATH="$s:$SYS" "$@" "$KI" tools </dev/null
}
ki_bash() {  # ki_bash <adapter> <stub dir> <body> [args...]: a child bash with lib/adapter.sh and lib/install/tools.sh
  local a=$1 s=$2 body=$3; shift 3
  run env KIT_ADAPTER="$a" PATH="$s:$SYS" bash -c 'set -uo pipefail; . "$1/lib/adapter.sh" || exit 9
    [[ -f "$1/lib/install/tools.sh" ]] || { echo "no lib/install/tools.sh"; exit 9; }
    . "$1/lib/install/tools.sh" || exit 9; shift; '"$body" _ "$CORE" "$@" </dev/null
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
eqk() {  # eqk <label> <got> <wanted>: eq, keeping $out for the checks after it (a failing eq replaces it)
  local o=$out
  eq "$@"
  out=$o
}
row_is() {  # row_is <label> <name> <status> <note>: the whole row, exactly
  local want
  want=$(printf '  %-10s %-10s %s' "$2" "$3" "$4")
  eqk "$1" "$(row_line "$2")" "$want"
}
last() { eqk "$1: the last line" "$(tail -n1 <<<"$out")" "$2"; }
note_of() {  # note_of <adapter> <name>: the tool's CHECK_TOOLS note, as ki_tools_list gives it
  local o=$out r=$rc n
  ki_bash "$1" "$S_OK" 'ki_tools_list'
  n=$(awk -F'\t' -v t="$2" '$1 == t { print $3 }' <<<"$out")
  out=$o rc=$r
  printf '%s\n' "$n"
}
with_version() {  # with_version <note> <version>: "<note> · <version>", or the version alone with no note
  if [[ -n "$1" ]]; then printf '%s · %s\n' "$1" "$2"; else printf '%s\n' "$2"; fi
}

# ---- R20: ok rows end with the probe's version line, on plain copies of both mocks ------------------------------------
for m in web workspace; do
  a=${PLAIN[$m]}
  n_git=$(note_of "$a" git); n_jq=$(note_of "$a" jq); n_bw=$(note_of "$a" bwrap)
  n_gl=$(note_of "$a" gitleaks); n_sg=$(note_of "$a" semgrep)
  [[ -n "$n_bw" && -n "$n_gl" && -n "$n_sg" ]] || { out="bwrap '$n_bw' gitleaks '$n_gl' semgrep '$n_sg'"; bad "$m: the core's notes are read"; }
  tools "$a" "$S_OK"
  T="$m, every tool working"
  code "$T: exit 0" 0
  last "$T" "All required tools work."
  for t in git jq claude bwrap gitleaks semgrep; do row "$T: shape" "$t" ok; done
  row_is "$T: git's row ends with its version line (R20)" git ok "$(with_version "$n_git" "git version 9.9.9")"
  row_is "$T: jq's row ends with its version line (R20)" jq ok "$(with_version "$n_jq" "jq-1.7.1")"
  row_is "$T: gitleaks' row, the version line av_gitleaks_ok read, after the note (R20)" gitleaks ok \
    "$(with_version "$n_gl" "v8.24.0")"
  row_is "$T: semgrep's row, semgrep --version's first line, after the note (R20)" semgrep ok \
    "$(with_version "$n_sg" "1.99.0")"
  row_is "$T: bwrap's probe prints nothing, so its row is the note alone (R20)" bwrap ok "$n_bw"
  hasnt "$T: only a probe's first line is shown" 'a second line never shown'
  if [[ $m == web ]]; then
    row_is "$T: the web mock's kit_probe_tool line after mocktool's note (R20)" mocktool ok \
      "$(with_version "$(note_of "$a" mocktool)" "mocktool: works")"
  fi
done

# ---- R19, R20: the scratch kits, whose kit_probe_tool exits 4 for bwrap (required) and natool (optional) -------------
for m in web workspace; do
  a=${NA[$m]}
  ki_bash "$a" "$S_OK" 'ki_tools_list'
  eq "$m scratch kit: bwrap is required there" "$(awk -F'\t' '$1 == "bwrap" { print $2 }' <<<"$out")" required
  eq "$m scratch kit: natool is optional there" "$(awk -F'\t' '$1 == "natool" { print $2 }' <<<"$out")" optional
  n_q=$(note_of "$a" quiettool); n_l=$(note_of "$a" longtool); n_git=$(note_of "$a" git)
  tools "$a" "$S_OK"
  T="$m scratch kit, nothing else wrong"
  code "$T: exit 0 (R19)" 0
  last "$T (R19)" "All required tools work."
  hasnt "$T: no Needs attention (R19)" '^Needs attention'
  row_is "$T: a required tool's exit 4 is -, with the probe's first line (R19)" bwrap - \
    "not applicable here: no user namespaces in this synthetic container"
  row_is "$T: an optional tool's exit 4 is -, with the probe's first line (R19)" natool - \
    "not applicable here: natool only runs on a synthetic host"
  hasnt "$T: only the exit-4 probe's first line is shown" 'a second line never shown'
  row_is "$T: a kit probe that prints nothing adds nothing (R20)" quiettool ok "$n_q"
  row_is "$T: a long version line is cut at 60 characters (R20)" longtool ok "$(with_version "$n_l" "$CUT")"
  hasnt "$T: nothing past the 60th character" "${LONG:0:61}"
  row_is "$T: the first non-empty line, alone with no note (R20)" blanktool ok "blanktool 2.0.0"
  row_is "$T: git's version, alone with no note (R20)" git ok "$(with_version "$n_git" "git version 9.9.9")"

  tools "$a" "$S_GITBAD"
  T="$m scratch kit, git broken"
  code "$T: exit 1" 1
  row "$T: git" git BROKEN 'libstub-na\.so'
  last "$T: only git needs attention, not the exit-4 tools (R19)" "Needs attention: git"
  row_is "$T: bwrap is still - (R19)" bwrap - "not applicable here: no user namespaces in this synthetic container"
done

# ---- The functions behind the rows (design.md §6) ----------------------------------------------------------------------
a=${NA[workspace]}
ki_bash "$a" "$S_OK" 'ki_probe bwrap; echo "rc=$?"'
has "ki_probe: kit_probe_tool's exit 4 is return 4" '^rc=4$'
eq "ki_probe: exit 4 prints the probe's first line" "$(grep -v '^rc=' <<<"$out")" "no user namespaces in this synthetic container"
ki_bash "$a" "$S_OK" 'ki_probe git; echo "rc=$?"'
has "ki_probe: a working core probe is return 0" '^rc=0$'
eq "ki_probe: return 0 prints the version line" "$(grep -v '^rc=' <<<"$out")" "git version 9.9.9"
ki_bash "$a" "$S_OK" 'ki_probe blanktool; echo "rc=$?"'
eq "ki_probe: the first non-empty line" "$(grep -v '^rc=' <<<"$out")" "blanktool 2.0.0"
ki_bash "$a" "$S_OK" 'ki_probe quiettool; echo "rc=$?"'
eq "ki_probe: a silent probe prints nothing" "$out" "rc=0"
ki_bash "$a" "$S_OK" 'av_gitleaks_ok; echo "rc=$?"'
eq "av_gitleaks_ok prints the version line it read, on success (R20)" "$out" "v8.24.0"$'\n'"rc=0"
ki_bash "$a" "$S_OK" 'av_semgrep_probe; echo "rc=$?"'
eq "av_semgrep_probe prints semgrep --version's first line, on success (R20)" "$out" "1.99.0"$'\n'"rc=0"

# ---- agent-verify paths: its tool rows are unchanged ------------------------------------------------------------------
P_PATHS="$S_PATHS:$CORE/bin:$SYS"
R="$WORK/web-repo"
new_git "$R" main || exit 2
mkdir -p "$R/.kit"
printf 'BASE_BRANCH=main\n' > "$R/.kit/mock.conf"
W="$WORK/ws"
mkdir -p "$W/.wskit"
printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
new_git "$W/src/a" main || exit 2
for m in web workspace; do
  d=$R; [[ $m == workspace ]] && d=$W
  out=$(cd "$d" && env PATH="$P_PATHS" KIT_ADAPTER="${PLAIN[$m]}" "$AV" paths 2>&1 </dev/null); rc=$?
  T="$m, agent-verify paths"
  code "$T: exit 0" 0
  has "$T: a tools: header" '^tools:[[:space:]]*$'
  for t in git jq semgrep gitleaks; do has "$T: '$t ok' ends the line" "^[[:space:]]+${t}[[:space:]]+ok[[:space:]]*\$"; done
  has "$T: code scanner is semgrep, nothing after it" '^code scanner: semgrep$'
  hasnt "$T: no version line in paths' output" '1\.99\.0|v8\.24\.0|·'
done

# ---- R21: ADAPTER.md documents exit 4 --------------------------------------------------------------------------------
out=$(grep -E '^\| `kit_probe_tool' "$CORE/ADAPTER.md")
has "ADAPTER.md has a kit_probe_tool row" 'kit_probe_tool'
has "ADAPTER.md's kit_probe_tool row documents exit 4 (R21)" 'exit 4'

finish
