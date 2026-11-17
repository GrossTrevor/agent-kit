#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # plan lines, step commands and stub bodies are literal text: nothing may expand
# The core's js stack module for fast and full (core-verify T7: R18, R21, R23; design.md "Stack modules" and "The
# core's js module"; ADAPTER.md "Stack modules and slots"). Mostly the module's verbs called directly, with AV_* set
# and cwd at a scratch git repo under $WORK, checking its plan lines; then two runs of the core's driver by path.
# npm, pnpm, yarn, bun, npx and bunx are stubs in $WORK/bin that log "<tool>\t<args>\t<cwd>" to $WORK/calls.log
# (`<pm> run <s>` runs the script's body with node_modules/.bin on PATH; install exits 1 while $WORK/npm-fail
# exists); tsc and eslint are stubs in the scratch repos' node_modules/.bin, logging the same way. Nothing reaches
# the network and no real package manager runs. Synthetic data only.
#
# The web kit's choices this pins (lib/vlib/js.sh, kept exactly, R21):
#   - detect: exit 1 without a package.json; else one line starting with the package manager: packageManager's name
#     (before "@"), else pnpm-lock.yaml -> pnpm, yarn.lock -> yarn, bun.lockb|bun.lock -> bun, else npm;
#   - plan fast|full: line 1 is "need\t<pm>". Then the install decision, before any other step:
#       node_modules present and $AV_STATE/deps-stamp equal to the deps fingerprint -> "note\tdependencies up to date";
#       else, node_modules absent in a linked worktree whose fingerprint equals AV_MAIN's -> node_modules linked from
#         AV_MAIN (a real dir; entries symlink to main's, relative links copied as they are, @scope dirs recursed,
#         .cache a real empty dir), for the root and every workspace package main has one for, the stamp written,
#         and "note\tlinked <n> node_modules director(y|ies) from <AV_MAIN> (same lockfile)"; fingerprints differing ->
#         "note\tworktree's package.json/lockfile differ from <AV_MAIN> — installing instead of linking";
#       else, npm, no stamp yet, no INSTALL_CMD, and node_modules/.package-lock.json matching package-lock.json
#         (optional and link entries left out) -> the stamp written and
#         "note\tinstalled node_modules already matches package-lock.json — kept, not reinstalled";
#       else "step\tinstall\tinstall dependencies (<cmd>)\t<dir>\t<command>", <cmd> being INSTALL_CMD, else
#         pnpm install --frozen-lockfile | yarn install --immutable (.yarnrc.yml) | yarn install --frozen-lockfile |
#         bun install --frozen-lockfile | npm ci (package-lock.json) | npm install. Its command runs without AV_* in
#         the environment (as the driver runs it), installs, and only on success writes the fingerprint to
#         $AV_STATE/deps-stamp (never .agent/deps-stamp). On failure it exits non-zero with "Install failed. If you
#         added or changed a dependency, update the lockfile with a plain <pm> install and commit it."
#     The deps fingerprint is js.sh's deps_fingerprint (fp below), run at the repo root.
#   - JS_FAST_CMD set: one "step\ttest\tJS fast: <cmd>\t.\t<cmd>", and in full with JS_FULL_CMD set one more,
#     "step\t<kind>\tJS full: <cmd>\t.\t<cmd>"; no per-package line;
#   - else per AV_TARGETS line "<dir>\t<why>", in order: "note\t<l>: <why>" unless why is "changed" or "all packages
#     (--all)"; typecheck ("typecheck (<l>)": the first of typecheck, type-check, check-types, tsc, run with
#     `<pm> run`; else with a tsconfig.json "typecheck (<l>: tsc --noEmit)", running tsc --noEmit -p . from
#     node_modules/.bin); "lint (<l>)" with a lint script; "unit tests (<l>)" (kind test) with test:unit, else test
#     unless it's npm's placeholder ("no test specified"), else "untested\t<l>\t<why>". In full, then "build (<l>)",
#     "property tests (<l>)" (test:property) and "mutation tests (<l>)" (test:mutation), each only when defined.
#     <l> is the dir, or the root's basename for ".". No target at all: "note\tno JS/TS package affected by this
#     change (use --all to check every package)";
#   - packages: "<dir>\t<name>" per ws-graph package; affected: ws-graph.mjs affected over AV_CHANGED, verbatim;
#   - lib/stacks/js/ws-graph.mjs is the web kit's lib/tools/ws-graph.mjs byte for byte;
#   - R18: bin/agent-verify and lib/verify/*.sh name no ws-graph, package.json or pyproject;
#   - the web mock as committed has VERIFY_STACKS=js, and health passes with a PASS line for that entry.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD
TAB=$'\t'
W=$(cd -P "$WORK" && pwd)
JS="$CORE/lib/stacks/js.sh"
WSG="$CORE/lib/stacks/js/ws-graph.mjs"
WSG_SHA=f2507fa2767d0f160d7960ecbb01fda90125106f9ccf42cd8e0fc3bb554d1d3d
AV="$CORE/bin/agent-verify"
CALLS="$W/calls.log"; : > "$CALLS"
PLACEHOLDER='echo \"Error: no test specified\" && exit 1'

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/npm" <<'EOF'
#!/usr/bin/env bash
here=$(cd "$(dirname "$0")/.." && pwd -P)
me=${0##*/}
printf '%s\t%s\t%s\n' "$me" "$*" "$(pwd -P)" >> "$here/calls.log"
binpath() { local d=$PWD p=""; while :; do [[ -d "$d/node_modules/.bin" ]] && p="$p${p:+:}$d/node_modules/.bin"; [[ "$d" == / ]] && break; d=$(dirname "$d"); done; printf '%s' "$p"; }
runbin() { while [[ "${1:-}" == -* ]]; do shift; done; [[ -n "${1:-}" ]] || exit 2; PATH="$(binpath):$PATH" exec "$@"; }
case $me in npx|bunx) runbin "$@" ;; esac
case ${1:-} in
  --version|-v) echo 9.9.9 ;;
  ci|install|i|add)
    if [[ -e "$here/npm-fail" ]]; then echo "$me stub: install failed (synthetic)"; exit 1; fi ;;
  run)
    body=$(jq -r --arg s "${2:-}" '.scripts[$s] // empty' package.json 2>/dev/null)
    [[ -n "$body" ]] || { echo "$me stub: no script ${2:-}"; exit 1; }
    PATH="$(binpath):$PATH" exec bash -c "$body" ;;
  exec) shift; runbin "$@" ;;
  *) : ;;
esac
exit 0
EOF
chmod +x "$WORK/bin/npm"
for t in pnpm yarn bun npx bunx; do cp -p "$WORK/bin/npm" "$WORK/bin/$t"; done

mkbin() {  # mkbin <dir>: <dir>/node_modules/.bin with the tsc and eslint stubs
  local t
  mkdir -p "$1/node_modules/.bin" || return 2
  for t in tsc eslint; do
    printf '#!/usr/bin/env bash\nprintf "%%s\\t%%s\\t%%s\\n" %s "$*" "$(pwd -P)" >> %q\necho "%s ok"\n' "$t" "$CALLS" "$t" \
      > "$1/node_modules/.bin/$t"
    chmod +x "$1/node_modules/.bin/$t"
  done
}

# ---- Repos and module calls ----------------------------------------------------------------------------------------
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # put <file> <text>
mkjs() {  # mkjs <name> <package.json>: a git repo (main) with that package.json, committed; prints its path
  local d="$W/$1"
  new_git "$d" main >/dev/null || return 2
  put "$d/.gitignore" $'node_modules/\n.agent/'
  put "$d/package.json" "$2"
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  printf '%s\n' "$d"
}
commit() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}"; }
fp() {  # fp <repo>: the web kit's deps_fingerprint (lib/vlib/js.sh), at the repo root
  (cd "$1" && git ls-files -co --exclude-standard -- 'package.json' '**/package.json' 'pnpm-lock.yaml' 'package-lock.json' 'yarn.lock' 'bun.lock' 'bun.lockb' 'pnpm-workspace.yaml' 2>/dev/null \
    | grep -v node_modules | sort | xargs -r sha256sum 2>/dev/null | sha256sum | cut -d' ' -f1)
}
JSENV=() JMAIN=""
jsv() {  # jsv <repo> <verb> [args]: the module there; stdout in $JO, stderr in $JE, exit in $rc
  local d=$1 mode=fast; shift
  [[ "${1:-}" == plan && -n "${2:-}" ]] && mode=$2
  mkdir -p "$d/.agent/verify/js"
  [[ -f "$W/targets" ]] || : > "$W/targets"
  [[ -f "$W/changed" ]] || : > "$W/changed"
  JO=$(cd "$d" && env AV_ROOT="$d" AV_MAIN="${JMAIN:-$d}" AV_MODE="$mode" AV_ALL=0 AV_STATE="$d/.agent/verify/js" \
    AV_CHANGED="$W/changed" AV_TARGETS="$W/targets" CORE_HOME="$CORE" KIT_DIR="$CORE/tests/mocks/web/kit" \
    ${JSENV[@]+"${JSENV[@]}"} "$JS" "$@" 2>"$W/js.err" </dev/null); rc=$?
  JE=$(cat "$W/js.err")
  out="exit $rc"$'\n'"$JO"$'\n'"stderr: $JE"
  if (( SHOW )); then printf '\n$ (%s) js.sh %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
targets() { if (( $# )); then printf '%s\n' "$@" > "$W/targets"; else : > "$W/targets"; fi; }  # targets "<dir>\t<why>"...
changed() { if (( $# )); then printf '%s\n' "$@" > "$W/changed"; else : > "$W/changed"; fi; }
labels() {  # labels <kind>: the labels of $JO's step lines of that kind, in order, "|"-joined
  printf '%s\n' "$JO" | awk -F'\t' -v k="$1" '$1=="step" && $2==k {print $3}' | paste -sd'|' -
}
other_steps() { printf '%s\n' "$JO" | awk -F'\t' '$1=="step" && $2!="install"'; }   # step lines but the install
stepline() { printf '%s\n' "$JO" | awk -F'\t' -v l="$1" '$1=="step" && $3==l' | head -n1; }
kinds() { printf '%s\n' "$JO" | cut -f1 | sort -u | paste -sd' ' -; }
line_is() { if grep -qxF -- "$2" <<<"$JO"; then ok; else bad "$1 (wanted the line '${2//$TAB/\\t}')"; fi; }
no_line() { if grep -qF -- "$2" <<<"$JO"; then bad "$1 (must not print '${2//$TAB/\\t}')"; else ok; fi; }
SO="" SRC=0
runstep() {  # runstep <repo> <label>: runs that plan step as the driver would (bash -c in <repo>/<dir>, no AV_*)
  local line dir cmd
  line=$(stepline "$2")
  if [[ -z "$line" ]]; then SO="(no step '$2')"; SRC=99; return 0; fi
  IFS=$'\t' read -r _ _ _ dir cmd <<<"$line"
  SO=$(cd "$1/$dir" && env -u AV_ROOT -u AV_MAIN -u AV_MODE -u AV_ALL -u AV_STATE -u AV_CHANGED -u AV_TARGETS \
    bash -c "$cmd" 2>&1 </dev/null); SRC=$?
  return 0
}
called() {  # called <label> <tool> <args> <cwd>: calls.log has that call
  if grep -qxF -- "$2$TAB$3$TAB$4" "$CALLS"; then ok
  else out="wanted: $2 $3 (in $4)"$'\n'"step output: $SO"$'\n'"calls:"$'\n'"$(cat "$CALLS")"; bad "$1"; fi
}
ran() {  # ran <repo> <label> <tool> <args> <cwd>: the step ran, passed, and made that call
  : > "$CALLS"; runstep "$1" "$2"
  if [[ "$SRC" == 0 ]]; then ok; else out="exit $SRC"$'\n'"$SO"; bad "step '$2' passes when run"; fi
  called "step '$2' runs $3 $4" "$3" "$4" "$5"
}
no_file() { if [[ -e "$2" ]]; then out="(found $2)"; bad "$1"; else ok; fi; }
stamp_is() {  # stamp_is <label> <repo>: $AV_STATE/deps-stamp holds the fingerprint
  local s=""; [[ -f "$2/.agent/verify/js/deps-stamp" ]] && s=$(cat "$2/.agent/verify/js/deps-stamp")
  eq "$1" "$s" "$(fp "$2")"
}

# =================================================================================================================
# Static: the moved graph, the module, R18, the web mock
if [[ -f "$WSG" ]]; then
  eq "ws-graph.mjs is the web kit's, byte for byte" "$(sha256sum "$WSG" | cut -d' ' -f1)" "$WSG_SHA"
else out=""; bad "lib/stacks/js/ws-graph.mjs exists"; fi
if [[ -x "$WSG" ]]; then ok; else out=""; bad "lib/stacks/js/ws-graph.mjs is executable"; fi
if [[ -f "$JS" && -x "$JS" ]]; then ok; else out=""; bad "lib/stacks/js.sh exists and is executable"; fi
hits=$(grep -nE 'ws-graph|package\.json|pyproject' "$CORE/bin/agent-verify" "$CORE"/lib/verify/*.sh)
if [[ -z "$hits" ]]; then ok; else out=$hits; bad "R18: the driver names no ws-graph, package.json or pyproject"; fi
conf=$(cat "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock's adapter.conf has one VERIFY_STACKS line, VERIFY_STACKS=js" \
  "$(grep -E '^VERIFY_STACKS=' <<<"$conf" | paste -sd' ' -)" "VERIFY_STACKS=js"
mkdir -p "$WORK/out"
(cd "$WORK/out" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/bin/kit-info" health > "$W/health.out" 2>&1)
rc=$?; out=$(cat "$W/health.out")
code "web mock as committed: health exits 0" 0
hasnt "web mock as committed: no FAIL line" '^FAIL'
has "web mock as committed: a PASS line for VERIFY_STACKS entry js" '^PASS.*VERIFY_STACKS entry js: .*/lib/stacks/js\.sh'

if ! command -v node >/dev/null 2>&1; then
  echo "# node isn't on PATH: JS module cases NOT RUN"
  finish; exit $?
fi

# =================================================================================================================
# detect and the package manager
NOPKG="$W/nopkg"; new_git "$NOPKG" main >/dev/null
jsv "$NOPKG" detect
code "detect: no package.json: exit 1" 1

pm_case() {  # pm_case <label> <repo> <pm> <install cmd>
  local first
  jsv "$2" detect
  code "$1: detect exits 0" 0
  first=$(head -n1 <<<"$JO")
  if [[ "$first" =~ ^$3([^[:alnum:]]|$) ]]; then ok; else bad "$1: detect says $3"; fi
  targets; jsv "$2" plan fast
  code "$1: plan fast exits 0" 0
  eq "$1: plan's first line is need $3" "$(head -n1 <<<"$JO")" "need$TAB$3"
  eq "$1: the install step" "$(labels install)" "install dependencies ($4)"
}
R=$(mkjs pm-declared '{"name":"pm-declared","packageManager":"pnpm@9.1.0"}'); put "$R/package-lock.json" '{"lockfileVersion":3}'; commit "$R"
pm_case "packageManager pnpm beats package-lock.json" "$R" pnpm "pnpm install --frozen-lockfile"
R=$(mkjs pm-declared-yarn '{"name":"pm-dy","packageManager":"yarn@4.1.0"}'); put "$R/pnpm-lock.yaml" "lockfileVersion: '9.0'"; commit "$R"
pm_case "packageManager yarn beats pnpm-lock.yaml" "$R" yarn "yarn install --frozen-lockfile"
R=$(mkjs pm-pnpm '{"name":"pm-pnpm"}'); put "$R/pnpm-lock.yaml" "lockfileVersion: '9.0'"; commit "$R"
pm_case "pnpm-lock.yaml" "$R" pnpm "pnpm install --frozen-lockfile"
R=$(mkjs pm-yarn '{"name":"pm-yarn"}'); put "$R/yarn.lock" "# synthetic"; commit "$R"
pm_case "yarn.lock" "$R" yarn "yarn install --frozen-lockfile"
put "$R/.yarnrc.yml" "nodeLinker: node-modules"; commit "$R"
pm_case "yarn.lock with .yarnrc.yml" "$R" yarn "yarn install --immutable"
R=$(mkjs pm-bun '{"name":"pm-bun"}'); put "$R/bun.lock" "{}"; commit "$R"
pm_case "bun.lock" "$R" bun "bun install --frozen-lockfile"
R=$(mkjs pm-bunb '{"name":"pm-bunb"}'); put "$R/bun.lockb" "synthetic"; commit "$R"
pm_case "bun.lockb" "$R" bun "bun install --frozen-lockfile"
R=$(mkjs pm-npm '{"name":"pm-npm"}'); put "$R/package-lock.json" '{"lockfileVersion":3}'; commit "$R"
pm_case "package-lock.json" "$R" npm "npm ci"
R=$(mkjs pm-none '{"name":"pm-none"}')
pm_case "no lockfile" "$R" npm "npm install"
line_is "no target: the no-package note" "note${TAB}no JS/TS package affected by this change (use --all to check every package)"

# =================================================================================================================
# The install decision (npm, package-lock.json)
LOCK='{"name":"inst","version":"1.0.0","lockfileVersion":3,"requires":true,"packages":{"":{"name":"inst","version":"1.0.0"},"node_modules/left-pad":{"version":"1.3.0"},"node_modules/fsevents":{"version":"2.3.3","optional":true}}}'
HAVE_OK='{"name":"inst","lockfileVersion":3,"packages":{"node_modules/left-pad":{"version":"1.3.0"}}}'
HAVE_OLD='{"name":"inst","lockfileVersion":3,"packages":{"node_modules/left-pad":{"version":"1.2.0"}}}'
I=$(mkjs inst '{"name":"inst","version":"1.0.0"}'); put "$I/package-lock.json" "$LOCK"; commit "$I"
ST="$I/.agent/verify/js/deps-stamp"
targets
jsv "$I" plan fast
eq "no node_modules: an install step" "$(labels install)" "install dependencies (npm ci)"
mkbin "$I"
jsv "$I" plan fast
eq "node_modules, no stamp, no hidden lockfile: an install step" "$(labels install)" "install dependencies (npm ci)"
no_line "no stamp: not up to date" "dependencies up to date"
ran "$I" "install dependencies (npm ci)" npm ci "$I"
stamp_is "the install step records the fingerprint in \$AV_STATE/deps-stamp" "$I"
no_file "the old .agent/deps-stamp isn't written" "$I/.agent/deps-stamp"
jsv "$I" plan fast
line_is "stamp current: up to date" "note${TAB}dependencies up to date"
eq "stamp current: no install step" "$(labels install)" ""
put "$I/node_modules/.package-lock.json" "$HAVE_OK"
put "$I/package.json" '{"name":"inst","version":"1.0.1"}'
jsv "$I" plan fast
eq "package.json changed since the stamp: an install step (even with the tree matching)" "$(labels install)" "install dependencies (npm ci)"
no_line "stale stamp: no kept-tree note" "already matches package-lock.json"
git -C "$I" checkout -q -- package.json
rm -f "$ST"
jsv "$I" plan fast
line_is "no stamp, tree matching the lock: kept" "note${TAB}installed node_modules already matches package-lock.json — kept, not reinstalled"
eq "tree matching the lock: no install step" "$(labels install)" ""
stamp_is "tree matching the lock: the stamp is written" "$I"
rm -f "$ST"
JSENV=("INSTALL_CMD=npm ci --ignore-scripts")
jsv "$I" plan fast
eq "INSTALL_CMD: an install step under its name, no kept tree" "$(labels install)" "install dependencies (npm ci --ignore-scripts)"
JSENV=()
put "$I/node_modules/.package-lock.json" "$HAVE_OLD"
jsv "$I" plan fast
eq "tree not matching the lock: an install step" "$(labels install)" "install dependencies (npm ci)"
: > "$W/npm-fail"
runstep "$I" "install dependencies (npm ci)"
if [[ "$SRC" != 0 ]]; then ok; else out=$SO; bad "a failing install fails its step"; fi
out=$SO; has "a failing install says how to fix it" "Install failed\. If you added or changed a dependency, update the lockfile with a plain npm install and commit it\."
no_file "a failing install writes no stamp" "$ST"
rm -f "$W/npm-fail"

# =================================================================================================================
# Linking node_modules from the main checkout in a linked worktree
M=$(mkjs lmain '{"name":"lmain","private":true,"workspaces":["pkgs/*"]}')
put "$M/pkgs/a/package.json" '{"name":"a","version":"1.0.0"}'
put "$M/package-lock.json" '{"name":"lmain","lockfileVersion":3,"packages":{}}'
commit "$M"
mkdir -p "$M/node_modules/left-pad" "$M/node_modules/.cache/x" "$M/node_modules/@scope/util" "$M/pkgs/a/node_modules/dep-a"
put "$M/node_modules/left-pad/index.js" "module.exports = 1"
put "$M/node_modules/.cache/x/junk" "cache"
ln -s ../pkgs/a "$M/node_modules/a"
WT="$W/lwt"; git -C "$M" worktree add -q -b lwt "$WT" 2>/dev/null
JMAIN=$M; targets
jsv "$WT" plan fast
code "linked worktree: plan exits 0" 0
line_is "linked worktree: the link note" "note${TAB}linked 2 node_modules directories from $M (same lockfile)"
eq "linked worktree: no install step" "$(labels install)" ""
if [[ -d "$WT/node_modules" && ! -L "$WT/node_modules" ]]; then ok; else bad "node_modules is a real directory"; fi
eq "a package links to main's" "$(readlink "$WT/node_modules/left-pad" 2>/dev/null)" "$M/node_modules/left-pad"
eq "a relative link is copied as it is" "$(readlink "$WT/node_modules/a" 2>/dev/null)" "../pkgs/a"
if [[ -d "$WT/node_modules/.cache" && ! -L "$WT/node_modules/.cache" && -z "$(ls -A "$WT/node_modules/.cache" 2>/dev/null)" ]]; then ok
else bad ".cache is a real, empty directory"; fi
if [[ -d "$WT/node_modules/@scope" && ! -L "$WT/node_modules/@scope" ]]; then ok; else bad "@scope is a real directory"; fi
eq "a scoped package links to main's" "$(readlink "$WT/node_modules/@scope/util" 2>/dev/null)" "$M/node_modules/@scope/util"
eq "a workspace package's node_modules is linked too" "$(readlink "$WT/pkgs/a/node_modules/dep-a" 2>/dev/null)" "$M/pkgs/a/node_modules/dep-a"
stamp_is "linked: the stamp is written" "$WT"
WT2="$W/lwt2"; git -C "$M" worktree add -q -b lwt2 "$WT2" 2>/dev/null
put "$M/package-lock.json" '{"name":"lmain","lockfileVersion":3,"packages":{"node_modules/x":{"version":"2.0.0"}}}'
jsv "$WT2" plan fast
line_is "lockfiles differ: the note" "note${TAB}worktree's package.json/lockfile differ from $M — installing instead of linking"
eq "lockfiles differ: an install step" "$(labels install)" "install dependencies (npm ci)"
no_file "lockfiles differ: nothing linked" "$WT2/node_modules"
JMAIN=""

# =================================================================================================================
# Script choice, per target (npm workspaces)
S=$(mkjs scr '{"name":"scr","private":true,"workspaces":["pkgs/*"]}')
pj() { jq -cn --arg n "$1" "$2"; }   # pj <name> <jq object of scripts>: a package.json
put "$S/pkgs/a/package.json" "$(pj a '{name:$n,scripts:{typecheck:"tsc -b","type-check":"x","lint":"eslint .","test:unit":"echo \"Tests: 1 passed\"","test":"x"}}')"
put "$S/pkgs/b/package.json" "$(pj b '{name:$n,scripts:{"type-check":"tsc -b","tsc":"x","test":"echo \"Tests: 1 passed\""}}')"
put "$S/pkgs/c/package.json" "$(pj c "{name:\$n,scripts:{\"check-types\":\"tsc -b\",\"tsc\":\"x\",\"test\":\"$PLACEHOLDER\"}}")"
put "$S/pkgs/d/package.json" "$(pj d '{name:$n,scripts:{tsc:"tsc -b"}}')"
put "$S/pkgs/e/package.json" "$(pj e '{name:$n}')"; put "$S/pkgs/e/tsconfig.json" '{}'
put "$S/pkgs/f/package.json" "$(pj f '{name:$n}')"
put "$S/pkgs/g/package.json" "$(pj g "{name:\$n,scripts:{\"test:unit\":\"echo \\\"Tests: 1 passed\\\"\",\"test\":\"$PLACEHOLDER\"}}")"
put "$S/pkgs/h/package.json" "$(pj h '{name:$n,scripts:{build:"echo built","test:property":"echo \"Tests: 1 passed\"","test:mutation":"echo mutants","test":"echo \"Tests: 1 passed\""}}')"
commit "$S"; mkbin "$S"
targets "pkgs/a${TAB}changed" "pkgs/b${TAB}depends on a" "pkgs/c${TAB}root config changed (tsconfig.base.json)" \
  "pkgs/d${TAB}changed" "pkgs/e${TAB}all packages (--all)" "pkgs/f${TAB}changed" "pkgs/g${TAB}changed" "pkgs/h${TAB}changed"
jsv "$S" plan fast
code "scripts: plan fast exits 0" 0
eq "scripts: line 1 is need npm" "$(head -n1 <<<"$JO")" "need${TAB}npm"
eq "typecheck: first of typecheck|type-check|check-types|tsc, else tsc --noEmit with a tsconfig" "$(labels typecheck)" \
  "typecheck (pkgs/a)|typecheck (pkgs/b)|typecheck (pkgs/c)|typecheck (pkgs/d)|typecheck (pkgs/e: tsc --noEmit)"
eq "lint: only where a lint script is" "$(labels lint)" "lint (pkgs/a)"
eq "unit tests: test:unit, else test unless npm's placeholder" "$(labels test)" \
  "unit tests (pkgs/a)|unit tests (pkgs/b)|unit tests (pkgs/g)|unit tests (pkgs/h)"
eq "untested: no test script, or npm's placeholder" \
  "$(printf '%s\n' "$JO" | awk -F'\t' '$1=="untested" && $3!="" {print $2}' | paste -sd' ' -)" "pkgs/c pkgs/d pkgs/e pkgs/f"
eq "fast: no build, property or mutation steps" "$(labels build)$(labels property)$(labels mutation)" ""
line_is "a dependent's reason is a note" "note${TAB}pkgs/b: depends on a"
line_is "a root-config reason is a note" "note${TAB}pkgs/c: root config changed (tsconfig.base.json)"
no_line "no note for 'changed'" "note${TAB}pkgs/a:"
no_line "no note for 'all packages (--all)'" "note${TAB}pkgs/e:"
eq "fast: only these line kinds" "$(kinds)" "need note step untested"
eq "pkgs/a's order: typecheck, lint, unit tests" \
  "$(printf '%s\n' "$JO" | awk -F'\t' '$1=="step" && $3 ~ /pkgs\/a/ {print $3}' | paste -sd'|' -)" \
  "typecheck (pkgs/a)|lint (pkgs/a)|unit tests (pkgs/a)"
ran "$S" "typecheck (pkgs/a)" npm "run typecheck" "$S/pkgs/a"
ran "$S" "typecheck (pkgs/b)" npm "run type-check" "$S/pkgs/b"
ran "$S" "typecheck (pkgs/c)" npm "run check-types" "$S/pkgs/c"
ran "$S" "typecheck (pkgs/d)" npm "run tsc" "$S/pkgs/d"
ran "$S" "typecheck (pkgs/e: tsc --noEmit)" tsc "--noEmit -p ." "$S/pkgs/e"
ran "$S" "lint (pkgs/a)" npm "run lint" "$S/pkgs/a"
called "the lint script runs eslint from node_modules/.bin" eslint "." "$S/pkgs/a"
ran "$S" "unit tests (pkgs/a)" npm "run test:unit" "$S/pkgs/a"
ran "$S" "unit tests (pkgs/b)" npm "run test" "$S/pkgs/b"
ran "$S" "unit tests (pkgs/g)" npm "run test:unit" "$S/pkgs/g"
jsv "$S" plan full
code "scripts: plan full exits 0" 0
eq "full: build where defined" "$(labels build)" "build (pkgs/h)"
eq "full: property tests where defined" "$(labels property)" "property tests (pkgs/h)"
eq "full: mutation tests where defined" "$(labels mutation)" "mutation tests (pkgs/h)"
eq "full keeps fast's typechecks" "$(labels typecheck)" \
  "typecheck (pkgs/a)|typecheck (pkgs/b)|typecheck (pkgs/c)|typecheck (pkgs/d)|typecheck (pkgs/e: tsc --noEmit)"
eq "full: pkgs/h's order" "$(printf '%s\n' "$JO" | awk -F'\t' '$1=="step" && $3 ~ /pkgs\/h/ {print $3}' | paste -sd'|' -)" \
  "unit tests (pkgs/h)|build (pkgs/h)|property tests (pkgs/h)|mutation tests (pkgs/h)"
ran "$S" "build (pkgs/h)" npm "run build" "$S/pkgs/h"
ran "$S" "property tests (pkgs/h)" npm "run test:property" "$S/pkgs/h"
ran "$S" "mutation tests (pkgs/h)" npm "run test:mutation" "$S/pkgs/h"

# JS_FAST_CMD and JS_FULL_CMD replace the per-package steps
FC='echo "js fast: 1 passed"'; FL='echo js-full-ran'
JSENV=("JS_FAST_CMD=$FC" "JS_FULL_CMD=$FL")
jsv "$S" plan fast
eq "JS_FAST_CMD: fast's only step besides the install" "$(other_steps)" "step${TAB}suite${TAB}JS fast: $FC${TAB}.${TAB}$FC"
eq "JS_FAST_CMD: no untested line" "$(printf '%s\n' "$JO" | awk -F'\t' '$1=="untested"')" ""
eq "JS_FAST_CMD: still need npm first" "$(head -n1 <<<"$JO")" "need${TAB}npm"
jsv "$S" plan full
eq "JS_FULL_CMD: full adds one step" "$(other_steps | wc -l | tr -d ' ')" 2
eq "JS_FULL_CMD: the fast step first" "$(other_steps | head -n1)" "step${TAB}suite${TAB}JS fast: $FC${TAB}.${TAB}$FC"
fl=$(other_steps | sed -n 2p)
if [[ "$fl" =~ ^step$TAB(install|typecheck|lint|test|property|build|mutation|e2e|extra)${TAB}JS\ full:\ "$FL"$TAB\.$TAB"$FL"$ ]]; then ok
else out="got: $fl"; bad "JS_FULL_CMD: step <kind> 'JS full: <cmd>' in . running <cmd>"; fi
JSENV=()

# =================================================================================================================
# packages and affected: ws-graph's dependents and root-config triggers
G=$(mkjs gr '{"name":"gr","private":true,"workspaces":["pkgs/*"]}')
put "$G/pkgs/shared/package.json" '{"name":"shared"}'
put "$G/pkgs/app/package.json" '{"name":"app","dependencies":{"shared":"*"}}'
put "$G/pkgs/web/package.json" '{"name":"web","devDependencies":{"app":"*"}}'
put "$G/pkgs/other/package.json" '{"name":"other"}'
commit "$G"
srt() { printf '%s\n' "$JO" | sed '/^$/d' | sort | paste -sd'|' -; }
jsv "$G" packages
code "packages exits 0" 0
eq "packages: <dir>\\t<name> per package" "$(srt)" "pkgs/app${TAB}app|pkgs/other${TAB}other|pkgs/shared${TAB}shared|pkgs/web${TAB}web"
changed pkgs/shared/src/x.ts
jsv "$G" affected
code "affected exits 0" 0
eq "affected: a change and its dependents, transitively" "$(srt)" \
  "pkgs/app${TAB}depends on shared|pkgs/shared${TAB}changed|pkgs/web${TAB}depends on app"
changed tsconfig.base.json
jsv "$G" affected
eq "affected: a root config file triggers every package" "$(srt)" \
  "pkgs/app${TAB}root config changed (tsconfig.base.json)|pkgs/other${TAB}root config changed (tsconfig.base.json)|pkgs/shared${TAB}root config changed (tsconfig.base.json)|pkgs/web${TAB}root config changed (tsconfig.base.json)"
changed pkgs/other/a.ts docs/notes.md
jsv "$G" affected
eq "affected: an owned file; a non-trigger root file adds nothing" "$(srt)" "pkgs/other${TAB}changed"
changed README.md
jsv "$G" affected
code "affected: nothing affected exits 0" 0
eq "affected: nothing affected prints nothing" "$(srt)" ""

# =================================================================================================================
# One package at the root, then the driver end to end
O=$(mkjs solo '{"name":"solo","version":"1.0.0","scripts":{"typecheck":"tsc --noEmit","lint":"eslint .","test":"echo \"Tests: 1 passed\""}}')
put "$O/package-lock.json" '{"name":"solo","lockfileVersion":3,"packages":{"":{"name":"solo"}}}'
mkdir -p "$O/.kit"; : > "$O/.kit/mock.conf"
commit "$O"; mkbin "$O"
jsv "$O" packages
eq "one root package: packages" "$(srt)" ".${TAB}solo"
changed src/index.ts
jsv "$O" affected
eq "one root package: any change affects ." "$(srt)" ".${TAB}changed"
targets ".${TAB}changed"
jsv "$O" plan fast
eq "the root package is labelled by the repo's name" "$(labels typecheck)|$(labels lint)|$(labels test)" \
  "typecheck (solo)|lint (solo)|unit tests (solo)"
rm -rf "$O/.agent"

KD="$W/kits/e2e/kit"; mkdir -p "$KD"; cp -R "$CORE/tests/mocks/web/kit/." "$KD/"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$KD/adapter.conf"
printf 'VERIFY_STACKS=js\n' >> "$KD/adapter.conf"
put "$O/src/index.ts" "export const n = 1;"
av() {  # av <args>: the core's driver in the solo repo; output in $out, exit in $rc
  : > "$CALLS"
  out=$(cd "$O" && KIT_ADAPTER="$KD/adapter.conf" "$AV" "$@" 2>&1 </dev/null); rc=$?
  out=$(sed -E $'s/\033\\[[0-9;]*m//g' <<<"$out")   # without colour codes
  if (( SHOW )); then printf '\n$ agent-verify %s\n%s\n' "$*" "$out"; fi
  return 0
}
av fast
code "driver, VERIFY_STACKS=js: fast passes" 0
has "driver: the summary says PASS" '^VERIFY fast: PASS'
dout=$out
called "driver: the first run installs" npm ci "$O"
called "driver: typecheck ran" tsc "--noEmit" "$O"
called "driver: lint ran" eslint "." "$O"
called "driver: unit tests ran" npm "run test" "$O"
out=$dout
stamp_is "driver: the deps stamp is in .agent/verify/js/" "$O"
no_file "driver: no .agent/deps-stamp" "$O/.agent/deps-stamp"
av fast
code "driver, second run: passes" 0
has "driver, second run: dependencies up to date" 'dependencies up to date'
if grep -qE "^npm${TAB}ci" "$CALLS"; then out=$(cat "$CALLS"); bad "driver, second run: no reinstall"; else ok; fi

finish
