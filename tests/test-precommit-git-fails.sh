#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # the git stub's body is single-quoted on purpose
# shellcheck disable=SC2034  # "out" is read by the harness's has/hasnt/code helpers
# templates/repo/pre-commit fails closed when git can't list the staged files (follow-up to S4c review fix C3: a failing
# git in a process substitution used to go unnoticed, so the hook carried on to gitleaks or exited 0). Also checks that
# C3's NUL handling still refuses staged env files under paths git would C-quote. PRECOMMIT=<file> points the test at
# another copy of the hook (already rendered or not). Stubs first on PATH; throwaway dirs; no network; synthetic data.
# New file: the earlier tests are locked.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PRECOMMIT=${PRECOMMIT:-$CORE/templates/repo/pre-commit}
REALGIT=$(command -v git)
S=$WORK/pc; mkdir -p "$S/gl" "$S/failgit"
# gitleaks stub: records that it ran, then succeeds ("git --help" included).
printf '#!/usr/bin/env bash\necho called >> "%s/gl-called"\nexit 0\n' "$S" > "$S/gl/gitleaks"
# git stub: "diff" fails with 128, everything else is the real git.
printf '#!/usr/bin/env bash\n[[ "${1:-}" == diff ]] && exit 128\nexec "%s" "$@"\n' "$REALGIT" > "$S/failgit/git"
chmod 755 "$S/gl/gitleaks" "$S/failgit/git"
# A system bin without gitleaks (a real one may sit in /usr/bin) and without git (the stub supplies it).
mkdir -p "$S/nogl"
for f in /usr/bin/* /bin/*; do
  case ${f##*/} in gitleaks|git) continue ;; esac
  [[ -e $S/nogl/${f##*/} ]] || ln -s "$f" "$S/nogl/${f##*/}"
done

KIT_ADAPTER=$CORE/tests/mocks/web/kit/adapter.conf "$CORE/bin/kit-info" render "$PRECOMMIT" "$S/hook" ||
  { out="render failed"; bad "setup renders the pre-commit hook"; }
sed -i 's|__CONFIG_ENV_FILES__|cfg/keep.env|' "$S/hook"

n=0
stage() {  # stage <path>: a fresh repo with <path> staged; sets R
  R=$S/repo-$((n += 1))
  new_git "$R"
  mkdir -p "$R/$(dirname -- "$1")"
  printf 'DATABASE_PASSWORD=synthetic-not-a-secret\n' > "$R/$1"
  "$REALGIT" -C "$R" add -f -- "$1"
}
hook() {  # hook <PATH value>: run the hook in $R; sets rc and out
  out=$(cd "$R" && PATH="$1" bash "$S/hook" 2>&1); rc=$?
}

# (1) git diff failing: non-zero, nothing claiming success, gitleaks never called
for variant in with without; do
  stage "ok-$variant.txt"
  rm -f "$S/gl-called"
  if [[ $variant == with ]]; then p="$S/failgit:$S/gl:$S/nogl"; else p="$S/failgit:$S/nogl"; fi
  hook "$p"
  [[ $rc != 0 ]] && ok || bad "git diff failing ($variant gitleaks on PATH) exits non-zero"
  hasnt "git diff failing ($variant gitleaks) claims no success or skip" "skipping|not installed"
  [[ ! -e $S/gl-called ]] && ok || bad "git diff failing ($variant gitleaks) never reaches gitleaks"
done

# (2) C3 still holds: staged env files under paths git would C-quote are refused, gitleaks not reached
for path in "caf$(printf '\303\251')/.env" 'a"b/.env'; do
  stage "$path"
  rm -f "$S/gl-called"
  hook "$S/gl:/usr/bin:/bin"
  [[ $rc != 0 ]] && ok || bad "a staged $path is refused"
  has "a staged $path is named in the refusal" "refusing to commit"
  [[ ! -e $S/gl-called ]] && ok || bad "a staged $path is refused before gitleaks"
done

# (3) a clean staged file passes through to gitleaks
stage "clean.txt"
rm -f "$S/gl-called"
hook "$S/gl:/usr/bin:/bin"
code "a clean staged file passes" 0
[[ -e $S/gl-called ]] && ok || bad "a clean staged file reaches gitleaks"

finish
