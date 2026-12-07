# shellcheck shell=bash
# shellcheck disable=SC2154  # MAIN, STATUS_DIR, SLIB, CTX, ... come from store.sh and lib/status
# kit-status --report: an update to paste for a manager. Only the last-report record is written.

# shellcheck source-path=SCRIPTDIR
# shellcheck source=../redact.sh
. "$CORE_HOME/lib/redact.sh"

# Goals and reasons are free text, so anything path- or identifier-shaped comes out here. Uses the same
# IDENTIFIER_PATTERNS as the kit's own risky-values scan, if it has one.
report_scrub() {
  local extra; extra=$(cfg_get "$MAIN" IDENTIFIER_PATTERNS)
  sed -E \
    -e 's#https?://[^ )|]+#[link]#g' \
    -e "$REDACT_ARN_SED" \
    -e "$REDACT_ID12_SED" \
    -e 's#(^|[^0-9.])[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}([^0-9.]|$)#\1[ip]\2#g' \
    -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]+#[id]#g' \
    -e 's#(^|[ (`"'"'"'])(\.{0,2}/|~/)[A-Za-z0-9._/*-]+#\1[path]#g' \
    -e 's#(^|[ (`"'"'"'])(apps|packages|src|lib|docs|scripts|tests?|e2e|formal|prisma|supabase|ship|\.agent|\.kit|\.claude)/[A-Za-z0-9._/*-]*#\1[path]#g' \
    -e 's#[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/[A-Za-z0-9._/*-]*#[path]#g' \
    -e 's#([a-z0-9-]+\.)+(com|net|org|io|dev|app|internal|local|cloud|co)([^a-z0-9.-]|$)#[host]\3#g' \
    -e 's#[A-Za-z0-9_.-]+\.(tsx?|jsx?|mjs|cjs|md|json|ya?ml|toml|sh|py|sql|css|html|lock|env)([^A-Za-z0-9]|$)#[file]\2#g' \
    -e 's#`##g' \
  | sed -E -e "$REDACT_ARN_SED" -e "$REDACT_ID12_SED" \
  | if [[ -n "$extra" ]]; then PAT="$extra" awk '{ gsub(ENVIRON["PAT"], "[id]"); print }'; else cat; fi
}
cmd_report() {
  local since="" explicit=0 record=1 rec="$STATUS_DIR/.last-report.json" seen='{}' views="$CTX/views.json" out="$CTX/report.txt" n repo
  while (( $# )); do
    case "$1" in
      --since) since=$(at_ts "${2:-}") || exit 2; [[ "${2:-}" == *T* ]] || since="${since:0:10}T00:00:00Z"; explicit=1; shift 2 ;;
      --no-record) record=0; shift ;;
      *) die "unknown argument: $1 (kit-status --report [--since <date>] [--no-record])" ;;
    esac
  done
  if (( ! explicit )) && [[ -f "$rec" ]]; then
    since=$(jq -r '.at // empty' "$rec" 2>/dev/null); seen=$(jq -c '.external // {}' "$rec" 2>/dev/null || echo '{}')
  fi
  if is_linked_worktree "$ROOT" && (( record )); then say_err "agent worktree: the report isn't recorded"; record=0; fi
  all_views | jq -s . > "$views" || die "couldn't read the status files"
  repo=$(if [[ -f "$MAIN/$(dec_rel repo)" ]]; then dec_json repo; else echo '[]'; fi) || die "couldn't read the repo decision log"
  jq -r -L "$SLIB" --arg since "$since" --arg today "$(today)" --argjson seen "$seen" --argjson repo "$repo" \
    'include "report"; report($since; $today; $seen; $repo)' "$views" > "$out.raw" || die "couldn't build the report (kit bug)"
  campaign_report >> "$out.raw" || die "couldn't add the campaigns to the report (kit bug)"
  report_scrub < "$out.raw" > "$out" || die "couldn't apply IDENTIFIER_PATTERNS, so no report was printed. Check that value in $(kc_config_name)."
  cat "$out"
  n=$(( $(grep -oE '\[(link|id|ip|host|path|file)\]' "$out" | wc -l) - $(grep -oE '\[(link|id|ip|host|path|file)\]' "$out.raw" | wc -l) ))
  (( n > 0 )) && say_err "note: $n path- or identifier-shaped values were removed from this report"
  if (( record )); then
    require_writable
    jq -n --arg at "$(now_ts)" --slurpfile v "$views" --argjson seen "$seen" \
      '{at: $at, external: (reduce $v[0][] as $x ($seen; .[$x.slug] = (((.[$x.slug] // []) + ($x.tasks | map(select(.external) | .id))) | unique)))}' > "$out.rec"
    cp "$out.rec" "$rec" || die "the report printed, but $rec couldn't be written; the next --since won't default to now"
  fi
  return 0
}
