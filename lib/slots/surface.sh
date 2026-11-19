# shellcheck shell=bash
# shellcheck disable=SC2034  # KSF_* are read by the scripts that source this
# The surface detector, design §6.1-§6.2 (capability-slots T6).
# Needs lib/adapter.sh, lib/common.sh, lib/slots.sh, lib/slots/e2e.sh and lib/verify/scan.sh sourced first.

KSF_SURF_ORDER=(mobile web-ui http-api cli)
KSF_WEB_DEPS=(react-dom vue svelte @sveltejs/kit next nuxt astro solid-js @angular/core @remix-run/react)
KSF_API_DEPS=(express fastify koa hono @nestjs/core)

# ksf__scan <dir>: adds the dir's signals to KSF_HAS (surface → 1), KSF_COUNT (framework → files) and KSF_MANIFEST.
ksf__scan() {
  local dir=$1 f r deps x n g fw
  local -a prune=()
  for x in "${SCAN_EXCLUDES[@]}" .git .claude; do prune+=(-name "$x" -o); done
  unset 'prune[${#prune[@]}-1]'
  while IFS= read -r -d '' f; do
    r=${f#"$dir"/}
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
  # existing tests: each framework's FILES globs, relative to the dir
  local had_g had_n
  had_g=$(shopt -p globstar); had_n=$(shopt -p nullglob)
  shopt -s globstar nullglob
  for fw in "${KS_FW_NAMES[@]}"; do
    n=0
    for g in ${KS_FW_FILES[$fw]:-}; do
      for x in "$dir"/$g; do [[ -f "$x" ]] && n=$((n + 1)); done
    done
    (( n )) && KSF_COUNT[$fw]=$(( ${KSF_COUNT[$fw]:-0} + n ))
  done
  eval "$had_g"; eval "$had_n"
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
