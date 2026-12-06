# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR
# The installer's hook registrations and the sandbox's fail-closed flag (core-install R22, R23, R25; design.md, "Data
# formats: Hooks"). Functions only: sourcing this file runs nothing. The contract each function keeps is in
# tests/test-install-hooks.sh's header. Registration decides which guards run in every session, so anything it can't
# parse or check refuses: a guard silently left out would be fail-open.

# shellcheck source=common.sh
. "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"

# _ki_hooks_entries <file> <side>: checks one schema-1 hooks file with jq and prints one line an entry: id, event,
# matcher (JSON), script, timeout (JSON), onFailure ("block", or "-" when absent or null) and the needs (space-separated),
# tab-separated. onFailure is checked on every entry, whether its needs are set or not (R16, G-4). Dies on anything else.
_ki_hooks_entries() {
  local file=$1 side=$2 res
  [[ -f $file && -r $file ]] || ki_die "$side hooks file $file is not a readable file"
  # shellcheck disable=SC2016  # $-names are jq's
  res=$(jq -r --arg side "$side" --arg file "$file" '
    def ctl: test("[\u0000-\u001f\u007f]");
    ["PreToolUse","PostToolUse","Stop","SubagentStop","UserPromptSubmit","Notification","SessionStart",
     "SessionEnd","PreCompact"] as $events
    | if type != "object" then "E\t\($side) hooks file \($file) is not a JSON object"
      elif (.schema | type) != "number" or .schema != 1 then "E\t\($side) hooks file \($file) has schema \(.schema | tojson), not 1"
      elif (.hooks | type) != "array" then "E\t\($side) hooks file \($file) has no hooks array"
      else .hooks | to_entries[] | .key as $i | .value as $e
        | if ($e | type) != "object" then "E\t\($file): entry \($i) is not an object"
          elif ($e.id | type) != "string" or $e.id == "" or ($e.id | ctl) or ($e.id | test(" "))
            then "E\t\($file): entry \($i) has no usable id"
          elif ($e.event | type) != "string" then "E\t\($e.id): event \($e.event | tojson) is not a string"
          elif $e.event == "PermissionRequest"
            then "E\t\($e.id): PermissionRequest hooks exist only in a run'"'"'s overlay, never in settings"
          elif ($events | index($e.event)) == null then "E\t\($e.id): event \($e.event) is not one the installer registers"
          elif $e.matcher != null and (($e.matcher | type) != "string" or ($e.matcher | ctl))
            then "E\t\($e.id): matcher \($e.matcher | tojson) is not a string or null"
          elif ($e.script | type) != "string" or $e.script == "" or ($e.script | ctl)
            then "E\t\($e.id): script \($e.script | tojson) is not a path"
          elif $e.script | test("(^|/)hawthorne-")
            then "E\t\($e.id): \($e.script) is a Hawthorne hook, which exists only in a run'"'"'s overlay"
          elif ($e.script | startswith("/")) or ($e.script | split("/") | any(. == "" or . == "." or . == ".."))
            then "E\t\($e.id): script \($e.script) is not a plain relative path"
          elif $e.timeout != null and (($e.timeout | type) != "number" or $e.timeout < 1 or $e.timeout != ($e.timeout | floor))
            then "E\t\($e.id): timeout \($e.timeout | tojson) is not a positive whole number"
          elif ($e.needs | type) != "array" or ($e.needs | any(type != "string" or test("^[A-Z][A-Z0-9_]*$") | not))
            then "E\t\($e.id): needs \($e.needs | tojson) is not a list of adapter keys"
          elif $e.onFailure != null and $e.onFailure != "block"
            then "E\t\($e.id): onFailure \($e.onFailure | tojson) is not \"block\" or null"
          else ["R", $e.id, $e.event, ($e.matcher | tojson), $e.script, ($e.timeout | tojson), ($e.onFailure // "-"),
                ($e.needs | join(" "))] | join("\t")
          end
      end' "$file" 2>/dev/null) || ki_die "$side hooks file $file is not valid JSON"
  printf '%s\n' "$res"
}

# ki_hooks_json <core_dir> <kit_dir> <install_home> [<kit_hooks_file>]: see the test's header.
ki_hooks_json() {
  (( $# == 3 || $# == 4 )) || ki_die "ki_hooks_json: usage: <core_dir> <kit_dir> <install_home> [<kit_hooks_file>]"
  declare -F ka_val >/dev/null || ki_die "ki_hooks_json: the adapter isn't loaded (source lib/adapter.sh first)"
  local core=$1 kit=$2 ih kfile=${4:-} lines="" rows="" side base prefix l k v missing t
  local id ev matcher script timeout onf needs real rcore rkit cmd
  ih=$(ki_expand "$3"); ih=${ih%/}
  [[ $ih == /?* && $ih != *[[:cntrl:]]* ]] || ki_die "install directory $3 is not an absolute or ~/ path"
  [[ $ih != *"'"* ]] || ki_die "install directory $3 holds a single quote, which a hook command can't carry"
  lines=$(_ki_hooks_entries "$core/hooks/kit-hooks.json" core) || exit 1
  lines=${lines//$'\n'/$'\n'core$'\t'}; lines="core"$'\t'$lines
  if [[ -n $kfile ]]; then
    t=$(_ki_hooks_entries "$kfile" kit) || exit 1
    t=${t//$'\n'/$'\n'kit$'\t'}; lines+=$'\n'"kit"$'\t'$t
  fi
  # Every entry is checked before any is used, so a refusal prints nothing on stdout. Not a pipe: ki_die must exit
  # this shell, not a subshell.
  while IFS= read -r l; do
    l=${l#*$'\t'}
    [[ $l == E$'\t'* ]] && ki_die "${l#E$'\t'}"
  done <<<"$lines"
  while IFS=$'\t' read -r side t id ev matcher script timeout onf needs; do
    [[ $t == R ]] || continue
    if [[ $side == core ]]; then base=$core; prefix=$ih/core; else base=$kit; prefix=$ih; fi
    [[ -f $base/$script && -x $base/$script ]] ||
      ki_die "$id: $side script $script is not an executable file in $base"
    # R23 on the resolved path: a link to a Hawthorne hook, or out of the core and kit directories, is refused.
    real=$(readlink -f -- "$base/$script") || ki_die "$id: can't resolve $side script $script"
    rcore=$(readlink -f -- "$core") || rcore=$core
    rkit=$(readlink -f -- "$kit") || rkit=$kit
    [[ ${real##*/} != hawthorne-* ]] ||
      ki_die "$id: $script resolves to $real, a Hawthorne hook, which exists only in a run's overlay"
    [[ $real == "$rcore"/* || $real == "$rkit"/* ]] ||
      ki_die "$id: $script resolves to $real, outside the core and the kit"
    missing=""
    for k in $needs; do
      ka_val v "$k" 2>/dev/null || ki_die "$id: needs $k, which is not an adapter key"
      [[ -n $v ]] || missing+=" $k"
    done
    if [[ -n $missing ]]; then rows+="S"$'\t'"$id"$'\t'"${missing# }"$'\n'
    else
      cmd=$prefix/$script
      [[ $cmd != *"'"* ]] || ki_die "$id: script path $cmd holds a single quote, which a hook command can't carry"
      # Bare unless a shell would split or expand it; then single-quoted (core-install D-7: A).
      [[ $cmd != *[!A-Za-z0-9._/+@-]* ]] || cmd="'$cmd'"
      rows+="R"$'\t'"$ev"$'\t'"$matcher"$'\t'"$cmd"$'\t'"$timeout"$'\t'"$onf"$'\n'
    fi
  done <<<"$lines"
  # shellcheck disable=SC2016  # $-names are jq's
  printf '%s' "$rows" | jq -cRn '[inputs | select(length > 0) | split("\t")] as $r
    | {hooks: (reduce ($r[] | select(.[0] == "R")) as $x ({};
                .[$x[1]] += [(if $x[2] == "null" then {} else {matcher: ($x[2] | fromjson)} end)
                  + {hooks: [{type: "command", command: $x[3]}
                             + (if $x[4] == "null" then {} else {timeout: ($x[4] | tonumber)} end)
                             + (if $x[5] == "block" then {onFailure: "block"} else {} end)]}])),
       skipped: [$r[] | select(.[0] == "S") | {id: .[1], missing: (.[2] | split(" "))}]}' ||
    ki_die "ki_hooks_json: jq failed"
}

# ki_sandbox_fail_closed <var>: see the test's header.
ki_sandbox_fail_closed() {
  [[ $# == 1 && $1 =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { printf 'error: ki_sandbox_fail_closed: usage: <var>\n' >&2; return 2; }
  local _ki_os=""
  _ki_os=$(uname -s 2>/dev/null) || _ki_os=""
  if [[ $_ki_os != Linux ]]; then printf -v "$1" '%s' true; return 0; fi
  if command -v bwrap >/dev/null 2>&1 && bwrap --ro-bind / / true >/dev/null 2>&1; then
    printf -v "$1" '%s' true
  else
    printf -v "$1" '%s' false
    ki_warn "bwrap is missing or can't run here, so Claude Code's sandbox may be unavailable: sandbox.failIfUnavailable is false"
  fi
}

# ki_sandbox_setting <var> <existing settings file>: see tests/test-install-sandbox-retry.sh's header. Sets <var> to
# sandbox.failIfUnavailable: true unless every probe try failed and nothing says true was wanted. One failed probe is
# a weak signal (a busy box can fail once), so it retries, and it never writes false over a user's true or over
# anything it can't read: unknown keeps true. Only KI_ALLOW_SANDBOX_FAIL_OPEN=1 lets false win over a user's true.
ki_sandbox_setting() {
  [[ $# == 2 && $1 =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] ||
    { printf 'error: ki_sandbox_setting: usage: <var> <existing settings file>\n' >&2; return 2; }
  local _ki_var=$1 _ki_file=$2 _ki_os="" _ki_tries=${KI_PROBE_TRIES:-3} _ki_slp=${KI_PROBE_SLEEP:-1} _ki_i _ki_cur=""
  [[ $_ki_tries =~ ^[0-9]+$ && $_ki_tries -ge 1 ]] || _ki_tries=3
  _ki_os=$(uname -s 2>/dev/null) || _ki_os=""
  if [[ $_ki_os != Linux ]]; then printf -v "$_ki_var" '%s' true; return 0; fi
  for (( _ki_i = 1; _ki_i <= _ki_tries; _ki_i++ )); do
    if command -v bwrap >/dev/null 2>&1 && bwrap --ro-bind / / --dev /dev --proc /proc true >/dev/null 2>&1; then
      printf -v "$_ki_var" '%s' true
      return 0
    fi
    if (( _ki_i < _ki_tries )); then sleep "$_ki_slp" >/dev/null 2>&1 || true; fi
  done
  # Every try failed. A file that exists but can't be read or parsed, or says true, keeps true.
  if [[ ${KI_ALLOW_SANDBOX_FAIL_OPEN:-} != 1 && ( -e $_ki_file || -L $_ki_file ) ]]; then
    # Only a readable file with exactly one JSON document, an object, whose .sandbox is absent or an object, can say
    # anything but true: an empty file, several documents, another top-level type or a jq failure is unknown.
    if [[ -r $_ki_file ]] && _ki_cur=$(jq -rs 'if length == 1 and (.[0] | type) == "object"
        and ((.[0].sandbox | type) == "null" or (.[0].sandbox | type) == "object")
        then (.[0].sandbox.failIfUnavailable | tojson) else error("not one settings object") end' "$_ki_file" 2>/dev/null) &&
      [[ $_ki_cur != true ]]; then
      :
    else
      printf -v "$_ki_var" '%s' true
      ki_warn "bwrap is missing or can't run here after ${_ki_tries} tries, so Claude Code's sandbox may be unavailable: kept sandbox.failIfUnavailable true (set KI_ALLOW_SANDBOX_FAIL_OPEN=1 to install false)"
      return 0
    fi
  fi
  printf -v "$_ki_var" '%s' false
  ki_warn "bwrap is missing or can't run here, so Claude Code's sandbox may be unavailable: sandbox.failIfUnavailable is false"
}
