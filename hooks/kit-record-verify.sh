#!/usr/bin/env bash
# PostToolUse hook (Bash), kit-enabled checkouts only: records a bare verify pass in the trusted stamp
# (VERIFY_STAMP_TRUSTED), the one the Stop gate trusts. It records only when all of these hold:
#   - the command is exactly `<VERIFY_CMD> <fast|full mode>` plus --all / -v words, blanks around allowed: no wrapper,
#     operator, redirect, extra word or second line;
#   - the call finished: tool_response is an object, not interrupted, not run in the background;
#   - the last non-empty line of the output (ANSI colour stripped) matches VERIFY_PASS_REGEX and names the mode that ran
#     as a whole word, and no line says SKIPPED BY;
#   - the checkout's fingerprint equals the in-checkout stamp (VERIFY_STAMP) that verify wrote on that pass.
# It never blocks (PostToolUse can't undo a call) and always exits 0, printing nothing. Anything it can't do (no jq or
# git, a library that won't load, bad JSON, no scope) records nothing. With the key empty it exits before jq or any
# other library loads; with the key set, a command without "<VERIFY_CMD> " in its raw JSON never reaches jq (R13).
set -uo pipefail
trap 'exit 0' EXIT
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || exit 0
. "$CORE_HOME/lib/adapter.sh" 2>/dev/null || exit 0
lines=() trusted="" vc="" fast="" full="" pr="" input="" res="" rest="" cmd="" cwd="" outp="" re="" mode="" fp="" sf="" clean="" l="" last=""
ka_val trusted VERIFY_STAMP_TRUSTED
[[ -n "$trusted" ]] || exit 0
ka_val vc VERIFY_CMD
[[ -n "$vc" ]] || exit 0
input=$(cat) || exit 0
[[ "$input" == *"$vc "* ]] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
command -v git >/dev/null 2>&1 || exit 0
. "$CORE_HOME/lib/common.sh" 2>/dev/null || exit 0
. "$CORE_HOME/lib/kit-common.sh" 2>/dev/null || exit 0
kh_adapter_ok || exit 0
ka_val fast VERIFY_FAST_MODE; ka_val full VERIFY_FULL_MODE; ka_val pr VERIFY_PASS_REGEX
[[ -n "$fast" && -n "$full" && -n "$pr" ]] || exit 0

# One jq call: command, cwd and stdout, joined by \x1f. Fails (no output) unless tool_response is an object that wasn't
# interrupted, the call wasn't a background one, and the three are strings; a command or cwd holding \x1f is refused,
# so a split can't be forged. stdout comes last and may hold anything.
res=$(jq -ej '
  select((.tool_response | type) == "object" and (.tool_response.interrupted != true)
         and (.tool_input.run_in_background != true) and ((.tool_input.command | type) == "string")
         and ((.cwd | type) == "string") and ((.tool_response.stdout | type) == "string")
         and ((.tool_input.command | contains("\u001f")) | not) and ((.cwd | contains("\u001f")) | not))
  | .tool_input.command + "\u001f" + .cwd + "\u001f" + .tool_response.stdout' <<<"$input" 2>/dev/null) || exit 0
cmd=${res%%$'\x1f'*}; rest=${res#*$'\x1f'}
cwd=${rest%%$'\x1f'*}; outp=${rest#*$'\x1f'}

# R3: one anchored ERE from VERIFY_CMD (each word's characters escaped), the two mode names and the two flags.
kh__esc() {  # kh__esc <text>: REPLY is <text> with ERE metacharacters escaped
  local s=$1 o="" c i
  for (( i = 0; i < ${#s}; i++ )); do
    c=${s:i:1}
    if [[ '][\.*^$+?(){}|' == *"$c"* ]]; then o+="\\$c"; else o+=$c; fi
  done
  REPLY=$o
}
kh__esc "$vc"; re=${REPLY// /[[:blank:]]+}
kh__esc "$fast"; re+="[[:blank:]]+($REPLY|"
kh__esc "$full"; re="^[[:blank:]]*$re$REPLY)([[:blank:]]+(--all|-v))*[[:blank:]]*\$"
[[ "$cmd" =~ $re ]] || exit 0
mode=${BASH_REMATCH[1]}

kit_scope "$cwd" || exit 0
# R4: the last non-empty line of the output, colour stripped, passes and names the mode as a whole word.
clean=$(printf '%s\n' "$outp" | sed 's/\x1b\[[0-9;]*[A-Za-z]//g') || exit 0
[[ "$clean" == *"SKIPPED BY"* ]] && exit 0
last="" prev="" pl="" nfp=0
while IFS= read -r l; do
  [[ "$l" == "fingerprint: "* ]] && nfp=$((nfp + 1))
  if [[ "$l" =~ [^[:space:]] ]]; then prev=$pl; last=$l; fi
  pl=$l
done <<<"$clean"
[[ -n "$last" && "$last" =~ $pr ]] || exit 0
kh__esc "$mode"
[[ "$last" =~ (^|[^[:alnum:]_-])$REPLY([^[:alnum:]_-]|$) ]] || exit 0
(( nfp == 1 )) && [[ "$prev" =~ ^fingerprint:\ ([0-9a-f]{64})$ ]] || exit 0
pfp=${BASH_REMATCH[1]}

# R5: the tree is the one verify just stamped in the checkout.
fp=$(kit_scope_fingerprint "$cwd")
[[ "$fp" =~ $KIT_HEX64 && "$fp" == "$pfp" ]] || exit 0
sf=$(kit_stamp_file "$cwd") || exit 0
{ mapfile -t lines < "$sf"; } 2>/dev/null || exit 0
(( ${#lines[@]} == 1 )) && [[ "${lines[0]}" == "$fp" ]] || exit 0
kit_trusted_stamp_write "$cwd" "$fp"
exit 0
