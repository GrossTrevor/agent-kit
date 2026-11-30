#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal {{KEY}}s, backticks and ${...[@]} text
# core-enable-personal T8 (R4, R11, D-1 A): the notes file in the onboard, spec and implementer templates.
# - With the default (PROJECT_NOTES_FILE=AGENTS.md), the three renders of both mocks have the sums in
#   tests/fixtures/render-0.4.0.sha256, taken as tests/test-pipeline-isolation.sh takes them (R4: byte-identical).
# - With PROJECT_NOTES_FILE=CLAUDE.local.md, or docs/NOTES.md, in a scratch copy of either mock, each render is the
#   default render with exactly these changes (plan.md, Settled, "The notes file's lines"), found by their text:
#   onboard's description line, its "## 2. Write AGENTS.md" heading, that section's first sentence and the
#   'under "Never" in AGENTS.md' line, spec's "conflicts with AGENTS.md" line and implementer's "plus AGENTS.md and
#   any" line each name the notes file where they named AGENTS.md; onboard's "Make CLAUDE.md contain `@AGENTS.md`"
#   line is gone, and no line takes its place (none names CLAUDE.md as an import target). No {{ is left.
# - The three sources name the two names only in design §5's forms: PROJECT_NOTES_FILE only as {{PROJECT_NOTES_FILE}},
#   in each source; NOTES_IN_AGENTS only once, as the {{?NOTES_IN_AGENTS}} prefix of onboard's @AGENTS.md line.
# - The locked forward-only lists (tests/test-pipeline.sh, test-pipeline-ship.sh, test-pipeline-agents.sh) hold
#   ADDED_060 with both names and use it in their forward check (D-1 A). A file without ADDED_060 prints # SKIP.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# Nothing from the caller's environment may stand in for a key or a derived name.
unset PROJECT_NOTES_FILE NOTES_IN_AGENTS AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE
export GIT_CEILING_DIRECTORIES="$WORK"

KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
SOURCES=(skills/onboard/SKILL.md skills/spec/SKILL.md agents/implementer.md)
MOCKS=(web workspace)
WP=$(cd "$WORK" && pwd -P) || exit 2
CP=$(cd "$CORE" && pwd -P) || exit 2
mkdir -p "$WORK/scratch" "$WORK/out"
cd "$WORK/scratch" || exit 2

# norm <file> [<kit root>]: the file with the kit root (when given), $WORK and $CORE replaced by @KITROOT@, @WORK@ and
# @CORE@, each in both spellings, the longer first (literal replacement, as tests/test-pipeline-isolation.sh takes the
# fixture's sums, which give no kit root). The web mock's onboard render names its kit's own onboard-steps file.
norm() {
  local kd=${2:-} kp=""
  [[ -z "$kd" ]] || kp=$(cd "$kd" && pwd -P) || exit 2
  N_KD=$kd N_KP=$kp N_W=$WORK N_WP=$WP N_C=$CORE N_CP=$CP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    function both(s, a, b, t) { if (length(a) >= length(b)) return rep(rep(s, a, t), b, t); return rep(rep(s, b, t), a, t) }
    { s = $0
      s = both(s, ENVIRON["N_KP"], ENVIRON["N_KD"], "@KITROOT@")
      if (length(ENVIRON["N_W"]) >= length(ENVIRON["N_C"])) { s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@"); s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@") }
      else { s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@"); s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@") }
      print s }' "$1"
}
# scratch_kit <name> <mock> [lines...]: a copy of the mock's kit/ under $WORK/<name>, lines appended (the last line of
# a key wins); prints its adapter.conf
scratch_kit() {
  local d="$WORK/$1" m=$2; shift 2
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$m/kit" "$d/kit" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# render_set <label> <adapter> <outdir>: renders the three sources into <outdir>/<source>; exit 0 and no {{ left
render_set() {
  local label=$1 a=$2 o=$3 s
  for s in "${SOURCES[@]}"; do
    mkdir -p "$o/${s%/*}"
    out=$(cd "$WORK/scratch" && KIT_ADAPTER="$a" "$KI" render "$CORE/$s" "$o/$s" 2>&1); rc=$?
    code "$label: kit-info render $s exits 0" 0
    [[ -f "$o/$s" ]] || : > "$o/$s"
    out=$(grep -nF '{{' "$o/$s")
    eq "$label: no {{ is left in the $s render" "$out" ""
  done
}
# expected <source> <default render> <notes file> <counts file>: the default render with the Settled lines changed
# (AGENTS.md -> the notes file, literally) and onboard's @AGENTS.md line dropped. Writes "<changed> <dropped>" to the
# counts file, so a case can pin that the lines were found.
expected() {
  E_SRC=$1 E_X=$3 awk -v cnt="$4" '
    function rep(s, f, t,   o, i) { o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    BEGIN { src = ENVIRON["E_SRC"]; x = ENVIRON["E_X"]; ch = 0; dr = 0 }
    { l = $0; hit = 0
      if (src == "skills/onboard/SKILL.md") {
        if (index(l, "Make CLAUDE.md contain `@AGENTS.md`") == 1) { dr++; next }
        if (index(l, "description: ") == 1 && index(l, "write AGENTS.md and REVIEW.md")) hit = 1
        if (index(l, "## 2. Write AGENTS.md ") == 1) hit = 1
        if (index(l, "Fill the AGENTS.md the kit created") == 1) hit = 1
        if (index(l, "under \"Never\" in AGENTS.md")) hit = 1
      }
      if (src == "skills/spec/SKILL.md" && index(l, "conflicts with AGENTS.md")) hit = 1
      if (src == "agents/implementer.md" && index(l, "plus AGENTS.md and any")) hit = 1
      if (hit) { ch++; l = rep(l, "AGENTS.md", x) }
      print l }
    END { print ch, dr > cnt }' "$2"
}
declare -A WANT_COUNTS=([skills/onboard/SKILL.md]="4 1" [skills/spec/SKILL.md]="1 0" [agents/implementer.md]="1 0")

# ---- R4: the defaults render as the fixture says ------------------------------------------------------------------------
for m in "${MOCKS[@]}"; do
  a=$(scratch_kit "copy-$m" "$m")
  run env KIT_ADAPTER="$a" "$KI" get PROJECT_NOTES_FILE
  eq "the $m copy's PROJECT_NOTES_FILE is the default, AGENTS.md (the setup)" "$out" AGENTS.md
  render_set "$m (default)" "$a" "$WORK/out/$m-default"
done
if [[ ! -f "$FIX" ]]; then
  out="no such file: $FIX"; bad "tests/fixtures/render-0.4.0.sha256 exists"
else
  fixture=$(grep -vE '^[[:space:]]*(#|$)' "$FIX")
  for m in "${MOCKS[@]}"; do
    for s in "${SOURCES[@]}"; do
      sum=$(norm "$WORK/out/$m-default/$s" | sha256sum) || exit 2
      sum=${sum%% *}
      w=$(awk -v n="$m/$s" 'substr($0, index($0, "  ") + 2) == n { print $1 }' <<<"$fixture")
      out="computed: $sum"$'\n'"fixture:  ${w:-(none)}"
      if [[ -n "$w" && "$w" == "$sum" ]]; then ok; else bad "R4: the default $m/$s render has the fixture's sum (byte-identical)"; fi
    done
  done
fi

# ---- R4: another notes file changes only the Settled lines ----------------------------------------------------------------
n=0
for x in CLAUDE.local.md docs/NOTES.md; do
  for m in "${MOCKS[@]}"; do
    n=$((n + 1))
    label="$m, PROJECT_NOTES_FILE=$x"
    a=$(scratch_kit "notes-$n" "$m" "PROJECT_NOTES_FILE=$x")
    run env KIT_ADAPTER="$a" "$KI" get PROJECT_NOTES_FILE
    eq "$label: the scratch copy reads the notes file back (the setup)" "$out" "$x"
    o="$WORK/out/notes-$n"
    render_set "$label" "$a" "$o"
    for s in "${SOURCES[@]}"; do
      norm "$WORK/out/$m-default/$s" "$WORK/copy-$m" > "$o/$s.default" || exit 2
      norm "$o/$s" "$WORK/notes-$n" > "$o/$s.got" || exit 2
      expected "$s" "$o/$s.default" "$x" "$o/$s.counts" > "$o/$s.want" || exit 2
      eq "$label: the Settled lines of $s are found in the default render (changed, dropped)" \
        "$(cat "$o/$s.counts")" "${WANT_COUNTS[$s]}"
      if cmp -s "$o/$s.want" "$o/$s.got"; then ok; else
        out=$(diff "$o/$s.want" "$o/$s.got" | head -n 20)
        bad "$label: $s differs from the default render only on the Settled lines, each naming $x where it named AGENTS.md (diff: want, got)"
      fi
    done
    r="$o/skills/onboard/SKILL.md"
    out=$(grep -nF '@AGENTS.md' "$r"); eq "$label: onboard has no @AGENTS.md line" "$out" ""
    out=$(grep -nF '`@' "$r"); eq "$label: onboard names no file as an @ import" "$out" ""
    out=$(grep -nE 'CLAUDE\.md.*(contain|import|@)' "$r")
    eq "$label: onboard has no line naming CLAUDE.md as an import target" "$out" ""
    out=$(grep -nF "## 2. Write $x (project facts only" "$r")
    has "$label: onboard's heading names $x" .
    out=$(grep -nF "conflicts with $x." "$o/skills/spec/SKILL.md")
    has "$label: spec names $x as the facts its self-critique checks" .
    out=$(grep -nF "plus $x and any" "$o/agents/implementer.md")
    has "$label: implementer reads $x" .
  done
done

# ---- R11, design §5: the two names, only in their forms ---------------------------------------------------------------
for s in "${SOURCES[@]}"; do
  f="$CORE/$s"
  words=$(grep -oE '[A-Z_]*PROJECT_NOTES_FILE[A-Z_]*' "$f")
  braced=$(grep -oF '{{PROJECT_NOTES_FILE}}' "$f")
  nw=$(grep -c . <<<"$words"); nb=$(grep -c . <<<"$braced")
  out="names: $nw, as {{PROJECT_NOTES_FILE}}: $nb"
  if (( nb >= 1 )); then ok; else bad "$s names {{PROJECT_NOTES_FILE}} (R4, design §5)"; fi
  eq "$s names PROJECT_NOTES_FILE only as {{PROJECT_NOTES_FILE}} (design §5)" "$nw" "$nb"
  nia=$(grep -oE '[A-Z_]*NOTES_IN_AGENTS[A-Z_]*' "$f")
  lines=$(grep -F 'NOTES_IN_AGENTS' "$f")
  if [[ "$s" == skills/onboard/SKILL.md ]]; then
    eq "$s names NOTES_IN_AGENTS once (design §5)" "$(grep -c . <<<"$nia")" 1
    out=$lines
    has "$s: NOTES_IN_AGENTS is the {{?NOTES_IN_AGENTS}} prefix of the @AGENTS.md line (design §5)" \
      '^\{\{\?NOTES_IN_AGENTS\}\}Make CLAUDE\.md contain `@AGENTS\.md`'
  else
    eq "$s doesn't name NOTES_IN_AGENTS (design §5: only onboard's @AGENTS.md line)" "$lines" ""
  fi
done

# ---- D-1 A: the locked forward-only lists hold ADDED_060 ---------------------------------------------------------------
for t in tests/test-pipeline.sh tests/test-pipeline-ship.sh tests/test-pipeline-agents.sh; do
  f="$CORE/$t"
  if [[ ! -f "$f" ]]; then out="no such file: $f"; bad "$t exists"; continue; fi
  hits=$(grep -F 'ADDED_060' "$f")
  if [[ -z "$hits" ]]; then
    printf '# SKIP %s has no ADDED_060 yet (D-1 A: the user adds it; the lead checks it at T8 start)\n' "$t"
    continue
  fi
  out=$hits
  has "$t: ADDED_060 lists PROJECT_NOTES_FILE (D-1 A)" '^ADDED_060=\((.* )?PROJECT_NOTES_FILE( .*)?\)'
  has "$t: ADDED_060 lists NOTES_IN_AGENTS (D-1 A)" '^ADDED_060=\((.* )?NOTES_IN_AGENTS( .*)?\)'
  has "$t: the forward check uses ADDED_060 (D-1 A)" 'comm -23 .*"\$\{ADDED_060\[@\]\}"'
done

finish
