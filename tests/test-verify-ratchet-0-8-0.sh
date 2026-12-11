#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the module's body, plan commands and harness snippets are literal text: nothing may expand
# core-0-8-0-ratchet T4 (tasks.md T3): the lint ratchet's step hook, the merge-base baseline read and the `lint baseline`
# risk line (requirements.md R5-R8, R12-R14; design.md §1, §2, §5; plan.md "Needs attention" 2, 5, 6 and 7). The driver
# runs by path ("$CORE/bin/agent-verify") in scratch git repos under $WORK, under tests/lib.sh's throwaway HOME, with
# stub semgrep, gitleaks, node and make first on PATH. Synthetic data only; nothing reaches the network. SHOW=1 prints
# each run; KEEP=1 keeps $WORK.
#
# The scratch module rat.sh (module name `rat`) answers from $AV_ROOT/.rat/ and appends every call's arguments to
# .rat/calls:
#   detect               exit 0
#   plan <mode>          three steps in the package .rat/dir names (default "."): lint "rat lint", typecheck
#                        "rat typecheck", test "rat unit tests". Each prints "rat-tool-output-<kind>-5521", then exits
#                        with the first line of .rat/fail-<kind> when that file exists, else prints "# pass 1"
#   counts <kind> <dir>  prints .rat/counts-<kind>-<slug> (<dir> without a leading ./ or a trailing /, then every
#                        character but a letter or digit as _, so "." is "_"); exits with .rat/counts-exit-<kind>-<slug>
#                        when it exists, else 0 when the counts file exists and 3 when it doesn't
#   anything else        exit 3
# The web kit is the web mock's kit with its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped and
# VERIFY_STACKS=@KIT@/kit/rat.sh added, so its baseline is .kit/lint-baseline.tsv (the first REPO_CONFIG's directory).
# A web repo: main holds .kit/mock.conf, src/app.js, pkgs/a/ and, when the case gives rows, the baseline; the work is
# on branch feature, with src/app.js edited and not committed.
#
# What this pins, wording included:
#   - held (R6): the failing step's line shows WARN, and the run's warnings (repeated in the summary, "  ! <text>") end
#     with "held by the ratchet, <n> findings, baseline <m>": <n> the sum of every counts line, <m> the sum of the
#     baseline rows for that module, kind and package. The run passes, and the step's log keeps the tool's output.
#   - risen (R6): the step fails: its line shows FAIL, `VERIFY <mode>: FAIL — at "<label>"` is on screen and not in the
#     step's log, and the tail holds one "ratchet: <file> <old> → <new>" line for each file above its baseline (a file
#     with no row has 0), and none for a file at or below it.
#   - R7: counts exiting 3: the step fails, with a line holding the module's name and then "can't count" (any
#     apostrophe) on screen, exactly once in the step's log. Exiting 2, 5 or 1, or printing a line that isn't
#     "<file>\t<positive count>": the step fails with a line naming the module (rat) and the verb (counts). Never held,
#     and never fail_now inside the step (the FAIL line is on screen, not in the log).
#   - malformed or duplicate baseline (a non-comment line that isn't five tab-separated fields with kind lint or
#     typecheck and a positive count, or a module/kind/dir/file key twice): exactly one warning in the summary that
#     mentions "baseline" and names the line (its number, as "line 3", or its file field), and every step fails as on
#     0.7.0, with no counts call.
#   - R5: only the merge-base's file is read. No merge-base, no file there, or no rows for the step's module, kind and
#     package: the step fails as on 0.7.0, with no counts call and no "ratchet:" line.
#   - a passing step is never counted, and a failing test step never held (no counts call).
#   - keys: a plan dir "./pkgs/a/" matches a baseline dir "pkgs/a"; with a first REPO_CONFIG entry that has no
#     directory, the baseline is lint-baseline.tsv at the repo root.
#   - -v: a held step still passes.
#   - [PROPERTY] R8: 200 seeded cases call `av_ratchet_step <module path> <name> <kind> <dir> <cmd>` directly in a child
#     bash that sources lib/verify/*.sh as bin/agent-verify does (MODE=fast, LOGDIR, ROOT, AV_MAIN_DIR, AV_STATE_DIR,
#     AV_CHANGED_FILE and AV_TARGETS_FILE set), after `av_ratchet_load "$ROOT"` (it may ignore the argument) read the
#     baseline committed at the merge-base. <dir> is the plan's dir ("."), <cmd> a shell command for run_in. It returns
#     0 when <cmd> passes and 127 when <cmd> exits 127, both with no counts call; otherwise 0 with the held warning iff
#     every count is at or below its baseline, else <cmd>'s own status, printing the "ratchet:" lines. Rows for another
#     kind, module or package never count. The seed is fixed and printed on failure.
#   - R12: `diff` lists "- **lint baseline**: `.kit/lint-baseline.tsv`" in the report and "- lint baseline:
#     .kit/lint-baseline.tsv" under its CHANGE REPORT line, once, at level RISK, for a committed, an uncommitted and a
#     new baseline; `full` prints a line ending "lint baseline: .kit/lint-baseline.tsv" once, before its summary;
#     nothing in either when the file didn't change; a RISK_PATHS label wins in `diff`.
#   - R13: with no baseline, fast's and full's output (step timings dropped) and exit equal those of a core copy whose
#     ratchet is shadowed (av_ratchet_load silenced, av_ratchet_step a plain run_in, ratchet.sh's attention hooks
#     dropped), on the web mock (as committed, plus rat) and the workspace mock as committed; no file is written.
#   - R14: on the workspace mock, each repo's .wskit/lint-baseline.tsv from its own merge-base: one held, one risen. A
#     workspace plan-root lint step is never held.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
AV="$CORE/bin/agent-verify"
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  AV_SECTION KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD AGENT_SKIP_VERIFY_GATE KIT_STATUS_NOW \
  MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG AV_ATTENTION_HOOKS
TAB=$'\t'
SEED=8080
RANDOM=$SEED   # fixed seed: the property replays the same 200 cases every run
BL=.kit/lint-baseline.tsv     # the web kit's baseline, relative to a repo
WBL=.wskit/lint-baseline.tsv  # the workspace mock's, relative to each repo
LAST=""
K=""

if [[ -f "$CORE/lib/verify/ratchet.sh" ]]; then ok; else out=""; bad "lib/verify/ratchet.sh exists (plan.md T4)"; fi

# ---- Stubs -----------------------------------------------------------------------------------------------------------
for t in node make; do  # the mocks' REQUIRED_TOOLS, in case anything probes them
  command -v "$t" >/dev/null 2>&1 || { printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t"; chmod +x "$WORK/bin/$t"; }
done
cat > "$WORK/bin/semgrep" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --version) echo 1.99.0; exit 0 ;;
  scan) exit 0 ;;
  *) echo "synthetic semgrep: unknown command ${1:-}" >&2; exit 2 ;;
esac
EOF
cat > "$WORK/bin/gitleaks" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  version|--version) echo 8.19.0; exit 0 ;;
  git|dir) exit 0 ;;
  *) echo "synthetic gitleaks: unknown command ${1:-}" >&2; exit 1 ;;
esac
EOF
chmod +x "$WORK/bin/semgrep" "$WORK/bin/gitleaks"

# ---- The scratch module ----------------------------------------------------------------------------------------------
RAT_SRC="$WORK/rat.sh"
cat > "$RAT_SRC" <<'EOF'
#!/usr/bin/env bash
# rat: a synthetic stack module answering from $AV_ROOT/.rat/ (a test double)
d="${AV_ROOT:-.}/.rat"
mkdir -p "$d" || exit 2
printf '%s\n' "$*" >> "$d/calls"
slug() { local s=$1; s=${s#./}; s=${s%/}; [[ -n "$s" ]] || s=.; printf '%s' "$s" | tr -c 'A-Za-z0-9' '_'; }
case ${1:-} in
  detect) echo "rat: one synthetic package" ;;
  plan)
    dir=.; [[ -f "$d/dir" ]] && IFS= read -r dir < "$d/dir"
    for k in lint typecheck test; do
      case $k in lint) l="rat lint" ;; typecheck) l="rat typecheck" ;; *) l="rat unit tests" ;; esac
      printf 'step\t%s\t%s\t%s\t%s\n' "$k" "$l" "$dir" \
        "echo 'rat-tool-output-$k-5521'; if [ -f '$d/fail-$k' ]; then read -r c < '$d/fail-$k'; exit \"\${c:-1}\"; fi; echo '# pass 1'"
    done ;;
  counts)
    s=$(slug "${3:-}"); f="$d/counts-${2:-}-$s"; e="$d/counts-exit-${2:-}-$s"
    [[ -f "$f" ]] && cat "$f"
    if [[ -f "$e" ]]; then IFS= read -r c < "$e"; exit "${c:-0}"; fi
    [[ -f "$f" ]] && exit 0
    exit 3 ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$RAT_SRC"

# ---- Kits ------------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <ERE of the web mock's adapter lines to drop> [<adapter line>...]: prints its adapter.conf
  local d="$WORK/kits/$1/kit" drop=$2 l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE -- "$drop" "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$RAT_SRC" "$d/rat.sh" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/rat.sh' >> "$d/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
KW=$(mkkit web '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=') || exit 2
KW13=$(mkkit web13 '^no adapter line looks like this$') || exit 2   # the web mock as committed (js, py), plus rat
KWR=$(mkkit webroot '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|REPO_CONFIG)=' \
  'REPO_CONFIG=mock-root.conf' 'REPO_CONFIG=.kit/mock.conf') || exit 2
PMOD="$WORK/kits/web/kit/rat.sh"
mkwskit() {  # mkwskit <name> <0|1>: the workspace mock's kit/ as committed; with 1, its stack-demo.sh first appends
  # "<AV_ROOT>\t<args>" to $WORK/ws-calls.log, then runs the mock's module (renamed stack-demo-real.sh)
  local d="$WORK/kits/$1/kit"
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/workspace/kit/." "$d/" || return 2
  if [[ "$2" == 1 ]]; then
    mv "$d/stack-demo.sh" "$d/stack-demo-real.sh" || return 2
    cat > "$d/stack-demo.sh" <<EOF
#!/usr/bin/env bash
printf '%s\t%s\n' "\${AV_ROOT:-?}" "\$*" >> '$WORK/ws-calls.log'
exec "\$(dirname "\$0")/stack-demo-real.sh" "\$@"
EOF
    chmod 755 "$d/stack-demo.sh" "$d/stack-demo-real.sh" || return 2
  fi
  printf '%s\n' "$d/adapter.conf"
}

# The shadow core: a copy whose ratchet is switched off, for R13's run-against-run comparison. Its extra file sorts
# after ratchet.sh: av_ratchet_load still runs but prints and warns nothing, av_ratchet_step is the plain command, and
# every attention hook defined in ratchet.sh is dropped from AV_ATTENTION_HOOKS.
CS="$WORK/core-shadow"
mkdir -p "$CS" && cp -R "$CORE/bin" "$CORE/lib" "$CS/" || exit 2
if [[ -f "$CORE/VERSION" ]]; then cp "$CORE/VERSION" "$CS/" || exit 2; fi
cat > "$CS/lib/verify/zz-ratchet-shadow.sh" <<'EOF'
# shellcheck shell=bash
# A test double: the ratchet's functions shadowed, so a run is the one it would be without them.
if declare -F av_ratchet_load >/dev/null; then
  eval "zz_ratchet_load_real() $(declare -f av_ratchet_load | tail -n +2)"
  av_ratchet_load() { local WARN_FILE=/dev/null; zz_ratchet_load_real "$@" >/dev/null 2>&1; return 0; }
fi
av_ratchet_step() { local d=$4; [[ "$d" == /* ]] || d="$ROOT/$d"; run_in "$d" "$5"; }
zz_keep=()
shopt -s extdebug
for zz_h in "${AV_ATTENTION_HOOKS[@]+"${AV_ATTENTION_HOOKS[@]}"}"; do
  zz_where=$(declare -F "$zz_h")
  [[ "$zz_where" == */ratchet.sh ]] || zz_keep+=("$zz_h")
done
shopt -u extdebug
AV_ATTENTION_HOOKS=("${zz_keep[@]+"${zz_keep[@]}"}")
unset zz_keep zz_h zz_where
EOF
AVS="$CS/bin/agent-verify"

# ---- Repos and runs --------------------------------------------------------------------------------------------------
blput() {  # blput <repo> <path> <rows>: a baseline: the header comment, then the rows ('|' between fields)
  local f="$1/$2"
  mkdir -p "${f%/*}" || return 2
  { printf '# lint baseline (synthetic): written by agent-verify ratchet --accept; the user commits it\n'
    printf '%s\n' "${3//|/$TAB}"; } > "$f"
}
mkrepo() {  # mkrepo <name> <baseline rows, or ""> [<config line>...]: prints the repo's path
  local d="$WORK/$1" rows=$2 l; shift 2
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" "$d/pkgs/a" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.rat/\n' > "$d/.gitignore"
  printf 'one\n' > "$d/src/app.js"; printf 'keep\n' > "$d/pkgs/a/keep.txt"
  if [[ -n "$rows" ]]; then blput "$d" "$BL" "$rows" || return 2; fi
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  git -C "$d" checkout -q -b feature || return 2
  printf 'two\n' > "$d/src/app.js"
  mkdir -p "$d/.rat" || return 2
  printf '%s\n' "$d"
}
rset() { rm -rf "$1/.rat" && mkdir -p "$1/.rat"; }                 # rset <repo>: no answers, no calls
rfail() { printf '%s\n' "${3:-1}" > "$1/.rat/fail-$2"; }            # rfail <repo> <kind> [<exit>]: the step fails
rcounts() {  # rcounts <repo> <kind> <lines ('|' between fields), or ""> [<slug>]
  local f="$1/.rat/counts-$2-${4:-_}"
  if [[ -n "$3" ]]; then printf '%s\n' "${3//|/$TAB}" > "$f"; else : > "$f"; fi
}
rcexit() { printf '%s\n' "$3" > "$1/.rat/counts-exit-$2-${4:-_}"; }  # rcexit <repo> <kind> <exit> [<slug>]
commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
av_with() {  # av_with <driver> <dir> <args...>: KIT_ADAPTER=$K, stdin /dev/null; $out (colours stripped), $rc
  local drv=$1 d=$2 raw; shift 2
  raw=$(cd "$d" && KIT_ADAPTER="$K" "$drv" "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) %s %s\nexit %s\n%s\n' "$d" "$drv" "$*" "$rc" "$out"; fi
  return 0
}
av() { av_with "$AV" "$@"; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }
no_file() { if [[ -e "$2" ]]; then out="(found $2)"$'\n'"$out"; bad "$1"; out=$LAST; else ok; fi; }  # no_file <label> <path>
nmatch() { local n; n=$(grep -cE -- "$1" <<<"$2") || true; echo "${n:-0}"; }   # nmatch <ERE> <text>: matching lines
steplog() {  # steplog <dir> <mode> <label slug>: SL is that step's log, or empty
  SL=$(find "$1/.agent/logs" -maxdepth 1 -type f -name "$2-[0-9]*-$3.log" -print 2>/dev/null | head -n1)
}
calls_of() { CALLS=$(cat "$1/.rat/calls" 2>/dev/null); }
no_counts() {  # no_counts <label> <repo>: the module was never asked for counts
  calls_of "$2"
  if grep -q '^counts' <<<"$CALLS"; then out=$CALLS; bad "$1: no counts call (the call log)"; out=$LAST; else ok; fi
}
counted() {  # counted <label> <repo> <args>: the module was asked "counts <args>"
  calls_of "$2"
  if grep -qxF -- "counts $3" <<<"$CALLS"; then ok; else out=$CALLS; bad "$1: the module was asked 'counts $3'"; out=$LAST; fi
}
fails_at() {  # fails_at <label> <dir> <mode> <step label> <log slug>: exit 1; the step's line FAILs; the FAIL summary is
  # on screen and not in the step's log
  code "$1: exit 1" 1
  hasf "$1: the step's line shows FAIL" "▶ $4 FAIL"
  hasf "$1: the FAIL summary is on screen" "VERIFY $3: FAIL — at \"$4\""
  steplog "$2" "$3" "$5"
  if [[ -n "$SL" ]] && ! grep -qF "VERIFY $3: FAIL" "$SL"; then ok
  else out="log: ${SL:-(none)}"$'\n'"$(cat "${SL:-/dev/null}" 2>/dev/null)"; bad "$1: the step's log exists and doesn't hold the FAIL summary (no fail_now inside the step)"; out=$LAST; fi
}
held() {  # held <label> <mode> <step label> <n> <m>: passed, the step's line WARNs, the summary repeats the totals
  code "$1: exit 0" 0
  has "$1: PASS" "^VERIFY $2: PASS"
  hasf "$1: the step's line shows WARN" "▶ $3 WARN"
  has "$1: the summary repeats the warning, with both totals" "^  ! .*held by the ratchet, $4 findings, baseline $5\$"
}
as_070() {  # as_070 <label> <repo>: failed as on 0.7.0: no counts call, nothing held, no ratchet line
  no_counts "$1" "$2"
  hasntf "$1: nothing held" 'held by the ratchet'
  hasntf "$1: no ratchet line" 'ratchet: '
}

# =================================================================================================================
# R6: held. A failing lint step whose counts are all at or below the merge-base's rows passes with WARN.
K=$KW
R=$(mkrepo held $'rat|lint|.|src/a.js|3\nrat|lint|.|src/b.js|2\nrat|typecheck|.|src/a.js|1') || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint $'src/a.js|2\nsrc/b.js|2'
av "$R" fast
held "held lint" fast "rat lint" 4 5
hasf "held lint: the typecheck step ran and passed" '▶ rat typecheck ok'
hasf "held lint: the test step ran and passed" '▶ rat unit tests ok'
counted "held lint" "$R" 'lint .'
calls_of "$R"
if grep -qE '^counts (typecheck|test)' <<<"$CALLS"; then out=$CALLS; bad "held lint: the passing steps were never counted"; out=$LAST; else ok; fi
hasntf "held lint: no ratchet line" 'ratchet: '
steplog "$R" fast rat-lint
if [[ -n "$SL" ]] && grep -qF 'rat-tool-output-lint-5521' "$SL"; then ok
else out="log: ${SL:-(none)}"; bad "held lint: the step's log keeps the tool's output"; out=$LAST; fi
yes_stamp=0; [[ -s "$R/.agent/verify-stamp" ]] && yes_stamp=1
eq "held lint: a held run passes, so it writes the stamp" "$yes_stamp" 1

# A file that went away and one that dropped: held, with the new total
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|3'
av "$R" fast
held "held lint, src/b.js gone" fast "rat lint" 3 5

# -v: the baseline is read outside the step, so a held step still passes when the step runs in a pipeline
rset "$R"; rfail "$R" lint; rcounts "$R" lint $'src/a.js|2\nsrc/b.js|2'
av "$R" fast -v
code "-v held: exit 0" 0
has "-v held: PASS" '^VERIFY fast: PASS'
has "-v held: the summary repeats the warning" '^  ! .*held by the ratchet, 4 findings, baseline 5$'

# R6: risen. a.js 3 → 4 and c.js (no row: 0) → 2 are listed; b.js 2 → 1 isn't
rset "$R"; rfail "$R" lint; rcounts "$R" lint $'src/a.js|4\nsrc/b.js|1\nsrc/c.js|2'
rm -f "$R/.agent/verify-stamp"   # the held runs' stamp: a failing run must not write a new one
av "$R" fast
fails_at "risen lint" "$R" fast "rat lint" rat-lint
hasf "risen lint: a.js is listed with both counts" 'ratchet: src/a.js 3 → 4'
hasf "risen lint: c.js, with no row, is listed from 0" 'ratchet: src/c.js 0 → 2'
hasntf "risen lint: b.js, below its row, isn't listed" 'ratchet: src/b.js'
hasntf "risen lint: nothing held" 'held by the ratchet'
eq "risen lint: one arrow line per file that rose" "$(nmatch ' → ' "$out")" 2
counted "risen lint" "$R" 'lint .'
no_file "risen lint: no stamp" "$R/.agent/verify-stamp"

# typecheck, held and risen (lint passes)
rset "$R"; rfail "$R" typecheck; rcounts "$R" typecheck 'src/a.js|1'
av "$R" fast
held "held typecheck" fast "rat typecheck" 1 1
counted "held typecheck" "$R" 'typecheck .'
rset "$R"; rfail "$R" typecheck; rcounts "$R" typecheck 'src/a.js|2'
av "$R" fast
fails_at "risen typecheck" "$R" fast "rat typecheck" rat-typecheck
hasf "risen typecheck: a.js is listed" 'ratchet: src/a.js 1 → 2'
rm -f "$R/.agent/verify-stamp"

# =================================================================================================================
# R8, through the driver: a passing step is never counted, and a failing test step is never held
rset "$R"; rcounts "$R" lint 'src/a.js|1'; rcounts "$R" typecheck 'src/a.js|1'
av "$R" fast
code "all passing: exit 0" 0
hasf "all passing: lint ok" '▶ rat lint ok'
hasf "all passing: typecheck ok" '▶ rat typecheck ok'
no_counts "all passing" "$R"
hasntf "all passing: nothing held" 'held by the ratchet'
rset "$R"; rfail "$R" test; rcounts "$R" test 'src/a.js|1'; rcounts "$R" lint 'src/a.js|1'
av "$R" fast
fails_at "failing test step" "$R" fast "rat unit tests" rat-unit-tests
as_070 "failing test step" "$R"

# =================================================================================================================
# R5: the baseline comes from the merge-base only
R=$(mkrepo mb-raise 'rat|lint|.|src/a.js|1') || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|3'
blput "$R" "$BL" 'rat|lint|.|src/a.js|9'   # raised in the working tree
av "$R" fast
fails_at "a working-tree raise is ignored" "$R" fast "rat lint" rat-lint
hasf "a working-tree raise is ignored: the merge-base's count is the old one" 'ratchet: src/a.js 1 → 3'
commit_all "$R" "raise the baseline on the branch" || exit 2
av "$R" fast
fails_at "a branch commit's raise is ignored" "$R" fast "rat lint" rat-lint
hasf "a branch commit's raise is ignored: the merge-base's count is the old one" 'ratchet: src/a.js 1 → 3'

R=$(mkrepo mb-lower 'rat|lint|.|src/a.js|9') || exit 2
blput "$R" "$BL" 'rat|lint|.|src/a.js|1'
commit_all "$R" "lower the baseline on the branch" || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|3'
av "$R" fast
held "a branch commit's lower baseline is ignored" fast "rat lint" 3 9

R=$(mkrepo mb-branch-only '') || exit 2   # the branch adds a baseline the merge-base doesn't have
blput "$R" "$BL" 'rat|lint|.|src/a.js|9'
commit_all "$R" "a baseline on the branch only" || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|3'
av "$R" fast
fails_at "no file at the merge-base" "$R" fast "rat lint" rat-lint
as_070 "no file at the merge-base" "$R"
MB_NEW=$R

# No merge-base: the base branch doesn't exist (an unrelated history already fails 0.7.0 at "changed files")
R=$(mkrepo mb-nobase 'rat|lint|.|src/a.js|9' 'BASE_BRANCH=nosuchbase') || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|3'
av "$R" fast
fails_at "no base branch" "$R" fast "rat lint" rat-lint
as_070 "no base branch" "$R"
has "no base branch: the driver's own warning" "base branch 'nosuchbase' doesn't exist here"
hasnt "no base branch: no warning of the ratchet's own" '(lint-baseline|lint baseline|ratchet)'

R=$(mkrepo mb-norows $'rat|typecheck|.|src/a.js|9\nother|lint|.|src/a.js|9\nrat|lint|pkgs/z|src/a.js|9') || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|3'
av "$R" fast
fails_at "no rows for this module, kind and package" "$R" fast "rat lint" rat-lint
as_070 "no rows for this module, kind and package" "$R"

# =================================================================================================================
# Keys: the plan's "./pkgs/a/" is the baseline's "pkgs/a"; a REPO_CONFIG entry with no directory puts it at the root
R=$(mkrepo keys 'rat|lint|pkgs/a|src/a.js|3') || exit 2
rset "$R"; printf './pkgs/a/\n' > "$R/.rat/dir"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|2' pkgs_a
av "$R" fast
held "plan dir ./pkgs/a/, baseline dir pkgs/a" fast "rat lint" 2 3

K=$KWR
R=$(mkrepo rootcfg 'rat|lint|.|src/a.js|1') || exit 2   # .kit/ holds a lower one, which isn't this kit's
git -C "$R" checkout -q main || exit 2
blput "$R" lint-baseline.tsv 'rat|lint|.|src/a.js|3'
git -C "$R" add lint-baseline.tsv && git -C "$R" commit -qm "the root baseline" || exit 2
git -C "$R" checkout -q -B feature || exit 2
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|2'
av "$R" fast
held "first REPO_CONFIG with no directory: lint-baseline.tsv at the root" fast "rat lint" 2 3
K=$KW

# =================================================================================================================
# R7: counts can't count, failed, or printed a bad line: the step fails, never held, the FAIL line on screen
# one line holding the word rat, then the word counts (rat-tool-output-… and "ratchet:" alone don't count)
MODVERB='(^|[^A-Za-z0-9_-])rat[^A-Za-z0-9_-](.*[^A-Za-z0-9_])?counts([^A-Za-z0-9_]|$)'
MODCANT='(^|[^A-Za-z0-9_-])rat[^A-Za-z0-9_-](.*[^A-Za-z0-9_])?can.t count'   # the word rat, then "can't count"
R7R=$(mkrepo r7 'rat|lint|.|src/a.js|3') || exit 2
rset "$R7R"; rfail "$R7R" lint; rcexit "$R7R" lint 3
av "$R7R" fast
fails_at "counts exits 3" "$R7R" fast "rat lint" rat-lint
has "counts exits 3: a line says the module can't count it" "$MODCANT"
steplog "$R7R" fast rat-lint
eq "counts exits 3: exactly one such line in the step's log" "$(nmatch "can.t count" "$(cat "${SL:-/dev/null}")")" 1
hasntf "counts exits 3: nothing held" 'held by the ratchet'
counted "counts exits 3" "$R7R" 'lint .'
for e in 2 5 1; do
  rset "$R7R"; rfail "$R7R" lint; rcounts "$R7R" lint 'src/a.js|1'; rcexit "$R7R" lint "$e"
  av "$R7R" fast
  fails_at "counts exits $e" "$R7R" fast "rat lint" rat-lint
  has "counts exits $e: a line names the module and the verb" "$MODVERB"
  hasntf "counts exits $e: nothing held" 'held by the ratchet'
done
BADLINES=('src/a.js|0' 'src/a.js 1' '|1' 'src/a.js|1|x' 'src/a.js|one')
for b in "${BADLINES[@]}"; do
  rset "$R7R"; rfail "$R7R" lint; rcounts "$R7R" lint $'src/z.js|1\n'"$b"
  av "$R7R" fast
  fails_at "counts prints '$b'" "$R7R" fast "rat lint" rat-lint
  has "counts prints '$b': a line names the module and the verb" "$MODVERB"
  hasntf "counts prints '$b': nothing held" 'held by the ratchet'
done

# =================================================================================================================
# A malformed or duplicate baseline: one warning naming the line; every step fails as on 0.7.0
GOOD='rat|lint|.|src/a.js|3'
MALFORMED=(
  'rat|lint|.|src/b.js|three'
  'rat|lint|.|src/b.js|0'
  'rat|build|.|src/b.js|2'
  'rat|lint|.|src/b.js'
  'rat|lint|.|src/a.js|4'
)
n=0
for m in "${MALFORMED[@]}"; do
  n=$((n + 1))
  R=$(mkrepo "bad-$n" "$GOOD"$'\n'"$m"$'\n''rat|typecheck|.|src/a.js|3') || exit 2   # the bad row is line 3
  f=${m#*|*|*|}; f=${f%%|*}
  rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|1'
  av "$R" fast
  fails_at "baseline line 3 '$m'" "$R" fast "rat lint" rat-lint
  as_070 "baseline line 3 '$m'" "$R"
  w=$(sed -n '/^warnings:$/,$p' <<<"$out" | grep -iE '^  ! .*baseline' || true)
  eq "baseline line 3 '$m': exactly one warning about the baseline in the summary" "$(nmatch . "$w")" 1
  if grep -qE "line 3([^0-9]|$)|${f//./\\.}" <<<"$w"; then ok; else out=$w; bad "baseline line 3 '$m': the warning names the line"; out=$LAST; fi
  rset "$R"; rfail "$R" typecheck; rcounts "$R" typecheck 'src/a.js|1'
  av "$R" fast
  fails_at "baseline line 3 '$m', typecheck" "$R" fast "rat typecheck" rat-typecheck
  as_070 "baseline line 3 '$m', typecheck" "$R"
done

# =================================================================================================================
# R12: lint baseline under Needs attention in diff (level RISK), before full's summary, and RISK_PATHS winning
diff_has() {  # diff_has <label> <repo> <label shown>: the report and the summary list the baseline once, at RISK
  local rep
  av "$2" diff
  code "$1: diff exits 0" 0
  has "$1: level RISK" '^CHANGE REPORT: RISK'
  eq "$1: one '$3' line under the CHANGE REPORT line" "$(nmatch "^- $3: \\.kit/lint-baseline\\.tsv\$" "$out")" 1
  eq "$1: '$3' named once on screen" "$(nmatch "$3" "$out")" 1
  rep=$(cat "$2/.agent/change-report.md" 2>/dev/null)
  eq "$1: one '$3' line in the report" "$(nmatch "^- \\*\\*$3\\*\\*: \`\\.kit/lint-baseline\\.tsv\`\$" "$rep")" 1
}
full_has() {  # full_has <label> <repo>: full passes and prints the baseline line once, before its summary
  local a b
  av "$2" full
  code "$1: full exits 0" 0
  has "$1: full PASS" '^VERIFY full: PASS'
  eq "$1: one 'lint baseline' line in full" "$(nmatch 'lint baseline: \.kit/lint-baseline\.tsv$' "$out")" 1
  a=$(grep -nE 'lint baseline: \.kit/lint-baseline\.tsv$' <<<"$out" | head -n1); a=${a%%:*}
  b=$(grep -nE '^VERIFY full: ' <<<"$out" | tail -n1); b=${b%%:*}
  if [[ -n "$a" && -n "$b" ]] && (( a < b )); then ok; else bad "$1: the line comes before full's summary (line ${a:-none}, summary ${b:-none})"; fi
}
R=$(mkrepo r12-commit 'rat|lint|.|src/a.js|3') || exit 2
blput "$R" "$BL" 'rat|lint|.|src/a.js|2'
commit_all "$R" "accept a lower baseline" || exit 2
rset "$R"
diff_has "a branch commit changes the baseline" "$R" 'lint baseline'
full_has "a branch commit changes the baseline" "$R"

R=$(mkrepo r12-tree 'rat|lint|.|src/a.js|3') || exit 2
blput "$R" "$BL" 'rat|lint|.|src/a.js|2'
rset "$R"
diff_has "the working tree changes the baseline" "$R" 'lint baseline'
full_has "the working tree changes the baseline" "$R"

rset "$MB_NEW"
diff_has "a baseline new on the branch" "$MB_NEW" 'lint baseline'

R=$(mkrepo r12-none 'rat|lint|.|src/a.js|3') || exit 2
printf 'three\n' > "$R/src/app.js"
commit_all "$R" "source only" || exit 2
rset "$R"
av "$R" diff
code "baseline unchanged: diff exits 0" 0
has "baseline unchanged: level LOW" '^CHANGE REPORT: LOW'
hasntf "baseline unchanged: no lint baseline line in diff" 'lint baseline'
rep=$(cat "$R/.agent/change-report.md" 2>/dev/null)
eq "baseline unchanged: the report names no lint baseline" "$(nmatch 'lint baseline' "$rep")" 0
av "$R" full
code "baseline unchanged: full exits 0" 0
hasntf "baseline unchanged: no lint baseline line in full" 'lint baseline'

R=$(mkrepo r12-riskpaths 'rat|lint|.|src/a.js|3' 'RISK_PATHS=ratchet_file=lint-baseline') || exit 2
blput "$R" "$BL" 'rat|lint|.|src/a.js|2'
commit_all "$R" "accept a lower baseline" || exit 2
rset "$R"
diff_has "RISK_PATHS covers the baseline" "$R" 'ratchet file'
hasntf "RISK_PATHS covers the baseline: no lint baseline label in diff" 'lint baseline'

# =================================================================================================================
# R13: no baseline, both mocks: the run equals the shadowed run (step timings dropped), and no file is written
norm() { sed -E 's/ (ok|WARN) [0-9]+s$/ \1/' <<<"$1"; }
r13() {  # r13 <label> <dir> <args...>: the core's run, then the shadow core's, of the same tree
  local l=$1 d=$2 a ra; shift 2
  av "$d" "$@"; a=$(norm "$out"); ra=$rc; R13_OUT=$out
  av_with "$AVS" "$d" "$@"
  eq "R13 $l: the same exit as the shadowed run" "$ra" "$rc"
  eq "R13 $l: the same output as the shadowed run" "$a" "$(norm "$out")"
  out=$R13_OUT; rc=$ra; LAST=$out
}
K=$KW13
R=$(mkrepo r13-web '') || exit 2
rset "$R"; rcounts "$R" lint 'src/a.js|1'
r13 "web mock, fast passing" "$R" fast
code "R13 web mock, fast passing: exit 0" 0
r13 "web mock, full passing" "$R" full
code "R13 web mock, full passing: exit 0" 0
rset "$R"; rfail "$R" lint; rcounts "$R" lint 'src/a.js|1'
r13 "web mock, fast, lint failing" "$R" fast
fails_at "R13 web mock, fast, lint failing" "$R" fast "rat lint" rat-lint
no_counts "R13 web mock, fast, lint failing" "$R"
rset "$R"; rfail "$R" typecheck; rcounts "$R" typecheck 'src/a.js|1'
r13 "web mock, full, typecheck failing" "$R" full
fails_at "R13 web mock, full, typecheck failing" "$R" full "rat typecheck" rat-typecheck
found=$(find "$R" -name 'lint-baseline.tsv' -print)
eq "R13 web mock: no baseline file was written" "$found" ""
st=$(git -C "$R" status --porcelain --untracked-files=all)
eq "R13 web mock: the tree holds only the case's own edit" "$st" " M src/app.js"

wsrepo() {  # wsrepo <repo> [<baseline rows>]: on dev with src/app.js, .demo/ (detect, affected for the mock's graph
  # slot, plan-fast, plan-full) and the baseline committed; then branch feature/x with src/app.js changed and committed
  local r=$1
  mkdir -p "$r/src" "$r/.demo" || return 2
  git init -q -b dev "$r" || return 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  : > "$r/.demo/detect"
  printf '.\tthe whole repo\n' > "$r/.demo/affected"
  printf '%s\n' "step${TAB}lint${TAB}demo lint${TAB}.${TAB}echo 'demo-lint-out-7713'; [ ! -f .demo/fail-lint ] || exit 1" \
    "step${TAB}test${TAB}unit tests${TAB}.${TAB}echo '# pass 1'" > "$r/.demo/plan-fast"
  cp "$r/.demo/plan-fast" "$r/.demo/plan-full" || return 2
  if [[ -n "${2:-}" ]]; then blput "$r" "$WBL" "$2" || return 2; fi
  git -C "$r" add -A && git -C "$r" commit -qm base || return 2
  git -C "$r" checkout -q -b feature/x || return 2
  printf 'export const app = 2;\n' > "$r/src/app.js"
  git -C "$r" commit -qam change || return 2
}
mkws() { mkdir -p "$1/.wskit" "$1/src" && printf 'BASE_BRANCH=dev\n' > "$1/.wskit/kit.conf"; }   # mkws <dir>

K=$(mkwskit ws13 0) || exit 2
WS=$WORK/ws13
mkws "$WS" || exit 2
wsrepo "$WS/src/pkga" || exit 2
wsrepo "$WS/src/pkgb" || exit 2
printf 'export const app = 3;\n' > "$WS/src/pkgb/src/app.js"
printf 'src/app.js\t1\n' > "$WS/src/pkga/.demo/counts"
r13 "workspace mock, fast passing" "$WS" fast
code "R13 workspace mock, fast passing: exit 0" 0
r13 "workspace mock, full passing" "$WS" full
code "R13 workspace mock, full passing: exit 0" 0
: > "$WS/src/pkga/.demo/fail-lint"
r13 "workspace mock, fast, lint failing" "$WS" fast
fails_at "R13 workspace mock, fast, lint failing" "$WS" fast "src/pkga: demo lint" src-pkga-demo-lint
found=$(find "$WS" -name 'lint-baseline.tsv' -print)
eq "R13 workspace mock: no baseline file was written" "$found" ""

# =================================================================================================================
# R14: the workspace mock, two repos, each with its own baseline at its own merge-base: pkga held, pkgb risen
K=$(mkwskit ws14 1) || exit 2
WS=$WORK/ws14
mkws "$WS" || exit 2
wsrepo "$WS/src/pkga" 'stack-demo|lint|.|src/app.js|3' || exit 2
wsrepo "$WS/src/pkgb" 'stack-demo|lint|.|src/app.js|1' || exit 2
blput "$WS/src/pkgb" "$WBL" 'stack-demo|lint|.|src/app.js|9'   # pkgb's branch raises its own: never read
commit_all "$WS/src/pkgb" "raise the baseline on the branch" || exit 2
for p in pkga pkgb; do
  : > "$WS/src/$p/.demo/fail-lint"
  printf 'src/app.js\t2\n' > "$WS/src/$p/.demo/counts"
done
rm -f "$WORK/ws-calls.log"
av "$WS" fast
fails_at "R14 pkgb risen" "$WS" fast "src/pkgb: demo lint" src-pkgb-demo-lint
hasf "R14 pkga's lint step is held: its line shows WARN" '▶ src/pkga: demo lint WARN'
has "R14 pkga held against its own baseline (3)" 'held by the ratchet, 2 findings, baseline 3$'
hasf "R14 pkgb risen against its own merge-base's baseline (1)" 'ratchet: src/app.js 1 → 2'
hasnt "R14 neither repo read the other's, nor pkgb its branch's" 'held by the ratchet, 2 findings, baseline (1|9)$|ratchet: src/app.js (3|9) → '
wl=$(cat "$WORK/ws-calls.log" 2>/dev/null)
for p in pkga pkgb; do
  if grep -qxF "$WS/src/$p${TAB}counts lint ." <<<"$wl"; then ok
  else out=$wl; bad "R14 $p's module was asked 'counts lint .' with AV_ROOT its repo"; out=$LAST; fi
done

# A workspace plan-root lint step is never held: the root's own answers would hold it, and the root's .wskit/ has a
# baseline with rows for it
WS=$WORK/wsp
mkws "$WS" || exit 2
mkdir -p "$WS/.demo" || exit 2
printf 'step\tlint\tdemo root lint\t.\techo root-lint-out-6620; exit 1\n' > "$WS/.demo/plan-root-fast"
: > "$WS/.demo/counts"
blput "$WS" "$WBL" 'stack-demo|lint|.|src/app.js|5'
wsrepo "$WS/src/pkga" 'stack-demo|lint|.|src/app.js|5' || exit 2
printf 'src/app.js\t1\n' > "$WS/src/pkga/.demo/counts"
rm -f "$WORK/ws-calls.log"
av "$WS" fast
fails_at "plan-root lint" "$WS" fast "demo root lint" demo-root-lint
hasntf "plan-root lint: nothing held" 'held by the ratchet'
hasntf "plan-root lint: no ratchet line" 'ratchet: '
wl=$(cat "$WORK/ws-calls.log" 2>/dev/null)
if grep -qE "${TAB}counts( |$)" <<<"$wl"; then out=$wl; bad "plan-root lint: the module was never asked for counts"; out=$LAST; else ok; fi

# =================================================================================================================
# [PROPERTY] R8: av_ratchet_step, called directly in a child bash that sources lib/verify/*.sh, over 200 seeded
# baselines and counts: the verdict is "every count at or below its baseline", whenever the module could count
K=$KW
PR=$(mkrepo prop '') || exit 2
git -C "$PR" checkout -q main || exit 2
PC="$WORK/pcases"; mkdir -p "$PC" || exit 2
POOL=('src/f1.js' 'src/f2.js' 'lib/f3.py' 'src/my file.js' '-' 'src/f6.ts')
PN=200
shuffle() {  # shuffle <items...>: SH is the items in a seeded random order
  local x y t; SH=("$@")
  for ((x = ${#SH[@]} - 1; x > 0; x--)); do y=$((RANDOM % (x + 1))); t=${SH[x]}; SH[x]=${SH[y]}; SH[y]=$t; done
}
pick() { local a=("$@"); P=${a[RANDOM % ${#a[@]}]}; }
P_KIND=() P_EXIT=() P_HELD=() P_TOT=() P_RISEN=()
n_pass=0 n_127=0 n_held=0 n_risen=0
for ((i = 1; i <= PN; i++)); do
  unset pbase pcur; declare -A pbase=() pcur=()
  pk=lint; (( RANDOM % 2 )) && pk=typecheck
  po=typecheck; [[ "$pk" == lint ]] || po=lint
  r=$((RANDOM % 10))
  if (( r == 0 )); then pe=0; elif (( r == 1 )); then pe=127; else pick 1 2 5; pe=$P; fi
  shuffle "${POOL[@]}"; S=("${SH[@]}")
  rows=() m=0
  for ((j = 0; j < 1 + RANDOM % 4; j++)); do
    v=$((1 + RANDOM % 5)); pbase["${S[j]}"]=$v; m=$((m + v)); rows+=("rat${TAB}$pk${TAB}.${TAB}${S[j]}${TAB}$v")
  done
  for f in "${POOL[@]}"; do   # rows for another kind, another module and another package: never this step's
    (( RANDOM % 3 )) || rows+=("rat${TAB}$po${TAB}.${TAB}$f${TAB}$((1 + RANDOM % 9))")
    (( RANDOM % 3 )) || rows+=("other${TAB}$pk${TAB}.${TAB}$f${TAB}$((1 + RANDOM % 9))")
    (( RANDOM % 3 )) || rows+=("rat${TAB}$pk${TAB}pkgs/x${TAB}$f${TAB}$((1 + RANDOM % 9))")
  done
  case $((RANDOM % 3)) in
    0) for f in "${!pbase[@]}"; do c=$((RANDOM % (${pbase[$f]} + 1))); (( c == 0 )) || pcur["$f"]=$c; done ;;
    1) for f in "${!pbase[@]}"; do c=$((RANDOM % (${pbase[$f]} + 1))); (( c == 0 )) || pcur["$f"]=$c; done
       for ((j = 0; j <= RANDOM % 2; j++)); do pick "${POOL[@]}"; pcur["$P"]=$(( ${pbase[$P]:-0} + 1 + RANDOM % 3 )); done ;;
    2) for f in "${POOL[@]}"; do (( RANDOM % 2 )) || pcur["$f"]=$((1 + RANDOM % 6)); done ;;
  esac
  tn=0 held=1 risen="" clines=()
  for f in "${!pcur[@]}"; do
    c=${pcur[$f]}; b=${pbase[$f]:-0}; tn=$((tn + c)); clines+=("$f${TAB}$c")
    if (( c > b )); then held=0; risen+="ratchet: $f $b → $c"$'\n'; fi
  done
  d="$PC/$i"; mkdir -p "$d" || exit 2
  shuffle "${rows[@]}"
  { printf '# lint baseline (synthetic), case %d\n' "$i"; printf '%s\n' "${SH[@]}"; } > "$d/baseline"
  if (( ${#clines[@]} )); then shuffle "${clines[@]}"; printf '%s\n' "${SH[@]}" > "$d/counts"; else : > "$d/counts"; fi
  printf '%s\n' "$pk" > "$d/kind"; printf '%s\n' "$pe" > "$d/exit"
  P_KIND[i]=$pk; P_EXIT[i]=$pe; P_HELD[i]=$held; P_TOT[i]="$tn $m"; P_RISEN[i]=$risen
  if (( pe == 0 )); then n_pass=$((n_pass + 1)); elif (( pe == 127 )); then n_127=$((n_127 + 1))
  elif (( held )); then n_held=$((n_held + 1)); else n_risen=$((n_risen + 1)); fi
done
if (( n_pass >= 5 && n_127 >= 5 && n_held >= 40 && n_risen >= 40 )); then ok
else out="passing $n_pass, 127 $n_127, held $n_held, risen $n_risen"; bad "[PROPERTY] R8: the generator covers every verdict (seed $SEED)"; fi

H="$WORK/h.sh"
cat > "$H" <<'EOF'
#!/usr/bin/env bash
set -uo pipefail
ROOT=$1; H_SNIP=$2
cd "$ROOT" || exit 2
. "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
MODE=fast; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$ROOT/.agent/logs"
mkdir -p "$LOGDIR"
for h_f in "$CORE"/lib/verify/*.sh; do . "$h_f"; done
. "$H_SNIP"
EOF
cat > "$WORK/prop-snip.sh" <<'EOF'
for f in av_ratchet_path av_ratchet_load av_ratchet_step; do
  declare -F "$f" >/dev/null || { echo "$f is not defined once lib/verify/*.sh is sourced"; exit 9; }
done
AV_CFG_ROOT=$ROOT; ENABLED=1
AV_MAIN_DIR=$ROOT; AV_STATE_DIR="$ROOT/.agent/verify/rat"; AV_CHANGED_FILE=""; AV_TARGETS_FILE=""
mkdir -p "$AV_STATE_DIR" || exit 8
for ((i = 1; i <= P_N; i++)); do
  c="$P_CASES/$i"
  cp "$c/baseline" "$ROOT/$P_BL" || exit 8
  git add -- "$P_BL" || exit 8
  git commit -q --allow-empty -m "case $i" || exit 8
  rm -rf "$ROOT/.rat" && mkdir -p "$ROOT/.rat" || exit 8
  IFS= read -r k < "$c/kind"; IFS= read -r e < "$c/exit"
  cp "$c/counts" "$ROOT/.rat/counts-$k-_" || exit 8
  av_ratchet_load "$ROOT"
  : > "$WARN_FILE"
  av_ratchet_step "$P_MOD" rat "$k" . "echo prop-tool-output-$i; exit $e" > "$c/out" 2>&1
  echo "$?" > "$c/rc"
  cp "$WARN_FILE" "$c/warn" || exit 8
  if [[ -f "$ROOT/.rat/calls" ]]; then cp "$ROOT/.rat/calls" "$c/calls"; else : > "$c/calls"; fi
done
echo "property: every case ran"
EOF
out=$(KIT_ADAPTER="$KW" P_N=$PN P_CASES="$PC" P_BL="$BL" P_MOD="$PMOD" bash "$H" "$PR" "$WORK/prop-snip.sh" 2>&1 </dev/null); rc=$?
LAST=$out
code "[PROPERTY] R8: the harness ran" 0
has "[PROPERTY] R8: every case ran (no exit inside av_ratchet_step)" '^property: every case ran$'
p_bad=()
for ((i = 1; i <= PN; i++)); do
  d="$PC/$i"
  [[ -f "$d/rc" ]] || { p_bad+=("seed $SEED, case $i: never ran"); continue; }
  got=$(<"$d/rc"); pw=$(<"$d/warn"); pcalls=$(<"$d/calls"); decolor "$(<"$d/out")"; po=$DC
  e=${P_EXIT[i]} why=""
  if (( e == 0 || e == 127 )); then
    [[ "$got" == "$e" ]] || why+="returned $got, wanted $e; "
    if grep -q '^counts' <<<"$pcalls"; then why+="counts was called; "; fi
    if grep -qF 'held by the ratchet' <<<"$pw"; then why+="held; "; fi
  elif (( P_HELD[i] )); then
    read -r tn m <<<"${P_TOT[i]}"
    [[ "$got" == 0 ]] || why+="returned $got, wanted 0 (every count at or below its baseline); "
    grep -qE "held by the ratchet, $tn findings, baseline $m\$" <<<"$pw" || why+="no 'held by the ratchet, $tn findings, baseline $m' warning; "
    grep -qxF "counts ${P_KIND[i]} ." <<<"$pcalls" || why+="no 'counts ${P_KIND[i]} .' call; "
  else
    [[ "$got" == "$e" ]] || why+="returned $got, wanted the command's $e (a count rose); "
    if grep -qF 'held by the ratchet' <<<"$pw"; then why+="held; "; fi
    while IFS= read -r l; do
      [[ -z "$l" ]] || grep -qF -- "$l" <<<"$po" || why+="no '$l' line; "
    done <<<"${P_RISEN[i]}"
    wn=$(nmatch . "${P_RISEN[i]}"); gn=$(nmatch ' → ' "$po")
    [[ "$wn" == "$gn" ]] || why+="$gn arrow lines, wanted $wn; "
  fi
  [[ -z "$why" ]] || p_bad+=("seed $SEED, case $i (${P_KIND[i]}, step exit $e): $why
    baseline:
$(sed 's/^/      | /' "$d/baseline")
    counts:
$(sed 's/^/      | /' "$d/counts")
    output:
$(head -n 8 <<<"$po" | sed 's/^/      | /')")
done
if (( ${#p_bad[@]} == 0 )); then ok
else out=$(printf '%s\n' "${p_bad[@]}" | head -n 60); bad "[PROPERTY] R8: the verdict is 'every count at or below its baseline' (${#p_bad[@]} of $PN cases wrong; seed $SEED)"; fi

cd "$WORK" || exit 2
finish
