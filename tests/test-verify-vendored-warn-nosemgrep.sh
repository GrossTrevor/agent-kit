#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand
# core-verify T26, S2g review fix: with semgrep in SKIP or broken, gitleaks still skips a whole-vendored repo, so full and
# audit still give ONE summary warning per such repo ("semgrep and gitleaks skip <repo>: VENDORED_PATHS covers it whole"),
# and the result is the one without the warning. Same scaffold as test-verify-vendored-warn.sh: the workspace mock's kit,
# stub semgrep and gitleaks in $WORK/bin, the core's driver called by path.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD VENDORED_PATHS RISK_PATHS AV_WS_ROOT AV_CFG_ROOT

for t in claude node make; do  # the mock's REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
# A gitleaks double: a version new enough, and no leaks in anything it is asked to scan.
case "${1:-}" in version|--version) echo "8.20.0"; exit 0 ;; esac
exit 0
EOF
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# A semgrep double. `scan`: with --json -o <file> it writes one result per file holding SG_FLAG_ME; else it prints
# "<file>: semgrep-stub finding" for each (exit 1 if any). Files are those given after --, or git's tracked and
# untracked files minus the --exclude values (a bare name matches any path component, a name with / a path prefix).
case "${1:-}" in --version) echo 1.99.0; exit 0 ;; scan) shift ;; *) exit 2 ;; esac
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
hit=0 res=""
for f in "${files[@]+"${files[@]}"}"; do
  f=${f#./}; [[ -f "$f" ]] || continue
  if grep -q SG_FLAG_ME "$f"; then
    hit=1
    if [[ -n "$o" ]]; then res+="${res:+,}{\"check_id\":\"stub.flag-me\",\"path\":\"$f\",\"start\":{\"line\":1}}"
    else echo "$f: semgrep-stub finding"; fi
  fi
done
if [[ -n "$o" ]]; then printf '{"results":[%s]}\n' "$res" > "$o"; exit 0; fi
exit "$hit"
EOF
chmod +x "$WORK/bin/gitleaks" "$WORK/bin/semgrep"

# ---- The kit, the workspace, runs ------------------------------------------------------------------------------------
KIT="$WORK/kits/ws/kit"
mkdir -p "$KIT" || exit 2
cp -R "$CORE/tests/mocks/workspace/kit/." "$KIT/" || exit 2
# The workspace mock's kit without its demo stack and graph: semgrep runs on its own, with no module fallback.
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$KIT/adapter.conf" || exit 2
printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' >> "$KIT/adapter.conf"
K="$KIT/adapter.conf"

WS="$WORK/ws"; mkdir -p "$WS/.wskit"
mkwsrepo() {  # mkwsrepo <name>: a repo on dev at $WS/src/<name>, then a branch feature/a adding lib/x.js (flagged)
  local r="$WS/src/$1"
  mkdir -p "$r/src" "$r/lib" || return 2
  git init -q -b dev "$r" || return 2
  printf '.agent/\n.demo/\n.claude/worktrees/\n' >> "$r/.git/info/exclude"
  printf 'export const app = 1;\n' > "$r/src/app.js"
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm base || return 2
  git -C "$r" checkout -q -b feature/a || return 2
  printf 'export const x = 1; // SG_FLAG_ME\n' > "$r/lib/x.js"
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm "add lib/x.js" || return 2
}
mkwsrepo pkga || exit 2
mkwsrepo pkgb || exit 2

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
conf() {  # conf <VENDORED_PATHS line>: the workspace config, and no state left from an earlier run
  printf 'BASE_BRANCH=dev\n%s\n' "$1" > "$WS/.wskit/kit.conf"
  rm -rf "$WS/.agent" "$WS/src/pkga/.agent" "$WS/src/pkgb/.agent"
}
av() {  # av <args...>: the driver at the workspace root; output in $out (no colours), exit in $rc, summary in $SUM
  local raw
  raw=$(cd "$WS" && KIT_ADAPTER="$K" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  # The summary: from the "warnings:" line the runner prints before the final line, to the end.
  SUM=$(awk '/^warnings:$/ { s = 1 } s' <<<"$out")
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$WS" "$*" "$rc" "$out"; fi
  return 0
}
rcis() { if [[ "$rc" == "$2" ]]; then ok; else bad "$1 (exit $rc, wanted $2)"; fi; }
WARN_RE='semgrep and gitleaks skip %s: VENDORED_PATHS covers it whole'
nwarn() {  # nwarn <repo label>: how many summary lines carry the warning for that repo
  local re
  # shellcheck disable=SC2059  # WARN_RE is the format
  re=$(printf "^ *! $WARN_RE\$" "${1//./\\.}")
  grep -cE -- "$re" <<<"$SUM"
}
anywarn() { grep -cE -- 'VENDORED_PATHS covers it whole' <<<"$out"; }
warns() {  # warns <name> <repo> <count>: the summary names <repo> <count> times
  local n; n=$(nwarn "$2")
  if [[ "$n" == "$3" ]]; then ok; else bad "$1 (the summary has $n warning(s) for $2, wanted $3)"; fi
}
nowarn() {  # nowarn <name>: no "covers it whole" warning anywhere in the output
  local n; n=$(anywarn)
  if [[ "$n" == 0 ]]; then ok; else bad "$1 (found $n 'covers it whole' line(s))"; fi
}


# 1: semgrep in SKIP, both repos whole
conf $'VENDORED_PATHS=src\nSKIP=semgrep'
av full
rcis "1: SKIP=semgrep: full exits 0" 0
has "1: SKIP=semgrep: full ends in PASS" '^VERIFY full: PASS'
warns "1: SKIP=semgrep: full warns once for src/pkga" src/pkga 1
warns "1: SKIP=semgrep: full warns once for src/pkgb" src/pkgb 1
conf $'VENDORED_PATHS=src\nSKIP=semgrep'
av audit
rcis "1: SKIP=semgrep: audit exits 0" 0
has "1: SKIP=semgrep: audit finds nothing" '^AUDIT: 0 new, 0 accepted'
warns "1: SKIP=semgrep: audit warns once for src/pkga" src/pkga 1
warns "1: SKIP=semgrep: audit warns once for src/pkgb" src/pkgb 1
# 2: SKIP=semgrep, one repo whole
conf $'VENDORED_PATHS=src/pkga\nSKIP=semgrep'
av audit
rcis "2: SKIP=semgrep, one repo whole: audit exits 0" 0
warns "2: SKIP=semgrep, one repo whole: warns for src/pkga" src/pkga 1
warns "2: SKIP=semgrep, one repo whole: no warning for src/pkgb" src/pkgb 0
# 3: semgrep installed but broken, no module fallback
mv "$WORK/bin/semgrep" "$WORK/bin/semgrep.ok"
printf '#!/usr/bin/env bash\necho "semgrep: broken (stub)" >&2; exit 2\n' > "$WORK/bin/semgrep"; chmod +x "$WORK/bin/semgrep"
conf 'VENDORED_PATHS=src'
av audit
rcis "3: semgrep broken: audit exits 0" 0
has "3: semgrep broken: audit finds nothing" '^AUDIT: 0 new, 0 accepted'
warns "3: semgrep broken: audit warns once for src/pkga" src/pkga 1
warns "3: semgrep broken: audit warns once for src/pkgb" src/pkgb 1
mv "$WORK/bin/semgrep.ok" "$WORK/bin/semgrep"

finish
