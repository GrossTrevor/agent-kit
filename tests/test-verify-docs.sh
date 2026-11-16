#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal backticks
# core-verify T19 (requirements.md "What changes": AGENTS.md's --help range list and README.md's layout; R40, the docs
# side). Reads the committed docs and calls the core's driver by path; synthetic nothing, no git history needed.
#   - the range AGENTS.md names for `agent-verify` (parsed, never hard-coded), applied with sed -n to bin/agent-verify,
#     prints exactly what `bin/agent-verify --help` prints;
#   - README.md's "## Layout" section names bin/agent-verify, lib/verify/, lib/stacks/ and hooks/kit-format-and-lint.sh,
#     either as that literal path or as the last part on its directory's row (`bin/  ... agent-verify ...`);
#   - AGENTS.md has a "## " section whose heading names agent-verify, and it says (keywords only, any case except SKIP):
#     driver, runner, SKIP, evidence, stamp; module, protocol, ADAPTER.md; tests ... by path.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
section() { awk -v h="$2" 'f && /^## / { exit } !f && index($0, "## ") == 1 && $0 ~ h { f = 1 } f { print }' "$1"; }

# ---- AGENTS.md's --help range for agent-verify ---------------------------------------------------------------------
out=$(flat < "$CORE/AGENTS.md")
range=$(grep -oE '`agent-verify` `[0-9]+,[0-9]+`' <<<"$out" | head -n1 | grep -oE '[0-9]+,[0-9]+')
[[ -n "$range" ]] && ok || bad "AGENTS.md names a sed -n range for agent-verify (\`agent-verify\` \`<a>,<b>\`)"
run "$CORE/bin/agent-verify" --help; help=$out
code "agent-verify --help exits 0" 0
[[ -n "$help" ]] && ok || bad "agent-verify --help prints its header"
eq "sed -n '${range:-none}p' bin/agent-verify is exactly what --help prints" \
  "$(sed -n "${range:-0,0}p" "$CORE/bin/agent-verify")" "$help"

# ---- README.md's layout names each new path ------------------------------------------------------------------------
LAY=$(section "$CORE/README.md" '^## Layout')
row() { awk -v d="$1" '/^[^ ]/ { on = (index($0, d) == 1) } on { print }' <<<"$LAY"; }  # a top-level row + continuations
for p in bin/agent-verify lib/verify/ lib/stacks/ hooks/kit-format-and-lint.sh; do
  dir=${p%%/*}/ leaf=${p#*/}
  out=$LAY
  { grep -qF -- "$p" <<<"$LAY" || grep -qE -- "(^|[[:space:]])${leaf//./\\.}([[:space:]]|$)" <<<"$(row "$dir")"; } && ok \
    || bad "README.md's Layout names $p (as that path, or '$leaf' on the $dir row)"
done

# ---- AGENTS.md's agent-verify section ------------------------------------------------------------------------------
SEC=$(section "$CORE/AGENTS.md" 'agent-verify')
out=$(grep -m1 '^## ' <<<"$SEC"); [[ -n "$out" ]] && ok || { out=$(grep '^## ' "$CORE/AGENTS.md"); bad "AGENTS.md has a '## ' section naming agent-verify"; }
out=$(flat <<<"$SEC")
for w in driver runner evidence stamp module protocol ADAPTER.md 'by path' tests; do
  grep -qiF -- "$w" <<<"$out" && ok || bad "AGENTS.md's agent-verify section says '$w'"
done
grep -qF -- SKIP <<<"$out" && ok || bad "AGENTS.md's agent-verify section names SKIP"

finish
