#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# core-0-7-0-tidy T4 (tasks.md T3; R7, R5's sessions count, R3's stale rule; D-1 A; design §5): kit-info tidy's
# sessions, read from `claude agents --json --all --cwd <kit root>` and nothing else, on both mocks (each copied to
# $WORK/kits/<mock>/kit, KIT_ADAPTER pointing at the copy). The kits hold no linked worktree and no listed branch, so
# every stale entry the summary counts is a session.
# - A stub claude, written here into $WORK/bin (never tests/stub-claude.sh), answers from a mode file. It records each
#   call's arguments, one a line, and what its stdin was (readlink /proc/self/fd/0). tidy runs with stdin from a
#   regular file, so a stub that sees /dev/null proves tidy redirected it.
# - ok: two sessions, one stale (12 days) and one fresh (2 days). startedAt is ISO 8601 for one and epoch milliseconds
#   for the other, computed from the clock (never a literal), and the mocks swap which is which, so each format has to
#   give the right age and staleness. Web's ISO time is whole seconds; the workspace's has milliseconds (.250Z), as a
#   JavaScript toISOString() prints. Each session is one row with its id, name, state and age; cwd and sessionId are
#   never printed; the summary is exact ("1 stale: 0 worktrees, 0 branches, 1 sessions; 0 to clean up: ...", since the
#   script never removes a session, R4/R10); --days 1 makes both stale and --days 13 neither. The stub saw exactly
#   `agents --json --all --cwd <kit root>` (kit root from `kit-info root`), once, with stdin /dev/null, also when tidy
#   runs from a subdirectory (web) or from a repo inside the workspace (the root is then the workspace's).
# - odd startedAt (a string that isn't a date, and none at all): the rows age as ? and are never stale, even --days 0.
# - Each failure prints `sessions: not checked: <why>` and exits 0, with "Nothing stale.": no claude on PATH (a PATH
#   with every claude filtered out); a stub that prints the two sessions and exits 3; one that prints them and then
#   sleeps 10 s with KIT_TIDY_SESSIONS_SECS=1 (tidy must give up well before the sleep ends); `{}`; `[1, "two"]`;
#   plain text. The stub's stderr and plain text never show, and a failing stub's sessions aren't listed. Every
#   failing stub was called exactly once (so "not checked" means it was tried, not skipped).
# - --no-sessions never calls the stub and lists no session.
# - $HOME/.claude/jobs/x/state.json, mode 000 (synthetic content): tidy still exits 0, lists the sessions, and no
#   message names state.json, the jobs directory or a permission error. The mode is restored before the test ends
#   (and by an EXIT trap).
# Formatting assumptions (the spec fixes the tokens, not whole lines; the implementer builds to these):
#   1. One line per session, holding its id, name and state as whole tokens and its age as `<n>d` or `<n> day(s)`, or
#      `?` when startedAt can't be read. No other line holds a session's id.
#   2. The listing names where sessions come from (design §5's header line): some line holds "claude agents".
#   3. The summary is stdout's last line, in R5's exact words.
#   4. "sessions: not checked: <why>" starts a line of stdout or stderr, with a non-empty <why>.
# Clock: KIT_TIDY_NOW (epoch seconds). Synthetic data only, every tree under $WORK. Needs no git history of this repo.
# SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git and kit-info root print physical paths
export GIT_CEILING_DIRECTORIES="$WORK"
unset MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG BASE_BRANCH_FALLBACKS KIT_TIDY_SESSIONS_SECS
KI="$CORE/bin/kit-info"
NOW=1790000000 DAY=86400 HOUR=3600
export KIT_TIDY_NOW=$NOW
cd "$WORK" || exit 2

JOBSTATE="$HOME/.claude/jobs/x/state.json"
restore_jobs() { [[ -e "$JOBSTATE" ]] && chmod 600 "$JOBSTATE" 2>/dev/null; return 0; }
trap restore_jobs EXIT

# ---- Helpers --------------------------------------------------------------------------------------------------------
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
setup_fail() { out="${2:-}"; bad "setup: $1"; finish; exit 1; }
iso() { date -u -d "@$1" "+%Y-%m-%dT%H:%M:%S${2:-}Z"; }  # iso <epoch> [<.fraction>]: callers check the result
# mkrepo <dir> [web]: a repo on main with one commit 30 days old; with web, it commits the web mock's marker too.
mkrepo() {
  local d; d="@$(( NOW - 30 * DAY )) +0000"
  mkdir -p "$1"; git init -q -b main "$1" || setup_fail "git init $1"
  printf '# synthetic\n' > "$1/README.md"
  mkdir -p "$1/docs"; printf 'synthetic\n' > "$1/docs/notes.md"
  if [[ "${2:-}" == web ]]; then mkdir -p "$1/.kit"; printf 'BASE_BRANCH=main\n' > "$1/.kit/mock.conf"; fi
  git -C "$1" add -A
  GIT_COMMITTER_DATE=$d GIT_AUTHOR_DATE=$d git -C "$1" commit -qm init || setup_fail "first commit in $1"
}

# The stub. Mode from $WORK/stub.mode; calls recorded in $WORK/stub.args ("--call--", then one argument a line) and
# $WORK/stub.stdin (one line a call).
cat > "$WORK/bin/claude" <<EOF
#!/bin/sh
W='$WORK'
printf '%s\n' '--call--' >> "\$W/stub.args"
for a in "\$@"; do printf '%s\n' "\$a" >> "\$W/stub.args"; done
s=\$(readlink /proc/self/fd/0 2>/dev/null) || s="unknown"
printf '%s\n' "\$s" >> "\$W/stub.stdin"
mode=\$(cat "\$W/stub.mode")
case "\$mode" in
  ok) cat "\$W/stub.json" ;;
  odd) cat "\$W/stub-odd.json" ;;
  exit3) cat "\$W/stub.json"; echo "synthetic-stub-stderr-marker" >&2; exit 3 ;;
  slow) cat "\$W/stub.json"; exec sleep 10 ;;
  obj) printf '{}\n' ;;
  nonobj) printf '[1, "two"]\n' ;;
  text) printf 'synthetic-plain-text-marker, not json\n' ;;
  *) echo "stub: unknown mode \$mode" >&2; exit 99 ;;
esac
EOF
chmod +x "$WORK/bin/claude" || setup_fail "chmod the stub"
printf 'synthetic stdin that claude must never see\n' > "$WORK/stdin.txt"

# A PATH with no claude on it: each PATH dir holding one is replaced by a dir of links to everything else in it.
NOPATH="" i=0
IFS=: read -ra PDIRS <<<"$PATH"
for d in "${PDIRS[@]}"; do
  [[ -n "$d" && -d "$d" ]] || continue
  if [[ -e "$d/claude" ]]; then
    i=$(( i + 1 )); sd="$WORK/noclaude-$i"; mkdir -p "$sd"
    find "$d" -mindepth 1 -maxdepth 1 ! -name claude -exec ln -s -t "$sd" {} + 2>/dev/null || true
    d=$sd
  fi
  NOPATH+="${NOPATH:+:}$d"
done
CHK=$(PATH=$NOPATH type -P claude) || CHK=""
[[ -z "$CHK" ]] || setup_fail "a claude is still on the filtered PATH: $CHK"
for t in git jq timeout bash date; do
  PATH=$NOPATH type -P "$t" >/dev/null || setup_fail "the filtered PATH lost $t"
done

# tidy_at <dir> [args...]: kit-info tidy run in <dir> with stdin from a regular file. TPATH is its PATH, TSECS (when
# set) its KIT_TIDY_SESSIONS_SECS. OUT is stdout, ERR stderr, out both, rc the exit, ELAPSED the seconds it took.
# The stub's records are emptied first.
TPATH=$PATH TSECS=""
tidy_at() {
  local d=$1 t0; shift
  : > "$WORK/stub.args"; : > "$WORK/stub.stdin"
  t0=$SECONDS
  OUT=$(cd "$d" && { [[ -z "$TSECS" ]] || export KIT_TIDY_SESSIONS_SECS=$TSECS; } \
    && PATH=$TPATH "$KI" tidy "$@" 2>"$WORK/tidy.err" <"$WORK/stdin.txt"); rc=$?
  ELAPSED=$(( SECONDS - t0 ))
  ERR=$(cat "$WORK/tidy.err"); out=$OUT${ERR:+$'\n'$ERR}
  if (( SHOW )); then printf '\n$ (in %s) kit-info tidy %s\n%s\n' "$d" "$*" "$out"; fi
}
calls() { local n; n=$(grep -c '^--call--$' "$WORK/stub.args"); printf '%s' "${n:-0}"; }
tok() { printf '(^|[^A-Za-z0-9/_.-])%s([^A-Za-z0-9/_.-]|$)' "$1"; }  # tok <text>: as a whole token
age() { printf '(^|[^0-9A-Za-z])%s ?d(ays?)?([^A-Za-z]|$)' "$1"; }    # age <n>: "<n>d" or "<n> day(s)"
# row <id> <check>...: the one line of OUT holding <id> as a token; +ERE must match it, -ERE must not, =text in it.
row() {
  local id=$1 lines n c R; shift
  lines=$(grep -E -- "$(tok "$id")" <<<"$OUT")
  if [[ -z "$lines" ]]; then n=0; else n=$(wc -l <<<"$lines"); n=${n// /}; fi
  if (( n != 1 )); then out=$OUT; bad "$LBL: one row for session $id (found $n)"; return 0; fi
  ok; R=$(sed -E 's/[[:space:]]+$//' <<<"$lines")
  for c in "$@"; do
    case $c in
      +*) if grep -qE -- "${c#+}" <<<"$R"; then ok; else out="row: $R"; bad "$LBL: session $id's row matches /${c#+}/"; fi ;;
      -*) if grep -qE -- "${c#-}" <<<"$R"; then out="row: $R"; bad "$LBL: session $id's row must not match /${c#-}/"; else ok; fi ;;
      =*) if grep -qF -- "${c#=}" <<<"$R"; then ok; else out="row: $R"; bad "$LBL: session $id's row holds '${c#=}'"; fi ;;
    esac
  done
}
last_is() { eq "$LBL: $1" "$(tail -n 1 <<<"$OUT")" "$2"; }
SUM1="1 stale: 0 worktrees, 0 branches, 1 sessions; 0 to clean up: kit-info tidy --script prints the script."
SUM2="2 stale: 0 worktrees, 0 branches, 2 sessions; 0 to clean up: kit-info tidy --script prints the script."
# called_once <root>: the stub ran once, with exactly agents --json --all --cwd <root>, and stdin /dev/null.
called_once() {
  local want got
  want=$(printf '%s\n' --call-- agents --json --all --cwd "$1")
  got=$(cat "$WORK/stub.args")
  eq "$LBL: claude was called once, with exactly agents --json --all --cwd <kit root>" "$got" "$want"
  eq "$LBL: claude's stdin was /dev/null" "$(cat "$WORK/stub.stdin")" "/dev/null"
}
# not_checked <label>: the failure form (R7): exit 0, the not-checked line, no session listed, Nothing stale.
not_checked() {
  LBL=$1
  code "$LBL: exits 0" 0
  has "$LBL: sessions: not checked: <why>" '^sessions: not checked: [^[:space:]]'
  hasntF "$LBL: no session from the stub is listed" synth-stale-session
  hasntF "$LBL: no session from the stub is listed (fresh)" synth-fresh-session
  last_is "nothing stale counted" "Nothing stale."
}

# ---- Per mock -------------------------------------------------------------------------------------------------------
for MOCK in web workspace; do
  mkdir -p "$WORK/kits/$MOCK/kit"; cp -R "$CORE/tests/mocks/$MOCK/kit/." "$WORK/kits/$MOCK/kit/"
  export KIT_ADAPTER="$WORK/kits/$MOCK/kit/adapter.conf"
  if [[ $MOCK == web ]]; then
    RUN="$WORK/web-kit"; mkrepo "$RUN" web; SUB="$RUN/docs"
    STALE_AT=$(iso "$(( NOW - 12 * DAY - HOUR ))"); FRESH_AT=$(( (NOW - 2 * DAY - HOUR) * 1000 + 250 ))
    STALE_FMT=iso FRESH_FMT=ms
  else
    RUN="$WORK/ws-kit"; mkdir -p "$RUN/.wskit"; printf 'BASE_BRANCH=main\n' > "$RUN/.wskit/kit.conf"
    mkrepo "$RUN/src/pkg-one"; SUB="$RUN/src/pkg-one"
    STALE_AT=$(( (NOW - 12 * DAY - HOUR) * 1000 + 250 )); FRESH_AT=$(iso "$(( NOW - 2 * DAY - HOUR ))" .250)
    STALE_FMT=ms FRESH_FMT=iso
  fi
  for x in "$STALE_AT" "$FRESH_AT"; do [[ "$x" =~ ^[0-9]+$|^20[0-9-]+T[0-9:.]+Z$ ]] || setup_fail "$MOCK: a startedAt didn't compute: '$x'"; done
  ROOT=$(cd "$RUN" && "$KI" root) || setup_fail "$MOCK: kit-info root in $RUN"
  [[ "$ROOT" == "$RUN" ]] || setup_fail "$MOCK: kit-info root is $ROOT, wanted $RUN"
  SUBROOT=$(cd "$SUB" && "$KI" root) || setup_fail "$MOCK: kit-info root in $SUB"
  [[ "$SUBROOT" == "$RUN" ]] || setup_fail "$MOCK: kit-info root in $SUB is $SUBROOT, wanted $RUN"

  # startedAt as a JSON string (ISO) or number (epoch milliseconds).
  sa() { if [[ $1 == ms ]]; then printf '%s' "$2"; else printf '"%s"' "$2"; fi; }
  printf '[{"id":"synth-stale-session","name":"nightly-old-job","kind":"background","state":"failed","startedAt":%s,"cwd":"%s/synthetic-cwd-marker","sessionId":"synthetic-sessionid-marker"},{"id":"synth-fresh-session","name":"nightly-new-job","kind":"background","state":"running","startedAt":%s,"cwd":"%s/synthetic-cwd-marker","sessionId":"synthetic-sessionid-marker-two"}]\n' \
    "$(sa "$STALE_FMT" "$STALE_AT")" "$RUN" "$(sa "$FRESH_FMT" "$FRESH_AT")" "$RUN" > "$WORK/stub.json"
  jq -e 'length == 2' "$WORK/stub.json" >/dev/null || setup_fail "$MOCK: stub.json isn't the two sessions"
  printf '[{"id":"synth-odd-session","name":"odd-date-job","kind":"background","state":"idle","startedAt":"synthetic-not-a-date"},{"id":"synth-nodate-session","name":"no-date-job","kind":"background","state":"idle"}]\n' \
    > "$WORK/stub-odd.json"

  # -- The listing (R7, R5, R3) --
  echo ok > "$WORK/stub.mode"
  TPATH=$PATH TSECS=""
  tidy_at "$RUN"
  LBL="$MOCK sessions"
  code "$LBL: exits 0" 0
  called_once "$ROOT"
  row synth-stale-session "+$(tok nightly-old-job)" "+$(tok failed)" "+$(age 12)"
  row synth-fresh-session "+$(tok nightly-new-job)" "+$(tok running)" "+$(age 2)"
  out=$OUT
  hasntF "$LBL: cwd isn't printed" synthetic-cwd-marker
  hasntF "$LBL: sessionId isn't printed" synthetic-sessionid-marker
  hasntF "$LBL: not the not-checked form" "sessions: not checked"
  hasF "$LBL: the listing says where sessions come from" "claude agents"
  last_is "one stale session ($STALE_FMT startedAt; the $FRESH_FMT one is fresh)" "$SUM1"

  tidy_at "$RUN" --days 1
  LBL="$MOCK sessions --days 1"
  code "$LBL: exits 0" 0
  last_is "both sessions are stale" "$SUM2"
  tidy_at "$RUN" --days 13
  LBL="$MOCK sessions --days 13"
  code "$LBL: exits 0" 0
  row synth-stale-session "+$(age 12)"
  last_is "neither session is stale" "Nothing stale."

  # <root> is kit-info root, not the directory tidy runs in.
  tidy_at "$SUB"
  LBL="$MOCK sessions from ${SUB#"$WORK"/}"
  code "$LBL: exits 0" 0
  called_once "$ROOT"

  # -- startedAt that is neither ISO 8601 nor epoch milliseconds: age ?, never stale --
  echo odd > "$WORK/stub.mode"
  tidy_at "$RUN" --days 0
  LBL="$MOCK odd startedAt --days 0"
  code "$LBL: exits 0" 0
  row synth-odd-session "+$(tok odd-date-job)" '+(^|[[:space:]])\?([[:space:]]|$)'
  row synth-nodate-session "+$(tok no-date-job)" '+(^|[[:space:]])\?([[:space:]]|$)'
  last_is "an unreadable age is never stale" "Nothing stale."

  # -- Each failure: sessions: not checked: <why>, exit 0 (R7, R6) --
  echo ok > "$WORK/stub.mode"
  TPATH=$NOPATH
  tidy_at "$RUN"
  not_checked "$MOCK no claude on PATH"
  eq "$LBL: the stub on the normal PATH wasn't reached" "$(calls)" 0
  TPATH=$PATH

  echo exit3 > "$WORK/stub.mode"
  tidy_at "$RUN"
  not_checked "$MOCK claude exits 3"
  called_once "$ROOT"
  hasntF "$LBL: claude's stderr isn't shown" synthetic-stub-stderr-marker

  echo slow > "$WORK/stub.mode"
  TSECS=1
  tidy_at "$RUN"
  not_checked "$MOCK claude slower than KIT_TIDY_SESSIONS_SECS=1"
  if (( ELAPSED <= 7 )); then ok; else bad "$LBL: tidy gave up on the slow claude (took ${ELAPSED}s, the stub sleeps 10s)"; fi
  eq "$LBL: claude was called once" "$(calls)" 1
  TSECS=""

  echo obj > "$WORK/stub.mode"
  tidy_at "$RUN"
  not_checked "$MOCK claude prints {}"
  called_once "$ROOT"

  echo nonobj > "$WORK/stub.mode"
  tidy_at "$RUN"
  not_checked "$MOCK claude prints an array of non-objects"
  called_once "$ROOT"

  echo text > "$WORK/stub.mode"
  tidy_at "$RUN"
  not_checked "$MOCK claude prints plain text"
  called_once "$ROOT"
  hasntF "$LBL: the raw output isn't shown" synthetic-plain-text-marker

  # -- --no-sessions never calls claude --
  echo ok > "$WORK/stub.mode"
  tidy_at "$RUN" --no-sessions
  LBL="$MOCK --no-sessions"
  code "$LBL: exits 0" 0
  eq "$LBL: claude was never called" "$(calls)" 0
  hasntF "$LBL: no session listed" synth-stale-session
  last_is "no session counted" "Nothing stale."

  # -- Claude Code's own files are never read (D-1 A) --
  mkdir -p "${JOBSTATE%/*}"
  printf '{"synthetic":"not a real credential"}\n' > "$JOBSTATE"
  chmod 000 "$JOBSTATE" || setup_fail "chmod 000 $JOBSTATE"
  tidy_at "$RUN"
  LBL="$MOCK with a mode-000 jobs state.json"
  code "$LBL: exits 0" 0
  called_once "$ROOT"
  row synth-stale-session "+$(age 12)"
  out=$OUT${ERR:+$'\n'$ERR}
  hasntF "$LBL: no message names state.json" state.json
  hasntF "$LBL: no message names the jobs directory" .claude/jobs
  hasnt "$LBL: no permission error" '[Pp]ermission denied'
  last_is "the summary is as before" "$SUM1"
  restore_jobs; rm -rf "$HOME/.claude/jobs"
done

finish
