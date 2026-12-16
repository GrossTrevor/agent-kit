#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq, markdown backticks and verdicts with a literal $
# core-0-8-2 T3 (K-20, B-134; R10-R17, R33; D-1 A, D-2 A, D-4 A): `hawthorne spec <slug> done` reads the review's line 1.
# Both mocks, under tests/lib.sh's HOME, the core by path. Each mock is built once with the real commands: specs alpha
# and beta, one done task each, a real run file, phase `verified`. .agent/ is snapshotted and put back before each case.
# - R10: the link wins over REVIEW_PATHS (also an absolute one, and one naming <prefix><slug>'s review in a stage run);
#   else the first REVIEW_PATHS file that exists, {branch} being the run's ship branch. `approve` starts line 1, any case.
# - R11: approved: the spec's whole record, the output and the phase are 0.8.1's (passes before and after).
# - R12: no review file: the same, READY evidence too, plus one line with "no review" and the path looked for.
# - R13, D-4: anything else: exit 2, the spec's record unchanged but for .review_refused = {at, verdict, path}, no change
#   report kept, `next` offers the spec again, phase `review`. The message gives the verdict and the file, says to run
#   the kit's reviewer "again" on the ship branch's "head", that the new verdict goes in the "same file" (or "that
#   file"), never to edit it "by hand", and that the "next call" finishes the spec. A bad --verify-line refuses nothing.
# - R14: the next unapproved call, or `spec-question` at once: exit 0, .not_ready = {verdict, path}, phase `review` even
#   with READY evidence. A scoped spec keeps its phase. --partial skips the gate. A later approval clears .not_ready.
# - R15, D-4: the report's first line under `### <slug>` is "**Not ready:** ..." with the verdict and the file, for a
#   not-ready finish and for a refusal never followed up; the rest of the section doesn't change. Control characters go.
# - A real run: the lead is refused and the run stops; the report warns; after a resume the spec finishes, not refused.
# - [PROPERTY] R16: generated verdict sequences, with resumes between calls, against a model of the design's table.
# - R17: both skills rendered on both mocks.
# Synthetic data only; no history of this repo needed. SEED=<n> repeats a property run, RUNS=<n> sets the sequences a
# mock. SHOW=1 prints each command's output, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export TZ=UTC LC_ALL=C
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED BRANCH_PREFIX KIT_STATUS_NOW REVIEW_PATHS AGENT_REVIEWER RISK_REPORT_FILE
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
SEED=${SEED:-$RANDOM} RUNS=${RUNS:-10}
NL=$'\n' ESC=$'\033'
bail() { echo "Bail out! $*"; exit 2; }
cleanup() { local f; for f in "$WORK"/*/.agent/hawthorne/pid; do [[ -f "$f" ]] && kill "$(cat "$f")" 2>/dev/null; done; return 0; }
trap cleanup EXIT

# ---- Stubs: the two kits' verify commands, and a lead that only wraps specs up ----------------------------------------
export HAWTHORNE_BACKEND=nohup HAWTHORNE_TICK=0.2 HAWTHORNE_NOTIFY="$WORK/bin/notify"
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub" LEAD_LOG="$WORK/lead.log" STUB_CLAUDE="$CORE/tests/stub-claude.sh"
mkdir -p "$STUB_DIR" "$HOME/.claude" "$WORK/ext" "$WORK/render"
printf '%s\n' '#!/usr/bin/env bash' 'cat > /dev/null' > "$WORK/bin/notify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
printf '%s\n' '#!/usr/bin/env bash' 'echo "ws-verify ${1:-quick}: OK (2 repos)"' > "$WORK/bin/ws-verify"
# The first session wraps up alpha and halts, as a run whose context ends there; a resumed one does alpha, then beta.
cat > "$WORK/bin/claude" <<'EOF'
#!/usr/bin/env bash
case "$*" in *"/hawthorne run "*) s=first ;; *"/hawthorne resume "*) s=resumed ;; *) exec bash "$STUB_CLAUDE" "$@" ;; esac
wrap() { hawthorne spec "$1" "done" --verify-line "$LEAD_LINE" >> "$LEAD_LOG.out" 2>&1; echo "$s $1 exit=$?" >> "$LEAD_LOG"; }
echo "$s next=$(hawthorne next | jq -r '"\(.action) \(.spec // "-")"')" >> "$LEAD_LOG"
wrap alpha
if [[ "$s" == first ]]; then hawthorne halt context > /dev/null; else wrap beta; fi
jq -cn '{type: "result", subtype: "success", session_id: "stub", total_cost_usd: 0.01, is_error: false, permission_denials: []}'
EOF
chmod +x "$WORK/bin/"*
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"

# ---- Helpers ----------------------------------------------------------------------------------------------------------
NOW=1893456000
hw() {  # hw <args...>: hawthorne in $P with $A, output in $out, exit in $rc, a minute later each time
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
hw_real() {  # hw_real <args...>: the same on the real clock, for a run with a supervisor
  out=$(cd "$P" && env KIT_ADAPTER="$A" LEAD_LINE="$VL" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s  (in %s)\n%s\nexit %s\n' "$*" "$P" "$out" "$rc"; fi
  return 0
}
must() { "$@"; [[ "$rc" == 0 ]] || bail "$* ($M): $out"; }
ks() { (cd "$P" && KIT_ADAPTER="$A" "$KS" "$@" >/dev/null 2>&1) || bail "kit-status $* in $P"; }
wrap() { local s=$1; shift; hw spec "$s" "done" --verify-line "$VL" "$@"; }  # wrap <slug> [flags...]
spec() { jq -S --arg s "$1" ".specs[] | select(.slug == \$s) | $2" "$RJ" 2>&1; }  # spec <slug> <jq filter>
specr() { jq -r --arg s "$1" ".specs[] | select(.slug == \$s) | $2" "$RJ" 2>&1; }  # the same, raw
phase() { jq -r .phase "$P/.agent/status/$1.json" 2>&1; }
edit_run() { { jq "$1" "$RJ" > "$WORK/edit.json" && cp "$WORK/edit.json" "$RJ"; } || bail "can't edit the run file: $1"; }
reset() { rm -rf "$P/.agent"; cp -a "$SNAP" "$P/.agent" || bail "can't restore .agent ($M)"; }
at() { case "$1" in /*) printf '%s\n' "$1" ;; *) printf '%s\n' "$P/$1" ;; esac; }  # at <path>: absolute
review() {  # review <path> <line 1>: line 2 says the opposite, so only line 1 can be what's read
  local f o=approve; f=$(at "$1"); mkdir -p "$(dirname "$f")"
  if grep -qi '^approve' <<<"$2"; then o=fix-needed; fi
  printf '%s\n%s\n' "$2" "$o" > "$f"
}
evidence() { mkdir -p "$P/.agent/evidence"; printf '%s\n' "$1" > "$P/$EV"; }
relp() { printf '%s\n' "${1#"$P/"}"; }
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasI() { if grep -qiE -- "$2" <<<"$out"; then ok; else bad "$1 (wanted /$2/, any case)"; fi; }
done_spec() {  # done_spec <slug> <evidence or ->: the record 0.8.1 leaves for a whole spec wrapped up
  jq -S --arg s "$1" --arg e "$2" --arg l "$VL" --arg k ".agent/hawthorne/change-$RUN-$1.md" '.specs[] | select(.slug == $s)
    | . + {finished: true, verify_line: $l, evidence: (if $e == "-" then null else $e end), level: "LOW", change_report: $k, partial: false}' \
    "$SNAP/hawthorne/run-$RUN.json"
}
section() {  # section <slug>: that spec's part of the report's Morning actions, from $out
  awk -v h="### $1" '/^## Morning actions$/ {m = 1; next} m && /^## / {exit} m && $0 == h {on = 1; print; next} on && /^### / {exit} on' <<<"$out"
}
refused() {  # refused <label> <slug> <verdict> <path>: the last call refused that spec for that review
  local l=$1 s=$2 v=$3 p=$4
  code "$l: exit 2" 2
  eq "$l: the spec isn't finished" "$(specr "$s" .finished)" false
  eq "$l: .review_refused names the review file" "$(relp "$(specr "$s" '.review_refused.path // "none"')")" "$p"
  [[ -z "$v" ]] || eq "$l: .review_refused has the verdict" "$(specr "$s" '.review_refused.verdict // "none"')" "$v"
}
not_ready() {  # not_ready <label> <slug> <verdict> <path>: the last call finished that spec as not ready
  local l=$1 s=$2 v=$3 p=$4
  code "$l: exit 0" 0
  eq "$l: the spec is finished" "$(specr "$s" .finished)" true
  eq "$l: .not_ready names the review file" "$(relp "$(specr "$s" '.not_ready.path // "none"')")" "$p"
  [[ -z "$v" ]] || eq "$l: .not_ready has the verdict" "$(specr "$s" '.not_ready.verdict // "none"')" "$v"
}
as_before() {  # as_before <label> <slug> <evidence or ->: 0.8.1's record, with nothing about a review in it
  code "$1: exit 0" 0
  eq "$1: the spec's record is 0.8.1's" "$(spec "$2" .)" "$(done_spec "$2" "$3")"
}

# ---- Each mock, built once --------------------------------------------------------------------------------------------
setup() {  # setup <web|workspace>: M, P, A, R, PRE, VL, RV (the reviewer), RJ, RUN, SNAP and the paths
  local s sd r
  M=$1 P="$WORK/$1" A="$CORE/tests/mocks/$1/kit/adapter.conf" EV=.agent/evidence/alpha.md
  if [[ "$M" == web ]]; then
    R=$P PRE=ship/ VL="VERIFY fast: PASS (1 steps)" RV=mw-reviewer sd=docs/specs
    new_git "$P" trunk; mkdir -p "$P/.kit"; printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"
    printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
  else
    R="$P/src/pkga" PRE=feature/ VL="ws-verify quick: OK (2 repos)" RV=reviewer sd=specs
    mkdir -p "$P/.wskit"; printf 'BASE_BRANCH=trunk\n' > "$P/.wskit/kit.conf"
    for r in pkga pkgb; do new_git "$P/src/$r" trunk; printf '.claude/worktrees/\n' > "$P/src/$r/.git/info/exclude"; done
  fi
  SHIP="${PRE}alpha" STAGE="${PRE}camp-s2-alpha"
  RP=".agent/review/$SHIP.md" RPB=".agent/review/${PRE}beta.md" RPS=".agent/review/$STAGE.md"
  for s in alpha beta; do
    mkdir -p "$P/$sd/$s"; printf '# %s\n\nSomething small.\n' "$s" > "$P/$sd/$s/requirements.md"
    printf '# Plan\n\n## Tasks\n### T1\n- goal: one part\n- verify: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | one part |\n' > "$P/$sd/$s/plan.md"
    ks init "$s"; ks sync "$s"; ks set "$s" phase approved
  done
  if [[ "$M" == web ]]; then { git -C "$P" add .kit docs && git -C "$P" commit -q -m "kit and specs"; } || bail "commit in $P"; fi
  must hw preflight alpha beta
  must hw init alpha beta --budget 1h --delegation-file "$WORK/deleg.md" --heartbeat 0
  RUN=$(cat "$P/.agent/hawthorne/current") RJ="$P/.agent/hawthorne/run-$RUN.json"
  for s in alpha beta; do
    { git -C "$R" switch -q -c "task/$s-T1" trunk && printf 'work\n' > "$R/$s.txt" && git -C "$R" add "$s.txt" \
      && git -C "$R" commit -q -m "feat(T1): $s" && git -C "$R" branch "$PRE$s" && git -C "$R" switch -q trunk; } || bail "branches in $R"
    must hw task "$s" T1 start
    must hw task "$s" T1 "done" --branch "task/$s-T1" --verify-line "$VL"
    ks set "$s" phase verified
  done
  git -C "$R" branch "$STAGE" "$SHIP" || bail "the stage branch in $R"
  printf '# Change report: LOW\n' > "$P/.agent/change-report.md"
  SNAP="$WORK/snap-$M"; cp -a "$P/.agent" "$SNAP" || bail "can't snapshot .agent ($M)"
}

approved() {
  local v f
  for v in approve 'Approve: no findings' APPROVED; do
    reset; review "$RP" "$v"; wrap alpha
    eq "R11 ($M, '$v'): the output is 0.8.1's line alone" "$out" "alpha wrapped up. Next: hawthorne next"
    as_before "R10, R11 ($M, '$v')" alpha -
  done
  for v in 'READY|handoff' 'NOT READY: no tests|verified'; do
    reset; ks set alpha phase review; review "$RP" approve; evidence "${v%|*}"; wrap alpha --evidence "$EV"
    as_before "R11 ($M, evidence ${v%|*})" alpha "$EV"
    eq "R11 ($M, evidence ${v%|*}): the phase is 0.8.1's" "$(phase alpha)" "${v#*|}"
  done
  # R12: no review file, with and without READY evidence, and a link to a file that isn't there
  for v in '-|verified|path' "$EV|handoff|path" '-|verified|link'; do
    f=$RP; reset; ks set alpha phase review; evidence READY
    if [[ "$v" == *link ]]; then f=.agent/review/gone.md; ks set alpha link review "$f"; fi
    if [[ "$v" == -* ]]; then wrap alpha; else wrap alpha --evidence "$EV"; fi
    hasF "R12 ($M, no review, $v): 0.8.1's line stays" "alpha wrapped up. Next: hawthorne next"
    hasI "R12 ($M, no review, $v): says no review was found" 'no review'
    hasF "R12 ($M, no review, $v): names where it looked" "$f"
    eq "R12 ($M, no review, $v): one line more than 0.8.1" "$(grep -c . <<<"$out")" 2
    as_before "R12 ($M, no review, $v)" alpha "${v%%|*}"
    eq "R12 ($M, no review, $v): the phase is 0.8.1's" "$(phase alpha)" "$(cut -d'|' -f2 <<<"$v")"
  done
}

which_review() {  # R10: which file is read
  local f ka
  reset; review "$RP" approve; review .agent/review/mine.md fix-needed; ks set alpha link review .agent/review/mine.md; wrap alpha
  refused "R10 ($M): the link wins over an approval at REVIEW_PATHS" alpha fix-needed .agent/review/mine.md
  reset; review "$RP" fix-needed; review .agent/review/mine.md approve; ks set alpha link review .agent/review/mine.md; wrap alpha
  as_before "R10 ($M): a linked approval wins over REVIEW_PATHS" alpha -
  f="$WORK/ext/$M.md"
  reset; review "$f" fix-needed; ks set alpha link review "$f"; wrap alpha
  refused "R10 ($M): an absolute link is read" alpha fix-needed "$f"
  # A stage run: {branch} is the run's ship branch, and a link naming <prefix><slug>'s review still wins.
  reset; edit_run ".specs[0].ship = \"$STAGE\""; review "$RP" approve; review "$RPS" fix-needed; wrap alpha
  refused "R10 ($M, stage): {branch} is the stage branch" alpha fix-needed "$RPS"
  reset; edit_run ".specs[0].ship = \"$STAGE\""; review "$RP" fix-needed; review "$RPS" approve; ks set alpha link review "$RP"; wrap alpha
  refused "R10 ($M, stage): a link to <prefix><slug>'s review wins" alpha fix-needed "$RP"
  # Two REVIEW_PATHS: the first that exists.
  mkdir -p "$WORK/kit-$M"; cp -R "$CORE/tests/mocks/$M/kit" "$WORK/kit-$M/" || bail "can't copy the $M kit"
  printf 'REVIEW_PATHS=.agent/review/{slug}-first.md\nREVIEW_PATHS=.agent/review/{branch}.md\n' >> "$WORK/kit-$M/kit/adapter.conf"
  ka=$A A="$WORK/kit-$M/kit/adapter.conf"
  reset; review "$RP" fix-needed; wrap alpha
  refused "R10 ($M, two paths): the second, when the first doesn't exist" alpha fix-needed "$RP"
  reset; review "$RP" approve; review .agent/review/alpha-first.md fix-needed; wrap alpha
  refused "R10 ($M, two paths): the first, when both exist" alpha fix-needed .agent/review/alpha-first.md
  A=$ka
}

refusal() {
  local v l before want
  for v in fix-needed 'approval pending' ' approve' 'fix-needed: "two" of $(touch pwned) \ `id`'; do
    l="R13 ($M, '$v')"
    reset; review "$RP" "$v"; evidence READY; before=$(spec alpha .); wrap alpha --evidence "$EV"
    hasF "$l: the message has the verdict" "$v"
    refused "$l" alpha "$v" "$RP"
    eq "$l: .review_refused.at is now" "$(specr alpha '.review_refused.at // "none"')" "$(jq -nr --argjson t "$NOW" '$t | todate')"
    eq "$l: nothing else in the record moves" "$(spec alpha 'del(.review_refused)')" "$before"
    eq "$l: no change report is kept" "$(find "$P/.agent/hawthorne" -name 'change-*' | wc -l)" 0
    eq "$l: the phase is review, from verified" "$(phase alpha)" review
    hw next; eq "$l: next offers the spec again" "$(jq -r '"\(.action) \(.spec) \(.complete)"' <<<"$out" 2>&1)" "spec alpha true"
  done
  if [[ -e "$P/pwned" ]]; then bad "R13 ($M): a verdict is never run"; else ok; fi
  # What the message says, on the first verdict; the file's own name holds the ship branch, so it's taken out first.
  reset; review "$RP" fix-needed; wrap alpha; l="R13 ($M, the message)"
  hasF "$l names the review file" "$RP"
  out=$(tr '\n' ' ' <<<"$out" | tr -s ' '); out=${out//"$RP"/@FILE@}
  hasI "$l: run the kit's reviewer again" "(^|[^a-z-])$RV([^a-z-].*)?again|again.*[^a-z-]$RV([^a-z-]|\$)"
  hasF "$l: on the ship branch" "$SHIP"; hasI "$l: at its head" '(^|[^a-z])head([^a-z]|$)'
  hasI "$l: the new verdict goes in the same file" '(same|that) (review )?file'
  hasI "$l: never edit the verdict by hand" "(never|not|n't) .*by hand"
  hasI "$l: the next call finishes the spec either way" 'next call.*finish|finish.*next call'
  # An empty line 1, an empty file, an unreadable one
  for v in line file unreadable; do
    l="R13 ($M, empty or unreadable: $v)"
    reset; review "$RP" ''
    case "$v" in
      file) : > "$P/$RP" ;;
      unreadable)
        if [[ "$(id -u)" == 0 ]]; then echo "# SKIP $l: root reads every file"; continue; fi
        printf 'approve\n' > "$P/$RP"; chmod 000 "$P/$RP" ;;
    esac
    wrap alpha; refused "$l" alpha "" "$RP"
    eq "$l: the phase is review" "$(phase alpha)" review
    wrap alpha; not_ready "R14 ($M, empty or unreadable: $v, again)" alpha "" "$RP"
    eq "R14 ($M, empty or unreadable: $v, again): the phase is review" "$(phase alpha)" review
  done
  # The arguments are checked first, so a pasted line that's wrong doesn't use up the one refusal.
  reset; review "$RP" fix-needed; hw spec alpha "done" --verify-line "all good"
  code "R13 ($M, a bad --verify-line): exit 2, as 0.8.1" 2
  eq "R13 ($M, a bad --verify-line): no refusal is recorded" "$(spec alpha 'has("review_refused")')" false
  wrap alpha; refused "R13 ($M, after a bad --verify-line)" alpha fix-needed "$RP"
  # One spec's refusal isn't another's, and a new run of the same spec starts again.
  review "$RPB" fix-needed; wrap beta; refused "R16 ($M): beta's first call, after alpha's refusal" beta fix-needed "$RPB"
  want="$P/.agent/hawthorne/run-second.json"; cp "$SNAP/hawthorne/run-$RUN.json" "$want"
  printf 'second\n' > "$P/.agent/hawthorne/current"; RJ=$want
  wrap alpha; refused "R16 ($M): a new run's first call" alpha fix-needed "$RP"
  RJ="$P/.agent/hawthorne/run-$RUN.json"
}

finishes() {
  local l
  reset; review "$RP" fix-needed; evidence READY; wrap alpha --evidence "$EV"; ks set alpha phase verified
  review "$RP" 'fix-needed: one left'; wrap alpha --evidence "$EV"; l="R14 ($M, the second call)"
  not_ready "$l" alpha 'fix-needed: one left' "$RP"
  eq "$l: the rest of the record is 0.8.1's" "$(spec alpha 'del(.not_ready, .review_refused)')" "$(done_spec alpha "$EV")"
  eq "$l: the phase is review, not handoff, with READY evidence" "$(phase alpha)" review
  hw next; eq "$l: next moves on" "$(jq -r '"\(.action) \(.spec)"' <<<"$out" 2>&1)" "spec beta"
  # An approval after that clears it, and the phase moves as 0.8.1's
  review "$RP" approve; wrap alpha --evidence "$EV"
  code "R11 ($M, approved after a not-ready finish): exit 0" 0
  eq "R11 ($M, approved after a not-ready finish): .not_ready is gone" "$(spec alpha 'has("not_ready")')" false
  eq "R11 ($M, approved after a not-ready finish): the phase is handoff" "$(phase alpha)" handoff
  reset; review "$RP" 'spec-question: is R3 right?'; evidence READY; wrap alpha --evidence "$EV"; l="R14 ($M, spec-question at once)"
  not_ready "$l" alpha 'spec-question: is R3 right?' "$RP"
  eq "$l: no refusal is recorded" "$(spec alpha 'has("review_refused")')" false
  eq "$l: the phase is review, not handoff" "$(phase alpha)" review
  # A spec covered in part keeps its phase, refused or not ready
  reset; edit_run '.specs[0].scoped = true'; ks set alpha phase in-progress; review "$RP" fix-needed; wrap alpha
  refused "R13 ($M, scoped)" alpha fix-needed "$RP"; eq "R13 ($M, scoped): the phase stays" "$(phase alpha)" in-progress
  wrap alpha; not_ready "R14 ($M, scoped)" alpha fix-needed "$RP"; eq "R14 ($M, scoped): the phase stays" "$(phase alpha)" in-progress
  # --partial skips the gate
  reset; review "$RP" fix-needed; wrap alpha --partial; l="R14 ($M, --partial)"
  code "$l: exit 0" 0; eq "$l: the record is 0.8.1's" "$(spec alpha .)" "$(done_spec alpha - | jq -S '.partial = true')"
  eq "$l: the phase stays" "$(phase alpha)" verified
  # A phase the user marked stays, and the calls still end as they should
  reset; ks mark alpha pr-open; review "$RP" fix-needed; wrap alpha; refused "R13 ($M, marked pr-open)" alpha fix-needed "$RP"
  wrap alpha; not_ready "R14 ($M, marked pr-open)" alpha fix-needed "$RP"; eq "R14 ($M, marked pr-open): the mark stays" "$(phase alpha)" pr-open
}

warned() {  # warned <label> <verdict> <path>: the report's warning about alpha, and the section without it, unchanged
  local l=$1 sec first rest
  hw report; code "$l: the report" 0
  if grep -q '[^[:print:][:space:]]' < <(tr -d '\200-\377' <<<"$out"); then bad "$l: no control character in the report"; else ok; fi
  sec=$(section alpha); first=$(sed '1d;/^$/d' <<<"$sec" | head -n1)
  out=$first; has "$l: the first line under ### alpha is the warning" '^\*\*Not ready:\*\*'
  hasF "$l: with the verdict" "\`$2\`"; hasF "$l: and the review file" "$3"
  out=$sec; eq "$l: said once" "$(grep -c 'Not ready' <<<"$sec")" 1
  if steps_lint --generated - <<<"$sec" >/dev/null; then ok; else out=$(steps_lint --generated - <<<"$sec"); bad "$l: the section passes steps_lint"; fi
  edit_run 'del(.specs[0].not_ready, .specs[0].review_refused)'; hw report; rest=$(section alpha)
  eq "$l: the rest of the section, push steps included, is as without it" "$(grep -v '^\*\*Not ready:' <<<"$sec" | sed '/^$/d')" "$(sed '/^$/d' <<<"$rest")"
}
report() {
  local l edit
  edit='.specs[0].from = "trunk"'  # a "Stacked:" line too, which the warning comes before
  reset; edit_run "$edit"; evidence READY; review "$RP" fix-needed; wrap alpha --evidence "$EV"; wrap alpha --evidence "$EV"
  warned "R15 ($M, finished not ready)" fix-needed "$RP"
  reset; edit_run "$edit"; review "$RP" fix-needed; wrap alpha
  warned "R15, D-4 ($M, refused, never finished)" fix-needed "$RP"
  reset; edit_run '.specs[0].scoped = true'; review "$RP" fix-needed; wrap alpha
  warned "R15, D-4 ($M, scoped, refused, never finished)" fix-needed "$RP"
  reset; review "$RP" "fix-${ESC}[31mneeded"$'\a\177'; wrap alpha; wrap alpha
  warned "R15 ($M, control characters)" fix-needed "$RP"
  # No warning: approved, approved after a refusal, no review file, partial
  for l in approved refused-then-approved none partial; do
    reset
    case "$l" in
      approved) review "$RP" approve; wrap alpha ;;
      refused-then-approved) review "$RP" fix-needed; wrap alpha; review "$RP" approve; wrap alpha; code "R11 ($M, $l): exit 0" 0 ;;
      none) wrap alpha ;;
      partial) review "$RP" fix-needed; wrap alpha --partial ;;
    esac
    hw report; out=$(section alpha); has "R15 ($M, $l): the spec is in the report" '^### alpha$'
    hasnt "R15 ($M, $l): no warning" '[Nn]ot ready'
  done
}

night() {  # a real run, stopped between the refusal and the second call, then resumed
  local l="R15, R16 ($M, a real run)" i rep
  reset; : > "$LEAD_LOG"; review "$RP" fix-needed; review "$RPB" approve
  must hw_real dry-run; must hw_real overlay; must hw_real approve
  stopped() { for (( i = 0; i < 600; i++ )); do [[ -f "$P/.agent/hawthorne/pid" ]] || return 0; sleep 0.1; done; bail "the run never ended ($M)"; }
  must hw_real start; sleep 0.3; stopped
  out=$(cat "$LEAD_LOG" "$LEAD_LOG.out"); eq "$l: the first night" "$(paste -sd, "$LEAD_LOG")" "first next=spec alpha,first alpha exit=2"
  eq "$l: the phase is review in the morning" "$(phase alpha)" review
  rep="$P/.agent/hawthorne/report-$RUN.md"; out=$(cat "$rep" 2>&1); out=$(section alpha | sed '1d;/^$/d' | head -n1)
  has "$l: the report the run wrote warns about the refused spec" '^\*\*Not ready:\*\*.*fix-needed'
  : > "$LEAD_LOG"; must hw_real resume; sleep 0.3; stopped
  out=$(cat "$LEAD_LOG" "$LEAD_LOG.out")
  eq "$l: the resumed run finishes alpha, not refused again, then beta" "$(paste -sd, "$LEAD_LOG")" "resumed next=spec alpha,resumed alpha exit=0,resumed beta exit=0"
  eq "$l: alpha is finished as not ready, beta as ready" "$(jq -c '[.specs[] | [.finished, has("not_ready")]]' "$RJ")" '[[true,true],[true,false]]'
  eq "$l: alpha's phase is review" "$(phase alpha)" review; eq "$l: beta's is verified" "$(phase beta)" verified
}

# [PROPERTY] R16. The model is the design's table. A call on a spec that an approval or --partial already finished may
# refuse or not (the spec leaves it open); the bound and the phase hold either way.
BAD=(fix-needed 'fix-needed: 3 findings' '' ' approve' 'approval pending' 'not approve' LGTM 'Verdict: approve' 'fix-needed "q" \ $(x) `y`' "${ESC}[32mapprove")
GOOD=(approve 'Approve, two nits' APPROVED) QUESTION=(spec-question 'spec-question: R3?')
PHASE=(verified review in-progress)
property() {
  local n k len f kind v trace why refusals scoped wasdone before now want ev
  for (( n = 1; n <= RUNS; n++ )); do
    reset; trace="" why="" refusals=0 scoped=0 f=$RP
    if (( RANDOM % 4 == 0 )); then scoped=1; edit_run '.specs[0].scoped = true'; trace="scoped; "; fi
    if (( RANDOM % 3 == 0 )); then f=.agent/review/linked.md; ks set alpha link review "$f"; trace+="linked; "; fi
    ks set alpha phase "${PHASE[RANDOM % 3]}"; evidence READY
    len=$((2 + RANDOM % 4))
    for (( k = 1; k <= len; k++ )); do
      if (( RANDOM % 3 == 0 )); then  # what a resume does to the run file
        edit_run '.stop_reason = null | .stop_detail = null | .finished_at = null | .segment_started = null | .safety = null | .restarts += 1'
        trace+="resume; "
      fi
      case $((RANDOM % 10)) in
        [0-5]) kind=bad v=${BAD[RANDOM % ${#BAD[@]}]} ;;
        6) kind=question v=${QUESTION[RANDOM % ${#QUESTION[@]}]} ;;
        7) kind=good v=${GOOD[RANDOM % ${#GOOD[@]}]} ;;
        8) kind=none v="" ;;
        9) kind=partial v=fix-needed ;;
      esac
      if [[ "$kind" == none ]]; then rm -f "$P/$f"; else review "$f" "$v"; fi
      before=$(phase alpha) wasdone=$(specr alpha .finished) ev=0
      local -a args=(); if (( RANDOM % 2 )); then ev=1; args+=(--evidence "$EV"); fi
      if [[ "$kind" == partial ]]; then args+=(--partial); fi
      wrap alpha "${args[@]+"${args[@]}"}"; now=$(phase alpha)
      trace+="$(printf '%s %q evidence=%s -> exit %s, %s; ' "$kind" "$v" "$ev" "$rc" "$now")"
      want=0; if [[ "$kind" == bad && "$refusals" == 0 ]]; then want=2; fi
      if [[ "$kind" == bad && "$wasdone" == true && "$refusals" == 0 && "$rc" == 0 ]]; then want=0; fi
      [[ "$rc" == "$want" ]] || { why="call $k: exit $rc, wanted $want"; break; }
      if (( rc == 2 )); then refusals=$((refusals + 1)); fi
      (( refusals <= 1 )) || { why="call $k: refused twice"; break; }
      case "$kind" in
        bad|question) want=review ;;
        partial) want=$before ;;
        *) if (( ev )); then want=handoff; else want=verified; fi ;;
      esac
      if (( scoped )); then want=$before; fi
      [[ "$now" == "$want" ]] || { why="call $k: phase $now, wanted $want"; break; }
      [[ "$kind" == partial || "$rc" == 2 ]] && continue
      want=false; if [[ "$kind" == bad || "$kind" == question ]]; then want=true; fi
      [[ "$(spec alpha 'has("not_ready")')" == "$want" ]] || { why="call $k: .not_ready there is not $want"; break; }
      [[ "$(specr alpha .finished)" == true ]] || { why="call $k: not finished"; break; }
    done
    if [[ -z "$why" ]]; then ok; else out="$why"$'\n'"${trace//; /$NL}"; bad "R16 [PROPERTY] ($M, SEED=$SEED, sequence $n)"; fi
  done
}

skills() {  # R17: the meaning, in the rendered text
  local t pre
  for t in hawthorne moab; do
    out=$(cd "$WORK/render" && KIT_ADAPTER="$A" "$KI" render "$CORE/skills/$t/SKILL.md" 2>&1); rc=$?
    code "R17 ($M): the $t skill renders" 0; hasnt "R17 ($M): no {{ left in the $t skill" '\{\{'
    printf '%s\n' "$out" > "$WORK/render/$M-$t.md"
  done
  # The `complete: true` item of the **`spec`** step, on one line
  out=$(awk 'index($0, "**`spec`**") == 1 {s = 1} s && index($0, "- `complete: true`") == 1 {on = 1} s && index($0, "- `complete: false`") == 1 {exit} on' "$WORK/render/$M-hawthorne.md" | tr '\n' ' ' | tr -s ' ')
  hasF "R17 ($M): the spec step still ends with hawthorne spec" 'hawthorne spec <spec> done'
  hasI "R17 ($M): the spec step says what a refusal is" 'refus'
  hasI "R17 ($M): and that the spec then finishes as not ready" 'not ready'
  pre=${out%%'hawthorne spec <spec> done'*}; out=$pre
  hasI "R17 ($M): the reviewer runs again before the spec is marked done" "\`$RV\`.* again|again.*\`$RV\`"
  out=$(awk '/^## \/moab checkin / {s = 1} s && /^3\. / {on = 1} s && /^4\. / {exit} on' "$WORK/render/$M-moab.md" | tr '\n' ' ' | tr -s ' ')
  hasnt "R17 ($M): a squash or rebase merge no longer needs --merged" '(squash|rebase)[^.;]* needs? `--merged`'
  hasI "R17 ($M): Moab sees most squash and rebase merges" 'most.*(squash|rebase)'
  hasI "R17 ($M): --merged is for a merge it missed" '(--merged.*miss|miss.*--merged)'
}

echo "# SEED=$SEED RUNS=$RUNS"; RANDOM=$SEED
for m in web workspace; do
  setup "$m"
  approved; which_review; refusal; finishes; report; property; night; skills
done
finish
