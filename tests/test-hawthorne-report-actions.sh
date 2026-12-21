#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold stub scripts, markdown with backticks, regexes and jq
# core-0-9-0-report T4 (C-34): the night's action scripts in the morning report. On both mock kits, a real short night
# (a stub lead: T1 done and merged, T2 parked, T3 waiting on T2), then scripts written by the test into ACTIONS_DIR as
# each mock sets it (kit-info get: .agent/actions in web, .agent/for-you in the workspace), with mtimes set by
# `touch -d @<epoch>` against the run's start, and `hawthorne report` run by hand on copies of the finished run's file.
# The run's start is the `at` of the run log's `started` entry (plan.md, Defaults taken); the test moves it two hours
# back, so every "after the start" mtime is also before the test's own clock.
# - R15: a script written after the start is a step: `Run <name>`, the prose "The night wrote this: read it before you
#   run it.", its header lines as `> <line>` (after the shebang, up to the first non-comment line, at most 5, `# `
#   removed), and a bash block `bash <printf %q of its absolute path>`. Not listed: one written before the start, a
#   symlink, a subdirectory (and what's in it), an ACTIONS_DIR that is itself a symlink; a `# spec:` line 30 lines down
#   isn't read (its neighbour at line 15 is).
# - R16: `# spec: wipspec` lists it in that spec's section, after the local review steps and before the `kit-status
#   mark` steps; another slug, or none, under `### Action scripts the night wrote`, after the spec's section and before
#   `### Clean up merged worktree branches`. A spec of the run with no section (nothing done) goes there too.
# - R17: a script whose name holds a space and a `$`, whose header holds three backticks, `**Step 9 — x**`, `---` and
#   an escape sequence: the path is quoted, the section passes steps_lint --generated, steps run 1..n, no escape byte,
#   and the canary its body would create never appears.
# - R18: a script in a worktree the cleanup removes (inside the repo, its branch held by the ship branch) gets "It's in
#   <worktree>, which the cleanup step removes: copy it out first, or it's lost."; one in a worktree the cleanup keeps
#   (a wip branch, parked with `--branch`) is listed without it.
# - A run never started (no `started` log entry): nothing listed, with new scripts in place.
# Green before the change, pinned: with no script newer than the start, the Morning actions section is the same as with
# no ACTIONS_DIR at all (the locked report tests pin its bytes). Synthetic data only; no git history needed. The test
# never runs, sources or copies a script it writes. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
cleanup() {
  local f
  for f in "$WORK"/*/.agent/hawthorne/pid "$WORK/stub/lead-pid"; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done
  return 0
}
trap cleanup EXIT
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK OVERLAY_STAR_PREFIXES OVERLAY_RULE_REFUSE OVERLAY_ASK_RULES OVERLAY_ALLOW_CANDIDATES
unset RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME HW_NOTIFY_SECS IDENTIFIER_PATTERNS ACTIONS_DIR
export CORE HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.3 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_DIR="$WORK/stub"
umask 022
mkdir -p "$STUB_DIR" "$HOME/.claude"
HW="$CORE/bin/hawthorne" KST="$CORE/bin/kit-status"
NOW=$(date +%s)
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
PROSE="The night wrote this: read it before you run it."
GONE_TAIL=", which the cleanup step removes: copy it out first, or it's lost."

# ---- Stubs -----------------------------------------------------------------------------------------------------------
# The lead: T1 done on a task branch merged into the ship branch; T2 parks (no --branch); T3 waits on T2.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == --help ]]; then echo "--settings --permission-prompts --permission-mode --disallowedTools"; exit 0; fi
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then jq -cn '{loggedIn: true, authMethod: "stub"}'; exit 0; fi
echo $$ > "$STUB_DIR/lead-pid"
log() { printf '%s\n' "$*" >> "$STUB_DIR/lead.log"; }
VC=$(kit-info get VERIFY_CMD); FAST=$(kit-info get VERIFY_FAST_MODE)
MULTI=0; [[ "$(kit-info get WORKSPACE_MODE)" == multi-repo-workspace ]] && MULTI=1
vline() { "$VC" "$FAST" | tail -n 1; }
repo_of() { if (( MULTI )); then echo "src/$(sed -nE 's/.* in ([a-z0-9]+)$/\1/p' <<<"$1")"; else echo .; fi; }
loops=0
while :; do
  loops=$((loops + 1)); (( loops < 30 )) || { log "too many loops"; break; }
  n=$(hawthorne next); action=$(jq -r .action <<<"$n")
  [[ "$action" == stop ]] && break
  s=$(jq -r .spec <<<"$n"); ship=$(jq -r .ship <<<"$n")
  if [[ "$action" == spec ]]; then
    if [[ "$(jq -r .complete <<<"$n")" == true ]]; then hawthorne spec "$s" done --verify-line "$(vline)" >> "$STUB_DIR/lead.log" 2>&1
    else hawthorne spec "$s" done --verify-line "$(vline)" --partial >> "$STUB_DIR/lead.log" 2>&1; fi
    log "spec-exit=$?"; continue
  fi
  t=$(jq -r .task <<<"$n"); goal=$(jq -r .goal <<<"$n"); R=$(repo_of "$goal")
  git -C "$R" rev-parse --verify -q "refs/heads/$ship" >/dev/null || git -C "$R" switch -qc "$ship" main
  git -C "$R" switch -q "$ship"
  hawthorne task "$s" "$t" start >/dev/null
  case "$goal" in
    *parks*)
      hawthorne task "$s" "$t" park --kind question --brief-file "$STUB_DIR/b.md" >> "$STUB_DIR/lead.log" 2>&1 || log "park failed" ;;
    *)
      git -C "$R" switch -qC "task/$t" "$ship"; echo "$t" > "$R/src-$t.txt"; git -C "$R" add "src-$t.txt"; git -C "$R" commit -qm "feat($t): the work"
      git -C "$R" switch -q "$ship"; git -C "$R" merge -q --no-ff --no-edit "task/$t"
      hawthorne task "$s" "$t" "done" --branch "task/$t" --verify-line "$(vline)" >> "$STUB_DIR/lead.log" 2>&1 || log "done failed: $t" ;;
  esac
done
if (( MULTI )); then for r in src/*/; do [[ -d "$r.git" ]] && git -C "$r" switch -q "$(git -C "$r" rev-parse --verify -q refs/heads/main >/dev/null && echo main || echo master)" 2>/dev/null; done
else git switch -q main 2>/dev/null; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
# plandrv <core> <run> <repo>: in the root, with the libs bin/hawthorne sources, in its order: hw_cleanup_plan's records
cat > "$WORK/plandrv" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
CORE_HOME=$1
. "$CORE_HOME/lib/adapter.sh" && . "$CORE_HOME/lib/common.sh" && . "$CORE_HOME/lib/hawthorne/policy.sh" \
  && . "$CORE_HOME/lib/hawthorne/run.sh" && . "$CORE_HOME/lib/hawthorne/overlay.sh" && . "$CORE_HOME/lib/hawthorne/session.sh" \
  && . "$CORE_HOME/lib/hawthorne/report.sh" || { echo "can't source the core's libs"; exit 9; }
kc_trust_prime_here "$PWD" || exit 9
hw_env; hw_run "$2"
hw_cleanup_plan "$3"
EOF
printf '%s\n' '#!/usr/bin/env bash' 'cat >/dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
printf '%s\n' "### D-?: Which store should T2 keep its records in?   [blocks: T2]  [reversible: no]" \
  '**Why it matters now:** the task cannot finish without this, and a wrong guess means rework.' \
  '**Context:** requirements.md R1 leaves it open. Guess: either works.' \
  '**Options:**' '  A. The simple way — small, one file.' '  B. The other way — larger, rules nothing out.' \
  "**Recommendation:** A because it's smaller. Confidence: medium." \
  '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
  '**Timeline impact:** none.' > "$STUB_DIR/b.md"
printf '%s\n' 'docker compose up -d db' '# seen: the sandbox refused it' > "$WORK/cmd.txt"

# ---- Helpers ---------------------------------------------------------------------------------------------------------
hw() { run "$HW" "$@"; }
kst() { "$KST" "$@" >/dev/null 2>&1 || { out="kit-status $*"; bad "fixture: kit-status $1"; }; }
rjq() { jq "$@" "$RJ"; }
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
back() { cat "$WORK/$M-run.json" > "$RJ"; rm -f "$HWD/report-$ID.md"; }  # the finished run's file, start moved back
task_field() { rjq -r --arg i "$1" ".tasks[] | select(.id == \$i) | $2"; }  # task_field <id> <jq path>
wait_finished() {  # wait_finished <label>: the run ends (finished_at set); a supervisor that died says so at once
  local i p
  for (( i = 0; i < 600; i++ )); do
    if [[ ! -f "$HWD/pid" ]]; then
      [[ "$(jq -r '.finished_at // ""' "$RJ" 2>/dev/null)" == "" ]] || { ok; return 0; }
    else
      p=$(cat "$HWD/pid" 2>/dev/null); [[ -z "$p" ]] || kill -0 "$p" 2>/dev/null || [[ ! -f "$HWD/pid" ]] || break
    fi
    sleep 0.1
  done
  out=$(tail -n 5 "$HWD"/supervise-*.log 2>/dev/null); bad "$1: the run ends"
  return 1
}
spec() {  # spec <specs dir> <slug> <goal suffix>: T1, T2 (the lead parks it), T3 after T2; approved
  mkdir -p "$1/$2"; printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  { printf '# Plan\n\n## Tasks\n'
    printf '### %s\n- `goal`: %s%s\n- `verify`: `%s`\n\n' T1 "lays the groundwork" "$3" "$VCMD" T2 "parks on a question" "$3" "$VCMD" \
      T3 "builds on T2" "$3" "$VCMD"
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    printf '| T1 | S | - | - | lays the groundwork%s |\n| T2 | S | - | - | parks on a question%s |\n| T3 | S | T2 | - | builds on T2%s |\n' "$3" "$3" "$3"
  } > "$1/$2/plan.md"
  kst init "$2"; kst sync "$2"; kst set "$2" phase approved
}
make_web() {  # one repo with an approved spec
  ROOT="$WORK/web-repo"; new_git "$ROOT"; cd "$ROOT" || exit 2
  mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf; printf '.agent/\n.claude/\n' > .git/info/exclude
  spec docs/specs wipspec ""
  git add .kit docs; git commit -qm "spec wipspec"
  REPOS=("$ROOT")
}
make_workspace() {  # src/pkga on main (the run's base), src/pkgb on master (its own base); the run's state at the root
  local p; ROOT="$WORK/ws-root"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
  printf '# no BASE_BRANCH: each repo finds its own\n' > .wskit/kit.conf
  new_git src/pkga main; new_git src/pkgb master
  for p in pkga pkgb; do printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"; done
  echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
  spec specs wipspec " in pkga"
  REPOS=("$ROOT/src/pkga" "$ROOT/src/pkgb")
}
night() {  # a 2 h run, approved and started; the stub lead works T1 and T2. Sets HWD, ID, RJ, SHIP, R, START, AD
  local real
  HWD="$ROOT/.agent/hawthorne"
  hw preflight wipspec; code "fixture ($M): preflight" 0
  run env HAWTHORNE_NOW="$NOW" "$HW" init wipspec --budget 2h --retries 3 --heartbeat 0 --delegation-file "$WORK/deleg.md"
  code "fixture ($M): init" 0
  ID=$(cat "$HWD/current" 2>/dev/null); RJ="$HWD/run-$ID.json"
  hw dry-run; code "fixture ($M): dry run" 0
  hw overlay "$ID"; code "fixture ($M): the overlay is written" 0
  hw approve "$ID"; code "fixture ($M): approve" 0
  rm -f "$STUB_DIR"/lead-pid "$STUB_DIR"/lead.log
  hw start "$ID"; code "fixture ($M): start" 0
  wait_finished "fixture ($M): start"
  SHIP=$(rjq -r '.specs[0].ship'); R=${REPOS[0]}
  eq "fixture ($M): T1 is done" "$(task_field T1 .status)" "done"
  eq "fixture ($M): T2 is parked" "$(task_field T2 .status)" parked
  eq "fixture ($M): T3 waits on T2" "$(task_field T3 .status)" pending
  eq "fixture ($M): one started entry in the run's log" "$(rjq '[.log[] | select(.text == "started")] | length')" 1
  real=$(rjq -r '[.log[] | select(.text == "started")][0].at | fromdate')
  if [[ "$real" =~ ^[0-9]{1,10}$ ]]; then ok; else out="got: $real"; bad "fixture ($M): the started entry's at reads as epoch seconds"; real=$NOW; fi
  START=$(( real - 7200 ))
  edit_run --argjson s "$START" '.log |= map(if .text == "started" then .at = ($s | todate) else . end)'
  cp "$RJ" "$WORK/$M-run.json"
  AD=$("$CORE/bin/kit-info" get ACTIONS_DIR)
  eq "fixture ($M): ACTIONS_DIR as the mock sets it" "$AD" "$AD_WANT"
}
report() {  # report <label>: hawthorne report by hand into $REP; sets SEC (Morning actions) and checks it with steps_lint
  hw report "$ID"; code "$1: hawthorne report" 0
  REP=$out
  SEC=$(awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$REP")
  local l
  if l=$(steps_lint --generated - <<<"$SEC"); then ok; else out="$l"$'\n'"$SEC"; bad "$1: Morning actions passes steps_lint --generated"; fi
}
script() {  # script <path> <epoch mtime> <line>...: a fixture action script, never run
  local p=$1 t=$2; shift 2
  mkdir -p "$(dirname "$p")"; printf '%s\n' "$@" > "$p"; chmod +x "$p"; touch -d "@$t" "$p"
}
reset_ad() { rm -rf "${MAIN_AD:?}" "$WORK/elsewhere-$M"; }
lno() {  # lno <fixed text>: the number of the first line of $SEC holding it, or 0
  local n; n=$(grep -nF -- "$1" <<<"$SEC" | head -n 1 | cut -d: -f1); echo "${n:-0}"
}
lno_last() {  # lno_last <fixed text>: the number of the last line of $SEC holding it, or 0
  local n; n=$(grep -nF -- "$1" <<<"$SEC" | tail -n 1 | cut -d: -f1); echo "${n:-0}"
}
step_of() {  # step_of <name>: the step titled "Run <name>", from its header to the --- after it; nothing if none
  STEP_NAME="— Run $1**" awk 'BEGIN { k = ENVIRON["STEP_NAME"] }
    !on && index($0, "**Step ") == 1 && index($0, k) > 0 {on = 1; print; next}
    on && $0 == "---" {exit} on' <<<"$SEC"
}
listed() {  # listed <label> <name> <absolute path> <header line>...: R15's step for it, with its prose, header and block
  local L=$1 name=$2 path=$3 st h q; shift 3
  st=$(step_of "$name")
  if [[ -z "$st" ]]; then out=$SEC; bad "$L: a step titled 'Run $name'"; return 1; fi
  ok
  if grep -qxF -- "$PROSE" <<<"$st"; then ok; else out=$st; bad "$L: the step says '$PROSE'"; fi
  for h in "$@"; do
    if grep -qxF -- "> $h" <<<"$st"; then ok; else out=$st; bad "$L: the header line '> $h'"; fi
  done
  printf -v q '%q' "$path"
  if grep -qxF -- "bash $q" <<<"$st"; then ok; else out="wanted: bash $q"$'\n'"$st"; bad "$L: the block is bash <its quoted absolute path>"; fi
  if grep -qxF -- '```bash' <<<"$st"; then ok; else out=$st; bad "$L: the block is a bash fence"; fi
}
not_listed() {  # not_listed <label> <name>
  local st; st=$(step_of "$2")
  if [[ -z "$st" ]] && ! grep -qF -- "Run $2" <<<"$SEC"; then ok; else out=$SEC; bad "$1: no step for $2"; fi
}
no_text() {  # no_text <label> <fixed text> [<text to look in, default $SEC>]
  local t=${3-$SEC}
  if grep -qF -- "$2" <<<"$t"; then out=$t; bad "$1: must not hold '$2'"; else ok; fi
}
in_spec() {  # in_spec <label> <name>: its step sits in wipspec's section, after the review steps, before the mark steps
  local L=$1 s spec_h last merged gen
  s=$(lno "— Run $2**"); spec_h=$(lno '### wipspec'); last=$(lno_last "$TPL_LAST"); merged=$(lno "— Once it's merged, record it**")
  gen=$(lno '### Action scripts the night wrote')
  if (( s > 0 && spec_h > 0 && last > spec_h && s > last && merged > s )); then ok
  else out="step $s, ### wipspec $spec_h, last review step $last, merged step $merged"$'\n'"$SEC"; bad "$L: $2 is in wipspec's section, between its review steps and its mark steps"; fi
  if (( gen == 0 || s < gen )); then ok; else out="step $s, general heading $gen"; bad "$L: $2 isn't under the general heading"; fi
}
in_general() {  # in_general <label> <name>: its step sits under the general heading, after every spec, before the cleanup
  local L=$1 s gen marks clean
  s=$(lno "— Run $2**"); gen=$(lno '### Action scripts the night wrote'); marks=$(lno_last 'kit-status mark wipspec')
  clean=$(lno '### Clean up merged worktree branches')
  if (( s > 0 && gen > 0 && s > gen && clean > s )); then ok
  else out="step $s, general heading $gen, cleanup heading $clean"$'\n'"$SEC"; bad "$L: $2 is under '### Action scripts the night wrote', before the cleanup"; fi
  if (( marks == 0 || gen > marks )); then ok; else out="general heading $gen, last mark step line $marks"; bad "$L: the general heading comes after every spec's section"; fi
}
numbering() {  # numbering <label>: the steps run 1..n
  local got want n
  got=$(grep -oE '^\*\*Step [0-9]+ ' <<<"$SEC" | grep -oE '[0-9]+' | paste -sd' ')
  n=$(steps_count - <<<"$SEC"); want=$(seq 1 "$n" | paste -sd' ')
  if [[ -n "$got" && "$got" == "$want" ]]; then ok; else out="got: $got"$'\n'"wanted: $want"; bad "$1: the steps run 1..n"; fi
}

# ==== Pinned: no script newer than the start ===========================================================================
pinned() {
  local L="pinned ($M)" sec0
  back; reset_ad
  report "$L: no ACTIONS_DIR"; sec0=$SEC
  no_text "$L: no ACTIONS_DIR" "$PROSE"
  no_text "$L: no ACTIONS_DIR" '### Action scripts the night wrote'
  # Before the start, a symlink (to a script outside, newer), a subdirectory and what's in it, all ignored.
  script "$MAIN_AD/old.sh" $(( START - 3600 )) '#!/usr/bin/env bash' '# An old one.' 'true'
  script "$WORK/outside-$M.sh" $(( START + 60 )) '#!/usr/bin/env bash' '# spec: wipspec' '# Outside.' 'true'
  ln -s "$WORK/outside-$M.sh" "$MAIN_AD/linked.sh"; touch -h -d "@$(( START + 60 ))" "$MAIN_AD/linked.sh"
  script "$MAIN_AD/adir.sh/inner.sh" $(( START + 60 )) '#!/usr/bin/env bash' '# spec: wipspec' '# Inner.' 'true'
  touch -d "@$(( START + 60 ))" "$MAIN_AD/adir.sh"
  back; report "$L: only old, linked and nested ones"
  eq "$L: Morning actions as with no ACTIONS_DIR" "$SEC" "$sec0"
  not_listed "$L" old.sh; not_listed "$L" linked.sh; not_listed "$L" adir.sh; not_listed "$L" inner.sh
  # An ACTIONS_DIR that is itself a symlink isn't read (plan.md, T4 Traps).
  reset_ad; mkdir -p "$(dirname "$MAIN_AD")"
  script "$WORK/elsewhere-$M/viadir.sh" $(( START + 60 )) '#!/usr/bin/env bash' '# Via a linked dir.' 'true'
  ln -s "$WORK/elsewhere-$M" "$MAIN_AD"
  back; report "$L: ACTIONS_DIR a symlink"
  eq "$L: ACTIONS_DIR a symlink: Morning actions as with no ACTIONS_DIR" "$SEC" "$sec0"
  not_listed "$L: ACTIONS_DIR a symlink" viadir.sh
  rm -f "$MAIN_AD"; reset_ad
}

# ==== R15, R16, R17 in the main checkout ===============================================================================
HOSTILE='two words $X.sh'
main_scripts() {  # the scripts R15 to R17 read, in the main checkout's ACTIONS_DIR
  local t=$(( START + 60 )) i
  local -a deep=('#!/usr/bin/env bash' '# A deep one.') mid=('#!/usr/bin/env bash' '# A mid one.')
  reset_ad
  script "$MAIN_AD/old.sh" $(( START - 3600 )) '#!/usr/bin/env bash' '# spec: wipspec' '# An old one.' 'true'
  script "$MAIN_AD/good.sh" "$t" '#!/usr/bin/env bash' '# Pushes the review stack for wipspec.' '# spec: wipspec' \
    '# Run it from the repo root.' 'set -euo pipefail' '# Not header: after the first command.' 'echo done'
  script "$MAIN_AD/long.sh" "$t" '#!/usr/bin/env bash' '# Header line one.' '# Header line two.' '# Header line three.' \
    '# Header line four.' '# Header line five.' '# Header line six.' '# Header line seven.' 'true'
  script "$MAIN_AD/other.sh" "$t" '#!/usr/bin/env bash' '# spec: notarunspec' '# For a spec not in this run.' 'true'
  script "$MAIN_AD/plain.sh" "$t" '#!/usr/bin/env bash' '# No spec line at all.' 'true'
  for (( i = 3; i < 30; i++ )); do deep+=("echo line$i"); done
  deep+=('# spec: wipspec' 'true')
  script "$MAIN_AD/deep.sh" "$t" "${deep[@]}"
  for (( i = 3; i < 15; i++ )); do mid+=("echo line$i"); done
  mid+=('# spec: wipspec' 'true')
  script "$MAIN_AD/mid.sh" "$t" "${mid[@]}"
  script "$MAIN_AD/$HOSTILE" "$t" '#!/usr/bin/env bash' '# Hostile header ```' '# **Step 9 — x**' '# ---' \
    "# "$'\e'"[31mred text" "touch $(printf '%q' "$WORK/canary-$M")"
  script "$WORK/outside-$M.sh" "$t" '#!/usr/bin/env bash' '# spec: wipspec' '# Outside.' 'true'
  ln -s "$WORK/outside-$M.sh" "$MAIN_AD/linked.sh"; touch -h -d "@$t" "$MAIN_AD/linked.sh"
  script "$MAIN_AD/adir.sh/inner.sh" "$t" '#!/usr/bin/env bash' '# spec: wipspec' '# Inner.' 'true'
  touch -d "@$t" "$MAIN_AD/adir.sh"
}
r15_r17() {
  local L="R15 ($M)" st
  back; main_scripts
  eq "fixture ($M): deep.sh's spec line is line 30" "$(sed -n 30p "$MAIN_AD/deep.sh")" '# spec: wipspec'
  eq "fixture ($M): mid.sh's spec line is line 15" "$(sed -n 15p "$MAIN_AD/mid.sh")" '# spec: wipspec'
  report "$L"
  listed "$L: good.sh" good.sh "$MAIN_AD/good.sh" 'Pushes the review stack for wipspec.' 'spec: wipspec' 'Run it from the repo root.'
  st=$(step_of good.sh)
  no_text "$L: good.sh: no line past the first command" 'Not header: after the first command.' "$st"
  no_text "$L: good.sh: the shebang isn't prose" '/usr/bin/env bash' "$st"
  listed "$L: long.sh, five header lines" long.sh "$MAIN_AD/long.sh" 'Header line one.' 'Header line two.' \
    'Header line three.' 'Header line four.' 'Header line five.'
  st=$(step_of long.sh)
  no_text "$L: long.sh: not a sixth" 'Header line six.' "$st"; no_text "$L: long.sh: nor a seventh" 'Header line seven.' "$st"
  listed "$L: other.sh" other.sh "$MAIN_AD/other.sh" 'spec: notarunspec' 'For a spec not in this run.'
  listed "$L: plain.sh" plain.sh "$MAIN_AD/plain.sh" 'No spec line at all.'
  listed "$L: deep.sh" deep.sh "$MAIN_AD/deep.sh" 'A deep one.'
  listed "$L: mid.sh" mid.sh "$MAIN_AD/mid.sh" 'A mid one.'
  not_listed "$L: written before the start" old.sh
  no_text "$L: old.sh's header" 'An old one.'
  not_listed "$L: a symlink" linked.sh
  no_text "$L: the symlink's target" 'Outside.'
  not_listed "$L: a subdirectory" adir.sh
  not_listed "$L: a script in a subdirectory" inner.sh
  no_text "$L: the nested script's header" 'Inner.'
  eq "$L: one prose line per listed script" "$(grep -cxF -- "$PROSE" <<<"$SEC")" 7

  L="R16 ($M)"
  in_spec "$L: good.sh (# spec: wipspec)" good.sh
  in_spec "$L: mid.sh (# spec: at line 15)" mid.sh
  in_general "$L: other.sh (another slug)" other.sh
  in_general "$L: plain.sh (no spec line)" plain.sh
  in_general "$L: long.sh (no spec line)" long.sh
  in_general "$L: deep.sh (# spec: at line 30, not read)" deep.sh
  eq "$L: one general heading" "$(grep -cxF '### Action scripts the night wrote' <<<"$SEC")" 1

  L="R17 ($M)"
  listed "$L: the hostile one" "$HOSTILE" "$MAIN_AD/$HOSTILE"
  in_general "$L: the hostile one (no spec line)" "$HOSTILE"
  st=$(step_of "$HOSTILE")
  if grep -qxF -- "> Hostile header \`\`\`" <<<"$st"; then ok; else out=$st; bad "$L: the backticks stay behind '> '"; fi
  if grep -qxF -- '> **Step 9 — x**' <<<"$st" || grep -qxF -- '> Step 9 — x' <<<"$st"; then ok; else out=$st; bad "$L: the forged header stays behind '> '"; fi
  if grep -qxF -- '> ---' <<<"$st"; then ok; else out=$st; bad "$L: the --- stays behind '> '"; fi
  if grep -qE -- '^> .*red text$' <<<"$st"; then ok; else out=$st; bad "$L: the escape line's text stays, behind '> '"; fi
  out=$SEC; hasnt "$L: no forged step header" '^\*\*Step 9 — x\*\*'
  if [[ "$SEC" == *$'\e'* ]]; then out=$SEC; bad "$L: no escape byte in Morning actions"; else ok; fi
  hasnt "$L: no unquoted path" "^bash $MAIN_AD/two words"
  numbering "$L"
  if [[ -e "$WORK/canary-$M" ]]; then out=$(ls -l "$WORK/canary-$M"); bad "$L: the canary never appears"; else ok; fi
  no_text "$L: the body isn't prose" 'canary'

  # A spec of the run with no section of its own (nothing done): its scripts go under the general heading.
  L="R16 ($M), no wipspec section"
  back; edit_run '.tasks |= map(if .status == "done" then .status = "pending" else . end)'
  report "$L"
  eq "$L: fixture: no ### wipspec section" "$(lno '### wipspec')" 0
  listed "$L: good.sh" good.sh "$MAIN_AD/good.sh" 'Pushes the review stack for wipspec.'
  in_general "$L: good.sh" good.sh
}

# ==== A run never started ==============================================================================================
never_started() {
  local L="never started ($M)"
  back; main_scripts
  edit_run '.log |= map(select(.text != "started"))'
  eq "$L: fixture: no started entry" "$(rjq '[.log[] | select(.text == "started")] | length')" 0
  report "$L"
  no_text "$L" "$PROSE"
  no_text "$L" '### Action scripts the night wrote'
  not_listed "$L" good.sh; not_listed "$L" plain.sh; not_listed "$L" "$HOSTILE"
  reset_ad
}

# ==== R18 =============================================================================================================
r18() {
  local L="R18 ($M)" go keep plan t=$(( START + 60 )) st
  go="$R/.claude/worktrees/agent-go" keep="$R/.claude/worktrees/agent-keep"
  git -C "$R" worktree add -q "$go" -b task/go "$SHIP"
  git -C "$R" worktree add -q "$keep" -b wip/x-keep "$SHIP"
  back; reset_ad
  hw task wipspec T3 park --kind blocked --command-file "$WORK/cmd.txt" --branch wip/x-keep; code "fixture ($M): park T3 --branch wip/x-keep" 0
  script "$go/$AD/go.sh" "$t" '#!/usr/bin/env bash' '# spec: wipspec' '# Written in a worktree that goes.' 'true'
  script "$keep/$AD/keep.sh" "$t" '#!/usr/bin/env bash' '# Written in a worktree that stays.' 'true'
  # The cleanup's own selection (T3's helper) says which goes: the driver sources the libs as bin/hawthorne does.
  plan=$(cd "$ROOT" && bash "$WORK/plandrv" "$CORE" "$ID" "$R" 2>&1)
  if grep -qxF -- "delete"$'\t'"task/go"$'\t'"$go" <<<"$plan"; then ok; else out=$plan; bad "fixture ($M): the cleanup removes agent-go"; fi
  if grep -qxF -- "keep-wip"$'\t'"wip/x-keep"$'\t'"$keep" <<<"$plan"; then ok; else out=$plan; bad "fixture ($M): the cleanup keeps agent-keep"; fi
  report "$L"
  out=$(awk '/^### Clean up merged worktree branches$/ {on = 1} on' <<<"$SEC")
  has "$L: fixture: the cleanup step removes agent-go" 'worktree remove (--force )?.*agent-go$'
  hasnt "$L: fixture: and not agent-keep" 'worktree remove.*agent-keep'
  listed "$L: go.sh" go.sh "$go/$AD/go.sh" 'Written in a worktree that goes.'
  in_spec "$L: go.sh" go.sh
  st=$(step_of go.sh)
  if grep -E -- "^It's in .*agent-go.*$GONE_TAIL\$" <<<"$st" | grep -qF -- "$GONE_TAIL"; then ok
  else out=$st; bad "$L: go.sh: It's in <worktree>$GONE_TAIL"; fi
  listed "$L: keep.sh" keep.sh "$keep/$AD/keep.sh" 'Written in a worktree that stays.'
  in_general "$L: keep.sh" keep.sh
  st=$(step_of keep.sh)
  no_text "$L: keep.sh: no warning" "which the cleanup step removes" "$st"
  eq "$L: one warning in all" "$(grep -cF -- "$GONE_TAIL" <<<"$SEC")" 1
  numbering "$L"
}

suite() {  # suite <mock> <make function>
  M=$1
  "$2"; night
  MAIN_AD="$ROOT/$AD"
  pinned
  r15_r17
  never_started
  r18
}
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
AD_WANT=.agent/actions TPL_LAST="— Merge it into"
suite web make_web
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick" MOCK_NOW=$NOW
AD_WANT=.agent/for-you TPL_LAST="— Go back to the workspace root"
suite workspace make_workspace

cd "$CORE" || exit 2
finish
