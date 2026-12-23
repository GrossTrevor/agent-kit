# shellcheck shell=bash
# Repo and workspace helpers shared by kit-info, hawthorne, kit-status and the run's hooks. Config is read with
# cfg_get, a sed parse: none of this sources a file from a repo. Needs lib/adapter.sh.
#
# Two shapes (WORKSPACE_MODE): "repo", one git repo whose root (or main checkout) holds ENABLE_MARKER; and
# "multi-repo-workspace", a directory holding ENABLE_MARKER with git repos below it (WORKSPACE_REPOS or the kit's
# kit_list_repos). In a workspace, run state and specs live at the workspace root.

# The main checkout of a repo, even from a linked worktree (implementers run in worktrees).
main_root() {
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo "$1"; return; }
  if [[ "${common##*/}" == .git ]]; then common=${common%/*}; echo "${common:-/}"; else echo "$1"; fi
}
is_linked_worktree() {
  local gd cd
  gd=$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null) || return 1
  cd=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  [[ "$gd" != "$cd" ]]
}
repo_root() { git -C "$1" rev-parse --show-toplevel 2>/dev/null; }
kc_multi() { local m; ka_val m WORKSPACE_MODE; [[ "$m" == multi-repo-workspace ]]; }

# kc_find_root <dir>: the kit root for a directory, or nothing. Repo mode: the repo's root when it (or its main
# checkout) holds the marker. Workspace mode: the nearest directory above, or at, <dir> that holds it.
kc_find_root() {
  local d=$1 marker r m; ka_val marker ENABLE_MARKER
  if kc_multi; then
    d=$(cd "$d" 2>/dev/null && pwd) || return 1
    while :; do
      [[ -f "$d/$marker" ]] && { echo "$d"; return 0; }
      [[ "$d" == / ]] && return 1
      d=${d%/*}; d=${d:-/}
    done
  fi
  r=$(repo_root "$d") || return 1
  m=$(main_root "$r")
  [[ -f "$r/$marker" || -f "$m/$marker" ]] || return 1
  echo "$r"
}
# kc_main <root>: where state lives: the main checkout in repo mode, the workspace root otherwise.
kc_main() { if kc_multi; then echo "$1"; else main_root "$1"; fi; }

# Which copy of a repo config or policy file to read (core-config-trust, design §1). When the kit's adapter.sh defines
# kit_config_file, it is asked once per (absolute path, role) in a process, and the answer is cached here.
# kc_trust <abs path> <config|deny|allow>: returns 0 with KC_READ set to the paths to read (one a line; may be empty),
#   and KC_TRUST_LINE to the kit's line when a config file is unapproved (exit 2); or returns 2 with KC_TRUST_WHY set,
#   naming the file and kit_config_file (R6). With kit_config_file undefined, KC_READ=<path> and nothing forks (R7).
# kc_trust_prime <root>: kc_trust for every REPO_CONFIG file config_files finds for <root>, in the caller's process, so
#   that later reads in $(...) find the answers cached. Returns 2 on the first refusal (KC_TRUST_WHY names the file),
#   and sets KC_TRUST_UNAPPROVED to the first exit-2 file's line (R4), once per process.
declare -gA KC_TRUST=()
KC_READ="" KC_TRUST_WHY="" KC_TRUST_LINE="" KC_TRUST_UNAPPROVED=""
kc_trust() {
  local f=$1 role=$2 key="$2:$1" out rc p
  KC_READ="" KC_TRUST_WHY="" KC_TRUST_LINE=""
  if ! ka_has kit_config_file; then KC_READ=$f; return 0; fi
  if [[ -z "${KC_TRUST[$key]+set}" ]]; then
    out=$(ka_call kit_config_file "$f" "$role" 2>/dev/null); rc=$?
    KC_TRUST[$key]="$rc"$'\t'"${out%%$'\n'*}"
  fi
  rc=${KC_TRUST[$key]%%$'\t'*}; p=${KC_TRUST[$key]#*$'\t'}
  case "$rc" in
    0) if [[ "$p" == /* && -f "$p" && -r "$p" ]]; then
         if [[ "$role" == deny ]]; then KC_READ=$f$'\n'$p; else KC_READ=$p; fi
         return 0
       fi
       KC_TRUST_WHY="$f: kit_config_file exited 0 for it ($role) without printing the absolute path of a readable regular file${p:+ (it printed: $p)}" ;;
    1) [[ "$role" != deny ]] || KC_READ=$f; return 0 ;;
    2) [[ "$role" != deny ]] || KC_READ=$f
       [[ "$role" != config ]] || KC_TRUST_LINE=${p:-"$f isn't approved (kit_config_file exited 2)"}
       return 0 ;;
    3) KC_READ=$f; return 0 ;;
    *) if (( rc > 128 )); then KC_TRUST_WHY="$f: kit_config_file crashed (exit $rc) when asked about it ($role)"
       elif (( rc == 99 )); then KC_TRUST_WHY="$f: kit_config_file exited 99 when asked about it ($role): the kit's adapter.sh failed to load"
       else KC_TRUST_WHY="$f: kit_config_file exited $rc for it ($role), which isn't 0, 1, 2 or 3"; fi ;;
  esac
  KC_TRUST_WHY+="; nothing is read until it's fixed (kit-info health)"
  return 2
}
kc__config_paths() {  # kc__config_paths <root>: the REPO_CONFIG files that exist, in load order, each from the root or else its main checkout
  local r=$1 m="" c list
  ka_val list REPO_CONFIG
  while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    if [[ -f "$r/$c" ]]; then echo "$r/$c"; continue; fi
    [[ -n "$m" ]] || m=$(kc_main "$r")  # only when the root doesn't have it: from a worktree, say
    [[ -f "$m/$c" ]] && echo "$m/$c"
  done <<<"$list"
  return 0
}
kc_trust_prime() {  # kc_trust_prime <root>
  local f list
  ka_has kit_config_file || return 0
  list=$(kc__config_paths "$1") || return 2
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    kc_trust "$f" config || return 2
    [[ -n "$KC_TRUST_UNAPPROVED" || -z "$KC_TRUST_LINE" ]] || KC_TRUST_UNAPPROVED=$KC_TRUST_LINE
  done <<<"$list"
  return 0
}
kc_trust_prime_here() {  # kc_trust_prime_here <dir>: kc_trust_prime on the kit root for <dir> and its main, when the kit is on there
  local r m
  r=$(kc_find_root "$1" 2>/dev/null) || return 0
  m=$(kc_main "$r")
  kc_trust_prime "$m" || return 2
  [[ "$m" == "$r" ]] || kc_trust_prime "$r"
}

# Config files, in load order (later wins), each from the root or else its main checkout: the copy kit_config_file
# says to read in place of each (nothing for an unapproved one). Returns 2, printing nothing more, on a refusal.
config_files() {
  local f list
  list=$(kc__config_paths "$1") || return 2
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    kc_trust "$f" config || return 2
    [[ -z "$KC_READ" ]] || printf '%s\n' "$KC_READ"
  done <<<"$list"
  return 0
}
cfg_get() {  # cfg_get <root> <KEY> → value without sourcing; an environment variable of that name wins
  # Reads a line as av_load_config does (lib/verify/config.sh): an optional leading `export `, "..." or '...' kept
  # whole (a # inside stays), otherwise a trailing " # comment" and trailing space dropped. The last file wins.
  # Prints nothing and returns 2 when kit_config_file's answer for a file is a refusal.
  local key=$2 f line v="" re dq sq files
  [[ -n "${!key:-}" ]] && { echo "${!key}"; return 0; }
  kc_trust_prime "$1" || return 2
  files=$(config_files "$1") || return 2
  re="^[[:space:]]*(export[[:space:]]+)?${key}=(.*)\$"
  dq='^"(.*)"[[:space:]]*(#.*)?$'; sq="^'(.*)'[[:space:]]*(#.*)?\$"
  while read -r f; do
    [[ -n "$f" ]] || continue
    while IFS= read -r line || [[ -n "$line" ]]; do
      line=${line%$'\r'}
      [[ "$line" =~ $re ]] || continue
      v=${BASH_REMATCH[2]}
      v=${v#"${v%%[![:space:]]*}"}
      if [[ "$v" =~ $dq ]]; then v=${BASH_REMATCH[1]}
      elif [[ "$v" =~ $sq ]]; then v=${BASH_REMATCH[1]}
      else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
    done < "$f"
  done <<<"$files"
  printf '%s\n' "$v"
}
kc_config_name() {  # where a user sets BASE_BRANCH and friends: kc_config_edit's file
  kc_config_edit
}
kc_config_edit() {  # the file hints name for a repo's settings: REPO_CONFIG_EDIT when it is a REPO_CONFIG entry, else the first entry
  local list v line
  ka_val list REPO_CONFIG; ka_val v REPO_CONFIG_EDIT
  if [[ -n "$v" ]]; then
    while IFS= read -r line; do [[ "$line" == "$v" ]] && { printf '%s\n' "$v"; return 0; }; done <<<"$list"
  fi
  [[ -z "$list" ]] || printf '%s\n' "${list%%$'\n'*}"
}
kc_config_edit_ok() {  # 1 when REPO_CONFIG_EDIT is set and isn't one of REPO_CONFIG's entries
  local list v line
  ka_val list REPO_CONFIG; ka_val v REPO_CONFIG_EDIT
  [[ -n "$v" ]] || return 0
  while IFS= read -r line; do [[ "$line" == "$v" ]] && return 0; done <<<"$list"
  return 1
}
kc_relpath_ok() {  # kc_relpath_ok <path>: relative, with no .. component
  local p=${1-}
  [[ "$p" != /* && "$p" != ".." && "$p" != ../* && "$p" != */.. && "$p" != */../* ]]
}
kc_workdays() {  # kc_workdays [<value>]: FORECAST_WORKDAYS as a JSON array of seven booleans, index 0 = Sunday; empty: all true
  local v tok a b i n out="" d
  local -a days=() parts
  if (( $# )); then v=$1; else ka_val v FORECAST_WORKDAYS; fi
  v=${v,,}; v=${v//[[:space:]]/}
  for i in 0 1 2 3 4 5 6; do days[i]=false; done
  if [[ -z "$v" ]]; then for i in 0 1 2 3 4 5 6; do days[i]=true; done
  else
    IFS=, read -ra parts <<<"$v,"
    for tok in "${parts[@]}"; do
      [[ -n "$tok" ]] || return 1
      a=${tok%%-*}; b=$a
      if [[ "$tok" == *-* ]]; then b=${tok#*-}; [[ "$b" != *-* ]] || return 1; fi
      a=$(kc__dayno "$a") || return 1; b=$(kc__dayno "$b") || return 1
      for ((n = 0, i = a; n < 7; n++, i = (i + 1) % 7)); do
        days[i]=true; (( i == b )) && break
      done
    done
  fi
  for d in "${days[@]}"; do out+="${out:+,}$d"; done
  printf '[%s]\n' "$out"
}
kc__dayno() {  # day name to 0 (sun) .. 6 (sat)
  case "$1" in sun) echo 0 ;; mon) echo 1 ;; tue) echo 2 ;; wed) echo 3 ;; thu) echo 4 ;; fri) echo 5 ;; sat) echo 6 ;; *) return 1 ;; esac
}
kc_specs_dir() {  # kc_specs_dir <main>: the repo's own SPECS_DIR wins over the kit's
  local s; s=$(cfg_get "$1" SPECS_DIR); s=${s:-$(ka_get SPECS_DIR)}; echo "${s%/}"
}
# kc_specs_exclude <repo> [<main>]: the .git/info/exclude lines that keep <main>'s SPECS_DIR out of git in <repo>, one a
# line, relative to <repo> and anchored, with [, \, * and ? escaped by \ (git reads an exclude line as a glob). The path
# is walked a component at a time, the way the kernel resolves it, starting at <main>'s physical path (or at / for an
# absolute SPECS_DIR): "." is skipped, ".." goes to the parent of the physical path so far, and a component that is a
# symlink inside <repo>'s physical top prints /<rel> (no slash, since git sees a link as a file and never matches a
# directory pattern to it) and the walk follows it, link after link (at most 40), each inside the top getting its own
# line. The physical end, when inside the top, prints /<rel>/. Exit 0 printing the lines; 3 printing nothing when
# SPECS_DIR ends outside <repo> with no link of it inside, or <repo> isn't a git repo (a workspace root); 1 when
# anything is unexpected (git failing, a path it can't resolve, SPECS_DIR the top itself, a name holding a newline, a
# chain over 40 links, SPECS_DIR a regular file inside the top), naming the cause on stderr. <main> is the kit root that
# holds SPECS_DIR (default: <repo>).
kc_glob_escape() {  # kc_glob_escape <text>: <text> with [, \, * and ? each behind a backslash
  local t=$1
  t=${t//\\/\\\\}; t=${t//\[/\\[}; t=${t//\*/\\*}; t=${t//\?/\\?}
  printf '%s' "$t"
}
kc_resolve_target() {  # kc_resolve_target <abs path>: the path with each .. applied after the link before it is
  # followed; a final link is left for the caller's loop (its chain count and its own line)
  local p=$1 cur=/ part q
  local -a parts
  IFS=/ read -ra parts <<<"$p"
  for part in "${parts[@]}"; do
    case "$part" in
      ""|.) continue ;;
      ..) q=$(realpath -m -- "$cur" 2>/dev/null) && [[ -n "$q" ]] || return 1
          cur=${q%/*}; cur=${cur:-/}; continue ;;
    esac
    if [[ "$cur" == / ]]; then cur=/$part; else cur=$cur/$part; fi
  done
  printf '%s' "$cur"
}
kc_specs_walk() {  # kc_specs_walk <repo> [<main>]: kc_specs_exclude's lines before escaping (the literal paths)
  local repo=$1 main=${2:-$1} s top cur next part t cand n
  local -a parts out=()
  s=$(kc_specs_dir "$main") || return 1
  [[ -n "$s" && -d "$repo" ]] || return 1
  if ! top=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null); then
    [[ ! -e "$repo/.git" ]] && return 3; return 1   # no repo here at all; a .git that git can't read is unexpected
  fi
  top=$(realpath -e -- "$top" 2>/dev/null) && [[ -n "$top" ]] || return 1
  if [[ "$s" == /* ]]; then cur=/
  else cur=$(realpath -e -- "$main" 2>/dev/null) && [[ -n "$cur" ]] || return 1; fi
  IFS=/ read -ra parts <<<"$s"
  for part in "${parts[@]}"; do
    case "$part" in
      ""|.) continue ;;
      ..) cur=${cur%/*}; cur=${cur:-/}; continue ;;
    esac
    if [[ "$cur" == / ]]; then next=/$part; else next=$cur/$part; fi
    n=0
    while [[ -L "$next" ]]; do
      if (( ++n > 40 )); then echo "specs-ignored: too many links (over 40) in the chain at $next" >&2; return 1; fi
      if [[ "$next" == *$'\n'* ]]; then echo "specs-ignored: a link whose name holds a newline: ${next//$'\n'/\\n}" >&2; return 1; fi
      [[ "$next" == "$top"/* ]] && out+=("/${next#"$top"/}")
      t=$(readlink -- "$next" 2>/dev/null; printf x) || return 1
      t=${t%x}; t=${t%$'\n'}
      if [[ "$t" == *$'\n'* ]]; then echo "specs-ignored: $next is a link whose target holds a newline: ${t//$'\n'/\\n}" >&2; return 1; fi
      [[ -n "$t" ]] || return 1
      if [[ "$t" == /* ]]; then cand=$t; else cand=${next%/*}/$t; fi
      # The kernel's order: follow the links in the target, then apply a .. to the resolved path. A .. is applied to
      # the realpath -m of the prefix before it, never folded lexically over a link not yet followed.
      cand=$(kc_resolve_target "$cand") && [[ -n "$cand" ]] || return 1
      next=$cand
    done
    next=$(realpath -m -- "$next" 2>/dev/null) && [[ -n "$next" ]] || return 1
    cur=$next
  done
  if [[ "$cur" == *$'\n'* ]]; then echo "specs-ignored: SPECS_DIR resolves to a path holding a newline: ${cur//$'\n'/\\n}" >&2; return 1; fi
  if [[ "$cur" == "$top" ]]; then return 1   # SPECS_DIR is the repo itself
  elif [[ "$cur" == "$top"/* ]]; then
    if [[ -f "$cur" ]]; then echo "specs-ignored: SPECS_DIR is a regular file, not a directory: $cur" >&2; return 1; fi
    out+=("/${cur#"$top"/}/")
  elif (( ${#out[@]} == 0 )); then return 3; fi
  printf '%s\n' "${out[@]}"
}
kc_specs_exclude() {
  local lines rc l
  lines=$(kc_specs_walk "$@"); rc=$?
  (( rc == 0 )) && [[ -n "$lines" ]] || return "$rc"
  while IFS= read -r l; do printf '%s\n' "$(kc_glob_escape "$l")"; done <<<"$lines"
}
# kc_specs_ignored <repo> [<main>]: true when git ignores every line kc_specs_exclude names for <main>'s SPECS_DIR inside
# <repo>, when SPECS_DIR is outside <repo>, or when <repo> isn't a git repo (a workspace root). Fail-closed: anything
# unexpected (git failing, an unreadable SPECS_DIR) is "not ignored". Each line is asked about literally (the walk's
# unescaped path): git check-ignore refuses GIT_LITERAL_PATHSPECS ("pathspec magic not supported"), so the path gets a
# ./ in front, which keeps a name such as :specs from being read as magic. An existing directory is asked without its
# slash, a missing one with it, a link as the link itself.
kc_specs_ignored() {
  local lines rc top l p
  lines=$(kc_specs_walk "$@" 2>/dev/null); rc=$?
  (( rc == 3 )) && return 0
  (( rc == 0 )) && [[ -n "$lines" ]] || return 1
  top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || return 1
  while IFS= read -r l; do
    [[ "$l" == /?* ]] || return 1
    p=${l#/}
    if [[ "$p" == */ && -d "$top/${p%/}" ]]; then p=${p%/}; fi
    git -C "$top" check-ignore -q -- "./$p" 2>/dev/null || return 1
  done <<<"$lines"
}

# The branch work is compared against: BASE_BRANCH, else origin/HEAD, else the first BASE_BRANCH_FALLBACKS entry that
# exists locally (an empty value is the default, main master), else main. An entry that isn't a valid branch name
# (git check-ref-format --branch, checked here in bash so nothing forks) is skipped; kit-info health WARNs on it.
# In a workspace, <repo> is one of its repos and <cfgroot> the workspace root, which holds the config.
base_branch() {  # base_branch <repo> [<cfgroot>]
  local root=$1 cfg=${2:-$1} ref b fb
  local -a fbs
  b=$(cfg_get "$cfg" BASE_BRANCH); [[ -n "$b" ]] && { echo "$b"; return; }
  ref=$(git -C "$root" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) && { echo "${ref#origin/}"; return; }
  ka_val fb BASE_BRANCH_FALLBACKS
  [[ -n "${fb//[[:space:]]/}" ]] || fb="main master"
  read -ra fbs <<<"$fb"  # read, not word splitting: an entry such as m* is never a glob
  for ref in "${fbs[@]}"; do
    [[ "$ref" == -* || "$ref" == HEAD || "$ref" == /* || "$ref" == */ || "$ref" == *. ]] && continue
    [[ "$ref" == *..* || "$ref" == *//* || "$ref" == *@\{* || "$ref" == .* || "$ref" == */.* ]] && continue
    [[ "$ref" == *.lock || "$ref" == *.lock/* || "$ref" == *[[:cntrl:]~^:?*\[\\]* ]] && continue
    # A local branch, not anything rev-parse resolves: @ is a valid branch name, and would otherwise be HEAD.
    git -C "$root" rev-parse --verify -q "refs/heads/$ref" >/dev/null && { echo "$ref"; return; }
  done
  echo main
}
base_ref() {  # base_ref <repo> [<cfgroot>]: the local base branch if present, else origin/<base>
  local root=$1 b; b=$(base_branch "$root" "${2:-$1}")
  if git -C "$root" rev-parse --verify -q "$b" >/dev/null; then echo "$b"
  elif git -C "$root" rev-parse --verify -q "origin/$b" >/dev/null; then echo "origin/$b"; fi
}

# git_holds_tree <repo> <start> <ref>: 0 when merging <ref> into <start> would leave <start>'s tree as it is.
git_holds_tree() {
  local out tree
  out=$(git_holds_git -C "$1" merge-tree --write-tree "$2" "$3" 2>/dev/null) || return 1
  tree=$(git_holds_git -C "$1" rev-parse --verify -q "$2^{tree}" 2>/dev/null) || return 1
  [[ -n "$tree" && "$out" == "$tree" ]]
}
# git_holds_git <args>: git with no inherited config or attributes. A merge driver or setting that "resolves" a
# conflict would make unmerged work look held; the scratch repo's own attributesFile is set apart, as git reads the
# user's default one even with no config. Every GIT_* variable is dropped, not a list of them: a repository variable
# such as GIT_DIR would send the scratch repo's commands, its config write included, to the real repo. Not env -i,
# because a git stub may read other variables. The same call reads the repo's trees, since the user's
# safe.bareRepository=explicit would refuse the scratch repo otherwise.
git_holds_git() {
  (unset "${!GIT_@}"; GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1 git "$@")
}
# git_holds_scratch <repo>: prints a new bare repo that only borrows <repo>'s objects, for a merge that must not
# see the real repo's config or attributes.
git_holds_scratch() {
  local d o f
  o=$(git -C "$1" rev-parse --path-format=absolute --git-path objects 2>/dev/null) || return 1
  f=$(git -C "$1" rev-parse --show-object-format 2>/dev/null) || return 1
  d=$(mktemp -d 2>/dev/null) || return 1
  if git_holds_git init -q --bare --template= --object-format="$f" "$d" >/dev/null 2>&1 \
    && mkdir -p "$d/objects/info" && printf '%s\n' "$o" > "$d/objects/info/alternates" \
    && git_holds_git -C "$d" config core.attributesFile /dev/null; then printf '%s\n' "$d"; return 0; fi
  rm -rf "$d" 2>/dev/null; return 1
}
# git_holds_patches <repo> <range>: "<patch id> <commit>" per commit, in git's own words; fails when any step does.
git_holds_patches() {
  (set -o pipefail; git -C "$1" log -p --no-color --no-ext-diff --no-textconv --no-show-signature --pretty=medium "$2" 2>/dev/null \
    | git -C "$1" patch-id --verbatim 2>/dev/null)
}
# git_holds <repo> <start> <ref>: 0 when <start> holds everything <ref> has (K-19, D-3, D-5), however it got there:
# (a) <ref> is an ancestor, (b) merging <ref> changes nothing, or (c) every commit of <ref> was picked into <start>
# with the same exact patch, and some commit of <start> already takes <ref> in (patch ids ignore line numbers, so
# the same lines added to another identical block look alike). Calling unmerged work merged is the dangerous
# error, so any doubt, git failure or missing ref is "not held" (1). The test merge runs in a scratch repo, removed
# on every path.
git_holds() {
  local repo=$1 st rf iso rc=0
  st=$(git -C "$repo" rev-parse --verify -q "$2^{commit}" 2>/dev/null) || return 1
  rf=$(git -C "$repo" rev-parse --verify -q "$3^{commit}" 2>/dev/null) || return 1
  [[ -n "$st" && -n "$rf" ]] || return 1
  git -C "$repo" merge-base --is-ancestor "$rf" "$st" 2>/dev/null && return 0
  iso=$(git_holds_scratch "$repo") || return 1
  git_holds_rest "$repo" "$st" "$rf" "$iso" || rc=$?
  rm -rf "$iso" 2>/dev/null || true
  return "$rc"
}
# git_holds_rest <repo> <start sha> <ref sha> <scratch>: git_holds after the ancestor check.
git_holds_rest() {
  local repo=$1 st=$2 rf=$3 iso=$4 merges cherry n a b c
  git_holds_tree "$iso" "$st" "$rf" && return 0
  # (c): a merge commit may have resolved something no pick carries, so none is allowed; `git cherry` skips them.
  merges=$(git -C "$repo" rev-list --merges "$st..$rf" 2>/dev/null) || return 1
  [[ -z "$merges" ]] || return 1
  cherry=$(git -C "$repo" cherry "$st" "$rf" 2>/dev/null) || return 1
  [[ -n "$cherry" && "$cherry" != "+"* && "$cherry" != *$'\n+'* ]] || return 1
  n=$(wc -l <<<"$cherry")
  a=$(git_holds_patches "$repo" "$st..$rf") || return 1
  b=$(git_holds_patches "$repo" "$rf..$st") || return 1
  # A commit with no patch id (an empty one) must not slip through: one id per cherry line.
  [[ -n "$a" && "$(wc -l <<<"$a")" -eq "$n" ]] || return 1
  a=$(set -o pipefail; cut -d' ' -f1 <<<"$a" | LC_ALL=C sort -u) || return 1
  b=$(set -o pipefail; cut -d' ' -f1 <<<"$b" | LC_ALL=C sort -u) || return 1
  [[ -n "$a" ]] || return 1
  c=$(LC_ALL=C comm -23 <(printf '%s\n' "$a") <(printf '%s\n' "$b")) || return 1
  [[ -z "$c" ]] || return 1
  # Every commit of the start is tried, not only those whose patch matched: picks on two side branches are held
  # only by the commit that merged them.
  c=$(git -C "$repo" rev-list "$rf..$st" 2>/dev/null) || return 1
  while IFS= read -r b; do
    [[ -n "$b" ]] || continue
    git_holds_tree "$iso" "$b" "$rf" && return 0
  done <<<"$c"
  return 1
}

# kc_repos <main>: the git repos the kit works on, absolute paths. Repo mode: the one repo. A non-zero status is a
# failed list, never a last match that isn't a repo (D-1).
kc_repos() {
  local main=$1 g d out globs kc_rp_rc=0
  if ! kc_multi; then echo "$main"; return 0; fi
  # A repo that can't be entered fails the list only at its end: callers that ignore the status keep the others.
  if out=$(cd "$main" && ka_call kit_list_repos); then
    # read can drop a byte of a directory name in a UTF-8 locale, and the repo would be skipped.
    while IFS= LC_ALL=C read -r d; do
      [[ -n "$d" ]] || continue
      [[ "$d" == /* ]] || d="$main/$d"
      if [[ -d "$d/.git" || -f "$d/.git" ]]; then (cd "$d" && pwd) || kc_rp_rc=1; fi
    done <<<"$out" || return 1  # bash may fail to create a long here-string's temp file: the loop then never runs
    return "$kc_rp_rc"
  fi
  # Under noglob the patterns can't be expanded: a failed list, not an empty one (D-2).
  [[ $- != *f* ]] || return 1
  ka_val globs WORKSPACE_REPOS
  while IFS= read -r g; do
    [[ -n "$g" ]] || continue
    for d in "$main"/$g; do
      [[ -d "$d/.git" || -f "$d/.git" ]] || continue
      # The list is one path a line, so this repo would be read as other paths and never checked.
      if [[ "$d" == *$'\n'* ]]; then kc_rp_rc=1; else (cd "$d" && pwd) || kc_rp_rc=1; fi
    done
  done <<<"$globs" || return 1
  return "$kc_rp_rc"
}
kc_repo_name() { local r=${1#"$2"/}; [[ "$r" == "$1" ]] && r=$(basename "$1"); echo "$r"; }  # kc_repo_name <repo> <main>

# Only regular files (or symlinks to them) count. Inside Claude Code's sandbox, masked paths such as
# .bashrc or .mcp.json show up as /dev/null character devices that git lists as untracked; outside the
# sandbox (where hooks run) they don't exist, so counting them makes the two fingerprints disagree.
# A name starting with - gets ./ so sha256sum doesn't read it as an option, which makes it refuse its whole batch;
# `--` isn't enough, a lone - still means stdin. Other names stay as they are, or every stamp would move.
regular_files_z() { local f; while IFS= read -r -d '' f; do [[ -f "$f" ]] && printf '%s\0' "${f/#-/./-}"; done; }
# kc_exclude_ok <pattern>: 0 when FINGERPRINT_EXCLUDE can be used. A pattern that matches the empty string is refused
# (`^$` too, though it matches no path): the reason goes to stderr, never the pattern.
kc_exclude_ok() {
  local r=0
  printf '\n' | LC_ALL=C grep -Eq -e "$1" 2>/dev/null || r=$?
  case $r in
    1) return 0 ;;
    0) echo "FINGERPRINT_EXCLUDE matches the empty string" >&2 ;;
    *) echo "FINGERPRINT_EXCLUDE isn't a valid extended regular expression" >&2 ;;
  esac
  return 1
}
# kc_exclude_z <pattern>: the NUL-separated names on stdin that <pattern> doesn't match. The one place FINGERPRINT_EXCLUDE
# is applied, so the change list and the fingerprint can't disagree on a name (B-161). Run kc_exclude_ok first.
kc_exclude_z() { local kc_xz_r=0; LC_ALL=C grep -zEv -e "$1" || kc_xz_r=$?; (( kc_xz_r <= 1 )); }
# Content hash of every tracked + untracked (non-ignored) source file: "verified" = this exact tree passed.
# In a workspace, each repo's files, prefixed with the repo's path, in one hash. A fingerprint that doesn't cover every
# file is never printed: callers take an empty one for "no fingerprint", never for a match.
kc_repo_lines() {  # kc_repo_lines: "<sha256>  <path>" for each source file of the repo in the current directory
  # -x and a subshell (it runs in a pipeline) keep the caller's locale: bash's read can drop a control byte after an
  # invalid UTF-8 byte, and the file would be missed.
  local -x LC_ALL=C
  local ex; ka_val ex FINGERPRINT_EXCLUDE
  kc_exclude_ok "$ex" || return 1
  git ls-files -co --exclude-standard -z | kc_exclude_z "$ex" | regular_files_z | xargs -0 -r sha256sum 2>/dev/null
  # regular_files_z exits 1 when the last path isn't a regular file, and xargs exits 123 when a sha256sum call failed,
  # which an unreadable file causes: the file is left out on purpose. Any other status of either (a kill; xargs' 1 and
  # 124-127: missing, not runnable, killed) means the list is lost, so there is no fingerprint.
  local -a ps=("${PIPESTATUS[@]}")
  (( ps[0] == 0 && ps[1] == 0 && ps[2] <= 1 && (ps[3] == 0 || ps[3] == 123) ))
}
kc_repo_fingerprint() {  # kc_repo_fingerprint <repo>: the hash of one repo's source files, unprefixed
  local h
  h=$( cd "$1" || exit 1
       set -o pipefail
       kc_repo_lines | sha256sum | cut -d' ' -f1 ) || return 1
  printf '%s\n' "$h"
}
kc_fp_prefix() {  # kc_fp_prefix <name>: kc_repo_lines' lines on stdin, with <name>/ put before each path
  # Never through sed, awk -v or a regex: whoever can write to the workspace chooses a directory's name (B-162).
  local -x LC_ALL=C
  local kc_fp_l
  while IFS= read -r kc_fp_l; do printf '%s  %s/%s\n' "${kc_fp_l%%  *}" "$1" "${kc_fp_l#*  }" || return 1; done
}
kit_fingerprint() {  # kit_fingerprint <main>
  local main=$1 r h kc_fp_repos
  if ! kc_multi; then kc_repo_fingerprint "$main"; return; fi
  # Captured first: a process substitution would hide a failed list, and no repo at all hashes to a fixed value (B-159).
  kc_fp_repos=$(kc_repos "$main") || return 1
  [[ -n "$kc_fp_repos" ]] || return 1
  h=$( set -o pipefail
       LC_ALL=C  # in this subshell only: read can drop a byte of a directory name, as in kc_repo_lines
       while IFS= read -r r; do
         ( cd "$r" || exit 1
           kc_repo_lines | kc_fp_prefix "${r#"$main"/}" ) || exit 1
       done <<<"$kc_fp_repos" | sha256sum | cut -d' ' -f1 ) || return 1
  printf '%s\n' "$h"
}
kc_approved_runs() {  # kc_approved_runs <main> <campaign.json>: the prepared stages' runs the user approved, as a JSON array
  local r f
  for r in $(jq -r '.stages[] | select(.status == "prepped") | .run // empty' "$2" 2>/dev/null); do
    f="$1/.agent/hawthorne/run-$r.json"
    [[ -f "$f" ]] && jq -e '.approved != null' "$f" >/dev/null 2>&1 && echo "$r"
  done | jq -Rsc 'split("\n") | map(select(. != ""))'
}
kc_now() { echo "${MOAB_NOW:-${HAWTHORNE_NOW:-$(date +%s)}}"; }  # epoch seconds; the tests fake it

# kc_lock_try <path>: take the lock at <path> if nobody holds it; 0 when taken. The lock is a file created with
# O_EXCL (bash's noclobber redirect), so exactly one of any number of racing callers gets it, and it needs no flock,
# which macOS lacks. Not `mkdir`: some builds (uutils coreutils 0.10, Ubuntu 26.04's default) tell more than one racing
# caller it made the directory. The file holds the taker's pid. A directory at <path> (a 0.3.1 lock) is held.
kc_lock_try() { ( set -C; printf '%s\n' "$$" > "$1" ) 2>/dev/null; }
kc_lock_release() { rm -f -- "$1" 2>/dev/null; return 0; }  # only by the holder
kc_lock_remove_cmd() { if [[ -d "$1" ]]; then printf "rmdir '%s'" "$1"; else printf "rm -f '%s'" "$1"; fi; }
# Claude's own login, which every kit's runs need: "OK|EXPIRED|UNKNOWN <why>", exit 0, 1 or 3. Never a guess.
kc_claude_login() {  # kc_claude_login <hours>
  local hours=$1 j exp left need
  # stdin from /dev/null: timeout puts claude in its own process group, and from a terminal claude then stops on SIGTTIN
  # until timeout kills it, which reads as no answer.
  if ! j=$(timeout 30 claude auth status 2>/dev/null </dev/null) || ! jq -e . <<<"$j" >/dev/null 2>&1; then
    echo "UNKNOWN claude auth status gave no answer, so nobody knows whether the login lasts ${hours}h"; return 3
  fi
  jq -e '.loggedIn == true' <<<"$j" >/dev/null || { echo "EXPIRED claude isn't logged in: claude auth login"; return 1; }
  exp=$(jq -r '.loginExpiresAt // empty | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601? // empty' <<<"$j")
  [[ -n "$exp" ]] || { echo "OK logged in, and the login has no expiry"; return 0; }
  left=$(( exp - $(kc_now) )); need=$(jq -n --arg h "$hours" '$h | tonumber * 3600 | floor')
  if (( left >= need )); then echo "OK the Claude login lasts $(( left / 3600 ))h more, past the ${hours}h asked for"; return 0; fi
  echo "EXPIRED the Claude login ends in $(( left > 0 ? left / 60 : 0 ))m, under the ${hours}h asked for: claude auth login"; return 1
}
# kc_holds_line <file> <line>: 0 when the file has <line> as a whole line and no line before it starts, after any blanks,
# with the word exit, so a shell reaches it. A quoted heredoc or a conditional that holds the line still passes: that
# shape is a known limit. A missing or unreadable file: 1 (core-enable-personal S7B-4).
kc_holds_line() {
  local f=$1 want=$2 l
  # A line that ends the hook: exit or return (then a blank, a ; or the end), or an exec of a command (kc_exec_ends: not
  # one made only of redirections). A heredoc or conditional stays a known limit (R2-3, S7B-4).
  local ends='^[[:space:]]*(exit|return)([[:space:];]|$)'
  [[ -f $f && -r $f ]] || return 1
  while IFS= read -r l || [[ -n $l ]]; do
    [[ $l == "$want" ]] && return 0
    [[ $l =~ $ends ]] && return 1
    kc_exec_ends "$l" && return 1
  done < "$f"
  return 1
}
# kc_exec_ends <line>: 0 when <line> is an exec that replaces the shell with a command, so no later line runs; 1 when it
# isn't an exec, is a bare exec, or has only redirections as words (exec 1>&2, exec 2>/dev/null, exec 3<file, exec 2>&1:
# the shell goes on). A word it can't classify (a quote, $, ;, | and the like) counts as a command: fail closed.
kc_exec_ends() {
  local l=$1 w i=0 n op='(>>?|<>?|>\||<&|>&|&>>?)' tg='[A-Za-z0-9_./+~:"$'"'"'{}-]+'
  local full="^[0-9]*${op}${tg}\$" bare="^[0-9]*${op}\$" target="^${tg}\$"
  local -a words
  [[ $l =~ ^[[:space:]]*exec([[:space:]]|$) ]] || return 1
  set -f
  read -ra words <<<"${l#*exec}"
  set +f
  n=${#words[@]}
  while (( i < n )); do
    w=${words[i]}
    [[ $w != '#'* ]] || return 1
    if [[ $w =~ $full ]]; then i=$((i + 1))
    elif [[ $w =~ $bare ]]; then
      (( i + 1 < n )) && [[ ${words[i + 1]} =~ $target ]] || return 0
      i=$((i + 2))
    else return 0; fi
  done
  return 1
}
# kc_hooks_scope <dir>: prints global or system when the hook <dir> runs is shared: its own hooks path comes from that
# config scope; or the hook file is a link into the global or system hooks directory S; or <dir>'s hooks directory is S
# (the same value, through a link, or by its realpath) or lies inside it (K-4.1, R23). Else nothing (unset, local,
# worktree, command, and not S). Read in <dir>, whole, with a sentinel so a trailing newline survives. Exit 0 ok,
# 2 git couldn't read the config, 3 the value holds a newline (git runs that hook from a name the core can't check).
kc_hooks_scope() {
  local v s sc
  v=$(git -C "$1" config --show-scope --get core.hooksPath 2>/dev/null </dev/null; printf 'S%d' $?); s=${v##*S}; v=${v%S*}
  (( s <= 1 )) || return 2
  v=${v%$'\n'}
  [[ ${v#*$'\t'} != *$'\n'* ]] || return 3
  sc=${v%%$'\t'*}
  if [[ $s == 0 && ( $sc == global || $sc == system ) ]]; then printf '%s' "$sc"; return 0; fi
  kc__hooks_in_shared "$1"
  return 0
}
# kc__hooks_in_shared <dir>: prints global or system when <dir>'s hooks directory, or its pre-commit file, resolves
# (realpath) to the global or system hooks directory or inside it. A directory prefix ends in "/", so S-x isn't inside S.
kc__hooks_in_shared() {
  local hd rhd rhf e v sc rs arr=() i n
  hd=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks 2>/dev/null </dev/null) || return 0
  [[ -n $hd ]] || return 0
  rhd=$(realpath -m -- "$hd" 2>/dev/null) || return 0
  rhf=$(realpath -m -- "$hd/pre-commit" 2>/dev/null) || return 0
  # scope NUL value NUL pairs, then "@@end" NUL and git's status; a failed read is no match (the caller read the config).
  mapfile -d '' -t arr < <(git -C "$1" config --show-scope -z --type=path --get-all core.hooksPath 2>/dev/null </dev/null
    printf '@@end\0%d\0' $?)
  n=${#arr[@]}
  (( n >= 2 )) || return 0
  e=${arr[n - 1]}
  [[ ${arr[n - 2]} == @@end && $e =~ ^[01]$ ]] || return 0
  for (( i = 0; i + 2 < n; i += 2 )); do
    sc=${arr[i]}; v=${arr[i + 1]}
    [[ $sc == global || $sc == system ]] && [[ -n $v ]] || continue
    [[ $v == /* ]] || v=$(cd -- "$1" 2>/dev/null && pwd -P)/$v
    rs=$(realpath -m -- "$v" 2>/dev/null) || continue
    [[ -n $rs && $rs != / ]] || continue
    if [[ $rhd == "$rs" || $rhd == "$rs"/* || $rhf == "$rs"/* ]]; then printf '%s' "$sc"; return 0; fi
  done
  return 0
}
# kc_worktrees <repo>: the repo's worktrees as NUL-separated pairs on stdout, from `git worktree list --porcelain -z`
# (a path may hold anything but NUL): "dir <path>" for a listed directory, "gone <path>" for a listed path that isn't one
# and that git doesn't mark prunable; a prunable one is skipped. The last pair is "end <git's exit status>". A caller
# that never sees "end", or sees a status other than 0, can't trust the list (fail closed).
kc_worktrees() {
  local f p="" pr=0 st=1
  while IFS= read -r -d '' f; do
    case $f in
      'worktree '*|'@@kc-exit '*)
        if [[ -n $p ]]; then
          if [[ -d $p ]]; then printf 'dir\0%s\0' "$p"; elif (( ! pr )); then printf 'gone\0%s\0' "$p"; fi
        fi
        p="" pr=0
        if [[ $f == '@@kc-exit '* ]]; then st=${f#@@kc-exit }; else p=${f#worktree }; fi ;;
      prunable|'prunable '*) pr=1 ;;
    esac
  done < <(git -C "$1" worktree list --porcelain -z 2>/dev/null; printf '@@kc-exit %d\0' $?)
  printf 'end\0%s\0' "$st"
}
hook_root() {  # repo root for a hook payload: the edited file's repo, else cwd's
  local file=$1 cwd=$2 r=""
  [[ -n "$file" ]] && r=$(repo_root "$(dirname "$file")")
  [[ -z "$r" ]] && r=$(repo_root "$cwd")
  echo "$r"
}
