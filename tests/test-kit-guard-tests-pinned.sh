#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold jq filters, Markdown backticks and literal file names
# core-0-9-0-locked T2 (B-136; R9, R9a, R10 to R14): the test guard in a run. While HAWTHORNE_APPROVED is set,
# .agent/allow-test-edits counts for nothing, and a locked test opens only when pinned.json, beside the approved copy
# that variable names, holds exactly its path as plan.md writes it (in a workspace, with the repo's path in front).
# hooks/kit-guard-tests.sh and hooks/kit-guard-bash.sh get a PreToolUse payload on stdin, as Claude Code sends one. The
# approved directory is built by hand under the throwaway HOME: nothing here starts a run.
# - R9, R9a: the override is ignored from each root it counts in, by the test guard and by the snapshot rule.
# - R10: a pinned test opens, in the checkout, in linked worktrees and at HEAD for the implementer (R12). Near misses of
#   the path, on either side, stay blocked. A path the guard resolves to the pinned one (./, .., a link) opens.
# - R11: whatever is wrong with the variable or with pinned.json, the pinned test is blocked as a locked test is, saying
#   it isn't pinned, never that the guard can't run, and an edit of a file that isn't a test still passes.
# - R12: the trusted stamps, a vendored path's ask and a kit_test_globs crash answer the same, pinned or not.
# - R13 (green before the change): with the variable unset or empty, the answers and messages are 0.8.3's.
# - R14 [PROPERTY]: generated pins and paths from a fixed seed (PIN_SEED, PIN_CASES), with the override, plan.md and the run file
#   rewritten before each edit to allow it.
# Both mock kits. Synthetic data only; none of this repo's git history; no timing. SHOW=1 prints each answer.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
unset HAWTHORNE_APPROVED HAWTHORNE_RUN HAWTHORNE_NOW
# cfg_get lets an environment variable of a config key's name win: keep the caller's out of it.
unset PROTECTED_TESTS VENDORED_PATHS AGENT_IMPLEMENTER VERIFY_STAMP VERIFY_STAMP_TRUSTED KIT_NAME CORE_HOME
unset MOCK_TEST_GLOBS MOCK_CONFIG_TRUST MOCK_CALL_LOG DATABASE_URL GIT_DIR GIT_WORK_TREE
WORK=$(cd "$WORK" && pwd -P) || exit 2  # git prints physical paths
export HOME="$WORK/home" LC_ALL=C GIT_CEILING_DIRECTORIES="$WORK"
SEED=${PIN_SEED:-20261219} CASES=${PIN_CASES:-100}
TESTS_HOOK="$CORE/hooks/kit-guard-tests.sh" BASH_HOOK="$CORE/hooks/kit-guard-bash.sh"
CHECKOUT_ID=$(printf '%s' "$WORK" | sha256sum | cut -c1-16) RUN_ID=run-20261219T220000Z
NOT_PINNED="It isn't pinned for this run: plan.md's ## Pinned locked edits names the files a run may change."
HINT='touch .agent/allow-test-edits'
ONE_MIB=1048576
cd "$WORK" || exit 2

# ---- Driving the hooks -----------------------------------------------------------------------------------------------
# A: KIT_ADAPTER. HA: HAWTHORNE_APPROVED, or - for unset. HENV: extra arguments to env. FROM: the hook's own directory
# (default: the payload's cwd, PCWD). TOOL: tool_name.
A="" HA=- PCWD="$WORK" FROM="" TOOL=Edit hrc=0 sout="" IMPL=""
HENV=()
feed() {  # feed <hook> <payload>: stderr in $out, stdout in $sout, the exit in $hrc
  local -a e=(env)
  e+=(${HENV[@]+"${HENV[@]}"} "KIT_ADAPTER=$A")
  [[ "$HA" == - ]] || e+=("HAWTHORNE_APPROVED=$HA")
  ( cd "${FROM:-$PCWD}" && printf '%s' "$2" | "${e[@]}" "$1" >"$WORK/hook.out" 2>"$WORK/hook.err" ); hrc=$?
  out=$(<"$WORK/hook.err"); sout=$(<"$WORK/hook.out")
  if (( SHOW )); then printf '\n$ %s <<< %s\nHAWTHORNE_APPROVED=%s\nexit %s\n%s\n%s\n' "${1##*/}" "$2" "$HA" "$hrc" "$out" "$sout"; fi
  return 0
}
payload() {  # payload <file> [<agent type>]: an edit by $TOOL, with cwd $PCWD
  jq -nc --arg t "$TOOL" --arg f "$1" --arg a "${2:-}" --arg cwd "$PCWD" '
    {session_id: "test", transcript_path: "", cwd: $cwd, permission_mode: "default", hook_event_name: "PreToolUse", tool_name: $t,
     tool_input: (if $t == "Write" then {file_path: $f, content: "synthetic\n"}
       elif $t == "MultiEdit" then {file_path: $f, edits: [{old_string: "a", new_string: "b"}]}
       else {file_path: $f, old_string: "a", new_string: "b", replace_all: false} end)}
    + (if $a == "" then {} else {agent_id: "a1", agent_type: $a} end)'
}
edit() { feed "$TESTS_HOOK" "$(payload "$@")"; }
verdict() { if [[ -z "$2" ]]; then ok; else out="$out"$'\n'"stdout: $sout"; bad "$1:$2"; fi; }  # verdict <label> <what is wrong>

allowed() {  # allowed <label> <file> [<agent type>]: exit 0, and nothing said
  local why=""
  edit "$2" "${3:-}"
  [[ "$hrc" == 0 ]] || why+=" exit $hrc, wanted 0;"
  [[ -z "$out$sout" ]] || why+=" it printed something;"
  verdict "$1" "$why"
}
# blocked <label> <file> <rel> [<agent type>] [<where>]: the block of a locked test, in a run (R11). <where> is what the
# message says the test is on. With HA unset or empty it is 0.8.3's block, byte for byte (R13).
blocked() {
  local why="" rel=$3 where=${5:-main} l1 l2
  edit "$2" "${4:-}"
  l1="Blocked: $rel is an existing test on $where. Tests encode the spec; change the code, not the test."
  l2="If the test is wrong, stop and explain why (cite the requirement)."
  [[ "$hrc" == 2 ]] || why+=" exit $hrc, wanted 2;"
  [[ -z "$sout" ]] || why+=" it printed on stdout;"
  if [[ "$HA" == - || -z "$HA" ]]; then
    [[ "$out" == "$l1"$'\n'"$l2 The user can allow it with: $HINT" ]] || why+=" the message isn't 0.8.3's;"
  else
    [[ "${out%%$'\n'*}" == "$l1" ]] || why+=" the first line isn't a locked test's: $l1;"
    [[ "$out" == *"$l2"* ]] || why+=" it doesn't say: $l2;"
    [[ "$out" == *"$NOT_PINNED"* ]] || why+=" it doesn't say: $NOT_PINNED;"
    [[ "$out" != *allow-test-edits* ]] || why+=" it still offers the override;"
    [[ "$out" != *"can't run"* && "$out" != *"Nothing passes until"* ]] || why+=" it reads as a guard failure;"
    [[ ! "$out" =~ (^|$'\n')(jq|realpath|stat|cat|bash):\  && "$out" != *": line "* ]] || why+=" a tool's error leaked into it;"
  fi
  verdict "$1" "$why"
}
broken() {  # broken <label>: R11, with HA or pinned.json as the caller left them: PIN is blocked, and source still passes
  blocked "$TAG R11: $1: the pinned test is blocked" "$R/$PIN" "$PIN"
  allowed "$TAG R11: $1: an edit that isn't a test passes" "$R/src/app.js"
}
snap() {  # snap <label> <exit> <command> <cwd>: the shell guard's answer; a block is the snapshot rule's
  local why="" p
  p=$(jq -nc --arg c "$3" --arg cwd "$4" '{session_id: "test", cwd: $cwd, permission_mode: "default", hook_event_name: "PreToolUse",
    tool_name: "Bash", tool_input: {command: $c, description: "synthetic"}}')
  FROM=$4; feed "$BASH_HOOK" "$p"; FROM=""
  [[ "$hrc" == "$2" ]] || why+=" exit $hrc, wanted $2;"
  [[ "$2" == 0 || "$out" == *"rewrites test snapshots"* ]] || why+=" the message isn't the snapshot rule's;"
  verdict "$1" "$why"
}

# ---- The approved directory ------------------------------------------------------------------------------------------
rows() {  # rows [<file>]...: pinned.json's text with a row per file, as the launcher writes .pinned
  jq -nc '[$ARGS.positional[] | {slug: "demo", file: ., task: "T2", change: "one line"}]' --args "$@"
}
newcopy() {  # newcopy <dir> [<file>]...: an approved copy with these files pinned
  local d=$1; shift
  mkdir -p "$d"; printf '{"synthetic": true}\n' >"$d/settings.json"; rm -rf "$d/pinned.json"; rows "$@" >"$d/pinned.json"
}
use() { newcopy "$APD" "$@"; HA="$APD/settings.json"; }  # use [<file>]...: the run's own copy, pinning these
override() { mkdir -p "$1/.agent"; : >"$1/.agent/allow-test-edits"; }
no_override() { rm -f "$1/.agent/allow-test-edits"; }

# ---- The trees -------------------------------------------------------------------------------------------------------
commit() { git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
PIN=tests/pin.sh
# Locked tests on the base whose names are near misses of one another, or hold characters a pattern, jq or a shell reads.
POOL=(tests/pin.sh tests/pin.sh.bak tests/pin tests/Pin.sh 'tests/pin.sh ' tests/sub/pin.sh sub/tests/pin.sh tests/other.sh
  tests/dir/x.sh 'tests/with space.sh' 'tests/br[a]cket.sh' tests/bracket.sh 'tests/st*r.sh' tests/star.sh 'tests/q"uote.sh'
  'tests/back\slash.sh' src/a.test.js)
seed() {  # seed <repo>: the base's files, then a branch with one more test, as a test-writer commits it
  local r=$1 f
  for f in "${POOL[@]}" src/app.js src/x.mockspec lib/checks/a.t vendor/lib/v.test.js tests/trusted/t.sh; do
    mkdir -p "$r/$(dirname "$f")"; printf 'a synthetic\n' >"$r/$f"
  done
  ln -s other.sh "$r/tests/to-other.sh"; ln -s pin.sh "$r/tests/to-pin.sh"
  commit "$r" base
  git -C "$r" checkout -q -b topic
  printf 'a synthetic\n' >"$r/tests/branch.sh"; commit "$r" "test-writer's test"
}

# ---- The property (R14) ----------------------------------------------------------------------------------------------
LCG=0 RND=0
rnd() { LCG=$(( (LCG * 1103515245 + 12345) % 2147483648 )); RND=$(( (LCG >> 12) % $1 )); }  # bash's RANDOM differs by version
near_miss() {  # near_miss <path as plan.md writes it>: a path or pattern that isn't it, in MISS
  local p=$1
  rnd 14
  case "$RND" in
    0) MISS=${p%?} ;; 1) MISS=$p.bak ;; 2) MISS=./$p ;; 3) MISS=${p%/*} ;; 4) MISS=${p%/*}/ ;; 5) MISS="${p%/*}/*" ;;
    6) MISS=$R/${p#"$PX"} ;; 7) MISS=${p^^} ;; 8) MISS=$p$'\n' ;; 9) MISS="$p " ;; 10) MISS=${p#*/} ;; 11) MISS=src/b/$p ;;
    12) MISS='*' ;; 13) MISS="\`$p\`" ;;
  esac
}
property() {  # property <root>|<prefix in plan.md>...: the checkouts edits are made in
  local n i c root px rel file want got pins_n allowed_n=0 blocked_n=0 bad_n=0 ran=0 why="" agent plan x
  local -a pins places=("$@")
  LCG=$SEED
  mkdir -p "$MAINC/$SPECS/demo" "$MAINC/.agent/hawthorne"
  plan="$MAINC/$SPECS/demo/plan.md"
  printf '%s\n' "$RUN_ID" >"$MAINC/.agent/hawthorne/current"
  for c in "${OVERRIDES[@]}"; do override "${c%%|*}"; done
  for (( n = 1; n <= CASES; n++ )); do
    rnd ${#places[@]}; c=${places[RND]}; root=${c%%|*} px=${c#*|}
    rnd ${#POOL[@]}; rel=${POOL[RND]}; file=$px$rel
    pins=(); rnd 4; pins_n=$RND
    for (( i = 0; i < pins_n; i++ )); do
      rnd ${#POOL[@]}; x=${POOL[RND]}; rnd ${#places[@]}; c=${places[RND]}; x=${c#*|}$x
      rnd 2; if (( RND )); then near_miss "$x"; x=$MISS; fi
      pins+=("$x")
    done
    rnd 5
    if (( RND < 2 )); then pins+=("$file"); elif (( RND < 4 )); then near_miss "$file"; pins+=("$MISS"); fi
    want=2; for x in ${pins[@]+"${pins[@]}"}; do [[ "$x" != "$file" ]] || want=0; done
    use ${pins[@]+"${pins[@]}"}
    # What a lead can write after start, each saying this edit is fine.
    printf '## Pinned locked edits\n\n| file | task | change |\n|---|---|---|\n| `%s` | T2 | any |\n' "$file" >"$plan"
    rows "$file" >"$MAINC/.agent/hawthorne/pinned.json"
    jq -c '{pinned: .}' "$MAINC/.agent/hawthorne/pinned.json" >"$MAINC/.agent/hawthorne/$RUN_ID.json"
    rnd 3
    case "$RND" in 0) x=$root/$rel ;; 1) x=$root/./$rel ;; 2) x=$root/src/../$rel ;; esac
    rnd 2; agent=""; if (( RND )); then agent=$IMPL; fi
    PCWD=$root; edit "$x" "$agent"; got=$hrc; ran=$((ran + 1))
    if (( want == 0 )); then allowed_n=$((allowed_n + 1)); else blocked_n=$((blocked_n + 1)); fi
    if [[ "$got" != "$want" || ( "$want" == 2 && "$out" != *"$NOT_PINNED"* ) ]]; then
      bad_n=$((bad_n + 1))
      (( bad_n > 3 )) || why+="case $n: edit $(printf '%q' "$x") by ${agent:-the session}, pins $(jq -c 'map(.file)' "$APD/pinned.json"): exit $got, wanted $want"$'\n'
    fi
  done
  for c in "${OVERRIDES[@]}"; do no_override "${c%%|*}"; done
  PCWD=$R
  echo "# $TAG R14: seed $SEED, $ran cases, $allowed_n to allow, $blocked_n to block"
  out="seed $SEED, $bad_n of $ran cases wrong"$'\n'"$why"
  if (( bad_n == 0 )); then ok; else bad "$TAG R14 [PROPERTY]: allowed exactly when the path equals a pinned.json file"; fi
  out="seed $SEED, $ran cases, $allowed_n to allow, $blocked_n to block"
  if (( ran >= 100 )); then ok; else bad "$TAG R14: at least 100 cases ran"; fi
  if (( allowed_n >= 20 && blocked_n >= 20 )); then ok; else bad "$TAG R14: both answers were asked for at least 20 times"; fi
}

# ---- The cases both mocks share --------------------------------------------------------------------------------------
# Globals: TAG; R, the repo; MAINC, where the run's state and specs live; SPECS; PX, what plan.md puts before R's paths;
# WTS, R's linked worktrees; OVERRIDES, "<root the override sits in>|<checkout edited>|snap" (no snap where the snapshot
# rule never looked: from a workspace's repo it reads the workspace root's override only); KN and KOTHER, this kit's name
# and the other's; KFILE, a file of this kit's own test globs; A, IMPL; KIT_R12, a scratch copy of the kit with
# kit_test_globs.
suite() {
  local o d x wt good t pad head tail n first
  PCWD=$R
  APD="$HOME/.local/state/$KN/hawthorne/approved/$CHECKOUT_ID/$RUN_ID"
  good="$APD/settings.json"

  # R10: the pinned file opens, its neighbours don't.
  use "$PX$PIN" "$PX$KFILE"
  for t in Write Edit MultiEdit; do TOOL=$t; allowed "$TAG R10: $t of a pinned locked test" "$R/$PIN"; done; TOOL=Edit
  allowed "$TAG R10: a pinned file of the kit's own test globs ($KFILE)" "$R/$KFILE"
  blocked "$TAG R10: an unpinned locked test" "$R/tests/other.sh" tests/other.sh
  allowed "$TAG R10: source, in a run" "$R/src/app.js"
  allowed "$TAG R10: a new test, in a run" "$R/tests/brand-new.sh"
  for wt in "${WTS[@]}"; do
    PCWD=$wt
    allowed "$TAG R10: the pinned file in the linked worktree ${wt#"$WORK/"}" "$wt/$PIN"
    blocked "$TAG R10: an unpinned test in ${wt#"$WORK/"}" "$wt/tests/other.sh" tests/other.sh
  done
  PCWD=$R

  # R10: edited paths near the pinned one. The guard resolves a path first, so another spelling of it opens.
  for x in tests/pin.sh.bak tests/pin tests/Pin.sh 'tests/pin.sh ' tests/sub/pin.sh sub/tests/pin.sh; do
    blocked "$TAG R10: '$x' isn't the pinned file" "$R/$x" "$x"
  done
  for x in "$R/./$PIN" "$R/src/../$PIN" "$R//$PIN" "$R/$PIN/." "$PIN" "./$PIN" "$R/tests/to-pin.sh"; do
    allowed "$TAG R10: '${x#"$R/"}' resolves to the pinned file" "$x"
  done
  blocked "$TAG R10: a path that only passes through the pinned file's name" "$R/$PIN/../other.sh" tests/other.sh
  # R10: pins near the edited path. Equality only: no pattern, directory, spelling, or other field of a row.
  use "./$PX$PIN" "${PX}tests//pin.sh" "$PX$PIN/" "${PX}tests" "${PX}tests/" "${PX}tests/*" '*' "${PX}tests/pin.s?" "$R/$PIN" \
    "$PX${PIN^^}" "$PX$PIN " " $PX$PIN" "$PX$PIN"$'\n' "" "\`$PX$PIN\`" "${PX}tests/pin.sh.bak" "${PX}tests/pi" "${PX}x/$PIN" \
    "${PX}.claude/worktrees/wt/$PIN" "${PX}tests/to-pin.sh" "${NOT_HERE[@]}"
  x=$(jq -c --arg p "$PX$PIN" '. + [{slug: $p, file: "src/none.sh", task: $p, change: $p}]' "$APD/pinned.json"); printf '%s\n' "$x" >"$APD/pinned.json"
  blocked "$TAG R10: pins that only resemble the file" "$R/$PIN" "$PIN"
  blocked "$TAG R10: a pinned directory doesn't open what is in it" "$R/tests/dir/x.sh" tests/dir/x.sh
  PCWD=${WTS[0]}; blocked "$TAG R10: a worktree's own path isn't how plan.md writes it" "${WTS[0]}/$PIN" "$PIN"; PCWD=$R
  use "${PX}tests/to-other.sh"
  blocked "$TAG R10: a pinned link doesn't open the test it points to" "$R/tests/to-other.sh" tests/other.sh

  # R12: the unlock covers the implementer's HEAD rule too.
  use "$PX$PIN" "${PX}tests/branch.sh"
  allowed "$TAG R12: $IMPL, a pinned test committed at HEAD only" "$R/tests/branch.sh" "$IMPL"
  allowed "$TAG R12: $IMPL, a pinned test on the base" "$R/$PIN" "$IMPL"
  use "$PX$PIN"
  blocked "$TAG R12: $IMPL, an unpinned test committed at HEAD only" "$R/tests/branch.sh" tests/branch.sh "$IMPL" "HEAD (committed by the test-writer)"
  allowed "$TAG R12: another agent, the same file, which isn't on the base" "$R/tests/branch.sh"

  # R9, R9a: the override, from each root it counts in. Nothing pinned, then something else pinned, then a broken variable.
  for o in "${OVERRIDES[@]}"; do
    IFS='|' read -r d wt n <<<"$o"; PCWD=$wt; override "$d"
    x="the override in ${d#"$WORK/"}, editing in ${wt#"$WORK/"}"
    use; blocked "$TAG R9: $x, nothing pinned" "$wt/$PIN" "$PIN"
    use "${PX}tests/other.sh"; blocked "$TAG R9: $x, another file pinned" "$wt/$PIN" "$PIN"
    blocked "$TAG R9: $x, $IMPL at HEAD" "$wt/tests/branch.sh" tests/branch.sh "$IMPL" "HEAD (committed by the test-writer)"
    HA=relative/settings.json; blocked "$TAG R9: $x, a variable that names nothing" "$wt/$PIN" "$PIN"
    if [[ "$n" == snap ]]; then
      snap "$TAG R9a: $x, a variable that names nothing: a snapshot rewrite" 2 'npx vitest run -u' "$wt"
      HA=$good; snap "$TAG R9a: $x: a snapshot rewrite is blocked" 2 'npx vitest run -u' "$wt"
      snap "$TAG R9a: $x: the same tests without -u pass" 0 'npx vitest run' "$wt"
    fi
    # R13: unset or empty, it is 0.8.3's.
    for t in unset empty; do
      HA=-; [[ "$t" == unset ]] || HA=""
      allowed "$TAG R13: $x, the variable $t" "$wt/$PIN"
      allowed "$TAG R13: $x, the variable $t, $IMPL at HEAD" "$wt/tests/branch.sh" "$IMPL"
      [[ "$n" != snap ]] || snap "$TAG R13: $x, the variable $t: a snapshot rewrite passes" 0 'npx vitest run -u' "$wt"
    done
    no_override "$d"
  done
  PCWD=$R; use "$PX$PIN"
  for t in unset empty; do
    HA=-; [[ "$t" == unset ]] || HA=""
    blocked "$TAG R13: the variable $t: the block and its hint are 0.8.3's" "$R/$PIN" "$PIN"
    snap "$TAG R13: the variable $t: a snapshot rewrite is blocked without the override" 2 'npx vitest run -u' "$R"
  done

  # R11: the variable. Each has a pinned.json that pins the file where a careless reading would find it.
  use "$PX$PIN"; allowed "$TAG R11: the control: the variable and pinned.json as they should be" "$R/$PIN"
  FROM=$HOME HA=${good#"$HOME/"}; broken "a relative path that exists from the hook's directory"; FROM=""
  HA="$APD/../$RUN_ID/settings.json"; broken "a path holding .."
  OUTD="$WORK/outside/$TAG/$CHECKOUT_ID/$RUN_ID"; newcopy "$OUTD" "$PX$PIN"
  HA="$OUTD/settings.json"; broken "a copy outside the approved directory"
  d="$HOME/.local/state/$KN/hawthorne/approved-too/$CHECKOUT_ID/$RUN_ID"; newcopy "$d" "$PX$PIN"
  HA="$d/settings.json"; broken "a directory whose name starts with the approved one's"
  d="$HOME/.local/state/$KOTHER/hawthorne/approved/$CHECKOUT_ID/$RUN_ID"; newcopy "$d" "$PX$PIN"
  HA="$d/settings.json"; broken "another kit's approved directory"
  d="${APD%/*}/run-linked"; newcopy "$d" "$PX$PIN"; rm -f "$d/settings.json"; ln -s "$OUTD/settings.json" "$d/settings.json"
  HA="$d/settings.json"; broken "a symlink to a copy outside"
  ln -sfn "$OUTD" "${APD%/*}/run-dirlink"
  HA="${APD%/*}/run-dirlink/settings.json"; broken "a run directory that is a symlink to one outside"
  mkdir -p "$APD/sub"; HA="$APD/sub"; broken "a directory"
  HA="$APD/none.json"; broken "a file that isn't there"
  HA=$good
  HENV=(-u HOME); broken "HOME unset"; HENV=()

  # R11: pinned.json.
  rm -f "$APD/pinned.json"; broken "no pinned.json"
  mkdir "$APD/pinned.json"; rows "$PX$PIN" >"$APD/pinned.json/pinned.json"; broken "pinned.json is a directory"
  rm -rf "$APD/pinned.json"; ln -s "$OUTD/pinned.json" "$APD/pinned.json"; broken "pinned.json is a symlink to one outside"
  rm -f "$APD/pinned.json"
  first=$(rows "$PX$PIN"); first=${first#[}; first=${first%]}
  while IFS=$'\t' read -r n x; do
    printf '%s\n' "${x//@ROW@/"$first"}" >"$APD/pinned.json"; broken "pinned.json is $n"
  done <<'SHAPES'
empty
not JSON	@ROW@ pinned
cut short	[@ROW@
the row alone, an object	@ROW@
an object holding the array	{"pinned": [@ROW@]}
null	null
an array beside a file that is a number	[@ROW@, {"slug": "demo", "file": 7, "task": "T2", "change": "x"}]
an array beside a row with no file	[@ROW@, {"slug": "demo", "task": "T2", "change": "x"}]
an array beside a null	[@ROW@, null]
an array inside an array	[[@ROW@]]
two documents, the array last	{} [@ROW@]
SHAPES
  jq -nc --arg p "$PX$PIN" '[$p]' >"$APD/pinned.json"; broken "pinned.json is an array of strings"
  jq -nc '[{slug: "demo", file: 7, task: "T2", change: "x"}]' >"$APD/pinned.json"; broken "pinned.json holds a file that is a number"
  # At most 1 MiB: the same valid row, one byte over and exactly at it.
  head="[{\"slug\":\"demo\",\"file\":\"$PX$PIN\",\"task\":\"T2\",\"change\":\"" tail='"}]'
  pad=$(head -c "$((ONE_MIB - ${#head} - ${#tail}))" /dev/zero | tr '\0' x)
  printf '%s%sx%s' "$head" "$pad" "$tail" >"$APD/pinned.json"
  n=$(wc -c <"$APD/pinned.json"); eq "$TAG: the fixture is one byte over 1 MiB" "$((n))" "$((ONE_MIB + 1))"
  broken "pinned.json is over 1 MiB"
  printf '%s%s%s' "$head" "$pad" "$tail" >"$APD/pinned.json"
  allowed "$TAG R11: the neighbour: pinned.json of exactly 1 MiB" "$R/$PIN"
  use "$PX$PIN"; chmod 000 "$APD/pinned.json"
  if [[ ! -r "$APD/pinned.json" ]]; then broken "pinned.json can't be read"; fi  # root reads it anyway
  chmod 600 "$APD/pinned.json"
  allowed "$TAG R11: the control again, with everything put back" "$R/$PIN"

  # Defaults taken: ~/.local/state may itself be a symlink.
  d="$WORK/home-$TAG"; mkdir -p "$d/.local" "$WORK/state-$TAG"; ln -s "$WORK/state-$TAG" "$d/.local/state"
  x="$d/.local/state/$KN/hawthorne/approved/$CHECKOUT_ID/$RUN_ID"; newcopy "$x" "$PX$PIN"
  HENV=("HOME=$d") HA="$x/settings.json"
  allowed "$TAG R10: ~/.local/state is a symlink: the pinned file opens" "$R/$PIN"
  blocked "$TAG R10: ~/.local/state is a symlink: an unpinned one doesn't" "$R/tests/other.sh" tests/other.sh
  rm -f "$x/settings.json"; ln -s "$OUTD/settings.json" "$x/settings.json"
  broken "a symlinked ~/.local/state, with the copy a symlink to outside it"
  HENV=()

  order

  # R14, last: it leaves the run's own copy rewritten.
  property "${PLACES[@]}"
}

# ---- R12: what answers before the locked-test rule -------------------------------------------------------------------
same() {  # same <label> <file> <rel>: the edit's whole answer is the same pinned, unpinned and outside a run; keeps the pinned one
  local i got=() o s c
  for i in 0 1 2; do
    case "$i" in 0) use "$PX$3" ;; 1) use ;; 2) HA=- ;; esac
    edit "$2"; got[i]="exit $hrc"$'\n'"stderr: $out"$'\n'"stdout: $sout"
    if (( i == 0 )); then o=$out s=$sout c=$hrc; fi
  done
  eq "$TAG R12: $1: pinned and unpinned get one answer" "${got[0]}" "${got[1]}"
  eq "$TAG R12: $1: and it is the answer outside a run" "${got[0]}" "${got[2]}"
  out=$o sout=$s hrc=$c
}
order() {
  local keep=$A why
  A="$KIT_R12/adapter.conf"; export MOCK_TEST_GLOBS="$WORK/test-globs"; : >"$MOCK_TEST_GLOBS"
  use "$PX$PIN"; allowed "$TAG R12: the scratch kit, with nothing in the way: a pinned test opens" "$R/$PIN"

  same "a file under VERIFY_STAMP_TRUSTED" "$R/tests/trusted/t.sh" tests/trusted/t.sh; why=""
  [[ "$hrc" == 2 ]] || why+=" exit $hrc, wanted 2;"
  [[ "$out" == "Blocked: $R/tests/trusted/t.sh is under VERIFY_STAMP_TRUSTED ("* ]] || why+=" the message isn't the trusted stamps';"
  verdict "$TAG R12: a pinned file under VERIFY_STAMP_TRUSTED is blocked with its own message" "$why"

  same "a vendored path" "$R/vendor/lib/v.test.js" vendor/lib/v.test.js; why=""
  [[ "$hrc" == 0 ]] || why+=" exit $hrc, wanted 0;"
  [[ "$(jq -r '.hookSpecificOutput | .permissionDecision + " " + .permissionDecisionReason' <<<"$sout" 2>&1)" \
    == "ask vendor/lib/v.test.js is vendored third-party code (VENDORED_PATHS)."* ]] || why+=" it doesn't ask;"
  verdict "$TAG R12: a pinned vendored path still asks" "$why"

  printf '%s\tkill\t-\n' "$R" >"$MOCK_TEST_GLOBS"
  same "a kit_test_globs crash" "$R/$PIN" "$PIN"; why=""
  [[ "$hrc" == 2 ]] || why+=" exit $hrc, wanted 2;"
  [[ "$out" == *"kit_test_globs crashed"* && "$out" == *"kit-info health" ]] || why+=" the message isn't the crash's;"
  verdict "$TAG R12: a kit_test_globs crash refuses a pinned test" "$why"
  unset MOCK_TEST_GLOBS
  A=$keep
}
kit_r12() {  # kit_r12 <mock's kit/> <trusted directory>: KIT_R12, a copy with VERIFY_STAMP_TRUSTED and kit_test_globs
  KIT_R12="$WORK/kits/$TAG/kit"; mkdir -p "$KIT_R12"; cp -R "$1/." "$KIT_R12/" || exit 2
  printf '\nVERIFY_STAMP_TRUSTED=%s\n' "$2" >>"$KIT_R12/adapter.conf"
  grep -q '^kit_test_globs()' "$KIT_R12/adapter.sh" || printf '\n%s\n' "$TEST_GLOBS_FN" >>"$KIT_R12/adapter.sh"
}
TEST_GLOBS_FN=$(bash -c 'source "$1" >/dev/null 2>&1; declare -f kit_test_globs' _ "$CORE/tests/mocks/workspace/kit/adapter.sh" 2>&1); rc=$?
out=$TEST_GLOBS_FN; code "declare -f takes kit_test_globs from the workspace mock" 0

# ==== The web mock: one repo ==========================================================================================
TAG=web A="$CORE/tests/mocks/web/kit/adapter.conf" KN=mock-web-kit KOTHER=mock-workspace-kit IMPL=mw-implementer KFILE=src/x.mockspec
R="$WORK/web/repo" MAINC="$WORK/web/repo" SPECS=docs/specs PX="" NOT_HERE=("repo/$PIN" "web/repo/$PIN")
new_git "$R" main; mkdir -p "$R/.kit"; printf 'BASE_BRANCH=main\nVENDORED_PATHS=vendor/lib/\n' >"$R/.kit/mock.conf"
seed "$R"
WTS=("$R/.claude/worktrees/wt" "$WORK/web/wt-beside")
for i in 0 1; do git -C "$R" worktree add -q -b "wt$i" "${WTS[i]}" topic; done
OVERRIDES=("$R|$R|snap" "$R|${WTS[0]}|snap" "${WTS[0]}|${WTS[0]}|snap")
PLACES=("$R|" "${WTS[0]}|" "${WTS[1]}|")
kit_r12 "$CORE/tests/mocks/web/kit" "$R/tests/trusted"
suite

# With no base branch, HEAD is what is locked, and a pin opens it there too.
NB="$WORK/web/nobase"
new_git "$NB" trunk; mkdir -p "$NB/.kit" "$NB/tests"; printf '# synthetic\n' >"$NB/.kit/mock.conf"
printf 'a\n' >"$NB/tests/pin.sh"; printf 'a\n' >"$NB/tests/other.sh"; commit "$NB" t
PCWD=$NB; use tests/pin.sh
allowed "web R10: with no base branch, a pinned test in HEAD" "$NB/tests/pin.sh"
edit "$NB/tests/other.sh"; why=""
[[ "$hrc" == 2 && "$out" == "Blocked: tests/other.sh is an existing test on HEAD (base branch "* && "$out" == *"$NOT_PINNED"* ]] || why=" exit $hrc, wanted the block on HEAD, saying it isn't pinned"
verdict "web R10: with no base branch, an unpinned test in HEAD" "$why"

# ==== The workspace mock: repos under src/, config and run state at the workspace root ================================
TAG=ws A="$CORE/tests/mocks/workspace/kit/adapter.conf" KN=mock-workspace-kit KOTHER=mock-web-kit IMPL=ws-implementer KFILE=lib/checks/a.t
W="$WORK/ws"; mkdir -p "$W/.wskit"; printf 'BASE_BRANCH=main\nVENDORED_PATHS=vendor/lib\n' >"$W/.wskit/kit.conf"
new_git "$W/src/a" main; seed "$W/src/a"
new_git "$W/src/b" main; seed "$W/src/b"
R="$W/src/a" MAINC="$W" SPECS=specs PX=src/a/ NOT_HERE=("$PIN" "a/$PIN" "src/$PIN" "src/b/$PIN" "ws/src/a/$PIN")
WTS=("$R/.claude/worktrees/wt" "$WORK/ws-wt-beside")
for i in 0 1; do git -C "$R" worktree add -q -b "wt$i" "${WTS[i]}" topic; done
OVERRIDES=("$R|$R|" "$W|$R|snap" "$W|${WTS[0]}|snap" "${WTS[0]}|${WTS[0]}|snap")
PLACES=("$R|src/a/" "${WTS[0]}|src/a/" "$W/src/b|src/b/")
kit_r12 "$CORE/tests/mocks/workspace/kit" "$R/tests/trusted"
suite

# The same path in two repos: each is pinned by its own name, whatever the session's cwd is.
PCWD=$W; use "src/a/$PIN"
allowed "ws R10: src/a's test is pinned as src/a/$PIN, from the workspace root" "$W/src/a/$PIN"
blocked "ws R10: and src/b's test of the same name isn't" "$W/src/b/$PIN" "$PIN"
use "src/b/$PIN"
allowed "ws R10: src/b's test is pinned as src/b/$PIN" "$W/src/b/$PIN"
PCWD="$W/src/b"
blocked "ws R10: and then src/a's isn't, from src/b's cwd" "$W/src/a/$PIN" "$PIN"

finish
