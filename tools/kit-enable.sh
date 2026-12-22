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
#   in each repo, with ENABLE_PRECOMMIT=hookspath (the default): .githooks/pre-commit and core.hooksPath (left alone,
#     with a note, when it names something else);
#   in each repo, with ENABLE_PRECOMMIT=gitdir: the hook in the git directory's hooks/ and nothing in the worktree or
#     the git config. With no hook there and no hooks path it's hooks/pre-commit; otherwise it's hooks/<KIT_NAME>-pre-commit
#     beside the existing one, which is never touched, and a step says what line to add to the hook that runs;
#   in each repo, each ENABLE_EXCLUDES line in info/exclude under a "# <KIT_NAME>" line, unless it or .gitignore has it.
# ENABLE_CORE_FILES=off skips the core's AGENTS.md and CLAUDE.md items and the @AGENTS.md note. A bad value of either
# key refuses before anything is written. What it created is not staged when .gitignore or info/exclude ignores it.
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
core_files=$(ka_get ENABLE_CORE_FILES) || exit 1
precommit=$(ka_get ENABLE_PRECOMMIT) || exit 1
case $core_files in on|off) ;; *) ki_die "ENABLE_CORE_FILES is '$core_files': it must be on or off" ;; esac
case $precommit in hookspath|gitdir) ;; *) ki_die "ENABLE_PRECOMMIT is '$precommit': it must be hookspath or gitdir" ;; esac

# ---- where ---------------------------------------------------------------------------------------------------------
[[ -d $dir ]] || ki_die "$dir is not a directory"
if kc_multi; then
  multi=1
  root=$(cd "$dir" && pwd -P) || ki_die "can't enter $dir"
  # A non-zero kc_repos status is a failed list (D-1): only its output counts here, and an empty one stops below.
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
  if [[ $core_files == off && ( $t == "$CORE_HOME/templates/repo/AGENTS.md" || $t == "$CORE_HOME/templates/repo/CLAUDE.md" ) ]]; then
    continue
  fi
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

# shellcheck disable=SC2016  # R6's line runs git when the hook runs, not here
r6line=$(printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$kitname")
# shellcheck disable=SC2016  # the guarded line (K-4) runs git when the hook runs, not here
glline=$(printf 'f="$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit"; [ ! -e "$f" ] || "$f" || exit 1' "$kitname")
declare -A gd_act=() gd_e=() gd_g=() gd_o=() gd_sc=() gpaths=()
if [[ $precommit == gitdir ]]; then
  # KIT_NAME becomes part of a file name in the git directory: a name, not a path (S7B-6).
  [[ $kitname =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ && $kitname != *..* ]] ||
    ki_die "KIT_NAME is '$kitname': with ENABLE_PRECOMMIT=gitdir it is part of a hook's file name, so letters, digits, . _ and - only, starting with a letter or digit, no .."
  while IFS= read -r r; do
    [[ -n $r ]] || continue
    c=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir) || ki_die "can't find $r's git directory"
    g="$c/hooks"
    kf="$g/$kitname-pre-commit"
    # The core writes only inside the git directory: .git/hooks may be a symlink into the worktree (S7B-6).
    rc_=$(realpath -m -- "$c") || ki_die "can't resolve $c"
    rg_=$(realpath -m -- "$g") || ki_die "can't resolve $g"
    rk_=$(realpath -m -- "$kf") || ki_die "can't resolve $kf"
    [[ $rg_ == "$rc_"/* && $rk_ == "$rc_"/* ]] ||
      ki_die "$g or $kf resolves outside $c ($rg_): ENABLE_PRECOMMIT=gitdir writes only inside the git directory"
    h=$(git -C "$r" rev-parse --path-format=absolute --git-path hooks) || ki_die "can't find $r's hooks"
    e="$h/pre-commit"
    # Read with a sentinel, so a value ending in a newline isn't trimmed (R2-4): "<scope><tab><value>".
    hpl=$(git -C "$r" config --show-scope --get core.hooksPath; printf 'S%d' $?); s=${hpl##*S}; hpl=${hpl%S*}
    (( s == 0 || s == 1 )) || ki_die "can't read $r's git config (git exited $s)"
    hpl=${hpl%$'\n'}
    # A hooks path from the global or system config gets the guarded line (K-4).
    hp=${hpl#*$'\t'}
    [[ $hp != *$'\n'* ]] || ki_die "$r's hooks path holds a newline: fix it in the git config and run this again"
    # Shared: the hooks path comes from global or system scope, or the hook is a link into that hooks directory, or a
    # local hooks path names it (same value, through a link, or by realpath): the guarded line, one step (K-4.1, R23).
    hsc=$(kc_hooks_scope "$r"); hst=$?
    [[ $hst == 0 ]] || ki_die "can't read $r's git config"
    gd_sc[$r]=$hsc
    [[ -z $hsc ]] || gpaths[$e]=1   # a hook file reached through global or system scope is shared: global everywhere (D-4 A)
    # Every linked worktree is checked, whatever the hooks path: a relative path, a per-worktree config or an includeIf
    # gives each its own E (S7B-2, R2-1). Worktrees come NUL-separated; a listed path that isn't a directory and isn't
    # prunable refuses (R2-2), as does a hooks path holding a newline, which the list of hooks below can't carry.
    others="" wl_end=""
    while IFS= read -r -d '' wk <&3 && IFS= read -r -d '' w <&3; do
      case $wk in
        end) wl_end=$w ;;
        gone) ki_die "git lists the worktree $w, which isn't a directory and isn't prunable: restore it or run git worktree prune, then run this again" ;;
        dir)
          # The worktree's own hooks path, read whole (a sentinel keeps a trailing newline), and its own scope (R11, R13 R2-4).
          oh=$(git -C "$w" rev-parse --path-format=absolute --git-path hooks </dev/null; printf 'S%d' $?); ohs=${oh##*S}; oh=${oh%S*}
          (( ohs == 0 )) || ki_die "can't find the hooks of the worktree $w"
          oh=${oh%$'\n'}
          [[ $oh != *$'\n'* ]] || ki_die "the worktree $w has a hooks path holding a newline: fix it and run this again"
          wsc=$(kc_hooks_scope "$w"); wst=$?
          [[ $wst != 3 ]] || ki_die "the worktree $w has a hooks path holding a newline: fix it and run this again"
          [[ $wst == 0 ]] || ki_die "can't read the git config of the worktree $w"
          [[ -z $wsc ]] || gpaths[$oh/pre-commit]=1
          [[ $oh/pre-commit == "$e" ]] && continue
          others+="$([[ -n $wsc ]] && echo 1 || echo 0)$oh/pre-commit"$'\n' ;;
      esac
    done 3< <(kc_worktrees "$r")
    [[ $wl_end == 0 ]] || ki_die "can't list $r's worktrees"
    gd_o[$r]=$others
    other_ok=1
    while IFS= read -r o; do
      [[ -n $o ]] || continue
      o=${o:1}
      [[ -f $o ]] && cmp -s -- "$TMP/hook" "$o" || other_ok=0
    done <<<"$others"
    if [[ -f $e ]] && cmp -s -- "$TMP/hook" "$e" && (( other_ok )); then act="keep"
    elif [[ -z $hp && ! -e $g/pre-commit && ! -L $g/pre-commit ]]; then act="write"
    elif [[ -e $kf || -L $kf ]]; then
      cmp -s -- "$TMP/hook" "$kf" || ki_die "$kf is there and isn't the core's hook: delete it and run this again"
      act="beside-kept"
    else act="beside"; fi
    gd_act[$r]=$act; gd_e[$r]=$e; gd_g[$r]=$g
  done <<<"$repos"
fi

# ---- write ---------------------------------------------------------------------------------------------------------
declare -A step_seen=()
step_gl=()
created=() kept=() notes=() to_stage=() gitdir_created=() ignored=() step_e=() step_missing=() step_x=() unstaged=()

# create_new <src> <dest>: a copy of <src>, mode 755, at <dest>, and only if nothing is there: a temp name in <dest>'s
# directory, then a hard link, which fails where the name exists. Never overwrites or chmods what's there (R7, S7B-7).
create_new() {
  local t s
  mkdir -p -- "$(dirname -- "$2")" || return 1
  t=$(mktemp "$(dirname -- "$2")/.kit-enable.XXXXXX") || return 1
  { cp -- "$1" "$t" && chmod 755 "$t" && ln -T -- "$t" "$2"; } 2>/dev/null; s=$?
  rm -f -- "$t"
  return $s
}
for d in "${dests[@]}"; do
  if [[ -z ${staged_of[$d]+x} ]]; then
    kept+=("$d")
    if [[ $core_files == on && $d == CLAUDE.md ]] && ! grep -qxF '@AGENTS.md' "$root/$d" 2>/dev/null; then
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
  if [[ $precommit == gitdir ]]; then
    g=${gd_g[$r]}; e=${gd_e[$r]}
    case ${gd_act[$r]} in
      keep) [[ ! -x $e ]] || kept+=("$rel$e (the core's hook)") ;;
      write)
        create_new "$TMP/hook" "$g/pre-commit" || ki_die "can't write $g/pre-commit (it may have appeared since the check: left alone)"
        gitdir_created+=("$rel$g/pre-commit (in the git directory)") ;;
      beside|beside-kept)
        if [[ ${gd_act[$r]} == beside ]]; then
          create_new "$TMP/hook" "$g/$kitname-pre-commit" ||
            ki_die "can't write $g/$kitname-pre-commit (it may have appeared since the check: left alone)"
          gitdir_created+=("$rel$g/$kitname-pre-commit (in the git directory)")
        else kept+=("$rel$g/$kitname-pre-commit"); fi ;;
    esac
    # Every hook E git runs here must run the core's check, and be executable: git skips one that isn't. For a hooks
    # path from the global or system config the guarded line counts, and one step covers every repo sharing a hook.
    # Each line is a scope mark (1: that hook's own hooks path is global or system, else 0) and a path, so a linked
    # worktree's worktree-config hooks path never takes the guarded line (R11).
    while IFS= read -r x; do
      [[ -n $x ]] || continue
      x=${x:1}; xg=${gpaths[$x]:-0}   # the file's class, from every scope that reaches it (D-4 A), not this checkout's mark
      # A shared hook is one file however many names reach it (a link, a hooks directory by another name): by realpath.
      xk=$x
      if [[ $xg == 1 ]]; then xk=$(realpath -m -- "$x") || ki_die "can't resolve $x"; fi
      if { [[ -f $x ]] && cmp -s -- "$TMP/hook" "$x"; } || kc_holds_line "$x" "$r6line" ||
         { [[ $xg == 1 ]] && kc_holds_line "$x" "$glline"; }; then :
      else
        [[ -z ${step_seen[$xk]+x} ]] || continue   # one step per hook file
        step_seen[$xk]=1
        step_gl+=("$xg")
        step_e+=("$x")
        if [[ -e $x || -L $x ]]; then step_missing+=(0); else step_missing+=(1); fi
      fi
      if [[ -e $x && ! -x $x ]]; then step_x+=("$x"); fi
    done <<<"$([[ -n ${gd_sc[$r]} ]] && echo 1 || echo 0)$e"$'\n'"${gd_o[$r]}"
  else
  if [[ -e $r/.githooks/pre-commit || -L $r/.githooks/pre-commit ]]; then kept+=("$rel.githooks/pre-commit")
  else
    { mkdir -p "$r/.githooks" && cp -- "$TMP/hook" "$r/.githooks/pre-commit" && chmod 755 "$r/.githooks/pre-commit"; } ||
      ki_die "can't write $rel.githooks/pre-commit"
    created+=("$rel.githooks/pre-commit")
    (( multi )) || to_stage+=(.githooks/pre-commit)
  fi
  hp=$(git -C "$r" config --get core.hooksPath) || hp=""
  if [[ -z $hp ]]; then
    # The hook in the common git directory stops running once the hooks path is set (K-7): name it, leave it as it is.
    sc=$(git -C "$r" rev-parse --path-format=absolute --git-common-dir) || ki_die "can't find $r's git directory"
    if [[ -e $sc/hooks/pre-commit || -L $sc/hooks/pre-commit ]]; then
      notes+=("$rel$sc/hooks/pre-commit stops running once core.hooksPath is set to .githooks: copy its checks into .githooks/pre-commit")
    fi
    git -C "$r" config core.hooksPath .githooks
  elif [[ $hp != .githooks ]]; then
    notes+=("${rel}core.hooksPath is '$hp': left alone; add the checks in .githooks/pre-commit there yourself")
  fi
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
  keep_stage=()
  for p in "${to_stage[@]}"; do
    # GIT_LITERAL_PATHSPECS makes check-ignore die (128); only an answer of 0 drops a path, anything else keeps it in
    # what git add gets, as 0.5.0 staged it (S7B-8).
    env -u GIT_LITERAL_PATHSPECS git -C "$root" check-ignore -q --no-index -- "./$p"; s=$?
    if (( s == 0 )); then ignored+=("$p"); else keep_stage+=("$p"); fi
  done
  to_stage=(${keep_stage[@]+"${keep_stage[@]}"})
  if [[ -n ${to_stage[*]+x} ]]; then
    if ! git -C "$root" add -- "${to_stage[@]}"; then
      notes+=("couldn't stage what it created: stage it yourself")
      # git add can fail part-way: what the index holds is staged, the rest isn't (R2-6).
      declare -A in_idx=()
      idx_end=""
      while IFS= read -r -d '' ip <&3; do
        if [[ $ip == '@@kit-exit '* ]]; then idx_end=${ip#@@kit-exit }; else in_idx[$ip]=1; fi
      done 3< <(git -C "$root" diff --cached --name-only -z -- "${to_stage[@]}" 2>/dev/null; printf '@@kit-exit %d\0' $?)
      [[ $idx_end == 0 ]] || in_idx=()
      for p in "${to_stage[@]}"; do [[ -n ${in_idx[$p]+x} ]] || unstaged+=("$p"); done
    fi
  fi
  if [[ -n ${ignored[*]+x} || -n ${unstaged[*]+x} ]]; then
    shown=()
    for d in "${created[@]}"; do
      skip=0; for p in ${ignored[@]+"${ignored[@]}"} ${unstaged[@]+"${unstaged[@]}"}; do [[ $p == "$d" ]] && skip=1; done
      (( skip )) || shown+=("$d")
    done
    created=(${shown[@]+"${shown[@]}"})
  fi
fi

# ---- report --------------------------------------------------------------------------------------------------------
if (( multi )); then echo "$kitname enabled in the workspace $root"; else echo "$kitname enabled: $root"; fi
if [[ -n ${created[*]+x} ]]; then
  if (( multi )); then echo "  created:"; else echo "  created (staged):"; fi
  printf '    %s\n' "${created[@]}"
fi
[[ -z ${ignored[*]+x} ]] || { echo "  created (not staged: ignored):"; printf '    %s\n' "${ignored[@]}"; }
[[ -z ${unstaged[*]+x} ]] || { echo "  created (not staged: git add failed):"; printf '    %s\n' "${unstaged[@]}"; }
[[ -z ${gitdir_created[*]+x} ]] || { echo "  created:"; printf '    %s\n' "${gitdir_created[@]}"; }
[[ -z ${kept[*]+x} ]] || { echo "  already there, left alone:"; printf '    %s\n' "${kept[@]}"; }
[[ -z ${notes[*]+x} ]] || { echo "  notes:"; printf '    - %s\n' "${notes[@]}"; }
if [[ -n ${step_e[*]+x} || -n ${step_x[*]+x} ]]; then
  # shellcheck source=../lib/steps.sh
  . "$CORE_HOME/lib/steps.sh"
  steps_reset
  for i in "${!step_x[@]}"; do
    steps_step "Make ${step_x[$i]} executable" "git skips a hook that isn't executable:"
    printf 'chmod 755 %q\n' "${step_x[$i]}" | steps_body bash
  done
  for i in "${!step_e[@]}"; do
    e=${step_e[$i]}
    if (( step_missing[i] )); then
      steps_step "Run the core's pre-commit check from $e" \
        "$e doesn't exist yet: create it with the first line #!/bin/sh, make it mode 755, then add this line to it:"
    else
      steps_step "Run the core's pre-commit check from $e" "Add this line to $e, before any exit in it:"
    fi
    if (( step_gl[i] )); then steps_body text <<<"$glline"; else steps_body text <<<"$r6line"; fi
  done
  steps_end
fi
echo "  nothing is committed: review with 'git status' and 'git diff --cached', and commit when ready"
exit 0
