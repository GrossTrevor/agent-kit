#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the lines' literal text: nothing expands here
# core-0-9-1 R10, fix round 5 (B-280): the false refusal that round adds is refused for every guard key and named by
# ADAPTER.md and the guard's comment; its neighbours without the glob, or without an expansion after the key, still run.
# Calls the guard directly. Needs no git history; synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
ALLK=(PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS VENDORED_PATHS IDENTIFIER_PATTERNS)
unset "${ALLK[@]}" EXTRA_FAST_CMD AV_GUARD_INHERITED MODE LOGDIR ENV BASH_ENV

cat > "$WORK/guard.sh" <<'EOF'
set -uo pipefail
MODE=fast LOGDIR=$1
. "$2/lib/verify/run.sh" && . "$2/lib/verify/config.sh" || { echo "cannot source"; exit 9; }
EXTRA_FAST_CMD=$3
av_extra_fast_guard
EOF
guard() { run env -i PATH="$PATH" HOME="$HOME" bash --norc --noprofile "$WORK/guard.sh" "$WORK" "$CORE" "$1"; }  # guard <line>

FALSE_REFUSAL='export A="a b*" B=$x; echo KEY $e'
RUNS=('export A="a b" B=$x; echo KEY $e' 'export A="a b*" B=$x; echo KEY')
for k in "${ALLK[@]}"; do
  guard "${FALSE_REFUSAL//KEY/$k}"
  code "$k: the false refusal exits 2" 2
  has "$k: and names the key" "EXTRA_FAST_CMD sets $k:"
  for l in "${RUNS[@]}"; do guard "${l//KEY/$k}"; code "$k: $l runs" 0; done
done

named=${FALSE_REFUSAL//KEY/PROTECTED_TESTS}
bullet=$(awk '/^- A repo.s own `EXTRA_FAST_CMD` that sets a guard key/ {on = 1} on; on && /^- A kit mode.s script gets no guard key/ {exit}' "$CORE/ADAPTER.md")
comment=$(awk '/^av_extra_fast_guard\(\) \{/ {on = 1; print; next} on && !/^  #/ {exit} on' "$CORE/lib/verify/config.sh")
if [[ "$bullet" == *"$named"* ]]; then ok; else bad "ADAPTER.md's bullet names the false refusal"; fi
if [[ "$comment" == *"$named"* ]]; then ok; else bad "the guard's comment names the false refusal"; fi

finish
