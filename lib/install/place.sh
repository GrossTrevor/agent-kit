# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR
# The installer's placement of agents and skills, the prune and the manifest (core-install R15, R18-R20; design.md,
# State machine and "The manifest"). Functions only: sourcing this file runs nothing. The contract each function keeps
# is in tests/test-install-place.sh's header. The hash is the only proof a file is ours, so anything that can't be read
# or parsed keeps the file.

# shellcheck source=common.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

# _ki_sha <file>: the sha256 of a regular file's bytes, read from stdin so no file name is ever escaped. Fails on
# anything else.
_ki_sha() {
  local o
  [[ -f $1 && -r $1 ]] || return 1
  if command -v sha256sum >/dev/null 2>&1; then o=$(sha256sum <"$1") || return 1
  else o=$(shasum -a 256 <"$1") || return 1; fi
  o=${o%% *}
  [[ $o =~ ^[0-9a-f]{64}$ ]] || return 1
  printf '%s\n' "$o"
}

# _ki_line_ok <line>: a manifest line is 64 lowercase hex, one space, and an absolute path (the rest of the line).
_ki_line_ok() { [[ $1 =~ ^[0-9a-f]{64}\ /. ]]; }

# _ki_man_ok <manifest>: missing, or a readable regular file.
_ki_man_ok() {
  [[ ! -e $1 && ! -L $1 ]] && return 0
  [[ -f $1 && -r $1 ]] || { printf 'error: manifest %s is not a readable file\n' "$1" >&2; return 1; }
}

# _ki_man_hash <manifest> <path>: the hash the last valid line for exactly <path> recorded; fails when there's none.
_ki_man_hash() {
  local l h=""
  [[ -f $1 ]] || return 1
  while IFS= read -r l || [[ -n $l ]]; do
    _ki_line_ok "$l" || continue
    [[ ${l#* } == "$2" ]] && h=${l%% *}
  done <"$1"
  [[ -n $h ]] || return 1
  printf '%s\n' "$h"
}

# ki_place <manifest> <placed> <src> <dest>: one destination through design's four rows. See the test's header.
ki_place() {
  local man=${1-} placed=${2-} src=${3-} dest=${4-} new cur old word
  (( $# == 4 )) || { printf 'error: usage: ki_place <manifest> <placed> <src> <dest>\n' >&2; return 1; }
  [[ $dest == /* && $dest != *$'\n'* ]] || { printf 'error: destination %s is not an absolute path\n' "$dest" >&2; return 1; }
  [[ $placed == /* ]] || { printf 'error: %s is not an absolute path\n' "$placed" >&2; return 1; }
  [[ -f $src && -r $src ]] || { printf 'error: source %s is not a readable file\n' "$src" >&2; return 1; }
  _ki_man_ok "$man" || return 1
  new=$(_ki_sha "$src") || { printf 'error: cannot hash %s\n' "$src" >&2; return 1; }
  if [[ -e $dest || -L $dest ]]; then
    if [[ -f $dest ]] && cmp -s -- "$src" "$dest"; then
      printf '%s %s\n' "$new" "$dest" >>"$placed" || return 1
      printf 'same %s\n' "$dest"
      return 0
    fi
    cur=$(_ki_sha "$dest") || cur=""
    old=$(_ki_man_hash "$man" "$dest") || old=""
    if [[ -z $cur || -z $old || $cur != "$old" ]]; then
      if [[ -n $old ]]; then printf '%s %s\n' "$old" "$dest" >>"$placed" || return 1; fi
      printf 'kept %s\n' "$dest"
      return 0
    fi
    cp -- "$src" "$dest" || return 1
    word=updated
  else
    mkdir -p -- "$(dirname -- "$dest")" || return 1
    cp -- "$src" "$dest" || return 1
    word=new
  fi
  printf '%s %s\n' "$new" "$dest" >>"$placed" || return 1
  printf '%s %s\n' "$word" "$dest"
}

# _ki_prunable <path>: strictly under $HOME/.claude/agents/ or $HOME/.claude/skills/, with no empty, . or .. segment
# and no symlink in any component below that directory (a link could lead outside ~/.claude, R20).
_ki_prunable() {
  local rest base cur seg
  case $1 in
    "$HOME/.claude/agents/"?* | "$HOME/.claude/skills/"?*) ;;
    *) return 1 ;;
  esac
  rest=/${1#"$HOME/.claude/"}/
  [[ $rest != *//* && $rest != */./* && $rest != */../* ]] || return 1
  case $1 in "$HOME/.claude/agents/"*) base=$HOME/.claude/agents ;; *) base=$HOME/.claude/skills ;; esac
  cur=$base
  rest=${1#"$base/"}
  while [[ -n $rest ]]; do
    seg=${rest%%/*}
    cur=$cur/$seg
    [[ -L $cur ]] && return 1
    [[ $rest == */* ]] && rest=${rest#*/} || rest=""
  done
  return 0
}

# ki_prune <manifest> <placed>: design's three prune rows, then the new manifest. See the test's header.
ki_prune() {
  local man=${1-} placed=${2-} l p h cur d tmp
  local -A dest=()
  local -a keep=() bad=() gone=()
  (( $# == 2 )) || { printf 'error: usage: ki_prune <manifest> <placed>\n' >&2; return 1; }
  [[ $man == /* ]] || { printf 'error: manifest %s is not an absolute path\n' "$man" >&2; return 1; }
  _ki_man_ok "$man" || return 1
  if [[ -e $placed || -L $placed ]]; then
    [[ -f $placed && -r $placed ]] || { printf 'error: %s is not a readable file\n' "$placed" >&2; return 1; }
    while IFS= read -r l || [[ -n $l ]]; do
      _ki_line_ok "$l" || continue
      dest[${l#* }]=1
      keep+=("$l")
    done <"$placed"
  fi
  if [[ -f $man ]]; then
    while IFS= read -r l || [[ -n $l ]]; do
      [[ -z $l ]] && continue
      if ! _ki_line_ok "$l"; then
        bad+=("$l")
        printf 'bad %s\n' "$l"
        continue
      fi
      p=${l#* } h=${l%% *}
      [[ -n ${dest[$p]+set} ]] && continue
      [[ -e $p || -L $p ]] || continue
      if _ki_prunable "$p" && [[ -f $p && ! -L $p ]] && cur=$(_ki_sha "$p") && [[ $cur == "$h" ]] && rm -f -- "$p"; then
        printf 'pruned %s\n' "$p"
        [[ $p == "$HOME/.claude/skills/"* ]] && gone+=("$p")
      else
        keep+=("$l")
        printf 'kept %s\n' "$p"
      fi
    done <"$man"
  fi
  for p in ${gone[@]+"${gone[@]}"}; do
    d=$(dirname -- "$p")
    while [[ $d == "$HOME/.claude/skills/"?* ]]; do
      rmdir -- "$d" 2>/dev/null || break
      d=$(dirname -- "$d")
    done
  done
  mkdir -p -- "$(dirname -- "$man")" || return 1
  tmp=$(mktemp "$man.XXXXXX") || return 1
  {
    if (( ${#keep[@]} )); then printf '%s\n' "${keep[@]}" | LC_ALL=C sort -t ' ' -k 2; fi
    if (( ${#bad[@]} )); then printf '%s\n' "${bad[@]}"; fi
  } >"$tmp" || { rm -f -- "$tmp"; return 1; }
  mv -f -- "$tmp" "$man" || { rm -f -- "$tmp"; return 1; }
}
