#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub and module bodies are literal text: nothing may expand when they're written
# The code scanner, gitleaks and ENV_FALLBACK_FROM (core-verify T14: R26, R27, R28, R31; design.md "Scanners"). Driver
# runs call the core's driver by path ("$CORE/bin/agent-verify"), in scratch git repos under $WORK, with case kits
# copied from the web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, plan.md "Pin the mock lines
# you depend on") and then given exactly the lines each case needs. The mock's own SCAN_RULE_PACKS line
# (@KIT@/kit/rules.yml) stays: it is the first pack entry the cases expect. Nothing reaches the network: semgrep and
# gitleaks are stubs in $WORK/bin, ahead of any real one, and every repo, value and template here is synthetic.
#   - the stub semgrep records each call (cwd, every argument, and the resolved path of each argument that exists) in
#     $WORK/state/sg/; "semgrep --version" answers 1.99.0, or every call fails with $WORK/state/semgrep-broken;
#   - the stub gitleaks answers "version" with $WORK/state/gitleaks-version; with $WORK/state/gitleaks-old it has no
#     "git" or "dir" subcommand (as before 8.19). Each "git"/"dir" run is recorded in $WORK/state/gl/, with the
#     contents of its --config file;
#   - two synthetic modules: scanmod applies (detect 0), prints two rule files for "rules", and answers "scan new" from
#     $AV_ROOT/.scanmod/scan-new (exit 3, "no fallback", when that file is absent); offmod never applies (detect 1),
#     and its rules and fallback must never be used. Both log their calls in $AV_ROOT/.scanmod/.
# Cases:
#   - R26 pack order in "full": each applied module's rules, then SCAN_RULE_PACKS in order, then the repo's .semgrep/
#     (when it exists); a missing pack fails at "rule packs exist"; findings only new since the merge-base (the
#     merge-base commit is semgrep's --baseline-commit, not the base branch's tip), plus every finding in new
#     untracked files (named to semgrep, without a baseline, vendored and cache paths left out); VENDORED_PATHS and
#     the core's excludes go to semgrep as --exclude; a finding fails the run and writes no stamp;
#   - R27 semgrep broken: each applied module's "scan new" runs, with a warning that semgrep isn't working and its
#     rules didn't run; with no fallback, FAIL at "code scanner works" with semgrep's probe line and the install hint;
#     semgrep in SKIP shows "SKIPPED BY CONFIG: semgrep" (a scanner never silently doesn't run), and doesn't fail;
#   - R28 gitleaks: older than 8.19 fails at "gitleaks works" with the hint; in SKIP it shows SKIPPED BY CONFIG and
#     doesn't run; otherwise "gitleaks git" over <base>..HEAD with --redact and a config that extends the default
#     rules and allowlists the core's excludes and VENDORED_PATHS; no branch commits, no gitleaks run;
#   - R31 ENV_FALLBACK_FROM (in "fast", through EXTRA_FAST_CMD's environment): a template beside a hidden .env (a
#     symlink to /dev/null, so not a regular file) or beside no file is exported; a template beside a regular file
#     isn't, and that file is never read; a variable set in the shell or the repo config is never overridden; an
#     entry that isn't .example/.sample/.template is refused with a warning naming it, and never read.
#   The real file beside a template is the template's path without its last suffix (the web kit's rule, pinned here:
#   .env.example -> .env, config/app.env.sample -> config/app.env).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS ENV_FALLBACK_FROM IDENTIFIER_PATTERNS FAKE_IDS GITLEAKS_CONFIG RUFF_SECURITY_RULES \
  DEMO_FB_A DEMO_FB_B DEMO_FB_C DEMO_FB_SET DEMO_FB_CFG DEMO_FB_WEB DEMO_FB_APP DEMO_FB_REALAPP DEMO_FB_REFUSED
ST="$WORK/state"
MARKS="$WORK/marks"; mkdir -p "$MARKS"

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
st="$(cd "$(dirname "$0")/.." && pwd -P)/state"
if [[ -f "$st/semgrep-broken" ]]; then echo "synthetic semgrep breakage 4417" >&2; exit 2; fi
for a in "$@"; do [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }; done
mkdir -p "$st/sg"
n=0; for f in "$st/sg"/call-*.txt; do [[ -e "$f" ]] && n=$((n + 1)); done
f=$(printf '%s/sg/call-%03d.txt' "$st" "$((n + 1))")
base=0
{
  printf 'cwd\t%s\n' "$(pwd -P)"
  for a in "$@"; do
    printf 'arg\t%s\n' "$a"
    [[ "$a" == --baseline-commit* ]] && base=1
    if [[ "$a" != -* && -e "$a" ]]; then printf 'abs\t%s\n' "$(realpath "$a")"; fi
  done
} > "$f"
if (( base )) && [[ -f "$st/semgrep-finding" ]]; then
  echo "src/feature.js:1: synthetic-rule-6620 a demo finding"; exit 1
fi
exit 0
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
st="$(cd "$(dirname "$0")/.." && pwd -P)/state"
v=$(cat "$st/gitleaks-version" 2>/dev/null || echo 8.19.0)
old=0; [[ -f "$st/gitleaks-old" ]] && old=1
case "${1:-}" in
  version|--version|-v) echo "$v"; exit 0 ;;
  git|dir)
    if (( old )); then echo "Error: unknown command \"$1\" for \"gitleaks\"" >&2; exit 1; fi
    for a in "$@"; do [[ "$a" == --help || "$a" == -h ]] && { echo "Usage: gitleaks $1 [flags]"; exit 0; }; done
    mkdir -p "$st/gl"
    n=0; for f in "$st/gl"/call-*.txt; do [[ -e "$f" ]] && n=$((n + 1)); done
    f=$(printf '%s/gl/call-%03d.txt' "$st" "$((n + 1))")
    cfg=${GITLEAKS_CONFIG:-}; prev=""
    {
      printf 'cwd\t%s\n' "$(pwd -P)"
      for a in "$@"; do
        printf 'arg\t%s\n' "$a"
        case "$prev" in --config|-c) cfg=$a ;; esac
        [[ "$a" == --config=* ]] && cfg=${a#--config=}
        prev=$a
      done
      if [[ -n "$cfg" && -f "$cfg" ]]; then sed 's/^/cfg\t/' "$cfg"; fi
    } > "$f"
    exit 0 ;;
  *) echo "Error: unknown command \"${1:-}\" for \"gitleaks\"" >&2; exit 1 ;;
esac
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
for t in claude node make; do  # the mocks' REQUIRED_TOOLS
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
stubs() {  # stubs [semgrep-broken] [semgrep-finding] [gitleaks-old]: fresh stub state, a good gitleaks by default
  local s
  rm -rf "$ST"; mkdir -p "$ST/sg" "$ST/gl"
  echo 8.19.0 > "$ST/gitleaks-version"
  for s in "$@"; do
    case $s in
      gitleaks-old) echo 8.18.4 > "$ST/gitleaks-version"; : > "$ST/gitleaks-old" ;;
      *) : > "$ST/$s" ;;
    esac
  done
}

# ---- The synthetic modules -----------------------------------------------------------------------------------------
cat > "$WORK/scanmod.sh" <<'EOF'
#!/usr/bin/env bash
# scanmod: applies, offers rules and a fallback scan; answers from <root>/.scanmod/ and logs each call there.
s="${AV_ROOT:-$PWD}/.scanmod"; mkdir -p "$s"
printf '%s\n' "$*" >> "$s/calls-scanmod"
here=$(cd "$(dirname "$0")" && pwd)
case "${1:-} ${2:-}" in
  "detect "*) echo "scanmod: one synthetic project" ;;
  "rules "*) printf '%s\n' "$here/scanmod/a.yml" "$here/scanmod/b.yml" ;;
  "scan new")
    [[ -f "$s/scan-new" ]] || exit 3
    cat "$s/scan-new"
    if [[ -f "$s/exit-scan-new" ]]; then exit "$(head -n1 "$s/exit-scan-new")"; fi
    exit 0 ;;
  *) exit 3 ;;
esac
EOF
cat > "$WORK/offmod.sh" <<'EOF'
#!/usr/bin/env bash
# offmod: never applies here; its rules and its fallback must never be used.
s="${AV_ROOT:-$PWD}/.scanmod"; mkdir -p "$s"
printf '%s\n' "$*" >> "$s/calls-offmod"
here=$(cd "$(dirname "$0")" && pwd)
case "${1:-} ${2:-}" in
  "detect "*) exit 1 ;;
  "rules "*) echo "$here/offmod.yml" ;;
  "scan new") echo "offmod.js:1: offmod-rule-9904 must never run"; exit 1 ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$WORK/scanmod.sh" "$WORK/offmod.sh"
RULE=$'rules:\n  - id: synthetic-rule\n    message: synthetic rule for tests\n    severity: WARNING\n    languages: [generic]\n    pattern: synthetic-marker-0000\n'

# ---- Kits and repos ------------------------------------------------------------------------------------------------
STACK_LINES=('VERIFY_STACKS=@KIT@/kit/offmod.sh' 'VERIFY_STACKS=@KIT@/kit/scanmod.sh' 'SCAN_RULE_PACKS=@KIT@/kit/extra-pack')
mkkit() {  # mkkit <name> [<adapter line>...]: $WORK/kits/<name> holding kit/, the web mock's kit without its verify
  # lists, plus the two modules, their rule files, an extra pack and install hints for the scanners; prints the dir
  local k="$WORK/kits/$1" d l; shift
  d="$k/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$WORK/scanmod.sh" "$WORK/offmod.sh" "$d/" || return 2
  mkdir -p "$d/scanmod" "$d/extra-pack" || return 2
  printf '%s' "$RULE" > "$d/scanmod/a.yml"; printf '%s' "$RULE" > "$d/scanmod/b.yml"
  printf '%s' "$RULE" > "$d/extra-pack/extra.yml"; printf '%s' "$RULE" > "$d/offmod.yml"
  cat >> "$d/adapter.sh" <<'EOF'

kit_tool_hint() {  # the scanner cases' hints (this copy only)
  case "${1:-}" in
    semgrep) echo "reinstall-hint-5521 for the synthetic code scanner" ;;
    gitleaks) echo "reinstall-hint-7302 for the synthetic secret scanner" ;;
    mocktool) echo "mocktool: install it with the mock installer" ;;
    *) return 3 ;;
  esac
}
EOF
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$k"
}
mkrepo() {  # mkrepo <name> [<config line>...]: main with a fixture commit, then branch feature with one commit, then
  # one more commit on main (so the merge-base isn't main's tip), feature checked out, and three untracked files: one
  # new source file, one in a vendored path, one in node_modules. MK_SEMGREP=0 leaves out the repo's .semgrep/.
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/third_party" || return 2
  printf 'VENDORED_PATHS=third_party\n' > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.scanmod/\n' > "$d/.gitignore"
  printf 'export const a = 1;\n' > "$d/src/app.js"
  printf 'export const v = 1;\n' > "$d/third_party/lib.js"
  if [[ "${MK_SEMGREP:-1}" == 1 ]]; then mkdir -p "$d/.semgrep" && printf '%s' "$RULE" > "$d/.semgrep/repo.yml"; fi
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  git -C "$d" checkout -q -b feature || return 2
  printf 'export const f = 2;\n' > "$d/src/feature.js"
  git -C "$d" add -A && git -C "$d" commit -qm feature || return 2
  git -C "$d" checkout -q main || return 2
  mkdir -p "$d/docs" && printf '# later\n' > "$d/docs/later.md"
  git -C "$d" add -A && git -C "$d" commit -qm 'main moves on' || return 2
  git -C "$d" checkout -q feature || return 2
  mkdir -p "$d/node_modules/dep" "$d/.scanmod" || return 2
  printf 'export const n = 3;\n' > "$d/src/new.js"
  printf 'export const w = 4;\n' > "$d/third_party/new.js"
  printf 'module.exports = 5;\n' > "$d/node_modules/dep/index.js"
  printf '%s\n' "$d"
}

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
no_fail_at() {  # no_fail_at <name> <label prefix>
  fail_label
  if [[ -n "$FL" && "$FL" == "$2"* ]]; then bad "$1: must not FAIL at \"$2…\""; else ok; fi
}

# The recorded calls. A semgrep scan is a call with a config; the stub's --version answers aren't recorded.
opt_values() {  # opt_values <call file> <option ERE, e.g. --config|-c|-f>: each value, in order (--opt v and --opt=v)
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
sg_configs() { opt_values "$1" '--config|-c|-f' | norm_paths "$(call_cwd "$1")"; }   # sg_configs <call file>
sg_scans() {  # SG_SCANS: the recorded semgrep calls that name a config
  local f; SG_SCANS=()
  for f in "$ST/sg"/call-*.txt; do [[ -n "$(opt_values "$f" '--config|-c|-f')" ]] && SG_SCANS+=("$f"); done
}
sg_baseline_call() {  # SGB: the first scan call with --baseline-commit, or empty
  local f; SGB=""; sg_scans
  for f in "${SG_SCANS[@]}"; do
    if grep -qE $'^arg\t--baseline-commit(=|$)' "$f"; then SGB=$f; return 0; fi
  done
}
sg_call_naming() {  # SGN: the first scan call whose arguments resolve to <abs path>, or empty
  local f; SGN=""; sg_scans
  for f in "${SG_SCANS[@]}"; do
    if grep -qxF "abs$TAB$1" "$f"; then SGN=$f; return 0; fi
  done
}
named_anywhere() {  # named_anywhere <abs path>: 0 when any recorded semgrep call's arguments resolve to it
  local f
  for f in "$ST/sg"/call-*.txt; do grep -qxF "abs$TAB$1" "$f" && return 0; done
  return 1
}
gl_scans() { GL_SCANS=("$ST/gl"/call-*.txt); }
TAB=$'\t'
no_file() { if [[ -e "$2" ]]; then out="(found $2)"$'\n'"$out"; bad "$1"; else ok; fi; }
yes_file() { if [[ -s "$2" ]]; then ok; else out="(no $2)"$'\n'"$out"; bad "$1"; fi; }

# ---- Preconditions -------------------------------------------------------------------------------------------------
if [[ -f "$CORE/lib/verify/scan.sh" ]]; then ok; else out=""; bad "lib/verify/scan.sh exists (design.md's layout)"; fi
got=$(command -v semgrep); eq "the stub semgrep shadows any real one" "$got" "$WORK/bin/semgrep"
got=$(command -v gitleaks); eq "the stub gitleaks shadows any real one" "$got" "$WORK/bin/gitleaks"

# =================================================================================================================
# R26 and R28 together, on a clean branch: the pack order, the baseline, untracked files, excludes, then gitleaks
K=$(mkkit k-main "${STACK_LINES[@]}") || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R=$(mkrepo r-main) || exit 2
MB=$(git -C "$R" merge-base main HEAD) || exit 2
MAIN_TIP=$(git -C "$R" rev-parse main) || exit 2
if [[ "$MB" != "$MAIN_TIP" ]]; then ok; else out=""; bad "fixture: the merge-base isn't main's tip"; fi
stubs
av "$R" full
code "full, clean branch: exit 0" 0
has "full, clean branch: PASS" 'VERIFY full: PASS'
yes_file "full, clean branch: a PASS writes the stamp" "$R/.agent/verify-stamp"

sg_baseline_call
if [[ -n "$SGB" ]]; then ok; else out=$(cat "$ST"/sg/* 2>/dev/null); bad "full runs semgrep with --baseline-commit (mode_full calls the scanners)"; fi
if [[ -n "$SGB" ]]; then
  got=$(sg_configs "$SGB")
  want=$(printf '%s\n' "$K/kit/scanmod/a.yml" "$K/kit/scanmod/b.yml" "$K/kit/rules.yml" "$K/kit/extra-pack" "$R/.semgrep" | norm_paths /)
  eq "R26: configs are the applied module's rules, then SCAN_RULE_PACKS in order, then the repo's .semgrep/" "$got" "$want"
  got=$(opt_values "$SGB" '--baseline-commit')
  eq "R26: the baseline is the merge-base commit" "$got" "$MB"
  got=$(opt_values "$SGB" '--exclude'); out=$got
  has "R26: VENDORED_PATHS goes to semgrep as an --exclude" '^third_party/?$'
  has "the core's excludes go to semgrep (node_modules)" '^node_modules/?$'
  has "the core's excludes go to semgrep (.agent)" '^\.agent/?$'
  got=$(call_cwd "$SGB"); want=$(cd "$R" && pwd -P)
  eq "semgrep runs from the repo root" "$got" "$want"
fi
NEW=$(realpath -m "$R/src/new.js")
sg_call_naming "$NEW"
if [[ -n "$SGN" ]]; then ok; else out=$(cat "$ST"/sg/* 2>/dev/null); bad "R26: a new untracked file is named to semgrep"; fi
if [[ -n "$SGN" ]]; then
  if grep -qE $'^arg\t--baseline-commit(=|$)' "$SGN"; then out=$(cat "$SGN"); bad "R26: untracked files are scanned without a baseline (every finding there is new)"; else ok; fi
  got=$(sg_configs "$SGN")
  want=$(printf '%s\n' "$K/kit/scanmod/a.yml" "$K/kit/scanmod/b.yml" "$K/kit/rules.yml" "$K/kit/extra-pack" "$R/.semgrep" | norm_paths /)
  eq "R26: untracked files get the same packs, in the same order" "$got" "$want"
fi
if named_anywhere "$(realpath -m "$R/third_party/new.js")"; then out=""; bad "an untracked file in VENDORED_PATHS isn't scanned"; else ok; fi
if named_anywhere "$(realpath -m "$R/node_modules/dep/index.js")"; then out=""; bad "an untracked file under node_modules isn't scanned"; else ok; fi
got=$(sg_scans; for f in "${SG_SCANS[@]}"; do sg_configs "$f"; done)
out=$got; hasnt "R26: a module that doesn't apply gives no rules" 'offmod\.yml'
got=$(cat "$R/.scanmod/calls-offmod" 2>/dev/null); out=$got
hasnt "a module that doesn't apply is never asked for a fallback scan" '^scan'
got=$(cat "$R/.scanmod/calls-scanmod" 2>/dev/null); out=$got
hasnt "with semgrep working, no fallback scan runs" '^scan new'

gl_scans
if (( ${#GL_SCANS[@]} == 1 )); then ok; else out=$(ls "$ST/gl"); bad "R28: gitleaks runs once over the branch's commits"; fi
if (( ${#GL_SCANS[@]} )); then
  G=${GL_SCANS[0]}
  got=$(sed -n 's/^arg\t//p' "$G" | head -n1); eq "R28: gitleaks scans git history (gitleaks git)" "$got" git
  got=$(sed -n 's/^arg\t//p' "$G"); out=$got
  has "R28: values are redacted (--redact)" '^--redact(=.*)?$'
  got=$(opt_values "$G" '--log-opts'); out=$got
  if [[ "$got" =~ ^(main|refs/heads/main|$MB)\.\.HEAD$ ]]; then ok; else bad "R28: gitleaks scans <base>..HEAD, the branch's commits"; fi
  got=$(sed -n 's/^cfg\t//p' "$G"); out=$got
  has "R28: gitleaks gets a config file" '\[allowlist\]'
  has "R28: the config keeps gitleaks' default rules" 'useDefault[[:space:]]*=[[:space:]]*true'
  has "R28: the core's excludes are allowlisted (node_modules)" 'node_modules'
  has "R28: VENDORED_PATHS is allowlisted" 'third_party'
fi

# A finding new on the branch fails full, shows the finding, and writes no stamp
R=$(mkrepo r-finding) || exit 2
stubs semgrep-finding
av "$R" full
code "R26: a new semgrep finding: exit 1" 1
has "R26: a new semgrep finding: FAIL" 'VERIFY full: FAIL'
has "R26: the finding is shown" 'synthetic-rule-6620'
no_file "R26: a finding writes no stamp" "$R/.agent/verify-stamp"

# A pack that doesn't exist fails before semgrep runs: a rule set can never silently not run
K=$(mkkit k-missing "${STACK_LINES[@]}" 'SCAN_RULE_PACKS=@KIT@/kit/no-such-pack-3391') || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R=$(mkrepo r-missing) || exit 2
stubs
av "$R" full
fails_at "R26: a missing SCAN_RULE_PACKS entry" "rule packs exist"
has "R26: the missing pack is named" 'no-such-pack-3391'
sg_scans
if (( ${#SG_SCANS[@]} == 0 )); then ok; else out=$(cat "${SG_SCANS[@]}"); bad "R26: with a pack missing, semgrep doesn't run"; fi
no_file "R26: a missing pack writes no stamp" "$R/.agent/verify-stamp"

# =================================================================================================================
# R27: semgrep doesn't work
K=$(mkkit k-fallback "${STACK_LINES[@]}") || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"

# ... with the module's fallback, clean: it runs, with the warning, and the run passes
R=$(mkrepo r-fb-clean) || exit 2
: > "$R/.scanmod/scan-new"
stubs semgrep-broken
av "$R" full
code "R27: semgrep broken, fallback clean: exit 0" 0
has "R27: semgrep broken, fallback clean: PASS" 'VERIFY full: PASS'
has "R27: the warning says semgrep isn't working" "semgrep isn't working"
has "R27: the warning says semgrep's rules didn't run" "(didn.t|did not|did NOT) run"
got=$(cat "$R/.scanmod/calls-scanmod" 2>/dev/null); out=$got
has "R27: the applied module's scan new ran" '^scan new$'
got=$(cat "$R/.scanmod/calls-offmod" 2>/dev/null); out=$got
hasnt "R27: a module that doesn't apply isn't asked for its fallback" '^scan'

# ... with the module's fallback finding something: the run fails and shows it
R=$(mkrepo r-fb-finding) || exit 2
printf 'src/feature.js:1: fallback-rule-3318 a synthetic finding\n' > "$R/.scanmod/scan-new"
echo 1 > "$R/.scanmod/exit-scan-new"
stubs semgrep-broken
av "$R" full
code "R27: the fallback's findings: exit 1" 1
has "R27: the fallback's findings: FAIL" 'VERIFY full: FAIL'
has "R27: the fallback's finding is shown" 'fallback-rule-3318'
no_file "R27: a fallback finding writes no stamp" "$R/.agent/verify-stamp"

# ... with no fallback: FAIL at "code scanner works", with semgrep's probe and the install hint
R=$(mkrepo r-fb-none) || exit 2
stubs semgrep-broken
av "$R" full
fails_at "R27: semgrep broken, no fallback" "code scanner works"
has "R27: semgrep's probe result is shown" '(^|[[:space:]])semgrep: '
has "R27: the install hint is shown (the kit's kit_tool_hint)" 'reinstall-hint-5521'
got=$(cat "$R/.scanmod/calls-scanmod" 2>/dev/null); out=$got
has "R27: the module was asked for its fallback first" '^scan new$'
no_file "R27: no code scanner writes no stamp" "$R/.agent/verify-stamp"

# ... semgrep in SKIP: SKIPPED BY CONFIG, never silent, and no "code scanner works" failure
R=$(mkrepo r-skip-sg-broken 'SKIP=semgrep') || exit 2
stubs semgrep-broken
av "$R" full
code "semgrep in SKIP, semgrep broken, no fallback: exit 0" 0
has "semgrep in SKIP shows SKIPPED BY CONFIG" 'SKIPPED BY CONFIG: semgrep'
no_fail_at "semgrep in SKIP" "code scanner works"

R=$(mkrepo r-skip-sg-working 'SKIP=semgrep') || exit 2
stubs
av "$R" full
code "semgrep in SKIP, semgrep working: exit 0" 0
has "semgrep in SKIP, semgrep working: SKIPPED BY CONFIG" 'SKIPPED BY CONFIG: semgrep'
sg_scans
if (( ${#SG_SCANS[@]} == 0 )); then ok; else out=$(cat "${SG_SCANS[@]}"); bad "semgrep in SKIP: semgrep doesn't scan"; fi

# =================================================================================================================
# R28: gitleaks
K=$(mkkit k-gitleaks "${STACK_LINES[@]}") || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"

R=$(mkrepo r-gl-old) || exit 2
stubs gitleaks-old
av "$R" full
fails_at "R28: gitleaks older than 8.19" "gitleaks works"
has "R28: the failure names the version needed" '8\.19'
has "R28: the install hint is shown (the kit's kit_tool_hint)" 'reinstall-hint-7302'
gl_scans
if (( ${#GL_SCANS[@]} == 0 )); then ok; else out=$(cat "${GL_SCANS[@]}"); bad "R28: a too-old gitleaks isn't run as a scan"; fi
no_file "R28: a too-old gitleaks writes no stamp" "$R/.agent/verify-stamp"

R=$(mkrepo r-gl-skip 'SKIP=gitleaks') || exit 2
stubs gitleaks-old
av "$R" full
code "R28: gitleaks in SKIP (and too old): exit 0" 0
has "R28: gitleaks in SKIP shows SKIPPED BY CONFIG" 'SKIPPED BY CONFIG: gitleaks'
no_fail_at "R28: gitleaks in SKIP" "gitleaks works"
gl_scans
if (( ${#GL_SCANS[@]} == 0 )); then ok; else out=$(cat "${GL_SCANS[@]}"); bad "R28: gitleaks in SKIP doesn't run"; fi

# No branch commits (on the base itself), and no .semgrep/: gitleaks has nothing to scan; the packs stop at the kit's
R=$(MK_SEMGREP=0 mkrepo r-on-main) || exit 2
git -C "$R" checkout -q main || exit 2
stubs
av "$R" full
code "on the base branch: exit 0" 0
gl_scans
if (( ${#GL_SCANS[@]} == 0 )); then ok; else out=$(cat "${GL_SCANS[@]}"); bad "R28: no branch commits, no gitleaks run"; fi
sg_baseline_call
if [[ -n "$SGB" ]]; then
  got=$(sg_configs "$SGB")
  want=$(printf '%s\n' "$K/kit/scanmod/a.yml" "$K/kit/scanmod/b.yml" "$K/kit/rules.yml" "$K/kit/extra-pack" | norm_paths /)
  eq "R26: without a .semgrep/ in the repo, the packs end with SCAN_RULE_PACKS" "$got" "$want"
else
  out=$(cat "$ST"/sg/* 2>/dev/null); bad "on the base branch, semgrep still runs with a baseline"
fi

# =================================================================================================================
# R31: ENV_FALLBACK_FROM, seen in the environment of EXTRA_FAST_CMD's step (fast; no stack module)
K=$(mkkit k-env) || exit 2
export KIT_ADAPTER="$K/kit/adapter.conf"
R="$WORK/r-env"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/web" "$R/config" || exit 2
{
  printf 'ENV_FALLBACK_FROM=.env.example web/.env.sample config/app.env.sample config/other.env\n'
  printf 'DEMO_FB_CFG=from-config-1176\n'
  printf 'EXTRA_FAST_CMD=bash ./dump-env.sh\n'
} > "$R/.kit/mock.conf"
printf '/.env\n' > "$R/.gitignore"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for k in DEMO_FB_A DEMO_FB_B DEMO_FB_C DEMO_FB_SET DEMO_FB_CFG DEMO_FB_WEB DEMO_FB_APP DEMO_FB_REALAPP DEMO_FB_REFUSED; do\n'
  printf '  printf "%%s=%%s\\n" "$k" "${!k-<unset>}"\n'
  printf 'done > %q\n' "$MARKS/env.txt"
  printf 'echo "1 passed"\n'
} > "$R/dump-env.sh"
{
  printf '# a synthetic template\n'
  printf 'DEMO_FB_A=from-template-3307\n'
  printf 'export DEMO_FB_B="quoted value 8812"\n'
  printf 'DEMO_FB_C=plain-4410 # a trailing comment\n'
  printf 'DEMO_FB_SET=from-template-5051\n'
  printf 'DEMO_FB_CFG=from-template-5052\n'
} > "$R/.env.example"
printf 'DEMO_FB_WEB=from-sample-6120\n' > "$R/web/.env.sample"
printf 'DEMO_FB_APP=from-app-template-5530\n' > "$R/config/app.env.sample"
printf 'DEMO_FB_REALAPP=from-real-file-7714\n' > "$R/config/app.env"
printf 'DEMO_FB_REFUSED=from-refused-2290\n' > "$R/config/other.env"
git -C "$R" add -A || exit 2
git -C "$R" commit -qm 'env fixture' || exit 2
ln -s /dev/null "$R/.env" || exit 2   # what the sandbox does to a real one: present, but not a regular file
rm -f "$MARKS/env.txt"
raw=$(cd "$R" && DEMO_FB_SET=from-shell-9001 "$AV" fast 2>&1 </dev/null); rc=$?
decolor "$raw"; out=$DC
if (( SHOW )); then printf '\n$ (%s) agent-verify fast\n%s\n' "$R" "$out"; fi
code "R31: fast with ENV_FALLBACK_FROM: exit 0" 0
has "R31: a non-template entry is refused with a warning naming it" 'ENV_FALLBACK_FROM.*config/other\.env|config/other\.env.*ENV_FALLBACK_FROM'
hasnt "R31: no output shows a real file's value" 'from-real-file-7714|from-refused-2290'
ENVOUT=$(cat "$MARKS/env.txt" 2>/dev/null)
envv() { sed -n "s/^$1=//p" <<<"$ENVOUT"; }
if [[ -n "$ENVOUT" ]]; then ok; else out=""; bad "R31: EXTRA_FAST_CMD ran and recorded its environment"; fi
eq "R31: beside a hidden .env (not a regular file), the template's value is exported" "$(envv DEMO_FB_A)" from-template-3307
eq "R31: a quoted template value loses its quotes (export KEY=\"...\")" "$(envv DEMO_FB_B)" 'quoted value 8812'
eq "R31: an unquoted template value loses its trailing comment" "$(envv DEMO_FB_C)" plain-4410
eq "R31: a variable set in the shell is never overridden" "$(envv DEMO_FB_SET)" from-shell-9001
eq "R31: a variable set in the repo config is never overridden" "$(envv DEMO_FB_CFG)" from-config-1176
eq "R31: beside no file at all, the template's value is exported" "$(envv DEMO_FB_WEB)" from-sample-6120
eq "R31: beside a regular file, the template isn't used" "$(envv DEMO_FB_APP)" '<unset>'
eq "R31: the real file beside a template is never read" "$(envv DEMO_FB_REALAPP)" '<unset>'
eq "R31: a refused entry is never read" "$(envv DEMO_FB_REFUSED)" '<unset>'

finish
