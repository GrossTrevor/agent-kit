#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR
# shellcheck disable=SC2016  # single quotes hold Markdown backticks and literal scripts, never expanded
# The second-opinion ask default runs at a multi-repo workspace's root (core-0-9-0-fixes T1, R1 to R5; B-137, D-1 A).
# Runs the core's kit-info by path on scratch copies of both mocks' kits, whose SECOND_OPINION_ lines are taken out and
# replaced by the case's own, so no case relies on what the web mock sets. Synthetic data only.
#   - R1: the default SECOND_OPINION_ASK_CMD is `codex exec --skip-git-repo-check "<prompt>"`, and the command rendered
#     into the reviewer, /decide and /formal-model exits 0 at a workspace root that isn't a git repo. codex is a stub,
#     first on PATH, that refuses as codex does outside a git repo without the flag, and logs each call: a case fails if
#     the stub wasn't called with the prompt as one argument. 0.8.3's value is the control: refused at the root, fine in
#     a repo.
#   - R2: the default SECOND_OPINION_CMD is still `codex review --base <base>`.
#   - R3: the default is one bare command matching `codex exec *`; health has no SECOND_OPINION_ FAIL for it, and the dry
#     run's second-opinion check (sourced by path) refuses neither it nor 0.8.3's. Each has a refused neighbour.
#   - R4: ADAPTER.md's two rows, and MIGRATION.md's key row and 0.9.0 section.
#   - R5: a kit that sets either key gets exactly its own value, from `kit-info get` and in the renders.
# SHOW=1 prints each run, KEEP=1 keeps $WORK.
set -uo pipefail
# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
WORK=$(cd "$WORK" && pwd -P) || exit 2
export GIT_CEILING_DIRECTORIES="$WORK"
unset SECOND_OPINION_NAME SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD
unset HAWTHORNE_RUN HAWTHORNE_APPROVED MOAB_NOW KIT_ADAPTER CORE_HOME GIT_DIR GIT_WORK_TREE
KI="$CORE/bin/kit-info"
NEW='codex exec --skip-git-repo-check "<prompt>"'
OLD='codex exec "<prompt>"'
D_CMD='codex review --base <base>'
UNSET='@@unset@@'  # mkkit: leave the key out, so the core's default applies
NOT_TRUSTED='Not inside a trusted directory and --skip-git-repo-check was not specified.'
# The CLI's name, from pieces, so no command line that prints this file holds it.
CLI="clau""de"

# ---- Stubs first on PATH ---------------------------------------------------------------------------------------------
export CODEX_LOG="$WORK/codex.log"
for t in semgrep gitleaks bwrap node make "$CLI"; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$WORK/bin/$t" || exit 2
  chmod +x "$WORK/bin/$t" || exit 2
done
# One log line per call: each argument in brackets, so a prompt split into words shows.
printf '%s\n' '#!/usr/bin/env bash' \
  '{ printf "[%s]" "$@"; echo; } >> "$CODEX_LOG"' \
  'flag=0; for a in "$@"; do [[ "$a" != --skip-git-repo-check ]] || flag=1; done' \
  'if (( ! flag )) && ! git rev-parse --git-dir >/dev/null 2>&1; then' \
  "  echo '$NOT_TRUSTED' >&2; exit 1" \
  'fi' \
  'printf "stub codex: %s\n" "$*"' > "$WORK/bin/codex" || exit 2
chmod +x "$WORK/bin/codex" || exit 2
: > "$CODEX_LOG"
hash -r
eq "fixture: codex is the stub, never a real one" "$(command -v codex)" "$WORK/bin/codex"

# ---- A multi-repo workspace: the root isn't a git repo, its repos are ------------------------------------------------
ROOT="$WORK/ws"
for r in pkga pkgb; do new_git "$ROOT/src/$r" trunk || exit 2; done
run git -C "$ROOT" rev-parse --git-dir
if (( rc != 0 )); then ok; else bad "fixture: the workspace root isn't in a git repo"; fi
run git -C "$ROOT/src/pkga" rev-parse --git-dir
code "fixture: a repo of the workspace is a git repo" 0

hasF() { if grep -qF -- "$2" <<<"$out"; then ok; else bad "$1 (wanted the text: $2)"; fi; }
hasntF() { if grep -qF -- "$2" <<<"$out"; then bad "$1 (must not hold the text: $2)"; else ok; fi; }

# ---- The scratch kits ------------------------------------------------------------------------------------------------
mkkit() {  # mkkit <name> <mock> <cmd> <ask>: sets A to a copy of the mock's adapter with these two values ($UNSET: left out)
  local d="$WORK/kits/$1/kit"
  mkdir -p "$d" || exit 2
  cp -R "$CORE/tests/mocks/$2/kit/." "$d/" || { echo "Bail out! can't copy the $2 mock" >&2; exit 2; }
  A="$d/adapter.conf"
  {
    grep -v '^SECOND_OPINION_' "$CORE/tests/mocks/$2/kit/adapter.conf"
    [[ "$3" == "$UNSET" ]] || printf 'SECOND_OPINION_CMD=%s\n' "$3"
    [[ "$4" == "$UNSET" ]] || printf 'SECOND_OPINION_ASK_CMD=%s\n' "$4"
  } > "$A"
}
kget() { run env KIT_ADAPTER="$A" "$KI" get "$1"; }  # kget <KEY>: $out is the value
render() {  # render <label> <reviewer|decide|formal-model>: sets R to the rendered file
  local src
  case "$2" in reviewer) src="$CORE/agents/reviewer.md" ;; *) src="$CORE/skills/$2/SKILL.md" ;; esac
  R="$WORK/render-$2.md"; rm -f "$R"
  run env KIT_ADAPTER="$A" "$KI" render "$src" "$R"
  code "$1: $2 renders" 0
  out=$(cat "$R" 2>&1)
}
ask_of() {  # ask_of <rendered file>: prints the prompt-taking command, the backticked one before ", with `<prompt>` as"
  sed -nE 's/.*`([^`]+)`, with `<prompt>` as.*/\1/p' "$1"
}
runs_at() {  # runs_at <dir> <command>: the command as an agent runs it, prompt filled in; $out, $rc and the calls in $CALLS
  : > "$CODEX_LOG"
  out=$(cd "$1" && bash -c "${2//<prompt>/$PROMPT}" 2>&1 </dev/null); rc=$?
  CALLS=$(cat "$CODEX_LOG")
  if (( SHOW )); then printf '\n$ %s  (in %s)\n%s\nexit %s\n' "$2" "$1" "$out" "$rc"; fi
}
PROMPT='Read D-1 in docs/decisions.md. Which option?'

# ---- The control: 0.8.3's value fails at the root and works in a repo ------------------------------------------------
runs_at "$ROOT" "$OLD"
code "control: 0.8.3's value is refused at the workspace root" 1
eq "control: with codex's message" "$out" "$NOT_TRUSTED"
eq "control: the stub was called" "$CALLS" "[exec][$PROMPT]"
runs_at "$ROOT/src/pkga" "$OLD"
code "control: 0.8.3's value runs in a repo" 0

# ---- What a bare command is ------------------------------------------------------------------------------------------
bare() {  # bare <value>: matches `codex exec *`, and holds no shell syntax once the prompt is filled in
  local v=${1//<prompt>/x} c
  [[ "$v" == "codex exec "* ]] || return 1
  for c in '<' '>' '|' ';' '&' '$(' '`'; do [[ "$v" != *"$c"* ]] || return 1; done
}
for v in "$OLD </dev/null" "$OLD | cat" "</dev/null $OLD" "X=1 $OLD" "$OLD; true" "$OLD && true"; do
  if bare "$v"; then out=$v; bad "control: a value that isn't one bare command is told apart"; else ok; fi
done

# ---- The dry run's own check, sourced by path ------------------------------------------------------------------------
printf '%s\n' '#!/usr/bin/env bash' 'set -uo pipefail' "CORE_HOME='$CORE'" \
  '. "$CORE_HOME/lib/adapter.sh"; . "$CORE_HOME/lib/common.sh"' \
  '. "$CORE_HOME/lib/hawthorne/policy.sh"; . "$CORE_HOME/lib/hawthorne/overlay.sh"' \
  'BASE=trunk HW_SO_REFUSED=0' \
  'hw_dry_run_second_opinion "$1" || exit 9' \
  'echo "refused: $HW_SO_REFUSED"' > "$WORK/so-check.sh" || exit 2
dry() { : > "$WORK/dry.tsv"; run env KIT_ADAPTER="$A" bash "$WORK/so-check.sh" "$WORK/dry.tsv"; }

health() { run env KIT_ADAPTER="$A" "$KI" health --no-verify; }
SO_FAIL='FAIL +adapter +SECOND_OPINION_'

for m in web workspace; do
  # ---- R1, R2: the defaults ------------------------------------------------------------------------------------------
  mkkit "$m-default" "$m" "$UNSET" "$UNSET"
  kget SECOND_OPINION_ASK_CMD; def=$out  # a failing eq overwrites $out
  code "R1 ($m): kit-info get exits 0" 0
  eq "R1 ($m): the default SECOND_OPINION_ASK_CMD" "$def" "$NEW"
  kget SECOND_OPINION_CMD
  eq "R2 ($m): the default SECOND_OPINION_CMD is unchanged" "$out" "$D_CMD"

  for t in reviewer decide formal-model; do
    render "R1 ($m)" "$t"
    got=$(ask_of "$R")
    eq "R1 ($m, $t): the rendered command is the new default" "$got" "$NEW"
    runs_at "$ROOT" "$got"
    code "R1 ($m, $t): the rendered command runs at the workspace root" 0
    eq "R1 ($m, $t): it called codex once, the prompt one argument" "$CALLS" "[exec][--skip-git-repo-check][$PROMPT]"
    runs_at "$ROOT/src/pkga" "$got"
    code "R1 ($m, $t): the rendered command runs in a repo" 0
  done
  render "R2 ($m)" reviewer
  hasF "R2 ($m): the reviewer runs the default SECOND_OPINION_CMD" "\`$D_CMD\`, with \`<base>\` and \`<repo>\` filled in."

  # ---- R3: health and the dry run ------------------------------------------------------------------------------------
  out=$def
  if bare "$def"; then ok; else bad "R3 ($m): the default is one bare command matching 'codex exec *'"; fi
  health
  has "R3 ($m): health ran its adapter checks" '^(PASS|WARN|FAIL|INFO) '
  hasnt "R3 ($m): health has no second-opinion FAIL at the default" "$SO_FAIL"
  dry; code "R3 ($m): the dry run's check runs" 0
  eq "R3 ($m): the dry run refuses nothing at the default" "$out" 'refused: 0'
  for v in "$NEW" "$OLD"; do
    mkkit "$m-r3" "$m" "$UNSET" "$v"
    health; hasnt "R3 ($m): health has no second-opinion FAIL for $v" "$SO_FAIL"
    dry; eq "R3 ($m): the dry run refuses nothing for $v" "$out" 'refused: 0'
    eq "R3 ($m): and writes no row for $v" "$(cat "$WORK/dry.tsv")" ''
  done
  # The refused neighbours: a flag with no prompt for health, another session of the CLI for the dry run.
  mkkit "$m-r3-bad" "$m" "$UNSET" 'codex exec --skip-git-repo-check'
  health; has "R3 ($m): health FAILs the same command without <prompt>" "${SO_FAIL}ASK_CMD must contain <prompt>"
  mkkit "$m-r3-ref" "$m" "$UNSET" "$CLI -p \"<prompt>\""
  dry; has "R3 ($m): the dry run refuses another session" 'REFUSED .*SECOND_OPINION_ASK_CMD\)$'
  has "R3 ($m): and counts it" '^refused: 1$'

  # ---- R5: a kit's own values ----------------------------------------------------------------------------------------
  for v in "$OLD" 'codex -C <repo> exec "<prompt>"' 'other-tool ask --base <base> "<prompt>"' ''; do
    mkkit "$m-own" "$m" "$UNSET" "$v"
    kget SECOND_OPINION_ASK_CMD; code "R5 ($m, '$v'): kit-info get exits 0" 0
    eq "R5 ($m, '$v'): the kit's own SECOND_OPINION_ASK_CMD" "$out" "$v"
    kget SECOND_OPINION_CMD; eq "R5 ($m, '$v'): the other key keeps its default" "$out" "$D_CMD"
    for t in reviewer decide formal-model; do
      render "R5 ($m, '$v')" "$t"
      hasntF "R5 ($m, '$v', $t): the default's flag isn't in the render" '--skip-git-repo-check'
      eq "R5 ($m, '$v', $t): the rendered command is the kit's own (none when empty)" "$(ask_of "$R")" "$v"
    done
  done
  for v in 'codex -C <repo> review --base <base>' 'other-tool review <base>' ''; do
    mkkit "$m-owncmd" "$m" "$v" "$UNSET"
    kget SECOND_OPINION_CMD; code "R5 ($m, CMD '$v'): kit-info get exits 0" 0
    eq "R5 ($m, CMD '$v'): the kit's own SECOND_OPINION_CMD" "$out" "$v"
    render "R5 ($m, CMD '$v')" reviewer
    hasntF "R5 ($m, CMD '$v'): the default isn't in the reviewer" "\`$D_CMD\`"
    if [[ -n "$v" ]]; then hasF "R5 ($m, CMD '$v'): the reviewer runs the kit's own" "\`$v\`, with"
    else hasF "R5 ($m, CMD empty): the reviewer says there is none" 'Second opinion: NONE (not configured)'; fi
  done
done

# ---- R4: ADAPTER.md --------------------------------------------------------------------------------------------------
row() { grep -F -- "| \`$2\`$3 |" "$1"; }  # row <file> <KEY> <suffix>: the key's table row
for k in SECOND_OPINION_CMD SECOND_OPINION_ASK_CMD; do
  out=$(row "$CORE/ADAPTER.md" "$k" '')
  eq "R4: ADAPTER.md has one $k row" "$(grep -c . <<<"$out")" 1
  hasF "R4: ADAPTER.md's $k row warns of a redirect, pipe or prefix" 'redirect, pipe or prefix'
  has "R4: ADAPTER.md's $k row says it leaves the sandbox.excludedCommands pattern" \
    'redirect, pipe or prefix[^.]*out of a `sandbox\.excludedCommands` pattern'
done
out=$(row "$CORE/ADAPTER.md" SECOND_OPINION_CMD '')
hasF "R2: ADAPTER.md's SECOND_OPINION_CMD default is unchanged" "| \`SECOND_OPINION_CMD\` | \`$D_CMD\` |"
out=$(row "$CORE/ADAPTER.md" SECOND_OPINION_ASK_CMD '')
hasF "R4: ADAPTER.md's SECOND_OPINION_ASK_CMD default" "| \`SECOND_OPINION_ASK_CMD\` | \`$NEW\` |"
has "R4: ADAPTER.md's SECOND_OPINION_ASK_CMD row says why the flag is there" \
  "\`--skip-git-repo-check\` [^|]*workspace's root, which isn't a git repo"

# ---- R4: MIGRATION.md ------------------------------------------------------------------------------------------------
out=$(row "$CORE/MIGRATION.md" SECOND_OPINION_ASK_CMD ' (0.8.0)')
hasF "R4: MIGRATION.md's SECOND_OPINION_ASK_CMD default cell" "| \`SECOND_OPINION_ASK_CMD\` (0.8.0) | \`$NEW\` |"
# The 0.9.0 section's paragraphs that name the key, each joined into one line.
out=$(awk '/^## / { on = ($0 == "## 0.8.3 to 0.9.0"); next } on' "$CORE/MIGRATION.md" \
  | awk 'BEGIN { RS = "" } /SECOND_OPINION_ASK_CMD/ { gsub(/[[:space:]]+/, " "); print }')
hasF "R4: MIGRATION.md's 0.9.0 section names the new default" "\`$NEW\`"
has "R4: it says a kit with its own value is unaffected" 'own value[^.]*unaffected'
has "R4: it says a workspace kit with its own value adds the flag" 'workspace kit[^.]*own value[^.]* adds? [^.]*(flag|--skip-git-repo-check)'

finish
