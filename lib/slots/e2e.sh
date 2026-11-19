# shellcheck shell=bash
# shellcheck disable=SC2034  # KS_* are read by the scripts that source this
# The e2e slot (docs/specs/capability-slots design 4): the framework-file parser and ks_state_e2e, which lib/slots.sh's
# ks_state dispatches to. Needs lib/adapter.sh, lib/common.sh and lib/slots.sh sourced first. Sourcing it defines
# functions and empty arrays and reads nothing: the framework files are read on the first call that needs them, once a
# process. A framework file is parsed, never sourced or evaluated (design, "Security and privacy").

# One array a field, keyed by framework name. A kit's file replaces the core's of the same name entirely.
declare -gA KS_FW_LABEL=() KS_FW_TOOL=() KS_FW_INSTALL=() KS_FW_SCRIPT=() KS_FW_CMD=() KS_FW_FILES=() \
  KS_FW_EVIDENCE=() KS_FW_SURFACES=() KS_FW_TESTS=()
KS_FW_NAMES=()   # the framework names, in the order they were first read
KS_FW_ERRORS=()  # one E6 message a malformed file (without the "e2e: " prefix)
KS_FW_LOADED=""
KS_E2E_FIELDS=(LABEL TOOL INSTALL SCRIPT CMD FILES EVIDENCE SURFACES TESTS)

# ks__ere_ok <ere>: succeeds when grep -E can compile it (an empty input is enough: only exit status 2 means a bad one).
ks__ere_ok() {
  local rc=0
  grep -E -e "$1" </dev/null >/dev/null 2>&1 || rc=$?
  (( rc != 2 ))
}

# ks__fw_parse <file> <name>: reads one framework file into KS_FW_*, or adds one entry to KS_FW_ERRORS and keeps nothing.
ks__fw_parse() {
  local f=$1 name=$2 line n=0 why="" key known f2 v KA_V=""  # KA_V: ka_unquote_to's result, kept out of the caller's scope
  local -A got=()
  local re='^[[:space:]]*([A-Z][A-Z0-9_]*)=(.*)$'
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    n=$((n + 1))
    [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
    if [[ ! "$line" =~ $re ]]; then why="line $n isn't KEY=value"; break; fi
    key=${BASH_REMATCH[1]}
    known=""
    for f2 in "${KS_E2E_FIELDS[@]}"; do [[ "$f2" == "$key" ]] && known=1; done
    if [[ -z "$known" ]]; then why="line $n: unknown key $key"; break; fi
    ka_unquote_to "${BASH_REMATCH[2]}"
    got[$key]=$KA_V
  done < "$f"
  if [[ -z "$why" ]]; then
    for key in LABEL EVIDENCE TESTS; do
      [[ -n "${got[$key]:-}" ]] || { why="no $key"; break; }
    done
  fi
  if [[ -z "$why" && -z "${got[SCRIPT]:-}" && -z "${got[CMD]:-}" ]]; then why="neither SCRIPT nor CMD"; fi
  if [[ -z "$why" ]] && ! ks__ere_ok "${got[EVIDENCE]}"; then why="EVIDENCE isn't a valid ERE"; fi
  if [[ -n "$why" ]]; then KS_FW_ERRORS+=("framework file $f: $why"); return 1; fi
  for f2 in "${KS_E2E_FIELDS[@]}"; do
    v=${got[$f2]:-}
    printf -v "KS_FW_${f2}[$name]" '%s' "$v"
  done
  return 0
}

# ks__fw_load: reads every E2E_FRAMEWORK_DIRS directory's <name>.conf, once a process.
ks__fw_load() {
  local dirs d f name seen i
  [[ -z "$KS_FW_LOADED" ]] || return 0
  KS_FW_LOADED=1
  KS_FW_NAMES=(); KS_FW_ERRORS=()
  ka_val dirs E2E_FRAMEWORK_DIRS || return 2
  while IFS= read -r d; do
    [[ -n "$d" && -d "$d" ]] || continue
    for f in "$d"/*.conf; do
      [[ -f "$f" ]] || continue
      name=${f##*/}; name=${name%.conf}
      if [[ ! "$name" =~ ^[a-z][a-z0-9-]*$ || "$name" == custom || "$name" == none ]]; then
        KS_FW_ERRORS+=("framework file $f: the name isn't allowed (lower-case letters, digits and -, not custom or none)")
        continue
      fi
      seen=""
      for i in "${KS_FW_NAMES[@]}"; do [[ "$i" == "$name" ]] && seen=1; done
      [[ -n "$seen" ]] || KS_FW_NAMES+=("$name")
      ks__fw_parse "$f" "$name" || continue
    done
  done <<<"$dirs"
  return 0
}

# ks__e2e_file <KS_SRC>: the file to fix, as design 4.5 names it.
ks__e2e_file() {
  case "$1" in
    environment) printf 'the environment' ;;
    repo:* | local:*) printf '%s' "${1#*:}" ;;
    *) printf 'kit/adapter.conf' ;;
  esac
}

# ks_state_e2e <root>: sets KS_STATE, KS_VALUE, KS_SRC, KS_KEY, KS_MSG and KS_FIX, and KS_CFG (where a user sets a repo key).
# Order: framework files (E6), the adapter's choice (E7), the choice (E1-E4), E2E_EVIDENCE_REGEX (E5), then empty:
# unfilled, none: declined, else filled.
ks_state_e2e() {
  local root=$1 fw src file cmd why adapter_fw known="" n
  KS_STATE=""; KS_VALUE=""; KS_SRC=""; KS_KEY=E2E_FRAMEWORK; KS_MSG=""; KS_FIX=""
  ks__repo_cfg
  ks__fw_load || return 2
  if (( ${#KS_FW_ERRORS[@]} )); then
    KS_STATE=invalid; KS_MSG="${KS_FW_ERRORS[0]}"; KS_FIX="fix or remove that file in the kit's e2e directory"
    return 0
  fi
  ka_val adapter_fw E2E_FRAMEWORK || return 2
  if [[ "$adapter_fw" == custom || "$adapter_fw" == none ]]; then
    KS_STATE=invalid; KS_VALUE=$adapter_fw; KS_SRC=kit
    KS_MSG="kit/adapter.conf sets E2E_FRAMEWORK=$adapter_fw; custom and none are a repo's choice, with its own E2E_CMD or reason"
    KS_FIX="remove E2E_FRAMEWORK from kit/adapter.conf, and set it in $KS_CFG"
    return 0
  fi
  ks_value "$root" E2E_FRAMEWORK >/dev/null || return 2
  fw=$KS_V; src=$KS_SRC; file=$(ks__e2e_file "$src")
  KS_VALUE=$fw; KS_SRC=$src
  ks_value "$root" E2E_CMD >/dev/null || return 2
  cmd=$KS_V
  ks_value "$root" E2E_NONE_REASON >/dev/null || return 2
  why=$KS_V
  if [[ -n "$fw" && "$fw" != custom && "$fw" != none && -z "${KS_FW_LABEL[$fw]:-}" ]]; then
    for n in "${KS_FW_NAMES[@]}"; do known+="${known:+, }$n"; done
    KS_STATE=invalid
    KS_MSG="E2E_FRAMEWORK=$fw in $file isn't a framework this kit knows (${known:+$known, }custom, none)"
    KS_FIX="set E2E_FRAMEWORK to one of those in $file"
  elif [[ "$fw" == none && -z "$why" ]]; then
    KS_STATE=invalid
    KS_MSG="E2E_FRAMEWORK=none in $file needs E2E_NONE_REASON (why this repo has no e2e)"
    KS_FIX="add E2E_NONE_REASON=<why this repo has no e2e> to $KS_CFG"
  elif [[ "$fw" == custom && -z "$cmd" ]]; then
    KS_STATE=invalid
    KS_MSG="E2E_FRAMEWORK=custom in $file needs E2E_CMD (the command that runs the e2e tests)"
    KS_FIX="add E2E_CMD=<command> to $KS_CFG"
  elif [[ "$fw" == none && -n "$cmd" ]]; then
    KS_STATE=invalid
    KS_MSG="E2E_FRAMEWORK=none in $file contradicts E2E_CMD; remove one"
    KS_FIX="remove E2E_FRAMEWORK=none or E2E_CMD from $KS_CFG"
  fi
  if [[ -z "$KS_STATE" ]]; then
    ks_value "$root" E2E_EVIDENCE_REGEX >/dev/null || return 2
    if [[ -n "$KS_V" ]] && ! ks__ere_ok "$KS_V"; then
      KS_STATE=invalid
      KS_MSG="E2E_EVIDENCE_REGEX in $(ks__e2e_file "$KS_SRC") isn't a valid ERE"
      KS_FIX="fix E2E_EVIDENCE_REGEX in $(ks__e2e_file "$KS_SRC")"
    fi
  fi
  if [[ -n "$KS_STATE" ]]; then KS_SRC=$src; return 0; fi
  KS_SRC=$src
  if [[ -z "$fw" ]]; then
    KS_STATE=unfilled; KS_SRC=""; KS_VALUE=""
    ks__unfilled e2e E2E_FRAMEWORK
    if [[ -n "$cmd" ]]; then
      KS_FIX="add E2E_FRAMEWORK=custom to $KS_CFG, since E2E_CMD is already set; /onboard files a brief"
    fi
  elif [[ "$fw" == none ]]; then
    KS_STATE=declined; KS_VALUE=none
  else
    KS_STATE=filled
  fi
  return 0
}
