#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes with backticks
# A kit-issue's redaction and versions line, and kit-status backlog export (core-0-7-0-backlog T4, tasks.md T3: R12,
# R13, R16, R17, R18; design §2, §3, §8, §9). On a scratch copy of each mock's kit (mocks/web: one repo, docs/specs,
# config .kit/mock.conf; mocks/workspace: specs and .wskit/kit.conf at a workspace root), with the repo config's
# IDENTIFIER_PATTERNS a synthetic ticket id (tkt- and four digits):
#   1. R13: with a bad IDENTIFIER_PATTERNS, a kit-issue add exits 2, names IDENTIFIER_PATTERNS, and writes nothing,
#      both with no backlog file and with one.
#   2. R12: a kit-issue's title and text go through redact_ids (an ARN-shaped id, a run of twelve digits built at run
#      time, and the pattern's id each become [id]), and the entry gets `- **Versions:** core <VERSION>, <KIT_NAME>
#      <KIT_VERSION>` after its status line (design §2), both with --text-file and --text. A follow-up's text isn't
#      redacted and has no versions line (design §9).
#   3. R16: export's first line is `# Backlog export, <today>`, its second `core <VERSION> · <n> entries (...)` and
#      says what was scrubbed; each entry is its heading, `- <kind> · <size> · target <t> · <status> · filed <date>`,
#      a kit-issue's `- Versions: ...` line and its text, oldest first. Open entries by default; --kind and --status
#      filter, and the count follows. No Source line, nor a source's text, is in any export.
#   4. R17 [PROPERTY]: rounds of adds of every kind, with titles, sources and text generated from a fixed RANDOM seed
#      (printed on failure; SEED=<n> replays one) holding absolute and home paths, @example.com addresses, links and
#      pattern ids. After each round, `export --status all` holds every entry, and no line of it holds a path, a home
#      path, an address, a link, a pattern id, or any of the generated values' marker words.
#   5. R18: with IDENTIFIER_PATTERNS made bad after the adds, export prints nothing to stdout, exits 2, names
#      IDENTIFIER_PATTERNS, and leaves the file as it was.
# Fails until T4 lands: add writes kit-issues as given, and `export` is an unknown backlog verb. Synthetic data only;
# no git history needed. SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-09T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
unset IDENTIFIER_PATTERNS
KS="$CORE/bin/kit-status"
DAY=2026-12-09
VER=$(tr -d '[:space:]' < "$CORE/VERSION")
[[ -n "$VER" ]] || { echo "Bail out! no VERSION" >&2; exit 2; }
VERRE=${VER//./\\.}
PAT='tkt-[0-9][0-9][0-9][0-9]'
BADPAT='tkt-('
D12=$(printf '%06d%06d' 482173 905516)  # a twelve-digit id, built here so no file holds the run
SEED=${SEED:-7310}
M="" ROOT="" SPECS="" BL="" CONF="" KITV="" err=""

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }

setup() {  # setup <mock>: a scratch copy of the mock's kit, and a kit-enabled repo (web) or workspace at $WORK/<mock>
  M=$1; ROOT="$WORK/$1"
  mkdir -p "$WORK/kits/$1"
  cp -R "$CORE/tests/mocks/$1/kit" "$WORK/kits/$1/" || { echo "Bail out! can't copy the $1 mock" >&2; exit 2; }
  export KIT_ADAPTER="$WORK/kits/$1/kit/adapter.conf"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; CONF="$ROOT/.kit/mock.conf"; SPECS=docs/specs; KITV='mock-web-kit 1.2.3'
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; CONF="$ROOT/.wskit/kit.conf"; new_git "$ROOT/src/pkga"; SPECS=specs
               KITV='mock-workspace-kit 0.9.0' ;;
  esac
  mkdir -p "$ROOT/$SPECS"; BL="$ROOT/$SPECS/backlog.md"
  pattern "$PAT"
}
pattern() { printf 'BASE_BRANCH=main\nIDENTIFIER_PATTERNS=%s\n' "$1" > "$CONF"; }  # pattern <ERE>: the repo config
ks() { out=$(cd "$ROOT" && "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n(%s) $ kit-status %s\n%s\nexit %s\n' "$M" "$*" "$out" "$rc"; fi; return 0; }
kso() {  # kso <args>: stdout in $out, stderr in $err, the exit in $rc
  out=$(cd "$ROOT" && "$KS" "$@" 2>"$WORK/err"); rc=$?; err=$(cat "$WORK/err")
  if (( SHOW )); then printf '\n(%s) $ kit-status %s (stdout)\n%s\n(stderr)\n%s\nexit %s\n' "$M" "$*" "$out" "$err" "$rc"; fi
  return 0
}
snap() { if [[ -f "$BL" ]]; then cksum < "$BL"; else echo 'no backlog.md'; fi; }
trim_end() { awk '{ l[NR] = $0 } END { n = NR; while (n > 0 && l[n] == "") n--; for (i = 1; i <= n; i++) print l[i] }'; }
block() {  # block <n>: entry B-<n> from the file, its heading to the next heading, trailing blank lines dropped
  awk -v h="### B-$1: " 'index($0, h) == 1 { on = 1; print; next } on && /^### B-[0-9]+: / { exit } on { print }' "$BL" | trim_end
}
ids() {  # the ids of $out's entry headings, in order, space-separated
  local l; l=$(grep -oE '^### B-[0-9]+' <<<"$out"); [[ -z "$l" ]] || paste -sd' ' - <<<"${l//'### '/}"
}
export_ok() {  # export_ok <label>: the last export exited 0 and printed its header line first
  code "$1: export exits 0" 0
  eq "$1: line 1 is the export's header" "$(sed -n 1p <<<"$out")" "# Backlog export, $DAY"
}

cases() {  # cases <mock>
  local o f before want
  setup "$1"

  # ---- 1: R13, a bad IDENTIFIER_PATTERNS ---------------------------------------------------------------------------
  pattern "$BADPAT"
  ks backlog add --kind kit-issue --size S --title 'Synthetic refused kit issue' --text 'Synthetic tkt-1111.'
  code "$M: R13: a kit-issue add with a bad IDENTIFIER_PATTERNS exits 2" 2
  hasF "$M: R13: the refusal names IDENTIFIER_PATTERNS" 'IDENTIFIER_PATTERNS'
  eq "$M: R13: with no backlog file, it creates none" "$(snap)" 'no backlog.md'
  pattern "$PAT"

  # ---- 2: R12, a kit-issue's redaction and versions line -----------------------------------------------------------
  f="$WORK/$M-issue.md"
  printf '%s\n' "The synthetic guard refused arn:synth:iam::$D12:role/synth-role" \
    "Ticket tkt-7302 and account $D12 stay out." 'A plain synthetic line stays as it is.' > "$f"
  ks backlog add --kind kit-issue --size S --by lead --title "Synthetic guard refuses tkt-4821 on $D12" --text-file "$f"
  code "$M: R12: a kit-issue add exits 0" 0
  want=$(printf '%s\n' '### B-1: Synthetic guard refuses [id] on [id]' \
    '- **Kind:** kit-issue · **Size:** S · **Target:** none' \
    "- **Status:** open · **Filed:** $DAY by lead" \
    "- **Versions:** core $VER, $KITV" \
    '- **Source:** none' \
    '- **Revisit when:** none' \
    '' \
    'The synthetic guard refused [id]' \
    'Ticket [id] and account [id] stay out.' \
    'A plain synthetic line stays as it is.')
  if [[ -f "$BL" ]]; then
    eq "$M: R12: B-1's lines: title and text redacted, the versions line after the status line" "$(block 1)" "$want"
    out=$(cat "$BL")
    hasnt "$M: R12: no pattern id is written" 'tkt-[0-9]{4}'
    hasntF "$M: R12: no twelve-digit id is written" "$D12"
    hasntF "$M: R12: no ARN is written" 'arn:synth'
  else out=""; bad "$M: R12: the kit-issue add writes $SPECS/backlog.md"; fi

  ks backlog add --kind kit-issue --size M --title 'Synthetic hook quirk' --text "The synthetic hook names tkt-5150 twice: tkt-5151."
  code "$M: R12: a kit-issue add with --text exits 0" 0
  out=$(block 2)
  hasF "$M: R12: --text is redacted too" 'The synthetic hook names [id] twice: [id].'
  eq "$M: R12: B-2's line 4 is the versions line" "$(sed -n 4p <<<"$out")" "- **Versions:** core $VER, $KITV"

  ks backlog add --kind follow-up --size L --source 'synthsrcmark review round' --title 'Synthetic follow-up keeps ids' \
    --text 'The synthetic follow-up names tkt-6060 as given.'
  code "$M: a follow-up add exits 0" 0
  out=$(block 3)
  hasF "$M: design §9: a follow-up's text isn't redacted" 'The synthetic follow-up names tkt-6060 as given.'
  hasntF "$M: R12: a follow-up has no versions line" '**Versions:**'

  # ---- 1 again: R13 with a file ------------------------------------------------------------------------------------
  pattern "$BADPAT"
  before=$(snap)
  ks backlog add --kind kit-issue --size S --title 'Synthetic second refused issue' --text 'Synthetic tkt-2222.'
  code "$M: R13: a kit-issue add with a bad IDENTIFIER_PATTERNS exits 2 (with a file)" 2
  hasF "$M: R13: the refusal names IDENTIFIER_PATTERNS (with a file)" 'IDENTIFIER_PATTERNS'
  eq "$M: R13: the file is as it was" "$(snap)" "$before"
  pattern "$PAT"

  # ---- 3: R16, the export's header, entries and filters ------------------------------------------------------------
  ks backlog add --kind idea --size M --target v0.8.0 --source 'synthsrcmark idea source' --title 'Synthetic gadget idea' \
    --text 'The synthetic gadget idea needs a second look.'
  ks backlog add --kind limit --size S --title 'Synthetic known limit' --text 'The synthetic limit is known.'
  ks backlog set B-5 dropped --reason 'no longer synthetic'
  ks backlog set B-3 'done' v0.7.0
  ks backlog list --status all
  eq "$M: the setup's five entries are in the file" "$(grep -cE '^B-[0-9]+  ' <<<"$out")" 5

  kso backlog export
  export_ok "$M: R16: export"
  o=$out
  eq "$M: R16: the default export is the open entries, oldest first" "$(ids)" 'B-1 B-2 B-4'; out=$o
  has "$M: R16: line 2 names the core's version and the count" "^core $VERRE · 3 entries"
  out=$(sed -n 2p <<<"$o"); hasF "$M: R16: line 2 says what was scrubbed" 'Scrubbed:'; out=$o
  has "$M: R16: B-1's heading" '^### B-1: Synthetic guard refuses \[id\] on \[id\]$'
  has "$M: R16: B-1's summary line" "^- kit-issue · S · target none · open · filed $DAY( by lead)?$"
  hasF "$M: R16: B-1's versions line" "- Versions: core $VER, $KITV"
  hasF "$M: R16: B-1's text" 'A plain synthetic line stays as it is.'
  has "$M: R16: B-4's summary line" "^- idea · M · target v0\\.8\\.0 · open · filed $DAY( by [^ ]+)?$"
  hasF "$M: R16: B-4's text" 'The synthetic gadget idea needs a second look.'
  hasnt "$M: R16: no Source line" 'Source'
  hasntF "$M: R16: no source's text" 'synthsrcmark'

  kso backlog export --kind kit-issue
  export_ok "$M: R16: export --kind kit-issue"
  o=$out
  eq "$M: R16: --kind kit-issue is B-1 and B-2" "$(ids)" 'B-1 B-2'; out=$o
  has "$M: R16: --kind's count" "^core $VERRE · 2 entries"
  out=$(sed -n 2p <<<"$o"); hasF "$M: R16: line 2 names the kind filter" 'kit-issue'; out=$o

  kso backlog export --status all
  export_ok "$M: R16: export --status all"
  o=$out
  eq "$M: R16: --status all is every entry" "$(ids)" 'B-1 B-2 B-3 B-4 B-5'; out=$o
  has "$M: R16: --status all's count" "^core $VERRE · 5 entries"
  has "$M: R16: B-3's summary line shows its status" "^- follow-up · L · target none · done v0\\.7\\.0 · filed $DAY"
  has "$M: R16: B-5's summary line shows its status" "^- limit · S · target none · dropped: no longer synthetic · filed $DAY"
  hasnt "$M: R16: no Source line (all)" 'Source'
  hasntF "$M: R16: no source's text (all)" 'synthsrcmark'
  hasnt "$M: R16, R17: the follow-up's pattern id is scrubbed in the export" 'tkt-[0-9]{4}'

  kso backlog export --status dropped
  export_ok "$M: R16: export --status dropped"
  o=$out
  eq "$M: R16: --status dropped is B-5" "$(ids)" 'B-5'; out=$o
  has "$M: R16: --status dropped's count" "^core $VERRE · 1 entr"

  kso backlog export --kind idea --status all
  export_ok "$M: R16: export --kind idea --status all"
  eq "$M: R16: --kind idea --status all is B-4" "$(ids)" 'B-4'

  # ---- 4: R17 [PROPERTY] -------------------------------------------------------------------------------------------
  local round n=5 k kind marks=() t src txt r1 r2 r3 r4 r5 pre fail0 bad_line
  RANDOM=$SEED
  fail0=$fail
  for round in 1 2 3; do
    for _ in 1 2 3 4 5 6 7 8; do
      n=$((n + 1))
      r1=$RANDOM r2=$RANDOM r3=$RANDOM r4=$RANDOM r5=$RANDOM
      marks+=("synthp$r1" "synthh$r2" "synthu$r3" "synthe$r4" "synthl$r5")
      k=$((RANDOM % 4)); kind=$(cut -d' ' -f$((k + 1)) <<<'follow-up idea kit-issue limit')
      case $((RANDOM % 6)) in 0) pre='' ;; 1) pre='see ' ;; 2) pre='(' ;; 3) pre='`' ;; 4) pre='"' ;; *) pre="'" ;; esac
      case $((RANDOM % 5)) in
        0) t="Synthetic item $n at /srv/synthp$r1/data" ;;
        1) t="Synthetic item $n in ~/synthh$r2/notes" ;;
        2) t="Synthetic item $n for synthe$r4@example.com" ;;
        3) t="Synthetic item $n from https://synthl$r5.example.org/x" ;;
        *) t="Synthetic item $n is tkt-$(printf '%04d' $((RANDOM % 10000)))" ;;
      esac
      src="synthsrcmark /home/synthu$r3/src/x and synthe$r4@example.com"
      txt=$(printf '%s\n' \
        "${pre}/srv/synthp$r1/data/run.log failed for synthe$r4@example.com." \
        "/home/synthu$r3/work/out and ~/synthh$r2/notes/today were open." \
        "Mail synthe$r4@example.org, or read https://synthl$r5.example.org/a/b?c=1 (and http://example.com/synthl$r5)." \
        "Ticket tkt-$(printf '%04d' $((RANDOM % 10000))) is linked, also (tkt-$(printf '%04d' $((RANDOM % 10000)))) and ${pre}~/synthh$r2/x." \
        "A plain synthetic line, number $n.")
      ks backlog add --kind "$kind" --size '?' --source "$src" --title "$t" --text "$txt"
      [[ "$rc" == 0 ]] || bad "$M: R17 seed $SEED: setup add $n ($kind) exits 0"
    done
    kso backlog export --status all
    code "$M: R17 seed $SEED round $round: export --status all exits 0" 0
    eq "$M: R17 seed $SEED round $round: the export holds every entry" "$(grep -cE '^### B-[0-9]+: ' <<<"$out")" "$n"
    o=$out
    for bad_line in 'https?://' 'www\.' '@[A-Za-z0-9-]+\.[A-Za-z]' '[~]/' '/home/' '(^|[ (`"'"'"'])/[A-Za-z0-9]' 'tkt-[0-9]{4}' '[Ss]ource'; do
      out=$o; hasnt "$M: R17 seed $SEED round $round: no line of the export matches /$bad_line/" "$bad_line"
    done
    out=$o
    for t in "${marks[@]}"; do
      if grep -qF -- "$t" <<<"$out"; then bad "$M: R17 seed $SEED round $round: the generated value $t is scrubbed"; break; fi
    done
    out=$o; hasntF "$M: R17 seed $SEED round $round: no source's text" 'synthsrcmark'
  done
  (( fail == fail0 )) || echo "# R17 failed on $M with seed $SEED: replay with SEED=$SEED bash $0"

  # ---- 5: R18, a failing scrubber ----------------------------------------------------------------------------------
  pattern "$BADPAT"
  before=$(snap)
  kso backlog export --status all
  code "$M: R18: export with a bad IDENTIFIER_PATTERNS exits 2" 2
  eq "$M: R18: export with a bad IDENTIFIER_PATTERNS prints nothing to stdout" "$out" ''
  out=$err; hasF "$M: R18: the reason names IDENTIFIER_PATTERNS" 'IDENTIFIER_PATTERNS'
  eq "$M: R18: the file is as it was" "$(snap)" "$before"
  kso backlog export
  code "$M: R18: the default export with a bad IDENTIFIER_PATTERNS exits 2" 2
  eq "$M: R18: the default export prints nothing to stdout either" "$out" ''
  pattern "$PAT"
}
cases web
cases workspace

finish
