#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies and report patterns are literal text: nothing may expand
# core-verify T25: the S2f re-review's six findings, each a case copied from its repro. Scratch repos under $WORK, the
# core's driver and hooks called by path; uv, ruff, semgrep and pytest are stubs in $WORK/bin (the stub semgrep flags
# files holding SG_FLAG_ME and honours --exclude); gitleaks is always in SKIP. Nothing reaches the network.
#   1  py changed_under "." counts only changed Python files under no pyproject project (root requirements.txt)
#   2  a workspace-relative VENDORED_PATHS value works through a symlinked workspace path (guard and format hook)
#   3  ... and in a linked worktree whose git file holds a relative gitdir
#   4  a VENDORED_PATHS value naming a whole repo, or a directory above it, makes full's scanners skip that repo
#   5  ... a repo-relative value works at a workspace root that is itself a git repo (format hook)
#   6  a real dotenv file that arrives as a pure rename is flagged by the value scan
set -uo pipefail
# shellcheck source=lib.sh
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
printf '#!/usr/bin/env bash\necho "1 passed in 0.01s"\n' > "$WORK/bin/pytest"; chmod +x "$WORK/bin/pytest"

# =================================================================================================================
# 1: finding 1 (py.sh changed_under .): with a root requirements.txt (unmanaged ".") and a tested project svc/, only a
# changed Python file under no project counts for "."
K1=$(mkkit r1 'VERIFY_STACKS=py') || exit 2
mk1() {  # mk1 <name> <root requirements.txt: 1|0>: svc/ with tests on main, then branch feat
  local r
  r=$(mkrepo "$1" 'SKIP=lint') || return 2
  git -C "$r" checkout -q src/app.sh
  mkdir -p "$r/svc/tests" "$r/web"
  printf '[project]\nname = "svc"\n' > "$r/svc/pyproject.toml"; printf 'X = 1\n' > "$r/svc/app.py"
  printf 'def test_x():\n    assert True\n' > "$r/svc/tests/test_x.py"
  printf 'const a = 1;\n' > "$r/web/index.ts"
  if [[ "$2" == 1 ]]; then printf 'requests\n' > "$r/requirements.txt"; printf 'print(1)\n' > "$r/job.py"; fi
  git -C "$r" add -A; git -C "$r" commit -qm base; git -C "$r" checkout -q -b feat
  printf '%s\n' "$r"
}
for what in web/index.ts svc/app.py; do
  R=$(mk1 "r1-${what//\//-}" 1) || exit 2
  printf 'more\n' >> "$R/$what"; git -C "$R" add -A; git -C "$R" commit -qm "edit"
  av "$R" "$K1" fast
  hasnt "1: only $what changed: the root is not reported as untested Python code" '(^|[^A-Za-z0-9_/.-])\. has no tests'
  [[ "$what" != svc/app.py ]] || hasnt "1: only svc/app.py changed: no untested package is counted" 'untested: '
done
R=$(mk1 r1-job 1) || exit 2
printf 'print(2)\n' >> "$R/job.py"; git -C "$R" add -A; git -C "$R" commit -qm "edit job"
av "$R" "$K1" fast
has "1: control, the root job.py changed: the root is reported" '(^|[^A-Za-z0-9_/.-])\. has no tests'

# =================================================================================================================
# 2-5: D-13 (VENDORED_PATHS workspace-relative) through a symlinked workspace, a relative gitdir, and a git-tracked root
K2=$(mkwskit r2 'FORMATTERS=@KIT@/kit/fmt.sh') || exit 2
REAL="$WORK/real"; mkdir -p "$REAL/ws/.wskit"
printf 'BASE_BRANCH=dev\nVENDORED_PATHS=src/pkga/vendor\n' > "$REAL/ws/.wskit/kit.conf"
R2=$(mkwsrepo "$REAL/ws" pkga) || exit 2
mkdir -p "$R2/vendor"; printf 'x\n' > "$R2/vendor/x.js"; git -C "$R2" add -A; git -C "$R2" commit -qm vendored
ln -s "$REAL" "$WORK/link"
hook_guard "$K2" "$REAL/ws/src/pkga/vendor/x.js" "$REAL/ws"
has "2: control, physical workspace path: the guard asks" "$ASK"
hook_guard "$K2" "$WORK/link/ws/src/pkga/vendor/x.js" "$WORK/link/ws"
has "2: symlinked workspace path: the guard asks for a workspace-relative VENDORED_PATHS file" "$ASK"
hook_fmt "$K2" "$WORK/link/ws/src/pkga/vendor/x.js" "$WORK/link/ws"
eq "2: symlinked workspace path: the format hook skips it" "$out" skipped

# 3: a relative gitdir in a linked worktree's .git file
WT="$R2/.claude/worktrees/wt"
git -C "$R2" worktree add -q -b feature/wt "$WT" dev || exit 2
printf 'gitdir: ../../../.git/worktrees/wt\n' > "$WT/.git"
eq "3: git still resolves the worktree with the relative gitdir" "$(git -C "$WT" rev-parse --show-toplevel 2>&1)" "$WT"
hook_fmt "$K2" "$WT/vendor/x.js" "$WT"
eq "3: relative gitdir: the format hook skips the vendored file in the worktree" "$out" skipped
hook_guard "$K2" "$WT/vendor/x.js" "$WT"
has "3: relative gitdir: the guard asks in the worktree" "$ASK"

# 5: a workspace root that is itself a git repo, VENDORED_PATHS repo-relative
K5=$(mkwskit r5 'FORMATTERS=@KIT@/kit/fmt.sh') || exit 2
for u in 0 1; do
  ws="$WORK/ws5-$u"; mkdir -p "$ws/.wskit"; printf 'BASE_BRANCH=dev\nVENDORED_PATHS=vendor\n' > "$ws/.wskit/kit.conf"
  r=$(mkwsrepo "$ws" pkga) || exit 2
  mkdir -p "$r/vendor"; printf 'x\n' > "$r/vendor/x.js"; git -C "$r" add -A; git -C "$r" commit -qm vendored
  if [[ "$u" == 1 ]]; then
    git init -q -b main "$ws"; printf 'src/\n.agent/\n' > "$ws/.gitignore"
    git -C "$ws" add .gitignore .wskit; git -C "$ws" commit -qm umbrella
  fi
  hook_fmt "$K5" "$ws/src/pkga/vendor/x.js" "$ws"
  eq "5: workspace root git repo=$u: the format hook skips a repo-relative VENDORED_PATHS file" "$out" skipped
  hook_guard "$K5" "$ws/src/pkga/vendor/x.js" "$ws"
  has "5: workspace root git repo=$u: the guard asks" "$ASK"
done

# =================================================================================================================
# 4: finding 4: VENDORED_PATHS naming a whole repo, or a directory above it, makes full's semgrep skip the repo
K4=$(mkwskit r4 'VERIFY_STACKS=py' 'FORMATTERS=@KIT@/kit/fmt.sh' 'CLIENT_EXPOSED_PREFIXES=MOCKPUB') || exit 2
WS4="$WORK/ws4"; mkdir -p "$WS4/.wskit"
R4=$(mkwsrepo "$WS4" pkga) || exit 2
git -C "$R4" checkout -q -b feature/a
mkdir -p "$R4/lib"
printf 'const k = "MOCKPUB_SECRET_KEY"; // SG_FLAG_ME\n' > "$R4/lib/x.js"
git -C "$R4" add -A; git -C "$R4" commit -qm vendored
for v in src/pkga src src/pkga/lib; do
  printf 'BASE_BRANCH=dev\nVENDORED_PATHS=%s\nSKIP=gitleaks lint\n' "$v" > "$WS4/.wskit/kit.conf"
  rm -f "$SG_LOG"; av "$WS4" "$K4" full
  all=$out$(cat "$WS4"/.agent/logs/*.log "$R4"/.agent/logs/*.log 2>/dev/null)
  out=$all
  hasnt "4: VENDORED_PATHS=$v: full's semgrep doesn't flag lib/x.js" 'lib/x\.js: semgrep-stub finding'
  hasnt "4: VENDORED_PATHS=$v: the value scan doesn't flag lib/x.js" 'lib/x\.js:1: secret-looking'
  rm -rf "$WS4/.agent" "$R4/.agent"
done
printf 'BASE_BRANCH=dev\nSKIP=gitleaks lint\n' > "$WS4/.wskit/kit.conf"
av "$WS4" "$K4" full
out=$out$(cat "$WS4"/.agent/logs/*.log "$R4"/.agent/logs/*.log 2>/dev/null)
has "4: control, no VENDORED_PATHS: semgrep flags lib/x.js" 'lib/x\.js: semgrep-stub finding'

# =================================================================================================================
# 6: finding 6: a real .env that arrives as a pure rename is flagged like an added one
K6=$(mkkit r6) || exit 2
mk6() {  # mk6 <name> <mv|cp>
  local r
  r=$(mkrepo "$1" 'SKIP=semgrep gitleaks lint') || return 2
  git -C "$r" checkout -q src/app.sh
  printf 'MOCK_DB_URL=postgres://localhost/dev\n' > "$r/.env.example"
  git -C "$r" add -A; git -C "$r" commit -qm base; git -C "$r" checkout -q -b feat
  if [[ "$2" == mv ]]; then git -C "$r" mv .env.example .env; else cp "$r/.env.example" "$r/.env"; git -C "$r" add -f .env; fi
  git -C "$r" commit -qm "dotenv ($2)"
  printf '%s\n' "$r"
}
for how in mv cp; do
  R=$(mk6 "r6-$how" "$how") || exit 2
  av "$R" "$K6" full
  out=$out$(cat "$R"/.agent/logs/*.log 2>/dev/null)
  has "6: a .env committed by $how fails full" 'VERIFY full: FAIL'
  has "6: a .env committed by $how is named" '\.env:1: real \.env file'
done

finish
