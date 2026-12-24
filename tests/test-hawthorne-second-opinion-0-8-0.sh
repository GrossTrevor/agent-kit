#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2015  # "A && ok || bad": ok and bad never fail
# shellcheck disable=SC2016  # single quotes hold literal scripts and markdown
# core-0-8-0-review T10 (tasks.md T9; R7, R8; design §7 with plan.md Needs attention 2): `hawthorne dry-run` checks each
# non-empty second-opinion command (SECOND_OPINION_CMD, SECOND_OPINION_ASK_CMD), with <base> filled as the run's base,
# <repo> as . and <prompt> as x, against what a run never does (hw_forbidden), and shows a refused one as a REFUSED row.
# On scratch copies of both mocks (the web mock, one repo on trunk; the workspace mock, repos under src/ on trunk), each
# with a scratch run made as tests/test-contract-fold.sh makes one (a stub verify, a fixed clock, a throwaway HOME with
# the sandbox on, preflight then init for a two-task spec), and scratch kits written from inside this script (the web
# mock's three SECOND_OPINION_ lines are replaced, never appended to):
# - Refused (both keys set to a form that starts another session of the CLI with -p):
#   - one REFUSED row for each key, in the table, before the blank line:
#     `<command>  REFUSED  a run never does this: <why> (the reviewer's second opinion, <KEY>)`;
#   - "refused or denied" counts both; the NOT RUN sentence, after the summary line, names SECOND_OPINION_NAME
#     (configured on web, the default Codex on the workspace);
#   - dry-run.tsv has a `<cmd>\trefused\t<why>\t<KEY>` row for each;
#   - with the rows, the sentence and the count taken out, stdout, stderr, dry-run.tsv and the exit equal the control's.
# - Only SECOND_OPINION_ASK_CMD refused: one row, naming it; the count goes up by one.
# - The placeholders are filled before the check: a kit forbidden entry that matches only the filled commands
#   (`--base trunk .`, `ask x`) refuses both.
# - Not refused (R8), byte-identical to the control, run against run: the defaults; a non-forbidden other command with
#   quotes (`other-tool ask "<prompt>"`, which hw_rule_problem's `"` check would refuse); both commands empty.
# - Nothing loosened: `hawthorne overlay` after a refused dry run writes the same overlay as after the default one, with
#   no rule for either command, and `hawthorne lint-overlay` passes it. The dry run never runs a second opinion.
# The control is a scratch core copy (bin, lib, hooks, templates, rules, VERSION) whose overlay.sh has
# `hw_dry_run_second_opinion() { return 0; }` appended. The implementer puts the whole new loop in that function, which
# cmd_dry_run calls directly (not in a subshell), so that with it a no-op every byte the change adds (rows, tsv rows,
# the count and the sentence) is gone. This test checks that the function exists, that cmd_dry_run calls it, and that
# the control on a refused kit prints exactly what it prints on the default kit.
# Synthetic data only. Scratch branches: trunk. SHOW=1 prints each dry run's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MOCK_CALL_LOG USER_LABEL CHECK_WORKSPACE_REPOS KIT_STATUS_NOW
unset RUN_FOLD_FIXUPS
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-info" KST="$CORE/bin/kit-status"
SLUG=so-demo
# The CLI's name, from pieces, so no command line that runs this test holds it.
CLI="clau""de"
TAIL_CMD="(the reviewer's second opinion, SECOND_OPINION_CMD)"
TAIL_ASK="(the reviewer's second opinion, SECOND_OPINION_ASK_CMD)"
NEVER='a run never does this: '
SESSION='starting another Claude session'

# ---- Stubs first on PATH: the CLI, codex and the scanners log a call and do nothing; the two kits' verify commands pass
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub" CALLS="$WORK/calls.log"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/out"
: > "$STUB_LOG"; : > "$CALLS"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/$CLI" || exit 2
for t in codex semgrep gitleaks bwrap; do
  printf '%s\n' '#!/usr/bin/env bash' "printf '%s %s\\n' $t \"\$*\" >> \"\$CALLS\"" 'exit 1' > "$WORK/bin/$t"
done
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
chmod +x "$WORK/bin/$CLI" "$WORK/bin/codex" "$WORK/bin/semgrep" "$WORK/bin/gitleaks" "$WORK/bin/bwrap" \
  "$WORK/bin/mock-verify" "$WORK/bin/ws-verify" || exit 2
# One ask rule, one allow rule and the sandbox on, as in test-contract-fold.sh: every outcome shows, and overlay works.
printf '%s\n' '{"permissions": {"ask": ["Bash(git commit *)"], "allow": ["Bash(kit-status decision list *)"]},' \
  ' "sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text '$2')"; else ok; fi; }
same() {  # same <label> <got file> <wanted file>
  if cmp -s "$2" "$3"; then ok; else out=$(diff "$3" "$2" | head -n 30); bad "$1"; fi
}

# ---- The control: a scratch core copy whose second-opinion loop is a no-op ------------------------------------------
CTL="$WORK/ctl"
mkdir -p "$CTL" || exit 2
for d in bin lib hooks templates rules VERSION; do
  if [[ -e "$CORE/$d" ]]; then cp -R "$CORE/$d" "$CTL/" || exit 2; fi
done
printf '\n%s\n' 'hw_dry_run_second_opinion() { return 0; }  # test-hawthorne-second-opinion-0-8-0: the control' >> "$CTL/lib/hawthorne/overlay.sh"
HWC="$CTL/bin/hawthorne"
# The hook the control relies on: overlay.sh defines hw_dry_run_second_opinion, and cmd_dry_run calls it.
out=$(grep -cE '^hw_dry_run_second_opinion\(\)' "$CORE/lib/hawthorne/overlay.sh")
eq "the hook: lib/hawthorne/overlay.sh defines hw_dry_run_second_opinion() once" "$out" 1
out=$(awk '/^cmd_dry_run\(\)/ { on = 1 } on { print } on && /^}/ { exit }' "$CORE/lib/hawthorne/overlay.sh")
has "the hook: cmd_dry_run calls hw_dry_run_second_opinion as a command of its own, not in a subshell" \
  '(^[[:space:]]*|;[[:space:]]*|&&[[:space:]]*)hw_dry_run_second_opinion([[:space:]]|;|$)'

# ---- The scratch kits ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> [<line>...]: a copy of the mock's kit, its SECOND_OPINION_ lines replaced; prints its adapter.conf
  local d="$WORK/kits/$1" m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || { echo "Bail out! can't copy the $m mock" >&2; exit 2; }
  if (( $# )); then
    sed -i -E '/^SECOND_OPINION_(NAME|CMD|ASK_CMD)=/d' "$d/kit/adapter.conf"
    printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  fi
  printf '%s\n' "$d/kit/adapter.conf"
}
kget() {  # kget <adapter> <KEY>: kit-info get, in $out
  out=$(cd "$WORK" && KIT_ADAPTER="$1" "$KS" get "$2" 2>&1)
}

# ---- The scratch run --------------------------------------------------------------------------------------------------
NOW=1893456000
hwr() {  # hwr <hawthorne> <adapter> <args...>: from $P, stdout and stderr in $out, the exit in $rc
  local h=$1 a=$2; shift 2
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW="$NOW" "$h" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
dry() {  # dry <hawthorne> <adapter> <tag>: a dry run from $P at a fixed clock; <tag>.out, .err, .rc and .tsv in $WORK/out
  local h=$1 a=$2 t="$WORK/out/$3" r
  rm -f "$P/.agent/hawthorne/dry-run.tsv"
  (cd "$P" && env KIT_ADAPTER="$a" HAWTHORNE_NOW=1893500000 "$h" dry-run > "$t.out" 2> "$t.err"); r=$?
  printf '%s\n' "$r" > "$t.rc"
  if [[ -f "$P/.agent/hawthorne/dry-run.tsv" ]]; then cp "$P/.agent/hawthorne/dry-run.tsv" "$t.tsv"; else : > "$t.tsv"; fi
  if (( SHOW )); then printf '\n$ hawthorne dry-run (%s, %s)\n' "$3" "$h"; cat "$t.out" "$t.err"; echo "exit $r"; fi
}
spec_files() {  # spec_files <specs dir> <verify of T1> <verify of T2>: requirements and a two-task plan, on disk
  mkdir -p "$1/$SLUG"
  printf '# %s\n\nSomething small.\n' "$SLUG" > "$1/$SLUG/requirements.md"
  printf '# Plan\n\n## Tasks\n### T1\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n### T2\n- `goal`: succeeds normally\n- `verify`: `%s`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | succeeds normally |\n| T2 | S | T1 | - | succeeds normally |\n' "$2" "$3" > "$1/$SLUG/plan.md"
}
approve() {  # init, sync and approve the spec in $P
  (cd "$P" && KIT_ADAPTER="$A" "$KST" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KST" sync "$SLUG" >/dev/null 2>&1 \
    && KIT_ADAPTER="$A" "$KST" set "$SLUG" phase approved >/dev/null 2>&1) \
    || { out="kit-status init/sync/set $SLUG in $P"; bad "fixture: the $SLUG spec is set up and approved ($P)"; }
}
place() {  # place <mock> <adapter>: a scratch checkout of that mock with an approved two-task spec and a run; sets P, A
  local m=$1 r; A=$2
  if [[ "$m" == web ]]; then
    P="$WORK/$m/webapp"; new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
    printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
    git -C "$P" add -A; git -C "$P" commit -qm kit
    spec_files "$P/docs/specs" 'mock-verify fast' 'mock-verify fast && make check-demo'; approve
    git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
  else
    P="$WORK/$m/root"; mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
    if git -C "$P" rev-parse --show-toplevel >/dev/null 2>&1; then echo "Bail out! $P is inside a git repo on this machine"; exit 2; fi
    spec_files "$P/specs" 'ws-verify quick' 'ws-verify quick && make -C src/pkga check'; approve
  fi
  hwr "$HW" "$A" preflight "$SLUG"
  code "fixture ($m): preflight passes" 0
  hwr "$HW" "$A" init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"
  code "fixture ($m): init makes the run" 0
  local run; run=$(cat "$P/.agent/hawthorne/current" 2>/dev/null)
  if [[ -n "$run" && -f "$P/.agent/hawthorne/run-$run.json" ]]; then ok; else out=$(ls -la "$P/.agent/hawthorne" 2>&1); bad "fixture ($m): the run file exists"; fi
  out=$(jq -r '.base' "$P/.agent/hawthorne/run-$run.json" 2>&1)
  eq "fixture ($m): the run's base is trunk" "$out" trunk
}

# ---- Reading a dry run ------------------------------------------------------------------------------------------------
n_refused() { sed -nE 's/.*refused or denied: ([0-9]+).*/\1/p' "$1"; }
so_rows() {  # so_rows <out file> <tail>: the rows ending in that tail
  awk -v t="$2" 'length($0) >= length(t) && substr($0, length($0) - length(t) + 1) == t' "$1"
}
tsv_rows() {  # tsv_rows <tsv> <KEY>: the refused rows naming that key
  awk -F'\t' -v k="$2" '$2 == "refused" && $4 == k' "$1"
}
strip() {  # strip <out file> <n added> <name>: the dry run without the second-opinion rows and sentence, the count put back
  local n; n=$(n_refused "$1"); n=$(( ${n:-0} - $2 ))
  awk -v a="$TAIL_CMD" -v b="$TAIL_ASK" -v s="The reviewer writes \"$3 second opinion: NOT RUN\" for a refused second opinion." -v n="$n" '
    function ends(x, t) { return length(x) >= length(t) && substr(x, length(x) - length(t) + 1) == t }
    ends($0, a) || ends($0, b) || $0 == s { next }
    /^A task that needs a refused or denied command parks/ { next }
    /refused or denied: [0-9]+/ { sub(/refused or denied: [0-9]+/, "refused or denied: " n) }
    { print }' "$1"
}
NOT_RUN() { printf 'The reviewer writes "%s second opinion: NOT RUN" for a refused second opinion.' "$1"; }

# =====================================================================================================================
# Each mock
# =====================================================================================================================
for m in web workspace; do
  # The web mock's name is configured; the workspace mock's is the default.
  if [[ "$m" == web ]]; then NAME=Sibyl; PRE=("SECOND_OPINION_NAME=$NAME"); else NAME=Codex; PRE=(); fi
  ref_cmd="$CLI -p \"review the changes since <base> in <repo>\""
  ref_ask="$CLI -p \"<prompt>\""
  KD=$(mkkit "$m-def" "$m")
  KR=$(mkkit "$m-ref" "$m" "${PRE[@]}" "SECOND_OPINION_CMD=$ref_cmd" "SECOND_OPINION_ASK_CMD=$ref_ask")
  K1=$(mkkit "$m-one" "$m" "${PRE[@]}" 'SECOND_OPINION_CMD=codex review --base <base>' "SECOND_OPINION_ASK_CMD=$ref_ask")
  KO=$(mkkit "$m-oth" "$m" "${PRE[@]}" 'SECOND_OPINION_CMD=other-tool review --base <base> <repo>' \
    'SECOND_OPINION_ASK_CMD=other-tool ask "<prompt>"')
  KE=$(mkkit "$m-emp" "$m" "${PRE[@]}" 'SECOND_OPINION_CMD=' 'SECOND_OPINION_ASK_CMD=')
  KF=$(mkkit "$m-fil" "$m" "${PRE[@]}" 'SECOND_OPINION_CMD=other-tool review --base <base> <repo>' \
    'SECOND_OPINION_ASK_CMD=other-tool ask <prompt>' \
    'OVERLAY_FORBIDDEN=reviewing the test base|re:other-tool review --base trunk \.$' \
    'OVERLAY_FORBIDDEN=asking the test prompt|re:other-tool ask x$')

  # ---- The kits read as meant, one line per key ----------------------------------------------------------------------
  for k in "$KR" "$K1" "$KO" "$KE" "$KF"; do
    kn=${k#"$WORK"/kits/}; kn=${kn%%/*}
    for key in SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD; do
      out=$(grep -c "^$key=" "$k"); eq "fixture ($kn): one $key line" "$out" 1
    done
  done
  kget "$KD" SECOND_OPINION_CMD; eq "fixture ($m-def): the default SECOND_OPINION_CMD" "$out" 'codex review --base <base>'
  kget "$KD" SECOND_OPINION_ASK_CMD; eq "fixture ($m-def): the default SECOND_OPINION_ASK_CMD" "$out" 'codex exec --skip-git-repo-check "<prompt>"'
  kget "$KR" SECOND_OPINION_CMD; eq "fixture ($m-ref): SECOND_OPINION_CMD" "$out" "$ref_cmd"
  kget "$KR" SECOND_OPINION_ASK_CMD; eq "fixture ($m-ref): SECOND_OPINION_ASK_CMD" "$out" "$ref_ask"
  kget "$KR" SECOND_OPINION_NAME; eq "fixture ($m-ref): SECOND_OPINION_NAME" "$out" "$NAME"
  kget "$KO" SECOND_OPINION_ASK_CMD; eq "fixture ($m-oth): SECOND_OPINION_ASK_CMD keeps its quotes" "$out" 'other-tool ask "<prompt>"'
  kget "$KE" SECOND_OPINION_CMD; eq "fixture ($m-emp): SECOND_OPINION_CMD is empty" "$out" ''
  kget "$KE" SECOND_OPINION_ASK_CMD; eq "fixture ($m-emp): SECOND_OPINION_ASK_CMD is empty" "$out" ''

  place "$m" "$KD"
  : > "$STUB_LOG"; : > "$CALLS"

  # ---- Every dry run, with the core and with the control ------------------------------------------------------------
  for v in def ref one oth emp fil; do
    case "$v" in def) k=$KD ;; ref) k=$KR ;; one) k=$K1 ;; oth) k=$KO ;; emp) k=$KE ;; fil) k=$KF ;; esac
    dry "$HW" "$k" "$m-$v"
    dry "$HWC" "$k" "$m-$v-ctl"
    eq "($m, $v): the dry run exits 0" "$(cat "$WORK/out/$m-$v.rc")" 0
  done
  out=$(cat "$STUB_LOG" "$CALLS")
  eq "($m): no dry run ran a second opinion, the CLI or a scanner" "$out" ""

  # ---- The control is meaningful: on a refused kit it prints what it prints on the default kit -----------------------
  same "control ($m): its dry run on the refused kit equals its dry run on the default kit (stdout)" "$WORK/out/$m-ref-ctl.out" "$WORK/out/$m-def-ctl.out"
  same "control ($m): and dry-run.tsv" "$WORK/out/$m-ref-ctl.tsv" "$WORK/out/$m-def-ctl.tsv"
  out=$(cat "$WORK/out/$m-ref-ctl.out")
  hasntF "control ($m): no second-opinion row" "(the reviewer's second opinion,"
  hasntF "control ($m): no NOT RUN sentence" "second opinion: NOT RUN"

  # ---- R8: not refused, byte-identical to the control ----------------------------------------------------------------
  for v in def oth emp; do
    for x in out err tsv rc; do
      same "R8 ($m, $v): the dry run's $x equals the control's, byte for byte" "$WORK/out/$m-$v.$x" "$WORK/out/$m-$v-ctl.$x"
    done
    out=$(cat "$WORK/out/$m-$v.out" "$WORK/out/$m-$v.tsv")
    hasntF "R8 ($m, $v): no second-opinion row" "second opinion"
    hasntF "R8 ($m, $v): no shell-syntax refusal (hw_rule_problem isn't asked)" "shell syntax doesn't belong in a rule"
  done

  # ---- R7: both refused -------------------------------------------------------------------------------------------------
  f="$WORK/out/$m-ref.out"; t="$WORK/out/$m-ref.tsv"
  for key in SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD; do
    tail=$TAIL_CMD; [[ "$key" == SECOND_OPINION_ASK_CMD ]] && tail=$TAIL_ASK
    out=$(so_rows "$f" "$tail")
    eq "R7 ($m): one row ending '$tail'" "$(grep -c . <<<"$out")" 1
    has "R7 ($m): $key's row is the command, REFUSED, and why a run never does it" "^$CLI -p .* +REFUSED +${NEVER}${SESSION}"
    out=$(tsv_rows "$t" "$key")
    eq "R7 ($m): dry-run.tsv has one refused row naming $key" "$(grep -c . <<<"$out")" 1
    has "R7 ($m): its command is the second opinion's" "^$CLI -p "
    out=$(cut -f3 <<<"$out"); hasF "R7 ($m): its reason is hw_forbidden's" "$SESSION"
  done
  # The rows are in the table: after the header, before the first blank line.
  out=$(awk -v a="$TAIL_CMD" -v b="$TAIL_ASK" '
    function ends(x, t) { return length(x) >= length(t) && substr(x, length(x) - length(t) + 1) == t }
    NR == 1 { next } /^$/ { exit } ends($0, a) || ends($0, b) { n++ } END { print n + 0 }' "$f")
  eq "R7 ($m): both rows are in the table, before the blank line" "$out" 2
  eq "R7 ($m): refused or denied counts both" "$(n_refused "$f")" "$(( $(n_refused "$WORK/out/$m-ref-ctl.out") + 2 ))"
  out=$(cat "$f")
  s=$(NOT_RUN "$NAME")
  eq "R7 ($m): the NOT RUN sentence names $NAME, once" "$(grep -cxF -- "$s" <<<"$out")" 1
  out=$(awk -v s="$s" '/refused or denied: / { sum = NR } $0 == s { at = NR } /^Then: hawthorne overlay$/ { th = NR }
    END { print (sum && at > sum && (!th || at < th)) ? "after" : "elsewhere" }' "$f")
  eq "R7 ($m): the sentence comes after the summary line" "$out" after
  strip "$f" 2 "$NAME" > "$WORK/out/$m-ref.rest"; strip "$WORK/out/$m-ref-ctl.out" 0 "$NAME" > "$WORK/out/$m-ref-ctl.rest"
  same "R7 ($m): without the two rows, the sentence and the count, stdout is the control's" "$WORK/out/$m-ref.rest" "$WORK/out/$m-ref-ctl.rest"
  awk -F'\t' '!($2 == "refused" && ($4 == "SECOND_OPINION_CMD" || $4 == "SECOND_OPINION_ASK_CMD"))' "$t" > "$WORK/out/$m-ref.tsv.rest"
  same "R7 ($m): without the two rows, dry-run.tsv is the control's" "$WORK/out/$m-ref.tsv.rest" "$WORK/out/$m-ref-ctl.tsv"
  same "R7 ($m): stderr is the control's" "$WORK/out/$m-ref.err" "$WORK/out/$m-ref-ctl.err"

  # ---- R7: only one refused ---------------------------------------------------------------------------------------------
  f="$WORK/out/$m-one.out"; t="$WORK/out/$m-one.tsv"
  eq "R7 ($m, one): one row, for SECOND_OPINION_ASK_CMD" "$(so_rows "$f" "$TAIL_ASK" | grep -c .)" 1
  eq "R7 ($m, one): none for SECOND_OPINION_CMD (codex review)" "$(so_rows "$f" "$TAIL_CMD" | grep -c .)" 0
  eq "R7 ($m, one): one tsv row, for SECOND_OPINION_ASK_CMD" "$(tsv_rows "$t" SECOND_OPINION_ASK_CMD | grep -c .)" 1
  eq "R7 ($m, one): none for SECOND_OPINION_CMD" "$(tsv_rows "$t" SECOND_OPINION_CMD | grep -c .)" 0
  eq "R7 ($m, one): refused or denied counts one" "$(n_refused "$f")" "$(( $(n_refused "$WORK/out/$m-one-ctl.out") + 1 ))"
  out=$(cat "$f"); eq "R7 ($m, one): the NOT RUN sentence, once" "$(grep -cxF -- "$(NOT_RUN "$NAME")" <<<"$out")" 1

  # ---- R7: the placeholders are filled before the check --------------------------------------------------------------
  f="$WORK/out/$m-fil.out"; t="$WORK/out/$m-fil.tsv"
  out=$(so_rows "$f" "$TAIL_CMD")
  has "R7 ($m, filled): <base> as the run's base and <repo> as . make SECOND_OPINION_CMD refused" "REFUSED +${NEVER}reviewing the test base"
  out=$(so_rows "$f" "$TAIL_ASK")
  has "R7 ($m, filled): <prompt> as x makes SECOND_OPINION_ASK_CMD refused" "REFUSED +${NEVER}asking the test prompt"
  eq "R7 ($m, filled): two tsv rows" "$(awk -F'\t' '$2 == "refused" && $4 ~ /^SECOND_OPINION_/' "$t" | grep -c .)" 2

  # ---- Nothing loosened: the overlay after a refused dry run ---------------------------------------------------------
  OV="$P/.agent/hawthorne/settings.json"
  dry "$HW" "$KD" "$m-def-2"
  hwr "$HW" "$KD" overlay
  code "loosened ($m): the overlay after the default dry run is written" 0
  jq -S . "$OV" > "$WORK/out/$m-def.overlay" 2>&1
  dry "$HW" "$KR" "$m-ref-2"
  out=$(so_rows "$WORK/out/$m-ref-2.out" "$TAIL_CMD"); [[ -n "$out" ]] && ok || { out=$(cat "$WORK/out/$m-ref-2.out"); bad "loosened ($m): the dry run before the overlay refused SECOND_OPINION_CMD"; }
  hwr "$HW" "$KR" overlay
  code "loosened ($m): the overlay after the refused dry run is written" 0
  jq -S . "$OV" > "$WORK/out/$m-ref.overlay" 2>&1
  same "loosened ($m): it is the overlay the default dry run gives" "$WORK/out/$m-ref.overlay" "$WORK/out/$m-def.overlay"
  out=$(jq -r '.permissions.allow[]' "$OV" 2>&1)
  hasntF "loosened ($m): no allow rule for the CLI" "Bash($CLI"
  hasntF "loosened ($m): no allow rule holding -p" " -p "
  hasntF "loosened ($m): no allow rule for the second opinion's prompt" "review the changes since"
  hwr "$HW" "$KR" lint-overlay
  code "loosened ($m): lint-overlay passes it" 0
  has "loosened ($m): and says so" '^overlay ok: '
done

finish
