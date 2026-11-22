#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # jq programs and file bodies are single-quoted on purpose
# shellcheck disable=SC2034  # "out" is read by the harness's has/hasnt/code helpers
# shellcheck disable=SC2154  # rc, IF_OUT, IF_ERR and WORK are set by the sourced fixtures
# core-install, S4c review round 2: findings C1 (a single quote in a kit hook script path, D-7), C2 (the kit-identity
# check reads KIT_NAME as the adapter does, R7/D-5), C3 (pre-commit refuses a staged env file whose path git would
# C-quote, R42), C4 (release-check's hook check is per entry; static, since the tool has no test by design) and C5
# (a kit layer's non-list where the user has a list is refused, R21/R27). C6 (MIGRATION.md's WEAKENED row) is a static
# case too. Every case runs under a throwaway HOME, with stubs first on PATH; no network. Synthetic data only.
# New file: the earlier install tests are locked.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
if_setup

# ---- C1: a hook script path holding a single quote is refused in the check phase
if_home c1
K=$WORK/kit-c1
if_kit "$K" web
SCRIPT="kit/hooks/a'b'c.sh"
cp "$K/kit/hooks/mw-hook.sh" "$K/$SCRIPT"; chmod 755 "$K/$SCRIPT"
jq --arg s "$SCRIPT" '.hooks += [{"id": "quoted", "event": "PreToolUse", "matcher": "Bash", "script": $s, "timeout": null, "needs": []}]' \
  "$K/kit/hooks.json" > "$K/kit/h.json" && mv "$K/kit/h.json" "$K/kit/hooks.json"
if_install "$K"
code "C1: the installer refuses a kit hook script whose path holds a single quote" 1
has "C1: the error names the single quote" "single quote"
[[ ! -e $HOME/.claude/settings.json ]] && ok || bad "C1: a refused install writes no settings"

# ---- C2: the kit-identity check reads KIT_NAME the way the adapter does
if_home c2a
K=$WORK/kit-c2a
if_kit "$K" web 'KIT_NAME=mock-web-kit   # the mock kit'
if_install "$K"; code "C2: a KIT_NAME with a trailing comment installs" 0
if_install "$K"; code "C2: and reinstalls" 0
if_home c2b
K=$WORK/kit-c2b
if_kit "$K" web
sed -i '/^KIT_NAME=/d' "$K/kit/adapter.conf"
if_install "$K"; code "C2: a kit without KIT_NAME (default agent-kit) installs" 0
if_install "$K"; code "C2: and reinstalls" 0
# Another kit's install is still refused: the install above (named agent-kit), a different name with a comment.
K2=$WORK/kit-c2d
if_kit "$K2" web 'KIT_NAME=other-kit # not the same' 'INSTALL_HOME=~/.local/share/agent-kit'
if_install "$K2"
code "C2: another kit's install in the same directory is still refused" 1
has "C2: the error names the other kit" "another kit"

# ---- C3: pre-commit and staged paths git would C-quote
S=$WORK/c3; mkdir -p "$S/bin" "$S/home"
printf '#!/usr/bin/env bash\nexit 0\n' > "$S/bin/gitleaks"; chmod 755 "$S/bin/gitleaks"
KIT_ADAPTER=$CORE/tests/mocks/web/kit/adapter.conf "$CORE/bin/kit-info" render "$CORE/templates/repo/pre-commit" "$S/hook" ||
  { out="render failed"; bad "C3: setup renders the pre-commit template"; }
sed -i 's|__CONFIG_ENV_FILES__|cfg/keep.env|' "$S/hook"
n=0
try() {  # try <path>: stage <path> in a fresh repo with the hook and commit; sets crc and out
  local r=$S/repo-$((n += 1))
  git init -q "$r" && git -C "$r" commit -q --allow-empty -m init
  mkdir -p "$r/.githooks" "$r/$(dirname -- "$1")"; cp "$S/hook" "$r/.githooks/pre-commit"; chmod 755 "$r/.githooks/pre-commit"
  git -C "$r" config core.hooksPath .githooks
  printf 'DATABASE_PASSWORD=synthetic-not-a-secret\n' > "$r/$1"
  git -C "$r" add -f -- "$1"
  out=$(PATH="$S/bin:$PATH" git -C "$r" commit -q -m add 2>&1); crc=$?
  out="commit exit $crc"$'\n'"$out"
}
refused() { try "$2"; [[ $crc != 0 ]] && ok || bad "C3: $1 is refused"; }
allowed() { try "$2"; [[ $crc == 0 ]] && ok || bad "C3: $1 is allowed"; }
refused "a plain .env" ".env"
refused "caf$(printf '\303\251')/.env (non-ASCII)" "caf$(printf '\303\251')/.env"
refused "a path with a double quote" 'a"b/.env'
refused "a path with a backslash" 'a\b/.env'
refused "a path with a tab" "tab$(printf '\t')dir/.env"
refused "a named env file under a non-ASCII directory" "caf$(printf '\303\251')/prod.env"
refused ".env.local" "sub/.env.local"
allowed "a template (.env.example)" ".env.example"
allowed "a template under a non-ASCII directory" "caf$(printf '\303\251')/.env.sample"
allowed "the kit's own config file" "cfg/keep.env"
refused "a path with a newline" "nl$(printf '\n')dir/.env"

# ---- C5: a non-list where the other side has a list is refused, not replaced
if_home c5
K=$WORK/kit-c5
if_kit "$K" web
jq '.sandbox.filesystem.denyRead = "~/.config/mock-cloud/x"' "$K/kit/settings.json" > "$K/kit/s.json" && mv "$K/kit/s.json" "$K/kit/settings.json"
if_put "$HOME/.claude/settings.json" '{"sandbox": {"filesystem": {"denyRead": ["~/.config/user-private/**"]}}}'
if_install "$K" --print-settings
code "C5: a kit layer's string denyRead is refused" 1
has "C5: the error names the path" "sandbox.filesystem.denyRead"
cp "$K/kit/settings.json" "$WORK/c5-kit-settings.json"
jq 'del(.sandbox.filesystem.denyRead) | .permissions.additionalDirectories = "/srv/x"' "$WORK/c5-kit-settings.json" > "$K/kit/settings.json"
if_put "$HOME/.claude/settings.json" '{"permissions": {"additionalDirectories": ["/home/u/x"]}}'
if_install "$K" --print-settings
code "C5: a kit layer's string additionalDirectories is refused" 1
has "C5: the error names the path" "permissions.additionalDirectories"
jq 'del(.sandbox.filesystem.denyRead)' "$WORK/c5-kit-settings.json" > "$K/kit/settings.json"
if_put "$HOME/.claude/settings.json" '{"sandbox": {"filesystem": {"denyRead": ["~/.config/user-private/**"]}}}'
if_install "$K" --print-settings
code "C5: control: lists on both sides merge" 0
jq -e '.sandbox.filesystem.denyRead | index("~/.config/user-private/**")' <<<"$IF_OUT" >/dev/null 2>&1 && ok || bad "C5: control: the user's entry is kept"

# ---- C4 and C6: static checks (release-check has no test by design; MIGRATION.md is prose)
rc_sh=$CORE/tools/release-check.sh
out=$(grep -n 'unset KIT_ADAPTER' "$rc_sh"); [[ -n $out ]] && ok || bad "C4: release-check unsets KIT_ADAPTER"
out=$(grep -n 'hooks\[\$ev\]' "$rc_sh"); [[ -n $out ]] && ok || bad "C4: release-check checks each hook under its own event"
out=$(grep -n '\$S/kit/kit/hooks.json' "$rc_sh"); [[ -n $out ]] && ok || bad "C4: release-check checks the kit's own hooks"
out=$(grep -n ': > "\$r/\$marker"' "$rc_sh"); [[ -z $out ]] && ok || bad "C4: release-check no longer pre-creates the marker"
out=$(grep -n 'ENABLE_FILES=' "$rc_sh"); [[ -n $out ]] && ok || bad "C4: release-check gives the scratch adapter an ENABLE_FILES line for the marker"
out=$(grep -n 'WEAKENED_ENV' "$CORE/MIGRATION.md")
has "C6: MIGRATION.md says what health does not check" "doesn't check"
finish
