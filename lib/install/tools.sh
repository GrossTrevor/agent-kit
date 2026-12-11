# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR
# kit-info tools (core-install R30-R35): probe every CHECK_TOOLS tool by running it, hint the fix, report; with
# --install, install what's missing or broken (never with sudo) and probe it again. Sourced by bin/kit-info's tools
# branch only, after lib/adapter.sh; defines functions only. The contract each function keeps is in
# tests/test-tools-check.sh's header (T9) and tests/test-tools-install.sh's (T10). The gitleaks and semgrep probes are
# lib/verify/scan.sh's, the generic hint lib/verify/tools.sh's: this file sources both and copies neither.
_KI_LIB=$(cd "${BASH_SOURCE[0]%/*}/.." && pwd)
# shellcheck source=../verify/tools.sh
. "$_KI_LIB/verify/tools.sh"
# shellcheck source=../verify/scan.sh
. "$_KI_LIB/verify/scan.sh"
# shellcheck source=common.sh
. "$_KI_LIB/install/common.sh"

# ki_tools_list: CHECK_TOOLS as name<TAB>required|optional<TAB>note, one tool a line. A later item for a name replaces
# the earlier one and keeps its place. A need other than optional reads as required.
ki_tools_list() {
  local line name need note
  local -a order=()
  local -A row=()
  while IFS= read -r line; do
    read -r name need note <<<"$line"
    [[ -n $name ]] || continue
    [[ $need == optional ]] || need=required
    [[ -n ${row[$name]+set} ]] || order+=("$name")
    row[$name]=$need$'\t'$note
  done < <(ka_get CHECK_TOOLS)
  for name in ${order[@]+"${order[@]}"}; do printf '%s\t%s\n' "$name" "${row[$name]}"; done
}

_ki_linux() { [[ $(uname -s 2>/dev/null) == Linux ]]; }

# _ki_timeout: KI_TOOL_TIMEOUT seconds when it's a whole number above 0, else 60.
_ki_timeout() { if [[ ${KI_TOOL_TIMEOUT:-} =~ ^[1-9][0-9]*$ ]]; then echo "$KI_TOOL_TIMEOUT"; else echo 60; fi; }

# _ki_run <seconds> <function> [args...]: the function in a child bash (the adapter and this file sourced), under
# timeout, stdin from /dev/null, stderr with stdout. Exit 124 is a timeout.
# shellcheck disable=SC2016  # the single quotes hold the child bash's body
_ki_run() {
  local t=$1; shift
  KIT_ADAPTER=${KA_FILE:-${KIT_ADAPTER:-}} timeout "$t" bash -c \
    '. "$1/adapter.sh" >/dev/null 2>&1 || exit 2; . "$1/install/tools.sh" || exit 2; shift; "$@"' _ "$_KI_LIB" "$@" </dev/null 2>&1
}

# _ki_core_probe <name>: the core's probe (R32), run by _ki_run.
_ki_core_probe() {
  case $1 in
    bwrap) _ki_linux || return 0; bwrap --ro-bind / / --dev /dev true ;;
    gitleaks) av_gitleaks_ok ;;
    semgrep) SEMGREP_ENABLE_VERSION_CHECK=0 SEMGREP_SEND_METRICS=off av_semgrep_probe ;;
    *) "$1" --version ;;
  esac
}

# ki_probe <name>: 0 it works (prints the probe's first non-empty line, the version, if any); 4 the kit says it's not
# applicable here (prints the probe's first line); 1 it doesn't (one line why; a timeout says so); 2 it isn't on PATH ("not installed").
ki_probe() {
  local name=$1 t out rc
  t=$(_ki_timeout)
  if ka_has kit_probe_tool; then
    out=$(_ki_run "$t" ka_call kit_probe_tool "$name"); rc=$?
    case $rc in
      0) grep -m1 -v '^[[:space:]]*$' <<<"$out" || true; return 0 ;;
      3) ;;
      4) head -n1 <<<"$out"; return 4 ;;
      124) echo "timed out after ${t}s"; return 1 ;;
      *) out=$(head -n1 <<<"$out"); echo "${out:-kit_probe_tool exited $rc}"; return 1 ;;
    esac
  fi
  command -v "$name" >/dev/null 2>&1 || { echo "not installed"; return 2; }
  out=$(_ki_run "$t" _ki_core_probe "$name"); rc=$?
  (( rc == 0 )) && { grep -m1 -v '^[[:space:]]*$' <<<"$out" || true; return 0; }
  (( rc == 124 )) && { echo "timed out after ${t}s"; return 1; }
  out=$(head -n1 <<<"$out"); echo "${out:-exit $rc}"; return 1
}

# ki_hint <name>: one fix line. The kit's kit_tool_hint first, then the core's own line for its six tools, then
# lib/verify/tools.sh's generic line.
ki_hint() {
  local h
  if h=$(ka_call kit_tool_hint "$1" 2>/dev/null </dev/null) && [[ -n $h ]]; then head -n1 <<<"$h"; return 0; fi
  case $1 in
    git|jq) echo "install $1 with your package manager" ;;
    claude) echo "install Claude Code, then open a new shell" ;;
    bwrap) echo "install bubblewrap with your package manager (Claude Code's sandbox needs it)" ;;
    gitleaks) echo "kit-info tools --install, or gitleaks $GITLEAKS_MIN_MAJOR.$GITLEAKS_MIN_MINOR or later from its releases" ;;
    semgrep) echo "kit-info tools --install, or: uv tool install semgrep" ;;
    *) reinstall_hint "$1" ;;
  esac
}

# _ki_bin: INSTALL_BIN, ~ expanded.
_ki_bin() { local b; ka_val b INSTALL_BIN; ki_expand "${b:-~/.local/bin}"; }

# _ki_gitleaks <bin>: the pinned release (GITLEAKS_VERSION, default 8.24.0) into <bin>, on Linux x64 or arm64 only.
_ki_gitleaks() {
  local bin=$1 v=${GITLEAKS_VERSION:-8.24.0} arch url tmp rc=1
  _ki_linux || { echo "gitleaks: no release build is installed off Linux; $(ki_hint gitleaks)"; return 1; }
  case $(uname -m 2>/dev/null) in
    x86_64|amd64) arch=x64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo "gitleaks: no release build for this architecture; $(ki_hint gitleaks)"; return 1 ;;
  esac
  [[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "GITLEAKS_VERSION isn't a version: $v"; return 1; }
  url="https://github.com/gitleaks/gitleaks/releases/download/v${v}/gitleaks_${v}_linux_${arch}.tar.gz"
  tmp=$(mktemp -d) || return 1
  if curl -fsSL -o "$tmp/gitleaks.tar.gz" "$url" && mkdir "$tmp/x" && tar -xzf "$tmp/gitleaks.tar.gz" -C "$tmp/x" gitleaks \
    && [[ -f $tmp/x/gitleaks && ! -L $tmp/x/gitleaks ]] && install -m 755 "$tmp/x/gitleaks" "$bin/gitleaks"; then rc=0; fi
  rm -rf "$tmp"
  return "$rc"
}

# _ki_semgrep: through uv, else pipx, else pip --user.
_ki_semgrep() {
  if command -v uv >/dev/null 2>&1; then uv tool install --force semgrep
  elif command -v pipx >/dev/null 2>&1; then pipx install --force semgrep
  elif command -v python3 >/dev/null 2>&1; then python3 -m pip install --user semgrep
  else echo "semgrep: no uv, pipx or python3 to install it with; $(ki_hint semgrep)"; return 1; fi
}

# ki_install <name>: 0 installed (the caller probes again), 1 not installed (one line: the command to run, or why).
# INSTALL_BIN is created and put first on PATH. The kit's kit_install_tool is asked first, with INSTALL_BIN (absolute)
# in its environment; its exit 3, or no such function, means the core's: gitleaks and semgrep are installed, every
# other tool only gets its install command printed. Nothing here runs sudo or a system package manager.
ki_install() {
  local name=$1 bin rc
  bin=$(_ki_bin)
  mkdir -p "$bin" || { echo "can't create $bin"; return 1; }
  if ka_has kit_install_tool; then
    INSTALL_BIN=$bin PATH=$bin:$PATH ka_call kit_install_tool "$name" </dev/null; rc=$?
    (( rc == 0 )) && return 0
    (( rc == 3 )) || return 1
  fi
  case $name in
    gitleaks) PATH=$bin:$PATH _ki_gitleaks "$bin" </dev/null ;;
    semgrep) PATH=$bin:$PATH _ki_semgrep </dev/null ;;
    *) echo "run: $(ki_hint "$name")"; return 1 ;;
  esac
}

_ki_row() { printf '  %-10s %-10s %s\n' "$1" "$2" "$3"; }

# ki_tools_run [--install]: the report on stdout. 0 every required tool works, 1 Needs attention, 2 usage.
ki_tools_run() {
  local a name need note why rc st install=0 user_path=$PATH bin first
  local -a attention=()
  for a in "$@"; do
    case $a in
      --install) install=1 ;;
      *) printf 'kit-info: tools: unknown argument %s (usage: kit-info tools [--install])\n' "$a" >&2; return 2 ;;
    esac
  done
  bin=$(_ki_bin)
  if (( install )); then mkdir -p "$bin" 2>/dev/null; export PATH="$bin:$PATH"; fi
  echo "Tools (probed, not just found):"
  while IFS=$'\t' read -r name need note; do
    if [[ $name == bwrap ]] && ! _ki_linux </dev/null; then continue; fi
    why=$(ki_probe "$name"); rc=$?
    if (( rc == 4 )); then _ki_row "$name" - "not applicable here: $why"; continue; fi
    if (( rc == 0 )); then
      [[ -n $why ]] && note="${note:+$note · }${why:0:60}"
      _ki_row "$name" ok "$note"; continue
    fi
    if (( install )) && ki_install "$name" >/dev/null 2>&1 </dev/null; then
      why=$(ki_probe "$name"); rc=$?
      if (( rc == 4 )); then _ki_row "$name" - "not applicable here: $why"; continue; fi
      if (( rc == 0 )); then _ki_row "$name" INSTALLED "$note"; continue; fi
    fi
    if [[ $need == optional ]]; then _ki_row "$name" - "$why${note:+ (optional: $note)}"; continue; fi
    st=BROKEN; (( rc == 2 )) && st=MISSING
    _ki_row "$name" "$st" "$why; fix: $(ki_hint "$name")"
    attention+=("$name")
  done < <(ki_tools_list)
  # R35: the probes may have run with INSTALL_BIN first; hooks and agent-verify use the user's PATH as it is.
  first=$(PATH=$user_path command -v gitleaks 2>/dev/null)
  if [[ -n $first && $first != "$bin/gitleaks" && -x $bin/gitleaks ]] \
    && PATH=$bin:$user_path ki_probe gitleaks >/dev/null && ! PATH=$user_path ki_probe gitleaks >/dev/null; then
    echo
    echo "gitleaks: your PATH finds $first first, which is too old; put $bin before ${first%/*} in PATH."
    [[ " ${attention[*]} " == *" gitleaks "* ]] || attention+=(gitleaks)
  fi
  echo
  if (( ${#attention[@]} )); then echo "Needs attention: ${attention[*]}"; return 1; fi
  echo "All required tools work."
}
