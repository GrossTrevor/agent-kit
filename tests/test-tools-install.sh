#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and stub bodies
# core-install T10 (R31 install, R33, R35): `kit-info tools --install`, ki_install and the PATH-order check, on both
# mocks. Every downloader and package manager (curl, wget, uv, pipx, python3, pip, sudo, apt-get, ...) is a stub first
# on a PATH mirror that holds none of the real ones, so nothing here can reach the network or the system.
#
# The contract (lib/install/tools.sh; T9's functions are as tests/test-tools-check.sh's header says):
#   ki_install <name>  exit 0: installed (the caller probes again); 1: not installed (it prints one line: the command
#                      to run, or why). It creates INSTALL_BIN (~ expanded) when missing. The kit's kit_install_tool is
#                      asked first (ka_call), stdin from /dev/null, with INSTALL_BIN (absolute) in its environment and
#                      first on PATH; its exit 0 is installed, 1 failed (the core doesn't try), 3 or no such function
#                      means the core's installer:
#                        gitleaks  on Linux (`uname -s`) x86_64 (x64) or aarch64 (arm64) (`uname -m`) only: curl fetches
#                                  https://github.com/gitleaks/gitleaks/releases/download/v<V>/gitleaks_<V>_linux_<arch>.tar.gz,
#                                  V = GITLEAKS_VERSION (an environment variable, not an adapter key), default 8.24.0,
#                                  and the archive's gitleaks goes to INSTALL_BIN/gitleaks, mode 755, alone (not the
#                                  archive's README or LICENSE). Anywhere else: the hint only, and curl is never run.
#                        semgrep   `uv tool install ... semgrep` when uv is on PATH, else `pipx install ... semgrep`, else
#                                  `python3 -m pip install --user ... semgrep` (or pip3/pip with install --user).
#                        any other tool: prints its install command (sudo may be written in it) and exits 1.
#                      Nothing is ever run with sudo, nor any system package manager. curl writes to stdout or to
#                      -o/--output <file>, with the URL as one argument.
#   ki_tools_run --install, i.e. `kit-info tools --install`: INSTALL_BIN created and first on PATH for every probe. Each
#                      tool whose probe fails, required or optional, gets ki_install, then is probed again: it works, so
#                      its row's status is INSTALLED; it still doesn't, so its row is what it would be without
#                      --install (MISSING or BROKEN with the re-probe's reason and ki_hint's line, or - when optional).
#                      A failure never stops the rest. Installers' own output never reaches the report. It writes
#                      nothing in $HOME outside INSTALL_BIN (the stub managers here write only there too) and nothing
#                      in the cwd.
#   R35                IF the gitleaks the user's own PATH (as kit-info was started) finds first is not INSTALL_BIN's,
#                      doesn't work (too old), and INSTALL_BIN's works, THEN a line before the last says to reorder
#                      PATH: it names `PATH`, the old one's path, and INSTALL_BIN (absolute or ~/ form). gitleaks then
#                      counts under `Needs attention:` (as `gitleaks` or `gitleaks-path`) and the exit is 1. No such
#                      line when the user's PATH already finds INSTALL_BIN's, or finds no other gitleaks.
# The web mock's kit_install_tool (tests/mocks/web/kit/adapter.sh, appended by T10): mockinst only, written to
# $INSTALL_BIN/mockinst (it answers --version); MOCK_INSTALL_FAIL makes it exit 1; any other name exits 3.
# Synthetic data only; needs no git history and no network.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset KI_TOOL_TIMEOUT GITLEAKS_VERSION MOCK_TOOL_BROKEN MOCK_INSTALL_FAIL MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK CHECK_TOOLS \
  INSTALL_BIN UV_TOOL_BIN_DIR PIPX_BIN_DIR PYTHONUSERBASE STUB_URL STUB_TARBALL STUB_OS STUB_ARCH STUB_MGR_FAIL

KI="$CORE/bin/kit-info"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
IB="$HOME/.local/bin"   # INSTALL_BIN: both mocks leave it at its default, ~/.local/bin
LOG="$WORK/log"
mkdir -p "$LOG" "$WORK/tmp"
STUBBED=(git jq claude bwrap gitleaks semgrep mocktool mockinst uname curl wget uv pipx python3 python pip pip3
  sudo doas apt apt-get dnf yum zypper pacman apk brew port snap)

# ---- A PATH mirror without any stubbed tool ---------------------------------------------------------------------------
SYS="$WORK/sys"
mkdir -p "$SYS"
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ "$d" == /* && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  ln -s "$d"/* "$SYS/" 2>/dev/null
done
for t in "${STUBBED[@]}"; do rm -f "$SYS/$t"; done
for t in timeout tar gzip mktemp; do
  [[ -x "$SYS/$t" ]] || { out=""; bad "$t is installed (the test needs it)"; finish; exit 1; }
done

# ---- The stubs --------------------------------------------------------------------------------------------------------
# Every stub records its arguments in $LOG/<name>, and records in $LOG/stdin when its stdin was open: everything here
# runs with a file of lines on stdin, which no probe or installer may read.
printf 'a line an installer must never read\nanother\n' > "$WORK/stdin.txt"
# uname is the exception: the real one never reads stdin, so its stub doesn't either (T9 calls it with stdin open).
mkstub() {  # mkstub <dir> <name> <body>
  local f="$1/$2"
  mkdir -p "$1"
  {
    printf '#!/bin/bash\n'
    printf 'printf "%%s\\n" "$*" >> "%s/%s"\n' "$LOG" "$2"
    [[ "$2" == uname ]] || printf 'if IFS= read -r -t 1 l; then echo "%s $*: stdin was open" >> "%s/stdin"; fi\n' "$2" "$LOG"
    printf '%s\n' "$3"
  } > "$f"
  chmod 755 "$f"
}
GL_OK='case "${1:-}" in version|--version) echo 8.24.0 ;; esac
exit 0'
GL_OLD='case "${1:-}" in
  version|--version) echo 8.10.0 ;;
  git|dir) echo "Error: unknown command \"$1\" for \"gitleaks\""; exit 1 ;;
esac
exit 0'
OK_BODY='echo "stub 1.0.0"; exit 0'
# A manager installs semgrep into its bin directory (uv's and pip's default is ~/.local/bin, INSTALL_BIN here).
mgr_body() {  # mgr_body <name> <bin dir expression> <words its install needs>
  printf '%s\n' "case \"\${1:-}\" in --version|-V) echo \"$1 0.0.0-stub\"; exit 0 ;; esac" \
    "for w in $3; do [[ \" \$* \" == *\" \$w \"* ]] || exit 1; done" \
    '[[ "$*" =~ (^|[[:space:]=])semgrep([[:space:]=<>~!]|$) ]] || exit 1' \
    "[[ -z \"\${STUB_MGR_FAIL:-}\" ]] || { echo \"$1: a synthetic failure\"; exit 1; }" \
    "d=$2; mkdir -p \"\$d\"; printf '%s\n' '#!/bin/sh' 'echo \"semgrep 1.0.0\"' > \"\$d/semgrep\"; chmod 755 \"\$d/semgrep\"" \
    'echo "STUB-MANAGER-CHATTER: installed semgrep"; exit 0'
}
# The downloaders and the system's package managers, always first on PATH.
DL="$WORK/stubs/dl"
mkstub "$DL" curl 'url="" o=""
while (( $# )); do
  case "$1" in
    -o|--output) o=${2:-}; shift ;;
    --*) ;;
    -*o) o=${2:-}; shift ;;
    http://*|https://*) url=$1 ;;
  esac
  shift
done
if [[ -n "$url" && "$url" == "${STUB_URL:-}" && -f "${STUB_TARBALL:-}" ]]; then
  if [[ -n "$o" ]]; then cat "$STUB_TARBALL" > "$o"; else cat "$STUB_TARBALL"; fi
  exit 0
fi
echo "curl: (22) The requested URL returned error: 404" >&2; exit 22'
mkstub "$DL" uname 's=${STUB_OS:-Linux} m=${STUB_ARCH:-x86_64}
case "${1:-}" in
  -m|--machine|-p|-i) echo "$m" ;;
  -a|--all) echo "$s stub-host 1.0 $m" ;;
  -sm|-ms) echo "$s $m" ;;
  *) echo "$s" ;;
esac'
for t in wget sudo doas apt apt-get dnf yum zypper pacman apk brew port snap; do
  mkstub "$DL" "$t" "echo \"$t \$*\" >> \"$WORK/never.log\"; echo \"$t: a stub that must never run\" >&2; exit 1"
done
MGR_UV="$WORK/stubs/mgr-uv" MGR_PIPX="$WORK/stubs/mgr-pipx" MGR_PIP="$WORK/stubs/mgr-pip" MGR_NONE="$WORK/stubs/mgr-none"
mkdir -p "$MGR_NONE"
mkstub "$MGR_UV" uv "$(mgr_body uv '${UV_TOOL_BIN_DIR:-$HOME/.local/bin}' 'tool install')"
for d in "$MGR_UV" "$MGR_PIPX"; do mkstub "$d" pipx "$(mgr_body pipx '${PIPX_BIN_DIR:-$HOME/.local/bin}' install)"; done
for d in "$MGR_UV" "$MGR_PIPX" "$MGR_PIP"; do
  for t in python3 pip3 pip; do
    mkstub "$d" "$t" "$(mgr_body "$t" '${PYTHONUSERBASE:-$HOME/.local}/bin' 'install --user')"
  done
done
# The tools, by set.
toolset() {  # toolset <set> <tool>=<ok|gl-ok|gl-old>...: prints the directory
  local d="$WORK/stubs/$1" a b; shift
  mkdir -p "$d"
  for a in "$@"; do
    case "${a#*=}" in gl-ok) b=$GL_OK ;; gl-old) b=$GL_OLD ;; *) b=$OK_BODY ;; esac
    mkstub "$d" "${a%%=*}" "$b"
  done
  printf '%s\n' "$d"
}
T_BASE=$(toolset base git=ok jq=ok claude=ok bwrap=ok)              # no gitleaks, no semgrep
T_NOJQ=$(toolset nojq git=ok claude=ok bwrap=ok)
T_NONE=$(toolset none)
T_OLDGL=$(toolset oldgl gitleaks=gl-old)
T_SG=$(toolset sg semgrep=ok)

# The release archives: the shape of gitleaks' own (gitleaks, LICENSE, README.md at the top).
mktarball() {  # mktarball <name> <gitleaks body>
  local d="$WORK/tar/$1"
  mkdir -p "$d"
  printf '#!/bin/bash\n%s\n' "$2" > "$d/gitleaks"; chmod 755 "$d/gitleaks"
  printf 'synthetic licence text\n' > "$d/LICENSE"; printf '# synthetic readme\n' > "$d/README.md"
  tar -czf "$WORK/tar/$1.tar.gz" -C "$d" gitleaks LICENSE README.md || exit 2
}
mktarball good "$GL_OK"
mktarball old "$GL_OLD"
TAR_GOOD="$WORK/tar/good.tar.gz" GL_GOOD_BIN="$WORK/tar/good/gitleaks"
url_for() { printf 'https://github.com/gitleaks/gitleaks/releases/download/v%s/gitleaks_%s_linux_%s.tar.gz\n' "$1" "$1" "$2"; }
URL_X64=$(url_for 8.24.0 x64)

# Kits built from the mocks with one CHECK_TOOLS line of their own (the mocks' confs are never edited).
mkkit() {  # mkkit <name> <mock> <CHECK_TOOLS item>: prints the copy's adapter.conf
  local k="$WORK/kits/$1"
  mkdir -p "$k"; cp -R "$CORE/tests/mocks/$2/kit" "$k/" || exit 2
  printf 'CHECK_TOOLS=%s\n' "$3" >> "$k/kit/adapter.conf"
  printf '%s\n' "$k/kit/adapter.conf"
}
WEBI_A=$(mkkit webinst web "mockinst required the mock's installable tool")
WSI_A=$(mkkit wsinst workspace "mockinst required a tool the core can't install")
# A kit (from the workspace mock) whose kit_install_tool claims gitleaks and fails: exit 1, so the core mustn't try.
WSF_A=$(mkkit wsfail workspace "mockinst optional unused here")
cat >> "${WSF_A%/*}/adapter.sh" <<'EOF'

kit_install_tool() {  # this kit's own gitleaks install, which fails
  [[ "${1:-}" == gitleaks ]] || return 3
  echo "gitleaks: the kit's own install failed"; return 1
}
EOF

# ---- Helpers ----------------------------------------------------------------------------------------------------------
mkdir -p "$WORK/cwd/sub" "$HOME/.config"
cd "$WORK/cwd" || exit 2
printf 'synthetic\n' > "$HOME/.config/keep.txt"
printf 'synthetic\n' > "$WORK/cwd/sub/keep.txt"
# $HOME's listing without INSTALL_BIN, and without ~ and ~/.local themselves, whose times change when it's made.
snap_home() { (cd "$HOME" && find . -printf '%p %y %s %m %T@\n' | grep -vE '^\.(/\.local(/bin(/[^ ]*)?)?)? ' | LC_ALL=C sort); }
snap() { (cd "$1" && find . -printf '%p %y %s %m %T@\n' | LC_ALL=C sort); }
h0=$(snap_home); c0=$(snap "$WORK/cwd")

fresh() { rm -rf "$HOME/.local" "${LOG:?}"/*; }   # a fresh INSTALL_BIN and empty call logs
calls() { if [[ -f "$LOG/$1" ]]; then cat "$LOG/$1"; fi; }
tools() {  # tools <adapter> <PATH> [VAR=value...] -- [args]: kit-info tools --install, stdin a file of lines
  local a=$1 p=$2; shift 2
  local -a vars=()
  while (( $# )) && [[ "$1" != -- ]]; do vars+=("$1"); shift; done
  [[ "${1:-}" == -- ]] && shift
  run env KIT_ADAPTER="$a" PATH="$p" TMPDIR="$WORK/tmp" ${vars[@]+"${vars[@]}"} "$KI" tools "$@" < "$WORK/stdin.txt"
}
ki_bash() {  # ki_bash <adapter> <PATH> <body> [args...]: a child bash with lib/adapter.sh and lib/install/tools.sh
  local a=$1 p=$2 body=$3; shift 3
  run env KIT_ADAPTER="$a" PATH="$p" TMPDIR="$WORK/tmp" bash -c 'set -uo pipefail; . "$1/lib/adapter.sh" || exit 9
    . "$1/lib/install/tools.sh" || exit 9; declare -F ki_install >/dev/null || { echo "no ki_install"; exit 9; }
    shift; '"$body" _ "$CORE" "$@" < "$WORK/stdin.txt"
}
row_line() { grep -E "^  $1 " <<<"$out" | head -n1; }
row() {  # row <label> <name> <status> [<note regex>]
  local line want
  line=$(row_line "$2"); want=$(printf '  %-10s %-10s' "$2" "$3")
  if [[ "${line:0:23}" == "$want" && ( ${#line} -le 23 || "${line:23:1}" == " " ) ]]; then ok
  else bad "$1: $2's row is '  %-10s %-10s %s' with status $3 (got: '$line')"; fi
  [[ -n "${4:-}" ]] || return 0
  if grep -qE -- "$4" <<<"${line:24}"; then ok; else bad "$1: $2's note matches /$4/ (got: '${line:24}')"; fi
}
row_has_hint() {  # row_has_hint <label> <adapter> <PATH> <name>: the row's note holds ki_hint's line
  local line saved=$out h
  line=$(row_line "$4")
  ki_bash "$2" "$3" 'ki_hint "$1"' "$4"; h=$(head -n1 <<<"$out")
  if [[ -n "$h" ]] && grep -qF -- "$h" <<<"$line"; then ok
  else out="row: $line"$'\n'"hint: $h"; bad "$1: $4's row holds ki_hint $4's line"; fi
  out=$saved
}
header() { eq "$1: the first line is the header" "$(head -n1 <<<"$out")" "Tools (probed, not just found):"; }
last() { eq "$1: the last line" "$(tail -n1 <<<"$out")" "$2"; }
quiet() {  # quiet <label>: nothing ran that never may, no stub read stdin, no installer's chatter in the report
  local t saved=$out s=""
  for t in sudo doas apt apt-get dnf yum zypper pacman apk brew port snap wget; do
    [[ -f "$LOG/$t" ]] && s+="$t: $(cat "$LOG/$t")"$'\n'
  done
  if [[ -z "$s" ]]; then ok; else out=$s; bad "$1: sudo, a system package manager and wget never run (R33)"; fi
  if [[ ! -s "$LOG/stdin" ]]; then ok; else out=$(cat "$LOG/stdin"); bad "$1: no installer or probe read stdin"; fi
  out=$saved
  hasnt "$1: installers' own output stays out of the report" 'STUB-MANAGER-CHATTER'
}
urls() { calls curl | grep -oE 'https?://[^ ]+' | LC_ALL=C sort -u; }
is_gitleaks_from() {  # is_gitleaks_from <label> <archive's gitleaks>: INSTALL_BIN holds it, executable, alone
  if [[ -f "$IB/gitleaks" && -x "$IB/gitleaks" ]] && cmp -s "$IB/gitleaks" "$2"; then ok
  else out=$(ls -la "$IB" 2>&1); bad "$1: INSTALL_BIN/gitleaks is the archive's gitleaks, executable"; fi
  if [[ ! -e "$IB/README.md" && ! -e "$IB/LICENSE" ]]; then ok
  else out=$(ls -la "$IB" 2>&1); bad "$1: only gitleaks from the archive lands in INSTALL_BIN"; fi
}

# ---- gitleaks from the pinned release, semgrep through uv: both INSTALLED, on both mocks (R33) --------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  fresh
  P="$T_BASE:$DL:$MGR_UV:$SYS"
  tools "$a" "$P" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
  code "$m, --install: exit 0" 0
  header "$m, --install"
  for t in git jq claude bwrap; do row "$m, --install: a working tool stays ok" "$t" ok; done
  row "$m, --install: gitleaks from its release (R33)" gitleaks INSTALLED
  row "$m, --install: semgrep through uv (R33)" semgrep INSTALLED
  last "$m, --install (R34)" "All required tools work."
  hasnt "$m, --install: no Needs attention" '^Needs attention'
  is_gitleaks_from "$m, --install" "$GL_GOOD_BIN"
  eq "$m, --install: curl fetched only the pinned 8.24.0 x64 release" "$(urls)" "$URL_X64"
  eq "$m, --install: curl ran once" "$(calls curl | grep -c .)" 1
  out=$(calls uv); has "$m, --install: uv tool install ... semgrep" '(^| )tool install( .*)? semgrep'
  eq "$m, --install: pipx isn't used while uv is there" "$(calls pipx)" ""
  eq "$m, --install: pip isn't used while uv is there" "$(calls python3)$(calls pip3)$(calls pip)" ""
  if [[ -x "$IB/semgrep" ]]; then ok; else out=$(ls -la "$IB" 2>&1); bad "$m, --install: semgrep is in INSTALL_BIN"; fi
  quiet "$m, --install"
  tools "$a" "$P" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
  row "$m, --install again: gitleaks now ok" gitleaks ok
  row "$m, --install again: semgrep now ok" semgrep ok
  eq "$m, --install again: nothing downloaded twice" "$(calls curl | grep -c .)" 1
done

# ---- GITLEAKS_VERSION and the architecture change the URL ----------------------------------------------------------------
fresh
URL_ARM=$(url_for 8.30.1 arm64)
tools "$WS_A" "$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" STUB_URL="$URL_ARM" STUB_TARBALL="$TAR_GOOD" STUB_ARCH=aarch64 \
  GITLEAKS_VERSION=8.30.1 -- --install
code "GITLEAKS_VERSION=8.30.1 on aarch64: exit 0" 0
row "GITLEAKS_VERSION=8.30.1 on aarch64" gitleaks INSTALLED
eq "GITLEAKS_VERSION=8.30.1 on aarch64: the 8.30.1 arm64 URL" "$(urls)" "$URL_ARM"
is_gitleaks_from "GITLEAKS_VERSION=8.30.1 on aarch64" "$GL_GOOD_BIN"
quiet "GITLEAKS_VERSION=8.30.1 on aarch64"
fresh
URL_X64B=$(url_for 8.21.2 x64)
tools "$WEB_A" "$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" STUB_URL="$URL_X64B" STUB_TARBALL="$TAR_GOOD" GITLEAKS_VERSION=8.21.2 -- --install
row "web, GITLEAKS_VERSION=8.21.2 on x86_64" gitleaks INSTALLED
eq "web, GITLEAKS_VERSION=8.21.2 on x86_64: the 8.21.2 x64 URL" "$(urls)" "$URL_X64B"

# ---- semgrep: pipx when uv is absent, then pip --user ----------------------------------------------------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  fresh
  cp "$GL_GOOD_BIN" "$WORK/stubs/base/gitleaks"
  tools "$a" "$T_BASE:$DL:$MGR_PIPX:$SYS" -- --install
  code "$m, no uv: exit 0" 0
  row "$m, no uv: semgrep through pipx (R33)" semgrep INSTALLED
  out=$(calls pipx); has "$m, no uv: pipx install ... semgrep" '(^| )install( .*)? semgrep'
  eq "$m, no uv: pip isn't used while pipx is there" "$(calls python3)$(calls pip3)$(calls pip)" ""
  fresh
  tools "$a" "$T_BASE:$DL:$MGR_PIP:$SYS" -- --install
  code "$m, no uv, no pipx: exit 0" 0
  row "$m, no uv, no pipx: semgrep through pip --user (R33)" semgrep INSTALLED
  out=$(calls python3; calls pip3; calls pip); has "$m, no uv, no pipx: pip install --user semgrep" 'install( .*)? semgrep'
  has "$m, no uv, no pipx: with --user" '(^| )--user( |$)'
  quiet "$m, semgrep without uv"
  rm -f "$WORK/stubs/base/gitleaks"
done

# ---- Off Linux, or another architecture: the hint only, and curl never runs ----------------------------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  combos=(Darwin=arm64 Linux=armv7l); [[ $m == workspace ]] && combos=(Darwin=x86_64 Linux=riscv64)
  for os_arch in "${combos[@]}"; do
    fresh
    tools "$a" "$T_BASE:$DL:$MGR_UV:$SYS" STUB_OS="${os_arch%%=*}" STUB_ARCH="${os_arch#*=}" \
      STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
    code "$m, $os_arch: exit 1" 1
    row "$m, $os_arch: gitleaks stays MISSING (R33)" gitleaks MISSING 'not installed'
    row_has_hint "$m, $os_arch: with its hint" "$a" "$T_BASE:$DL:$MGR_UV:$SYS" gitleaks
    eq "$m, $os_arch: curl never ran" "$(calls curl)" ""
    if [[ ! -e "$IB/gitleaks" ]]; then ok; else bad "$m, $os_arch: no gitleaks in INSTALL_BIN"; fi
    row "$m, $os_arch: the rest go on: semgrep still through uv" semgrep INSTALLED
    last "$m, $os_arch" "Needs attention: gitleaks"
    quiet "$m, $os_arch"
  done
done

# ---- A failing install: MISSING or BROKEN with the hint, and the rest go on -------------------------------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  fresh
  P="$T_NOJQ:$DL:$MGR_UV:$SYS"
  tools "$a" "$P" STUB_URL="https://example.invalid/not-this" STUB_TARBALL="$TAR_GOOD" STUB_MGR_FAIL=1 -- --install
  code "$m, failing installs: exit 1" 1
  row "$m, failing installs: jq, which the core can't install" jq MISSING 'not installed'
  row_has_hint "$m, failing installs: jq's hint" "$a" "$P" jq
  row "$m, failing installs: gitleaks whose download fails" gitleaks MISSING 'not installed'
  row_has_hint "$m, failing installs: gitleaks' hint" "$a" "$P" gitleaks
  row "$m, failing installs: semgrep (optional) whose uv fails" semgrep - 'not installed'
  out2=$out
  eq "$m, failing installs: gitleaks was still tried after jq" "$(urls)" "$URL_X64"
  out=$(calls uv); has "$m, failing installs: semgrep was still tried after gitleaks" 'semgrep'
  out=$out2
  last "$m, failing installs (R34)" "Needs attention: jq gitleaks"
  if [[ ! -e "$IB/gitleaks" && ! -e "$IB/semgrep" ]]; then ok; else out=$(ls -la "$IB"); bad "$m, failing installs: nothing in INSTALL_BIN"; fi
  quiet "$m, failing installs"
  # An install that "works" but whose tool still doesn't: the re-probe makes it BROKEN, never INSTALLED.
  fresh
  tools "$a" "$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" STUB_URL="$URL_X64" STUB_TARBALL="$WORK/tar/old.tar.gz" -- --install
  code "$m, an installed gitleaks 8.10: exit 1" 1
  row "$m, an installed gitleaks 8.10 is probed again: BROKEN (R33)" gitleaks BROKEN '8\.10'
  row_has_hint "$m, an installed gitleaks 8.10: its hint" "$a" "$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" gitleaks
  last "$m, an installed gitleaks 8.10" "Needs attention: gitleaks"
done

# ---- Nothing installs a system tool, and nothing runs sudo ------------------------------------------------------------------
fresh
P="$T_NONE:$DL:$MGR_NONE:$SYS"
tools "$WS_A" "$P" -- --install
code "nothing on PATH, --install: exit 1" 1
for t in git jq claude bwrap gitleaks; do
  row "nothing on PATH, --install: $t stays MISSING" "$t" MISSING 'not installed'
  row_has_hint "nothing on PATH, --install: $t's hint" "$WS_A" "$P" "$t"
done
last "nothing on PATH, --install" "Needs attention: git jq claude bwrap gitleaks"
quiet "nothing on PATH, --install"
for t in git jq claude bwrap; do
  fresh
  ki_bash "$WS_A" "$P" 'ki_install "$1"; echo "rc=$?"' "$t"
  has "ki_install $t: exit 1, the core only prints its command" '^rc=1$'
  eq "ki_install $t: one line" "$(grep -vc '^rc=' <<<"$out")" 1
  quiet "ki_install $t"
done

# ---- ki_install directly ----------------------------------------------------------------------------------------------------
fresh
ki_bash "$WS_A" "$T_BASE:$DL:$MGR_NONE:$SYS" 'STUB_URL=$1 STUB_TARBALL=$2 ki_install gitleaks; echo "rc=$?"' "$URL_X64" "$TAR_GOOD"
has "ki_install gitleaks on Linux x64: exit 0" '^rc=0$'
is_gitleaks_from "ki_install gitleaks, INSTALL_BIN created" "$GL_GOOD_BIN"
fresh
ki_bash "$WS_A" "$T_BASE:$DL:$MGR_NONE:$SYS" 'STUB_OS=Darwin STUB_URL=$1 STUB_TARBALL=$2 ki_install gitleaks; echo "rc=$?"' "$URL_X64" "$TAR_GOOD"
has "ki_install gitleaks off Linux: exit 1" '^rc=1$'
eq "ki_install gitleaks off Linux: one line" "$(grep -vc '^rc=' <<<"$out")" 1
eq "ki_install gitleaks off Linux: curl never ran" "$(calls curl)" ""
fresh
ki_bash "$WS_A" "$T_BASE:$DL:$MGR_UV:$SYS" 'ki_install semgrep; echo "rc=$?"'
has "ki_install semgrep with uv: exit 0" '^rc=0$'

# ---- The web mock's kit_install_tool, and its exit 3 (R31) --------------------------------------------------------------------
fresh
P="$T_BASE:$DL:$MGR_UV:$SYS"
tools "$WEBI_A" "$P" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
code "web, kit_install_tool: exit 0" 0
row "web, kit_install_tool installs its own tool (R31)" mockinst INSTALLED
if [[ -x "$IB/mockinst" ]]; then ok; else out=$(ls -la "$IB" 2>&1); bad "web, kit_install_tool wrote INSTALL_BIN/mockinst"; fi
row "web, kit_install_tool's exit 3 hands gitleaks to the core (R31)" gitleaks INSTALLED
eq "web, kit_install_tool's exit 3: the core fetched the pinned release" "$(urls)" "$URL_X64"
row "web, kit_install_tool's exit 3 hands semgrep to the core" semgrep INSTALLED
last "web, kit_install_tool" "All required tools work."
quiet "web, kit_install_tool"
fresh
tools "$WEBI_A" "$P" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" MOCK_INSTALL_FAIL=synthetic -- --install
code "web, kit_install_tool fails: exit 1" 1
row "web, kit_install_tool fails: mockinst stays MISSING" mockinst MISSING 'not installed'
row_has_hint "web, kit_install_tool fails: mockinst's hint" "$WEBI_A" "$P" mockinst
row "web, kit_install_tool fails: the rest go on" gitleaks INSTALLED
last "web, kit_install_tool fails" "Needs attention: mockinst"
if [[ ! -e "$IB/mockinst" ]]; then ok; else bad "web, kit_install_tool fails: no mockinst in INSTALL_BIN"; fi
fresh
ki_bash "$WEBI_A" "$P" 'ki_install mockinst; echo "rc=$?"'
has "ki_install mockinst on the web mock: exit 0" '^rc=0$'
if [[ -x "$IB/mockinst" ]]; then ok; else out=$(ls -la "$IB" 2>&1); bad "ki_install mockinst: kit_install_tool got INSTALL_BIN, created"; fi
fresh
tools "$WSI_A" "$P" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
code "workspace, no kit_install_tool: exit 1" 1
row "workspace, no kit_install_tool: the core doesn't install mockinst" mockinst MISSING 'not installed'
last "workspace, no kit_install_tool" "Needs attention: mockinst"
quiet "workspace, no kit_install_tool"
fresh
tools "$WSF_A" "$P" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
code "a kit_install_tool that fails for gitleaks: exit 1" 1
row "a kit_install_tool that fails for gitleaks: gitleaks stays MISSING" gitleaks MISSING 'not installed'
eq "a kit_install_tool that fails (exit 1): the core doesn't try its own (R31)" "$(calls curl)" ""
row "a kit_install_tool that fails for gitleaks: its exit 3 still hands semgrep to the core" semgrep INSTALLED

# ---- R35: an old gitleaks first on the user's PATH, a working one in INSTALL_BIN ----------------------------------------------
for m in web workspace; do
  a=$WEB_A; [[ $m == workspace ]] && a=$WS_A
  fresh
  mkdir -p "$IB"; cp "$GL_GOOD_BIN" "$IB/gitleaks"
  tools "$a" "$T_OLDGL:$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" -- --install
  code "$m, R35: exit 1" 1
  row "$m, R35: INSTALL_BIN's gitleaks works" gitleaks ok
  line=$(grep -F "$T_OLDGL" <<<"$out" | grep -E '(^|[^A-Za-z])PATH([^A-Za-z]|$)' | head -n1)
  if [[ -n "$line" ]]; then ok; else bad "$m, R35: a line names the old gitleaks and says to reorder PATH"; fi
  if [[ "$line" == *"$IB"* || "$line" == *"~/.local/bin"* ]]; then ok
  else out=$line; bad "$m, R35: the line names INSTALL_BIN"; fi
  has "$m, R35: gitleaks counts under Needs attention" '^Needs attention: (.* )?gitleaks(-path)?( |$)'
  eq "$m, R35: Needs attention is still the last line" "$(tail -n1 <<<"$out" | grep -c '^Needs attention: ')" 1
  eq "$m, R35: INSTALL_BIN's gitleaks is left as it was" "$(cmp -s "$IB/gitleaks" "$GL_GOOD_BIN" && echo same)" same
  eq "$m, R35: nothing downloaded" "$(calls curl)" ""
  quiet "$m, R35"
  # The user's PATH finds INSTALL_BIN's first: no reorder line.
  tools "$a" "$IB:$T_OLDGL:$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" -- --install
  code "$m, R35, INSTALL_BIN first already: exit 0" 0
  hasnt "$m, R35, INSTALL_BIN first already: no reorder line" "$T_OLDGL"
  last "$m, R35, INSTALL_BIN first already" "All required tools work."
  # No other gitleaks on the user's PATH: no reorder line.
  tools "$a" "$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" -- --install
  code "$m, R35, no other gitleaks: exit 0" 0
  last "$m, R35, no other gitleaks" "All required tools work."
done
# An old gitleaks first, none in INSTALL_BIN: --install puts one there, and then the reorder line too.
fresh
tools "$WS_A" "$T_OLDGL:$T_BASE:$T_SG:$DL:$MGR_NONE:$SYS" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD" -- --install
code "R35 after an install: exit 1" 1
is_gitleaks_from "R35 after an install" "$GL_GOOD_BIN"
line=$(grep -F "$T_OLDGL" <<<"$out" | grep -E '(^|[^A-Za-z])PATH([^A-Za-z]|$)' | head -n1)
if [[ -n "$line" ]]; then ok; else bad "R35 after an install: the reorder line"; fi
has "R35 after an install: gitleaks counts under Needs attention" '^Needs attention: (.* )?gitleaks(-path)?( |$)'

# ---- Without --install nothing is installed ----------------------------------------------------------------------------------
fresh
tools "$WS_A" "$T_BASE:$DL:$MGR_UV:$SYS" STUB_URL="$URL_X64" STUB_TARBALL="$TAR_GOOD"
code "no --install: exit 1" 1
row "no --install: gitleaks MISSING" gitleaks MISSING
eq "no --install: curl never ran" "$(calls curl)" ""
eq "no --install: uv never ran" "$(calls uv)" ""

# ---- It wrote nothing outside INSTALL_BIN (R33), and nothing in the cwd --------------------------------------------------------
eq "\$HOME holds nothing new outside INSTALL_BIN" "$(snap_home)" "$h0"
eq "the cwd is unchanged" "$(snap "$WORK/cwd")" "$c0"
if [[ ! -e "$WORK/never.log" ]]; then ok; else out=$(cat "$WORK/never.log"); bad "sudo, a system package manager or wget never ran, anywhere above (R33)"; fi

finish
