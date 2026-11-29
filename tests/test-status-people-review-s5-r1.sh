#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold literal markdown, brackets and regexes
# core-status-people, S5 review round 1 (docs/proposals/core-status-people-review-s5-r1.md): ten findings, each with
# a refused case next to an allowed twin. Every earlier test file is locked, so all of them are here.
# - 1-4 (hawthorne decide's floor, R10): the option and the recommendation are one letter ("B", "Option B", "(B)");
#   an answer or recommendation naming a second option, or two recommendations that disagree, is refused; the
#   confidence is exactly high or medium (any case, a trailing period), with no hedge and no second value; the deferral
#   in the markdown forms (C) defer, C) Defer, C. **Defer**, a bullet, C. (defer), C: Defer; every [ask:] tag, in any
#   case, with spaces inside the bracket.
# - 5, 6 (R13): the screen header, the session-start line and the block line don't count an [ask:] entry for someone
#   else as waiting on you; at hand-off, "next" says whose answer it waits on rather than "open the PR".
# - 7 (check_branches_ws): a repo counts as touched when the plan names a path starting with its path.
# - 8 (R3, D-2 A): legacy answer names with an apostrophe or a non-ASCII letter; the other-side cases still refuse.
# - 9 (R1): USER_LABEL is ASCII under any locale (en_US.utf8 when this machine has it, else a SKIP).
# - 10: the decide and hawthorne skills and the release notes name the deferral wording the script reads.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-11-20T09:00:00Z
export GIT_AUTHOR_DATE=2026-11-18T08:00:00Z GIT_COMMITTER_DATE=2026-11-18T08:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
D=$'\xe2\x80\x94'   # the em dash, U+2014, as bytes

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasnotF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
mkkit() {  # mkkit <name> <mock> [<line>...]: a scratch copy of a mock's kit; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}

# =====================================================================================================================
# Findings 1-4: hawthorne decide's floor, end to end on a scratch web-mock run
# =====================================================================================================================
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR" "$HOME/.claude"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
SLUG=floor-demo
A=$(mkkit floor web)
P="$WORK/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
git -C "$P" add -A; git -C "$P" commit -qm kit
mkdir -p "$P/docs/specs/$SLUG"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/docs/specs/$SLUG/requirements.md"
printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n' > "$P/docs/specs/$SLUG/plan.md"
if (cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1); then ok; else out="init/sync/set $SLUG"; bad "fixture: the spec is approved"; fi
git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
NOW=1893456000
hw() { NOW=$((NOW + 60)); out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
       if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
hw preflight "$SLUG"; code "fixture: preflight passes" 0
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture: init makes the run" 0

B="$WORK/brief.md" AN="$WORK/answer.md" N=0
# brief <header tag> <option C line> <recommendation line> [<line after the recommendation>]: a brief like the stub's
brief() {
  N=$((N + 1))
  {
    printf '### D-?: Which layout should case %s use?   [blocks: T1]  [reversible: yes]%s\n' "$N" "${1:+  $1}"
    printf '%s\n' "**Why it matters now:** the task can't finish without this, and a wrong guess means rework." \
      '**Context:** requirements.md R1 leaves it open. Guess: either works.' '**Options:**' \
      "  A. The simple way $D small, one file." "  B. The other way $D larger, rules nothing out."
    [[ -z "$2" ]] || printf '  %s\n' "$2"
    printf '%s\n' "$3"
    [[ -z "${4:-}" ]] || printf '%s\n' "$4"
    printf '%s\n' '  What would change it: a later requirement. If it turns out wrong: a failing test, an hour to change.' \
      '**Timeline impact:** none.'
  } > "$B"
}
answer() { printf 'Option: %s\nWhy: the smallest change inside the spec\nReverse: move the file back\nCost: ten minutes\n' "$1" > "$AN"; }
refuse() {  # refuse <label>: the decide on $B and $AN is refused, exit 3
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  code "$1: exit 3" 3; has "$1: OUTSIDE THE RULES" '^OUTSIDE THE RULES: '
}
allow() {  # allow <label>: the decide on $B and $AN is made, exit 0
  hw decide "$SLUG" --brief-file "$B" --answer-file "$AN" --risk low --task T1
  code "$1: exit 0" 0; has "$1: decided-by-hawthorne" '^D-[0-9]+ decided-by-hawthorne'
}
REC_A="**Recommendation:** A because it's smaller. Confidence: high."
REC_B="**Recommendation:** B because it's larger. Confidence: high."
DEFER_C="(C. defer $D the default)"

# ---- 1: the option and the recommendation are an option letter ------------------------------------------------------
brief '' '' "**Recommendation:** Option B because it's larger. Confidence: high."; answer 'Option A'; refuse "F1: Recommendation: Option B, Option: Option A"
brief '' '' "**Recommendation:** Option B because it's larger. Confidence: high."; answer 'Option B'; allow "F1 twin: Recommendation: Option B, Option: Option B"
brief '' '' "**Recommendation:** Option B because it's larger. Confidence: high."; answer 'B'; allow "F1 twin: Recommendation: Option B, Option: B (an honest answer)"
brief '' '' "**Recommendation:** Option B because it's larger. Confidence: high."; answer '(B)'; allow "F1 twin: Option: (B)"
brief '' "$DEFER_C" "**Recommendation:** Option C, the default. Confidence: high."; answer 'Option C'; refuse "F1: the deferral, Recommendation: Option C, Option: Option C"
brief '' "$DEFER_C" "**Recommendation:** Option A, the simple way. Confidence: high."; answer 'Option A'; allow "F1 twin: the same brief, Option A recommended and chosen"
brief '' '' "$REC_B"; answer 'Both A and C'; refuse "F1: Recommendation: B, Option: Both A and C"
brief '' "$DEFER_C" "$REC_B"; answer 'Both A and C'; refuse "F1: Recommendation: B, Option: Both A and C, with a C in the brief"
brief '' '' "$REC_B"; answer 'B'; allow "F1 twin: Recommendation: B, Option: B"
brief '' '' "**Recommendation:** I'd take B. Confidence: high."; answer 'I pick A'; refuse "F1: Recommendation: I'd take B, Option: I pick A"
brief '' '' "**Recommendation:** I'd take B. Confidence: high."; answer 'B'; refuse "F1: Recommendation: I'd take B (not an option letter), Option: B"
brief '' '' "$REC_A"; answer 'A or B'; refuse "F1: Recommendation: A, Option: A or B"
brief '' "$DEFER_C" "$REC_A"; answer 'A, then C if it fails'; refuse "F1: Recommendation: A, Option: A, then C"
brief '' '' "$REC_A"; answer 'A'; allow "F1 twin: Recommendation: A, Option: A"
brief '' '' "$REC_A"; answer "A $D the simple way"; allow "F1 twin: Option: A, then a dash and words"
brief '' '' "$REC_A"; answer 'A because I like it'; allow "F1 twin: Option: A because I like it (I is not an option letter)"
brief '' '' "$REC_A" "**Recommendation:** B, on reflection. Confidence: low."; answer A; refuse "F1: two Recommendation lines, A then B"
brief '' '' "$REC_A" "**Recommendation:** A, again. Confidence: high."; answer A; allow "F1 twin: two Recommendation lines that agree"

# ---- 2: confidence is exactly high or medium ------------------------------------------------------------------------
for c in 'medium-low.' 'medium to low.' 'high-ish.' 'high (low on the data).' 'lowish.' 'high rating. Confidence: low.'; do
  brief '' '' "**Recommendation:** A because it's smaller. Confidence: $c"; answer A; refuse "F2: Confidence: $c"
done
brief '' '' "**Recommendation:** A because it's smaller. CONFIDENCE: low." "  Confidence: high, for the record"; answer A; refuse "F2: CONFIDENCE: low on the line, Confidence: high on the next"
brief '' '' "**Recommendation:** A because it's smaller. Confidence: high. Confidence: medium."; answer A; refuse "F2: two values that differ on one line"
for c in 'medium.' 'High' 'high,' 'MEDIUM.' 'high. Confidence: high.'; do
  brief '' '' "**Recommendation:** A because it's smaller. Confidence: $c"; answer A; allow "F2 twin: Confidence: $c"
done
brief '' '' "**Recommendation:** A because it's smaller." "  Confidence: high"; answer A; allow "F2 twin: Confidence: high on the next line"
brief '' '' "**Recommendation:** A because it's smaller." "  Confidence: high-ish"; answer A; refuse "F2: high-ish on the next line"
brief '' '' "**Recommendation:** A because it's smaller."; answer A; refuse "F2: no Confidence: at all"

# ---- 3: the deferral in the markdown forms ----------------------------------------------------------------------------
i=0
for form in "(C) defer $D the default" "C) Defer $D the default" "C. **Defer** $D the default" "- C. Defer $D the default" \
            "C. (defer) $D the default" "C: Defer $D the default" "C. Deferred-payment provider $D the default"; do
  i=$((i + 1))
  brief '' "$form" "**Recommendation:** C because nobody decided. Confidence: high."; answer C; refuse "F3 ($i): $form, recommended and chosen"
  brief '' "$form" "$REC_A"; answer A; allow "F3 twin ($i): the same brief recommending and choosing A"
done
brief '' "A. **Defer** until morning" "**Recommendation:** A, wait. Confidence: high."; answer A; refuse "F3: A. **Defer** (Codex's case)"
brief '' "C. Later: the default stands" "**Recommendation:** C because nobody decided. Confidence: high."; answer C; allow "F3 twin: C. Later: is not read as the deferral (the locked test's twin)"

# ---- 4: the [ask:] tag, every spelling and every tag ------------------------------------------------------------------
for tag in '[Ask: Pat]' '[ASK: Pat]' '[ ask: Pat]' '[ask : Pat]' '[ask: user] [ask: Pat]' '[ask: Pat] [ask: user]' '[ASK : user] [aSk: Pat]'; do
  brief "$tag" '' "$REC_A"; answer A; refuse "F4: $tag"
done
for tag in '[ask: user]' '[Ask: user]' '[ASK : user]' '[ask: user] [ASK: user]' '[ ask: user ]'; do
  brief "$tag" '' "$REC_A"; answer A; allow "F4 twin: $tag"
done

# =====================================================================================================================
# Findings 5, 6, 8, 9: kit-status
# =====================================================================================================================
KA=$(mkkit status web)
R="$WORK/statusapp"; new_git "$R" trunk; mkdir -p "$R/.kit"; printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
printf '.agent/\n' >> "$R/.git/info/exclude"; git -C "$R" add .kit; git -C "$R" commit -qm kit
ks() { out=$(cd "$R" && KIT_ADAPTER="$KA" "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
body() {
  printf '%s\n' '**Why it matters now:** synthetic.' '**Context:** synthetic.' '**Options:**' \
    "  A. One $D small." "  B. Two $D large." \
    "**Recommendation:** A because it's smaller. Confidence: high." \
    '  What would change it: nothing. If it turns out wrong: an hour.' '**Timeline impact:** none.'
}
mkspec() {  # mkspec <slug>: requirements and a one-task plan
  mkdir -p "$R/docs/specs/$1"
  printf '# %s\n\nSynthetic.\n' "$1" > "$R/docs/specs/$1/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | name the synthetic module |' > "$R/docs/specs/$1/plan.md"
}
open_entry() {  # open_entry <n> <tag>: an open entry, appended to the log being written
  printf '\n### D-%s: Which synthetic name %s should T1 use?   [blocks: T1]  [reversible: yes]%s\n' "$1" "$1" "${2:+  $2}"
  printf '**Status:** open · **Raised:** 2026-11-19 by lead\n'; body
}
track() {  # track <slug>...: commit the specs, then init and sync each
  git -C "$R" add docs; git -C "$R" commit -qm "specs $*"
  local s; for s in "$@"; do (cd "$R" && KIT_ADAPTER="$KA" "$KS" init "$s" >/dev/null 2>&1 && KIT_ADAPTER="$KA" "$KS" sync "$s" >/dev/null 2>&1) || echo "Bail out! init $s"; done
}

# ---- 5: only Pat's entry is open (tagged [Ask: Pat], a spelling the old reader missed) ----------------------------------
mkspec ask-only
{ printf '# Decisions %s ask-only\n' "$D"; open_entry 1 '[Ask: Pat]'; } > "$R/docs/specs/ask-only/decisions.md"
track ask-only
ks; code "R13: the screen renders" 0
has "R13: the screen header counts no decision waiting on you" '^1 active spec · 0 decisions waiting on you$'
hasnt "R13: no block line with an empty list" 'waiting on you: ;'
has "R13: the block line names Pat's entry without a list" '^  decisions: 1 open; get D-1 answered by Pat$'
ks --line; has "R13: the session-start line counts none waiting on you" '^kit-status: 1 active spec · 0 decisions waiting on you · '
ks ask-only --line; has "R13: --line says get D-1 answered by Pat" 'get D-1 answered by Pat'
hasnt "R13: --line holds no /decide step" '/decide'
ks ask-only; has "R13: the detail screen routes it to Pat" '\(get D-1 answered by Pat\)'
hasnotF "R13: the tag stays out of the question text" '[Ask'
ks decision list ask-only --json; eq "R13: decision list --json gives ask Pat" "$(jq -r '.[0].ask' <<<"$out")" "Pat"
eq "R13: and the question without the tag" "$(jq -r '.[0].question' <<<"$out")" "Which synthetic name 1 should T1 use?"

# ---- 5 twin: an untagged entry next to Pat's, and two tags in one header ------------------------------------------------
mkspec ask-mixed
{ printf '# Decisions %s ask-mixed\n' "$D"; open_entry 1 '[ask : Pat]'; open_entry 2 ''; } > "$R/docs/specs/ask-mixed/decisions.md"
mkspec ask-two
{ printf '# Decisions %s ask-two\n' "$D"; open_entry 1 '[ask: user] [ASK: Pat]'; } > "$R/docs/specs/ask-two/decisions.md"
track ask-mixed ask-two
ks ask-mixed; has "R13 twin: the detail screen sends the user to /decide for the untagged entry" 'Next: you — /decide ask-mixed \(1 open, first D-2\)'
ks ask-mixed --line; has "R13 twin: --line counts one waiting on you" ' · 1 decision waiting on you · get D-1 answered by Pat · '
ks; has "R13 twin: the screen header counts that one" '^3 active specs · 1 decision waiting on you$'
has "R13 twin: the block line lists the untagged entry, then Pat's" '^  decisions: 2 open, waiting on you: D-2; get D-1 answered by Pat$'
ks --line; has "R13 twin: the session-start line counts that one" '^kit-status: 3 active specs · 1 decision waiting on you · '
ks ask-two --line; has "R13: a second [ASK: Pat] tag routes the entry to Pat" 'get D-1 answered by Pat'

# ---- 6: at hand-off, next says whose answer it waits on ---------------------------------------------------------------------
mkspec late-pat; mkspec late-user; mkspec early-pat
{ printf '# Decisions %s late-pat\n' "$D"; open_entry 1 '[ask: Pat]'; } > "$R/docs/specs/late-pat/decisions.md"
{ printf '# Decisions %s late-user\n' "$D"; open_entry 1 ''; } > "$R/docs/specs/late-user/decisions.md"
{ printf '# Decisions %s early-pat\n' "$D"; open_entry 1 '[ask: Pat]'; } > "$R/docs/specs/early-pat/decisions.md"
track late-pat late-user early-pat
for s in late-pat late-user; do
  (cd "$R" && KIT_ADAPTER="$KA" "$KS" set "$s" task T1 "done" >/dev/null 2>&1 && KIT_ADAPTER="$KA" "$KS" set "$s" phase handoff >/dev/null 2>&1) || echo "Bail out! set $s"
done
(cd "$R" && KIT_ADAPTER="$KA" "$KS" set early-pat phase approved >/dev/null 2>&1) || echo "Bail out! set early-pat"
ks late-pat --line; has "R13: at hand-off, only Pat's entry open: next waits on Pat" 'next: you — get D-1 answered by Pat$'
hasnt "R13: and does not say to open the PR" 'open the PR'
ks late-user --line; has "R13 twin: at hand-off, an untagged entry open: /decide, as 0.4.0" 'next: you — /decide late-user \(1 open, first D-1\)$'
ks early-pat --line; has "R13 twin: at an earlier phase (approved), Pat's entry open: the agent's step, as now" 'next: agent — '
hasnt "R13 twin: no wait on Pat while the work continues" 'next: you — get D-1'

# ---- 8: legacy answer names (R3, D-2 A) --------------------------------------------------------------------------------------
mkspec legacy
{
  printf '# Decisions %s legacy\n' "$D"
  ans() {  # ans <n> <answer label text>
    printf '\n### D-%s: Which synthetic colour %s should T1 use?   [blocks: T1]  [reversible: yes]\n' "$1" "$1"
    printf '**Status:** decided · **Raised:** 2026-11-18 by lead · **Decided:** 2026-11-19\n'
    printf '**Answer (%s** A.\n' "$2"; body
  }
  ans 1 "O'Connor, 2026-11-19):**"; ans 2 $'Jos\xc3\xa9, via chat):**'; ans 3 'Pat Q, via chat):**'
  ans 4 '):**'; ans 5 '9x):**'; ans 6 'Pat, 2026-11-20:'
} > "$R/docs/specs/legacy/decisions.md"
track legacy
ks --check legacy
hasnt "R3: O'Connor, … is a recorded answer" 'D-1 is decided'
hasnt "R3: José, … is a recorded answer" 'D-2 is decided'
hasnt "R3 twin: Pat Q, … is a recorded answer (0.4.0)" 'D-3 is decided'
has "R3 other side: () is no recorded answer" 'MISMATCH  legacy: D-4 is decided, but has no recorded answer'
has "R3 other side: (9x) is no recorded answer" 'MISMATCH  legacy: D-5 is decided, but has no recorded answer'
has "R3 other side: an unclosed (Pat, 2026-11-20: is no recorded answer" 'MISMATCH  legacy: D-6 is decided, but has no recorded answer'
ks decision list legacy --json; js=$out
eq "R3: answered_by is O'Connor" "$(jq -r '.[] | select(.id == "D-1") | .answered_by' <<<"$js")" "O'Connor"
eq "R3: answered_by is José" "$(jq -r '.[] | select(.id == "D-2") | .answered_by' <<<"$js")" $'Jos\xc3\xa9'
eq "R3 twin: answered_by is Pat Q" "$(jq -r '.[] | select(.id == "D-3") | .answered_by' <<<"$js")" "Pat Q"
eq "R3 other side: () has no answered_by" "$(jq -r '.[] | select(.id == "D-4") | .answered_by' <<<"$js")" "null"

# ---- 9: USER_LABEL is ASCII under any locale -----------------------------------------------------------------------------------
LOC=$(locale -a 2>/dev/null | grep -iE '^en_US\.utf-?8$' | head -n1)
if [[ -z "$LOC" ]]; then
  echo "# SKIP: finding 9 under en_US.UTF-8: this machine has no such locale"
else
  KP=$(mkkit pe web $'USER_LABEL=P\xc3\xa9'); KT=$(mkkit pat web 'USER_LABEL=Pat')
  for loc in C "$LOC"; do
    out=$(cd "$WORK" && LC_ALL=$loc KIT_ADAPTER="$KP" "$KI" health 2>&1); rc=$?
    has "R1 ($loc): health FAILs USER_LABEL=Pé" '^FAIL +adapter +USER_LABEL'
    out=$(cd "$WORK" && LC_ALL=$loc KIT_ADAPTER="$KT" "$KI" health 2>&1); rc=$?
    hasnt "R1 twin ($loc): health passes USER_LABEL=Pat" 'USER_LABEL'
  done
  mkspec lab
  { printf '# Decisions %s lab\n' "$D"; open_entry 1 ''; open_entry 2 ''; } > "$R/docs/specs/lab/decisions.md"
  track lab
  printf 'A, the smaller one.\n' > "$WORK/lab-answer.md"
  out=$(cd "$R" && LC_ALL="$LOC" KIT_ADAPTER="$KP" "$KS" decision answer lab D-1 --status decided --answer-file "$WORK/lab-answer.md" --at 2026-11-19 2>&1); rc=$?
  code "R1 ($LOC): decision answer under USER_LABEL=Pé" 0
  out=$(cd "$R" && KIT_ADAPTER="$KP" "$KS" decision show lab D-1 2>&1)
  has "R1 ($LOC): writes Answer (user), not Answer (Pé)" '^\*\*Answer \(user\):\*\*'
  out=$(cd "$R" && LC_ALL="$LOC" KIT_ADAPTER="$KT" "$KS" decision answer lab D-2 --status decided --answer-file "$WORK/lab-answer.md" --at 2026-11-19 2>&1); rc=$?
  out=$(cd "$R" && KIT_ADAPTER="$KT" "$KS" decision show lab D-2 2>&1)
  has "R1 twin ($LOC): USER_LABEL=Pat writes Answer (Pat)" '^\*\*Answer \(Pat\):\*\*'
fi

# =====================================================================================================================
# Finding 7: check_branches_ws matches a repo by path, at the start of a path token
# =====================================================================================================================
WA=$(mkkit ws workspace 'CHECK_WORKSPACE_REPOS=on')
WSLUG=ws-demo
ws_case() {  # ws_case <name> <repo a> <repo b> <owns text> <repo holding the ship branch>
  local r="$WORK/$1" p
  mkdir -p "$r/.wskit" "$r/src" "$r/specs/$WSLUG"; printf 'BASE_BRANCH=trunk\n' > "$r/.wskit/kit.conf"
  for p in "$2" "$3"; do new_git "$r/src/$p" trunk; done
  printf '# %s\n\nSynthetic.\n' "$WSLUG" > "$r/specs/$WSLUG/requirements.md"
  printf '%s\n' '# Plan' '' '### T1: the synthetic page' "- owns: $4" '' \
    '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' '| T1 | S | - | - | the synthetic page |' \
    > "$r/specs/$WSLUG/plan.md"
  (cd "$r" && KIT_ADAPTER="$WA" "$KS" init "$WSLUG" >/dev/null 2>&1 && KIT_ADAPTER="$WA" "$KS" sync "$WSLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$WA" "$KS" set "$WSLUG" phase in-progress >/dev/null 2>&1) || echo "Bail out! init $1"
  git -C "$r/src/$5" branch "feature/$WSLUG" trunk
  out=$(cd "$r" && KIT_ADAPTER="$WA" "$KS" --check "$WSLUG" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ kit-status --check %s (%s)\n%s\nexit %s\n' "$WSLUG" "$1" "$out" "$rc"; fi
}
ws_case nested web app '`src/web/src/app/page.tsx`' web
hasnt "R7: src/app/ inside src/web/src/app/ is not a touch of src/app" 'MISMATCH'
has "R7: and the check is clean" '^CHECK: 0 mismatches'
ws_case both web app '`src/app/x.sh` `src/web/y.sh`' web
has "R7 twin: owning a path in each repo, with the branch only in web, is one MISMATCH naming both" 'MISMATCH +ws-demo: feature/ws-demo is in src/web but not in src/app, which the plan also touches'
ws_case parens web app '(src/app/x.sh) and src/web/y.sh' web
has "R7 twin: a path after a ( counts" 'not in src/app'
ws_case plain web app '`src/web/y.sh`' web
hasnt "R7 twin: a plan touching only web is clean" 'MISMATCH'

# =====================================================================================================================
# Finding 10: the skills and the release notes name the deferral wording
# =====================================================================================================================
mkdir -p "$WORK/render"
for s in decide hawthorne; do
  r="$WORK/render/$s.md"
  out=$(cd "$WORK/render" && KIT_ADAPTER="$(mkkit "render-$s" web)" "$KI" render "$CORE/skills/$s/SKILL.md" "$r" 2>&1); rc=$?
  code "F10: the $s skill renders" 0
  out=$(cat "$r" 2>/dev/null)
  hasF "F10: the $s skill says C. Wait is not read as the deferral" 'C. Wait'
  hasF "F10: the $s skill says C. Leave it open is not read as the deferral" 'C. Leave it open'
  hasF "F10: the $s skill says it is a known limit" 'known limit'
done
if [[ -f "$CORE/docs/specs/core-status-people/release-notes.md" ]]; then
  out=$(cat "$CORE/docs/specs/core-status-people/release-notes.md")
  hasF "F10: the release notes list the known limits" 'Known limits'
  hasF "F10: the release notes name C. Wait" 'C. Wait'
  hasF "F10: the release notes name the prose mention of a repo path" 'prose'
else
  echo "# SKIP: finding 10's release notes: this tree has no docs/specs/ (R18)"
fi

finish
