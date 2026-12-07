#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold markdown and regexes
# The repo decision log on every surface (core-0-7-0-status T16, tasks.md T15: R12-R15; design §1 and §5). On a
# scratch repo for each mock (mocks/web, one repo; mocks/workspace, specs at a workspace root), each with a scratch
# copy of the mock's kit where the case needs a different REPO_DECISIONS_FILE (the mocks are never changed):
#   1. R12: REPO_DECISIONS_FILE=notes/repo-decisions.md moves every reader and writer: decision add, answer, list,
#      show, list --all, hawthorne questions, the screen, --line, --check and --report. A decoy log at the default
#      path (<specs dir>/decisions.md) is never read or written.
#   2. R12, design §1: unset or empty, the log is <specs dir>/decisions.md. An invalid value (absolute, "..", a ".."
#      component) falls back to that default, and nothing is written at the invalid path.
#   3. R13: with active specs, the screen prints `repo decisions: <n> open, waiting on you: <ids>; get <id> answered by
#      <who>` after its header line and before the first spec block; the header and the --line prefix keep the specs'
#      count; --line adds ` · repo: <n> decisions waiting on you (/decide repo)` after the prefix and the [ask:] counts,
#      before `<slug> next:`. An [ask:] or decided repo entry isn't counted.
#   4. R13: with no active spec and an open repo entry, the screen (after "No active specs."), --line and
#      --line --quiet-if-none show the repo line. With only an [ask:] repo entry, --quiet-if-none stays quiet.
#   5. R14: the whole-repo --check finds, under `repo`, a decided entry with no answer, a deferred one with no default,
#      an entry with no valid status and two entries with one id; well-formed entries give no finding.
#   6. R15: --report lists the open repo entries under "Decisions or help needed" as `Across the project: <question>`,
#      and the ones decided in the period under "Done", worded as a spec's.
# Fail until T16: every case that reads or writes a moved log, every repo line and segment, the repo --check findings
# and the report's repo entries. Pass before and after: the default path, the invalid values' fallback for writers,
# the unchanged prefix and header counts, and the quiet line with no repo entry. Synthetic data only.
# SHOW=1 prints each command's output, KEEP=1 keeps the scratch trees.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C KIT_STATUS_NOW=2026-12-07T09:00:00Z
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE USER_LABEL CHECK_WORKSPACE_REPOS REPO_DECISIONS_FILE
KS="$CORE/bin/kit-status" HW="$CORE/bin/hawthorne"
M="" ROOT="" SPECS="" KIT=""
MOVED=notes/repo-decisions.md

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasnotF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
yes_() { ok; }
no_() { out=$1; bad "$2"; }

mkkit() {  # mkkit <name> <mock> [<REPO_DECISIONS_FILE line>]: a scratch copy of a mock's kit, the key replaced; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2 lines
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  lines=$(grep -v '^REPO_DECISIONS_FILE=' "$d/kit/adapter.conf") || { echo "Bail out! can't read the $m mock's adapter.conf" >&2; exit 2; }
  if (( $# > 2 )); then printf '%s\n%s\n' "$lines" "$3" > "$d/kit/adapter.conf"
  else printf '%s\n' "$lines" > "$d/kit/adapter.conf"; fi
  printf '%s\n' "$d/kit/adapter.conf"
}
setup() {  # setup <mock> <dir> <kit adapter.conf>: a kit-enabled repo (web) or workspace (workspace) at $WORK/<dir>
  M=$1; KIT=$3; ROOT="$WORK/$2"
  case "$1" in
    web) new_git "$ROOT"; mkdir -p "$ROOT/.kit"; printf 'BASE_BRANCH=main\n' > "$ROOT/.kit/mock.conf"; SPECS=docs/specs
         printf '.agent/\n' >> "$ROOT/.git/info/exclude" ;;
    workspace) mkdir -p "$ROOT/.wskit" "$ROOT/src"; printf 'BASE_BRANCH=main\n' > "$ROOT/.wskit/kit.conf"
               new_git "$ROOT/src/pkga"; SPECS=specs ;;
  esac
  mkdir -p "$ROOT/$SPECS"
}
ks() { out=$(cd "$ROOT" && KIT_ADAPTER="$KIT" "$KS" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
ksq() { out=$(cd "$ROOT" && KIT_ADAPTER="$KIT" "$KS" "$@" 2>/dev/null); rc=$?; if (( SHOW )); then printf '\n$ kit-status %s (stdout)\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }
hw() { out=$(cd "$ROOT" && KIT_ADAPTER="$KIT" "$HW" "$@" 2>&1); rc=$?; if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi; return 0; }

body() {  # the rest of a complete brief (CORE-RULES labels in full)
  printf '%s\n' '**Why it matters now:** synthetic.' '**Context:** synthetic.' '**Options:**' \
    '  A. One, small.' '  B. Two, large.' \
    "**Recommendation:** A because it's smaller. Confidence: high." \
    '  What would change it: nothing. If it turns out wrong: an hour.' '**Timeline impact:** none.'
}
brief() {  # brief <file> <question>: a brief to pass with --file
  { printf '### D-1: %s   [blocks: T1]  [reversible: yes]\n' "$2"; body; } > "$1"
}
entry() {  # entry <n> <question and tags> <status line> [<line>...]: one log entry, to stdout
  printf '\n### D-%s: %s   [blocks: T1]  [reversible: yes]\n%s\n' "$1" "$2" "$3"
  (( $# > 3 )) && printf '%s\n' "${@:4}"
  body
}
log_head() { printf '# Decisions - repo\n\nSynthetic.\n'; }
mkspec() {  # mkspec <slug> [<decisions.md content>]: requirements, a one-task plan, and an init + sync
  mkdir -p "$ROOT/$SPECS/$1"
  printf '# %s\n\nSynthetic.\n' "$1" > "$ROOT/$SPECS/$1/requirements.md"
  printf '%s\n' '# Plan' '' '## Task index' '| id | size | deps | milestones | goal |' '|---|---|---|---|---|' \
    '| T1 | S | - | - | name the synthetic module |' > "$ROOT/$SPECS/$1/plan.md"
  [[ -z "${2:-}" ]] || printf '%s\n' "$2" > "$ROOT/$SPECS/$1/decisions.md"
  (cd "$ROOT" && KIT_ADAPTER="$KIT" "$KS" init "$1" >/dev/null 2>&1 && KIT_ADAPTER="$KIT" "$KS" sync "$1" >/dev/null 2>&1) \
    || { echo "Bail out! init $1 ($M)" >&2; exit 2; }
}
section() {  # section <bold title>: the lines of the report's section, from $out
  awk -v t="**$1**" '$0 == t { on = 1; next } on && /^$/ { exit } on { print }' <<<"$out"
}
lineno() {  # lineno <ERE>: the first line of $out that matches, or 0
  local n; n=$(grep -nE -m1 -- "$1" <<<"$out" | cut -d: -f1); printf '%s\n' "${n:-0}"
}
OPEN='**Status:** open · **Raised:** 2026-12-01 by lead'
DECIDED='**Status:** decided · **Raised:** 2026-12-01 by lead · **Decided:** 2026-12-05'
DEFERRED='**Status:** deferred-with-default · **Raised:** 2026-12-01 by lead · **Deferred:** 2026-12-05'

# ---- 1: a moved log (R12) ---------------------------------------------------------------------------------------
moved_cases() {  # moved_cases <mock>
  local k decoy before after q1="Which synthetic colour should the banner use?" q2="Which synthetic font should the footer use?"
  k=$(mkkit "moved-$1" "$1" "REPO_DECISIONS_FILE=$MOVED")
  setup "$1" "$1-moved" "$k"
  decoy="$ROOT/$SPECS/decisions.md"
  { log_head
    entry 1 'Which decoy name should the sidebar use?' "$DECIDED"
    entry 2 'Which decoy shape should the header use?' "$OPEN"; } > "$decoy"
  before=$(cksum < "$decoy")
  brief "$WORK/b1-$1.md" "$q1"; brief "$WORK/b2-$1.md" "$q2"

  ks decision add repo --file "$WORK/b1-$1.md" --by test-writer
  code "$M: R12: decision add repo works with the key set" 0
  hasF "$M: R12: add names the moved log" "D-1 added to $MOVED"
  if [[ -f "$ROOT/$MOVED" ]]; then yes_; else no_ "$(ls -R "$ROOT/notes" 2>&1)" "$M: R12: add writes $MOVED"; fi
  ks decision add repo --file "$WORK/b2-$1.md" --by test-writer
  hasF "$M: R12: the second entry is D-2 in the moved log" "D-2 added to $MOVED"
  ks decision answer repo D-1 --status decided --answer 'A, the small one.'
  code "$M: R12: decision answer repo works with the key set" 0
  hasF "$M: R12: answer names the moved log" "D-1 decided (recorded in $MOVED)"
  after=$(cksum < "$decoy")
  eq "$M: R12: the decoy at $SPECS/decisions.md is never written" "$after" "$before"
  out=$(cat "$ROOT/$MOVED" 2>/dev/null)
  has "$M: R12: the moved log holds D-1's answer" '^\*\*Answer \(user\):\*\* A, the small one\.'
  has "$M: R12: the moved log holds D-2 open" '^\*\*Status:\*\* open'

  ks decision list repo
  code "$M: R12: decision list repo exits 0" 0
  has "$M: R12: list reads the moved log's D-1" "^repo D-1 +decided .*$q1"
  has "$M: R12: list reads the moved log's D-2" "^repo D-2 +open .*$q2"
  hasnt "$M: R12: list doesn't read the decoy" 'decoy'
  ks decision show repo D-2
  code "$M: R12: decision show repo D-2 exits 0" 0
  hasF "$M: R12: show reads the moved log" "### D-2: $q2"
  hasnt "$M: R12: show doesn't read the decoy" 'decoy'
  ks decision list --all
  has "$M: R12: list --all reads the moved log" "^repo D-2 +open .*$q2"
  hasnt "$M: R12: list --all doesn't read the decoy" 'decoy'
  hw questions nothing-here
  code "$M: R12: hawthorne questions exits 0" 0
  hasF "$M: R12: hawthorne questions has the repo log's section" '### Open decisions, repo log'
  hasF "$M: R12: hawthorne questions lists the moved log's open entry" "$q2"
  hasnt "$M: R12: hawthorne questions doesn't read the decoy" 'decoy'

  ks
  has "$M: R12: the screen's repo line reads the moved log" '^repo decisions: 1 open, waiting on you: D-2$'
  ks --line
  eq "$M: R12: --line reads the moved log" "$out" 'kit-status: no active specs · repo: 1 decision waiting on you (/decide repo)'
  mkdir -p "$(dirname "$ROOT/$MOVED")"  # before T16 nothing created it; the append below must still run
  { printf '\n'; entry 3 'Which synthetic icon should the menu use?' "$DECIDED"; } >> "$ROOT/$MOVED"
  ks --check
  has "$M: R12: --check reads the moved log" '^MISMATCH +repo: D-3 is decided, but has no recorded answer$'
  hasnt "$M: R12: --check doesn't read the decoy" '^MISMATCH +repo: D-1 '
  ks --report --since 2026-12-01 --no-record
  code "$M: R12: --report exits 0" 0
  out=$(section 'Decisions or help needed')
  hasF "$M: R12: the report's help section reads the moved log" "- Across the project: $q2"
  hasnt "$M: R12: the report's help section doesn't read the decoy" 'decoy'
}
moved_cases web
moved_cases workspace

# ---- 2: the default, and invalid values (R12, design §1) ----------------------------------------------------------
default_cases() {  # default_cases <mock>
  local k v n=0 q="Which synthetic label should the button use?"
  brief "$WORK/bd-$1.md" "$q"
  for v in unset '' ; do
    n=$((n + 1))
    if [[ "$v" == unset ]]; then k=$(mkkit "default-$1-$n" "$1"); else k=$(mkkit "default-$1-$n" "$1" "REPO_DECISIONS_FILE="); fi
    setup "$1" "$1-default-$n" "$k"
    ks decision add repo --file "$WORK/bd-$1.md"
    code "$M: R12 ($v): add works" 0
    hasF "$M: R12 ($v): the log is $SPECS/decisions.md" "D-1 added to $SPECS/decisions.md"
    if [[ -f "$ROOT/$SPECS/decisions.md" ]]; then yes_; else no_ "" "$M: R12 ($v): $SPECS/decisions.md is written"; fi
    ks decision list repo
    has "$M: R12 ($v): list reads it" "^repo D-1 +open .*$q"
  done
  for v in "$WORK/outside-$1/abs-decisions.md" ../outside-decisions.md notes/../../outside-decisions.md .. notes/..; do
    n=$((n + 1))
    k=$(mkkit "default-$1-$n" "$1" "REPO_DECISIONS_FILE=$v")
    setup "$1" "$1-default-$n" "$k"
    ks decision add repo --file "$WORK/bd-$1.md"
    code "$M: design §1: add works with the invalid value '$v'" 0
    hasF "$M: design §1: '$v' falls back to $SPECS/decisions.md" "D-1 added to $SPECS/decisions.md"
    if [[ -f "$ROOT/$SPECS/decisions.md" ]]; then yes_; else no_ "" "$M: design §1: '$v': $SPECS/decisions.md is written"; fi
    if [[ -e "$WORK/outside-$1/abs-decisions.md" || -e "$WORK/outside-decisions.md" ]]; then
      no_ "$(ls "$WORK")" "$M: design §1: '$v': nothing is written outside the checkout"
    else yes_; fi
    ks decision answer repo D-1 --status decided --answer 'B.'
    hasF "$M: design §1: '$v': answer uses the default too" "D-1 decided (recorded in $SPECS/decisions.md)"
  done
  # A reader on the fallback: the screen's repo line reads the default log.
  ks decision add repo --file "$WORK/b1-$1.md"
  ks
  has "$M: design §1: with an invalid value the screen reads the default log" '^repo decisions: 1 open, waiting on you: D-2$'
}
default_cases web
default_cases workspace

# ---- 3: the screen and --line with active specs (R13) -------------------------------------------------------------
line_cases() {  # line_cases <mock>
  local k hdr rl first
  k=$(mkkit "line-$1" "$1")
  setup "$1" "$1-line" "$k"
  mkspec alpha "$(log_head; entry 1 'Which synthetic name should T1 use?' "$OPEN")"
  mkspec beta "$(log_head; entry 1 'Which synthetic case should T1 use? [ask: Pat]' "$OPEN")"
  ks --line
  code "$M: control: --line before any repo entry" 0
  has "$M: control: the prefix counts the specs' entry" '^kit-status: 2 active specs · 1 decision waiting on you · '
  hasnt "$M: control: no repo segment without a repo log" 'repo:'
  ks
  hasnt "$M: control: no screen repo line without a repo log" '^repo decisions'

  { log_head
    entry 1 'Which synthetic colour should the banner use?' "$OPEN"
    entry 2 'Which synthetic vendor should the mailer use? [ask: Pat]' "$OPEN"
    entry 3 'Which synthetic font should the footer use?' "$OPEN"
    entry 4 'Which synthetic icon should the menu use?' "$DECIDED" '**Answer (user):** A.'; } > "$ROOT/$SPECS/decisions.md"
  ks
  code "$M: the screen renders with a repo log" 0
  has "$M: R13: the screen header keeps the specs' count" '^2 active specs · 1 decision waiting on you$'
  has "$M: R13: the screen shows the repo line, Pat's entry last" '^repo decisions: 3 open, waiting on you: D-1, D-3; get D-2 answered by Pat$'
  hdr=$(lineno '^2 active specs · '); rl=$(lineno '^repo decisions: '); first=$(lineno '^alpha  ')
  if (( hdr > 0 && rl > hdr && first > rl )); then yes_; else no_ "header $hdr, repo line $rl, first block $first"$'\n'"$out" "$M: R13: the repo line is after the header and before the first spec block"; fi

  ks --line
  code "$M: --line with a repo log exits 0" 0
  eq "$M: R13: --line is one line" "$(wc -l <<<"$out" | tr -d ' ')" 1
  has "$M: R13: the prefix is unchanged, counting only the specs' entries" '^kit-status: 2 active specs · 1 decision waiting on you · '
  has "$M: R13: --line adds the repo segment, counting only the entries waiting on you" ' · repo: 2 decisions waiting on you \(/decide repo\) · '
  has "$M: R13: the segment comes after the prefix and the [ask:] counts, before <slug> next:" \
    '^kit-status: 2 active specs · 1 decision waiting on you · ([^·]*waiting on Pat · )+repo: 2 decisions waiting on you \(/decide repo\) · [a-z]+ next: '
  ksq --line --quiet-if-none
  has "$M: R13: --quiet-if-none prints the same segment with active specs" ' · repo: 2 decisions waiting on you \(/decide repo\) · '
}
line_cases web
line_cases workspace

# ---- 4: no active spec (R13) -----------------------------------------------------------------------------------------
noactive_cases() {  # noactive_cases <mock>
  local k nas
  k=$(mkkit "none-$1" "$1")
  setup "$1" "$1-none" "$k"
  ks --line
  eq "$M: control: no spec, no repo log: --line" "$out" 'kit-status: no active specs'
  ksq --line --quiet-if-none
  eq "$M: control: no spec, no repo log: --quiet-if-none prints nothing" "$out" ''

  { log_head; entry 1 'Which synthetic vendor should the mailer use? [ask: Pat]' "$OPEN"; } > "$ROOT/$SPECS/decisions.md"
  ks
  has "$M: R13: no spec, Pat's repo entry: the screen still shows it" '^repo decisions: 1 open; get D-1 answered by Pat$'
  ksq --line --quiet-if-none
  eq "$M: R13: an [ask:] repo entry isn't counted: --quiet-if-none stays quiet" "$out" ''
  ks --line
  hasnt "$M: R13: an [ask:] repo entry isn't counted on --line" 'repo: [0-9]+ decision'

  { log_head
    entry 1 'Which synthetic colour should the banner use?' "$OPEN"
    entry 2 'Which synthetic vendor should the mailer use? [ask: Pat]' "$OPEN"
    entry 3 'Which synthetic font should the footer use?' "$OPEN"; } > "$ROOT/$SPECS/decisions.md"
  ks
  code "$M: the screen with no active spec exits 0" 0
  has "$M: control: the screen still says No active specs." '^No active specs\.$'
  has "$M: R13: no spec: the screen shows the repo line" '^repo decisions: 3 open, waiting on you: D-1, D-3; get D-2 answered by Pat$'
  nas=$(lineno '^No active specs\.$')
  if (( nas > 0 )) && (( $(lineno '^repo decisions: ') == nas + 1 )); then yes_; else no_ "$out" "$M: R13: the repo line follows No active specs."; fi
  ks --line
  eq "$M: R13: no spec: --line shows the repo line" "$out" 'kit-status: no active specs · repo: 2 decisions waiting on you (/decide repo)'
  ksq --line --quiet-if-none
  eq "$M: R13: no spec: --quiet-if-none shows the repo line" "$out" 'kit-status: no active specs · repo: 2 decisions waiting on you (/decide repo)'
}
noactive_cases web
noactive_cases workspace

# ---- 5: --check on the repo log (R14) --------------------------------------------------------------------------------
check_cases() {  # check_cases <mock>
  local k
  k=$(mkkit "check-$1" "$1")
  setup "$1" "$1-check" "$k"
  { log_head
    entry 1 'Which synthetic colour should the banner use?' "$OPEN"
    entry 2 'Which synthetic font should the footer use?' "$DECIDED" '**Answer (user):** A.' '**Unblocked:** T1'
    entry 3 'Which synthetic icon should the menu use?' "$DEFERRED" '**Deferred (user):** A applies.'; } > "$ROOT/$SPECS/decisions.md"
  ks --check
  code "control: $M: a well-formed repo log passes --check" 0
  hasnt "control: $M: no finding under repo for well-formed entries" '^MISMATCH +repo:'

  { log_head
    entry 1 'Which synthetic colour should the banner use?' "$OPEN"
    entry 2 'Which synthetic font should the footer use?' "$DECIDED" '**Answer (user):** A.'
    entry 3 'Which synthetic icon should the menu use?' "$DEFERRED" '**Deferred (user):** A applies.'
    entry 4 'Which synthetic label should the button use?' "$DECIDED"
    entry 5 'Which synthetic badge should the card use?' "$DEFERRED"
    entry 6 'Which synthetic border should the table use?' "$OPEN"
    entry 6 'Which synthetic shadow should the modal use?' "$OPEN"
    entry 7 'Which synthetic spacing should the list use?' '**Status:** pondering · **Raised:** 2026-12-01 by lead'; } > "$ROOT/$SPECS/decisions.md"
  ks --check
  code "$M: R14: --check fails on a broken repo log" 1
  has "$M: R14: a decided repo entry with no answer" '^MISMATCH +repo: D-4 is decided, but has no recorded answer$'
  has "$M: R14: a deferred repo entry with no default" '^MISMATCH +repo: D-5 is deferred, but records no default$'
  has "$M: R14: two repo entries with one id" '^MISMATCH +repo: two decisions share the id D-6$'
  has "$M: R14: a repo entry with no valid status" '^MISMATCH +repo: D-7 has no valid status line'
  hasnt "$M: R14: no finding for the well-formed D-1, D-2 or D-3" '^MISMATCH +repo: D-[123] '
}
check_cases web
check_cases workspace

# ---- 6: --report (R15) ---------------------------------------------------------------------------------------------------
report_cases() {  # report_cases <mock>
  local k done_s help_s
  k=$(mkkit "report-$1" "$1")
  setup "$1" "$1-report" "$k"
  mkspec alpha "$(log_head; entry 1 'Which synthetic name should T1 use?' "$OPEN")"
  { log_head
    entry 1 'Which synthetic colour should the banner use?' "$OPEN"
    entry 2 'Which synthetic font should the footer use?' "$DECIDED" '**Answer (user):** A.'
    entry 3 'Which synthetic icon should the menu use?' "$DEFERRED" '**Deferred (user):** A applies.'
    entry 4 'Which synthetic vendor should the mailer use?' "$DECIDED" '**Answer (Pat):** B.'
    entry 5 'Which synthetic badge should the card use?' '**Status:** decided · **Raised:** 2026-10-01 by lead · **Decided:** 2026-10-02' '**Answer (user):** A.'
    entry 6 'Which synthetic border should the table use?' '**Status:** superseded · **Raised:** 2026-12-01 by lead · **Superseded:** 2026-12-04' '**Superseded (user):** by D-7.'; } > "$ROOT/$SPECS/decisions.md"
  ks --report --since 2026-12-01 --no-record
  code "$M: --report with a repo log exits 0" 0
  done_s=$(section Done); help_s=$(section 'Decisions or help needed')
  out=$help_s
  hasF "$M: R15: the open repo entry is under Decisions or help needed" '- Across the project: Which synthetic colour should the banner use?'
  hasF "$M: control: the spec's open entry is still there" '- alpha: Which synthetic name should T1 use?'
  hasnotF "$M: R15: a decided repo entry isn't help needed" 'footer'
  out=$done_s
  hasF "$M: R15: a repo entry decided in the period is under Done" '- Across the project: decision made on "Which synthetic font should the footer use?"'
  hasF "$M: R15: a deferred one, worded as a spec's" '- Across the project: took the default on "Which synthetic icon should the menu use?"'
  hasF "$M: R15: one answered by Pat, worded as a spec's" '- Across the project: decision made by Pat on "Which synthetic vendor should the mailer use?"'
  hasnotF "$M: R15: one decided before the period isn't" 'badge'
  hasnotF "$M: R15: a superseded one isn't" 'border'
  hasnotF "$M: R15: an open one isn't done" 'banner'
}
report_cases web
report_cases workspace

finish
