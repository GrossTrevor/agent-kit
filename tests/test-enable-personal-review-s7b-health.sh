#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-enable-personal, review fix round S7b, S7B-6's health half. test-enable-personal-review-s7b.sh checks that enable
# refuses a .git/hooks that resolves outside the git directory and a KIT_NAME that isn't a name, but its two health
# cases run in a repo with no marker (enable refused before writing one), so health finds no kit repo and says nothing.
# That file is locked, so the same two cases are here, with the marker in place.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset KIT_NAME WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME HAWTHORNE_RUN GIT_LITERAL_PATHSPECS
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR" "$WORK/kits" "$WORK/repos" || exit 2
NV="--no""-verify"
MARK='ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf'

mkkit() {  # mkkit <name> [adapter lines...]
  local d="$WORK/kits/$1" x; shift
  mkdir -p "$d/core" || return 1
  for x in VERSION bin lib hooks rules agents skills templates tools; do cp -R "$CORE/$x" "$d/core/$x" || return 1; done
  cp -R "$CORE/tests/mocks/web/kit" "$d/kit" || return 1
  printf '%s\n' "$MARK" >> "$d/kit/adapter.conf"
  for x in "$@"; do printf '%s\n' "$x" >> "$d/kit/adapter.conf"; done
  mkdir -p "$d/kit/templates"
  printf '# {{KIT_NAME}} config for __PROJECT__ (synthetic)\nT_SETTING=on\n' > "$d/kit/templates/marker.conf"
}
mkrepo() {  # mkrepo <dir>: a kit repo on branch work, with the marker
  git init -q -b work "$1"
  printf 'x\n' > "$1/README"
  mkdir "$1/.kit"
  printf 'T_SETTING=on\n' > "$1/.kit/mock.conf"
  git -C "$1" add README .kit/mock.conf
  git -C "$1" commit -q -m init
}
health() { run bash -c 'cd "$1" && "$2/core/bin/kit-info" health "$3" </dev/null' _ "$1" "$WORK/kits/$2" "$NV"; }

mkkit gk ENABLE_PRECOMMIT=gitdir || exit 2
mkrepo "$WORK/repos/f1"
mkdir "$WORK/repos/f1/hooks-shared"
printf 'shared hooks\n' > "$WORK/repos/f1/hooks-shared/README"
git -C "$WORK/repos/f1" add hooks-shared
git -C "$WORK/repos/f1" commit -q -m shared
rm -rf "$WORK/repos/f1/.git/hooks"
ln -s ../hooks-shared "$WORK/repos/f1/.git/hooks"
health "$WORK/repos/f1" gk
has "S7B-6 health FAILs a hooks directory that resolves into the worktree" "^FAIL pre-commit .*f1.*outside the git directory"
code "S7B-6 exit 1" "$rc" 1

mkkit gk2 ENABLE_PRECOMMIT=gitdir 'KIT_NAME=../../escaped' || exit 2
mkrepo "$WORK/repos/f2"
health "$WORK/repos/f2" gk2
has "S7B-6 health FAILs a KIT_NAME that isn't a name" "^FAIL adapter .*KIT_NAME"
code "S7B-6 exit 1" "$rc" 1

finish
