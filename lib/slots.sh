# shellcheck shell=bash
# shellcheck disable=SC2034  # KS_* are read by the scripts that source this
# Capability slots (docs/specs/capability-slots). A slot is data plus a state function: the registry below names keys
# that already exist, and ks_state works out, for a root, whether a slot is filled, declined, unfilled or invalid, and
# from which layer. Three consumers print that state (kit-info slots, agent-verify, /onboard). Nothing a hook runs
# reads this file (R10): it is never sourced by lib/adapter.sh, lib/common.sh or anything under hooks/.
#
# Needs lib/adapter.sh and lib/common.sh sourced first. It defines functions and arrays and runs nothing when sourced,
# so sourcing it twice changes nothing. Functions are ks_*, variables KS_*. Repo config is parsed the way cfg_get
# parses it (lib/common.sh), never sourced.

# id|kind|required|additive|keys (space-separated; the first is the choice key)|owner|what runs|evidence
KS_SLOTS=(
  "e2e|run|yes|no|E2E_FRAMEWORK E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_FRAMEWORK_DIRS E2E_COMPOSE|capability-slots|agent-verify e2e|the framework's EVIDENCE in the run's output"
  "stack|run|yes|no|VERIFY_STACKS EXTRA_FAST_CMD|core-verify|agent-verify fast and full steps|the test-evidence check per package (TEST_EVIDENCE_REGEX)"
  "graph|tool|no|no|VERIFY_GRAPHS|core-verify|the affected-package graph in agent-verify diff|the affected-package list in diff"
  "formatter|run|no|no|FORMATTERS|core-verify|the PostToolUse format hook|problems go back to the agent"
  "scanner-rules|list|no|yes|SCAN_RULE_PACKS|core-verify|the semgrep step in agent-verify full|the step's findings"
  "secrets|run|no|no||core-verify|the gitleaks step in agent-verify full|the step's result"
  "prod-guards|list|no|yes|GUARD_PROD_RULES GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS|core-hooks|the Bash guard hook|the merged list in kit-info slots, and the guard's contract tests"
  "client-prefixes|list|no|yes|CLIENT_EXPOSED_PREFIXES|core-verify|the client-exposed-secrets scan in agent-verify full|the scan's result"
  "credentials|tool|no|no|KIT_CREDENTIALS kit_credentials_ok_for|core|kit-info credentials|the credentials verdict (UNKNOWN when empty)"
)
# Repo-config keys (ADAPTER.md "Repo config keys"), which aren't adapter keys. All default to empty.
KS_REPO_KEYS=(E2E_CMD E2E_NONE_REASON E2E_EVIDENCE_REGEX E2E_COMPOSE EXTRA_FAST_CMD TEST_EVIDENCE_REGEX)

# ks__files <root>: the repo-config files that exist, in load order, as KS_FP (path), KS_FN (REPO_CONFIG entry) and
# KS_FL (label: repo for the first entry, local for the others). Each is found in the root, else in its main checkout.
# KS_FP is the file kit_config_file says to read in its place (core-config-trust R1-R3): an approved copy, the file
# itself, or no entry at all for an unapproved one (the label and position still count). Returns 2, with KC_TRUST_WHY
# set, when kit_config_file refuses a file: a caller never reads that as "no files".
ks__files() {
  local r=$1 m="" c list n=0 p
  KS_FP=(); KS_FN=(); KS_FL=()
  ka_val list REPO_CONFIG
  while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    p=""
    if [[ -f "$r/$c" ]]; then p="$r/$c"
    else
      [[ -n "$m" ]] || m=$(kc_main "$r")  # only when the root doesn't have it: from a worktree, say
      [[ -f "$m/$c" ]] && p="$m/$c"
    fi
    if [[ -n "$p" ]]; then
      kc_trust "$p" config || { KS_FP=(); KS_FN=(); KS_FL=(); return 2; }
      if [[ -n "$KC_READ" ]]; then
        KS_FP+=("$KC_READ"); KS_FN+=("$c")
        if (( n == 0 )); then KS_FL+=(repo); else KS_FL+=(local); fi
      fi
    fi
    n=$((n + 1))
  done <<<"$list"
}

# ks__file_get <file> <KEY>: sets KS_FV to the value on the file's last KEY= line, read as cfg_get reads it (an optional
# leading `export `, "..." or '...' kept whole, else a trailing " # comment" and trailing space dropped). Returns 0
# when the file has a KEY= line (KS_FV may be empty: an empty line is a value), 1 when it has none.
ks__file_get() {
  local f=$1 key=$2 line v="" re dq sq found=1
  re="^[[:space:]]*(export[[:space:]]+)?${key}=(.*)\$"
  dq='^"(.*)"[[:space:]]*(#.*)?$'; sq="^'(.*)'[[:space:]]*(#.*)?\$"
  KS_FV=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%$'\r'}
    [[ "$line" =~ $re ]] || continue
    found=0
    v=${BASH_REMATCH[2]}
    v=${v#"${v%%[![:space:]]*}"}
    if [[ "$v" =~ $dq ]]; then v=${BASH_REMATCH[1]}
    elif [[ "$v" =~ $sq ]]; then v=${BASH_REMATCH[1]}
    else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
  done < "$f"
  KS_FV=$v
  return "$found"
}

# Keys that consumers read only from the adapter (kit, then core), so a repo file or the environment can't set them
# (D-5, D-6, G-12).
KS_ADAPTER_ONLY=(VERIFY_STACKS GUARD_PROD_RULES GUARD_DESTRUCTIVE_DB GUARD_LOCAL_DB_HOSTS GUARD_SNAPSHOT_RULES PROTECTED_TEST_GLOBS VERIFY_GRAPHS FORMATTERS SCAN_RULE_PACKS CLIENT_EXPOSED_PREFIXES)

# ks__layered <KEY>: 0 when the environment and repo config files can set the key; 1 for an adapter-only key.
ks__layered() {
  local k
  for k in "${KS_ADAPTER_ONLY[@]}"; do [[ "$k" == "$1" ]] && return 1; done
  return 0
}

# ks_value <root> <KEY>: sets KS_V and KS_SRC and prints the value. The highest layer with a non-empty value wins: the
# environment (source `environment`), the repo-config files last first (`repo:<file>` for the first REPO_CONFIG entry,
# `local:<file>` for any other), the adapter (`kit`), then the key's default (`core`). A KEY= line on the highest file
# that has one wins even when empty (D-7): KS_V is "" and nothing prints, except for an additive key, where an
# empty line adds nothing and the walk goes on. An adapter-only key reads the adapter alone.
ks_value() {
  local root=$1 key=$2 i
  KS_V=""; KS_SRC=core
  [[ "$key" =~ ^[A-Z][A-Z0-9_]*$ ]] || { printf 'slots: bad key name %s\n' "$key" >&2; return 2; }
  if ks__layered "$key"; then
    if [[ -n "${!key:-}" ]]; then KS_V=${!key}; KS_SRC=environment; printf '%s\n' "$KS_V"; return 0; fi
    ks__files "$root" || return 2
    for (( i = ${#KS_FP[@]} - 1; i >= 0; i-- )); do
      # an empty line stops the walk (D-7) unless the key is additive: a higher layer adds and never removes
      if ks__file_get "${KS_FP[i]}" "$key" && { [[ -n "$KS_FV" ]] || [[ "${KA_KIND[$key]:-}" != a ]]; }; then
        KS_V=$KS_FV; KS_SRC="${KS_FL[i]}:${KS_FN[i]}"
        [[ -z "$KS_V" ]] || printf '%s\n' "$KS_V"
        return 0
      fi
    done
  fi
  if [[ -n "${KA_KIND[$key]:-}" ]]; then
    ka_val KS_V "$key" || return 2
    [[ -n "${KA_FROM[$key]:-}" && -n "$KS_V" ]] && KS_SRC=kit
  fi
  [[ -z "$KS_V" ]] || printf '%s\n' "$KS_V"
  return 0
}

# ks__repo_cfg: where a user sets a repo key: REPO_CONFIG_EDIT when it is a REPO_CONFIG entry, else the first entry.
ks__repo_cfg() {
  local list v line
  ka_val list REPO_CONFIG; ka_val v REPO_CONFIG_EDIT
  KS_CFG=${list%%$'\n'*}
  [[ -n "$v" ]] || return 0
  while IFS= read -r line; do
    [[ "$line" == "$v" ]] && { KS_CFG=$v; return 0; }
  done <<<"$list"
  return 0
}

# ks__merged <root> <KEY>: sets KS_V to an additive key's merged list: the adapter's lines (default then kit), then each
# repo-config file's value in load order, then the environment's, skipping empty values. A higher layer adds; it never
# removes. An adapter-only key has only the adapter's lines.
ks__merged() {
  local root=$1 key=$2 i v
  ka_val v "$key" || return 2
  if ks__layered "$key"; then
    ks__files "$root" || return 2
    for (( i = 0; i < ${#KS_FP[@]}; i++ )); do
      if ks__file_get "${KS_FP[i]}" "$key" && [[ -n "$KS_FV" ]]; then v+="${v:+$'\n'}$KS_FV"; fi
    done
    [[ -z "${!key:-}" ]] || v+="${v:+$'\n'}${!key}"
  fi
  KS_V=$v
}

# ks_state <root> <id>: sets KS_STATE (filled, declined, unfilled or invalid), KS_VALUE, KS_SRC, KS_KEY (the key that
# filled it), KS_MSG and KS_FIX. Dispatches to ks_state_<id> <root> when that's defined.
ks_state() {
  local root=$1 id=$2 row r keys choice kind required="" fb ik keep
  KS_STATE=""; KS_VALUE=""; KS_SRC=""; KS_KEY=""; KS_MSG=""; KS_FIX=""
  if declare -F "ks_state_${id//-/_}" >/dev/null; then "ks_state_${id//-/_}" "$root"; return $?; fi
  if declare -F "ks_state_$id" >/dev/null; then "ks_state_$id" "$root"; return $?; fi
  row=""
  for r in "${KS_SLOTS[@]}"; do [[ "${r%%|*}" == "$id" ]] && { row=$r; break; }; done
  [[ -n "$row" ]] || { printf 'slots: no slot %s\n' "$id" >&2; return 2; }
  IFS='|' read -r _ kind required _ keys _ <<<"$row"
  read -r choice _ <<<"$keys"
  ks__repo_cfg
  if [[ -z "$choice" ]]; then  # nothing to fill: the slot is always on
    KS_STATE=filled; KS_VALUE=core; KS_SRC=core
    return 0
  fi
  KS_KEY=$choice
  ks_value "$root" "$choice" >/dev/null || return 2
  KS_VALUE=$KS_V
  if [[ -z "$KS_VALUE" && "$id" == stack ]]; then  # a repo with no stack module can still say what fast runs
    fb=EXTRA_FAST_CMD
    ks_value "$root" "$fb" >/dev/null || return 2
    if [[ -n "$KS_V" ]]; then KS_VALUE=$KS_V; KS_KEY=$fb; fi
  fi
  if [[ -z "$KS_VALUE" ]]; then
    KS_STATE=unfilled; KS_SRC=""
    ks__unfilled "$id" "$choice"
    return 0
  fi
  KS_STATE=filled
  ik=$KS_KEY
  if [[ "${KA_KIND[$ik]:-}" == a ]]; then
    keep=$KS_SRC
    ks__merged "$root" "$ik" || return 2
    KS_VALUE=$KS_V; KS_SRC=$keep
  fi
  return 0
}

# ks__unfilled <id> <choice key>: the message and the fix line for a slot with nothing in it.
ks__unfilled() {
  local id=$1 key=$2
  case "$id" in
    e2e)
      KS_MSG="no framework chosen"
      KS_FIX="add E2E_FRAMEWORK=<playwright|hurl|bats|maestro|custom|none> to $KS_CFG; /onboard files a brief" ;;
    stack)
      KS_MSG="no stack module and no EXTRA_FAST_CMD, so fast checks nothing"
      KS_FIX="set VERIFY_STACKS in the kit's adapter, or EXTRA_FAST_CMD in $KS_CFG" ;;
    *)
      KS_MSG="nothing set for $key"
      KS_FIX="set $key in the kit's adapter or in $KS_CFG" ;;
  esac
}

# ks_attention <root>: the Needs attention lines, one per slot, without markup. A required slot that is unfilled, an
# invalid slot, and a slot filled from outside the committed config (R25) each get one. Optional unfilled slots get none.
ks_attention() {
  local root=$1 r id req src
  for r in "${KS_SLOTS[@]}"; do
    id=${r%%|*}
    IFS='|' read -r _ _ req _ <<<"$r"
    ks_state "$root" "$id" || continue
    case "$KS_STATE" in
      unfilled) [[ "$req" == yes ]] && printf '%s: %s — %s\n' "$id" "$KS_MSG" "$KS_FIX" ;;
      invalid) printf '%s: invalid config — %s\n' "$id" "$KS_MSG" ;;
      filled | declined)
        src=$KS_SRC
        case "$src" in
          environment) printf '%s: %s comes from the environment, not the committed config (%s)\n' "$id" "$KS_KEY" "$KS_CFG" ;;
          local:*) printf '%s: %s comes from the local file %s, not the committed config (%s)\n' "$id" "$KS_KEY" "${src#local:}" "$KS_CFG" ;;
        esac ;;
    esac
  done
  return 0
}
