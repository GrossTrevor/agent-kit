# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, ALL, LOGDIR are set by the driver; the arrays are read by evidence.sh
# The stack module protocol (core-verify R8a, R12, R16, R18, R19, R20; design.md "Stack modules"). Sourced; defines
# functions only. Needs run.sh (step, fail_now, note, warn), tools.sh (need), evidence.sh (TEST_LOGS, UNTESTED_*),
# resolve.sh (av_module_path) and the adapter (ka_val).
#   av_plan_check <file>   0 when every line of the plan is valid; else 1, naming the first bad line on stderr
#   av_run_stacks          per VERIFY_STACKS module: detect, targets, plan <MODE>, check, run (fast and full)
# A module is called with the repo root as cwd and stdin from /dev/null. Verbs and exits are in design.md; any exit the
# table doesn't allow, an unknown plan line, a missing module: the run fails at a step naming the module and verb.

AV_KINDS=" install typecheck lint test property build mutation e2e extra "

av_plan_line_ok() {  # av_plan_line_ok <line>: sets AV_BAD to why not, and returns 1
  local line=$1 first=${1%%$'\t'*} rest n=0 t
  AV_BAD=""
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
    exec "$mod" "$@" ) >"$AV_OUT" 2>"$AV_ERR" </dev/null
  AV_RC=$?
}

av_exit_ok() {  # av_exit_ok <status> <allowed...>
  local s=$1 a; shift
  for a in "$@"; do [[ "$s" == "$a" ]] && return 0; done
  return 1
}

av_run_plan() {  # av_run_plan <file>: runs a plan already checked
  local line first rest kind label dir cmd pkg why before
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ -n "$line" ]] || continue
    first=${line%%$'\t'*}; rest=${line#*$'\t'}
    case $first in
      need) step extra "$rest works" need "$rest" ;;
      note) note "$rest" ;;
      warn) warn "$rest" ;;
      untested)
        pkg=${rest%%$'\t'*}; why=${rest#*$'\t'}
        warn "$pkg has no tests ($why) — changes there are untested"
        UNTESTED_PACKAGES=$((UNTESTED_PACKAGES + 1)); UNTESTED_ITEMS+=("package $pkg") ;;
      step)
        kind=${rest%%$'\t'*}; rest=${rest#*$'\t'}
        label=${rest%%$'\t'*}; rest=${rest#*$'\t'}
        dir=${rest%%$'\t'*}; cmd=${rest#*$'\t'}
        before=$STEPS
        step "$kind" "$label" run_in "$ROOT/$dir" "$cmd"
        if (( STEPS > before )); then
          case $kind in test|property|e2e) TEST_LOGS+=("$LAST_LOG") ;; esac
        fi ;;
    esac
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

  local targets="$LOGDIR/stack-$name.targets" changed="$LOGDIR/stack-$name.changed" got=0
  if (( ALL )); then
    av_call "$mod" "$name" packages
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name packages" "$AV_ERR" "$name packages exited $AV_RC"
    [[ "$AV_RC" == 0 ]] && { cp "$AV_OUT" "$targets" && got=1; }
  else
    kit_changed_source "$ROOT" > "$changed" || fail_now 'at "changed files"'
    AV_CHANGED_FILE=$changed
    av_call "$mod" "$name" affected
    AV_CHANGED_FILE=""
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name affected" "$AV_ERR" "$name affected exited $AV_RC"
    [[ "$AV_RC" == 0 ]] && { cp "$AV_OUT" "$targets" && got=1; }
  fi
  (( got )) || printf '.\tno package list from the module\n' > "$targets"

  AV_TARGETS_FILE=$targets
  av_call "$mod" "$name" plan "$MODE"
  AV_TARGETS_FILE=""
  av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name plan $MODE" "$AV_ERR" "$name plan $MODE exited $AV_RC"
  [[ "$AV_RC" == 3 ]] && return 0
  pf="$LOGDIR/stack-$name.plan"
  cp "$AV_OUT" "$pf" || fail_now "at \"$name plan $MODE\""
  if ! detail=$(av_plan_check "$pf" 2>&1); then
    av_stack_fail "$name plan $MODE" "$AV_ERR" "$name plan $MODE printed a bad plan: $detail"
  fi
  av_run_plan "$pf"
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
