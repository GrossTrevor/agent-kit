#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and stubs: nothing may expand here
# The change list and the fingerprint apply FINGERPRINT_EXCLUDE to the same names, and git's paths are read in the C
# locale (core-0-9-0-gate T2, B-161, B-145). Every case runs on scratch copies of the mock kits (web, workspace), through
# the library functions and the Stop hook.
#   - R7: a name with a newline is matched as it is: x-a.b$ and x-a[^z]b$ leave it out of both, x-a..b$ out of neither,
#     and the gate asks for verify there. Both go through the same grep call, NUL-separated. An exclude that fails or is
#     killed, whatever it printed first, gives no change list (exit 1, nothing printed), and the Stop hook refuses.
#   - [PROPERTY] R8: generated patterns and names: a changed file is listed exactly when an edit to it moves the
#     fingerprint, and exactly when grep doesn't match its real name.
#   - [PROPERTY] R9: for names without a newline the output, the exit and whether stderr says anything are 0.8.3's, whose
#     functions are embedded below and put back into a copy of lib/. In a UTF-8 locale only for names without B-145's
#     trigger (an invalid UTF-8 byte, then a control byte), which 0.8.3 listed one byte short.
#   - R10: those names are listed whole in a UTF-8 locale: untracked, committed and deleted.
#   - kc_changed_paths -z: the real names, each ended by a NUL, sorted by byte, each once; nothing when git fails.
#   - R11: the caller's LC_ALL, its locale and its shell options are as they were, after a success and after a failure.
#   - R14: kit_changed_source calls kc_repo_changed <repo> <cfgroot>.
# Faults are injected with a grep or sort stub on PATH, so the exclude must stay a grep call that PATH finds.
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP DIFF_CMD \
  RISK_PATHS VENDORED_PATHS AV_KIT_MODE KIT_DIR CORE_HOME LC_CTYPE LANG GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE \
  GIT_CONFIG_GLOBAL HAWTHORNE_RUN WORKSPACE_REPOS MOCK_CALL_LOG
cd "$WORK" || exit 2
SEED=${SEED:-20261222}
echo "# seed $SEED"
bail() { echo "test-changed-exclude-0-9-0: $*" >&2; exit 2; }

# This script compares bytes; only the code under test runs in another locale (LOC).
locales=$(locale -a 2>/dev/null || true)
UTF=$(grep -iE -m1 '^en_US\.utf-?8$' <<<"$locales" || grep -iE -m1 '^C\.utf-?8$' <<<"$locales" || true)
export LC_ALL=C
LOC=C LOCS=(C)
if [[ -n "$UTF" ]]; then LOCS+=("$UTF"); else echo "# no UTF-8 locale here: the UTF-8 cases are NOT RUN"; fi
ACC=$'\xc3\xa9'  # e acute, UTF-8
RAW=1
if ! (mkdir "$WORK/a"$'\xff') 2>/dev/null; then
  echo "# this file system refuses a name that isn't UTF-8: those cases are NOT RUN"; RAW=""
fi

# ---- 0.8.3's functions, from its lib/kit-common.sh, put back into a copy of lib/ ---------------------------------------
OLD="$WORK/core-0-8-3"
if ! { mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/"; }; then bail "can't copy lib/"; fi
[[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$OLD/"
cat > "$WORK/old-text.sh" <<'OLDTEXT'
kc_nul_paths() {
  local repo=$1 files=$2 p fin=""
  shift 2
  while IFS= read -r -d '' p || { fin=$p; false; }; do
    [[ "$files" == 1 && -e "$repo/$p" && ! -f "$repo/$p" ]] && continue
    printf '%s\n' "${p//$'\n'/\\n}"
  done < <(git -C "$repo" "$@"; printf 'git-exit=%s' "$?")
  [[ "$fin" == git-exit=0 ]] || return 1
}
kc_changed_paths() {
  local repo=$1 files=0 base="" e p fin="" old=0 out="" d
  shift
  if [[ "${1:-}" == --files ]]; then files=1; shift; fi
  base=${1:-}
  while IFS= read -r -d '' e || { fin=$e; false; }; do
    if (( old )); then
      # the record after a rename or copy is the old path: a copy's didn't change
      [[ "$old" == 2 ]] && out+=${e//$'\n'/\\n}$'\n'
      old=0
      continue
    fi
    p=${e:3}
    [[ "${e:0:2}" == *[RC]* ]] && { [[ "${e:0:2}" == *R* ]] && old=2 || old=1; }
    [[ "$files" == 1 && -e "$repo/$p" && ! -f "$repo/$p" ]] && continue
    out+=${p//$'\n'/\\n}$'\n'
  done < <(git -C "$repo" status --porcelain -z --untracked-files=all; printf 'status-exit=%s' "$?")
  [[ "$fin" == status-exit=0 ]] || return 1
  if [[ -n "$base" ]]; then
    d=$(kc_nul_paths "$repo" "$files" diff --name-only -z --no-renames "$base"...HEAD) || return 1
    [[ -z "$d" ]] || out+=$d$'\n'
  fi
  [[ -z "$out" ]] || printf '%s' "$out" | LC_ALL=C sort -u
}
kc_grep_v() { local r=0; LC_ALL=C grep "$@" || r=$?; (( r <= 1 )); }
kc_repo_changed() {  # kc_repo_changed <repo> <cfgroot>
  local root=$1 cfg=$2 base branch ex all
  local -a args=(--files)
  ka_val ex FINGERPRINT_EXCLUDE
  branch=$(git -C "$root" symbolic-ref --short -q HEAD || echo DETACHED)
  base=$(base_ref "$root" "$cfg")
  if [[ -n "$base" && "$branch" != "$(base_branch "$root" "$cfg")" ]]; then args+=("$base"); fi
  all=$(kc_changed_paths "$root" "${args[@]}") || return 1
  [[ -n "$all" ]] || return 0
  kc_exclude_ok "$ex" || return 1
  all=$(kc_grep_v -Ev -e "$ex" <<<"$all") || return 1
  [[ -z "$all" ]] || printf '%s\n' "$all" | sort -u
}
kit_changed_source() {
  local root=$1 marker r n f out
  ka_val marker ENABLE_MARKER
  if kc_multi && [[ -z "${2:-}" && -f "$root/$marker" ]]; then
    while IFS= read -r r; do
      n=$(kc_repo_name "$r" "$root")
      out=$(kc_repo_changed "$r" "$root") || return 1
      while IFS= read -r f; do [[ -z "$f" ]] || printf '%s/%s\n' "$n" "$f"; done <<<"$out"
    done < <(kc_repos "$root")
    return 0
  fi
  kc_repo_changed "$root" "${2:-$root}"
}
OLDTEXT
{ printf '\n'; cat "$WORK/old-text.sh"; } >> "$OLD/lib/kit-common.sh" || bail "can't write the copy"
for f in kc_nul_paths kc_changed_paths kc_grep_v kc_repo_changed kit_changed_source; do
  want=$(bash -c '. "$1" && declare -f "$2"' _ "$WORK/old-text.sh" "$f")
  got=$(bash -c '. "$1" && declare -f "$2"' _ "$OLD/lib/kit-common.sh" "$f")
  [[ -n "$want" && "$got" == "$want" ]] || bail "the copy doesn't run 0.8.3's $f"
done

# ---- Kits ----------------------------------------------------------------------------------------------------------------
A=""
kit() {  # kit <web|workspace> <name> [<adapter line>...]: A, the adapter of a copy of that mock's kit, with a stamp
  local m=$1 d="$WORK/kits/$1-$2/kit"; shift 2
  A="$d/adapter.conf"
  [[ -d "$d" ]] || { mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit/." "$d/"; } || bail "can't copy the $m kit"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
    "$CORE/tests/mocks/$m/kit/adapter.conf" > "$A" || bail "can't write the $m adapter"
  printf '%s\n' VERIFY_STAMP=.agent/verify-stamp "$@" >> "$A"
}

# ---- Trees ---------------------------------------------------------------------------------------------------------------
TOP="" UNIQ=0 REPOS=() PFX=()
put() {  # put <file>: content no other file has, and new each time
  UNIQ=$((UNIQ + 1)); [[ -d "${1%/*}" ]] || mkdir -p "${1%/*}"
  printf 'synthetic line %d\n' "$UNIQ" > "$1" || bail "write $1"
}
g() { git -C "$@" >/dev/null 2>&1 || bail "git -C $*"; }
TPL="$WORK/tpl"; new_git "$TPL"; rm -rf "$TPL/.git/hooks"; mkdir "$TPL/.kit"
printf 'BASE_BRANCH=main\n' > "$TPL/.kit/mock.conf"; printf '/.agent/\n' > "$TPL/.gitignore"
g "$TPL" add -A; g "$TPL" commit -m base
# tree <web|workspace> <name>: TOP, with REPOS (clean, on main) and PFX, what a repo's paths start with in the list
tree() {
  local r; TOP="$WORK/trees/$1-$2"
  [[ ! -e "$TOP" ]] || bail "$TOP is there already"
  if [[ "$1" == web ]]; then REPOS=("$TOP") PFX=("")
  else
    REPOS=("$TOP/src/a" "$TOP/src/b") PFX=(src/a/ src/b/)
    mkdir -p "$TOP/.wskit" "$TOP/src"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf" || bail "$TOP"
  fi
  for r in "${REPOS[@]}"; do mkdir -p "${r%/*}"; cp -R "$TPL" "$r" || bail "can't make the repo $r"; done
}
# fill <repo> <kinds> <name>...: the names changed on the branch feat, each in the next of the kinds
fill() {
  local r=$1 i n k phase; local -a ks=() ns; read -ra ks <<<"$2"; shift 2; ns=("$@")
  for phase in base feat local; do
    [[ "$phase" != feat ]] || g "$r" switch -c feat
    for i in "${!ns[@]}"; do
      n="$r/${ns[i]}"; k=${ks[i % ${#ks[@]}]}
      case "$phase:$k" in
        base:modified | base:deleted | base:com-del | base:staged-del | base:renamed) put "$n" ;;
        feat:committed | feat:both | local:both | local:untracked | local:modified) put "$n" ;;
        feat:com-del | local:deleted) rm -- "$n" || bail "rm $n" ;;
        local:staged) put "$n"; g "$r" --literal-pathspecs add -- "./${ns[i]}" ;;
        local:staged-del) g "$r" --literal-pathspecs rm -- "./${ns[i]}" ;;
        local:renamed) g "$r" mv -- "./${ns[i]}" "./${ns[i]}.mv" ;;
      esac
    done
    [[ "$phase" == local ]] || { g "$r" add -A; g "$r" commit --allow-empty -m "$phase"; }
  done
}

# ---- Running the code under test ------------------------------------------------------------------------------------------
LOAD='. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99'
printf '%s\n' 'set -uo pipefail' "$LOAD" 'declare -F "$2" >/dev/null || exit 98' 'eval "$INJ" || exit 97' 'shift; "$@"' > "$WORK/call.sh"
C=$CORE INJ=""
XP=""  # a directory of stubs, first on PATH
lib() {  # lib <function> <args...>: as a hook loads the libraries; stdout in $WORK/o and $out, stderr in $WORK/e, exit in $rc
  env ${XP:+"PATH=$XP:$PATH"} LC_ALL="$LOC" KIT_ADAPTER="$A" INJ="$INJ" bash "$WORK/call.sh" "$C" "$@" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  { out=$(<"$WORK/o"); } 2>/dev/null
  if (( SHOW )); then printf '\n$ %s (%s): exit %s\n%s\n%s\n' "$*" "$LOC" "$rc" "$out" "$(<"$WORK/e")"; fi
  (( rc < 97 || rc > 99 )) || bail "call.sh couldn't run $1 (exit $rc): $(<"$WORK/e")"
}
gate() {  # the Stop hook at $TOP; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  out=$(cd "$TOP" && env ${XP:+"PATH=$XP:$PATH"} LC_ALL="$LOC" KIT_ADAPTER="$A" "$CORE/hooks/kit-require-verify.sh" 2>&1 >/dev/null <<<"$p"); rc=$?
  if (( SHOW )); then printf '\n$ Stop in %s: exit %s\n%s\n' "$TOP" "$rc" "$out"; fi
}
esc() { ESC=${1//$'\n'/\\n}; }  # esc <name>: ESC, the name as a list prints it
same() {  # same <case> <file> <file wanted>: byte for byte
  if cmp -s "$2" "$3"; then ok; else out="got:"$'\n'"$(od -c "$2" | head -n 12)"$'\n'"wanted:"$'\n'"$(od -c "$3" | head -n 12)"; bad "$1"; fi
}
lists() {  # lists <case> <name>...: the last call succeeded, and printed those names, sorted by byte, and nothing else
  local w=$1 n; shift
  code "$w: exits 0" 0
  for n in "$@"; do esc "$n"; printf '%s\n' "$ESC"; done | sort -u > "$WORK/want"
  sort "$WORK/o" > "$WORK/got"; same "$w: the names" "$WORK/got" "$WORK/want"
}
silent() {  # silent <case>: the last call exited 1 with nothing on stdout
  code "$1: exits 1" 1; if [[ ! -s "$WORK/o" ]]; then ok; else bad "$1: prints nothing"; fi
}
judge() {  # judge <case> <list>: one check, with the cases that failed it
  out="seed $SEED:"$'\n'"$2"; if [[ -z "$2" ]]; then ok; else bad "$1"; fi
}
fp() { lib kit_fingerprint "$TOP"; [[ "$rc" == 0 && "$out" =~ ^[0-9a-f]{64}$ ]] || bail "no fingerprint for $TOP"; }

# ==== R7: a newline in a name, and the pattern =============================================================================
NL=$'x-a\nb'
# <pattern>|<listed>|<name>: the name's nearest neighbours are the literal \n and a tab
while IFS='|' read -r ex listed what; do
  case $what in newline) name=$NL ;; literal) name='x-a\nb' ;; tab) name=$'x-a\tb' ;; esac
  for m in web workspace; do
    kit "$m" "r7-${ex//[^a-z.]/_}" "FINGERPRINT_EXCLUDE=$ex"
    tree "$m" "r7-${ex//[^a-z.]/_}-$what"; r=${REPOS[-1]}; put "$r/$name"
    for LOC in "${LOCS[@]}"; do
      l="R7 $m, $LOC, $ex, a $what in the name"
      lib kit_changed_source "$TOP"
      if (( listed )); then lists "$l, listed" "${PFX[-1]}$name"; else lists "$l, left out"; fi
      lib kit_changed_source "$r" "$TOP"
      if (( listed )); then lists "$l, one repo, listed" "$name"; else lists "$l, one repo, left out"; fi
      fp; was=$out; put "$r/$name"; fp
      if (( listed )); then want=moves; else want=stays; fi
      if [[ "$out" == "$was" ]]; then got=stays; else got=moves; fi
      eq "$l: after an edit the fingerprint" "$got" "$want"
      rm -rf "$TOP/.agent"; gate
      if (( listed )); then
        code "$l: unverified work blocks the stop" 2; has "$l: the gate says so" '^Source changed since the last passing '
        lib kit_stamp_write "$TOP"; code "$l: the stamp is written" 0; gate; code "$l: the stamped tree passes" 0
        put "$r/$name"; gate; code "$l: an edit after the stamp blocks the stop" 2
      else code "$l: the stop passes, as no source changed" 0; fi
    done
    LOC=C
  done
done <<'EOF'
x-a.b$|0|newline
x-a..b$|1|newline
x-a[^z]b$|0|newline
x-a.b$|1|literal
x-a..b$|0|literal
x-a.b$|0|tab
x-a..b$|1|tab
EOF

# ==== R7: the exclude stage ================================================================================================
REAL_GREP=$(command -v grep) REAL_SORT=$(command -v sort); STUBS="$WORK/stubs" SORTS="$WORK/sorts"
export REAL_GREP REAL_SORT FAULT="" MARK="$WORK/mark"; mkdir "$STUBS" "$SORTS"
# Only the calls that apply the pattern (it holds zz-marker): kc_exclude_ok's check of it has no -v.
cat > "$STUBS/grep" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" != *zz-marker* || "$1" != -*v* ]]; then exec "$REAL_GREP" "$@"; fi
printf '%s\n' "$*" >> "$MARK"
case $FAULT in
  "") exec "$REAL_GREP" "$@" ;;
  *part*) "$REAL_GREP" "$@" | head -c 9 ;;
  *all*) "$REAL_GREP" "$@" ;;
esac
case $FAULT in *killed) kill -KILL "$$" ;; *) exit "${FAULT##* }" ;; esac
EOF
cat > "$SORTS/sort" <<'EOF'
#!/usr/bin/env bash
echo sort >> "$MARK"
case $FAULT in *all*) "$REAL_SORT" "$@" ;; esac
case $FAULT in *killed) kill -KILL "$$" ;; *) exit "${FAULT##* }" ;; esac
EOF
chmod +x "$STUBS/grep" "$SORTS/sort"
hit() { if [[ -s "$MARK" ]]; then ok; else out="(no call)"; bad "$1: the stub was asked"; fi; }
for m in web workspace; do
  kit "$m" fault 'FINGERPRINT_EXCLUDE=zz-marker$'
  tree "$m" fault; r=${REPOS[-1]}; put "$r/one.ts"; put "$r/two.ts"; put "$r/three zz-marker"
  want=("${PFX[-1]}one.ts" "${PFX[-1]}two.ts")
  XP=$STUBS FAULT=""
  : > "$MARK"; lib kit_changed_source "$TOP"; lists "R7 $m, the stub without a fault, control" "${want[@]}"; sort -u "$MARK" > "$WORK/list-call"
  : > "$MARK"; fp; sort -u "$MARK" > "$WORK/fp-call"
  same "R7 $m: the list and the fingerprint make the same grep call" "$WORK/list-call" "$WORK/fp-call"
  out=$(<"$WORK/list-call"); has "R7 $m: that call reads NUL-separated names" '^-[a-zA-Z]*z'
  gate; code "R7 $m, the stub without a fault: the gate blocks" 2; hasnt "R7 $m, the stub without a fault: the gate can run" "can't run"
  for FAULT in "nothing, exit 2" "part, exit 2" "all, exit 2" "all, exit 127" "nothing, killed" "part, killed" "all, killed"; do
    l="R7 $m, the exclude prints $FAULT"; [[ "$FAULT" != *" exit "* ]] || FAULT=${FAULT/exit /}
    : > "$MARK"; lib kit_changed_source "$TOP"; silent "$l: no change list"; hit "$l"
    INJ='set +o pipefail'; lib kit_changed_source "$TOP"; silent "$l, a caller without pipefail: no change list"; INJ=""
    lib kc_repo_changed "$r" "$TOP"; silent "$l: kc_repo_changed"
    lib kit_fingerprint "$TOP"; silent "$l: no fingerprint"
    gate; code "$l: the Stop hook refuses" 2; has "$l: and says why" "can't run: it couldn't list the changed source"
  done
  XP=$SORTS
  for FAULT in "nothing, 2" "all, 2" "nothing, killed" "all, killed"; do
    l="$m, sort prints $FAULT"; : > "$MARK"
    lib kit_changed_source "$TOP"; silent "$l: no change list"; hit "$l"
    INJ='set +o pipefail'; lib kit_changed_source "$TOP"; silent "$l, a caller without pipefail: no change list"; INJ=""
    for args in "" -z "--files main" "-z --files main"; do
      read -ra av <<<"$args"; lib kc_changed_paths "$r" ${av[@]+"${av[@]}"}
      if (( rc != 0 )); then ok; else bad "$l: kc_changed_paths $args fails (exit 0)"; fi
    done
    gate; code "$l: the Stop hook refuses" 2; has "$l: and says why" "can't run: it couldn't list the changed source"
  done
  XP="" FAULT=""
  # Nothing left is no failure; a refused pattern is one, but only once there's a name to match (0.8.3's R4).
  kit "$m" everything 'FINGERPRINT_EXCLUDE=.'; lib kit_changed_source "$TOP"; lists "$m: every changed file left out"
  gate; code "$m: every changed file left out: the stop passes" 0
  for ex in 'a*' '('; do
    kit "$m" refused "FINGERPRINT_EXCLUDE=$ex"
    lib kit_changed_source "$TOP"; silent "$m, the refused pattern $ex, with a change"
    if [[ -s "$WORK/e" ]]; then ok; else bad "$m, the refused pattern $ex: the reason is on stderr"; fi
    gate; code "$m, the refused pattern $ex: the Stop hook refuses" 2
  done
done
for m in web workspace; do
  kit "$m" refused 'FINGERPRINT_EXCLUDE=a*'; tree "$m" refused-clean
  lib kit_changed_source "$TOP"; lists "$m, a refused pattern with nothing changed"
done

# ==== kc_changed_paths -z =====================================================================================================
kit web plain; tree web zform; r=$TOP
ZN=(b.js B.js 'a b' $'a\nb' $'a\tb' "caf$ACC" ' ' -y '->' '\n' 'q"q' f10.js f1.js 'd/e f' $'\n' $'t\n'); [[ -z "$RAW" ]] || ZN+=($'d\xe9\x01\x01.ts' $'z\xff')
fill "$r" "untracked committed both modified deleted com-del staged staged-del" "${ZN[@]}"
UNC=() ALL=()  # what each kind shows without a base and with one
for i in "${!ZN[@]}"; do ALL+=("${ZN[i]}"); case $((i % 8)) in 1 | 5) ;; *) UNC+=("${ZN[i]}") ;; esac; done
g "$r" config advice.x y
ln -s . "$r/dirlink"  # it exists and isn't a regular file: only --files drops it
for LOC in "${LOCS[@]}"; do
  for args in "-z" "-z --files" "-z main" "-z --files main"; do
    read -ra av <<<"$args"; l="kc_changed_paths $args, $LOC"
    case $args in *main) names=("${ALL[@]}") ;; *) names=("${UNC[@]}") ;; esac
    [[ "$args" == *--files* ]] || names+=(dirlink)
    printf '%s\0' "${names[@]}" | sort -zu > "$WORK/want"
    lib kc_changed_paths "$r" "${av[@]}"; code "$l: exits 0" 0
    same "$l: the real names, NUL-ended, sorted by byte, each once" "$WORK/o" "$WORK/want"
  done
  # the line form is sorted as it prints: a newline's \n sorts as a backslash, not as a newline
  lib kc_changed_paths "$r" main; code "kc_changed_paths main, $LOC: exits 0" 0
  for n in "${ALL[@]}" dirlink; do esc "$n"; printf '%s\n' "$ESC"; done | sort -u > "$WORK/want"
  same "kc_changed_paths main, $LOC: the line form's order" "$WORK/o" "$WORK/want"
  for args in "-z nosuchref" "-z --files nosuchref" nosuchref; do
    read -ra av <<<"$args"; lib kc_changed_paths "$r" "${av[@]}"; silent "kc_changed_paths $args, $LOC: git diff fails"
    if [[ -s "$WORK/e" ]]; then ok; else bad "kc_changed_paths $args, $LOC: git's error shows"; fi
  done
  lib kc_changed_paths "$WORK/kits" -z; silent "kc_changed_paths -z, $LOC: git status fails"
done
LOC=C
tree web zclean; lib kc_changed_paths "$TOP" -z main; code "kc_changed_paths -z, nothing changed: exits 0" 0
if [[ ! -s "$WORK/o" ]]; then ok; else bad "kc_changed_paths -z, nothing changed: prints nothing"; fi

# ==== R10: B-145's names, whole =================================================================================================
if [[ -n "$UTF" && -n "$RAW" ]]; then
  # named <case> <env words> <function> <args...>: under that environment, which lib can't leave LC_ALL unset in
  under() {
    local -a ev; read -ra ev <<<"$1"; shift
    env "${ev[@]}" KIT_ADAPTER="$A" INJ="" bash "$WORK/call.sh" "$CORE" "$@" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?; out=$(<"$WORK/o")
  }
  TRIG=($'d\xe9\x01\x01.ts' $'b\xff\x01.ts' $'\xe9\x01\x01/x.ts' $'e\xc3\x01\x02.ts')
  kit web plain
  for kind in untracked committed deleted com-del modified renamed; do
    tree web "r10-$kind"; fill "$TOP" "$kind" "${TRIG[@]}"
    names=("${TRIG[@]}"); if [[ "$kind" == renamed ]]; then for n in "${TRIG[@]}"; do names+=("$n.mv"); done; fi
    for v in "LC_ALL=$UTF" "-u LC_ALL LANG=$UTF"; do
      l="R10 $kind, env $v"
      under "$v" kc_changed_paths "$TOP" main; lists "$l: kc_changed_paths with a base" "${names[@]}"
      under "$v" kc_changed_paths "$TOP" --files main; lists "$l: kc_changed_paths --files with a base" "${names[@]}"
      under "$v" kc_changed_paths "$TOP"
      case $kind in committed | com-del) lists "$l: kc_changed_paths without a base" ;; *) lists "$l: kc_changed_paths without a base" "${names[@]}" ;; esac
      under "$v" kit_changed_source "$TOP"; lists "$l: kit_changed_source" "${names[@]}"
      # as lib/verify/diff.sh reads deletions: against the merge-base, then the branch's own
      case $kind in
        deleted) under "$v" kc_nul_paths "$TOP" 0 diff --name-only -z --diff-filter=D main -- .; lists "$l: kc_nul_paths" "${names[@]}" ;;
        com-del) under "$v" kc_nul_paths "$TOP" 0 diff --name-only -z --diff-filter=D main...HEAD -- .; lists "$l: kc_nul_paths" "${names[@]}" ;;
        committed) under "$v" kc_nul_paths "$TOP" 1 diff --name-only -z main...HEAD -- .; lists "$l: kc_nul_paths, regular files" "${names[@]}" ;;
      esac
    done
  done
else echo "# R10: NOT RUN (it needs a UTF-8 locale and a file system that takes any name)"; fi

# ==== [PROPERTY] R8: listed exactly when an edit moves the fingerprint =============================================================
RANDOM=$SEED
JP=""
join_pieces() {  # join_pieces <most> <piece...>: JP, one to <most> of them. No subshell: RANDOM stays seeded
  local i k=$((1 + RANDOM % $1)); shift; local -a ps=("$@")
  JP=""; for (( i = 0; i < k; i++ )); do JP+=${ps[RANDOM % ${#ps[@]}]}; done
}
declare -A USED=()
NAMES=()
new_names() {  # new_names <how many> <piece...>: NAMES gets that many more, no two of the tree printing alike
  local n=$1; shift
  while (( n > 0 )); do
    join_pieces 5 "$@"; case $((RANDOM % 6)) in 0) JP="t/$JP" ;; 1) JP+=.ts ;; 2) JP="docs/$JP" ;; esac
    esc "$JP"; [[ -z "${USED["$ESC"]+x}" ]] || continue
    USED["$ESC"]=1; NAMES+=("$JP"); n=$((n - 1))
  done
}
# For each changed file: listed or not, moved or not by an edit, and whether grep matches the real and the printed name
{
  printf '%s\n' 'set -uo pipefail' "$LOAD"
  cat <<'EOF'
top=$2; ka_val ex FINGERPRINT_EXCLUDE
list=$(kit_changed_source "$top") || { echo "no list"; exit 1; }
declare -A on=(); while IFS= read -r f; do [[ -z "$f" ]] || on["$f"]=1; done <<<"$list"
was=$(kit_fingerprint "$top") || { echo "no fingerprint"; exit 1; }
n=0
while IFS= read -r -d '' pfx && IFS= read -r -d '' p; do
  n=$((n + 1)); printf 'an edit, %s\n' "$n" > "$top/$pfx$p" || exit 1
  now=$(kit_fingerprint "$top") || { echo "no fingerprint"; exit 1; }
  e=${p//$'\n'/\\n}; l=out r=out s=out m=still
  [[ -z "${on["$pfx$e"]+x}" ]] || l=in
  [[ "$now" == "$was" ]] || m=moved
  printf '%s\0' "$p" | grep -zEq -e "$ex" || r=in
  printf '%s\n' "$e" | grep -Eq -e "$ex" || s=in
  printf '%s %s %s %s\n' "$l" "$m" "$r" "$s"; was=$now
done < "$3"
EOF
} > "$WORK/agree.sh"
FIXED8=('x-a.b$' 'x-a..b$' 'x-a[^z]b$' '^t/|x-a.b$' 'a[[:space:]]b' '[[:cntrl:]]' '^x-a[^/]b' '^[^/]+$' '-a..b' '^.{5}$')
FRAGS=(. .. '[^/]' '[^z]' '[[:space:]]' '[[:cntrl:]]' x-a x-a 'b$' b '^t/' '^' '$' '|' n '\\n')
P8=(x-a x-a b b $'\n' $'\n' $'\n' '\n' $'\t' $'\x01' "$ACC" - n z); [[ -z "$RAW" ]] || P8+=($'\xe9' $'\xe9\x01')
cases=0 n_in=0 n_out=0 n_nl=0
for m in web workspace; do
  PATS=("${FIXED8[@]}")
  while (( ${#PATS[@]} < 26 )); do
    join_pieces 5 "${FRAGS[@]}"; r=0; printf '\n' | grep -Eq -e "$JP" 2>/dev/null || r=$?
    (( r != 1 )) || PATS+=("$JP")
  done
  for t in "${!PATS[@]}"; do
    ex=${PATS[t]}; kit "$m" "r8-$t" "FINGERPRINT_EXCLUDE=$ex"; tree "$m" "r8-$t"
    : > "$WORK/names"; ALL=()
    for i in "${!REPOS[@]}"; do
      USED=() NAMES=("$NL"); (( t % 3 )) || NAMES=('x-a\nb'); USED['x-a\nb']=1
      new_names $((9 / ${#REPOS[@]})) "${P8[@]}"
      fill "${REPOS[i]}" "untracked committed modified both staged" "${NAMES[@]}"
      for n in "${NAMES[@]}"; do printf '%s\0%s\0' "${PFX[i]}" "$n" >> "$WORK/names"; ALL+=("${PFX[i]}$n"); done
    done
    env KIT_ADAPTER="$A" bash "$WORK/agree.sh" "$CORE" "$TOP" "$WORK/names" > "$WORK/agree" 2>&1 </dev/null; rc=$?
    code "R8 $m, $ex: the list and the fingerprints" 0
    mapfile -t rows < "$WORK/agree"; (( ${#rows[@]} == ${#ALL[@]} )) || bail "R8 $m, $ex: ${#rows[@]} rows for ${#ALL[@]} files: ${rows[*]}"
    off=""
    for i in "${!rows[@]}"; do
      read -r l mv real printed <<<"${rows[i]}"; cases=$((cases + 1))
      if [[ "$real" == in ]]; then n_in=$((n_in + 1)); else n_out=$((n_out + 1)); fi
      [[ "$real" == "$printed" ]] || n_nl=$((n_nl + 1))
      case "$l $mv $real" in "in moved in" | "out still out") ;; *) printf -v q '%q' "${ALL[i]}"; off+="$q: list $l, fingerprint $mv, wanted $real"$'\n' ;; esac
    done
    judge "R8 $m, $ex: listed exactly when an edit moves the fingerprint" "$off"
  done
done
out="$cases cases: $n_in in, $n_out left out, $n_nl where the real and the printed name match differently"; echo "# R8: $out"
if (( cases >= 100 && n_in >= 40 && n_out >= 40 && n_nl >= 20 )); then ok; else bad "R8 ran enough cases of each sort"; fi

# ==== [PROPERTY] R9: 0.8.3's output ==================================================================================================
# For each tree, a line for each call: its exit, whether stderr said anything, the hash of stdout
{
  printf '%s\n' 'set -uo pipefail' "$LOAD" 'tmp=$2; shift 2'
  cat <<'EOF'
one() {
  "$@" >"$tmp/o" 2>"$tmp/e"; r=$?; e=quiet; [[ ! -s "$tmp/e" ]] || e=stderr
  h=$(sha256sum < "$tmp/o"); printf '%s %s %s %s\n' "$r" "$e" "$(wc -l < "$tmp/o")" "${h%% *}"
}
while (( $# )); do  # <top> <repo>
  one kit_changed_source "$1"; one kit_changed_source "$2" "$1"
  one kc_changed_paths "$2"; one kc_changed_paths "$2" --files; one kc_changed_paths "$2" main; one kc_changed_paths "$2" --files main
  one kc_nul_paths "$2" 0 diff --name-only -z --diff-filter=D main -- .
  shift 2
done
EOF
} > "$WORK/many.sh"
CALLS=(kit_changed_source "kit_changed_source, one repo" kc_changed_paths "kc_changed_paths --files" "kc_changed_paths main" \
  "kc_changed_paths --files main" kc_nul_paths)
SORTED=(B.js a.js _x -y f1.js f10.js b.js A.js)
P9=(B a _ f1 f10 .js .md "$ACC" '->' ' ' '  ' - $'\t' $'\x01' '\n' '"' "'" $'\\' x-a '*'); [[ -z "$RAW" ]] || P9+=($'\xe9' $'\xff')
EX9=(- '\.js$|^t/' 'x-a.b' '^[^a]+$' '[[:cntrl:]]' '->|^_' ' $' '\\n' 'a*' '[')
KINDS='untracked modified committed deleted com-del staged staged-del both renamed'
trigger=$'[\x80-\xff][\x01-\x1f\x7f]'
trees=0 cases=0
declare -A seen=()
for m in web workspace; do for x in "${!EX9[@]}"; do
  if [[ "${EX9[x]}" == - ]]; then kit "$m" plain; else kit "$m" "r9-$x" "FINGERPRINT_EXCLUDE=${EX9[x]}"; fi
  ARGS=() UARGS=()
  for (( t = 0; t < 5; t++ )); do
    tree "$m" "r9-$x-$t"; plain=1
    for r in "${REPOS[@]}"; do
      USED=() NAMES=()
      if (( t == 0 )); then NAMES=("${SORTED[@]}"); for n in "${SORTED[@]}"; do USED["$n"]=1; done; fi
      (( t == 4 )) || new_names 9 "${P9[@]}"  # the last tree has no change
      # an accent's own bytes are valid, so only a control byte right after a lone high byte counts
      for n in ${NAMES[@]+"${NAMES[@]}"}; do [[ ! "${n//$ACC/}" =~ $trigger ]] || plain=0; done
      if (( t < 4 )); then fill "$r" "$KINDS" "${NAMES[@]}"; else g "$r" switch -c feat; fi
      (( t % 2 == 0 )) || ln -s . "$r/dirlink"  # it exists and isn't a regular file, so it isn't source
    done
    ARGS+=("$TOP" "${REPOS[0]}"); trees=$((trees + 1)); (( ! plain )) || UARGS+=("$TOP" "${REPOS[0]}")
  done
  for LOC in "${LOCS[@]}"; do
    [[ "$LOC" == C ]] || ARGS=("${UARGS[@]}")
    for c in "$OLD" "$CORE"; do
      env LC_ALL="$LOC" KIT_ADAPTER="$A" bash "$WORK/many.sh" "$c" "$WORK/tmp" "${ARGS[@]}" > "$WORK/many.${c##*/}" 2>&1 </dev/null
    done
    mapfile -t was < "$WORK/many.${OLD##*/}"; mapfile -t now < "$WORK/many.${CORE##*/}"; off=""
    (( 2 * ${#was[@]} == ${#ARGS[@]} * ${#CALLS[@]} )) || bail "R9: many.sh printed ${#was[@]} lines for ${#ARGS[@]} arguments: ${was[*]:0:3}"
    for i in "${!was[@]}"; do
      cases=$((cases + 1)); seen["${was[i]}"]=1
      [[ "${now[i]-}" == "${was[i]}" ]] || off+="${ARGS[i / ${#CALLS[@]} * 2]##*/}, ${CALLS[i % ${#CALLS[@]}]}: ${now[i]-}, 0.8.3: ${was[i]}"$'\n'
    done
    judge "R9 $m, $LOC, pattern '${EX9[x]}': 0.8.3's output and exit" "$off"
  done
done; done
LOC=C
out="$trees trees, $cases comparisons, ${#seen[@]} different results"; echo "# R9: $out"
if (( trees >= 100 && cases >= 100 && ${#seen[@]} >= 100 )); then ok; else bad "R9 ran enough different trees"; fi

# ==== R11: the caller's shell ==========================================================================================================
{
  printf '%s\n' "$LOAD"
  cat <<'EOF'
s() { printf '%s %s %s %s\n' "$-" "$SHELLOPTS" "$(declare -p LC_ALL 2>/dev/null || echo unset)" "${#ACCENT}"; }
dest=$2; shift 2
a=$(s); "$@" >"$dest" 2>/dev/null; r=$?; b=$(s)
printf 'exit %s, length %s, ' "$r" "${#ACCENT}"
if [[ "$a" == "$b" ]]; then echo same; else printf 'before: %s, after: %s\n' "$a" "$b"; fi
EOF
} > "$WORK/state.sh"
for m in web workspace; do
  kit "$m" plain; tree "$m" r11; r=${REPOS[0]}; fill "$r" "untracked committed deleted" "caf$ACC.ts" "$NL" gone.ts
  kit "$m" bad 'FINGERPRINT_EXCLUDE=('; bad_kit=$A; kit "$m" plain; good_kit=$A
  for v in "-u LC_ALL" LC_ALL=C ${UTF:+"LC_ALL=$UTF"} ${UTF:+"-u LC_ALL LANG=$UTF"}; do
    len=2; [[ "$v" != *=* || "$v" == LC_ALL=C ]] || len=1
    read -ra ev <<<"$v"
    while IFS='|' read -r want A call; do
      if [[ "$A" == bad ]]; then A=$bad_kit; else A=$good_kit; fi
      read -ra cv <<<"$call"
      for i in "${!cv[@]}"; do case ${cv[i]} in TOP) cv[i]=$TOP ;; REPO) cv[i]=$r ;; NONE) cv[i]=$WORK/kits ;; esac; done
      out=$(env "${ev[@]}" ACCENT="$ACC" KIT_ADAPTER="$A" bash "$WORK/state.sh" "$CORE" "$WORK/o" "${cv[@]}" 2>&1)
      eq "R11 $m, env $v, $call, exit $want: the caller's locale and options stay" "$out" "exit $want, length $len, same"
    done <<'EOF'
0|good|kc_changed_paths REPO --files main
0|good|kc_changed_paths REPO -z --files main
1|good|kc_changed_paths REPO nosuchref
1|good|kc_changed_paths NONE
0|good|kc_nul_paths REPO 0 diff --name-only -z main...HEAD
1|good|kc_nul_paths REPO 0 diff --name-only -z nosuchref...HEAD
0|good|kc_repo_changed REPO TOP
1|bad|kc_repo_changed REPO TOP
0|good|kit_changed_source TOP
1|bad|kit_changed_source TOP
0|good|kit_fingerprint TOP
1|bad|kit_fingerprint TOP
EOF
  done
done

# ==== R14: the call that a put-back of kc_repo_changed relies on ==========================================================================
INJ='kc_repo_changed() { printf "%s:%s:%s\n" "$#" "$1" "$2"; }'
kit web plain; tree web r14
lib kit_changed_source "$TOP"; eq "R14 web: kc_repo_changed <repo> <cfgroot>" "$out" "2:$TOP:$TOP"
kit workspace plain; tree workspace r14
lib kit_changed_source "$TOP"; eq "R14 workspace: a call for each repo" "$out" "src/a/2:$TOP/src/a:$TOP"$'\n'"src/b/2:$TOP/src/b:$TOP"
lib kit_changed_source "$TOP/src/b" "$TOP"; eq "R14 workspace, one repo" "$out" "2:$TOP/src/b:$TOP"
INJ=""

finish
