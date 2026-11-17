#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and stub bodies are literal text for the driver: nothing may expand
# The wrap-up review's plain bugs for core-verify S2e (one case group per finding). Driver runs call the core's driver
# by path ("$CORE/bin/agent-verify") in scratch git repos under $WORK; case kits are copies of the web mock (its
# VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped) with the VERIFY_STACKS line the case needs, and the
# workspace cases use the workspace mock. Tools are stubs in $WORK/bin; nothing reaches the network. Synthetic data only.
#   1  a linked worktree inside a workspace loads the workspace's config: BASE_BRANCH (no base-missing warning), and
#      EXTRA_FAST_CMD (a failing one fails the run, no stamp);
#   2  py `scan new` and `scan all` fail (exit 2 from the module, FAIL at the step) when ruff fails or prints no JSON
#      array; a ruff that prints `[]` still passes;
#   3  a plan whose only steps are all skipped by SKIP doesn't cover its targets (D-4);
#   4  a committed empty dotenv file is flagged like an untracked one (R29a);
#   5  with no scanner and a module that can't fall back, the failure keeps the module's reason (R27);
#   6  `paths` lists .gitlab-ci.yml and bitbucket-pipelines.yml as deploy config;
#   7  in a workspace, the "has no tests" and "aren't checked by any stack module" warnings carry the repo;
#   8  av_note_applied is gone (nothing called it).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD VENDORED_PATHS RUFF_MODE
DEMO_SRC="$CORE/tests/mocks/workspace/kit/stack-demo.sh"

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits, repos, runs ---------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> [<adapter line>...]: the web mock's kit without its verify lists, plus the lines; prints its adapter.conf
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$DEMO_SRC" "$d/stack-demo.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled repo at $WORK/<name>, src/app.sh committed then edited
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/.demo" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.demo/\n' > "$d/.gitignore"
  printf 'echo one\n' > "$d/src/app.sh"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf 'echo two\n' > "$d/src/app.sh"
  printf '%s\n' "$d"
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
no_file() { if [[ -e "$2" ]]; then out="(found $2)"$'\n'"$out"; bad "$1"; else ok; fi; }

[[ -x "$DEMO_SRC" ]] || { out=""; bad "the demo module (tests/mocks/workspace/kit/stack-demo.sh) is executable"; finish; exit $?; }

# =================================================================================================================
# 1: a linked worktree in a workspace reads the workspace's config
WKD="$WORK/kits/ws/kit"; mkdir -p "$WKD" || exit 2
cp -R "$CORE/tests/mocks/workspace/kit/." "$WKD/" || exit 2
WA="$WKD/adapter.conf"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$WA" || exit 2
printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' >> "$WA"
chmod +x "$WKD/stack-demo.sh"

WS="$WORK/ws"; mkdir -p "$WS/.wskit"
printf 'BASE_BRANCH=dev\nEXTRA_FAST_CMD=echo workspace extra ran; false\n' > "$WS/.wskit/kit.conf"
WR="$WS/src/pkga"; mkdir -p "$WR/src" "$WR/.demo"
git init -q -b dev "$WR" || exit 2
printf 'export const app = 1;\n' > "$WR/src/app.js"
: > "$WR/.demo/detect"
printf 'src\tchanged\n' > "$WR/.demo/affected"
printf 'step\ttest\tunit tests\t.\techo "# pass 1"\n' > "$WR/.demo/plan-fast"
printf '.claude/worktrees/\n' >> "$WR/.git/info/exclude"
git -C "$WR" add -A; git -C "$WR" commit -qm base
WT="$WR/.claude/worktrees/wt"
git -C "$WR" worktree add -q -b feature/wt "$WT" dev || exit 2
printf 'export const app = 2;\n' > "$WT/src/app.js"; git -C "$WT" commit -qam change
av "$WT" "$WA" fast
hasnt "1: a ws worktree: no base-missing warning (the workspace sets BASE_BRANCH=dev)" "base branch 'main' doesn't exist"
has "1: a ws worktree: the workspace's EXTRA_FAST_CMD runs" 'workspace extra ran'
rcis "1: a ws worktree: a failing workspace EXTRA_FAST_CMD fails the run" 1
no_file "1: a ws worktree: no stamp after that failure" "$WT/.agent/ws-stamp"

# =================================================================================================================
# 2: py's ruff pass fails closed (a stub ruff, a stub uv, a semgrep that doesn't work)
cat > "$WORK/bin/uv" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --version|version) echo "uv 0.0.0 (stub)"; exit 0 ;;
  run) shift; while [[ "${1:-}" == --* ]]; do shift; done; exec "$@" ;;
esac
exit 0
EOF
printf '#!/usr/bin/env bash\necho "semgrep: broken (stub)" >&2; exit 1\n' > "$WORK/bin/semgrep"
cat > "$WORK/bin/ruff" <<'EOF'
#!/usr/bin/env bash
# the scan calls "ruff check ... --output-format json"; RUFF_MODE says what it does
case "${RUFF_MODE:-clean}" in
  err) echo "ruff failed" >&2; echo "  Cause: Unknown rule selector in select from the CLI" >&2; exit 2 ;;
  text) echo "not json at all"; exit 0 ;;
  *) [[ "${1:-}" == check ]] && echo '[]'; exit 0 ;;
esac
EOF
chmod +x "$WORK/bin/uv" "$WORK/bin/semgrep" "$WORK/bin/ruff"
KPY=$(mkkit py 'VERIFY_STACKS=py') || exit 2
pyrepo() {  # pyrepo <name>: a py project with an added file; the semgrep fallback is the only scanner left
  local r
  r=$(mkrepo "$1" 'SKIP=gitleaks values lint') || return 2
  printf '[project]\nname = "svc"\nversion = "0.1.0"\n' > "$r/pyproject.toml"
  printf 'def f(x):\n    return x\n' > "$r/app.py"
  printf '%s\n' "$r"
}
RP=$(pyrepo r-py) || exit 2
AVENV=(RUFF_MODE=err); av "$RP" "$KPY" full
rcis "2: ruff exits 2: full fails" 1
has "2: ruff exits 2: the failure is at py's scan" 'FAIL — at "py scan new"'
has "2: ruff exits 2: ruff's message is shown" 'Unknown rule selector'
no_file "2: ruff exits 2: no stamp" "$RP/.agent/verify-stamp"
AVENV=(RUFF_MODE=text); av "$RP" "$KPY" full
rcis "2: ruff prints no JSON: full fails" 1
has "2: ruff prints no JSON: the failure is at py's scan" 'FAIL — at "py scan new"'
AVENV=(RUFF_MODE=err); av "$RP" "$KPY" audit
if [[ "$rc" == 0 ]]; then out="audit exit 0: $out"; bad "2: ruff exits 2: audit (scan all) doesn't pass"; else ok; fi
has "2: ruff exits 2: audit names py scan all" 'py scan all'
AVENV=(RUFF_MODE=clean); av "$RP" "$KPY" full
hasnt "2: a ruff that prints [] isn't a ruff failure" 'FAIL — at "py scan'
AVENV=()
rm -f "$WORK/bin/ruff"

# =================================================================================================================
# 3: a plan whose steps were all skipped by SKIP doesn't cover its targets (D-4)
KDEMO=$(mkkit demo 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2
R3=$(mkrepo r-skip 'SKIP=lint test') || exit 2
git -C "$R3" checkout -q -- src/app.sh
mkdir -p "$R3/pkg"; printf 'changed\n' > "$R3/pkg/b.txt"   # the only changed source
: > "$R3/.demo/detect"
printf 'pkg\tchanged\n' > "$R3/.demo/affected"
printf 'step\tlint\tlint (pkg)\tpkg\techo linted\nstep\ttest\tunit (pkg)\tpkg\techo "1 passed"\n' > "$R3/.demo/plan-fast"
av "$R3" "$KDEMO" fast
has "3: both steps skipped by SKIP: pkg/b.txt is counted as untested" 'untested: 1 files'
has "3: both steps skipped by SKIP: the run still passes" 'VERIFY fast: PASS'
R3B=$(mkrepo r-noskip) || exit 2
git -C "$R3B" checkout -q -- src/app.sh
mkdir -p "$R3B/pkg" "$R3B/.demo"; printf 'changed\n' > "$R3B/pkg/b.txt"
cp "$R3/.demo/detect" "$R3/.demo/affected" "$R3/.demo/plan-fast" "$R3B/.demo/"
av "$R3B" "$KDEMO" fast
hasnt "3: control, the steps run: pkg/b.txt is covered" 'untested:'

# =================================================================================================================
# 4: a committed empty dotenv file is flagged like an untracked one (R29a); the file is created empty, never read
KBASE=$(mkkit base) || exit 2
ENVNAME=".env"; ENVNAME+=".review"
R4=$(mkrepo r-envc 'SKIP=semgrep gitleaks') || exit 2
git -C "$R4" checkout -q -b feature/x
: > "$R4/$ENVNAME"; git -C "$R4" add -A; git -C "$R4" commit -qm dotenv
av "$R4" "$KBASE" full
rcis "4: a committed empty dotenv file fails full" 1
has "4: a committed empty dotenv file is flagged by name" "$ENVNAME:1: real"
R4B=$(mkrepo r-envu 'SKIP=semgrep gitleaks') || exit 2
git -C "$R4B" checkout -q -b feature/x
: > "$R4B/$ENVNAME"
av "$R4B" "$KBASE" full
has "4: control, the untracked one is flagged" "$ENVNAME:1: real"
R4C=$(mkrepo r-envt 'SKIP=semgrep gitleaks') || exit 2
git -C "$R4C" checkout -q -b feature/x
: > "$R4C/$ENVNAME.example"; git -C "$R4C" add -A; git -C "$R4C" commit -qm template
av "$R4C" "$KBASE" full
hasnt "4: a committed empty template isn't flagged" "example:1: real"

# =================================================================================================================
# 5: no scanner works and py can't fall back (no ruff on PATH): the failure keeps py's reason (R27)
P5="$WORK/path5"; mkdir -p "$P5"
for t in bash env git jq awk sed grep find sort cut tr head tail wc mkdir rm mv cp cat dirname basename readlink realpath \
         sha256sum xargs date mktemp tee printf ls stat uname id tty comm diff touch chmod; do
  s=$(command -v "$t" 2>/dev/null) && [[ "$s" == /* ]] && ln -sf "$s" "$P5/$t"
done
cp "$WORK/bin/uv" "$P5/uv"; cp "$WORK/bin/semgrep" "$P5/semgrep"; printf '#!/usr/bin/env bash\nexit 0\n' > "$P5/node"; chmod +x "$P5/node"
R5=$(pyrepo r-noruff) || exit 2
AVENV=(PATH="$P5"); av "$R5" "$KPY" full; AVENV=()
has "5: no scanner: the step fails" 'FAIL — at "code scanner works'
has "5: no scanner: py's reason is kept" 'py: ruff is not on PATH'

# =================================================================================================================
# 6: paths lists the CI pipeline files as deploy config
R6=$(mkrepo r-ci) || exit 2
printf 'build:\n  script: echo hi\n' > "$R6/.gitlab-ci.yml"
printf 'pipelines: {}\n' > "$R6/bitbucket-pipelines.yml"
av "$R6" "$KBASE" paths
has "6: paths lists .gitlab-ci.yml" '^deploy config:.*\.gitlab-ci\.yml'
has "6: paths lists bitbucket-pipelines.yml" '^deploy config:.*bitbucket-pipelines\.yml'

# =================================================================================================================
# 7: in a workspace the coverage warnings say which repo
WS7="$WORK/ws7"; mkdir -p "$WS7/.wskit"; printf 'BASE_BRANCH=dev\n' > "$WS7/.wskit/kit.conf"
for p in pkga pkgb; do
  r="$WS7/src/$p"; mkdir -p "$r/lib" "$r/docs2" "$r/.demo"
  git init -q -b dev "$r" || exit 2
  printf '1\n' > "$r/lib/a.js"; : > "$r/.demo/detect"
  printf 'lib\tchanged\n' > "$r/.demo/affected"
  printf 'step\ttest\tunit\t.\techo "# pass 1"\nuntested\tlib\tno test script\n' > "$r/.demo/plan-fast"
  git -C "$r" add -A; git -C "$r" commit -qm base
  printf '2\n' > "$r/lib/a.js"; printf 'x\n' > "$r/docs2/notes.txt"
done
av "$WS7" "$WA" fast
has "7: pkga's no-tests warning carries the repo" '! src/pkga/lib has no tests'
has "7: pkgb's no-tests warning carries the repo" '! src/pkgb/lib has no tests'
has "7: pkga's unchecked-files warning carries the repo" "aren't checked by any stack module: src/pkga/docs2/notes.txt"
has "7: pkgb's unchecked-files warning carries the repo" "aren't checked by any stack module: src/pkgb/docs2/notes.txt"
hasnt "7: no unprefixed unchecked-files warning" "aren't checked by any stack module: docs2/notes.txt"

# =================================================================================================================
# 8: the dead helper is gone
if grep -rq 'av_note_applied' "$CORE/lib" "$CORE/bin" "$CORE/hooks"; then out=$(grep -rn 'av_note_applied' "$CORE/lib" "$CORE/bin" "$CORE/hooks"); bad "8: av_note_applied is gone"; else ok; fi

finish
