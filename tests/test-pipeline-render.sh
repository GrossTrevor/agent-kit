#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold child-bash bodies and literal {{KEY}}s
# core-pipeline T2 (R21, R23, R29): the four derived render values. `kit-info render` fills {{REVIEW_PATH}} and
# {{EVIDENCE_PATH}} with the first item of REVIEW_PATHS and EVIDENCE_PATHS, and {{DENY_COMMANDS_FILE}} and
# {{ALLOW_COMMANDS_FILE}} with deny-commands and allow-commands beside ENABLE_MARKER (just the name when the marker
# has no directory), the same directory kit_config_dir gives the shell guard. None of the four is an adapter key: an
# adapter.conf line naming one is an unknown key to `kit-info health`, and the render still prints the derived value.
# Every other unregistered key still fails the render with exit 2 and is named (R29), so the name check widens by
# exactly these four. ADAPTER.md's "Skills and rules" names them. Synthetic data only. Needs no git history.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or a derived value.
unset REVIEW_PATHS EVIDENCE_PATHS ENABLE_MARKER WORKSPACE_MODE \
  REVIEW_PATH EVIDENCE_PATH DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE

DERIVED=(REVIEW_PATH EVIDENCE_PATH DENY_COMMANDS_FILE ALLOW_COMMANDS_FILE)
WEB="$CORE/tests/mocks/web/kit/adapter.conf"
WS="$CORE/tests/mocks/workspace/kit/adapter.conf"
mkdir -p "$WORK/scratch" "$WORK/tpl"
cd "$WORK/scratch" || exit 2

# render_with <adapter> <template>: kit-info render to stdout, with that adapter
render_with() { KIT_ADAPTER="$1" kit-info render "$2"; }
# scratch_adapter <name> <line>...: a minimal adapter.conf of its own, under $WORK/<name>/kit/; prints its path
scratch_adapter() {
  local name=$1 f; shift
  mkdir -p "$WORK/$name/kit" || exit 2
  f="$WORK/$name/kit/adapter.conf"
  printf '# A scratch kit for core-pipeline T2. Synthetic.\nKIT_NAME=scratch-%s\nKIT_VERSION=0.0.1\n' "$name" > "$f"
  if (( $# )); then printf '%s\n' "$@" >> "$f"; fi
  printf '%s\n' "$f"
}
# A child bash with the core's libraries sourced against <adapter>; it runs <body> with the remaining arguments.
lib_bash() {  # lib_bash <adapter> <body> [args...]
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail
    . "$CORE_DIR/lib/adapter.sh" && . "$CORE_DIR/lib/common.sh" && . "$CORE_DIR/lib/kit-common.sh" || exit 99
    '"$body" _ "$@"
}
export CORE_DIR="$CORE"

# The template every value case renders: one line a value, labelled, so a line can't stand in for another.
ALL="$WORK/tpl/all.md"
printf '%s\n' 'review={{REVIEW_PATH}}' 'evidence={{EVIDENCE_PATH}}' 'deny={{DENY_COMMANDS_FILE}}' \
  'allow={{ALLOW_COMMANDS_FILE}}' > "$ALL"
# expect_all <label> <adapter> <review> <evidence> <deny> <allow>
expect_all() {
  local label=$1 a=$2
  run render_with "$a" "$ALL"
  code "$label: kit-info render with the four derived values exits 0" 0
  eq "$label: the four render to these values, and nothing else is printed" "$out" \
    "$(printf 'review=%s\nevidence=%s\ndeny=%s\nallow=%s' "$3" "$4" "$5" "$6")"
  hasnt "$label: no {{ is left" '\{\{'
}

# ---- The mocks: the values they hold today ------------------------------------------------------------------------
# The web mock leaves REVIEW_PATHS at its default and sets EVIDENCE_PATHS=.agent/evidence/{branch}.md; its marker is
# .kit/mock.conf. The workspace mock sets neither list; its marker is .wskit/kit.conf.
export KIT_ADAPTER="$WEB"
run kit-info get REVIEW_PATHS; eq "the web mock's first REVIEW_PATHS item (what this test pins)" "$(head -n 1 <<<"$out")" '.agent/review/{branch}.md'
run kit-info get EVIDENCE_PATHS; eq "the web mock's first EVIDENCE_PATHS item (what this test pins)" "$(head -n 1 <<<"$out")" '.agent/evidence/{branch}.md'
run kit-info get ENABLE_MARKER; eq "the web mock's ENABLE_MARKER (what this test pins)" "$out" '.kit/mock.conf'
export KIT_ADAPTER="$WS"
run kit-info get ENABLE_MARKER; eq "the workspace mock's ENABLE_MARKER (what this test pins)" "$out" '.wskit/kit.conf'
unset KIT_ADAPTER

expect_all "web mock" "$WEB" '.agent/review/{branch}.md' '.agent/evidence/{branch}.md' '.kit/deny-commands' '.kit/allow-commands'
expect_all "workspace mock" "$WS" '.agent/review/{branch}.md' '.agent/evidence/{branch}.md' '.wskit/deny-commands' '.wskit/allow-commands'

# A derived value used twice on a line, and beside a registered key, fills every place.
MIX="$WORK/tpl/mix.md"
printf '%s\n' 'Write {{REVIEW_PATH}} then {{EVIDENCE_PATH}}; the marker {{ENABLE_MARKER}} sits beside {{DENY_COMMANDS_FILE}}, not {{REVIEW_PATH}}.' > "$MIX"
run render_with "$WEB" "$MIX"; code "web mock: a line mixing derived and registered keys renders" 0
eq "web mock: every {{…}} on a mixed line is filled" "$out" \
  'Write .agent/review/{branch}.md then .agent/evidence/{branch}.md; the marker .kit/mock.conf sits beside .kit/deny-commands, not .agent/review/{branch}.md.'

# ---- Two REVIEW_PATHS and two EVIDENCE_PATHS lines: the first of each ---------------------------------------------
TWO=$(scratch_adapter two \
  'REVIEW_PATHS=.agent/first-review/{slug}-{branch}.md' 'REVIEW_PATHS=reviews/second/{branch}.md' \
  'EVIDENCE_PATHS=out/first-evidence/{branch}.md' 'EVIDENCE_PATHS=.agent/second-evidence/{branch}.md')
run lib_bash "$TWO" 'ka_get REVIEW_PATHS; ka_get EVIDENCE_PATHS'
eq "the scratch adapter's two lists read back in order (the setup)" "$out" \
  "$(printf '%s\n' '.agent/first-review/{slug}-{branch}.md' 'reviews/second/{branch}.md' 'out/first-evidence/{branch}.md' '.agent/second-evidence/{branch}.md')"
# No ENABLE_MARKER line: the core's default marker is .kit/kit.env, so the policy files sit in .kit/.
expect_all "two of each list" "$TWO" '.agent/first-review/{slug}-{branch}.md' 'out/first-evidence/{branch}.md' \
  '.kit/deny-commands' '.kit/allow-commands'

# ---- A marker with no directory: just the file names ----------------------------------------------------------------
BARE=$(scratch_adapter bare 'ENABLE_MARKER=kit.on')
expect_all "ENABLE_MARKER=kit.on" "$BARE" '.agent/review/{branch}.md' '.agent/evidence/{branch}.md' 'deny-commands' 'allow-commands'

# ---- {{?…}} and {{!…}} on the derived values ------------------------------------------------------------------------
COND="$WORK/tpl/cond.md"
printf '%s\n' 'top' '{{?EVIDENCE_PATH}}kept: evidence at {{EVIDENCE_PATH}}' '{{!EVIDENCE_PATH}}dropped: no evidence path' \
  '{{?REVIEW_PATH}}kept: review' '{{?DENY_COMMANDS_FILE}}kept: deny at {{DENY_COMMANDS_FILE}}' \
  '{{!ALLOW_COMMANDS_FILE}}dropped: no allow file' 'bottom' > "$COND"
for name in web bare; do
  if [[ "$name" == web ]]; then a=$WEB; else a=$BARE; fi
  run render_with "$a" "$COND"; code "{{?…}} on the derived values renders ($name)" 0
  has "{{?EVIDENCE_PATH}} keeps its line ($name)" '^kept: evidence at \.agent/evidence/\{branch\}\.md$'
  has "{{?REVIEW_PATH}} keeps its line ($name)" '^kept: review$'
  has "{{?DENY_COMMANDS_FILE}} keeps its line ($name)" '^kept: deny at (\.kit/)?deny-commands$'
  hasnt "{{!…}} on a derived value drops its line, which is always set ($name)" '^dropped:'
  eq "the conditional template renders exactly these lines ($name)" "$(wc -l <<<"$out" | tr -d ' ')" "5"
done

# ---- The derived policy path is kit_config_dir's, relative to the root --------------------------------------------
ROOT="$WORK/root"
mkdir -p "$ROOT"
POLICY="$WORK/tpl/policy.md"
printf '%s\n' '{{DENY_COMMANDS_FILE}}' '{{ALLOW_COMMANDS_FILE}}' > "$POLICY"
n=0
for marker in .kit/mock.conf .wskit/kit.conf kit.on cfg/deep/kit.on; do
  n=$((n + 1))
  a=$(scratch_adapter "marker$n" "ENABLE_MARKER=$marker")
  run lib_bash "$a" 'kit_config_dir "$1"' "$ROOT"
  code "kit_config_dir runs for ENABLE_MARKER=$marker" 0
  dir=$out
  rel=${dir#"$ROOT"}; rel=${rel#/}
  if [[ "$dir" == "$ROOT" || "$dir" == "$ROOT"/* ]]; then ok; else out="got: $dir"; bad "kit_config_dir for $marker is the root or below it"; fi
  want="${rel:+$rel/}deny-commands"$'\n'"${rel:+$rel/}allow-commands"
  run render_with "$a" "$POLICY"; code "the policy template renders for ENABLE_MARKER=$marker" 0
  eq "ENABLE_MARKER=$marker: the derived policy files are in kit_config_dir, relative to the root" "$out" "$want"
done
eq "the nested marker's policy files keep the whole directory (the setup above)" "$want" \
  "$(printf '%s\n%s' cfg/deep/deny-commands cfg/deep/allow-commands)"

# ---- R23: a kit can't set any of the four ----------------------------------------------------------------------------
mkdir -p "$WORK/setter"
cp -R "$CORE/tests/mocks/web/kit" "$WORK/setter/kit" || exit 2
SET="$WORK/setter/kit/adapter.conf"
printf '%s\n' '# Lines a kit might try: each is an unknown key, and the render ignores it.' \
  'REVIEW_PATH=elsewhere/review-set-by-kit.md' 'EVIDENCE_PATH=elsewhere/evidence-set-by-kit.md' \
  'DENY_COMMANDS_FILE=elsewhere/deny-set-by-kit' 'ALLOW_COMMANDS_FILE=elsewhere/allow-set-by-kit' >> "$SET"
export KIT_ADAPTER="$SET"
run kit-info health --no-verify
has "kit-info health ran its adapter checks on the scratch copy" '^(PASS|WARN|FAIL) adapter '
for k in "${DERIVED[@]}"; do
  has "kit-info health calls an adapter.conf line naming $k an unknown key (R23)" "^WARN adapter unknown key $k( |\$)"
done
run lib_bash "$SET" 'for k in "$@"; do printf "%s kind=[%s]\n" "$k" "${KA_KIND[$k]:-}"; done; printf "unknown=[%s]\n" "${KA_UNKNOWN[*]}"' "${DERIVED[@]}"
for k in "${DERIVED[@]}"; do
  has "$k is not an adapter key in KA_KEYS" "^$k kind=\\[\\]\$"
  has "the parse counts the $k line as unknown" "^unknown=\\[(.* )?$k( .*)?\\]\$"
done
unset KIT_ADAPTER
expect_all "a kit that sets the four" "$SET" '.agent/review/{branch}.md' '.agent/evidence/{branch}.md' '.kit/deny-commands' '.kit/allow-commands'
hasnt "no value a kit set reaches the render" 'set-by-kit'

# ---- R29: every other unregistered key still fails, inline and in a condition --------------------------------------
# NO_SUCH_KEY, and near misses of the four, so the check can't have widened by a pattern.
for k in NO_SUCH_KEY REVIEW_PATHX EVIDENCE_PAT DENY_COMMANDS ALLOW_COMMANDS_FILES REVIEW_PATH_ DERIVED_PATH; do
  for form in inline '?' '!'; do
    t="$WORK/tpl/bad-$k-$form.md"
    case "$form" in
      inline) printf '%s\n' 'before' "a line naming {{$k}} inline" 'after' > "$t" ;;
      *) printf '%s\n' 'before' "{{$form$k}}a conditional line" 'after' > "$t" ;;
    esac
    run render_with "$WEB" "$t"
    code "{{$form$k}} ($form) fails the render with exit 2 (R29)" 2
    has "{{$form$k}} ($form): the error names the key" "unknown key \\{\\{$k\\}\\}"
  done
done
# Writing to a file fails the same way.
t="$WORK/tpl/bad-NO_SUCH_KEY-inline.md"
run env KIT_ADAPTER="$WEB" kit-info render "$t" "$WORK/tpl/rendered.md"
code "{{NO_SUCH_KEY}} fails a render to a file with exit 2 (R29)" 2
has "{{NO_SUCH_KEY}} to a file: the error names the key" 'unknown key \{\{NO_SUCH_KEY\}\}'

# ---- ADAPTER.md, "Skills and rules": the four, and the new templates ------------------------------------------------
sec=$(awk '/^## /{ insec = ($0 ~ /^## Skills and rules[[:space:]]*$/) } insec' "$CORE/ADAPTER.md")
out=$sec; has "ADAPTER.md has a '## Skills and rules' section" '^## Skills and rules'
for k in "${DERIVED[@]}"; do
  out=$sec; has "ADAPTER.md's Skills and rules names $k" "(^|[^A-Z0-9_])$k([^A-Z0-9_]|\$)"
done
out=$sec; has "ADAPTER.md's Skills and rules says agents/ holds templates too" 'agents/'
out=$sec; has "ADAPTER.md's Skills and rules says rules/WORKFLOW-RULES.md is a template too" 'WORKFLOW-RULES\.md'

finish
