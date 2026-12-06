#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-6-2 T25 review fix (finding 8): the morning report never waits on the notifier beyond a hard bound.
# - a notifier that ignores SIGTERM and sleeps 75 s is killed after the timeout plus a 2 s grace (HW_NOTIFY_SECS=2
#   keeps the test short; the default is 20), so the report exists within 10 s of the lead stopping, and the run
#   note says the heartbeat timed out;
# - a notifier that forks a child holding its output and exits at once doesn't hold the supervisor either.
# Reuses test-hawthorne-heartbeat-notes.sh's harness (its lines 27-170). Synthetic data only.
set -uo pipefail
HERE="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=lib.sh
. "$HERE/lib.sh"
# shellcheck source=/dev/null
. <(sed -n 27,170p "$HERE/test-hawthorne-heartbeat-notes.sh")
mkdir -p "$WORK/notifiers"

# bound_case <name> <notifier body> <seconds allowed for the report>
bound_case() {
  local n=$1 body=$2 limit=$3 f="$WORK/notifiers/$1" t0
  printf '#!/usr/bin/env bash\n%s\n' "$body" > "$f"; chmod 755 "$f"
  init_run "$n" beat --
  printf 'stopped\n' > "$STUB_DIR/stopword"
  run env HAWTHORNE_NOTIFY="$f" HW_NOTIFY_SECS=2 hawthorne start; code "$n: start" 0
  t0=$EPOCHSECONDS
  while (( EPOCHSECONDS - t0 < limit )); do [[ -f "$ROOT/.agent/hawthorne/report-$RUN.md" ]] && break; sleep 0.2; done
  out="after $((EPOCHSECONDS - t0)) s: $(ls "$ROOT/.agent/hawthorne/")"
  if [[ -f "$ROOT/.agent/hawthorne/report-$RUN.md" ]]; then ok; else bad "$n: the report exists within $limit s"; fi
  pkill -f "$f" 2>/dev/null
  wait_finished
}

bound_case hang 'trap "" TERM
cat >/dev/null
sleep 75' 10
out=$(cat "$ROOT/.agent/hawthorne/run-$RUN.md" 2>/dev/null)
has "hang: the run note says timed out" 'heartbeat not sent: timed out after 2 s'

bound_case fork 'cat >/dev/null
sleep 75 &
exit 0' 10
finish
