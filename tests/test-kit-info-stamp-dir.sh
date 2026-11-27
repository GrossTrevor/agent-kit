#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2088  # a literal ~/ in an adapter value is the point: health must expand it itself
# core-stamp-trust T9 (R14, R15, R27): kit-info health checks VERIFY_STAMP_TRUSTED and the record hook. On scratch
# copies of both mocks (R25: the committed mocks don't set the key), with tests/lib.sh's HOME, the core by path
# ($CORE/bin/kit-info) and no git history of this repo. Every run checks a known PASS line first, so a health that
# died early can't pass a "no FAIL" case.
#
# What the implementer must produce in bin/kit-info's health, as this file pins it:
#   - R15, with VERIFY_STAMP_TRUSTED set: a FAIL line (any check name) holding VERIFY_STAMP_TRUSTED when the value
#       - isn't absolute or ~/ (stamps, .agent/stamps, ~nobody/stamps);
#       - is inside the repo (an absolute path, a ~/ path, or one with .. that resolves there), inside a repo of the
#         workspace (WORKSPACE_REPOS), or inside the workspace root;
#     and no FAIL line holding it for an absolute or ~/ path outside them (a sibling whose name merely starts with the
#     repo's, ~/.local/state/<kit>/stamps, a directory under $WORK).
#   - R15: with the key set to a good path and VERIFY_STAMP empty, a FAIL line naming VERIFY_STAMP itself (the word,
#     not only as the start of VERIFY_STAMP_TRUSTED). None when VERIFY_STAMP is set, and none with the key empty.
#   - R14, with the key set to a good path, a line "FAIL hooks hooks/kit-record-verify.sh: <why>" (and no PASS line for
#     it) when jq or git is missing from health's PATH (the PATH the hook gets), when the core's lib/kit-common.sh
#     won't load (missing, or a file whose sourcing fails), or when the hook isn't executable. On a clean core, the line
#     is "PASS hooks hooks/kit-record-verify.sh: <anything>", and no FAIL line names the hook.
#   - With the key empty (the mocks as committed, and jq hidden): no health line names kit-record-verify at all, and
#     the Stop gate's own lines are 0.3.2's, byte for byte (every line naming kit-require-verify, pinned below as
#     printed before T9).
# Not T9's, seen while writing this: on the workspace mock with VERIFY_STAMP set, the Stop gate's probe already
# FAILs ("changed source, no stamp gave exit 0"), so no case here asserts that a workspace health exits 0.
# Synthetic data only; every tree is built under $WORK. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export HOME="$WORK/home"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN CORE_HOME KIT_ADAPTER AGENT_SKIP_VERIFY_GATE
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
KI="$CORE/bin/kit-info"   # every run passes the skip-verify flag, so no verify command runs and none is stubbed

# The Stop gate's lines before T9, with the key empty (bin/kit-info at T8, health_hooks): every line naming it, in order.
GATE_WEB='PASS hooks hooks/kit-require-verify.sh: answers its probes'
GATE_WS="WARN hooks the Stop gate is off: VERIFY_STAMP isn't set, so the gate isn't registered (hooks/kit-require-verify.sh)
PASS hooks hooks/kit-require-verify.sh: answers its probes"
HOOK_RE='hooks/kit-record-verify\.sh'

# ---- Trees: a web repo and a workspace, both under HOME so a ~/ value can point inside them --------------------------
WEBROOT="$HOME/webrepo"; new_git "$WEBROOT" trunk
mkdir -p "$WEBROOT/.kit"; printf 'BASE_BRANCH=trunk\n' > "$WEBROOT/.kit/mock.conf"
printf '{"name":"root","private":true,"workspaces":[]}\n' > "$WEBROOT/package.json"
printf '.agent/\n.claude/worktrees/\n' > "$WEBROOT/.git/info/exclude"
git -C "$WEBROOT" add -A; git -C "$WEBROOT" commit -qm enable
WSROOT="$HOME/ws"; mkdir -p "$WSROOT/.wskit" "$WSROOT/src"
printf 'BASE_BRANCH=trunk\n' > "$WSROOT/.wskit/kit.conf"
for p in pkga pkgb; do
  new_git "$WSROOT/src/$p" trunk; printf 'test -f README.md\n' > "$WSROOT/src/$p/build.sh"
  printf '.agent/\n.claude/worktrees/\n' > "$WSROOT/src/$p/.git/info/exclude"
  git -C "$WSROOT/src/$p" add -A; git -C "$WSROOT/src/$p" commit -qm build
done
mkdir -p "$WORK/outside"

# ---- Kits: scratch copies of the mocks, key lines dropped, lines appended ------------------------------------------
KIT=""
mkkit() {  # mkkit <name> <mock> [<line>...]: $KIT is the copy's adapter.conf
  local n=$1 m=$2; shift 2
  mkdir -p "$WORK/kits/$n"; cp -R "$CORE/tests/mocks/$m/kit" "$WORK/kits/$n/"
  KIT="$WORK/kits/$n/kit/adapter.conf"
  sed -i -E '/^[[:space:]]*(VERIFY_STAMP|VERIFY_STAMP_TRUSTED)[[:space:]]*=/d' "$KIT"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$KIT"
}
STAMP='VERIFY_STAMP=.agent/verify-stamp'

# health <label> <root> <adapter> [<kit-info>]: runs health there; checks it ran (its adapter PASS line)
health() {
  local label=$1 root=$2 adapter=$3 ki=${4:-$KI}
  out=$(cd "$root" && KIT_ADAPTER="$adapter" "$ki" health "$NV" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ [%s] kit-info health\n%s\n' "$label" "$out"; fi
  has "$label: health ran (its PASS adapter line)" "^PASS adapter $adapter\$"
}
key_fails() {  # key_fails <label>: a FAIL line names VERIFY_STAMP_TRUSTED
  has "$1: a FAIL line names VERIFY_STAMP_TRUSTED" '^FAIL [a-z]+ .*VERIFY_STAMP_TRUSTED'
  code "$1: health exits 1" 1
}
key_passes() {  # key_passes <label>: no FAIL line names VERIFY_STAMP_TRUSTED or VERIFY_STAMP
  hasnt "$1: no FAIL line names VERIFY_STAMP_TRUSTED" '^FAIL .*VERIFY_STAMP_TRUSTED'
  hasnt "$1: no FAIL line names VERIFY_STAMP" '^FAIL .*VERIFY_STAMP([^_A-Z]|$)'
}

# ================================================================================================================
# R15: where the key may point
# ================================================================================================================
n=0
bad_value() {  # bad_value <mock> <root> <value> <what>
  n=$((n + 1)); mkkit "bad$n" "$1" "$STAMP" "VERIFY_STAMP_TRUSTED=$3"
  health "$1: VERIFY_STAMP_TRUSTED=$3 ($4)" "$2" "$KIT"
  key_fails "$1: VERIFY_STAMP_TRUSTED=$3 ($4)"
}
good_value() {  # good_value <mock> <root> <value> <what>
  n=$((n + 1)); mkkit "good$n" "$1" "$STAMP" "VERIFY_STAMP_TRUSTED=$3"
  health "$1: VERIFY_STAMP_TRUSTED=$3 ($4)" "$2" "$KIT"
  key_passes "$1: VERIFY_STAMP_TRUSTED=$3 ($4)"
  has "$1: VERIFY_STAMP_TRUSTED=$3 ($4): the record hook answers" "^PASS hooks $HOOK_RE: "
  [[ $1 != web ]] || code "$1: VERIFY_STAMP_TRUSTED=$3 ($4): health exits 0" 0
}

for m in web workspace; do
  if [[ $m == web ]]; then root=$WEBROOT; else root=$WSROOT; fi
  bad_value "$m" "$root" stamps "relative"
  bad_value "$m" "$root" .agent/stamps "relative, under the checkout"
  bad_value "$m" "$root" '~nobody/stamps' "neither absolute nor ~/"
  good_value "$m" "$root" "$WORK/outside/stamps" "absolute, outside"
  good_value "$m" "$root" "~/.local/state/mock-$m-kit/stamps" "~/, outside"
  good_value "$m" "$root" "$root-stamps" "a sibling whose name starts with the root's"
done
bad_value web "$WEBROOT" "$WEBROOT/.agent/stamps" "absolute, inside the repo"
bad_value web "$WEBROOT" "$WEBROOT" "the repo itself"
bad_value web "$WEBROOT" "~/webrepo/.agent/stamps" "~/, inside the repo"
bad_value web "$WEBROOT" "$WORK/outside/../home/webrepo/stamps" "with .., resolving inside the repo"
bad_value workspace "$WSROOT" "$WSROOT/src/pkga/.agent/stamps" "inside a workspace repo"
bad_value workspace "$WSROOT" "~/ws/src/pkgb/stamps" "~/, inside a workspace repo"
bad_value workspace "$WSROOT" "$WSROOT/.agent/stamps" "inside the workspace root"
bad_value workspace "$WSROOT" "~/ws/stamps" "~/, inside the workspace root"

# R15: the key set, VERIFY_STAMP empty (R4 needs it).
for m in web workspace; do
  if [[ $m == web ]]; then root=$WEBROOT; else root=$WSROOT; fi
  mkkit "nostamp-$m" "$m" "VERIFY_STAMP_TRUSTED=$WORK/outside/stamps"
  health "$m: the key set, VERIFY_STAMP empty" "$root" "$KIT"
  has "$m: the key set, VERIFY_STAMP empty: a FAIL line names VERIFY_STAMP" '^FAIL [a-z]+ .*VERIFY_STAMP([^_A-Z]|$)'
  code "$m: the key set, VERIFY_STAMP empty: health exits 1" 1
done

# ================================================================================================================
# With the key empty, on the mocks as committed: nothing about the record hook, and the gate's line unchanged
# ================================================================================================================
for m in web workspace; do
  if [[ $m == web ]]; then root=$WEBROOT want=$GATE_WEB; else root=$WSROOT want=$GATE_WS; fi
  health "$m as committed" "$root" "$CORE/tests/mocks/$m/kit/adapter.conf"
  has "$m as committed: the shell guard answers its probes" '^PASS hooks hooks/kit-guard-bash\.sh: answers its probes'
  hasnt "$m as committed: no line names kit-record-verify" 'kit-record-verify'
  hasnt "$m as committed: no FAIL line names VERIFY_STAMP or VERIFY_STAMP_TRUSTED" '^FAIL .*VERIFY_STAMP'
  eq "$m as committed: the Stop gate's line is 0.3.2's, byte for byte" "$(grep -F 'kit-require-verify' <<<"$out")" "$want"
done

# ================================================================================================================
# R14: a record hook that can't run is a health FAIL
# ================================================================================================================
NOJQ="$WORK/path-nojq" NOGIT="$WORK/path-nogit"
mkpath() {  # mkpath <dir> <tool>: a PATH directory of symlinks to everything on PATH but <tool>
  local d f nm; local -a ds fs; local -A seen=()
  mkdir -p "$1"; IFS=: read -ra ds <<<"$PATH"
  for d in "${ds[@]}"; do
    [[ -d "$d" ]] || continue
    fs=()
    for f in "$d"/*; do
      nm=${f##*/}
      [[ "$nm" == "$2" || -n "${seen[$nm]:-}" || -d "$f" || ! -x "$f" ]] && continue
      seen[$nm]=1; fs+=("$f")
    done
    (( ${#fs[@]} == 0 )) || ln -s -t "$1" "${fs[@]}"
  done
}
mkpath "$NOJQ" jq; mkpath "$NOGIT" git
out=$(env PATH="$NOJQ" bash -c 'command -v jq || echo none' 2>&1); eq "jq is hidden in the jq-less PATH" "$out" none
out=$(env PATH="$NOGIT" bash -c 'command -v git || echo none' 2>&1); eq "git is hidden in the git-less PATH" "$out" none

# Copies of the core: clean, without lib/kit-common.sh, with one that fails to load, with the hook not executable.
for c in clean nolib badlib noexec; do
  mkdir -p "$WORK/core-$c"; cp -r "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$CORE/VERSION" "$WORK/core-$c/"
  [[ -d "$CORE/templates" ]] && cp -r "$CORE/templates" "$WORK/core-$c/"
done
rm -f "$WORK/core-nolib/lib/kit-common.sh"
printf 'return 1\n' > "$WORK/core-badlib/lib/kit-common.sh"
chmod -x "$WORK/core-noexec/hooks/kit-record-verify.sh"

hook_fails() {  # hook_fails <label>
  has "$1: FAIL hooks names the record hook" "^FAIL hooks $HOOK_RE: ."
  hasnt "$1: and no PASS line for it" "^PASS hooks $HOOK_RE"
  code "$1: health exits 1" 1
}
for m in web workspace; do
  if [[ $m == web ]]; then root=$WEBROOT; else root=$WSROOT; fi
  mkkit "r14-$m" "$m" "$STAMP" "VERIFY_STAMP_TRUSTED=~/.local/state/mock-$m-kit/stamps"; K=$KIT
  mkkit "r14off-$m" "$m" "$STAMP"; KOFF=$KIT

  health "$m R14: a clean core copy" "$root" "$K" "$WORK/core-clean/bin/kit-info"
  has "$m R14: a clean core copy: PASS hooks for the record hook" "^PASS hooks $HOOK_RE: ."
  hasnt "$m R14: a clean core copy: no FAIL line names it" "^FAIL .*kit-record-verify"
  has "$m R14: a clean core copy: the shell guard answers its probes" '^PASS hooks hooks/kit-guard-bash\.sh: answers its probes'
  [[ $m != web ]] || code "$m R14: a clean core copy: health exits 0" 0

  out=$(cd "$root" && env PATH="$NOJQ" KIT_ADAPTER="$K" "$CORE/bin/kit-info" health "$NV" 2>&1); rc=$?
  (( SHOW )) && printf '\n$ [%s jq hidden] kit-info health\n%s\n' "$m" "$out"
  has "$m R14, jq hidden: health ran (its PASS adapter line)" "^PASS adapter $K\$"
  hook_fails "$m R14, jq hidden"

  out=$(cd "$root" && env PATH="$NOGIT" KIT_ADAPTER="$K" "$CORE/bin/kit-info" health "$NV" 2>&1); rc=$?
  (( SHOW )) && printf '\n$ [%s git hidden] kit-info health\n%s\n' "$m" "$out"
  has "$m R14, git hidden: health ran (its PASS adapter line)" "^PASS adapter $K\$"
  hook_fails "$m R14, git hidden"

  out=$(cd "$root" && env PATH="$NOJQ" KIT_ADAPTER="$KOFF" "$CORE/bin/kit-info" health "$NV" 2>&1); rc=$?
  (( SHOW )) && printf '\n$ [%s jq hidden, key empty] kit-info health\n%s\n' "$m" "$out"
  has "$m, jq hidden, the key empty: health ran (its PASS adapter line)" "^PASS adapter $KOFF\$"
  hasnt "$m, jq hidden, the key empty: no line names kit-record-verify" 'kit-record-verify'

  health "$m R14: lib/kit-common.sh missing" "$root" "$K" "$WORK/core-nolib/bin/kit-info"
  hook_fails "$m R14: lib/kit-common.sh missing"
  health "$m R14: lib/kit-common.sh fails to load" "$root" "$K" "$WORK/core-badlib/bin/kit-info"
  hook_fails "$m R14: lib/kit-common.sh fails to load"
  health "$m R14: the hook not executable" "$root" "$K" "$WORK/core-noexec/bin/kit-info"
  hook_fails "$m R14: the hook not executable"
  has "$m R14: the hook not executable: the shell guard still answers" '^PASS hooks hooks/kit-guard-bash\.sh: answers its probes'
done

cd "$WORK" || exit 2
finish
