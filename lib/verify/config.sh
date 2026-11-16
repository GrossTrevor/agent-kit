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

av_load_config() {  # av_load_config <root>
  local root=$1 f n line key re='^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$'
  local -A cfg=()
  local order=()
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
  done < <(config_files "$root")
  for key in "${order[@]}"; do
    [[ -z "${!key:-}" ]] || continue
    printf -v "$key" '%s' "${cfg[$key]}"
    export "${key?}"
  done
  return 0
}
