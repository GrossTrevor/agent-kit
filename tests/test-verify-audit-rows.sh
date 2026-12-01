#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# core-0-6-1 T14 (R16, K-9 Q2; design §6): the audit's rows in .agent/audit/findings.tsv keep four tab-separated columns
# whatever the path, and its git grep ignores the user's grep settings.
#   Q2a  lib/verify/audit.sh writes the path of an env-file row (env-file-tracked) and of a value-rule row with `\`,
#        tab, newline and carriage return escaped, C-style: \\ \t \n \r. So a path holding any of them is still one row
#        of four columns: values<TAB><rule><TAB><escaped path><TAB><line>.
#   Q2b  the audit's two git greps (the client-exposed name and the value rules) run with grep.column and color.grep
#        off: with grep.column=true, color.grep=always (and color.ui=always) in the user's git config, the rows are the
#        same anchored rows as without them.
# On scratch repos from the web mock's kit (its stacks, graphs and formatters dropped, AUDIT_VALUES=on; its
# CLIENT_EXPOSED_PREFIXES=MOCKPUB and VALUE_RULES "demo account id" stay). semgrep and gitleaks are stubs that find
# nothing, so every row is a "values" row. The user's git config is a scratch file named by GIT_CONFIG_GLOBAL, under
# tests/lib.sh's HOME. The env files are named .env.ci (a real dotenv name, never a template); they're synthetic and
# empty of anything secret. The driver runs by path. SHOW=1 prints each run; KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS VALUE_EXCLUDE AUDIT_VALUES \
  GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT MOCK_CONFIG_TRUST ENV BASH_ENV CDPATH
TAB=$'\t' NL=$'\n' CR=$'\r' BS=$'\\'
KV='demo account id'
KE='env-file-tracked'
KP='public-env-secret-name'

# ---- Stubs: semgrep and gitleaks find nothing; the mock's REQUIRED_TOOLS exist -----------------------------------------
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

# ---- The kit, repos and helpers --------------------------------------------------------------------------------------
KD="$WORK/kits/web/kit"
mkdir -p "$KD" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "$KD/" || exit 2
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VALUE_EXCLUDE|AUDIT_VALUES)=' "$CORE/tests/mocks/web/kit/adapter.conf" \
  > "$KD/adapter.conf" || exit 2
printf 'AUDIT_VALUES=on\n' >> "$KD/adapter.conf"
K="$KD/adapter.conf"

put() {  # put <file> <line>...: writes the file, creating its directory (the path may hold any byte but NUL)
  local f=$1; shift
  mkdir -p "${f%/*}" || return 2
  printf '%s\n' "$@" > "$f"
}
mkrepo() {  # mkrepo <dir>: a web-mock repo on trunk with its config committed
  new_git "$1" trunk || return 2
  put "$1/.kit/mock.conf" 'BASE_BRANCH=trunk' || return 2
  printf '.agent/\n' >> "$1/.git/info/exclude"
  git -C "$1" add -A || return 2
  git -C "$1" commit -qm kit || return 2
}
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
audit() {  # audit <repo> [VAR=value...]: agent-verify audit there, .agent/ cleared first; output in $out, exit in $rc
  local d=$1 raw; shift
  rm -rf "$d/.agent"
  raw=$(cd "$d" && env KIT_ADAPTER="$K" "$@" "$AV" audit 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) %s agent-verify audit\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  TSVF="$d/.agent/audit/findings.tsv"
  return 0
}
show_tsv() { out="findings.tsv (od -c):"$'\n'"$(od -c "$TSVF" 2>&1 | head -n 40)"; }
four_cols() {  # four_cols <label>: findings.tsv exists, and every line of it has exactly four tab-separated fields
  local n
  if [[ ! -f "$TSVF" ]]; then out="no $TSVF"; bad "$1: findings.tsv exists"; return 0; fi
  n=$(awk -F'\t' 'NF != 4' "$TSVF" | grep -c .)
  if [[ "$n" == 0 ]]; then ok; else show_tsv; bad "$1: every row of findings.tsv has four columns ($n don't)"; fi
}
nrows() {  # nrows <label> <n>: findings.tsv has exactly <n> lines
  local n; n=$(wc -l < "$TSVF" 2>/dev/null) || n=missing
  if [[ "$n" == "$2" ]]; then ok; else show_tsv; bad "$1: findings.tsv has $2 rows (it has $n)"; fi
}
row() {  # row <label> <rule> <field 3, as written> <line>: findings.tsv has that row exactly once
  local want="values$TAB$2$TAB$3$TAB$4" n
  n=$(grep -cxF -- "$want" "$TSVF" 2>/dev/null)
  if [[ "$n" == 1 ]]; then ok; else show_tsv; bad "$1 (wanted the row once: values | $2 | $3 | $4; found it ${n:-0} times)"; fi
}

# =======================================================================================================================
# Q2a: a tab, a newline, a carriage return or a backslash in a path, in a value row and in an env-file row
R="$WORK/paths"
mkrepo "$R" || exit 2
declare -a PATHS=() ESCS=() RULES=()
add() {  # add <rule> <raw path> <escaped path>: write the file for the rule, and expect its row
  local f="$R/$2"
  if [[ "$1" == "$KV" ]]; then put "$f" 'export const id = "acct-510001";' || return 2
  else put "$f" 'DEMO_SETTING=synthetic-value' || return 2; fi
  PATHS+=("$2"); ESCS+=("$3"); RULES+=("$1")
}
add "$KV" "dir${TAB}one/acct.js"        'dir\tone/acct.js'          || exit 2
add "$KE" "cfg${TAB}two/.env.ci"        'cfg\ttwo/.env.ci'          || exit 2
add "$KV" "nl${NL}three/acct.js"        'nl\nthree/acct.js'         || exit 2
add "$KE" "nl${NL}four/.env.ci"         'nl\nfour/.env.ci'          || exit 2
add "$KV" "cr${CR}five/acct.js"         'cr\rfive/acct.js'          || exit 2
add "$KE" "cr${CR}six/.env.ci"          'cr\rsix/.env.ci'           || exit 2
add "$KV" "bs${BS}seven/acct.js"        'bs\\seven/acct.js'         || exit 2
add "$KE" "bs${BS}eight/.env.ci"        'bs\\eight/.env.ci'         || exit 2
add "$KV" "mix${TAB}${BS}n${NL}nine/acct.js" 'mix\t\\n\nnine/acct.js' || exit 2
git -C "$R" add -A || exit 2
git -C "$R" commit -qm "files with awkward names" || exit 2
tracked=$(git -C "$R" ls-files -z | tr '\0' '\n' | grep -c 'acct.js\|\.env\.ci')
eq "setup: git tracks the nine files" "$tracked" 9

audit "$R"
code "Q2a: audit exits 0" 0
four_cols "Q2a"
nrows "Q2a: one row per file, none split" 9
for i in "${!PATHS[@]}"; do
  printf -v shown '%q' "${PATHS[$i]}"
  row "Q2a: ${RULES[$i]} row for $shown, its path escaped" "${RULES[$i]}" "${ESCS[$i]}" 1
done
# A path with none of the four characters is written as it is.
R2="$WORK/plain"
mkrepo "$R2" || exit 2
put "$R2/src/acct.js" 'export const id = "acct-510002";' || exit 2
put "$R2/conf/.env.ci" 'DEMO_SETTING=synthetic-value' || exit 2
git -C "$R2" add -A || exit 2
git -C "$R2" commit -qm "plain names" || exit 2
audit "$R2"
code "Q2a control: audit exits 0" 0
four_cols "Q2a control"
row "Q2a control: a plain path's value row is unchanged" "$KV" src/acct.js 1
row "Q2a control: a plain path's env-file row is unchanged" "$KE" conf/.env.ci 1

# =======================================================================================================================
# Q2b: the user's grep.column and color.grep (and color.ui) don't reach the audit's rows
R3="$WORK/greps"
mkrepo "$R3" || exit 2
put "$R3/src/pub.js" '// synthetic' 'const s = process.env.MOCKPUB_DB_SECRET;' || exit 2
put "$R3/src/acct.js" '// synthetic' '// still synthetic' 'export const id = "acct-520003";' || exit 2
git -C "$R3" add -A || exit 2
git -C "$R3" commit -qm "a name and a value" || exit 2
G="$WORK/gitconfig"
for cfg in none column color both; do
  case "$cfg" in
    none)   : > "$G" ;;
    column) printf '[grep]\n\tcolumn = true\n' > "$G" ;;
    color)  printf '[color]\n\tgrep = always\n' > "$G" ;;
    both)   printf '[grep]\n\tcolumn = true\n\tlineNumber = true\n[color]\n\tgrep = always\n\tui = always\n' > "$G" ;;
  esac
  L="Q2b (user git config: $cfg)"
  audit "$R3" GIT_CONFIG_GLOBAL="$G"
  code "$L: audit exits 0" 0
  four_cols "$L"
  row "$L: the client-exposed name's row is anchored" "$KP" src/pub.js 2
  row "$L: the value rule's row is anchored" "$KV" src/acct.js 3
  nrows "$L: two rows" 2
  if grep -q $'\033' "$TSVF" 2>/dev/null; then show_tsv; bad "$L: no colour code in findings.tsv"; else ok; fi
done

finish
