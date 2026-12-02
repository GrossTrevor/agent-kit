#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots review R1 (D-7 vs D-6, ADAPTER.md Layers): an empty `KEY=` on a repo-config file wins for a
# non-additive key (E2E_FRAMEWORK, D-7), but for an additive key (CLIENT_EXPOSED_PREFIXES, SCAN_RULE_PACKS) a higher
# layer adds and never removes, so an empty line adds nothing and the kit's list still shows. The slot reports what the
# consumers (lib/verify/scan.sh) use. The web mock's kit keeps its CLIENT_EXPOSED_PREFIXES and SCAN_RULE_PACKS lines.
# Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD CLIENT_EXPOSED_PREFIXES SCAN_RULE_PACKS KIT_DIR CORE_HOME
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"

K="$WORK/kit"
mkdir -p "$K" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$K/" || exit 2
A="$K/kit/adapter.conf"
printf '%s\n' 'E2E_FRAMEWORK=hurl' >> "$A"

mkrepo() {  # mkrepo <dir> [<line>...]
  local r=$1 l; shift
  new_git "$r" >/dev/null 2>&1 || exit 2; mkdir -p "$r/.kit"; : > "$r/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$r/.kit/mock.conf"; done
}
slot() { (cd "$1" && KIT_ADAPTER="$A" "$KI" slots "$2" 2>&1); }

n=0
for form in 'KEY=' 'KEY=""' "KEY=''" 'export KEY=' 'KEY= # nothing'; do
  for pair in CLIENT_EXPOSED_PREFIXES:client-prefixes SCAN_RULE_PACKS:scanner-rules; do
    key=${pair%%:*} id=${pair##*:}
    line=${form//KEY/$key}
    n=$((n + 1)); R="$WORK/r-$n"; mkrepo "$R" "$line"
    out=$(slot "$R" "$id")
    hasnt "$line: $id is not reported unfilled" 'unfilled'
    has "$line: $id still shows the kit's list" "^$id: filled"
  done
done
R="$WORK/r-client"; mkrepo "$R" 'CLIENT_EXPOSED_PREFIXES='
out=$(slot "$R" client-prefixes)
has "an empty client prefix line keeps the kit's MOCKPUB" 'MOCKPUB'
has "and says the kit supplied it" '\(kit\)'

# G-12 (capability-slots D-6 A): CLIENT_EXPOSED_PREFIXES reads the adapter only, so a non-empty repo value adds nothing
R="$WORK/r-add"; mkrepo "$R" 'CLIENT_EXPOSED_PREFIXES=SYNTHPUB'
out=$(slot "$R" client-prefixes)
hasnt "G-12: a repo value doesn't add SYNTHPUB" 'SYNTHPUB'
has "and the kit's MOCKPUB stays" 'MOCKPUB'

# D-7 stands for the non-additive key: an empty E2E_FRAMEWORK= still wins over the kit's default
R="$WORK/r-e2e"; mkrepo "$R" 'E2E_FRAMEWORK='
out=$(slot "$R" e2e)
has "an empty E2E_FRAMEWORK= leaves the e2e slot unfilled" 'unfilled'
R="$WORK/r-e2e-ctl"; mkrepo "$R" '# synthetic'
out=$(slot "$R" e2e)
has "without the line the kit's hurl fills it" 'hurl'
hasnt "and it is not unfilled" 'unfilled'

# ks_value itself: an additive key with an empty line resolves to the kit's value; a non-additive key's is empty
R="$WORK/r-fn"; mkrepo "$R" 'CLIENT_EXPOSED_PREFIXES=' 'E2E_FRAMEWORK='
out=$(cd "$R" && KIT_ADAPTER="$A" bash -c '. "$1/lib/adapter.sh"; . "$1/lib/common.sh"; . "$1/lib/slots.sh"
  ks_value "$PWD" CLIENT_EXPOSED_PREFIXES >/dev/null; printf "a=%s src=%s\n" "$KS_V" "$KS_SRC"
  ks_value "$PWD" E2E_FRAMEWORK >/dev/null; printf "n=%s src=%s\n" "$KS_V" "$KS_SRC"' _ "$CORE" 2>&1)
has "ks_value: the additive key resolves to the kit's list" '^a=.*MOCKPUB.* src=kit'
has "ks_value: the non-additive key is empty from the repo file" '^n= src=repo:'
finish
