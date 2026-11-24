# shellcheck shell=bash
# shellcheck disable=SC2016  # backticks are markdown
# The onboarding brief, design §6.3 (capability-slots T7).
# Needs surface.sh and its dependencies sourced first.

ksb__scan() {  # ksb__scan <dir> <prefix>: one "- Detected: ..." line per signal, into KSB_DET; manifests into KSB_MAN
  local dir=$1 pre=$2 f r p deps x fw
  local -a prune=()
  for x in "${SCAN_EXCLUDES[@]}" .git .claude; do prune+=(-name "$x" -o); done
  unset 'prune[${#prune[@]}-1]'
  while IFS= read -r -d '' f; do
    r=${f#"$dir"/}; p="$pre$r"
    for fw in "${KS_FW_NAMES[@]}"; do  # existing tests: the framework's FILES globs, on the paths this walk yields
      ksf_fw_match "$fw" "$r" && KSB_TESTS[$fw]+="$p"$'\n'
    done
    case "${r##*/}" in
      package.json)
        deps=$(jq -r '[((.dependencies // {}), (.devDependencies // {})) | keys[]] | .[]' "$f" 2>/dev/null) || continue
        KSB_MAN+=("$p")
        for x in "${KSF_WEB_DEPS[@]}"; do grep -qxF -- "$x" <<<"$deps" && KSB_DET+=("web UI ($x in $p)"); done
        for x in "${KSF_API_DEPS[@]}"; do grep -qxF -- "$x" <<<"$deps" && KSB_DET+=("HTTP API ($x in $p)"); done
        for x in react-native expo; do grep -qxF -- "$x" <<<"$deps" && KSB_DET+=("mobile ($x in $p)"); done
        jq -e 'has("bin")' "$f" >/dev/null 2>&1 && KSB_DET+=("CLI (a \"bin\" key in $p)") ;;
      pyproject.toml)
        KSB_MAN+=("$p")
        x=$(grep -oE '(fastapi|flask|django|starlette)' "$f" | head -n1)
        [[ -n "$x" ]] && KSB_DET+=("HTTP API ($x in $p)")
        grep -qE '^\[project\.scripts\]' "$f" && KSB_DET+=("CLI ([project.scripts] in $p)") ;;
      requirements*.txt)
        x=$(grep -oE '^(fastapi|flask|django|starlette)' "$f" | head -n1)
        [[ -n "$x" ]] && KSB_DET+=("HTTP API ($x in $p)") ;;
      Cargo.toml) KSB_MAN+=("$p"); grep -qE '^\[\[bin\]\]' "$f" && KSB_DET+=("CLI ([[bin]] in $p)") ;;
      go.mod) KSB_MAN+=("$p") ;;
      pubspec.yaml) KSB_DET+=("mobile (a Flutter app in $p)") ;;
      app.json) jq -e 'has("expo")' "$f" >/dev/null 2>&1 && KSB_DET+=("mobile (an \"expo\" key in $p)") ;;
      openapi.yaml | openapi.yml | openapi.json) KSB_DET+=("HTTP API (an OpenAPI file in $p)") ;;
      index.html) [[ "$r" == index.html || "$r" == public/index.html || "$r" == src/index.html ]] && KSB_DET+=("web UI (an index.html in $p)") ;;
      main.go) [[ "$r" =~ (^|/)cmd/[^/]+/main\.go$ ]] && KSB_DET+=("CLI (a Go main package in $p)") ;;
    esac
    if [[ "$r" =~ (^|/)bin/[^/]+$ && -x "$f" ]] && [[ "$(head -c2 "$f" 2>/dev/null)" == '#!' ]]; then
      KSB_DET+=("CLI (an executable script in $p)")
    fi
  done < <(find "$dir" -mindepth 1 -maxdepth 4 \( -type d \( "${prune[@]}" \) -prune \) -o \
             \( -type f ! -name '.env*' -print0 \))
}

ksb__opt() {  # ksb__opt <letter> <name>
  local t
  case "$2" in
    custom) printf '  %s. custom — your own command in `E2E_CMD`; evidence by `E2E_EVIDENCE_REGEX`.\n' "$1" ;;
    none) printf '  %s. none — no user journeys; `E2E_NONE_REASON` says why. Nothing e2e runs, and diff stops asking.\n' "$1" ;;
    *) t=${KS_FW_TESTS[$2]:-}; t=${t%%[:;,]*}
       printf '  %s. %s — %s; needs %s. %s.\n' "$1" "$2" "${KS_FW_SURFACES[$2]// /, }" "${KS_FW_TOOL[$2]:-nothing}" "$t" ;;
  esac
}

# ksb_brief <root>: prints the brief.
ksb_brief() {
  local root=$1 line fw conf surf d alt="" n x kd cfg why globs="" ex="" letters=ABCDEFG i=0 paths
  ks__fw_load || return 2
  line=$(ksf_suggest "$root") || return 2
  read -r fw conf surf <<<"$line"
  declare -ga KSB_DET=() KSB_MAN=(); declare -gA KSB_TESTS=()
  if kc_multi; then
    while IFS= read -r d; do [[ -n "$d" ]] && ksb__scan "$d" "${d#"$root"/}/"; done < <(kc_repos "$root")
  else
    ksb__scan "$root" ""
  fi
  if (( ${#KSB_MAN[@]} )); then  # C-17: manifests print in byte order, whatever the scan order or locale
    s=$(printf '%s\n' "${KSB_MAN[@]}" | LC_ALL=C sort -u) || return 2
    mapfile -t KSB_MAN <<<"$s"
  fi
  if [[ -n "${KS_FW_LABEL[$fw]:-}" ]]; then
    if [[ "$fw" == hurl && -n "${KS_FW_LABEL[playwright]:-}" ]]; then alt=playwright
    else
      for x in "${KS_FW_NAMES[@]}"; do
        [[ "$x" != "$fw" ]] || continue
        for n in ${KS_FW_SURFACES[$fw]:-}; do [[ " ${KS_FW_SURFACES[$x]:-} " == *" $n "* ]] && { alt=$x; break 2; }; done
      done
    fi
  fi
  ka_val kd E2E_FRAMEWORK
  ks__repo_cfg; cfg=$KS_CFG
  for x in "${KS_FW_NAMES[@]}"; do globs+="${globs:+ }${KS_FW_FILES[$x]:-}"; done
  # R28: a big repo must not break the word cap. Per framework: the count, and the paths when there are at most three,
  # else one example (design 6.3).
  for x in "${KS_FW_NAMES[@]}"; do
    [[ -n "${KSB_TESTS[$x]:-}" ]] || continue
    mapfile -t paths < <(sort -u <<<"${KSB_TESTS[$x]%$'\n'}")
    n=${#paths[@]}
    ex+="${ex:+; }$n file$([[ $n == 1 ]] || echo s) for $x (e.g. ${paths[0]}"
    if (( n <= 3 )); then for ((i = 1; i < n; i++)); do ex+=", ${paths[i]}"; done; fi  # a few: all of them; many: one
    ex+=")"
  done
  i=0
  if [[ -n "$ex" ]]; then why="the repo already has $fw tests"
  elif [[ "$fw" == none ]]; then why="only a library was found (library, no user journeys)"
  elif [[ "$fw" == custom ]]; then why="nothing the core knows was detected"
  else why="it covers ${surf//,/ and }"; fi
  printf '### D-<n>: Which e2e framework should this repo use?   [blocks: e2e tests for journey-changing specs]  [reversible: yes]\n'
  printf '**Why it matters now:** no e2e framework is chosen, so every `agent-verify diff` and `full` lists "e2e: no framework chosen", and the planner plans no e2e tests. A wrong guess means tests in a tool nobody runs.\n'
  printf '**Context:**\n'
  if (( ${#KSB_DET[@]} )); then
    for x in "${KSB_DET[@]:0:4}"; do printf -- '- Detected: %s.\n' "$x"; done
    if (( ${#KSB_DET[@]} > 4 )); then printf -- '- Detected: and %d more signals.\n' "$(( ${#KSB_DET[@]} - 4 ))"; fi
  elif (( ${#KSB_MAN[@]} > 3 )); then  # many manifests: the count, three paths, and how many more (R28's word cap)
    printf -- '- Detected: a library (%d manifests, e.g. %s and %d more, no other signal).\n' "${#KSB_MAN[@]}" \
      "${KSB_MAN[0]}, ${KSB_MAN[1]}, ${KSB_MAN[2]}" "$(( ${#KSB_MAN[@]} - 3 ))"
  elif (( ${#KSB_MAN[@]} )); then printf -- '- Detected: a library (%s, no other signal).\n' "${KSB_MAN[*]}"
  else printf -- '- Detected: no surface.\n'; fi
  if [[ -n "$ex" ]]; then printf -- '- Existing e2e tests: %s.\n' "$ex"
  else printf -- '- Existing e2e tests: none found (looked for %s).\n' "$globs"; fi
  if [[ -z "$kd" ]]; then printf -- "- The kit's default: none.\n"
  elif [[ "$kd" != "$fw" ]]; then printf -- "- The kit's default: %s, which differs from what was detected.\n" "$kd"
  else printf -- "- The kit's default: %s, which agrees.\n" "$kd"; fi
  printf -- '- It goes in %s as `E2E_FRAMEWORK=`; `custom` needs `E2E_CMD`, `none` needs `E2E_NONE_REASON`.%s\n' "$cfg" \
    "$(kc_multi && printf ' One choice for every repo here.')"
  printf '**Options:**\n'
  for x in "$fw" $alt custom none; do
    [[ $i -gt 0 && "$x" == "$fw" ]] && continue
    ksb__opt "${letters:$i:1}" "$x"; i=$((i + 1))
  done
  printf '  (%s. defer — the slot stays unfilled: every diff and full says so, and the planner flags journey-changing specs.)\n' "${letters:$i:1}"
  printf '**Recommendation:** A because %s. Confidence: %s.\n' "$why" "$conf"
  printf "  What would change it: a surface it didn't see, e.g. a mobile app in another directory. If it turns out wrong: change one line in %s; e2e tests already written need porting.\n" "$cfg"
  printf '**Timeline impact:** none for onboarding; the framework options add an e2e test task to each journey-changing spec.\n'
}
