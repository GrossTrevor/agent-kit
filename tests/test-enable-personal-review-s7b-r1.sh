#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, which runs git when a hook runs
# core-enable-personal, review fix round S7b (S7B-1 .. S7B-8 but -5): one repro each, on scratch repos, run against this
# checkout's tools/kit-enable.sh and bin/kit-info copied into a scratch kit (a copy of the core plus the web mock's
# kit/, with the marker item). A new file: the earlier personal tests are locked.
#   S7B-1 an effective hook E that isn't executable is skipped by git: health FAILs, enable prints a chmod step
#   S7B-2 a relative core.hooksPath makes E differ per worktree: health checks every worktree, enable's steps name each
#   S7B-3 health_precommit runs from a workspace repo's linked worktree outside the workspace directory
#   S7B-4 an unconditional exit before R6's line in E means the line never runs
#   S7B-6 gitdir refuses a hooks directory that resolves outside the git directory and a KIT_NAME that isn't a name
#         (its health cases are in test-enable-personal-review-s7b-health.sh)
#   S7B-7 the hook is created without clobbering one that appeared since the check phase
#   S7B-8 check-ignore runs without GIT_LITERAL_PATHSPECS; any exit but 0 keeps the path in what is staged
# S7B-5 (a companion that is missing, not executable or stale is a FAIL) isn't here: it waits for D-6, which asks to
# edit the locked tests/test-kit-health-precommit.sh. Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset KIT_NAME WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME HAWTHORNE_RUN GIT_LITERAL_PATHSPECS
export TMPDIR="$WORK/tmp"
mkdir -p "$TMPDIR" "$WORK/kits" "$WORK/repos" || exit 2
NV="--no""-verify"
MARK='ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf'
LINE='"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/mock-web-kit-pre-commit" || exit 1'

mkkit() {  # mkkit <name> [adapter lines...]: $WORK/kits/<name> holds core/ (a copy of this checkout's) and kit/
  local d="$WORK/kits/$1" x; shift
  mkdir -p "$d/core" || return 1
  for x in VERSION bin lib hooks rules agents skills templates tools; do cp -R "$CORE/$x" "$d/core/$x" || return 1; done
  cp -R "$CORE/tests/mocks/web/kit" "$d/kit" || return 1
  printf '%s\n' "$MARK" >> "$d/kit/adapter.conf"
  for x in "$@"; do printf '%s\n' "$x" >> "$d/kit/adapter.conf"; done
  mkdir -p "$d/kit/templates"
  printf '# {{KIT_NAME}} config for __PROJECT__ (synthetic)\nT_SETTING=on\n' > "$d/kit/templates/marker.conf"
}
mkrepo() {  # mkrepo <dir>: a repo on branch work with one commit
  git init -q -b work "$1"
  printf 'x\n' > "$1/README"
  git -C "$1" add README
  git -C "$1" commit -q -m init
}
enable() { run bash -c 'cd "$1" && "$2/core/tools/kit-enable.sh" "$3" </dev/null' _ "$WORK" "$WORK/kits/$1" "$2"; }
health() { run bash -c 'cd "$1" && "$2/core/bin/kit-info" health "$3" </dev/null' _ "$1" "$WORK/kits/$2" "$NV"; }
hook() {  # hook <file> <mode> <line>...: a shell hook
  local f=$1 m=$2; shift 2
  mkdir -p "$(dirname -- "$f")"
  { printf '#!/bin/sh\n'; printf '%s\n' "$@"; } > "$f"
  chmod "$m" "$f"
}

mkkit gk ENABLE_PRECOMMIT=gitdir || exit 2

# ---- S7B-1 ---------------------------------------------------------------------------------------------------------
mkrepo "$WORK/repos/a1"
enable gk "$WORK/repos/a1"; code "S7B-1 enable" "$rc" 0
chmod 644 "$WORK/repos/a1/.git/hooks/pre-commit"
enable gk "$WORK/repos/a1"
code "S7B-1 a non-executable core hook: enable exits 0" "$rc" 0
hasnt "S7B-1 it isn't 'already there'" "\(the core's hook\)"
has "S7B-1 enable prints a chmod step" "chmod 755"
health "$WORK/repos/a1" gk
has "S7B-1 health FAILs pre-commit for the core's hook at 644" "^FAIL pre-commit .*(not|isn't) executable"
code "S7B-1 health exits 1" "$rc" 1
chmod 755 "$WORK/repos/a1/.git/hooks/pre-commit"
health "$WORK/repos/a1" gk
hasnt "S7B-1 control: mode 755 passes" "^FAIL pre-commit"
mkrepo "$WORK/repos/a2"
hook "$WORK/repos/a2/.git/hooks/pre-commit" 755 'echo team-hook'
enable gk "$WORK/repos/a2"
hook "$WORK/repos/a2/.git/hooks/pre-commit" 644 'echo team-hook' "$LINE"
health "$WORK/repos/a2" gk
has "S7B-1 health FAILs a 644 hook that holds R6's line" "^FAIL pre-commit .*(not|isn't) executable"
enable gk "$WORK/repos/a2"
has "S7B-1 enable prints a chmod step for it" "chmod 755"
chmod 755 "$WORK/repos/a2/.git/hooks/pre-commit"
health "$WORK/repos/a2" gk
hasnt "S7B-1 control: the same hook at 755 passes" "^FAIL pre-commit"

# ---- S7B-2 ---------------------------------------------------------------------------------------------------------
mkrepo "$WORK/repos/b1"
git -C "$WORK/repos/b1" config core.hooksPath .hooks-local
printf '/.hooks-local/\n' >> "$WORK/repos/b1/.git/info/exclude"
git -C "$WORK/repos/b1" worktree add -q -b agent "$WORK/repos/b1-wt"
enable gk "$WORK/repos/b1"
has "S7B-2 enable's steps name the linked worktree's hook" "b1-wt/\.hooks-local/pre-commit"
has "S7B-2 and the main checkout's" "b1/\.hooks-local/pre-commit"
hook "$WORK/repos/b1/.hooks-local/pre-commit" 755 "$LINE"
health "$WORK/repos/b1" gk
has "S7B-2 health from main FAILs the worktree whose hook is missing" "^FAIL pre-commit .*b1-wt"
code "S7B-2 exit 1" "$rc" 1
health "$WORK/repos/b1-wt" gk
has "S7B-2 health from the linked worktree FAILs it too" "^FAIL pre-commit .*b1-wt"
hook "$WORK/repos/b1-wt/.hooks-local/pre-commit" 755 "$LINE"
health "$WORK/repos/b1" gk
hasnt "S7B-2 control: both hooks run the line" "^FAIL pre-commit"
printf 'SECRET=x\n' > "$WORK/repos/b1-wt/.env"
git -C "$WORK/repos/b1-wt" add -f .env
run git -C "$WORK/repos/b1-wt" commit -q -m leak
code "S7B-2 control: the linked worktree's commit is refused" "$rc" 1

# ---- S7B-3 ---------------------------------------------------------------------------------------------------------
mkkit wsk ENABLE_PRECOMMIT=gitdir WORKSPACE_MODE=multi-repo-workspace 'WORKSPACE_REPOS=src/*' || exit 2
mkdir -p "$WORK/repos/ws/src"
mkrepo "$WORK/repos/ws/src/a"
git -C "$WORK/repos/ws/src/a" branch -q main
hook "$WORK/repos/ws/src/a/.git/hooks/pre-commit" 755 'echo team-hook'
enable wsk "$WORK/repos/ws"
code "S7B-3 workspace enable" "$rc" 0
git -C "$WORK/repos/ws/src/a" worktree add -q -b agent "$WORK/repos/outside-wt"
health "$WORK/repos/ws" wsk
has "S7B-3 from the workspace root: FAIL pre-commit" "^FAIL pre-commit src/a"
health "$WORK/repos/outside-wt" wsk
has "S7B-3 from a linked worktree outside the workspace: FAIL pre-commit too" "^FAIL pre-commit src/a"

# ---- S7B-4 ---------------------------------------------------------------------------------------------------------
mkrepo "$WORK/repos/d1"
hook "$WORK/repos/d1/.git/hooks/pre-commit" 755 'echo team-hook' 'exit 0'
enable gk "$WORK/repos/d1"
printf '%s\n' "$LINE" >> "$WORK/repos/d1/.git/hooks/pre-commit"
health "$WORK/repos/d1" gk
has "S7B-4 health FAILs a line after an exit" "^FAIL pre-commit .*d1"
enable gk "$WORK/repos/d1"
has "S7B-4 enable still prints the step" "Run the core's pre-commit check"
mkrepo "$WORK/repos/d2"
hook "$WORK/repos/d2/.git/hooks/pre-commit" 755 'echo team-hook' "$LINE" 'exit 0'
enable gk "$WORK/repos/d2"
hasnt "S7B-4 control: a line before the exit needs no step" "Run the core's pre-commit check"
health "$WORK/repos/d2" gk
hasnt "S7B-4 control: health passes it" "^FAIL pre-commit"

# ---- S7B-6 (enable's side; health's is in the -health file) --------------------------------------------------------
mkrepo "$WORK/repos/f1"
mkdir "$WORK/repos/f1/hooks-shared"
printf 'shared hooks\n' > "$WORK/repos/f1/hooks-shared/README"
git -C "$WORK/repos/f1" add hooks-shared
git -C "$WORK/repos/f1" commit -q -m shared
rm -rf "$WORK/repos/f1/.git/hooks"
ln -s ../hooks-shared "$WORK/repos/f1/.git/hooks"
enable gk "$WORK/repos/f1"
code "S7B-6 .git/hooks a symlink into the worktree: enable refuses" "$rc" 1
eq "S7B-6 and writes nothing there" "$(ls "$WORK/repos/f1/hooks-shared")" "README"
mkkit gk2 ENABLE_PRECOMMIT=gitdir 'KIT_NAME=../../escaped' || exit 2
mkrepo "$WORK/repos/f2"
git -C "$WORK/repos/f2" config core.hooksPath .husky
enable gk2 "$WORK/repos/f2"
code "S7B-6 a KIT_NAME holding a slash: enable refuses" "$rc" 1
has "S7B-6 and says why" "KIT_NAME"
if [[ -e $WORK/repos/f2/escaped-pre-commit ]]; then bad "S7B-6 nothing was written outside the git directory"; else ok; fi

# ---- S7B-7 ---------------------------------------------------------------------------------------------------------
mkrepo "$WORK/repos/g1"
REAL_GIT=$(command -v git)
mkdir -p "$WORK/shim"
cat > "$WORK/shim/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  if [[ \$a == refs/remotes/origin/HEAD && ! -e $WORK/repos/g1/.git/hooks/pre-commit ]]; then
    printf '#!/bin/sh\necho users-own-hook\n' > $WORK/repos/g1/.git/hooks/pre-commit; chmod 700 $WORK/repos/g1/.git/hooks/pre-commit
  fi
done
exec $REAL_GIT "\$@"
EOF
chmod 755 "$WORK/shim/git"
run env PATH="$WORK/shim:$PATH" bash -c 'cd "$1" && "$2/core/tools/kit-enable.sh" "$3" </dev/null' _ "$WORK" "$WORK/kits/gk" "$WORK/repos/g1"
code "S7B-7 a hook that appeared since the check: enable refuses" "$rc" 1
eq "S7B-7 the user's hook is intact" "$(cat "$WORK/repos/g1/.git/hooks/pre-commit")" $'#!/bin/sh\necho users-own-hook'
eq "S7B-7 and keeps its mode" "$(stat -c %a "$WORK/repos/g1/.git/hooks/pre-commit")" "700"

# ---- S7B-8 ---------------------------------------------------------------------------------------------------------
mkkit dk || exit 2
mkrepo "$WORK/repos/h1"
run env GIT_LITERAL_PATHSPECS=1 bash -c 'cd "$1" && "$2/core/tools/kit-enable.sh" "$3" </dev/null' _ "$WORK" "$WORK/kits/dk" "$WORK/repos/h1"
code "S7B-8 enable with GIT_LITERAL_PATHSPECS=1 inherited" "$rc" 0
st=$(git -C "$WORK/repos/h1" status --porcelain --untracked-files=all)
for p in .githooks/pre-commit .kit/mock.conf AGENTS.md CLAUDE.md; do
  out=$st; has "S7B-8 $p is staged as in 0.5.0" "^A  $p\$"
done
mkrepo "$WORK/repos/h2"
printf 'AGENTS.md\n' > "$WORK/repos/h2/.gitignore"
run env GIT_LITERAL_PATHSPECS=1 bash -c 'cd "$1" && "$2/core/tools/kit-enable.sh" "$3" </dev/null' _ "$WORK" "$WORK/kits/dk" "$WORK/repos/h2"
has "S7B-8 an ignored path is still listed as not staged" "created \(not staged: ignored\)"
st=$(git -C "$WORK/repos/h2" status --porcelain --untracked-files=all)
out=$st; hasnt "S7B-8 and isn't staged" "^A  AGENTS.md\$"
mkrepo "$WORK/repos/h3"
cat > "$WORK/shim/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ \$a == check-ignore ]] && exit 128; done
exec $REAL_GIT "\$@"
EOF
run env PATH="$WORK/shim:$PATH" bash -c 'cd "$1" && "$2/core/tools/kit-enable.sh" "$3" </dev/null' _ "$WORK" "$WORK/kits/dk" "$WORK/repos/h3"
st=$(git -C "$WORK/repos/h3" status --porcelain --untracked-files=all)
out=$st; has "S7B-8 check-ignore failing: the path is still staged" "^A  AGENTS.md\$"
mkrepo "$WORK/repos/h4"
cat > "$WORK/shim/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ \$a == check-ignore || \$a == add ]] && exit 128; done
exec $REAL_GIT "\$@"
EOF
run env PATH="$WORK/shim:$PATH" bash -c 'cd "$1" && "$2/core/tools/kit-enable.sh" "$3" </dev/null' _ "$WORK" "$WORK/kits/dk" "$WORK/repos/h4"
hasnt "S7B-8 when git add fails, nothing is listed as staged" "created \(staged\)"
has "S7B-8 and it says so" "not staged"

finish
