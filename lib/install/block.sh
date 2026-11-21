# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR
# The installer's shared-rules block (core-install R11, R13, R14): one marked block a kit, in ~/.claude/CLAUDE.md and
# the Codex rules file. Functions only: sourcing this file runs nothing. The contract ki_put_block keeps is in
# tests/test-install-block.sh's header. It edits the user's own files, so it never truncates: anything it doesn't
# understand is left as it is, with a warning, and every write goes to a temp file that's renamed over the original.
# shellcheck source=common.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

_ki_block_refuse() { printf 'ki_put_block: %s\n' "$*" >&2; return 1; }

# ki_put_block <file> <kit name> [<body file> | -]: write the kit's block into <file> (the body from stdin when the third
# argument is - or absent). 0 written, or skipped with a warning; 1 refused, <file> untouched.
ki_put_block() {
  local f kit body b e real dir tmp line i bi=-1 ei=-1 nb=0 ne=0 noeol=0 out="" t
  local -a lines=()
  (( $# == 2 || $# == 3 )) || { _ki_block_refuse "usage: ki_put_block <file> <kit name> [<body file> | -]"; return 1; }
  f=$1 kit=$2
  [[ -n $f ]] || { _ki_block_refuse "no file given"; return 1; }
  [[ -n $kit && $kit != *$'\n'* ]] || { _ki_block_refuse "$f: no usable kit name"; return 1; }
  if [[ $# == 3 && $3 != - ]]; then
    [[ -f $3 && -r $3 ]] || { _ki_block_refuse "$f: can't read the block's body $3"; return 1; }
    body=$(cat -- "$3") || { _ki_block_refuse "$f: can't read the block's body $3"; return 1; }
  else
    body=$(cat) || { _ki_block_refuse "$f: can't read the block's body from stdin"; return 1; }
  fi
  b="<!-- $kit:begin -->" e="<!-- $kit:end -->"
  while IFS= read -r line; do
    [[ $line == "$b" || $line == "$e" ]] && { _ki_block_refuse "$f: the body holds the kit's own marker line $line"; return 1; }
  done <<<"$body"

  real=$f
  if [[ -L $f ]]; then real=$(readlink -f -- "$f") || { _ki_block_refuse "$f: can't resolve the link"; return 1; }; fi
  [[ ! -e $real || -f $real ]] || { _ki_block_refuse "$f: not a regular file"; return 1; }
  dir=$(dirname -- "$real")
  mkdir -p -- "$dir" 2>/dev/null || { _ki_block_refuse "$f: can't create $dir"; return 1; }
  if [[ -e $real ]]; then
    [[ -r $real ]] || { _ki_block_refuse "$f: can't read it"; return 1; }
    mapfile -t lines <"$real" || { _ki_block_refuse "$f: can't read it"; return 1; }
    if [[ -s $real ]]; then t=$(tail -c 1 -- "$real") || { _ki_block_refuse "$f: can't read it"; return 1; }; [[ -n $t ]] && noeol=1; fi
  fi
  for i in "${!lines[@]}"; do
    if [[ ${lines[i]} == "$b" ]]; then nb=$((nb + 1)); bi=$i; fi
    if [[ ${lines[i]} == "$e" ]]; then ne=$((ne + 1)); ei=$i; fi
  done
  if (( nb + ne > 0 )) && ! (( nb == 1 && ne == 1 && bi < ei )); then
    ki_warn "$f: the $kit block's markers don't pair up (begin $nb, end $ne); left it untouched"
    return 0
  fi
  (( nb == 0 )) && bi=${#lines[@]}
  # The text before the block, its trailing blank lines trimmed; then one blank line if there's text above.
  t=$bi
  while (( t > 0 )) && [[ ${lines[t - 1]} =~ ^[[:blank:]]*$ ]]; do t=$((t - 1)); done
  for ((i = 0; i < t; i++)); do out+=${lines[i]}$'\n'; done
  (( t > 0 )) && out+=$'\n'
  out+=$b$'\n'
  [[ -n $body ]] && out+=$body$'\n'
  out+=$e$'\n'
  if (( nb == 1 )); then
    for ((i = ei + 1; i < ${#lines[@]}; i++)); do
      out+=${lines[i]}
      (( i < ${#lines[@]} - 1 || ! noeol )) && out+=$'\n'
    done
  fi

  tmp=$(mktemp "$dir/.ki-block.XXXXXX" 2>/dev/null) || { _ki_block_refuse "$f: can't write in $dir"; return 1; }
  if [[ -e $real ]]; then
    cp -p -- "$real" "$tmp" 2>/dev/null || { rm -f -- "$tmp"; _ki_block_refuse "$f: can't copy its mode"; return 1; }
  else
    chmod "$(printf '%o' $(( 0666 & ~$(umask) )))" "$tmp" 2>/dev/null || true
  fi
  printf '%s' "$out" >"$tmp" 2>/dev/null || { rm -f -- "$tmp"; _ki_block_refuse "$f: can't write the temp file"; return 1; }
  mv -f -- "$tmp" "$real" 2>/dev/null || { rm -f -- "$tmp"; _ki_block_refuse "$f: can't replace it"; return 1; }
}
