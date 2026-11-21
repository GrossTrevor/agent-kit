#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold a kit function's body, written into a scratch kit's adapter.sh
# core-install T14 (R37-R41, R43, R44 [PROPERTY], R45): tools/kit-enable.sh turns a kit on in a scratch repo or
# workspace. Each kit is built under $WORK as tests/install-fixtures.sh's if_kit builds one (<kit>/core, a copy of this
# core, next to <kit>/kit, a copy of a mock's kit/ with lines appended), and the script is always called by path as
# <kit>/core/tools/kit-enable.sh <dir>, from a cwd outside every repo, with KIT_ADAPTER unset and stdin from
# /dev/null. Scratch repos and workspaces live under $WORK only. Synthetic data only. Needs no git history.
#
# The contract kit-enable.sh keeps (what the implementer must meet):
#   <core>/tools/kit-enable.sh <dir>
#     repo mode: the git repo holding <dir> (a subdirectory works); WORKSPACE_MODE=multi-repo-workspace: <dir> is the
#     workspace root and kc_repos lists its repos.
#   exit 1, writing nothing (no file, no git config, nothing staged): <dir> not in a git repo; a linked worktree; no
#     ENABLE_FILES entry writes ENABLE_MARKER and it doesn't exist; an entry's template won't render (an unknown
#     {{KEY}}, or no such file), even when the core's entries come first.
#   ENABLE_FILES: the core's, then the kit's, a kit entry for the same destination replacing the core's; each written
#     only when the destination is missing, as `kit-info render <template>` prints it with __PROJECT__ (what
#     kit_project_name prints, run at the root; else the root's basename) and __SPECS__ (SPECS_DIR) replaced.
#   CLAUDE.md without an "@AGENTS.md" line: left byte-identical, and the report notes it (names CLAUDE.md and
#     @AGENTS.md).
#   repo mode, the marker just created, no origin/HEAD, main or master: the first REPO_CONFIG file ends with the line
#     BASE_BRANCH=<current branch>, appended after what the template rendered, and the report names BASE_BRANCH.
#     A base that can be found (main, or origin/HEAD), or a marker that was already there: no BASE_BRANCH line.
#   each repo: .githooks/pre-commit (mode 755) is the rendered templates/repo/pre-commit with __CONFIG_ENV_FILES__
#     replaced by the REPO_CONFIG paths ending .env, space-separated, in order (none: empty); written only when
#     missing. core.hooksPath becomes .githooks when unset; another value is left alone and the report names
#     hooksPath.
#   each repo's info/exclude: each ENABLE_EXCLUDES line (the core's .agent/ and /.claude/worktrees/, then the kit's)
#     appended once, the line right above it starting "# <KIT_NAME>", unless info/exclude or the repo's .gitignore
#     already has that exact line. What was in info/exclude before stays, unchanged, at its start.
#   repo mode: exactly what it created is staged (the hook as 100755); nothing is committed; a pre-existing untracked
#     file is never staged. A workspace root is never staged in, even when it is itself a git repo.
#   the report: exit 0, stdout names each file it created, and its last line says "nothing is committed". In a
#     workspace the root's files are at the root (none in the repos), the hook and excludes are in each repo (never in
#     a directory under it that isn't a repo), no BASE_BRANCH is written, and the report names BASE_BRANCH.
#   [PROPERTY] R44, over seeded random repos: every file that existed is byte-identical (content, mode and mtime); a
#     second run changes nothing (the work tree's files with their mtimes, .git's files' content, the index, the
#     local git config).
#
# T14_ENABLE names another script to test in place of the core's tools/kit-enable.sh (it's copied into each kit's
# core/tools/kit-enable.sh). T14_SEED and T14_ITER set the property's seed and iteration count.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
export GIT_CEILING_DIRECTORIES="$WORK"  # a scratch dir that isn't a repo stays one, wherever TMPDIR is
unset IF_INSTALLER KIT_NAME SKILL_ONBOARD WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME
EN_REF=${T14_ENABLE:-}
SEED=${T14_SEED:-1414}
ITER=${T14_ITER:-14}
KI="$CORE/bin/kit-info"
EN_CWD="$WORK/en-cwd"
mkdir -p "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/exp" || exit 2
if_setup || exit 2
cd "$EN_CWD" || exit 2
EN_OUT=""

# ---- helpers ---------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <web|workspace> [<adapter line>...]: $WORK/kits/<name>; prints its directory
  local d="$WORK/kits/$1"; shift
  if_kit "$d" "$@" || exit 2
  if [[ -n $EN_REF ]]; then cp -- "$EN_REF" "$d/core/tools/kit-enable.sh" && chmod 755 "$d/core/tools/kit-enable.sh" || exit 2; fi
  printf '%s\n' "$d"
}
web_marker_tpl() {  # web_marker_tpl <kit>: the template the scratch kits' marker entry names
  if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'T14_SETTING=on' || exit 2
}
enable() {  # enable <kit> <dir>: runs the kit's kit-enable.sh; sets rc, EN_OUT (stdout) and out (both)
  local k=$1 d=$2
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
  rc=$?
  out="$EN_OUT"$'\n'"$(cat "$WORK/en-err" 2>/dev/null)"
  if (( SHOW )); then printf '\n$ kit-enable %s (exit %s)\n%s\n' "$d" "$rc" "$out"; fi
  return 0
}
expect() {  # expect <kit> <template> <out> [<project>] [<specs>]: what kit-info render prints, then filled
  local s
  KIT_ADAPTER="$1/kit/adapter.conf" "$KI" render "$2" "$3" || exit 2
  s=$(cat -- "$3"; printf x); s=${s%x}
  s=${s//__PROJECT__/"${4:-}"}; s=${s//__SPECS__/"${5:-}"}
  printf '%s' "$s" > "$3"
}
expect_hook() {  # expect_hook <kit> <out> <config env files>
  local s
  KIT_ADAPTER="$1/kit/adapter.conf" "$KI" render "$CORE/templates/repo/pre-commit" "$2" || exit 2
  s=$(cat -- "$2"; printf x); s=${s%x}
  printf '%s' "${s//__CONFIG_ENV_FILES__/"$3"}" > "$2"
}
same() {  # same <what> <expected file> <actual file>
  if cmp -s -- "$2" "$3"; then ok; else out=$(diff -- "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi
}
wt_snap() {  # wt_snap <dir>: every directory, and every file with its type, mode, mtime and sha256, but .git
  local d=$1
  [[ -d $d ]] || { printf 'absent %s\n' "$d"; return 0; }
  ( cd "$d" || exit 1
    find . -name .git -prune -o -type d -printf 'dir %P\n' | LC_ALL=C sort
    find . -name .git -prune -o \( -type f -o -type l \) -printf '%P %y %m %T@ %l\n' | LC_ALL=C sort
    find . -name .git -prune -o -type f -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
}
git_snap() {  # git_snap <repo>: .git's files' content (the index and lock files aside), the index, the local config
  local r=$1 gd
  gd=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "no repo $r"; return 0; }
  ( cd "$gd" && find . -type f ! -name index ! -name '*.lock' -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
  git -C "$r" ls-files -s
  git -C "$r" config --local --list
  git -C "$r" rev-parse HEAD 2>/dev/null
}
snap() { local p; for p in "$@"; do wt_snap "$p"; git_snap "$p"; done; }
files_of() {  # files_of <wt_snap output>: its files' paths, sorted
  awk 'NF >= 4 { print $1 }' <<<"$1" | LC_ALL=C sort  # "dir <p>" and "<sha>  <p>" lines have two fields
}
staged() { git -C "$1" diff --cached --name-only | LC_ALL=C sort; }
exclude_of() { git -C "$1" rev-parse --path-format=absolute --git-path info/exclude; }
last_line() { local l; l=$(printf '%s\n' "$EN_OUT" | sed '/^[[:space:]]*$/d' | tail -n 1); printf '%s\n' "$l"; }
ends_nothing_committed() {  # ends_nothing_committed <what>
  local o=$out; out=$(last_line)
  has "$1: the report's last line says nothing is committed" 'nothing is committed'
  out=$o
}
excl_ok() {  # excl_ok <what> <repo> <kit name> <line>...: each line once in info/exclude, under a "# <kit name>" line
  local what=$1 r=$2 kn=$3 x ex n above; shift 3
  ex=$(exclude_of "$r") || { out="no info/exclude for $r"; bad "$what: info/exclude"; return; }
  for x in "$@"; do
    n=$(grep -cxF -- "$x" "$ex" 2>/dev/null); n=${n:-0}
    eq "$what: $x is in info/exclude once" "$n" 1
    above=$(awk -v x="$x" '$0 == x { print prev; exit } { prev = $0 }' "$ex" 2>/dev/null)
    out="$above"
    has "$what: the line above $x names the kit" "^# $kn( |\$)"
  done
}
refused() {  # refused <what> <before> <path>...: exit 1, something said, and every path as it was
  local what=$1 before=$2 after; shift 2
  code "$what: exit 1" 1
  has "$what: says why" '[^[:space:]]'
  after=$(snap "$@")
  eq "$what: writes nothing" "$after" "$before"
}

WEB_EXCL=(.agent/ /.claude/worktrees/ /.mock-output/)
WS_EXCL=(.agent/ /.claude/worktrees/)

# ---- repo mode on the web mock -----------------------------------------------------------------------------------------
K=$(mkkit main web 'ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf')
web_marker_tpl "$K"
cat >> "$K/kit/adapter.sh" <<'EOF'

kit_project_name() {  # T14: the name in the root's package.json
  local f=package.json
  [[ -f $f ]] || f="$KIT_ROOT/package.json"
  sed -n 's/.*"name": *"\([^"]*\)".*/\1/p' "$f" | head -n 1
}
EOF
R="$WORK/repos/main-repo"
new_git "$R" >/dev/null
printf '{ "name": "t14-pkg-name", "private": true }\n' > "$R/package.json"
git -C "$R" add package.json && git -C "$R" commit -qm 'a package name' || exit 2
head0=$(git -C "$R" rev-parse HEAD)
readme0=$(wt_snap "$R"); readme0=$(grep -E '^(README\.md|package\.json) ' <<<"$readme0")
enable "$K" "$R"
code "repo: exit 0" 0
for f in .kit/mock.conf AGENTS.md CLAUDE.md REVIEW.md .githooks/pre-commit; do
  if [[ -f $R/$f ]]; then ok; else out=""; bad "repo: $f is written"; fi
done
expect "$K" "$K/kit/templates/marker.conf" "$WORK/exp/marker" t14-pkg-name docs/specs
same "repo: the marker is the kit's template rendered and filled" "$WORK/exp/marker" "$R/.kit/mock.conf"
expect "$K" "$CORE/templates/repo/AGENTS.md" "$WORK/exp/agents" t14-pkg-name docs/specs
same "repo: AGENTS.md is the core's template rendered, __PROJECT__ from kit_project_name" "$WORK/exp/agents" "$R/AGENTS.md"
out=$(head -n 1 "$R/AGENTS.md" 2>/dev/null)
has "repo: AGENTS.md is titled with kit_project_name's name" '^# AGENTS\.md — t14-pkg-name$'
out=$(cat "$R/AGENTS.md" 2>/dev/null)
has "repo: AGENTS.md names SPECS_DIR" 'Specs live in `docs/specs/`'
hasnt "repo: AGENTS.md has no placeholder left" '__(PROJECT|SPECS)__|\{\{'
expect "$K" "$CORE/templates/repo/CLAUDE.md" "$WORK/exp/claude"
same "repo: CLAUDE.md is the core's template" "$WORK/exp/claude" "$R/CLAUDE.md"
out=$(cat "$R/CLAUDE.md" 2>/dev/null)
has "repo: CLAUDE.md imports AGENTS.md" '^@AGENTS\.md$'
expect "$K" "$K/kit/templates/review.md" "$WORK/exp/review" t14-pkg-name docs/specs
same "repo: REVIEW.md is the mock's template" "$WORK/exp/review" "$R/REVIEW.md"
expect_hook "$K" "$WORK/exp/hook" ""
same "repo: the hook is the core's pre-commit, with no config env files" "$WORK/exp/hook" "$R/.githooks/pre-commit"
if [[ -x $R/.githooks/pre-commit ]]; then ok; else out=""; bad "repo: the hook is executable"; fi
out=$(git -C "$R" config --get core.hooksPath)
eq "repo: core.hooksPath is .githooks" "$out" .githooks
excl_ok repo "$R" mock-web-kit "${WEB_EXCL[@]}"
eq "repo: exactly what it created is staged" "$(staged "$R")" \
  "$(printf '%s\n' .githooks/pre-commit .kit/mock.conf AGENTS.md CLAUDE.md REVIEW.md | LC_ALL=C sort)"
out=$(git -C "$R" ls-files -s -- .githooks/pre-commit)
has "repo: the hook is staged executable" '^100755 '
eq "repo: nothing is committed (HEAD)" "$(git -C "$R" rev-parse HEAD)" "$head0"
eq "repo: nothing is committed (one more commit than new_git's)" "$(git -C "$R" rev-list --count HEAD)" 2
after=$(wt_snap "$R"); after=$(grep -E '^(README\.md|package\.json) ' <<<"$after")
eq "repo: the files that were there are untouched" "$after" "$readme0"
out=$EN_OUT
for f in .kit/mock.conf AGENTS.md CLAUDE.md REVIEW.md .githooks/pre-commit; do
  has "repo: the report names $f" "${f//./\\.}"
done
ends_nothing_committed repo
out=$(cat "$R/.kit/mock.conf" 2>/dev/null)
hasnt "repo: main exists, so no BASE_BRANCH" '^BASE_BRANCH='

# ---- a kit's ENABLE_FILES entry for AGENTS.md replaces the core's; a subdirectory; config env files in the hook ---------
K2=$(mkkit own-agents web 'ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf' \
  'ENABLE_FILES=@KIT@/kit/templates/agents.md AGENTS.md' 'REPO_CONFIG=.kit/t14-a.env' 'REPO_CONFIG=.agent/t14-b.env')
web_marker_tpl "$K2"
if_put "$K2/kit/templates/agents.md" '# The kit own AGENTS for __PROJECT__ ({{KIT_NAME}})' 'Specs: __SPECS__' || exit 2
R2="$WORK/repos/own-agents"
new_git "$R2" >/dev/null
mkdir -p "$R2/deep/er"
enable "$K2" "$R2/deep/er"
code "own AGENTS.md: exit 0" 0
expect "$K2" "$K2/kit/templates/agents.md" "$WORK/exp/own-agents" own-agents docs/specs
same "own AGENTS.md: the kit's template, not the core's, at the repo's root" "$WORK/exp/own-agents" "$R2/AGENTS.md"
out=$(cat "$R2/AGENTS.md" 2>/dev/null)
hasnt "own AGENTS.md: nothing from the core's template" '^## (What this is|Layout)'
has "own AGENTS.md: __PROJECT__ is the root's basename without kit_project_name" '^# The kit own AGENTS for own-agents \(mock-web-kit\)$'
if [[ -e $R2/deep/er/AGENTS.md || -e $R2/deep/AGENTS.md ]]; then out=""; bad "own AGENTS.md: nothing written in the subdirectory"; else ok; fi
same "own AGENTS.md: CLAUDE.md still the core's" "$WORK/exp/claude" "$R2/CLAUDE.md"
expect_hook "$K2" "$WORK/exp/hook2" ".kit/t14-a.env .agent/t14-b.env"
same "own AGENTS.md: the hook lists the REPO_CONFIG files ending .env" "$WORK/exp/hook2" "$R2/.githooks/pre-commit"
ends_nothing_committed "own AGENTS.md"

# ---- CLAUDE.md without @AGENTS.md (R39); a foreign core.hooksPath; an exclude already in .gitignore or info/exclude --------
R3="$WORK/repos/kept"
new_git "$R3" >/dev/null
if_put "$R3/CLAUDE.md" '# Notes for agents (synthetic)' 'Read the docs folder first.' || exit 2
if_put "$R3/.gitignore" 'node_modules/' '/.mock-output/' || exit 2
git -C "$R3" add CLAUDE.md .gitignore && git -C "$R3" commit -qm 'own CLAUDE.md' || exit 2
git -C "$R3" config core.hooksPath .husky || exit 2
EX3=$(exclude_of "$R3") || exit 2
mkdir -p "$(dirname "$EX3")" && printf '# mine\n.agent/\n' >> "$EX3" || exit 2
ex3_before=$(cat "$EX3")
claude3=$(sha256sum < "$R3/CLAUDE.md")
enable "$K" "$R3"
code "kept: exit 0" 0
eq "kept: CLAUDE.md without @AGENTS.md is byte-identical" "$(sha256sum < "$R3/CLAUDE.md")" "$claude3"
has "kept: the report notes CLAUDE.md" 'CLAUDE\.md'
has "kept: the note names @AGENTS.md" '@AGENTS\.md'
out=$(git -C "$R3" config --get core.hooksPath)
eq "kept: a foreign core.hooksPath is left alone" "$out" .husky
out=$EN_OUT
has "kept: the report notes core.hooksPath" 'hooksPath'
if [[ -x $R3/.githooks/pre-commit ]]; then ok; else out=""; bad "kept: the hook is still installed"; fi
n=$(grep -cxF -- /.mock-output/ "$EX3"); eq "kept: an exclude in .gitignore isn't added" "${n:-0}" 0
n=$(grep -cxF -- .agent/ "$EX3"); eq "kept: an exclude already in info/exclude isn't added again" "${n:-0}" 1
excl_ok kept "$R3" mock-web-kit /.claude/worktrees/
ex3_now=$(cat "$EX3")
eq "kept: info/exclude keeps what it had, at its start" "${ex3_now:0:${#ex3_before}}" "$ex3_before"
out=$(staged "$R3")
hasnt "kept: CLAUDE.md isn't staged" '^CLAUDE\.md$'
hasnt "kept: .gitignore isn't staged" '^\.gitignore$'
ends_nothing_committed kept

# ---- no main, master or origin/HEAD: BASE_BRANCH (R40) ----------------------------------------------------------------
R4="$WORK/repos/trunk-only"
new_git "$R4" trunk >/dev/null
enable "$K" "$R4"
code "no base: exit 0" 0
# kit_project_name reads package.json, which this repo doesn't have: it prints nothing, so the root's basename
expect "$K" "$K/kit/templates/marker.conf" "$WORK/exp/marker4" trunk-only docs/specs
printf 'BASE_BRANCH=trunk\n' >> "$WORK/exp/marker4"
same "no base: the first REPO_CONFIG file is the template, then BASE_BRANCH=trunk" "$WORK/exp/marker4" "$R4/.kit/mock.conf"
out=$(head -n 1 "$R4/AGENTS.md" 2>/dev/null)
has "no base: kit_project_name printing nothing gives the root's basename" '^# AGENTS\.md — trunk-only$'
out=$EN_OUT
has "no base: the report notes BASE_BRANCH" 'BASE_BRANCH'
out=$(staged "$R4")
has "no base: the marker is staged" '^\.kit/mock\.conf$'
ends_nothing_committed "no base"

R4o="$WORK/repos/trunk-origin"
new_git "$R4o" trunk >/dev/null
git -C "$R4o" update-ref refs/remotes/origin/trunk HEAD || exit 2
git -C "$R4o" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/trunk || exit 2
enable "$K" "$R4o"
code "origin/HEAD: exit 0" 0
out=$(cat "$R4o/.kit/mock.conf" 2>/dev/null)
has "origin/HEAD: the marker is written" 'T14_SETTING=on'
hasnt "origin/HEAD: the base is found, so no BASE_BRANCH" '^BASE_BRANCH='

R4m="$WORK/repos/trunk-marker"
new_git "$R4m" trunk >/dev/null
if_put "$R4m/.kit/mock.conf" '# my own config (synthetic)' || exit 2
m4=$(wt_snap "$R4m"); m4=$(grep -E '^\.kit/mock\.conf ' <<<"$m4")
enable "$K" "$R4m"
code "marker there: exit 0" 0
a4=$(wt_snap "$R4m"); a4=$(grep -E '^\.kit/mock\.conf ' <<<"$a4")
eq "marker there: the marker is untouched, no BASE_BRANCH appended" "$a4" "$m4"
out=$(staged "$R4m")
hasnt "marker there: an untracked file it didn't create isn't staged" '^\.kit/mock\.conf$'
has "marker there: AGENTS.md is still written and staged" '^AGENTS\.md$'

# ---- refusals that write nothing ----------------------------------------------------------------------------------------
P="$WORK/repos/plain-dir"
mkdir -p "$P/sub"
before=$(wt_snap "$P")
enable "$K" "$P/sub"
code "not a repo: exit 1" 1
has "not a repo: says why" '[^[:space:]]'
eq "not a repo: writes nothing" "$(wt_snap "$P")" "$before"

RW="$WORK/repos/has-worktree"
new_git "$RW" >/dev/null
git -C "$RW" worktree add -q -b t14-linked "$WORK/repos/linked" || exit 2
before=$(snap "$RW" "$WORK/repos/linked")
enable "$K" "$WORK/repos/linked"
refused "a linked worktree" "$before" "$RW" "$WORK/repos/linked"

KN=$(mkkit no-marker web)
RN="$WORK/repos/no-marker"
new_git "$RN" >/dev/null
before=$(snap "$RN")
enable "$KN" "$RN"
refused "no entry writes the marker" "$before" "$RN"

KB=$(mkkit bad-template web 'ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf' \
  'ENABLE_FILES=@KIT@/kit/templates/bad.md BAD.md')
web_marker_tpl "$KB"
if_put "$KB/kit/templates/bad.md" '# names {{T14_NO_SUCH_KEY}}' || exit 2
RB="$WORK/repos/bad-template"
new_git "$RB" >/dev/null
before=$(snap "$RB")
enable "$KB" "$RB"
refused "a template with an unknown key" "$before" "$RB"

KM=$(mkkit missing-template web 'ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf' \
  'ENABLE_FILES=@KIT@/kit/templates/t14-not-there.md NOPE.md')
web_marker_tpl "$KM"
RM="$WORK/repos/missing-template"
new_git "$RM" >/dev/null
before=$(snap "$RM")
enable "$KM" "$RM"
refused "a template that doesn't exist" "$before" "$RM"

# ---- workspace mode on the workspace mock --------------------------------------------------------------------------------
KW=$(mkkit ws workspace 'ENABLE_FILES=@KIT@/kit/templates/ws.conf .wskit/kit.conf')
if_put "$KW/kit/templates/ws.conf" '# {{KIT_NAME}} workspace config for __PROJECT__ (synthetic)' || exit 2
W="$WORK/t14-ws"
mkdir -p "$W/src/notes" || exit 2
new_git "$W/src/alpha" trunk >/dev/null
new_git "$W/src/beta" trunk >/dev/null
printf 'plain notes\n' > "$W/src/notes/readme.txt"
notes0=$(wt_snap "$W/src/notes")
enable "$KW" "$W"
code "workspace: exit 0" 0
expect "$KW" "$KW/kit/templates/ws.conf" "$WORK/exp/ws-marker" t14-ws specs
same "workspace: the marker at the root, with no BASE_BRANCH" "$WORK/exp/ws-marker" "$W/.wskit/kit.conf"
expect "$KW" "$CORE/templates/repo/AGENTS.md" "$WORK/exp/ws-agents" t14-ws specs
same "workspace: AGENTS.md at the root, named for it, with its SPECS_DIR" "$WORK/exp/ws-agents" "$W/AGENTS.md"
expect "$KW" "$CORE/templates/repo/CLAUDE.md" "$WORK/exp/ws-claude"
same "workspace: CLAUDE.md at the root" "$WORK/exp/ws-claude" "$W/CLAUDE.md"
expect_hook "$KW" "$WORK/exp/ws-hook" ""
for r in alpha beta; do
  for f in AGENTS.md CLAUDE.md .wskit/kit.conf; do
    if [[ -e $W/src/$r/$f ]]; then out=""; bad "workspace: no $f in $r"; else ok; fi
  done
  same "workspace: the hook in $r" "$WORK/exp/ws-hook" "$W/src/$r/.githooks/pre-commit"
  if [[ -x $W/src/$r/.githooks/pre-commit ]]; then ok; else out=""; bad "workspace: $r's hook is executable"; fi
  out=$(git -C "$W/src/$r" config --get core.hooksPath)
  eq "workspace: $r's core.hooksPath" "$out" .githooks
  excl_ok "workspace: $r" "$W/src/$r" mock-workspace-kit "${WS_EXCL[@]}"
  eq "workspace: nothing committed in $r" "$(git -C "$W/src/$r" rev-list --count HEAD)" 1
done
eq "workspace: a directory that isn't a repo is untouched" "$(wt_snap "$W/src/notes")" "$notes0"
out=$EN_OUT
has "workspace: the report notes the BASE_BRANCH skip" 'BASE_BRANCH'
ends_nothing_committed workspace

W2="$WORK/t14-ws-git"
mkdir -p "$W2" || exit 2
new_git "$W2" >/dev/null
printf 'src/\n' > "$W2/.gitignore"
git -C "$W2" add .gitignore && git -C "$W2" commit -qm 'ignore the repos' || exit 2
new_git "$W2/src/gamma" trunk >/dev/null
enable "$KW" "$W2"
code "workspace in a repo: exit 0" 0
if [[ -f $W2/.wskit/kit.conf ]]; then ok; else out=""; bad "workspace in a repo: the marker at the root"; fi
eq "workspace in a repo: nothing staged at the root" "$(staged "$W2")" ""
if [[ -x $W2/src/gamma/.githooks/pre-commit ]]; then ok; else out=""; bad "workspace in a repo: the hook in gamma"; fi

# ---- [PROPERTY] R44: what exists is never touched, and a second run changes nothing ------------------------------------
KP=$(mkkit prop web 'ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf')
web_marker_tpl "$KP"
RANDOM=$SEED
pick() { (( RANDOM % 2 )); }
pfail=0
for ((i = 0; i < ITER; i++)); do
  r="$WORK/prop/r$i"
  if pick; then br=main; else br=trunk; fi
  new_git "$r" "$br" >/dev/null
  pre=()
  for f in AGENTS.md CLAUDE.md REVIEW.md .kit/mock.conf .githooks/pre-commit .agent/mock.local.conf; do
    pick || continue
    case $f in
      CLAUDE.md) if pick; then if_put "$r/$f" '# own (synthetic)' '@AGENTS.md'; else if_put "$r/$f" "# own $RANDOM"; fi ;;
      *) if_put "$r/$f" "# pre-existing $f $RANDOM (synthetic)" ;;
    esac
    if pick; then chmod 755 "$r/$f"; fi
    pre+=("$f")
    if pick; then git -C "$r" add -- "$f" && git -C "$r" commit -qm "own $f" || exit 2; fi
  done
  gi=() ex=()
  for x in "${WEB_EXCL[@]}"; do
    if pick; then gi+=("$x"); elif pick; then ex+=("$x"); fi
  done
  if [[ -n ${gi[*]+x} ]] || pick; then if_put "$r/.gitignore" '# synthetic' ${gi[@]+"${gi[@]}"} || exit 2; pre+=(.gitignore); fi
  exf=$(exclude_of "$r") || exit 2
  [[ -z ${ex[*]+x} ]] || printf '%s\n' "${ex[@]}" >> "$exf"
  case $((RANDOM % 3)) in 0) hp="" ;; 1) hp=.githooks ;; *) hp=.husky ;; esac
  [[ -z $hp ]] || git -C "$r" config core.hooksPath "$hp"
  w0=$(wt_snap "$r")
  ex0=$(cat "$exf")
  head0=$(git -C "$r" rev-parse HEAD)
  untracked0=$(git -C "$r" ls-files --others --exclude-standard | LC_ALL=C sort)
  enable "$KP" "$r"
  bad0=$fail
  code "property $i: the first run exits 0" 0
  w1=$(wt_snap "$r")
  for f in "${pre[@]}"; do
    a=$(grep -E "^${f//./\\.} " <<<"$w0"); b=$(grep -E "^${f//./\\.} " <<<"$w1")
    eq "property $i: $f, which existed, is byte-identical with its mode and mtime" "$b" "$a"
  done
  ex1=$(cat "$exf")
  eq "property $i: info/exclude keeps what it had, at its start" "${ex1:0:${#ex0}}" "$ex0"
  for x in "${WEB_EXCL[@]}"; do
    n=$(grep -cxF -- "$x" "$exf"); n=${n:-0}
    want=1; for g in ${gi[@]+"${gi[@]}"}; do [[ $g == "$x" ]] && want=0; done
    eq "property $i: $x is in info/exclude $want time(s)" "$n" "$want"
  done
  out=$(git -C "$r" config --get core.hooksPath)
  eq "property $i: core.hooksPath" "$out" "${hp:-.githooks}"
  eq "property $i: nothing is committed" "$(git -C "$r" rev-parse HEAD)" "$head0"
  st=$(staged "$r")
  out=$st
  for f in $untracked0; do hasnt "property $i: $f, untracked before, isn't staged" "^${f//./\\.}\$"; done
  new=$(comm -13 <(files_of "$w0") <(files_of "$w1") | grep -v '^\.agent/')
  eq "property $i: exactly the files it created are staged" "$st" "$new"
  before=$(snap "$r")
  enable "$KP" "$r"
  code "property $i: the second run exits 0" 0
  eq "property $i: the second run changes nothing" "$(snap "$r")" "$before"
  ends_nothing_committed "property $i"
  (( fail == bad0 )) || pfail=1
done
(( pfail == 0 )) || echo "# property seed $SEED, $ITER iterations (T14_SEED, T14_ITER)"

finish
