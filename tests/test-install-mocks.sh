#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# shellcheck disable=SC2088  # a literal ~/ is the expected value: the keys keep it, and the installer expands it
# core-install T2 (R16, R22, R31, R57, R58): the mocks' install, tools and enable lines and files, and ADAPTER.md's
# "Install, tools and enable" section.
#
# The web mock (tests/mocks/web/kit) sets INSTALL_LINKS, INSTALL_RULES, INSTALL_SETTINGS, INSTALL_SETTINGS_REMOVE,
# INSTALL_CLAUDE_DIR, INSTALL_HOOKS, one CHECK_TOOLS, one ENABLE_FILES and one ENABLE_EXCLUDES line, and defines
# kit_probe_tool for its synthetic tool. The workspace mock sets INSTALL_HOME and an empty INSTALL_CODEX_RULES=, and
# defines none of the three new functions. Each line reads back through kit-info get with source adapter; the added
# (a) keys show the core's items, then the mock's. Every file the web mock names exists: its link target is an
# executable file, its hooks file is schema 1 with scripts relative to the kit directory (the one holding kit/), and
# its settings layer is JSON with no hooks and no sandbox.enabled false. Both mocks stay health-clean. ADAPTER.md
# documents every key with KA_KEYS' default, the functions and the hooks file. Synthetic data only; needs no git
# history.
#
# What later tasks may rely on in the web mock (they pin these; T2 is the only task that adds to the mocks):
#   INSTALL_LINKS=mw-guard|kit/guard.sh          INSTALL_RULES=@KIT@/kit/rules.md
#   INSTALL_SETTINGS=@KIT@/kit/settings.json     INSTALL_SETTINGS_REMOVE=sandbox.excludedCommands|mock-old-cli
#   INSTALL_CLAUDE_DIR=@KIT@/kit/claude          (agents/mw-extra.md, skills/mw-extra/SKILL.md)
#   INSTALL_HOOKS=@KIT@/kit/hooks.json           (one PreToolUse entry, id mw-hook, script kit/hooks/mw-hook.sh)
#   CHECK_TOOLS=mocktool optional the mock kit's synthetic tool
#   ENABLE_FILES=@KIT@/kit/templates/review.md REVIEW.md
#   ENABLE_EXCLUDES=/.mock-output/
#   kit_probe_tool <name>   mocktool: exit 0, one line; with MOCK_TOOL_BROKEN set, exit 1 and one line saying why;
#                           any other name: exit 3 (the core probes it)
# And in the workspace mock: INSTALL_HOME=~/.local/share/mock-workspace-home, INSTALL_CODEX_RULES= (Codex skipped).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or change the mock's answers.
unset INSTALL_HOME INSTALL_BIN INSTALL_LINKS INSTALL_RULES INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE \
  INSTALL_CLAUDE_DIR INSTALL_HOOKS INSTALL_CODEX_RULES CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES \
  MOCK_TOOL_BROKEN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK

KEYS=(INSTALL_HOME INSTALL_BIN INSTALL_LINKS INSTALL_RULES INSTALL_SETTINGS INSTALL_SETTINGS_REMOVE
  INSTALL_CLAUDE_DIR INSTALL_HOOKS INSTALL_CODEX_RULES CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES)
NEW_FUNCS=(kit_probe_tool kit_install_tool kit_project_name)
# design.md, "Data formats: Hooks": the events a kit's hooks file may use.
EVENTS='PreToolUse PostToolUse Stop SubagentStop UserPromptSubmit Notification SessionStart SessionEnd PreCompact'
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
NONE="$WORK/none/adapter.conf"
[[ -f "$WEB_A" && -f "$WS_A" ]] || { out=""; bad "both mock adapters exist"; finish; exit 1; }
WDIR=$(cd "$CORE/tests/mocks/web" && pwd -P) || exit 2   # @KIT@ for the web mock: the directory holding kit/
# Stubs for the mocks' REQUIRED_TOOLS and the core's claude, so health never depends on this box.
for t in node make claude; do printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done
mkdir -p "$WORK/scratch"
cd "$WORK/scratch" || exit 2

adapter_bash() {  # adapter_bash <adapter> <body> [args...]: a child bash with lib/adapter.sh sourced against <adapter>
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
export CORE_LIB="$CORE/lib/adapter.sh"
source_of() {  # source_of <adapter> <KEY>: adapter or default
  adapter_bash "$1" 'ka_source "$1"' "$2"
}

# The core's own items for the added keys, with no adapter.
declare -A CORE_ITEMS=()
for k in CHECK_TOOLS ENABLE_FILES ENABLE_EXCLUDES; do
  CORE_ITEMS[$k]=$(KIT_ADAPTER="$NONE" kit-info get "$k" 2>&1) || exit 2
done

# ---- The web mock: each line T2 adds reads back, with source adapter ----------------------------------------
declare -A WEB_WANT=(
  [INSTALL_LINKS]='mw-guard|kit/guard.sh'
  [INSTALL_RULES]="$WDIR/kit/rules.md"
  [INSTALL_SETTINGS]="$WDIR/kit/settings.json"
  [INSTALL_SETTINGS_REMOVE]='sandbox.excludedCommands|mock-old-cli'
  [INSTALL_CLAUDE_DIR]="$WDIR/kit/claude"
  [INSTALL_HOOKS]="$WDIR/kit/hooks.json"
)
declare -A WEB_ADDED=(
  [CHECK_TOOLS]="mocktool optional the mock kit's synthetic tool"
  [ENABLE_FILES]="$WDIR/kit/templates/review.md REVIEW.md"
  [ENABLE_EXCLUDES]='/.mock-output/'
)
export KIT_ADAPTER="$WEB_A"
run kit-info; table=$out
for k in "${!WEB_WANT[@]}"; do
  run kit-info get "$k"; code "web mock: kit-info get $k" 0
  eq "web mock: $k reads back" "$out" "${WEB_WANT[$k]}"
  out=$(source_of "$WEB_A" "$k"); eq "web mock: $k's source is adapter" "$out" adapter
  out=$table; has "web mock: kit-info's table marks $k as the adapter's" "^$k +adapter( |\$)"
done
for k in "${!WEB_ADDED[@]}"; do
  run kit-info get "$k"; code "web mock: kit-info get $k" 0
  eq "web mock: $k is the core's items, then the mock's line" "$out" "${CORE_ITEMS[$k]}"$'\n'"${WEB_ADDED[$k]}"
  out=$(source_of "$WEB_A" "$k"); eq "web mock: $k's source is adapter" "$out" adapter
done
for k in INSTALL_HOME INSTALL_BIN INSTALL_CODEX_RULES; do
  out=$(source_of "$WEB_A" "$k"); eq "web mock leaves $k at its default" "$out" default
done
run kit-info get INSTALL_HOME
eq "web mock: INSTALL_HOME's default follows its KIT_NAME" "$out" '~/.local/share/mock-web-kit'

# ---- The web mock: every file its lines name exists -------------------------------------------------------
# INSTALL_LINKS: name|path, the path relative to the kit directory, an executable file.
run kit-info get INSTALL_LINKS; links=$out
n=0
while IFS= read -r item; do
  [[ -n "$item" ]] || continue; n=$((n + 1))
  name=${item%%|*}; path=${item#*|}
  if [[ "$item" == *"|"* && -n "$name" && -n "$path" && "$name" != */* ]]; then ok; else out=$item; bad "INSTALL_LINKS item is name|path: $item"; fi
  if [[ -f "$WDIR/$path" && -x "$WDIR/$path" ]]; then ok; else out="$WDIR/$path"; bad "INSTALL_LINKS $name names an executable file in the kit"; fi
done <<<"$links"
eq "web mock: one INSTALL_LINKS item" "$n" 1
# INSTALL_RULES: files under @KIT@.
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  if [[ -f "$f" && -s "$f" ]]; then ok; else out=$f; bad "INSTALL_RULES file exists and isn't empty: $f"; fi
  case "$f" in "$WDIR"/*) ok ;; *) out=$f; bad "INSTALL_RULES file is under the kit directory" ;; esac
done < <(kit-info get INSTALL_RULES)
# INSTALL_SETTINGS: JSON, no hooks, never sandbox.enabled false (R24).
S="$WDIR/kit/settings.json"
if [[ -f "$S" ]]; then ok; else out=$S; bad "INSTALL_SETTINGS file exists"; fi
out=$(jq -e 'type == "object"' "$S" 2>&1); rc=$?; code "settings.json is a JSON object" 0
out=$(jq -r 'has("hooks")' "$S" 2>&1); eq "settings.json has no hooks key" "$out" false
out=$(jq -r '.sandbox.enabled == false' "$S" 2>&1); eq "settings.json doesn't set sandbox.enabled false" "$out" false
out=$(jq -r '.sandbox.failIfUnavailable // "unset"' "$S" 2>&1); eq "settings.json leaves sandbox.failIfUnavailable to the generated layer" "$out" unset
# INSTALL_SETTINGS_REMOVE: dotted.path|entry.
while IFS= read -r item; do
  [[ -n "$item" ]] || continue
  if [[ "$item" =~ ^[A-Za-z][A-Za-z0-9]*(\.[A-Za-z][A-Za-z0-9]*)*\|[^|]+$ ]]; then ok; else out=$item; bad "INSTALL_SETTINGS_REMOVE item is dotted.path|entry"; fi
done < <(kit-info get INSTALL_SETTINGS_REMOVE)
# INSTALL_CLAUDE_DIR: agents/*.md and skills/*/ (R16).
C="$WDIR/kit/claude"
if [[ -f "$C/agents/mw-extra.md" && -s "$C/agents/mw-extra.md" ]]; then ok; else out=$C; bad "INSTALL_CLAUDE_DIR holds agents/mw-extra.md"; fi
if [[ -f "$C/skills/mw-extra/SKILL.md" && -s "$C/skills/mw-extra/SKILL.md" ]]; then ok; else out=$C; bad "INSTALL_CLAUDE_DIR holds skills/mw-extra/SKILL.md"; fi
# INSTALL_HOOKS: schema 1, scripts relative to the kit directory and executable, events design lists (R22).
H="$WDIR/kit/hooks.json"
if [[ -f "$H" ]]; then ok; else out=$H; bad "INSTALL_HOOKS file exists"; fi
out=$(jq -r '.schema' "$H" 2>&1); eq "hooks.json is schema 1" "$out" 1
out=$(jq -r '.hooks | if type == "array" then length else "not an array" end' "$H" 2>&1)
eq "hooks.json has one entry" "$out" 1
out=$(jq -r '.hooks[0] | [.id, .event, (.matcher // "null"), .script] | join(" ")' "$H" 2>&1)
eq "hooks.json's entry is the mock's PreToolUse Bash hook" "$out" "mw-hook PreToolUse Bash kit/hooks/mw-hook.sh"
entries=$(jq -r '.hooks[] | [.id, .event, (.script // ""), (.timeout | tostring), (.matcher | type), (.needs | type)] | @tsv' "$H" 2>&1)
while IFS=$'\t' read -r id ev script timeout mtype ntype; do
  [[ -n "$id" ]] || continue
  if [[ " $EVENTS " == *" $ev "* ]]; then ok; else out=$ev; bad "hook $id uses an event design lists"; fi
  if [[ -n "$script" && "$script" != /* && -f "$WDIR/$script" && -x "$WDIR/$script" ]]; then ok
  else out="$WDIR/$script"; bad "hook $id's script is relative to the kit directory and executable"; fi
  if [[ "$timeout" == null || "$timeout" =~ ^[1-9][0-9]*$ ]]; then ok; else out=$timeout; bad "hook $id's timeout is null or a positive whole number"; fi
  if [[ "$mtype" == null || "$mtype" == string ]]; then ok; else out=$mtype; bad "hook $id's matcher is null or a string"; fi
  eq "hook $id's needs is a list" "$ntype" array
done <<<"$entries"
# The hook script allows everything.
out=$(printf '{"tool_name":"Bash","tool_input":{"command":"ls"}}' | "$WDIR/kit/hooks/mw-hook.sh" 2>&1); rc=$?
code "kit/hooks/mw-hook.sh exits 0" 0
# ENABLE_FILES: the mock's template exists.
tpl=${WEB_ADDED[ENABLE_FILES]%% *}
if [[ -f "$tpl" && -s "$tpl" ]]; then ok; else out=$tpl; bad "the web mock's ENABLE_FILES template exists"; fi

# ---- kit_probe_tool through ka_call --------------------------------------------------------------------------
run adapter_bash "$WEB_A" 'ka_call kit_probe_tool mocktool'
code "web mock: kit_probe_tool answers for mocktool (exit 0)" 0
eq "web mock: and prints one line" "$(grep -c '' <<<"$out")" 1
run adapter_bash "$WEB_A" 'ka_call kit_probe_tool git'
code "web mock: kit_probe_tool git exits 3 (the core probes it)" 3
run adapter_bash "$WEB_A" 'MOCK_TOOL_BROKEN="a synthetic failure" ka_call kit_probe_tool mocktool'
code "web mock: a broken mocktool exits 1" 1
eq "web mock: with one line" "$(grep -c '' <<<"$out")" 1
has "web mock: saying why" 'a synthetic failure'
out=$table; has "web mock: kit-info lists kit_probe_tool() as defined" '^kit_probe_tool\(\) +adapter +defined'
# The workspace mock defines none of the three.
export KIT_ADAPTER="$WS_A"
run kit-info; table=$out
for f in "${NEW_FUNCS[@]}"; do
  run adapter_bash "$WS_A" 'ka_call "$1" mocktool' "$f"
  code "workspace mock: $f isn't defined (ka_call 127)" 127
  out=$table; has "workspace mock: kit-info lists $f() as not defined" "^$f\\(\\) +- +not defined"
done

# ---- The workspace mock: its two lines ------------------------------------------------------------------------
run kit-info get INSTALL_HOME
eq "workspace mock: INSTALL_HOME reads back, ~/ kept" "$out" '~/.local/share/mock-workspace-home'
out=$(source_of "$WS_A" INSTALL_HOME); eq "workspace mock: INSTALL_HOME's source is adapter" "$out" adapter
run kit-info get INSTALL_HOME
has "workspace mock: INSTALL_HOME is its own directory under ~/.local/share" '^~/\.local/share/[A-Za-z0-9._-]+$'
run adapter_bash "$WS_A" 'ka_val v INSTALL_CODEX_RULES; printf "source=%s value=[%s]\n" "$(ka_source INSTALL_CODEX_RULES)" "$v"'
eq "workspace mock: INSTALL_CODEX_RULES= reads empty with source adapter" "$out" "source=adapter value=[]"
out=$table; has "workspace mock: kit-info's table shows INSTALL_CODEX_RULES as the adapter's, empty" '^INSTALL_CODEX_RULES +adapter *$'
for k in "${KEYS[@]}"; do
  [[ "$k" == INSTALL_HOME || "$k" == INSTALL_CODEX_RULES ]] && continue
  out=$(source_of "$WS_A" "$k"); eq "workspace mock leaves $k at its default" "$out" default
done

# ---- Both mocks as committed: health has no FAIL line ---------------------------------------------------------
for a in "$WEB_A" "$WS_A"; do
  m=${a#"$CORE/tests/mocks/"}; m=${m%%/*}
  KIT_ADAPTER="$a" run kit-info health --no-verify
  has "$m mock: kit-info health ran" '^PASS adapter '
  hasnt "$m mock: kit-info health --no-verify has no FAIL line" '^FAIL'
  hasnt "$m mock: no unknown key" '^WARN adapter unknown key'
done

# ---- ADAPTER.md: the "Install, tools and enable" section (R57) --------------------------------------------------
DOC="$CORE/ADAPTER.md"
section=$(awk '/^### Install, tools and enable[[:space:]]*$/ { on = 1; next } on && /^#{1,3} / { exit } on' "$DOC")
out=$(grep -c '^### Install, tools and enable[[:space:]]*$' "$DOC")
eq "ADAPTER.md has one '### Install, tools and enable' section" "$out" 1
cell_items() {  # cell_items <KEY>: the backticked items in the default cell of the key's own row in the section
  local row
  row=$(grep -E "^\\| \`$1\` \\|" <<<"$section" | head -n 1)
  [[ -n "$row" ]] || { echo "NO-ROW"; return 0; }
  row=${row//\\|/$'\x01'}
  awk -F'|' '{ print $3 }' <<<"$row" | grep -oE '`[^`]*`' | sed -e 's/^`//' -e 's/`$//' -e $'s/\x01/|/g'
}
cell_text() {  # cell_text <KEY>: the default cell, trimmed
  local row
  row=$(grep -E "^\\| \`$1\` \\|" <<<"$section" | head -n 1); row=${row//\\|/$'\x01'}
  awk -F'|' '{ gsub(/^[ \t]+|[ \t]+$/, "", $3); print $3 }' <<<"$row"
}
for k in "${KEYS[@]}"; do
  want=$(adapter_bash "$NONE" 'printf "%s" "${KA_DEFAULT[$1]}"' "$k") || exit 2
  got=$(cell_items "$k")
  if [[ "$got" == NO-ROW ]]; then out=$section; bad "ADAPTER.md's section has a row for \`$k\`"; continue; fi
  ok
  if [[ -z "$want" ]]; then
    out=$(cell_text "$k")
    has "ADAPTER.md: \`$k\`'s default cell says it's empty, as KA_KEYS does" '^(empty|none)([ ,(:;.]|$)'
  else
    eq "ADAPTER.md: \`$k\`'s default cell is KA_KEYS' default, item by item" "$got" "$want"
  fi
done
for f in "${NEW_FUNCS[@]}"; do
  out=$(grep -E "^\\| \`$f( [^\`]*)?\` \\|" <<<"$section")
  if [[ -n "$out" ]]; then ok; else out=$section; bad "ADAPTER.md's section has a row for $f"; fi
done
for f in kit_probe_tool kit_install_tool; do
  out=$(grep -E "^\\| \`$f( [^\`]*)?\` \\|" <<<"$section")
  has "ADAPTER.md: $f's row says exit 3 hands the tool to the core" 'exits? 3'
done
out=$section
has "ADAPTER.md's section names kit_tool_hint" '`kit_tool_hint( [^`]*)?`'
has "ADAPTER.md's section names the hooks file this spec reads" '`hooks/kit-hooks\.json`'
has "ADAPTER.md's section says INSTALL_HOOKS scripts are relative to the kit directory" 'relative to the kit'

finish
