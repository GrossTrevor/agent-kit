#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks and $
# The morning report's Morning actions section in copy-ready steps (user-steps T3: R16-R21, R24). Real short Hawthorne
# runs with the stub lead, on the web mock (a remote, evidence), a repo with no remote (two specs, a worktree left
# behind) and the workspace mock (one repo with a remote, one without). For each, and for jq edits of the web run file
# (a campaign stage, partial, no evidence) and a kit with deploy stages: the section passes `steps_lint --generated`,
# its steps are numbered from 1 across it, and the lines inside its fences are 0.2.3's for the same state, minus the
# comments R17 moves (tests/fixtures/steps-report/*.txt, captured from 0.2.3's report; @WORK@ stands for the test's
# temporary directory). Then the template grammar (`step:`, `note:`), the core's own template, a missing template.
# The harness is copied from tests/test-contract.sh, which stays as it is (D-1). Synthetic data only. SHOW=1 prints
# each command's output, KEEP=1 keeps the reports (report-<case>.md in the kept directory).
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
FIX="$CORE/tests/fixtures/steps-report"
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify" STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"; chmod +x "$WORK/bin/claude"
printf '#!/usr/bin/env bash\ncat >> "%s/notify.log"; echo >> "%s/notify.log"\n' "$WORK" "$WORK" > "$WORK/bin/notify"
printf '#!/usr/bin/env bash\necho "NAME   IMAGE   STATUS"\n' > "$WORK/bin/docker"
# The two kits' verify commands. mock-verify plays a web kit's; ws-verify runs each repo's build.sh.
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

# ---- reading a report ---------------------------------------------------------------------------------------------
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
check_actions() {  # check_actions <case> [<fixture>]: lint, numbering, and the fence lines against the fixture
  local c=$1 fx=${2:-} lint n nums want
  [[ -n "$SEC" ]] || { bad "$c: the report has a Morning actions section"; return; }
  if lint=$(steps_lint --generated - <<<"$SEC"); then ok; else out="$lint"$'\n'"$SEC"; bad "$c: steps_lint --generated passes on Morning actions"; fi
  n=$(steps_count - <<<"$SEC")
  if (( n > 0 )); then ok; else out=$SEC; bad "$c: Morning actions holds step blocks"; fi
  nums=$(headers | LC_ALL=C sed -E 's/^\*\*Step ([0-9]+) .*/\1/' | paste -sd' ')
  want=$(seq -s' ' 1 "$n"); out=$SEC; eq "$c: steps numbered 1 to $n across the section" "$nums" "$want"
  out=$SEC; has "$c: the zsh line follows the opening sentence" 'setopt interactivecomments'
  # Each kit-status mark line, local review or merge line and workspace cd line is a step of its own (R21).
  local crowded; crowded=$(awk '/^```(bash|text)$/ {f = 1; n = 0; m = 0; next}
    f && /^```$/ {f = 0; if (m && n > 1) print "a block of " n " lines holds " w; next}
    f {n++; if ($0 ~ /^(kit-status mark |cd |git (-C [^ ]+ )?diff |git (-C [^ ]+ )?switch [^ ]+ && )/) {m = 1; w = $0}}' <<<"$SEC")
  out=$crowded; eq "$c: each mark, review, merge and cd line is its own step" "$crowded" ""
  out=$SEC; hasnt "$c: no comment that R17 moves is left in a fence" "^# (once it's merged|deploy |this repo has no remote)"
  [[ -z "$fx" ]] && return
  out=$SEC; eq "$c: the fence lines are 0.2.3's, minus the moved comments ($fx)" "$(fence_lines <<<"$SEC")" "$(cat "$FIX/$fx")"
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
    out=$txt; has "$c: /$re/ says what to do" '^[^*`-].'
  else out=$txt; eq "$c: /$re/'s block" "$(awk '/^```(bash|text)$/ {f = 1; next} f && /^```$/ {exit} f' <<<"$txt")" "$want"; fi
  for r in "$@"; do out=$txt; has "$c: /$re/ says /$r/" "$r"; done
}
cleanup_step() {  # cleanup_step <case>: the cleanup is a step under its heading, and the first bash block there
  local c=$1 first byawk
  first=$(awk '/^### Clean up merged worktree branches$/ {on = 1; next} on && /^\*\*Step / {print; exit} on && /^```/ {print "a fence first"; exit}' <<<"$SEC")
  out=$SEC; eq "$c: the first step under Clean up removes the worktrees" "$(sed -E 's/^\*\*Step [0-9]+ — //' <<<"$first")" "Remove the night's merged worktrees and branches**"
  # The awk tests/test-contract.sh uses to run it as written.
  byawk=$(awk '/^### Clean up/ {on = 1; next} on && /^```bash/ {c = 1; next} c && /^```/ {exit} c' <<<"$SEC")
  eq "$c: and its block is the first bash block there" "$(step_of "Remove the night's merged worktrees" | awk '/^```bash$/ {f = 1; next} f && /^```$/ {exit} f')" "$byawk"
}
tamper() {  # tamper <name> <template path>: a copy of the web mock kit with this morning-actions template; sets T_ADAPTER
  local d="$WORK/$1"; mkdir -p "$d/kit"; cp "$CORE/tests/mocks/web/kit/"* "$d/kit/"
  sed -i "s|^MORNING_ACTIONS_TEMPLATE=.*|MORNING_ACTIONS_TEMPLATE=$2|" "$d/kit/adapter.conf"; T_ADAPTER="$d/kit/adapter.conf"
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

report web
check_actions web web.txt
order web 'Send ship/nightly for review' 'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged worktrees and branches"
step_is web 'Send ship/nightly for review' "$(printf '%s\n' 'git switch ship/nightly' 'git push -u origin ship/nightly' \
  'gh pr create --base main --head ship/nightly --title "nightly" --body-file .agent/evidence/nightly.md')"
step_is web 'Record that the PR is open' 'kit-status mark nightly pr-open'
step_is web "Once it's merged, record it" 'kit-status mark nightly merged'
step_is web 'deploy' 'kit-status mark nightly deployed <stage>' '\(optional: skip if you don.t deploy this\)' \
  "The kit doesn't know this repo's deploy command" '<stage>'
out=$SEC; has "web: the Evidence line stays above the steps" '^Evidence: `\.agent/evidence/nightly\.md`$'
cleanup_step web
# Moab's check-in copies the section with blank runs squeezed (lib/moab/checkin.sh:52): it still lints.
if lint=$(sed '/^$/N;/^\n$/D' <<<"$SEC" | steps_lint --generated -); then ok; else out=$lint; bad "web: the check-in's copy still passes steps_lint --generated"; fi

# ---- a campaign stage that covers part of the spec: the check-in records the merge, so no marks
edit_run '.campaign = {name: "demo", stage: "S1"} | .specs[0].scoped = true'
report campaign
check_actions campaign web-campaign.txt
order campaign 'Send ship/nightly for review' "Once it's merged, the next check-in picks it up" "Remove the night's merged worktrees"
step_is campaign "Once it's merged, the next check-in picks it up" - '`moab checkin demo`'
out=$SEC; hasnt "campaign: no kit-status mark" 'kit-status mark'

# ---- a campaign stage that covers the whole spec: the usual marks
edit_run '.campaign = {name: "demo", stage: "S1"}'
report campaign-whole
check_actions campaign-whole web.txt
order campaign-whole 'Send ship/nightly' 'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"

# ---- partial
edit_run '.specs[0].partial = true'
report partial
check_actions partial web.txt
out=$SEC; has "partial: the Partial line" '^Partial: some tasks are parked'
order partial 'Send ship/nightly' 'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"

# ---- no evidence
edit_run 'del(.specs[0].evidence)'
report no-evidence
check_actions no-evidence web-noevidence.txt
step_is no-evidence 'Send ship/nightly for review' "$(printf '%s\n' 'git switch ship/nightly' 'git push -u origin ship/nightly' \
  'gh pr create --base main --head ship/nightly --title "nightly" --fill')"
out=$SEC; hasnt "no-evidence: no Evidence line" '^Evidence:'

# ---- the template grammar: step: and note:, the {{?EVIDENCE}} and {{!EVIDENCE}} prefixes first (still no evidence)
tamper stepped "$FIX/stepped-template.txt"; STEPPED=$T_ADAPTER
report stepped-noevidence "$STEPPED"
check_actions stepped-noevidence
order stepped-noevidence 'Switch to ship/nightly' 'Push it' 'Write the description by hand' 'Open a PR into main' \
  'Send ship/nightly for review' 'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"
step_is stepped-noevidence 'Write the description by hand' - '^There is no evidence file for nightly\.$'
out=$SEC; hasnt "stepped-noevidence: {{?EVIDENCE}} lines are dropped" 'Check the evidence|It is \.agent'

edit_run '.'
report stepped "$STEPPED"
check_actions stepped
order stepped 'Switch to ship/nightly' 'Push it' 'Check the evidence' 'Open a PR into main' 'Send ship/nightly for review' \
  'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"
out=$(awk '/^### nightly$/ {on = 1; next} on && /^\*\*Step / {exit} on' <<<"$SEC")
has "stepped: a note before any step is prose in the spec's section" '^These steps are for nightly\.$'
step_is stepped 'Switch to ship/nightly' 'git switch ship/nightly'
step_is stepped 'Push it' 'git push -u origin ship/nightly' '^This publishes ship/nightly to the remote\.$'
step_is stepped 'Check the evidence' - '^It is \.agent/evidence/nightly\.md\.$'
step_is stepped 'Open a PR into main' - '^Title it "nightly"\.$'
step_is stepped 'Send ship/nightly for review' 'git log --oneline -1 ship/nightly'
out=$SEC; hasnt "stepped: {{!EVIDENCE}} lines are dropped" 'Write the description by hand'
hasnt "stepped: no step: or note: prefix is printed" '^(step|note):'
hasnt "stepped: no placeholder is left" '\{\{'

# ---- the core's own template: three steps, the third manual
out=$(cat "$CORE/templates/morning-actions.txt")
eq "the core template has three step: lines" "$(grep -c '^step: ' <<<"$out")" 3
tamper coretpl "$CORE/templates/morning-actions.txt"
report core-template "$T_ADAPTER"
check_actions core-template
order core-template 'Switch to ship/nightly' 'Push it' 'Open a PR from ship/nightly into main, titled "nightly"' \
  'Record that the PR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"
step_is core-template 'Switch to ship/nightly' 'git switch ship/nightly'
step_is core-template 'Push it' 'git push -u origin ship/nightly'
step_is core-template 'Open a PR from ship/nightly into main' - '^Describe it with \.agent/evidence/nightly\.md\.$'

# ---- a missing template: a prose line, and no step for it
tamper notpl "$WORK/no-such-template.txt"
report missing-template "$T_ADAPTER"
check_actions missing-template
out=$SEC; has "missing-template: says so" "morning-actions template is missing: $WORK/no-such-template\.txt"
out=$(fence_lines <<<"$SEC"); hasnt "missing-template: as prose, not in a block" 'template is missing'
out=$SEC; hasnt "missing-template: no step for the template" 'Send ship/nightly for review'

# ---- a spec with deploy stages: one optional step per stage
kit-status set nightly stages staging,prod >/dev/null
report stages
check_actions stages web-stages.txt
order stages 'Send ship/nightly for review' 'Record that the PR is open' "Once it's merged, record it" 'staging' 'prod' "Remove the night's merged"
step_is stages 'staging' 'kit-status mark nightly deployed staging' '\(optional: skip if you don.t deploy this\)' "deploy command"
step_is stages 'prod' 'kit-status mark nightly deployed prod' '\(optional: skip if you don.t deploy this\)'

# ================================================================================================================
# no remote: two specs (the numbers run across both), a worktree holding a file git doesn't have
# ================================================================================================================
ROOT="$WORK/localrepo"; new_git "$ROOT"; cd "$ROOT" || exit 2
mkdir -p .kit; printf 'BASE_BRANCH=main\n' > .kit/mock.conf
printf '{"name":"root","private":true,"scripts":{"test":"node --test"}}\n' > package.json; printf '{"lockfileVersion":3}\n' > package-lock.json
printf '.agent/\n.claude/worktrees/\n' > .git/info/exclude
git add -A; git commit -qm "local only"
printf 'T1||succeeds normally\n' | spec docs/specs tidy
printf 'T2||succeeds normally\n' | spec docs/specs spare
git add -A docs; git commit -qm "specs tidy and spare"
touch "$STUB_DIR/worktree" "$STUB_DIR/evidence"
night tidy spare
rm -f "$STUB_DIR/worktree" "$STUB_DIR/evidence"
report local
check_actions local local.txt
order local 'Read the change' 'Merge it into main' "Once it's merged, record it" 'deploy' \
  'Read the change' 'Merge it into main' "Once it's merged, record it" 'deploy' "Remove the night's merged worktrees and branches"
step_is local 'Read the change' 'git diff main...ship/tidy' 'no remote' '\.agent/evidence/tidy\.md'
step_is local 'Merge it into main' 'git switch main && git merge --no-ff --no-edit ship/tidy'
step_is local "Once it's merged, record it" 'kit-status mark tidy merged'
out=$SEC; hasnt "local: no push" 'git push'; hasnt "local: no PR mark" 'pr-open'
out=$(awk '/^### spare$/ {on = 1} on' <<<"$SEC")
has "local: the second spec's review" '^git diff main\.\.\.ship/spare$'; has "and its merge" '^kit-status mark spare merged$'
cleanup_step local
out=$(step_of "Remove the night's merged worktrees")
has "local: the cleanup keeps its comment lines" "^# \.claude/worktrees/agent-T1 holds files git doesn't have \(questions-T1\.md\)"
# The cleanup the report gives works as written (what tests/test-contract.sh:195 does).
bash -c "$(awk '/^### Clean up/ {on = 1; next} on && /^```bash/ {c = 1; next} c && /^```/ {exit} c' <<<"$SEC" | grep -v '^#')" >/dev/null 2>&1
rc=$?; code "local: the cleanup runs" 0
eq "local: no worktree left" "$(git worktree list | wc -l)" 1

# ================================================================================================================
# mocks/workspace: src/pkga with a remote, src/pkgb without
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
touch "$STUB_DIR/evidence"
night ws1
rm -f "$STUB_DIR/evidence"
report workspace
check_actions workspace workspace.txt
order workspace 'Go to (src/)?pkga' 'Send feature/ws1 in (src/)?pkga for review' 'Go to (src/)?pkgb' 'Read the change' 'Merge it into main' \
  'Go back to the workspace root' 'Record that the CR is open' "Once it's merged, record it" 'deploy' "Remove the night's merged"
step_is workspace 'Go to (src/)?pkga' "cd $(printf '%q' "$ROOT/src/pkga")"
step_is workspace 'Send feature/ws1 in (src/)?pkga for review' "$(printf '%s\n' 'git switch feature/ws1' \
  'wsctl review create --repo src/pkga --branch feature/ws1 --onto main --title "ws1"' '# attach .agent/evidence/ws1.md to the CR')"
step_is workspace 'Go to (src/)?pkgb' "cd $(printf '%q' "$ROOT/src/pkgb")"
step_is workspace 'Read the change' 'git diff main...feature/ws1' 'no remote'
step_is workspace 'Go back to the workspace root' "cd $(printf '%q' "$ROOT")"
step_is workspace 'Record that the CR is open' 'kit-status mark ws1 pr-open'
cleanup_step workspace
out=$SEC; hasnt "workspace: the # <repo> lines moved into the headers" '^# src/pkg[ab]$'

finish
