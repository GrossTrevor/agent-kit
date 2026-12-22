#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies, markdown and names as they are printed
# A file name's control bytes are written \xHH where the Stop hook and agent-verify diff print it, and only there
# (core-0-9-0-gate T3, B-146, D-3 A). Every case runs on scratch copies of the mock kits (web, workspace), through
# kc_print_path, the Stop hook, agent-verify fast and agent-verify diff.
#   - kc_print_path (names on stdin, one a line): each byte 0x01-0x1f but the newline, and 0x7f, becomes \x and two
#     lowercase hex digits; every other byte stays, a backslash and invalid UTF-8 included, in C and in a UTF-8 locale.
#     The caller's LC_ALL, its locale and its shell options are as they were.
#   - R12: the gate's "Changed (first 5)" lines, and in change-report.md and on the terminal the risk, vendored and deleted
#     test lines; in the report also the untested lines and "Changed files" (D-3 A). A newline still prints as \n. No
#     control byte is left in any of that output. The gate's decision, the counts and the level don't change.
#   - R12 with B-145's names (an invalid UTF-8 byte, then control bytes) in a UTF-8 locale: every byte is there. Not for
#     the gate in a workspace, whose list comes from kit_changed_source.
#   - R13: RISK_PATHS, VENDORED_PATHS, PROTECTED_TESTS, FINGERPRINT_EXCLUDE and the cache paths match the exact name, never
#     its printed form; kit_changed_source and untested.txt hold the exact name.
#   - [PROPERTY] R12, R13: generated names. The output is 0.8.3's with each control byte escaped, so for names without
#     one it's byte-identical. 0.8.3's hook and diff.sh functions are embedded below and put back into a copy of the core.
# SEED=<n> reruns the properties with another seed; the seed is printed. SHOW=1 prints each command's output.
# Synthetic data only, under $WORK. Needs no git history of this repo.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC TMPDIR="$WORK/tmp" GIT_CEILING_DIRECTORIES="$WORK"; mkdir -p "$TMPDIR"
unset AGENT_SKIP_VERIFY_GATE VERIFY_STAMP VERIFY_STAMP_TRUSTED FINGERPRINT_EXCLUDE SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD \
  REQUIRE_TESTS TEST_EVIDENCE_REGEX DIFF_CMD RISK_PATHS VENDORED_PATHS SCAN_RULE_PACKS AV_ROOT AV_MAIN AV_MODE AV_ALL \
  AV_CHANGED AV_TARGETS AV_STATE AV_KIT_MODE KIT_DIR CORE_HOME AV_ATTENTION_HOOKS CI FORCE_COLOR NO_COLOR LC_CTYPE LANG \
  GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG_GLOBAL HAWTHORNE_RUN WORKSPACE_REPOS MOCK_CALL_LOG
cd "$WORK" || exit 2
SEED=${SEED:-20261222}
echo "# seed $SEED"
bail() { echo "test-path-print-0-9-0: $*" >&2; exit 2; }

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
for t in node make; do printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; done

# The control bytes, and the reference escape: a sed script with each byte as it is
CTL=() HEX=()
for (( i = 1; i < 128; i++ )); do
  (( i != 10 && (i < 32 || i == 127) )) || continue
  printf -v h '%02x' "$i"; printf -v c '%b' "\\x$h"; CTL+=("$c"); HEX+=("$h")
  printf 's/%s/\\\\x%s/g\n' "$c" "$h"
done > "$WORK/esc.sed"
(( ${#CTL[@]} == 31 )) || bail "${#CTL[@]} control bytes"
CLASS=$'[\x01-\x09\x0b-\x1f\x7f]'

# ---- 0.8.3's Stop hook, and its functions of lib/verify/diff.sh, put back into a copy of the core ------------------------
OLD="$WORK/core-0-8-3"
if ! { mkdir -p "$OLD" && cp -R "$CORE/bin" "$CORE/lib" "$CORE/hooks" "$OLD/"; }; then bail "can't copy the core"; fi
[[ ! -f "$CORE/VERSION" ]] || cp "$CORE/VERSION" "$OLD/"
cat > "$OLD/hooks/kit-require-verify.sh" <<'OLDHOOK'
#!/usr/bin/env bash
# Stop / SubagentStop hook: in a kit-enabled checkout, an agent can't finish while source changed since the last
# passing verify run in this checkout (the stamp, VERIFY_STAMP). Exit 2 = block (stderr goes to Claude).
# A lead's Stop passes while a background subagent, workflow, teammate or verify run is in flight: the turn ends to
# wait, not to finish, and the stop after the last one is gated. SubagentStop is always gated, because its
# background_tasks is the parent session's list. With VERIFY_STAMP empty the gate is off.
# Passes without the preamble: stop_hook_active (it bounds the loop) and the human escape hatch for one session,
# AGENT_SKIP_VERIFY_GATE=1. Everything else fails closed (exit 2, ending in kit-info health). Prints nothing on stdout.
set -uo pipefail
kh_refuse() { printf 'Kit guard %s can'"'"'t run: %s. Nothing passes until it is fixed: kit-info health\n' "${0##*/}" "$1" >&2; exit 2; }
rc=0
trap 'rc=$?; (( rc == 0 || rc == 2 )) || { printf "Kit guard %s failed (exit %s). Nothing passes until it is fixed: kit-info health\n" "${0##*/}" "$rc" >&2; exit 2; }' EXIT
input=$(cat)

# R6: stop_hook_active is read before jq is needed. Without jq, a bash test: quoted text inside a message can't match,
# because JSON escapes its quotes as \".
if command -v jq >/dev/null 2>&1; then
  [[ "$(jq -r '.stop_hook_active // false' <<<"$input" 2>/dev/null)" == "true" ]] && exit 0
elif [[ $input =~ \"stop_hook_active\"[[:space:]]*:[[:space:]]*true ]]; then
  exit 0
fi
[[ "${AGENT_SKIP_VERIFY_GATE:-}" == "1" ]] && exit 0

command -v jq >/dev/null 2>&1 || kh_refuse "jq isn't on PATH"
command -v git >/dev/null 2>&1 || kh_refuse "git isn't on PATH"
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || kh_refuse "can't find the core"
. "$CORE_HOME/lib/adapter.sh"    || kh_refuse "lib/adapter.sh didn't load"
. "$CORE_HOME/lib/common.sh"     || kh_refuse "lib/common.sh didn't load"
. "$CORE_HOME/lib/kit-common.sh" || kh_refuse "lib/kit-common.sh didn't load"
kh_adapter_ok || kh_refuse "$KH_WHY"

cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}
kit_scope "$cwd" || exit 0
kc_trust_prime "$KS_CFG" || kh_refuse "$KC_TRUST_WHY"
[[ "$KS_ROOT" == "$KS_CFG" ]] || kc_trust_prime "$KS_ROOT" || kh_refuse "$KC_TRUST_WHY"

stamp="" vcmd="" vbin="" fast="" full="" risk="" more=""  # ka_val sets them
ka_val stamp VERIFY_STAMP
[[ -n "$stamp" ]] || exit 0   # no VERIFY_STAMP: the gate is off (core-workflow D-11)

ka_val vcmd VERIFY_CMD; ka_val vbin VERIFY_BIN
[[ "$vbin" == "$vcmd" ]] && vbin=""
# Fails closed: bad JSON, a missing field or an unknown type or status means no exemption.
if jq -e --arg v "$vcmd" --arg b "$vbin" '
     .hook_event_name == "Stop" and (.background_tasks | type) == "array" and any(.background_tasks[];
       (.status == "running" or .status == "pending") and
       ((.type | IN("subagent", "workflow", "teammate")) or
        (.type == "shell" and ((.command // "") | (contains($v) or ($b != "" and contains($b)))))))
   ' <<<"$input" >/dev/null 2>&1; then
  exit 0
fi

# A workspace worktree is one repo whose config comes from the workspace root; otherwise the scope root alone.
if [[ "$KS_KIND" == ws-worktree ]]; then changed=$(kit_changed_source "$KS_ROOT" "$KS_CFG") || kh_refuse "it couldn't list the changed source in $KS_ROOT"
else changed=$(kit_changed_source "$KS_ROOT") || kh_refuse "it couldn't list the changed source in $KS_ROOT"; fi
[[ -z "$changed" ]] && exit 0
kit_stamp_ok "$KS_ROOT" && exit 0

ka_val fast VERIFY_FAST_MODE; ka_val full VERIFY_FULL_MODE; ka_val risk RISK_REPORT_CMD
if [[ -n "$risk" ]]; then more="$vcmd $full and $risk"; else more="$vcmd $full"; fi
{
  echo "Source changed since the last passing $vcmd run in $KS_ROOT, so this work isn't done yet."
  echo "Changed (first 5):"
  head -n 5 <<<"$changed" | sed 's/^/  - /'
  echo "Run: $vcmd $fast   ($more before review)."
  tdir=""; ka_val tdir VERIFY_STAMP_TRUSTED
  [[ -z "$tdir" ]] || echo "A pass counts only from a bare \`$vcmd $fast\` run as a Bash tool call, with nothing around it (VERIFY_STAMP_TRUSTED)."
  # A subagent can't tell the lead owns verify here (B-116, D-1 A); message only, the decision above is unchanged. Unparsable input adds nothing.
  [[ "$(jq -r '.hook_event_name // empty' <<<"$input" 2>/dev/null)" == SubagentStop ]] && echo "If your brief says the lead runs verify in this checkout, don't run it: say so in your final message and stop."
  echo "Fix failures and paste the final summary. If verify itself is broken, say so instead of retrying."
} >&2
exit 2
OLDHOOK
cat > "$WORK/old-text.sh" <<'OLDTEXT'
diff_untested() {  # the untested lines (R17): the items when untested.txt's fingerprint matches the tree, else unknown
  local f="$ROOT/.agent/verify/untested.txt" fp="" want="" line first=1 lab=${AV_REPO_LABEL:-}
  # in a workspace the record is the workspace root's, its items prefixed with the repo's name (workspace.sh)
  [[ -z "$lab" ]] || f="${AV_WS_ROOT:-$ROOT}/.agent/verify/untested.txt"
  [[ -f "$f" ]] && IFS= read -r want < "$f"
  kit_scope "$ROOT" && fp=$(kit_scope_fingerprint "$ROOT")
  if [[ "$fp" =~ $KIT_HEX64 && "$fp" == "$want" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      if (( first )); then first=0; continue; fi
      [[ -z "$lab" || "${line#* }" == "$lab/"* ]] || continue
      [[ -z "$line" ]] || printf -- '- untested: %s\n' "$line"
    done < "$f"
  else
    printf -- '%s\n' "- untested status is unknown until \`fast\` runs (its record is missing or doesn't match this tree)"
  fi
}
diff_collect() {  # one repo's (or checkout's) change facts, set in mode_diff's locals; ROOT and the cwd are that checkout
  local f lab e mod name stacks dl d2 cfg=$ROOT
  # a linked worktree, or a repo in a workspace, takes its base from the workspace root's config
  if kit_scope "$ROOT"; then cfg=$KS_CFG; fi
  base=$(base_ref "$ROOT" "$cfg"); mb=$(kit_merge_base "$ROOT" "$cfg" || true)
  files=""; n_files=0; n_risk=0; attn=""; deps=""; removed=""; unt=""; hooks=""; pkgs=""; applied=0; msec=""
  files=$(kc_changed_paths "$ROOT" ${mb:+"$mb"}) || fail_now 'at "changed files"'
  files=$(printf '%s\n' "$files" | kc_grep_v -v '^\.agent/' | kc_grep_v -Ev "$KIT_CACHE_EXCLUDE" | sort -u) \
    || fail_now 'at "changed files"'
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    n_files=$((n_files + 1))
    if lab=$(risk_label "$f"); then attn+="- **$lab**: \`$f\`"$'\n'; n_risk=$((n_risk + 1)); fi
    if kit_vendored "$ROOT" "$f"; then
      attn+="- **vendored code** (belongs upstream): \`$f\`"$'\n'; n_risk=$((n_risk + 1))
    fi
  done <<<"$files"

  # Each applied module: its targets for the affected packages, and its dependency changes since the merge-base.
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    mod=$(av_module_path "$e") || fail_now "at \"stack module $e\""
    name=${mod##*/}; name=${name%.sh}
    if [[ ! -f "$mod" || ! -x "$mod" ]]; then
      printf 'stack module %s: %s is missing or not executable\n' "$name" "$mod"
      fail_now "at \"stack module $name\""
    fi
    AV_STATE_DIR="$ROOT/.agent/verify/$name"
    mkdir -p "$AV_STATE_DIR" "$LOGDIR" || fail_now "at \"stack module $name\""
    AV_MAIN_DIR=$(main_root "$ROOT") || AV_MAIN_DIR=$ROOT
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" detect
    [[ "$AV_RC" == 1 ]] && continue
    av_exit_ok "$AV_RC" 0 || av_stack_fail "$name detect" "$AV_ERR" "$name detect exited $AV_RC"
    applied=$((applied + 1))
    av_targets "$mod" "$name" "$e" "$LOGDIR/stack-$name.targets"
    pkgs+=$(awk -F'\t' 'NF { printf "- `%s` — %s\n", $1, $2 }' "$LOGDIR/stack-$name.targets")$'\n'
    [[ -n "$mb" ]] || continue
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" deps-diff "$mb"
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name deps-diff" "$AV_ERR" "$name deps-diff exited $AV_RC"
    [[ "$AV_RC" != 0 ]] || deps+=$(awk -F'\t' '
      $2=="added"   {printf "- `%s`: added **%s** %s\n", $1, $3, $5}
      $2=="removed" {printf "- `%s`: removed **%s** (was %s)\n", $1, $3, $4}
      $2=="changed" {printf "- `%s`: **%s** %s → %s\n", $1, $3, $4, $5}
      $2=="new-package" {printf "- `%s`: new workspace package **%s**\n", $1, $3}' "$AV_OUT")$'\n'
    # the module's own Needs attention lines and section (design §3); exit 3: nothing
    av_attention_call "$mod" "$name" "$mb"
    while IFS= read -r f; do
      [[ -z "$f" ]] || { attn+="- **$name**: $f"$'\n'; n_risk=$((n_risk + 1)); }
    done <<<"$AV_ATT_LINES"
    [[ -z "$AV_ATT_SECT" ]] || msec+="$AV_ATT_SECT"$'\n'
  done <<<"$stacks"
  deps=${deps%$'\n'}; [[ "$deps" != *[![:space:]]* ]] && deps=""

  # A repo with no commits has no HEAD to compare with: not a failure, unlike a git error where HEAD exists
  dl=""
  if [[ -n "$mb" ]] || git -C "$ROOT" rev-parse --verify -q HEAD >/dev/null 2>&1; then
    dl=$(kc_nul_paths "$ROOT" 0 diff --name-only -z --diff-filter=D "${mb:-HEAD}" -- .) || fail_now 'at "changed files"'
    if [[ -n "$mb" ]]; then
      d2=$(kc_nul_paths "$ROOT" 0 diff --name-only -z --diff-filter=D "$mb"...HEAD -- .) || fail_now 'at "changed files"'
      dl+=$'\n'$d2
    fi
  fi
  removed=$(printf '%s\n' "$dl" | sort -u \
    | while IFS= read -r f; do [[ -n "$f" ]] && kit_protected_test "$ROOT" "$f" && echo "- \`$f\`"; done)
  [[ -n "$removed" ]] && n_risk=$((n_risk + 1))
  [[ -n "$deps" ]] && n_risk=$((n_risk + 1))

  if (( n_files )); then
    unt=$(diff_untested)
    [[ "$unt" == *unknown* ]] || n_risk=$((n_risk + $(diff_lines "$unt")))
  fi
  hooks=$(diff_hooks)
  n_risk=$((n_risk + $(diff_lines "$hooks")))

  level=NONE; (( n_files )) && level=LOW; (( n_risk )) && level=RISK
  return 0
}
diff_render() {  # diff_render <extra heading depth, "" or "#">: the report body from "Compared with" on
  local p=$1
  echo "Compared with \`${base:-?}\` (merge-base ${mb:0:10}). $n_files changed files."; echo
  if [[ -n "$attn$deps$removed$unt$hooks$msec${slots:-}" ]]; then
    echo "$p## Needs attention (put these first in the hand-off)"; echo
    [[ -n "$attn" ]] && printf '%s\n' "$attn"
    [[ -n "$deps" ]] && { echo "$p### Dependency changes"; echo "$deps"; echo; }
    [[ -n "$removed" ]] && { echo "$p### Test files deleted"; echo "$removed"; echo; }
    [[ -n "$unt" ]] && { printf '%s\n' "$unt"; echo; }
    [[ -n "$hooks" ]] && { printf '%s\n' "$hooks"; echo; }
    [[ -n "$msec" ]] && printf '%s\n' "$msec" | sed "s/^$(printf '\001')/$p### /"
    [[ -z "${slots:-}" ]] || { echo "$p### Capability slots"; diff_slot_md; echo; }
  fi
  if (( applied )); then
    echo "$p## Affected packages"; echo; printf '%s' "$pkgs"; echo
  fi
  if [[ -n "${DIFF_CMD:-}" ]]; then
    echo "$p## DIFF_CMD"; echo '```'; run_in "$ROOT" "$DIFF_CMD" 2>&1 | head -n 200; echo '```'; echo
  fi
  echo "$p## Changed files"; echo
  [[ -z "$files" ]] || printf -- '- %s\n' "${files//$'\n'/$'\n'- }"
  return 0
}
OLDTEXT
{ printf '\n'; cat "$WORK/old-text.sh"; } >> "$OLD/lib/verify/diff.sh" || bail "can't write the copy"
for f in diff_untested diff_collect diff_render; do
  want=$(bash -c '. "$1" && declare -f "$2"' _ "$WORK/old-text.sh" "$f")
  got=$(bash -c '. "$1" && declare -f "$2"' _ "$OLD/lib/verify/diff.sh" "$f")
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
TPL="$WORK/tpl"; new_git "$TPL"; rm -rf "$TPL/.git/hooks"
printf '/.agent/\n' > "$TPL/.gitignore"; g "$TPL" add -A; g "$TPL" commit -m base
# tree <web|workspace> <name> [<config line>...]: TOP, with REPOS (clean, on main) and PFX, what a repo's paths start
# with in the change list
tree() {
  local m=$1 r c; TOP="$WORK/trees/$1-$2"; shift 2
  [[ ! -e "$TOP" ]] || bail "$TOP is there already"
  if [[ "$m" == web ]]; then REPOS=("$TOP") PFX=("") c="$TOP/.kit/mock.conf"
  else REPOS=("$TOP/src/a" "$TOP/src/b") PFX=(src/a/ src/b/) c="$TOP/.wskit/kit.conf"; fi
  for r in "${REPOS[@]}"; do mkdir -p "${r%/*}"; cp -R "$TPL" "$r" || bail "can't make the repo $r"; done
  mkdir -p "${c%/*}"; printf '%s\n' BASE_BRANCH=main "$@" > "$c" || bail "$c"
  [[ "$m" != web ]] || { g "$TOP" add -A; g "$TOP" commit -m config; }
}
branch() { local r; for r in "${REPOS[@]}"; do g "$r" add -A; g "$r" commit --allow-empty -m base; g "$r" switch -c feat; done; }

# ---- Running the code under test ------------------------------------------------------------------------------------------
LOAD='. "$1/lib/adapter.sh" && . "$1/lib/common.sh" && . "$1/lib/kit-common.sh" || exit 99'
printf '%s\n' 'set -uo pipefail' "$LOAD" 'declare -F "$2" >/dev/null || { echo "no function $2" >&2; exit 98; }' 'shift; "$@"' > "$WORK/call.sh"
show() { (( ! SHOW )) || { printf '\n$ %s (%s): exit %s\n' "$1" "$LOC" "$rc"; cat -v "$WORK/o" "$WORK/e"; }; }
lib() {  # lib <function> <args...>: as a hook loads the libraries, $IN on stdin; stdout in $WORK/o, exit in $rc
  env LC_ALL="$LOC" KIT_ADAPTER="$A" bash "$WORK/call.sh" "$CORE" "$@" >"$WORK/o" 2>"$WORK/e" <"$IN"; rc=$?
  out=$(cat -v "$WORK/o" "$WORK/e"); show "$*"
}
IN=/dev/null
gate() {  # gate [<core>]: the Stop hook at $TOP; stderr in $WORK/gate and, readable, in $out, exit in $rc
  local p; p=$(jq -n --arg cwd "$TOP" '{hook_event_name: "Stop", stop_hook_active: false, cwd: $cwd, background_tasks: []}') || bail "jq"
  (cd "$TOP" && LC_ALL="$LOC" KIT_ADAPTER="$A" "${1:-$CORE}/hooks/kit-require-verify.sh" >"$WORK/o" 2>"$WORK/gate" <<<"$p"); rc=$?
  : > "$WORK/e"; out=$(cat -v "$WORK/gate"); (( ! SHOW )) || printf '\n$ Stop in %s: exit %s\n%s\n' "$TOP" "$rc" "$out"
}
# av <mode> [<core>]: agent-verify at $TOP; its output in $WORK/term, the report in $WORK/rep, exit in $rc. Only the
# colours agent-verify itself uses on its first and last lines are taken out, never the \x1b[31m of a name.
av() {
  local r="$TOP/.agent/change-report.md"; rm -f "$r" "$WORK/rep"
  (cd "$TOP" && LC_ALL="$LOC" KIT_ADAPTER="$A" "${2:-$CORE}/bin/agent-verify" "$1" </dev/null >"$WORK/raw" 2>&1); rc=$?
  sed $'1s/\x1b\\[2m//; 1s/\x1b\\[0m$//; $s/\x1b\\[1;32m//; $s/\x1b\\[0m//' "$WORK/raw" > "$WORK/term"
  : > "$WORK/rep"; [[ ! -f "$r" ]] || cp "$r" "$WORK/rep"
  out=$(cat -v "$WORK/term" "$WORK/rep"); (( ! SHOW )) || printf '\n$ agent-verify %s in %s: exit %s\n%s\n' "$1" "$TOP" "$rc" "$out"
}
same() {  # same <case> <file> <file wanted>: byte for byte
  if cmp -s "$2" "$3"; then ok; else out="got (<) and wanted (>):"$'\n'"$(diff "$2" "$3" | cat -v)"; bad "$1"; fi
}
# picked <case> <file> <prefix> <wanted>...: the lines of the file that start with the prefix are those, in any order
picked() {
  local w=$1 f=$2 p=$3; shift 3
  # the capability slot lines (e2e, stack) name no file
  P=$p awk 'index($0, ENVIRON["P"]) == 1 && !/^- \*\*(e2e|stack): /' "$f" | sort > "$WORK/got"
  { (( $# == 0 )) || printf '%s\n' "$@"; } | sort > "$WORK/want"
  same "$w" "$WORK/got" "$WORK/want"
}
clean() {  # clean <case> <file>: no control byte but the newlines
  local t; t=$(<"$2")
  if [[ -n "$t" && "$t" != *$CLASS* ]]; then ok; else out=$(cat -v "$2"); bad "$1: holds no control byte"; fi
}

# ==== kc_print_path ========================================================================================================
kit web plain
: > "$WORK/in"; : > "$WORK/exp"
row() { printf '%s\n' "$1" >> "$WORK/in"; printf '%s\n' "$2" >> "$WORK/exp"; }
for i in "${!CTL[@]}"; do
  c=${CTL[i]} x="\\x${HEX[i]}"
  row "$c" "$x"; row "a${c}b" "a${x}b"; row "$c$c" "$x$x"; row "\\$c" "\\$x"; row "$ACC$c$ACC" "$ACC$x$ACC"
  for b in $'\xe9' $'\xc3' $'\xff' $'\x80' $'\xf0\x9f'; do
    row "d$b$c.ts" "d$b$x.ts"; row "$b$c$c" "$b$x$x"; row "$c$b$c$ACC" "$x$b$x$ACC"
  done
done
for (( i = 32; i < 256; i++ )); do
  (( i != 127 )) || continue
  printf -v h '%02x' "$i"; printf -v c '%b' "\\x$h"; row "$c" "$c"; row "a${c}b" "a${c}b"
done
for n in '' ' ' 'a  b ' '-n' '\n' '\x01' 'a\nb' '%s\t' '*' "caf$ACC" $'\xe9'; do row "$n" "$n"; done
row $'\x1b[31mred\x1b[0m' '\x1b[31mred\x1b[0m'; row $'a\\nb\x01' 'a\nb\x01'
sed -f "$WORK/esc.sed" "$WORK/in" > "$WORK/ref"; cmp -s "$WORK/ref" "$WORK/exp" || bail "the reference escape is wrong"
for LOC in "${LOCS[@]}"; do
  IN="$WORK/in"; lib kc_print_path; IN=/dev/null
  code "kc_print_path, $LOC: exits 0" 0
  same "kc_print_path, $LOC: every control byte, and nothing else, is escaped" "$WORK/o" "$WORK/exp"
  if [[ ! -s "$WORK/e" ]]; then ok; else bad "kc_print_path, $LOC: nothing on stderr"; fi
done
LOC=C

RANDOM=$SEED
JP=""
join_pieces() {  # join_pieces <most> <piece...>: JP, one to <most> of them. No subshell: RANDOM stays seeded
  local i k=$((1 + RANDOM % $1)); shift; local -a ps=("$@")
  JP=""; for (( i = 0; i < k; i++ )); do JP+=${ps[RANDOM % ${#ps[@]}]}; done
}
: > "$WORK/in"; n=0
for (( i = 0; i < 1500; i++ )); do
  join_pieces 9 "${CTL[@]}" "${CTL[@]}" $'\xe9' $'\xc3' $'\xff' "$ACC" $'\xe2\x82\xac' "\\" '\x01' '\n' x '[31m' ' ' '%' "'" '"'
  printf '%s\n' "$JP" >> "$WORK/in"; [[ "$JP" != *$CLASS* ]] || n=$((n + 1))
done
sed -f "$WORK/esc.sed" "$WORK/in" > "$WORK/exp"
echo "# kc_print_path: 1500 generated names, $n with a control byte"
if (( n >= 1000 )); then ok; else out=$n; bad "enough generated names have a control byte"; fi
for LOC in "${LOCS[@]}"; do
  IN="$WORK/in"; lib kc_print_path; IN=/dev/null
  same "[PROPERTY] kc_print_path, $LOC, seed $SEED: generated names" "$WORK/o" "$WORK/exp"
done
LOC=C

{
  printf '%s\n' "$LOAD"
  cat <<'EOF'
s() { printf '%s %s %s %s\n' "$-" "$SHELLOPTS" "$(declare -p LC_ALL 2>/dev/null || echo unset)" "${#ACCENT}"; }
a=$(s); kc_print_path <"$2" >"$3" 2>/dev/null; r=$?; b=$(s)
printf 'exit %s, length %s, ' "$r" "${#ACCENT}"
if [[ "$a" == "$b" ]]; then echo same; else printf 'before: %s, after: %s\n' "$a" "$b"; fi
EOF
} > "$WORK/state.sh"
for v in "-u LC_ALL" LC_ALL=C ${UTF:+"LC_ALL=$UTF"} ${UTF:+"-u LC_ALL LANG=$UTF"}; do
  len=2; [[ "$v" != *=* || "$v" == LC_ALL=C ]] || len=1
  read -ra ev <<<"$v"
  got=$(env "${ev[@]}" ACCENT="$ACC" KIT_ADAPTER="$A" bash "$WORK/state.sh" "$CORE" "$WORK/in" "$WORK/o" 2>&1)
  eq "kc_print_path, env $v: the caller's locale and options stay" "$got" "exit 0, length $len, same"
  same "kc_print_path, env $v: the names" "$WORK/o" "$WORK/exp"
done

# ==== R12: the Stop hook and the report =====================================================================================
SETS=(bytes mixed); if [[ -n "$RAW" ]]; then SETS+=(invalid); fi
for m in web workspace; do for set in "${SETS[@]}"; do
  case $set in  # N the names as they are, S as they are printed; five each, since the gate shows five
    bytes)
      N=($'a\x1b[31mb' $'a\x01b' $'a\tb' $'a\x1fb' $'a\x7fb')
      S=('a\x1b[31mb' 'a\x01b' 'a\x09b' 'a\x1fb' 'a\x7fb') ;;
    mixed)
      N=($'a\nb\x02c' 'l\x01t' $'\t' "$ACC"$'\r' $'q\\\x0b')
      S=('a\nb\x02c' 'l\x01t' '\x09' "$ACC"'\x0d' 'q\\x0b') ;;
    invalid)
      N=($'d\xe9\x01\x01' $'b\xff\x01' $'\xc3\x1b[31m' $'\xe9\x7f\x7f' $'e\xc3\x01\x02')
      S=($'d\xe9''\x01\x01' $'b\xff''\x01' $'\xc3''\x1b[31m' $'\xe9''\x7f\x7f' $'e\xc3''\x01\x02') ;;
  esac
  kit "$m" plain

  tree "$m" "gate-$set"; branch; r=${REPOS[0]} p=${PFX[0]}
  for n in "${N[@]}"; do put "$r/$n"; done
  for LOC in "${LOCS[@]}"; do
    [[ "$m $set" != "workspace invalid" || "$LOC" == C ]] || continue
    l="R12 $m, $set, $LOC, the gate"; rm -rf "$TOP/.agent"
    gate; code "$l: unverified work blocks the stop" 2
    REP=(); for n in "${S[@]}"; do REP+=("  - $p$n"); done
    picked "$l: the changed files" "$WORK/gate" "  - " "${REP[@]}"
    clean "$l" "$WORK/gate"
    lib kit_changed_source "$TOP"; for n in "${N[@]}"; do printf '%s\n' "$p${n//$'\n'/\\n}"; done | sort > "$WORK/want"
    sort "$WORK/o" > "$WORK/got"; same "$l: R13: the list itself holds the exact names" "$WORK/got" "$WORK/want"
    lib kit_stamp_write "$TOP"; code "$l: the stamp is written" 0
    gate; code "$l: the stamped tree passes" 0
    put "$r/${N[1]}"; gate; code "$l: an edit after the stamp blocks the stop" 2
  done

  LOC=C; tree "$m" "report-$set" VENDORED_PATHS=third_party; r=${REPOS[0]} p=${PFX[0]}
  for n in "${N[@]}"; do put "$r/tests/$n.test.ts"; done
  branch
  for n in "${N[@]}"; do put "$r/migrations/$n.ts"; put "$r/third_party/$n.js"; rm -- "$r/tests/$n.test.ts" || bail "rm"; done
  av fast; code "R12 $m, $set: fast passes and records the untested files (precondition)" 0
  { for n in "${N[@]}"; do n=${n//$'\n'/\\n}; printf 'file %s\n' "${p}migrations/$n.ts" "${p}third_party/$n.js" "${p}tests/$n.test.ts"; done; } | sort > "$WORK/want"
  tail -n +2 "$TOP/.agent/verify/untested.txt" | sort > "$WORK/got"
  same "R13 $m, $set: the untested record holds the exact names" "$WORK/got" "$WORK/want"
  REP=() TERM_LINES=() pre=""; [[ "$m" == web ]] || pre="src/a: "
  for n in "${S[@]}"; do
    REP+=("- **database migrations**: \`migrations/$n.ts\`" "- **vendored code** (belongs upstream): \`third_party/$n.js\`" "- \`tests/$n.test.ts\`")
    TERM_LINES+=("$pre- database migrations: migrations/$n.ts" "$pre- vendored code (belongs upstream): third_party/$n.js" "$pre- tests/$n.test.ts")
    for f in "migrations/$n.ts" "third_party/$n.js" "tests/$n.test.ts"; do REP+=("- untested: file $p$f" "- $f"); done
  done
  for LOC in "${LOCS[@]}"; do
    l="R12 $m, $set, $LOC, the report"
    av diff; code "$l: diff passes" 0
    picked "$l: every line that names a file" "$WORK/rep" "- " "${REP[@]}"; clean "$l" "$WORK/rep"
    picked "$l, the terminal: every line that names a file" "$WORK/term" "$pre- " "${TERM_LINES[@]}"; clean "$l, the terminal" "$WORK/term"
    # 5 migrations, 5 vendored, the deleted tests as one, 15 untested
    picked "$l: the counts and the level" "$WORK/term" "CHANGE REPORT: " "CHANGE REPORT: RISK  (15 files, 26 needing attention)"
    if [[ "$set" != invalid || "$LOC" == C ]]; then
      cp "$WORK/term" "$WORK/new-term"; cp "$WORK/rep" "$WORK/new-rep"; av diff "$OLD"
      if [[ $(<"$WORK/rep") == *$CLASS* ]]; then ok; else bad "$l: 0.8.3's holds a control byte (control)"; fi
      sed -f "$WORK/esc.sed" "$WORK/rep" > "$WORK/exp"; same "$l is 0.8.3's, escaped" "$WORK/new-rep" "$WORK/exp"
      sed -f "$WORK/esc.sed" "$WORK/term" > "$WORK/exp"; same "$l, the terminal, is 0.8.3's, escaped" "$WORK/new-term" "$WORK/exp"
    fi
  done
  LOC=C
done; done

# A repo directory's name is part of what the gate prints in a workspace
kit workspace plain; tree workspace repo-name; mv "$TOP/src/b" "$TOP/src/c"$'\x1b[31m' || bail "mv"
put "$TOP/src/c"$'\x1b[31m/new.ts'
gate; code "R12 workspace, a control byte in a repo's name: the stop is blocked" 2
picked "R12 workspace, a control byte in a repo's name: escaped" "$WORK/gate" "  - " '  - src/c\x1b[31m/new.ts'
clean "R12 workspace, a control byte in a repo's name" "$WORK/gate"

# ==== R13: what matches a name sees it as it is ===============================================================================
# "esc" and a?b would match the printed form too, or only that, if a matcher were given it
CONF=("RISK_PATHS='ctl=[[:cntrl:]] esc=[\\]x01'" $'VENDORED_PATHS=v\x01d' "PROTECTED_TESTS='spec/a?b.ts'")
for m in web workspace; do
  kit "$m" plain; tree "$m" matchers "${CONF[@]}"; r=${REPOS[0]}; pre=""; [[ "$m" == web ]] || pre="src/a: "
  for n in $'a\x01b' $'a\tb' $'a\x01\x01b' 'a\x01b'; do put "$r/spec/$n.ts"; done
  branch; rm -r "$r/spec"
  put "$r/lib/"$'one\x01.ts'; put "$r/lib/"$'del\x7f.ts'; put "$r/lib/lit\\x01.ts"; put "$r/lib/plain.ts"
  put "$r/"$'v\x01d/x.js'; put "$r/"$'v\x01e/x.js'; put "$r/v\\x01d/x.js"
  put "$r/node_modules/"$'n\x01.js'; put "$r/"$'__pycache__/n\x01.txt'
  CT=('lib/one\x01.ts' 'lib/del\x7f.ts' 'v\x01d/x.js' 'v\x01e/x.js' 'spec/a\x01b.ts' 'spec/a\x09b.ts' 'spec/a\x01\x01b.ts')
  ES=('lib/lit\x01.ts' 'v\x01d/x.js' 'spec/a\x01b.ts')
  REP=(); for n in "${CT[@]}"; do REP+=("- **ctl**: \`$n\`" "- $n"); done; for n in "${ES[@]}"; do REP+=("- **esc**: \`$n\`" "- $n"); done
  REP+=("- lib/plain.ts" '- **vendored code** (belongs upstream): `v\x01d/x.js`' '- `spec/a\x01b.ts`' '- `spec/a\x09b.ts`'
    "- untested status is unknown until \`fast\` runs (its record is missing or doesn't match this tree)")
  for LOC in "${LOCS[@]}"; do
    l="R13 $m, $LOC"; av diff; code "$l: diff passes" 0
    picked "$l: labels, vendored code and deleted tests go by the exact name" "$WORK/rep" "- " "${REP[@]}"
    picked "$l: the counts" "$WORK/term" "CHANGE REPORT: " "CHANGE REPORT: RISK  (11 files, 12 needing attention)"
  done
  LOC=C

  # the exclude: a changed file whose name it matches isn't source, whatever its printed form is
  kit "$m" exclude 'FINGERPRINT_EXCLUDE=[[:cntrl:]]'; tree "$m" exclude; r=${REPOS[0]}; put "$r/"$'a\x01b.ts'; put "$r/"$'t\tb.ts'
  gate; code "R13 $m: only files the exclude matches: the stop passes" 0
  put "$r/a\\x01b.ts"; gate; code "R13 $m: a name that only prints alike blocks the stop" 2
  picked "R13 $m: and is the one listed" "$WORK/gate" "  - " "  - ${PFX[0]}a\\x01b.ts"
  kit "$m" exclude-printed 'FINGERPRINT_EXCLUDE=[\]x01'; tree "$m" exclude-printed; r=${REPOS[0]}; put "$r/a\\x01b.ts"
  gate; code "R13 $m, an exclude for the printed form: its file is left out" 0
  put "$r/"$'a\x01b.ts'; gate; code "R13 $m, an exclude for the printed form: a control byte isn't matched by it" 2
  picked "R13 $m, an exclude for the printed form: the file is listed" "$WORK/gate" "  - " "  - ${PFX[0]}a\\x01b.ts"
done

# ==== [PROPERTY] R12, R13: 0.8.3's output, with the control bytes escaped =======================================================
# "plain" names have no control byte (a newline prints as \n), so there the output is 0.8.3's own. "ctl" names have some; no
# invalid UTF-8 there, since 0.8.3's report lost a byte of such a name in a UTF-8 locale (B-145).
PLAIN=(a b x- "$ACC" $'\n' '\n' '\x01' '\x1b[31m' "\\" '"' "'" ' ' '  ' - -- '%s' '&' '|' '*' '$x' '#' $'\xe2\x82\xac')
WITH=(a b "$ACC" $'\n' '\n' '\x01' "\\" ' ' - '&' $'\x01' $'\x1b[31m' $'\t' $'\r' $'\x7f' $'\x1f' $'\x08')
[[ -z "$RAW" ]] || PLAIN+=($'\xe9' $'\xff' $'\xc3' $'\x9b')
n_plain=0 n_ctl=0 seen=""
for m in web workspace; do for (( t = 0; t < 18; t++ )); do
  kind=plain; (( t % 3 != 2 )) || kind=ctl
  kit "$m" plain; tree "$m" "prop-$t" VENDORED_PATHS=third_party
  declare -A USED=(); FILES=()
  while (( t > 0 && ${#FILES[@]} < 7 )); do
    if [[ "$kind" == plain ]]; then join_pieces 5 "${PLAIN[@]}"; else join_pieces 5 "${WITH[@]}"; fi
    k=${JP//$'\n'/\\n}; [[ -z "${USED["$k"]+x}" ]] || continue
    USED["$k"]=1; r=${REPOS[RANDOM % ${#REPOS[@]}]}
    case $((${#FILES[@]} % 7)) in
      0) f="$r/migrations/$JP.ts" ;; 1) f="$r/third_party/$JP" ;; 2) f="$r/tests/$JP.test.ts"; put "$f" ;; 3) f="$r/$JP" ;;
      4) f="$r/lib/$JP.ts"; put "$f" ;; 5) f="$r/d/$JP/$JP" ;; 6) f="$r/s-$JP" ;;
    esac
    FILES+=("$f")
    if [[ "$JP" == *$CLASS* ]]; then n_ctl=$((n_ctl + 1)); else n_plain=$((n_plain + 1)); fi
  done
  branch
  for i in "${!FILES[@]}"; do if (( i == 2 )); then rm -- "${FILES[i]}" || bail "rm"; else put "${FILES[i]}"; fi; done
  if (( t % 4 == 1 )); then for r in "${REPOS[@]}"; do g "$r" add -A; g "$r" commit --allow-empty -m feat; done; fi
  if (( t % 5 != 4 )); then  # the untested record, as fast writes it; without one its status is unknown
    lib kit_fingerprint "$TOP"; code "[PROPERTY] $m tree $t: a fingerprint" 0; mkdir -p "$TOP/.agent/verify"; cp "$WORK/o" "$WORK/rec"
    lib kit_changed_source "$TOP"; { cat "$WORK/rec"; sed 's/^/file /' "$WORK/o"; } > "$TOP/.agent/verify/untested.txt"
  fi
  if (( t == 3 )); then lib kit_stamp_write "$TOP"; code "[PROPERTY] $m tree $t: stamped" 0; fi
  for LOC in "${LOCS[@]}"; do
    l="[PROPERTY] $m, seed $SEED, tree $t ($kind), $LOC"
    gate "$OLD"; was=$rc; sed -f "$WORK/esc.sed" "$WORK/gate" > "$WORK/exp"
    [[ "$kind" == ctl ]] || cmp -s "$WORK/gate" "$WORK/exp" || bail "$l: a plain name has a control byte"
    gate; code "$l: the gate's exit" "$was"; same "$l: the gate's message" "$WORK/gate" "$WORK/exp"; seen+=" gate$rc"
    av diff "$OLD"; was=$rc
    sed -f "$WORK/esc.sed" "$WORK/term" > "$WORK/exp"; sed -f "$WORK/esc.sed" "$WORK/rep" > "$WORK/exp-rep"
    av diff; code "$l: diff's exit" "$was"; same "$l: diff's output" "$WORK/term" "$WORK/exp"; same "$l: the report" "$WORK/rep" "$WORK/exp-rep"
    seen+=" $(sed -n 's/^CHANGE REPORT: \([A-Z]*\).*/\1/p' "$WORK/term")"
  done
  LOC=C
done; done
echo "# generated names: $n_plain without a control byte, $n_ctl with one"
if (( n_plain >= 100 && n_ctl >= 40 )); then ok; else out="$n_plain, $n_ctl"; bad "enough generated names"; fi
for w in NONE RISK gate0 gate2; do
  if [[ "$seen " == *" $w "* ]]; then ok; else out="seen:$seen"; bad "the generated trees include one that gives $w (seed $SEED)"; fi
done

finish
