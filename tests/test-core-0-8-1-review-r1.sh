#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and reasons with a literal $
# core-0-8-1 review round 1 (findings 1 and 2; R9, R2, R4). On scratch copies of mocks/web, under a fake clock.
#   - R9: `--why` and `--why-file` together exit 2 and record nothing even when one value is empty (the flag was
#     given, whatever its value), and an empty `--why-file ''` path exits 2 with its own message. The plain
#     both-flags, plain --why and plain --why-file cases still behave as before.
#   - R2/R4: `kit-status --check` for a spec that lives only on a Moab stage branch names ship/<slug>, the branch
#     spec_cat reads, in the "neither requirements.md nor bugfix.md" message, never the stage branch. A plain
#     ship/<slug> spec (no run file) gets the same message as in 0.8.0.
# Fails before the fix: the empty-value combinations record, and the message names the stage branch.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z MOAB_NOW=1796806800
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REPO_DECISIONS_FILE IDENTIFIER_PATTERNS USER_LABEL CHECK_WORKSPACE_REPOS
unset EVIDENCE_DOCUMENTED REVIEW_PATHS EVIDENCE_PATHS
MB="$CORE/bin/moab" KS="$CORE/bin/kit-status"
A="$CORE/tests/mocks/web/kit/adapter.conf"
SLUG=why-demo C=demo
bail() { echo "Bail out! $*"; exit 2; }
mkdir -p "$HOME/.claude"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); }
mb() { out=$(cd "$P" && KIT_ADAPTER="$A" "$MB" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ moab %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }

# ---- Finding 1: --why and --why-file, a flag given with an empty value
P="$WORK/moab"
new_git "$P"; mkdir -p "$P/.kit" "$P/docs/specs/$SLUG" "$P/docs/specs/$C"
printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"; printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/docs/specs/$SLUG/requirements.md"
printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$P/docs/specs/$SLUG/plan.md"
ks init "$SLUG" >/dev/null || bail "kit-status init"; ks sync "$SLUG" >/dev/null || bail "kit-status sync"
ks set "$SLUG" phase approved >/dev/null || bail "kit-status set"
cat > "$P/docs/specs/$C/campaign.md" <<EOF2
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
EOF2
git -C "$P" add .kit docs >/dev/null 2>&1 || bail "git add"; git -C "$P" commit -q -m "kit, spec and campaign" || bail "git commit"
mb init "$C"; [[ "$rc" == 0 ]] || bail "moab init: $out"
ST="$P/.agent/moab/$C/campaign.json" SM="$P/.agent/moab/$C/status.md" SNAP="$WORK/snap"
[[ -f "$SM" ]] || : > "$SM"
mkdir -p "$SNAP"; cp "$ST" "$SNAP/campaign.json"; cp "$SM" "$SNAP/status.md"
restore() { cp "$SNAP/campaign.json" "$ST"; cp "$SNAP/status.md" "$SM"; }
printf 'A reason on one line.\n' > "$WORK/why.md"; : > "$WORK/empty.md"

refused() {  # refused <label> <args...>: exit 2, a message of its own, nothing recorded
  local L=$1; shift
  restore; mb checkin "$C" --record --verdict at-risk "$@"
  code "R9 ($L): exits 2" 2
  if [[ -n "$out" ]]; then ok; else bad "R9 ($L): with a message"; fi
  hasntF "R9 ($L): the refusal is its own, not the parser's" 'unknown argument'
  if cmp -s "$ST" "$SNAP/campaign.json" && cmp -s "$SM" "$SNAP/status.md"; then ok
  else out=$(diff "$SNAP/campaign.json" "$ST" | head -n 20); bad "R9 ($L): campaign.json and status.md are unchanged"; fi
}
refused "--why '' then --why-file" --why '' --why-file "$WORK/why.md"
refused "--why-file then --why ''" --why-file "$WORK/why.md" --why ''
refused "--why then --why-file ''" --why 'x' --why-file ''
refused "--why-file '' then --why" --why-file '' --why 'x'
refused "--why '' with --why-file ''" --why '' --why-file ''
refused "--why-file ''" --why-file ''
refused "both flags with values" --why 'x' --why-file "$WORK/why.md"
refused "an empty file" --why-file "$WORK/empty.md"
restore; mb checkin "$C" --record --verdict at-risk --why-file "$WORK/why.md"
code "--why-file alone still records" 0
eq "--why-file alone: the printed line" "$out" "$C: at risk: A reason on one line."
restore; mb checkin "$C" --record --verdict at-risk --why 'Plain.'
code "--why alone still records" 0
eq "--why alone: the printed line" "$out" "$C: at risk: Plain."

# ---- Finding 2: --check's requirements message names the branch spec_cat reads
P="$WORK/check"
new_git "$P"; mkdir -p "$P/.kit" "$P/docs/specs/demo"; printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"
printf '.agent/\n' >> "$P/.git/info/exclude"
printf '# demo\n\nSynthetic.\n' > "$P/docs/specs/demo/requirements.md"
printf '%s\n' '# Plan' '' '### T1: the synthetic reader' '' '## Task index' '| id | size | deps | milestones | goal |' \
  '|---|---|---|---|---|' '| T1 | S | - | - | read the synthetic input |' > "$P/docs/specs/demo/plan.md"
git -C "$P" add .kit docs; git -C "$P" commit -qm 'kit and spec' || bail "check setup: commit"
ks init demo >/dev/null; ks sync demo >/dev/null; ks set demo phase approved >/dev/null || bail "check setup: kit-status"
git -C "$P" rm -rq docs/specs/demo; git -C "$P" commit -qm 'spec removed' || bail "check setup: rm"
out=$(ks --check demo)
hasF "plain ship/<slug> spec: the message names ship/demo" 'requirements.md nor bugfix.md is in the checkout, on ship/demo or on the base branch'
# The stage branch holds the spec; a run file names it, so the run's ship branch is the stage branch.
git -C "$P" branch ship/c-s2-demo HEAD~1 || bail "check setup: stage branch"
mkdir -p "$P/.agent/hawthorne"
jq -n '{schema: 1, id: "20261115T080000Z", created: "2026-11-15T08:00:00Z", base: "main", campaign: null,
  specs: [{slug: "demo", title: "Synthetic demo", ship: "ship/c-s2-demo", from: null}], tasks: []}' \
  > "$P/.agent/hawthorne/run-20261115T080000Z.json"
out=$(ks --check demo)
hasF "stage-branch-only spec: the message names ship/demo, the branch spec_cat reads" 'requirements.md nor bugfix.md is in the checkout, on ship/demo or on the base branch'
hasntF "stage-branch-only spec: the message doesn't name the stage branch" 'on ship/c-s2-demo'

finish
