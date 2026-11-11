#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# Nothing personal or employer-specific in the core: no person's name, no company, no internal tool. Every kit
# vendors this, so a name here ends up on every box. The words are ROT13 so this file doesn't trip its own check.
# A released core reads its MANIFEST; the core's own checkout, its tracked files.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
rot13() { tr 'A-Za-z' 'N-ZA-Mn-za-m' <<<"$1"; }
# The user's name, and the employer-specific words a kit's own adapter uses (they belong there, never here). Whole
# words, any case. Add to this when a kit's adapter adds one.
WORDS=(geribe tebff oenmvy njf)
ERE="\\b($(for w in "${WORDS[@]}"; do rot13 "$w"; done | paste -sd'|'))\\b"
cd "$CORE" || exit 2
if [[ -f MANIFEST ]]; then mapfile -t files < <(sed 's/^[0-9a-f]*  //' MANIFEST)
elif [[ -d .git ]]; then mapfile -t files < <(git ls-files)
else mapfile -t files < <(find . -type f | sed 's|^\./||'); fi
hits=$(for f in "${files[@]}"; do [[ -f "$f" ]] && grep -HniEw -- "$ERE" "$f"; done)
out=$hits; [[ -z "$hits" ]] && ok || bad "no personal or employer-specific words in the core"
# An email address other than the reserved example domains is somebody's.
hits=$(for f in "${files[@]}"; do [[ -f "$f" ]] && grep -HnoE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' "$f"; done | grep -vE '@(example\.(invalid|com|org)|anthropic\.com)' || true)
out=$hits; [[ -z "$hits" ]] && ok || bad "no real email addresses"
# Cloud account ids (twelve digits) and access keys.
hits=$(for f in "${files[@]}"; do [[ -f "$f" ]] && grep -HnE '\b[0-9]{12}\b|AKIA[0-9A-Z]{16}' "$f"; done || true)
out=$hits; [[ -z "$hits" ]] && ok || bad "no account ids or access keys"
finish
