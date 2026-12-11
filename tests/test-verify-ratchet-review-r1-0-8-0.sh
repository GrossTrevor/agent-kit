#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # package.json bodies and module bodies are literal text: nothing may expand here
# core-0-8-0-ratchet review round 1 (review.md findings 1-5): each case below failed before the fix.
#   1. js counts answers 3 when npm would also run pre<script> or post<script> (lint, and typecheck's chosen script), so a
#      failing postlint is never held at "0 findings"; end to end with a real npm when there is one (else SKIP).
#   2. js counts answers 3 for any $, ~, { ! or # in a script body (what the shell rewrites before the tool sees it);
#      * ? [ patterns stay countable.
#   3. a workspace whose last WORKSPACE_REPOS match isn't a repo still gets every repo's "lint baseline" line in full.
#   4. `agent-verify ratchet` takes only ^[1-9][0-9]{0,8}$ counts: 010, 08 and 0 are a failed call ("bad output").
#   5. js counts typecheck keys are root-relative with `..` resolved; a path outside the root stays absolute.
# Scratch repos under $WORK, tests/lib.sh's throwaway HOME, stub tools first on PATH. Synthetic data only.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD CI FORCE_COLOR NO_COLOR VERIFY_STAMP AV_ROOT AV_MODE LINT_DIR
TAB=$'\t'
AV="$CORE/bin/agent-verify"
JS="$CORE/lib/stacks/js.sh"
strip() { sed 's/\x1b\[[0-9;]*m//g'; }

for t in semgrep gitleaks make; do printf '#!/usr/bin/env bash\necho 8.19.0\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done

# ---- a js repo for direct `js.sh counts` calls ------------------------------------------------------------------------
JR="$WORK/js"; new_git "$JR" main
mkdir -p "$JR/node_modules/.bin" "$JR/pkgs/hook" "$JR/pkgs/pre" "$JR/pkgs/tc" "$JR/pkgs/tcpre" "$JR/pkgs/own" "$JR/pkgs/ok" \
  "$JR/packages/app"
printf '{"name":"root","private":true}\n' > "$JR/package.json"
cat > "$JR/node_modules/.bin/eslint" <<'EOF'
#!/usr/bin/env bash
echo '[]'
exit 0
EOF
cat > "$JR/node_modules/.bin/tsc" <<EOF
#!/usr/bin/env bash
echo "src/a.ts(1,1): error TS2322: synthetic"
echo "../lib/src/x.ts(2,3): error TS2322: synthetic"
echo "$JR/packages/lib/src/y.ts(4,5): error TS2322: synthetic"
echo "../../../outside/z.ts(6,7): error TS2322: synthetic"
echo "./src/../src/a.ts(8,9): error TS2322: synthetic"
exit 2
EOF
chmod +x "$JR/node_modules/.bin/eslint" "$JR/node_modules/.bin/tsc"
printf '#!/usr/bin/env bash\n[[ "$1" == --no-install ]] && shift; exec "%s/node_modules/.bin/$1" "${@:2}"\n' "$JR" > "$WORK/bin/npx"
chmod +x "$WORK/bin/npx"
pj() { printf '%s\n' "$2" > "$JR/$1/package.json"; }
pj pkgs/hook '{"name":"h","scripts":{"lint":"eslint .","postlint":"prettier --check ."}}'
pj pkgs/pre '{"name":"p","scripts":{"lint":"eslint .","prelint":"node gen.js"}}'
pj pkgs/ok '{"name":"o","scripts":{"lint":"eslint .","typecheck":"tsc --noEmit"}}'
pj pkgs/tc '{"name":"t","scripts":{"typecheck":"tsc --noEmit","posttypecheck":"node check.js"}}'
pj pkgs/tcpre '{"name":"tp","scripts":{"type-check":"tsc --noEmit","pretype-check":"node gen.js"}}'
pj pkgs/own '{"name":"w","scripts":{"pretypecheck":"node gen.js"}}'
printf '{}\n' > "$JR/pkgs/own/tsconfig.json"
pj packages/app '{"name":"app","private":true,"scripts":{"typecheck":"tsc --noEmit"}}'
counts() {  # counts <kind> <dir>: sets out and rc
  out=$(cd "$JR" && env -u AV_MODE AV_ROOT="$JR" "$JS" counts "$1" "$2" 2>&1); rc=$?
}

# ---- 1. pre/post scripts -----------------------------------------------------------------------------------------------
counts lint pkgs/ok; code "F1 control: lint without hooks counts" 0
counts typecheck pkgs/ok; code "F1 control: typecheck without hooks counts" 0
counts lint pkgs/hook; code "F1: lint with a postlint answers 3" 3
counts lint pkgs/pre; code "F1: lint with a prelint answers 3" 3
counts typecheck pkgs/tc; code "F1: typecheck with a posttypecheck answers 3" 3
counts typecheck pkgs/tcpre; code "F1: type-check with a pretype-check answers 3" 3
counts typecheck pkgs/own; code "F1: the module's own tsc step runs no npm hooks, so a pretypecheck doesn't matter" 0

# end to end: a failing postlint must fail the lint step, not hold it (needs a real npm)
if command -v npm >/dev/null 2>&1; then
  K="$WORK/kit/kit"; mkdir -p "$K"
  cp -R "$CORE/tests/mocks/web/kit/." "$K/"
  grep -vE '^(VERIFY_STACKS|FORMATTERS)=py' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K/adapter.conf"
  R="$WORK/e1"; new_git "$R" main
  mkdir -p "$R/.kit" "$R/src" "$R/node_modules/.bin"
  : > "$R/.kit/mock.conf"; printf 'node_modules/\n' > "$R/.gitignore"
  printf '{"name":"demo","private":true,"scripts":{"lint":"eslint .","postlint":"prettier --check ."}}\n' > "$R/package.json"
  cp "$JR/node_modules/.bin/eslint" "$R/node_modules/.bin/eslint"
  printf '#!/usr/bin/env bash\necho "[warn] src/app.js"\nexit 1\n' > "$R/node_modules/.bin/prettier"
  chmod +x "$R/node_modules/.bin/prettier"
  printf 'const a = 1\n' > "$R/src/app.js"
  printf '# lint baseline\njs\tlint\t.\tsrc/app.js\t1\n' > "$R/.kit/lint-baseline.tsv"
  git -C "$R" add -A; git -C "$R" commit -qm base; git -C "$R" checkout -q -b feature
  printf 'const a  =  1\n' > "$R/src/app.js"
  run bash -c "cd '$R' && KIT_ADAPTER='$K/adapter.conf' '$AV' fast </dev/null"
  out=$(strip <<<"$out")
  hasnt "F1 e2e: a failing postlint is not held by the ratchet" 'held by the ratchet'
  hasnt "F1 e2e: fast doesn't pass" '^VERIFY fast: PASS'
  has "F1 e2e: the lint step fails" 'lint \(.*\) FAIL|VERIFY fast: FAIL'
else
  echo "# SKIP F1 e2e: no npm on PATH"
fi

# ---- 2. what the shell rewrites ----------------------------------------------------------------------------------------
n=0
for body in 'eslint ${LINT_DIR:-src}' 'eslint $LINT_DIR' 'eslint ~/src' 'eslint src/{a,b}.js' 'eslint !src' 'eslint src # note'; do
  n=$((n + 1)); d="pkgs/sh$n"; mkdir -p "$JR/$d"
  jq -n --arg b "$body" '{name:"s",scripts:{lint:$b}}' > "$JR/$d/package.json"
  counts lint "$d"; code "F2: lint script '$body' answers 3" 3
done
mkdir -p "$JR/pkgs/glob"
pj pkgs/glob '{"name":"g","scripts":{"lint":"eslint src/*.js lib/?.js tests/[ab].js --max-warnings 0"}}'
counts lint pkgs/glob; code "F2 control: * ? [ patterns are expanded by eslint itself, so they count" 0
mkdir -p "$JR/pkgs/tsd"
pj pkgs/tsd '{"name":"td","scripts":{"typecheck":"tsc --noEmit -p $CFG"}}'
counts typecheck pkgs/tsd; code "F2: a typecheck script with a parameter expansion answers 3" 3

# ---- 5. tsc paths ------------------------------------------------------------------------------------------------------
counts typecheck packages/app
code "F5: typecheck counts" 0
has "F5: a package-relative path is prefixed with the package dir" "^packages/app/src/a\.ts${TAB}2$"
has "F5: ../lib/src/x.ts resolves to packages/lib/src/x.ts" "^packages/lib/src/x\.ts${TAB}1$"
has "F5: an absolute path under the root is root-relative, not prefixed again" "^packages/lib/src/y\.ts${TAB}1$"
hasnt "F5: no key keeps a .. segment" '\.\./|/\.\.'
has "F5: a path that escapes the root stays absolute and normalised" "^/.*/outside/z\.ts${TAB}1$"

# ---- 4. leading zeros in the ratchet mode ------------------------------------------------------------------------------
printf '#!/usr/bin/env bash\necho 8.19.0\nexit 0\n' > "$WORK/bin/node"; chmod +x "$WORK/bin/node"
K4="$WORK/kit4/kit"; mkdir -p "$K4"
cp -R "$CORE/tests/mocks/web/kit/." "$K4/"
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$K4/adapter.conf"
echo 'VERIFY_STACKS=@KIT@/kit/z.sh' >> "$K4/adapter.conf"
cat > "$K4/z.sh" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in
  detect) echo "z" ;;
  packages) printf 'a\tpa\nb\tpb\nc\tpc\nd\tpd\n' ;;
  counts)
    [[ "${2:-}" == lint ]] || exit 3
    case ${3:-} in
      a) printf 'src/a.js\t010\n' ;;
      b) printf 'src/b.js\t08\n' ;;
      c) printf 'src/c.js\t0\n' ;;
      d) printf 'src/d.js\t3\n' ;;
    esac ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$K4/z.sh"
R4="$WORK/r4"; new_git "$R4" main
mkdir -p "$R4/.kit"; : > "$R4/.kit/mock.conf"
git -C "$R4" add -A; git -C "$R4" commit -qm base
run bash -c "cd '$R4' && KIT_ADAPTER='$K4/adapter.conf' '$AV' ratchet </dev/null"
report=$(cat "$R4/.agent/ratchet/report.md" 2>/dev/null || true)
out=$report
for p in a b c; do has "F4: package $p with a leading-zero or zero count is a failed call (bad output)" "failed: z lint $p, bad output"; done
hasnt "F4: package d, with a valid count, didn't fail" 'failed: z lint d'
hasnt "F4: no bash octal error" 'value too great for base'
cur=$(cat "$R4/.agent/ratchet/current.tsv" 2>/dev/null || true)
eq "F4: current.tsv holds only the valid row" "$cur" "z${TAB}lint${TAB}d${TAB}src/d.js${TAB}3"
run bash -c "cd '$R4' && KIT_ADAPTER='$K4/adapter.conf' '$AV' ratchet </dev/null"
has "F4: the summary counts one row, and the three failed calls and four typecheck can't-counts" '^RATCHET: 1 rows, .* 7 packages not counted'

# ---- 3. workspace attention with a trailing non-repo --------------------------------------------------------------------
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in --version) echo 1.99.0 ;; *) exit 0 ;; esac
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in version|--version) echo 8.19.0 ;; *) exit 0 ;; esac
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"
K3="$WORK/kit3/kit"; mkdir -p "$K3"; cp -R "$CORE/tests/mocks/workspace/kit/." "$K3/"
WS="$WORK/ws"; mkdir -p "$WS/.wskit" "$WS/src"; printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf"
r="$WS/src/pkga"; mkdir -p "$r/src" "$r/.demo" "$r/.wskit"; git init -q -b dev "$r"
printf 'export const app = 1;\n' > "$r/src/app.js"; : > "$r/.demo/detect"
printf '.\tthe whole repo\n' > "$r/.demo/affected"
printf '%s\n' "step${TAB}test${TAB}unit tests${TAB}.${TAB}echo '# pass 1'" > "$r/.demo/plan-fast"
cp "$r/.demo/plan-fast" "$r/.demo/plan-full"
printf '# b\nstack-demo\tlint\t.\tsrc/app.js\t3\n' > "$r/.wskit/lint-baseline.tsv"
git -C "$r" add -A; git -C "$r" commit -qm base; git -C "$r" checkout -q -b feature/x
printf 'export const app = 2;\n' > "$r/src/app.js"
printf '# b\nstack-demo\tlint\t.\tsrc/app.js\t9\n' > "$r/.wskit/lint-baseline.tsv"
git -C "$r" commit -qam "raise the baseline"
run bash -c "cd '$WS' && KIT_ADAPTER='$K3/adapter.conf' '$AV' full </dev/null"
out=$(strip <<<"$out")
has "F3 control: full names the repo's changed baseline" 'src/pkga: lint baseline: \.wskit/lint-baseline\.tsv'
mkdir -p "$WS/src/zz-notes"
run bash -c "cd '$WS' && KIT_ADAPTER='$K3/adapter.conf' '$AV' full </dev/null"
out=$(strip <<<"$out")
has "F3: with a plain directory sorting last, the baseline line is still there" 'src/pkga: lint baseline: \.wskit/lint-baseline\.tsv'
has "F3: full still passes" '^VERIFY full: PASS'

cd "$WORK" || exit 2
finish
