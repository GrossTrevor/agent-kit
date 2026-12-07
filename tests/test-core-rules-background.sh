#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal backticks
# shellcheck disable=SC2088  # a literal ~/ is the expected value: the Claude body names its files in the ~/ form
# core-0-7-0-tidy T9/T10 (R16, D-2 A, design 7): rules/CORE-RULES.md's `## Background work` section.
# - The section exists once, after `## Status`, and is the first `## ` heading after it (so before any later one).
# - It is at most 10 lines. Counting rule: from the `## Background work` line itself (counted) up to, not including,
#   the next line that starts a level-1 or level-2 heading (`# ` or `## `), or to EOF; blank lines at the end of that
#   span are not counted, blank lines inside it are.
# - It names Monitor (the tool, as written), a notification (notify, notifies, notified, notification), "stop" (any
#   case, at a word start), and `kit-info tidy --script`. Phrases are read from the section flattened (newlines and
#   runs of blanks as one space), because prose wraps mid-phrase.
# - It adds no step block (steps_lint reads the whole file: tests/test-steps-docs.sh).
# - A scratch install, built as tests/test-install-rules.sh builds one (lib/install/rules.sh under tests/lib.sh's
#   throwaway HOME, the core's rules rendered with kit-info render), on both mock kits: ki_rules_order and the Claude
#   body put CORE-RULES.md last, the Codex body ends with the installed CORE-RULES.md, and that installed copy holds
#   the section. The installer itself never runs.
# Reads files from $CORE only, never git history (R18). Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset INSTALL_HOME INSTALL_RULES INSTALL_CODEX_RULES
RULES="$CORE/rules/CORE-RULES.md"
KI="$CORE/bin/kit-info"
LIB="$CORE/lib/install/rules.sh"
H='## Background work'
export WORK LIB
mkdir -p "$WORK/scratch"

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
# section_of <file>: the `## Background work` section by the counting rule above, trailing blank lines dropped.
section_of() {
  awk -v h="$H" '
    found && /^##? / { exit }
    !found && $0 == h { found = 1 }
    found { L[++n] = $0 }
    END { while (n > 0 && L[n] ~ /^[[:space:]]*$/) n--; for (i = 1; i <= n; i++) print L[i] }' "$1"
}
# names <name> <ERE> [-i]: the flattened section ($flat_sec) matches.
names() {
  local flags=-qE; [[ ${3:-} == -i ]] && flags=-qiE
  if grep "$flags" -- "$2" <<<"$flat_sec"; then ok; else out="${flat_sec:0:400}"; bad "$1 (wanted /$2/)"; fi
}

# ---- Place (R16: after `## Status`) --------------------------------------------------------------------------------
[[ -f $RULES ]] || { out="no such file: $RULES"; bad "rules/CORE-RULES.md exists"; finish; exit 1; }
heads=$(grep -n '^## ' "$RULES") || heads=""
n_bg=$(grep -cx "$H" "$RULES") || n_bg=0
n_st=$(grep -cx '## Status' "$RULES") || n_st=0
out=$heads
eq "CORE-RULES has one '## Status' section" "$n_st" 1
eq "CORE-RULES has one '$H' section" "$n_bg" 1
l_st=$(grep -nx '## Status' "$RULES" | head -n 1 | cut -d: -f1)
l_bg=$(grep -nx "$H" "$RULES" | head -n 1 | cut -d: -f1)
# The first `## ` heading after `## Status`, if any.
l_next=$(awk -v s="${l_st:-0}" 'NR > s && /^## / { print NR; exit }' "$RULES")
out=$heads
(( ${l_bg:-0} > ${l_st:-0} && ${l_st:-0} > 0 )) && ok \
  || bad "the section comes after '## Status' (lines: Status ${l_st:-none}, Background work ${l_bg:-none})"
eq "the section is the first '## ' heading after '## Status' (before any later one)" "${l_next:-none}" "${l_bg:-none}"

# ---- Size (R16: at most 10 lines) ----------------------------------------------------------------------------------
sec=$(section_of "$RULES")
if [[ -n $sec ]]; then n_lines=$(printf '%s\n' "$sec" | wc -l); n_lines=${n_lines// /}; else n_lines=0; fi
out=$sec
(( n_lines >= 2 )) && ok || bad "the section has a heading and a body (it's $n_lines lines)"
(( n_lines <= 10 )) && ok || bad "the section is at most 10 lines, heading included (it's $n_lines)"

# ---- What it says (R16) --------------------------------------------------------------------------------------------
flat_sec=$(printf '%s\n' "$sec" | flat)
names "it names Monitor" 'Monitor'
names "it names a notification (notify, notifies, notified, notification)" 'notif(y|ies|ied|ication)' -i
names "it says to stop what you started" '(^|[^[:alnum:]])stop' -i
names "it names kit-info tidy --script" 'kit-info tidy --script'
out=$sec
hasnt "it adds no step block (no **Step header)" '^[[:space:]]*\*\*Step '
hasnt "it names the action-script directory only through the key, never the literal" '\.agent/actions'

# ---- A scratch install still puts CORE-RULES.md last ---------------------------------------------------------------
[[ -f $LIB ]] || { out="no such file: $LIB"; bad "lib/install/rules.sh exists"; finish; exit 1; }
# call <function> <args...>: as tests/test-install-rules.sh does, in a child bash under set -euo pipefail from a
# scratch directory, with lib/install/rules.sh sourced. Sets rc, sout and serr; a library that won't source is 97.
call() {
  rc=0
  bash -c 'set -euo pipefail; cd "$WORK/scratch"; . "$LIB" || exit 97
    declare -F "$1" >/dev/null || { echo "no function $1" >&2; exit 97; }
    "$@"' _ "$@" >"$WORK/c.out" 2>"$WORK/c.err" || rc=$?
  sout=$(cat "$WORK/c.out"); serr=$(cat "$WORK/c.err")
  out="rc=$rc"$'\n'"stdout:"$'\n'"$sout"$'\n'"stderr:"$'\n'"$serr"
}
nonblank() { grep -v '^[[:space:]]*$' -- "$@" || true; }

for m in web workspace; do
  KD="$CORE/tests/mocks/$m"
  A="$KD/kit/adapter.conf"
  kr=$(KIT_ADAPTER="$A" "$KI" get INSTALL_RULES) || { out=$kr; bad "$m: kit-info get INSTALL_RULES"; continue; }
  kits=()
  [[ -n $kr ]] && kits=("$kr")
  IHT="~/.local/share/mock-bg-$m" IH="$HOME/.local/share/mock-bg-$m"
  mkdir -p "$IH/rules" "$IH/kit"
  # Write step 4's result: the core's rules rendered into the install home, and the kit's rules file copied.
  # The core's own rules files: plain names, so one a line is safe. Captured first, so a failed find can't read as none.
  srcs=$(find "$CORE/rules" -maxdepth 1 -type f -name '*.md' -printf '%f\n') || srcs=""
  out=$srcs
  grep -qx 'CORE-RULES.md' <<<"$srcs" && ok || bad "$m: the core's rules/ lists CORE-RULES.md"
  while IFS= read -r src; do
    [[ -n $src ]] || continue
    run env KIT_ADAPTER="$A" "$KI" render "$CORE/rules/$src" "$IH/rules/$src"
    code "$m: $src renders" 0
    hasnt "$m: $src renders with no unknown key" 'unknown key'
  done <<<"$srcs"
  [[ -s "$IH/rules/CORE-RULES.md" ]] && ok || { out=""; bad "$m: the installed CORE-RULES.md isn't empty"; }
  for k in "${kits[@]}"; do cp -- "$k" "$IH/${k#"$KD"/}"; done

  call ki_rules_order "$CORE" "$KD" "$IHT" "${kits[@]}"
  code "$m: ki_rules_order exits 0" 0
  eq "$m: ki_rules_order puts CORE-RULES.md last" "$(tail -n 1 <<<"$sout")" "$IH/rules/CORE-RULES.md"
  n_core=$(grep -c '/CORE-RULES\.md$' <<<"$sout") || n_core=0
  eq "$m: ki_rules_order names CORE-RULES.md once" "$n_core" 1

  call ki_block_body claude "$CORE" "$KD" "$IHT" "${kits[@]}"
  code "$m: the Claude body exits 0" 0
  eq "$m: the Claude body imports CORE-RULES.md last" "$(tail -n 1 <<<"$sout")" "@$IHT/rules/CORE-RULES.md"

  call ki_block_body codex "$CORE" "$KD" "$IHT" "${kits[@]}"
  code "$m: the Codex body exits 0" 0
  want=$(nonblank "$IH/rules/CORE-RULES.md")
  got=$(nonblank "$WORK/c.out" | tail -n "$(printf '%s\n' "$want" | wc -l)")
  eq "$m: the Codex body ends with the installed CORE-RULES.md" "$got" "$want"

  n_inst=$(grep -cx "$H" "$IH/rules/CORE-RULES.md") || n_inst=0
  out=$(grep -n '^## ' "$IH/rules/CORE-RULES.md")
  eq "$m: the installed CORE-RULES.md holds the '$H' section once" "$n_inst" 1
  isec=$(section_of "$IH/rules/CORE-RULES.md")
  out=$isec
  has "$m: the installed section still names kit-info tidy --script" 'kit-info tidy --script'
done

finish
