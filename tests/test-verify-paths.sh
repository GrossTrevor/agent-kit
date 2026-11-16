#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # stub bodies are literal text: nothing may expand when they're written
# agent-verify paths (core-verify T17: R34, R10; design.md "diff, audit, paths, formal, e2e": "the web kit's lines,
# generic"). Every run calls the core's driver by path ("$CORE/bin/agent-verify paths") in scratch git repos and a scratch
# workspace under $WORK, with stdin from /dev/null and an explicit PATH:
#   - $WORK/sys mirrors the PATH the test started with, minus the tools this test controls (semgrep gitleaks docker tlc
#     node make synthtool-here synthtool-gone), so "missing" really is missing on any box;
#   - $WORK/stubs holds synthetic semgrep, gitleaks, docker, tlc, node and make; $WORK/modstub holds synthtool-here.
#     "all" runs put both stub dirs first, "none" runs only $WORK/modstub. synthtool-gone exists nowhere.
# Kits: a copy of the web mock (its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, plan.md "Pin the mock
# lines you depend on", then VERIFY_STACKS=@KIT@/kit/stack-demo.sh and FORMATTERS=js), the same copy with no stack
# module, and a copy of the workspace mock as committed (its one VERIFY_STACKS line is the demo module; it sets no
# VERIFY_STAMP, SCAN_RULE_PACKS, CLIENT_EXPOSED_PREFIXES or FORMATTERS). The demo module answers from $AV_ROOT/.demo/:
# "paths" prints .demo/paths, "tools" prints .demo/tools. Everything is synthetic; nothing reaches the network.
#
# What this pins. Labels are the web kit's (lib/vlib/common.sh mode_paths), each at the start of a line; values follow
# after one or more spaces. Wording after the value is the implementer's.
#   (repo|root):     the root (a linked worktree is its own root); for a linked worktree the line also names its main
#                    checkout. The main checkout's own line doesn't mention a worktree.
#   kit enabled:     yes | no
#   config:          each config file read (config_files: from the root, else its main checkout)
#   base branch:     "<base> (compare ref: <ref>)"; a base that doesn't resolve prints kit_base_missing_msg's warning
#   logs:            <root>/.agent/logs
#   specs:           <root>/<SPECS_DIR> (the repo config's SPECS_DIR wins over the kit's)
#   last run had test results:  .agent/last-tests' first word (yes|partial|no), or "unknown" when there's none
#   deploy config:   the deploy files found (Dockerfile, fly.toml, ... at the root or nested), or "none ..."
#   vendored paths:  VENDORED_PATHS from the repo config
#   deny list:       "<n> ..." where n is the pattern lines (not blank, not comments) across kit_policy_files <root>
#                    deny-commands; allow-commands lines don't count
#   code scanner:    "semgrep" when semgrep works and isn't in SKIP; with no semgrep and no stack module, "none" is in it
#   the stamp:       a line naming kit_stamp_file's path (<root>/<VERIFY_STAMP>, a worktree's own); with VERIFY_STAMP
#                    empty, a line saying the Stop gate is off (matched as /gate is off/, any case)
#   each module's section: every line the module's "paths" prints appears in the output indented
#   slots:           a line "slots:", then indented lines, one each for VERIFY_STACKS, FORMATTERS, the rule packs
#                    (/rule.?packs/i) and the client-exposed prefixes (/client.?exposed/i), each with its value; an
#                    empty slot says so (none, empty, not set, unset, off)
#   tools:           a line "tools:", and per tool an indented "<tool>  ok" or "<tool>  not installed" (probe_tool's
#                    words) for git jq semgrep gitleaks docker tlc, the adapter's REQUIRED_TOOLS and each module's tools
#   exit 0, no "VERIFY paths: FAIL", and (R10) the stamp's content and mtime untouched, no stamp written where none was.
# Not pinned here: the workspace root's per-repo sections (T21); at the workspace root this checks only what doesn't
# depend on a repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD PROTECTED_TESTS ENV_FALLBACK_FROM VERIFY_STACKS FORMATTERS \
  SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES REQUIRED_TOOLS VERIFY_STAMP

# ---- PATH: a mirror of the system's, minus the controlled tools; stubs beside it --------------------------------------
HIDE=(semgrep gitleaks docker tlc node make synthtool-here synthtool-gone)
SYS="$WORK/sys"; STUBS="$WORK/stubs"; MODSTUB="$WORK/modstub"
mkdir -p "$SYS" "$STUBS" "$MODSTUB"
IFS=: read -ra pdirs <<<"$PATH"
for d in "${pdirs[@]}"; do
  [[ -n "$d" && -d "$d" && "$d" != "$WORK/bin" && "$d" != "$CORE/bin" ]] || continue
  find "$d" -mindepth 1 -maxdepth 1 ! -type d -print0 2>/dev/null | xargs -0 -r ln -s -t "$SYS" -- 2>/dev/null
done
for t in "${HIDE[@]}"; do rm -f "$SYS/$t"; done
for t in git jq bash; do
  [[ -e "$SYS/$t" ]] || { out="$t is not on this box's PATH"; bad "precondition: $t is available"; finish; exit 2; }
done
for t in "${HIDE[@]}"; do
  if [[ -e "$SYS/$t" ]]; then out="$SYS/$t"; bad "precondition: $t is hidden"; fi
done

cat > "$STUBS/semgrep" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do [[ "$a" == --version ]] && { echo 1.99.0; exit 0; }; done
exit 0
EOF
cat > "$STUBS/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version|-v) echo 8.19.0 ;;
  git|dir) echo "Usage: gitleaks $1 [flags]" ;;
esac
exit 0
EOF
cat > "$STUBS/docker" <<'EOF'
#!/usr/bin/env bash
echo 27.0.0
exit 0
EOF
cat > "$STUBS/tlc" <<'EOF'
#!/usr/bin/env bash
echo "TLC2 Version 2.19 (synthetic)"
exit 0
EOF
for t in node make synthtool; do
  printf '#!/usr/bin/env bash\necho "%s 1.0.0 (synthetic)"\nexit 0\n' "$t" > "$STUBS/$t"
done
mv "$STUBS/synthtool" "$MODSTUB/synthtool-here"
chmod +x "$STUBS"/* "$MODSTUB"/*
P_ALL="$STUBS:$MODSTUB:$CORE/bin:$SYS"
P_NONE="$MODSTUB:$CORE/bin:$SYS"

# ---- Kits ---------------------------------------------------------------------------------------------------------------
mkkit_web() {  # mkkit_web <name> [<adapter line>...]: the web mock without its verify lists, plus the demo module
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$CORE/tests/mocks/workspace/kit/stack-demo.sh" "$d/stack-demo.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
K_WEB=$(mkkit_web web 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'FORMATTERS=js') || exit 2
K_BARE=$(mkkit_web bare) || exit 2
mkdir -p "$WORK/kits/ws/kit" && cp -R "$CORE/tests/mocks/workspace/kit/." "$WORK/kits/ws/kit/" || exit 2
K_WS="$WORK/kits/ws/kit/adapter.conf"

# Pin the mock lines this test depends on.
for l in 'VERIFY_STAMP=.agent/verify-stamp' 'SCAN_RULE_PACKS=@KIT@/kit/rules.yml' 'CLIENT_EXPOSED_PREFIXES=MOCKPUB' \
  'REQUIRED_TOOLS=node' 'REPO_CONFIG=.kit/mock.conf' 'REPO_CONFIG=.agent/mock.local.conf' 'SPECS_DIR=docs/specs' \
  'ENABLE_MARKER=.kit/mock.conf' 'KIT_NAME=mock-web-kit'; do
  c=$(grep -cxF -- "$l" "$CORE/tests/mocks/web/kit/adapter.conf"); eq "the web mock has the line $l" "$c" 1
done
for l in 'VERIFY_STACKS=@KIT@/kit/stack-demo.sh' 'REQUIRED_TOOLS=make' 'SPECS_DIR=specs' 'ENABLE_MARKER=.wskit/kit.conf' \
  'KIT_NAME=mock-workspace-kit' 'WORKSPACE_REPOS=src/*'; do
  c=$(grep -cxF -- "$l" "$K_WS"); eq "the workspace mock has the line $l" "$c" 1
done
for k in VERIFY_STAMP SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES FORMATTERS; do
  c=$(grep -cE "^$k=" "$K_WS"); eq "the workspace mock sets no $k" "$c" 0
done

# Policy files outside any repo: one global deny pattern per kit.
mkdir -p "$HOME/.config/mock-web-kit" "$HOME/.config/mock-workspace-kit"
printf 'synthglobal-4474\n' > "$HOME/.config/mock-web-kit/deny-commands"
printf 'synthglobal-4475\n' > "$HOME/.config/mock-workspace-kit/deny-commands"

# ---- Helpers ------------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
avp() {  # avp <adapter.conf> <PATH> <dir> [VAR=value...]: agent-verify paths in <dir>; $out without colours, $rc
  local k=$1 p=$2 d=$3 raw; shift 3
  raw=$(cd "$d" && env "$@" PATH="$p" KIT_ADAPTER="$k" "$AV" paths 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify paths %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
lbl() {  # lbl <label ERE>: LINE, the first line of $out starting "<label>:" then a space or the end, or empty
  LINE=$(grep -E -m1 -- "^($1):( |\$)" <<<"$out")
}
lbl_has() {  # lbl_has <name> <label ERE> <fixed string>
  lbl "$2"
  if [[ -n "$LINE" && "$LINE" == *"$3"* ]]; then ok; else
    local o=$out; out="line /^($2):/: '$LINE'"$'\n'"wanted it to hold: $3"$'\n'"output:"$'\n'"$o"; bad "$1"; out=$o; fi
}
lbl_lacks() {  # lbl_lacks <name> <label ERE> <fixed string>: the line exists and doesn't hold it
  lbl "$2"
  if [[ -n "$LINE" && "$LINE" != *"$3"* ]]; then ok; else
    local o=$out; out="line /^($2):/: '$LINE'"$'\n'"must exist and not hold: $3"; bad "$1"; out=$o; fi
}
lbl_ere() {  # lbl_ere <name> <label ERE> <ERE> [i]: the line matches <ERE> (any case with i)
  local f=-E; [[ "${4:-}" == i ]] && f=-iE
  lbl "$2"
  if [[ -n "$LINE" ]] && grep -q $f -- "$3" <<<"$LINE"; then ok; else
    local o=$out; out="line /^($2):/: '$LINE'"$'\n'"wanted /$3/"$'\n'"output:"$'\n'"$o"; bad "$1"; out=$o; fi
}
lbl_not_ere() {  # lbl_not_ere <name> <label ERE> <ERE>: the line exists and doesn't match
  lbl "$2"
  if [[ -n "$LINE" ]] && ! grep -qE -- "$3" <<<"$LINE"; then ok; else
    local o=$out; out="line /^($2):/: '$LINE'"$'\n'"must exist and not match /$3/"; bad "$1"; out=$o; fi
}
blk() {  # blk <header>: BLK, the indented lines right after the line "<header>:" (up to the first unindented line)
  BLK=$(awk -v h="$1:" '
    found && /^[[:space:]]+[^[:space:]]/ { print; next }
    found { exit }
    { t = $0; sub(/[[:space:]]+$/, "", t); if (t == h) found = 1 }' <<<"$out")
}
slot() {  # slot <name> <label ERE (any case)> <value ERE (any case)>: a line of the slots block matching both
  blk slots
  local l; l=$(grep -iE -m1 -- "$2" <<<"$BLK")
  if [[ -n "$l" ]] && grep -qiE -- "$3" <<<"$l"; then ok; else
    local o=$out; out="slots block:"$'\n'"$BLK"$'\n'"line /$2/: '$l', wanted /$3/"; bad "$1"; out=$o; fi
}
tool_is() {  # tool_is <name> <tool> ok|missing
  local re
  if [[ "$3" == ok ]]; then re="^[[:space:]]+$2[[:space:]]+ok[[:space:]]*\$"; else re="^[[:space:]]+$2[[:space:]]+not installed"; fi
  has "$1" "$re"
}
indented() {  # indented <name> <exact text>: a line of $out that is whitespace, then exactly <text>
  if awk -v t="$2" '{ s = $0; if (s ~ /^[[:space:]]+/) { sub(/^[[:space:]]+/, "", s); if (s == t) f = 1 } } END { exit !f }' <<<"$out"; then ok
  else local o=$out; out="wanted an indented line: $2"$'\n'"in:"$'\n'"$o"; bad "$1"; out=$o; fi
}
ran_ok() {  # ran_ok <name>: exit 0 and no failure line
  code "$1: exit 0" 0
  hasnt "$1: no FAIL line" '^VERIFY paths: FAIL'
  hasnt "$1: the paths mode exists" 'mode paths needs'
}
core_tools() {  # core_tools <tag> ok|missing: semgrep gitleaks docker tlc and REQUIRED_TOOLS <req>; git and jq always ok
  local tag=$1 st=$2 req=$3 t
  has "$tag: a tools: header" '^tools:[[:space:]]*$'
  tool_is "$tag: git ok" git ok
  tool_is "$tag: jq ok" jq ok
  for t in semgrep gitleaks docker tlc "$req"; do tool_is "$tag: $t $st" "$t" "$st"; done
}
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

STAMP_EPOCH=1700000000
stamp_untouched() {  # stamp_untouched <tag> <stamp file>
  eq "$1 R10: paths leaves the stamp's content alone" "$(cat "$2" 2>/dev/null)" synthetic-stamp-0001
  eq "$1 R10: paths doesn't touch the stamp" "$(stat -c %Y "$2" 2>/dev/null)" "$STAMP_EPOCH"
  local s=("$2"*)
  eq "$1 R10: no temporary stamp left beside it" "${#s[@]}" 1
}

# =========================================================================================================================
# The web mock: a repo's main checkout, on a feature branch
R="$WORK/web"
new_git "$R" main || exit 2
mkdir -p "$R/.kit" "$R/apps/edge" "$R/vendor/lib"
printf 'VENDORED_PATHS="vendor/lib third_party"\n' > "$R/.kit/mock.conf"
printf '# synthetic deny list\n\nsynthdeny-4471 --live\n^synthpurge-4472( |$)\n' > "$R/.kit/deny-commands"
printf 'synthallow-4473\n' > "$R/.kit/allow-commands"
printf 'FROM scratch\n' > "$R/Dockerfile"
printf 'app = "synthetic-edge"\n' > "$R/apps/edge/fly.toml"
printf 'synthetic vendored file\n' > "$R/vendor/lib/x.txt"
printf '/.demo/\n/.claude/\n' > "$R/.gitignore"
commit_all "$R" fixture || exit 2
git -C "$R" checkout -q -b feature || exit 2
mkdir -p "$R/.agent" "$R/.demo"
printf '# local, untracked\nSYNTH_LOCAL_4478=1\n' > "$R/.agent/mock.local.conf"
printf 'yes 2026-11-16 07:00:00 fast\n' > "$R/.agent/last-tests"
printf 'synthetic-stamp-0001\n' > "$R/.agent/verify-stamp" && touch -d "@$STAMP_EPOCH" "$R/.agent/verify-stamp"
printf '2 synthetic projects\n' > "$R/.demo/detect"
printf 'synthetic-pkg-a  scripts: test,lint\nsynthetic-pkg-b  uses: synthetic-pkg-a\n' > "$R/.demo/paths"
printf 'synthtool-here\nsynthtool-gone\n' > "$R/.demo/tools"

T="web main, tools present"
avp "$K_WEB" "$P_ALL" "$R"
ran_ok "$T"
lbl_has "$T: the root" 'repo|root' "$R"
lbl_not_ere "$T: a main checkout isn't called a worktree" 'repo|root' '[Ww]orktree'
lbl_ere "$T: kit enabled" 'kit enabled' '^kit enabled: +yes'
lbl_has "$T: config names the repo's config file" config "$R/.kit/mock.conf"
lbl_has "$T: config names the local config file" config "$R/.agent/mock.local.conf"
lbl_ere "$T: base branch and compare ref" 'base branch' '^base branch: +main \(compare ref: main\)'
lbl_ere "$T: logs" logs "^logs: +$R/\\.agent/logs/?\$"
lbl_ere "$T: specs (the kit's SPECS_DIR)" specs "^specs: +$R/docs/specs/?\$"
lbl_ere "$T: last test evidence" 'last run had test results' '^last run had test results: +yes'
lbl_has "$T: deploy config names the Dockerfile" 'deploy config' Dockerfile
lbl_has "$T: deploy config names a nested fly.toml" 'deploy config' fly.toml
lbl_has "$T: vendored paths" 'vendored paths' 'vendor/lib third_party'
lbl_ere "$T: deny list counts the repo's and the global patterns, not comments or allow lines" 'deny list' '^deny list: +3( |$)'
lbl_ere "$T: code scanner is semgrep" 'code scanner' '^code scanner: +semgrep'
has "$T: the stamp path (kit_stamp_file)" "$R/\\.agent/verify-stamp"
hasnt "$T: the gate isn't off" '[Gg]ate is off'
indented "$T: the module's paths section, line 1" 'synthetic-pkg-a  scripts: test,lint'
indented "$T: the module's paths section, line 2" 'synthetic-pkg-b  uses: synthetic-pkg-a'
has "$T: a slots: header" '^slots:[[:space:]]*$'
slot "$T: slot VERIFY_STACKS" 'VERIFY_STACKS' 'stack-demo\.sh'
slot "$T: slot FORMATTERS" 'FORMATTERS' '(^|[^a-z])js([^a-z]|$)'
slot "$T: slot rule packs" 'rule.?packs' 'kit/rules\.yml'
slot "$T: slot client-exposed prefixes" 'client.?exposed' 'MOCKPUB'
core_tools "$T" ok node
tool_is "$T: a module's tool, present" synthtool-here ok
tool_is "$T: a module's tool, missing" synthtool-gone missing
hasnt "$T: no base-missing warning" "doesn't exist here"
stamp_untouched "$T" "$R/.agent/verify-stamp"

T="web main, tools missing"
avp "$K_WEB" "$P_NONE" "$R"
ran_ok "$T"
core_tools "$T" missing node
tool_is "$T: a module's tool, present" synthtool-here ok
tool_is "$T: a module's tool, missing" synthtool-gone missing
lbl_not_ere "$T: code scanner isn't semgrep" 'code scanner' '^code scanner: +semgrep[[:space:]]*$'
stamp_untouched "$T" "$R/.agent/verify-stamp"

T="web main, semgrep in SKIP"
avp "$K_WEB" "$P_ALL" "$R" SKIP=semgrep
ran_ok "$T"
lbl_not_ere "$T: code scanner isn't semgrep" 'code scanner' '^code scanner: +semgrep[[:space:]]*$'

T="web main, no stack module, no semgrep"
avp "$K_BARE" "$P_NONE" "$R"
ran_ok "$T"
lbl_ere "$T: code scanner is none" 'code scanner' '^code scanner: .*none'
hasnt "$T: no module section without a module" 'synthetic-pkg-a'
hasnt "$T: no module tools without a module" 'synthtool-gone'
stamp_untouched "$T" "$R/.agent/verify-stamp"

# A linked worktree of the same repo: its own root, its main checkout named, its own stamp path, config from main.
WT="$R/.claude/worktrees/wt"
git -C "$R" worktree add -q -b wt-paths "$WT" || exit 2
T="web worktree"
avp "$K_WEB" "$P_ALL" "$WT"
ran_ok "$T"
lbl_has "$T: the root is the worktree" 'repo|root' "$WT"
lbl 'repo|root'; rest=${LINE//"$WT"/}
if [[ "$rest" == *"$R"* ]]; then ok; else out="root line: $LINE"; bad "$T: the root line names the main checkout"; fi
lbl_ere "$T: kit enabled" 'kit enabled' '^kit enabled: +yes'
lbl_has "$T: config from the worktree" config "$WT/.kit/mock.conf"
lbl_has "$T: config the worktree lacks comes from main" config "$R/.agent/mock.local.conf"
lbl_lacks "$T: not main's copy of a file the worktree has" config "$R/.kit/mock.conf"
lbl_ere "$T: logs are the worktree's" logs "^logs: +$WT/\\.agent/logs/?\$"
lbl_ere "$T: no test evidence here yet" 'last run had test results' '^last run had test results: +unknown'
has "$T: the stamp path is the worktree's own" "$WT/\\.agent/verify-stamp"
hasnt "$T: not main's stamp" "$R/\\.agent/verify-stamp"
eq "$T R10: no stamp written in the worktree" "$([[ -e "$WT/.agent/verify-stamp" ]] && echo written || echo none)" none
stamp_untouched "$T" "$R/.agent/verify-stamp"

# A base that only exists as origin/<base>, and the repo's own SPECS_DIR.
R2="$WORK/web-origin"
new_git "$R2" main || exit 2
mkdir -p "$R2/.kit"
printf 'BASE_BRANCH=devel\nSPECS_DIR=plans\n' > "$R2/.kit/mock.conf"
commit_all "$R2" fixture || exit 2
git -C "$R2" update-ref refs/remotes/origin/devel HEAD || exit 2
T="web, base on origin only"
avp "$K_WEB" "$P_ALL" "$R2"
ran_ok "$T"
lbl_ere "$T: compare ref is origin/<base>" 'base branch' '^base branch: +devel \(compare ref: origin/devel\)'
lbl_ere "$T: the repo's SPECS_DIR wins" specs "^specs: +$R2/plans/?\$"
lbl_ere "$T: no test evidence" 'last run had test results' '^last run had test results: +unknown'

# A base that doesn't resolve, nothing deployed or vendored, no repo policy files, no stamp yet.
R3="$WORK/web-nobase"
new_git "$R3" main || exit 2
mkdir -p "$R3/.kit"
printf 'BASE_BRANCH=nonesuch\n' > "$R3/.kit/mock.conf"
commit_all "$R3" fixture || exit 2
T="web, base missing"
avp "$K_WEB" "$P_ALL" "$R3"
ran_ok "$T"
lbl_ere "$T: the base named" 'base branch' '^base branch: +nonesuch'
has "$T: the base-missing warning" "base branch 'nonesuch' doesn't exist here"
lbl_ere "$T: no deploy config" 'deploy config' 'none'
lbl_lacks "$T: nothing vendored" 'vendored paths' 'vendor/lib'
lbl_ere "$T: deny list counts the global pattern only" 'deny list' '^deny list: +1( |$)'
has "$T: the stamp path, though there's no stamp yet" "$R3/\\.agent/verify-stamp"
eq "$T R10: paths writes no stamp where there was none" "$([[ -e "$R3/.agent/verify-stamp" ]] && echo written || echo none)" none

# Not kit-enabled: paths still runs, and says so.
R4="$WORK/web-off"
new_git "$R4" main || exit 2
T="web, not enabled"
avp "$K_WEB" "$P_ALL" "$R4"
ran_ok "$T"
lbl_ere "$T: kit enabled: no" 'kit enabled' '^kit enabled: +no'
lbl_has "$T: the root" 'repo|root' "$R4"
eq "$T R10: no stamp written" "$([[ -e "$R4/.agent/verify-stamp" ]] && echo written || echo none)" none

# =========================================================================================================================
# The workspace mock: a workspace root (not a repo) with two repos under src/, and a linked worktree of one of them
W="$WORK/ws"
mkdir -p "$W/.wskit"
printf 'BASE_BRANCH=main\n' > "$W/.wskit/kit.conf"
printf 'synthws-4476\n# a comment\nsynthws-4477\n' > "$W/.wskit/deny-commands"
new_git "$W/src/a" main || exit 2
new_git "$W/src/b" main || exit 2
printf '/.demo/\n/.claude/\n' > "$W/src/a/.gitignore"
printf 'FROM scratch\n' > "$W/src/a/Dockerfile"
commit_all "$W/src/a" fixture || exit 2

for P in all none; do
  if [[ $P == all ]]; then PP=$P_ALL ST=ok; else PP=$P_NONE ST=missing; fi
  T="workspace root, tools $P"
  avp "$K_WS" "$PP" "$W"
  ran_ok "$T"
  lbl_has "$T: the root" 'repo|root' "$W"
  lbl_ere "$T: kit enabled" 'kit enabled' '^kit enabled: +yes'
  lbl_ere "$T: logs at the workspace root" logs "^logs: +$W/\\.agent/logs/?\$"
  lbl_ere "$T: specs at the workspace root (the kit's SPECS_DIR)" specs "^specs: +$W/specs/?\$"
  lbl_ere "$T: deny list counts the workspace's and the global patterns" 'deny list' '^deny list: +3( |$)'
  has "$T: the gate is off (no VERIFY_STAMP)" '[Gg]ate is off'
  has "$T: a slots: header" '^slots:[[:space:]]*$'
  slot "$T: slot VERIFY_STACKS" 'VERIFY_STACKS' 'stack-demo\.sh'
  slot "$T: slot FORMATTERS, empty" 'FORMATTERS' 'none|empty|not set|unset|off'
  slot "$T: slot rule packs, empty" 'rule.?packs' 'none|empty|not set|unset|off'
  slot "$T: slot client-exposed prefixes, empty" 'client.?exposed' 'none|empty|not set|unset|off'
  core_tools "$T" "$ST" make
done
eq "workspace root R10: no stamp written" "$(s=("$W"/.agent/verify-stamp*); echo "${#s[@]}")" 0

WSWT="$W/src/a/.claude/worktrees/wt"
git -C "$W/src/a" worktree add -q -b feature/paths "$WSWT" || exit 2
mkdir -p "$WSWT/.demo"
printf '1 synthetic project\n' > "$WSWT/.demo/detect"
printf 'synthetic-ws-pkg  scripts: test\n' > "$WSWT/.demo/paths"
printf 'synthtool-here\nsynthtool-gone\n' > "$WSWT/.demo/tools"
for P in all none; do
  if [[ $P == all ]]; then PP=$P_ALL ST=ok; else PP=$P_NONE ST=missing; fi
  T="workspace worktree, tools $P"
  avp "$K_WS" "$PP" "$WSWT"
  ran_ok "$T"
  lbl_has "$T: the root is the worktree" 'repo|root' "$WSWT"
  lbl 'repo|root'; rest=${LINE//"$WSWT"/}
  if [[ "$rest" == *"$W/src/a"* ]]; then ok; else out="root line: $LINE"; bad "$T: the root line names the main checkout"; fi
  lbl_ere "$T: kit enabled" 'kit enabled' '^kit enabled: +yes'
  has "$T: a config: line" '^config:'
  lbl_ere "$T: base branch and compare ref" 'base branch' '^base branch: +main \(compare ref: main\)'
  lbl_ere "$T: logs are the worktree's" logs "^logs: +$WSWT/\\.agent/logs/?\$"
  has "$T: a specs: line" '^specs:'
  lbl_ere "$T: no test evidence" 'last run had test results' '^last run had test results: +unknown'
  lbl_has "$T: deploy config" 'deploy config' Dockerfile
  has "$T: a vendored paths: line" '^vendored paths:'
  lbl_ere "$T: deny list counts the workspace's and the global patterns" 'deny list' '^deny list: +3( |$)'
  has "$T: a code scanner: line" '^code scanner:'
  has "$T: the gate is off (no VERIFY_STAMP)" '[Gg]ate is off'
  indented "$T: the module's paths section" 'synthetic-ws-pkg  scripts: test'
  slot "$T: slot VERIFY_STACKS" 'VERIFY_STACKS' 'stack-demo\.sh'
  slot "$T: slot client-exposed prefixes, empty" 'client.?exposed' 'none|empty|not set|unset|off'
  core_tools "$T" "$ST" make
  tool_is "$T: a module's tool, present" synthtool-here ok
  tool_is "$T: a module's tool, missing" synthtool-gone missing
done
eq "workspace worktree R10: no stamp written" "$(s=("$WSWT"/.agent/verify-stamp*); echo "${#s[@]}")" 0

finish
