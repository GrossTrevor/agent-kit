# shellcheck shell=bash
# The repo config for agent-verify (core-verify D-1): KEY=value lines, read as data. Sourced; defines functions only.
#   av_load_config <root>  reads each REPO_CONFIG file (config_files), later files winning, then keeps any non-empty
#                          environment value of the same name. Sets and exports each key in the calling shell.
#                          Nothing is expanded or run. A reserved name, or a line that isn't blank, a comment or
#                          KEY=value, is a warning naming <file>:<line>, and is ignored. Needs run.sh's warn.

av_reserved() {  # av_reserved <KEY>: names a config file may never set (R7): programs, bash's own variables, driver state
  case "$1" in
    PATH|HOME|ENV|BASH_ENV|CDPATH|SHELLOPTS|GLOBIGNORE|EXECIGNORE|BASH*|LD_*|GIT_*) return 0 ;;
    IFS|FUNCNEST|POSIXLY_CORRECT|TMOUT|OPTIND|OPTERR|OPTARG|FIGNORE|SHELL|TMPDIR|LANG|LC_*|TIMEFORMAT) return 0 ;;
    PROMPT_*|PS[0-4]|HIST*|COMP_*|COMPREPLY|READLINE_*|EPOCH*|MAIL*|RANDOM|SRANDOM|SECONDS|LINENO|REPLY) return 0 ;;
    PWD|OLDPWD|UID|EUID|PPID|SHLVL|LINES|COLUMNS|IGNOREEOF|INPUTRC|FCEDIT|FUNCNAME|PIPESTATUS|GROUPS|DIRSTACK) return 0 ;;
    ROOT|MODE|VERBOSE|ALL|ACCEPT|ARG|LOGDIR|CORE_HOME|KIT_DIR|AV_*|KA_*|KIT_*|KS_*|KH_*) return 0 ;;
    UNTESTED_*|TEST_LOGS|OPTIONAL_TEST_LOGS|LAST_LOG|ENABLED|STEPS|IN_STEP|WARN_FILE|SKIP_WARNED) return 0 ;;
    EXCLUDE_FILE|TEST_EVIDENCE_DEFAULT) return 0 ;;
  esac
  return 1
}

av_cfg_value() {  # av_cfg_value <text after KEY=>: sets AV_V; "..." or '...' kept whole, else a trailing " # comment" dropped
  local v=$1 dq='^"(.*)"[[:space:]]*(#.*)?$' sq="^'(.*)'[[:space:]]*(#.*)?\$"
  v=${v#"${v%%[![:space:]]*}"}
  if [[ "$v" =~ $dq ]]; then v=${BASH_REMATCH[1]}
  elif [[ "$v" =~ $sq ]]; then v=${BASH_REMATCH[1]}
  else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
  AV_V=$v
}

av_env_fallback() {  # av_env_fallback <root>: ENV_FALLBACK_FROM (R31), run once the config has loaded
  # Each entry is a template (.example, .sample or .template). When the real file beside it (the template's path
  # without its last suffix) isn't a regular file, the template's values are exported, never over a variable that is
  # already set. The real file is never opened: only its type is tested.
  local root=$1 e t real line key re='^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$'
  for e in ${ENV_FALLBACK_FROM:-}; do
    if [[ ! "$e" =~ \.(example|sample|template)$ || "$e" == /* || "/$e/" == *"/../"* ]]; then
      warn "ENV_FALLBACK_FROM: '$e' isn't a template (a relative path ending in .example, .sample or .template); not read"
      continue
    fi
    t="$root/$e"; real="${t%.*}"
    [[ -f "$t" && ! -f "$real" ]] || continue
    while IFS= read -r line || [[ -n "$line" ]]; do
      line=${line%$'\r'}
      [[ "$line" =~ $re ]] || continue
      key=${BASH_REMATCH[2]}
      av_reserved "$key" && continue
      [[ -z "${!key+x}" ]] || continue
      av_cfg_value "${BASH_REMATCH[3]}"
      printf -v "$key" '%s' "$AV_V"
      export "${key?}"
    done < "$t"
  done
  return 0
}

av_guard_env_init() {  # once a run, before the first av_load_config: which guard keys (run.sh) the environment held
  [[ -z "${AV_GUARD_INHERITED+x}" ]] || return 0
  AV_GUARD_INHERITED=" "; local k
  for k in "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"; do [[ -z "${!k:-}" ]] || AV_GUARD_INHERITED+="$k "; done
}

av_extra_fast_guard() {  # R17: an EXTRA_FAST_CMD whose leading NAME= assignments set a guard key exits 2 naming it
  local s=${EXTRA_FAST_CMD:-} name k c q
  while [[ "$s" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)\+?= ]]; do
    name=${BASH_REMATCH[1]}
    for k in "${AV_GUARD_KEYS[@]}" "${AV_STEP_HIDDEN_KEYS[@]}"; do
      if [[ "$name" == "$k" ]]; then
        echo "agent-verify: EXTRA_FAST_CMD sets $k before its command: a guard key is the repo's own config, not a step's to set"
        exit 2
      fi
    done
    s=${s#"${BASH_REMATCH[0]}"}   # past NAME=, then over the value: quotes and backslashes keep its spaces
    q=""
    while [[ -n "$s" ]]; do
      c=${s:0:1}; s=${s:1}
      if [[ -n "$q" ]]; then
        [[ "$c" == "$q" ]] && q=""
        [[ "$q" == '"' && "$c" == $'\\' ]] && s=${s:1}
      elif [[ "$c" == "'" || "$c" == '"' ]]; then q=$c
      elif [[ "$c" == $'\\' ]]; then s=${s:1}
      elif [[ "$c" == [[:space:]] ]]; then break
      fi
    done
  done
  return 0
}

av_load_config() {  # av_load_config <root>
  local root=$1 f n line key re='^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$'
  local -A cfg=()
  local order=() files
  # The copies kit_config_file says to read (lib/common.sh). The driver primes and refuses before this; a caller that
  # didn't gets a warning naming the file, and nothing is loaded.
  if ! kc_trust_prime "$root" || ! files=$(config_files "$root"); then warn "$KC_TRUST_WHY"; return 2; fi
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    n=0
    while IFS= read -r line || [[ -n "$line" ]]; do
      n=$((n + 1)); line=${line%$'\r'}
      [[ -z "${line//[[:space:]]/}" || "$line" =~ ^[[:space:]]*# ]] && continue
      if [[ "$line" =~ $re ]]; then
        key=${BASH_REMATCH[2]}
        if av_reserved "$key"; then warn "$f:$n: $key is reserved; line ignored"; continue; fi
        av_cfg_value "${BASH_REMATCH[3]}"
        [[ -n "${cfg[$key]+x}" ]] || order+=("$key")
        cfg[$key]=$AV_V
      else
        warn "$f:$n: not KEY=value (nothing in config is run or expanded); line ignored"
      fi
    done < "$f"
  done <<<"$files"
  for key in "${order[@]}"; do
    [[ -z "${!key:-}" ]] || continue
    printf -v "$key" '%s' "${cfg[$key]}"
    export "${key?}"
  done
  av_env_fallback "$root"
  case "${MODE:-}" in fast|full) av_extra_fast_guard ;; esac
  return 0
}
