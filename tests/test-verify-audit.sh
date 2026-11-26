#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub, module and snippet bodies are literal text: nothing may expand when they're written
# Value scans on added lines, redaction and audit (core-verify T15: R29, R30, R33, R10; design.md "Scanners" and
# "diff, audit, paths, formal, e2e"). Driver runs call the core's driver by path ("$CORE/bin/agent-verify") in scratch
# git repos under $WORK, with case kits copied from the web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines
# dropped, plan.md "Pin the mock lines you depend on") and then given exactly the lines each case needs. The mock's own
# value keys stay: CLIENT_EXPOSED_PREFIXES=MOCKPUB, VALUE_RULES=demo account id|acct-[0-9]{6}, VALUE_ALLOW=acct-000000.
# Every repo, value and .env file here is synthetic and created under $WORK at test time; semgrep and gitleaks are
# stubs in $WORK/bin, and nothing reaches the network.
#
# The interface this pins (ported from the web kit's lib/vlib/common.sh value_hits, values_new, mode_audit and
# audit_values, "as today" in design.md):
#   - av_value_hits (lib/verify/scan.sh): reads "path<TAB>line<TAB>text" lines on stdin and prints, for each flagged
#     line, exactly one "path:line: <kind> (value redacted)", first match wins, in R29's order. It needs only the
#     sourced libraries, ROOT, the adapter and the loaded repo config (av_load_config): it builds its own patterns, and
#     itself skips paths under .agent/ and VENDORED_PATHS. The kinds, pinned from the web kit:
#       (a) basename ^\.env($|\.) and not .example/.sample/.template:
#           "real .env file that git would commit (add it to .gitignore)"
#       (b) <prefix>_[A-Z0-9_]*(SECRET|PRIVATE|SERVICE_ROLE|PASSWORD) for a CLIENT_EXPOSED_PREFIXES prefix:
#           "secret-looking name in a client-exposed env var (bundled into the browser)"
#       (c) a VALUE_RULES ERE, matched after every VALUE_ALLOW string and every FAKE_IDS word is removed: its label
#       (d) the repo's IDENTIFIER_PATTERNS ERE: "matches IDENTIFIER_PATTERNS"
#     A CLIENT_EXPOSED_PREFIXES entry not matching ^[A-Z][A-Z0-9_]*$ is a warning naming it (the check still runs with
#     the good entries). With no prefixes, or no VALUE_RULES, that check doesn't run: the core carries no defaults.
#   - full: step "risky values in added lines" over lines added since the merge-base plus new untracked files (cache
#     paths such as node_modules left out); a finding fails the run there, and its step log lists every finding.
#   - audit: step(s) that run semgrep (--json, the same packs as full: modules' rules, SCAN_RULE_PACKS, .semgrep/; no
#     baseline), or each applied module's "scan all <tsv>" when semgrep doesn't work (with a warning), then "gitleaks dir"
#     with --redact, then the tracked-file value checks. .agent/audit/findings.tsv holds "<tool>\t<rule>\t<file>\t<line>"
#     rows: semgrep's check_id, gitleaks' RuleID, and values env-file-tracked / public-env-secret-name.
#     .agent/audit/report.md has one row per finding with its status (NEW or accepted), tool, rule, file:line and a
#     vendored mark ("yes"). A finding is accepted when its tool, rule and file are in the baseline (the line may move).
#     It prints "AUDIT: <n> new, <k> accepted, <v> in vendored code" (vendored findings are counted in n or k as well,
#     as today), exits 0 with findings, and "--accept" makes the current findings the baseline for later runs.
#     It writes nothing outside .agent/ and never touches the verify stamp (R10).
# Cases:
#   - R29 in full: each kind, the check order, VALUE_ALLOW and FAKE_IDS, base-branch lines and vendored and cache paths
#     left out, untracked files and .env files included, the exact redacted lines, a bad prefix warning, a clean branch
#     passing with the step shown, and a kit with no value keys flagging nothing;
#   - unit cases on the sourced av_value_hits (the order, templates, exclusions, a twelve-digit number the core doesn't
#     know as anything);
#   - [PROPERTY] R30: 50 seeded secret-looking values through the sourced av_value_hits (one exact redacted line each,
#     never the value), then the same 50 through one full run and one audit run: no output, log (.agent/logs/) or report
#     (.agent/audit/) holds any of them;
#   - R33 audit: semgrep's packs and no baseline; gitleaks dir with --redact (the stub leaks without it); tracked .env
#     files and exposed names; findings.tsv and report.md; NEW against accepted, --accept, a moved line staying
#     accepted, vendored counted apart; the AUDIT: line; the modules' scan all fallback; the tree byte-for-byte
#     unchanged (git status and file hashes, .agent/ aside); R10: no stamp written, an existing one untouched.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG RUFF_SECURITY_RULES
ST="$WORK/state"
TAB=$'\t'
KA='real .env file that git would commit (add it to .gitignore)'
KB='secret-looking name in a client-exposed env var (bundled into the browser)'
KC='demo account id'
KD='matches IDENTIFIER_PATTERNS'
RED='(value redacted)'
TWELVE=$(printf '%s%s' 482913 559102)   # built at run time: no tracked file holds a twelve-digit run

# ---- Stubs ---------------------------------------------------------------------------------------------------------
# semgrep: --version answers 1.99.0; every other call is recorded in $ST/sg/. With --json (or --output/--json-output)
# it writes $ST/semgrep-results.json (else no results) to the output file, or to stdout; --error with results exits 1.
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
st="$(cd "$(dirname "$0")/.." && pwd -P)/state"
if [[ -f "$st/semgrep-broken" ]]; then echo "synthetic semgrep breakage 4417" >&2; exit 2; fi
json=0 err=0 o="" prev=""
for a in "$@"; do
  [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }
  case "$prev" in -o|--output|--json-output) o=$a ;; esac
  case "$a" in
    --json) json=1 ;;
    --json-output) json=1 ;;
    --error) err=1 ;;
    --output=*) o=${a#*=} ;;
    --json-output=*) o=${a#*=}; json=1 ;;
  esac
  prev=$a
done
mkdir -p "$st/sg"
n=0; for f in "$st/sg"/call-*.txt; do [[ -e "$f" ]] && n=$((n + 1)); done
f=$(printf '%s/sg/call-%03d.txt' "$st" "$((n + 1))")
{
  printf 'cwd\t%s\n' "$(pwd -P)"
  for a in "$@"; do
    printf 'arg\t%s\n' "$a"
    if [[ "$a" != -* && -e "$a" ]]; then printf 'abs\t%s\n' "$(realpath "$a")"; fi
  done
} > "$f"
if (( json )); then
  r='{"results":[],"errors":[]}'
  [[ -f "$st/semgrep-results.json" ]] && r=$(cat "$st/semgrep-results.json")
  if [[ -n "$o" ]]; then printf '%s\n' "$r" > "$o"; else printf '%s\n' "$r"; fi
  if (( err )) && [[ "$r" == *check_id* ]]; then exit 1; fi
fi
exit 0
EOF
# gitleaks: "version" answers 8.19.0. "git" and "dir" runs are recorded in $ST/gl/. "dir" reports each
# "<rule>\t<file>\t<line>" row of $ST/gl-findings.tsv as JSON (to --report-path, or stdout), with File joined to the
# scanned path as gitleaks does; Secret and Match hold $ST/gl-secret's text unless --redact was given. With findings
# it exits --exit-code's value (default 1).
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
st="$(cd "$(dirname "$0")/.." && pwd -P)/state"
case "${1:-}" in
  version|--version|-v) echo 8.19.0; exit 0 ;;
  git|dir) ;;
  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;
esac
sub=$1; shift
for a in "$@"; do [[ "$a" == --help || "$a" == -h ]] && { echo "Usage: gitleaks $sub [flags]"; exit 0; }; done
redact=0 rp="" ec="" target="." prev=""
for a in "$@"; do
  case "$prev" in
    --report-path|-r) rp=$a; prev=""; continue ;;
    --exit-code) ec=$a; prev=""; continue ;;
    --config|-c|--report-format|-f|--log-opts|--log-level|-l|--baseline-path|-b|--gitleaks-ignore-path|-i|--max-target-megabytes|--enable-rule|--max-decode-depth|--timeout) prev=""; continue ;;
  esac
  case "$a" in
    --redact|--redact=*) redact=1 ;;
    --report-path=*) rp=${a#*=} ;;
    --exit-code=*) ec=${a#*=} ;;
    -*) ;;
    *) target=$a ;;
  esac
  prev=$a
done
mkdir -p "$st/gl"
n=0; for f in "$st/gl"/call-*.txt; do [[ -e "$f" ]] && n=$((n + 1)); done
f=$(printf '%s/gl/call-%03d.txt' "$st" "$((n + 1))")
{ printf 'cwd\t%s\n' "$(pwd -P)"; printf 'arg\t%s\n' "$sub"; for a in "$@"; do printf 'arg\t%s\n' "$a"; done; } > "$f"
[[ "$sub" == dir ]] || exit 0
secret=$(cat "$st/gl-secret" 2>/dev/null || echo none)
(( redact )) && secret=REDACTED
found=0 json="["
if [[ -f "$st/gl-findings.tsv" ]]; then
  while IFS=$'\t' read -r rule file line; do
    [[ -n "$rule" ]] || continue
    if [[ "$target" == . || "$target" == ./ ]]; then p=$file; else p="${target%/}/$file"; fi
    (( found )) && json+=","
    json+=$(printf '{"RuleID":"%s","Description":"synthetic","File":"%s","StartLine":%s,"EndLine":%s,"Secret":"%s","Match":"key = %s"}' \
      "$rule" "$p" "$line" "$line" "$secret" "$secret")
    found=$((found + 1))
  done < "$st/gl-findings.tsv"
fi
json+="]"
if [[ -n "$rp" && "$rp" != - ]]; then printf '%s\n' "$json" > "$rp"; else printf '%s\n' "$json"; fi
if (( found )); then exit "${ec:-1}"; fi
exit 0
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
stubs() {  # stubs [semgrep-broken]: fresh stub state
  local s
  rm -rf "$ST"; mkdir -p "$ST/sg" "$ST/gl"
  for s in "$@"; do : > "$ST/$s"; done
}

# ---- The synthetic module: applies, offers one rule file, and a "scan all" fallback from $ST/scan-all.tsv ----------
cat > "$WORK/auditmod.sh" <<'EOF'
#!/usr/bin/env bash
here=$(cd "$(dirname "$0")" && pwd)
st="$(cd "$here/../../.." && pwd -P)/state"
mkdir -p "$st"; printf '%s\n' "$*" >> "$st/mod-calls"
case "${1:-} ${2:-}" in
  "detect "*) echo "auditmod: one synthetic project" ;;
  "rules "*) echo "$here/auditmod/a.yml" ;;
  "scan all")
    [[ -f "$st/scan-all.tsv" && -n "${3:-}" ]] || exit 3
    cat "$st/scan-all.tsv" >> "$3" ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$WORK/auditmod.sh"
RULE=$'rules:\n  - id: synthetic-rule\n    message: synthetic rule for tests\n    severity: WARNING\n    languages: [generic]\n    pattern: synthetic-marker-0000\n'

# ---- Kits and repos ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <drop ERE or ""> [<adapter line>...]: $WORK/kits/<name>/kit, the web mock's kit without its
  # verify lists (and without lines matching <drop>), plus the module and its rule file; prints the kit's parent dir
  local k="$WORK/kits/$1" drop=$2 d l; shift 2
  d="$k/kit"
  mkdir -p "$d/auditmod" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf.tmp" || return 2
  if [[ -n "$drop" ]]; then grep -vE "$drop" "$d/adapter.conf.tmp" > "$d/adapter.conf" || return 2
  else cp "$d/adapter.conf.tmp" "$d/adapter.conf" || return 2; fi
  rm -f "$d/adapter.conf.tmp"
  cp -p "$WORK/auditmod.sh" "$d/" || return 2
  printf '%s' "$RULE" > "$d/auditmod/a.yml"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$k"
}
REPO_CFG=('VENDORED_PATHS=third_party' 'FAKE_IDS=acct-111111 acct-222222' 'IDENTIFIER_PATTERNS=synid-[a-z]{8}')
mkbase() {  # mkbase <name>: main with the repo config and a base-branch line holding a demo id, then branch feature
  local d="$WORK/$1" l
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/third_party" || return 2
  : > "$d/.kit/mock.conf"
  for l in "${REPO_CFG[@]}"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf 'export const old = "acct-482911";\n' > "$d/src/old.js"
  printf 'export const v = 1;\n' > "$d/third_party/lib.js"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  git -C "$d" checkout -q -b feature || return 2
  printf '%s\n' "$d"
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <args...>: the core's driver in <dir>, stdin /dev/null; colours stripped in $out, exit in $rc
  local d=$1 raw; shift
  raw=$(cd "$d" && "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\n%s\n' "$d" "$*" "$out"; fi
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
has_line() {  # has_line <name> <exact line>: $out has the line (leading spaces allowed)
  local t; t=$(sed -E 's/^[[:space:]]+//' <<<"$out")
  if grep -qxF -- "$2" <<<"$t"; then ok; else bad "$1 (wanted the line: $2)"; fi
}
leaks() {  # leaks <patterns file> <text> <file or dir...>: LK lists where any pattern appears in <text> or the files
  local pats=$1 text=$2 hit; shift 2
  LK=""
  hit=$(grep -oF -f "$pats" <<<"$text")
  [[ -z "$hit" ]] || LK+="output: $hit"$'\n'
  hit=$(grep -rlF -f "$pats" "$@" 2>/dev/null)
  [[ -z "$hit" ]] || LK+="files: $hit"$'\n'
  return 0
}

# The recorded semgrep calls (as in test-verify-scan.sh)
opt_values() {  # opt_values <call file> <option ERE>: each value, in order (--opt v and --opt=v)
  awk -F'\t' -v re="^($2)\$" -v pre="^($2)=" '
    $1 != "arg" { next }
    take { print substr($0, 5); take = 0; next }
    $2 ~ re { take = 1; next }
    $2 ~ pre { v = substr($0, 5); sub(/^[^=]*=/, "", v); print v }' "$1"
}
norm_paths() {  # norm_paths <cwd>: stdin paths, made absolute against <cwd> and resolved
  local p
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    [[ "$p" == /* ]] || p="$1/$p"
    realpath -m "$p"
  done
}
call_cwd() { sed -n 's/^cwd\t//p' "$1" | head -n1; }
sg_json_call() {  # SGJ: the first recorded semgrep call with --json or a JSON output option, or empty
  local f; SGJ=""
  for f in "$ST/sg"/call-*.txt; do
    if grep -qE $'^arg\t--(json|json-output)(=|$)' "$f"; then SGJ=$f; return 0; fi
  done
}

# The sourced libraries, as bin/agent-verify sources them (the pattern of test-verify-core.sh's h.sh)
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=full; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
chmod +x "$H"

# ---- Preconditions -------------------------------------------------------------------------------------------------
if [[ -f "$CORE/lib/verify/audit.sh" ]]; then ok; else out=""; bad "lib/verify/audit.sh exists (design.md's layout)"; fi
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"
got=$(grep -cE '[0-9]{12}' "${BASH_SOURCE[0]}"); eq "this file holds no twelve-digit run" "$got" 0

# =================================================================================================================
# R29 in full: every kind, the order, VALUE_ALLOW and FAKE_IDS, exclusions, untracked files, a bad prefix
K=$(mkkit k-values "" 'CLIENT_EXPOSED_PREFIXES=bad-prefix') || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R=$(mkbase r-values) || exit 2
mkdir -p "$R/config" "$R/node_modules/dep" || exit 2
{
  printf '// synthetic account refs\n'
  printf 'export const a = "acct-482913";\n'
  printf 'export const allowed = "acct-000000";\n'
  printf 'export const fake = "acct-111111";\n'
  printf 'export const mixed = "acct-000000 acct-559102";\n'
  printf 'export const short = "acct-12345";\n'
} > "$R/src/acct.js"
{
  printf 'const id = "synid-qwertyui";\n'
  printf 'const both = "acct-731025 synid-asdfghjk";\n'
} > "$R/src/ids.js"
{
  printf 'const s = process.env.MOCKPUB_DB_SECRET;\n'
  printf 'const p = process.env.MOCKPUB_ADMIN_PASSWORD ?? "acct-640013";\n'
  printf 'const n = process.env.MOCKPUB_SITE_NAME;\n'
  printf 'const o = process.env.OTHERPUB_DB_SECRET;\n'
  printf 'const t = "account id %s";\n' "$TWELVE"
} > "$R/src/client.ts"
printf 'DEMO_COLOR=hue-zx81-synthetic\nDEMO_REF=acct-902211\n' > "$R/config/.env"
printf 'DEMO_TOKEN=changeme\n' > "$R/config/.env.example"
printf 'export const w = "acct-300001";\n' > "$R/third_party/vendor.js"
commit_all "$R" 'feature values' || exit 2
printf '\nconst u = "acct-818181";\n' > "$R/src/untracked.js"
printf 'LOCAL_KEY=loc-55-synthetic\n' > "$R/.env.local"
printf 'module.exports = "acct-424242";\n' > "$R/node_modules/dep/index.js"
printf 'export const x = "acct-515151";\n' > "$R/third_party/untracked.js"
stubs
av "$R" full
fails_at "R29: a risky value in an added line" "risky values"
no_stamp() { local o=$out; if [[ -e "$R/.agent/verify-stamp" ]]; then out="(found the stamp)"; bad "$1"; out=$o; else ok; fi; }
no_stamp "R29: a risky value writes no stamp"
has "R29(b): a bad CLIENT_EXPOSED_PREFIXES entry warns, naming it" 'CLIENT_EXPOSED_PREFIXES.*bad-prefix|bad-prefix.*CLIENT_EXPOSED_PREFIXES'
has_line "R29(c): the output shows the finding as path:line: <label> (value redacted)" "src/acct.js:2: $KC $RED"
step_log
if [[ -n "$SL" && -f "$SL" ]]; then ok; else bad "the failing step printed its log path"; fi
got=$(redacted_lines "$SL")
want=$(sort <<EOF
src/acct.js:2: $KC $RED
src/acct.js:5: $KC $RED
src/ids.js:1: $KD $RED
src/ids.js:2: $KC $RED
src/client.ts:1: $KB $RED
src/client.ts:2: $KB $RED
config/.env:1: $KA $RED
config/.env:2: $KA $RED
src/untracked.js:2: $KC $RED
.env.local:1: $KA $RED
EOF
)
eq "R29: exactly these findings, in R29's order (a .env line is (a), a name beats a value, a value beats IDENTIFIER_PATTERNS)" "$got" "$want"
printf '%s\n' acct-482913 acct-559102 synid-qwertyui acct-731025 synid-asdfghjk MOCKPUB_DB_SECRET \
  MOCKPUB_ADMIN_PASSWORD acct-640013 hue-zx81-synthetic acct-902211 acct-818181 loc-55-synthetic > "$WORK/pats-values"
leaks "$WORK/pats-values" "$out" "$R/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R30: no matched value in the output or under .agent/"; fi

# A clean branch: allowed, fake and short ids, a prefix the kit doesn't name, a base-branch line, vendored and cache
# files, a template and a twelve-digit number all pass; the step still runs and shows
R=$(mkbase r-clean) || exit 2
mkdir -p "$R/node_modules/dep" "$R/config" || exit 2
{
  printf 'export const allowed = "acct-000000";\n'
  printf 'export const fakes = ["acct-111111", "acct-222222"];\n'
  printf 'export const short = "acct-12345";\n'
  printf 'const o = process.env.OTHERPUB_DB_SECRET;\n'
  printf 'const n = process.env.MOCKPUB_SITE_NAME;\n'
  printf 'const t = "account id %s";\n' "$TWELVE"
} > "$R/src/clean.js"
printf 'DEMO_TOKEN=changeme\n' > "$R/config/.env.example"
printf 'export const w = "acct-300001";\n' > "$R/third_party/vendor.js"
commit_all "$R" 'clean feature' || exit 2
printf 'module.exports = "acct-424242";\n' > "$R/node_modules/dep/index.js"
stubs
av "$R" full
code "R29: a clean branch: exit 0" 0
has "R29: a clean branch: PASS" 'VERIFY full: PASS'
has "R29: the value step runs and shows" 'risky values in added lines'
hasnt "R29: a clean branch has no findings" 'value redacted'

# A kit with no value keys: the checks that need them don't run (the core carries no defaults)
K=$(mkkit k-nokeys '^(CLIENT_EXPOSED_PREFIXES|VALUE_RULES|VALUE_ALLOW)=') || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R=$(mkbase r-nokeys) || exit 2
{
  printf 'const s = process.env.MOCKPUB_DB_SECRET;\n'
  printf 'const p = process.env.%s;\n' "PUBLIC_DB_""SECRET"  # built at runtime: a kit flagging PUBLIC must not flag this file
  printf 'export const a = "acct-482913";\n'
} > "$R/src/nokeys.js"
commit_all "$R" 'no keys' || exit 2
stubs
av "$R" full
code "R29: no CLIENT_EXPOSED_PREFIXES and no VALUE_RULES: exit 0" 0
hasnt "R29: with no value keys, nothing is flagged" 'value redacted'

# =================================================================================================================
# The sourced av_value_hits: unit cases and the [PROPERTY] R30 cases, in one harness run
K=$(mkkit k-unit "") || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
HR="$WORK/h-values"
new_git "$HR" main || exit 2
mkdir -p "$HR/.kit" "$HR/res" || exit 2
for l in "${REPO_CFG[@]}"; do printf '%s\n' "$l" >> "$HR/.kit/mock.conf"; done
CASES="$HR/cases.tsv"; : > "$CASES"
declare -A WANT=()
addcase() {  # addcase <id> <path> <line> <text> <expected line or "">
  printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >> "$CASES"; WANT[$1]=$5
}
addcase u-agent .agent/notes.txt 3 'ref acct-482913' ''
addcase u-vend third_party/lib.js 7 'ref acct-482913' ''
addcase u-vend2 third_party/sub/a.js 1 'acct-482913' ''
addcase u-allow src/a.js 1 'const a = "acct-000000";' ''
addcase u-fake src/a.js 2 'acct-111111 and acct-222222' ''
addcase u-mixed src/a.js 3 'acct-000000 acct-559102' "src/a.js:3: $KC $RED"
addcase u-envfirst .env.production 4 'MOCKPUB_DB_SECRET=acct-482913' ".env.production:4: $KA $RED"
addcase u-envdir apps/web/.env 2 'X=1' "apps/web/.env:2: $KA $RED"
addcase u-template .env.example 1 'MOCKPUB_DB_SECRET=' ".env.example:1: $KB $RED"
addcase u-sample config/.env.sample 1 'DEMO=acct-000000' ''
addcase u-tmpl config/.env.template 1 'DEMO=x' ''
addcase u-namefirst src/b.ts 9 'process.env.MOCKPUB_ADMIN_PASSWORD || "acct-640013"' "src/b.ts:9: $KB $RED"
addcase u-private src/b.ts 10 'MOCKPUB_KEY_PRIVATE' "src/b.ts:10: $KB $RED"
addcase u-role src/b.ts 11 'MOCKPUB_SERVICE_ROLE_KEY' "src/b.ts:11: $KB $RED"
addcase u-valuefirst src/c.js 2 '"acct-731025 synid-asdfghjk"' "src/c.js:2: $KC $RED"
addcase u-ident src/d.js 5 'synid-qwertyui' "src/d.js:5: $KD $RED"
addcase u-noprefix src/e.js 1 'process.env.OTHERPUB_DB_SECRET' ''
addcase u-twelve src/f.js 1 "account id $TWELVE" ''
addcase u-plain src/g.js 1 'const x = 1;' ''

# [PROPERTY] R30: 50 seeded values, one of the four kinds each, in seeded surroundings
RANDOM=4242
LOWER=abcdefghijklmnopqrstuvwxyz UPPER=ABCDEFGHIJKLMNOPQRSTUVWXYZ ALNUM=abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789
rstr() { local a=$1 n=$2 s="" i; for ((i = 0; i < n; i++)); do s+=${a:RANDOM%${#a}:1}; done; RS=$s; }  # sets RS
racct() {  # sets RA: a demo id that VALUE_ALLOW and FAKE_IDS don't cover
  local n
  while :; do
    n=$(( (RANDOM * 32768 + RANDOM) % 900000 + 100000 ))
    case $n in 111111|222222) continue ;; esac
    break
  done
  RA="acct-$n"
}
ENVSUF=("" .local .development .test .production .staging) ENVDIR=("" config/ apps/web/) SWORD=(SECRET PRIVATE SERVICE_ROLE PASSWORD)
: > "$WORK/pats-prop"
declare -a P_PATH=() P_TEXT=() P_KIND=()
for ((i = 1; i <= 50; i++)); do
  ln=$((RANDOM % 900 + 1))
  case $((i % 4)) in
    0) path="${ENVDIR[RANDOM % 3]}.env${ENVSUF[RANDOM % 6]}"; rstr "$ALNUM" 20; val="envv-$RS"; text="KEY_$i=$val"; kind=$KA ;;
    1) rstr "$UPPER" 8; val="MOCKPUB_${RS}_${SWORD[RANDOM % 4]}"; rstr "$ALNUM" 12
       case $((RANDOM % 3)) in
         0) text="const v = process.env.$val;" ;;
         1) text="$val=\"sv-$RS\"" ;;
         *) text="  define('$val', 1)" ;;
       esac
       printf '%s\n' "sv-$RS" >> "$WORK/pats-prop"
       path="src/p$i.ts"; kind=$KB ;;
    2) racct; val=$RA
       case $((RANDOM % 5)) in
         0) text="const id = \"$val\";" ;;
         1) text="# see $val for details" ;;
         2) text="url: https://example.invalid/a?ref=$val&x=1" ;;
         3) text="[\"$val\", \"acct-000000\"]" ;;
         *) text="acct-111111 $val" ;;
       esac
       path="lib/p$i.js"; kind=$KC ;;
    *) rstr "$LOWER" 8; val="synid-$RS"
       case $((RANDOM % 3)) in
         0) text="id: $val" ;;
         1) text="const k = '$val';" ;;
         *) text="$val" ;;
       esac
       path="pkg/p$i.py"; kind=$KD ;;
  esac
  P_PATH[i]=$path; P_TEXT[i]=$text; P_KIND[i]=$kind
  printf '%s\n' "$val" >> "$WORK/pats-prop"
  addcase "p$i" "$path" "$ln" "$text" "$path:$ln: $kind $RED"
done

cat > "$HR/snip.sh" <<'EOF'
declare -F av_value_hits >/dev/null || { echo "NO-FUNCTION: av_value_hits isn't defined by lib/verify/*.sh"; exit 3; }
av_load_config "$ROOT"
SKIP=" ${SKIP:-} ${AGENT_VERIFY_SKIP:-} "
while IFS=$'\t' read -r -u 3 h_id h_p h_l h_t; do
  printf '%s\t%s\t%s\n' "$h_p" "$h_l" "$h_t" | av_value_hits > "$ROOT/res/$h_id.out" 2>&1
  echo "$?" > "$ROOT/res/$h_id.rc"
done 3< "$ROOT/cases.tsv"
echo HARNESS-DONE
EOF
raw=$(bash "$H" "$HR" "$HR/snip.sh" 2>&1 </dev/null); rc=$?
decolor "$raw"; HOUT=$DC; out=$HOUT
if (( SHOW )); then printf '\n$ h.sh %s\n%s\n' "$HR" "$out"; fi
code "the sourced av_value_hits runs over every case" 0
has "the harness ran to the end" 'HARNESS-DONE'
nbad=0; nprop=0
for id in "${!WANT[@]}"; do
  got=$(redacted_lines "$HR/res/$id.out")
  grc=$(cat "$HR/res/$id.rc" 2>/dev/null)
  if [[ "$got" == "${WANT[$id]}" && "$grc" == 0 ]]; then continue; fi
  nbad=$((nbad + 1))
  if (( nbad <= 5 )); then
    out="input: $(grep -E "^$id$TAB" "$CASES")"$'\n'"got: $got (exit $grc)"$'\n'"wanted: ${WANT[$id]}"$'\n'"$(cat "$HR/res/$id.out" 2>/dev/null)"
    bad "av_value_hits case $id: one exact redacted line (or none), exit 0"
  fi
done
if (( nbad == 0 )); then ok; elif (( nbad > 5 )); then out=""; bad "av_value_hits: $nbad cases wrong in all (first 5 shown)"; fi
for id in "${!WANT[@]}"; do [[ "$id" == p* ]] && nprop=$((nprop + 1)); done
eq "[PROPERTY] R30 ran 50 seeded cases" "$nprop" 50
leaks "$WORK/pats-prop" "$HOUT" "$HR/res" "$HR/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "[PROPERTY] R30: no seeded value appears in av_value_hits' output or the logs"; fi

# [PROPERTY] R30 through the command: the same 50 lines in one repo (cases 1-30 committed, 31-50 untracked under
# new/), one full run and one audit run; no output, log or report holds any value
K=$(mkkit k-prop "") || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R=$(mkbase r-prop) || exit 2
declare -a P_FILE=() P_LN=()
for ((i = 1; i <= 50; i++)); do
  f=${P_PATH[i]}
  (( i > 30 )) && f="new/$f"
  mkdir -p "$(dirname "$R/$f")" || exit 2
  printf '%s\n' "${P_TEXT[i]}" >> "$R/$f"
  P_FILE[i]=$f; P_LN[i]=$(wc -l < "$R/$f")
  (( i == 30 )) && { commit_all "$R" 'seeded values' || exit 2; }
done
stubs
av "$R" full; FULL_OUT=$out
fails_at "[PROPERTY] R30: the seeded values fail full" "risky values"
step_log
got=$(redacted_lines "$SL")
nfmt=$(grep -cvE '^[^[:space:]]+:[0-9]+: .+ \(value redacted\)$' <<<"$got")
[[ -n "$got" ]] || nfmt=1
eq "[PROPERTY] R30: every finding is path:line: <kind> (value redacted)" "$nfmt" 0
nmiss=0; miss=""
for ((i = 1; i <= 50; i++)); do
  f=${P_FILE[i]}
  found=0
  while IFS= read -r l; do
    if [[ "${P_KIND[i]}" == "$KA" ]]; then   # a .env file: any line of it, as (a)
      [[ "$l" == "$f:"[0-9]*": $KA $RED" ]] && { found=1; break; }
    else
      [[ "$l" == "$f:${P_LN[i]}: ${P_KIND[i]} $RED" ]] && { found=1; break; }
    fi
  done <<<"$got"
  (( found )) && continue
  nmiss=$((nmiss + 1)); miss+="$f:${P_LN[i]} (${P_KIND[i]})"$'\n'
done
out=$miss; eq "[PROPERTY] R30: each seeded value is flagged at its path (and line)" "$nmiss" 0
av "$R" audit
code "[PROPERTY] R30: audit over the seeded repo: exit 0" 0
leaks "$WORK/pats-prop" "$FULL_OUT"$'\n'"$out" "$R/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "[PROPERTY] R30: no seeded value in any output, log (.agent/logs/) or report (.agent/audit/)"; fi
got=$(cut -f2 "$R/.agent/audit/findings.tsv" 2>/dev/null | sort -u); out=$got
has "R33: the seeded repo's tracked .env files are audit findings" '^env-file-tracked$'
has "R33: the seeded repo's exposed names are audit findings" '^public-env-secret-name$'

# =================================================================================================================
# R33 audit: semgrep, gitleaks dir, tracked .env files and exposed names; NEW, --accept, vendored; read-only; R10
K=$(mkkit k-audit "" 'VERIFY_STACKS=@KIT@/kit/auditmod.sh') || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R="$WORK/r-audit"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/src" "$R/third_party" "$R/config" "$R/.semgrep" || exit 2
printf 'VENDORED_PATHS=third_party\n' > "$R/.kit/mock.conf"
printf '%s' "$RULE" > "$R/.semgrep/repo.yml"
printf 'export const a = 1;\nexport const b = 2;\n' > "$R/src/app.js"
printf 'export const v = 1;\n' > "$R/third_party/lib.js"
printf 'one\ntwo\nkey = "x"\nfour\n' > "$R/src/keys.js"
printf 'one\nkey = "y"\n' > "$R/src/new-keys.js"
printf 'DEMO_COLOR=envval-31d7-synthetic\n' > "$R/config/.env"
printf 'DEMO_TOKEN=changeme\n' > "$R/config/.env.example"
printf '// exposed\nconst k = process.env.MOCKPUB_API_SECRET;\n' > "$R/src/public.ts"
printf 'const o = process.env.OTHERPUB_API_SECRET;\n' > "$R/src/other.ts"
commit_all "$R" 'audit fixture' || exit 2
printf 'untracked = 1\n' > "$R/src/scratch.txt"   # an untracked file, so the tree check covers one
touch -d @1700000000 "$R/src/app.js" || exit 2
SGR='{"results":[{"check_id":"synthetic-rule-4471","path":"src/app.js","start":{"line":2,"col":1},"end":{"line":2,"col":9},"extra":{"message":"synthetic","lines":"sgmatch-7c1e-synthetic","severity":"WARNING"}},{"check_id":"synthetic-rule-4471","path":"third_party/lib.js","start":{"line":1,"col":1},"end":{"line":1,"col":9},"extra":{"message":"synthetic","lines":"sgmatch-7c1e-synthetic","severity":"WARNING"}}],"errors":[]}'
audit_stubs() {  # audit_stubs <gitleaks findings, one "rule\tfile\tline" a line>
  stubs
  printf '%s\n' "$SGR" > "$ST/semgrep-results.json"
  printf '%s\n' "$1" > "$ST/gl-findings.tsv"
  printf 'glsecret-55aa-synthetic\n' > "$ST/gl-secret"
}
snap() {  # SNAP: HEAD, git status, and every file's hash, mode and mtime outside .git and .agent
  local d=$1 h p l
  h=$(git -C "$d" rev-parse HEAD)
  p=$(git -C "$d" status --porcelain --untracked-files=all)
  p=$(grep -vE '^.. \.agent/' <<<"$p")
  l=$(cd "$d" && find . \( -path ./.git -o -path ./.agent \) -prune -o -type f -printf '%p %m %T@\n' | sort)
  l+=$'\n'$(cd "$d" && find . \( -path ./.git -o -path ./.agent \) -prune -o -type f -print0 | sort -z | xargs -0 sha256sum)
  SNAP="$h"$'\n'"$p"$'\n'"$l"
}
printf '%s\n' sgmatch-7c1e-synthetic glsecret-55aa-synthetic envval-31d7-synthetic > "$WORK/pats-audit"
AF="$R/.agent/audit/findings.tsv" AR="$R/.agent/audit/report.md"
report_row() { grep -F "$1" "$AR" 2>/dev/null | head -n1; }  # report_row <file:line>

snap "$R"; SNAP0=$SNAP
audit_stubs "generic-api-key${TAB}src/keys.js${TAB}3"
av "$R" audit; A1=$out
code "R33: audit with findings: exit 0" 0
has "R33: audit: VERIFY audit: PASS" 'VERIFY audit: PASS'
has "R33: the AUDIT: line, every finding new, the vendored one counted apart" 'AUDIT: 5 new, 0 accepted, 1 in vendored code'
got=$(sort "$AF" 2>/dev/null)
want=$(sort <<EOF
semgrep${TAB}synthetic-rule-4471${TAB}src/app.js${TAB}2
semgrep${TAB}synthetic-rule-4471${TAB}third_party/lib.js${TAB}1
gitleaks${TAB}generic-api-key${TAB}src/keys.js${TAB}3
values${TAB}env-file-tracked${TAB}config/.env${TAB}1
values${TAB}public-env-secret-name${TAB}src/public.ts${TAB}2
EOF
)
eq "R33: findings.tsv rows: semgrep, gitleaks dir, the tracked .env file and the exposed name (not the template, not another prefix)" "$got" "$want"
if [[ -s "$AR" ]]; then ok; else out=""; bad "R33: report.md is written"; fi
row=$(report_row 'src/keys.js:3'); out=$row
has "R33: report.md: a new finding's row says NEW" 'NEW'
has "R33: report.md: the row names the tool and rule" 'gitleaks.*generic-api-key'
row=$(report_row 'third_party/lib.js:1'); out=$row
has "R33: report.md: the vendored finding is marked" 'yes'
for fl in src/app.js:2 config/.env:1 src/public.ts:2; do
  row=$(report_row "$fl"); out=$row; has "R33: report.md has a NEW row for $fl" 'NEW'
done
SGJ=""; sg_json_call
if [[ -n "$SGJ" ]]; then ok; else out=$(cat "$ST"/sg/* 2>/dev/null); bad "R33: audit runs semgrep with JSON output"; fi
if [[ -n "$SGJ" ]]; then
  got=$(opt_values "$SGJ" '--config|-c|-f' | norm_paths "$(call_cwd "$SGJ")")
  want=$(printf '%s\n' "$K/kit/auditmod/a.yml" "$K/kit/rules.yml" "$R/.semgrep" | norm_paths /)
  eq "R33: audit's semgrep packs: the applied module's rules, SCAN_RULE_PACKS, then the repo's .semgrep/" "$got" "$want"
  if grep -qE $'^arg\t--baseline-commit' "$SGJ"; then out=$(cat "$SGJ"); bad "R33: audit scans the whole repo (no --baseline-commit)"; else ok; fi
fi
got=$(cat "$ST"/gl/call-*.txt 2>/dev/null); out=$got
has "R33: audit runs gitleaks dir (files, not history)" $'^arg\tdir$'
has "R33: audit's gitleaks redacts (--redact)" $'^arg\t--redact(=.*)?$'
got=$(cat "$ST/mod-calls" 2>/dev/null); out=$got
hasnt "R33: with semgrep working, no module's scan all runs" '^scan all'
leaks "$WORK/pats-audit" "$A1" "$AF" "$AR"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R30: the audit's output, findings.tsv and report.md show no matched text"; fi
av "$R" audit; A2=$out
has "R33: a second audit, nothing accepted yet: the same counts" 'AUDIT: 5 new, 0 accepted, 1 in vendored code'
printf 'glsecret-55aa-synthetic\nenvval-31d7-synthetic\n' > "$WORK/pats-redact"
leaks "$WORK/pats-redact" "$A2" "$R/.agent"
if [[ -z "$LK" ]]; then ok; else out=$LK; bad "R30: no gitleaks secret or .env value anywhere under .agent/ (logs included)"; fi
snap "$R"; eq "R33: audit leaves the tree unchanged (git status, file hashes, modes, mtimes)" "$SNAP" "$SNAP0"
if [[ -e "$R/.agent/verify-stamp" ]]; then out=""; bad "R10: audit writes no stamp"; else ok; fi

# --accept: the current findings become the baseline
audit_stubs "generic-api-key${TAB}src/keys.js${TAB}3"
av "$R" audit --accept
code "R33: audit --accept: exit 0" 0
has "R33: audit --accept prints the AUDIT: line" 'AUDIT: [0-9]+ new, [0-9]+ accepted, 1 in vendored code'
snap "$R"; eq "R33: audit --accept leaves the tree unchanged" "$SNAP" "$SNAP0"

# A stamp from an earlier run: audit never touches it (R10)
printf 'synthetic-stamp-0425\n' > "$R/.agent/verify-stamp"
touch -d @1700000000 "$R/.agent/verify-stamp" || exit 2
STAMP0=$(sha256sum < "$R/.agent/verify-stamp")$(stat -c %Y "$R/.agent/verify-stamp")
audit_stubs "generic-api-key${TAB}src/keys.js${TAB}3"
av "$R" audit
code "R33: audit after --accept: exit 0" 0
has "R33: after --accept, every finding is accepted" 'AUDIT: 0 new, 5 accepted, 1 in vendored code'
got=$(grep -c 'NEW' "$AR" 2>/dev/null); eq "R33: after --accept, report.md has no NEW row" "${got:-0}" 0
row=$(report_row 'src/keys.js:3'); out=$row; has "R33: report.md: an accepted finding's row says accepted" 'accepted'

# One new finding, and an accepted one whose line moved
audit_stubs "generic-api-key${TAB}src/keys.js${TAB}4"$'\n'"generic-api-key${TAB}src/new-keys.js${TAB}2"
av "$R" audit
code "R33: audit with one new finding: exit 0" 0
has "R33: NEW against accepted (a moved line stays accepted)" 'AUDIT: 1 new, 5 accepted, 1 in vendored code'
row=$(report_row 'src/new-keys.js:2'); out=$row; has "R33: report.md: the new finding is NEW" 'NEW'
row=$(report_row 'src/keys.js:4'); out=$row; has "R33: report.md: the moved finding stays accepted" 'accepted'
row=$(report_row 'third_party/lib.js:1'); out=$row; has "R33: report.md: the accepted vendored finding is still marked" 'yes'
got=$(sha256sum < "$R/.agent/verify-stamp")$(stat -c %Y "$R/.agent/verify-stamp")
eq "R10: audit leaves an existing stamp untouched (content and mtime)" "$got" "$STAMP0"
snap "$R"; eq "R33: the tree is still unchanged after every audit" "$SNAP" "$SNAP0"

# semgrep doesn't work: each applied module's scan all fills in, with a warning
R="$WORK/r-audit-fb"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/src" || exit 2
printf 'VENDORED_PATHS=third_party\n' > "$R/.kit/mock.conf"
printf 'export const a = 1;\n' > "$R/src/app.js"
commit_all "$R" 'fallback fixture' || exit 2
stubs semgrep-broken
printf 'auditmod\tfb-rule-5150\tsrc/app.js\t1\n' > "$ST/scan-all.tsv"
snap "$R"; SNAP0=$SNAP
av "$R" audit
code "R33: audit with semgrep broken and a module fallback: exit 0" 0
has "R33: the fallback is announced: semgrep isn't working" "semgrep (isn.t working|is not working|not used|doesn.t work)"
has "R33: the fallback's finding is counted" 'AUDIT: 1 new, 0 accepted, 0 in vendored code'
got=$(cat "$ST/mod-calls" 2>/dev/null); out=$got
has "R33: the applied module's scan all ran" '^scan all '
got=$(cat "$R/.agent/audit/findings.tsv" 2>/dev/null); out=$got
has "R33: the module's rows land in findings.tsv" "^auditmod${TAB}fb-rule-5150${TAB}src/app.js${TAB}1\$"
snap "$R"; eq "R33: the fallback audit leaves the tree unchanged" "$SNAP" "$SNAP0"

finish
