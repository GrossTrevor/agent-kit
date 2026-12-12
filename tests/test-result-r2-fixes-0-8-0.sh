#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # jq programs, $ref values and step snippets are literal text: nothing may expand
# Review r2's four findings on S4 (core-0-8-0-lean T11, tasks.md T10: R17, R18, R19, R20; design.md §5). Calls the core
# by path; semgrep, gitleaks, bwrap, codex and the Claude CLI are stubs first on PATH; both mocks' kits are copied to
# $WORK and used through KIT_ADAPTER; every document is synthetic, written into $WORK; no git history is read.
#   - R17: a passing run (a child bash that sources lib/verify/*.sh as the driver does, then one step and finish) whose
#     step label holds one control character, for each of 0x01-0x1f (31 labels: a bash string can't hold NUL, B-106):
#     the result file is written, kit-info result-check exits 0, and .steps[0].label comes back whole.
#   - R18: the same labels on a failing step: the result's summary is the one printed VERIFY line with each control
#     character as a space, result-check exits 0, and the step's label still comes back whole.
#   - R17-R18 control: for every run above, stdout, stderr and the exit status equal a scratch core copy's whose
#     av_result is a no-op appended to its run.sh (step timings read as one value, the copy's path as the core's).
#   - R19: scratch core copies whose steps' $ref is #/$defs/step/properties (exit 2, naming it, no problem line), a
#     pointer whose decoded name isn't a key of $defs (exit 2), and pointers whose ~1 and ~0 decode to a key of $defs, or
#     #/$defs/step itself: those check as the shipped schema does (exit 0 on a valid document, 1 and the same problem
#     lines on a broken one).
#   - R20: 01, +1, 1., .5 and -01 as a value in an otherwise valid document exit 2, "isn't one JSON document"; the same
#     text inside strings checks (exit 0); -0, 0, 10, 1.0, 1e5, 1E+2, 0.5e-3 and -1.5 as numbers where the schema
#     allows one check as their values say (never exit 2).
# SHOW=1 prints each run. KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd -P "$WORK" && pwd)
export TMPDIR="$WORK/tmp"; mkdir -p "$TMPDIR" || exit 2
export CORE
KI="$CORE/bin/kit-info"

# ---- Stubs -----------------------------------------------------------------------------------------------------------
CLI_NAME="clau""de"
for t in semgrep gitleaks bwrap codex "$CLI_NAME"; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
for t in semgrep gitleaks bwrap codex "$CLI_NAME"; do
  got=$(command -v "$t"); eq "the stub $t is first on PATH" "$got" "$WORK/bin/$t"
done

# ---- The kits: both mocks copied to $WORK ----------------------------------------------------------------------------
KW="$WORK/kits/web/kit"; KS="$WORK/kits/ws/kit"
mkdir -p "$KW" "$KS" || exit 2
cp -R "$CORE/tests/mocks/web/kit/." "$KW/" && cp -R "$CORE/tests/mocks/workspace/kit/." "$KS/" || exit 2

# ---- The control: a scratch core copy whose writer is a no-op --------------------------------------------------------
CTL="$WORK/ctl"
mkdir -p "$CTL" || exit 2
for d in bin lib VERSION; do cp -R "$CORE/$d" "$CTL/" || exit 2; done
printf '\n%s\n' 'av_result() { :; }   # test-result-r2-fixes-0-8-0: the control writes no result file' >> "$CTL/lib/verify/run.sh"

# h.sh <root> <snippet>: sources the driver's libraries from $CORE as bin/agent-verify does, then runs the snippet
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
SN="$WORK/snips"; mkdir -p "$SN" || exit 2
printf '%s\n' 'step extra "$STEP_LABEL" true' 'finish' > "$SN/pass.sh"
printf '%s\n' 'step extra "$STEP_LABEL" false' 'finish' > "$SN/fail.sh"

got=$(cd "$WORK" && CORE="$CTL" KIT_ADAPTER="$KW/adapter.conf" bash -c '
  set -uo pipefail; ROOT=$PWD; MODE=fast; VERBOSE=0; ALL=0; ACCEPT=0; ARG=""; LOGDIR="$PWD/ctl-probe"; mkdir -p "$LOGDIR"
  . "$CORE/lib/adapter.sh"; . "$CORE/lib/common.sh"; . "$CORE/lib/kit-common.sh"
  for f in "$CORE"/lib/verify/*.sh; do . "$f"; done
  declare -f av_result' 2>&1)
eq "the control's av_result is the appended no-op" "$(tr -s ' \n' ' ' <<<"$got")" "av_result () { : } "

# hrun <core> <root> <pass|fail> <label> <tag>: one run; stdout and stderr in $OUTD/<tag>.out and .err, exit in HRC
OUTD="$WORK/out"; mkdir -p "$OUTD" || exit 2
HRC=0
hrun() {
  ( CORE=$1 STEP_LABEL=$4 KIT_ADAPTER=$CA exec bash "$H" "$2" "$SN/$3.sh" ) > "$OUTD/$5.out" 2> "$OUTD/$5.err" < /dev/null
  HRC=$?
  if (( SHOW )); then printf '\n$ (%s) %s run [exit %s]\n' "$3" "$1" "$HRC"; cat "$OUTD/$5.out" "$OUTD/$5.err"; fi
  return 0
}
normed() {  # normed <file> [ctl]: the text with step timings as one value and the control's path as the core's
  local t
  t=$(sed -E 's/ [0-9]+s$/ <n>s/' "$1")
  [[ "${2:-}" != ctl ]] || t=${t//"$CTL"/"$CORE"}
  printf '%s' "$t"
}

# ---- R17, R18 and their control, on both mocks -----------------------------------------------------------------------
declare -A FAILS_17=() FAILS_18=() FAILS_CTL=()
for mock in web ws; do
  if [[ $mock == web ]]; then CA="$KW/adapter.conf"; else CA="$KS/adapter.conf"; fi
  for (( i = 1; i < 32; i++ )); do
    hex=""; printf -v hex '%02x' "$i"
    ch=""; printf -v ch '%b' "\\x$hex"
    label="lbl a${ch}b"
    for kind in pass fail; do
      CN="$mock $kind, label with 0x$hex"
      R="$WORK/runs/$mock-$kind-$hex"; mkdir -p "$R" || exit 2
      f0=$fail
      hrun "$CORE" "$R" "$kind" "$label" real
      rrc=$HRC
      out=$(cat "$OUTD/real.out" "$OUTD/real.err"); rc=$rrc
      if [[ $kind == pass ]]; then code "$CN: the run passes" 0; else code "$CN: the run fails" 1; fi
      RES="$R/.agent/logs/fast-result.json"
      if [[ -f "$RES" ]]; then
        ok
        run "$KI" result-check "$RES"
        code "$CN: kit-info result-check accepts the result file" 0
        eq "$CN: .steps[0].label comes back whole" "$(jq -j '.steps[0].label' "$RES" 2>&1; printf x)" "${label}x"
        if [[ $kind == fail ]]; then
          eq "$CN (R18): the summary is one line, the control character a space" \
            "$(jq -j '.summary' "$RES" 2>&1; printf x)" 'VERIFY fast: FAIL — at "lbl a b"x'
          eq "$CN (R18): the verdict is fail" "$(jq -r '.verdict' "$RES" 2>&1)" "fail"
        else
          eq "$CN: the summary is the pass line" "$(jq -r '.summary' "$RES" 2>&1)" "VERIFY fast: PASS (1 steps)"
        fi
      else
        out=$(cat "$OUTD/real.err"); bad "$CN: the result file is written"
      fi
      if (( fail > f0 )); then
        if [[ $kind == pass ]]; then FAILS_17[$hex]=1; else FAILS_18[$hex]=1; fi
      fi
      # the control: the same run on the copy whose writer is a no-op, in the same root
      f0=$fail
      hrun "$CTL" "$R" "$kind" "$label" ctl
      eq "$CN (control): the exit status equals the control's" "$rrc" "$HRC"
      eq "$CN (control): stdout equals the control's" "$(normed "$OUTD/real.out")" "$(normed "$OUTD/ctl.out" ctl)"
      eq "$CN (control): stderr equals the control's" "$(normed "$OUTD/real.err")" "$(normed "$OUTD/ctl.err" ctl)"
      if (( fail > f0 )); then FAILS_CTL[$mock-$kind-$hex]=1; fi
    done
  done
done
if (( ${#FAILS_17[@]} + ${#FAILS_18[@]} + ${#FAILS_CTL[@]} > 0 )); then
  printf '# R17 labels failing (hex): %s\n' "$(printf '%s\n' "${!FAILS_17[@]}" | LC_ALL=C sort | tr '\n' ' ')"
  printf '# R18 labels failing (hex): %s\n' "$(printf '%s\n' "${!FAILS_18[@]}" | LC_ALL=C sort | tr '\n' ' ')"
  printf '# control runs differing: %d\n' "${#FAILS_CTL[@]}"
fi

# ---- R19: the schema's $ref ------------------------------------------------------------------------------------------
D="$WORK/docs"; mkdir -p "$D" || exit 2
GOOD="$D/good.json"; BADDOC="$D/bad-step.json"
printf '%s\n' '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"ok","findings":[],"steps":[{"label":"a","kind":"test","status":"ok"}]}' > "$GOOD"
printf '%s\n' '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"ok","findings":[],"steps":[{"status":"nonsense","extra":1}]}' > "$BADDOC"
run "$KI" result-check "$GOOD"
code "R19 control: the shipped schema accepts the good document" 0
run "$KI" result-check "$BADDOC"
code "R19 control: the shipped schema refuses the broken step" 1
SHIPPED_BAD=$out
if [[ -n "$SHIPPED_BAD" ]]; then ok; else bad "R19 control: the shipped schema prints the broken step's problems"; fi

copy_core() {  # copy_core <name> <jq program>: a scratch core whose schema is the shipped one through the program
  c="$WORK/c-$1"
  mkdir -p "$c" && cp -R "$CORE/bin" "$CORE/lib" "$CORE/VERSION" "$c/" || exit 2
  jq "$2" < "$CORE/lib/result/schema.json" > "$c/lib/result/schema.json" || exit 2
}
# refused: exit 2 naming the $ref, and no problem line, for the good and the broken document alike
for spec in \
  'props|.properties.steps.items["$ref"] = "#/$defs/step/properties"|#/$defs/step/properties' \
  'nodef|.properties.steps.items["$ref"] = "#/$defs/a~1b"|#/$defs/a~1b' \
  'literal|.["$defs"]["a~1b"] = .["$defs"].step | .properties.steps.items["$ref"] = "#/$defs/a~1b"|#/$defs/a~1b' \
  'order|.["$defs"]["a/b"] = .["$defs"].step | .properties.steps.items["$ref"] = "#/$defs/a~01b"|#/$defs/a~01b'; do
  name=${spec%%|*}; rest=${spec#*|}; prog=${rest%|*}; ref=${rest##*|}
  copy_core "$name" "$prog"
  for doc in "$GOOD" "$BADDOC"; do
    run "$c/bin/kit-info" result-check "$doc"
    code "R19 ($name, \$ref $ref, ${doc##*/}): exits 2" 2
    if grep -qF -- "$ref" <<<"$out"; then ok; else bad "R19 ($name, \$ref $ref, ${doc##*/}): names the \$ref"; fi
    if grep -qE '^\.[^ ]*: ' <<<"$out"; then bad "R19 ($name, \$ref $ref, ${doc##*/}): prints no problem line"; else ok; fi
  done
done
# followed: checks as the shipped schema does
for spec in \
  'step|.properties.steps.items["$ref"] = "#/$defs/step"|#/$defs/step' \
  'slash|.["$defs"]["a/b"] = .["$defs"].step | .properties.steps.items["$ref"] = "#/$defs/a~1b"|#/$defs/a~1b' \
  'tilde|.["$defs"]["a~b"] = .["$defs"].step | .properties.steps.items["$ref"] = "#/$defs/a~0b"|#/$defs/a~0b' \
  'tilde1|.["$defs"]["a~1b"] = .["$defs"].step | .properties.steps.items["$ref"] = "#/$defs/a~01b"|#/$defs/a~01b'; do
  name=${spec%%|*}; rest=${spec#*|}; prog=${rest%|*}; ref=${rest##*|}
  copy_core "$name" "$prog"
  run "$c/bin/kit-info" result-check "$GOOD"
  code "R19 ($name, \$ref $ref): a valid document checks, exit 0" 0
  run "$c/bin/kit-info" result-check "$BADDOC"
  code "R19 ($name, \$ref $ref): the broken step checks, exit 1" 1
  eq "R19 ($name, \$ref $ref): the same problem lines as the shipped schema" "$out" "$SHIPPED_BAD"
done

# ---- R20: number forms -----------------------------------------------------------------------------------------------
IN="$WORK/in"; mkdir -p "$IN" || exit 2
doc_line() {  # doc_line <file> <title JSON> <line value text>: a verify document with one advisory finding
  printf '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"ok","findings":[{"status":"advisory","title":%s,"source":"synthetic","line": %s}],"steps":[]}\n' "$2" "$3" > "$1"
}
doc_line "$IN/base.json" '"t"' 7
run "$KI" result-check "$IN/base.json"
code "R20 control: the document with line 7 checks" 0
for v in 01 +1 1. .5 -01; do
  doc_line "$IN/bad.json" '"t"' "$v"
  run "$KI" result-check "$IN/bad.json"
  code "R20: $v as a value exits 2" 2
  if grep -qF "isn't one JSON document" <<<"$out"; then ok; else bad "R20: $v as a value: says it isn't one JSON document"; fi
  # right after a string that ends in an escaped backslash, and one that holds an escaped quote
  doc_line "$IN/bad2.json" '"t\\"' "$v"
  run "$KI" result-check "$IN/bad2.json"
  code "R20: $v after a string ending in an escaped backslash exits 2" 2
  doc_line "$IN/bad3.json" '"say \"01\" then"' "$v"
  run "$KI" result-check "$IN/bad3.json"
  code "R20: $v after a string holding an escaped quote exits 2" 2
done
# the same text inside strings
printf '%s\n' '{"schema":"agent-kit-result/1","kind":"verify","verdict":"pass","summary":"01 +1 1. .5 -01","findings":[{"status":"advisory","title":"x\" 01 +1 1. .5 -01 \"y","source":"synthetic","line": 3}],"steps":[{"label":"-01","kind":"+1","status":"ok","log":".5 1."}]}' > "$IN/strings.json"
run "$KI" result-check "$IN/strings.json"
code "R20: 01, +1, 1., .5 and -01 inside strings check, exit 0" 0
for v in 01 +1 1. .5 -01; do
  doc_line "$IN/str.json" "\"$v\"" 2
  run "$KI" result-check "$IN/str.json"
  code "R20: \"$v\" as a whole string checks, exit 0" 0
done
# valid number forms: never exit 2; each checks as its value says (line is an integer of at least 1)
for spec in '-0|1' '0|1' '10|0' '1.0|0' '1e5|0' '1E+2|0' '0.5e-3|1' '-1.5|1'; do
  v=${spec%|*}; want=${spec#*|}
  doc_line "$IN/num.json" '"t"' "$v"
  run "$KI" result-check "$IN/num.json"
  if [[ "$rc" != 2 ]]; then ok; else bad "R20: $v is a JSON number, not exit 2"; fi
  code "R20: $v checks as its value says" "$want"
done

finish
