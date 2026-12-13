#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal backticks
# shellcheck disable=SC2088  # a literal ~/ is the install home as an adapter writes it: the library expands it
# core-0-8-0-lean T8 (tasks.md T7; R4, design 2): rules/CORE-RULES.md's `## Code comments` section.
# - The section exists once, after `## Copy-ready steps` and before `## Unattended runs`.
# - It is at most 10 lines. Counting rule: from the `## Code comments` line itself (counted) up to, not including, the
#   next line that starts a level-1 or level-2 heading (`# ` or `## `), or to EOF; blank lines at the end of that span
#   are not counted, blank lines inside it are.
# - It says, by phrase (read from the section flattened, newlines and runs of blanks as one space, because prose wraps
#   mid-phrase; matched case-insensitively): comment why, not what; a constraint, a trap, a decision citing D-<n> or
#   the spec, an invariant that isn't obvious; no comment that restates the next line, narrates the change, labels the
#   obvious or addresses the reviewer; docstrings on public interfaces only; a comment the code contradicts is fixed or
#   deleted in the same change; one `Bad:` and one `Good:` example.
# - The section holds no `{{` (CORE-RULES.md is rendered; an unknown key is an error at render), no code fence and no
#   `**Step` line (tests/test-steps-docs.sh lints the whole file's steps).
# - A scratch install on both mock kits, copied to $WORK, built as tests/test-core-rules-backlog.sh builds one
#   (lib/install/rules.sh under tests/lib.sh's throwaway HOME, the core's rules rendered with kit-info render): the
#   installed CORE-RULES.md passes every check above and holds the section exactly as the source has it; the Codex body
#   ends with that installed CORE-RULES.md (CORE-RULES' own last section stays `## Backlog`, which
#   tests/test-core-rules-backlog.sh pins), and holds the section once, verbatim, between `## Copy-ready steps` and
#   `## Unattended runs`. The installer itself never runs.
# Reads files from $CORE only, never git history. Stubs first on PATH, no network. Synthetic data only. Measures no time.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset INSTALL_HOME INSTALL_RULES INSTALL_CODEX_RULES
RULES="$CORE/rules/CORE-RULES.md"
KI="$CORE/bin/kit-info"
LIB="$CORE/lib/install/rules.sh"
H='## Code comments'
CR='## Copy-ready steps'
UR='## Unattended runs'
export WORK LIB
mkdir -p "$WORK/scratch" "$WORK/mocks"

# Stubs first on PATH ($WORK/bin is first, tests/lib.sh puts it there): nothing here may reach a real scanner, sandbox
# or agent CLI.
for s in semgrep gitleaks bwrap codex claude node make; do
  printf '#!/usr/bin/env bash\necho "%s stub 0.0.0"\nexit 0\n' "$s" > "$WORK/bin/$s"
  chmod +x "$WORK/bin/$s"
done

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
# section_of <file>: the `## Code comments` section by the counting rule above, trailing blank lines dropped.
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
# once <name> <ERE>: the flattened section matches exactly once, case-insensitively.
once() {
  local m n
  m=$(grep -oiE -- "$2" <<<"$flat_sec") || m=""
  if [[ -n $m ]]; then n=$(printf '%s\n' "$m" | wc -l); n=${n// /}; else n=0; fi
  out="${flat_sec:0:600}"
  eq "$1 (/$2/i, found $n)" "$n" 1
}
# line_of <file> <heading prefix>: the line number of the first line starting with it, or empty.
line_of() { awk -v p="$2" 'index($0, p) == 1 { print NR; exit }' "$1"; }

# check_rules <label> <file>: every check on the section, on one copy of CORE-RULES.md (or a body holding it).
check_rules() {
  local lb=$1 f=$2 heads n_h l_h l_cr l_ur sec n_lines
  [[ -f $f ]] || { out="no such file: $f"; bad "$lb: the file exists"; return; }

  # ---- Place (R4: once, after Copy-ready steps, before Unattended runs) --------------------------------------------
  heads=$(grep -n '^## ' "$f") || heads=""
  n_h=$(grep -cx "$H" "$f") || n_h=0
  out=$heads
  eq "$lb: has one '$H' section" "$n_h" 1
  l_h=$(line_of "$f" "$H")
  l_cr=$(line_of "$f" "$CR")
  l_ur=$(line_of "$f" "$UR")
  out=$heads
  [[ -n $l_h && -n $l_cr ]] && (( l_cr < l_h )) && ok || bad "$lb: '$H' comes after '$CR'"
  out=$heads
  [[ -n $l_h && -n $l_ur ]] && (( l_h < l_ur )) && ok || bad "$lb: '$H' comes before '$UR'"

  # ---- Size (R4: at most 10 lines with its heading; design 2: seven) ---------------------------------------------
  sec=$(section_of "$f")
  if [[ -n $sec ]]; then n_lines=$(printf '%s\n' "$sec" | wc -l); n_lines=${n_lines// /}; else n_lines=0; fi
  out=$sec
  (( n_lines >= 2 )) && ok || bad "$lb: the section has a heading and a body (it's $n_lines lines)"
  (( n_lines <= 10 )) && ok || bad "$lb: the section is at most 10 lines, heading included (it's $n_lines)"
  hasnt "$lb: the section holds no {{" '\{\{'
  hasnt "$lb: the section holds no code fence" '```'
  hasnt "$lb: the section holds no **Step line" '^\*\*Step'

  # ---- What it says (R4) ------------------------------------------------------------------------------------------
  flat_sec=$(printf '%s\n' "$sec" | flat)
  names "$lb: comment why, not what" 'why,? not what'
  names "$lb: a constraint" '\bconstraints?\b'
  names "$lb: a trap" '\btraps?\b'
  names "$lb: a decision" '\bdecisions?\b'
  names "$lb: cite D-<n>" '\bcit(e|es|ing) `?D-<n>'
  names "$lb: or the spec" 'D-<n>`? or the spec'
  names "$lb: an invariant that isn't obvious" 'invariant that (isn.t|is not) obvious|non-obvious invariant'
  names "$lb: no comment that restates the next line" 'no comment that restates the next line'
  names "$lb: narrates the change" 'narrates the change'
  names "$lb: labels the obvious" 'labels the obvious'
  names "$lb: addresses the reviewer" 'addresses the reviewer'
  names "$lb: docstrings on public interfaces only" 'docstrings on public interfaces only'
  names "$lb: a comment the code contradicts" 'comment the code (now )?contradicts'
  names "$lb: is fixed or deleted" 'fix(ed)?( it)? or delete(d)?( it)?'
  names "$lb: in the same change" 'in the same change'
  once "$lb: one Bad: example" '\bbad:'
  once "$lb: one Good: example" '\bgood:'
  names "$lb: the Bad: example has text" '\bbad: *[^ ]'
  names "$lb: the Good: example has text" '\bgood: *[^ ]'
}

check_rules source "$RULES"
src_sec=$(section_of "$RULES")

# ---- A scratch install on both mocks, copied to $WORK -------------------------------------------------------------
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
  KD="$WORK/mocks/$m"
  cp -R -- "$CORE/tests/mocks/$m" "$KD" || { out=""; bad "$m: the mock is copied to \$WORK"; continue; }
  A="$KD/kit/adapter.conf"
  kr=$(KIT_ADAPTER="$A" "$KI" get INSTALL_RULES) || { out=$kr; bad "$m: kit-info get INSTALL_RULES"; continue; }
  kits=()
  [[ -n $kr ]] && kits=("$kr")
  IHT="~/.local/share/mock-cc-$m" IH="$HOME/.local/share/mock-cc-$m"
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
  inst="$IH/rules/CORE-RULES.md"
  [[ -s $inst ]] && ok || { out=""; bad "$m: the installed CORE-RULES.md isn't empty"; }
  for k in "${kits[@]}"; do cp -- "$k" "$IH/${k#"$KD"/}"; done

  # The installed copy: every check, and the section exactly as the source has it.
  check_rules "$m installed" "$inst"
  [[ -f $inst ]] && i_sec=$(section_of "$inst") || i_sec=""
  eq "$m: the installed section is the source's, unchanged" "$i_sec" "$src_sec"

  # The Codex body: ends with the installed CORE-RULES.md, and holds the section once, in place, verbatim.
  call ki_block_body codex "$CORE" "$KD" "$IHT" "${kits[@]}"
  code "$m: the Codex body exits 0" 0
  want=$(nonblank "$inst")
  got=$(nonblank "$WORK/c.out" | tail -n "$(printf '%s\n' "$want" | wc -l)")
  eq "$m: the Codex body ends with the installed CORE-RULES.md" "$got" "$want"
  cp -- "$WORK/c.out" "$WORK/codex-$m.md"
  check_rules "$m Codex body" "$WORK/codex-$m.md"
  eq "$m: the Codex body's section is the source's, unchanged" "$(section_of "$WORK/codex-$m.md")" "$src_sec"
done

finish
