# shellcheck shell=bash
# shellcheck disable=SC2034  # IF_* are read by the tests that source this
# shellcheck disable=SC2016  # single quotes hold the stubs' bodies, expanded when a stub runs
# Scratch kits, stubs and snapshots for the installer's end-to-end tests (core-install plan T11, T12). Sourced, never
# run: tests/run.sh runs only tests/test-*.sh. Source tests/lib.sh first ($CORE, $WORK, run and friends come from it).
# tests/test-install-check.sh (T11) and tests/test-install.sh (T12) source it read only; a later id that needs more
# adds it in its own test file and never changes what's here. Nothing here ever touches the real HOME, the real bwrap
# or semgrep, or the network. Synthetic data only.
#
#   if_setup                     writes every stub into IF_STUBS and puts IF_STUBS first on PATH. Call it once, after
#                                sourcing. Idempotent.
#   IF_STUBS                     $WORK/if-stubs: bwrap id uname curl wget uv pipx sudo gitleaks semgrep node make claude
#   IF_LOG                       the file curl, wget, uv, pipx and sudo append "<name> <args>" to, one call a line.
#                                They never reach a network: curl and wget fail (exit 6), sudo fails (exit 1), uv and
#                                pipx answer --version and fail on anything else.
#     The stubs read these at run time (pass them with if_install_with):
#     IF_UID      what `id -u` prints (default 1000; 0 plays root). `id -un` prints if-tester.
#     IF_BWRAP    ok (default: bwrap runs any command, exit 0) or fail (prints a uid-map error, exit 1).
#     IF_UNAME_S  what `uname` and `uname -s` print (default Linux); `uname -m` prints x86_64.
#     gitleaks version 8.24.0 (and exit 0 for anything else: no leaks); semgrep 1.90.0; node v20.11.0;
#     make GNU Make 4.3; claude 2.0.0 (Claude Code). Each answers --version and exits 0 otherwise.
#   if_core <dir>                <dir> as a vendored core: this repo's shipped files (VERSION, bin, lib, hooks, rules,
#                                agents, skills, templates, tools), copied with their modes. When IF_INSTALLER names a
#                                file, it becomes <dir>/tools/kit-install.sh (mode 755): for checking the tests against
#                                a reference before the real one exists.
#   if_kit <dir> <web|workspace> [<line>...]
#                                a scratch kit directory: <dir>/core (if_core) and <dir>/kit, a cp -R of
#                                tests/mocks/<mock>/kit, with each <line> appended to <dir>/kit/adapter.conf (a later
#                                s-kind line wins). The installer is <dir>/core/tools/kit-install.sh.
#   if_home <name>               a fresh, empty HOME at $WORK/homes/<name>, exported. Each case gets its own.
#   if_install <dir> [<arg>...]  runs <dir>/core/tools/kit-install.sh with CLAUDECODE unset, stdin from /dev/null, the
#                                cwd $WORK/if-cwd (a plain directory, no repo) and TMPDIR=$IF_TMP (made empty first).
#                                Sets rc, IF_OUT (stdout only), IF_ERR (stderr only) and out (both, for has/hasnt).
#   if_install_with <VAR=value>... -- <dir> [<arg>...]
#                                the same, with each VAR=value in the installer's environment (applied after
#                                CLAUDECODE is unset, so CLAUDECODE=1 sets it).
#   IF_TMP                       $WORK/if-tmp: the installer's TMPDIR. if_tmp_left prints what a run left in it.
#   if_snap <path>...            stdout: a listing of everything under each path (type, mode, size, mtime to the
#                                nanosecond, link target, sha256 of each file), sorted. Equal before and after a run
#                                means the run wrote, removed and touched nothing there.
#   if_files <dir>               stdout: "<relative path> <x|-> <sha256>" for every regular file under <dir> (x: the
#                                owner's executable bit is set), and "<relative path> link <target>" for every symlink,
#                                sorted. For copies: compare two directories' listings, or one's lines against another's.
#   if_put <file> <line>...      writes <file> (its directory made first), one <line> a line.
#   if_settings <dir> [<user settings file>]
#                                stdout: what ki_settings_merge gives for the kit at <dir> (its own adapter, its
#                                INSTALL_HOME, ki_sandbox_fail_closed under the stubs), merged over <user settings file>
#                                (default $HOME/.claude/settings.json). Exit 1 if the library refuses.

IF_STUBS="$WORK/if-stubs"
IF_LOG="$WORK/if-stub-calls.log"
IF_TMP="$WORK/if-tmp"
IF_CWD="$WORK/if-cwd"
IF_OUT="" IF_ERR=""

if__stub() {  # if__stub <name> <body>
  printf '#!/usr/bin/env bash\n%s\n' "$2" > "$IF_STUBS/$1" && chmod 755 "$IF_STUBS/$1"
}

if_setup() {
  mkdir -p "$IF_STUBS" "$IF_TMP" "$IF_CWD" || return 1
  : >> "$IF_LOG"
  local logl='printf "%s %s\n" "${0##*/}" "$*" >> "'"$IF_LOG"'"'
  if__stub bwrap '[[ "${1:-}" == --version ]] && { echo "bubblewrap 0.9.0"; exit 0; }
if [[ "${IF_BWRAP:-ok}" == fail ]]; then echo "bwrap: setting up uid map: Permission denied" >&2; exit 1; fi
exit 0'
  if__stub id 'case "$*" in
  -u) echo "${IF_UID:-1000}" ;;
  -g) echo 1000 ;;
  -un|"-u -n"|"-n -u") echo if-tester ;;
  *) echo "uid=${IF_UID:-1000}(if-tester) gid=1000(if-tester) groups=1000(if-tester)" ;;
esac'
  if__stub uname 'case "${1:-}" in
  ""|-s) echo "${IF_UNAME_S:-Linux}" ;;
  -m) echo x86_64 ;;
  -r) echo 6.0.0-stub ;;
  *) echo "${IF_UNAME_S:-Linux} stub 6.0.0-stub x86_64" ;;
esac'
  if__stub curl "$logl"'
echo "curl: (6) Could not resolve host (stub: no network)" >&2; exit 6'
  if__stub wget "$logl"'
echo "wget: unable to resolve host address (stub: no network)" >&2; exit 6'
  if__stub sudo "$logl"'
echo "sudo: a stub: it never runs anything" >&2; exit 1'
  if__stub uv '[[ "${1:-}" == --version ]] && { echo "uv 0.4.0"; exit 0; }
'"$logl"'
echo "uv: a stub: no network" >&2; exit 1'
  if__stub pipx '[[ "${1:-}" == --version ]] && { echo "1.5.0"; exit 0; }
'"$logl"'
echo "pipx: a stub: no network" >&2; exit 1'
  if__stub gitleaks 'case "${1:-}" in version|--version) echo 8.24.0 ;; esac
exit 0'
  if__stub semgrep '[[ "${1:-}" == --version ]] && echo 1.90.0
exit 0'
  if__stub node '[[ "${1:-}" == --version ]] && echo v20.11.0
exit 0'
  if__stub make '[[ "${1:-}" == --version ]] && echo "GNU Make 4.3"
exit 0'
  if__stub claude '[[ "${1:-}" == --version ]] && echo "2.0.0 (Claude Code)"
exit 0'
  case ":$PATH:" in *":$IF_STUBS:"*) ;; *) PATH="$IF_STUBS:$PATH" ;; esac
  export PATH
}

if_core() {
  local d=$1 x
  mkdir -p "$d" || return 1
  for x in VERSION bin lib hooks rules agents skills templates tools; do
    cp -R "$CORE/$x" "$d/$x" || return 1
  done
  if [[ -n "${IF_INSTALLER:-}" ]]; then
    cp "$IF_INSTALLER" "$d/tools/kit-install.sh" || return 1
    chmod 755 "$d/tools/kit-install.sh" || return 1
  fi
}

if_kit() {
  local d=$1 mock=$2 l
  shift 2
  [[ -d "$CORE/tests/mocks/$mock/kit" ]] || { printf 'if_kit: no mock %s\n' "$mock" >&2; return 2; }
  if_core "$d/core" || return 1
  cp -R "$CORE/tests/mocks/$mock/kit" "$d/kit" || return 1
  for l in "$@"; do printf '%s\n' "$l" >> "$d/kit/adapter.conf"; done
}

if_home() {
  HOME="$WORK/homes/$1"
  export HOME
  rm -rf "$HOME"; mkdir -p "$HOME"
}

if_install() { if_install_with -- "$@"; }

if_install_with() {
  local -a env=()
  while (( $# )) && [[ "$1" != -- ]]; do env+=("$1"); shift; done
  [[ "${1:-}" == -- ]] && shift
  local d=$1; shift
  rm -rf "$IF_TMP"; mkdir -p "$IF_TMP" "$IF_CWD"
  IF_OUT=$(cd "$IF_CWD" && env -u CLAUDECODE TMPDIR="$IF_TMP" ${env[@]+"${env[@]}"} \
    "$d/core/tools/kit-install.sh" "$@" </dev/null 2>"$WORK/if-stderr")
  rc=$?
  IF_ERR=$(cat "$WORK/if-stderr" 2>/dev/null)
  out="$IF_OUT"$'\n'"$IF_ERR"
  if (( ${SHOW:-0} )); then printf '\n$ kit-install %s (exit %s)\n%s\n' "$*" "$rc" "$out"; fi
  return 0
}

if_tmp_left() { find "$IF_TMP" -mindepth 1 -maxdepth 1 2>/dev/null | LC_ALL=C sort; }

if_snap() {
  local p
  for p in "$@"; do
    [[ -e "$p" || -L "$p" ]] || { printf 'absent %s\n' "$p"; continue; }
    find "$p" -printf '%p %y %m %s %T@ %l\n' | LC_ALL=C sort
    find "$p" -type f -readable -exec sha256sum -- {} + | LC_ALL=C sort -k 2
  done
}

if_files() {
  local d=$1 f rel m t
  local -A sum=()
  # One sha256sum for every readable file (a file it can't read gets no hash, so it never matches a copy).
  while IFS= read -r -d '' f; do
    sum[${f#*  }]=${f%% *}
  done < <(find "$d" -type f -readable -exec sha256sum -z -- {} + 2>/dev/null)
  # One find for the types, modes and link targets: "<type> <mode> <path>\0<target>\0".
  while IFS= read -r -d '' f && IFS= read -r -d '' t; do
    rel=${f#* * }; rel=${rel#"$d"/}
    if [[ ${f%% *} == l ]]; then printf '%s link %s\n' "$rel" "$t"; continue; fi
    m=${f#* }; m=${m%% *}
    if (( 8#$m & 8#100 )); then m=x; else m=-; fi
    printf '%s %s %s\n' "$rel" "$m" "${sum[$d/$rel]:-unreadable}"
  done < <(find "$d" \( -type f -o -type l \) -printf '%y %m %p\0%l\0') | LC_ALL=C sort
}

if_put() {
  local f=$1; shift
  mkdir -p "$(dirname -- "$f")" || return 1
  printf '%s\n' "$@" > "$f"
}

if_settings() {
  local d=$1 user=${2:-"$HOME/.claude/settings.json"}
  # shellcheck disable=SC2016  # a child bash body
  env -u CLAUDECODE KIT_ADAPTER="$d/kit/adapter.conf" bash -c '
    set -euo pipefail
    CORE_HOME="$1/core"
    . "$1/core/lib/adapter.sh"
    ka_load
    . "$1/core/lib/install/settings.sh"
    ih=$(ka_get INSTALL_HOME)
    fc=""
    ki_sandbox_fail_closed fc
    lay=$(mktemp)
    trap "rm -f \"\$lay\"" EXIT
    ki_settings_layers "$1/core" "$1" "$ih" "$fc" > "$lay"
    ki_settings_merge "$2" "$lay" "$ih"' _ "$d" "$user"
}
