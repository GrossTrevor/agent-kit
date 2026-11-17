#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, stub bodies and report patterns are literal text: nothing may expand
# core-verify T25: the S2e wrap-up review's follow-ups (D-9, D-10, D-11) and Codex's two P2s, on both mocks. Driver runs
# call the core's driver by path ("$CORE/bin/agent-verify") in scratch git repos under $WORK; hooks are run by path
# from "$CORE/hooks/". Web-mock kits are copies of the web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines
# dropped) with the lines a case needs; workspace kits are the same for the workspace mock. uv, ruff and semgrep are
# stubs in $WORK/bin (the stub ruff reports S307 for each `eval(` line, the stub semgrep flags files holding
# SG_FLAG_ME); gitleaks is always in SKIP. Nothing reaches the network. Synthetic data only.
#   1  D-9 (f6): Python code under a requirements.txt directory, with no pyproject.toml anywhere and another module
#      covering `.`, is reported untested; py `detect` exits 0 with one line naming the unmanaged directories; `plan`
#      emits only `untested` lines (no `need uv`). Web mock and workspace mock.
#   2  D-9 (f6b): with no pyproject.toml, py's semgrep pack (py/rules.yml) is passed to semgrep, and with semgrep broken
#      py's `scan new` is the fallback that runs. Web mock and workspace mock.
#   3  D-10 (f2): one VENDORED_PATHS value, given repo-relative (vendor) or workspace-relative (src/pkga/vendor), hides
#      the vendored path at the workspace root, in a linked worktree and per repo: the format hook, the test guard,
#      full's semgrep (excludes and the untracked-file filter), full's value scan, py's `scan new`, py's `scan all`
#      (audit) and the change report's vendored line. A single-repo check on the web mock, and controls with no
#      VENDORED_PATHS that show every site would otherwise see the file.
#   4  D-11 (f7): a path matching a default risk rule and a labelled RISK_PATHS entry shows the RISK_PATHS label, with
#      the same CHANGE REPORT level and counts as without the entry. Web mock and workspace mock.
#   5  Codex P2 (py.sh:31-32), confirmed: a root-level requirements.txt makes py_unmanaged emit `.`, but changed_under
#      looks for "./" prefixes, so a changed root job.py is neither an affected target nor reported untested (with a
#      nested pyproject.toml so py applies, and another module covering `.`).
#   6  Codex P2 (py.sh:158-159), confirmed: py's `scan all` (the audit's semgrep fallback) scans VENDORED_PATHS code,
#      while semgrep's audit excludes it; checked in case 3 (audit, both value forms) and here on the web mock.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD VENDORED_PATHS RISK_PATHS RUFF_SECURITY_RULES SG_MODE
export RUFF_LOG="$WORK/ruff.log" SG_LOG="$WORK/sg.log" FMT_LOG="$WORK/fmt.log"
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"
PY="$CORE/lib/stacks/py.sh"
TAB=$'\t'

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/gitleaks"   # never reached: gitleaks is in SKIP everywhere
cat > "$WORK/bin/uv" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --version|version) echo "uv 0.0.0 (stub)"; exit 0 ;;
  run) shift; while [[ "${1:-}" == --* ]]; do shift; done; exec "$@" ;;
esac
exit 0
EOF
cat > "$WORK/bin/ruff" <<'EOF'
#!/usr/bin/env bash
# A ruff double. `check ... --output-format json [--extend-exclude a,b] [--exclude a,b] [--] <paths>`: walks the paths
# (directories for *.py, skipping what git ignores and the excludes: a bare name matches any path component, a name
# with / a path prefix), logs each file it read to $RUFF_LOG and prints ruff's JSON with an S307 for every `eval(`
# line. Any other call (format, a plain `check .`): exit 0.
[[ "${1:-}" == check ]] || exit 0
shift
ex=() paths=() json=0 dd=0
while (( $# )); do
  if (( dd )); then paths+=("$1"); shift; continue; fi
  case $1 in
    --) dd=1 ;;
    --output-format) [[ "${2:-}" == json ]] && json=1; shift ;;
    --select|--config|--target-version) shift ;;
    --extend-exclude|--exclude) IFS=, read -r -a e <<<"${2:-}"; ex+=("${e[@]}"); shift ;;
    -*) ;;
    *) paths+=("$1") ;;
  esac
  shift
done
(( json )) || exit 0
excluded() {
  local e f=$1
  for e in "${ex[@]+"${ex[@]}"}"; do
    e=${e%/}; e=${e#./}; [[ -n "$e" ]] || continue
    if [[ "$e" == */* ]]; then [[ "$f" == "$e" || "$f" == "$e"/* ]] && return 0
    elif [[ "/$f/" == */"$e"/* ]]; then return 0; fi
  done
  return 1
}
for p in "${paths[@]+"${paths[@]}"}"; do
  if [[ -d "$p" ]]; then find "$p" -name '*.py' -type f; else printf '%s\n' "$p"; fi
done | sed 's|^\./||' | sort -u | while IFS= read -r f; do
  [[ -f "$f" ]] || continue
  excluded "$f" && continue
  git check-ignore -q -- "$f" 2>/dev/null && continue
  printf '%s\n' "$f" >> "${RUFF_LOG:-/dev/null}"
  grep -n 'eval(' "$f" | cut -d: -f1 | while IFS= read -r n; do printf '%s\t%s\n' "$PWD/$f" "$n"; done
done | jq -R -s -c '[split("\n")[] | select(length > 0) | split("\t")
  | {filename: .[0], location: {row: (.[1] | tonumber)}, code: "S307", message: "Use of possibly insecure function"}]'
EOF
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# A semgrep double. SG_MODE=broken: --version fails. Otherwise `scan` logs its arguments to $SG_LOG; with --json -o
# <file> it writes an empty result; else it reads the files given after -- (as given), or git's tracked and untracked
# files minus its --exclude values (a bare name matches any path component, a name with / a path prefix), and prints
# "<file>: semgrep-stub finding" for each holding SG_FLAG_ME (exit 1 if any).
if [[ "${SG_MODE:-ok}" == broken ]]; then echo "semgrep: broken (stub)" >&2; exit 1; fi
case "${1:-}" in --version) echo 1.99.0; exit 0 ;; scan) shift ;; *) exit 2 ;; esac
printf '%s\n' "$*" >> "${SG_LOG:-/dev/null}"
ex=() files=() dd=0 o=""
while (( $# )); do
  if (( dd )); then files+=("$1"); shift; continue; fi
  case $1 in
    --) dd=1 ;;
    --exclude) ex+=("${2:-}"); shift ;;
    --config|--baseline-commit) shift ;;
    -o|--output) o=${2:-}; shift ;;
  esac
  shift
done
if [[ -n "$o" ]]; then echo '{"results":[]}' > "$o"; exit 0; fi
if (( ! ${#files[@]} )); then
  while IFS= read -r f; do
    for e in "${ex[@]+"${ex[@]}"}"; do
      e=${e%/}; e=${e#./}; [[ -n "$e" ]] || continue
      if [[ "$e" == */* ]]; then [[ "$f" == "$e" || "$f" == "$e"/* ]] && continue 2
      elif [[ "/$f/" == */"$e"/* ]]; then continue 2; fi
    done
    files+=("$f")
  done < <(git ls-files -co --exclude-standard)
fi
hit=0
for f in "${files[@]+"${files[@]}"}"; do
  f=${f#./}; [[ -f "$f" ]] || continue
  if grep -q SG_FLAG_ME "$f"; then echo "$f: semgrep-stub finding"; hit=1; fi
done
exit "$hit"
EOF
chmod +x "$WORK/bin/gitleaks" "$WORK/bin/uv" "$WORK/bin/ruff" "$WORK/bin/semgrep"

# ---- Kits, repos, runs ---------------------------------------------------------------------------------------------
fmtmod() {  # fmtmod <kit dir>: a FORMATTERS module that logs each file it is asked to format
  printf '#!/usr/bin/env bash\n[[ "${1:-}" == format ]] || exit 3\nprintf "%%s\\n" "$2" >> "$FMT_LOG"; exit 0\n' > "$1/fmt.sh"
  chmod +x "$1/fmt.sh"
}
mkkit() {  # mkkit <name> [<adapter line>...]: the web mock's kit without its verify lists, plus the lines; prints its adapter.conf
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$DEMO_SRC" "$d/stack-demo.sh" || return 2
  fmtmod "$d"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkwskit() {  # mkwskit <name> [<adapter line>...]: the same for the workspace mock
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/workspace/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$d/adapter.conf" || return 2
  chmod +x "$d/stack-demo.sh" || return 2
  fmtmod "$d"
  printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' >> "$d/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled repo at $WORK/<name>, src/app.sh committed then edited
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/.demo" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n/.agent/\n' > "$d/.gitignore"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf '%s\n' "$d"
}
mkwsrepo() {  # mkwsrepo <workspace> <name>: an empty repo on dev at <workspace>/src/<name>, one commit
  local r="$1/src/$2"
  mkdir -p "$r/src" || return 2
  git init -q -b dev "$r" || return 2
  printf '.agent/\n.demo/\n.claude/worktrees/\n' >> "$r/.git/info/exclude"
  printf 'export const app = 1;\n' > "$r/src/app.js"
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm base || return 2
  printf '%s\n' "$r"
}
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
AVENV=()
av() {  # av <dir> <adapter> <args...>: the driver in <dir>; output in $out (no colours), exit in $rc
  local d=$1 k=$2 raw; shift 2
  raw=$(cd "$d" && env ${AVENV[@]+"${AVENV[@]}"} KIT_ADAPTER="$k" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
rcis() { if [[ "$rc" == "$2" ]]; then ok; else bad "$1 (exit $rc, wanted $2)"; fi; }
py_in() {  # py_in <dir> <verb...>: the py module, run as the driver runs it (cwd and AV_ROOT the dir); $out, $rc
  local d=$1; shift
  out=$(cd "$d" && env ${AVENV[@]+"${AVENV[@]}"} AV_ROOT="$d" "$PY" "$@" 2>&1 </dev/null); rc=$?
  return 0
}
file_has() {  # file_has <name> <file> <ERE>
  out=$(cat "$2" 2>/dev/null); has "$1" "$3"
}
file_hasnt() {  # file_hasnt <name> <file> <ERE>
  out=$(cat "$2" 2>/dev/null); hasnt "$1" "$3"
}
hook_fmt() {  # hook_fmt <adapter> <file> <cwd>: the format hook; $out is "formatted" when the formatter got the file
  rm -f "$FMT_LOG"
  jq -nc --arg c "$3" --arg f "$2" '{tool_name: "Edit", cwd: $c, tool_input: {file_path: $f}}' \
    | KIT_ADAPTER="$1" bash "$CORE/hooks/kit-format-and-lint.sh" >/dev/null 2>&1
  if [[ -s "$FMT_LOG" ]]; then out=formatted; else out=skipped; fi
}
hook_guard() {  # hook_guard <adapter> <file> <cwd>: the test guard; its stdout and stderr in $out, exit in $rc
  out=$(jq -nc --arg c "$3" --arg f "$2" '{tool_name: "Edit", cwd: $c, tool_input: {file_path: $f}}' \
    | KIT_ADAPTER="$1" bash "$CORE/hooks/kit-guard-tests.sh" 2>&1); rc=$?
}
ASK='"permissionDecision": *"ask"'

[[ -x "$DEMO_SRC" ]] || { out=""; bad "the demo module (tests/mocks/workspace/kit/stack-demo.sh) is executable"; finish; exit $?; }

# =================================================================================================================
# 1: D-9 (f6): unmanaged Python under a module that covers "." is reported untested
KF6=$(mkkit f6 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=py') || exit 2
demo_root() {  # demo_root <repo>: the demo module applies and covers "." with a passing test step
  : > "$1/.demo/detect"
  printf '.\tthe root package\n' > "$1/.demo/affected"
  printf 'step\ttest\tunit (root)\t.\techo "1 passed"\n' > "$1/.demo/plan-fast"
}
R1=$(mkrepo r-f6) || exit 2
demo_root "$R1"; mkdir -p "$R1/scripts"
printf 'requests\n' > "$R1/scripts/requirements.txt"; printf 'print(1)\n' > "$R1/scripts/job.py"
av "$R1" "$KF6" fast
has "1: no pyproject.toml anywhere: scripts/ is reported as having no tests" 'scripts has no tests'
has "1: no pyproject.toml anywhere: the summary counts it untested" 'VERIFY fast: PASS .*untested: '
R1C=$(mkrepo r-f6c) || exit 2
demo_root "$R1C"; mkdir -p "$R1C/scripts" "$R1C/svc"
printf '[project]\nname = "svc"\n' > "$R1C/svc/pyproject.toml"; git -C "$R1C" add svc; git -C "$R1C" commit -qm svc
printf 'requests\n' > "$R1C/scripts/requirements.txt"; printf 'print(1)\n' > "$R1C/scripts/job.py"
av "$R1C" "$KF6" fast
has "1: control, a pyproject.toml elsewhere: scripts/ is reported" 'scripts has no tests'

py_in "$R1" detect
rcis "1: py detect exits 0 for unmanaged Python alone" 0
has "1: py detect names the unmanaged directory" 'scripts'
eq "1: py detect prints one line" "$(grep -c . <<<"$out")" 1
printf 'scripts/requirements.txt\nscripts/job.py\n' > "$WORK/f6.changed"
AVENV=(AV_CHANGED="$WORK/f6.changed"); py_in "$R1" affected; AVENV=()
printf '%s\n' "$out" > "$WORK/f6.targets"
has "1: py affected lists scripts" "^scripts${TAB}"
for m in fast full; do
  AVENV=(AV_CHANGED="$WORK/f6.changed" AV_TARGETS="$WORK/f6.targets"); py_in "$R1" plan "$m"; AVENV=()
  rcis "1: py plan $m exits 0" 0
  has "1: py plan $m: scripts is untested" "^untested${TAB}scripts${TAB}"
  hasnt "1: py plan $m: no need uv (nothing to lint or test)" '^need'
  hasnt "1: py plan $m: only untested lines" '^(step|need)'
done
R1N=$(mkrepo r-nopy) || exit 2
py_in "$R1N" detect
rcis "1: no Python at all: py detect still exits 1" 1

# workspace mock
KWF6=$(mkwskit wf6 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'VERIFY_STACKS=py') || exit 2
WS1="$WORK/ws1"; mkdir -p "$WS1/.wskit"; printf 'BASE_BRANCH=dev\n' > "$WS1/.wskit/kit.conf"
W1R=$(mkwsrepo "$WS1" pkga) || exit 2
mkdir -p "$W1R/.demo" "$W1R/scripts"; demo_root "$W1R"
printf 'requests\n' > "$W1R/scripts/requirements.txt"; printf 'print(1)\n' > "$W1R/scripts/job.py"
av "$WS1" "$KWF6" fast
has "1 (workspace): no pyproject.toml: pkga's scripts/ is reported as having no tests" 'scripts has no tests'
has "1 (workspace): the summary counts it untested" 'VERIFY fast: PASS .*untested: '

# =================================================================================================================
# 2: D-9 (f6b): py's rule pack loads, and py's fallback scan runs, with no pyproject.toml
KPY=$(mkkit py 'VERIFY_STACKS=py') || exit 2
pyonly() {  # pyonly <name> [with-project]: requirements.txt and a job.py that calls eval, uncommitted
  local r
  r=$(mkrepo "$1" 'SKIP=gitleaks values lint') || return 2
  [[ "${2:-}" == with-project ]] && printf '[project]\nname = "svc"\n' > "$r/pyproject.toml"
  printf 'requests\n' > "$r/requirements.txt"; printf 'import sys\neval(sys.argv[1])\n' > "$r/job.py"
  printf '%s\n' "$r"
}
R2=$(pyonly r-f6b) || exit 2
rm -f "$SG_LOG"; av "$R2" "$KPY" full
file_has "2: no pyproject.toml: semgrep gets py/rules.yml" "$SG_LOG" '/py/rules\.yml'
R2C=$(pyonly r-f6bc with-project) || exit 2
rm -f "$SG_LOG"; av "$R2C" "$KPY" full
file_has "2: control, with a pyproject.toml: semgrep gets py/rules.yml" "$SG_LOG" '/py/rules\.yml'
AVENV=(SG_MODE=broken); av "$R2" "$KPY" full; AVENV=()
has "2: no pyproject.toml, semgrep broken: py's fallback scan flags job.py" 'job\.py:2: S307'
hasnt "2: no pyproject.toml, semgrep broken: a fallback did run" 'no stack module offers a fallback scan'

KWPY=$(mkwskit wpy 'VERIFY_STACKS=py') || exit 2
WS2="$WORK/ws2"; mkdir -p "$WS2/.wskit"; printf 'BASE_BRANCH=dev\nSKIP=gitleaks values lint\n' > "$WS2/.wskit/kit.conf"
W2R=$(mkwsrepo "$WS2" pkga) || exit 2
printf 'requests\n' > "$W2R/requirements.txt"; printf 'import sys\neval(sys.argv[1])\n' > "$W2R/job.py"
rm -f "$SG_LOG"; av "$WS2" "$KWPY" full
file_has "2 (workspace): no pyproject.toml: semgrep gets py/rules.yml" "$SG_LOG" '/py/rules\.yml'

# =================================================================================================================
# 3: D-10 (f2): one VENDORED_PATHS value, either form, hides vendored code everywhere
KW3=$(mkwskit wv 'VERIFY_STACKS=py' 'FORMATTERS=@KIT@/kit/fmt.sh' 'CLIENT_EXPOSED_PREFIXES=MOCKPUB') || exit 2
WS3="$WORK/ws3"; mkdir -p "$WS3/.wskit"
R3=$(mkwsrepo "$WS3" pkga) || exit 2
git -C "$R3" checkout -q -b feature/a
mkdir -p "$R3/vendor"
printf '[project]\nname = "pkga"\n' > "$R3/pyproject.toml"
printf 'const k = "MOCKPUB_SECRET_KEY"; // SG_FLAG_ME\n' > "$R3/vendor/x.js"
printf 'def f(x):\n    return eval(x)\n' > "$R3/vendor/x.py"
printf 'def g(x):\n    return eval(x)\n' > "$R3/src/app.py"
git -C "$R3" add -A; git -C "$R3" commit -qm vendored
WT3="$R3/.claude/worktrees/wt"
git -C "$R3" worktree add -q -b feature/wt "$WT3" feature/a || exit 2
printf '// SG_FLAG_ME\n' > "$R3/vendor/new.js"    # untracked: semgrep is handed these by name
printf '// SG_FLAG_ME\n' > "$WT3/vendor/new.js"
ws3cfg() {  # ws3cfg <VENDORED_PATHS or ""> <SKIP>
  printf 'BASE_BRANCH=dev\nSKIP=%s\n' "$2" > "$WS3/.wskit/kit.conf"
  [[ -z "$1" ]] || printf 'VENDORED_PATHS=%s\n' "$1" >> "$WS3/.wskit/kit.conf"
}
av3() {  # av3 <dir> <args...>: clear the logs and the stubs' logs, then the driver with the case-3 kit
  rm -rf "$WS3/.agent/logs" "$R3/.agent/logs" "$WT3/.agent/logs" "$RUFF_LOG" "$SG_LOG"
  local d=$1; shift
  av "$d" "$KW3" "$@"
}
logs3() { find "$WS3/.agent/logs" "$R3/.agent/logs" "$WT3/.agent/logs" -name '*.log' -exec cat {} + 2>/dev/null; }
SG_SKIP='gitleaks values lint' VAL_SKIP='semgrep gitleaks lint' PY_SKIP='gitleaks values lint'

for v in vendor src/pkga/vendor; do
  t="3: VENDORED_PATHS=$v"
  ws3cfg "$v" "$SG_SKIP"
  hook_fmt "$KW3" "$R3/vendor/x.js" "$WS3";   eq "$t: the format hook at the workspace root skips vendor/x.js" "$out" skipped
  hook_fmt "$KW3" "$WT3/vendor/x.js" "$WT3";  eq "$t: the format hook in a worktree skips vendor/x.js" "$out" skipped
  hook_fmt "$KW3" "$R3/src/app.js" "$WS3";    eq "$t: the format hook still formats src/app.js" "$out" formatted
  hook_guard "$KW3" "$R3/vendor/x.js" "$WS3"; has "$t: the test guard at the workspace root asks for vendor/x.js" "$ASK"
  hook_guard "$KW3" "$WT3/vendor/x.js" "$WT3"; has "$t: the test guard in a worktree asks for vendor/x.js" "$ASK"
  hook_guard "$KW3" "$R3/src/app.js" "$WS3";  hasnt "$t: the test guard doesn't ask for src/app.js" "$ASK"

  for where in root worktree; do
    if [[ $where == root ]]; then d=$WS3; else d=$WT3; fi
    ws3cfg "$v" "$SG_SKIP"; av3 "$d" full
    hasnt "$t ($where): full's semgrep doesn't flag vendored code" 'vendor/(x|new)\.js: semgrep-stub finding'
    rcis "$t ($where): full passes with only vendored code to flag (semgrep)" 0
    file_has "$t ($where): semgrep ran" "$SG_LOG" '--config .*/py/rules\.yml'
    ws3cfg "$v" "$VAL_SKIP"; av3 "$d" full
    out="$out"$'\n'"$(logs3)"
    has "$t ($where): the value scan ran" 'risky values in added lines'
    hasnt "$t ($where): the value scan doesn't flag vendored code" 'vendor/x\.js:1: secret-looking'
    ws3cfg "$v" "$PY_SKIP"; AVENV=(SG_MODE=broken); av3 "$d" full; AVENV=()
    file_has "$t ($where): py's scan new ran over src/app.py" "$RUFF_LOG" '^src/app\.py$'
    file_hasnt "$t ($where): py's scan new skips vendor/x.py" "$RUFF_LOG" 'vendor/x\.py$'
    hasnt "$t ($where): py's scan new doesn't flag vendor/x.py" 'vendor/x\.py:2: S307'
  done

  ws3cfg "$v" gitleaks; AVENV=(SG_MODE=broken); av3 "$WS3" audit; AVENV=()
  file_has "$t: audit's py scan all ran (src/app.py)" "$WS3/.agent/audit/findings.tsv" "^ruff${TAB}S307${TAB}(src/pkga/)?src/app\.py"
  file_hasnt "$t: audit's py scan all skips vendor/x.py (Codex P2)" "$WS3/.agent/audit/findings.tsv" "^ruff${TAB}.*vendor/x\.py"

  ws3cfg "$v" gitleaks; av3 "$WS3" diff
  file_has "$t: the change report lists vendor/x.js as vendored" "$WS3/.agent/change-report.md" '\*\*vendored code\*\* \(belongs upstream\): `vendor/x\.js`'
done

# controls: with no VENDORED_PATHS, every site sees vendor/x.* (so the cases above can fail)
t="3: control, no VENDORED_PATHS"
ws3cfg "" "$SG_SKIP"
hook_fmt "$KW3" "$R3/vendor/x.js" "$WS3";    eq "$t: the format hook at the root formats vendor/x.js" "$out" formatted
hook_fmt "$KW3" "$WT3/vendor/x.js" "$WT3";   eq "$t: the format hook in a worktree formats vendor/x.js" "$out" formatted
hook_guard "$KW3" "$R3/vendor/x.js" "$WS3";  hasnt "$t: the test guard at the root doesn't ask" "$ASK"
hook_guard "$KW3" "$WT3/vendor/x.js" "$WT3"; hasnt "$t: the test guard in a worktree doesn't ask" "$ASK"
for where in root worktree; do
  if [[ $where == root ]]; then d=$WS3; else d=$WT3; fi
  ws3cfg "" "$SG_SKIP"; av3 "$d" full; out="$out"$'\n'"$(logs3)"
  has "$t ($where): semgrep flags vendor/x.js" 'vendor/x\.js: semgrep-stub finding'
  ws3cfg "" "$VAL_SKIP"; av3 "$d" full; out="$out"$'\n'"$(logs3)"
  has "$t ($where): the value scan flags vendor/x.js" 'vendor/x\.js:1: secret-looking'
  ws3cfg "" "$PY_SKIP"; AVENV=(SG_MODE=broken); av3 "$d" full; AVENV=()
  file_has "$t ($where): py's scan new reads vendor/x.py" "$RUFF_LOG" 'vendor/x\.py$'
done
ws3cfg "" gitleaks; AVENV=(SG_MODE=broken); av3 "$WS3" audit; AVENV=()
file_has "$t: audit's py scan all reports vendor/x.py" "$WS3/.agent/audit/findings.tsv" "^ruff${TAB}S307${TAB}(src/pkga/)?vendor/x\.py"

# the same value on the web mock (one repo): the hooks, the value scan, py scan all
KW3B=$(mkkit wv 'VERIFY_STACKS=py' 'FORMATTERS=@KIT@/kit/fmt.sh') || exit 2
R3B=$(mkrepo r-vend 'VENDORED_PATHS=vendor' 'SKIP=semgrep gitleaks lint') || exit 2
mkdir -p "$R3B/vendor"
printf '[project]\nname = "one"\n' > "$R3B/pyproject.toml"
printf 'const k = "MOCKPUB_SECRET_KEY";\n' > "$R3B/vendor/x.js"
printf 'def f(x):\n    return eval(x)\n' > "$R3B/vendor/x.py"
printf 'def g(x):\n    return eval(x)\n' > "$R3B/src/app.py"
hook_fmt "$KW3B" "$R3B/vendor/x.js" "$R3B";   eq "3 (web): the format hook skips vendor/x.js" "$out" skipped
hook_guard "$KW3B" "$R3B/vendor/x.js" "$R3B"; has "3 (web): the test guard asks for vendor/x.js" "$ASK"
av "$R3B" "$KW3B" full
hasnt "3 (web): the value scan doesn't flag vendor/x.js" 'vendor/x\.js:1: secret-looking'
printf 'VENDORED_PATHS=vendor\nSKIP=gitleaks lint\n' > "$R3B/.kit/mock.conf"   # semgrep out of SKIP: its fallback runs
rm -f "$RUFF_LOG"; AVENV=(SG_MODE=broken); av "$R3B" "$KW3B" audit; AVENV=()
file_has "3 (web): audit's py scan all ran (src/app.py)" "$R3B/.agent/audit/findings.tsv" "^ruff${TAB}S307${TAB}src/app\.py"
file_hasnt "3 (web): audit's py scan all skips vendor/x.py (Codex P2)" "$R3B/.agent/audit/findings.tsv" "^ruff${TAB}.*vendor/x\.py"

# =================================================================================================================
# 4: D-11 (f7): a labelled RISK_PATHS entry wins over a default rule; the level and the counts don't change
KBASE=$(mkkit base) || exit 2
riskrepo() {  # riskrepo <name> [<config line>]: api/billing/charge.ts and api/users/list.ts added
  local r
  r=$(mkrepo "$@") || return 2
  mkdir -p "$r/api/billing" "$r/api/users"
  printf 'x\n' > "$r/api/billing/charge.ts"; printf 'y\n' > "$r/api/users/list.ts"
  printf '%s\n' "$r"
}
R4=$(riskrepo r-risk 'RISK_PATHS=billing=^api/billing/') || exit 2
av "$R4" "$KBASE" diff; line4=$(grep '^CHANGE REPORT:' <<<"$out")
file_has "4: api/billing/charge.ts shows the RISK_PATHS label" "$R4/.agent/change-report.md" '^- \*\*billing\*\*: `api/billing/charge\.ts`'
file_hasnt "4: api/billing/charge.ts doesn't show the default label" "$R4/.agent/change-report.md" '\*\*API surface\*\*: `api/billing/charge\.ts`'
file_has "4: a path only the defaults match keeps the default label" "$R4/.agent/change-report.md" '^- \*\*API surface\*\*: `api/users/list\.ts`'
R4C=$(riskrepo r-risk-c) || exit 2
av "$R4C" "$KBASE" diff; line4c=$(grep '^CHANGE REPORT:' <<<"$out")
eq "4: the level and counts are the same as without the entry" "$line4" "$line4c"
has "4: control: the report is RISK" '^CHANGE REPORT: RISK'

KW4=$(mkwskit wrisk) || exit 2
WS4="$WORK/ws4"; WS4C="$WORK/ws4c"
for w in "$WS4" "$WS4C"; do
  mkdir -p "$w/.wskit"; printf 'BASE_BRANCH=dev\n' > "$w/.wskit/kit.conf"
  r=$(mkwsrepo "$w" pkga) || exit 2
  mkdir -p "$r/api/billing" "$r/api/users"
  printf 'x\n' > "$r/api/billing/charge.ts"; printf 'y\n' > "$r/api/users/list.ts"
done
printf 'RISK_PATHS=billing=^api/billing/\n' >> "$WS4/.wskit/kit.conf"
av "$WS4" "$KW4" diff; line4=$(grep '^CHANGE REPORT:' <<<"$out")
file_has "4 (workspace): charge.ts shows the RISK_PATHS label" "$WS4/.agent/change-report.md" '^- \*\*billing\*\*: `api/billing/charge\.ts`'
file_hasnt "4 (workspace): charge.ts doesn't show the default label" "$WS4/.agent/change-report.md" '\*\*API surface\*\*: `api/billing/charge\.ts`'
av "$WS4C" "$KW4" diff; line4c=$(grep '^CHANGE REPORT:' <<<"$out")
eq "4 (workspace): the level and counts are the same as without the entry" "$line4" "$line4c"

# =================================================================================================================
# 5: Codex P2 (py.sh:31-32): a root-level requirements.txt is unmanaged "." and its changes are reported
R5=$(mkrepo r-rootreq) || exit 2
demo_root "$R5"; mkdir -p "$R5/svc"
printf '[project]\nname = "svc"\n' > "$R5/svc/pyproject.toml"; git -C "$R5" add svc; git -C "$R5" commit -qm svc
printf 'requests\n' > "$R5/requirements.txt"; printf 'print(1)\n' > "$R5/job.py"
py_in "$R5" paths
has "5: precondition: py paths lists . as unmanaged" '^\.$'
printf 'requirements.txt\njob.py\n' > "$WORK/p2.changed"
AVENV=(AV_CHANGED="$WORK/p2.changed"); py_in "$R5" affected; AVENV=()
has "5: py affected lists . for a changed root job.py" "^\.${TAB}"
printf '.\tchanged\n' > "$WORK/p2.targets"
AVENV=(AV_CHANGED="$WORK/p2.changed" AV_TARGETS="$WORK/p2.targets"); py_in "$R5" plan fast; AVENV=()
has "5: py plan reports . untested" "^untested${TAB}\.${TAB}"
av "$R5" "$KF6" fast
has "5: fast warns that the root's Python code has no tests" 'has no tests \(Python code but no pyproject'
has "5: fast counts it untested" 'VERIFY fast: PASS .*untested: '

finish
