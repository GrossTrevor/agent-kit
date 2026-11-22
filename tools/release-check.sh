#!/usr/bin/env bash
# release-check.sh — prove the committed HEAD makes a release a kit can adopt, in a scratch directory (core-install R56).
#
#   tools/release-check.sh            no arguments; KEEP=1 keeps the scratch directory (a failure keeps it anyway)
#
# It clones this repo into <scratch>/src at HEAD (only committed work is checked), builds the release there, lays out a
# scratch kit from tests/mocks/web/kit, syncs the tarball into it (checksums, then the release's own tests/run.sh: about
# 30 minutes), runs the kit's installer with a scratch HOME and stubbed tools, then enables a scratch git repo. It
# writes only inside the scratch directory: HOME, XDG and git config all point there, and dist/ is the clone's.
# Each step's full output is <scratch>/logs/<step>.log; a failure prints that log's tail.
# Exit: 0 `release-check: PASS <version> (<n> files, sha256 <sum>)`, 1 `release-check: FAIL <step>: <why>`.
set -uo pipefail

repo=$(git -C "$(dirname -- "${BASH_SOURCE[0]}")" rev-parse --show-toplevel) || { echo "release-check: FAIL setup: not in a git repo"; exit 1; }
S=$(mktemp -d "${TMPDIR:-/tmp}/release-check.XXXXXX") || { echo "release-check: FAIL setup: no scratch directory"; exit 1; }
ok=0
cleanup() { if (( ok )) && [[ ${KEEP:-} != 1 ]]; then rm -rf -- "$S"; fi; }
trap cleanup EXIT
mkdir -p "$S/logs" "$S/home" "$S/xdg" "$S/stubs" "$S/tmp"
export HOME="$S/home" XDG_CONFIG_HOME="$S/xdg" XDG_DATA_HOME="$S/xdg-data" XDG_CACHE_HOME="$S/xdg-cache" TMPDIR="$S/tmp"
export GIT_CONFIG_GLOBAL="$S/gitconfig" GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=release-check GIT_AUTHOR_EMAIL=release-check@example.invalid
export GIT_COMMITTER_NAME=release-check GIT_COMMITTER_EMAIL=release-check@example.invalid

fail() {  # fail <step> <why> [log]
  printf 'release-check: FAIL %s: %s\n' "$1" "$2"
  [[ -z ${3:-} ]] || { printf -- '--- tail of %s\n' "$3"; tail -n 30 -- "$3"; }
  printf 'scratch directory kept: %s\n' "$S"
  exit 1
}
step() {  # step <n> <name> <cmd...>: progress line, full output to a log, fail with its tail
  local n=$1 name=$2 log="$S/logs/$2.log"; shift 2
  printf 'release-check: step %s: %s\n' "$n" "$name"
  "$@" > "$log" 2>&1 || fail "$name" "exit $? from $1" "$log"
}

# 1-2. a clone at HEAD
sha=$(git -C "$repo" rev-parse HEAD) || fail clone "no HEAD"
[[ -z $(git -C "$repo" status --porcelain --untracked-files=no) ]] || echo "release-check: note: the tree has uncommitted changes; only HEAD ${sha:0:9} is checked"
clone() { git clone -q "$repo" "$S/src" && git -C "$S/src" checkout -q --detach "$sha"; }
step 2 clone clone
src="$S/src"
ver=$(tr -d '[:space:]' < "$src/VERSION")

# 3. the release, in the clone's dist/
step 3 make-release "$src/tools/make-release.sh"
tgz="$src/dist/agent-kit-core-$ver.tar.gz"
[[ -f $tgz && -f $tgz.sha256 ]] || fail make-release "no $tgz and its .sha256" "$S/logs/make-release.log"

# 4. a scratch kit: kit/ is the mock's, core/ is the target
mkdir -p "$S/kit"
cp -R "$src/tests/mocks/web/kit" "$S/kit/kit" || fail kit-layout "can't copy the mock kit"
kitname=$(sed -n 's/^KIT_NAME=//p' "$S/kit/kit/adapter.conf" | head -n 1)
[[ -n $kitname ]] || fail kit-layout "the mock adapter has no KIT_NAME"

# 5. sync: checksums, the release's own tests, the adapter
step 5 sync-core "$src/tools/sync-core.sh" "$tgz" --into "$S/kit/core"
core="$S/kit/core"

# 6. install into the scratch HOME, with the tools it probes stubbed (the real ones can hang or fail in a sandbox)
for t in claude node bwrap gitleaks semgrep; do
  cat > "$S/stubs/$t" <<'STUB'
#!/usr/bin/env bash
[[ "${1:-}" == --version || "${1:-}" == version ]] && echo "9.9.9 (release-check stub)"
exit 0
STUB
  chmod 755 "$S/stubs/$t"
done
step 6 install env -u CLAUDECODE PATH="$S/stubs:$PATH" KI_TOOL_TIMEOUT=5 "$core/tools/kit-install.sh"
log="$S/logs/install.log"; settings="$HOME/.claude/settings.json"
[[ -f $settings ]] || fail install "$settings is missing" "$log"
jq -e . "$settings" > /dev/null 2>&1 || fail install "$settings is missing or not JSON" "$log"
while IFS= read -r id; do
  script=$(jq -r --arg id "$id" '.hooks[] | select(.id == $id) | .script | split("/") | last' "$core/hooks/kit-hooks.json")
  jq -e --arg s "$script" '[.hooks[]?[]?.hooks[]?.command // empty | select(contains($s))] | length > 0' "$settings" > /dev/null 2>&1 ||
    grep -q "^ *$id: needs " "$log" || fail install "hook $id ($script) is neither registered in settings.json nor reported skipped" "$log"
done < <(jq -r '.hooks[].id' "$core/hooks/kit-hooks.json")
grep -qxF "<!-- $kitname:begin -->" "$HOME/.claude/CLAUDE.md" 2>/dev/null || fail install "the $kitname block is not in ~/.claude/CLAUDE.md" "$log"
[[ -L $HOME/.local/bin/kit-status ]] || fail install "kit-status is not linked in $HOME/.local/bin" "$log"

# 7. enable a fresh scratch repo
r="$S/repo"; mkdir -p "$r"
git -C "$r" init -q || fail enable "can't make the scratch repo"
git -C "$r" commit -q --allow-empty -m init || fail enable "can't commit in the scratch repo"
marker=$(sed -n 's/^ENABLE_MARKER=//p' "$S/kit/kit/adapter.conf" | head -n 1)
# the mock kit has no template for its marker, so the scratch repo starts with it (a kit that writes its own is a pass too)
mkdir -p "$r/$(dirname "$marker")" && : > "$r/$marker"
step 7 enable "$core/tools/kit-enable.sh" "$r"
log="$S/logs/enable.log"
for f in "$marker" AGENTS.md CLAUDE.md; do [[ -f $r/$f ]] || fail enable "$f was not written" "$log"; done
[[ -x $r/.githooks/pre-commit ]] || fail enable ".githooks/pre-commit is missing or not executable" "$log"
[[ $(git -C "$r" config --get core.hooksPath) == .githooks ]] || fail enable "core.hooksPath is not .githooks" "$log"
ex="$r/.git/info/exclude"
for x in .agent/ /.mock-output/; do grep -qxF "$x" "$ex" || fail enable "$x is not in info/exclude" "$log"; done

# 8. done
n=$(tar -xzOf "$tgz" "agent-kit-core-$ver/MANIFEST" | wc -l | tr -d ' ')
ok=1
printf 'release-check: PASS %s (%s files, sha256 %s)\n' "$ver" "$n" "$(cut -d' ' -f1 "$tgz.sha256")"
