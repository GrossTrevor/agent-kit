#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# Every scanner runs in full (core-0-8-0-verify T8, tasks.md T7: R15-R18, R22; design.md §5, "Failure modes"; plan.md
# Needs attention 8, pre-scan (c)). Driver runs call the core's driver by path ("$CORE/bin/agent-verify") in scratch git
# repos under $WORK, with scratch kits copied from the two mocks (tests/mocks/web, tests/mocks/workspace): their
# VERIFY_STACKS, VERIFY_GRAPHS, FORMATTERS and SCAN_EXCLUDES_UNTRACKED lines dropped (no stack module applies), the
# workspace kit given a VERIFY_STAMP and the web mock's own VALUE_RULES line. Nothing reaches the network: semgrep,
# gitleaks and bwrap are stubs first on PATH; every repo, file and value here is synthetic.
#
# How each scanner is made to fail, per repo (the stubs read $CTL/<repo dir's basename>/, outside every repo):
#   - code:    $CTL/<b>/sg makes the stub `semgrep scan` print "synthetic semgrep finding in <b>" and exit 1, so
#              "semgrep, new findings" fails; a kit whose SCAN_RULE_PACKS names a missing file fails "rule packs exist";
#   - secrets: $CTL/<b>/gl-old makes `gitleaks version` print 8.1.0, so "gitleaks works" fails (too old);
#              $CTL/<b>/gl-leak makes `gitleaks git` print "synthetic leak in <b>" and exit 1, so "secret scan, branch
#              commits" fails;
#   - values:  an untracked risky-<b>.txt holding a value the kit's VALUE_RULES ("demo account id|acct-[0-9]{6}", the
#              web mock's own rule, not its VALUE_ALLOW) flags, so "risky values in added lines" fails.
# Every stub call is recorded in $CALLS as "<b> <tool> <subcommand>".
#
# What a run with failing scanners must print (design §5), decoloured:
#   - for each failed step, as today: "▶ <label> FAIL", its log's tail indented four spaces, then "full log: <log>";
#   - every later scanner still runs (its "▶ <label>" line), in the next repo too; only "secret scan, branch commits"
#     after "gitleaks works" fails, and "semgrep, new findings" after "rule packs exist" fails, are left out;
#   - after the last scanner: a line "scanners failed:", then one row per failed step in run order, right after it:
#       "  <label> (<repo>): <log>"   in a workspace, <repo> the repo's name as labels use it (src/pka), <label> bare;
#       "  <label>: <log>"            in one repo; a " (<name>)" after the label is accepted there too;
#     <log> is the path its "full log: " line gave; no row starts with "full log: " (pre-scan (c));
#   - the FAIL line, last, exactly: VERIFY full: FAIL — at "<first>"[; also failed: "<second>", "<third>"…], each label
#     as its step line shows it, so repo-prefixed in a workspace ("src/pka: gitleaks works"), as today's step labels are;
#   - exit 1, and no verify stamp.
# Cases:
#   - R15/R16/R17: every subset of {code, secrets, values} failing in one repo (web mock, and one changed repo of the
#     workspace mock), and fixed mixes across two workspace repos; the all-passing run writes the stamp (control);
#   - R15: "secret scan, branch commits" isn't run after "gitleaks works" fails, "semgrep, new findings" isn't run after
#     "rule packs exist" fails, and the scanners after them still run;
#   - R22: one failing scanner gives today's FAIL line byte for byte (colours included), as the last line;
#   - R18: a failing EXTRA_FAST_CMD (web) and a failing module test step (workspace) stop the run before any scanner;
#   - [PROPERTY] R17: at least 30 generated cases across both mocks (fixed seed, printed with every failure): any mix
#     of failing scanners in any changed repo: exit 1 and no stamp when one failed, exit 0 and the stamp when none did,
#     and the output above.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG RUFF_SECURITY_RULES \
  VALUE_EXCLUDE AUDIT_VALUES KI_TOOL_TIMEOUT SCAN_EXCLUDES_UNTRACKED SCAN_RULE_PACKS AGENT_SKIP_VERIFY_GATE
export CTL="$WORK/ctl" CALLS="$WORK/calls.log"
SEED=${SEED:-4242}
CASES=${CASES:-32}
RISKY_VALUE="acct-$((424242))"   # flagged by the mock's VALUE_RULES "demo account id|acct-[0-9]{6}"
ESC=$'\033'
L_PACKS="rule packs exist"; L_SG="semgrep, new findings"; L_GLW="gitleaks works"
L_GLS="secret scan, branch commits"; L_VAL="risky values in added lines"
SCANNER_RE='^(rule packs exist|semgrep, new findings|code scanner works|fallback code scan, new findings|gitleaks works|secret scan, branch commits|risky values in added lines)$'

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
# The stub semgrep: --version works; scan fails when $CTL/<cwd's basename>/sg exists. Records each scan in $CALLS.
b=$(basename "$(pwd -P)")
case "${1:-}" in
  --version) echo 1.99.0; exit 0 ;;
  scan)
    printf '%s semgrep scan\n' "$b" >> "${CALLS:?}"
    if [[ -e "${CTL:?}/$b/sg" ]]; then echo "synthetic semgrep finding in $b"; exit 1; fi
    exit 0 ;;
esac
echo "synthetic semgrep: unknown command ${1:-}" >&2
exit 2
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
# The stub gitleaks: version is 8.19.0, or 8.1.0 when $CTL/<b>/gl-old exists; git fails when $CTL/<b>/gl-leak exists.
b=$(basename "$(pwd -P)")
case "${1:-}" in
  version|--version)
    printf '%s gitleaks version\n' "$b" >> "${CALLS:?}"
    if [[ -e "${CTL:?}/$b/gl-old" ]]; then echo 8.1.0; else echo 8.19.0; fi
    exit 0 ;;
  git)
    printf '%s gitleaks git\n' "$b" >> "${CALLS:?}"
    if [[ -e "${CTL:?}/$b/gl-leak" ]]; then echo "synthetic leak in $b (redacted)"; exit 1; fi
    echo "no leaks found"; exit 0 ;;
  dir) exit 0 ;;
esac
echo "synthetic gitleaks: unknown command ${1:-}" >&2
exit 1
EOF
printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/bwrap"
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks" "$WORK/bin/bwrap"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits ----------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [<adapter line>...]: $WORK/kits/<name>/kit; prints its adapter.conf
  local k="$WORK/kits/$1" m=$2 d l; shift 2
  d="$k/kit"
  rm -rf "$k"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|SCAN_EXCLUDES_UNTRACKED)=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  chmod +x "$d"/*.sh 2>/dev/null
  printf '%s\n' "$d/adapter.conf"
}
VR='VALUE_RULES=demo account id|acct-[0-9]{6}'
KW=$(mkkit web web) || exit 2
KWP=$(mkkit web-nopack web "SCAN_RULE_PACKS=$WORK/no-such-pack.yml") || exit 2
KS=$(mkkit ws workspace 'VERIFY_STAMP=.agent/ws-stamp' "$VR") || exit 2
KSP=$(mkkit ws-nopack workspace 'VERIFY_STAMP=.agent/ws-stamp' "$VR" "SCAN_RULE_PACKS=$WORK/no-such-pack.yml") || exit 2
KSD=$(mkkit ws-demo workspace 'VERIFY_STAMP=.agent/ws-stamp' "$VR" 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh') || exit 2

# ---- Repos ---------------------------------------------------------------------------------------------------------
WEB_CONF=".k""it/mock.conf"   # the web mock's ENABLE_MARKER and REPO_CONFIG
WS_CONF=".wskit/kit.conf"     # the workspace mock's
mkweb() {  # mkweb <dir> [<config line>...]: main with the repo config committed, then feature with one commit
  local d=$1 l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/${WEB_CONF%/*}" || return 2
  : > "$d/$WEB_CONF"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/$WEB_CONF"; done
  git -C "$d" add -A && git -C "$d" commit -qm config || return 2
  git -C "$d" checkout -q -b feature || return 2
  mkdir -p "$d/src" && printf 'export const app = 1;\n' > "$d/src/app.js" || return 2
  git -C "$d" add -A && git -C "$d" commit -qm change
}
mkws() {  # mkws <dir> <repo>...: a workspace root (not a repo) with src/<repo> each on feature with one commit
  local w=$1 r; shift
  mkdir -p "$w/${WS_CONF%/*}" || return 2
  printf 'BASE_BRANCH=main\n' > "$w/$WS_CONF"
  for r in "$@"; do
    new_git "$w/src/$r" main || return 2
    git -C "$w/src/$r" checkout -q -b feature || return 2
    mkdir -p "$w/src/$r/src" && printf 'export const %s = 1;\n' "$r" > "$w/src/$r/src/app.js" || return 2
    git -C "$w/src/$r" add -A && git -C "$w/src/$r" commit -qm change || return 2
  done
}
WR="$WORK/wr"; mkweb "$WR" || exit 2
WS="$WORK/ws"; mkws "$WS" pka pkb || exit 2
WEB_STAMP="$WR/.agent/verify-stamp"
WS_STAMP="$WS/.agent/ws-stamp"

setrepo() {  # setrepo <repo dir> <code 0|1> <secrets ok|works|scan> <values 0|1>: the stubs' controls and the risky file
  local r=$1 b; b=$(basename "$1")
  rm -rf "${CTL:?}/$b"; mkdir -p "$CTL/$b" || return 2
  [[ "$2" == 1 ]] && : > "$CTL/$b/sg"
  case "$3" in works) : > "$CTL/$b/gl-old" ;; scan) : > "$CTL/$b/gl-leak" ;; esac
  rm -f "$r/risky-$b.txt"
  [[ "$4" == 1 ]] && printf 'id = %s\n' "$RISKY_VALUE" > "$r/risky-$b.txt"
  return 0
}
ws_changed() {  # ws_changed <repo dir> <0|1>: 1 checks out feature (changed against main), 0 checks out main (unchanged)
  if [[ "$2" == 1 ]]; then git -C "$1" checkout -q feature; else rm -f "$1/risky-$(basename "$1").txt"; git -C "$1" checkout -q main; fi
}

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$ESC'\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
RAW=""
av() {  # av <dir> <adapter.conf> <args...>: no stamps, no calls, then the core's driver in <dir>; $RAW, $out (decoloured), $rc
  local d=$1 a=$2; shift 2
  rm -f "$WEB_STAMP" "$WS_STAMP" "$CALLS"; : > "$CALLS"
  RAW=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$RAW"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}

# ---- Expectations --------------------------------------------------------------------------------------------------
# EXP_* describe the run: the scanner steps that run, in order (labels as printed), and the failed ones.
EXP_STEPS=(); EXP_FULL=(); EXP_BARE=(); EXP_REPO=(); EXP_TAIL=()
exp_reset() { EXP_STEPS=(); EXP_FULL=(); EXP_BARE=(); EXP_REPO=(); EXP_TAIL=(); }
exp_step() {  # exp_step <repo name or ""> <bare label> <failed 0|1> [<tail text>]
  local full=$2; [[ -z "$1" ]] || full="$1: $2"
  EXP_STEPS+=("$full")
  [[ "$3" == 1 ]] || return 0
  EXP_FULL+=("$full"); EXP_BARE+=("$2"); EXP_REPO+=("$1"); EXP_TAIL+=("$4")
}
exp_repo() {  # exp_repo <repo name or ""> <basename> <code 0|1> <secrets ok|works|scan> <values 0|1> [nopack]
  local n=$1 b=$2
  if [[ "${6:-}" == nopack ]]; then exp_step "$n" "$L_PACKS" 1 "rule pack not found"
  else
    exp_step "$n" "$L_PACKS" 0
    if [[ "$3" == 1 ]]; then exp_step "$n" "$L_SG" 1 "synthetic semgrep finding in $b"; else exp_step "$n" "$L_SG" 0; fi
  fi
  case "$4" in
    works) exp_step "$n" "$L_GLW" 1 "is too old" ;;
    scan) exp_step "$n" "$L_GLW" 0; exp_step "$n" "$L_GLS" 1 "synthetic leak in $b" ;;
    *) exp_step "$n" "$L_GLW" 0; exp_step "$n" "$L_GLS" 0 ;;
  esac
  if [[ "$5" == 1 ]]; then exp_step "$n" "$L_VAL" 1 "risky-$b.txt:1: demo account id (value redacted)"; else exp_step "$n" "$L_VAL" 0; fi
}
exp_fail_line() {  # EFL: the FAIL line the run must end with (decoloured), or empty when nothing failed
  local i
  EFL=""
  (( ${#EXP_FULL[@]} )) || return 0
  EFL="VERIFY full: FAIL — at \"${EXP_FULL[0]}\""
  (( ${#EXP_FULL[@]} > 1 )) || return 0
  EFL+="; also failed: "
  for ((i = 1; i < ${#EXP_FULL[@]}; i++)); do
    (( i == 1 )) || EFL+=", "
    EFL+="\"${EXP_FULL[i]}\""
  done
}

# check_run <stamp file>: WHY gets one line per way the last run differs from EXP_*
WHY=()
check_run() {
  local stamp=$1 n=${#EXP_FULL[@]} i j k ran got l path tail_ok sf_idx=-1 fl_idx=-1 rows_ok
  local -a lines steps fls
  WHY=()
  mapfile -t lines <<<"$out"
  # the scanner steps that ran, in order
  steps=()
  for l in "${lines[@]}"; do
    [[ "$l" == "▶ "* ]] || continue
    l=${l#▶ }; l=${l% ok *}; l=${l% WARN *}; l=${l% FAIL}
    got=${l#*: }
    if [[ "$l" =~ $SCANNER_RE ]] || [[ "$l" == *": "* && "$got" =~ $SCANNER_RE ]]; then steps+=("$l"); fi
  done
  ran=$(printf '%s\n' ${steps[@]+"${steps[@]}"}); got=$(printf '%s\n' "${EXP_STEPS[@]}")
  [[ "$ran" == "$got" ]] || WHY+=("R15: the scanner steps that ran, in order, are [${ran//$'\n'/ | }], wanted [${got//$'\n'/ | }]")
  # the FAIL lines
  fls=()
  for i in "${!lines[@]}"; do [[ "${lines[i]}" == "VERIFY full: FAIL"* ]] && { fls+=("${lines[i]}"); fl_idx=$i; }; done
  for i in "${!lines[@]}"; do [[ "${lines[i]}" == "scanners failed:" ]] && { (( sf_idx < 0 )) && sf_idx=$i; }; done
  if (( n == 0 )); then
    [[ "$rc" == 0 ]] || WHY+=("nothing failed: exit $rc, wanted 0")
    [[ -f "$stamp" ]] || WHY+=("nothing failed: no verify stamp at $stamp")
    (( ${#fls[@]} == 0 )) || WHY+=("nothing failed: a FAIL line: ${fls[0]}")
    (( sf_idx < 0 )) || WHY+=("nothing failed: a 'scanners failed:' line")
    return 0
  fi
  [[ "$rc" == 1 ]] || WHY+=("R17: exit $rc, wanted 1")
  [[ ! -e "$stamp" ]] || WHY+=("R17: a verify stamp was written ($stamp)")
  exp_fail_line
  if (( ${#fls[@]} != 1 )); then WHY+=("R16: ${#fls[@]} FAIL lines, wanted 1: ${fls[*]+${fls[*]}}")
  elif [[ "${fls[0]}" != "$EFL" ]]; then WHY+=("R16: the FAIL line is [${fls[0]}], wanted [$EFL]")
  fi
  (( fl_idx == ${#lines[@]} - 1 )) || WHY+=("R16: the FAIL line isn't the last line")
  # each failed step: its line, its tail, its full log line; the log file holds the tail
  local -a logs=()
  for ((k = 0; k < n; k++)); do
    path=""; tail_ok=0
    for i in "${!lines[@]}"; do
      [[ "${lines[i]}" == "▶ ${EXP_FULL[k]} FAIL" ]] || continue
      for ((j = i + 1; j < ${#lines[@]}; j++)); do
        l=${lines[j]}
        if [[ "$l" == "full log: "* ]]; then path=${l#full log: }; break; fi
        [[ "$l" == "    "* && "$l" == *"${EXP_TAIL[k]}"* ]] && tail_ok=1
        [[ "$l" == "▶ "* ]] && break
      done
      break
    done
    if [[ -z "$path" ]]; then WHY+=("R15: no '▶ ${EXP_FULL[k]} FAIL' line followed by 'full log: <log>'"); logs+=(""); continue; fi
    (( tail_ok )) || WHY+=("R15: the tail shown for '${EXP_FULL[k]}' lacks '${EXP_TAIL[k]}'")
    if ! grep -qF -e "${EXP_TAIL[k]}" "$path" 2>/dev/null; then WHY+=("R15: the log of '${EXP_FULL[k]}' ($path) lacks '${EXP_TAIL[k]}'"); fi
    logs+=("$path")
  done
  got=$(grep -c '^full log: ' <<<"$out")
  [[ "$got" == "$n" ]] || WHY+=("R15: $got 'full log: ' lines, wanted one per failed step ($n): a row must not start with it")
  # the list
  if (( sf_idx < 0 )); then WHY+=("R16: no 'scanners failed:' line"); return 0; fi
  (( sf_idx < fl_idx )) || WHY+=("R16: 'scanners failed:' doesn't come before the FAIL line")
  for ((i = sf_idx + 1; i < ${#lines[@]}; i++)); do
    [[ "${lines[i]}" != "▶ "* ]] || { WHY+=("R16: a step ran after 'scanners failed:' (${lines[i]})"); break; }
  done
  rows_ok=1
  for ((k = 0; k < n; k++)); do
    l=${lines[sf_idx + 1 + k]:-}
    if [[ "$l" == "full log: "* ]]; then WHY+=("pre-scan (c): row $((k + 1)) starts with 'full log: ' ($l)"); rows_ok=0; continue; fi
    if [[ -n "${EXP_REPO[k]}" ]]; then
      [[ "$l" == "  ${EXP_BARE[k]} (${EXP_REPO[k]}): ${logs[k]}" ]] && continue
      WHY+=("R16: row $((k + 1)) is [$l], wanted [  ${EXP_BARE[k]} (${EXP_REPO[k]}): ${logs[k]}]"); rows_ok=0
    else
      [[ -n "${logs[k]}" && ( "$l" == "  ${EXP_BARE[k]}: ${logs[k]}" || ( "$l" == "  ${EXP_BARE[k]} ("*"): ${logs[k]}" && "$l" != "  ${EXP_BARE[k]} (): "* ) ) ]] && continue
      WHY+=("R16: row $((k + 1)) is [$l], wanted [  ${EXP_BARE[k]}: ${logs[k]}] (or with ' (<repo>)' after the label)"); rows_ok=0
    fi
  done
  (( rows_ok )) || return 0
  l=${lines[sf_idx + 1 + n]:-}
  [[ "$l" != "  "* || "$l" == "  ! "* ]] || WHY+=("R16: more rows than failed steps ($l)")
  return 0
}
report() {  # report <name>: ok, or one not-ok naming every difference
  if (( ${#WHY[@]} == 0 )); then ok; return 0; fi
  local o=$out
  out=$(printf '%s\n' "${WHY[@]}"; printf -- '--- output:\n%s\n' "$o")
  bad "$1"
  out=$o
}
nostamp() {  # nostamp <name> <stamp file>: the last run wrote no stamp
  if [[ ! -e "$2" ]]; then ok; else bad "$1 (a stamp at $2)"; fi
}
sub_name() {  # sub_name <code> <secrets> <values>: e.g. "code+secrets(scan)"
  local s=""
  [[ "$1" == 1 ]] && s+="code"
  [[ "$2" != ok ]] && s+="${s:++}secrets($2)"
  [[ "$3" == 1 ]] && s+="${s:++}values"
  echo "${s:-none}"
}

# ---- Preconditions -------------------------------------------------------------------------------------------------
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
got=$(command -v bwrap); eq "the stub bwrap shadows any real one" "$got" "$WORK/bin/bwrap"
got=$(grep -cE '[0-9]{12}' "${BASH_SOURCE[0]}"); eq "this file holds no twelve-digit run" "$got" 0
got=$(grep -c '^SCAN_EXCLUDES_UNTRACKED=' "$KW"); eq "fixture: SCAN_EXCLUDES_UNTRACKED is unset in the web kit (R22)" "$got" 0
got=$(grep -c '^VALUE_RULES=demo account id' "$KS"); eq "fixture: the workspace kit has the risky-value rule" "$got" 1

# =================================================================================================================
# R15-R17: every subset of {code, secrets, values} failing in one repo, on the web mock
SUBSETS=("0 ok 0" "1 ok 0" "0 scan 0" "0 ok 1" "1 scan 0" "1 ok 1" "0 scan 1" "1 scan 1")
for s in "${SUBSETS[@]}"; do
  read -r c g v <<<"$s"
  setrepo "$WR" "$c" "$g" "$v" || exit 2
  exp_reset; exp_repo "" wr "$c" "$g" "$v"
  av "$WR" "$KW" full
  check_run "$WEB_STAMP"; report "web, one repo, failing: $(sub_name "$c" "$g" "$v")"
done
setrepo "$WR" 0 ok 0 || exit 2

# ... and in one changed repo of the workspace mock (pkb unchanged, so it isn't visited)
ws_changed "$WS/src/pkb" 0 || exit 2
setrepo "$WS/src/pkb" 1 scan 1 || exit 2   # pkb would fail everything, but isn't checked
rm -f "$WS/src/pkb/risky-pkb.txt"
for s in "${SUBSETS[@]}"; do
  read -r c g v <<<"$s"
  setrepo "$WS/src/pka" "$c" "$g" "$v" || exit 2
  exp_reset; exp_repo src/pka pka "$c" "$g" "$v"
  av "$WS" "$KS" full
  check_run "$WS_STAMP"; report "workspace, one changed repo, failing: $(sub_name "$c" "$g" "$v")"
  got=$(grep -c '^pkb ' "$CALLS"); eq "workspace, one changed repo: the unchanged repo's scanners don't run ($(sub_name "$c" "$g" "$v"))" "$got" 0
done
ws_changed "$WS/src/pkb" 1 || exit 2

# ... and across two workspace repos
MIXES=("1 ok 0|0 scan 1" "1 scan 1|1 scan 1" "0 ok 0|0 ok 1" "0 ok 1|1 ok 0" "1 works 1|0 works 0")
for m in "${MIXES[@]}"; do
  read -r c1 g1 v1 <<<"${m%%|*}"; read -r c2 g2 v2 <<<"${m#*|}"
  setrepo "$WS/src/pka" "$c1" "$g1" "$v1" || exit 2
  setrepo "$WS/src/pkb" "$c2" "$g2" "$v2" || exit 2
  exp_reset; exp_repo src/pka pka "$c1" "$g1" "$v1"; exp_repo src/pkb pkb "$c2" "$g2" "$v2"
  av "$WS" "$KS" full
  check_run "$WS_STAMP"
  report "workspace, two repos: pka $(sub_name "$c1" "$g1" "$v1"), pkb $(sub_name "$c2" "$g2" "$v2")"
done

# =================================================================================================================
# R15: the dependent step is skipped, the other scanners still run
setrepo "$WR" 0 works 1 || exit 2
exp_reset; exp_repo "" wr 0 works 1
av "$WR" "$KW" full
check_run "$WEB_STAMP"; report "web: gitleaks works fails, then the values scanner still runs"
hasnt "R15: 'secret scan, branch commits' isn't run after 'gitleaks works' fails" "^▶ $L_GLS"
got=$(grep -c '^wr gitleaks git' "$CALLS"); eq "R15: gitleaks git isn't called after 'gitleaks works' fails" "$got" 0
has "R15: the values scanner runs after 'gitleaks works' fails" "^▶ $L_VAL"

setrepo "$WR" 0 ok 1 || exit 2
exp_reset; exp_repo "" wr 0 ok 1 nopack
av "$WR" "$KWP" full
check_run "$WEB_STAMP"; report "web: rule packs exist fails, then gitleaks and the values scanner still run"
hasnt "R15: 'semgrep, new findings' isn't run after 'rule packs exist' fails" "^▶ $L_SG"
got=$(grep -c '^wr semgrep scan' "$CALLS"); eq "R15: semgrep scan isn't called after 'rule packs exist' fails" "$got" 0
has "R15: gitleaks works runs after 'rule packs exist' fails" "^▶ $L_GLW"
has "R15: the branch's secret scan runs after 'rule packs exist' fails" "^▶ $L_GLS"

setrepo "$WS/src/pka" 0 works 0 || exit 2
setrepo "$WS/src/pkb" 0 ok 1 || exit 2
exp_reset; exp_repo src/pka pka 0 works 0 nopack; exp_repo src/pkb pkb 0 ok 1 nopack
av "$WS" "$KSP" full
check_run "$WS_STAMP"; report "workspace: rule packs and gitleaks works fail in pka, the next repo's scanners still run"
hasnt "R15: no 'semgrep, new findings' in either repo after 'rule packs exist' fails" "^▶ src/pk[ab]: $L_SG"
hasnt "R15: no secret scan in pka after its 'gitleaks works' fails" "^▶ src/pka: $L_GLS"
has "R15: pkb's secret scan runs" "^▶ src/pkb: $L_GLS ok"
got=$(grep -c 'semgrep scan' "$CALLS"); eq "R15: semgrep scan is never called when the rule packs are missing" "$got" 0

# =================================================================================================================
# R22: one failing scanner, the FAIL line byte for byte as 0.7.0 prints it, last
onefail() {  # onefail <name> <expected label>: exit 1, no stamp, the raw last line is fail_now's, colours included
  local want="${ESC}[1;31mVERIFY full: FAIL — at \"$2\"${ESC}[0m" last
  last=$(tail -n1 <<<"$RAW")
  code "R22, $1: exit 1" 1
  eq "R22, $1: the FAIL line, byte for byte, is the last line" "$last" "$want"
  got=$(grep -c 'VERIFY full: FAIL' <<<"$RAW"); eq "R22, $1: one FAIL line" "$got" 1
  hasnt "R22, $1: no 'also failed'" 'also failed'
}
setrepo "$WR" 0 ok 1 || exit 2
av "$WR" "$KW" full
onefail "web, values" "$L_VAL"
nostamp "R22, web, values: no stamp" "$WEB_STAMP"
setrepo "$WR" 1 ok 0 || exit 2
av "$WR" "$KW" full
onefail "web, code" "$L_SG"
setrepo "$WR" 0 scan 0 || exit 2
av "$WR" "$KW" full
onefail "web, secrets" "$L_GLS"
setrepo "$WR" 0 ok 0 || exit 2
setrepo "$WS/src/pka" 0 ok 0 || exit 2
setrepo "$WS/src/pkb" 0 scan 0 || exit 2
av "$WS" "$KS" full
onefail "workspace, pkb's secrets" "src/pkb: $L_GLS"
nostamp "R22, workspace: no stamp" "$WS_STAMP"
setrepo "$WS/src/pkb" 0 ok 0 || exit 2
setrepo "$WS/src/pka" 1 ok 0 || exit 2
av "$WS" "$KS" full
onefail "workspace, pka's code" "src/pka: $L_SG"

# =================================================================================================================
# R18: a failing extra or test step stops the run before any scanner, even with every scanner set to fail
R18W="$WORK/r18web"
mkweb "$R18W" 'EXTRA_FAST_CMD=echo synthetic extra failure; exit 3' || exit 2
setrepo "$R18W" 1 scan 1 || exit 2
av "$R18W" "$KW" full
code "R18, web: a failing EXTRA_FAST_CMD fails full" 1
has "R18, web: at the extra step" '^VERIFY full: FAIL — at "extra: echo synthetic extra failure; exit 3"$'
hasnt "R18, web: no scanner step ran" "^▶ ($L_PACKS|$L_SG|$L_GLW|$L_GLS|$L_VAL)"
hasnt "R18, web: no 'scanners failed:' list" '^scanners failed:'
got=$(cat "$CALLS"); eq "R18, web: no scanner was called" "$got" ""
nostamp "R18, web: no stamp" "$R18W/.agent/verify-stamp"

W18="$WORK/ws18"; mkws "$W18" pka pkb || exit 2
for r in pka pkb; do setrepo "$W18/src/$r" 1 scan 1 || exit 2; done
mkdir -p "$W18/src/pka/.demo" || exit 2
: > "$W18/src/pka/.demo/detect"
printf 'step\ttest\tunit tests\t.\t%s\n' "echo synthetic test failure; exit 1" > "$W18/src/pka/.demo/plan-full"
av "$W18" "$KSD" full
code "R18, workspace: a failing module test step fails full" 1
has "R18, workspace: at pka's test step" '^VERIFY full: FAIL — at "src/pka: [^"]*unit tests'
has "R18, workspace: the test step's tail is shown" 'synthetic test failure'
hasnt "R18, workspace: no scanner step ran" "^▶ src/pk[ab]: ($L_PACKS|$L_SG|$L_GLW|$L_GLS|$L_VAL)"
hasnt "R18, workspace: no 'scanners failed:' list" '^scanners failed:'
got=$(cat "$CALLS"); eq "R18, workspace: no scanner was called" "$got" ""
nostamp "R18, workspace: no stamp" "$W18/.agent/ws-stamp"

# =================================================================================================================
# [PROPERTY] R17 (and R15/R16's output): generated mixes of failing scanners in any changed repo, on both mocks
RANDOM=$SEED
SECS=(ok works scan)
pfail=0
for ((n = 1; n <= CASES; n++)); do
  exp_reset
  if (( n % 2 )); then
    c=$((RANDOM % 2)); g=${SECS[RANDOM % 3]}; v=$((RANDOM % 2))
    setrepo "$WR" "$c" "$g" "$v" || exit 2
    desc="web: $(sub_name "$c" "$g" "$v")"
    exp_repo "" wr "$c" "$g" "$v"
    av "$WR" "$KW" full; stamp=$WEB_STAMP
  else
    desc="workspace:"
    for r in pka pkb; do
      ch=$((RANDOM % 4 ? 1 : 0))   # a repo is changed three times in four
      c=$((RANDOM % 2)); g=${SECS[RANDOM % 3]}; v=$((RANDOM % 2))
      ws_changed "$WS/src/$r" "$ch" || exit 2
      setrepo "$WS/src/$r" "$c" "$g" "$v" || exit 2
      if (( ch )); then exp_repo "src/$r" "$r" "$c" "$g" "$v"; desc+=" $r $(sub_name "$c" "$g" "$v");"
      else rm -f "$WS/src/$r/risky-$r.txt"; desc+=" $r unchanged;"; fi
    done
    av "$WS" "$KS" full; stamp=$WS_STAMP
  fi
  if (( ${#EXP_STEPS[@]} == 0 )); then   # no repo changed: nothing to scan
    code "R17 property (seed $SEED, case $n, $desc): nothing changed, exit 0" 0
    continue
  fi
  if (( ${#EXP_FULL[@]} )); then
    if [[ "$rc" == 1 && ! -e "$stamp" ]]; then ok
    else pfail=$((pfail + 1)); bad "R17 property (seed $SEED, case $n, $desc): exit $rc (wanted 1), stamp $([[ -e "$stamp" ]] && echo written || echo absent) (wanted absent)"; fi
  fi
  check_run "$stamp"; report "R15/R16 property (seed $SEED, case $n, $desc)"
done
ws_changed "$WS/src/pka" 1; ws_changed "$WS/src/pkb" 1
(( pfail == 0 )) || printf '# R17 property: %d of %d cases failed (seed %s; rerun with SEED=%s SHOW=1)\n' "$pfail" "$CASES" "$SEED" "$SEED"
got=$(( CASES >= 30 )); eq "the property runs at least 30 cases" "$got" 1

finish
