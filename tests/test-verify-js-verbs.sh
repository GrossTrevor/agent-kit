#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies and script bodies are literal text: nothing may expand
# The core's js stack module, its other verbs (core-verify T8: R21, R25, R26; design.md "The core's js module" and
# "Slots"; ADAPTER.md "Stack modules and slots"): plan e2e, deps-diff, rules, paths, tools and format. The verbs are
# called directly with cwd at a scratch git repo under $WORK; format exactly as hooks/kit-format-and-lint.sh calls it
# (cwd the root, the path relative to it, no AV_* variables, stdin /dev/null). Then the driver by path for e2e and
# paths, and kit-info health on the web mock as committed.
# Stubs: npm, pnpm, yarn, bun, npx and bunx in $WORK/bin log "<tool>\t<args>\t<cwd>" to $WORK/calls.log (`<pm> run
# <s>` runs the script's body). biome, prettier and eslint are one stub copied into a scratch repo's node_modules/.bin;
# it logs "<tool>\t<flags>\t<cwd>\t<realpath of its last argument>\t<its own path>" to $WORK/fcalls.log and answers
# from $WORK/ctl/<tool>.<fix|check>.<out|err|exit> (fix: the call has --write or --fix), and `--version` prints
# "v<$WORK/ctl/<tool>.version, else 8.57.0>". No network, no real package manager or formatter. Synthetic data only.
#
# The web kit's answers this pins (lib/hooks/format-and-lint.sh lines 14-61, lib/vlib/modes.sh mode_e2e and mode_diff,
# lib/vlib/common.sh mode_paths, lib/semgrep/lang/typescript.yml), kept exactly:
#   - format <file>, by extension:
#       .ts .tsx .js .jsx .mjs .cjs .mts .cts .vue .svelte .astro:
#         the nearest node_modules/.bin/biome walking up from the file's directory to the root -> `biome check --write
#           <file>` (output and exit ignored), then `biome check <file>`; its output (stdout and stderr) when it
#           fails is the problems. Nothing else runs.
#         else prettier (the nearest .bin/prettier, and only where a .prettierrc*, prettier.config.* or a package.json
#           with a "prettier" key sits between the file's directory and the root) -> `prettier --write <file>`, ignored;
#           then the nearest .bin/eslint -> `eslint --fix [--no-warn-ignored] <file>` (ignored), then `eslint
#           [--no-warn-ignored] <file>`, both with cwd the file's directory; its output (stdout and stderr) when it
#           fails is the problems. --no-warn-ignored only for flat config: an eslint.config.* between the file's
#           directory and the root, or eslint's major version >= 9 with ESLINT_USE_FLAT_CONFIG not "false".
#       .json .yml .yaml .css .scss .html .md .mdx: prettier --write as above, only; never biome or eslint; exit 0.
#       anything else (the web hook's .py half belongs to the py module): exit 3, nothing run.
#     Exit 0 when nothing is left (a missing tool is skipped silently), 1 with the problems on stdout. The file the
#     tools get resolves to the edited file from their own cwd.
#   - plan e2e: the install decision as plan fast has it (an install step, or "note\tdependencies up to date"), then
#     "step\te2e\te2e (root)\t.\t<pm> run test:e2e" when the root package.json has test:e2e; else, per AV_TARGETS
#     line in order whose package has test:e2e, "step\te2e\te2e (<dir>)\t<dir>\t<pm> run test:e2e". JS_FAST_CMD
#     doesn't apply. None has it: exit 0 and nothing about e2e (the driver warns).
#   - deps-diff <merge-base>: ws-graph.mjs deps-diff's rows, verbatim
#     ("<dir>\t<added|removed|changed|new-package>\t<dep>\t<from>\t<to>"); exit 0.
#   - rules: one line, the absolute path of lib/stacks/js/rules.yml, which is the web kit's typescript.yml as of core
#     0.3.1 plus C-25's construct-call pattern-not (core-0.3.1 D-6), byte for byte (sha256 below); exit 0.
#   - paths: "package manager: <pm>" (any run of spaces after the colon), "JS/TS packages:", then per package "<dir>  <name>  scripts: <the package's
#     scripts among typecheck|type-check|lint|test|test:unit|test:property|test:mutation|test:e2e|build, in
#     package.json order, comma-joined>" plus "  uses: <workspace deps, comma-joined>" when it has any (compared with
#     leading and trailing blanks trimmed: the driver indents); exit 0.
#   - tools: node and the package manager (whitespace-separated); exit 0.
#   - the web mock as committed: its first FORMATTERS line is FORMATTERS=js, and health passes with a PASS line for it.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME JS_FAST_CMD JS_FULL_CMD INSTALL_CMD ESLINT_USE_FLAT_CONFIG E2E_CMD E2E_FILTER E2E_COMPOSE \
  VENDORED_PATHS FORMATTERS
TAB=$'\t'
W=$(cd -P "$WORK" && pwd)
JS="$CORE/lib/stacks/js.sh"
RULES="$CORE/lib/stacks/js/rules.yml"
RULES_SHA=b38f56ad5e015d54a4efff1d61fc7d801ce8959bc4aad1e26b01b2be572cc134
AV="$CORE/bin/agent-verify"
CALLS="$W/calls.log"; : > "$CALLS"
FCALLS="$W/fcalls.log"; : > "$FCALLS"
HAVE_NODE=0; command -v node >/dev/null 2>&1 && HAVE_NODE=1

for t in claude node make; do  # the mocks' REQUIRED_TOOLS, for health
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done

# ---- Stubs ---------------------------------------------------------------------------------------------------------
cat > "$WORK/bin/npm" <<'EOF'
#!/usr/bin/env bash
here=$(cd "$(dirname "$0")/.." && pwd -P)
me=${0##*/}
printf '%s\t%s\t%s\n' "$me" "$*" "$(pwd -P)" >> "$here/calls.log"
case ${1:-} in
  --version|-v) echo 9.9.9 ;;
  run)
    body=$(jq -r --arg s "${2:-}" '.scripts[$s] // empty' package.json 2>/dev/null)
    [[ -n "$body" ]] || { echo "$me stub: no script ${2:-}"; exit 1; }
    exec bash -c "$body" ;;
  *) : ;;
esac
exit 0
EOF
chmod +x "$WORK/bin/npm"
for t in pnpm yarn bun npx bunx; do cp -p "$WORK/bin/npm" "$WORK/bin/$t"; done

mkdir -p "$W/ctl"
sed "s|@W@|$W|g" > "$W/fstub" <<'EOF'
#!/usr/bin/env bash
me=${0##*/}
ctl=@W@/ctl
log=@W@/fcalls.log
self=$(realpath -m -- "$0")
if [[ "${1:-}" == --version ]]; then
  printf '%s\t--version\t%s\t-\t%s\n' "$me" "$(pwd -P)" "$self" >> "$log"
  v=8.57.0; [[ -f "$ctl/$me.version" ]] && v=$(cat "$ctl/$me.version")
  echo "v$v"; exit 0
fi
(( $# )) || exit 2
last=${*: -1}
flags="${*:1:$#-1}"
printf '%s\t%s\t%s\t%s\t%s\n' "$me" "$flags" "$(pwd -P)" "$(realpath -m -- "$last")" "$self" >> "$log"
case " $flags " in *" --write "*|*" --fix "*) ph=fix ;; *) ph=check ;; esac
[[ -f "$ctl/$me.$ph.out" ]] && cat "$ctl/$me.$ph.out"
[[ -f "$ctl/$me.$ph.err" ]] && cat "$ctl/$me.$ph.err" >&2
code=0; [[ -f "$ctl/$me.$ph.exit" ]] && code=$(cat "$ctl/$me.$ph.exit")
exit "$code"
EOF
chmod +x "$W/fstub"

# ---- Helpers -------------------------------------------------------------------------------------------------------
put() { mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"; }   # put <file> <text>
commit() { git -C "$1" add -A && git -C "$1" commit -qm "${2:-more}"; }
stub() {  # stub <dir> <tool>...: <dir>/node_modules/.bin/<tool> as the formatter stub
  local d=$1 t; shift
  mkdir -p "$d/node_modules/.bin"
  for t in "$@"; do cp "$W/fstub" "$d/node_modules/.bin/$t"; chmod +x "$d/node_modules/.bin/$t"; done
}
ctl() { put "$W/ctl/$1" "$2"; }           # ctl <tool>.<phase>.<out|err|exit> <text>, or ctl <tool>.version <v>
ctl_reset() { rm -f "$W/ctl/"*; }
FR=""
frepo() {  # frepo <name> [<tool>...]: $W/f/<name>, a git repo with a package.json, src/a.ts, and stubs at its root
  local n=$1; shift
  FR="$W/f/$n"
  new_git "$FR" main >/dev/null 2>&1 || return 2
  put "$FR/.gitignore" 'node_modules/'
  put "$FR/package.json" "{\"name\":\"$n\",\"private\":true}"
  put "$FR/src/a.ts" 'export const a = 1;'
  (( $# )) && stub "$FR" "$@"
  return 0
}
FO="" FE=""
fmtv() {  # fmtv <repo> <rel> [VAR=value...]: format as the hook runs it; stdout $FO, stderr $FE, exit $rc
  local d=$1 f=$2; shift 2
  : > "$FCALLS"
  FO=$(cd "$d" && env "$@" "$JS" format "$f" 2>"$W/fmt.err" </dev/null); rc=$?
  FE=$(cat "$W/fmt.err")
  out="exit $rc"$'\n'"stdout: $FO"$'\n'"stderr: $FE"$'\n'"calls:"$'\n'"$(cat "$FCALLS")"
  if (( SHOW )); then printf '\n$ (%s) js.sh format %s\n%s\n' "$d" "$f" "$out"; fi
  return 0
}
fseq() {  # fseq <repo>: the formatter calls but --version, "<tool> <flags> <file relative to repo>", " ; "-joined
  awk -F'\t' -v d="$1/" '
    $1 != "" && $2 != "--version" {
      f = $4; if (index(f, d) == 1) f = substr(f, length(d) + 1)
      s = s (s == "" ? "" : " ; ") $1 ($2 == "" ? "" : " " $2) " " f
    }
    END { print s }' "$FCALLS"
}
fcol() {  # fcol <tool> <field 3|5>: that field of the tool's calls but --version, "|"-joined
  awk -F'\t' -v t="$1" -v n="$2" '$1==t && $2!="--version" {print $n}' "$FCALLS" | paste -sd'|' -
}
seq_is() { local got; got=$(fseq "$2"); eq "$1" "$got" "$3"; }

JO=""
jsv() {  # jsv <repo> <verb> [args]: the module there with AV_* set; stdout $JO, stderr $JE, exit $rc
  local d=$1 mode=fast; shift
  [[ "${1:-}" == plan && -n "${2:-}" ]] && mode=$2
  mkdir -p "$d/.agent/verify/js"
  [[ -f "$W/targets" ]] || : > "$W/targets"
  [[ -f "$W/changed" ]] || : > "$W/changed"
  JO=$(cd "$d" && env AV_ROOT="$d" AV_MAIN="$d" AV_MODE="$mode" AV_ALL=0 AV_STATE="$d/.agent/verify/js" \
    AV_CHANGED="$W/changed" AV_TARGETS="$W/targets" CORE_HOME="$CORE" KIT_DIR="$CORE/tests/mocks/web/kit" \
    ${JSENV[@]+"${JSENV[@]}"} "$JS" "$@" 2>"$W/js.err" </dev/null); rc=$?
  JE=$(cat "$W/js.err")
  out="exit $rc"$'\n'"$JO"$'\n'"stderr: $JE"
  if (( SHOW )); then printf '\n$ (%s) js.sh %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
JSENV=()
targets() { if (( $# )); then printf '%s\n' "$@" > "$W/targets"; else : > "$W/targets"; fi; }
labels() { printf '%s\n' "$JO" | awk -F'\t' -v k="$1" '$1=="step" && $2==k {print $3}' | paste -sd'|' -; }
stepline() { printf '%s\n' "$JO" | awk -F'\t' -v l="$1" '$1=="step" && $3==l' | head -n1; }
line_is() { if grep -qxF -- "$2" <<<"$JO"; then ok; else bad "$1 (wanted the line '${2//$TAB/\\t}')"; fi; }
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
ran() {  # ran <repo> <label> <tool> <args> <cwd>: the step ran, passed, and made that call
  : > "$CALLS"; runstep "$1" "$2"
  if [[ "$SRC" == 0 ]]; then ok; else out="exit $SRC"$'\n'"$SO"; bad "step '$2' passes when run"; fi
  if grep -qxF -- "$3$TAB$4$TAB$5" "$CALLS"; then ok
  else out="wanted: $3 $4 (in $5)"$'\n'"step output: $SO"$'\n'"calls:"$'\n'"$(cat "$CALLS")"; bad "step '$2' runs $3 $4"; fi
}
srt() { printf '%s\n' "$JO" | sed '/^$/d' | sort | paste -sd'|' -; }
trimmed() { printf '%s\n' "$JO" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'; }

# =================================================================================================================
# Static: the moved rule pack, the web mock, health
if [[ -f "$RULES" ]]; then
  eq "lib/stacks/js/rules.yml is the web kit's typescript.yml as of core 0.3.1 plus C-25's construct-call pattern-not (core-0.3.1 D-6), byte for byte" "$(sha256sum "$RULES" | cut -d' ' -f1)" "$RULES_SHA"
else out=""; bad "lib/stacks/js/rules.yml exists"; fi
conf=$(cat "$CORE/tests/mocks/web/kit/adapter.conf")
eq "the web mock's first FORMATTERS line is FORMATTERS=js" "$(grep -E '^FORMATTERS=' <<<"$conf" | head -n1)" "FORMATTERS=js"
mkdir -p "$WORK/out"
(cd "$WORK/out" && KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/bin/kit-info" health > "$W/health.out" 2>&1)
rc=$?; out=$(cat "$W/health.out")
code "web mock as committed: health exits 0" 0
hasnt "web mock as committed: no FAIL line" '^FAIL'
has "web mock as committed: a PASS line for FORMATTERS entry js" '^PASS.*FORMATTERS entry js: .*/lib/stacks/js\.sh'

# =================================================================================================================
# rules, tools, and a verb it doesn't have
frepo meta
jsv "$FR" rules
code "rules exits 0" 0
eq "rules prints one line" "$(printf '%s\n' "$JO" | sed '/^$/d' | wc -l | tr -d ' ')" 1
case $JO in /*) ok ;; *) bad "rules prints an absolute path" ;; esac
eq "rules names lib/stacks/js/rules.yml" "$(realpath -m -- "$JO" 2>/dev/null)" "$(realpath -m -- "$RULES")"
jsv "$FR" tools
code "tools exits 0 (npm)" 0
eq "tools: node and the package manager (npm)" "$(printf '%s\n' "$JO" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')" "node npm"
put "$W/f/pnp/package.json" '{"name":"pnp","packageManager":"pnpm@9.1.0"}'
new_git "$W/f/pnp" main >/dev/null 2>&1
jsv "$W/f/pnp" tools
code "tools exits 0 (pnpm)" 0
eq "tools: node and the package manager (packageManager pnpm)" \
  "$(printf '%s\n' "$JO" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//')" "node pnpm"
jsv "$FR" no-such-verb
code "control: a verb it doesn't have exits 3" 3

# =================================================================================================================
# format: biome
frepo bio biome prettier eslint
put "$FR/.prettierrc" '{}'
put "$FR/eslint.config.mjs" 'export default [];'
ctl_reset
fmtv "$FR" src/a.ts
code "format, biome clean: exit 0" 0
seq_is "format, biome: check --write, then check; prettier and eslint don't run" "$FR" \
  "biome check --write src/a.ts ; biome check src/a.ts"
eq "format, biome clean: prints nothing" "$FO" ""
ctl biome.fix.out "biome write noise (synthetic)"
ctl biome.check.out "src/a.ts:1:7 lint/style/useConst synthetic problem"
ctl biome.check.exit 1
fmtv "$FR" src/a.ts
code "format, biome problems: exit 1" 1
has "format, biome problems: the problems on stdout" 'lint/style/useConst synthetic problem'
if grep -qF 'biome write noise' <<<"$FO"; then bad "format, biome: the --write pass's output isn't reported"; else ok; fi
ctl_reset
ctl biome.check.err "src/a.ts:1:1 parse synthetic stderr problem"
ctl biome.check.exit 1
fmtv "$FR" src/a.ts
code "format, biome problems on stderr: exit 1" 1
if grep -qF 'parse synthetic stderr problem' <<<"$FO"; then ok; else bad "format, biome: stderr of the check counts as problems, on stdout"; fi
ctl_reset
ctl biome.fix.exit 1
fmtv "$FR" src/a.ts
code "format, biome --write fails, check clean: exit 0" 0
ctl_reset
put "$FR/pkgs/app/src/b.tsx" 'export const B = () => null;'
fmtv "$FR" pkgs/app/src/b.tsx
code "format, biome found walking up from a nested file: exit 0" 0
seq_is "format, biome at the root serves a nested file" "$FR" \
  "biome check --write pkgs/app/src/b.tsx ; biome check pkgs/app/src/b.tsx"

# =================================================================================================================
# format: prettier only where configured, then eslint
frepo plain prettier eslint
put "$FR/.eslintrc.json" '{}'
put "$FR/pkgs/app/src/c.ts" 'export const c = 3;'
ctl_reset
fmtv "$FR" src/a.ts
code "format, no biome, prettier unconfigured: exit 0" 0
seq_is "format: prettier with no config doesn't run; eslint --fix, then eslint (legacy config, v8)" "$FR" \
  "eslint --fix src/a.ts ; eslint src/a.ts"
eq "format: eslint runs with cwd the file's directory" "$(fcol eslint 3)" "$FR/src|$FR/src"
fmtv "$FR" pkgs/app/src/c.ts
eq "format: eslint's cwd for a nested file is that file's directory" "$(fcol eslint 3)" \
  "$FR/pkgs/app/src|$FR/pkgs/app/src"
seq_is "format: the file eslint gets resolves to the edited file from its cwd" "$FR" \
  "eslint --fix pkgs/app/src/c.ts ; eslint pkgs/app/src/c.ts"

put "$FR/.prettierrc" '{"semi":true}'
fmtv "$FR" src/a.ts
code "format, .prettierrc: exit 0" 0
seq_is "format, .prettierrc: prettier --write, then eslint --fix, then eslint" "$FR" \
  "prettier --write src/a.ts ; eslint --fix src/a.ts ; eslint src/a.ts"
rm -f "$FR/.prettierrc"

frepo pjkey prettier
put "$FR/package.json" '{"name":"pjkey","private":true,"prettier":{"semi":false}}'
fmtv "$FR" src/a.ts
seq_is "format: a \"prettier\" key in package.json configures prettier" "$FR" "prettier --write src/a.ts"
frepo pcfg prettier
put "$FR/pkgs/app/prettier.config.cjs" 'module.exports = {};'
put "$FR/pkgs/app/src/d.ts" 'export const d = 4;'
fmtv "$FR" pkgs/app/src/d.ts
seq_is "format: a prettier.config.* in the package (walking up) configures prettier" "$FR" "prettier --write pkgs/app/src/d.ts"
fmtv "$FR" src/a.ts
seq_is "format: a package's prettier config doesn't reach a file outside it" "$FR" ""

mkdir -p "$W/above"
put "$W/above/.prettierrc" '{}'
put "$W/above/eslint.config.mjs" 'export default [];'
new_git "$W/above/r" main >/dev/null 2>&1
put "$W/above/r/package.json" '{"name":"r","private":true}'
put "$W/above/r/.eslintrc.json" '{}'
put "$W/above/r/src/a.ts" 'export const a = 1;'
stub "$W/above/r" prettier eslint
ctl_reset
fmtv "$W/above/r" src/a.ts
seq_is "format: config files above the root count for neither prettier nor eslint's flat check" "$W/above/r" \
  "eslint --fix src/a.ts ; eslint src/a.ts"

# =================================================================================================================
# format: eslint flat against legacy
frepo flat eslint
put "$FR/eslint.config.mjs" 'export default [];'
ctl_reset
fmtv "$FR" src/a.ts
code "format, eslint flat config: exit 0" 0
seq_is "format, eslint.config.* (v8): --no-warn-ignored on both calls" "$FR" \
  "eslint --fix --no-warn-ignored src/a.ts ; eslint --no-warn-ignored src/a.ts"
frepo flatpkg eslint
put "$FR/.eslintrc.json" '{}'
put "$FR/pkgs/app/eslint.config.js" 'export default [];'
put "$FR/pkgs/app/src/e.ts" 'export const e = 5;'
fmtv "$FR" pkgs/app/src/e.ts
seq_is "format, eslint.config.* in the package (walking up): --no-warn-ignored" "$FR" \
  "eslint --fix --no-warn-ignored pkgs/app/src/e.ts ; eslint --no-warn-ignored pkgs/app/src/e.ts"
fmtv "$FR" src/a.ts
seq_is "format, legacy .eslintrc at the root, v8: no --no-warn-ignored" "$FR" "eslint --fix src/a.ts ; eslint src/a.ts"
frepo v9 eslint
ctl eslint.version 9.4.0
fmtv "$FR" src/a.ts
seq_is "format, eslint v9 and no config file: flat by default, --no-warn-ignored" "$FR" \
  "eslint --fix --no-warn-ignored src/a.ts ; eslint --no-warn-ignored src/a.ts"
put "$FR/.eslintrc.json" '{}'
fmtv "$FR" src/a.ts ESLINT_USE_FLAT_CONFIG=false
seq_is "format, eslint v9 with ESLINT_USE_FLAT_CONFIG=false: no --no-warn-ignored" "$FR" "eslint --fix src/a.ts ; eslint src/a.ts"
ctl_reset

frepo lint eslint
ctl eslint.fix.out "fix pass noise (synthetic)"
ctl eslint.check.err "src/a.ts  1:14  error  'unusedThing' is assigned a value but never used  no-unused-vars"
ctl eslint.check.exit 1
fmtv "$FR" src/a.ts
code "format, eslint problems: exit 1" 1
if grep -qF "'unusedThing' is assigned a value but never used" <<<"$FO"; then ok
else bad "format, eslint problems: its output (stderr too) is on stdout"; fi
if grep -qF 'fix pass noise' <<<"$FO"; then bad "format, eslint: the --fix pass's output isn't reported"; else ok; fi
ctl_reset
ctl eslint.fix.exit 1
fmtv "$FR" src/a.ts
code "format, eslint --fix fails, check clean: exit 0" 0
ctl_reset

frepo near eslint
stub "$FR/pkgs/app" eslint
put "$FR/pkgs/app/src/f.ts" 'export const f = 6;'
fmtv "$FR" pkgs/app/src/f.ts
eq "format: the nearest node_modules/.bin/eslint wins" "$(fcol eslint 5)" \
  "$FR/pkgs/app/node_modules/.bin/eslint|$FR/pkgs/app/node_modules/.bin/eslint"

frepo bare
fmtv "$FR" src/a.ts
code "format, no tools installed: exit 0 (skipped silently)" 0
eq "format, no tools installed: prints nothing" "$FO" ""

# =================================================================================================================
# format: which extensions are its
frepo exts biome prettier eslint
put "$FR/.prettierrc" '{}'
mv "$FR/node_modules/.bin/biome" "$FR/biome.off"
for x in ts tsx js jsx mjs cjs mts cts vue svelte astro; do
  put "$FR/src/x.$x" '// synthetic'
  fmtv "$FR" "src/x.$x"
  code "format .$x: exit 0" 0
  seq_is "format .$x: prettier, eslint --fix, eslint" "$FR" \
    "prettier --write src/x.$x ; eslint --fix src/x.$x ; eslint src/x.$x"
done
mv "$FR/biome.off" "$FR/node_modules/.bin/biome"
for x in json yml yaml css scss html md mdx; do
  put "$FR/src/y.$x" 'synthetic'
  fmtv "$FR" "src/y.$x"
  code "format .$x: exit 0" 0
  seq_is "format .$x: prettier --write only, never biome or eslint" "$FR" "prettier --write src/y.$x"
done
ctl prettier.fix.exit 2
fmtv "$FR" src/y.json
code "format .json, prettier fails: exit 0 (its result is ignored)" 0
ctl_reset
rm -f "$FR/.prettierrc"
fmtv "$FR" src/y.json
code "format .json, prettier unconfigured: exit 0" 0
seq_is "format .json, prettier unconfigured: nothing runs" "$FR" ""
put "$FR/.prettierrc" '{}'
for x in src/z.py src/z.sh notes.txt src/z.go Makefile Dockerfile src/z.rs; do
  put "$FR/$x" 'synthetic'
  fmtv "$FR" "$x"
  code "format $x: exit 3 (not my file)" 3
  seq_is "format $x: nothing runs" "$FR" ""
done

# =================================================================================================================
if (( ! HAVE_NODE )); then
  echo "# node isn't on PATH: JS module cases NOT RUN"
  finish; exit $?
fi

# =================================================================================================================
# plan e2e
G="$W/g"
new_git "$G" main >/dev/null 2>&1
put "$G/.gitignore" $'node_modules/\n.agent/'
put "$G/package.json" '{"name":"g","private":true,"workspaces":["pkgs/*"]}'
put "$G/pkgs/shared/package.json" '{"name":"shared","scripts":{"build":"tsc","dev":"tsc -w","typecheck":"tsc --noEmit"},"dependencies":{"left-pad":"1.0.0"}}'
put "$G/pkgs/app/package.json" '{"name":"app","scripts":{"dev":"vite","lint":"eslint .","test":"vitest","check-types":"tsc","test:e2e":"echo \"Tests: 2 passed\""},"dependencies":{"shared":"*","zod":"3.0.0"}}'
put "$G/pkgs/web/package.json" '{"name":"web","scripts":{"test:e2e":"echo \"Tests: 3 passed\""},"devDependencies":{"app":"*"}}'
put "$G/pkgs/api/package.json" '{"name":"api","scripts":{"test:e2e":"echo \"Tests: 4 passed\"","start":"node ."}}'
put "$G/pkgs/docs/package.json" '{"name":"docs"}'
commit "$G" fixture
BASE=$(git -C "$G" rev-parse HEAD)

targets "pkgs/app${TAB}changed" "pkgs/shared${TAB}changed" "pkgs/web${TAB}depends on app"
jsv "$G" plan e2e
code "plan e2e exits 0" 0
eq "plan e2e: test:e2e in each target that has it, in order" "$(labels e2e)" "e2e (pkgs/app)|e2e (pkgs/web)"
line_is "plan e2e: the target's step line" "step${TAB}e2e${TAB}e2e (pkgs/web)${TAB}pkgs/web${TAB}npm run test:e2e"
first=$(printf '%s\n' "$JO" | awk -F'\t' '$1=="step"{print $2; exit}')
eq "plan e2e: the install step comes first" "$first" install
ran "$G" "e2e (pkgs/app)" npm "run test:e2e" "$G/pkgs/app"
targets "pkgs/shared${TAB}changed"
jsv "$G" plan e2e
code "plan e2e, no target has test:e2e: exit 0" 0
eq "plan e2e, no target has test:e2e: no e2e step (api has one but isn't a target)" "$(labels e2e)" ""
no_inst=$(printf '%s\n' "$JO" | awk -F'\t' '!($1=="step" && $2=="install")')
if grep -qi 'e2e' <<<"$no_inst"; then bad "plan e2e, none: says nothing about e2e (the driver warns)"; else ok; fi
targets "pkgs/web${TAB}changed"
JSENV=(JS_FAST_CMD="npm run all-checks")
jsv "$G" plan e2e
JSENV=()
eq "plan e2e: JS_FAST_CMD doesn't apply" "$(printf '%s\n' "$JO" | awk -F'\t' '$1=="step" && $2!="install" {print $2 "|" $3}')" \
  "e2e|e2e (pkgs/web)"

put "$G/package.json" '{"name":"g","private":true,"workspaces":["pkgs/*"],"scripts":{"test:e2e":"echo \"Tests: 5 passed\""}}'
targets "pkgs/app${TAB}changed" "pkgs/web${TAB}changed"
jsv "$G" plan e2e
eq "plan e2e: the root's test:e2e, else the targets'" "$(labels e2e)" "e2e (root)"
line_is "plan e2e: the root's step line" "step${TAB}e2e${TAB}e2e (root)${TAB}.${TAB}npm run test:e2e"
ran "$G" "e2e (root)" npm "run test:e2e" "$G"
mkdir -p "$G/node_modules" "$G/.agent/verify/js"
(cd "$G" && git ls-files -co --exclude-standard -- 'package.json' '**/package.json' 'pnpm-lock.yaml' 'package-lock.json' 'yarn.lock' 'bun.lock' 'bun.lockb' 'pnpm-workspace.yaml' 2>/dev/null \
  | grep -v node_modules | sort | xargs -r sha256sum 2>/dev/null | sha256sum | cut -d' ' -f1) > "$G/.agent/verify/js/deps-stamp"
jsv "$G" plan e2e
line_is "plan e2e, stamp current: dependencies up to date" "note${TAB}dependencies up to date"
eq "plan e2e, stamp current: no install step" "$(labels install)" ""
eq "plan e2e, stamp current: the e2e step still" "$(labels e2e)" "e2e (root)"
git -C "$G" checkout -q -- package.json; rm -rf "$G/node_modules" "$G/.agent"

P="$W/pn"
new_git "$P" main >/dev/null 2>&1
put "$P/package.json" '{"name":"pn","packageManager":"pnpm@9.1.0","scripts":{"test:e2e":"echo \"Tests: 1 passed\""}}'
targets ".${TAB}changed"
jsv "$P" plan e2e
line_is "plan e2e, pnpm: pnpm runs the script" "step${TAB}e2e${TAB}e2e (root)${TAB}.${TAB}pnpm run test:e2e"

# =================================================================================================================
# deps-diff
put "$G/pkgs/app/package.json" '{"name":"app","scripts":{"dev":"vite","lint":"eslint .","test":"vitest","check-types":"tsc","test:e2e":"echo \"Tests: 2 passed\""},"dependencies":{"shared":"*","zod":"3.2.0","kleur":"4.1.0"}}'
put "$G/pkgs/shared/package.json" '{"name":"shared","scripts":{"build":"tsc","dev":"tsc -w","typecheck":"tsc --noEmit"}}'
put "$G/pkgs/fresh/package.json" '{"name":"fresh","dependencies":{"ms":"2.1.0"}}'
jsv "$G" deps-diff "$BASE"
code "deps-diff exits 0" 0
eq "deps-diff: ws-graph's rows (changed, added, removed, a new package)" "$(srt)" \
  "pkgs/app${TAB}added${TAB}kleur${TAB}${TAB}4.1.0|pkgs/app${TAB}changed${TAB}zod${TAB}3.0.0${TAB}3.2.0|pkgs/fresh${TAB}new-package${TAB}fresh${TAB}${TAB}|pkgs/shared${TAB}removed${TAB}left-pad${TAB}1.0.0${TAB}"
commit "$G" deps
jsv "$G" deps-diff HEAD
code "deps-diff, nothing changed: exit 0" 0
eq "deps-diff, nothing changed: prints nothing" "$(srt)" ""
S="$W/solo"
new_git "$S" main >/dev/null 2>&1
put "$S/package.json" '{"name":"solo","devDependencies":{"vitest":"1.0.0"}}'
commit "$S" base
SB=$(git -C "$S" rev-parse HEAD)
put "$S/package.json" '{"name":"solo","devDependencies":{"vitest":"2.0.0"},"peerDependencies":{"react":"18.0.0"}}'
jsv "$S" deps-diff "$SB"
eq "deps-diff, one root package" "$(srt)" \
  ".${TAB}added${TAB}react${TAB}${TAB}18.0.0|.${TAB}changed${TAB}vitest${TAB}1.0.0${TAB}2.0.0"
git -C "$S" checkout -q -- package.json

# =================================================================================================================
# paths
jsv "$G" paths
code "paths exits 0" 0
tj=$(trimmed)
if grep -qE '^package manager: +npm$' <<<"$tj"; then ok; else out=$tj; bad "paths: a 'package manager: npm' line"; fi
JO=$(grep -vE '^package manager:' <<<"$tj")
want="JS/TS packages:
pkgs/api  api  scripts: test:e2e
pkgs/app  app  scripts: lint,test,test:e2e  uses: shared
pkgs/docs  docs  scripts:
pkgs/fresh  fresh  scripts:
pkgs/shared  shared  scripts: build,typecheck
pkgs/web  web  scripts: test:e2e  uses: app"
eq "paths: the package manager, then each package with its recognised scripts and workspace deps" "$(trimmed)" "$want"

# =================================================================================================================
# The driver end to end: e2e and paths with VERIFY_STACKS=js
KD="$W/kits/e2e/kit"; mkdir -p "$KD"; cp -R "$CORE/tests/mocks/web/kit/." "$KD/"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$KD/adapter.conf"
printf 'VERIFY_STACKS=js\n' >> "$KD/adapter.conf"
O="$W/drv"
new_git "$O" main >/dev/null 2>&1
put "$O/.gitignore" $'node_modules/\n.agent/'
put "$O/package.json" '{"name":"drv","version":"1.0.0","scripts":{"test:e2e":"echo \"Tests: 1 passed\""}}'
put "$O/package-lock.json" '{"name":"drv","lockfileVersion":3,"packages":{"":{"name":"drv"}}}'
mkdir -p "$O/.kit"; : > "$O/.kit/mock.conf"
commit "$O" fixture
put "$O/src/index.ts" 'export const n = 1;'
av() {  # av <repo> <args>: the core's driver there; output in $out, exit in $rc
  local d=$1; shift
  : > "$CALLS"
  out=$(cd "$d" && KIT_ADAPTER="$KD/adapter.conf" "$AV" "$@" 2>&1 </dev/null); rc=$?
  out=$(sed -E $'s/\033\\[[0-9;]*m//g' <<<"$out")
  if (( SHOW )); then printf '\n$ agent-verify %s\n%s\n' "$*" "$out"; fi
  return 0
}
av "$O" e2e
code "driver e2e, VERIFY_STACKS=js: exits 0" 0
has "driver e2e: the summary says PASS" '^VERIFY e2e: PASS'
if grep -qxF "npm${TAB}run test:e2e${TAB}$O" "$CALLS"; then ok
else out="calls:"$'\n'"$(cat "$CALLS")"$'\n'"$out"; bad "driver e2e: the root's test:e2e ran"; fi

av "$G" paths
code "driver paths, VERIFY_STACKS=js: exits 0" 0
has "driver paths: a js section" '^js:$'
has "driver paths: the module's package lines, indented" '^ +pkgs/app  app  scripts: lint,test,test:e2e  uses: shared$'
has "driver paths: the package manager joins the tool table" '^ +npm +(ok|not installed)'

finish
