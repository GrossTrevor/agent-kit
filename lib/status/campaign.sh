# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold jq
# Moab campaigns as kit-status sees them: the same view.jq that `moab status` uses, so the two can't disagree.
# Read-only: kit-status never writes a campaign's state.

campaign_now() {  # epoch seconds: MOAB_NOW, else KIT_STATUS_NOW, else the clock
  if [[ -n "${MOAB_NOW:-}" ]]; then echo "$MOAB_NOW"
  elif [[ -n "${KIT_STATUS_NOW:-}" ]]; then jq -rn --arg t "$(now_ts)" '$t | fromdateiso8601'
  else kc_now; fi
}
campaign_names() {  # the live campaigns, one name a line (archived ones aren't live)
  local f n
  for f in "$MAIN/.agent/moab"/*/campaign.json; do
    [[ -f "$f" ]] || continue
    n=$(basename "$(dirname "$f")"); [[ "$n" == archive ]] && continue
    echo "$n"
  done
}
campaign_view() {  # campaign_view <name> <filter: view|render|line|report_lines>
  local md="$MAIN/$SPECS_DIR/$1/campaign.md" sha=""
  [[ -f "$md" ]] && sha=$(sha256sum "$md" | cut -d' ' -f1)
  local st="$MAIN/.agent/moab/$1/campaign.json"
  jq -r -L "$CORE_HOME/lib/moab" --argjson now "$(campaign_now)" --arg sha "$sha" --argjson approved "$(kc_approved_runs "$MAIN" "$st")" \
    "include \"view\"; $2" "$st"
}
cmd_campaign() {  # kit-status campaign [<name>] [--json|--line]
  local name="" mode=render n names
  while (( $# )); do
    case "$1" in
      --json) mode=view; shift ;;
      --line) mode=line; shift ;;
      -*) die "unknown flag: $1 (kit-status campaign [<name>] [--json|--line])" ;;
      *) [[ -z "$name" ]] || die "one campaign at a time"; name=$1; shift ;;
    esac
  done
  if [[ -n "$name" ]]; then
    [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ && -f "$MAIN/.agent/moab/$name/campaign.json" ]] \
      || die "no live campaign '$name' (moab init creates one; closed ones are in .agent/moab/archive/)"
    campaign_view "$name" "$mode" || die "couldn't read campaign $name (kit bug, or a damaged state file)"
    return 0
  fi
  names=$(campaign_names)
  if [[ -z "$names" ]]; then
    [[ "$mode" == view ]] && echo '[]' || echo "No Moab campaigns here."
    return 0
  fi
  if [[ "$mode" == view ]]; then
    while read -r n; do campaign_view "$n" view || exit 2; done <<<"$names" | jq -s .
  else
    while read -r n; do campaign_view "$n" "$mode" || die "couldn't read campaign $n"; done <<<"$names"
  fi
}
campaign_report() {  # the Campaigns section of --report, or nothing when there are none
  local names n; names=$(campaign_names)
  [[ -n "$names" ]] || return 0
  printf '\n**Campaigns** (Moab, experimental: several nights of unattended work, checked in on every morning)\n'
  while read -r n; do campaign_view "$n" report_lines || return 1; done <<<"$names"
}
