#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub and adapter bodies are literal text: nothing may expand when they're written
# full and paths ask the kit's kit_probe_tool about semgrep first (core-0-8-0-verify T6: R10; design.md §4). Driver runs
# call the core's driver by path ("$CORE/bin/agent-verify") in scratch git repos under $WORK, with scratch kits built
# from copies of the two mocks (tests/mocks/web, tests/mocks/workspace): their VERIFY_STACKS, VERIFY_GRAPHS, FORMATTERS
# and SCAN_EXCLUDES_UNTRACKED lines dropped, so no stack module applies and no module offers a fallback scan, and a
# kit_probe_tool appended to their adapter.sh. Nothing reaches the network: semgrep and gitleaks are stubs in $WORK/bin.
#
# The kit's probe answers from $PROBE_ST/probe-mode and logs every call's arguments in $PROBE_ST/probe-calls:
#   0      prints a line, exits 0                      -> semgrep works
#   1      prints two lines, exits 1                   -> doesn't; the reason is its first line
#   3      prints nothing, exits 3                     -> falls through to `semgrep --version`, as today
#   4      prints a line, exits 4                      -> doesn't; the reason starts "not applicable here"
#   7      prints a line, exits 7                      -> doesn't; the reason names the exit (7)
#   sleep  prints a line, sleeps 20 s, then exits 0    -> with KI_TOOL_TIMEOUT=1 it times out: doesn't, the reason says so
#   crash  prints a line, then SIGKILLs its own bash   -> doesn't; the reason names the crash (signal or exit 137)
# The stub semgrep says the opposite of the probe: when the probe says it works, `semgrep --version` fails (so today's
# check would call semgrep broken); when the probe says it doesn't, `semgrep --version` answers 1.99.0 and every scan
# exits 0 (so today's check would call it working). Exit 3 is run twice, once with each stub, and follows the stub.
# The verdicts: full PASSes with semgrep's scan run (works), or FAILs at "code scanner works" with "semgrep: <reason>"
# in its log tail and no scan run (doesn't; no module offers a fallback here). paths prints "code scanner: semgrep" or
# "code scanner: none ...". Reasons and verdicts are asserted, never elapsed time.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG RUFF_SECURITY_RULES \
  VALUE_EXCLUDE AUDIT_VALUES KI_TOOL_TIMEOUT SCAN_EXCLUDES_UNTRACKED
export PROBE_ST="$WORK/state"
mkdir -p "$PROBE_ST"

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# The stub semgrep: --version fails with $PROBE_ST/sg-version-broken, else answers 1.99.0; a scan is logged and exits 0.
for a in "$@"; do
  if [[ "$a" == --version ]]; then
    if [[ -f "$PROBE_ST/sg-version-broken" ]]; then echo "synthetic semgrep version breakage 6113" >&2; exit 2; fi
    echo 1.99.0; exit 0
  fi
done
printf 'scan %s\n' "$*" >> "$PROBE_ST/sg-calls"
exit 0
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version|-v) echo 8.19.0; exit 0 ;;
  git|dir) exit 0 ;;
  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;
esac
EOF
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/bwrap"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks" "$WORK/bin/bwrap"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

PROBE_FN='
kit_probe_tool() {  # the probe cases (this scratch copy only): $PROBE_ST/probe-mode picks the answer for semgrep
  local mode
  printf "%s\n" "$*" >> "$PROBE_ST/probe-calls"
  [[ "${1:-}" == semgrep ]] || return 3
  mode=$(cat "$PROBE_ST/probe-mode" 2>/dev/null) || return 3
  case "$mode" in
    0) echo "probe-ok-4410 semgrep scans here"; return 0 ;;
    1) echo "probe-one-5512 semgrep cannot load its rules here"; echo "probe-second-line-5513"; return 1 ;;
    3) return 3 ;;
    4) echo "probe-na-6624 no semgrep server is configured"; return 4 ;;
    7) echo "probe-odd-7735 an unexpected answer"; return 7 ;;
    sleep) echo "probe-slow-8846 starting"; sleep 20; echo "probe-late-8847"; return 0 ;;
    crash) echo "probe-c-9957 about to stop"; kill -KILL "$BASHPID" ;;
  esac
  return 3
}'

# ---- Kits and repos ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [probe]: $WORK/kits/<name>/kit, the mock's kit without its verify lists
  # (no module applies) or SCAN_EXCLUDES_UNTRACKED; with "probe", kit_probe_tool above is appended to its adapter.sh.
  # Prints the adapter.conf path.
  local k="$WORK/kits/$1" m=$2 d
  d="$k/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|SCAN_EXCLUDES_UNTRACKED)=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  if [[ "${3:-}" == probe ]]; then printf '%s\n' "$PROBE_FN" >> "$d/adapter.sh" || return 2; fi
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name>: main with one commit, then branch feature with one more, checked out
  local d="$WORK/$1"
  new_git "$d" main || return 2
  git -C "$d" checkout -q -b feature || return 2
  mkdir -p "$d/src" && printf 'export const f = 1;\n' > "$d/src/feature.js" || return 2
  git -C "$d" add -A && git -C "$d" commit -qm feature || return 2
  printf '%s\n' "$d"
}
mkws() {  # mkws <name>: a workspace (the workspace mock's layout) with one repo, src/pkga, on feature/pkga ahead of dev
  local w="$WORK/$1" r
  mkdir -p "$w/.wskit" || return 2
  printf 'BASE_BRANCH=dev\n' > "$w/.wskit/kit.conf"
  r="$w/src/pkga"
  new_git "$r" dev || return 2
  git -C "$r" checkout -q -b feature/pkga || return 2
  printf 'export const a = 1;\n' > "$r/a.js"
  git -C "$r" add -A && git -C "$r" commit -qm pkga || return 2
  printf '%s\n' "$w"
}

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <adapter.conf> <args...>: the core's driver in <dir>; colours stripped in $out, exit in $rc
  local d=$1 a=$2 raw; shift 2
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
fail_label() {  # FL: the label of the first 'FAIL — at "<label>"' in $out, or empty
  FL=$(grep -oE 'FAIL — at "[^"]*"' <<<"$out" | head -n1)
  FL=${FL#FAIL — at \"}; FL=${FL%\"}
}
fails_at() {  # fails_at <name> <label prefix>: exit 1, and the run's FAIL label starts with <label prefix>
  fail_label
  if [[ "$rc" == 1 && -n "$FL" && "$FL" == "$2"* ]]; then ok
  else bad "$1: exit 1 and FAIL at \"$2…\" (exit $rc, label '$FL')"; fi
}
reason() {  # RS: the reason after the first "semgrep: " in $out (the code scanner step's log tail), or empty
  RS=$(sed -nE 's/^[[:space:]]*semgrep: //p' <<<"$out" | head -n1)
}
setmode() {  # setmode <probe mode> [sg-broken]: fresh probe state and no stamp in $R; with sg-broken, the stub's --version fails
  rm -f "$PROBE_ST/probe-calls" "$PROBE_ST/sg-calls" "$PROBE_ST/sg-version-broken" "${R:-$WORK/none}/.agent/verify-stamp"
  printf '%s\n' "$1" > "$PROBE_ST/probe-mode"
  if [[ "${2:-}" == sg-broken ]]; then : > "$PROBE_ST/sg-version-broken"; fi
}
probe_asked() {  # probe_asked <name>: the kit's probe was called with semgrep as its first argument
  local got
  got=$(cat "$PROBE_ST/probe-calls" 2>/dev/null)
  if grep -qE '^semgrep( |$)' <<<"$got"; then ok; else out="probe calls: $got"; bad "$1"; fi
}
scanned() {  # scanned <name> <yes|no>: whether the stub semgrep was asked to scan
  local n=0
  [[ -f "$PROBE_ST/sg-calls" ]] && n=$(grep -c '^scan' "$PROBE_ST/sg-calls")
  if [[ "$2" == yes && "$n" -gt 0 ]] || [[ "$2" == no && "$n" == 0 ]]; then ok
  else out="semgrep scans: $n"; bad "$1"; fi
}
paths_verdict() {  # paths_verdict <name> <dir> <adapter.conf> <semgrep|none>: agent-verify paths' code scanner line
  local line
  av "$2" "$3" paths
  line=$(grep -E '^code scanner: ' <<<"$out" | head -n1)
  if [[ "$4" == semgrep && "$line" == "code scanner: semgrep" ]] || [[ "$4" == none && "$line" == "code scanner: none"* ]]; then ok
  else out="exit $rc; line: $line"; bad "$1"; fi
}

# ---- Preconditions -------------------------------------------------------------------------------------------------
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
KP=$(mkkit k-probe web probe) || exit 2
KN=$(mkkit k-noprobe web) || exit 2
R=$(mkrepo r-probe) || exit 2
got=$(grep -c '^kit_probe_tool()' "${KP%/*}/adapter.sh"); eq "fixture: the probe kit's adapter.sh defines kit_probe_tool (the appended one wins)" "$((got >= 1))" 1
got=$(grep -cE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$KP"); eq "fixture: no stack module applies (no fallback scan)" "$got" 0

# ---- No kit_probe_tool: semgrep --version decides, as today (both stubs) -----------------------------------------
# The web mock's adapter.sh has its own kit_probe_tool (exit 3 for semgrep); this copy keeps it, so it falls through.
setmode 3
av "$R" "$KN" full
code "web mock's own probe (exit 3 for semgrep), semgrep --version works: full passes" 0
scanned "web mock's own probe, --version works: semgrep scans" yes
setmode 3 sg-broken
av "$R" "$KN" full
fails_at "web mock's own probe, --version broken: full fails" "code scanner works"
reason; eq "web mock's own probe, --version broken: the reason is semgrep's own line" "$RS" "synthetic semgrep version breakage 6113"

# ---- R10, the probe's exits, in full and in paths --------------------------------------------------------------
# exit 0: works, though semgrep --version fails
setmode 0 sg-broken
av "$R" "$KP" full
code "R10 exit 0: full passes (semgrep counts as working)" 0
has "R10 exit 0: VERIFY full: PASS" '^VERIFY full: PASS'
scanned "R10 exit 0: semgrep's own scan runs" yes
probe_asked "R10 exit 0: the kit's probe is asked about semgrep"
hasnt "R10 exit 0: no code-scanner failure" 'code scanner works'
setmode 0 sg-broken
paths_verdict "R10 exit 0: paths says code scanner: semgrep" "$R" "$KP" semgrep
probe_asked "R10 exit 0: paths asks the kit's probe too"

# exit 1: doesn't, its first line is the reason
setmode 1
av "$R" "$KP" full
fails_at "R10 exit 1: full fails" "code scanner works"
reason; eq "R10 exit 1: the reason is the probe's first line" "$RS" "probe-one-5512 semgrep cannot load its rules here"
scanned "R10 exit 1: semgrep doesn't scan" no
probe_asked "R10 exit 1: the kit's probe is asked about semgrep"
no_stamp() { if [[ -e "$R/.agent/verify-stamp" ]]; then out=""; bad "$1"; else ok; fi; }
no_stamp "R10 exit 1: no verify stamp"
setmode 1
paths_verdict "R10 exit 1: paths says code scanner: none" "$R" "$KP" none

# exit 3: falls through to semgrep --version, which decides (once working, once broken)
setmode 3
av "$R" "$KP" full
code "R10 exit 3, --version works: full passes" 0
scanned "R10 exit 3, --version works: semgrep scans" yes
probe_asked "R10 exit 3: the kit's probe is asked first"
setmode 3
paths_verdict "R10 exit 3, --version works: paths says semgrep" "$R" "$KP" semgrep
setmode 3 sg-broken
av "$R" "$KP" full
fails_at "R10 exit 3, --version broken: full fails" "code scanner works"
reason; eq "R10 exit 3, --version broken: the reason is semgrep's own line" "$RS" "synthetic semgrep version breakage 6113"
scanned "R10 exit 3, --version broken: semgrep doesn't scan" no
setmode 3 sg-broken
paths_verdict "R10 exit 3, --version broken: paths says none" "$R" "$KP" none

# exit 4: not applicable here
setmode 4
av "$R" "$KP" full
fails_at "R10 exit 4: full fails" "code scanner works"
reason
if [[ "$RS" == "not applicable here"* ]]; then ok; else out="reason: $RS"; bad "R10 exit 4: the reason starts \"not applicable here\""; fi
scanned "R10 exit 4: semgrep doesn't scan, though --version works" no
probe_asked "R10 exit 4: the kit's probe is asked about semgrep"
no_stamp "R10 exit 4: no verify stamp"
setmode 4
paths_verdict "R10 exit 4: paths says none" "$R" "$KP" none

# exit 7: any other exit doesn't work, and the reason names it
setmode 7
av "$R" "$KP" full
fails_at "R10 exit 7: full fails" "code scanner works"
reason
if [[ "$RS" =~ (^|[^0-9])7([^0-9]|$) ]]; then ok; else out="reason: $RS"; bad "R10 exit 7: the reason names the exit (7)"; fi
scanned "R10 exit 7: semgrep doesn't scan" no
setmode 7
paths_verdict "R10 exit 7: paths says none" "$R" "$KP" none

# a probe that outlives KI_TOOL_TIMEOUT=1: doesn't work, and the reason says it timed out
setmode sleep
raw=$(cd "$R" && KI_TOOL_TIMEOUT=1 KIT_ADAPTER="$KP" "$AV" full 2>&1 </dev/null); rc=$?
decolor "$raw"; out=$DC
if (( SHOW )); then printf '\n$ (%s) KI_TOOL_TIMEOUT=1 agent-verify full\nexit %s\n%s\n' "$R" "$rc" "$out"; fi
fails_at "R10 timeout: full fails" "code scanner works"
reason
if [[ "$RS" =~ [Tt]ime(d)?[\ -]?out ]]; then ok; else out="reason: $RS"; bad "R10 timeout: the reason says it timed out"; fi
scanned "R10 timeout: semgrep doesn't scan" no
probe_asked "R10 timeout: the kit's probe was asked"
setmode sleep
raw=$(cd "$R" && KI_TOOL_TIMEOUT=1 KIT_ADAPTER="$KP" "$AV" paths 2>&1 </dev/null); rc=$?
decolor "$raw"; out=$DC
line=$(grep -E '^code scanner: ' <<<"$out" | head -n1)
if [[ "$line" == "code scanner: none"* ]]; then ok; else out="line: $line"; bad "R10 timeout: paths says none"; fi

# a probe that crashes (its bash killed): doesn't work, and the reason names the crash
setmode crash
av "$R" "$KP" full
fails_at "R10 crash: full fails" "code scanner works"
reason
if [[ "$RS" =~ (crash|signal|SIG|[Kk]ill|137) ]]; then ok; else out="reason: $RS"; bad "R10 crash: the reason names the crash (signal or exit 137)"; fi
scanned "R10 crash: semgrep doesn't scan" no
setmode crash
paths_verdict "R10 crash: paths says none" "$R" "$KP" none

# ---- The workspace mock: the probe decides for each repo -------------------------------------------------------
KW=$(mkkit k-ws-probe workspace probe) || exit 2
WS=$(mkws ws) || exit 2
setmode 0 sg-broken
av "$WS" "$KW" full
code "workspace, R10 exit 0: full passes" 0
scanned "workspace, R10 exit 0: semgrep scans" yes
probe_asked "workspace, R10 exit 0: the kit's probe is asked about semgrep"
setmode 0 sg-broken
paths_verdict "workspace, R10 exit 0: paths says semgrep" "$WS" "$KW" semgrep
setmode 4
av "$WS" "$KW" full
fails_at "workspace, R10 exit 4: full fails at the repo's code scanner step" "src/pkga: code scanner works"
reason
if [[ "$RS" == "not applicable here"* ]]; then ok; else out="reason: $RS"; bad "workspace, R10 exit 4: the reason starts \"not applicable here\""; fi
scanned "workspace, R10 exit 4: semgrep doesn't scan" no
setmode 4
paths_verdict "workspace, R10 exit 4: paths says none" "$WS" "$KW" none
KWN=$(mkkit k-ws-noprobe workspace) || exit 2
setmode 4
av "$WS" "$KWN" full
code "workspace mock without kit_probe_tool: semgrep --version decides (full passes)" 0
got=$(cat "$PROBE_ST/probe-calls" 2>/dev/null); eq "workspace mock without kit_probe_tool: nothing probes the kit" "$got" ""

finish
