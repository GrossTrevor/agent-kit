#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq
# core-0-9-0-notify S6 review r1, F2: with `moab prep --stack` and `- Stack: <a> on <b>`, the check-in's base-merge step
# (mb_preflight's loop over the stage's branches, in the recorded order) created <b>'s branch from the earlier stage and
# then <a>'s from <b>'s tip, before the night put any of <b>'s work on <b>: <a> never got it. The lead cuts <a> at the
# spec's first task, so preflight must leave a branch whose `from` is another branch of the same stage alone.
# - The stage with the bullet: <b>'s branch is created from the earlier stage's branch ("created ... (stacked)"),
#   <a>'s branch is not created, and the night's commit on <b> reaches <a> when the lead cuts it from <b>.
# - Nearest passing neighbours: the same stage without the bullet gets both branches (each from the earlier stage), and
#   a branch that already exists keeps today's behaviour (the base is merged into it).
# Red before the fix: the bullet case's <a> branch exists after preflight. Web mock, the core by path, a scratch repo
# under $WORK, no git history needed. Synthetic data only. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW NOTIFY_ACTIONS
unset MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED
unset PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE AGENT_ISOLATION GUARD_HOOK RUN_FOLD_FIXUPS GIT_DIR
unset GIT_WORK_TREE KIT_NAME XDG_STATE_HOME MOAB_STATUS BRANCH_PREFIX SPECS_TRACKED
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
T0=1793642400  # 2026-11-02T18:00:00Z
export TZ=UTC LC_ALL=C MOAB_NOW=$T0 MOCK_NOW=$T0 STUB_LOGIN_EXPIRES=$(( T0 + 30 * 86400 ))
export HAWTHORNE_BACKEND=nohup HAWTHORNE_NOTIFY="$WORK/bin/notify"
MB="$CORE/bin/moab" KST="$CORE/bin/kit-status"
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf"
PREFIX=$(sed -n 's/^BRANCH_PREFIX=//p' "$KIT_ADAPTER"); PREFIX=${PREFIX:-ship/}
_ts_bail() { echo "Bail out! $*"; printf '%s\n' "$out" | head -n 40; exit 2; }
mkdir -p "$HOME/.claude"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"

cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then
  jq -cn --argjson e "$STUB_LOGIN_EXPIRES" '{loggedIn: true, authMethod: "stub", loginExpiresAt: ($e | todate)}'; exit 0
fi
exit 1
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "NAME   IMAGE   STATUS"' > "$WORK/bin/docker"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/"*

_ts_must() { run "$@"; [[ "$rc" == 0 ]] || _ts_bail "fixture: exit $rc from $*"; }
_ts_spec() {  # _ts_spec <slug>: one task, approved
  local d="$ROOT/docs/specs/$1"; mkdir -p "$d"
  printf '# %s\n\nSomething small.\n' "$1" > "$d/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `mock-verify fast`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$d/plan.md"
  _ts_must "$KST" init "$1"; _ts_must "$KST" sync "$1"; _ts_must "$KST" set "$1" phase approved
}
g() { git -C "$ROOT" -c user.name=t -c user.email=t@example.invalid "$@"; }
_ts_has_branch() { git -C "$ROOT" rev-parse -q --verify "refs/heads/$1" >/dev/null; }

# _ts_scenario <name> <the bullet lines of S2, or "">: a repo with S1 finished and unmerged (alpha's branch holds s1),
# S2 covering delta then epsilon, prepped with --stack and approved; sets $PF to `moab preflight`'s output.
_ts_scenario() {
  local name=$1 bullet=$2 s1="${PREFIX}$1-s1-alpha"
  ROOT="$WORK/$name"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit docs/specs/"$name"; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  for s in alpha delta epsilon; do _ts_spec "$s"; done
  {
    printf '# Campaign: %s\n\n## Goal\nTwo specs that share files.\n\n## Definition of done\n- mock-verify fast passes on the base.\n\n' "$name"
    printf '## Scope limits\n- Never touch the billing package.\n\n## Budget\n- Days: 5\n- Hours a night: 2\n\n## Stages\n\n'
    printf '### S1: Groundwork\n- Covers: alpha\n- Depends on: none\n- Exit criteria:\n  - the tasks are done\n\n'
    printf '### S2: The rest\n- Covers: delta; epsilon\n- Depends on: S1\n'
    [[ -z "$bullet" ]] || printf '%s\n' "$bullet"
    printf -- '- Exit criteria:\n  - the tasks are done\n\n'
    printf '## Risks\n| risk | likelihood | impact | mitigation |\n|---|---|---|---|\n| a stage overruns | medium | low | split it |\n\n'
    printf '## Rollback\nRevert the reviews.\n\n## Delegation\n### May decide\n- Naming inside the specs.\n### Must park\n- Schema, auth, new dependencies.\n\n## Decisions up front\nNone.\n'
  } > "docs/specs/$name/campaign.md"
  g add .kit docs; g commit -qm "kit, specs and campaign"
  _ts_must "$MB" init "$name"; _ts_must "$MB" approve "$name"
  # S1 stands finished and unmerged: its branch holds its work, and the state says so.
  g switch -qc "$s1"; echo s1 > s1; g add s1; g commit -qm "S1's work"; g switch -q main
  if jq --arg b "$s1" '(.stages[] | select(.id == "S1")) |= (.status = "finished" | .branches = [{slug: "alpha", branch: $b, from: null}])' \
    ".agent/moab/$name/campaign.json" > "$WORK/state.json"; then
    cp "$WORK/state.json" ".agent/moab/$name/campaign.json" || _ts_bail "can't edit the state"
  else
    _ts_bail "can't edit the state"
  fi
  run timeout 120 "$MB" prep "$name" --stack </dev/null; [[ "$rc" == 0 ]] || _ts_bail "prep --stack: exit $rc"
  _ts_must hawthorne approve
}

_ts_f2() {
  local L="F2" n=bullet s1 s2d s2e
  # ---- the stage with a bullet: epsilon on delta
  s1="${PREFIX}$n-s1-alpha" s2d="${PREFIX}$n-s2-delta" s2e="${PREFIX}$n-s2-epsilon"
  _ts_scenario "$n" '- Stack: epsilon on delta'
  eq "$L: prep recorded epsilon's from as delta's branch" "$(jq -r '.stages[1].branches[] | select(.slug == "epsilon") | .from' ".agent/moab/$n/campaign.json")" "$s2d"
  eq "$L: and delta's as the earlier stage's" "$(jq -r '.stages[1].branches[] | select(.slug == "delta") | .from' ".agent/moab/$n/campaign.json")" "$s1"
  run "$MB" preflight "$n"; PF=$out
  if grep -q "^ok  claude" <<<"$PF"; then ok; else out=$PF; bad "$L: preflight got as far as the base merge"; fi
  out=$PF; has "$L: delta's branch is created from the earlier stage" "created .*$n-s2-delta from .*$n-s1-alpha \\(stacked\\)"
  if _ts_has_branch "$s2d"; then ok; else out=$PF; bad "$L: delta's branch exists"; fi
  if _ts_has_branch "$s2e"; then out=$PF; bad "$L: epsilon's branch is left for the lead, not created before delta's work exists"; else ok; fi
  out=$PF; hasnt "$L: no line says epsilon's branch was created" "created .*$n-s2-epsilon"
  # The lead's first task on epsilon cuts it from delta's tip, which holds the night's work.
  g switch -q "$s2d"; echo d > d; g add d; g commit -qm "feat(T1): delta's work"
  if _ts_has_branch "$s2e"; then g switch -q "$s2e"; else g switch -qc "$s2e" "$s2d"; fi
  if g merge-base --is-ancestor "$s2d" "$s2e"; then ok; else out="epsilon lacks delta's commit"; bad "$L: epsilon has delta's work"; fi
  g switch -q main

  # ---- neighbour: the same stage without the bullet: both branches are created, each from the earlier stage
  n=plain; s1="${PREFIX}$n-s1-alpha" s2d="${PREFIX}$n-s2-delta" s2e="${PREFIX}$n-s2-epsilon"
  _ts_scenario "$n" ""
  run "$MB" preflight "$n"; PF=$out
  out=$PF; has "$L: no bullet: delta's branch is created from the earlier stage" "created .*$n-s2-delta from .*$n-s1-alpha \\(stacked\\)"
  has "$L: no bullet: and so is epsilon's" "created .*$n-s2-epsilon from .*$n-s1-alpha \\(stacked\\)"
  if _ts_has_branch "$s2d" && _ts_has_branch "$s2e"; then ok; else out=$PF; bad "$L: no bullet: both branches exist"; fi

  # ---- neighbour: a bullet, but epsilon's branch already exists (an earlier night): the base is merged into it as before
  n=exists; s1="${PREFIX}$n-s1-alpha" s2d="${PREFIX}$n-s2-delta" s2e="${PREFIX}$n-s2-epsilon"
  _ts_scenario "$n" '- Stack: epsilon on delta'
  g branch -q "$s2d" "$s1"; g branch -q "$s2e" "$s2d"
  g switch -q main; echo base2 > base2; g add base2; g commit -qm "the base moves"
  run "$MB" preflight "$n"; PF=$out
  out=$PF; has "$L: an existing branch: the base is merged into epsilon's" "merged main into .*$n-s2-epsilon"
  if g merge-base --is-ancestor main "$s2e"; then ok; else out=$PF; bad "$L: an existing branch: epsilon holds the base"; fi
}

_ts_f2
cd "$CORE" || exit 2
finish
