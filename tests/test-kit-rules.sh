#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and EREs, on purpose
# core-hooks T3 (R21, R22, R30, R32, R35, R36, R40): lib/kit-rules.sh's built-in rule lists and kr_compile, and
# lib/kit-common.sh's kit_protected_test, kit_vendored and kit_policy_files, on both mock kits.
# - Every built-in entry is pinned twice: as design.md writes it (@START@, @END@, cmd:) and as the web kit has it
#   today, expanded (guard-bash.sh:29-30, :40-41, :52, :63, :105; lib-common.sh:205-211). The two pins are checked
#   against each other first, then against what kr_compile builds.
# - kr_compile: built-ins first, then the kit's GUARD_* and PROTECTED_TEST_GLOBS lines, in order, never replacing;
#   @START@ and @END@ expanded, cmd: spaces as [[:space:]]+; each broken shape in KR_BAD with its key and label, or
#   its file and line (R35, R36: the shell guard refuses every command while KR_BAD has an entry; T6 tests that);
#   and no subprocess per entry (R40), counted with the PID counter on a small and a large config.
# - kit_policy_files: order and deduplication in a repo, a linked worktree, a workspace repo, a workspace root and a
#   workspace repo's worktree. kit_protected_test (R21) and kit_vendored (R22) on both mocks.
# Readings this file pins (design.md leaves the exact shapes open):
# - KR_PROD, KR_DB and KR_SNAP hold "label|ERE", HW_FORBIDDEN's form; KR_LOCAL_HOSTS one host an element;
#   KR_TEST_GLOBS globs (an element may hold several, space-separated); KR_ENV_EXEMPT one element per REPO_CONFIG entry
#   ending in .env (the file name, the path, or an ERE for either); KR_BAD one element per broken entry, naming the key
#   and the label, or <file>:<line number in the file>, adapter entries before policy-file lines.
# - kr_compile takes the directory whose policy files apply, and this test runs it from that directory too.
# - kit_protected_test and kit_vendored take <root> <rel> [<cfgroot>]; the workspace cases pass the workspace root,
#   where R25 says the config comes from.
# - kit_policy_files prints the files that exist, one absolute path a line.
# Synthetic data only, built under $WORK at test time. Needs neither the web kit nor this repo's git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export CORE_LIB="$CORE/lib"
unset PROTECTED_TESTS VENDORED_PATHS LOCAL_DB_HOSTS DATABASE_URL  # cfg_get lets the environment win
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
cd "$WORK" || exit 2
mkdir -p "$WORK/plain"  # outside any repo

# kc <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook loads them.
# The two new libraries load when they exist, so that until they do each case fails on its own assertion.
kc() {
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    if [[ -f "$CORE_LIB/kit-common.sh" ]]; then . "$CORE_LIB/kit-common.sh" || exit 99; fi
    if [[ -f "$CORE_LIB/kit-rules.sh" ]]; then . "$CORE_LIB/kit-rules.sh" || exit 99; fi
    need() { declare -F "$1" >/dev/null || { printf "no function %s\n" "$1"; exit 98; }; }
    kr_one() { local -n _a=$1; local e; for e in "${_a[@]}"; do printf "%s\t%s\n" "$1" "$e"; done; }
    kr_dump() { local n d k; for n in KR_PROD KR_DB KR_SNAP KR_LOCAL_HOSTS KR_ENV_EXEMPT KR_TEST_GLOBS KR_BAD; do
        d=$(declare -p "$n" 2>/dev/null) || { printf "%s\t<unset>\n" "$n"; continue; }
        k=${d#declare -}; k=${k%% *}
        if [[ "$k" == *a* ]]; then kr_one "$n"; else printf "%s\t<not an indexed array>\n" "$n"; fi
      done; printf "KR_DUMP\tdone\n"; }
    '"$body" _ "$@"
}
COMPILE='need kr_compile; cd "$1" || exit 97; kr_compile "$1"; kr_dump'
dump=""
compile() {  # compile <adapter> <dir> <what>: runs kr_compile in <dir> and keeps its arrays in $dump
  run kc "$1" "$COMPILE" "$2"; dump=$out; code "$3: kr_compile runs" 0
}
lines_of() {  # lines_of <ARRAY>: that array's elements from $dump, one a line, into $got
  local l; got=""
  while IFS= read -r l; do [[ "$l" == "$1"$'\t'* ]] && got+="${l#*$'\t'}"$'\n'; done <<<"$dump"
  got=${got%$'\n'}
}
dumped() { [[ "$dump" == *$'KR_DUMP\tdone'* ]]; }  # the last compile got as far as printing its arrays
arr_eq() {  # arr_eq <what> <ARRAY> <element>...: the array is exactly these, in this order
  local what=$1 n=$2 w=""; shift 2; lines_of "$n"
  (( $# )) && w=$(printf '%s\n' "$@")
  if dumped; then eq "$what" "$got" "$w"; else out=$dump; bad "$what (kr_compile printed no arrays)"; fi
}
leaves() { dumped && ! first_match "$1" "$2"; }  # leaves <command> <ARRAY>: compiled, and no element matches
globs_got() {  # the words of every KR_TEST_GLOBS element, one a line, into $got
  local l all=() w=(); lines_of KR_TEST_GLOBS
  while IFS= read -r l; do [[ -n "$l" ]] || continue; read -ra w <<<"$l"; all+=("${w[@]}"); done <<<"$got"
  got=""; (( ${#all[@]} )) && got=$(printf '%s\n' "${all[@]}")
}
first_match() {  # first_match <command> <ARRAY>: the label of the first element whose ERE matches, into $m
  local c=$1 l ere; lines_of "$2"; m=""
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue; ere=${l#*|}
    if [[ "$c" =~ $ere ]]; then m=${l%%|*}; return 0; fi
  done <<<"$got"
  return 1
}
bad_has() {  # bad_has <what> <text>...: some KR_BAD element holds every <text>
  local what=$1 l t hit; shift; lines_of KR_BAD
  while IFS= read -r l; do
    hit=1; for t in "$@"; do [[ -n "$l" && "$l" == *"$t"* ]] || hit=0; done
    if (( hit )); then ok; return 0; fi
  done <<<"$got"
  out="KR_BAD:"$'\n'"$got"; bad "$what"
}
count_of() { lines_of "$1"; if [[ -z "$got" ]]; then n=0; else n=$(grep -c '' <<<"$got"); fi; }
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
mk() { mkdir -p "${1%/*}"; printf '%s\n' "${@:2}" > "$1"; }  # mk <file> <line>...
web_repo() {  # web_repo <dir>: a repo the web mock is on in (its ENABLE_MARKER committed), on main
  new_git "$1"; mkdir -p "$1/.kit"; printf 'SPECS_DIR=docs/specs\n%s\n' "${2:-}" > "$1/.kit/mock.conf"; commit "$1" marker
}
ws_root() {  # ws_root <dir> [<config line>]: a workspace the workspace mock is on in, with repos src/a and src/b
  mkdir -p "$1/.wskit"; printf 'BASE_BRANCH=main\n%s\n' "${2:-}" > "$1/.wskit/kit.conf"
  new_git "$1/src/a"; new_git "$1/src/b"
}
kit_copy() {  # kit_copy <name> <adapter> <line>...: $WORK/kits/<name>/kit/adapter.conf, a copy with lines appended
  mkdir -p "$WORK/kits/$1/kit"; cp "$2" "$WORK/kits/$1/kit/adapter.conf"
  printf '%s\n' "${@:3}" >> "$WORK/kits/$1/kit/adapter.conf"
}

# ==== The pins =====================================================================================================
# The web kit's command start and end (guard-bash.sh:29-30), which @START@ and @END@ stand for.
S='(^|[;&|(`[:space:]]|npx[[:space:]]+|pnpm[[:space:]]+(dlx[[:space:]]+|exec[[:space:]]+)?|yarn[[:space:]]+(dlx[[:space:]]+)?|bunx[[:space:]]+)'
E='([[:space:]]|$)'
# design.md, "Built-in rules" (core-workflow D-10: A), exactly as written there.
DESIGN_PROD=(
  'Package publish|re:@START@(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish@END@|@START@gh[[:space:]]+release[[:space:]]+create@END@'
  'Production migration|re:@START@prisma[[:space:]]+migrate[[:space:]]+(deploy|resolve)@END@'
)
DESIGN_DB=(
  'Prisma reset or push|cmd:prisma migrate (reset|dev)'
  'Prisma db push or execute|cmd:prisma db (push|execute)'
  'Drizzle push or drop|cmd:drizzle-kit (push|migrate|drop)'
  'Knex migration|cmd:knex migrate:(latest|rollback|up|down)'
  'Sequelize migration|cmd:sequelize db:(migrate|drop|seed)'
  'TypeORM migration|cmd:typeorm (migration:run|schema:drop)'
)
DESIGN_SNAP=(
  'Test snapshot rewrite|re:(vitest|jest|playwright[[:space:]]+test|(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+test[^|;&]*)[^|;&]*[[:space:]](-u|--update|--updateSnapshot|--update-snapshots)([[:space:]=]|$)'
)
DESIGN_HOSTS='localhost 127.0.0.1 0.0.0.0 ::1 db postgres mysql mongo redis host.docker.internal'
DESIGN_GLOB_LINES=(  # design.md, "Built-in protected-test globs"
  '*.test.ts *.test.tsx *.test.js *.test.jsx *.test.mts *.test.mjs'
  '*.spec.ts *.spec.tsx *.spec.js *.spec.jsx *.e2e.ts *.e2e.js'
  '*/__tests__/* __tests__/* */__snapshots__/* *.snap'
  'e2e/* */e2e/* tests/* */tests/* test/* */test/*'
  'test_*.py */test_*.py *_test.py'
  'formal/*.cfg'
)
# The web kit today, expanded: guard-bash.sh:41, :40, :63 (one ERE), :105, :52; lib-common.sh:206-211.
WEB_PROD=(
  "Package publish|${S}(npm|pnpm|yarn|bun)[[:space:]]+(npm[[:space:]]+)?publish${E}|${S}gh[[:space:]]+release[[:space:]]+create${E}"
  "Production migration|${S}prisma[[:space:]]+migrate[[:space:]]+(deploy|resolve)${E}"
)
WEB_DESTRUCTIVE="${S}(prisma[[:space:]]+(migrate[[:space:]]+(reset|dev)|db[[:space:]]+(push|execute))|drizzle-kit[[:space:]]+(push|migrate|drop)|knex[[:space:]]+migrate:(latest|rollback|up|down)|sequelize[[:space:]]+db:(migrate|drop|seed)|typeorm[[:space:]]+(migration:run|schema:drop))${E}"
WEB_SNAP='(vitest|jest|playwright[[:space:]]+test|(npm|pnpm|yarn|bun)([[:space:]]+run)?[[:space:]]+test[^|;&]*)[^|;&]*[[:space:]](-u|--update|--updateSnapshot|--update-snapshots)([[:space:]=]|$)'
WEB_HOSTS='localhost 127.0.0.1 0.0.0.0 ::1 db postgres mysql mongo redis host.docker.internal'
WEB_CASES=(
  '*.test.ts|*.test.tsx|*.test.js|*.test.jsx|*.test.mts|*.test.mjs'
  '*.spec.ts|*.spec.tsx|*.spec.js|*.spec.jsx|*.e2e.ts|*.e2e.js'
  '*/__tests__/*|__tests__/*|*/__snapshots__/*|*.snap'
  'e2e/*|*/e2e/*|tests/*|*/tests/*|test/*|*/test/*'
  'test_*.py|*/test_*.py|*_test.py'
  'formal/*.cfg'
)
# design.md's "Mock kit additions", as appended to the mocks by T1.
WEB_ADD_PROD='mock hosting deploy|re:@START@mockhost[[:space:]]+deploy[^|;&]*--prod'
WEB_ADD_DB='mock schema reset|cmd:mockorm reset'
WEB_ADD_HOST='devdb.mock'
WEB_ADD_SNAP='mock snapshot rewrite|cmd:mocktest --rebaseline'
WEB_ADD_GLOB='*.mockspec'
WS_ADD_PROD='publishing a workspace release|cmd:wsctl (release|publish)'
WS_ADD_GLOB='*/checks/*.t'

expand() {  # expand <entry>: design.md's compile rule, applied by hand, into $x
  local l=${1%%|*} p=${1#*|}
  case "$p" in
    cmd:*) p=${p#cmd:}; p="@START@(${p// /[[:space:]]+})@END@" ;;
    re:*) p=${p#re:} ;;
  esac
  p=${p//@START@/"$S"}; p=${p//@END@/"$E"}
  x="$l|$p"
}

# The two pins agree with each other, so what follows tests the code and not a typo in this file.
for i in "${!DESIGN_PROD[@]}"; do expand "${DESIGN_PROD[$i]}"; eq "pin: design.md's '${DESIGN_PROD[$i]%%|*}' is the web kit's rule" "$x" "${WEB_PROD[$i]}"; done
expand "${DESIGN_SNAP[0]}"; eq "pin: design.md's snapshot rule is the web kit's" "$x" "Test snapshot rewrite|$WEB_SNAP"
eq "pin: design.md's local hosts are the web kit's" "$DESIGN_HOSTS" "$WEB_HOSTS"
DESIGN_GLOBS=() WEB_GLOBS=()
for l in "${DESIGN_GLOB_LINES[@]}"; do read -ra w <<<"$l"; DESIGN_GLOBS+=("${w[@]}"); done
for l in "${WEB_CASES[@]}"; do IFS='|' read -ra w <<<"$l"; WEB_GLOBS+=("${w[@]}"); done
eq "pin: design.md's protected-test globs are lib-common.sh:205-211's, in order" "${DESIGN_GLOBS[*]}" "${WEB_GLOBS[*]}"
eq "pin: 26 built-in protected-test globs" "${#DESIGN_GLOBS[@]}" 26
EXP_PROD=() EXP_DB=() EXP_SNAP=()
for e in "${DESIGN_PROD[@]}"; do expand "$e"; EXP_PROD+=("$x"); done
for e in "${DESIGN_DB[@]}"; do expand "$e"; EXP_DB+=("$x"); done
for e in "${DESIGN_SNAP[@]}"; do expand "$e"; EXP_SNAP+=("$x"); done
read -ra EXP_HOSTS <<<"$DESIGN_HOSTS"
# The destructive-tool entries, split one per tool, still decide exactly as the web kit's one ERE does.
DB_YES=('prisma migrate reset' 'npx prisma migrate dev --name x' 'prisma db push' 'pnpm exec prisma db execute --file a.sql'
  'drizzle-kit push' 'drizzle-kit migrate' 'bunx drizzle-kit drop' 'knex migrate:latest' 'knex migrate:rollback'
  'knex migrate:up' 'knex migrate:down' 'sequelize db:migrate' 'sequelize db:drop' 'sequelize db:seed'
  'typeorm migration:run' 'echo go; typeorm schema:drop')
DB_NO=('prisma migrate status' 'prisma generate' 'drizzle-kit generate' 'knex seed:run' 'typeorm migration:generate'
  'sequelize db:migrate:status' 'echo prismamigrate reset')
for c in "${DB_YES[@]}"; do if [[ "$c" =~ $WEB_DESTRUCTIVE ]]; then ok; else out=$c; bad "pin: the web kit's destructive ERE matches '$c'"; fi; done
for c in "${DB_NO[@]}"; do if [[ "$c" =~ $WEB_DESTRUCTIVE ]]; then out=$c; bad "pin: the web kit's destructive ERE leaves '$c'"; else ok; fi; done

# The mocks carry design.md's additions (T1), read from the files now.
web_conf=$(<"$WEB_A"); ws_conf=$(<"$WS_A")
for l in "GUARD_PROD_RULES=$WEB_ADD_PROD" "GUARD_DESTRUCTIVE_DB=$WEB_ADD_DB" "GUARD_LOCAL_DB_HOSTS=$WEB_ADD_HOST" \
  "GUARD_SNAPSHOT_RULES=$WEB_ADD_SNAP" "PROTECTED_TEST_GLOBS=$WEB_ADD_GLOB"; do
  if [[ $'\n'"$web_conf"$'\n' == *$'\n'"$l"$'\n'* ]]; then ok; else out=$l; bad "the web mock has design.md's line"; fi
done
for l in "GUARD_PROD_RULES=$WS_ADD_PROD" "PROTECTED_TEST_GLOBS=$WS_ADD_GLOB"; do
  if [[ $'\n'"$ws_conf"$'\n' == *$'\n'"$l"$'\n'* ]]; then ok; else out=$l; bad "the workspace mock has design.md's line"; fi
done

# ==== kr_compile on the web mock: built-ins first, then the kit's lines =============================================
if [[ -f "$CORE/lib/kit-rules.sh" ]]; then ok; else out=""; bad "lib/kit-rules.sh exists"; fi
compile "$WEB_A" "$WORK/plain" "web mock"
expand "$WEB_ADD_PROD"; arr_eq "web KR_PROD: the two built-in rules, then the kit's" KR_PROD "${EXP_PROD[@]}" "$x"
expand "$WEB_ADD_DB"; arr_eq "web KR_DB: the six built-in tools, then the kit's (cmd: in command position)" KR_DB "${EXP_DB[@]}" "$x"
eq "the kit's cmd: entry, written out" "$x" "mock schema reset|${S}(mockorm[[:space:]]+reset)${E}"
expand "$WEB_ADD_SNAP"; arr_eq "web KR_SNAP: the built-in rule, then the kit's" KR_SNAP "${EXP_SNAP[@]}" "$x"
arr_eq "web KR_LOCAL_HOSTS: the ten built-in hosts, then the kit's" KR_LOCAL_HOSTS "${EXP_HOSTS[@]}" "$WEB_ADD_HOST"
globs_got; eq "web KR_TEST_GLOBS: the 26 built-in globs, then the kit's" "$got" "$(printf '%s\n' "${DESIGN_GLOBS[@]}" "$WEB_ADD_GLOB")"
arr_eq "web KR_ENV_EXEMPT: no REPO_CONFIG entry ends in .env, so none" KR_ENV_EXEMPT
arr_eq "web KR_BAD: a clean adapter has no broken entry" KR_BAD
for a in KR_PROD KR_DB KR_SNAP; do lines_of "$a"
  if ! dumped || [[ -z "$got" || "$got" == *@START@* || "$got" == *@END@* ]]; then out=$got; bad "$a has no @START@ or @END@ left"; else ok; fi
done
# What the compiled lists decide (the guard matches each ERE with [[ =~ ]], in-process).
PROD_YES=('npm publish' 'pnpm publish --tag next' 'echo ok; yarn npm publish' 'bun publish' 'gh release create v1.0.0'
  'npx prisma migrate deploy' 'pnpm exec prisma migrate resolve --applied 1' 'mockhost deploy --prod')
PROD_NO=('npm run build' 'npm publishing-notes' 'prisma migrate status' 'gh release list' 'mockhost deploy' 'ls')
for c in "${PROD_YES[@]}"; do if first_match "$c" KR_PROD; then ok; else out=$c; bad "web KR_PROD blocks '$c'"; fi; done
for c in "${PROD_NO[@]}"; do if leaves "$c" KR_PROD; then ok; else out="$c: $m"; bad "web KR_PROD leaves '$c'"; fi; done
first_match 'npm publish' KR_PROD; eq "a publish is labelled as design.md labels it" "$m" "Package publish"
first_match 'prisma migrate deploy' KR_PROD; eq "a production migration is labelled as design.md labels it" "$m" "Production migration"
for c in "${DB_YES[@]}"; do if first_match "$c" KR_DB; then ok; else out=$c; bad "web KR_DB catches '$c', as the web kit does"; fi; done
for c in "${DB_NO[@]}"; do if leaves "$c" KR_DB; then ok; else out="$c: $m"; bad "web KR_DB leaves '$c', as the web kit does"; fi; done
first_match 'mockorm reset --force' KR_DB; eq "the kit's destructive tool is caught, by its label" "$m" "mock schema reset"
SNAP_YES=('vitest -u' 'npx jest --updateSnapshot' 'playwright test --update-snapshots' 'pnpm test -- -u' 'npm run test --update')
SNAP_NO=('vitest run' 'jest --coverage' 'npm test' 'playwright test')
for c in "${SNAP_YES[@]}"; do if first_match "$c" KR_SNAP; then ok; else out=$c; bad "web KR_SNAP catches '$c'"; fi; done
for c in "${SNAP_NO[@]}"; do if leaves "$c" KR_SNAP; then ok; else out="$c: $m"; bad "web KR_SNAP leaves '$c'"; fi; done
first_match 'mocktest --rebaseline' KR_SNAP; eq "the kit's snapshot rule is caught, by its label" "$m" "mock snapshot rewrite"

# ==== kr_compile on the workspace mock ==============================================================================
compile "$WS_A" "$WORK/plain" "workspace mock"
expand "$WS_ADD_PROD"; arr_eq "workspace KR_PROD: the built-in rules, then the kit's (no action-script rule here)" KR_PROD "${EXP_PROD[@]}" "$x"
eq "the workspace's cmd: entry, written out" "$x" "publishing a workspace release|${S}(wsctl[[:space:]]+(release|publish))${E}"
arr_eq "workspace KR_DB: the built-in tools only" KR_DB "${EXP_DB[@]}"
arr_eq "workspace KR_SNAP: the built-in rule only" KR_SNAP "${EXP_SNAP[@]}"
arr_eq "workspace KR_LOCAL_HOSTS: the built-in hosts only" KR_LOCAL_HOSTS "${EXP_HOSTS[@]}"
globs_got; eq "workspace KR_TEST_GLOBS: the built-in globs, then the kit's" "$got" "$(printf '%s\n' "${DESIGN_GLOBS[@]}" "$WS_ADD_GLOB")"
arr_eq "workspace KR_ENV_EXEMPT: none" KR_ENV_EXEMPT
arr_eq "workspace KR_BAD: none" KR_BAD
for c in 'wsctl release 1.2' 'make all && wsctl publish'; do
  if first_match "$c" KR_PROD; then ok; else out=$c; bad "workspace KR_PROD blocks '$c'"; fi
done
if leaves 'wsctl status' KR_PROD; then ok; else out=$m; bad "workspace KR_PROD leaves 'wsctl status'"; fi
first_match 'npm publish' KR_PROD; eq "the built-in publish rule holds in the workspace kit too" "$m" "Package publish"

# ==== Adding, never replacing: two lines a key, cmd: spaces, @START@/@END@ more than once ===========================
kit_copy more "$WEB_A" 'GUARD_PROD_RULES=second prod|cmd:prodtool ship it' \
  'GUARD_PROD_RULES=expanded twice|re:@START@foo@END@|@START@bar[[:space:]]baz@END@' \
  'GUARD_LOCAL_DB_HOSTS=a.mock b.mock' 'GUARD_LOCAL_DB_HOSTS=c.mock' 'PROTECTED_TEST_GLOBS=*.check'
compile "$WORK/kits/more/kit/adapter.conf" "$WORK/plain" "two lines a key"
expand "$WEB_ADD_PROD"; p1=$x
arr_eq "KR_PROD: built-ins, then every kit line in the adapter's order" KR_PROD "${EXP_PROD[@]}" "$p1" \
  "second prod|${S}(prodtool[[:space:]]+ship[[:space:]]+it)${E}" "expanded twice|${S}foo${E}|${S}bar[[:space:]]baz${E}"
arr_eq "KR_LOCAL_HOSTS: built-ins, then the kit's, a line split on spaces" KR_LOCAL_HOSTS "${EXP_HOSTS[@]}" devdb.mock a.mock b.mock c.mock
globs_got; eq "KR_TEST_GLOBS: built-ins, then both kit globs" "$got" "$(printf '%s\n' "${DESIGN_GLOBS[@]}" '*.mockspec' '*.check')"
arr_eq "KR_BAD: still none" KR_BAD

# ==== KR_ENV_EXEMPT: one per REPO_CONFIG entry whose name ends in .env =============================================
exempt_covers() {  # exempt_covers <name> <path>: some KR_ENV_EXEMPT element is the name, the path, or an ERE for either
  local e re; lines_of KR_ENV_EXEMPT
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    [[ "$e" == "$1" || "$e" == "$2" ]] && return 0
    re="^($e)\$"; [[ "$1" =~ $re || "$2" =~ $re ]] && return 0
  done <<<"$got"
  return 1
}
mkdir -p "$WORK/kits/envcfg/kit" "$WORK/kits/defcfg/kit"
printf '%s\n' 'KIT_NAME=envcfg' 'ENABLE_MARKER=.kit/verify.env' 'REPO_CONFIG=.kit/verify.env' \
  'REPO_CONFIG=.agent/verify.local.env' 'REPO_CONFIG=.kit/other.conf' > "$WORK/kits/envcfg/kit/adapter.conf"
compile "$WORK/kits/envcfg/kit/adapter.conf" "$WORK/plain" "the web kit's config names"
count_of KR_ENV_EXEMPT; eq "two of the three REPO_CONFIG entries end in .env: two exceptions" "$n" 2
if exempt_covers verify.env .kit/verify.env; then ok; else out=$got; bad "verify.env is an exception"; fi
if exempt_covers verify.local.env .agent/verify.local.env; then ok; else out=$got; bad "verify.local.env is an exception"; fi
if dumped && ! exempt_covers keys.env .kit/keys.env; then ok; else out=$got; bad "keys.env isn't an exception"; fi
if dumped && ! exempt_covers other.conf .kit/other.conf; then ok; else out=$got; bad "other.conf isn't one"; fi
printf 'KIT_NAME=defcfg\n' > "$WORK/kits/defcfg/kit/adapter.conf"
compile "$WORK/kits/defcfg/kit/adapter.conf" "$WORK/plain" "the default REPO_CONFIG"
count_of KR_ENV_EXEMPT; eq "the default REPO_CONFIG (.kit/kit.env, .agent/kit.local.env): two exceptions" "$n" 2
if exempt_covers kit.env .kit/kit.env && exempt_covers kit.local.env .agent/kit.local.env; then ok; else out=$got; bad "the defaults' names are the exceptions"; fi

# ==== R35: each broken shape lands in KR_BAD with its key and label =================================================
kit_copy broken "$WEB_A" 'GUARD_PROD_RULES=no bar at all' 'GUARD_SNAPSHOT_RULES=wrong kind|grep -u' \
  'GUARD_DESTRUCTIVE_DB=open paren|re:(unclosed' 'GUARD_PROD_RULES=cmd open paren|cmd:tool (open' \
  'GUARD_SNAPSHOT_RULES=bad interval|re:a{2,1}' 'GUARD_PROD_RULES=still good|cmd:goodtool go'
BK="$WORK/kits/broken/kit/adapter.conf"
compile "$BK" "$WORK/plain" "a broken adapter"
bad_has "no | at all: KR_BAD names GUARD_PROD_RULES and the entry" GUARD_PROD_RULES 'no bar at all'
bad_has "neither cmd: nor re:: KR_BAD names GUARD_SNAPSHOT_RULES and the label" GUARD_SNAPSHOT_RULES 'wrong kind'
bad_has "an re: ERE that doesn't compile: KR_BAD names GUARD_DESTRUCTIVE_DB and the label" GUARD_DESTRUCTIVE_DB 'open paren'
bad_has "a cmd: entry whose ERE doesn't compile: KR_BAD names the key and the label" GUARD_PROD_RULES 'cmd open paren'
bad_has "a bad interval: KR_BAD names the key and the label" GUARD_SNAPSHOT_RULES 'bad interval'
count_of KR_BAD; eq "five broken entries, five KR_BAD entries (the good one isn't one)" "$n" 5
lines_of KR_PROD
if [[ "$got" == *"still good|"* ]]; then ok; else out=$got; bad "a good kit entry next to broken ones still compiles"; fi
kit_copy wsbroken "$WS_A" 'GUARD_PROD_RULES=ws broken|re:[z-a]'
compile "$WORK/kits/wsbroken/kit/adapter.conf" "$WORK/plain" "a broken workspace adapter"
bad_has "workspace mock: a broken GUARD_PROD_RULES entry is in KR_BAD" GUARD_PROD_RULES 'ws broken'

# ==== R36: a policy-file line that isn't an ERE, with its file and line number ======================================
BR="$WORK/bad/repo"; web_repo "$BR"
mk "$BR/.kit/deny-commands" '# a comment, not a pattern' '^safe-cmd( |$)' '(unclosed' '' '[[:space:]]ok$'
compile "$WEB_A" "$BR" "a broken deny-commands line"
count_of KR_BAD; eq "one broken line, one KR_BAD entry (comments, blanks and good lines aren't)" "$n" 1
bad_has "KR_BAD names the deny-commands file and the line's number in it" "$BR/.kit/deny-commands:3"
mk "$BR/.agent/allow-commands" '^fine' 'a{2,1}'
compile "$BK" "$BR" "a broken adapter and broken policy lines"
count_of KR_BAD; eq "five adapter entries and two policy lines" "$n" 7
bad_has "the allow-commands line is named too" "$BR/.agent/allow-commands:2"
lines_of KR_BAD; head5=$(head -n 5 <<<"$got")
tail2=$(tail -n 2 <<<"$got")
if [[ -n "$head5" && "$head5" != *deny-commands* && "$head5" != *allow-commands* && "$tail2" == *-commands:*-commands:* ]]; then ok; else out=$got; bad "adapter entries come before policy-file lines"; fi
BW="$WORK/bad/ws"; ws_root "$BW"
mk "$BW/.agent/allow-commands" '^ok' '[z-a]'
mk "$HOME/.config/mock-workspace-kit/deny-commands" '(open'
compile "$WS_A" "$BW/src/a" "workspace: broken lines at the workspace root and in the global list"
bad_has "workspace: the root's .agent/allow-commands line" "$BW/.agent/allow-commands:2"
bad_has "workspace: the global deny-commands line" "$HOME/.config/mock-workspace-kit/deny-commands:1"
count_of KR_BAD; eq "workspace: two broken lines, two entries" "$n" 2
compile "$WS_A" "$WORK/plain" "workspace, outside any repo"
bad_has "the global list applies outside any repo too" "$HOME/.config/mock-workspace-kit/deny-commands:1"
rm -f "$HOME/.config/mock-workspace-kit/deny-commands"

# ==== R40: compiled once, in bash, with no subprocess per entry =====================================================
# The PID counter: every fork takes the next PID, so (PID after) - (PID before) - 1 counts the processes kr_compile
# started. A small and a large config must start about as many; one fork per entry would add hundreds.
cat > "$WORK/forks.sh" <<'EOF'
set -uo pipefail
. "$CORE_LIB/adapter.sh" || exit 99
. "$CORE_LIB/common.sh" || exit 99
if [[ -f "$CORE_LIB/kit-common.sh" ]]; then . "$CORE_LIB/kit-common.sh" || exit 99; fi
if [[ -f "$CORE_LIB/kit-rules.sh" ]]; then . "$CORE_LIB/kit-rules.sh" || exit 99; fi
if [[ -n "${KR_FAKE:-}" ]]; then  # the control: a compiler with one subshell per entry, which the probe must see
  kr_compile() { local l v; KR_PROD=(); KR_BAD=(); ka_val v GUARD_PROD_RULES
    while IFS= read -r l; do KR_PROD+=("$(printf '%s' "$l")"); done <<<"$v"; }
fi
declare -F kr_compile >/dev/null || { echo "no function kr_compile"; exit 98; }
cd "$1" || exit 97
export HOME=$2
size() { declare -p "$1" >/dev/null 2>&1 || { echo unset; return; }; local -n _x=$1; echo "${#_x[@]}"; }
a=$(echo "$BASHPID"); kr_compile "$1" >/dev/null 2>&1; b=$(echo "$BASHPID")
printf 'forks=%s prod=%s bad=%s\n' "$((b - a - 1))" "$(size KR_PROD)" "$(size KR_BAD)"
EOF
kit_copy small "$WEB_A"
mkdir -p "$WORK/kits/big/kit"; cp "$WEB_A" "$WORK/kits/big/kit/adapter.conf"
{ for i in $(seq 1 300); do printf 'GUARD_PROD_RULES=generated rule %s|cmd:gentool%s run\n' "$i" "$i"; done
  for i in $(seq 1 100); do
    printf 'GUARD_DESTRUCTIVE_DB=gen db %s|re:@START@gendb%s[[:space:]]+wipe@END@\n' "$i" "$i"
    printf 'GUARD_SNAPSHOT_RULES=gen snap %s|cmd:gensnap%s -u\n' "$i" "$i"
    printf 'GUARD_LOCAL_DB_HOSTS=h%s.mock\nPROTECTED_TEST_GLOBS=*.gen%s\n' "$i" "$i"
  done; } >> "$WORK/kits/big/kit/adapter.conf"
mk "$WORK/home-small/.config/mock-web-kit/deny-commands" '^gencmd( |$)'
mk "$WORK/home-small/.config/mock-web-kit/allow-commands" '^genok( |$)'
mkdir -p "$WORK/home-big/.config/mock-web-kit"
for i in $(seq 1 300); do printf '^gencmd%s( |$)\n' "$i"; done > "$WORK/home-big/.config/mock-web-kit/deny-commands"
for i in $(seq 1 300); do printf '^genok%s( |$)\n' "$i"; done > "$WORK/home-big/.config/mock-web-kit/allow-commands"
forks() {  # forks <small|big> [KR_FAKE=1]: the probe's line for that config, into $fl
  run env "${@:2}" KIT_ADAPTER="$WORK/kits/$1/kit/adapter.conf" bash "$WORK/forks.sh" "$WORK/plain" "$WORK/home-$1"; fl=$out
}
num() { local v=${fl#*"$1"=}; v=${v%% *}; echo "$v"; }
forks big KR_FAKE=1; fb=$(num forks); forks small KR_FAKE=1; fs=$(num forks)
if (( fb - fs >= 250 )); then ok; else out="small: $fs, big: $fb"; bad "the probe sees a compiler that forks once per entry"; fi
forks big; code "kr_compile on 1300 adapter entries and 600 policy lines" 0
eq "and all of them compile: 2 built-in, 1 mock and 300 generated production rules, nothing broken" "$fl" "forks=$(num forks) prod=303 bad=0"
tries=0 r40=""
while (( tries < 3 )); do
  tries=$((tries + 1))
  forks small; fs=$(num forks); forks big; fb=$(num forks)
  [[ "$fs" =~ ^-?[0-9]+$ && "$fb" =~ ^-?[0-9]+$ ]] || { r40="no count (small: $fl)"; break; }
  if (( fb - fs < 60 )); then r40=ok; break; fi
  r40="small config: $fs processes, large: $fb"
done
if [[ "$r40" == ok ]]; then ok; else out=$r40; bad "R40: kr_compile starts no process per entry (a large config starts about as many as a small one)"; fi
R39_BAD='\$\(ka_(get|list)|< <\(ka_(get|list)|ka_(get|list)[^|;&]*\|($|[^|])'
if [[ -f "$CORE/lib/kit-rules.sh" ]]; then out=$(<"$CORE/lib/kit-rules.sh"); hasnt "lib/kit-rules.sh reads adapter keys with ka_val only (R39, R40)" "$R39_BAD"
else out=""; bad "lib/kit-rules.sh exists, to read"; fi

# ==== kit_policy_files: order and deduplication (R30, R32) ==========================================================
POL='need kit_policy_files; kit_policy_files "$1" "$2"'
GW="$HOME/.config/mock-web-kit"; GS="$HOME/.config/mock-workspace-kit"
PR="$WORK/pol/repo"; web_repo "$PR"; mkdir -p "$PR/sub/deeper"
mk "$PR/.kit/deny-commands" '^x1'; mk "$PR/.agent/deny-commands" '^x2'; mk "$GW/deny-commands" '^x3'
mk "$PR/.agent/allow-commands" '^y1'
run kc "$WEB_A" "$POL" "$PR/sub/deeper" deny-commands
eq "repo: <C>/, then .agent/, then the global list; the main checkout is the repo, so each once" "$out" \
  "$PR/.kit/deny-commands"$'\n'"$PR/.agent/deny-commands"$'\n'"$GW/deny-commands"
run kc "$WEB_A" "$POL" "$PR" allow-commands
eq "repo: only the files that exist (allow-commands)" "$out" "$PR/.agent/allow-commands"
git -C "$PR" worktree add -q -b wt "$WORK/pol/wt"; PT="$WORK/pol/wt"
mk "$PT/.kit/deny-commands" '^x4'; mk "$PT/.agent/deny-commands" '^x5'
run kc "$WEB_A" "$POL" "$PT" deny-commands
eq "linked worktree: its own <C>/, the main checkout's, its own .agent/, the main's, then the global" "$out" \
  "$PT/.kit/deny-commands"$'\n'"$PR/.kit/deny-commands"$'\n'"$PT/.agent/deny-commands"$'\n'"$PR/.agent/deny-commands"$'\n'"$GW/deny-commands"
run kc "$WEB_A" "$POL" "$WORK/plain" deny-commands
eq "outside any repo: the global list only" "$out" "$GW/deny-commands"
run kc "$WEB_A" "$POL" "$WORK/plain" allow-commands
eq "outside any repo, no global allow-commands: nothing" "$out" ""

PW="$WORK/pol/ws"; ws_root "$PW"; mkdir -p "$PW/src/a/lib"
mk "$PW/src/a/.wskit/deny-commands" '^z1'; mk "$PW/.wskit/deny-commands" '^z2'
mk "$PW/src/a/.agent/deny-commands" '^z3'; mk "$PW/.agent/deny-commands" '^z4'; mk "$GS/deny-commands" '^z5'
run kc "$WS_A" "$POL" "$PW/src/a/lib" deny-commands
eq "workspace repo: repo <C>/, root <C>/, repo .agent/, root .agent/, global (R32)" "$out" \
  "$PW/src/a/.wskit/deny-commands"$'\n'"$PW/.wskit/deny-commands"$'\n'"$PW/src/a/.agent/deny-commands"$'\n'"$PW/.agent/deny-commands"$'\n'"$GS/deny-commands"
run kc "$WS_A" "$POL" "$PW" deny-commands
eq "workspace root (not a repo): root <C>/, root .agent/, global" "$out" \
  "$PW/.wskit/deny-commands"$'\n'"$PW/.agent/deny-commands"$'\n'"$GS/deny-commands"
run kc "$WS_A" "$POL" "$PW/src/b" deny-commands
eq "another workspace repo: none of src/a's files" "$out" \
  "$PW/.wskit/deny-commands"$'\n'"$PW/.agent/deny-commands"$'\n'"$GS/deny-commands"
git -C "$PW/src/a" worktree add -q -b wt "$WORK/pol/ws-wt"; PWT="$WORK/pol/ws-wt"
mk "$PWT/.agent/deny-commands" '^z6'
run kc "$WS_A" "$POL" "$PWT" deny-commands
eq "workspace worktree outside the root: main <C>/, root <C>/, own .agent/, main .agent/, root .agent/, global" "$out" \
  "$PW/src/a/.wskit/deny-commands"$'\n'"$PW/.wskit/deny-commands"$'\n'"$PWT/.agent/deny-commands"$'\n'"$PW/src/a/.agent/deny-commands"$'\n'"$PW/.agent/deny-commands"$'\n'"$GS/deny-commands"
rm -f "$GW/deny-commands" "$GS/deny-commands"

# ==== kit_protected_test (R21) ======================================================================================
PTB='need "$1"; fn=$1 root=$2 cfg=$3; shift 3
  for rel in "$@"; do if [[ -n "$cfg" ]]; then "$fn" "$root" "$rel" "$cfg"; else "$fn" "$root" "$rel"; fi; printf "%s\t%s\n" "$rel" "$?"; done'
judge() {  # judge <what> <yes|no> <rel>...: the last batch's answer for each <rel>
  local what=$1 want=$2 rel l r; shift 2
  for rel in "$@"; do
    r=""; while IFS= read -r l; do [[ "$l" == "$rel"$'\t'* ]] && r=${l##*$'\t'}; done <<<"$batch"
    if [[ "$want" == yes && "$r" == 0 ]] || [[ "$want" == no && -n "$r" && "$r" != 0 && "$r" != 126 && "$r" != 127 ]]; then ok
    else out="answer: ${r:-none}"$'\n'"$batch"; bad "$what: $rel is $want"; fi
  done
}
ask() { run kc "$1" "$PTB" "$2" "$3" "$4" "${@:5}"; batch=$out; }  # ask <adapter> <fn> <root> <cfgroot or ''> <rel>...
BUILTIN_YES=(src/a.test.ts src/a.test.tsx src/a.test.js src/a.test.jsx src/a.test.mts src/a.test.mjs src/a.spec.ts
  src/a.spec.tsx src/a.spec.js src/a.spec.jsx src/a.e2e.ts src/a.e2e.js src/__tests__/a.js __tests__/a.js
  src/__snapshots__/a.txt a.snap e2e/flow.ts apps/web/e2e/flow.ts tests/run.sh pkg/tests/x.sh test/x.rb pkg/test/x.rb
  test_a.py pkg/test_a.py a_test.py formal/M.cfg formal/model/M.cfg)
BUILTIN_NO=(src/app.ts src/test.ts src/a.test.tsx.bak contest/x.py latest_x.py a_test.pyc formal/M.tla src/a.spec.mjs
  docs/testing.md src/e2e.ts checks/a.t)
TR="$WORK/pt/repo"; web_repo "$TR"
ask "$WEB_A" kit_protected_test "$TR" "" "${BUILTIN_YES[@]}" "${BUILTIN_NO[@]}" pkg/a.mockspec pkg/checks/a.t
judge "web mock, built-in globs" yes "${BUILTIN_YES[@]}"
judge "web mock, built-in globs" no "${BUILTIN_NO[@]}"
judge "web mock, the kit's PROTECTED_TEST_GLOBS adds" yes pkg/a.mockspec
judge "web mock, another kit's glob" no pkg/checks/a.t
TW="$WORK/pt/ws"; ws_root "$TW"
ask "$WS_A" kit_protected_test "$TW/src/a" "$TW" "${BUILTIN_YES[@]}" "${BUILTIN_NO[@]}" pkg/checks/a.t pkg/a.mockspec
judge "workspace mock, built-in globs" yes "${BUILTIN_YES[@]}"
judge "workspace mock, built-in globs" no "${BUILTIN_NO[@]}"
judge "workspace mock, the kit's PROTECTED_TEST_GLOBS adds" yes pkg/checks/a.t
judge "workspace mock, another kit's glob" no pkg/a.mockspec
# A repo's PROTECTED_TESTS replaces both the built-in globs and the kit's.
TP="$WORK/pt/own"; web_repo "$TP" 'PROTECTED_TESTS="checks/*.sh spec/*"'
ask "$WEB_A" kit_protected_test "$TP" "" checks/a.sh spec/x/y.rb src/a.test.ts pkg/a.mockspec tests/run.sh
judge "web mock, the repo's PROTECTED_TESTS" yes checks/a.sh spec/x/y.rb
judge "web mock, PROTECTED_TESTS replaces the built-in and kit globs" no src/a.test.ts pkg/a.mockspec tests/run.sh
TPW="$WORK/pt/ws-own"; ws_root "$TPW" 'PROTECTED_TESTS=unit/*'
ask "$WS_A" kit_protected_test "$TPW/src/a" "$TPW" unit/x.c src/a.test.ts pkg/checks/a.t
judge "workspace mock, PROTECTED_TESTS from the workspace root" yes unit/x.c
judge "workspace mock, PROTECTED_TESTS replaces both" no src/a.test.ts pkg/checks/a.t

# ==== kit_vendored (R22) ============================================================================================
VR="$WORK/vend/repo"; web_repo "$VR" 'VENDORED_PATHS=vendor/ third_party/pkg'
ask "$WEB_A" kit_vendored "$VR" "" vendor/x.js vendor vendor/a/b.c third_party/pkg/a.go third_party/pkg \
  vendors/x.js src/vendor/x.js third_party/other.go third_party/pkgs/a
judge "web mock, VENDORED_PATHS" yes vendor/x.js vendor vendor/a/b.c third_party/pkg/a.go third_party/pkg
judge "web mock, VENDORED_PATHS" no vendors/x.js src/vendor/x.js third_party/other.go third_party/pkgs/a
ask "$WEB_A" kit_vendored "$TR" "" vendor/x.js
judge "web mock, no VENDORED_PATHS: nothing is vendored" no vendor/x.js
VW="$WORK/vend/ws"; ws_root "$VW" 'VENDORED_PATHS=lib/ext'
ask "$WS_A" kit_vendored "$VW/src/a" "$VW" lib/ext/a.c lib/ext lib/extra/a.c src/lib/ext/a.c
judge "workspace mock, VENDORED_PATHS from the workspace root" yes lib/ext/a.c lib/ext
judge "workspace mock, VENDORED_PATHS" no lib/extra/a.c src/lib/ext/a.c
ask "$WS_A" kit_vendored "$TW/src/a" "$TW" lib/ext/a.c
judge "workspace mock, no VENDORED_PATHS: nothing is vendored" no lib/ext/a.c

finish
