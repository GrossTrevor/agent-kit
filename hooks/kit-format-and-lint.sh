#!/usr/bin/env bash
# PostToolUse hook (Edit|Write|MultiEdit), kit-enabled checkouts only: after an edit, ask each FORMATTERS entry's
# module to `format <file>` (cwd the root, stdin /dev/null), in order. Exit 3 (not mine) asks the next entry, 0 stops
# and allows, 1 (problems left) and any other exit block with exit 2. Nothing claims the file, FORMATTERS empty, a
# file that isn't there, a vendored path or a repo the kit isn't on: allowed.
# This runs after every edit, so it blocks only in the cases above. A tool or library that won't load allows (kit-info
# health probes the hooks). Adapter keys are read with ka_val; one fork per entry.
set -uo pipefail
input=$(cat)

command -v jq >/dev/null 2>&1 || exit 0
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || exit 0
. "$CORE_HOME/lib/adapter.sh"    || exit 0
. "$CORE_HOME/lib/common.sh"     || exit 0
. "$CORE_HOME/lib/kit-common.sh" || exit 0

file=$(jq -r '.tool_input.file_path // empty' <<<"$input" 2>/dev/null) || exit 0
[[ -n "$file" ]] || exit 0
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
[[ "$file" = /* ]] || file="$cwd/$file"
[[ -f "$file" ]] || exit 0

kit_scope "$(dirname "$file")" || exit 0
root=$KS_ROOT
rel=$(realpath -m --relative-to="$root" "$file")
if kit_vendored "$root" "$rel" "$KS_CFG"; then exit 0; fi

ka_val formatters FORMATTERS
[[ -n "$formatters" ]] || exit 0
cd "$root" || exit 0
while IFS= read -r entry; do
  [[ -n "$entry" ]] || continue
  if [[ "$entry" == */* ]]; then mod=$entry; else mod="$CORE_HOME/lib/stacks/$entry.sh"; fi
  res=$("$mod" format "$rel" 2>&1 </dev/null); rc=$?
  case $rc in
    3) continue ;;
    0) exit 0 ;;
    1) printf 'Lint errors remain in %s after auto-fix. Fix them before moving on:\n%s\n' "$rel" "$(head -n 30 <<<"$res")" >&2
       exit 2 ;;
    *) printf 'formatter %s failed (exit %s)\n' "$entry" "$rc" >&2; exit 2 ;;
  esac
done <<<"$formatters"
exit 0
