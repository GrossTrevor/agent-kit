#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# capability-slots review R2 (design 6.1, FILES are "space-separated globs (globstar)"): a `[...]` bracket class in a
# framework's FILES glob matches as bash globstar matches it, in `kit-info slots suggest e2e`, `slots brief e2e` and
# `agent-verify e2e`: the class passes through (ranges, [:digit:], a leading `!` or `^` negates), a negated class never
# matches `/`, and an unterminated `[` is a literal. A kit framework with FILES=e2e/**/*.[jt]s and e2e/login.ts runs
# its suite; a file the class excludes (e2e/login.py) does not count. The three-level walk bound is not touched.
# Kits are $WORK copies of the web mock's kit/ minus its E2E lines. Synthetic data only. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX SKIP AGENT_VERIFY_SKIP REQUIRE_TESTS KIT_DIR CORE_HOME VERIFY_STACKS
WORK=$(cd "$WORK" && pwd -P)
export GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"
AV="$CORE/bin/agent-verify"

K="$WORK/kit"
mkdir -p "$K/kit/e2e" "$WORK/bin" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "$K/kit/" || exit 2
grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' \
  "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/kit/adapter.conf" || exit 2
printf '%s\n' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' >> "$K/kit/adapter.conf"
rm -f "$K/kit/e2e/"*.conf
A="$K/kit/adapter.conf"
fwconf() {  # fwconf <name> <FILES glob>
  printf 'LABEL=Kit %s\nTOOL=%s\nCMD=%s run\nFILES=%s\nEVIDENCE=^%s: [1-9][0-9]* passed\nSURFACES=cli\nTESTS=%s files\n' \
    "$1" "$1" "$1" "$2" "$1" "$1" > "$K/kit/e2e/$1.conf"
  printf '#!/usr/bin/env bash\necho "%s: 1 passed"\n' "$1" > "$WORK/bin/$1"; chmod +x "$WORK/bin/$1"
}
fwconf kitjt 'e2e/**/*.[jt]s'
fwconf kitneg 'neg/*.[!jt]s'
fwconf kitcar 'car/*.[^jt]s'
fwconf kitdig 'dig/t[[:digit:]].spec'
fwconf kitrng 'rng/f[a-c].ts'
fwconf kitsl 'sl[!a]x.cs'
fwconf kitodd 'odd/[a.ts'
export PATH="$WORK/bin:$PATH"

mkrepo() {  # mkrepo <dir> [<config line>...]
  local r=$1 l; shift
  mkdir -p "$r/.kit"; git -C "$r" init -q -b main
  git -C "$r" config user.email t@example.invalid; git -C "$r" config user.name t
  : > "$r/.kit/mock.conf"; for l in "$@"; do printf '%s\n' "$l" >> "$r/.kit/mock.conf"; done
  git -C "$r" add -A; git -C "$r" commit -qm init; git -C "$r" checkout -q -b feature
}
put() { mkdir -p "${1%/*}"; printf 'synthetic\n' > "$1"; }
sug() { (cd "$1" && KIT_ADAPTER="$A" "$KI" slots suggest e2e 2>&1); }
brf() { (cd "$1" && KIT_ADAPTER="$A" "$KI" slots brief e2e 2>&1); }
avr() { (cd "$1" && KIT_ADAPTER="$A" "$AV" e2e 2>&1 </dev/null) | sed $'s/\033\\[[0-9;]*m//g'; }
glob_has() {  # glob_has <dir> <glob>: bash globstar finds a file for the glob in the dir (0), or not (1)
  local r; r=$(cd "$1" && shopt -s globstar nullglob && for f in $2; do printf '%s\n' "$f"; done)
  [[ -n "$r" ]]
}
# case <label> <framework> <glob> <file> <expect>: the file alone in a repo; suggest and the brief agree with bash
case_() {
  local label=$1 fw=$2 glob=$3 file=$4 want=$5 R s
  R="$WORK/c-$label"; mkrepo "$R"; put "$R/$file"
  if glob_has "$R" "$glob"; then s=yes; else s=no; fi
  eq "$label: bash globstar says $want for $glob" "$s" "$want"
  out=$(sug "$R")
  if [[ "$want" == yes ]]; then has "$label: suggest picks $fw" "^$fw high"; else hasnt "$label: suggest does not pick $fw" "^$fw "; fi
  out=$(brf "$R"); file=${file//[/\\[}
  if [[ "$want" == yes ]]; then has "$label: the brief lists $file" "$file"; else hasnt "$label: the brief lists no $file" "tests: .*$file"; fi
}

case_ jt-ts kitjt 'e2e/**/*.[jt]s' e2e/login.ts yes
case_ jt-js kitjt 'e2e/**/*.[jt]s' e2e/a/b/login.js yes
case_ jt-py kitjt 'e2e/**/*.[jt]s' e2e/login.py no
case_ jt-cs kitjt 'e2e/**/*.[jt]s' e2e/login.cs no
case_ neg-cs kitneg 'neg/*.[!jt]s' neg/a.cs yes
case_ neg-ts kitneg 'neg/*.[!jt]s' neg/a.ts no
case_ car-cs kitcar 'car/*.[^jt]s' car/a.cs yes
case_ car-js kitcar 'car/*.[^jt]s' car/a.js no
case_ dig-1 kitdig 'dig/t[[:digit:]].spec' dig/t7.spec yes
case_ dig-x kitdig 'dig/t[[:digit:]].spec' dig/tx.spec no
case_ rng-b kitrng 'rng/f[a-c].ts' rng/fb.ts yes
case_ rng-d kitrng 'rng/f[a-c].ts' rng/fd.ts no
case_ odd kitodd 'odd/[a.ts' 'odd/[a.ts' yes
# a negated class never matches `/`: sl[!a]x.cs is not sl/x.cs
R="$WORK/c-slash"; mkrepo "$R"; put "$R/sl/x.cs"
if glob_has "$R" 'sl[!a]x.cs'; then s=yes; else s=no; fi
eq "a negated class and a slash: bash globstar says no" "$s" "no"
out=$(sug "$R"); hasnt "a negated class never matches a slash: suggest does not pick kitsl" '^kitsl '

# agent-verify e2e: FILES=e2e/**/*.[jt]s with e2e/login.ts runs the suite
R="$WORK/av1"; mkrepo "$R" 'BASE_BRANCH=main' 'E2E_FRAMEWORK=kitjt'; put "$R/e2e/login.ts"
out=$(avr "$R")
hasnt "agent-verify e2e: no 'no e2e tests here' warning" 'no e2e tests here'
hasnt "agent-verify e2e: not 'nothing to check'" 'nothing to check'
has "agent-verify e2e: the framework's command ran" 'PASS \([0-9]+ steps?\)'
R="$WORK/av2"; mkrepo "$R" 'BASE_BRANCH=main' 'E2E_FRAMEWORK=kitjt'; put "$R/e2e/login.py"
out=$(avr "$R")
has "agent-verify e2e: only e2e/login.py: still no e2e tests here" 'no e2e tests here'
has "agent-verify e2e: and nothing to check" 'nothing to check'
finish
