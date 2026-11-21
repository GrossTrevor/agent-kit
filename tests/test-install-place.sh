#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ is a corrupt manifest line on purpose
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# core-install T4 (R15, R18 [PROPERTY], R19, R20 [PROPERTY]): lib/install/place.sh, placing agents and skills, the prune
# and the manifest (design.md, State machine and "The manifest"). Every case runs under tests/lib.sh's throwaway HOME,
# never the real one. Synthetic data only; every hash is computed at run time. Needs no git history.
#
# The contract (S4b's installer calls these as written here):
#   Sourcing lib/install/place.sh sources lib/install/common.sh (found next to it, whatever the cwd) and otherwise
#   defines functions only; it prints nothing. Both functions work under set -euo pipefail, return (never exit), and
#   keep no state between calls but the files they're given, so they can run inside $(...). They don't use ki_warn:
#   what they did is on stdout, one line an event, for the installer's summary (R5).
#
#   The manifest (R19): ~/.config/<KIT_NAME>/installed.sha256, passed as an absolute path. A valid line is exactly 64
#   lowercase hex digits, one space, and an absolute path: the path is everything after the first space, byte for byte
#   (spaces, two in a row, a trailing space, tabs, backslashes, glob characters). Any other non-empty line is
#   unparseable, and is never proof that a file is ours. A last line without a newline is read. A missing manifest is
#   an empty one (the first install). The web kit's manifest (single space, absolute paths, in install order, unsorted)
#   is read as it is.
#
#   ki_place <manifest> <placed> <src> <dest>
#     One destination through design's four rows. <src> is the caller's content (a rendered .md, or any other file
#     copied byte for byte, R15). <dest> is an absolute path. <manifest> is the old manifest: only read, never changed.
#     <placed> is the new manifest so far: an absolute path to a file the caller made empty (mktemp) or that doesn't
#     exist yet; ki_place appends at most one line to it. <dest>'s recorded hash is the one on a valid line of
#     <manifest> whose path is exactly <dest> (no prefix, pattern or case folding).
#       dest missing                  -> writes it (making parent dirs; a new file gets <src>'s executable bit),
#                                        appends "<sha(src)> <dest>", prints "new <dest>"
#       dest equals <src>, byte for byte -> touches nothing, not even its mtime; appends "<sha(src)> <dest>";
#                                        prints "same <dest>"
#       differs, and its hash is <dest>'s recorded hash
#                                     -> overwrites it, appends "<sha(src)> <dest>", prints "updated <dest>"
#       differs, and another hash, no line, only an unparseable line, or <dest> isn't a regular file
#                                     -> leaves <dest> untouched (R18), appends <dest>'s old valid line verbatim if it
#                                        had one (nothing otherwise), prints "kept <dest>"
#     Exit 0 with exactly that one stdout line and nothing on stderr. Exit 1, the reason on stderr, touching neither
#     <dest> nor <placed>, when: there aren't 4 arguments, <src> isn't a readable file, <dest> isn't absolute, or
#     <manifest> exists and isn't a readable regular file.
#
#   ki_prune <manifest> <placed>
#     Run once, after every ki_place of the install. A path is "placed this time" when a valid line of <placed> has it.
#     For each line of <manifest>:
#       unparseable                 -> touches nothing; prints "bad <the line as read>"; keeps the line verbatim
#       placed this time            -> nothing (the line from <placed> is the one kept)
#       its file is missing         -> prints nothing; drops the line
#       a regular file strictly under $HOME/.claude/agents/ or $HOME/.claude/skills/ (no ., .. or empty segment) whose
#       hash is the recorded one    -> deletes it, prints "pruned <path>", drops the line; then removes the directories
#                                      left empty between it and $HOME/.claude/skills (an emptied skill dir goes;
#                                      $HOME/.claude/agents and $HOME/.claude/skills always stay)
#       anything else (edited, outside those two dirs, not a regular file)
#                                   -> keeps it, prints "kept <path>", keeps the line, so it's listed on every install
#     A file with no valid line in <manifest> is never deleted. Then it replaces <manifest> (making its dir if need be)
#     with every valid line of <placed> and every kept valid line, sorted by path in byte order (LC_ALL=C), followed by
#     the unparseable lines verbatim, in their order. <placed> is left for the caller to remove. Exit 0. Exit 1, the
#     reason on stderr, deleting nothing and leaving <manifest> as it was, when there aren't 2 arguments, <manifest>
#     isn't absolute, or <manifest> or <placed> exists and isn't a readable regular file (a missing <placed> is empty).
#
#   The installer's write-phase step 5: placed=$(mktemp); ki_place "$man" "$placed" <src> <dest> for every file; then
#   ki_prune "$man" "$placed"; rm -f "$placed". Its summary lists ki_place's "kept" as the edited files it kept,
#   ki_prune's "pruned" as pruned, and ki_prune's "kept" as "no longer installed, edited: remove it yourself".
#
# The cases:
#   - sourcing: from another directory, prints nothing, defines ki_place, ki_prune and common.sh's functions;
#   - the four destination rows (missing, equal, differs and matches, differs and matches nothing), the exact lookup,
#     a corrupt line for the destination, a destination that's a directory, the refusals; R15's bytes and modes;
#   - the three prune rows: missing (dropped), unedited under agents/ or skills/ (deleted, emptied skill dirs removed),
#     edited or outside (kept, listed every time); corrupt lines keep their files; a last line without a newline; a
#     missing manifest, a manifest that's a directory, a missing <placed>; the sorted rewrite;
#   - paths with spaces, tabs, backslashes and globs read and written correctly (R19); the web kit's format;
#   - [PROPERTY] R18 over seeded install/edit/delete sequences: an edited file is never overwritten, and the manifest
#     matches a model of design's state machine after every install;
#   - [PROPERTY] R20 over seeded trees: prune deletes exactly the unedited, unplaced manifest files under the two dirs,
#     and never an edited file, a file outside the manifest, one behind a corrupt line, or one outside the two dirs.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
LIB="$CORE/lib/install/place.sh"
SEED=7151   # fixed: the same generated cases every run
C="$HOME/.claude" A="$HOME/.claude/agents" S="$HOME/.claude/skills"
MDIR="$HOME/.config/kit-test" MAN="$HOME/.config/kit-test/installed.sha256"
PL="$WORK/placed" ERRF="$WORK/stderr" err="" nsrc=0 SRC=""
mkdir -p "$WORK/cwd"
cd "$WORK/cwd" || exit 2

if [[ -f "$LIB" ]]; then
  # shellcheck source=../lib/install/place.sh
  . "$LIB"
else
  out="$LIB doesn't exist"; bad "lib/install/place.sh exists"
fi

if command -v sha256sum >/dev/null 2>&1; then SHA=(sha256sum); else SHA=(shasum -a 256); fi
sha() { local o; o=$("${SHA[@]}" <"$1") || return 1; printf '%s\n' "${o%% *}"; }
shs() { local o; o=$(printf '%s' "$1" | "${SHA[@]}") || return 1; printf '%s\n' "${o%% *}"; }
mk() { mkdir -p -- "$(dirname -- "$1")" && printf '%s' "$2" >"$1"; }
mksrc() { nsrc=$((nsrc + 1)); SRC="$WORK/src/s$nsrc"; mkdir -p "$WORK/src"; printf '%s' "$1" >"$SRC"; }
mtime() { stat -c %Y -- "$1" 2>/dev/null || stat -f %m -- "$1"; }
# call <fn> <args...>: the function in a child shell under set -euo pipefail; stdout in $out, stderr in $err.
call() { out=$( set -euo pipefail; "$@" 2>"$ERRF" ); rc=$?; err=$(cat -- "$ERRF" 2>/dev/null); }
# filehas <name> <file> <line>...: the file holds exactly these lines (none: it's empty).
filehas() {
  local n=$1 f=$2 got want
  shift 2
  got=$(cat -- "$f" 2>&1; printf x)
  want=$( (($#)) && printf '%s\n' "$@"; printf x)
  eq "$n" "$got" "$want"
}
# hasline / hasntline <name> <exact line>: in $out, compared literally.
hasline() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line [$2])"; fi; }
hasntline() { if grep -qxF -- "$2" <<<"$out"; then bad "$1 (must not print [$2])"; else ok; fi; }
gone() { if [[ ! -e $2 && ! -L $2 ]]; then ok; else out="$2 is still there"; bad "$1"; fi; }
there() { if [[ -e $2 ]]; then ok; else out="$2 is missing"; bad "$1"; fi; }
holds() { local g; g=$(cat -- "$2" 2>&1; printf x); eq "$1" "$g" "$3x"; }   # holds <name> <file> <content>
sorted_lines() { (($#)) || return 0; printf '%s\n' "$@" | LC_ALL=C sort -t ' ' -k 2; }
fresh() {
  rm -rf "$HOME/.claude" "$HOME/.config" "$WORK/outside" "$WORK/src" "$PL"
  mkdir -p "$A" "$S" "$MDIR" "$WORK/outside" "$WORK/src"
  : >"$PL"
}

# ---- Sourcing ------------------------------------------------------------------------------------------------------
run bash -c 'set -euo pipefail; o=$(cd / && . "$1" 2>&1); cd / && . "$1"
  printf "out:[%s]\n" "$o"
  for f in ki_place ki_prune ki_expand ki_tilde ki_safe_dir ki_warn ki_warnings ki_die; do
    declare -F "$f" >/dev/null && echo "defined $f"; done' src "$LIB"
code "sourcing place.sh under set -euo pipefail exits 0" 0
has "sourcing place.sh prints nothing" '^out:\[\]$'
for f in ki_place ki_prune ki_expand ki_tilde ki_safe_dir ki_warn ki_warnings ki_die; do
  has "sourcing place.sh from another directory defines $f" "^defined $f\$"
done

# ---- Row 1: the destination is missing -----------------------------------------------------------------------------
fresh
mksrc $'---\nname: alpha\n---\nfirst\n'; d="$A/alpha.md"
call ki_place "$MAN" "$PL" "$SRC" "$d"
code "ki_place on a missing destination exits 0" 0
eq "ki_place on a missing destination prints new" "$out" "new $d"
eq "ki_place on a missing destination prints nothing on stderr" "$err" ""
holds "ki_place on a missing destination writes the source" "$d" $'---\nname: alpha\n---\nfirst\n'
filehas "ki_place on a missing destination appends the new hash" "$PL" "$(sha "$SRC") $d"
gone "ki_place never creates the old manifest" "$MAN"
d2="$S/fresh skill/ref/deep.txt"; mksrc "deep"
call ki_place "$MAN" "$PL" "$SRC" "$d2"
eq "ki_place makes the missing parent directories" "$out" "new $d2"
holds "ki_place writes a file two missing directories down" "$d2" "deep"
call ki_prune "$MAN" "$PL"
code "ki_prune on a first install exits 0" 0
eq "ki_prune on a first install prints nothing" "$out" ""
filehas "ki_prune on a first install writes the placed lines sorted" "$MAN" \
  "$(sha "$A/alpha.md") $A/alpha.md" "$(sha "$d2") $d2"
# missing, with a line for another hash: still written, the line becomes the new hash
fresh
printf '%s %s\n' "$(shs 'an older version')" "$d" >"$MAN"; mksrc "alpha v2"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place writes a missing destination whatever its line says" "$out" "new $d"
filehas "ki_place records the new hash for a missing destination that had a line" "$PL" "$(sha "$SRC") $d"

# ---- Row 2: the destination equals the new content -----------------------------------------------------------------
fresh
d="$A/beta.md"; mk "$d" "beta same"; touch -d @1700000000 "$d"; mksrc "beta same"
printf '%s %s\n' "$(shs 'some other content')" "$d" >"$MAN"
call ki_place "$MAN" "$PL" "$SRC" "$d"
code "ki_place on an equal destination exits 0" 0
eq "ki_place on an equal destination prints same" "$out" "same $d"
eq "ki_place on an equal destination leaves its mtime alone" "$(mtime "$d")" "1700000000"
filehas "ki_place on an equal destination records the new hash, whatever the old line" "$PL" "$(sha "$SRC") $d"
fresh
d="$A/beta.md"; mk "$d" "beta same"; mksrc "beta same"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place on an equal destination with no manifest prints same" "$out" "same $d"
filehas "ki_place on an equal destination with no line records its hash" "$PL" "$(sha "$SRC") $d"

# ---- Row 3: differs, and matches the manifest ----------------------------------------------------------------------
fresh
d="$S/gamma/SKILL.md"; mk "$d" "gamma v1"
printf '%s %s\n' "$(shs 'unrelated')" "$A/zz.md" "$(sha "$d")" "$d" >"$MAN"   # not the first line
cp "$MAN" "$WORK/man.before"
mksrc "gamma v2"
call ki_place "$MAN" "$PL" "$SRC" "$d"
code "ki_place on an unedited destination exits 0" 0
eq "ki_place on an unedited destination prints updated" "$out" "updated $d"
eq "ki_place on an unedited destination prints nothing on stderr" "$err" ""
holds "ki_place overwrites a destination whose hash is the recorded one" "$d" "gamma v2"
filehas "ki_place records the new hash after overwriting" "$PL" "$(sha "$SRC") $d"
if cmp -s "$MAN" "$WORK/man.before"; then ok; else out=$(cat "$MAN"); bad "ki_place leaves the old manifest unchanged"; fi

# ---- Row 4: differs, and matches no recorded hash ------------------------------------------------------------------
fresh
d="$A/delta.md"; old="$(shs 'delta v1') $d"; mk "$d" "delta, as the user edited it"; touch -d @1700000000 "$d"
printf '%s\n' "$old" >"$MAN"; mksrc "delta v2"
call ki_place "$MAN" "$PL" "$SRC" "$d"
code "ki_place on an edited destination exits 0" 0
eq "ki_place on an edited destination prints kept" "$out" "kept $d"
eq "ki_place on an edited destination prints nothing on stderr" "$err" ""
holds "ki_place never overwrites an edited destination (R18)" "$d" "delta, as the user edited it"
eq "ki_place leaves an edited destination's mtime alone" "$(mtime "$d")" "1700000000"
filehas "ki_place keeps an edited destination's old line" "$PL" "$old"
call ki_prune "$MAN" "$PL"
filehas "the old line of a kept destination survives the rewrite" "$MAN" "$old"
# no line at all: a file the user put there
fresh
d="$A/epsilon.md"; mk "$d" "the user's own file"; mksrc "epsilon v1"
printf '%s %s\n' "$(shs 'x')" "$A/other.md" >"$MAN"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place on a destination with no line prints kept" "$out" "kept $d"
holds "ki_place never overwrites a destination it has no line for" "$d" "the user's own file"
filehas "ki_place appends nothing for a kept destination with no line" "$PL"
# the lookup is exact: a pattern, a prefix, a longer path, a case fold or another path's line is no line
fresh
d="$A/a.b.md"; mk "$d" "abv1"; h=$(sha "$d")
printf '%s %s\n' "$h" "$A/aXb.md" "$h" "$A/a.b.md.old" "$h" "$A/a.b.m" "$h" "$C/AGENTS/a.b.md" "$h" "$A/x/../a.b.md" \
  "$h" "$A/a?b.md" >"$MAN"
mksrc "abv2"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place matches the manifest path exactly, never as a pattern or prefix" "$out" "kept $d"
holds "ki_place keeps a file whose hash is only recorded for other paths" "$d" "abv1"
filehas "ki_place appends nothing when only other paths have lines" "$PL"
# only unparseable lines, each carrying the file's real hash: not proof, so kept
fresh
d="$A/zeta.md"; mk "$d" "zeta v1"; h=$(sha "$d")
{ printf '%s  %s\n' "$h" "$d"; printf '%s\t%s\n' "$h" "$d"; printf ' %s %s\n' "$h" "$d"; printf '%s %s\n' "${h^^}" "$d"
  printf '%s %s\n' "$h" "~/.claude/agents/zeta.md"; printf '%s %s\n' "${h:0:63}" "$d"; } >"$MAN"
mksrc "zeta v2"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place treats a corrupt line as no line" "$out" "kept $d"
holds "ki_place never overwrites a file whose only lines are corrupt" "$d" "zeta v1"
filehas "ki_place appends nothing for a corrupt line" "$PL"
# a destination that's a directory
fresh
d="$A/eta.md"; mk "$d/inner" "inside"; mksrc "eta v1"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place keeps a destination that's a directory" "$out" "kept $d"
holds "ki_place leaves a directory destination's contents alone" "$d/inner" "inside"

# ---- The refusals --------------------------------------------------------------------------------------------------
fresh
call ki_place "$MAN" "$PL" "$WORK/src/none" "$A/r1.md"
code "ki_place refuses a missing source" 1
if [[ -n $err ]]; then ok; else bad "ki_place names why it refused a missing source on stderr"; fi
gone "ki_place writes nothing for a missing source" "$A/r1.md"
filehas "ki_place appends nothing for a missing source" "$PL"
mksrc "r2"
call ki_place "$MAN" "$PL" "$SRC" "agents/r2.md"
code "ki_place refuses a relative destination" 1
gone "ki_place writes nothing at a relative destination" "$WORK/cwd/agents/r2.md"
mkdir -p "$MDIR/dirman"
call ki_place "$MDIR/dirman" "$PL" "$SRC" "$A/r3.md"
code "ki_place refuses a manifest that's a directory" 1
gone "ki_place writes nothing when it can't read the manifest" "$A/r3.md"
filehas "ki_place appends nothing when it can't read the manifest" "$PL"
call ki_place "$MAN" "$PL" "$SRC"
code "ki_place refuses three arguments" 1
gone "ki_place with three arguments writes no manifest" "$MAN"

# ---- R15: any file, byte for byte ----------------------------------------------------------------------------------
fresh
SRC="$WORK/src/helper"; printf 'bin\0ary\001\nno newline at the end' >"$SRC"; chmod 755 "$SRC"; d="$S/tool/helper"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place places a non-.md file" "$out" "new $d"
if cmp -s "$SRC" "$d"; then ok; else bad "ki_place copies a file with NUL bytes and no final newline byte for byte"; fi
if [[ -x $d ]]; then ok; else bad "ki_place gives a new file the source's executable bit"; fi
call ki_prune "$MAN" "$PL"; : >"$PL"
printf 'bin\0ary v2' >"$SRC"
call ki_place "$MAN" "$PL" "$SRC" "$d"
eq "ki_place updates an unedited binary file" "$out" "updated $d"
if cmp -s "$SRC" "$d"; then ok; else bad "ki_place overwrites a binary file byte for byte"; fi

# ---- The three prune rows ------------------------------------------------------------------------------------------
fresh
LINES=()
ours() { mk "$1" "ours: $1"; LINES+=("$(sha "$1") $1"); }
LINES+=("$(shs 'gone') $A/gone.md")                                 # missing: dropped, nothing printed
ours "$A/old agent.md"                                              # unedited, no longer installed: pruned
ours "$S/old skill/SKILL.md"                                        # and its skill dir removed
ours "$S/nest/SKILL.md"; ours "$S/nest/ref/a b.txt"                 # nested: the whole skill dir goes
ours "$S/mixed/SKILL.md"; mk "$S/mixed/mine.md" "the user's notes"  # the user's file keeps the dir
ours "$A/edited.md"; mk "$A/edited.md" "edited by the user"
ours "$S/edskill/SKILL.md"; mk "$S/edskill/SKILL.md" "edited skill"
ours "$C/rules/r.md"; ours "$C/agents-old/x.md"; ours "$C/skillsx.md"; ours "$C/agentsy.md"
ours "$WORK/outside/o.md"; ours "$HOME/.config/other/c.md"; ours "$S/sk/./dot.md"
mk "$C/escape.md" "ours: escape"; LINES+=("$(sha "$C/escape.md") $A/../escape.md")
mkdir -p "$A/adir.md"; LINES+=("$(shs 'x') $A/adir.md")             # not a regular file
ours "$A/current.md"; printf '%s\n' "${LINES[-1]}" >"$PL"          # placed this time
mk "$A/user.md" "the user's own agent"                             # never in the manifest
BADL=()
for i in 1 2 3 4 5; do mk "$A/bad$i.md" "ours: bad$i"; done
h1=$(sha "$A/bad1.md"); h2=$(sha "$A/bad2.md"); h3=$(sha "$A/bad3.md"); h4=$(sha "$A/bad4.md"); h5=$(sha "$A/bad5.md")
BADL+=("${h1^^} $A/bad1.md" "$h2  $A/bad2.md" "$h3"$'\t'"$A/bad3.md" " $h4 $A/bad4.md" "$h5 ~/.claude/agents/bad5.md")
ours "$A/nonl.md"; NONL=${LINES[-1]}; unset 'LINES[-1]'
KEPT=("$A/edited.md" "$S/edskill/SKILL.md" "$C/rules/r.md" "$C/agents-old/x.md" "$C/skillsx.md" "$C/agentsy.md"
  "$WORK/outside/o.md" "$HOME/.config/other/c.md" "$S/sk/./dot.md" "$A/../escape.md" "$A/adir.md")
PRUNED=("$A/old agent.md" "$S/old skill/SKILL.md" "$S/nest/SKILL.md" "$S/nest/ref/a b.txt" "$S/mixed/SKILL.md"
  "$A/nonl.md")
# the manifest, shuffled, the corrupt lines among the rest, the last line with no newline
{ for ((i = ${#LINES[@]} - 1; i >= 0; i--)); do printf '%s\n' "${LINES[i]}"; (( i == 7 )) && printf '%s\n' "${BADL[@]}"; done
  printf '%s' "$NONL"; } >"$MAN"
want=()
for l in "${LINES[@]}"; do
  p=${l#* }; for k in "${KEPT[@]}" "$A/current.md"; do [[ $p == "$k" ]] && want+=("$l"); done
done
mapfile -t want < <(sorted_lines "${want[@]}")
BADORDER=("${BADL[@]}")
call ki_prune "$MAN" "$PL"
code "ki_prune exits 0" 0
eq "ki_prune prints nothing on stderr" "$err" ""
for p in "${PRUNED[@]}"; do gone "ki_prune deletes the unedited, no longer installed $p" "$p"; hasline "ki_prune lists $p as pruned" "pruned $p"; done
gone "ki_prune removes a skill dir it emptied" "$S/old skill"
gone "ki_prune removes a skill dir it emptied, nested dirs first" "$S/nest"
holds "ki_prune keeps the user's file in a skill dir" "$S/mixed/mine.md" "the user's notes"
there "ki_prune keeps a skill dir that isn't empty" "$S/mixed"
there "ki_prune keeps ~/.claude/agents" "$A"
there "ki_prune keeps ~/.claude/skills" "$S"
hasntline "ki_prune prints nothing for a missing file" "kept $A/gone.md"
hasntline "ki_prune prints nothing for a missing file (pruned)" "pruned $A/gone.md"
holds "ki_prune keeps an edited agent" "$A/edited.md" "edited by the user"
holds "ki_prune keeps an edited skill" "$S/edskill/SKILL.md" "edited skill"
for p in "${KEPT[@]}"; do hasline "ki_prune lists $p as kept" "kept $p"; done
for p in "$C/rules/r.md" "$C/agents-old/x.md" "$C/skillsx.md" "$C/agentsy.md" "$WORK/outside/o.md" \
  "$HOME/.config/other/c.md"; do
  holds "ki_prune never deletes $p, outside the two dirs" "$p" "ours: $p"
done
holds "ki_prune never deletes a path with a . segment" "$S/sk/dot.md" "ours: $S/sk/./dot.md"
holds "ki_prune never deletes through .." "$C/escape.md" "ours: escape"
there "ki_prune leaves a directory in the manifest alone" "$A/adir.md"
holds "ki_prune never deletes a file placed this time" "$A/current.md" "ours: $A/current.md"
hasntline "ki_prune prints nothing for a file placed this time" "kept $A/current.md"
holds "ki_prune never deletes a file that isn't in the manifest" "$A/user.md" "the user's own agent"
for i in 1 2 3 4 5; do holds "ki_prune never deletes a file behind a corrupt line ($i)" "$A/bad$i.md" "ours: bad$i"; done
for l in "${BADL[@]}"; do hasline "ki_prune reports the corrupt line [$l]" "bad $l"; done
filehas "ki_prune rewrites the manifest: placed and kept lines sorted by path, then the corrupt lines" "$MAN" \
  "${want[@]}" "${BADORDER[@]}"
cp "$MAN" "$WORK/man.first"
call ki_prune "$MAN" "$PL"
code "a second ki_prune exits 0" 0
for p in "${KEPT[@]}"; do hasline "a second ki_prune lists $p again" "kept $p"; done
hasntline "a second ki_prune prunes nothing it pruned before" "pruned $A/old agent.md"
if cmp -s "$MAN" "$WORK/man.first"; then ok; else out=$(diff "$WORK/man.first" "$MAN"); bad "a second ki_prune leaves the manifest as it was"; fi

# a missing manifest; a missing placed file; a manifest that's a directory; wrong arguments
fresh
mk "$A/keep.md" "keep"; printf '%s %s\n' "$(sha "$A/keep.md")" "$A/z.md" "$(sha "$A/keep.md")" "$A/keep.md" >"$PL"
call ki_prune "$MAN" "$PL"
code "ki_prune with no old manifest exits 0" 0
holds "ki_prune with no old manifest deletes nothing" "$A/keep.md" "keep"
filehas "ki_prune with no old manifest writes the placed lines, sorted" "$MAN" \
  "$(sha "$A/keep.md") $A/keep.md" "$(sha "$A/keep.md") $A/z.md"
fresh
mk "$A/p.md" "p"; printf '%s %s\n' "$(sha "$A/p.md")" "$A/p.md" >"$MAN"; rm -f "$PL"
call ki_prune "$MAN" "$PL"
code "ki_prune with no placed file exits 0" 0
gone "ki_prune with no placed file prunes the unedited file" "$A/p.md"
filehas "ki_prune with no placed file writes an empty manifest" "$MAN"
fresh
mk "$A/q.md" "q"; mkdir -p "$MDIR/dirman"
call ki_prune "$MDIR/dirman" "$PL"
code "ki_prune refuses a manifest that's a directory" 1
holds "ki_prune deletes nothing when it can't read the manifest" "$A/q.md" "q"
there "ki_prune leaves a directory manifest in place" "$MDIR/dirman"
printf '%s %s\n' "$(sha "$A/q.md")" "$A/q.md" >"$MAN"; cp "$MAN" "$WORK/man.before"; rm -f "$PL"; mkdir -p "$PL"
call ki_prune "$MAN" "$PL"
code "ki_prune refuses a placed file that's a directory" 1
holds "ki_prune deletes nothing when it can't read the placed file" "$A/q.md" "q"
if cmp -s "$MAN" "$WORK/man.before"; then ok; else bad "ki_prune leaves the manifest alone when it refuses"; fi
rm -rf "$PL"; : >"$PL"
call ki_prune "$MAN"
code "ki_prune refuses one argument" 1
holds "ki_prune with one argument deletes nothing" "$A/q.md" "q"
call ki_prune "manifest" "$PL"
code "ki_prune refuses a relative manifest" 1

# ---- R19: paths with spaces, tabs, backslashes and globs -----------------------------------------------------------
fresh
D19=("$S/my  skill/SKILL.md" "$A/trail .md " "$S/b\\s*[q] x/ref/n o.txt" "$A/tab"$'\t'"here.md")
install19() {  # install19 <version> <index...>
  local v=$1 i
  shift; : >"$PL"; out19=""
  for i in "$@"; do mksrc "v$v of $i"; call ki_place "$MAN" "$PL" "$SRC" "${D19[i]}"; out19+="$out"$'\n'; done
  call ki_prune "$MAN" "$PL"; out19+="$out"
}
install19 1 0 1 2 3
for d in "${D19[@]}"; do
  out=$out19; hasline "a first install places [$d]" "new $d"
  out=$(cat "$MAN"); hasline "the manifest holds [$d] whole after one space" "$(sha "$d") $d"
done
install19 2 0 1 2 3
for d in "${D19[@]}"; do
  out=$out19; hasline "ki_place reads [$d] back from the manifest and updates it" "updated $d"
done
holds "the update wrote the new content at a path with two spaces" "${D19[0]}" "v2 of 0"
mk "${D19[1]}" "the user's edit"; v2line="$(shs 'v2 of 1') ${D19[1]}"
install19 3 0 1
out=$out19
hasline "a path with a trailing space is updated" "updated ${D19[0]}"
hasline "an edited file at a path with a trailing space is kept" "kept ${D19[1]}"
holds "an edited file at a path with a trailing space is left alone" "${D19[1]}" "the user's edit"
hasline "a no longer installed path with backslashes and globs is pruned" "pruned ${D19[2]}"
hasline "a no longer installed path with a tab is pruned" "pruned ${D19[3]}"
gone "the pruned skill dir with backslashes and globs is removed" "$S/b\\s*[q] x"
gone "a file at a path with a tab is deleted" "${D19[3]}"
filehas "the manifest keeps every spaced path whole, sorted" "$MAN" \
  "$(sorted_lines "$(shs 'v3 of 0') ${D19[0]}" "$v2line")"

# ---- The web kit's manifest, read as it is -------------------------------------------------------------------------
# legacy_place: the web kit's installer's place(), restated (its §2): it appends "<hash> <dest>" in install order.
fresh
LNEW="$WORK/legacy.new"
legacy_place() {
  local src=$1 dest=$2 cur prev
  if [[ -e "$dest" ]] && ! cmp -s "$src" "$dest"; then
    cur=$(sha "$dest"); prev=$(awk -v p="$dest" '$2==p{print $1}' "$MAN")
    if [[ "$cur" != "$prev" ]]; then awk -v p="$dest" '$2==p' "$MAN" >>"$LNEW"; return; fi
  fi
  mkdir -p "$(dirname "$dest")"; cp "$src" "$dest"
  echo "$(sha "$dest") $dest" >>"$LNEW"
}
touch "$MAN"; : >"$LNEW"
W=("$A/x-planner.md" "$A/x-reviewer.md" "$S/x-verify/SKILL.md" "$S/status/SKILL.md" "$S/x-spec/SKILL.md")
for i in 0 1 2 3 4; do mksrc "legacy $i"; legacy_place "$SRC" "${W[i]}"; done
mv "$LNEW" "$MAN"
lx=$(cat "$MAN")
eq "the legacy manifest is unsorted, one space, absolute paths" "$(head -n 1 <<<"$lx")" "$(shs 'legacy 0') ${W[0]}"
mk "${W[1]}" "reviewer, edited"; mk "${W[4]}" "spec skill, edited"
cp "$MAN" "$WORK/man.before"; : >"$PL"; outw=""
mksrc "core planner"; call ki_place "$MAN" "$PL" "$SRC" "${W[0]}"; outw+="$out"$'\n'
mksrc "core reviewer"; call ki_place "$MAN" "$PL" "$SRC" "${W[1]}"; outw+="$out"$'\n'
mksrc "legacy 2"; call ki_place "$MAN" "$PL" "$SRC" "${W[2]}"; outw+="$out"$'\n'
mksrc "core status"; call ki_place "$MAN" "$PL" "$SRC" "$S/x-status/SKILL.md"; outw+="$out"$'\n'
if cmp -s "$MAN" "$WORK/man.before"; then ok; else bad "ki_place leaves the web kit's manifest unchanged"; fi
call ki_prune "$MAN" "$PL"; outw+="$out"
out=$outw
hasline "an unedited file from the web kit's manifest is updated" "updated ${W[0]}"
hasline "an edited file from the web kit's manifest is kept" "kept ${W[1]}"
hasline "an unchanged file from the web kit's manifest is the same" "same ${W[2]}"
hasline "a new skill name is placed" "new $S/x-status/SKILL.md"
hasline "the web kit's renamed, unedited skill is pruned" "pruned ${W[3]}"
hasline "the web kit's renamed, edited skill is kept and listed" "kept ${W[4]}"
gone "the renamed skill's dir is removed" "$S/status"
holds "the web kit's edited agent is left alone" "${W[1]}" "reviewer, edited"
holds "the web kit's edited skill is left alone" "${W[4]}" "spec skill, edited"
filehas "the manifest after the web kit's is rewritten sorted" "$MAN" "$(sorted_lines \
  "$(shs 'core planner') ${W[0]}" "$(shs 'legacy 1') ${W[1]}" "$(shs 'legacy 2') ${W[2]}" \
  "$(shs 'legacy 4') ${W[4]}" "$(shs 'core status') $S/x-status/SKILL.md")"

# ---- [PROPERTY] R18: an edited file is never overwritten -----------------------------------------------------------
# Seeded runs of install (a random subset of destinations, each with one of four versions, then the prune), edit (the
# user writes something, sometimes an earlier version), and delete. A model of design's state machine predicts every
# word, every file and the whole manifest.
RANDOM=$SEED
R18D=("$A/alpha.md" "$S/two  words/SKILL.md" "$S/b\\ack*[x]/ref/notes.txt" "$A/trail .md " "$C/rules/out side.md")
R18U=(1 1 1 1 0)   # under the two dirs
r18_bad="" r18_kept=0 r18_upd=0 r18_new=0 r18_same=0 r18_pruned=0 r18_pkept=0 r18_installs=0
declare -A MODEL=() NEWM=() INST=() SRCH=()
for ((run18 = 0; run18 < 5; run18++)); do
  fresh; MODEL=()
  for i in "${!R18D[@]}"; do for k in 0 1 2 3; do
    SRC="$WORK/src/r18-$i-$k"; printf 'version %s of %s' "$k" "$i" >"$SRC"; SRCH[$SRC]=$(sha "$SRC")
  done; done
  for ((step = 0; step < 32; step++)); do
    op=$((RANDOM % 10))
    if (( op < 5 )); then
      r18_installs=$((r18_installs + 1)); : >"$PL"; NEWM=(); INST=()
      for i in "${!R18D[@]}"; do
        (( RANDOM % 5 )) || continue
        d=${R18D[i]}; k=$((RANDOM % 4)); SRC="$WORK/src/r18-$i-$k"
        n=${SRCH[$SRC]}; rec=${MODEL[$d]-}; cur=""; [[ -f $d ]] && cur=$(sha "$d")
        if [[ ! -e $d ]]; then w=new; elif [[ $cur == "$n" ]]; then w=same; elif [[ -n $rec && $cur == "$rec" ]]; then w=updated; else w=kept; fi
        call ki_place "$MAN" "$PL" "$SRC" "$d"
        [[ $rc == 0 && $out == "$w $d" ]] || r18_bad+="run $run18 step $step: ki_place [$d] said [$out] (exit $rc), the model says [$w]"$'\n'
        after=""; [[ -f $d ]] && after=$(sha "$d")
        case $w in
          kept) r18_kept=$((r18_kept + 1))
                [[ $after == "$cur" ]] || r18_bad+="run $run18 step $step: the edited [$d] was overwritten"$'\n'
                [[ -n $rec ]] && NEWM[$d]=$rec ;;
          *) [[ $after == "$n" ]] || r18_bad+="run $run18 step $step: [$d] holds the wrong content after $w"$'\n'
             NEWM[$d]=$n ;;
        esac
        case $w in new) r18_new=$((r18_new + 1)) ;; same) r18_same=$((r18_same + 1)) ;; updated) r18_upd=$((r18_upd + 1)) ;; esac
        INST[$d]=1
      done
      declare -A EXPECT_GONE=()
      for d in "${!MODEL[@]}"; do
        [[ -n ${INST[$d]-} ]] && continue
        [[ -e $d ]] || continue
        under=0; for i in "${!R18D[@]}"; do [[ ${R18D[i]} == "$d" ]] && under=${R18U[i]}; done
        if (( under )) && [[ $(sha "$d") == "${MODEL[$d]}" ]]; then EXPECT_GONE[$d]=1; else NEWM[$d]=${MODEL[$d]}; fi
      done
      call ki_prune "$MAN" "$PL"
      [[ $rc == 0 ]] || r18_bad+="run $run18 step $step: ki_prune exited $rc: $err"$'\n'
      for d in "${!MODEL[@]}"; do
        [[ -n ${INST[$d]-} || ! -e $d && -z ${EXPECT_GONE[$d]-} ]] && continue
        if [[ -n ${EXPECT_GONE[$d]-} ]]; then
          r18_pruned=$((r18_pruned + 1))
          [[ ! -e $d ]] || r18_bad+="run $run18 step $step: the unedited, no longer installed [$d] wasn't pruned"$'\n'
          [[ $d != "$S"/* || ! -e ${d%/*} ]] || r18_bad+="run $run18 step $step: the emptied dir of [$d] is still there"$'\n'
        else
          r18_pkept=$((r18_pkept + 1))
          [[ -e $d ]] || r18_bad+="run $run18 step $step: ki_prune deleted [$d], edited or outside the two dirs"$'\n'
        fi
      done
      unset EXPECT_GONE
      MODEL=(); for d in "${!NEWM[@]}"; do MODEL[$d]=${NEWM[$d]}; done
      wantm=(); for d in "${!MODEL[@]}"; do wantm+=("${MODEL[$d]} $d"); done
      wantt=$(sorted_lines ${wantm[@]+"${wantm[@]}"}; printf x); gott=$(cat "$MAN"; printf x)
      [[ $wantt == "$gott" ]] || r18_bad+="run $run18 step $step: the manifest is [$gott], the model's is [$wantt]"$'\n'
    elif (( op < 9 )); then
      d=${R18D[RANDOM % ${#R18D[@]}]}; mkdir -p -- "$(dirname -- "$d")"
      if (( op == 8 )); then printf 'version %s of %s' "$((RANDOM % 4))" "$((RANDOM % ${#R18D[@]}))" >"$d"   # an earlier version, maybe
      else printf 'the user wrote %s' "$RANDOM" >"$d"; fi
    else
      rm -f -- "${R18D[RANDOM % ${#R18D[@]}]}"
    fi
  done
done
out=$r18_bad; [[ -z $r18_bad ]] && ok || bad "[PROPERTY] R18: over $r18_installs seeded installs an edited file is never overwritten, and the manifest follows design's state machine"
out="kept $r18_kept, updated $r18_upd, new $r18_new, same $r18_same, pruned $r18_pruned, kept by the prune $r18_pkept"
(( r18_kept >= 20 && r18_upd >= 20 && r18_new >= 20 && r18_same >= 5 && r18_pruned >= 5 && r18_pkept >= 5 )) && ok ||
  bad "[PROPERTY] R18: the seeded runs reach every row"
(( SHOW )) && printf '# R18 coverage: %s\n' "$out"

# ---- [PROPERTY] R20: prune never deletes what isn't provably ours --------------------------------------------------
# Seeded trees of manifest entries: where (an agent, a skill file, a nested skill file, or one of seven places outside
# the two dirs, a . segment and a .. among them), what state (unedited, edited, missing), what line (valid, one of five corrupt forms, none), and whether
# it's placed this time. Every file outside the manifest dir is snapshotted, with its hash, before and after.
CH=(a b ' ' '*' '[' ']' "\\" "'" - . '~')
SKP=("s one" "s*two" "s3")
SHAZ=0; sha256sum -z /dev/null >/dev/null 2>&1 && SHAZ=1   # one sha256sum for the whole tree when it can
snap() {  # "<hash>  <path>" for every file but the manifest dir's, sorted
  local f fs=()
  mapfile -d '' -t fs < <(find "$HOME" "$WORK/outside" -path "$MDIR" -prune -o -type f -print0 | LC_ALL=C sort -z)
  (( ${#fs[@]} )) || return 0
  if (( SHAZ )); then sha256sum -z -- "${fs[@]}" | tr '\0' '\n'
  else for f in "${fs[@]}"; do printf '%s  %s\n' "$(sha "$f")" "$f"; done; fi
}
r20_bad="" r20_del=0 r20_keep=0 r20_badlines=0
for ((it = 0; it < 60; it++)); do
  fresh
  ML=() BADS=() PLC=() WANT=() GONE=() SAWP=()
  ne=$((5 + RANDOM % 9))
  for ((e = 0; e < ne; e++)); do
    nm="n$it-$e"; for ((j = RANDOM % 4; j > 0; j--)); do nm+=${CH[RANDOM % ${#CH[@]}]}; done
    kind=$((RANDOM % 14)); sk=${SKP[RANDOM % ${#SKP[@]}]}
    case $kind in
      0 | 1 | 2) p="$A/$nm.md" ;;
      3 | 4) p="$S/$sk/$nm.md" ;;
      5 | 6) p="$S/$sk/ref/$nm.txt" ;;
      7) p="$C/rules/$nm.md" ;;
      8) p="$C/agents-old/$nm.md" ;;
      9) p="$C/skills$nm.md" ;;
      10) p="$A/../$nm.md" ;;
      11) p="$WORK/outside/$nm.md" ;;
      12) p="$S/$sk/./$nm.md" ;;
      *) p="$HOME/.config/$nm/x.md" ;;
    esac
    # state: 0 unedited, 1 edited, 2 missing; line: 0 valid, 1 corrupt, 2 none
    st=$((RANDOM % 5)); st=$(( st < 3 ? 0 : st - 2 )); ln=$((RANDOM % 6)); ln=$(( ln < 4 ? 0 : ln - 3 ))
    (( st == 2 && ln == 2 )) && ln=0
    h=$(shs "ours $p")
    (( st == 2 )) || mk "$p" "ours $p"
    (( st == 1 )) && mk "$p" "the user edited $p"
    case $ln in
      0) ML+=("$h $p")
         if (( RANDOM % 5 == 0 )); then PLC+=("$h $p"); WANT+=("$h $p")
         elif (( st == 0 && kind <= 6 )); then GONE+=("$p")
         elif (( st != 2 )); then WANT+=("$h $p"); SAWP+=("$p"); fi ;;
      1) case $((RANDOM % 5)) in
           0) l="${h^^} $p" ;;
           1) l="$h  $p" ;;
           2) l="$h"$'\t'"$p" ;;
           3) l=" $h $p" ;;
           *) if [[ $p == "$HOME"/* ]]; then l="$h ~/${p#"$HOME"/}"; else l="$h  $p"; fi ;;
         esac
         ML+=("$l") ;;
      *) : ;;   # a file with no line: the user's, never deleted
    esac
  done
  PLC+=("$(shs "new $it") $A/placed-new-$it.md"); mk "$A/placed-new-$it.md" "new $it"; WANT+=("${PLC[-1]}")
  # the manifest in a seeded order; the placed file
  for ((i = ${#ML[@]} - 1; i > 0; i--)); do j=$((RANDOM % (i + 1))); t=${ML[i]}; ML[i]=${ML[j]}; ML[j]=$t; done
  (( ${#ML[@]} )) && printf '%s\n' "${ML[@]}" >"$MAN"
  printf '%s\n' "${PLC[@]}" >"$PL"
  BADS=(); for l in ${ML[@]+"${ML[@]}"}; do [[ $l =~ ^[0-9a-f]{64}\ / ]] || BADS+=("$l"); done
  before=$(snap)
  call ki_prune "$MAN" "$PL"
  [[ $rc == 0 ]] || r20_bad+="tree $it: ki_prune exited $rc: $err"$'\n'
  after=$(snap)
  wantsnap=$before
  for p in ${GONE[@]+"${GONE[@]}"}; do
    wantsnap=$(grep -vxF -- "$(shs "ours $p")  $p" <<<"$wantsnap")
  done
  [[ $after == "$wantsnap" ]] || r20_bad+="tree $it: the files after the prune aren't the ones before minus the unedited, unplaced manifest files under the two dirs: $(diff <(printf '%s\n' "$wantsnap") <(printf '%s\n' "$after") | head -n 8)"$'\n'
  np=0; while IFS= read -r l; do [[ $l == "pruned "* ]] && np=$((np + 1)); done <<<"$out"
  (( np == ${#GONE[@]} )) || r20_bad+="tree $it: ki_prune printed $np pruned lines for ${#GONE[@]} deletions"$'\n'
  for p in ${GONE[@]+"${GONE[@]}"}; do grep -qxF -- "pruned $p" <<<"$out" || r20_bad+="tree $it: no [pruned $p]"$'\n'; done
  for p in ${SAWP[@]+"${SAWP[@]}"}; do grep -qxF -- "kept $p" <<<"$out" || r20_bad+="tree $it: no [kept $p]"$'\n'; done
  for l in ${BADS[@]+"${BADS[@]}"}; do grep -qxF -- "bad $l" <<<"$out" || r20_bad+="tree $it: no [bad $l]"$'\n'; done
  empties=$(find "$S" -mindepth 1 -type d -empty)
  [[ -z $empties ]] || r20_bad+="tree $it: empty dirs left under skills: $empties"$'\n'
  [[ -d $A && -d $S ]] || r20_bad+="tree $it: agents/ or skills/ was removed"$'\n'
  wantt=$( { sorted_lines ${WANT[@]+"${WANT[@]}"}; (( ${#BADS[@]} )) && printf '%s\n' "${BADS[@]}"; }; printf x)
  gott=$(cat "$MAN"; printf x)
  [[ $wantt == "$gott" ]] || r20_bad+="tree $it: the manifest is [$gott], wanted [$wantt]"$'\n'
  r20_del=$((r20_del + ${#GONE[@]})); r20_keep=$((r20_keep + ${#SAWP[@]})); r20_badlines=$((r20_badlines + ${#BADS[@]}))
done
out=$r20_bad; [[ -z $r20_bad ]] && ok || bad "[PROPERTY] R20: over 60 seeded trees the prune deletes only unedited, unplaced manifest files under the two dirs"
out="deleted $r20_del, kept $r20_keep, corrupt lines $r20_badlines"
(( r20_del >= 30 && r20_keep >= 30 && r20_badlines >= 30 )) && ok || bad "[PROPERTY] R20: the seeded trees reach every row"
(( SHOW )) && printf '# R20 coverage: %s\n' "$out"

finish
