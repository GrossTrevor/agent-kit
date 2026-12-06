# shellcheck shell=bash
# shellcheck disable=SC2034  # KSF_* are read by the scripts that source this
# The surface detector, design §6.1-§6.2 (capability-slots T6).
# Needs lib/adapter.sh, lib/common.sh, lib/slots.sh, lib/slots/e2e.sh and lib/verify/scan.sh sourced first.

KSF_SURF_ORDER=(mobile web-ui http-api cli)
KSF_WEB_DEPS=(react-dom vue svelte @sveltejs/kit next nuxt astro solid-js @angular/core @remix-run/react)
KSF_API_DEPS=(express fastify koa hono @nestjs/core)

# ksf_glob_match <relative path> <glob>: one framework FILES glob against one path, with globstar's meaning: `*` and `?`
# stay inside a path segment, `**/` is any number of directories (none included), `**` is anything. Regexes are cached.
# ksf__class_nosl <class body>: the body without `/`. A range from `/` starts at `0` ([/-9] is [0-9]), one to `/` ends at
# `.`; a range of only `/` and a bare `/` are dropped. [:name:] classes and doubled backslashes pass through.
ksf__class_nosl() {
  local b=$1 out="" i=0 c n d t
  while ((i < ${#b})); do
    c=${b:i:1}; n=${b:i+1:1}
    if [[ "${b:i:2}" == '[:' && "${b:i+2}" == *':]'* ]]; then
      t=${b:i+2}; t="[:${t%%:]*}:]"; out+=$t; i=$((i + ${#t})); continue
    fi
    if [[ "$c" == $'\\' ]]; then out+="${b:i:2}"; i=$((i + 2)); continue; fi
    if [[ "$n" == '-' ]] && ((i + 2 < ${#b})); then
      d=${b:i+2:1}
      if [[ "$c" == / && "$d" == / ]]; then :
      elif [[ "$c" == / ]]; then out+="0-$d"
      elif [[ "$d" == / ]]; then out+="$c-."
      else out+="$c-$d"; fi
      i=$((i + 3)); continue
    fi
    [[ "$c" == / ]] || out+=$c
    i=$((i + 1))
  done
  printf '%s' "$out"
}
declare -gA KSF_REC=()
ksf_glob_match() {
  local g=$2 re="" c i j neg body rest pre cc
  if [[ -z "${KSF_REC[$g]+x}" ]]; then
    for ((i = 0; i < ${#g}; i++)); do
      c=${g:i:1}
      case "$c" in
        '*')
          if [[ "${g:i:3}" == '**/' ]]; then re+='(.*/)?'; i=$((i + 2))
          elif [[ "${g:i:2}" == '**' ]]; then re+='.*'; i=$((i + 1))
          else re+='[^/]*'; fi ;;
        '?') re+='[^/]' ;;
        '[')  # a bracket class, as globstar reads it: passed through; a leading `!` or `^` negates; it never matches `/`
          j=$((i + 1)); neg=""; body=""
          if [[ "${g:j:1}" == '!' || "${g:j:1}" == '^' ]]; then neg='^'; j=$((j + 1)); fi
          if [[ "${g:j:1}" == ']' ]]; then body=']'; j=$((j + 1)); fi
          while ((j < ${#g})); do
            rest=${g:j+2}
            if [[ "${g:j:2}" == '[:' && "$rest" == *':]'* ]]; then
              pre=${rest%%:]*}; body+="[:${pre}:]"; j=$((j + ${#pre} + 4)); continue
            fi
            cc=${g:j:1}
            [[ "$cc" == ']' ]] && break
            [[ "$cc" == $'\\' ]] && cc=$'\\\\'
            body+=$cc; j=$((j + 1))
          done
          if ((j >= ${#g})); then re+='\['  # no closing bracket: a literal `[`
          else
            if [[ -n "$neg" ]]; then
              if [[ "$body" == *- && "$body" != - ]]; then body="${body%-}/-"; elif [[ "$body" == - ]]; then body='/-'; else body+='/'; fi
              re+="[${neg}${body}]"
            else
              body=$(ksf__class_nosl "$body")  # a positive class never matches `/` either: take it out, keeping ranges
              # (an empty class matches nothing)
              if [[ -z "$body" ]]; then re+='x^'; else re+="[${body}]"; fi
            fi
            i=$j
          fi ;;
        [a-zA-Z0-9_/-]) re+=$c ;;
        *) re+="\\$c" ;;
      esac
    done
    KSF_REC[$g]="^${re}\$"
  fi
  [[ $1 =~ ${KSF_REC[$g]} ]]
}

# ksf_fw_match <framework> <relative path>: the path matches one of the framework's FILES globs.
ksf_fw_match() {
  local g
  local -a globs
  read -ra globs <<<"${KS_FW_FILES[$1]:-}"  # split without pathname expansion: the globs are patterns, not cwd files
  for g in "${globs[@]}"; do ksf_glob_match "$2" "$g" && return 0; done
  return 1
}

# ksf__scan <dir>: adds the dir's signals to KSF_HAS (surface → 1), KSF_COUNT (framework → files) and KSF_MANIFEST.
ksf__scan() {
  local dir=$1 f r deps x fw
  local -a prune=()
  for x in "${SCAN_EXCLUDES[@]}" .git .claude; do prune+=(-name "$x" -o); done
  unset 'prune[${#prune[@]}-1]'
  while IFS= read -r -d '' f; do
    r=${f#"$dir"/}
    for fw in "${KS_FW_NAMES[@]}"; do  # existing tests: the framework's FILES globs, on the paths this walk yields
      ksf_fw_match "$fw" "$r" && KSF_COUNT[$fw]=$(( ${KSF_COUNT[$fw]:-0} + 1 ))
    done
    case "${r##*/}" in
      package.json)
        deps=$(jq -r '[((.dependencies // {}), (.devDependencies // {})) | keys[]] | .[]' "$f" 2>/dev/null) || continue
        KSF_MANIFEST=1
        for x in "${KSF_WEB_DEPS[@]}"; do grep -qxF -- "$x" <<<"$deps" && KSF_HAS[web-ui]=1; done
        for x in "${KSF_API_DEPS[@]}"; do grep -qxF -- "$x" <<<"$deps" && KSF_HAS[http-api]=1; done
        for x in react-native expo; do grep -qxF -- "$x" <<<"$deps" && KSF_HAS[mobile]=1; done
        grep -qxF -- @playwright/test <<<"$deps" && KSF_PWDEP=1
        jq -e 'has("bin")' "$f" >/dev/null 2>&1 && KSF_HAS[cli]=1 ;;
      pyproject.toml)
        KSF_MANIFEST=1
        grep -qE '(fastapi|flask|django|starlette)' "$f" && KSF_HAS[http-api]=1
        grep -qE '^\[project\.scripts\]' "$f" && KSF_HAS[cli]=1 ;;
      requirements*.txt) grep -qE '^(fastapi|flask|django|starlette)' "$f" && KSF_HAS[http-api]=1 ;;
      Cargo.toml) KSF_MANIFEST=1; grep -qE '^\[\[bin\]\]' "$f" && KSF_HAS[cli]=1 ;;
      go.mod) KSF_MANIFEST=1 ;;
      pubspec.yaml) KSF_HAS[mobile]=1 ;;
      app.json) jq -e 'has("expo")' "$f" >/dev/null 2>&1 && KSF_HAS[mobile]=1 ;;
      openapi.yaml | openapi.yml | openapi.json) KSF_HAS[http-api]=1 ;;
      index.html) [[ "$r" == index.html || "$r" == public/index.html || "$r" == src/index.html ]] && KSF_HAS[web-ui]=1 ;;
      main.go) [[ "$r" =~ (^|/)cmd/[^/]+/main\.go$ ]] && KSF_HAS[cli]=1 ;;
    esac
    if [[ "$r" =~ (^|/)bin/[^/]+$ && -x "$f" ]] && [[ "$(head -c2 "$f" 2>/dev/null)" == '#!' ]]; then KSF_HAS[cli]=1; fi
  done < <(find "$dir" -mindepth 1 -maxdepth 4 \( -type d \( "${prune[@]}" \) -prune \) -o \
             \( -type f ! -name '.env*' -print0 \))
  # native mobile (design §6.1): a targeted root check, as the walk stops at depth 4 and the manifest is at depth 5
  if [[ -f "$dir/android/app/src/main/AndroidManifest.xml" && -d "$dir/ios" ]] &&
    [[ -n "$(find "$dir/ios" -mindepth 1 -maxdepth 1 -type d -name '*.xcodeproj' -print -quit 2>/dev/null)" ]]; then
    KSF_HAS[mobile]=1
  fi
  if [[ -n "${KSF_PWDEP:-}" && -z "${KSF_COUNT[playwright]:-}" ]]; then KSF_COUNT[playwright]=1; fi
  return 0
}

# ksf_suggest <root>: prints <framework> <confidence> <surfaces>.
ksf_suggest() {
  local root=$1 d s fw="" conf="" best=0 nfw=0 surf="" all=1
  declare -gA KSF_HAS=() KSF_COUNT=(); KSF_MANIFEST=""; KSF_PWDEP=""
  ks__fw_load || return 2
  if kc_multi; then
    while IFS= read -r d; do [[ -n "$d" ]] && ksf__scan "$d"; done < <(kc_repos "$root")
  else
    ksf__scan "$root"
  fi
  for s in "${KSF_SURF_ORDER[@]}"; do [[ -n "${KSF_HAS[$s]:-}" ]] && surf+="${surf:+,}$s"; done
  [[ -z "$surf" && -n "$KSF_MANIFEST" ]] && surf=library
  for d in "${KS_FW_NAMES[@]}"; do
    [[ -n "${KSF_COUNT[$d]:-}" ]] || continue
    nfw=$((nfw + 1))
    if (( KSF_COUNT[$d] > best )); then best=${KSF_COUNT[$d]}; fw=$d; fi
  done
  if (( nfw == 1 )); then conf=high
  elif (( nfw > 1 )); then conf=medium
  else
    for s in "${KSF_SURF_ORDER[@]}"; do
      [[ -n "${KSF_HAS[$s]:-}" ]] || continue
      if [[ -z "$fw" ]]; then
        case "$s" in mobile) fw=maestro ;; web-ui) fw=playwright ;; http-api) fw=hurl ;; cli) fw=bats ;; esac
      fi
      [[ " ${KS_FW_SURFACES[$fw]:-} " == *" $s "* ]] || all=0
    done
    if [[ -n "$fw" ]]; then if (( all )); then conf=medium; else conf=low; fi
    elif [[ "$surf" == library ]]; then fw=none; conf=low
    else fw=custom; conf=low
    fi
  fi
  printf '%s %s %s\n' "$fw" "$conf" "${surf:--}"
}
