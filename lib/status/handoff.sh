# shellcheck shell=bash
# kit-status handoff <slug>: the kit's hand-off steps (HANDOFF_TEMPLATE), filled in and numbered from 1, through the
# morning report's renderer (steps_from_template, lib/steps.sh). It only reads, so it runs in a linked worktree too, and
# nothing ever runs the template's text. In a workspace there is one group per repo that has the ship branch, each
# headed by the repo, with that repo's own base; the numbers run across the groups.

ho_clean() { LC_ALL=C sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g' | LC_ALL=C tr -d '\000-\010\013-\037\177'; }
cmd_handoff() {
  local slug=${1:-} tpl v title ship ev unit r name first=1 units
  local -a with=()
  [[ -n "$slug" && $# -eq 1 ]] || die "usage: kit-status handoff <slug>"
  check_slug "$slug"
  tpl=$(ka_get HANDOFF_TEMPLATE)
  [[ -n "$tpl" ]] || die "HANDOFF_TEMPLATE is empty: this kit has no hand-off template, so /$(ka_get SKILL_SHIP) gives its built-in steps"
  [[ -f "$tpl" ]] || die "HANDOFF_TEMPLATE names $tpl, which doesn't exist (see kit-info health)"
  [[ -r "$tpl" ]] || die "HANDOFF_TEMPLATE names $tpl, which can't be read (see kit-info health)"
  store_exists "$slug" || { say_err "no status for '$slug' — run: kit-status init $slug"; exit 1; }
  v=$(view_json "$slug") || exit 2
  title=$(jq -r '.title // ""' <<<"$v" | ho_clean)
  ev=$(jq -r '.evidence.path // ""' <<<"$v")
  if [[ -z "$ev" ]]; then ev=-
  else [[ "$ev" == /* ]] || ev="$MAIN/$ev"; [[ -f "$ev" ]] || ev=-; fi
  ship="$PREFIX$slug"; unit=$(ka_get REVIEW_UNIT)
  if ! kc_multi; then
    git -C "$MAIN" rev-parse --verify -q "refs/heads/$ship" >/dev/null \
      || { say_err "$ship doesn't exist here, so there is nothing to hand off yet"; exit 1; }
    units=$(steps_review_units "$slug" "$ship" "$(base_branch "$MAIN")" .)
    steps_reset
    steps_from_template "$tpl" "$slug" "$title" "$ship" "$(base_branch "$MAIN")" "$ev" . "$unit" "" "$units" all || die "can't read $tpl"
    steps_end
    return 0
  fi
  local repos; repos=$(kc_repos "$MAIN") || die "can't list the workspace's repos"
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    git -C "$r" rev-parse --verify -q "refs/heads/$ship" >/dev/null && with+=("$r")
  done <<<"$repos"
  (( ${#with[@]} )) || { say_err "$ship is in none of the workspace's repos, so there is nothing to hand off yet"; exit 1; }
  units=$(steps_review_units "$slug" "$ship" "$(base_branch "$MAIN")" "$(while IFS= read -r r; do [[ -z "$r" ]] || kc_repo_name "$r" "$MAIN"; done <<<"$repos")")
  steps_reset
  for r in "${with[@]}"; do
    name=$(kc_repo_name "$r" "$MAIN")
    (( first )) || steps_end
    first=0
    printf '### %s\n' "$name"
    steps_step "Go to $name"; steps_body bash <<<"cd $(printf '%q' "$r")"
    steps_from_template "$tpl" "$slug" "$title" "$ship" "$(base_branch "$r" "$MAIN")" "$ev" "$name" "$unit" "" "$units" repo || die "can't read $tpl"
  done
  steps_step "Go back to the workspace root"; steps_body bash <<<"cd $(printf '%q' "$MAIN")"
  steps_from_template "$tpl" "$slug" "$title" "$ship" "$(base_branch "$MAIN")" "$ev" . "$unit" "" "$units" spec || die "can't read $tpl"
  steps_end
}
