#!/usr/bin/env bash
# sync-core.sh — vendor a release of agent-kit-core into a kit: check the tarball against its .sha256, check every
# file against the MANIFEST inside, replace <core dir> wholesale, record it in <core dir>/../core.lock, run the core's
# own tests there, and check the kit's adapter (<core dir>/../kit/adapter.conf) with the new core.
# Usage: sync-core.sh <agent-kit-core-X.Y.Z.tar.gz> --into <core dir>
#   The .sha256 must sit next to the tarball. Nothing in <core dir> is kept: the core is never edited in place.
#   Run it from the release you're installing, or from the kit's current core: it reads itself fully before it starts.
set -euo pipefail
main() {
  local tgz="" into="" sum name new old
  while (( $# )); do
    case "$1" in
      --into) into=${2:-}; shift 2 || die "--into needs the kit's core directory" ;;
      -*) die "unknown flag: $1" ;;
      *) tgz=$1; shift ;;
    esac
  done
  [[ -n "$tgz" && -n "$into" ]] || die "usage: sync-core.sh <agent-kit-core-X.Y.Z.tar.gz> --into <core dir>"
  [[ -f "$tgz" ]] || die "no such tarball: $tgz (tools/make-release.sh builds one into the core's dist/)"
  sum="$tgz.sha256"; [[ -f "$sum" ]] || die "no $sum next to the tarball: copy both"
  [[ "$(sha256sum "$tgz" | cut -d' ' -f1)" == "$(cut -d' ' -f1 "$sum")" ]] || die "$tgz doesn't match $sum: don't use it"
  echo "checksum ok: $(cut -d' ' -f1 "$sum")"
  into=$(realpath -m "$into"); [[ "$(basename "$into")" == core ]] || die "--into must be the kit's core/ directory, not $into"
  SYNC_TMP=$(mktemp -d "$(dirname "$into")/.core-sync.XXXXXX"); trap 'rm -rf "$SYNC_TMP"' EXIT
  local tmp=$SYNC_TMP
  tar -xzf "$tgz" -C "$tmp"
  name=$(basename "$tgz" .tar.gz); new="$tmp/$name"
  [[ -d "$new" && -f "$new/MANIFEST" ]] || die "$tgz holds no $name/MANIFEST: not a core release"
  ( cd "$new" && sha256sum -c --quiet MANIFEST ) || die "a file in $tgz doesn't match its MANIFEST"
  "$new/tools/core-check.sh" "$new" >/dev/null || die "$tgz holds files its MANIFEST doesn't list"
  # Swap, then remove the old one: a failure halfway leaves either the old core or the new one, never a mix.
  old=""; if [[ -e "$into" ]]; then old="$tmp/old"; mv "$into" "$old"; fi
  mv "$new" "$into"
  echo "vendored $(cat "$into/VERSION") into $into$( [[ -n "$old" && -f "$old/VERSION" ]] && printf ' (was %s)' "$(cat "$old/VERSION")")"
  printf '# Written by sync-core.sh: the agent-kit-core release vendored in core/. core-check.sh compares against it.\nversion=%s\ntarball=%s\nsha256=%s\n' \
    "$(cat "$into/VERSION")" "$(basename "$tgz")" "$(cut -d' ' -f1 "$sum")" > "$(dirname "$into")/core.lock"
  if [[ -x "$into/tests/run.sh" ]]; then
    echo "running the core's tests there (several minutes)..."
    "$into/tests/run.sh" || die "the core's tests failed in $into: it's vendored, but don't ship the kit until they pass"
  fi
  local adapter; adapter="$(dirname "$into")/kit/adapter.conf"
  if [[ -f "$adapter" ]]; then
    local h; h=$(KIT_ADAPTER=$adapter "$into/bin/kit-info" health --no-verify 2>&1 | grep -E '^(FAIL|WARN) adapter' || true)
    [[ -z "$h" ]] || printf '%s\n' "$h"
    ! grep -q '^FAIL' <<<"$h" || die "the kit's adapter has problems with this core (above): fix kit/adapter.conf"
    echo "the kit's adapter reads cleanly with this core"
  else
    echo "note: no kit/adapter.conf next to core/ yet: write one (ADAPTER.md)"
  fi
}
die() { printf 'sync-core: %s\n' "$*" >&2; exit 2; }
main "$@"; exit
