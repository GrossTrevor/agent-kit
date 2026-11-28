#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# The audit value pass (core-verify-kit T12: R21, R22; design.md §5; plan.md "Settled": the audit pass). Driver runs
# call the core's driver by path ("$CORE/bin/agent-verify") in scratch git repos under $WORK, with case kits copied
# from a mock (its VERIFY_STACKS, VERIFY_GRAPHS, FORMATTERS, VALUE_EXCLUDE and AUDIT_VALUES lines dropped) and then
# given exactly the lines each case needs. The web mock's own value keys stay: CLIENT_EXPOSED_PREFIXES=MOCKPUB,
# VALUE_RULES=demo account id|acct-[0-9]{6}, VALUE_ALLOW=acct-000000. semgrep and gitleaks are stubs in $WORK/bin that
# find nothing, so every row here is a "values" row. Every repo, value and .env file is synthetic, made under $WORK at
# run time. Scratch repos' branch is "trunk", never main.
#
# The interface this pins:
#   - AUDIT_VALUES (adapter, default off): only the exact value "on" turns the pass on; anything else ("off", unset,
#     "On") is off, and audit's output and files are then what they were before the key existed (R22; the 0.3.2 pin
#     itself is the locked tests/test-verify-audit.sh, run unchanged).
#   - With "on", audit checks every tracked file (not untracked ones, and with no *.md exclusion) against VALUE_RULES
#     (after VALUE_ALLOW and FAKE_IDS) and IDENTIFIER_PATTERNS, and leaves out VENDORED_PATHS and VALUE_EXCLUDE paths
#     entirely (no row, not a row marked vendored). It writes one row a hit line to .agent/audit/findings.tsv:
#       values<TAB><label><TAB><file><TAB><line>
#     where <label> is what av_value_kind <path> <text> (lib/verify/scan.sh) prints: the first matching VALUE_RULES
#     label, else "matches IDENTIFIER_PATTERNS". Two rules matching one line give one row, the first label. The matched
#     text never reaches findings.tsv, report.md, .agent/logs/ or stdout.
#   - The rows go through report.md (NEW or accepted) and --accept like every other row; in a workspace, <file> is
#     <repo>/<path> (e.g. src/pkga/src/a.js), and VALUE_EXCLUDE globs are relative to each repo.
#   - The existing values rows (env-file-tracked, public-env-secret-name) are unchanged.
# Cases:
#   - a tracked hit gives its row, and no value is in findings.tsv, report.md, .agent/logs/ or stdout;
#   - VALUE_ALLOW, FAKE_IDS, VENDORED_PATHS and VALUE_EXCLUDE each give no row; an untracked file gives none; a *.md
#     file gives one; an IDENTIFIER_PATTERNS hit gives "matches IDENTIFIER_PATTERNS"; two rules on one line give one row;
#   - --accept, then a rerun: the rows are accepted;
#   - in a workspace, rows name <repo>/<path>;
#   - with off, unset and On, findings.tsv, report.md and the output are byte-identical, and there's no values row
#     beyond env-file-tracked and public-env-secret-name although a tracked line matches VALUE_RULES.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG RUFF_SECURITY_RULES \
  VALUE_EXCLUDE AUDIT_VALUES VERIFY_STAMP
TAB=$'\t'
KC='demo account id'
KD='matches IDENTIFIER_PATTERNS'
PATS="$WORK/pats"; : > "$PATS"   # every synthetic value this file writes; none may show anywhere
pat() { printf '%s\n' "$@" >> "$PATS"; }

# ---- Stubs: semgrep and gitleaks find nothing ------------------------------------------------------------------------
# semgrep answers --version, and writes an empty result to its -o/--output file (or stdout); gitleaks answers version,
# and "dir" writes [] to its --report-path.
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
case "${1:-}" in
  version|--version|-v) echo 8.19.0; exit 0 ;;
  git) exit 0 ;;
  dir) ;;
  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;
esac
rp="" prev=""
for a in "$@"; do
  case "$prev" in --report-path|-r) rp=$a ;; esac
  case "$a" in --report-path=*) rp=${a#*=} ;; esac
  prev=$a
done
if [[ -n "$rp" && "$rp" != - ]]; then printf '[]\n' > "$rp"; else printf '[]\n'; fi
exit 0
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits and repos --------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [<adapter line>...]: $WORK/kits/<name>/kit, the mock's kit without its
  # verify lists, VALUE_EXCLUDE and AUDIT_VALUES, plus the lines given; prints the adapter.conf path
  local k="$WORK/kits/$1" m=$2 d l; shift 2
  d="$k/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VALUE_EXCLUDE|AUDIT_VALUES)=' "$CORE/tests/mocks/$m/kit/adapter.conf" \
    > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
put() {  # put <repo> <path> <line>...: writes the file (creating its directory), one line an argument
  local r=$1 p=$2; shift 2
  mkdir -p "$(dirname "$r/$p")" || return 2
  printf '%s\n' "$@" > "$r/$p"
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <adapter.conf> <args...>: the core's driver in <dir>; colours stripped in $out, exit in $rc
  local d=$1 a=$2 raw; shift 2
  raw=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
leaks() {  # leaks <text> <file or dir...>: LK lists where any value in $PATS appears in <text> or the files
  local text=$1 hit; shift
  LK=""
  hit=$(grep -oF -f "$PATS" <<<"$text")
  [[ -z "$hit" ]] || LK+="output: $hit"$'\n'
  hit=$(grep -rlF -f "$PATS" "$@" 2>/dev/null)
  [[ -z "$hit" ]] || LK+="files: $hit"$'\n'
  return 0
}
row() {  # row <tsv> <label> <file> <line>: 0 when the tsv has exactly that values row
  local want="values$TAB$2$TAB$3$TAB$4" t
  t=$(cat "$1" 2>/dev/null)
  grep -qxF -- "$want" <<<"$t"
}
has_row() {  # has_row <name> <tsv> <label> <file> <line>
  local n=$1; shift
  if row "$@"; then ok; else out=$(cat "$1" 2>/dev/null); bad "$n"; fi
}
rows_for() {  # rows_for <tsv> <file>: the values rows naming <file>
  local t; t=$(cat "$1" 2>/dev/null)
  awk -F'\t' -v f="$2" '$1 == "values" && $3 == f' <<<"$t"
}
no_rows_for() {  # no_rows_for <name> <tsv> <file>
  local got; got=$(rows_for "$2" "$3")
  if [[ -z "$got" ]]; then ok; else out=$got; bad "$1"; fi
}
report_row() { local t; t=$(cat "$1" 2>/dev/null); grep -F "| $2 |" <<<"$t" | head -n1; }  # report_row <report> <file:line>
norm() {  # norm <text>: the output with step timings dropped
  sed -E 's/ [0-9]+s$//' <<<"$1"
}

# ---- Preconditions ---------------------------------------------------------------------------------------------------
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
got=$(grep -cE '[0-9]{12}' "${BASH_SOURCE[0]}"); eq "this file holds no twelve-digit run" "$got" 0
got=$(grep -cE '^(VALUE_RULES=demo account id\|acct-\[0-9\]\{6\}|CLIENT_EXPOSED_PREFIXES=MOCKPUB|VALUE_ALLOW=acct-000000)$' \
  "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock's value keys this file depends on" "$got" 3

# ---- The repo the single-repo cases share ----------------------------------------------------------------------------
# Every file is tracked (on trunk) but src/untracked.js. Expected rows, by line:
#   src/a.js:2      both VALUE_RULES entries match (acct-4.....): one row, the first label
#   src/a.js:3      VALUE_ALLOW: none        src/a.js:4  FAKE_IDS: none        src/a.js:5  the first rule
#   src/ids.js:1    IDENTIFIER_PATTERNS      src/ids.js:2  a VALUE_RULES id and an identifier: one row, the rule's label
#   docs/notes.md:1 a row (no *.md exclusion)
#   third_party/ (VENDORED_PATHS), mock-generated/ (VALUE_EXCLUDE), src/untracked.js: none
#   config/.env and src/public.ts: the existing env-file-tracked and public-env-secret-name rows
mkrepo() {  # mkrepo <dir>
  local d=$1
  new_git "$d" trunk || return 2
  put "$d" .kit/mock.conf 'BASE_BRANCH=trunk' 'VENDORED_PATHS=third_party' 'FAKE_IDS=acct-111111' \
    'IDENTIFIER_PATTERNS=synid-[a-z]{8}' || return 2
  put "$d" src/a.js '// synthetic account refs' 'export const a = "acct-482911";' 'export const allowed = "acct-000000";' \
    'export const fake = "acct-111111";' 'export const c = "acct-731025";' || return 2
  put "$d" src/ids.js 'const i = "synid-qwertyui";' 'const both = "acct-559102 synid-asdfghjk";' || return 2
  put "$d" docs/notes.md '# notes' 'see acct-818181 for the demo' || return 2
  put "$d" third_party/v.js 'export const w = "acct-300001";' 'const wi = "synid-poiuytre";' || return 2
  put "$d" mock-generated/g.js 'export const g = "acct-640013";' 'const gi = "synid-zxcvbnmq";' || return 2
  put "$d" config/.env 'DEMO_COLOR=envval-31d7-synthetic' || return 2
  put "$d" src/public.ts '// exposed' 'const k = process.env.MOCKPUB_API_SECRET;' || return 2
  commit_all "$d" 'audit fixture' || return 2
  put "$d" src/untracked.js 'const u = "acct-902211";' || return 2
}
pat acct-482911 acct-731025 synid-qwertyui acct-559102 synid-asdfghjk acct-818181 acct-300001 synid-poiuytre \
  acct-640013 synid-zxcvbnmq envval-31d7-synthetic acct-902211

# =================================================================================================================
# R21: AUDIT_VALUES=on
KON=$(mkkit k-on web 'AUDIT_VALUES=on' 'VALUE_RULES=second demo rule|acct-4[0-9]{5}' 'VALUE_EXCLUDE=mock-generated/*') || exit 2
R="$WORK/r-on"
mkrepo "$R" || exit 2
AF="$R/.agent/audit/findings.tsv" AR="$R/.agent/audit/report.md"
av "$R" "$KON" audit; A1=$out
code "R21: audit with AUDIT_VALUES=on: exit 0" 0
has "R21: audit: VERIFY audit: PASS" 'VERIFY audit: PASS'
has_row "R21: a tracked VALUE_RULES hit gives values<TAB><label><TAB><file><TAB><line>" "$AF" "$KC" src/a.js 5
has_row "R21: two rules on one line: the first label" "$AF" "$KC" src/a.js 2
got=$(rows_for "$AF" src/a.js | awk -F'\t' '$4 == 2' | wc -l); eq "R21: two rules on one line give one row" "$got" 1
has_row "R21: an IDENTIFIER_PATTERNS hit gives 'matches IDENTIFIER_PATTERNS'" "$AF" "$KD" src/ids.js 1
has_row "R21: a VALUE_RULES id and an identifier on one line: the rule's label" "$AF" "$KC" src/ids.js 2
got=$(rows_for "$AF" src/ids.js | awk -F'\t' '$4 == 2' | wc -l); eq "R21: a rule and an identifier on one line give one row" "$got" 1
got=$(rows_for "$AF" src/a.js | awk -F'\t' '$4 == 3'); out=$got; eq "R21: VALUE_ALLOW gives no row" "$got" ""
got=$(rows_for "$AF" src/a.js | awk -F'\t' '$4 == 4'); out=$got; eq "R21: FAKE_IDS gives no row" "$got" ""
no_rows_for "R21: VENDORED_PATHS gives no row (not even one marked vendored)" "$AF" third_party/v.js
no_rows_for "R21: VALUE_EXCLUDE gives no row" "$AF" mock-generated/g.js
no_rows_for "R21: an untracked file gives no row" "$AF" src/untracked.js
has_row "R21: a tracked *.md file is checked too" "$AF" "$KC" docs/notes.md 2
has_row "R21: the env-file-tracked row is unchanged" "$AF" env-file-tracked config/.env 1
has_row "R21: the public-env-secret-name row is unchanged" "$AF" public-env-secret-name src/public.ts 2
got=$(sort "$AF" 2>/dev/null)
want=$(sort <<EOF
values${TAB}env-file-tracked${TAB}config/.env${TAB}1
values${TAB}public-env-secret-name${TAB}src/public.ts${TAB}2
values${TAB}$KC${TAB}src/a.js${TAB}2
values${TAB}$KC${TAB}src/a.js${TAB}5
values${TAB}$KD${TAB}src/ids.js${TAB}1
values${TAB}$KC${TAB}src/ids.js${TAB}2
values${TAB}$KC${TAB}docs/notes.md${TAB}2
EOF
)
eq "R21: findings.tsv holds exactly these rows" "$got" "$want"
r=$(report_row "$AR" src/a.js:5); out=$r
has "R21: report.md has the row, NEW, with its tool and label" "^\\| NEW \\| values \\| $KC \\| src/a\\.js:5 \\|"
out=$A1; has "R21: the AUDIT: line counts the rows" 'AUDIT: 7 new, 0 accepted, 0 in vendored code'
leaks "$A1" "$AF" "$AR" "$R/.agent/logs"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R21: no value in findings.tsv, report.md, .agent/logs/ or stdout"; fi
leaks "" "$R/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R21: no value anywhere under .agent/"; fi

# --accept, then a rerun: the rows are accepted
av "$R" "$KON" audit --accept; A2=$out
code "R21: audit --accept: exit 0" 0
av "$R" "$KON" audit; A3=$out
code "R21: audit after --accept: exit 0" 0
has "R21: after --accept, every values row is accepted" 'AUDIT: 0 new, 7 accepted, 0 in vendored code'
r=$(report_row "$AR" src/a.js:5); out=$r
has "R21: report.md: the row is accepted" "^\\| accepted \\| values \\| $KC \\| src/a\\.js:5 \\|"
r=$(report_row "$AR" src/ids.js:1); out=$r
has "R21: report.md: the IDENTIFIER_PATTERNS row is accepted" "^\\| accepted \\| values \\| $KD \\| src/ids\\.js:1 \\|"
got=$(grep -c '| NEW |' "$AR" 2>/dev/null); eq "R21: after --accept, report.md has no NEW row" "${got:-0}" 0
leaks "$A2"$'\n'"$A3" "$R/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R21: --accept and the rerun show no value, and none is under .agent/ (accepted.tsv included)"; fi

# =================================================================================================================
# R21 in a workspace: rows name <repo>/<path>, and VALUE_EXCLUDE is relative to each repo
KW=$(mkkit k-ws workspace 'AUDIT_VALUES=on' 'VALUE_RULES=demo account id|acct-[0-9]{6}' 'VALUE_EXCLUDE=gen/*') || exit 2
WS="$WORK/ws"
put "$WS" .wskit/kit.conf 'BASE_BRANCH=dev' 'IDENTIFIER_PATTERNS=synid-[a-z]{8}' || exit 2
for p in pkga pkgb; do new_git "$WS/src/$p" dev || exit 2; done
put "$WS/src/pkga" src/a.js '// pkga' 'export const a = "acct-482911";' || exit 2
put "$WS/src/pkga" gen/g.js 'export const g = "acct-640013";' || exit 2
commit_all "$WS/src/pkga" 'pkga ids' || exit 2
put "$WS/src/pkgb" lib/b.js 'const i = "synid-qwertyui";' || exit 2
commit_all "$WS/src/pkgb" 'pkgb ids' || exit 2
WF="$WS/.agent/audit/findings.tsv"
av "$WS" "$KW" audit; AW=$out
code "R21 workspace: audit at the root: exit 0" 0
has_row "R21 workspace: pkga's row names src/pkga/<path>" "$WF" "$KC" src/pkga/src/a.js 2
has_row "R21 workspace: pkgb's IDENTIFIER_PATTERNS row names src/pkgb/<path>" "$WF" "$KD" src/pkgb/lib/b.js 1
no_rows_for "R21 workspace: gen/* exempts pkga's gen/ (globs are relative to each repo)" "$WF" src/pkga/gen/g.js
got=$(awk -F'\t' '$1 == "values"' "$WF" 2>/dev/null | wc -l); eq "R21 workspace: exactly those two rows" "$got" 2
leaks "$AW" "$WS/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R21 workspace: no value in the output or under .agent/"; fi

# =================================================================================================================
# R22: off, unset and On are byte-identical, with no values row beyond the existing two
KOFF=$(mkkit k-off web 'AUDIT_VALUES=off') || exit 2
KUNSET=$(mkkit k-unset web) || exit 2
KCAP=$(mkkit k-cap web 'AUDIT_VALUES=On') || exit 2
got=$(grep -c '^AUDIT_VALUES=' "$KUNSET"); eq "fixture: the unset kit has no AUDIT_VALUES line" "$got" 0
R="$WORK/r-off"
mkrepo "$R" || exit 2
AF="$R/.agent/audit/findings.tsv" AR="$R/.agent/audit/report.md"
n=0
for k in "$KOFF" "$KUNSET" "$KCAP"; do
  n=$((n + 1))
  av "$R" "$k" audit
  code "R22 run $n: audit exits 0" 0
  cp "$AF" "$WORK/findings-$n.tsv" 2>/dev/null; cp "$AR" "$WORK/report-$n.md" 2>/dev/null
  norm "$out" > "$WORK/stdout-$n.txt"
  leaks "$out" "$R/.agent"
  if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R22 run $n: no value in the output or under .agent/"; fi
done
for n in 2 3; do
  for f in findings-@.tsv report-@.md stdout-@.txt; do
    a=${f/@/1}; b=${f/@/$n}
    if [[ -f "$WORK/$a" ]] && cmp -s "$WORK/$a" "$WORK/$b"; then ok
    else out=$(diff "$WORK/$a" "$WORK/$b" 2>&1 | head -n 20); bad "R22: $b is byte-identical to $a (AUDIT_VALUES=off)"; fi
  done
done
got=$(git -C "$R" grep -h -c 'acct-482911' -- src/a.js); eq "R22 fixture: a tracked line matches VALUE_RULES" "$got" 1
got=$(awk -F'\t' '$1 == "values" { print $2 }' "$WORK/findings-1.tsv" 2>/dev/null | sort -u)
eq "R22: with off, the only values rows are env-file-tracked and public-env-secret-name" "$got" \
  $'env-file-tracked\npublic-env-secret-name'
got=$(awk -F'\t' '$1 == "values" { print $2 }' "$WORK/findings-3.tsv" 2>/dev/null | sort -u)
eq "R22: with On (not on), the only values rows are env-file-tracked and public-env-secret-name" "$got" \
  $'env-file-tracked\npublic-env-secret-name'

finish
