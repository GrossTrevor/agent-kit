#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal backticks, {{KEY}}s and regexes
# core-pipeline-places T7 (R9-R12, R14, R23, R25, R26; D-1 A, D-2 A, D-3 A): personal specs in the renders,
# kit-info specs-ignored, and health's SPECS_TRACKED check.
# - R10: with SPECS_TRACKED=yes (appended to a scratch copy of each mock's kit, at $WORK/copy-<m>/kit as
#   tests/test-pipeline-isolation.sh copies it) every agents/*.md and skills/*/SKILL.md render matches
#   tests/fixtures/render-0.4.0.sha256, the sums taken as that file's header says.
# - R11: with SPECS_TRACKED=no, on scratch copies of both mocks, every source renders (exit 0, no {{ left), and:
#     - ship's step 1 asks that <SPECS_DIR>/<slug>/ exists in the main checkout and is approved; it still asks that the
#       kit config (ENABLE_MARKER) is committed and the tree clean; no sentence puts the spec "committed on the base
#       branch"; it runs kit-info specs-ignored and names .git/info/exclude (R12's step);
#     - the ship render has no docs(<slug>): plan commit, and neither skill tells the lead to commit plan.md or
#       decisions.md ("never commit" / "don't commit" phrases are the opposite and don't count);
#     - every agent render adds text naming the spec by its absolute path in the main checkout's
#       <SPECS_DIR>/<slug>, and saying never to commit under it.
# - Brief 1's reverse half (D-2 A): SPECS_UNTRACKED is named by at least one source.
# - R12: kit-info specs-ignored [<dir>] exits 0 when every repo ignores SPECS_DIR or doesn't hold it, and 1 when one
#   doesn't, printing that repo on stdout (its path or name: the test looks for the name). Cases: excluded in
#   .git/info/exclude (0); not excluded (1, from the repo, a subdirectory, or with <dir> from elsewhere; also under
#   SPECS_TRACKED=yes, which the verb doesn't read); SPECS_DIR outside the repo (0); a workspace whose root isn't a git
#   repo, with the specs at its root (0); a workspace whose SPECS_DIR is inside one of its two repos (1, naming only it,
#   then 0 once that repo excludes it).
# - R14: kit-info health FAILs SPECS_TRACKED=maybe, and has no FAIL naming SPECS_TRACKED for yes, no, or either mock.
# - kit-info --help lists specs-ignored (R23; no range pinned: tests/test-release-files.sh checks the ranges).
# Synthetic data only; no git history needed. Scratch branches: trunk. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key.
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG

KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
WP=$(cd "$WORK" && pwd -P) || exit 2
CP=$(cd "$CORE" && pwd -P) || exit 2
mkdir -p "$WORK/scratch" "$WORK/out"
cd "$WORK/scratch" || exit 2

SOURCES=() AGENTS=()
for f in "$CORE"/agents/*.md "$CORE"/skills/*/SKILL.md; do [[ -f "$f" ]] && SOURCES+=("${f#"$CORE/"}"); done
for f in "$CORE"/agents/*.md; do [[ -f "$f" ]] && AGENTS+=("${f#"$CORE/"}"); done
if (( ${#SOURCES[@]} == 0 || ${#AGENTS[@]} == 0 )); then out=""; bad "the core has agents/*.md and skills/*/SKILL.md"; finish; exit 1; fi

flat() { tr '\n' ' ' | tr -s ' \t' ' '; }
short() { local o=$out; out="${o:0:600}..."; bad "$1"; out=$o; }
hasF() { if grep -qiF -- "$2" <<<"$out"; then ok; else short "$1 (wanted the text '$2', any case)"; fi; }
hasntF() { if grep -qiF -- "$2" <<<"$out"; then short "$1 (must not hold '$2', any case)"; else ok; fi; }
hasE() { if grep -qiE -- "$2" <<<"$out"; then ok; else short "$1 (wanted /$2/, any case)"; fi; }
hasntE() { if grep -qiE -- "$2" <<<"$out"; then short "$1 (must not match /$2/, any case)"; else ok; fi; }

# norm <file> [<dir>]: as tests/test-pipeline-isolation.sh: <dir>, $WORK and $CORE replaced by fixed words, each in
# both spellings, the longer first, by literal replacement.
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
scratch_kit() {  # scratch_kit <name> <mock: web|workspace> [lines...]; prints the adapter.conf path
  local d="$WORK/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
render_set() {  # render_set <label> <adapter> <outdir>: every source into <outdir>/<source>; exit 0 and no {{ left
  local label=$1 a=$2 o=$3 s
  for s in "${SOURCES[@]}"; do
    mkdir -p "$o/${s%/*}"
    out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$CORE/$s" "$o/$s" 2>&1); rc=$?
    code "$label: kit-info render $s exits 0" 0
    [[ -f "$o/$s" ]] || : > "$o/$s"
    if grep -q '{{' "$o/$s"; then out=$(grep -n '{{' "$o/$s" | head -n 5); bad "$label: no {{ is left in the $s render"; else ok; fi
  done
}

# ---- R10: SPECS_TRACKED=yes renders as 0.4.0 did (T5's fixture) ------------------------------------------------------
declare -A YES=() NO=()
for m in web workspace; do
  YES[$m]=$(scratch_kit "copy-$m" "$m" SPECS_TRACKED=yes)
  run env KIT_ADAPTER="${YES[$m]}" "$KI" get SPECS_TRACKED
  eq "the $m yes copy has SPECS_TRACKED=yes" "$out" yes
  render_set "$m (yes)" "${YES[$m]}" "$WORK/out/$m-yes"
done
SUMS="$WORK/sums"; : > "$SUMS"
for m in web workspace; do
  for s in "${SOURCES[@]}"; do
    sum=$(norm "$WORK/out/$m-yes/$s" | sha256sum) || exit 2
    printf '%s  %s/%s\n' "${sum%% *}" "$m" "$s" >> "$SUMS"
  done
done
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/render-0.4.0.sha256 exists (R10, D-3 A)"
else
  want=$(grep -vE '^[[:space:]]*(#|$)' "$FIX")
  n=0
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    n=$((n + 1)); name=${line#*  }
    w=$(awk -v n="$name" 'substr($0, index($0, "  ") + 2) == n { print $1 }' <<<"$want")
    out="computed: $line"$'\n'"fixture:  ${w:-(none)}"
    if [[ -n "$w" && "$w" == "${line%%  *}" ]]; then ok; else bad "R10: SPECS_TRACKED=yes: $name renders byte for byte as 0.4.0 did (the fixture)"; fi
  done < "$SUMS"
  if (( n > 0 )); then ok; else out=""; bad "R10: sums were computed"; fi
fi

# ---- R11: SPECS_TRACKED=no -------------------------------------------------------------------------------------------
declare -A SD=([web]=docs/specs [workspace]=specs) EM=([web]=.kit/mock.conf [workspace]=.wskit/kit.conf)
for m in web workspace; do
  NO[$m]=$(scratch_kit "no-$m" "$m" SPECS_TRACKED=no)
  run env KIT_ADAPTER="${NO[$m]}" "$KI" get SPECS_DIR
  eq "the $m mock's SPECS_DIR is ${SD[$m]} (what the checks below expect)" "$out" "${SD[$m]}"
  render_set "$m (no)" "${NO[$m]}" "$WORK/out/$m-no"
done

# added <mock> <source>: the lines of the no render that the yes render of the same mock lacks, on one line
added() {
  diff <(norm "$WORK/out/$1-yes/$2" "$WORK/copy-$1") <(norm "$WORK/out/$1-no/$2" "$WORK/no-$1") \
    | sed -n 's/^> //p' | flat
}
# item <file> <n>: numbered item <n> of the file's first list that has one (from "<n>. " to the next "<n+1>. ",
# or to the first blank line), on one line
item() {
  awk -v n="$2" '
    index($0, n ". ") == 1 { f = 1 }
    f && index($0, (n + 1) ". ") == 1 { exit }
    f && /^[[:space:]]*$/ { exit }
    f { print }' "$1" | flat
}
# commits_spec_files: the text tells someone to commit plan.md or decisions.md. "never commit", "don't commit",
# "do not commit" and "not commit" say the opposite, so they are dropped first; "uncommitted" isn't "commit".
commits_spec_files() {
  sed -E 's/(never|not|don.t|do not) commit//Ig' <<<"$out" | grep -qiE '(^|[^a-z])commit[^.]{0,40}(plan|decisions)\.md'
}
no_commit_check() {  # no_commit_check <label> <yes file> <no file>
  out=$(flat < "$2")
  if commits_spec_files; then ok; else short "$1: control: the yes render tells the lead to commit plan.md or decisions.md"; fi
  out=$(flat < "$3")
  if commits_spec_files; then short "$1: the no render never tells the lead to commit plan.md or decisions.md"; else ok; fi
}

for m in web workspace; do
  y="$WORK/out/$m-yes/skills/ship/SKILL.md" r="$WORK/out/$m-no/skills/ship/SKILL.md"
  # Step 1: the precondition. Sentence checks read it with each `code span` as X, since paths hold dots.
  out=$(item "$y" 1 | sed 's/`[^`]*`/X/g')
  hasE "R11: $m: control: the yes render's step 1 has the spec committed on the base branch" 'spec[^.]{0,120}committed on the base branch'
  out=$(item "$r" 1 | sed 's/`[^`]*`/X/g')
  hasE "R11: $m no: step 1 still asks that the kit config is committed" 'kit config[^.]{0,120}commit'
  hasntE "R11: $m no: step 1 doesn't have the spec committed on the base branch" 'spec[^.]{0,120}committed on the base branch'
  out=$(item "$r" 1)
  if [[ -n "$out" ]]; then ok; else bad "R11: $m: the no render has a step 1"; fi
  hasF "R11: $m no: step 1 asks for ${SD[$m]}/<slug>/" "${SD[$m]}/<slug>/"
  hasF "R11: $m no: step 1 looks for it in the main checkout" 'main checkout'
  hasE "R11: $m no: step 1 asks that the user approved it" 'approv'
  hasF "R11: $m no: step 1 still names the kit config (${EM[$m]})" "${EM[$m]}"
  hasE "R11: $m no: step 1 still asks for a clean tree" 'clean'
  hasF "R11/R12: $m no: step 1 runs kit-info specs-ignored" 'kit-info specs-ignored'
  hasF "R12: $m no: step 1's stop names .git/info/exclude" '.git/info/exclude'
  if [[ "$m" == workspace ]]; then hasF "R11: $m no: step 1 still checks each repo" 'each repo'; fi
  # Steps 3 and 10, and the whole render: nothing committed under the specs.
  out=$(flat < "$y")
  hasF "R11: $m: control: the yes ship render has the plan commit" 'docs(<slug>): plan'
  out=$(flat < "$r")
  hasntF "R11: $m no: the ship render has no docs(<slug>): plan commit" 'docs(<slug>): plan'
  out=$(item "$r" 3)
  if [[ -n "$out" ]]; then ok; else bad "R11: $m: the no render has a step 3"; fi
  if commits_spec_files; then short "R11: $m no: ship's step 3 doesn't commit plan.md or decisions.md"; else ok; fi
  out=$(item "$r" 10)
  if [[ -n "$out" ]]; then ok; else bad "R11: $m: the no render has a step 10"; fi
  if commits_spec_files; then short "R11: $m no: ship's step 10 doesn't commit decisions.md"; else ok; fi
  no_commit_check "R11: $m ship" "$y" "$r"
  # The hawthorne skill.
  y="$WORK/out/$m-yes/skills/hawthorne/SKILL.md" r="$WORK/out/$m-no/skills/hawthorne/SKILL.md"
  out=$(flat < "$y")
  hasF "R11: $m: control: the yes hawthorne render commits plan.md" 'commit `plan.md`'
  hasF "R11: $m: control: the yes hawthorne render commits the answered decisions.md" 'Commit the answered `decisions.md`'
  out=$(flat < "$r")
  hasntF "R11: $m no: hawthorne has no \"commit \`plan.md\`\"" 'commit `plan.md`'
  hasntF "R11: $m no: hawthorne has no \"Commit the answered \`decisions.md\`\"" 'Commit the answered `decisions.md`'
  hasntF "R11: $m no: hawthorne's task step 6 doesn't commit decisions.md on <ship>" 'Commit `decisions.md` on `<ship>`'
  no_commit_check "R11: $m hawthorne" "$y" "$r"
  # Every agent brief names the spec by its absolute path in the main checkout, and says never to commit under it.
  for s in "${AGENTS[@]}"; do
    out=$(added "$m" "$s")
    if [[ -n "$out" ]]; then ok; else bad "R11: $m no: $s has text the yes render lacks"; continue; fi
    hasF "R11: $m no: $s names the spec by its absolute path" 'absolute path'
    hasF "R11: $m no: $s names the main checkout" 'main checkout'
    hasF "R11: $m no: $s names ${SD[$m]}/<slug>" "${SD[$m]}/<slug>"
    hasE "R11: $m no: $s says never to commit under it" 'never commit'
  done
done

# ---- Brief 1's reverse half: SPECS_UNTRACKED is used -------------------------------------------------------------------
srcs=()
for s in "${SOURCES[@]}"; do srcs+=("$CORE/$s"); done
out=$(grep -lE '\{\{[?!]?SPECS_UNTRACKED\}\}' "${srcs[@]}")
if [[ -n "$out" ]]; then ok; else bad "brief 1: at least one agent or skill source names {{SPECS_UNTRACKED}}"; fi

# ---- R12: kit-info specs-ignored -------------------------------------------------------------------------------------
# si <adapter> <cwd> [<dir>]: stdout in $out, stderr in $err, the exit in $rc
err=""
si() {
  local a=$1 d=$2; shift 2
  out=$(cd "$d" && KIT_ADAPTER="$a" "$KI" specs-ignored "$@" 2>"$WORK/si.err"); rc=$?
  err=$(cat "$WORK/si.err")
  if (( SHOW )); then printf '\n$ kit-info specs-ignored %s (in %s)\nstdout: %s\nstderr: %s\nexit %s\n' "$*" "$d" "$out" "$err" "$rc"; fi
}
spec_files() {  # spec_files <dir>: a synthetic spec on disk under <dir>
  mkdir -p "$1/sig-demo"
  printf '# sig-demo\n\nSomething small.\n' > "$1/sig-demo/requirements.md"
}

# One repo (the web mock).
RW="$WP/sig/web/webapp-sig"
new_git "$RW" trunk
mkdir -p "$RW/.kit" "$RW/src/deep"
printf 'BASE_BRANCH=trunk\n' > "$RW/.kit/mock.conf"
git -C "$RW" add -A; git -C "$RW" commit -qm kit
EXCL="$RW/.git/info/exclude"
printf '.agent/\n' > "$EXCL"
spec_files "$RW/docs/specs"
K_WNO=${NO[web]}
si "$K_WNO" "$RW"
code "R12: one repo, docs/specs/ not excluded: exit 1" 1
has "R12: one repo, not excluded: stdout names the repo" 'webapp-sig'
si "$K_WNO" "$RW/src/deep"
code "R12: one repo, not excluded, from a subdirectory: exit 1" 1
has "R12: one repo, not excluded, from a subdirectory: names the repo" 'webapp-sig'
si "$K_WNO" "$WORK/scratch" "$RW"
code "R12: one repo, not excluded, <dir> given from elsewhere: exit 1" 1
has "R12: one repo, not excluded, <dir> given: names the repo" 'webapp-sig'
si "${YES[web]}" "$RW"
code "R12: the verb checks whatever SPECS_TRACKED is: yes, not excluded, exit 1 (plan.md, Settled)" 1
printf '.agent/\ndocs/specs/\n' > "$EXCL"
si "$K_WNO" "$RW"
code "R12: one repo, docs/specs/ in .git/info/exclude: exit 0" 0
hasnt "R12: one repo, excluded: stdout doesn't name the repo" 'webapp-sig'
si "$K_WNO" "$WORK/scratch" "$RW"
code "R12: one repo, excluded, <dir> given from elsewhere: exit 0" 0
printf '.agent/\n' > "$EXCL"
K_OUT=$(scratch_kit sig-outside web SPECS_TRACKED=no SPECS_DIR=../shared-specs)
spec_files "$WP/sig/web/shared-specs"
si "$K_OUT" "$RW"
code "R12: SPECS_DIR outside the repo (../shared-specs): exit 0" 0
hasnt "R12: SPECS_DIR outside the repo: stdout doesn't name the repo" 'webapp-sig'

# A workspace (the workspace mock): the root isn't a git repo, the repos are src/pkga and src/pkgb.
W="$WP/sig/ws"
mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$W/.wskit/kit.conf"
for p in pkga pkgb; do new_git "$W/src/$p" trunk; printf '.claude/worktrees/\n' > "$W/src/$p/.git/info/exclude"; done
spec_files "$W/specs"
if git -C "$W" rev-parse --show-toplevel >/dev/null 2>&1; then
  echo "# SKIP the workspace cases: $W is inside a git repo on this machine"
else
  K_SNO=${NO[workspace]}
  si "$K_SNO" "$W"
  code "R12: a workspace root that isn't a git repo, specs at the root: exit 0" 0
  hasnt "R12: that workspace: stdout names no repo" 'pkg[ab]'
  si "$K_SNO" "$W/src/pkga"
  code "R12: that workspace, from inside src/pkga: exit 0" 0
  K_SIN=$(scratch_kit sig-inrepo workspace SPECS_TRACKED=no SPECS_DIR=src/pkga/specs)
  spec_files "$W/src/pkga/specs"
  si "$K_SIN" "$W"
  code "R12: a workspace whose SPECS_DIR is inside src/pkga, not excluded: exit 1" 1
  has "R12: that workspace: stdout names src/pkga" 'pkga'
  hasnt "R12: that workspace: stdout doesn't name src/pkgb" 'pkgb'
  printf '.claude/worktrees/\nspecs/\n' > "$W/src/pkga/.git/info/exclude"
  si "$K_SIN" "$W"
  code "R12: that workspace, once src/pkga excludes specs/: exit 0" 0
  hasnt "R12: that workspace, excluded: stdout names no repo" 'pkg[ab]'
fi

# ---- R14: health checks SPECS_TRACKED --------------------------------------------------------------------------------
health() {  # health <adapter>: kit-info health --no-verify from a scratch directory outside any repo
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health (%s)\n%s\n' "$1" "$out"; fi
}
MAYBE=$(scratch_kit r14-maybe web SPECS_TRACKED=maybe)
health "$MAYBE"
has "R14: health ran its adapter checks" '^(PASS|WARN|FAIL) adapter '
has "R14: health FAILs SPECS_TRACKED=maybe" '^FAIL [^ ]+ .*SPECS_TRACKED'
code "R14: health exits 1 for SPECS_TRACKED=maybe" 1
for k in "${YES[web]}" "${NO[web]}" "${YES[workspace]}" "${NO[workspace]}" \
  "$CORE/tests/mocks/web/kit/adapter.conf" "$CORE/tests/mocks/workspace/kit/adapter.conf"; do
  health "$k"
  has "R14: health ran its adapter checks (${k#"$WORK"/})" '^(PASS|WARN|FAIL) adapter '
  hasnt "R14: no FAIL names SPECS_TRACKED (${k#"$WORK"/})" '^FAIL .*SPECS_TRACKED'
done

# ---- kit-info --help lists specs-ignored -----------------------------------------------------------------------------
run "$KI" --help
code "kit-info --help exits 0" 0
has "kit-info --help lists the specs-ignored verb" 'kit-info specs-ignored'

finish
