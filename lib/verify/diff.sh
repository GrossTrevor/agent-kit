# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, MODE, LOGDIR, ALL, AV_HOME are set by the driver; RISK_PATHS, DIFF_CMD by the config
# agent-verify diff: the change report (core-verify R32, R17's read side, R10; design.md "diff, audit, paths, formal, e2e").
# Sourced; defines functions only. Read-only apart from the report and .agent/logs: the verify stamp is never touched.
#   mode_diff             writes the report (RISK_REPORT_FILE, default .agent/change-report.md), prints the
#                         "CHANGE REPORT:" line; finish prints the summary line and names the path (REPORT_REL)
#   diff_attention        the Needs attention lines of the risk rules, vendored code, deleted tests and untested items
#   diff_hooks            every line each AV_ATTENTION_HOOKS function prints, in the array's order. Other lib/verify
#                         files append function names at source time (AV_ATTENTION_HOOKS+=(name)); finish calls this in
#                         `full` too. A hook prints plain lines and may read $ROOT. This file never resets the array.
# Needs run.sh, stacks.sh (av_call, av_stack_fail), graph.sh (av_targets), resolve.sh, the adapter and kit-common.sh.
declare -ga AV_ATTENTION_HOOKS
REPORT_REL=""

# label|ERE (the label runs to the first '|'); AV_RISK_NOT[label] = paths the rule doesn't cover
AV_RISK_DEFAULT=(
  'database migrations|(^|/)(migrations|drizzle)/|(^|/)prisma/(migrations/|schema\.prisma$)|(^|/)supabase/migrations/'
  'auth, sessions, permissions|(^|/)(auth|middleware)(\.[cm]?[jt]sx?$|/)|(^|/)[^/]*(session|permission|rbac|policy|policies)[^/]*\.[cm]?[jt]sx?$'
  'access rules|(^|/)(firestore|storage|database)\.rules$|(^|/)supabase/.*polic'
  'API surface|(^|/)(src/)?(app|pages)/api/|(^|/)(api|routes|trpc|graphql)/'
  'env and runtime config|(^|/)\.env\.(example|sample|template)$|(^|/)env\.[cm]?[jt]s$|(^|/)(next|vite|nuxt|astro|svelte)\.config\.'
  'CI|^\.github/|^\.gitlab-ci\.ya?ml$|^bitbucket-pipelines\.yml$|^\.circleci/|^azure-pipelines\.ya?ml$|^Jenkinsfile$|^\.buildkite/'
  'deploy config|(^|/)(vercel\.json|netlify\.toml|railway\.(json|toml)|firebase\.json|fly\.toml|wrangler\.toml|render\.yaml|Procfile|Dockerfile[^/]*|(docker-)?compose[^/]*\.ya?ml)$'
)
# routes/ inside a client state or UI tree (redux reducers/actions, components, stores) is client routing.
declare -gA AV_RISK_NOT=(
  ['API surface']='(^|/)(reducers|actions|components|store|stores|slices|features)/([^/]+/)*routes/'
)

# risk_label <path>: the label of the first matching risk rule: RISK_PATHS entries first (EREs, optionally
# "label=ERE" with _ and - in the label shown as spaces), then the defaults and their exceptions (D-11: a project's
# own label wins over a default one for the same path; the level and the count don't change); 1 when none
risk_label() {
  local f=$1 r re lab; local -a extra
  read -r -a extra <<<"${RISK_PATHS:-}"
  for r in "${extra[@]}"; do
    if [[ "$r" =~ ^([A-Za-z][A-Za-z0-9_-]*)=(.+)$ ]]; then lab=${BASH_REMATCH[1]//[_-]/ }; re=${BASH_REMATCH[2]}
    else lab="project risk path"; re=$r; fi
    grep -Eq -- "$re" <<<"$f" && { echo "$lab"; return 0; }
  done
  # the lint baseline (ratchet.sh): its path from the first REPO_CONFIG entry, computed now; RISK_PATHS above still wins
  if re=$(av_ratchet_path 2>/dev/null) && [[ -n "$re" && "$f" == "$re" ]]; then echo "lint baseline"; return 0; fi
  for r in "${AV_RISK_DEFAULT[@]}"; do
    lab=${r%%|*}; re=${r#*|}
    [[ "$f" =~ $re ]] || continue
    [[ -n "${AV_RISK_NOT[$lab]:-}" && "$f" =~ ${AV_RISK_NOT[$lab]} ]] && continue
    echo "$lab"; return 0
  done
  return 1
}

diff_hooks() {  # every AV_ATTENTION_HOOKS function's stdout, in the array's order; a failing hook adds nothing
  local h
  for h in "${AV_ATTENTION_HOOKS[@]}"; do
    declare -F "$h" >/dev/null || continue
    "$h" 2>/dev/null || true
  done
  return 0
}

diff_untested() {  # the untested lines (R17): the items when untested.txt's fingerprint matches the tree, else unknown
  local f="$ROOT/.agent/verify/untested.txt" fp="" want="" line first=1 lab=${AV_REPO_LABEL:-}
  # in a workspace the record is the workspace root's, its items prefixed with the repo's name (workspace.sh)
  [[ -z "$lab" ]] || f="${AV_WS_ROOT:-$ROOT}/.agent/verify/untested.txt"
  [[ -f "$f" ]] && IFS= read -r want < "$f"
  kit_scope "$ROOT" && fp=$(kit_scope_fingerprint "$ROOT")
  if [[ "$fp" =~ $KIT_HEX64 && "$fp" == "$want" ]]; then
    while IFS= LC_ALL=C read -r line || [[ -n "$line" ]]; do
      if (( first )); then first=0; continue; fi
      [[ -z "$lab" || "${line#* }" == "$lab/"* ]] || continue
      [[ -z "$line" ]] || printf -- '- untested: %s\n' "$(kc_print_path <<<"$line")"
    done < "$f"
  else
    printf -- '%s\n' "- untested status is unknown until \`fast\` runs (its record is missing or doesn't match this tree)"
  fi
}

diff_lines() {  # diff_lines <text>: the number of non-empty lines
  local n=0 l
  while IFS= read -r l; do [[ -z "$l" ]] || n=$((n + 1)); done <<<"$1"
  echo "$n"
}

# av_attention_call <module> <name> <merge-base> (design §3): the module's `attention` verb, with AV_SECTION a fresh
# path under $LOGDIR for this call only. Sets AV_ATT_LINES (stdout, exit 0) and AV_ATT_SECT ("### <name>" and the first
# 200 lines of a non-empty section file; the heading's "###" is added at render, in place of a leading \001); both empty on exit 3. Any other exit fails the run.
av_attention_call() {
  local mod=$1 name=$2 mb=$3 sec="$LOGDIR/attention-$2.md"
  AV_ATT_LINES=""; AV_ATT_SECT=""
  rm -f "$sec" || fail_now "at \"$name attention\""
  AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
  AV_SECTION_FILE=$sec; av_call "$mod" "$name" attention "$mb"; AV_SECTION_FILE=""
  av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name attention" "$AV_ERR" "$name attention exited $AV_RC"
  [[ "$AV_RC" == 0 ]] || return 0
  AV_ATT_LINES=$(cat "$AV_OUT")
  if [[ -s "$sec" ]]; then AV_ATT_SECT=$(printf '\001%s\n' "$name"; head -n 200 "$sec"; echo); fi
  return 0
}

# full: each applied module's attention lines for this repo (the checkout is ROOT), outside any step, appended to
# $AV_ATTN_FULL (prefixed with the repo's name in a workspace); finish prints them (run.sh).
av_full_attention() {
  local e mod name stacks mb cfg=$ROOT l pre=""
  if kit_scope "$ROOT"; then cfg=$KS_CFG; fi
  mb=$(kit_merge_base "$ROOT" "$cfg" || true)
  [[ -n "$mb" ]] || return 0
  [[ -z "${AV_REPO_LABEL:-}" ]] || pre="$AV_REPO_LABEL: "
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    mod=$(av_module_path "$e") || fail_now "at \"stack module $e\""
    name=${mod##*/}; name=${name%.sh}
    [[ -f "$mod" && -x "$mod" ]] || continue   # the plan step already failed on a missing one
    AV_STATE_DIR="$ROOT/.agent/verify/$name"
    mkdir -p "$AV_STATE_DIR" "$LOGDIR" || fail_now "at \"stack module $name\""
    AV_MAIN_DIR=$(main_root "$ROOT") || AV_MAIN_DIR=$ROOT
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" detect
    [[ "$AV_RC" == 1 ]] && continue
    av_exit_ok "$AV_RC" 0 || av_stack_fail "$name detect" "$AV_ERR" "$name detect exited $AV_RC"
    av_attention_call "$mod" "$name" "$mb"
    while IFS= read -r l; do
      [[ -z "$l" ]] || printf '%s%s: %s\n' "$pre" "$name" "$l" >> "$AV_ATTN_FULL" || fail_now "at \"$name attention\""
    done <<<"$AV_ATT_LINES"
  done <<<"$stacks"
  return 0
}

diff_collect() {  # one repo's (or checkout's) change facts, set in mode_diff's locals; ROOT and the cwd are that checkout
  local f lab e mod name stacks dl d2 cfg=$ROOT
  # a linked worktree, or a repo in a workspace, takes its base from the workspace root's config
  if kit_scope "$ROOT"; then cfg=$KS_CFG; fi
  base=$(base_ref "$ROOT" "$cfg"); mb=$(kit_merge_base "$ROOT" "$cfg" || true)
  files=""; n_files=0; n_risk=0; attn=""; deps=""; removed=""; unt=""; hooks=""; pkgs=""; applied=0; msec=""
  files=$(kc_changed_paths "$ROOT" ${mb:+"$mb"}) || fail_now 'at "changed files"'
  files=$(printf '%s\n' "$files" | kc_grep_v -v '^\.agent/' | kc_grep_v -Ev "$KIT_CACHE_EXCLUDE" | sort -u) \
    || fail_now 'at "changed files"'
  # The rules see the exact name (LC_ALL=C: bash's read can drop a control byte, B-145); only what's printed is escaped.
  while IFS= LC_ALL=C read -r f; do
    [[ -z "$f" ]] && continue
    n_files=$((n_files + 1))
    if lab=$(risk_label "$f"); then attn+="- **$lab**: \`$(kc_print_path <<<"$f")\`"$'\n'; n_risk=$((n_risk + 1)); fi
    if kit_vendored "$ROOT" "$f"; then
      attn+="- **vendored code** (belongs upstream): \`$(kc_print_path <<<"$f")\`"$'\n'; n_risk=$((n_risk + 1))
    fi
  done <<<"$files" || fail_now 'at "changed files"'

  # Each applied module: its targets for the affected packages, and its dependency changes since the merge-base.
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    mod=$(av_module_path "$e") || fail_now "at \"stack module $e\""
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
    [[ "$AV_RC" == 1 ]] && continue
    av_exit_ok "$AV_RC" 0 || av_stack_fail "$name detect" "$AV_ERR" "$name detect exited $AV_RC"
    applied=$((applied + 1))
    av_targets "$mod" "$name" "$e" "$LOGDIR/stack-$name.targets"
    pkgs+=$(awk -F'\t' 'NF { printf "- `%s` — %s\n", $1, $2 }' "$LOGDIR/stack-$name.targets")$'\n'
    [[ -n "$mb" ]] || continue
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" deps-diff "$mb"
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name deps-diff" "$AV_ERR" "$name deps-diff exited $AV_RC"
    [[ "$AV_RC" != 0 ]] || deps+=$(awk -F'\t' '
      $2=="added"   {printf "- `%s`: added **%s** %s\n", $1, $3, $5}
      $2=="removed" {printf "- `%s`: removed **%s** (was %s)\n", $1, $3, $4}
      $2=="changed" {printf "- `%s`: **%s** %s → %s\n", $1, $3, $4, $5}
      $2=="new-package" {printf "- `%s`: new workspace package **%s**\n", $1, $3}' "$AV_OUT")$'\n'
    # the module's own Needs attention lines and section (design §3); exit 3: nothing
    av_attention_call "$mod" "$name" "$mb"
    while IFS= read -r f; do
      [[ -z "$f" ]] || { attn+="- **$name**: $f"$'\n'; n_risk=$((n_risk + 1)); }
    done <<<"$AV_ATT_LINES"
    [[ -z "$AV_ATT_SECT" ]] || msec+="$AV_ATT_SECT"$'\n'
  done <<<"$stacks"
  deps=${deps%$'\n'}; [[ "$deps" != *[![:space:]]* ]] && deps=""

  # A repo with no commits has no HEAD to compare with: not a failure, unlike a git error where HEAD exists
  dl=""
  if [[ -n "$mb" ]] || git -C "$ROOT" rev-parse --verify -q HEAD >/dev/null 2>&1; then
    dl=$(kc_nul_paths "$ROOT" 0 diff --name-only -z --diff-filter=D "${mb:-HEAD}" -- .) || fail_now 'at "changed files"'
    if [[ -n "$mb" ]]; then
      d2=$(kc_nul_paths "$ROOT" 0 diff --name-only -z --diff-filter=D "$mb"...HEAD -- .) || fail_now 'at "changed files"'
      dl+=$'\n'$d2
    fi
  fi
  removed=$(printf '%s\n' "$dl" | sort -u \
    | while IFS= LC_ALL=C read -r f; do [[ -n "$f" ]] && kit_protected_test "$ROOT" "$f" && printf -- "- \`%s\`\\n" "$(kc_print_path <<<"$f")"; done)
  [[ -n "$removed" ]] && n_risk=$((n_risk + 1))
  [[ -n "$deps" ]] && n_risk=$((n_risk + 1))

  if (( n_files )); then
    unt=$(diff_untested)
    [[ "$unt" == *unknown* ]] || n_risk=$((n_risk + $(diff_lines "$unt")))
  fi
  hooks=$(diff_hooks)
  n_risk=$((n_risk + $(diff_lines "$hooks")))

  level=NONE; (( n_files )) && level=LOW; (( n_risk )) && level=RISK
  return 0
}

diff_render() {  # diff_render <extra heading depth, "" or "#">: the report body from "Compared with" on
  local p=$1
  echo "Compared with \`${base:-?}\` (merge-base ${mb:0:10}). $n_files changed files."; echo
  if [[ -n "$attn$deps$removed$unt$hooks$msec${slots:-}" ]]; then
    echo "$p## Needs attention (put these first in the hand-off)"; echo
    [[ -n "$attn" ]] && printf '%s\n' "$attn"
    [[ -n "$deps" ]] && { echo "$p### Dependency changes"; echo "$deps"; echo; }
    [[ -n "$removed" ]] && { echo "$p### Test files deleted"; printf '%s\n' "$removed"; echo; }
    [[ -n "$unt" ]] && { printf '%s\n' "$unt"; echo; }
    [[ -n "$hooks" ]] && { printf '%s\n' "$hooks"; echo; }
    [[ -n "$msec" ]] && printf '%s\n' "$msec" | sed "s/^$(printf '\001')/$p### /"
    [[ -z "${slots:-}" ]] || { echo "$p### Capability slots"; diff_slot_md; echo; }
  fi
  if (( applied )); then
    echo "$p## Affected packages"; echo; printf '%s' "$pkgs"; echo
  fi
  if [[ -n "${DIFF_CMD:-}" ]]; then
    echo "$p## DIFF_CMD"; echo '```'; run_in "$ROOT" "$DIFF_CMD" 2>&1 | head -n 200; echo '```'; echo
  fi
  echo "$p## Changed files"; echo
  [[ -z "$files" ]] || kc_print_path <<<"$files" | sed 's/^/- /'
  return 0
}

diff_summary_lines() {  # the lines printed under the CHANGE REPORT line
  [[ -z "$attn" ]] || printf '%s' "$attn" | sed 's/\*\*//g; s/`//g' | head -n 15
  [[ -z "$deps" ]] || { echo "dependency changes:"; sed 's/\*\*//g; s/`//g' <<<"$deps" | head -n 10; }
  [[ -z "$removed" ]] || { echo "test files deleted:"; printf '%s\n' "${removed//\`/}"; }
  [[ -z "$hooks" ]] || printf '%s\n' "$hooks"
  [[ -z "${slots:-}" ]] || printf '%s\n' "$slots"
  return 0
}

diff_slot_md() {  # the slot lines as a markdown list: the part before " — " in bold
  local l
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    if [[ "$l" == *" — "* ]]; then printf -- '- **%s** — %s\n' "${l%% — *}" "${l#* — }"; else printf -- '- **%s**\n' "$l"; fi
  done <<<"$slots"
}

# In a workspace, per repo (diff_ws_one, through av_ws_each): a section for each repo with changes goes to $DW_BODY and
# its summary lines, prefixed with the repo's name, to $DW_SUM; DW_LEVEL, DW_FILES and DW_RISK are the totals.
diff_ws_one() {
  local br lab l
  diff_collect
  (( n_files || n_risk )) || [[ -n "$msec" ]] || return 0   # a module's section is shown even for a clean repo (R7)
  br=$(git symbolic-ref --short -q HEAD || echo detached)
  case "$level" in
    RISK) DW_LEVEL=RISK ;;
    LOW) [[ "$DW_LEVEL" == RISK ]] || DW_LEVEL=LOW ;;
  esac
  DW_FILES=$((DW_FILES + n_files)); DW_RISK=$((DW_RISK + n_risk))
  lab=$(kc_print_path <<<"$AV_REPO_LABEL")
  { printf '## %s (%s)\n\n' "$lab" "$br"; diff_render '#'; echo; } >> "$DW_BODY" || fail_now 'at "write the report"'
  # Never through sed: whoever can write to the workspace chooses the name, and sed would run it as a script (B-162).
  diff_summary_lines | while IFS= LC_ALL=C read -r l; do printf '%s: %s\n' "$lab" "$l"; done >> "$DW_SUM"
}

mode_diff() {
  local base mb files="" n_files=0 n_risk=0 attn="" deps="" removed="" unt="" hooks="" msec="" level pkgs="" applied=0 rep rel
  local slots="" all_slots n_bad
  local DW_BODY="$LOGDIR/diff-sections.md" DW_SUM="$LOGDIR/diff-summary.txt" DW_LEVEL=NONE DW_FILES=0 DW_RISK=0
  # kit_protected_test needs the rule lists
  # shellcheck source=../kit-rules.sh disable=SC1091
  . "$AV_HOME/lib/kit-rules.sh" || fail_now 'at "load the test globs"'
  ka_val rel RISK_REPORT_FILE; rel=${rel:-.agent/change-report.md}
  REPORT_REL=$rel
  rep="$ROOT/$rel"
  mkdir -p "$(dirname "$rep")" || fail_now 'at "write the report"'
  all_slots=$(av_slot_lines); n_bad=$(av_slot_invalid | grep -c . || true)
  if av_ws_active; then
    : > "$DW_BODY"; : > "$DW_SUM"
    ALL=1 av_ws_each diff_ws_one
    slots=$all_slots
    DW_RISK=$((DW_RISK + n_bad)); (( n_bad )) && DW_LEVEL=RISK
    { echo "# Change report: $DW_LEVEL"; echo
      if [[ -n "$slots" ]]; then echo "## Needs attention (put these first in the hand-off)"; echo; echo "### Capability slots"; diff_slot_md; echo; fi
      cat "$DW_BODY"; } > "$rep" || fail_now 'at "write the report"'
    printf 'CHANGE REPORT: %s  (%d files, %d needing attention)\n' "$DW_LEVEL" "$DW_FILES" "$DW_RISK"
    cat "$DW_SUM"
    [[ -z "$slots" ]] || printf '%s\n' "$slots"
    return 0
  fi
  diff_collect
  slots=$all_slots
  n_risk=$((n_risk + n_bad)); (( n_bad )) && level=RISK
  { echo "# Change report: $level"; echo; diff_render ""; } > "$rep" || fail_now 'at "write the report"'
  printf 'CHANGE REPORT: %s  (%d files, %d needing attention)\n' "$level" "$n_files" "$n_risk"
  diff_summary_lines
  return 0
}
