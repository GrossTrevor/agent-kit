# shellcheck shell=bash
# shellcheck disable=SC2034  # KS_*, KH_WHY and KIT_CACHE_EXCLUDE are read by the scripts that source this
# Checkout scope, changed source and the verify stamp, shared by the kit's hooks and core-verify. Needs lib/adapter.sh
# and lib/common.sh loaded. Every adapter key is read with ka_val: no subshell per key (R39).

# Paths that are caches, never source: the web kit's CACHE_EXCLUDE, exactly.
KIT_CACHE_EXCLUDE='(^|/)(__pycache__|\.pytest_cache|\.mypy_cache|\.ruff_cache|\.tox|[^/]*\.egg-info|node_modules|\.next|\.turbo|\.svelte-kit|\.nuxt|\.vercel|coverage|playwright-report|test-results|\.stryker-tmp)(/|$)|\.py[co]$|\.tsbuildinfo$'

# 0 when an adapter was found and every line parsed; otherwise 1, with KH_WHY saying why.
kh_adapter_ok() {
  KH_WHY=""
  if [[ -z "${KA_FILE:-}" ]]; then KH_WHY="no adapter found (KIT_ADAPTER, or kit/adapter.conf next to the core)"; return 1; fi
  if (( ${#KA_BAD[@]} > 0 )); then KH_WHY="the adapter has a line that isn't KEY=value: ${KA_BAD[0]}"; return 1; fi
  return 0
}

# kit_scope <dir>: sets KS_ROOT (the checkout), KS_CFG (where config is read) and KS_KIND (repo, workspace or
# ws-worktree). Returns 1, with all three empty, when the kit isn't on for <dir>.
kit_scope() {
  local d=$1 r m w
  KS_ROOT=""; KS_CFG=""; KS_KIND=""
  if ! kc_multi; then
    r=$(kc_find_root "$d") || return 1
    KS_ROOT=$r; KS_CFG=$r; KS_KIND=repo; return 0
  fi
  if is_linked_worktree "$d"; then
    r=$(repo_root "$d") || return 1
    w=$(kc_find_root "$r") || { m=$(main_root "$r"); w=$(kc_find_root "$m") || return 1; }
    KS_ROOT=$r; KS_CFG=$w; KS_KIND=ws-worktree; return 0
  fi
  w=$(kc_find_root "$d") || return 1
  KS_ROOT=$w; KS_CFG=$w; KS_KIND=workspace
}

kit_config_dir() {  # kit_config_dir <root>: <root>/<directory of ENABLE_MARKER>, or the root itself
  local m; ka_val m ENABLE_MARKER
  if [[ "$m" == */* ]]; then echo "$1/${m%/*}"; else echo "$1"; fi
}

kit_test_edits_allowed() {  # kit_test_edits_allowed <root>: the human override, in the root or its main checkout
  # A run ignores it: the run's lead can write .agent/, so only plan.md's pinned edits open a locked test (R9).
  [[ -z "${HAWTHORNE_APPROVED:-}" ]] || return 1
  [[ -f "$1/.agent/allow-test-edits" || -f "$(kc_main "$1")/.agent/allow-test-edits" ]]
}

kit_merge_base() {  # kit_merge_base <repo> [<cfgroot>]
  local b; b=$(base_ref "$1" "${2:-$1}")
  [[ -n "$b" ]] && git -C "$1" merge-base "$b" HEAD 2>/dev/null
}
kit_base_missing_msg() {  # kit_base_missing_msg <repo> [<cfgroot>]: empty when the base resolves
  local cfg=${2:-$1}
  [[ -n "$(base_ref "$1" "$cfg")" ]] && return 0
  echo "base branch '$(base_branch "$1" "$cfg")' doesn't exist here: set BASE_BRANCH in $(kc_config_name). Until then, commits on this branch aren't seen as changes (only uncommitted files are checked) and only tests in HEAD are protected."
}

# kc_nul_paths <repo> <files 0|1> <git args...>: the paths a NUL-separated git command prints, one a line (a newline in
# a name is written \n, as hw_repo_dirty does). With files=1 an existing path that isn't a regular file (sandbox masks,
# nested repos) is dropped, tested on the real name. Returns 1 when git fails: an empty list must never mean "failed".
# git's stderr stays visible; only hw_repo_dirty's exit sentinel is copied.
kc_nul_paths() {
  local -x LC_ALL=C  # bash's read can drop a control byte after an invalid UTF-8 byte (B-145)
  local repo=$1 files=$2 p fin=""
  shift 2
  while IFS= read -r -d '' p || { fin=$p; false; }; do
    [[ "$files" == 1 && -e "$repo/$p" && ! -f "$repo/$p" ]] && continue
    printf '%s\n' "${p//$'\n'/\\n}"
  done < <(git -C "$repo" "$@"; printf 'git-exit=%s' "$?")
  [[ "$fin" == git-exit=0 ]] || return 1
}

# kc_changed_paths <repo> [-z] [--files] [<base>]: the changed paths, one a line (a newline in a name is written \n), or
# with -z as they are, each ended by a NUL. Sorted, unique: uncommitted (untracked too), plus commits not on <base> when
# one is given. A rename lists both paths, a copy only the new one. Returns 1 if git fails, and prints nothing then. The
# only reader of git's path output for a change list (K-21).
kc_changed_paths() {
  local -x LC_ALL=C  # as in kc_nul_paths
  local repo=$1 kc_cp_zero=0 files=0 base="" e p fin="" old=0
  local -a kc_cp_recs=()
  shift
  if [[ "${1:-}" == -z ]]; then kc_cp_zero=1; shift; fi
  if [[ "${1:-}" == --files ]]; then files=1; shift; fi
  base=${1:-}
  while IFS= read -r -d '' e || { fin=$e; false; }; do
    if (( old )); then
      # the record after a rename or copy is the old path: a copy's didn't change
      [[ "$old" == 2 ]] && kc_cp_recs+=("$e")
      old=0
      continue
    fi
    p=${e:3}
    [[ "${e:0:2}" == *[RC]* ]] && { [[ "${e:0:2}" == *R* ]] && old=2 || old=1; }
    [[ "$files" == 1 && -e "$repo/$p" && ! -f "$repo/$p" ]] && continue
    kc_cp_recs+=("$p")
  done < <(git -C "$repo" status --porcelain -z --untracked-files=all; printf 'status-exit=%s' "$?")
  [[ "$fin" == status-exit=0 ]] || return 1
  if [[ -n "$base" ]]; then
    fin=""
    while IFS= read -r -d '' p || { fin=$p; false; }; do
      [[ "$files" == 1 && -e "$repo/$p" && ! -f "$repo/$p" ]] && continue
      kc_cp_recs+=("$p")
    done < <(git -C "$repo" diff --name-only -z --no-renames "$base"...HEAD; printf 'diff-exit=%s' "$?")
    [[ "$fin" == diff-exit=0 ]] || return 1
  fi
  (( ${#kc_cp_recs[@]} )) || return 0
  if (( kc_cp_zero )); then printf '%s\0' "${kc_cp_recs[@]}" | sort -zu
  else printf '%s\n' "${kc_cp_recs[@]//$'\n'/\\n}" | sort -u; fi
  local -a kc_cp_ps=("${PIPESTATUS[@]}")
  (( kc_cp_ps[0] == 0 && kc_cp_ps[1] == 0 ))
}

# kc_grep_v <grep args...>: grep where no line left (exit 1) is fine, and any other failure is one.
kc_grep_v() { local r=0; LC_ALL=C grep "$@" || r=$?; (( r <= 1 )); }

# kc_print_path: the names on stdin, one a line, for a screen or a report: each byte 0x01-0x1f and 0x7f is written \xHH,
# so a name can't send the terminal an escape sequence. Only for printing: whatever matches a name reads the exact one.
kc_print_path() {
  local -x LC_ALL=C  # as in kc_nul_paths
  local kc_pp_l kc_pp_o kc_pp_c kc_pp_i
  while IFS= read -r kc_pp_l || [[ -n "$kc_pp_l" ]]; do
    if [[ "$kc_pp_l" == *[$'\x01'-$'\x1f\x7f']* ]]; then
      kc_pp_o=""
      for (( kc_pp_i = 0; kc_pp_i < ${#kc_pp_l}; kc_pp_i++ )); do
        kc_pp_c=${kc_pp_l:kc_pp_i:1}
        [[ "$kc_pp_c" != [$'\x01'-$'\x1f\x7f'] ]] || printf -v kc_pp_c '\\x%02x' "'$kc_pp_c"
        kc_pp_o+=$kc_pp_c
      done
      kc_pp_l=$kc_pp_o
    fi
    printf '%s\n' "$kc_pp_l"
  done
}

# kc_xz_names <pattern>: kc_changed_paths -z on stdin, without the names <pattern> matches, one a line with a newline
# written \n. The pattern sees the real name, as in the fingerprint, and isn't checked when there's no name.
kc_xz_names() {
  local -x LC_ALL=C
  local kc_xz_p
  IFS= read -r -d '' kc_xz_p || return 0
  kc_exclude_ok "$1" || return 1
  { printf '%s\0' "$kc_xz_p" && cat; } | kc_exclude_z "$1" \
    | while IFS= read -r -d '' kc_xz_p; do printf '%s\n' "${kc_xz_p//$'\n'/\\n}" || exit 1; done
  local -a kc_xz_ps=("${PIPESTATUS[@]}")
  (( kc_xz_ps[0] == 0 && kc_xz_ps[1] == 0 && kc_xz_ps[2] == 0 ))
}

# One repo's changed source: uncommitted, plus commits not on the base. Deleted files count; paths that exist but
# aren't regular files (sandbox masks, nested repos) don't.
kc_repo_changed() {  # kc_repo_changed <repo> <cfgroot>
  local root=$1 cfg=$2 base branch ex all
  local -a args=(--files)
  ka_val ex FINGERPRINT_EXCLUDE
  branch=$(git -C "$root" symbolic-ref --short -q HEAD || echo DETACHED)
  base=$(base_ref "$root" "$cfg")
  if [[ -n "$base" && "$branch" != "$(base_branch "$root" "$cfg")" ]]; then args+=("$base"); fi
  all=$(set -o pipefail; kc_changed_paths "$root" -z "${args[@]}" | kc_xz_names "$ex") || return 1
  [[ -z "$all" ]] || printf '%s\n' "$all" | sort -u
}
# kit_changed_source <root> [<cfgroot>]: given a workspace root alone, each repo's files prefixed with its path; given
# one repo (and its <cfgroot>, in a workspace), that repo's files unprefixed.
kit_changed_source() {
  local root=$1 marker r n f out kc_cs_repos kc_cs_all=""
  ka_val marker ENABLE_MARKER
  if kc_multi && [[ -z "${2:-}" && -f "$root/$marker" ]]; then
    # Captured first: a process substitution would hide a failed list, and the gate passes an empty one.
    kc_cs_repos=$(kc_repos "$root") || return 1
    while IFS= LC_ALL=C read -r r; do
      [[ -n "$r" ]] || continue
      n=$(kc_repo_name "$r" "$root")
      out=$(kc_repo_changed "$r" "$root") || return 1
      # A loop whose here-string bash can't create never runs: unchecked, that reads as "nothing changed".
      while IFS= LC_ALL=C read -r f; do [[ -z "$f" ]] || kc_cs_all+="$n/$f"$'\n'; done <<<"$out" || return 1
    done <<<"$kc_cs_repos" || return 1
    printf '%s' "$kc_cs_all"
    return 0
  fi
  kc_repo_changed "$root" "${2:-$root}"
}

# kit_scope_fingerprint <dir>: the fingerprint of the checkout <dir> is in. A workspace worktree is one repo, so its
# own files only; a repo or a workspace is kit_fingerprint's.
kit_scope_fingerprint() {
  kit_scope "$1" || return 1
  if [[ "$KS_KIND" == ws-worktree ]]; then kc_repo_fingerprint "$KS_ROOT"; else kit_fingerprint "$KS_ROOT"; fi
}

# The verify stamp: <KS_ROOT>/<VERIFY_STAMP>, holding the fingerprint and a newline. With VERIFY_STAMP empty there is no
# stamp: kit_stamp_file prints nothing, and write and ok return 1 without touching anything.
KIT_HEX64='^[0123456789abcdef]{64}$'
kit_stamp_file() {  # kit_stamp_file <dir>
  local s; ka_val s VERIFY_STAMP
  [[ -n "$s" ]] || return 1
  kit_scope "$1" || return 1
  echo "$KS_ROOT/$s"
}
kit_stamp_write() {  # kit_stamp_write <dir>
  local stamp fp tmp
  [[ "${AV_KIT_MODE:-}" != 1 ]] || return 1  # a kit verify mode never writes a stamp (core-verify-kit R5)
  stamp=$(kit_stamp_file "$1") || return 1
  # No fingerprint prints nothing and exits 1; the hex check also keeps an empty one out of the stamp.
  fp=$(kit_scope_fingerprint "$1")
  [[ "$fp" =~ $KIT_HEX64 ]] || return 1
  mkdir -p "${stamp%/*}" 2>/dev/null || return 1
  tmp="$stamp.tmp.$$"
  { printf '%s\n' "$fp" > "$tmp" && mv -f "$tmp" "$stamp"; } 2>/dev/null || { rm -f "$tmp"; return 1; }
  KIT_STAMP_FP=$fp  # what verify prints: the value computed here, never a re-read of the stamp file
}
kit_stamp_ok() {  # kit_stamp_ok <dir>: the stamp holds exactly this checkout's fingerprint
  local stamp fp lines=() t
  ka_val t VERIFY_STAMP_TRUSTED
  if [[ -n "$t" ]]; then stamp=$(kit_trusted_stamp_file "$1") || return 1
  else stamp=$(kit_stamp_file "$1") || return 1; fi
  { mapfile -t lines < "$stamp"; } 2>/dev/null || return 1
  (( ${#lines[@]} == 1 )) && [[ "${lines[0]}" =~ $KIT_HEX64 ]] || return 1
  fp=$(kit_scope_fingerprint "$1")
  [[ "$fp" =~ $KIT_HEX64 && "$fp" == "${lines[0]}" ]]
}

# The trusted stamp: <VERIFY_STAMP_TRUSTED>/<sha256 of KS_ROOT's bytes, no newline>, holding the fingerprint and a
# newline. Only hooks/kit-record-verify.sh writes it. With the key empty, or the kit off for <dir>, both return 1.
kit_trusted_stamp_file() {  # kit_trusted_stamp_file <dir>: the path, ~ expanded
  local t h
  ka_val t VERIFY_STAMP_TRUSTED
  [[ -n "$t" ]] || return 1
  kit_scope "$1" || return 1
  if [[ "$t" == \~ || "$t" == \~/* ]]; then t="$HOME${t#\~}"; fi
  [[ "$t" == /* && "$t/" != */./* && "$t/" != */../* ]] || return 1
  h=$(printf '%s' "$KS_ROOT" | sha256sum) || return 1
  h=${h%% *}
  [[ "$h" =~ $KIT_HEX64 ]] || return 1
  echo "${t%/}/$h"
}
kit_trusted_stamp_write() {  # kit_trusted_stamp_write <dir>: as kit_stamp_write, into that file; the directory is 0700
  local f fp tmp d
  [[ "${AV_KIT_MODE:-}" != 1 ]] || return 1  # a kit verify mode never writes a stamp (core-verify-kit R5)
  f=$(kit_trusted_stamp_file "$1") || return 1
  if (( $# >= 2 )); then fp=$2; else fp=$(kit_scope_fingerprint "$1"); fi
  [[ "$fp" =~ $KIT_HEX64 ]] || return 1
  d=${f%/*}
  [[ -d "$d" ]] || { mkdir -p "${d%/*}" && mkdir -m 700 "$d"; } 2>/dev/null || [[ -d "$d" ]] || return 1
  tmp="$f.tmp.$$"
  { printf '%s\n' "$fp" > "$tmp" && mv -f "$tmp" "$f"; } 2>/dev/null || { rm -f "$tmp"; return 1; }
}

# The files that apply to <dir>, in design.md's order, once each, only the ones that exist, into KIT_POLICY_FILES:
# <r>/<C>/<name> <m>/<C>/<name> <W>/<C>/<name> <r>/.agent/<name> <m>/.agent/<name> <W>/.agent/<name> ~/.config/<KIT_NAME>/<name>
# (r the repo of <dir>, m its main checkout, W the workspace root in workspace mode, C the directory of ENABLE_MARKER).
# kit__policy_found <dir> <name> puts those files in KIT_POLICY_FOUND. kit__policy_files asks kc_trust about each
# (deny for deny-commands, allow otherwise) and puts the KC_READ paths in KIT_POLICY_FILES: a deny file's live copy and,
# on exit 0, its approved copy (R8); an allow file's approved copy in its place. A refusal goes in KIT_POLICY_BAD,
# which kr__policy adds to KR_BAD, so the shell guard refuses every command (R6).
kit__policy_found() {  # kit__policy_found <dir> <name>
  local dir=$1 name=$2 r="" m="" w="" c marker kn f p
  KIT_POLICY_FOUND=()
  ka_val marker ENABLE_MARKER; ka_val kn KIT_NAME
  c=""; [[ "$marker" == */* ]] && c=${marker%/*}
  if r=$(repo_root "$dir"); then m=$(main_root "$r"); else r=""; fi
  if kc_multi; then
    w=$(kc_find_root "$dir") || { [[ -n "$m" ]] && w=$(kc_find_root "$m"); } || w=""
  fi
  for p in "${c:+$c/}" ".agent/"; do
    for f in "$r" "$m" "$w"; do
      [[ -n "$f" ]] || continue
      f="$f/$p$name"
      [[ -f "$f" && " ${KIT_POLICY_FOUND[*]-} " != *" $f "* ]] && KIT_POLICY_FOUND+=("$f")
    done
  done
  f="$HOME/.config/$kn/$name"
  [[ -f "$f" && " ${KIT_POLICY_FOUND[*]-} " != *" $f "* ]] && KIT_POLICY_FOUND+=("$f")
  return 0
}
declare -gA KIT_POLICY_SRC=()
kit__policy_files() {  # kit__policy_files <dir> <name>
  local f p kn role=allow
  [[ "$2" == deny-commands ]] && role=deny
  KIT_POLICY_FILES=(); KIT_POLICY_BAD=(); KIT_POLICY_SRC=()
  ka_val kn KIT_NAME
  kit__policy_found "$1" "$2"
  for f in ${KIT_POLICY_FOUND[@]+"${KIT_POLICY_FOUND[@]}"}; do
    if ! kc_trust "$f" "$role"; then KIT_POLICY_BAD+=("$KC_TRUST_WHY"); continue; fi
    while IFS= read -r p; do
      [[ -n "$p" ]] || continue
      # KIT_POLICY_SRC[<path read>] is the live file the path stands for, so the shell guard scopes an approved copy
      # exactly as it scopes the live file (a copy kept outside ~/.config/<KIT_NAME>/ must not narrow a global line).
      # A copy two live files share keeps the global one.
      if [[ " ${KIT_POLICY_FILES[*]-} " != *" $p "* ]]; then KIT_POLICY_FILES+=("$p"); KIT_POLICY_SRC["$p"]=$f
      elif [[ "$f" == "$HOME/.config/$kn/"* ]]; then KIT_POLICY_SRC["$p"]=$f; fi
    done <<<"$KC_READ"
  done
  return 0
}
kit_policy_files() {  # kit_policy_files <dir> <deny-commands|allow-commands>: one absolute path a line
  local f   # returns 2, naming each refused file on stderr, when kit_config_file refused one (KIT_POLICY_BAD)
  kit__policy_files "$1" "$2"
  for f in ${KIT_POLICY_FILES[@]+"${KIT_POLICY_FILES[@]}"}; do printf '%s\n' "$f"; done
  (( ${#KIT_POLICY_BAD[@]} == 0 )) && return 0
  for f in "${KIT_POLICY_BAD[@]}"; do printf '%s\n' "$f" >&2; done
  return 2
}

# kit_repo_prefix <root> <cfgroot>: sets KIT_RPFX to where <root>'s main checkout sits below <cfgroot> ("" when it
# isn't below it, or they are the same). A linked worktree's .git file names the main checkout (a relative gitdir is
# taken from the worktree root). When the two paths differ only by a symlink, both are compared in their physical form
# (a cd -P each, only on a mismatch, so the common path stays subshell-free).
kit_repo_prefix() {
  local root=$1 cfg=$2 m=$1 gd="" pc pm
  KIT_RPFX=""
  [[ -n "$cfg" && "$cfg" != "$root" ]] || return 0
  if [[ -f "$root/.git" ]]; then
    read -r _ gd < "$root/.git" 2>/dev/null || gd=""
    if [[ "$gd" == */.git/worktrees/* ]]; then
      [[ "$gd" == /* ]] || gd="$root/$gd"
      m=${gd%%/.git/worktrees/*}
      if [[ "$m" == *..* ]]; then m=$(cd -P "$m" 2>/dev/null && pwd) || m=""; fi
    fi
  fi
  if [[ "$m" == "$cfg"/* ]]; then KIT_RPFX=${m#"$cfg"/}; return 0; fi
  [[ -n "$m" ]] || return 0
  pc=$(cd -P "$cfg" 2>/dev/null && pwd) || return 0
  pm=$(cd -P "$m" 2>/dev/null && pwd) || return 0
  [[ "$pm" == "$pc"/* ]] && KIT_RPFX=${pm#"$pc"/}
  return 0
}

# kit_vendored_forms <root> <cfgroot> [<values>...]: each VENDORED_PATHS value as given, and, when <root> sits below
# <cfgroot>, the repo-relative form of a workspace-relative value (D-10, D-13). Trailing slashes dropped.
kit_vendored_forms() {
  local root=$1 cfg=$2 v; shift 2
  (( $# )) || return 0
  kit_repo_prefix "$root" "$cfg"
  for v in "$@"; do
    v=${v%/}; [[ -n "$v" ]] || continue
    printf '%s\n' "$v"
    if [[ -n "$KIT_RPFX" && "$v" == "$KIT_RPFX"/* ]]; then printf '%s\n' "${v#"$KIT_RPFX"/}"; fi
  done
}

# kit_vendored_whole <root> <cfgroot> [<values>...]: 0 when a value names the whole repo <root> (or its main checkout)
# or a directory above it, below <cfgroot>: nothing in that repo is the kit's to scan (D-10, D-13).
kit_vendored_whole() {
  local root=$1 cfg=$2 v; shift 2
  (( $# )) || return 1
  kit_repo_prefix "$root" "$cfg"
  [[ -n "$KIT_RPFX" ]] || return 1
  for v in "$@"; do
    v=${v%/}; [[ -n "$v" ]] || continue
    [[ "$KIT_RPFX" == "$v" || "$KIT_RPFX" == "$v"/* ]] && return 0
  done
  return 1
}

# kit_vendored_in <root> <rel> <cfgroot> [<values>...]: 0 when <rel> equals, or is inside, a value, matched against the
# raw path, the repo-relative path and the workspace-relative path (D-10 C, D-13). A workspace root finds the repo
# of <rel> by walking up to a .git; a repo or worktree below <cfgroot> adds its prefix. No subshell.
kit_vendored_in() {
  local root=$1 rel=$2 cfg=$3 p f d w="" r=""; shift 3
  (( $# )) || return 1
  kit_repo_prefix "$root" "$cfg"
  [[ -z "$KIT_RPFX" ]] || w="$KIT_RPFX/$rel"
  if [[ "$root" == "$cfg" ]] && { [[ ! -e "$root/.git" ]] || { declare -F kc_multi >/dev/null && kc_multi; }; }; then   # kc_multi only where common.sh is loaded
    d="$root/$rel"
    while d=${d%/*}; [[ "$d" == "$root"/* ]]; do
      if [[ -e "$d/.git" ]]; then r=${rel#"${d#"$root"/}"/}; break; fi
    done
  fi
  for p in "$@"; do
    p=${p%/}; [[ -n "$p" ]] || continue
    for f in "$rel" "$w" "$r"; do
      [[ -n "$f" ]] || continue
      [[ "$f" == "$p" || "$f" == "$p"/* ]] && return 0
    done
  done
  return 1
}

# kit_vendored <root> <rel> [<cfgroot>]: 0 when <rel> is a VENDORED_PATHS path or inside one (R22). 2 when the config
# can't be read (kit_config_file refused it): the caller refuses.
kit_vendored() {
  local v; local -a vs
  v=$(cfg_get "${3:-$1}" VENDORED_PATHS) || return 2
  read -ra vs <<<"$v"
  kit_vendored_in "$1" "$2" "${3:-${AV_WS_ROOT:-${AV_CFG_ROOT:-$1}}}" ${vs[@]+"${vs[@]}"}
}

# kit_test_globs_for <root>: when the kit defines kit_test_globs, asks it once per root per process (R16) and caches
# the globs it printed in KC_TGLOBS[<root>], one a line: trailing space dropped, blank and # lines skipped. Exit 3
# adds nothing (R18). Any other nonzero exit, or a crash, leaves no globs and sets KC_TGLOBS_BAD[<root>] to why
# (R19), and returns 2. With the function undefined nothing is called, and it returns 0 (R20).
declare -gA KC_TGLOBS=() KC_TGLOBS_BAD=()
kit_test_globs_for() {
  local root=$1 out rc l list=""
  ka_has kit_test_globs || return 0
  if [[ -z "${KC_TGLOBS[$root]+set}" ]]; then
    out=$(ka_call kit_test_globs "$root" 2>/dev/null); rc=$?
    case "$rc" in
      0) while IFS= read -r l; do
           l=${l%"${l##*[![:space:]]}"}
           [[ "$l" =~ ^[[:space:]]*(#|$) ]] && continue
           list+=$l$'\n'
         done <<<"$out" ;;
      3) ;;
      *) if (( rc > 128 )); then KC_TGLOBS_BAD[$root]="kit_test_globs crashed (exit $rc) for $root"
         elif (( rc == 99 )); then KC_TGLOBS_BAD[$root]="kit_test_globs exited 99 for $root: the kit's adapter.sh failed to load"
         else KC_TGLOBS_BAD[$root]="kit_test_globs exited $rc for $root, which isn't 0 or 3"; fi
         KC_TGLOBS_BAD[$root]+=": every file under it counts as a protected test until it's fixed" ;;
    esac
    KC_TGLOBS[$root]=$list
  fi
  [[ -z "${KC_TGLOBS_BAD[$root]+set}" ]] || return 2
}

# kit_protected_test <root> <rel> [<cfgroot>]: 0 when <rel> is a protected test (R21). A PROTECTED_TESTS config value
# (globs, space-separated) replaces the built-in and the kit's globs. Needs lib/kit-rules.sh; without it nothing can
# be told apart, so every file counts as protected. So does every file when the config can't be read (a refusal).
# The globs kit_test_globs <root> prints are then added to whichever set is in force; they only ever add (R17). When
# it crashes or exits other than 0 or 3, every file under <root> is protected (KC_TGLOBS_BAD[<root>] says why).
kit_protected_test() {
  local rel=$2 pt g e; local -a gs gw
  pt=$(cfg_get "${3:-$1}" PROTECTED_TESTS) || return 0
  if [[ -n "$pt" ]]; then
    read -ra gs <<<"$pt"
  else
    declare -F kr_test_globs >/dev/null || return 0
    kr_test_globs
    gs=(); for e in "${KR_TEST_GLOBS[@]}"; do read -ra gw <<<"$e"; gs+=("${gw[@]}"); done
  fi
  kit_test_globs_for "$1" || return 0
  while IFS= read -r g; do [[ -z "$g" ]] || gs+=("$g"); done <<<"${KC_TGLOBS[$1]-}"
  # shellcheck disable=SC2053  # unquoted on purpose: a glob match, across / as case does
  for g in "${gs[@]}"; do [[ "$rel" == $g ]] && return 0; done
  return 1
}
