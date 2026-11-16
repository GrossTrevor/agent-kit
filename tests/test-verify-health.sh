#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# kit-info health for the verify keys (core-verify T2: R19, R20). On copies of both mock kits in $WORK: exactly one
# FAIL line, and exit 1, for a VERIFY_STACKS or FORMATTERS entry that doesn't resolve to an executable (missing, not
# executable, a bare name that only the kit has), a SCAN_RULE_PACKS path that doesn't exist, and a
# CLIENT_EXPOSED_PREFIXES word that isn't ^[A-Z][A-Z0-9_]*$. No FAIL, and exit 0, when each is right: a bare name is
# $CORE_HOME/lib/stacks/<name>.sh, anything with a / is a path (@KIT@ and @CORE@ already filled in). kit-info takes
# CORE_HOME from its own location, so the bare-name cases run a scratch copy of the core whose lib/stacks holds the
# synthetic modules; the repo's own lib/stacks is never touched. Every case kit drops the mock's VERIFY_STACKS,
# VERIFY_GRAPHS and FORMATTERS lines (plan.md, "Pin the mock lines you depend on") and appends only what it needs.
# Both mocks as committed must still pass health. Runs outside any repo, so no repo or verify checks. Synthetic data.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"   # health's hook probes make their scratch directories here

# The mocks' REQUIRED_TOOLS only need to be on PATH; stub the ones this machine lacks.
for t in claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- A scratch core: the repo's files, plus two synthetic stack modules in its lib/stacks ------------------------
SC="$WORK/core"; mkdir -p "$SC" || exit 2
for d in bin lib hooks templates rules VERSION; do
  if [[ -e "$CORE/$d" ]]; then cp -R "$CORE/$d" "$SC/" || exit 2; fi
done
mkdir -p "$SC/lib/stacks" || exit 2
printf '#!/usr/bin/env bash\nexit 0\n' > "$SC/lib/stacks/demostack.sh"; chmod 755 "$SC/lib/stacks/demostack.sh"
printf '#!/usr/bin/env bash\nexit 0\n' > "$SC/lib/stacks/noexecstack.sh"; chmod 644 "$SC/lib/stacks/noexecstack.sh"
KI="$SC/bin/kit-info"

mkkit() {  # mkkit <name> <mock>: a copy of tests/mocks/<mock>/kit in $WORK/kits/<name>, verify lists dropped; prints its adapter.conf
  local d="$WORK/kits/$1"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit" "$d/kit" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/$2/kit/adapter.conf" > "$d/kit/adapter.conf" || return 2
  printf '#!/usr/bin/env bash\nexit 0\n' > "$d/kit/mod.sh"; chmod 755 "$d/kit/mod.sh"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$d/kit/noexec.sh"; chmod 644 "$d/kit/noexec.sh"
  printf 'rules: []\n' > "$d/kit/pack.yml"
  mkdir -p "$d/kit/packdir"; printf 'rules: []\n' > "$d/kit/packdir/one.yml"
  printf '%s\n' "$d/kit/adapter.conf"
}
n=0
health_with() {  # health_with <mock> [<adapter line>...]: a fresh case kit with those lines; health from the scratch core
  local a l
  n=$((n + 1))
  a=$(mkkit "c$n-$1" "$1") || exit 2
  shift
  for l in "$@"; do printf '%s\n' "$l" >> "$a"; done
  KIT_ADAPTER="$a" run "$KI" health
}
one_fail() {  # one_fail <label> <key> <entry>: exit 1, exactly one FAIL line, and it names the key and the entry
  local o=$out c f
  code "$1: health exits 1" 1
  c=$(grep -c '^FAIL' <<<"$o")
  if [[ "$c" == 1 ]]; then ok; else bad "$1: exactly one FAIL line (got $c)"; fi
  f=$(grep -m1 '^FAIL' <<<"$o")
  if grep -qF -- "$2" <<<"$f" && grep -qF -- "$3" <<<"$f"; then ok; else bad "$1: the FAIL line names $2 and '$3'"; fi
}
no_fail() {  # no_fail <label>: exit 0 and no FAIL line
  code "$1: health exits 0" 0
  hasnt "$1: no FAIL line" '^FAIL'
}
mkdir -p "$WORK/out"; cd "$WORK/out" || exit 2

for m in web workspace; do
  # ---- The mock as committed, with the repo's core and with the scratch one -------------------------------------
  KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" run "$CORE/bin/kit-info" health
  no_fail "$m mock as committed"
  KIT_ADAPTER="$CORE/tests/mocks/$m/kit/adapter.conf" run "$KI" health
  no_fail "$m mock as committed, scratch core"
  health_with "$m"
  no_fail "$m case kit with nothing added"

  # ---- VERIFY_STACKS ------------------------------------------------------------------------------------------
  health_with "$m" 'VERIFY_STACKS=nosuchstack'
  one_fail "$m: a bare VERIFY_STACKS name with no core module" VERIFY_STACKS nosuchstack
  health_with "$m" 'VERIFY_STACKS=@KIT@/kit/missing.sh'
  one_fail "$m: a VERIFY_STACKS path that doesn't exist" VERIFY_STACKS missing.sh
  health_with "$m" 'VERIFY_STACKS=noexecstack'
  one_fail "$m: a bare VERIFY_STACKS name whose core module isn't executable" VERIFY_STACKS noexecstack
  health_with "$m" 'VERIFY_STACKS=@KIT@/kit/noexec.sh'
  one_fail "$m: a VERIFY_STACKS path that isn't executable" VERIFY_STACKS noexec.sh
  health_with "$m" 'VERIFY_STACKS=mod'
  one_fail "$m: a bare name means the core's lib/stacks, never the kit's directory" VERIFY_STACKS mod
  health_with "$m" 'VERIFY_STACKS=demostack' 'VERIFY_STACKS=nosuchstack'
  one_fail "$m: one bad VERIFY_STACKS entry after a good one" VERIFY_STACKS nosuchstack

  health_with "$m" 'VERIFY_STACKS=demostack'
  no_fail "$m: a bare VERIFY_STACKS name of an executable core module"
  health_with "$m" 'VERIFY_STACKS=@KIT@/kit/mod.sh'
  no_fail "$m: a VERIFY_STACKS kit path to an executable module"
  health_with "$m" 'VERIFY_STACKS=@CORE@/lib/stacks/demostack.sh'
  no_fail "$m: a VERIFY_STACKS @CORE@ path to an executable module"

  # ---- FORMATTERS ---------------------------------------------------------------------------------------------
  health_with "$m" 'FORMATTERS=nosuchfmt'
  one_fail "$m: a bare FORMATTERS name with no core module" FORMATTERS nosuchfmt
  health_with "$m" 'FORMATTERS=@KIT@/kit/nofmt.sh'
  one_fail "$m: a FORMATTERS path that doesn't exist" FORMATTERS nofmt.sh
  health_with "$m" 'FORMATTERS=@KIT@/kit/noexec.sh'
  one_fail "$m: a FORMATTERS path that isn't executable" FORMATTERS noexec.sh

  health_with "$m" 'FORMATTERS=demostack'
  no_fail "$m: a bare FORMATTERS name of an executable core module"
  health_with "$m" 'FORMATTERS=@KIT@/kit/mod.sh'
  no_fail "$m: a FORMATTERS kit path to an executable module"

  # ---- SCAN_RULE_PACKS ----------------------------------------------------------------------------------------
  health_with "$m" 'SCAN_RULE_PACKS=@KIT@/kit/no-such-rules.yml'
  one_fail "$m: a SCAN_RULE_PACKS path that doesn't exist" SCAN_RULE_PACKS no-such-rules.yml

  health_with "$m" 'SCAN_RULE_PACKS=@KIT@/kit/pack.yml'
  no_fail "$m: a SCAN_RULE_PACKS file that exists"
  health_with "$m" 'SCAN_RULE_PACKS=@KIT@/kit/packdir'
  no_fail "$m: a SCAN_RULE_PACKS directory that exists"

  # ---- CLIENT_EXPOSED_PREFIXES --------------------------------------------------------------------------------
  health_with "$m" 'CLIENT_EXPOSED_PREFIXES=lowpub'
  one_fail "$m: a lower-case CLIENT_EXPOSED_PREFIXES word" CLIENT_EXPOSED_PREFIXES lowpub
  # R20's regex alone would let a trailing _ through; design.md (adapter keys) says the values are words without the
  # trailing underscore, and plan.md T2 lists it as a FAIL.
  health_with "$m" 'CLIENT_EXPOSED_PREFIXES=TRAILPUB_'
  one_fail "$m: a CLIENT_EXPOSED_PREFIXES word with a trailing _" CLIENT_EXPOSED_PREFIXES TRAILPUB_
  health_with "$m" 'CLIENT_EXPOSED_PREFIXES=SPACE PUB'
  one_fail "$m: a CLIENT_EXPOSED_PREFIXES word with a space inside" CLIENT_EXPOSED_PREFIXES 'SPACE PUB'
  health_with "$m" 'CLIENT_EXPOSED_PREFIXES=9PUB'
  one_fail "$m: a CLIENT_EXPOSED_PREFIXES word starting with a digit" CLIENT_EXPOSED_PREFIXES 9PUB

  health_with "$m" 'CLIENT_EXPOSED_PREFIXES=NEXT_PUBLIC' 'CLIENT_EXPOSED_PREFIXES=VITE' 'CLIENT_EXPOSED_PREFIXES=A1_B2'
  no_fail "$m: CLIENT_EXPOSED_PREFIXES words that match ^[A-Z][A-Z0-9_]*\$"

  # ---- Everything right at once -------------------------------------------------------------------------------
  health_with "$m" 'VERIFY_STACKS=demostack' 'VERIFY_STACKS=@KIT@/kit/mod.sh' 'FORMATTERS=demostack' \
    'FORMATTERS=@KIT@/kit/mod.sh' 'SCAN_RULE_PACKS=@KIT@/kit/pack.yml' 'SCAN_RULE_PACKS=@KIT@/kit/packdir' \
    'CLIENT_EXPOSED_PREFIXES=MOCKPUB' 'CLIENT_EXPOSED_PREFIXES=NEXT_PUBLIC'
  no_fail "$m: every verify key set right"
done

finish
