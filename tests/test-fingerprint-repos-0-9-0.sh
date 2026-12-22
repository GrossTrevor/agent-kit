#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, injected functions and repo names: nothing may expand here
# The fingerprint covers every repo of a workspace, or isn't printed (core-0-9-0-gate T1, B-159, B-162, B-163, D-1 A,
# D-2 A). Every case runs on scratch copies of the mock kits (web, workspace), through the library functions, the Stop
# hook, agent-verify, hawthorne, kit-status and kit-info tidy.
#   - R1: a workspace that lists no repo (no src/, an empty one, a plain directory only), or whose kc_repos fails or is
#     killed after printing a repo, has no fingerprint: nothing printed, exit 1, no stamp written, none matched.
#     agent-verify fast FAILs, preflight, init and --check refuse. The Stop hook still passes, as nothing changed.
#   - R2: kc_repos exits 0 whenever it finishes, and lists what 0.8.3's does: a plain directory or a file last, a glob
#     that matches nothing, kit_list_repos, repo mode. Under noglob its glob branch exits 1 (D-2), and only that branch.
#     kit-info tidy works in a workspace whose last match is a plain directory.
#   - R3: regular_files_z killed, or ending above 1, in either repo of a workspace: no fingerprint. Its 1 stays normal.
#   - R4, [PROPERTY] R5: any repo directory name: an edit moves the fingerprint, which is the hash of the lines with the
#     name put in as it is, in C and in a UTF-8 locale. A name with a newline is out of the spec's scope.
#   - [PROPERTY] R6: for repo names without | \ & the fingerprint is 0.8.3's, whose functions are embedded below and put
#     back into a copy of lib/. No repo name there has \x01: in a UTF-8 locale 0.8.3 had no fingerprint for some (B-145).
#   - R11: the caller's LC_ALL, its locale and its shell options are as they were, after a success and after a failure.
# Faults are injected by redefining kc_repos and regular_files_z after the libraries load, so those names must stay.
# SEED=<n> reruns the properties with another seed; the seed is printed. SHOW=1 prints each command's output.
# Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR" "$HOME/.claude"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE LANG \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR KIT_STATUS_NOW \
  MOAB_NOW PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE SPECS_TRACKED WORKSPACE_REPOS MOCK_CALL_LOG
cd "$WORK" || exit 2
SEED=${SEED:-20261222}
echo "# seed $SEED"
bail() { echo "test-fingerprint-repos-0-9-0: $*" >&2; exit 2; }

# This script compares bytes; only the code under test runs in another locale (LOC).
locales=$(locale -a 2>/dev/null || true)
UTF=$(grep -iE -m1 '^(C|en_US)\.utf-?8$' <<<"$locales" || true)
export LC_ALL=C
LOC=C LOCS=(C)
if [[ -n "$UTF" ]]; then LOCS+=("$UTF"); else echo "# no UTF-8 locale here: the UTF-8 cases are NOT RUN"; fi
ACC=$'\xc3\xa9'  # e acute, UTF-8
RAW=1
if ! (mkdir "$WORK/a"$'\xff') 2>/dev/null; then
  echo "# this file system refuses a name that isn't UTF-8: those cases are NOT RUN"; RAW=""
fi
NOINPUT=$(sha256sum < /dev/null | cut -d' ' -f1)  # what 0.8.3 stamped for a workspace without a repo
HEX64='^[0-9a-f]{64}$'

# ---- 0.8.3's functions, from its lib/common.sh, put back into a copy of lib/ -------------------------------------------------
OLD="$WORK/core-0-8-3"
if ! { mkdir -p "$OLD" && cp -R "$CORE/lib" "$OLD/"; }; then bail "can't copy lib/"; fi
[[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$OLD/"
cat > "$WORK/old-text.sh" <<'OLDTEXT'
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
regular_files_z() { local f; while IFS= read -r -d '' f; do [[ -f "$f" ]] && printf '%s\0' "${f/#-/./-}"; done; }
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
kc_repo_lines() {  # kc_repo_lines: "<sha256>  <path>" for each source file of the repo in the current directory
  # -x and a subshell (it runs in a pipeline) keep the caller's locale: bash's read can drop a control byte after an
  # invalid UTF-8 byte, and the file would be missed.
  local -x LC_ALL=C
  local ex; ka_val ex FINGERPRINT_EXCLUDE
  kc_exclude_ok "$ex" || return 1
  git ls-files -co --exclude-standard -z | grep -zEv -e "$ex" | regular_files_z | xargs -0 -r sha256sum 2>/dev/null
  # regular_files_z exits 1 when the last path isn't a regular file, and xargs exits 123 when a sha256sum call failed,
  # which an unreadable file causes: the file is left out on purpose. Any other xargs status (1, 124-127: missing,
  # not runnable, killed) means the list is lost, so there is no fingerprint.
  local -a ps=("${PIPESTATUS[@]}")
  (( ps[0] == 0 && ps[1] <= 1 && (ps[3] == 0 || ps[3] == 123) ))
}
kc_repo_fingerprint() {  # kc_repo_fingerprint <repo>: the hash of one repo's source files, unprefixed
  local h
  h=$( cd "$1" || exit 1
       set -o pipefail
       kc_repo_lines | sha256sum | cut -d' ' -f1 ) || return 1
  printf '%s\n' "$h"
}
kit_fingerprint() {  # kit_fingerprint <main>
  local main=$1 r h
  if ! kc_multi; then kc_repo_fingerprint "$main"; return; fi
  h=$( set -o pipefail
       while IFS= read -r r; do
         ( cd "$r" || exit 1
           kc_repo_lines | LC_ALL=C sed "s|  |  ${r#"$main"/}/|" ) || exit 1
       done < <(kc_repos "$main") | sha256sum | cut -d' ' -f1 ) || return 1
  printf '%s\n' "$h"
}
OLDTEXT
{ printf '\n'; cat "$WORK/old-text.sh"; } >> "$OLD/lib/common.sh" || bail "can't write the copy"
for f in kc_repos regular_files_z kc_exclude_ok kc_repo_lines kc_repo_fingerprint kit_fingerprint; do
  want=$(bash -c '. "$1" && declare -f "$2"' _ "$WORK/old-text.sh" "$f")
  got=$(bash -c '. "$1" && declare -f "$2"' _ "$OLD/lib/common.sh" "$f")
  [[ -n "$want" && "$got" == "$want" ]] || bail "the copy doesn't run 0.8.3's $f"
done

# ---- Kits and stubs --------------------------------------------------------------------------------------------------------------
A=""
kit() {  # kit <web|workspace> <name> [<adapter line>...]: A, the adapter of a copy of that mock's kit, with a stamp
  local d="$WORK/kits/$1-$2/kit" m=$1; shift 2
  A="$d/adapter.conf"
  [[ -d "$d" ]] || { mkdir -p "$d" && cp -R "$CORE/tests/mocks/$m/kit/." "$d/"; } || bail "can't copy the $m kit"
  grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|VERIFY_STAMP|VERIFY_STAMP_TRUSTED|FINGERPRINT_EXCLUDE)=' \
    "$CORE/tests/mocks/$m/kit/adapter.conf" > "$A" || bail "can't write the $m adapter"
  printf '%s\n' VERIFY_STAMP=.agent/verify-stamp "$@" >> "$A"
}
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; done
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (stub)"' > "$WORK/bin/ws-verify"
printf '%s\n' '#!/usr/bin/env bash' \
  '[[ "${1:-}" == --help ]] && echo "--settings --permission-prompts --permission-mode --disallowedTools"' 'exit 0' > "$WORK/bin/claude"
chmod +x "$WORK"/bin/*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nNaming.\n## Must park\nSchema.\n' > "$WORK/deleg.md"

# ---- Trees -------------------------------------------------------------------------------------------------------------------------
TOP="" UNIQ=0
TPL="$WORK/tpl"  # base.ts is tracked, edit.ts is not, README.md is excluded by the default pattern
new_git "$TPL"; printf 'tracked\n' > "$TPL/base.ts"
if ! { git -C "$TPL" add -A && git -C "$TPL" commit -qm base; }; then bail "the template repo"; fi
printf 'untracked\n' > "$TPL/edit.ts"; rm -rf "$TPL/.git/hooks"
put() {  # put <file>: content no other file has, and new each time
  UNIQ=$((UNIQ + 1)); printf 'synthetic line %d\n' "$UNIQ" > "$1" || bail "write $1"
}
ws() {  # ws <name> [<repo directory name>...]: TOP, a workspace with those repos under src/
  local r; TOP="$WORK/trees/$1"; shift
  mkdir -p "$TOP/.wskit"; printf 'BASE_BRANCH=main\n' > "$TOP/.wskit/kit.conf" || bail "$TOP"
  for r in "$@"; do repo "$TOP/src/$r"; done
}
repo() {  # repo <dir>: a copy of the template, with content of its own
  [[ ! -e "$1" ]] || bail "$1 is there already"
  mkdir -p "${1%/*}"; cp -R "$TPL" "$1" || bail "can't make the repo $1"
  put "$1/edit.ts"; put "$1/base.ts"
}
web() { TOP="$WORK/trees/$1"; repo "$TOP"; mkdir -p "$TOP/.kit"; printf 'BASE_BRANCH=main\n' > "$TOP/.kit/mock.conf" || bail "$TOP"; }
stamp() { mkdir -p "$TOP/.agent"; printf '%s\n' "$1" > "$TOP/.agent/verify-stamp"; }

# ---- Running the code under test ---------------------------------------------------------------------------------------------------
cat > "$WORK/call.sh" <<'EOF'
eval "$OPTS"
. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
declare -F "$2" kc_repos regular_files_z >/dev/null || exit 98
eval "$INJ" || exit 97
shift; "$@"
EOF
# one line per tree and function: the value, "none", or what a failure printed
cat > "$WORK/many.sh" <<'EOF'
set -uo pipefail
. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
fns=$2; shift 2
for t; do for f in $fns; do
  if v=$("$f" "$t" 2>/dev/null); then printf '%s\n' "${v:-empty, exit 0}"; else printf 'none%s\n' "${v:+, but it printed $v}"; fi
done; done
EOF
C=$CORE OPTS='set -uo pipefail' INJ="" HIT="" MARK="$WORK/mark"
export HIT MARK
lib() {  # lib <function> <args...>: as a hook loads the libraries; stdout in $out and $WORK/o, exit in $rc
  env LC_ALL="$LOC" KIT_ADAPTER="$A" OPTS="$OPTS" INJ="$INJ" bash "$WORK/call.sh" "$C" "$@" >"$WORK/o" 2>"$WORK/e" </dev/null; rc=$?
  out=$(<"$WORK/o")
  if (( SHOW )); then printf '\n$ %s (%s): exit %s\n%s\n%s\n' "$*" "$LOC" "$rc" "$out" "$(<"$WORK/e")"; fi
  (( rc < 97 || rc > 99 )) || bail "call.sh couldn't run $1 (exit $rc)"
}
MANY=()
many() {  # many <functions> <tree...>: MANY, a line for each tree and function
  local n; n=$(wc -w <<<"$1"); n=$(( n * ($# - 1) ))
  mapfile -t MANY < <(env LC_ALL="$LOC" KIT_ADAPTER="$A" bash "$WORK/many.sh" "$C" "$@")
  (( ${#MANY[@]} == n )) || bail "many.sh printed ${#MANY[@]} lines, wanted $n"
}
gate() {  # the Stop hook at $TOP; stderr in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  out=$(cd "$TOP" && KIT_ADAPTER="$A" "$CORE/hooks/kit-require-verify.sh" 2>&1 >/dev/null <<<"$p"); rc=$?
  if (( SHOW )); then printf '\n$ Stop in %s: exit %s\n%s\n' "$TOP" "$rc" "$out"; fi
}
at_top() {  # at_top <command> <args...>: one of the core's commands at $TOP; both streams in $out, the exit in $rc
  local c=$1; shift
  out=$(cd "$TOP" && KIT_ADAPTER="$A" "$CORE/bin/$c" "$@" 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ %s %s in %s\n%s\nexit %s\n' "$c" "$*" "$TOP" "$out" "$rc"; fi
}
absent() { if [[ ! -e "$2" ]]; then ok; else out=$(head -n 3 "$2"); bad "$1"; fi; }
none() {  # none <case> <function> <dir>: it prints nothing and exits 1
  lib "$2" "$3"; code "$1: $2 fails" 1
  if [[ ! -s "$WORK/o" ]]; then ok; else bad "$1: $2 prints nothing"; fi
}
no_fp() {  # no_fp <case>: $TOP has no fingerprint and gets no stamp
  none "$1" kit_fingerprint "$TOP"; none "$1" kit_scope_fingerprint "$TOP"
  rm -rf "$TOP/.agent/verify-stamp"
  lib kit_stamp_write "$TOP"; code "$1: kit_stamp_write fails" 1; absent "$1: no stamp is written" "$TOP/.agent/verify-stamp"
}
has_fp() {  # has_fp <case> <value>: both functions print exactly that
  local f; for f in kit_fingerprint kit_scope_fingerprint; do
    lib "$f" "$TOP"; code "$1: $f exits 0" 0; eq "$1: $f" "$out" "$2"
  done
}
old_fp() {  # old_fp: OFP, 0.8.3's fingerprint of $TOP, without an injected fault
  local inj=$INJ; C=$OLD INJ=""; lib kit_fingerprint "$TOP"; C=$CORE INJ=$inj; OFP=$out
  [[ "$rc" == 0 && "$OFP" =~ $HEX64 && "$OFP" != "$NOINPUT" ]] || bail "0.8.3 has no fingerprint for $TOP: $OFP"
}

# ==== R1: no repo ======================================================================================================================
SLUG=fp-empty
spec() {  # spec: an approved spec with a plan at $TOP
  mkdir -p "$TOP/specs/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$TOP/specs/$SLUG/requirements.md"
  printf '%s\n' '# Plan' '' '## Tasks' '### T1' '- `goal`: small' '- `verify`: `true`' '' '## Task index' \
    '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' '| T1 | S | - | - | small |' > "$TOP/specs/$SLUG/plan.md"
  at_top kit-status init "$SLUG"; [[ "$rc" == 0 ]] || bail "kit-status init: $out"
  at_top kit-status sync "$SLUG"; [[ "$rc" == 0 ]] || bail "kit-status sync: $out"
  at_top kit-status set "$SLUG" phase approved; [[ "$rc" == 0 ]] || bail "kit-status set: $out"
}
pf_ok() { mkdir -p "$TOP/.agent/hawthorne"; printf '%s\n%s\n' "$1" "$SLUG" > "$TOP/.agent/hawthorne/preflight-ok"; }
hw_init() { at_top hawthorne init "$SLUG" --budget 1h --heartbeat 0 --delegation-file "$WORK/deleg.md"; }
NOT_PASSED="hasn't passed preflight as it stands now"
kit workspace plain
for shape in no-src empty-src plain-dir; do
  l="R1 $shape"; ws "r1-$shape"
  [[ "$shape" == no-src ]] || mkdir -p "$TOP/src"
  if [[ "$shape" == plain-dir ]]; then mkdir "$TOP/src/plain"; put "$TOP/src/plain/f.ts"; fi
  no_fp "$l"
  OPTS='set -u'; no_fp "$l, a caller without pipefail"; OPTS='set -uo pipefail'
  stamp "$NOINPUT"; lib kit_stamp_ok "$TOP"; code "$l: a stamp holding the hash of no input doesn't match" 1
  gate; code "$l: the stop passes with that stamp, as nothing changed" 0
  rm -rf "$TOP/.agent"; gate; code "$l: the stop passes without a stamp" 0
  at_top agent-verify fast; code "$l: agent-verify fast exits 1" 1; has "$l: agent-verify fast FAILs" 'VERIFY fast: FAIL'
  hasnt "$l: and prints no PASS" ': PASS'; absent "$l: agent-verify writes no stamp" "$TOP/.agent/verify-stamp"

  spec; pf_ok "$NOINPUT"
  hw_init; if (( rc != 0 )); then ok; else bad "$l: hawthorne init refuses (exit 0)"; fi
  has "$l: init says the code hasn't passed preflight" "$NOT_PASSED"
  at_top hawthorne preflight "$SLUG"; code "$l: preflight exits 1" 1; has "$l: preflight: FAIL" '^preflight: FAIL$'
  absent "$l: preflight leaves no preflight-ok" "$TOP/.agent/hawthorne/preflight-ok"
  stamp "$NOINPUT"; at_top kit-status --check; has "$l: --check runs to its summary" '^CHECK: '
  hasnt "$l: --check doesn't call the stamp a match" 'on this exact tree'
done
# the nearest neighbour: one repo, clean, on its base
ws r1-one a; git -C "$TOP/src/a" add -A; git -C "$TOP/src/a" commit -qm all || bail "commit"
old_fp; has_fp "R1 one repo, control" "$OFP"
at_top agent-verify fast; code "R1 one repo, control: agent-verify fast exits 0" 0; has "R1 one repo, control: it PASSes" 'VERIFY fast: PASS'
eq "R1 one repo, control: the stamp" "$(cat "$TOP/.agent/verify-stamp" 2>&1)" "$OFP"
spec; at_top hawthorne preflight "$SLUG"; code "R1 one repo, control: preflight exits 0" 0
eq "R1 one repo, control: preflight-ok" "$(head -n 1 "$TOP/.agent/hawthorne/preflight-ok" 2>&1)" "$OFP"
hw_init; code "R1 one repo, control: init exits 0" 0
stamp "$OFP"; at_top kit-status --check; has "R1 one repo, control: --check calls the stamp a match" 'on this exact tree'

# ==== R1: a repo list that failed ==========================================================================================================
ws r1-failed a b; old_fp; good=$OFP
for OPTS in 'set -uo pipefail' 'set -u'; do
  INJ='kc_repos() { printf "%s\n" "$1/src/a" "$1/src/b"; }'; has_fp "R1, a kc_repos put in by the test, control ($OPTS)" "$good"
  INJ='kc_repos() { echo "$1/src/a"; return 3; }'; no_fp "R1, kc_repos lists one repo and returns 3 ($OPTS)"
  INJ='kc_repos() { printf "%s\n" "$1/src/a" "$1/src/b"; return 1; }'; no_fp "R1, kc_repos lists both repos and returns 1 ($OPTS)"
  INJ='kc_repos() { echo "$1/src/a"; kill -KILL "$BASHPID"; }'; no_fp "R1, kc_repos is killed after one repo ($OPTS)"
  INJ='kc_repos() { kill -KILL "$BASHPID"; }'; no_fp "R1, kc_repos is killed before the first repo ($OPTS)"
  INJ='kc_repos() { return 0; }'; no_fp "R1, kc_repos lists nothing and returns 0 ($OPTS)"
done
OPTS='set -uo pipefail' INJ=""

# ==== R2: kc_repos' status and list ==========================================================================================================
same_list() {  # same_list <case> <how many repos>: exit 0, and 0.8.3's list
  local want inj=$INJ; C=$OLD INJ=""; lib kc_repos "$TOP"; C=$CORE INJ=$inj; want=$out
  [[ "$(grep -c . <<<"$want")" == "$2" ]] || bail "$1: 0.8.3 lists $want"
  lib kc_repos "$TOP"; code "R2 $1: kc_repos exits 0" 0; eq "R2 $1: the list is 0.8.3's" "$out" "$want"
}
ws r2-zz a b; mkdir "$TOP/src/zz"
git -C "$TOP/src/a" worktree add -q --detach "$TOP/src/wt" || bail "worktree"  # its .git is a file
same_list "a plain directory last" 3; old_fp; has_fp "R2 a plain directory last" "$OFP"
for args in "" --script; do
  at_top kit-info tidy --no-sessions ${args:+"$args"}; l="R2 kit-info tidy${args:+ $args}, a plain directory last"
  code "$l: exits 0" 0; hasnt "$l: it could list the repos" "couldn't list"
done
ws r2-file a b; put "$TOP/src/zz.txt"; same_list "a file last" 2
ws r2-empty; same_list "nothing under the glob" 0
kit workspace two-globs 'WORKSPACE_REPOS=lib/*'
ws r2-miss a b; same_list "a second glob that matches nothing" 2
repo "$TOP/lib/c"; same_list "a second glob that matches a repo" 3
ws r2-order b a; same_list "repos in the glob's order" 2
kit web plain; web r2-web; same_list "repo mode" 1; INJ='set -f'; same_list "repo mode, noglob" 1; INJ=""

ws r2-listed a b; mkdir "$TOP/src/zz"
printf '\nkit_list_repos() { printf "%%s\\n" src/b "$PWD/src/a" "" src/zz; [[ ! -e no-list ]] || return 3; }\n' > "$WORK/list-fn"
kit workspace listed; cat "$WORK/list-fn" >> "${A%/*}/adapter.sh"
same_list "kit_list_repos, a plain directory last" 2; eq "R2 kit_list_repos: the kit's order (precondition)" "$out" "$TOP/src/b"$'\n'"$TOP/src/a"
old_fp; INJ='set -f'; same_list "kit_list_repos, noglob" 2; has_fp "R2 kit_list_repos, noglob" "$OFP"; INJ=""
: > "$TOP/no-list"; same_list "kit_list_repos fails, so the globs count" 2
eq "R2 kit_list_repos fails: the glob's order (precondition)" "$out" "$TOP/src/a"$'\n'"$TOP/src/b"

# D-2: noglob
kit workspace plain
ws r2-noglob a b
same_list "noglob off, control" 2; old_fp; has_fp "R2 noglob off, control" "$OFP"
INJ='set -f'; none "R2 noglob" kc_repos "$TOP"; no_fp "R2 noglob"; INJ=""

# ==== R3: the filter =========================================================================================================================
PRE='eval "real_$(declare -f regular_files_z)"; regular_files_z() { [[ "$PWD" == *"$HIT" ]] || { real_regular_files_z; return; }; echo hit >> "$MARK"; '
FIRST='local f; IFS= read -r -d "" f && printf "%s\0" "$f"; '
hit() { if [[ -s "$MARK" ]]; then ok; else out="(no call)"; bad "$1: the injected filter ran"; fi; : > "$MARK"; }
: > "$MARK"
for m in web workspace; do
  kit "$m" plain
  if [[ "$m" == web ]]; then web r3-web; hits=("$TOP"); else ws r3-ws a b; hits=(/src/a /src/b ""); fi
  old_fp; good=$OFP
  for HIT in "${hits[@]}"; do
    l="R3 $m, ${HIT:-every repo}"; [[ "$m" == workspace ]] || l="R3 web"
    one="$TOP$HIT"; [[ "$m" == workspace ]] || one=$TOP; [[ -n "$HIT" ]] || one="$TOP/src/b"
    INJ="$PRE real_regular_files_z; }"; has_fp "$l, the filter wrapped, control" "$good"; hit "$l, control"
    INJ="$PRE real_regular_files_z; return 1; }"; has_fp "$l, the filter ends with 1" "$good"; hit "$l, status 1"
    for fault in "killed after its first record|$FIRST kill -KILL \"\$BASHPID\"" "killed after its last record|real_regular_files_z; kill -KILL \"\$BASHPID\"" \
      "exits 2 after its last record|real_regular_files_z; return 2" "exits 2 after its first record|$FIRST cat > /dev/null; return 2"; do
      INJ="$PRE ${fault#*|}; }"; w="$l, the filter ${fault%%|*}"
      no_fp "$w"; none "$w" kc_repo_fingerprint "$one"; hit "$w"
    done
  done
  INJ="" HIT=""
  # the real filter's 1: git lists the tracked files last, in byte order
  if [[ "$m" == web ]]; then r=$TOP; else r="$TOP/src/b"; fi
  ln -s /dev/null "$r/zzz-link"; git -C "$r" add zzz-link || bail "add the link"
  last=$(git -C "$r" ls-files -co --exclude-standard | tail -n 1); eq "R3 $m: the link is the last path (precondition)" "$last" zzz-link
  old_fp; has_fp "R3 $m, the last path is a link to /dev/null" "$OFP"
done

# ==== R4, [PROPERTY] R5: repo directory names ==================================================================================================
sum() { sha256sum < "$1" | cut -d' ' -f1; }
literal() {  # literal <repo> <name as in the lines>: LIT, the hash of a one-repo workspace's lines, the name put in as it is
  LIT=$(printf '%s  %s/%s\n' "$(sum "$1/edit.ts")" "$2" edit.ts "$(sum "$1/base.ts")" "$2" base.ts | sha256sum | cut -d' ' -f1)
}
NAMED=('plain' 'a|;d;#' 'a\1' 'a&b' '-x' '--' 'a  b' $'a\tb' $'\x01' 'a\nb' 'a\x41' $'a\\' 'a|p;s|x' '&' '#' 'a"b' "a'b" '$(x)' '%s' '*' '[a]' ' a ' "caf$ACC")
# In a UTF-8 locale bash's read drops a \x01 from \xe9\x01\x01 when more text follows, so such a name can't end there (B-145).
[[ -z "$RAW" ]] || NAMED+=($'\xe9\x01\x01x' $'d\xe9\x01\x01.d' $'x\xff')
kit workspace plain
# several repos at once, so a name that drops its repo can't hide behind the others
ws r5-all "${NAMED[@]}"
for LOC in "${LOCS[@]}"; do
  lib kit_fingerprint "$TOP"; prev=$out
  for n in "${NAMED[@]}"; do for f in edit.ts base.ts; do
    put "$TOP/src/$n/$f"; lib kit_fingerprint "$TOP"; printf -v q '%q' "$n"
    now=$out; out="before: $prev"$'\n'"after:  $now"
    if [[ "$rc" == 0 && "$now" =~ $HEX64 && "$now" != "$prev" ]]; then ok; else bad "R5 one workspace, $LOC: editing $f in the repo $q moves the fingerprint"; fi
    prev=$now
  done; done
done
LOC=C

RANDOM=$SEED
JP=""
join_pieces() {  # join_pieces <most> <piece...>: JP, one to <most> of them. No subshell: RANDOM stays seeded
  local i k=$((1 + RANDOM % $1)); shift; local -a ps=("$@")
  JP=""; for (( i = 0; i < k; i++ )); do JP+=${ps[RANDOM % ${#ps[@]}]}; done
}
P5=('|' ';' d '#' $'\\' '&' 1 a ' ' $'\t' - $'\x01'); [[ -z "$RAW" ]] || P5+=($'\xe9' $'\xe9\x01\x01')
TOPS=() RS=() RN=()
one_repo() { ws "$1" "$2"; TOPS+=("$TOP"); RS+=("$TOP/src/$2"); RN+=("src/$2"); }
for i in "${!NAMED[@]}"; do one_repo "r5-n$i" "${NAMED[i]}"; done
for (( i = 0; i < 110; i++ )); do join_pieces 7 "${P5[@]}"; one_repo "r5-g$i" "$JP"; done
judge() {  # judge <case> <list>: one check, with the names that failed it
  out="seed $SEED:"$'\n'"$2"; if [[ -z "$2" ]]; then ok; else bad "$1"; fi
}
declare -A was=()
cases=0
for round in start edit.ts base.ts; do
  [[ "$round" == start ]] || for r in "${RS[@]}"; do put "$r/$round"; done
  LITS=(); for i in "${!RS[@]}"; do literal "${RS[i]}" "${RN[i]}"; LITS+=("$LIT"); done
  for LOC in "${LOCS[@]}"; do
    many kit_fingerprint "${TOPS[@]}"; stuck="" off=""
    for i in "${!TOPS[@]}"; do
      printf -v q '%q' "${RN[i]}"; cases=$((cases + 1))
      [[ "${MANY[i]}" == "${LITS[i]}" ]] || off+="$q: ${MANY[i]}"$'\n'
      [[ "$round" == start || ( "${MANY[i]}" =~ $HEX64 && "${MANY[i]}" != "${was["$LOC $i"]}" ) ]] || stuck+="$q: ${MANY[i]}"$'\n'
      was["$LOC $i"]=${MANY[i]}
    done
    [[ "$round" == start ]] || judge "R5 $LOC: editing $round moves the fingerprint, whatever the repo's name" "$stuck"
    judge "R4 $LOC, $round: the fingerprint holds the repo's name as it is (the same value in every locale)" "$off"
  done
done
LOC=C
if (( cases >= 100 )); then ok; else out="$cases cases"; bad "R5 ran enough cases"; fi
echo "# R5: $cases fingerprints of ${#TOPS[@]} repo names in ${#LOCS[@]} locale(s)"

# a nested repo, which a second glob finds
kit workspace nested 'WORKSPACE_REPOS=src/*/*'
ws r5-nested 'a/b|c'; literal "$TOP/src/a/b|c" 'src/a/b|c'
for LOC in "${LOCS[@]}"; do has_fp "R4 $LOC, the nested repo a/b|c" "$LIT"; done
before=$LIT; put "$TOP/src/a/b|c/edit.ts"; literal "$TOP/src/a/b|c" 'src/a/b|c'
[[ "$LIT" != "$before" ]] || bail "the edit changed nothing"
for LOC in "${LOCS[@]}"; do has_fp "R5 $LOC, the nested repo a/b|c, edited" "$LIT"; done
LOC=C

# what it is for: a stamp, then an edit, then the Stop hook
kit workspace plain
for n in plain 'a|;d;#'; do
  ws "r5-gate-$UNIQ" "$n"
  gate; code "R5 the repo $n: unverified work blocks the stop" 2
  lib kit_stamp_write "$TOP"; code "R5 the repo $n: the stamp is written" 0
  gate; code "R5 the repo $n: the stamped tree passes" 0
  put "$TOP/src/$n/edit.ts"; gate; code "R5 the repo $n: an edit after the stamp blocks the stop" 2
done

# ==== [PROPERTY] R6: 0.8.3's value =================================================================================================================
FILES6=(a b xy 1 ' ' '  ' '"' "'" $'\\' '\n' $'\t' $'\n' "$ACC" - '|' '&' $'\x01' .md .gen)
DIRS6=('' '' '' docs/ lib/ 'deep/a  b/')
REPOS6=(a b 1 ' ' '  ' $'\t' "$ACC" - '#' ';' .d '"' '*')
if [[ -n "$RAW" ]]; then FILES6+=($'\xff' $'\xe9\x01\x01'); REPOS6+=($'\xff' $'\xe9'); fi
EX6=(- '\.gen$|^docs/' xy '^[^a]+\.ts$' -x 'b.a|^lib/')
FNS='kit_fingerprint kit_scope_fingerprint'
fill() {  # fill <repo>: six files with generated names, half of them tracked
  local i f
  for (( i = 0; i < 6; i++ )); do
    join_pieces 4 "${FILES6[@]}"; f="$1/${DIRS6[RANDOM % ${#DIRS6[@]}]}$JP"; (( RANDOM % 2 )) && f+=.ts
    mkdir -p "${f%/*}"; put "$f"
    (( i != 2 )) || git -C "$1" add -A || bail "add in $1"
  done
}
trees=0 cases=0
declare -A seen=()
for m in web workspace; do for g in "${!EX6[@]}"; do
  if [[ "${EX6[g]}" == - ]]; then kit "$m" plain; else kit "$m" "ex$g" "FINGERPRINT_EXCLUDE=${EX6[g]}"; fi
  TOPS=()
  for (( t = 0; t < 9; t++ )); do
    if [[ "$m" == web ]]; then web "r6-$g-$t"; fill "$TOP"
    else
      ws "r6-ws-$g-$t"
      for (( k = 1 + RANDOM % 3; k > 0; k-- )); do
        while :; do  # src/* doesn't list a name with a leading dot
          join_pieces 4 "${REPOS6[@]}"; [[ "$JP" == .* || -e "$TOP/src/$JP" ]] || break
        done
        r="$TOP/src/$JP"; repo "$r"; fill "$r"
      done
    fi
    TOPS+=("$TOP"); trees=$((trees + 1))
  done
  for LOC in "${LOCS[@]}"; do
    C=$OLD; many "$FNS" "${TOPS[@]}"; WANT=("${MANY[@]}"); C=$CORE; many "$FNS" "${TOPS[@]}"; diffs=""
    for i in "${!WANT[@]}"; do
      [[ "${WANT[i]}" =~ $HEX64 && "${WANT[i]}" != "$NOINPUT" ]] || bail "R6: 0.8.3 has no fingerprint for ${TOPS[i / 2]}: ${WANT[i]}"
      cases=$((cases + 1)); seen["${WANT[i]}"]=1
      [[ "${MANY[i]}" == "${WANT[i]}" ]] || diffs+="$(find "${TOPS[i / 2]}/" -maxdepth 2 -path '*/src/*' -printf '%f ' | cat -v): ${MANY[i]}, wanted ${WANT[i]}"$'\n'
    done
    judge "R6 $m, $LOC, pattern '${EX6[g]}': 0.8.3's fingerprints" "$diffs"
  done
done; done
LOC=C
out="$trees trees, $cases comparisons, ${#seen[@]} values"
if (( trees >= 100 && ${#seen[@]} >= trees )); then ok; else bad "R6 ran enough different trees"; fi
echo "# R6: $out"

# ==== R11: the caller's shell =========================================================================================================================
cat > "$WORK/state.sh" <<'EOF'
. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99
[[ -z "$INJ" ]] || eval "$INJ"
s() { printf '%s %s %s %s\n' "$-" "$SHELLOPTS" "$(declare -p LC_ALL 2>/dev/null || echo unset)" "${#ACCENT}"; }
a=$(s); kit_fingerprint "$2" >/dev/null 2>&1; r=$?; b=$(s)
printf 'exit %s, length %s, ' "$r" "${#ACCENT}"
if [[ "$a" == "$b" ]]; then echo same; else printf 'before: %s, after: %s\n' "$a" "$b"; fi
EOF
for m in web workspace; do
  kit "$m" plain
  if [[ "$m" == web ]]; then web r11-web; bad_inj='regular_files_z() { return 2; }'; else ws r11-ws a b; bad_inj='kc_repos() { echo "$1/src/a"; return 3; }'; fi
  for v in "-u LC_ALL" LC_ALL=C ${UTF:+"LC_ALL=$UTF"} ${UTF:+"-u LC_ALL LANG=$UTF"}; do
    len=2; [[ "$v" != *=* || "$v" == LC_ALL=C ]] || len=1
    read -ra ev <<<"$v"
    for INJ in "" "$bad_inj" 'set -f'; do
      want=0; [[ "$INJ" != "$bad_inj" && "$m:$INJ" != 'workspace:set -f' ]] || want=1
      out=$(env "${ev[@]}" ACCENT="$ACC" INJ="$INJ" KIT_ADAPTER="$A" bash "$WORK/state.sh" "$CORE" "$TOP" 2>&1)
      eq "R11 $m, env $v, injected '$INJ': the caller's locale and options stay" "$out" "exit $want, length $len, same"
    done
  done
done
INJ=""

finish
