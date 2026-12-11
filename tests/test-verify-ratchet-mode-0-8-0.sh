#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the modules' bodies and pty command lines are literal text: nothing may expand here
# core-0-8-0-ratchet T6 (tasks.md T5): `agent-verify ratchet [--accept]`, the core mode that counts every package and
# writes the lint baseline (requirements.md R9-R11, R14, R15; design.md §1, §4; plan.md "Needs attention" 1, 7, 10).
# The driver and kit-info run by path ("$CORE/bin/agent-verify", "$CORE/bin/kit-info") in scratch git repos under $WORK,
# under tests/lib.sh's throwaway HOME, with stub semgrep, gitleaks, node, make and the CLI first on PATH. Synthetic data
# only; nothing reaches the network. SHOW=1 prints each run; KEEP=1 keeps $WORK.
#
# The scratch module rat.sh (module name `rat`) answers from $AV_ROOT/.rat/; every call appends "<args>" to .rat/calls
# and "<AV_MODE> <verb>" to .rat/modes:
#   detect               exit 0
#   packages             prints .rat/packages (`<dir>\t<name>` lines), exit 0
#   counts <kind> <dir>  prints .rat/counts-<kind>-<slug> (<dir> without a leading ./ or a trailing /, then every
#                        character but a letter or digit as _); exits with .rat/counts-exit-<kind>-<slug> when it
#                        exists, else 0 when the counts file exists and 3 when it doesn't
#   anything else        exit 3
# ratoff.sh (module `ratoff`) logs to .rat/off-calls and doesn't apply (detect exits 1).
# The web kit is the web mock's kit with its VERIFY_STACKS, VERIFY_GRAPHS and FORMATTERS lines dropped and rat and
# ratoff added, so its baseline is .kit/lint-baseline.tsv. A web repo: main holds .kit/mock.conf, pkgs/{a..e}/ and the
# baseline below; the work is on branch feature with src/app.js edited. Packages are listed unsorted, pkgs/b as
# "./pkgs/b/", and each counts file lists its files unsorted.
#
# What this pins, wording included:
#   - R9: `agent-verify ratchet` (CLAUDECODE set is fine: only --accept is the user's) asks every applied module for
#     `packages`, then `counts lint <dir>` and `counts typecheck <dir>` for every package, with AV_MODE=ratchet; a module
#     whose detect exits 1 is never asked for packages or counts.
#   - .agent/ratchet/current.tsv: every non-comment, non-empty line is `<module>\t<kind>\t<dir>\t<file>\t<count>` with the
#     dir in key form (no ./, no trailing /) and a positive count, and the lines are exactly the current counts, sorted
#     (the synthetic names sort the same in the C locale and en_US.UTF-8).
#   - .agent/ratchet/report.md: the row of each file above the baseline says "above", each below says "below", each with
#     no baseline row says "new" (on its line, or in the nearest heading before it), with its counts; each package whose
#     counts exits 3 has a "can't count" (any apostrophe) row naming its dir; a counts call exiting anything else is the
#     line "failed: <module> <kind> <dir>, exit <n>".
#   - The one summary line, compared against the merge-base's baseline (a working-tree edit to it is ignored):
#     `RATCHET: <n> rows, <a> above the baseline, <b> below, <c> packages not counted. Report: .agent/ratchet/report.md`
#     <n> the current rows, <a> the rows above their baseline row, <b> those below, <c> the counts calls that exited
#     3 or failed. It is the only summary line: no `VERIFY <mode>:` line. Exit 1 when <a> > 0 or a call failed, else 0.
#     No verify stamp is written.
#   - R10: `--accept` with CLAUDECODE=1, stdin /dev/null or stdout a pipe exits 2 before any module call (the call logs
#     are empty) and writes nothing (no .agent/, the tree unchanged). Under a pty with CLAUDECODE unset it writes the
#     baseline in the working tree: comment lines first, one holding "agent-verify ratchet --accept" and one "commit",
#     then current.tsv's rows, sorted; it prints a note naming lint-baseline.tsv and "commit". A package whose counts
#     exits 3 doesn't stop it (exit 0); a failed counts call does (exit 1, the baseline unchanged). A missing baseline
#     directory (first REPO_CONFIG entry cfg/ratchet.conf, no cfg/) is refused: non-zero, no cfg/ made, "cfg" named.
#   - R11: kit-info health exits 1 with a "^FAIL ... VERIFY_KIT_MODES ..." line naming ratchet and "core mode" for a kit
#     mode named ratchet; agent-verify ratchet with that kit runs the core's mode (the kit's script never runs).
#   - R14: on the workspace mock (src/pkga changed, src/pkgb unchanged), every repo is counted against its own
#     merge-base's .wskit/lint-baseline.tsv, in one summary line; the report names both repos; --accept writes each
#     repo's .wskit/lint-baseline.tsv.
#   - R15: captured `--help` is exactly `sed -n 3,20p bin/agent-verify` and names `ratchet [--accept]`;
#     `agent-verify ratchet x` prints "ratchet takes no argument" and exits 2.
# The pty cases use script(1); without a pty each prints "# SKIP" and the refusals still run without one.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)  # git prints physical paths
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR"
export GIT_CEILING_DIRECTORIES="$WORK" CORE
unset SKIP AGENT_VERIFY_SKIP EXTRA_FAST_CMD REQUIRE_TESTS TEST_EVIDENCE_REGEX CI FORCE_COLOR NO_COLOR VERIFY_STAMP \
  SEMGREP_ENABLE_VERSION_CHECK SEMGREP_SEND_METRICS AV_ROOT AV_MAIN AV_MODE AV_ALL AV_CHANGED AV_TARGETS AV_STATE \
  AV_SECTION KIT_DIR CORE_HOME VENDORED_PATHS RISK_PATHS DIFF_CMD AGENT_SKIP_VERIFY_GATE KIT_STATUS_NOW \
  MOCK_CONFIG_TRUST MOCK_TEST_GLOBS MOCK_CALL_LOG AV_ATTENTION_HOOKS AV_KIT_MODE MODE VERBOSE ROOT LOGDIR \
  MOCK_MODE_MARK MOCK_MODE_EXIT MOCK_MODE_ENV ENV BASH_ENV CDPATH
AV="$CORE/bin/agent-verify"
KI="$CORE/bin/kit-info"
TAB=$'\t'
BL=.kit/lint-baseline.tsv     # the web kit's baseline, relative to a repo
WBL=.wskit/lint-baseline.tsv  # the workspace mock's, relative to each repo
MARK="$WORK/mark"
LAST=""
K=""
mkdir -p "$WORK/out" || exit 2

# ---- Stubs -----------------------------------------------------------------------------------------------------------
for t in claude node make; do  # the mocks' REQUIRED_TOOLS and the CLI, for health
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

# ---- The scratch modules ---------------------------------------------------------------------------------------------
RAT_SRC="$WORK/rat.sh"
cat > "$RAT_SRC" <<'EOF'
#!/usr/bin/env bash
# rat: a synthetic stack module answering from $AV_ROOT/.rat/ (a test double)
d="${AV_ROOT:-.}/.rat"
mkdir -p "$d" || exit 2
printf '%s\n' "$*" >> "$d/calls"
printf '%s %s\n' "${AV_MODE:-}" "${1:-}" >> "$d/modes"
slug() { local s=$1; s=${s#./}; s=${s%/}; [[ -n "$s" ]] || s=.; printf '%s' "$s" | tr -c 'A-Za-z0-9' '_'; }
case ${1:-} in
  detect) echo "rat: synthetic packages" ;;
  packages) [[ -f "$d/packages" ]] && cat "$d/packages"; exit 0 ;;
  counts)
    s=$(slug "${3:-}"); f="$d/counts-${2:-}-$s"; e="$d/counts-exit-${2:-}-$s"
    [[ -f "$f" ]] && cat "$f"
    if [[ -f "$e" ]]; then IFS= read -r c < "$e"; exit "${c:-0}"; fi
    [[ -f "$f" ]] && exit 0
    exit 3 ;;
  *) exit 3 ;;
esac
EOF
OFF_SRC="$WORK/ratoff.sh"
cat > "$OFF_SRC" <<'EOF'
#!/usr/bin/env bash
# ratoff: a synthetic stack module that never applies (a test double)
d="${AV_ROOT:-.}/.rat"
mkdir -p "$d" || exit 2
printf '%s\n' "$*" >> "$d/off-calls"
case ${1:-} in
  detect) exit 1 ;;
  packages) printf 'pkgs/a\ta\n'; exit 0 ;;
  counts) printf 'pkgs/a/one.js\t7\n'; exit 0 ;;
  *) exit 3 ;;
esac
EOF
chmod +x "$RAT_SRC" "$OFF_SRC"

# ---- Kits ------------------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <ERE of the web mock's adapter lines to drop> [<adapter line>...]: prints its adapter.conf
  local d="$WORK/kits/$1/kit" drop=$2 l; shift 2
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/web/kit/." "$d/" || return 2
  grep -vE -- "$drop" "$CORE/tests/mocks/web/kit/adapter.conf" > "$d/adapter.conf" || return 2
  cp -p "$RAT_SRC" "$d/rat.sh" && cp -p "$OFF_SRC" "$d/ratoff.sh" || return 2
  printf '%s\n' 'VERIFY_STACKS=@KIT@/kit/rat.sh' 'VERIFY_STACKS=@KIT@/kit/ratoff.sh' >> "$d/adapter.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}
KW=$(mkkit web '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS)=') || exit 2
KCFG=$(mkkit webcfg '^(VERIFY_STACKS|VERIFY_GRAPHS|FORMATTERS|REPO_CONFIG)=' \
  'REPO_CONFIG=cfg/ratchet.conf' 'REPO_CONFIG=.kit/mock.conf') || exit 2   # its baseline is cfg/lint-baseline.tsv
mkwskit() {  # mkwskit <name> [<adapter line>...]: the workspace mock's kit; its stack-demo.sh first appends
  # "<AV_ROOT>\t<AV_MODE>\t<args>" to $WORK/ws-calls.log, then runs the mock's module (renamed stack-demo-real.sh)
  local d="$WORK/kits/$1/kit" l; shift
  mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/workspace/kit/." "$d/" || return 2
  mv "$d/stack-demo.sh" "$d/stack-demo-real.sh" || return 2
  cat > "$d/stack-demo.sh" <<EOF
#!/usr/bin/env bash
printf '%s\t%s\t%s\n' "\${AV_ROOT:-?}" "\${AV_MODE:-}" "\$*" >> '$WORK/ws-calls.log'
exec "\$(dirname "\$0")/stack-demo-real.sh" "\$@"
EOF
  chmod 755 "$d/stack-demo.sh" "$d/stack-demo-real.sh" || return 2
  for l in "$@"; do printf '%s\n' "$l" >> "$d/adapter.conf"; done
  printf '%s\n' "$d/adapter.conf"
}

# ---- Helpers ---------------------------------------------------------------------------------------------------------
decolor() {  # decolor <text>: DC is the text without ANSI colour codes
  local s=$1 re=$'\033''\[[0-9;]*m'
  while [[ "$s" =~ $re ]]; do s=${s//"${BASH_REMATCH[0]}"/}; done
  DC=$s
}
at() {  # at <dir> <cmd...>: the command in <dir>, stdin /dev/null, stdout captured; output in $out, exit in $rc
  local d=$1; shift
  raw=$(cd "$d" && "$@" 2>&1 </dev/null); rc=$?
  decolor "$raw"; out=$DC; LAST=$out
  if (( SHOW )); then printf '\n$ (%s) %s\nexit %s\n%s\n' "$d" "$*" "$rc" "$out"; fi
  return 0
}
av() { local d=$1; shift; at "$d" env KIT_ADAPTER="$K" "$AV" "$@"; }   # av <dir> <args...>: the driver with kit $K
HAVE_PTY=0
if command -v script >/dev/null 2>&1 && script -qec 'test -t 0 && test -t 1' /dev/null </dev/null >/dev/null 2>&1; then HAVE_PTY=1; fi
inpty() {  # inpty <dir> <cmd...>: the command in <dir> with stdin and stdout a pty (script(1)); CRs dropped
  local d=$1 c; shift
  printf -v c '%q ' "$@"
  raw=$(cd "$d" && SHELL=$BASH script -qec "$c" /dev/null 2>&1 </dev/null); rc=$?
  raw=${raw//$'\r'/}
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (pty, %s) %s\n%s\n' "$d" "$*" "$out"; fi
  return 0
}
inpty_sh() {  # inpty_sh <dir> <command line>: as inpty, with the command line as given (a redirection, a pipe)
  local d=$1 c=$2
  raw=$(cd "$d" && SHELL=$BASH script -qec "$c" /dev/null 2>&1 </dev/null); rc=$?
  raw=${raw//$'\r'/}
  decolor "$raw"; out=$DC
  if (( SHOW )); then printf '\n$ (pty, %s) %s\nexit %s\n%s\n' "$d" "$c" "$rc" "$out"; fi
  return 0
}
skip_pty() { echo "# SKIP no pty: $1"; }
hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted '$2')"; fi; }
line_is() { if grep -qxF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the line: $2)"; fi; }
nmatch() { local n; n=$(grep -cE -- "$1" <<<"$2") || true; echo "${n:-0}"; }   # nmatch <ERE> <text>: matching lines
data_lines() { grep -vE '^(#|$)' <<<"$1" || true; }   # data_lines <text>: the lines that aren't comments or empty
one_summary() {  # one_summary <label>: exactly one RATCHET: line and no VERIFY <mode>: line
  eq "$1: one RATCHET: line" "$(nmatch '^RATCHET: ' "$out")" 1
  eq "$1: no VERIFY <mode>: line (finish never ran)" "$(nmatch '^VERIFY [a-z0-9-]+: ' "$out")" 0
}
rep_row() {  # rep_row <label> <report> <fixed string> <status ERE> [<count>...]: some line holding the string has the
  # status (case-insensitive) on it or in the nearest heading before it, and every count as a number of its own
  local label=$1 rep=$2 s=$3 st=$4 rows r row hd n okrow=0; shift 4
  rows=$(awk -v s="$s" '/^#/ { h = $0; next } index($0, s) { print h "\t\t" $0 }' <<<"$rep")
  while IFS= read -r r; do
    [[ -n "$r" ]] || continue
    hd=${r%%$'\t\t'*}; row=${r#*$'\t\t'}
    grep -qiE -- "$st" <<<"$row" || grep -qiE -- "$st" <<<"$hd" || continue
    for n in "$@"; do grep -qE -- "(^|[^0-9])$n([^0-9]|$)" <<<"$row" || continue 2; done
    okrow=1; break
  done <<<"$rows"
  if (( okrow )); then ok; else out=$rep; bad "$label: report.md has a row for '$s' marked /$st/ with ${*:-no counts}"; out=$LAST; fi
}
calls_of() { CALLS=$(cat "$1/.rat/calls" 2>/dev/null); OFFC=$(cat "$1/.rat/off-calls" 2>/dev/null); }
no_calls() {  # no_calls <label> <repo>: neither module was called at all
  calls_of "$2"
  if [[ -z "$CALLS$OFFC" ]]; then ok; else out="$CALLS"$'\n'"$OFFC"; bad "$1: no module call (the call logs are empty)"; out=$LAST; fi
}
counted() {  # counted <label> <repo> <ERE for the args>: the module was asked counts with matching args
  calls_of "$2"
  if grep -qE -- "^counts $3\$" <<<"$CALLS"; then ok; else out=$CALLS; bad "$1: the module was asked 'counts $3'"; out=$LAST; fi
}
no_file() { if [[ -e "$2" ]]; then out="(found $2)"$'\n'"$out"; bad "$1"; out=$LAST; else ok; fi; }  # no_file <label> <path>

# ---- Repos -----------------------------------------------------------------------------------------------------------
blput() {  # blput <repo> <path> <rows>: a baseline: a header comment, then the rows ('|' between fields)
  local f="$1/$2"
  mkdir -p "${f%/*}" || return 2
  { printf '# lint baseline (synthetic): written by agent-verify ratchet --accept; the user commits it\n'
    printf '%s\n' "${3//|/$TAB}"; } > "$f"
}
BLROWS=$'rat|lint|pkgs/a|pkgs/a/one.js|3\nrat|lint|pkgs/a|pkgs/a/two.js|2\nrat|lint|pkgs/b|pkgs/b/one.js|1\nrat|typecheck|pkgs/a|-|1'
mkrepo() {  # mkrepo <name> [<config line>...]: prints the repo's path; main holds BLROWS as the baseline
  local d="$WORK/$1" l; shift
  new_git "$d" main || return 2
  mkdir -p "$d/.kit" "$d/src" || return 2
  : > "$d/.kit/mock.conf"
  for l in "$@"; do printf '%s\n' "$l" >> "$d/.kit/mock.conf"; done
  printf '/.rat/\n' > "$d/.gitignore"
  printf 'one\n' > "$d/src/app.js"
  for l in a b c d e; do mkdir -p "$d/pkgs/$l" && printf 'keep\n' > "$d/pkgs/$l/keep.txt" || return 2; done
  blput "$d" "$BL" "$BLROWS" || return 2
  git -C "$d" add -A || return 2
  git -C "$d" commit -qm fixture || return 2
  git -C "$d" checkout -q -b feature || return 2
  printf 'two\n' > "$d/src/app.js"
  printf '%s\n' "$d"
}
rcounts() {  # rcounts <repo> <kind> <slug> <lines ('|' between fields), or "">
  local f="$1/.rat/counts-$2-$3"
  if [[ -n "$4" ]]; then printf '%s\n' "${4//|/$TAB}" > "$f"; else : > "$f"; fi
}
rcexit() { printf '%s\n' "$4" > "$1/.rat/counts-exit-$2-$3"; }   # rcexit <repo> <kind> <slug> <exit>
answers() {  # answers <repo> <pkgs/a one.js count>: the standard answers. Packages e, ./pkgs/b/, a, c (unsorted);
  # lint a: two.js 1 and one.js <n>; typecheck a: "-" 1; lint b: one.js 1; c and e can't count lint (exit 3); every
  # other count is empty
  local r=$1
  rm -rf "$r/.rat" && mkdir -p "$r/.rat" || return 2
  printf 'pkgs/e\te\n./pkgs/b/\tb\npkgs/a\ta\npkgs/c\tc\n' > "$r/.rat/packages"
  rcounts "$r" lint pkgs_a "pkgs/a/two.js|1"$'\n'"pkgs/a/one.js|$2"
  rcounts "$r" typecheck pkgs_a '-|1'
  rcounts "$r" lint pkgs_b 'pkgs/b/one.js|1'
  rcounts "$r" typecheck pkgs_b ''
  rcounts "$r" typecheck pkgs_c ''
  rcounts "$r" typecheck pkgs_e ''
}
cur_rows() {  # cur_rows <pkgs/a one.js count>: the sorted rows answers gives
  printf '%s\n' "rat${TAB}lint${TAB}pkgs/a${TAB}pkgs/a/one.js${TAB}$1" "rat${TAB}lint${TAB}pkgs/a${TAB}pkgs/a/two.js${TAB}1" \
    "rat${TAB}lint${TAB}pkgs/b${TAB}pkgs/b/one.js${TAB}1" "rat${TAB}typecheck${TAB}pkgs/a${TAB}-${TAB}1"
}
ROWRE=$'^[^\t]+\t(lint|typecheck)\t[^\t]+\t[^\t]+\t[1-9][0-9]*$'

# =================================================================================================================
# R15: --help names the mode and is still exactly the header; ratchet takes no argument
K=$KW
at "$WORK/out" "$AV" --help
code "R15: captured --help exits 0" 0
eq "R15: captured --help is exactly sed -n 3,20p of bin/agent-verify" "$raw" "$(sed -n 3,20p "$AV")"
has "R15: --help names 'ratchet [--accept]'" 'ratchet \[--accept\]'
R=$(mkrepo noarg) || exit 2
answers "$R" 3 || exit 2
av "$R" ratchet x
code "R15: agent-verify ratchet x exits 2" 2
hasf "R15: agent-verify ratchet x says it takes no argument" 'ratchet takes no argument'

# =================================================================================================================
# R10: --accept refused for an agent or a non-terminal: exit 2 before any module call, nothing written
R=$(mkrepo refuse) || exit 2
answers "$R" 2 || exit 2
committed=$(git -C "$R" show "HEAD:$BL")
refused() {  # refused <label>: exit 2, no module call, nothing written
  code "$1: exit 2" 2
  no_calls "$1" "$R"
  no_file "$1: writes nothing (no .agent/)" "$R/.agent"
  local st
  st=$(git -C "$R" status --porcelain --untracked-files=all)
  eq "$1: the tree holds only the case's own edit" "$st" " M src/app.js"
  eq "$1: the baseline is unchanged" "$(cat "$R/$BL")" "$committed"
}
at "$R" env CLAUDECODE=1 KIT_ADAPTER="$K" "$AV" ratchet --accept
refused "R10: --accept with CLAUDECODE=1, no terminal"
at "$R" env -u CLAUDECODE KIT_ADAPTER="$K" "$AV" ratchet --accept
refused "R10: --accept with CLAUDECODE unset, stdin /dev/null and stdout a pipe"
if (( HAVE_PTY )); then
  inpty "$R" env CLAUDECODE=1 KIT_ADAPTER="$K" "$AV" ratchet --accept
  refused "R10: --accept with CLAUDECODE=1 on a terminal"
  acc=""
  printf -v acc '%q ' env -u CLAUDECODE KIT_ADAPTER="$K" "$AV" ratchet --accept
  inpty_sh "$R" "$acc </dev/null"
  refused "R10: --accept on a terminal with stdin /dev/null"
  inpty_sh "$R" "$acc | cat; exit \${PIPESTATUS[0]}"
  refused "R10: --accept on a terminal with stdout a pipe"
else
  skip_pty "R10: each refusal alone (CLAUDECODE=1, stdin /dev/null, stdout a pipe) on a terminal"
fi

# =================================================================================================================
# R9: one row above the merge-base's baseline: exit 1; the files, the report and the one summary line
R=$(mkrepo above) || exit 2
answers "$R" 4 || exit 2
blput "$R" "$BL" 'rat|lint|pkgs/a|pkgs/a/one.js|9'   # raised in the working tree: never what ratchet compares with
at "$R" env CLAUDECODE=1 KIT_ADAPTER="$K" "$AV" ratchet
code "R9 above: exit 1 (one row above the baseline)" 1
line_is "R9 above: the summary line" \
  'RATCHET: 4 rows, 1 above the baseline, 1 below, 2 packages not counted. Report: .agent/ratchet/report.md'
one_summary "R9 above"
cur=$(cat "$R/.agent/ratchet/current.tsv" 2>/dev/null) || { out=""; bad "R9 above: .agent/ratchet/current.tsv exists"; }
d=$(data_lines "$cur")
eq "R9 above: every current.tsv row is in the baseline format" "$(nmatch "$ROWRE" "$d")" "$(nmatch . "$d")"
eq "R9 above: current.tsv holds the current counts, sorted, dirs in key form" "$d" "$(cur_rows 4)"
rep=$(cat "$R/.agent/ratchet/report.md" 2>/dev/null) || { out=""; bad "R9 above: .agent/ratchet/report.md exists"; }
rep_row "R9 above" "$rep" 'pkgs/a/one.js' 'above' 3 4
rep_row "R9 above" "$rep" 'pkgs/a/two.js' 'below' 2 1
rep_row "R9 above" "$rep" 'pkgs/c' "can.t count"
rep_row "R9 above" "$rep" 'pkgs/e' "can.t count"
calls_of "$R"
for k in lint typecheck; do
  counted "R9: every package counted ($k pkgs/a)" "$R" "$k pkgs/a"
  counted "R9: every package counted ($k ./pkgs/b/)" "$R" "$k (\\./)?pkgs/b/?"
  counted "R9: every package counted ($k pkgs/c)" "$R" "$k pkgs/c"
  counted "R9: every package counted ($k pkgs/e)" "$R" "$k pkgs/e"
done
if grep -qx 'packages' <<<"$CALLS"; then ok; else out=$CALLS; bad "R9: the module was asked for its packages"; out=$LAST; fi
modes=$(cat "$R/.rat/modes" 2>/dev/null)
eq "R9: every counts call had AV_MODE=ratchet" "$(nmatch ' counts$' "$modes")" "$(nmatch '^ratchet counts$' "$modes")"
if grep -qE '^(packages|counts)' <<<"$OFFC"; then out=$OFFC; bad "R9: a module that doesn't apply is never asked for packages or counts"; out=$LAST; else ok; fi

# R9: nothing above: exit 0, and no stamp
answers "$R" 3 || exit 2
av "$R" ratchet
code "R9 none above: exit 0" 0
line_is "R9 none above: the summary line" \
  'RATCHET: 4 rows, 0 above the baseline, 1 below, 2 packages not counted. Report: .agent/ratchet/report.md'
one_summary "R9 none above"
no_file "R9 none above: no verify stamp" "$R/.agent/verify-stamp"
d=$(data_lines "$(cat "$R/.agent/ratchet/current.tsv" 2>/dev/null)")
eq "R9 none above: current.tsv is rewritten" "$d" "$(cur_rows 3)"

# R9: a new file (no baseline row) is a "new" row in the report
answers "$R" 3 || exit 2
rcounts "$R" lint pkgs_b $'pkgs/b/two.js|2\npkgs/b/one.js|1'
av "$R" ratchet
has "R9 new: the summary counts five rows" '^RATCHET: 5 rows, '
rep=$(cat "$R/.agent/ratchet/report.md" 2>/dev/null)
rep_row "R9 new" "$rep" 'pkgs/b/two.js' '(^|[^a-z])new([^a-z]|$)' 2
d=$(data_lines "$(cat "$R/.agent/ratchet/current.tsv" 2>/dev/null)")
if grep -qxF "rat${TAB}lint${TAB}pkgs/b${TAB}pkgs/b/two.js${TAB}2" <<<"$d"; then ok; else out=$d; bad "R9 new: current.tsv holds the new row"; out=$LAST; fi

# R9 (Needs attention 10): a counts call that fails is reported, counted as not counted, and exits 1
answers "$R" 3 || exit 2
printf 'pkgs/d\td\n' >> "$R/.rat/packages"
rcounts "$R" lint pkgs_d ''; rcexit "$R" lint pkgs_d 2; rcounts "$R" typecheck pkgs_d ''
av "$R" ratchet
code "R9 failed call: exit 1" 1
line_is "R9 failed call: the summary line counts it as not counted" \
  'RATCHET: 4 rows, 0 above the baseline, 1 below, 3 packages not counted. Report: .agent/ratchet/report.md'
rep=$(cat "$R/.agent/ratchet/report.md" 2>/dev/null)
if grep -qF 'failed: rat lint pkgs/d, exit 2' <<<"$rep"; then ok; else out=$rep; bad "R9 failed call: the report has 'failed: rat lint pkgs/d, exit 2'"; out=$LAST; fi

# =================================================================================================================
# R10: --accept under a pty with CLAUDECODE unset
if (( HAVE_PTY )); then
  R=$(mkrepo accept) || exit 2
  answers "$R" 2 || exit 2
  inpty "$R" env -u CLAUDECODE KIT_ADAPTER="$K" "$AV" ratchet --accept
  code "R10 accept: exit 0 (nothing above; two packages can't count, which doesn't stop it)" 0
  has "R10 accept: a note names the baseline" 'lint-baseline\.tsv'
  has "R10 accept: the note says to commit it" '[Cc]ommit'
  b=$(cat "$R/$BL" 2>/dev/null)
  first=${b%%$'\n'*}
  if [[ "$first" == '#'* ]]; then ok; else out=$b; bad "R10 accept: the baseline starts with its header comment"; out=$LAST; fi
  hc=$(grep -E '^#' <<<"$b" || true)
  if grep -qF 'agent-verify ratchet --accept' <<<"$hc"; then ok; else out=$b; bad "R10 accept: the header says agent-verify ratchet --accept wrote it"; out=$LAST; fi
  if grep -qiF 'commit' <<<"$hc"; then ok; else out=$b; bad "R10 accept: the header says the user commits it"; out=$LAST; fi
  eq "R10 accept: the baseline's rows are the current counts, sorted" "$(data_lines "$b")" "$(cur_rows 2)"
  eq "R10 accept: the baseline's rows equal current.tsv's" "$(data_lines "$b")" \
    "$(data_lines "$(cat "$R/.agent/ratchet/current.tsv" 2>/dev/null)")"
  st=$(git -C "$R" status --porcelain --untracked-files=all)
  eq "R10 accept: written in the working tree, not committed" "$st" " M $BL"$'\n'" M src/app.js"

  # a failed counts call blocks --accept
  R=$(mkrepo accept-failed) || exit 2
  answers "$R" 2 || exit 2
  printf 'pkgs/d\td\n' >> "$R/.rat/packages"
  rcounts "$R" lint pkgs_d ''; rcexit "$R" lint pkgs_d 2; rcounts "$R" typecheck pkgs_d ''
  committed=$(git -C "$R" show "HEAD:$BL")
  inpty "$R" env -u CLAUDECODE KIT_ADAPTER="$K" "$AV" ratchet --accept
  code "R10 accept, a failed call: exit 1" 1
  eq "R10 accept, a failed call: the baseline is unchanged" "$(cat "$R/$BL")" "$committed"
  st=$(git -C "$R" status --porcelain --untracked-files=all)
  eq "R10 accept, a failed call: the tree holds only the case's own edit" "$st" " M src/app.js"

  # the baseline's directory is missing
  K=$KCFG
  R=$(mkrepo accept-nodir) || exit 2
  answers "$R" 2 || exit 2
  inpty "$R" env -u CLAUDECODE KIT_ADAPTER="$K" "$AV" ratchet --accept
  if [[ "$rc" != 0 ]]; then ok; else bad "R10 accept, no cfg/: refused (non-zero exit)"; fi
  has "R10 accept, no cfg/: the refusal names the directory" '(^|[^A-Za-z0-9_-])cfg(/|[^A-Za-z0-9_-]|$)'
  no_file "R10 accept, no cfg/: the directory isn't made" "$R/cfg"
  K=$KW
else
  skip_pty "R10: --accept writing the baseline, blocked by a failed call, and refused with no directory"
fi

# =================================================================================================================
# R14: the workspace mock, two repos, each counted against its own merge-base's baseline; ALL=1
wsrepo() {  # wsrepo <repo> <count> <changed 0|1>: on dev, .gitignore /.demo/ and the baseline (both kinds, src/app.js
  # <count>) committed; .demo/ answers detect and packages; then branch feature/x, with src/app.js changed when 1
  local r=$1
  mkdir -p "$r/src" "$r/.demo" || return 2
  git init -q -b dev "$r" || return 2
  printf 'export const app = 1;\n' > "$r/src/app.js"
  printf '/.demo/\n' > "$r/.gitignore"
  : > "$r/.demo/detect"
  printf '.\tthe whole repo\n' > "$r/.demo/packages"
  blput "$r" "$WBL" "stack-demo|lint|.|src/app.js|$2"$'\n'"stack-demo|typecheck|.|src/app.js|$2" || return 2
  git -C "$r" add -A && git -C "$r" commit -qm base || return 2
  git -C "$r" checkout -q -b feature/x || return 2
  if [[ "$3" == 1 ]]; then
    printf 'export const app = 2;\n' > "$r/src/app.js"
    git -C "$r" commit -qam change || return 2
  fi
}
wscount() { printf 'src/app.js\t%s\n' "$2" > "$1/.demo/counts"; }   # wscount <repo> <n>
ws_report() {  # ws_report: WREP is the report the RATCHET: line names (relative to the workspace root)
  local p
  p=$(grep -E '^RATCHET: ' <<<"$out" | head -n1); p=${p##*Report: }
  [[ "$p" == /* ]] || p="$WS/$p"
  WREP=$(cat "$p" 2>/dev/null)
}
K=$(mkwskit ws) || exit 2
WS=$WORK/ws
mkdir -p "$WS/.wskit" "$WS/src" && printf 'BASE_BRANCH=dev\n' > "$WS/.wskit/kit.conf" || exit 2
wsrepo "$WS/src/pkga" 2 1 || exit 2
wsrepo "$WS/src/pkgb" 5 0 || exit 2   # no changes on its branch: ratchet still counts it
wscount "$WS/src/pkga" 2; wscount "$WS/src/pkgb" 5
rm -f "$WORK/ws-calls.log"
av "$WS" ratchet
code "R14: every count at its own repo's baseline: exit 0" 0
has "R14: one summary line over both repos" \
  '^RATCHET: 4 rows, 0 above the baseline, 0 below, 0 packages not counted\. Report: .+$'
one_summary "R14"
wl=$(cat "$WORK/ws-calls.log" 2>/dev/null)
for p in pkga pkgb; do
  for k in lint typecheck; do
    if grep -qE "^$WS/src/$p${TAB}ratchet${TAB}counts $k \\.?/?\$" <<<"$wl"; then ok
    else out=$wl; bad "R14 (ALL=1): $p was asked 'counts $k .' with AV_ROOT its repo and AV_MODE=ratchet"; out=$LAST; fi
  done
done
ws_report
for p in pkga pkgb; do
  if grep -qF "src/$p" <<<"$WREP"; then ok; else out=$WREP; bad "R14: the report names src/$p"; out=$LAST; fi
done
wscount "$WS/src/pkga" 3
av "$WS" ratchet
code "R14: pkga above its own baseline: exit 1" 1
has "R14: pkga's two rows above, pkgb's at its own" \
  '^RATCHET: 4 rows, 2 above the baseline, 0 below, 0 packages not counted\. Report: .+$'

if (( HAVE_PTY )); then
  wscount "$WS/src/pkga" 1
  inpty "$WS" env -u CLAUDECODE KIT_ADAPTER="$K" "$AV" ratchet --accept
  code "R14 accept: exit 0" 0
  for p in pkga:1 pkgb:5; do
    n=${p#*:}; p=${p%%:*}
    b=$(cat "$WS/src/$p/$WBL" 2>/dev/null)
    first=${b%%$'\n'*}
    if [[ "$first" == '#'* ]]; then ok; else out=$b; bad "R14 accept: $p's baseline starts with its header comment"; out=$LAST; fi
    eq "R14 accept: $p's own .wskit/lint-baseline.tsv holds its rows" "$(data_lines "$b")" \
      "stack-demo${TAB}lint${TAB}.${TAB}src/app.js${TAB}$n"$'\n'"stack-demo${TAB}typecheck${TAB}.${TAB}src/app.js${TAB}$n"
  done
  no_file "R14 accept: no baseline at the workspace root" "$WS/$WBL"
else
  skip_pty "R14: --accept writing each repo's .wskit/lint-baseline.tsv"
fi

# =================================================================================================================
# R11: a kit mode named ratchet FAILs health, and agent-verify ratchet runs the core's mode, never the script
KCTL=$(mkwskit ctl) || exit 2
KRAT=$(mkwskit kmrat 'VERIFY_KIT_MODES=ratchet|@KIT@/kit/mode-baseline.sh') || exit 2
at "$WORK/out" env KIT_ADAPTER="$KCTL" "$KI" health
if grep -qE '^FAIL .*VERIFY_KIT_MODES' <<<"$out"; then bad "R11 control: the kit without the item has no VERIFY_KIT_MODES FAIL"; else ok; fi
at "$WORK/out" env KIT_ADAPTER="$KRAT" "$KI" health
code "R11: health exits 1" 1
f=$(grep -E '^FAIL .*VERIFY_KIT_MODES' <<<"$out" || true)
if grep -qE '(^|[^A-Za-z0-9_-])ratchet([^A-Za-z0-9_-]|$)' <<<"$f" && grep -qF 'core mode' <<<"$f"; then ok
else bad "R11: a FAIL line names VERIFY_KIT_MODES, ratchet and 'core mode'"; fi
K=$KRAT
rm -f "$MARK"
wscount "$WS/src/pkga" 2; wscount "$WS/src/pkgb" 5
at "$WS" env KIT_ADAPTER="$K" MOCK_MODE_MARK="$MARK" MOCK_MODE_EXIT=7 "$AV" ratchet
if [[ -e "$MARK" ]]; then bad "R11: the kit's script never runs for agent-verify ratchet (\$MOCK_MODE_MARK absent)"; else ok; fi
if [[ "$rc" != 7 ]]; then ok; else bad "R11: agent-verify ratchet's exit isn't the script's (7)"; fi
has "R11: agent-verify ratchet prints the core's summary line" '^RATCHET: '
if grep -qE '^(arg|env): ' <<<"$out"; then bad "R11: no output from the kit's script"; else ok; fi

cd "$WORK" || exit 2
finish
