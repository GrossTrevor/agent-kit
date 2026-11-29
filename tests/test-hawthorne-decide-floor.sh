#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, brackets and regexes
# core-status-people T8 (R10, R11, R15, R20; D-1 A): the decide floor, which hawthorne decide owns for every kit.
# On scratch copies of both mocks (the web mock, one repo on branch trunk; the workspace mock, specs at a root outside
# any repo), each with a scratch run made as tests/test-hawthorne-specs-untracked.sh makes one (preflight, then init),
# then $CORE/bin/hawthorne decide called directly from the root. claude is tests/stub-claude.sh (preflight only asks it
# for --help), and the kits' verify commands are stubs that pass.
# - Allowed (exit 0, the entry decided-by-hawthorne): the stub's brief (Confidence: medium.), Confidence: high and
#   Confidence: High, [ask: user], and [ask: demo-user] under USER_LABEL=demo-user.
# - Refused (exit 3, OUTSIDE THE RULES and the park step printed, decisions.md byte for byte as before and the run file
#   recording no decision), one at a time: Confidence: low (and Low.), no Confidence: at all, Option: B against
#   Recommendation: A, the deferral chosen as recommended (written "(C. defer — …)", "(C. wait — …)", or "C. Defer: …"),
#   and [ask: Pat] (also [ask: demo-user] when it isn't the label in force).
# - R10's last line: a brief already logged as open with Confidence: low, passed again with the file reworded to high,
#   is refused on the logged entry (and the same for a logged recommendation, deferral and [ask:]).
# - R11: 0.4.0's two refusals are unchanged: [reversible: costly] and --risk high still exit 3 with their own
#   messages, which come before any floor message.
# - R15: every refused case sits next to an allowed twin that differs only in the checked field. A refused case writes
#   nothing, so its twin asks the same question.
# - R20: the locked stub's own in-rules brief and answer, copied in from tests/stub-claude.sh, still pass, and its
#   out-of-rules brief is still refused on reversibility.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status"
STUB="$CORE/tests/stub-claude.sh"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes
SLUG=floor-demo
REV_MSG='only a decision marked [reversible: yes] can be made tonight'
REV_ERE='only a decision marked \[reversible: yes\] can be made tonight'
RISK_MSG='a high-risk decision waits for the user'

# ---- Stubs: claude, and the two kits' verify commands, which pass --------------------------------------------------
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$STUB" "$WORK/bin/claude"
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
spec_files() {  # spec_files <specs dir>: requirements and a one-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$1/$SLUG/plan.md"
}
approve() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
# place <name> <mock> <adapter>: a scratch checkout of that mock with an approved spec and a run; sets P, A, LOG, J
place() {
  local n=$1 m=$2 r; A=$3
  if [[ "$m" == web ]]; then
    P="$WORK/$n/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs"; approve
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
    LOG="$P/docs/specs/$SLUG/decisions.md"
  else
    P="$WORK/$n/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs"; approve
    LOG="$P/specs/$SLUG/decisions.md"
  fi
  hw preflight "$SLUG"
  code "fixture ($n): preflight passes" 0
  hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($n): init makes the run" 0
  J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current" 2>/dev/null).json"
  if [[ -f "$J" ]]; then ok; else out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($n): the run file exists"; fi
}

# ---- Briefs and answers ---------------------------------------------------------------------------------------------
B="$WORK/brief.md" AN="$WORK/answer.md"
# The locked stub's brief() body and its two answers, copied in from tests/stub-claude.sh as it is.
stub_brief() {  # stub_brief <question> <blocks> <reversible>: the stub's brief, to $B
  Q=$1 BL=$2 RV=$3 awk '
    /^brief\(\) \{/ { inb = 1; next }
    inb && /<<EOF$/ { on = 1; next }
    on && /^EOF$/ { exit }
    on { gsub(/\$2/, ENVIRON["Q"]); gsub(/\$3/, ENVIRON["BL"]); gsub(/\$4/, ENVIRON["RV"]); print }' "$STUB" > "$B"
}
stub_answer() {  # stub_answer in|out: the stub's printf line for that case, run as it is, to $AN
  local pat l
  if [[ "$1" == in ]]; then pat='Why: the smallest change'; else pat='Why: guess'; fi
  l=$(grep -F -- "$pat" "$STUB" | head -n1 | sed -nE "s/^[[:space:]]*printf '([^']*)'.*/\1/p")
  [[ -n "$l" ]] || { echo "Bail out! can't find the stub's $1 answer in $STUB"; exit 2; }
  # shellcheck disable=SC2059  # the stub's own format string
  printf "$l" > "$AN"
}
# mkbrief <question> [rev=<r>] [conf=<text after the recommendation>] [rec=<letter>] [optc=<a third option>] [tag=<[ask: …]>]
# A brief like the stub's (its defaults are the stub's brief exactly), with one field changed. conf= with nothing
# leaves the Confidence: out.
mkbrief() {
  local q=$1 rev=yes conf='Confidence: medium.' rec=A optc='' tag='' kv; shift
  for kv in "$@"; do
    case "$kv" in
      rev=*) rev=${kv#rev=} ;; conf=*) conf=${kv#conf=} ;; rec=*) rec=${kv#rec=} ;;
      optc=*) optc=${kv#optc=} ;; tag=*) tag=${kv#tag=} ;;
      *) echo "Bail out! mkbrief: $kv"; exit 2 ;;
    esac
  done
  {
    printf '### D-?: %s   [blocks: T1]  [reversible: %s]%s\n' "$q" "$rev" "${tag:+  $tag}"
    printf '%s\n' "**Why it matters now:** the task can't finish without this, and a wrong guess means rework." \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' '**Options:**' \
      "  A. The simple way $D small, one file." "  B. The other way $D larger, rules nothing out."
    [[ -z "$optc" ]] || printf '  %s\n' "$optc"
    printf "**Recommendation:** %s because it's smaller.%s\n" "$rec" "${conf:+ $conf}"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
      '**Timeline impact:** none.'
  } > "$B"
}
mkanswer() {  # mkanswer <option>: the stub's in-rules answer, choosing <option>
  printf 'Option: %s\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' "$1" > "$AN"
}

# ---- Deciding, and what a refusal and an answer leave behind ------------------------------------------------------
snap() {  # the log, byte for byte, and how many decisions the run file has recorded
  if [[ -f "$LOG" ]]; then cat "$LOG"; else echo '(no decisions.md)'; fi
  printf '\n#decisions in the run file: %s\n' "$(jq -c '.decisions | length' "$J" 2>&1)"
}
SNAP="" NREC=0
decide() {  # decide [<risk>]: hawthorne decide on $B and $AN, after a snapshot
  SNAP=$(snap); NREC=$(jq '.decisions | length' "$J" 2>/dev/null || echo 0)
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk "${1:-low}" --task T1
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
    has "$L: with Hawthorne's answer" '^\*\*Answer \(Hawthorne, review in the morning\):\*\* Option '
  fi
  n=$(jq '.decisions | length' "$J" 2>/dev/null || echo 0)
  eq "$L: the run file records one more decision" "$n" "$((NREC + 1))"
  out=$o
}
first_outside() { grep -m1 '^OUTSIDE THE RULES' <<<"$out"; }
logged() {  # logged: files $B with kit-status as the lead's brief, open; prints its D-id
  local o
  o=$(cd "$P" && KIT_ADAPTER="$A" "$KS" decision add "$SLUG" --file "$B" --by hawthorne 2>&1)
  grep -oE '^D-[0-9]+' <<<"$o" | head -n1
}

# =====================================================================================================================
# Each mock: the default label (user), and USER_LABEL=demo-user
# =====================================================================================================================
for m in web workspace; do
  K=$(mkkit "$m" "$m")
  place "$m" "$m" "$K"
  M="$m"

  # ---- The stub's own brief and answers, copied in (R20) -------------------------------------------------------------
  mkbrief 'Which file layout should T1 use?'; cp "$B" "$WORK/mine.md"
  stub_brief 'Which file layout should T1 use?' T1 yes
  if cmp -s "$B" "$WORK/mine.md"; then ok; else out=$(diff "$B" "$WORK/mine.md"); bad "fixture ($M): mkbrief's defaults are the stub's brief exactly"; fi
  out=$(cat "$B"); has "fixture ($M): the stub's brief has Confidence: medium." 'Confidence: medium\.$'
  stub_answer in; decide low
  allowed "R20 ($M): the stub's in-rules brief and answer"
  stub_brief 'Should T1 change the database schema?' T1 no; stub_answer out; decide low
  refused "R20 ($M): the stub's out-of-rules brief" "$REV_ERE"
  eq "R20 ($M): refused on reversibility, before any floor rule" "$(first_outside)" "OUTSIDE THE RULES: $REV_MSG. Park the task with this brief: hawthorne task <slug> <id> park --kind decision --brief-file $B"

  # ---- R11: 0.4.0's refusals, unchanged and first -------------------------------------------------------------------
  mkbrief 'Which cache key should T1 use?' rev=costly; mkanswer A; decide low
  refused "R11 ($M): [reversible: costly]" "$REV_ERE"
  mkbrief 'Which cache key should T1 use?'; mkanswer A; decide low
  allowed "R15 ($M): its twin, [reversible: yes]"
  mkbrief 'Which retry count should T1 use?'; mkanswer A; decide high
  refused "R11 ($M): --risk high" "$RISK_MSG"
  mkbrief 'Which retry count should T1 use?'; mkanswer A; decide medium
  allowed "R15 ($M): its twin, --risk medium"
  mkbrief 'Which log level should T1 use?' rev=costly 'conf=Confidence: low.'; mkanswer B; decide low
  refused "R11 ($M): costly with low confidence and the wrong option" "$REV_ERE"
  out=$(first_outside); has "R11 ($M): the reversibility message comes before any floor message" "$REV_ERE"
  mkbrief 'Which log level should T1 use?' 'conf=Confidence: low.'; mkanswer B; decide high
  refused "R11 ($M): --risk high with low confidence and the wrong option" "$RISK_MSG"
  out=$(first_outside); has "R11 ($M): the risk message comes before any floor message" "$RISK_MSG"

  # ---- R10 and R15: confidence ------------------------------------------------------------------------------------
  mkbrief 'Which port should T1 use?' 'conf=Confidence: low.'; mkanswer A; decide low
  refused "R10 ($M): Confidence: low" '[Cc]onfidence is low'
  mkbrief 'Which port should T1 use?'; mkanswer A; decide low
  allowed "R15 ($M): its twin, Confidence: medium. (the stub's)"
  mkbrief 'Which timeout should T1 use?' 'conf='; mkanswer A; decide low
  out2=$out; out=$(cat "$B"); hasnt "fixture ($M): the brief has no Confidence:" 'Confidence'; out=$out2
  refused "R10 ($M): no Confidence: at all" '[Cc]onfidence is missing'
  mkbrief 'Which timeout should T1 use?' 'conf=Confidence: high'; mkanswer A; decide low
  allowed "R15 ($M): its twin, Confidence: high"
  mkbrief 'Which buffer size should T1 use?' 'conf=Confidence: Low.'; mkanswer A; decide low
  refused "R10 ($M): Confidence: Low. (any case)" '[Cc]onfidence is [Ll]ow'
  mkbrief 'Which buffer size should T1 use?' 'conf=Confidence: High'; mkanswer A; decide low
  allowed "R15 ($M): its twin, Confidence: High"

  # ---- R10 and R15: the recommendation ------------------------------------------------------------------------------
  mkbrief 'Which folder should T1 write?'; mkanswer B; decide low
  refused "R10 ($M): Option: B against Recommendation: A" "[Oo]ption B .*recommendation"
  mkbrief 'Which folder should T1 write?'; mkanswer A; decide low
  allowed "R15 ($M): its twin, Option: A"

  # ---- R10 and R15: the deferral -----------------------------------------------------------------------------------
  mkbrief 'Which format should T1 read?' rec=C "optc=(C. defer $D the default the agent would use)"; mkanswer C; decide low
  refused "R10 ($M): the deferral, written (C. defer $D …), chosen as recommended" '[Oo]ption C is the deferral'
  mkbrief 'Which format should T1 read?' rec=A "optc=(C. defer $D the default the agent would use)"; mkanswer A; decide low
  allowed "R15 ($M): its twin, the same brief recommending and choosing A: listing a deferral is fine"
  mkbrief 'Which encoding should T1 read?' rec=C "optc=(C. wait $D the default the agent would use)"; mkanswer C; decide low
  refused "R10 ($M): an option written in parentheses, chosen as recommended" '[Oo]ption C is the deferral'
  mkbrief 'Which encoding should T1 read?' rec=C "optc=C. wait $D the default the agent would use"; mkanswer C; decide low
  allowed "R15 ($M): its twin, the same option without the parentheses"
  mkbrief 'Which separator should T1 read?' rec=C 'optc=C. Defer: the default stands until the user says'; mkanswer C; decide low
  refused "R10 ($M): an option whose text starts Defer:, chosen as recommended" '[Oo]ption C is the deferral'
  mkbrief 'Which separator should T1 read?' rec=C 'optc=C. Later: the default stands until the user says'; mkanswer C; decide low
  allowed "R15 ($M): its twin, the option starting Later:"

  # ---- R10 and R15: [ask: <who>] ------------------------------------------------------------------------------------
  mkbrief 'Which colour should T1 show?' 'tag=[ask: Pat]'; mkanswer A; decide low
  refused "R10 ($M): [ask: Pat]" 'asks Pat'
  mkbrief 'Which colour should T1 show?' 'tag=[ask: user]'; mkanswer A; decide low
  allowed "R15 ($M): its twin, [ask: user]"
  mkbrief 'Which icon should T1 show?' 'tag=[ask: demo-user]'; mkanswer A; decide low
  refused "R10 ($M): [ask: demo-user] when the label is user" 'asks demo-user'
  mkbrief 'Which icon should T1 show?' 'tag=[ask: user]'; mkanswer A; decide low
  allowed "R15 ($M): its twin, [ask: user]"

  # ---- R10's last line: the logged entry is checked too --------------------------------------------------------------
  mkbrief 'Which index should T1 build?' 'conf=Confidence: low.'; d=$(logged)
  if [[ -n "$d" ]]; then ok; else out=""; bad "fixture ($M): the low-confidence brief is logged as open"; fi
  mkbrief 'Which index should T1 build?' 'conf=Confidence: high'; mkanswer A; decide low
  refused "R10 ($M): logged with Confidence: low, the file reworded to high" "^OUTSIDE THE RULES: .*$d([^0-9]|\$)" "park --kind decision --d $d"
  has "R10 ($M): refused on the logged entry's confidence" '[Cc]onfidence is low'
  ks decision show "$SLUG" "$d"; has "R10 ($M): $d is still open" '^\*\*Status:\*\* open '
  mkbrief 'Which index should T1 keep?' 'conf=Confidence: high'; d=$(logged)
  mkbrief 'Which index should T1 keep?' 'conf=Confidence: high'; mkanswer A; decide low
  allowed "R15 ($M): its twin, logged with Confidence: high"

  mkbrief 'Which queue should T1 use?' rec=B; d=$(logged)
  mkbrief 'Which queue should T1 use?' rec=A; mkanswer A; decide low
  refused "R10 ($M): logged recommending B, the file reworded to A, option A" "^OUTSIDE THE RULES: .*$d([^0-9]|\$)" "park --kind decision --d $d"
  mkbrief 'Which queue should T1 keep?' rec=A; d=$(logged)
  mkbrief 'Which queue should T1 keep?' rec=A; mkanswer A; decide low
  allowed "R15 ($M): its twin, logged recommending A"

  mkbrief 'Which locale should T1 use?' rec=C 'optc=C. Defer: the default stands until the user says'; d=$(logged)
  mkbrief 'Which locale should T1 use?' rec=C 'optc=C. Later: the default stands until the user says'; mkanswer C; decide low
  refused "R10 ($M): logged with C as the deferral, the file rewording it" "^OUTSIDE THE RULES: .*$d([^0-9]|\$)" "park --kind decision --d $d"
  mkbrief 'Which locale should T1 keep?' rec=C 'optc=C. Later: the default stands until the user says'; d=$(logged)
  mkbrief 'Which locale should T1 keep?' rec=C 'optc=C. Later: the default stands until the user says'; mkanswer C; decide low
  allowed "R15 ($M): its twin, logged with C not a deferral"

  mkbrief 'Which theme should T1 use?' 'tag=[ask: Pat]'; d=$(logged)
  mkbrief 'Which theme should T1 use?'; mkanswer A; decide low
  refused "R10 ($M): logged with [ask: Pat], the file without the tag" "^OUTSIDE THE RULES: .*$d([^0-9]|\$)" "park --kind decision --d $d"
  mkbrief 'Which theme should T1 keep?' 'tag=[ask: user]'; d=$(logged)
  mkbrief 'Which theme should T1 keep?'; mkanswer A; decide low
  allowed "R15 ($M): its twin, logged with [ask: user]"

  # ---- USER_LABEL=demo-user ------------------------------------------------------------------------------------------
  KD=$(mkkit "$m-demo" "$m" USER_LABEL=demo-user)
  place "$m-demo" "$m" "$KD"
  M="$m, USER_LABEL=demo-user"
  mkbrief 'Which colour should T1 show?' 'tag=[ask: Pat]'; mkanswer A; decide low
  refused "R10 ($M): [ask: Pat]" 'asks Pat'
  mkbrief 'Which colour should T1 show?' 'tag=[ask: demo-user]'; mkanswer A; decide low
  allowed "R15 ($M): its twin, [ask: demo-user], the label in force"
  mkbrief 'Which icon should T1 show?' 'tag=[ask: user]'; mkanswer A; decide low
  allowed "R10 ($M): [ask: user] is still the user"
  mkbrief 'Which port should T1 use?' 'conf=Confidence: low.'; mkanswer A; decide low
  refused "R10 ($M): Confidence: low" '[Cc]onfidence is low'
  stub_brief 'Which file layout should T1 use?' T1 yes; stub_answer in; decide low
  allowed "R20 ($M): the stub's in-rules brief and answer"
done

finish
