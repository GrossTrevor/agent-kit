#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown and texts with a literal $
# core-0-9-0-fixes T4 (B-57; R16 to R19, D-2 A). A fifth journal kind, `follow-up`: `moab close` files each one in the
# backlog once, lists it in the final report, and never proposes it as a lesson. Groups, each on both mock kits:
#   - happy: `moab journal add follow-up` records like the other kinds, with the running stage or check-in; a kind outside
#     the five is refused. With no backlog yet and from a subdirectory, close files the four (kind, text, by, and the
#     source `campaign <C> journal line <n> (<stage>)`), lists them under `## Filed in the backlog`, and
#     lessons-proposal.md is byte for byte what the other four entries give today. A second close changes nothing.
#   - third: the third `backlog add` fails. Close stops there, before the archive, names the two filed (B-ids) and the two
#     unfiled, and keeps `.closed_items` for the filed. The next close files only the other two.
#   - crash: a list that fails (printing `[]`) files nothing; an add that lands but reports failure stops close. The
#     landed entry, dropped since so that no duplicate-title check can hide a double filing, is found by its source.
#   - texts: what `backlog add` could refuse or mangle (long and multibyte first sentences, no full stop, a version and a
#     path in the sentence, shell and markdown characters, a leading dash or ###, the field separator, a carriage return,
#     the same title within the campaign or in an older entry) is filed once each, with its text whole.
#   - clocale: long multibyte sentences under LC_ALL=C.
#   - cross: a kind is the entry's own marker, never one inside its text.
#   - none: no follow-up closes as today, with "None.", no backlog file, and no need of a working `backlog list`.
# Plus the help (23 lines, line 24 of bin/moab `# Exit: `) and the journal line's kinds.
# How a repeated title is told apart isn't specified, so only that both are filed under different titles is checked.
# The campaign is built with `moab init` and its stage finished with jq (no Hawthorne run), copied for each group. Except
# in happy, journal lines are written in `moab journal add`'s format, so close is tested on its own. A copy of the core
# has a kit-status that fails when told to. A group that dies is a failure. Synthetic data only; no git history needed.
# SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export HOME="$WORK/home" GIT_CEILING_DIRECTORIES="$WORK"
export TZ=UTC LC_ALL=C.UTF-8 KIT_STATUS_NOW=2026-12-09T09:00:00Z MOAB_NOW=1796806800  # 2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_APPROVED HAWTHORNE_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER KSW
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX REPO_DECISIONS_FILE IDENTIFIER_PATTERNS USER_LABEL CHECK_WORKSPACE_REPOS
unset MOAB_STATUS GIT_DIR GIT_WORK_TREE
C=demo
WHEN=2026-12-09T09:00
bail() { echo "Bail out! $*"; exit 2; }
mkdir -p "$HOME/.claude" "$WORK/core" "$WORK/base" "$WORK/kits" "$WORK/logs"

# ---- A core whose kit-status fails on demand ---------------------------------------------------------------------
# $KSW is a directory: `calls` counts the backlog calls, and fail-add-<n>, land-add-<n> (the add lands, then exit 1) and
# fail-list switch a failure on. Without KSW it only delegates.
for d in bin lib hooks templates rules agents skills VERSION; do
  cp -R "$CORE/$d" "$WORK/core/$d" || bail "can't copy $d of the core"
done
mv "$WORK/core/bin/kit-status" "$WORK/core/bin/kit-status.real" || bail "can't move the copy's kit-status"
cat > "$WORK/core/bin/kit-status" <<'EOF'
#!/usr/bin/env bash
real="$(dirname "$(readlink -f "$0")")/kit-status.real"
if [[ -n "${KSW:-}" && "${1:-}" == backlog ]]; then
  echo "${2:-}" >> "$KSW/calls"
  if [[ "${2:-}" == add ]]; then
    n=$(grep -cx add "$KSW/calls")
    if [[ -f "$KSW/fail-add-$n" ]]; then echo "kit-status: a synthetic failure" >&2; exit 2; fi
    if [[ -f "$KSW/land-add-$n" ]]; then "$real" "$@"; exit 1; fi
  elif [[ "${2:-}" == list && -f "$KSW/fail-list" ]]; then
    echo '[]'; exit 1
  fi
fi
exec "$real" "$@"
EOF
chmod +x "$WORK/core/bin/kit-status" || bail "can't make the wrapper executable"

# ---- Helpers -----------------------------------------------------------------------------------------------------
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
yes() { if [[ "$2" == true ]]; then ok; else out="got: $2"$'\n'"${3:-}"; bad "$1"; fi; }
mbin() {  # mbin <core> <dir> <args...>: moab of that core, in that directory; output in $out, exit in $rc
  local core=$1 dir=$2; shift 2
  out=$(cd "$dir" && KIT_ADAPTER="$A" "$core/bin/moab" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ moab %s  (in %s)\n%s\nexit %s\n' "$*" "$dir" "$out" "$rc"; fi
  return 0
}
mb() { mbin "$CORE" "$P" "$@"; }
wrapped() { KSW="$K" mbin "$WORK/core" "$P" "$@"; }
ks() { (cd "$P" && KIT_ADAPTER="$A" "$CORE/bin/kit-status" "$@"); }
knobs() { rm -rf "$K"; mkdir -p "$K"; : > "$K/calls"; local k; for k in "$@"; do : > "$K/$k"; done; }  # knobs <switch...>
adds() { grep -cx add "$K/calls"; }
list_all() { BL=$(ks backlog list --status all --json 2>&1) || BL='[]'; jq -e 'type == "array"' >/dev/null 2>&1 <<<"$BL" || BL='[]'; }

campaign_md() {  # campaign_md <file>: a one-stage campaign as /moab plan would leave it
  cat > "$1" <<'EOF'
# Campaign: Follow-up demo

## Goal
The demo is done, in one night.

## Definition of done
- The demo's checks pass on the base.

## Scope limits
- Never touch the billing package.

## Budget
- Days: 3
- Hours a night: 2
- USD a night: 3
- USD total: 10

## Stages

### S1: Groundwork
- Covers: later-demo
- Depends on: none
- Exit criteria:
  - later-demo's tasks are done and verify passes

## Risks
| risk | likelihood | impact | mitigation |
|---|---|---|---|
| a stage overruns | medium | low | split it |

## Rollback
Revert the review.

## Delegation
### May decide
- Naming and layout inside the specs.
### Must park
- Schema, auth, new dependencies.

## Decisions up front
None.
EOF
}
where() {  # where <mock> <dir>: M, P, A, SD and the paths under them
  M=$1 P=$2 A="$WORK/kits/$1/kit/adapter.conf"
  if [[ "$M" == web ]]; then SD="$P/docs/specs"; else SD="$P/specs"; fi
  CD="$P/.agent/moab/$C" ARC="$P/.agent/moab/archive/$C" BF="$SD/backlog.md"
  J="$CD/campaign-journal.md" ST="$CD/campaign.json"
}
stage_is() {  # stage_is running|finished
  local f='.stages[0].status = "running"'
  [[ "$1" == running ]] || f='.stages[0] |= (.status = "finished" | .prepped_at = 1796770000 | .started_at = 1796774400
    | .finished_at = 1796803200 | .exit[0].result = "pass" | .outcome = {stop_reason: "all-done", total: 1, done: 1, parked: 0,
      decisions: [], spent_usd: 0.5, used_seconds: 1800, report: "none"})'
  if ! { jq "$f" "$ST" > "$ST.tmp" && mv "$ST.tmp" "$ST"; }; then bail "can't mark S1 $1 ($M)"; fi
}
prepare() {  # prepare <mock>: $WORK/base/<mock>, a campaign just after `moab init`, its stage finished
  mkdir -p "$WORK/kits/$1"; cp -R "$CORE/tests/mocks/$1/kit" "$WORK/kits/$1/kit" || bail "can't copy the $1 kit"
  where "$1" "$WORK/base/$1"
  if [[ "$M" == web ]]; then
    new_git "$P"; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=main\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=main\n' > "$P/.wskit/kit.conf"
    new_git "$P/src/pkga"; new_git "$P/src/pkgb"
  fi
  mkdir -p "$SD/$C"; campaign_md "$SD/$C/campaign.md"
  mb init "$C"; [[ "$rc" == 0 && -f "$ST" ]] || bail "moab init ($M): $out"
  stage_is finished
}
fresh() { mkdir -p "$WORK/run"; where "$M" "$WORK/run/$M-$1"; cp -R "$WORK/base/$M" "$P" || bail "can't copy the campaign"; K="$P-ksw"; knobs; }
note() {  # note <stage> <kind> <text>: one journal line in cmd_journal's format, its number in $n
  printf -- '- %s [%s] **%s:** %s\n' "$WHEN" "$1" "$2" "$3" >> "$J" || bail "can't write the journal"
  n=$(wc -l < "$J" | tr -d ' ')
}

src() { printf 'campaign %s journal line %s (%s)' "$C" "$1" "$2"; }
entry() { jq -c --arg s "$(src "$1" "$2")" '[.[] | select(.source == $s)]' <<<"$BL"; }  # entry <line> <stage>
title_of() { entry "$1" "$2" | jq -r '.[0].title // "no such entry"'; }
filed() {  # filed <label> <line> <stage> <text>: in the backlog once, whole, as moab's follow-up (reads $BL)
  local L=$1 e body; e=$(entry "$2" "$3")
  eq "R17 ($M, $L): filed once, with its line and stage in the source" "$(jq length <<<"$e")" 1
  eq "R17 ($M, $L): a follow-up by moab" "$(jq -r '.[0] | "\(.kind) \(.by)"' <<<"$e")" "follow-up moab"
  body=$(ks backlog show "$(jq -r '.[0].id // "B-0"' <<<"$e")" 2>&1)
  out=$(awk 'past; $0 == "" {past = 1}' <<<"$body"); hasF "R17 ($M, $L): the entry holds the whole text" "$4"
}
titled() {  # titled <label> <line> <stage> <sentence without its full stop>
  local t; t=$(title_of "$2" "$3"); eq "R17 ($M, $1): the title is the first sentence" "${t%.}" "$4"
}
cut_ok() {  # cut_ok <label> <line> <stage> <text> <min>: the title is a clean cut of the text, <min> to 80 characters
  yes "R17 ($M, $1): the title is the text's start, $5 to 80 whole characters" \
    "$(jq -n --arg t "$(title_of "$2" "$3")" --arg x "$4" --argjson m "$5" '($x | startswith($t)) and ($t | length) <= 80 and ($t | length) >= $m')" \
    "title: $(title_of "$2" "$3")"
}
section() { awk '$0 == "## Filed in the backlog" {on = 1; next} on && /^## / {exit} on && $0 != ""' "$ARC/final-report.md" 2>&1; }
reported() {  # reported <label>: the report lists exactly this campaign's entries, then its closing line (reads $BL)
  local s want; s=$(section)
  want=$(jq -r --arg c "campaign $C journal line " '.[] | select(.by == "moab" and (.source | startswith($c))) | "- \(.id): \(.title)"' <<<"$BL" | sort)
  eq "R17 ($M, $1): one 'Filed in the backlog' heading" "$(grep -cx '## Filed in the backlog' "$ARC/final-report.md" 2>/dev/null)" 1
  eq "R17 ($M, $1): the final report lists each B-id with its title" "$(sed '$d' <<<"$s" | sort)" "${want:-None.}"
  out=$(tail -n 1 <<<"$s"); has "R17 ($M, $1): the section comes before the report's last line" '^The journal: '
}
closed() {  # closed <label>: the close that just ran archived the campaign
  code "R17 ($M, $1): close exits 0" 0
  eq "R17 ($M, $1): the campaign is closed and archived" "$(jq -r .status "$ARC/campaign.json" 2>&1)$([[ -e "$CD" ]] && echo ', still there')" closed
}
not_closed() {  # not_closed <label>: the close that just ran stopped before the archive
  if [[ "$rc" != 0 ]]; then ok; else bad "R18 ($M, $1): close exits non-zero"; fi
  eq "R18 ($M, $1): nothing is archived, and the campaign isn't closed" \
    "$([[ -e "$ARC" ]] && echo archived)$(jq -r .status "$ST" 2>&1)" "$(jq -r .status "$WORK/base/$M/.agent/moab/$C/campaign.json")"
}
lessons_are() {  # lessons_are <label> <AGENTS.md lines> <CLAUDE.local.md lines>
  eq "R16, R19 ($M, $1): the lessons proposal" "$(sed -n '/^## For AGENTS.md$/,$p' "$ARC/lessons-proposal.md" 2>&1)" \
    "$(printf '## For AGENTS.md\n\n%s\n\n## For CLAUDE.local.md\n\n%s\n' "$2" "$3")"
}

# ---- The groups --------------------------------------------------------------------------------------------------
g_happy() {
  local a b c d k before
  fresh happy
  out=$(sed -n 3p "$J"); has "R17 ($M): a new journal's opening line names follow-ups" '[Ff]ollow-ups?'
  before=$(cat "$J")
  for k in followup follow-ups idea; do
    mb journal "$C" add "$k" --text 'Not a kind.'
    code "($M): the kind $k is refused" 2; has "R17 ($M): the refusal of $k names the five kinds" 'decision, lesson, dead-end, quirk or follow-up'
  done
  eq "($M): a refused kind records nothing" "$(cat "$J")" "$before"

  stage_is running
  mb journal "$C" add follow-up --text 'Give the widget cache a limit. It grows without one.'
  code "R17 ($M): a follow-up is recorded" 0; hasF "R17 ($M): and says so, with the running stage" 'journal: follow-up recorded (S1)'
  mb journal "$C" add lesson --text 'Warm the cache first.'
  printf 'Rename the widget flag.\nThree callers use it.\n' > "$P-text.md"
  mb journal "$C" add follow-up --file "$P-text.md"
  mb journal "$C" add dead-end --text 'Caching by name.'
  stage_is finished
  mb journal "$C" add decision --text 'Keep one cache.'
  mb journal "$C" add follow-up --text 'Document the widget cache. The README has nothing on it.'
  mb journal "$C" add quirk --text 'The test host is slow.'
  mb journal "$C" add follow-up --text 'Drop the old widget. Nobody uses it.'
  a=$(sed -n 5p "$J") b=$(sed -n 12p "$J")
  eq "R17 ($M): a follow-up's journal line has the other kinds' format" "$a" \
    "- $WHEN [S1] **follow-up:** Give the widget cache a limit. It grows without one."
  eq "R17 ($M): outside a run its stage is check-in" "$b" "- $WHEN [check-in] **follow-up:** Drop the old widget. Nobody uses it."

  [[ ! -e "$BF" ]] || bail "the $M fixture already has a backlog"
  mkdir -p "$P/sub/dir"
  mbin "$CORE" "$P/sub/dir" close "$C"
  closed "no backlog yet, from a subdirectory"
  list_all
  eq "R17 ($M): the backlog holds the four follow-ups and nothing else" "$(jq length <<<"$BL")" 4
  filed first 5 S1 'Give the widget cache a limit. It grows without one.'; titled first 5 S1 'Give the widget cache a limit'
  filed second 7 S1 'Rename the widget flag. Three callers use it.'; titled second 7 S1 'Rename the widget flag'
  filed third 10 check-in 'Document the widget cache. The README has nothing on it.'; titled third 10 check-in 'Document the widget cache'
  filed fourth 12 check-in 'Drop the old widget. Nobody uses it.'; titled fourth 12 check-in 'Drop the old widget'
  reported happy
  lessons_are happy "$(printf '%s\n' '- Warm the cache first. (from S1, lesson)' '- Caching by name. (from S1, dead-end)' '- Keep one cache. (from check-in, decision)')" \
    '- The test host is slow. (from check-in)'
  c=$(cat "$BF" 2>&1); mb close "$C"
  code "R18 ($M): closing it again is refused" 2
  d=$(cat "$BF" 2>&1); eq "R18 ($M): and leaves the backlog alone" "$d" "$c"
}

g_third() {
  local n f=() t i said nl=$'\n'
  fresh third
  ks backlog add --kind idea --title 'An older idea' --text 'Synthetic.' --by test >/dev/null || bail "can't seed the backlog ($M)"
  t=(Alpha Bravo Charlie Delta)
  for i in 0 1 2 3; do note S1 follow-up "${t[i]} needs a second look. Later is fine."; f+=("$n"); note S1 lesson "Lesson $i."; done
  knobs fail-add-3
  wrapped close "$C"; said=$out
  not_closed "third add fails"
  eq "R18 ($M): close stops at the failed add" "$(adds)" 3
  out=$said
  for i in 2 3; do has "R18 ($M): the message names the filed B-$i" "(^|[^0-9A-Za-z-])B-$i([^0-9]|\$)"; done
  hasnt "R18 ($M): and no B-id that was never filed" 'B-[45]([^0-9]|$)'
  for i in 0 1 2 3; do
    out=$said; has "R18 ($M): the message names the entry on journal line ${f[i]}" "(^|[^0-9-])${f[i]}([^0-9]|\$)|${t[i]} needs"
  done
  eq "R18 ($M): the state records what was filed, line by line" "$(jq -cS '.closed_items' "$ST" 2>&1)" "{\"${f[0]}\":\"B-2\",\"${f[1]}\":\"B-3\"}"
  list_all; eq "R18 ($M): the two filed are in the backlog" "$(jq -c '[.[].num]' <<<"$BL")" '[1,2,3]'

  knobs; wrapped close "$C"
  closed "the close after a failed one"
  eq "R18 ($M): the second close adds only the other two" "$(adds)" 2
  list_all; eq "R18 ($M): four follow-ups in all" "$(jq '[.[] | select(.kind == "follow-up")] | length' <<<"$BL")" 4
  for i in 0 1 2 3; do filed "${t[i]}" "${f[i]}" S1 "${t[i]} needs a second look. Later is fine."; done
  reported "after a failed close"
  lessons_are "after a failed close" "$(printf -- '- Lesson %s. (from S1, lesson)'"${nl}" 0 1 2 3)" 'Nothing.'
}

g_crash() {
  local n a b before
  fresh crash
  note S1 follow-up 'Echo needs a second look. Later is fine.'; a=$n
  note S1 quirk 'The test host is slow.'
  note check-in follow-up 'Foxtrot needs a second look. Later is fine.'; b=$n

  knobs fail-list; wrapped close "$C"
  not_closed "the list fails"
  eq "R18 ($M): with no list to check against, nothing is filed" "$(adds)" 0

  knobs land-add-2; wrapped close "$C"
  not_closed "an add lands but reports failure"
  list_all; eq "($M) fixture: both adds landed" "$(jq length <<<"$BL")" 2
  ks backlog set B-2 dropped --reason 'A synthetic reason.' >/dev/null 2>&1

  before=$(cat "$BF" 2>&1); knobs fail-list; wrapped close "$C"
  not_closed "the list fails after an unrecorded filing"
  eq "R18 ($M): a failed list isn't an empty backlog: nothing is filed again" "$(cat "$BF" 2>&1)" "$before"

  mb close "$C"
  closed "after an unrecorded filing"
  eq "R18 ($M): the landed entry is found by its source and not filed again" "$(cat "$BF" 2>&1)" "$before"
  list_all
  filed Echo "$a" S1 'Echo needs a second look. Later is fine.'
  filed Foxtrot "$b" check-in 'Foxtrot needs a second look. Later is fine.'
  reported "after an unrecorded filing"
}

g_texts() {
  local n i seed same='Tidy the widget list. ' long='The very same long opening about the widget list goes on and on until well past the cut of' x lines=() texts=() ti=()
  fresh texts
  put() { note check-in follow-up "$1"; lines+=("$n"); texts+=("$1"); }  # put <text>: its index is the call's order
  put "The widget exporter writes every row twice when the list is longer than one page and nobody has looked at why yet. Fix it."  # 0: over 80
  x="Long words and then accents from the seventieth character on, so here: "
  put "${x}éééééééééé漢漢漢漢漢漢漢漢漢漢éééééééééé. Then more."                    # 1: multibyte at the cut
  put 'No full stop in this one'                                                     # 2
  put 'Bump the widget to 1.2.3 in lib/widget.sh first. Then tell the team.'         # 3
  put 'Quote `ticks`, $(touch PWNED), ${HOME}, "two", '\''one'\'' | a pipe, a\nb and 100%s. Then more.'  # 4
  put '--title is a flag, not a title. Then more.'                                   # 5
  put '### A heading that would split the entry. Then more.'                         # 6
  put 'Split · **fields:** on the separator. Then more.'                             # 7
  put "${same}The first reason."                                                     # 8: the older entry's title too
  put "${same}The second reason."                                                    # 9
  put "TIDY the  widget list. The third reason."                                     # 10: the same to backlog add
  put "$long one page. A."                                                           # 11: the same once cut
  put "$long two pages. B."                                                          # 12
  put $'A carriage return\r in the first sentence. Then more.'                       # 13
  # Older entries: the same title from another campaign, and a source that only starts like one of these.
  ks backlog add --kind idea --title 'Tidy the widget list' --text 'Synthetic.' --by test --source "campaign other journal line ${lines[8]} (check-in)" >/dev/null
  ks backlog add --kind follow-up --title 'An entry for a later line' --text 'Synthetic.' --by test --source "$(src "${lines[2]}0" check-in)" >/dev/null
  list_all; [[ "$(jq length <<<"$BL")" == 2 ]] || bail "can't seed the backlog ($M)"
  seed=$(cat "$BF")

  mb close "$C"
  closed "hostile texts"
  list_all; eq "R17 ($M): one entry for each follow-up, beside the two older ones" "$(jq length <<<"$BL")" $(( ${#texts[@]} + 2 ))
  for i in "${!texts[@]}"; do filed "text $i" "${lines[i]}" check-in "${texts[i]%%$'\r'*}"; done
  out=$(ks backlog show "$(entry "${lines[13]}" check-in | jq -r '.[0].id // "B-0"')" 2>&1); hasF "R17 ($M): the text after a carriage return is kept" 'in the first sentence. Then more.'
  for i in 0 1; do cut_ok "text $i" "${lines[i]}" check-in "${texts[i]}" 60; done
  titled "no full stop" "${lines[2]}" check-in 'No full stop in this one'
  titled "a version and a path" "${lines[3]}" check-in 'Bump the widget to 1.2.3 in lib/widget.sh first'
  titled "shell characters" "${lines[4]}" check-in 'Quote `ticks`, $(touch PWNED), ${HOME}, "two", '\''one'\'' | a pipe, a\nb and 100%s'
  titled "a leading dash" "${lines[5]}" check-in '--title is a flag, not a title'
  eq "R17 ($M): nothing in a text ran" "$(find "$P" -name PWNED)" ""
  for i in 8 9 10 11 12; do ti+=("$(title_of "${lines[i]}" check-in)"); done
  for i in 0 1; do out=${ti[i]}; has "R17 ($M): a repeated title still starts with the first sentence (text $((i + 8)))" '^Tidy the widget list'; done
  yes "R17 ($M): no two of the new titles are the same to backlog add" \
    "$(jq '[.[] | select(.by == "moab") | .title | ascii_downcase | gsub("\\s+"; " ")] | length > 0 and length == (unique | length)' <<<"$BL")" "$(printf '%s\n' "${ti[@]}")"
  eq "R18 ($M): the older entries are untouched" "$(head -n "$(wc -l <<<"$seed")" "$BF")" "$seed"
  reported "hostile texts"
  out=$(cd "$P" && KIT_ADAPTER="$A" "$CORE/bin/kit-status" --check 2>&1); hasnt "R17 ($M): --check finds nothing wrong with the backlog" 'B-[0-9]+:'
}

g_clocale() {
  local n a b x y
  fresh clocale
  x='A mostly plain sentence whose accents start only around the cut, about here: éééééééééééé and on. Then more.'
  y=$(printf '漢%.0s' {1..100}); y="$y. Then more."
  note S1 follow-up "$x"; a=$n
  note S1 follow-up "$y"; b=$n
  export LC_ALL=C
  mb close "$C"
  export LC_ALL=C.UTF-8
  closed "LC_ALL=C"
  list_all
  filed "accents, LC_ALL=C" "$a" S1 "$x"; cut_ok "accents, LC_ALL=C" "$a" S1 "$x" 60
  filed "all multibyte, LC_ALL=C" "$b" S1 "$y"; cut_ok "all multibyte, LC_ALL=C" "$b" S1 "$y" 20
  reported "LC_ALL=C"
}

g_cross() {
  local n a tx='Split the **lesson:** and **dead-end:** and **decision:** markers from **quirk:** ones. Later.'
  fresh cross
  note S1 lesson 'See [S1] **follow-up:** in the journal.'
  note S1 follow-up "$tx"; a=$n
  note S1 quirk 'A **follow-up:** marker inside a quirk.'
  mb close "$C"
  closed "markers inside texts"
  list_all; eq "R17 ($M): only the entry marked follow-up is filed" "$(jq length <<<"$BL")" 1
  filed "markers inside texts" "$a" S1 "$tx"
  reported "markers inside texts"
  lessons_are "markers inside texts" '- See [S1] **follow-up:** in the journal. (from S1, lesson)' '- A **follow-up:** marker inside a quirk. (from S1)'
}

g_none() {
  local n
  fresh none
  note S1 lesson 'Warm the cache first.'; note S1 quirk 'The test host is slow.'
  knobs fail-list; wrapped close "$C"
  closed "no follow-up"
  eq "R17 ($M): no follow-up, no backlog file" "$([[ -e "$BF" ]] && echo there)" ""
  BL='[]'; reported "no follow-up"
  lessons_are "no follow-up" '- Warm the cache first. (from S1, lesson)' '- The test host is slow. (from S1)'
}

# ---- Run them ----------------------------------------------------------------------------------------------------
GROUPS_ALL=(happy third crash texts clocale cross none)
group() {  # group <mock> <name>: in its own process; the last line is the count the parent adds up
  M=$1; pass=0 fail=0
  "g_$2"
  printf 'GROUP-DONE %s %s\n' "$pass" "$fail"
}
run "$CORE/bin/moab" --help
eq "the help is 23 lines" "$(wc -l <<<"$out" | tr -d ' ')" 23
has "R17: the help's journal line names the five kinds" 'moab journal <campaign> \[add decision\|lesson\|dead-end\|quirk\|follow-up --text'
out=$(sed -n 24p "$CORE/bin/moab"); has "line 24 of bin/moab is still the exit line" '^# Exit: '

for m in web workspace; do prepare "$m"; done
running=0
for g in "${GROUPS_ALL[@]}"; do
  for m in web workspace; do
    if (( running >= 6 )); then wait -n; running=$((running - 1)); fi
    group "$m" "$g" > "$WORK/logs/$m-$g" 2>&1 &
    running=$((running + 1))
  done
done
wait
for g in "${GROUPS_ALL[@]}"; do
  for m in web workspace; do
    log="$WORK/logs/$m-$g"; last=$(tail -n 1 "$log")
    if [[ "$last" =~ ^GROUP-DONE\ ([0-9]+)\ ([0-9]+)$ ]] && (( BASH_REMATCH[1] + BASH_REMATCH[2] > 0 )); then
      pass=$((pass + BASH_REMATCH[1])) fail=$((fail + BASH_REMATCH[2])); sed '$d' "$log"
    else out=$(cat "$log"); bad "the group $g ($m) died before its end"; fi
  done
done

finish
