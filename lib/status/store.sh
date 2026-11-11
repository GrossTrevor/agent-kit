# shellcheck shell=bash
# shellcheck disable=SC2034  # ROOT, MAIN, ... are read by the other slib modules
# kit-status internals: where things live, the clock, locking, reading and writing a status file.
# Config comes through cfg_get (a sed parse): like the hooks, this never sources repo files.

PHASES=(drafting approved planned in-progress review verified handoff pr-open merged deployed closed)
CTX=""; LOCKED=""
cleanup() { [[ -n "$LOCKED" ]] && rmdir "$LOCKED" 2>/dev/null; [[ -n "$CTX" ]] && rm -rf "$CTX"; return 0; }
trap cleanup EXIT

die() { printf 'kit-status: %s\n' "$*" >&2; exit 2; }
say_err() { printf 'kit-status: %s\n' "$*" >&2; }

status_env() {  # sets ROOT, MAIN, SPECS_DIR, STATUS_DIR; prints why and fails when the kit isn't on here
  ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || { say_err "not inside a git repo"; return 1; }
  kit_enabled "$ROOT" || { say_err "this repo isn't kit-enabled (no .kit/verify.env) — run enable-repo.sh"; return 1; }
  MAIN=$(main_root "$ROOT")
  SPECS_DIR=$(cfg_get "$MAIN" SPECS_DIR); SPECS_DIR=${SPECS_DIR:-docs/specs}; SPECS_DIR=${SPECS_DIR%/}
  STATUS_DIR="$MAIN/.agent/status"
  CTX=$(mktemp -d) || { say_err "can't create a temp directory"; return 1; }
}

now_ts() {
  if [[ -n "${KIT_STATUS_NOW:-}" ]]; then
    [[ "$KIT_STATUS_NOW" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || die "KIT_STATUS_NOW must look like 2026-11-08T12:00:00Z"
    echo "$KIT_STATUS_NOW"
  else date -u +%FT%TZ; fi
}
today() { if [[ -n "${KIT_STATUS_NOW:-}" ]]; then echo "${KIT_STATUS_NOW:0:10}"; else date +%F; fi; }
valid_date() { jq -en --arg d "$1" '$d | strptime("%Y-%m-%d") | mktime | strftime("%Y-%m-%d") == $d' >/dev/null 2>&1; }
at_ts() {  # at_ts <date or timestamp> → UTC timestamp jq can parse (fromdateiso8601 takes only ...Z)
  if [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && valid_date "$1"; then echo "$1T12:00:00Z"
  elif [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] && valid_date "${1:0:10}"; then echo "$1"
  else die "'$1' isn't a date (use YYYY-MM-DD or YYYY-MM-DDTHH:MM:SSZ)"; fi
}
check_slug() {
  [[ "$1" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || die "'$1' isn't a spec slug (lowercase letters, digits, . _ -)"
}
read_text() {  # read_text <inline text> <file>: whichever was given
  if [[ -n "$2" ]]; then [[ -f "$2" ]] || die "no such file: $2"; cat "$2"; else printf '%s' "$1"; fi
}

# Writes happen only in the main checkout: worktree agents may not reach it from their sandbox, and
# their copies of the spec files would diverge. The lead records what they report.
require_writable() {
  is_linked_worktree "$ROOT" && die "this is an agent worktree. Status and decisions are written from the main checkout: put this in your final message (or docs/proposals/<task-id>.md) and let the lead record it."
  local ex; ex=$(git -C "$MAIN" rev-parse --git-path info/exclude)
  [[ "$ex" == /* ]] || ex="$MAIN/$ex"
  mkdir -p "$STATUS_DIR" "$(dirname "$ex")"
  grep -qxF '.agent/' "$ex" 2>/dev/null || grep -qE '^/?\.agent/?$' "$MAIN/.gitignore" 2>/dev/null || echo '.agent/' >> "$ex"
  lock_acquire
}
lock_acquire() {  # mkdir is atomic and needs no flock, which macOS lacks. Parallel fan-out makes this real.
  local l="$STATUS_DIR/.lock" i
  for (( i = 0; i < 100; i++ )); do
    if mkdir "$l" 2>/dev/null; then LOCKED=$l; return 0; fi
    sleep 0.1
  done
  die "another kit-status holds $l. If none is running, the user can remove it: rmdir '$l'"
}

status_file() { echo "$STATUS_DIR/$1.json"; }
store_exists() { [[ -f "$(status_file "$1")" ]]; }
store_load() {  # store_load <slug> → the JSON; a corrupt or newer file stops here and is never overwritten
  local f; f=$(status_file "$1")
  [[ -f "$f" ]] || die "no status for '$1' — run: kit-status init $1"
  jq -e 'select(.schema == 1)' "$f" 2>/dev/null || die "$f is corrupt or from a newer kit. Nothing was changed; fix the file or restore it, then retry."
}
store_write() {  # store_write <slug> <file holding the new JSON>
  local f; f=$(status_file "$1")
  jq -e 'select(.schema == 1 and (.phase | type == "string"))' "$2" >/dev/null 2>&1 || die "refusing to write an invalid status file for '$1' (kit bug)"
  local tmp; tmp=$(mktemp "$STATUS_DIR/.tmp.XXXXXX") || die "can't write in $STATUS_DIR"
  if ! { cp "$2" "$tmp" && mv "$tmp" "$f"; }; then rm -f "$tmp"; die "can't write $f"; fi
}
# store_update <slug> <by> <jq filter> [jq args...]: runs under the caller's lock. The filter sees $now,
# $by and hist(obj), which appends to the change history every report and forecast reads from.
store_update() {
  local slug=$1 by=$2 filter=$3; shift 3
  local out="$CTX/update.json"
  store_load "$slug" | jq --arg now "$(now_ts)" --arg by "$by" "$@" \
    "def hist(\$o): .history += [\$o + {at: \$now, by: \$by}]; $filter | .updated = \$now" > "$out" \
    || die "couldn't update the status for '$slug'; nothing was changed"
  store_write "$slug" "$out"
}
spec_exists_anywhere() { [[ -d "$MAIN/$SPECS_DIR/$1" ]] || git -C "$MAIN" cat-file -e "ship/$1:$SPECS_DIR/$1" 2>/dev/null; }

# ---- Spec files: the checkout's branch may not be the one holding the spec -----------------------
has_branch() { git -C "$MAIN" rev-parse --verify -q "refs/heads/$1" >/dev/null; }
current_branch() { git -C "$MAIN" symbolic-ref --short -q HEAD || echo DETACHED; }
ship_elsewhere() {  # ship/<slug> holds work this checkout doesn't have
  local b="ship/$1"
  has_branch "$b" && [[ "$(current_branch)" != "$b" ]] && ! git -C "$MAIN" merge-base --is-ancestor "$b" HEAD 2>/dev/null
}
spec_cat() {  # spec_cat <slug> <file>: the live copy of a spec file, wherever it is
  local rel="$SPECS_DIR/$1/$2" ref base
  if ship_elsewhere "$1" && git -C "$MAIN" cat-file -e "ship/$1:$rel" 2>/dev/null; then git -C "$MAIN" show "ship/$1:$rel"; return; fi
  if [[ -f "$MAIN/$rel" ]]; then cat "$MAIN/$rel"; return; fi
  base=$(base_ref "$MAIN")
  for ref in "ship/$1" ${base:+"$base"}; do
    git -C "$MAIN" cat-file -e "$ref:$rel" 2>/dev/null && { git -C "$MAIN" show "$ref:$rel"; return; }
  done
  return 1
}
spec_has() { spec_cat "$1" "$2" >/dev/null 2>&1; }

# The verifier writes .agent/evidence/<branch>.md (ship/<slug>.md); web-ship and the README name
# ship-<slug>.md. Both are accepted, and --check notes the difference.
review_path() {
  local l; l=$(jq -r '.links.review // empty' "$(status_file "$1")" 2>/dev/null)
  [[ -n "$l" ]] && { echo "$l"; return; }
  echo ".agent/review/ship/$1.md"
}
evidence_path() {
  local l p; l=$(jq -r '.links.evidence // empty' "$(status_file "$1")" 2>/dev/null)
  [[ -n "$l" ]] && { echo "$l"; return; }
  for p in ".agent/evidence/ship/$1.md" ".agent/evidence/ship-$1.md"; do [[ -f "$MAIN/$p" ]] && { echo "$p"; return; }; done
  echo ".agent/evidence/ship/$1.md"
}
epoch_of() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null; }

# ---- The view: everything a screen, check or report needs, computed once by view.jq --------------
history_file() {  # finished tasks with real timestamps, across every spec in this repo
  local h="$CTX/history.json" f; local -a fs=()
  if [[ ! -f "$h" ]]; then
    for f in "$STATUS_DIR"/*.json; do [[ -f "$f" ]] && fs+=("$f"); done
    if (( ${#fs[@]} )); then jq -s '[.[] | .tasks[]? | select(.status == "done" and .started and .finished) | {size, started, finished}]' "${fs[@]}" > "$h" 2>/dev/null || echo '[]' > "$h"
    else echo '[]' > "$h"; fi
  fi
  echo "$h"
}
metrics_rows() { local c="$MAIN/.agent/metrics.csv"; if [[ -f "$c" ]]; then echo $(( $(wc -l < "$c") - 1 )); else echo 0; fi; }
view_json() {  # view_json <slug> → the computed view
  local slug=$1 st="$CTX/st-$1.json" rv ev rverdict="" rconf=0 everdict="" last ship=false f
  store_load "$slug" > "$st"
  rv=$(review_path "$slug"); ev=$(evidence_path "$slug")
  if [[ -f "$MAIN/$rv" ]]; then rverdict=$(head -n1 "$MAIN/$rv"); rconf=$(grep -c '^- \[confirmed\]' "$MAIN/$rv"); fi
  [[ -f "$MAIN/$ev" ]] && everdict=$(head -n1 "$MAIN/$ev")
  has_branch "ship/$slug" && ship=true
  last=0; [[ $ship == true ]] && last=$(git -C "$MAIN" log -1 --format=%ct "ship/$slug" 2>/dev/null || echo 0)
  dec_json "$slug" > "$CTX/dec-$slug.json"
  { spec_cat "$slug" tasks.md 2>/dev/null || true; } | boxes_json > "$CTX/box-$slug.json"
  local files='{}'
  for f in requirements design tasks plan; do
    spec_has "$slug" "$f.md" && files=$(jq -c --arg f "$f" '.[$f] = true' <<<"$files")
  done
  jq -n -L "$SLIB" --slurpfile s "$st" --slurpfile d "$CTX/dec-$slug.json" --slurpfile b "$CTX/box-$slug.json" \
    --slurpfile h "$(history_file)" --argjson files "$files" --arg now "$(now_ts)" --arg today "$(today)" \
    --arg rv "$rv" --arg rverdict "$rverdict" --argjson rconf "${rconf:-0}" --arg ev "$ev" --arg everdict "$everdict" \
    --argjson ship "$ship" --argjson last "${last:-0}" --argjson metrics "$(metrics_rows)" \
    'include "view"; {status: $s[0], decisions: $d[0], boxes: $b[0], history: $h[0], files: $files, now: $now, today: $today,
      review: {path: $rv, first: $rverdict, confirmed: $rconf}, evidence: {path: $ev, first: $everdict},
      git: {ship: $ship, last_commit: $last}, metrics_rows: $metrics} | view' \
    || die "couldn't compute the view for '$slug' (kit bug or a hand-edited status file)"
}
boxes_json() {  # stdin: tasks.md → [{key, checked, text}]; "T3", "3." and "**T3**" all name T3; Kiro ticks these
  jq -Rn '[inputs | capture("^\\s*[-*] \\[(?<c>[ xX])\\]\\s*(?<t>.*)$")?
    | (.t | split(" ")[0] // "" | gsub("[*`]"; "") | sub("[.:)]+$"; "")) as $w
    | {key: (if ($w | test("^[0-9][0-9.]*$")) then "T" + $w elif ($w | test("^[A-Za-z]+-?[0-9][0-9.]*$")) then $w else null end),
       checked: (.c != " "), text: (.t | gsub("[*`]"; ""))}]'
}
active_slugs() {  # every spec with a status file, in name order
  local f
  for f in "$STATUS_DIR"/*.json; do [[ -f "$f" ]] && basename "$f" .json; done
}
untracked_specs() {  # spec directories with no status file (older specs)
  local d s
  for d in "$MAIN/$SPECS_DIR"/*/; do
    [[ -d "$d" ]] || continue
    s=$(basename "$d"); store_exists "$s" || echo "$s"
  done
}
