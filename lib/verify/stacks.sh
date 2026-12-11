# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, ALL, LOGDIR are set by the driver; the arrays are read by evidence.sh
# The stack module protocol (core-verify R8a, R12, R16, R18, R19, R20; design.md "Stack modules"). Sourced; defines
# functions only. Needs run.sh (step, fail_now, note, warn), tools.sh (need), evidence.sh (TEST_LOGS, UNTESTED_*),
# resolve.sh (av_module_path) and the adapter (ka_val).
#   av_plan_check <file>   0 when every line of the plan is valid; else 1, naming the first bad line on stderr
#   av_run_stacks          per VERIFY_STACKS module: detect, targets, plan <MODE>, check, run (fast and full)
# A module is called with the repo root as cwd and stdin from /dev/null. Verbs and exits are in design.md; any exit the
# table doesn't allow, an unknown plan line, a missing module: the run fails at a step naming the module and verb.

AV_KINDS=" install typecheck lint test suite property build mutation e2e extra "

av_plan_line_ok() {  # av_plan_line_ok <line>: sets AV_BAD to why not, and returns 1
  local line=$1 first=${1%%$'\t'*} rest n=0 t
  AV_BAD=""
  if [[ "$first" == step && "$line" == *$'\t'may-be-missing ]]; then   # R12: the last field, on lint only
    [[ "$line" == step$'\t'lint$'\t'* ]] || { AV_BAD="may-be-missing is allowed only on a lint step"; return 1; }
    line=${line%$'\t'may-be-missing}
  fi
  [[ "$line" == *$'\t'* ]] && rest=${line#*$'\t'} || rest=""
  t=$rest
  while [[ "$t" == *$'\t'* ]]; do n=$((n + 1)); t=${t#*$'\t'}; done   # n tabs after the first field
  case $first in
    need)     [[ -n "$rest" ]] || { AV_BAD="need line without a tool"; return 1; } ;;
    note|warn) [[ "$line" == *$'\t'* ]] || { AV_BAD="$first line without text"; return 1; } ;;
    untested)
      if (( n < 1 )) || [[ -z "${rest%%$'\t'*}" ]]; then AV_BAD="untested line needs a package and a reason"; return 1; fi ;;
    step)
      (( n >= 3 )) || { AV_BAD="step line needs kind, label, dir and command"; return 1; }
      [[ "$AV_KINDS" == *" ${rest%%$'\t'*} "* && -n "${rest%%$'\t'*}" ]] || { AV_BAD="unknown step kind '${rest%%$'\t'*}'"; return 1; } ;;
    *) AV_BAD="unknown plan line '$first'"; return 1 ;;
  esac
  return 0
}

av_plan_check() {  # av_plan_check <file>
  local line n=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    n=$((n + 1)); line=${line%$'\r'}
    [[ -n "$line" ]] || continue
    if ! av_plan_line_ok "$line"; then printf 'plan line %d: %s\n' "$n" "$AV_BAD" >&2; return 1; fi
  done < "$1"
  return 0
}

av_stack_fail() {  # av_stack_fail <label> <stderr file> [<detail>]: shows the module's stderr, then fails the run
  local label=$1 err=${2:-} detail=${3:-}
  [[ -z "$detail" ]] || printf '%s\n' "$detail"
  if [[ -n "$err" && -s "$err" ]]; then printf 'module stderr:\n'; sed 's/^/    /' "$err"; fi
  # a scanner that already failed (full) stays listed beside this failure
  if [[ "$MODE" == full ]] && declare -F av_scan_list >/dev/null; then av_scan_list; fi
  fail_now "at \"$label\""
}

av_call() {  # av_call <module> <name> <verb> [args]: stdout to $AV_OUT, stderr to $AV_ERR, status in $AV_RC
  local mod=$1 name=$2; shift 2
  AV_OUT="$LOGDIR/stack-$name.out"; AV_ERR="$LOGDIR/stack-$name.err"
  ( cd "$ROOT" || exit 126
    export AV_ROOT="$ROOT" AV_MAIN="$AV_MAIN_DIR" AV_MODE="$MODE" AV_ALL="$ALL" AV_STATE="$AV_STATE_DIR" \
      CORE_HOME="$CORE_HOME" KIT_DIR="$KIT_DIR"
    if [[ -n "${AV_CHANGED_FILE:-}" ]]; then export AV_CHANGED="$AV_CHANGED_FILE"; else unset AV_CHANGED; fi
    if [[ -n "${AV_TARGETS_FILE:-}" ]]; then export AV_TARGETS="$AV_TARGETS_FILE"; else unset AV_TARGETS; fi
    # AV_SECTION: only the attention call sets AV_SECTION_FILE; every other verb sees it unset
    if [[ -n "${AV_SECTION_FILE:-}" ]]; then export AV_SECTION="$AV_SECTION_FILE"; else unset AV_SECTION; fi
    exec "$mod" "$@" ) >"$AV_OUT" 2>"$AV_ERR" </dev/null
  AV_RC=$?
}

av_exit_ok() {  # av_exit_ok <status> <allowed...>
  local s=$1 a; shift
  for a in "$@"; do [[ "$s" == "$a" ]] && return 0; done
  return 1
}

av_run_plan() {  # av_run_plan <file> [<module path> <name>]: runs a plan already checked. With a module, a lint or typecheck
  # step whose module, kind and dir have baseline rows is a ratchet step (ratchet.sh); av_ws_root_plan passes none.
  local line first rest kind label dir cmd pkg why before rmod=${2:-} rname=${3:-} rat mm
  AV_PLAN_RAN=0   # 1 once a step ran or an untested line was read (the targets are accounted for)
  while IFS= read -r -u 3 line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ -n "$line" ]] || continue
    first=${line%%$'\t'*}; rest=${line#*$'\t'}
    case $first in
      need) step extra "$rest works" need "$rest" ;;
      note) note "$rest" ;;
      warn) warn "$rest" ;;
      untested)
        pkg=${rest%%$'\t'*}; why=${rest#*$'\t'}
        warn "${AV_REPO_LABEL:+$AV_REPO_LABEL/}$pkg has no tests ($why) — changes there are untested"
        AV_PLAN_RAN=1
        UNTESTED_PACKAGES=$((UNTESTED_PACKAGES + 1)); UNTESTED_ITEMS+=("package $pkg") ;;
      step)
        kind=${rest%%$'\t'*}; rest=${rest#*$'\t'}
        label=${rest%%$'\t'*}; rest=${rest#*$'\t'}
        dir=${rest%%$'\t'*}; cmd=${rest#*$'\t'}
        before=$STEPS
        mm=0
        if [[ "$kind" == lint && "$cmd" == *$'\t'may-be-missing ]]; then mm=1; cmd=${cmd%$'\t'may-be-missing}; fi
        rat=0
        if [[ -n "$rmod" && ( "$kind" == lint || "$kind" == typecheck ) ]] && av_ratchet_has_rows "$rname" "$kind" "$dir"; then rat=1; fi
        if (( mm )); then AV_MAY_MISS=1; fi
        if (( rat )); then step "$kind" "$label" av_ratchet_step "$rmod" "$rname" "$kind" "$dir" "$cmd"
        else step "$kind" "$label" run_in "$ROOT/$dir" "$cmd"; fi
        if (( mm )); then AV_MAY_MISS=0; fi
        if (( STEPS > before )); then
          AV_PLAN_RAN=1   # a step SKIP skipped didn't run, so it doesn't cover its targets (D-4)
          case $kind in test|suite|property|e2e) TEST_LOGS+=("$LAST_LOG") ;; esac
        fi ;;
    esac
  done 3< "$1"
}

av_note_covered() {  # av_note_covered <targets file>: the module's target dirs count as covered (graph.sh's AV_COVER)
  local line dir
  while IFS= read -r line || [[ -n "$line" ]]; do
    dir=${line%%$'\t'*}; dir=${dir#./}; dir=${dir%/}
    [[ -z "$dir" ]] || AV_COVER+=("$dir")
  done < "$1"
}

av_run_module() {  # av_run_module <entry>
  local entry=$1 mod name pf detail
  mod=$(av_module_path "$entry") || fail_now "at \"stack module $entry\""
  name=${mod##*/}; name=${name%.sh}
  if [[ ! -f "$mod" || ! -x "$mod" ]]; then
    printf 'stack module %s: %s is missing or not executable\n' "$name" "$mod"
    fail_now "at \"stack module $name\""
  fi
  AV_STATE_DIR="$ROOT/.agent/verify/$name"
  mkdir -p "$AV_STATE_DIR" "$LOGDIR" || fail_now "at \"stack module $name\""
  AV_MAIN_DIR=$(main_root "$ROOT") || AV_MAIN_DIR=$ROOT
  AV_CHANGED_FILE=""; AV_TARGETS_FILE=""

  av_call "$mod" "$name" detect
  if [[ "$AV_RC" == 1 ]]; then return 0; fi
  av_exit_ok "$AV_RC" 0 || av_stack_fail "$name detect" "$AV_ERR" "$name detect exited $AV_RC"
  detail=$(head -n1 "$AV_OUT"); [[ -z "$detail" ]] || note "$name: $detail"

  local targets="$LOGDIR/stack-$name.targets"
  av_targets "$mod" "$name" "$entry" "$targets"
  AV_APPLIED=$((AV_APPLIED + 1))

  AV_TARGETS_FILE=$targets
  av_call "$mod" "$name" plan "$MODE"
  AV_TARGETS_FILE=""
  av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name plan $MODE" "$AV_ERR" "$name plan $MODE exited $AV_RC"
  [[ "$AV_RC" == 3 ]] && return 0   # nothing planned: its targets stay uncovered
  pf="$LOGDIR/stack-$name.plan"
  cp "$AV_OUT" "$pf" || fail_now "at \"$name plan $MODE\""
  if ! detail=$(av_plan_check "$pf" 2>&1); then
    av_stack_fail "$name plan $MODE" "$AV_ERR" "$name plan $MODE printed a bad plan: $detail"
  fi
  if [[ "$MODE" == fast || "$MODE" == full ]]; then
    av_ratchet_load "$ROOT"; av_run_plan "$pf" "$mod" "$name"
  else av_run_plan "$pf"; fi
  (( AV_PLAN_RAN )) && av_note_covered "$targets"
  return 0
}

av_run_stacks() {
  local stacks e
  ka_val stacks VERIFY_STACKS
  [[ -n "$stacks" ]] || return 0
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    av_run_module "$e"
  done <<<"$stacks"
}
