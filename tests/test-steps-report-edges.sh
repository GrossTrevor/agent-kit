#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks and $
# The morning report's Morning actions section at the edges the review of ship/core-workflow-s1-user-steps confirmed
# (user-steps T3: R16, R18, R20, R21, and R17 for the command lines). New cases live here, not in
# tests/test-steps-report.sh, which stays as it is (core-workflow D-1); the harness is copied from it.
#   1. The core's templates/morning-actions.txt with no evidence file: the section lints, and the manual "Open a PR"
#      step still says what to do.
#   2. A kit template's `step:` with no command lines and no `note:`: a manual step with some prose, and it lints.
#   3. The workspace mock with a template whose first line is `note:`, and with the core's template (no evidence):
#      the section lints, and the note is prose inside a step, never text after a closed block.
#   4. Deploy steps carry `(optional: skip if you don't deploy this)` on the header line, after the closing `**`,
#      and that header still matches STEPS_HEADER_ERE and counts in steps_count.
# Interface assumed for 4 (fits today's `steps_step <title> [<prose>...]`): an optional leading option,
#   steps_step [--suffix <text>] <title> [<prose>...]
# prints the header as `**Step N — <title>** <text>`, and is otherwise unchanged (`*` still stripped from the title).
# One web night (a remote, evidence) and one workspace night (no evidence); every case re-runs `hawthorne report` on a
# jq edit of the run file or a swapped template. Synthetic data only. SHOW=1 prints each command's output, KEEP=1
# keeps the reports (report-<case>.md in the kept directory).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
FIX="$CORE/tests/fixtures/steps-report"
OPT="(optional: skip if you don't deploy this)"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT

# ================================================================================================================
# steps_step --suffix, called directly (no night needed)
# ================================================================================================================
got=$(steps_reset; steps_step --suffix "$OPT" 'Deploy *it*' 'Some prose.'; steps_body bash <<<'kit-status mark demo deployed prod'; steps_end)
want=$'\n---\n\n**Step 1 — Deploy it** (optional: skip if you don\'t deploy this)\nSome prose.\n```bash\nkit-status mark demo deployed prod\n```\n\n---'
eq "steps_step --suffix: the suffix follows the closing ** on the header line" "$got" "$want"
if lint=$(steps_lint - <<<"$got"); then ok; else out="$lint"$'\n'"$got"; bad "steps_step --suffix: its output passes steps_lint"; fi
eq "steps_step --suffix: steps_count counts it" "$(steps_count - <<<"$got")" 1
out=$(LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" <<<"$got")
eq "steps_step --suffix: the header line matches STEPS_HEADER_ERE" "$out" "**Step 1 — Deploy it** $OPT"
steps_reset; steps_step --suffix "$OPT" 'Deploy it' >/dev/null
eq "steps_step --suffix: STEPS_N counts one step" "$STEPS_N" 1
got=$(steps_reset; steps_step 'Plain' 'Prose.')
eq "steps_step with no --suffix is as before" "$got" $'\n---\n\n**Step 1 — Plain**\nProse.'

# ================================================================================================================
# The harness (tests/test-steps-report.sh's)
# ================================================================================================================
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"; chmod +x "$WORK/bin/claude"
printf '#!/usr/bin/env bash\ncat >> "%s/notify.log"; echo >> "%s/notify.log"\n' "$WORK" "$WORK" > "$WORK/bin/notify"
printf '#!/usr/bin/env bash\necho "NAME   IMAGE   STATUS"\n' > "$WORK/bin/docker"
printf '%s\n' '#!/usr/bin/env bash' \
  'if [[ "${1:-}" == diff ]]; then mkdir -p .agent; printf "# Change report: LOW\n" > .agent/change-report.md; echo "VERIFY diff: report written"; exit 0; fi' \
  'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' \
  'n=0; for b in src/*/build.sh; do [[ -f "$b" ]] || continue; (cd "${b%/build.sh}" && bash build.sh) || { echo "ws-verify ${1:-quick}: FAILED ($b)"; exit 1; }; n=$((n + 1)); done' \
  'echo "ws-verify ${1:-quick}: OK ($n repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/"*
printf '%s\n' '{"permissions": {"ask": ["Bash(git commit *)", "Bash(git push *)"], "deny": ["Bash(rm -rf *)"]},' \
  ' "sandbox": {"enabled": true, "excludedCommands": ["docker compose *"]}}' > "$HOME/.claude/settings.json"
hw() { run hawthorne "$@"; }
wait_finished() {
  local i; for (( i = 0; i < 900; i++ )); do [[ ! -f "$ROOT/.agent/hawthorne/pid" ]] && return 0; sleep 0.1; done
  out=$(tail -n 20 "$STUB_LOG"); bad "the run never finished"; return 1
}
spec() {  # spec <specs dir> <slug> <rows on stdin: id|deps|goal>: requirements and a plan, tracked and approved
  local dir=$1 slug=$2 id deps goal; mkdir -p "$dir/$slug"
  printf '# %s\n\nSomething small.\n' "$slug" > "$dir/$slug/requirements.md"
  cat > "$WORK/rows"
  { printf '# Plan\n\n## Tasks\n'
    while IFS='|' read -r id deps goal; do printf '### %s\n- `goal`: %s\n- `verify`: `%s`\n\n' "$id" "$goal" "$VCMD"; done < "$WORK/rows"
    printf '## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n'
    while IFS='|' read -r id deps goal; do printf '| %s | S | %s | - | %s |\n' "$id" "${deps:--}" "$goal"; done < "$WORK/rows"
  } > "$dir/$slug/plan.md"
  kit-status init "$slug" >/dev/null; kit-status sync "$slug" >/dev/null; kit-status set "$slug" phase approved >/dev/null
}
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n## Stop conditions\nThe usual.\n' > "$WORK/deleg.md"
remote_for() { git init -q --bare "$1.remote.git"; git -C "$1" remote add origin "$1.remote.git"; git -C "$1" push -q origin main; git -C "$1" fetch -q origin; }
night() {  # night <slug...>: preflight, init, dry run, overlay, approve, start, and wait for the stub lead to finish
  hw preflight "$@"; code "$*: preflight" 0
  hw init "$@" --budget 1h --delegation-file "$WORK/deleg.md"; code "$*: init" 0
  hw dry-run; hw overlay; code "$*: overlay" 0; hw approve; code "$*: approve" 0
  hw start; code "$*: start" 0; wait_finished
}

SEC=""
report() {  # report <case> [<adapter>]: hawthorne report into $out, and its Morning actions section into $SEC
  if [[ -n "${2:-}" ]]; then KIT_ADAPTER=$2 run hawthorne report; else run hawthorne report; fi
  code "$1: hawthorne report" 0
  printf '%s\n' "$out" > "$WORK/report-$1.md"
  SEC=$(awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$out")
}
fence_lines() {  # the lines inside ```bash and ```text fences, in order, with $WORK as @WORK@
  local f; f=$(awk '/^```(bash|text)$/ {f = 1; next} f && /^```$/ {f = 0; next} f')
  printf '%s\n' "${f//"$WORK"/@WORK@}"
}
headers() { LC_ALL=C grep -E -- "$STEPS_HEADER_ERE" <<<"$SEC"; }
step_of() {  # step_of <ERE>: the first step whose header matches, from its header to the --- that ends it
  H=$STEPS_HEADER_ERE RE=$1 LC_ALL=C awk 'f && /^---$/ {exit} !f && $0 ~ ENVIRON["H"] && $0 ~ ENVIRON["RE"] {f = 1} f' <<<"$SEC"
}
check_actions() {  # check_actions <case> [<expected fence lines>]: lint, numbering, and the fence lines (R17)
  local c=$1 lint n nums want
  [[ -n "$SEC" ]] || { bad "$c: the report has a Morning actions section"; return; }
  if lint=$(steps_lint --generated - <<<"$SEC"); then ok; else out="$lint"$'\n'"$SEC"; bad "$c: steps_lint --generated passes on Morning actions"; fi
  n=$(steps_count - <<<"$SEC")
  if (( n > 0 )); then ok; else out=$SEC; bad "$c: Morning actions holds step blocks"; fi
  nums=$(headers | LC_ALL=C sed -E 's/^\*\*Step ([0-9]+) .*/\1/' | paste -sd' ')
  want=$(seq -s' ' 1 "$n"); out=$SEC; eq "$c: steps numbered 1 to $n across the section" "$nums" "$want"
  out=$SEC; hasnt "$c: no step: or note: prefix is printed" '^(step|note):'
  out=$SEC; hasnt "$c: no placeholder is left" '\{\{'
  (( $# > 1 )) || return 0
  out=$SEC; eq "$c: the command lines are as before (R17)" "$(fence_lines <<<"$SEC")" "$2"
}
order() {  # order <case> <ERE>...: the section's step headers, one ERE each, in this order and no others
  local c=$1 i=0 re; shift
  local -a hs=(); mapfile -t hs < <(headers)
  out=$SEC
  if (( ${#hs[@]} != $# )); then bad "$c: $# steps in the section (got ${#hs[@]})"; return; fi
  for re in "$@"; do
    if grep -qE -- "$re" <<<"${hs[i]}"; then ok; else out=${hs[i]}; bad "$c: step $((i + 1)) is /$re/"; fi
    i=$((i + 1))
  done
}
step_is() {  # step_is <case> <header ERE> <its block's lines, or - for a manual step> [<ERE its text holds>...]
  local c=$1 re=$2 want=$3 txt r; shift 3
  txt=$(step_of "$re")
  if [[ -z "$txt" ]]; then out=$SEC; bad "$c: a step /$re/"; return; fi
  if [[ "$want" == - ]]; then
    out=$txt; hasnt "$c: /$re/ is a manual step, with no block" '^```'
    out=$txt; has "$c: /$re/ says what to do (a non-empty prose line)" '^[^*`-].'
  else out=$txt; eq "$c: /$re/'s block" "$(awk '/^```(bash|text)$/ {f = 1; next} f && /^```$/ {exit} f' <<<"$txt")" "$want"; fi
  for r in "$@"; do out=$txt; has "$c: /$re/ says /$r/" "$r"; done
}
where_is() {  # where_is <ERE>: for each line outside a fence that matches, where it sits: step (a step's prose,
  # before its block), after (after a step's closed block) or out (outside any step)
  H=$STEPS_HEADER_ERE RE=$1 LC_ALL=C awk '$0 ~ ENVIRON["H"] {s = "step"; next} /^---$/ {s = "out"; next}
    /^```/ {if (s == "fence") s = "after"; else s = "fence"; next}
    s != "fence" && $0 ~ ENVIRON["RE"] {print (s == "" ? "out" : s)}' <<<"$SEC"
}
deploy_header() {  # deploy_header <case> <header ERE> <title>: the header line is the title, then the optional marker
  local c=$1 h; h=$(headers | grep -E -- "$2")
  eq "$c: /$2/'s header carries the optional marker after the closing **" "$(LC_ALL=C sed -E 's/^\*\*Step [0-9]+ — //' <<<"$h")" "$3** $OPT"
  eq "$c: and steps_count counts that header line" "$(steps_count - <<<"$h")" 1
  out=$(step_of "$2"); hasnt "$c: /$2/ has no separate (optional: ...) prose line" '^\(optional:'
}
tamper() {  # tamper <mock> <name> <template path>: a copy of a mock kit with this morning-actions template; sets T_ADAPTER
  local d="$WORK/$2"; mkdir -p "$d/kit"; cp "$CORE/tests/mocks/$1/kit/"* "$d/kit/"
  sed -i "s|^MORNING_ACTIONS_TEMPLATE=.*|MORNING_ACTIONS_TEMPLATE=$3|" "$d/kit/adapter.conf"; T_ADAPTER="$d/kit/adapter.conf"
}

# ================================================================================================================
# mocks/web: a remote, evidence
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/web/kit/adapter.conf" VCMD="mock-verify fast"
ROOT="$WORK/webrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit packages/ui
printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"workspaces":["packages/*"],"scripts":{"test":"node --test"}}\n' > package.json
printf '{"lockfileVersion":3}\n' > package-lock.json; printf '{"name":"ui"}\n' > packages/ui/package.json
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
git add -A; git commit -qm "workspaces"; remote_for "$ROOT"
printf 'T1||succeeds normally\n' | spec docs/specs nightly
git add -A docs; git commit -qm "spec nightly"
touch "$STUB_DIR/evidence"
night nightly
rm -f "$STUB_DIR/evidence"
RJ="$ROOT/.agent/hawthorne/run-$(cat "$ROOT/.agent/hawthorne/current").json"; cp "$RJ" "$WORK/run.orig.json"
edit_run() { jq "$1" "$WORK/run.orig.json" > "$RJ"; }  # edit_run <jq filter>: the run file as the night left it, edited

# ---- 1. the core's own template, no evidence file
tamper web coretpl "$CORE/templates/morning-actions.txt"
edit_run 'del(.specs[0].evidence)'
report core-template-noevidence "$T_ADAPTER"
check_actions core-template-noevidence "$(grep -v '^gh pr create ' "$FIX/web-noevidence.txt")"
order core-template-noevidence 'Switch to ship/nightly' 'Push it' 'Open a PR from ship/nightly into main, titled "nightly"' \
  'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"
step_is core-template-noevidence 'Switch to ship/nightly' 'git switch ship/nightly'
step_is core-template-noevidence 'Push it' 'git push -u origin ship/nightly'
step_is core-template-noevidence 'Open a PR from ship/nightly into main' -
out=$SEC; hasnt "core-template-noevidence: no evidence file is named" 'Describe it with|\.agent/evidence'

# ---- 2. a step: with no command lines and no note:, then a step with a command
printf '%s\n' 'step: Look at the branch on the forge' 'step: Push it' 'git push -u origin {{SHIP}}' > "$WORK/bare-step.txt"
tamper web barestep "$WORK/bare-step.txt"
edit_run '.'
report bare-step "$T_ADAPTER"
check_actions bare-step "$(grep -vE '^(git switch |gh pr create )' "$FIX/web.txt")"
order bare-step 'Look at the branch on the forge' 'Push it' 'Record that the PR is open' "Once it's merged, record it" 'deploy' \
  "Remove the night's merged"
step_is bare-step 'Look at the branch on the forge' -
step_is bare-step 'Push it' 'git push -u origin ship/nightly'

# ---- 2b. the same, with an empty title: the default title, still a manual step that says what to do
printf '%s\n' 'step:' 'step: Push it' 'git push -u origin {{SHIP}}' > "$WORK/bare-default.txt"
tamper web baredefault "$WORK/bare-default.txt"
report bare-default "$T_ADAPTER"
check_actions bare-default "$(grep -vE '^(git switch |gh pr create )' "$FIX/web.txt")"
order bare-default 'Send ship/nightly for review' 'Push it' 'Record that the PR is open' "Once it's merged, record it" 'deploy' \
  "Remove the night's merged"
step_is bare-default 'Send ship/nightly for review' -

# ---- 4. deploy steps: the optional marker on the header line (no stages known, then two stages)
report deploy
check_actions deploy "$(cat "$FIX/web.txt")"
deploy_header deploy "Once it's deployed, record it" "Once it's deployed, record it"
step_is deploy "Once it's deployed, record it" 'kit-status mark nightly deployed <stage>' \
  "The kit doesn't know this repo's deploy command or stages" '<stage>'
kit-status set nightly stages staging,prod >/dev/null
report stages
check_actions stages "$(cat "$FIX/web-stages.txt")"
deploy_header stages "deployed to staging" "Once it's deployed to staging, record it"
deploy_header stages "deployed to prod" "Once it's deployed to prod, record it"
step_is stages 'deployed to staging' 'kit-status mark nightly deployed staging' "The kit doesn't know this repo's deploy command"
step_is stages 'deployed to prod' 'kit-status mark nightly deployed prod'

# ================================================================================================================
# mocks/workspace: src/pkga with a remote, src/pkgb without; no evidence
# ================================================================================================================
export KIT_ADAPTER="$CORE/tests/mocks/workspace/kit/adapter.conf" VCMD="ws-verify quick"
ROOT="$WORK/ws"; mkdir -p "$ROOT/.wskit" "$ROOT/src"; cd "$ROOT" || exit 2
printf 'BASE_BRANCH=main\n' > .wskit/kit.conf
for p in pkga pkgb; do
  new_git "src/$p"; printf 'test -f README.md\n' > "src/$p/build.sh"
  printf '.claude/worktrees/\n' > "src/$p/.git/info/exclude"
  git -C "src/$p" add -A; git -C "src/$p" commit -qm build
done
remote_for "$ROOT/src/pkga"
export MOCK_NOW=1900000000; echo $(( MOCK_NOW + 10 * 3600 )) > .wskit/credential
printf 'T1||succeeds normally in pkga\nT2||succeeds normally in pkgb\n' | spec specs ws1
night ws1

# ---- the mock's own template with no evidence: the control (0.2.3's lines, less the evidence comment)
report workspace-noevidence
check_actions workspace-noevidence "$(grep -v '^# attach ' "$FIX/workspace.txt")"

# ---- 3. a template whose first line is note:, before any step:
printf '%s\n' 'note: Review {{SHIP}} in {{REPO}}.' 'step: Switch to {{SHIP}}' 'git switch {{SHIP}}' > "$WORK/ws-note.txt"
tamper workspace wsnote "$WORK/ws-note.txt"
report workspace-note-first "$T_ADAPTER"
check_actions workspace-note-first "$(grep -vE '^(# attach |wsctl )' "$FIX/workspace.txt")"
out=$(where_is '^Review feature/ws1 in (src/)?pkga\.$')
eq "workspace-note-first: the note is prose inside a step, before its block, once" "$out" step
out=$(awk '/^\*\*Step [0-9]+ — Go to (src\/)?pkga\*\*/ {a = 1} a && /^\*\*Step [0-9]+ — Go to (src\/)?pkgb\*\*/ {exit} a' <<<"$SEC")
has "workspace-note-first: the note sits in pkga's steps" '^Review feature/ws1 in (src/)?pkga\.$'
step_is workspace-note-first 'Switch to feature/ws1' 'git switch feature/ws1'

# ---- 3b. the core's own template in a workspace, no evidence: its manual last step, then the next repo's "Go to"
tamper workspace wscore "$CORE/templates/morning-actions.txt"
report workspace-core-template "$T_ADAPTER"
check_actions workspace-core-template "$(grep -v '^# attach ' "$FIX/workspace.txt" | sed '/^wsctl /c\git push -u origin feature/ws1')"
order workspace-core-template 'Go to (src/)?pkga' 'Switch to feature/ws1' 'Push it' 'Open a CR from feature/ws1 into main, titled "ws1"' \
  'Go to (src/)?pkgb' 'Read the change' 'Merge it into main' 'Go back to the workspace root' 'Record that the CR is open' \
  "Once it's merged, record it" 'deploy' "Remove the night's merged"
step_is workspace-core-template 'Switch to feature/ws1' 'git switch feature/ws1'
step_is workspace-core-template 'Push it' 'git push -u origin feature/ws1'
step_is workspace-core-template 'Open a CR from feature/ws1 into main' -

finish
