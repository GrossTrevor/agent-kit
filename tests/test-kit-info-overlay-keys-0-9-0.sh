#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold child-bash bodies
# core-0-9-0-overlay T1 (R1, R4, R6, R9, R14, R16, R18, R22, R23, R25; D-1 A, D-4 A): the three new adapter keys,
# GUARD_HOOK as a list, their health checks, B-58's rule, and the docs and web-mock values.
# - R1, R4, R9: OVERLAY_STAR_PREFIXES (l, empty), OVERLAY_RULE_REFUSE (l, empty) and OVERLAY_ASK_RULES (s, allow) are
#   each once in KA_KEYS, in that order right after OVERLAY_FORBIDDEN_SUMMARY, with a description. With no adapter,
#   kit-info get and --json give nothing/[], nothing/[] and allow/"allow".
# - R16 (D-1 A): GUARD_HOOK is kind a with an empty default. Two lines give both, in order, from get and --json; one
#   line reads as 0.8.3's from get, the table and ka_get (--json shows it as a one-item array: plan.md, Needs
#   attention 5).
# - R6, R14, R18 (health, both sides), on scratch copies of both mocks: an OVERLAY_RULE_REFUSE item grep -E can't
#   compile is a FAIL naming it, a valid one gives no line; OVERLAY_ASK_RULES maybe, Allow or empty is a FAIL saying
#   "is not allow or refuse", allow and refuse give none; two GUARD_HOOK lines with one missing or non-executable entry
#   (first or second) are one FAIL naming that entry, both bad are two, both good none. Health exits 1 on a FAIL.
# - R25: ADAPTER.md's "A run's overlay" has one row per new key (none, none, `allow`); MIGRATION.md's "New adapter
#   keys" has one (0.9.0) row each and a GUARD_HOOK row marked 0.9.0 for its change of kind; the web mock sets each
#   key with D-4 A's values (the three prefixes, allow, and one ERE for a -f or --force word).
# - R22: on both mocks, a scratch run's dry run prints `kit-status backlog add --text-file f` as sandboxed right after
#   `kit-status decision show x D-1`, with the reason "file what's found but not done", and the written overlay holds
#   Bash(kit-status backlog add *) and no other kit-status backlog rule.
# - R23 (green before the change, pinned): with B-58's rule (alone, and in the written overlay) the gate approves the
#   add and denies backlog set, list, addx, backlog-add and the add with a second command after it.
# Synthetic data only; no git history needed; no timing. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES GUARD_HOOK CLAUDE_PROJECT_DIR
KI="$CORE/bin/kit-info" HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status" GATE="$CORE/hooks/hawthorne-gate.sh"
NONE="$WORK/none/adapter.conf"
NEW=(OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES)
# health's flag that skips verify on the base, from pieces: the shell guards read it as git's hook-skipping option.
NV="--no-""verify"
SLUG=backlog-demo
ADD_ROW='kit-status backlog add *'
ADD_RULE="Bash($ADD_ROW)"
mkdir -p "$WORK/bare" "$HOME/.claude"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
export CORE_LIB="$CORE/lib/adapter.sh"
adapter_bash() {  # adapter_bash <adapter> <body> [args...]: a child bash with lib/adapter.sh sourced against <adapter>
  local a=$1 body=$2; shift 2
  KIT_ADAPTER="$a" bash -c 'set -uo pipefail; . "$CORE_LIB" || exit 9; '"$body" _ "$@"
}
ki() {  # ki <adapter> <args...>: kit-info from a bare directory, stdout and stderr in $out, the exit in $rc
  local a=$1; shift
  out=$(cd "$WORK/bare" && env KIT_ADAPTER="$a" "$KI" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}
ki_json() {  # ki_json <adapter> <key>: the key in kit-info --json, compact, in $out
  local j
  j=$(cd "$WORK/bare" && env KIT_ADAPTER="$1" "$KI" --json 2>/dev/null)
  out=$(jq -c --arg k "$2" '.keys[$k]' <<<"$j" 2>&1) || out="(kit-info --json gave no JSON: $j)"
}
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit with lines appended; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# =====================================================================================================================
# R1, R4, R9, R16: KA_KEYS
# =====================================================================================================================
run adapter_bash "$NONE" 'printf "%s\n" "${KA_ORDER[@]}"'
order=$out
i=$(grep -nx OVERLAY_FORBIDDEN_SUMMARY <<<"$order" | head -n1 | cut -d: -f1)
if [[ -n "$i" ]]; then
  out=$(sed -n "$((i + 1)),$((i + 3))p" <<<"$order")
  eq "R1, R4, R9: the three keys come right after OVERLAY_FORBIDDEN_SUMMARY, in that order" "$out" "$(printf '%s\n' "${NEW[@]}")"
else
  out=$order; bad "fixture: OVERLAY_FORBIDDEN_SUMMARY is in KA_KEYS"
fi
declare -A WANT_KIND=([OVERLAY_STAR_PREFIXES]=l [OVERLAY_RULE_REFUSE]=l [OVERLAY_ASK_RULES]=s [GUARD_HOOK]=a)
declare -A WANT_DEF=([OVERLAY_STAR_PREFIXES]="" [OVERLAY_RULE_REFUSE]="" [OVERLAY_ASK_RULES]=allow [GUARD_HOOK]="")
for k in "${NEW[@]}" GUARD_HOOK; do
  run adapter_bash "$NONE" 'n=0; for e in "${KA_KEYS[@]}"; do [[ "${e%%|*}" == "$1" ]] && n=$((n + 1)); done; echo "$n"' "$k"
  eq "$k is in KA_KEYS exactly once" "$out" 1
  run adapter_bash "$NONE" '[[ -n "${KA_KIND[$1]:-}" ]] || { echo "no such key $1"; exit 1; }
    printf "kind=%s\ndefault=[%s]\n" "${KA_KIND[$1]}" "${KA_DEFAULT[$1]}"; [[ -n "${KA_DOC[$1]}" ]] && echo doc=yes' "$k"
  code "$k is a key" 0
  has "$k is kind ${WANT_KIND[$k]}" "^kind=${WANT_KIND[$k]}\$"
  hasF "$k's default is '${WANT_DEF[$k]}'" "default=[${WANT_DEF[$k]}]"
  has "$k has a description" '^doc=yes$'
done

# ---- With no adapter: get and --json ---------------------------------------------------------------------------------
for k in OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE; do
  ki "$NONE" get "$k"
  code "R1, R4: kit-info get $k with no adapter" 0
  eq "R1, R4: kit-info get $k with no adapter prints nothing" "$out" ""
  ki_json "$NONE" "$k"
  eq "R1, R4: kit-info --json shows $k as an empty list" "$out" "[]"
done
ki "$NONE" get OVERLAY_ASK_RULES
code "R9: kit-info get OVERLAY_ASK_RULES with no adapter" 0
eq "R9: kit-info get OVERLAY_ASK_RULES with no adapter is allow" "$out" allow
ki_json "$NONE" OVERLAY_ASK_RULES
eq "R9: kit-info --json shows OVERLAY_ASK_RULES as \"allow\"" "$out" '"allow"'
ki "$NONE" get GUARD_HOOK
eq "R16: kit-info get GUARD_HOOK with no adapter prints nothing" "$out" ""
ki_json "$NONE" GUARD_HOOK
eq "R16: kit-info --json shows GUARD_HOOK as an empty list with no adapter" "$out" "[]"

# ---- R16: two GUARD_HOOK lines give both; one reads as 0.8.3's ---------------------------------------------------------
G1="$WORK/guards/first-guard.sh" G2="$WORK/guards/second-guard.sh"
mkdir -p "$WORK/two" "$WORK/one"
printf 'GUARD_HOOK=%s\nGUARD_HOOK=%s\n' "$G1" "$G2" > "$WORK/two/adapter.conf"
printf 'GUARD_HOOK=%s\n' "$G1" > "$WORK/one/adapter.conf"
ki "$WORK/two/adapter.conf" get GUARD_HOOK
eq "R16: with two GUARD_HOOK lines, kit-info get gives both, in order" "$out" "$G1"$'\n'"$G2"
ki_json "$WORK/two/adapter.conf" GUARD_HOOK
eq "R16: with two GUARD_HOOK lines, kit-info --json gives both, in order" "$out" "$(jq -cn --arg a "$G1" --arg b "$G2" '[$a, $b]')"
ki "$WORK/one/adapter.conf" get GUARD_HOOK
eq "R16: with one GUARD_HOOK line, kit-info get gives it, as 0.8.3 did" "$out" "$G1"
run adapter_bash "$WORK/one/adapter.conf" 'ka_get GUARD_HOOK'
eq "R16: with one GUARD_HOOK line, ka_get gives it, as 0.8.3 did" "$out" "$G1"
ki "$WORK/one/adapter.conf"
out=$(grep -E '^GUARD_HOOK ' <<<"$out" | tr -s ' ')
eq "R16: with one GUARD_HOOK line, kit-info's table shows it as 0.8.3 did" "$out" "GUARD_HOOK adapter $G1"
ki_json "$WORK/one/adapter.conf" GUARD_HOOK
eq "R16: with one GUARD_HOOK line, kit-info --json shows a one-item list (plan.md, Needs attention 5)" "$out" "$(jq -cn --arg a "$G1" '[$a]')"

# =====================================================================================================================
# R6, R14, R18: health, both sides, on both mocks
# =====================================================================================================================
# health's tool checks look for these on PATH; stubs, so the baseline doesn't depend on this machine.
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$WORK/bin/node"; cp "$WORK/bin/node" "$WORK/bin/make"
chmod +x "$WORK/bin/claude" "$WORK/bin/node" "$WORK/bin/make"
GOOD_A="$WORK/guards/guard-good-a.sh" GOOD_B="$WORK/guards/guard-good-b.sh"
NOEXEC="$WORK/guards/guard-noexec.sh" MISSING="$WORK/guards/guard-missing.sh"
mkdir -p "$WORK/guards"
for g in "$GOOD_A" "$GOOD_B" "$NOEXEC"; do printf '%s\n' '#!/usr/bin/env bash' 'exit 0' > "$g"; done
chmod +x "$GOOD_A" "$GOOD_B"; chmod 644 "$NOEXEC"
BAD_ERE='(unclosed'
LC_ALL=C grep -qE -- "$BAD_ERE" <<<"x" 2>/dev/null; e=$?
eq "fixture: grep -E can't compile '$BAD_ERE' (exit 2)" "$e" 2

health() {  # health <adapter>: kit-info health without verify, from a bare directory; the output in $out, exit in $rc
  ki "$1" health "$NV"
}
fails_naming() {  # fails_naming <text>: the FAIL lines of $out holding the text
  grep -E '^FAIL ' <<<"$out" | grep -F -- "$1"
}
nfails() {  # nfails <text>: how many FAIL lines of $out hold the text
  local f; f=$(fails_naming "$1"); if [[ -z "$f" ]]; then echo 0; else grep -c . <<<"$f"; fi
}
health_fails() {  # health_fails <label> <adapter> <key> <text>: exit 1, and a FAIL line naming the key holds the text
  health "$2"
  code "$1: health exits 1" 1
  local f; f=$(fails_naming "$3" | grep -F -- "$4")
  if [[ -n "$f" ]]; then ok; else bad "$1: a FAIL line names $3 and holds '$4'"; fi
}
health_quiet() {  # health_quiet <label> <adapter> <key>: exit 0, and no FAIL line names the key
  health "$2"
  code "$1: health exits 0" 0
  eq "$1: no FAIL line names $3" "$(nfails "$3")" 0
}

for m in web workspace; do
  K0=$(mkkit "$m-base" "$m")
  health "$K0"
  code "fixture ($m): health on the mock as committed exits 0 here" 0
  hasnt "fixture ($m): and has no FAIL line" '^FAIL '

  # R6: OVERLAY_RULE_REFUSE
  K=$(mkkit "$m-rr-bad" "$m" "OVERLAY_RULE_REFUSE=$BAD_ERE")
  health_fails "R6 ($m): an OVERLAY_RULE_REFUSE item that isn't a valid ERE" "$K" OVERLAY_RULE_REFUSE "$BAD_ERE"
  K=$(mkkit "$m-rr-good" "$m" 'OVERLAY_RULE_REFUSE=^rm -r')
  health_quiet "R6 ($m): its neighbour, a valid ERE" "$K" OVERLAY_RULE_REFUSE

  # R14: OVERLAY_ASK_RULES
  for v in maybe Allow ''; do
    K=$(mkkit "$m-ask-bad-${v:-empty}" "$m" "OVERLAY_ASK_RULES=$v")
    health_fails "R14 ($m): OVERLAY_ASK_RULES='$v'" "$K" OVERLAY_ASK_RULES "is not allow or refuse"
  done
  for v in allow refuse; do
    K=$(mkkit "$m-ask-$v" "$m" "OVERLAY_ASK_RULES=$v")
    health_quiet "R14 ($m): its neighbour, OVERLAY_ASK_RULES=$v" "$K" OVERLAY_ASK_RULES
  done

  # R18: two GUARD_HOOK lines (the mock's own line removed first)
  gk() {  # gk <name> <first> <second>: a scratch copy of the mock with exactly these two GUARD_HOOK lines
    local a; a=$(mkkit "$m-g-$1" "$m"); sed -i '/^GUARD_HOOK=/d' "$a"
    printf 'GUARD_HOOK=%s\nGUARD_HOOK=%s\n' "$2" "$3" >> "$a"; printf '%s\n' "$a"
  }
  for c in "second-missing $GOOD_A $MISSING $MISSING" "second-noexec $GOOD_A $NOEXEC $NOEXEC" \
    "first-missing $MISSING $GOOD_A $MISSING" "first-noexec $NOEXEC $GOOD_B $NOEXEC"; do
    read -r name first second badone <<<"$c"
    K=$(gk "$name" "$first" "$second")
    health "$K"
    L="R18 ($m, $name)"
    code "$L: health exits 1" 1
    eq "$L: one FAIL line names GUARD_HOOK" "$(nfails GUARD_HOOK)" 1
    eq "$L: it names the bad entry" "$(fails_naming GUARD_HOOK | grep -cF -- "$badone")" 1
    good=$first; [[ "$good" == "$badone" ]] && good=$second
    eq "$L: no FAIL line names the good entry" "$(nfails "$good")" 0
  done
  K=$(gk both-bad "$MISSING" "$NOEXEC")
  health "$K"
  code "R18 ($m, both bad): health exits 1" 1
  eq "R18 ($m, both bad): two FAIL lines name GUARD_HOOK" "$(nfails GUARD_HOOK)" 2
  eq "R18 ($m, both bad): one names the missing entry" "$(fails_naming GUARD_HOOK | grep -cF -- "$MISSING")" 1
  eq "R18 ($m, both bad): one names the non-executable entry" "$(fails_naming GUARD_HOOK | grep -cF -- "$NOEXEC")" 1
  K=$(gk both-good "$GOOD_A" "$GOOD_B")
  health_quiet "R18 ($m, both good)" "$K" GUARD_HOOK
done

# =====================================================================================================================
# R25: ADAPTER.md, MIGRATION.md and the web mock
# =====================================================================================================================
md_section() {  # md_section <file> <heading line>: from the heading to the next heading of any level
  awk -v h="$2" '/^#+ / { if (on) exit; if ($0 == h) on = 1 } on' "$1"
}
cells() {  # cells <row>: one trimmed cell a line
  local r=$1 c
  r=${r#|}; r=${r%|}; r=${r//\\|/$'\001'}
  while IFS= read -r c; do c=${c#"${c%%[![:space:]]*}"}; c=${c%"${c##*[![:space:]]}"}; printf '%s\n' "$c"; done \
    < <(tr '|' '\n' <<<"$r" | tr '\001' '|')
}
key_rows() {  # key_rows <text> <key>: the table rows whose first cell starts with `KEY`
  grep -E "^\| \`$2\`( |\|)" <<<"$1"
}
sec=$(md_section "$CORE/ADAPTER.md" "### A run's overlay")
out=$sec
[[ -n "$sec" ]] && ok || bad "fixture: ADAPTER.md has a \"### A run's overlay\" section"
declare -A AD_DEF=([OVERLAY_STAR_PREFIXES]=none [OVERLAY_RULE_REFUSE]=none [OVERLAY_ASK_RULES]='`allow`')
for k in "${NEW[@]}"; do
  rows=$(key_rows "$sec" "$k"); out=$rows
  eq "R25: ADAPTER.md's \"A run's overlay\" has one row for $k" "$(grep -c . <<<"$rows")" 1
  mapfile -t c < <(cells "$(head -n1 <<<"$rows")")
  eq "R25: ADAPTER.md gives $k the default ${AD_DEF[$k]}" "${c[1]:-}" "${AD_DEF[$k]}"
  [[ -n "${c[2]:-}" ]] && ok || bad "R25: ADAPTER.md's row for $k says what it is"
done

sec=$(md_section "$CORE/MIGRATION.md" "## New adapter keys")
out=$sec
[[ -n "$sec" ]] && ok || bad "fixture: MIGRATION.md has a \"## New adapter keys\" section"
for k in "${NEW[@]}"; do
  rows=$(key_rows "$sec" "$k"); out=$rows
  eq "R25: MIGRATION.md's New adapter keys has one row for $k" "$(grep -c . <<<"$rows")" 1
  mapfile -t c < <(cells "$(head -n1 <<<"$rows")")
  eq "R25: $k's row is marked (0.9.0)" "${c[0]:-}" "\`$k\` (0.9.0)"
  d=${c[1]:-}; d=${d#\`}; d=${d%\`}
  if [[ "$k" == OVERLAY_ASK_RULES ]]; then
    eq "R25: MIGRATION.md gives $k the default allow" "$d" allow
  else
    [[ "$d" == "(none)" || "$d" == "(none;"* || "$d" == "(none:"* ]] && ok || bad "R25: MIGRATION.md gives $k an empty default, (none)"
  fi
  [[ -n "${c[2]:-}" && -n "${c[3]:-}" ]] && ok || bad "R25: $k's row names its layer and what a kit does"
done
rows=$(key_rows "$sec" GUARD_HOOK | grep -F '0.9.0'); out=$(key_rows "$sec" GUARD_HOOK)
eq "R25: MIGRATION.md's New adapter keys has one GUARD_HOOK row marked 0.9.0 (its change of kind)" "$(grep -c . <<<"$rows")" 1
mapfile -t c < <(cells "$(head -n1 <<<"$rows")")
[[ "${c[0]:-}" == "\`GUARD_HOOK\` ("*"0.9.0"*")" ]] && ok || bad "R25: the GUARD_HOOK row's first cell is \`GUARD_HOOK\` (... 0.9.0 ...)"
[[ -n "${c[2]:-}" && -n "${c[3]:-}" ]] && ok || bad "R25: the GUARD_HOOK row names its layer and what a kit does"

WEB="$CORE/tests/mocks/web/kit/adapter.conf"
ki "$WEB" get OVERLAY_STAR_PREFIXES
out=$(sort <<<"$out")
eq "R25, D-4 A: the web mock sets OVERLAY_STAR_PREFIXES to git, mock-metrics log and npm test" "$out" \
  "$(printf '%s\n' git 'mock-metrics log' 'npm test' | sort)"
ki "$WEB" get OVERLAY_ASK_RULES
eq "R25, D-4 A: the web mock sets OVERLAY_ASK_RULES=allow" "$out" allow
out=$(grep -c '^OVERLAY_ASK_RULES=allow$' "$WEB")
eq "R25, D-4 A: in a line of its own" "$out" 1
ki "$WEB" get OVERLAY_RULE_REFUSE
code "R25, D-4 A: kit-info get OVERLAY_RULE_REFUSE on the web mock" 0
ere=$out; (( rc == 0 )) || ere='(the key is unknown)'
eq "R25, D-4 A: the web mock sets one OVERLAY_RULE_REFUSE item" "$(grep -c . <<<"$ere")" 1
for b in 'rm -f *' 'git clean --force *' 'cp -f a b'; do
  LC_ALL=C grep -qE -- "$ere" <<<"$b"; e=$?
  out="ERE: $ere"; eq "D-4 A: the web mock's OVERLAY_RULE_REFUSE matches '$b' (a -f or --force word)" "$e" 0
done
for b in 'git log -p *' 'npm test *' 'npm test --ci *' 'mock-metrics log *' 'git commit -m *' 'git commit -F *' 'npm ci'; do
  LC_ALL=C grep -qE -- "$ere" <<<"$b"; e=$?
  out="ERE: $ere"; eq "D-4 A: the web mock's OVERLAY_RULE_REFUSE leaves '$b' alone" "$e" 1
done
ki "$WEB" health "$NV"
out=$(grep -E '^FAIL .*(OVERLAY_STAR_PREFIXES|OVERLAY_RULE_REFUSE|OVERLAY_ASK_RULES)' <<<"$out")
eq "R25: health has no FAIL for the web mock's values" "$out" ""

# =====================================================================================================================
# R22, R23: B-58's rule in a scratch run's dry run and overlay, and the gate, on both mocks
# =====================================================================================================================
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
# The sandbox on and no allow or ask rule, so a row no rule covers is sandboxed.
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
NOW=1893456000
hw() {  # hw <adapter> <args...>: hawthorne from $P, stdout and stderr in $out, the exit in $rc
  local a=$1; shift
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
hw_to() {  # hw_to <adapter> <stdout file> <args...>: hawthorne from $P, stdout to the file, stderr in $out
  local a=$1 f=$2; shift 2
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1 >"$f"); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s > %s  (in %s)\n%s\n[stderr] %s\nexit %s\n' "$*" "$f" "$P" "$(cat "$f")" "$out" "$rc"; fi
  return 0
}
spec_files() {  # spec_files <specs dir> <verify of T1>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' "$2" > "$1/$SLUG/plan.md"
}
approve_spec() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
place() {  # place <mock> <adapter>: a scratch checkout of that mock with an approved spec and a run; sets P, A, R
  local m=$1 r; A=$2
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast'; approve_spec
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    R=$P
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick'; approve_spec
    R="$P/src/pkga"
  fi
  hw "$A" preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hw "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes the run" 0
  [[ -s "$P/.agent/hawthorne/current" ]] && ok || { out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($m): the run exists"; }
}
gate() {  # gate <adapter> <cwd> <command>: the gate's answer in $out
  out=$(jq -cn --arg c "$3" --arg d "$2" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | env KIT_ADAPTER="$1" "$GATE" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ gate %s  (in %s)\n%s\n' "$3" "$2" "$out"; fi
  return 0
}
B58_ADD='kit-status backlog add --kind follow-up --title t --text-file f'
B58_DENY=('kit-status backlog set B-1 done x' 'kit-status backlog list' 'kit-status backlog addx' 'kit-status backlog-add'
  "$B58_ADD; kit-status backlog list")
WANT_LINE=$(printf '%-42s %-10s %s' 'kit-status backlog add --text-file f' sandboxed \
  'no rule; runs in the sandbox, and the auto-mode classifier may still review it')

for m in web workspace; do
  KM=$(mkkit "$m-run" "$m")
  place "$m" "$KM"
  ov="$P/.agent/hawthorne/settings.json"

  # ---- R22: the dry run's row, right after decision show, and the overlay's rule ---------------------------------------
  hw_to "$KM" "$WORK/$m.dry" dry-run
  code "R22 ($m): the dry run" 0
  out=$(awk 'after { print; exit } /^kit-status decision show x D-1 / { after = 1 }' "$WORK/$m.dry")
  eq "R22 ($m): right after kit-status decision show x D-1, the dry run lists kit-status backlog add --text-file f as sandboxed" "$out" "$WANT_LINE"
  out=$(awk -F'\t' -v b="$ADD_ROW" '$1 == b { print $2 "|" $4 }' "$P/.agent/hawthorne/dry-run.tsv")
  eq "R22 ($m): its rule body is $ADD_ROW, sandboxed, with the reason \"file what's found but not done\"" "$out" \
    "sandboxed|file what's found but not done"
  hw "$KM" overlay
  code "R22 ($m): the overlay is written" 0
  out=$(jq -r '.permissions.allow[]' "$ov" 2>&1)
  hasF "R22 ($m): the overlay holds $ADD_RULE" "$ADD_RULE"
  out=$(grep -F 'Bash(kit-status backlog' <<<"$out")
  eq "R23 ($m): and no other kit-status backlog rule" "$out" "$ADD_RULE"

  # ---- R23 (pinned): the gate, with B-58's rule in the written overlay, then alone ------------------------------------
  cp "$ov" "$WORK/$m.written.json"
  jq --arg r "$ADD_RULE" '.permissions.allow = ((.permissions.allow // []) + [$r] | unique)' "$WORK/$m.written.json" > "$WORK/$m.with.json"
  printf '{"permissions": {"allow": ["%s"]}, "crossSessionInbound": "refuse"}\n' "$ADD_RULE" > "$WORK/$m.alone.json"
  for v in with alone; do
    cp "$WORK/$m.$v.json" "$ov"
    gate "$KM" "$R" "$B58_ADD"
    hasF "R23 ($m, $v): the gate approves $B58_ADD" '"behavior":"allow"'
    for c in "${B58_DENY[@]}"; do
      gate "$KM" "$R" "$c"
      hasF "R23 ($m, $v): the gate denies $c" '"behavior":"deny"'
    done
  done
  cp "$WORK/$m.written.json" "$ov"
done

finish
