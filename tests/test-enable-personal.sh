#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line and the pinned 0.5.0 enable script
# core-enable-personal T4 (R2, R6, R7 [PROPERTY], R9, R13, R14): tools/kit-enable.sh with ENABLE_CORE_FILES=off, with
# ENABLE_PRECOMMIT=gitdir, and its staging of ignored paths. Each kit is built under $WORK as tests/install-fixtures.sh's
# if_kit builds one (<kit>/core, a copy of this core, next to <kit>/kit, a copy of a mock's kit/ with lines appended;
# the last s-kind line wins), and enable is always called by path as <kit>/core/tools/kit-enable.sh <dir>, from a cwd
# outside every repo, with KIT_ADAPTER unset, stdin from /dev/null and GIT_CEILING_DIRECTORIES=$WORK. Both mocks.
# Scratch repos and workspaces live under $WORK only. Synthetic data only. Needs no git history.
#
# The contract (docs/specs/core-enable-personal/plan.md, "Settled"):
#   G = $(git rev-parse --path-format=absolute --git-common-dir)/hooks, where the core writes in gitdir;
#   E = $(git rev-parse --path-format=absolute --git-path hooks)/pre-commit, the hook git runs.
#   R6's line, exactly: "$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
#   gitdir, per repo, decided before any write:
#     1. E byte-identical to the rendered hook: kept, nothing written, no step;
#     2. the hooks path unset and nothing at G/pre-commit: the rendered hook written there, 755, "created" names it as
#        in the git directory;
#     3. otherwise G/<KIT_NAME>-pre-commit: a different one there refuses (exit 1, nothing written anywhere); missing,
#        written (755). Unless E holds R6's line, one step (lib/steps.sh, passes steps_lint --generated) whose header
#        names E and whose text fence holds R6's line alone; when E is missing the step says to create it (#!/bin/sh,
#        755). Enable never writes E, the worktree or the git config.
#   off: the core's two ENABLE_FILES items (template under the core's templates/repo/) and the @AGENTS.md note are
#     skipped; a kit's items are written; no marker item and no marker refuses.
#   a bad ENABLE_CORE_FILES or ENABLE_PRECOMMIT value: exit 1, nothing written.
#   staging: a created path git ignores is written, not staged, and listed under "created (not staged: ignored)".
#   the defaults: what is written, staged and configured, and the report, are what 0.5.0's script gives (pinned below,
#     as tools/kit-enable.sh was when T4 started).
#
# T4_ENABLE names another script to test in place of the core's tools/kit-enable.sh (copied into each kit's
# core/tools/kit-enable.sh, never into the pinned 0.5.0 kits). T4_SEED and T4_ITER set the property's seed and
# iteration count.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset IF_INSTALLER KIT_NAME SKILL_ONBOARD WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME
EN_REF=${T4_ENABLE:-}
SEED=${T4_SEED:-4404}
ITER=${T4_ITER:-12}
KI="$CORE/bin/kit-info"
EN_CWD="$WORK/en-cwd"
EN_FILE="$WORK/en-out"
mkdir -p "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/exp" || exit 2
if_setup || exit 2
cd "$EN_CWD" || exit 2
EN_OUT=""
MARK='ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf'
WSMARK='ENABLE_FILES=@KIT@/kit/templates/ws.conf .wskit/kit.conf'
WEB_DESTS=(AGENTS.md CLAUDE.md REVIEW.md .kit/mock.conf)
WK="mock-web-kit"
WSK="mock-workspace-kit"

# ---- the 0.5.0 script, pinned (tools/kit-enable.sh as it was when T4 started) -----------------------------------------
cat > "$WORK/kit-enable-0.5.0.sh" <<'T4_PINNED_ENABLE'
#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# kit-enable — turn the kit whose kit/adapter.conf sits next to this core on in a repo or a workspace (core-install).
#
#   <core>/tools/kit-enable.sh <dir>     repo mode: the git repo holding <dir> (its main checkout, never a linked
#                                        worktree). WORKSPACE_MODE=multi-repo-workspace: <dir> is the workspace root.
#   <core>/tools/kit-enable.sh --help    this text
#
# It writes only what's missing, and never overwrites or deletes a file:
#   each ENABLE_FILES entry (the core's, then the kit's; a kit entry for the same destination replaces the core's),
#     rendered with kit-info render, then __PROJECT__ (kit_project_name, else the root's basename) and __SPECS__
#     (SPECS_DIR) filled in. In a workspace they go at the root;
#   BASE_BRANCH=<current branch> in the first REPO_CONFIG file, in repo mode, when it has just written the marker and
#     there's no origin/HEAD, main or master;
#   in each repo: .githooks/pre-commit and core.hooksPath (left alone, with a note, when it names something else),
#     and each ENABLE_EXCLUDES line in info/exclude under a "# <KIT_NAME>" line, unless it or .gitignore has it.
# Every template is rendered before the first write, so a refusal leaves everything as it was. In repo mode what it
# created is staged; nothing is ever committed.
# Exit: 0 enabled, 1 refused, 2 usage.
set -uo pipefail

usage_exit() { printf 'kit-enable: %s (see --help)\n' "$*" >&2; exit 2; }
dir=""
while (( $# )); do
  case $1 in
    -h|--help) awk 'NR > 1 && /^# shellcheck/ {next} NR > 1 && /^#/ {print; next} NR > 1 {exit}' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*) usage_exit "unknown flag: $1" ;;
    *) [[ -z $dir ]] || usage_exit "one directory only"; dir=$1; shift ;;
  esac
done
[[ -n $dir ]] || usage_exit "usage: kit-enable.sh <dir>"

SELF=$(readlink -f -- "${BASH_SOURCE[0]}") || exit 1
CORE_HOME=$(cd "$(dirname "$SELF")/.." && pwd -P) || exit 1
export CORE_HOME
# shellcheck source=../lib/adapter.sh
. "$CORE_HOME/lib/adapter.sh"
# shellcheck source=../lib/common.sh
. "$CORE_HOME/lib/common.sh"
# shellcheck source=../lib/install/common.sh
. "$CORE_HOME/lib/install/common.sh"
KI="$CORE_HOME/bin/kit-info"

kitname=$(ka_get KIT_NAME) || exit 1
marker=$(ka_get ENABLE_MARKER) || exit 1
specs=$(ka_get SPECS_DIR) || exit 1

# ---- where ---------------------------------------------------------------------------------------------------------
[[ -d $dir ]] || ki_die "$dir is not a directory"
if kc_multi; then
  multi=1
  root=$(cd "$dir" && pwd -P) || ki_die "can't enter $dir"
  # kc_repos' status is its last glob match's test (a non-repo there makes it 1), so only its output counts.
  repos=$(kc_repos "$root") || true
  [[ -n $repos ]] || ki_die "no repos in the workspace $root ($(ka_get WORKSPACE_REPOS | paste -sd' '))"
else
  multi=0
  root=$(repo_root "$dir") || ki_die "$dir is not in a git repo"
  [[ -n $root ]] || ki_die "$dir is not in a git repo"
  is_linked_worktree "$root" && ki_die "$root is a linked worktree: run this on the main checkout"
  repos=$root
fi

name=""
if ka_has kit_project_name; then
  name=$(cd "$root" && MAIN=$root ka_call kit_project_name 2>/dev/null) || name=""
  name=${name%%$'\n'*}
fi
[[ -n $name ]] || name=$(basename "$root")

# ---- check and render everything first -----------------------------------------------------------------------------
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT

fill() {  # fill <file>: __PROJECT__ and __SPECS__, in bash, so no character in either is special
  local s
  s=$(cat -- "$1"; printf x) || return 1
  s=${s%x}; s=${s//__PROJECT__/"$name"}; s=${s//__SPECS__/"$specs"}
  printf '%s' "$s" > "$1"
}

declare -A tpl_of=()
dests=()
while IFS= read -r line; do
  [[ -n $line ]] || continue
  [[ $line == *' '* ]] || ki_die "ENABLE_FILES entry '$line' has no destination"
  t=${line% *}; d=${line##* }
  case /$d/ in /../*|*/../*|//*) ki_die "ENABLE_FILES destination '$d' must be a path inside the repo" ;; esac
  [[ -n ${tpl_of[$d]+x} ]] || dests+=("$d")
  tpl_of[$d]=$t
done < <(ka_get ENABLE_FILES)

[[ -n ${tpl_of[$marker]+x} || -f $root/$marker ]] ||
  ki_die "no ENABLE_FILES entry writes $marker, and it doesn't exist: the kit can't be turned on"

n=0
declare -A staged_of=()
for d in "${dests[@]}"; do
  [[ -e $root/$d || -L $root/$d ]] && continue
  n=$((n + 1))
  "$KI" render "${tpl_of[$d]}" "$TMP/f$n" 2>"$TMP/err" || ki_die "${tpl_of[$d]} won't render: $(cat "$TMP/err")"
  fill "$TMP/f$n" || ki_die "can't fill ${tpl_of[$d]}"
  staged_of[$d]="$TMP/f$n"
done

cfgenv=""
while IFS= read -r c; do [[ $c == *.env ]] && cfgenv+="${cfgenv:+ }$c"; done < <(ka_get REPO_CONFIG)
"$KI" render "$CORE_HOME/templates/repo/pre-commit" "$TMP/hook" 2>"$TMP/err" ||
  ki_die "the pre-commit template won't render: $(cat "$TMP/err")"
hook=$(cat "$TMP/hook"; printf x); hook=${hook%x}
printf '%s' "${hook//__CONFIG_ENV_FILES__/"$cfgenv"}" > "$TMP/hook"

# ---- write ---------------------------------------------------------------------------------------------------------
created=() kept=() notes=() to_stage=()
for d in "${dests[@]}"; do
  if [[ -z ${staged_of[$d]+x} ]]; then
    kept+=("$d")
    if [[ $d == CLAUDE.md ]] && ! grep -qxF '@AGENTS.md' "$root/$d" 2>/dev/null; then
      notes+=("CLAUDE.md doesn't import AGENTS.md: add a line @AGENTS.md (or let /$(ka_get SKILL_ONBOARD) merge them)")
    fi
    continue
  fi
  mkdir -p "$(dirname -- "$root/$d")" || ki_die "can't make the directory for $d"
  cp -- "${staged_of[$d]}" "$root/$d" || ki_die "can't write $d"
  created+=("$d"); to_stage+=("$d")
done

created_marker=0
for d in "${created[@]+"${created[@]}"}"; do [[ $d == "$marker" ]] && created_marker=1; done
if (( multi )); then
  notes+=("BASE_BRANCH not set: in a workspace each repo's base is its own (set it in a repo's config if it needs one)")
elif (( created_marker )) && ! git -C "$root" symbolic-ref -q refs/remotes/origin/HEAD >/dev/null &&
     ! git -C "$root" rev-parse --verify -q main >/dev/null && ! git -C "$root" rev-parse --verify -q master >/dev/null; then
  cur=$(git -C "$root" symbolic-ref --short -q HEAD) || cur=""
  cfg=$(kc_config_name)
  created_cfg=0
  for d in "${created[@]+"${created[@]}"}"; do [[ $d == "$cfg" ]] && created_cfg=1; done
  if [[ -n $cur && -n $cfg ]] && { (( created_cfg )) || [[ ! -e $root/$cfg ]]; }; then
    mkdir -p "$(dirname -- "$root/$cfg")"
    if [[ -s $root/$cfg && $(tail -c1 "$root/$cfg") != "" ]]; then printf '\n' >> "$root/$cfg"; fi
    printf 'BASE_BRANCH=%s\n' "$cur" >> "$root/$cfg"
    (( created_cfg )) || { created+=("$cfg"); to_stage+=("$cfg"); }
    notes+=("no main, master or origin/HEAD: set BASE_BRANCH=$cur in $cfg (change it if work merges elsewhere)")
  fi
fi

while IFS= read -r r; do
  [[ -n $r ]] || continue
  if (( multi )); then rel=$(kc_repo_name "$r" "$root")/; else rel=""; fi
  if [[ -e $r/.githooks/pre-commit || -L $r/.githooks/pre-commit ]]; then kept+=("$rel.githooks/pre-commit")
  else
    { mkdir -p "$r/.githooks" && cp -- "$TMP/hook" "$r/.githooks/pre-commit" && chmod 755 "$r/.githooks/pre-commit"; } ||
      ki_die "can't write $rel.githooks/pre-commit"
    created+=("$rel.githooks/pre-commit")
    (( multi )) || to_stage+=(.githooks/pre-commit)
  fi
  hp=$(git -C "$r" config --get core.hooksPath) || hp=""
  if [[ -z $hp ]]; then git -C "$r" config core.hooksPath .githooks
  elif [[ $hp != .githooks ]]; then
    notes+=("${rel}core.hooksPath is '$hp': left alone; add the checks in .githooks/pre-commit there yourself")
  fi
  ex=$(git -C "$r" rev-parse --path-format=absolute --git-path info/exclude) || ki_die "can't find $r's info/exclude"
  { mkdir -p "$(dirname -- "$ex")" && touch -- "$ex"; } || ki_die "can't write $ex"
  while IFS= read -r x; do
    [[ -n $x ]] || continue
    grep -qxF -- "$x" "$ex" 2>/dev/null && continue
    grep -qxF -- "$x" "$r/.gitignore" 2>/dev/null && continue
    if [[ -s $ex && $(tail -c1 "$ex") != "" ]]; then printf '\n' >> "$ex"; fi
    printf '# %s\n%s\n' "$kitname" "$x" >> "$ex"
  done < <(ka_get ENABLE_EXCLUDES)
done <<<"$repos"

if (( ! multi )) && [[ -n ${to_stage[*]+x} ]]; then
  git -C "$root" add -- "${to_stage[@]}" || notes+=("couldn't stage what it created: stage it yourself")
fi

# ---- report --------------------------------------------------------------------------------------------------------
if (( multi )); then echo "$kitname enabled in the workspace $root"; else echo "$kitname enabled: $root"; fi
if [[ -n ${created[*]+x} ]]; then
  if (( multi )); then echo "  created:"; else echo "  created (staged):"; fi
  printf '    %s\n' "${created[@]}"
fi
[[ -z ${kept[*]+x} ]] || { echo "  already there, left alone:"; printf '    %s\n' "${kept[@]}"; }
[[ -z ${notes[*]+x} ]] || { echo "  notes:"; printf '    - %s\n' "${notes[@]}"; }
echo "  nothing is committed: review with 'git status' and 'git diff --cached', and commit when ready"
exit 0
T4_PINNED_ENABLE
chmod 755 "$WORK/kit-enable-0.5.0.sh" || exit 2

# ---- helpers ---------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <web|workspace> [<adapter line>...]: $WORK/kits/<name>; prints its directory
  local d="$WORK/kits/$1"; shift
  if_kit "$d" "$@" || exit 2
  if [[ -n $EN_REF ]]; then cp -- "$EN_REF" "$d/core/tools/kit-enable.sh" && chmod 755 "$d/core/tools/kit-enable.sh" || exit 2; fi
  printf '%s\n' "$d"
}
mkkit_old() {  # mkkit_old <name> <web|workspace> [<adapter line>...]: a kit whose enable is the pinned 0.5.0 script
  local d="$WORK/kits/$1"; shift
  if_kit "$d" "$@" || exit 2
  cp -- "$WORK/kit-enable-0.5.0.sh" "$d/core/tools/kit-enable.sh" && chmod 755 "$d/core/tools/kit-enable.sh" || exit 2
  printf '%s\n' "$d"
}
web_marker_tpl() { if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'T4_SETTING=on' || exit 2; }
ws_marker_tpl() { if_put "$1/kit/templates/ws.conf" '# {{KIT_NAME}} workspace config for __PROJECT__ (synthetic)' || exit 2; }
enable() {  # enable <kit> <dir>: runs the kit's kit-enable.sh; sets rc, EN_OUT (stdout) and out (both)
  local k=$1 d=$2
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
  rc=$?
  out="$EN_OUT"$'\n'"$(cat "$WORK/en-err" 2>/dev/null)"
  printf '%s\n' "$EN_OUT" > "$EN_FILE"
  if (( SHOW )); then printf '\n$ kit-enable %s (exit %s)\n%s\n' "$d" "$rc" "$out"; fi
  return 0
}
nz() { if (( rc != 0 )); then ok; else bad "$1 (exit 0, wanted non-zero)"; fi; }
expect() {  # expect <kit> <template> <out> [<project>] [<specs>]: what kit-info render prints, then filled
  local s
  KIT_ADAPTER="$1/kit/adapter.conf" "$KI" render "$2" "$3" || exit 2
  s=$(cat -- "$3"; printf x); s=${s%x}
  s=${s//__PROJECT__/"${4:-}"}; s=${s//__SPECS__/"${5:-}"}
  printf '%s' "$s" > "$3"
}
expect_hook() {  # expect_hook <kit> <out> <config env files>: the rendered, filled core hook
  local s
  KIT_ADAPTER="$1/kit/adapter.conf" "$KI" render "$CORE/templates/repo/pre-commit" "$2" || exit 2
  s=$(cat -- "$2"; printf x); s=${s%x}
  printf '%s' "${s//__CONFIG_ENV_FILES__/"$3"}" > "$2"
}
same() {  # same <what> <expected file> <actual file>
  if cmp -s -- "$2" "$3"; then ok; else out=$(diff -- "$2" "$3" 2>&1 | head -n 20); bad "$1"; fi
}
present() { if [[ -f $2 ]]; then ok; else out=""; bad "$1"; fi; }
absent() { if [[ -e $2 || -L $2 ]]; then out=$(ls -la -- "$2" 2>&1); bad "$1"; else ok; fi; }
mode_is() {  # mode_is <what> <file> <octal mode>
  local m; m=$(stat -c %a -- "$2" 2>/dev/null) || m="none"
  eq "$1" "$m" "$3"
}
gdir() {  # gdir <repo>: G, the common git directory's hooks/
  local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || return 1
  printf '%s/hooks\n' "$c"
}
edir() {  # edir <repo>: E, the pre-commit hook git runs
  local h; h=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks) || return 1
  printf '%s/pre-commit\n' "$h"
}
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
fstat() {  # fstat <path>: type, inode, mode, mtime and link target (never followed), and a regular file's sha256
  local f=$1
  [[ -e $f || -L $f ]] || { printf 'absent %s\n' "$f"; return 0; }
  find "$f" -maxdepth 0 -printf '%y %i %m %T@ %l\n'
  if [[ ! -L $f && -f $f ]]; then sha256sum < "$f"; fi
}
wt_snap() {  # wt_snap <dir>: every directory, and every file with its type, mode, mtime and sha256, but .git
  local d=$1
  [[ -d $d ]] || { printf 'absent %s\n' "$d"; return 0; }
  ( cd "$d" || exit 1
    find . -name .git -prune -o -type d -printf 'dir %P\n' | LC_ALL=C sort
    find . -name .git -prune -o \( -type f -o -type l \) -printf '%P %y %m %T@ %l\n' | LC_ALL=C sort
    find . -name .git -prune -o -type f -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
}
wt_other() {  # wt_other <dir> <path>...: wt_snap <dir> without the lines for each <path> and its parent directories
  local d=$1 s; shift
  s=$(wt_snap "$d")
  awk -v ex="$*" '
    BEGIN { n = split(ex, a, " "); for (i = 1; i <= n; i++) skip[a[i]] = 1 }
    { if ($1 == "dir") p = $2; else if (NF >= 4) p = $1; else { p = $2; sub(/^\.\//, "", p) }
      if (p in skip) next
      for (k in skip) if (p != "" && index(k, p "/") == 1) next
      print }' <<<"$s"
}
git_snap() {  # git_snap <repo>: .git's entries with their modes and files' content (the index and locks aside), the
  local r=$1 gd  # index, the local config and HEAD
  gd=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "no repo $r"; return 0; }
  ( cd "$gd" || exit 1
    find . ! -name index ! -name '*.lock' -printf '%P %y %m %l\n' | LC_ALL=C sort
    find . -type f ! -name index ! -name '*.lock' -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
  git -C "$r" ls-files -s
  git -C "$r" config --local --list
  git -C "$r" rev-parse HEAD 2>/dev/null
}
snap() { local p; for p in "$@"; do wt_snap "$p"; git_snap "$p"; done; }
cfg_of() { git -C "$1" config --local --list; sha256sum < "$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)/config"; }
staged() { git -C "$1" diff --cached --name-only | LC_ALL=C sort; }
exclude_of() { git -C "$1" rev-parse --path-format=absolute --git-path info/exclude; }
section() {  # section <header ERE>: the "    <item>" lines under each report header that matches (the ERE reaches awk
  # through the environment, because -v would process its backslashes)
  T4_H="$1" awk 'BEGIN { h = ENVIRON["T4_H"] } on && /^    / { print; next } { on = 0 } $0 ~ h { on = 1 }' "$EN_FILE"
}
refused() {  # refused <what> <before> <path>...: exit 1, something said, and every path as it was
  local what=$1 before=$2 after; shift 2
  code "$what: exit 1" 1
  has "$what: says why" '[^[:space:]]'
  after=$(snap "$@")
  eq "$what: writes nothing" "$after" "$before"
}
no_step() {  # no_step <what> <kit name>: the report holds no step and not R6's line
  local n line
  n=$(steps_count "$EN_FILE"); eq "$1: no step is printed" "$n" 0
  line=$(r6 "$2")
  if grep -qxF -- "$line" "$EN_FILE"; then out=$EN_OUT; bad "$1: R6's line isn't printed"; else ok; fi
}
step_ok() {  # step_ok <what> <kit name> <E> <steps wanted> [missing]: the step for E
  local what=$1 line e=$3 n hdr around
  line=$(r6 "$2")
  n=$(steps_count "$EN_FILE"); eq "$what: $4 step(s)" "$n" "$4"
  out=$(steps_lint --generated "$EN_FILE" 2>&1); rc=$?
  code "$what: the report passes steps_lint --generated" 0
  if grep -qxF -- "$line" "$EN_FILE"; then ok; else out=$EN_OUT; bad "$what: the report holds R6's line as a whole line"; fi
  around=$(awk -v l="$line" '{ a[NR] = $0 } $0 == l && !i { i = NR } END { if (i) print a[i - 1] "|" a[i + 1] }' "$EN_FILE")
  eq "$what: R6's line is alone in a text fence" "$around" '```text|```'
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$EN_FILE")
  out=$hdr
  if grep -qF -- "pre-commit check from $e" <<<"$hdr"; then ok; else bad "$what: a step's header names E ($e)"; fi
  if [[ ${5:-} == missing ]]; then
    out=$EN_OUT
    has "$what: the step says to create E" '[Cc]reate'
    has "$what: the step gives E's first line" '#!/bin/sh'
    has "$what: the step gives E's mode" '755'
  fi
}
seed_web_files() {  # seed_web_files <repo>: every web kit ENABLE_FILES destination there already, committed
  if_put "$1/AGENTS.md" '# AGENTS.md (synthetic, the team own)' || exit 2
  if_put "$1/CLAUDE.md" '# team notes (synthetic)' '@AGENTS.md' || exit 2
  if_put "$1/REVIEW.md" '# review notes (synthetic)' || exit 2
  if_put "$1/.kit/mock.conf" '# mock config (synthetic)' || exit 2
  git -C "$1" add AGENTS.md CLAUDE.md REVIEW.md .kit/mock.conf && git -C "$1" commit -qm 'the team files' || exit 2
}
team_hook() {  # team_hook <file> [<line>]: a synthetic team hook, mode 700, with <line> before its exit
  if [[ -n ${2:-} ]]; then if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' "$2" 'exit 0'
  else if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' 'exit 0'; fi || exit 2
  chmod 700 "$1" || exit 2
}
commit_case() {  # commit_case <what> <repo>: a linked worktree; a staged synthetic env file is refused, a note isn't
  local what=$1 r=$2 l="$2-linked" before
  git -C "$r" worktree add -q -b "t4-linked-$(basename "$r")" "$l" || exit 2
  printf 'SYNTHETIC_SETTING=t4\n' > "$l/t4-keys.env"
  git -C "$l" add t4-keys.env || exit 2
  before=$(git -C "$l" rev-parse HEAD)
  run git -C "$l" commit -qm 'an env file'
  nz "$what: in a linked worktree, a commit with a staged env file is refused"
  has "$what: the core's check refused it" 'refusing to commit a real \.env file'
  eq "$what: nothing was committed" "$(git -C "$l" rev-parse HEAD)" "$before"
  git -C "$l" rm -q --cached t4-keys.env || exit 2
  rm -f "$l/t4-keys.env"
  printf 'synthetic notes\n' > "$l/t4-notes.md"
  git -C "$l" add t4-notes.md || exit 2
  run git -C "$l" commit -qm 'notes'
  code "$what: in a linked worktree, an ordinary commit goes through" 0
}

# ---- R2: ENABLE_CORE_FILES=off -----------------------------------------------------------------------------------------
KON=$(mkkit on web "$MARK"); web_marker_tpl "$KON"
KOFF=$(mkkit off web "$MARK" 'ENABLE_CORE_FILES=off'); web_marker_tpl "$KOFF"
R="$WORK/repos/off"
new_git "$R" >/dev/null
enable "$KOFF" "$R"
code "off: exit 0" 0
absent "off: no root AGENTS.md" "$R/AGENTS.md"
absent "off: no root CLAUDE.md" "$R/CLAUDE.md"
present "off: the kit's REVIEW.md is written" "$R/REVIEW.md"
present "off: the kit's marker is written" "$R/.kit/mock.conf"
present "off: the hook is still written (hookspath)" "$R/.githooks/pre-commit"
eq "off: exactly what it created is staged" "$(staged "$R")" \
  "$(printf '%s\n' .githooks/pre-commit .kit/mock.conf REVIEW.md | LC_ALL=C sort)"
out=$EN_OUT
hasnt "off: the report names neither AGENTS.md nor CLAUDE.md" '^    (AGENTS|CLAUDE)\.md$'

for k in on off; do
  R="$WORK/repos/claude-$k"
  new_git "$R" >/dev/null
  if_put "$R/CLAUDE.md" '# Notes for agents (synthetic)' || exit 2
  git -C "$R" add CLAUDE.md && git -C "$R" commit -qm 'own CLAUDE.md' || exit 2
  if [[ $k == on ]]; then enable "$KON" "$R"; else enable "$KOFF" "$R"; fi
  code "$k, CLAUDE.md without @AGENTS.md: exit 0" 0
  out=$EN_OUT
  if [[ $k == on ]]; then has "on: the report notes the missing @AGENTS.md" '@AGENTS\.md'
  else hasnt "off: no @AGENTS.md note" '@AGENTS\.md'; absent "off: still no AGENTS.md" "$R/AGENTS.md"; fi
done

KOWN=$(mkkit off-own web "$MARK" 'ENABLE_CORE_FILES=off' 'ENABLE_FILES=@KIT@/kit/templates/agents.md AGENTS.md' \
  'ENABLE_FILES=@CORE@/templates/repo/CLAUDE.md CLAUDE.md')
web_marker_tpl "$KOWN"
if_put "$KOWN/kit/templates/agents.md" '# The kit own AGENTS for __PROJECT__ ({{KIT_NAME}})' 'Specs: __SPECS__' || exit 2
R="$WORK/repos/off-own"
new_git "$R" >/dev/null
enable "$KOWN" "$R"
code "off, the kit's own AGENTS.md: exit 0" 0
expect "$KOWN" "$KOWN/kit/templates/agents.md" "$WORK/exp/off-own-agents" off-own docs/specs
same "off: a kit item for AGENTS.md with its own template is written" "$WORK/exp/off-own-agents" "$R/AGENTS.md"
absent "off: a kit item naming the core's own CLAUDE.md template is skipped" "$R/CLAUDE.md"
out=$(staged "$R")
has "off: the kit's AGENTS.md is staged" '^AGENTS\.md$'

KNM=$(mkkit off-no-marker web 'ENABLE_CORE_FILES=off')
R="$WORK/repos/off-no-marker"
new_git "$R" >/dev/null
before=$(snap "$R")
enable "$KNM" "$R"
refused "off, no marker item and no marker" "$before" "$R"
KAM=$(mkkit off-agents-marker web 'ENABLE_CORE_FILES=off' 'ENABLE_MARKER=AGENTS.md')
R="$WORK/repos/off-agents-marker"
new_git "$R" >/dev/null
before=$(snap "$R")
enable "$KAM" "$R"
refused "off, only the core's (skipped) item writes the marker" "$before" "$R"

KWOFF=$(mkkit ws-off workspace "$WSMARK" 'ENABLE_CORE_FILES=off'); ws_marker_tpl "$KWOFF"
W="$WORK/ws-off"
new_git "$W/src/alpha" trunk >/dev/null
new_git "$W/src/beta" trunk >/dev/null
enable "$KWOFF" "$W"
code "workspace, off: exit 0" 0
absent "workspace, off: no root AGENTS.md" "$W/AGENTS.md"
absent "workspace, off: no root CLAUDE.md" "$W/CLAUDE.md"
present "workspace, off: the kit's marker at the root" "$W/.wskit/kit.conf"
present "workspace, off: the hook in alpha" "$W/src/alpha/.githooks/pre-commit"

# ---- a bad value at enable time ---------------------------------------------------------------------------------------
for v in 'ENABLE_CORE_FILES=yes' 'ENABLE_PRECOMMIT=core'; do
  KB=$(mkkit "bad-web-${v%%=*}" web "$MARK" "$v"); web_marker_tpl "$KB"
  R="$WORK/repos/bad-${v%%=*}"
  new_git "$R" >/dev/null
  before=$(snap "$R")
  enable "$KB" "$R"
  refused "web, $v" "$before" "$R"
  KB=$(mkkit "bad-ws-${v%%=*}" workspace "$WSMARK" "$v"); ws_marker_tpl "$KB"
  W="$WORK/ws-bad-${v%%=*}"
  new_git "$W/src/alpha" trunk >/dev/null
  before=$(wt_snap "$W"; git_snap "$W/src/alpha")
  enable "$KB" "$W"
  code "workspace, $v: exit 1" 1
  eq "workspace, $v: writes nothing" "$(wt_snap "$W"; git_snap "$W/src/alpha")" "$before"
done

# ---- R6, gitdir: no hook and no hooks path -----------------------------------------------------------------------------
KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir'); web_marker_tpl "$KG"
expect_hook "$KG" "$WORK/exp/hook" ""
R="$WORK/repos/g-none"
new_git "$R" >/dev/null
seed_web_files "$R"
T="$WORK/repos/g-none-twin"
new_git "$T" >/dev/null
enable "$KON" "$T"
st0=$(git -C "$R" status --porcelain); cfg0=$(cfg_of "$R"); wt0=$(wt_snap "$R")
enable "$KG" "$R"
code "gitdir, no hook: exit 0" 0
G=$(gdir "$R")
present "gitdir, no hook: G/pre-commit is written" "$G/pre-commit"
mode_is "gitdir, no hook: G/pre-commit is mode 755" "$G/pre-commit" 755
same "gitdir, no hook: G/pre-commit is what the default run puts in .githooks/pre-commit" "$T/.githooks/pre-commit" "$G/pre-commit"
same "gitdir, no hook: G/pre-commit is the rendered hook" "$WORK/exp/hook" "$G/pre-commit"
eq "gitdir, no hook: git status is unchanged" "$(git -C "$R" status --porcelain)" "$st0"
eq "gitdir, no hook: the git config is unchanged" "$(cfg_of "$R")" "$cfg0"
eq "gitdir, no hook: nothing in the worktree changes" "$(wt_snap "$R")" "$wt0"
absent "gitdir, no hook: no .githooks/" "$R/.githooks"
out=$(section '^  created')
has "gitdir, no hook: \"created\" names the hook" 'pre-commit'
has "gitdir, no hook: \"created\" says it's in the git directory" 'git directory'
no_step "gitdir, no hook" "$WK"
before=$(snap "$R")
enable "$KG" "$R"
code "gitdir, no hook, second run: exit 0" 0
eq "gitdir, no hook, second run: nothing changes" "$(snap "$R")" "$before"
no_step "gitdir, no hook, second run" "$WK"
commit_case "gitdir, G/pre-commit" "$R"

# ---- R6, gitdir: an existing G/pre-commit -------------------------------------------------------------------------------
R="$WORK/repos/g-existing"
new_git "$R" >/dev/null
seed_web_files "$R"
G=$(gdir "$R")
team_hook "$G/pre-commit"
touch -d @1700000000 "$G/pre-commit" || exit 2
h0=$(fstat "$G/pre-commit"); st0=$(git -C "$R" status --porcelain); cfg0=$(cfg_of "$R"); wt0=$(wt_snap "$R")
enable "$KG" "$R"
code "gitdir, existing hook: exit 0" 0
eq "gitdir, existing hook: its bytes, mode, inode and mtime are unchanged" "$(fstat "$G/pre-commit")" "$h0"
same "gitdir, existing hook: G/$WK-pre-commit is the rendered hook" "$WORK/exp/hook" "$G/$WK-pre-commit"
mode_is "gitdir, existing hook: G/$WK-pre-commit is mode 755" "$G/$WK-pre-commit" 755
step_ok "gitdir, existing hook" "$WK" "$(edir "$R")" 1
eq "gitdir, existing hook: git status is unchanged" "$(git -C "$R" status --porcelain)" "$st0"
eq "gitdir, existing hook: the git config is unchanged" "$(cfg_of "$R")" "$cfg0"
eq "gitdir, existing hook: nothing in the worktree changes" "$(wt_snap "$R")" "$wt0"
before=$(snap "$R")
enable "$KG" "$R"
code "gitdir, existing hook, second run before the line: exit 0" 0
eq "gitdir, existing hook, second run before the line: nothing changes" "$(snap "$R")" "$before"
team_hook "$G/pre-commit" "$(r6 "$WK")"
before=$(snap "$R")
enable "$KG" "$R"
code "gitdir, existing hook with R6's line, second run: exit 0" 0
eq "gitdir, existing hook with R6's line, second run: nothing changes" "$(snap "$R")" "$before"
no_step "gitdir, existing hook with R6's line, second run" "$WK"
commit_case "gitdir, an existing hook running R6's line" "$R"

# ---- R6, gitdir: the hooks path set to .husky, with and without its pre-commit -----------------------------------------
for hk in with without; do
  R="$WORK/repos/g-husky-$hk"
  new_git "$R" >/dev/null
  seed_web_files "$R"
  if [[ $hk == with ]]; then
    team_hook "$R/.husky/pre-commit"
    git -C "$R" add .husky/pre-commit && git -C "$R" commit -qm 'a husky hook' || exit 2
  fi
  git -C "$R" config core.hooksPath .husky || exit 2
  G=$(gdir "$R"); E=$(edir "$R")
  st0=$(git -C "$R" status --porcelain); cfg0=$(cfg_of "$R"); wt0=$(wt_snap "$R")
  enable "$KG" "$R"
  code "gitdir, .husky $hk its hook: exit 0" 0
  eq "gitdir, .husky $hk its hook: nothing under the worktree changes or appears" "$(wt_snap "$R")" "$wt0"
  eq "gitdir, .husky $hk its hook: git status is unchanged" "$(git -C "$R" status --porcelain)" "$st0"
  eq "gitdir, .husky $hk its hook: the git config is unchanged" "$(cfg_of "$R")" "$cfg0"
  same "gitdir, .husky $hk its hook: the core's hook is in G" "$WORK/exp/hook" "$G/$WK-pre-commit"
  absent "gitdir, .husky $hk its hook: not in .husky/" "$R/.husky/$WK-pre-commit"
  absent "gitdir, .husky $hk its hook: no G/pre-commit (the hooks path is set)" "$G/pre-commit"
  out=$E
  has "gitdir, .husky $hk its hook: E is .husky/pre-commit" '/\.husky/pre-commit$'
  if [[ $hk == with ]]; then step_ok "gitdir, .husky with its hook" "$WK" "$E" 1
    team_hook "$E" "$(r6 "$WK")"
  else step_ok "gitdir, .husky without its hook" "$WK" "$E" 1 missing
    absent "gitdir, .husky without its hook: E isn't created" "$E"
    if_put "$E" '#!/bin/sh' "$(r6 "$WK")" || exit 2
    chmod 755 "$E" || exit 2
  fi
  before=$(snap "$R")
  enable "$KG" "$R"
  code "gitdir, .husky $hk its hook, with R6's line, second run: exit 0" 0
  eq "gitdir, .husky $hk its hook, with R6's line, second run: nothing changes" "$(snap "$R")" "$before"
  no_step "gitdir, .husky $hk its hook, with R6's line, second run" "$WK"
done

# ---- a different G/<KIT_NAME>-pre-commit already there: refused before any write ------------------------------------
R="$WORK/repos/g-differs"
new_git "$R" >/dev/null
G=$(gdir "$R")
team_hook "$G/pre-commit"
if_put "$G/$WK-pre-commit" '#!/bin/sh' '# an older, different copy (synthetic)' 'exit 0' || exit 2
chmod 755 "$G/$WK-pre-commit" || exit 2
before=$(snap "$R")
enable "$KG" "$R"
refused "gitdir, a different G/$WK-pre-commit" "$before" "$R"
absent "gitdir, a different G/$WK-pre-commit: the root's files aren't written" "$R/AGENTS.md"
out=$(staged "$R"); eq "gitdir, a different G/$WK-pre-commit: nothing staged" "$out" ""

# ---- gitdir in a workspace ---------------------------------------------------------------------------------------------
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir'); ws_marker_tpl "$KWG"
expect_hook "$KWG" "$WORK/exp/ws-hook" ""
W="$WORK/ws-gitdir"
new_git "$W/src/alpha" trunk >/dev/null
new_git "$W/src/beta" trunk >/dev/null
team_hook "$(gdir "$W/src/beta")/pre-commit"
b0=$(fstat "$(gdir "$W/src/beta")/pre-commit")
declare -A wtr=() cfr=()
for r in alpha beta; do wtr[$r]=$(wt_snap "$W/src/$r"); cfr[$r]=$(cfg_of "$W/src/$r"); done
enable "$KWG" "$W"
code "workspace, gitdir: exit 0" 0
present "workspace, gitdir: the marker at the root" "$W/.wskit/kit.conf"
for r in alpha beta; do
  eq "workspace, gitdir: nothing in $r's worktree changes" "$(wt_snap "$W/src/$r")" "${wtr[$r]}"
  eq "workspace, gitdir: $r's git config is unchanged" "$(cfg_of "$W/src/$r")" "${cfr[$r]}"
done
same "workspace, gitdir: alpha's G/pre-commit is the rendered hook" "$WORK/exp/ws-hook" "$(gdir "$W/src/alpha")/pre-commit"
mode_is "workspace, gitdir: alpha's G/pre-commit is mode 755" "$(gdir "$W/src/alpha")/pre-commit" 755
eq "workspace, gitdir: beta's hook is unchanged" "$(fstat "$(gdir "$W/src/beta")/pre-commit")" "$b0"
same "workspace, gitdir: beta's G/$WSK-pre-commit is the rendered hook" "$WORK/exp/ws-hook" "$(gdir "$W/src/beta")/$WSK-pre-commit"
step_ok "workspace, gitdir, beta" "$WSK" "$(edir "$W/src/beta")" 1
out=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$EN_FILE")
if grep -qF -- "$(edir "$W/src/alpha")" <<<"$out"; then bad "workspace, gitdir: no step for alpha"; else ok; fi
team_hook "$(gdir "$W/src/beta")/pre-commit" "$(r6 "$WSK")"
before=$(snap "$W/src/alpha" "$W/src/beta"; wt_snap "$W")
enable "$KWG" "$W"
code "workspace, gitdir, second run: exit 0" 0
eq "workspace, gitdir, second run: nothing changes" "$(snap "$W/src/alpha" "$W/src/beta"; wt_snap "$W")" "$before"
no_step "workspace, gitdir, second run" "$WSK"

W="$WORK/ws-gitdir-differs"
new_git "$W/src/alpha" trunk >/dev/null
new_git "$W/src/beta" trunk >/dev/null
team_hook "$(gdir "$W/src/beta")/pre-commit"
if_put "$(gdir "$W/src/beta")/$WSK-pre-commit" '#!/bin/sh' '# different (synthetic)' || exit 2
before=$(snap "$W/src/alpha" "$W/src/beta"; wt_snap "$W")
enable "$KWG" "$W"
code "workspace, gitdir, a different G/$WSK-pre-commit in beta: exit 1" 1
eq "workspace, gitdir, a different G/$WSK-pre-commit in beta: nothing written in the workspace" \
  "$(snap "$W/src/alpha" "$W/src/beta"; wt_snap "$W")" "$before"

# ---- R9: an ignored path is written, not staged -----------------------------------------------------------------------
KX=$(mkkit ignored web "$MARK" 'ENABLE_FILES=@KIT@/kit/templates/local.md .t4-local/notes.md' 'ENABLE_EXCLUDES=/.t4-local/')
web_marker_tpl "$KX"
if_put "$KX/kit/templates/local.md" '# local notes for __PROJECT__ (synthetic)' || exit 2
R="$WORK/repos/ignored"
new_git "$R" >/dev/null
enable "$KX" "$R"
code "ignored item: exit 0" 0
expect "$KX" "$KX/kit/templates/local.md" "$WORK/exp/local" ignored docs/specs
same "ignored item: it is written" "$WORK/exp/local" "$R/.t4-local/notes.md"
eq "ignored item: the rest is staged, and it isn't" "$(staged "$R")" \
  "$(printf '%s\n' .githooks/pre-commit .kit/mock.conf AGENTS.md CLAUDE.md REVIEW.md | LC_ALL=C sort)"
out=$(section '^  created \(not staged: ignored\):?$')
has "ignored item: listed as \"created (not staged: ignored)\"" '^    \.t4-local/notes\.md$'
out=$(section '^  created( \(staged\))?:$')
hasnt "ignored item: not listed as staged" '\.t4-local/notes\.md'

R="$WORK/repos/ignored-hooks"
new_git "$R" >/dev/null
if_put "$R/.gitignore" '.githooks/' || exit 2
git -C "$R" add .gitignore && git -C "$R" commit -qm 'ignore the hooks' || exit 2
enable "$KON" "$R"
code "ignored .githooks/: exit 0" 0
present "ignored .githooks/: the hook is written" "$R/.githooks/pre-commit"
eq "ignored .githooks/: the rest is staged, the hook isn't" "$(staged "$R")" \
  "$(printf '%s\n' .kit/mock.conf AGENTS.md CLAUDE.md REVIEW.md | LC_ALL=C sort)"
out=$(section '^  created \(not staged: ignored\):?$')
has "ignored .githooks/: the hook is listed as not staged" '^    \.githooks/pre-commit$'
out=$(git -C "$R" config --get core.hooksPath)
eq "ignored .githooks/: the hooks path is set as in 0.5.0" "$out" .githooks

# ---- the defaults equal 0.5.0's, both mocks -----------------------------------------------------------------------------
state_of() {  # state_of <root> <repo>...: what is written, staged and configured (no mtimes)
  local d=$1 r g; shift
  ( cd "$d" || exit 1
    find . -name .git -prune -o \( -type f -o -type l \) -printf '%P %y %m %l\n' | LC_ALL=C sort
    find . -name .git -prune -o -type f -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
  for r in "$@"; do
    printf 'repo %s\n' "${r#"$d"}"
    git -C "$r" ls-files -s
    git -C "$r" config --local --list
    git -C "$r" rev-parse HEAD
    cat -- "$(exclude_of "$r")"
    g=$(gdir "$r")
    ( cd "$g" || exit 1; find . -printf '%P %y %m\n' | LC_ALL=C sort; find . -type f -exec sha256sum -- {} + | LC_ALL=C sort -k 2 )
  done
}
def_case() {  # def_case <what> <old kit> <new kit> <prepared root> <repo subpath>...: run both, compare
  local what=$1 ko=$2 kn=$3 a=$4 b rc_old out_old sa sb rs=() p; shift 4
  b="$WORK/def-new/${a#"$WORK/def-old/"}"
  mkdir -p "$(dirname "$b")" || exit 2
  cp -a -- "$a" "$b" || exit 2
  a=$(cd "$a" && pwd -P) || exit 2
  b=$(cd "$b" && pwd -P) || exit 2
  enable "$ko" "$a"; rc_old=$rc; out_old=${EN_OUT//"$a"/<root>}
  rs=(); for p in "$@"; do rs+=("$a$p"); done
  sa=$(state_of "$a" "${rs[@]}")
  enable "$kn" "$b"
  eq "defaults, $what: the exit is 0.5.0's" "$rc" "$rc_old"
  rs=(); for p in "$@"; do rs+=("$b$p"); done
  sb=$(state_of "$b" "${rs[@]}")
  sa=${sa//"$a"/<root>}; sb=${sb//"$b"/<root>}
  eq "defaults, $what: what is written, staged and configured is 0.5.0's" "$sb" "$sa"
  eq "defaults, $what: the report is 0.5.0's, apart from 0.6.1's shadowed-hook note (core-0-6-1 D-2 A)" "$(grep -vF 'stops running once core.hooksPath is set' <<<"${EN_OUT//"$b"/<root>}")" "$out_old"
}
KOLD=$(mkkit_old old-web web "$MARK"); web_marker_tpl "$KOLD"
A="$WORK/def-old/plain/proj"; new_git "$A" >/dev/null
def_case "web, a fresh repo" "$KOLD" "$KON" "$A" ""
A="$WORK/def-old/trunk/proj"; new_git "$A" trunk >/dev/null
def_case "web, no main (BASE_BRANCH)" "$KOLD" "$KON" "$A" ""
A="$WORK/def-old/kept/proj"; new_git "$A" >/dev/null
if_put "$A/CLAUDE.md" '# Notes for agents (synthetic)' || exit 2
team_hook "$A/.githooks/pre-commit"
git -C "$A" add CLAUDE.md && git -C "$A" commit -qm 'own CLAUDE.md' || exit 2
git -C "$A" config core.hooksPath .husky || exit 2
def_case "web, CLAUDE.md without the import, a foreign hooks path, an existing hook" "$KOLD" "$KON" "$A" ""
KWOLD=$(mkkit_old old-ws workspace "$WSMARK"); ws_marker_tpl "$KWOLD"
KWON=$(mkkit ws-on workspace "$WSMARK"); ws_marker_tpl "$KWON"
A="$WORK/def-old/ws/proj"
new_git "$A/src/alpha" trunk >/dev/null
new_git "$A/src/beta" >/dev/null
team_hook "$(gdir "$A/src/beta")/pre-commit"
mkdir -p "$A/src/notes" && printf 'plain notes\n' > "$A/src/notes/readme.txt" || exit 2
def_case "workspace" "$KWOLD" "$KWON" "$A" /src/alpha /src/beta

# ---- [PROPERTY] R7: an existing hook is never touched; gitdir changes nothing outside its allowance ------------------
KPG=$(mkkit prop-gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir'); web_marker_tpl "$KPG"
RANDOM=$SEED
pick() { (( RANDOM % 2 )); }
pfail=0
mkdir -p "$WORK/prop" "$WORK/prop-out" || exit 2
for ((i = 0; i < ITER; i++)); do
  r="$WORK/prop/r$i"
  if pick; then new_git "$r" >/dev/null; else new_git "$r" trunk >/dev/null; fi
  if pick; then mode=gitdir; k=$KPG; else mode=hookspath; k=$KON; fi
  bad0=$fail
  G=$(gdir "$r")
  hooks=()
  case $((RANDOM % 3)) in
    1) team_hook "$G/pre-commit"; hooks+=("$G/pre-commit"); gstate="file" ;;
    2) team_hook "$WORK/prop-out/t$i"; ln -s "$WORK/prop-out/t$i" "$G/pre-commit" || exit 2
       hooks+=("$G/pre-commit" "$WORK/prop-out/t$i"); gstate="link" ;;
    *) gstate="absent" ;;
  esac
  case $((RANDOM % 3)) in
    1) hpv=.husky; hpd="$r/.husky" ;;
    2) if pick; then hpd="$r/.team-hooks"; else hpd="$WORK/prop-out/h$i"; fi; hpv=$hpd ;;
    *) hpv=""; hpd="" ;;
  esac
  e_absent=""
  if [[ -n $hpv ]]; then
    if pick; then
      team_hook "$hpd/pre-commit"; hooks+=("$hpd/pre-commit")
      if [[ $hpd == "$r"/* ]] && pick; then git -C "$r" add -- "${hpd#"$r"/}/pre-commit" && git -C "$r" commit -qm 'a team hook' 2>/dev/null || exit 2; fi
    else e_absent="$hpd/pre-commit"; fi
    git -C "$r" config core.hooksPath "$hpv" || exit 2
  fi
  if pick; then team_hook "$r/.githooks/pre-commit"; hooks+=("$r/.githooks/pre-commit"); fi
  for f in AGENTS.md CLAUDE.md; do if pick; then if_put "$r/$f" "# own $f $RANDOM (synthetic)" || exit 2; fi; done
  for h in "${hooks[@]}"; do touch -h -d "@$((1700000000 + i))" "$h" || exit 2; done
  desc="property $i ($mode, G/pre-commit $gstate, hooks path ${hpv:-unset}${e_absent:+ without its hook})"
  declare -A h0=()
  for h in "${hooks[@]}"; do h0[$h]=$(fstat "$h"); done
  cfg0=$(cfg_of "$r"); wt0=$(wt_other "$r" "${WEB_DESTS[@]}"); po0=$(wt_snap "$WORK/prop-out")
  enable "$k" "$r"
  code "$desc: exit 0" 0
  for h in "${hooks[@]}"; do eq "$desc: $h keeps its bytes, mode, inode and mtime" "$(fstat "$h")" "${h0[$h]}"; done
  [[ -z $e_absent ]] || absent "$desc: the hooks path's missing hook isn't created" "$e_absent"
  eq "$desc: nothing outside the repo changes" "$(wt_snap "$WORK/prop-out")" "$po0"
  if [[ $mode == gitdir ]]; then
    eq "$desc: nothing in the worktree but the root's ENABLE_FILES changes" "$(wt_other "$r" "${WEB_DESTS[@]}")" "$wt0"
    eq "$desc: the git config is unchanged" "$(cfg_of "$r")" "$cfg0"
    before=$(snap "$r")
    enable "$k" "$r"
    code "$desc: the second run exits 0" 0
    eq "$desc: the second run changes nothing" "$(snap "$r")" "$before"
  fi
  unset h0
  (( fail == bad0 )) || pfail=1
done
(( pfail == 0 )) || echo "# property seed $SEED, $ITER iterations (T4_SEED, T4_ITER)"

finish
