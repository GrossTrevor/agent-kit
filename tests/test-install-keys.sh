#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# shellcheck disable=SC2088  # a literal ~/ is the expected value: the keys keep it, and the installer expands it
# core-install T1 (R6-R12, R15, R16, R21, R22, R24, R26, R30, R31, R38, R43, R46, R58): the twelve install, tools and
# enable keys, three new adapter functions, and METRICS_FILE's new description.
#
# Each key is in KA_KEYS with design.md's kind and default and a description, as one block right after REQUIRED_TOOLS,
# in design.md's "Adapter keys" order (the fixtures' order, so the locked kit-info test holds). With no adapter,
# kit-info get and kit-info --json show the defaults: INSTALL_HOME keeps its ~/ (ki_expand expands it later), the
# CHECK_TOOLS, ENABLE_FILES and ENABLE_EXCLUDES defaults are design.md's items in order, and no default item holds a
# bar. A kit's adapter: {{KIT_NAME}} resolves in INSTALL_HOME, an explicit empty INSTALL_CODEX_RULES= reads empty with
# source adapter, a list (l) key replaces its empty default, and an added (a) key's lines come after the core's
# items. kit-info lists the functions; health on such a kit has no FAIL adapter line. Synthetic data only. Needs no
# git history.
#
# The adapter functions later tasks call through ka_call (design.md, "Tools" and "Enable"):
#   kit_probe_tool <name>    exit 0: it works; 1: it doesn't, and the one line printed says why; 3: not the kit's tool
#   kit_install_tool <name>  exit 0: installed; 1: it failed; 3: not the kit's tool
#   kit_tool_hint <name>     prints one fix line; exit 3: not the kit's tool (core-verify, already registered)
#   kit_project_name         prints the name kit-enable puts for __PROJECT__ (optional)
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset INSTALL_HOME INSTALL_BIN INSTALL_LINKS INSTALL_RULES INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE \
  INSTALL_CLAUDE_DIR INSTALL_HOOKS INSTALL_CODEX_RULES CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES METRICS_FILE

# design.md, "Adapter keys", in table order.
KEYS=(INSTALL_HOME INSTALL_BIN INSTALL_LINKS INSTALL_RULES INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE
  INSTALL_CLAUDE_DIR INSTALL_HOOKS INSTALL_CODEX_RULES CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES)
declare -A KIND=(
  [INSTALL_HOME]=s [INSTALL_BIN]=s [INSTALL_LINKS]=l [INSTALL_RULES]=l [INSTALL_SETTINGS]=s
  [INSTALL_SETTINGS_REMOVE]=l [INSTALL_CLAUDE_DIR]=s [INSTALL_HOOKS]=s [INSTALL_CODEX_RULES]=s
  [CHECK_TOOLS]=a [ENABLE_FILES]=a [ENABLE_EXCLUDES]=a
)
EMPTY=(INSTALL_LINKS INSTALL_RULES INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE INSTALL_CLAUDE_DIR INSTALL_HOOKS)
# design.md, "Tools: CHECK_TOOLS and the adapter functions": the core's default, in this order.
TOOLS=(
  "git required"
  "jq required"
  "claude required"
  "bwrap required needed for Claude Code's sandbox (Linux only; skipped elsewhere)"
  "gitleaks required secret scanning: agent-verify and the pre-commit hook"
  "semgrep optional agent-verify's code scanner"
)
tools=$(printf '%s\n' "${TOOLS[@]}")
# design.md, "Enable": the core's two files, @CORE@ filled in, and its two excludes.
files="$CORE/templates/repo/AGENTS.md AGENTS.md"$'\n'"$CORE/templates/repo/CLAUDE.md CLAUDE.md"
excludes=".agent/"$'\n'"/.claude/worktrees/"
declare -A WANT=(
  [INSTALL_HOME]='~/.local/share/agent-kit'
  [INSTALL_BIN]='~/.local/bin'
  [INSTALL_CODEX_RULES]='~/.codex/AGENTS.md'
  [CHECK_TOOLS]=$tools
  [ENABLE_FILES]=$files
  [ENABLE_EXCLUDES]=$excludes
)
for k in "${EMPTY[@]}"; do WANT[$k]=""; done
FUNCS=(kit_probe_tool kit_install_tool kit_project_name kit_tool_hint)
NONE="$WORK/none/adapter.conf"
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

# A child bash with lib/adapter.sh sourced against <adapter>; it runs <body> with the remaining arguments.
adapter_bash() {  # adapter_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
export CORE_LIB="$CORE/lib/adapter.sh"

# ---- KA_KEYS: each key, its kind and a description; one block after REQUIRED_TOOLS -------------------------------
for k in "${KEYS[@]}"; do
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\n" "${KA_KIND[$1]}"; [[ -n "${KA_DOC[$1]//[[:space:]]/}" ]] && echo doc=yes' "$k"
  code "$k is a key in KA_KEYS" 0
  has "$k is kind ${KIND[$k]}" "^kind=${KIND[$k]}\$"
  has "$k has a description" '^doc=yes$'
done
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
out=$(awk -v n="${#KEYS[@]}" 'f && c < n { print; c++ } /^REQUIRED_TOOLS$/ { f = 1 }' <<<"$order")
eq "the twelve follow REQUIRED_TOOLS as one block, in design.md's order" "$out" "$(printf '%s\n' "${KEYS[@]}")"
for k in "${KEYS[@]}"; do
  out=$(grep -cx -- "$k" <<<"$order")
  eq "$k is registered once" "$out" "1"
done

# METRICS_FILE keeps its key and default; only its description changes.
run adapter_bash "$NONE" 'printf "%s\n" "${KA_DOC[METRICS_FILE]}"'
eq "METRICS_FILE's description is 'one row per shipped spec'" "$out" "one row per shipped spec"
run adapter_bash "$NONE" 'printf "kind=%s default=%s\n" "${KA_KIND[METRICS_FILE]}" "${KA_DEFAULT[METRICS_FILE]}"'
eq "METRICS_FILE is still kind s with its default" "$out" "kind=s default=.agent/metrics.csv"

# ---- The functions: registered once each ----------------------------------------------------------------------
run adapter_bash "$NONE" 'printf "%s\n" "${KA_FUNCTIONS[@]}"'
fnames=$out
for f in "${FUNCS[@]}"; do
  out=$(grep -cx -- "$f" <<<"$fnames")
  eq "$f is in KA_FUNCTIONS once" "$out" "1"
done

# ---- No adapter: the defaults, through kit-info get, kit-info --json and the table ------------------------------
export KIT_ADAPTER="$NONE"
json=$(kit-info --json 2>&1); jrc=$?
out=$json; rc=$jrc; code "kit-info --json works with no adapter" 0
run kit-info; table=$out
for k in "${KEYS[@]}"; do
  run kit-info get "$k"; code "kit-info get $k with no adapter" 0
  eq "$k's default (kit-info get)" "$out" "${WANT[$k]}"
  if [[ "${KIND[$k]}" == s ]]; then
    out=$(jq -r --arg k "$k" '.keys[$k] | if type == "string" then "string:" + . else "not one value: " + tostring end' <<<"$json" 2>&1)
    eq "kit-info --json shows $k as one value, its default (kind s)" "$out" "string:${WANT[$k]}"
  else
    want_n=0; [[ -z "${WANT[$k]}" ]] || want_n=$(grep -c '' <<<"${WANT[$k]}")
    out=$(jq -r --arg k "$k" '.keys[$k] | if type == "array" then (length | tostring) + ":" + join("\n") else "not a list: " + tostring end' <<<"$json" 2>&1)
    eq "kit-info --json shows $k as a list of its $want_n default items (kind ${KIND[$k]})" "$out" "$want_n:${WANT[$k]}"
  fi
  out=$table; has "kit-info's table marks $k as default" "^$k +default( |\$)"
done
for k in "${EMPTY[@]}"; do
  out=$table; has "kit-info's table shows $k empty" "^$k +default *\$"
done

# INSTALL_HOME, INSTALL_BIN and INSTALL_CODEX_RULES keep the ~/: nothing in the adapter expands it.
for k in INSTALL_HOME INSTALL_BIN INSTALL_CODEX_RULES; do
  run kit-info get "$k"
  has "$k starts with a literal ~/" '^~/'
  hasnt "$k isn't expanded to HOME" "^$HOME"
done

# No default item holds a bar (a list default splits on it), and each CHECK_TOOLS item is <name> required|optional [note].
for k in CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES; do
  run kit-info get "$k"
  hasnt "no $k default item holds a bar" '\|'
done
run kit-info get CHECK_TOOLS
bad_items=$(grep -vE '^[A-Za-z0-9._+-]+ (required|optional)( [^[:space:]].*)?$' <<<"$out")
eq "every default CHECK_TOOLS item is '<name> required|optional [note]'" "$bad_items" ""
run kit-info get ENABLE_FILES
bad_items=$(grep -vE '^[^[:space:]]+ [^[:space:]]+$' <<<"$out")
eq "every default ENABLE_FILES item is '<template> <destination>'" "$bad_items" ""
hasnt "ENABLE_FILES has no @CORE@ left" '@CORE@'

# The functions, with no adapter: listed and not defined.
for f in "${FUNCS[@]}"; do
  out=$table; has "kit-info lists $f() as not defined with no adapter" "^$f\\(\\) +- +not defined"
done

# ---- A kit's adapter: its values over and after the defaults --------------------------------------------------
K="$WORK/kit"; mkdir -p "$K/kit" "$K/tpl"
export KIT_ADAPTER="$K/kit/adapter.conf"
cat > "$KIT_ADAPTER" <<'EOF'
# A synthetic kit: the install, tools and enable keys it may set.
KIT_NAME=mock-installable
VERIFY_CMD=mock-verify
INSTALL_LINKS=mock-cmd|bin/mock-cmd
INSTALL_RULES=@KIT@/rules/MOCK-RULES.md
INSTALL_RULES=@KIT@/rules/MOCK-MORE.md
INSTALL_SETTINGS=@KIT@/settings.json
INSTALL_SETTINGS_REMOVE=sandbox.excludedCommands|mock-tool
INSTALL_CLAUDE_DIR=@KIT@/claude
INSTALL_HOOKS=@KIT@/hooks.json
INSTALL_CODEX_RULES=
CHECK_TOOLS=mocktool optional a synthetic tool
ENABLE_FILES=@KIT@/tpl/review.md REVIEW.md
ENABLE_EXCLUDES=/.mock-output/
EOF
cat > "$K/kit/adapter.sh" <<'EOF'
# shellcheck shell=bash
kit_probe_tool() { [[ "$1" == mocktool ]] || return 3; echo "mocktool works"; }
kit_install_tool() { [[ "$1" == mocktool ]] || return 3; return 0; }
kit_tool_hint() { [[ "$1" == mocktool ]] || return 3; echo "install mocktool from the mock kit"; }
kit_project_name() { echo mock-project; }
EOF
kdir=$(cd "$K" && pwd -P) || exit 2
declare -A KIT_WANT=(
  [INSTALL_HOME]='~/.local/share/mock-installable'
  [INSTALL_BIN]='~/.local/bin'
  [INSTALL_LINKS]='mock-cmd|bin/mock-cmd'
  [INSTALL_RULES]="$kdir/rules/MOCK-RULES.md"$'\n'"$kdir/rules/MOCK-MORE.md"
  [INSTALL_SETTINGS]="$kdir/settings.json"
  [INSTALL_SETTINGS_REMOVE]='sandbox.excludedCommands|mock-tool'
  [INSTALL_CLAUDE_DIR]="$kdir/claude"
  [INSTALL_HOOKS]="$kdir/hooks.json"
  [INSTALL_CODEX_RULES]=''
  [CHECK_TOOLS]="$tools"$'\n''mocktool optional a synthetic tool'
  [ENABLE_FILES]="$files"$'\n'"$kdir/tpl/review.md REVIEW.md"
  [ENABLE_EXCLUDES]="$excludes"$'\n''/.mock-output/'
)
run kit-info; table=$out
for k in "${KEYS[@]}"; do
  run kit-info get "$k"; code "kit-info get $k on the kit" 0
  eq "$k on the kit reads back" "$out" "${KIT_WANT[$k]}"
done
run kit-info get INSTALL_HOME
eq "{{KIT_NAME}} resolves in INSTALL_HOME's default" "$out" '~/.local/share/mock-installable'
out=$table; has "kit-info's table marks INSTALL_HOME as the default" '^INSTALL_HOME +default +~/\.local/share/mock-installable *$'
out=$table; has "an explicit empty INSTALL_CODEX_RULES= is the adapter's, and empty" '^INSTALL_CODEX_RULES +adapter *$'
run adapter_bash "$KIT_ADAPTER" 'ka_val v INSTALL_CODEX_RULES; printf "source=%s value=[%s]\n" "$(ka_source INSTALL_CODEX_RULES)" "$v"'
eq "INSTALL_CODEX_RULES= reads empty with source adapter" "$out" "source=adapter value=[]"
json=$(kit-info --json 2>&1)
out=$(jq -r '.keys.INSTALL_CODEX_RULES | if type == "string" then "string:" + . else "not one value: " + tostring end' <<<"$json" 2>&1)
eq "kit-info --json shows INSTALL_CODEX_RULES as an empty string" "$out" "string:"
for k in CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES; do
  run kit-info get "$k"
  n_core=$(grep -c '' <<<"${WANT[$k]}")
  eq "the core's $k items come first, unchanged" "$(head -n "$n_core" <<<"$out")" "${WANT[$k]}"
  eq "the kit's $k line comes after them, never instead" "$(tail -n +"$((n_core + 1))" <<<"$out")" "$(tail -n 1 <<<"${KIT_WANT[$k]}")"
done
for k in "${KEYS[@]}"; do
  [[ "$k" == INSTALL_HOME || "$k" == INSTALL_BIN ]] && continue
  out=$table; has "kit-info's table marks $k as set by the kit" "^$k +adapter( |\$)"
done

# The functions, on a kit whose adapter.sh defines them.
for f in "${FUNCS[@]}"; do
  out=$table; has "kit-info lists $f() as defined by the kit" "^$f\\(\\) +adapter +defined"
done

# Health: none of the twelve is an unknown key, and the adapter has no FAIL.
run kit-info health --no-verify
has "kit-info health ran its adapter checks on the kit" '^PASS adapter '
hasnt "kit-info health on the kit has no FAIL adapter line" '^FAIL adapter'
for k in "${KEYS[@]}"; do
  hasnt "kit-info health doesn't call $k an unknown key" "^WARN adapter unknown key $k( |\$)"
done

finish
