#!/usr/bin/env bash
# The js stack module: JS/TS package manager, dependency install, workspace graph, per-package checks.
# Called as `js.sh <verb> [args]` by the driver (ADAPTER.md "Stack modules and slots"); this file serves the verbs
# detect, packages, affected and plan fast|full. Exit 3 for any other verb.
# The choices are the web kit's (lib/vlib/js.sh), kept exactly. State is in $AV_STATE (the deps stamp).
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
WSG="$HERE/js/ws-graph.mjs"
ROOT=${AV_ROOT:-$PWD}
MAIN=${AV_MAIN:-$ROOT}
STATE=${AV_STATE:-$ROOT/.agent/verify/js}
PM=""

detect_pm() {
  PM=""
  [[ -f "$ROOT/package.json" ]] || return 0
  local declared; declared=$(jq -r '.packageManager // empty' "$ROOT/package.json" 2>/dev/null | cut -d@ -f1)
  if [[ -n "$declared" ]]; then PM=$declared
  elif [[ -f "$ROOT/pnpm-lock.yaml" ]]; then PM=pnpm
  elif [[ -f "$ROOT/yarn.lock" ]]; then PM=yarn
  elif [[ -f "$ROOT/bun.lockb" || -f "$ROOT/bun.lock" ]]; then PM=bun
  else PM=npm; fi
}

deps_fingerprint() {  # run at the root of the checkout to fingerprint
  git ls-files -co --exclude-standard -- 'package.json' '**/package.json' 'pnpm-lock.yaml' 'package-lock.json' 'yarn.lock' 'bun.lock' 'bun.lockb' 'pnpm-workspace.yaml' 2>/dev/null \
    | grep -v node_modules | sort | xargs -r sha256sum 2>/dev/null | sha256sum | cut -d' ' -f1
}

js_install_cmd() {
  case "$PM" in
    pnpm) echo "pnpm install --frozen-lockfile" ;;
    yarn) if [[ -f "$ROOT/.yarnrc.yml" ]]; then echo "yarn install --immutable"; else echo "yarn install --frozen-lockfile"; fi ;;
    bun) echo "bun install --frozen-lockfile" ;;
    *) if [[ -f "$ROOT/package-lock.json" ]]; then echo "npm ci"; else echo "npm install"; fi ;;
  esac
}

# Does the installed tree already match the lockfile? npm only: its hidden lockfile records what's installed;
# optional (other-platform) packages and workspace links are left out of the comparison.
js_tree_matches_lock() {
  [[ "$PM" == npm && -f "$ROOT/package-lock.json" && -f "$ROOT/node_modules/.package-lock.json" ]] || return 1
  jq -en --slurpfile want "$ROOT/package-lock.json" --slurpfile have "$ROOT/node_modules/.package-lock.json" '
    ($have[0].packages // {}) as $h
    | [($want[0].packages // {}) | to_entries[]
       | select(.key != "" and (.value.optional | not) and (.value.link | not))
       | select(.value.version != ($h[.key].version // null))] | length == 0' >/dev/null 2>&1
}

# link_modules_dir <main's node_modules> <worktree's node_modules>: a real directory whose entries link to main's
# packages. Relative links (workspace packages) are copied as they are; .cache is a real, empty directory.
link_modules_dir() {
  local src=$1 dst=$2 e name
  mkdir -p "$dst"
  for e in "$src"/* "$src"/.[!.]*; do
    [[ -e "$e" || -L "$e" ]] || continue
    name=${e##*/}
    if [[ "$name" == .cache ]]; then mkdir -p "$dst/.cache"
    elif [[ -L "$e" ]]; then ln -s "$(readlink "$e")" "$dst/$name"
    elif [[ -d "$e" && "$name" == @* ]]; then link_modules_dir "$e" "$dst/$name"
    else ln -s "$e" "$dst/$name"; fi
  done
}

ws_packages_json() { node "$WSG" packages "$ROOT"; }

write_stamp() { mkdir -p "$STATE" && printf '%s\n' "$1" > "$STATE/deps-stamp"; }

# In a linked worktree whose manifests and lockfile match the main checkout's, link its installed packages.
js_link_from_main() {
  local fp=$1 d n=0
  [[ "$MAIN" != "$ROOT" && -d "$MAIN/node_modules" ]] || return 1
  [[ "$fp" == "$(cd "$MAIN" && deps_fingerprint)" ]] || {
    printf 'note\tworktree'"'"'s package.json/lockfile differ from %s — installing instead of linking\n' "$MAIN"; return 1; }
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue; d=${d#./}; d=${d%/}; if [[ "$d" == . ]]; then d=""; else d="$d/"; fi
    [[ -d "$MAIN/${d}node_modules" && ! -e "$ROOT/${d}node_modules" ]] || continue
    link_modules_dir "$MAIN/${d}node_modules" "$ROOT/${d}node_modules"; n=$((n + 1))
  done < <({ echo .; ws_packages_json | jq -r '.[].dir'; } | sort -u)
  (( n )) || return 1
  write_stamp "$fp"
  printf 'note\tlinked %s node_modules director%s from %s (same lockfile)\n' "$n" "$( (( n == 1 )) && echo y || echo ies)" "$MAIN"
}

js_install() {  # prints the install decision's plan lines
  local fp stamp="" cmd q
  fp=$(deps_fingerprint)
  [[ -f "$STATE/deps-stamp" ]] && stamp=$(cat "$STATE/deps-stamp")
  if [[ -d "$ROOT/node_modules" && "$fp" == "$stamp" ]]; then
    printf 'note\tdependencies up to date\n'; return 0
  fi
  if [[ ! -e "$ROOT/node_modules" ]] && js_link_from_main "$fp"; then return 0; fi
  if [[ -d "$ROOT/node_modules" && ! -f "$STATE/deps-stamp" && -z "${INSTALL_CMD:-}" ]] && js_tree_matches_lock; then
    write_stamp "$fp"
    printf 'note\tinstalled node_modules already matches package-lock.json — kept, not reinstalled\n'; return 0
  fi
  cmd=${INSTALL_CMD:-$(js_install_cmd)}
  printf -v q '%q' "$STATE"
  printf 'step\tinstall\tinstall dependencies (%s)\t.\t%s || { echo; echo '"'"'Install failed. If you added or changed a dependency, update the lockfile with a plain %s install and commit it.'"'"'; exit 1; }; mkdir -p %s && printf '"'"'%%s\\n'"'"' %s > %s/deps-stamp\n' \
    "$cmd" "$cmd" "$PM" "$q" "$fp" "$q"
}

pkg_has() { jq -e --arg s "$2" '.scripts[$s] // empty' "$ROOT/$1/package.json" >/dev/null 2>&1; }
pkg_script_body() { jq -r --arg s "$2" '.scripts[$s] // empty' "$ROOT/$1/package.json" 2>/dev/null; }
pkg_label() { if [[ "$1" == "." ]]; then basename "$ROOT"; else echo "$1"; fi; }
first_script() { local d=$1 s; shift; for s in "$@"; do pkg_has "$d" "$s" && { echo "$s"; return 0; }; done; return 1; }
npm_default_test() { [[ "$(pkg_script_body "$1" test)" == *"no test specified"* ]]; }

pm_exec_cmd() {  # the command running a binary from node_modules/.bin
  case "$PM" in
    pnpm) echo "pnpm exec $*" ;;
    yarn) echo "yarn $*" ;;
    bun) echo "bunx $*" ;;
    *) echo "npx --no-install $*" ;;
  esac
}

pstep() { printf 'step\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"; }  # kind label dir cmd

js_fast_pkg() {
  local d=$1 l s; l=$(pkg_label "$d")
  if s=$(first_script "$d" typecheck type-check check-types tsc); then pstep typecheck "typecheck ($l)" "$d" "$PM run $s"
  elif [[ -f "$ROOT/$d/tsconfig.json" ]]; then pstep typecheck "typecheck ($l: tsc --noEmit)" "$d" "$(pm_exec_cmd tsc --noEmit -p .)"
  fi
  if s=$(first_script "$d" lint); then pstep lint "lint ($l)" "$d" "$PM run $s"; fi
  if s=$(first_script "$d" test:unit test) && ! { [[ "$s" == test ]] && npm_default_test "$d"; }; then
    pstep test "unit tests ($l)" "$d" "$PM run $s"
  else
    printf 'untested\t%s\tno test:unit or test script\n' "$l"
  fi
}

js_full_pkg() {
  local d=$1 l; l=$(pkg_label "$d")
  if pkg_has "$d" build; then pstep build "build ($l)" "$d" "$PM run build"; fi
  if pkg_has "$d" test:property; then pstep property "property tests ($l)" "$d" "$PM run test:property"; fi
  if pkg_has "$d" test:mutation; then pstep mutation "mutation tests ($l)" "$d" "$PM run test:mutation"; fi
}

js_plan() {  # js_plan fast|full
  local mode=$1 d why n=0
  printf 'need\t%s\n' "$PM"
  js_install
  if [[ -n "${JS_FAST_CMD:-}" ]]; then
    pstep suite "JS fast: $JS_FAST_CMD" . "$JS_FAST_CMD"
    if [[ "$mode" == full && -n "${JS_FULL_CMD:-}" ]]; then pstep extra "JS full: $JS_FULL_CMD" . "$JS_FULL_CMD"; fi
    return 0
  fi
  if [[ -n "${AV_TARGETS:-}" && -f "$AV_TARGETS" ]]; then
    while IFS=$'\t' read -r d why; do
      [[ -z "$d" ]] && continue; n=$((n + 1))
      [[ "$why" == changed || "$why" == "all packages (--all)" ]] || printf 'note\t%s: %s\n' "$(pkg_label "$d")" "$why"
      js_fast_pkg "$d"
      [[ "$mode" == full ]] && js_full_pkg "$d"
    done < "$AV_TARGETS"
  fi
  (( n )) || printf 'note\tno JS/TS package affected by this change (use --all to check every package)\n'
  return 0
}

verb=${1:-}
[[ $# -eq 0 ]] || shift
case $verb in
  detect)
    detect_pm
    [[ -n "$PM" ]] || exit 1
    printf '%s\n' "$PM" ;;
  packages)
    ws_packages_json | jq -r '.[] | "\(.dir)\t\(.name)"' ;;
  affected)
    node "$WSG" affected "$ROOT" "${AV_CHANGED:-/dev/null}" ;;
  plan)
    case ${1:-} in
      fast|full) detect_pm; [[ -n "$PM" ]] || exit 0; js_plan "$1" ;;
      *) exit 3 ;;
    esac ;;
  *) exit 3 ;;
esac
