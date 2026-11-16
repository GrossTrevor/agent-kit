# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, ALL, LOGDIR are set by the driver; the UNTESTED_* arrays are read by evidence.sh
# The affected-package graph slot and coverage (core-verify R13, R14, R15, R23; design.md "Stack modules", "Slots").
# Sourced; defines functions only. Needs stacks.sh (av_call, av_exit_ok, av_stack_fail), kit-common.sh
# (kit_changed_source), run.sh (fail_now, warn) and the adapter (ka_val).
#   av_targets <mod> <name> <entry> <out>   writes the module's "<dir>\t<reason>" targets to <out>: with --all every
#                       package (else "."); else the VERIFY_GRAPHS entry for <entry>, else the module's affected, else
#                       the packages that own a changed file, else "." only when packages is not offered either
#   av_coverage         after the modules ran: R14 (modules listed, none applied) and R13 (changed source outside every
#                       applied module's targets, unless EXTRA_FAST_CMD is set). Each file counts once.
AV_APPLIED=0       # modules whose detect exited 0
AV_COVER=()        # target dirs of those modules

av_graph_cmd() {  # av_graph_cmd <stack entry>: prints the VERIFY_GRAPHS command for it; 1 when there is none
  local graphs line
  ka_val graphs VERIFY_GRAPHS
  while IFS= read -r line; do
    [[ "$line" == *"|"* ]] || continue
    if [[ "${line%%|*}" == "$1" ]]; then printf '%s\n' "${line#*|}"; return 0; fi
  done <<<"$graphs"
  return 1
}

av_owners() {  # av_owners <packages file> <changed file>: the packages owning a changed file (longest dir prefix)
  local line dir f best bl l
  declare -A keep=()
  while IFS= read -r f || [[ -n "$f" ]]; do
    [[ -n "$f" ]] || continue
    best=""; bl=-1
    while IFS= read -r line || [[ -n "$line" ]]; do
      dir=${line%%$'\t'*}; dir=${dir#./}; dir=${dir%/}
      [[ -n "$dir" ]] || continue
      if [[ "$dir" == . || "$f" == "$dir"/* ]]; then
        [[ "$dir" == . ]] && l=0 || l=${#dir}
        if (( l > bl )); then best=$dir; bl=$l; fi
      fi
    done < "$1"
    [[ -z "$best" ]] || keep[$best]=1
  done < "$2"
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    dir=${line%%$'\t'*}; dir=${dir#./}; dir=${dir%/}
    [[ -n "${keep[$dir]:-}" ]] && printf '%s\n' "$line"
  done < "$1"
  return 0
}

av_targets() {  # av_targets <mod> <name> <entry> <out>
  local mod=$1 name=$2 entry=$3 out=$4 gcmd changed="$LOGDIR/stack-$2.changed" pk="$LOGDIR/stack-$2.packages"
  if (( ALL )); then
    av_call "$mod" "$name" packages
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name packages" "$AV_ERR" "$name packages exited $AV_RC"
    if [[ "$AV_RC" == 0 ]]; then awk -F'\t' '{ print $1 "\tall packages (--all)" }' "$AV_OUT" > "$out"
    else printf '.\tno package list from the module\n' > "$out"; fi
    return 0
  fi
  kit_changed_source "$ROOT" > "$changed" || fail_now 'at "changed files"'
  AV_CHANGED_FILE=$changed
  if gcmd=$(av_graph_cmd "$entry"); then
    av_call "$gcmd" "$name-graph" affected
    AV_CHANGED_FILE=""
    [[ "$AV_RC" == 0 ]] || av_stack_fail "$name graph" "$AV_ERR" "graph command $gcmd exited $AV_RC"
    cp "$AV_OUT" "$out"
    return 0
  fi
  av_call "$mod" "$name" affected
  AV_CHANGED_FILE=""
  av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name affected" "$AV_ERR" "$name affected exited $AV_RC"
  if [[ "$AV_RC" == 0 ]]; then cp "$AV_OUT" "$out"; return 0; fi
  av_call "$mod" "$name" packages
  av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name packages" "$AV_ERR" "$name packages exited $AV_RC"
  if [[ "$AV_RC" == 0 ]]; then
    cp "$AV_OUT" "$pk"
    av_owners "$pk" "$changed" > "$out"
  else
    printf '.\tno package list from the module\n' > "$out"
  fi
}

av_note_applied() {  # av_note_applied <targets file>: records an applied module and its target dirs
  local line dir
  AV_APPLIED=$((AV_APPLIED + 1))
  while IFS= read -r line || [[ -n "$line" ]]; do
    dir=${line%%$'\t'*}; dir=${dir#./}; dir=${dir%/}
    [[ -z "$dir" ]] || AV_COVER+=("$dir")
  done < "$1"
}

av_coverage() {
  local stacks changed f d covered bad=() n i list
  ka_val stacks VERIFY_STACKS
  [[ -n "$stacks" ]] || return 0   # evidence.sh's untested_account handles an empty list
  changed=$(kit_changed_source "$ROOT") || fail_now 'at "changed files"'
  [[ -n "$changed" ]] || return 0
  if (( AV_APPLIED == 0 )); then
    warn "no stack module checks this repo: nothing was typechecked, linted or tested"
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      UNTESTED_ITEMS+=("file $f"); UNTESTED_FILES=$((UNTESTED_FILES + 1))
    done <<<"$changed"
    return 0
  fi
  [[ -z "${EXTRA_FAST_CMD:-}" ]] || return 0
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    covered=0
    for d in "${AV_COVER[@]}"; do
      if [[ "$d" == . || "$f" == "$d"/* ]]; then covered=1; break; fi
    done
    (( covered )) || bad+=("$f")
  done <<<"$changed"
  n=${#bad[@]}
  (( n )) || return 0
  for f in "${bad[@]}"; do UNTESTED_ITEMS+=("file $f"); done
  UNTESTED_FILES=$((UNTESTED_FILES + n))
  list=""
  for ((i = 0; i < n && i < 10; i++)); do list+="${list:+ }${bad[i]}"; done
  (( n <= 10 )) || list+=" (and $((n - 10)) more)"
  warn "$n changed source files aren't checked by any stack module: $list"
}
