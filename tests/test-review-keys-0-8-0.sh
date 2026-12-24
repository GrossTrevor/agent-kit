#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the backticks are the templates' Markdown, matched as text, never expanded
# The second opinion's three adapter keys, SECOND_OPINION_NAME, SECOND_OPINION_CMD and SECOND_OPINION_ASK_CMD
# (core-0-8-0-review T4, tasks.md T3: R2-R6, R16, R18). Renders agents/reviewer.md, skills/decide/SKILL.md and
# skills/formal-model/SKILL.md with the core's kit-info by path ("$CORE/bin/kit-info render <template> <out>"), with
# KIT_ADAPTER on scratch copies of both mocks' kits (tests/mocks/web, tests/mocks/workspace). A scratch adapter is
# the mock's adapter.conf without its SECOND_OPINION_ lines, plus the case's own (the web mock's three are replaced,
# never doubled). Runs from $WORK, outside any repo; semgrep, gitleaks, bwrap, codex and the Claude CLI are stubs
# first on PATH, so nothing reaches the network or a model. Synthetic data only.
#   - R2: at the defaults the reviewer holds `codex review --base <base>` and `Codex second opinion: NOT RUN`, and
#     /decide and /formal-model `codex exec "<prompt>"` with their prompts; the keys left out, or written as their
#     defaults, render byte for byte what the committed adapter renders.
#   - R3 [PROPERTY]: 200 cases (fixed seed, printed on failure, REVIEW_KEYS_SEED overrides it), half on each mock, set
#     all three keys to a name and commands from a safe alphabet (letters, digits, -, space; <base>, <repo> and
#     <prompt> placed), never holding codex. No render holds codex in any case, and each render is the default
#     render with Codex's commands and name replaced by the configured ones: everything else is byte-identical.
#     The three templates render in one call per case (concatenated, which the R2 section shows renders the same).
#   - R4: SECOND_OPINION_CMD empty: the NONE line, no command, the description without a second opinion;
#     SECOND_OPINION_ASK_CMD empty: /decide's "configures no second opinion" line, no formal-model audit line, no
#     REVIEW.md run in the reviewer.
#   - R5: the once-per-repo line is in the workspace mock's reviewer only, and only with a command set.
#   - R16: step 7's .json sentence and `kit-info result-check` are in every reviewer render.
#   - R6: `kit-info health --no-verify` prints exactly one `FAIL adapter SECOND_OPINION_…` line naming the key for
#     each bad value, exits 1, and is otherwise the valid output line for line; the defaults, both mocks as they
#     are, all three keys empty and the allowed placeholders print no such line and change nothing.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P)
KI="$CORE/bin/kit-info"
unset SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD
for t in semgrep gitleaks bwrap codex claude node make; do  # node and make are the mocks' REQUIRED_TOOLS
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
cd "$WORK" || exit 2
mkdir -p "$WORK/r" "$WORK/prop" || exit 2

REV="$CORE/agents/reviewer.md"
DEC="$CORE/skills/decide/SKILL.md"
FM="$CORE/skills/formal-model/SKILL.md"
KEY_OUT='@@KEY_OUT-DEFAULT@@'   # set_keys: leave this key out of the adapter, so the core's default applies
D_NAME='Codex'
D_CMD='codex review --base <base>'
D_ASK='codex exec --skip-git-repo-check "<prompt>"'
MARK_DEC='@@@@ review-keys: decide @@@@'
MARK_FM='@@@@ review-keys: formal-model @@@@'
ALL="$WORK/all.tpl"   # the three templates in one file, for one render a property case
{ cat "$REV"; printf '%s\n' "$MARK_DEC"; cat "$DEC"; printf '%s\n' "$MARK_FM"; cat "$FM"; } > "$ALL" || exit 2

# The texts the spec pins (pinned-text.md), as they render.
P_REVIEW='`Review the diff against <base> per REVIEW.md. Report only bugs you can demonstrate.`'
P_UNCOMMITTED='`Review the uncommitted changes per REVIEW.md. Report only bugs you can demonstrate.`'
P_DECIDE='`Read D-<n> in <path to decisions.md> and the files it cites. Which option would you pick, and what would make you wrong? Cite files.`'
P_FM='`Read formal/<area>. For each invariant, say whether it captures the requirement it cites, and how it could be vacuous.`'
WS_LINE='   In this workspace, run it once per changed repo, with that repo'"'"'s path as `<repo>`.'
NONE_STEP='5. This kit configures no second opinion (`SECOND_OPINION_CMD` is empty): write'
NONE_LINE='   `Second opinion: NONE (not configured)` in the review file.'
DEC_NONE='- When the options are close, say that this kit configures no second opinion (`SECOND_OPINION_ASK_CMD` is empty).'
JSON_LINE='   Then write the same review as JSON beside it: the review file'"'"'s path with its extension replaced by `.json`,'
CHECK_RUN='Run `kit-info result-check <that file>` and fix'

hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text: $2)"; else ok; fi; }
no_codex() { if grep -qi codex <<<"$out"; then bad "$1 (holds codex: $(grep -ni codex <<<"$out" | head -n 3))"; else ok; fi; }

kit_copy() {  # kit_copy <name> <mock: web|workspace>: $WORK/kits/<name>/kit, the mock's kit unchanged; prints adapter.conf
  local d="$WORK/kits/$1/kit"
  rm -rf "$WORK/kits/$1"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || return 2
  printf '%s\n' "$d/adapter.conf"
}
# The mocks' adapters without their SECOND_OPINION_ lines (the web mock has three, the workspace mock none).
BASE_web=$(grep -v '^SECOND_OPINION_' "$CORE/tests/mocks/web/kit/adapter.conf") || exit 2
BASE_workspace=$(grep -v '^SECOND_OPINION_' "$CORE/tests/mocks/workspace/kit/adapter.conf") || exit 2
got=$(grep -c '^SECOND_OPINION_' "$CORE/tests/mocks/web/kit/adapter.conf")
eq "fixture: the web mock's adapter sets the three keys" "$got" 3
got=$(grep -c '^SECOND_OPINION_' "$CORE/tests/mocks/workspace/kit/adapter.conf")
eq "fixture: the workspace mock's adapter sets none of them" "$got" 0
set_keys() {  # set_keys <adapter.conf> <mock> <name> <cmd> <ask>: the mock's adapter with these three lines; $KEY_OUT leaves one out
  local base
  case "$2" in web) base=$BASE_web ;; workspace) base=$BASE_workspace ;; *) return 2 ;; esac
  {
    printf '%s\n' "$base"
    [[ "$3" == "$KEY_OUT" ]] || printf 'SECOND_OPINION_NAME=%s\n' "$3"
    [[ "$4" == "$KEY_OUT" ]] || printf 'SECOND_OPINION_CMD=%s\n' "$4"
    [[ "$5" == "$KEY_OUT" ]] || printf 'SECOND_OPINION_ASK_CMD=%s\n' "$5"
  } > "$1"
}
render_to() {  # render_to <adapter.conf> <template> <out>: $rc is kit-info's exit
  KIT_ADAPTER="$1" "$KI" render "$2" "$3" 2>"$3.err" </dev/null; rc=$?
  if (( SHOW )); then printf '\n$ kit-info render %s (%s)\nexit %s\n' "$2" "$1" "$rc"; cat "$3.err"; fi
  return 0
}
render3() {  # render3 <adapter.conf> <prefix>: <prefix>-rev.md, -dec.md and -fm.md; each must exit 0
  render_to "$1" "$REV" "$2-rev.md"; code "render the reviewer ($2)" 0
  render_to "$1" "$DEC" "$2-dec.md"; code "render /decide ($2)" 0
  render_to "$1" "$FM" "$2-fm.md"; code "render /formal-model ($2)" 0
}
same_file() {  # same_file <label> <got> <wanted>
  if cmp -s "$2" "$3"; then ok; else out=$(diff "$3" "$2" | head -n 20); bad "$1"; fi
}
r16() {  # r16 <label> <reviewer render>: step 7 holds the .json sentence and the result-check run
  out=$(sed -n '/^7\. /,/^8\. /p' "$2")
  hasf "R16 ($1): step 7 writes the review as JSON beside the review file" "$JSON_LINE"
  hasf "R16 ($1): step 7 runs kit-info result-check on it" "$CHECK_RUN"
  hasf "R16 ($1): the JSON is kind review" '(`kind` `review`)'
}

# ---- R2: the defaults ------------------------------------------------------------------------------------------
for m in web workspace; do
  A=$(kit_copy "def-$m" "$m") || exit 2
  P="$WORK/r/$m-committed"
  render3 "$A" "$P"
  out=$(<"$P-rev.md")
  hasf "R2 ($m): the reviewer runs the default command" "\`$D_CMD\`, with \`<base>\` and \`<repo>\` filled in."
  hasf "R2 ($m): the reviewer's NOT RUN line names Codex" '`Codex second opinion: NOT RUN (<error>)`'
  hasf "R2 ($m): step 5 names Codex" '5. Second opinion from a different model family (Codex).'
  hasf "R2 ($m): the description names a Codex second opinion" 'Reads the risk paths and runs a Codex second opinion;'
  hasf "R2 ($m): the REVIEW.md run uses the default prompt-taking command" "also run \`$D_ASK\`, with \`<prompt>\` as"
  hasf "R2 ($m): the REVIEW.md run's prompt" "$P_REVIEW"
  hasf "R2 ($m): the uncommitted run's prompt" "$P_UNCOMMITTED"
  hasntf "R2 ($m): no NONE line at the defaults" 'Second opinion: NONE'
  r16 "$m, the defaults" "$P-rev.md"
  out=$(<"$P-dec.md")
  hasf "R2 ($m): /decide runs codex exec" "  \`$D_ASK\`, with \`<prompt>\` as"
  hasf "R2 ($m): /decide's prompt" "  $P_DECIDE"
  hasf "R2 ($m): /decide asks for a Codex second opinion" 'get a Codex second opinion.'
  hasf "R2 ($m): /decide's NOT RUN line" '`Codex second opinion: NOT RUN (<error>)`; never skip it silently.'
  hasntf "R2 ($m): /decide has no none line at the defaults" "$DEC_NONE"
  out=$(<"$P-fm.md")
  hasf "R2 ($m): /formal-model asks Codex with codex exec" "Ask Codex to audit the invariants: \`$D_ASK\`, with \`<prompt>\` as"
  hasf "R2 ($m): /formal-model's prompt" "$P_FM"
  hasf "R2 ($m): /formal-model's NOT RUN line" "If it can't run, say \`Codex second opinion: NOT RUN (<error>)\`."

  set_keys "$A" "$m" "$KEY_OUT" "$KEY_OUT" "$KEY_OUT" || exit 2
  render3 "$A" "$WORK/r/$m-absent"
  for t in rev dec fm; do
    same_file "R2 ($m, $t): the keys left out render what the committed adapter renders" "$WORK/r/$m-absent-$t.md" "$P-$t.md"
  done
  set_keys "$A" "$m" "$D_NAME" "$D_CMD" "$D_ASK" || exit 2
  render3 "$A" "$WORK/r/$m-explicit"
  for t in rev dec fm; do
    same_file "R2 ($m, $t): the defaults written out render what the committed adapter renders" "$WORK/r/$m-explicit-$t.md" "$P-$t.md"
  done
  # The property renders the three templates in one call: that is the three renders, one after the other.
  render_to "$A" "$ALL" "$WORK/r/$m-all.md"; code "render the three templates as one ($m)" 0
  { cat "$P-rev.md"; printf '%s\n' "$MARK_DEC"; cat "$P-dec.md"; printf '%s\n' "$MARK_FM"; cat "$P-fm.md"; } > "$WORK/r/$m-all-wanted.md"
  same_file "fixture ($m): the three templates rendered as one equal the three renders" "$WORK/r/$m-all.md" "$WORK/r/$m-all-wanted.md"
done

# ---- R5: the once-per-repo line ----------------------------------------------------------------------------------
out=$(<"$WORK/r/workspace-committed-rev.md")
hasf "R5: the workspace mock's reviewer runs the second opinion once per changed repo" "$WS_LINE"
got=$(grep -c 'once per changed repo' "$WORK/r/workspace-committed-rev.md")
eq "R5: the workspace mock's reviewer says it once" "$got" 1
out=$(<"$WORK/r/web-committed-rev.md")
hasntf "R5: the web mock (one repo) has no once-per-repo line" 'once per changed repo'
out=$(sed -n '/^5\. /,/^6\. /p' "$WORK/r/workspace-committed-rev.md")
hasf "R5: the once-per-repo line is in step 5" "$WS_LINE"

# ---- R4: an empty command ----------------------------------------------------------------------------------------
for m in web workspace; do
  A="$WORK/kits/def-$m/kit/adapter.conf"
  # SECOND_OPINION_CMD empty, the other two at their defaults.
  P="$WORK/r/$m-nocmd"
  set_keys "$A" "$m" "$KEY_OUT" '' "$KEY_OUT" || exit 2
  render3 "$A" "$P"
  out=$(<"$P-rev.md")
  hasf "R4 ($m, CMD empty): step 5 says the kit configures no second opinion" "$NONE_STEP"
  hasf "R4 ($m, CMD empty): the reviewer writes Second opinion: NONE (not configured)" "$NONE_LINE"
  no_codex "R4 ($m, CMD empty): the reviewer holds no second-opinion command or name"
  hasntf "R4 ($m, CMD empty): no NOT RUN line" 'NOT RUN'
  hasntf "R4 ($m, CMD empty): no REVIEW.md run" "For REVIEW.md's priorities"
  hasntf "R4 ($m, CMD empty): no once-per-repo line" 'once per changed repo'
  got=$(grep -c '^5\. ' "$P-rev.md"); eq "R4 ($m, CMD empty): one step 5" "$got" 1
  got=$(grep -c '^description: ' "$P-rev.md"); eq "R4 ($m, CMD empty): one description line" "$got" 1
  has "R4 ($m, CMD empty): the description without a second opinion" \
    '^description: Adversarial reviewer for a branch before it becomes a (PR|CR)\. Reads the risk paths; keeps only findings backed by a failing test or repro\.$'
  hasntf "R4 ($m, CMD empty): the description names no second opinion" 'runs a Codex second opinion'
  r16 "$m, CMD empty" "$P-rev.md"
  out=$(<"$P-dec.md")
  hasf "R4 ($m, CMD empty): /decide still runs the prompt-taking command" "  \`$D_ASK\`, with \`<prompt>\` as"
  out=$(<"$P-fm.md")
  hasf "R4 ($m, CMD empty): /formal-model still has its audit line" "Ask Codex to audit the invariants: \`$D_ASK\`"

  # SECOND_OPINION_CMD empty, a name and a prompt-taking command of the kit's own: neither is in the reviewer.
  P="$WORK/r/$m-nocmd-own"
  set_keys "$A" "$m" 'Alt-Rev 2' '' 'alt-ask --q <prompt>' || exit 2
  render3 "$A" "$P"
  out=$(<"$P-rev.md")
  hasf "R4 ($m, CMD empty, own ASK_CMD): the NONE line" "$NONE_LINE"
  hasntf "R4 ($m, CMD empty, own ASK_CMD): the reviewer holds no prompt-taking command" 'alt-ask'
  hasntf "R4 ($m, CMD empty, own ASK_CMD): the reviewer doesn't name the second opinion" 'Alt-Rev 2'
  out=$(<"$P-dec.md")
  hasf "R4 ($m, CMD empty, own ASK_CMD): /decide runs the kit's command" '  `alt-ask --q <prompt>`, with `<prompt>` as'

  # SECOND_OPINION_ASK_CMD empty, the other two at their defaults.
  P="$WORK/r/$m-noask"
  set_keys "$A" "$m" "$KEY_OUT" "$KEY_OUT" '' || exit 2
  render3 "$A" "$P"
  out=$(<"$P-dec.md")
  hasf "R4 ($m, ASK_CMD empty): /decide says there is no second opinion" "$DEC_NONE"
  hasntf "R4 ($m, ASK_CMD empty): /decide asks for no second opinion" 'get a Codex second opinion'
  no_codex "R4 ($m, ASK_CMD empty): /decide holds no command or name"
  out=$(<"$P-fm.md")
  hasntf "R4 ($m, ASK_CMD empty): /formal-model has no audit line" 'to audit the invariants'
  hasntf "R4 ($m, ASK_CMD empty): /formal-model has no audit prompt" "$P_FM"
  no_codex "R4 ($m, ASK_CMD empty): /formal-model holds no command or name"
  out=$(<"$P-rev.md")
  hasntf "R4 ($m, ASK_CMD empty): the reviewer has no REVIEW.md run" "For REVIEW.md's priorities"
  hasntf "R4 ($m, ASK_CMD empty): the reviewer has no REVIEW.md prompt" "$P_REVIEW"
  hasntf "R4 ($m, ASK_CMD empty): the reviewer has no uncommitted run" "$P_UNCOMMITTED"
  hasntf "R4 ($m, ASK_CMD empty): the reviewer holds no prompt-taking command" 'codex exec'
  hasf "R4 ($m, ASK_CMD empty): the reviewer still runs the committed-work command" "\`$D_CMD\`, with \`<base>\` and \`<repo>\` filled in."
  hasf "R4 ($m, ASK_CMD empty): the reviewer keeps its NOT RUN line" '`Codex second opinion: NOT RUN (<error>)`'
  r16 "$m, ASK_CMD empty" "$P-rev.md"

  # Both commands empty.
  P="$WORK/r/$m-none"
  set_keys "$A" "$m" "$KEY_OUT" '' '' || exit 2
  render3 "$A" "$P"
  out=$(<"$P-rev.md"); hasf "R4 ($m, both empty): the NONE line" "$NONE_LINE"; no_codex "R4 ($m, both empty): no codex in the reviewer"
  r16 "$m, both empty" "$P-rev.md"
  out=$(<"$P-dec.md"); hasf "R4 ($m, both empty): /decide's none line" "$DEC_NONE"; no_codex "R4 ($m, both empty): no codex in /decide"
  out=$(<"$P-fm.md"); no_codex "R4 ($m, both empty): no codex in /formal-model"
done

# ---- R3: the property --------------------------------------------------------------------------------------------
SEED=${REVIEW_KEYS_SEED:-8080}
CASES=200
WORKERS=4
RANDOM=$SEED
ALPHA='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-'
G_TOK="" G_WORDS=()
gen_tok() { local n=$((RANDOM % 8 + 1)) s=""; while (( n-- > 0 )); do s+=${ALPHA:RANDOM % ${#ALPHA}:1}; done; G_TOK=$s; }
gen_words() {  # gen_words <min> <max>: G_WORDS holds that many tokens
  local n=$(( $1 + RANDOM % ($2 - $1 + 1) ))
  G_WORDS=()
  while (( n-- > 0 )); do gen_tok; G_WORDS+=("$G_TOK"); done
}
place() {  # place <word>: puts it in G_WORDS at a random position after the first (the command's name)
  local at=$(( 1 + RANDOM % ${#G_WORDS[@]} ))
  G_WORDS=("${G_WORDS[@]:0:at}" "$1" "${G_WORDS[@]:at}")
}
joined() { local IFS=' '; G_TOK="${G_WORDS[*]}"; }
: > "$WORK/prop/cases.tsv"
i=0
while (( i < CASES )); do
  gen_words 1 3; joined; name=$G_TOK
  gen_words 1 3
  (( RANDOM % 4 )) && place '<base>'
  (( RANDOM % 2 )) && place '<repo>'
  joined; cmd=$G_TOK
  gen_words 1 3; place '<prompt>'
  (( RANDOM % 3 )) || place '<base>'
  (( RANDOM % 3 )) || place '<repo>'
  joined; ask=$G_TOK
  [[ "${name,,}${cmd,,}${ask,,}" != *codex* ]] || continue   # the property is about values that don't name Codex
  if (( i % 2 )); then m=workspace; else m=web; fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$i" "$m" "$name" "$cmd" "$ask" >> "$WORK/prop/cases.tsv"
  i=$((i + 1))
done
got=$(grep -c '' "$WORK/prop/cases.tsv"); eq "R3: $CASES cases generated (seed $SEED)" "$got" "$CASES"

prop_worker() {  # prop_worker <w>: the cases whose number % WORKERS is w; one 'ok <i>' or 'bad <i> <why>' line each
  local w=$1 m i n c a A D R E k
  local -A CONF=() DEF=()
  for m in web workspace; do
    CONF[$m]=$(kit_copy "prop-$w-$m" "$m") || { echo "bad -1 worker $w: no kit copy"; return 0; }
    KIT_ADAPTER="${CONF[$m]}" "$KI" render "$ALL" "$WORK/prop/def-$w-$m.md" 2>/dev/null </dev/null || { echo "bad -1 worker $w: the default render failed"; return 0; }
    DEF[$m]=$(<"$WORK/prop/def-$w-$m.md")
  done
  while IFS=$'\t' read -r i m n c a; do
    (( i % WORKERS == w )) || continue
    A=${CONF[$m]}
    set_keys "$A" "$m" "$n" "$c" "$a" || { echo "bad $i could not write the adapter"; continue; }
    if ! KIT_ADAPTER="$A" "$KI" render "$ALL" "$WORK/prop/case-$i.md" 2>"$WORK/prop/case-$i.err" </dev/null; then
      echo "bad $i the render exited non-zero: $(head -n 2 "$WORK/prop/case-$i.err")"; continue
    fi
    if grep -qi codex "$WORK/prop/case-$i.md"; then
      echo "bad $i the render holds codex: $(grep -ni codex "$WORK/prop/case-$i.md" | head -n 2 | tr '\n' ' ')"; continue
    fi
    R=$(<"$WORK/prop/case-$i.md")
    # Where the default render had Codex's commands and name, the configured ones; everything else unchanged.
    D=${DEF[$m]}
    E=${D//"$D_CMD"/"$c"}; E=${E//"$D_ASK"/"$a"}; E=${E//"$D_NAME"/"$n"}
    if [[ "$R" != "$E" ]]; then
      printf '%s\n' "$E" > "$WORK/prop/case-$i.wanted"
      echo "bad $i the render isn't the default one with the configured name and commands in Codex's places"; continue
    fi
    for k in "runs a $n second opinion;" "($n)." "\`$c\`, with \`<base>\` and \`<repo>\` filled in." "also run \`$a\`, with \`<prompt>\` as" \
             "  \`$a\`, with \`<prompt>\` as" "Ask $n to audit the invariants: \`$a\`" "\`$n second opinion: NOT RUN (<error>)\`" "$JSON_LINE"; do
      [[ "$R" == *"$k"* ]] || { echo "bad $i the render lacks: $k"; continue 2; }
    done
    echo "ok $i"
  done < "$WORK/prop/cases.tsv"
}
for (( w = 0; w < WORKERS; w++ )); do prop_worker "$w" > "$WORK/prop/res-$w" 2>&1 & done
wait
cat "$WORK"/prop/res-[0-9]* > "$WORK/prop/results" || exit 2
got=$(grep -c '^ok [0-9]' "$WORK/prop/results"); n_bad=$(grep -c '^bad ' "$WORK/prop/results")
eq "R3: every one of the $CASES cases reported (seed $SEED)" "$((got + n_bad))" "$CASES"
if (( got == CASES && n_bad == 0 )); then ok; else
  shown=0
  while IFS= read -r line; do
    [[ "$line" == bad* ]] || continue
    shown=$((shown + 1)); (( shown <= 5 )) || continue
    i=${line#bad }; i=${i%% *}
    out="case: $(grep "^$i"$'\t' "$WORK/prop/cases.tsv" | cut -f2- | sed 's/\t/ | /g')"
    if [[ -f "$WORK/prop/case-$i.wanted" ]]; then out+=$'\n'$(diff "$WORK/prop/case-$i.wanted" "$WORK/prop/case-$i.md" | head -n 12); fi
    bad "R3 [PROPERTY] seed $SEED (REVIEW_KEYS_SEED=$SEED reruns it): $line"
  done < "$WORK/prop/results"
  out="$n_bad of $CASES cases failed"; bad "R3 [PROPERTY] seed $SEED: no codex, and the configured name and commands in Codex's places"
fi

# ---- R6: kit-info health ------------------------------------------------------------------------------------------
ki_health() {  # ki_health <adapter.conf>: $out and $rc
  out=$(KIT_ADAPTER="$1" "$KI" health --no-verify 2>&1 </dev/null); rc=$?
  if (( SHOW )); then printf '\n$ kit-info health --no-verify (%s)\nexit %s\n%s\n' "$1" "$rc" "$out"; fi
  return 0
}
no_so_line() { hasnt "$1: no SECOND_OPINION line" 'SECOND_OPINION'; }
# health_bad <label> <mock> <adapter.conf> <key ERE> <name> <cmd> <ask>: one FAIL line naming the key, exit 1, and the
# valid output ($V, $RV) otherwise.
health_bad() {
  local label=$1 m=$2 A=$3 kre=$4 lines rest h
  set_keys "$A" "$m" "$5" "$6" "$7" || exit 2
  ki_health "$A"; h=$out   # eq overwrites $out when it fails, so each check starts from h
  code "R6 ($m, $label): health exits 1" 1
  lines=$(grep -c '^FAIL adapter SECOND_OPINION_' <<<"$h")
  eq "R6 ($m, $label): exactly one FAIL adapter SECOND_OPINION_ line" "$lines" 1
  out=$h; has "R6 ($m, $label): the FAIL line names the key and says why" "^FAIL adapter ($kre)[ :=,].*[[:alnum:]]"
  out=$h; hasnt "R6 ($m, $label): no PASS line for the keys" '^PASS .*SECOND_OPINION'
  rest=$(grep -v '^FAIL adapter SECOND_OPINION_' <<<"$h")
  eq "R6 ($m, $label): otherwise the valid output, line for line" "$rest" "$V"
}
for m in web workspace; do
  A=$(kit_copy "health-$m" "$m") || exit 2
  ki_health "$A"; C_OUT=$out; C_RC=$rc
  no_so_line "R6 ($m as committed)"
  code "R6 ($m as committed): health exits 0" 0
  set_keys "$A" "$m" "$D_NAME" "$D_CMD" "$D_ASK" || exit 2
  ki_health "$A"; V=$out; RV=$rc
  no_so_line "R6 ($m, the defaults written out)"
  eq "R6 ($m, the defaults written out): the committed adapter's output" "$V" "$C_OUT"
  eq "R6 ($m, the defaults written out): the committed adapter's exit" "$RV" "$C_RC"
  set_keys "$A" "$m" "$KEY_OUT" "$KEY_OUT" "$KEY_OUT" || exit 2
  ki_health "$A"; no_so_line "R6 ($m, the keys left out)"; eq "R6 ($m, the keys left out): the same output" "$out" "$V"
  set_keys "$A" "$m" '' '' '' || exit 2
  ki_health "$A"; no_so_line "R6 ($m, all three empty)"; eq "R6 ($m, all three empty): the same output" "$out" "$V"
  code "R6 ($m, all three empty): the same exit" "$RV"
  set_keys "$A" "$m" 'Rv-2' 'rv --base <base> --repo <repo>' 'rv-ask "<prompt>" <base> <repo>' || exit 2
  ki_health "$A"; no_so_line "R6 ($m, every allowed placeholder)"; eq "R6 ($m, every allowed placeholder): the same output" "$out" "$V"
  set_keys "$A" "$m" 'Rv-2' 'rv <HEAD> <x1> --base <base>' 'rv-ask <prompt>' || exit 2
  ki_health "$A"; no_so_line "R6 ($m, <HEAD> and <x1> aren't placeholders)"; eq "R6 ($m, <HEAD> and <x1>): the same output" "$out" "$V"

  health_bad '<head> in CMD' "$m" "$A" 'SECOND_OPINION_CMD' "$D_NAME" 'rv --base <base> <head>' "$D_ASK"
  health_bad '<prompt> in CMD' "$m" "$A" 'SECOND_OPINION_CMD' "$D_NAME" 'rv <prompt>' "$D_ASK"
  health_bad '<my-ref> in CMD' "$m" "$A" 'SECOND_OPINION_CMD' "$D_NAME" 'rv --base <my-ref>' "$D_ASK"
  health_bad '<head> in ASK_CMD' "$m" "$A" 'SECOND_OPINION_ASK_CMD' "$D_NAME" "$D_CMD" 'ak "<prompt>" <head>'
  health_bad 'ASK_CMD without <prompt>' "$m" "$A" 'SECOND_OPINION_ASK_CMD' "$D_NAME" "$D_CMD" 'ak --base <base>'
  health_bad 'NAME empty, CMD set' "$m" "$A" 'SECOND_OPINION_NAME|SECOND_OPINION_CMD' '' 'rv --base <base>' ''
  health_bad 'NAME empty, ASK_CMD set' "$m" "$A" 'SECOND_OPINION_NAME|SECOND_OPINION_ASK_CMD' '' '' 'ak <prompt>'
done

finish
