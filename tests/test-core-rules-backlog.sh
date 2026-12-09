#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal backticks
# shellcheck disable=SC2088  # a literal ~/ is the expected value: the Claude body names its files in the ~/ form
# core-0-7-0-backlog T7/T8 (R24, R25, design 6): rules/CORE-RULES.md's `## Backlog` section.
# - The section exists once and is the last `## ` heading of the file.
# - `## Background work` is still the first `## ` heading after `## Status` (R25).
# - It is at most 12 lines. Counting rule: from the `## Backlog` line itself (counted) up to, not including, the next
#   line that starts a level-1 or level-2 heading (`# ` or `## `), or to EOF; blank lines at the end of that span are
#   not counted, blank lines inside it are.
# - It names, by phrase (read from the section flattened, newlines and runs of blanks as one space, because prose
#   wraps mid-phrase; matched case-insensitively): what goes in (anything found but not done: an unfixed review
#   finding, an out-of-scope `[dropped]` line, a known limit, a kit bug); not a decision brief unless a choice is
#   needed now; `kit-status backlog add`; worktree agents list entries in their final message and the lead files them;
#   run leads may add, and adding never changes an approved spec or plan; when a kit tool, guard or hook is wrong, file
#   a `kit-issue`, use a legitimate workaround, and never patch the installed kit or the vendored core.
# - The section holds no `{{` (CORE-RULES.md is rendered; an unknown key is an error at render).
# - A scratch install, built as tests/test-core-rules-background.sh builds one (lib/install/rules.sh under
#   tests/lib.sh's throwaway HOME, the core's rules rendered with kit-info render), on both mock kits: ki_rules_order
#   and the Claude body put CORE-RULES.md last, the Codex body ends with the installed CORE-RULES.md, and that
#   installed copy passes every check above. The installer itself never runs.
# Reads files from $CORE only, never git history. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset INSTALL_HOME INSTALL_RULES INSTALL_CODEX_RULES
RULES="$CORE/rules/CORE-RULES.md"
KI="$CORE/bin/kit-info"
LIB="$CORE/lib/install/rules.sh"
H='## Backlog'
BG='## Background work'
export WORK LIB
mkdir -p "$WORK/scratch"

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
# section_of <file>: the `## Backlog` section by the counting rule above, trailing blank lines dropped.
section_of() {
  awk -v h="$H" '
    found && /^##? / { exit }
    !found && $0 == h { found = 1 }
    found { L[++n] = $0 }
    END { while (n > 0 && L[n] ~ /^[[:space:]]*$/) n--; for (i = 1; i <= n; i++) print L[i] }' "$1"
}
# names <name> <ERE>: the flattened section ($flat_sec) matches, case-insensitively.
names() {
  if grep -qiE -- "$2" <<<"$flat_sec"; then ok; else out="${flat_sec:0:600}"; bad "$1 (wanted /$2/i)"; fi
}

# check_rules <label> <file>: every check on the section, on one copy of CORE-RULES.md.
check_rules() {
  local lb=$1 f=$2 heads n_bl n_st l_st l_bg l_next l_last sec n_lines
  [[ -f $f ]] || { out="no such file: $f"; bad "$lb: CORE-RULES.md exists"; return; }

  # ---- Place (R24: last; R25: Background work still first after Status) -----------------------------------------
  heads=$(grep -n '^## ' "$f") || heads=""
  n_bl=$(grep -cx "$H" "$f") || n_bl=0
  n_st=$(grep -cx '## Status' "$f") || n_st=0
  out=$heads
  eq "$lb: CORE-RULES has one '$H' section" "$n_bl" 1
  eq "$lb: CORE-RULES has one '## Status' section" "$n_st" 1
  l_last=$(tail -n 1 <<<"$heads")
  eq "$lb: '$H' is the last '## ' heading" "${l_last#*:}" "$H"
  l_st=$(grep -nx '## Status' "$f" | head -n 1 | cut -d: -f1)
  l_bg=$(grep -nx "$BG" "$f" | head -n 1 | cut -d: -f1)
  l_next=$(awk -v s="${l_st:-0}" 'NR > s && /^## / { print NR; exit }' "$f")
  out=$heads
  eq "$lb: '$BG' is still the first '## ' heading after '## Status'" "${l_next:-none}" "${l_bg:-none}"

  # ---- Size (R24, design 6: about 8 lines; at most 12) -----------------------------------------------------------
  sec=$(section_of "$f")
  if [[ -n $sec ]]; then n_lines=$(printf '%s\n' "$sec" | wc -l); n_lines=${n_lines// /}; else n_lines=0; fi
  out=$sec
  (( n_lines >= 2 )) && ok || bad "$lb: the section has a heading and a body (it's $n_lines lines)"
  (( n_lines <= 12 )) && ok || bad "$lb: the section is at most 12 lines, heading included (it's $n_lines)"
  hasnt "$lb: the section holds no {{" '\{\{'

  # ---- What it says (R24) ----------------------------------------------------------------------------------------
  flat_sec=$(printf '%s\n' "$sec" | flat)
  names "$lb: anything found but not done goes in" 'found but not done'
  names "$lb: an unfixed review finding" 'unfixed review finding|review finding (left |that.s )?unfixed'
  names "$lb: a reviewer's out-of-scope line" 'out[- ]of[- ]scope'
  names "$lb: the [dropped] line" '\[dropped\]'
  names "$lb: a known limit" 'known limit'
  names "$lb: a kit bug" 'kit bug'
  names "$lb: not in a decision brief" 'not (in(to)? )?a decision brief'
  names "$lb: a brief only for a choice needed now" 'only for a choice[^.]* now'
  names "$lb: kit-status backlog add" 'kit-status backlog add'
  names "$lb: worktree agents list entries in their final message" 'worktree agents list entries in their final message'
  names "$lb: the lead files them" 'the lead files'
  names "$lb: run leads may add" 'run leads may add'
  names "$lb: adding never changes an approved spec or plan" 'adding never changes an approved spec or plan'
  names "$lb: when a kit tool, guard or hook is wrong" 'kit tool, guard or hook is wrong'
  names "$lb: file a kit-issue" 'file a `?kit-issue'
  names "$lb: a legitimate workaround" 'legitimate workaround'
  names "$lb: never patch the installed kit" 'never patch(es)? the installed kit'
  names "$lb: or the vendored core" 'installed kit or the vendored core'
}

check_rules source "$RULES"

# ---- A scratch install on both mocks ---------------------------------------------------------------------------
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
  IHT="~/.local/share/mock-bl-$m" IH="$HOME/.local/share/mock-bl-$m"
  mkdir -p "$IH/rules" "$IH/kit"
  # The core's rules rendered into the install home, and the kit's rules file copied. Captured first, so a failed
  # find can't read as none.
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

  call ki_block_body claude "$CORE" "$KD" "$IHT" "${kits[@]}"
  code "$m: the Claude body exits 0" 0
  eq "$m: the Claude body imports CORE-RULES.md last" "$(tail -n 1 <<<"$sout")" "@$IHT/rules/CORE-RULES.md"

  call ki_block_body codex "$CORE" "$KD" "$IHT" "${kits[@]}"
  code "$m: the Codex body exits 0" 0
  want=$(nonblank "$IH/rules/CORE-RULES.md")
  got=$(nonblank "$WORK/c.out" | tail -n "$(printf '%s\n' "$want" | wc -l)")
  eq "$m: the Codex body ends with the installed CORE-RULES.md" "$got" "$want"
  cx_heads=$(grep '^## ' "$WORK/c.out") || cx_heads=""
  out=$cx_heads
  eq "$m: the Codex body's last '## ' heading is '$H'" "$(tail -n 1 <<<"$cx_heads")" "$H"

  check_rules "$m installed" "$IH/rules/CORE-RULES.md"
done

finish
