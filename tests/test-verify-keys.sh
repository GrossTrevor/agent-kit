#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the bash -c bodies
# The seven verify adapter keys (core-verify T1: R5, R18, R20, R38): each one's empty default and its kind, a kit's
# values read back through kit-info, the web mock's four scanner values, kit_tool_hint() on both mocks, and no
# unknown-key WARN. Every kit here is a copy of a mock's kit/ in $WORK with the VERIFY_STACKS, VERIFY_GRAPHS and
# FORMATTERS lines dropped (plan.md, "Pin the mock lines you depend on"), plus exactly what each case adds.
# Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

L_KEYS=(VERIFY_STACKS VERIFY_GRAPHS FORMATTERS)                                # a kit's list replaces the default
A_KEYS=(SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES VALUE_RULES VALUE_ALLOW)       # a kit's list adds after the default
ALL_KEYS=("${L_KEYS[@]}" "${A_KEYS[@]}")

mkkit() {  # mkkit <name> <mock> [all]: copies tests/mocks/<mock>/kit to $WORK/<name>/kit; prints its adapter.conf
  local d="$WORK/$1"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit" "$d/kit" || return 2
  if [[ "${3:-}" != all ]]; then
    grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/$2/kit/adapter.conf" > "$d/kit/adapter.conf" || return 2
  fi
  printf '%s\n' "$d/kit/adapter.conf"
}
kinds() {  # kinds <adapter.conf>: KEY=<kind>:<default> for each of the seven, read from lib/adapter.sh itself
  KIT_ADAPTER="$1" CORE_HOME="$CORE" bash -c '
    . "$CORE_HOME/lib/adapter.sh" || exit 2; shift
    for k in "$@"; do printf "%s=%s:%s\n" "$k" "${KA_KIND[$k]:-none}" "${KA_DEFAULT[$k]-unset}"; done' _ "$1" "${ALL_KEYS[@]}"
}
hint() {  # hint <adapter.conf> <tool>: runs the kit's kit_tool_hint through ka_call, as reinstall_hint will
  KIT_ADAPTER="$1" CORE_HOME="$CORE" bash -c '. "$CORE_HOME/lib/adapter.sh" || exit 2; ka_call kit_tool_hint "$2"' _ "$1" "$2"
}
hasline() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line: $2)"; fi; }
json_key() {  # json_key <KEY>: the key's value in kit-info --json, compact
  local j
  j=$(kit-info --json 2>&1) || { printf 'kit-info --json failed: %s\n' "$j"; return 0; }
  jq -c --arg k "$1" '.keys[$k] // "missing"' <<<"$j"
}
mkdir -p "$WORK/out"; cd "$WORK/out" || exit 2

# ---- Defaults: no adapter at all ----------------------------------------------------------------------
export KIT_ADAPTER="$WORK/none/adapter.conf"
for k in "${ALL_KEYS[@]}"; do
  run kit-info get "$k"; code "get $k is a known key" 0; eq "get $k is empty by default" "$out" ""
  eq "--json has $k as an empty list" "$(json_key "$k")" "[]"
done
run kit-info
for k in "${ALL_KEYS[@]}"; do has "the table lists $k as a default, empty" "^$k +default *$"; done
has "the table lists kit_tool_hint() among the functions" 'kit_tool_hint\(\) +- +not defined'

# ---- Kinds: l keys replace the default, a keys add after it ---------------------------------------------------
out=$(kinds "$KIT_ADAPTER")
for k in "${L_KEYS[@]}"; do hasline "$k is kind l with an empty default" "$k=l:"; done
for k in "${A_KEYS[@]}"; do hasline "$k is kind a with an empty default" "$k=a:"; done

# A kit with none of the seven set (the workspace mock), then with two lines of each: a list keeps both, in order
# (a scalar would keep only the last), and nothing of a default is left before or after them.
KIT_ADAPTER=$(mkkit ws-kinds workspace) || exit 2; export KIT_ADAPTER
for k in "${ALL_KEYS[@]}"; do run kit-info get "$k"; eq "the workspace mock leaves $k at its default" "$out" ""; done
for k in "${ALL_KEYS[@]}"; do printf '%s=first-%s\n%s=second-%s\n' "$k" "$k" "$k" "$k" >> "$KIT_ADAPTER"; done
for k in "${L_KEYS[@]}"; do
  run kit-info get "$k"; eq "an l key's kit list replaces the default: $k" "$out" "first-$k"$'\n'"second-$k"
done
for k in "${A_KEYS[@]}"; do
  run kit-info get "$k"; eq "an a key's kit list adds after the (empty) default: $k" "$out" "first-$k"$'\n'"second-$k"
done
for k in "${ALL_KEYS[@]}"; do eq "--json has $k as the kit's list" "$(json_key "$k")" "[\"first-$k\",\"second-$k\"]"; done
run kit-info
for k in "${ALL_KEYS[@]}"; do has "the table marks $k as the kit's" "^$k +adapter +first-$k  ·  second-$k$"; done
run kit-info health
hasnt "a kit that sets all seven keys gets no unknown-key WARN" '^WARN adapter unknown key'
hasnt "and no adapter line FAILs as malformed" '^FAIL adapter not KEY=value'

# @KIT@ and @CORE@ are filled in for the new keys as for the old ones, and a value keeps its | and spaces.
printf 'VERIFY_STACKS=@KIT@/kit/stack.sh\nVALUE_RULES=a label with spaces|x-[0-9]{3}\n' >> "$KIT_ADAPTER"
run kit-info get VERIFY_STACKS; hasline "@KIT@ is filled in in an l key" "$WORK/ws-kinds/kit/stack.sh"; hasnt "and no @KIT@ is left" '@KIT@'
run kit-info get VALUE_RULES; hasline "an a key's <label>|<ERE> value is kept whole" 'a label with spaces|x-[0-9]{3}'

# ---- The web mock's four values -----------------------------------------------------------------------------
KIT_ADAPTER=$(mkkit web web) || exit 2; export KIT_ADAPTER
run kit-info get SCAN_RULE_PACKS; hasline "SCAN_RULE_PACKS names the mock's rule pack, @KIT@ filled in" "$WORK/web/kit/rules.yml"
hasnt "SCAN_RULE_PACKS has no @KIT@ left" '@KIT@'
if [[ -s "$WORK/web/kit/rules.yml" ]]; then ok; else out="no $WORK/web/kit/rules.yml"; bad "the rule pack SCAN_RULE_PACKS names exists in the mock"; fi
out=$(cat "$WORK/web/kit/rules.yml" 2>&1); has "and it is a semgrep rule file" '^rules:'
run kit-info get CLIENT_EXPOSED_PREFIXES; hasline "CLIENT_EXPOSED_PREFIXES has MOCKPUB" MOCKPUB
run kit-info get VALUE_RULES; hasline "VALUE_RULES has the synthetic account id rule" 'demo account id|acct-[0-9]{6}'
run kit-info get VALUE_ALLOW; hasline "VALUE_ALLOW has the documented fake id" acct-000000
# A kit's a value adds after what's there: one more prefix keeps MOCKPUB first.
printf 'CLIENT_EXPOSED_PREFIXES=EXTRAPUB\n' >> "$KIT_ADAPTER"
run kit-info get CLIENT_EXPOSED_PREFIXES; eq "a second prefix line adds after the mock's" "$(tail -n 2 <<<"$out")" "MOCKPUB"$'\n'"EXTRAPUB"

# ---- kit_tool_hint() --------------------------------------------------------------------------------------
run kit-info; has "kit_tool_hint() is defined on the web mock" 'kit_tool_hint\(\) +adapter +defined'
run hint "$KIT_ADAPTER" mocktool; code "the web mock's hint answers for mocktool" 0
eq "with exactly one line" "$(grep -c . <<<"$out")" 1
run hint "$KIT_ADAPTER" no-such-tool; code "and exits 3 for a tool that isn't the kit's" 3
KIT_ADAPTER=$(mkkit ws workspace) || exit 2; export KIT_ADAPTER
run kit-info; has "kit_tool_hint() is not defined on the workspace mock" 'kit_tool_hint\(\) +- +not defined'
run hint "$KIT_ADAPTER" mocktool; code "so ka_call runs nothing there (127)" 127

# ---- No unknown-key WARN on either mock, as committed ----------------------------------------------------------
for m in web workspace; do
  KIT_ADAPTER=$(mkkit "$m-as-is" "$m" all) || exit 2; export KIT_ADAPTER
  run kit-info health
  hasnt "the $m mock as committed has no unknown-key WARN" '^WARN adapter unknown key'
  hasnt "and no malformed adapter line" '^FAIL adapter not KEY=value'
done

finish
