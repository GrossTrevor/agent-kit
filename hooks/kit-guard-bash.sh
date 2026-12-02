#!/usr/bin/env bash
# PreToolUse hook (Bash). Exit 2 = block (stderr shown to Claude); exit 0 = normal permission flow.
#
# Everywhere on this machine (the web kit's guard-bash.sh, with its rule lists built by lib/kit-rules.sh):
#   0. Running a user action script (ACTIONS_DIR; core-workflow D-3). Nothing exempts it; reading one is fine.
#   1. Production actions: the built-in publish and production-migration rules plus the kit's GUARD_PROD_RULES.
#   2. Databases: a non-local database URL or -h host, and destructive tools against a non-local DATABASE_URL.
#   3. Secrets: reading real .env files through the shell.
#   4. The global deny-commands list.
# In kit-enabled repos also:
#   5. The repos' deny-commands lists (.kit and .agent).
#   6. Snapshot rewrites, unless .agent/allow-test-edits.
# Exemptions for 1-3: ERE lines in an allow-commands file. A deny line is never exempted.
# Fails closed: exit 2, ending in kit-info health, when jq or git is missing, the adapter or a library won't load, the
# payload isn't JSON, a GUARD_* entry or a policy line is broken, or anything inside the hook errors.
set -uo pipefail
kh_refuse() { printf 'Kit guard %s can'"'"'t run: %s. Nothing passes until it is fixed: kit-info health\n' "${0##*/}" "$1" >&2; exit 2; }
rc=0
trap 'rc=$?; (( rc == 0 || rc == 2 )) || { printf "Kit guard %s failed (exit %s). Nothing passes until it is fixed: kit-info health\n" "${0##*/}" "$rc" >&2; exit 2; }' EXIT
input=$(cat)

command -v jq >/dev/null 2>&1 || kh_refuse "jq isn't on PATH"
command -v git >/dev/null 2>&1 || kh_refuse "git isn't on PATH"
CORE_HOME=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd) || kh_refuse "can't find the core"
. "$CORE_HOME/lib/adapter.sh"    || kh_refuse "lib/adapter.sh didn't load"
. "$CORE_HOME/lib/common.sh"     || kh_refuse "lib/common.sh didn't load"
. "$CORE_HOME/lib/kit-common.sh" || kh_refuse "lib/kit-common.sh didn't load"
. "$CORE_HOME/lib/kit-rules.sh"  || kh_refuse "lib/kit-rules.sh didn't load"
kh_adapter_ok || kh_refuse "$KH_WHY"

cmd=$(jq -r '.tool_input.command // empty' <<<"$input" 2>/dev/null) || kh_refuse "the hook payload isn't JSON"
[[ -n "$cmd" ]] || exit 0
cwd=$(jq -r '.cwd // empty' <<<"$input" 2>/dev/null); cwd=${cwd:-$PWD}

kr_compile "$cwd"
(( ${#KR_BAD[@]} == 0 )) || kh_refuse "${KR_BAD[0]}"
# In a kit, which copy of each config file to read (kit_config_file): a refusal refuses every command.
if kit_scope "$cwd"; then
  kc_trust_prime "$KS_CFG" || kh_refuse "$KC_TRUST_WHY"
  [[ "$KS_ROOT" == "$KS_CFG" ]] || kc_trust_prime "$KS_ROOT" || kh_refuse "$KC_TRUST_WHY"
  # The Hawthorne guard reads the main checkout's config (base_branch "$main"): in a linked worktree that is a file
  # the two primes above may not have asked about, and base_branch would read a refusal as "unset". Ask here too.
  kit_main=$(kc_main "$KS_ROOT") || kh_refuse "can't find the main checkout of $KS_ROOT"
  [[ "$kit_main" == "$KS_ROOT" || "$kit_main" == "$KS_CFG" ]] || kc_trust_prime "$kit_main" || kh_refuse "$KC_TRUST_WHY"
fi

kn=""; ade=""; ne=""
ka_val kn KIT_NAME
block() { printf 'Blocked by %s guard: %s\n' "$kn" "$*" >&2; exit 2; }

mapfile -t KG_LINES <<<"$cmd"
# kg_m <ERE>: the ERE matches some line of the command (as grep does).
kg_m() { local l; for l in "${KG_LINES[@]}"; do [[ "$l" =~ $1 ]] && return 0; done; return 1; }
# kg_allowed: an allow-commands line matches the command.
kg_allowed() { local e; for e in "${KR_ALLOW[@]}"; do kg_m "${e#*$'\t'}" && return 0; done; return 1; }
# While the trusted-stamp rules apply (VERIFY_STAMP_TRUSTED set), a command over 131072 bytes, or with a line over
# 16384, is refused before any pattern runs: the record-hook pattern's cost grows with a line's length, and a hook that
# times out lets the call through. The lengths are bytes (G-3), whatever locale the hook runs in: a multibyte character
# counts as its bytes, so 8000 of them can't hide under the limit. Fails closed: a length that can't be read refuses.
# With the key empty, nothing runs. The function sets LC_ALL=C as a local, so the rest of the hook keeps its locale.
kg_cap() {
  local LC_ALL=C kg_len r
  kg_len=${#cmd}
  case "$kg_len" in ''|*[!0-9]*) block "this command's length can't be read, and VERIFY_STAMP_TRUSTED is set. Nothing passes until it can." ;; esac
  (( kg_len <= 131072 )) || block "this command is too long ($kg_len bytes; the limit is 131072 bytes while VERIFY_STAMP_TRUSTED is set). Split it, or write the script to a file with the file tools and run it by path."
  for r in "${KG_LINES[@]}"; do
    kg_len=${#r}
    (( kg_len <= 16384 )) || block "this command has a line that is too long ($kg_len bytes; the limit is 16384 bytes per line while VERIFY_STAMP_TRUSTED is set). Split it, or write the script to a file with the file tools and run it by path."
  done
}
(( ${#KR_TRUST[@]} == 0 )) || kg_cap
for r in "${KR_TRUST[@]}"; do kg_m "${r#*|}" && block "${r%%|*}"; done
# G-2: a $( or a case arm split over lines. Only when the command holds a $( or a case ... in, each line is also tried with
# a ) as a command start, which is where the closing ) of the $( or of an arm pattern stands on a later line.
if (( ${#KR_TRUST_ML[@]} > 0 && ${#KG_LINES[@]} > 1 )) && [[ "$cmd" == *\$\(* || "$cmd" =~ case[[:space:]].*[[:space:]]in([[:space:]]|$) ]]; then
  for r in "${KR_TRUST_ML[@]}"; do kg_m "${r#*|}" && block "${r%%|*}"; done
fi
# G-5: a kit verify mode marked user is the user's, in every session (the entries are built in lib/kit-rules.sh).
for r in "${KR_UMODE[@]}"; do
  kg_m "${r#*|}" && block "this is the user's own verify mode ${r%%|*} (VERIFY_KIT_MODES marks it user); give the user the command: agent-verify ${r%%|*}"
done
# G-8: a user verb of Hawthorne or Moab behind a scheduler (systemd-run, at, batch, crontab), or with CLAUDECODE cleared or
# set (env -u CLAUDECODE, env -i, CLAUDECODE=, unset CLAUDECODE), on one line; at and batch also read a heredoc, so a
# verb after one counts. Keep these verb lists like HW_FORBIDDEN's two entries in lib/hawthorne/policy.sh ("the user's own
# Hawthorne commands" and "the user's own Moab commands"); hooks don't source each other's libraries, so they are copied.
if [[ "$cmd" == *hawthorne* || "$cmd" == *moab* ]]; then
  g8_v='(^|[^A-Za-z0-9_.-])(hawthorne[[:space:]]+(approve|start|resume|stop|overlay|init)|moab[[:space:]]+(plan|init|lint|approve|prep|preflight|start|stop|resume|close|checkin))([[:space:];&|)<>"'"'"'`]|$)'
  NL=$'\n'
  g8_c="(^|[;&|(\`{${NL}]|\\\$\\()"'[[:space:]]*((if|then|elif|else|do|while|until|!)[[:space:]]+)*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*((sudo|nohup|exec|command|time|timeout|nice|setsid)([[:space:]]+-?[A-Za-z0-9.]+)*[[:space:]]+)*'
  g8_s="${g8_c}(systemd-run|crontab)([[:space:]]|\$)|${g8_c}at[[:space:]]+(-|now|noon|midnight|teatime|tomorrow|today|next|[0-9])|${g8_c}batch([[:space:]]+(-|<|[0-9])|[[:space:]]*(\$|[;&|)<]))"
  g8_e="${g8_c}(env[[:space:]]+([^;&|]*[[:space:]])?(-[A-Za-z]*i[A-Za-z]*|-u[[:space:]]*CLAUDECODE|--ignore-environment|--unset=CLAUDECODE)([[:space:]]|\$)|CLAUDECODE=|unset[[:space:]]+([^;&|]*[[:space:]])?CLAUDECODE([[:space:];&|)]|\$))"
  g8_h="${g8_c}(systemd-run|crontab|at|batch)([[:space:]]|\$)[^${NL}]*<<.*"
  why8="this puts the user's own Hawthorne or Moab command behind a scheduler or into an environment with CLAUDECODE cleared or set. Those commands refuse an agent for a reason: give the user the exact command to run themselves."
  for r in "${KG_LINES[@]}"; do
    [[ "$r" =~ $g8_v ]] || continue
    [[ "$r" =~ $g8_s || "$r" =~ $g8_e ]] && block "$why8"
  done
  [[ "$cmd" =~ ${g8_h}${g8_v} ]] && block "$why8"
fi
# kg_esc <string> <var>: the string as a literal inside an ERE.
kg_esc() {
  local s=$1 out="" i c
  for (( i = 0; i < ${#s}; i++ )); do
    c=${s:i:1}
    case "$c" in
      .|^|\$|+|\{|\}|\(|\)|\||\[|\]|\\|\*|\?) out+="\\$c" ;;
      *) out+=$c ;;
    esac
  done
  printf -v "$2" '%s' "$out"
}

# ---- 0. Action scripts (D-3): runs before every allow-commands check, so nothing exempts it ----------------------------
ka_val ad ACTIONS_DIR
ad=${ad%/}
if [[ -n "$ad" ]]; then
  kg_esc "$ad" ade
  # kp: a command's position (line start or after a separator, leading whitespace allowed); kw: wrappers that run what
  # follows, with their options (env -i, timeout -s KILL 5, exec -a x, nohup --) and VAR=value; kx: a script run by name
  # (bash/sh/source/. <file>, quoted or not, or ./<file>), the file not absolute, ~, $ or an option. After a shell's
  # -...c the next word is code, so a quoted name takes only options without a c.
  NL=$'\n'
  kp="(^|[;&|(\`])[[:space:]]*"
  kpm="(^|[;&|(\`${NL}{])[[:space:]]*"
  ko='(-[aksuU][[:space:]]+[^[:space:];&|-][^[:space:];&|]*[[:space:]]+|-[^[:space:];&|]*[[:space:]]+)'
  kw="((env|exec|nohup|sudo|command|time|timeout)[[:space:]]+(${ko}|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+|[0-9][0-9a-z.]*[[:space:]]+)*)*"
  kx='((bash|sh|source|\.)[[:space:]]+(((--[^[:space:];&|]*|-|-[^[:space:];&|c-][^[:space:];&|c]*)[[:space:]]+)*[^[:space:];&|"'"'"'/$~-][^[:space:];&|]*|(-[^[:space:];&|c]*[[:space:]]+)*["'"'"'][^[:space:];&|"'"'"'/$~-][^[:space:];&|"'"'"']*)|["'"'"']?\./[^[:space:];&|]+|(bash|sh)[[:space:]]+(-[^[:space:];&|]*[[:space:]]+)*-[^[:space:];&|]*c[^[:space:];&|]*([[:space:]]+-[^[:space:];&|]*)*[[:space:]]+([^A-Za-z0-9_[:space:]"'"'"'-]|[A-Za-z0-9_-]+([^A-Za-z0-9_[:space:];&|)-]|[[:blank:]]+[^[:space:];&|)])|["'"'"']([^A-Za-z0-9_[:space:]"'"'"'-]|[A-Za-z0-9_.+-]+([\\=$<>`{(]|["'"'"'][^[:space:];&|)]))|["'"'"']?(bash|sh|source|exec|env|eval|command|builtin|nohup|time|timeout|sudo|xargs|[A-Za-z0-9_-]*sh[0-9]*|busybox|toybox|batch|parallel)([[:space:];&|<>)"'"'"']|$))|(export[[:space:]]+)?(BASH_ENV|ENV)=[^[:space:];&|]|(bash|sh)[[:space:]]+([+-][^[:space:];&|]*[[:space:]]+)*-[^[:space:];&|]*[il])'
  re="${KR_START}(bash|sh|source|\\.)[[:space:]]+(-[^[:space:];&|]*[[:space:]]+)*[^[:space:];&|]*${ade}/[^[:space:];&|]+"
  re+="|${kp}${kw}[^[:space:];&|]*${ade}/[^[:space:];&|]+"
  why="running a user action script — action scripts in $ad are written for the user to run themselves, never by an agent. Reading one (cat, less, ls) is fine. Stop and give the user the exact command."
  kg_m "$re" && block "$why"
  # cd into the directory (or a subdirectory), then a script run by name later, on the same line or a later one. What
  # follows is cut at a later cd or pushd that can leave (a target starting with /, ~, - or .., or a bare cd; one in a
  # ( group doesn't change this shell's directory), and, when the cd opened a ( group, at the ) that closes it.
  cdre="${kpm}cd[[:space:]]+[\"']?([^[:space:];&|\"']*/)?${ade}(/[^[:space:];&|\"']*)?[\"']?[[:space:]]*([;&|${NL}]|\$)"
  cutlv="(^|[;&|\`${NL}])[[:space:]]*(cd|pushd)[[:blank:]]+[\"']?(/|~|-|\\.\\.([/\"'[:blank:];&|)${NL}]|\$))"
  cutlv+="|(^|[;\`${NL}]|&&|\\|\\|)[[:space:]]*(cd|pushd)([[:blank:]]+(;|&&|\\|\\||${NL}|\$)|${NL}|\$)"
  # A bare `cd;` right after the cd form cuts it only when the cd form starts the command (lead): nothing earlier
  # can then have changed HOME or redefined cd. The heuristic above stays for the rest.
  cut3=""
  [[ "$cmd" =~ (HOME|CDPATH)=|unset[[:space:]]|\(\)|function[[:space:]] ]] || cut3="|^(&&|;|${NL})[[:space:]]*cd[[:blank:]]*(;|&&|\\|\\||${NL}|\$)"
  rest=$cmd; lead=1
  while [[ "$rest" =~ $cdre ]]; do
    m=${BASH_REMATCH[0]}; pre=${rest%%"$m"*}; rest=${rest#*"$m"}
    # The cd's own terminator stays at the front of what follows, so a later bare cd sees its && or ||.
    case "${m: -1}" in [\;\&\|]|"$NL") rest=${m: -1}$rest ;; esac
    ar=$rest
    cutre=$cutlv; (( lead )) && [[ -z "${pre//[[:space:]]/}" ]] && cutre+=$cut3; lead=0
    [[ "$m" == "("* ]] && cutre="\\)|$cutre"
    [[ "$rest" =~ $cutre ]] && ar=${rest%%"${BASH_REMATCH[0]}"*}
    [[ "$ar" =~ ${kpm}${kw}${kx} ]] && block "$why"
  done
  # The payload's cwd is inside the directory: a script named relative to it, up to a cd to a path elsewhere.
  if [[ "$cwd/" =~ (^|/)${ade}/ ]]; then
    ar=$cmd
    [[ "$ar" =~ (^|[\;\&\|\(\`${NL}])[[:space:]]*(cd|pushd)[[:space:]]+[\"\']?[/~] ]] && ar=${ar%%"${BASH_REMATCH[0]}"*}
    # A relative cd into the directory's own path is elsewhere from in here (even as text in a commit message).
    [[ "$ar" =~ (^|[[:space:]\;\&\|\(\`])(cd|pushd)[[:space:]]+[\"\']?[^[:space:]\;\&\|\"\']*${ade} ]] && ar=${ar%%"${BASH_REMATCH[0]}"*}
    [[ "$ar" =~ ${kpm}${kw}${kx} ]] && block "$why"
  fi
fi

# ---- 1. Production actions ----------------------------------------------------------------------------------------------
for r in "${KR_PROD[@]}"; do
  if kg_m "${r#*|}" && ! kg_allowed; then
    block "${r%%|*} — agents never deploy, promote, publish or migrate production. Stop and give the user the exact command to run themselves. (Exempt a safe variant with a line in allow-commands.)"
  fi
done

# ---- 2. Databases -------------------------------------------------------------------------------------------------------
KG_LH=""
is_local() {
  if [[ -z "$KG_LH" ]]; then
    local base="$cwd" h
    if kit_scope "$cwd"; then base=$KS_CFG; else base=$(repo_root "$cwd") || base=$cwd; fi
    h=$(cfg_get "$base" LOCAL_DB_HOSTS) || kh_refuse "LOCAL_DB_HOSTS can't be read: kit_config_file refused the config in $base"
    KG_LH=" ${KR_LOCAL_HOSTS[*]} ${h//$'\n'/ } "
  fi
  [[ "$KG_LH" == *" $1 "* ]]
}
re_url='(postgres(ql)?|mysql|mariadb|mongodb(\+srv)?|rediss?)://([^@/[:space:]]*@)?\[?([^]/:?[:space:]"'"'"']+)'
KG_H=""
# url_host <text>: every database URL on every line is checked. KG_H is the first non-local host, else the last host.
url_host() {
  local l rest m found=1; KG_H=""
  while IFS= read -r l || [[ -n "$l" ]]; do
    rest=$l
    while [[ "$rest" =~ $re_url ]]; do
      m=${BASH_REMATCH[0]}; KG_H=${BASH_REMATCH[5]}; found=0
      is_local "$KG_H" || return 0
      rest=${rest#*"$m"}
    done
  done <<<"$1"
  return $found
}
if [[ "$cmd" == *://* ]]; then
  url_host "$cmd"
  if [[ -n "$KG_H" ]] && ! is_local "$KG_H" && ! kg_allowed; then
    block "this command names a non-local database ($KG_H). Agents only touch local or throwaway databases. Ask the user."
  fi
fi
if [[ "$cmd" == *-h* || "$cmd" == *--host* ]]; then
  if kg_m "${KR_START}(psql|pg_dump|pg_restore|mysql|mongosh|redis-cli)[^|;&]*[[:space:]](-h|--host)[[:space:]=]*([^[:space:]]+)"; then
    h=""
    for l in "${KG_LINES[@]}"; do
      if [[ "$l" =~ ^.*[[:space:]](-h|--host)[[:space:]=]*([^[:space:]]+) ]]; then h=${BASH_REMATCH[2]}; break; fi
    done
    is_local "$h" || kg_allowed || block "this command connects to a non-local database host ($h). Ask the user."
  fi
fi
for r in "${KR_DB[@]}"; do
  kg_m "${r#*|}" || continue
  kg_allowed && break
  # Which database would it hit? An inline URL, else DATABASE_URL in the env files the tool reads.
  url=""
  re_inl='(DATABASE_URL|DIRECT_URL|POSTGRES_URL)=[^[:space:]]+'
  [[ "$cmd" =~ $re_inl ]] && url=${BASH_REMATCH[0]}
  if [[ -z "$url" ]]; then
    root=$(repo_root "$cwd" || true)
    for f in "$cwd/.env.local" "$cwd/.env" ${root:+"$root/.env.local"} ${root:+"$root/.env"}; do
      [[ -f "$f" ]] || continue
      while IFS= read -r l || [[ -n "$l" ]]; do
        if [[ "$l" =~ ^[[:space:]]*(export[[:space:]]+)?(DATABASE_URL|DIRECT_URL|POSTGRES_URL)[[:space:]]*= ]]; then url=$l; break; fi
      done <"$f" 2>/dev/null
      [[ -n "$url" ]] && break
    done
  fi
  url=${url:-${DATABASE_URL:-}}
  url_host "$url"
  if [[ -n "$KG_H" ]] && ! is_local "$KG_H"; then
    block "${r%%|*}: this migration/reset command would run against a non-local database ($KG_H, from DATABASE_URL). Point DATABASE_URL at a local database first, or ask the user."
  fi
  break
done

# ---- 3. Real .env files through the shell -------------------------------------------------------------------------------
# .env, .env.local, ... and named env files such as keys.env or prod.env.
envref='(^|[[:space:]/=<"'"'"'])(\.env(\.[A-Za-z0-9_-]+)*|[A-Za-z0-9_-]+\.env)([[:space:]"'"'"';|&)>]|$)'
if [[ "$cmd" == *.env* ]] && kg_m "$envref"; then
  # kg_sub <var> <ERE> <template> <trailing group>: sed's s///g in bash; \1-\3 in the template are groups.
  kg_sub() {
    local -n _v=$1
    local ere=$2 tpl=$3 tg=$4 rest=$_v out="" m pre p t
    while [[ -n "$rest" && "$rest" =~ $ere ]]; do
      m=${BASH_REMATCH[0]}; t=$tpl
      t=${t//'\1'/${BASH_REMATCH[1]:-}}; t=${t//'\2'/${BASH_REMATCH[2]:-}}; t=${t//'\3'/${BASH_REMATCH[3]:-}}; t=${t//'\4'/${BASH_REMATCH[4]:-}}
      if (( tg > 0 )) && [[ -z "${BASH_REMATCH[tg]:-}" ]]; then
        p=$(( ${#rest} - ${#m} ))   # the match ends the string, so it starts at a known place
      else
        pre=${rest%%"$m"*}; p=${#pre}
      fi
      out+="${rest:0:p}$t"; rest=${rest:p+${#m}}
    done
    _v="$out$rest"
  }
  # kg_hd (G-9, R15, D-1 A): stripped becomes the command without the body of each heredoc that only writes text to one
  # named file. Its start line is exactly `cat > F <<'X'`, `cat <<'X' > F`, `tee F <<'X'` or `tee F <<'X' >/dev/null`
  # ("X" and <<- too), with no leading blank and nothing else on it: F is one plain name that envref doesn't match, not
  # an option and not under /dev or /proc. The body runs to the first line equal to X (under <<-, tabs then X, which
  # bash also takes as the end). The start and closing lines are kept, and so is every other line. Fail-closed: with no
  # closing line nothing more is dropped, and neither is anything after a line, outside a dropped body, that could put
  # the next line outside a command position (a quote, backslash, $, backtick, parenthesis, brace, bracket or another
  # <<) or change what cat or tee runs (=, alias, hash, enable, function, source or ., eval, shopt, PATH). One pass.
  kg_hd() {
    local b='[[:blank:]]' f='([A-Za-z0-9_.~+,@%:/][A-Za-z0-9_.~+,@%:/-]*)' q="('[A-Za-z0-9_]+'|\"[A-Za-z0-9_]+\")"
    local s1 s2 s3 plain redef cl l t d x n=${#KG_LINES[@]} i=0 j drop=0 tb=$'\t' IFS=$'\n'
    local -a kept=()
    s1="^cat${b}+>${b}+${f}${b}+<<(-?)${q}${b}*\$"
    s2="^cat${b}+<<(-?)${q}${b}+>${b}+${f}${b}*\$"
    s3="^tee${b}+${f}${b}+<<(-?)${q}(${b}+>/dev/null)?${b}*\$"
    plain='^[A-Za-z0-9_.~+,@%:/*?!#&|;<>[:blank:]-]*$'
    redef='(^|[^A-Za-z0-9_])(alias|hash|enable|function|source|eval|shopt|PATH)([^A-Za-z0-9_]|$)|(^|[;&|])[[:blank:]]*\.([[:blank:]]|$)'
    while (( i < n )); do
      l=${KG_LINES[i]}
      if [[ "$l" =~ $s1 ]]; then t=${BASH_REMATCH[1]} d=${BASH_REMATCH[2]} x=${BASH_REMATCH[3]}
      elif [[ "$l" =~ $s2 ]]; then d=${BASH_REMATCH[1]} x=${BASH_REMATCH[2]} t=${BASH_REMATCH[3]}
      elif [[ "$l" =~ $s3 ]]; then t=${BASH_REMATCH[1]} d=${BASH_REMATCH[2]} x=${BASH_REMATCH[3]}
      else
        [[ "$l" =~ $plain && ! "$l" =~ $redef ]] || break
        kept+=("$l"); i=$(( i + 1 )); continue
      fi
      [[ "$t" =~ $envref || "$t" == /dev/* || "$t" == /proc/* ]] && break
      x=${x:1:${#x}-2}; cl="^${x}\$"; [[ -n "$d" ]] && cl="^${tb}*${x}\$"
      kept+=("$l"); i=$(( i + 1 )); j=$i
      while (( j < n )) && [[ ! "${KG_LINES[j]}" =~ $cl ]]; do j=$(( j + 1 )); done
      (( j < n )) || break
      kept+=("${KG_LINES[j]}"); drop=1; i=$(( j + 1 ))
    done
    (( drop )) || return 0
    (( i < n )) && kept+=("${KG_LINES[@]:i}")
    stripped="${kept[*]}"
  }
  stripped=$cmd
  [[ "$cmd" == *'<<'* ]] && kg_hd
  # A template copy (cp <template> <env file>) exempts only its own two operands, not the rest of the command.
  kg_sub stripped '(^|[;&|[:space:]])cp[[:space:]]+[^[:space:]]*\.env\.(example|sample|template)[[:space:]]+[^[:space:]]*\.env(\.local)?([[:space:]]|$)' '\1X\4' 4
  kg_sub stripped '\.env\.(example|sample|template|defaults)([^A-Za-z0-9_-]|$)' 'X\2' 2
  # The kit's own config files (REPO_CONFIG entries ending in .env) hold no secrets.
  for n in "${KR_ENV_EXEMPT[@]}"; do
    [[ "$n" == .env || "$n" == .env.* ]] && continue
    kg_esc "$n" ne
    kg_sub stripped "(^|[^A-Za-z0-9_-])${ne}([^A-Za-z0-9_.-]|\$)" '\1X\2' 2
  done
  # Existence checks don't read the file: [ -f .env ], [[ ! -e x/.env ]], test -s .env
  kg_sub stripped '(\[\[?|test)[[:space:]]+(![[:space:]]+)?-[efrsd][[:space:]]+["'"'"']?[^[:space:]"'"'"';|&]*\.env["'"'"']?' '\1 X' 0
  if [[ "$stripped" =~ $envref ]]; then
    kg_allowed || block "this command touches a real .env file, which holds secrets. Use .env.example for variable names; ask the user for anything else."
  fi
fi

# ---- 4/5. Deny lists ----------------------------------------------------------------------------------------------------
gdir="$HOME/.config/$kn/"
scope=""
for e in "${KR_DENY[@]}"; do
  src=${e%%$'\t'*}; pat=${e#*$'\t'}
  if [[ "$src" != "$gdir"* ]]; then
    [[ -n "$scope" ]] || { if kit_scope "$cwd"; then scope=on; else scope=off; fi; }
    [[ "$scope" == on ]] || continue
  fi
  kg_m "$pat" && block "this command matches the deny list ('$pat' in $src). Ask the user to run it themselves."
done

# ---- 6. Snapshot rewrites -----------------------------------------------------------------------------------------------
if (( ${#KR_SNAP[@]} > 0 )); then
  [[ -n "$scope" ]] || { if kit_scope "$cwd"; then scope=on; else scope=off; fi; }
  if [[ "$scope" == on ]] && ! kit_test_edits_allowed "$KS_ROOT" && { [[ "$KS_CFG" == "$KS_ROOT" ]] || ! kit_test_edits_allowed "$KS_CFG"; }; then
    for r in "${KR_SNAP[@]}"; do
      if kg_m "${r#*|}"; then
        block "${r%%|*}: this rewrites test snapshots. Snapshots encode expected output; fix the code, or explain why the snapshot is wrong and let the user allow it (touch .agent/allow-test-edits)."
      fi
    done
  fi
fi
exit 0
