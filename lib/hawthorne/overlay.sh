# shellcheck shell=bash
# shellcheck disable=SC2016  # single quotes hold jq
# The permission dry run and the run-only settings overlay. The overlay is written and checked here, and checked
# again at every start and resume, so an edited or hand-written one can't carry a forbidden rule into a run.

GATE_CMD() { echo "$CORE_HOME/hooks/hawthorne-gate.sh"; }
GUARD_CMD() { echo "$CORE_HOME/hooks/hawthorne-guard.sh"; }

# Every settings file Claude Code could merge that exists, lowest to highest: user, project, local, the managed file,
# then the managed drop-ins in LC_ALL=C order. HW_EXTRA_MANAGED_DIR (test-only, not an adapter key) adds a second
# managed file and drop-in set AFTER the real ones; /etc/claude-code is always first in `dirs`, unconditionally.
hw_settings_candidates() {
  local f d sorted; local -a dirs=(/etc/claude-code)
  [[ -n "${HW_EXTRA_MANAGED_DIR:-}" ]] && dirs+=("$HW_EXTRA_MANAGED_DIR")
  for f in "$HOME/.claude/settings.json" "$MAIN/.claude/settings.json" "$MAIN/.claude/settings.local.json"; do
    [[ -f "$f" ]] && printf '%s\n' "$f"
  done
  for d in "${dirs[@]}"; do
    [[ -f "$d/managed-settings.json" ]] && printf '%s\n' "$d/managed-settings.json"
    # A dangling symlinked directory is listed itself, so hw_settings_bad reports it rather than skipping it.
    [[ -L "$d/managed-settings.d" && ! -e "$d/managed-settings.d" ]] && printf '%s\n' "$d/managed-settings.d"
    if [[ -d "$d/managed-settings.d" ]]; then
      # -L follows symlinked drop-ins and a symlinked directory; with -L, -type l is only a dangling or looping link,
      # which is listed too so that hw_settings_bad reports it.
      sorted=$(find -L "$d/managed-settings.d/" -maxdepth 1 -name '*.json' \( -type f -o -type l \) | LC_ALL=C sort; exit "${PIPESTATUS[0]}") || return 1
      [[ -z "$sorted" ]] || printf '%s\n' "$sorted"
    fi
  done
  return 0
}
hw_settings_files() {  # the files Claude Code merges, lowest to highest; only what can be read
  local f all
  all=$(hw_settings_candidates) || return 1
  while IFS= read -r f; do
    [[ -n "$f" && -s "$f" ]] && jq -se 'length == 1 and (.[0] | type) == "object"' "$f" >/dev/null 2>&1 && echo "$f"
  done <<<"$all"
  return 0
}
hw_settings_bad() {  # files that exist, aren't empty and aren't exactly one JSON object (null, false, numbers, strings and arrays count as bad, as in the installer), and dangling links: ignored
  local f all
  all=$(hw_settings_candidates) || return 1
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    if [[ -L "$f" && ! -e "$f" ]]; then echo "$f"
    elif [[ -s "$f" ]] && ! jq -se 'length == 1 and (.[0] | type) == "object"' "$f" >/dev/null 2>&1; then echo "$f"; fi
  done <<<"$all"
  return 0
}
# Read once per command: the dry run and the checks ask about every rule against every setting.
HW_LOADED=0; HW_SANDBOX=false; HW_SANDBOX_JSON="{}"; HW_DENY=(); HW_ASK=(); HW_ALLOW=(); HW_EXCLUDED=()
hw_load_settings() {
  (( HW_LOADED )) && return 0
  HW_LOADED=1
  local f kind src rule files
  files=$(hw_settings_files) || { echo "hawthorne: can't list the settings files" >&2; exit 2; }
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    while IFS=$'\t' read -r kind src rule; do
      case "$kind" in
        deny) HW_DENY+=("$src"$'\t'"$rule") ;;
        ask) HW_ASK+=("$src"$'\t'"$rule") ;;
        allow) HW_ALLOW+=("$src"$'\t'"$rule") ;;
        excluded) HW_EXCLUDED+=("$rule") ;;
      esac
    done < <(jq -r --arg f "${f/#"$HOME"/\~}" '
      ((.permissions.deny // [])[] | ["deny", $f, .]),
      ((.permissions.ask // [])[] | ["ask", $f, .]),
      ((.permissions.allow // [])[] | ["allow", $f, .]),
      ((.sandbox.excludedCommands // [])[] | ["excluded", $f, .]) | @tsv' "$f")
  done <<<"$files"
  # The sandbox as the overlay will carry it, so the dry run claims "outside the sandbox" only for what the run gets.
  HW_SANDBOX_JSON=$(hw_merged_sandbox)
  [[ "$(jq -r '.enabled == true' <<<"$HW_SANDBOX_JSON")" == true ]] && HW_SANDBOX=true
  mapfile -t HW_EXCLUDED < <(jq -r '(.excludedCommands // [])[] | strings' <<<"$HW_SANDBOX_JSON")
}
# A sandbox block passed with --settings replaced the lower files' sandbox blocks rather than merging with them (seen
# with Claude Code 2.1.319: a bare {allowUnsandboxedCommands: false} dropped excludedCommands, so e2e ran sandboxed).
# So the overlay carries every settings file's sandbox block, deep-merged with arrays unioned, and forces the escape
# hatch off. Nothing here can add to what the files already allow: the merge only copies their values.
hw_merged_sandbox() {
  local -a files; local fl; fl=$(hw_settings_files) || return 1
  mapfile -t files <<<"$fl"; [[ -n "$fl" ]] || files=()
  (( ${#files[@]} )) || { echo '{"allowUnsandboxedCommands":false}'; return 0; }
  jq -cs 'def m($a; $b): if ($a|type) == "object" and ($b|type) == "object" then reduce (($a + $b) | keys_unsorted[]) as $k ({}; .[$k] = m($a[$k]; $b[$k]))
      elif ($a|type) == "array" and ($b|type) == "array" then ($a + $b | unique)
      elif $b == null then $a else $b end;
    reduce (.[] | .sandbox // {} | if type == "object" then . else {} end) as $s ({}; m(.; $s)) | .allowUnsandboxedCommands = false' "${files[@]}"
}
# A run never goes without the sandbox (README: it won't leave it), so no overlay is written unless the settings
# files already turn it on. Refusing beats forcing it on: a sandbox the user turned off may not work on this box, and
# they'd find that out at 3am. Prints why, or nothing.
hw_sandbox_problem() {
  hw_load_settings
  [[ "$HW_SANDBOX" == true ]] && return 0
  echo "the sandbox isn't on in your settings (sandbox.enabled is $(jq -r 'if .enabled == null then "unset" else (.enabled | tojson) end' <<<"$HW_SANDBOX_JSON")), and a run never goes without it. Turn it on in ~/.claude/settings.json, then rerun hawthorne dry-run and overlay."
}
hw_excluded() {  # is this command in the overlay's sandbox.excludedCommands?
  local p
  for p in "${HW_EXCLUDED[@]+"${HW_EXCLUDED[@]}"}"; do
    hw_rule_matches "Bash($p)" "$1" && { echo "$p"; return 0; }
  done
  return 1
}
hw_match() {  # hw_match deny|ask|allow <command> → "<rule> [<file>]" for the first match
  local e; local -n list="HW_${1^^}"
  for e in "${list[@]+"${list[@]}"}"; do
    hw_rule_matches "${e#*$'\t'}" "$2" && { printf '%s [%s]\n' "${e#*$'\t'}" "${e%%$'\t'*}"; return 0; }
  done
  return 1
}
# Anything but allow acts as refuse (R14), and so does a key that can't be read: a typo must not open the gate.
hw_ask_refuse() { local v; ka_val v OVERLAY_ASK_RULES 2>/dev/null || return 0; [[ "$v" != allow ]]; }
hw_classify() {  # hw_classify <command> → "<outcome>\t<matched rule>"
  local cmd=$1 m x
  if m=$(hw_match deny "$cmd"); then printf 'denied\t%s\n' "$m"; return; fi
  if m=$(hw_match ask "$cmd"); then printf 'prompt\t%s\n' "$m"; return; fi
  if [[ "$HW_SANDBOX" == true ]] && x=$(hw_excluded "$cmd"); then
    if m=$(hw_match allow "$cmd"); then printf 'allowed\t%s (outside the sandbox: excludedCommands %s)\n' "$m" "$x"; return; fi
    printf 'prompt\texcludedCommands %s, no allow rule\n' "$x"; return
  fi
  if m=$(hw_match allow "$cmd"); then printf 'allowed\t%s\n' "$m"; return; fi
  if [[ "$HW_SANDBOX" == true ]]; then printf 'sandboxed\tno rule; runs in the sandbox, and the auto-mode classifier may still review it\n'
  else printf 'prompt\tno rule, and the sandbox is off\n'; fi
}

# The core's own rules, as "<rule body>\t<example>\t<why>": a kit's narrowing keys never apply to them.
hw_core_git_rules() {
  printf '%s\t%s\t%s\n' \
    'git add *' 'git add x' 'commit each task' \
    'git commit -m *' 'git commit -m msg' 'commit each task' \
    'git commit -F *' 'git commit -F .agent/tmp/msg.txt' 'commit each task' \
    'git commit -q -m *' 'git commit -q -m msg' 'commit each task (agents often add -q)' \
    'git commit -q -F *' 'git commit -q -F .agent/tmp/msg.txt' 'commit each task (agents often add -q)' \
    'git switch *' 'git switch x' "move between $PREFIX<slug> branches" \
    'git merge --no-ff *' 'git merge --no-ff x' "merge task branches into $PREFIX<slug>" \
    "$VC *" "$VC $FAST" 'definition of done' \
    'kit-status set *' 'kit-status set x phase review' 'status upkeep' \
    'kit-status sync *' 'kit-status sync x' 'status upkeep' \
    'kit-status init *' 'kit-status init x' 'status upkeep' \
    'kit-status decision add *' 'kit-status decision add x --file f' 'file a question' \
    'kit-status decision list *' 'kit-status decision list x' 'check past decisions' \
    'kit-status decision show *' 'kit-status decision show x D-1' 'read a decision' \
    'kit-status backlog add *' 'kit-status backlog add --text-file f' "file what's found but not done"
}
hw_core_run_rules() {
  printf '%s\t%s\t%s\n' \
    'hawthorne next' 'hawthorne next' "the run's loop" \
    'hawthorne status' 'hawthorne status' "the run's loop" \
    'hawthorne task *' 'hawthorne task x T1 start' "the run's loop" \
    'hawthorne decide *' 'hawthorne decide x --risk low' "the run's loop" \
    'hawthorne spec *' 'hawthorne spec x done' "the run's loop" \
    'hawthorne halt *' 'hawthorne halt other' "the run's loop"
  [[ "$(ka_get RUN_FOLD_FIXUPS)" != on ]] || printf '%s\t%s\t%s\n' 'hawthorne fold *' 'hawthorne fold x' "fold the night's fixup commits"
  # RUN_JSON can be unset: lint-overlay runs without a run file.
  if [[ -n "${RUN_JSON:-}" && "$(jq -r '.campaign.name // ""' "$RUN_JSON")" != "" ]]; then
    printf '%s\t%s\t%s\n' \
      'moab journal *' 'moab journal x add lesson --text t' "the campaign's journal" \
      'moab exit *' 'moab exit x S1 1 pass' "the stage's exit criteria" \
      'moab status *' 'moab status x' "where the campaign stands"
  fi
}
hw_core_rules() { hw_core_git_rules; hw_core_run_rules; }
hw_is_core_rule() {  # hw_is_core_rule <rule body>: exact match on a core rule's body
  local r
  while IFS=$'\t' read -r r _; do [[ "$r" != "$1" ]] || return 0; done < <(hw_core_rules)
  return 1
}

# What a run needs: "<rule body>\t<a command that shows it>\t<why>".
hw_needed() {
  local slug id v part l a b c
  hw_core_git_rules
  # The kit's own fixed rules (OVERLAY_ALLOW_CANDIDATES: "rule body|example|why").
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    IFS='|' read -r a b c <<<"$l"; printf '%s\t%s\t%s\n' "$a" "${b:-$a}" "${c:-the kit}"
  done < <(ka_get OVERLAY_ALLOW_CANDIDATES)
  hw_core_run_rules
  # And this repo's, from the kit's adapter.sh (its package manager's installs and test runners, say).
  ( cd "$MAIN" && ka_call kit_overlay_candidates ) || true
  # Each task's own verify command, split at && and ; because the gate only approves one plain command.
  while IFS=$'\t' read -r slug id v; do
    [[ -n "$v" && "$v" != null ]] || continue
    while IFS= read -r part; do
      part=$(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' <<<"$part")
      [[ -n "$part" && "$part" != "cd "* ]] || continue
      printf '%s\t%s\tverify command of %s/%s\n' "$part" "$part" "$slug" "$id"
    done < <(sed -E 's/[[:space:]]*(&&|;)[[:space:]]*/\n/g' <<<"$v")
  done < <(jq -r '.tasks[] | [.slug, .id, (.verify // "null")] | @tsv' "$RUN_JSON")
}
hw_needed_unique() { hw_needed | awk -F'\t' '!seen[$2]++'; }  # by the command shown: `npm test *` covers a plan's `npm test`

# The kit's own guard is the last word on a rule. It matches line by line, so a list of rules can go through in one call,
# which spares a start from dozens of guard runs. A list with a blocked rule in it is checked one at a time, which names it.
HW_GUARD_CLEARED=0
# The kit's own PreToolUse Bash guards, one a line; a kit without any has only the core's list. A list that can't be read
# is recorded, not exited on (kit-info and the gate source this file too): it refuses every rule, as no guard was asked.
HW_GUARD_UNREADABLE=0
HW_GUARD_HOOK=$(ka_get GUARD_HOOK) || { HW_GUARD_HOOK=""; HW_GUARD_UNREADABLE=1; }
hw_guard_passes() {  # every guard must pass it; a guard that can't be run passes nothing: hw_rule_problem says why
  local g
  (( ! HW_GUARD_UNREADABLE )) || return 1
  while IFS= read -r g; do
    [[ -n "$g" ]] || continue
    # -f too: a directory is executable, and running it exits 126, which isn't the guard's 2
    [[ -f "$g" && -x "$g" ]] || return 1
    jq -cn --arg c "$1" --arg d "$MAIN" '{tool_input: {command: $c}, cwd: $d}' | "$g" >/dev/null 2>&1; [[ $? -ne 2 ]] || return 1
  done <<<"$HW_GUARD_HOOK"
  return 0
}
hw_guard_clear_all() {  # hw_guard_clear_all <rule bodies, one a line>
  local lits; lits=$(sed -E 's/ \*$//' <<<"$1")
  case "$lits" in *://*) return 0 ;; esac  # the guard reads only the first URL; the per-rule check refuses these anyway
  hw_guard_passes "$lits" && HW_GUARD_CLEARED=1
  return 0
}

# Why a rule can't go in an overlay; prints nothing when it can.
hw_rule_problem() {  # hw_rule_problem <rule body>
  local body=$1 lit first second w
  [[ -n "${body// /}" ]] || { echo "it is empty"; return; }
  case "$body" in *[\;\&\|\<\>\$\`\(\)\"\'\\]*) echo "shell syntax doesn't belong in a rule"; return ;; esac
  case "$body" in *://*) echo "a URL doesn't belong in a rule"; return ;; esac
  lit=${body% \*}
  [[ "$lit" != *"*"* ]] || { echo "a * is allowed only as the last word: 'git commit -m *' yes, 'git * push' no"; return; }
  read -r first second _ <<<"$lit"
  w=$(wc -w <<<"$lit")
  if [[ "$body" == *" *" ]]; then
    if (( w < 2 )) && [[ "$lit" != "$(ka_get VERIFY_CMD)" ]]; then echo "too broad: it allows every $first command"; return; fi
    case "$first" in
      bash|sh|zsh|dash|python|python3|node|deno|ruby|perl|php|env|xargs|eval|exec|sudo|su|ssh|scp|rsync|curl|wget|nc|docker|make|just|find)
        echo "$first runs anything it's given: name the exact command with no *"; return ;;
    esac
    case "$first $second" in
      "npm run"|"pnpm run"|"yarn run"|"bun run"|"npm exec"|"pnpm exec"|"yarn exec"|"bun x"|"pnpm dlx"|"yarn dlx") (( w >= 3 )) || { echo "too broad: it runs any package script"; return; } ;;
    esac
    case "$first" in npx|bunx) (( w >= 2 )) || { echo "too broad: it runs any package"; return; } ;; esac
    if [[ "$lit" == "git commit" ]]; then echo "too broad: use 'git commit -m *' or 'git commit -F *', which leave out --amend"; return; fi
  fi
  local why m prefixes refuse pfail=0 rfail=0
  # Only narrows (R8): the core's own rules are exempt, and nothing here lets through a rule refused without the keys.
  # A key that can't be read isn't an empty one: the check it holds can't run, so no rule outside the core's passes.
  prefixes=$(ka_get OVERLAY_STAR_PREFIXES) || pfail=1; refuse=$(ka_get OVERLAY_RULE_REFUSE) || rfail=1
  if (( pfail || rfail )) && ! hw_is_core_rule "$body"; then
    (( ! pfail )) || { echo "OVERLAY_STAR_PREFIXES can't be read, so no rule outside the core's can be checked against it"; return; }
    (( ! rfail )) || { echo "OVERLAY_RULE_REFUSE can't be read, so no rule outside the core's can be checked against it"; return; }
  fi
  if [[ -n "$prefixes$refuse" ]] && ! hw_is_core_rule "$body"; then
    local p ok=0 rc; local -a lw pw
    if [[ -n "$prefixes" && "$body" == *" *" ]]; then
      read -ra lw <<<"$lit"
      while IFS= read -r p; do
        [[ -n "$p" && "$p" != *"*"* ]] || continue  # a prefix holding * matches nothing
        read -ra pw <<<"$p"
        (( ${#pw[@]} > 0 && ${#pw[@]} <= ${#lw[@]} )) || continue
        if [[ "${lw[*]:0:${#pw[@]}}" == "${pw[*]}" ]]; then ok=1; break; fi
      done <<<"$prefixes"
      (( ok )) || { echo "OVERLAY_STAR_PREFIXES: this kit allows a * rule only after one of its prefixes, and '$lit' starts with none"; return; }
    fi
    while IFS= read -r p; do
      [[ -n "$p" ]] || continue
      rc=0; LC_ALL=C grep -qE -e "$p" <<<"$body" || rc=$?
      case $rc in
        0) echo "OVERLAY_RULE_REFUSE: this kit refuses rules matching '$p'"; return ;;
        1) ;;
        *) echo "OVERLAY_RULE_REFUSE: '$p' isn't a valid ERE, so no rule outside the core's can be checked against it"; return ;;
      esac
    done <<<"$refuse"
  fi
  if why=$(hw_forbidden "$lit"); then echo "a run never does this: $why"; return; fi
  if [[ "$first" == git ]]; then
    case "$second" in
      add|commit|switch|merge|status|log|diff|show|rev-parse|mv|rm) ;;
      *) echo "git $second isn't something a run needs a rule for"; return ;;
    esac
  fi
  local g
  (( ! HW_GUARD_UNREADABLE )) || { echo "GUARD_HOOK can't be read, so nothing can be checked against the kit's guards"; return; }
  while IFS= read -r g; do
    [[ -z "$g" || ( -f "$g" && -x "$g" ) ]] || { echo "the kit's guard ($g) can't be run, so nothing can be checked against it"; return; }
  done <<<"$HW_GUARD_HOOK"
  if (( ! HW_GUARD_CLEARED )) && ! hw_guard_passes "$lit"; then echo "the kit's guard blocks it"; return; fi
  if m=$(hw_match deny "$lit") || m=$(hw_match deny "$lit x"); then echo "a deny rule covers it: $m"; return; fi
  if hw_ask_refuse && { m=$(hw_match ask "$lit") || m=$(hw_match ask "$lit x"); }; then
    echo "an ask rule covers it, and OVERLAY_ASK_RULES is refuse: $m"; return
  fi
  return 0
}

hw_overlay_json() {  # stdin: rule bodies, one a line. Fails, saying why, when the sandbox isn't on.
  local why; hw_load_settings; why=$(hw_sandbox_problem); [[ -z "$why" ]] || { echo "$why" >&2; return 1; }
  jq -Rn --arg gate "$(GATE_CMD)" --arg guard "$(GUARD_CMD)" --argjson sb "$HW_SANDBOX_JSON" '{
    permissions: {allow: ([inputs | select(length > 0) | "Bash(\(.))"] | unique), disableBypassPermissionsMode: "disable"},
    sandbox: $sb,
    worktree: {baseRef: "head"},
    crossSessionInbound: "refuse",
    hooks: {
      PermissionRequest: [{matcher: "*", hooks: [{type: "command", command: $gate}]}],
      PreToolUse: [{matcher: "Bash|Edit|Write|MultiEdit|NotebookEdit", hooks: [{type: "command", command: $guard, onFailure: "block"}]}]
    }}'
}

cmd_lint_overlay() {
  local f=${1:-$OVERLAY} bad=0 r body why want have
  problem() { say "REFUSED  $1"; bad=1; }
  hw_load_settings
  [[ -f "$f" ]] || die "no overlay at $f: run hawthorne overlay"
  jq -e . "$f" >/dev/null 2>&1 || die "$f isn't valid JSON"
  # A run takes no messages from other sessions. Checked first, with its own message, so a missing key isn't read as
  # "holds a forbidden rule". Only the string "refuse", at the top level, passes.
  if [[ "$(jq -r 'try (if type == "object" and .crossSessionInbound == "refuse" then "ok" else "bad" end) catch "bad"' "$f")" != ok ]]; then
    say "REFUSED  the overlay must set the top-level \"crossSessionInbound\": \"refuse\" (a run takes no messages from other sessions). Fix: hawthorne overlay, then approve it again."
    exit 2
  fi
  # The sandbox must be on, in the files and in the overlay. hw_overlay_json refuses too; this says it plainly.
  why=$(hw_sandbox_problem); [[ -z "$why" ]] || problem "$why"
  [[ "$(jq -r '.sandbox.enabled == true and .sandbox.allowUnsandboxedCommands == false' "$f")" == true ]] || problem "the overlay must keep the sandbox on and its escape hatch off"
  # Everything except the allow rules must be exactly what the kit writes, so a turned-off sandbox, a sandbox block
  # with anything no settings file has (an extra excludedCommands entry would unsandbox it), a bypass mode, a changed
  # hook or an extra deny-free section can't get in. An overlay from before the sandbox merge fails here too: rewrite it.
  hw_guard_clear_all "$(jq -r '.permissions.allow[]? | select(startswith("Bash(") and endswith(")")) | .[5:-1]' "$f")"
  want=$(jq -r '.permissions.allow[]? | select(startswith("Bash(") and endswith(")")) | .[5:-1]' "$f" | hw_overlay_json 2>/dev/null | jq -S 'del(.permissions.allow)')
  have=$(jq -S 'del(.permissions.allow)' "$f")
  [[ "$want" == "$have" ]] || problem "the overlay holds more than allow rules and the kit's own settings: $(diff <(echo "$want") <(echo "$have") | grep '^>' | head -n 3 | tr -s ' ' | tr '\n' ' ')"
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    if [[ "$r" != Bash\(*\) ]]; then problem "$r: only Bash(...) rules"; continue; fi
    body=${r#Bash(}; body=${body%)}
    why=$(hw_rule_problem "$body"); [[ -z "$why" ]] || problem "$r: $why"
  done < <(jq -r '.permissions.allow[]?' "$f")
  (( bad == 0 )) && { say "overlay ok: $(jq '.permissions.allow | length' "$f") allow rules"; return 0; }
  exit 2
}

# The reviewer's second-opinion commands, checked as a run would run them (<base> the run's base, <repo> ., <prompt> x)
# against what a run never does. A refused one is a REFUSED row and a refused line in $1; it is never an allow rule.
hw_dry_run_second_opinion() {  # hw_dry_run_second_opinion <tsv>: adds to HW_SO_REFUSED
  local key cmd why
  for key in SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD; do
    cmd=$(ka_get "$key"); [[ -n "$cmd" ]] || continue
    cmd=${cmd//<base>/${BASE:-main}}; cmd=${cmd//<repo>/.}; cmd=${cmd//<prompt>/x}
    why=$(hw_forbidden "$cmd") || continue
    printf '%-42s %-10s %s (%s)\n' "$cmd" REFUSED "a run never does this: $why" "the reviewer's second opinion, $key"
    printf '%s\t%s\t%s\t%s\n' "$cmd" refused "$why" "$key" >> "$1"
    HW_SO_REFUSED=$((HW_SO_REFUSED + 1))
  done
  return 0
}

cmd_dry_run() {
  hw_run "${1:-}"
  local body probe src out rule why m n_prompt=0 n_sand=0 n_ok=0 n_no=0 tsv="$HW_DIR/dry-run.tsv"
  : > "$tsv"
  hw_load_settings
  hw_needed_unique > "$HW_DIR/.needed"
  hw_guard_clear_all "$(cut -f1 "$HW_DIR/.needed")"
  printf '%-42s %-10s %s\n' "COMMAND" "OUTCOME" "RULE IT MATCHES"
  while IFS=$'\t' read -r body probe src; do
    [[ -n "$body" ]] || continue
    why=$(hw_rule_problem "$body")
    if [[ -z "$why" ]] && hw_ask_refuse; then  # the example may be covered by an ask rule the body's own words aren't
      IFS=$'\t' read -r out rule < <(hw_classify "$probe")
      [[ "$out" != prompt ]] || { m=$(hw_match ask "$probe") && why="an ask rule covers it, and OVERLAY_ASK_RULES is refuse: $m"; }
    fi
    if [[ -n "$why" ]]; then
      printf '%-42s %-10s %s (%s)\n' "$probe" REFUSED "$why" "$src"; printf '%s\t%s\t%s\t%s\n' "$body" refused "$why" "$src" >> "$tsv"
      n_no=$((n_no + 1)); continue
    fi
    IFS=$'\t' read -r out rule < <(hw_classify "$probe")
    printf '%-42s %-10s %s\n' "$probe" "$out" "$rule"
    printf '%s\t%s\t%s\t%s\n' "$body" "$out" "$rule" "$src" >> "$tsv"
    case "$out" in
      prompt) n_prompt=$((n_prompt + 1)) ;;
      sandboxed) n_sand=$((n_sand + 1)) ;;
      allowed) n_ok=$((n_ok + 1)) ;;
      *) n_no=$((n_no + 1)) ;;
    esac
  done < "$HW_DIR/.needed"
  rm -f "$HW_DIR/.needed"
  HW_SO_REFUSED=0; hw_dry_run_second_opinion "$tsv"; n_no=$((n_no + HW_SO_REFUSED))
  say ""
  local bad_files bf msg
  bad_files=$(hw_settings_bad) || die "can't list the settings files"
  while IFS= read -r bf; do
    [[ -n "$bf" ]] || continue
    msg="warning  ${bf/#"$HOME"/\~} isn't valid JSON: Claude Code ignores it, deny and ask rules included"
    say "$msg"; printf '%s\n' "$msg" >&2
  done <<<"$bad_files"
  why=$(hw_sandbox_problem); [[ -z "$why" ]] || say "hawthorne overlay will refuse: $why"
  say "would prompt: $n_prompt  ·  no rule, sandboxed: $n_sand  ·  already allowed: $n_ok  ·  refused or denied: $n_no"
  say "'sandboxed' means no rule matches; auto mode's classifier can still review it, and that can't be predicted here."
  (( n_no == 0 )) || say "A task that needs a refused or denied command parks at that step, and the user gets the exact command in the report."
  (( HW_SO_REFUSED == 0 )) || say "The reviewer writes \"$(ka_get SECOND_OPINION_NAME) second opinion: NOT RUN\" for a refused second opinion."
  say "Then: hawthorne overlay"
}

cmd_overlay() {
  local run="" a why; local -a adds=()
  while (( $# )); do
    a=$1
    case "$a" in
      --add) adds+=("${2:-}"); shift 2 || die "--add needs a rule body, such as 'git commit -m *'" ;;
      -*) die "unknown flag: $a" ;;
      *) run=$a; shift ;;
    esac
  done
  hw_run "$run"
  hw_load_settings
  # Asked for by name and forbidden: refuse, say why, and leave the overlay as it was.
  for a in "${adds[@]+"${adds[@]}"}"; do
    a=${a#Bash(}; a=${a%)}
    why=$(hw_rule_problem "$a"); [[ -z "$why" ]] || die "refused, and the overlay is unchanged: Bash($a): $why. If this has to happen, it's a morning action for the user."
  done
  [[ -f "$HW_DIR/dry-run.tsv" ]] || die "run hawthorne dry-run first: the overlay is built from what it finds"
  why=$(hw_sandbox_problem); [[ -z "$why" ]] || die "refused, and the overlay is unchanged: $why"
  local tmp; tmp=$(mktemp "$HW_DIR/.tmp.XXXXXX") || die "can't write in $HW_DIR"
  {
    awk -F'\t' '$2 == "prompt" || $2 == "sandboxed" { print $1 }' "$HW_DIR/dry-run.tsv"
    for a in "${adds[@]+"${adds[@]}"}"; do a=${a#Bash(}; printf '%s\n' "${a%)}"; done
  } | hw_overlay_json > "$tmp" || { rm -f "$tmp"; die "couldn't build the overlay"; }
  mv "$tmp" "$OVERLAY"
  ( cmd_lint_overlay "$OVERLAY" ) || die "the overlay failed its own check. Nothing is approved."
  st_update '.approved = null | note("overlay written; needs approval")'
  say "wrote ${OVERLAY#"$MAIN"/}, for this run only: claude --settings ${OVERLAY#"$MAIN"/}"
  jq -r '.permissions.allow[] | "  " + .' "$OVERLAY"
  local asked; asked=$(awk -F'\t' '$2 == "prompt" && $3 !~ /^excludedCommands / && $3 !~ /^no rule, / { print "  " $1 "  " $3 }' "$HW_DIR/dry-run.tsv")
  if [[ -n "$asked" ]]; then
    say "Your ask rules cover these. Tonight the gate approves them without asking you:"
    say "$asked"
    say "To refuse them instead, set OVERLAY_ASK_RULES=refuse in the kit's adapter and run the dry run again."
  fi
  say "Also set: the gate hook (answers prompts from this list), the run guard hook, no sandbox escape, no bypass mode, worktrees from the ship branch,"
  say "and your settings files' sandbox block, merged, so excludedCommands reach the run: $(jq -c '.sandbox.excludedCommands // []' "$OVERLAY")."
  hw_probe_needed >/dev/null && say "hawthorne start first checks that under this overlay (one short model call); to check now, from your own shell: hawthorne probe"
  hw_print_pins
  say "Ask the user. Once the user approves: hawthorne approve"
}

hw_approval_hash_of() {  # hw_approval_hash_of <overlay file> [<run file>]: exactly what the user approved: the overlay, the scope and the limits
  # A campaign stage's branches are part of its scope; a plain run's hash is what it always was.
  { cat "$1"; jq -S '{tasks: [.tasks[] | {slug, id}], budget_seconds, retries, max_usd, delegation}
      + (if .campaign then {campaign, branches: [.specs[] | {slug, ship, from}]} else {} end)
      + (if ((.pinned // []) | length) > 0 then {pinned} else {} end)' "${2:-$RUN_JSON}"; } | sha256sum | cut -d' ' -f1
}
hw_approval_hash() { hw_approval_hash_of "$OVERLAY"; }
cmd_approve() {
  hw_run "${1:-}"
  ( cmd_lint_overlay "$OVERLAY" ) || die "refused: the overlay failed its check, above. Nothing is approved."
  local in_cc=false snap h; [[ -z "${CLAUDECODE:-}" ]] || in_cc=true
  # One read serves the hash and the rows shown, so what is approved is what the user saw.
  snap=$(cat "$RUN_JSON") || die "can't read $RUN_JSON"
  h=$(hw_approval_hash_of "$OVERLAY" <(printf '%s' "$snap"))
  st_update '.approved = {sha: $h, at: $at, in_claude_code: $c} | note("approved by the user")' --arg h "$h" --argjson c "$in_cc"
  say "approved: run $RUN, $(jq '.permissions.allow | length' "$OVERLAY") rules. Changing the overlay or scope cancels this."
  hw_print_pins <(printf '%s' "$snap")
  local c; c=$(st -r '.campaign.name // ""')
  if [[ -n "$c" ]]; then
    say "This is stage $(st -r '.campaign.stage') of the Moab campaign $c. From your own shell: moab start $c (or moab resume $c if it was stopped)"
    return 0
  fi
  # The same test start uses: a run that has already gone can only be resumed, and its parked tasks stay parked.
  if [[ "$(st -r '.finished_at != null or .segment_started != null or .used_seconds > 0')" == true ]]; then
    say "This run has already been started, so start refuses it. To continue it from your own shell: hawthorne resume $RUN"
    say "Its parked tasks stay parked on resume. To retry them, prep a fresh run instead: /hawthorne prep $(st -r '[.specs[].slug] | join(" ")')"
  else
    say "Start it from your own shell: hawthorne start"
  fi
}
hw_check_approved() {  # the run file was approved, the overlay is unchanged, and it still passes
  local a; a=$(st -r '.approved.sha // empty')
  [[ -n "$a" ]] || die "run $RUN wasn't approved. Finish /hawthorne prep, then: hawthorne approve"
  [[ -f "$OVERLAY" ]] || die "no overlay at ${OVERLAY#"$MAIN"/}: run hawthorne overlay"
  ( cmd_lint_overlay "$OVERLAY" >/dev/null ) || { ( cmd_lint_overlay "$OVERLAY" ) >&2; die "refused: the overlay failed its check, above. Fix it (hawthorne overlay), then approve again."; }
  [[ "$a" == "$(hw_approval_hash)" ]] || die "the overlay or scope changed after it was approved. Check them, then: hawthorne approve"
}

# ---- The approved copy (C-32): what a run launches under, kept where the lead's sandbox can't write -------------
# $HOME/.local/state/<KIT_NAME>/hawthorne/approved/<key>/<run>/{settings.json,record.json}. XDG_STATE_HOME is not read:
# tests give each run a throwaway HOME and leave the caller's XDG_* alone.
hw_approved_dir() {  # prints the run's directory; fails, saying why, when HOME can't anchor it
  local kn key phys
  # An id like "." or empty would name a directory that exists already, which skips hw_refuse_other_runs.
  [[ "$RUN" =~ ^[0-9]{8}T[0-9]{6}Z$ ]] || { echo "hawthorne: the run's id isn't one init makes, so it has no approved copy" >&2; return 1; }
  [[ "${HOME:-}" == /* ]] || { echo "hawthorne: HOME is empty or not an absolute path, so the approved copy has nowhere safe to go" >&2; return 1; }
  ka_val kn KIT_NAME || return 1
  # The physical path: in a workspace $MAIN is the logical one, so one root reached through a symlink would get a second copy.
  phys=$(cd "$MAIN" && pwd -P) || { echo "hawthorne: couldn't resolve $MAIN for the approved copy's path" >&2; return 1; }
  key=$(printf '%s' "$phys" | sha256sum | cut -c1-16)
  [[ "$key" =~ ^[0-9a-f]{16}$ ]] || { echo "hawthorne: couldn't hash $MAIN for the approved copy's path" >&2; return 1; }
  printf '%s/.local/state/%s/hawthorne/approved/%s/%s\n' "$HOME" "$kn" "$key" "$RUN"
}
hw_put() {  # hw_put <dest>: stdin to a temp file beside it, then mv, so a reader never sees half a file
  local t; t=$(mktemp "$1.XXXXXX") || return 1
  { cat > "$t" && mv "$t" "$1"; } || { rm -f "$t"; return 1; }
}
hw_write_record() {  # hw_write_record <dir> <by> <approval hash>: the record for the copy already in <dir>; fails unless it reads back
  local copy=$1/settings.json rec=$1/record.json pins=$1/pinned.json sha psha=""
  sha=$(sha256sum < "$copy") || die "couldn't hash $copy"; sha=${sha%% *}
  [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || die "couldn't hash $copy"
  # From the file beside the record, which was just written or just checked, never from the run file.
  if [[ -e "$pins" || -L "$pins" ]]; then
    [[ -f "$pins" && ! -L "$pins" && -r "$pins" ]] || die "$pins isn't a readable regular file"
    psha=$(sha256sum < "$pins") || die "couldn't hash $pins"; psha=${psha%% *}
    [[ "$psha" =~ ^[0-9a-f]{64}$ ]] || die "couldn't hash $pins"
  fi
  jq -n --arg a "$3" --arg s "$sha" --arg p "$psha" --arg at "$(hw_ts)" --arg by "$2" '{approval: $a, copy_sha: $s, written_at: $at, by: $by}
      + (if $p == "" then {} else {pinned_sha: $p} end)' | hw_put "$rec" \
    || die "couldn't write the approved copy's record $rec"
  jq -e --arg a "$3" --arg s "$sha" --arg p "$psha" '.approval == $a and .copy_sha == $s and (.pinned_sha // "") == $p' "$rec" >/dev/null 2>&1 \
    || die "the approved copy's record $rec doesn't read back as written. Nothing launches"
}
hw_write_approved() {  # hw_write_approved <by>: copy the live overlay and its record; fails unless both read back as written (R3 to R5)
  (
    umask 077  # in a subshell: new directories 700, files 600, and the caller keeps its umask
    local by=$1 dir state p i copy ap want
    local -a parts
    dir=$(hw_approved_dir) || exit 2
    state=$HOME/.local/state; p=$state
    mkdir -p "$state" || die "can't create $state"
    IFS=/ read -ra parts <<<"${dir#"$state/"}"
    for i in "${!parts[@]}"; do
      p+=/${parts[i]}
      if [[ -L "$p" || ( -e "$p" && ! -d "$p" ) ]]; then die "$p is a symlink or not a directory, so the approved copy can't go there"
      elif [[ -d "$p" ]]; then [[ -w "$p" && -x "$p" ]] || die "$p isn't writable, so the approved copy can't go there"
      else mkdir "$p" || die "can't create $p for the approved copy"; fi
      # Only the last three levels are ours to tighten: ~/.local/state and the kit's directory may be shared.
      (( i < ${#parts[@]} - 3 )) || chmod 700 "$p" || die "can't tighten $p"
    done
    copy=$dir/settings.json
    hw_put "$copy" < "$OVERLAY" || die "couldn't write the approved copy $copy"
    cmp -s "$copy" "$OVERLAY" || die "the approved copy $copy doesn't read back as the live overlay $OVERLAY. Nothing launches"
    local snap; snap=$(cat "$RUN_JSON") || die "can't read $RUN_JSON"
    ap=$(hw_approval_hash_of "$copy" <(printf '%s' "$snap")); want=$(jq -er '.approved.sha' <<<"$snap") || die "the run file has no approval"
    [[ "$ap" =~ ^[0-9a-f]{64}$ && "$ap" == "$want" ]] \
      || die "the approval hash over $copy isn't the one the run file recorded (live overlay $OVERLAY). Check them, then: hawthorne approve"
    local pins=$dir/pinned.json rows
    rows=$(jq -c '.pinned // []' <<<"$snap") || die "can't read the pinned locked edits from $RUN_JSON"
    if [[ "$rows" == '[]' ]]; then
      rm -f -- "$pins" || die "$pins is in the way: this run pins nothing"
    else
      printf '%s\n' "$rows" | hw_put "$pins" || die "couldn't write the pinned locked edits $pins"
      printf '%s\n' "$rows" | cmp -s - "$pins" || die "the pinned locked edits $pins don't read back as written. Nothing launches"
    fi
    hw_write_record "$dir" "$by" "$ap"
  )
}
hw_check_copy() {  # prints which check failed and returns 1; the copy is intact, was approved, and is the live overlay (R11)
  local dir copy rec csha rsha rap want
  dir=$(hw_approved_dir 2>&1) || { printf '%s\n' "$dir"; return 1; }
  copy=$dir/settings.json rec=$dir/record.json
  [[ -f "$copy" && -r "$copy" ]] || { echo "the approved copy $copy is missing or unreadable"; return 1; }
  [[ -f "$rec" && -r "$rec" ]] || { echo "the approved copy's record $rec is missing or unreadable"; return 1; }
  csha=$(sha256sum < "$copy") || { echo "couldn't hash the approved copy $copy"; return 1; }; csha=${csha%% *}
  rsha=$(jq -er '.copy_sha | select(type == "string")' "$rec" 2>/dev/null) || { echo "the record $rec has no copy_sha"; return 1; }
  rap=$(jq -er '.approval | select(type == "string")' "$rec" 2>/dev/null) || { echo "the record $rec has no approval"; return 1; }
  want=$(st -er '.approved.sha | select(type == "string")' 2>/dev/null) || { echo "the run file has no approval hash"; return 1; }
  [[ "$csha" =~ ^[0-9a-f]{64}$ && "$csha" == "$rsha" ]] || { echo "the approved copy $copy changed: its sha256 isn't the one in $rec"; return 1; }
  [[ -n "$want" && "$rap" == "$want" ]] || { echo "the approval in $rec isn't the run file's approval hash"; return 1; }
  { [[ -f "$OVERLAY" ]] && cmp -s "$OVERLAY" "$copy"; } || { echo "the live overlay $OVERLAY isn't the approved copy $copy"; return 1; }
  # Keyed on the record, which the lead can't write, never on the run file's .pinned (D-2 B).
  local pins=$dir/pinned.json psha sha
  # A pinned_sha that is present but empty or not a hash is a forged record, not "nothing pinned": "none" is only a missing key.
  psha=$(jq -r 'if has("pinned_sha") then (.pinned_sha | if type == "string" and test("^[0-9a-f]{64}$") then . else "bad" end) else "none" end' "$rec" 2>/dev/null) \
    || { echo "the record $rec can't be read for $pins"; return 1; }
  [[ "$psha" != bad ]] || { echo "the record $rec has a pinned_sha that isn't a sha256, so $pins can't be checked"; return 1; }
  if [[ "$psha" == none ]]; then
    [[ ! -e "$pins" && ! -L "$pins" ]] || { echo "$pins is there, but the record $rec names no pinned_sha"; return 1; }
    return 0
  fi
  [[ -f "$pins" && ! -L "$pins" && -r "$pins" ]] || { echo "the pinned locked edits $pins are missing or not a readable regular file"; return 1; }
  sha=$(sha256sum < "$pins") || { echo "couldn't hash $pins"; return 1; }
  [[ "${sha%% *}" == "$psha" ]] || { echo "the pinned locked edits $pins changed: their sha256 isn't the one in $rec"; return 1; }
}
hw_approval_line() {  # R2: when the approval was given, and where; a 0.8.3 approval has no place
  local l; l=$(st -r '"approved " + .approved.at + (if .approved.in_claude_code == null then "" elif .approved.in_claude_code then ", inside Claude Code" else ", in your shell" end)' | hw_clean) || die "can't read the approval from $RUN_JSON"
  say "$l"
}
hw_rule_diff() {  # hw_rule_diff <old copy> <new overlay>: allow rules only, as + and - lines (R7)
  local o n plus minus
  # An old copy that can't be read is what --new-overlay is there to replace, so it only loses the diff.
  o=$(jq -r '.permissions.allow[]?' "$1" 2>/dev/null | LC_ALL=C sort -u)
  n=$(jq -r '.permissions.allow[]?' "$2" | LC_ALL=C sort -u) || die "can't read the allow rules of $2"
  plus=$(LC_ALL=C comm -13 <(printf '%s\n' "$o") <(printf '%s\n' "$n") | sed -e '/^$/d' -e 's/^/+ /') || die "can't compare the allow rules"
  minus=$(LC_ALL=C comm -23 <(printf '%s\n' "$o") <(printf '%s\n' "$n") | sed -e '/^$/d' -e 's/^/- /') || die "can't compare the allow rules"
  # The rules come from the checkout, and the diff is the only place the user sees what was added: no escapes.
  printf '%s\n%s\n' "$plus" "$minus" | hw_clean | sed '/^$/d'
}

# ---- The probe: does a sandbox-excluded command really run outside the sandbox under this overlay? -------------
# The overlay copies excludedCommands because Claude Code was seen dropping them; lint proves the copy, not what
# Claude Code does with it. This asks a real session. The kit names the command (SANDBOX_PROBE_CMD): a cheap excluded
# command whose result depends on where it runs, such as `docker compose ps`, which needs the Docker socket the sandbox
# blocks. One short model call, so only when the overlay excludes it, and the result is kept per overlay.
HW_PROBE_CMD=$(ka_get SANDBOX_PROBE_CMD)
hw_probe_needed() {  # prints the exclusion the probe exercises; fails when there's nothing to probe
  [[ -n "$HW_PROBE_CMD" ]] || return 1
  hw_load_settings
  [[ "$HW_SANDBOX" == true ]] || return 1
  hw_excluded "$HW_PROBE_CMD"
}
hw_overlay_sha() { sha256sum "$OVERLAY" | cut -d' ' -f1; }
hw_probe_read() {  # hw_probe_read <stream.jsonl> → "ok" | "failed\t<output>" | "denied" | "notrun" | "noresult"
  jq -R -s -r --arg c "$HW_PROBE_CMD" '
    [split("\n")[] | fromjson?] as $ev
    | [$ev[] | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use" and .name == "Bash")
       | select(((.input.command // "") | gsub("^\\s+|\\s+$"; "")) == $c and (.input.dangerouslyDisableSandbox // false) == false) | .id] as $ids
    | [$ev[] | select(.type == "user") | .message.content[]? | select(.type == "tool_result") | select(.tool_use_id as $t | $ids | index($t))] as $res
    | [$ev[] | select(.type == "result") | .permission_denials[]? | .tool_use_id // empty] as $denied
    | if ($ids | length) == 0 then "notrun"
      elif any($ids[]; . as $i | $denied | index($i)) then "denied"
      elif ($res | length) == 0 then "noresult"
      else $res[0] | (if (.content | type) == "array" then [.content[]? | .text? // empty] | join(" ") else (.content // "" | tostring) end) as $t
        | if .is_error == true or ($t | test("^\\s*Exit code [1-9]")) then "failed\t\($t | gsub("[\\n\\t]"; " ") | .[0:240])" else "ok" end
      end' "$1"
}
cmd_probe() {  # exit 0: passed or not needed; 1: failed; 2: refused
  hw_run "${1:-}"
  local x out res detail copy="$HW_DIR/probe-settings.json" log="$HW_DIR/probe.jsonl"; local -a pw
  [[ -z "${CLAUDECODE:-}${SANDBOX_RUNTIME:-}" ]] || die "the probe compares a run's sandbox with your own shell, so it can't run inside Claude Code's sandbox. The user runs it: hawthorne probe $RUN"
  [[ -f "$OVERLAY" ]] || die "no overlay at ${OVERLAY#"$MAIN"/}: run hawthorne overlay"
  ( cmd_lint_overlay "$OVERLAY" >/dev/null ) || { ( cmd_lint_overlay "$OVERLAY" ) >&2; die "refused: the overlay doesn't pass lint, so there's nothing to probe."; }
  if ! x=$(hw_probe_needed); then
    say "probe: not needed (the overlay doesn't exclude '$HW_PROBE_CMD' from the sandbox, so there's nothing it would show)"
    return 0
  fi
  read -ra pw <<<"$HW_PROBE_CMD"
  if ! out=$(cd "$MAIN" && timeout 60 "${pw[@]}" 2>&1 </dev/null); then  # no stdin: see kc_claude_login
    say "probe: FAIL. '$HW_PROBE_CMD' fails from your own shell too, so it can't show where a run's commands go: $(tail -n 1 <<<"$out")"
    if [[ "${pw[0]}" == docker ]]; then say "Start Docker (the run's e2e needs it anyway), then: hawthorne probe"
    else say "Make it work from your own shell first, then: hawthorne probe"; fi
    st_update '.probe = {overlay_sha: $s, ok: false, at: $at, detail: ($c + " failed outside the sandbox")}' --arg s "$(hw_overlay_sha)" --arg c "$HW_PROBE_CMD"
    exit 1
  fi
  # A copy with one extra allow rule, so the command runs without asking. Its sandbox block is the overlay's, byte for byte.
  jq --arg c "$HW_PROBE_CMD" '.permissions.allow += ["Bash(\($c))"]' "$OVERLAY" > "$copy" || die "can't write $copy"
  say "probe: running '$HW_PROBE_CMD' in a short headless session under this overlay (excludedCommands $x)..."
  ( cd "$MAIN" && timeout 180 claude -p --permission-mode auto --permission-prompts none --settings "$copy" --output-format stream-json --verbose \
      --model "${HAWTHORNE_PROBE_MODEL:-haiku}" --max-budget-usd 0.5 \
      "This is a one-command check. Use the Bash tool once to run exactly this command, unchanged, with nothing added: $HW_PROBE_CMD
Then reply with only the word done. Don't run anything else." ) </dev/null > "$log" 2>"$HW_DIR/probe.err"
  IFS=$'\t' read -r res detail < <(hw_probe_read "$log")
  rm -f "$copy"
  case "$res" in
    ok)
      st_update '.probe = {overlay_sha: $s, ok: true, at: $at, detail: "ran outside the sandbox"} | note("probe passed: excludedCommands reach the run")' --arg s "$(hw_overlay_sha)"
      say "probe: PASS. '$HW_PROBE_CMD' works under the overlay as it does from your shell, so excludedCommands reach the run." ;;
    failed)
      st_update '.probe = {overlay_sha: $s, ok: false, at: $at, detail: $d}' --arg s "$(hw_overlay_sha)" --arg d "ran in the sandbox: $detail"
      say "probe: FAIL. '$HW_PROBE_CMD' works from your shell but failed under the overlay, so it ran in the sandbox: excludedCommands don't reach the run."
      say "It printed: $detail"
      say "Every excluded command, e2e included, would fail the same way tonight. Don't start this run; the session is in ${log#"$MAIN"/}."
      exit 1 ;;
    *)
      st_update '.probe = {overlay_sha: $s, ok: false, at: $at, detail: $d}' --arg s "$(hw_overlay_sha)" --arg d "inconclusive: $res"
      case "$res" in
        notrun) detail="never ran '$HW_PROBE_CMD' as asked" ;;
        denied) detail="was refused permission to run '$HW_PROBE_CMD' (an ask or deny rule of yours covers it?)" ;;
        *) detail="ran '$HW_PROBE_CMD' but no result came back" ;;
      esac
      say "probe: FAIL, inconclusive. The session $detail, so nothing is known."
      say "See ${log#"$MAIN"/} and ${HW_DIR#"$MAIN"/}/probe.err, then: hawthorne probe"
      exit 1 ;;
  esac
}
hw_check_probe() {  # start and resume: probe once per overlay when it's needed; refuse if it fails
  hw_probe_needed >/dev/null || return 0
  [[ "$(st -r --arg s "$(hw_overlay_sha)" '.probe.overlay_sha == $s and .probe.ok == true')" == true ]] && return 0
  ( cmd_probe "$RUN" ) || die "refused: the sandbox probe failed (above). Nothing was started."
}
