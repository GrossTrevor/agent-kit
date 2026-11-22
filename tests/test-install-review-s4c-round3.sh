#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # jq programs and grep patterns are single-quoted on purpose
# shellcheck disable=SC2034  # "out" is read by the harness's has/hasnt/code helpers
# shellcheck disable=SC2154  # rc, IF_OUT, IF_ERR and WORK are set by the sourced fixtures
# core-install, S4c review round 2 of the fix round (core-install D-11; .agent/review/ship/
# core-workflow-s4c-core-install-round2.md): 1 pre-commit misses a named env file whose name isn't valid UTF-8 under a
# UTF-8 locale (R42); 2 a KIT_NAME built from another key ({{KEY}}) gets the same kit's reinstall refused as another
# kit's (R7, D-5); 3 release-check's hook loops pass with nothing checked when a hooks file is missing (R56; static,
# since the tool has no test by design); 4 a kit layer's "sandbox": null drops the core's sandbox.enabled true
# (R21, R27); 5 pre-commit misses a .env staged as a type change (R42). Throwaway HOMEs and repos, stubs first on PATH,
# no network, synthetic data only. New file: the earlier install tests are locked.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/install-fixtures.sh"
if_setup

# ---- pre-commit, rendered once with a gitleaks stub that succeeds, so only the hook's own env-file check can refuse
S=$WORK/pc; mkdir -p "$S/bin"
printf '#!/usr/bin/env bash\nexit 0\n' > "$S/bin/gitleaks"; chmod 755 "$S/bin/gitleaks"
KIT_ADAPTER=$CORE/tests/mocks/web/kit/adapter.conf "$CORE/bin/kit-info" render "$CORE/templates/repo/pre-commit" "$S/hook" ||
  { out="render failed"; bad "setup renders the pre-commit template"; }
sed -i 's|__CONFIG_ENV_FILES__|cfg/keep.env|' "$S/hook"
n=0
newrepo() {  # newrepo: a fresh repo with the hook as its pre-commit; sets r
  r=$S/repo-$((n += 1))
  git init -q "$r" && git -C "$r" commit -q --allow-empty -m init
  mkdir -p "$r/.githooks"; cp "$S/hook" "$r/.githooks/pre-commit"; chmod 755 "$r/.githooks/pre-commit"
  git -C "$r" config core.hooksPath .githooks
}
commit() {  # commit <locale>: commit what's staged in $r under <locale>; sets crc and out
  out=$(LC_ALL=$1 PATH="$S/bin:$PATH" git -C "$r" commit -q -m add 2>&1); crc=$?
  out="locale $1, commit exit $crc"$'\n'"$out"
}

# ---- 1: names that aren't valid UTF-8, under every UTF-8 locale this machine has (C as the control)
locs=(C)
avail=$(locale -a 2>/dev/null || true)
for l in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
  grep -qxF "$l" <<<"$avail" && locs+=("$l")
done
(( ${#locs[@]} > 1 )) || printf '# note: no UTF-8 locale on this machine; case 1 runs under C only\n'
for loc in "${locs[@]}"; do
  for p in "$(printf 'a\377b').env" "d/$(printf '\377').env" "$(printf '\303').env" "x/$(printf '\351t\351').env" \
           "$(printf '\377')/.env" "caf$(printf '\303\251').env"; do
    newrepo; mkdir -p "$r/$(dirname -- "$p")"
    printf 'DATABASE_PASSWORD=synthetic-not-a-secret\n' > "$r/$p"; git -C "$r" add -f -- "$p"
    commit "$loc"
    [[ $crc != 0 ]] && ok || bad "1: a staged $(printf %q "$p") is refused under $loc"
  done
  newrepo; printf 'x\n' > "$r/$(printf '\377')notes.txt"; git -C "$r" add -f -- "$(printf '\377')notes.txt"
  commit "$loc"
  [[ $crc == 0 ]] && ok || bad "1: control: a file that isn't an env file commits under $loc, whatever its bytes"
done

# ---- 5: a .env staged as a type change (a tracked symlink replaced by a real file)
newrepo
printf 'SYNTHETIC=\n' > "$r/.env.example"; ln -s .env.example "$r/.env"
git -C "$r" add -f -- .env .env.example; git -C "$r" commit -q --no-verify -m link
rm "$r/.env"; printf 'DATABASE_PASSWORD=synthetic-not-a-secret\n' > "$r/.env"; git -C "$r" add -f -- .env
st=$(git -C "$r" diff --cached --name-status)
commit C; out="staged: $st"$'\n'"$out"
[[ $st == T* && $crc != 0 ]] && ok || bad "5: a symlink .env replaced by a real file (staged as T) is refused"
has "5: the refusal names the file" ".env"

# ---- 4: a kit layer that sets a permissions or sandbox section to null
for sect in sandbox sandbox.filesystem sandbox.network permissions; do
  if_home "k4-$sect"
  K=$WORK/kit-k4-$sect
  if_kit "$K" web
  jq --arg p "$sect" 'setpath($p | split("."); null)' "$K/kit/settings.json" > "$K/kit/s.json" && mv "$K/kit/s.json" "$K/kit/settings.json"
  if_install "$K" --print-settings
  got=$(jq -c '.sandbox.enabled' <<<"$IF_OUT" 2>/dev/null || true)
  out="exit $rc; merged .sandbox.enabled: ${got:-?}"$'\n'"$IF_ERR"
  code "4: a kit layer's \"$sect\": null is refused" 1
  out=$IF_ERR; has "4: the error says the section is set to null" "set to null"
done
if_home k4-real
K=$WORK/kit-k4-real
if_kit "$K" web
jq '.sandbox = null' "$K/kit/settings.json" > "$K/kit/s.json" && mv "$K/kit/s.json" "$K/kit/settings.json"
if_install "$K"
code "4: a real install with a kit layer's \"sandbox\": null is refused" 1
[[ ! -e $HOME/.claude/settings.json ]] && ok || bad "4: and writes no settings"
# The user's own file may hold a null section: it is the older side, so the layers' sandbox stays whole.
if_home k4-user
K=$WORK/kit-k4-user
if_kit "$K" web
if_put "$HOME/.claude/settings.json" '{"sandbox": null, "permissions": null}'
if_install "$K" --print-settings
code "4: control: a user's own null sandbox and permissions still install" 0
jq -e '.sandbox.enabled == true' <<<"$IF_OUT" >/dev/null 2>&1 && ok || bad "4: control: and the merged sandbox.enabled is true"

# ---- 2: a KIT_NAME built from another key is refused in the check phase, before any write
if_home k2
K=$WORK/kit-k2
if_kit "$K" web 'KIT_NAME={{AGENT_PLANNER}}' 'AGENT_PLANNER=mock-ref-kit'
if_install "$K"
code "2: a KIT_NAME that names another key is refused" 1
has "2: the error names KIT_NAME" "KIT_NAME"
[[ ! -e $HOME/.claude/settings.json ]] && ok || bad "2: a refused install writes no settings"
if_home k2b
K=$WORK/kit-k2b
if_kit "$K" web 'KIT_NAME="mock-web-kit"'
if_install "$K"; code "2: control: a quoted KIT_NAME installs" 0
if_install "$K"; code "2: control: and reinstalls" 0

# ---- 3: release-check reads each hooks file's ids before its loop, and fails when there are none (static)
rc_sh=$CORE/tools/release-check.sh
out=$(grep -n 'done < <(' "$rc_sh"); [[ -z $out ]] && ok || bad "3: release-check has no loop fed by a process substitution"
out=$(grep -c 'no hook ids' "$rc_sh"); [[ $out == 2 ]] && ok || bad "3: release-check fails when either hooks file gives no ids"
finish
