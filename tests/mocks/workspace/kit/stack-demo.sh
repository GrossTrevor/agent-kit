#!/usr/bin/env bash
# A stack module answering every verb from files in $AV_ROOT/.demo/ (a test double; reads nothing else, writes nothing).
#   key      "plan <mode>" -> plan-<mode>, "scan <sub>" -> scan-<sub>, otherwise the verb
#            "plan-root <mode>" -> plan-root-<mode> (the workspace-root plan, called with AV_ROOT the workspace root)
#   stdout   .demo/<key>, if it exists; stderr: .demo/stderr-<key>, if it exists (both whatever the exit status)
#   exit     the first line of .demo/exit-<key>; else detect: 0 if .demo/detect exists, else 1;
#            every other verb: 0 if .demo/<key> exists, else 3
d="${AV_ROOT:-.}/.demo"
case ${1:-} in
  plan) key="plan-${2:-}" ;;
  scan) key="scan-${2:-}" ;;
  plan-root) key="plan-root-${2:-}" ;;
  *) key=${1:-} ;;
esac
[[ -f "$d/$key" ]] && cat "$d/$key"
[[ -f "$d/stderr-$key" ]] && cat "$d/stderr-$key" >&2
if [[ -f "$d/exit-$key" ]]; then
  IFS= read -r code < "$d/exit-$key" || true
  exit "${code:-0}"
fi
if [[ "$key" == detect ]]; then
  [[ -f "$d/detect" ]] && exit 0
  exit 1
fi
[[ -f "$d/$key" ]] && exit 0
exit 3
