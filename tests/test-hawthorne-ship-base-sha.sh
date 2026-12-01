#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and the stub's own code
# core-0-6-1 T6 (tasks.md T5; R20; design §8 FB-2): `hawthorne next` gives a `start` field: the stacked branch when the
# spec has one (--from), else the run's base_sha, the base's commit when the run started (in a workspace a per-repo
# object, {"<repo>": "<sha>"}, from base_sha's "<repo> <sha>" lines). The Hawthorne skill cuts a new ship branch from
# `<start>`, never from the base by name. `from` is unchanged.
# Each run is started for real (`hawthorne start`, HAWTHORNE_BACKEND=nohup) on scratch copies of both mocks, under
# tests/lib.sh's HOME, the core by path. A stub `claude` first on PATH plays the lead's first segment: it runs
# `hawthorne next` and keeps its JSON, moves the base by one commit in each repo the test names (commit-tree and
# update-ref: the tree stays clean), runs `hawthorne next` again, then asks the run to stop.
# - next.start equals the run file's base_sha, which is the base's commit before start (web: a string);
# - the base moved after start: the second next.start is the same, and the base is elsewhere;
# - a workspace: next.start is an object with one key a repo, each the repo's base commit at start, equal to base_sha's
#   lines;
# - --from <slug>=stage-one: next.start is "stage-one";
# - next.from is null without --from and "stage-one" with it, as in 0.6.0;
# - the skill, rendered on both mocks (and on the web mock with AGENT_ISOLATION none and caller): it says
#   `git switch -c <ship> <start>`, and never `git switch -c <ship> <base>`.
# Synthetic data only. Scratch branches: trunk, stage-one. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
cleanup() { local f; for f in "$WORK"/c/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export TZ=UTC HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW HAWTHORNE_NOTIFY
export HW_BIN="$CORE/bin/hawthorne"
KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
SLUG=start-demo
bail() { echo "Bail out! $*"; exit 2; }

# ---- The stub lead, and the kits' verify commands -------------------------------------------------------------------
mkdir -p "$HOME/.claude"
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
# The test's lead: in its first segment, next, move the base (the repos in $STUB_DIR/move-base), next again, stop.
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
last=${*: -1}
if [[ "$last" == "/hawthorne "* && -d .agent/hawthorne && ! -f "$STUB_DIR/next-1.json" ]]; then
  "$HW_BIN" next > "$STUB_DIR/next-1.json" 2> "$STUB_DIR/next-1.err"
  if [[ -f "$STUB_DIR/move-base" ]]; then
    while IFS= read -r r; do
      c=$(git -C "$r" commit-tree -p refs/heads/trunk -m "the base moved" "refs/heads/trunk^{tree}") \
        && git -C "$r" update-ref refs/heads/trunk "$c" || echo "couldn't move the base in $r" >> "$STUB_DIR/stub.err"
    done < "$STUB_DIR/move-base"
  fi
  "$HW_BIN" next > "$STUB_DIR/next-2.json" 2> "$STUB_DIR/next-2.err"
fi
[[ "$last" == "/hawthorne "* && -d .agent/hawthorne ]] && printf 'stopped\n' > .agent/hawthorne/stop
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
cat > "$WORK/bin/mock-verify" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == diff ]]; then mkdir -p .agent; printf '# Change report: LOW\n' > .agent/change-report.md; echo "VERIFY diff: report written"; exit 0; fi
echo "VERIFY ${1:-fast}: PASS (1 steps)"
EOF
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
KW="$CORE/tests/mocks/web/kit/adapter.conf" KSP="$CORE/tests/mocks/workspace/kit/adapter.conf"

hw() {  # hw <args...>: hawthorne in $P with $A and this case's STUB_DIR
  out=$(cd "$P" && env KIT_ADAPTER="$A" STUB_DIR="$SD" "$HW_BIN" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
wait_finished() {
  local i; for (( i = 0; i < 600; i++ )); do [[ ! -f "$P/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$P"/.agent/hawthorne/supervise-*.log 2>/dev/null); bad "the run in $P never finished"; return 1
}
spec_files() {  # spec_files <specs dir>
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- goal: the first part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$1/$SLUG/plan.md"
}
setup() {  # setup <mock> <case> [init flags...]: P, A, SD, REPOS; the spec approved, preflight, init, overlay, approve
  local m=$1 c=$2 r; shift 2
  SD="$WORK/stub/$m-$c"; mkdir -p "$SD"; P="$WORK/c/$m-$c"; REPOS=()
  if [[ "$m" == web ]]; then
    A=$KW; new_git "$P" trunk; mkdir -p "$P/.kit"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    spec_files "$P/docs/specs"; ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
    git -C "$P" add .kit docs || bail "git add in $P"
    git -C "$P" commit -q -m "kit and spec" || bail "git commit in $P"
    REPOS=("$P")
  else
    A=$KSP; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; REPOS+=("$P/src/$r"); done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then bail "$P is inside a git repo on this machine"; fi
    spec_files "$P/specs"; ks init "$SLUG"; ks sync "$SLUG"; ks set "$SLUG" phase approved
  fi
  for r in "${REPOS[@]}"; do  # stage-one: the branch a stacked spec starts from
    git -C "$r" branch stage-one trunk || bail "git branch in $r"
    printf '%s\n' "$r" >> "$SD/repos"
  done
  hw preflight "$SLUG"; code "fixture ($m, $c): preflight" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md" "$@"; code "fixture ($m, $c): init" 0
  hw dry-run; code "fixture ($m, $c): dry run" 0
  hw overlay; code "fixture ($m, $c): overlay" 0
  hw approve; code "fixture ($m, $c): approve" 0
}
bases() {  # the base's commit in each repo: a sha (web), or {"<repo>": sha} (workspace)
  local r
  if [[ "$M" == web ]]; then git -C "$P" rev-parse refs/heads/trunk; return; fi
  for r in "${REPOS[@]}"; do printf '%s %s\n' "${r#"$P"/}" "$(git -C "$r" rev-parse refs/heads/trunk)"; done \
    | jq -Rn -S -c '[inputs | split(" ") | {(.[0]): .[1]}] | add'
}
go() {  # go: start the run, wait for it, and check the stub's two nexts were read
  hw start; code "fixture ($M, $C): start" 0
  wait_finished
  [[ -s "$SD/next-1.json" && -s "$SD/next-2.json" ]] \
    || { out="stub: $(cat "$SD"/*.err 2>/dev/null)"; bad "fixture ($M, $C): the lead ran hawthorne next twice"; return 1; }
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current").json"
  eq "fixture ($M, $C): the first next is a task" "$(jq -r .action "$SD/next-1.json" 2>&1)" task
  return 0
}
startof() { jq -S -c '.start' "$SD/$1" 2>&1; }  # startof <next file>: its start, as compact JSON

for M in web ws; do
  # ---- no --from: start is base_sha, and stays there when the base moves ------------------------------------------
  C=base; setup "$M" "$C"
  B0=$(bases)
  cp "$SD/repos" "$SD/move-base"
  go || continue
  if [[ "$M" == web ]]; then bsha=$(jq -c '.base_sha' "$J"); want=$(jq -c -n --arg b "$B0" '$b')
  else bsha=$(jq -r '.base_sha' "$J" | jq -Rn -S -c '[inputs | select(. != "") | split(" ") | {(.[0]): .[1]}] | add'); want=$B0; fi
  eq "fixture ($M): the run's base_sha is the base before start" "$bsha" "$want"
  eq "R20 ($M): next.start equals base_sha" "$(startof next-1.json)" "$want"
  if [[ "$M" == ws ]]; then
    eq "R20 (ws): next.start is an object with one key a repo" "$(jq -c '.start | if type == "object" then keys else type end' "$SD/next-1.json" 2>&1)" '["src/pkga","src/pkgb"]'
  else
    eq "R20 (web): next.start is a string" "$(jq -r '.start | type' "$SD/next-1.json" 2>&1)" string
  fi
  B1=$(bases)
  if [[ "$B1" != "$B0" ]]; then ok; else out="$B1"; bad "fixture ($M): the stub moved the base"; fi
  eq "R20 ($M): the base moved after start, and next.start doesn't change" "$(startof next-2.json)" "$want"
  eq "R20 ($M): next.from is null without --from, as in 0.6.0" "$(jq -c '.from' "$SD/next-1.json" 2>&1)" null

  # ---- --from: start is the stacked branch ----------------------------------------------------------------------------
  C=from; setup "$M" "$C" --from "$SLUG=stage-one"
  go || continue
  eq "R20 ($M): with --from, next.start is the stacked branch" "$(jq -c '.start' "$SD/next-1.json" 2>&1)" '"stage-one"'
  eq "R20 ($M): with --from, next.from is the branch, as in 0.6.0" "$(jq -c '.from' "$SD/next-1.json" 2>&1)" '"stage-one"'
done

# ---- The skill: cut a new ship branch from <start>, never from the base by name ------------------------------------
mkdir -p "$WORK/render"
KW_NONE=$(mkkit web-none web AGENT_ISOLATION=none)
KW_CALLER=$(mkkit web-caller web AGENT_ISOLATION=caller)
for v in "web:$KW" "web-none:$KW_NONE" "web-caller:$KW_CALLER" "workspace:$KSP"; do
  name=${v%%:*} a=${v#*:}
  out=$(cd "$WORK/render" && KIT_ADAPTER="$a" "$KI" render "$CORE/skills/hawthorne/SKILL.md" 2>&1); rc=$?
  code "skill ($name): kit-info render exits 0" 0
  out=$(grep -n 'git switch' <<<"$out")  # the lines that cut or switch branches, so a failure shows only those
  has "R20 skill ($name): a new ship branch is cut from <start>" 'git switch -c <ship> <start>'
  hasnt "R20 skill ($name): never from the base by name" 'git switch -c <ship> <base>'
done

finish
