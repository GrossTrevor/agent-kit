# shellcheck shell=bash
# The installer's shared helpers (core-install R2, R7): ~ expansion, the INSTALL_HOME safety check, warnings and the
# refusal. Functions only: sourcing this file runs nothing, so sourcing it twice changes nothing. The contract each
# function keeps is in tests/test-install-common.sh's header.

# ki_expand <path>: a leading ~ or ~/ becomes $HOME; anything else comes back as given.
ki_expand() {
  # shellcheck disable=SC2088  # the literal ~ is what's matched
  case $1 in
    '~') printf '%s\n' "$HOME" ;;
    '~/'*) printf '%s/%s\n' "$HOME" "${1#'~/'}" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# ki_tilde <path>: $HOME, or a path under it, in the ~ form; anything else comes back as given.
ki_tilde() {
  # shellcheck disable=SC2088  # the literal ~ is the output
  if [[ $HOME != /* ]]; then printf '%s\n' "$1"
  elif [[ $1 == "$HOME" ]]; then printf '~\n'
  elif [[ $1 == "$HOME"/* ]]; then printf '~/%s\n' "${1#"$HOME"/}"
  else printf '%s\n' "$1"; fi
}

# ki_warn <words...>: keep one warning for the summary. ki_warnings prints them in order, one a line.
ki_warn() { KI_WARNINGS+=("$*"); }
ki_warnings() { [[ -n ${KI_WARNINGS[*]+set} ]] || return 0; printf '%s\n' "${KI_WARNINGS[@]}"; }

# ki_die <words...>: name the reason on stderr and exit 1.
ki_die() { printf 'error: %s\n' "$*" >&2; exit 1; }

# _ki_resolve <absolute path>: the physical path, every existing component's symlinks followed and the missing tail
# taken as written. Fails (prints nothing) on a loop, a dangling link, a directory it can't search or a non-directory.
_ki_resolve() {
  local rest=$1 cur=/ c t missing=0
  [[ $rest == /* && $rest != *$'\n'* ]] || return 1
  while [[ -n $rest ]]; do
    rest=${rest#/}; c=${rest%%/*}
    if [[ $rest == */* ]]; then rest=/${rest#*/}; else rest=""; fi
    [[ -z $c || $c == . ]] && continue
    if [[ $c == .. ]]; then cur=${cur%/*}; cur=${cur:-/}; continue; fi
    t=${cur%/}/$c
    if (( missing )); then cur=$t; continue; fi
    [[ -d $cur && -x $cur ]] || return 1
    if t=$(cd -P -- "$t" 2>/dev/null && pwd -P); then cur=$t
    elif [[ -L ${cur%/}/$c || -e ${cur%/}/$c ]]; then return 1
    else missing=1; cur=${cur%/}/$c; fi
  done
  printf '%s\n' "$cur"
}
_ki_unsafe() { printf 'unsafe install directory %s: %s\n' "$1" "$2" >&2; return 1; }

# _ki_conf_name <adapter.conf>: the KIT_NAME the adapter would read from the file, as text and never sourced.
# The same rules as lib/adapter.sh (ka_load, ka_unquote_to): blanks before KEY allowed, the last line wins, "..." or
# '...' kept whole, else a trailing " # comment" dropped. No such line is the adapter's default, agent-kit.
_ki_conf_name() {
  local l v="" found=0 re='^[[:space:]]*KIT_NAME=(.*)$'
  while IFS= read -r l || [[ -n $l ]]; do
    [[ $l =~ $re ]] || continue
    found=1; v=${BASH_REMATCH[1]}
  done <"$1"
  (( found )) || { printf 'agent-kit\n'; return 0; }
  v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
  if [[ $v == \"*\" && ${#v} -ge 2 ]]; then v=${v:1:${#v}-2}; v=${v//\\\"/\"}
  elif [[ $v == \'*\' && ${#v} -ge 2 ]]; then v=${v:1:${#v}-2}
  else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
  printf '%s\n' "$v"
}

# ki_safe_dir <dir> [<install_bin> [<kit_name>]]: exit 0 if <dir> may be replaced by an install (R7); else 1 and the
# reason. With a kit name, an earlier install is replaced only when its kit/adapter.conf names the same KIT_NAME.
# It also refuses a directory that is, holds or is inside ~/.claude/agents, ~/.claude/skills or ~/.config/<kit name>.
ki_safe_dir() {
  local given=$1 p h r s rs first have
  local -a shared own
  p=$(ki_expand "$given")
  [[ $HOME == /* ]] || { _ki_unsafe "'$given'" "HOME isn't an absolute path"; return 1; }
  [[ $p == /* ]] || { _ki_unsafe "'$given'" "not an absolute or ~/ path"; return 1; }
  h=$(_ki_resolve "$HOME") || { _ki_unsafe "'$given'" "can't resolve HOME"; return 1; }
  r=$(_ki_resolve "$p") || { _ki_unsafe "'$given'" "can't resolve it (a symlink loop or dangling link, a directory it can't search, or a file)"; return 1; }
  [[ $r == "$h"/*/* ]] || { _ki_unsafe "'$given'" "it resolves to $r, not at least two levels under HOME"; return 1; }
  shared=("$HOME/.claude" "$HOME/.codex" "$HOME/.config" "$HOME/.local" "$HOME/.local/share" "$HOME/.local/bin")
  [[ -n ${2:-} ]] && shared+=("$(ki_expand "$2")")
  for s in "${shared[@]}"; do
    rs=$(_ki_resolve "$s") || { _ki_unsafe "'$given'" "can't resolve the shared directory $s"; return 1; }
    [[ $r == "$rs" || $rs == "$r"/* ]] && { _ki_unsafe "'$given'" "it is, or holds, the shared directory $s"; return 1; }
  done
  # The installer's own directories (core-install D-5: A): is, holds or is inside any of them.
  own=("$HOME/.claude/agents" "$HOME/.claude/skills")
  [[ -n ${3:-} ]] && own+=("$HOME/.config/$3")
  for s in "${own[@]}"; do
    rs=$(_ki_resolve "$s") || { _ki_unsafe "'$given'" "can't resolve $s"; return 1; }
    [[ $r == "$rs" || $rs == "$r"/* || $r == "$rs"/* ]] &&
      { _ki_unsafe "'$given'" "it is, holds or is inside $s, which the installer writes"; return 1; }
  done
  [[ -e $r ]] || return 0
  [[ -d $r ]] || { _ki_unsafe "'$given'" "not a directory"; return 1; }
  first=$(find "$r" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null) || { _ki_unsafe "'$given'" "can't read it"; return 1; }
  [[ -z $first || ( -f $r/core/VERSION && -f $r/kit/adapter.conf ) ]] ||
    { _ki_unsafe "'$given'" "not empty, and not an earlier install (no core/VERSION and kit/adapter.conf)"; return 1; }
  if [[ -n $first && -n ${3:-} ]]; then
    have=$(_ki_conf_name "$r/kit/adapter.conf") || have=""
    [[ $have == "$3" ]] ||
      { _ki_unsafe "'$given'" "it holds another kit's install (KIT_NAME '$have', not '$3')"; return 1; }
  fi
  return 0
}
