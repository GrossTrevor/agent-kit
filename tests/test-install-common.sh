#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# shellcheck disable=SC2088  # a literal ~ or ~/ is the input or the expected value: the keys keep it
# core-install T3 (R2, R7 [PROPERTY]): lib/install/common.sh, the installer's shared helpers and the INSTALL_HOME
# safety check. Every case runs under tests/lib.sh's throwaway HOME, never the real one. Synthetic data only. Needs no
# git history.
#
# The contract (later tasks, T4-T8 and the installer, call these as written here):
#   Sourcing lib/install/common.sh defines functions and nothing else: no output, no variable, no shell option or
#   shopt changed, and sourcing it a second time changes nothing (warnings already kept stay kept). Every function
#   works under set -euo pipefail.
#
#   ki_expand <path>    stdout: <path> with a leading "~" or "~/" replaced by $HOME ("~" alone is $HOME, "~/x" is
#                       $HOME/x), byte for byte otherwise: no normalising, no globbing. Anything else ("/abs",
#                       "rel/x", "~user/x", "a~/b", "") comes back as given. Exit 0.
#   ki_tilde <path>     stdout: the ~ form. $HOME is "~", $HOME/<rest> is "~/<rest>"; anything else, including a
#                       sibling such as "${HOME}x/y" and anything when HOME isn't absolute, comes back as given.
#                       Exit 0. On paths under $HOME, ki_expand and ki_tilde are inverses.
#   ki_warn <words...>  keeps one warning ("$*", the words joined by one space, kept literally: "-n", "%s" and
#                       backslashes too) in the global array KI_WARNINGS. Prints nothing. Exit 0. Call it in the
#                       installer's own shell, not inside $(...): a subshell's warnings are lost.
#   ki_warnings         stdout: the kept warnings, one a line, in the order they were kept; nothing (exit 0) when
#                       there are none. The installer's summary (R5) prints them.
#   ki_die <words...>   stderr: one line naming the reason ("$*", literally; a prefix is allowed); stdout: nothing;
#                       exits the shell with status 1.
#   ki_safe_dir <dir> [<install_bin>]
#                       Is <dir> a directory the installer may replace (R7)? <dir> and <install_bin> are absolute or
#                       ~/ paths (ki_expand'ed first). Returns, never exits: 0 = safe, stdout and stderr empty;
#                       1 = refused, stdout empty, stderr names <dir> (as given or as expanded) and the reason. It
#                       creates, changes and removes nothing, and leaves the caller's cwd and shell options alone.
#                       It resolves the path physically (every symlink and ".." the way the kernel would; a missing
#                       tail as written), and so resolves $HOME, the shared dirs and <install_bin>. Refused when:
#                         - <dir> or HOME isn't absolute after ki_expand (a relative path is never taken from cwd);
#                         - it can't resolve <dir>, HOME, a shared dir or <install_bin>: a symlink loop, a directory
#                           it can't search, a non-directory on the way (fail closed);
#                         - the resolved <dir> isn't under the resolved $HOME at least two levels down;
#                         - the resolved <dir> is, or is an ancestor of, the resolved form of a shared dir: ~/.claude,
#                           ~/.codex, ~/.config, ~/.local, ~/.local/share, ~/.local/bin and <install_bin> (when given;
#                           empty or absent means the fixed six only);
#                         - it exists and isn't a directory, or is a directory that isn't empty and doesn't hold both
#                           core/VERSION and kit/adapter.conf (an earlier install).
#                       Accepted otherwise: a missing path, an empty directory, an earlier install, and paths reached
#                       through a symlink that stays inside $HOME. Below a shared dir is fine (the default
#                       INSTALL_HOME is ~/.local/share/<kit>).
#
# The cases:
#   - sourcing: once and twice, under set -euo pipefail, prints nothing, adds no variable, changes no option, defines
#     the six functions, and keeps warnings across a second source;
#   - ki_expand and ki_tilde on fixed inputs, and [PROPERTY] inverses over 150 seeded tails (spaces, globs, quotes,
#     dashes, ~, $), other absolute paths left alone;
#   - ki_warn and ki_warnings: order, literal text, silence, nothing when none; ki_die: exit 1, stderr only;
#   - ki_safe_dir refuses ~, ~/a, each shared dir, INSTALL_BIN and its parent, paths outside $HOME, the same through ..
#     and through symlinks, symlink loops, an unsearchable directory, a file, a non-empty non-install, half an
#     install, a relative path, an empty one, a non-absolute HOME; accepts a missing path, an empty dir, an earlier
#     install, the default shape, in-home symlinks; with HOME itself a symlink, and with a shared dir that's a symlink;
#   - [PROPERTY] R7 over 500 seeded paths (random depth, .., ., //, trailing /, symlinked parents, loops, links out of
#     $HOME): never accepted when the path resolves to $HOME, an ancestor of it, a shared dir or an ancestor of one,
#     or can't be resolved; and, for paths with no symlink and no .., accepted exactly when it's safe. Nothing in the
#     tree changes.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
LIB="$CORE/lib/install/common.sh"
FUNCS=(ki_expand ki_tilde ki_safe_dir ki_warn ki_warnings ki_die)
SEED=4127   # fixed: the same generated cases every run

if [[ -f "$LIB" ]]; then
  # shellcheck source=../lib/install/common.sh
  . "$LIB"
else
  out="$LIB doesn't exist"; bad "lib/install/common.sh exists"
fi

# ---- Sourcing ------------------------------------------------------------------------------------------------------
# A child bash under set -euo pipefail: the variables' names, the options and shopt before, after one source and
# after a second, and what each source printed.
SRC_BODY='
set -euo pipefail
snap() { { compgen -v | grep -vxE "BASH_.*|FUNCNAME|_|PIPESTATUS|LINENO|RANDOM|SRANDOM|SECONDS|EPOCHREALTIME|EPOCHSECONDS|COLUMNS|LINES|OLDPWD|KI_WARNINGS|s0|s1|s2|o1|o2|w1|w2"; set -o; shopt -p; } 2>&1; }
s0=$(snap)
o1=$(. "$1" 2>&1; echo "[rc $?]")
. "$1"; s1=$(snap)
ki_warn kept before the second source; w1=$(ki_warnings)
o2=$(. "$1" 2>&1; echo "[rc $?]")
. "$1"; s2=$(snap); w2=$(ki_warnings)
printf "first:%s\nsecond:%s\n" "$o1" "$o2"
[[ "$s0" == "$s1" ]] && echo "names and options unchanged by the first source" || diff <(echo "$s0") <(echo "$s1")
[[ "$s1" == "$s2" ]] && echo "names and options unchanged by the second source" || diff <(echo "$s1") <(echo "$s2")
[[ "$w1" == "$w2" && "$w2" == "kept before the second source" ]] && echo "warnings kept across a second source"
for f in ki_expand ki_tilde ki_safe_dir ki_warn ki_warnings ki_die; do declare -F "$f" >/dev/null && echo "defined $f"; done
'
run bash -c "$SRC_BODY" src "$LIB"
code "sourcing twice under set -euo pipefail exits 0" 0
has "the first source prints nothing" '^first:\[rc 0\]$'
has "the second source prints nothing" '^second:\[rc 0\]$'
has "the first source adds no variable and changes no option" '^names and options unchanged by the first source$'
has "the second source changes nothing" '^names and options unchanged by the second source$'
has "a second source keeps the warnings already kept" '^warnings kept across a second source$'
for f in "${FUNCS[@]}"; do has "sourcing defines $f" "^defined $f\$"; done
run bash -c 'cd / && . "$1" && echo "sourced from /"' src "$LIB"
eq "sourcing from another directory prints only what the caller prints" "$out" "sourced from /"

# ---- ki_expand and ki_tilde ----------------------------------------------------------------------------------------
ex() { local r; r=$(ki_expand "$2" 2>&1); eq "ki_expand '$2' $1" "$r" "$3"; }
ti() { local r; r=$(ki_tilde "$2" 2>&1); eq "ki_tilde '$2' $1" "$r" "$3"; }
ex "is HOME" '~' "$HOME"
ex "is HOME/" '~/' "$HOME/"
ex "replaces only the prefix" '~/.local/share/kit' "$HOME/.local/share/kit"
ex "neither globs nor normalises" '~/a b//*/./[x]/' "$HOME/a b//*/./[x]/"
ex "leaves an absolute path alone" "$WORK/outside/x" "$WORK/outside/x"
ex "leaves a relative path alone" 'rel/x' 'rel/x'
ex "leaves ~user alone" '~nobody/x' '~nobody/x'
ex "leaves a ~ that isn't first alone" 'a~/b' 'a~/b'
ex "leaves -n alone" '-n' '-n'
ex "leaves empty empty" '' ''
ti "is ~" "$HOME" '~'
ti "is ~/" "$HOME/" '~/'
ti "is the ~/ form" "$HOME/.local/share/kit" '~/.local/share/kit'
ti "neither globs nor normalises" "$HOME/a b//*/./[x]/" '~/a b//*/./[x]/'
ti "leaves a sibling of HOME alone" "${HOME}x/y" "${HOME}x/y"
ti "leaves HOME's parent alone" "$WORK" "$WORK"
ti "leaves another absolute path alone" "/etc/x" "/etc/x"
ti "leaves a ~/ path alone" '~/a' '~/a'
ti "leaves -e alone" '-e' '-e'
r=$(HOME='' ki_tilde /a/b); eq "ki_tilde leaves paths alone when HOME is empty" "$r" "/a/b"

# [PROPERTY] inverses over generated tails
CH=(a b z . - _ ' ' '*' '?' '[' ']' '$' "'" '"' "\\" '~' '%' / // é)
RANDOM=$SEED
inv_bad=""; inv_n=0
for ((i = 0; i < 150; i++)); do
  t=""; n=$((1 + RANDOM % 12))
  for ((j = 0; j < n; j++)); do t+=${CH[RANDOM % ${#CH[@]}]}; done
  p="$HOME/$t"; q="$WORK/outside/$t"
  a=$(ki_tilde "$p"); b=$(ki_expand "$a"); c=$(ki_expand "~/$t"); d=$(ki_tilde "$c")
  e=$(ki_tilde "$q"); f=$(ki_expand "$q")
  if [[ "$a" != "~/$t" || "$b" != "$p" || "$c" != "$p" || "$d" != "~/$t" || "$e" != "$q" || "$f" != "$q" ]]; then
    inv_bad+="tail [$t]: tilde=[$a] expand(tilde)=[$b] expand(~/)=[$c] tilde(expand)=[$d] other=[$e][$f]"$'\n'
  fi
  inv_n=$((inv_n + 1))
done
out=$(head -n 5 <<<"$inv_bad")
if [[ -z "$inv_bad" && $inv_n -eq 150 ]]; then ok; else bad "[PROPERTY] ki_expand and ki_tilde are inverses under HOME and leave other paths alone"; fi

# ---- ki_warn, ki_warnings and ki_die -------------------------------------------------------------------------------
WARN_BODY='
set -euo pipefail
. "$1"
none=$(ki_warnings); echo "none:[$none] rc $?"
w=$( { ki_warn "first one"; } 2>&1 ); echo "silent:[$w]"
ki_warn "first one"
ki_warn -n
ki_warn "two  spaces" kept
ki_warn "50% \\n done %s"
ki_warn last
echo "count ${#KI_WARNINGS[@]}"
ki_warnings
'
run bash -c "$WARN_BODY" warn "$LIB"
code "ki_warn and ki_warnings work under set -euo pipefail" 0
has "ki_warnings prints nothing, and exits 0, when there are none" '^none:\[\] rc 0$'
has "ki_warn prints nothing" '^silent:\[\]$'
has "KI_WARNINGS holds each kept warning" '^count 5$'
want=$'first one\n-n\ntwo  spaces kept\n50% \\n done %s\nlast'
got=$(sed -n '/^count /,$p' <<<"$out" | sed 1d)
eq "ki_warnings gives the warnings back literally, one a line, in order" "$got" "$want"

DIE_BODY='. "$1"; set -uo pipefail; ki_die "INSTALL_HOME is unsafe:" "50% \\n %s" -n; echo "after ki_die"'
bash -c "$DIE_BODY" die "$LIB" >"$WORK/die.out" 2>"$WORK/die.err"; rc=$?
code "ki_die exits 1" 1
out=$(cat "$WORK/die.out"); eq "ki_die prints nothing on stdout, and the shell stops" "$out" ""
out=$(cat "$WORK/die.err")
has "ki_die names the reason on stderr, literally" 'INSTALL_HOME is unsafe: 50% \\n %s -n$'
eq "ki_die prints one line" "$(wc -l <<<"$out" | tr -d ' ')" 1

# ---- The world ki_safe_dir is checked in ---------------------------------------------------------------------------
# HOME=$WORK/home. Real shared dirs; INSTALL_BIN ~/tools/kit/bin (missing: its parent ~/tools/kit exists); apps/ with
# an empty dir, an earlier install, a non-empty dir, half an install and a file; links inside and out of HOME, a loop,
# dangling links and a directory nobody can search.
H=$HOME
BIN='~/tools/kit/bin'
mkdir -p "$H/.claude" "$H/.codex" "$H/.config" "$H/.local/share" "$H/.local/bin" "$H/tools/kit" \
  "$H/apps/empty" "$H/apps/old/core" "$H/apps/old/kit" "$H/apps/full" "$H/apps/half/core" "$H/proj/src/deep" \
  "$H/locked/x" "$WORK/outside/x"
echo 0.3.0 > "$H/apps/old/core/VERSION"; echo 'KIT_NAME=demo' > "$H/apps/old/kit/adapter.conf"
echo synthetic > "$H/apps/full/notes.txt"; echo 0.3.0 > "$H/apps/half/core/VERSION"
echo synthetic > "$H/apps/note.txt"; echo synthetic > "$H/proj/src/deep/f.txt"; echo synthetic > "$H/.config/c"
ln -s "$H" "$H/ln-home"; ln -s .. "$H/ln-up"; ln -s .local "$H/ln-local"; ln -s ../.local/share "$H/apps/ln-share"
ln -s "$WORK/outside" "$H/ln-out"; ln -s / "$H/proj/ln-root"; ln -s tools/kit "$H/ln-kit"; ln -s apps "$H/ln-apps"
ln -s "$H" "$H/apps/ln-home"; ln -s ../.. "$H/tools/ln-up"; ln -s loop2 "$H/loop1"; ln -s loop1 "$H/loop2"
ln -s nowhere/x "$H/dang-in"; ln -s "$WORK/outside/missing/x" "$H/dang-out"; ln -s "$H" "$WORK/homelink"
chmod 000 "$H/locked"
trap 'chmod 755 "$H/locked" 2>/dev/null' EXIT
cd "$H" || exit 2
tree_snap() { find "$H" "$WORK/outside" "$WORK/homelink" -printf '%p %y %m %s %l\n' 2>/dev/null | sort; }
before=$(tree_snap)

# sd <dir> [<bin>]: ki_safe_dir in a subshell; rc, and its stdout and stderr in so and se.
sd() { ( ki_safe_dir "$@" ) >"$WORK/sd.out" 2>"$WORK/sd.err"; rc=$?; so=$(cat "$WORK/sd.out"); se=$(cat "$WORK/sd.err"); }
refuse() {  # refuse <why> <dir> [<bin>]
  local why=$1 d=$2 e; shift
  sd "$@"; out="stdout: $so"$'\n'"stderr: $se"; e=$(ki_expand "$d" 2>/dev/null)
  if [[ $rc == 1 && -z "$so" && -n "$se" ]] && { [[ -z "$d" ]] || [[ "$se" == *"$d"* || ( -n "$e" && "$se" == *"$e"* ) ]]; }; then ok
  else bad "ki_safe_dir refuses $why: '$d' (exit $rc, wanted 1, stdout empty, the dir named on stderr)"; fi
}
accept() {  # accept <why> <dir> [<bin>]
  local why=$1 d=$2; shift
  sd "$@"; out="stdout: $so"$'\n'"stderr: $se"
  if [[ $rc == 0 && -z "$so" && -z "$se" ]]; then ok; else bad "ki_safe_dir accepts $why: '$d' (exit $rc, wanted 0, silent)"; fi
}

# merge_sub: a subshell's cases ran with HOME changed; its last line is its pass and fail totals.
merge_sub() {
  local sp sf; read -r sp sf <<<"$(tail -n 1 "$WORK/sub")"; sed '$d' "$WORK/sub"
  if [[ $sp =~ ^[0-9]+$ && $sf =~ ^[0-9]+$ ]]; then pass=$sp; fail=$sf; else out=$(cat "$WORK/sub"); bad "a subshell's cases finished"; fi
}

# It returns rather than exits, and leaves the caller's shell alone.
r=$( (ki_safe_dir '~' "$BIN" 2>/dev/null; echo "returned $?") 2>&1)
eq "ki_safe_dir returns 1 to its caller rather than exiting" "$r" "returned 1"
st0="$PWD|$(set -o)|$(shopt -p)"
ki_safe_dir '~/apps/new' "$BIN" >/dev/null 2>&1; ki_safe_dir '~/ln-out/a' "$BIN" >/dev/null 2>&1
ki_safe_dir '~/loop1/a' "$BIN" >/dev/null 2>&1; ki_safe_dir '~/apps/full' "$BIN" >/dev/null 2>&1
st1="$PWD|$(set -o)|$(shopt -p)"
eq "ki_safe_dir leaves the caller's cwd and shell options as they were" "$st1" "$st0"

refuse "HOME" '~' "$BIN"
refuse "HOME, as ~/" '~/' "$BIN"
refuse "HOME, absolute" "$H" "$BIN"
refuse "HOME, with a trailing slash" "$H/" "$BIN"
refuse "a missing dir one level down" '~/a' "$BIN"
refuse "an existing dir one level down" '~/apps' "$BIN"
refuse "an empty dir one level down" '~/tools' "$BIN"
for s in .claude .codex .config .local .local/share .local/bin; do
  refuse "the shared dir ~/$s" "~/$s" "$BIN"
  refuse "the shared dir $s, absolute with a trailing slash" "$H/$s/" "$BIN"
done
refuse "INSTALL_BIN" "$BIN" "$BIN"
refuse "INSTALL_BIN, absolute, given in the ~/ form" "$H/tools/kit/bin" "$BIN"
refuse "INSTALL_BIN, ~/ form, given absolute" "$BIN" "$H/tools/kit/bin"
refuse "INSTALL_BIN's parent" '~/tools/kit' "$BIN"
refuse "INSTALL_BIN's parent with the default INSTALL_BIN given" '~/.local' '~/.local/bin'
refuse "HOME's parent" "$WORK" "$BIN"
refuse "the root" / "$BIN"
refuse "a path outside HOME" "$WORK/outside/x/y" "$BIN"
refuse "a missing path outside HOME" "$WORK/elsewhere/a/b" "$BIN"
refuse "a sibling of HOME" "${H}x/a/b" "$BIN"
refuse "a path out of HOME through .." '~/../outside/x/y' "$BIN"
refuse "a path out of HOME and back to it through .." "~/apps/../../${H##*/}" "$BIN"
refuse "a shared dir through .." '~/apps/x/../../.local/share' "$BIN"
refuse "a shared dir through a missing dir's .." '~/apps/missing/../../.config' "$BIN"
refuse "a one-level dir through .." '~/apps/empty/../../proj' "$BIN"
refuse "a shared dir through a symlink" '~/ln-local' "$BIN"
refuse "a shared dir through a symlink and a name" '~/ln-local/share' "$BIN"
refuse "a shared dir through two symlinks" '~/ln-apps/ln-share' "$BIN"
refuse "a shared dir through a symlink's .. (physical, not lexical)" '~/apps/ln-share/..' "$BIN"
refuse "HOME through a symlink" '~/ln-home' "$BIN"
refuse "HOME through a symlink outside HOME" "$WORK/homelink" "$BIN"
refuse "a one-level dir through a symlink to HOME" '~/ln-home/apps' "$BIN"
refuse "HOME through a relative symlink up" '~/ln-up/home' "$BIN"
refuse "HOME's parent through a symlink" '~/tools/ln-up' "$BIN"
refuse "a path out of HOME through a symlink" '~/ln-out/a' "$BIN"
refuse "a missing path out of HOME through a symlink" '~/ln-out/new/deeper' "$BIN"
refuse "a path out of HOME through a symlink to /" '~/proj/ln-root/tmp/x' "$BIN"
refuse "a path out of HOME through a dangling symlink" '~/dang-out/a' "$BIN"
refuse "INSTALL_BIN's parent through a symlink" '~/ln-kit' "$BIN"
refuse "a symlink loop" '~/loop1' "$BIN"
refuse "a path below a symlink loop" '~/loop1/a/b' "$BIN"
refuse "a path below a directory it can't search" '~/locked/x/y' "$BIN"
refuse "a file" '~/apps/note.txt' "$BIN"
refuse "a path below a file" '~/apps/note.txt/x' "$BIN"
refuse "a non-empty dir without core/VERSION and kit/adapter.conf" '~/apps/full' "$BIN"
refuse "a non-empty dir with core/VERSION only" '~/apps/half' "$BIN"
refuse "a non-empty part of an earlier install" '~/apps/old/core' "$BIN"
refuse "a non-empty dir deeper down" '~/proj/src/deep' "$BIN"
refuse "a relative path, even one that would resolve from cwd" 'apps/new' "$BIN"
refuse "a ~user path" '~nobody/apps/new' "$BIN"
refuse "an empty path" '' "$BIN"
refuse "anything when INSTALL_BIN can't be resolved" '~/apps/new' '~/loop1/bin'
(HOME=relative/home; refuse "anything when HOME isn't absolute" "$H/apps/new" "$BIN"; echo "$pass $fail") >"$WORK/sub" 2>&1
merge_sub

accept "a missing dir two levels down" '~/apps/new' "$BIN"
accept "a missing dir deeper down" '~/apps/new/deeper/x' "$BIN"
accept "a missing dir under a missing dir" '~/a/b' "$BIN"
accept "an empty dir" '~/apps/empty' "$BIN"
accept "an earlier install" '~/apps/old' "$BIN"
accept "an earlier install, absolute with a trailing slash" "$H/apps/old/" "$BIN"
accept "an empty dir through // and ." '~/apps//empty/.' "$BIN"
accept "the default INSTALL_HOME's shape" '~/.local/share/kitname' '~/.local/bin'
accept "a dir below a shared dir" '~/.claude/kitname' "$BIN"
accept "a path through .. that stays two levels down" '~/proj/src/../new' "$BIN"
accept "a path through a symlink that stays in HOME" '~/ln-apps/new' "$BIN"
accept "an earlier install through a symlink that stays in HOME" '~/ln-apps/old' "$BIN"
accept "a dir below a shared dir through a symlink" '~/ln-local/share/kitname' "$BIN"
accept "INSTALL_BIN's path when no INSTALL_BIN is given" '~/tools/kit/bin' ''
accept "INSTALL_BIN's parent when no INSTALL_BIN is given" '~/tools/kit'

# HOME itself a symlink (HOME=$WORK/h2 -> h2real), and shared dirs that are symlinks: ~/.config into ~/sync/dots,
# ~/.codex out of HOME.
mkdir -p "$WORK/h2real/sync/dots/config" "$WORK/h2real/apps" "$WORK/h2real/.claude" "$WORK/h2real/.local/share" \
  "$WORK/h2real/.local/bin" "$WORK/elsewhere/codex"
echo synthetic > "$WORK/h2real/sync/dots/config/c"
# ~/sync/dots also looks like an earlier install, so only the ancestor rule can refuse it.
mkdir -p "$WORK/h2real/sync/dots/core" "$WORK/h2real/sync/dots/kit"
echo 0.3.0 > "$WORK/h2real/sync/dots/core/VERSION"; echo 'KIT_NAME=demo' > "$WORK/h2real/sync/dots/kit/adapter.conf"
ln -s "$WORK/h2real" "$WORK/h2"; ln -s sync/dots/config "$WORK/h2real/.config"; ln -s "$WORK/elsewhere/codex" "$WORK/h2real/.codex"
(
  HOME=$WORK/h2
  refuse "a symlinked HOME" "$HOME" '~/.local/bin'
  refuse "a symlinked HOME's real path" "$WORK/h2real" '~/.local/bin'
  refuse "a shared dir by its real path under a symlinked HOME" "$WORK/h2real/.claude" '~/.local/bin'
  refuse "a symlinked shared dir" '~/.config' '~/.local/bin'
  refuse "a symlinked shared dir's real place" '~/sync/dots/config' '~/.local/bin'
  refuse "the parent of a symlinked shared dir's real place" '~/sync/dots' '~/.local/bin'
  refuse "a shared dir that links out of HOME" '~/.codex' '~/.local/bin'
  accept "a missing dir under a symlinked HOME" '~/apps/new' '~/.local/bin'
  accept "a sibling of a symlinked shared dir's real place" '~/sync/other' '~/.local/bin'
  echo "$pass $fail"
) >"$WORK/sub" 2>&1
merge_sub

# ---- [PROPERTY] R7 over generated paths ----------------------------------------------------------------------------
# The oracle resolves a path the kernel's way, one component at a time with readlink, and is written apart from any
# implementation. OR is the physical path; it fails on a loop (40 hops), a directory it can't search, or a file on
# the way or at the end.
o_resolve() {
  local rest=$1 cur=/ c t l hops=0 missing=0
  [[ $rest == /* ]] || return 1
  while [[ -n $rest ]]; do
    rest=${rest#/}; c=${rest%%/*}
    if [[ $rest == */* ]]; then rest=/${rest#*/}; else rest=""; fi
    case $c in '' | .) continue ;; ..) cur=${cur%/*}; cur=${cur:-/}; continue ;; esac
    t=${cur%/}/$c
    if (( missing )); then cur=$t; continue; fi
    [[ -d $cur && -x $cur ]] || return 1
    if [[ -L $t ]]; then
      (( ++hops > 40 )) && return 1
      l=$(readlink -- "$t") || return 1
      [[ $l == /* ]] && cur=/
      rest=/$l$rest
    elif [[ -d $t ]]; then cur=$t
    elif [[ -e $t ]]; then return 1
    else missing=1; cur=$t; fi
  done
  [[ -e $cur && ! -d $cur ]] && return 1
  OR=$cur
}
o_resolve "$H" || exit 2; OH=$OR
FORBID=()
for s in "$H/.claude" "$H/.codex" "$H/.config" "$H/.local" "$H/.local/share" "$H/.local/bin" "$(ki_expand "$BIN" 2>/dev/null || echo "$H/tools/kit/bin")"; do
  o_resolve "$s" || exit 2; FORBID+=("$OR")
done
[[ ${FORBID[6]} == "$H/tools/kit/bin" ]] || { out="FORBID: ${FORBID[*]}"; bad "the oracle resolves INSTALL_BIN"; }
# o_class <path>: OC = unresolvable | forbidden (HOME, an ancestor, shallow or outside, a shared dir or an ancestor of
# one) | occupied (a non-empty dir that isn't an install) | safe
o_class() {
  local p=$1 f first
  [[ $p == '~' ]] && p=$H; [[ $p == '~/'* ]] && p=$H/${p#'~/'}
  o_resolve "$p" || { OC=unresolvable; return; }
  [[ $OR == "$OH"/*/* ]] || { OC=forbidden; return; }
  for f in "${FORBID[@]}"; do [[ $OR == "$f" || $f == "$OR"/* ]] && { OC=forbidden; return; }; done
  if [[ -d $OR ]]; then
    first=$(find "$OR" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null) || { OC=unresolvable; return; }
    [[ -z $first || ( -f $OR/core/VERSION && -f $OR/kit/adapter.conf ) ]] || { OC=occupied; return; }
  fi
  OC=safe
}
NAMES=(.claude .codex .config .local share bin apps empty old full half note.txt new proj src deep tools kit x
  core ln-home ln-up ln-local ln-share ln-out ln-root ln-kit ln-apps loop1 dang-in dang-out locked . .. .. ..)
PREFIX=('~' '~' "$H" "$H" '~/apps' '~/.local' "$WORK/homelink" "$WORK" '~/apps/full' "$H/proj/src/deep")
RANDOM=$SEED
viol=""; strict=""; declare -A N=()
for ((i = 0; i < 500; i++)); do
  p=${PREFIX[RANDOM % ${#PREFIX[@]}]}; depth=$((RANDOM % 7)); link=0; dots=0
  for ((j = 0; j < depth; j++)); do
    c=${NAMES[RANDOM % ${#NAMES[@]}]}
    [[ $c == ln-* || $c == loop1 || $c == dang-* ]] && link=1
    [[ $c == .. ]] && dots=1
    if (( RANDOM % 4 == 0 )); then p+=//$c; else p+=/$c; fi
  done
  [[ $p == "$WORK/homelink"* ]] && link=1
  (( RANDOM % 4 == 0 )) && p+=/
  o_class "$p"
  ( ki_safe_dir "$p" "$BIN" ) >/dev/null 2>&1; rc=$?
  N[$OC]=$((${N[$OC]:-0} + 1))
  (( link )) && [[ $OC != safe ]] && N[link-unsafe]=$((${N[link-unsafe]:-0} + 1))
  (( dots )) && [[ $OC != safe ]] && N[dots-unsafe]=$((${N[dots-unsafe]:-0} + 1))
  if [[ $OC != safe && $rc == 0 ]]; then viol+="accepted ($OC, resolves to ${OR:-?}): $p"$'\n'; fi
  [[ $OC != safe && $rc != 1 && $rc != 0 ]] && viol+="exit $rc ($OC): $p"$'\n'
  if (( ! link && ! dots )) && [[ $p == '~'* || $p == "$H" || $p == "$H/"* ]]; then
    N[plain]=$((${N[plain]:-0} + 1))
    if [[ $OC == safe && $rc != 0 ]]; then strict+="refused a safe path (exit $rc): $p"$'\n'; fi
    if [[ $OC == safe ]]; then N[plain-safe]=$((${N[plain-safe]:-0} + 1)); fi
  fi
  OR=""
done
counts=$(for k in "${!N[@]}"; do printf '%s=%s ' "$k" "${N[$k]}"; done)
out=$(head -n 8 <<<"$viol")
if [[ -z "$viol" ]]; then ok; else
  bad "[PROPERTY] R7: ki_safe_dir never accepts HOME, an ancestor, a shared dir, an ancestor of one, or what it can't resolve (seed $SEED; $counts)"
fi
out=$(head -n 8 <<<"$strict")
if [[ -z "$strict" ]]; then ok; else bad "[PROPERTY] R7: with no symlink and no .., ki_safe_dir accepts every safe path (seed $SEED)"; fi
# The generator must have reached every kind of case, or the property proves little.
out=$counts
for k in forbidden:100 safe:60 occupied:5 unresolvable:5 link-unsafe:40 dots-unsafe:40 plain:100 plain-safe:20; do
  if (( ${N[${k%%:*}]:-0} >= ${k#*:} )); then ok; else bad "the generated paths include at least ${k#*:} of ${k%%:*}"; fi
done

after=$(tree_snap)
out=$(diff <(echo "$before") <(echo "$after"))
eq "ki_safe_dir created, changed and removed nothing" "$after" "$before"

cd "$CORE" || exit 2
chmod 755 "$H/locked"
finish
