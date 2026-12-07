# shellcheck shell=bash
# shellcheck disable=SC2154  # MAIN, SPECS_DIR, SLIB, ... come from store.sh and lib/status
# kit-status screens: the summary, one spec's detail, and the one-liners.

render() {  # render <jq def from render.jq>  (stdin: a view)
  jq -r -L "$SLIB" "include \"render\"; $1"
}
untracked_detail() {  # untracked_detail <slug> <detail|line>: the boxes and next step of a spec with no status file
  local slug=$1 mode=$2 tasks boxes total ticked prog next
  next="agent — kit-status init $slug && kit-status sync $slug"
  if tasks=$(spec_cat "$slug" tasks.md 2>/dev/null); then
    boxes=$(boxes_json <<<"$tasks") || die "couldn't read tasks.md for '$slug'"
    total=$(jq 'length' <<<"$boxes"); ticked=$(jq 'map(select(.checked)) | length' <<<"$boxes")
    prog="$ticked/$total boxes ticked"
    if [[ $mode == line ]]; then printf '%s: no status file · %s in tasks.md · next: %s\n' "$slug" "$prog" "$next"
    else printf '%s — no status file\ntasks.md: %s\nNext: %s\n' "$slug" "$prog" "$next"; fi
  elif [[ $mode == line ]]; then printf '%s: no status file · no tasks.md · next: %s\n' "$slug" "$next"
  else printf '%s — no status file\nno tasks.md\nNext: %s\n' "$slug" "$next"; fi
}
cmd_detail() {
  local slug=$1 mode=detail; shift
  check_slug "$slug"
  while (( $# )); do
    case "$1" in
      --json) mode=json ;;
      --line) mode=line ;;
      *) die "unknown argument: $1 (see kit-status --help)" ;;
    esac
    shift
  done
  store_exists "$slug" || {
    if [[ $mode != json ]] && spec_exists_anywhere "$slug"; then untracked_detail "$slug" "$mode"; return 0; fi
    spec_exists_anywhere "$slug" && die "$slug has a spec but no status file yet. Start tracking it: kit-status init $slug && kit-status sync $slug"
    die "no spec or status called '$slug'. See kit-status."
  }
  case "$mode" in
    json) view_json "$slug" ;;
    line) view_json "$slug" | render line ;;
    *) view_json "$slug" | render detail ;;
  esac
}
all_views() {  # one JSON view per line, every spec with a status file
  local s
  for s in $(active_slugs); do view_json "$s" | jq -c .; done
}
cmd_screen() {
  local all=${1:-0} views untracked hidden
  views=$(all_views)
  hidden=$(jq -s 'map(select(.active | not)) | length' <<<"$views")
  untracked=$(untracked_specs | tr '\n' ' ')
  printf '%s · %s\n' "$(basename "$MAIN")" "$(current_branch)"
  if [[ -z "$views" ]] || [[ "$(jq -s 'map(select(.active)) | length' <<<"$views")" == 0 ]]; then
    echo "No active specs."
  else
    jq -rs -L "$SLIB" 'include "render";
      map(select(.active)) as $a
      | "\(plural($a | length; "active spec")) · \(plural($a | map(.open_decisions | map(select(.ask == null)) | length) | add; "decision")) waiting on you",
        "",
        ($a[] | block, ""),
        "Forecast basis: \($a[0].throughput.note)"' <<<"$views"
  fi
  if (( all )); then
    echo "Finished:"
    jq -rs -L "$SLIB" 'include "render"; map(select(.active | not))[] | block, ""' <<<"$views"
  elif (( hidden > 0 )); then echo "($hidden finished, hidden: closed or deployed to every stage)"; fi
  [[ -z "$untracked" ]] || echo "Specs with no status file: ${untracked% } (start tracking one: kit-status init <slug> && kit-status sync <slug>)"
  return 0
}
cmd_repo_line() {  # the session-start line
  local quiet=$1 views
  views=$(all_views)
  if [[ -z "$views" ]] || [[ "$(jq -s 'map(select(.active)) | length' <<<"$views")" == 0 ]]; then
    (( quiet )) || echo "kit-status: no active specs"
    return 0
  fi
  jq -rs -L "$SLIB" 'include "view"; include "render";
    map(select(.active)) as $a
    | "kit-status: \(plural($a | length; "active spec")) · \(plural($a | map(.open_decisions | map(select(.ask == null)) | length) | add; "decision")) waiting on you · "
      + ($a | map(.open_decisions | map(select(.ask != null) | .ask | clean)) | add // [] | group_by(.) | map("\(length) waiting on \(.[0])") | if length > 0 then join(", ") + " · " else "" end)
      + (($a | map(select(.next.owner == "you"))[0] // $a[0]) | "\(.slug) next: \(.next.owner) — \(.next.action | clean)")' <<<"$views"
}
