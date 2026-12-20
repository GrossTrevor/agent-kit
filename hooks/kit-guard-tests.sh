#!/usr/bin/env bash
# PreToolUse hook (Edit|Write|MultiEdit), kit-enabled checkouts only:
#  - vendored paths (VENDORED_PATHS): ask the user before editing
#  - existing tests on the base branch (and snapshots, TLA+ configs): blocked; new tests are fine. PROTECTED_TESTS
#    replaces the built-in and the kit's globs; kit_test_globs adds to either (a crash there refuses every edit).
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

# No base branch: protect what HEAD has instead of nothing.
base=$(base_ref "$root" "$KS_CFG"); where=$base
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
    if [[ -n "$pin" ]] && . "$CORE_HOME/lib/plan-pins.sh" 2>/dev/null && pp_pinned_ok "$pin"; then exit 0; fi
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
