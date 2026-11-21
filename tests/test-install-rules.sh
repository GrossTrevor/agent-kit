#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# shellcheck disable=SC2088  # a literal ~/ is the expected value: the Claude body names its files in the ~/ form
# core-install T8 (R10, R11's order, R12's contents): lib/install/rules.sh, the INSTALL_RULES checks, the order of the
# shared-rules block and its two bodies (design.md, "The shared-rules block"; "The installer's sequence", check step
# 5 and write steps 4 and 7). Every case runs under tests/lib.sh's throwaway HOME, never the real one. Synthetic data
# only. Needs no git history.
#
# The contract (S4b's installer calls these as written here):
#   Sourcing lib/install/rules.sh sources lib/install/common.sh, found next to it whatever the cwd, and otherwise
#   defines functions only; it prints nothing. Each function works under set -euo pipefail, and returns (never exits),
#   so the installer chooses what a refusal does (R10: it exits 1, through ki_die or its own summary).
#   Paths: <core dir> is a core checkout (it holds rules/*.md); <kit dir> is the directory holding kit/ (what @KIT@
#   expands to, KIT_DIR); <rules path>s are INSTALL_RULES' items as `kit-info get INSTALL_RULES` gives them, one an
#   argument, @KIT@ already expanded, so absolute paths under <kit dir>; <install home> is INSTALL_HOME, in the ~/
#   form `kit-info get` keeps or already expanded (each function runs it through ki_expand).
#
#   ki_rules_check <core dir> <kit dir> [<rules path>...]                                          (check phase, R10)
#     0, printing nothing, when every path may be installed (no paths: 0). Otherwise 1, nothing on stdout, and a line
#     on stderr naming the first bad path as given. A path is bad when:
#     - it doesn't exist, or isn't a regular file (a directory, say);
#     - it isn't inside <kit dir>, physically: symlinks (of the file and of its directories) and `..` are followed
#       before comparing, so a link to a file outside, a path through a linked directory outside, `<kit>/kit/../..`
#       and a sibling directory whose name merely starts with the kit directory's (kd-evil next to kd) are all
#       refused; a link or a `..` that stays inside is fine, and so is a <kit dir> that is itself reached through a
#       symlink;
#     - its file name is the name of one of <core dir>'s rules/*.md (CORE-RULES.md, WORKFLOW-RULES.md, ...), wherever
#       in the kit it sits: the names come from the <core dir> given, not a fixed list.
#
#   ki_rules_order <core dir> <kit dir> <install home> [<rules path>...]                                       (R11)
#     Prints the installed copies the block names, absolute, one a line, in the block's order (core-pipeline's):
#       1. <install home>/rules/<name> for each of <core dir>'s rules/*.md other than CORE-RULES.md, by name (C order;
#          only *.md directly in rules/ counts);
#       2. <install home>/<the path relative to kit dir> for each <rules path>, in the order given, never sorted (the
#          installed copy: INSTALL_HOME is a copy of the kit directory, so @KIT@/rules/X.md is <install home>/rules/X.md
#          and @KIT@/kit/rules.md is <install home>/kit/rules.md);
#       3. <install home>/rules/CORE-RULES.md, last.
#     Call it after ki_rules_check, on paths that passed. Exit 0.
#
#   ki_block_body <claude|codex> <core dir> <kit dir> <install home> [<rules path>...]                    (R11, R12)
#     Prints the block's body for ki_put_block (tests/test-install-block.sh), for the files ki_rules_order lists, in
#     that order. Call it after write step 4 (the core rules rendered into <install home>/rules/).
#     - claude: one line a file, `@` then the path in the ~/ form (ki_tilde: `@~/.local/share/<kit>/rules/CORE-RULES.md`;
#       a path outside $HOME stays absolute). It needn't read the files.
#     - codex: the installed copies' contents (the rendered files, never <core dir>'s templates), in the same order.
#       Each file's text comes out as it is (inner blank lines and indentation kept); between files there may be blank
#       lines, nothing else. No `@` import line of its own. A file it can't read: 1, a line on stderr naming that
#       file's path, and nothing on stdout (never a partial body).
#     Any other mode: 1, a line on stderr, nothing on stdout.
#
# The cases:
#   - sourcing: from /, prints nothing, defines the three functions and common.sh's ki_expand and ki_tilde;
#   - R10 accepted: the web mock's INSTALL_RULES (as kit-info gives it), several good paths, a link and a `..` that
#     stay inside, a kit directory reached through a symlink, no paths at all;
#   - R10 refused, the path named: missing, a directory, a link to a file outside, a path through a linked directory
#     outside, `..` out of the kit, an outside file directly, a sibling with the kit directory's name as a prefix, the
#     name CORE-RULES.md or WORKFLOW-RULES.md (in kit/ and in rules/), a name only the given $WORK core has, one bad
#     path among good ones; and the function returns rather than exits;
#   - the order: the real rules/ with the web mock's rules.md (WORKFLOW-RULES.md first, CORE-RULES.md last); a $WORK
#     core with two non-CORE rules (by name, whatever order they were made in, *.txt and a subdirectory ignored) and a
#     kit with two files, in the order given and reversed; no kit files; INSTALL_HOME in ~/ form and absolute;
#   - the Claude body: one @ line a file, ~/ form under $HOME, in that order; absolute outside $HOME;
#   - the Codex body: the installed copies' contents in the same order, no @ import line, not the source templates;
#     a missing installed file and an unknown mode refused with nothing on stdout;
#   - both bodies through ki_put_block give the block design.md shows.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset INSTALL_HOME INSTALL_RULES INSTALL_CODEX_RULES
LIB="$CORE/lib/install/rules.sh"
BLOCK_LIB="$CORE/lib/install/block.sh"
export WORK LIB BLOCK_LIB
mkdir -p "$WORK/scratch"

[[ -f $LIB ]] || { out="lib/install/rules.sh doesn't exist"; bad "lib/install/rules.sh exists"; }

# call <function> <args...>: the function in a child bash under set -euo pipefail, from a scratch directory, with
# lib/install/rules.sh sourced. Sets rc, sout (stdout, also kept whole in $WORK/c.out) and serr; out shows all three.
# A library that won't source, or a function it doesn't define, is exit 97, so neither can pass for a refusal.
call() {
  rc=0
  bash -c 'set -euo pipefail; cd "$WORK/scratch"; . "$LIB" || exit 97
    declare -F "$1" >/dev/null || { echo "no function $1" >&2; exit 97; }
    "$@"' _ "$@" >"$WORK/c.out" 2>"$WORK/c.err" || rc=$?
  sout=$(cat "$WORK/c.out"); serr=$(cat "$WORK/c.err")
  out="rc=$rc"$'\n'"stdout:"$'\n'"$sout"$'\n'"stderr:"$'\n'"$serr"
}
# names <text> <fixed string>: the text holds the string.
names() { if grep -qF -- "$3" <<<"$2"; then ok; else bad "$1 (wanted '$3' in stderr)"; fi; }
# refused <name> <path> <function args...>: exit 1, nothing on stdout, the path named on stderr.
refused() {
  local n=$1 p=$2; shift 2
  call "$@"
  code "$n: exit 1" 1
  eq "$n: nothing on stdout" "$sout" ""
  names "$n: names the path" "$serr" "$p"
}
# accepted <name> <function args...>: exit 0, nothing on stdout or stderr.
accepted() {
  local n=$1; shift
  call "$@"
  code "$n: exit 0" 0
  eq "$n: prints nothing" "$sout$serr" ""
}
lines() { local IFS=$'\n'; printf '%s' "$*"; }   # lines <items...>: one a line, no trailing newline
nonblank() { grep -v '^[[:space:]]*$' -- "$@" || true; }

# --- sourcing ---
run bash -c 'set -euo pipefail; cd /; . "$1"
  declare -F ki_rules_check ki_rules_order ki_block_body ki_expand ki_tilde >/dev/null && echo DEFINED' _ "$LIB"
eq "sourcing from / prints nothing but the probe" "$out" "DEFINED"
code "sourcing under set -euo pipefail exits 0" 0

# --- the kits and cores ---
WEBD="$CORE/tests/mocks/web"
WEB_RULES=$(KIT_ADAPTER="$WEBD/kit/adapter.conf" kit-info get INSTALL_RULES) || exit 2
eq "the web mock's INSTALL_RULES comes from kit-info already expanded" "$WEB_RULES" "$WEBD/kit/rules.md"

K="$WORK/kd"                                   # a kit directory: a copy of the web mock's, plus files the cases need
mkdir -p "$K" "$WORK/outside" "$WORK/kd-evil/kit"
cp -R "$WEBD/kit" "$K/kit"
mkdir -p "$K/rules" "$K/kit/docs"
printf '# Extra kit rules\n- synthetic\n' > "$K/kit/extra.md"
printf '# More kit rules\n' > "$K/kit/docs/more.md"
printf '# Outside\n' > "$WORK/outside/secret.md"
printf '# Evil sibling\n' > "$WORK/kd-evil/kit/rules.md"
ln -s "$WORK/outside/secret.md" "$K/kit/link-out.md"
ln -s rules.md "$K/kit/link-in.md"
ln -s "$WORK/outside" "$K/kit/outdir"
ln -s "$K" "$WORK/kdlink"
for n in CORE-RULES.md WORKFLOW-RULES.md a-alpha.md; do printf '# %s, a kit file\n' "$n" > "$K/kit/$n"; done
printf '# CORE-RULES.md in the kit rules dir\n' > "$K/rules/CORE-RULES.md"

WC="$WORK/core"                                # a core with two non-CORE rules, made in reverse name order
mkdir -p "$WC/rules/sub"
printf '# Zeta (source)\n{{KIT_NAME}} zeta\n' > "$WC/rules/b-zeta.md"
printf '# Alpha (source)\n{{KIT_NAME}} alpha\n' > "$WC/rules/a-alpha.md"
printf '# Core (source)\n{{KIT_NAME}} core\n' > "$WC/rules/CORE-RULES.md"
printf 'not a rules file\n' > "$WC/rules/notes.txt"
printf '# nested, not a rules file\n' > "$WC/rules/sub/c-nested.md"

K2="$WORK/kit2"                                # a kit with two rules files, given z-first then a-second
mkdir -p "$K2/kit" "$K2/rules"
printf '# Z first (source)\n' > "$K2/kit/z-first.md"
printf '# A second (source)\n' > "$K2/rules/a-second.md"

IH="$HOME/.local/share/mock-rules-home" IHT="~/.local/share/mock-rules-home"

# --- R10: accepted ---
accepted "the web mock's INSTALL_RULES" ki_rules_check "$CORE" "$WEBD" "$WEB_RULES"
accepted "no INSTALL_RULES" ki_rules_check "$CORE" "$K"
accepted "several good paths" ki_rules_check "$CORE" "$K" "$K/kit/rules.md" "$K/kit/extra.md" "$K/kit/docs/more.md"
accepted "a symlink to a file inside the kit" ki_rules_check "$CORE" "$K" "$K/kit/link-in.md"
accepted "a .. that stays inside the kit" ki_rules_check "$CORE" "$K" "$K/kit/docs/../rules.md"
accepted "a kit directory reached through a symlink" ki_rules_check "$CORE" "$WORK/kdlink" "$WORK/kdlink/kit/rules.md"
accepted "a name only another core has" ki_rules_check "$CORE" "$K" "$K/kit/a-alpha.md"
accepted "the \$WORK core's kit, two files" ki_rules_check "$WC" "$K2" "$K2/kit/z-first.md" "$K2/rules/a-second.md"

# --- R10: refused, naming the path ---
refused "a path that doesn't exist" "$K/kit/missing.md" ki_rules_check "$CORE" "$K" "$K/kit/missing.md"
refused "a directory" "$K/kit/docs" ki_rules_check "$CORE" "$K" "$K/kit/docs"
refused "a file outside the kit" "$WORK/outside/secret.md" ki_rules_check "$CORE" "$K" "$WORK/outside/secret.md"
refused "a sibling whose name starts with the kit's" "$WORK/kd-evil/kit/rules.md" \
  ki_rules_check "$CORE" "$K" "$WORK/kd-evil/kit/rules.md"
refused "out of the kit through .." "$K/kit/../../outside/secret.md" \
  ki_rules_check "$CORE" "$K" "$K/kit/../../outside/secret.md"
refused "a symlink to a file outside" "$K/kit/link-out.md" ki_rules_check "$CORE" "$K" "$K/kit/link-out.md"
refused "through a symlinked directory outside" "$K/kit/outdir/secret.md" \
  ki_rules_check "$CORE" "$K" "$K/kit/outdir/secret.md"
refused "the name CORE-RULES.md, in kit/" "$K/kit/CORE-RULES.md" ki_rules_check "$CORE" "$K" "$K/kit/CORE-RULES.md"
refused "the name CORE-RULES.md, in rules/" "$K/rules/CORE-RULES.md" ki_rules_check "$CORE" "$K" "$K/rules/CORE-RULES.md"
refused "the name WORKFLOW-RULES.md" "$K/kit/WORKFLOW-RULES.md" ki_rules_check "$CORE" "$K" "$K/kit/WORKFLOW-RULES.md"
refused "a name the given core's rules hold" "$K/kit/a-alpha.md" ki_rules_check "$WC" "$K" "$K/kit/a-alpha.md"
refused "one bad path among good ones" "$K/kit/link-out.md" \
  ki_rules_check "$CORE" "$K" "$K/kit/rules.md" "$K/kit/link-out.md" "$K/kit/extra.md"
hasnt "one bad path among good ones: the good ones aren't blamed" "kit/extra\.md"

run bash -c 'set -euo pipefail; . "$LIB"; r=0; ki_rules_check "$1" "$2" "$2/kit/missing.md" 2>/dev/null || r=$?
  echo "returned $r"' _ "$CORE" "$K"
eq "a refusal returns 1 to the caller rather than exiting" "$out" "returned 1"

# --- R11: the order ---
CORE_OTHERS=()                                 # the real core's rules other than CORE-RULES.md, by name
while IFS= read -r n; do [[ $n == CORE-RULES.md ]] || CORE_OTHERS+=("$IH/rules/$n"); done \
  < <(cd "$CORE/rules" && LC_ALL=C ls -- *.md)
call ki_rules_order "$CORE" "$WEBD" "$IHT" "$WEB_RULES"
code "real core and the web mock: exit 0" 0
eq "real core and the web mock: the core's others, the kit's rules.md, then CORE-RULES.md" "$sout" \
  "$(lines "${CORE_OTHERS[@]}" "$IH/kit/rules.md" "$IH/rules/CORE-RULES.md")"
eq "real core and the web mock: WORKFLOW-RULES.md first" "$(head -n 1 <<<"$sout")" "$IH/rules/WORKFLOW-RULES.md"
eq "real core and the web mock: CORE-RULES.md last" "$(tail -n 1 <<<"$sout")" "$IH/rules/CORE-RULES.md"

ORDER=$(lines "$IH/rules/a-alpha.md" "$IH/rules/b-zeta.md" "$IH/kit/z-first.md" "$IH/rules/a-second.md" \
  "$IH/rules/CORE-RULES.md")
call ki_rules_order "$WC" "$K2" "$IHT" "$K2/kit/z-first.md" "$K2/rules/a-second.md"
eq "\$WORK core and kit: the core's two by name, the kit's two as given, CORE-RULES.md last" "$sout" "$ORDER"
call ki_rules_order "$WC" "$K2" "$IH" "$K2/kit/z-first.md" "$K2/rules/a-second.md"
eq "\$WORK core and kit: INSTALL_HOME given absolute, the same list" "$sout" "$ORDER"
call ki_rules_order "$WC" "$K2" "$IHT" "$K2/rules/a-second.md" "$K2/kit/z-first.md"
eq "\$WORK core and kit: the kit's files reversed come out reversed, not sorted" "$sout" \
  "$(lines "$IH/rules/a-alpha.md" "$IH/rules/b-zeta.md" "$IH/rules/a-second.md" "$IH/kit/z-first.md" \
    "$IH/rules/CORE-RULES.md")"
call ki_rules_order "$WC" "$K2" "$IHT"
eq "\$WORK core, no kit files: the core's two, then CORE-RULES.md" "$sout" \
  "$(lines "$IH/rules/a-alpha.md" "$IH/rules/b-zeta.md" "$IH/rules/CORE-RULES.md")"

# --- R11: the Claude body ---
call ki_block_body claude "$WC" "$K2" "$IHT" "$K2/kit/z-first.md" "$K2/rules/a-second.md"
code "the Claude body: exit 0" 0
eq "the Claude body: one @ line a file, in ~/ form, in the order" "$sout" \
  "$(lines "@$IHT/rules/a-alpha.md" "@$IHT/rules/b-zeta.md" "@$IHT/kit/z-first.md" "@$IHT/rules/a-second.md" \
    "@$IHT/rules/CORE-RULES.md")"
hasnt "the Claude body: no absolute \$HOME path" "$HOME"
call ki_block_body claude "$CORE" "$WEBD" "$IHT" "$WEB_RULES"
eq "the Claude body, real core and the web mock" "$sout" \
  "$(for f in "${CORE_OTHERS[@]}" "$IH/kit/rules.md" "$IH/rules/CORE-RULES.md"; do printf '@~/%s\n' "${f#"$HOME"/}"; done)"
call ki_block_body claude "$WC" "$K2" "$WORK/elsewhere" "$K2/kit/z-first.md"
eq "the Claude body: an install home outside \$HOME stays absolute" "$sout" \
  "$(lines "@$WORK/elsewhere/rules/a-alpha.md" "@$WORK/elsewhere/rules/b-zeta.md" "@$WORK/elsewhere/kit/z-first.md" \
    "@$WORK/elsewhere/rules/CORE-RULES.md")"

# --- R12: the Codex body ---
# The installed copies differ from the sources (rendered, and with blank lines and indentation inside), so the body
# must come from them.
mkdir -p "$IH/rules" "$IH/kit"
printf '# Alpha (installed)\nmock-kit alpha\n\n  indented alpha line\n' > "$IH/rules/a-alpha.md"
printf '# Zeta (installed)\nmock-kit zeta\n' > "$IH/rules/b-zeta.md"
printf '# Z first (installed)\n- one\n\n- two\n\n' > "$IH/kit/z-first.md"
printf '# A second (installed)\nlast line without a newline' > "$IH/rules/a-second.md"
printf '# Core (installed)\nmock-kit core\n' > "$IH/rules/CORE-RULES.md"
INST=("$IH/rules/a-alpha.md" "$IH/rules/b-zeta.md" "$IH/kit/z-first.md" "$IH/rules/a-second.md" "$IH/rules/CORE-RULES.md")
# codex_body_is <name> <files...>: the body ($WORK/c.out) is the files' contents in that order, blank lines between.
codex_body_is() {
  local n=$1 f body all="" missing=""; shift
  body=$(cat "$WORK/c.out")
  for f in "$@"; do [[ $body == *"$(cat -- "$f")"* ]] || missing+=" $f"; done
  eq "$n: each file's text is in it whole" "$missing" ""
  for f in "$@"; do all+=$(nonblank "$f")$'\n'; done
  eq "$n: its non-blank lines are the files' lines, in order" "$(nonblank "$WORK/c.out")" "${all%$'\n'}"
}
call ki_block_body codex "$WC" "$K2" "$IHT" "$K2/kit/z-first.md" "$K2/rules/a-second.md"
code "the Codex body: exit 0" 0
codex_body_is "the Codex body" "${INST[@]}"
hasnt "the Codex body: no @ import line" '^@'
hasnt "the Codex body: not the source templates" '\(source\)|\{\{KIT_NAME\}\}'

IH2="$HOME/.local/share/mock-rules-real"       # the real rules and the web mock's rules.md, as installed copies
mkdir -p "$IH2/rules" "$IH2/kit"
cp "$CORE"/rules/*.md "$IH2/rules/"
cp "$WEB_RULES" "$IH2/kit/rules.md"
REAL=()
for f in "${CORE_OTHERS[@]}"; do REAL+=("$IH2/rules/${f##*/}"); done
REAL+=("$IH2/kit/rules.md" "$IH2/rules/CORE-RULES.md")
call ki_block_body codex "$CORE" "$WEBD" "~/.local/share/mock-rules-real" "$WEB_RULES"
code "the Codex body, real core and the web mock: exit 0" 0
codex_body_is "the Codex body, real core and the web mock" "${REAL[@]}"
hasnt "the Codex body, real core and the web mock: no @ import line" '^@'

IH3="$HOME/.local/share/mock-rules-partial"    # one installed copy missing
mkdir -p "$IH3/rules" "$IH3/kit"
cp "$IH/rules/a-alpha.md" "$IH/rules/CORE-RULES.md" "$IH3/rules/"
cp "$IH/kit/z-first.md" "$IH3/kit/"
refused "the Codex body with an installed copy missing" "$IH3/rules/b-zeta.md" \
  ki_block_body codex "$WC" "$K2" "$IH3" "$K2/kit/z-first.md"
call ki_block_body bogus "$WC" "$K2" "$IHT"
code "an unknown mode: exit 1" 1
eq "an unknown mode: nothing on stdout" "$sout" ""

# --- both bodies through ki_put_block ---
run bash -c 'set -euo pipefail; . "$LIB"; . "$BLOCK_LIB"
  ki_block_body claude "$@" | ki_put_block "$HOME/.claude/CLAUDE.md" mock-kit -
  ki_block_body codex "$@" | ki_put_block "$HOME/.codex/AGENTS.md" mock-kit -' _ "$WC" "$K2" "$IHT" \
  "$K2/kit/z-first.md" "$K2/rules/a-second.md"
code "both bodies through ki_put_block: exit 0" 0
out=$(cat "$HOME/.claude/CLAUDE.md" 2>&1)
eq "the Claude block is the markers around the imports" "$out" \
  "$(lines "<!-- mock-kit:begin -->" "@$IHT/rules/a-alpha.md" "@$IHT/rules/b-zeta.md" "@$IHT/kit/z-first.md" \
    "@$IHT/rules/a-second.md" "@$IHT/rules/CORE-RULES.md" "<!-- mock-kit:end -->")"
out=$(cat "$HOME/.codex/AGENTS.md" 2>&1)
eq "the Codex block starts with the begin marker" "$(head -n 1 <<<"$out")" "<!-- mock-kit:begin -->"
eq "the Codex block ends with the end marker" "$(tail -n 1 <<<"$out")" "<!-- mock-kit:end -->"
has "the Codex block holds the installed text" 'A second \(installed\)'
hasnt "the Codex block holds no @ import line" '^@'

finish
