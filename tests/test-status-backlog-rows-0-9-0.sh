#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# kit-status and the backlog (core-0-9-0-fixes T5: B-67, B-73), on a scratch copy of each mock's kit (mocks/web: one
# repo, docs/specs; mocks/workspace: specs at a workspace root):
#   R20: an entry with neither a kind nor a status gives both lines in one --check; one of the two missing gives only its
#        own line; swapped lines stay one problem; `backlog list --json` keeps its eleven fields.
#   R21: a ready task whose tasks.md row ends in (B-<n>), with that entry open or specced, leaves the start list. With
#        nothing else to do, the next action is `<slug>: N rows in the backlog`, and names the first specced one. Every
#        screen says the same, for a spec with no plan, one mapped by the tasks.md column and one matched by task id.
#   R22: rows with no tag, or whose entry is done, dropped, merged or not there, change nothing; nor does a missing or
#        unreadable backlog; --check and the counts never move. The expected texts are literal, as 0.8.3 prints them.
#   The backlog may pass 128 KiB, and one run parses it once, however many specs there are.
# Not pinned, because the spec leaves it open: which line wins when backlog rows are the only ready ones and another
# task is in progress or blocked (only that no backlog row is offered), and a tag followed by a space or a full stop.
# Synthetic data only; no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C.UTF-8 KIT_STATUS_NOW=2026-12-09T09:00:00Z GIT_CEILING_DIRECTORIES="$WORK"
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_APPROVED HAWTHORNE_NOW MOAB_NOW
unset KIT_ADAPTER CORE_HOME GIT_DIR GIT_WORK_TREE VERIFY_STAMP VERIFY_STAMP_TRUSTED VERIFY_CMD VERIFY_FAST_MODE
unset AGENT_ISOLATION SPECS_TRACKED CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE IDENTIFIER_PATTERNS FORECAST_WORKDAYS
KS="$CORE/bin/kit-status"
JQ=$(command -v jq) || { echo "Bail out! jq is needed" >&2; exit 2; }
M="" ROOT="" SPECS="" BL="" SHIP="" O="" A="" P="" mm=""

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n(%s) $ kit-status %s\n%s\nexit %s\n' "$M" "$*" "$out" "$rc"; fi; return 0; }
must() { ks "$@"; (( rc == 0 )) || { printf 'Bail out! kit-status %s: %s\n' "$*" "$out" >&2; exit 2; }; }

setup() {  # setup <mock>: a scratch copy of the mock's kit, and a kit-enabled repo (web) or workspace at $WORK/<mock>
  M=$1; ROOT="$WORK/$1"
  mkdir -p "$WORK/kits/$1"
  cp -R "$CORE/tests/mocks/$1/kit" "$WORK/kits/$1/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  export KIT_ADAPTER="$WORK/kits/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; SPECS=docs/specs SHIP=mw-ship
         printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; new_git "$ROOT/src/pkga"; SPECS=specs SHIP=ws-ship
         printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf" ;;
  esac
  mkdir -p "$ROOT/$SPECS"; BL="$ROOT/$SPECS/backlog.md"
}

# ---- Fixtures --------------------------------------------------------------------------------------------------------
raw() {  # raw <line>...: a backlog of one entry, B-1, whose lines after the heading are these
  { printf '# Backlog\n\n### B-1: Synthetic entry\n'; printf '%s\n' "$@"; printf '\nBody\n'; } > "$BL"
}
backlog() {  # backlog <n>|<status>...: well-formed entries
  local e
  { printf '# Backlog\n'
    for e in "$@"; do
      printf '\n### B-%s: Synthetic entry %s\n- **Kind:** idea · **Size:** S · **Target:** none\n' "${e%%|*}" "${e%%|*}"
      printf -- '- **Status:** %s · **Filed:** 2026-12-09 by lead\n- **Source:** none\n- **Revisit when:** none\n\nBody\n' "${e#*|}"
    done; } > "$BL"
}
rows() {  # rows <slug> <row>...: its tasks.md; a row is "[ ] C-1 text"
  local s=$1; shift
  { printf '# Tasks\n\n'; printf -- '- %s\n' "$@"; } > "$ROOT/$SPECS/$s/tasks.md"
}
newspec() {  # newspec <slug> [<Task index header> <row>...]: in progress, with a plan when rows are given
  local s=$1 d="$ROOT/$SPECS/$1"; shift
  mkdir -p "$d"; printf '# %s\n\nSynthetic.\n' "$s" > "$d/requirements.md"
  if (( $# )); then
    { printf '# Plan\n\n## Task index\n%s\n' "$1"; printf '|---|---|---|---|---|---|\n' | cut -c "1-$(( 1 + 4 * ($(tr -cd '|' <<<"$1" | wc -c) - 1) ))"
      shift; printf '%s\n' "$@"; } > "$d/plan.md"
  fi
  must init "$s"; must sync "$s"; must set "$s" phase in-progress
}

# ---- Readers ---------------------------------------------------------------------------------------------------------
act() {  # act <slug>: the view's next action in $O (owner), $A (action) and $P (the plain text the report prints)
  local j; O="" A="" P=""
  ks "$1" --json
  j=$("$JQ" -r '.next | .owner, .action, .plain' <<<"$out" 2>/dev/null) || j=""
  { IFS= read -r O; IFS= read -r A; IFS= read -r P; } <<<"$j"
  out="$O — $A"$'\n'"plain: $P"
}
is() {  # is <name> <slug> <owner> <action>: exactly this next action
  act "$2"; eq "$M: $1" "$O — $A" "$3 — $4"
}
never() {  # never <name> <slug> <word>...: neither the action nor the plain text offers a row holding one of the words
  local n=$1 s=$2 w hit=""; shift 2
  act "$s"
  [[ -n "$A" && -n "$P" ]] || hit="no action"
  for w in "$@"; do [[ "$P" == *"$w"* ]] && hit="$w in the plain text"; done
  [[ "$A" != *"(start "* ]] || hit="a start list"
  if [[ -z "$hit" ]]; then ok; else bad "$M: $n ($hit)"; fi
}
agree() {  # agree <name> <slug> <owner> <action>: --json, --line, the detail and the all-specs screen all say it
  local want="$3 — $4" got
  is "$1: --json" "$2" "$3" "$4"
  ks "$2" --line; eq "$M: $1: --line" "${out##* · next: }" "$want"
  ks "$2"; got=$(grep '^Next: ' <<<"$out"); eq "$M: $1: the detail" "$got" "Next: $want"
  ks; got=$(awk -v s="$2" '$1 == s && /^[^ ]/ { on = 1; next } /^[^ ]/ { on = 0 } on && /^  next: / { print }' <<<"$out")
  eq "$M: $1: the screen" "$got" "  next: $want"
}
check() { ks --check; mm=$(grep -E '^MISMATCH +backlog:' <<<"$out"); }
NOKIND='MISMATCH  backlog: B-1: no kind line (it must be the first line after the heading)'
NOSTATUS='MISMATCH  backlog: B-1: no status line (it must be the second line after the heading)'

r20() {
  local both="$NOKIND"$'\n'"$NOSTATUS" src='- **Source:** none' rev='- **Revisit when:** none'
  local k='- **Kind:** idea · **Size:** S · **Target:** none' k0='- **Kind:**  · **Size:** S · **Target:** none'
  local s='- **Status:** open · **Filed:** 2026-12-09' s0='- **Status:**  · **Filed:** 2026-12-09'

  raw "$k0" "$src" "$rev"; check
  eq "$M: R20: an empty kind and no status line give both lines" "$mm" "$both"
  code "$M: R20: and --check exits 1" 1
  raw "$src" "$rev"; check
  eq "$M: R20: no kind line and no status line give both lines" "$mm" "$both"
  raw "$k0" "$s0" "$src" "$rev"; check
  eq "$M: R20: an empty kind and an empty status give both lines" "$mm" "$both"
  raw; check
  eq "$M: R20: an entry with only a body gives both lines" "$mm" "$both"

  raw "$k0" "$s" "$src" "$rev"; check
  eq "$M: R20: an empty kind with a valid status is only the kind" "$mm" "$NOKIND"
  raw "$k" "$src" "$rev"; check
  eq "$M: R20: a valid kind with no status line is only the status" "$mm" "$NOSTATUS"
  raw "$k" "$s0" "$src" "$rev"; check
  eq "$M: R20: a valid kind with an empty status is only the status" "$mm" "$NOSTATUS"
  raw "$s" "$k" "$src" "$rev"; check
  eq "$M: R20: swapped kind and status lines are still one problem" "$mm" "$NOKIND"
  raw "$k" "$s" "$src" "$rev"; check
  eq "$M: R20: a good entry gives no line" "$mm" ""
  ks backlog list --status all --json
  eq "$M: R20: list --json keeps its eleven fields" "$("$JQ" -c '.[0] | keys_unsorted' <<<"$out" 2>/dev/null)" \
    '["id","num","title","kind","status","filed","by","source","target","size","revisit"]'
}

r21_road() {  # a spec with no plan: tasks.md's boxes are its tasks
  local four=('[ ] C-1 Alpha widget (B-1)' '[ ] C-2 Bravo widget (B-2)' '[ ] C-3 Charlie widget (B-3)' '[ ] C-4 Delta widget')
  newspec road
  rows road "${four[@]}"
  backlog '1|open' '2|specced core-x' '3|done core 0.8.0'
  ks --line
  eq "$M: R21: the session-start line leaves the backlog rows out" "${out##* · }" "road next: agent — /$SHIP road (start C-3, C-4)"
  agree "R21: no plan, two rows left to start" road agent "/$SHIP road (start C-3, C-4)"
  eq "$M: R21: the plain text goes on with the first row left" "$(act road; echo "$P")" "Continue with C-3 Charlie widget (B-3)."

  rows road "${four[@]:0:2}" '[x] C-3 Charlie widget (B-3)' '[x] C-4 Delta widget'
  agree "R21: no plan, only backlog rows" road agent 'road: 2 rows in the backlog; next: B-2 specced in core-x'
  never "R21: the plain text offers no backlog row" road Alpha Bravo
  ks --report --no-record
  code "$M: R21: the report prints" 0
  hasntF "$M: R21: the report offers no backlog row (C-1)" Alpha
  hasntF "$M: R21: the report offers no backlog row (C-2)" Bravo
  hasF "$M: R21: the report still has the spec's next step" '- road: '

  backlog '1|open' '2|done core 0.9.0'
  rows road '[ ] C-1 Alpha widget (B-1)' '[x] C-2 Bravo widget (B-2)'
  agree "R21: one open row keeps the word rows" road agent 'road: 1 rows in the backlog'
  backlog '1|open' '2|open'
  rows road "${four[@]:0:2}"
  is "R21: open rows alone name no next" road agent 'road: 2 rows in the backlog'
  backlog '1|open' '2|specced core-x' '5|specced core-y'
  rows road "${four[0]}" '[ ] C-5 Echo widget (B-5)' "${four[1]}"
  is "R21: the first specced row in the spec's order is next" road agent 'road: 3 rows in the backlog; next: B-5 specced in core-y'
  rows road '[ ] Foxtrot widget with no key (B-1)' '[ ] Golf widget with no key'
  is "R21: a row with no key is read too" road agent "/$SHIP road (start box2)"
}

r21_tags() {  # which rows carry a tag: only one ending in (B-<n>) whose entry is open or specced
  backlog '1|open' '2|specced core-x' '3|done core 0.8.0' '4|dropped: not worth it' '6|merged into B-1' '12|open'
  rows road '[ ] C-1 Alpha (B-1)' '[ ] C-2 a tag (B-1) inside the sentence' '[ ] C-3 not in the file (B-999)' \
    '[ ] C-4 dropped (B-4)' '[ ] C-5 done (B-3)' '[ ] C-6 merged (B-6)' '[ ] C-7 open first, done last (B-1) (B-3)' \
    '[ ] C-8 done first, open last (B-3) (B-1)' '[ ] C-9 two ids in one pair (B-1, B-2)' '[ ] C-10 no brackets B-1' \
    '[ ] C-11 another id (B-12)' '[ ] C-12 a decision (D-1)'
  is "R21, R22: only rows ending in an open or specced tag leave the list" road agent \
    "/$SHIP road (start C-2, C-3, C-4, C-5, C-6, C-7, C-9, C-10, C-12)"
}

H6='| id | size | deps | milestones | goal | tasks.md |' H5='| id | size | deps | milestones | goal |'
r21_plan() {
  local wait='waiting on the synthetic vendor' d
  backlog '1|open' '2|specced core-x' '3|done core 0.8.0'

  # Mapped by the tasks.md column, whose ids aren't the boxes' keys.
  newspec built "$H6" '| T1 | S | - | - | Alpha goal | C-1 |' '| T2 | S | - | - | Bravo goal | C-2 |' \
    '| T3 | S | - | - | Charlie goal | C-3 |' '| T4 | S | - | - | Delta goal | C-4 |'
  rows built '[ ] C-1 alpha row (B-1)' '[ ] C-2 bravo row (B-2)' '[ ] C-3 charlie row (B-3)' '[ ] C-4 delta row'
  agree "R21: a mapped plan, two tasks left to start" built agent "/$SHIP built (start T3, T4)"
  rows built '[ ] C-1 alpha row (B-1)' '[ ] C-2 bravo row (B-2)' '[x] C-3 charlie row (B-3)' '[x] C-4 delta row'
  agree "R21: a mapped plan, only backlog rows" built agent 'built: 2 rows in the backlog; next: B-2 specced in core-x'
  never "R21: a mapped plan's plain text offers no backlog row" built Alpha Bravo alpha bravo

  # Matched by task id; T2 has no box, so its goal's tag counts, and it waits on T1, so it isn't ready yet.
  newspec byid "$H5" '| T1 | S | - | - | Alpha goal | ' '| T2 | S | T1 | - | Bravo goal (B-2) |' '| T4 | S | - | - | Delta goal |'
  rows byid '[ ] T1 alpha row (B-1)' '[ ] T4 delta row'
  is "R21: a plan matched by id" byid agent "/$SHIP byid (start T4)"
  must set byid task T4 'done'
  is "R21: a waiting row counts, and may be the next" byid agent 'byid: 2 rows in the backlog; next: B-2 specced in core-x'

  # Something else is under way while every ready task is a backlog row: which line wins is open.
  must set byid task T4 reset; must set byid task T4 start
  never "R21: a task in progress, only backlog rows ready" byid Alpha Bravo alpha
  must set byid task T4 block --reason "$wait"
  never "R21: a task blocked, only backlog rows ready" byid Alpha Bravo alpha

  # A backlog row that isn't ready leaves the other branches as they were.
  must set byid task T4 'done'; must set byid task T1 start
  is "R22: a backlog row in progress is still finished" byid agent 'finish T1'
  must set byid task T1 block --reason "$wait"
  is "R22: a blocked backlog row still needs unblocking" byid you "unblock T1: $wait"
  must set byid task T4 reset
  is "R22: a blocked backlog row beside a ready task" byid agent "/$SHIP byid (start T4)"
  must set byid task T1 reset
  d="$ROOT/$SPECS/byid/decisions.md"
  printf '# Decisions\n\n### D-1: Which synthetic colour?  [blocks: T1]  [reversible: yes]\n**Status:** open · **Raised:** 2026-12-09 by lead\n' > "$d"
  is "R22: a decision on a backlog row still comes first" byid you '/decide byid (1 open, first D-1)'
  must set byid task T4 'done'
  printf '# Decisions\n\n### D-1: Which synthetic colour?  [blocks: T1]  [reversible: yes]  [ask: Pat]\n**Status:** open · **Raised:** 2026-12-09 by lead\n' > "$d"
  is "R22: a backlog row waiting on another's answer is still blocked" byid you 'unblock T1: waiting on a decision'
  rm -f "$d"
  must set byid task T4 reset  # a finished task would move the forecast note r22 pins
}

COUNTS='.counts | "\(.total) \(.done) \(.in_progress) \(.blocked) \(.pending) \(.external) \(.unmatched_ticked)"'
r22() {
  local tagged with
  # A spec with no tag: every screen, literally.
  newspec clean "$H5" '| T1 | S | - | - | First goal |' '| T2 | M | T1 | - | Second goal |' '| T3 | S | - | - | Third goal |'
  rows clean '[x] T1 first row' '[ ] T2 second row' '[ ] T3 third row' '[x] T9 no such task'
  backlog '1|open' '2|specced core-x'
  ks clean --line
  eq "$M: R22: an untagged spec's --line" "$out" "clean: tasks in progress · 1/3 tasks · next: agent — /$SHIP clean (start T2, T3)"
  ks clean
  eq "$M: R22: an untagged spec's detail" "$out" "$(detail_text)"
  ks clean --json
  eq "$M: R22: an untagged spec's counts" "$("$JQ" -r "$COUNTS" <<<"$out")" '3 1 0 0 2 1 1'
  eq "$M: R22: an untagged spec's plain text" "$("$JQ" -r .next.plain <<<"$out")" 'Continue with Second goal.'
  ks --check clean
  eq "$M: R22: an untagged spec's --check" "$out" "$(check_text)"

  # The same tagged rows beside a full, a missing and an unreadable backlog.
  rows road '[ ] C-1 Alpha widget (B-1)' '[ ] C-2 Bravo widget (B-2)' '[x] C-3 Charlie widget'
  tagged="road: tasks in progress · 1/3 tasks · next: agent — /$SHIP road (start C-1, C-2)"
  ks --check road; with=$out
  ks road --json; eq "$M: R22: backlog rows still count as pending" "$("$JQ" -r "$COUNTS" <<<"$out")" '3 1 0 0 2 1 0'
  rm -f "$BL"
  ks --check road; eq "$M: R22: --check of a tagged spec is the same without a backlog" "$with" "$out"
  hasF "$M: R22: that --check ran to its summary" ' (1 spec)'
  ks road --line; eq "$M: R22: a missing backlog leaves the line as it was" "$out" "$tagged"
  eq "$M: R22: and the plain text" "$(act road; echo "$P")" 'Continue with C-1 Alpha widget (B-1).'
  backlog '1|open' '2|specced core-x'; chmod 000 "$BL"
  if [[ -r "$BL" ]]; then echo "# not run: an unreadable backlog (this user reads any file)"
  else
    ks road --line; eq "$M: R22: an unreadable backlog leaves the line as it was, with nothing on stderr" "$out" "$tagged"
    code "$M: R22: and exits 0" 0
  fi
  chmod 644 "$BL"
  printf '# Backlog\n\n\377\376 not entries\n' > "$BL"
  ks road --line; eq "$M: R22: a backlog with no entries leaves the line as it was" "$out" "$tagged"
}
detail_text() {
  local rv ev
  ks clean --json; rv=$("$JQ" -r .review.path <<<"$out"); ev=$("$JQ" -r .evidence.path <<<"$out")
  cat <<EOF
clean — clean
Phase: tasks in progress    Progress: 1/3 tasks    Last activity: today
Next: agent — /$SHIP clean (start T2, T3)

Tasks, in DAG order:
  done     T1  S  First goal  [ticked in tasks.md]
  pending  T2  M  Second goal  after T1
  pending  T3  S  Third goal
  note: 1 ticked box in tasks.md match no plan task
Critical path: T2 (2 points left)

Milestones:
  none set
  forecast basis: no forecast: only 0 tasks finished over 0 days in the last 28 days; it takes 5 over 3

Decisions:
  none

Files:
  review: $rv (not written yet)
  evidence: $ev (not written yet)
EOF
}
check_text() {
  case "$M" in
    web) printf '%s\n' "note      clean: T1 is ticked in tasks.md but 'pending' here: counted as done outside the pipeline" \
           'note      clean: 1 ticked box(es) in tasks.md match no plan task' \
           'note      repo: no passing mock-verify run in this checkout yet' 'CHECK: 0 mismatches, 3 notes (1 spec)' ;;
    workspace) printf '%s\n' 'note      repo: git checks not run in multi-repo-workspace mode: task commits, branches and merges are for you to confirm' \
           'CHECK: 0 mismatches, 1 note (1 spec)' ;;
  esac
}

big() {  # a backlog, and its statuses alone, past the 128 KiB one argument may hold; and one parse a run
  local i pad n; pad=$(printf 'x%.0s' {1..250})
  local -a es=('1|open' '2|specced core-x')
  for (( i = 3; i <= 700; i++ )); do es+=("$i|dropped: $pad"); done
  backlog "${es[@]}"
  rows road '[ ] C-1 Alpha widget (B-1)' '[ ] C-2 Bravo widget (B-2)' '[ ] C-3 Charlie widget (B-700)'
  is "a big backlog is read" road agent "/$SHIP road (start C-3)"
  rows road '[ ] C-1 Alpha widget (B-1)' '[ ] C-2 Bravo widget (B-2)'
  ks road --line
  eq "$M: a big backlog gives the backlog line" "$out" \
    'road: tasks in progress · 0/2 tasks · next: agent — road: 2 rows in the backlog; next: B-2 specced in core-x'

  # bl_parse is the one reader, and its program is the only jq call holding the entry heading.
  mkdir -p "$WORK/count"; : > "$WORK/parses"
  printf '#!/usr/bin/env bash\ncase "$*" in *"### B-"*) echo x >> "%s" ;; esac\nexec "%s" "$@"\n' "$WORK/parses" "$JQ" > "$WORK/count/jq"
  chmod +x "$WORK/count/jq"
  out=$(cd "$ROOT" && PATH="$WORK/count:$PATH" "$KS" 2>&1); rc=$?
  code "$M: the all-specs screen prints" 0
  n=$(grep -c '^  next: ' <<<"$out")
  eq "$M: the screen shows all four specs" "$n" 4
  eq "$M: one run parses the backlog once for all of them" "$(grep -c x "$WORK/parses")" 1
}

cases() { setup "$1"; r20; r21_road; r21_tags; r21_plan; r22; big; }
cases web
cases workspace

finish
