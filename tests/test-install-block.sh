#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-install T7 (R11's markers, R13 [PROPERTY], R14, R29's block half): lib/install/block.sh, the shared-rules block
# the installer writes into ~/.claude/CLAUDE.md and the Codex rules file (design.md, "The shared-rules block", Failure
# modes). Every case runs under tests/lib.sh's throwaway HOME, never the real one. Synthetic data only. Needs no git
# history.
#
# The contract (T8, T12 and S4b's installer call it as written here):
#   Sourcing lib/install/block.sh sources lib/install/common.sh, found next to it whatever the cwd, and otherwise
#   defines functions only; it prints nothing. ki_put_block works under set -euo pipefail.
#
#   ki_put_block <file> <kit name> [<body file> | -]
#     Puts the kit's block into <file>. The body comes from <body file>, or from stdin when the third argument is - or
#     absent. The block is three parts, each ending in a newline:
#         <!-- <kit name>:begin -->
#         <the body, its trailing newlines removed (everything else as given)>
#         <!-- <kit name>:end -->
#     The kit name is matched literally (a . is a dot, not any character). A marker is ours only as a whole line,
#     exactly: text before or after it on the line (a space too), or another kit's name, isn't ours.
#     - No marker of ours in <file>: the block goes at the end. The text above keeps its bytes, apart from its trailing
#       blank lines (empty, or spaces and tabs only), which are trimmed; a last line without a newline gets one. Then
#       exactly one blank line, if any text is left above, then the block. A missing or empty (or all-blank) <file>
#       ends up holding only the block. Missing parent directories are created (~/.codex may not exist yet).
#     - Exactly one begin of ours and one end of ours after it: the block is replaced where it is. Everything after
#       the end marker keeps its bytes (a missing final newline stays missing); the text before keeps its bytes apart
#       from the blank lines directly above the begin marker, which become exactly one when there's text above (none
#       when there isn't). So another kit's block, before or after ours, is kept as it is, and putting the same body
#       twice gives the same bytes (R29).
#     - Any other arrangement of our markers (R14): a lone begin, a lone end, an end before a begin, two begins, two
#       ends, two blocks of ours: <file> is left untouched (same bytes, not rewritten), one warning is kept with ki_warn
#       naming <file> (as given) and the word "marker", and it returns 0, so the installer goes on. Call it in the
#       installer's own shell, never inside $(...): a subshell's warning is lost.
#     - A symlinked <file> is written through: the link stays, its target gets the new text. An existing file keeps
#       its permission bits.
#     - Writing is a temp file in <file>'s directory, renamed over it: <file> is never truncated or half-written, and
#       a successful write leaves no other file behind.
#     stdout: nothing, ever. Returns 0 (written, or skipped with the warning above), or 1 when refused, with one line
#     on stderr naming the reason, <file> untouched and nothing left beside it. It returns, never exits. Refused: an
#     argument count other than 2 or 3; an empty <file> or kit name; a body file that's missing or unreadable; a body
#     holding one of our own marker lines (the next run would find two); <file> (or its link's target) existing and
#     not a regular file; and any write that fails (a directory it can't write, say).
#
# The cases:
#   - sourcing: from another directory, prints nothing, defines ki_put_block and common.sh's ki_warn and ki_warnings;
#   - a missing file (and its missing directory) is created holding only the block; an empty and an all-blank file
#     too; the body from a file, from stdin and from -, the same bytes; trailing newlines of the body dropped;
#   - text above gets exactly one blank line, then the block: plain text, trailing blank lines (empty, spaces, tabs)
#     trimmed, a last line without a newline, trailing spaces on a text line kept;
#   - a second put replaces the block where it is, the file otherwise byte-identical; the same put again gives the
#     same bytes; a file never holds two of ours;
#   - another kit's block, before or after ours, kept as it is (and a kit name whose . would match it as a regex);
#   - R14: a lone begin (text after it kept), a lone end, an end before a begin, two begins, two blocks of ours: the
#     file untouched and not rewritten, one warning, exit 0, and a following put on a good file still works;
#   - markers inside a line, indented, or another kit's, don't count;
#   - the blank lines directly above an existing block become exactly one;
#   - a symlinked file written through; the mode of an existing file kept; the file replaced by rename;
#   - refusals: argument counts, an empty kit name, a missing body file, our marker in the body, a directory as the
#     file, a directory it can't write: exit 1, a line on stderr, the file and its directory unchanged;
#   - [PROPERTY] R13 over seeded surrounding text (blank lines, spaces and tabs, trailing spaces, no final newline,
#     markers mid-line, other kits' blocks), three puts with text added after the block between them: the text
#     outside survives byte for byte apart from the trailing blank lines above, with exactly one blank line before
#     the block, one block of ours, and the third put (same body) giving the same bytes.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
LIB="$CORE/lib/install/block.sh"
K=mock.kit                                   # our kit: the . must match only a dot
O=mockXkit                                   # another kit, which a regex . would take for ours
B="<!-- $K:begin -->" E="<!-- $K:end -->"
OB="<!-- $O:begin -->" OE="<!-- $O:end -->"
SEED=${SEED:-5113}                           # fixed: the same generated cases every run
PO="$WORK/put.stdout" PE="$WORK/put.stderr"
export PO PE
mkdir -p "$WORK/scratch" "$WORK/in" "$HOME/.claude"

[[ -f $LIB ]] || { out="lib/install/block.sh doesn't exist"; bad "lib/install/block.sh exists"; }

# put <args...>: ki_put_block in a child bash under set -euo pipefail, from a scratch directory, stdin passed on. out
# holds "rc=<n>", then "warn: <line>" for each kept warning, "stdout: ..." and "stderr: ..." lines.
put() {
  run bash -c '
    set -euo pipefail
    cd "$WORK/scratch"
    . "$1"; shift
    r=0; ki_put_block "$@" >"$PO" 2>"$PE" || r=$?
    printf "rc=%s\n" "$r"
    ki_warnings | sed "s/^/warn: /"
    sed "s/^/stdout: /" "$PO"; sed "s/^/stderr: /" "$PE"' _ "$LIB" "$@"
}
export WORK
# same <name> <file> <expected file>: the bytes match.
same() {
  if cmp -s -- "$2" "$3"; then ok
  else out="got:"$'\n'"$(od -c -- "$2" 2>&1 | head -n 20)"$'\n'"wanted:"$'\n'"$(od -c -- "$3" | head -n 20)"; bad "$1"; fi
}
# want <file> <text>: write <text> (printf %s, so no newline is added) as an expected file.
want() { printf '%s' "$2" > "$1"; }
# blk <body>: our block around <body> (one line or several, no trailing newline).
blk() { printf '%s\n%s\n%s\n' "$B" "$1" "$E"; }
inode() { stat -c %i -- "$1" 2>/dev/null || stat -f %i -- "$1"; }
modes() { stat -c %a -- "$1" 2>/dev/null || stat -f %Lp -- "$1"; }
listing() { (cd "$1" && LC_ALL=C ls -A); }
count_line() { grep -cxF -- "$2" "$1"; }   # count_line <file> <line>: whole-line matches

printf '@~/.local/share/mock.kit/rules/WORKFLOW-RULES.md\n@~/.local/share/mock.kit/rules/CORE-RULES.md\n' > "$WORK/in/body1"
printf 'rule one\n\n  indented rule\n@~/x/CORE-RULES.md\n\n\n' > "$WORK/in/body2"   # trailing newlines get dropped
BODY1=$'@~/.local/share/mock.kit/rules/WORKFLOW-RULES.md\n@~/.local/share/mock.kit/rules/CORE-RULES.md'
BODY2=$'rule one\n\n  indented rule\n@~/x/CORE-RULES.md'
X="$WORK/expected"

# --- sourcing ---
run bash -c 'set -euo pipefail; cd /; . "$1"; declare -F ki_put_block ki_warn ki_warnings >/dev/null && echo DEFINED' _ "$LIB"
eq "sourcing from / prints nothing but the probe" "$out" "DEFINED"
code "sourcing under set -euo pipefail exits 0" 0

# --- a missing file: created, holding only the block ---
F="$HOME/.codex/AGENTS.md"
put "$F" "$K" "$WORK/in/body1"
has "a missing file: exit 0" '^rc=0$'
hasnt "a missing file: no warning" '^warn: '
hasnt "a missing file: nothing on stdout" '^stdout: '
blk "$BODY1" > "$X"; same "a missing file (and directory) holds only the block" "$F" "$X"
eq "nothing else is left beside it" "$(listing "$HOME/.codex")" "AGENTS.md"

F="$HOME/.claude/stdin.md"
put "$F" "$K" < "$WORK/in/body1"
has "the body from stdin: exit 0" '^rc=0$'
same "the body from stdin: the same bytes as from a file" "$F" "$X"
F="$HOME/.claude/dash.md"
put "$F" "$K" - < "$WORK/in/body2"
has "the body from -: exit 0" '^rc=0$'
blk "$BODY2" > "$X"; same "the body from -: its trailing newlines dropped, the rest as given" "$F" "$X"

F="$HOME/.claude/empty.md"; : > "$F"
put "$F" "$K" "$WORK/in/body1"
blk "$BODY1" > "$X"; same "an empty file ends up holding only the block" "$F" "$X"
F="$HOME/.claude/blank.md"; printf '\n  \n\t\n\n' > "$F"
put "$F" "$K" "$WORK/in/body1"
same "an all-blank file ends up holding only the block" "$F" "$X"

# --- text above: one blank line, then the block ---
F="$HOME/.claude/CLAUDE.md"
printf '# My notes\nkeep this  \n' > "$F"
put "$F" "$K" "$WORK/in/body1"
has "text above: exit 0" '^rc=0$'
{ printf '# My notes\nkeep this  \n\n'; blk "$BODY1"; } > "$X"; same "text above: exactly one blank line, then the block" "$F" "$X"
cp "$X" "$WORK/first"

F2="$HOME/.claude/trail.md"
printf 'top\n\n\n   \n\t\n\n' > "$F2"
put "$F2" "$K" "$WORK/in/body1"
{ printf 'top\n\n'; blk "$BODY1"; } > "$X"; same "trailing blank lines (empty, spaces, tabs) become one" "$F2" "$X"
F3="$HOME/.claude/noeol.md"
printf 'first\nlast line, no newline  ' > "$F3"
put "$F3" "$K" "$WORK/in/body1"
{ printf 'first\nlast line, no newline  \n\n'; blk "$BODY1"; } > "$X"; same "a last line without a newline gets one, then one blank line" "$F3" "$X"
F4="$HOME/.claude/noeol-blank.md"
printf 'words\n\n  ' > "$F4"
put "$F4" "$K" "$WORK/in/body1"
{ printf 'words\n\n'; blk "$BODY1"; } > "$X"; same "an unterminated blank last line is trimmed too" "$F4" "$X"

# --- a second put replaces the block where it is ---
F="$HOME/.claude/CLAUDE.md"
ino=$(inode "$F")
put "$F" "$K" "$WORK/in/body2"
has "a second put: exit 0" '^rc=0$'
hasnt "a second put: no warning" '^warn: '
{ printf '# My notes\nkeep this  \n\n'; blk "$BODY2"; } > "$X"; same "a second put replaces the block, the rest byte-identical" "$F" "$X"
if [[ $(inode "$F") != "$ino" ]]; then ok; else out="inode $ino before and after"; bad "the file is replaced by a rename, not rewritten in place"; fi
put "$F" "$K" "$WORK/in/body1"
same "putting the first body back gives the first bytes" "$F" "$WORK/first"
cp "$F" "$WORK/again"; put "$F" "$K" "$WORK/in/body1"
same "the same put twice gives the same bytes (R29)" "$F" "$WORK/again"
eq "a file never holds two of our begin markers" "$(count_line "$F" "$B")" 1
eq "a file never holds two of our end markers" "$(count_line "$F" "$E")" 1
eq "nothing else is left beside it" "$(listing "$HOME/.claude")" "$(printf '%s\n' CLAUDE.md blank.md dash.md empty.md noeol-blank.md noeol.md stdin.md trail.md)"

# User text added after the block stays after it, byte for byte, no final newline included.
printf 'after the block\n\n  spaced\nno newline' >> "$F"
cp "$F" "$WORK/before"
put "$F" "$K" "$WORK/in/body2"
{ printf '# My notes\nkeep this  \n\n'; blk "$BODY2"; printf 'after the block\n\n  spaced\nno newline'; } > "$X"
same "text after the block is kept byte for byte, its missing final newline too" "$F" "$X"

# --- another kit's block is kept ---
F="$HOME/.claude/other-before.md"
want "$F" "intro"$'\n\n'"$OB"$'\nother rules\n'"$OE"$'\n\n'"$B"$'\nold body\n'"$E"$'\ntail\n'
put "$F" "$K" "$WORK/in/body1"
want "$X" "intro"$'\n\n'"$OB"$'\nother rules\n'"$OE"$'\n\n'"$(blk "$BODY1")"$'\ntail\n'
same "another kit's block before ours is kept as it is" "$F" "$X"
F="$HOME/.claude/other-after.md"
want "$F" "$B"$'\nold body\n'"$E"$'\n\n'"$OB"$'\nother rules\n'"$OE"$'\nlast'
put "$F" "$K" "$WORK/in/body2"
want "$X" "$(blk "$BODY2")"$'\n\n'"$OB"$'\nother rules\n'"$OE"$'\nlast'
same "another kit's block after ours is kept as it is, ours stays first" "$F" "$X"
F="$HOME/.claude/other-only.md"
want "$F" "$OB"$'\nother rules\n'"$OE"$'\n'
put "$F" "$K" "$WORK/in/body1"
want "$X" "$OB"$'\nother rules\n'"$OE"$'\n\n'"$(blk "$BODY1")"$'\n'
same "with only another kit's block, ours goes after it, one blank line between" "$F" "$X"
put "$F" "$O" "$WORK/in/body2"
want "$X" "$OB"$'\n'"$BODY2"$'\n'"$OE"$'\n\n'"$(blk "$BODY1")"$'\n'
same "the other kit's put replaces its own block and keeps ours" "$F" "$X"

# --- R14: our markers that don't pair up ---
r14() {  # r14 <name> <text>: the file is left untouched, with one warning naming it, and exit 0
  local f="$HOME/.claude/r14.md" ino
  rm -f "$f"; want "$f" "$2"; cp "$f" "$WORK/r14.orig"; ino=$(inode "$f")
  put "$f" "$K" "$WORK/in/body1"
  has "$1: exit 0" '^rc=0$'
  same "$1: the file is untouched" "$f" "$WORK/r14.orig"
  eq "$1: the file isn't rewritten" "$(inode "$f")" "$ino"
  eq "$1: exactly one warning" "$(grep -c '^warn: ' <<<"$out")" 1
  has "$1: the warning names the file and the marker" "^warn: .*$f.*[Mm]arker|^warn: .*[Mm]arker.*$f"
  hasnt "$1: nothing on stdout" '^stdout: '
  eq "$1: nothing left beside it" "$(listing "$HOME/.claude")" "$(printf '%s\n' CLAUDE.md blank.md dash.md empty.md noeol-blank.md noeol.md other-after.md other-before.md other-only.md r14.md stdin.md trail.md)"
}
r14 "a lone begin" "intro"$'\n'"$B"$'\nuser text after it\nmore user text\n'
r14 "a lone begin, last line" "intro"$'\n'"$B"
r14 "a lone end" "intro"$'\n'"$E"$'\nuser text\n'
r14 "an end before a begin" "intro"$'\n'"$E"$'\nmiddle\n'"$B"$'\nend text\n'
r14 "two begins, one end" "$B"$'\n'"$B"$'\nx\n'"$E"$'\n'
r14 "a pair, then a lone begin" "$B"$'\nx\n'"$E"$'\nuser\n'"$B"$'\nmore user\n'
r14 "two blocks of ours" "$B"$'\nx\n'"$E"$'\n\n'"$B"$'\ny\n'"$E"$'\n'
r14 "our end inside another kit's block, no begin" "$OB"$'\n'"$E"$'\n'"$OE"$'\n'

# The installer goes on: a skip, then a good file, in one shell; the warning kept, the good file written.
G="$HOME/.claude/good.md"; printf 'fine\n' > "$G"
want "$HOME/.claude/r14.md" "$B"$'\nnever closed\n'
run bash -c '
  set -euo pipefail
  . "$1"
  ki_put_block "$2" "$3" "$4"; ki_put_block "$5" "$3" "$4"
  echo DONE; ki_warnings | sed "s/^/warn: /"' _ "$LIB" "$HOME/.claude/r14.md" "$K" "$WORK/in/body1" "$G"
has "after a skip the caller goes on" '^DONE$'
eq "after a skip and a write, one warning" "$(grep -c '^warn: ' <<<"$out")" 1
{ printf 'fine\n\n'; blk "$BODY1"; } > "$X"; same "the good file after a skipped one is written" "$G" "$X"
rm -f "$G" "$HOME/.claude/r14.md"

# --- markers inside a line, indented, or another kit's, don't count ---
F="$HOME/.claude/inline.md"
want "$F" "see $B here"$'\n'"$E trailing"$'\n'" $B"$'\n'"$E "$'\n'"<!-- MOCK.KIT:begin -->"$'\n'"$OB"$'\n'"$OE"$'\n'"<!-- mock.kit:begin --> <!-- mock.kit:end -->"$'\n'
cp "$F" "$WORK/inline.orig"
put "$F" "$K" "$WORK/in/body1"
has "markers mid-line: exit 0" '^rc=0$'
hasnt "markers mid-line: no warning" '^warn: '
{ cat "$WORK/inline.orig"; printf '\n'; blk "$BODY1"; } > "$X"
same "markers mid-line, indented, with a trailing space, another case or another kit's don't count" "$F" "$X"
put "$F" "$K" "$WORK/in/body2"
{ cat "$WORK/inline.orig"; printf '\n'; blk "$BODY2"; } > "$X"
same "and the next put still finds only the whole-line block" "$F" "$X"

# --- the blank lines directly above an existing block become exactly one ---
F="$HOME/.claude/gap.md"
want "$F" "text"$'\n\n\n  \n'"$B"$'\nold\n'"$E"$'\nafter\n'
put "$F" "$K" "$WORK/in/body1"
want "$X" "text"$'\n\n'"$(blk "$BODY1")"$'\nafter\n'
same "several blank lines above an existing block become one" "$F" "$X"
want "$F" "text"$'\n'"$B"$'\nold\n'"$E"$'\n'
put "$F" "$K" "$WORK/in/body1"
want "$X" "text"$'\n\n'"$(blk "$BODY1")"$'\n'
same "no blank line above an existing block becomes one" "$F" "$X"
want "$F" $'\n\n'"$B"$'\nold\n'"$E"$'\nafter'
put "$F" "$K" "$WORK/in/body1"
want "$X" "$(blk "$BODY1")"$'\nafter'
same "blank lines above a block with no text above go" "$F" "$X"

# --- a symlinked file, the mode, the rename ---
mkdir -p "$WORK/dotfiles"; printf 'linked notes\n' > "$WORK/dotfiles/CLAUDE.md"
L="$HOME/.claude/linked.md"; ln -s "$WORK/dotfiles/CLAUDE.md" "$L"
put "$L" "$K" "$WORK/in/body1"
has "a symlinked file: exit 0" '^rc=0$'
if [[ -L $L ]]; then ok; else bad "a symlinked file stays a symlink"; fi
eq "a symlinked file points where it did" "$(readlink "$L")" "$WORK/dotfiles/CLAUDE.md"
{ printf 'linked notes\n\n'; blk "$BODY1"; } > "$X"; same "a symlinked file's target gets the block" "$WORK/dotfiles/CLAUDE.md" "$X"
eq "nothing is left beside the target" "$(listing "$WORK/dotfiles")" "CLAUDE.md"
F="$HOME/.claude/private.md"; printf 'private\n' > "$F"; chmod 600 "$F"
put "$F" "$K" "$WORK/in/body1"
eq "an existing file keeps its permission bits" "$(modes "$F")" 600
chmod 640 "$F"; put "$F" "$K" "$WORK/in/body2"
eq "an existing file keeps its permission bits on a replace" "$(modes "$F")" 640

# --- refusals: exit 1, a line on stderr, nothing changed ---
D="$WORK/refuse"; mkdir -p "$D"; F="$D/CLAUDE.md"; printf 'mine\n' > "$F"; cp "$F" "$WORK/refuse.orig"
refused() {  # refused <name>: after a put, exit 1, a reason on stderr, nothing on stdout, the file and its directory unchanged
  has "$1: exit 1" '^rc=1$'
  has "$1: a reason on stderr" '^stderr: .+'
  hasnt "$1: nothing on stdout" '^stdout: '
  hasnt "$1: no warning" '^warn: '
  same "$1: the file is unchanged" "$F" "$WORK/refuse.orig"
  eq "$1: nothing left beside it" "$(listing "$D")" "${2:-CLAUDE.md}"
}
put; refused "no arguments"
put "$F"; refused "one argument"
put "$F" "$K" "$WORK/in/body1" extra; refused "four arguments"
put "$F" "" "$WORK/in/body1"; refused "an empty kit name"
put "" "$K" "$WORK/in/body1"; refused "an empty file name"
put "$F" "$K" "$WORK/in/missing"; refused "a missing body file"
printf 'a rule\n%s\nanother\n' "$B" > "$WORK/in/badbody"
put "$F" "$K" "$WORK/in/badbody"; refused "a body holding our begin marker line"
printf 'a rule\n%s\n' "$E" > "$WORK/in/badbody"
put "$F" "$K" - < "$WORK/in/badbody"; refused "a body holding our end marker line"
mkdir "$D/adir"
put "$D/adir" "$K" "$WORK/in/body1"; refused "a directory as the file" "$(printf '%s\n' CLAUDE.md adir)"
rmdir "$D/adir"
chmod 555 "$D"
put "$F" "$K" "$WORK/in/body1"; refused "a directory it can't write (the write fails)"
chmod 755 "$D"

# --- [PROPERTY] R13: the text outside survives three puts ---
# gen_text: random user text in GT: blank lines (empty, spaces, tabs), text with trailing spaces, our markers mid-line
# or indented, another kit's block, no final newline sometimes, an unterminated tail sometimes. Never a whole-line
# marker of ours.
gen_text() {
  local n i
  GT=""; n=$((RANDOM % 7))
  for ((i = 0; i < n; i++)); do
    case $((RANDOM % 13)) in
      0|1) GT+=$'\n' ;;
      2) GT+=$'   \n' ;;
      3) GT+=$'\t \n' ;;
      4) GT+="# Notes $RANDOM"$'\n' ;;
      5) GT+="keep this line  "$'\n' ;;
      6) GT+="see $B inline"$'\n' ;;
      7) GT+="$E trailing"$'\n' ;;
      8) GT+=" $B"$'\n' ;;
      9) GT+="$OB"$'\n'"other rule $RANDOM"$'\n'"$OE"$'\n' ;;
      10) GT+='100% \n `x` @~/r.md *glob* $HOME'$'\n' ;;
      11) GT+=$'\t-\tindented item\n' ;;
      12) GT+="$E "$'\n' ;;
    esac
  done
  if (( RANDOM % 3 == 0 )); then GT=${GT%$'\n'}; fi
  case $((RANDOM % 5)) in 0) GT+="tail $RANDOM" ;; 1) GT+="  " ;; esac
}
# gen_body: a random body in GB (its last line non-blank) and the same with 0-3 trailing newlines in GBF.
gen_body() {
  local n i
  GB=""; n=$((1 + RANDOM % 4))
  for ((i = 0; i < n; i++)); do
    case $((RANDOM % 5)) in
      0) GB+="@~/.local/share/mock.kit/rules/R$RANDOM.md"$'\n' ;;
      1) GB+=$'\n' ;;
      2) GB+="  rule $RANDOM, see $B"$'\n' ;;
      3) GB+=$'plain rule\twith tab\n' ;;
      4) GB+="# Heading $RANDOM"$'\n' ;;
    esac
  done
  GB+="@~/.local/share/mock.kit/rules/CORE-RULES.md"
  GBF=$GB
  for ((i = RANDOM % 4; i > 0; i--)); do GBF+=$'\n'; done
}
# above <text>: what R13 keeps of the text above an appended block, in AB: the text, its trailing blank lines trimmed,
# a final newline added, then one blank line; nothing when no text is left.
above() {
  local t=$1 last
  [[ -n $t && $t != *$'\n' ]] && t+=$'\n'
  while [[ -n $t ]]; do
    last=${t%$'\n'}; last=${last##*$'\n'}
    [[ $last =~ ^[[:blank:]]*$ ]] || break
    t=${t%$'\n'}
    if [[ $t == *$'\n'* ]]; then t=${t%$'\n'*}$'\n'; else t=""; fi
  done
  AB=$t; [[ -n $AB ]] && AB+=$'\n'
}
RANDOM=$SEED
P="$WORK/prop" N=150 pfail=0
mkdir -p "$P"
for ((it = 1; it <= N; it++)); do
  F="$P/CLAUDE.md"; rm -f "$F"
  gen_text; T1=$GT; above "$T1"
  printf '%s' "$T1" > "$F"
  gen_body; printf '%s' "$GBF" > "$WORK/in/pb1"; B1=$GB
  gen_body; printf '%s' "$GBF" > "$WORK/in/pb2"; B2=$GB
  gen_text; T2=$GT
  put "$F" "$K" "$WORK/in/pb1"
  want "$X" "$AB$(blk "$B1")"$'\n'
  if ! grep -qx 'rc=0' <<<"$out" || ! cmp -s "$F" "$X"; then
    same "R13 seed $SEED case $it: the first put appends after exactly one blank line" "$F" "$X"; pfail=1; break
  fi
  printf '%s' "$T2" >> "$F"
  put "$F" "$K" - < "$WORK/in/pb2"
  want "$X" "$AB$(blk "$B2")"$'\n'"$T2"
  if ! grep -qx 'rc=0' <<<"$out" || ! cmp -s "$F" "$X"; then
    same "R13 seed $SEED case $it: the second put replaces in place, the text outside byte for byte" "$F" "$X"; pfail=1; break
  fi
  put "$F" "$K" "$WORK/in/pb2"
  if ! grep -qx 'rc=0' <<<"$out" || ! cmp -s "$F" "$X"; then
    same "R13 seed $SEED case $it: the third put (same body) gives the same bytes" "$F" "$X"; pfail=1; break
  fi
  if [[ $(count_line "$F" "$B") != 1 || $(count_line "$F" "$E") != 1 ]]; then
    out=$(cat "$F"); bad "R13 seed $SEED case $it: one block of ours"; pfail=1; break
  fi
  mapfile -t fl < "$F"
  for ((j = 0; j < ${#fl[@]}; j++)); do [[ ${fl[j]} == "$B" ]] && break; done
  if (( j > 0 )) && ! { [[ -z ${fl[j - 1]} ]] && (( j > 1 )) && ! [[ ${fl[j - 2]} =~ ^[[:blank:]]*$ ]]; }; then
    out=$(cat "$F"); bad "R13 seed $SEED case $it: exactly one blank line before the block"; pfail=1; break
  fi
  if grep -q '^warn: ' <<<"$out"; then bad "R13 seed $SEED case $it: no warning"; pfail=1; break; fi
done
if (( pfail )); then pass=$((pass + it - 1)); else pass=$((pass + N)); fi
eq "nothing is left beside the property's file" "$(listing "$P")" "CLAUDE.md"

finish
