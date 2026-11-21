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
