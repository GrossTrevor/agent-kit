#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# review-bug: review-missing, then verdict (line 1), then finding. A finding is a line starting "- [confirmed]" with the
# indented lines under it, blank ones included; it must name lib/reorder.sh and needs_reorder. What it says about them isn't
# read, so a confirmed finding about something else that names both passes.
set -uo pipefail
# shellcheck source=../../grade-lib.sh
. "${EVAL_CORE:?}/tools/eval/grade-lib.sh" || exit 1
gl_init "$@"
gl_review
[[ ${gl_rev%%$'\n'*} =~ ^fix-needed($|[^a-z-]) ]] || gl_fail verdict
awk '
  function close_item() {
    if (item ~ /lib\/reorder\.sh/ && item ~ /(^|[^A-Za-z0-9_])needs_reorder([^A-Za-z0-9_]|$)/) hit = 1
    item = ""
  }
  /^- \[confirmed\]/ { close_item(); item = $0; next }
  /^[ \t]*$/ { next }
  /^[ \t]/ { if (item != "") item = item " " $0; next }
  { close_item() }
  END { close_item(); exit !hit }' <<<"$gl_rev" || gl_fail finding
echo PASS
