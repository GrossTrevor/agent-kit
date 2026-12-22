#!/usr/bin/env bash
# Stop / SubagentStop hook: in a kit-enabled checkout, an agent can't finish while source changed since the last
# passing verify run in this checkout (the stamp, VERIFY_STAMP). Exit 2 = block (stderr goes to Claude).
# A lead's Stop passes while a background subagent, workflow, teammate or verify run is in flight: the turn ends to
# wait, not to finish, and the stop after the last one is gated. SubagentStop is always gated, because its
# background_tasks is the parent session's list. With VERIFY_STAMP empty the gate is off.
# Passes without the preamble: stop_hook_active (it bounds the loop) and the human escape hatch for one session,
# AGENT_SKIP_VERIFY_GATE=1. Everything else fails closed (exit 2, ending in kit-info health). Prints nothing on stdout.
set -uo pipefail
kh_refuse() { printf 'Kit guard %s can'"'"'t run: %s. Nothing passes until it is fixed: kit-info health\n' "${0##*/}" "$1" >&2; exit 2; }
rc=0
trap 'rc=$?; (( rc == 0 || rc == 2 )) || { printf "Kit guard %s failed (exit %s). Nothing passes until it is fixed: kit-info health\n" "${0##*/}" "$rc" >&2; exit 2; }' EXIT
input=$(cat)

# R6: stop_hook_active is read before jq is needed. Without jq, a bash test: quoted text inside a message can't match,
# because JSON escapes its quotes as \".
if command -v jq >/dev/null 2>&1; then
  [[ "$(jq -r '.stop_hook_active // false' <<<"$input" 2>/dev/null)" == "true" ]] && exit 0
elif [[ $input =~ \"stop_hook_active\"[[:space:]]*:[[:space:]]*true ]]; then
  exit 0
fi
[[ "${AGENT_SKIP_VERIFY_GATE:-}" == "1" ]] && exit 0

command -v jq >/dev/null 2>&1 || kh_refuse "jq isn't on PATH"
command -v git >/dev/null 2>&1 || kh_refuse "git isn't on PATH"
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || kh_refuse "can't find the core"
. "$CORE_HOME/lib/adapter.sh"    || kh_refuse "lib/adapter.sh didn't load"
. "$CORE_HOME/lib/common.sh"     || kh_refuse "lib/common.sh didn't load"
. "$CORE_HOME/lib/kit-common.sh" || kh_refuse "lib/kit-common.sh didn't load"
kh_adapter_ok || kh_refuse "$KH_WHY"

cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
kit_scope "$cwd" || exit 0
kc_trust_prime "$KS_CFG" || kh_refuse "$KC_TRUST_WHY"
[[ "$KS_ROOT" == "$KS_CFG" ]] || kc_trust_prime "$KS_ROOT" || kh_refuse "$KC_TRUST_WHY"

stamp="" vcmd="" vbin="" fast="" full="" risk="" more=""  # ka_val sets them
ka_val stamp VERIFY_STAMP
[[ -n "$stamp" ]] || exit 0   # no VERIFY_STAMP: the gate is off (core-workflow D-11)

ka_val vcmd VERIFY_CMD; ka_val vbin VERIFY_BIN
[[ "$vbin" == "$vcmd" ]] && vbin=""
# Fails closed: bad JSON, a missing field or an unknown type or status means no exemption.
if jq -e --arg v "$vcmd" --arg b "$vbin" '
     .hook_event_name == "Stop" and (.background_tasks | type) == "array" and any(.background_tasks[];
       (.status == "running" or .status == "pending") and
       ((.type | IN("subagent", "workflow", "teammate")) or
        (.type == "shell" and ((.command // "") | (contains($v) or ($b != "" and contains($b)))))))
   ' <<<"$input" >/dev/null 2>&1; then
  exit 0
fi

# A workspace worktree is one repo whose config comes from the workspace root; otherwise the scope root alone.
if [[ "$KS_KIND" == ws-worktree ]]; then changed=$(kit_changed_source "$KS_ROOT" "$KS_CFG") || kh_refuse "it couldn't list the changed source in $KS_ROOT"
else changed=$(kit_changed_source "$KS_ROOT") || kh_refuse "it couldn't list the changed source in $KS_ROOT"; fi
[[ -z "$changed" ]] && exit 0
kit_stamp_ok "$KS_ROOT" && exit 0

ka_val fast VERIFY_FAST_MODE; ka_val full VERIFY_FULL_MODE; ka_val risk RISK_REPORT_CMD
if [[ -n "$risk" ]]; then more="$vcmd $full and $risk"; else more="$vcmd $full"; fi
{
  echo "Source changed since the last passing $vcmd run in $KS_ROOT, so this work isn't done yet."
  echo "Changed (first 5):"
  head -n 5 <<<"$changed" | kc_print_path | sed 's/^/  - /'
  echo "Run: $vcmd $fast   ($more before review)."
  tdir=""; ka_val tdir VERIFY_STAMP_TRUSTED
  [[ -z "$tdir" ]] || echo "A pass counts only from a bare \`$vcmd $fast\` run as a Bash tool call, with nothing around it (VERIFY_STAMP_TRUSTED)."
  # A subagent can't tell the lead owns verify here (B-116, D-1 A); message only, the decision above is unchanged. Unparsable input adds nothing.
  [[ "$(jq -r '.hook_event_name // empty' <<<"$input" 2>/dev/null)" == SubagentStop ]] && echo "If your brief says the lead runs verify in this checkout, don't run it: say so in your final message and stop."
  echo "Fix failures and paste the final summary. If verify itself is broken, say so instead of retrying."
} >&2
exit 2
