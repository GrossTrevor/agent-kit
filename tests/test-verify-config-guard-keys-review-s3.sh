#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the scratch step's literal text: nothing in them may expand here
# release-0-4-0, S3 review finding 2 (R4, R5): a guard key counts as inherited only when agent-verify's own
# environment held a non-empty value, as cfg_get and av_load_config read it. PROTECTED_TESTS= (set, empty) in the
# environment must not hand the step the repo config's value. A non-empty environment value still reaches the step.
# Scratch copy of tests/mocks/web under $WORK, its stack lines dropped; the driver runs by path. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK"
unset PROTECTED_TESTS BASE_BRANCH SPECS_DIR LOCAL_DB_HOSTS AV_GUARD_INHERITED EXTRA_FAST_CMD SKIP AGENT_VERIFY_SKIP \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX E2E_CMD CI
AV="$CORE/bin/agent-verify"
for t in claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

mkdir -p "$WORK/k"; cp -R "$CORE/tests/mocks/web/kit" "$WORK/k/kit"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_KIT_MODES)=' "$CORE/tests/mocks/web/kit/adapter.conf" \
  > "$WORK/k/kit/adapter.conf"
export KIT_ADAPTER="$WORK/k/kit/adapter.conf"

STEP="$WORK/step.sh"
printf '%s\n' '#!/usr/bin/env bash' 'echo "PROTECTED_TESTS=${PROTECTED_TESTS-<unset>}" > "$1"' 'echo "step: 1 passed"' > "$STEP"
chmod 755 "$STEP"

new_git "$WORK/outer" trunk
mkdir -p "$WORK/outer/.kit"
printf '%s\n' 'PROTECTED_TESTS=checks/*' 'BASE_BRANCH=trunk' "EXTRA_FAST_CMD=$STEP $WORK/seen.txt" > "$WORK/outer/.kit/mock.conf"
git -C "$WORK/outer" add -A; git -C "$WORK/outer" commit -qm cfg

seen() {  # seen <label> <want> <env words...>: the step's PROTECTED_TESTS under that environment
  local label=$1 want=$2; shift 2
  rm -f "$WORK/seen.txt"
  out=$(cd "$WORK/outer" && env "$@" "$AV" fast --all 2>&1 </dev/null); rc=$?
  eq "$label" "$(cat "$WORK/seen.txt" 2>/dev/null)" "$want"
}

seen "no key in the environment: the step gets none" "PROTECTED_TESTS=<unset>" A_UNRELATED=1
seen "PROTECTED_TESTS= (set, empty): the step doesn't get the config's value" "PROTECTED_TESTS=<unset>" PROTECTED_TESTS=
seen "PROTECTED_TESTS=env/* in the environment: the step gets it" "PROTECTED_TESTS=env/*" PROTECTED_TESTS='env/*'

finish
