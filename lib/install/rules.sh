# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR
# The installer's rules files (core-install R10, R11's order, R12's contents): the INSTALL_RULES checks, the order of
# the shared-rules block, and its Claude and Codex bodies. ki_put_block (block.sh) writes the block itself. Functions
# only: sourcing this file runs nothing. The contract each function keeps is in tests/test-install-rules.sh's header.
# shellcheck source=common.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

_ki_rules_refuse() { printf '%s\n' "$*" >&2; return 1; }

# _ki_core_rules <core dir>: the names of the core's rules/*.md files, in C order, one a line.
_ki_core_rules() {
  local f
  for f in "$1"/rules/*.md; do
    if [[ -f $f ]]; then printf '%s\n' "${f##*/}"; fi
  done | LC_ALL=C sort
}

# _ki_resolve_file <absolute path>: the physical path of a file, its directories' and its own symlinks followed.
_ki_resolve_file() {
  local p=$1 d t i=0
  while :; do
    d=${p%/*}; d=$(_ki_resolve "${d:-/}") || return 1
    p=${d%/}/${p##*/}
    [[ -L $p ]] || break
    (( ++i <= 40 )) || return 1
    t=$(readlink -- "$p") || return 1
    [[ $t == /* ]] || t=${p%/*}/$t
    p=$t
  done
  printf '%s\n' "$p"
}

# ki_rules_check <core dir> <kit dir> [<rules path>...]: 0 if every path may be installed (R10); else 1, the path named.
ki_rules_check() {
  (( $# >= 2 )) || { _ki_rules_refuse "ki_rules_check: needs a core and a kit directory"; return 1; }
  local core=$1 kit=$2 k p r n names
  shift 2
  [[ $kit == /* && -d $kit ]] || { _ki_rules_refuse "INSTALL_RULES: the kit directory $kit isn't a directory"; return 1; }
  k=$(_ki_resolve "$kit") || { _ki_rules_refuse "INSTALL_RULES: can't resolve the kit directory $kit"; return 1; }
  names=$(_ki_core_rules "$core")
  for p in "$@"; do
    [[ $p == /* ]] || { _ki_rules_refuse "INSTALL_RULES: $p isn't an absolute path"; return 1; }
    [[ -f $p ]] || { _ki_rules_refuse "INSTALL_RULES: $p doesn't exist or isn't a file"; return 1; }
    r=$(_ki_resolve_file "$p") || { _ki_rules_refuse "INSTALL_RULES: can't resolve $p"; return 1; }
    [[ $r == "$k"/* ]] || { _ki_rules_refuse "INSTALL_RULES: $p is outside the kit directory $kit (it is $r)"; return 1; }
    n=${p##*/}
    if grep -qxF -- "$n" <<<"$names"; then
      _ki_rules_refuse "INSTALL_RULES: $p has the name of a core rules file ($n)"; return 1
    fi
  done
}

# ki_rules_order <core dir> <kit dir> <install home> [<rules path>...]: the installed copies, in the block's order.
ki_rules_order() {
  (( $# >= 3 )) || { _ki_rules_refuse "ki_rules_order: needs a core, a kit and an install directory"; return 1; }
  local core=$1 kit=${2%/} home n p list=""
  home=$(ki_expand "$3"); home=${home%/}
  shift 3
  while IFS= read -r n; do
    [[ -z $n || $n == CORE-RULES.md ]] || list+="$home/rules/$n"$'\n'
  done <<<"$(_ki_core_rules "$core")"
  for p in "$@"; do
    [[ $p == "$kit"/* ]] || { _ki_rules_refuse "INSTALL_RULES: $p isn't under the kit directory $kit"; return 1; }
    list+="$home/${p#"$kit"/}"$'\n'
  done
  printf '%s%s/rules/CORE-RULES.md\n' "$list" "$home"
}

# ki_block_body <claude|codex> <core dir> <kit dir> <install home> [<rules path>...]: the block's body, in that order.
ki_block_body() {
  local mode=${1:-} list f body="" c first=1
  case $mode in claude|codex) ;; *) _ki_rules_refuse "ki_block_body: the mode is claude or codex, not '$mode'"; return 1 ;; esac
  shift
  list=$(ki_rules_order "$@") || return 1
  if [[ $mode == claude ]]; then
    while IFS= read -r f; do body+="@$(ki_tilde "$f")"$'\n'; done <<<"$list"
  else
    while IFS= read -r f; do
      [[ -f $f && -r $f ]] || { _ki_rules_refuse "ki_block_body: can't read the rules file $f"; return 1; }
    done <<<"$list"
    while IFS= read -r f; do
      c=$(cat -- "$f") || { _ki_rules_refuse "ki_block_body: can't read the rules file $f"; return 1; }
      (( first )) || body+=$'\n'
      first=0; body+="$c"$'\n'
    done <<<"$list"
  fi
  printf '%s' "$body"
}

# ki_extra_rules_check <core dir> <kit dir> <home> <install home> <install bin> <codex file> <kit name> [<item>...]:
# 0 if every INSTALL_EXTRA_RULES item may be installed (core-0-8-0-install R4); else 1, the first bad item named on
# stderr. <install home>, <install bin> and <codex file> are expanded paths (<codex file> may be empty). It reads only:
# a missing target's directories are resolved through the nearest existing parent and never created.
ki_extra_rules_check() {
  (( $# >= 7 )) || { _ki_rules_refuse "ki_extra_rules_check: needs a core, a kit, a home, an install home, an install bin, a Codex file and a kit name"; return 1; }
  local core=$1 kit=$2 home=$3 ih=$4 ib=$5 codex=$6 name=$7 item t hdr x r h msg real lr c
  local -a cands
  shift 7
  local -a prot=() under=() dirs=() preal=() pitem=()
  local i
  local -A seen=()
  h=$(_ki_resolve "$home") || { _ki_rules_refuse "INSTALL_EXTRA_RULES: can't resolve HOME $home"; return 1; }
  for x in "$home/.claude/CLAUDE.md" "$home/.claude/settings.json" "$codex"; do
    [[ -n $x ]] || continue
    prot+=("$x")
    if r=$(_ki_resolve_file "$x"); then prot+=("$r"); fi
    if [[ -L $x ]] && r=$(readlink -f -- "$x"); then prot+=("$r"); fi
  done
  for x in "$ih" "$ib" "$home/.config/$name" "$home/.claude/agents" "$home/.claude/skills"; do
    [[ -n $x ]] || continue
    under+=("$x")
    if r=$(_ki_resolve "$x"); then under+=("$r"); fi
  done
  for x in "$home/.claude" "$home/.config/$name" "$ih" "$ib" "${codex:+${codex%/*}}"; do
    [[ -n $x ]] || continue
    dirs+=("$x")
    if r=$(_ki_resolve "$x"); then dirs+=("$r"); fi
  done
  for item in "$@"; do
    if [[ $item != *'|'* || ${item#*'|'} == *'|'* ]]; then
      _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item' isn't a target, one bar, then a header or nothing"; return 1
    fi
    t=${item%%'|'*} hdr=${item#*'|'}
    t=$(ki_expand "$t")
    [[ $t == /* && $t != *$'\n'* ]] ||
      { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target isn't an absolute or ~/ path"; return 1; }
    [[ $t/ != *//* && $t/ != */./* && $t/ != */../* ]] ||
      { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target has an empty, . or .. segment"; return 1; }
    real=$(_ki_resolve_file "$t") ||
      { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': can't resolve the target (a loop, a dangling directory link, or a file where a directory belongs)"; return 1; }
    [[ $real == "$h"/* ]] ||
      { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target (it is $real) isn't strictly under HOME"; return 1; }
    [[ $real != */ && $real != */. && $real != */.. ]] ||
      { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target (it is $real) ends in a slash, . or .."; return 1; }
    cands=("$t" "$real")
    if [[ -L $t ]]; then
      lr=$(readlink -f -- "$t") ||
        { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': can't resolve the target's link"; return 1; }
      [[ $lr == "$h"/* ]] ||
        { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target's link leads to $lr, which isn't strictly under HOME"; return 1; }
      cands+=("$lr")
    fi
    for c in "${cands[@]}"; do
      for x in ${prot[@]+"${prot[@]}"}; do
        [[ $c != "$x" && $c != "$x"/* ]] ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target is, or is below, $x, which the installer writes itself"; return 1; }
      done
      for x in ${under[@]+"${under[@]}"}; do
        [[ $c != "$x" && $c != "$x"/* ]] ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target is inside $x, which the installer writes"; return 1; }
      done
      [[ -z ${seen[$c]+set} ]] ||
        { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': another item names the same target (${seen[$c]})"; return 1; }
      for x in ${dirs[@]+"${dirs[@]}"}; do
        [[ $c != "$x" && $x != "$c"/* ]] ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target is, or holds, $x, which the installer creates or writes"; return 1; }
      done
      for (( i = 0; i < ${#preal[@]}; i++ )); do
        [[ ${preal[$i]} != "$c"/* && $c != "${preal[$i]}"/* ]] ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item' and '${pitem[$i]}': one target is a directory above the other"; return 1; }
      done
    done
    for c in "${cands[@]}"; do
      preal+=("$c") pitem+=("$item")
      seen[$c]=$item
    done
    if [[ -n $hdr ]]; then
      msg=$(ki_rules_check "$core" "$kit" "$hdr" 2>&1 >/dev/null) ||
        { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the header: ${msg#INSTALL_RULES: }"; return 1; }
      [[ -r $hdr ]] || { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the header $hdr isn't readable"; return 1; }
      if [[ -e $t || -L $t ]] && [[ -L $t || ! -f $t ]]; then
        _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target exists and isn't a regular file, or is a symlink"; return 1
      fi
    else
      if [[ -L $t ]]; then
        lr=$(readlink -f -- "$t") ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': can't resolve the target's link"; return 1; }
        [[ ! -e ${lr%/*} || -d ${lr%/*} ]] ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target's link leads into something that isn't a directory"; return 1; }
        [[ ! -e $lr || ( -f $lr && -r $lr ) ]] ||
          { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target isn't a readable regular file (once its link is resolved)"; return 1; }
      fi
      [[ ! -e $real || ( -f $real && -r $real ) ]] ||
        { _ki_rules_refuse "INSTALL_EXTRA_RULES: '$item': the target isn't a readable regular file (once its link is resolved)"; return 1; }
    fi
  done
}
