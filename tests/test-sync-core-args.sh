#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# sync-core.sh's argument errors (web-agent-kit's core-0.3-adoption hand-off). A tarball path that doesn't exist, for a
# release not built yet, used to print the usage line, which reads as a typo in the command. It now names the missing
# file and where releases come from; no arguments, or no --into, still print the usage line. Each refusal exits 2 and
# leaves the core directory untouched. Synthetic data only; nothing is written outside $WORK. SHOW=1 prints the output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
S="$CORE/tools/sync-core.sh"
K="$WORK/kit/lib"; mkdir -p "$K/core"; printf 'kept\n' > "$K/core/marker"

run "$S" "$WORK/agent-kit-core-9.9.9.tar.gz" --into "$K/core"
code "a tarball that doesn't exist is refused" 2; has "naming it" "no such tarball: $WORK/agent-kit-core-9\.9\.9\.tar\.gz"
has "and where releases come from" 'make-release\.sh'; hasnt "not as a usage error" '^sync-core: usage'
run "$S"; code "no arguments is a usage error" 2; has "with the usage line" 'usage: sync-core\.sh <agent-kit-core-X\.Y\.Z\.tar\.gz> --into <core dir>'
run "$S" "$WORK/agent-kit-core-9.9.9.tar.gz"; code "no --into is a usage error" 2; has "with the usage line" 'usage: sync-core\.sh'
eq "the core directory is untouched" "$(cat "$K/core/marker")" kept

finish
