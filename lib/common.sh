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

# Config files, in load order (later wins), each from the root or else its main checkout.
config_files() {
  local r=$1 m="" c list
  ka_val list REPO_CONFIG
  while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    if [[ -f "$r/$c" ]]; then echo "$r/$c"; continue; fi
    [[ -n "$m" ]] || m=$(kc_main "$r")  # only when the root doesn't have it: from a worktree, say
    [[ -f "$m/$c" ]] && echo "$m/$c"
  done <<<"$list"
}
cfg_get() {  # cfg_get <root> <KEY> → value without sourcing; an environment variable of that name wins
  # Reads a line as av_load_config does (lib/verify/config.sh): an optional leading `export `, "..." or '...' kept
  # whole (a # inside stays), otherwise a trailing " # comment" and trailing space dropped. The last file wins.
  local key=$2 f line v="" re dq sq
  [[ -n "${!key:-}" ]] && { echo "${!key}"; return 0; }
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
  done < <(config_files "$1")
  printf '%s\n' "$v"
}
kc_config_name() {  # where a user sets BASE_BRANCH and friends: the first REPO_CONFIG entry
  local list; ka_val list REPO_CONFIG
  [[ -z "$list" ]] || printf '%s\n' "${list%%$'\n'*}"
}
kc_specs_dir() {  # kc_specs_dir <main>: the repo's own SPECS_DIR wins over the kit's
  local s; s=$(cfg_get "$1" SPECS_DIR); s=${s:-$(ka_get SPECS_DIR)}; echo "${s%/}"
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

# kc_repos <main>: the git repos the kit works on, absolute paths. Repo mode: the one repo.
kc_repos() {
  local main=$1 g d out globs
  if ! kc_multi; then echo "$main"; return 0; fi
  if out=$(cd "$main" && ka_call kit_list_repos); then
    while IFS= read -r d; do
      [[ -n "$d" ]] || continue
      [[ "$d" == /* ]] || d="$main/$d"
      [[ -d "$d/.git" || -f "$d/.git" ]] && (cd "$d" && pwd)
    done <<<"$out"
    return 0
  fi
  ka_val globs WORKSPACE_REPOS
  while IFS= read -r g; do
    [[ -n "$g" ]] || continue
    for d in "$main"/$g; do [[ -d "$d/.git" || -f "$d/.git" ]] && (cd "$d" && pwd); done
  done <<<"$globs"
}
kc_repo_name() { local r=${1#"$2"/}; [[ "$r" == "$1" ]] && r=$(basename "$1"); echo "$r"; }  # kc_repo_name <repo> <main>

# Only regular files (or symlinks to them) count. Inside Claude Code's sandbox, masked paths such as
# .bashrc or .mcp.json show up as /dev/null character devices that git lists as untracked; outside the
# sandbox (where hooks run) they don't exist, so counting them makes the two fingerprints disagree.
regular_files_z() { local f; while IFS= read -r -d '' f; do [[ -f "$f" ]] && printf '%s\0' "$f"; done; }
# Content hash of every tracked + untracked (non-ignored) source file: "verified" = this exact tree passed.
# In a workspace, each repo's files, prefixed with the repo's path, in one hash.
kc_repo_lines() {  # kc_repo_lines: "<sha256>  <path>" for each source file of the repo in the current directory
  local ex; ka_val ex FINGERPRINT_EXCLUDE
  git ls-files -co --exclude-standard -z | { grep -zEv "$ex" || true; } | regular_files_z | xargs -0 -r sha256sum 2>/dev/null
}
kc_repo_fingerprint() {  # kc_repo_fingerprint <repo>: the hash of one repo's source files, unprefixed
  ( cd "$1" || exit 1
    kc_repo_lines | sha256sum | cut -d' ' -f1 )
}
kit_fingerprint() {  # kit_fingerprint <main>
  local main=$1 r
  if ! kc_multi; then kc_repo_fingerprint "$main"; return; fi
  while IFS= read -r r; do
    ( cd "$r" || exit 1
      kc_repo_lines | sed "s|  |  ${r#"$main"/}/|" )
  done < <(kc_repos "$main") | sha256sum | cut -d' ' -f1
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
hook_root() {  # repo root for a hook payload: the edited file's repo, else cwd's
  local file=$1 cwd=$2 r=""
  [[ -n "$file" ]] && r=$(repo_root "$(dirname "$file")")
  [[ -z "$r" ]] && r=$(repo_root "$cwd")
  echo "$r"
}
