#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s, regexes and adapter.sh bodies
# core-pipeline-places T5 (R1-R6, R8, R23, R25, R26; D-2 A, D-3 A): in-place agents.
# - R2: at the defaults every agents/*.md and skills/*/SKILL.md render, on scratch copies of both mocks, matches
#   tests/fixtures/render-0.4.0.sha256 (0.4.0's text), and the test-writer and implementer keep isolation: worktree.
#   How a sum is taken, so it can be reproduced: copy tests/mocks/<m>/kit to $WORK/copy-<m>/kit (m is web or
#   workspace; nothing appended), run `$CORE/bin/kit-info render <source>` with KIT_ADAPTER=$WORK/copy-<m>/kit/
#   adapter.conf from a scratch directory outside any repo, replace every $WORK by @WORK@ and every $CORE by @CORE@
#   (each also in its `pwd -P` spelling, the longer first), and sha256sum the result. A fixture line is
#   "<sum>  <m>/<source>". SHOW_SUMS=1 prints the lines this run computes. A later spec that changes a source updates
#   the fixture in the same commit (plan.md, Needs attention 5).
# - R3: with AGENT_ISOLATION=none and =caller every source renders (exit 0, no {{ left), the test-writer and
#   implementer have no isolation: line, and the planner, reviewer and verifier render as at the default.
# - R4 (none): the ship and hawthorne renders run each task in place, one at a time, in the main checkout, on the
#   ship branch; the test-writer's test(<id>) commit comes before the implementer; no fan-out, no scratch worktree,
#   no task-branch merges and no worktree cleanup; the step lists still pass steps_lint.
# - R5 (caller): both renders run kit-info isolation before each spawn, pass isolation: worktree on a worktree answer
#   and give the in-place form on none, and keep the worktree fan-out and the cleanup step.
# - R6: kit-info isolation [<dir>]: worktree and none print themselves without calling kit_isolation; caller asks
#   kit_isolation <root> (the git toplevel of <dir>, or <dir> outside a repo; <dir> defaults to the current
#   directory): exit 0 with worktree or none is the answer, exit 3 is worktree, anything else is none with a stderr
#   warning naming the exit. With no function, caller prints worktree.
# - R8: kit-info health FAILs a bad AGENT_ISOLATION, caller with no kit_isolation, and caller with a function that
#   crashes or answers something else; never for a good answer or the committed mocks, and it calls kit_isolation
#   only under caller.
# - Brief 1's reverse half: each of AGENT_IN_WORKTREE, AGENT_IN_PLACE and AGENT_BY_PLACE is named by a source.
# - kit-info --help lists isolation (R23; no range pinned here: tests/test-release-files.sh checks the ranges).
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or steer a scratch function.
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG ISO_RC ISO_OUT ISO_KILL ISO_LOG

LIB="$CORE/lib/steps.sh"
if [[ ! -f "$LIB" ]]; then out="no such file: $LIB"; bad "lib/steps.sh exists"; finish; exit 1; fi
# shellcheck source=../lib/steps.sh
. "$LIB"

KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
WP=$(cd "$WORK" && pwd -P) || exit 2
CP=$(cd "$CORE" && pwd -P) || exit 2
mkdir -p "$WORK/scratch" "$WORK/out"
cd "$WORK/scratch" || exit 2

# The sources: every agent and skill template, relative to $CORE, in a fixed order.
SOURCES=()
for f in "$CORE"/agents/*.md "$CORE"/skills/*/SKILL.md; do [[ -f "$f" ]] && SOURCES+=("${f#"$CORE/"}"); done
if (( ${#SOURCES[@]} == 0 )); then out=""; bad "the core has agents/*.md and skills/*/SKILL.md"; finish; exit 1; fi

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:400}..."; bad "$1"; out=$o; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
hasE() { if grep -qiE -- "$2" <<<"$out"; then ok; else short "$1 (wanted /$2/, any case)"; fi; }
hasntE() { if grep -qiE -- "$2" <<<"$out"; then short "$1 (must not match /$2/, any case)"; else ok; fi; }

# norm <file> [<dir>]: the file with <dir> (a scratch kit root, when given), $WORK and $CORE replaced by fixed words,
# each in both spellings, the longer first. Literal replacement (awk index), so no path character is a pattern.
norm() {
  local f=$1 kd=${2:-} kp=""
  [[ -z "$kd" ]] || kp=$(cd "$kd" && pwd -P)
  N_KD=$kd N_KP=$kp N_W=$WORK N_WP=$WP N_C=$CORE N_CP=$CP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    function both(s, a, b, t) { if (length(a) >= length(b)) return rep(rep(s, a, t), b, t); return rep(rep(s, b, t), a, t) }
    { s = $0
      s = both(s, ENVIRON["N_KP"], ENVIRON["N_KD"], "@KITROOT@")
      if (length(ENVIRON["N_W"]) >= length(ENVIRON["N_C"])) { s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@"); s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@") }
      else { s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@"); s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@") }
      print s }' "$f"
}
# step_lists <file> <prefix>: each step list in <file> to <prefix>.<n>.md; prints how many (as test-steps-docs.sh)
step_lists() {
  LC_ALL=C S1="**Step 1 $D " awk -v pre="$2" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
    function ticks(s,   n) { s = trim(s); n = 0; while (substr(s, n + 1, 1) == "`") n++; return n }
    { L[NR] = $0 }
    END {
      s1 = ENVIRON["S1"]; n = 0
      for (i = 1; i <= NR; i++) {
        if (index(trim(L[i]), s1) != 1) continue
        ind = substr(L[i], 1, index(L[i], "*") - 1)
        start = i
        for (j = i - 1; j >= 1; j--) { if (trim(L[j]) == "") continue; if (trim(L[j]) == "---") start = j; break }
        last = NR; m = 0
        for (j = i + 1; j <= NR; j++) {
          t = trim(L[j]); f = ticks(L[j])
          if (m) { if (f >= m && f == length(t)) m = 0; continue }
          if (f >= 3) { m = f; continue }
          if (L[j] ~ /^#+ /) { last = j - 1; break }
          if (t == "---") {
            for (k = j + 1; k <= NR && trim(L[k]) == ""; k++) ;
            if (k > NR || index(trim(L[k]), "**Step ") != 1) { last = j; break }
          }
        }
        n++; f = pre "." n ".md"
        for (j = start; j <= last; j++) {
          l = L[j]; if (ind != "" && index(l, ind) == 1) l = substr(l, length(ind) + 1)
          print l > f
        }
        close(f); i = last
      }
      print n
    }' "$1"
}
header_lines() { LC_ALL=C grep -cE '^[[:space:]]*\*\*Step ' "$1"; }
# lists_ok <label> <render>: every step list in the render passes steps_lint, and every step header is in one
lists_ok() {
  local label=$1 r=$2 k i in_lists=0 pre
  pre="$WORK/steps-${label//[^A-Za-z0-9]/_}"
  k=$(step_lists "$r" "$pre")
  for ((i = 1; i <= k; i++)); do
    run steps_lint "$pre.$i.md"
    code "$label: step list $i passes steps_lint" 0
    eq "$label: steps_lint prints nothing for step list $i" "$out" ""
    in_lists=$((in_lists + $(steps_count "$pre.$i.md")))
  done
  eq "$label: every step header is in a list that passes steps_lint" "$(header_lines "$r")" "$in_lists"
}
# fm <file>: the frontmatter, between the first line's --- and the next ---
fm() { awk 'NR == 1 { if ($0 != "---") exit; next } $0 == "---" { exit } { print }' "$1"; }

# A scratch kit: a copy of a mock's kit directory with lines appended to adapter.conf (the last line of a key wins).
scratch_kit() {  # scratch_kit <name> <mock: web|workspace> [lines...]; prints the adapter.conf path
  local d="$WORK/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# A scratch kit_isolation, steered by the environment: ISO_LOG gets the root it was asked about, ISO_KILL makes it
# SIGKILL its own bash, ISO_OUT is printed with printf %b, and ISO_RC is its exit.
ISO_FN='
# A scratch kit_isolation for tests/test-pipeline-isolation.sh. Synthetic.
kit_isolation() {
  [[ -z "${ISO_LOG:-}" ]] || printf "%s\n" "${1:-}" >> "$ISO_LOG"
  [[ -z "${ISO_KILL:-}" ]] || kill -KILL "$BASHPID"
  printf "%b" "${ISO_OUT:-}"
  return "${ISO_RC:-0}"
}'
with_fn() {  # with_fn <adapter.conf>: appends the scratch kit_isolation to that kit's adapter.sh
  local sh="${1%/*}/adapter.sh"
  printf '%s\n' "$ISO_FN" >> "$sh" || exit 2
}

# render_set <label> <adapter> <outdir>: renders every source into <outdir>/<source>; R3's exit and {{ checks
render_set() {
  local label=$1 a=$2 o=$3 s rc
  for s in "${SOURCES[@]}"; do
    mkdir -p "$o/${s%/*}"
    out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$CORE/$s" "$o/$s" 2>&1); rc=$?
    code "$label: kit-info render $s exits 0" 0
    [[ -f "$o/$s" ]] || : > "$o/$s"
    if grep -q '{{' "$o/$s"; then out=$(grep -n '{{' "$o/$s" | head -n 5); bad "$label: no {{ is left in the $s render"; else ok; fi
  done
}

# ---- R2: the defaults render as 0.4.0 did (the fixture) ---------------------------------------------------------------
declare -A KITROOT=()
for m in web workspace; do
  a=$(scratch_kit "copy-$m" "$m")
  KITROOT[$m]="$WORK/copy-$m"
  render_set "$m (defaults)" "$a" "$WORK/out/$m-default"
done
run env KIT_ADAPTER="$WORK/copy-web/kit/adapter.conf" "$KI" get HANDOFF_TEMPLATE
eq "the web copy has HANDOFF_TEMPLATE unset (what the fixture was taken with)" "$out" ""
for m in web workspace; do
  run env KIT_ADAPTER="$WORK/copy-$m/kit/adapter.conf" "$KI" get AGENT_ISOLATION
  eq "the $m copy's AGENT_ISOLATION is worktree (what the fixture was taken with)" "$out" worktree
done
SUMS="$WORK/sums"; : > "$SUMS"
for m in web workspace; do
  for s in "${SOURCES[@]}"; do
    sum=$(norm "$WORK/out/$m-default/$s" | sha256sum) || exit 2
    printf '%s  %s/%s\n' "${sum%% *}" "$m" "$s" >> "$SUMS"
  done
done
if [[ "${SHOW_SUMS:-0}" == 1 ]]; then LC_ALL=C sort -k2 "$SUMS"; fi
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/render-0.4.0.sha256 exists (R2, D-3 A)"
else
  want=$(grep -vE '^[[:space:]]*(#|$)' "$FIX" | LC_ALL=C sort -k2)
  got=$(LC_ALL=C sort -k2 "$SUMS")
  n=0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    n=$((n + 1)); name=${line#*  }
    w=$(awk -v n="$name" 'substr($0, index($0, "  ") + 2) == n { print $1 }' <<<"$want")
    out="computed: $line"$'\n'"fixture:  ${w:-(none)}"
    if [[ -n "$w" && "$w" == "${line%%  *}" ]]; then ok; else bad "R2: $name renders byte for byte as 0.4.0 did (the fixture)"; fi
  done <<<"$got"
  if (( n > 0 )); then ok; else out=$got; bad "R2: sums were computed"; fi
  # Every fixture line names a source this core still has (a removed template is a change to the fixture too).
  names=$(awk '{ print substr($0, index($0, "  ") + 2) }' <<<"$got")
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    name=${line#*  }
    if grep -qxF -- "$name" <<<"$names"; then ok; else out=$line; bad "R2: the fixture's $name is a source this core renders"; fi
  done <<<"$want"
  if [[ -n "$want" ]]; then ok; else out=""; bad "R2: the fixture holds sums"; fi
fi
for m in web workspace; do
  for t in test-writer implementer; do
    out=$(fm "$WORK/out/$m-default/agents/$t.md")
    eq "R2: $m default $t keeps isolation: worktree" "$(grep -cxF 'isolation: worktree' <<<"$out")" 1
  done
done

# ---- R3: none and caller drop the isolation line, and change nothing else in the agents ---------------------------
declare -A ADP=()
for m in web workspace; do
  for v in none caller; do
    ADP[$m,$v]=$(scratch_kit "iso-$m-$v" "$m" "AGENT_ISOLATION=$v")
    render_set "$m ($v)" "${ADP[$m,$v]}" "$WORK/out/$m-$v"
    for t in test-writer implementer; do
      r="$WORK/out/$m-$v/agents/$t.md"
      front=$(fm "$r")
      out=$front
      eq "R3: $m $v: $t's frontmatter has no isolation: line" "$(grep -cE '^isolation:' <<<"$front")" 0
      eq "R3: $m $v: $t's frontmatter still opens with its name" "$(grep -cE '^name: .+' <<<"$front")" 1
      eq "R3: $m $v: $t's frontmatter keeps one description: line" "$(grep -cE '^description: .+' <<<"$front")" 1
      eq "R3: $m $v: $t's frontmatter keeps its skills: line" "$(grep -cE '^skills: \[.+\]$' <<<"$front")" 1
      c=$(grep -cxF -- "---" "$r")
      if (( c >= 2 )); then ok; else bad "R3: $m $v: $t's frontmatter is closed by a second ---"; fi
    done
    for t in planner reviewer verifier; do
      out=$(diff <(norm "$WORK/out/$m-default/agents/$t.md" "${KITROOT[$m]}") \
        <(norm "$WORK/out/$m-$v/agents/$t.md" "$WORK/iso-$m-$v") 2>&1)
      eq "R3: $m $v: the $t renders as at the default" "$out" ""
    done
  done
done

# added <mock> <value> <source>: the lines of the <value> render that the default render of the same mock lacks
added() {
  diff <(norm "$WORK/out/$1-default/$3" "${KITROOT[$1]}") <(norm "$WORK/out/$1-$2/$3" "$WORK/iso-$1-$2") \
    | sed -n 's/^> //p' | flat
}
declare -A BP=([web]='ship/<slug>' [workspace]='feature/<slug>')
declare -A TW=([web]=mw-test-writer [workspace]=test-writer) IM=([web]=mw-implementer [workspace]=ws-implementer)

# ---- R4: none, the in-place flow -------------------------------------------------------------------------------------
for m in web workspace; do
  tw=${TW[$m]} im=${IM[$m]} bp=${BP[$m]}
  # The agents' own words: no worktree of their own, and the commit subjects kit-status --check reads stay exact.
  out=$(flat < "$WORK/out/$m-none/agents/implementer.md")
  hasntF "R4: $m none: the implementer isn't described as in an isolated worktree" 'isolated worktree'
  hasF "R4: $m none: the implementer keeps its commit subject" 'feat(<task-id>): <summary>'
  out=$(flat < "$WORK/out/$m-none/agents/test-writer.md")
  hasntF "R4: $m none: the test-writer isn't told to commit on its worktree branch" 'your worktree branch'
  hasF "R4: $m none: the test-writer keeps its commit subject" 'test(<task-id>): <summary>'
  for s in ship hawthorne; do
    r="$WORK/out/$m-none/skills/$s/SKILL.md"
    case $s in ship) br=$bp ;; *) br='<ship>' ;; esac
    out=$(added "$m" none "skills/$s/SKILL.md")
    if [[ -n "$out" ]]; then ok; else bad "R4: $m none: the $s render has in-place text the default lacks"; fi
    hasE "R4: $m none: $s runs tasks one at a time, in place" 'one (task )?at a time'
    hasF "R4: $m none: $s runs them in the main checkout" 'main checkout'
    hasF "R4: $m none: $s runs them on the ship branch ($br)" "$br"
    hasE "R4: $m none: $s has the test-writer commit test(<id>) before the implementer runs" \
      "$tw.{0,240}test\\(<[a-z-]+>\\).{0,240}$im"
    hasF "R4: $m none: $s records the task done on the ship branch" "done --branch $br"
    out=$(flat < "$r")
    hasntF "R4: $m none: $s has no fan-out" 'at most 5 in flight'
    hasntF "R4: $m none: $s has no scratch worktree" 'scratch worktree'
    hasntF "R4: $m none: $s has no worktree cleanup step" 'Clean up merged worktrees'
    hasntE "R4: $m none: $s merges no task branches" 'merge[a-z]* (finished |the )?task(.s)? branch'
    lists_ok "R4: $m none: $s" "$r"
  done
  out=$(added "$m" none skills/ship/SKILL.md)
  hasF "R4: $m none: ship's mutation check has an in-place form" 'mutation'
  hasE "R4: $m none: ship's mutation check runs on a copy of the files (cp)" '(^|[^a-z])cp([^a-z]|$)'
  out=$(flat < "$WORK/out/$m-none/skills/ship/SKILL.md")
  hasntF "R4: $m none: ship hands over no worktree cleanup script" 'git worktree remove'
  hasF "R4: $m none: ship keeps the push step" 'git push -u origin'
  hasF "R4: $m none: ship keeps the deploy report step" 'kit-status mark <slug> deployed'
  out=$(flat < "$WORK/out/$m-none/skills/hawthorne/SKILL.md")
  hasntF "R4: $m none: hawthorne starts no retry from a new worktree" 'new worktree'
  hasntF "R4: $m none: hawthorne merges no task branch with --no-ff" 'git merge --no-ff'
done

# ---- R5: caller, the per-place flow ----------------------------------------------------------------------------------
for m in web workspace; do
  tw=${TW[$m]} im=${IM[$m]} bp=${BP[$m]}
  for s in ship hawthorne; do
    r="$WORK/out/$m-caller/skills/$s/SKILL.md"
    case $s in ship) br=$bp ;; *) br='<ship>' ;; esac
    out=$(added "$m" caller "skills/$s/SKILL.md")
    hasF "R5: $m caller: $s runs kit-info isolation" 'kit-info isolation'
    hasE "R5: $m caller: $s runs it before each spawn" 'before (each|every)'
    hasF "R5: $m caller: $s passes isolation: worktree on a worktree answer" 'isolation: worktree'
    hasF "R5: $m caller: $s gives the in-place form, in the main checkout" 'main checkout'
    hasE "R5: $m caller: $s's in-place form has the test-writer commit test(<id>) before the implementer" \
      "$tw.{0,240}test\\(<[a-z-]+>\\).{0,240}$im"
    hasF "R5: $m caller: $s's in-place form records the task done on the ship branch" "done --branch $br"
    lists_ok "R5: $m caller: $s" "$r"
  done
  out=$(added "$m" caller skills/ship/SKILL.md)
  hasE "R5: $m caller: ship's in-place task waits for the worktree tasks on its repo" 'wait'
  out=$(flat < "$WORK/out/$m-caller/skills/ship/SKILL.md")
  hasF "R5: $m caller: ship keeps the worktree fan-out" 'at most 5 in flight'
  hasF "R5: $m caller: ship keeps the cleanup step" 'Clean up merged worktrees'
  hasF "R5: $m caller: ship keeps the cleanup script's reason" 'git worktree remove/prune'
  out=$(flat < "$WORK/out/$m-caller/skills/hawthorne/SKILL.md")
  hasF "R5: $m caller: hawthorne keeps the worktree merge" 'git merge --no-ff'
done

# ---- R6: kit-info isolation ------------------------------------------------------------------------------------------
# iso <adapter> <cwd> [args...]: kit-info isolation, with stdout in $out, stderr in $err and the exit in $rc
err=""
iso() {
  local a=$1 d=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" isolation "$@" 2>"$WORK/iso.err"); rc=$?
  err=$(cat "$WORK/iso.err")
  if (( SHOW )); then printf '\n$ kit-info isolation %s (in %s)\nstdout: %s\nstderr: %s\nexit %s\n' "$*" "$d" "$out" "$err" "$rc"; fi
}
# A repo whose root holds the workspace mock's marker for none, and a plain directory outside any repo.
REPO="$WP/places/repo"
new_git "$REPO" dev
mkdir -p "$REPO/.demo" "$REPO/sub/deep"; : > "$REPO/.demo/in-place"
TOP=$(git -C "$REPO/sub/deep" rev-parse --show-toplevel) || exit 2
PLAIN="$WP/places/plain/dir"; mkdir -p "$PLAIN"
LOG="$WORK/calls.log"

for v in worktree none; do
  a=$(scratch_kit "r6-ws-$v" workspace "AGENT_ISOLATION=$v")
  : > "$LOG"
  MOCK_CALL_LOG="$LOG" iso "$a" "$REPO/sub" "$REPO"
  code "R6: AGENT_ISOLATION=$v: kit-info isolation exits 0" 0
  eq "R6: AGENT_ISOLATION=$v: kit-info isolation prints $v" "$out" "$v"
  eq "R6: AGENT_ISOLATION=$v: kit_isolation is never called (MOCK_CALL_LOG stays empty)" "$(cat "$LOG")" ""
  MOCK_CALL_LOG="$LOG" iso "$a" "$REPO/sub"
  eq "R6: AGENT_ISOLATION=$v: with no <dir> it prints $v too" "$out" "$v"
  eq "R6: AGENT_ISOLATION=$v: and still never calls kit_isolation" "$(cat "$LOG")" ""
done

NOFN=$(scratch_kit r6-web-caller web AGENT_ISOLATION=caller)
iso "$NOFN" "$REPO/sub" "$REPO"
code "R6: caller with no kit_isolation: exits 0" 0
eq "R6: caller with no kit_isolation: prints worktree" "$out" worktree

FN=$(scratch_kit r6-fn web AGENT_ISOLATION=caller); with_fn "$FN"
# iso_case <label> <wanted> <warning: no, or the ERE the warning's exit must match> <exit> <print, %b> [kill]
iso_case() {
  local label=$1 want=$2 warn=$3 xrc=$4 xout=$5 xkill=${6:-} o
  : > "$LOG"
  ISO_LOG="$LOG" ISO_RC="$xrc" ISO_OUT="$xout" ISO_KILL="$xkill" iso "$FN" "$REPO/sub" "$REPO"
  code "R6: caller, $label: kit-info isolation exits 0" 0
  eq "R6: caller, $label: prints $want" "$out" "$want"
  eq "R6: caller, $label: kit_isolation was asked about the repo root" "$(cat "$LOG")" "$TOP"
  if [[ "$warn" == no ]]; then
    eq "R6: caller, $label: no warning" "$err" ""
  else
    o=$out; out=$err
    has "R6: caller, $label: warns on stderr, naming kit_isolation" 'kit_isolation'
    has "R6: caller, $label: the warning names the exit" "exit $warn([^0-9]|\$)"
    out=$o
  fi
}
iso_case "exit 0 printing none" none no 0 'none\n'
iso_case "exit 0 printing worktree" worktree no 0 'worktree\n'
iso_case "exit 3" worktree no 3 ''
iso_case "exit 3 printing none" worktree no 3 'none\n'
iso_case "exit 1" none 1 1 ''
iso_case "exit 1 printing worktree" none 1 1 'worktree\n'
iso_case "exit 0 printing maybe" none 0 0 'maybe\n'
iso_case "exit 0 printing two lines" none 0 0 'worktree\nworktree\n'
iso_case "exit 0 printing nothing" none 0 0 ''
iso_case "exit 2" none 2 2 ''
iso_case "killed (SIGKILL)" none '[1-9][0-9]*' 0 'worktree\n' kill

# An adapter.sh that doesn't load, though its text defines kit_isolation: none, with a warning.
BROKE=$(scratch_kit r6-broken web AGENT_ISOLATION=caller); with_fn "$BROKE"
printf '%s\n' 'this line is not bash (' >> "${BROKE%/*}/adapter.sh"
iso "$BROKE" "$REPO/sub" "$REPO"
code "R6: caller, adapter.sh doesn't load: exits 0" 0
eq "R6: caller, adapter.sh doesn't load: prints none (in place is the safe answer)" "$out" none
out=$err; has "R6: caller, adapter.sh doesn't load: warns on stderr" 'kit_isolation'

# <root>: the git toplevel of <dir>, <dir> itself outside a repo, and <dir> defaults to the current directory.
: > "$LOG"; ISO_LOG="$LOG" ISO_OUT='worktree\n' iso "$FN" "$WORK/scratch" "$REPO/sub/deep"
eq "R6: <root> is the git toplevel of a <dir> deep in the repo" "$(cat "$LOG")" "$TOP"
: > "$LOG"; ISO_LOG="$LOG" ISO_OUT='worktree\n' iso "$FN" "$REPO/sub/deep"
eq "R6: with no <dir>, <root> is the toplevel of the current directory" "$(cat "$LOG")" "$TOP"
if git -C "$PLAIN" rev-parse --show-toplevel >/dev/null 2>&1; then
  echo "# SKIP <dir> outside a repo: $PLAIN is inside a git repo on this machine"
else
  : > "$LOG"; ISO_LOG="$LOG" ISO_OUT='none\n' iso "$FN" "$WORK/scratch" "$PLAIN"
  eq "R6: outside a repo, <root> is <dir> itself" "$(cat "$LOG")" "$PLAIN"
  eq "R6: outside a repo, the answer is kit_isolation's" "$out" none
  : > "$LOG"; ISO_LOG="$LOG" ISO_OUT='none\n' iso "$FN" "$PLAIN"
  eq "R6: outside a repo with no <dir>, <root> is the current directory" "$(cat "$LOG")" "$PLAIN"
fi

# The workspace mock with caller: a repo with .demo/in-place runs in place, another in a worktree.
WSK=$(scratch_kit r6-ws-caller workspace AGENT_ISOLATION=caller)
WSR="$WP/ws"
mkdir -p "$WSR/.wskit"; : > "$WSR/.wskit/kit.conf"
new_git "$WSR/src/inplace" dev; new_git "$WSR/src/fanout" dev
mkdir -p "$WSR/src/inplace/.demo" "$WSR/src/inplace/lib"; : > "$WSR/src/inplace/.demo/in-place"
: > "$LOG"
MOCK_CALL_LOG="$LOG" iso "$WSK" "$WSR" "$WSR/src/inplace"
code "R6: workspace mock, caller: kit-info isolation exits 0 for the marked repo" 0
eq "R6: workspace mock, caller: the repo with .demo/in-place gives none" "$out" none
MOCK_CALL_LOG="$LOG" iso "$WSK" "$WSR" "$WSR/src/fanout"
eq "R6: workspace mock, caller: the other repo gives worktree" "$out" worktree
MOCK_CALL_LOG="$LOG" iso "$WSK" "$WSR/src/inplace/lib"
eq "R6: workspace mock, caller: from inside the marked repo, with no <dir>, none" "$out" none
eq "R6: workspace mock, caller: kit_isolation was called once per answer" "$(grep -c '^kit_isolation ' "$LOG")" 3

# ---- R8: health -------------------------------------------------------------------------------------------------------
# health <adapter> [env...]: kit-info health --no-verify from a scratch directory; the output in $out
health() {
  local a=$1; shift
  out=$(cd "$WORK/scratch" && env "$@" KIT_ADAPTER="$a" "$KI" health --no-verify 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health (%s)\n%s\n' "$a" "$out"; fi
}
ISOFAIL='^FAIL [^ ]+ .*(AGENT_ISOLATION|kit_isolation)'
BOGUS=$(scratch_kit r8-bogus web AGENT_ISOLATION=bogus)
health "$BOGUS"
has "R8: health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
has "R8: health FAILs AGENT_ISOLATION=bogus" '^FAIL [^ ]+ .*AGENT_ISOLATION'
code "R8: health exits 1 for AGENT_ISOLATION=bogus" 1
health "$NOFN"
has "R8: health FAILs caller with no kit_isolation" "$ISOFAIL"
code "R8: health exits 1 for caller with no kit_isolation" 1
for c in 'ISO_RC=1' 'ISO_KILL=1' 'ISO_OUT=maybe\n' 'ISO_OUT=none\nnone\n'; do
  health "$FN" "$c"
  has "R8: health FAILs caller with a kit_isolation that answers wrongly ($c)" "$ISOFAIL"
  code "R8: health exits 1 for that kit_isolation ($c)" 1
done
health "$BROKE"
has "R8: health FAILs caller with an adapter.sh that doesn't load" "$ISOFAIL"
for c in 'ISO_OUT=none\n' 'ISO_OUT=worktree\n' 'ISO_RC=3'; do
  health "$FN" "$c"
  has "R8: health ran its adapter checks ($c)" '^(PASS|WARN|FAIL) adapter '
  hasnt "R8: no isolation FAIL for caller with a kit_isolation that answers well ($c)" "$ISOFAIL"
done
health "$WSK"
has "R8: health ran its adapter checks (workspace mock with caller)" '^(PASS|WARN|FAIL) adapter '
hasnt "R8: no isolation FAIL for caller with the workspace mock's kit_isolation" "$ISOFAIL"
for v in worktree none; do
  a=$(scratch_kit "r8-ws-$v" workspace "AGENT_ISOLATION=$v")
  : > "$LOG"
  health "$a" MOCK_CALL_LOG="$LOG"
  hasnt "R8: no isolation FAIL for AGENT_ISOLATION=$v" "$ISOFAIL"
  eq "R8: health never calls kit_isolation under AGENT_ISOLATION=$v" "$(grep -c '^kit_isolation ' "$LOG")" 0
done
for m in web workspace; do
  health "$CORE/tests/mocks/$m/kit/adapter.conf"
  has "R8: health ran its adapter checks (the $m mock as committed)" '^(PASS|WARN|FAIL) adapter '
  hasnt "R8: no isolation FAIL for the $m mock as committed" "$ISOFAIL"
done

# ---- Brief 1's reverse half: the derived names are used --------------------------------------------------------------
srcs=()
for s in "${SOURCES[@]}"; do srcs+=("$CORE/$s"); done
for k in AGENT_IN_WORKTREE AGENT_IN_PLACE AGENT_BY_PLACE; do
  out=$(grep -lE "\\{\\{[?!]?$k\\}\\}" "${srcs[@]}")
  if [[ -n "$out" ]]; then ok; else bad "brief 1: at least one agent or skill source names {{$k}}"; fi
done

# ---- kit-info --help lists isolation ---------------------------------------------------------------------------------
run "$KI" --help
code "kit-info --help exits 0" 0
has "kit-info --help lists the isolation verb" 'kit-info isolation'

finish
