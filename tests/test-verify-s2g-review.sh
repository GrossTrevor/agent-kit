#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016,SC2034  # the probe body is literal text; out and rc are read by has and hasnt
# S2g review fix (core-verify T26): kit_vendored_in calls kc_multi only where lib/common.sh is loaded. lib/stacks/py.sh
# sources kit-common.sh alone, so in a plain repo with VENDORED_PATHS set, `kc_multi: command not found` reached stderr
# (the result was right: exit 127 fell back to the .git test). Here kit-common.sh is sourced alone and called on a plain
# repo: stderr stays empty and the answers are right.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset KIT_ADAPTER

R="$WORK/plain"; new_git "$R"; mkdir -p "$R/vendor/a" "$R/src"

probe() {  # probe <body> <root>: kit-common.sh only (no common.sh), in a fresh bash; stdout and stderr in $out
  out=$(bash -c '. "$1/lib/kit-common.sh"; '"$1" _ "$CORE" "$2" 2>&1); rc=$?
}
probe 'kit_vendored_in "$2" vendor/a/x.py "$2" vendor; echo "rc=$?"' "$R"
hasnt "kit-common.sh alone: no kc_multi error on stderr" 'command not found'
has "kit-common.sh alone: a vendored path is found" '^rc=0$'
probe 'kit_vendored_in "$2" src/y.py "$2" vendor; echo "rc=$?"' "$R"
hasnt "kit-common.sh alone: no kc_multi error for a path outside" 'command not found'
has "kit-common.sh alone: a path outside is not vendored" '^rc=1$'
probe 'kit_vendored_in "$2" vendor/a/x.py "$2" vendor; echo "rc=$?"' "$WORK/not-a-repo"
hasnt "kit-common.sh alone, root without .git: no error" 'command not found'

finish
