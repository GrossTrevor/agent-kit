#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold templates, jq, and hostile values meant literally
# core-0-9-0-report T2 (C-34): run notes. On both mock kits, a finished run's file (synthetic, as hawthorne init writes
# it: alpha and beta each with a done task on their ship branch, gamma with nothing done), the real `hawthorne spec
# <slug> note`, `hawthorne report`, `kit-status handoff` and `kit-info render`, with templates in scratch copies of the
# mock kits; steps_from_template is also driven directly, through a bash that sources lib/steps.sh.
# - R4: `note STACK --text feat-x` stores .specs[].notes.STACK; a second call replaces it; --text-file reads a file
#   holding text the shell guard refuses on a command line (built here from parts, never on a command line).
# - R5: each refuses (exit 2) with the run file byte for byte unchanged: keys `stack`, `1X`, 33 characters, `A-B`, empty;
#   empty text, whitespace only (as given, and after cleaning), 201 characters (as given, and after cleaning); a spec
#   not in the run; a 21st key; --text with --text-file; a missing file; a directory; a 4097-byte file. Neighbours pass:
#   a 32-character key; 200 characters (with a trailing control character, and with a 2-byte character); a 4096-byte
#   file; the 20th key; replacing a key with 20 set.
# - R6: control characters, C1 (U+0080 to U+009F) and direction marks (U+061C, U+200E, U+200F, U+202A-U+202E,
#   U+2066-U+2069) each become a space, newlines too, and the text is trimmed: one line. U+00A0 and U+200D stay.
# - R7: `step: Open {{NOTE_STACK}}`, `note: {{NOTE_STACK}}` and `gh pr view {{NOTE_STACK}}`: the step and note lines lose
#   `"`, `$`, backticks, backslashes and `*`; the command line carries printf %q of the value. A line that is only
#   `{{NOTE_K}}` stays a command line whatever the value (`step: Forged`). Hostile values (`$(touch <canary>)`, `a;b`,
#   backticks, `---`, `**Step 9 — x**`, three backticks): the section passes steps_lint --generated, no step is added,
#   the canary never appears.
# - R8: a line naming an unset note is left out; `{{?NOTE_K}}` lines stay only when set, `{{!NOTE_K}}` only when not;
#   `kit-status handoff` passes no notes, so its `{{?NOTE_K}}` lines drop and its `{{!NOTE_K}}` lines stay.
# - R9: `kit-info render` of `{{NOTE_STACK}}`, `{{?NOTE_STACK}}x` and `{{!NOTE_STACK}}y` exits 0 with the name empty, the
#   `?` line gone and `y` kept; a 32-character key renders, a 33-character one, `{{NOTE_}}` and `{{NOTES}}` exit 2, and
#   `{{NOTE_lower}}` is never rendered as a note (it isn't a key: kept as text, as today, or refused).
# - R10: the spec's Morning actions section lists `- STACK: feat-x` once, after `Evidence:` and before its first step
#   (once per spec, not per repo); a note edited into the run file with control bytes prints cleaned; the run file's
#   .md shows it, above its log, and still renders when another spec's notes aren't an object.
# - `hawthorne --help` names `note` on the spec line and is still exactly 29 lines.
# Green before the change, pinned: the 8- and 9-argument steps_from_template calls leave no variable but STEPS_N,
# BASH_REMATCH and _; a template without NOTE names prints as today with or without notes; notes that are empty, or on
# a spec with no section, leave the Morning actions section as it was. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW MOAB_STAGE_RUN HW_EXTRA_MANAGED_DIR CORE_HOME KIT_STATUS_NOW
unset CLAUDE_PROJECT_DIR VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION GUARD_HOOK RUN_FOLD_FIXUPS GIT_DIR GIT_WORK_TREE KIT_NAME XDG_STATE_HOME ACTIONS_DIR
unset MORNING_ACTIONS_TEMPLATE HANDOFF_TEMPLATE REVIEW_UNIT
umask 022
mkdir -p "$HOME/.claude" "$WORK/kits"
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info" LIB="$CORE/lib/steps.sh"
# shellcheck source=../lib/steps.sh
. "$LIB"
US=$'\x1f' RS=$'\x1e'
ID=20261221T010000Z
# No session runs here; the stub only answers --help, recording nothing.
printf '%s\n' '#!/usr/bin/env bash' 'if [[ "${1:-}" == --help ]]; then echo "--settings --permission-mode --disallowedTools"; fi' 'exit 0' \
  > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"

# ---- Helpers -----------------------------------------------------------------------------------------------------------
show() { if (( SHOW )); then printf '\n$ %s\n%s\n' "$1" "$out"; fi; return 0; }
lint_ok() {  # lint_ok <label> <text>
  local l
  if l=$(steps_lint --generated - <<<"$2"); then ok; else out="$l"$'\n'"$2"; bad "$1: passes steps_lint --generated"; fi
}
lno() {  # lno <text> <fixed text>: the number of the first line holding it, or 0
  T=$2 awk 'index($0, ENVIRON["T"]) {print NR; f = 1; exit} END {if (!f) print 0}' <<<"$1"
}
lno_x() {  # lno_x <text> <exact line>: the number of the first line that is exactly it, or 0
  T=$2 awk '$0 == ENVIRON["T"] {print NR; f = 1; exit} END {if (!f) print 0}' <<<"$1"
}
count_x() {  # count_x <text> <exact line>: how many lines are exactly it
  T=$2 awk '$0 == ENVIRON["T"] {n++} END {print n + 0}' <<<"$1"
}
first_step() {  # first_step <text>: the number of the first step header line, or 0
  awk 'index($0, "**Step ") == 1 {print NR; f = 1; exit} END {if (!f) print 0}' <<<"$1"
}
step_of() {  # step_of <text> <fixed text in the header>: that first step, from its header to the --- after it
  T=$2 awk '!on && index($0, "**Step ") == 1 && index($0, ENVIRON["T"]) {on = 1; print; next} on && $0 == "---" {exit} on' <<<"$1"
}
nsteps() { steps_count - <<<"$1"; }
scratch_kit() {  # scratch_kit <name> <mock> [lines...]: a copy of the mock's kit with lines appended; prints adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
branch_at() {  # branch_at <repo> <branch> <from>: a branch with one commit of its own, back on <from> after
  git -C "$1" switch -q -c "$2" "$3" || exit 2
  printf 'synthetic work on %s\n' "$2" > "$1/${2//\//-}.txt"; git -C "$1" add "${2//\//-}.txt"; git -C "$1" commit -qm "$2"
  git -C "$1" switch -q "$3" || exit 2
}
spec_row() {  # spec_row <slug> <title> <ship> <evidence or ->
  jq -cn --arg s "$1" --arg t "$2" --arg b "$3" --arg e "$4" '{slug: $s, title: $t, ship: $b, from: null, scoped: false,
    finished: true, verify_line: "VERIFY full: PASS (1 steps)", evidence: (if $e == "-" then null else $e end), level: "LOW",
    change_report: null, partial: false}'
}
task_row() {  # task_row <slug> <id> <status> <branch or ->
  jq -cn --arg s "$1" --arg i "$2" --arg st "$3" --arg b "$4" '{slug: $s, id: $i, goal: "synthetic goal", size: "S",
    deps: [], verify: null, status: $st, attempts: 1, failures: [], parked: null, branch: (if $b == "-" then null else $b end),
    verify_line: "VERIFY fast: PASS (1 steps)", started: "2026-12-21T01:05:00Z", finished: "2026-12-21T01:10:00Z"}'
}
run_file() {  # run_file <ship prefix>: the finished run's file, as hawthorne init writes it, in $RJ
  local p=$1 specs tasks
  mkdir -p "$HWD" || exit 2
  specs=$(jq -sc . <<<"$(spec_row alpha 'Alpha change' "${p}alpha" ".agent/evidence/${p}alpha.md"; spec_row beta 'Beta change' "${p}beta" -; spec_row gamma 'Gamma change' "${p}gamma" -)")
  tasks=$(jq -sc . <<<"$(task_row alpha T1 "done" "task/alpha-T1"; task_row beta T1 "done" "task/beta-T1"; task_row gamma T1 pending -)")
  jq -n --arg base trunk --arg id "$ID" --argjson specs "$specs" --argjson tasks "$tasks" '
    {schema: 1, id: $id, created: "2026-12-21T01:00:00Z", base: $base, base_sha: null, refs_sha: null,
     approved: null, campaign: null, budget_seconds: 3600, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 0,
     heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n## Must park\nschema\n", specs: $specs, tasks: $tasks,
     decisions: [], stop_reason: "all-done", stop_detail: null, finished_at: "2026-12-21T01:30:00Z",
     segment_started: null, session: null, restarts: 0, safety: null, log: [{at: "2026-12-21T01:00:00Z", text: "run created"}]}' \
    > "$RJ" || exit 2
  printf '%s\n' "$ID" > "$HWD/current"
}
edit_run() { jq "$@" "$RJ" > "$WORK/rj.tmp" && cat "$WORK/rj.tmp" > "$RJ"; }  # edit_run <jq args>
nval() {  # nval <slug> <key>: the stored note, or <unset>
  jq -r --arg s "$1" --arg k "$2" '.specs[] | select(.slug == $s) | (.notes // {})[$k] // "<unset>"' "$RJ"
}
nlen() { jq -r --arg s "$1" --arg k "$2" '.specs[] | select(.slug == $s) | (.notes // {})[$k] | length' "$RJ"; }
ncount() { jq -r --arg s "$1" '.specs[] | select(.slug == $s) | (.notes // {}) | length' "$RJ"; }
note() {  # note <hawthorne spec args...>: in the main checkout, with the scratch kit
  out=$(cd "$MAIN" && KIT_ADAPTER="$KA" "$HW" spec "$@" 2>&1); rc=$?; show "hawthorne spec $*"
}
accept() {  # accept <label> <hawthorne spec args...>
  local L=$1; shift
  note "$@"; code "$L: accepted (exit 0)" 0
}
refuse() {  # refuse <label> <hawthorne spec args...>: exit 2, and the run file byte for byte as it was
  local L=$1; shift
  cp "$RJ" "$WORK/before.json"
  note "$@"; code "$L: refused (exit 2)" 2
  if cmp -s "$RJ" "$WORK/before.json"; then ok; else out=$(diff <(jq . "$WORK/before.json") <(jq . "$RJ")); bad "$L: the run file is byte for byte unchanged"; fi
}
report() {  # report <label>: hawthorne report into $REP; $SEC is its Morning actions, checked with steps_lint
  REP=$(cd "$MAIN" && KIT_ADAPTER="$KA" "$HW" report 2>&1); rc=$?; out=$REP; show "hawthorne report ($1)"
  code "$1: hawthorne report exits 0" 0
  SEC=$(awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$REP")
  if [[ -n "$SEC" ]]; then ok; else bad "$1: the report has a Morning actions section"; fi
  lint_ok "$1: Morning actions" "$SEC"
}
spec_sec() {  # spec_sec <slug>: that spec's part of $SEC, from its ### heading to the next ###
  T="### $1" awk '$0 == ENVIRON["T"] {on = 1; print; next} on && /^### / {exit} on' <<<"$SEC"
}
md_top() { awk '/^## Log$/ {exit} 1' "$MD"; }  # the run file's .md above its log
gh_lines() {  # gh_lines <label> <value>: every `gh pr view` line carries printf %q of it, once per repo with a section
  local L=$1 v=$2 q1 q2 lines n=0 l good=1
  q1=$(printf '%q' "$v"); q2=$(LC_ALL=C bash -c 'printf %q "$1"' _ "$v")
  lines=$(grep -E '^gh pr view' <<<"$SEC" || true)
  while IFS= read -r l; do
    [[ -n "$l" ]] || continue
    n=$((n + 1))
    [[ "$l" == "gh pr view $q1" || "$l" == "gh pr view $q2" ]] || good=0
  done <<<"$lines"
  if (( good && n == ${#REPOS[@]} )); then ok
  else out="wanted ${#REPOS[@]} line(s): gh pr view $q1"$'\n'"got:"$'\n'"$lines"; bad "$L: the command line is gh pr view <printf %q of the value>"; fi
}
no_bytes() {  # no_bytes <label> <text> <bytes>...: none of them in the text
  local L=$1 t=$2 b; shift 2
  for b in "$@"; do
    if [[ "$t" == *"$b"* ]]; then out=$(printf '%s' "$b" | od -An -tx1); bad "$L: no byte sequence$out"; else ok; fi
  done
}

# ==== hawthorne --help =================================================================================================
run "$HW" --help
code "help: exits 0" 0
eq "help: still exactly 29 lines" "$(wc -l <<<"$out" | tr -d ' ')" 29
SPECL=$(grep -F 'hawthorne spec <slug>' <<<"$out" || true)
eq "help: one spec line" "$(grep -c . <<<"$SPECL")" 1
if [[ "$SPECL" == *"note <KEY>"* && "$SPECL" == *"--text-file"* && "$SPECL" == *"done --verify-line"* ]]; then ok
else out=$SPECL; bad "help: the spec line names done and note <KEY> ... --text-file"; fi

# ==== steps_from_template, driven directly =============================================================================
sft() {  # sft <template> [<notes>]: steps_from_template's output in $out; 8 arguments without <notes>, 9 with
  if (( $# == 1 )); then
    run bash --noprofile --norc -c '. "$1" || exit 9; steps_reset; steps_from_template "$2" alpha "A title" ship/alpha trunk - . PR' _ "$LIB" "$1"
  else
    run bash --noprofile --norc -c '. "$1" || exit 9; steps_reset; steps_from_template "$2" alpha "A title" ship/alpha trunk - . PR "$3"' _ "$LIB" "$1" "$2"
  fi
}
D='—'
# Pinned: a template without NOTE names prints as today, with no notes, empty notes or notes it doesn't name.
printf '%s\n' 'step: One' 'git switch {{SHIP}}' 'note: by hand {{TITLE}}' 'step: Two' 'note: just this' > "$WORK/plain.txt"
WANT_PLAIN=$(printf '%s\n' "" "---" "" "**Step 1 $D One**" "by hand A title" '```bash' 'git switch ship/alpha' '```' "" "---" "" "**Step 2 $D Two**" "just this")
sft "$WORK/plain.txt"; code "pinned: the 8-argument call returns 0" 0
eq "pinned: a template without NOTE names, 8 arguments, prints as today" "$out" "$WANT_PLAIN"
sft "$WORK/plain.txt" ""; code "pinned: with empty notes, returns 0" 0
eq "pinned: ... and with empty notes" "$out" "$WANT_PLAIN"
sft "$WORK/plain.txt" "STACK${US}feat-x${RS}OTHER${US}v2"
eq "pinned: ... and with notes it doesn't name" "$out" "$WANT_PLAIN"

# Pinned: what calling leaves behind (test-steps.sh R15, test-status-handoff.sh's contract check), 8 and 9 arguments.
run bash --noprofile --norc -c '
  set -uo pipefail
  v1="" v2="" v3=""
  . "$1"
  leaves() {
    LC_ALL=C comm -13 <(printf "%s\n" "$1") <(printf "%s\n" "$2") | while read -r v; do
      case $v in STEPS_N|BASH_REMATCH|_) ;; *) echo "$3 leaves: $v" ;; esac
    done
  }
  v1=$(compgen -v | LC_ALL=C sort)
  steps_reset
  steps_from_template "$2" alpha "A title" ship/alpha trunk - . PR > /dev/null; echo "rc8=$?"
  v2=$(compgen -v | LC_ALL=C sort)
  leaves "$v1" "$v2" "the 8-argument call"
  steps_from_template "$2" alpha "A title" ship/alpha trunk - . PR "$3" > /dev/null; echo "rc9=$?"
  v3=$(compgen -v | LC_ALL=C sort)
  leaves "$v1" "$v3" "the 9-argument call"
  echo "STEPS_N=$STEPS_N"
' _ "$LIB" "$WORK/plain.txt" "STACK${US}feat-x${RS}OTHER${US}v2"
has "pinned: the 8-argument call returns 0" '^rc8=0$'
has "pinned: the 9-argument call returns 0" '^rc9=0$'
hasnt "pinned: calling steps_from_template leaves no variable but STEPS_N, BASH_REMATCH and _" ' leaves: '
has "pinned: STEPS_N counts both calls' steps" '^STEPS_N=4$'

# R8, directly: unset names drop the line; {{?…}} only when set, {{!…}} only when not; a key that is a prefix of
# another is its own key.
printf '%s\n' 'step: S' 'echo a {{NOTE_SET}}' 'echo b {{NOTE_UNSET}}' '{{?NOTE_SET}}echo c' '{{?NOTE_UNSET}}echo d' \
  '{{!NOTE_SET}}echo e' '{{!NOTE_UNSET}}echo f' 'echo g {{NOTE_OTHER}}' 'echo h {{NOTE_SE}}' 'note: about {{NOTE_UNSET}}' \
  > "$WORK/r8.txt"
sft "$WORK/r8.txt" "SET${US}v1${RS}OTHER${US}v2"
code "R8 (direct): returns 0" 0
eq "R8 (direct): unset lines left out, ? only when set, ! only when not" "$out" \
  "$(printf '%s\n' "" "---" "" "**Step 1 $D S**" '```bash' 'echo a v1' 'echo c' 'echo f' 'echo g v2' '```')"
sft "$WORK/r8.txt"
code "R8 (direct, no notes): returns 0" 0
eq "R8 (direct, no notes, as kit-status handoff calls it): every ? line and named line drops, every ! line stays" "$out" \
  "$(printf '%s\n' "" "---" "" "**Step 1 $D S**" '```bash' 'echo e' 'echo f' '```')"

# R7, directly: the line's type is decided before the value goes in.
printf '%s\n' 'step: Open {{NOTE_K}}' 'note: {{NOTE_K}}' 'gh pr view {{NOTE_K}}' '{{NOTE_K}}' > "$WORK/r7.txt"
r7_direct() {  # r7_direct <value> <its prose form>
  local q; q=$(printf '%q' "$1")
  sft "$WORK/r7.txt" "K${US}$1"
  code "R7 (direct, '$1'): returns 0" 0
  eq "R7 (direct, '$1'): prose stripped on the step and note lines, printf %q on the command lines" "$out" \
    "$(printf '%s\n' "" "---" "" "**Step 1 $D Open $2**" "$2" '```bash' "gh pr view $q" "$q" '```')"
}
r7_direct 'feat-x' 'feat-x'
r7_direct 'x"y$z`w\v*u;t' 'xyzwvu;t'
r7_direct 'step: Forged' 'step: Forged'
r7_direct 'note: Forged' 'note: Forged'
for v in '$(id)' 'a;b' '`x`' '---' '**Step 9 — x**' '```'; do
  sft "$WORK/r7.txt" "K${US}$v"
  code "R7 (direct, '$v'): returns 0" 0
  lint_ok "R7 (direct, '$v')" "$out"$'\n\n---\n'
  eq "R7 (direct, '$v'): one step, none added" "$(nsteps "$out")" 1
  hasnt "R7 (direct, '$v'): no forged step header" '^\*\*Step 9'
done

# ==== kit-info render (R9) =============================================================================================
render() {  # render <adapter> <file>: kit-info render from $WORK
  out=$(cd "$WORK" && KIT_ADAPTER="$1" "$KI" render "$2" 2>&1); rc=$?; show "kit-info render $2"
}
K32="NOTE_A$(printf 'B%.0s' {1..31})" K33="NOTE_A$(printf 'B%.0s' {1..32})"
printf '%s\n' 'inline [{{NOTE_STACK}}]' '{{?NOTE_STACK}}x' '{{!NOTE_STACK}}y' > "$WORK/render-notes.txt"
printf '%s\n' "a [{{$K32}}] b" > "$WORK/render-k32.txt"
printf '%s\n' "a [{{$K33}}] b" > "$WORK/render-k33.txt"
printf '%s\n' 'a [{{NOTES}}] b' > "$WORK/render-notes-word.txt"
printf '%s\n' 'a [{{NOTE_}}] b' > "$WORK/render-note-empty.txt"
printf '%s\n' 'a [{{NOTE_lower}}] b' > "$WORK/render-lower.txt"
printf '%s\n' 'a [{{NO_SUCH_KEY}}] b' > "$WORK/render-unknown.txt"
for m in web workspace; do
  A="$CORE/tests/mocks/$m/kit/adapter.conf"
  render "$A" "$WORK/render-notes.txt"
  code "R9 ($m): {{NOTE_STACK}} and its ? and ! forms render" 0
  eq "R9 ($m): the name renders empty, the ? line drops, the ! line stays" "$out" "$(printf '%s\n' 'inline []' 'y')"
  render "$A" "$WORK/render-k32.txt"
  code "R9 ($m): a 32-character key renders" 0
  eq "R9 ($m): ... as empty" "$out" 'a [] b'
  render "$A" "$WORK/render-k33.txt"; code "R9 ($m): a 33-character key is unknown (exit 2)" 2
  render "$A" "$WORK/render-notes-word.txt"; code "R9 ($m): {{NOTES}} is still unknown (exit 2)" 2
  render "$A" "$WORK/render-note-empty.txt"; code "R9 ($m): {{NOTE_}} is unknown (exit 2)" 2
  render "$A" "$WORK/render-unknown.txt"; code "R9 ($m): {{NO_SUCH_KEY}} is still unknown (exit 2)" 2
  render "$A" "$WORK/render-lower.txt"
  if [[ "$rc" == 2 ]] || [[ "$rc" == 0 && "$out" == 'a [{{NOTE_lower}}] b' ]]; then ok
  else bad "R9 ($m): {{NOTE_lower}} isn't a note: kept as text (as today) or refused, never rendered empty (exit $rc)"; fi
done

# ==== The two mocks ====================================================================================================
TPL="$WORK/kits/morning-notes.txt" HTPL="$WORK/kits/handoff-notes.txt"
printf '%s\n' 'step: Review {{SHIP}}' 'git log --oneline {{BASE}}..{{SHIP}}' '{{?NOTE_STACK}}echo stack-is-set' \
  '{{!NOTE_STACK}}echo stack-is-unset' 'echo missing {{NOTE_MISSING}}' 'step: Open {{NOTE_STACK}}' 'note: {{NOTE_STACK}}' \
  'gh pr view {{NOTE_STACK}}' > "$TPL"
printf '%s\n' 'step: Hand off {{SHIP}}' 'git push origin {{SHIP}}' '{{?NOTE_STACK}}echo stack-set-line' \
  '{{!NOTE_STACK}}echo stack-unset-line' 'echo inline {{NOTE_STACK}}' > "$HTPL"
make_web() {  # one repo with a remote, so the kit's template is used; ship/alpha and ship/beta
  MAIN="$WORK/web/repo"; new_git "$MAIN" trunk
  mkdir -p "$MAIN/.kit"; printf 'BASE_BRANCH=trunk\n' > "$MAIN/.kit/mock.conf"
  printf '.agent/\n' >> "$MAIN/.git/info/exclude"
  git -C "$MAIN" add .kit; git -C "$MAIN" commit -qm kit
  git init -q --bare "$WORK/web/remote.git"; git -C "$MAIN" remote add origin "$WORK/web/remote.git"
  branch_at "$MAIN" task/alpha-T1 trunk; git -C "$MAIN" branch ship/alpha task/alpha-T1
  branch_at "$MAIN" task/beta-T1 trunk; git -C "$MAIN" branch ship/beta task/beta-T1
  KA=$(scratch_kit web-notes web "MORNING_ACTIONS_TEMPLATE=$TPL" "HANDOFF_TEMPLATE=$HTPL")
  PFX=ship/ REPOS=("$MAIN")
}
make_workspace() {  # two repos with remotes, feature/alpha in both, feature/beta in pkga
  local p
  MAIN="$WORK/ws"; mkdir -p "$MAIN/.wskit" "$MAIN/src"; printf 'BASE_BRANCH=trunk\n' > "$MAIN/.wskit/kit.conf"
  for p in pkga pkgb; do
    new_git "$MAIN/src/$p" trunk
    git init -q --bare "$WORK/ws-$p.git"; git -C "$MAIN/src/$p" remote add origin "$WORK/ws-$p.git"
    branch_at "$MAIN/src/$p" "task/alpha-$p" trunk; git -C "$MAIN/src/$p" branch feature/alpha "task/alpha-$p"
  done
  branch_at "$MAIN/src/pkga" task/beta-T1 trunk; git -C "$MAIN/src/pkga" branch feature/beta task/beta-T1
  KA=$(scratch_kit ws-notes workspace "MORNING_ACTIONS_TEMPLATE=$TPL" "HANDOFF_TEMPLATE=$HTPL")
  PFX=feature/ REPOS=("$MAIN/src/pkga" "$MAIN/src/pkgb")
}

pinned_report() {
  local L="pinned ($M)" sec0
  report "$L: no notes"; sec0=$SEC
  if [[ "$sec0" != *"- STACK:"* ]]; then ok; else out=$sec0; bad "$L: no note line"; fi
  edit_run '.specs |= map(if .slug == "alpha" then .notes = {} else . end)'
  report "$L: empty notes"
  eq "$L: empty notes print as no notes" "$SEC" "$sec0"
  edit_run '.specs |= map(if .slug == "gamma" then .notes = {STACK: "on-gamma"} else . end)'
  report "$L: notes on a spec with no section"
  eq "$L: a spec with no section shows no notes" "$SEC" "$sec0"
  edit_run '.specs |= map(del(.notes))'
}

r4() {
  local L="R4 ($M)" guard
  accept "$L: note STACK --text feat-x" alpha note STACK --text feat-x
  eq "$L: stored in .specs[].notes.STACK" "$(nval alpha STACK)" feat-x
  eq "$L: on that spec only" "$(ncount beta)/$(ncount gamma)" 0/0
  accept "$L: a second call" alpha note STACK --text feat-y
  eq "$L: replaces it" "$(nval alpha STACK)" feat-y
  eq "$L: one note" "$(ncount alpha)" 1
  # Text the shell guard refuses on a command line: an env file and a publish. It's only ever in the file.
  guard="cat .e""nv.production; npm pub""lish --tag latest"
  printf '%s\n' "$guard" > "$WORK/guard-$M.txt"
  accept "$L: --text-file" alpha note GUARD --text-file "$WORK/guard-$M.txt"
  eq "$L: --text-file stores the file's text, its newline trimmed" "$(nval alpha GUARD)" "$guard"
  eq "$L: two notes" "$(ncount alpha)" 2
}

r5() {
  local L="R5 ($M)" x200 x201
  x200=$(printf 'x%.0s' {1..200}); x201=$(printf 'x%.0s' {1..201})
  refuse "$L: key stack" alpha note stack --text v
  refuse "$L: key 1X" alpha note 1X --text v
  refuse "$L: a 33-character key" alpha note "A$(printf 'B%.0s' {1..32})" --text v
  refuse "$L: key A-B" alpha note A-B --text v
  refuse "$L: an empty key" alpha note "" --text v
  accept "$L: a 32-character key" alpha note "A$(printf 'B%.0s' {1..31})" --text v32
  eq "$L: a 32-character key is stored" "$(nval alpha "A$(printf 'B%.0s' {1..31})")" v32
  refuse "$L: empty text" alpha note E --text ''
  refuse "$L: whitespace only" alpha note E --text $'  \t '
  printf '\001\t  \n\n' > "$WORK/ws-only-$M.txt"
  refuse "$L: whitespace only after cleaning" alpha note E --text-file "$WORK/ws-only-$M.txt"
  refuse "$L: 201 characters" alpha note E --text "$x201"
  printf '%s\001%s\n' "$(printf 'x%.0s' {1..100})" "$(printf 'x%.0s' {1..100})" > "$WORK/x201-$M.txt"
  refuse "$L: 201 characters after cleaning" alpha note E --text-file "$WORK/x201-$M.txt"
  accept "$L: 200 characters" alpha note LONG --text "$x200"
  eq "$L: 200 characters are stored" "$(nlen alpha LONG)" 200
  printf '%s\001\n' "$x200" > "$WORK/x200c-$M.txt"
  accept "$L: 200 characters and a trailing control character" alpha note LONGC --text-file "$WORK/x200c-$M.txt"
  eq "$L: ... stored as the 200, trimmed" "$(nval alpha LONGC)" "$x200"
  accept "$L: 200 characters, one of them 2 bytes" alpha note LONGU --text "$(printf 'x%.0s' {1..199})$(printf '\303\251')"
  eq "$L: lengths count characters" "$(nlen alpha LONGU)" 200
  refuse "$L: a spec not in the run" nosuch note STACK --text v
  printf 'from a file\n' > "$WORK/both-$M.txt"
  refuse "$L: both --text and --text-file" alpha note E --text v --text-file "$WORK/both-$M.txt"
  refuse "$L: a missing file" alpha note E --text-file "$WORK/no-such-note-$M.txt"
  refuse "$L: a directory" alpha note E --text-file "$WORK"
  { printf 'feat-big'; printf ' %.0s' {1..4089}; } > "$WORK/big-$M.txt"
  eq "fixture ($M): a 4097-byte file" "$(wc -c < "$WORK/big-$M.txt" | tr -d ' ')" 4097
  refuse "$L: a file over 4096 bytes" alpha note E --text-file "$WORK/big-$M.txt"
  { printf 'feat-big'; printf ' %.0s' {1..4088}; } > "$WORK/ok-$M.txt"
  eq "fixture ($M): a 4096-byte file" "$(wc -c < "$WORK/ok-$M.txt" | tr -d ' ')" 4096
  accept "$L: a 4096-byte file" alpha note BIG --text-file "$WORK/ok-$M.txt"
  eq "$L: ... stored trimmed" "$(nval alpha BIG)" feat-big
  eq "$L: no refused key was stored" "$(nval alpha E)" '<unset>'
  # Twenty notes on beta: 19 put in the run file, the 20th through the command
  edit_run '.specs |= map(if .slug == "beta" then .notes = ([range(1; 20) | {key: ("N" + (if . < 10 then "0" else "" end) + tostring), value: "v\(.)"}] | from_entries) else . end)'
  eq "fixture ($M): beta has 19 notes" "$(ncount beta)" 19
  accept "$L: the 20th key" beta note N20 --text v20
  eq "$L: beta has 20 notes" "$(ncount beta)" 20
  refuse "$L: a 21st key" beta note N21 --text v21
  accept "$L: replacing a key with 20 set" beta note N05 --text replaced
  eq "$L: ... replaced" "$(nval beta N05)" replaced
  eq "$L: ... still 20" "$(ncount beta)" 20
  refuse "$L: an unknown argument" alpha note E --text v --bogus
}

r6() {
  local L="R6 ($M)" v
  printf 'a\001b\177c\302\205d\302\233e\342\200\216f\342\200\256g\342\201\246h\ni\tj\n' > "$WORK/c1-$M.txt"
  accept "$L: control, C1 and direction characters" alpha note CLEAN --text-file "$WORK/c1-$M.txt"
  v=$(nval alpha CLEAN)
  eq "$L: each becomes a space, newlines too, trimmed" "$v" 'a b c d e f g h i j'
  printf '\001  p\330\234q\342\200\217r\342\200\252s\342\201\251t\302\200u\302\237v \n\n' > "$WORK/c2-$M.txt"
  accept "$L: U+061C, U+200F, U+202A, U+2069, U+0080, U+009F" alpha note CLEAN2 --text-file "$WORK/c2-$M.txt"
  eq "$L: ... each a space, the ends trimmed" "$(nval alpha CLEAN2)" 'p q r s t u v'
  printf 'u\302\240v\342\200\215w\n' > "$WORK/keep-$M.txt"
  accept "$L: U+00A0 and U+200D (neither C1 nor a direction mark)" alpha note KEEP --text-file "$WORK/keep-$M.txt"
  eq "$L: ... stay" "$(nval alpha KEEP)" "$(printf 'u\302\240v\342\200\215w')"
  printf 'x\033[31my\nz\n' > "$WORK/esc-$M.txt"
  accept "$L: an escape sequence over two lines" alpha note ESC --text-file "$WORK/esc-$M.txt"
  v=$(nval alpha ESC)
  no_bytes "$L: escape" "$v" $'\e' $'\n'
  if [[ "$v" == x*y*z ]]; then ok; else out=$v; bad "$L: the text around the escape stays"; fi
}

r7_r10() {
  local L="R7 ($M)" alpha beta n_ev n_note n_step st v canary
  edit_run '.specs |= map(del(.notes))'
  accept "$L: note STACK feat-x" alpha note STACK --text feat-x
  report "$L: feat-x"
  alpha=$(spec_sec alpha); beta=$(spec_sec beta); K=$(nsteps "$SEC")
  # R10
  eq "R10 ($M): '- STACK: feat-x' once in Morning actions" "$(count_x "$SEC" '- STACK: feat-x')" 1
  n_ev=$(lno "$alpha" 'Evidence: '); n_note=$(lno_x "$alpha" '- STACK: feat-x'); n_step=$(first_step "$alpha")
  if (( n_ev > 0 && n_note > n_ev && n_step > n_note )); then ok
  else out="Evidence: line $n_ev, note line $n_note, first step line $n_step"$'\n'"$alpha"; bad "R10 ($M): the note is after Evidence: and before the spec's first step"; fi
  if [[ "$beta" != *"STACK"* ]]; then ok; else out=$beta; bad "R10 ($M): alpha's note isn't in beta's section"; fi
  out=$(md_top); has "R10 ($M): the run file's .md shows it, above its log" 'STACK.*feat-x'
  # R7, R8
  eq "$L: the Open step, once per repo" "$(grep -cE "^\*\*Step [0-9]+ $D Open feat-x\*\*\$" <<<"$SEC")" "${#REPOS[@]}"
  st=$(step_of "$SEC" "$D Open ")
  eq "$L: the note line" "$(sed -n 2p <<<"$st")" feat-x
  gh_lines "$L: feat-x" feat-x
  eq "R8 ($M): {{?NOTE_STACK}} stays when set" "$(count_x "$alpha" 'echo stack-is-set')" "${#REPOS[@]}"
  eq "R8 ($M): {{!NOTE_STACK}} drops when set" "$(count_x "$alpha" 'echo stack-is-unset')" 0
  eq "R8 ($M): beta has no STACK, so its {{!NOTE_STACK}} line stays" "$(count_x "$beta" 'echo stack-is-unset')" 1
  eq "R8 ($M): a line naming an unset note is left out" "$(lno "$SEC" 'echo missing')" 0
  eq "R8 ($M): no template name left" "$(lno "$SEC" '{{')" 0

  v='x"y$z`w\v*u;t'
  accept "$L: a value with quotes, \$, backticks, a backslash, * and ;" alpha note STACK --text "$v"
  eq "$L: ... stored as given" "$(nval alpha STACK)" "$v"
  report "$L: mixed"
  eq "$L: the step line loses them" "$(grep -cE "^\*\*Step [0-9]+ $D Open xyzwvu;t\*\*\$" <<<"$SEC")" "${#REPOS[@]}"
  st=$(step_of "$SEC" "$D Open ")
  eq "$L: the note line loses them" "$(sed -n 2p <<<"$st")" 'xyzwvu;t'
  gh_lines "$L: mixed" "$v"
  eq "$L: mixed: no step added" "$(nsteps "$SEC")" "$K"
  eq "R10 ($M): mixed: one note line" "$(grep -c '^- STACK: ' <<<"$SEC")" 1

  canary="$WORK/canary-$M"
  for v in "\$(touch $canary)" 'a;b' '`x`' '---' '**Step 9 — x**' '```' 'step: Forged'; do
    accept "$L: '$v'" alpha note STACK --text "$v"
    report "$L: '$v'"
    eq "$L: '$v': no step added" "$(nsteps "$SEC")" "$K"
    # The section has a real ninth step; only the forged one is refused (steps_lint checks the numbering).
    out=$SEC; hasnt "$L: '$v': no forged step header" '^\*\*Step 9 — x\*\*'
    hasnt "$L: '$v': no forged step title" "^\*\*Step [0-9]+ — Forged"
    gh_lines "$L: '$v'" "$v"
    eq "R10 ($M): '$v': one note line" "$(grep -c '^- STACK: ' <<<"$SEC")" 1
    if [[ -e "$canary" ]]; then out=$(ls -l "$canary"); bad "$L: '$v': the canary never appears"; else ok; fi
  done

  # R8 with the note unset
  edit_run '.specs |= map(del(.notes))'
  report "R8 ($M): unset"
  eq "R8 ($M): unset: no Open step" "$(lno "$SEC" "$D Open")" 0
  eq "R8 ($M): unset: {{?NOTE_STACK}} drops" "$(count_x "$SEC" 'echo stack-is-set')" 0
  eq "R8 ($M): unset: no gh line" "$(lno "$SEC" 'gh pr view')" 0
  eq "R8 ($M): unset: no template name left" "$(lno "$SEC" '{{')" 0
  alpha=$(spec_sec alpha)
  eq "R8 ($M): unset: alpha's {{!NOTE_STACK}} stays" "$(count_x "$alpha" 'echo stack-is-unset')" "${#REPOS[@]}"
  eq "R10 ($M): unset: no note line" "$(grep -cE '^- [A-Z][A-Z0-9_]*: ' <<<"$alpha")" 0

  # R10: a note edited into the run file with control bytes prints cleaned
  edit_run '.specs |= map(if .slug == "alpha" then .notes = {STACK: "feat-x", EVIL: "p\u001b[31mq\u0001r\u0085s\u202et"} else . end)'
  report "R10 ($M): edited in"
  alpha=$(spec_sec alpha)
  eq "R10 ($M): edited in: STACK still once" "$(count_x "$SEC" '- STACK: feat-x')" 1
  if grep -qE '^- EVIL: p.*q.*r.*s.*t$' <<<"$alpha"; then ok; else out=$alpha; bad "R10 ($M): edited in: the EVIL line, one line"; fi
  no_bytes "R10 ($M): edited in" "$SEC" $'\e' $'\x01' "$(printf '\302\205')" "$(printf '\342\200\256')"

  # hw_render reads .notes defensively: another spec's notes that aren't an object don't stop the .md
  local junk
  for junk in '"junk"' '["a", 1]' '7'; do
    edit_run --argjson j "$junk" '.specs |= map(if .slug == "gamma" then .notes = $j else . end)'
    accept "R10 ($M): gamma's notes are $junk" alpha note STACK --text "feat-${#junk}"
    out=$(md_top); has "R10 ($M): gamma's notes are $junk: the .md is rendered with alpha's new note" "STACK.*feat-${#junk}"
    report "R10 ($M): gamma's notes are $junk"
  done
  edit_run '.specs |= map(del(.notes))'
}

handoff() {
  local L="R8 handoff ($M)"
  run env KIT_ADAPTER="$KA" bash -c 'cd "$1" && "$2" init alpha --title "Alpha change"' _ "$MAIN" "$KS"
  code "fixture ($M): kit-status init alpha" 0
  edit_run '.specs |= map(if .slug == "alpha" then .notes = {STACK: "feat-x"} else . end)'
  run env KIT_ADAPTER="$KA" bash -c 'cd "$1" && "$2" handoff alpha' _ "$MAIN" "$KS"
  code "$L: exits 0" 0
  lint_ok "$L" "$out"
  eq "$L: {{!NOTE_STACK}} lines stay (no notes passed)" "$(count_x "$out" 'echo stack-unset-line')" "${#REPOS[@]}"
  eq "$L: {{?NOTE_STACK}} lines drop" "$(lno "$out" 'stack-set-line')" 0
  eq "$L: a line naming a note drops" "$(lno "$out" 'echo inline')" 0
  eq "$L: no template name left" "$(lno "$out" '{{')" 0
  edit_run '.specs |= map(del(.notes))'
}

suite() {  # suite <mock> <make function>
  M=$1
  "$2"
  HWD="$MAIN/.agent/hawthorne"; RJ="$HWD/run-$ID.json"; MD="$HWD/run-$ID.md"
  run_file "$PFX"
  pinned_report
  r4
  r5
  r6
  r7_r10
  handoff
}
suite web make_web
suite workspace make_workspace

cd "$CORE" || exit 2
finish
