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

# risk_label <path>: the label of the first matching risk rule (the defaults and their exceptions, then RISK_PATHS
# entries, which are EREs, optionally "label=ERE" with _ and - in the label shown as spaces); 1 when none
risk_label() {
  local f=$1 r re lab; local -a extra
  for r in "${AV_RISK_DEFAULT[@]}"; do
    lab=${r%%|*}; re=${r#*|}
    [[ "$f" =~ $re ]] || continue
    [[ -n "${AV_RISK_NOT[$lab]:-}" && "$f" =~ ${AV_RISK_NOT[$lab]} ]] && continue
    echo "$lab"; return 0
  done
  read -r -a extra <<<"${RISK_PATHS:-}"
  for r in "${extra[@]}"; do
    if [[ "$r" =~ ^([A-Za-z][A-Za-z0-9_-]*)=(.+)$ ]]; then lab=${BASH_REMATCH[1]//[_-]/ }; re=${BASH_REMATCH[2]}
    else lab="project risk path"; re=$r; fi
    grep -Eq -- "$re" <<<"$f" && { echo "$lab"; return 0; }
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
  local f="$ROOT/.agent/verify/untested.txt" fp="" want="" line first=1
  [[ -f "$f" ]] && IFS= read -r want < "$f"
  kit_scope "$ROOT" && fp=$(kit_scope_fingerprint "$ROOT")
  if [[ "$fp" =~ $KIT_HEX64 && "$fp" == "$want" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      if (( first )); then first=0; continue; fi
      [[ -z "$line" ]] || printf -- '- untested: %s\n' "$line"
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

mode_diff() {
  local base mb files="" n_files=0 n_risk=0 f lab attn="" deps="" removed="" unt="" hooks="" level
  local e mod name stacks applied=0 pkgs="" rep rel
  # kit_protected_test needs the rule lists
  # shellcheck source=../kit-rules.sh disable=SC1091
  . "$AV_HOME/lib/kit-rules.sh" || fail_now 'at "load the test globs"'
  ka_val rel RISK_REPORT_FILE; rel=${rel:-.agent/change-report.md}
  REPORT_REL=$rel
  rep="$ROOT/$rel"
  base=$(base_ref "$ROOT"); mb=$(kit_merge_base "$ROOT" || true)
  files=$( { git status --porcelain --untracked-files=all | awk '{print $NF}'
             [[ -n "$mb" ]] && git diff --name-only "$mb"...HEAD; } \
           | grep -v '^\.agent/' | { grep -Ev "$KIT_CACHE_EXCLUDE" || true; } | sort -u)
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    n_files=$((n_files + 1))
    if lab=$(risk_label "$f"); then attn+="- **$lab**: \`$f\`"$'\n'; n_risk=$((n_risk + 1)); fi
    if kit_vendored "$ROOT" "$f"; then
      attn+="- **vendored code** (belongs upstream): \`$f\`"$'\n'; n_risk=$((n_risk + 1))
    fi
  done <<<"$files"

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
    [[ "$AV_RC" == 0 ]] || continue
    deps+=$(awk -F'\t' '
      $2=="added"   {printf "- `%s`: added **%s** %s\n", $1, $3, $5}
      $2=="removed" {printf "- `%s`: removed **%s** (was %s)\n", $1, $3, $4}
      $2=="changed" {printf "- `%s`: **%s** %s → %s\n", $1, $3, $4, $5}
      $2=="new-package" {printf "- `%s`: new workspace package **%s**\n", $1, $3}' "$AV_OUT")$'\n'
  done <<<"$stacks"
  deps=${deps%$'\n'}; [[ "$deps" != *[![:space:]]* ]] && deps=""

  removed=$( { git diff --name-only --diff-filter=D "${mb:-HEAD}" -- .
               [[ -n "$mb" ]] && git diff --name-only --diff-filter=D "$mb"...HEAD -- .; } | sort -u \
    | while IFS= read -r f; do [[ -n "$f" ]] && kit_protected_test "$ROOT" "$f" && echo "- \`$f\`"; done)
  [[ -n "$removed" ]] && n_risk=$((n_risk + 1))
  [[ -n "$deps" ]] && n_risk=$((n_risk + 1))

  if (( n_files )); then
    unt=$(diff_untested)
    [[ "$unt" == *unknown* ]] || n_risk=$((n_risk + $(diff_lines "$unt")))
  fi
  hooks=$(diff_hooks)
  n_risk=$((n_risk + $(diff_lines "$hooks")))

  level=NONE; (( n_files )) && level=LOW; (( n_risk )) && level=RISK
  mkdir -p "$(dirname "$rep")" || fail_now 'at "write the report"'
  {
    echo "# Change report: $level"; echo
    echo "Compared with \`${base:-?}\` (merge-base ${mb:0:10}). $n_files changed files."; echo
    if [[ -n "$attn$deps$removed$unt$hooks" ]]; then
      echo "## Needs attention (put these first in the hand-off)"; echo
      [[ -n "$attn" ]] && printf '%s\n' "$attn"
      [[ -n "$deps" ]] && { echo "### Dependency changes"; echo "$deps"; echo; }
      [[ -n "$removed" ]] && { echo "### Test files deleted"; echo "$removed"; echo; }
      [[ -n "$unt" ]] && { printf '%s\n' "$unt"; echo; }
      [[ -n "$hooks" ]] && { printf '%s\n' "$hooks"; echo; }
    fi
    if (( applied )); then
      echo "## Affected packages"; echo; printf '%s' "$pkgs"; echo
    fi
    if [[ -n "${DIFF_CMD:-}" ]]; then
      echo "## DIFF_CMD"; echo '```'; run_in "$ROOT" "$DIFF_CMD" 2>&1 | head -n 200; echo '```'; echo
    fi
    echo "## Changed files"; echo
    [[ -z "$files" ]] || printf -- '- %s\n' "${files//$'\n'/$'\n'- }"
  } > "$rep" || fail_now 'at "write the report"'
  printf 'CHANGE REPORT: %s  (%d files, %d needing attention)\n' "$level" "$n_files" "$n_risk"
  [[ -z "$attn" ]] || printf '%s' "$attn" | sed 's/\*\*//g; s/`//g' | head -n 15
  [[ -z "$deps" ]] || { echo "dependency changes:"; sed 's/\*\*//g; s/`//g' <<<"$deps" | head -n 10; }
  [[ -z "$removed" ]] || { echo "test files deleted:"; printf '%s\n' "${removed//\`/}"; }
  [[ -z "$hooks" ]] || printf '%s\n' "$hooks"
  return 0
}
