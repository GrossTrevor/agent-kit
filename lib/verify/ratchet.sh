# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, LOGDIR, AV_* are set by the driver
# The lint ratchet (core-0-8-0-ratchet R5-R8, R12-R14; design.md §1, §2, §5). Sourced; defines functions only, apart from
# the one AV_ATTENTION_HOOKS line at the end. Every variable is read as ${X:-}: harnesses source lib/verify/*.sh under
# `set -u` with a minimal environment. Needs run.sh (run_in, warn), stacks.sh (av_call), the adapter and kit-common.sh.
#   av_ratchet_path          the baseline's path, relative to a repo: <first REPO_CONFIG entry's directory>/lint-baseline.tsv
#   av_ratchet_dir <dir>     the key form of a package dir: no leading ./ and no trailing /
#   av_ratchet_load [<root>] reads the baseline from the repo's merge-base (git show, in memory); a malformed or duplicate
#                            row means no baseline at all, with one warning; no merge-base or no file is silent
#   av_ratchet_has_rows <module name> <kind> <dir>   0 when the loaded baseline has rows for it
#   av_ratchet_step <module path> <name> <kind> <dir> <cmd>   a lint or typecheck step that holds when no count rose
#   av_ratchet_attention     a full-only AV_ATTENTION_HOOKS hook: names a baseline the branch or the tree changed

av_ratchet_path() {
  local list first
  ka_val list REPO_CONFIG
  first=${list%%$'\n'*}; first=${first#./}
  if [[ "$first" == */* ]]; then printf '%s/lint-baseline.tsv\n' "${first%/*}"; else printf 'lint-baseline.tsv\n'; fi
}

av_ratchet_dir() {  # av_ratchet_dir <dir>: sets nothing, prints the key form
  local d=${1:-}
  d=${d#./}; d=${d%/}
  [[ -n "$d" ]] || d=.
  printf '%s\n' "$d"
}

av_ratchet_load() {  # av_ratchet_load [<root>]
  declare -gA AV_RAT_ROWS=() AV_RAT_SUM=()
  AV_RAT_PATH=""
  local root=${1:-${ROOT:-}} cfg mb path content line n=0 tabs why="" m k d f c key
  [[ -n "$root" ]] || return 0
  cfg=$root
  if kit_scope "$root"; then cfg=${KS_CFG:-$root}; fi
  mb=$(kit_merge_base "$root" "$cfg" || true)
  [[ -n "$mb" ]] || return 0
  path=$(av_ratchet_path) || return 0
  content=$(git -C "$root" show "$mb:$path" 2>/dev/null) || return 0
  AV_RAT_PATH=$path
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1))
    [[ -n "$line" && "${line:0:1}" != "#" ]] || continue
    tabs=${line//[^$'\t']/}
    if (( ${#tabs} != 4 )); then why="not five tab-separated fields"; break; fi
    m=${line%%$'\t'*}; line=${line#*$'\t'}
    k=${line%%$'\t'*}; line=${line#*$'\t'}
    d=${line%%$'\t'*}; line=${line#*$'\t'}
    f=${line%%$'\t'*}; c=${line#*$'\t'}
    if [[ -z "$m" || -z "$d" || -z "$f" ]]; then why="an empty field"; break; fi
    if [[ "$k" != lint && "$k" != typecheck ]]; then why="kind '$k' isn't lint or typecheck"; break; fi
    if [[ ! "$c" =~ ^[1-9][0-9]{0,8}$ ]]; then why="count '$c' isn't a positive integer"; break; fi
    d=$(av_ratchet_dir "$d")
    key="$m"$'\t'"$k"$'\t'"$d"
    if [[ -n "${AV_RAT_ROWS["$key"$'\t'"$f"]+x}" ]]; then why="'$f' is listed twice for $m $k $d"; break; fi
    AV_RAT_ROWS["$key"$'\t'"$f"]=$c
    AV_RAT_SUM["$key"]=$(( ${AV_RAT_SUM["$key"]:-0} + c ))
  done <<<"$content"
  if [[ -n "$why" ]]; then
    AV_RAT_ROWS=(); AV_RAT_SUM=(); AV_RAT_PATH=""
    warn "lint baseline $path line $n: $why; ignored, so lint and typecheck steps run as without a baseline"
  fi
  return 0
}

av_ratchet_has_rows() {  # av_ratchet_has_rows <module name> <kind> <dir>
  declare -gA AV_RAT_SUM
  local d
  d=$(av_ratchet_dir "${3:-}")
  [[ -n "${AV_RAT_SUM["${1:-}"$'\t'"${2:-}"$'\t'"$d"]+x}" ]]
}

av_ratchet_step() {  # av_ratchet_step <module path> <name> <kind> <dir> <cmd>
  declare -gA AV_RAT_ROWS AV_RAT_SUM
  local mod=$1 name=$2 kind=$3 dir=$4 cmd=$5 rc wd nd key line f c b total=0 m lab err
  local -A cur=()
  local -a order=() risen=()
  wd=$dir; [[ "$wd" == /* ]] || wd="${ROOT:-.}/$wd"
  run_in "$wd" "$cmd"; rc=$?
  (( rc != 0 )) || return 0
  (( rc != 127 )) || return 127
  nd=$(av_ratchet_dir "$dir"); key="$name"$'\t'"$kind"$'\t'"$nd"
  av_call "$mod" "$name" counts "$kind" "$dir"
  case ${AV_RC:-1} in
    0) ;;
    3) printf "%s: can't count %s findings in %s, so the failed step stands\n" "$name" "$kind" "$nd"; return "$rc" ;;
    *) printf '%s: counts %s %s exited %s, so the failed step stands\n' "$name" "$kind" "$nd" "${AV_RC:-1}"
       if [[ -s "${AV_ERR:-}" ]]; then sed 's/^/    /' "$AV_ERR" | head -n 10; fi
       return "$rc" ;;
  esac
  while IFS= read -r line || [[ -n "$line" ]]; do
    f=${line%%$'\t'*}; c=${line#*$'\t'}
    if [[ "$line" != *$'\t'* || -z "$f" || ! "$c" =~ ^[1-9][0-9]{0,8}$ || -n "${cur["$f"]+x}" ]]; then
      printf "%s: counts %s %s printed a line that isn't '<file><TAB><positive count>' once per file: %s\n" "$name" "$kind" "$nd" "$line"
      return "$rc"
    fi
    cur["$f"]=$c; order+=("$f")
  done < "${AV_OUT:-/dev/null}"
  m=${AV_RAT_SUM["$key"]:-0}
  for f in "${order[@]}"; do
    c=${cur["$f"]}; b=${AV_RAT_ROWS["$key"$'\t'"$f"]:-0}
    total=$((total + c))
    if (( c > b )); then risen+=("ratchet: $f $b → $c"); fi
  done
  lab="$name $kind $nd"; [[ -z "${AV_REPO_LABEL:-}" ]] || lab="$AV_REPO_LABEL: $lab"
  if (( ${#risen[@]} == 0 )); then
    warn "$lab: held by the ratchet, $total findings, baseline $m"
    return 0
  fi
  err="$name: $kind findings rose above the baseline in $nd"
  printf '%s\n' "$err" "${risen[@]}"
  return "$rc"
}

av_ratchet_changed() {  # av_ratchet_changed <repo> <cfg root>: 0 when the branch or the tree changed the baseline
  local repo=$1 cfg=$2 mb path d st
  path=$(av_ratchet_path) || return 1
  mb=$(kit_merge_base "$repo" "$cfg" || true)
  if [[ -n "$mb" ]]; then
    d=$(git -C "$repo" diff --name-only "$mb" -- "$path" 2>/dev/null) || return 1
    [[ -z "$d" ]] || return 0
  fi
  st=$(git -C "$repo" status --porcelain --untracked-files=all -- "$path" 2>/dev/null) || return 1
  [[ -n "$st" ]]
}

av_ratchet_attention() {
  [[ "${MODE:-}" == full ]] || return 0
  local root=${ROOT:-} repos r pre cfg path
  [[ -n "$root" ]] || return 0
  path=$(av_ratchet_path) || return 0
  if declare -F av_ws_active >/dev/null && av_ws_active; then
    repos=$(kc_repos "$root") || return 0
    while IFS= read -r r; do
      [[ -n "$r" ]] || continue
      if av_ratchet_changed "$r" "$root"; then printf '%s: lint baseline: %s\n' "$(kc_repo_name "$r" "$root")" "$path"; fi
    done <<<"$repos"
    return 0
  fi
  pre=${AV_REPO_LABEL:-}; [[ -z "$pre" ]] || pre="$pre: "
  cfg=$root
  if kit_scope "$root"; then cfg=${KS_CFG:-$root}; fi
  if av_ratchet_changed "$root" "$cfg"; then printf '%slint baseline: %s\n' "$pre" "$path"; fi
  return 0
}
AV_ATTENTION_HOOKS+=(av_ratchet_attention)
