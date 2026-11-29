#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters, markdown and regexes with backticks
# core-hawthorne-fold T8 (R10's Markdown, R11, R15, R18, R19, R20): the fold shown to the user. On both mocks.
# - R10: a run with one fold and one refusal has a `## Folds` section in run-<id>.md, after `## Scope`, naming both (the
#   spec, the repo in a workspace, the branch, the short before and after shas and "2 fixups"; the refusal's reason).
#   With neither (no `folds`, or `folds: []`, with `starts` added), there is no such section, and the file is byte for
#   byte the same run's Markdown rendered without `folds` and `starts`.
# - R11: the morning report's spec section has the fold's line (short shas, "2 fixups") and an optional step whose block
#   is exactly `git -C <absolute repo> branch -f <ship> <before, short>`, after the Evidence line and before the kit's
#   push or review step; the refusal is one prose line with its reason, saying the fixups are still on the branch, and
#   no step (the section without that line is 0.4.0's, step numbers aside); the Morning actions section passes
#   `steps_lint --generated`; in the workspace mock, one line and one step per repo that folded, each with its own
#   path. The undo works: on a real fold (web mock, made as tests/test-hawthorne-fold.sh makes one), the step's command,
#   run with the ship branch not checked out, puts the branch back at the before sha.
# - R11, the other side: tests/test-status-handoff.sh's morning_section run (rebuilt here as it builds it), with
#   `starts` added and no `folds` (and with `folds: []`), gives tests/fixtures/morning-actions-0.4.0.txt's section on
#   each mock, byte for byte.
# - R15: `kit-info render skills/hawthorne/SKILL.md` with RUN_FOLD_FIXUPS=on (a scratch copy of each mock) only adds
#   lines, right after the `complete: true` bullet, saying `fixup! <`, `hawthorne fold` before the verifier, and that
#   exit 3 keeps the fixups and isn't a park; the mock as committed renders to its sha in
#   tests/fixtures/render-0.4.0.sha256 (normalized as that file's header says).
# - R18: release-notes.md names the known limits of plan.md's Needs attention 5. `# SKIP` without $CORE/docs/specs.
# Hand-written run files are a reading of the run JSON's fields as T6 writes them (.specs[].starts, .specs[].folds[]:
# repo, branch, start, before, after, fixups, at, outcome, reason). Synthetic data only; no git history needed.
# Scratch branches: trunk, ship/<slug> (web) and feature/<slug> (workspace). SHOW=1 prints each command's output.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK_L=$WORK  # mktemp's spelling, also replaced by norm
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export TZ=UTC
unset CLAUDECODE CLAUDE_CODE_ENTRYPOINT SANDBOX_RUNTIME HAWTHORNE_RUN HAWTHORNE_NOW MOAB_NOW HW_EXTRA_MANAGED_DIR
unset VERIFY_STAMP VERIFY_STAMP_TRUSTED PREFLIGHT_VERIFY VERIFY_BIN VERIFY_CMD VERIFY_FAST_MODE CORE_HOME KIT_ADAPTER
unset AGENT_ISOLATION SPECS_TRACKED HANDOFF_TEMPLATE MORNING_ACTIONS_TEMPLATE REVIEW_UNIT MOCK_CALL_LOG USER_LABEL
unset CHECK_WORKSPACE_REPOS KIT_STATUS_NOW RUN_FOLD_FIXUPS BRANCH_PREFIX GIT_SEQUENCE_EDITOR GIT_EDITOR AGENT_VERIFIER
HW="$CORE/bin/hawthorne" KS="$CORE/bin/kit-status" KI="$CORE/bin/kit-info"
FIX="$CORE/tests/fixtures/morning-actions-0.4.0.txt"
SUMS="$CORE/tests/fixtures/render-0.4.0.sha256"
CP=$(cd "$CORE" && pwd -P) || exit 2
bail() { echo "Bail out! $*"; exit 2; }
[[ -f "$CORE/lib/steps.sh" ]] || bail "no lib/steps.sh"
# shellcheck source=../lib/steps.sh
. "$CORE/lib/steps.sh"
mkdir -p "$WORK/scratch" "$WORK/out" "$HOME/.claude"
hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text '$2')"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold '$2')"; else ok; fi; }

mkkit() {  # mkkit <dir> <mock> [<line>...]: a copy of a mock's kit at <dir>/kit, lines appended; prints its adapter.conf
  local d=$1 m=$2; shift 2
  mkdir -p "$d"; cp -R "$CORE/tests/mocks/$m/kit" "$d/" || bail "can't copy the $m mock"
  (( $# == 0 )) || printf '%s\n' "$@" >> "$d/kit/adapter.conf"
  printf '%s\n' "$d/kit/adapter.conf"
}
# norm <file>: $WORK and $CORE (each in both spellings, the longer first) replaced by @WORK@ and @CORE@, literally
norm() {
  N_W=$WORK_L N_WP=$WORK N_C=$CORE N_CP=$CP awk '
    function rep(s, f, t,   o, i) { if (f == "") return s; o = ""
      while ((i = index(s, f)) > 0) { o = o substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } return o s }
    function both(s, a, b, t) { if (length(a) >= length(b)) return rep(rep(s, a, t), b, t); return rep(rep(s, b, t), a, t) }
    { s = $0
      if (length(ENVIRON["N_W"]) >= length(ENVIRON["N_C"])) { s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@"); s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@") }
      else { s = both(s, ENVIRON["N_CP"], ENVIRON["N_C"], "@CORE@"); s = both(s, ENVIRON["N_WP"], ENVIRON["N_W"], "@WORK@") }
      print s }' "$1"
}
msec() { awk '/^## Morning actions$/ {on = 1; print; next} on && /^## / {exit} on' <<<"$1"; }  # the Morning actions section
specsec() { awk -v h="### $2" '$0 == h {on = 1; print; next} on && /^### / {exit} on' <<<"$1"; }  # one spec's part of it
foldsec() { awk '/^## Folds$/ {on = 1; next} on && /^## / {exit} on' "$1"; }  # the run Markdown's Folds section
prose() {  # prose <text>: the lines outside fences that aren't step headers
  awk 'BEGIN { bt = sprintf("%c%c%c", 96, 96, 96) } index($0, bt) == 1 { f = !f; next } !f && !/^\*\*Step / { print }' <<<"$1"
}
renum() { sed -E 's/^\*\*Step [0-9]+ — /**Step # — /'; }
lno() {  # lno <text> <fixed string>: the first line number holding it, or 0
  local x; x=$(grep -nF -- "$2" <<<"$1") || { echo 0; return 0; }
  echo "${x%%:*}"
}
nlines() { local x; x=$(grep -c . <<<"$1") || true; echo "${x:-0}"; }
lint() {  # lint <label> <section>
  local l
  if l=$(steps_lint --generated - <<<"$2"); then ok; else out="$l"$'\n'"$2"; bad "$1: Morning actions passes steps_lint --generated"; fi
}
UNDO_LN=0
undo_ok() {  # undo_ok <label> <section> <command>: the command is once in the section, the whole of a bash block, in an optional step
  local L=$1 s=$2 c=$3 hits n prev next upto hdr
  UNDO_LN=0
  hits=$(grep -nxF -- "$c" <<<"$s") || hits=""
  n=$(nlines "$hits")
  out=$s; eq "$L: the undo command is in the section once, as a line of its own: $c" "$n" 1
  (( n == 1 )) || return 0
  UNDO_LN=${hits%%:*}
  prev=$(sed -n "$((UNDO_LN - 1))p" <<<"$s"); next=$(sed -n "$((UNDO_LN + 1))p" <<<"$s")
  eq "$L: the undo command is the whole of its bash block" "$prev|$next" '```bash|```'
  upto=$(head -n "$UNDO_LN" <<<"$s")
  hdr=$(grep -E '^\*\*Step ' <<<"$upto") || hdr=""
  out=$(tail -n1 <<<"$hdr")
  has "$L: the undo is an optional step, said to be for undoing the fold" '^\*\*Step [0-9]+ — [^*]+\*\* \(optional: [^)]*undo[^)]*\)$'
}

# ---- What tests/test-status-handoff.sh's morning_section builds, rebuilt here as it builds it ------------------------
commit_file() { printf '%s\n' "$3" > "$1/$2"; git -C "$1" add "$2"; git -C "$1" commit -qm "$2"; }
branch_at() {
  git -C "$1" switch -q -c "$2" "$3" || exit 2
  commit_file "$1" "${2//\//-}.txt" "synthetic work on $2"
  git -C "$1" switch -q "$3" || exit 2
}
run_file() {  # run_file <main> <base> <specs json> <tasks json>: into $2's base copy, $WORK/base-<mock>.json, via $1
  jq -n --arg base "$2" --argjson specs "$3" --argjson tasks "$4" '
    {schema: 1, id: "20261129T010000Z", created: "2026-11-29T01:00:00Z", base: $base, base_sha: null, refs_sha: null,
     approved: null, campaign: null, budget_seconds: 3600, used_seconds: 1800, retries: 3, max_usd: null, spent_usd: 0,
     heartbeat_seconds: 7200, delegation: "## May decide\nnaming\n## Must park\nschema\n", specs: $specs, tasks: $tasks,
     decisions: [], stop_reason: "everything in scope finished", stop_detail: null, finished_at: "2026-11-29T01:30:00Z",
     segment_started: null, session: null, restarts: 0, safety: null, log: [{at: "2026-11-29T01:00:00Z", text: "run created"}]}' \
    > "$1" || exit 2
}
spec_row() {
  jq -cn --arg s "$1" --arg t "$2" --arg b "$3" --arg e "$4" '{slug: $s, title: $t, ship: $b, from: null, scoped: false,
    finished: true, verify_line: "VERIFY full: PASS (1 steps)", evidence: (if $e == "-" then null else $e end), level: "LOW",
    change_report: null, partial: false}'
}
task_row() {
  jq -cn --arg s "$1" --arg i "$2" --arg b "$3" '{slug: $s, id: $i, goal: "synthetic goal", size: "S", deps: [], verify: null,
    status: "done", attempts: 1, failures: [], parked: null, branch: $b, verify_line: "VERIFY fast: PASS (1 steps)",
    started: "2026-11-29T01:05:00Z", finished: "2026-11-29T01:10:00Z"}'
}
MW_TITLE='Alpha "quoted" $HOME `tick` change'
declare -A ROOT=() BASEJ=() COMMITTED=() ON=()
build() {  # build <mock>: the scratch morning_section makes, its run file kept in $WORK/base-<mock>.json
  local m=$1 R specs tasks
  if [[ "$m" == web ]]; then
    R="$WORK/mw/repo"; new_git "$R" trunk
    mkdir -p "$R/.kit"; printf 'BASE_BRANCH=trunk\n' > "$R/.kit/mock.conf"
    printf '.agent/\n' >> "$R/.git/info/exclude"
    git -C "$R" add .kit; git -C "$R" commit -qm kit
    git init -q --bare "$WORK/mw/remote.git"; git -C "$R" remote add origin "$WORK/mw/remote.git"
    branch_at "$R" task/alpha-T1 trunk; git -C "$R" branch ship/alpha task/alpha-T1
    branch_at "$R" task/beta-T1 trunk; git -C "$R" branch ship/beta task/beta-T1
    specs=$(jq -sc . <<<"$(spec_row alpha "$MW_TITLE" ship/alpha .agent/evidence/ship/alpha.md; spec_row beta 'Beta change' ship/beta -)")
    tasks=$(jq -sc . <<<"$(task_row alpha T1 task/alpha-T1; task_row beta T1 task/beta-T1)")
  else
    R="$WORK/mws"; mkdir -p "$R/.wskit" "$R/src"; printf 'BASE_BRANCH=trunk\n' > "$R/.wskit/kit.conf"
    new_git "$R/src/pkga" trunk; new_git "$R/src/pkgb" trunk
    git init -q --bare "$WORK/mws-pkga.git"; git -C "$R/src/pkga" remote add origin "$WORK/mws-pkga.git"
    branch_at "$R/src/pkga" task/alpha-T1 trunk; git -C "$R/src/pkga" branch feature/alpha task/alpha-T1
    branch_at "$R/src/pkgb" task/alpha-T2 trunk; git -C "$R/src/pkgb" branch feature/alpha task/alpha-T2
    branch_at "$R/src/pkga" task/beta-T1 trunk; git -C "$R/src/pkga" branch feature/beta task/beta-T1
    specs=$(jq -sc . <<<"$(spec_row alpha "$MW_TITLE" feature/alpha .agent/evidence/feature/alpha.md; spec_row beta 'Beta change' feature/beta -)")
    tasks=$(jq -sc . <<<"$(task_row alpha T1 task/alpha-T1; task_row alpha T2 task/alpha-T2; task_row beta T1 task/beta-T1)")
  fi
  mkdir -p "$R/.agent/hawthorne"
  run_file "$WORK/base-$m.json" trunk "$specs" "$tasks"
  ROOT[$m]=$R BASEJ[$m]="$WORK/base-$m.json"
}
# variant <mock> <jq filter> [jq args...]: the base run file with the filter applied, as the run's file, and current set
variant() {
  local m=$1 f=$2 R; shift 2; R=${ROOT[$m]}
  jq "$@" "$f" "${BASEJ[$m]}" > "$R/.agent/hawthorne/run-20261129T010000Z.json" || bail "can't write the $m run file ($f)"
  printf '20261129T010000Z\n' > "$R/.agent/hawthorne/current"
}
report() {  # report <mock> <adapter>: hawthorne report there; the output in $out, the Morning actions section in $SEC
  # and, byte for byte (trailing blank lines included), in $WORK/sec.raw
  out=$(cd "${ROOT[$1]}" && KIT_ADAPTER="$2" "$HW" report 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne report (%s)\n%s\n' "$1" "$out"; fi
  msec "$out" > "$WORK/sec.raw"; SEC=$(cat "$WORK/sec.raw")
}
render_md() {  # render_md <mock> <adapter> <copy to>: renders run-<id>.md (by a halt, the same for every variant) and copies it
  local o; o=$(cd "${ROOT[$1]}" && KIT_ADAPTER="$2" HAWTHORNE_NOW=1893456000 "$HW" halt other --detail "the test renders the run" 2>&1) \
    || { out=$o; bad "fixture ($1): hawthorne halt renders the run file"; }
  cp "${ROOT[$1]}/.agent/hawthorne/run-20261129T010000Z.md" "$3" 2>/dev/null || : > "$3"
}
fixture_section() { awk -v m="$1" '/^@@ / { on = ($2 == m); next } on' "$FIX"; }

# The repos each mock's run names, with each one's start (its base) and its key in .starts
declare -A KEYS=()
KEYS[web]="." KEYS[workspace]="src/pkga src/pkgb"
repo_of() { if [[ "$2" == . ]]; then echo "${ROOT[$1]}"; else echo "${ROOT[$1]}/$2"; fi; }  # repo_of <mock> <key>

ON[web]=$(mkkit "$WORK/kits/web-on" web RUN_FOLD_FIXUPS=on)
ON[workspace]=$(mkkit "$WORK/kits/ws-on" workspace RUN_FOLD_FIXUPS=on)
COMMITTED[web]="$CORE/tests/mocks/web/kit/adapter.conf"
COMMITTED[workspace]="$CORE/tests/mocks/workspace/kit/adapter.conf"
REASON="the tree isn't clean: a.txt"

for m in web workspace; do
  build "$m"
  R=${ROOT[$m]}
  # starts on every spec, each repo's start at its base, as T6's task start writes it
  st='{}'
  for k in ${KEYS[$m]}; do
    st=$(jq -c --arg k "$k" --arg h "$(git -C "$(repo_of "$m" "$k")" rev-parse refs/heads/trunk)" '.[$k] = {sha: $h, at: "2026-11-29T01:05:00Z"}' <<<"$st")
  done
  ADD_STARTS='.specs |= map(. as $sp | .starts = ($st | map_values(. + {branch: $sp.ship})))'
  if [[ "$m" == web ]]; then ship=ship/alpha bship=ship/beta; else ship=feature/alpha bship=feature/beta; fi

  # ---- R11, the other side: no folds gives 0.4.0's Morning actions -----------------------------------------------
  fixture_section "$m" > "$WORK/fixture-$m.txt"
  if [[ -s "$WORK/fixture-$m.txt" ]]; then ok; else out=""; bad "fixture: morning-actions-0.4.0.txt has a section for $m"; fi
  variant "$m" '.'
  report "$m" "${COMMITTED[$m]}"; code "R11 ($m): hawthorne report runs on the hand-written run" 0
  norm "$WORK/sec.raw" > "$WORK/sec-$m-plain.txt"
  if cmp -s "$WORK/fixture-$m.txt" "$WORK/sec-$m-plain.txt"; then ok
  else out=$(diff "$WORK/fixture-$m.txt" "$WORK/sec-$m-plain.txt"); bad "fixture ($m): the rebuilt morning_section run gives the 0.4.0 section"; fi
  render_md "$m" "${COMMITTED[$m]}" "$WORK/md-$m-plain.md"
  for v in starts empty; do
    if [[ "$v" == starts ]]; then variant "$m" "$ADD_STARTS" --argjson st "$st"
    else variant "$m" "$ADD_STARTS | .specs |= map(.folds = [])" --argjson st "$st"; fi
    report "$m" "${COMMITTED[$m]}"; code "R11 ($m, $v): hawthorne report runs" 0
    norm "$WORK/sec.raw" > "$WORK/sec-$m-$v.txt"
    if cmp -s "$WORK/fixture-$m.txt" "$WORK/sec-$m-$v.txt"; then ok
    else out=$(diff "$WORK/fixture-$m.txt" "$WORK/sec-$m-$v.txt"); bad "R11 ($m): with starts added and $(if [[ "$v" == starts ]]; then echo "no folds"; else echo "folds: []"; fi), Morning actions is byte for byte morning-actions-0.4.0.txt's"; fi
    # R10, with neither a fold nor a refusal
    render_md "$m" "${COMMITTED[$m]}" "$WORK/md-$m-$v.md"
    out=$(cat "$WORK/md-$m-$v.md"); hasnt "R10 ($m, $v): no fold and no refusal: no ## Folds" '^## Folds'
    has "R10 ($m, $v): the run Markdown was rendered" '^## Scope$'
    if cmp -s "$WORK/md-$m-plain.md" "$WORK/md-$m-$v.md"; then ok
    else out=$(diff "$WORK/md-$m-plain.md" "$WORK/md-$m-$v.md"); bad "R10 ($m, $v): run-<id>.md is byte for byte the same run's without folds and starts"; fi
  done

  # ---- R10 and R11: one fold (two repos in the workspace) and one refusal ------------------------------------------
  declare -A BEF=() AFT=() BSH=() ASH=()
  fa='[]'
  for k in ${KEYS[$m]}; do
    r=$(repo_of "$m" "$k")
    AFT[$k]=$(git -C "$r" rev-parse "refs/heads/$ship")
    # the pre-fold sha: a real commit (no ref holds it), so git can shorten it
    BEF[$k]=$(git -C "$r" commit-tree -p "refs/heads/trunk" -m "synthetic pre-fold commit in $k" "refs/heads/$ship^{tree}") || bail "commit-tree in $r"
    BSH[$k]=$(git -C "$r" rev-parse --short "${BEF[$k]}") ASH[$k]=$(git -C "$r" rev-parse --short "${AFT[$k]}")
    fa=$(jq -c --arg k "$k" --arg b "$ship" --arg s "$(jq -r --arg k "$k" '.[$k].sha' <<<"$st")" --arg pre "${BEF[$k]}" --arg aft "${AFT[$k]}" \
      '. + [{repo: $k, branch: $b, start: $s, before: $pre, after: $aft, fixups: 2, outcome: "folded", reason: null, at: "2026-11-29T01:20:00Z"}]' <<<"$fa")
  done
  k1=${KEYS[$m]%% *}
  fb=$(jq -cn --arg k "$k1" --arg b "$bship" --arg s "$(jq -r --arg k "$k1" '.[$k].sha' <<<"$st")" --arg why "$REASON" \
    '[{repo: $k, branch: $b, start: $s, before: null, after: null, fixups: 0, outcome: "refused", reason: $why, at: "2026-11-29T01:21:00Z"}]')
  variant "$m" "$ADD_STARTS | .specs |= map(if .slug == \"alpha\" then .folds = \$fa elif .slug == \"beta\" then .folds = \$fb else . end)" \
    --argjson st "$st" --argjson fa "$fa" --argjson fb "$fb"

  # R10: the run Markdown
  render_md "$m" "${ON[$m]}" "$WORK/md-$m-fold.md"
  out=$(cat "$WORK/md-$m-fold.md")
  has "R10 ($m): a fold and a refusal: run-<id>.md has ## Folds" '^## Folds$'
  sl=$(lno "$out" '## Scope') fl=$(lno "$out" '## Folds')
  if (( sl > 0 && fl > sl )); then ok; else bad "R10 ($m): ## Folds comes after ## Scope (lines $sl, $fl)"; fi
  fs=$(foldsec "$WORK/md-$m-fold.md")
  for k in ${KEYS[$m]}; do
    out=$fs
    hl=$(grep -F -- "${BEF[$k]:0:7}" <<<"$fs") || hl=""
    eq "R10 ($m, $k): one line of ## Folds holds the fold's short before sha" "$(nlines "$hl")" 1
    out=$hl
    hasF "R10 ($m, $k): the fold's line has the short after sha" "${AFT[$k]:0:7}"
    hasF "R10 ($m, $k): the fold's line names the branch" "$ship"
    hasF "R10 ($m, $k): the fold's line has the count" "2 fixups"
    hasF "R10 ($m, $k): the fold's line names the spec" alpha
    [[ "$k" == . ]] || hasF "R10 ($m, $k): the fold's line names the repo" "$k"
    out=$fs
    hasntF "R10 ($m, $k): ## Folds holds no full before sha" "${BEF[$k]}"
    hasntF "R10 ($m, $k): ## Folds holds no full after sha" "${AFT[$k]}"
  done
  hl=$(grep -F -- "$REASON" <<<"$fs") || hl=""
  out=$fs; eq "R10 ($m): one line of ## Folds holds the refusal's reason" "$(nlines "$hl")" 1
  out=$hl; hasF "R10 ($m): the refusal's line names the spec" beta
  [[ "$m" == web ]] || hasF "R10 ($m): the refusal's line names the repo" "$k1"

  # R11: the morning report
  report "$m" "${ON[$m]}"; code "R11 ($m): hawthorne report runs with a fold and a refusal" 0
  lint "R11 ($m, a fold and a refusal)" "$SEC"
  alpha=$(specsec "$SEC" alpha) pl=$(prose "$(specsec "$SEC" alpha)")
  evl=$(lno "$alpha" 'Evidence: ')
  if [[ "$m" == web ]]; then kitl=$(lno "$alpha" "git push -u origin $ship"); else kitl=$(lno "$alpha" "wsctl review create --repo src/pkga --branch $ship"); fi
  if (( evl > 0 && kitl > 0 )); then ok; else out=$alpha; bad "fixture ($m): alpha's section has its Evidence line and the kit's push or review step"; fi
  for k in ${KEYS[$m]}; do
    r=$(repo_of "$m" "$k")
    h1=$(grep -F -- "${BSH[$k]}" <<<"$pl") || h1=""
    h2=$(grep -F -- "${ASH[$k]}" <<<"$h1") || h2=""
    out=$alpha; eq "R11 ($m, $k): one prose line has the fold's short before and after shas" "$(nlines "$h2")" 1
    out=$h2
    hasF "R11 ($m, $k): the fold's line has the count" "2 fixups"
    hasF "R11 ($m, $k): the fold's line names the branch" "$ship"
    [[ "$k" == . ]] || hasF "R11 ($m, $k): the fold's line names the repo" "$k"
    fl=$(lno "$alpha" "$h2")
    if (( fl > evl )); then ok; else out=$alpha; bad "R11 ($m, $k): the fold's line comes after the Evidence line"; fi
    undo_ok "R11 ($m, $k)" "$alpha" "git -C $r branch -f $ship ${BSH[$k]}"
    if (( UNDO_LN > fl && UNDO_LN < kitl )); then ok; else out=$alpha; bad "R11 ($m, $k): the undo step comes after the fold's line and before the kit's push or review step (lines $fl, $UNDO_LN, $kitl)"; fi
    if [[ "$k" == src/pkgb ]]; then
      ll=$(lno "$alpha" "git diff trunk...$ship")
      if (( UNDO_LN > 0 && UNDO_LN < ll )); then ok; else out=$alpha; bad "R11 ($m, $k): the undo step comes before that repo's local review step"; fi
    fi
    out=$SEC
    hasntF "R11 ($m, $k): the report holds no full before sha" "${BEF[$k]}"
    hasntF "R11 ($m, $k): the report holds no full after sha" "${AFT[$k]}"
  done
  bl=$(grep -E -- ' branch -f ' <<<"$SEC") || bl=""
  out=$SEC; eq "R11 ($m): one undo command per repo that folded, and none for the refusal" "$(nlines "$bl")" "$(wc -w <<<"${KEYS[$m]}")"
  # The refusal: one prose line, no step. Beta's part without that line is 0.4.0's, step numbers aside.
  beta=$(specsec "$SEC" beta)
  hl=$(grep -F -- "$REASON" <<<"$beta") || hl=""
  out=$beta; eq "R11 ($m): one line of beta's section holds the refusal's reason" "$(nlines "$hl")" 1
  out=$hl
  has "R11 ($m): the refusal's line says the fixups are still on the branch" 'still'
  hasF "R11 ($m): the refusal's line names the branch" "$bship"
  rl=$(lno "$beta" "$REASON") s1=$(lno "$beta" '**Step ')
  if (( rl > 0 && rl < s1 )); then ok; else out=$beta; bad "R11 ($m): the refusal's line comes before beta's first step"; fi
  if (( rl > 0 )); then
    got=$(sed "${rl}d" <<<"$beta" | renum)
    printf '%s\n' "$got" > "$WORK/beta-$m.raw"; got=$(norm "$WORK/beta-$m.raw")
    want=$(specsec "$(cat "$WORK/fixture-$m.txt")" beta | renum)
    if [[ "$got" == "$want" ]]; then ok
    else out=$(diff <(printf '%s\n' "$want") <(printf '%s\n' "$got")); bad "R11 ($m): the refusal adds only its line: beta's section without it is 0.4.0's (step numbers aside)"; fi
  fi
done

# =====================================================================================================================
# R11, the undo works: a real fold on the web mock (as tests/test-hawthorne-fold.sh makes one), then its step's command
# =====================================================================================================================
export STUB_LOG="$WORK/stub.log" STUB_DIR="$WORK/stub"
mkdir -p "$STUB_DIR"
cp "$CORE/tests/stub-claude.sh" "$WORK/bin/claude"
printf '%s\n' '#!/usr/bin/env bash' 'echo "VERIFY ${1:-fast}: PASS (1 steps)"' > "$WORK/bin/mock-verify"
chmod +x "$WORK/bin/claude" "$WORK/bin/mock-verify"
printf '%s\n' '{"sandbox": {"enabled": true}}' > "$HOME/.claude/settings.json"
printf '## May decide\nReversible naming and layout, inside the spec.\n## Must park\nSchema, auth, new dependencies.\n' > "$WORK/deleg.md"
SLUG=fold-demo SHIP=ship/fold-demo A=${ON[web]} P="$WORK/real" NOW=1893456000
hw() {
  NOW=$((NOW + 60))
  out=$(cd "$P" && env KIT_ADAPTER="$A" HAWTHORNE_NOW="$NOW" "$HW" "$@" 2>&1); rc=$?
  if (( SHOW )); then printf '\n$ hawthorne %s\n%s\nexit %s\n' "$*" "$out" "$rc"; fi
  return 0
}
cmt() {  # cmt <repo> <file> <line> <subject>: append a line to a file and commit it
  printf '%s\n' "$3" >> "$1/$2"
  if ! git -C "$1" add -- "$2" || ! git -C "$1" commit -q -m "$4"; then bail "can't commit in $1"; fi
}
new_git "$P" trunk; mkdir -p "$P/.kit" "$P/src"
printf 'BASE_BRANCH=trunk\n' > "$P/.kit/mock.conf"; printf 'export const one = 1;\n' > "$P/src/app.js"
printf '.agent/\n.claude/worktrees/\n' > "$P/.git/info/exclude"
git -C "$P" add -A; git -C "$P" commit -qm kit
mkdir -p "$P/docs/specs/$SLUG"
printf '# %s\n\nSomething small.\n' "$SLUG" > "$P/docs/specs/$SLUG/requirements.md"
printf '# Plan\n\n## Tasks\n### T1\n- `goal`: the first part\n- `verify`: `true`\n\n## Task index\n| id | size | deps | milestones | goal |\n|---|---|---|---|---|\n| T1 | S | - | - | the first part |\n' > "$P/docs/specs/$SLUG/plan.md"
(cd "$P" && KIT_ADAPTER="$A" "$KS" init "$SLUG" >/dev/null 2>&1 && KIT_ADAPTER="$A" "$KS" sync "$SLUG" >/dev/null 2>&1 \
  && KIT_ADAPTER="$A" "$KS" set "$SLUG" phase approved >/dev/null 2>&1) || bail "can't set up and approve $SLUG"
git -C "$P" add -A; git -C "$P" commit -qm "spec $SLUG"
hw preflight "$SLUG"; code "fixture (real fold): preflight passes" 0
hw init "$SLUG" --budget 1h --delegation-file "$WORK/deleg.md"; code "fixture (real fold): init makes the run" 0
git -C "$P" switch -q -c "$SHIP" || bail "can't make $SHIP"
hw task "$SLUG" T1 start; code "fixture (real fold): T1 starts" 0
cmt "$P" a.txt alpha-1 "add alpha"; cmt "$P" b.txt beta-1 "add beta"; cmt "$P" c.txt gamma-1 "add gamma"
cmt "$P" a.txt alpha-2 "fixup! add alpha"; cmt "$P" b.txt beta-2 "fixup! add beta"
PRE=$(git -C "$P" rev-parse "refs/heads/$SHIP")
hw fold "$SLUG"; code "fixture (real fold): hawthorne fold folds two fixups" 0
POST=$(git -C "$P" rev-parse "refs/heads/$SHIP")
J="$P/.agent/hawthorne/run-$(cat "$P/.agent/hawthorne/current").json"
eq "fixture (real fold): its record has the before and after shas" \
  "$(jq -r --arg s "$SLUG" '.specs[] | select(.slug == $s) | .folds[0] | "\(.outcome) \(.before) \(.after)"' "$J" 2>&1)" "folded $PRE $POST"
hw task "$SLUG" T1 "done" --branch "$SHIP" --verify-line 'VERIFY fast: PASS (1 steps)'; code "fixture (real fold): T1 is done" 0
out=$(cat "${J%.json}.md" 2>&1)
has "R10 (real fold): run-<id>.md has ## Folds" '^## Folds$'
fs=$(foldsec "${J%.json}.md"); out=$fs
hasF "R10 (real fold): with the short before sha" "${PRE:0:7}"
hasF "R10 (real fold): and the short after sha" "${POST:0:7}"
hasF "R10 (real fold): and the count" "2 fixups"
hw report; code "R11 (real fold): hawthorne report runs" 0
SEC=$(msec "$out")
lint "R11 (real fold)" "$SEC"
psh=$(git -C "$P" rev-parse --short "$PRE") qsh=$(git -C "$P" rev-parse --short "$POST")
sp=$(specsec "$SEC" "$SLUG"); pl=$(prose "$sp")
h1=$(grep -F -- "$psh" <<<"$pl") || h1=""
h2=$(grep -F -- "$qsh" <<<"$h1") || h2=""
out=$sp; eq "R11 (real fold): one prose line has the short before and after shas" "$(nlines "$h2")" 1
out=$h2; hasF "R11 (real fold): with the count" "2 fixups"
UNDO="git -C $P branch -f $SHIP $psh"
undo_ok "R11 (real fold)" "$sp" "$UNDO"
kl=$(lno "$sp" "git diff trunk...$SHIP")
if (( UNDO_LN > 0 && UNDO_LN < kl )); then ok; else out=$sp; bad "R11 (real fold): the undo step comes before the kit's review step"; fi
# The step's command, run as the user would: with the ship branch not checked out
git -C "$P" switch -q trunk || bail "can't switch to trunk"
if (( UNDO_LN > 0 )); then
  read -ra words <<<"$(sed -n "${UNDO_LN}p" <<<"$sp")"
  out=$("${words[@]}" 2>&1); rc=$?
  code "R11 (real fold): the undo step's command runs" 0
fi
eq "R11 (real fold): the undo puts $SHIP back at the before sha" "$(git -C "$P" rev-parse "refs/heads/$SHIP")" "$PRE"

# =====================================================================================================================
# R15: the skill, with on (scratch copies) and as the mocks are committed
# =====================================================================================================================
for m in web workspace; do
  plain=$(mkkit "$WORK/copy-$m" "$m")
  on=$(mkkit "$WORK/kits/skill-on-$m" "$m" RUN_FOLD_FIXUPS=on)
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$plain" "$KI" render "$CORE/skills/hawthorne/SKILL.md" "$WORK/out/$m-off.md" 2>&1); rc=$?
  code "R15 ($m): the skill renders as the mock is committed" 0
  out=$(cd "$WORK/scratch" && KIT_ADAPTER="$on" "$KI" render "$CORE/skills/hawthorne/SKILL.md" "$WORK/out/$m-on.md" 2>&1); rc=$?
  code "R15 ($m): the skill renders with on" 0
  sum=$(norm "$WORK/out/$m-off.md" | sha256sum) || exit 2
  want=$(awk -v n="$m/skills/hawthorne/SKILL.md" '$2 == n { print $1 }' "$SUMS")
  if [[ -n "$want" ]]; then ok; else out=""; bad "fixture: render-0.4.0.sha256 has a line for $m/skills/hawthorne/SKILL.md"; fi
  eq "R15 ($m): as committed, the skill's render has render-0.4.0.sha256's sum" "${sum%% *}" "$want"
  d=$(diff "$WORK/out/$m-off.md" "$WORK/out/$m-on.md"); hunks=$(grep -E '^[0-9]' <<<"$d") || hunks=""
  out=$d; eq "R15 ($m): on only adds lines, in one place" "$(nlines "$hunks")" 1
  if [[ "$hunks" =~ ^([0-9]+)a[0-9]+(,[0-9]+)?$ ]]; then
    ok; at=${BASH_REMATCH[1]}
    upto=$(head -n "$at" "$WORK/out/$m-off.md"); nextl=$(sed -n "$((at + 1))p" "$WORK/out/$m-off.md")
    tl=$(lno "$upto" '`complete: true`')
    out="after line $at: $nextl"
    if (( tl > 0 )) && grep -qF -- '`complete: false`' <<<"$nextl"; then ok; else bad "R15 ($m): the lines come right after the complete: true bullet"; fi
  else
    bad "R15 ($m): on's change is an addition (diff: $hunks)"
  fi
  added=$(grep -E '^> ' <<<"$d" | cut -c3- | tr '\n' ' ' | tr -s ' ') || added=""
  ver=$(KIT_ADAPTER="$on" "$KI" get AGENT_VERIFIER 2>/dev/null)
  out=$added
  hasF "R15 ($m): the fix round commits each fix as fixup! <subject>" 'fixup! <'
  has "R15 ($m): hawthorne fold, before the verifier" "hawthorne fold[^.]*before[^.]*${ver}|before[^.]*${ver}[^.]*hawthorne fold"
  has "R15 ($m): on exit 3" 'exit 3'
  has "R15 ($m): the fixups are kept" '[Kk]eep[^.]*fixup'
  has "R15 ($m): a refused fold isn't a park" "(not|isn't|never|no) a park"
  out=$(grep -n '{{' "$WORK/out/$m-on.md") || out=""; eq "R15 ($m): no {{ is left in the on render" "$out" ""
done

# =====================================================================================================================
# R18: the known limits in release-notes.md
# =====================================================================================================================
if [[ ! -d "$CORE/docs/specs" ]]; then
  echo "# SKIP R18: no $CORE/docs/specs (a vendored core), so release-notes.md isn't here"
else
  RN="$CORE/docs/specs/core-hawthorne-fold/release-notes.md"
  if [[ -f "$RN" ]]; then ok; else out=""; bad "R18: $RN exists"; fi
  # One bullet a line: a "- " line and the indented lines that continue it
  bullets=$(awk '/^- / { if (b != "") print b; b = $0; next } /^[ \t]+[^ \t]/ && b != "" { sub(/^[ \t]+/, " "); b = b $0; next } { if (b != "") print b; b = "" } END { if (b != "") print b }' "$RN" 2>/dev/null)
  limit() {  # limit <label> <ERE>...: some bullet matches every ERE (any case)
    local L=$1 b x; shift
    while IFS= read -r b; do
      for x in "$@"; do grep -qiE -- "$x" <<<"$b" || continue 2; done
      ok; return 0
    done <<<"$bullets"
    out=$bullets; bad "R18: release-notes.md names a known limit: $L"
  }
  limit "raw-rebase spellings HW_GIT shares with the push entry" 'rebase' '(HW_GIT|spelling)' 'push'
  limit "a short sha of twelve or more characters can be redacted" 'sha' '(twelve|12)' 'redact'
  limit "a worktree-mode run never folds" 'worktree' "(never|not|n't|can't|cannot)[^.]*fold"
fi

finish
