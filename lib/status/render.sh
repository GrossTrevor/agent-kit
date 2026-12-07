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
# R13: the repo log's open entries, for the screen and the session-start line. Sets REPO_OPEN (every open entry),
# REPO_MINE (those not tagged [ask:]) and REPO_SCREEN (the screen's line). Fail-safe: any trouble reads as no entries.
repo_summary() {
  local f json r; REPO_OPEN=0; REPO_MINE=0; REPO_SCREEN=""
  f="$MAIN/$(dec_rel repo)"
  [[ -f "$f" ]] || return 0
  json=$(dec_json repo) || return 0
  r=$(jq -r -L "$SLIB" 'include "view";
    map(select(.status == "open")) as $o | ($o | map(select(.ask == null))) as $m | ($o | map(select(.ask != null))) as $t
    | [($o | length), ($m | length),
       (if ($o | length) == 0 then "" else
        "repo decisions: \($o | length) open"
        + (if ($m | length) > 0 then ", waiting on you: " + ($m | map(.id) | join(", ")) else "" end)
        + ($t | map("; get \(.id) answered by \(.ask | clean)") | join("")) end)] | @tsv' <<<"$json") || return 0
  IFS=$'\t' read -r REPO_OPEN REPO_MINE REPO_SCREEN <<<"$r"
  [[ "$REPO_OPEN" =~ ^[0-9]+$ && "$REPO_MINE" =~ ^[0-9]+$ ]] || { REPO_OPEN=0; REPO_MINE=0; REPO_SCREEN=""; }
  return 0
}
cmd_screen() {
  local all=${1:-0} views untracked hidden
  views=$(all_views)
  hidden=$(jq -s 'map(select(.active | not)) | length' <<<"$views")
  untracked=$(untracked_specs | tr '\n' ' ')
  printf '%s · %s\n' "$(basename "$MAIN")" "$(current_branch)"
  repo_summary
  if [[ -z "$views" ]] || [[ "$(jq -s 'map(select(.active)) | length' <<<"$views")" == 0 ]]; then
    echo "No active specs."
    [[ -z "$REPO_SCREEN" ]] || printf '%s\n' "$REPO_SCREEN"
  else
    jq -rs -L "$SLIB" --arg rl "$REPO_SCREEN" 'include "render";
      map(select(.active)) as $a
      | "\(plural($a | length; "active spec")) · \(plural($a | map(.open_decisions | map(select(.ask == null)) | length) | add; "decision")) waiting on you",
        (if $rl != "" then $rl else empty end),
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
  local quiet=$1 views seg="" s=s
  views=$(all_views)
  repo_summary
  if (( REPO_MINE > 0 )); then
    (( REPO_MINE == 1 )) && s=""
    seg="repo: $REPO_MINE decision$s waiting on you (/decide repo)"
  fi
  if [[ -z "$views" ]] || [[ "$(jq -s 'map(select(.active)) | length' <<<"$views")" == 0 ]]; then
    if [[ -n "$seg" ]]; then echo "kit-status: no active specs · $seg"
    elif (( ! quiet )); then echo "kit-status: no active specs"; fi
    return 0
  fi
  [[ -z "$seg" ]] || seg="$seg · "
  jq -rs -L "$SLIB" --arg seg "$seg" 'include "view"; include "render";
    map(select(.active)) as $a
    | "kit-status: \(plural($a | length; "active spec")) · \(plural($a | map(.open_decisions | map(select(.ask == null)) | length) | add; "decision")) waiting on you · "
      + ($a | map(.open_decisions | map(select(.ask != null) | .ask | clean)) | add // [] | group_by(.) | map("\(length) waiting on \(.[0])") | if length > 0 then join(", ") + " · " else "" end)
      + $seg
      + (($a | map(select(.next.owner == "you"))[0] // $a[0]) | "\(.slug) next: \(.next.owner) — \(.next.action | clean)")' <<<"$views"
}
