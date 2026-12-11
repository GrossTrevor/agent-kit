#!/usr/bin/env bash
# The js stack module: JS/TS package manager, dependency install, workspace graph, per-package checks.
# Called as `js.sh <verb> [args]` by the driver (ADAPTER.md "Stack modules and slots"); this file serves the verbs
# detect, packages, affected, plan fast|full|e2e, deps-diff, rules, paths, tools, format and counts. Exit 3 for any other verb.
# The choices are a kit's original JS flow, kept exactly. State is in $AV_STATE (the deps stamp).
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

js_e2e_plan() {
  local d why n=0
  printf 'need\t%s\n' "$PM"
  js_install
  if pkg_has . test:e2e; then pstep e2e "e2e (root)" . "$PM run test:e2e"; return 0; fi
  if [[ -n "${AV_TARGETS:-}" && -f "$AV_TARGETS" ]]; then
    while IFS=$'\t' read -r d why; do
      [[ -z "$d" ]] && continue
      if pkg_has "$d" test:e2e; then pstep e2e "e2e ($d)" "$d" "$PM run test:e2e"; n=$((n + 1)); fi
    done < "$AV_TARGETS"
  fi
  # Last: the chosen e2e framework's package script (agent-verify's private AV_E2E_SCRIPT), when test:e2e found nothing.
  if (( n == 0 )) && [[ -n "${AV_E2E_SCRIPT:-}" ]] && pkg_has . "$AV_E2E_SCRIPT"; then
    # the note tells agent-verify this step is the framework's script, so the framework's EVIDENCE applies to it only
    printf 'note\te2e framework script: %s\n' "$AV_E2E_SCRIPT"
    pstep e2e "e2e (root): $AV_E2E_SCRIPT" . "$PM run $AV_E2E_SCRIPT"
  fi
  return 0
}

js_paths() {
  local re='^(typecheck|type-check|lint|test|test:unit|test:property|test:mutation|test:e2e|build)$'
  printf 'package manager:  %s\n' "${PM:-none (no package.json)}"
  [[ -n "$PM" ]] || return 0
  echo "JS/TS packages:"
  ws_packages_json | jq -r --arg re "$re" '.[] | "  \(.dir)  \(.name)  scripts: \(.scripts | map(select(test($re))) | join(","))\(if (.deps | length) > 0 then "  uses: " + (.deps | join(",")) else "" end)"'
}

# format <root-relative file>: the edit hook's choices, with the forks it always made.
FMT_DIR="" FMT_BIN=""
fmt_find_bin() {  # nearest node_modules/.bin/<tool>, from the file's directory up to the root
  local dir=$FMT_DIR
  FMT_BIN=""
  while :; do
    if [[ -x "$dir/node_modules/.bin/$1" ]]; then FMT_BIN="$dir/node_modules/.bin/$1"; return 0; fi
    [[ "$dir" == "$ROOT" || "$dir" == / || -z "$dir" ]] && return 1
    dir=${dir%/*}
  done
}
fmt_has_config() {  # globs, then optionally `-- <package.json key>`, from the file's directory up to the root
  local dir=$FMT_DIR key="" g; local -a globs=()
  while (( $# )); do [[ "$1" == -- ]] && { key=$2; break; }; globs+=("$1"); shift; done
  while :; do
    for g in "${globs[@]}"; do compgen -G "$dir/$g" >/dev/null && return 0; done
    if [[ -n "$key" && -f "$dir/package.json" ]] && jq -e --arg k "$key" 'has($k)' "$dir/package.json" >/dev/null 2>&1; then return 0; fi
    [[ "$dir" == "$ROOT" || "$dir" == / || -z "$dir" ]] && return 1
    dir=${dir%/*}
  done
}
fmt_prettier() {  # prettier --write, only where the project configured it
  fmt_find_bin prettier && fmt_has_config '.prettierrc*' 'prettier.config.*' -- prettier || return 0
  "$FMT_BIN" --write "$1" >/dev/null 2>&1
  return 0
}

js_format() {
  local file=$ROOT/$1 out="" e v major flag=""
  FMT_DIR=${file%/*}
  case $file in
    *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.mts|*.cts|*.vue|*.svelte|*.astro)
      if fmt_find_bin biome; then
        e=$FMT_BIN
        "$e" check --write "$file" >/dev/null 2>&1
        out=$("$e" check "$file" 2>&1) && out=""
      else
        fmt_prettier "$file"
        if fmt_find_bin eslint; then
          e=$FMT_BIN
          if fmt_has_config 'eslint.config.*'; then flag=--no-warn-ignored
          elif [[ "${ESLINT_USE_FLAT_CONFIG:-}" != false ]]; then
            v=$("$e" --version 2>/dev/null); major=${v//[!0-9.]/}; major=${major%%.*}
            (( ${major:-0} >= 9 )) && flag=--no-warn-ignored
          fi
          (cd "$FMT_DIR" && "$e" --fix ${flag:+"$flag"} "$file" >/dev/null 2>&1)
          out=$(cd "$FMT_DIR" && "$e" ${flag:+"$flag"} "$file" 2>&1) && out=""
        fi
      fi ;;
    *.json|*.yml|*.yaml|*.css|*.scss|*.html|*.md|*.mdx) fmt_prettier "$file"; return 0 ;;
    *) return 3 ;;
  esac
  [[ -z "$out" ]] && return 0
  printf '%s\n' "$out"
  return 1
}

# ---- counts <lint|typecheck> <dir>: per-file finding counts for the ratchet ------------------------------------------
# Prints <file>\t<count> (root-relative, - for findings with no file) and exits 0; 2 when the tool failed; 3 when the
# step can't be counted (any script that isn't exactly the command the parser knows, so nothing runs).
js_counts_words() {  # js_counts_words <script body>: sets WORDS; fails on shell operators, quotes or an empty body
  WORDS=()
  # Refuse what the shell rewrites before the tool sees a word: operators, quotes, escapes, every $ (expansion), ~ (home),
  # { (brace expansion), ! (history, negation) and # (comment). * ? [ stay: the tool expands those patterns itself.
  [[ -n "$1" && "$1" != *[\;\&\|\<\>\`\"\'\\\$\~\{\!\#]* && "$1" != *$'\n'* ]] || return 1
  read -ra WORDS <<<"$1"
  (( ${#WORDS[@]} ))
}

js_counts_hooks() {  # js_counts_hooks <dir> <script>: 0 when npm also runs pre<script> or post<script>, which a count can't see
  pkg_has "$1" "pre$2" || pkg_has "$1" "post$2"
}

js_counts_lint() {  # js_counts_lint <dir>
  local d=$1 w out rc=0 phys; local -a args=()
  ! js_counts_hooks "$d" lint || return 3
  js_counts_words "$(pkg_script_body "$d" lint)" || return 3
  [[ "${WORDS[0]}" == eslint ]] || return 3
  for w in "${WORDS[@]:1}"; do
    case $w in -f*|-o*|--format*|--output-file*) return 3 ;; esac
    args+=("$w")
  done
  phys=$(cd -P "$ROOT" && pwd)
  out=$(cd "$ROOT/$d" && read -ra cmd <<<"$(pm_exec_cmd eslint)" && "${cmd[@]}" ${args[@]+"${args[@]}"} --format json 2>/dev/null </dev/null) || rc=$?
  (( rc == 0 || rc == 1 )) || return 2
  jq -e 'type == "array"' >/dev/null 2>&1 <<<"$out" || return 2
  jq -r --arg root "$ROOT/" --arg proot "$phys/" '
    [.[] | {f: (.filePath | ltrimstr($root) | ltrimstr($proot)), n: (.messages | length)} | select(.n > 0)]
    | group_by(.f)[] | "\(.[0].f)\t\(map(.n) | add)"' <<<"$out"
}

js_root_rel() {  # js_root_rel <package dir> <path tsc printed> <physical root>: the path relative to the root, `..` resolved
  # A relative path is relative to the package. A path that still lies outside the root after resolving stays absolute.
  local p=$2 n
  [[ "$p" == /* ]] || p="$ROOT/$1/$p"
  n=$(realpath -m -- "$p" 2>/dev/null) || n=$p
  if [[ "$n" == "$3/"* ]]; then n=${n#"$3"/}
  else
    n=$(realpath -ms -- "$p" 2>/dev/null) || n=$p
    if [[ "$n" == "$ROOT/"* ]]; then n=${n#"$ROOT"/}; fi
  fi
  printf '%s\n' "$n"
}

js_counts_typecheck() {  # js_counts_typecheck <dir>
  local d=$1 s body w proj="" noemit=0 out rc=0 paths p parsed lines phys; local -a cmd=()
  if s=$(first_script "$d" typecheck type-check check-types tsc); then
    ! js_counts_hooks "$d" "$s" || return 3
    body=$(pkg_script_body "$d" "$s")
  elif [[ -f "$ROOT/$d/tsconfig.json" ]]; then body="tsc --noEmit -p ."
  else return 3; fi
  js_counts_words "$body" || return 3
  [[ "${WORDS[0]}" == tsc ]] || return 3
  set -- "${WORDS[@]:1}"
  while (( $# )); do
    case $1 in
      --noEmit) noemit=1 ;;
      -p|--project) [[ -n "${2:-}" && -z "$proj" && "$2" != -* ]] || return 3; proj=$2; shift ;;
      *) return 3 ;;
    esac
    shift
  done
  (( noemit )) || return 3
  phys=$(cd -P "$ROOT" && pwd)
  read -ra cmd <<<"$(pm_exec_cmd tsc)"
  out=$(cd "$ROOT/$d" && "${cmd[@]}" --noEmit ${proj:+-p "$proj"} --pretty false 2>/dev/null </dev/null) || rc=$?
  paths=$(sed -nE 's/^(.+)\([0-9]+,[0-9]+\): error TS.*/\1/p' <<<"$out")
  parsed=""
  if [[ -n "$paths" ]]; then
    parsed=$(while IFS= read -r p; do js_root_rel "$d" "$p" "$phys"; done <<<"$paths" | sort | uniq -c \
      | awk '{ c = $1; sub(/^ *[0-9]+ /, ""); printf "%s\t%s\n", $0, c }')
  fi
  lines=$(grep -c '^error TS' <<<"$out" || true)
  (( lines )) && parsed+=${parsed:+$'\n'}$(printf -- '-\t%s' "$lines")
  case $rc in
    0) ;;
    1|2) [[ -n "$parsed" ]] || return 2 ;;
    *) return 2 ;;
  esac
  [[ -z "$parsed" ]] || printf '%s\n' "$parsed"
  return 0
}

js_counts() {  # js_counts <lint|typecheck> <dir>
  local kind=${1:-} d=${2:-}
  [[ -n "$d" && -f "$ROOT/$d/package.json" ]] || return 3
  detect_pm
  case $kind in
    lint) js_counts_lint "$d" ;;
    typecheck) js_counts_typecheck "$d" ;;
    *) return 3 ;;
  esac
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
      e2e) detect_pm; [[ -n "$PM" ]] || exit 0; js_e2e_plan ;;
      *) exit 3 ;;
    esac ;;
  deps-diff) node "$WSG" deps-diff "$ROOT" "${1:-HEAD}" ;;
  rules) printf '%s\n' "$HERE/js/rules.yml" ;;
  paths) detect_pm; js_paths ;;
  tools) detect_pm; printf 'node %s\n' "${PM:-npm}" ;;
  format) [[ -n "${1:-}" ]] || exit 3; js_format "$1"; exit $? ;;
  counts) js_counts "${1:-}" "${2:-}"; exit $? ;;
  *) exit 3 ;;
esac
