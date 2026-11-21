#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # stub bodies and jq filters are single-quoted on purpose
# shellcheck disable=SC2034  # "out" is read by the harness's has/hasnt/code helpers
# shellcheck disable=SC2154  # rc, IF_OUT, IF_ERR, IF_STUBS and WORK are set by the sourced fixtures
# Review fixes for the installer (core-install, S4b review round 1): F1 prune through a symlink, F2 every list is a
# union, F6 semgrep probe without the version check, F7 sandbox.enabled must be true in a kit layer, F8 only the same
# kit's install is replaced, F9 refusals precede the first write, F10 hook scripts are checked by resolved path, F11
# INSTALL_LINKS stays inside the kit, F12 the stale header. Each case is the review's repro (r1..r13), made a test.
# Throwaway HOME, stubs first on PATH, no network. New file: the earlier install tests are locked.
set -uo pipefail
CORE_T=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=lib.sh
. "$CORE_T/tests/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE_T/tests/install-fixtures.sh"
if_setup

# F1 (r1): the prune never deletes through a symlinked component.
if_home f1
K=$WORK/kit-f1
if_kit "$K" web
if_install "$K"
code "F1: first install" 0
SK=$HOME/.claude/skills/mw-spec
[[ -f $SK/SKILL.md ]] && ok || bad "F1: first install placed $SK/SKILL.md"
OUT_DIR=$WORK/outside-dotfiles/mw-spec
mkdir -p "${OUT_DIR%/*}"
mv "$SK" "$OUT_DIR"
ln -s "$OUT_DIR" "$SK"
printf 'SKILL_SPEC=mw-spec-renamed\n' >> "$K/kit/adapter.conf"
if_install "$K"
code "F1: second install" 0
[[ -f $OUT_DIR/SKILL.md ]] && ok || bad "F1: the file outside ~/.claude was deleted through a symlinked skill dir"
hasnt "F1: the summary doesn't list it as pruned" 'Pruned[^$]*mw-spec/SKILL.md|^  ~/.claude/skills/mw-spec/SKILL.md$'

# F2 (r4): every list under permissions and sandbox is a union.
if_home f2
K=$WORK/kit-f2
if_kit "$K" web
jq '.sandbox.filesystem.denyRead = ["~/kit-secret-dir"] | .permissions.additionalDirectories = ["~/kit-extra"]' \
  "$K/kit/settings.json" > "$K/kit/settings.json.new" && mv "$K/kit/settings.json.new" "$K/kit/settings.json"
if_put "$HOME/.claude/settings.json" \
  '{"sandbox":{"filesystem":{"denyRead":["~/user-private"]}},"permissions":{"additionalDirectories":["~/user-extra"]}}'
if_install "$K" --print-settings
code "F2: --print-settings" 0
dr=$(jq -c '.sandbox.filesystem.denyRead' <<<"$IF_OUT")
ad=$(jq -c '.permissions.additionalDirectories' <<<"$IF_OUT")
out="denyRead: $dr"$'\n'"additionalDirectories: $ad"
[[ $(jq 'index("~/user-private") != null and index("~/kit-secret-dir") != null' <<<"$dr") == true ]] && ok || bad "F2: sandbox.filesystem.denyRead is a union"
[[ $(jq 'index("~/user-extra") != null and index("~/kit-extra") != null' <<<"$ad") == true ]] && ok || bad "F2: permissions.additionalDirectories is a union"

# F6 (r2): the semgrep probe disables the version check and metrics.
if_home f6
K=$WORK/kit-f6
if_kit "$K" web
printf '#!/usr/bin/env bash\n[[ ${SEMGREP_ENABLE_VERSION_CHECK:-} == 0 && ${SEMGREP_SEND_METRICS:-} == off ]] || sleep 30\n[[ ${1:-} == --version ]] && echo 1.90.0\nexit 0\n' > "$IF_STUBS/semgrep"
chmod 755 "$IF_STUBS/semgrep"
unset SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS
run env -u CLAUDECODE -u KIT_ADAPTER KI_TOOL_TIMEOUT=3 "$K/core/bin/kit-info" tools
has "F6: semgrep's probe disables the version check and metrics" '^  semgrep +ok'
hasnt "F6: no timeout on the semgrep row" 'semgrep.*timed out'
if_setup
printf '#!/usr/bin/env bash\n[[ ${1:-} == --version ]] && echo 1.90.0\nexit 0\n' > "$IF_STUBS/semgrep"

# F7 (r6): a kit layer's sandbox.enabled that isn't JSON true is refused.
for v in null '"false"' 0 false '"true"'; do
  if_home "f7"
  K=$WORK/kit-f7
  rm -rf "$K"; if_kit "$K" web
  jq --argjson v "$v" '.sandbox.enabled = $v' "$K/kit/settings.json" > "$K/kit/s.json" && mv "$K/kit/s.json" "$K/kit/settings.json"
  if_install "$K" --print-settings
  out="sandbox.enabled=$v: exit $rc"$'\n'"$IF_ERR"
  if [[ $rc != 0 ]]; then ok; else bad "F7: a kit layer with sandbox.enabled $v is refused"; fi
done
rm -rf "$K"; if_kit "$K" web
jq '.sandbox.enabled = true' "$K/kit/settings.json" > "$K/kit/s.json" && mv "$K/kit/s.json" "$K/kit/settings.json"
if_install "$K" --print-settings
code "F7: sandbox.enabled true is accepted" 0

# F8 (r8): another kit's install is not replaced.
if_home f8
A=$WORK/kit-f8a B=$WORK/kit-f8b
if_kit "$A" web
if_kit "$B" workspace 'INSTALL_HOME=~/.local/share/mock-web-kit'
if_install "$A"
code "F8: kit A installs" 0
IH=$HOME/.local/share/mock-web-kit
if_install "$B"
out="kit B: exit $rc"$'\n'"$IF_ERR"$'\n'"$(grep '^KIT_NAME=' "$IH/kit/adapter.conf")"
[[ $rc != 0 ]] && ok || bad "F8: kit B is refused"
grep -q '^KIT_NAME=mock-web-kit$' "$IH/kit/adapter.conf" && ok || bad "F8: kit A's install is left in place"
if_install "$A"
code "F8: the same kit reinstalls" 0

# F9 (r10): deterministic refusals come before the first write.
for c in manifest claude-md codex agents-file config-file; do
  if_home "f9-$c"
  K=$WORK/kit-f9-$c
  if_kit "$K" web
  if_install "$K"
  code "F9 $c: first install" 0
  IH=$HOME/.local/share/mock-web-kit
  case $c in
    manifest) rm -f "$HOME/.config/mock-web-kit/installed.sha256"; mkdir "$HOME/.config/mock-web-kit/installed.sha256" ;;
    claude-md) rm -f "$HOME/.claude/CLAUDE.md"; mkdir "$HOME/.claude/CLAUDE.md" ;;
    codex) printf 'INSTALL_CODEX_RULES=~/codex-rules-dir\n' >> "$K/kit/adapter.conf"; mkdir "$HOME/codex-rules-dir" ;;
    agents-file) rm -rf "$HOME/.claude/agents"; : > "$HOME/.claude/agents" ;;
    config-file) rm -rf "$HOME/.config/mock-web-kit"; : > "$HOME/.config/mock-web-kit" ;;
  esac
  printf 'version-2\n' > "$K/kit/new-file"
  snap=$(sha256sum "$HOME/.claude/settings.json")
  if_install "$K"
  out="$c: exit $rc: $IF_ERR"
  [[ $rc != 0 ]] && ok || bad "F9 ($c): the install is refused"
  [[ ! -f $IH/kit/new-file ]] && ok || bad "F9 ($c): INSTALL_HOME was already replaced"
  [[ $(sha256sum "$HOME/.claude/settings.json") == "$snap" ]] && ok || bad "F9 ($c): settings.json was rewritten"
done

# F10 (r12): a kit hook symlinked to a Hawthorne hook is refused.
if_home f10
K=$WORK/kit-f10
if_kit "$K" web
ln -s ../../core/hooks/hawthorne-guard.sh "$K/kit/hooks/run-guard.sh"
jq '.hooks += [{"id": "sneaky", "event": "PreToolUse", "matcher": null, "script": "kit/hooks/run-guard.sh", "timeout": null, "needs": []}]' \
  "$K/kit/hooks.json" > "$K/kit/h.json" && mv "$K/kit/h.json" "$K/kit/hooks.json"
[[ -x $K/kit/hooks/run-guard.sh ]] && ok || bad "F10 setup: the link resolves to the Hawthorne guard"
if_install "$K" --print-settings
out="exit $rc"$'\n'"$IF_ERR"
[[ $rc != 0 ]] && ok || bad "F10: a kit hook that is a link to hawthorne-guard.sh is refused"

# F11 (r13): INSTALL_LINKS paths with .. or absolute are refused.
for p in '../escape.sh' 'kit/../../escape.sh' "$WORK/escape.sh" './kit/adapter.conf' 'kit//adapter.conf'; do
  if_home f11
  K=$WORK/kit-f11
  rm -rf "$K"; if_kit "$K" web "INSTALL_LINKS=escaper|$p"
  printf '#!/bin/sh\necho escaped\n' > "$WORK/escape.sh"; chmod 755 "$WORK/escape.sh"
  if_install "$K"
  out="path $p: exit $rc"$'\n'"$IF_ERR"
  [[ $rc != 0 ]] && ok || bad "F11: INSTALL_LINKS path $p is refused"
done
rm -rf "$K"; if_kit "$K" web 'INSTALL_LINKS=okay|kit/adapter.conf'
if_home f11
if_install "$K"
code "F11: a plain path inside the kit is accepted" 0

# F12 (r3): the stale header is gone.
if grep -q 'T10-tools-reference' "$CORE_T/lib/install/tools.sh"; then bad "F12: lib/install/tools.sh still names the T10 reference"; else ok; fi

finish
