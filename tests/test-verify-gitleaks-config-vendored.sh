#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand
# shellcheck disable=SC2034  # rc is read by code() from lib.sh
# core-verify T26: the whole-repo VENDORED_PATHS warning must stay out of the generated gitleaks config. With
# VENDORED_PATHS=src (both workspace repos vendored whole), `agent-verify full` writes the gitleaks config and a stub
# gitleaks copies each --config it is given. The copy must hold no "WARN:" or "!" line, every line between `paths = [`
# and `]` must be a '''...''', entry, and the summary still warns once per repo. When a real gitleaks is on PATH (outside
# the stubs), it must also accept the config; otherwise that sub-check is skipped and the output says so.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
CAPTURE_DIR="$WORK/captured"; mkdir -p "$CAPTURE_DIR"; export CAPTURE_DIR
REAL_GL=$(PATH=${PATH//"$WORK/bin:"/} command -v gitleaks 2>/dev/null || true)
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD VENDORED_PATHS RISK_PATHS AV_WS_ROOT AV_CFG_ROOT

for t in claude node make; do  # the mock's REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
# A gitleaks double: a version new enough, no leaks, and a copy of every --config file it is given.
case "${1:-}" in version|--version) echo "8.20.0"; exit 0 ;; esac
prev=""
for a in "$@"; do
  if [[ "$prev" == --config ]]; then cp "$a" "$CAPTURE_DIR/cfg.$$.$RANDOM.toml"; fi
  prev=$a
done
exit 0
EOF
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# A semgrep double that finds nothing.
case "${1:-}" in --version) echo 1.99.0; exit 0 ;; scan) shift ;; *) exit 2 ;; esac
o=""
while (( $# )); do
  case $1 in -o|--output) o=${2:-}; shift ;; esac
  shift
done
if [[ -n "$o" ]]; then printf '{"results":[]}\n' > "$o"; fi
exit 0
EOF
chmod +x "$WORK/bin/gitleaks" "$WORK/bin/semgrep"

KIT="$WORK/kits/ws/kit"
mkdir -p "$KIT" || exit 2
cp -R "$CORE/tests/mocks/workspace/kit/." "$KIT/" || exit 2
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/workspace/kit/adapter.conf" > "$KIT/adapter.conf" || exit 2
printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' >> "$KIT/adapter.conf"
K="$KIT/adapter.conf"

WS="$WORK/ws"; mkdir -p "$WS/.wskit"
mkwsrepo() {  # mkwsrepo <name>: a repo on dev at $WS/src/<name>, then a branch feature/a adding lib/x.js
  local r="$WS/src/$1"
  mkdir -p "$r/src" "$r/lib" || return 2
  git init -q -b dev "$r" || return 2
  printf '.agent/\n.demo/\n.claude/worktrees/\n' >> "$r/.git/info/exclude"
  printf 'export const app = 1;\n' > "$r/src/app.js"
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm base || return 2
  git -C "$r" checkout -q -b feature/a || return 2
  printf 'export const x = 1;\n' > "$r/lib/x.js"
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm "add lib/x.js" || return 2
}
mkwsrepo pkga || exit 2
mkwsrepo pkgb || exit 2

printf 'BASE_BRANCH=dev\nVENDORED_PATHS=src\n' > "$WS/.wskit/kit.conf"
raw=$(cd "$WS" && KIT_ADAPTER="$K" "$AV" full 2>&1 </dev/null); rc=$?
out=$raw
if (( SHOW )); then printf '%s\n' "$out"; fi
code "full exits 0 with both repos vendored whole" 0
for r in src/pkga src/pkgb; do
  n=$(grep -cE -- "semgrep and gitleaks skip ${r}: VENDORED_PATHS covers it whole" <<<"$out")
  eq "the output still warns once for $r" "$n" 1
done

shopt -s nullglob
cfgs=("$CAPTURE_DIR"/*.toml)
if (( ${#cfgs[@]} >= 1 )); then ok; else out="no config captured"; bad "the stub gitleaks was given a --config"; fi
qq="'''"
for f in "${cfgs[@]}"; do
  out=$(cat "$f")
  hasnt "config has no WARN: line" '^WARN:'
  hasnt "config has no ! line" '^!'
  inpaths=0 badline=""
  while IFS= read -r line; do
    if [[ "$line" == 'paths = [' ]]; then inpaths=1; continue; fi
    if (( inpaths )) && [[ "$line" == ']' ]]; then inpaths=0; continue; fi
    if (( inpaths )) && ! [[ "$line" == "  $qq"*"$qq," ]]; then badline=$line; fi
  done < "$f"
  out="bad line in paths: $badline"
  eq "every line in paths is a triple-quoted entry" "$badline" ""
  if [[ -n "$REAL_GL" ]]; then
    d="$WORK/empty"; mkdir -p "$d"
    out=$("$REAL_GL" dir --no-banner --config "$f" "$d" 2>&1); rc=$?
    code "real gitleaks accepts the config" 0
  fi
done
if [[ -n "$REAL_GL" ]]; then echo "ran: real gitleaks sub-check ($REAL_GL)"
else echo "skipped: real gitleaks sub-check (no gitleaks outside the stubs on PATH)"; fi

finish
