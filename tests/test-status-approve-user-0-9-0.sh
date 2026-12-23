#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq and regexes
# Spec approval is the user's (core-0-9-0-notify T1: R1-R5, D-2 A; design.md FB-5). On a scratch repo for each mock
# (mocks/web, one repo; mocks/workspace, specs at a workspace root), with specs that have a ## Task index in plan.md:
#   1. R1: with CLAUDECODE set (1, and 0 too), `set <slug> phase approved` exits 2, names the user's command
#      `kit-status mark <slug> approved`, and leaves the status file byte-identical. Control: CLAUDECODE empty is unset.
#   2. R2: from drafting with CLAUDECODE set, planned, in-progress, review, verified and handoff are refused the same
#      way (the refused planned imports no tasks); drafting passes; a human target keeps today's message. From
#      approved, planned passes (the planner's step), and from planned, approved is still refused.
#   3. R3: `mark <slug> approved` from drafting or approved sets approved and appends {at, by: "mark", what: "phase",
#      to: "approved"} every time, with and without --at, with CLAUDECODE set or not. From planned onward, and from
#      every human phase, it exits 2 with `<slug> is already <phase>; to correct it: kit-status mark <slug> phase
#      <phase you want>` and writes nothing. mark's usage and unknown-word messages list approved.
#   4. R4 [PROPERTY]: with CLAUDECODE unset, every (start, target) pair over the phases read from lib/status: exit and
#      resulting phase equal 0.8.3's table (a human target refused, a human start refused, anything else set), and a
#      refusal writes nothing. Exhaustive, so it needs no seed; fails when fewer than 100 pairs ran.
#   5. R1/R2 [PROPERTY]: the same pairs with CLAUDECODE set to a value drawn with a fixed, printed seed: the human
#      checks keep their messages, approved and any step out of drafting get the user's message, the rest is set.
#   6. R5: a drafting spec with requirements.md, design.md and tasks.md: the next action is `read the spec and approve
#      it (then: kit-status mark <slug> approved)`, the user's, plain text unchanged; --line and the detail show it.
#   7. --help lists `mark <slug> approved|pr-open|merged|closed [--at <date>]` in place of the old line, and stays the
#      whole header comment AGENTS.md's range prints (its length found from the file, never a literal).
# All but 4 (0.8.3's behaviour, green before and after) and the controls fail until T1 lands. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW NOTIFY_ACTIONS
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
# Set-ups write under an earlier clock, so any write by the command under test changes .updated, and bytes.
_TA_EARLY=2026-12-01T09:00:00Z
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS=""
_TA_SEED=9017

# The phases, read from the code rather than restated, so a new phase joins the property.
_ta_line=$(grep -hE '^PHASES=\(' "$CORE/lib/status/store.sh" "$CORE/lib/status/write.sh") \
  || { echo "Bail out! can't read PHASES from lib/status" >&2; exit 2; }
_ta_line=${_ta_line#PHASES=(}; _ta_line=${_ta_line%)*}
read -ra _ta_phases <<<"$_ta_line"
_ta_line=$(grep -hE '^HUMAN_PHASES=' "$CORE/lib/status/store.sh" "$CORE/lib/status/write.sh") \
  || { echo "Bail out! can't read HUMAN_PHASES from lib/status" >&2; exit 2; }
_ta_line=${_ta_line#HUMAN_PHASES=\"}; _ta_line=${_ta_line%\"*}
read -ra _ta_human <<<"$_ta_line"
(( ${#_ta_phases[@]} >= 10 && ${#_ta_human[@]} >= 4 )) \
  || { echo "Bail out! read ${#_ta_phases[@]} phases and ${#_ta_human[@]} human ones" >&2; exit 2; }
_ta_is_human() { [[ " ${_ta_human[*]} " == *" $1 "* ]]; }

setup() {  # setup <mock> <dir>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>, and cd there
  M=$1
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  ROOT="$WORK/$2"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  cd "$ROOT" || exit 2
}
_ta_put() {  # _ta_put <slug> <file> <lines...>: write a spec file
  mkdir -p "$SPECS/$1"
  printf '%s\n' "${@:3}" > "$SPECS/$1/$2"
}
_TA_REQS=('# Requirements for the gadget' '' 'Synthetic.')
_TA_DESIGN=('# Design' '' 'Synthetic design.')
_TA_TASKS=('# Tasks' '' '- [ ] 1. build the gadget' '- [ ] 2. test the gadget')
_TA_PLAN=('# Plan' '' 'Synthetic.' '' '## Task index' '' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|'
          '| T1 | S | - | - | build the gadget |' '| T2 | M | T1 | - | test the gadget |')
_ta_spec() {  # _ta_spec <slug> [noplan]: a drafting spec with all three files (and plan.md), tracked under the early clock
  _ta_put "$1" requirements.md "${_TA_REQS[@]}"; _ta_put "$1" design.md "${_TA_DESIGN[@]}"
  _ta_put "$1" tasks.md "${_TA_TASKS[@]}"
  [[ "${2:-}" == noplan ]] || _ta_put "$1" plan.md "${_TA_PLAN[@]}"
  run env KIT_STATUS_NOW="$_TA_EARLY" "$KS" init "$1"; code "$M: init $1" 0
}
_ta_sf() { printf '%s/.agent/status/%s.json' "$ROOT" "$1"; }
_ta_jq() {  # _ta_jq <slug> <expr>: a compact value from the status file, or (no json)
  jq -c "$2" "$(_ta_sf "$1")" 2>/dev/null || echo "(no json)"
}
_ta_phase_to() {  # _ta_phase_to <slug> <phase>: put the spec there with 0.8.3's correction path, under the early clock
  run env KIT_STATUS_NOW="$_TA_EARLY" "$KS" mark "$1" phase "$2"; code "$M: set-up: $1 to $2" 0
}
_ta_snap() { cp "$(_ta_sf "$1")" "$WORK/snap.json" || { echo "Bail out! can't copy $(_ta_sf "$1")" >&2; exit 2; }; }
_ta_same() {  # _ta_same <label> <slug>: the status file is byte-identical to the last _ta_snap
  if cmp -s "$WORK/snap.json" "$(_ta_sf "$2")"; then ok
  else local keep=$out; out=$(diff "$WORK/snap.json" "$(_ta_sf "$2")" 2>&1); bad "$1"; out=$keep; fi
}
_ta_hasf() {  # _ta_hasf <label> <fixed text>: the last output holds the text
  if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi
}
_ta_hasntf() {  # _ta_hasntf <label> <fixed text>
  if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi
}
_ta_user_msg() { printf "Approving a spec is the user's. Give the user the exact command: kit-status mark %s approved" "$1"; }

# ---- 1-2: set refuses approval while CLAUDECODE is set (R1, R2) ---------------------------------------------------
_ta_set_cases() {  # _ta_set_cases <mock>
  local p
  setup "$1" "$1-set"
  _ta_spec alpha

  # R1, from drafting.
  _ta_snap alpha
  run env CLAUDECODE=1 "$KS" set alpha phase approved
  code "$M: R1: CLAUDECODE=1: set phase approved is refused" 2
  _ta_hasf "$M: R1: the refusal names the user's command" "$(_ta_user_msg alpha)"
  _ta_same "$M: R1: the refused set writes nothing" alpha
  run env CLAUDECODE=0 "$KS" set alpha phase approved
  code "$M: R1: CLAUDECODE=0 is set too: refused" 2
  _ta_hasf "$M: R1: CLAUDECODE=0's refusal names the user's command" "$(_ta_user_msg alpha)"
  _ta_same "$M: R1: CLAUDECODE=0's refusal writes nothing" alpha
  run env CLAUDECODE= "$KS" set alpha phase approved
  code "$M: control: CLAUDECODE empty is unset: set phase approved passes" 0
  eq "$M: control: ... and the phase is approved" "$(_ta_jq alpha .phase)" '"approved"'
  run "$KS" set alpha phase approved
  code "$M: control: no CLAUDECODE: set phase approved passes" 0

  # R2, from drafting: every agent phase but drafting.
  _ta_phase_to alpha drafting
  for p in planned in-progress review verified handoff; do
    _ta_snap alpha
    run env CLAUDECODE=1 "$KS" set alpha phase "$p"
    code "$M: R2: from drafting, CLAUDECODE=1: set phase $p is refused" 2
    _ta_hasf "$M: R2: refusing $p names the user's command" "$(_ta_user_msg alpha)"
    _ta_same "$M: R2: refusing $p writes nothing" alpha
  done
  eq "$M: R2: the refused planned imported no tasks" "$(_ta_jq alpha '.tasks | length')" 0
  eq "$M: R2: the spec is still drafting" "$(_ta_jq alpha .phase)" '"drafting"'
  run env CLAUDECODE=1 "$KS" set alpha phase drafting
  code "$M: R2: from drafting, CLAUDECODE=1: set phase drafting passes" 0
  _ta_hasntf "$M: R2: ... with no refusal" "Approving a spec"
  _ta_snap alpha
  run env CLAUDECODE=1 "$KS" set alpha phase merged
  code "$M: R2: a human target from drafting is still refused" 2
  _ta_hasf "$M: R2: ... with today's human-phase message (that check comes first)" "'merged' is the user's to report"
  _ta_hasntf "$M: R2: ... not the approval message" "Approving a spec"
  _ta_same "$M: R2: ... writing nothing" alpha

  # From approved, the planner's step passes; approved itself is still refused later on.
  _ta_phase_to alpha approved
  run env CLAUDECODE=1 "$KS" set alpha phase planned
  code "$M: R2: from approved, CLAUDECODE=1: set phase planned passes (the planner's step)" 0
  eq "$M: R2: ... the phase is planned" "$(_ta_jq alpha .phase)" '"planned"'
  eq "$M: R2: ... and plan.md's tasks are imported" "$(_ta_jq alpha '.tasks | map(.id)')" '["T1","T2"]'
  run env CLAUDECODE=1 "$KS" set alpha phase in-progress
  code "$M: control: from planned, CLAUDECODE=1: set phase in-progress passes" 0
  _ta_snap alpha
  run env CLAUDECODE=1 "$KS" set alpha phase approved
  code "$M: R1: from in-progress, CLAUDECODE=1: set phase approved is refused" 2
  _ta_hasf "$M: R1: ... naming the user's command" "$(_ta_user_msg alpha)"
  _ta_same "$M: R1: ... writing nothing" alpha
}
_ta_set_cases web
_ta_set_cases workspace

# ---- 3: mark <slug> approved (R3) ---------------------------------------------------------------------------------
_ta_mark_cases() {  # _ta_mark_cases <mock>
  local p n want
  setup "$1" "$1-mark"
  _ta_spec beta
  _ta_spec gamma

  n=$(_ta_jq beta '.history | length')
  run "$KS" mark beta approved
  code "$M: R3: mark beta approved from drafting exits 0" 0
  eq "$M: R3: ... the phase is approved" "$(_ta_jq beta .phase)" '"approved"'
  want="{\"at\":\"$KIT_STATUS_NOW\",\"by\":\"mark\",\"to\":\"approved\",\"what\":\"phase\"}"
  eq "$M: R3: ... the last history entry is {at, by: mark, what: phase, to: approved}" \
    "$(jq -cS '.history[-1]' "$(_ta_sf beta)" 2>/dev/null)" "$want"
  eq "$M: R3: ... one entry added" "$(_ta_jq beta '.history | length')" "$((n + 1))"
  run "$KS" mark beta approved --at 2026-12-03
  code "$M: R3: mark beta approved again (from approved), with --at, exits 0" 0
  eq "$M: R3: ... still approved" "$(_ta_jq beta .phase)" '"approved"'
  eq "$M: R3: ... a second entry, every time" "$(_ta_jq beta '.history | length')" "$((n + 2))"
  eq "$M: R3: ... at the --at date" "$(jq -cS '.history[-1]' "$(_ta_sf beta)" 2>/dev/null)" \
    '{"at":"2026-12-03T12:00:00Z","by":"mark","to":"approved","what":"phase"}'

  run env CLAUDECODE=1 "$KS" mark gamma approved --at 2026-12-04T08:30:00Z
  code "$M: R3: with CLAUDECODE set, mark gamma approved still works" 0
  eq "$M: R3: ... gamma is approved" "$(_ta_jq gamma .phase)" '"approved"'
  eq "$M: R3: ... its entry" "$(jq -cS '.history[-1]' "$(_ta_sf gamma)" 2>/dev/null)" \
    '{"at":"2026-12-04T08:30:00Z","by":"mark","to":"approved","what":"phase"}'

  # Past approved, mark refuses and points to the correction path.
  for p in planned in-progress review verified handoff "${_ta_human[@]}"; do
    _ta_phase_to beta "$p"
    _ta_snap beta
    run "$KS" mark beta approved
    code "$M: R3: from $p, mark beta approved is refused" 2
    _ta_hasf "$M: R3: ... pointing to mark phase" \
      "beta is already $p; to correct it: kit-status mark beta phase <phase you want>"
    _ta_same "$M: R3: ... writing nothing (from $p)" beta
  done
  _ta_phase_to beta drafting
  run "$KS" mark beta approved
  code "$M: control: corrected back to drafting, mark beta approved passes again" 0

  run "$KS" mark beta
  code "$M: mark with no word is a usage error" 2
  has "$M: R3: mark's usage lists approved" 'usage: kit-status mark <slug> .*approved'
  run "$KS" mark beta bogus
  code "$M: mark with an unknown word is refused" 2
  has "$M: R3: the unknown-word message lists approved" "unknown mark 'bogus' \\(.*approved"
}
_ta_mark_cases web
_ta_mark_cases workspace

# ---- 4-5: every (start, target) pair (R4 [PROPERTY], and R1/R2 under CLAUDECODE) ------------------------------------
# One prepared status directory per start phase; each case copies it fresh, so no case sees another's write.
_ta_values=(1 0 true yes claude 'two words')
_ta_pairs() {  # _ta_pairs <mock>
  local s t prep="$WORK/prep-$1" n=0 n2=0 miss="" miss2="" want_rc want_p got_p v msg
  setup "$1" "$1-pairs"
  _ta_spec prop
  for s in "${_ta_phases[@]}"; do
    _ta_phase_to prop "$s"
    mkdir -p "$prep/$s"; cp -R "$ROOT/.agent/status/." "$prep/$s/" || { echo "Bail out! can't prepare $s" >&2; exit 2; }
  done

  for s in "${_ta_phases[@]}"; do
    for t in "${_ta_phases[@]}"; do
      # R4: 0.8.3's table, CLAUDECODE unset.
      rm -rf "$ROOT/.agent/status"; cp -R "$prep/$s" "$ROOT/.agent/status"
      run "$KS" set prop phase "$t"
      if _ta_is_human "$t" || _ta_is_human "$s"; then want_rc=2 want_p=$s; else want_rc=0 want_p=$t; fi
      got_p=$(jq -r .phase "$(_ta_sf prop)" 2>/dev/null)
      if [[ "$rc" != "$want_rc" || "$got_p" != "$want_p" ]]; then
        miss+="$s→$t: exit $rc phase $got_p, wanted exit $want_rc phase $want_p"$'\n'
      elif [[ "$want_rc" == 2 ]] && ! cmp -s "$prep/$s/prop.json" "$(_ta_sf prop)"; then
        miss+="$s→$t: refused but the status file changed"$'\n'
      fi
      n=$((n + 1))

      # R1/R2: the same pair with CLAUDECODE set to a drawn value.
      v=${_ta_values[RANDOM % ${#_ta_values[@]}]}
      rm -rf "$ROOT/.agent/status"; cp -R "$prep/$s" "$ROOT/.agent/status"
      run env CLAUDECODE="$v" "$KS" set prop phase "$t"
      if _ta_is_human "$t"; then want_rc=2 want_p=$s msg="'$t' is the user's to report"
      elif _ta_is_human "$s"; then want_rc=2 want_p=$s msg="The user marked this spec '$s'"
      elif [[ "$t" == approved || ( "$s" == drafting && "$t" != drafting ) ]]; then
        want_rc=2 want_p=$s msg=$(_ta_user_msg prop)
      else want_rc=0 want_p=$t msg=""; fi
      got_p=$(jq -r .phase "$(_ta_sf prop)" 2>/dev/null)
      if [[ "$rc" != "$want_rc" || "$got_p" != "$want_p" ]]; then
        miss2+="CLAUDECODE='$v' $s→$t: exit $rc phase $got_p, wanted exit $want_rc phase $want_p"$'\n'
      elif [[ -n "$msg" ]] && ! grep -qF -- "$msg" <<<"$out"; then
        miss2+="CLAUDECODE='$v' $s→$t: refused without '$msg'"$'\n'
      elif [[ "$want_rc" == 2 ]] && ! cmp -s "$prep/$s/prop.json" "$(_ta_sf prop)"; then
        miss2+="CLAUDECODE='$v' $s→$t: refused but the status file changed"$'\n'
      fi
      n2=$((n2 + 1))
    done
  done
  printf '# %s: R4 ran %d pairs (exhaustive, no seed); R1/R2 ran %d pairs (CLAUDECODE values, seed %d)\n' \
    "$M" "$n" "$n2" "$_TA_SEED"
  if (( n >= 100 )); then ok; else out="ran $n"; bad "$M: R4: at least 100 pairs ran"; fi
  if (( n2 >= 100 )); then ok; else out="ran $n2"; bad "$M: R1/R2: at least 100 pairs ran"; fi
  out=$miss; eq "$M: R4 [PROPERTY]: with CLAUDECODE unset, every pair behaves as in 0.8.3" "$(head -n 12 <<<"$miss")" ""
  out=$miss2; eq "$M: R1/R2 [PROPERTY]: with CLAUDECODE set, every pair follows D-2 A" "$(head -n 12 <<<"$miss2")" ""
}
RANDOM=$_TA_SEED
_ta_pairs web
_ta_pairs workspace

# ---- 6: the drafting spec's next action (R5) ------------------------------------------------------------------------
_ta_next_cases() {  # _ta_next_cases <mock>
  local v
  setup "$1" "$1-next"
  _ta_spec delta noplan
  run "$KS" delta --json; code "$M: delta's detail prints as JSON" 0; v=$out
  eq "$M: R5: the next step is the user's" "$(jq -c .next.owner <<<"$v" 2>/dev/null)" '"you"'
  eq "$M: R5: the next action names the user's command" "$(jq -r .next.action <<<"$v" 2>/dev/null)" \
    'read the spec and approve it (then: kit-status mark delta approved)'
  eq "$M: R5: ... and starts 'read the spec and approve it'" \
    "$(jq -c '.next.action | startswith("read the spec and approve it")' <<<"$v" 2>/dev/null)" true
  eq "$M: R5: the plain text is unchanged" "$(jq -r .next.plain <<<"$v" 2>/dev/null)" \
    'Spec is written and waiting on my approval.'
  run "$KS" delta --line; code "$M: delta's line prints" 0
  _ta_hasf "$M: R5: the line shows the user's command" 'next: you — read the spec and approve it (then: kit-status mark delta approved)'
  _ta_hasntf "$M: R5: the line no longer tells an agent to set approved" 'kit-status set delta phase approved'
  run "$KS" delta; code "$M: delta's detail prints" 0
  _ta_hasf "$M: R5: the detail shows the user's command" 'Next: you — read the spec and approve it (then: kit-status mark delta approved)'
  _ta_hasntf "$M: R5: the detail no longer tells an agent to set approved" 'kit-status set delta phase approved'

  _ta_put eps design.md "${_TA_DESIGN[@]}"; _ta_put eps tasks.md "${_TA_TASKS[@]}"
  run "$KS" init eps; code "$M: init eps" 0
  run "$KS" eps --json
  eq "$M: control: a drafting spec with no requirements.md still goes to the agent" "$(jq -c .next.owner <<<"$out" 2>/dev/null)" '"agent"'
}
_ta_next_cases web
_ta_next_cases workspace

# ---- 7: --help ------------------------------------------------------------------------------------------------------
run "$KS" --help; code "--help exits 0" 0
_ta_help=$out
_ta_end=$(awk 'NR == 1 { next } /^#/ { e = NR; next } { exit } END { print e + 0 }' "$KS" 2>/dev/null)
if [[ "${_ta_end:-0}" -ge 2 ]]; then ok; else out="end=$_ta_end"; bad "kit-status has a header comment from line 2"; fi
out=$_ta_help
eq "--help prints the whole header comment" "$_ta_help" "$(sed -n "2,${_ta_end:-2}p" "$KS")"
_ta_hasf "R3: --help lists mark <slug> approved" '#   kit-status mark <slug> approved|pr-open|merged|closed [--at <date>]'
hasnt "R3: the old mark line is replaced in place, not kept" '^# +kit-status mark <slug> pr-open\|merged\|closed'
_ta_range=$(grep -oE '`kit-status` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
if [[ -n "$_ta_range" ]]; then ok; else out=""; bad "AGENTS.md names kit-status' --help range"; fi
eq "--help stays the block AGENTS.md's range prints (the header's length is unchanged)" "$_ta_range" "2,${_ta_end:-2}"

finish
