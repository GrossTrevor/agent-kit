#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown and reasons with a literal $
# core-0-8-1 T3 (K-14, B-123; R8, R9, R10). `moab checkin <c> --record` takes its reason from a file through
# `--why-file <f>`, so a reason holding `;`, `(`, commas or the word `at` never meets the shell guard (repo D-10 A).
# On scratch copies of both mocks (mocks/web, one repo with docs/specs; mocks/workspace, specs at the workspace root),
# under tests/lib.sh's HOME and a fake clock (MOAB_NOW), the core by path. The campaign is the smallest that lets
# --record run: a spec, campaign.md and `moab init`; no stage runs (tests/test-moab.sh is slow). Its state
# (campaign.json and status.md) is snapshotted after init and restored before every record, so each record starts
# from the same state and the fixed clock makes two records of the same reason byte-identical.
#   - R8: for each reason (punctuation; quotes, backticks and a literal $(...); a leading --flag), --why-file records
#     exactly what --why records: the same exit, printed line, campaign.json (checkins[-1] included) and status.md.
#     Trailing newlines are dropped (one, three, none); a relative path from the checkout root works (the skill's
#     .agent/tmp/why.md).
#   - R9: both flags (either order); --why-file with no path; a missing file; an unreadable one (mode 000, skipped as
#     root); an empty file; only newlines; only spaces; two lines ("one line"): each exits 2 with a message that isn't
#     the parser's "unknown argument", and campaign.json and status.md are byte-identical after.
#   - --why unchanged: a plain reason records `<c>: on track: <reason>` and checkins[-1].why; neither flag exits 2.
#   - R10: `moab --help` is 23 lines, line 24 of bin/moab still starts "# Exit: ", and the --record line names
#     `--why-file <f>` beside `--why <text>`; the record hint at the end of `moab checkin <c>` names `--why-file <f>`
#     beside `--why`; the usage line (design K-14) names --why-file; the moab skill rendered on both mocks has no `{{`
#     and its step 7 names `--why-file <f>`, the Write tool and punctuation, and still names --why.
# Fails until T3 lands: --why-file is an unknown argument, and the help, hint, usage and skill don't name it.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z MOAB_NOW=1796806800  # 2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REPO_DECISIONS_FILE IDENTIFIER_PATTERNS USER_LABEL CHECK_WORKSPACE_REPOS
MB="$CORE/bin/moab" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
SLUG=why-demo C=demo
bail() { echo "Bail out! $*"; exit 2; }
mkdir -p "$HOME/.claude" "$WORK/render" "$WORK/reasons"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
ks() {  # ks <args...>: kit-status in $P with $A; bails on failure
  local o; o=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1) || bail "kit-status $* in $P: $o"
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\n' "$*" "$P" "$o"; fi
  return 0
}
mb() {  # mb <args...>: moab in $P with $A; output in $out, exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$MB" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ moab %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}

campaign_md() {  # campaign_md <file>: a one-stage campaign as /moab plan would leave it
  cat > "$1" <<EOF
# Campaign: Why demo

## Goal
The why demo is done, in one night.

## Definition of done
- mock-verify fast passes on the base with $SLUG merged.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 3
- Hours a night: 2
- USD a night: 3
- USD total: 10

## Stages

### S1: Groundwork
- Covers: $SLUG
- Depends on: none
- Exit criteria:
  - $SLUG's tasks are done and verify passes

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the review.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
setup() {  # setup <mock>: M, P, A, ST, SM, SNAP; an initialised campaign, its state snapshotted
  local sd
  M=$1 P="$WORK/$1" A="$CORE/tests/mocks/$1/kit/adapter.conf"
  if [[ "$M" == web ]]; then
    new_git "$P"; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"; sd="$P/docs/specs"
  else
    mkdir -p "$P/.wskit" "$P/src"; printf 'BASE_BRANCH=main\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r"; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
    sd="$P/specs"
  fi
  mkdir -p "$sd/$SLUG" "$sd/$C"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$sd/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$sd/$SLUG/plan.md"
  ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  campaign_md "$sd/$C/campaign.md"
  if [[ "$M" == web ]]; then
    git -C "$P" add .kit docs >/dev/null 2>&1 || bail "git add in $P"
    git -C "$P" commit -q -m "kit, spec and campaign" || bail "git commit in $P"
  fi
  mb init "$C"; [[ "$rc" == 0 ]] || bail "moab init ($M): $out"
  ST="$P/.agent/moab/$C/campaign.json" SM="$P/.agent/moab/$C/status.md" SNAP="$WORK/snap-$M"
  [[ -f "$ST" ]] || bail "no campaign.json ($M)"
  [[ -f "$SM" ]] || : > "$SM"
  mkdir -p "$SNAP"; cp "$ST" "$SNAP/campaign.json" || bail "can't snapshot campaign.json ($M)"
  cp "$SM" "$SNAP/status.md" || bail "can't snapshot status.md ($M)"
}
restore() {
  cp "$SNAP/campaign.json" "$ST" || bail "can't restore campaign.json ($M)"
  cp "$SNAP/status.md" "$SM" || bail "can't restore status.md ($M)"
}
state() { cat "$ST" "$SM"; }  # the state a record writes: campaign.json, then status.md

# record <label> <args...>: from the snapshot, record with these args; sets R_OUT, R_RC, R_STATE
record() {
  shift; restore; mb checkin "$C" --record --verdict at-risk "$@"
  R_OUT=$out R_RC=$rc R_STATE=$(state) R_LAST=$(jq -c '.checkins[-1]' "$ST" 2>&1)
}
# same_as_why <label> <reason> <args...>: --why <reason> and the given --why-file args record exactly the same
same_as_why() {
  local L=$1 T=$2 wo ws wl; shift 2
  record "$L" --why "$T"; wo=$R_OUT ws=$R_STATE wl=$R_LAST
  out=$wo; rc=$R_RC; code "baseline ($M, $L): --why records it" 0
  eq "baseline ($M, $L): --why prints the reason" "$wo" "$C: at risk: $T"
  eq "baseline ($M, $L): --why stores it as checkins[-1].why" "$(jq -r '.checkins[-1].why' "$ST" 2>&1)" "$T"
  record "$L" "$@"
  out=$R_OUT; rc=$R_RC; code "R8 ($M, $L): --why-file records it" 0
  eq "R8 ($M, $L): the printed line equals --why's" "$R_OUT" "$wo"
  eq "R8 ($M, $L): checkins[-1] equals --why's" "$R_LAST" "$wl"
  if [[ "$R_STATE" == "$ws" ]]; then ok; else
    out=$(diff <(printf '%s\n' "$ws") <(printf '%s\n' "$R_STATE") | head -n 20)
    bad "R8 ($M, $L): campaign.json and status.md are byte-identical to --why's"
  fi
}
# refused <label> <args...>: from the snapshot, exit 2 with a message of its own, and nothing recorded
refused() {
  local L=$1; shift
  restore; mb checkin "$C" --record --verdict at-risk "$@"
  code "R9 ($M, $L): exits 2" 2
  if [[ -n "$out" ]]; then ok; else bad "R9 ($M, $L): with a message"; fi
  hasntF "R9 ($M, $L): the refusal is its own, not the parser's" 'unknown argument'
  if cmp -s "$ST" "$SNAP/campaign.json" && cmp -s "$SM" "$SNAP/status.md"; then ok
  else out=$(diff "$SNAP/campaign.json" "$ST" | head -n 20); bad "R9 ($M, $L): campaign.json and status.md are unchanged"; fi
}
step7() {  # step7 <file>: the moab skill's step 7, its lines joined with single spaces
  awk '/^7\. /{on = 1; print; next} on && (/^## / || /^[0-9]+\. /) {exit} on' "$1" | tr '\n' ' ' | tr -s ' '
}

TP='S2 parked; (a) at noon, then merged'
TQ='Quotes "double" and '"'"'single'"'"', a `tick`, $HOME and $(echo no) stay as typed'
TD='--merged S1 is text here, not a flag'
TPLAIN='S1 is on track and nothing is parked'

for m in web workspace; do
  setup "$m"
  R="$WORK/reasons/$m"; mkdir -p "$R"

  # ---- R8: recorded verbatim, as --why records it
  printf '%s\n' "$TP" > "$R/punct.md"
  same_as_why "punctuation" "$TP" --why-file "$R/punct.md"
  printf '%s\n' "$TQ" > "$R/quotes.md"
  same_as_why "quotes, ticks and a literal \$(...)" "$TQ" --why-file "$R/quotes.md"
  printf '%s\n' "$TD" > "$R/dash.md"
  same_as_why "a leading --flag" "$TD" --why-file "$R/dash.md"
  printf '%s\n\n\n' "$TP" > "$R/trailing.md"
  same_as_why "three trailing newlines dropped" "$TP" --why-file "$R/trailing.md"
  printf '%s' "$TP" > "$R/bare.md"
  same_as_why "no trailing newline" "$TP" --why-file "$R/bare.md"
  mkdir -p "$P/.agent/tmp"; printf '%s\n' "$TP" > "$P/.agent/tmp/why.md"
  same_as_why "a relative path from the checkout root" "$TP" --why-file .agent/tmp/why.md
  out=$R_OUT; hasntF "R8 ($M): the reason file's path isn't the reason" 'why.md'

  # ---- R9: refused, nothing recorded
  refused "both flags, --why first" --why "$TPLAIN" --why-file "$R/punct.md"
  refused "both flags, --why-file first" --why-file "$R/punct.md" --why "$TPLAIN"
  refused "--why-file with no path" --why-file
  refused "a missing file" --why-file "$R/none.md"
  printf '%s\n' "$TP" > "$R/locked.md"; chmod 000 "$R/locked.md"
  if [[ "$(id -u)" == 0 ]]; then echo "# SKIP R9 ($M): an unreadable file (running as root reads mode 000)"
  else refused "an unreadable file" --why-file "$R/locked.md"; fi
  chmod 644 "$R/locked.md"
  : > "$R/empty.md"
  refused "an empty file" --why-file "$R/empty.md"
  printf '\n\n' > "$R/newlines.md"
  refused "only newlines" --why-file "$R/newlines.md"
  printf '   \n' > "$R/blank.md"
  refused "only spaces" --why-file "$R/blank.md"
  printf 'S1 is on track\nS2 is parked\n' > "$R/two.md"
  refused "two lines" --why-file "$R/two.md"
  hasF "R9 ($M, two lines): the message says one line" 'one line'

  # ---- --why unchanged
  restore; mb checkin "$C" --record --verdict on-track --why "$TPLAIN"
  code "--why ($M): a plain reason still records" 0
  eq "--why ($M): the printed line is as before" "$out" "$C: on track: $TPLAIN"
  eq "--why ($M): checkins[-1].why is the reason" "$(jq -r '.checkins[-1].why' "$ST" 2>&1)" "$TPLAIN"
  restore; mb checkin "$C" --record --verdict on-track
  code "--why ($M): neither flag still exits 2" 2
  hasF "--why ($M): and says why it refused" '--why'
  if cmp -s "$ST" "$SNAP/campaign.json"; then ok; else bad "--why ($M): neither flag records nothing"; fi

  # ---- R10: the record hint; design K-14: the usage line
  restore; mb checkin "$C"
  code "R10 ($M): moab checkin exits 0" 0
  out=$(grep -F 'Then record the verdict' <<<"$out" || echo "(no record hint)")
  hasF "R10 ($M): the record hint names --why-file <f>" '--why-file <f>'
  hasF "R10 ($M): beside --why" '--why '
  mb checkin "$C" bogus
  code "K-14 ($M): moab checkin with a stray argument prints its usage, exit 2" 2
  hasF "K-14 ($M): the usage names --why-file" '--why-file'

  # ---- R10: the moab skill's step 7, rendered on this mock
  dst="$WORK/render/moab-$m.md"
  out=$(cd "$WORK/render" && KIT_ADAPTER="$A" "$KI" render "$CORE/skills/moab/SKILL.md" "$dst" 2>&1); rc=$?
  code "R10 ($M): kit-info render of the moab skill exits 0" 0
  [[ -f "$dst" ]] || : > "$dst"
  out=$(grep -n '{{' "$dst" || true); eq "R10 ($M): the render leaves no {{" "$out" ""
  out=$(step7 "$dst"); [[ -n "$out" ]] || out="(no step 7 in the render)"
  hasF "R10 ($M): step 7 names --why-file <f>" '--why-file <f>'
  hasF "R10 ($M): step 7 says to write the reason with the Write tool" 'Write tool'
  if grep -qiF 'punctuation' <<<"$out"; then ok; else bad "R10 ($M): step 7 says --why-file is for a reason holding punctuation"; fi
  if grep -qE -- '--why[^-]' <<<"$out"; then ok; else bad "R10 ($M): step 7 still names --why"; fi
done

# ---- R10: the header, which is --help, keeps its line count
run "$MB" --help
code "R10: moab --help exits 0" 0
eq "R10: moab --help is still 23 lines" "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" 23
help=$out
out=$(grep -F -- '--record' <<<"$help" || echo "(no --record line in the help)")
hasF "R10: the help's --record line names --why-file <f>" '--why-file <f>'
hasF "R10: beside --why <text>" '--why <text>'
out=$(sed -n 24p "$MB")
has "R10: line 24 of bin/moab is still the header's last line" '^# Exit: '

finish
