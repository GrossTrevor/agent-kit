#!/usr/bin/env bash
# make-release.sh — build a release of the core from the committed tree:
#   dist/agent-kit-core-<VERSION>.tar.gz, its .sha256, and inside it a MANIFEST of every file's sha256.
# The tarball is reproducible: the same commit gives the same bytes. It refuses a dirty tree, a VERSION that isn't
# MAJOR.MINOR.PATCH, or a version whose CHANGELOG has no entry, so what's released is what's committed and described.
# Usage: tools/make-release.sh [--force]   (--force overwrites an existing dist/ file of the same version)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
force=0; [[ "${1:-}" == --force ]] && force=1
die() { printf 'make-release: %s\n' "$*" >&2; exit 2; }

ver=$(tr -d '[:space:]' < VERSION)
[[ "$ver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "VERSION is '$ver', not MAJOR.MINOR.PATCH"
grep -q "^## $ver\b" CHANGELOG.md || die "CHANGELOG.md has no '## $ver' entry"
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || die "the tree has uncommitted changes: commit them first"
name="agent-kit-core-$ver"; tgz="dist/$name.tar.gz"
[[ ! -e "$tgz" || "$force" == 1 ]] || die "$tgz exists: bump VERSION, or --force to rebuild it"

stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/$name" dist
# Exactly the committed files, as committed, with their modes.
git archive --format=tar HEAD | tar -x -C "$stage/$name"
( cd "$stage/$name"
  find . -type f | sed 's|^\./||' | LC_ALL=C sort | while IFS= read -r f; do sha256sum "$f"; done > ../MANIFEST.tmp
  mv ../MANIFEST.tmp MANIFEST )
when=$(git log -1 --format=%ct HEAD)
tar --sort=name --mtime="@$when" --owner=0 --group=0 --numeric-owner -C "$stage" -cf - "$name" | gzip -n -9 > "$tgz"
( cd dist && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256" )
printf 'built %s\n' "$tgz"
printf '  %s files, commit %s\n' "$(wc -l < "$stage/$name/MANIFEST" | tr -d ' ')" "$(git rev-parse --short HEAD)"
printf '  sha256 %s\n' "$(cut -d' ' -f1 "dist/$name.tar.gz.sha256")"
