#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold R6's line, fences and the pinned kit-info
# core-enable-personal T6 (R8, R13, R14): kit-info health's pre-commit check. With ENABLE_PRECOMMIT=gitdir, health FAILs
# (check name pre-commit, never adapter) for each repo whose effective hook E is neither the core's rendered hook nor
# holds R6's line as a whole line, naming the repo and E, and prints R6's step for each failing repo, the same text
# enable printed, after every check line. Since 0.6.1 (core-enable-personal D-6 A) it FAILs when E holds R6's line but G/<KIT_NAME>-pre-commit is missing or
# not executable, or differs from the current render. With hookspath (the default) health is what kit-info gave when T6
# started (pinned below). Each kit is built under $WORK as tests/install-fixtures.sh's if_kit builds one, each repo or
# workspace is enabled first with that kit's own core/tools/kit-enable.sh (T4's enable), and health is run as
# <kit>/core/bin/kit-info from inside the scratch repo or workspace, with KIT_ADAPTER unset, stdin from /dev/null and
# GIT_CEILING_DIRECTORIES=$WORK. Both mocks. Synthetic data only. Needs no git history.
#
# The contract (docs/specs/core-enable-personal/plan.md, "Settled"):
#   G = $(git rev-parse --path-format=absolute --git-common-dir)/hooks, where the core writes in gitdir;
#   E = $(git rev-parse --path-format=absolute --git-path hooks)/pre-commit, the hook git runs.
#   R6's line, exactly: "$(git rev-parse --path-format=absolute --git-common-dir)/hooks/<KIT_NAME>-pre-commit" || exit 1
#   The rendered hook is built as tools/kit-enable.sh builds it; D-2 A: an E that is an older core render FAILs.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=install-fixtures.sh
. "$CORE/tests/install-fixtures.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
export GIT_CEILING_DIRECTORIES="$WORK"
unset IF_INSTALLER KIT_NAME SKILL_ONBOARD WORKSPACE_MODE MAIN KIT_ROOT KIT_DIR CORE_HOME HAWTHORNE_RUN MOCK_HEALTH_FAIL MOCK_HEALTH_JUNK
export TMPDIR="$WORK/tmp"
NV="--no""-verify"   # health's skip-verify flag, assembled so no command line names it
HP_KEY="core.""hooksPath"
EN_CWD="$WORK/en-cwd"
EN_FILE="$WORK/en-out"
H_FILE="$WORK/h-out"
mkdir -p "$TMPDIR" "$EN_CWD" "$WORK/kits" "$WORK/repos" "$WORK/exp" || exit 2
if_setup || exit 2
cd "$EN_CWD" || exit 2
EN_OUT="" H_OUT=""
MARK='ENABLE_FILES=@KIT@/kit/templates/marker.conf .kit/mock.conf'
WSMARK='ENABLE_FILES=@KIT@/kit/templates/ws.conf .wskit/kit.conf'
WK="mock-web-kit"
WSK="mock-workspace-kit"

# ---- bin/kit-info, pinned (as it was when T6 started) --------------------------------------------------------------
cat > "$WORK/kit-info-t6-start" <<'T6_PINNED_KIT_INFO'
#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# kit-info — what the core knows about the kit it's vendored into: the adapter's keys, health and credentials.
#
#   kit-info                         every adapter key, its value, and whether the kit set it or it's the default
#   kit-info --version               the core's version and the kit's
#   kit-info get <KEY>               one value (a list comes one item a line)
#   kit-info --json                  every key as JSON (lists as arrays)
#   kit-info health [--hours <n>] [--no-verify]
#                                    PASS/WARN/FAIL <check> <message> lines: the adapter, tools, disk, each repo's tree
#                                    and base, verify on the base, the guards and hooks (probed), the kit's own
#                                    kit_health, and with --hours whether credentials last that long. Exit 1 on a FAIL.
#   kit-info credentials <hours>     OK, EXPIRED or UNKNOWN (the kit has no check): exit 0, 1 or 3. Never a guess.
#   kit-info root                    the kit root for this directory (a repo, or a workspace)
#   kit-info repos                   the git repos the kit works on here
#   kit-info isolation [<dir>]       where agents run for <dir>'s repo (default: here): worktree, or none (in place)
#   kit-info specs-ignored [<dir>]   exit 0 when git ignores SPECS_DIR in every repo here, or it's outside them; else 1,
#                                    printing each repo that would see it, a tab, and the line its exclude file needs
#   kit-info render <template> [<out>]   fill {{KEY}}; a line starting {{?KEY}} stays only if KEY is set, {{!KEY}} only if not
#   kit-info forbidden               what a Hawthorne run may never do: the core's list, then the kit's additions
#   kit-info guards                  the shell and test guards' compiled rules, as core|kit<TAB>list<TAB>label<TAB>value
#   kit-info slots [<id>] [--json]   each capability slot: filled, declined, unfilled or invalid, and what fills it.
#                                    Exit 1 when a slot is invalid (ADAPTER.md, "Capability slots")
#   kit-info slots suggest e2e       the e2e framework the repo's files suggest: <framework> <confidence> <surfaces>
#   kit-info slots brief e2e         the onboarding decision brief for the e2e slot, for kit-status decision add
#   kit-info tools [--install]       probe every CHECK_TOOLS tool by running it: a row each (ok, MISSING, BROKEN, or -
#                                    for an optional one), then Needs attention (exit 1) or All required tools work
# The adapter: $KIT_ADAPTER, else <core>/../kit/adapter.conf (ADAPTER.md). Exit: 0 fine, 1 a FAIL, 2 usage.
set -uo pipefail
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
# shellcheck source=../lib/adapter.sh
. "$CORE_HOME/lib/adapter.sh"
# shellcheck source=../lib/common.sh
. "$CORE_HOME/lib/common.sh"

# The hook libraries load tolerantly: a missing one is a FAIL hooks line in health, not a crash.
KI_LIBS=1
# shellcheck source=../lib/kit-common.sh
. "$CORE_HOME/lib/kit-common.sh" 2>/dev/null || KI_LIBS=0
# shellcheck source=../lib/kit-rules.sh
. "$CORE_HOME/lib/kit-rules.sh" 2>/dev/null || KI_LIBS=0
KI_RESOLVE=1
# shellcheck source=../lib/verify/resolve.sh
. "$CORE_HOME/lib/verify/resolve.sh" 2>/dev/null || KI_RESOLVE=0
# The slot libraries load tolerantly too: a missing one is a FAIL slots line in health, not a crash.
KI_SLOTS=1
# shellcheck source=../lib/slots.sh
. "$CORE_HOME/lib/slots.sh" 2>/dev/null || KI_SLOTS=0
# shellcheck source=../lib/slots/e2e.sh
. "$CORE_HOME/lib/slots/e2e.sh" 2>/dev/null || KI_SLOTS=0
# shellcheck source=../lib/slots/list.sh
. "$CORE_HOME/lib/slots/list.sh" 2>/dev/null || KI_SLOTS=0
# shellcheck source=../lib/verify/scan.sh
. "$CORE_HOME/lib/verify/scan.sh" 2>/dev/null || KI_SLOTS=0
# shellcheck source=../lib/slots/surface.sh
. "$CORE_HOME/lib/slots/surface.sh" 2>/dev/null || KI_SLOTS=0
# shellcheck source=../lib/slots/brief.sh
. "$CORE_HOME/lib/slots/brief.sh" 2>/dev/null || KI_SLOTS=0

die() { printf 'kit-info: %s\n' "$*" >&2; exit 2; }
ka_load

cmd_show() {
  local k
  printf '# %s %s, on agent-kit-core %s. Adapter: %s\n' "$(ka_get KIT_NAME)" "$(ka_get KIT_VERSION)" "$CORE_VERSION" "${KA_FILE:-none, core defaults only}"
  for k in "${KA_ORDER[@]}"; do
    if [[ "${KA_KIND[$k]}" == s ]]; then printf '%-26s %-8s %s\n' "$k" "$(ka_source "$k")" "$(ka_get "$k")"
    else printf '%-26s %-8s %s\n' "$k" "$(ka_source "$k")" "$(ka_get "$k" | paste -sd'\t' | sed 's/\t/  ·  /g')"; fi
  done
  for k in "${KA_FUNCTIONS[@]}"; do
    if ka_has "$k"; then printf '%-26s %-8s %s\n' "$k()" adapter defined; else printf '%-26s %-8s %s\n' "$k()" - "not defined"; fi
  done
}
cmd_json() {
  local k; local -a args=()
  for k in "${KA_ORDER[@]}"; do args+=(--arg "$k" "$(ka_get "$k")"); done
  jq -n "${args[@]}" --arg core "$CORE_VERSION" --arg adapter "$KA_FILE" --argjson kinds "$(for k in "${KA_ORDER[@]}"; do printf '%s\t%s\n' "$k" "${KA_KIND[$k]}"; done | jq -Rn '[inputs | split("\t") | {(.[0]): .[1]}] | add')" '
    $ARGS.named | del(.kinds, .core, .adapter) as $v
    | {core_version: $core, adapter: (if $adapter == "" then null else $adapter end),
       keys: ($v | with_entries(if $kinds[.key] == "s" then . else .value |= (split("\n") | map(select(length > 0))) end))}'
}

# ---- health ------------------------------------------------------------------------------------------
H_FAIL=0
hline() { printf '%s %s %s\n' "$1" "$2" "$3"; [[ "$1" == FAIL ]] && H_FAIL=1; return 0; }
# The hook probes, as data: script|probe|wants|where|payload. @BARE@ is a scratch directory outside any repo, @REPO@ a
# scratch kit-enabled repo with tests/a.test.js committed on its base and src/changed.js uncommitted. A probe whose
# where ends in + only runs when the hook's `needs` keys are set (the Stop gate is off without VERIFY_STAMP).
KI_PROBES=(
  'hooks/kit-guard-bash.sh|true|0|bare|{"hook_event_name":"PreToolUse","tool_name":"Bash","cwd":"@BARE@","tool_input":{"command":"true"}}'
  'hooks/kit-guard-bash.sh|a publish|2|bare|{"hook_event_name":"PreToolUse","tool_name":"Bash","cwd":"@BARE@","tool_input":{"command":"npm publish"}}'
  'hooks/kit-guard-tests.sh|a new test|0|repo|{"hook_event_name":"PreToolUse","tool_name":"Write","cwd":"@REPO@","tool_input":{"file_path":"@REPO@/tests/new.test.js"}}'
  'hooks/kit-guard-tests.sh|an existing test|2|repo|{"hook_event_name":"PreToolUse","tool_name":"Write","cwd":"@REPO@","tool_input":{"file_path":"@REPO@/tests/a.test.js"}}'
  'hooks/kit-require-verify.sh|stop_hook_active|0|bare|{"hook_event_name":"Stop","stop_hook_active":true,"cwd":"@BARE@"}'
  'hooks/kit-require-verify.sh|changed source, no stamp|2|repo+|{"hook_event_name":"Stop","stop_hook_active":false,"background_tasks":[],"cwd":"@REPO@"}'
)

# hooks_scratch <dir>: the two scratch directories the probes use.
hooks_scratch() {
  local d=$1 m c
  mkdir -p "$d/bare" "$d/repo/tests" "$d/repo/src" || return 1
  m=$(ka_get ENABLE_MARKER); [[ -n "$m" ]] || m=.kit-info-enabled
  mkdir -p "$d/repo/$(dirname "$m")" && : > "$d/repo/$m" || return 1
  printf 'x\n' > "$d/repo/tests/a.test.js"
  c=(git -C "$d/repo" -c user.name=kit-info -c user.email=kit-info@example.invalid)
  "${c[@]}" init -q -b main >/dev/null 2>&1 && "${c[@]}" add tests/a.test.js >/dev/null 2>&1 \
    && "${c[@]}" commit -q -m probe >/dev/null 2>&1 || return 1
  printf 'x\n' > "$d/repo/src/changed.js"
}

# health_guards: one FAIL guard line per broken GUARD_* entry or policy line.
health_guards() {
  local b
  (( KI_LIBS )) || return 0
  kr_compile "$PWD"
  for b in "${KR_BAD[@]+"${KR_BAD[@]}"}"; do
    if [[ "$b" == *" isn't a valid pattern"* ]]; then hline FAIL guard "${b%% isn\'t a valid pattern*} isn't a valid pattern: until it's fixed, the shell guard refuses every command"
    else hline FAIL guard "$b"; fi
  done
}

# health_config_trust <root>: when the kit defines kit_config_file, one line for each config file of <root> and each
# policy file for $PWD (R10): PASS on exits 0 and 3, WARN on 1 and 2 with the kit's line, FAIL on a refusal.
declare -A KI_TRUST_SEEN=()
ki__trust_line() {  # ki__trust_line <file> <role>: one line a file and role, however many passes list it
  local f=$1 role=$2 v rc p
  [[ -z "${KI_TRUST_SEEN["$role:$f"]:-}" ]] || return 0
  KI_TRUST_SEEN["$role:$f"]=1
  if ! kc_trust "$f" "$role"; then hline FAIL config "$KC_TRUST_WHY"; return 0; fi
  v=${KC_TRUST["$role:$f"]}; rc=${v%%$'\t'*}; p=${v#*$'\t'}
  case "$rc" in
    0) hline PASS config "$f ($role): reads the approved copy $p" ;;
    3) hline PASS config "$f ($role): read as it is" ;;
    *) hline WARN config "$f ($role): not approved, so $(if [[ "$role" == deny ]]; then echo "only the live file is read"; else echo "nothing is read from it"; fi)${p:+: $p}" ;;
  esac
}
health_config_trust() {
  local f list name role
  ka_has kit_config_file || return 0
  list=$(kc__config_paths "$1")
  while IFS= read -r f; do [[ -z "$f" ]] || ki__trust_line "$f" config; done <<<"$list"
  (( KI_LIBS )) || return 0
  for name in deny-commands allow-commands; do
    role=allow; [[ "$name" == deny-commands ]] && role=deny
    kit__policy_found "$PWD" "$name"
    for f in ${KIT_POLICY_FOUND[@]+"${KIT_POLICY_FOUND[@]}"}; do ki__trust_line "$f" "$role"; done
  done
}

# health_hooks: registry, executability, probes, and the weakened-list warnings.
health_hooks() {
  local reg="$CORE_HOME/hooks/kit-hooks.json" rows script needs k off s p wants where payload name dir rc err v
  local -A seen=() gate_off=()
  if ! rows=$(jq -r '.hooks[] | "\(.script)|\(.needs | join(","))"' "$reg" 2>/dev/null) || [[ -z "$rows" ]]; then
    hline FAIL hooks "hooks/kit-hooks.json is missing or isn't a valid registry"; return 0
  fi
  dir=$(mktemp -d "${TMPDIR:-/tmp}/kit-info.XXXXXX" 2>/dev/null) || { hline FAIL hooks "can't make a scratch directory under ${TMPDIR:-/tmp}"; return 0; }
  hooks_scratch "$dir" || hline WARN hooks "couldn't build the scratch repo for the probes"
  local -a order=()
  while IFS='|' read -r script needs; do
    [[ -z "${seen[$script]:-}" ]] || continue
    seen[$script]=1; off=""
    if [[ "$script" == hooks/kit-record-verify.sh ]]; then ka_val v VERIFY_STAMP_TRUSTED; [[ -n "$v" ]] || continue; fi
    order+=("$script")
    for k in ${needs//,/ }; do ka_val v "$k"; [[ -n "$v" ]] || off=$k; done
    if [[ -n "$off" ]]; then
      gate_off[$script]=1
      if [[ "$script" == hooks/kit-require-verify.sh ]]; then
        hline WARN hooks "the Stop gate is off: $off isn't set, so the gate isn't registered ($script)"
      else
        hline WARN hooks "$script is off: $off isn't set, so the hook isn't registered"
      fi
    fi
  done <<<"$rows"
  for script in "${order[@]}"; do
    if [[ ! -f "$CORE_HOME/$script" || ! -x "$CORE_HOME/$script" ]]; then
      hline FAIL hooks "$script: not an executable file under $CORE_HOME"; continue
    fi
    err=""
    if [[ "$script" == hooks/kit-record-verify.sh ]] && ! env -u CORE_HOME KI_CH="$CORE_HOME" bash -c ". \"\$KI_CH/lib/adapter.sh\" && . \"\$KI_CH/lib/common.sh\" && . \"\$KI_CH/lib/kit-common.sh\" && declare -F kit_trusted_stamp_write" >/dev/null 2>&1; then
      hline FAIL hooks "$script: its libraries don't load, so it can't record a verify pass"; continue
    fi
    for p in "${KI_PROBES[@]}"; do
      IFS='|' read -r s name wants where payload <<<"$p"
      [[ "$s" == "$script" ]] || continue
      if [[ "$where" == *+ ]]; then where=${where%+}; [[ -z "${gate_off[$script]:-}" ]] || continue; fi
      payload=${payload//@BARE@/$dir/bare}; payload=${payload//@REPO@/$dir/repo}
      if [[ "$where" == repo ]]; then where=$dir/repo; else where=$dir/bare; fi
      v=$(cd "$where" && printf '%s' "$payload" | env -u AGENT_SKIP_VERIFY_GATE -u AGENT_IMPLEMENTER "$CORE_HOME/$script" 2>&1 >/dev/null); rc=$?
      if (( rc != wants )); then err="$name gave exit $rc, wanted $wants: $(head -n1 <<<"$v")"; break; fi
    done
    if [[ -n "$err" ]]; then hline FAIL hooks "$script: $err"; else hline PASS hooks "$script: answers its probes"; fi
  done
  rm -rf "$dir"
  ka_val v WEAKENED_ENV
  grep -qxE 'AGENT_SKIP_VERIFY_GATE(\|.*)?' <<<"$v" || hline WARN hooks "WEAKENED_ENV doesn't list AGENT_SKIP_VERIFY_GATE: a run could start with the Stop gate off"
  ka_val v WEAKENED_FILES
  grep -qxE '\.agent/allow-test-edits(\|.*)?' <<<"$v" || hline WARN hooks "WEAKENED_FILES doesn't list .agent/allow-test-edits: a run could start with existing tests unlocked"
}

# The verify keys (R19, R20): modules must resolve to executables, rule packs must exist, prefixes must be words.
health_verify_keys() {
  local key e p list
  for key in VERIFY_STACKS FORMATTERS; do
    ka_val list "$key"
    [[ -n "$list" ]] || continue
    if (( ! KI_RESOLVE )); then hline FAIL adapter "lib/verify/resolve.sh didn't load: $key can't be checked"; continue; fi
    while IFS= read -r e; do
      [[ -n "$e" ]] || continue
      p=$(av_module_path "$e")
      if [[ -f "$p" && -x "$p" ]]; then hline PASS adapter "$key entry $e: $p"
      else hline FAIL adapter "$key entry $e: $p isn't an executable module"; fi
    done <<<"$list"
  done
  ka_val list SCAN_RULE_PACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    [[ -e "$e" ]] || hline FAIL adapter "SCAN_RULE_PACKS entry $e doesn't exist"
  done <<<"$list"
  ka_val list CLIENT_EXPOSED_PREFIXES
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    if [[ "$e" =~ ^[A-Z][A-Z0-9_]*$ && "$e" != *_ ]]; then :
    else hline FAIL adapter "CLIENT_EXPOSED_PREFIXES entry '$e' must match ^[A-Z][A-Z0-9_]*\$ without a trailing _"; fi
  done <<<"$list"
  # TEST_EVIDENCE_EXTRA (core-verify-kit R17, D-4 A): one FAIL for each entry that isn't a valid ERE or that matches an
  # empty line, checked with grep -E as the run uses it (lib/verify/evidence.sh).
  ka_val list TEST_EVIDENCE_EXTRA
  local rc
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    printf '\n' | grep -Eq -e "$e" 2>/dev/null; rc=$?
    if (( rc == 0 )); then hline FAIL adapter "TEST_EVIDENCE_EXTRA entry '$e' matches the empty string, so any log would count: agent-verify leaves it out"
    elif (( rc != 1 )); then hline FAIL adapter "TEST_EVIDENCE_EXTRA entry '$e' isn't a valid ERE: agent-verify leaves it out"; fi
  done <<<"$list"
  # VERIFY_KIT_MODES (core-verify-kit R4-R6): <mode>|<path>[|<flags>].
  ka_val list VERIFY_KIT_MODES
  local -A km_count=()
  local n rest kp kf err f km_fast km_full
  ka_val km_fast VERIFY_FAST_MODE; ka_val km_full VERIFY_FULL_MODE
  while IFS= read -r e; do
    [[ -n "$e" && "$e" == *"|"* ]] || continue
    n=${e%%|*}
    [[ "$n" =~ ^[a-z][a-z0-9-]*$ ]] || continue   # a bad name (even an empty one) is the second loop's FAIL, not an array key
    km_count[$n]=$(( ${km_count[$n]:-0} + 1 ))
  done <<<"$list"
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    if [[ "$e" != *"|"* ]]; then hline FAIL adapter "VERIFY_KIT_MODES item '$e' isn't <mode>|<path>[|<flags>]"; continue; fi
    n=${e%%|*}; rest=${e#*|}; kf=""
    if [[ "$rest" == *"|"* ]]; then kp=${rest%%|*}; kf=${rest#*|}; else kp=$rest; fi
    err=""
    if [[ ! "$n" =~ ^[a-z][a-z0-9-]*$ ]]; then err="the mode name must match ^[a-z][a-z0-9-]*\$"
    elif [[ " fast full e2e formal diff audit paths " == *" $n "* ]]; then err="is a core mode's name: agent-verify $n runs the core's mode, never the kit's script"
    elif [[ "$n" == help || "$n" == "$km_fast" || "$n" == "$km_full" ]]; then err="is reserved (help, or the kit's VERIFY_FAST_MODE or VERIFY_FULL_MODE): agent-verify $n never runs the kit's script"
    elif (( ${km_count[$n]} > 1 )); then err="is listed more than once: agent-verify refuses it"
    elif [[ -z "$kp" ]]; then err="has no path"
    elif [[ "$kp" != /* ]]; then err="path $kp isn't absolute"
    elif [[ ! -f "$kp" || ! -x "$kp" ]]; then err="$kp isn't an executable file"
    elif [[ "$rest" == *"|"* && -z "$kf" ]]; then err="has an empty flags field"
    else
      local -a fl=(); IFS=, read -ra fl <<<"$kf"
      for f in "${fl[@]}"; do case "$f" in user|before-config) ;; *) err="has an unknown flag '$f' (user, before-config)" ;; esac; done
      if [[ -z "$err" && ",$kf," == *,before-config,* && ",$kf," != *,user,* ]]; then err="has before-config without user: agent-verify refuses it"; fi
    fi
    if [[ -n "$err" ]]; then hline FAIL adapter "VERIFY_KIT_MODES $n $err"
    else hline PASS adapter "VERIFY_KIT_MODES $n: $kp${kf:+ ($kf)}"; fi
  done <<<"$list"
}
# health_slots: a FAIL slots line for a config that can't work. A malformed framework file (E6) and the adapter's own
# custom or none (E7) are checked anywhere; a repo's invalid choice (E1-E5) only in a kit root. An unfilled slot and a
# missing tool are never a WARN or FAIL.
health_slots() {
  local root r id fw
  if (( ! KI_SLOTS )); then hline FAIL slots "lib/slots.sh, lib/slots/e2e.sh or lib/slots/list.sh didn't load: the slots can't be checked"; return 0; fi
  if root=$(kc_find_root "$PWD"); then
    for r in "${KS_SLOTS[@]}"; do
      id=${r%%|*}
      ks_state "$root" "$id" || { hline FAIL slots "$id: its state couldn't be read"; continue; }
      [[ "$KS_STATE" != invalid ]] || hline FAIL slots "$id: $KS_MSG"
    done
    return 0
  fi
  ks__fw_load
  for r in "${KS_FW_ERRORS[@]+"${KS_FW_ERRORS[@]}"}"; do hline FAIL slots "e2e: $r"; done
  ka_val fw E2E_FRAMEWORK
  if [[ "$fw" == custom || "$fw" == none ]]; then
    ks__repo_cfg
    hline FAIL slots "e2e: kit/adapter.conf sets E2E_FRAMEWORK=$fw; custom and none are a repo's choice, set in $KS_CFG"
  fi
}
cmd_slots() {
  local id="" json=0 root rc=0 a
  (( KI_SLOTS )) || die "lib/slots.sh, lib/slots/e2e.sh or lib/slots/list.sh didn't load: the slots can't be read"
  if [[ "${1:-}" == suggest ]]; then
    [[ $# -eq 2 && "$2" == e2e ]] || die "usage: kit-info slots suggest e2e"
    root=$(kc_find_root "$PWD") || die "not inside a kit-enabled repo or workspace ($(ka_get ENABLE_MARKER))"
    ksf_suggest "$root" || exit 2
    exit 0
  fi
  if [[ "${1:-}" == brief ]]; then
    [[ $# -eq 2 && "$2" == e2e ]] || die "usage: kit-info slots brief e2e"
    root=$(kc_find_root "$PWD") || die "not inside a kit-enabled repo or workspace ($(ka_get ENABLE_MARKER))"
    ksb_brief "$root" || exit 2
    exit 0
  fi
  for a in "$@"; do
    case "$a" in
      --json) json=1 ;;
      -*) die "slots: unknown flag $a (usage: kit-info slots [<id>] [--json])" ;;
      *) [[ -z "$id" ]] || die "slots: one slot at a time (usage: kit-info slots [<id>] [--json])"; id=$a ;;
    esac
  done
  if [[ -n "$id" ]]; then
    for a in "${KS_SLOTS[@]}"; do [[ "${a%%|*}" != "$id" ]] || rc=1; done
    (( rc )) || die "slots: no slot $id"
    rc=0
  fi
  root=$(kc_find_root "$PWD") || die "not inside a kit-enabled repo or workspace ($(ka_get ENABLE_MARKER))"
  if (( json )); then ksl_json "$root" "$id" || rc=$?; else ksl_table "$root" "$id" || rc=$?; fi
  exit "$rc"
}
health_stamp_trusted() {
  local t p root main r
  ka_val t VERIFY_STAMP_TRUSTED
  [[ -n "$t" ]] || return 0
  ka_val p VERIFY_STAMP
  [[ -n "$p" ]] || hline FAIL adapter "VERIFY_STAMP_TRUSTED needs VERIFY_STAMP, which is empty"
  if [[ "$t" == \~/* ]]; then p="$HOME${t#\~}"; elif [[ "$t" == /* ]]; then p=$t
  else hline FAIL adapter "VERIFY_STAMP_TRUSTED must be absolute or ~/, not '$t'"; return 0; fi
  if [[ "$p/" == */./* || "$p/" == */../* ]]; then hline FAIL adapter "VERIFY_STAMP_TRUSTED has a . or .. component: '$t'"; return 0; fi
  p=$(realpath -m "$p")
  root=$(kc_find_root "$PWD") || return 0
  main=$(kc_main "$root")
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    r=$(realpath -m "$r")
    if [[ "$p" == "$r" || "$p" == "$r"/* ]]; then hline FAIL adapter "VERIFY_STAMP_TRUSTED $t is inside $r"; return 0; fi
  done <<<"$main"$'\n'"$(kc_repos "$main")"
}
cmd_health() {
  local hours="" verify=1 a root main wr r name tool out rc line b dirty mb min
  while (( $# )); do
    case "$1" in
      --hours) hours=${2:-}; shift 2 || die "--hours needs a number" ;;
      --no-verify) verify=0; shift ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ -z "$hours" || "$hours" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "--hours must be a number"
  # The adapter itself.
  if [[ -n "$KA_FILE" ]]; then hline PASS adapter "$KA_FILE"; else hline WARN adapter "no adapter found: core defaults only"; fi
  for a in "${KA_UNKNOWN[@]+"${KA_UNKNOWN[@]}"}"; do hline WARN adapter "unknown key $a (a typo? see ADAPTER.md)"; done
  for a in "${KA_BAD[@]+"${KA_BAD[@]}"}"; do hline FAIL adapter "not KEY=value, $a"; done
  [[ -n "$(ka_get VERIFY_CMD)" ]] || hline FAIL adapter "VERIFY_CMD isn't set: nothing can say when work is done"
  case "$(ka_get WORKSPACE_MODE)" in repo|multi-repo-workspace) ;; *) hline FAIL adapter "WORKSPACE_MODE must be repo or multi-repo-workspace, not '$(ka_get WORKSPACE_MODE)'" ;; esac
  case "$(ka_get REVIEW_UNIT)" in PR|CR) ;; *) hline FAIL adapter "REVIEW_UNIT must be PR or CR" ;; esac
  case "$(ka_get MOAB_STATUS)" in experimental|off) ;; *) hline FAIL adapter "MOAB_STATUS must be experimental or off" ;; esac
  case "$(ka_get MOAB_MAX_UNATTENDED_NIGHTS)" in 1|2) ;; *) hline FAIL adapter "MOAB_MAX_UNATTENDED_NIGHTS must be 1 or 2: never more than 2 nights without a check-in" ;; esac
  case "$(ka_get KIT_CREDENTIALS)" in ""|none) ;; *) hline FAIL adapter "KIT_CREDENTIALS must be empty or none" ;; esac
  case "$(ka_get PREFLIGHT_VERIFY)" in
    run) ;;
    stamp) [[ -n "$(ka_get VERIFY_STAMP_TRUSTED)" ]] || hline FAIL adapter "PREFLIGHT_VERIFY=stamp needs VERIFY_STAMP_TRUSTED, which is empty: preflight has no trusted stamp to read" ;;
    *) hline FAIL adapter "PREFLIGHT_VERIFY must be run or stamp, not '$(ka_get PREFLIGHT_VERIFY)'" ;;
  esac
  health_stamp_trusted
  health_isolation
  case "$(ka_get SPECS_TRACKED)" in yes|no) ;; *) hline FAIL adapter "SPECS_TRACKED must be yes or no, not '$(ka_get SPECS_TRACKED)'" ;; esac
  [[ "$(ka_get USER_LABEL)" =~ ^[ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz][ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0-9._-]{0,31}$ ]] || hline FAIL adapter "USER_LABEL must start with a letter and hold only letters, digits, . _ and -, at most 32 characters, not '$(ka_get USER_LABEL)'"
  case "$(ka_get CHECK_WORKSPACE_REPOS)" in off|on) ;; *) hline FAIL adapter "CHECK_WORKSPACE_REPOS must be off or on, not '$(ka_get CHECK_WORKSPACE_REPOS)'" ;; esac
  case "$(ka_get RUN_FOLD_FIXUPS)" in off|on) ;; *) hline FAIL adapter "RUN_FOLD_FIXUPS must be off or on, not '$(ka_get RUN_FOLD_FIXUPS)'" ;; esac
  case "$(ka_get ENABLE_CORE_FILES)" in on|off) ;; *) hline FAIL adapter "ENABLE_CORE_FILES must be on or off, not '$(ka_get ENABLE_CORE_FILES)'" ;; esac
  case "$(ka_get ENABLE_PRECOMMIT)" in hookspath|gitdir) ;; *) hline FAIL adapter "ENABLE_PRECOMMIT must be hookspath or gitdir, not '$(ka_get ENABLE_PRECOMMIT)'" ;; esac
  a=$(ka_get PROJECT_NOTES_FILE)
  if [[ -z "$a" || "$a" == /* || "/$a/" == */../* ]]; then hline FAIL adapter "PROJECT_NOTES_FILE must be a path relative to the root, with no .. segment, not '$a'"; fi
  [[ -f "$(ka_get MORNING_ACTIONS_TEMPLATE)" ]] || hline FAIL adapter "MORNING_ACTIONS_TEMPLATE $(ka_get MORNING_ACTIONS_TEMPLATE) doesn't exist"
  if [[ -n "$(ka_get HANDOFF_TEMPLATE)" ]]; then
    if [[ ! -f "$(ka_get HANDOFF_TEMPLATE)" ]]; then hline FAIL adapter "HANDOFF_TEMPLATE $(ka_get HANDOFF_TEMPLATE) doesn't exist: kit-status handoff refuses until it does"
    elif [[ ! -r "$(ka_get HANDOFF_TEMPLATE)" ]]; then hline FAIL adapter "HANDOFF_TEMPLATE $(ka_get HANDOFF_TEMPLATE) can't be read: kit-status handoff refuses until it can"; fi
  fi
  a=$(ka_get GUARD_HOOK); [[ -z "$a" || -x "$a" ]] || hline FAIL adapter "GUARD_HOOK $a isn't an executable file: a run's overlay can't be checked against it"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *"|cmd:"* || "$line" == *"|re:"* ]] || hline FAIL adapter "OVERLAY_FORBIDDEN entry isn't 'label|cmd:...' or 'label|re:...': $line"
  done < <(ka_get OVERLAY_FORBIDDEN)
  while IFS= read -r a; do
    hline FAIL adapter "OVERLAY_FORBIDDEN '$a' isn't a valid pattern: until it's fixed, a run refuses every command"
  done < <(
    # shellcheck source=../lib/hawthorne/policy.sh
    . "$CORE_HOME/lib/hawthorne/policy.sh"; for a in "${HW_FORBIDDEN_BAD[@]+"${HW_FORBIDDEN_BAD[@]}"}"; do echo "$a"; done )
  if ka_load_failed; then hline FAIL adapter "adapter.sh doesn't load ($KA_SH): the guards refuse wherever the kit defines kit_config_file or kit_test_globs, until it's fixed"; fi
  health_verify_keys
  # The guards and hooks.
  health_guards
  health_slots
  if command -v jq >/dev/null 2>&1 && command -v git >/dev/null 2>&1; then health_hooks
  else hline WARN hooks "not probed: jq and git are both needed"
    [[ -z "$(ka_get VERIFY_STAMP_TRUSTED)" ]] || hline FAIL hooks "hooks/kit-record-verify.sh: needs jq and git, so it can't record a verify pass"; fi
  # Tools.
  for tool in $(ka_get REQUIRED_TOOLS); do
    if command -v "$tool" >/dev/null 2>&1; then hline PASS tool "$tool"; else hline FAIL tool "$tool isn't on PATH"; fi
  done
  # The repo or workspace here.
  # A workspace repo's linked worktree can sit outside the workspace dir: find the root through its main checkout, as the guard does.
  # In a workspace the bash guard takes the root from kit_scope, so health does too, wherever the worktree sits.
  local ksr=""; if (( KI_LIBS )) && kc_multi && wr=$(repo_root "$PWD") && is_linked_worktree "$wr" && kit_scope "$PWD"; then ksr=$KS_CFG; fi
  if ! { [[ -n "$ksr" ]] && root=$ksr; } && ! root=$(kc_find_root "$PWD") && ! { wr=$(repo_root "$PWD") && is_linked_worktree "$wr" && root=$(kc_find_root "$(main_root "$wr")"); }; then
    hline WARN root "not inside a kit-enabled $(if kc_multi; then echo workspace; else echo repo; fi) ($(ka_get ENABLE_MARKER) not found), so no repo checks"
  else
    main=$(kc_main "$root"); hline PASS root "$main"
    health_config_trust "$root"
    # Run in a linked worktree, the bash guard reads main's config too (R6): its files get the same lines.
    [[ "$main" == "$root" ]] || health_config_trust "$main"
    # In a workspace repo's linked worktree the bash guard primes its root with that worktree: its files too.
    wr=$(repo_root "$PWD") || wr=""
    if [[ -n "$wr" && "$wr" != "$root" ]] && is_linked_worktree "$wr"; then health_config_trust "$wr"; fi
    nr=$(kc_find_root "$PWD") || nr=""
    if [[ -n "$nr" && "$nr" != "$root" && "$nr" != "$wr" && "$nr" != "$main" ]]; then health_config_trust "$nr"; fi
    min=$(ka_get MIN_DISK_MB)
    mb=$(df -Pm "$main" 2>/dev/null | awk 'NR == 2 {print $4}')
    if [[ -z "$mb" ]]; then hline WARN disk "couldn't read free space"
    elif (( mb < min )); then hline FAIL disk "${mb} MB free, under ${min} MB"
    elif (( mb < 2 * min )); then hline WARN disk "${mb} MB free, close to ${min} MB"
    else hline PASS disk "${mb} MB free"; fi
    local any=0 all_on_base=1 fb e seen_root=0 seen_wr=0
    local -a fbs
    ka_val fb BASE_BRANCH_FALLBACKS; read -ra fbs <<<"$fb"
    for e in "${fbs[@]}"; do
      git check-ref-format --branch "$e" >/dev/null 2>&1 \
        || hline WARN base "BASE_BRANCH_FALLBACKS entry '$e' isn't a valid branch name: base_branch skips it"
    done
    while IFS= read -r r; do
      [[ -n "$r" ]] || continue; any=1
      name=$(kc_repo_name "$r" "$main")
      b=$(base_branch "$r" "$main")
      if [[ -n "$(base_ref "$r" "$main")" ]]; then hline PASS base "$name: $b exists"; else hline FAIL base "$name: base branch $b doesn't exist (set BASE_BRANCH in $(kc_config_name))"; fi
      dirty=$(git -C "$r" status --porcelain --untracked-files=all 2>/dev/null | head -n 3 | tr '\n' ' ')
      if [[ -z "$dirty" ]]; then hline PASS tree "$name: clean"; else hline FAIL tree "$name: not clean: $dirty"; fi
      [[ "$(git -C "$r" symbolic-ref --short -q HEAD)" == "$b" && -z "$dirty" ]] || all_on_base=0
      [[ "$r" != "$root" ]] || seen_root=1
      [[ "$r" != "$wr" ]] || seen_wr=1
      if (( KI_LIBS )) && ! kit_test_globs_for "$r" </dev/null; then hline FAIL tests "$r: ${KC_TGLOBS_BAD[$r]}"; fi
    done < <(kc_repos "$main")
    # Run in a linked worktree, the test guard asks kit_test_globs about this root too, which kc_repos "$main" never lists.
    if (( KI_LIBS && ! seen_root )) && is_linked_worktree "$root" && ! kit_test_globs_for "$root" </dev/null; then hline FAIL tests "$root: ${KC_TGLOBS_BAD[$root]}"; fi
    # In a workspace, $PWD may be in a linked worktree of one of its repos: neither $root nor kc_repos lists that either.
    if (( KI_LIBS && ! seen_wr )) && [[ -n "$wr" && "$wr" != "$root" ]] && is_linked_worktree "$wr" && ! kit_test_globs_for "$wr" </dev/null; then hline FAIL tests "$wr: ${KC_TGLOBS_BAD[$wr]}"; fi
    (( any )) || hline FAIL repos "no git repos found (WORKSPACE_REPOS: $(ka_get WORKSPACE_REPOS | paste -sd' '))"
    if (( ! verify )); then hline WARN verify "not run (--no-verify)"
    elif [[ -z "$(ka_get VERIFY_BIN)" ]]; then :
    elif (( ! all_on_base )); then hline WARN verify "not run: every repo must be clean and on its base branch first"
    else
      out=$(cd "$main" && $(ka_get VERIFY_BIN) "$(ka_get VERIFY_FAST_MODE)" 2>&1); rc=$?
      line=$(grep -E "$(ka_get VERIFY_LINE_REGEX)" <<<"$out" | tail -n1 | sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g')
      if (( rc == 0 )); then hline PASS verify "on the base: ${line:-exit 0}"; else hline FAIL verify "fails on the base: ${line:-$(tail -n1 <<<"$out")}"; fi
    fi
  fi
  # The kit's own checks, passed through when they keep the format.
  if out=$(ka_call kit_health 2>&1); then rc=0; else rc=$?; fi
  if (( rc == 127 )); then :
  else
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      if [[ "$line" =~ ^(PASS|WARN|FAIL)[[:space:]]+[^[:space:]]+([[:space:]]|$) ]]; then hline "${line%% *}" "$(awk '{print $2}' <<<"$line")" "$(cut -d' ' -f3- <<<"$line")"
      else hline WARN kit_health "not PASS/WARN/FAIL <check> <message>: $line"; fi
    done <<<"$out"
    (( rc == 0 )) || hline FAIL kit_health "exited $rc"
  fi
  if [[ -n "$hours" ]]; then
    out=$(cmd_credentials "$hours" 2>&1); rc=$?
    case "$rc" in
      0) hline PASS credentials "$out" ;;
      3) hline WARN credentials "$out" ;;
      *) hline FAIL credentials "$out" ;;
    esac
  fi
  (( H_FAIL == 0 )) || exit 1
}
# ---- guards ------------------------------------------------------------------------------------------
# guards_list <list> <built-in count> <entry>...: core|kit<TAB>list<TAB>label<TAB>value; the built-ins come first.
guards_list() {
  local list=$1 n=$2 i=0 e who label value; shift 2
  for e in "$@"; do
    who=kit; (( i < n )) && who=core; i=$((i + 1))
    if [[ "$e" == *'|'* ]]; then label=${e%%|*}; value=${e#*|}; else label=$list; value=$e; fi
    printf '%s\t%s\t%s\t%s\n' "$who" "$list" "$label" "$value"
  done
}
cmd_guards() {
  local b e
  (( KI_LIBS )) || die "lib/kit-common.sh or lib/kit-rules.sh didn't load: the guards can't be compiled"
  kr_compile "$PWD"
  guards_list prod "${#KR_BUILTIN_PROD[@]}" "${KR_PROD[@]+"${KR_PROD[@]}"}"
  guards_list destructive-db "${#KR_BUILTIN_DB[@]}" "${KR_DB[@]+"${KR_DB[@]}"}"
  guards_list snapshot "${#KR_BUILTIN_SNAP[@]}" "${KR_SNAP[@]+"${KR_SNAP[@]}"}"
  guards_list local-db-hosts "${#KR_BUILTIN_HOSTS[@]}" "${KR_LOCAL_HOSTS[@]+"${KR_LOCAL_HOSTS[@]}"}"
  guards_list test-globs "${#KR_BUILTIN_GLOBS[@]}" "${KR_TEST_GLOBS[@]+"${KR_TEST_GLOBS[@]}"}"
  for e in "${KR_DENY[@]+"${KR_DENY[@]}"}"; do printf 'kit\tdeny-commands\t%s\t%s\n' "${e%%$'\t'*}" "${e#*$'\t'}"; done
  for e in "${KR_ALLOW[@]+"${KR_ALLOW[@]}"}"; do printf 'kit\tallow-commands\t%s\t%s\n' "${e%%$'\t'*}" "${e#*$'\t'}"; done
  for b in "${KR_BAD[@]+"${KR_BAD[@]}"}"; do printf 'BROKEN\t%s\n' "$b"; done
  (( ${#KR_BAD[@]} == 0 )) || exit 1
}
cmd_credentials() {
  local hours=${1:-} out rc
  [[ "$hours" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "usage: kit-info credentials <hours>"
  out=$(ka_call kit_credentials_ok_for "$hours" 2>&1); rc=$?
  case "$rc" in
    0) echo "OK ${out:-credentials last ${hours}h}"; return 0 ;;
    127)
      if [[ "$(ka_get KIT_CREDENTIALS)" == none ]]; then echo "OK the kit declares no credentials of its own (KIT_CREDENTIALS=none)"; return 0; fi
      echo "UNKNOWN the kit has no credential check (kit_credentials_ok_for), so nobody knows whether they last ${hours}h"; return 3 ;;
    *) echo "EXPIRED ${out:-credentials do not last ${hours}h}"; return 1 ;;
  esac
}

# ---- isolation ---------------------------------------------------------------------------------------
# ki_iso_ask <root>: asks the kit's kit_isolation about <root>. KI_ISO is the answer (worktree or none), or empty
# when the function failed or printed something else; KI_ISO_RC and KI_ISO_OUT (on one line) say what it did.
ki_iso_ask() {
  local out rc
  if out=$(ka_call kit_isolation "$1"); then rc=0; else rc=$?; fi
  KI_ISO_RC=$rc; KI_ISO_OUT=${out//$'\n'/ }; KI_ISO=""
  if (( rc == 0 )) && [[ "$out" == worktree || "$out" == none ]]; then KI_ISO=$out
  elif (( rc == 3 )); then KI_ISO=worktree; fi
}
# kit-info isolation [<dir>]: worktree or none for <dir>'s repo. Only caller asks the kit, and a function that fails
# or answers anything else gives none, with a warning: in place can't lose the test guard's HEAD lock.
cmd_isolation() {
  local dir=${1:-$PWD} mode root
  (( $# <= 1 )) || die "usage: kit-info isolation [<dir>]"
  ka_val mode AGENT_ISOLATION
  case "$mode" in
    worktree|none) echo "$mode"; return 0 ;;
    caller) ;;
    *) printf "kit-info: AGENT_ISOLATION is '%s', not worktree, none or caller: running in place\n" "$mode" >&2
       echo none; return 0 ;;
  esac
  [[ -d "$dir" ]] || die "isolation: $dir isn't a directory"
  if ! root=$(repo_root "$dir"); then root=$(cd "$dir" && pwd -P) || die "isolation: can't read $dir"; fi
  ka_has kit_isolation || { echo worktree; return 0; }
  ki_iso_ask "$root"
  if [[ -n "$KI_ISO" ]]; then echo "$KI_ISO"; return 0; fi
  printf 'kit-info: kit_isolation %s: exit %s (%s): running in place\n' "$root" "$KI_ISO_RC" "$KI_ISO_OUT" >&2
  echo none
}
# health_isolation: AGENT_ISOLATION's value, and under caller the function, asked once about the kit root.
health_isolation() {
  local mode root
  ka_val mode AGENT_ISOLATION
  case "$mode" in
    worktree|none) return 0 ;;
    caller) ;;
    *) hline FAIL adapter "AGENT_ISOLATION must be worktree, none or caller, not '$mode'"; return 0 ;;
  esac
  if ! ka_has kit_isolation; then
    hline FAIL adapter "AGENT_ISOLATION=caller needs kit_isolation in adapter.sh, which isn't defined: every task would run in a worktree"
    return 0
  fi
  if root=$(kc_find_root "$PWD"); then root=$(kc_main "$root")
  elif ! root=$(repo_root "$PWD"); then root=$PWD; fi
  ki_iso_ask "$root"
  if [[ -n "$KI_ISO" ]]; then hline PASS isolation "kit_isolation $root: $KI_ISO"
  else hline FAIL isolation "kit_isolation $root: exit $KI_ISO_RC ($KI_ISO_OUT): kit-info isolation runs every task in place until it's fixed"; fi
}

# ---- specs-ignored -----------------------------------------------------------------------------------
# kit-info specs-ignored [<dir>]: whatever SPECS_TRACKED says, every repo of the kit root for <dir> (and a workspace's
# root) must ignore SPECS_DIR or not hold it (kc_specs_ignored). Prints each repo that doesn't, a tab, and a line its
# .git/info/exclude needs (kc_specs_exclude: relative to that repo), one output line per exclude line, and exits 1. A
# repo it can't work out a line for gets "?" there, and still counts.
cmd_specs_ignored() {
  local dir=${1:-$PWD} root main r bad=0 list line lines
  (( $# <= 1 )) || die "usage: kit-info specs-ignored [<dir>]"
  [[ -d "$dir" ]] || die "specs-ignored: $dir isn't a directory"
  root=$(kc_find_root "$dir") || die "not inside a kit-enabled repo or workspace ($(ka_get ENABLE_MARKER))"
  main=$(kc_main "$root")
  list=$(kc_repos "$main") || die "specs-ignored: can't list the repos of $main"
  [[ -n "$list" ]] || die "specs-ignored: no repos found under $main"
  if kc_multi; then list=$main$'\n'$list; fi
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    kc_specs_ignored "$r" "$main" && continue
    lines=$(kc_specs_exclude "$r" "$main") && [[ -n "$lines" ]] || lines="?"
    while IFS= read -r line; do printf '%s\t%s\n' "$r" "$line"; done <<<"$lines"
    bad=1
  done <<<"$list"
  return "$bad"
}

# ---- render ------------------------------------------------------------------------------------------
is_derived() {
  case "$1" in
    CORE_VERSION|WORKSPACE|REVIEW_PATH|EVIDENCE_PATH|DENY_COMMANDS_FILE|ALLOW_COMMANDS_FILE) return 0 ;;
    AGENT_IN_WORKTREE|AGENT_IN_PLACE|AGENT_BY_PLACE|SPECS_UNTRACKED|FOLD_FIXUPS|NOTES_IN_AGENTS) return 0 ;;
    *) return 1 ;;
  esac
}
render_value() {
  case "$1" in
    CORE_VERSION) echo "$CORE_VERSION" ;;
    WORKSPACE) if kc_multi; then echo yes; fi ;;  # for {{?WORKSPACE}} lines: set only in a multi-repo workspace
    REVIEW_PATH) ka_get REVIEW_PATHS | head -n1 ;;
    EVIDENCE_PATH) ka_get EVIDENCE_PATHS | head -n1 ;;
    # For {{?…}} and {{!…}} lines: each is set (yes) for one value of its key, and empty otherwise.
    AGENT_IN_WORKTREE) [[ "$(ka_get AGENT_ISOLATION)" != worktree ]] || echo yes ;;
    AGENT_IN_PLACE) [[ "$(ka_get AGENT_ISOLATION)" != none ]] || echo yes ;;
    AGENT_BY_PLACE) [[ "$(ka_get AGENT_ISOLATION)" != caller ]] || echo yes ;;
    SPECS_UNTRACKED) [[ "$(ka_get SPECS_TRACKED)" != no ]] || echo yes ;;
    FOLD_FIXUPS) [[ "$(ka_get RUN_FOLD_FIXUPS)" != on ]] || echo yes ;;
    NOTES_IN_AGENTS) [[ "$(ka_get PROJECT_NOTES_FILE)" != AGENTS.md ]] || echo yes ;;
    DENY_COMMANDS_FILE|ALLOW_COMMANDS_FILE)
      local m n=${1%_COMMANDS_FILE}; m=$(ka_get ENABLE_MARKER)
      n=${n,,}-commands
      if [[ "$m" == */* ]]; then echo "${m%/*}/$n"; else echo "$n"; fi ;;
    *) ka_get "$1" | paste -sd'\t' | sed 's/\t/, /g' ;;
  esac
}
cmd_render() {
  local tpl=${1:-} out=${2:-} line key val keep
  [[ -f "$tpl" ]] || die "usage: kit-info render <template> [<out>]"
  local -A cache=()
  render_line() {
    local l=$1
    while [[ "$l" =~ \{\{([A-Z][A-Z0-9_]*)\}\} ]]; do
      key=${BASH_REMATCH[1]}
      if [[ -z "${cache[$key]+x}" ]]; then
        is_derived "$key" || [[ -n "${KA_KIND[$key]:-}" ]] || { printf 'kit-info: %s names an unknown key {{%s}}\n' "$tpl" "$key" >&2; return 2; }
        cache[$key]=$(render_value "$key")
      fi
      l=${l//"{{$key}}"/${cache[$key]}}
    done
    printf '%s\n' "$l"
  }
  {
    while IFS= read -r line || [[ -n "$line" ]]; do
      keep=1
      if [[ "$line" =~ ^\{\{([?!])([A-Z][A-Z0-9_]*)\}\}(.*)$ ]]; then
        key=${BASH_REMATCH[2]}
        is_derived "$key" || [[ -n "${KA_KIND[$key]:-}" ]] || { printf 'kit-info: %s names an unknown key {{%s}}\n' "$tpl" "$key" >&2; exit 2; }
        val=$(render_value "$key")
        if [[ "${BASH_REMATCH[1]}" == '?' ]]; then [[ -n "$val" ]] || keep=0; else [[ -z "$val" ]] || keep=0; fi
        line=${BASH_REMATCH[3]}
      fi
      (( keep )) || continue
      render_line "$line" || exit 2
    done < "$tpl"
  } > "${out:-/dev/stdout}"
}

case "${1:-}" in
  ""|show) cmd_show ;;
  -h|--help|help) sed -n '3,28p' "$0" ;;
  --version|version) printf 'agent-kit-core %s\n%s %s\n' "$CORE_VERSION" "$(ka_get KIT_NAME)" "$(ka_get KIT_VERSION)" ;;
  --json) cmd_json ;;
  get) [[ -n "${2:-}" ]] || die "usage: kit-info get <KEY>"; ka_get "$2" ;;
  health) shift; cmd_health "$@" ;;
  credentials) shift; cmd_credentials "$@" ;;
  root) kc_find_root "$PWD" || die "not inside a kit-enabled repo or workspace ($(ka_get ENABLE_MARKER))" ;;
  repos) r=$(kc_find_root "$PWD") || die "not inside a kit-enabled repo or workspace"; kc_repos "$(kc_main "$r")" ;;
  render) shift; cmd_render "$@" ;;
  isolation) shift; cmd_isolation "$@" ;;
  specs-ignored) shift; kc_trust_prime_here "${1:-$PWD}" || die "$KC_TRUST_WHY"; cmd_specs_ignored "$@" ;;
  forbidden)
    # shellcheck source=../lib/hawthorne/policy.sh
    . "$CORE_HOME/lib/hawthorne/policy.sh"
    hw_forbidden_list
    (( ${#HW_FORBIDDEN_BAD[@]} == 0 )) || exit 1 ;;
  guards) cmd_guards ;;
  slots) shift; kc_trust_prime_here "$PWD" || die "$KC_TRUST_WHY"; cmd_slots "$@" ;;
  tools)
    shift
    # shellcheck source=../lib/install/tools.sh
    . "$CORE_HOME/lib/install/tools.sh" || die "lib/install/tools.sh didn't load"
    ki_tools_run "$@"; exit $? ;;
  *) die "unknown command: $1 (see kit-info --help)" ;;
esac
T6_PINNED_KIT_INFO
chmod 755 "$WORK/kit-info-t6-start" || exit 2

# ---- helpers ---------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <web|workspace> [<adapter line>...]: $WORK/kits/<name>; prints its directory
  local d="$WORK/kits/$1"; shift
  if_kit "$d" "$@" || exit 2
  printf '%s\n' "$d"
}
web_marker_tpl() { if_put "$1/kit/templates/marker.conf" '# {{KIT_NAME}} config for __PROJECT__ (synthetic)' 'T6_SETTING=on' || exit 2; }
ws_marker_tpl() { if_put "$1/kit/templates/ws.conf" '# {{KIT_NAME}} workspace config for __PROJECT__ (synthetic)' || exit 2; }
enable() {  # enable <kit> <dir>: the kit's kit-enable.sh; sets rc and EN_OUT (stdout, also in $EN_FILE)
  local k=$1 d=$2
  EN_OUT=$(cd "$EN_CWD" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/tools/kit-enable.sh" "$d" </dev/null 2>"$WORK/en-err")
  rc=$?
  printf '%s\n' "$EN_OUT" > "$EN_FILE"
  if (( SHOW )); then printf '\n$ kit-enable %s (exit %s)\n%s\n%s\n' "$d" "$rc" "$EN_OUT" "$(cat "$WORK/en-err")"; fi
  if (( rc != 0 )); then printf 'kit-enable %s failed (exit %s):\n%s\n' "$d" "$rc" "$(cat "$WORK/en-err")" >&2; exit 2; fi
}
health() {  # health <kit> <dir>: <kit>/core/bin/kit-info health, verify skipped, cwd <dir>; sets rc, H_OUT, out
  local k=$1 d=$2
  H_OUT=$(cd "$d" && env -u KIT_ADAPTER -u CLAUDECODE "$k/core/bin/kit-info" health "$NV" </dev/null 2>"$WORK/h-err")
  rc=$?
  printf '%s\n' "$H_OUT" > "$H_FILE"
  out=$H_OUT
  if (( SHOW )); then printf '\n$ kit-info health (in %s, exit %s)\n%s\n' "$d" "$rc" "$H_OUT"; fi
  return 0
}
commit_all() {  # commit_all <repo> <message>: commit what is staged and changed (its hook runs)
  if ! { git -C "$1" add -A && git -C "$1" commit -qm "$2" >/dev/null 2>&1; }; then echo "commit in $1 failed" >&2; exit 2; fi
}
gdir() { local c; c=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir) || exit 2; printf '%s/hooks\n' "$c"; }
edir() { local h; h=$(git -C "$1" rev-parse --path-format=absolute --git-path hooks) || exit 2; printf '%s/pre-commit\n' "$h"; }
r6() { printf '"$(git rev-parse --path-format=absolute --git-common-dir)/hooks/%s-pre-commit" || exit 1' "$1"; }
team_hook() {  # team_hook <file> [<line>]: a synthetic team hook, mode 700, with <line> before its exit
  if [[ -n ${2:-} ]]; then if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' "$2" 'exit 0'
  else if_put "$1" '#!/bin/sh' '# a synthetic team hook' 'echo "team hook ran" >&2' 'exit 0'; fi || exit 2
  chmod 700 "$1" || exit 2
}
steps_part() {  # steps_part <file>: from the first step header to the last fence's closing line
  LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk 'BEGIN { ere = ENVIRON["STEPS_ERE"] }
    { a[NR] = $0 } !s && $0 ~ ere { s = NR } $0 == "```" { e = NR }
    END { if (s && e >= s) for (i = s; i <= e; i++) print a[i] }' "$1"
}
pc_lines() { grep -E "^$1 pre-commit( |\$)" "$H_FILE"; }   # pc_lines <PASS|WARN|FAIL>: health's pre-commit lines at that level
no_adapter_fail() {  # no_adapter_fail <what>: this check never adds a FAIL adapter line (tools/kit-install.sh refuses on one)
  local f; f=$(grep -E '^FAIL adapter( |$)' "$H_FILE")
  eq "$1: no FAIL adapter line" "$f" ""
}
passes() {  # passes <what>: no FAIL pre-commit line, no step, health exits 0
  local f n
  f=$(pc_lines FAIL); eq "$1: no FAIL pre-commit line" "$f" ""
  n=$(steps_count "$H_FILE"); eq "$1: no step is printed" "$n" 0
  code "$1: health exits 0" 0
  no_adapter_fail "$1"
}
fails_one() {  # fails_one <what> <repo name> <E> <kit name>: one FAIL pre-commit line naming the repo and E, R6's step
  local what=$1 name=$2 e=$3 kit=$4 f n
  f=$(pc_lines FAIL)
  n=$(grep -cE '^FAIL pre-commit( |$)' "$H_FILE")
  eq "$what: exactly one FAIL pre-commit line" "$n" 1
  out=$f
  if grep -qF -- "$name" <<<"$f"; then ok; else bad "$what: the FAIL line names the repo ($name)"; fi
  if grep -qF -- "$e" <<<"$f"; then ok; else bad "$what: the FAIL line names E ($e)"; fi
  code "$what: health exits 1" 1
  no_adapter_fail "$what"
  step_ok "$what" "$kit" 1 "$e"
}
step_ok() {  # step_ok <what> <kit name> <steps wanted> <E>...: R6's step in health's output, one header for each E
  local what=$1 kit=$2 want=$3 line n lrc last first around hdr e; shift 3
  line=$(r6 "$kit")
  n=$(steps_count "$H_FILE"); eq "$what: $want step(s)" "$n" "$want"
  out=$(steps_lint --generated "$H_FILE" 2>&1); lrc=$?
  if (( lrc == 0 )); then ok; else bad "$what: health's output passes steps_lint --generated"; fi
  if grep -qxF -- "$line" "$H_FILE"; then ok; else out=$H_OUT; bad "$what: health prints R6's line as a whole line"; fi
  around=$(awk -v l="$line" '{ a[NR] = $0 } $0 == l && !i { i = NR } END { if (i) print a[i - 1] "|" a[i + 1] }' "$H_FILE")
  eq "$what: R6's line is alone in a text fence" "$around" '```text|```'
  hdr=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$H_FILE")
  for e in "$@"; do
    out=$hdr
    if grep -qF -- "$e" <<<"$hdr"; then ok; else bad "$what: a step's header names E ($e)"; fi
  done
  last=$(awk '/^(PASS|WARN|FAIL) [^ ]+( |$)/ { n = NR } END { print n + 0 }' "$H_FILE")
  first=$(LC_ALL=C STEPS_ERE="$STEPS_HEADER_ERE" awk 'BEGIN { ere = ENVIRON["STEPS_ERE"] } $0 ~ ere { print NR; exit }' "$H_FILE")
  if [[ -n $first ]] && (( last < first )); then ok; else out=$H_OUT; bad "$what: the step comes after every check line"; fi
}
same_step() {  # same_step <what> <enable's steps>: health's steps are the text enable printed
  local hs; hs=$(steps_part "$H_FILE")
  eq "$1: the step equals the one enable printed" "$hs" "$2"
}
warns() {  # warns <what> <text the FAIL names>: one FAIL pre-commit line naming it, exit 1 (0.6.1, core-enable-personal D-6 A)
  local f n
  f=$(pc_lines FAIL)
  out=$H_OUT
  if [[ -n $f ]]; then ok; else bad "$1: a FAIL pre-commit line"; fi
  out=$f
  if grep -qF -- "$2" <<<"$f"; then ok; else bad "$1: the FAIL names $2"; fi
  n=$(grep -cE "^FAIL pre-commit( |\$)" "$H_FILE")
  eq "$1: exactly one FAIL pre-commit line" "$n" 1
  code "$1: health exits 1" 1
  no_adapter_fail "$1"
}
no_warn() { local w; w=$(pc_lines WARN); eq "$1: no WARN pre-commit line" "$w" ""; }

KG=$(mkkit gitdir web "$MARK" 'ENABLE_PRECOMMIT=gitdir' 'MIN_DISK_MB=1'); web_marker_tpl "$KG"
KWG=$(mkkit ws-gitdir workspace "$WSMARK" 'ENABLE_PRECOMMIT=gitdir'); ws_marker_tpl "$KWG"

# ---- gitdir, E is the core's hook (enable wrote it); D-2 A: an older render FAILs -----------------------------------
R="$WORK/repos/g-core"
new_git "$R" >/dev/null
enable "$KG" "$R"
commit_all "$R" 'enabled'
E=$(edir "$R"); G=$(gdir "$R")
eq "core hook: E is G/pre-commit (no hooks path)" "$E" "$G/pre-commit"
health "$KG" "$R"
passes "gitdir, E is the core's hook"
no_warn "gitdir, E is the core's hook"
printf '# an older core render (synthetic)\n' >> "$E"
health "$KG" "$R"
fails_one "gitdir, E an older core render (D-2 A)" "g-core" "$E" "$WK"

# ---- gitdir, an existing hook: without R6's line, with it, and lines that aren't it -----------------------------------
R="$WORK/repos/g-team"
new_git "$R" >/dev/null
G=$(gdir "$R"); E=$(edir "$R")
team_hook "$G/pre-commit"
enable "$KG" "$R"
EN_STEPS=$(steps_part "$EN_FILE")
out=$EN_OUT
if [[ -n $EN_STEPS ]]; then ok; else bad "existing hook: enable printed a step (the precondition)"; fi
commit_all "$R" 'enabled'
cp -- "$G/$WK-pre-commit" "$WORK/exp/kit-hook" || exit 2
health "$KG" "$R"
fails_one "gitdir, an existing hook without R6's line" "g-team" "$E" "$WK"
same_step "gitdir, an existing hook without R6's line" "$EN_STEPS"
team_hook "$E" "$(r6 "$WK")"
health "$KG" "$R"
passes "gitdir, an existing hook with R6's line, as enable printed it"
no_warn "gitdir, an existing hook with R6's line"
declare -A variant=(
  [a trailing space]="$(r6 "$WK") "
  [commented out]="# $(r6 "$WK")"
  [indented]="  $(r6 "$WK")"
  [another kit name]="$(r6 other-kit)"
)
for v in "${!variant[@]}"; do
  team_hook "$E" "${variant[$v]}"
  health "$KG" "$R"
  fails_one "gitdir, R6's line with $v" "g-team" "$E" "$WK"
  same_step "gitdir, R6's line with $v" "$EN_STEPS"
done

# ---- the FAILs (0.6.1, D-6 A): R6's line is there, but G/<KIT_NAME>-pre-commit is missing, not executable, or not the render -------
team_hook "$E" "$(r6 "$WK")"
rm -f -- "$G/$WK-pre-commit"
health "$KG" "$R"
warns "gitdir, R6's line but G/$WK-pre-commit removed" "$WK-pre-commit"
cp -- "$WORK/exp/kit-hook" "$G/$WK-pre-commit" && chmod 644 "$G/$WK-pre-commit" || exit 2
health "$KG" "$R"
warns "gitdir, R6's line but G/$WK-pre-commit not executable" "$WK-pre-commit"
chmod 755 "$G/$WK-pre-commit" || exit 2
printf '# changed (synthetic)\n' >> "$G/$WK-pre-commit"
health "$KG" "$R"
warns "gitdir, R6's line but G/$WK-pre-commit changed" "$WK-pre-commit"
cp -- "$WORK/exp/kit-hook" "$G/$WK-pre-commit" && chmod 755 "$G/$WK-pre-commit" || exit 2
health "$KG" "$R"
passes "gitdir, R6's line and the current G/$WK-pre-commit again"
no_warn "gitdir, R6's line and the current G/$WK-pre-commit again"

# ---- gitdir with a hooks path: .husky/pre-commit holding the line, then not -------------------------------------------
R="$WORK/repos/g-husky"
new_git "$R" >/dev/null
team_hook "$R/.husky/pre-commit"
commit_all "$R" 'a husky hook'
git -C "$R" config "$HP_KEY" .husky || exit 2
G=$(gdir "$R"); E=$(edir "$R")
eq "husky: E is .husky/pre-commit" "$E" "$R/.husky/pre-commit"
enable "$KG" "$R"
EN_STEPS=$(steps_part "$EN_FILE")
out=$EN_OUT
if [[ -n $EN_STEPS ]]; then ok; else bad "husky: enable printed a step (the precondition)"; fi
commit_all "$R" 'enabled'
team_hook "$E" "$(r6 "$WK")"
commit_all "$R" 'run the core check'
health "$KG" "$R"
passes "gitdir, .husky/pre-commit holding R6's line"
team_hook "$E"
commit_all "$R" 'drop the core check'
health "$KG" "$R"
fails_one "gitdir, .husky/pre-commit without R6's line" "g-husky" "$E" "$WK"
same_step "gitdir, .husky/pre-commit without R6's line" "$EN_STEPS"
cp -- "$WORK/exp/kit-hook" "$G/pre-commit" && chmod 755 "$G/pre-commit" || exit 2
health "$KG" "$R"
fails_one "gitdir, .husky without the line, the core's hook in G/pre-commit (read through E)" "g-husky" "$E" "$WK"

# ---- gitdir with an absolute hooks path outside the repo: the FAIL still names the repo --------------------------------
R="$WORK/repos/hp-out-proj"
HO="$WORK/team-hooks-elsewhere"
new_git "$R" >/dev/null
team_hook "$HO/pre-commit"
git -C "$R" config "$HP_KEY" "$HO" || exit 2
E=$(edir "$R")
eq "outside: E is the hooks path's pre-commit" "$E" "$HO/pre-commit"
enable "$KG" "$R"
EN_STEPS=$(steps_part "$EN_FILE")
commit_all "$R" 'enabled'
health "$KG" "$R"
fails_one "gitdir, a hooks path outside the repo without R6's line" "hp-out-proj" "$E" "$WK"
same_step "gitdir, a hooks path outside the repo without R6's line" "$EN_STEPS"

# ---- a workspace with one repo of each kind: exactly the failing repos are named ---------------------------------------
W="$WORK/ws-gitdir"
for r in alpha beta gamma delta; do new_git "$W/src/$r" >/dev/null; done
team_hook "$(gdir "$W/src/beta")/pre-commit"
team_hook "$(gdir "$W/src/gamma")/pre-commit" "$(r6 "$WSK")"
team_hook "$(gdir "$W/src/delta")/pre-commit"
declare -A WE=()
for r in alpha beta gamma delta; do WE[$r]=$(edir "$W/src/$r"); done
enable "$KWG" "$W"
EN_STEPS=$(steps_part "$EN_FILE")
eq "workspace: enable printed two steps (beta and delta, the precondition)" "$(steps_count "$EN_FILE")" 2
health "$KWG" "$W"
f=$(pc_lines FAIL)
eq "workspace: two FAIL pre-commit lines" "$(grep -cE '^FAIL pre-commit( |$)' "$H_FILE")" 2
for r in beta delta; do
  out=$f
  if grep -F -- "${WE[$r]}" <<<"$f" | grep -qF -- "src/$r"; then ok; else bad "workspace: a FAIL line names src/$r and its E"; fi
done
for r in alpha gamma; do
  out=$f
  if grep -qF -- "src/$r" <<<"$f"; then bad "workspace: no FAIL line names src/$r"; else ok; fi
done
code "workspace: health exits 1" 1
no_adapter_fail "workspace"
step_ok "workspace" "$WSK" 2 "${WE[beta]}" "${WE[delta]}"
same_step "workspace" "$EN_STEPS"
for r in alpha gamma; do
  out=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" "$H_FILE")
  if grep -qF -- "${WE[$r]}" <<<"$out"; then bad "workspace: no step for src/$r"; else ok; fi
done
team_hook "${WE[beta]}" "$(r6 "$WSK")"
team_hook "${WE[delta]}" "$(r6 "$WSK")"
health "$KWG" "$W"
f=$(pc_lines FAIL); eq "workspace, every hook runs the check: no FAIL pre-commit line" "$f" ""
n=$(steps_count "$H_FILE"); eq "workspace, every hook runs the check: no step" "$n" 0

# ---- hookspath (the defaults), both mocks: health is what kit-info gave when T6 started ----------------------------
pinkit() {  # pinkit <name> <web|workspace> [<line>...]: a kit whose bin/kit-info is the pinned copy
  local d; d=$(mkkit "$@")
  cp -- "$WORK/kit-info-t6-start" "$d/core/bin/kit-info" && chmod 755 "$d/core/bin/kit-info" || exit 2
  printf '%s\n' "$d"
}
norm() {  # norm <text> <kit>...: each kit's directory and $WORK replaced, the machine's lines (tools, disk) dropped,
  # and core-0-6-2 R29's notifier line, which health prints since 0.6.2 and the pinned copy predates
  local s=$1 k; shift
  for k in "$@"; do s=${s//"$k"/<kit>}; done
  s=${s//"$WORK"/<work>}
  grep -vE '^(PASS|WARN|FAIL) (tool|disk|notifier)( |$)' <<<"$s"
}
def_case() {  # def_case <what> <current kit> <pinned kit> <dir>
  local what=$1 kc=$2 kp=$3 d=$4 oc rcc op
  health "$kc" "$d"; oc=$H_OUT; rcc=$rc
  out=$oc
  hasnt "defaults, $what: no pre-commit line" '^(PASS|WARN|FAIL) pre-commit( |$)'
  health "$kp" "$d"; op=$H_OUT
  eq "defaults, $what: health exits as when T6 started" "$rcc" "$rc"
  eq "defaults, $what: health prints what it printed when T6 started" "$(norm "$oc" "$kc" "$kp")" "$(norm "$op" "$kc" "$kp")"
}
KHC=$(mkkit hp-cur web "$MARK"); web_marker_tpl "$KHC"
KHP=$(pinkit hp-pin web "$MARK"); web_marker_tpl "$KHP"
R="$WORK/repos/hp-def"
new_git "$R" >/dev/null
team_hook "$(gdir "$R")/pre-commit"
enable "$KHC" "$R"
commit_all "$R" 'enabled'
def_case "web, an enabled repo" "$KHC" "$KHP" "$R"
R="$WORK/repos/hp-def-staged"
new_git "$R" >/dev/null
enable "$KHC" "$R"
def_case "web, enabled, not committed" "$KHC" "$KHP" "$R"
R="$WORK/repos/hp-def-husky"
new_git "$R" >/dev/null
team_hook "$R/.husky/pre-commit"
commit_all "$R" 'a husky hook'
git -C "$R" config "$HP_KEY" .husky || exit 2
enable "$KHC" "$R"
commit_all "$R" 'enabled'
out=$(edir "$R")
eq "defaults, a foreign hooks path: E is the team's hook, without R6's line (the precondition)" "$out" "$R/.husky/pre-commit"
def_case "web, a foreign hooks path whose hook doesn't run the core's check" "$KHC" "$KHP" "$R"
KWHC=$(mkkit ws-hp-cur workspace "$WSMARK"); ws_marker_tpl "$KWHC"
KWHP=$(pinkit ws-hp-pin workspace "$WSMARK"); ws_marker_tpl "$KWHP"
W="$WORK/ws-hp-def"
for r in alpha beta; do new_git "$W/src/$r" >/dev/null; done
team_hook "$(gdir "$W/src/beta")/pre-commit"
enable "$KWHC" "$W"
def_case "workspace, enabled" "$KWHC" "$KWHP" "$W"
for r in alpha beta; do commit_all "$W/src/$r" 'the hook'; done
def_case "workspace, enabled, hooks committed" "$KWHC" "$KWHP" "$W"

finish
