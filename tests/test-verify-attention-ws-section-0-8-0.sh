#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the scratch module's body is literal text: nothing may expand when it is written
# core-0-8-0-verify review r1, finding 5 (R7, R9): in a workspace, a repo with no changed files and no attention lines
# still shows the section a module wrote to $AV_SECTION (the single-repo path always did; diff_ws_one used to return
# before rendering). Run through "$CORE/bin/agent-verify diff" on a scratch copy of the workspace mock's kit, with a
# scratch module (never a mock edit) that writes $AV_SECTION in a repo whose branch has no commit of its own and whose
# tree is clean. Controls: a clean repo whose module writes nothing has no section in the report; a repo with a change
# and a section still shows both; the single-repo run shows the section too. Nothing reaches the network (semgrep,
# gitleaks and bwrap are stubs first on PATH); every repo and value is synthetic.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE AV_SECTION KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS \
  DIFF_CMD ENV_FALLBACK_FROM AV_ATTENTION_HOOKS SCAN_EXCLUDES_UNTRACKED SCAN_RULE_PACKS AGENT_SKIP_VERIFY_GATE RISK_REPORT_FILE
ESC=$'\033'
SECT_LINE='synthetic section line: 4 stale entries in pkg-q'

for t in semgrep gitleaks bwrap; do  # a stub first on PATH keeps any real one from running
  printf '#!/usr/bin/env bash\ncase "${1:-}" in --version|version) echo 1.99.0 ;; esac\nexit 0\n' > "$WORK/bin/$t"
  chmod +x "$WORK/bin/$t"
done
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# The scratch module: applies where .sect/detect exists; `attention` copies .sect/section to $AV_SECTION and exits 0 when
# there is one, else 3; every other verb exits 3.
cat > "$WORK/sect.sh" <<'EOF'
#!/usr/bin/env bash
d="${AV_ROOT:-.}/.sect"
case ${1:-} in
  detect) [[ -f "$d/detect" ]] && exit 0; exit 1 ;;
  attention)
    if [[ -f "$d/section" && -n "${AV_SECTION:-}" ]]; then cat "$d/section" > "$AV_SECTION" || exit 9; exit 0; fi
    exit 3 ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$WORK/sect.sh"

mkkit() {  # mkkit <mock: web|workspace> <name>: prints the scratch adapter.conf, the mock's kit with only sect.sh applied
  local k="$WORK/kits/$2" m=$1
  mkdir -p "$k/kit" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$k/kit/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|SCAN_EXCLUDES_UNTRACKED)=' "$CORE/tests/mocks/$m/kit/adapter.conf" \
    > "$k/kit/adapter.conf" || return 2
  cp -p "$WORK/sect.sh" "$k/kit/sect.sh" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/sect.sh' >> "$k/kit/adapter.conf"
  [[ "$m" != workspace ]] || printf '%s\n' 'VERIFY_STAMP=.agent/ws-stamp' >> "$k/kit/adapter.conf"
  printf '%s\n' "$k/kit/adapter.conf"
}
KWS=$(mkkit workspace ws) || exit 2
KWEB=$(mkkit web web) || exit 2

decolor() {
  local s=$1 re=$ESC'\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <adapter.conf> <args...>: the core's driver in <dir>; $out decoloured, $rc
  local d=$1 a=$2 raw; shift 2
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
section_on() {  # section_on <repo>: the module applies there and writes SECT_LINE as its section
  mkdir -p "$1/.sect" || return 2
  : > "$1/.sect/detect"; printf '%s\n' "$SECT_LINE" > "$1/.sect/section"
  printf '.sect/\n' >> "$1/.git/info/exclude"
}
detect_only() {  # detect_only <repo>: the module applies there and writes nothing (exit 3)
  mkdir -p "$1/.sect" || return 2
  : > "$1/.sect/detect"
  printf '.sect/\n' >> "$1/.git/info/exclude"
}
in_report() {  # in_report <name> <file> <ERE>
  local rpt=""; [[ -f "$2" ]] && rpt=$(cat "$2")
  if grep -qE -- "$3" <<<"$rpt"; then ok; else out="wanted /$3/ in $2:"$'\n'"$rpt"; bad "$1"; fi
}
not_in_report() {  # not_in_report <name> <file> <ERE>
  local rpt=""; [[ -f "$2" ]] && rpt=$(cat "$2")
  if grep -qE -- "$3" <<<"$rpt"; then out="unwanted /$3/ in $2:"$'\n'"$rpt"; bad "$1"; else ok; fi
}

# ---- A workspace: pka clean with a section, pkb clean with none, pkc with a change and a section ---------------------
WS="$WORK/ws"
mkdir -p "$WS/.wskit" && printf 'BASE_BRANCH=main\n' > "$WS/.wskit/kit.conf" || exit 2
for p in pka pkb pkc; do new_git "$WS/src/$p" main || exit 2; done
git -C "$WS/src/pka" checkout -q -b feature && git -C "$WS/src/pkb" checkout -q -b feature || exit 2   # no commit of their own
git -C "$WS/src/pkc" checkout -q -b feature || exit 2
printf 'synthetic change\n' > "$WS/src/pkc/a.txt" || exit 2
git -C "$WS/src/pkc" add a.txt && git -C "$WS/src/pkc" commit -qm change || exit 2
section_on "$WS/src/pka" || exit 2
detect_only "$WS/src/pkb" || exit 2
section_on "$WS/src/pkc" || exit 2
RPT="$WS/.agent/change-report.md"

av "$WS" "$KWS" diff
code "ws diff exits 0" 0
in_report "ws diff: the clean repo's section heading is in the report (### or ####, 'sect')" "$RPT" '^#{3,4} sect$'
n=$(grep -cF -- "$SECT_LINE" "$RPT" 2>/dev/null); n=${n:-0}
eq "ws diff: the section's line is shown for pka and for pkc (twice)" "$n" 2
in_report "ws diff: pka (clean, with a section) has its repo heading" "$RPT" '^## src/pka \(feature\)$'
in_report "ws diff: pkc (changed, with a section) has its repo heading" "$RPT" '^## src/pkc \(feature\)$'
not_in_report "ws diff: pkb (clean, no section) has no repo heading" "$RPT" '^## src/pkb '
# pka's heading is followed by its section, before pkc's heading
a=$(grep -nE '^## src/pka ' "$RPT" | cut -d: -f1 | head -n1); c=$(grep -nE '^## src/pkc ' "$RPT" | cut -d: -f1 | head -n1)
s=$(grep -nF -- "$SECT_LINE" "$RPT" | cut -d: -f1 | head -n1)
if [[ -n "$a" && -n "$s" && -n "$c" ]] && (( a < s && s < c )); then ok; else out="lines: pka=$a first section line=$s pkc=$c"; bad "ws diff: pka's section sits between pka's and pkc's headings"; fi

# ---- The single-repo path shows a clean repo's section too (the behaviour the workspace now matches) ----------------
R="$WORK/one"
new_git "$R" main || exit 2
mkdir -p "$R/.k""it" && : > "$R/.k""it/mock.conf" || exit 2
git -C "$R" add -A && git -C "$R" commit -qm config || exit 2
git -C "$R" checkout -q -b feature || exit 2
section_on "$R" || exit 2
av "$R" "$KWEB" diff
code "single repo diff exits 0" 0
in_report "single repo: the clean repo's section line is shown" "$R/.agent/change-report.md" "^$SECT_LINE\$"

finish
