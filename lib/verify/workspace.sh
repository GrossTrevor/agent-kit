# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, ALL, ENABLED, KS_KIND are set by the driver; AV_REPO_LABEL is read by step below
# agent-verify in a multi-repo workspace (core-verify T20, R37 for fast and full; core-workflow D-8: A). Sourced; defines
# functions only. Needs run.sh (step, fail_now), graph.sh (AV_APPLIED, AV_COVER), evidence.sh (UNTESTED_ITEMS), common.sh
# (kc_multi, kc_repos, kc_repo_name) and kit-common.sh (kit_changed_source, kit_base_missing_msg).
# The root is the workspace root. Its config is already in the environment (av_load_config), so a repo's base and every
# other key come from it. Logs, .agent/last-tests and the stamp stay at the root; the stamp is kit_fingerprint <root>.
#   av_ws_active          0 when the root is a workspace root (a linked worktree of one repo is verified alone)
#   av_ws_base_warnings   the base-missing warning per repo, against the workspace root's config
#   av_ws_each <cmd...>   runs <cmd> once per repo with changed source (every repo with --all): ROOT and the cwd are
#                         the repo, step labels start with its name. In a repo, or a linked worktree, just <cmd>.
#                         AV_WS_ROOT is the workspace root while <cmd> runs; ALL=1 av_ws_each visits every repo.
#   mode_e2e              (core-verify T21) in a workspace: runs e2e.sh's mode in the repo that holds the cwd, and fails
#                         at the workspace root. diff, audit and paths write their per-repo sections (diff.sh,
#                         audit.sh, paths.sh) through av_ws_each.

AV_REPO_LABEL=""
AV_WS_ROOT=""

# step, with the repo's name in front of the label while a repo is being checked
if ! declare -F av_step_plain >/dev/null; then
  eval "av_step_plain() $(declare -f step | tail -n +2)"
  step() {
    local kind=$1 label=$2; shift 2
    [[ -z "$AV_REPO_LABEL" ]] || label="$AV_REPO_LABEL: $label"
    av_step_plain "$kind" "$label" "$@"
  }
fi

av_ws_active() { (( ${ENABLED:-0} )) && kc_multi && [[ "${KS_KIND:-}" == workspace ]]; }

av_ws_base_warnings() {
  local r m
  while IFS= read -r r; do
    m=$(kit_base_missing_msg "$r" "$ROOT")
    [[ -z "$m" ]] || warn "$(kc_repo_name "$r" "$ROOT"): $m"
  done < <(kc_repos "$ROOT")
}

av_ws_exclude() {  # av_ws_exclude <repo>: what the driver does for a checkout: .agent/ stays out of the repo's status
  local f
  f=$(cd "$1" && git rev-parse --git-path info/exclude 2>/dev/null) || return 0
  [[ "$f" == /* ]] || f="$1/$f"
  grep -qxF '.agent/' "$f" 2>/dev/null || { mkdir -p "${f%/*}" && echo '.agent/' >> "$f"; } 2>/dev/null || true
}

av_ws_each() {
  local ws=$ROOT r changed n i
  if ! av_ws_active; then "$@"; return; fi
  while IFS= read -r r; do
    if (( ! ALL )); then
      changed=$(kit_changed_source "$r" "$ws") || fail_now 'at "changed files"'
      [[ -n "$changed" ]] || continue
    fi
    n=${#UNTESTED_ITEMS[@]}
    ROOT=$r; AV_WS_ROOT=$ws; AV_REPO_LABEL=$(kc_repo_name "$r" "$ws")
    AV_APPLIED=0; AV_COVER=()
    av_ws_exclude "$r"
    cd "$r" || fail_now "at \"$AV_REPO_LABEL\""
    "$@"
    cd "$ws" || exit 2
    for ((i = n; i < ${#UNTESTED_ITEMS[@]}; i++)); do   # items name a path or package inside the repo
      UNTESTED_ITEMS[i]="${UNTESTED_ITEMS[i]%% *} $AV_REPO_LABEL/${UNTESTED_ITEMS[i]#* }"
    done
    ROOT=$ws; AV_REPO_LABEL=""
  done < <(kc_repos "$ws")
}

# e2e: the repo that holds the cwd (the driver's cd to the root leaves it in OLDPWD); at the workspace root, none
if declare -F mode_e2e >/dev/null && ! declare -F av_e2e_plain >/dev/null; then
  eval "av_e2e_plain() $(declare -f mode_e2e | tail -n +2)"
  av_ws_cwd_repo() {  # av_ws_cwd_repo <dir>: the deepest repo containing <dir>, or nothing
    local d r best=""
    d=$(cd "$1" 2>/dev/null && pwd -P) || return 1
    while IFS= read -r r; do
      r=$(cd "$r" && pwd -P) || continue
      [[ "$d" == "$r" || "$d" == "$r"/* ]] || continue
      (( ${#r} > ${#best} )) && best=$r
    done < <(kc_repos "$ROOT")
    [[ -n "$best" ]] && echo "$best"
  }
  av_ws_e2e() {
    local ws=$ROOT r
    if ! av_ws_active; then av_e2e_plain; return; fi
    r=$(av_ws_cwd_repo "${OLDPWD:-$ws}") || r=""
    [[ -n "$r" ]] || fail_now "run e2e from inside one repo ($ws is the workspace root; e2e runs in the repo that holds the cwd)"
    ROOT=$r; AV_WS_ROOT=$ws; AV_REPO_LABEL=$(kc_repo_name "$r" "$ws")
    av_ws_exclude "$r"
    cd "$r" || fail_now "at \"$AV_REPO_LABEL\""
    av_e2e_plain
    cd "$ws" || exit 2
    ROOT=$ws; AV_REPO_LABEL=""
  }
  eval 'mode_e2e() { av_ws_e2e; }'   # e2e.sh stays the one file that spells out mode_e2e (R36's seam)
fi
