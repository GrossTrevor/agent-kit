#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# core-verify T21 (R37 for the other modes; core-workflow D-8: A): diff, audit, paths, formal and e2e in a multi-repo
# workspace. The root is the workspace root (T20). diff, audit and paths write ONE report with a section per repo; formal
# uses the workspace root's formal/; e2e runs in the repo that holds the cwd and, at the workspace root, fails with
# "run e2e from inside one repo". A linked worktree of one repo is a plain repo for every mode. No mode here writes or
# changes the stamp (R10).
#
# The contract this pins for the implementer:
#   - A repo's section starts at a heading line naming it by kc_repo_name (e.g. "src/pkga"): the name, optionally after
#     markdown '#'s and/or the word "repo", optionally in backticks, and then the end of the line, a space, ':' or '('
#     and more text. "## src/pkga", "### repo `src/pkga` (feature/a)" and "src/pkga:" all qualify; "- src/pkga/x.js"
#     doesn't. It runs to the next repo's heading. Each repo has exactly one such heading in a report.
#   - diff: one report at the workspace root's RISK_REPORT_FILE (.agent/change-report.md), none in a repo; its first line
#     is "# Change report: <level>" for the whole workspace, and that title appears once. A section per changed repo
#     (pkga, pkgc) holds that repo's changed files, risk paths and dependency changes (its module's deps-diff, run with
#     AV_ROOT at the repo), and nothing from another repo. The unchanged pkgb's section, if there is one, lists none of
#     them. Nothing comes from a module at the workspace root. One "VERIFY diff:" line.
#   - audit: one .agent/audit/report.md at the workspace root, none in a repo; "# Audit of existing code" once; a section
#     for every repo (audit scans existing code, changed or not) holding that repo's findings only; one
#     "AUDIT: 3 new, 0 accepted, 0 in vendored code" line (the counts over every repo) and one "VERIFY audit:" line.
#     semgrep runs inside each repo, never at the workspace root.
#   - paths: stdout, exit 0; the first line is "root: <workspace root>"; a section for every repo with its base
#     ("base branch: dev"), its own module "paths" lines and its own deploy config files, nothing of another repo's;
#     no module output from the workspace root.
#   - formal, at the workspace root and from inside a repo: TLC runs <workspace root>/formal/<model>/, never a repo's
#     formal/. tlc is a stub.
#   - e2e: from inside src/pkga (its root or a subdirectory), E2E_CMD runs with src/pkga as its cwd, and the run
#     passes. At the workspace root it exits non-zero with "run e2e from inside one repo" and runs nothing.
#   - a linked worktree of pkga: diff, audit and paths behave as in a plain repo (the worktree's own report and paths,
#     no repo sections), e2e and formal run in the worktree.
#   - R10: the workspace root's stamp keeps its bytes and mtime through every run; no run writes a stamp anywhere else.
#
# The workspace ($WORK/ws, not itself a git repo): .wskit/kit.conf (BASE_BRANCH=dev), three repos under src/ initialised
# on dev, each with src/app.js and the demo module's answers in .demo/ committed, as in tests/test-verify-workspace.sh:
#   src/pkga  on feature/a: a committed src/api/a-only.js (API surface); its deps-diff names synthetic-dep-a; a Procfile
#             and formal/RepoOnly committed on dev
#   src/pkgb  on dev, clean
#   src/pkgc  on dev, an untracked migrations/0001_c_only.sql (database migrations)
# The workspace root has a .demo/ too (deps-diff synthetic-dep-root, paths synthetic-paths-root, semgrep findings
# synthetic.root-rule), so a module or scanner run at the root shows up. Each repo's .demo/sg-findings feeds the stub
# semgrep from inside that repo. Synthetic data only; semgrep, gitleaks and tlc are stubs; nothing reaches the network.
# SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  AGENT_SKIP_VERIFY_GATE VENDORED_PATHS SCAN_RULE_PACKS KIT_STATUS_NOW RISK_PATHS DIFF_CMD E2E_CMD E2E_COMPOSE \
  E2E_FILTER FORMAL_MODEL AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE CLIENT_EXPOSED_PREFIXES
LAST=""
OLD=1000000000   # a fixed, synthetic mtime (2001) for "the stamp wasn't touched"
REPOS=(src/pkga src/pkgb src/pkgc)

# ---- The kit ---------------------------------------------------------------------------------------------------------
KD="$WORK/kits/ws/kit"
mkdir -p "$KD" || exit 2
cp -R "$CORE/tests/mocks/workspace/kit/." "$KD/" || exit 2
A="$KD/adapter.conf"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$A" || exit 2
printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' >> "$A"
chmod +x "$KD/stack-demo.sh"

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# semgrep: --version answers; "scan ... -o <f>" records its cwd in $WORK/sg.log and writes, as semgrep --json would, one
# result per "<rule>\t<path>\t<line>" row of <cwd>/.demo/sg-findings.
{
  printf '#!/usr/bin/env bash\nSG_LOG=%q\n' "$WORK/sg.log"
  cat <<'EOF'
case "${1:-}" in
  --version) echo 1.99.0; exit 0 ;;
  scan) ;;
  *) echo "synthetic semgrep: unknown command ${1:-}" >&2; exit 2 ;;
esac
pwd -P >> "$SG_LOG"
o="" prev=""
for a in "$@"; do
  case "$prev" in -o|--output|--json-output) o=$a ;; esac
  case "$a" in --output=*|--json-output=*) o=${a#*=} ;; esac
  prev=$a
done
r='{"results":[],"errors":[]}'
if [[ -f .demo/sg-findings ]]; then
  r=$(jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t")
        | {check_id: .[0], path: .[1], start: {line: (.[2] | tonumber)}}) | {results: ., errors: []}' .demo/sg-findings)
fi
if [[ -n "$o" ]]; then printf '%s\n' "$r" > "$o"; else printf '%s\n' "$r"; fi
exit 0
EOF
} > "$WORK/bin/semgrep"
# gitleaks: version answers; "dir" and "git" find nothing (an empty JSON list to --report-path).
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version) echo 8.19.0; exit 0 ;;
  git|dir) ;;
  *) echo "synthetic gitleaks: unknown command ${1:-}" >&2; exit 1 ;;
esac
rp="" prev=""
for a in "$@"; do
  [[ "$prev" == --report-path || "$prev" == -r ]] && rp=$a
  [[ "$a" == --report-path=* ]] && rp=${a#*=}
  prev=$a
done
[[ -z "$rp" ]] || printf '[]\n' > "$rp"
exit 0
EOF
# tlc: records "<config>\t<spec>" (resolved against its cwd) in $WORK/tlc.log; the config's
# "\* synthetic-tlc-result: <r>" line decides: pass (or none) rc 0, invariant rc 12 with a violation.
{
  printf '#!/usr/bin/env bash\nTLC_LOG=%q\n' "$WORK/tlc.log"
  cat <<'EOF'
spec="" cfg="" prev=""
for a in "$@"; do
  [[ "$prev" == -config ]] && cfg=$a
  prev=$a; spec=$a
done
[[ "$spec" == *.tla ]] || spec="$spec.tla"
[[ -n "$cfg" ]] || cfg="${spec%.tla}.cfg"
abs() { if [[ "$1" == /* ]]; then realpath -m -- "$1"; else realpath -m -- "$PWD/$1"; fi; }
printf '%s\t%s\n' "$(abs "$cfg")" "$(abs "$spec")" >> "$TLC_LOG"
for f in "$spec" "$cfg"; do [[ -f "$f" ]] || { echo "Error: synthetic tlc could not find $f"; exit 1; }; done
r=$(sed -n 's/^\\\* synthetic-tlc-result: *//p' "$cfg" | head -n1)
case "${r:-pass}" in
  pass) echo "Model checking completed. No error has been found."; exit 0 ;;
  invariant) echo "Error: Invariant Safe is violated."; exit 12 ;;
  *) echo "Error: synthetic tlc stopped early"; exit 1 ;;
esac
EOF
} > "$WORK/bin/tlc"
# The e2e command: records its cwd in $WORK/e2e.log and prints test results.
{
  printf '#!/usr/bin/env bash\n'
  printf 'pwd -P >> %q\n' "$WORK/e2e.log"
  printf 'echo "Tests  4 passed (4)"\n'
} > "$WORK/bin/synthetic-e2e"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks" "$WORK/bin/tlc" "$WORK/bin/synthetic-e2e"
for t in semgrep gitleaks tlc; do got=$(command -v "$t"); eq "the stub $t shadows any real one" "$got" "$WORK/bin/$t"; done

# ---- The workspace ---------------------------------------------------------------------------------------------------
demo() {  # demo <dir> <tag>: the demo module applies there; its paths line and semgrep finding carry <tag>
  mkdir -p "$1/.demo" || return 2
  : > "$1/.demo/detect"
  printf 'synthetic-paths-%s\n' "$2" > "$1/.demo/paths"
  printf 'synthetic.%s-rule\tsrc/app.js\t1\n' "$2" > "$1/.demo/sg-findings"
}
model() {  # model <dir> <model>: formal/<model>/ with a passing config and a mutant that fails with a violation
  local d="$1/formal/$2"
  mkdir -p "$d" || return 2
  printf 'INVARIANT Safe\n\\* synthetic-tlc-result: pass\n' > "$d/$2.cfg"
  printf 'INVARIANT Safe\n\\* synthetic-tlc-result: invariant\n' > "$d/$2.mutant.cfg"
  printf -- '---- MODULE %s ----\nVARIABLE x\nInit == x = 0\nNext == x %s = x + 1\nSafe == x >= 0\n====\n' "$2" "'" > "$d/$2.tla"
}
seed() {  # seed <repo> <tag>: a repo on dev with src/app.js and the demo answers committed
  local r=$1
  mkdir -p "$r/src" || return 2
  git init -q -b dev "$r" || return 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  demo "$r" "$2" || return 2
  printf '.claude/worktrees/\n' >> "$r/.git/info/exclude"
}
WS="$WORK/ws"
mkdir -p "$WS/.wskit"; printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
demo "$WS" root || exit 2
printf 'package.json\tadded\tsynthetic-dep-root\t\t9.9.9\n' > "$WS/.demo/deps-diff"
model "$WS" Counter || exit 2
seed "$WS/src/pkga" a || exit 2
printf 'package.json\tadded\tsynthetic-dep-a\t\t1.0.0\n' > "$WS/src/pkga/.demo/deps-diff"
printf 'web: synthetic-server\n' > "$WS/src/pkga/Procfile"
model "$WS/src/pkga" RepoOnly || exit 2
seed "$WS/src/pkgb" b || exit 2
seed "$WS/src/pkgc" c || exit 2
for p in pkga pkgb pkgc; do
  { git -C "$WS/src/$p" add -A && git -C "$WS/src/$p" commit -qm base; } || exit 2
done
git -C "$WS/src/pkga" checkout -q -b feature/a || exit 2
mkdir -p "$WS/src/pkga/src/api"; printf 'export const a = 1;\n' > "$WS/src/pkga/src/api/a-only.js"
{ git -C "$WS/src/pkga" add -A && git -C "$WS/src/pkga" commit -qm change; } || exit 2
mkdir -p "$WS/src/pkgc/migrations"; printf -- '-- synthetic\n' > "$WS/src/pkgc/migrations/0001_c_only.sql"
WS_STAMP="$WS/.agent/ws-stamp"
mkdir -p "$WS/.agent"; printf 'synthetic-stamp-0001\n' > "$WS_STAMP"; touch -d "@$OLD" "$WS_STAMP"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
ENVS=()
av() {  # av <dir> <args...>: the core's driver in <dir> with ENVS; output in $out and $LAST, exit in $rc
  local d=$1 raw; shift
  rm -f "$WORK/sg.log" "$WORK/tlc.log" "$WORK/e2e.log"
  raw=$(cd "$d" && env "${ENVS[@]}" KIT_ADAPTER="$A" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify %s\nexit %s\n%s\n' "$d" "${ENVS[*]}" "$*" "$rc" "$out"; fi
  ENVS=()
  return 0
}
h() { out=$LAST; has "$@"; }
hn() { out=$LAST; hasnt "$@"; }
count() { local n; n=$(grep -cE -- "$2" <<<"$1") || true; echo "${n:-0}"; }  # count <text> <ERE>
logged() {  # logged <file>: its lines, sorted, unique, $WORK/ dropped, tabs as " : ", joined by " | "
  [[ -f "$1" ]] || return 0
  sed "s|$WORK/||g; s|\t| : |g" "$1" | sort -u | paste -sd'|' - | sed 's/|/ | /g'
}
in_repos() {  # in_repos <relative path>: the repos under $WS/src where it exists
  local r found=""
  for r in "$WS"/src/*; do [[ -e "$r/$1" ]] && found+="${found:+ }${r#"$WS"/}"; done
  echo "$found"
}
is_head() {  # is_head <line> <repo name>: the line is that repo's section heading
  local re="^(#+[[:space:]]+)?([Rr]epo:?[[:space:]]+)?\`?$2\`?([[:space:]:(].*)?\$"
  [[ "$1" =~ $re ]]
}
heads() {  # heads <text> <repo name>: how many heading lines name the repo
  local line n=0
  while IFS= read -r line; do is_head "$line" "$2" && n=$((n + 1)); done <<<"$1"
  echo "$n"
}
section() {  # section <text> <repo name>: the lines after its heading, up to the next repo's heading
  local line in=0 p
  while IFS= read -r line; do
    if is_head "$line" "$2"; then in=1; continue; fi
    (( in )) || continue
    for p in "${REPOS[@]}"; do is_head "$line" "$p" && { in=0; break; }; done
    (( in )) && printf '%s\n' "$line"
  done <<<"$1"
}
shas() {  # shas <name> <text> <ERE>: the text matches
  if grep -qE -- "$3" <<<"$2"; then ok; else out="$2"; bad "$1 (wanted /$3/)"; fi
}
shasnt() {  # shasnt <name> <text> <ERE>: the text doesn't match
  if grep -qE -- "$3" <<<"$2"; then out="$2"; bad "$1 (must not match /$3/)"; else ok; fi
}
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
stamp_kept() {  # stamp_kept <label>: R10, the root stamp's bytes and mtime, and no stamp anywhere else
  eq "$1 R10: the workspace root's stamp keeps its bytes" "$(cat "$WS_STAMP" 2>/dev/null)" synthetic-stamp-0001
  eq "$1 R10: the workspace root's stamp keeps its mtime" "$(mtime "$WS_STAMP")" "$OLD"
  eq "$1 R10: no stamp inside a repo" "$(in_repos .agent/ws-stamp)" ""
  local s=("$WS_STAMP"*)
  eq "$1 R10: no temporary stamp beside the root's" "${#s[@]}" 1
}
sections_ok() {  # sections_ok <label> <text> <repo...>: each named repo has exactly one heading
  local p
  for p in "${@:3}"; do eq "$1: exactly one section headed $p" "$(heads "$2" "$p")" 1; done
}

# The heading rule itself (controls): what counts as src/pkga's heading, and what doesn't.
for l in '## src/pkga' '### repo `src/pkga` (feature/a)' 'src/pkga:' 'repo: src/pkga' '## src/pkga — base dev'; do
  if is_head "$l" src/pkga; then ok; else out=$l; bad "control: a heading for src/pkga: $l"; fi
done
for l in '- src/pkga/src/app.js' 'deploy config: src/pkga/Procfile' '## src/pkgab' '## Changed files' 'src/pkga/x.js'; do
  if is_head "$l" src/pkga; then out=$l; bad "control: not a heading for src/pkga: $l"; else ok; fi
done

# ---- diff at the workspace root: one report, a section per changed repo ----------------------------------------------
av "$WS" diff
code "ws diff: exits 0" 0
eq "ws diff: one summary line" "$(count "$LAST" '^VERIFY diff: ')" 1
h "ws diff: the summary names the report" '^VERIFY diff: report written'
REP="$WS/.agent/change-report.md"
r=""; [[ -f "$REP" ]] && r=$(<"$REP")
if [[ -f "$REP" ]]; then ok; else out=$LAST; bad "ws diff: the report is at the workspace root ($REP)"; fi
eq "ws diff: no report inside a repo" "$(in_repos .agent/change-report.md)" ""
eq "ws diff: the report's first line is the workspace's level" "$(head -n1 <<<"$r")" "# Change report: RISK"
eq "ws diff: one report (one title)" "$(count "$r" '^# Change report: ')" 1
sections_ok "ws diff" "$r" src/pkga src/pkgc
sa=$(section "$r" src/pkga); sc=$(section "$r" src/pkgc); sb=$(section "$r" src/pkgb)
shas "ws diff: pkga's section flags its API file" "$sa" 'API surface.*a-only\.js'
shas "ws diff: pkga's section has its dependency change (its module, AV_ROOT at pkga)" "$sa" 'synthetic-dep-a'
shasnt "ws diff: pkga's section has nothing of pkgc's" "$sa" '0001_c_only'
shas "ws diff: pkgc's section flags its migration" "$sc" 'database migrations.*0001_c_only\.sql'
shasnt "ws diff: pkgc's section has nothing of pkga's" "$sc" 'a-only\.js|synthetic-dep-a'
shasnt "ws diff: pkgb's section (if any) lists no other repo's change" "$sb" 'a-only\.js|0001_c_only|synthetic-dep-a'
shasnt "ws diff: no module ran at the workspace root" "$r" 'synthetic-dep-root'
hn "ws diff: no git errors from treating the workspace root as a repo" 'fatal: not a git repository'
stamp_kept "ws diff"

# From inside an unchanged repo, the root and the report are the workspace's.
rm -f "$REP"
av "$WS/src/pkgb" diff
code "ws diff from inside pkgb: exits 0" 0
r=""; [[ -f "$REP" ]] && r=$(<"$REP")
sections_ok "ws diff from inside pkgb" "$r" src/pkga src/pkgc
eq "ws diff from inside pkgb: no report inside a repo" "$(in_repos .agent/change-report.md)" ""
stamp_kept "ws diff from inside pkgb"

# ---- audit at the workspace root: one report, a section for every repo ------------------------------------------------
av "$WS" audit
code "ws audit: exits 0" 0
eq "ws audit: one AUDIT line, counted over every repo" "$(count "$LAST" '^AUDIT: ')" 1
h "ws audit: three new findings, one per repo" '^AUDIT: 3 new, 0 accepted, 0 in vendored code'
eq "ws audit: one summary line" "$(count "$LAST" '^VERIFY audit: ')" 1
eq "ws audit: semgrep scans inside each repo, never at the root" "$(logged "$WORK/sg.log")" \
  "ws/src/pkga | ws/src/pkgb | ws/src/pkgc"
AREP="$WS/.agent/audit/report.md"
r=""; [[ -f "$AREP" ]] && r=$(<"$AREP")
if [[ -f "$AREP" ]]; then ok; else out=$LAST; bad "ws audit: the report is at the workspace root ($AREP)"; fi
eq "ws audit: no audit report inside a repo" "$(in_repos .agent/audit/report.md)" ""
eq "ws audit: one report (one title)" "$(count "$r" '^# Audit of existing code')" 1
sections_ok "ws audit" "$r" src/pkga src/pkgb src/pkgc
for t in a b c; do
  sec=$(section "$r" "src/pkg$t")
  shas "ws audit: pkg$t's section has its finding" "$sec" "synthetic\\.$t-rule"
  shasnt "ws audit: pkg$t's section has no other repo's finding" "$sec" "synthetic\\.[^$t]-rule|synthetic\\.root-rule"
done
shasnt "ws audit: nothing scanned at the workspace root" "$r" 'synthetic\.root-rule'
stamp_kept "ws audit"

# ---- paths at the workspace root: a section for every repo ------------------------------------------------------------
av "$WS" paths
code "ws paths: exits 0" 0
eq "ws paths: the first line is the workspace root" "$(head -n1 <<<"$LAST")" "root: $WS"
sections_ok "ws paths" "$LAST" src/pkga src/pkgb src/pkgc
for t in a b c; do
  sec=$(section "$LAST" "src/pkg$t")
  shas "ws paths: pkg$t's section has its base" "$sec" 'base branch: dev'
done
sa=$(section "$LAST" src/pkga); sb=$(section "$LAST" src/pkgb); sc=$(section "$LAST" src/pkgc)
shas "ws paths: pkga's section has its module's paths" "$sa" 'synthetic-paths-a'
shas "ws paths: pkga's section has its deploy config" "$sa" 'deploy config: .*Procfile'
shas "ws paths: pkgc's section has its module's paths" "$sc" 'synthetic-paths-c'
shasnt "ws paths: pkgc's section has nothing of pkga's" "$sc" 'synthetic-paths-a|Procfile'
shasnt "ws paths: pkgb's section has nothing of another repo's" "$sb" 'synthetic-paths-[ac]|Procfile'
shasnt "ws paths: pkga's section has nothing of pkgc's" "$sa" 'synthetic-paths-c'
hn "ws paths: no module ran at the workspace root" 'synthetic-paths-root'
stamp_kept "ws paths"

# ---- formal: the workspace root's formal/ ------------------------------------------------------------------------------
CM="ws/formal/Counter"
for d in "$WS" "$WS/src/pkga"; do
  lab="ws formal from ${d#"$WORK"/}"
  av "$d" formal
  code "$lab: exits 0" 0
  eq "$lab: one summary line, a PASS" "$(count "$LAST" '^VERIFY formal: PASS')" 1
  eq "$lab: TLC runs the workspace root's model (both configs), never a repo's formal/" "$(logged "$WORK/tlc.log")" \
    "$CM/Counter.cfg : $CM/Counter.tla | $CM/Counter.mutant.cfg : $CM/Counter.tla"
  stamp_kept "$lab"
done

# ---- e2e: in the repo that holds the cwd; never at the root -----------------------------------------------------------
for d in "$WS/src/pkga" "$WS/src/pkga/src"; do
  lab="ws e2e from ${d#"$WORK"/}"
  ENVS=(E2E_CMD=synthetic-e2e)
  av "$d" e2e
  code "$lab: exits 0" 0
  eq "$lab: one summary line, a PASS" "$(count "$LAST" '^VERIFY e2e: PASS')" 1
  eq "$lab: E2E_CMD runs in pkga, once" "$(cat "$WORK/e2e.log" 2>/dev/null)" "$WS/src/pkga"
  stamp_kept "$lab"
done
ENVS=(E2E_CMD=synthetic-e2e)
av "$WS/src/pkgb" e2e
eq "ws e2e from inside pkgb: E2E_CMD runs in pkgb" "$(cat "$WORK/e2e.log" 2>/dev/null)" "$WS/src/pkgb"

ENVS=(E2E_CMD=synthetic-e2e)
av "$WS" e2e
if [[ "$rc" != 0 ]]; then ok; else out=$LAST; bad "ws e2e at the root: exits non-zero"; fi
h "ws e2e at the root: says to run it from inside one repo" 'run e2e from inside one repo'
hn "ws e2e at the root: not a PASS" '^VERIFY e2e: PASS'
eq "ws e2e at the root: E2E_CMD never runs" "$(cat "$WORK/e2e.log" 2>/dev/null)" ""
stamp_kept "ws e2e at the root"

# ---- A linked worktree of pkga: a plain repo for every mode ----------------------------------------------------------
WT="$WS/src/pkga/.claude/worktrees/wt"
if git -C "$WS/src/pkga" worktree add -q -b feature/wt "$WT" feature/a; then ok; else out="git worktree add $WT"; bad "the worktree is made"; fi
mkdir -p "$WT/src/routes"; printf 'export const wt = 1;\n' > "$WT/src/routes/wt-only.js"

av "$WT" diff
code "worktree diff: exits 0" 0
WREP="$WT/.agent/change-report.md"
r=""; [[ -f "$WREP" ]] && r=$(<"$WREP")
if [[ -f "$WREP" ]]; then ok; else out=$LAST; bad "worktree diff: the report is the worktree's ($WREP)"; fi
eq "worktree diff: first line" "$(head -n1 <<<"$r")" "# Change report: RISK"
shas "worktree diff: compared with the workspace's base (BASE_BRANCH=dev from the workspace root's config)" "$r" 'Compared with `dev`'
shas "worktree diff: its own change" "$r" 'API surface.*wt-only\.js'
shas "worktree diff: its branch's change" "$r" 'a-only\.js'
shasnt "worktree diff: nothing of another repo's" "$r" '0001_c_only|synthetic-dep-root'
for p in "${REPOS[@]}"; do eq "worktree diff: no section for $p" "$(heads "$r" "$p")" 0; done

av "$WT" audit
code "worktree audit: exits 0" 0
h "worktree audit: its own finding only" '^AUDIT: 1 new, 0 accepted, 0 in vendored code'
eq "worktree audit: semgrep scans the worktree" "$(logged "$WORK/sg.log")" "ws/src/pkga/.claude/worktrees/wt"
r=""; [[ -f "$WT/.agent/audit/report.md" ]] && r=$(<"$WT/.agent/audit/report.md")
shas "worktree audit: the report is the worktree's" "$r" 'synthetic\.a-rule'
for p in "${REPOS[@]}"; do eq "worktree audit: no section for $p" "$(heads "$r" "$p")" 0; done

av "$WT" paths
code "worktree paths: exits 0" 0
eq "worktree paths: the root is the worktree" "$(head -n1 <<<"$LAST")" \
  "root: $WT (a linked worktree; main checkout $WS/src/pkga)"
h "worktree paths: its base" '^base branch: dev'
h "worktree paths: its module's paths" 'synthetic-paths-a'
for p in "${REPOS[@]}"; do eq "worktree paths: no section for $p" "$(heads "$LAST" "$p")" 0; done

av "$WT" formal
code "worktree formal: exits 0" 0
WM="ws/src/pkga/.claude/worktrees/wt/formal/RepoOnly"
eq "worktree formal: TLC runs the worktree's own formal/" "$(logged "$WORK/tlc.log")" \
  "$WM/RepoOnly.cfg : $WM/RepoOnly.tla | $WM/RepoOnly.mutant.cfg : $WM/RepoOnly.tla"

ENVS=(E2E_CMD=synthetic-e2e)
av "$WT" e2e
code "worktree e2e: exits 0" 0
eq "worktree e2e: E2E_CMD runs in the worktree" "$(cat "$WORK/e2e.log" 2>/dev/null)" "$WT"
if compgen -G "$WT/.agent/ws-stamp*" >/dev/null; then out=$(ls -la "$WT/.agent"); bad "worktree R10: no mode wrote a stamp in the worktree"; else ok; fi
stamp_kept "worktree modes"

cd "$WORK" || exit 2
finish
