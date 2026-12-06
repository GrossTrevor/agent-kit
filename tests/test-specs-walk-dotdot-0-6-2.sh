#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal command lines
# core-0-6-2 review fix (finding 10), on top of T21.
# - R22: kc_specs_walk follows a link's target the way the kernel does (link first, then ..): with lnk -> deep/x and
#   docs/specs -> ../lnk/../real the exclude line is /deep/real/; plain relative and chained links still work.
# Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)

# ---- finding 10: the walk's .. after a link -------------------------------------------------------------------------
walk() {  # walk <repo>: the exclude lines
  out=$(cd "$1" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" bash -c '
    . "$1/lib/adapter.sh"; . "$1/lib/common.sh"; kc_specs_exclude "$2"' _ "$CORE" "$1" 2>&1); rc=$?
}
mk() {  # mk <name>: a repo with the kit config
  R="$WORK/$1"; new_git "$R" trunk
  mkdir -p "$R/.kit" "$R/docs"
  printf 'SPECS_DIR=docs/specs\nBASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
}
mk dd
mkdir -p "$R/deep/x" "$R/deep/real" "$R/real"
ln -s deep/x "$R/lnk"; ln -s ../lnk/../real "$R/docs/specs"
walk "$R"
has "lnk -> deep/x, specs -> ../lnk/../real: the physical directory" '^/deep/real/$'
hasnt "and not the lexical one" '^/real/$'
code "exit 0" 0
mk plain
mkdir -p "$R/private/specs"; ln -s ../private/specs "$R/docs/specs"
walk "$R"
has "a plain relative link: the link line" '^/docs/specs$'
has "and its directory" '^/private/specs/$'
mk chain
mkdir -p "$R/private/specs"; ln -s ../bridge "$R/docs/specs"; ln -s private/specs "$R/bridge"
walk "$R"
has "a chain: the first link" '^/docs/specs$'
has "a chain: the second link" '^/bridge$'
has "a chain: the end" '^/private/specs/$'
finish
