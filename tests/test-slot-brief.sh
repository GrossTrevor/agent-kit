#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# capability-slots T7 (R28, R29, R30's brief side, R31): the onboarding brief, `kit-info slots brief e2e` (design §6.3),
# run by path ($CORE/bin/kit-info) in synthetic repos under $WORK. The fixtures come from tests/slot-fixtures.sh (T6's,
# sourced read only); the workspace and kit-default cases are built here.
#
# The contract this pins, for every fixture (each also holds sf_env's env files, which must change nothing):
#   - the command exits 0 and prints the brief on stdout;
#   - the brief passes `kit-status decision add repo --file <brief> --by test` ($CORE/bin/kit-status) in its own fresh
#     scratch kit root (a git repo with the web mock's marker), which answers `D-<n> added to ...`;
#   - it is at most 260 words (wc -w);
#   - its Context (from **Context:** to **Options:**) names each of the fixture's signal files (SF_SIGNALS), and for
#     a manifest signal, the signal itself on the same line as its file (react-dom, express, fastapi, bin; design §6.1);
#   - its options are the lines `<letter>. <name> ...` (the parenthesised defer line isn't one), lettered A, B, C... in
#     order: the recommendation, at most one alternative framework, then `custom` and `none` (each once; the one that is
#     the recommendation isn't repeated). For the HTTP API fixture the alternative is playwright (design §6.3);
#   - option A is the framework `kit-info slots suggest e2e` prints there, the **Recommendation:** is A, and every
#     `Confidence:` in it is suggest's confidence;
#   - no placeholder survives: none from dec_lint's reject list, and none of design §6.3's own (<surface>, <file>,
#     <committed config file>, <A>, <high|medium|low>, ...); and no option is left as "— ...";
#   - it names the committed config file (the adapter's first REPO_CONFIG) and `E2E_FRAMEWORK=`;
#   - SF_MARKER never appears, on stdout or stderr;
#   - in one repo it doesn't say "one choice for every repo here".
# Also: in the workspace mock (sf_workspace), from the root and from a repo, the brief says "one choice for every repo
# here" (R31) and names each repo's signal; with E2E_FRAMEWORK=playwright appended to a $WORK copy of the web mock's
# adapter, a CLI fixture's brief says the kit's default (playwright) "differs from what was detected", while the same
# fixture without a kit default, and a web UI fixture whose suggestion agrees with the default, don't say it.
# Kits are $WORK copies of the mocks' kit/ without their E2E lines (sf_kit). Needs no git history. Synthetic data only.
# SHOW=1 prints each brief.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=slot-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/slot-fixtures.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK"
cd "$WORK" || exit 2

KI="$CORE/bin/kit-info"
KST="$CORE/bin/kit-status"
sf_kit "$WORK/kweb" web || exit 2
A_WEB="$WORK/kweb/kit/adapter.conf"
sf_kit "$WORK/kws" workspace || exit 2
A_WS="$WORK/kws/kit/adapter.conf"
sf_kit "$WORK/kpw" web 'E2E_FRAMEWORK=playwright' || exit 2
A_PW="$WORK/kpw/kit/adapter.conf"
FX="$WORK/fx" BR="$WORK/briefs" LOGS="$WORK/logs"
mkdir -p "$FX" "$BR" "$LOGS" || exit 2

# The signal each manifest fixture's Context names on its file's line (design §6.1), as <file>:<signal> pairs. A
# fixture whose signal is the file itself (pubspec.yaml, a library's manifest, existing tests) needs only SF_SIGNALS.
declare -A SIGTOK=(
  [web-ui]="package.json:react-dom"
  [http-api]="pyproject.toml:fastapi"
  [web-api]="package.json:express package.json:react-dom"
  [cli]="Cargo.toml:bin"
  [web-cli]="package.json:react-dom package.json:bin"
)
DEC_PH='<(option|reason|the decision|the fact|task ids)[^>]*>'
TPL_PH='<(surface|signal|file|framework|globs|none|name|committed config file|recommended|alternative|SURFACES|TOOL|TESTS|A|B|the deciding signal|high|medium|low|a surface|config|In a workspace)([][ ,|.:;()-][^>]*)?>'

eqk() {  # eqk <label> <got> <wanted>: eq, keeping out (the brief) for the checks after it
  local o=$out; eq "$@"; out=$o
}
sug() {  # sug <dir> <adapter>: suggest's framework and confidence there, in SFW and SCONF
  local line
  line=$(cd "$1" && KIT_ADAPTER="$2" "$KI" slots suggest e2e 2>/dev/null)
  read -r SFW SCONF _ <<<"$line"
  SFW=${SFW:-?} SCONF=${SCONF:-?}
}
brief() {  # brief <label> <dir> <adapter>: the brief in $BR/<label>.md and out, stderr in err, the status in rc
  out=$(cd "$2" && KIT_ADAPTER="$3" "$KI" slots brief e2e 2>"$WORK/stderr"); rc=$?
  err=$(<"$WORK/stderr")
  printf '%s\n' "$out" > "$BR/$1.md"
  if (( SHOW )); then printf '\n$ (%s) kit-info slots brief e2e\n%s\n%s\n' "$2" "$out" "$err"; fi
  return 0
}
ctx_line() {  # ctx_line <label> <file> <token>: one Context line names both
  local ctx l
  ctx=$(sed -n '/^\*\*Context:\*\*/,/^\*\*Options:\*\*/p' <<<"$out")
  l=$(grep -F -- "$2" <<<"$ctx")
  if [[ -n "$l" ]] && grep -qF -- "$3" <<<"$l"; then ok; else bad "$1: the Context names $3 on the line with $2"; fi
}
filed() {  # filed <label>: kit-status decision add takes $BR/<label>.md in a fresh scratch kit root and gives it a D-id
  local r="$LOGS/$1" o=$out
  new_git "$r" >/dev/null 2>&1 || exit 2
  mkdir -p "$r/.kit" || exit 2
  : > "$r/.kit/mock.conf"
  out=$(cd "$r" && KIT_ADAPTER="$A_WEB" "$KST" decision add repo --file "$BR/$1.md" --by test 2>&1); rc=$?
  code "$1: kit-status decision add accepts the brief" 0
  has "$1: it gets a D-id" '^D-[0-9]+ added to docs/specs/decisions\.md'
  if [[ -f "$r/docs/specs/decisions.md" ]]; then out=$(<"$r/docs/specs/decisions.md"); else out=""; fi
  has "$1: the repo log holds it as an open entry" '^\*\*Status:\*\* open'
  out=$o
}
options() {  # options <label>: the option lines' letters and names, in order, against the recommendation
  local l letters="" names="" want_tail="" x i=0 abc=ABCDEFGHIJ rest
  while IFS= read -r l; do
    [[ "$l" =~ ^[[:space:]]*([A-Z])\.[[:space:]]+([^[:space:]]+) ]] || continue
    x=${BASH_REMATCH[2]//[\`*,:;.]/}
    letters+=${BASH_REMATCH[1]}; names+="${names:+ }$x"
  done <<<"$out"
  for x in custom none; do [[ "$x" == "$SFW" ]] || want_tail+="${want_tail:+ }$x"; done
  eqk "$1: options are lettered A, B, C... in order" "$letters" "${abc:0:${#letters}}"
  read -r x rest <<<"$names"
  eqk "$1: option A is suggest's framework" "${x:-}" "$SFW"
  if [[ "$rest" == "$want_tail" ]]; then ok
  elif [[ "$rest" =~ ^([^[:space:]]+)\ (.*)$ && "${BASH_REMATCH[2]}" == "$want_tail" \
          && " $SFW custom none " != *" ${BASH_REMATCH[1]} "* ]]; then ok
  else
    i=$out; out="options: $names"; bad "$1: options are the recommendation, at most one alternative, then: $want_tail"; out=$i
  fi
  OPT_NAMES=$names
}
common() {  # common <label> <dir> <adapter> <config file>: the checks every brief gets
  local label=$1 d=$2 a=$3 cfg=$4 n o conf
  sug "$d" "$a"
  brief "$label" "$d" "$a"
  code "$label: kit-info slots brief e2e exits 0" 0
  filed "$label"
  n=$(wc -w < "$BR/$label.md")
  if [[ -n "$out" ]] && (( n <= 260 )); then ok; else bad "$label: at most 260 words (it has $n)"; fi
  hasnt "$label: none of dec_lint's placeholders survives" "$DEC_PH"
  hasnt "$label: none of design §6.3's placeholders survives" "$TPL_PH"
  hasnt "$label: no option is left as '— ...'" '— \.\.\.[[:space:]]*$'
  hasnt "$label: the marker never appears on stdout" "$SF_MARKER"
  o=$out; out=$err; hasnt "$label: the marker never appears on stderr" "$SF_MARKER"; out=$o
  options "$label"
  has "$label: the recommendation is option A" '^\*\*Recommendation:\*\*[[:space:]]*A([^[:alnum:]]|$)'
  conf=$(grep -oE 'Confidence:[[:space:]]*(high|medium|low)' <<<"$out" | sed -E 's/^Confidence:[[:space:]]*//' | sort -u)
  eqk "$label: its confidence is suggest's" "$conf" "$SCONF"
  if grep -qF -- "$cfg" <<<"$out"; then ok; else bad "$label: names the committed config file $cfg"; fi
  has "$label: says the choice goes in E2E_FRAMEWORK=" 'E2E_FRAMEWORK='
}

# ---- Every fixture (R28, R29) ------------------------------------------------------------------------------------
for f in "${SF_FIXTURES[@]}"; do
  sf_repo "$f" "$FX/$f" || exit 2
  sf_env "$FX/$f" || exit 2
  common "$f" "$FX/$f" "$A_WEB" .kit/mock.conf
  eqk "$f: suggest still recommends what T6 pinned" "$SFW $SCONF" "${SF_EXPECT_FW[$f]} ${SF_EXPECT_CONF[$f]}"
  for s in ${SF_SIGNALS[$f]}; do ctx_line "$f" "$s" "$s"; done
  for s in ${SIGTOK[$f]:-}; do ctx_line "$f" "${s%%:*}" "${s#*:}"; done
  hasnt "$f: one repo: it doesn't say the choice covers every repo" '[Oo]ne choice for every repo'
  hasnt "$f: no kit default: it doesn't say the default differs" 'differs from what was detected'
  if [[ "$f" == http-api ]]; then  # design §6.3: "for HTTP API, playwright"
    read -r _ x _ <<<"$OPT_NAMES"; eqk "http-api: the alternative (option B) is playwright" "${x:-}" playwright
  fi
done

# ---- The workspace mock: one choice for every repo (R31) ---------------------------------------------------------
WS="$WORK/ws"; sf_workspace "$WS" || exit 2
common ws "$WS" "$A_WS" .wskit/kit.conf
eqk "ws: suggest at the root" "$SFW $SCONF" "${SF_WS_EXPECT% *}"
has "ws: the brief says the choice covers every repo" '[Oo]ne choice for every repo here'
ctx_line ws src/web react-dom
ctx_line ws src/api express
common ws-api "$WS/src/api" "$A_WS" .wskit/kit.conf
has "ws, from inside src/api: the brief says the choice covers every repo" '[Oo]ne choice for every repo here'
ctx_line ws-api src/web react-dom

# ---- The kit's default differs from what was detected (design §6.3) ----------------------------------------------
sf_repo cli "$FX/pw-cli" || exit 2
common pw-cli "$FX/pw-cli" "$A_PW" .kit/mock.conf
eqk "pw-cli: suggest is unchanged by the kit default" "$SFW $SCONF" "bats medium"
l=$(grep -F 'differs from what was detected' <<<"$out")
if [[ -n "$l" ]] && grep -qF playwright <<<"$l"; then ok
else bad "pw-cli: the brief says the kit's default, playwright, differs from what was detected"; fi
sf_repo web-ui "$FX/pw-web" || exit 2
common pw-web "$FX/pw-web" "$A_PW" .kit/mock.conf
hasnt "pw-web: the default agrees with the suggestion, so it doesn't say it differs" 'differs from what was detected'

# ---- Usage --------------------------------------------------------------------------------------------------------
out=$(cd "$FX/web-ui" && KIT_ADAPTER="$A_WEB" "$KI" slots brief 2>&1); rc=$?
code "slots brief without e2e is a usage error" 2

finish
