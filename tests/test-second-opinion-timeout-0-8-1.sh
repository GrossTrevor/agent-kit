#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # the backticks are the templates' Markdown, matched as text, never expanded
# The bounded second opinion (core-0-8-1 T6, K-17, B-95: R15, R16). Renders agents/reviewer.md,
# skills/decide/SKILL.md and skills/formal-model/SKILL.md with the core's kit-info by path
# ("$CORE/bin/kit-info render <template> <out>"), with KIT_ADAPTER on scratch copies of both mocks' kits
# (tests/mocks/web, tests/mocks/workspace). A scratch adapter is the mock's adapter.conf without its SECOND_OPINION_
# lines, plus the case's own. Runs from $WORK, outside any repo; codex, the CLI and the scanners are stubs first on
# PATH, so nothing reaches the network or a model. Synthetic data only.
#   - R15: where each runs its second opinion (the reviewer's step 5, /decide's step 3, /formal-model's audit after
#     its last step), the render says to run it in the foreground with the Bash tool's timeout at 600000 ms, and that
#     a run the timeout ends is `<SECOND_OPINION_NAME> second opinion: NOT RUN (no result after 10 minutes)` and isn't
#     retried. At each mock's values, at the defaults, and with SECOND_OPINION_NAME=Other (the line names Other).
#     With SECOND_OPINION_CMD empty the reviewer's line is gone and /decide's and /formal-model's stay; with
#     SECOND_OPINION_ASK_CMD empty theirs are gone and the reviewer's stays; with both empty, none renders.
#     The wording is checked by phrase, not pinned: "don't retry", "is never retried" and the like all pass.
#   - R16: every {{?SECOND_OPINION_*}} / {{!SECOND_OPINION_*}} line the three sources hold today is still there,
#     byte for byte and in order (copied in below: no git history needed); the lines the locked
#     test-review-keys-0-8-0.sh and test-pipeline-agents.sh read still render on both mocks; kit-info's defaults
#     for SECOND_OPINION_CMD and SECOND_OPINION_ASK_CMD and ADAPTER.md's rows for them are unchanged.
# SHOW=1 prints each render's exit, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
KI="$CORE/bin/kit-info"
unset SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD
CLI="clau""de"
for t in semgrep gitleaks bwrap codex "$CLI" node make; do  # node and make are the mocks' REQUIRED_TOOLS
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" && chmod +x "$WORK/bin/$t" || exit 2
done
cd "$WORK" || exit 2
mkdir -p "$WORK/r" || exit 2

REV="$CORE/agents/reviewer.md"
DEC="$CORE/skills/decide/SKILL.md"
FM="$CORE/skills/formal-model/SKILL.md"
KEY_OUT='@@KEY_OUT-DEFAULT@@'   # set_keys: leave this key out of the adapter, so the core's default applies
D_CMD='codex review --base <base>'
D_ASK='codex exec --skip-git-repo-check "<prompt>"'
TO_MS='600000'
TO_RUN='no result after 10 minutes'
# "don't retry it", "is never retried", "is not retried", "no retries": any of them.
RETRY_RE="(n't|not|never|no)[[:space:]]+(be[[:space:]]+)?retr(y|ied|ies)"

hasf() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntf() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text: $2)"; else ok; fi; }
hasi() { if grep -qiE -- "$2" <<<"$out"; then ok; else bad "$1 (wanted /$2/, any case)"; fi; }
flat() { tr '\n' ' ' | tr -s ' \t' ' '; }

kit_copy() {  # kit_copy <name> <mock: web|workspace>: $WORK/kits/<name>/kit, the mock's kit unchanged; prints adapter.conf
  local d="$WORK/kits/$1/kit"
  rm -rf "$WORK/kits/$1"; mkdir -p "$d" || return 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || return 2
  printf '%s\n' "$d/adapter.conf"
}
BASE_web=$(grep -v '^SECOND_OPINION_' "$CORE/tests/mocks/web/kit/adapter.conf") || exit 2
BASE_workspace=$(grep -v '^SECOND_OPINION_' "$CORE/tests/mocks/workspace/kit/adapter.conf") || exit 2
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
# Where each source runs its second opinion, as one line of text (a sentence may wrap).
sect() {  # sect <rev|dec|fm> <render>
  case "$1" in
    rev) sed -n '/^5\. /,/^6\. /p' "$2" | flat ;;
    dec) sed -n '/^## 3\. /,/^## 4\. /p' "$2" | flat ;;
    fm) sed -n '/^7\. /,$p' "$2" | flat ;;
  esac
}
declare -A NAMES=([rev]='the reviewer (step 5)' [dec]='/decide (step 3)' [fm]='/formal-model (the audit)')

r15_has() {  # r15_has <label> <name> <prefix> <rev|dec|fm>...: the bounded-run text, naming <name>, in each source's section
  local label=$1 name=$2 p=$3 t; shift 3
  for t in "$@"; do
    out=$(sect "$t" "$p-$t.md")
    hasf "R15 ($label): ${NAMES[$t]} says $TO_MS" "$TO_MS"
    hasi "R15 ($label): ${NAMES[$t]} says to run it in the foreground" 'foreground'
    hasf "R15 ($label): ${NAMES[$t]} names the Bash tool" 'Bash'
    hasi "R15 ($label): ${NAMES[$t]} names the timeout" 'timeout'
    hasf "R15 ($label): ${NAMES[$t]} writes the NOT RUN line, naming $name" "$name second opinion: NOT RUN ($TO_RUN)"
    hasi "R15 ($label): ${NAMES[$t]} says a run the timeout ends isn't retried" "$RETRY_RE"
  done
}
r15_hasnt() {  # r15_hasnt <label> <prefix> <rev|dec|fm>...: none of the bounded-run text anywhere in the render
  local label=$1 p=$2 t; shift 2
  for t in "$@"; do
    out=$(<"$p-$t.md")
    hasntf "R15 ($label): ${NAMES[$t]} doesn't say $TO_MS" "$TO_MS"
    hasntf "R15 ($label): ${NAMES[$t]} has no NOT RUN ($TO_RUN) line" "NOT RUN ($TO_RUN)"
  done
}

# ---- R15: each mock's values, the defaults, another name ---------------------------------------------------------
for m in web workspace; do
  A=$(kit_copy "so-$m" "$m") || exit 2
  P="$WORK/r/$m-committed"
  render3 "$A" "$P"
  r15_has "$m, the mock's values" Codex "$P" rev dec fm

  set_keys "$A" "$m" "$KEY_OUT" "$KEY_OUT" "$KEY_OUT" || exit 2
  P="$WORK/r/$m-defaults"
  render3 "$A" "$P"
  r15_has "$m, the keys left out (the defaults)" Codex "$P" rev dec fm

  set_keys "$A" "$m" 'Other' "$KEY_OUT" "$KEY_OUT" || exit 2
  P="$WORK/r/$m-other"
  render3 "$A" "$P"
  r15_has "$m, SECOND_OPINION_NAME=Other" Other "$P" rev dec fm
  for t in rev dec fm; do
    out=$(<"$P-$t.md")
    hasntf "R15 ($m, SECOND_OPINION_NAME=Other): ${NAMES[$t]} doesn't name Codex in the NOT RUN line" "Codex second opinion: NOT RUN ($TO_RUN)"
  done

  set_keys "$A" "$m" "$KEY_OUT" '' "$KEY_OUT" || exit 2
  P="$WORK/r/$m-nocmd"
  render3 "$A" "$P"
  r15_hasnt "$m, SECOND_OPINION_CMD empty" "$P" rev
  r15_has "$m, SECOND_OPINION_CMD empty" Codex "$P" dec fm

  set_keys "$A" "$m" "$KEY_OUT" "$KEY_OUT" '' || exit 2
  P="$WORK/r/$m-noask"
  render3 "$A" "$P"
  r15_hasnt "$m, SECOND_OPINION_ASK_CMD empty" "$P" dec fm
  r15_has "$m, SECOND_OPINION_ASK_CMD empty" Codex "$P" rev

  set_keys "$A" "$m" "$KEY_OUT" '' '' || exit 2
  P="$WORK/r/$m-none"
  render3 "$A" "$P"
  r15_hasnt "$m, both commands empty" "$P" rev dec fm
done

# ---- R16: the sources' second-opinion lines, byte for byte and in order --------------------------------------------
mapfile -t SRC_REV <<'EOF'
{{?SECOND_OPINION_CMD}}description: Adversarial reviewer for a branch before it becomes a {{REVIEW_UNIT}}. Reads the risk paths and runs a {{SECOND_OPINION_NAME}} second opinion; keeps only findings backed by a failing test or repro.
{{!SECOND_OPINION_CMD}}description: Adversarial reviewer for a branch before it becomes a {{REVIEW_UNIT}}. Reads the risk paths; keeps only findings backed by a failing test or repro.
{{?SECOND_OPINION_CMD}}5. Second opinion from a different model family ({{SECOND_OPINION_NAME}}). `<base>` is the "base branch" line of
{{?SECOND_OPINION_CMD}}   `{{VERIFY_CMD}} paths` (BASE_BRANCH; not necessarily main), and `<repo>` is the repo's path. Committed work:
{{?SECOND_OPINION_CMD}}   `{{SECOND_OPINION_CMD}}`, with `<base>` and `<repo>` filled in.
{{?SECOND_OPINION_CMD}}{{?WORKSPACE}}   In this workspace, run it once per changed repo, with that repo's path as `<repo>`.
{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}   For REVIEW.md's priorities, and for uncommitted changes, also run `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}   `Review the diff against <base> per REVIEW.md. Report only bugs you can demonstrate.` (for uncommitted
{{?SECOND_OPINION_CMD}}{{?SECOND_OPINION_ASK_CMD}}   changes: `Review the uncommitted changes per REVIEW.md. Report only bugs you can demonstrate.`).
{{?SECOND_OPINION_CMD}}   Run each as the whole command — no `cd … &&`, env prefix, pipe or redirect — or the kit's sandbox
{{?SECOND_OPINION_CMD}}   exclusion for it (`excludedCommands`) doesn't apply and it may not read its login. In a Hawthorne run, a
{{?SECOND_OPINION_CMD}}   command that starts another Claude session is refused. If it can't run, write
{{?SECOND_OPINION_CMD}}   `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)` in the review file; never skip it silently.
{{!SECOND_OPINION_CMD}}5. This kit configures no second opinion (`SECOND_OPINION_CMD` is empty): write
{{!SECOND_OPINION_CMD}}   `Second opinion: NONE (not configured)` in the review file.
EOF
mapfile -t SRC_DEC <<'EOF'
{{?SECOND_OPINION_ASK_CMD}}- When the options are close (confidence medium or low, or the user asks), get a {{SECOND_OPINION_NAME}} second opinion. Run it as the
{{?SECOND_OPINION_ASK_CMD}}  whole command, with no `cd`, pipe, redirect or env prefix, or the sandbox exclusion won't apply:
{{?SECOND_OPINION_ASK_CMD}}  `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
{{?SECOND_OPINION_ASK_CMD}}  `Read D-<n> in <path to decisions.md> and the files it cites. Which option would you pick, and what would make you wrong? Cite files.`
{{?SECOND_OPINION_ASK_CMD}}  Pointing it at the file also keeps deploy commands and env file names off the command line. If it can't run,
{{?SECOND_OPINION_ASK_CMD}}  say `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)`; never skip it silently.
{{!SECOND_OPINION_ASK_CMD}}- When the options are close, say that this kit configures no second opinion (`SECOND_OPINION_ASK_CMD` is empty).
EOF
mapfile -t SRC_FM <<'EOF'
{{?SECOND_OPINION_ASK_CMD}}Ask {{SECOND_OPINION_NAME}} to audit the invariants: `{{SECOND_OPINION_ASK_CMD}}`, with `<prompt>` as
{{?SECOND_OPINION_ASK_CMD}}`Read formal/<area>. For each invariant, say whether it captures the requirement it cites, and how it could be vacuous.`
{{?SECOND_OPINION_ASK_CMD}}If it can't run, say `{{SECOND_OPINION_NAME}} second opinion: NOT RUN (<error>)`.
EOF
eq "fixture: the reviewer's copied lines" "${#SRC_REV[@]}" 15
eq "fixture: /decide's copied lines" "${#SRC_DEC[@]}" 7
eq "fixture: /formal-model's copied lines" "${#SRC_FM[@]}" 3
kept_in_order() {  # kept_in_order <label> <source> <line>...: each line once in the source, after the one before it
  local label=$1 src=$2 prev=0 n c line; shift 2
  for line in "$@"; do
    c=$(grep -cxF -- "$line" "$src")
    if [[ "$c" != 1 ]]; then out="$line"; bad "R16 ($label): the line is in the source once, unchanged (found $c)"; continue; fi
    n=$(grep -nxF -- "$line" "$src") || n=0
    n=${n%%:*}
    if (( n > prev )); then ok; else out="$line"; bad "R16 ($label): the line comes after the one before it (line $n, after $prev)"; fi
    prev=$n
  done
}
kept_in_order "agents/reviewer.md" "$REV" "${SRC_REV[@]}"
kept_in_order "skills/decide/SKILL.md" "$DEC" "${SRC_DEC[@]}"
kept_in_order "skills/formal-model/SKILL.md" "$FM" "${SRC_FM[@]}"

# ---- R16: the lines the locked tests read still render ---------------------------------------------------------------
P_REVIEW='`Review the diff against <base> per REVIEW.md. Report only bugs you can demonstrate.`'
P_UNCOMMITTED='`Review the uncommitted changes per REVIEW.md. Report only bugs you can demonstrate.`'
P_DECIDE='`Read D-<n> in <path to decisions.md> and the files it cites. Which option would you pick, and what would make you wrong? Cite files.`'
P_FM='`Read formal/<area>. For each invariant, say whether it captures the requirement it cites, and how it could be vacuous.`'
NONE_STEP='5. This kit configures no second opinion (`SECOND_OPINION_CMD` is empty): write'
NONE_LINE='   `Second opinion: NONE (not configured)` in the review file.'
DEC_NONE='- When the options are close, say that this kit configures no second opinion (`SECOND_OPINION_ASK_CMD` is empty).'
JSON_LINE='   Then write the same review as JSON beside it: the review file'"'"'s path with its extension replaced by `.json`,'
CHECK_RUN='Run `kit-info result-check <that file>` and fix'
for m in web workspace; do
  P="$WORK/r/$m-committed"
  out=$(<"$P-rev.md")
  hasf "R16 ($m): the reviewer's NOT RUN (<error>) line" '   `Codex second opinion: NOT RUN (<error>)` in the review file; never skip it silently.'
  hasf "R16 ($m): the reviewer runs the default command" "\`$D_CMD\`, with \`<base>\` and \`<repo>\` filled in."
  hasf "R16 ($m): step 5 names Codex" '5. Second opinion from a different model family (Codex).'
  hasf "R16 ($m): the description names a Codex second opinion" 'Reads the risk paths and runs a Codex second opinion;'
  hasf "R16 ($m): the REVIEW.md run uses the prompt-taking command" "also run \`$D_ASK\`, with \`<prompt>\` as"
  hasf "R16 ($m): the REVIEW.md run's prompt" "$P_REVIEW"
  hasf "R16 ($m): the uncommitted run's prompt" "$P_UNCOMMITTED"
  hasf "R16 ($m): step 7 writes the review as JSON" "$JSON_LINE"
  hasf "R16 ($m): step 7 runs kit-info result-check" "$CHECK_RUN"
  for w in '`approve`' '`fix-needed`' '`spec-question`' '`- [confirmed]`' '`- [dropped]`'; do
    hasf "R16 ($m): the reviewer keeps $w" "$w"
  done
  out=$(<"$P-dec.md")
  hasf "R16 ($m): /decide's NOT RUN (<error>) line" '  say `Codex second opinion: NOT RUN (<error>)`; never skip it silently.'
  hasf "R16 ($m): /decide runs the prompt-taking command" "  \`$D_ASK\`, with \`<prompt>\` as"
  hasf "R16 ($m): /decide's prompt" "  $P_DECIDE"
  hasf "R16 ($m): /decide asks for a Codex second opinion" 'get a Codex second opinion.'
  out=$(<"$P-fm.md")
  hasf "R16 ($m): /formal-model's audit line" "Ask Codex to audit the invariants: \`$D_ASK\`, with \`<prompt>\` as"
  hasf "R16 ($m): /formal-model's prompt" "$P_FM"
  hasf "R16 ($m): /formal-model's NOT RUN (<error>) line" "If it can't run, say \`Codex second opinion: NOT RUN (<error>)\`."
  out=$(<"$WORK/r/$m-nocmd-rev.md")
  hasf "R16 ($m, SECOND_OPINION_CMD empty): step 5 says the kit configures no second opinion" "$NONE_STEP"
  hasf "R16 ($m, SECOND_OPINION_CMD empty): the NONE line" "$NONE_LINE"
  hasntf "R16 ($m, SECOND_OPINION_CMD empty): no NOT RUN line in the reviewer" 'NOT RUN'
  out=$(<"$WORK/r/$m-noask-dec.md")
  hasf "R16 ($m, SECOND_OPINION_ASK_CMD empty): /decide's none line" "$DEC_NONE"
  out=$(<"$WORK/r/$m-noask-fm.md")
  hasntf "R16 ($m, SECOND_OPINION_ASK_CMD empty): /formal-model has no audit line" 'to audit the invariants'
done

# ---- R16: the keys' defaults and ADAPTER.md's rows --------------------------------------------------------------------
for m in web workspace; do
  A=$(kit_copy "keys-$m" "$m") || exit 2
  set_keys "$A" "$m" "$KEY_OUT" "$KEY_OUT" "$KEY_OUT" || exit 2
  out=$(KIT_ADAPTER="$A" "$KI" get SECOND_OPINION_CMD 2>&1 </dev/null)
  eq "R16 ($m): kit-info's default SECOND_OPINION_CMD" "$out" "$D_CMD"
  out=$(KIT_ADAPTER="$A" "$KI" get SECOND_OPINION_ASK_CMD 2>&1 </dev/null)
  eq "R16 ($m): kit-info's default SECOND_OPINION_ASK_CMD" "$out" "$D_ASK"
done
mapfile -t ROWS <<'EOF'
| `SECOND_OPINION_CMD` | `codex review --base <base>` | the reviewer's second opinion on committed work, run as the whole command. The agent fills in `<base>` (the base branch) and `<repo>` (the repo's path; in a multi-repo workspace it runs once per changed repo). Empty: the kit has no second opinion, and the reviewer writes `Second opinion: NONE (not configured)`. Adapter-only. The kit's settings must allow the command, and list it in `sandbox.excludedCommands` when it needs a login the sandbox hides (the web kit does both for `codex review *` and `codex exec *`). In a multi-repo workspace, set a command that names `<repo>`, such as `codex -C <repo> review --base <base>` (`-C` is Codex's top-level `--cd`); the allow rule and the `sandbox.excludedCommands` entry then become `codex -C * review *`, never `codex -C *`. In a Hawthorne run, a command that starts another Claude session is refused, and the dry run shows it as REFUSED. Keep the value one bare command: a redirect, pipe or prefix in it takes it out of a `sandbox.excludedCommands` pattern like `codex review *`. `kit-info health` FAILs any other `<placeholder>` |
| `SECOND_OPINION_ASK_CMD` | `codex exec --skip-git-repo-check "<prompt>"` | a second opinion that takes a prompt: the reviewer's REVIEW.md run and uncommitted changes, /decide's close calls and /formal-model's invariant audit. Placeholders `<prompt>` (required), `<base>` and `<repo>`; settings as for `SECOND_OPINION_CMD`. `--skip-git-repo-check` (0.9.0) lets it run at a multi-repo workspace's root, which isn't a git repo. Keep the value one bare command: a redirect, pipe or prefix in it takes it out of a `sandbox.excludedCommands` pattern like `codex exec *`. Empty: none of the three asks for one |
EOF
eq "fixture: ADAPTER.md's copied rows" "${#ROWS[@]}" 2
for key in SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD; do
  for line in "${ROWS[@]}"; do
    [[ "$line" == "| \`$key\` |"* ]] || continue
    c=$(grep -cxF -- "$line" "$CORE/ADAPTER.md")
    eq "R16: ADAPTER.md's row for $key is unchanged" "$c" 1
  done
done

finish
