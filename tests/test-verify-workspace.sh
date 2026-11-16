#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-verify T20 (R37 for fast and full; core-workflow D-8: A): agent-verify in a multi-repo workspace. The root is the
# workspace root; the stack modules and full's scanners run once per repo, with AV_ROOT set to that repo, against that
# repo's own base, and every label starts with the repo's name (kc_repo_name, e.g. "src/pkga"). Logs, .agent/last-tests
# and the stamp sit at the workspace root, under one summary line; the stamp is kit_fingerprint <root>, which covers
# every repo and is what kit-status --check reads. A linked worktree of one repo is verified alone, as in repo mode,
# with its own stamp.
# The workspace ($WORK/ws, not itself a git repo): .wskit/kit.conf (BASE_BRANCH=dev) and three repos under src/, each
# initialised on dev (no main branch, so a base read anywhere but the workspace root's config wouldn't resolve), each
# with src/app.js and the demo module's answers in .demo/ committed:
#   src/pkga  on feature/a, with a committed change to src/app.js (changed only through its base)
#   src/pkgb  on dev, clean (not changed)
#   src/pkgc  on dev, with an uncommitted change to src/app.js
# The workspace root has a .demo/ too, so a module run at the root (not per repo) shows up. Each repo's plan is one
# "unit tests" step whose command appends its cwd to $WORK/ran.log and prints node-test evidence. VERIFY_GRAPHS points
# the demo module at a probe that records "<AV_ROOT>\t<path>" for each changed path it is given.
# Cases:
#   - fast at the root, and from inside an unchanged repo: changed repos only (pkga, pkgc), never the root or pkgb; per-repo
#     labels; per-repo changed paths, unprefixed and against the workspace's base; no base-missing warning; one
#     summary; logs and .agent/last-tests at the root only; the root stamp equals kit_fingerprint <root>, and
#     kit-status --check reads it as "on this exact tree"; an edit in the unchanged repo makes it stale, and the next
#     fast checks that repo too;
#   - fast --all: every repo, labelled;
#   - full: the scanners (stub semgrep and gitleaks in $WORK/bin) run per changed repo, labelled, gitleaks over that
#     repo's <base>..HEAD; one summary; the root stamp;
#   - a linked worktree of pkga: verified alone (only the worktree runs, unprefixed labels), its own stamp holding the
#     worktree's own fingerprint; the workspace root's stamp keeps its bytes and mtime.
# The kit is a $WORK copy of the workspace mock's kit/ with VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS dropped, then
# VERIFY_STAMP, VERIFY_STACKS (the demo module) and VERIFY_GRAPHS (the probe) appended. The driver and kit-status run by
# path. Synthetic data only; nothing reaches the network. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
KST="$CORE/bin/kit-status"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  AGENT_SKIP_VERIFY_GATE VENDORED_PATHS SCAN_RULE_PACKS KIT_STATUS_NOW
LAST=""
OLD=1000000000   # a fixed, synthetic mtime (2001) for "the stamp wasn't touched"

# ---- The kit ---------------------------------------------------------------------------------------------------------
KD="$WORK/kits/ws/kit"
mkdir -p "$KD" || exit 2
cp -R "$CORE/tests/mocks/workspace/kit/." "$KD/" || exit 2
A="$KD/adapter.conf"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$A" || exit 2
printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' \
  'VERIFY_GRAPHS=@KIT@/kit/stack-demo.sh|@KIT@/kit/graph-probe.sh' >> "$A"
# The graph probe: "affected" records each changed path it is handed, with the AV_ROOT it was called for.
cat > "$KD/graph-probe.sh" <<EOF
#!/usr/bin/env bash
[[ "\${1:-}" == affected ]] || exit 3
if [[ -n "\${AV_CHANGED:-}" && -f "\$AV_CHANGED" ]]; then
  while IFS= read -r f; do [[ -z "\$f" ]] || printf '%s\t%s\n' "\${AV_ROOT:-?}" "\$f" >> "$WORK/graph.log"; done < "\$AV_CHANGED"
fi
printf '.\tthe whole repo\n'
EOF
chmod +x "$KD/graph-probe.sh" "$KD/stack-demo.sh"

# ---- Stub scanners: semgrep records its cwd per scan; gitleaks records its arguments ----------------------------------
cat > "$WORK/bin/semgrep" <<EOF
#!/usr/bin/env bash
case "\${1:-}" in
  --version) echo 1.99.0; exit 0 ;;
  scan) pwd -P >> "$WORK/sg.log"; exit 0 ;;
  *) echo "synthetic semgrep: unknown command \${1:-}" >&2; exit 2 ;;
esac
EOF
cat > "$WORK/bin/gitleaks" <<EOF
#!/usr/bin/env bash
case "\${1:-}" in
  version|--version) echo 8.19.0; exit 0 ;;
  git|dir) printf '%s\n' "\$*" >> "$WORK/gl.log"; exit 0 ;;
  *) echo "synthetic gitleaks: unknown command \${1:-}" >&2; exit 1 ;;
esac
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"

# ---- The workspace ---------------------------------------------------------------------------------------------------
STEPCMD="pwd -P >> '$WORK/ran.log'; echo '# pass 1'"
demo() {  # demo <dir>: the demo module applies there; its fast and full plans are one "unit tests" step
  mkdir -p "$1/.demo" || return 2
  : > "$1/.demo/detect"
  printf 'step\ttest\tunit tests\t.\t%s\n' "$STEPCMD" > "$1/.demo/plan-fast"
  cp "$1/.demo/plan-fast" "$1/.demo/plan-full"
}
seed() {  # seed <repo>: a repo on dev with src/app.js and the demo answers committed
  local r=$1
  mkdir -p "$r/src" || return 2
  git init -q -b dev "$r" || return 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  demo "$r" || return 2
  printf '.claude/worktrees/\n' >> "$r/.git/info/exclude"
  git -C "$r" add -A && git -C "$r" commit -qm base
}
WS="$WORK/ws"
mkdir -p "$WS/.wskit"; printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
demo "$WS" || exit 2
for p in pkga pkgb pkgc; do seed "$WS/src/$p" || exit 2; done
git -C "$WS/src/pkga" checkout -q -b feature/a || exit 2
printf 'export const app = 2;\n' > "$WS/src/pkga/src/app.js"
git -C "$WS/src/pkga" commit -qam change || exit 2
printf 'export const app = 3;\n' > "$WS/src/pkgc/src/app.js"
WS_STAMP="$WS/.agent/ws-stamp"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <args...>: the core's driver in <dir>; output in $out, exit in $rc; the probe logs start empty
  local d=$1 raw; shift
  rm -f "$WORK/ran.log" "$WORK/graph.log" "$WORK/sg.log" "$WORK/gl.log"
  raw=$(cd "$d" && KIT_ADAPTER="$A" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
kst() {  # kst <dir> <args...>: kit-status in <dir>; output in $out, exit in $rc
  local d=$1; shift
  out=$(cd "$d" && KIT_ADAPTER="$A" "$KST" "$@" 2>&1 </dev/null); rc=$?; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) kit-status %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
logged() {  # logged <file>: its lines, sorted, unique, $WORK/ dropped, tabs as " : ", joined by " | "
  [[ -f "$1" ]] || return 0
  sed "s|$WORK/||g; s|\t| : |g" "$1" | sort -u | paste -sd'|' - | sed 's/|/ | /g'
}
# h and hn grep the last run's output (LAST): eq and bad overwrite $out with what they show.
h() { out=$LAST; has "$@"; }
hn() { out=$LAST; hasnt "$@"; }
summaries() { local n; n=$(grep -cE '^VERIFY [a-z0-9]+: ' <<<"$LAST") || true; echo "${n:-0}"; }
fp_ws() { KIT_ADAPTER="$A" bash -c '. "$CORE/lib/adapter.sh" && . "$CORE/lib/common.sh" && kit_fingerprint "$1"' _ "$1"; }
fp_repo() { KIT_ADAPTER="$A" bash -c '. "$CORE/lib/adapter.sh" && . "$CORE/lib/common.sh" && kc_repo_fingerprint "$1"' _ "$1"; }
mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }
in_repos() {  # in_repos <relative path>: the repos under $WS/src where it exists
  local r found=""
  for r in "$WS"/src/*; do [[ -e "$r/$1" ]] && found+="${found:+ }${r#"$WS"/}"; done
  echo "$found"
}
stamp_is_ws() {  # stamp_is_ws <label>: the root stamp is there and holds kit_fingerprint <root>
  local want
  if [[ -f "$WS_STAMP" ]]; then ok; else out="(no $WS_STAMP)"; bad "$1: the stamp is at the workspace root"; return 0; fi
  want=$(fp_ws "$WS")
  eq "$1: the root stamp is kit_fingerprint <root>" "$(<"$WS_STAMP")" "$want"
}
ws_pass() {  # ws_pass <label> <mode>: passed with exactly one summary line
  code "$1: exits 0" 0
  h "$1: the summary is PASS" "^VERIFY $2: PASS"
  eq "$1: exactly one summary line" "$(summaries)" 1
}

# ---- fast at the workspace root: changed repos only --------------------------------------------------------------------
av "$WS" fast
ws_pass "ws fast" fast
eq "ws fast: the modules run once in each changed repo (pkga by a commit on its base, pkgc uncommitted), never at the root or in the unchanged pkgb" \
  "$(logged "$WORK/ran.log")" "ws/src/pkga | ws/src/pkgc"
h "ws fast: pkga's step label starts with its name" '▶ src/pkga[^A-Za-z0-9][^▶]*unit tests'
h "ws fast: pkgc's step label starts with its name" '▶ src/pkgc[^A-Za-z0-9][^▶]*unit tests'
hn "ws fast: no step for the unchanged pkgb" '▶ src/pkgb'
hn "ws fast: no unprefixed stack step" '▶ unit tests'
eq "ws fast: each repo's module gets that repo's changed paths, unprefixed, against the workspace's base (dev)" \
  "$(logged "$WORK/graph.log")" "ws/src/pkga : src/app.js | ws/src/pkgc : src/app.js"
hn "ws fast: every repo's base resolves, so no base-missing warning" "doesn't exist here"
hn "ws fast: no git or shell errors from treating the workspace root (not a repo) as one" 'fatal: not a git repository|: No such file or directory'
if compgen -G "$WS/.agent/logs/fast-*.log" >/dev/null; then ok; else out=$(ls -la "$WS/.agent/logs" 2>&1); bad "ws fast: the step logs are at the workspace root"; fi
eq "ws fast: no logs inside a repo" "$(in_repos .agent/logs)" ""
lt=""; [[ -f "$WS/.agent/last-tests" ]] && lt=$(<"$WS/.agent/last-tests")
if [[ "$lt" == "yes "*" fast" ]]; then ok; else out="last-tests: ${lt:-(none)}"; bad "ws fast: .agent/last-tests at the root says yes, fast"; fi
eq "ws fast: no .agent/last-tests inside a repo" "$(in_repos .agent/last-tests)" ""
stamp_is_ws "ws fast"
eq "ws fast: no stamp inside a repo" "$(in_repos .agent/ws-stamp)" ""
kst "$WS" --check
h "kit-status --check at the root reads the stamp as on this exact tree" 'last passing ws-verify: .* on this exact tree'

# From inside an unchanged repo, the root is still the workspace root.
av "$WS/src/pkgb" fast
ws_pass "ws fast from inside pkgb" fast
eq "ws fast from inside pkgb: the same changed repos run" "$(logged "$WORK/ran.log")" "ws/src/pkga | ws/src/pkgc"
stamp_is_ws "ws fast from inside pkgb"

# The stamp covers every repo: an edit in the unchanged one makes it stale, and the next fast checks that repo too.
printf 'export const app = 4;\n' > "$WS/src/pkgb/src/app.js"
kst "$WS" --check
h "kit-status --check: an edit in pkgb makes the root stamp stale" 'source has changed since'
av "$WS" fast
ws_pass "ws fast after an edit in pkgb" fast
eq "ws fast after an edit in pkgb: pkgb runs now too" "$(logged "$WORK/ran.log")" "ws/src/pkga | ws/src/pkgb | ws/src/pkgc"
h "ws fast after an edit in pkgb: pkgb's label starts with its name" '▶ src/pkgb[^A-Za-z0-9][^▶]*unit tests'
stamp_is_ws "ws fast after an edit in pkgb"
kst "$WS" --check
h "kit-status --check: the new stamp is on this exact tree" 'last passing ws-verify: .* on this exact tree'
git -C "$WS/src/pkgb" checkout -q -- src/app.js

# ---- fast --all: every repo -------------------------------------------------------------------------------------------
av "$WS" fast --all
ws_pass "ws fast --all" fast
eq "ws fast --all: the modules run once in every repo, never at the root" \
  "$(logged "$WORK/ran.log")" "ws/src/pkga | ws/src/pkgb | ws/src/pkgc"
for p in pkga pkgb pkgc; do h "ws fast --all: $p's label starts with its name" "▶ src/${p}[^A-Za-z0-9][^▶]*unit tests"; done
hn "ws fast --all: no unprefixed stack step" '▶ unit tests'
stamp_is_ws "ws fast --all"

# ---- full: the scanners per changed repo ------------------------------------------------------------------------------
av "$WS" full
ws_pass "ws full" full
eq "ws full: the modules run in the changed repos only" "$(logged "$WORK/ran.log")" "ws/src/pkga | ws/src/pkgc"
eq "ws full: semgrep scans each changed repo from inside it, never the root or pkgb" \
  "$(logged "$WORK/sg.log")" "ws/src/pkga | ws/src/pkgc"
gl=$(logged "$WORK/gl.log")
if [[ "$gl" == *"--log-opts=dev..HEAD"*"ws/src/pkga"* && "$gl" != *"|"* ]]; then ok
else out="gitleaks calls: ${gl:-(none)}"; bad "ws full: gitleaks runs once, over pkga's dev..HEAD (pkgc has no branch commits)"; fi
for p in pkga pkgc; do
  h "ws full: $p's secret scan is labelled with its name" "▶ src/${p}[^A-Za-z0-9][^▶]*secret scan, branch commits"
  h "ws full: $p's value scan is labelled with its name" "▶ src/${p}[^A-Za-z0-9][^▶]*risky values in added lines"
  h "ws full: $p's code scan is labelled with its name" "▶ src/${p}[^A-Za-z0-9][^▶]*semgrep, new findings"
done
hn "ws full: nothing runs for the unchanged pkgb" '▶ src/pkgb'
hn "ws full: no unprefixed scanner step" '▶ (secret scan|risky values|semgrep, new findings)'
stamp_is_ws "ws full"
kst "$WS" --check
h "kit-status --check after full: on this exact tree" 'last passing ws-verify: .* on this exact tree'

# ---- A linked worktree of one repo: verified alone, with its own stamp ------------------------------------------------
WT="$WS/src/pkga/.claude/worktrees/wt"
if git -C "$WS/src/pkga" worktree add -q -b feature/wt "$WT" feature/a; then ok; else out="git worktree add $WT"; bad "the worktree is made"; fi
printf 'export const wt = 1;\n' > "$WT/src/wt.js"
touch -d "@$OLD" "$WS_STAMP"
bytes=$(<"$WS_STAMP"); m0=$(mtime "$WS_STAMP")
av "$WT" fast
ws_pass "worktree fast" fast
eq "worktree fast: only the worktree is verified" "$(logged "$WORK/ran.log")" "ws/src/pkga/.claude/worktrees/wt"
h "worktree fast: its labels are a repo's, unprefixed" '▶ unit tests'
hn "worktree fast: no workspace repo's label" '▶ src/'
if [[ -f "$WT/.agent/ws-stamp" ]]; then ok; else out="(no $WT/.agent/ws-stamp)"; bad "worktree fast: the stamp is in the worktree"; fi
eq "worktree fast: its stamp holds the worktree's own fingerprint" "$(cat "$WT/.agent/ws-stamp" 2>/dev/null)" "$(fp_repo "$WT")"
eq "worktree fast: the workspace root's stamp keeps its bytes" "$(<"$WS_STAMP")" "$bytes"
eq "worktree fast: the workspace root's stamp keeps its mtime" "$(mtime "$WS_STAMP")" "$m0"
if [[ -f "$WT/.agent/last-tests" ]]; then ok; else out="(none)"; bad "worktree fast: .agent/last-tests is the worktree's"; fi
if compgen -G "$WT/.agent/logs/fast-*.log" >/dev/null; then ok; else out=$(ls -la "$WT/.agent" 2>&1); bad "worktree fast: the logs are the worktree's"; fi

cd "$WORK" || exit 2
finish
