#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks
# The backlog's store and its add, set, list and show (core-0-7-0-backlog T2, tasks.md T1: R1-R11, R14, R15, R19;
# design §2 and §3). On a scratch repo for each mock (mocks/web, one repo with docs/specs; mocks/workspace, specs at a
# workspace root), each with a linked worktree:
#   1. R19: with no backlog file, list says "No open entries.", --json is [], and show exits 2, from the main checkout
#      and from the worktree. A refused add creates no file.
#   2. R1, R2: the first add writes the header and one entry, line for line as design §2 shows them, and prints
#      `B-1 added to <specs dir>/backlog.md`. More adds append B-2, B-3, B-4 (--text-file, the defaults for target,
#      source and revisit, and no --by), and every earlier byte stays (R3).
#   3. R14: list's line (id, kind, size, target, title), oldest first; --kind, --target and --status filter; --json's
#      eleven fields. R15: show prints the whole entry and only it; an unknown id exits 2.
#   4. R4, R5, R8, R11: set to specced, done, merged (written `merged into B-<m>`), dropped (--reason and
#      --reason-file, its first line only) and open, and set target; each changes exactly one line.
#   5. R7: an add whose normalised title matches an entry that isn't dropped is refused, naming its id; a dropped
#      entry's title may be added again.
#   6. R6, R8: each refusal exits 2, names the problem, and leaves the file byte for byte (R6's missing or invalid
#      kind, size, title and text, a line starting `### `, a field with a newline, a title over 120 characters;
#      R8's unknown id, merged into an unknown id or itself, dropped with no reason).
#   7. R2: ids are one more than the highest in the file, with gaps and an out-of-order id written by hand.
#   8. R10: two adds started together both succeed, with two different ids.
#   9. R9 (web): in a linked worktree add and set refuse with exit 2, say to list the entry in the final message,
#      and write nothing anywhere. R19: list and show there read the main checkout's file, not the worktree's copy.
# In a workspace the specs sit at the workspace root, outside any repo, so require_writable has no linked worktree
# to refuse there: case 9's refusal runs on the web mock only, its readers on both.
# Fails until T2 lands: kit-status has no backlog verb. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
KS="$CORE/bin/kit-status"
M="" ROOT="" SPECS="" BL="" WT=""
DAY=2026-12-09
HEADER='Work found but not done. Managed by `kit-status backlog`: add with `kit-status backlog add`, never by hand.'

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasnotF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
hasI() { if grep -qiE -- "$2" <<<"$out"; then ok; else bad "$1 (wanted /$2/, any case)"; fi; }
yes_() { ok; }
no_() { out=$1; bad "$2"; }

setup() {  # setup <mock>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<mock>, and a linked worktree
  M=$1; ROOT="$WORK/$1"
  export KIT_ADAPTER="$CORE/tests/mocks/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n.claude/worktrees/\n' >> "$ROOT/.git/info/exclude"
         WT="$WORK/web-wt"; git -C "$ROOT" worktree add -q -b agent-wt "$WT" main || { echo "Bail out! a linked worktree ($M)" >&2; exit 2; } ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs
               printf '.claude/worktrees/\n' >> "$ROOT/src/pkga/.git/info/exclude"
               WT="$ROOT/src/pkga/.claude/worktrees/x"
               git -C "$ROOT/src/pkga" worktree add -q -b agent-wt "$WT" main || { echo "Bail out! a linked worktree ($M)" >&2; exit 2; } ;;
  esac
  mkdir -p "$ROOT/$SPECS"; BL="$ROOT/$SPECS/backlog.md"
}
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
ksq() { out=$(cd "$ROOT" && "$KS" "$@" 2>/dev/null); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s (stdout)\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
kswt() { out=$(cd "$WT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n(worktree) $ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
ksqwt() { out=$(cd "$WT" && "$KS" "$@" 2>/dev/null); rc=$?; if (( SHOW )); then printf '\n(worktree) $ kit-status %s (stdout)\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
snap() { if [[ -f "$BL" ]]; then cksum < "$BL"; else echo 'no backlog.md'; fi; }
trim_end() {  # stdin with trailing blank lines removed
  awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i] }'
}
block() {  # block <n>: entry B-<n> from the file, its heading to the next heading, trailing blank lines dropped
  awk -v h="### B-$1: " 'index($0, h) == 1 { on = 1; print; next } on && /^### B-[0-9]+: / { exit } on { print }' "$BL" | trim_end
}
line_of() {  # line_of <n> <k>: line k (1 = the heading) of entry B-<n> in the file
  block "$1" | sed -n "${2}p"
}
changed_lines() {  # changed_lines <old> <new>: how many lines differ, or LEN when the line counts differ
  awk 'NR == FNR { a[FNR] = $0; n = FNR; next } { m = FNR; if (a[FNR] != $0) d++ } END { if (n != m) print "LEN"; else print d + 0 }' "$1" "$2"
}
refused() {  # refused <label> <snapshot before>: the last command exited 2 and the file is as it was
  code "$1: exits 2" 2
  eq "$1: writes nothing" "$(snap)" "$2"
}
list_ids() {  # the B-ids at the start of $out's lines, in order, space-separated
  grep -oE '^B-[0-9]+' <<<"$out" | paste -sd' ' -
}

cases() {  # cases <mock>
  local s before f t121 t120 o1 o2 r1 r2 ids want
  setup "$1"

  # ---- 1: no backlog file (R19) --------------------------------------------------------------------------------
  ks backlog list
  code "$M: R19: list with no file exits 0" 0
  has "$M: R19: list with no file says so" '^No open entries\.$'
  ksq backlog list --json
  code "$M: R19: list --json with no file exits 0" 0
  eq "$M: R19: list --json with no file is an empty array" "$(jq -c . <<<"$out" 2>&1)" '[]'
  ks backlog show B-1
  code "$M: R15, R19: show with no file exits 2" 2
  kswt backlog list
  code "$M: R19: list in a linked worktree with no file exits 0" 0
  has "$M: R19: list in a linked worktree with no file says so" '^No open entries\.$'
  ks backlog add --kind bug --size M --title 'Synthetic refused entry' --text 'Synthetic.'
  refused "$M: R6: an invalid kind with no file" 'no backlog.md'
  if [[ -e "$BL" ]]; then no_ "$(ls -la "$ROOT/$SPECS")" "$M: R6: a refused add creates no file"; else yes_; fi

  # ---- 2: adds (R1, R2, R3) ----------------------------------------------------------------------------------------
  ks backlog add --kind follow-up --size M --target v0.8.0 --source 'roadmap-1-0 IB-8' --by lead \
    --title 'Synthetic widget cache' --text 'The synthetic widget cache needs a size limit.'
  code "$M: R2: the first add exits 0" 0
  has "$M: R2: add prints B-1 added to <path>" "^B-1 added to (.*/)?$SPECS/backlog\\.md"
  want=$(printf '%s\n' '# Backlog' '' "$HEADER" '' \
    '### B-1: Synthetic widget cache' \
    '- **Kind:** follow-up · **Size:** M · **Target:** v0.8.0' \
    "- **Status:** open · **Filed:** $DAY by lead" \
    '- **Source:** roadmap-1-0 IB-8' \
    '- **Revisit when:** none' \
    '' \
    'The synthetic widget cache needs a size limit.')
  if [[ -f "$BL" ]]; then eq "$M: R1: the first add writes the header and the entry, line for line (design §2)" "$(trim_end < "$BL")" "$want"
  else no_ "$(ls -la "$ROOT/$SPECS")" "$M: R1: the first add writes $SPECS/backlog.md"; fi

  f="$WORK/$M-text2.md"
  printf '%s\n' 'The synthetic gadget idea, in `two` lines.' 'It names # a hash and x ### y inside a line.' > "$f"
  before=$(stat -c %s "$BL" 2>/dev/null || echo 0); cp "$BL" "$WORK/$M-old" 2>/dev/null || : > "$WORK/$M-old"
  ks backlog add --kind idea --size S --revisit 'after v0.9.0' --by test-writer --title 'Synthetic gadget idea' --text-file "$f"
  code "$M: R2, R11: an add with --text-file exits 0" 0
  has "$M: R2: the second add is B-2" "^B-2 added to (.*/)?$SPECS/backlog\\.md"
  if cmp -s -n "$before" "$WORK/$M-old" "$BL" && (( $(stat -c %s "$BL" 2>/dev/null || echo 0) > before )); then yes_
  else no_ "$(diff "$WORK/$M-old" "$BL" 2>&1)" "$M: R3: the second add only appends"; fi
  want=$(printf '%s\n' '### B-2: Synthetic gadget idea' \
    '- **Kind:** idea · **Size:** S · **Target:** none' \
    "- **Status:** open · **Filed:** $DAY by test-writer" \
    '- **Source:** none' \
    '- **Revisit when:** after v0.9.0' \
    '' \
    'The synthetic gadget idea, in `two` lines.' \
    'It names # a hash and x ### y inside a line.')
  eq "$M: R2, R11: B-2's lines: the defaults for target and source, and the text file verbatim" "$(block 2)" "$want"

  ks backlog add --kind limit --size L --target v0.9.0 --title 'Synthetic queue limit' --text 'A synthetic queue holds at most ten items.'
  code "$M: R2: an add with no --by exits 0" 0
  has "$M: R2: the third add is B-3" '^B-3 added to '
  out=$(line_of 3 3)
  has "$M: R2: with no --by, the status line still has the date" "^- \\*\\*Status:\\*\\* open · \\*\\*Filed:\\*\\* $DAY"
  ks backlog add --kind follow-up --size '?' --target v0.8.0 --by lead --title 'Synthetic sprocket cleanup' --text 'Tidy the synthetic sprockets.'
  has "$M: R2, R5: an add with size ? is B-4" '^B-4 added to '
  out=$(line_of 4 2)
  eq "$M: R5: size ? is written as is" "$out" '- **Kind:** follow-up · **Size:** ? · **Target:** v0.8.0'

  # ---- 3: list and show (R14, R15) ---------------------------------------------------------------------------------
  ks backlog list
  code "$M: R14: list exits 0" 0
  has "$M: R14: list's line for B-1" '^B-1 +follow-up +M +v0\.8\.0 +Synthetic widget cache$'
  has "$M: R14: list's line for B-2" '^B-2 +idea +S +none +Synthetic gadget idea$'
  has "$M: R14: list's line for B-3" '^B-3 +limit +L +v0\.9\.0 +Synthetic queue limit$'
  has "$M: R14: list's line for B-4" '^B-4 +follow-up +\? +v0\.8\.0 +Synthetic sprocket cleanup$'
  eq "$M: R14: list is oldest first" "$(list_ids)" 'B-1 B-2 B-3 B-4'
  ks backlog list --kind idea
  eq "$M: R14: --kind idea lists only B-2" "$(list_ids)" 'B-2'
  ks backlog list --target v0.8.0
  eq "$M: R14: --target v0.8.0 lists B-1 and B-4" "$(list_ids)" 'B-1 B-4'
  ks backlog list --kind limit --target v0.8.0
  eq "$M: R14: filters combine" "$(list_ids)" ''
  code "$M: R14: a filter with no match exits 0" 0
  ks backlog list --kind bug
  code "$M: R5, R14: --kind with an unknown kind is a usage error" 2

  ks backlog show B-2
  code "$M: R15: show exits 0" 0
  eq "$M: R15: show prints the whole entry and only it" "$(trim_end <<<"$out")" "$(block 2)"
  hasnt "$M: R15: show prints no other entry" '^### B-[134]: '
  ks backlog show B-99
  code "$M: R15: show with an unknown id exits 2" 2

  # ---- 4: set (R4, R5, R8, R11) ---------------------------------------------------------------------------------------
  setcase() {  # setcase <label> <entry n> <line k> <wanted line> <set args...>
    local label=$1 n=$2 k=$3 w=$4; shift 4
    cp "$BL" "$WORK/$M-old"
    ks backlog set "$@"
    code "$M: $label: exits 0" 0
    eq "$M: $label: the line" "$(line_of "$n" "$k")" "$w"
    eq "$M: $label: no other line changes" "$(changed_lines "$WORK/$M-old" "$BL")" 1
  }
  setcase 'R4: set specced' 1 3 "- **Status:** specced synth-slug · **Filed:** $DAY by lead" B-1 specced synth-slug
  ks backlog list
  eq "$M: R14: a specced entry isn't open" "$(list_ids)" 'B-2 B-3 B-4'
  ks backlog list --status specced
  eq "$M: R14: --status specced" "$(list_ids)" 'B-1'
  cp "$BL" "$WORK/$M-old"
  ks backlog set B-3 'done' v0.7.0
  code "$M: R4: set done exits 0" 0
  out=$(line_of 3 3)
  has "$M: R4: set done writes done <where>" "^- \\*\\*Status:\\*\\* done v0\\.7\\.0 · \\*\\*Filed:\\*\\* $DAY"
  eq "$M: R4: set done: no other line changes" "$(changed_lines "$WORK/$M-old" "$BL")" 1
  ks backlog list --status 'done'
  eq "$M: R14: --status done" "$(list_ids)" 'B-3'
  setcase 'R4, R5: set merged writes merged into' 4 3 "- **Status:** merged into B-2 · **Filed:** $DAY by lead" B-4 merged B-2
  ks backlog list --status merged
  eq "$M: R14: --status merged" "$(list_ids)" 'B-4'
  f="$WORK/$M-reason.md"
  printf '%s\n' 'Synthetic reason: superseded by the gadget plan.' 'A second synthetic line that is not kept.' > "$f"
  setcase 'R8, R11: set dropped with --reason-file keeps its first line' 2 3 \
    "- **Status:** dropped: Synthetic reason: superseded by the gadget plan. · **Filed:** $DAY by test-writer" B-2 dropped --reason-file "$f"
  out=$(cat "$BL")
  hasnotF "$M: R11: the reason's second line isn't written" 'A second synthetic line'
  ks backlog list --status dropped
  eq "$M: R14: --status dropped" "$(list_ids)" 'B-2'
  setcase 'R4: set open again' 1 3 "- **Status:** open · **Filed:** $DAY by lead" B-1 open
  setcase 'R4: set target' 1 2 '- **Kind:** follow-up · **Size:** M · **Target:** v0.9.0' B-1 target v0.9.0
  ks backlog list --target v0.9.0
  eq "$M: R14: --target counts only open entries by default" "$(list_ids)" 'B-1'
  ks backlog list --target v0.9.0 --status all
  eq "$M: R14: --target with --status all" "$(list_ids)" 'B-1 B-3'
  setcase 'R4: set target none' 1 2 '- **Kind:** follow-up · **Size:** M · **Target:** none' B-1 target none
  cp "$BL" "$WORK/$M-old"
  ks backlog set B-3 dropped --reason 'Synthetic: no longer needed.'
  code "$M: R8: set dropped with --reason exits 0" 0
  out=$(line_of 3 3)
  has "$M: R8: dropped: <why>" "^- \\*\\*Status:\\*\\* dropped: Synthetic: no longer needed\\. · \\*\\*Filed:\\*\\* $DAY"
  eq "$M: R4: set dropped: no other line changes" "$(changed_lines "$WORK/$M-old" "$BL")" 1
  ks backlog list --status all
  eq "$M: R14: --status all lists every entry, oldest first" "$(list_ids)" 'B-1 B-2 B-3 B-4'

  ksq backlog list --status all --json
  code "$M: R14: list --json exits 0" 0
  if jq -e 'type == "array" and length == 4 and (map(.num) == [1, 2, 3, 4])
            and all(.[]; (keys == ["by", "filed", "id", "kind", "num", "revisit", "size", "source", "status", "target", "title"]))' \
       <<<"$out" >/dev/null 2>&1; then yes_
  else no_ "$out" "$M: R14: --json is an array of the eleven fields, oldest first"; fi
  if jq -e '.[0] == {id: "B-1", num: 1, title: "Synthetic widget cache", kind: "follow-up", status: "open", filed: "2026-12-09",
              by: "lead", source: "roadmap-1-0 IB-8", target: "none", size: "M", revisit: "none"}' <<<"$out" >/dev/null 2>&1; then yes_
  else no_ "$out" "$M: R14: --json's B-1 holds each field's value"; fi
  if jq -e '.[3].status == "merged into B-2" and .[1].revisit == "after v0.9.0" and .[1].target == "none" and .[1].kind == "idea"
            and (.[2].status | startswith("dropped"))' <<<"$out" >/dev/null 2>&1; then yes_
  else no_ "$out" "$M: R14: --json's status, revisit and target for B-2, B-3 and B-4"; fi
  ksq backlog list --json
  if jq -e 'map(.id) == ["B-1"]' <<<"$out" >/dev/null 2>&1; then yes_; else no_ "$out" "$M: R14: --json lists the open entries by default"; fi

  # ---- 5: the title check (R7) --------------------------------------------------------------------------------------
  before=$(snap)
  ks backlog add --kind idea --size S --title '  synthetic   WIDGET  Cache ' --text 'Synthetic duplicate.'
  refused "$M: R7: a title matching open B-1 once normalised" "$before"
  has "$M: R7: the refusal names B-1" 'B-1\b'
  ks backlog add --kind idea --size S --title 'SYNTHETIC sprocket cleanup' --text 'Synthetic duplicate.'
  refused "$M: R7: a title matching merged B-4" "$before"
  has "$M: R7: the refusal names B-4" 'B-4\b'
  ks backlog add --kind idea --size S --title 'Synthetic gadget idea' --text 'Synthetic, filed again.'
  code "$M: R7: a dropped entry's title may be added again" 0
  has "$M: R7: it gets the next id" '^B-5 added to '

  # ---- 6: refusals (R6, R8) -----------------------------------------------------------------------------------------
  before=$(snap)
  ks backlog add --size M --title 'Synthetic no kind' --text 'Synthetic.'
  refused "$M: R6: no --kind" "$before"; hasI "$M: R6: names the kind" 'kind'
  ks backlog add --kind bug --size M --title 'Synthetic bad kind' --text 'Synthetic.'
  refused "$M: R5, R6: an unknown kind" "$before"; hasI "$M: R6: names the kind" 'kind'
  ks backlog add --kind idea --size XL --title 'Synthetic bad size' --text 'Synthetic.'
  refused "$M: R5, R6: an unknown size" "$before"; hasI "$M: R6: names the size" 'size'
  ks backlog add --kind bug --size XL --title 'Synthetic two problems' --text 'Synthetic.'
  refused "$M: R6: two problems at once" "$before"
  hasI "$M: R6: names each problem: the kind" 'kind'; hasI "$M: R6: names each problem: the size" 'size'
  ks backlog add --kind idea --size M --text 'Synthetic.'
  refused "$M: R6: no --title" "$before"; hasI "$M: R6: names the title" 'title'
  ks backlog add --kind idea --size M --title '' --text 'Synthetic.'
  refused "$M: R6: an empty title" "$before"; hasI "$M: R6: names the title" 'title'
  ks backlog add --kind idea --size M --title $'Synthetic two\nline title' --text 'Synthetic.'
  refused "$M: R6: a title with a newline" "$before"; hasI "$M: R6: names the title" 'title'
  t121="Synthetic $(printf 'x%.0s' {1..111})"; t120=${t121:0:120}
  ks backlog add --kind idea --size M --title "$t121" --text 'Synthetic.'
  refused "$M: R6: a title of 121 characters" "$before"; hasI "$M: R6: names the title" 'title'
  ks backlog add --kind idea --size M --title 'Synthetic no text'
  refused "$M: R6: no text" "$before"; hasI "$M: R6: names the text" 'text'
  ks backlog add --kind idea --size M --title 'Synthetic empty text' --text ''
  refused "$M: R6: an empty --text" "$before"; hasI "$M: R6: names the text" 'text'
  : > "$WORK/$M-empty.md"
  ks backlog add --kind idea --size M --title 'Synthetic empty file' --text-file "$WORK/$M-empty.md"
  refused "$M: R6: an empty --text-file" "$before"; hasI "$M: R6: names the text" 'text'
  ks backlog add --kind idea --size M --title 'Synthetic missing file' --text-file "$WORK/$M-no-such-file.md"
  refused "$M: R11: a --text-file that doesn't exist" "$before"
  printf '%s\n' 'Synthetic first line.' '### B-9: a synthetic sneaky heading' 'Synthetic last line.' > "$WORK/$M-split.md"
  ks backlog add --kind idea --size M --title 'Synthetic split text' --text-file "$WORK/$M-split.md"
  refused "$M: R6: a text line starting ### " "$before"; has "$M: R6: names the ### line" '###'
  ks backlog add --kind idea --size M --title 'Synthetic split inline' --text '### a synthetic heading'
  refused "$M: R6: --text starting ### " "$before"; has "$M: R6: names the ### line" '###'
  ks backlog add --kind idea --size M --title 'Synthetic split source' --source $'synthetic\n### B-9: sneaky' --text 'Synthetic.'
  refused "$M: R6: --source with a newline" "$before"; hasI "$M: R6: names the source" 'source'
  ks backlog add --kind idea --size M --title 'Synthetic split revisit' --revisit $'later\nmuch later' --text 'Synthetic.'
  refused "$M: R6: --revisit with a newline" "$before"; hasI "$M: R6: names the revisit field" 'revisit'
  ks backlog add --kind idea --size M --title 'Synthetic split target' --target $'v0.8.0\n### B-9: sneaky' --text 'Synthetic.'
  refused "$M: R6: --target with a newline" "$before"; hasI "$M: R6: names the target" 'target'
  ks backlog add --kind idea --size M --by $'lead\n### B-9: sneaky' --title 'Synthetic split by' --text 'Synthetic.'
  refused "$M: R6: --by with a newline" "$before"
  ks backlog add --kind idea --size M --title "$t120" --text 'Synthetic, a title of 120 characters.'
  code "$M: R6: a title of 120 characters is fine" 0
  has "$M: R6: it is B-6" '^B-6 added to '

  before=$(snap)
  ks backlog set B-99 open
  refused "$M: R8: set an unknown id" "$before"
  ks backlog set B-99 target v0.9.0
  refused "$M: R8: set target on an unknown id" "$before"
  ks backlog set B-1 merged B-99
  refused "$M: R8: merged into an unknown id" "$before"
  ks backlog set B-1 merged B-1
  refused "$M: R8: merged into itself" "$before"
  ks backlog set B-1 dropped
  refused "$M: R8: dropped with no reason" "$before"; hasI "$M: R8: names the reason" 'reason'
  ks backlog set B-1 dropped --reason ''
  refused "$M: R8: dropped with an empty reason" "$before"
  ks backlog set B-1 pondering
  refused "$M: R5: an unknown status" "$before"
  ks backlog set B-1
  refused "$M: R5: set with no status" "$before"
  ks backlog frobnicate
  code "$M: an unknown backlog verb is a usage error" 2

  # ---- 7: ids, with gaps and an id out of order (R2) ----------------------------------------------------------------
  { printf '\n%s\n' '### B-20: Synthetic hand-written twenty' '- **Kind:** idea · **Size:** S · **Target:** none' \
      "- **Status:** open · **Filed:** $DAY by test-writer" '- **Source:** none' '- **Revisit when:** none' '' 'Synthetic.'
    printf '\n%s\n' '### B-12: Synthetic hand-written twelve' '- **Kind:** idea · **Size:** S · **Target:** none' \
      "- **Status:** open · **Filed:** $DAY by test-writer" '- **Source:** none' '- **Revisit when:** none' '' 'Synthetic.'
  } >> "$BL"
  ks backlog add --kind idea --size S --title 'Synthetic after the gap' --text 'Synthetic.'
  code "$M: R2: add after a gap exits 0" 0
  has "$M: R2: the id is one more than the highest, gaps and order aside" '^B-21 added to '
  ks backlog show B-12
  code "$M: R2, R15: an id below the highest, out of order, still shows" 0
  hasF "$M: R15: it shows B-12's text" 'Synthetic hand-written twelve'

  # ---- 8: two adds at once (R10) ------------------------------------------------------------------------------------
  ( cd "$ROOT" && "$KS" backlog add --kind idea --size S --title 'Synthetic parallel one' --text 'Synthetic.' > "$WORK/$M-p1.out" 2>&1
    echo $? > "$WORK/$M-p1.rc" ) &
  o1=$!
  ( cd "$ROOT" && "$KS" backlog add --kind idea --size S --title 'Synthetic parallel two' --text 'Synthetic.' > "$WORK/$M-p2.out" 2>&1
    echo $? > "$WORK/$M-p2.rc" ) &
  o2=$!
  wait "$o1" "$o2"
  r1=$(cat "$WORK/$M-p1.rc" 2>/dev/null); r2=$(cat "$WORK/$M-p2.rc" 2>/dev/null)
  out=$(cat "$WORK/$M-p1.out" "$WORK/$M-p2.out" 2>&1)
  eq "$M: R10: both adds exit 0" "$r1 $r2" '0 0'
  ids=$(grep -oE '^B-[0-9]+ added' <<<"$out" | grep -oE '^B-[0-9]+' | sort -t- -k2n | paste -sd' ' -)
  eq "$M: R10: two adds at once get two different ids" "$ids" 'B-22 B-23'
  out=$(cat "$BL")
  eq "$M: R10: the file holds each heading once" "$(grep -cE '^### B-2[23]: Synthetic parallel (one|two)$' <<<"$out")" 2

  # ---- 9: a linked worktree (R9, R19) -------------------------------------------------------------------------------
  kswt backlog list --status all
  code "$M: R19: list in a linked worktree exits 0" 0
  has "$M: R19: list there reads the main checkout's file" '^B-1 +follow-up +M +none +Synthetic widget cache$'
  ksqwt backlog list --status all --json
  if jq -e 'length == 11 and (map(.id) | index("B-23")) != null' <<<"$out" >/dev/null 2>&1; then yes_
  else no_ "$out" "$M: R19: list --json there reads the main checkout's file"; fi
  kswt backlog show B-2
  code "$M: R19: show in a linked worktree exits 0" 0
  hasF "$M: R19: show there reads the main checkout's entry" 'It names # a hash and x ### y inside a line.'
  if [[ "$M" == web ]]; then
    mkdir -p "$WT/$SPECS"
    printf '%s\n' '# Backlog' '' "$HEADER" '' '### B-1: Synthetic decoy entry' '- **Kind:** idea · **Size:** S · **Target:** none' \
      "- **Status:** open · **Filed:** $DAY by test-writer" '- **Source:** none' '- **Revisit when:** none' '' 'Decoy.' > "$WT/$SPECS/backlog.md"
    s=$(cksum < "$WT/$SPECS/backlog.md")
    kswt backlog list --status all
    hasnt "$M: R19: list in a worktree doesn't read the worktree's copy" 'decoy'
    kswt backlog show B-1
    hasF "$M: R19: show in a worktree reads the main checkout's B-1" 'Synthetic widget cache'
    hasnt "$M: R19: show in a worktree doesn't read the worktree's copy" 'decoy'

    before=$(snap)
    kswt backlog add --kind idea --size S --title 'Synthetic from a worktree' --text 'Synthetic.'
    refused "$M: R9: add in a linked worktree" "$before"
    hasI "$M: R9: the refusal says to list it in the final message" 'final message'
    eq "$M: R9: the worktree's copy isn't written either" "$(cksum < "$WT/$SPECS/backlog.md")" "$s"
    kswt backlog set B-1 specced synth-slug
    refused "$M: R9: set in a linked worktree" "$before"
    hasI "$M: R9: set's refusal says to list it in the final message" 'final message'
    eq "$M: R9: set leaves the worktree's copy" "$(cksum < "$WT/$SPECS/backlog.md")" "$s"
  fi
}
cases web
cases workspace

finish
