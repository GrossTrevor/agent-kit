#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal $(...) patterns
# The kit hooks' registry (hooks/kit-hooks.json, R42), kit-info health's guard and hook lines and probes (R37),
# kit-info guards, the --help header, and the static speed checks (R39, R41), on both mock kits.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"   # the probes' scratch directories must come and go under here
tmp_clean() {  # tmp_clean <what>: nothing left behind under $TMPDIR
  local left; left=$(find "$TMPDIR" -mindepth 1 -maxdepth 1 2>/dev/null)
  if [[ -z "$left" ]]; then ok; else out=$left; bad "$1: the probes leave nothing under \$TMPDIR"; fi
}
mkdir -p "$WORK/bin"
printf '#!/usr/bin/env bash\necho "VERIFY ${1:-fast}: PASS (1 steps)"\n' > "$WORK/bin/mock-verify"
printf '#!/usr/bin/env bash\necho "ws-verify ${1:-quick}: OK (2 repos)"\n' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"

# ---- The registry (R42) -------------------------------------------------------------------------------------
J="$CORE/hooks/kit-hooks.json"
if [[ -f "$J" ]]; then ok; else out=""; bad "hooks/kit-hooks.json exists"; fi
if jq -e . "$J" >/dev/null 2>&1; then ok; else out=$(jq . "$J" 2>&1); bad "kit-hooks.json is valid JSON"; fi
eq "schema 1" "$(jq -r '.schema' "$J" 2>/dev/null)" 1
row() { jq -r --arg s "$1" --arg e "$2" '[.hooks[] | select(.script == $s and .event == $e)
  | "\(.matcher // "null")\t\(.needs | join(","))"] | join(";")' "$J" 2>/dev/null; }
eq "the shell guard: PreToolUse on Bash, needs nothing" "$(row hooks/kit-guard-bash.sh PreToolUse)" $'Bash\t'
eq "the test guard: PreToolUse on Edit|Write|MultiEdit, needs nothing" "$(row hooks/kit-guard-tests.sh PreToolUse)" $'Edit|Write|MultiEdit\t'
eq "the Stop gate: Stop, no matcher, needs VERIFY_STAMP" "$(row hooks/kit-require-verify.sh Stop)" $'null\tVERIFY_STAMP'
eq "and SubagentStop the same" "$(row hooks/kit-require-verify.sh SubagentStop)" $'null\tVERIFY_STAMP'
scripts=$(jq -r '.hooks[].script' "$J" 2>/dev/null)
for s in $scripts; do
  if [[ -x "$CORE/$s" && -f "$CORE/$s" ]]; then ok; else out=$s; bad "entry $s exists and is executable"; fi
done
for f in "$CORE"/hooks/kit-*.sh; do
  rel="hooks/${f##*/}"
  if grep -qxF -- "$rel" <<<"$scripts"; then ok; else out=$scripts; bad "$rel has an entry"; fi
done
out=$(jq -r '.hooks[].event' "$J" 2>/dev/null)
if [[ -n "$out" ]] && ! grep -qvxE 'PreToolUse|PostToolUse|Stop|SubagentStop|Notification' <<<"$out"; then ok; else bad "every event is PreToolUse, PostToolUse, Stop, SubagentStop or Notification"; fi
out=$scripts; hasnt "neither Hawthorne hook is registered" 'hawthorne-'

# ---- R39 and R41, statically ---------------------------------------------------------------------------------
# The lib/common.sh functions the hooks call, followed through common.sh itself; then only those bodies are read.
fn_body() {  # fn_body <name>: the function's lines in lib/common.sh, comment lines dropped
  awk -v n="$1" '
    !on && $0 ~ "^" n "\\(\\) *\\{" { on = 1; print; if ($0 ~ /\} *(#.*)?$/ && $0 !~ /\{ *(#.*)?$/) exit; next }
    on && /^\}/ { print; exit }
    on && !/^[[:space:]]*#/ { print }' "$CORE/lib/common.sh"
}
hookside=$(cat "$CORE"/hooks/kit-*.sh "$CORE/lib/kit-common.sh" "$CORE/lib/kit-rules.sh" | grep -vE '^[[:space:]]*#')
names=$(grep -oE '^[a-z_][a-z0-9_]*\(\)' "$CORE/lib/common.sh" | tr -d '()')
called=() text=$hookside
while :; do
  added=0
  for n in $names; do
    [[ " ${called[*]-} " == *" $n "* ]] && continue
    if grep -qE "(^|[^a-z0-9_])$n([^a-z0-9_]|$)" <<<"$text"; then called+=("$n"); text+=$'\n'$(fn_body "$n"); added=1; fi
  done
  (( added )) || break
done
if (( ${#called[@]} > 0 )); then ok; else out=""; bad "the hooks call some lib/common.sh functions"; fi
for n in kc_config_name kc_repos; do
  if [[ " ${called[*]} " == *" $n "* ]]; then ok; else out="${called[*]}"; bad "$n is among the functions the hooks call"; fi
done
SLOW='\$\(ka_(get|list)|< <\(ka_(get|list)|ka_(get|list) [^|]*\|'
out=$(grep -nE "$SLOW" "$CORE"/hooks/kit-*.sh "$CORE/lib/kit-common.sh" "$CORE/lib/kit-rules.sh" | grep -vE ':[0-9]+:[[:space:]]*#')
eq "R39: no \$(ka_get, \$(ka_list, < <(ka_get or ka_get … | in the hooks and their libraries" "$out" ""
for n in "${called[@]}"; do
  out=$(fn_body "$n" | grep -E "$SLOW")
  if [[ -z "$out" ]]; then ok; else bad "R39: lib/common.sh $n reads a key in a subshell"; fi
done
out=$( { cat "$CORE"/hooks/kit-*.sh "$CORE/lib/kit-common.sh" "$CORE/lib/kit-rules.sh"; for n in "${called[@]}"; do fn_body "$n"; done; } \
  | grep -vE '^[[:space:]]*#' | grep -oE 'ka_call[[:space:]]+[A-Za-z0-9_]+' | sed -E 's/[[:space:]]+/ /' | sort -u)
eq "R41: no adapter.sh function but kit_list_repos, kit_config_file and kit_test_globs (core-config-trust D-2 A)" "$(grep -vxE 'ka_call (kit_list_repos|kit_config_file|kit_test_globs)' <<<"$out")" ""

# ---- --help ------------------------------------------------------------------------------------------------------
run kit-info --help; code "--help exits 0" 0
eq "the header's first line" "$(head -n1 <<<"$out")" "# kit-info — what the core knows about the kit it's vendored into: the adapter's keys, health and credentials."
has "the header names kit-info guards" '^#   kit-info guards'
has "and still ends on the exit line" "Exit: 0 fine, 1 a FAIL, 2 usage\.$"
eq "nothing past the header" "$(tail -n1 <<<"$out" | grep -c 'Exit: 0 fine')" 1
hasnt "no code in the help" 'set -uo pipefail|CORE_HOME='

# ================================================================================================================
# mocks/web
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"workspaces":[]}\n' > package.json
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
git add -A; git commit -qm enable
run kit-info health; code "web: health on a clean mock still passes" 0
for s in kit-guard-bash.sh kit-guard-tests.sh kit-require-verify.sh; do
  has "web: $s answers its probes" "^PASS hooks (hooks/)?$s: answers its probes"
done
hasnt "web: no FAIL" '^FAIL'
has "web: WEAKENED_ENV without the gate's variable is a WARN" "^WARN hooks WEAKENED_ENV doesn't list AGENT_SKIP_VERIFY_GATE"
hasnt "web: WEAKENED_FILES lists the override, so no WARN" '^WARN hooks WEAKENED_FILES'
hasnt "web: the gate is on" '^WARN hooks the Stop gate is off'
tmp_clean "web, clean"

run kit-info guards; code "guards exits 0" 0
has "guards: core lines, tab separated" $'^core\t[^\t]+\t[^\t]+\t.'
has "guards: the kit's prod rule" $'^kit\t[^\t]+\tmock hosting deploy\t.*mockhost'
has "guards: the kit's db rule" $'^kit\t[^\t]+\tmock schema reset\t.*mockorm'
has "guards: the kit's local host" $'^kit\t.*devdb\\.mock'
hasnt "guards: nothing BROKEN on a clean adapter" 'BROKEN'
order=$(awk -F'\t' '$1 == "kit" { k[$2] = 1 } $1 == "core" && k[$2] { print "core after kit in " $2 }' <<<"$out")
eq "guards: in each list, built-ins first, kit additions after" "$order" ""
prodlist=$(awk -F'\t' '$1 == "kit" && $3 == "mock hosting deploy" { print $2; exit }' <<<"$out")
if [[ -n "$prodlist" ]] && awk -F'\t' -v l="$prodlist" '$1 == "core" && $2 == l { f = 1 } END { exit !f }' <<<"$out"; then ok
else bad "guards: the prod list has the core's built-ins as well as the kit's"; fi

# A broken GUARD_PROD_RULES entry.
BK="$WORK/brokenkit"; mkdir -p "$BK/kit"; cp "$CORE/tests/mocks/web/kit/"* "$BK/kit/"
printf 'GUARD_PROD_RULES=no pipe here\n' >> "$BK/kit/adapter.conf"
KIT_ADAPTER="$BK/kit/adapter.conf" run kit-info health "$NV"; code "a broken GUARD_PROD_RULES entry fails health" 1
has "with its FAIL guard line" "^FAIL guard GUARD_PROD_RULES entry 'no pipe here' isn't a valid pattern: until it's fixed, the shell guard refuses every command"
tmp_clean "web, broken entry"
KIT_ADAPTER="$BK/kit/adapter.conf" run kit-info guards
has "guards shows it BROKEN" "BROKEN.*no pipe here"
has "and still the compiled lists" $'^kit\t[^\t]+\tmock hosting deploy\t'

# A broken line in the repo's deny file.
mkdir -p .agent; printf '# synthetic\nmocktool[[:space:]]+wipe\nbad(\n' > .agent/deny-commands
run kit-info health "$NV"; code "a broken deny line fails health" 1
has "with the file and line" "^FAIL guard $ROOT/\.agent/deny-commands:3 isn't a valid ERE"
hasnt "the good line isn't flagged" 'deny-commands:2 '
rm -f .agent/deny-commands
tmp_clean "web, broken deny line"

# A hook that can't run: a copy of the core with lib/kit-rules.sh removed, then a hook that isn't executable.
CC="$WORK/corecopy"; mkdir -p "$CC"; cp -r "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/VERSION" "$CC/"
[[ -d "$CORE/templates" ]] && cp -r "$CORE/templates" "$CC/"
rm -f "$CC/lib/kit-rules.sh"
run "$CC/bin/kit-info" health "$NV"; code "without lib/kit-rules.sh health fails, and doesn't die" 1
has "it still reports the adapter" '^PASS adapter '
has "FAIL hooks for the shell guard" '^FAIL hooks (hooks/)?kit-guard-bash\.sh'
has "and for the test guard" '^FAIL hooks (hooks/)?kit-guard-tests\.sh'
tmp_clean "core copy without kit-rules"
cp "$CORE/lib/kit-rules.sh" "$CC/lib/"; chmod -x "$CC/hooks/kit-require-verify.sh"
run "$CC/bin/kit-info" health "$NV"; code "an unrunnable hook fails health" 1
has "FAIL hooks for the Stop gate" '^FAIL hooks (hooks/)?kit-require-verify\.sh'
has "the others still pass" '^PASS hooks (hooks/)?kit-guard-bash\.sh: answers its probes'
tmp_clean "core copy with a hook not executable"

# ================================================================================================================
# mocks/workspace: no VERIFY_STAMP, so no Stop gate (core-workflow D-11)
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add -A; git -C "src/$p" commit -qm build
done
run kit-info health; code "workspace: health on a clean mock still passes" 0
has "workspace: the gate is off, a WARN" "^WARN hooks the Stop gate is off: VERIFY_STAMP isn't set"
has "workspace: the shell guard answers its probes" '^PASS hooks (hooks/)?kit-guard-bash\.sh: answers its probes'
has "workspace: the test guard answers its probes" '^PASS hooks (hooks/)?kit-guard-tests\.sh: answers its probes'
hasnt "workspace: no FAIL" '^FAIL'
has "workspace: WEAKENED_ENV WARN" "^WARN hooks WEAKENED_ENV doesn't list AGENT_SKIP_VERIFY_GATE"
has "workspace: WEAKENED_FILES WARN" "^WARN hooks WEAKENED_FILES doesn't list \.agent/allow-test-edits"
tmp_clean "workspace, clean"
run kit-info guards
has "workspace guards: the kit's prod rule" $'^kit\t[^\t]+\tpublishing a workspace release\t'
has "workspace guards: core lines" $'^core\t'

cd "$WORK" || exit 2
finish
