#!/usr/bin/env bash
# PreToolUse hook (Edit|Write|MultiEdit), kit-enabled checkouts only:
#  - vendored paths (VENDORED_PATHS): ask the user before editing
#  - existing tests on the base branch (and snapshots, TLA+ configs): blocked; new tests are fine. PROTECTED_TESTS
#    replaces the built-in and the kit's globs; kit_test_globs adds to either (a crash there refuses every edit).
#    A run unlocks a pinned file whole, unless a row bounds it (`sum lines:`): then only an edit that leaves the file
#    as the base has it, but for the sums of the named sources, passes.
#  - an agent whose agent_type is the adapter's AGENT_IMPLEMENTER also can't touch tests committed at HEAD.
# Human override for one task: touch .agent/allow-test-edits  (delete it afterwards). A run (HAWTHORNE_APPROVED set)
# ignores it and unlocks only the files pinned.json beside its approved copy names.
# Fails closed: exit 2, ending in kit-info health, when jq or git is missing, the adapter or a library won't load, the
# payload isn't JSON, or anything inside the hook errors. Exit 2 also blocks an edit of a protected test.
set -uo pipefail
kh_refuse() { printf 'Kit guard %s can'"'"'t run: %s. Nothing passes until it is fixed: kit-info health\n' "${0##*/}" "$1" >&2; exit 2; }
rc=0
trap 'rc=$?; (( rc == 0 || rc == 2 )) || { printf "Kit guard %s failed (exit %s). Nothing passes until it is fixed: kit-info health\n" "${0##*/}" "$rc" >&2; exit 2; }' EXIT
input=$(cat)

command -v jq >/dev/null 2>&1 || kh_refuse "jq isn't on PATH"
command -v git >/dev/null 2>&1 || kh_refuse "git isn't on PATH"
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || kh_refuse "can't find the core"
. "$CORE_HOME/lib/adapter.sh"    || kh_refuse "lib/adapter.sh didn't load"
. "$CORE_HOME/lib/common.sh"     || kh_refuse "lib/common.sh didn't load"
. "$CORE_HOME/lib/kit-common.sh" || kh_refuse "lib/kit-common.sh didn't load"
. "$CORE_HOME/lib/kit-rules.sh"  || kh_refuse "lib/kit-rules.sh didn't load"
kh_adapter_ok || kh_refuse "$KH_WHY"

file=$(jq -r '.tool_input.file_path // empty' <<<"$input" 2>/dev/null) || kh_refuse "the hook payload isn't JSON"
[[ -n "$file" ]] || exit 0
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
[[ "$file" = /* ]] || file="$cwd/$file"
tdir=""; ka_val tdir VERIFY_STAMP_TRUSTED
if [[ -n "$tdir" ]]; then
  if [[ "$tdir" == \~ || "$tdir" == \~/* ]]; then tdir="$HOME${tdir#\~}"; fi
  treal=$(realpath -m -- "$tdir") || kh_refuse "can't resolve VERIFY_STAMP_TRUSTED"
  freal=$(realpath -m -- "$file") || kh_refuse "can't resolve $file"
  if [[ "$freal" == "$treal" || "$freal" == "$treal"/* ]]; then
    echo "Blocked: $file is under VERIFY_STAMP_TRUSTED ($treal). Only the record hook writes the trusted stamps." >&2
    exit 2
  fi
fi

root=$(hook_root "$file" "$cwd"); [[ -n "$root" ]] || exit 0
# The nearest directory that exists: a new file may sit in a directory that isn't there yet.
sdir=$(dirname "$file"); while [[ ! -d "$sdir" && "$sdir" != / ]]; do sdir=$(dirname "$sdir"); done
kit_scope "$sdir" || exit 0
# Which copy of each config file to read (kit_config_file), asked once here so every later read finds it cached.
kc_trust_prime "$KS_CFG" || kh_refuse "$KC_TRUST_WHY"
[[ "$KS_ROOT" == "$KS_CFG" ]] || kc_trust_prime "$KS_ROOT" || kh_refuse "$KC_TRUST_WHY"
rel=$(realpath -m --relative-to="$root" "$file")
# A crashing kit_test_globs protects every file under the root, new ones included (R19). Asked before the vendored ask
# and the allow-test-edits override, so neither can pass an edit the root's answer refuses. Undefined: nothing is called.
kit_test_globs_for "$root" || kh_refuse "${KC_TGLOBS_BAD[$root]}"

kit_vendored "$root" "$rel" "$KS_CFG"; vrc=$?
(( vrc != 2 )) || kh_refuse "VENDORED_PATHS can't be read: kit_config_file refused the config"
if (( vrc == 0 )); then
  jq -n --arg r "$rel is vendored third-party code (VENDORED_PATHS). Changes belong upstream. Approve only if the user wants a local patch." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask", permissionDecisionReason: $r}}'
  exit 0
fi
kit_test_edits_allowed "$root" && exit 0
[[ "$KS_ROOT" != "$root" ]] && kit_test_edits_allowed "$KS_ROOT" && exit 0
[[ "$KS_CFG" != "$root" ]] && kit_test_edits_allowed "$KS_CFG" && exit 0
kit_protected_test "$root" "$rel" "$KS_CFG" || exit 0

# kt_no <why>: a bounded file's refusal.
kt_no() {
  local kt_src=${bound//$'\n'/, }
  printf 'Blocked: %s is pinned for this run to its sum lines only: a "<64 hex>  <name>" line on the base branch may get a new sum when its name is, or ends in /, one of: %s. Every other line stays as the base has it, none added or removed.\n%s.\n' \
    "$rel" "${kt_src:0:400}" "$1" >&2
  exit 2
}
# kt_line <n> <text>: refuse, naming the line. The text is from a file, so only printable ASCII reaches the terminal.
kt_line() { local LC_ALL=C kt_text=${2:0:160}; kt_no "Not allowed: line $1: ${kt_text//[^[:print:]]/?}"; }

# kt_bounded: returns only when the file this edit would leave differs from the run's base in the sums of $bound's
# sources alone. Whatever can't be worked out refuses.
kt_bounded() {
  # C: sizes are bytes, and [0-9a-f] can't take in capitals.
  local LC_ALL=C kt_max=1048576 kt_re='^[0-9a-f]{64}  (.+)$'
  local kt_tool kt_size kt_bsize kt_old kt_new kt_disk=/dev/null kt_i kt_s kt_name kt_hit kt_risk
  local -a kt_a=() kt_b=() kt_srcs=()
  # bash takes it from BASHOPTS in the environment, and every comparison below would then ignore letter case.
  shopt -u nocasematch
  [[ -n "$run_base" ]] || kt_no "The base branch isn't there to compare with"
  kt_bsize=$(git -C "$root" cat-file -s "$run_base:$rel" 2>/dev/null) && [[ "$kt_bsize" =~ ^[0-9]+$ ]] \
    || kt_no "The base branch's copy can't be read"
  (( kt_bsize <= kt_max )) || kt_no "The base branch's copy is over 1 MiB"
  { kt_old=$(git -C "$root" show "$run_base:$rel" && printf x); } 2>/dev/null || kt_no "The base branch's copy can't be read"
  kt_old=${kt_old%x}
  # bash drops NUL bytes, which would compare a different text.
  (( ${#kt_old} == kt_bsize )) || kt_no "The base branch's copy can't be read whole"
  kt_tool=$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null) || kt_no "The tool input can't be read"
  kt_size=0
  if [[ "$kt_tool" != Write ]]; then
    [[ -f "$file" && -r "$file" ]] && kt_size=$(stat -Lc %s -- "$file" 2>/dev/null) && [[ "$kt_size" =~ ^[0-9]+$ ]] \
      || kt_no "The file on disk can't be read"
    (( kt_size <= kt_max )) || kt_no "The file on disk is over 1 MiB"
    kt_disk=$file
  fi
  # The text the edit would leave, between a flag and an "x" that keeps its trailing newlines. Sizes are checked before a
  # replacement is built, and edits are counted, so the hook can't be run out of memory or time. The flag: Claude Code
  # can take the following newline too when new_string is empty, so what such a deletion leaves isn't certain.
  # work and hits bound the time: each edit reads the whole text again, and every match costs a piece.
  kt_new=$(jq -j --argjson max "$kt_max" --argjson size "$kt_size" --rawfile disk "$kt_disk" '
    def str: if type == "string" and utf8bytelength <= $max and (split("\u0000") | length) <= 1 then . else error("str") end;
    # jq'"'"'s join copies what it has built for each piece, so many pieces are joined in groups.
    def glue($s): if length > 256 then [range(0; length; 256) as $i | .[$i:$i + 256] | join($s)] | glue($s) else join($s) end;
    def one($e): ($e.old_string | str) as $o | ($e.new_string | str) as $n | ($e.replace_all // false) as $all
      | .t as $t | if $o == "" or ($all | type) != "boolean" then error("edit") else . end
      | ($t | utf8bytelength) as $len | (.work + $len) as $work | (.hits + $len / ($o | utf8bytelength)) as $hits
      | if $work > 16777216 or $hits > 262144 then error("work") else $t | split($o) end
      | if length < 2 then error("not found")
        elif $all and $len + (length - 1) * (($n | utf8bytelength) - ($o | utf8bytelength)) > $max then error("size")
        else . end
      | {t: ((if $all then glue($n) else .[0] + $n + (.[1:] | glue($o)) end) | str),
         risk: ($n == "" and ($o | endswith("\n") | not) and ($t | split($o + "\n") | length) > 1),
         work: $work, hits: $hits};
    try (.tool_name as $tool | .tool_input as $in
      | if $tool == "Write" then {t: ($in.content | str), risk: false}
        elif ($disk | utf8bytelength) != $size then error("disk")
        elif $tool == "Edit" then {t: ($disk | str)} | one($in)
        elif $tool == "MultiEdit" and ($in.edits | type == "array" and length > 0 and length <= 100) then
          reduce $in.edits[] as $e ({t: ($disk | str), risk: false}; .risk as $r | one($e) | .risk = (.risk or $r))
        else error("tool") end
      | (if .risk then "1" else "0" end) + .t + "x")
    catch if . == "work" then "W" else error end' <<<"$input" 2>/dev/null) && [[ "$kt_new" == W || "$kt_new" == [01]*x ]] \
    || kt_no "What this edit would leave can't be worked out: check that old_string is in the file as written; at most 100 edits and 1 MiB"
  [[ "$kt_new" != W ]] || kt_no "This edit is too much work to check: use fewer edits, a longer old_string, or Write"
  kt_risk=${kt_new:0:1} kt_new=${kt_new:1:${#kt_new}-2}

  # Each read is checked: a here-string fails when bash can't make its temp file.
  mapfile -t kt_srcs <<<"$bound" || kt_no "It can't be compared with the base branch's copy"
  mapfile -t kt_a <<<"$kt_old" || kt_no "It can't be compared with the base branch's copy"
  mapfile -t kt_b <<<"$kt_new" || kt_no "It can't be compared with the base branch's copy"
  (( ${#kt_srcs[@]} > 0 && ${#kt_a[@]} > 0 && ${#kt_b[@]} > 0 )) || kt_no "It can't be compared with the base branch's copy"
  for (( kt_i = 0; kt_i < ${#kt_a[@]}; kt_i++ )); do
    [[ "${kt_a[kt_i]}" != "${kt_b[kt_i]-}" ]] || continue
    kt_hit=0
    # The same name after both sums; the sources are compared as text, never as patterns.
    if [[ "${kt_b[kt_i]-}" =~ $kt_re && "${kt_a[kt_i]:64}" == "${kt_b[kt_i]:64}" && "${kt_a[kt_i]}" =~ $kt_re ]]; then
      kt_name=${BASH_REMATCH[1]}
      for kt_s in "${kt_srcs[@]}"; do
        if [[ "$kt_name" == "$kt_s" || "$kt_name" == */"$kt_s" ]]; then kt_hit=1; fi
      done
    fi
    (( kt_hit )) || kt_line "$(( kt_i + 1 ))" "${kt_b[kt_i]:-(blank or removed)}"
  done
  # The here-string's own newline makes a final newline one more element, so this covers adding or removing it too.
  (( ${#kt_b[@]} == ${#kt_a[@]} )) || kt_no "Not allowed: a line added or removed at the end, or the final newline changed"
  # Every allowed text is as long as the base's, so a file of that length may well be an allowed one, where only the
  # deletion's own newline would stand between what was judged and what is written.
  [[ "$kt_risk" == 0 ]] || (( kt_size != kt_bsize )) \
    || kt_no "An empty new_string can take the newline after old_string with it: give a new_string, or use Write"
}

# No base branch: protect what HEAD has instead of nothing.
base=$(base_ref "$root" "$KS_CFG"); where=$base
# A bounded file is compared with the base branch alone: neither fallback to HEAD below may stand in for it.
run_base=$base
if [[ -z "$base" ]]; then
  base=HEAD; where="HEAD (base branch '$(base_branch "$root" "$KS_CFG")' not found — set BASE_BRANCH in $(kc_config_name))"
fi
# An implementer must not touch the tests its test-writer committed either: those are new on the branch (so not on the
# base) but already committed at HEAD of its worktree.
impl=""; ka_val impl AGENT_IMPLEMENTER
agent_type=$(jq -r '.agent_type // empty' <<<"$input" 2>/dev/null)
if [[ -n "$impl" && "$agent_type" == "$impl" ]] && git -C "$root" cat-file -e "HEAD:$rel" 2>/dev/null; then
  base=HEAD; where="HEAD (committed by the test-writer)"
fi
if git -C "$root" cat-file -e "$base:$rel" 2>/dev/null; then
  hint=" The user can allow it with: touch .agent/allow-test-edits" unpinned=""
  if [[ -n "${HAWTHORNE_APPROVED:-}" ]]; then
    pin=$rel
    if kc_multi; then
      # A workspace reached through a symlink has a logical path here and git a physical one: no name then, so no pin.
      # A marker file an agent writes between the workspace root and a repo shortens the name to another repo's, so an
      # enabled root above the one found means no name either.
      pin=$(main_root "$root")
      if [[ "$pin" == "$KS_CFG"/* ]] && ! kc_find_root "${KS_CFG%/*}/" >/dev/null; then pin="${pin#"$KS_CFG"/}/$rel"; else pin=""; fi
    fi
    # shellcheck source=/dev/null
    if [[ -n "$pin" ]] && . "$CORE_HOME/lib/plan-pins.sh" 2>/dev/null && pp_pinned_ok "$pin"; then
      bound=$(pp_pinned_bound "$pin" 2>/dev/null) || kt_no "This run's pinned.json can't be read, or a sum lines: row in it names no usable source"
      [[ -z "$bound" ]] || kt_bounded
      exit 0
    fi
    hint="" unpinned="It isn't pinned for this run: plan.md's ## Pinned locked edits names the files a run may change."
  fi
  {
    echo "Blocked: $rel is an existing test on $where. Tests encode the spec; change the code, not the test."
    echo "If the test is wrong, stop and explain why (cite the requirement).$hint"
    [[ -z "$unpinned" ]] || echo "$unpinned"
  } >&2
  exit 2
fi
exit 0
