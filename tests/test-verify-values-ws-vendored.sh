#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# core-0-6-1 T14 (R17, K-10; design §7): in a workspace, the value rules use the CURRENT repo's vendored list, with or
# without -v, and one repo's VENDORED_PATHS never exempts another repo's files. Today av_values_init builds AV_VENDORED
# once per run, from the first repo it meets; without -v the steps run in the driver's own shell, so every later repo
# gets the first repo's list (with -v each step is a subshell, which is why the bug hid).
#
# On scratch workspaces from the workspace mock (its demo stack, graph and formatter dropped; VALUE_RULES and
# AUDIT_VALUES=on added), each with two repos src/pkga and src/pkgb on base "dev" and a branch feature/a, and on one
# web-mock repo. semgrep and gitleaks are stubs that find nothing, so every finding here is a value rule's. The driver
# runs by path. Every value is synthetic.
#
# The cases (plan.md T14, tasks.md T13):
#   fail-open    VENDORED_PATHS=src/pkga/vendor in the workspace config, or VENDORED_PATHS=vendor in src/pkga's own
#                config; both repos add vendor/<x>.js with a hit. src/pkgb's hit is flagged (full FAILs naming
#                vendor/b.js; audit has its row) and src/pkga's isn't. Today, without -v, src/pkgb's is missed.
#   fail-closed  VENDORED_PATHS=vendor in src/pkgb's own config only; src/pkga changes a clean file, src/pkgb adds a hit
#                in vendor/b.js and one in src/real.js. Only src/real.js is flagged, in full and in audit. Today
#                src/pkgb's vendored file is flagged with src/pkga's (empty) list.
#   single repo  a web-mock repo with VENDORED_PATHS=vendor: vendor/v.js isn't flagged, src/real.js is (unchanged).
#   -v           every case above, the same with -v.
#   warnings     a bad VALUE_RULES entry is warned once per run, not once per repo (design §7: "warnings stay once per
#                run").
# SHOW=1 prints each run; KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS AV_WS_ROOT AV_CFG_ROOT ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS \
  VALUE_EXCLUDE AUDIT_VALUES AV_VALUES_READY AV_VALUES_ROOT AV_VENDORED MOCK_CONFIG_TRUST ENV BASH_ENV CDPATH
TAB=$'\t'
LBL='demo account id'

# ---- Stubs: semgrep and gitleaks find nothing; the mocks' REQUIRED_TOOLS exist -----------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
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
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in version|--version|-v) echo 8.20.0; exit 0 ;; esac
rp="" prev=""
for a in "$@"; do
  case "$prev" in --report-path|-r) rp=$a ;; esac
  case "$a" in --report-path=*) rp=${a#*=} ;; esac
  prev=$a
done
if [[ -n "$rp" && "$rp" != - ]]; then printf '[]\n' > "$rp"; fi
exit 0
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits ------------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [<adapter line>...]: the mock's kit without its stacks, graphs,
  # formatters, VALUE_EXCLUDE and AUDIT_VALUES, then the lines given; prints adapter.conf
  local d="$WORK/kits/$1/kit" m=$2 l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VALUE_EXCLUDE|AUDIT_VALUES)=' "$CORE/tests/mocks/$m/kit/adapter.conf" \
    > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
KWS=$(mkkit ws workspace "VALUE_RULES=$LBL|acct-[0-9]{6}" 'AUDIT_VALUES=on') || { echo "Bail out! no kit"; exit 2; }
KWEB=$(mkkit web web 'AUDIT_VALUES=on') || { echo "Bail out! no kit"; exit 2; }   # the web mock's VALUE_RULES stays
KWARN=$(mkkit warn workspace "VALUE_RULES=$LBL|acct-[0-9]{6}" 'VALUE_RULES=nobar-synthetic-entry' 'AUDIT_VALUES=on') \
  || { echo "Bail out! no kit"; exit 2; }

# ---- Workspaces and repos --------------------------------------------------------------------------------------------
put() {  # put <file> <line>...: writes the file, creating its directory
  local f=$1; shift
  mkdir -p "${f%/*}" || return 2
  printf '%s\n' "$@" > "$f"
}
# mkrepo <repo> <own config or -> <file=line>...: a repo on dev (src/app.js, and .wskit/kit.conf when given), then
# branch feature/a adding each file with its line
mkrepo() {
  local r=$1 own=$2 fl; shift 2
  mkdir -p "$r" || return 2
  git init -q -b dev "$r" || return 2
  printf '.agent/\n' >> "$r/.git/info/exclude"
  put "$r/src/app.js" 'export const app = 1;' || return 2
  if [[ "$own" != - ]]; then put "$r/.wskit/kit.conf" 'BASE_BRANCH=dev' "$own" || return 2; fi
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm base || return 2
  git -C "$r" checkout -q -b feature/a || return 2
  for fl in "$@"; do put "$r/${fl%%=*}" "${fl#*=}" || return 2; done
  git -C "$r" add -A || return 2
  git -C "$r" commit -qm "add the case's files" || return 2
}
# mkws <name> <workspace config line or ->: the workspace root (BASE_BRANCH=dev, and the line); prints its path
mkws() {
  local w="$WORK/$1"
  mkdir -p "$w/.wskit" || return 2
  if [[ "$2" != - ]]; then put "$w/.wskit/kit.conf" 'BASE_BRANCH=dev' "$2" || return 2
  else put "$w/.wskit/kit.conf" 'BASE_BRANCH=dev' || return 2; fi
  printf '%s\n' "$w"
}

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <adapter> <args...>: the driver in <dir>, .agent/ cleared first; colourless output in $out, exit in $rc
  local d=$1 a=$2 raw; shift 2
  rm -rf "$d/.agent"
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
TSV=""
tsv_of() { TSV=$(cat "$1/.agent/audit/findings.tsv" 2>/dev/null); }  # tsv_of <root>
row_in() {  # row_in <label> <file> <line>: the findings.tsv in $TSV has exactly that values row
  local want="values$TAB$LBL$TAB$2$TAB$3"
  if grep -qxF -- "$want" <<<"$TSV"; then ok; else out="findings.tsv:"$'\n'"$TSV"; bad "$1 (wanted the row: values, $LBL, $2, $3)"; fi
}
row_not() {  # row_not <label> <file>: no row in $TSV names <file> in its third column
  local n
  n=$(awk -F'\t' -v f="$2" '$3 == f' <<<"$TSV" | grep -c .)
  if [[ "$n" == 0 ]]; then ok; else out="findings.tsv:"$'\n'"$TSV"; bad "$1 (a row names $2)"; fi
}
flag_re() { FRE="(^|[[:space:]])${1//./\\.}:1: demo account id \\(value redacted\\)"; }  # flag_re <path>: sets FRE
flagged() {  # flagged <label> <path>: full's output names <path>:1 as a finding
  flag_re "$2"; has "$1" "$FRE"
}
not_flagged() {  # not_flagged <label> <path>
  flag_re "$2"; hasnt "$1" "$FRE"
}

# =======================================================================================================================
# fail-open: src/pkga's vendored list must not exempt src/pkgb's vendor/b.js
for how in wsconf own; do
  if [[ "$how" == wsconf ]]; then
    W=$(mkws open-ws 'VENDORED_PATHS=src/pkga/vendor') || exit 2
    what="VENDORED_PATHS=src/pkga/vendor in the workspace config" own=-
  else
    W=$(mkws open-own -) || exit 2
    what="VENDORED_PATHS=vendor in src/pkga's own config" own='VENDORED_PATHS=vendor'
  fi
  mkrepo "$W/src/pkga" "$own" 'vendor/a.js=const a = "acct-410001";' || exit 2
  mkrepo "$W/src/pkgb" - 'vendor/b.js=const b = "acct-420002";' || exit 2
  for v in "" -v; do
    L="fail-open ($what${v:+, $v})"
    av "$W" "$KWS" full ${v:+"$v"}
    code "$L: full exits 1 (src/pkgb's vendor/b.js is src/pkgb's, and src/pkgb vendors nothing)" 1
    has "$L: full fails at src/pkgb's value step" 'VERIFY full: FAIL .*src/pkgb: risky values in added lines'
    flagged "$L: full names vendor/b.js" vendor/b.js
    not_flagged "$L: full doesn't name src/pkga's vendored vendor/a.js" vendor/a.js
    av "$W" "$KWS" audit ${v:+"$v"}
    code "$L: audit exits 0" 0
    tsv_of "$W"
    row_in "$L: audit has src/pkgb's row" src/pkgb/vendor/b.js 1
    row_not "$L: audit has no row for src/pkga's vendored file" src/pkga/vendor/a.js
  done
done

# =======================================================================================================================
# fail-closed: src/pkgb's own vendored list must apply to src/pkgb, after src/pkga (which vendors nothing)
W=$(mkws closed -) || exit 2
mkrepo "$W/src/pkga" - 'src/clean.js=export const clean = 2;' || exit 2
mkrepo "$W/src/pkgb" 'VENDORED_PATHS=vendor' 'vendor/b.js=const b = "acct-430003";' 'src/real.js=const r = "acct-440004";' || exit 2
for v in "" -v; do
  L="fail-closed (VENDORED_PATHS=vendor in src/pkgb's own config${v:+, $v})"
  av "$W" "$KWS" full ${v:+"$v"}
  code "$L: full exits 1 (src/real.js)" 1
  flagged "$L: full names src/pkgb's src/real.js" src/real.js
  not_flagged "$L: full doesn't name src/pkgb's vendored vendor/b.js" vendor/b.js
  av "$W" "$KWS" audit ${v:+"$v"}
  code "$L: audit exits 0" 0
  tsv_of "$W"
  row_in "$L: audit has src/pkgb's src/real.js row" src/pkgb/src/real.js 1
  row_not "$L: audit has no row for src/pkgb's vendored file" src/pkgb/vendor/b.js
done

# =======================================================================================================================
# a single repo: unchanged
R="$WORK/single"
new_git "$R" dev || exit 2
put "$R/.kit/mock.conf" 'BASE_BRANCH=dev' 'VENDORED_PATHS=vendor' || exit 2
printf '.agent/\n' >> "$R/.git/info/exclude"
git -C "$R" add -A || exit 2
git -C "$R" commit -qm kit || exit 2
git -C "$R" checkout -q -b feature/a || exit 2
put "$R/vendor/v.js" 'const v = "acct-450005";' || exit 2
put "$R/src/real.js" 'const r = "acct-460006";' || exit 2
git -C "$R" add -A || exit 2
git -C "$R" commit -qm "add the case's files" || exit 2
for v in "" -v; do
  L="single repo (VENDORED_PATHS=vendor${v:+, $v})"
  av "$R" "$KWEB" full ${v:+"$v"}
  code "$L: full exits 1 (src/real.js)" 1
  flagged "$L: full names src/real.js" src/real.js
  not_flagged "$L: full doesn't name the vendored vendor/v.js" vendor/v.js
  av "$R" "$KWEB" audit ${v:+"$v"}
  code "$L: audit exits 0" 0
  tsv_of "$R"
  row_in "$L: audit has src/real.js's row" src/real.js 1
  row_not "$L: audit has no row for the vendored file" vendor/v.js
done

# =======================================================================================================================
# warnings stay once per run: a bad VALUE_RULES entry, two repos with changes, no -v
W=$(mkws warn -) || exit 2
mkrepo "$W/src/pkga" - 'src/one.js=export const one = 1;' || exit 2
mkrepo "$W/src/pkgb" - 'src/two.js=export const two = 2;' || exit 2
av "$W" "$KWARN" full
code "warnings: full exits 0 (nothing risky)" 0
n=$(grep -cF -- "VALUE_RULES: 'nobar-synthetic-entry' isn't" <<<"$out")
eq "warnings: the bad VALUE_RULES entry is warned once in the run, not once per repo" "$n" 1

finish
