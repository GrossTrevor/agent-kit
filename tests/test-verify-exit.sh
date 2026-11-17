#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies and patterns are literal text: nothing may expand
# The S2 exit check, end to end (core-verify T22: R2, R9, R12, R18, R27, R40; campaign.md S2's exit criteria). One
# scratch repo under $WORK, on a branch off main, with an npm-workspaces JS package that has tests (packages/web), one
# that has none (packages/notests) and a Python project with tests (svc). The core's driver runs by path
# ("$CORE/bin/agent-verify") with the web mock as committed (VERIFY_STACKS=js then py), and with copies of it that drop
# one stack. npm, uv, ruff, pytest, mypy, pyright, semgrep and gitleaks are stubs in $WORK/bin; node is the box's own
# (ws-graph.mjs needs it). Nothing reaches the network. Synthetic data only. It pins:
#   - R2: fast's and full's "VERIFY <mode>: PASS (<n> steps; untested: 1 packages)", diff's "VERIFY diff: report
#     written", paths exiting 0 with no FAIL line and the stamp's path;
#   - R9: the stamp fast writes is the one S1's Stop gate (hooks/kit-require-verify.sh) reads: 0 after fast, 2 after a
#     source edit;
#   - R18: js and py run only when VERIFY_STACKS lists them; the driver names neither stack's tools or files;
#   - R12: packages/notests is untested in fast's summary and warning, and in the change report;
#   - R27: with semgrep broken, full warns and runs the py module's `scan new` (ruff's JSON on added lines), which
#     fails the run on a finding;
#   - R40: the D-18 grep prints nothing for the files S2 added, and tests/test-clean.sh passes.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
W=$(cd -P "$WORK" && pwd)
export TMPDIR="$W/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$W" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD VIRTUAL_ENV UV_PROJECT_ENVIRONMENT RUFF_SECURITY_RULES \
  AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VENDORED_PATHS
AV="$CORE/bin/agent-verify"
HOOK="$CORE/hooks/kit-require-verify.sh"
MOCK="$CORE/tests/mocks/web/kit/adapter.conf"

# ---- Static: R18's grep, the D-18 grep over S2's files, the mock as committed --------------------------------------
hits=$(grep -nE 'ws-graph|package\.json|pyproject|pyright|mypy|uv run|pytest -q' "$CORE/bin/agent-verify" "$CORE"/lib/verify/*.sh)
if [[ -z "$hits" ]]; then ok; else out=$hits; bad "R18: the driver names no JS or Python tool or file"; fi
D18='/web-(spec|ship|onboard|verify|status)\b|web-(planner|test-writer|implementer|reviewer|verifier)\b'
hits=$(cd "$CORE" && grep -rnE "$D18" bin/agent-verify lib/verify lib/stacks hooks/kit-format-and-lint.sh hooks/kit-hooks.json 2>&1)
if [[ -z "$hits" ]]; then ok; else out=$hits; bad "R40: the D-18 grep prints nothing for the files S2 added"; fi
eq "the web mock's VERIFY_STACKS lines are js then py" "$(grep -E '^VERIFY_STACKS=' "$MOCK" | paste -sd' ' -)" \
  "VERIFY_STACKS=js VERIFY_STACKS=py"
if [[ ! -x "$(command -v node)" ]]; then echo "# node isn't on PATH: driver cases NOT RUN"; finish; exit $?; fi

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$W/bin/npm" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in
  --version|-v) echo 9.9.9 ;;
  run) body=$(jq -r --arg s "${2:-}" '.scripts[$s] // empty' package.json 2>/dev/null)
       [[ -n "$body" ]] || { echo "npm stub: no script ${2:-}"; exit 1; }
       exec bash -c "$body" ;;
esac
exit 0
EOF
cat > "$W/bin/uv" <<'EOF'
#!/usr/bin/env bash
here=$(cd "$(dirname "$0")/.." && pwd -P)
case ${0##*/} in
  uv) [[ "${1:-}" == run ]] || exit 0; shift
      while [[ "${1:-}" == -* ]]; do [[ "$1" == --directory ]] && { cd "$2" || exit 2; shift; }; shift; done
      exec "$@" ;;
  ruff)
    printf '%s\n' "$*" >> "$here/ruff.log"
    if [[ " $* " == *" --output-format json "* ]]; then
      files=() seen=0 sep=""
      for x in "$@"; do (( seen )) && files+=("$x"); [[ "$x" == -- ]] && seen=1; done
      printf '['
      for f in "${files[@]}"; do
        n=0
        while IFS= read -r l || [[ -n "$l" ]]; do
          n=$((n + 1))
          [[ "$l" =~ ruff-stub:\ (S[0-9]+) ]] || continue
          printf '%s{"code":"%s","filename":"%s","location":{"row":%d,"column":1},"message":"synthetic stub finding"}' \
            "$sep" "${BASH_REMATCH[1]}" "$PWD/$f" "$n"; sep=","
        done < "$f"
      done
      printf ']\n'; exit 0
    fi
    echo "All checks passed!" ;;
  pytest) echo "1 passed in 0.01s" ;;
  mypy) echo "Success: no issues found in 1 source file" ;;
  pyright) echo "0 errors, 0 warnings, 0 informations" ;;
esac
exit 0
EOF
cat > "$W/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
if [[ -f "$(dirname "$0")/../semgrep-broken" ]]; then echo "synthetic semgrep breakage" >&2; exit 2; fi
o="" prev=""
for a in "$@"; do
  [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }
  case "$prev" in -o|--output|--json-output) o=$a ;; esac
  case "$a" in --output=*|--json-output=*) o=${a#*=} ;; esac
  prev=$a
done
r='{"results":[],"errors":[]}'
if [[ -n "$o" ]]; then printf '%s\n' "$r" > "$o"; else printf '%s\n' "$r"; fi
exit 0
EOF
cat > "$W/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in version|--version) echo 8.19.0 ;; git|dir) echo "no leaks found" ;; *) exit 1 ;; esac
exit 0
EOF
chmod +x "$W/bin/npm" "$W/bin/uv" "$W/bin/semgrep" "$W/bin/gitleaks"
for t in pnpm yarn; do cp -p "$W/bin/npm" "$W/bin/$t"; done
for t in ruff pytest mypy pyright; do cp -p "$W/bin/uv" "$W/bin/$t"; done
for t in claude make; do  # the mock's REQUIRED_TOOLS (node is the real one)
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$W/bin/$t"; chmod +x "$W/bin/$t"; }
done

# ---- The repo and the kits -----------------------------------------------------------------------------------------
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # put <file> <text>
commit() { git -C "$R" add -A && git -C "$R" commit -qm "$1"; }
R="$W/app"
new_git "$R" main >/dev/null
put "$R/.kit/mock.conf" "BASE_BRANCH=main"
put "$R/.gitignore" $'node_modules/\n.agent/\n.venv/'
put "$R/package.json" '{"name":"app","private":true,"workspaces":["packages/*"]}'
put "$R/package-lock.json" '{"name":"app","lockfileVersion":3,"packages":{}}'
put "$R/packages/web/package.json" '{"name":"web","scripts":{"test":"echo \"Tests: 1 passed\""}}'
put "$R/packages/web/index.js" "export const web = 1;"
put "$R/packages/notests/package.json" '{"name":"notests"}'
put "$R/packages/notests/index.js" "export const n = 1;"
put "$R/svc/pyproject.toml" $'[project]\nname = "svc"\nversion = "0.1.0"'
put "$R/svc/app.py" "X = 1"; put "$R/svc/tests/test_app.py" "def test_x(): pass"
commit base || exit 2
git -C "$R" checkout -q -b ship/exit || exit 2
put "$R/packages/web/index.js" "export const web = 2;"; put "$R/packages/notests/index.js" "export const n = 2;"
put "$R/svc/app.py" "X = 2"
commit change || exit 2
mkkit() {  # mkkit <name> <stack to drop>: the committed web mock's kit without that VERIFY_STACKS line; prints its conf
  local d="$W/kits/$1/kit"
  mkdir -p "$d" && cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vxF "VERIFY_STACKS=$2" "$MOCK" > "$d/adapter.conf" || return 2
  printf '%s\n' "$d/adapter.conf"
}
NOPY=$(mkkit nopy py) || exit 2
NOJS=$(mkkit nojs js) || exit 2

A=$MOCK
av() {  # av <args>: the core's driver in the repo under kit $A; output (no colour codes) in $out, exit in $rc
  out=$(cd "$R" && KIT_ADAPTER="$A" "$AV" "$@" 2>&1 </dev/null); rc=$?
  out=$(sed -E $'s/\033\\[[0-9;]*m//g' <<<"$out")
  if (( SHOW )); then printf '\n$ agent-verify %s\n%s\n' "$*" "$out"; fi
  return 0
}
gate() {  # gate <label> <want exit>: S1's Stop gate with a Stop payload in the repo
  local p g
  p=$(jq -n --arg cwd "$R" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, session_id: "test",
    last_assistant_message: "done"}')
  out=$(cd "$R" && printf '%s' "$p" | KIT_ADAPTER="$A" "$HOOK" 2>&1 >/dev/null); g=$?
  if [[ "$g" == "$2" ]]; then ok; else bad "$1 (gate exit $g, wanted $2)"; fi
}
SUM='\([0-9]+ steps; untested: 1 packages\)  logs: '

# ---- fast, the stamp and the gate ----------------------------------------------------------------------------------
gate "before any run, the branch's changed source blocks the Stop gate" 2
av fast
code "fast, js and py on: exits 0" 0
has "R2/R12: fast's summary counts packages/notests" "^VERIFY fast: PASS $SUM"
has "R12: the untested warning names packages/notests" 'packages/notests has no tests \(.+\) — changes there are untested'
has "js ran: unit tests (packages/web)" 'unit tests \(packages/web\)'
has "py ran: ruff (py:svc)" 'ruff \(py:svc\)'
has "py ran: pytest (py:svc)" 'pytest \(py:svc\)'
if [[ -s "$R/.agent/verify-stamp" ]]; then ok; else out=""; bad "R9: fast wrote <root>/.agent/verify-stamp"; fi
gate "R9: after a passing fast, the gate lets the turn end" 0
put "$R/packages/web/index.js" "export const web = 3;"
gate "R9: after a source edit, the gate blocks" 2
git -C "$R" checkout -q -- packages/web/index.js
gate "R9: the edit reverted, the stamp holds again" 0

# ---- diff and paths ------------------------------------------------------------------------------------------------
av diff
code "diff exits 0" 0
has "R2: diff's summary" '^VERIFY diff: report written'
out=$(cat "$R/.agent/change-report.md" 2>&1)
has "R12: the change report lists packages/notests as untested" '^- untested: .*packages/notests'
av paths
code "paths exits 0" 0
hasnt "paths: no FAIL line" 'FAIL'
has "paths: the stamp is the gate's" "^verify stamp: $R/\.agent/verify-stamp$"

# ---- full: semgrep working, then broken (the py module's scan new) -------------------------------------------------
av full
code "full, semgrep working: exits 0" 0
has "R2: full's summary" "^VERIFY full: PASS $SUM"
has "full ran semgrep" 'semgrep, new findings'
: > "$W/semgrep-broken"; : > "$W/ruff.log"
av full
code "R27: full, semgrep broken, nothing found: exits 0" 0
has "R27: the warning says semgrep's rules didn't run" "semgrep isn't working .*semgrep's own rules did NOT run"
has "R27: the fallback step ran" 'fallback code scan, new findings'
has "R27: full's summary" "^VERIFY full: PASS $SUM"
if grep -qE -- '--output-format json .*svc/app\.py' "$W/ruff.log"; then ok
else out=$(cat "$W/ruff.log"); bad "R27: the py module's scan new ran ruff's JSON on svc/app.py"; fi
put "$R/svc/app.py" $'X = 2\ntoken = "synthetic"  # ruff-stub: S105'
av full
code "R27: a fallback finding fails full" 1
has "R27: at the fallback step" '^VERIFY full: FAIL — at "fallback code scan, new findings"'
has "R27: the finding is the py module's, on the added line" 'svc/app\.py:2: S105'
git -C "$R" checkout -q -- svc/app.py; rm -f "$W/semgrep-broken"

# ---- R18: each stack only when VERIFY_STACKS lists it --------------------------------------------------------------
A=$NOPY; av fast
code "VERIFY_STACKS=js only: fast exits 0" 0
has "js only: js's steps" 'unit tests \(packages/web\)'
hasnt "js only: no py step" 'py:svc|uv works'
A=$NOJS; av fast
code "VERIFY_STACKS=py only: fast exits 0" 0
has "py only: py's steps" 'ruff \(py:svc\)'
hasnt "py only: no js step" 'unit tests \(|install dependencies|packages/notests has no tests'
A=$MOCK

# ---- R40: tests/test-clean.sh --------------------------------------------------------------------------------------
out=$(bash "$CORE/tests/test-clean.sh" 2>&1); rc=$?
code "R40: tests/test-clean.sh passes" 0

finish
