#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016,SC2031  # single quotes hold jq and stub scripts; campaign.sh, sourced in a subshell, sets ROOT
# core-0-9-0-notify T2 (K-11; R7, R8, R9, R10): a stage bullet `- Stack: <a> on <b>` is linted, stored per stage as
# `.stack: [{slug, on}]`, and turned into `hawthorne init --from <a>=<the branch --ship <b>=… names>` by `moab prep`.
# - R7: `moab lint` refuses, one FAIL line a problem, `<stage>: Stack: <a> on <b>: <why>`: <a> or <b> not in that
#   stage's Covers, a on a, <a> in two bullets, <b> after <a> in Covers, a cycle, and a bullet that isn't exactly
#   `<slug> on <slug>` (two or four words, another middle word, a word that isn't a spec slug). Each refusal has its
#   nearest neighbour that lints clean (a chain is not a cycle; the label's case doesn't matter). `moab init` and the
#   user's approve command refuse a campaign lint refuses; approval of a stage not started stores the new bullet.
#   An indented `- Stack:` under `- Exit criteria:` stays an exit criterion.
# - R8: prep passes `--from <a>=<b's --ship branch>` in <a>'s place in the loop, and no other `--from` for <a>; with
#   --stack, <a> keeps the bullet's and every other spec gets the earlier stage's branch. Read from what a recording
#   stub `hawthorne` was given (a shadow core: bin/moab copied, bin/hawthorne the stub, everything else linked).
# - R9 [PROPERTY]: for generated stages without a bullet (no `stack` key, or `[]`; covers of 1 to 4 specs, task
#   subsets, with and without --stack, a refusal included), prep gives `hawthorne` exactly what a copy of 0.8.3's loop
#   (stage.sh:136-148, kept below) computes. SEED=<n> replays; N=<n> sets the cases per mock (at least 100 must run).
# - R10: the template holds the bullet in a comment under S1's bullets, the bare template still fails lint, and
#   mb_parse gives 0.8.3's JSON (a copy kept below) plus `stack` on every stage, for a campaign with every label.
# - End to end: prep with a bullet and the real `hawthorne init`: the run file's `from` for <a> is <b>'s ship branch,
#   which doesn't exist yet.
# Red until T2 lands: every R7 refusal, R8, the stored `stack`, the template line, the end-to-end `from`. Green before
# and after (pinned): the clean neighbours, R9, the parse and state equality with 0.8.3 (stack aside).
# Both mock kits, under $WORK, the core by path, a fake clock; no git history needed. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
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
export HAWTHORNE_BACKEND=nohup HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_REC="$WORK/rec"
MB="$CORE/bin/moab" KST="$CORE/bin/kit-status" SC="$WORK/stubcore"
SEED=${SEED:-9029} N=${N:-60}
_ts_bail() { echo "Bail out! $*"; printf '%s\n' "$out" | head -n 40; exit 2; }
mkdir -p "$HOME/.claude" "$STUB_REC"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"

# ---- Stubs -----------------------------------------------------------------------------------------------------------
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
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*

# The shadow core: moab reads CORE_HOME from its own path, so its copy calls the stub hawthorne beside it. Everything
# else is a link to the core under test, so the lib it sources is the one being tested.
_ts_stubcore() {
  local e n
  mkdir -p "$SC/bin" || _ts_bail "can't make the shadow core"
  while IFS= read -r -d '' e; do
    n=${e##*/}; [[ "$n" == bin || "$n" == .git ]] && continue
    ln -s "$e" "$SC/$n" || _ts_bail "can't link $n"
  done < <(find "$CORE" -mindepth 1 -maxdepth 1 -print0)
  while IFS= read -r -d '' e; do
    n=${e##*/}; [[ "$n" == moab || "$n" == hawthorne ]] && continue
    ln -s "$e" "$SC/bin/$n" || _ts_bail "can't link bin/$n"
  done < <(find "$CORE/bin" -mindepth 1 -maxdepth 1 -print0)
  cp "$CORE/bin/moab" "$SC/bin/moab" || _ts_bail "can't copy bin/moab"
  # Each call's arguments, one a line, in $STUB_REC/<subcommand>. init fails, so prep stops there and writes nothing.
  printf '%s\n' '#!/usr/bin/env bash' 'c=${1:-}; shift' 'printf "%s\n" "$@" > "$STUB_REC/$c"' \
    'if [[ "$c" == preflight ]]; then echo "preflight: PASS (stub)"; exit 0; fi' 'echo "stub hawthorne: $c recorded"; exit 3' \
    > "$SC/bin/hawthorne"
  chmod +x "$SC/bin/hawthorne" "$SC/bin/moab"
}
_ts_stubcore

# ---- 0.8.3's code, kept for R9 and R10 -------------------------------------------------------------------------------
# lib/moab/campaign.sh:61-105 (mb_parse) as 0.8.3 has it, verbatim.
_ts_old_parse() {  # stdin: campaign.md → 0.8.3's JSON
  jq -Rs '
    def trim: sub("^\\s+"; "") | sub("\\s+$"; "");
    def secname: ascii_downcase | trim
      | if startswith("goal") then "goal" elif startswith("definition of done") or . == "done" then "done"
        elif startswith("scope") then "limits" elif startswith("budget") then "budget" elif startswith("option") then "options"
        elif startswith("stage") then "stages" elif startswith("risk") then "risks" elif startswith("rollback") then "rollback"
        elif startswith("delegation") then "delegation" elif startswith("decision") then "decisions" else "other:" + . end;
    def bullets: [.[] | select(test("^\\s*[-*] ")) | sub("^\\s*[-*] +"; "") | trim];
    def kv: [.[] | select(test("^\\s*[-*]?\\s*[A-Za-z_ ]+\\s*[:=]")) | sub("^\\s*[-*]?\\s*"; "")
             | capture("^(?<k>[A-Za-z_ ]+?)\\s*[:=]\\s*(?<v>.*)$") | {key: (.k | ascii_downcase | gsub(" "; "_")), value: (.v | trim)}] | from_entries;
    def num: if . == null or . == "" then null else (sub("^\\$"; "") | sub("\\s.*$"; "") | tonumber? // "bad") end;
    split("\n")
    | reduce .[] as $l ({title: null, sec: null, sections: {}, stages: []};
        if .title == null and ($l | test("^# ")) then .title = ($l | sub("^# +"; "") | sub("^[Cc]ampaign: *"; "") | trim)
        elif ($l | test("^## ")) then .sec = ($l | sub("^## +"; "") | secname)
        elif .sec == "stages" and ($l | test("^### ")) then .stages += [{head: ($l | sub("^### +"; "") | trim), lines: []}]
        elif .sec == "stages" and (.stages | length) > 0 then .stages[-1].lines += [$l]
        elif .sec != null then .sections[.sec] = ((.sections[.sec] // []) + [$l])
        else . end)
    | .sections as $s
    | ($s.budget // [] | kv) as $b
    | {
        title,
        sections: ($s | keys),
        goal: (($s.goal // []) | join("\n") | trim), done: (($s.done // []) | join("\n") | trim),
        limits: (($s.limits // []) | join("\n") | trim), risks: (($s.risks // []) | join("\n") | trim),
        rollback: (($s.rollback // []) | join("\n") | trim), delegation: (($s.delegation // []) | join("\n") | trim),
        decisions: (($s.decisions // []) | join("\n") | trim),
        budget: {days: ($b.days | num), hours: (($b.hours_a_night // $b.hours) | num),
                 usd_night: (($b.usd_a_night // $b.usd_per_night) | num), usd_total: ($b.usd_total | num)},
        options: (($s.options // []) | kv),
        stages: [.stages[] | (.head | capture("^(?<id>[A-Za-z][A-Za-z0-9-]*)\\s*[:.—-]+\\s*(?<title>.*)$") // {id: null, title: .}) as $h
          | .lines as $ls
          | ([$ls | to_entries[] | select(.value | test("^\\s*[-*]\\s*exit criteria\\s*:"; "i")) | .key] | first) as $ex
          | {id: $h.id, title: ($h.title | trim),
             covers: ([$ls[] | select(test("^\\s*[-*]\\s*covers\\s*:"; "i")) | sub("^\\s*[-*]\\s*covers\\s*:\\s*"; ""; "i")] | first // ""
                      | split(";") | map(trim | select(. != "")
                      | if test(":") then {slug: (split(":")[0] | trim), tasks: (split(":")[1] | trim | [splits("[ ,]+")] | map(select(. != "")))}
                        else {slug: ., tasks: null} end)),
             deps: ([$ls[] | select(test("^\\s*[-*]\\s*depends on\\s*:"; "i")) | sub("^\\s*[-*]\\s*depends on\\s*:\\s*"; ""; "i")] | first // ""
                    | [splits("[ ,]+")] | map(select(. != "" and (ascii_downcase != "none")))),
             exit: (if $ex == null then [] else [$ls[($ex + 1):][] | select(test("^\\s{2,}[-*] ")) | sub("^\\s+[-*] +"; "") | trim] end)}]
      }'
}
# lib/moab/campaign.sh:133-137 (mb_stage_fields) as 0.8.3 has it, verbatim.
_ts_old_fields() {
  jq -c '[.stages[] | {id, title, covers, deps, exit: [.exit | to_entries[] | {n: (.key + 1), text: .value, result: null, note: null}],
     status: "pending", run: null, from: null, branches: [], prepped_at: null, started_at: null, finished_at: null,
     merged_at: null, outcome: null, parked_resolved: false}]'
}
# lib/moab/stage.sh:136-148 as 0.8.3 has them, verbatim between the marks; st, die, mb_branch_for and
# mb_delegation_file stand in for moab's. Prints what preflight and init are given, or "DIE <why>".
_ts_old_args() {  # _ts_old_args <stage> <the stage it stacks on, or "">
  (
    STATE=$ST C=demo CD="$MAIN/.agent/moab/demo" s=$1 from_stage=$2
    st() { jq "$@" "$STATE"; }
    die() { printf 'DIE %s\n' "$*"; exit 0; }
    mb_branch_for() { local s; s=$(tr '[:upper:]' '[:lower:]' <<<"$1"); echo "${PREFIX}${C}-${s}-${2}"; }
    mb_delegation_file() { echo "$CD/delegation-$1.md"; }
    # ---- 0.8.3, from here
    local -a slugs=() args=(); local slug tasks b fb
    while IFS=$'\t' read -r slug tasks; do
      slugs+=("$slug"); b=$(mb_branch_for "$s" "$slug"); args+=(--ship "$slug=$b")
      [[ "$tasks" == "-" ]] || args+=(--only "$slug=$tasks")
      if [[ -n "$from_stage" ]]; then
        fb=$(st -r --arg d "$from_stage" --arg sl "$slug" '.stages[] | select(.id == $d) | (.branches | map(select(.slug == $sl)) | first | .branch) // (if (.branches | length) == 1 then .branches[0].branch else empty end)')
        [[ -n "$fb" ]] || die "$from_stage has several branches and none for $slug: $s can't be stacked on it"
        args+=(--from "$slug=$fb")
      fi
    done < <(st -r --arg s "$s" '.stages[] | select(.id == $s) | .covers[] | [.slug, (if .tasks then (.tasks | join(",")) else "-" end)] | @tsv')
    local deleg budget; deleg=$(mb_delegation_file "$s"); budget=$(st -r '.budget.hours * 60 | floor')m
    args+=(--budget "$budget" --delegation-file "$deleg" --campaign "$C/$s")
    [[ "$(st -r '.budget.usd_night // ""')" == "" ]] || args+=(--max-usd "$(st -r .budget.usd_night)")
    # ---- to here
    printf 'preflight\n'; printf '%s\n' "${slugs[@]}"; printf 'init\n'; printf '%s\n' "${slugs[@]}" "${args[@]}"
  )
}
_ts_new_parse() { ( . "$CORE/lib/moab/campaign.sh" && mb_parse ); }   # stdin: campaign.md
_ts_new_fields() { ( . "$CORE/lib/moab/campaign.sh" && mb_stage_fields ); }

# ---- The mocks ---------------------------------------------------------------------------------------------------------
_ts_spec() {  # _ts_spec <slug>: one task, approved
  local d="$ROOT/$SPECS/$1"; mkdir -p "$d"
  printf '# %s\n\nSomething small.\n' "$1" > "$d/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally%s\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally%s |\n' \
    "$SUF" "$VCMD" "$SUF" > "$d/plan.md"
  _ts_must "$KST" init "$1"; _ts_must "$KST" sync "$1"; _ts_must "$KST" set "$1" phase approved
}
_ts_must() { run "$@"; [[ "$rc" == 0 ]] || _ts_bail "fixture ($M): exit $rc from $*"; }
_ts_mock() {  # _ts_mock web|workspace: M, ROOT, MAIN, SPECS, PREFIX, REPOS, and the specs alpha and beta
  local p
  M=$1; export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  PREFIX=$(sed -n 's/^BRANCH_PREFIX=//p' "$KIT_ADAPTER"); PREFIX=${PREFIX:-ship/}
  if [[ "$M" == web ]]; then
    ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
    SPECS=docs/specs SUF="" VCMD="mock-verify fast" REPOS=("$ROOT")
    mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
    git init -q --bare "$ROOT.remote.git"; git remote add origin "$ROOT.remote.git"
  else
    ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
    SPECS=specs SUF=" in pkga" VCMD="ws-verify quick" REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb")
    printf 'BASE_BRANCH=main\n' > .wskit/kit.conf; echo "$STUB_LOGIN_EXPIRES" > .wskit/credential
    for p in pkga pkgb; do
      new_git "src/$p"; printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
      git init -q --bare "$ROOT/src/$p.remote.git"; git -C "src/$p" remote add origin "$ROOT/src/$p.remote.git"; git -C "src/$p" push -q -u origin main
    done
    if git -C "$ROOT" rev-parse --show-toplevel >/dev/null 2>&1; then _ts_bail "$ROOT is inside a git repo on this machine"; fi
  fi
  MAIN=$ROOT
  _ts_spec alpha; _ts_spec beta
}

# ---- campaign.md -------------------------------------------------------------------------------------------------------
# Two stages. S1: Covers $C1, then the lines $X1 before its exit criteria, and $E1 after its one indented criterion.
# S2: Covers $C2, then $X2.
_ts_reset() { C1="alpha; beta; gamma" X1="" E1="" C2="delta; epsilon" X2=""; }
_ts_md() {  # _ts_md <campaign>
  local d="$ROOT/$SPECS/$1"; mkdir -p "$d"
  {
    printf '# Campaign: Stack demo\n\n## Goal\nTwo specs that share files run in one night.\n\n## Definition of done\n- %s passes on the base.\n\n' "$VCMD"
    printf '## Scope limits\n- Never touch the billing package.\n\n## Budget\n- Days: 5\n- Hours a night: 2\n\n## Stages\n\n'
    printf '### S1: Shared files\n- Covers: %s\n- Depends on: none\n' "$C1"
    [[ -z "$X1" ]] || printf '%s\n' "$X1"
    printf -- '- Exit criteria:\n  - the tasks are done\n'
    [[ -z "$E1" ]] || printf '%s\n' "$E1"
    printf '\n### S2: The rest\n- Covers: %s\n- Depends on: S1\n' "$C2"
    [[ -z "$X2" ]] || printf '%s\n' "$X2"
    printf -- '- Exit criteria:\n  - the tasks are done\n\n'
    printf '## Risks\n| risk | likelihood | impact | mitigation |\n|---|---|---|---|\n| a stage overruns | medium | low | split it |\n\n'
    printf '## Rollback\nRevert the reviews.\n\n## Delegation\n### May decide\n- Naming inside the specs.\n### Must park\n- Schema, auth, new dependencies.\n\n## Decisions up front\nNone.\n'
  } > "$d/campaign.md"
}
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
_ts_fails() { FL=$(grep '^FAIL  ' <<<"$out" | sed 's/^FAIL  //' | LC_ALL=C sort); }

# ---- End to end: the real hawthorne init ----------------------------------------------------------------------------
_ts_e2e() {
  local L="end to end ($M)" id rj want r
  _ts_reset; C1="alpha; beta" X1="- Stack: beta on alpha"; _ts_md e2e
  if [[ "$M" == web ]]; then
    if ! { git -C "$ROOT" add .kit docs && git -C "$ROOT" commit -qm "kit, specs and campaign" && git -C "$ROOT" push -q -u origin main; }; then
      _ts_bail "can't commit the fixture ($M)"
    fi
  fi
  run "$MB" init e2e; code "$L: init exits 0" 0
  run "$MB" approve e2e; code "$L: the user's approval exits 0" 0
  run timeout 120 "$MB" prep e2e </dev/null
  code "$L: prep exits 0" 0
  id=$(cat "$ROOT/.agent/hawthorne/current" 2>/dev/null); rj="$ROOT/.agent/hawthorne/run-$id.json"
  if [[ -z "$id" || ! -f "$rj" ]]; then bad "$L: prep wrote a run file"; return 0; fi
  want="${PREFIX}e2e-s1-alpha"
  eq "$L: the run file's from for beta is alpha's ship branch" "$(jq -r '.specs[] | select(.slug == "beta") | .from' "$rj" 2>&1)" "$want"
  eq "$L: which is the branch alpha ships on" "$(jq -r '.specs[] | select(.slug == "alpha") | .ship' "$rj" 2>&1)" "$want"
  eq "$L: alpha starts from the base" "$(jq -r '.specs[] | select(.slug == "alpha") | .from' "$rj" 2>&1)" null
  eq "$L: beta ships on its own branch" "$(jq -r '.specs[] | select(.slug == "beta") | .ship' "$rj" 2>&1)" "${PREFIX}e2e-s1-beta"
  for r in "${REPOS[@]}"; do
    if git -C "$r" rev-parse --verify -q "refs/heads/$want" >/dev/null; then bad "$L: $want doesn't exist yet in ${r##*/}"; else ok; fi
  done
  eq "$L: the campaign's state records it" \
    "$(jq -r '.stages[0].branches[] | select(.slug == "beta") | .from' "$ROOT/.agent/moab/e2e/campaign.json" 2>&1)" "$want"
}

# ---- R7: lint -------------------------------------------------------------------------------------------------------
_ts_refuses() {  # _ts_refuses <label> <the FAIL lines wanted, exactly>
  _ts_md lint; run "$MB" lint lint; _ts_fails
  code "$1: lint exits 1" 1
  eq "$1: the FAIL lines" "$FL" "$(LC_ALL=C sort <<<"$2")"
}
_ts_refuses_has() {  # _ts_refuses_has <label> <ERE one FAIL line must match>: every FAIL line is about a Stack bullet
  _ts_md lint; run "$MB" lint lint; _ts_fails
  code "$1: lint exits 1" 1
  out=$FL; has "$1: a FAIL line" "$2"
  out=$(grep -v '^S1: Stack: ' <<<"$FL"); eq "$1: and every FAIL line names S1 and a Stack bullet" "$out" ""
}
_ts_clean() {  # _ts_clean <label>
  _ts_md lint; run "$MB" lint lint; _ts_fails
  code "$1: lint exits 0" 0
  eq "$1: no FAIL line" "$FL" ""
}
_ts_lint_cases() {
  local L="R7 ($M)" two
  _ts_reset; _ts_clean "$L: no bullet"
  _ts_reset; X1="- Stack: delta on alpha"; _ts_refuses "$L: <a> not in Covers" "S1: Stack: delta on alpha: delta isn't in Covers"
  _ts_reset; X1="- Stack: gamma on alpha"; _ts_clean "$L: neighbour, <a> in Covers"
  _ts_reset; X1="- Stack: beta on delta"; _ts_refuses "$L: <b> not in Covers" "S1: Stack: beta on delta: delta isn't in Covers"
  _ts_reset; X1="- Stack: beta on alpha"; _ts_clean "$L: neighbour, <b> in Covers"
  two=$'S1: Stack: delta on epsilon: delta isn\'t in Covers\nS1: Stack: delta on epsilon: epsilon isn\'t in Covers'
  _ts_reset; X1="- Stack: delta on epsilon"; _ts_refuses "$L: neither in Covers, one line each" "$two"
  _ts_reset; X2="- Stack: epsilon on alpha"; _ts_md lint; run "$MB" lint lint; _ts_fails
  code "$L: <b> only in another stage's Covers: lint exits 1" 1
  eq "$L: <b> only in another stage's Covers: S2 is named" "$FL" "S2: Stack: epsilon on alpha: alpha isn't in Covers"
  _ts_reset; X2="- Stack: epsilon on delta"; _ts_clean "$L: neighbour, S2's bullet on S2's spec"
  _ts_reset; X1="- Stack: beta on beta"; _ts_refuses "$L: a on a" "S1: Stack: beta on beta: a spec can't stack on itself"
  _ts_reset; X1=$'- Stack: gamma on alpha\n- Stack: gamma on beta'
  _ts_refuses_has "$L: <a> in two bullets" '^S1: Stack: gamma on (alpha|beta): gamma is stacked twice$'
  _ts_reset; X1=$'- Stack: gamma on alpha\n- Stack: gamma on alpha'
  _ts_refuses_has "$L: the same bullet twice" '^S1: Stack: gamma on alpha: gamma is stacked twice$'
  _ts_reset; X1=$'- Stack: gamma on alpha\n- Stack: beta on alpha'; _ts_clean "$L: neighbour, two bullets on one <b>"
  _ts_reset; X1="- Stack: alpha on beta"; _ts_refuses "$L: <b> after <a> in Covers" "S1: Stack: alpha on beta: beta comes after alpha in Covers"
  _ts_reset; C1="beta; alpha; gamma" X1="- Stack: alpha on beta"; _ts_clean "$L: neighbour, <b> before <a> in Covers"
  _ts_reset; X1=$'- Stack: beta on alpha\n- Stack: alpha on beta'
  _ts_refuses_has "$L: a cycle of two" '^S1: Stack: (beta on alpha|alpha on beta): a cycle$'
  _ts_reset; X1=$'- Stack: beta on alpha\n- Stack: gamma on beta\n- Stack: alpha on gamma'
  _ts_refuses_has "$L: a cycle of three" '^S1: Stack: (beta on alpha|gamma on beta|alpha on gamma): a cycle$'
  _ts_reset; X1=$'- Stack: beta on alpha\n- Stack: gamma on beta'; _ts_clean "$L: neighbour, a chain"
  _ts_reset; X1="- Stack: beta alpha"; _ts_refuses "$L: two words" "S1: Stack: beta alpha: needs <spec> on <spec>"
  _ts_reset; X1="- Stack: beta on alpha now"; _ts_refuses "$L: four words" "S1: Stack: beta on alpha now: needs <spec> on <spec>"
  _ts_reset; X1="- Stack: beta onto alpha"; _ts_refuses "$L: another middle word" "S1: Stack: beta onto alpha: needs <spec> on <spec>"
  _ts_reset; X1="- Stack: Beta on alpha"; _ts_refuses "$L: not a spec slug" "S1: Stack: Beta on alpha: needs <spec> on <spec>"
  _ts_reset; X1="- Stack: beta on -alpha"; _ts_refuses "$L: not a spec slug, <b>" "S1: Stack: beta on -alpha: needs <spec> on <spec>"
  _ts_reset; X1="- stack: beta on alpha"; _ts_clean "$L: neighbour, the label in lower case"
  _ts_reset; X1="- STACK: beta on alpha"; _ts_clean "$L: neighbour, the label in capitals"
  _ts_reset; C1="alpha; b.two_x" X1="- Stack: b.two_x on alpha"; _ts_clean "$L: neighbour, a slug with . and _"
  _ts_reset; C1="alpha: T1 T2; beta; gamma: T3" X1="- Stack: gamma on alpha"; _ts_clean "$L: neighbour, Covers with task subsets"
  _ts_reset; X1=$'- Stack: beta on alpha\n- Stack: gamma on delta'
  _ts_refuses "$L: one bad bullet of two is the one named" "S1: Stack: gamma on delta: delta isn't in Covers"
  # Indented under the exit criteria, a bullet that would be refused is an exit criterion.
  _ts_reset; E1="  - Stack: beta on beta"; _ts_clean "$L: an indented Stack: under Exit criteria"
  out=$(_ts_new_parse < "$ROOT/$SPECS/lint/campaign.md" 2>&1)
  eq "$L: it stays an exit criterion" "$(jq -c '.stages[0].exit' <<<"$out" 2>&1)" '["the tasks are done","Stack: beta on beta"]'
  eq "$L: and adds no stack entry" "$(jq -c '.stages[0].stack' <<<"$out" 2>&1)" '[]'
}

# R7: init and the user's approve command refuse what lint refuses; approval of a stage not started stores the bullet.
_ts_approve_cases() {
  local L="R7 ($M)" st="$ROOT/.agent/moab/appr/campaign.json" st2="$ROOT/.agent/moab/appr2/campaign.json" before
  _ts_reset; X1="- Stack: beta on beta"; _ts_md appr2
  run "$MB" init appr2; _ts_fails
  code "$L: init refuses a bullet lint refuses: exit 2" 2
  eq "$L: init names it" "$FL" "S1: Stack: beta on beta: a spec can't stack on itself"
  if [[ -e "$st2" ]]; then bad "$L: and writes no state"; else ok; fi
  st2="$ROOT/.agent/moab/appr3/campaign.json"
  _ts_reset; X1="- Stack: beta on alpha"; _ts_md appr3
  run "$MB" init appr3; code "$L: neighbour, init with a good bullet: exit 0" 0
  eq "$L: init stores it" "$(jq -S -c '.stages[0].stack' "$st2" 2>&1)" '[{"on":"alpha","slug":"beta"}]'
  eq "$L: and an empty stack for a stage without one" "$(jq -c '.stages[1].stack' "$st2" 2>&1)" '[]'

  _ts_reset; _ts_md appr; run "$MB" init appr; code "$L: no bullet: init exits 0" 0
  eq "$L: no bullet: an empty stack" "$(jq -c '[.stages[].stack]' "$st" 2>&1)" '[[],[]]'
  out=$(jq -S -c '.stages | map(del(.stack))' "$st" 2>&1)
  eq "R10 ($M): init's stages are 0.8.3's, stack aside" "$out" "$(_ts_old_parse < "$ROOT/$SPECS/appr/campaign.md" | _ts_old_fields | jq -S -c .)"
  run "$MB" approve appr; code "$L: no bullet: the user's approval exits 0" 0
  X1="- Stack: beta on beta"; _ts_md appr; before=$(cat "$st")
  run "$MB" approve appr; _ts_fails
  code "$L: approve refuses a bullet lint refuses: exit 2" 2
  eq "$L: approve names it" "$FL" "S1: Stack: beta on beta: a spec can't stack on itself"
  hasF "$L: and approves nothing" "nothing is approved"
  eq "$L: the state is unchanged" "$(cat "$st")" "$before"
  X1="- Stack: beta on alpha"; _ts_md appr
  run "$MB" approve appr; code "$L: neighbour, approve with a good bullet: exit 0" 0
  eq "$L: re-approval of a stage not started stores the bullet" "$(jq -S -c '.stages[0].stack' "$st" 2>&1)" '[{"on":"alpha","slug":"beta"}]'
  eq "$L: and the approval is of campaign.md as it is now" "$(jq -r .approved.sha "$st" 2>&1)" \
    "$(sha256sum "$ROOT/$SPECS/appr/campaign.md" | cut -d' ' -f1)"
}

# ---- R8 and R9: what prep gives hawthorne ---------------------------------------------------------------------------
# jq: stage(<id>; <covers: slugs or {slug, tasks}>; <deps>; <status>; <merged>; <branches: [slug, branch] pairs>)
STAGE='def stage($id; $covers; $deps; $status; $merged; $branches):
  ($status == "finished") as $fin
  | {id: $id, title: "Part \($id)", covers: [$covers[] | if type == "string" then {slug: ., tasks: null} else . end], deps: $deps,
     exit: [{n: 1, text: "the tasks are done", result: (if $fin then "pass" else null end), note: null}],
     status: $status, run: (if $fin then "r-\($id)" else null end), from: null,
     branches: [$branches[] | {slug: .[0], branch: .[1], from: null}],
     prepped_at: (if $fin then $now - 9000 else null end), started_at: (if $fin then $now - 8000 else null end),
     finished_at: (if $fin then $now - 7200 else null end), merged_at: (if $merged then $now - 5000 else null end),
     outcome: (if $fin then {stop_reason: "all-done", total: 1, done: 1, parked: 0, decisions: [], spent_usd: 0, used_seconds: 60} else null end),
     parked_resolved: false};'
_ts_base() {  # the demo campaign, approved, with no stages: $BASE
  _ts_reset; _ts_md demo; _ts_must "$MB" init demo
  ST="$ROOT/.agent/moab/demo/campaign.json" BASE="$WORK/base-$M.json"
  jq --arg sha "$(sha256sum "$ROOT/$SPECS/demo/campaign.md" | cut -d' ' -f1)" --argjson now "$T0" \
    '.status = "approved" | .approved = {sha: $sha, at: ($now - 600)} | .stages = []' "$ST" > "$BASE" || _ts_bail "can't write the base state ($M)"
}
_ts_state() {  # _ts_state <jq: the stages array> [<jq: the budget>]
  jq --argjson now "$T0" "$STAGE .stages = ($1) | .budget = (${2:-.budget})" "$BASE" > "$ST" || _ts_bail "can't write the state: $1"
}
_ts_prep() {  # _ts_prep <campaign> <args...>: prep through the stub; GOT is what preflight and init were given, or DIE <why>
  rm -f "$STUB_REC"/*
  run timeout 60 "$SC/bin/moab" prep "$@" </dev/null
  if [[ -f "$STUB_REC/preflight" ]]; then
    GOT=$(printf 'preflight\n%s\ninit\n%s' "$(cat "$STUB_REC/preflight")" "$(cat "$STUB_REC/init" 2>&1)")
  else GOT="DIE ${out#moab: }"; fi
}
_ts_init_args() { sed -n '/^init$/,$p' <<<"$GOT" | tail -n +2; }
_ts_tail() {  # _ts_tail <campaign> <stage>: the arguments after the loop's, as 0.8.3 gives them (2 hours, no USD cap)
  printf '%s\n' --budget 120m --delegation-file "$MAIN/.agent/moab/$1/delegation-$2.md" --campaign "$1/$2"
}
_ts_prep_cases() {
  local L="R8 ($M)" P=$PREFIX want
  # Through campaign.md: init, the user's approval, prep.
  _ts_reset; X1="- Stack: gamma on alpha"; _ts_md flow
  run "$MB" init flow; code "$L: from campaign.md: init exits 0" 0
  run "$MB" approve flow; code "$L: from campaign.md: the user's approval exits 0" 0
  _ts_prep flow
  want=$(printf '%s\n' alpha beta gamma --ship "alpha=${P}flow-s1-alpha" --ship "beta=${P}flow-s1-beta" --ship "gamma=${P}flow-s1-gamma" \
    --from "gamma=${P}flow-s1-alpha"; _ts_tail flow S1)
  eq "$L: from campaign.md, gamma on alpha" "$(_ts_init_args)" "$want"

  _ts_base
  _ts_state '[stage("S2"; [{slug: "alpha", tasks: ["T1"]}, "beta", "gamma"]; []; "pending"; false; []) + {stack: [{slug: "gamma", on: "alpha"}, {slug: "beta", on: "alpha"}]}]'
  _ts_prep demo
  want=$(printf '%s\n' alpha beta gamma --ship "alpha=${P}demo-s2-alpha" --only alpha=T1 --ship "beta=${P}demo-s2-beta" \
    --from "beta=${P}demo-s2-alpha" --ship "gamma=${P}demo-s2-gamma" --from "gamma=${P}demo-s2-alpha"; _ts_tail demo S2)
  eq "$L: two bullets on one spec, a task subset" "$(_ts_init_args)" "$want"

  _ts_state '[stage("S2"; ["alpha", "beta", "gamma"]; []; "pending"; false; []) + {stack: [{slug: "beta", on: "alpha"}, {slug: "gamma", on: "beta"}]}]'
  _ts_prep demo
  want=$(printf '%s\n' alpha beta gamma --ship "alpha=${P}demo-s2-alpha" --ship "beta=${P}demo-s2-beta" --from "beta=${P}demo-s2-alpha" \
    --ship "gamma=${P}demo-s2-gamma" --from "gamma=${P}demo-s2-beta"; _ts_tail demo S2)
  eq "$L: a chain: each on the branch of the one it names" "$(_ts_init_args)" "$want"

  _ts_state '[stage("Night-2"; ["alpha", "beta"]; []; "pending"; false; []) + {stack: [{slug: "beta", on: "alpha"}]}]'
  _ts_prep demo
  want=$(printf '%s\n' alpha beta --ship "alpha=${P}demo-night-2-alpha" --ship "beta=${P}demo-night-2-beta" \
    --from "beta=${P}demo-night-2-alpha"; _ts_tail demo Night-2)
  eq "$L: a stage id in mixed case: the branch --ship names" "$(_ts_init_args)" "$want"

  # --stack: S1 finished and isn't merged. The bullet wins for gamma; alpha and beta stack on S1's branches.
  _ts_state '[stage("S1"; ["alpha", "beta", "gamma"]; []; "finished"; false; [["alpha", "ship/demo-s1-alpha"], ["beta", "ship/demo-s1-beta"], ["gamma", "ship/demo-s1-gamma"]]),
    stage("S2"; ["alpha", "beta", "gamma"]; ["S1"]; "pending"; false; []) + {stack: [{slug: "gamma", on: "alpha"}]}]'
  _ts_prep demo --stack
  want=$(printf '%s\n' alpha beta gamma --ship "alpha=${P}demo-s2-alpha" --from alpha=ship/demo-s1-alpha \
    --ship "beta=${P}demo-s2-beta" --from beta=ship/demo-s1-beta --ship "gamma=${P}demo-s2-gamma" --from "gamma=${P}demo-s2-alpha"; _ts_tail demo S2)
  eq "$L: --stack: the bullet wins for gamma, the others stack on S1" "$(_ts_init_args)" "$want"
  out=$(_ts_init_args | awk 'p && /^gamma=/ {n++} {p = ($0 == "--from")} END {print n + 0}')
  eq "$L: --stack: one --from for gamma" "$out" 1
  # S1 kept one branch, for a spec this stage doesn't cover: the others take it, gamma still takes the bullet's.
  _ts_state '[stage("S1"; ["zeta"]; []; "finished"; false; [["zeta", "ship/demo-s1-zeta"]]),
    stage("S2"; ["alpha", "gamma"]; ["S1"]; "pending"; false; []) + {stack: [{slug: "gamma", on: "alpha"}]}]'
  _ts_prep demo --stack
  want=$(printf '%s\n' alpha gamma --ship "alpha=${P}demo-s2-alpha" --from alpha=ship/demo-s1-zeta \
    --ship "gamma=${P}demo-s2-gamma" --from "gamma=${P}demo-s2-alpha"; _ts_tail demo S2)
  eq "$L: --stack on a stage with one branch" "$(_ts_init_args)" "$want"

  # A stage without a stack key (a campaign approved before 0.9.0) and one with an empty stack: as 0.8.3.
  L="R9 ($M)"
  _ts_state '[stage("S2"; ["alpha", "beta", "gamma"]; []; "pending"; false; [])]'
  _ts_prep demo
  eq "$L: no stack key: as 0.8.3" "$GOT" "$(_ts_old_args S2 "")"
  out=$(_ts_init_args | grep -c -- '^--from$'); eq "$L: no stack key: no --from" "$out" 0
  _ts_state '[stage("S2"; ["alpha", "beta", "gamma"]; []; "pending"; false; []) + {stack: []}]'
  _ts_prep demo
  eq "$L: an empty stack: as 0.8.3" "$GOT" "$(_ts_old_args S2 "")"
}

# R9 [PROPERTY]: generated stages without a bullet. Modes: 0 nothing before it; 1 after a merged stage; with --stack,
# after an unmerged stage holding 2 a branch per spec, 3 one branch, 4 several and none for a spec (refused).
_ts_property() {
  local seed=$1 i j k n=0 id deps mode stack_key hours usd pool covers branches stages args fs slug tasks want t
  local -a ids=(S2 S3 Night-2 b4) hs=(1 2 1.5 8 0.75) us=(null 3 2.5)
  RANDOM=$seed
  for (( i = 0; i < N; i++ )); do
    pool=(alpha b.two c_3 delta-4 e5)
    for (( j = ${#pool[@]} - 1; j > 0; j-- )); do k=$(( RANDOM % (j + 1) )); t=${pool[j]}; pool[j]=${pool[k]}; pool[k]=$t; done
    k=$(( 1 + RANDOM % 4 )); covers="" branches=""
    for (( j = 0; j < k; j++ )); do
      slug=${pool[j]}
      if (( RANDOM % 2 )); then covers+="\"$slug\","
      else
        tasks=""; for t in T1 T2 T3 T4; do (( RANDOM % 2 )) && tasks+="\"$t\","; done
        [[ -n "$tasks" ]] || tasks='"T2",'
        covers+="{slug: \"$slug\", tasks: [${tasks%,}]},"
      fi
      branches+="[\"$slug\", \"ship/demo-s1-$slug\"],"
    done
    covers="[${covers%,}]" branches="[${branches%,}]"
    id=${ids[RANDOM % ${#ids[@]}]} mode=$(( RANDOM % 5 )) stack_key=$(( RANDOM % 2 ))
    hours=${hs[RANDOM % ${#hs[@]}]} usd=${us[RANDOM % ${#us[@]}]}
    deps='["S1"]'; (( mode == 0 )) && deps='[]'
    t="stage(\"$id\"; $covers; $deps; \"pending\"; false; [])"
    (( stack_key )) && t+=" + {stack: []}"
    case "$mode" in
      0) stages="[$t]" ;;
      1) stages="[stage(\"S1\"; [\"zeta\"]; []; \"finished\"; true; [[\"zeta\", \"ship/demo-s1-zeta\"]]), $t]" ;;
      2) stages="[stage(\"S1\"; [\"zeta\"]; []; \"finished\"; false; $branches), $t]" ;;
      3) stages="[stage(\"S1\"; [\"zeta\"]; []; \"finished\"; false; [[\"zeta\", \"ship/demo-s1-zeta\"]]), $t]" ;;
      *) stages="[stage(\"S1\"; [\"zeta\"]; []; \"finished\"; false; [[\"zeta\", \"ship/demo-s1-zeta\"], [\"eta\", \"ship/demo-s1-eta\"]]), $t]" ;;
    esac
    _ts_state "$stages" "{days: 5, hours: $hours, usd_night: $usd, usd_total: null}"
    args=(demo); (( RANDOM % 2 )) && args+=(--stage "$id"); fs=""
    if (( mode >= 2 )); then args+=(--stack); fs=S1; fi
    _ts_prep "${args[@]}"
    want=$(_ts_old_args "$id" "$fs")
    eq "R9 ($M) seed $seed case $i: prep ${args[*]} on $stages" "$GOT" "$want"
    n=$(( n + 1 ))
  done
  RAN=$(( RAN + n ))
}

# ---- R10: the template and the parser -----------------------------------------------------------------------------
_ts_template_cases() {
  local L="R10" tpl="$CORE/templates/campaign.md" line n s1 ex
  line='<!-- - Stack: <spec slug> on <spec slug>   (two specs in this stage that share files: the first starts from the second'"'"'s branch) -->'
  n=$(grep -nxF -- "$line" "$tpl" | cut -d: -f1 | paste -sd' ' -)
  s1=$(grep -n '^### S1:' "$tpl" | head -n 1 | cut -d: -f1)
  ex=$(awk -v s="$s1" 'NR > s && /^- Exit criteria:/ {print NR; exit}' "$tpl")
  if [[ "$n" =~ ^[0-9]+$ ]] && (( n > s1 && n < ex )); then ok
  else out="the line at: '${n}'; S1 at $s1, its exit criteria at $ex"; bad "$L ($M): the template holds the bullet in a comment, under S1's bullets"; fi
  cd "$ROOT" || exit 2
  run "$MB" plan tmpl; code "$L ($M): plan writes the template" 0
  run "$MB" lint tmpl; code "$L ($M): the bare template still fails lint" 1
  hasnt "$L ($M): and no FAIL line is about a Stack bullet" 'Stack'
  out=$(_ts_new_parse < "$ROOT/$SPECS/tmpl/campaign.md" 2>&1)
  eq "$L ($M): the template's comment adds no stack entry" "$(jq -c '[.stages[].stack]' <<<"$out" 2>&1)" '[[],[]]'
}
_ts_every_label() {  # a campaign with every heading and label the parser reads, odd case and spacing included
  cat > "$WORK/every.md" <<'EOF'
# Campaign: Every label

<!-- a comment before the first section -->

## Goal
Everything is read.

## Definition of done
- A command passes.
- A number holds.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 7
- Hours a night: 2.5
- USD a night: $4
- USD total: 30

## Options
- UNATTENDED_NIGHTS: 2

## Stages
<!-- a note under the heading -->

### S1: Shared files
- Covers: alpha: T1 T2; beta; gamma: T3,T4
- Depends on: none
- Stack: beta on alpha
- STACK: gamma on beta
- Exit criteria:
  - alpha's tasks are done
  * beta's verify passes
  - Stack: delta on delta

### S2. The rest
* covers: delta
- DEPENDS ON: S1
- exit criteria:
  - delta is done

### Night-3 — Clean-up
- Covers: epsilon
- Depends on: S1, S2
- Exit criteria:
    - deeply indented

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the reviews.

## Delegation
### May decide
- Naming inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.

## Notes
Free text the parser files under other.
EOF
}
_ts_parse_cases() {
  local L="R10" f n new old
  _ts_every_label
  for f in "$WORK/every.md" "$CORE/templates/campaign.md" "$ROOT/$SPECS/e2e/campaign.md" "$ROOT/$SPECS/lint/campaign.md"; do
    new=$(_ts_new_parse < "$f" 2>&1) old=$(_ts_old_parse < "$f" 2>&1) n=${f#"$WORK"/}; n=${n#"$CORE"/}
    eq "$L ($M): mb_parse of $n is 0.8.3's, stack aside" "$(jq -S -c 'del(.stages[].stack)' <<<"$new" 2>&1)" "$(jq -S -c . <<<"$old" 2>&1)"
    eq "$L ($M): and every stage of $n has a stack array" "$(jq -c '[.stages[] | .stack | type]  | unique' <<<"$new" 2>&1)" '["array"]'
  done
  new=$(_ts_new_parse < "$WORK/every.md" 2>&1)
  eq "$L ($M): every label: the stacks, in the bullets' order" "$(jq -S -c '[.stages[].stack]' <<<"$new" 2>&1)" \
    '[[{"on":"alpha","slug":"beta"},{"on":"beta","slug":"gamma"}],[],[]]'
  eq "$L ($M): every label: mb_stage_fields is 0.8.3's, stack aside" "$(_ts_new_fields <<<"$new" | jq -S -c 'map(del(.stack))' 2>&1)" \
    "$(_ts_old_parse < "$WORK/every.md" | _ts_old_fields | jq -S -c . 2>&1)"
  eq "$L ($M): and keeps the stacks" "$(_ts_new_fields <<<"$new" | jq -S -c '[.[].stack]' 2>&1)" \
    '[[{"on":"alpha","slug":"beta"},{"on":"beta","slug":"gamma"}],[],[]]'
}

# ---- Run ---------------------------------------------------------------------------------------------------------------
RAN=0 MOCKN=0
echo "# R9 seed $SEED, $N cases a mock (replay: SEED=$SEED N=$N bash tests/test-moab-stack-0-9-0.sh)"
for m in web workspace; do
  _ts_mock "$m"
  _ts_e2e
  _ts_lint_cases
  _ts_approve_cases
  _ts_prep_cases
  _ts_property "$(( SEED + MOCKN ))"
  _ts_template_cases
  _ts_parse_cases
  MOCKN=$(( MOCKN + 1 ))
done
cd "$CORE" || exit 2
if (( RAN >= 100 )); then ok; else out="ran $RAN"; bad "R9: at least 100 generated stages ran"; fi
finish
