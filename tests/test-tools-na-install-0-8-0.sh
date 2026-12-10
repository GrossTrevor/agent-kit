#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch kit's literal text
# core-0-8-0-verify review r1, finding 6 (R19): `kit-info tools --install` reads a kit probe's exit 4 ("not applicable
# here") after the install too. A scratch kit (a copy of the workspace mock's, never an edit of it) has a required tool
# whose probe fails before its install and exits 4 once the kit's kit_install_tool ran; the row must be
# "  <name> - not applicable here: <the probe's line>", the tool never in Needs attention, and with nothing else wrong the
# run ends "All required tools work." and exits 0 (it used to print BROKEN, list the tool and exit 1). Controls: a tool
# whose probe fails and then works is INSTALLED; a tool whose probe exits 4 at once is the same "not applicable" row;
# a required tool whose install leaves it failing is still BROKEN and in Needs attention (exit 1).
# Stubs first on a PATH mirror that holds none of the probed tools; nothing reaches the network; INSTALL_BIN is a scratch
# directory. Synthetic data only; no git history needed; no elapsed time measured.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset KI_TOOL_TIMEOUT GITLEAKS_VERSION MOCK_TOOL_BROKEN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK CHECK_TOOLS SKIP \
  AGENT_VERIFY_SKIP VERIFY_STACKS FORMATTERS REQUIRED_TOOLS VERIFY_STAMP INSTALL_BIN
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK"
KI="$CORE/bin/kit-info"
[[ -f "$CORE/tests/mocks/workspace/kit/adapter.conf" ]] || { out=""; bad "the workspace mock exists"; finish; exit 1; }

# ---- A PATH mirror without the probed tools, and stubs ---------------------------------------------------------------
HIDE=(claude bwrap gitleaks semgrep docker tlc node make mocktool instna instok instfail natool)
SYS="$WORK/sys"
mkdir -p "$SYS"
IFS=: read -ra path_dirs <<<"$PATH"
for d in "${path_dirs[@]}"; do
  [[ "$d" == /* && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  find "$d" -mindepth 1 -maxdepth 1 ! -type d -print0 2>/dev/null | xargs -0 -r ln -s -t "$SYS" -- 2>/dev/null
done
for t in "${HIDE[@]}"; do rm -f "$SYS/$t"; done
[[ -e "$SYS/timeout" ]] || { out=""; bad "precondition: timeout is on this box's PATH"; finish; exit 1; }
S="$WORK/stubs"; mkdir -p "$S"
stub() {  # stub <name> <body>
  printf '#!/bin/bash\n%s\n' "$2" > "$S/$1"; chmod +x "$S/$1"
}
stub git 'echo "git version 9.9.9"; exit 0'
stub jq 'echo "jq-1.7.1"; exit 0'
stub claude 'echo "claude 1.0.0 (synthetic)"; exit 0'
stub bwrap '[[ "${1:-}" == --version ]] && echo "bubblewrap 0.9.0"; exit 0'
stub gitleaks 'case "${1:-}" in version|--version) echo "v8.24.0" ;; git|dir) echo "Usage: gitleaks $1" ;; esac; exit 0'
stub semgrep 'for a in "$@"; do [[ "$a" == --version ]] && { echo "1.99.0"; exit 0; }; done; exit 0'

# ---- The scratch kit -------------------------------------------------------------------------------------------------
IB="$WORK/ibin"
STATE="$WORK/state"; mkdir -p "$STATE"
mkkit() {  # mkkit <name> <CHECK_TOOLS line>...: a copy of the workspace mock's kit; prints its adapter.conf
  local k="$WORK/kits/$1" l; shift
  mkdir -p "$k" && cp -R "$CORE/tests/mocks/workspace/kit" "$k/" || exit 2
  printf 'INSTALL_BIN=%s\n' "$IB" >> "$k/kit/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$k/kit/adapter.conf"; done
  {
    printf '\nstate=%q\n' "$STATE"
    cat <<'EOF'
kit_probe_tool() {  # instna: fails until installed, then exit 4; instok: fails until installed, then works;
  # instfail: always fails; natool: exit 4 at once; anything else: the core's probe
  case "${1:-}" in
    instna) if [[ -f "$state/instna.done" ]]; then echo "disabled on this synthetic host"; return 4; fi
            echo "instna initial probe failed"; return 1 ;;
    instok) if [[ -f "$state/instok.done" ]]; then echo "instok 1.0.0"; return 0; fi
            echo "instok initial probe failed"; return 1 ;;
    instfail) echo "instfail still failing"; return 1 ;;
    natool) echo "natool not applicable on this synthetic host"; return 4 ;;
    *) return 3 ;;
  esac
}
kit_install_tool() {  # instna, instok and instfail "install" by leaving a marker; anything else is the core's
  case "${1:-}" in
    instna|instok|instfail) : > "$state/$1.done"; return 0 ;;
    *) return 3 ;;
  esac
}
kit_tool_hint() { printf 'synthetic hint for %s\n' "$1"; }
EOF
  } >> "$k/kit/adapter.sh"
  printf '%s\n' "$k/kit/adapter.conf"
}
row_line() { grep -E "^  $1 " <<<"$out" | head -n1; }
rowis() {  # rowis <label> <name> <status> <note>: the whole row, exactly
  local want got; want=$(printf '  %-10s %-10s %s' "$2" "$3" "$4"); got=$(row_line "$2")
  if [[ "$got" == "$want" ]]; then ok; else out="got:    '$got'"$'\n'"wanted: '$want'"$'\n'"$out"; bad "$1"; fi
}
tools() {  # tools <adapter>: kit-info tools --install, stdin /dev/null
  rm -rf "$STATE" "$IB"; mkdir -p "$STATE"
  run env KIT_ADAPTER="$1" PATH="$S:$SYS" "$KI" tools --install </dev/null
}
mkdir -p "$WORK/cwd"
cd "$WORK/cwd" || exit 2

# ---- The finding: a required tool whose probe exits 4 after the install --------------------------------------------------
A=$(mkkit na 'CHECK_TOOLS=instna required fails, installs, then not applicable' \
  'CHECK_TOOLS=instok required fails, installs, then works' 'CHECK_TOOLS=natool required not applicable at once')
tools "$A"
code "--install, a probe that exits 4 after the install: exit 0" 0
rowis "after the install, exit 4 is 'not applicable here', whatever the need (R19)" instna - \
  'not applicable here: disabled on this synthetic host'
rowis "control: a tool that works after the install is INSTALLED" instok INSTALLED 'fails, installs, then works'
rowis "control: exit 4 on the first probe is the same row" natool - 'not applicable here: natool not applicable on this synthetic host'
hasnt "instna is not BROKEN" '^  instna +BROKEN'
hasnt "no Needs attention" '^Needs attention'
eq "the run ends 'All required tools work.'" "$(tail -n1 <<<"$out")" 'All required tools work.'

# ---- Control: a required tool still failing after the install is BROKEN and needs attention -----------------------------
B=$(mkkit broken 'CHECK_TOOLS=instna required fails, installs, then not applicable' \
  'CHECK_TOOLS=instfail required fails and keeps failing')
tools "$B"
code "a tool that still fails after the install: exit 1" 1
has "instfail is BROKEN" '^  instfail +BROKEN +instfail still failing; fix: synthetic hint for instfail'
has "Needs attention names instfail only" '^Needs attention: instfail$'
rowis "instna is still 'not applicable' next to it" instna - 'not applicable here: disabled on this synthetic host'

finish
