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
    # Read the list as av_ws_each does: kc_repos returns the status of its last glob test (1 when the last match isn't a
    # repo), which isn't a failure (review r1). Each repo's own git calls still fail closed in av_ratchet_changed.
    repos=$(kc_repos "$root") || true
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
av_ratchet_fail() {  # av_ratchet_fail <module> <kind> <dir> <why>: a call that failed (not exit 3): reported, never counted
  local l="failed: $1 $2 $3, $4"
  [[ -z "${AV_REPO_LABEL:-}" ]] || l="$AV_REPO_LABEL: $l"
  RAT_FAILED+=("$l"); RAT_NOCOUNT=$((RAT_NOCOUNT + 1))
}

av_ratchet_module() {  # av_ratchet_module <entry>: counts every package of one applied module in the current repo
  local entry=$1 mod name pk dir nd kind key line f c n files total k pre
  local -a dirs=()
  local -A got=() have=()
  mod=$(av_module_path "$entry") || { av_ratchet_fail "$entry" detect . "exit 2"; return 0; }
  name=${mod##*/}; name=${name%.sh}
  if [[ ! -f "$mod" || ! -x "$mod" ]]; then av_ratchet_fail "$name" detect . "exit 126"; return 0; fi
  AV_STATE_DIR="$ROOT/.agent/verify/$name"
  mkdir -p "$AV_STATE_DIR" "$LOGDIR" || { av_ratchet_fail "$name" detect . "exit 2"; return 0; }
  AV_MAIN_DIR=$(main_root "$ROOT") || AV_MAIN_DIR=$ROOT
  AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
  av_call "$mod" "$name" detect
  [[ "$AV_RC" != 1 ]] || return 0
  if [[ "$AV_RC" != 0 ]]; then av_ratchet_fail "$name" detect . "exit $AV_RC"; return 0; fi
  av_call "$mod" "$name" packages
  case $AV_RC in 0) ;; 3) return 0 ;; *) av_ratchet_fail "$name" packages . "exit $AV_RC"; return 0 ;; esac
  while IFS= read -r line || [[ -n "$line" ]]; do
    pk=${line%%$'\t'*}
    [[ -n "$pk" ]] || continue
    nd=$(av_ratchet_dir "$pk")
    [[ -z "${have["$nd"]+x}" ]] || continue
    have["$nd"]=1; dirs+=("$pk")
  done < "$AV_OUT"
  pre=""; [[ -z "${AV_REPO_LABEL:-}" ]] || pre="$AV_REPO_LABEL: "
  for dir in "${dirs[@]}"; do
    nd=$(av_ratchet_dir "$dir")
    for kind in lint typecheck; do
      av_call "$mod" "$name" counts "$kind" "$dir"
      case $AV_RC in
        0) ;;
        3) RAT_CANT+=("$pre$name $kind $nd: can't count"); RAT_NOCOUNT=$((RAT_NOCOUNT + 1)); continue ;;
        *) av_ratchet_fail "$name" "$kind" "$nd" "exit $AV_RC"; continue ;;
      esac
      key="$name"$'\t'"$kind"$'\t'"$nd"
      got=(); files=0; total=0; n=0
      while IFS= read -r line || [[ -n "$line" ]]; do
        f=${line%%$'\t'*}; c=${line#*$'\t'}
        if [[ "$line" != *$'\t'* || -z "$f" || ! "$c" =~ ^[1-9][0-9]{0,8}$ || -n "${got["$f"]+x}" ]]; then n=1; break; fi
        got["$f"]=$c
      done < "$AV_OUT"
      if (( n )); then av_ratchet_fail "$name" "$kind" "$nd" "bad output"; continue; fi
      RAT_COUNTED["$ROOT"$'\t'"$key"]=1
      for f in "${!got[@]}"; do
        c=${got["$f"]}
        files=$((files + 1)); total=$((total + c))
        RAT_ROWS+=("$key"$'\t'"$f"$'\t'"$c")
        RAT_REPO_ROWS["$ROOT"]+="$key"$'\t'"$f"$'\t'"$c"$'\n'
        RAT_HAVE["$ROOT"$'\t'"$key"$'\t'"$f"]=1
        k=${AV_RAT_ROWS["$key"$'\t'"$f"]:-}
        if [[ -z "$k" ]]; then RAT_NEW+=("$pre$f: new, no baseline row, now $c"); RAT_ABOVE_N=$((RAT_ABOVE_N + 1))
        elif (( c > k )); then RAT_ABOVE+=("$pre$f: baseline $k, now $c ($name $kind)"); RAT_ABOVE_N=$((RAT_ABOVE_N + 1))
        elif (( c < k )); then RAT_BELOW+=("$pre$f: baseline $k, now $c ($name $kind)"); RAT_BELOW_N=$((RAT_BELOW_N + 1)); fi
      done
      RAT_PKGS+=("$pre$name $kind $nd: $total findings in $files files")
    done
  done
  # baseline rows of a package counted now that have no current row: down to 0
  local bk bp
  for bk in "${!AV_RAT_ROWS[@]}"; do
    bp=${bk%$'\t'*}; f=${bk##*$'\t'}
    [[ -n "${RAT_COUNTED["$ROOT"$'\t'"$bp"]+x}" && "${bp%%$'\t'*}" == "$name" ]] || continue
    [[ -z "${RAT_HAVE["$ROOT"$'\t'"$bk"]+x}" ]] || continue
    RAT_BELOW+=("$pre$f: baseline ${AV_RAT_ROWS["$bk"]}, now 0 (${bp//$'\t'/ })"); RAT_BELOW_N=$((RAT_BELOW_N + 1))
  done
  return 0
}

av_ratchet_repo() {  # the per-repo body of mode_ratchet, run by av_ws_each with ROOT the repo
  local e stacks
  RAT_REPOS+=("$ROOT"); RAT_REPO_ROWS["$ROOT"]=""
  av_ratchet_load "$ROOT"
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    av_ratchet_module "$e"
  done <<<"$stacks"
}

av_ratchet_sorted() {  # av_ratchet_sorted <item>...: the items, one a line, in byte order
  (( $# )) || return 0
  printf '%s\n' "$@" | LC_ALL=C sort
}

av_ratchet_accept() {  # av_ratchet_accept: writes each repo's baseline; 0 when all were written
  local path dir r body f tmp wrote=0
  path=$(av_ratchet_path) || return 1
  if (( RAT_NOCOUNT > ${RAT_CANT_N:-0} )); then
    printf 'not accepted: a count failed (see the failed lines in %s), so no baseline was written\n' "$RAT_REPORT_REL"
    return 1
  fi
  dir=""; [[ "$path" != */* ]] || dir=${path%/*}
  for r in "${RAT_REPOS[@]}"; do
    if [[ -n "$dir" && ! -d "$r/$dir" ]]; then
      printf 'not accepted: %s has no directory %s for %s; create it, then run agent-verify ratchet --accept again\n' "$r" "$dir" "${path##*/}"
      return 1
    fi
  done
  for r in "${RAT_REPOS[@]}"; do
    f="$r/$path"; tmp="$f.new.$$"
    body=${RAT_REPO_ROWS["$r"]%$'\n'}
    {
      printf '# lint baseline: written by agent-verify ratchet --accept; review it and commit it, it takes effect once merged\n'
      printf '# <module>\t<lint|typecheck>\t<dir>\t<file>\t<count>\n'
      if [[ -n "$body" ]]; then printf '%s\n' "$body" | LC_ALL=C sort; fi
    } > "$tmp"
    if ! mv -f "$tmp" "$f"; then rm -f "$tmp"; printf 'not accepted: could not write %s\n' "$f"; return 1; fi
    printf 'wrote %s: not committed, commit it with your change\n' "$f"
    wrote=$((wrote + 1))
  done
  printf 'The baseline is %s in each repo (%d written). Review it, then commit it.\n' "$path" "$wrote"
  return 0
}

mode_ratchet() {  # the lint ratchet's counts: per repo, per applied module, per package; ALL=1, whatever changed
  local rc=0 outdir sum n a b c r
  ALL=1
  RAT_ROWS=(); RAT_ABOVE=(); RAT_BELOW=(); RAT_NEW=(); RAT_CANT=(); RAT_FAILED=(); RAT_PKGS=(); RAT_REPOS=()
  RAT_ABOVE_N=0; RAT_BELOW_N=0; RAT_NOCOUNT=0
  declare -gA RAT_COUNTED=() RAT_REPO_ROWS=() RAT_HAVE=()
  av_ws_each av_ratchet_repo
  RAT_CANT_N=${#RAT_CANT[@]}
  outdir="$ROOT/.agent/ratchet"
  mkdir -p "$outdir" || { echo "agent-verify: can't make $outdir"; return 2; }
  RAT_REPORT_REL=.agent/ratchet/report.md
  local -a rows=()
  if declare -F av_ws_active >/dev/null && av_ws_active; then
    rows=()
    for r in "${RAT_REPOS[@]}"; do
      while IFS= read -r n; do
        [[ -n "$n" ]] || continue
        rows+=("$(kc_repo_name "$r" "$ROOT")"$'\t'"$n")
      done <<<"${RAT_REPO_ROWS["$r"]}"
    done
  else
    rows=("${RAT_ROWS[@]}")
  fi
  { av_ratchet_sorted "${rows[@]}"; } > "$outdir/current.tsv"
  n=${#RAT_ROWS[@]}; a=$RAT_ABOVE_N; b=$RAT_BELOW_N; c=$RAT_NOCOUNT
  {
    printf '# Lint ratchet report\n\n%s rows, %s above the baseline, %s below, %s packages not counted.\n' "$n" "$a" "$b" "$c"
    printf '\n## Above the baseline\n\n'; av_ratchet_sorted "${RAT_ABOVE[@]}"
    printf '\n## New: no baseline row\n\n'; av_ratchet_sorted "${RAT_NEW[@]}"
    printf '\n## Below the baseline\n\n'; av_ratchet_sorted "${RAT_BELOW[@]}"
    printf "\n## Can't count\n\n"; av_ratchet_sorted "${RAT_CANT[@]}"
    printf '\n## Failed calls\n\n'; av_ratchet_sorted "${RAT_FAILED[@]}"
    printf '\n## Packages counted\n\n'; av_ratchet_sorted "${RAT_PKGS[@]}"
  } > "$outdir/report.md"
  printf 'RATCHET: %s rows, %s above the baseline, %s below, %s packages not counted. Report: %s\n' "$n" "$a" "$b" "$c" "$RAT_REPORT_REL"
  if (( ${ACCEPT:-0} )); then
    av_ratchet_accept || rc=1
    return "$rc"
  fi
  if (( a > 0 || ${#RAT_FAILED[@]} > 0 )); then rc=1; fi
  return "$rc"
}
AV_ATTENTION_HOOKS+=(av_ratchet_attention)
