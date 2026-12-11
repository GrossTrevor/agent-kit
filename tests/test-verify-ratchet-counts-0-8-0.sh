#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies and package scripts are literal text: nothing may expand
# The core's js and py modules' `counts` verb (core-0-8-0-ratchet T2, tasks.md T1: R1, R2, R3, R4, R15's verb row;
# design.md §3; plan.md "Needs attention" 8 and 9). The modules are called directly, as the driver's av_call runs them:
# cwd the scratch repo's root, AV_ROOT, AV_MAIN, AV_MODE, AV_ALL, AV_STATE, CORE_HOME and KIT_DIR set, every other AV_*
# unset, stdin /dev/null.
# PATH is $WORK/bin (the stubs) ahead of a copy of the caller's PATH with every uv, ruff, eslint, tsc, vue-tsc, npx,
# npm, pnpm, yarn, bun and bunx taken out; the py cases that want uv put $WORK/uvbin first. Stubs:
#   - npm (`run <script> [-- args]` runs the script's body with bash) and npx (drops its leading --options, then runs
#     the rest) log "<tool>\t<args>\t<physical cwd>" to $WORK/calls.log;
#   - eslint, tsc, vue-tsc and ruff (one stub; copies also sit in each js repo's node_modules/.bin) log the same line,
#     then answer from $WORK/ctl/<tool>.<out|err|exit>. eslint answers its .out only when asked for JSON (`--format
#     json`, `--format=json`, `-f json`) and ruff only for `--output-format json`; otherwise both print text that
#     isn't JSON;
#   - uv (in $WORK/uvbin) logs its arguments to $WORK/uv.log and, for `run [--options] <cmd...>`, runs <cmd...>.
# Fixture output only: no real tool, no network. Synthetic data only.
#
# What this pins:
#   - `counts <lint|typecheck> <dir>` prints one "<file>\t<count>" line per file with at least one finding, <file>
#     relative to the repo root (never "./"), and "-\t<count>" for findings naming no file; exit 0 when it counted
#     (no findings: nothing printed), 2 when the tool failed, 3 when it can't count. Any other kind: 3.
#   - js lint (R2): only a `lint` script that is a single eslint command, with no &&, ||, ;, |, $(, backquote, < or >
#     and no -f, --format, -o or --output-file; eslint runs in the package with the script's own arguments, asked
#     for JSON; every message (errors, warnings, fatal) of every file counts, suppressedMessages don't, files with
#     none are left out. eslint's exit 0 and 1 count; 2, or output that isn't a JSON array, is a failure (2). Any
#     other script, or none: 3, and eslint never runs.
#   - js typecheck (R3): the script first_script would pick (typecheck, type-check, check-types, tsc), else the
#     module's own `tsc --noEmit -p .` when there's a tsconfig.json. It must be `tsc --noEmit` with at most `-p` or
#     `--project <x>`; tsc runs in the package with `--noEmit`, `--pretty false` and that project. Each
#     "<file>(<line>,<col>): error TS" line counts for <file>, each "error TS" line at the start of a line for "-";
#     indented continuation lines don't count. tsc exit 1 or 2 with at least one such line counts; exit 0 with none
#     is nothing; exit 1 or 2 with nothing parseable, or any other status: 2. tsc -b, --watch, other flags, shell
#     operators, plain `tsc`, vue-tsc, or no typecheck at all: 3, and tsc never runs.
#   - py lint (R4): `ruff check --output-format json .` in the project directory, through `uv run --quiet` exactly
#     when the plan's step would (uv on PATH here); findings per filename made root-relative from either the logical
#     AV_ROOT or its physical path, rows for the same file merged. ruff exit 0 or 1 counts; any other, or output that
#     isn't a JSON array: 2. py typecheck (pyright, mypy, or none): 3, and ruff never runs.
#   - Both modules' header verb lists name `counts`, and ADAPTER.md's verb table has one `counts` row.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE LC_ALL=C
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE AV_SECTION KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD \
  INSTALL_CMD ESLINT_USE_FLAT_CONFIG VIRTUAL_ENV UV_PROJECT_ENVIRONMENT VENDORED_PATHS FORMATTERS
TAB=$'\t'
W=$(cd -P "$WORK" && pwd)
JS="$CORE/lib/stacks/js.sh"
PY="$CORE/lib/stacks/py.sh"
CALLS="$W/calls.log"; : > "$CALLS"
UVLOG="$W/uv.log"; : > "$UVLOG"
STRIPPED=" uv ruff eslint tsc vue-tsc npx npm pnpm yarn bun bunx "

# ---- PATH without the real tools -----------------------------------------------------------------------------------
CLEAN="" i=0
IFS=: read -r -a pdirs <<<"$PATH"
for d in "${pdirs[@]}"; do
  [[ -n "$d" && -d "$d" ]] || continue
  [[ "$d" == "$WORK/bin" || "$d" == "$W/bin" ]] && continue
  hit=0
  for t in $STRIPPED; do [[ -e "$d/$t" || -L "$d/$t" ]] && hit=1; done
  if (( hit )); then
    i=$((i + 1)); m="$W/clean/$i"; mkdir -p "$m"
    names=$(find "$d" -mindepth 1 -maxdepth 1 -printf '%f\n') || { echo "can't list $d" >&2; exit 2; }
    [[ -n "$names" ]] || { echo "listing $d printed nothing" >&2; exit 2; }
    while IFS= read -r n; do
      [[ -n "$n" && " $STRIPPED " != *" $n "* ]] || continue
      ln -s "$d/$n" "$m/$n"
    done <<<"$names"
    d=$m
  fi
  CLEAN+="${CLEAN:+:}$d"
done
TP="$W/bin:$CLEAN"
TPU="$W/uvbin:$TP"

# ---- Stubs ---------------------------------------------------------------------------------------------------------
mkdir -p "$W/ctl" "$W/uvbin"
sed "s|@W@|$W|g" > "$W/bin/npm" <<'EOF'
#!/usr/bin/env bash
printf 'npm\t%s\t%s\n' "$*" "$(pwd -P)" >> @W@/calls.log
[[ "${1:-}" == run ]] || exit 0
body=$(jq -r --arg s "${2:-}" '.scripts[$s] // empty' package.json 2>/dev/null)
[[ -n "$body" ]] || { echo "npm stub: no script ${2:-}" >&2; exit 1; }
shift 2
[[ "${1:-}" == -- ]] && shift
extra=""; (( $# )) && printf -v extra ' %q' "$@"
exec bash -c "$body$extra"
EOF
sed "s|@W@|$W|g" > "$W/bin/npx" <<'EOF'
#!/usr/bin/env bash
printf 'npx\t%s\t%s\n' "$*" "$(pwd -P)" >> @W@/calls.log
while [[ "${1:-}" == -* ]]; do shift; done
(( $# )) || exit 1
exec "$@"
EOF
sed "s|@W@|$W|g" > "$W/bin/eslint" <<'EOF'
#!/usr/bin/env bash
me=${0##*/}
ctl=@W@/ctl
printf '%s\t%s\t%s\n' "$me" "$*" "$(pwd -P)" >> @W@/calls.log
json=0 prev=""
for a in "$@"; do
  case $me in
    eslint) [[ "$a" == --format=json || ( "$a" == json && ( "$prev" == --format || "$prev" == -f ) ) ]] && json=1 ;;
    ruff) [[ "$a" == --output-format=json || ( "$a" == json && "$prev" == --output-format ) ]] && json=1 ;;
    *) json=1 ;;
  esac
  prev=$a
done
if [[ -f "$ctl/$me.out" ]]; then
  if (( json )); then cat "$ctl/$me.out"; else echo "$me stub: plain text output (synthetic), not JSON"; fi
fi
[[ -f "$ctl/$me.err" ]] && cat "$ctl/$me.err" >&2
code=0; [[ -f "$ctl/$me.exit" ]] && code=$(cat "$ctl/$me.exit")
exit "$code"
EOF
for t in tsc vue-tsc ruff; do cp "$W/bin/eslint" "$W/bin/$t"; done
sed "s|@W@|$W|g" > "$W/uvbin/uv" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> @W@/uv.log
[[ "${1:-}" == run ]] || exit 0
shift
while [[ "${1:-}" == -* ]]; do shift; done
(( $# )) || exit 2
exec "$@"
EOF
chmod +x "$W/bin/npm" "$W/bin/npx" "$W/bin/eslint" "$W/bin/tsc" "$W/bin/vue-tsc" "$W/bin/ruff" "$W/uvbin/uv"

# ---- Helpers -------------------------------------------------------------------------------------------------------
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # put <file> <text>
ctl_reset() { rm -rf "$W/ctl"; mkdir -p "$W/ctl"; }
ctl() { printf '%s\n' "$2" > "$W/ctl/$1"; }   # ctl <tool>.<out|err|exit> <text>
CO="" CE=""
cv() {  # cv <module> <root> [--uv] <args...>: the module as av_call runs it; stdout $CO, stderr $CE, exit $rc
  local mod=$1 root=$2 p=$TP; shift 2
  if [[ "${1:-}" == --uv ]]; then p=$TPU; shift; fi
  : > "$CALLS"; : > "$UVLOG"
  CO=$(cd "$root" && env -u AV_CHANGED -u AV_TARGETS -u AV_SECTION AV_ROOT="$root" AV_MAIN="$root" AV_MODE=fast \
    AV_ALL=0 AV_STATE="$root/.agent/verify/${mod##*/}" CORE_HOME="$CORE" KIT_DIR="$CORE/tests/mocks/web/kit" PATH="$p" \
    "$mod" "$@" 2>"$W/cv.err" </dev/null); rc=$?
  CE=$(cat "$W/cv.err")
  out="exit $rc"$'\n'"stdout:"$'\n'"$CO"$'\n'"stderr:"$'\n'"$CE"$'\n'"calls:"$'\n'"$(cat "$CALLS")"
  if (( SHOW )); then printf '\n$ (%s) %s %s\n%s\n' "$root" "${mod##*/}" "$*" "$out"; fi
  return 0
}
srt() { printf '%s\n' "$CO" | sed '/^$/d' | sort | paste -sd'|' -; }
want() { printf '%s\n' "$@" | sed '/^$/d' | sort | paste -sd'|' -; }
counts_are() {  # counts_are <desc> <line>...: exit 0, every line well-formed, exactly these lines (any order)
  local desc=$1 shape; shift
  code "$desc: exit 0" 0
  shape=$(printf '%s\n' "$CO" | sed '/^$/d' | grep -Ev "^[^$TAB]+${TAB}[1-9][0-9]*\$" || true)
  eq "$desc: every line is <file>\\t<count>" "$shape" ""
  eq "$desc: the lines" "$(srt)" "$(want "$@")"
}
nothing_counted() {  # nothing_counted <desc> <exit>
  code "$1: exit $2" "$2"
  eq "$1: prints no count line" "$(printf '%s\n' "$CO" | grep -E "${TAB}[0-9]+\$" || true)" ""
}
called() {  # called <desc> <tool> <ERE on its args> <physical cwd>: a call to <tool> in <cwd> whose args match
  local hits
  hits=$(awk -F'\t' -v t="$2" -v c="$4" '$1 == t && $3 == c { print $2 }' "$CALLS")
  if [[ -n "$hits" ]] && grep -qE -- "$3" <<<"$hits"; then ok
  else out="wanted: $2 /$3/ in $4"$'\n'"calls:"$'\n'"$(cat "$CALLS")"; bad "$1"; fi
}
not_called() {  # not_called <desc> <tool>
  local hits
  hits=$(awk -F'\t' -v t="$2" '$1 == t' "$CALLS")
  if [[ -z "$hits" ]]; then ok; else out="calls:"$'\n'"$hits"; bad "$1"; fi
}
jspkg() {  # jspkg <dir> <name> [<script> <body>]...: writes <dir>/package.json
  local dir=$1 name=$2 s='{}'; shift 2
  while (( $# >= 2 )); do s=$(jq -c --arg k "$1" --arg v "$2" '. + {($k): $v}' <<<"$s"); shift 2; done
  jq -n --arg n "$name" --argjson s "$s" '{name: $n, private: true, scripts: $s}' > "$dir/package.json"
}

# ---- Harness checks: the real tools are out of reach -----------------------------------------------------------------
for t in $STRIPPED; do
  case $t in
    npm|npx|eslint|tsc|vue-tsc|ruff) want_path="$W/bin/$t" ;;
    *) want_path="" ;;
  esac
  got=$(PATH="$TP" command -v "$t" 2>/dev/null || true)
  eq "harness: $t on the test's PATH is ${want_path:-absent}" "$got" "$want_path"
done
eq "harness: uv on the uv PATH is the stub" "$(PATH="$TPU" command -v uv 2>/dev/null || true)" "$W/uvbin/uv"
for t in bash jq git sed awk grep sort env; do
  got=$(PATH="$TP" command -v "$t" 2>/dev/null || true)
  if [[ -n "$got" ]]; then ok; else out=""; bad "harness: $t is still on the test's PATH"; fi
done

# =================================================================================================================
# Docs: the verb is listed
hdr=$(head -n 8 "$JS")
if grep -qE '(^|[ ,])counts([ ,.]|$)' <<<"$hdr"; then ok; else out=$hdr; bad "js.sh's header verb list names counts"; fi
hdr=$(head -n 8 "$PY")
if grep -qE '(^|[ ,])counts([ ,.]|$)' <<<"$hdr"; then ok; else out=$hdr; bad "py.sh's header verb list names counts"; fi
adapter=$(cat "$CORE/ADAPTER.md")
eq "ADAPTER.md's verb table has one counts row" "$(grep -cE '^\| `counts ' <<<"$adapter" || true)" 1

# =================================================================================================================
# js: the scratch repo. npm (no lockfile, no packageManager). Packages: . (root), packages/app, packages/lib,
# packages/web (tsconfig.json, no typecheck script), packages/admin (typecheck script with -p), packages/admin2
# (type-check script with --project), packages/odd (rewritten per case).
JR="$W/js"
new_git "$JR" main >/dev/null 2>&1
jspkg "$JR" jsroot lint 'eslint .'
jq '. + {workspaces: ["packages/*"]}' "$JR/package.json" > "$W/tmp/pj" && mv "$W/tmp/pj" "$JR/package.json"
mkdir -p "$JR/node_modules/.bin" "$JR/packages/app" "$JR/packages/lib" "$JR/packages/web" "$JR/packages/admin" \
  "$JR/packages/admin2" "$JR/packages/odd"
for t in eslint tsc vue-tsc; do ln -s "$W/bin/$t" "$JR/node_modules/.bin/$t"; done
put "$JR/.gitignore" 'node_modules/'
jspkg "$JR/packages/app" app lint 'eslint .' test 'vitest run'
jspkg "$JR/packages/lib" lib lint 'eslint --max-warnings 0 src'
jspkg "$JR/packages/web" web
put "$JR/packages/web/tsconfig.json" '{"compilerOptions":{"strict":true}}'
jspkg "$JR/packages/admin" admin typecheck 'tsc --noEmit -p tsconfig.app.json'
put "$JR/packages/admin/tsconfig.json" '{"files":[]}'
put "$JR/packages/admin/tsconfig.app.json" '{"compilerOptions":{"strict":true}}'
jspkg "$JR/packages/admin2" admin2 type-check 'tsc --noEmit --project tsconfig.app.json'
put "$JR/packages/admin2/tsconfig.app.json" '{"compilerOptions":{"strict":true}}'

# ---- js lint: counted -------------------------------------------------------------------------------------------
ctl_reset
cat > "$W/ctl/eslint.out" <<EOF
[{"filePath":"$JR/packages/app/src/a.ts","messages":[{"ruleId":"no-unused-vars","severity":2,"message":"x is assigned a value but never used.","line":1,"column":7,"nodeType":"Identifier","messageId":"unusedVar","endLine":1,"endColumn":8},{"ruleId":"eqeqeq","severity":2,"message":"Expected === and instead saw ==.","line":4,"column":9},{"ruleId":"no-console","severity":1,"message":"Unexpected console statement.","line":6,"column":3}],"suppressedMessages":[],"errorCount":2,"fatalErrorCount":0,"warningCount":1,"fixableErrorCount":0,"fixableWarningCount":0,"usedDeprecatedRules":[]},
 {"filePath":"$JR/packages/app/src/clean.ts","messages":[],"suppressedMessages":[{"ruleId":"no-console","severity":1,"message":"Unexpected console statement.","line":2,"column":1,"suppressions":[{"kind":"directive","justification":""}]}],"errorCount":0,"fatalErrorCount":0,"warningCount":0,"fixableErrorCount":0,"fixableWarningCount":0,"usedDeprecatedRules":[]},
 {"filePath":"$JR/packages/app/src/deep/b.tsx","messages":[{"ruleId":null,"fatal":true,"severity":2,"message":"Parsing error: Unexpected token (synthetic)","line":3,"column":12},{"ruleId":"prefer-const","severity":1,"message":"y is never reassigned.","line":1,"column":5}],"suppressedMessages":[],"errorCount":1,"fatalErrorCount":1,"warningCount":1,"fixableErrorCount":0,"fixableWarningCount":1,"usedDeprecatedRules":[]}]
EOF
ctl eslint.exit 1
cv "$JS" "$JR" counts lint packages/app
counts_are "js lint, nested package (errors, warnings and a fatal parse message; eslint exit 1)" \
  "packages/app/src/a.ts${TAB}3" "packages/app/src/deep/b.tsx${TAB}2"
called "js lint: eslint runs in the package, on the script's own argument, asked for JSON" eslint \
  '(^| )\.( |$)' "$JR/packages/app"

ctl_reset
cat > "$W/ctl/eslint.out" <<EOF
[{"filePath":"$JR/src/root.ts","messages":[{"ruleId":"no-console","severity":1,"message":"Unexpected console statement.","line":1,"column":1}],"suppressedMessages":[],"errorCount":0,"fatalErrorCount":0,"warningCount":1,"fixableErrorCount":0,"fixableWarningCount":0,"usedDeprecatedRules":[]},
 {"filePath":"$JR/src/ok.ts","messages":[],"suppressedMessages":[],"errorCount":0,"fatalErrorCount":0,"warningCount":0,"fixableErrorCount":0,"fixableWarningCount":0,"usedDeprecatedRules":[]}]
EOF
ctl eslint.exit 0
cv "$JS" "$JR" counts lint .
counts_are "js lint, the root package (warnings only; eslint exit 0)" "src/root.ts${TAB}1"
called "js lint, root: eslint runs at the root" eslint '(^| )\.( |$)' "$JR"

ctl_reset
cat > "$W/ctl/eslint.out" <<EOF
[{"filePath":"$JR/packages/lib/src/one.ts","messages":[{"ruleId":"no-var","severity":2,"message":"Unexpected var, use let or const instead.","line":1,"column":1}],"suppressedMessages":[],"errorCount":1,"fatalErrorCount":0,"warningCount":0,"fixableErrorCount":1,"fixableWarningCount":0,"usedDeprecatedRules":[]},
 {"filePath":"$JR/packages/lib/src/two.ts","messages":[{"ruleId":"no-debugger","severity":2,"message":"Unexpected debugger statement.","line":2,"column":1},{"ruleId":"no-debugger","severity":2,"message":"Unexpected debugger statement.","line":5,"column":1}],"suppressedMessages":[],"errorCount":2,"fatalErrorCount":0,"warningCount":0,"fixableErrorCount":0,"fixableWarningCount":0,"usedDeprecatedRules":[]}]
EOF
ctl eslint.exit 1
cv "$JS" "$JR" counts lint packages/lib
counts_are "js lint, a script with its own flags (eslint --max-warnings 0 src)" \
  "packages/lib/src/one.ts${TAB}1" "packages/lib/src/two.ts${TAB}2"
called "js lint: the script's own arguments are kept" eslint '--max-warnings 0 src' "$JR/packages/lib"

# ---- js lint: no findings -------------------------------------------------------------------------------------------
ctl_reset
cat > "$W/ctl/eslint.out" <<EOF
[{"filePath":"$JR/packages/app/src/a.ts","messages":[],"suppressedMessages":[],"errorCount":0,"fatalErrorCount":0,"warningCount":0,"fixableErrorCount":0,"fixableWarningCount":0,"usedDeprecatedRules":[]}]
EOF
ctl eslint.exit 0
cv "$JS" "$JR" counts lint packages/app
code "js lint, no findings: exit 0" 0
eq "js lint, no findings: prints nothing" "$CO" ""
ctl eslint.out '[]'
cv "$JS" "$JR" counts lint packages/app
code "js lint, no files at all ([]): exit 0" 0
eq "js lint, no files at all ([]): prints nothing" "$CO" ""

# ---- js lint: the tool failed -----------------------------------------------------------------------------------
ctl_reset
ctl eslint.err 'Oops! Something went wrong! (synthetic config error)'
ctl eslint.exit 2
cv "$JS" "$JR" counts lint packages/app
nothing_counted "js lint, eslint exits 2" 2
ctl_reset
ctl eslint.out '{"filePath":"/synthetic/a.ts","messages":[]}'
ctl eslint.exit 1
cv "$JS" "$JR" counts lint packages/app
nothing_counted "js lint, eslint prints a JSON object, not an array" 2
ctl_reset
ctl eslint.out 'not json at all (synthetic)'
ctl eslint.exit 0
cv "$JS" "$JR" counts lint packages/app
nothing_counted "js lint, eslint prints text that isn't JSON" 2

# ---- js lint: scripts it can't count ------------------------------------------------------------------------------
ctl_reset
ctl eslint.out '[]'
odd_lint=(
  'eslint . && prettier --check .'
  'eslint . || true'
  'eslint .; echo done'
  'eslint . | cat'
  'eslint $(cat files.txt)'
  'eslint `cat files.txt`'
  'eslint . > lint.txt'
  'eslint . < files.txt'
  'eslint . -o out.json'
  'eslint . --output-file out.json'
  'eslint . -f stylish'
  'eslint . --format stylish'
  'biome lint .'
  'next lint'
)
for body in "${odd_lint[@]}"; do
  jspkg "$JR/packages/odd" odd lint "$body"
  cv "$JS" "$JR" counts lint packages/odd
  nothing_counted "js lint script '$body'" 3
  not_called "js lint script '$body': eslint never runs" eslint
done
jspkg "$JR/packages/odd" odd test 'vitest run'
cv "$JS" "$JR" counts lint packages/odd
nothing_counted "js lint, no lint script" 3

# ---- js typecheck: the module's own tsc --noEmit -p . -----------------------------------------------------------
ctl_reset
cat > "$W/ctl/tsc.out" <<'EOF'
src/main.ts(3,7): error TS2322: Type string is not assignable to type number.
src/main.ts(9,1): error TS2304: Cannot find name nope.
src/util/fmt.ts(1,20): error TS2307: Cannot find module x or its corresponding type declarations.
error TS6053: File /synthetic/missing.ts not found.
  The file is in the program because:
    Root file specified for compilation
error TS5083: Cannot read file tsconfig.base.json.
EOF
ctl tsc.exit 1
cv "$JS" "$JR" counts typecheck packages/web
counts_are "js typecheck, the module's own tsc (tsconfig.json, no script; tsc exit 1)" \
  "packages/web/src/main.ts${TAB}2" "packages/web/src/util/fmt.ts${TAB}1" "-${TAB}2"
called "js typecheck, own: tsc --noEmit runs in the package" tsc '(^| )--noEmit( |$)' "$JR/packages/web"
called "js typecheck, own: on the package's own project (-p .)" tsc '(^| )(-p|--project) \.( |$)' "$JR/packages/web"
called "js typecheck, own: with --pretty false" tsc '(^| )--pretty false( |$)' "$JR/packages/web"

ctl tsc.exit 2
cv "$JS" "$JR" counts typecheck packages/web
counts_are "js typecheck, tsc exit 2 with parseable lines is counted" \
  "packages/web/src/main.ts${TAB}2" "packages/web/src/util/fmt.ts${TAB}1" "-${TAB}2"

# ---- js typecheck: a typecheck script -----------------------------------------------------------------------------
ctl_reset
ctl tsc.out 'src/view.ts(4,2): error TS2339: Property x does not exist on type {}.'
ctl tsc.exit 2
cv "$JS" "$JR" counts typecheck packages/admin
counts_are "js typecheck, script tsc --noEmit -p tsconfig.app.json (tsc exit 2, parseable)" \
  "packages/admin/src/view.ts${TAB}1"
called "js typecheck, script: tsc runs in the package on the script's project" tsc \
  '(^| )(-p|--project) tsconfig\.app\.json( |$)' "$JR/packages/admin"
called "js typecheck, script: with --noEmit" tsc '(^| )--noEmit( |$)' "$JR/packages/admin"
called "js typecheck, script: with --pretty false" tsc '(^| )--pretty false( |$)' "$JR/packages/admin"
ctl tsc.exit 1
cv "$JS" "$JR" counts typecheck packages/admin
counts_are "js typecheck, script (tsc exit 1)" "packages/admin/src/view.ts${TAB}1"

ctl_reset
printf 'src/a.ts(1,1): error TS1005: ; expected.\nsrc/a.ts(2,1): error TS1005: ; expected.\n' > "$W/ctl/tsc.out"
ctl tsc.exit 1
cv "$JS" "$JR" counts typecheck packages/admin2
counts_are "js typecheck, type-check script with --project" "packages/admin2/src/a.ts${TAB}2"
called "js typecheck, --project script: tsc on that project" tsc \
  '(^| )(-p|--project) tsconfig\.app\.json( |$)' "$JR/packages/admin2"

# ---- js typecheck: no findings, and the tool failed ---------------------------------------------------------------
ctl_reset
ctl tsc.exit 0
cv "$JS" "$JR" counts typecheck packages/web
code "js typecheck, no findings (tsc exit 0, no output): exit 0" 0
eq "js typecheck, no findings: prints nothing" "$CO" ""
ctl_reset
ctl tsc.out 'tsc: internal compiler crash (synthetic)'
ctl tsc.exit 2
cv "$JS" "$JR" counts typecheck packages/web
nothing_counted "js typecheck, tsc exit 2 with nothing parseable" 2
ctl tsc.exit 1
cv "$JS" "$JR" counts typecheck packages/web
nothing_counted "js typecheck, tsc exit 1 with nothing parseable" 2
ctl_reset
ctl tsc.out 'src/main.ts(3,7): error TS2322: Type string is not assignable to type number.'
ctl tsc.exit 5
cv "$JS" "$JR" counts typecheck packages/web
nothing_counted "js typecheck, tsc exit 5 (even with a parseable line)" 2

# ---- js typecheck: steps it can't count ---------------------------------------------------------------------------
ctl_reset
ctl tsc.out 'src/x.ts(1,1): error TS2304: Cannot find name y.'
ctl tsc.exit 1
put "$JR/packages/odd/tsconfig.json" '{"compilerOptions":{"strict":true}}'
odd_tc=(
  'tsc -b'
  'tsc --build'
  'tsc --noEmit --watch'
  'vue-tsc --noEmit'
  'tsc --noEmit --skipLibCheck'
  'tsc --noEmit && eslint .'
  'tsc --noEmit; echo done'
  'tsc --noEmit | cat'
  'tsc'
)
for body in "${odd_tc[@]}"; do
  jspkg "$JR/packages/odd" odd typecheck "$body"
  cv "$JS" "$JR" counts typecheck packages/odd
  nothing_counted "js typecheck script '$body' (a tsconfig.json beside it)" 3
  not_called "js typecheck script '$body': tsc never runs" tsc
  not_called "js typecheck script '$body': vue-tsc never runs" vue-tsc
done
rm -f "$JR/packages/odd/tsconfig.json"
jspkg "$JR/packages/odd" odd lint 'eslint .'
cv "$JS" "$JR" counts typecheck packages/odd
nothing_counted "js typecheck, no typecheck script and no tsconfig.json" 3
not_called "js typecheck, no typecheck: tsc never runs" tsc

# ---- js: a kind it doesn't count ------------------------------------------------------------------------------------
cv "$JS" "$JR" counts build .
nothing_counted "js counts build ." 3
cv "$JS" "$JR" counts test packages/app
nothing_counted "js counts test packages/app" 3

# =================================================================================================================
# py: the repo is reached through a symlink, so AV_ROOT is logical ($W/lnk/py) and its physical path is $W/real/py.
# Projects: svc (no [tool.*] typecheck), tpr ([tool.pyright]), tmy ([tool.mypy]). No uv.lock, no [tool.uv].
mkdir -p "$W/real"
ln -s "$W/real" "$W/lnk"
PR="$W/lnk/py" PP="$W/real/py"
new_git "$PP" main >/dev/null 2>&1
put "$PP/svc/pyproject.toml" $'[project]\nname = "svc"\nversion = "0.1.0"'
put "$PP/svc/app/main.py" 'import os'
put "$PP/tpr/pyproject.toml" $'[project]\nname = "tpr"\nversion = "0.1.0"\n\n[tool.pyright]\nstrict = ["."]'
put "$PP/tmy/pyproject.toml" $'[project]\nname = "tmy"\nversion = "0.1.0"\n\n[tool.mypy]\nstrict = true'

ruff_row() {  # ruff_row <abs filename> <code> <row>: one finding as ruff's JSON writes it
  printf '{"cell":null,"code":"%s","end_location":{"column":10,"row":%s},"filename":"%s","fix":null,"location":{"column":1,"row":%s},"message":"Synthetic finding %s","noqa_row":%s,"url":"https://docs.astral.sh/ruff/rules/"}' \
    "$2" "$3" "$1" "$3" "$2" "$3"
}
mixed=$(printf '[%s,%s,%s,%s,%s]' \
  "$(ruff_row "$PR/svc/app/main.py" F401 1)" \
  "$(ruff_row "$PR/svc/app/main.py" E501 4)" \
  "$(ruff_row "$PP/svc/app/main.py" F841 7)" \
  "$(ruff_row "$PP/svc/app/util.py" E711 2)" \
  "$(ruff_row "$PR/svc/pkg/__init__.py" F403 1)")
PY_WANT=("svc/app/main.py${TAB}3" "svc/app/util.py${TAB}1" "svc/pkg/__init__.py${TAB}1")

# ---- py lint: counted, without uv ---------------------------------------------------------------------------------
ctl_reset
ctl ruff.out "$mixed"
ctl ruff.exit 1
cv "$PY" "$PR" counts lint svc
counts_are "py lint, no uv: filenames under the logical and the physical root (ruff exit 1)" "${PY_WANT[@]}"
called "py lint, no uv: ruff check runs in the project on ." ruff '^check( .*)? \.( .*)?$' "$PP/svc"
called "py lint, no uv: ruff asked for JSON" ruff '--output-format(=| )json' "$PP/svc"
eq "py lint, no uv: uv never runs" "$(cat "$UVLOG")" ""
not_called "py lint, no uv: ruff isn't run through npx or npm" npx

# ---- py lint: counted, with uv ------------------------------------------------------------------------------------
cv "$PY" "$PR" --uv counts lint svc
counts_are "py lint, uv on PATH: the same counts" "${PY_WANT[@]}"
uvl=$(cat "$UVLOG")
if grep -qE '^run --quiet ruff check( |$)' <<<"$uvl" && grep -qE -- '--output-format(=| )json' <<<"$uvl"; then ok
else out="uv.log:"$'\n'"$uvl"; bad "py lint, uv on PATH: the call goes through uv run --quiet ruff check … --output-format json"; fi
called "py lint, uv on PATH: ruff still runs in the project" ruff '^check ' "$PP/svc"

# ---- py lint: the physical root -----------------------------------------------------------------------------------
ctl_reset
ctl ruff.out "$(printf '[%s,%s]' "$(ruff_row "$PP/svc/app/main.py" F401 1)" "$(ruff_row "$PP/svc/app/main.py" F811 3)")"
ctl ruff.exit 1
cv "$PY" "$PP" counts lint svc
counts_are "py lint, AV_ROOT the physical path" "svc/app/main.py${TAB}2"

# ---- py lint: no findings, and the tool failed ----------------------------------------------------------------------
ctl_reset
ctl ruff.out '[]'
ctl ruff.exit 0
cv "$PY" "$PR" counts lint svc
code "py lint, no findings ([], ruff exit 0): exit 0" 0
eq "py lint, no findings: prints nothing" "$CO" ""
cv "$PY" "$PR" --uv counts lint svc
code "py lint, no findings, uv on PATH: exit 0" 0
eq "py lint, no findings, uv on PATH: prints nothing" "$CO" ""
ctl_reset
ctl ruff.err 'ruff failed: synthetic parse error in pyproject.toml'
ctl ruff.exit 2
cv "$PY" "$PR" counts lint svc
nothing_counted "py lint, ruff exits 2" 2
cv "$PY" "$PR" --uv counts lint svc
nothing_counted "py lint, ruff exits 2 under uv run" 2
ctl_reset
ctl ruff.out '{"filename":"/synthetic/a.py","code":"F401"}'
ctl ruff.exit 0
cv "$PY" "$PR" counts lint svc
nothing_counted "py lint, ruff prints a JSON object, not an array" 2
ctl_reset
ctl ruff.out 'svc/app/main.py:1:1: F401 synthetic text, not JSON'
ctl ruff.exit 1
cv "$PY" "$PR" counts lint svc
nothing_counted "py lint, ruff prints text that isn't JSON" 2

# ---- py typecheck: can't count ------------------------------------------------------------------------------------
ctl_reset
ctl ruff.out "$mixed"
ctl ruff.exit 1
for p in tpr tmy svc; do
  cv "$PY" "$PR" counts typecheck "$p"
  nothing_counted "py typecheck $p" 3
  not_called "py typecheck $p: ruff never runs" ruff
  cv "$PY" "$PR" --uv counts typecheck "$p"
  nothing_counted "py typecheck $p, uv on PATH" 3
done

# ---- py: a kind it doesn't count ------------------------------------------------------------------------------------
cv "$PY" "$PR" counts build .
nothing_counted "py counts build ." 3
cv "$PY" "$PR" counts test svc
nothing_counted "py counts test svc" 3

finish
