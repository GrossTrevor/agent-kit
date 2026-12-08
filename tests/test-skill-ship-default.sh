#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-overstreet T2 (tasks.md T2; R1-R6; design §2): how far SKILL_SHIP's default reaches, on both mocks. Each
# mock's kit is copied to $WORK/kits/<mock>-<variant>/kit and KIT_ADAPTER points at the copy; the mocks take no edit.
#   default: the copy with its SKILL_SHIP line deleted (a kit with no override, design §2);
#   asis:    the copy as it is (SKILL_SHIP mw-ship on web, ws-ship on workspace);
#   bare:    the default copy with its BRANCH_PREFIX line deleted too (R5's default).
# For default (want overstreet) and asis (want the mock's name):
# - R1/R2: `kit-info get SKILL_SHIP` is the name; kit-info's key list shows it as the default's or the adapter's.
# - R3/R2: rendering $CORE/skills/ship/SKILL.md gives `name: <name>` and `# /<name> <spec slug>`; the decide and
#   hawthorne renders say `/<name>`; none of the three has `/ship` followed by a space, a backtick or the line's end.
#   As is, none says `/overstreet` either (the kit's value wins).
# - R4/R2: a scratch spec in a scratch repo (web) or workspace (workspace), walked approved -> planned (plan.md with a
#   Task index) -> in-progress -> review -> verified, gives `/<name> <slug>` in `kit-status <slug>` and `--line` at
#   each phase that names the ship skill, and never `/ship `.
# - R6 (default only): no skill the installer would place is named `ship` (each skills/<dir>'s name by the installer's
#   key rule, SKILL_<DIR> when that key exists), no rendered skill's `name:` line is `ship`, and no SKILL_* key's value
#   is `ship` in kit-info's list or --json.
# - R5: `kit-info get BRANCH_PREFIX` is `ship/` on bare; `hawthorne --help` still lists `--ship`;
#   tests/fixtures/render-0.4.0.sha256 still lists web/skills/ship/SKILL.md and workspace/skills/ship/SKILL.md, and
#   $CORE/skills/ship/SKILL.md is still the source.
# Passes on its first run: T1 gives the behaviour. Synthetic data only; needs no git history of this repo.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR" || exit 2
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
KI="$CORE/bin/kit-info"
KS="$CORE/bin/kit-status"
SLUG=demo-widget
cd "$WORK" || exit 2

setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }

# kitcopy <mock> <variant>: a scratch copy of the mock's kit for <variant>; prints its adapter.conf's path.
kitcopy() {
  local d="$WORK/kits/$1-$2"
  mkdir -p "$d" || return 1
  cp -R "$CORE/tests/mocks/$1/kit" "$d/kit" || return 1
  case "$2" in
    default) sed -i '/^SKILL_SHIP=/d' "$d/kit/adapter.conf" || return 1 ;;
    bare) sed -i -e '/^SKILL_SHIP=/d' -e '/^BRANCH_PREFIX=/d' "$d/kit/adapter.conf" || return 1 ;;
    asis) ;;
  esac
  printf '%s\n' "$d/kit/adapter.conf"
}

# renders <label> <name> <variant>: the ship, decide and hawthorne skills rendered for the current KIT_ADAPTER.
renders() {
  local l=$1 n=$2 v=$3 s
  run "$KI" render "$CORE/skills/ship/SKILL.md"; code "$l: render ship" 0
  has "$l: the ship skill's name line is $n (R3)" "^name: $n\$"
  has "$l: the ship skill's heading is /$n (R3)" "^# /$n <spec slug>\$"
  hasnt "$l: the ship render has no /ship (R3)" '/ship([ `]|$)'
  [[ $v == asis ]] && hasnt "$l: the ship render doesn't say overstreet (R2)" 'overstreet'
  for s in decide hawthorne; do
    run "$KI" render "$CORE/skills/$s/SKILL.md"; code "$l: render $s" 0
    has "$l: the $s render says /$n (R3)" "/$n([^A-Za-z0-9._-]|\$)"
    hasnt "$l: the $s render has no /ship (R3)" '/ship([ `]|$)'
    [[ $v == asis ]] && hasnt "$l: the $s render doesn't say /overstreet (R2)" '/overstreet'
  done
}

# status_at <label> <phase words> <name>: kit-status <slug> and --line both name /<name> <slug>, and never /ship .
status_at() {
  local l=$1 p=$2 n=$3
  run "$KS" "$SLUG"; code "$l: kit-status $SLUG at $p" 0
  has "$l: kit-status $SLUG at $p says /$n $SLUG (R4)" "^Next: agent — /$n $SLUG( |\$)"
  hasnt "$l: kit-status $SLUG at $p never says /ship (R4)" '/ship '
  [[ $n != overstreet ]] && hasnt "$l: kit-status $SLUG at $p doesn't say /overstreet (R2)" '/overstreet'
  run "$KS" "$SLUG" --line; code "$l: kit-status $SLUG --line at $p" 0
  has "$l: --line at $p says /$n $SLUG (R4)" "next: agent — /$n $SLUG( |\$)"
  hasnt "$l: --line at $p never says /ship (R4)" '/ship '
  [[ $n != overstreet ]] && hasnt "$l: --line at $p doesn't say /overstreet (R2)" '/overstreet'
}

# walk <mock> <variant> <name>: a scratch kit root for <mock> and a spec walked from approved to verified.
walk() {
  local m=$1 l="$1 $2" n=$3 root="$WORK/roots/$1-$2" specs
  case "$m" in
    web) new_git "$root" || setup_fail "$l: repo"; mkdir -p "$root/.kit"
         printf 'BASE_BRANCH=main\n' > "$root/.kit/mock.conf"; specs=docs/specs ;;
    workspace) mkdir -p "$root/.wskit" "$root/src"; printf 'BASE_BRANCH=main\n' > "$root/.wskit/kit.conf"
               new_git "$root/src/pkga" || setup_fail "$l: workspace repo"; specs=specs ;;
  esac
  cd "$root" || setup_fail "$l: cd $root"
  mkdir -p "$specs/$SLUG"
  printf '# Demo widget\n\nSynthetic.\n\n## Milestones\n\n| id | milestone | target |\n|---|---|---|\n| M1 | Widget works | 2026-12-20 |\n' \
    > "$specs/$SLUG/requirements.md"
  run "$KS" init "$SLUG"; code "$l: init $SLUG" 0
  run "$KS" set "$SLUG" phase approved; code "$l: $SLUG approved" 0
  status_at "$l" approved "$n"
  has "$l: approved asks to plan it" "/$n $SLUG \\(plan it\\)"
  printf '# Plan\n\n## Task index\n\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | M1 | Build the widget |\n' \
    > "$specs/$SLUG/plan.md"
  run "$KS" set "$SLUG" phase planned; code "$l: $SLUG planned" 0
  status_at "$l" planned "$n"
  has "$l: planned starts T1" "/$n $SLUG \\(start T1\\)"
  run "$KS" set "$SLUG" task T1 start; code "$l: T1 start" 0
  run "$KS" set "$SLUG" task T1 "done"; code "$l: T1 done" 0
  run "$KS" "$SLUG" --line; has "$l: the start moved it to in-progress" "^$SLUG: tasks in progress · "
  status_at "$l" in-progress "$n"
  run "$KS" set "$SLUG" phase review; code "$l: $SLUG review" 0
  status_at "$l" review "$n"
  run "$KS" set "$SLUG" phase verified; code "$l: $SLUG verified" 0
  status_at "$l" verified "$n"
  has "$l: verified hands off" "/$n $SLUG \\(hand off\\)"
  cd "$WORK" || exit 2
}

# names_r6 <label>: R6 for the current (no-override) KIT_ADAPTER.
names_r6() {
  local l=$1 d dir key json n keys
  run "$KI" --json; code "$l: kit-info --json" 0
  json=$out
  keys=$(jq -r '.keys | keys[]' <<<"$json") || setup_fail "$l: --json keys" "$json"
  [[ -n $keys ]] || setup_fail "$l: --json has no keys" "$json"
  out=$(jq -r '.keys | to_entries[] | select(.key | startswith("SKILL_")) | select(.value == "ship") | .key' <<<"$json") \
    || setup_fail "$l: --json SKILL_ keys" "$json"
  eq "$l: no SKILL_* key's value is ship in --json (R6)" "$out" ""
  run "$KI"; code "$l: kit-info" 0
  hasnt "$l: no SKILL_* key's value is ship in kit-info's list (R6)" '^SKILL_[A-Z_]+ +[a-z]+ +ship$'
  for d in "$CORE"/skills/*/; do
    dir=${d%/}; dir=${dir##*/}
    [[ -f "$CORE/skills/$dir/SKILL.md" ]] || continue
    key=SKILL_${dir^^}; key=${key//-/_}
    if grep -qx -- "$key" <<<"$keys"; then
      run "$KI" get "$key"; code "$l: get $key" 0; n=$out
    else n=$dir; fi
    if [[ $n == ship ]]; then out="skills/$dir installs as $n"; bad "$l: skills/$dir isn't placed as ship (R6)"; else ok; fi
    [[ $dir == ship ]] && eq "$l: skills/ship is placed as overstreet (R6)" "$n" overstreet
    run "$KI" render "$CORE/skills/$dir/SKILL.md"; code "$l: render skills/$dir" 0
    hasnt "$l: skills/$dir's render isn't named ship (R6)" '^name: *ship *$'
  done
}

for M in web workspace; do
  case $M in web) OWN=mw-ship ;; workspace) OWN=ws-ship ;; esac

  # ---- No override: overstreet (R1, R3, R4, R6) ----
  A=$(kitcopy "$M" default) || setup_fail "$M: copy the kit"
  export KIT_ADAPTER="$A"
  out=$(cat "$A"); hasnt "$M default: the copy sets no SKILL_SHIP" '^SKILL_SHIP='
  run "$KI" get SKILL_SHIP; code "$M default: get SKILL_SHIP" 0
  eq "$M default: SKILL_SHIP is overstreet (R1)" "$out" overstreet
  run "$KI"; has "$M default: kit-info lists SKILL_SHIP as the default overstreet (R1)" '^SKILL_SHIP +default +overstreet$'
  renders "$M default" overstreet default
  walk "$M" default overstreet
  names_r6 "$M default"

  # ---- As is: the kit's own name (R2) ----
  A=$(kitcopy "$M" asis) || setup_fail "$M: copy the kit as is"
  export KIT_ADAPTER="$A"
  run "$KI" get SKILL_SHIP; code "$M asis: get SKILL_SHIP" 0
  eq "$M asis: SKILL_SHIP is $OWN (R2)" "$out" "$OWN"
  run "$KI"; has "$M asis: kit-info lists SKILL_SHIP from the adapter (R2)" "^SKILL_SHIP +adapter +$OWN\$"
  renders "$M asis" "$OWN" asis
  walk "$M" asis "$OWN"

  # ---- R5: BRANCH_PREFIX keeps ship/ ----
  A=$(kitcopy "$M" bare) || setup_fail "$M: copy the kit bare"
  export KIT_ADAPTER="$A"
  out=$(cat "$A"); hasnt "$M bare: the copy sets no BRANCH_PREFIX" '^BRANCH_PREFIX='
  run "$KI" get BRANCH_PREFIX; code "$M bare: get BRANCH_PREFIX" 0
  eq "$M bare: BRANCH_PREFIX's default is ship/ (R5)" "$out" ship/
  run "$KI" get SKILL_SHIP; eq "$M bare: SKILL_SHIP is overstreet there too (R1)" "$out" overstreet

  # ---- R5: hawthorne's --ship flag ----
  run "$CORE/bin/hawthorne" --help; code "$M: hawthorne --help" 0
  has "$M: hawthorne --help still lists --ship (R5)" '--ship '
done
unset KIT_ADAPTER

# ---- R5: the source folder and the render sums keep ship ----
if [[ -f "$CORE/skills/ship/SKILL.md" ]]; then ok; else out="missing"; bad "skills/ship/SKILL.md is still the source (R5)"; fi
FIX="$CORE/tests/fixtures/render-0.4.0.sha256"
out=$(cat "$FIX" 2>&1) || setup_fail "read $FIX" "$out"
has "the render sums still list web/skills/ship/SKILL.md (R5)" '^[0-9a-f]{64}  web/skills/ship/SKILL\.md$'
has "the render sums still list workspace/skills/ship/SKILL.md (R5)" '^[0-9a-f]{64}  workspace/skills/ship/SKILL\.md$'
hasnt "the render sums name no overstreet source (R5)" 'overstreet'

finish
