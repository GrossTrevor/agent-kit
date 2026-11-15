#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-hooks T2 (R13, R15, R16, R17; R39 for lib/common.sh): lib/kit-common.sh's checkout scope, changed source and
# verify stamp, on both mock kits, and lib/common.sh's switch to ka_val with no change in behaviour:
# - kit_fingerprint's output is pinned on fixed trees (repo and workspace), so the refactor can't move a hash, and
#   kc_config_name still prints exactly the first REPO_CONFIG entry;
# - kh_adapter_ok, kit_scope (a repo, a linked worktree, a workspace root, a workspace repo, a worktree of a workspace
#   repo, inside and outside the workspace), kit_config_dir, kit_test_edits_allowed, kit_merge_base,
#   kit_base_missing_msg, kit_changed_source, kit_scope_fingerprint, kc_repo_fingerprint and KIT_CACHE_EXCLUDE;
# - the stamp: kit_stamp_file|write|ok, its one-line format, D-11 (VERIFY_STAMP empty: no stamp, no fallback path),
#   and kit-status --check reading kit_stamp_write's stamp as "on this exact tree";
# - R17 as a property over 30 generated trees per mock, from a fixed seed.
# Synthetic data only; trees are built under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export CORE_LIB="$CORE/lib"
WEB_A="$CORE/tests/mocks/web/kit/adapter.conf"
WS_A="$CORE/tests/mocks/workspace/kit/adapter.conf"
cd "$WORK" || exit 2

# kc <adapter> <body> [args...]: a child bash with the core's libraries loaded against <adapter>, as a hook loads them.
# lib/kit-common.sh is loaded when it exists, so that until it does each case fails on its own assertion.
kc() {
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_LIB/adapter.sh" || exit 99; . "$CORE_LIB/common.sh" || exit 99
    if [[ -f "$CORE_LIB/kit-common.sh" ]]; then . "$CORE_LIB/kit-common.sh" || exit 99; fi
    '"$body" _ "$@"
}
# falsy <name>: the last run said no (not 0), and not because a function or a library was missing.
falsy() { if (( rc != 0 && rc != 99 && rc != 126 && rc != 127 )); then ok; else bad "$1 (exit $rc, wanted a no)"; fi; }
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
web_repo() {  # web_repo <dir>: a repo the web mock is on in (its ENABLE_MARKER committed), on main
  new_git "$1"; mkdir -p "$1/.kit"; printf 'SPECS_DIR=docs/specs\n' > "$1/.kit/mock.conf"; commit "$1" marker
}
ws_root() {  # ws_root <dir> [<base>]: a workspace the workspace mock is on in, with repos src/a and src/b on <base>
  mkdir -p "$1/.wskit"; printf 'BASE_BRANCH=%s\n' "${2:-main}" > "$1/.wskit/kit.conf"
  new_git "$1/src/a" "${2:-main}"; new_git "$1/src/b" "${2:-main}"
}
# A copy of the workspace mock with VERIFY_STAMP set (design.md: the locked mock itself must keep the gate off).
mkdir -p "$WORK/kits/ws-stamp"; cp -r "$CORE/tests/mocks/workspace/kit" "$WORK/kits/ws-stamp/"
WSS_A="$WORK/kits/ws-stamp/kit/adapter.conf"
printf 'VERIFY_STAMP=.agent/ws-stamp\n' >> "$WSS_A"
SCOPE='kit_scope "$1"; r=$?; printf "rc=%s\nroot=%s\ncfg=%s\nkind=%s\n" "$r" "${KS_ROOT-}" "${KS_CFG-}" "${KS_KIND-}"'

# ==== lib/common.sh: kit_fingerprint is byte-identical before and after the refactor ===============================
# Fixed names and contents, so the hash is a constant. The pins were taken from lib/common.sh as it was before T2
# (git ls-files -co lists untracked files first, then tracked ones; each "<sha256>  <path>" line, hashed again).
fp_tree() {  # fp_tree <dir>
  mkdir -p "$1"; git init -q -b main "$1"
  mkdir -p "$1/.kit" "$1/src" "$1/lib" "$1/docs" "$1/.agent" "$1/.claude/worktrees/t1"
  printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf"
  printf 'export const one = 1;\n' > "$1/src/app.js"
  printf 'echo util\n' > "$1/lib/util.sh"
  printf 'a guide\n' > "$1/docs/guide.txt"
  printf '# notes\n' > "$1/notes.md"
  commit "$1" fixed
  printf 'new file\n' > "$1/src/new.js"             # untracked: counts
  printf 'with a space\n' > "$1/src/with space.txt"
  printf 'state\n' > "$1/.agent/state"              # excluded by the default FINGERPRINT_EXCLUDE
  printf 'wt\n' > "$1/.claude/worktrees/t1/x.js"
  printf 'draft\n' > "$1/docs/draft.txt"
  ln -s /dev/null "$1/masked"                        # not a regular file (a sandbox mask): skipped
  ln -s src/app.js "$1/link.js"                      # a symlink to a regular file: counts, by its target's content
}
FP_REPO_PIN=0209220b2bc7a1aae15dbbaea31cff6c372acc491d8d4cc380f1294237736969
FP_WS_PIN=70a57bea47912e7c46e18f4ad83a24c6f1cfbe09205d66f95e57487a5ded8aed
FP_FX_PIN=5e718c7358eb82fdbb82d5b38860b39c13ac6b509e133b894b0d89aee586716c
FP="$WORK/fp/repo"; fp_tree "$FP"
indep=$( cd "$FP" && sha256sum link.js src/new.js "src/with space.txt" .kit/mock.conf lib/util.sh src/app.js | sha256sum | cut -d' ' -f1 )
eq "the repo pin is the documented formula (untracked, then tracked; excluded and non-regular paths left out)" "$indep" "$FP_REPO_PIN"
run kc "$WEB_A" 'kit_fingerprint "$1"' "$FP"; code "kit_fingerprint on a repo" 0
eq "kit_fingerprint on a fixed repo tree is the pinned hash" "$out" "$FP_REPO_PIN"
# A kit's own FINGERPRINT_EXCLUDE is still the one read.
mkdir -p "$WORK/kits/fx/kit"; cp "$WEB_A" "$WORK/kits/fx/kit/adapter.conf"; printf 'FINGERPRINT_EXCLUDE=^lib/\n' >> "$WORK/kits/fx/kit/adapter.conf"
indep=$( cd "$FP" && sha256sum .agent/state .claude/worktrees/t1/x.js docs/draft.txt link.js src/new.js "src/with space.txt" \
  .kit/mock.conf docs/guide.txt notes.md src/app.js | sha256sum | cut -d' ' -f1 )
eq "the FINGERPRINT_EXCLUDE=^lib/ pin is the documented formula" "$indep" "$FP_FX_PIN"
run kc "$WORK/kits/fx/kit/adapter.conf" 'kit_fingerprint "$1"' "$FP"
eq "kit_fingerprint reads the kit's FINGERPRINT_EXCLUDE: the pinned hash" "$out" "$FP_FX_PIN"

FW="$WORK/fp/ws"
mkdir -p "$FW/.wskit" "$FW/src/notrepo"; printf 'BASE_BRANCH=main\n' > "$FW/.wskit/kit.conf"; printf 'not in a repo\n' > "$FW/src/notrepo/f.txt"
new_git "$FW/src/a"; mkdir -p "$FW/src/a/docs"; printf 'a\n' > "$FW/src/a/a.js"; commit "$FW/src/a" a
printf 'n\n' > "$FW/src/a/new.txt"; printf 'x\n' > "$FW/src/a/docs/x.txt"
new_git "$FW/src/b"; mkdir -p "$FW/src/b/lib"; printf 'b\n' > "$FW/src/b/lib/b.sh"; commit "$FW/src/b" b
indep=$( { (cd "$FW/src/a" && sha256sum new.txt a.js | sed 's|  |  src/a/|'); (cd "$FW/src/b" && sha256sum lib/b.sh | sed 's|  |  src/b/|'); } | sha256sum | cut -d' ' -f1 )
eq "the workspace pin is the documented formula (each repo's lines, prefixed with its path)" "$indep" "$FP_WS_PIN"
run kc "$WS_A" 'kit_fingerprint "$1"' "$FW"; code "kit_fingerprint on a workspace" 0
eq "kit_fingerprint on a fixed workspace tree is the pinned hash" "$out" "$FP_WS_PIN"
run kc "$WS_A" 'kc_repos "$1"' "$FW"
eq "kc_repos still lists the workspace's repos, in order, and no plain directory" "$out" "$FW/src/a"$'\n'"$FW/src/b"
run kc "$WEB_A" 'kc_repos "$1"' "$FP"; eq "kc_repos in repo mode is the one repo" "$out" "$FP"

# kc_repo_fingerprint: kit_fingerprint's repo-mode body, split out (design.md, lib/common.sh changes).
run kc "$WEB_A" 'kc_repo_fingerprint "$1"' "$FP"; code "kc_repo_fingerprint exists" 0
eq "kc_repo_fingerprint of a repo is kit_fingerprint's repo-mode hash" "$out" "$FP_REPO_PIN"
run kc "$WEB_A" 'kit_fingerprint "$1"' "$FW/src/a"; want=$out
run kc "$WS_A" 'kc_repo_fingerprint "$1"' "$FW/src/a"
eq "in a workspace, kc_repo_fingerprint of one repo hashes its files unprefixed" "$out" "$want"

# kc_config_name prints exactly the first REPO_CONFIG entry, with its newline and nothing after.
cfgname() { out=$(kc "$1" 'kc_config_name; printf .'); }
cfgname "$WEB_A"; eq "kc_config_name on the web mock" "$out" $'.kit/mock.conf\n.'
cfgname "$WS_A"; eq "kc_config_name on the workspace mock" "$out" $'.wskit/kit.conf\n.'
cfgname "$WORK/none/adapter.conf"; eq "kc_config_name with no adapter: the default, ENABLE_MARKER's" "$out" $'.kit/kit.env\n.'
mkdir -p "$WORK/kits/cn/kit" "$WORK/kits/cn3/kit"
printf 'KIT_NAME=cn\nENABLE_MARKER=.cfg/on.conf\n' > "$WORK/kits/cn/kit/adapter.conf"
printf 'KIT_NAME=cn3\nREPO_CONFIG=first.conf\nREPO_CONFIG=second.conf\nREPO_CONFIG=third.conf\n' > "$WORK/kits/cn3/kit/adapter.conf"
cfgname "$WORK/kits/cn/kit/adapter.conf"; eq "kc_config_name follows {{ENABLE_MARKER}} in the default" "$out" $'.cfg/on.conf\n.'
cfgname "$WORK/kits/cn3/kit/adapter.conf"; eq "kc_config_name prints only the first of three entries" "$out" $'first.conf\n.'

# ==== R39: the lib/common.sh functions the hooks call, and lib/kit-common.sh, read keys with ka_val ================
R39_BAD='\$\(ka_(get|list)|< <\(ka_(get|list)|ka_(get|list)[^|;&]*\|($|[^|])'
for fn in kit_fingerprint kc_repo_fingerprint kc_repos kc_config_name; do
  run kc "$WS_A" 'declare -f "$1" || { echo "no function $1"; exit 3; }' "$fn"; code "$fn is defined" 0
  hasnt "$fn reads adapter keys with ka_val, no ka_get subshell or pipe (R39)" "$R39_BAD"
done
if [[ -f "$CORE/lib/kit-common.sh" ]]; then out=$(<"$CORE/lib/kit-common.sh"); ok
  hasnt "lib/kit-common.sh reads adapter keys with ka_val only (R39)" "$R39_BAD"
else out=""; bad "lib/kit-common.sh exists"; fi

# ==== kh_adapter_ok ================================================================================================
AOK='kh_adapter_ok; r=$?; printf "rc=%s\nwhy=%s\n" "$r" "${KH_WHY-}"'
run kc "$WEB_A" "$AOK"; has "kh_adapter_ok on the web mock" '^rc=0$'
run kc "$WS_A" "$AOK"; has "kh_adapter_ok on the workspace mock" '^rc=0$'
run kc "$WORK/none/adapter.conf" "$AOK"; has "no adapter found: not ok" '^rc=1$'; has "and KH_WHY says why" '^why=.+'
mkdir -p "$WORK/kits/badline/kit" "$WORK/kits/unknown/kit"
cp "$WEB_A" "$WORK/kits/badline/kit/adapter.conf"; printf 'this line is not KEY=value\n' >> "$WORK/kits/badline/kit/adapter.conf"
run kc "$WORK/kits/badline/kit/adapter.conf" "$AOK"; has "a bad adapter line: not ok" '^rc=1$'; has "and KH_WHY says why" '^why=.+'
cp "$WEB_A" "$WORK/kits/unknown/kit/adapter.conf"; printf 'SOME_FUTURE_KEY=1\n' >> "$WORK/kits/unknown/kit/adapter.conf"
run kc "$WORK/kits/unknown/kit/adapter.conf" "$AOK"; has "an unknown key still passes (a WARN in health, not a refusal)" '^rc=0$'

# ==== KIT_CACHE_EXCLUDE: today's CACHE_EXCLUDE, exactly ============================================================
CACHE_PIN='(^|/)(__pycache__|\.pytest_cache|\.mypy_cache|\.ruff_cache|\.tox|[^/]*\.egg-info|node_modules|\.next|\.turbo|\.svelte-kit|\.nuxt|\.vercel|coverage|playwright-report|test-results|\.stryker-tmp)(/|$)|\.py[co]$|\.tsbuildinfo$'
run kc "$WEB_A" 'printf "%s" "${KIT_CACHE_EXCLUDE-(unset)}"'
eq "KIT_CACHE_EXCLUDE is the web kit's CACHE_EXCLUDE" "$out" "$CACHE_PIN"
CM='for p in "$@"; do if [[ $p =~ $KIT_CACHE_EXCLUDE ]]; then echo "yes $p"; else echo "no $p"; fi; done'
run kc "$WEB_A" "$CM" node_modules/x/i.js app/node_modules pkg/__pycache__/m.pyc a.pyc b.pyo tsconfig.tsbuildinfo .next/cache/x \
  web/.turbo/y coverage/lcov.info playwright-report/index.html test-results/r.json foo.egg-info/PKG-INFO .stryker-tmp/s
hasnt "every cache path matches KIT_CACHE_EXCLUDE" '^no '; has "and it ran" '^yes node_modules/x/i.js$'
run kc "$WEB_A" "$CM" src/index.ts src/node_modules_helper.ts lib/coverage.js docs/next.md app/test-results.ts
hasnt "source paths don't match KIT_CACHE_EXCLUDE" '^yes '; has "and it ran" '^no src/index.ts$'

# ==== kit_scope in five places, kit_config_dir, kit_test_edits_allowed ============================================
SR="$WORK/scope/repo"; web_repo "$SR"; mkdir -p "$SR/src/deep"
git -C "$SR" worktree add -q -b t1 "$SR/.claude/worktrees/t1"; SWT="$SR/.claude/worktrees/t1"
run kc "$WEB_A" "$SCOPE" "$SR/src/deep"
eq "scope in a repo (from a subdirectory)" "$out" "rc=0"$'\n'"root=$SR"$'\n'"cfg=$SR"$'\n'"kind=repo"
run kc "$WEB_A" "$SCOPE" "$SWT"
eq "scope in a linked worktree: its own checkout" "$out" "rc=0"$'\n'"root=$SWT"$'\n'"cfg=$SWT"$'\n'"kind=repo"
new_git "$WORK/scope/plain"
run kc "$WEB_A" "$SCOPE" "$WORK/scope/plain"; has "a repo without the marker: the kit isn't on (returns 1)" '^rc=1$'
mkdir -p "$WORK/scope/norepo"
run kc "$WEB_A" "$SCOPE" "$WORK/scope/norepo"; has "outside any repo: the kit isn't on (returns 1)" '^rc=1$'

SW="$WORK/scope/ws"; ws_root "$SW"; mkdir -p "$SW/src/a/deep"
git -C "$SW/src/a" worktree add -q -b t1 "$SW/src/a/.claude/worktrees/t1"; SWWT="$SW/src/a/.claude/worktrees/t1"
mkdir -p "$WORK/scope/elsewhere"; git -C "$SW/src/b" worktree add -q -b t2 "$WORK/scope/elsewhere/b-t2"; SWOUT="$WORK/scope/elsewhere/b-t2"
run kc "$WS_A" "$SCOPE" "$SW"
eq "scope at a workspace root" "$out" "rc=0"$'\n'"root=$SW"$'\n'"cfg=$SW"$'\n'"kind=workspace"
run kc "$WS_A" "$SCOPE" "$SW/src/a/deep"
eq "scope in a workspace repo: the workspace root" "$out" "rc=0"$'\n'"root=$SW"$'\n'"cfg=$SW"$'\n'"kind=workspace"
run kc "$WS_A" "$SCOPE" "$SWWT"
eq "scope in a worktree of a workspace repo: that worktree, config from the root" "$out" "rc=0"$'\n'"root=$SWWT"$'\n'"cfg=$SW"$'\n'"kind=ws-worktree"
run kc "$WS_A" "$SCOPE" "$SWOUT"
eq "scope in a workspace repo's worktree outside the workspace: config from its main checkout's root" "$out" "rc=0"$'\n'"root=$SWOUT"$'\n'"cfg=$SW"$'\n'"kind=ws-worktree"
mkdir -p "$WORK/scope/ws-off/src"; new_git "$WORK/scope/ws-off/src/a"
run kc "$WS_A" "$SCOPE" "$WORK/scope/ws-off/src/a"; has "a workspace without the marker: the kit isn't on (returns 1)" '^rc=1$'

run kc "$WEB_A" 'kit_config_dir "$1"' "$SR"; eq "kit_config_dir: ENABLE_MARKER's directory (web mock)" "$out" "$SR/.kit"
run kc "$WS_A" 'kit_config_dir "$1"' "$SW"; eq "kit_config_dir: ENABLE_MARKER's directory (workspace mock)" "$out" "$SW/.wskit"
mkdir -p "$WORK/kits/flat/kit" "$WORK/kits/nested/kit"
printf 'KIT_NAME=flat\nENABLE_MARKER=on.conf\n' > "$WORK/kits/flat/kit/adapter.conf"
printf 'KIT_NAME=nested\nENABLE_MARKER=a/b/on.conf\n' > "$WORK/kits/nested/kit/adapter.conf"
run kc "$WORK/kits/flat/kit/adapter.conf" 'kit_config_dir "$1"' "$SR"; eq "kit_config_dir: the root itself when the marker has no directory" "$out" "$SR"
run kc "$WORK/kits/nested/kit/adapter.conf" 'kit_config_dir "$1"' "$SR"; eq "kit_config_dir: a nested marker's directory" "$out" "$SR/a/b"

TEA='kit_test_edits_allowed "$1"'
run kc "$WEB_A" "$TEA" "$SR"; falsy "no override file: test edits aren't allowed (repo)"
run kc "$WEB_A" "$TEA" "$SWT"; falsy "no override file: test edits aren't allowed (worktree)"
mkdir -p "$SWT/.agent"; : > "$SWT/.agent/allow-test-edits"
run kc "$WEB_A" "$TEA" "$SWT"; code "the worktree's own .agent/allow-test-edits allows" 0
run kc "$WEB_A" "$TEA" "$SR"; falsy "a worktree's override doesn't reach the main checkout"
rm -f "$SWT/.agent/allow-test-edits"; mkdir -p "$SR/.agent"; : > "$SR/.agent/allow-test-edits"
run kc "$WEB_A" "$TEA" "$SR"; code "the repo's .agent/allow-test-edits allows" 0
run kc "$WEB_A" "$TEA" "$SWT"; code "the main checkout's override reaches its worktree" 0
rm -f "$SR/.agent/allow-test-edits"
run kc "$WS_A" "$TEA" "$SW"; falsy "no override file: test edits aren't allowed (workspace root)"
mkdir -p "$SW/.agent"; : > "$SW/.agent/allow-test-edits"
run kc "$WS_A" "$TEA" "$SW"; code "the workspace root's .agent/allow-test-edits allows, given the root" 0
rm -f "$SW/.agent/allow-test-edits"; mkdir -p "$SW/src/b/.agent"; : > "$SW/src/b/.agent/allow-test-edits"
run kc "$WS_A" "$TEA" "$SW/src/b"; code "a workspace repo's own .agent/allow-test-edits allows" 0
run kc "$WS_A" "$TEA" "$SW/src/a"; falsy "another repo's override doesn't count"
rm -f "$SW/src/b/.agent/allow-test-edits"

# ==== kit_merge_base and kit_base_missing_msg =======================================================================
MB="$WORK/mb/repo"; web_repo "$MB"; c0=$(git -C "$MB" rev-parse HEAD)
git -C "$MB" checkout -qb feat; printf 'f\n' > "$MB/f.js"; commit "$MB" feat
run kc "$WEB_A" 'kit_merge_base "$1"' "$MB"; eq "kit_merge_base: where the branch left the base" "$out" "$c0"
run kc "$WEB_A" 'kit_base_missing_msg "$1"' "$MB"; eq "kit_base_missing_msg is empty when the base resolves" "$out" ""
run kc "$WEB_A" 'export BASE_BRANCH=nosuch; kit_merge_base "$1"' "$MB"; eq "kit_merge_base with no base branch: nothing" "$out" ""
run kc "$WEB_A" 'export BASE_BRANCH=nosuch; kit_base_missing_msg "$1"' "$MB"
has "the base-missing message names the branch" "'nosuch'"; has "and the key" 'BASE_BRANCH'; has "and kc_config_name (web mock)" '\.kit/mock\.conf'

CW="$WORK/cs/ws"; ws_root "$CW" trunk; t0=$(git -C "$CW/src/a" rev-parse HEAD)
git -C "$CW/src/a" checkout -qb feat; mkdir -p "$CW/src/a/src"; printf 'x\n' > "$CW/src/a/src/x.js"; commit "$CW/src/a" "on feat"
run kc "$WS_A" 'kit_merge_base "$1" "$2"' "$CW/src/a" "$CW"; eq "kit_merge_base in a workspace: BASE_BRANCH from <cfgroot>" "$out" "$t0"
run kc "$WS_A" 'kit_merge_base "$1"' "$CW/src/a"; eq "kit_merge_base without <cfgroot>: the repo's own config, which has no trunk" "$out" ""
run kc "$WS_A" 'kit_base_missing_msg "$1" "$2"' "$CW/src/a" "$CW"; eq "kit_base_missing_msg in a workspace with the base present" "$out" ""
run kc "$WS_A" 'export BASE_BRANCH=nosuch; kit_base_missing_msg "$1" "$2"' "$CW/src/a" "$CW"
has "the workspace base-missing message names the branch" "'nosuch'"; has "and kc_config_name (workspace mock)" '\.wskit/kit\.conf'

# ==== kit_changed_source ============================================================================================
CHG='kit_changed_source "$@" | sort'
CS="$WORK/cs/repo"; web_repo "$CS"; mkdir -p "$CS/src" "$CS/lib" "$CS/docs"
printf 'a\n' > "$CS/src/a.js"; printf 'gone\n' > "$CS/lib/gone.sh"; printf 'd\n' > "$CS/docs/d.txt"; commit "$CS" base
git -C "$CS" checkout -qb feat
printf 'c\n' > "$CS/src/committed.js"; printf 'c\n' > "$CS/docs/committed.txt"; printf '# n\n' > "$CS/notes.md"; commit "$CS" "on feat"
printf 'more\n' >> "$CS/src/a.js"; printf 'n\n' > "$CS/src/new.js"; mkdir -p "$CS/.agent"; printf 'x\n' > "$CS/.agent/x"
rm "$CS/lib/gone.sh"; ln -s /dev/null "$CS/src/masked"; printf 'more\n' >> "$CS/docs/d.txt"
run kc "$WEB_A" "$CHG" "$CS"; code "kit_changed_source runs" 0
eq "changed source: base commits, uncommitted, deleted; no excluded paths, no non-regular file" "$out" \
  "lib/gone.sh"$'\n'"src/a.js"$'\n'"src/committed.js"$'\n'"src/new.js"
run kc "$WEB_A" "export BASE_BRANCH=nosuch; $CHG" "$CS"
eq "changed source with no base branch: uncommitted files only" "$out" "lib/gone.sh"$'\n'"src/a.js"$'\n'"src/new.js"
CS2="$WORK/cs/onbase"; web_repo "$CS2"; printf 'y\n' > "$CS2/y.js"; commit "$CS2" more; printf 'z\n' > "$CS2/z.js"
run kc "$WEB_A" "$CHG" "$CS2"; eq "changed source on the base branch itself: uncommitted only" "$out" "z.js"
CS3="$WORK/cs/clean"; web_repo "$CS3"
run kc "$WEB_A" "$CHG" "$CS3"; eq "changed source on a clean base: nothing" "$out" ""

printf 'n\n' > "$CW/src/a/new.txt"; mkdir -p "$CW/src/a/docs"; printf 'd\n' > "$CW/src/a/docs/n.txt"
printf 'm\n' > "$CW/src/b/mod.txt"; commit "$CW/src/b" mod; printf 'more\n' >> "$CW/src/b/mod.txt"; printf 'more\n' >> "$CW/src/b/README.md"
mkdir -p "$CW/.agent"; printf 'top\n' > "$CW/top.txt"
run kc "$WS_A" "$CHG" "$CW"
eq "changed source at a workspace root: each repo's files, prefixed with its path (base from the root's config)" "$out" \
  "src/a/new.txt"$'\n'"src/a/src/x.js"$'\n'"src/b/mod.txt"
run kc "$WS_A" "$CHG" "$CW/src/a" "$CW"
eq "changed source for one workspace repo and its <cfgroot>: that repo's files, unprefixed" "$out" "new.txt"$'\n'"src/x.js"

# ==== kit_scope_fingerprint ========================================================================================
SFP='kit_scope "$1" || exit 4; kit_scope_fingerprint "$KS_ROOT"'
run kc "$WEB_A" "$SFP" "$FP/src"; eq "kit_scope_fingerprint in a repo: kit_fingerprint" "$out" "$FP_REPO_PIN"
run kc "$WS_A" "$SFP" "$FW/src/b"; eq "kit_scope_fingerprint in a workspace: kit_fingerprint of the root" "$out" "$FP_WS_PIN"
git -C "$FW/src/a" worktree add -q -b t1 "$FW/src/a/.claude/worktrees/t1"; FWT="$FW/src/a/.claude/worktrees/t1"
run kc "$WEB_A" 'kit_fingerprint "$1"' "$FWT"; want=$out
run kc "$WS_A" "$SFP" "$FWT"; eq "kit_scope_fingerprint in a workspace repo's worktree: kc_repo_fingerprint of it" "$out" "$want"
run kc "$WS_A" 'kit_fingerprint "$1"' "$FW"; eq "a worktree inside a workspace repo leaves the root's fingerprint alone" "$out" "$FP_WS_PIN"

# ==== The stamp: kit_stamp_file, kit_stamp_write, kit_stamp_ok =====================================================
SF='kit_stamp_file "$1"'
run kc "$WEB_A" "$SF" "$SR/src/deep"; eq "kit_stamp_file in a repo: <root>/VERIFY_STAMP" "$out" "$SR/.agent/verify-stamp"
run kc "$WEB_A" "$SF" "$SWT"; eq "kit_stamp_file in a linked worktree: the worktree's own" "$out" "$SWT/.agent/verify-stamp"
run kc "$WSS_A" "$SF" "$SW/src/a/deep"; eq "kit_stamp_file in a workspace repo: the root's" "$out" "$SW/.agent/ws-stamp"
run kc "$WSS_A" "$SF" "$SWWT"; eq "kit_stamp_file in a workspace repo's worktree: the worktree's" "$out" "$SWWT/.agent/ws-stamp"
run kc "$WS_A" "$SF" "$SW"; eq "kit_stamp_file with VERIFY_STAMP empty: nothing (D-11)" "$out" ""

# With VERIFY_STAMP empty, kit_stamp_write writes nothing anywhere: no fallback path.
run kc "$WS_A" 'kit_stamp_write "$1"' "$SW"
out=$(find "$SW" -path '*/.git' -prune -o -type f \( -name '*stamp*' -o -name '*.tmp.*' \) -print 2>&1)
eq "kit_stamp_write with VERIFY_STAMP empty writes no file (D-11)" "$out" ""
run kc "$WS_A" 'kit_stamp_ok "$1"' "$SW"; falsy "kit_stamp_ok with VERIFY_STAMP empty: no stamp, so no passing run"

ST="$WORK/stamp/repo"; web_repo "$ST"; mkdir -p "$ST/src"; printf 'one\n' > "$ST/src/one.js"; commit "$ST" one
run kc "$WEB_A" 'kit_fingerprint "$1"' "$ST"; fp=$out
STF="$ST/.agent/verify-stamp"; rm -rf "$ST/.agent"
run kc "$WEB_A" 'kit_stamp_write "$1"' "$ST/src"; code "kit_stamp_write (from a subdirectory) succeeds" 0
out=$(cat "$STF" 2>&1; printf .); eq "the stamp is exactly one line: the fingerprint and a newline (directory created)" "$out" "$fp"$'\n.'
out=$(ls -A "$ST/.agent" 2>&1); eq "no temporary file is left next to the stamp" "$out" "verify-stamp"
run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; code "kit_stamp_ok on the tree just stamped" 0
ino=$(stat -c %i "$STF" 2>/dev/null)
run kc "$WEB_A" 'kit_stamp_write "$1"' "$ST"; ino2=$(stat -c %i "$STF" 2>/dev/null)
if [[ -n "$ino" && "$ino" != "$ino2" ]]; then ok; else out="inode $ino, then $ino2"; bad "kit_stamp_write replaces the stamp (a temporary file, then mv), never writes it in place"; fi
run kc "$WEB_A" 'kit_stamp_ok "$1"' "$SR/.claude/worktrees/t1"; falsy "a linked worktree has its own stamp: the main checkout's doesn't count there"

stamp_case() {  # stamp_case <name> <printf format> [args]: write the stamp, then kit_stamp_ok must say no
  local name=$1; shift
  # shellcheck disable=SC2059  # the format is the case
  printf "$@" > "$STF"
  run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; falsy "stamp format: $name is no passing run"
}
printf '%s\n' "$fp" > "$STF"; run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; code "stamp format: one line of the fingerprint passes" 0
stamp_case "two lines" '%s\n%s\n' "$fp" "$fp"
stamp_case "the line then a blank line" '%s\n\n' "$fp"
stamp_case "CRLF" '%s\r\n' "$fp"
stamp_case "an empty file" ''
stamp_case "leading space" ' %s\n' "$fp"
stamp_case "another tree's fingerprint" '%s\n' "$(printf other | sha256sum | cut -d' ' -f1)"
[[ "${fp^^}" != "$fp" ]] && stamp_case "upper-case hex" '%s\n' "${fp^^}"
stamp_case "a version prefix" 'v1 %s\n' "$fp"
rm -f "$STF"; run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; falsy "stamp format: a missing stamp is no passing run"
mkdir -p "$STF"; run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; falsy "stamp format: a directory is no passing run"; rmdir "$STF"
printf '%s\n' "$fp" > "$STF"; chmod 000 "$STF"
if [[ ! -r "$STF" ]]; then run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; falsy "stamp format: an unreadable stamp is no passing run"; fi
chmod 644 "$STF"
printf 'two\n' > "$ST/src/two.js"; run kc "$WEB_A" 'kit_stamp_ok "$1"' "$ST"; falsy "a source change after the stamp: no passing run"

# The workspace (a copy of its mock with VERIFY_STAMP set) and its worktree.
run kc "$WSS_A" 'kit_stamp_write "$1"' "$SW/src/b"; code "kit_stamp_write in a workspace repo" 0
want=$(kc "$WS_A" 'kit_fingerprint "$1"' "$SW"); out=$(cat "$SW/.agent/ws-stamp" 2>&1; printf .)
eq "the workspace stamp sits at the root and holds the root's kit_fingerprint" "$out" "$want"$'\n.'
run kc "$WSS_A" 'kit_stamp_ok "$1"' "$SW"; code "kit_stamp_ok at the workspace root" 0
run kc "$WSS_A" 'kit_stamp_write "$1"' "$SWWT"; code "kit_stamp_write in a workspace repo's worktree" 0
want=$(kc "$WEB_A" 'kit_fingerprint "$1"' "$SWWT"); out=$(cat "$SWWT/.agent/ws-stamp" 2>&1; printf .)
eq "the worktree's stamp holds kc_repo_fingerprint of the worktree (its repo-mode hash)" "$out" "$want"$'\n.'
run kc "$WSS_A" 'kit_stamp_ok "$1"' "$SWWT"; code "kit_stamp_ok in the worktree" 0
printf 'more\n' >> "$SW/src/b/README.md"; printf 'x\n' > "$SW/src/b/x.sh"
run kc "$WSS_A" 'kit_stamp_ok "$1"' "$SW"; falsy "a change in any workspace repo: no passing run at the root"
run kc "$WSS_A" 'kit_stamp_ok "$1"' "$SWWT"; code "and the worktree, a checkout of its own, is unaffected" 0

# ==== kit-status --check reads kit_stamp_write's stamp as "on this exact tree" =====================================
KS="$WORK/ks/repo"; web_repo "$KS"; mkdir -p "$KS/src"; printf 'k\n' > "$KS/src/k.js"; commit "$KS" k
cd "$KS" || exit 2
KIT_ADAPTER=$WEB_A run kit-status --check; has "before any stamp, kit-status says so" 'no passing mock-verify run'
run kc "$WEB_A" 'kit_stamp_write "$1"' "$KS/src"
KIT_ADAPTER=$WEB_A run kit-status --check; code "kit-status --check (web mock)" 0
has "kit-status --check reads the stamp as this exact tree (web mock)" 'last passing mock-verify: .* on this exact tree'
printf 'k2\n' >> "$KS/src/k.js"
KIT_ADAPTER=$WEB_A run kit-status --check; has "and sees a source change after it" 'source has changed since'
KW="$WORK/ks/ws"; ws_root "$KW"
cd "$KW" || exit 2
run kc "$WSS_A" 'kit_stamp_write "$1"' "$KW/src/a"
KIT_ADAPTER=$WSS_A run kit-status --check; code "kit-status --check (workspace mock with VERIFY_STAMP)" 0
has "kit-status --check reads the stamp as this exact tree (workspace)" 'last passing ws-verify: .* on this exact tree'
cd "$WORK" || exit 2

# ==== R17: write then ok holds; any source change breaks it; excluded-only changes don't (30 trees per mock) ========
SEED=20261115
# plan_tree <t> <repos...>: fills PLAN from RANDOM, one "kind|repo|path|content|committed" line per file, kind S
# (source) or X (excluded by the default FINGERPRINT_EXCLUDE), and MUTS, the order of the three source mutations.
plan_tree() {
  local t=$1 nf nx i r d e; shift
  local dirs=(src lib app "") exts=(js sh txt py) xs=(docs/x .agent/y notes .claude/worktrees/w/z) xe=(.txt "" .md .js)
  PLAN=(); MUTS=()
  nf=$(( 2 + RANDOM % 5 ))
  for (( i = 0; i < nf; i++ )); do
    r=${*:$(( 1 + RANDOM % $# )):1}; d=${dirs[RANDOM % 4]}; e=${exts[RANDOM % 4]}
    PLAN+=("S|$r|${d:+$d/}f$i.$e|tree $t file $i $RANDOM|$(( RANDOM % 2 ))")
  done
  nx=$(( 1 + RANDOM % 3 ))
  for (( i = 0; i < nx; i++ )); do
    r=${*:$(( 1 + RANDOM % $# )):1}; d=$(( RANDOM % 4 ))
    PLAN+=("X|$r|${xs[d]}$i${xe[d]}|excluded $t $i $RANDOM|$(( RANDOM % 2 ))")
  done
  case $(( RANDOM % 6 )) in
    0) MUTS=(add change delete) ;; 1) MUTS=(add delete change) ;; 2) MUTS=(change add delete) ;;
    3) MUTS=(change delete add) ;; 4) MUTS=(delete add change) ;; *) MUTS=(delete change add) ;;
  esac
}
plans() { local t; PLANS=""; for (( t = 1; t <= 30; t++ )); do plan_tree "$t" "$@"; PLANS+="${PLAN[*]}|${MUTS[*]}"$'\n'; done; }  # no subshell: RANDOM stays seeded
RANDOM=$SEED; plans .; p1=$PLANS; RANDOM=$SEED; plans .; p2=$PLANS
eq "R17's trees come from a fixed seed: the same seed gives the same 30 trees" "$p1" "$p2"
RANDOM=$SEED; plans src/a src/b; p1=$PLANS; RANDOM=$SEED; plans src/a src/b; p2=$PLANS
eq "R17's workspace trees too" "$p1" "$p2"

r17() {  # r17 <mock name> <adapter> <tree root> <tree number> <repos...>: one generated tree, checked
  local m=$1 a=$2 root=$3 t=$4; shift 4
  local line k r p c cm src=() exc=() mut i
  plan_tree "$t" "$@"
  for line in "${PLAN[@]}"; do
    IFS='|' read -r k r p c cm <<<"$line"
    mkdir -p "$(dirname "$root/$r/$p")"; printf '%s\n' "$c" > "$root/$r/$p"
    if [[ $k == S ]]; then src+=("$r/$p"); else exc+=("$r/$p"); fi
    if [[ $cm == 1 ]]; then git -C "$root/$r" add -- "$p"; fi
  done
  for r in "$@"; do git -C "$root/$r" commit -qm "tree $t" --allow-empty; done
  run kc "$a" 'kit_stamp_write "$1" && kit_stamp_ok "$1"' "$root"; code "R17 $m tree $t: kit_stamp_write, then kit_stamp_ok" 0
  printf 'changed %s\n' "$RANDOM" >> "$root/${exc[0]}"
  [[ ${#exc[@]} -gt 1 ]] && rm -f "$root/${exc[1]}"
  r=${*:$(( 1 + RANDOM % $# )):1}; mkdir -p "$root/$r/docs"; printf 'late %s\n' "$RANDOM" > "$root/$r/docs/late-$t.txt"
  run kc "$a" 'kit_stamp_ok "$1"' "$root"; code "R17 $m tree $t: changing only excluded paths leaves it ok" 0
  for mut in "${MUTS[@]}"; do
    case $mut in
      add) r=${*:$(( 1 + RANDOM % $# )):1}; mkdir -p "$root/$r/src"; printf 'added %s\n' "$RANDOM" > "$root/$r/src/added-$t.js"; src+=("$r/src/added-$t.js") ;;
      change) i=$(( RANDOM % ${#src[@]} )); printf 'changed %s\n' "$RANDOM" >> "$root/${src[i]}" ;;
      delete) i=$(( RANDOM % ${#src[@]} )); rm -f "$root/${src[i]}"; unset 'src[i]'; src=("${src[@]}") ;;
    esac
    run kc "$a" 'kit_stamp_ok "$1"' "$root"; falsy "R17 $m tree $t: a source $mut makes it not ok (seed $SEED)"
    run kc "$a" 'kit_stamp_write "$1" && kit_stamp_ok "$1"' "$root"; code "R17 $m tree $t: stamped again after the $mut, ok again" 0
  done
}
RANDOM=$SEED
for (( t = 1; t <= 30; t++ )); do
  root="$WORK/r17/web-$t"; web_repo "$root"
  r17 web "$WEB_A" "$root" "$t" .
done
RANDOM=$SEED
for (( t = 1; t <= 30; t++ )); do
  root="$WORK/r17/ws-$t"; ws_root "$root"
  r17 workspace "$WSS_A" "$root" "$t" src/a src/b
done

finish
