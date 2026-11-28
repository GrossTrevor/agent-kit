#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# VALUE_EXCLUDE in full's value scan (core-verify-kit T12: R19, R20; design.md §5; plan.md "Settled": VALUE_EXCLUDE
# isn't the vendored skip). Driver runs call the core's driver by path ("$CORE/bin/agent-verify") in scratch git repos
# under $WORK, with case kits copied from the web mock (its VERIFY_STACKS, VERIFY_GRAPHS, FORMATTERS and VALUE_EXCLUDE
# lines dropped) and then given exactly the VALUE_EXCLUDE lines each case needs. The mock's own value keys stay:
# CLIENT_EXPOSED_PREFIXES=MOCKPUB, VALUE_RULES=demo account id|acct-[0-9]{6}, VALUE_ALLOW=acct-000000. semgrep and
# gitleaks are stubs in $WORK/bin; every repo, value and .env file here is synthetic, made under $WORK at run time.
# Scratch repos' base branch is "trunk" (BASE_BRANCH in their config), never main.
#
# The interface this pins:
#   - VALUE_EXCLUDE (adapter list, default empty): path globs, bash patterns ("*" crosses "/"), matched against the
#     path relative to each repo's root, in a workspace too. A matching path is exempt from kind (c) (VALUE_RULES) and
#     kind (d) (IDENTIFIER_PATTERNS) in full's "risky values in added lines", and from nothing else: kinds (a) (a real
#     .env file) and (b) (a secret-looking name behind a CLIENT_EXPOSED_PREFIXES prefix) still flag it (R20).
#   - Only the adapter sets it: VALUE_EXCLUDE in the repo config, or in the environment, exempts nothing (plan F-8).
#   - av_value_hits (lib/verify/scan.sh) keeps printing "path:line: <kind> (value redacted)", one line a flagged line;
#     av_value_kind <path> <text> (lib/verify/scan.sh) holds (c) and (d) and the globs. This file drives them only
#     through full.
# Cases:
#   - acct-482911 and an IDENTIFIER_PATTERNS hit added under mock-generated/ (and deeper under it) aren't flagged, and
#     are flagged with their labels in src/a.js;
#   - [PROPERTY] R20, as a table: VALUE_EXCLUDE set to "*", ".env*" and "mock-generated/*" in turn, against a committed
#     .env, mock-generated/.env and MOCKPUB_..._SECRET names in excluded files: every row is still flagged by (a) or (b);
#   - a repo-config VALUE_EXCLUDE=* exempts nothing, nor does one in the environment (F-8);
#   - the key unset and a glob that matches nothing give the same output;
#   - in a workspace, globs are relative to each repo (gen/* exempts each repo's gen/; src/pkgb/keep/* exempts nothing);
#   - no value appears in any output or log.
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
KA='real .env file that git would commit (add it to .gitignore)'
KB='secret-looking name in a client-exposed env var (bundled into the browser)'
KC='demo account id'
KD='matches IDENTIFIER_PATTERNS'
RED='(value redacted)'
PATS="$WORK/pats"; : > "$PATS"   # every synthetic value this file writes; none may show anywhere
ALL_OUT=""                         # every run's output, for the last case
pat() { printf '%s\n' "$@" >> "$PATS"; }

# ---- Stubs: semgrep and gitleaks find nothing ------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }; done
exit 0
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version|-v) echo 8.19.0; exit 0 ;;
  git|dir) exit 0 ;;
  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;
esac
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Kits and repos --------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock: web|workspace> [<adapter line>...]: $WORK/kits/<name>/kit, the mock's kit without its
  # verify lists and VALUE_EXCLUDE, plus the lines given; prints the adapter.conf path
  local k="$WORK/kits/$1" m=$2 d l; shift 2
  d="$k/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$m/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VALUE_EXCLUDE)=' "$CORE/tests/mocks/$m/kit/adapter.conf" > "$d/adapter.conf" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
mkrepo() {  # mkrepo <name> [<config line>...]: trunk with the repo config committed, then branch feature checked out
  local d="$WORK/$1" l; shift
  new_git "$d" trunk || return 2
  mkdir -p "$d/.kit" || return 2
  printf 'BASE_BRANCH=trunk\nIDENTIFIER_PATTERNS=synid-[a-z]{8}\n' > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  git -C "$d" add -A && git -C "$d" commit -qm config || return 2
  git -C "$d" checkout -q -b feature || return 2
  printf '%s\n' "$d"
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
  ALL_OUT+=$out$'\n'
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
fail_label() {  # FL: the label of the last 'FAIL — at "<label>"' in $out, or empty
  FL=$(grep -oE 'FAIL — at "[^"]*"' <<<"$out" | tail -n1)
  FL=${FL#FAIL — at \"}; FL=${FL%\"}
}
fails_at() {  # fails_at <name> <label prefix>: exit 1, and the run's FAIL label starts with <label prefix>
  fail_label
  if [[ "$rc" == 1 && -n "$FL" && "$FL" == "$2"* ]]; then ok
  else bad "$1: exit 1 and FAIL at \"$2…\" (exit $rc, label '$FL')"; fi
}
step_log() {  # SL: the log path the last failing step printed ("full log: <path>"), or empty
  SL=$(sed -n 's/^full log: //p' <<<"$out" | tail -n1)
}
redacted_lines() {  # redacted_lines <file>: its "... (value redacted)" lines, leading spaces dropped, sorted
  local t
  [[ -n "${1:-}" && -f "$1" ]] || return 0
  t=$(grep -E ' \(value redacted\)$' "$1")
  [[ -z "$t" ]] || sed -E 's/^[[:space:]]+//' <<<"$t" | sort
}
found_lines() {  # FOUND: the redacted findings of the last failing run's value step (its log), sorted
  step_log
  FOUND=$(redacted_lines "$SL")
}
norm() {  # norm <text>: the output with step timings and the log directory's path dropped
  sed -E 's/ [0-9]+s$//; s#logs: .*#logs: <dir>#' <<<"$1"
}

# ---- Preconditions ---------------------------------------------------------------------------------------------------
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
got=$(grep -cE '[0-9]{12}' "${BASH_SOURCE[0]}"); eq "this file holds no twelve-digit run" "$got" 0
got=$(grep -cE '^(VALUE_RULES=demo account id\|acct-\[0-9\]\{6\}|CLIENT_EXPOSED_PREFIXES=MOCKPUB|VALUE_ALLOW=acct-000000)$' \
  "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock's value keys this file depends on" "$got" 3

# =================================================================================================================
# R19: mock-generated/* exempts VALUE_RULES and IDENTIFIER_PATTERNS hits there, and only there
KX=$(mkkit k-gen web 'VALUE_EXCLUDE=mock-generated/*') || exit 2
R=$(mkrepo r-gen) || exit 2
put "$R" mock-generated/ids.js 'export const a = "acct-482911";' 'const i = "synid-qwertyui";' || exit 2
put "$R" mock-generated/sub/deep.js 'export const d = "acct-482911";' 'const j = "synid-qwertyui";' || exit 2
put "$R" src/a.js 'export const a = "acct-482911";' 'const i = "synid-qwertyui";' || exit 2
commit_all "$R" 'generated and source ids' || exit 2
pat acct-482911 synid-qwertyui
av "$R" "$KX" full
fails_at "R19: a VALUE_RULES hit outside the excluded path still fails full" "risky values"
found_lines; out=$FOUND
hasnt "R19: acct-482911 under mock-generated/ isn't flagged" '^mock-generated/ids\.js:1:'
hasnt "R19: an IDENTIFIER_PATTERNS hit under mock-generated/ isn't flagged" '^mock-generated/ids\.js:2:'
hasnt "R19: the glob's * crosses / (mock-generated/sub/ is exempt too)" '^mock-generated/sub/'
want=$(sort <<EOF
src/a.js:1: $KC $RED
src/a.js:2: $KD $RED
EOF
)
eq "R19: acct-482911 and the IDENTIFIER_PATTERNS hit in src/a.js are flagged, each with its label" "$FOUND" "$want"

# =================================================================================================================
# [PROPERTY] R20: no glob exempts a path from kinds (a) and (b)
r20_repo() {  # r20_repo <name>: a branch adding .env files and exposed names, each in a path one of the globs covers
  local d
  d=$(mkrepo "$1") || return 2
  put "$d" .env 'DEMO_REF=acct-482911' 'DEMO_NAME=envval-62kq-synthetic' || return 2
  put "$d" mock-generated/.env 'DEMO_REF=acct-731025' || return 2
  put "$d" mock-generated/pub.ts 'const s = process.env.MOCKPUB_DB_SECRET;' || return 2
  put "$d" .env.example 'MOCKPUB_API_SECRET=' || return 2
  put "$d" src/pub.ts 'const p = process.env.MOCKPUB_ADMIN_PASSWORD;' || return 2
  commit_all "$d" 'env files and exposed names' || return 2
  printf '%s\n' "$d"
}
pat acct-731025 envval-62kq-synthetic
R20_WANT=$(sort <<EOF
.env:1: $KA $RED
.env:2: $KA $RED
mock-generated/.env:1: $KA $RED
mock-generated/pub.ts:1: $KB $RED
.env.example:1: $KB $RED
src/pub.ts:1: $KB $RED
EOF
)
n=0
for g in '*' '.env*' 'mock-generated/*'; do
  n=$((n + 1))
  KX=$(mkkit "k-r20-$n" web "VALUE_EXCLUDE=$g") || exit 2
  R=$(r20_repo "r-r20-$n") || exit 2
  got=$(git -C "$R" ls-files .env mock-generated/.env)
  eq "R20 fixture ($g): both .env files are committed" "$got" $'.env\nmock-generated/.env'
  av "$R" "$KX" full
  fails_at "R20 (VALUE_EXCLUDE=$g): the .env files and exposed names still fail full" "risky values"
  found_lines
  eq "[PROPERTY] R20 (VALUE_EXCLUDE=$g): every row is still flagged by (a) or (b)" "$FOUND" "$R20_WANT"
done

# =================================================================================================================
# F-8: only the adapter sets VALUE_EXCLUDE; the repo config and the environment exempt nothing
KX=$(mkkit k-f8 web 'VALUE_EXCLUDE=mock-generated/*') || exit 2
R=$(mkrepo r-f8 'VALUE_EXCLUDE=*') || exit 2
put "$R" src/a.js 'export const a = "acct-482911";' 'const i = "synid-qwertyui";' || exit 2
commit_all "$R" 'ids' || exit 2
want=$(sort <<EOF
src/a.js:1: $KC $RED
src/a.js:2: $KD $RED
EOF
)
av "$R" "$KX" full
fails_at "F-8: a repo-config VALUE_EXCLUDE=* doesn't exempt src/a.js" "risky values"
found_lines; eq "F-8: with a repo-config VALUE_EXCLUDE=*, both hits are flagged" "$FOUND" "$want"
raw=$(cd "$R" && VALUE_EXCLUDE='*' KIT_ADAPTER="$KX" "$AV" full 2>&1 </dev/null); rc=$?
decolor "$raw"; out=$DC; ALL_OUT+=$out$'\n'
fails_at "F-8: VALUE_EXCLUDE=* in the environment doesn't exempt src/a.js" "risky values"
found_lines; eq "F-8: with VALUE_EXCLUDE=* in the environment, both hits are flagged" "$FOUND" "$want"

# =================================================================================================================
# The key unset and a glob that matches nothing: the same output
KU=$(mkkit k-unset web) || exit 2
KN=$(mkkit k-nomatch web 'VALUE_EXCLUDE=no-such-dir-4471/*') || exit 2
got=$(grep -c '^VALUE_EXCLUDE=' "$KU"); eq "fixture: the unset kit has no VALUE_EXCLUDE line" "$got" 0
R=$(mkrepo r-same) || exit 2
put "$R" src/a.js 'export const a = "acct-482911";' 'const i = "synid-qwertyui";' || exit 2
put "$R" mock-generated/ids.js 'export const g = "acct-559102";' || exit 2
put "$R" src/pub.ts 'const p = process.env.MOCKPUB_ADMIN_PASSWORD;' || exit 2
commit_all "$R" 'ids' || exit 2
pat acct-559102
av "$R" "$KU" full; O_UNSET=$(norm "$out"); RC_UNSET=$rc; found_lines; F_UNSET=$FOUND
av "$R" "$KN" full; O_NOMATCH=$(norm "$out"); RC_NOMATCH=$rc; found_lines; F_NOMATCH=$FOUND
eq "unset and a glob matching nothing: the same exit" "$RC_NOMATCH" "$RC_UNSET"
eq "unset and a glob matching nothing: the same output" "$O_NOMATCH" "$O_UNSET"
eq "unset and a glob matching nothing: the same findings" "$F_NOMATCH" "$F_UNSET"
out=$F_UNSET
has "unset: mock-generated/ is scanned like any path" "^mock-generated/ids\\.js:1: $KC "

# =================================================================================================================
# In a workspace, globs are relative to each repo's root
KW=$(mkkit k-ws workspace 'CLIENT_EXPOSED_PREFIXES=MOCKPUB' 'VALUE_RULES=demo account id|acct-[0-9]{6}' \
  'VALUE_EXCLUDE=gen/*' 'VALUE_EXCLUDE=src/pkgb/keep/*') || exit 2
WS="$WORK/ws"
mkdir -p "$WS/.wskit" || exit 2
printf 'BASE_BRANCH=dev\nIDENTIFIER_PATTERNS=synid-[a-z]{8}\n' > "$WS/.wskit/kit.conf"
for p in pkga pkgb; do
  new_git "$WS/src/$p" dev || exit 2
  git -C "$WS/src/$p" checkout -q -b "feature/$p" || exit 2
done
put "$WS/src/pkga" gen/a.js 'export const a = "acct-482911";' 'const i = "synid-qwertyui";' || exit 2
commit_all "$WS/src/pkga" 'generated ids' || exit 2
put "$WS/src/pkgb" gen/b.js 'export const b = "acct-482911";' || exit 2
put "$WS/src/pkgb" keep/k.js 'export const k = "acct-731025";' || exit 2
put "$WS/src/pkgb" src/b.js 'const i = "synid-qwertyui";' || exit 2
commit_all "$WS/src/pkgb" 'ids' || exit 2
av "$WS" "$KW" full
fails_at "workspace: pkgb's hits fail full" "src/pkgb: risky values"
hasnt "workspace: pkga, whose only hits are under its gen/, doesn't fail" 'FAIL — at "src/pkga: '
has "workspace: pkga's value step passes (its gen/ is exempt)" '^▶ src/pkga: risky values in added lines ok'
found_lines
want=$(sort <<EOF
keep/k.js:1: $KC $RED
src/b.js:1: $KD $RED
EOF
)
eq "workspace: gen/* exempts pkgb's gen/, and src/pkgb/keep/* (workspace-relative) exempts nothing" "$FOUND" "$want"

# =================================================================================================================
# No value appears in any output or log
hit=$(grep -oF -f "$PATS" <<<"$ALL_OUT")
out=$hit; eq "no value appears in any run's output" "$hit" ""
hit=$(grep -rlF -f "$PATS" "$WORK"/r-*/.agent "$WS/.agent" "$WS"/src/*/.agent 2>/dev/null)
out=$hit; eq "no value appears in any log or file under .agent/" "$hit" ""

finish
