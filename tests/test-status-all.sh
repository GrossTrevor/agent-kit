#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks
# Finished specs and pull requests (core-0-7-0-status T10, tasks.md T9, C-47: R25, R26, R34; design §10). On a scratch
# repo for each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root), six specs: busy (in-progress),
# half (stages alpha,beta, deployed to alpha only), waiting (pr-open), handing (handoff), gone (closed) and shipped
# (stages alpha,beta, deployed to both). gone and shipped are finished; the other four are active.
#   1. Control (R25, R33): without --all the screen is as before: no `Finished:`, the line
#      `(2 finished, hidden: closed or deployed to every stage)`, no block for gone or shipped, a block for each
#      active spec.
#   2. R25: `kit-status --all` exits 0 and prints the same screen down to the active blocks' end (the lines before
#      `Finished:`, blank lines at the end set aside, are the plain screen without its hidden line), then one
#      `Finished:` line, then a block for gone and one for shipped (their header lines in `block`'s shape, and gone's
#      `next: nobody — closed`), with no active spec after it and no "finished, hidden" line.
#   3. R25: in a repo whose only spec is closed, `--all` still lists it under `Finished:`.
#   4. R26: `--report` lists `<title>: the pull request needs reviewers` under "Decisions or help needed" for the
#      pr-open spec only (not the handoff, in-progress, half-deployed or finished ones).
#   5. R34: `kit-status --help` prints the header comment exactly (line 2 to the comment's last line, wherever that
#      ends), lists `kit-status --all` (or `kit-status [--all]`), and AGENTS.md's `kit-status` range is that header.
# Cases 2-4 and 5's --all line fail until T10 lands; 1 and the rest of 5 pass before and after. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KIT_STATUS_NOW=2026-12-07T09:00:00Z
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS=""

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
spec() {  # spec <slug> <title>: a spec directory with requirements.md, tracked
  mkdir -p "$SPECS/$1"
  printf '# %s\n\nSynthetic.\n' "$2" > "$SPECS/$1/requirements.md"
  run "$KS" init "$1" --title "$2"; code "$M: init $1" 0
}
step() {  # step <label> <command...>: run it and expect exit 0
  local label=$1; shift
  run "$@"; code "$M: $label" 0
}
section_of() {  # section_of <heading> <report>: the bullets under **<heading>**
  awk -v h="**$1**" '$0 == h { on = 1; next } on && $0 == "" { exit } on { print }' <<<"$2"
}
trim_end() {  # the text with trailing blank lines removed
  awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i] }' <<<"$1"
}
HIDDEN='(2 finished, hidden: closed or deployed to every stage)'
ACTIVE=(busy half waiting handing)
DONE=(gone shipped)

cases() {  # cases <mock>
  local plain all before after s want report help
  setup "$1" "$1-all"
  spec busy 'Busy gadget'; step "busy in progress" "$KS" set busy phase in-progress
  spec half 'Half gadget'; step "half's stages" "$KS" set half stages alpha,beta
  step "half deployed to alpha" "$KS" mark half deployed alpha
  spec waiting 'Waiting gadget'; step "waiting's PR open" "$KS" mark waiting pr-open
  spec handing 'Handing gadget'; step "handing at hand-off" "$KS" set handing phase handoff
  spec gone 'Gone gadget'; step "gone closed" "$KS" mark gone closed
  spec shipped 'Shipped gadget'; step "shipped's stages" "$KS" set shipped stages alpha,beta
  step "shipped deployed to alpha" "$KS" mark shipped deployed alpha
  step "shipped deployed to beta" "$KS" mark shipped deployed beta

  # 1: the plain screen (control).
  run "$KS"; code "$M: the screen prints" 0; plain=$out
  hasnt "$M: control: no Finished: heading without --all" '^Finished:'
  if grep -qxF -- "$HIDDEN" <<<"$out"; then ok; else bad "$M: control: the screen still says '$HIDDEN'"; fi
  for s in "${DONE[@]}"; do hasnt "$M: control: no block for finished $s without --all" "^$s  "; done
  for s in "${ACTIVE[@]}"; do has "$M: control: a block for active $s" "^$s  "; done

  # 2: --all.
  run "$KS" --all; code "$M: R25: kit-status --all exits 0" 0; all=$out
  eq "$M: R25: --all prints one Finished: line" "$(grep -cx 'Finished:' <<<"$all")" 1
  if grep -qF -- 'finished, hidden' <<<"$all"; then bad "$M: R25: --all drops the 'finished, hidden' line"; else ok; fi
  before=$(awk '$0 == "Finished:" { exit } { print }' <<<"$all")
  after=$(awk 'on { print } $0 == "Finished:" { on = 1 }' <<<"$all")
  want=$(grep -vxF -- "$HIDDEN" <<<"$plain")
  out="--all:"$'\n'"$all"
  eq "$M: R25: --all prints the plain screen's active part, unchanged, before Finished:" \
    "$(trim_end "$before")" "$(trim_end "$want")"
  out=$after
  has "$M: R25: gone's block is under Finished:" '^gone  closed  \[[#-]{10}\] (no tasks yet|[0-9]+/[0-9]+ tasks)  last activity '
  has "$M: R25: gone's block ends with its next step" '^  next: nobody — closed$'
  has "$M: R25: shipped's block is under Finished:" \
    '^shipped  deployed \(alpha, beta\)  \[[#-]{10}\] (no tasks yet|[0-9]+/[0-9]+ tasks)  last activity '
  for s in "${ACTIVE[@]}"; do hasnt "$M: R25: active $s isn't listed under Finished:" "^$s  "; done

  # 4: the report asks for reviewers for the pr-open spec.
  run "$KS" --report --no-record; code "$M: the report prints" 0; report=$out
  help=$(section_of 'Decisions or help needed' "$report")
  if grep -qxF -- '- Waiting gadget: the pull request needs reviewers' <<<"$help"; then ok
  else bad "$M: R26: the report asks for reviewers for the pr-open spec, under Decisions or help needed"; fi
  for s in 'Busy gadget' 'Half gadget' 'Handing gadget' 'Gone gadget' 'Shipped gadget'; do
    if grep -qF -- "$s: the pull request needs reviewers" <<<"$report"; then bad "$M: R26: no reviewers asked for $s"
    else ok; fi
  done
  eq "$M: R26: exactly one 'needs reviewers' line" "$(grep -c 'the pull request needs reviewers' <<<"$report")" 1

  # 3: only a finished spec.
  setup "$1" "$1-all-closed"
  spec lone 'Lone gadget'; step "lone closed" "$KS" mark lone closed
  run "$KS" --all; code "$M: R25: --all with only a closed spec exits 0" 0
  out=$(awk 'on { print } $0 == "Finished:" { on = 1 }' <<<"$out")
  has "$M: R25: with nothing active, --all still lists the closed spec under Finished:" '^lone  closed  '
}
cases web
cases workspace

# ---- 5: --help (R34) -------------------------------------------------------------------------------------------------
run "$KS" --help; code "--help exits 0" 0
help=$out
end=$(awk 'NR == 1 { next } /^#/ { e = NR; next } { exit } END { print e + 0 }' "$KS" 2>/dev/null)
if [[ "${end:-0}" -ge 2 ]]; then ok; else out="end=$end"; bad "kit-status has a header comment from line 2"; fi
out=$help
eq "R34: --help prints the whole header comment, from line 2 to its last line" "$help" "$(sed -n "2,${end:-2}p" "$KS")"
eq "R34: --help ends at the header's last line" "$(tail -n1 <<<"$help")" "$(sed -n "${end:-2}p" "$KS")"
has "R34: --help lists kit-status --all" '^# +kit-status +\[?--all\]?( |$)'
range=$(grep -oE '`kit-status` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | head -n1 | grep -oE '[0-9]+,[0-9]+')
if [[ -n "$range" ]]; then ok; else out=""; bad "AGENTS.md names kit-status' --help range"; fi
eq "R34: AGENTS.md's kit-status range is the whole header" "$range" "2,${end:-2}"

finish
