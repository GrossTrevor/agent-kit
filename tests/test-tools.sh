#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# make-release, sync-core and core-check, on a throwaway clone of this repo (or, in a vendored copy, a repo of its
# files) with a made-up version, vendored into a throwaway kit. The clone's tests/run.sh is a stub, so syncing doesn't run the whole suite again.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
src="$WORK/src"
if [[ "$(git -C "$CORE" rev-parse --show-toplevel 2>/dev/null)" == "$(cd "$CORE" && pwd -P)" ]]; then
  git clone -q "$CORE" "$src" || { out="clone failed"; bad "clone the core"; finish; exit 1; }
else  # a vendored copy, inside a kit's repo or none: a repo of its files, minus the release's MANIFEST
  mkdir -p "$src" && (cd "$CORE" && tar -cf - --exclude=./MANIFEST .) | tar -xf - -C "$src" \
    && git -C "$src" init -q && git -C "$src" add -A && git -C "$src" commit -qm "vendored core" \
    || { out="copy failed"; bad "copy the vendored core"; finish; exit 1; }
fi
mkdir -p "$src/tools"; cp -a "$CORE/tools/." "$src/tools/"  # the tools as they are now, committed or not
release() {  # release <version>: a committed release of the clone at that version
  printf '%s\n' "$1" > "$src/VERSION"
  printf '# Changelog\n\n## %s (test)\n- a test release\n' "$1" > "$src/CHANGELOG.md"
  printf '#!/usr/bin/env bash\necho "# tests 1"; echo "# pass 1"; echo "# fail 0"\n' > "$src/tests/run.sh"
  git -C "$src" add -A; git -C "$src" commit -qm "release $1"
}
release 9.9.9
echo dirt >> "$src/README.md"; run "$src/tools/make-release.sh"; code "a dirty tree is refused" 2; has "and says so" 'uncommitted'; git -C "$src" checkout -q README.md
printf '9.9\n' > "$src/VERSION"; git -C "$src" commit -qam bad; run "$src/tools/make-release.sh"; code "a bad version is refused" 2
printf '9.9.8\n' > "$src/VERSION"; git -C "$src" commit -qam nolog; run "$src/tools/make-release.sh"; code "a version with no changelog entry is refused" 2; has "and says so" "no '## 9.9.8' entry"
release 9.9.9
run "$src/tools/make-release.sh"; code "a release builds" 0; has "names it" 'dist/agent-kit-core-9\.9\.9\.tar\.gz'
T="$src/dist/agent-kit-core-9.9.9.tar.gz"
[[ -f "$T" && -f "$T.sha256" ]] && ok || bad "the tarball and its .sha256"
run bash -c "cd '$src/dist' && sha256sum -c agent-kit-core-9.9.9.tar.gz.sha256"; code "the .sha256 checks" 0
run tar -tzf "$T"; has "everything sits under one directory" '^agent-kit-core-9\.9\.9/VERSION$'; has "with a MANIFEST" '^agent-kit-core-9\.9\.9/MANIFEST$'
hasnt "and nothing untracked" 'dist/'
first=$(cut -d' ' -f1 "$T.sha256")
run "$src/tools/make-release.sh"; code "the same version won't be rebuilt by accident" 2
sleep 1; run "$src/tools/make-release.sh" --force; code "--force rebuilds it" 0
eq "the same commit gives the same bytes" "$(cut -d' ' -f1 "$T.sha256")" "$first"

# ---- sync into a kit
kit="$WORK/kit"; mkdir -p "$kit/lib/core" "$kit/lib/kit"; echo stale > "$kit/lib/core/stale-file"
cp "$T" "$WORK/bad.tar.gz"; printf '%s  bad.tar.gz\n' "$(printf x | sha256sum | cut -d' ' -f1)" > "$WORK/bad.tar.gz.sha256"
run "$src/tools/sync-core.sh" "$WORK/bad.tar.gz" --into "$kit/lib/core"; code "a checksum that doesn't match is refused" 2; has "and says so" "doesn't match"
[[ -f "$kit/lib/core/stale-file" ]] && ok || bad "and nothing changed"
cp "$T" "$WORK/lonely.tar.gz"; run "$src/tools/sync-core.sh" "$WORK/lonely.tar.gz" --into "$kit/lib/core"; code "a tarball without its .sha256 is refused" 2
run "$src/tools/sync-core.sh" "$T" --into "$kit/lib/somewhere"; code "--into must be a core/ directory" 2
run "$src/tools/sync-core.sh" "$T" --into "$kit/lib/core"; code "sync vendors it" 0; has "with the checksum" 'checksum ok'; has "and the version" 'vendored 9\.9\.9'
has "and runs the core's tests there" '# pass 1'
[[ ! -e "$kit/lib/core/stale-file" ]] && ok || bad "the old core is replaced wholesale"
has "a kit with no adapter yet is told to write one" 'no kit/adapter.conf'
run cat "$kit/lib/core.lock"; has "core.lock pins the version" '^version=9\.9\.9$'; has "and the tarball's sha256" "^sha256=$first$"
[[ -x "$kit/lib/core/bin/hawthorne" ]] && ok || bad "modes survive"
run "$kit/lib/core/tools/core-check.sh"; code "core-check passes on a fresh sync" 0; has "and says so" 'matches its MANIFEST'
echo "# local edit" >> "$kit/lib/core/bin/kit-info"; run "$kit/lib/core/tools/core-check.sh"; code "an edit fails core-check" 1; has "naming the file" 'changed or missing: bin/kit-info'
run "$src/tools/sync-core.sh" "$T" --into "$kit/lib/core"; touch "$kit/lib/core/lib/extra.sh"; run "$kit/lib/core/tools/core-check.sh"; code "an added file fails" 1; has "naming it" 'not in the release: lib/extra.sh'
rm "$kit/lib/core/lib/extra.sh" "$kit/lib/core/ADAPTER.md"; run "$kit/lib/core/tools/core-check.sh"; code "a removed file fails" 1; has "naming it" 'changed or missing: ADAPTER.md'
run "$kit/lib/core/tools/core-check.sh" "$WORK"; code "a directory with no MANIFEST is a usage error" 2
run "$src/tools/sync-core.sh" "$T" --into "$kit/lib/core"; sed -i 's/^version=.*/version=1.0.0/' "$kit/lib/core.lock"
run "$kit/lib/core/tools/core-check.sh"; code "a core that isn't the version core.lock pins fails" 1; has "saying both" 'pins 1\.0\.0, but core/ holds 9\.9\.9'
# The kit's adapter is read with the new core: a broken one stops the sync.
cp "$CORE/tests/mocks/web/kit/"* "$kit/lib/kit/"; printf 'NOT A KEY LINE\n' >> "$kit/lib/kit/adapter.conf"
run "$src/tools/sync-core.sh" "$T" --into "$kit/lib/core"; code "an adapter the core can't read fails the sync" 2; has "naming the line" 'FAIL adapter not KEY=value'
cp "$CORE/tests/mocks/web/kit/adapter.conf" "$kit/lib/kit/"
run "$src/tools/sync-core.sh" "$T" --into "$kit/lib/core"; code "a good adapter passes" 0; has "and says so" 'adapter reads cleanly'

# An upgrade, run from the kit's current core, which it replaces as it runs.
release 9.10.0; run "$src/tools/make-release.sh"; code "a second release" 0
run "$kit/lib/core/tools/sync-core.sh" "$src/dist/agent-kit-core-9.10.0.tar.gz" --into "$kit/lib/core"; code "an upgrade from the old core's own script" 0
has "says what it was" 'vendored 9\.10\.0 into .* \(was 9\.9\.9\)'
run "$kit/lib/core/tools/core-check.sh"; code "and it checks clean" 0
run ls -A "$kit/lib"; hasnt "no sync leftovers" 'core-sync'
finish
