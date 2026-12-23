# shellcheck shell=bash
# shellcheck disable=SC2034  # KA_* and KIT_DIR are read by the scripts that source this
# The adapter contract (ADAPTER.md). A kit describes itself in kit/adapter.conf, which is parsed here and never
# sourced, and may add functions in kit/adapter.sh, which run only in a child bash (ka_call), so nothing a kit
# writes can replace a core function or change the core's own state.
#
# Where the adapter is: $KIT_ADAPTER, else <core>/../kit/adapter.conf. Vendored, a kit holds core/ and kit/ side by
# side, so the same path works in the kit's checkout and where its installer copies it. @KIT@ in a value is the
# directory holding kit/; @CORE@ is the core's own directory.

CORE_HOME=${CORE_HOME:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
CORE_VERSION=""; read -r CORE_VERSION < "$CORE_HOME/VERSION" 2>/dev/null; CORE_VERSION=${CORE_VERSION//[[:space:]]/}; CORE_VERSION=${CORE_VERSION:-unknown}

# KEY|kind|default|what it is. Kinds: s = one value (the last line wins); l = a list, one item a line, and setting
# it replaces the default; a = a list the kit adds to, after the default. A default may name another key as {{KEY}}.
KA_KEYS=(
  "KIT_NAME|s|agent-kit|the kit's name, in messages and kit-info --version"
  "KIT_VERSION|s|0.0.0|the kit's own version"
  "MOAB_STATUS|s|experimental|the multi-night campaign tier (/moab): experimental, or off to refuse it"
  "MOAB_MAX_UNATTENDED_NIGHTS|s|2|nights a campaign may run without a check-in: 1 or 2, and never more than 2"
  "KIT_CREDENTIALS|s||none: the kit's runs need no credentials of their own beyond Claude's login (empty: ask kit_credentials_ok_for)"
  "ENABLE_MARKER|s|.kit/kit.env|a file, relative to a repo (or workspace) root, that turns the kit on there"
  "ENABLE_HINT|s|create {{ENABLE_MARKER}}|what turns the kit on, for errors that end with: ... first"
  "REPO_CONFIG|l|{{ENABLE_MARKER}}|.agent/kit.local.env|per-repo config files, KEY=value, read without sourcing; later wins"
  "SPECS_DIR|s|docs/specs|where specs live, relative to the root (a repo's own SPECS_DIR config wins)"
  "BRANCH_PREFIX|s|ship/|a spec's integration branch is <prefix><slug>"
  "AGENT_PLANNER|s|planner|the subagent that turns a spec into a task plan"
  "AGENT_TEST_WRITER|s|test-writer|the subagent that writes a task's tests first"
  "AGENT_IMPLEMENTER|s|implementer|the subagent that implements one task"
  "AGENT_REVIEWER|s|reviewer|the subagent that reviews a branch"
  "AGENT_VERIFIER|s|verifier|the subagent that assembles the evidence"
  "SKILL_SPEC|s|spec|the skill that writes a spec"
  "SKILL_SHIP|s|overstreet|the skill that runs a spec through the pipeline"
  "SKILL_VERIFY|s|verify|the skill that explains verification"
  "SKILL_ONBOARD|s|onboard|the skill that onboards a repo"
  "SKILL_STATUS|s|kit-status|the core's status skill, installed under this name"
  "WORKSPACE_MODE|s|repo|repo: one git repo; multi-repo-workspace: a directory of git repos"
  "WORKSPACE_REPOS|l|src/*|globs, relative to the workspace root, naming its repos (or define kit_list_repos)"
  "BASE_BRANCH_FALLBACKS|s|main master|branches tried, in order, when BASE_BRANCH and origin/HEAD name no base"
  "VERIFY_CMD|s||the verify command agents run, as they type it (required)"
  "VERIFY_BIN|s|{{VERIFY_CMD}}|the verify command the core runs itself, when that differs from what agents type"
  "VERIFY_FAST_MODE|s|fast|the verify mode for one task"
  "VERIFY_FULL_MODE|s|full|the verify mode for a finished spec"
  "VERIFY_PASS_REGEX|s|VERIFY [a-z0-9]+: PASS|matches a passing summary line"
  "VERIFY_LINE_REGEX|s|VERIFY [a-z0-9]+: (PASS|FAIL)|matches any summary line"
  "VERIFY_STAMP|s||a file the verify command writes on a pass, holding the tree's fingerprint (empty: none)"
  "VERIFY_STAMP_TRUSTED|s||a directory outside every repo where a hook records bare verify passes; the Stop gate trusts only these (empty: off)"
  "PREFLIGHT_VERIFY|s|run|run: preflight runs verify; stamp: inside Claude Code it checks the trusted stamp instead"
  "RISK_REPORT_CMD|s||the command that writes the change (risk) report"
  "RISK_REPORT_FILE|s|.agent/change-report.md|where it writes it"
  "RISK_LEVEL_REGEX|s|^# Change report: ([A-Z]+)|reads the level from the report's first line"
  "VERIFY_STACKS|l||stack modules agent-verify runs: a bare name (a core module) or a path (empty: none, and fast says so)"
  "VERIFY_GRAPHS|l||commands that replace a module's affected-package graph: <stack>, a pipe, then <command>"
  "FORMATTERS|l||modules whose format verb the format hook asks, in order (empty: the hook does nothing)"
  "VERIFY_KIT_MODES|l||kit verify modes: <mode>, a pipe, <path>, then optionally a pipe and user or user,before-config"
  "TEST_EVIDENCE_EXTRA|l||EREs OR-ed onto the default test-evidence pattern"
  "SCAN_RULE_PACKS|a||semgrep rule pack paths, added after the enabled modules' rules"
  "CLIENT_EXPOSED_PREFIXES|a||env var prefixes a browser bundle exposes: flagged when followed by a secret-looking word"
  "VALUE_RULES|a||risky values in added lines: a label, a bar, then an ERE"
  "VALUE_ALLOW|a||strings removed from a line before VALUE_RULES match (documented fake values)"
  "VALUE_EXCLUDE|l||path globs exempt from VALUE_RULES and IDENTIFIER_PATTERNS only"
  "AUDIT_VALUES|s|off|on: audit checks tracked files against VALUE_RULES and IDENTIFIER_PATTERNS"
  "E2E_FRAMEWORK|s||the e2e framework a kit defaults to: playwright, hurl, bats, maestro, or one the kit adds (empty: a repo must choose; slot: e2e)"
  "E2E_FRAMEWORK_DIRS|a|@CORE@/lib/slots/e2e|directories of e2e framework files (<name>.conf), read in order; a later file of the same name replaces an earlier one (slot: e2e)"
  "REVIEW_UNIT|s|PR|PR or CR: what the user opens in the morning"
  "MORNING_ACTIONS_TEMPLATE|s|@CORE@/templates/morning-actions.txt|text for the human, never executed"
  "HANDOFF_TEMPLATE|s||steps the SKILL_SHIP skill's hand-off prints through kit-status handoff (empty: the built-in push steps)"
  "REVIEW_PATHS|l|.agent/review/{branch}.md|where the reviewer writes its verdict ({slug}, {branch})"
  "EVIDENCE_PATHS|l|.agent/evidence/{branch}.md|where the verifier writes the evidence; the first that exists wins"
  "EVIDENCE_DOCUMENTED|s||the evidence path the kit's docs name, when the verifier may write another"
  "TEST_STACK_HINTS|s||the test frameworks and property tools the test-writer's brief names (empty: none; read at render time)"
  "WORKTREE_DEPS_NOTE|s||a note in the implementer's brief on dependencies in a worktree (empty: none; read at render time)"
  "REVIEW_CHECKS|a|authorization gaps (client and server side)|data loss in migrations|injection|secrets in output or logs|cross-package breakage|races|tests that assert implementation details|what the reviewer checks for, after the core's seven (read at render time)"
  "ONBOARD_STEPS_FILE|s||a file of onboarding steps the onboard skill's template includes (empty: none; read at render time)"
  "TOOLS_CHECK_CMD|s||the command the onboard skill's template runs to check the kit's tools (empty: none; read at render time)"
  "AGENT_ISOLATION|s|worktree|worktree, none or caller: where the test-writer and implementer run"
  "SPECS_TRACKED|s|yes|no: specs are personal, read from the main checkout and never committed"
  "USER_LABEL|s|user|the name kit-status writes for the person who answers a decision (letters, digits, . _ -; starts with a letter; at most 32)"
  "CHECK_WORKSPACE_REPOS|s|off|on: kit-status --check also runs its git checks in each repo of a workspace (off or on)"
  "OVERLAY_ALLOW_CANDIDATES|l||a rule body, an example command and why, separated by bars: offered to a run's overlay"
  "OVERLAY_FORBIDDEN|l||a label, a bar, then cmd:<words> or re:<ERE>: added to the core's list, which nothing removes from"
  "OVERLAY_FORBIDDEN_SUMMARY|s||prose for the hawthorne skill: what the kit forbids beyond the core, ending ', '"
  "OVERLAY_STAR_PREFIXES|l||command words: a rule outside the core's may end in ' *' only after one of these prefixes (empty: any)"
  "OVERLAY_RULE_REFUSE|l||an ERE: a rule outside the core's matching it is refused (empty: none)"
  "OVERLAY_ASK_RULES|s|allow|allow or refuse: refuse parks a command the user's ask rules cover, where allow lets the run's gate approve it"
  "PROTECTED_PATHS|l||globs, relative to the root, a run may never write (the core adds its own)"
  "RUN_FOLD_FIXUPS|s|off|on: the lead may fold a run's own fixup! commits with hawthorne fold"
  "WEAKENED_ENV|l||a variable, a bar, what it switches off: a run refuses to start with it set"
  "WEAKENED_FILES|l||a path, a bar, what it unlocks: a run refuses to start while it exists"
  "GUARD_HOOK|a||the kit's PreToolUse Bash guards, each asked about every overlay rule"
  "GUARD_PROD_RULES|a||the kit's production commands, added to the built-in list: a label, a bar, then cmd:<words> or re:<ERE>"
  "GUARD_DESTRUCTIVE_DB|a||the kit's destructive database commands, added to the built-in list: a label, a bar, then cmd:<words> or re:<ERE>"
  "GUARD_LOCAL_DB_HOSTS|a||database hosts counted as local, added to the built-in list"
  "GUARD_SNAPSHOT_RULES|a||the kit's snapshot-rewriting commands, added to the built-in list: a label, a bar, then cmd:<words> or re:<ERE>"
  "PROTECTED_TEST_GLOBS|a||globs of test files the guard protects, added to the built-in list"
  "SANDBOX_PROBE_CMD|s||a sandbox-excluded command whose result shows where it ran (empty: no probe)"
  "NOTIFY_CMD|s||reads one JSON line {message} on stdin and pushes it; content-free"
  "NOTIFY_ACTIONS|s||set (any value, e.g. on) to push the user when Claude needs an action: approval, input, sign-in; also Hawthorne's halftime"
  "FINGERPRINT_EXCLUDE|s|^(\\.agent/|docs/|\\.claude/worktrees/)|\\.md\$|an ERE: paths that aren't source"
  "REQUIRED_TOOLS|a|git jq claude|tools health checks for"
  "INSTALL_HOME|s|~/.local/share/{{KIT_NAME}}|where the installer puts the kit; an earlier install of the same kit there is replaced"
  "INSTALL_BIN|s|~/.local/bin|where the installer links the core's and the kit's commands"
  "INSTALL_LINKS|l||the kit's own commands to link into INSTALL_BIN: a name, a bar, then a path in the kit"
  "INSTALL_RULES|l||the kit's rules files, read between the core's workflow rules and CORE-RULES (empty: none)"
  "INSTALL_SETTINGS|s||a JSON file: the kit's settings layer, over the core's base (empty: none)"
  "INSTALL_SETTINGS_REMOVE|l||settings entries the installer removes: a dotted path, a bar, then the entry"
  "INSTALL_CLAUDE_DIR|s||a directory whose agents/ and skills/ are installed as they are (empty: none)"
  "INSTALL_HOOKS|s||a kit-hooks.json of the kit's own hooks, registered after the core's (empty: none)"
  "INSTALL_CODEX_RULES|s|~/.codex/AGENTS.md|the Codex rules file the installer writes its block into (empty: leave Codex alone)"
  "CHECK_TOOLS|a|git required|jq required|claude required|bwrap required needed for Claude Code's sandbox (Linux only; skipped elsewhere)|gitleaks required secret scanning: agent-verify and the pre-commit hook|semgrep optional agent-verify's code scanner|tools kit-info tools probes: a name, required or optional, then a note; a later line for a name replaces an earlier one"
  "ENABLE_FILES|a|@CORE@/templates/repo/AGENTS.md AGENTS.md|@CORE@/templates/repo/CLAUDE.md CLAUDE.md|files kit-enable writes: a template, then its destination relative to the root"
  "ENABLE_EXCLUDES|a|.agent/|/.claude/worktrees/|lines kit-enable adds to each repo's info/exclude"
  "INSTALL_EXTRA_RULES|l||other tools' rules files the installer writes the shared rules into: a target, a bar, then a header file in the kit (the whole file) or nothing (the kit's block) (empty: none)"
  "ENABLE_CORE_FILES|s|on|off: kit-enable skips the core's AGENTS.md and CLAUDE.md"
  "ENABLE_PRECOMMIT|s|hookspath|gitdir: the pre-commit hook goes in the git directory, and git config isn't changed"
  "PROJECT_NOTES_FILE|s|AGENTS.md|the file /onboard writes project facts into, relative to the root"
  "METRICS_FILE|s|.agent/metrics.csv|one row per shipped spec"
  "PROPOSALS_DIR|s|docs/proposals|where worktree agents leave unfiled proposals"
  "ACTIONS_DIR|s|.agent/actions|where agents write action scripts for the user to run"
  "MIN_DISK_MB|s|1024|health fails below this much free disk"
  "REPO_CONFIG_EDIT|s||the REPO_CONFIG file the core's hints tell users to edit; empty: the first entry"
  "REPO_DECISIONS_FILE|s||the repo decision log, relative to the main checkout; empty: <specs dir>/decisions.md"
  "FORECAST_WORKDAYS|s||the days kit-status forecasts count (mon-fri); empty: every day"
  "SCAN_EXCLUDES_UNTRACKED|l||untracked paths, anchored at each repo's root, excluded from semgrep and audit's working-tree gitleaks scan, never full's commit scan; adapter-only (empty: none)"
  "SECOND_OPINION_NAME|s|Codex|what the reviewer, /decide and /formal-model call the second opinion (read at render time)"
  "SECOND_OPINION_CMD|s|codex review --base <base>|the reviewer's second opinion on committed work: <base>, <repo> (empty: none; read at render time)"
  "SECOND_OPINION_ASK_CMD|s|codex exec --skip-git-repo-check \"<prompt>\"|a second opinion that takes a prompt: <prompt>, <base>, <repo>; the reviewer, /decide and /formal-model (empty: none; read at render time)"
  "TASK_SIZE_NOTE|s|~200 changed lines per task|the planner's and WORKFLOW-RULES' task-size rule, one phrase (required; read at render time)"
)
KA_FUNCTIONS=(kit_health kit_credentials_ok_for kit_list_repos kit_overlay_candidates kit_tool_hint kit_probe_tool kit_install_tool kit_project_name)
KA_FUNCTIONS+=(kit_config_file kit_test_globs)  # 0.4.0
KA_FUNCTIONS+=(kit_isolation)  # 0.5.0
KA_FUNCTIONS+=(kit_review_units)  # 0.9.0

declare -A KA=() KA_KIND=() KA_DEFAULT=() KA_DOC=() KA_FROM=() KA_CACHE=() KA_FILLING=() KA_FNS=()
KA_PROBED=""; KA_SH_FAIL=0; KA_TEXT=""; KA_UNREAD=0
KA_ORDER=(); KA_UNKNOWN=(); KA_BAD=(); KA_FILE=""; KA_SH=""; KIT_DIR=""

ka_unquote() { ka_unquote_to "$1"; printf '%s' "$KA_V"; }
ka_unquote_to() {  # sets KA_V to one value as written after KEY=: "..." or '...' kept whole, else a trailing " # comment" dropped
  local v=$1
  v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
  if [[ "$v" == \"*\" && ${#v} -ge 2 ]]; then v=${v:1:${#v}-2}; v=${v//\\\"/\"}
  elif [[ "$v" == \'*\' && ${#v} -ge 2 ]]; then v=${v:1:${#v}-2}
  else v=${v%%[[:space:]]#*}; v=${v%"${v##*[![:space:]]}"}; fi
  v=${v//@KIT@/"$KIT_DIR"}; v=${v//@CORE@/"$CORE_HOME"}
  KA_V=$v
}

ka_load() {  # reads the defaults, then the adapter; safe to call more than once
  local e key kind def doc f line n=0 v
  KA=(); KA_KIND=(); KA_DEFAULT=(); KA_DOC=(); KA_FROM=(); KA_ORDER=(); KA_UNKNOWN=(); KA_BAD=(); KA_CACHE=(); KA_FNS=(); KA_PROBED=""; KA_SH_FAIL=0; KA_TEXT=""; KA_UNREAD=0
  for e in "${KA_KEYS[@]}"; do
    key=${e%%|*}; e=${e#*|}; kind=${e%%|*}; e=${e#*|}
    # The default may itself hold |, so the description is what follows the last |.
    doc=${e##*|}; def=${e%|*}
    KA_KIND[$key]=$kind; KA_DOC[$key]=$doc; KA_ORDER+=("$key")
    if [[ "$kind" == s ]]; then KA_DEFAULT[$key]=$def; else KA_DEFAULT[$key]=${def//|/$'\n'}; fi
  done
  f=${KIT_ADAPTER:-"$CORE_HOME/../kit/adapter.conf"}
  KA_FILE=""; KA_SH=""; KIT_DIR=""
  if [[ -f "$f" ]]; then
    KA_FILE=$(readlink -f "$f"); KIT_DIR=${KA_FILE%/*}; KIT_DIR=${KIT_DIR%/*}; KIT_DIR=${KIT_DIR:-/}
    [[ -f "${KA_FILE%/*}/adapter.sh" ]] && KA_SH="${KA_FILE%/*}/adapter.sh"
    while IFS= read -r line || [[ -n "$line" ]]; do
      n=$((n + 1))
      [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
      if [[ ! "$line" =~ ^[[:space:]]*([A-Z][A-Z0-9_]*)=(.*)$ ]]; then KA_BAD+=("line $n: $line"); continue; fi
      key=${BASH_REMATCH[1]}; ka_unquote_to "${BASH_REMATCH[2]}"; v=$KA_V
      if [[ -z "${KA_KIND[$key]:-}" ]]; then KA_UNKNOWN+=("$key"); continue; fi
      if [[ "${KA_KIND[$key]}" == s ]]; then KA[$key]=$v
      elif [[ -z "${KA_FROM[$key]:-}" ]]; then KA[$key]=$v
      else KA[$key]+=$'\n'"$v"; fi
      KA_FROM[$key]=adapter
    done < "$KA_FILE"
  fi
  KA_LOADED=1
}

# Hooks call these on every tool call, so they're pure bash and remember each key: no subshell, no sed.
ka__fill() {  # fills KA_CACHE[<KEY>]
  local key=$1 v inner out="" l
  [[ -n "${KA_CACHE[$key]+set}" ]] && return 0
  [[ -n "${KA_KIND[$key]:-}" ]] || { printf 'core: no adapter key %s\n' "$key" >&2; return 2; }
  [[ -z "${KA_FILLING[$key]:-}" ]] || { printf 'core: adapter key %s refers to itself\n' "$key" >&2; return 2; }
  case "${KA_KIND[$key]}" in
    a) v=${KA_DEFAULT[$key]}; [[ -n "${KA_FROM[$key]:-}" ]] && v+=$'\n'"${KA[$key]}" ;;
    *) if [[ -n "${KA_FROM[$key]:-}" ]]; then v=${KA[$key]}; else v=${KA_DEFAULT[$key]}; fi ;;
  esac
  # A default that names another key ({{KEY}}) follows it.
  KA_FILLING[$key]=1
  while [[ "$v" =~ \{\{([A-Z][A-Z0-9_]*)\}\} ]]; do
    inner=${BASH_REMATCH[1]}
    ka__fill "$inner" || { unset 'KA_FILLING[$key]'; return 2; }
    v=${v//"{{$inner}}"/"${KA_CACHE[$inner]}"}
  done
  unset 'KA_FILLING[$key]'
  v=${v//@KIT@/"$KIT_DIR"}; v=${v//@CORE@/"$CORE_HOME"}
  while IFS= read -r l; do [[ "$l" =~ ^[[:space:]]*$ ]] || out+="${out:+$'\n'}$l"; done <<<"$v"
  KA_CACHE[$key]=$out
}
ka_get() {  # ka_get <KEY>: the value, the adapter's or the default; a list comes one item a line
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  ka__fill "$1" || return 2
  [[ -z "${KA_CACHE[$1]}" ]] || printf '%s\n' "${KA_CACHE[$1]}"
}
ka_val() {  # ka_val <var> <KEY>: the same value, into a variable, without a subshell
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  ka__fill "$2" || return 2
  printf -v "$1" '%s' "${KA_CACHE[$2]}"
}
ka_list() { ka_get "$1"; }  # the same thing, named for readability at call sites that loop
ka_source() { if [[ -n "${KA_FROM[$1]:-}" ]]; then echo adapter; else echo default; fi; }

# ka_call <function> [args...]: runs one adapter.sh function in a child bash, in the current directory, with KIT_DIR,
# CORE_HOME and KIT_ROOT exported. Returns 127, without running anything, when the kit doesn't define it, and 99 when
# adapter.sh itself fails to source (a code no kit function is documented to use), so that failure can't read as a
# function's own answer.
#
# When adapter.sh doesn't load (a syntax error, a top-level return or exit, a set -u trip, no KA__LOADED line), the
# probe's EXIT trap still prints the functions defined before the failure, and ka_has reads those names plus
# adapter.sh's text: a name the text defines (`name() {` after any non-identifier character, `function name`, also
# inside eval '...') counts as defined. Text that can't be read counts every name in KA_FUNCTIONS as defined. ka_call
# then returns 99 without sourcing again, so the caller refuses; a name nothing defines stays undefined (R7).
# ka_load_failed says whether adapter.sh failed to load.
#
# The probe and ka_call run adapter.sh through one helper, ka__child, so both get the same environment (KIT_DIR,
# CORE_HOME, KIT_ROOT) and the same shell options (set -uo pipefail, exit 99 on a failed source). A load counts as
# clean only when the probe prints KA__LOADED after its listing, so a kit's own EXIT trap can't hide a failure. After
# a clean source the core clears the EXIT trap only while it is still its own, so a kit's top-level trap still runs.
#
# The call child's EXIT trap while adapter.sh sources (core-0-6-2 D-6, R18): a kit that writes KA__OK and then ends
# the shell there with a non-zero status (an exit, a set -u trip: core-config-trust's D2 and D4) gets the fd 3 verdict
# below: bash puts fd 3 back from its saved copy when the shell leaves the source that way, before the trap runs. When
# fd 3 can't be written (the kit closed that copy) it is 99 by exit code. A fatal error in an EXIT trap ends the trap,
# so nothing after the verdict runs. One that ends it with status 0 gets the verdict too (D5 and S3, core-0-6-2
# D-12 A). After a clean source KA_CALL_BODY puts back the trap a kit function sees, the one 0.4.0 had, while the
# source's trap is still in place: it finds that trap by its text, so the two copies of it change together.
# shellcheck disable=SC2016  # the child bash expands these, not this shell
KA_CHILD_PRE='unset KA__OK; set -uo pipefail; trap "[[ -z \${KA__OK+x}\${KA__OK[*]+x} ]] || { { [[ \$((1/0)) ]]; } 2>&3; builtin exit 99 3>&-; }; [[ -n \${KA__OK:-} ]] || builtin exit 99 3>&-" EXIT; '
KA_PROBE_PRE='unset KA__OK; set -uo pipefail; trap "unset -f builtin; builtin declare -F && builtin echo KA__LISTED; builtin exit 99" EXIT; '
KA_PROBE_BODY="source \"\$1\" >/dev/null 2>&1 || { unset -f builtin; builtin declare -F && builtin echo KA__LISTED; builtin exit 99; }; unset -f builtin; builtin enable echo declare trap exit 2>/dev/null; [[ \"\$(builtin trap -p EXIT)\" != \"trap -- 'unset -f builtin; builtin declare -F && builtin echo KA__LISTED; builtin exit 99' EXIT\" ]] || builtin trap - EXIT; builtin declare -F && builtin echo \"KA__LOADED\${KA__OK+ reserved}\""
# The call's verdict on a reserved KA__OK (set by the kit, or one `KA__OK=1` can't write: a readonly one) doesn't rest
# on an exit code, which a kit's EXIT trap or a builtin() kept alive past the source can rewrite (R18). It is a line on
# fd 3 that ka_call reads: the error text of a fatal arithmetic expansion, which no function or alias can intercept
# and no EXIT trap can undo (a DEBUG trap still can: ADAPTER.md's load-check limits). fd 3 is closed while adapter.sh sources and while the function runs, and restored in between, so neither
# can write it, close it for the core, or keep ka_call waiting on it.
# The trap swap after a clean source runs with fd 3 closed too, since `enable`, `command` and `trap` may be the kit's
# functions. It reads the trap in a subshell (trap re-enabled there only), and sets the function's trap with `command
# trap`, a plain `trap` (when `command` is disabled), or `trap` re-enabled for the swap and disabled again. When all
# fail (a kit that replaces trap and disables command), the source's trap stays: any answer reads as 99 (D-12 A).
# shellcheck disable=SC2016  # the child bash expands these, not this shell
KA_CALL_BODY='source "$1" 3>&- || { unset -f builtin; builtin exit 99; }; '\
'if [[ -z ${KA__OK+x}${KA__OK[*]+x} ]] && ( KA__OK=1 ) 2>/dev/null && KA__OK=1 && [[ ${KA__OK-} == 1 ]] && '\
'{ [[ $(enable trap 2>/dev/null; command trap -p EXIT 2>/dev/null || trap -p EXIT 2>/dev/null) != '\
'"trap -- '\''[[ -z \${KA__OK+x}\${KA__OK[*]+x} ]] || { { [[ \$((1/0)) ]]; } 2>&3; builtin exit 99 3>&-; }; '\
'[[ -n \${KA__OK:-} ]] || builtin exit 99 3>&-'\'' EXIT" ]] '\
'|| command trap -- '\''[[ -n ${KA__OK:-} ]] || builtin exit 99'\'' EXIT 2>/dev/null '\
'|| trap -- '\''[[ -n ${KA__OK:-} ]] || builtin exit 99'\'' EXIT 2>/dev/null '\
'|| { enable trap 2>/dev/null && trap -- '\''[[ -n ${KA__OK:-} ]] || builtin exit 99'\'' EXIT; enable -n trap; } 2>/dev/null '\
'|| [[ 1 ]]; } 3>&-; '\
'then "${@:2}" 3>&-; else { [[ $((1/0)) ]]; } 2>&3; unset -f builtin; builtin exit 99; fi'
ka__child() {  # ka__child <script> [args...]: bash -c <script> _ args, with ka_call's environment
  KIT_DIR="$KIT_DIR" CORE_HOME="$CORE_HOME" KIT_ROOT="${MAIN:-${KIT_ROOT:-$PWD}}" bash -c "$@"
}
ka__probe() {  # one child bash, once a load: sources adapter.sh and lists the functions it defines
  local out rc l ok=0 listed=0
  KA_PROBED=1; KA_SH_FAIL=0; KA_FNS=(); KA_UNREAD=0; KA_RES=0
  [[ -n "$KA_SH" ]] || return 0
  out=$(ka__child "$KA_PROBE_PRE$KA_PROBE_BODY" _ "$KA_SH" 2>/dev/null); rc=$?
  while IFS= read -r l; do
    [[ "$l" == KA__LOADED ]] && ok=1
    [[ "$l" == "KA__LOADED reserved" ]] && ok=1 KA_RES=1
    [[ "$l" == KA__LISTED ]] && listed=1
    [[ "$l" =~ ^declare\ -f[a-z]*\ (.+)$ ]] && KA_FNS[${BASH_REMATCH[1]}]=1
  done <<<"$out"
  (( rc == 0 && ok )) && return 0
  KA_SH_FAIL=1
  if [[ -r "$KA_SH" ]]; then KA_TEXT=$(<"$KA_SH"); else KA_TEXT=""; KA_UNREAD=1; fi
  (( listed )) || KA_UNREAD=1
  return 0
}
ka__text_defines() {  # ka__text_defines <name>: adapter.sh's text defines it as a function, in either spelling
  local n=$1 re
  [[ "$n" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || return 1
  re='(^|[^[:alnum:]_])'"$n"'[[:space:]]*\([[:space:]]*\)|function[[:space:]]+'"$n"'([^[:alnum:]_]|$)'
  [[ "$KA_TEXT" =~ $re ]]
}
ka_load_failed() {  # true when adapter.sh exists and failed to load (cached, like every other answer)
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  [[ -n "${KA_PROBED:-}" ]] || ka__probe
  [[ "$KA_SH_FAIL" == 1 ]]
}
ka_has() {
  local f
  [[ -n "${KA_LOADED:-}" ]] || ka_load
  [[ -n "$KA_SH" ]] || return 1
  [[ -n "${KA_PROBED:-}" ]] || ka__probe
  [[ -n "${KA_FNS[$1]+set}" ]] && return 0
  [[ "$KA_SH_FAIL" == 1 ]] || return 1
  ka__text_defines "$1" && return 0
  if (( KA_UNREAD )); then for f in "${KA_FUNCTIONS[@]}"; do [[ "$f" != "$1" ]] || return 0; done; fi
  return 1
}
ka_call() {  # anything on the child's fd 3 is KA_CALL_BODY's refusal: 99, whatever the exit code says
  local fn=$1 v="" rc=99; shift
  ka_has "$fn" || return 127
  [[ "$KA_SH_FAIL" != 1 && "${KA_RES:-0}" != 1 ]] || return 99
  { v=$(ka__child "$KA_CHILD_PRE$KA_CALL_BODY" _ "$KA_SH" "$fn" "$@" 3>&1 1>&4 4>&-); rc=$?; } 4>&1
  [[ -z "$v" ]] || return 99
  return "$rc"
}

ka_kit_name() { ka_get KIT_NAME; }

# Loaded once, here, so that values read in $(...) subshells come from the parent and aren't parsed again.
ka_load
