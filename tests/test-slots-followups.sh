#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold the package-manager stub's own lines, which must not expand here
# core-0-6-2 T19 (R20, design §5 G-13): one repro case, plus its control, for each of the capability-slots follow-ups
# 2 to 5 (docs/proposals/capability-slots-followups.md). A repro that fails today means the follow-up reproduces.
#   item 2: ksf_fw_match (lib/slots/surface.sh) expands a framework's FILES globs unquoted, against the current
#           directory. A path in the repo must match the glob whatever files the cwd holds: called directly with the
#           cwd elsewhere, and through `kit-info slots suggest e2e` run from a subdirectory that holds its own match.
#   item 3: ksf_glob_match with a positive bracket class holding `/`: `x[a/]y` never matches `x/y`, as with a shell
#           glob (bash's own expansion is the oracle, as in tests/test-slot-files-glob-class.sh).
#   item 4: `agent-verify e2e` with a framework that exists only as a package script (SCRIPT, no CMD) and no stack
#           module planning e2e: the repo's package script runs, rather than "no e2e tests here".
#   item 5: android/app/src/main/AndroidManifest.xml (depth 5) together with ios/*.xcodeproj is a mobile signal:
#           capability-slots design §6.1 lists exactly that path, though its walk reads files to depth 4 only.
# Slot values come from the adapter only (scratch copies of the web mock's kit), never the environment or the repo
# config, so the cases hold before and after T18 makes four slot keys adapter-only. Repos live under lib.sh's HOME.
# Synthetic data only. Needs no git history. SHOW=1 prints each run.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset E2E_FRAMEWORK E2E_FRAMEWORK_DIRS E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE E2E_FILTER EXTRA_FAST_CMD \
  TEST_EVIDENCE_REGEX SKIP AGENT_VERIFY_SKIP REQUIRE_TESTS KIT_DIR CORE_HOME VERIFY_STACKS VERIFY_GRAPHS FORMATTERS \
  SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES
WORK=$(cd "$WORK" && pwd -P)
HOME=$(cd "$HOME" && pwd -P)
export HOME GIT_CEILING_DIRECTORIES="$WORK" TMPDIR="$WORK"
cd "$WORK" || exit 2
KI="$CORE/bin/kit-info"
AV="$CORE/bin/agent-verify"
REPOS="$HOME/repos"
mkdir -p "$REPOS" "$WORK/bin" || exit 2

# ---- Kits: the web mock's kit/ without its E2E and stack lines, its e2e dir emptied, plus each case's lines ---------
mkkit() {  # mkkit <dir> [<adapter line>...]: the kit at <dir>/kit; its adapter adds @KIT@/kit/e2e and each line
  local d=$1 l; shift
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/web/kit" "$d/" || exit 2
  rm -f "$d/kit/e2e/"*.conf
  grep -vE '^(E2E_FRAMEWORK|E2E_FRAMEWORK_DIRS|VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' \
    "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/kit/adapter.conf" || exit 2
  printf '%s\n' 'E2E_FRAMEWORK_DIRS=@KIT@/kit/e2e' >> "$d/kit/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}
fwconf() {  # fwconf <kitdir> <name> <line>...: the kit's framework file <name>.conf
  local d=$1/kit/e2e n=$2; shift 2
  mkdir -p "$d" || exit 2
  printf '%s\n' "$@" > "$d/$n.conf" || exit 2
}
mkrepo() {  # mkrepo <dir> [<repo config line>...]: a git repo with the web mock's marker, on a feature branch
  local r=$1 l; shift
  mkdir -p "$r/.kit" || exit 2
  git -C "$r" init -q -b main || exit 2
  : > "$r/.kit/mock.conf"; for l in "$@"; do printf '%s\n' "$l" >> "$r/.kit/mock.conf"; done
  git -C "$r" add .kit/mock.conf || exit 2
  git -C "$r" commit -qm init || exit 2
  git -C "$r" checkout -q -b feature || exit 2
}
put() { mkdir -p "${1%/*}" || exit 2; printf 'synthetic\n' > "$1" || exit 2; }
shown() { if (( SHOW )); then printf '\n$ %s\n%s\n' "$1" "$2" >&2; fi; printf '%s\n' "$2"; }
sug() {  # sug <kitdir> <cwd>: kit-info slots suggest e2e, run in <cwd>
  shown "(in $2) kit-info slots suggest e2e" "$(cd "$2" && KIT_ADAPTER="$1/kit/adapter.conf" "$KI" slots suggest e2e 2>&1)"
}
avr() {  # avr <kitdir> <cwd>: agent-verify e2e, run in <cwd>, colours stripped
  shown "(in $2) agent-verify e2e" \
    "$( (cd "$2" && KIT_ADAPTER="$1/kit/adapter.conf" "$AV" e2e 2>&1 </dev/null) | sed $'s/\033\\[[0-9;]*m//g')"
}
glob_has() {  # glob_has <dir> <glob>: bash globstar finds a file for the glob in the dir (0), or not (1)
  local r; r=$(cd "$1" && shopt -s globstar nullglob && for f in $2; do [[ -e "$f" ]] && printf '%s\n' "$f"; done)
  [[ -n "$r" ]]
}
probe() {  # probe <kitdir> <cwd> <function> <arg>...: yes or no, from the function with the kit loaded and the cwd at <cwd>
  local kit=$1 dir=$2; shift 2
  (
    export KIT_ADAPTER="$kit/kit/adapter.conf"
    # shellcheck source=../lib/adapter.sh
    . "$CORE/lib/adapter.sh" || exit 2
    # shellcheck source=../lib/common.sh
    . "$CORE/lib/common.sh" || exit 2
    # shellcheck source=../lib/slots.sh
    . "$CORE/lib/slots.sh" || exit 2
    # shellcheck source=../lib/slots/e2e.sh
    . "$CORE/lib/slots/e2e.sh" || exit 2
    # shellcheck source=../lib/slots/surface.sh
    . "$CORE/lib/slots/surface.sh" || exit 2
    ks__fw_load || exit 2
    cd "$dir" || exit 2
    if "$@"; then echo yes; else echo no; fi
  ) 2>&1
}

# ---- Item 2: FILES globs read against the repo's paths, not the cwd's files ------------------------------------------
K2="$WORK/k2"; mkkit "$K2"
fwconf "$K2" okfw 'LABEL=Okfw' 'CMD=okfw run' 'FILES=e2e/*.ok' 'EVIDENCE=^ok [1-9]' 'SURFACES=cli' 'TESTS=one ok file a journey'
ELSE="$WORK/elsewhere"; put "$ELSE/e2e/zz-cwd.ok"   # the cwd holds a file the glob matches
EMPTY="$WORK/empty"; mkdir -p "$EMPTY" || exit 2    # the cwd holds nothing the glob matches
out=$(probe "$K2" "$EMPTY" ksf_fw_match okfw e2e/login.ok)
eq "item 2 control: cwd without a match: e2e/login.ok matches e2e/*.ok" "$out" yes
out=$(probe "$K2" "$EMPTY" ksf_fw_match okfw lib/login.ok)
eq "item 2 control: cwd without a match: lib/login.ok doesn't match e2e/*.ok" "$out" no
out=$(probe "$K2" "$ELSE" ksf_fw_match okfw lib/login.ok)
eq "item 2 control: a cwd match doesn't make lib/login.ok match e2e/*.ok" "$out" no
out=$(probe "$K2" "$ELSE" ksf_fw_match okfw e2e/zz-cwd.ok)
eq "item 2 control: cwd with a match: the same name still matches" "$out" yes
out=$(probe "$K2" "$ELSE" ksf_fw_match okfw e2e/login.ok)
eq "item 2 repro: cwd elsewhere holding e2e/zz-cwd.ok: e2e/login.ok still matches e2e/*.ok" "$out" yes

# Through kit-info: the repo's e2e/login.ok is its only existing test; run from the root and from a subdirectory that
# holds its own e2e/zz-sub.ok (a path the glob doesn't match from the root: sub/e2e/zz-sub.ok).
R="$REPOS/item2"; mkrepo "$R"; put "$R/e2e/login.ok"; put "$R/sub/e2e/zz-sub.ok"
out=$(sug "$K2" "$R")
has "item 2 control: suggest from the root counts e2e/login.ok" '^okfw high '
out=$(sug "$K2" "$R/sub")
has "item 2 repro: suggest from a subdirectory with its own match still counts e2e/login.ok" '^okfw high '

# ---- Item 3: a positive bracket class never matches `/` -------------------------------------------------------------
K3="$WORK/k3"; mkkit "$K3"
fwconf "$K3" slfw 'LABEL=Slfw' 'CMD=slfw run' 'FILES=x[a/]y' 'EVIDENCE=^ok [1-9]' 'SURFACES=cli' 'TESTS=one file a journey'
fwconf "$K3" abfw 'LABEL=Abfw' 'CMD=abfw run' 'FILES=p[ab]q' 'EVIDENCE=^ok [1-9]' 'SURFACES=cli' 'TESTS=one file a journey'
G="$WORK/g3"; put "$G/x/y"
if glob_has "$G" 'x[a/]y'; then s=yes; else s=no; fi
eq "item 3 oracle: bash globstar finds no x/y for x[a/]y" "$s" no
out=$(probe "$K3" "$EMPTY" ksf_glob_match p/q 'p[!a]q')
eq "item 3 control: a negated class doesn't match /: p/q isn't p[!a]q" "$out" no
out=$(probe "$K3" "$EMPTY" ksf_glob_match paq 'p[ab]q')
eq "item 3 control: paq matches p[ab]q" "$out" yes
out=$(probe "$K3" "$EMPTY" ksf_glob_match x/y 'x[a/]y')
eq "item 3 repro: x/y doesn't match x[a/]y" "$out" no
R="$REPOS/item3"; mkrepo "$R"; put "$R/x/y"; put "$R/paq"
out=$(sug "$K3" "$R")
has "item 3 control: suggest counts paq for abfw" '^abfw '
hasnt "item 3 repro: suggest doesn't pick slfw for x/y" '^slfw '
has "item 3 repro: suggest sees abfw's tests only (x/y isn't slfw's), so high" '^abfw high '

# ---- Item 4: a framework that exists only as a package script --------------------------------------------------------
# Package-manager stubs: `<pm> run <script>` (or `<pm> <script>` for yarn, pnpm and bun) runs package.json's script in
# the cwd and logs the call; anything else logs and exits 0.
PMLOG="$WORK/pm-calls.log"
printf '%s\n' '#!/usr/bin/env bash' \
  "printf '%s %s\\n' \"\${0##*/}\" \"\$*\" >> $(printf '%q' "$PMLOG")" \
  's=""; case ${1:-} in run | run-script) s=${2:-} ;; install | i | ci | exec | x | dlx | --*) exit 0 ;; *) s=${1:-} ;; esac' \
  '[[ -n "$s" && -f package.json ]] || exit 0' \
  'cmd=$(jq -r --arg k "$s" '"'"'.scripts[$k] // empty'"'"' package.json) || exit 2' \
  '[[ -n "$cmd" ]] || { echo "missing script: $s" >&2; exit 1; }' \
  'exec bash -c "$cmd"' > "$WORK/bin/npm" || exit 2
chmod +x "$WORK/bin/npm" || exit 2
for t in pnpm yarn bun; do cp -p "$WORK/bin/npm" "$WORK/bin/$t" || exit 2; done
printf '%s\n' '#!/usr/bin/env bash' ': > smoke-ran' 'echo "smoke: 1 passed"' > "$WORK/bin/smoke-run" || exit 2
chmod +x "$WORK/bin/smoke-run" || exit 2
SMOKE_FW=('LABEL=Smoke' 'SCRIPT=e2e:smoke' 'EVIDENCE=^smoke: [1-9]' 'SURFACES=web-ui' 'TESTS=one smoke journey a test')
PKG='{"name":"item4","private":true,"scripts":{"e2e:smoke":"touch smoke-ran && echo \"smoke: 1 passed\""}}'
K4="$WORK/k4"; mkkit "$K4" 'E2E_FRAMEWORK=smoke' 'VERIFY_STACKS=js'
fwconf "$K4" smoke "${SMOKE_FW[@]}"
K4C="$WORK/k4c"; mkkit "$K4C" 'E2E_FRAMEWORK=smokecmd'
fwconf "$K4C" smokecmd 'LABEL=Smoke cmd' 'CMD=smoke-run' 'EVIDENCE=^smoke: [1-9]' 'SURFACES=web-ui' 'TESTS=one smoke journey a test'

R="$REPOS/item4-cmd"; mkrepo "$R" 'BASE_BRANCH=main'
out=$(avr "$K4C" "$R")
hasnt "item 4 control: no 'no e2e tests here' warning" 'no e2e tests here'
has "item 4 control: the framework's command ran" 'PASS \([0-9]+ steps?\)'
if [[ -f "$R/smoke-ran" ]]; then s=yes; else s=no; fi
eq "item 4 control: a framework with a CMD runs it" "$s" yes

R="$REPOS/item4-noscript"; mkrepo "$R" 'BASE_BRANCH=main'
printf '%s\n' '{"name":"item4","private":true,"scripts":{"build":"true"}}' > "$R/package.json"
out=$(avr "$K4" "$R")
has "item 4 control: script-only framework, no such script in package.json: no e2e tests here" 'no e2e tests here'
if [[ -f "$R/smoke-ran" ]]; then s=yes; else s=no; fi
eq "item 4 control: and nothing runs" "$s" no

R="$REPOS/item4"; mkrepo "$R" 'BASE_BRANCH=main'
printf '%s\n' "$PKG" > "$R/package.json"
out=$(avr "$K4" "$R")
hasnt "item 4 repro: script-only framework with e2e:smoke in package.json: no 'no e2e tests here' warning" \
  'no e2e tests here'
hasnt "item 4 repro: not 'nothing to check'" 'nothing to check'
has "item 4 repro: a step ran" 'PASS \([0-9]+ steps?\)'
if [[ -f "$R/smoke-ran" ]]; then s=yes; else s=no; fi
eq "item 4 repro: the package script e2e:smoke ran" "$s" yes

# ---- Item 5: AndroidManifest at depth 5 together with ios/*.xcodeproj ----------------------------------------------
K5="$WORK/k5"; mkkit "$K5"   # no kit frameworks: the core's four (maestro among them)
MANI=android/app/src/main/AndroidManifest.xml
R="$REPOS/item5-pubspec"; mkrepo "$R"; put "$R/pubspec.yaml"
out=$(sug "$K5" "$R")
has "item 5 control: pubspec.yaml is mobile" '^maestro medium mobile$'
R="$REPOS/item5-android-only"; mkrepo "$R"; put "$R/$MANI"
out=$(sug "$K5" "$R")
hasnt "item 5 control: the manifest without ios/*.xcodeproj isn't mobile" 'mobile'
R="$REPOS/item5-ios-only"; mkrepo "$R"; put "$R/ios/Synth.xcodeproj/project.pbxproj"
out=$(sug "$K5" "$R")
hasnt "item 5 control: ios/*.xcodeproj without the manifest isn't mobile" 'mobile'
R="$REPOS/item5"; mkrepo "$R"; put "$R/$MANI"; put "$R/ios/Synth.xcodeproj/project.pbxproj"
out=$(sug "$K5" "$R")
has "item 5 repro: $MANI with ios/Synth.xcodeproj is mobile" '^maestro medium mobile$'

finish
