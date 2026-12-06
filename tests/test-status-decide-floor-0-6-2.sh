#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, brackets and regexes
# core-0-6-2 T16 (R21, design §6 G-10): 0.5.0's decide-floor known limits (CHANGELOG.md, 0.5.0 "Known limits"), each
# with a refused case next to an allowed twin.
# - Deferral: an option whose first word is `Defer`, "Defer" or 'defer' (one level of backticks or quotes) is the
#   deferral, so choosing it as recommended is refused; `Later` and "Later" are not.
# - Confidence: [Confidence: medium] and (Confidence: high) read as medium and high (decided); [Confidence: low] and
#   (Confidence: low) read as low (refused, saying "confidence is low:", not "low]").
# - [ask:]: a tag spelled with a KELVIN SIGN K (U+212A), which the status views fold to "ask", is refused, naming Pat or
#   user; [ask: user] and a non-ASCII letter in the question outside any tag are decided. The same Kelvin tag on an
#   entry already logged is refused on the logged entry.
# - Long lines: a Recommendation line of 100 KB is refused as too long, and answered under 1 s more than a short
#   refusal takes; one of 9 KB is refused as too long; one of 7 KB still parses and is decided.
# - The session-start line (kit-status --line, cmd_repo_line): names the person an [ask: <who>] entry waits on, even
#   when another spec's own decision comes first, with the pinned prefix "kit-status: <n> active spec(s) · <n>
#   decision(s) waiting on you · " unchanged; an untagged entry, and [ask: <USER_LABEL>], name nobody.
# - USER_LABEL=P² (SUPERSCRIPT TWO) FAILs kit-info health under C and every UTF-8 locale this machine has (en_US's is
#   the one where [0-9] takes ²); USER_LABEL=P2 doesn't.
# Floor and line cases run on scratch copies of both mocks (web: one repo on branch trunk; workspace: specs at a root
# outside any repo), floor cases through $CORE/bin/hawthorne decide on a scratch run, as
# tests/test-hawthorne-decide-floor.sh makes one. Synthetic data only. Scratch branches: trunk. SHOW=1 prints each
# command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
D=$'\xe2\x80\x94'        # the em dash, U+2014, as bytes
KELVIN=$'\xe2\x84\xaa'   # KELVIN SIGN, U+212A, as bytes
E_ACUTE=$'\xc3\xa9'      # é, U+00E9
SUP2=$'\xc2\xb2'         # SUPERSCRIPT TWO, U+00B2
SLUG=floor-demo
PREFIX_RE='^kit-status: [0-9]+ active specs? · [0-9]+ decisions? waiting on you · '

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify" "$WORK/bin/ws-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
NOW=1893456000
hw() {  # hw <args...>: hawthorne from $P with $A, stdout and stderr in $out, the exit in $rc
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
ks() {  # ks <args...>: kit-status from $P with $A, stdout and stderr in $out, the exit in $rc
  out=$(cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
plan_files() {  # plan_files <specs dir> <slug>: requirements and a one-task plan, on disk
  mkdir -p "$1/$2"
  printf '# %s\n\nSomething small.\n' "$2" > "$1/$2/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$1/$2/plan.md"
}
track() {  # track <slug> [<phase>]: init and sync the spec in $P (and set its phase)
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$1" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$1" >/dev/null 2>&1 \
    && { [[ -z "${2:-}" ]] || KIT_ADAPTER="$A" "$KS" set "$1" phase "$2" >/dev/null 2>&1; }) \
    || { out="kit-status init/sync/set $1 in $P"; bad "fixture: the $1 spec is tracked ($P)"; }
}
# checkout <name> <mock> <adapter>: a scratch checkout of that mock, empty; sets P, A, S (its specs dir), M
checkout() {
  local n=$1 m=$2 r; A=$3 M="$m"
  if [[ "$m" == web ]]; then
    P="$WORK/$n/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    S="$P/docs/specs"
  else
    P="$WORK/$n/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    S="$P/specs"
  fi
}
commit_specs() {  # commit_specs <msg>: in the web mock, commit the specs; the workspace root isn't a repo
  [[ "$M" == web ]] || return 0
  git -C "$P" add docs; git -C "$P" commit -qm "$1"
}
# place <name> <mock> <adapter>: a checkout with an approved spec and a Hawthorne run; sets P, A, S, M, LOG, J
place() {
  checkout "$@"
  plan_files "$S" "$SLUG"; track "$SLUG" approved; commit_specs "spec $SLUG"
  LOG="$S/$SLUG/decisions.md"
  hw preflight "$SLUG"
  code "fixture ($1): preflight passes" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($1): init makes the run" 0
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  if [[ -f "$J" ]]; then ok; else out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($1): the run file exists"; fi
}

# ---- Briefs and answers ---------------------------------------------------------------------------------------------
B="$WORK/brief.md" AN="$WORK/answer.md"
# mkbrief <question> [conf=<text after the recommendation>] [rec=<letter>] [optc=<a third option>] [tag=<[ask: …]>]
#   [recline=<the whole Recommendation line>]
# A brief like the stub's (tests/stub-claude.sh; tests/test-hawthorne-decide-floor.sh checks they match), with one
# field changed.
mkbrief() {
  local q=$1 conf='Confidence: medium.' rec=A optc='' tag='' recline='' kv; shift
  for kv in "$@"; do
    case "$kv" in
      conf=*) conf=${kv#conf=} ;; rec=*) rec=${kv#rec=} ;; optc=*) optc=${kv#optc=} ;; tag=*) tag=${kv#tag=} ;;
      recline=*) recline=${kv#recline=} ;;
      *) echo "Bail out! mkbrief: $kv"; exit 2 ;;
    esac
  done
  [[ -n "$recline" ]] || recline="**Recommendation:** $rec because it's smaller.${conf:+ $conf}"
  {
    printf '### D-?: %s   [blocks: T1]  [reversible: yes]%s\n' "$q" "${tag:+  $tag}"
    printf '%s\n' "**Why it matters now:** the task can't finish without this, and a wrong guess means rework." \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' '**Options:**' \
      "  A. The simple way $D small, one file." "  B. The other way $D larger, rules nothing out."
    [[ -z "$optc" ]] || printf '  %s\n' "$optc"
    printf '%s\n' "$recline"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
      '**Timeline impact:** none.'
  } > "$B"
}
mkanswer() {  # mkanswer <option>: the stub's in-rules answer, choosing <option>
  printf 'Option: %s\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' "$1" > "$AN"
}
filler() {  # filler <bytes>: plain words, exactly that many bytes, no period, comma or semicolon
  local s="" w="the smaller layout keeps one file and one test "
  while (( ${#s} < $1 )); do s+=$w; done
  printf '%s' "${s:0:$1}"
}

# ---- Deciding, and what a refusal and an answer leave behind ------------------------------------------------------
snap() {  # the log, byte for byte, and how many decisions the run file has recorded
  if [[ -f "$LOG" ]]; then cat "$LOG"; else echo '(no decisions.md)'; fi
  printf '\n#decisions in the run file: %s\n' "$(jq -c '.decisions | length' "$J" 2>&1)"
}
SNAP="" NREC=0 MS=0
decide() {  # decide: hawthorne decide on $B and $AN, after a snapshot; its wall time in ms goes to $MS
  local t0 t1
  SNAP=$(snap); NREC=$(jq '.decisions | length' "$J" 2>/dev/null || echo 0)
  t0=${EPOCHREALTIME/./}
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  t1=${EPOCHREALTIME/./}
  MS=$(( (t1 - t0) / 1000 ))
}
refused() {  # refused <label> [<reason ERE> [<park step, literal>]]: the last decide was refused and left nothing behind
  local L=$1 why=${2:-} park=${3:-"Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $B"} o=$out
  code "$L: exit 3" 3
  has "$L: prints OUTSIDE THE RULES" '^OUTSIDE THE RULES: '
  [[ -z "$why" ]] || has "$L: says why" "$why"
  hasF "$L: prints the park step" "$park"
  eq "$L: nothing written to decisions.md, and no answer recorded in the run" "$(snap)" "$SNAP"
  out=$o
}
allowed() {  # allowed <label>: the last decide answered, as decided-by-hawthorne, in the log and the run file
  local L=$1 o=$out d n
  code "$L: exit 0" 0
  has "$L: says decided-by-hawthorne" '^D-[0-9]+ decided-by-hawthorne'
  d=$(grep -oE '^D-[0-9]+' <<<"$out" | head -n1)
  if [[ -n "$d" ]]; then
    ks decision show "$SLUG" "$d"
    has "$L: $d is decided-by-hawthorne in decisions.md" '^\*\*Status:\*\* decided-by-hawthorne'
  fi
  n=$(jq '.decisions | length' "$J" 2>/dev/null || echo 0)
  eq "$L: the run file records one more decision" "$n" "$((NREC + 1))"
  out=$o
}
logged() {  # logged: files $B with kit-status as the lead's brief, open; prints its D-id
  local o
  o=$(cd "$P" && KIT_ADAPTER="$A" "$KS" decision add "$SLUG" --file "$B" --by hawthorne 2>&1)
  grep -oE '^D-[0-9]+' <<<"$o" | head -n1
}

# =====================================================================================================================
# The decide floor, on each mock
# =====================================================================================================================
for m in web workspace; do
  K=$(mkkit "$m" "$m")
  place "floor-$m" "$m" "$K"

  # ---- Deferral in inline code or quotes ----------------------------------------------------------------------------
  mkbrief 'Which format should T1 read?' rec=C "optc=C. \`Defer\` $D the default the agent would use"; mkanswer C; decide
  refused "R21 ($M): C. \`Defer\` $D …, chosen as recommended" '[Oo]ption C is the deferral'
  mkbrief 'Which format should T1 write?' rec=C "optc=C. \`Later\` $D the default the agent would use"; mkanswer C; decide
  allowed "R21 twin ($M): C. \`Later\` $D …, the same option not a deferral"
  mkbrief 'Which encoding should T1 read?' rec=C "optc=C. \"Defer\" $D the default the agent would use"; mkanswer C; decide
  refused "R21 ($M): C. \"Defer\" $D …, chosen as recommended" '[Oo]ption C is the deferral'
  mkbrief 'Which encoding should T1 write?' rec=C "optc=C. \"Later\" $D the default the agent would use"; mkanswer C; decide
  allowed "R21 twin ($M): C. \"Later\" $D …"
  mkbrief 'Which separator should T1 read?' rec=C "optc=C. 'defer' $D the default the agent would use"; mkanswer C; decide
  refused "R21 ($M): C. 'defer' $D …, chosen as recommended" '[Oo]ption C is the deferral'
  mkbrief 'Which separator should T1 write?' rec=A "optc=C. 'defer' $D the default the agent would use"; mkanswer A; decide
  allowed "R21 twin ($M): the same brief recommending and choosing A: listing a quoted deferral is fine"

  # ---- [Confidence: …] and (Confidence: …) ----------------------------------------------------------------------------
  mkbrief 'Which port should T1 use?' 'conf=[Confidence: medium]'; mkanswer A; decide
  allowed "R21 ($M): [Confidence: medium] reads as medium"
  mkbrief 'Which timeout should T1 use?' 'conf=[Confidence: low]'; mkanswer A; decide
  refused "R21 twin ($M): [Confidence: low] reads as low" '[Cc]onfidence is low:'
  mkbrief 'Which buffer size should T1 use?' 'conf=(Confidence: high)'; mkanswer A; decide
  allowed "R21 ($M): (Confidence: high) reads as high"
  mkbrief 'Which retry count should T1 use?' 'conf=(Confidence: low)'; mkanswer A; decide
  refused "R21 twin ($M): (Confidence: low) reads as low" '[Cc]onfidence is low:'

  # ---- [ask:] with a KELVIN SIGN K -----------------------------------------------------------------------------------
  mkbrief 'Which colour should T1 show?' "tag=[as$KELVIN: Pat]"; mkanswer A; decide
  refused "R21 ($M): [as<KELVIN SIGN>: Pat]"
  mkbrief 'Which colour should T1 keep?' 'tag=[ask: user]'; mkanswer A; decide
  allowed "R21 twin ($M): [ask: user], in ASCII"
  mkbrief 'Which icon should T1 show?' "tag=[as$KELVIN: user]"; mkanswer A; decide
  refused "R21 ($M): [as<KELVIN SIGN>: user], a non-ASCII letter in the tag"
  mkbrief "Which caf${E_ACUTE} icon should T1 show?" 'tag=[ask: user]'; mkanswer A; decide
  allowed "R21 twin ($M): a non-ASCII letter in the question, outside any tag"
  mkbrief 'Which theme should T1 use?' "tag=[as$KELVIN: Pat]"; d=$(logged)
  if [[ -n "$d" ]]; then ok; else out=""; bad "fixture ($M): the brief tagged [as<KELVIN SIGN>: Pat] is logged as open"; fi
  ks decision list "$SLUG" --json
  eq "fixture ($M): the status views route the Kelvin tag to Pat" "$(jq -r --arg d "$d" '.[] | select(.id == $d) | .ask' <<<"$out")" "Pat"
  mkbrief 'Which theme should T1 use?'; mkanswer A; decide
  refused "R21 ($M): logged with [as<KELVIN SIGN>: Pat], the file without the tag" "^OUTSIDE THE RULES: .*$d([^0-9]|\$)" "park --kind decision --d $d"
  mkbrief 'Which theme should T1 keep?' 'tag=[ask: user]'; d=$(logged)
  mkbrief 'Which theme should T1 keep?'; mkanswer A; decide
  allowed "R21 twin ($M): logged with [ask: user], the file without the tag"

  # ---- Long Recommendation lines -------------------------------------------------------------------------------------
  mkbrief 'Which log level should T1 use?' 'conf=Confidence: low.'; mkanswer A; decide
  refused "fixture ($M): a short refusal, for the baseline time" '[Cc]onfidence is low'
  base=$MS
  mkbrief 'Which index should T1 build?' "recline=**Recommendation:** A because $(filler 102400). Confidence: high."; mkanswer A
  out=$(wc -c < "$B"); has "fixture ($M): the brief holds a line of 100 KB" '^1[0-9]{5}$'
  decide
  refused "R21 ($M): a 100 KB Recommendation line" '[Tt]oo long'
  if (( MS < base + 1000 )); then ok; else out="100 KB: ${MS} ms; a short refusal: ${base} ms"; bad "R21 ($M): the 100 KB line is answered in under 1 s more than a short refusal"; fi
  mkbrief 'Which index should T1 keep?' "recline=**Recommendation:** A because $(filler 9216). Confidence: high."; mkanswer A; decide
  refused "R21 ($M): a 9 KB Recommendation line" '[Tt]oo long'
  mkbrief 'Which index should T1 drop?' "recline=**Recommendation:** A because $(filler 7000). Confidence: high."; mkanswer A; decide
  allowed "R21 twin ($M): a 7 KB Recommendation line still parses"
  mkbrief 'Which index should T1 rename?' "recline=**Recommendation:** A because $(filler 7000). Confidence: low."; mkanswer A; decide
  refused "R21 twin ($M): a 7 KB Recommendation line is still read to its end" '[Cc]onfidence is low'
done

# =====================================================================================================================
# The session-start line (kit-status --line with no slug), on each mock
# =====================================================================================================================
open_entry() {  # open_entry <n> <tag>: an open entry, appended to the log being written
  printf '\n### D-%s: Which synthetic name %s should T1 use?   [blocks: T1]  [reversible: yes]%s\n' "$1" "$1" "${2:+  $2}"
  printf '**Status:** open · **Raised:** 2026-11-19 by lead\n'
  printf '%s\n' "**Why it matters now:** T1 can't finish without it." '**Context:** synthetic.' '**Options:**' \
    "  A. one $D small." "  B. two $D larger." '**Recommendation:** A because it is smaller. Confidence: high.' \
    '  What would change it: nothing. If it turns out wrong: rename it.' '**Timeline impact:** none.'
}
mkspec() {  # mkspec <slug> <tag>...: a spec with one open entry per tag ('' for none), tracked
  local s=$1 n=0 t; shift
  plan_files "$S" "$s"
  { printf '# Decisions %s %s\n' "$D" "$s"; for t in "$@"; do n=$((n + 1)); open_entry "$n" "$t"; done; } > "$S/$s/decisions.md"
}
after_prefix() {  # the --line's text after its pinned prefix
  sed -E "s/$PREFIX_RE//" <<<"$out"
}
names() {  # names <label> <who>: the text after the prefix names <who> as a word
  local o=$out rest; rest=$(after_prefix)
  if grep -qE "(^|[^A-Za-z])$2([^A-Za-z]|\$)" <<<"$rest"; then ok; else out="$o"; bad "$1 (wanted '$2' after the prefix)"; fi
  out=$o
}
for m in web workspace; do
  # ---- 1: alpha has the user's own entry (so it comes first), beta only Pat's ---------------------------------------
  K=$(mkkit "line-$m" "$m")
  checkout "line-$m" "$m" "$K"
  mkspec alpha ''; mkspec beta '[ask: Pat]'
  commit_specs "specs alpha beta"; track alpha; track beta
  ks --line
  code "R21 ($M): --line exits 0" 0
  eq "R21 ($M): --line is one line" "$(wc -l <<<"$out" | tr -d ' ')" 1
  has "R21 ($M): the prefix is unchanged, counting only the user's entry" '^kit-status: 2 active specs · 1 decision waiting on you · '
  names "R21 ($M): the session-start line names Pat, whom beta's [ask: Pat] entry waits on" Pat

  # ---- 1 twin: the same, beta's entry untagged ------------------------------------------------------------------------
  K=$(mkkit "line-$m-twin" "$m")
  checkout "line-$m-twin" "$m" "$K"
  mkspec alpha ''; mkspec beta ''
  commit_specs "specs alpha beta"; track alpha; track beta
  ks --line
  has "R21 twin ($M): both entries count as the user's" '^kit-status: 2 active specs · 2 decisions waiting on you · '
  hasnt "R21 twin ($M): the line names nobody else" '(^|[^A-Za-z])Pat([^A-Za-z]|$)'

  # ---- 2: only Pat's entry, in the one spec ----------------------------------------------------------------------------
  K=$(mkkit "line-$m-only" "$m")
  checkout "line-$m-only" "$m" "$K"
  mkspec gamma '[ask: Pat]'
  commit_specs "spec gamma"; track gamma approved
  ks --line
  has "R21 ($M): the prefix counts none waiting on you" '^kit-status: 1 active spec · 0 decisions waiting on you · '
  names "R21 ($M): the line names Pat, with only Pat's entry open" Pat

  # ---- 3: [ask: <USER_LABEL>] is the user's own --------------------------------------------------------------------------
  K=$(mkkit "line-$m-label" "$m" USER_LABEL=demo-user)
  checkout "line-$m-label" "$m" "$K"
  mkspec alpha ''; mkspec beta '[ask: demo-user]' '[ask: Pat]'
  commit_specs "specs alpha beta"; track alpha; track beta
  ks --line
  has "R21 ($M, USER_LABEL=demo-user): [ask: demo-user] counts as the user's" '^kit-status: 2 active specs · 2 decisions waiting on you · '
  names "R21 ($M, USER_LABEL=demo-user): the line still names Pat" Pat
  hasnt "R21 twin ($M, USER_LABEL=demo-user): and never names the user's own label as someone else" 'demo-user'
done

# =====================================================================================================================
# USER_LABEL's digits are ASCII under any locale
# =====================================================================================================================
KP=$(mkkit sup2 web "USER_LABEL=P$SUP2"); KT=$(mkkit p2 web 'USER_LABEL=P2')
LOCS=$(locale -a 2>/dev/null) || LOCS=""
EN=$(grep -iE '^en_US\.utf-?8$' <<<"$LOCS" | head -n1)
CU=$(grep -iE '^C\.utf-?8$' <<<"$LOCS" | head -n1)
[[ -n "$EN" ]] || echo "# SKIP: USER_LABEL under en_US.UTF-8 (the locale where [0-9] takes the superscript): this machine has no such locale"
[[ -n "$CU" ]] || echo "# SKIP: USER_LABEL under C.UTF-8: this machine has no such locale"
for loc in C $EN $CU; do
  out=$(cd "$WORK" && LC_ALL=$loc KIT_ADAPTER="$KP" "$KI" health 2>&1); rc=$?
  has "R21 ($loc): health FAILs USER_LABEL=P<SUPERSCRIPT TWO>" '^FAIL +adapter +USER_LABEL'
  if (( rc != 0 )); then ok; else bad "R21 ($loc): health exits non-zero on USER_LABEL=P<SUPERSCRIPT TWO>"; fi
  out=$(cd "$WORK" && LC_ALL=$loc KIT_ADAPTER="$KT" "$KI" health 2>&1); rc=$?
  hasnt "R21 twin ($loc): health passes USER_LABEL=P2" 'USER_LABEL'
done

finish
