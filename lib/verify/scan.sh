# shellcheck shell=bash
# shellcheck disable=SC2154,SC2034  # ROOT, LOGDIR, SKIP are set by the driver; the AV_* state is read by stacks.sh
# The scanners of agent-verify full (core-verify R26-R28; design.md "Scanners"). Sourced; defines functions only. Needs
# run.sh (step, skipped, warn, note, fail_now), tools.sh (need, reinstall_hint), stacks.sh (av_call and friends),
# resolve.sh and the adapter (ka_val, VERIFY_STACKS, SCAN_RULE_PACKS, KIT_NAME not needed).
#   av_scan   the code scanner (semgrep on what this branch adds, or each applied module's `scan new` when semgrep
#             doesn't work), then gitleaks over the branch's commits
# Rule packs, in order: each applied module's `rules`, SCAN_RULE_PACKS, the repo's .semgrep/. A pack that doesn't exist
# fails at "rule packs exist", so a rule set can never silently not run.

SCAN_EXCLUDES=(node_modules .agent dist build .next .turbo .svelte-kit .nuxt .vercel coverage .venv .claude playwright-report test-results)
GITLEAKS_MIN_MAJOR=8
GITLEAKS_MIN_MINOR=19

av_cfg_root() { echo "${AV_WS_ROOT:-${AV_CFG_ROOT:-$ROOT}}"; }
export AV_CFG_ROOT AV_WS_ROOT   # stack modules (py) read them to match a workspace-relative VENDORED_PATHS value
av_vendored_list() {  # each value as given, plus its repo-relative form (D-13): semgrep's --exclude, gitleaks' allowlist
  local v; local -a vs
  v=$(cfg_get "$ROOT" VENDORED_PATHS); read -ra vs <<<"$v"
  kit_vendored_forms "$ROOT" "$(av_cfg_root)" ${vs[@]+"${vs[@]}"}
}

av_repo_vendored() {  # 0 when VENDORED_PATHS names this whole repo, or a directory above it (D-10, D-13)
  local v; local -a vs
  v=$(cfg_get "$ROOT" VENDORED_PATHS); read -ra vs <<<"$v"
  kit_vendored_whole "$ROOT" "$(av_cfg_root)" ${vs[@]+"${vs[@]}"}
}

av_warn_vendored() {  # the whole repo is vendored: say so once per repo (the summary de-duplicates the line)
  warn "semgrep and gitleaks skip $(kc_repo_name "$ROOT" "$(av_cfg_root)"): VENDORED_PATHS covers it whole"
}

av_applied_modules() {  # sets AV_MODS: each VERIFY_STACKS module whose detect exits 0, in order
  local stacks e mod name
  AV_MODS=()
  ka_val stacks VERIFY_STACKS
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    mod=$(av_module_path "$e") || fail_now "at \"stack module $e\""
    name=${mod##*/}; name=${name%.sh}
    if [[ ! -f "$mod" || ! -x "$mod" ]]; then
      printf 'stack module %s: %s is missing or not executable\n' "$name" "$mod"
      fail_now "at \"stack module $name\""
    fi
    AV_STATE_DIR="$ROOT/.agent/verify/$name"
    mkdir -p "$AV_STATE_DIR" "$LOGDIR" || fail_now "at \"stack module $name\""
    AV_MAIN_DIR=$(main_root "$ROOT") || AV_MAIN_DIR=$ROOT
    AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
    av_call "$mod" "$name" detect
    [[ "$AV_RC" == 1 ]] && continue
    av_exit_ok "$AV_RC" 0 || av_stack_fail "$name detect" "$AV_ERR" "$name detect exited $AV_RC"
    AV_MODS+=("$mod")
  done <<<"$stacks"
}

av_collect_packs() {  # sets AV_PACKS from the applied modules, SCAN_RULE_PACKS and .semgrep/
  local mod name p
  AV_PACKS=()
  for mod in "${AV_MODS[@]}"; do
    name=${mod##*/}; name=${name%.sh}
    av_call "$mod" "$name" rules
    av_exit_ok "$AV_RC" 0 3 || av_stack_fail "$name rules" "$AV_ERR" "$name rules exited $AV_RC"
    [[ "$AV_RC" == 0 ]] || continue
    while IFS= read -r p; do [[ -z "$p" ]] || AV_PACKS+=("$p"); done < "$AV_OUT"
  done
  ka_val p SCAN_RULE_PACKS
  while IFS= read -r p; do [[ -z "$p" ]] || AV_PACKS+=("$p"); done <<<"$p"
  [[ -d "$ROOT/.semgrep" ]] && AV_PACKS+=("$ROOT/.semgrep")
  return 0
}

av_packs_exist() {  # step: every pack path exists
  local p bad=0
  for p in "${AV_PACKS[@]}"; do
    if [[ -e "$p" ]]; then continue; fi
    printf 'rule pack not found: %s\n' "$p"; bad=1
  done
  (( bad )) && printf 'fix: SCAN_RULE_PACKS (and the modules'"'"' rules) must name paths that exist\n'
  (( ! bad ))
}

av_semgrep_probe() {  # prints semgrep's own words; returns 0 when `semgrep --version` works
  local o
  if ! command -v semgrep >/dev/null 2>&1; then echo "not installed"; return 1; fi
  if o=$(semgrep --version 2>&1 </dev/null); then head -n1 <<<"$o"; return 0; fi
  o=${o//$'\n'/ }
  echo "${o:0:300}"; return 1
}

av_semgrep_works() {  # prints semgrep's version line, or why it doesn't work; 0 works (R10: the kit's probe is asked first)
  local t out rc first
  if ka_has kit_probe_tool; then
    # Run as `kit-info tools` runs it: a child bash under KI_TOOL_TIMEOUT (a whole number above 0, else 60).
    if ! declare -F _ki_run >/dev/null; then
      # shellcheck source=/dev/null  # lib/install/tools.sh, which sources this file back: not followed
      . "${BASH_SOURCE[0]%/*}/../install/tools.sh" || { echo "kit_probe_tool couldn't be run"; return 1; }
    fi
    t=$(_ki_timeout)
    out=$(_ki_run "$t" ka_call kit_probe_tool semgrep); rc=$?
    first=$(grep -m1 -v '^[[:space:]]*$' <<<"$out" || true)
    case $rc in
      0) printf '%s\n' "$first"; return 0 ;;
      1) printf '%s\n' "${first:-kit_probe_tool exited 1}"; return 1 ;;
      3) ;;
      4) printf 'not applicable here%s\n' "${first:+: $first}"; return 1 ;;
      124) printf 'kit_probe_tool timed out after %ss\n' "$t"; return 1 ;;
      129|13[0-9]|14[0-9]|15[0-9]) printf 'kit_probe_tool crashed (killed by a signal, exit %s)%s\n' "$rc" "${first:+: $first}"; return 1 ;;
      *) printf 'kit_probe_tool exited %s%s\n' "$rc" "${first:+: $first}"; return 1 ;;
    esac
  fi
  av_semgrep_probe
}

# SCAN_EXCLUDES_UNTRACKED (R11-R14, D-2 A): adapter-only (never a repo config or the environment). Each valid item that
# git doesn't track in this repo leaves semgrep's scan and audit's working-tree gitleaks scan, anchored at the repo
# root; full's commit scan never uses them. Every failure path scans MORE: an invalid shape, a tracked item and a git
# failure each warn, and the item is not excluded.
av_ux_why() {  # av_ux_why <item>: sets AV_UX_WHY to why the item is invalid, or to empty when its shape is fine
  local i=$1 n seg
  local -a segs
  AV_UX_WHY=""
  if [[ -z "$i" ]]; then AV_UX_WHY="it is empty"; return 0; fi
  if [[ "$i" == /* ]]; then AV_UX_WHY="it is absolute; name a path relative to the repo root"; return 0; fi
  if [[ "$i" == -* ]]; then AV_UX_WHY="it starts with -, which a scanner could read as an option"; return 0; fi
  if [[ "$i" == *[[:cntrl:]]* ]]; then AV_UX_WHY="it holds a tab, newline or other control character"; return 0; fi
  if [[ "$i" == *[\*\?\[\]\\\'\"]* ]]; then AV_UX_WHY="it holds a pattern or quote character (* ? [ ] \\ ' \"); name a plain path"; return 0; fi
  if [[ "$i" == [[:space:]]* || "$i" == *[[:space:]] ]]; then AV_UX_WHY="it starts or ends with a space"; return 0; fi
  n=$i; while [[ "$n" == */ ]]; do n=${n%/}; done
  IFS=/ read -ra segs <<<"$n"
  for seg in "${segs[@]}"; do
    case $seg in
      ..) AV_UX_WHY="it holds a .. segment"; return 0 ;;
      .) AV_UX_WHY="it holds a . segment"; return 0 ;;
      "") AV_UX_WHY="it holds an empty path segment"; return 0 ;;
    esac
  done
  return 0
}

av_ux_show() {  # av_ux_show <item>: sets AV_UX_SHOWN, the item as written (as printf %q writes it when it holds a control character)
  if [[ "$1" == *[[:cntrl:]]* ]]; then printf -v AV_UX_SHOWN '%q' "$1"; else AV_UX_SHOWN=$1; fi
}

av_untracked_excludes() {  # sets AV_UX: this repo's valid untracked items, without a trailing /; once a run per repo
  local items it n listed rc repo
  local -A seen=()
  [[ "${AV_UX_ROOT:-}" != "$ROOT" ]] || return 0
  AV_UX_ROOT=$ROOT; AV_UX=()
  ka_val items SCAN_EXCLUDES_UNTRACKED
  [[ -n "$items" ]] || return 0
  repo=$(kc_repo_name "$ROOT" "$(av_cfg_root)")
  while IFS= read -r it; do
    [[ -n "$it" ]] || continue
    av_ux_show "$it"
    av_ux_why "$it"
    if [[ -n "$AV_UX_WHY" ]]; then
      warn "SCAN_EXCLUDES_UNTRACKED: '$AV_UX_SHOWN' is invalid ($AV_UX_WHY), so it is not excluded and is scanned ($repo)"
      continue
    fi
    n=$it; while [[ "$n" == */ ]]; do n=${n%/}; done
    [[ -z "${seen[$n]+x}" ]] || continue
    seen[$n]=1
    rc=0
    listed=$(git -C "$ROOT" --literal-pathspecs ls-files -z -- "$n" 2>/dev/null) || rc=$?
    if (( rc )); then
      warn "SCAN_EXCLUDES_UNTRACKED: git couldn't tell whether '$AV_UX_SHOWN' is tracked in $repo, so it is not excluded and is scanned"
    elif [[ -n "$listed" ]]; then
      warn "SCAN_EXCLUDES_UNTRACKED: '$AV_UX_SHOWN' is tracked by git in $repo, so it is not excluded and is scanned (the key excludes untracked paths only)"
    else
      AV_UX+=("$n")
    fi
  done <<<"$items"
  return 0
}

av_ux_covers() {  # av_ux_covers <rel>: 0 when the path is at or under a valid untracked item (av_untracked_excludes ran first)
  local it
  for it in ${AV_UX[@]+"${AV_UX[@]}"}; do
    [[ "$1" == "$it" || "$1" == "$it"/* ]] && return 0
  done
  return 1
}

av_semgrep_args() {  # sets AV_SG_ARGS: the packs and the excludes, shared by `full` and `audit`
  local p v
  AV_SG_ARGS=(--quiet --metrics=off --disable-version-check)
  for p in "${AV_PACKS[@]}"; do AV_SG_ARGS+=(--config "$p"); done
  for v in "${SCAN_EXCLUDES[@]}"; do AV_SG_ARGS+=(--exclude "$v"); done
  while IFS= read -r v; do [[ -z "$v" ]] || AV_SG_ARGS+=(--exclude "$v"); done < <(av_vendored_list)
  av_untracked_excludes
  # anchored at the repo root: a bare name would also hide a tracked pkg/<name>/ at any depth
  for v in ${AV_UX[@]+"${AV_UX[@]}"}; do AV_SG_ARGS+=(--exclude "/$v"); done
}

av_semgrep_new() {  # step: findings new since the merge-base, plus every finding in new untracked files
  local mb rc=0 f
  local -a untracked=()
  if av_repo_vendored; then echo "the whole repo is in VENDORED_PATHS: nothing to scan"; av_warn_vendored; return 0; fi
  av_semgrep_args
  local -a args=(scan --error "${AV_SG_ARGS[@]}")
  if ! mb=$(kit_merge_base "$ROOT"); then
    semgrep "${args[@]}" .
    return
  fi
  semgrep "${args[@]}" --baseline-commit "$mb" . || rc=1
  while IFS= read -r -d '' f; do
    [[ -f "$f" ]] || continue
    [[ "$f" =~ $KIT_CACHE_EXCLUDE || "$f" =~ ^(\.agent|dist|build)/ ]] && continue
    kit_vendored "$ROOT" "$f" && continue
    av_ux_covers "$f" && continue   # semgrep always scans a file named after --, so the excluded ones are dropped here
    untracked+=("$f")
  done < <(git -C "$ROOT" ls-files -o --exclude-standard -z)
  if (( ${#untracked[@]} )); then
    echo "new untracked files (all findings are new): ${#untracked[@]}"
    semgrep "${args[@]}" -- "${untracked[@]}" || rc=1
  fi
  return $rc
}

av_scan_fallback() {  # semgrep doesn't work: each applied module's `scan new`, output to $LOGDIR/scan-fallback.txt
  local mod name out="$LOGDIR/scan-fallback.txt"
  AV_FB_RAN=0; AV_FB_FOUND=0; AV_FB_WHY=""
  : > "$out"
  for mod in "${AV_MODS[@]}"; do
    name=${mod##*/}; name=${name%.sh}
    av_call "$mod" "$name" scan new
    av_exit_ok "$AV_RC" 0 1 3 || av_stack_fail "$name scan new" "$AV_ERR" "$name scan new exited $AV_RC"
    if [[ "$AV_RC" == 3 ]]; then   # no fallback from this module: keep its reason (R27)
      [[ ! -s "$AV_ERR" ]] || AV_FB_WHY+="$name: $(head -n1 "$AV_ERR")"$'\n'
      continue
    fi
    AV_FB_RAN=1
    [[ "$AV_RC" == 1 ]] && AV_FB_FOUND=1
    cat "$AV_OUT" >> "$out"
  done
}
av_fallback_report() { cat "$LOGDIR/scan-fallback.txt"; (( ! AV_FB_FOUND )); }
av_scanner_missing() {  # step: semgrep doesn't work and nothing else can scan
  printf 'semgrep: %s\n' "$1"
  printf 'no stack module offers a fallback scan, so no code scanner ran\n'
  [[ -z "${AV_FB_WHY:-}" ]] || printf '%s' "$AV_FB_WHY"
  printf 'fix: %s\n' "$(reinstall_hint semgrep)"
  return 1
}

av_scan_code() {
  local probe
  if skipped semgrep; then note "code scan skipped (semgrep is in SKIP): no fallback scanner runs either"; return 0; fi
  av_applied_modules
  if probe=$(av_semgrep_works); then
    av_collect_packs
    scan_step extra "rule packs exist" av_packs_exist && scan_step extra "semgrep, new findings" av_semgrep_new
    return 0
  fi
  av_scan_fallback
  if (( ! AV_FB_RAN )); then scan_step extra "code scanner works (semgrep, or a module's fallback)" av_scanner_missing "$probe"; return 0; fi
  warn "semgrep isn't working ($probe): only the modules' fallback rules ran; semgrep's own rules did NOT run"
  scan_step extra "fallback code scan, new findings" av_fallback_report
  return 0
}

av_gitleaks_ok() {  # step: gitleaks is installed and at least 8.19 (the `git` and `dir` commands)
  local v maj min re='([0-9]+)\.([0-9]+)(\.[0-9]+)?'
  need gitleaks "not installed" || return 1
  v=$(gitleaks version 2>&1 </dev/null | head -n1)
  if [[ "$v" =~ $re ]]; then maj=${BASH_REMATCH[1]}; min=${BASH_REMATCH[2]}
  else printf 'gitleaks: could not read its version from "%s"; %s.%s or later is needed\nfix: %s\n' \
    "$v" "$GITLEAKS_MIN_MAJOR" "$GITLEAKS_MIN_MINOR" "$(reinstall_hint gitleaks)"; return 1; fi
  if (( maj > GITLEAKS_MIN_MAJOR || (maj == GITLEAKS_MIN_MAJOR && min >= GITLEAKS_MIN_MINOR) )); then printf '%s\n' "$v"; return 0; fi
  printf 'gitleaks: %s.%s is too old; %s.%s or later is needed (it adds the git and dir commands)\nfix: %s\n' \
    "$maj" "$min" "$GITLEAKS_MIN_MAJOR" "$GITLEAKS_MIN_MINOR" "$(reinstall_hint gitleaks)"
  return 1
}

av_ere_escape() {  # av_ere_escape <text>: sets AV_ESCAPED, each regex metacharacter backslash-escaped (Go's regexp reads it too)
  local t=$1 i c o=""
  for ((i = 0; i < ${#t}; i++)); do
    c=${t:i:1}
    [[ "$c" =~ [][\\.*^\$|{}()+?] ]] && o+=\\
    o+=$c
  done
  AV_ESCAPED=$o
}

av_gitleaks_config() {  # av_gitleaks_config <out file> [dir|git]: the default rules, with the core's excludes allowlisted
  local v mode=${2:-git}
  local -a ux=()
  # Only `dir` (audit's working-tree scan) also allowlists the untracked items; the commit scan never does (D-2 A).
  # Computed here, outside the block below, so a warning can't end up in the config file.
  if [[ "$mode" == dir ]]; then
    av_untracked_excludes
    for v in ${AV_UX[@]+"${AV_UX[@]}"}; do av_ere_escape "$v"; ux+=("$AV_ESCAPED"); done
  fi
  {
    echo '[extend]'; echo 'useDefault = true'; echo
    echo '[allowlist]'; echo 'description = "agent-verify excludes"'
    printf 'paths = [\n'
    for v in "${SCAN_EXCLUDES[@]}"; do printf "  '''(^|/)%s/''',\n" "${v//./\\.}"; done
    printf "  '''(^|/)\\\\.env\\\\.(example|sample|template)\$''',\n"
    while IFS= read -r v; do [[ -z "$v" ]] || printf "  '''(^|/)%s/''',\n" "${v//./\\.}"; done < <(av_vendored_list)
    for v in ${ux[@]+"${ux[@]}"}; do printf "  '''^%s(/|\$)''',\n" "$v"; done
    if av_repo_vendored; then printf "  '''.*''',\n"; fi
    printf ']\n'
  } > "$1"
  if av_repo_vendored; then av_warn_vendored; fi   # the whole repo is vendored: say so (de-duplicated), outside the file
}

av_secrets_branch() {  # step: gitleaks over this branch's commits (uncommitted files are the pre-commit hook's)
  local base cfg="$LOGDIR/gitleaks.toml"
  git -C "$ROOT" rev-parse --verify -q HEAD >/dev/null || { echo "no commits yet"; return 0; }
  base=$(base_ref "$ROOT")
  if [[ -n "$base" ]]; then
    [[ "$(git -C "$ROOT" rev-list --count "$base..HEAD")" -gt 0 ]] || { echo "no branch commits"; return 0; }
  fi
  av_gitleaks_config "$cfg" git
  if [[ -n "$base" ]]; then gitleaks git --no-banner --redact --config "$cfg" --log-opts="$base..HEAD" "$ROOT"
  else gitleaks git --no-banner --redact --config "$cfg" "$ROOT"; fi
}

# ---- Risky values (R29, R30) ----------------------------------------------------------------------------------------
# Never prints a matched value: a finding is "path:line: <kind> (value redacted)". The kinds, first match wins:
# (a) a real dotenv file git would commit, (b) a secret-looking name behind a CLIENT_EXPOSED_PREFIXES prefix,
# (c) each VALUE_RULES entry's label, after VALUE_ALLOW strings and FAKE_IDS words are removed, (d) IDENTIFIER_PATTERNS.
AV_KIND_ENV='real .env file that git would commit (add it to .gitignore)'
AV_KIND_EXPOSED='secret-looking name in a client-exposed env var (bundled into the browser)'
AV_SECRET_WORDS='(SECRET|PRIVATE|SERVICE_ROLE|PASSWORD)'
AV_ENV_BASE='^\.env($|\.)'
AV_ENV_TEMPLATE='\.(example|sample|template)$'

av_exposed_re() {  # sets AV_EXPOSED_RE: the (b) pattern from CLIENT_EXPOSED_PREFIXES, or empty; a bad entry warns
  local pfx e good=""
  AV_EXPOSED_RE=""
  ka_val pfx CLIENT_EXPOSED_PREFIXES
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    if [[ "$e" =~ ^[A-Z][A-Z0-9_]*$ ]]; then good+="${good:+|}$e"
    else warn "CLIENT_EXPOSED_PREFIXES: '$e' isn't a prefix (^[A-Z][A-Z0-9_]*\$); that entry is ignored"; fi
  done <<<"$pfx"
  [[ -z "$good" ]] || AV_EXPOSED_RE="($good)_[A-Z0-9_]*$AV_SECRET_WORDS"
  return 0
}

av_values_init() {  # builds the patterns once per run; call it in the step's own shell so its warnings are kept
  local rules e label re allow w
  if [[ -n "${AV_VALUES_READY:-}" ]]; then
    # Another repo of a workspace: only the vendored list is the repo's own (R17); the rules and their warnings stay once per run.
    if [[ "${AV_VALUES_ROOT:-}" != "$ROOT" ]]; then
      AV_VALUES_ROOT=$ROOT; AV_VENDORED=()
      while IFS= read -r e; do [[ -z "$e" ]] || AV_VENDORED+=("$e"); done < <(av_vendored_list)
    fi
    return 0
  fi
  AV_VALUES_READY=1; AV_VALUES_ROOT=$ROOT
  av_exposed_re
  AV_VR_LABELS=(); AV_VR_RES=(); AV_STRIP=(); AV_VENDORED=()
  ka_val rules VALUE_RULES
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    if [[ "$e" != *"|"* ]]; then warn "VALUE_RULES: '$e' isn't <label>|<ERE>; that entry is ignored"; continue; fi
    label=${e%%|*}; re=${e#*|}
    [[ -n "$label" && -n "$re" ]] || { warn "VALUE_RULES: an entry has an empty label or pattern; ignored"; continue; }
    [[ "" =~ $re ]]
    if (( $? == 2 )); then warn "VALUE_RULES: the pattern for '$label' isn't a valid ERE; that entry is ignored"; continue; fi
    AV_VR_LABELS+=("$label"); AV_VR_RES+=("$re")
  done <<<"$rules"
  ka_val allow VALUE_ALLOW
  while IFS= read -r e; do [[ -z "$e" ]] || AV_STRIP+=("$e"); done <<<"$allow"
  for w in ${FAKE_IDS:-}; do AV_STRIP+=("$w"); done
  AV_IDENT_RE=${IDENTIFIER_PATTERNS:-}
  if [[ -n "$AV_IDENT_RE" ]]; then
    [[ "" =~ $AV_IDENT_RE ]]
    if (( $? == 2 )); then warn "IDENTIFIER_PATTERNS isn't a valid ERE; that check is off"; AV_IDENT_RE=""; fi
  fi
  while IFS= read -r e; do [[ -z "$e" ]] || AV_VENDORED+=("$e"); done < <(av_vendored_list)
  AV_VEXCL=()
  ka_val allow VALUE_EXCLUDE   # adapter-only: a repo config or environment VALUE_EXCLUDE is never read (F-8)
  while IFS= read -r e; do [[ -z "$e" ]] || AV_VEXCL+=("$e"); done <<<"$allow"
  return 0
}

av_value_excluded() {  # av_value_excluded <rel>: 0 when a VALUE_EXCLUDE glob (a bash pattern, repo-relative) matches
  local g
  for g in ${AV_VEXCL[@]+"${AV_VEXCL[@]}"}; do
    # shellcheck disable=SC2053  # the glob is a pattern on purpose
    [[ "$1" == $g ]] && return 0
  done
  return 1
}

av_value_kind_v() {  # av_value_kind_v <path> <text>: sets AV_VK to kind (c) or (d)'s label, or empty
  local s i t
  AV_VK=""
  av_value_excluded "$1" && return 0
  if (( ${#AV_VR_RES[@]} )); then
    t=$2
    for s in "${AV_STRIP[@]}"; do t=${t//"$s"/}; done
    for i in "${!AV_VR_RES[@]}"; do
      if [[ "$t" =~ ${AV_VR_RES[$i]} ]]; then AV_VK=${AV_VR_LABELS[$i]}; return 0; fi
    done
  fi
  if [[ -n "$AV_IDENT_RE" && "$2" =~ $AV_IDENT_RE ]]; then AV_VK="matches IDENTIFIER_PATTERNS"; fi
  return 0
}
av_value_kind() {  # av_value_kind <path> <text>: prints kind (c) or (d)'s label, or nothing; full and audit share it
  av_values_init; av_value_kind_v "$1" "$2"
  [[ -z "$AV_VK" ]] || printf '%s\n' "$AV_VK"
}

av_is_vendored() {  # av_is_vendored <rel>: against the list av_values_init read
  kit_vendored_in "$ROOT" "$1" "$(av_cfg_root)" ${AV_VENDORED[@]+"${AV_VENDORED[@]}"}
}

av_is_real_envfile() {  # av_is_real_envfile <path>: a dotenv name that isn't a template
  local base=${1##*/}
  [[ "$base" =~ $AV_ENV_BASE && ! "$base" =~ $AV_ENV_TEMPLATE ]]
}

av_value_hits() {  # stdin: path<TAB>line<TAB>text; prints one redacted finding a flagged line
  local path ln text kind
  local -A skip=()
  av_values_init
  while IFS=$'\t' read -r path ln text; do
    if [[ -z "${skip[$path]+x}" ]]; then
      if [[ "$path" == .agent/* ]] || av_is_vendored "$path"; then skip[$path]=1; else skip[$path]=0; fi
    fi
    [[ "${skip[$path]}" == 0 ]] || continue
    kind=""
    if av_is_real_envfile "$path"; then kind=$AV_KIND_ENV
    elif [[ -n "$AV_EXPOSED_RE" && "$text" =~ $AV_EXPOSED_RE ]]; then kind=$AV_KIND_EXPOSED
    else
      av_value_kind_v "$path" "$text"; kind=$AV_VK
    fi
    [[ -z "$kind" ]] || printf '%s:%s: %s (value redacted)\n' "$path" "$ln" "$kind"
  done
  return 0
}

av_added_lines() {  # path<TAB>line<TAB>text for lines added since the merge-base, plus new untracked files
  local mb f
  mb=$(kit_merge_base "$ROOT" || git -C "$ROOT" rev-parse HEAD 2>/dev/null) || return 0
  if [[ -n "$mb" ]]; then
    git -C "$ROOT" diff -U0 --no-renames --no-color --no-ext-diff "$mb" -- . | awk '
      function num(s) { sub(/^[-+]/, "", s); split(s, a, ","); return (a[2] == "" ? 1 : a[2] + 0) }
      ro > 0 || rn > 0 {
        if ($0 ~ /^\+/) { rn--; printf "%s\t%d\t%s\n", f, ln, substr($0, 2); ln++ }
        else if ($0 ~ /^-/) ro--
        next
      }
      /^\+\+\+ / { f = substr($0, 5); sub(/^b\//, "", f); next }
      /^@@ / { ro = num($2); rn = num($3); ln = substr($3, 2) + 0; next }
    '
    # A committed EMPTY dotenv file has no hunk, so it is flagged by name here, like an untracked one (R29a).
    while IFS=$'\t' read -r -d '' a d f; do
      [[ "$a" == 0 && "$d" == 0 && -n "$f" && ! "$f" =~ $KIT_CACHE_EXCLUDE ]] || continue
      av_is_real_envfile "$f" && printf '%s\t1\t\n' "$f"
    done < <(git -C "$ROOT" diff --numstat -z --no-renames --diff-filter=A --no-color --no-ext-diff "$mb" -- . )
  fi
  while IFS= read -r -d '' f; do
    [[ -f "$f" && ! "$f" =~ $KIT_CACHE_EXCLUDE ]] || continue
    if av_is_real_envfile "$f"; then
      printf '%s\t1\t\n' "$f"   # by name only: a real dotenv file is never opened
    else
      grep -Iq . "$f" 2>/dev/null || continue
      awk -v f="$f" '{ printf "%s\t%d\t%s\n", f, NR, $0 }' "$f"
    fi
  done < <(git -C "$ROOT" ls-files -o --exclude-standard -z)
}

av_values_new() {  # step: risky values in lines this branch adds
  local hits
  av_values_init
  hits=$(av_added_lines | av_value_hits)
  [[ -n "$hits" ]] || { echo "nothing risky in added lines"; return 0; }
  echo "Risky values in lines this change adds (values are never shown):"; echo "$hits"
  echo "(documented fakes: VALUE_ALLOW and FAKE_IDS; extra formats: VALUE_RULES and IDENTIFIER_PATTERNS)"
  return 1
}

av_scan() {
  av_scan_code
  if ! skipped gitleaks; then
    scan_step extra "gitleaks works" av_gitleaks_ok && scan_step extra "secret scan, branch commits" av_secrets_branch
  fi
  skipped values || scan_step extra "risky values in added lines" av_values_new
  return 0   # a failed scanner is in the failures list; av_scan_fail_if_any ends the run (modes.sh)
}
