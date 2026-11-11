#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold the adapter.sh bodies and literal $(...)
# kit-info: every adapter key and its default, how adapter.conf is parsed (never sourced), adapter.sh run in a child,
# health's output, credentials, workspace repos and template rendering. Synthetic data only.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# ---- Defaults: no adapter at all ----------------------------------------------------------------------
defaults=$(sed 's/[[:space:]]*$//' <<EOF
KIT_NAME	agent-kit
KIT_VERSION	0.0.0
MOAB_STATUS	experimental
MOAB_MAX_UNATTENDED_NIGHTS	2
KIT_CREDENTIALS
ENABLE_MARKER	.kit/kit.env
ENABLE_HINT	create .kit/kit.env
REPO_CONFIG	.kit/kit.env ;; .agent/kit.local.env
SPECS_DIR	docs/specs
BRANCH_PREFIX	ship/
AGENT_PLANNER	planner
AGENT_TEST_WRITER	test-writer
AGENT_IMPLEMENTER	implementer
AGENT_REVIEWER	reviewer
AGENT_VERIFIER	verifier
SKILL_SPEC	spec
SKILL_SHIP	ship
SKILL_VERIFY	verify
SKILL_ONBOARD	onboard
SKILL_STATUS	status
WORKSPACE_MODE	repo
WORKSPACE_REPOS	src/*
VERIFY_CMD
VERIFY_BIN
VERIFY_FAST_MODE	fast
VERIFY_FULL_MODE	full
VERIFY_PASS_REGEX	VERIFY [a-z0-9]+: PASS
VERIFY_LINE_REGEX	VERIFY [a-z0-9]+: (PASS|FAIL)
VERIFY_STAMP
RISK_REPORT_CMD
RISK_REPORT_FILE	.agent/change-report.md
RISK_LEVEL_REGEX	^# Change report: ([A-Z]+)
REVIEW_UNIT	PR
MORNING_ACTIONS_TEMPLATE	$CORE/templates/morning-actions.txt
REVIEW_PATHS	.agent/review/{branch}.md
EVIDENCE_PATHS	.agent/evidence/{branch}.md
EVIDENCE_DOCUMENTED
OVERLAY_ALLOW_CANDIDATES
OVERLAY_FORBIDDEN
OVERLAY_FORBIDDEN_SUMMARY
PROTECTED_PATHS
WEAKENED_ENV
WEAKENED_FILES
GUARD_HOOK
SANDBOX_PROBE_CMD
NOTIFY_CMD
FINGERPRINT_EXCLUDE	^(\\.agent/|docs/|\\.claude/worktrees/)|\\.md\$
REQUIRED_TOOLS	git jq claude
METRICS_FILE	.agent/metrics.csv
PROPOSALS_DIR	docs/proposals
MIN_DISK_MB	1024
EOF
)
export KIT_ADAPTER="$WORK/none/adapter.conf"
got=$(kit-info --json | jq -r '.keys | to_entries[] | "\(.key)\t\(.value | if type == "array" then join(" ;; ") else . end)"' | sed 's/[[:space:]]*$//')
eq "every key has its documented default, and no key is missing or extra" "$got" "$defaults"
while IFS=$'\t' read -r k v; do
  run kit-info get "$k"; eq "get $k is its default" "$(paste -sd'\t' <<<"$out" | sed 's/\t/ ;; /g; s/[[:space:]]*$//')" "$v"
done <<<"$defaults"
run kit-info get NOSUCHKEY; code "an unknown key is refused" 2
run kit-info --version; has "the core's version" "^agent-kit-core $(cat "$CORE/VERSION")$"; has "and the kit's" '^agent-kit 0\.0\.0$'
run kit-info; has "the table says it's core defaults" 'Adapter: none, core defaults only'; has "the table marks defaults" '^KIT_NAME +default +agent-kit'
has "functions are listed as not defined" 'kit_credentials_ok_for\(\) +- +not defined'
cd "$WORK" || exit 2
run kit-info health --no-verify; code "health fails with no VERIFY_CMD" 1
has "says there's no adapter" '^WARN adapter no adapter found'; has "names the missing key" '^FAIL adapter VERIFY_CMD'
run kit-info credentials 8; code "no credential check is UNKNOWN, exit 3" 3; has "and says so" '^UNKNOWN '

# ---- A kit that sets every key --------------------------------------------------------------------------
K="$WORK/kit"; mkdir -p "$K/kit" "$K/tpl" "$K/hooks"; export KIT_ADAPTER="$K/kit/adapter.conf"
printf '#!/usr/bin/env bash\nexit 0\n' > "$K/hooks/guard.sh"; chmod +x "$K/hooks/guard.sh"  # the GUARD_HOOK the fixture names
printf 'git switch {{SHIP}}\n' > "$K/tpl/actions.txt"
cat > "$KIT_ADAPTER" <<'EOF'
# A comment, then every key.
KIT_NAME=demo-kit
KIT_VERSION="1.2.3"
MOAB_STATUS=off
MOAB_MAX_UNATTENDED_NIGHTS=1
ENABLE_MARKER=.demo/on
ENABLE_HINT='run demo-enable first'
REPO_CONFIG=.demo/on
REPO_CONFIG=.agent/demo.local
SPECS_DIR=specs   # a trailing comment
BRANCH_PREFIX=stage/
AGENT_PLANNER=demo-planner
AGENT_TEST_WRITER=demo-test-writer
AGENT_IMPLEMENTER=demo-implementer
AGENT_REVIEWER=demo-reviewer
AGENT_VERIFIER=demo-verifier
SKILL_SPEC=demo-spec
SKILL_SHIP=demo-ship
SKILL_VERIFY=demo-verify
SKILL_ONBOARD=demo-onboard
SKILL_STATUS=demo-status
WORKSPACE_MODE=repo
WORKSPACE_REPOS=pkgs/*
WORKSPACE_REPOS=extra/*
VERIFY_CMD=demo-verify
VERIFY_BIN=@KIT@/bin/demo-verify
VERIFY_FAST_MODE=quick
VERIFY_FULL_MODE=everything
VERIFY_PASS_REGEX=^OK
VERIFY_LINE_REGEX=^(OK|NO)
VERIFY_STAMP=.agent/demo-stamp
RISK_REPORT_CMD=demo-verify risk
RISK_REPORT_FILE=.agent/risk.md
RISK_LEVEL_REGEX=^Risk: ([A-Z]+)
REVIEW_UNIT=CR
MORNING_ACTIONS_TEMPLATE=@KIT@/tpl/actions.txt
REVIEW_PATHS=.agent/r/{slug}.md
EVIDENCE_PATHS=.agent/e/{slug}.md
EVIDENCE_PATHS=.agent/e2/{slug}.md
EVIDENCE_DOCUMENTED=.agent/e2/{slug}.md
OVERLAY_ALLOW_CANDIDATES=demo-metrics log *|demo-metrics log x|metrics
OVERLAY_FORBIDDEN=releasing a widget|cmd:widget release
OVERLAY_FORBIDDEN=touching the vault|re:(^|[[:space:]])vault[[:space:]]+write
OVERLAY_FORBIDDEN_SUMMARY=widget releases,
PROTECTED_PATHS=.demo/*
WEAKENED_ENV=DEMO_SKIP|skips the demo gate
WEAKENED_FILES=.agent/demo-unlock|unlocks the demo tests
GUARD_HOOK=@KIT@/hooks/guard.sh
SANDBOX_PROBE_CMD=demo probe
NOTIFY_CMD=demo-notify
FINGERPRINT_EXCLUDE=^(\.agent/|notes/)
REQUIRED_TOOLS=git
METRICS_FILE=.agent/demo-metrics.csv
PROPOSALS_DIR=notes/proposals
MIN_DISK_MB=1
EOF
expect=$(sed 's/[[:space:]]*$//' <<EOF
KIT_NAME	demo-kit
KIT_VERSION	1.2.3
MOAB_STATUS	off
MOAB_MAX_UNATTENDED_NIGHTS	1
KIT_CREDENTIALS
ENABLE_MARKER	.demo/on
ENABLE_HINT	run demo-enable first
REPO_CONFIG	.demo/on ;; .agent/demo.local
SPECS_DIR	specs
BRANCH_PREFIX	stage/
AGENT_PLANNER	demo-planner
AGENT_TEST_WRITER	demo-test-writer
AGENT_IMPLEMENTER	demo-implementer
AGENT_REVIEWER	demo-reviewer
AGENT_VERIFIER	demo-verifier
SKILL_SPEC	demo-spec
SKILL_SHIP	demo-ship
SKILL_VERIFY	demo-verify
SKILL_ONBOARD	demo-onboard
SKILL_STATUS	demo-status
WORKSPACE_MODE	repo
WORKSPACE_REPOS	pkgs/* ;; extra/*
VERIFY_CMD	demo-verify
VERIFY_BIN	$K/bin/demo-verify
VERIFY_FAST_MODE	quick
VERIFY_FULL_MODE	everything
VERIFY_PASS_REGEX	^OK
VERIFY_LINE_REGEX	^(OK|NO)
VERIFY_STAMP	.agent/demo-stamp
RISK_REPORT_CMD	demo-verify risk
RISK_REPORT_FILE	.agent/risk.md
RISK_LEVEL_REGEX	^Risk: ([A-Z]+)
REVIEW_UNIT	CR
MORNING_ACTIONS_TEMPLATE	$K/tpl/actions.txt
REVIEW_PATHS	.agent/r/{slug}.md
EVIDENCE_PATHS	.agent/e/{slug}.md ;; .agent/e2/{slug}.md
EVIDENCE_DOCUMENTED	.agent/e2/{slug}.md
OVERLAY_ALLOW_CANDIDATES	demo-metrics log *|demo-metrics log x|metrics
OVERLAY_FORBIDDEN	releasing a widget|cmd:widget release ;; touching the vault|re:(^|[[:space:]])vault[[:space:]]+write
OVERLAY_FORBIDDEN_SUMMARY	widget releases,
PROTECTED_PATHS	.demo/*
WEAKENED_ENV	DEMO_SKIP|skips the demo gate
WEAKENED_FILES	.agent/demo-unlock|unlocks the demo tests
GUARD_HOOK	$K/hooks/guard.sh
SANDBOX_PROBE_CMD	demo probe
NOTIFY_CMD	demo-notify
FINGERPRINT_EXCLUDE	^(\\.agent/|notes/)
REQUIRED_TOOLS	git jq claude ;; git
METRICS_FILE	.agent/demo-metrics.csv
PROPOSALS_DIR	notes/proposals
MIN_DISK_MB	1
EOF
)
got=$(kit-info --json | jq -r '.keys | to_entries[] | "\(.key)\t\(.value | if type == "array" then join(" ;; ") else . end)"' | sed 's/[[:space:]]*$//')
eq "every key the kit sets is read: quoted, commented, @KIT@ filled in, lists repeated, REQUIRED_TOOLS added to" "$got" "$expect"
run kit-info --version; has "the kit's name and version" '^demo-kit 1\.2\.3$'
run kit-info; has "the table names the adapter" "Adapter: $KIT_ADAPTER"; has "and marks what the kit set" '^BRANCH_PREFIX +adapter +stage/'

# Parsed, never sourced: nothing in a value runs, and a bad line or unknown key is reported, not fatal.
cat >> "$KIT_ADAPTER" <<'EOF'
KIT_VERSION=$(touch "$WORK/ran-a-subshell")`touch /tmp/never`
NOT A KEY VALUE LINE
NOSUCH_KEY=1
EOF
run kit-info get KIT_VERSION; eq "a command in a value is kept as text" "$out" '$(touch "$WORK/ran-a-subshell")`touch /tmp/never`'
[[ ! -e "$WORK/ran-a-subshell" ]] && ok || bad "a value's command substitution ran"
run kit-info health --no-verify; has "a bad line is a FAIL, with its number" '^FAIL adapter not KEY=value, line [0-9]+: NOT A KEY VALUE LINE'
has "an unknown key is a WARN" '^WARN adapter unknown key NOSUCH_KEY'
has "a missing template is a FAIL" '^PASS|^FAIL|^WARN'
head -n -3 "$KIT_ADAPTER" > "$WORK/a" && mv "$WORK/a" "$KIT_ADAPTER"
run kit-info health --no-verify; hasnt "a well-formed adapter has no adapter FAILs" '^FAIL adapter'
printf 'OVERLAY_FORBIDDEN=no prefix here\n' >> "$KIT_ADAPTER"
run kit-info health --no-verify; has "a forbidden entry without cmd: or re: is a FAIL" '^FAIL adapter OVERLAY_FORBIDDEN entry'
head -n -1 "$KIT_ADAPTER" > "$WORK/a" && mv "$WORK/a" "$KIT_ADAPTER"
for bad in 'MOAB_STATUS=maybe' 'MOAB_MAX_UNATTENDED_NIGHTS=3' 'KIT_CREDENTIALS=some'; do
  printf '%s\n' "$bad" >> "$KIT_ADAPTER"
  run kit-info health --no-verify; has "health FAILs $bad" "^FAIL adapter ${bad%%=*}"
  head -n -1 "$KIT_ADAPTER" > "$WORK/a" && mv "$WORK/a" "$KIT_ADAPTER"
done
run kit-info credentials 8; code "no function and no statement: UNKNOWN" 3
printf 'KIT_CREDENTIALS=none\n' >> "$KIT_ADAPTER"
run kit-info credentials 8; code "KIT_CREDENTIALS=none with no function: OK" 0; has "saying so" '^OK the kit declares no credentials of its own'
head -n -1 "$KIT_ADAPTER" > "$WORK/a" && mv "$WORK/a" "$KIT_ADAPTER"

# ---- adapter.sh: functions in a child bash -----------------------------------------------------------------
cat > "$K/kit/adapter.sh" <<'EOF'
# The kit's functions. These redefinitions must not reach the core.
ka_get() { echo HIJACKED; }
die() { echo HIJACKED; }
kit_health() {
  echo "PASS widgets the widget service answers"
  echo "WARN cache cold"
  echo "this line is not in the format"
  [[ -n "${KIT_ROOT:-}" && -n "${KIT_DIR:-}" && -n "${CORE_HOME:-}" ]] && echo "PASS env KIT_ROOT KIT_DIR CORE_HOME are set"
}
kit_credentials_ok_for() {
  local left; left=$(cat "$KIT_DIR/hours-left" 2>/dev/null || echo 0)
  if (( left >= $1 )); then echo "token has ${left}h left"; return 0; fi
  echo "token has ${left}h left, needs $1h"; return 1
}
EOF
run kit-info get KIT_NAME; eq "an adapter.sh can't replace a core function" "$out" demo-kit
run kit-info; has "defined functions are listed" 'kit_health\(\) +adapter +defined'; has "undefined ones too" 'kit_list_repos\(\) +- +not defined'
run kit-info health --no-verify
has "the kit's PASS lines pass through" '^PASS widgets the widget service answers'
has "and its WARN lines" '^WARN cache cold'
has "a line in another shape becomes a WARN" '^WARN kit_health not PASS/WARN/FAIL'
has "the function sees KIT_ROOT, KIT_DIR, CORE_HOME" '^PASS env KIT_ROOT KIT_DIR CORE_HOME'
hasnt "no HIJACKED anywhere" HIJACKED
echo 12 > "$K/hours-left"
run kit-info credentials 8; code "enough hours: exit 0" 0; has "OK, with the kit's reason" '^OK token has 12h left'
run kit-info credentials 20; code "too few hours: exit 1" 1; has "EXPIRED, with the kit's reason" '^EXPIRED token has 12h left, needs 20h'
run kit-info health --no-verify --hours 20; code "health fails on credentials that won't last" 1; has "as a FAIL credentials line" '^FAIL credentials EXPIRED'
run kit-info health --no-verify --hours 8; has "and passes when they will" '^PASS credentials OK'
run kit-info credentials soon; code "hours must be a number" 2
printf 'kit_health() { echo "PASS one fine"; return 4; }\n' > "$K/kit/adapter.sh"
run kit-info health --no-verify; has "a kit_health that exits nonzero is a FAIL" '^FAIL kit_health exited 4'

# ---- Health in a repo ---------------------------------------------------------------------------------------
rm -f "$K/kit/adapter.sh"; mkdir -p "$K/bin"
printf '#!/usr/bin/env bash\n[[ -f .agent/break ]] && { echo "NO it broke"; exit 1; }\necho "OK mode $1"\n' > "$K/bin/demo-verify"; chmod +x "$K/bin/demo-verify"
R="$WORK/repo"; new_git "$R"; mkdir -p "$R/.demo"; touch "$R/.demo/on"; printf '.agent/\n' > "$R/.gitignore"; git -C "$R" add -A; git -C "$R" commit -qm on
cd "$R" || exit 2
run kit-info root; eq "root is the repo" "$out" "$R"
run kit-info health; code "a clean repo on its base passes" 0
has "base exists" '^PASS base repo: main exists'; has "tree clean" '^PASS tree repo: clean'; has "disk read" '^PASS disk [0-9]+ MB free'
has "verify ran on the base, in the fast mode" '^PASS verify on the base: OK mode quick'; has "required tools" '^PASS tool git'
mkdir -p .agent; touch .agent/break; run kit-info health; code "verify failing on the base fails health" 1; has "with its line" '^FAIL verify fails on the base: NO it broke'; rm -f .agent/break
echo dirt > dirt.txt; run kit-info health; code "a dirty tree fails" 1; has "names the file" '^FAIL tree repo: not clean: .*dirt\.txt'; has "and verify isn't run" '^WARN verify not run'; rm -f dirt.txt
printf 'BASE_BRANCH=trunk\n' > .agent/demo.local; run kit-info health --no-verify; has "a missing base is a FAIL that says where to set it" '^FAIL base repo: base branch trunk doesn.t exist \(set BASE_BRANCH in \.demo/on\)'; rm -f .agent/demo.local
sed -i 's/^MIN_DISK_MB=1$/MIN_DISK_MB=999999999/' "$KIT_ADAPTER"; run kit-info health --no-verify; has "too little disk is a FAIL" '^FAIL disk [0-9]+ MB free, under 999999999 MB'; sed -i 's/^MIN_DISK_MB=999999999$/MIN_DISK_MB=1/' "$KIT_ADAPTER"
printf 'REQUIRED_TOOLS=no-such-tool-here\n' >> "$KIT_ADAPTER"; run kit-info health --no-verify; has "a missing tool is a FAIL" '^FAIL tool no-such-tool-here'; head -n -1 "$KIT_ADAPTER" > "$WORK/a" && mv "$WORK/a" "$KIT_ADAPTER"
cd "$WORK" || exit 2; run kit-info root; code "outside the repo there's no root" 2

# ---- A multi-repo workspace -------------------------------------------------------------------------------
sed -i 's/^WORKSPACE_MODE=repo$/WORKSPACE_MODE=multi-repo-workspace/' "$KIT_ADAPTER"
W="$WORK/ws"; mkdir -p "$W/.demo" "$W/pkgs" "$W/extra"; touch "$W/.demo/on"
new_git "$W/pkgs/alpha"; new_git "$W/pkgs/beta" master; new_git "$W/extra/gamma"; mkdir -p "$W/pkgs/not-a-repo"
cd "$W/pkgs/alpha" || exit 2
run kit-info root; eq "from inside a repo, the root is the workspace" "$out" "$W"
run kit-info repos; eq "the repos come from the globs, in order, and skip non-repos" "$out" "$W/pkgs/alpha"$'\n'"$W/pkgs/beta"$'\n'"$W/extra/gamma"
run kit-info health --no-verify; has "each repo's base is checked, by its own default" '^PASS base pkgs/beta: master exists'; has "each repo's tree" '^PASS tree extra/gamma: clean'
printf 'kit_list_repos() { echo pkgs/beta; echo "%s/extra/gamma"; echo nowhere; }\n' "$W" > "$K/kit/adapter.sh"
run kit-info repos; eq "kit_list_repos replaces the globs, relative or absolute, and drops what isn't a repo" "$out" "$W/pkgs/beta"$'\n'"$W/extra/gamma"
rm -f "$K/kit/adapter.sh"
sed -i 's/^WORKSPACE_MODE=multi-repo-workspace$/WORKSPACE_MODE=sideways/' "$KIT_ADAPTER"
run kit-info health --no-verify; has "an unknown WORKSPACE_MODE is a FAIL" '^FAIL adapter WORKSPACE_MODE must be'
sed -i 's/^WORKSPACE_MODE=sideways$/WORKSPACE_MODE=repo/' "$KIT_ADAPTER"

# ---- render -----------------------------------------------------------------------------------------------
cat > "$WORK/t.md" <<'EOF'
name: {{SKILL_STATUS}}
Run /{{SKILL_SHIP}} with {{AGENT_PLANNER}} and {{VERIFY_CMD}} {{VERIFY_FAST_MODE}}.
{{?SANDBOX_PROBE_CMD}}The probe runs {{SANDBOX_PROBE_CMD}}.
{{!SANDBOX_PROBE_CMD}}There is no probe.
{{?NOTIFY_CMD}}{{!NOTIFY_CMD}}only one marker counts, so this stays with its second marker as text
Core {{CORE_VERSION}}; lists join: {{EVIDENCE_PATHS}}
EOF
cd "$WORK" || exit 2
run kit-info render "$WORK/t.md"; code "render works" 0
eq "keys are filled, {{?}} keeps a set key's line, {{!}} drops it" "$out" "name: demo-status
Run /demo-ship with demo-planner and demo-verify quick.
The probe runs demo probe.
{{!NOTIFY_CMD}}only one marker counts, so this stays with its second marker as text
Core $(cat "$CORE/VERSION"); lists join: .agent/e/{slug}.md, .agent/e2/{slug}.md"
sed -i '/^SANDBOX_PROBE_CMD=/d' "$KIT_ADAPTER"
run kit-info render "$WORK/t.md"; has "an unset key keeps the {{!}} line" '^There is no probe\.$'; hasnt "and drops the {{?}} one" 'The probe runs'
run kit-info render "$WORK/t.md" "$WORK/out.md"; [[ "$(head -n1 "$WORK/out.md")" == "name: demo-status" ]] && ok || bad "render writes to a file"
printf 'Hello {{NO_SUCH_KEY}}\n' > "$WORK/typo.md"; run kit-info render "$WORK/typo.md"; code "an unknown key in a template is an error" 2; has "naming it" 'NO_SUCH_KEY'

finish
