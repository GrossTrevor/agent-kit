# shellcheck shell=bash
# shellcheck disable=SC2154  # ROOT, ENABLED, LOGDIR are set by the driver
# agent-verify paths: what agent-verify thinks this repo is (core-verify R34, R10; design.md "diff, audit, paths, formal,
# e2e"). Sourced; defines functions only. Read-only: no stamp, no state; the one write is .agent/logs, made by the driver.
#   mode_paths   prints "<label>: <value>" lines, then each applied module's own `paths` (indented), the slots and the
#                tool table. A module answering 3 adds nothing. In a workspace (R37) each repo gets a section ("repo
#                <name> (<branch>)": its base, deploy config and its modules' lines) and nothing runs at the root.
# Needs run.sh (skipped), tools.sh (probe_tool), scan.sh (av_applied_modules, av_semgrep_probe), stacks.sh (av_call),
# resolve.sh, workspace.sh (av_ws_each), the adapter and kit-common.sh.

av_paths_slot() {  # av_paths_slot <label> <KEY>: one indented slots line; list values are joined with spaces
  local v; ka_val v "$2"
  v=${v//$'\n'/ }
  printf '  %-26s %s\n' "$1:" "${v:-none}"
}

av_paths_deny_count() {  # the pattern lines (not blank, not comments) across the deny-commands policy files
  local f n=0 line files
  files=$(kit_policy_files "$ROOT" deny-commands) || return 2   # a refusal: the reason is on stderr
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    while IFS= read -r line || [[ -n "$line" ]]; do
      [[ "$line" =~ ^[[:space:]]*(#|$) ]] || n=$((n + 1))
    done < "$f"
  done <<<"$files"
  echo "$n"
}

av_paths_base() {  # av_paths_base <cfgroot>: the base branch lines for ROOT
  local ref msg
  ref=$(base_ref "$ROOT" "$1"); msg=$(kit_base_missing_msg "$ROOT" "$1")
  printf 'base branch: %s (compare ref: %s)\n' "$(base_branch "$ROOT" "$1")" "${ref:-none}"
  [[ -z "$msg" ]] || printf 'warning: %s\n' "$msg"
}

av_paths_deploy() {  # the deploy config files under ROOT, relative to it
  local deploy
  deploy=$(find "$ROOT" \( -name .git -o -name node_modules -o -name .claude -o -name .agent \) -prune -o -type f \
    \( -name 'Dockerfile*' -o -name fly.toml -o -name vercel.json -o -name netlify.toml -o -name railway.json \
    -o -name railway.toml -o -name firebase.json -o -name wrangler.toml -o -name render.yaml -o -name Procfile \
    -o -name 'docker-compose*.y*ml' -o -name 'compose*.y*ml' -o -name .gitlab-ci.yml -o -name bitbucket-pipelines.yml \) -print 2>/dev/null | sed "s|^$ROOT/||" | sort | tr '\n' ' ')
  deploy=${deploy% }
  printf 'deploy config: %s\n' "${deploy:-none}"
}

av_paths_modules() {  # each applied module's own lines, indented; its tools join mode_paths' tools_list
  local mod name
  av_applied_modules
  for mod in "${AV_MODS[@]}"; do
    name=${mod##*/}; name=${name%.sh}
    av_call "$mod" "$name" paths
    if [[ "$AV_RC" == 0 && -s "$AV_OUT" ]]; then printf '%s:\n' "$name"; sed 's/^/  /' "$AV_OUT"; fi
    av_call "$mod" "$name" tools
    if [[ "$AV_RC" == 0 ]]; then tools_list+="$(tr '\n' ' ' < "$AV_OUT") "; fi
  done
}

av_paths_repo() {  # a workspace repo's section (through av_ws_each: ROOT and the cwd are the repo)
  printf 'repo %s (%s)\n' "$AV_REPO_LABEL" "$(git symbolic-ref --short -q HEAD || echo detached)"
  av_paths_base "$AV_WS_ROOT"
  av_paths_deploy
  av_paths_modules
}

mode_paths() {
  local main cfg cfgroot kind seen t stamp s sg ev tools_list denyn
  main=$(main_root "$ROOT")
  if is_linked_worktree "$ROOT"; then printf 'root: %s (a linked worktree; main checkout %s)\n' "$ROOT" "$main"
  else printf 'root: %s\n' "$ROOT"; fi
  if (( ENABLED )); then echo "kit enabled: yes"; else echo "kit enabled: no"; fi
  cfg=$(config_files "$ROOT" | tr '\n' ' '); cfg=${cfg% }
  printf 'config: %s\n' "${cfg:-none}"
  cfgroot=$ROOT kind=""
  if kit_scope "$ROOT"; then cfgroot=$KS_CFG kind=$KS_KIND; fi
  if [[ "$kind" == workspace ]]; then echo "base branch: set per repo in the workspace"
  else av_paths_base "$cfgroot"; fi
  printf 'logs: %s\n' "$LOGDIR"
  printf 'specs: %s/%s\n' "$ROOT" "$(kc_specs_dir "$main")"
  ev=unknown
  if [[ -f "$ROOT/.agent/last-tests" ]]; then read -r ev _ < "$ROOT/.agent/last-tests" || true; ev=${ev:-unknown}; fi
  printf 'last run had test results: %s\n' "$ev"
  [[ "$kind" == workspace ]] || av_paths_deploy
  printf 'vendored paths: %s\n' "$(cfg_get "$ROOT" VENDORED_PATHS)"
  denyn=$(av_paths_deny_count) || exit 1   # kit_config_file refused a deny-commands file: its reason is on stderr (R6)
  printf 'deny list: %s patterns\n' "$denyn"
  if ! skipped semgrep && av_semgrep_probe >/dev/null; then sg=semgrep; else sg="none (semgrep isn't usable or is skipped)"; fi
  printf 'code scanner: %s\n' "$sg"
  ka_val s VERIFY_STAMP
  if [[ -z "$s" ]]; then echo "verify stamp: none (the Stop gate is off: VERIFY_STAMP is empty)"
  elif stamp=$(kit_stamp_file "$ROOT"); then printf 'verify stamp: %s\n' "$stamp"
  else printf 'verify stamp: %s/%s (kit not enabled here)\n' "$ROOT" "$s"; fi

  # Each applied module's own lines; a module answering 3 has nothing to say. In a workspace they are the repos'
  # sections, and nothing runs at the root.
  tools_list=" git jq semgrep gitleaks docker tlc "
  ka_val t REQUIRED_TOOLS
  tools_list+="${t//$'\n'/ } "
  if [[ "$kind" == workspace ]]; then ALL=1 av_ws_each av_paths_repo; else av_paths_modules; fi

  echo "slots:"
  av_paths_slot VERIFY_STACKS VERIFY_STACKS
  av_paths_slot FORMATTERS FORMATTERS
  av_paths_slot "rule packs" SCAN_RULE_PACKS
  av_paths_slot "client-exposed prefixes" CLIENT_EXPOSED_PREFIXES
  av_paths_slots
  echo "tools:"
  seen=" "
  for t in $tools_list; do
    [[ "$seen" == *" $t "* ]] && continue
    seen+="$t "
    if probe_tool "$t" >/dev/null; then printf '  %-14s ok\n' "$t"; else printf '  %-14s not installed\n' "$t"; fi
  done
  return 0
}
