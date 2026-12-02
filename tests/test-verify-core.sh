#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the snippets and config fixtures are literal shell text: nothing in them may expand
# The agent-verify driver (core-verify T3: R1-R8a, R38), on a $WORK copy of the web mock with no stacks (its
# VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped, plan.md "Pin the mock lines you depend on"). Every run
# calls the core's driver by path ("$CORE/bin/agent-verify"), never the bare name, in scratch git repos under $WORK.
# Tools are stubs in $WORK/bin; nothing reaches the network. Synthetic data only.
#   - usage errors and running outside a git repo exit 2; -h prints the header (AGENTS.md's --help range);
#   - the summary forms of R2 and R12 against the adapter's default VERIFY_PASS_REGEX and VERIFY_LINE_REGEX, the
#     untested clause from preset counters (the sourced runner's finish, UNTESTED_PACKAGES and UNTESTED_FILES);
#   - one log per step at .agent/logs/<mode>-<NN>-<label>.log, the last 40 lines and the path on FAIL, -v streaming;
#   - the not-enabled note names ENABLE_MARKER and ENABLE_HINT and no kit's own file (R4, R5);
#   - config: later REPO_CONFIG files win, then the environment; quotes, " # comments" and "export " parse; nothing
#     is expanded (R6, core-verify D-1: A);
#   - [PROPERTY] R7 over 50 seeded config files, calling the sourced av_load_config;
#   - [PROPERTY] R8a over 50 seeded SKIP / AGENT_VERIFY_SKIP sets, calling the sourced step runner;
#   - R38: the driver and lib/verify/*.sh read no adapter file directly.
# Answers ported from the web kit's lib/verify and lib/vlib/common.sh are pinned here: the usage messages, the
# "extra: <cmd>" label, "full log: <path>", the "<repo> · <branch>" line and the tool-directory excludes.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
shopt -s nullglob
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
POOL=(CFGK_A CFGK_B CFGK_C CFGK_D CFGK_E BASE_BRANCH SPECS_DIR FAKE_IDS TEST_EVIDENCE_REGEX VENDORED_PATHS)
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS RUFF_SECURITY_RULES IDENTIFIER_PATTERNS DIFF_CMD E2E_CMD \
  CI FORCE_COLOR NO_COLOR SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS ENV BASH_ENV CDPATH "${POOL[@]}"
D='$'; BT='`'; TILDE=$'\x7e'   # literal $, backtick and tilde for the config fixtures: none of them may expand

# ---- The kit: the web mock, verify lists dropped ------------------------------------------------------------------
mkdir -p "$WORK/mk" || exit 2
cp -R "$CORE/tests/mocks/web/kit" "$WORK/mk/kit" || exit 2
grep -vE '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=' "$CORE/tests/mocks/web/kit/adapter.conf" > "$WORK/mk/kit/adapter.conf" || exit 2
export KIT_ADAPTER="$WORK/mk/kit/adapter.conf"
PASS_RE=$("$CORE/bin/kit-info" get VERIFY_PASS_REGEX) || exit 2
LINE_RE=$("$CORE/bin/kit-info" get VERIFY_LINE_REGEX) || exit 2
eq "the mock leaves VERIFY_PASS_REGEX at the adapter's default" "$PASS_RE" 'VERIFY [a-z0-9]+: PASS'
eq "the mock leaves VERIFY_LINE_REGEX at the adapter's default" "$LINE_RE" 'VERIFY [a-z0-9]+: (PASS|FAIL)'

# ---- Stubs ---------------------------------------------------------------------------------------------------------
# vstub: the only "tool" EXTRA_FAST_CMD runs. Its passing forms print "3 passed" (a default test-evidence form), so a
# later evidence step (T4) finds results and the PASS cases here keep passing.
cat > "$WORK/bin/vstub" <<'EOF'
#!/usr/bin/env bash
case ${1:-} in
  ok) echo "vstub ok: 3 passed" ;;
  stream) echo "streamed-line-7781"; echo "vstub: 3 passed" ;;
  tail60) for i in $(seq 1 60); do echo "line-$i"; done; exit 1 ;;
  env) shift; for k in "$@"; do printf '%s=%s\n' "$k" "${!k-<unset>}"; done; echo "vstub env: 3 passed" ;;
  *) echo "vstub: unknown $*"; exit 1 ;;
esac
EOF
printf '#!/usr/bin/env bash\nexit 1\n' > "$WORK/bin/docker"
chmod +x "$WORK/bin/vstub" "$WORK/bin/docker"

# ---- Helpers -------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av() {  # av <dir> <args...>: the core's driver in <dir>; raw output in $raw, colours stripped in $out
  local d=$1; shift
  raw=$(cd "$d" && "$AV" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (%s) agent-verify %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
mkrepo() {  # mkrepo <name> [<config line>...]: a kit-enabled repo at $WORK/<name>, its .kit/mock.conf committed
  local d="$WORK/$1" l; shift
  new_git "$d" "${MKREPO_BRANCH:-main}" || return 2
  mkdir -p "$d/.kit" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm config || return 2
  printf '%s\n' "$d"
}
one_summary() {  # one_summary <label>: exactly one line of $raw matches VERIFY_LINE_REGEX
  local c; c=$(grep -cE -- "$LINE_RE" <<<"$raw")
  if [[ "$c" == 1 ]]; then ok; else bad "$1: exactly one summary line (got $c)"; fi
}
re_ok() {  # re_ok <label> <ERE> [no]: $raw matches the ERE (or doesn't, with "no")
  if grep -qE -- "$2" <<<"$raw"; then
    if [[ "${3:-}" == no ]]; then bad "$1 (must not match /$2/)"; else ok; fi
  elif [[ "${3:-}" == no ]]; then ok; else bad "$1 (wanted /$2/)"; fi
}
file_has() {  # file_has <label> <file> <exact line>
  if [[ -f "$2" ]] && grep -qxF -- "$3" "$2"; then ok
  else out="$(cat "$2" 2>/dev/null || echo "(no file $2)")"; bad "$1 (wanted the line: $3)"; fi
}
steps_n() { sed -nE 's/.*VERIFY [a-z0-9]+: PASS \(([0-9]+) steps.*/\1/p' <<<"$out" | tail -n1; }

# The driver's libraries, sourced the way bin/agent-verify sources them, for the cases that call a function rather
# than the whole command. h.sh <root> <snippet>: exports env.tsv's KEY<TAB>value lines (the environment the driver
# starts with), cds to <root>, sources lib/adapter.sh, lib/common.sh, lib/kit-common.sh and every lib/verify/*.sh with
# the driver's variables set, then sources <snippet>.
H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
if [[ -f "$ROOT/env.tsv" ]]; then while IFS=$'\t' read -r h_k h_v; do export "$h_k=$h_v"; done < "$ROOT/env.tsv"; fi
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=${H_MODE:-fast}; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
chmod +x "$H"
hrun() {  # hrun <root> <snippet text>: h.sh on a snippet; output in $out (colours stripped)
  printf '%s\n' "$2" > "$1/snip.sh"
  out=$(bash "$H" "$1" "$1/snip.sh" 2>&1 </dev/null); rc=$?
  raw=$out; decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ h.sh %s\n%s\n' "$1" "$out"; fi
  return 0
}
hroot() { local d="$WORK/h/$1"; rm -rf "$d"; mkdir -p "$d/.kit" "$d/.agent" || return 2; printf '%s\n' "$d"; }

# =================================================================================================================
# R1: usage errors exit 2 before anything runs; outside a git repo exits 2; -h prints the header
R=$(mkrepo r-usage "EXTRA_FAST_CMD=touch $WORK/usage-ran") || exit 2
for args in "bogus" "fast --bogus" "--nope" "fast extra" "full x" "diff x" "audit x" "paths x" "fast --all x" "e2e a b" "formal a b"; do
  read -r -a argv <<<"$args"
  av "$R" "${argv[@]}"
  code "usage: agent-verify $args exits 2" 2
done
if [[ -e "$WORK/usage-ran" ]]; then bad "a usage error runs no step"; else ok; fi
av "$R" bogus; has "an unknown mode is named" 'unknown mode: bogus'
av "$R" fast --bogus; has "an unknown flag is named" 'unknown flag: --bogus'
av "$R" fast extra; has "a second argument to fast is refused" 'fast takes no argument'
av "$R" e2e a b; has "a third argument is refused" 'unexpected argument: b'
for args in "e2e myfilter" "formal mymodel"; do
  read -r -a argv <<<"$args"
  av "$R" "${argv[@]}"
  hasnt "agent-verify $args: a second argument is allowed" 'takes no argument|unexpected argument|unknown (mode|flag)'
done
rm -f "$WORK/usage-ran"

mkdir -p "$WORK/nogit/sub" || exit 2
av "$WORK/nogit/sub" fast
code "outside a git repo: exit 2" 2
has "outside a git repo: says so" 'not inside a git repo'
range=$(grep -oE '`agent-verify` `[0-9]+,[0-9]+`' "$CORE/AGENTS.md" | grep -oE '[0-9]+,[0-9]+')
range=${range%%$'\n'*}
if [[ -n "$range" ]]; then ok; else out=""; bad "AGENTS.md lists agent-verify's --help range"; fi
want=$(sed -n "${range:-1,1}p" "$AV" 2>/dev/null)
for h in -h --help; do
  av "$WORK/nogit/sub" "$h"
  code "agent-verify $h exits 0, even outside a repo" 0
  eq "agent-verify $h prints the header (sed -n ${range:-?}p)" "$raw" "$want"
done
av "$R" -h
for w in fast full e2e formal diff audit paths --all --accept -v; do has "-h names $w" "(^|[^a-z-])$w([^a-z]|$)"; done
hasnt "-h names no kit's own file or script (R5)" 'verify\.env|enable-repo|web-agent-kit|web kit|kit\.env'

# =================================================================================================================
# R2, R3: summary lines, logs, the step's output, the repo line, the excludes, the CI variables
R=$(mkrepo r-pass 'EXTRA_FAST_CMD=vstub ok') || exit 2
mkdir -p "$R/.agent/logs"; : > "$R/.agent/logs/fast-07-stale.log"; : > "$R/.agent/logs/full-01-keep.log"
av "$R" fast
code "fast with a passing EXTRA_FAST_CMD: exit 0" 0
has "fast: PASS (<n> steps)" 'VERIFY fast: PASS \([0-9]+ steps'
re_ok "the PASS line matches VERIFY_PASS_REGEX" "$PASS_RE"
re_ok "the PASS line matches VERIFY_LINE_REGEX" "$LINE_RE"
one_summary "fast PASS"
has "the dim line names the repo and the branch" 'r-pass · main'
has "EXTRA_FAST_CMD runs as one step, labelled as in the web kit" 'extra: vstub ok'
hasnt "the step's output stays in its log without -v" 'vstub ok: 3 passed'
n=$(steps_n)
logs=("$R"/.agent/logs/fast-[0-9][0-9]-*.log)
eq "one log per step" "${#logs[@]}" "${n:-none}"
file_has "the extra step's log at .agent/logs/fast-01-extra-vstub-ok.log" "$R/.agent/logs/fast-01-extra-vstub-ok.log" 'vstub ok: 3 passed'
if [[ -e "$R/.agent/logs/fast-07-stale.log" ]]; then bad "fast clears fast's old logs"; else ok; fi
if [[ -e "$R/.agent/logs/full-01-keep.log" ]]; then ok; else bad "fast keeps full's logs"; fi
for l in '.agent/' '/.claude/worktrees/' '/.playwright-mcp/'; do
  file_has "the tool directory $l is in .git/info/exclude" "$R/.git/info/exclude" "$l"
done
av "$R" fast --all
code "fast --all: exit 0" 0
has "fast --all: PASS" 'VERIFY fast: PASS \([0-9]+ steps'
for l in '.agent/' '/.claude/worktrees/' '/.playwright-mcp/'; do
  c=$(grep -cxF -- "$l" "$R/.git/info/exclude")
  eq "a second run adds $l to the exclude file no second time" "$c" 1
done

mkdir -p "$R/sub/deeper"
av "$R/sub/deeper" fast
code "fast from a subdirectory: exit 0" 0
if [[ -f "$R/.agent/logs/fast-01-extra-vstub-ok.log" && ! -e "$R/sub/deeper/.agent" ]]; then ok
else bad "from a subdirectory, the root is the git toplevel (logs there, none in the cwd)"; fi

git -C "$R" worktree add -q -b wt "$WORK/r-pass-wt" 2>/dev/null || exit 2
rm -rf "$R/.agent/logs"
av "$WORK/r-pass-wt" fast
code "fast in a linked worktree: exit 0" 0
if [[ -f "$WORK/r-pass-wt/.agent/logs/fast-01-extra-vstub-ok.log" && ! -e "$R/.agent/logs/fast-01-extra-vstub-ok.log" ]]; then ok
else bad "a linked worktree is its own root: its logs are in the worktree, not the main checkout"; fi
has "in a worktree, the dim line names the main checkout and the worktree's branch" 'r-pass · wt'

R=$(mkrepo r-full 'EXTRA_FAST_CMD=vstub ok' 'SKIP="semgrep gitleaks"') || exit 2
av "$R" full
code "full with a passing EXTRA_FAST_CMD: exit 0" 0
has "full: PASS (<n> steps)" 'VERIFY full: PASS \([0-9]+ steps'
re_ok "the full PASS line matches VERIFY_PASS_REGEX" "$PASS_RE"
one_summary "full PASS"
file_has "full's extra step logs at .agent/logs/full-01-extra-vstub-ok.log" "$R/.agent/logs/full-01-extra-vstub-ok.log" 'vstub ok: 3 passed'

R=$(mkrepo r-empty) || exit 2
av "$R" fast
code "fast with nothing to run: exit 0" 0
has "fast: PASS (nothing to check)" 'VERIFY fast: PASS \(nothing to check\)'
re_ok "PASS (nothing to check) matches VERIFY_PASS_REGEX" "$PASS_RE"
one_summary "fast nothing to check"

R=$(mkrepo r-fail 'EXTRA_FAST_CMD=vstub tail60') || exit 2
av "$R" fast
code "fast with a failing step: exit 1" 1
has "FAIL names the step" 'VERIFY fast: FAIL — at "extra: vstub tail60"'
re_ok "the FAIL line matches VERIFY_LINE_REGEX" "$LINE_RE"
re_ok "the FAIL line doesn't match VERIFY_PASS_REGEX" "$PASS_RE" no
one_summary "fast FAIL"
has "on FAIL, the last line is shown" '^[[:space:]]*line-60$'
has "on FAIL, the 40th line from the end is shown" '^[[:space:]]*line-21$'
hasnt "on FAIL, the 41st line from the end isn't" '^[[:space:]]*line-20$'
has "on FAIL, the log's path is printed" 'full log: .*/\.agent/logs/fast-01-extra-vstub-tail60\.log'
c=$(grep -cE '^[[:space:]]*line-[0-9]+$' <<<"$out")
eq "on FAIL, exactly the log's last 40 lines are shown" "$c" 40
c=$(grep -c '^line-' "$R/.agent/logs/fast-01-extra-vstub-tail60.log" 2>/dev/null)
eq "the failing step's log holds all its output" "${c:-0}" 60

R=$(mkrepo r-stream 'EXTRA_FAST_CMD=vstub stream') || exit 2
av "$R" fast
hasnt "without -v, the step's output isn't streamed" 'streamed-line-7781'
file_has "without -v, the step's output is in its log" "$R/.agent/logs/fast-01-extra-vstub-stream.log" 'streamed-line-7781'
av "$R" fast -v
code "fast -v: exit 0" 0
has "with -v, the step's output is streamed" 'streamed-line-7781'
has "with -v, still one summary line" 'VERIFY fast: PASS \([0-9]+ steps'
file_has "with -v, the log is still written" "$R/.agent/logs/fast-01-extra-vstub-stream.log" 'streamed-line-7781'
av "$R" -v fast
has "-v before the mode streams too" 'streamed-line-7781'

R=$(mkrepo r-env 'EXTRA_FAST_CMD=vstub env CI FORCE_COLOR NO_COLOR SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS') || exit 2
av "$R" fast
lgs=("$R"/.agent/logs/fast-01-extra-*.log); lg=${lgs[0]:-$R/.agent/logs/none}
for kv in CI=true FORCE_COLOR=0 NO_COLOR=1 SEMGREP_ENABLE_VERSION_CHECK=0 SEMGREP_SEND_METRICS=off; do
  file_has "steps see $kv" "$lg" "$kv"
done

R=$(MKREPO_BRANCH=trunk mkrepo r-nobase 'EXTRA_FAST_CMD=vstub ok') || exit 2
av "$R" fast
has "a missing base branch is warned (kit_base_missing_msg)" "base branch 'main' doesn't exist here"

new_git "$WORK/r-ign" || exit 2
mkdir -p "$WORK/r-ign/.kit"; : > "$WORK/r-ign/.kit/mock.conf"; printf '.agent/\n' > "$WORK/r-ign/.gitignore"
git -C "$WORK/r-ign" add -A; git -C "$WORK/r-ign" commit -qm ignore
av "$WORK/r-ign" fast
c=$(grep -cxF '.agent/' "$WORK/r-ign/.git/info/exclude" 2>/dev/null)
eq ".agent/ already in .gitignore: not added to the exclude file" "${c:-0}" 0

# =================================================================================================================
# R4, R5: outside a kit-enabled root it still runs, with a note naming the adapter's marker and hint
new_git "$WORK/r-off" || exit 2
EXTRA_FAST_CMD="vstub ok" av "$WORK/r-off" fast
code "not kit-enabled: still runs, exit 0" 0
has "not kit-enabled: still PASS" 'VERIFY fast: PASS \([0-9]+ steps'
has "the note names ENABLE_MARKER" '\.kit/mock\.conf'
has "the note names ENABLE_HINT" 'run mock-enable'
hasnt "the note names no kit's own file or script" 'verify\.env|enable-repo|web-agent-kit|web kit|kit\.env'

# =================================================================================================================
# R6, R8, D-1: later REPO_CONFIG files win, then the environment; quotes, comments and export parse; nothing expands
R=$(mkrepo r-cfg \
  'EXTRA_FAST_CMD=vstub env FAKE_IDS RUFF_SECURITY_RULES VALUE_ALLOW DIFF_CMD VALUE_EXCLUDE E2E_CMD IDENTIFIER_PATTERNS VENDORED_PATHS' \
  'FAKE_IDS=from-committed' 'RUFF_SECURITY_RULES=from-committed' \
  "VALUE_ALLOW='quoted ${D}HOME value'" \
  "DIFF_CMD=echo ${D}(touch PWNED-cfg) ${BT}touch PWNED-cfg2${BT} # trailing comment" \
  'export VALUE_EXCLUDE="vendor/x # kept"' \
  "E2E_CMD=${D}HOME/run-e2e" 'IDENTIFIER_PATTERNS=gk-ident-[0-9]+' 'VENDORED_PATHS=vendor/y') || exit 2
mkdir -p "$R/.agent" || exit 2
printf 'FAKE_IDS=from-local\nRUFF_SECURITY_RULES=from-local\n' > "$R/.agent/mock.local.conf"
RUFF_SECURITY_RULES=from-env av "$R" fast
code "fast with a parsed config: exit 0" 0
lgs=("$R"/.agent/logs/fast-01-extra-*.log); lg=${lgs[0]:-$R/.agent/logs/none}
file_has "a later REPO_CONFIG file wins" "$lg" 'FAKE_IDS=from-local'
file_has "the environment wins over every file" "$lg" 'RUFF_SECURITY_RULES=from-env'
file_has "a single-quoted value is kept whole, unexpanded" "$lg" "VALUE_ALLOW=quoted ${D}HOME value"
file_has "an unquoted value drops a trailing comment and expands nothing" "$lg" "DIFF_CMD=echo ${D}(touch PWNED-cfg) ${BT}touch PWNED-cfg2${BT}"
file_has "export KEY=\"...\" parses, # inside quotes kept" "$lg" 'VALUE_EXCLUDE=vendor/x # kept'
file_has "R17: a repo-config IDENTIFIER_PATTERNS does not reach the step" "$lg" "IDENTIFIER_PATTERNS=<unset>"
file_has "R17: nor VENDORED_PATHS" "$lg" "VENDORED_PATHS=<unset>"
file_has "\$HOME in a value isn't expanded" "$lg" "E2E_CMD=${D}HOME/run-e2e"
pw=("$R"/PWNED* "$R"/.agent/PWNED* "$WORK"/PWNED*)
eq "nothing in a config value ran" "${#pw[@]}" 0

# =================================================================================================================
# [PROPERTY] R7: reserved names are never set, each warned with <file>:<line>; unparseable lines warned, ignored
RES_FIXED=(PATH HOME IFS ENV BASH_ENV CDPATH SHELLOPTS PS4 BASH_XTRACEFD BASH_LOADABLES_PATH LD_PRELOAD LD_LIBRARY_PATH LD_AUDIT)
BADLINES=('touch PWNED-raw' 'source ./evil.sh' 'if true; then' 'alias ls=rm' '[[ -n x ]] && CFGK_A=sneaky' 'CFGK_B+=more')
R7_SNIP='mapfile -t H_RES < "$ROOT/reserved.txt"
H_RES+=(PATH HOME IFS ENV BASH_ENV CDPATH SHELLOPTS PS4)
declare -A H_BEFORE=()
for h_n in "${H_RES[@]}"; do H_BEFORE[$h_n]=$(declare -p "$h_n" 2>/dev/null || echo unset); done
av_load_config "$ROOT" > "$ROOT/out.txt" 2>&1
for h_n in "${H_RES[@]}"; do
  h_a=$(declare -p "$h_n" 2>/dev/null || echo unset)
  [[ "$h_a" == "${H_BEFORE[$h_n]}" ]] || printf "BAD reserved %s changed: %s\n" "$h_n" "$h_a"
done
while IFS=$'"'"'\t'"'"' read -r h_k h_v; do
  h_d=$(declare -p "$h_k" 2>/dev/null) || { printf "BAD %s not set (wanted %q)\n" "$h_k" "$h_v"; continue; }
  [[ "${!h_k}" == "$h_v" ]] || printf "BAD %s=%q (wanted %q)\n" "$h_k" "${!h_k}" "$h_v"
  h_f=${h_d#declare -}; h_f=${h_f%% *}
  [[ "$h_f" == *x* ]] || printf "BAD %s is set but not exported\n" "$h_k"
done < "$ROOT/expect.tsv"
while IFS= read -r h_k; do
  [[ -z "$h_k" ]] || ! declare -p "$h_k" >/dev/null 2>&1 || printf "BAD %s is set, but no line sets it\n" "$h_k"
done < "$ROOT/unset.txt"
echo H_DONE'
gen_value() {  # gen_value <tag>: GL, a value as written after KEY=; GE, what the parse must give
  local t=$1
  case $((RANDOM % 10)) in
    0) GL="v$t"; GE="v$t" ;;
    1) GL="\"two words $t # kept\""; GE="two words $t # kept" ;;
    2) GL="'single ${D}HOME $t'"; GE="single ${D}HOME $t" ;;
    3) GL="bare$t # a comment"; GE="bare$t" ;;
    4) GL="${D}HOME/x$t"; GE="${D}HOME/x$t" ;;
    5) GL="\"${D}(touch PWNED-q$t)\""; GE="${D}(touch PWNED-q$t)" ;;
    6) GL="${BT}touch PWNED-b$t${BT}"; GE="${BT}touch PWNED-b$t${BT}" ;;
    7) GL="a#b$t"; GE="a#b$t" ;;
    8) GL="$TILDE/t$t"; GE="$TILDE/t$t" ;;
    *) GL="val$t   "; GE="val$t" ;;
  esac
}
declare -A EXP=()
gen_file() {  # gen_file <path> <tag>: 4-10 random lines; GEN_WARN gets the line numbers that must warn
  local p=$1 t=$2 n=$((4 + RANDOM % 7)) i k pre line
  : > "$p"; GEN_WARN=()
  for ((i = 1; i <= n; i++)); do
    pre=""; if (( RANDOM % 3 == 0 )); then pre="export "; fi
    case $((RANDOM % 10)) in
      0|1)
        case $((RANDOM % 4)) in
          0) k="BASH_Q$RANDOM" ;;
          1) k="LD_Q$RANDOM" ;;
          *) k=${RES_FIXED[RANDOM % ${#RES_FIXED[@]}]} ;;
        esac
        RES_USED+=("$k"); GEN_WARN+=("$i"); line="$pre$k=evil-$t-$i" ;;
      2|3|4|5|6) k=${POOL[RANDOM % ${#POOL[@]}]}; gen_value "$t$i"; EXP[$k]=$GE; line="$pre$k=$GL" ;;
      7) line="" ;;
      8) line=${BADLINES[RANDOM % ${#BADLINES[@]}]}; GEN_WARN+=("$i") ;;
      *) line="# a comment $t" ;;
    esac
    printf '%s\n' "$line" >> "$p"
  done
}
warn_lines() {  # warn_lines <ERE for the file>: the line numbers out.txt's warnings name for it, sorted
  grep -oE -- "$1:[0-9]+:" "$OUTF" | sed -E 's/.*:([0-9]+):$/\1/' | sort -n | paste -sd' '
}
RANDOM=7301
r7_bad=0 r7_first=""
for ((it = 1; it <= 50; it++)); do
  root=$(hroot "r7-$it") || exit 2
  EXP=(); RES_USED=()
  gen_file "$root/.kit/mock.conf" "c$it"; w1=$(printf '%s\n' "${GEN_WARN[@]}" | sed '/^$/d' | sort -n | paste -sd' ')
  w2=""
  if (( RANDOM % 2 )); then
    gen_file "$root/.agent/mock.local.conf" "l$it"; w2=$(printf '%s\n' "${GEN_WARN[@]}" | sed '/^$/d' | sort -n | paste -sd' ')
  fi
  : > "$root/env.tsv"; : > "$root/expect.tsv"; : > "$root/unset.txt"
  for k in "${POOL[@]}"; do
    if (( RANDOM % 4 == 0 )); then printf '%s\tenv-%s-%s\n' "$k" "$it" "$k" >> "$root/env.tsv"; EXP[$k]="env-$it-$k"; fi
    if [[ -n "${EXP[$k]+x}" ]]; then printf '%s\t%s\n' "$k" "${EXP[$k]}" >> "$root/expect.tsv"
    elif [[ "$k" == CFGK_* ]]; then printf '%s\n' "$k" >> "$root/unset.txt"; fi
  done
  printf '%s\n' "${RES_USED[@]}" | sed '/^$/d' > "$root/reserved.txt"
  hrun "$root" "$R7_SNIP"
  OUTF="$root/out.txt"; [[ -f "$OUTF" ]] || : > "$OUTF"
  why=""
  grep -q '^H_DONE$' <<<"$out" || why+="the harness didn't finish; "
  bads=$(grep '^BAD' <<<"$out"); [[ -z "$bads" ]] || why+="$bads; "
  g1=$(warn_lines '\.kit/mock\.conf'); [[ "$g1" == "$w1" ]] || why+="warnings for .kit/mock.conf name lines [$g1], wanted [$w1]; "
  g2=$(warn_lines '\.agent/mock\.local\.conf'); [[ "$g2" == "$w2" ]] || why+="warnings for .agent/mock.local.conf name lines [$g2], wanted [$w2]; "
  noign=$(grep -E 'mock(\.local)?\.conf:[0-9]+:' "$OUTF" | grep -v 'ignored'); [[ -z "$noign" ]] || why+="a warning doesn't say ignored: $noign; "
  pw=("$root"/PWNED*); (( ${#pw[@]} == 0 )) || why+="a config line ran: ${pw[*]}; "
  if [[ -n "$why" ]]; then
    r7_bad=$((r7_bad + 1))
    [[ -n "$r7_first" ]] || r7_first="case $it ($root): $why"$'\n'"$(cat "$root/.kit/mock.conf")"$'\n'"--- out.txt:"$'\n'"$(cat "$OUTF")"$'\n'"--- harness:"$'\n'"$out"
  fi
done
if (( r7_bad == 0 )); then ok; else out=$r7_first; bad "[PROPERTY] R7: $r7_bad of 50 seeded config files broke the parse rules"; fi

# =================================================================================================================
# [PROPERTY] R8a: no step of a kind mapped to a SKIP or AGENT_VERIFY_SKIP name runs; each name warns once
KINDS=(install typecheck lint test property build mutation e2e extra)
NAMES=(lint test build mutation semgrep gitleaks install typecheck e2e extra)
declare -A KMAP=([lint]=lint [test]=test [property]=test [build]=build [mutation]=mutation)
RANDOM=8802
r8_bad=0 r8_first=""
for ((it = 1; it <= 50; it++)); do
  root=$(hroot "r8-$it") || exit 2
  S=(); A=()
  for nm in "${NAMES[@]}"; do
    if (( RANDOM % 4 == 0 )); then S+=("$nm"); fi
    if (( RANDOM % 4 == 0 )); then A+=("$nm"); fi
  done
  : > "$root/env.tsv"; load=""
  if (( RANDOM % 2 )); then
    load='av_load_config "$ROOT"'
    if (( ${#S[@]} )); then printf 'SKIP="%s"\n' "${S[*]}" > "$root/.kit/mock.conf"; fi
  elif (( ${#S[@]} )); then printf 'SKIP\t%s\n' "${S[*]}" >> "$root/env.tsv"; fi
  if (( ${#A[@]} )); then printf 'AGENT_VERIFY_SKIP\t%s\n' "${A[*]}" >> "$root/env.tsv"; fi
  U=" ${S[*]} ${A[*]} "
  snip="$load"$'\n''SKIP=" ${SKIP:-} ${AGENT_VERIFY_SKIP:-} "'
  nsteps=$((6 + RANDOM % 7)); kinds=()
  for ((j = 1; j <= nsteps; j++)); do
    k=${KINDS[RANDOM % ${#KINDS[@]}]}; kinds+=("$k")
    snip+=$'\n'"step $k \"$k step $j\" touch \"\$ROOT/ran.$j\""
  done
  snip+=$'\n''echo "==summary=="'$'\n''finish'
  hrun "$root" "$snip"
  why=""
  [[ "$rc" == 0 ]] || why+="exit $rc; "
  grep -qE 'VERIFY fast: PASS' <<<"$out" || why+="no PASS line; "
  for ((j = 1; j <= nsteps; j++)); do
    k=${kinds[j-1]}; m=${KMAP[$k]:-}
    if [[ -n "$m" && "$U" == *" $m "* ]]; then
      [[ ! -e "$root/ran.$j" ]] || why+="step $j ($k) ran with '$m' skipped; "
    else
      [[ -e "$root/ran.$j" ]] || why+="step $j ($k) didn't run; "
    fi
  done
  pre=${out%%==summary==*}; post=${out#*==summary==}
  for nm in "${NAMES[@]}"; do
    c1=$(grep -cE -- "SKIPPED BY CONFIG: $nm([^a-z0-9_-]|$)" <<<"$pre"); c2=$(grep -cE -- "SKIPPED BY CONFIG: $nm([^a-z0-9_-]|$)" <<<"$post")
    used=0; for k in "${kinds[@]}"; do [[ "${KMAP[$k]:-}" == "$nm" ]] && used=1; done
    if [[ "$U" != *" $nm "* ]]; then
      (( c1 + c2 == 0 )) || why+="'$nm' isn't skipped but warned; "
    elif (( used )); then
      (( c1 == 1 )) || why+="'$nm' warned $c1 times while the steps ran (wanted 1); "
    else
      (( c1 <= 1 )) || why+="'$nm' warned $c1 times (at most 1); "
    fi
    (( c2 <= 1 )) || why+="'$nm' repeated $c2 times in the summary (at most 1); "
  done
  if [[ -n "$why" ]]; then
    r8_bad=$((r8_bad + 1))
    [[ -n "$r8_first" ]] || r8_first="case $it: SKIP='${S[*]}' AGENT_VERIFY_SKIP='${A[*]}' kinds: ${kinds[*]}: $why"$'\n'"$out"
  fi
done
if (( r8_bad == 0 )); then ok; else out=$r8_first; bad "[PROPERTY] R8a: $r8_bad of 50 seeded SKIP sets ran a skipped kind or warned wrongly"; fi

# =================================================================================================================
# R2, R12: the runner's summary forms, from preset counters (the sourced finish)
root=$(hroot sum1) || exit 2
hrun "$root" 'step extra "first step" true
step lint "second: step" true
UNTESTED_PACKAGES=2; UNTESTED_FILES=3
finish'
code "finish with steps and untested items: exit 0" 0
has "the untested clause: packages and files" 'VERIFY fast: PASS \(2 steps; untested: 2 packages, 3 files\)'
re_ok "the untested form matches VERIFY_PASS_REGEX" "$PASS_RE"
re_ok "the untested form matches VERIFY_LINE_REGEX" "$LINE_RE"
one_summary "the untested form"
if [[ -f "$root/.agent/logs/fast-01-first-step.log" && -f "$root/.agent/logs/fast-02-second-step.log" ]]; then ok
else out=$(ls "$root/.agent/logs" 2>&1); bad "step logs at .agent/logs/<mode>-<NN>-<label>.log (fast-01-first-step, fast-02-second-step)"; fi
root=$(hroot sum2) || exit 2
hrun "$root" 'step extra "only step" true
UNTESTED_PACKAGES=0; UNTESTED_FILES=3
finish'
has "a zero package count is left out" 'VERIFY fast: PASS \(1 steps; untested: 3 files\)'
out=$(grep -E -- "$LINE_RE" <<<"$out")
hasnt "no 0 packages part" 'packages'
root=$(hroot sum3) || exit 2
hrun "$root" 'step extra "only step" true
UNTESTED_PACKAGES=2; UNTESTED_FILES=0
finish'
has "a zero file count is left out" 'VERIFY fast: PASS \(1 steps; untested: 2 packages\)'
out=$(grep -E -- "$LINE_RE" <<<"$out")
hasnt "no 0 files part" 'files'
root=$(hroot sum4) || exit 2
hrun "$root" 'step extra "only step" true
UNTESTED_PACKAGES=0; UNTESTED_FILES=0
finish'
has "no untested items: no clause" 'VERIFY fast: PASS \(1 steps\)'
out=$(grep -E -- "$LINE_RE" <<<"$out")
hasnt "no untested items: no untested word" 'untested'
root=$(hroot sum5) || exit 2
hrun "$root" 'finish'
code "finish with no steps: exit 0" 0
has "no steps: PASS (nothing to check)" 'VERIFY fast: PASS \(nothing to check\)'
root=$(hroot sum6) || exit 2
H_MODE=full hrun "$root" 'step extra "only step" true
finish'
has "the mode is named in the summary" 'VERIFY full: PASS \(1 steps'
if [[ -f "$root/.agent/logs/full-01-only-step.log" ]]; then ok; else out=$(ls "$root/.agent/logs" 2>&1); bad "full's step log is named full-01-only-step.log"; fi
root=$(hroot sum7) || exit 2
hrun "$root" 'step test "unit tests" false
step lint "never runs" touch "$ROOT/never"
finish'
code "a failing step: exit 1" 1
has "a failing step: FAIL at its label" 'VERIFY fast: FAIL — at "unit tests"'
re_ok "the runner's FAIL line doesn't match VERIFY_PASS_REGEX" "$PASS_RE" no
if [[ -e "$root/never" ]]; then bad "nothing runs after a failing step"; else ok; fi

# =================================================================================================================
# R38: the driver reads every adapter key through lib/adapter.sh, never an adapter file itself
if [[ -f "$AV" && -x "$AV" ]]; then ok; else out=""; bad "bin/agent-verify exists and is executable"; fi
if [[ -f "$AV" ]] && grep -qE 'lib/adapter\.sh' "$AV"; then ok; else out=""; bad "bin/agent-verify sources lib/adapter.sh"; fi
vfiles=("$AV" "$CORE"/lib/verify/*.sh)
hits=$(for f in "${vfiles[@]}"; do
  [[ -f "$f" ]] || continue
  grep -HnE 'adapter\.conf|KIT_ADAPTER|\bKA_FILE\b|\bKA_SH\b|kit/adapter\.sh|\bKA(_CACHE|_DEFAULT)?\[' "$f" | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#'
done)
out=$hits
if [[ -z "$hits" ]]; then ok; else bad "R38: bin/agent-verify and lib/verify/*.sh read no adapter file directly"; fi

finish
