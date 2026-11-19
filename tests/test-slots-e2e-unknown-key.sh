#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots D-4 (A): an unknown key in an e2e framework file fails E6 (design §4.5, §4.2's nine keys) with
# `e2e: framework file <path>: line <n>: unknown key <KEY>`, and the file is rejected whole like any other E6.
# Kits are built in $WORK from a copy of each mock's kit/, without its E2E lines, plus exactly what a case needs.
# kit-info and agent-verify run by path ("$CORE/bin/..."). Health runs with no kit root, as test-slots-kit-info.sh
# does; `slots e2e` runs in each mock's own root, and agent-verify e2e in the web mock's. Needs no git history.
# Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX VERIFY_STACKS VERIFY_GRAPHS FORMATTERS REQUIRE_TESTS CI
cd "$WORK" || exit 2
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"; AV="$CORE/bin/agent-verify"
DROP='^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS)='
HEALTH=(health --no-verify)

for t in git jq claude node make; do
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

mkkit() {  # mkkit <dir> <mock> [<line>...]: the mock's kit/ in <dir>, without its E2E lines, plus each <line>
  local d=$1 mock=$2 l; shift 2
  mkdir -p "$d/kit/e2e" || exit 2
  cp -R "$CORE/tests/mocks/$mock/kit/." "$d/kit/" || exit 2
  rm -f "$d"/kit/e2e/*.conf
  grep -vE "$DROP" "$CORE/tests/mocks/$mock/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}
fwfile() {  # fwfile <kitdir> <name> [<line>...]: <kitdir>/kit/e2e/<name>.conf
  local d=$1 n=$2; shift 2
  printf '%s\n' "$@" > "$d/kit/e2e/$n.conf"
}
mkroot() {
  new_git "$1" >/dev/null 2>&1 || exit 2
  mkdir -p "$1/.kit" "$1/.agent" || exit 2
  : > "$1/.kit/mock.conf"; : > "$1/.agent/mock.local.conf"
  printf '.agent/\n' >> "$1/.git/info/exclude"
  git -C "$1" add .kit/mock.conf; git -C "$1" commit -qm cfg >/dev/null
}
ki() {  # ki <dir> <adapter.conf> <args>...: kit-info by path; $out, $rc
  local d=$1 a=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" "$@" 2>&1 </dev/null); rc=$?
}
av() {  # av <dir> <adapter.conf> <args>...: agent-verify by path; $out, $rc
  local d=$1 a=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$AV" "$@" 2>&1 </dev/null); rc=$?
}
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }

GOOD=(LABEL=Okwright TOOL=okwright 'INSTALL=nothing to install' 'CMD=okwright run' 'FILES=e2e/*.ok'
  'EVIDENCE=^ok [1-9]' SURFACES=cli 'TESTS=one ok file a journey')
H="$WORK/scratch"; mkdir -p "$H"
R_WEB="$WORK/root-web"; mkroot "$R_WEB"
R_WS="$WORK/root-ws"; mkdir -p "$R_WS/.wskit" "$R_WS/src"; printf 'BASE_BRANCH=main\n' > "$R_WS/.wskit/kit.conf"

for mock in web workspace; do
  if [[ "$mock" == web ]]; then R=$R_WEB; else R=$R_WS; fi

  # Every bad spelling is rejected whole, naming the line (a comment and a blank line come first, then the nine).
  for bad_line in 'SURFACE=web' 'INSTAL=npm i x' 'EXTRA=1' 'A1_B=x'; do
    K="$WORK/k-$mock-${bad_line%%=*}"
    mkkit "$K" "$mock" 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' 'E2E_FRAMEWORK=okwright'
    fwfile "$K" okwright '# a comment' '' "${GOOD[@]}" "$bad_line"
    want="framework file $K/kit/e2e/okwright.conf: line $((${#GOOD[@]} + 3)): unknown key ${bad_line%%=*}"
    A="$K/kit/adapter.conf"
    ki "$H" "$A" "${HEALTH[@]}"
    code "$mock: health with '$bad_line' exits 1" 1
    hasf "$mock: health FAIL names the file, line and key for '$bad_line'" "$want"
    has "$mock: it is a FAIL slots line for '$bad_line'" '^FAIL slots .*unknown key'
    # The file is dropped whole: the slot is invalid, never a partial framework.
    ki "$R" "$A" slots e2e
    code "$mock: slots e2e with '$bad_line' exits 1" 1
    has "$mock: slots e2e is invalid for '$bad_line'" '^e2e: invalid'
    hasf "$mock: slots e2e gives the unknown-key message for '$bad_line'" "$want"
    hasnt "$mock: no partial load for '$bad_line'" '^e2e: filled'
    if [[ "$mock" == web ]]; then
      av "$R" "$A" e2e
      code "$mock: agent-verify e2e with '$bad_line' exits 1" 1
      has "$mock: agent-verify e2e FAILs for '$bad_line'" 'VERIFY e2e: FAIL.*unknown key'
    fi
  done

  # A lowercase key is not a KEY=value line at all: still E6, only the message differs.
  K="$WORK/k-$mock-lower"
  mkkit "$K" "$mock" 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e'
  fwfile "$K" okwright "${GOOD[@]}" 'surfaces=cli'
  ki "$H" "$K/kit/adapter.conf" "${HEALTH[@]}"
  code "$mock: health with a lowercase key exits 1" 1
  has "$mock: a lowercase key is an E6 FAIL" '^FAIL slots .*framework file .*okwright\.conf: line [0-9]+'

  # All nine keys, with comments and blank lines, still pass.
  K="$WORK/k-$mock-good"
  mkkit "$K" "$mock" 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' 'E2E_FRAMEWORK=okwright'
  fwfile "$K" okwright '# a comment' '' "${GOOD[@]}" '   # indented comment' 'SCRIPT=e2e/run.sh' ''
  ki "$H" "$K/kit/adapter.conf" "${HEALTH[@]}"
  code "$mock: a file with all nine keys passes health" 0
  hasnt "$mock: no FAIL for a good file" '^FAIL'
  ki "$R" "$K/kit/adapter.conf" slots e2e
  has "$mock: slots e2e is filled with a good file" '^e2e: filled okwright'

  # The mock as committed.
  ki "$H" "$CORE/tests/mocks/$mock/kit/adapter.conf" "${HEALTH[@]}"
  code "$mock: the mock as committed passes health" 0
  hasnt "$mock: the mock as committed has no FAIL" '^FAIL'
done

# The core's own framework files are valid.
K="$WORK/k-core"
mkkit "$K" web
rm -rf "$K/kit/e2e"; cp -R "$CORE/lib/slots/e2e" "$K/kit/e2e"
printf '%s\n' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' >> "$K/kit/adapter.conf"
ki "$H" "$K/kit/adapter.conf" "${HEALTH[@]}"
code "the core's own framework files pass health" 0
hasnt "the core's own framework files give no FAIL" '^FAIL'

finish
